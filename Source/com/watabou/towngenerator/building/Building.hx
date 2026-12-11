package com.watabou.towngenerator.building;

import openfl.geom.Point;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;
import com.watabou.geom.Segment;
import com.watabou.utils.Random;

using com.watabou.utils.ArrayExtender;
using com.watabou.utils.PointExtender;

class Building {

	public var shape		: Polygon;
	public var courtyard	: Null<Polygon>;
	public var ridges		: Array<Segment>;
	public var hips			: Array<Segment>;
	public var heightTier	: Int;

	public function new( shape:Polygon, heightTier:Int=1, ?courtyard:Polygon ) {
		this.shape		= shape;
		this.heightTier	= heightTier;
		this.courtyard	= courtyard;
		this.ridges		= [];
		this.hips		= [];
	}

	public static function fromLot( lot:Polygon, heightTier:Int, courtyardProb:Float, uProb:Float, lProb:Float ):Building {
		var area = Math.abs( lot.square );
		var comp = lot.compactness;

		// Hollow courtyard footprint for large, compact lots
		if (area >= 65 && comp >= 0.50 && Random.bool( courtyardProb )) {
			var b = tryCourtyard( lot, heightTier );
			if (b != null) return b;
		}

		// U-shaped footprint for medium-large 4-sided lots
		if (lot.length == 4 && area >= 45 && comp >= 0.42 && Random.bool( uProb )) {
			var b = tryUShape( lot, heightTier );
			if (b != null) return b;
		}

		// L-shaped footprint for medium 4-sided lots
		if (lot.length == 4 && area >= 30 && comp >= 0.38 && Random.bool( lProb )) {
			var b = tryLShape( lot, heightTier );
			if (b != null) return b;
		}

		return createStandard( lot, heightTier );
	}

	private static function bilinear( q:Array<Point>, u:Float, v:Float ):Point {
		var iu = 1.0 - u;
		var iv = 1.0 - v;
		return new Point(
			iu * iv * q[0].x + u * iv * q[1].x + u * v * q[2].x + iu * v * q[3].x,
			iu * iv * q[0].y + u * iv * q[1].y + u * v * q[2].y + iu * v * q[3].y
		);
	}

	private static function cycleQuad( poly:Polygon, startIdx:Int ):Array<Point> {
		return [for (i in 0...4) poly[(startIdx + i) % 4]];
	}

	private static function longestEdgeIndex( poly:Polygon ):Int {
		var bestIdx = 0;
		var bestLen = -1.0;
		for (i in 0...poly.length) {
			var len = Point.distance( poly[i], poly[(i + 1) % poly.length] );
			if (len > bestLen) {
				bestLen = len;
				bestIdx = i;
			}
		}
		return bestIdx;
	}

	private static function tryCourtyard( lot:Polygon, heightTier:Int ):Null<Building> {
		var area = Math.abs( lot.square );
		var wingDepth = Math.min( 4.5, Math.max( 1.8, Math.sqrt( area ) * 0.24 ) );
		var inner = lot.shrinkEq( wingDepth );
		if (inner == null || inner.length < 3) return null;

		var innerArea = Math.abs( inner.square );
		if (innerArea < 4.0 || innerArea > area * 0.55) return null;

		// Ensure inner vertices lie strictly inside outer lot
		for (v in inner)
			if (!pointInPolygon( v, lot )) return null;

		// Ensure opposite winding so OpenFL fill punches a clean hole
		if ((lot.square >= 0) == (inner.square >= 0))
			inner.reverse();

		var b = new Building( lot, heightTier, inner );

		var midPoly = lot.shrinkEq( wingDepth * 0.5 );
		if (midPoly != null && midPoly.length >= 3 && Math.abs( midPoly.square ) > innerArea) {
			midPoly.forEdge( function( p0:Point, p1:Point ) {
				b.addClippedRidge( p0, p1 );
			} );

			if (midPoly.length == lot.length) {
				for (i in 0...lot.length) {
					b.addClippedHip( lot[i], midPoly[i] );
				}
			}
		}

		return b;
	}

