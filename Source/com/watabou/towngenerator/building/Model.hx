package com.watabou.towngenerator.building;

import Type;
import openfl.errors.Error;
import openfl.geom.Point;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;
import com.watabou.geom.Segment;
import com.watabou.geom.Voronoi;
import com.watabou.utils.MathUtils;
import com.watabou.utils.Random;

import com.watabou.towngenerator.wards.*;

using com.watabou.utils.PointExtender;
using com.watabou.utils.ArrayExtender;

typedef Street = Polygon;

enum BridgeStyle {
	StoneArch;
	WoodenTimber;
	MarketBridge;
	FortifiedBridge;
}

typedef Bridge = {
	var start			: Point;
	var end				: Point;
	var path			: Array<Point>;
	var startBankDir	: Point;
	var endBankDir		: Point;
	var width			: Float;
	var style			: BridgeStyle;
}

class Model {

	public static var instance	: Model;

	// Small Town	6
	// Large Town	10
	// Small City	15
	// Large City	24
	// Metropolis	40
	private var nPatches	: Int;

	public var plazaNeeded		: Bool;
	public var citadelNeeded	: Bool;
	public var wallsNeeded		: Bool;
	public var coastNeeded		: Bool;
	public var riverNeeded		: Bool;
	public var innerWallNeeded	: Bool;
	private var coastAngle		: Float;

	public static var WARDS:Array<Class<Ward>> = [
		CraftsmenWard, CraftsmenWard, MerchantWard, CraftsmenWard, CraftsmenWard, Cathedral,
		CraftsmenWard, UniversityWard, CraftsmenWard, CraftsmenWard, CraftsmenWard,
		CraftsmenWard, HarborWard, CraftsmenWard, AdministrationWard, CraftsmenWard,
		Slum, ArenaWard, Slum, PatriciateWard, Market,
		Slum, CraftsmenWard, CraftsmenWard, CraftsmenWard, Slum,
		CraftsmenWard, CraftsmenWard, CraftsmenWard, MilitaryWard, Slum,
		CraftsmenWard, Park, PatriciateWard, Market, MerchantWard];

	public var topology	: Topology;

	public var patches	: Array<Patch>;
	public var waterbody: Array<Patch>;
	// For a walled city it's a list of patches within the walls,
	// for a city without walls it's just a list of all city wards
	public var inner	: Array<Patch>;
	public var citadel	: Patch;
	public var plaza	: Patch;
	public var center	: Point;

	public var border	: CurtainWall;
	public var wall		: CurtainWall;
	public var innerWall: CurtainWall;

	public var corePatches : Array<Patch>;

	public var cityRadius	: Float;

	public var name			: String;

	// List of all entrances of a city including castle gates
	public var gates	: Array<Point>;
	public var gateNames: Array<String>;

	// Joined list of streets (inside walls) and roads (outside walls)
	// without diplicating segments
	public var arteries		: Array<Street>;
	public var arteryNames	: Array<String>;
	public var streets		: Array<Street>;
	public var roads		: Array<Street>;

	public var river		: Array<Point>;
	public var riverWidth	: Float;
	public var bridges		: Array<Bridge>;

	public function new( nPatches=-1, seed=-1, ?citadelOpt:Null<Bool>, ?plazaOpt:Null<Bool>, ?wallsOpt:Null<Bool>, ?coastOpt:Null<Bool>, ?riverOpt:Null<Bool>, ?innerWallOpt:Null<Bool> ) {

		if (seed > 0) Random.reset( seed );
		this.nPatches = nPatches != -1 ? nPatches : 15;

		plazaNeeded		= plazaOpt != null ? plazaOpt : Random.bool();
		citadelNeeded	= citadelOpt != null ? citadelOpt : Random.bool();
		wallsNeeded		= wallsOpt != null ? wallsOpt : Random.bool();
		coastNeeded		= coastOpt != null ? coastOpt : Random.bool( 0.5 );
		riverNeeded		= riverOpt != null ? riverOpt : true;
		innerWallNeeded	= innerWallOpt != null ? innerWallOpt : (this.nPatches >= 15);
		coastAngle		= Random.float() * 2 * Math.PI;

		do try {
			build();
			instance = this;
		} catch (e:Error) {
			trace( e.message );
			instance = null;
		} while (instance == null);
	}

