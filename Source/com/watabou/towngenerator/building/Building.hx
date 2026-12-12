package com.watabou.towngenerator.building;

import openfl.geom.Point;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;
import com.watabou.geom.Segment;
import com.watabou.utils.Random;

using com.watabou.utils.ArrayExtender;
using com.watabou.utils.PointExtender;

// A part of a farmhouse drawn apart from its roof: porch, stair, dormer, midden, door, chimney,
// smoke louvre or roof finial. a-b is the wall a porch or stair stands against (or a point).
typedef FarmFeature = {kind:String, shape:Null<Polygon>, a:Point, b:Point};

class Building {

	public var shape		: Polygon;
	public var courtyard	: Null<Polygon>;
	public var ridges		: Array<Segment>;
	public var hips			: Array<Segment>;
	public var heightTier	: Int;
	public var roofTint		: Int;
	// Footprint type chosen in fromLot: rect, courtyard, u, t, octagon, annex, l
	public var kind			: String;
	// 0 sound, 1 shabby (patched, weathered), 2 ruined (burnt-out shell)
	public var state		: Int = 0;

	public function new( shape:Polygon, heightTier:Int=1, ?courtyard:Polygon, roofTint:Int=0 ) {
		this.shape		= shape;
		this.heightTier	= heightTier;
		this.courtyard	= courtyard;
		this.roofTint	= roofTint;
		this.kind		= "rect";
		this.ridges		= [];
		this.hips		= [];
	}

	private static function pickRoofTint( heightTier:Int ):Int {
		var r = Random.float();
		if (heightTier >= 3) {
			return r < 0.35 ? 3 : (r < 0.60 ? 1 : 0);
		} else if (heightTier == 2) {
			return r < 0.28 ? 1 : (r < 0.48 ? 3 : (r < 0.65 ? 2 : 0));
		}
		return r < 0.30 ? 2 : (r < 0.48 ? 1 : (r < 0.62 ? 3 : 0));
	}

	public static function fromLot( lot:Polygon, heightTier:Int, courtyardProb:Float, uProb:Float, lProb:Float ):Building {
		var area = Math.abs( lot.square );
		var comp = lot.compactness;
		var tint = pickRoofTint( heightTier );
		var b:Null<Building> = null;

		// Corner house from a block ring: [end0, outer corner, end1, back1, inner corner, back0]
		if (lot.length == 6) {
			b = createCornerL( lot, heightTier );
			b.kind = "corner";
			b.roofTint = tint;
			return b;
		}

		// Fancy footprints only on near-rectangular lots; slanted lots get a plain house
		if (!isNearRect( lot, 12 )) {
			b = createStandard( lot, heightTier );
			b.roofTint = tint;
			return b;
		}

		// Hollow courtyard footprint for large, compact lots
		if (area >= 24 && comp >= 0.46 && Random.bool( courtyardProb )) {
			b = tryCourtyard( lot, heightTier );
			if (b != null) b.kind = "courtyard";
		}

		// U-shaped footprint for medium-large 4-sided lots
		if (b == null && lot.length == 4 && area >= 13 && comp >= 0.38 && Random.bool( uProb )) {
			b = tryUShape( lot, heightTier );
			if (b != null) b.kind = "u";
		}

		// T-shaped footprint for medium 4-sided lots
		if (b == null && lot.length == 4 && area >= 11 && comp >= 0.38 && Random.bool( Math.max( uProb, lProb * 0.85 ) )) {
			b = tryTShape( lot, heightTier );
			if (b != null) b.kind = "t";
		}

		// Inscribed octagonal / rotunda footprint for compact 4-sided lots
		if (b == null && lot.length == 4 && area >= 10 && comp >= 0.65 && Random.bool( Math.min( 0.25, (uProb + lProb) * 0.4 ) )) {
			b = tryOctagon( lot, heightTier );
			if (b != null) b.kind = "octagon";
		}

		// Stepped annex footprint (main hall + offset wing)
		if (b == null && lot.length == 4 && area >= 10 && comp >= 0.35 && Random.bool( lProb * 0.75 )) {
			b = trySteppedAnnex( lot, heightTier );
			if (b != null) b.kind = "annex";
		}

		// L-shaped footprint for medium 4-sided lots
		if (b == null && lot.length == 4 && area >= 7.5 && comp >= 0.34 && Random.bool( lProb )) {
			b = tryLShape( lot, heightTier );
			if (b != null) b.kind = "l";
		}

		if (b == null)
			b = createStandard( lot, heightTier );

		b.roofTint = tint;
		return b;
	}

