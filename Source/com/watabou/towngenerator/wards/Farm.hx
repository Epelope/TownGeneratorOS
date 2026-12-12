package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.utils.Random;
import com.watabou.geom.Polygon;
import com.watabou.geom.GeomUtils;

using com.watabou.utils.ArrayExtender;
using com.watabou.utils.PointExtender;

class Farm extends Ward {

	public var fields		: Array<{shape:Polygon, tint:Int}>;
	public var hedgerows	: Array<{a:Point, b:Point}>;

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		fields = [];
		hedgerows = [];
		if (block == null || block.length < 3 || Math.abs( block.square ) < 4.0)
			return;

		var angle = Ward.longestEdgeAngle( block );
		var u = new Point( Math.cos( angle ), Math.sin( angle ) );
		var n = new Point( -u.y, u.x );

		var mainW = 3.2 + Random.float() * 1.2;
		var mainD = 2.0 + Random.float() * 0.7;
		var farmhouse:Null<Polygon> = null;

		for (_ in 0...6) {
			var anchor = GeomUtils.interpolate( block.random(), block.centroid, 0.4 + Random.float() * 0.45 );
			var cand = Polygon.rect( mainW, mainD );
			cand.rotate( angle );
			cand.offset( anchor );
			if (Ward.rectFitsPoly( block, cand ) && Ward.polyClearsRiver( model, cand ) && Ward.polyClearsTowers( model, cand )) {
				farmhouse = cand;
				break;
			}
		}

		if (farmhouse == null) {
			farmhouse = Ward.fitRectInPoly( block, angle, mainW, mainD, 1.5, 1.1, null, model );
		}

		if (farmhouse != null) {
			geometry.push( farmhouse );
			var fc = farmhouse.centroid;

			// Add 1-2 rectangular barns/outbuildings around the farmyard
			var nBarns = Random.bool( 0.65 ) ? 2 : 1;
			var offsets = [
				{ du: mainW * 0.65 + 1.2, dn: 0.4, rot: Math.PI * 0.5 },
				{ du: -mainW * 0.55 - 1.1, dn: mainD * 0.5 + 1.1, rot: 0.0 },
				{ du: 0.2, dn: -(mainD * 0.6 + 1.3), rot: 0.0 }
			];
			var added = 0;
			for (off in offsets) {
				if (added >= nBarns) break;
				var bw = 2.4 + Random.float() * 1.1;
				var bd = 1.6 + Random.float() * 0.6;
				var bPos = fc.add( u.scale( off.du ) ).add( n.scale( off.dn ) );
				var barn = Polygon.rect( bw, bd );
				barn.rotate( angle + off.rot );
				barn.offset( bPos );

				if (Ward.rectFitsPoly( block, barn )) {
					var overlaps = false;
					for (other in geometry) {
						if (Ward.polysOverlap( barn, other )) {
							overlaps = true;
							break;
						}
					}
					if (!overlaps) {
						geometry.push( barn );
						added++;
					}
				}
			}
		}

		buildBuildings( 0.0, 0.0, 0.15 );

		// Subdivide outer farm block into patchwork field strips & hedgerows
		var area = Math.abs( block.square );
		if (area >= 24.0) {
			var bds = block.getBounds();
			var span = Math.max( bds.width, bds.height );
			var stripW = 3.2 + Random.float() * 1.4;
			var stripD = 4.6 + Random.float() * 2.2;
			var c = block.centroid;
			var nU = Std.int( Math.min( 6, Math.max( 2, span / stripW ) ) );
			var nN = Std.int( Math.min( 5, Math.max( 2, span / stripD ) ) );

			for (iu in -nU...(nU + 1)) {
				for (jn in -nN...(nN + 1)) {
					var fp = c.add( u.scale( iu * (stripW + 0.35) ) ).add( n.scale( jn * (stripD + 0.35) ) );
					var rect = Polygon.rect( stripW, stripD );
					rect.rotate( angle );
					rect.offset( fp );
					if (!Ward.rectFitsPoly( block, rect ) || !Ward.polyClearsRiver( model, rect )) continue;

					var hitsBuilding = false;
					for (g in geometry) {
						if (Ward.polysOverlap( rect, g, 0.45 )) { hitsBuilding = true; break; }
					}
					if (hitsBuilding) continue;

					var tint = (iu + jn * 2 + 100) % 4;
					fields.push( {shape: rect, tint: tint} );
					hedgerows.push( {a: rect[0], b: rect[1]} );
					if (Random.bool( 0.55 ))
						hedgerows.push( {a: rect[1], b: rect[2]} );
				}
			}
		}
	}

	override public inline function getLabel() return "Farm";
}