	private static function tryLShape( lot:Polygon, heightTier:Int ):Null<Building> {
		var startIdx = Random.int( 0, 4 );
		var q = cycleQuad( lot, startIdx );

		var uCut = 0.44 + Random.float() * 0.14;
		var vCut = 0.44 + Random.float() * 0.14;

		var p00 = q[0];
		var p10 = q[1];
		var p1v = bilinear( q, 1.0, vCut );
		var puv = bilinear( q, uCut, vCut );
		var pu1 = bilinear( q, uCut, 1.0 );
		var p01 = q[3];

		var shape = new Polygon( [p00, p10, p1v, puv, pu1, p01] );
		if (Math.abs( shape.square ) < 12.0) return null;

		var b = new Building( shape, heightTier );

		var junc = bilinear( q, uCut * 0.5, vCut * 0.5 );
		var endU = bilinear( q, 1.0 - vCut * 0.35, vCut * 0.5 );
		var endV = bilinear( q, uCut * 0.5, 1.0 - uCut * 0.35 );

		b.addClippedRidge( junc, endU );
		b.addClippedRidge( junc, endV );

		b.addClippedHip( p00, junc );
		b.addClippedHip( puv, junc );
		b.addClippedHip( p10, endU );
		b.addClippedHip( p1v, endU );
		b.addClippedHip( pu1, endV );
		b.addClippedHip( p01, endV );

		return b;
	}

	private static function tryUShape( lot:Polygon, heightTier:Int ):Null<Building> {
		var baseIdx = longestEdgeIndex( lot );
		if (Random.bool( 0.5 )) baseIdx = (baseIdx + 2) % 4;
		var q = cycleQuad( lot, baseIdx );

		var u1 = 0.28 + Random.float() * 0.06;
		var u2 = 0.72 - Random.float() * 0.06;
		var vCut = 0.38 + Random.float() * 0.10;

		var p00 = q[0];
		var p10 = q[1];
		var p11 = q[2];
		var pu21 = bilinear( q, u2, 1.0 );
		var pu2v = bilinear( q, u2, vCut );
		var pu1v = bilinear( q, u1, vCut );
		var pu11 = bilinear( q, u1, 1.0 );
		var p01 = q[3];

		var shape = new Polygon( [p00, p10, p11, pu21, pu2v, pu1v, pu11, p01] );
		if (Math.abs( shape.square ) < 18.0) return null;

		var b = new Building( shape, heightTier );

		var juncL = bilinear( q, u1 * 0.5, vCut * 0.5 );
		var juncR = bilinear( q, (1.0 + u2) * 0.5, vCut * 0.5 );
		var endL  = bilinear( q, u1 * 0.5, 1.0 - u1 * 0.35 );
		var endR  = bilinear( q, (1.0 + u2) * 0.5, 1.0 - (1.0 - u2) * 0.35 );

		b.addClippedRidge( juncL, juncR );
		b.addClippedRidge( juncL, endL );
		b.addClippedRidge( juncR, endR );

		b.addClippedHip( p00, juncL );
		b.addClippedHip( pu1v, juncL );
		b.addClippedHip( p10, juncR );
		b.addClippedHip( pu2v, juncR );
		b.addClippedHip( p01, endL );
		b.addClippedHip( pu11, endL );
		b.addClippedHip( p11, endR );
		b.addClippedHip( pu21, endR );

		return b;
	}

	private static function createStandard( lot:Polygon, heightTier:Int ):Building {
		var b = new Building( lot, heightTier );
		if (lot.length < 3) return b;

		var area = Math.abs( lot.square );
		if (area < 6.0) return b;

		// Longest edge defines primary roof axis
		var idx = longestEdgeIndex( lot );
		var v0 = lot[idx];
		var v1 = lot[(idx + 1) % lot.length];
		var dir = v1.subtract( v0 );
		if (dir.length < 0.0001) return b;
		dir.normalize( 1.0 );
		var perp = dir.rotate90();

		// Anchor ridge through polygon centroid so trapezoids don't get lopsided ridges
		var origin = lot.centroid;
		var minU = Math.POSITIVE_INFINITY;
		var maxU = Math.NEGATIVE_INFINITY;
		var minV = Math.POSITIVE_INFINITY;
		var maxV = Math.NEGATIVE_INFINITY;

		for (v in lot) {
			var rel = v.subtract( origin );
			var pu = rel.dot( dir );
			var pv = rel.dot( perp );
			if (pu < minU) minU = pu;
			if (pu > maxU) maxU = pu;
			if (pv < minV) minV = pv;
			if (pv > maxV) maxV = pv;
		}

		var lenU = maxU - minU;
		var widV = maxV - minV;
		var isHipped = (lot.length == 4 && lot.isConvex() && area >= 22.0 && lot.compactness >= 0.68);

		var pA:Point;
		var pB:Point;
		if (isHipped) {
			var inset = Math.min( widV * 0.38, lenU * 0.25 );
			var uA = minU + inset;
			var uB = maxU - inset;
			if (uB <= uA) {
				uA = -lenU * 0.1;
				uB = lenU * 0.1;
			}
			pA = new Point( origin.x + dir.x * uA, origin.y + dir.y * uA );
			pB = new Point( origin.x + dir.x * uB, origin.y + dir.y * uB );
			var clipped = clipSegment( pA, pB, lot, null, 0.0 );
			if (clipped != null) {
				b.ridges.push( clipped );
				for (v in lot) {
					var target = Point.distance( v, clipped.start ) <= Point.distance( v, clipped.end ) ? clipped.start : clipped.end;
					b.hips.push( new Segment( v, target ) );
				}
			}
		} else {
			// Clean gabled roof: ridge runs cleanly along the centroid axis
			pA = new Point( origin.x + dir.x * (minU - 0.5), origin.y + dir.y * (minU - 0.5) );
			pB = new Point( origin.x + dir.x * (maxU + 0.5), origin.y + dir.y * (maxU + 0.5) );
			var clipped = clipSegment( pA, pB, lot, null, 0.0 );
			if (clipped != null && clipped.length > 0.6) {
				b.ridges.push( clipped );
			}
		}

		return b;
	}