	private function build():Void {
		streets = [];
		roads = [];
		waterbody = [];
		river = [];
		bridges = [];
		riverWidth = Ward.MAIN_STREET * (2.5 + Random.float() * 1.5);
		innerWall = null;
		corePatches = [];

		buildPatches();
		optimizeJunctions();
		buildWalls();
		buildStreets();
		// Build towers after buildStreets() so street smoothing at gates cannot shift vertices behind towers
		if (innerWall != null)
			innerWall.buildTowers( 22.0 );
		if (wall != null)
			wall.buildTowers( 16.0 );
		if (citadel != null)
			cast( citadel.ward, Castle ).wall.buildTowers( 16.0 );
		if (riverNeeded)
			buildRiver();
		createWards();
		buildGeometry();
		generateNames();
	}

	private function buildPatches():Void {
		var sa = Random.float() * 2 * Math.PI;
		var points = [for (i in 0...nPatches * 8) {
			var a = sa + Math.sqrt( i ) * 5;
			var r = (i == 0 ? 0 : 10 + i * (2 + Random.float()));
			new Point( Math.cos( a ) * r, Math.sin( a ) * r );
		}];
		var voronoi = Voronoi.build( points );

		// Relaxing central wards
		for (i in 0...3) {
			var toRelax = [for (j in 0...3) voronoi.points[j]];
			toRelax.push( voronoi.points[nPatches] );
			voronoi = Voronoi.relax( voronoi, toRelax );
		}

		voronoi.points.sort( function( p1:Point, p2:Point )
			return MathUtils.sign( p1.length - p2.length ) );
		var regions = voronoi.partioning();

		patches = [];
		inner = [];
		waterbody = [];

		for (r in regions) {
			var patch = Patch.fromRegion( r );
			patches.push( patch );
		}

		if (coastNeeded && patches.length > nPatches + 2) {
			var coastDir = new Point( Math.cos( coastAngle ), Math.sin( coastAngle ) );
			var coastNormal = new Point( -coastDir.y, coastDir.x );
			var refIdx = Std.int( Math.min( nPatches, patches.length - 1 ) );
			var estRadius = patches[refIdx].shape.center.length;
			var coastOffset = estRadius * (0.45 + Random.float() * 0.45);

			for (i in 1...patches.length) {
				var p = patches[i];
				var c = p.shape.center;
				var proj = c.x * coastDir.x + c.y * coastDir.y;
				var perp = c.x * coastNormal.x + c.y * coastNormal.y;
				var wobble = Math.sin( perp * 0.05 + coastAngle ) * (estRadius * 0.12);
				if (proj + wobble > coastOffset) {
					p.withinWater = true;
					waterbody.push( p );
				}
			}
		}

		var landPatches = patches.filter( function( p:Patch ) return !p.withinWater );
		if (landPatches.length < nPatches + 2) {
			for (p in waterbody)
				p.withinWater = false;
			waterbody = [];
			landPatches = patches;
		}

		var count = 0;
		for (patch in landPatches) {
			if (count == 0) {
				center = patch.shape.min( function( p:Point ) return p.length );
				if (plazaNeeded)
					plaza = patch;
			} else if (count == nPatches && citadelNeeded) {
				citadel = patch;
				citadel.withinCity = true;
			}

			if (count < nPatches) {
				patch.withinCity = true;
				patch.withinWalls = wallsNeeded;
				inner.push( patch );
			}

			count++;
		}
	}

	private function buildWalls():Void {
		var reserved = citadel != null ? citadel.shape.copy() : [];

		if (innerWallNeeded && nPatches >= 15) {
			var coreCount = Math.round( nPatches * (0.35 + Random.float() * 0.15) );
			if (coreCount < 3) coreCount = 3;
			corePatches = inner.slice( 0, coreCount );
			for (p in corePatches)
				p.isCore = true;

			innerWall = new CurtainWall( true, this, corePatches, reserved );
			degradeInnerWall();
		}

		border = new CurtainWall( wallsNeeded, this, inner, reserved );
		if (wallsNeeded) {
			wall = border;
		}

		var radius = border.getRadius();
		patches = patches.filter( function( p:Patch ) return p.shape.distance( center ) < radius * 3 );
		waterbody = waterbody.filter( function( p:Patch ) return patches.contains( p ) );

		gates = border.gates;
		if (innerWall != null)
			gates = gates.concat( innerWall.gates );

		if (citadel != null) {
			var castle = new Castle( this, citadel );
			citadel.ward = castle;

			if (citadel.shape.compactness < 0.75)
				throw new Error( "Bad citadel shape!" );

			gates = gates.concat( castle.wall.gates );
		}
	}

