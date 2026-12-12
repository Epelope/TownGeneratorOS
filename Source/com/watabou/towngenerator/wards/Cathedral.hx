package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Patch;
import com.watabou.towngenerator.building.Model;

using com.watabou.utils.PointExtender;

class Cathedral extends Ward {

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		if (block == null || block.length < 3 || Math.abs( block.square ) < 4.0)
			return;

		var angle = Ward.longestEdgeAngle( block );
		if (model.plaza != null) {
			patch.shape.forEdge( function( p0:Point, p1:Point ) {
				if (model.plaza.shape.findEdge( p1, p0 ) != -1) {
					angle = Math.atan2( p1.y - p0.y, p1.x - p0.x ) + Math.PI * 0.5;
				}
			} );
		}

		var u = new Point( Math.cos( angle ), Math.sin( angle ) );
		var n = new Point( -u.y, u.x );

		var nave = Ward.fitRectInPoly( block, angle, 12.5, 4.0, 2.2, 1.4, null, model );
		if (nave == null) return;

		geometry.push( nave );

		var nc = nave.centroid;
		var halfU = 0.0;
		var halfN = 0.0;
		for (v in nave) {
			var rel = v.subtract( nc );
			halfU = Math.max( halfU, Math.abs( rel.dot( u ) ) );
			halfN = Math.max( halfN, Math.abs( rel.dot( n ) ) );
		}

		// Orient nave so the longer axis is u
		if (halfN > halfU) {
			var tmpU = u;
			u = n;
			n = new Point( -tmpU.x, -tmpU.y );
			var tmp = halfU;
			halfU = halfN;
			halfN = tmp;
			angle += Math.PI * 0.5;
		}

		// Perpendicular transept forming a classic Latin cross
		var crossingShift = Random.bool( 0.5 ) ? halfU * 0.22 : -halfU * 0.22;
		var crossCenter = nc.add( u.scale( crossingShift ) );
		var placedTransept = false;

		for (shift in [crossingShift, 0.0]) {
			if (placedTransept) break;
			var cc = nc.add( u.scale( shift ) );
			for (scale in [1.0, 0.85, 0.72, 0.58]) {
				var tW = Math.max( 1.2, halfN * 1.55 * scale );
				var tH = Math.max( 2.4, halfU * 1.45 * scale );
				if (tH <= halfN * 2.25) continue;
				var transept = Polygon.rect( tW, tH );
				transept.rotate( angle );
				transept.offset( cc );
				if (Ward.rectFitsPoly( block, transept ) && Ward.polyClearsRiver( model, transept )) {
					geometry.push( transept );
					crossCenter = cc;
					placedTransept = true;
					break;
				}
			}
		}

		// Crossing dome / rotunda
		var domeR = Math.max( 1.0, Math.min( 2.2, halfN * 1.15 ) );
		var dome = Polygon.regular( 8, domeR );
		dome.offset( crossCenter );
		if (Ward.rectFitsPoly( block, dome ) && Ward.polyClearsRiver( model, dome ))
			geometry.push( dome );
	}

	public static function rateLocation( model:Model, patch:Patch ):Float
		// Ideally the main temple should overlook the plaza,
		// otherwise it should be as close to the plaza as possible
		return if (model.plaza != null && patch.shape.borders( model.plaza.shape ))
			-1/patch.shape.square
		else
			patch.shape.distance( model.plaza != null ? model.plaza.shape.center : model.center ) * patch.shape.square;

	override public inline function getLabel() return "Temple";
}
