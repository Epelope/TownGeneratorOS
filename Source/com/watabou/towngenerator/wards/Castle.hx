package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.towngenerator.building.Patch;
import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.CurtainWall;
import com.watabou.utils.Random;

using com.watabou.utils.ArrayExtender;
using com.watabou.utils.PointExtender;

class Castle extends Ward {

	public var wall	: CurtainWall;

	public function new( model:Model, patch:Patch ) {
		super( model, patch );

		wall = new CurtainWall( true, model, [patch], patch.shape.filter(
			function( v:Point ) return model.patchByVertex( v ).some(
				function( p:Patch ) return !p.withinCity
			)
		) );
	}

	override public function createGeometry() {
		var block = patch.shape.shrinkEq( Ward.MAIN_STREET * 2 );
		if (block == null || block.length < 3 || Math.abs( block.square ) < 6.0)
			block = patch.shape.shrinkEq( Ward.MAIN_STREET );

		geometry = [];
		if (block == null || block.length < 3 || Math.abs( block.square ) < 4.0)
			return;

		var angle = Ward.longestEdgeAngle( block );
		var u = new Point( Math.cos( angle ), Math.sin( angle ) );
		var n = new Point( -u.y, u.x );

		var keep = Ward.fitRectInPoly( block, angle, 10.5, 6.2, 2.2, 1.6, null, model );
		if (keep == null) return;

		geometry.push( keep );

		var kc = keep.centroid;
		var halfU = 0.0;
		var halfN = 0.0;
		for (v in keep) {
			var rel = v.subtract( kc );
			halfU = Math.max( halfU, Math.abs( rel.dot( u ) ) );
			halfN = Math.max( halfN, Math.abs( rel.dot( n ) ) );
		}

		// Attached orthogonal hall / bailey wings
		var wingW = Math.max( 1.8, halfU * 0.72 );
		var wingH = Math.max( 1.6, halfN * 0.95 );
		var sideSign = Random.bool( 0.5 ) ? 1.0 : -1.0;

		var wingCandidates = [
			kc.add( u.scale( halfU * 0.48 ) ).add( n.scale( sideSign * (halfN + wingH * 0.38) ) ),
			kc.add( u.scale( -halfU * 0.48 ) ).add( n.scale( -sideSign * (halfN + wingH * 0.38) ) )
		];

		for (wp in wingCandidates) {
			if (Random.bool( 0.25 )) continue;
			var wing = Polygon.rect( wingW, wingH );
			wing.rotate( angle );
			wing.offset( wp );
			if (Ward.rectFitsPoly( block, wing ))
				geometry.push( wing );
		}

		// Corner keep turrets (octagonal or square)
		var turretR = Math.max( 0.9, Math.min( 1.65, Math.min( halfU, halfN ) * 0.55 ) );
		var useOctagon = Random.bool( 0.5 );
		for (su in [-1.0, 1.0]) {
			for (sn in [-1.0, 1.0]) {
				var tPos = kc.add( u.scale( su * halfU * 0.92 ) ).add( n.scale( sn * halfN * 0.92 ) );
				var turret = useOctagon ?
					Polygon.regular( 8, turretR ) :
					Polygon.rect( turretR * 1.6, turretR * 1.6 );
				turret.rotate( useOctagon ? (angle + Math.PI / 8) : angle );
				turret.offset( tPos );
				if (Ward.rectFitsPoly( block, turret ))
					geometry.push( turret );
			}
		}
	}

	override public inline function getLabel() return "Castle";
}