	private function degradeInnerWall():Void {
		var len = innerWall.shape.length;
		if (len < 3) return;

		var frac = 0.3 + Random.float() * 0.2;
		var toDemolish = Math.round( len * frac );
		if (toDemolish < 1) toDemolish = 1;
		if (toDemolish >= len) toDemolish = len - 1;

		var start = Random.int( 0, len );
		if (toDemolish >= 4 && Random.bool( 0.5 )) {
			var arc1 = Std.int( toDemolish / 2 );
			var arc2 = toDemolish - arc1;
			for (i in 0...arc1)
				innerWall.segments[(start + i) % len] = false;
			var gap = Std.int( Math.max( 1, Std.int( (len - toDemolish) / 2 ) ) );
			var start2 = (start + arc1 + gap) % len;
			for (i in 0...arc2)
				innerWall.segments[(start2 + i) % len] = false;
		} else {
			for (i in 0...toDemolish)
				innerWall.segments[(start + i) % len] = false;
		}
	}

	public static function findCircumference( wards:Array<Patch> ):Polygon {
		if (wards.length == 0)
			return new Polygon()
		else if (wards.length == 1)
			return new Polygon( wards[0].shape );

		var A:Array<Point> = [];
		var B:Array<Point> = [];

		for (w1 in wards)
			w1.shape.forEdge( function(a, b ) {
				var outerEdge = true;
				for (w2 in wards)
					if (w2.shape.findEdge( b, a ) != -1) {
						outerEdge = false;
						break;
					}
				if (outerEdge) {
					A.push( a );
					B.push( b );
				}
			} );

		var result = new Polygon();
		var index = 0;
		do {
			result.push( A[index] );
			index = A.indexOf( B[index] );
		} while (index != 0);

		return result;
	}

	public function patchByVertex( v:Point ):Array<Patch> {
		return patches.filter(
			function( patch:Patch ) return patch.shape.contains( v )
		);
	}

	private function buildStreets():Void {

		function smoothStreet( street:Street ):Void {
			var smoothed = street.smoothVertexEq( 3 );
			for (i in 1...street.length-1)
				street[i].set( smoothed[i] );
		}

		topology = new Topology( this );

		for (gate in gates) {
			// Each gate is connected to the nearest corner of the plaza or to the central junction
			var end:Point = plaza != null ?
				plaza.shape.min( function( v ) return Point.distance( v, gate ) ) :
				center;

			var street = topology.buildPath( gate, end, topology.outer );
			if (street != null) {
				streets.push( street );

				if (border.gates.contains( gate )) {
					var dir = gate.norm( 1000 );
					var start = null;
					var dist = Math.POSITIVE_INFINITY;
					for (p in topology.node2pt) {
						var d = Point.distance( p, dir );
						if (d < dist) {
							dist = d;
							start = p;
						}
					}

					var road = topology.buildPath( start, gate, topology.inner );
					if (road != null)
						roads.push( road );
				}
			} else
				throw new Error( "Unable to build a street!" );
		}

		if (innerWall != null) {
			var len = innerWall.shape.length;
			for (i in 0...len)
				if (!innerWall.segments[i])
					streets.push( [innerWall.shape[i], innerWall.shape[(i + 1) % len]] );
		}

		tidyUpRoads();

		for (a in arteries)
			smoothStreet( a );
	}

	private function tidyUpRoads() {
		var segments = new Array<Segment>();
		function cut2segments( street:Street ) {
			var v0:Point = null;
			var v1:Point = street[0];
			for (i in 1...street.length) {
				v0 = v1;
				v1 = street[i];

				// Removing segments which go along the plaza
				if (plaza != null && plaza.shape.contains( v0 ) && plaza.shape.contains( v1 ))
					continue;

				var exists = false;
				for (seg in segments)
					if (seg.start == v0 && seg.end == v1) {
						exists = true;
						break;
					}

				if (!exists)
					segments.push( new Segment( v0, v1 ) );
			}
		}

		for (street in streets)
			cut2segments( street );
		for (road in roads)
			cut2segments( road );

		arteries = [];
		while (segments.length > 0) {
			var seg = segments.pop();

			var attached = false;
			for (a in arteries)
				if (a[0] == seg.end) {
					a.unshift( seg.start );
					attached = true;
					break;
				} else if (a.last() == seg.start) {
					a.push( seg.end );
					attached = true;
					break;
				}

			if (!attached)
				arteries.push( [seg.start, seg.end] );
		}
	}

