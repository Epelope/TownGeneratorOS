package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Cutter;
import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

using com.watabou.utils.ArrayExtender;

class UniversityWard extends Ward {

	override public function createGeometry() {
		var block = getCityBlock();
		var thickness = Math.max( 1.5, Math.min( 4.0, Math.sqrt( Math.abs( block.square ) ) * 0.18 ) );
		var quad = Cutter.ring( block, thickness );

		geometry = quad.length > 0 ? quad : Ward.createOrthoBuilding( block, 40, 0.8 );

		// Add 1-2 circular or octagonal tower polygons
		var nTowers = Random.bool( 0.5 ) ? 2 : 1;
		var towerR = Math.max( 1.2, Math.min( 2.8, Math.sqrt( Math.abs( block.square ) ) * 0.1 ) );
		var center = block.centroid;

		for (i in 0...nTowers) {
			var tower = Random.bool( 0.5 ) ?
				Polygon.regular( 8, towerR ) :
				Polygon.circle( towerR );

			var anchor = block.random();
			var pos = GeomUtils.interpolate( center, anchor, 0.25 + Random.float() * 0.25 );
			tower.offset( pos );
			geometry.push( tower );
		}
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		if (!patch.withinCity || (model.wall != null && !patch.withinWalls))
			return Math.POSITIVE_INFINITY;

		var ref = model.plaza != null ? model.plaza.shape.center : model.center;
		return patch.shape.distance( ref ) / Math.max( 1.0, Math.sqrt( Math.abs( patch.shape.square ) ) );
	}

	override public inline function getLabel() return "University";
}
