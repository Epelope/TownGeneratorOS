package com.watabou.towngenerator.building;

import openfl.geom.Point;

import com.watabou.geom.Polygon;

using com.watabou.utils.PointExtender;

// A curve that cuts the town's cells: a coastline or a river bank.
// f < 0 on one side (kept as land), f > 0 on the other.
typedef WaterCutter = {
	var f		: Point->Float;		// which side of the curve a point is on
	var param	: Point->Float;		// position along the curve
	var at		: Float->Point;		// point on the curve at a position
	var step	: Float;			// spacing of points along a cut
}

typedef Piece = {
	var shape	: Array<Point>;
	var pos		: Bool;			// on the f > 0 side
}

/**
 * Cuts polygons that share vertices (the town's cells) along a curve.
 * Every edge the curve crosses gets one crossing point, shared by both cells on that edge,
 * and each cut follows the curve, so the pieces still fit together with no gaps or overlaps.
 */
class WaterCut {

	private var c			: WaterCutter;
	private var fCache		: Map<Point, Float>;
	private var crossings	: Map<Point, Map<Point, Array<Point>>>;

	// Points created on the curve by this cut (crossings and points along it)
	public var onCurve		: Map<Point, Bool>;

	public function new( cutter:WaterCutter ) {
		c = cutter;
		fCache = new Map();
		crossings = new Map();
		onCurve = new Map();
	}

	private function fOf( p:Point ):Float {
		if (onCurve.exists( p )) return 0.0;
		var v = fCache.get( p );
		if (v == null) {
			v = c.f( p );
			fCache.set( p, v );
		}
		return v;
	}

	private inline function isPos( p:Point ):Bool
		return fOf( p ) > 0;

	// Every point where the curve crosses edge a-b, in order from a to b. A long edge can be
	// crossed more than once, so the edge is sampled rather than judged by its ends.
	private function crossingsOn( a:Point, b:Point ):Array<Point> {
		var m = crossings.get( a );
		if (m != null && m.exists( b )) return m.get( b );
		m = crossings.get( b );
		if (m != null && m.exists( a )) {
			var r = m.get( a ).copy();
			r.reverse();
			return r;
		}

		var result:Array<Point> = [];
		if (!onCurve.exists( a ) && !onCurve.exists( b )) {
			var n = Std.int( Math.max( 1, Math.ceil( Point.distance( a, b ) / SAMPLE ) ) );
			var t0 = 0.0;
			var f0 = fOf( a );
			for (k in 1...n + 1) {
				var t1 = k / n;
				var f1 = k == n ? fOf( b ) : c.f( lerp( a, b, t1 ) );
				if ((f0 > 0) != (f1 > 0)) {
					// Bisection for the point where f changes sign
					var lo = t0, hi = t1;
					for (i in 0...40) {
						var mid = (lo + hi) / 2;
						if ((c.f( lerp( a, b, mid ) ) > 0) == (f0 > 0)) lo = mid else hi = mid;
					}
					var x = lerp( a, b, (lo + hi) / 2 );
					onCurve.set( x, true );
					result.push( x );
				}
				t0 = t1;
				f0 = f1;
			}
		}

		if (!crossings.exists( a )) crossings.set( a, new Map() );
		crossings.get( a ).set( b, result );
		return result;
	}

	// Fine enough that a bank dipping across an edge and back is not missed (a missed pair of
	// crossings made the cut run along the curve through the neighbouring cell)
	private static inline var SAMPLE = 0.5;

	private static inline function lerp( a:Point, b:Point, t:Float ):Point
		return new Point( a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t );

	// Points along the curve strictly between two of its points
	private function samples( x1:Point, x2:Point ):Array<Point> {
		var t1 = c.param( x1 );
		var t2 = c.param( x2 );
		var n = Math.ceil( Math.abs( t2 - t1 ) / c.step );
		var result:Array<Point> = [];
		for (k in 1...n) {
			var p = c.at( t1 + (t2 - t1) * k / n );
			onCurve.set( p, true );
			result.push( p );
		}
		return result;
	}

	private function sideOf( shape:Array<Point> ):Bool {
		var pos = 0, neg = 0;
		for (p in shape) if (!onCurve.exists( p )) {
			if (isPos( p )) pos++ else neg++;
		}
		if (pos != neg) return pos > neg;
		return c.f( new Polygon( shape ).centroid ) > 0;
	}

	// Adds the crossing points on a polygon's edges without splitting it
	// (for water the other bank's cut must not split, so its edges still match its neighbours')
	public function insertOnly( poly:Array<Point> ):Array<Point> {
		var n = poly.length;
		var aug:Array<Point> = [];
		for (i in 0...n) {
			var a = poly[i];
			var b = poly[(i + 1) % n];
			aug.push( a );
			for (x in crossingsOn( a, b ))
				aug.push( x );
		}
		return aug;
	}

