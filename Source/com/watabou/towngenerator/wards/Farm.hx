package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.utils.Random;
import com.watabou.geom.Polygon;
import com.watabou.geom.GeomUtils;
import com.watabou.towngenerator.building.Building;

using com.watabou.utils.ArrayExtender;
using com.watabou.utils.PointExtender;

class Farm extends Ward {

	public var fields		: Array<{shape:Polygon, tint:Int}>;
	public var hedgerows	: Array<{a:Point, b:Point}>;
	public var furrows		: Array<{a:Point, b:Point}>;
	public var hedges		: Array<{p:Point, r:Float, isOrchard:Bool}>;

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		fields = [];
		hedgerows = [];
		furrows = [];
		hedges = [];
		if (block == null || block.length < 3 || Math.abs( block.square ) < 4.0)
			return;

		// 1. Subdivide the irregular Farm block into a dense mosaic of 6-18 organic agricultural parcels
		var parcels:Array<Polygon> = [new Polygon( [for (v in block) v.clone()] )];
		for (_ in 0...7) {
			var nextParcels:Array<Polygon> = [];
			var didSplit = false;
			for (p in parcels) {
				var area = Math.abs( p.square );
				if (area >= 32.0 && nextParcels.length + parcels.length < 18) {
					var ang = Ward.longestEdgeAngle( p ) + Math.PI * 0.5 + (Random.float() - 0.5) * 0.34;
					var dir = new Point( Math.cos( ang ), Math.sin( ang ) );
					var perp = new Point( -dir.y, dir.x );
					var c = p.centroid.add( perp.scale( (Random.float() - 0.5) * Math.sqrt( area ) * 0.26 ) );
					var cutA = c.subtract( dir.scale( 80.0 ) );
					var cutB = c.add( dir.scale( 80.0 ) );
					var halves = p.cut( cutA, cutB, 0.75 );
					if (halves != null && halves.length == 2 &&
						Math.abs( halves[0].square ) >= 12.0 && Math.abs( halves[1].square ) >= 12.0) {
						nextParcels.push( halves[0] );
						nextParcels.push( halves[1] );
						didSplit = true;
						continue;
					}
				}
				nextParcels.push( p );
			}
			parcels = nextParcels;
			if (!didSplit) break;
		}

		// Pick the parcel closest to city/road for the farmhouse + barns
		var farmsteadIdx = 0;
		var bestDist = Math.POSITIVE_INFINITY;
		for (i in 0...parcels.length) {
			var d = parcels[i].distance( model.center );
			if (d < bestDist) {
				bestDist = d;
				farmsteadIdx = i;
			}
		}
		var homePoly = parcels[farmsteadIdx];

		var angle = Ward.longestEdgeAngle( homePoly );
		var u = new Point( Math.cos( angle ), Math.sin( angle ) );
		var n = new Point( -u.y, u.x );

		var mainW = 3.0 + Random.float() * 1.1;
		var mainD = 1.9 + Random.float() * 0.6;
		var farmhouse:Null<Polygon> = null;

		for (_ in 0...6) {
			var anchor = GeomUtils.interpolate( homePoly.random(), homePoly.centroid, 0.45 + Random.float() * 0.45 );
			var cand = Polygon.rect( mainW, mainD );
			cand.rotate( angle );
			cand.offset( anchor );
			if (Ward.rectFitsPoly( homePoly, cand ) && Ward.polyClearsRiver( model, cand ) && Ward.polyClearsTowers( model, cand )) {
				farmhouse = cand;
				break;
			}
		}
		if (farmhouse == null)
			farmhouse = Ward.fitRectInPoly( homePoly, angle, mainW, mainD, 1.5, 1.1, null, model );

