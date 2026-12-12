package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.TownAudit;
import com.watabou.towngenerator.building.Patch;

using com.watabou.utils.PointExtender;

class HarborWard extends Ward {

	public var piers : Array<Polygon>;

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		piers = [];
		if (block == null || block.length < 3 || Math.abs( block.square ) < 4.0)
			return;

		// Find waterfront edge (bordering waterbody) or outer edge (bordering non-city)
		var edgeV0:Point = null;
		var edgeV1:Point = null;
		var hasWaterEdge = false;

		if (model.waterbody != null && model.waterbody.length > 0) {
			var bestWaterLen = -1.0;
			patch.shape.forEdge( function( p0:Point, p1:Point ) {
				for (w in model.waterbody)
					if (w.shape.findEdge( p1, p0 ) != -1) {
						var len = Point.distance( p0, p1 );
						if (len > bestWaterLen) {
							bestWaterLen = len;
							edgeV0 = p0;
							edgeV1 = p1;
							hasWaterEdge = true;
						}
						break;
					}
			} );
		}

		if (edgeV0 == null) {
			var bestLen = -1.0;
			patch.shape.forEdge( function( p0:Point, p1:Point ) {
				var n = model.getNeighbour( patch, p0 );
				if (n == null || !n.withinCity) {
					var len = Point.distance( p0, p1 );
					if (len > bestLen) {
						bestLen = len;
						edgeV0 = p0;
						edgeV1 = p1;
					}
				}
			} );
		}

		// Fallback to longest edge of the block
		if (edgeV0 == null) {
			var bestLen = -1.0;
			block.forEdge( function( p0:Point, p1:Point ) {
				var len = Point.distance( p0, p1 );
				if (len > bestLen) {
					bestLen = len;
					edgeV0 = p0;
					edgeV1 = p1;
				}
			} );
		}

