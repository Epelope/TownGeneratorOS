package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

using com.watabou.utils.PointExtender;

class HarborWard extends Ward {

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = Ward.createOrthoBuilding( block, 60, 0.7 );
		if (geometry.length == 0)
			geometry = [block];

		// Find waterfront edge (bordering waterbody) or outer edge (bordering non-city)
		var edgeV0:Point = null;
		var edgeV1:Point = null;

		if (model.waterbody != null && model.waterbody.length > 0) {
			patch.shape.forEdge( function( p0:Point, p1:Point ) {
				if (edgeV0 != null) return;
				for (w in model.waterbody)
					if (w.shape.findEdge( p1, p0 ) != -1) {
						edgeV0 = p0;
						edgeV1 = p1;
						break;
					}
			} );
		}

		if (edgeV0 == null) {
			var bestLen = -1.0;
			patch.shape.forEdge( function( p0:Point, p1:Point ) {
				var n = model.getNeighbour( patch, p0 );
				if (n == null || !n.withinCity) {
					var len = Point.distance( p0, p1 );
					if (len > bestLen) {
						bestLen = len;
						edgeV0 = p0;
						edgeV1 = p1;
					}
				}
			} );
		}

		// Fallback to longest edge of the block
		if (edgeV0 == null) {
			var bestLen = -1.0;
			block.forEdge( function( p0:Point, p1:Point ) {
				var len = Point.distance( p0, p1 );
				if (len > bestLen) {
					bestLen = len;
					edgeV0 = p0;
					edgeV1 = p1;
				}
			} );
		}

		if (edgeV0 != null && edgeV1 != null) {
			var dir = edgeV1.subtract( edgeV0 );
			var edgeLen = dir.length;
			var angle = Math.atan2( dir.y, dir.x );

			// Outward normal pointing away from patch centroid
			var mid = GeomUtils.interpolate( edgeV0, edgeV1, 0.5 );
			var normal = dir.rotate90().norm( 1.0 );
			if (GeomUtils.scalar( normal.x, normal.y, mid.x - patch.shape.centroid.x, mid.y - patch.shape.centroid.y ) < 0)
				normal.scaleEq( -1 );

			var nPiers = edgeLen > 14 ? 3 : 2;
			var pierLen = Math.max( 2.5, Math.min( 5.0, edgeLen * 0.25 ) );
			var pierWidth = 1.2;

			for (i in 0...nPiers) {
				var t = (i + 1) / (nPiers + 1);
				var base = GeomUtils.interpolate( edgeV0, edgeV1, t );
				var pier = Polygon.rect( pierWidth, pierLen );
				pier.rotate( angle );
				pier.offset( new Point( base.x + normal.x * (pierLen * 0.4), base.y + normal.y * (pierLen * 0.4) ) );
				geometry.push( pier );
			}
		}
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		if (!patch.withinCity)
			return Math.POSITIVE_INFINITY;

		if (model.waterbody != null && model.waterbody.length > 0) {
			for (w in model.waterbody)
				if (patch.shape.borders( w.shape ))
					return patch.shape.distance( model.center );
			return Math.POSITIVE_INFINITY;
		}

		// Graceful fallback when no waterbody is populated: prefer outer-edge city patches
		var outer = false;
		for (n in model.getNeighbours( patch ))
			if (!n.withinCity) {
				outer = true;
				break;
			}

		return outer ?
			1.0 / Math.max( 1.0, Math.abs( patch.shape.square ) ) :
			patch.shape.distance( model.center ) * 10;
	}

	override public inline function getLabel() return "Harbor";
}
