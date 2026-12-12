package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

using com.watabou.utils.PointExtender;

class UniversityWard extends Ward {

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		if (block == null || block.length < 3 || Math.abs( block.square ) < 4.0)
			return;

		var angle = Ward.longestEdgeAngle( block );
		var u = new Point( Math.cos( angle ), Math.sin( angle ) );
		var n = new Point( -u.y, u.x );

		var mainHall = Ward.fitRectInPoly( block, angle, 9.5, 4.2, 2.2, 1.5, null, model );
		if (mainHall == null) return;

		geometry.push( mainHall );

		// Measure mainHall dimensions in (u, n) basis
		var mc = mainHall.centroid;
		var halfU = 0.0;
		var halfN = 0.0;
		for (v in mainHall) {
			var rel = v.subtract( mc );
			halfU = Math.max( halfU, Math.abs( rel.dot( u ) ) );
			halfN = Math.max( halfN, Math.abs( rel.dot( n ) ) );
		}

		// Add 1-2 perpendicular quadrangle wings to form an L- or U-shaped college quad
		var wingLen = Math.max( 2.2, Math.min( 5.5, halfU * 0.95 ) );
		var wingWid = Math.max( 1.5, Math.min( 2.8, halfN * 1.1 ) );
		var sideSign = Random.bool( 0.5 ) ? 1.0 : -1.0;

		for (endSign in [-1.0, 1.0]) {
			if (endSign > 0 && Random.bool( 0.35 )) continue;
			var wPos = mc.add( u.scale( endSign * (halfU - wingWid * 0.5) ) ).add( n.scale( sideSign * (halfN + wingLen * 0.4) ) );
			var wing = Polygon.rect( wingWid, wingLen );
			wing.rotate( angle );
			wing.offset( wPos );
			if (Ward.rectFitsPoly( block, wing ) && Ward.polyClearsRiver( model, wing )) {
				geometry.push( wing );
			} else {
				var smallWing = Polygon.rect( wingWid * 0.85, wingLen * 0.65 );
				smallWing.rotate( angle );
				smallWing.offset( mc.add( u.scale( endSign * (halfU - wingWid * 0.45) ) ).add( n.scale( sideSign * (halfN + wingLen * 0.25) ) ) );
				if (Ward.rectFitsPoly( block, smallWing ) && Ward.polyClearsRiver( model, smallWing ))
					geometry.push( smallWing );
			}
		}

		// Add 1-2 circular or octagonal observatory/bell towers anchored to hall corners
		var nTowers = Random.bool( 0.5 ) ? 2 : 1;
		var towerR = Math.max( 1.1, Math.min( 2.0, Math.min( halfU, halfN ) * 0.65 ) );
		var corners = [
			mc.add( u.scale( halfU * 0.85 ) ).add( n.scale( -sideSign * halfN * 0.85 ) ),
			mc.add( u.scale( -halfU * 0.85 ) ).add( n.scale( -sideSign * halfN * 0.85 ) ),
			mc.add( u.scale( halfU * 0.85 ) ).add( n.scale( sideSign * halfN * 0.85 ) )
		];

		var addedTowers = 0;
		for (cPt in corners) {
			if (addedTowers >= nTowers) break;
			var tower = Random.bool( 0.5 ) ?
				Polygon.regular( 8, towerR ) :
				Polygon.circle( towerR );
			tower.offset( cPt );
			if (Ward.rectFitsPoly( block, tower ) && Ward.polyClearsRiver( model, tower )) {
				geometry.push( tower );
				addedTowers++;
			}
		}

		spawnHeroStructures( block, "UniversityWard", geometry, 2 );
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		if (!patch.withinCity || (model.wall != null && !patch.withinWalls))
			return Math.POSITIVE_INFINITY;

		var ref = model.plaza != null ? model.plaza.shape.center : model.center;
		return patch.shape.distance( ref ) / Math.max( 1.0, Math.sqrt( Math.abs( patch.shape.square ) ) );
	}

	override public inline function getLabel() return "University";
}
