package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

class ArenaWard extends Ward {

	override public function createGeometry() {
		var block = getCityBlock();
		var center = block.centroid;

		// Find minimum distance from centroid to any edge of block
		var minRadius = Math.POSITIVE_INFINITY;
		block.forEdge( function( p0:Point, p1:Point ) {
			var d = GeomUtils.distance2line( p0.x, p0.y, p1.x - p0.x, p1.y - p0.y, center.x, center.y );
			if (d < minRadius)
				minRadius = d;
		} );

		// Orientation along longest edge
		var v0:Point = block[0];
		var v1:Point = block[1 % block.length];
		var maxLen = -1.0;
		block.forEdge( function( p0:Point, p1:Point ) {
			var len = Point.distance( p0, p1 );
			if (len > maxLen) {
				maxLen = len;
				v0 = p0;
				v1 = p1;
			}
		} );
		var angle = Math.atan2( v1.y - v0.y, v1.x - v0.x );

		var outerR = Math.max( 2.0, minRadius * 0.88 );
		var innerR = outerR * 0.52;
		var aspect = 0.78 + Random.float() * 0.14;
		var nSegs = 12;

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

		// Build polygonal ring segments around hollow central arena yard
		geometry = [];
		for (i in 0...nSegs) {
			var next = (i + 1) % nSegs;
			geometry.push( new Polygon( [
				outerPts[i],
				outerPts[next],
				innerPts[next],
				innerPts[i]
			] ) );
		}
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