	private function optimizeJunctions():Void {

		var patchesToOptimize:Array<Patch> =
			citadel == null ? inner : inner.concat( [citadel] );

		var wards2clean:Array<Patch> = [];
		for (w in patchesToOptimize) {
			var index = 0;
			while (index < w.shape.length) {

				var v0:Point = w.shape[index];
				var v1:Point = w.shape[(index + 1) % w.shape.length];

				if (v0 != v1 && Point.distance( v0, v1 ) < 8) {
					for (w1 in patchByVertex( v1 )) if (w1 != w) {
						w1.shape[w1.shape.indexOf( v1 )] = v0;
						wards2clean.push( w1 );
					}

					v0.addEq( v1 );
					v0.scaleEq( 0.5 );

					w.shape.remove( v1 );
				}
				index++;
			}
		}

		// Removing duplicate vertices
		for (w in wards2clean)
			for (i in 0...w.shape.length) {
				var v = w.shape[i];
				var dupIdx;
				while ((dupIdx = w.shape.indexOf( v, i + 1 )) != -1)
					w.shape.splice( dupIdx, 1 );
			}
	}

	private function buildWardPlan( slots:Int ):Array<Class<Ward>> {
		var plan:Array<Class<Ward>> = [];
		var hasSea = waterbody != null && waterbody.length > 0;
		var hasRiv = river != null && river.length >= 2;

		// Keep ~68% of inner slots for residential & live-work quarters (Slum, Craftsmen, Merchant, Patriciate),
		// capping non-housing civic/industrial/institutional wards at ~32% (min 2 for tiny towns).
		var nonHousingBudget = slots <= 6 ? Std.int( Math.min( 2, slots ) ) : Std.int( Math.floor( slots * 0.32 ) );
		var nonHousingCount = 0;

		inline function addNonHousing( cls:Class<Ward>, minC:Int, maxC:Int ) {
			var count = minC + (maxC > minC ? Random.int( 0, maxC - minC + 1 ) : 0);
			for (_ in 0...count) {
				if (plan.length < slots && nonHousingCount < nonHousingBudget) {
					plan.push( cls );
					nonHousingCount++;
				}
			}
		}

		if (nPatches < 9) {
			// Small Town (~1-2k pop)
			if (plaza == null) addNonHousing( Market, 1, 1 );
			addNonHousing( Cathedral, 0, 1 );
		} else if (nPatches < 14) {
			// Large Town (~2-4k pop)
			if (plaza == null) addNonHousing( Market, 1, 1 );
			addNonHousing( Cathedral, 1, 1 );
			if (hasSea) addNonHousing( HarborWard, 1, 1 );
			addNonHousing( AdministrationWard, 0, 1 );
			addNonHousing( GranaryWard, 0, 1 );
			if (hasRiv) addNonHousing( TanneryWard, 0, 1 );
			addNonHousing( MonasteryWard, 0, 1 );
			addNonHousing( MilitaryWard, 0, 1 );
			addNonHousing( Park, 0, 1 );
		} else if (nPatches < 22) {
			// Small City (~5-10k pop)
			if (plaza == null) addNonHousing( Market, 1, 1 );
			addNonHousing( Cathedral, 1, 1 );
			addNonHousing( AdministrationWard, 1, 1 );
			if (hasSea) addNonHousing( HarborWard, 1, 1 );
			addNonHousing( GranaryWard, 1, 1 );
			addNonHousing( MonasteryWard, 1, 1 );
			if (hasRiv) addNonHousing( TanneryWard, 0, 1 );
			addNonHousing( MilitaryWard, 1, 1 );
			addNonHousing( Park, 0, 1 );
		} else if (nPatches < 35) {
			// Large City (~15-25k pop)
			addNonHousing( Cathedral, 1, 1 );
			addNonHousing( AdministrationWard, 1, 1 );
			addNonHousing( Market, plaza == null ? 1 : 0, 1 );
			if (hasSea) addNonHousing( HarborWard, 1, 1 );
			addNonHousing( GranaryWard, 1, 1 );
			addNonHousing( MonasteryWard, 1, 2 );
			addNonHousing( TanneryWard, 1, 1 );
			addNonHousing( MilitaryWard, 1, 2 );
			addNonHousing( UniversityWard, 0, 1 );
			addNonHousing( ArenaWard, 0, 1 );
			addNonHousing( Park, 1, 2 );
		} else {
			// Metropolis (~30-80k+ pop)
			addNonHousing( Cathedral, 1, 2 );
			addNonHousing( AdministrationWard, 1, 2 );
			addNonHousing( Market, 1, 2 );
			if (hasSea) addNonHousing( HarborWard, 1, 2 );
			addNonHousing( GranaryWard, 1, 2 );
			addNonHousing( MonasteryWard, 1, 2 );
			addNonHousing( TanneryWard, 1, 2 );
			addNonHousing( MilitaryWard, 1, 2 );
			addNonHousing( UniversityWard, 1, 1 );
			addNonHousing( ArenaWard, 0, 1 );
			addNonHousing( Park, 1, 2 );
		}

		// Allocate remaining housing & live-work slots proportionally to support the town's workforce
		var housingSlots = slots - plan.length;
		if (housingSlots > 0) {
			var slumShare = hasSea ? 0.30 : 0.26;
			var merchShare = nPatches < 14 ? 0.16 : 0.19;
			var patriShare = nPatches < 9 ? 0.0 : (nPatches < 14 ? 0.10 : 0.13);

			var nSlum = Math.max( nPatches >= 10 ? 1 : 0, Math.round( housingSlots * slumShare ) );
			var nMerch = Math.max( nPatches >= 9 ? 1 : 0, Math.round( housingSlots * merchShare ) );
			var nPatri = nPatches < 9 ? 0 : Math.max( nPatches >= 14 ? 1 : 0, Math.round( housingSlots * patriShare ) );

			for (_ in 0...Std.int( nPatri )) if (plan.length < slots) plan.push( PatriciateWard );
			for (_ in 0...Std.int( nMerch )) if (plan.length < slots) plan.push( MerchantWard );
			for (_ in 0...Std.int( nSlum )) if (plan.length < slots) plan.push( Slum );
		}

		// Fill remaining inner slots with artisan/craft live-work guilds
		while (plan.length < slots)
			plan.push( CraftsmenWard );

		return plan;
	}

