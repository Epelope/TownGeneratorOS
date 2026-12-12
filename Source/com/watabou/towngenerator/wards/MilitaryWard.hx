package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Patch;
import com.watabou.towngenerator.building.Model;

using com.watabou.utils.PointExtender;

class MilitaryWard extends Ward {

	public var tents : Array<Polygon>;

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		tents = [];
		if (block == null || block.length < 3 || Math.abs( block.square ) < 4.0)
			return;

		var blockCenter = block.centroid;
		var placed:Array<Polygon> = [];

		function overlapsAny( cand:Polygon ):Bool {
			for (other in placed)
				if (Ward.polysOverlap( cand, other ))
					return true;
			return false;
		}

		// Place disciplined rectangular barracks wings along the perimeter around a central parade ground
		block.forEdge( function( v0:Point, v1:Point ) {
			var edgeVec = v1.subtract( v0 );
			var edgeLen = edgeVec.length;
			if (edgeLen < 3.0) return;

			var u = edgeVec.clone();
			u.normalize( 1.0 );
			var angle = Math.atan2( u.y, u.x );
			var n = new Point( -u.y, u.x );
			var mid = new Point( (v0.x + v1.x) * 0.5, (v0.y + v1.y) * 0.5 );
			if ((blockCenter.x - mid.x) * n.x + (blockCenter.y - mid.y) * n.y < 0)
				n = new Point( -n.x, -n.y );

			var cursor = 0.5;
			while (cursor + 2.5 <= edgeLen - 0.5) {
				var w = Math.min( edgeLen - 0.5 - cursor, 4.8 + Random.float() * 3.4 );
				var d = 2.2 + Random.float() * 0.9;
				if (w < 2.4) break;

				var didPlace = false;
				var usedW = w;
				var pos = v0.add( u.scale( cursor + w * 0.5 ) ).add( n.scale( d * 0.5 + 0.3 ) );
				var wing = Polygon.rect( w, d );
				wing.rotate( angle );
				wing.offset( pos );

				if (Ward.rectFitsPoly( block, wing ) && Ward.polyClearsTowers( model, wing ) && !overlapsAny( wing )) {
					placed.push( wing );
					didPlace = true;
				} else {
					var d2 = Math.max( 1.4, d * 0.7 );
					var w2 = w * 0.85;
					var pos2 = v0.add( u.scale( cursor + w2 * 0.5 ) ).add( n.scale( d2 * 0.5 + 0.3 ) );
					var wing2 = Polygon.rect( w2, d2 );
					wing2.rotate( angle );
					wing2.offset( pos2 );
					if (Ward.rectFitsPoly( block, wing2 ) && Ward.polyClearsTowers( model, wing2 ) && !overlapsAny( wing2 )) {
						placed.push( wing2 );
						didPlace = true;
						usedW = w2;
					}
				}

				cursor += didPlace ? (usedW + 0.65) : 0.85;
			}
		} );

		// Optional central armory / drill hall in large parade yards
		if (Math.abs( block.square ) > 140) {
			var mainAng = Ward.longestEdgeAngle( block );
			var armory = Ward.fitRectInPoly( block, mainAng, 6.5, 3.6, 2.2, 1.6, blockCenter, model );
			if (armory != null && !overlapsAny( armory ))
				placed.push( armory );
		}

		if (placed.length == 0) {
			var fallback = Ward.fitRectInPoly( block, Ward.longestEdgeAngle( block ), 7.0, 4.5, 1.5, 1.2, null, model );
			if (fallback != null)
				placed.push( fallback );
		}

		geometry = placed;
		buildBuildings( 0.25, 0.25, 0.25 );

		var heroBounds = spawnHeroStructures( block, "MilitaryWard", placed );

		// Add neat rows of pavilion tents inside large open parade grounds
		if (Math.abs( block.square ) > 180) {
			var tentAng = Ward.longestEdgeAngle( block );
			var tu = new Point( Math.cos( tentAng ), Math.sin( tentAng ) );
			var tn = new Point( -tu.y, tu.x );
			for (row in [-1, 1]) {
				for (col in -2...3) {
					var tPos = blockCenter.add( tu.scale( col * 2.1 ) ).add( tn.scale( row * 2.2 ) );
					var tent = Polygon.rect( 1.2, 1.2 );
					tent.rotate( tentAng );
					tent.offset( tPos );
					if (!Ward.rectFitsPoly( block, tent ) || !Ward.polyClearsRiver( model, tent ) || !Ward.polyClearsTowers( model, tent ))
						continue;
					var hits = false;
					for (b in placed)
						if (Ward.polysOverlap( tent, b, 0.8 )) { hits = true; break; }
					if (!hits) {
						for (hb in heroBounds)
							if (Ward.polysOverlap( tent, hb, 0.5 )) { hits = true; break; }
					}
					if (!hits)
						tents.push( tent );
				}
			}
		}
	}

	public static function rateLocation( model:Model, patch:Patch ):Float
		// Military ward should border the citadel or the city walls
		return
			if (model.citadel != null && model.citadel.shape.borders( patch.shape ))
				0
			else if (model.wall != null && model.wall.borders( patch ))
				1
			else
				(model.citadel == null && model.wall == null ? 0 : Math.POSITIVE_INFINITY);

	override public inline function getLabel() return "Military";
}