	// Every corner within tolDeg of a right angle
	public static function isNearRect( lot:Polygon, tolDeg:Float ):Bool {
		if (lot.length != 4) return false;
		var tol = Math.cos( (90 - tolDeg) * Math.PI / 180 );
		for (i in 0...4) {
			var a = lot[(i + 3) % 4].subtract( lot[i] ), b = lot[(i + 1) % 4].subtract( lot[i] );
			var c = (a.x * b.x + a.y * b.y) / (a.length * b.length);
			if (Math.abs( c ) > tol) return false;
		}
		return true;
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
		var wingDepth = Math.min( 4.5, Math.max( 1.2, Math.sqrt( area ) * 0.24 ) );
		var inner = lot.shrinkEq( wingDepth );
		if (inner == null || inner.length < 3) return null;

		var innerArea = Math.abs( inner.square );
		if (innerArea < 2.0 || innerArea > area * 0.55) return null;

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
		if (Math.abs( shape.square ) < 4.5) return null;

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
		if (Math.abs( shape.square ) < 6.5) return null;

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

	private static function tryTShape( lot:Polygon, heightTier:Int ):Null<Building> {
		var baseIdx = longestEdgeIndex( lot );
		if (Random.bool( 0.5 )) baseIdx = (baseIdx + 2) % 4;
		var q = cycleQuad( lot, baseIdx );

		var u1 = 0.28 + Random.float() * 0.08;
		var u2 = 0.72 - Random.float() * 0.08;
		var vBar = 0.40 + Random.float() * 0.12;

		var p00 = q[0];
		var p10 = q[1];
		var p1v = bilinear( q, 1.0, vBar );
		var pu2v = bilinear( q, u2, vBar );
		var pu21 = bilinear( q, u2, 1.0 );
		var pu11 = bilinear( q, u1, 1.0 );
		var pu1v = bilinear( q, u1, vBar );
		var p0v = bilinear( q, 0.0, vBar );

		var shape = new Polygon( [p00, p10, p1v, pu2v, pu21, pu11, pu1v, p0v] );
		if (Math.abs( shape.square ) < 6.0) return null;

		var b = new Building( shape, heightTier );
		var junc = bilinear( q, 0.5, vBar * 0.5 );
		var endL = bilinear( q, vBar * 0.35, vBar * 0.5 );
		var endR = bilinear( q, 1.0 - vBar * 0.35, vBar * 0.5 );
		var endStem = bilinear( q, 0.5, 1.0 - (u2 - u1) * 0.35 );

		b.addClippedRidge( endL, endR );
		b.addClippedRidge( junc, endStem );

		b.addClippedHip( p00, endL );
		b.addClippedHip( p0v, endL );
		b.addClippedHip( p10, endR );
		b.addClippedHip( p1v, endR );
		b.addClippedHip( pu11, endStem );
		b.addClippedHip( pu21, endStem );

		return b;
	}

	private static function trySteppedAnnex( lot:Polygon, heightTier:Int ):Null<Building> {
		var baseIdx = longestEdgeIndex( lot );
		if (Random.bool( 0.5 )) baseIdx = (baseIdx + 2) % 4;
		var q = cycleQuad( lot, baseIdx );

		var uSplit = 0.52 + Random.float() * 0.14;
		var vWing = 0.55 + Random.float() * 0.16;
		var vMainOff = 0.12 + Random.float() * 0.12;

		var p0 = bilinear( q, 0.0, vMainOff );
		var p1 = bilinear( q, uSplit, vMainOff );
		var p2 = bilinear( q, uSplit, 0.0 );
		var p3 = bilinear( q, 1.0, 0.0 );
		var p4 = bilinear( q, 1.0, vWing );
		var p5 = bilinear( q, uSplit, vWing );
		var p6 = bilinear( q, uSplit, 1.0 );
		var p7 = bilinear( q, 0.0, 1.0 );

		var shape = new Polygon( [p0, p1, p2, p3, p4, p5, p6, p7] );
		if (Math.abs( shape.square ) < 5.5) return null;

		var b = new Building( shape, heightTier );
		var rMainA = bilinear( q, 0.14, (1.0 + vMainOff) * 0.5 );
		var rMainB = bilinear( q, uSplit * 0.85, (1.0 + vMainOff) * 0.5 );
		var rWingA = bilinear( q, uSplit * 0.85, vWing * 0.5 );
		var rWingB = bilinear( q, 0.90, vWing * 0.5 );

		b.addClippedRidge( rMainA, rMainB );
		b.addClippedRidge( rWingA, rWingB );
		b.addClippedHip( p0, rMainA );
		b.addClippedHip( p7, rMainA );
		b.addClippedHip( p3, rWingB );
		b.addClippedHip( p4, rWingB );

		return b;
	}

	private static function tryOctagon( lot:Polygon, heightTier:Int ):Null<Building> {
		var q = cycleQuad( lot, longestEdgeIndex( lot ) );
		var c = 0.23 + Random.float() * 0.06;
		var ic = 1.0 - c;

		var pts = [
			bilinear( q, c, 0.0 ),
			bilinear( q, ic, 0.0 ),
			bilinear( q, 1.0, c ),
			bilinear( q, 1.0, ic ),
			bilinear( q, ic, 1.0 ),
			bilinear( q, c, 1.0 ),
			bilinear( q, 0.0, ic ),
			bilinear( q, 0.0, c )
		];

		var shape = new Polygon( pts );
		if (Math.abs( shape.square ) < 5.5) return null;

		var b = new Building( shape, heightTier );
		var center = shape.centroid;
		var rA = bilinear( q, 0.34, 0.5 );
		var rB = bilinear( q, 0.66, 0.5 );
		b.addClippedRidge( rA, rB );

		for (i in 0...pts.length) {
			var target = (i == 0 || i == 5 || i == 6 || i == 7) ? rA : rB;
			b.addClippedHip( pts[i], target );
		}
		if (b.ridges.length == 0)
			b.addClippedHip( pts[0], center );

		return b;
	}

	// L-shaped house turning a street corner: two gabled wings meeting under a hip at the corner
	private static function createCornerL( lot:Polygon, heightTier:Int ):Building {
		var b = new Building( lot, heightTier );
		var m0 = GeomUtils.interpolate( lot[0], lot[5] );
		var mc = GeomUtils.interpolate( lot[1], lot[4] );
		var m1 = GeomUtils.interpolate( lot[2], lot[3] );
		b.ridges.push( new Segment( m0, mc ) );
		b.ridges.push( new Segment( mc, m1 ) );
		b.hips.push( new Segment( lot[1], mc ) );
		b.hips.push( new Segment( lot[4], mc ) );
		return b;
	}

	private static function createStandard( lot:Polygon, heightTier:Int ):Building {
		var b = new Building( lot, heightTier );
		if (lot.length < 3) return b;

		var area = Math.abs( lot.square );
		if (area < 0.8) return b;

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
			if (clipped != null && clipped.length > 0.2) {
				b.ridges.push( clipped );
			}
		}

		return b;
	}

