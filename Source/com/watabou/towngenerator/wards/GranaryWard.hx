package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

using com.watabou.utils.PointExtender;

class GranaryWard extends Ward {

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		if (block == null || block.length < 3 || Math.abs( block.square ) < 6.0)
			return;

		var angle = Ward.longestEdgeAngle( block );
		var u = new Point( Math.cos( angle ), Math.sin( angle ) );
		var n = new Point( -u.y, u.x );
		var placed:Array<Polygon> = [];

		// Fit 1-3 large, wide granary / halles storehouses aligned to block's main axis
		var mainHall = Ward.fitRectInPoly( block, angle, 9.5, 4.4, 2.5, 1.8, null, model );
		if (mainHall != null) {
			placed.push( mainHall );
			var mc = mainHall.centroid;
			var halfU = 0.0;
			var halfN = 0.0;
			for (v in mainHall) {
				var rel = v.subtract( mc );
				halfU = Math.max( halfU, Math.abs( rel.dot( u ) ) );
				halfN = Math.max( halfN, Math.abs( rel.dot( n ) ) );
			}

			for (side in [-1.0, 1.0]) {
				var w2 = Math.max( 3.2, halfU * (1.2 + Random.float() * 0.4) );
				var d2 = Math.max( 2.2, halfN * 1.4 );
				var pos2 = mc.add( n.scale( side * (halfN + d2 * 0.5 + 1.1) ) );
				var wing = Polygon.rect( w2, d2 );
				wing.rotate( angle );
				wing.offset( pos2 );
				if (Ward.rectFitsPoly( block, wing ) && Ward.polyClearsRiver( model, wing ) && Ward.polyClearsTowers( model, wing )) {
					var overlaps = false;
					for (other in placed)
						if (Ward.polysOverlap( wing, other, 0.5 )) { overlaps = true; break; }
					if (!overlaps)
						placed.push( wing );
				}
			}
		}

		geometry = placed;
		buildBuildings( 0.0, 0.0, 0.0 );
		spawnHeroStructures( block, "GranaryWard", placed );
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		if (!patch.withinCity)
			return Math.POSITIVE_INFINITY;

		var ref = model.plaza != null ? model.plaza.shape.center : model.center;
		var dPlaza = patch.shape.distance( ref );
		var dRiver = (model.river != null && model.river.length >= 2) ? model.distToRiver( patch.shape.center ) * 0.4 : 0.0;
		return dPlaza + dRiver;
	}

	override public inline function getLabel() return "Granary";
}