	private function addClippedRidge( a:Point, b:Point ) {
		var seg = clipSegment( a, b, shape, courtyard, 0.0 );
		if (seg != null && seg.length > 0.25)
			ridges.push( seg );
	}

	private function addClippedHip( a:Point, b:Point ) {
		var seg = clipSegment( a, b, shape, courtyard, 0.0 );
		if (seg != null && seg.length > 0.2)
			hips.push( seg );
	}

	public static function pointInPolygon( p:Point, poly:Polygon ):Bool {
		var inside = false;
		var n = poly.length;
		var j = n - 1;
		for (i in 0...n) {
			var vi = poly[i];
			var vj = poly[j];
			if (((vi.y > p.y) != (vj.y > p.y)) &&
				(p.x < (vj.x - vi.x) * (p.y - vi.y) / (vj.y - vi.y) + vi.x)) {
				inside = !inside;
			}
			j = i;
		}
		return inside;
	}

	public static function clipSegment( a:Point, b:Point, outer:Polygon, ?hole:Polygon, insetRatio:Float=0.02 ):Null<Segment> {
		var dx = b.x - a.x;
		var dy = b.y - a.y;
		if (dx * dx + dy * dy < 1e-8) return null;

		var ts:Array<Float> = [0.0, 1.0];

		inline function collectIntersections( poly:Polygon ) {
			poly.forEdge( function( v0:Point, v1:Point ) {
				var ex = v1.x - v0.x;
				var ey = v1.y - v0.y;
				var res = GeomUtils.intersectLines( a.x, a.y, dx, dy, v0.x, v0.y, ex, ey );
				if (res != null && res.x > 0.0 && res.x < 1.0 && res.y >= -1e-6 && res.y <= 1.0 + 1e-6) {
					ts.push( res.x );
				}
			} );
		}

		collectIntersections( outer );
		if (hole != null) collectIntersections( hole );

		ts.sort( function( x:Float, y:Float ) return x < y ? -1 : (x > y ? 1 : 0) );

		var bestStart = 0.0;
		var bestEnd = 0.0;
		var bestSpan = 0.0;

		for (i in 0...ts.length - 1) {
			var t0 = ts[i];
			var t1 = ts[i + 1];
			if (t1 - t0 < 1e-4) continue;

			var tm = (t0 + t1) * 0.5;
			var mid = new Point( a.x + dx * tm, a.y + dy * tm );
			if (pointInPolygon( mid, outer ) && (hole == null || !pointInPolygon( mid, hole ))) {
				var span = t1 - t0;
				if (span > bestSpan) {
					bestSpan = span;
					bestStart = t0;
					bestEnd = t1;
				}
			}
		}

		if (bestSpan <= 0.0) return null;

		// Slightly inset endpoints that touch polygon boundaries
		var pad = bestSpan * insetRatio;
		var tStart = bestStart + pad;
		var tEnd = bestEnd - pad;
		if (tEnd <= tStart) return null;

		return new Segment(
			new Point( a.x + dx * tStart, a.y + dy * tStart ),
			new Point( a.x + dx * tEnd,   a.y + dy * tEnd )
		);
	}
}
