package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

class ArenaWard extends Ward {

	public var innerRing : Polygon;
	// The amphitheatre's ellipse: centre, long-axis angle, outer and arena-floor radii, and how
	// much shorter the cross axis is
	public var center	: Point;
	public var axis		: Float = 0;
	public var outerR	: Float = 0;
	public var innerR	: Float = 0;
	public var aspect	: Float = 1;

	// A point on the ellipse of radius r at parameter t
	public function ellipsePoint( r:Float, t:Float ):Point {
		var ox = r * Math.cos( t ), oy = r * aspect * Math.sin( t );
		var ca = Math.cos( axis ), sa = Math.sin( axis );
		return new Point( center.x + ox * ca - oy * sa, center.y + oy * ca + ox * sa );
	}

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		innerRing = null;
		if (block == null || block.length < 3 || Math.abs( block.square ) < 6.0)
			return;

		var hasRiver = model != null && model.river != null && model.river.length >= 2;
		var riverClear = hasRiver ? (model.riverWidth * 0.55 + 0.8) : 0.0;

		function clearanceAt( pt:Point ):Float {
			var minD = Math.POSITIVE_INFINITY;
			block.forEdge( function( p0:Point, p1:Point ) {
				var d = Ward.pointToSegmentDist( pt, p0, p1 );
				if (d < minD) minD = d;
			} );
			if (hasRiver) {
				var rd = model.distToRiver( pt ) - riverClear;
				if (rd < minD) minD = rd;
			}
			if (model != null && model.wall != null && model.wall.towers != null) {
				for (t in model.wall.towers) {
					var td = Point.distance( pt, t ) - 2.1;
					if (td < minD) minD = td;
				}
			}
			if (model != null && model.innerWall != null && model.innerWall.towers != null) {
				for (t in model.innerWall.towers) {
					var td = Point.distance( pt, t ) - 1.45;
					if (td < minD) minD = td;
				}
			}
			return minD;
		}

		// Pick the widest dry interior point as arena center
		var center = block.centroid;
		var minRadius = com.watabou.towngenerator.building.Building.pointInPolygon( center, block ) ? clearanceAt( center ) : -1.0;
		var bounds = block.getBounds();
		for (gx in 1...5) {
			for (gy in 1...5) {
				var pt = new Point( bounds.left + bounds.width * (gx / 5.0), bounds.top + bounds.height * (gy / 5.0) );
				if (com.watabou.towngenerator.building.Building.pointInPolygon( pt, block )) {
					var d = clearanceAt( pt );
					if (d > minRadius) {
						minRadius = d;
						center = pt;
					}
				}
			}
		}

		if (minRadius * 0.88 < 1.5)
			return;

		// Orientation along longest edge
		var angle = Ward.longestEdgeAngle( block );

		var outerR = minRadius * 0.88;
		var innerR = outerR * 0.52;
		var aspect = 0.78 + Random.float() * 0.14;
		var nSegs = 24;

		var outerPts:Array<Point> = [];
		var innerPts:Array<Point> = [];
		var cosA = Math.cos( angle );
		var sinA = Math.sin( angle );

		for (i in 0...nSegs) {
			var a = (i / nSegs) * Math.PI * 2;
			var cosT = Math.cos( a );
			var sinT = Math.sin( a );

			var ox = outerR * cosT;
			var oy = outerR * aspect * sinT;
			outerPts.push( new Point(
				center.x + ox * cosA - oy * sinA,
				center.y + oy * cosA + ox * sinA
			) );

			var ix = innerR * cosT;
			var iy = innerR * aspect * sinT;
			innerPts.push( new Point(
				center.x + ix * cosA - iy * sinA,
				center.y + iy * cosA + ix * sinA
			) );
		}

		var outerPoly = new Polygon( outerPts );
		var innerPoly = new Polygon( innerPts );
		// Ensure opposite winding so OpenFL punches a clean hollow arena floor
		if ((outerPoly.square >= 0) == (innerPoly.square >= 0))
			innerPoly.reverse();

		geometry = [outerPoly];
		innerRing = innerPoly;
		this.center = center;
		this.axis = angle;
		this.outerR = outerR;
		this.innerR = innerR;
		this.aspect = aspect;
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		if (!patch.withinCity)
			return Math.POSITIVE_INFINITY;

		return patch.shape.compactness >= 0.55 ?
			1.0 / Math.max( 1.0, Math.abs( patch.shape.square ) ) :
			1000.0 / Math.max( 1.0, Math.abs( patch.shape.square ) );
	}

	override public inline function getLabel() return "Arena";
}