	private function createWards():Void {
		var unassigned = inner.copy();
		if (plaza != null) {
			plaza.ward = new Market( this, plaza );
			unassigned.remove( plaza );
		}

		// Assigning inner city gate wards
		for (gate in border.gates)
			for (patch in patchByVertex( gate ))
				if (patch.withinCity && patch.ward == null && Random.bool( wall == null ? 0.2 : 0.5 )) {
					patch.ward = new GateWard( this, patch );
					unassigned.remove( patch );
				}

		var wards = buildWardPlan( unassigned.length );

		// Assigning inner city wards
		while (unassigned.length > 0) {
			var bestPatch:Patch = null;

			var wardClass:Class<Ward> = wards.length > 0 ? wards.shift() : CraftsmenWard;

			var rateFunc = Reflect.field( wardClass, "rateLocation" );

			if (rateFunc == null)
				do
					bestPatch = unassigned.random()
				while (bestPatch.ward != null);
			else {
				var bestScore = Math.POSITIVE_INFINITY;
				for (patch in unassigned) {
					if (patch.ward != null) continue;
					var score:Float = Reflect.callMethod( wardClass, rateFunc, [this, patch] );
					if (score < bestScore) {
						bestScore = score;
						bestPatch = patch;
					}
				}
				if (bestPatch == null || bestScore == Math.POSITIVE_INFINITY) {
					wardClass = CraftsmenWard;
					do
						bestPatch = unassigned.random()
					while (bestPatch.ward != null);
				}
			}

			bestPatch.ward = Type.createInstance( wardClass, [this, bestPatch] );

			unassigned.remove( bestPatch );
		}

		// Outskirts
		if (wall != null)
			for (gate in wall.gates) if (!Random.bool( 1 / (nPatches - 5) )) {
				for (patch in patchByVertex( gate ))
					if (patch.ward == null) {
						patch.withinCity = true;
						patch.ward = new GateWard( this, patch );
					}
			}

		// 1-2 compact extramural shantytown / fishing hamlet overspill clusters outside walls
		if (wall != null && nPatches >= 14) {
			var hasSea = waterbody != null && waterbody.length > 0;
			var extCount = 0;
			for (p in patches) {
				if (extCount >= 2) break;
				if (p.ward != null || p.withinCity || p.withinWalls || p.withinWater) continue;
				if (Math.abs( p.shape.square ) > 2200) continue;
				var adjWall = getNeighbours( p ).some( function( n:Patch ) return n.withinWalls || n.withinCity );
				if (!adjWall) continue;
				var adjSea = hasSea && waterbody.some( function( w:Patch ) return p.shape.borders( w.shape ) );
				if (adjSea || Random.bool( 0.35 )) {
					p.withinCity = true;
					p.ward = adjSea ? new HarborWard( this, p ) : new Slum( this, p );
					extCount++;
				}
			}
		}

		// Cemetery strictly outside walls (or on outer edge if unwalled)
		var cemeteryCandidates = patches.filter( function( p:Patch ) {
			if (p.ward != null || p.withinCity) return false;
			if (wall != null && p.withinWalls) return false;
			if (waterbody != null && waterbody.contains( p )) return false;
			return getNeighbours( p ).some( function( n:Patch ) return n.withinCity );
		} );
		if (cemeteryCandidates.length == 0) {
			cemeteryCandidates = patches.filter( function( p:Patch )
				return p.ward == null && !p.withinCity && (wall == null || !p.withinWalls) && (waterbody == null || !waterbody.contains( p ))
			);
		}
		if (cemeteryCandidates.length > 0) {
			var bestCemetery = cemeteryCandidates.min( function( p:Patch )
				return p.shape.distance( center ) / (p.shape.compactness >= 0.5 ? 1.0 : 0.25)
			);
			bestCemetery.ward = new CemeteryWard( this, bestCemetery );
		}

		// Calculating radius and processing countryside
		cityRadius = 0;
		for (patch in patches)
			if (patch.withinWater)
				continue;
			else if (patch.withinCity)
				// Radius of the city is the farthest point of all wards from the center
				for (v in patch.shape)
					cityRadius = Math.max( cityRadius, v.length );
			else if (patch.ward == null)
				patch.ward = Random.bool( 0.2 ) && patch.shape.compactness >= 0.7 ?
					new Farm( this, patch ) :
					new Ward( this, patch );
	}

