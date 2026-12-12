package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Building;
import com.watabou.towngenerator.building.Patch;
import com.watabou.towngenerator.building.Model;

class PatriciateWard extends CommonWard {

	public var gardens : Array<Polygon>;

	public inline function new( model:Model, patch:Patch ) {
		super( model, patch,
			80 + 30 * Random.float() * Random.float(),	// large
			0.5 + Random.float() * 0.3,	0.8,			// moderately regular
			0.2 );
		gardens = [];
	}

	override public function createGeometry() {
		super.createGeometry();
		gardens = [];

		var block = getCityBlock();
		if (block == null || block.length < 3 || Math.abs( block.square ) < 30.0)
			return;

		var bounds = block.getBounds();
		var target = Std.int( Math.min( 10, Math.max( 2, Math.abs( block.square ) / 28.0 ) ) );
		var attempts = 0;

		while (gardens.length < target && attempts < target * 10) {
			attempts++;
			var pt = new Point(
				bounds.left + Random.float() * bounds.width,
				bounds.top + Random.float() * bounds.height
			);
			if (!Building.pointInPolygon( pt, block )) continue;

			var r = 0.65 + Random.float() * 0.6;
			var tree = Polygon.circle( r );
			tree.offset( pt );

			if (!Ward.rectFitsPoly( block, tree ) || !Ward.polyClearsRiver( model, tree ) || !Ward.polyClearsTowers( model, tree ))
				continue;

			var hitsBuilding = false;
			for (b in buildings) {
				if (Ward.polysOverlap( tree, b.shape, 0.25 )) {
					// Allow tree inside a hollow courtyard
					if (b.courtyard != null && Ward.rectFitsPoly( b.courtyard, tree )) {
						hitsBuilding = false;
					} else {
						hitsBuilding = true;
					}
					break;
				}
			}
			if (!hitsBuilding && heroStructures != null) {
				for (hs in heroStructures) {
					if (Ward.polysOverlap( tree, hs.bounds, 0.25 )) {
						hitsBuilding = true;
						break;
					}
				}
			}
			if (hitsBuilding) continue;

			gardens.push( tree );
		}
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		// Patriciate ward prefers to border a park and not to border slums
		var rate = 0;
		for (p in model.patches) if (p.ward != null && p.shape.borders( patch.shape )) {
			if (Std.is( p.ward, Park ))
				rate--
			else if (Std.is( p.ward, Slum ))
				rate++;
		}
		return rate;
	}

	override public inline function getLabel() return "Patriciate";
}