		// Place clean rectangular waterfront warehouses inside block
		var heroBounds = spawnHeroStructures( block, "HarborWard" );
		var placed:Array<Polygon> = [];
		if (Math.abs( block.square ) > 420) {
			placed = Ward.createStreetBuildings( block, 48, 0.15, 0.35, 0.12, Ward.ALLEY * 1.5, model, heroBounds, blocks, 1 );
		} else {
			var blockCenter = block.centroid;

			function overlapsAny( cand:Polygon ):Bool {
				for (other in placed)
					if (Ward.polysOverlap( cand, other ))
						return true;
				for (hb in heroBounds)
					if (Ward.polysOverlap( cand, hb, 0.25 ))
						return true;
				return false;
			}

			block.forEdge( function( p0:Point, p1:Point ) {
				var edgeVec = p1.subtract( p0 );
				var edgeLen = edgeVec.length;
				if (edgeLen < 2.8) return;

				var u = edgeVec.clone();
				u.normalize( 1.0 );
				var ang = Math.atan2( u.y, u.x );
				var n = new Point( -u.y, u.x );
				var mid = new Point( (p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5 );
				if ((blockCenter.x - mid.x) * n.x + (blockCenter.y - mid.y) * n.y < 0)
					n = new Point( -n.x, -n.y );

				var cursor = 0.45;
				while (cursor + 2.4 <= edgeLen - 0.45) {
					var w = Math.min( edgeLen - 0.45 - cursor, 3.8 + Random.float() * 2.4 );
					var d = 2.2 + Random.float() * 1.1;
					if (w < 2.2) break;

					var didPlace = false;
					var usedW = w;
					var pos = p0.add( u.scale( cursor + w * 0.5 ) ).add( n.scale( d * 0.5 + 0.25 ) );
					var wh = Polygon.rect( w, d );
					wh.rotate( ang );
					wh.offset( pos );

					if (Ward.rectFitsPoly( block, wh ) && Ward.polyClearsTowers( model, wh ) && !overlapsAny( wh )) {
						placed.push( wh );
						didPlace = true;
					} else {
						var d2 = Math.max( 1.4, d * 0.68 );
						var w2 = w * 0.85;
						var pos2 = p0.add( u.scale( cursor + w2 * 0.5 ) ).add( n.scale( d2 * 0.5 + 0.25 ) );
						var wh2 = Polygon.rect( w2, d2 );
						wh2.rotate( ang );
						wh2.offset( pos2 );
						if (Ward.rectFitsPoly( block, wh2 ) && Ward.polyClearsTowers( model, wh2 ) && !overlapsAny( wh2 )) {
							placed.push( wh2 );
							didPlace = true;
							usedW = w2;
						}
					}

					cursor += didPlace ? (usedW + 0.55) : 0.8;
				}
			} );
		}

		if (placed.length == 0) {
			var fallback = Ward.fitRectInPoly( block, Ward.longestEdgeAngle( block ), 6.0, 3.8, 1.4, 1.1, null, model );
			// not on top of a landmark that already stands here
			if (fallback != null && !Lambda.exists( heroBounds, function( hb ) return Ward.polysOverlap( fallback, hb, 0.25 ) ))
				placed.push( fallback );
		}

		geometry = placed;
		buildBuildings( 0.0, 0.0, 0.15 );

		// Extend 2-5 timber piers into the waterbody along the waterfront edge
		if (hasWaterEdge && edgeV0 != null && edgeV1 != null) {
			var dir = edgeV1.subtract( edgeV0 );
			var edgeLen = dir.length;
			var angle = Math.atan2( dir.y, dir.x );

			// Outward normal pointing away from patch centroid
			var mid = GeomUtils.interpolate( edgeV0, edgeV1, 0.5 );
			// Out to sea is the side the water is on (a long shore patch's centre can lie either way)
			var normal = dir.rotate90().norm( 1.0 );
			if (TownAudit.inWater( model, mid.add( normal.scale( 2.0 ) ), 0 ) == TownAudit.inWater( model, mid.subtract( normal.scale( 2.0 ) ), 0 )) {
				if (GeomUtils.scalar( normal.x, normal.y, mid.x - patch.shape.centroid.x, mid.y - patch.shape.centroid.y ) < 0)
					normal.scaleEq( -1 );
			} else if (!TownAudit.inWater( model, mid.add( normal.scale( 2.0 ) ), 0 ))
				normal.scaleEq( -1 );

			var nPiers = edgeLen > 20 ? 5 : (edgeLen > 14 ? 4 : (edgeLen > 9 ? 3 : 2));
			var pierLen = Math.max( 3.5, Math.min( 6.0, edgeLen * 0.28 ) );
			var pierWidth = 0.75 + Random.float() * 0.45;

			for (i in 0...nPiers) {
				var t = (i + 1) / (nPiers + 1);
				var base = GeomUtils.interpolate( edgeV0, edgeV1, t );
				var thisLen = pierLen * (0.85 + Random.float() * 0.30);
				var pier = Polygon.rect( pierWidth, thisLen );
				pier.rotate( angle );
				pier.offset( new Point( base.x + normal.x * (thisLen * 0.42), base.y + normal.y * (thisLen * 0.42) ) );
				// a pier runs out into the water
				var tip = base.add( normal.scale( thisLen * 0.84 ) );
				if (Ward.polyClearsRiver( model, pier ) && Ward.polyClearsTowers( model, pier ) && TownAudit.inWater( model, tip, 0.2 ))
					piers.push( pier );
			}

			// If this HarborWard is an offshore island, add 2 extra piers on a secondary water edge too
			if (model.harborIsland == patch) {
				var secV0:Point = null;
				var secV1:Point = null;
				var secLen = -1.0;
				patch.shape.forEdge( function( p0:Point, p1:Point ) {
					if (p0 == edgeV0 && p1 == edgeV1) return;
					var len = Point.distance( p0, p1 );
					if (len > secLen) { secLen = len; secV0 = p0; secV1 = p1; }
				} );
				if (secV0 != null && secLen >= 6.0) {
					var sDir = secV1.subtract( secV0 );
					var sAng = Math.atan2( sDir.y, sDir.x );
					var sMid = GeomUtils.interpolate( secV0, secV1, 0.5 );
					var sNorm = sDir.rotate90().norm( 1.0 );
					if (GeomUtils.scalar( sNorm.x, sNorm.y, sMid.x - patch.shape.centroid.x, sMid.y - patch.shape.centroid.y ) < 0)
						sNorm.scaleEq( -1 );
					for (t in [0.35, 0.65]) {
						var base = GeomUtils.interpolate( secV0, secV1, t );
						var pLen = Math.max( 3.2, Math.min( 5.0, secLen * 0.25 ) );
						var pier = Polygon.rect( 0.9, pLen );
						pier.rotate( sAng );
						pier.offset( new Point( base.x + sNorm.x * (pLen * 0.42), base.y + sNorm.y * (pLen * 0.42) ) );
						var sTip = base.add( sNorm.scale( pLen * 0.84 ) );
						if (Ward.polyClearsRiver( model, pier ) && Ward.polyClearsTowers( model, pier ) && TownAudit.inWater( model, sTip, 0.2 ))
							piers.push( pier );
					}
				}
			}
		}
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		if (!patch.withinCity)
			return Math.POSITIVE_INFINITY;

		var isOuter = false;
		for (n in model.getNeighbours( patch ))
			if (!n.withinCity && !n.withinWater) {
				isOuter = true;
				break;
			}

		if (model.waterbody != null && model.waterbody.length > 0) {
			for (w in model.waterbody)
				if (patch.shape.borders( w.shape )) {
					// Prefer outer coastal headlands/edges rather than deep central bays
					var dCenter = patch.shape.distance( model.center );
					return (isOuter ? 0.0 : 50.0) - dCenter * 0.5;
				}
			return Math.POSITIVE_INFINITY;
		}

		// Fallback when no waterbody: prefer riverfront outer-edge patches
		if (model.river != null && model.river.length >= 2 && isOuter) {
			return model.distToRiver( patch.shape.center );
		}

		return isOuter ?
			1.0 / Math.max( 1.0, Math.abs( patch.shape.square ) ) :
			patch.shape.distance( model.center ) * 10;
	}

	override public inline function getLabel() return "Harbor";
}