	// Roof covering, for buildings drawn with one (farms): shingle, thatch, slate, flag, tile
	public var material		: Null<String> = null;

	// The farmhouse types. Every one stands inside the W x D rect centred on c, its front
	// toward +n (the yard), so the gaps between a farm's buildings stay as they were laid out.
	public static var FARMHOUSE_TYPES = ["crossgable", "longhouse", "lhouse", "bastle", "hall"];

	public static function farmhouse( type:String, c:Point, u:Point, n:Point, W:Float, D:Float ):{b:Building, features:Array<FarmFeature>} {
		var r = switch (type) {
			case "longhouse": longhouse( c, u, n, W, D );
			case "lhouse": lHouse( c, u, n, W, D );
			case "bastle": bastle( c, u, n, W, D );
			case "hall": steppedHall( c, u, n, W, D );
			default: crossGable( c, u, n, W, D );
		};
		// every outline wound the same way as the town's other houses, whichever way it faces
		if ((r.b.shape.square > 0) != (Polygon.rect( 1, 1 ).square > 0)) r.b.shape.reverse();
		return r;
	}

	static inline function frame( c:Point, u:Point, n:Point ):Float->Float->Point
		return function( x:Float, y:Float ) return new Point( c.x + u.x * x + n.x * y, c.y + u.y * x + n.y * y );

	static function quad( at:Float->Float->Point, x0:Float, y0:Float, x1:Float, y1:Float ):Polygon
		return new Polygon( [at( x0, y0 ), at( x1, y0 ), at( x1, y1 ), at( x0, y1 )] );