	private function buildRiver():Void {
		var radius = border.getRadius();
		var extent = radius * 3.1;

		var dir:Point;
		if (waterbody.length > 0) {
			dir = new Point( Math.cos( coastAngle ), Math.sin( coastAngle ) );
		} else {
			var a = Random.float() * Math.PI * 2;
			dir = new Point( Math.cos( a ), Math.sin( a ) );
		}
		var normal = new Point( -dir.y, dir.x );

		var side = Random.bool() ? 1.0 : -1.0;
		var midOffset = side * radius * (0.25 + Random.float() * 0.45);
		var mid = normal.scale( midOffset );
		var pStart = dir.scale( -extent ).add( normal.scale( midOffset + (Random.float() - 0.5) * radius * 0.8 ) );
		var pEnd = dir.scale( extent ).add( normal.scale( midOffset + (Random.float() - 0.5) * radius * 0.8 ) );

		var ctrl:Array<Point> = [];
		var nCtrl = 19;
		var phase1 = Random.float() * Math.PI * 2;
		var phase2 = Random.float() * Math.PI * 2;
		var amp1 = radius * (0.20 + Random.float() * 0.16);
		var amp2 = radius * (0.07 + Random.float() * 0.06);

		for (i in 0...nCtrl) {
			var t = i / (nCtrl - 1);
			var u = 1 - t;
			var pt = new Point(
				u * u * pStart.x + 2 * u * t * mid.x + t * t * pEnd.x,
				u * u * pStart.y + 2 * u * t * mid.y + t * t * pEnd.y
			);
			var env = Math.sin( t * Math.PI );
			var offset = (Math.sin( t * Math.PI * 5.5 + phase1 ) * amp1 +
						  Math.sin( t * Math.PI * 11.0 + phase2 ) * amp2) * env;
			pt = pt.add( normal.scale( offset ) );

			if (plaza != null) {
				var pc = plaza.shape.center;
				var d = Point.distance( pt, pc );
				var minD = riverWidth + 8;
				if (d < minD && d > 0.001)
					pt = pc.add( pt.subtract( pc ).norm( minD ) );
			}
			if (citadel != null) {
				var cc = citadel.shape.center;
				var d = Point.distance( pt, cc );
				var minD = riverWidth + 10;
				if (d < minD && d > 0.001)
					pt = cc.add( pt.subtract( cc ).norm( minD ) );
			}

			ctrl.push( pt );
		}

		// Smooth the river polyline using Chaikin's corner-cutting
		var pts = ctrl;
		for (iter in 0...3) {
			var next:Array<Point> = [pts[0]];
			for (i in 0...pts.length - 1) {
				var a = pts[i];
				var b = pts[i + 1];
				next.push( GeomUtils.interpolate( a, b, 0.25 ) );
				next.push( GeomUtils.interpolate( a, b, 0.75 ) );
			}
			next.push( pts[pts.length - 1] );
			pts = next;
		}
		river = pts;

		// Detect intersections between arteries (streets + roads) and the river
		bridges = [];
		for (artery in arteries) {
			for (i in 0...artery.length - 1) {
				var a0 = artery[i];
				var a1 = artery[i + 1];
				for (j in 0...river.length - 1) {
					var r0 = river[j];
					var r1 = river[j + 1];
					var t = GeomUtils.intersectLines(
						a0.x, a0.y, a1.x - a0.x, a1.y - a0.y,
						r0.x, r0.y, r1.x - r0.x, r1.y - r0.y
					);
					if (t != null && t.x >= 0 && t.x <= 1 && t.y >= 0 && t.y <= 1) {
						var pt = new Point(
							a0.x + (a1.x - a0.x) * t.x,
							a0.y + (a1.y - a0.y) * t.x
						);

						// Skip if crossing is inside waterbody
						var inWater = false;
						for (wp in waterbody)
							if (pointInPolygon( pt, wp.shape )) {
								inWater = true;
								break;
							}
						if (inWater) continue;

						// Deduplicate nearby crossings
						var dup = false;
						for (br in bridges) {
							var midBr = GeomUtils.interpolate( br.start, br.end, 0.5 );
							if (Point.distance( pt, midBr ) < riverWidth * 1.5) {
								dup = true;
								break;
							}
						}
						if (dup) continue;

						var bDir = a1.subtract( a0 );
						var rDir = r1.subtract( r0 );
						if (bDir.length > 0.001 && rDir.length > 0.001) {
							bDir.normalize( 1 );
							rDir.normalize( 1 );
							var sinAng = Math.abs( bDir.x * rDir.y - bDir.y * rDir.x );
							var fallbackHalf = (riverWidth * 0.55) / Math.max( 0.45, sinAng ) + 1.1;
							var targetBankDist = riverWidth * 0.52 + 0.55;

							var pStart = findBankPoint( pt, bDir.scale( -1 ), targetBankDist, fallbackHalf );
							var pEnd = findBankPoint( pt, bDir, targetBankDist, fallbackHalf );
							var startBank = nearestRiverDir( pStart );
							var endBank = nearestRiverDir( pEnd );
							var span = Point.distance( pStart, pEnd );

							var inCity = border != null && pointInPolygon( pt, border.shape );
							var nearGate = false;
							if (gates != null) {
								for (gPt in gates) {
									if (Point.distance( pt, gPt ) < 10.0) {
										nearGate = true;
										break;
									}
								}
							}
							var plazaPos = plaza != null ? plaza.shape.center : center;
							var nearCore = cityRadius > 0 && Point.distance( pt, plazaPos ) < cityRadius * 0.52;

							var style:BridgeStyle = if (!inCity) {
								WoodenTimber;
							} else if (nearGate) {
								FortifiedBridge;
							} else if (nearCore || (span > riverWidth * 1.15 && Random.bool( 0.55 ))) {
								MarketBridge;
							} else {
								StoneArch;
							}

							var width = switch (style) {
								case WoodenTimber: Ward.MAIN_STREET * 0.85;
								case MarketBridge: Ward.MAIN_STREET * 1.95;
								case FortifiedBridge: Ward.MAIN_STREET + 0.7;
								case StoneArch: Ward.MAIN_STREET + 0.5;
							};

							// Generate a slightly wavy/bowed bridge centerline path
							var chord = pEnd.subtract( pStart );
							var u = chord.clone();
							if (u.length > 0.001) u.normalize( 1 ) else u = bDir.clone();
							var nVec = new Point( -u.y, u.x );
							var bowScale = style == MarketBridge ? 0.45 : 1.0;
							var bowAmp = (Random.float() - 0.5) * Math.min( 2.0, span * 0.13 ) * bowScale;
							var sAmp = (Random.float() - 0.5) * Math.min( 1.1, span * 0.08 ) * bowScale;

							var nPts = 9;
							var path:Array<Point> = [];
							for (k in 0...nPts) {
								var tk = k / (nPts - 1);
								var basePt = GeomUtils.interpolate( pStart, pEnd, tk );
								var lat = Math.sin( tk * Math.PI ) * bowAmp + Math.sin( tk * Math.PI * 2 ) * sAmp;
								path.push( basePt.add( nVec.scale( lat ) ) );
							}

							bridges.push( {
								start: pStart,
								end: pEnd,
								path: path,
								startBankDir: startBank,
								endBankDir: endBank,
								width: width,
								style: style
							} );
						}
					}
				}
			}
		}
	}

