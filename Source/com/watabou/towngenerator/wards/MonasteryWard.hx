package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

using com.watabou.utils.PointExtender;

class MonasteryWard extends Ward {

	public var garth		: Null<Polygon>;
	public var garthTrees	: Array<Polygon>;

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		garth = null;
		garthTrees = [];
		if (block == null || block.length < 3 || Math.abs( block.square ) < 8.0)
			return;

		var angle = Ward.longestEdgeAngle( block );
		var u = new Point( Math.cos( angle ), Math.sin( angle ) );
		var n = new Point( -u.y, u.x );

		// Fit main cloister quadrangle footprint
		var quad = Ward.fitRectInPoly( block, angle, 11.5, 9.0, 4.5, 4.0, null, model );
		if (quad == null) return;

		var qc = quad.centroid;
		var halfU = 0.0;
		var halfN = 0.0;
		for (v in quad) {
			var rel = v.subtract( qc );
			halfU = Math.max( halfU, Math.abs( rel.dot( u ) ) );
			halfN = Math.max( halfN, Math.abs( rel.dot( n ) ) );
		}

		// Build hollow cloister garth + 4 enclosing monastic wings (chapel + refectory + dormitory + infirmary)
		var wingDepth = Math.min( 2.4, Math.min( halfU, halfN ) * 0.45 );
		var innerW = (halfU - wingDepth) * 2.0;
		var innerH = (halfN - wingDepth) * 2.0;

		if (innerW >= 2.0 && innerH >= 2.0) {
			garth = Polygon.rect( innerW, innerH );
			garth.rotate( angle );
			garth.offset( qc );

			// North abbey chapel wing (slightly wider/taller)
			var chapelD = wingDepth * 1.15;
			var chapel = Polygon.rect( halfU * 2.0, chapelD );
			chapel.rotate( angle );
			chapel.offset( qc.add( n.scale( halfN - chapelD * 0.5 ) ) );
			if (Ward.rectFitsPoly( block, chapel )) geometry.push( chapel );

			// South refectory wing
			var south = Polygon.rect( halfU * 2.0, wingDepth );
			south.rotate( angle );
			south.offset( qc.subtract( n.scale( halfN - wingDepth * 0.5 ) ) );
			if (Ward.rectFitsPoly( block, south )) geometry.push( south );

			// East & West cloister wings
			var sideH = Math.max( 1.2, innerH );
			var east = Polygon.rect( wingDepth, sideH );
			east.rotate( angle );
			east.offset( qc.add( u.scale( halfU - wingDepth * 0.5 ) ) );
			if (Ward.rectFitsPoly( block, east )) geometry.push( east );

			var west = Polygon.rect( wingDepth, sideH );
			west.rotate( angle );
			west.offset( qc.subtract( u.scale( halfU - wingDepth * 0.5 ) ) );
			if (Ward.rectFitsPoly( block, west )) geometry.push( west );

			// 2-4 manicured trees inside the cloister garth
			var treeR = Math.max( 0.45, Math.min( 0.85, Math.min( innerW, innerH ) * 0.18 ) );
			for (su in [-0.28, 0.28]) {
				for (sn in [-0.28, 0.28]) {
					if (Random.bool( 0.25 )) continue;
					var t = Polygon.circle( treeR );
					t.offset( qc.add( u.scale( innerW * su ) ).add( n.scale( innerH * sn ) ) );
					garthTrees.push( t );
				}
			}
		} else {
			geometry.push( quad );
		}

		var avoid = geometry.copy();
		if (garth != null) avoid.push( garth );
		spawnHeroStructures( block, "MonasteryWard", avoid, 2 );
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		if (!patch.withinCity)
			return Math.POSITIVE_INFINITY;

		// Prefer quiet edge or riverside (for Hôtel-Dieu / Abbey) away from Market/Arena
		var score = 0.0;
		for (n in model.getNeighbours( patch )) {
			if (n.ward != null && (Std.isOfType( n.ward, Market ) || Std.isOfType( n.ward, ArenaWard )))
				score += 40.0;
			if (!n.withinCity)
				score -= 8.0;
		}
		if (model.river != null && model.river.length >= 2) {
			var dR = model.distToRiver( patch.shape.center );
			if (dR < 18.0) score -= 12.0;
		}
		return score + patch.shape.distance( model.center ) * 0.3;
	}

	override public inline function getLabel() return "Abbey";
}