	// 1. A hipped range across the back with a gabled wing standing forward from it and a
	// porch in the corner beside the wing; wooden shingles, a stone chimney
	static function crossGable( c:Point, u:Point, n:Point, W:Float, D:Float ):{b:Building, features:Array<FarmFeature>} {
		var at = frame( c, u, n );
		var barD = D * (0.56 + Random.float() * 0.08);
		var sw = Math.min( barD * 0.92, W * (0.36 + Random.float() * 0.08) );
		// the wing a little off centre, as farmhouses grew
		var off = (Random.float() - 0.5) * (W - sw) * 0.35;
		var y0 = -D / 2, yb = -D / 2 + barD, y1 = D / 2;
		var shape = new Polygon( [at( -W / 2, y0 ), at( W / 2, y0 ), at( W / 2, yb ), at( off + sw / 2, yb ),
			at( off + sw / 2, y1 ), at( off - sw / 2, y1 ), at( off - sw / 2, yb ), at( -W / 2, yb )] );
		var b = new Building( shape, 1 );
		b.kind = "farmhouse";
		b.material = "shingle";
		var vr = y0 + barD / 2;
		b.addClippedRidge( at( -W / 2 + barD / 2, vr ), at( W / 2 - barD / 2, vr ) );
		b.addClippedHip( at( -W / 2, y0 ), at( -W / 2 + barD / 2, vr ) );
		b.addClippedHip( at( -W / 2, yb ), at( -W / 2 + barD / 2, vr ) );
		b.addClippedHip( at( W / 2, y0 ), at( W / 2 - barD / 2, vr ) );
		b.addClippedHip( at( W / 2, yb ), at( W / 2 - barD / 2, vr ) );
		// the wing's ridge runs out to its gable; valleys from the inner corners to where it meets the range
		var meet = at( off, Math.max( vr, yb - sw / 2 ) );
		b.addClippedRidge( meet, at( off, y1 ) );
		b.addClippedHip( at( off + sw / 2, yb ), meet );
		b.addClippedHip( at( off - sw / 2, yb ), meet );

		var f:Array<FarmFeature> = [];
		// the porch along the range in the wider front corner
		var rightW = W / 2 - (off + sw / 2), leftW = (off - sw / 2) + W / 2;
		var dep = Math.min( 0.55, (y1 - yb) * 0.8 );
		if (Math.max( rightW, leftW ) >= 0.9) {
			var pc = rightW >= leftW ? quad( at, off + sw / 2 + 0.08, yb, W / 2 - 0.15, yb + dep ) : quad( at, -W / 2 + 0.15, yb, off - sw / 2 - 0.08, yb + dep );
			f.push( {kind: "porch", shape: pc, a: pc[0], b: pc[1]} );
		}
		var cp = at( -W / 2 + barD / 2 + (W - barD) * (0.2 + Random.float() * 0.2), vr );
		f.push( {kind: "chimney", shape: null, a: cp, b: cp} );
		return {b: b, features: f};
	}

	// 2. A longhouse: family and beasts under one long thatched roof, half-hipped at the ends,
	// a smoke louvre over the hearth and the midden by the byre door
	static function longhouse( c:Point, u:Point, n:Point, W:Float, D:Float ):{b:Building, features:Array<FarmFeature>} {
		var at = frame( c, u, n );
		var d2 = D * (0.7 + Random.float() * 0.06);
		var y0 = -D / 2, y1 = -D / 2 + d2, ym = (y0 + y1) / 2;
		var b = new Building( quad( at, -W / 2, y0, W / 2, y1 ), 1 );
		b.kind = "farmhouse";
		b.material = "thatch";
		var hipIn = d2 * 0.42;
		b.addClippedRidge( at( -W / 2 + hipIn, ym ), at( W / 2 - hipIn, ym ) );
		b.addClippedHip( at( -W / 2, y0 ), at( -W / 2 + hipIn, ym ) );
		b.addClippedHip( at( -W / 2, y1 ), at( -W / 2 + hipIn, ym ) );
		b.addClippedHip( at( W / 2, y0 ), at( W / 2 - hipIn, ym ) );
		b.addClippedHip( at( W / 2, y1 ), at( W / 2 - hipIn, ym ) );
		var f:Array<FarmFeature> = [];
		// the dwelling at one end, the byre at the other
		var home = Random.bool() ? -1.0 : 1.0;
		var lp = at( home * W * 0.22, ym );
		f.push( {kind: "louvre", shape: null, a: lp, b: at( home * W * 0.22 + 0.3, ym )} );
		var room = D / 2 - y1;
		if (room >= 0.4) {
			var mx = -home * W * 0.3;
			var mid = quad( at, mx - 0.45, y1 + 0.12, mx + 0.45, y1 + Math.min( room - 0.05, 0.75 ) );
			f.push( {kind: "midden", shape: mid, a: mid[0], b: mid[1]} );
		}
		// the byre door: a dark gap in the eaves
		f.push( {kind: "door", shape: null, a: at( -home * W * 0.3 - 0.25, y1 ), b: at( -home * W * 0.3 + 0.25, y1 )} );
		return {b: b, features: f};
	}