	/**
	 * Cuts one polygon. A polygon the curve misses comes back as itself (the same array).
	 */
	public function cut( poly:Array<Point> ):Array<Piece> {
		var n = poly.length;
		var aug:Array<Point> = [];
		var xs:Array<Point> = [];
		for (i in 0...n) {
			var a = poly[i];
			var b = poly[(i + 1) % n];
			aug.push( a );
			for (x in crossingsOn( a, b )) {
				aug.push( x );
				xs.push( x );
			}
		}

		if (xs.length == 0)
			return [{shape: poly, pos: sideOf( poly )}];
		if (xs.length % 2 != 0) {
			if (TownAudit.debug) trace( 'cut: odd crossings ${xs.length} at ${new Polygon( poly ).centroid}' );
			return [{shape: aug, pos: sideOf( aug )}];
		}

		// Consecutive crossings along the curve bound the stretches of the curve inside the polygon
		var t = new Map<Point, Float>();
		for (x in xs) t.set( x, c.param( x ) );
		xs.sort( function( p1, p2 ) return t.get( p1 ) < t.get( p2 ) ? -1 : (t.get( p1 ) > t.get( p2 ) ? 1 : 0) );

		var pieces:Array<Array<Point>> = [aug];
		var k = 0;
		while (k + 1 < xs.length) {
			var x1 = xs[k];
			var x2 = xs[k + 1];
			k += 2;

			var piece:Array<Point> = null;
			for (pc in pieces)
				if (pc.indexOf( x1 ) != -1 && pc.indexOf( x2 ) != -1) {
					piece = pc;
					break;
				}
			if (piece == null) { if (TownAudit.debug) trace( 'cut: no piece for pair at $x1' ); continue; }

			var len = piece.length;
			var i1 = piece.indexOf( x1 );
			var i2 = piece.indexOf( x2 );
			var along = samples( x1, x2 );

			var a:Array<Point> = [];
			var i = i1;
			while (true) {
				a.push( piece[i] );
				if (i == i2) break;
				i = (i + 1) % len;
			}
			var back = along.copy();
			back.reverse();
			a = a.concat( back );

			var b:Array<Point> = [];
			i = i2;
			while (true) {
				b.push( piece[i] );
				if (i == i1) break;
				i = (i + 1) % len;
			}
			b = b.concat( along );

			if (a.length < 3 || b.length < 3) { if (TownAudit.debug) trace( 'cut: degenerate at $x1' ); continue; }
			pieces.remove( piece );
			pieces.push( a );
			pieces.push( b );
		}

		return [for (pc in pieces) {shape: pc, pos: sideOf( pc )}];
	}
}

/**
 * A river's centre line: signed distance across it, distance along it,
 * and points offset to either bank.
 */
class CurveLine {

	public var pts		: Array<Point>;
	private var cum		: Array<Float>;
	private var normals	: Array<Point>;

	public function new( pts:Array<Point> ) {
		this.pts = pts;
		cum = [0.0];
		for (i in 1...pts.length)
			cum.push( cum[i - 1] + Point.distance( pts[i - 1], pts[i] ) );

		var segN:Array<Point> = [];
		for (i in 0...pts.length - 1) {
			var d = pts[i + 1].subtract( pts[i] );
			if (d.length > 1e-9) d.normalize( 1 );
			segN.push( new Point( -d.y, d.x ) );
		}
		normals = [];
		for (i in 0...pts.length) {
			var n = if (i == 0) segN[0] else if (i == pts.length - 1) segN[segN.length - 1] else segN[i - 1].add( segN[i] );
			n = n.clone();
			if (n.length > 1e-9) n.normalize( 1 );
			normals.push( n );
		}
	}

	public var length(get, never):Float;
	private inline function get_length():Float return cum[cum.length - 1];

	// {s: signed distance across the line, t: distance along it}
	public function locate( p:Point ):{s:Float, t:Float} {
		var best = Math.POSITIVE_INFINITY;
		var bi = 0;
		var bu = 0.0;
		for (i in 0...pts.length - 1) {
			var a = pts[i];
			var b = pts[i + 1];
			var dx = b.x - a.x, dy = b.y - a.y;
			var l2 = dx * dx + dy * dy;
			var u = l2 > 0 ? ((p.x - a.x) * dx + (p.y - a.y) * dy) / l2 : 0.0;
			if (u < 0) u = 0 else if (u > 1) u = 1;
			var qx = a.x + dx * u - p.x, qy = a.y + dy * u - p.y;
			var d2 = qx * qx + qy * qy;
			if (d2 < best) {
				best = d2;
				bi = i;
				bu = u;
			}
		}
		var a = pts[bi];
		var b = pts[bi + 1];
		var n = normalAt( bi, bu );
		var q = new Point( a.x + (b.x - a.x) * bu, a.y + (b.y - a.y) * bu );
		var s = (p.x - q.x) * n.x + (p.y - q.y) * n.y;
		var dist = Math.sqrt( best );
		return {s: s >= 0 ? dist : -dist, t: cum[bi] + (cum[bi + 1] - cum[bi]) * bu};
	}

	private function normalAt( i:Int, u:Float ):Point {
		var n0 = normals[i];
		var n1 = normals[i + 1];
		var n = new Point( n0.x + (n1.x - n0.x) * u, n0.y + (n1.y - n0.y) * u );
		if (n.length > 1e-9) n.normalize( 1 );
		return n;
	}

	// Point at distance t along the line, moved off by `off` across it
	public function at( t:Float, off:Float ):Point {
		if (t <= 0) return pts[0].add( normals[0].scale( off ) );
		var i = 0;
		while (i < pts.length - 2 && cum[i + 1] < t) i++;
		var seg = cum[i + 1] - cum[i];
		var u = seg > 0 ? Math.min( 1, (t - cum[i]) / seg ) : 0.0;
		var a = pts[i];
		var b = pts[i + 1];
		var n = normalAt( i, u );
		return new Point( a.x + (b.x - a.x) * u + n.x * off, a.y + (b.y - a.y) * u + n.y * off );
	}

	// WaterCutter for one bank: side < 0 is the left bank, > 0 the right. f > 0 towards the water.
	public function bank( halfWidth:Float, side:Int, step:Float ):WaterCutter {
		var self = this;
		return {
			f: function( p:Point ) { var s = self.locate( p ).s; return side < 0 ? s + halfWidth : halfWidth - s; },
			param: function( p:Point ) return self.locate( p ).t,
			at: function( t:Float ) return self.at( t, side * halfWidth ),
			step: step
		};
	}
}