	private function findBankPoint( origin:Point, stepDir:Point, targetDist:Float, fallbackDist:Float ):Point {
		var step = 0.35;
		var maxDist = Math.max( fallbackDist * 1.4, riverWidth * 2.2 );
		var d = step;
		while (d <= maxDist) {
			var p = origin.add( stepDir.scale( d ) );
			if (distToRiver( p ) >= targetDist)
				return p;
			d += step;
		}
		return origin.add( stepDir.scale( fallbackDist ) );
	}

	private function nearestRiverDir( p:Point ):Point {
		if (river == null || river.length < 2)
			return new Point( 1, 0 );
		var bestD = Math.POSITIVE_INFINITY;
		var bestDir = new Point( 1, 0 );
		for (i in 0...river.length - 1) {
			var d = pointToSegmentDist( p, river[i], river[i + 1] );
			if (d < bestD) {
				bestD = d;
				var seg = river[i + 1].subtract( river[i] );
				if (seg.length > 0.001) {
					seg.normalize( 1 );
					bestDir = seg;
				}
			}
		}
		return bestDir;
	}

	private static function pointToSegmentDist( p:Point, a:Point, b:Point ):Float {
		var dx = b.x - a.x;
		var dy = b.y - a.y;
		var lenSq = dx * dx + dy * dy;
		if (lenSq == 0) return Point.distance( p, a );
		var t = MathUtils.gate( ((p.x - a.x) * dx + (p.y - a.y) * dy) / lenSq, 0, 1 );
		return Point.distance( p, new Point( a.x + t * dx, a.y + t * dy ) );
	}

