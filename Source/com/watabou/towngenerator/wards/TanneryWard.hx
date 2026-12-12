package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

using com.watabou.utils.PointExtender;

class TanneryWard extends Ward {

	public var vats : Array<Polygon>;

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		vats = [];
		if (block == null || block.length < 3 || Math.abs( block.square ) < 6.0)
			return;

		var angle = Ward.longestEdgeAngle( block );
		var u = new Point( Math.cos( angle ), Math.sin( angle ) );
		var n = new Point( -u.y, u.x );
		var placed:Array<Polygon> = [];

		// 1-2 long narrow drying/tanning sheds along block edges
		var blockCenter = block.centroid;
		block.forEdge( function( p0:Point, p1:Point ) {
			if (placed.length >= 3) return;
			var edgeVec = p1.subtract( p0 );
			var edgeLen = edgeVec.length;
			if (edgeLen < 4.0) return;

			var eu = edgeVec.clone();
			eu.normalize( 1.0 );
			var eAng = Math.atan2( eu.y, eu.x );
			var en = new Point( -eu.y, eu.x );
			var mid = new Point( (p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5 );
			if ((blockCenter.x - mid.x) * en.x + (blockCenter.y - mid.y) * en.y < 0)
				en = new Point( -en.x, -en.y );

			var w = Math.min( edgeLen - 1.2, 4.5 + Random.float() * 2.5 );
			var d = 1.7 + Random.float() * 0.5;
			var shed = Polygon.rect( w, d );
			shed.rotate( eAng );
			shed.offset( mid.add( en.scale( d * 0.5 + 0.25 ) ) );

			if (Ward.rectFitsPoly( block, shed ) && Ward.polyClearsRiver( model, shed ) && Ward.polyClearsTowers( model, shed )) {
				var overlaps = false;
				for (other in placed)
					if (Ward.polysOverlap( shed, other )) { overlaps = true; break; }
				if (!overlaps)
					placed.push( shed );
			}
		} );

		if (placed.length == 0) {
			var fb = Ward.fitRectInPoly( block, angle, 5.5, 2.2, 1.8, 1.2, null, model );
			if (fb != null) placed.push( fb );
		}

		// Grid of open-air tanning vats / dye pits in the yard
		var vatAnchor = Ward.fitRectInPoly( block, angle, 6.5, 4.5, 2.5, 2.0, blockCenter, model );
		if (vatAnchor != null) {
			var vc = vatAnchor.centroid;
			var cols = 3;
			var rows = 2;
			var vatW = 1.15;
			var vatH = 0.85;
			var stepX = 1.55;
			var stepY = 1.25;

			for (c in 0...cols) {
				for (r in 0...rows) {
					var dx = (c - (cols - 1) * 0.5) * stepX;
					var dy = (r - (rows - 1) * 0.5) * stepY;
					var pos = vc.add( u.scale( dx ) ).add( n.scale( dy ) );
					var vat = Polygon.rect( vatW, vatH );
					vat.rotate( angle );
					vat.offset( pos );
					if (Ward.rectFitsPoly( block, vat ) && Ward.polyClearsRiver( model, vat ) && Ward.polyClearsTowers( model, vat )) {
						var hitsBuilding = false;
						for (b in placed)
							if (Ward.polysOverlap( vat, b, 0.35 )) { hitsBuilding = true; break; }
						if (!hitsBuilding)
							vats.push( vat );
					}
				}
			}
		}

		geometry = placed;
		buildBuildings( 0.0, 0.0, 0.0 );
		spawnHeroStructures( block, "TanneryWard", placed.concat( vats ) );
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		if (!patch.withinCity)
			return Math.POSITIVE_INFINITY;

		// Tanners need running water: beside the river (downstream, where their filth does least harm)
		// or the shore. A town with water but no free site on it gets no tannery.
		if (model.hasWater()) {
			var c = patch.shape.centroid;
			var d = model.distToWater( c );
			if (d > 20.0)
				return Math.POSITIVE_INFINITY;
			var down = (model.river != null && model.river.length >= 2) ? Point.distance( c, model.river[model.river.length - 1] ) : 0.0;
			return d * 2 + down * 0.3;
		}

		// Fallback: outer edge of city walls
		var onEdge = false;
		for (n in model.getNeighbours( patch ))
			if (!n.withinCity) { onEdge = true; break; }
		return onEdge ? 10.0 : 100.0 + patch.shape.distance( model.center );
	}

	override public inline function getLabel() return "Tannery";
}