	// 3. Two gabled slate wings round the corner of the yard, a porch in the inner corner and
	// a chimney stack at the far gable
	static function lHouse( c:Point, u:Point, n:Point, W:Float, D:Float ):{b:Building, features:Array<FarmFeature>} {
		var at = frame( c, u, n );
		var side = Random.bool() ? 1.0 : -1.0;
		var a = D * (0.48 + Random.float() * 0.06);
		var bw = Math.min( W * 0.42, D * (0.5 + Random.float() * 0.08) );
		var y0 = -D / 2, ya = -D / 2 + a, y1 = D / 2;
		var xi = side * (W / 2 - bw);
		var xo = side * W / 2;
		var xf = -side * W / 2;
		var shape = new Polygon( [at( xf, y0 ), at( xo, y0 ), at( xo, y1 ), at( xi, y1 ), at( xi, ya ), at( xf, ya )] );
		var b = new Building( shape, 1 );
		b.kind = "farmhouse";
		b.material = "slate";
		var xj = side * (W / 2 - bw / 2);
		var yr = y0 + a / 2;
		var junc = at( xj, yr );
		// the back wing gabled at its far end, the front wing gabled at the yard
		b.addClippedRidge( at( xf, yr ), junc );
		b.addClippedRidge( junc, at( xj, y1 ) );
		b.addClippedHip( at( xi, ya ), junc );
		b.addClippedHip( at( xo, y0 ), junc );
		var f:Array<FarmFeature> = [];
		var pc = quad( at, xi - side * Math.min( 0.8, W - bw - 0.6 ), ya, xi - side * 0.06, ya + Math.min( 0.55, (y1 - ya) * 0.6 ) );
		f.push( {kind: "porch", shape: pc, a: at( xi - side * Math.min( 0.8, W - bw - 0.6 ), ya ), b: at( xi - side * 0.06, ya )} );
		var cp = at( xf + side * 0.35, yr );
		f.push( {kind: "chimney", shape: null, a: cp, b: cp} );
		return {b: b, features: f};
	}

	// 4. A bastle: a square stone farm tower under a stone-flag pyramid roof, the byre outshut
	// against it and a stone stair up to the door on the upper floor
	static function bastle( c:Point, u:Point, n:Point, W:Float, D:Float ):{b:Building, features:Array<FarmFeature>} {
		var at = frame( c, u, n );
		var side = Random.bool() ? 1.0 : -1.0;
		var q = Math.min( D - 0.5, W * 0.55 );
		var y0 = -D / 2, yq = -D / 2 + q;
		var xa = -side * W / 2, xb = xa + side * q;
		var ol = Math.min( W - q, q * (0.8 + Random.float() * 0.15) );
		var oy0 = y0 + q * 0.18, oy1 = yq - q * 0.18;
		var xe = xb + side * ol;
		var shape = new Polygon( [at( xa, y0 ), at( xb, y0 ), at( xb, oy0 ), at( xe, oy0 ), at( xe, oy1 ), at( xb, oy1 ), at( xb, yq ), at( xa, yq )] );
		var b = new Building( shape, 2 );
		b.kind = "farmhouse";
		b.material = "flag";
		var cx = (xa + xb) / 2, cy = (y0 + yq) / 2;
		// a pyramid roof: a short ridge so the four faces are lit and shaded
		b.addClippedRidge( at( cx - 0.15, cy ), at( cx + 0.15, cy ) );
		b.addClippedHip( at( xa, y0 ), at( cx - side * 0.15, cy ) );
		b.addClippedHip( at( xa, yq ), at( cx - side * 0.15, cy ) );
		b.addClippedHip( at( xb, y0 ), at( cx + side * 0.15, cy ) );
		b.addClippedHip( at( xb, yq ), at( cx + side * 0.15, cy ) );
		b.addClippedRidge( at( xb, (oy0 + oy1) / 2 ), at( xe, (oy0 + oy1) / 2 ) );
		var f:Array<FarmFeature> = [];
		// the stair runs along the front wall up to the door
		var sl = Math.min( q * 0.75, 1.3 );
		var st = quad( at, xa + side * 0.15, yq, xa + side * (0.15 + sl), yq + 0.42 );
		f.push( {kind: "stair", shape: st, a: at( xa + side * 0.15, yq ), b: at( xa + side * (0.15 + sl), yq )} );
		f.push( {kind: "finial", shape: null, a: at( cx, cy ), b: at( cx, cy )} );
		return {b: b, features: f};
	}

