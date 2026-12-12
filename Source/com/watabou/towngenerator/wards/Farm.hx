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

	// For viewing: build every farmhouse as this type
	public static var forceType:Null<String> = null;

	// Each field grows one crop (an id from Crops), its rows running at angle
	public var fields		: Array<{shape:Polygon, tint:Int, crop:String, angle:Float}>;
	public var hedgerows	: Array<{a:Point, b:Point}>;
	public var furrows		: Array<{a:Point, b:Point}>;
	public var hedges		: Array<{p:Point, r:Float, isOrchard:Bool}>;
	// Grass yard around the farmhouse and barns
	public var yard			: Null<Polygon>;
	// Which of Building.FARMHOUSE_TYPES the farmhouse is
	public var houseType	: String;
	// The farmhouse's porch, stair, dormer, midden, chimneys and so on
	public var features		: Array<com.watabou.towngenerator.building.Building.FarmFeature>;
	// Lean-to sheds against the barns: the shed and the barn wall it leans on
	public var leanTos		: Array<{shape:Polygon, wallA:Point, wallB:Point}>;
	// Things standing about the yard: woodpile, barrels, haystack, cart, well, crates
	public var props		: Array<{p:Point, kind:String, ang:Float, size:Float}>;

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		fields = [];
		hedgerows = [];
		furrows = [];
		hedges = [];
		yard = null;
		features = [];
		houseType = Building.FARMHOUSE_TYPES[Random.int( 0, Building.FARMHOUSE_TYPES.length )];
		if (forceType != null) houseType = forceType;
		leanTos = [];
		props = [];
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
		// Each lot's centre, long axis and size, to raise the buildings on
		var frames = new Map<Polygon, {c:Point, ang:Float, l:Float, d:Float, house:Bool}>();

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
			frames.set( farmhouse, lotFrame( farmhouse, true ) );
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
						frames.set( barn, lotFrame( barn, false ) );
						added++;
					}
				}
			}
		}

		raiseFarmBuildings( frames, homePoly );
		if (yard != null) placeProps( homePoly );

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

	// Centre, long axis and size of a rectangular lot
	static function lotFrame( lot:Polygon, house:Bool ):{c:Point, ang:Float, l:Float, d:Float, house:Bool} {
		var e0 = lot[1].subtract( lot[0] ), e1 = lot[2].subtract( lot[1] );
		var long = e0.length >= e1.length ? e0 : e1;
		return {c: lot.centroid, ang: Math.atan2( long.y, long.x ), l: Math.max( e0.length, e1.length ), d: Math.min( e0.length, e1.length ), house: house};
	}

	// The farmhouse and barns, each inside its lot (so the gaps between them stay as laid out):
	// a hipped house with a gabled front wing and a porch, gabled barns with lean-to sheds
	function raiseFarmBuildings( frames:Map<Polygon, {c:Point, ang:Float, l:Float, d:Float, house:Bool}>, homePoly:Polygon ):Void {
		buildings = [];
		var kept:Array<Polygon> = [];
		var yc = homePoly.centroid;
		for (lot in geometry) {
			var f = frames.get( lot );
			if (f == null) continue;
			var u = new Point( Math.cos( f.ang ), Math.sin( f.ang ) );
			var n = new Point( -u.y, u.x );
			// the front faces the yard
			if (yc.subtract( f.c ).dot( n ) < 0) n = n.scale( -1 );
			var extra:Array<Polygon> = [];
			var b:Building;
			var lean = null;
			var feats:Array<com.watabou.towngenerator.building.Building.FarmFeature> = [];
			if (f.house) {
				var r = Building.farmhouse( houseType, f.c, u, n, f.l, f.d );
				b = r.b;
				feats = r.features;
			} else {
				var r = Building.barn( f.c, u, n, f.l, f.d );
				b = r.barn;
				lean = r.leanTo;
				if (lean != null) extra.push( lean.shape );
				// barns roofed like the house: thatch beside a longhouse, otherwise shingles
				b.material = houseType == "longhouse" ? "thatch" : "shingle";
			}
			b.roofTint = 2;
			// No house stands under a tower, across a wall, in a street or on a bridge
			if (!Ward.clearsFortifications( model, b.shape ) || !Ward.clearsWays( model, b.shape )) continue;
			if (Lambda.exists( buildings, function( o ) return Ward.polysOverlap( b.shape, o.shape, 0.1 ) )) continue;
			buildings.push( b );
			kept.push( b.shape );
			if (lean != null && Ward.clearsWays( model, lean.shape ) && Ward.clearsFortifications( model, lean.shape ))
				leanTos.push( lean );
			for (ft in feats)
				if (ft.shape == null || (Ward.clearsWays( model, ft.shape ) && Ward.clearsFortifications( model, ft.shape )))
					features.push( ft );
		}
		geometry = kept;
	}

	// Things about the farmyard, each clear of the buildings, the roads, the water and each other
	function placeProps( homePoly:Polygon ):Void {
		var solids:Array<Polygon> = [for (b in buildings) b.shape];
		for (l in leanTos) solids.push( l.shape );
		for (ft in features) if (ft.shape != null) solids.push( ft.shape );
		var bounds = homePoly.getBounds();
		var want = ["woodpile", "barrels", "haystack", "cart", "well", "crates", "haystack", "barrels"];
		var count = Random.int( 3, 6 );
		var tries = 0;
		while (props.length < count && tries++ < 60) {
			var kind = want[Random.int( 0, want.length )];
			if (kind == "well" && Lambda.exists( props, function( q ) return q.kind == "well" )) continue;
			var size = switch (kind) {
				case "haystack": 0.7 + Random.float() * 0.3;
				case "cart": 0.9;
				case "woodpile": 0.9 + Random.float() * 0.4;
				case "well": 0.5;
				default: 0.45 + Random.float() * 0.2;
			};
			// most things stand near the buildings
			var p:Point;
			if (buildings.length > 0 && Random.bool( 0.75 )) {
				var b = buildings[Random.int( 0, buildings.length )].shape;
				var v = b[Random.int( 0, b.length )];
				var c = b.centroid;
				var out = v.subtract( c );
				out.normalize( 0.6 + size + Random.float() * 1.2 );
				p = v.add( out );
			} else
				p = new Point( bounds.left + Random.float() * bounds.width, bounds.top + Random.float() * bounds.height );
			var ang = buildings.length > 0 ? Ward.longestEdgeAngle( buildings[0].shape ) + (Random.bool( 0.3 ) ? Math.PI / 2 : 0) : 0.0;
			if (!propFits( p, size, homePoly, solids )) continue;
			props.push( {p: p, kind: kind, ang: ang, size: size} );
		}
	}

	// Distance from a point to a polygon's outline (inside or out)
	static function edgeDist( poly:Polygon, p:Point ):Float {
		var best = Math.POSITIVE_INFINITY;
		for (i in 0...poly.length) best = Math.min( best, Ward.pointToSegmentDist( p, poly[i], poly[(i + 1) % poly.length] ) );
		return best;
	}

	public function propFits( p:Point, size:Float, homePoly:Polygon, solids:Array<Polygon> ):Bool {
		if (!Building.pointInPolygon( p, homePoly ) || edgeDist( homePoly, p ) < size + 0.3) return false;
		if (model.arteries != null)
			for (art in model.arteries) for (k in 0...art.length - 1)
				if (Ward.pointToSegmentDist( p, art[k], art[k + 1] ) < com.watabou.towngenerator.building.TownAudit.ROAD_HALF + size + 0.4) return false;
		if (com.watabou.towngenerator.building.TownAudit.inWater( model, p, size + 0.3 )) return false;
		if (model.lighthouse != null && Point.distance( p, model.lighthouse ) < 6) return false;
		for (sd in solids)
			if (Building.pointInPolygon( p, sd ) || com.watabou.towngenerator.building.TownAudit.polyPointDist( sd, p ) < size + 0.35) return false;
		for (q in props) if (Point.distance( q.p, p ) < q.size + size + 0.35) return false;
		return true;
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