	public function distToRiver( p:Point ):Float {
		if (river == null || river.length < 2)
			return Math.POSITIVE_INFINITY;
		var minD = Math.POSITIVE_INFINITY;
		for (i in 0...river.length - 1) {
			var d = pointToSegmentDist( p, river[i], river[i + 1] );
			if (d < minD) minD = d;
		}
		return minD;
	}

	private static function pointInPolygon( p:Point, poly:Polygon ):Bool {
		var inside = false;
		var n = poly.length;
		var j = n - 1;
		for (i in 0...n) {
			var pi = poly[i];
			var pj = poly[j];
			if (((pi.y > p.y) != (pj.y > p.y)) &&
				(p.x < (pj.x - pi.x) * (p.y - pi.y) / (pj.y - pi.y) + pi.x)) {
				inside = !inside;
			}
			j = i;
		}
		return inside;
	}

	private function polyClearsRiver( poly:Polygon, minClearance:Float ):Bool {
		if (distToRiver( poly.center ) <= minClearance)
			return false;
		var n = poly.length;
		for (i in 0...n) {
			var a = poly[i];
			var b = poly[(i + 1) % n];
			if (distToRiver( a ) <= minClearance * 0.85)
				return false;
			// Sample edge midpoint and quarter-points so long buildings cannot bridge across the river
			if (distToRiver( new Point( (a.x + b.x) * 0.5, (a.y + b.y) * 0.5 ) ) <= minClearance * 0.85)
				return false;
		}
		return true;
	}

	private function buildGeometry() {
		var minClearance = riverWidth * 0.55 + 0.8;
		for (patch in patches) {
			if (patch.ward != null) {
				patch.ward.createGeometry();
				if (river != null && river.length >= 2) {
					if (patch.ward.geometry != null) {
						patch.ward.geometry = patch.ward.geometry.filter( function( poly:Polygon )
							return polyClearsRiver( poly, minClearance )
						);
					}
					if (patch.ward.buildings != null) {
						patch.ward.buildings = patch.ward.buildings.filter( function( b:Building )
							return polyClearsRiver( b.shape, minClearance )
						);
					}
					if (patch.ward.heroStructures != null) {
						patch.ward.heroStructures = patch.ward.heroStructures.filter( function( h:HeroStructure )
							return polyClearsRiver( h.bounds, minClearance )
						);
					}
				}
				patch.ward.yardDetail = YardDetail.generate( this, patch.ward );
			}
		}
	}

	private function generateNames():Void {
		var gen = new NameGenerator();
		name = gen.generateCityName();

		for (patch in patches)
			if (patch.ward != null)
				patch.ward.name = gen.generateWardName( patch.ward );

		var castleGates = citadel != null ? cast( citadel.ward, Castle ).wall.gates : [];
		gateNames = [for (gate in gates)
			gen.generateGateName( gate, center, castleGates.contains( gate ) )
		];

		arteryNames = [for (_ in arteries)
			gen.generateStreetName()
		];
	}

	public function getGateName( gate:Point ):String {
		var idx = gates.indexOf( gate );
		return (idx != -1 && gateNames != null && idx < gateNames.length) ? gateNames[idx] : null;
	}


	public function getNeighbour( patch:Patch, v:Point ):Patch {
		var next = patch.shape.next( v );
		for (p in patches)
			if (p.shape.findEdge( next, v ) != -1)
				return p;
		return null;
	}

	public function getNeighbours( patch:Patch ):Array<Patch>
		return patches.filter( function( p:Patch ) return p != patch && p.shape.borders( patch.shape ) );

	// A ward is "enclosed" if it belongs to the city and
	// it's surrounded by city wards and water
	public function isEnclosed( patch:Patch ):Bool {
		return patch.withinCity && (patch.withinWalls || getNeighbours( patch ).every( function( p:Patch ) return p.withinCity || p.withinWater ));
	}
}