		if (farmhouse != null) {
			geometry.push( farmhouse );
			var fc = farmhouse.centroid;
			var nBarns = Random.bool( 0.65 ) ? 2 : 1;
			var offsets = [
				{ du: mainW * 0.65 + 1.1, dn: 0.4, rot: Math.PI * 0.5 },
				{ du: -mainW * 0.55 - 1.0, dn: mainD * 0.5 + 1.0, rot: 0.0 },
				{ du: 0.2, dn: -(mainD * 0.6 + 1.2), rot: 0.0 }
			];
			var added = 0;
			for (off in offsets) {
				if (added >= nBarns) break;
				var bw = 2.2 + Random.float() * 1.0;
				var bd = 1.5 + Random.float() * 0.5;
				var bPos = fc.add( u.scale( off.du ) ).add( n.scale( off.dn ) );
				var barn = Polygon.rect( bw, bd );
				barn.rotate( angle + off.rot );
				barn.offset( bPos );

				if (Ward.rectFitsPoly( homePoly, barn ) && Ward.polyClearsRiver( model, barn ) && Ward.polyClearsTowers( model, barn )) {
					var overlaps = false;
					for (other in geometry)
						if (Ward.polysOverlap( barn, other, 0.25 )) { overlaps = true; break; }
					if (!overlaps) {
						geometry.push( barn );
						added++;
					}
				}
			}
		}

		buildBuildings( 0.0, 0.0, 0.15 );

		// 2. Turn all non-farmstead parcels into richly textured plowed fields, wheat, pastures & orchards
		for (pi in 0...parcels.length) {
			if (pi == farmsteadIdx && geometry.length > 0) continue;
			var fp = parcels[pi];
			if (!Ward.polyClearsRiver( model, fp )) continue;

			var tint = (pi * 3 + Random.int( 0, 6 )) % 6;
			fields.push( {shape: fp, tint: tint} );

			// Continuous bumpy green hedgerow border lines + dense overlapping bushes along every edge
			var len = fp.length;
			for (ei in 0...len) {
				var v0 = fp[ei];
				var v1 = fp[(ei + 1) % len];
				hedgerows.push( {a: v0, b: v1} );
				var eLen = Point.distance( v0, v1 );
				var nBushes = Std.int( Math.max( 2, Math.min( 16, Math.ceil( eLen / 0.95 ) ) ) );
				for (bi in 0...(nBushes + 1)) {
					var bt = bi / nBushes;
					var bp = GeomUtils.interpolate( v0, v1, bt );
					var jx = (Random.float() - 0.5) * 0.28;
					var jy = (Random.float() - 0.5) * 0.28;
					hedges.push( {p: new Point( bp.x + jx, bp.y + jy ), r: 0.34 + Random.float() * 0.32, isOrchard: false} );
				}
			}

			// Dense parallel furrow / crop rows (or dense orchard/vineyard dot-rows) inside every field
			var inset = fp.shrinkEq( 0.38 );
			if (inset == null || inset.length < 3 || Math.abs( inset.square ) < 3.0) continue;

			var fAng = Ward.longestEdgeAngle( inset ) + (pi % 2 == 0 ? 0.0 : Math.PI * 0.5);
			var fu = new Point( Math.cos( fAng ), Math.sin( fAng ) );
			var fn = new Point( -fu.y, fu.x );
			var fc = inset.centroid;
			var bds = inset.getBounds();
			var span = Math.max( bds.width, bds.height );

			if (tint == 3 || tint == 5) {
				// Dense orchard / vineyard rows inside field
				var stepU = tint == 3 ? 1.35 : 0.95;
				var stepN = tint == 3 ? 1.35 : 1.15;
				var halfU = Std.int( Math.min( 10, span / stepU ) );
				var halfN = Std.int( Math.min( 10, span / stepN ) );
				for (iu in -halfU...(halfU + 1)) {
					for (jn in -halfN...(halfN + 1)) {
						var tp = fc.add( fu.scale( iu * stepU ) ).add( fn.scale( jn * stepN ) );
						if (Building.pointInPolygon( tp, inset ))
							hedges.push( {p: tp, r: tint == 3 ? (0.34 + Random.float() * 0.14) : 0.24, isOrchard: true} );
					}
				}
			} else {
				// Dense hand-drawn parallel plow/crop furrow lines across all soil, wheat & pasture fields
				var spacing = tint == 0 ? 0.52 : (tint == 1 ? 0.62 : 0.72);
				var halfN = Std.int( Math.min( 22, span / spacing ) );
				for (k in -halfN...(halfN + 1)) {
					var p0 = fc.add( fn.scale( k * spacing ) ).subtract( fu.scale( span ) );
					var p1 = fc.add( fn.scale( k * spacing ) ).add( fu.scale( span ) );
					var seg = Building.clipSegment( p0, p1, inset, null, 0.04 );
					if (seg != null && seg.length >= 0.8)
						furrows.push( {a: seg.start, b: seg.end} );
				}
			}
		}
	}

	override public inline function getLabel() return "Farm";
}
