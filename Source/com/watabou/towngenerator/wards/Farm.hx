package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.utils.Random;
import com.watabou.geom.Polygon;
import com.watabou.geom.GeomUtils;
import com.watabou.towngenerator.building.Building;
import com.watabou.towngenerator.building.Crops;

using com.watabou.utils.ArrayExtender;
using com.watabou.utils.PointExtender;

class Farm extends Ward {

	// Each field grows one crop (an id from Crops), its rows running at angle
	public var fields		: Array<{shape:Polygon, tint:Int, crop:String, angle:Float}>;
	public var hedgerows	: Array<{a:Point, b:Point}>;
	public var furrows		: Array<{a:Point, b:Point}>;
	public var hedges		: Array<{p:Point, r:Float, isOrchard:Bool}>;
	// Grass yard around the farmhouse and barns
	public var yard			: Null<Polygon>;

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		fields = [];
		hedgerows = [];
		furrows = [];
		hedges = [];
		yard = null;
		if (block == null || block.length < 3 || Math.abs( block.square ) < 4.0)
			return;

		// 1. Subdivide the irregular Farm block into a dense mosaic of 6-18 organic agricultural parcels
		var parcels:Array<Polygon> = [new Polygon( [for (v in block) v.clone()] )];
		for (_ in 0...7) {
			var nextParcels:Array<Polygon> = [];
			var didSplit = false;
			for (p in parcels) {
				var area = Math.abs( p.square );
				if (area >= 55.0 && nextParcels.length + parcels.length < 12) {
					var ang = Ward.longestEdgeAngle( p ) + Math.PI * 0.5 + (Random.float() - 0.5) * 0.34;
					var dir = new Point( Math.cos( ang ), Math.sin( ang ) );
					var perp = new Point( -dir.y, dir.x );
					var c = p.centroid.add( perp.scale( (Random.float() - 0.5) * Math.sqrt( area ) * 0.26 ) );
					var cutA = c.subtract( dir.scale( 80.0 ) );
					var cutB = c.add( dir.scale( 80.0 ) );
					var halves = p.cut( cutA, cutB, 0.75 );
					if (halves != null && halves.length == 2 &&
						Math.abs( halves[0].square ) >= 20.0 && Math.abs( halves[1].square ) >= 20.0) {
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
		yard = roundCorners( homePoly );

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
			if (Ward.rectFitsPoly( homePoly, cand ) && Ward.polyClearsRiver( model, cand ) && Ward.polyClearsTowers( model, cand ) && Ward.clearsFortifications( model, cand )) {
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

				if (Ward.rectFitsPoly( homePoly, barn ) && Ward.polyClearsRiver( model, barn ) && Ward.polyClearsTowers( model, barn ) && Ward.clearsFortifications( model, barn )) {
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
			// Rounded, organic field outline (corners cut twice), as fields follow the lie of the land
			var fp = roundCorners( roundCorners( parcels[pi] ) );
			if (!Ward.polyClearsRiver( model, fp )) continue;
			// no field is ploughed over the lighthouse ground
			if (Lambda.exists( model.lighthouseGround(), function( lg ) return Ward.polysOverlap( fp, lg, 0.6 ) )) continue;
			// A field stops at the roadside: pulled back from a road that cuts its corner, or left
			// as rough grazing if the road runs through it
			// (far enough that the hedge along its edge stays off the road too)
			if (!Ward.clearsWays( model, fp, -HEDGE_REACH )) {
				var pulled = parcels[pi].shrinkEq( Ward.MAIN_STREET * 1.1 );
				if (pulled == null || pulled.length < 3 || Math.abs( pulled.square ) < 8) continue;
				fp = roundCorners( roundCorners( pulled ) );
				if (!Ward.clearsWays( model, fp, -HEDGE_REACH )) continue;
			}

			var tint = (pi * 3 + Random.int( 0, 6 )) % 6;
			// Neighbouring fields of one farm grow different things
			var crop = Crops.pick( model.cropMix );
			if (fields.length > 0 && crop == fields[fields.length - 1].crop)
				crop = Crops.pick( model.cropMix );
			var rowAngle = Ward.longestEdgeAngle( fp ) + (Random.bool( 0.25 ) ? Math.PI * 0.5 : 0.0);
			fields.push( {shape: fp, tint: tint, crop: crop, angle: rowAngle} );

			// Continuous bumpy green hedgerow border lines + dense overlapping bushes along every edge
			var len = fp.length;
			for (ei in 0...len) {
				var v0 = fp[ei];
				var v1 = fp[(ei + 1) % len];
				hedgerows.push( {a: v0, b: v1} );
				var eLen = Point.distance( v0, v1 );
				var nBushes = Std.int( Math.max( 1, Math.min( 24, Math.ceil( eLen / 0.8 ) ) ) );
				for (bi in 0...(nBushes + 1)) {
					var bt = bi / nBushes;
					var bp = GeomUtils.interpolate( v0, v1, bt );
					var jx = (Random.float() - 0.5) * 0.28;
					var jy = (Random.float() - 0.5) * 0.28;
					if (Random.bool( 0.85 )) {
						var hp = new Point( bp.x + jx, bp.y + jy );
						var hr = 0.38 + Random.float() * 0.34 + (Random.bool( 0.08 ) ? 0.35 : 0.0);
						// a bush grows on the field's edge: not in the road, the water or the farmhouse
						if (hedgeFits( hp, hr )) hedges.push( {p: hp, r: hr, isOrchard: false} );
					}
				}
			}

		}
	}

	// How far a field's hedge reaches out from the field's edge (the band is drawn 1.9 wide)
	static inline var HEDGE_REACH = 1.0;

	function hedgeFits( p:Point, r:Float ):Bool {
		if (model.arteries != null)
			for (art in model.arteries) for (k in 0...art.length - 1)
				if (Ward.pointToSegmentDist( p, art[k], art[k + 1] ) < com.watabou.towngenerator.building.TownAudit.ROAD_HALF + r * 0.4 + 0.1) return false;
		if (com.watabou.towngenerator.building.TownAudit.inWater( model, p, r * 0.5 + 0.1 )) return false;
		var shapes = geometry.copy();
		if (buildings != null) for (bd in buildings) shapes.push( bd.shape );
		for (g in shapes)
			if (Building.pointInPolygon( p, g ) || com.watabou.towngenerator.building.TownAudit.polyPointDist( g, p ) < r * 0.4 + 0.1) return false;
		return true;
	}

	// Chaikin corner cutting: every corner replaced by two points a quarter along its edges
	static function roundCorners( p:Polygon ):Polygon {
		var out:Array<Point> = [];
		var n = p.length;
		for (i in 0...n) {
			var a = p[i], b = p[(i + 1) % n];
			var l = Point.distance( a, b );
			var t = l > 0 ? Math.min( 0.25, 1.6 / l ) : 0.25;
			out.push( GeomUtils.interpolate( a, b, t ) );
			out.push( GeomUtils.interpolate( a, b, 1 - t ) );
		}
		return new Polygon( out );
	}

	override public inline function getLabel() return "Farm";
}