	// 5. A tall hall house with a lower annex carrying on its line, clay-tiled, a dormer in the
	// front slope and stacks at the gables
	static function steppedHall( c:Point, u:Point, n:Point, W:Float, D:Float ):{b:Building, features:Array<FarmFeature>} {
		var at = frame( c, u, n );
		var side = Random.bool() ? 1.0 : -1.0;
		var mw = W * (0.58 + Random.float() * 0.08);
		var md = D * (0.86 + Random.float() * 0.08);
		var ad = md * (0.7 + Random.float() * 0.08);
		var y0 = -D / 2, ym1 = y0 + md, ya1 = y0 + ad;
		var xa = -side * W / 2, xm = xa + side * mw, xe = side * W / 2;
		var shape = new Polygon( [at( xa, y0 ), at( xe, y0 ), at( xe, ya1 ), at( xm, ya1 ), at( xm, ym1 ), at( xa, ym1 )] );
		var b = new Building( shape, 2 );
		b.kind = "farmhouse";
		b.material = "tile";
		var rm = (y0 + ym1) / 2, ra = (y0 + ya1) / 2;
		b.addClippedRidge( at( xa, rm ), at( xm, rm ) );
		b.addClippedRidge( at( xm, ra ), at( xe, ra ) );
		var f:Array<FarmFeature> = [];
		// the dormer on the front slope of the hall
		var dx = xa + side * mw * (0.4 + Random.float() * 0.2);
		var dor = quad( at, dx - 0.3, rm + 0.18, dx + 0.3, ym1 - 0.1 );
		f.push( {kind: "dormer", shape: dor, a: at( dx, rm + 0.18 ), b: at( dx, ym1 - 0.1 )} );
		f.push( {kind: "chimney", shape: null, a: at( xa + side * 0.3, rm ), b: at( xa + side * 0.3, rm )} );
		f.push( {kind: "chimney", shape: null, a: at( xm - side * 0.1, rm ), b: at( xm - side * 0.1, rm )} );
		return {b: b, features: f};
	}

	// A barn in the footprint of an L x D rect centred on c, its long side along u: a gabled
	// main barn and, when there is room, a lean-to shed along one long side under a lower roof.
	// Returns the barn and the lean-to (null without one), both inside the rect.
	public static function barn( c:Point, u:Point, n:Point, L:Float, D:Float ):{barn:Building, leanTo:Null<{shape:Polygon, wallA:Point, wallB:Point}>} {
		inline function at( x:Float, y:Float ):Point return new Point( c.x + u.x * x + n.x * y, c.y + u.y * x + n.y * y );
		var withShed = D >= 1.5 && Random.bool( 0.7 );
		var side = Random.bool() ? 1.0 : -1.0;
		var shedD = withShed ? D * (0.3 + Random.float() * 0.06) : 0.0;
		// the main barn takes the rest of the depth
		var y0 = side > 0 ? -D / 2 : -D / 2 + shedD;
		var y1 = side > 0 ? D / 2 - shedD : D / 2;
		var shape = new Polygon( [at( -L / 2, y0 ), at( L / 2, y0 ), at( L / 2, y1 ), at( -L / 2, y1 )] );
		var b = new Building( shape, 1 );
		b.kind = "barn";
		var ym = (y0 + y1) / 2;
		// a full gable: the ridge runs end to end
		b.addClippedRidge( at( -L / 2, ym ), at( L / 2, ym ) );
		var lean = null;
		if (withShed) {
			var sl = L * (0.55 + Random.float() * 0.3);
			var sx = (Random.float() - 0.5) * (L - sl);
			var wy = side > 0 ? y1 : y0;
			var oy = side > 0 ? D / 2 : -D / 2;
			lean = {shape: new Polygon( [at( sx - sl / 2, wy ), at( sx + sl / 2, wy ), at( sx + sl / 2, oy ), at( sx - sl / 2, oy )] ),
				wallA: at( sx - sl / 2, wy ), wallB: at( sx + sl / 2, wy )};
		}
		return {barn: b, leanTo: lean};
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
