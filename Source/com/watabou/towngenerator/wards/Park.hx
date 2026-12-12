package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Building;
import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

class Park extends Ward {

	public var lawn : Polygon;

	override public function createGeometry() {
		var block = getCityBlock();
		lawn = block;
		geometry = [];

		var area = Math.abs( block.square );
		if (area < 4.0) return;

		// Scatter clustered organic tree canopies inside the park
		var c = block.centroid;
		var minX = Math.POSITIVE_INFINITY;
		var maxX = Math.NEGATIVE_INFINITY;
		var minY = Math.POSITIVE_INFINITY;
		var maxY = Math.NEGATIVE_INFINITY;
		for (v in block) {
			if (v.x < minX) minX = v.x;
			if (v.x > maxX) maxX = v.x;
			if (v.y < minY) minY = v.y;
			if (v.y > maxY) maxY = v.y;
		}

		var heroBounds = spawnHeroStructures( block, "Park", null, 2 );

		var targetTrees = Std.int( Math.min( 36, Math.max( 6, area / 6.5 ) ) );
		var attempts = 0;
		while (geometry.length < targetTrees && attempts < targetTrees * 8) {
			attempts++;
			var px = minX + Random.float() * (maxX - minX);
			var py = minY + Random.float() * (maxY - minY);
			var pt = new Point( px, py );
			// Leave a small central clearing near centroid
			if (Point.distance( pt, c ) < 1.6) continue;
			if (!Building.pointInPolygon( pt, block )) continue;

			var r = 0.85 + Random.float() * 1.15;
			var tree = Polygon.circle( r );
			tree.offset( pt );
			var fits = true;
			for (v in tree) {
				if (!Building.pointInPolygon( v, block )) {
					fits = false;
					break;
				}
			}
			if (fits) {
				for (hb in heroBounds) {
					if (Ward.polysOverlap( tree, hb, 0.3 )) {
						fits = false;
						break;
					}
				}
			}
			if (fits)
				geometry.push( tree );
		}
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		if (!patch.withinCity)
			return Math.POSITIVE_INFINITY;

		var score = 0.0;
		for (n in model.getNeighbours( patch )) {
			if (n.ward == null) continue;
			if (Std.isOfType( n.ward, PatriciateWard ) || Std.isOfType( n.ward, Cathedral ) || Std.isOfType( n.ward, MonasteryWard ))
				score -= 15.0;
			else if (Std.isOfType( n.ward, TanneryWard ) || Std.isOfType( n.ward, Slum ) || Std.isOfType( n.ward, HarborWard ))
				score += 20.0;
		}
		var area = Math.abs( patch.shape.square );
		if (area < 60.0) score += 25.0;
		return score + patch.shape.distance( model.center ) * 0.15;
	}

	override public inline function getLabel() return "Park";
}
