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
import com.watabou.towngenerator.building.WaterCut;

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

// A boat on the water: where it lies, which way its bow points, what kind it is (rowboat,
// fishing, barge or cog), its size, whether it is under sail, and a number for its paint
typedef Ship = {
	var p		: Point;
	var ang		: Float;
	var kind	: String;
	var len		: Float;
	var wid		: Float;
	var sailing	: Bool;
	var look	: Int;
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
	public var coastAngle		: Float;	// the way out to sea
	private var riverAngle		: Null<Float>;
	public var harborIsland		: Null<Patch>;
	// Rare features this town rolled: harbor_island, armory_hill, grand_cathedral, war_ruins, lighthouse
	public var features			: Array<String> = [];
	public var grandCathedral	: Bool = false;
	public var armoryHill		: Null<Patch>;
	// Direction (angle from the centre) and half-width of the quarter hit hardest in a past siege
	public var warSector		: Null<{angle:Float, spread:Float}>;
	public var lighthouse		: Null<Point>;
	// What the farms grow: crop ids from Crops with weights. Set before build() to match the region.
	public static var cropMixOverride	: Null<Array<{id:String, w:Float}>> = null;
	public var cropMix			: Array<{id:String, w:Float}>;
	// Contradictions TownAudit found in the finished town, and in the first try at it
	public var audit			: Array<TownAudit.Violation> = [];
	public var firstAudit		: Array<TownAudit.Violation> = [];
	public var attempts			: Int = 0;
	private var audited			: Bool = false;

	// Tower radius unit, as drawn (Brush.THICK_STROKE)
	public static inline var TOWER_R = 1.8;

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

	// River water cut out of the cells (waterbody is the sea)
	public var riverbed		: Array<Patch>;
	// Shoreline between sea and land, as polylines
	public var coastline	: Array<Array<Point>>;
	// River banks (river water against land), as polylines
	public var riverBanks	: Array<Array<Point>> = [];
	// Wall stretches that cross the river
	// towerA/towerB: whether a bank tower stands at that end (one tower per bank where walls meet)
	public var waterGates	: Array<{wall:CurtainWall, a:Point, b:Point, standing:Bool, towerA:Bool, towerB:Bool}>;
	public var ships		: Array<Ship>;

	private var coastCut	: WaterCutter;
	private var riverLine	: CurveLine;
	private var innerWater	: Array<Patch>;
	private var cellRank	: Map<Patch, Int>;
	private var innerCells	: Int;
	public var waterVerts	: Map<Point, Bool>;
	private var seaEdges	: Map<Point, Array<Point>>;
	private var riverEdges	: Map<Point, Array<Point>>;
	// Cell edges that span the river from bank to bank: the only places a street can cross
	public var bridgeLinks	: Array<Array<Point>>;

	// coastAngleOpt: direction from the town to the sea; riverAngleOpt: direction the river flows
	// (with a coast, it flows along that line towards the sea).
	// Both in radians in map coordinates (x east, y down).
	public function new( nPatches=-1, seed=-1, ?citadelOpt:Null<Bool>, ?plazaOpt:Null<Bool>, ?wallsOpt:Null<Bool>, ?coastOpt:Null<Bool>, ?riverOpt:Null<Bool>, ?innerWallOpt:Null<Bool>, ?coastAngleOpt:Null<Float>, ?riverAngleOpt:Null<Float> ) {

		if (seed > 0) Random.reset( seed );
		this.nPatches = nPatches != -1 ? nPatches : 15;

		plazaNeeded		= plazaOpt != null ? plazaOpt : Random.bool();
		citadelNeeded	= citadelOpt != null ? citadelOpt : Random.bool();
		wallsNeeded		= wallsOpt != null ? wallsOpt : Random.bool();
		coastNeeded		= coastOpt != null ? coastOpt : Random.bool( 0.5 );
		riverNeeded		= riverOpt != null ? riverOpt : true;
		innerWallNeeded	= innerWallOpt != null ? innerWallOpt : (this.nPatches >= 15);
		var randomAngle	= Random.float() * 2 * Math.PI;
		coastAngle		= coastAngleOpt != null ? coastAngleOpt : randomAngle;
		riverAngle		= riverAngleOpt;
		cropMix			= cropMixOverride != null && cropMixOverride.length > 0 ? cropMixOverride : Crops.DEFAULT_MIX;

		do try {
			attempts++;
			build();
			instance = this;
		} catch (e:Error) {
			trace( e.message );
			instance = null;
		} while (instance == null);
	}

	// Whether the districts around a corner still fit together: no corner of a neighbouring patch
	// lies inside a patch that has this corner
	public function outlinesHold( v:Point ):Bool {
		var own = patchByVertex( v );
		var near:Array<Patch> = [];
		for (p in own) for (q in getNeighbours( p )) if (own.indexOf( q ) == -1 && near.indexOf( q ) == -1) near.push( q );
		for (p in own) for (q in near.concat( own )) if (q != p)
			for (c in q.shape) if (p.shape.indexOf( c ) == -1 && pointInPolygon( c, p.shape )) {
				var d = Math.POSITIVE_INFINITY;
				for (i in 0...p.shape.length) d = Math.min( d, pointToSegmentDist( c, p.shape[i], p.shape[(i + 1) % p.shape.length] ) );
				if (d > 0.05) return false;
			}
		return true;
	}

	// Debug only: report any patch corner that lies inside another patch (outlines out of step)
	private function debugPatches( stage:String ):Void {
		for (pa in patches) for (v in pa.shape)
			for (pb in patches) if (pb != pa && pb.shape.indexOf( v ) == -1 && pointInPolygon( v, pb.shape )) {
				var d = Math.POSITIVE_INFINITY;
				for (i in 0...pb.shape.length) d = Math.min( d, pointToSegmentDist( v, pb.shape[i], pb.shape[(i + 1) % pb.shape.length] ) );
				if (d > 0.3 && stage == "cutWater" && !pa.withinWater && riverLine != null)
					trace( 'land piece: ' + [for (q in pa.shape) '(${Math.round( q.x * 10 ) / 10},${Math.round( q.y * 10 ) / 10} s=${Math.round( riverLine.locate( q ).s * 10 ) / 10} t=${Math.round( riverLine.locate( q ).t * 10 ) / 10})'].join( " " ) );
				if (d > 0.3) trace( 'after $stage: corner (${Math.round( v.x * 10 ) / 10},${Math.round( v.y * 10 ) / 10}) inside another patch by $d; ' +
					'owner water=${pa.withinWater} river=${riverbed.indexOf( pa ) != -1} n=${pa.shape.length}; other water=${pb.withinWater} river=${riverbed.indexOf( pb ) != -1} n=${pb.shape.length}' +
					(riverLine != null ? ' s=${Math.round( riverLine.locate( v ).s * 100 ) / 100} half=${riverWidth / 2}' : '') );
			}
	}

	private function build():Void {
		streets = [];
		roads = [];
		waterbody = [];
		river = [];
		bridges = [];
		riverbed = [];
		innerWater = [];
		coastline = [];
		waterGates = [];
		ships = [];
		bridgeLinks = [];
		coastCut = null;
		riverLine = null;
		riverWidth = Ward.MAIN_STREET * (2.5 + Random.float() * 1.5);
		innerWall = null;
		merged = [];
		corePatches = [];

		// The sea and river are laid out first, so walls, streets and blocks are built around them
		buildPatches();
		if (TownAudit.debug) debugPatches( "buildPatches" );
		optimizeJunctions();
		if (TownAudit.debug) debugPatches( "optimizeJunctions" );
		cutWater();
		if (TownAudit.debug) debugPatches( "cutWater" );
		buildWalls();
		if (TownAudit.debug) debugPatches( "buildWalls" );
		buildStreets();
		if (TownAudit.debug) debugPatches( "buildStreets" );
		findWaterGates();
		// Build towers after buildStreets() so street smoothing at gates cannot shift vertices behind towers,
		// and so no tower is put in a street. Where walls share a line (the castle against the town wall)
		// the bigger towers go up first and the others keep off them.
		var taken:Array<{p:Point, r:Float}> = [];
		if (citadel != null) {
			var cw = cast( citadel.ward, Castle ).wall;
			cw.buildTowers( this, 16.0, TOWER_R * 1.5, TOWER_R * 1.2 );
			taken = taken.concat( cw.towerDiscs( TOWER_R * 1.5, TOWER_R * 1.2 ) );
		}
		if (wall != null) {
			wall.buildTowers( this, 16.0, TOWER_R * 1.15, TOWER_R * 0.92, taken );
			taken = taken.concat( wall.towerDiscs( TOWER_R * 1.15, TOWER_R * 0.92 ) );
		}
		if (innerWall != null)
			innerWall.buildTowers( this, 22.0, TOWER_R * 0.78 * 1.25, TOWER_R * 0.78, taken );
		buildBridges();
		// Rolled before the wards are placed, so a grand cathedral can claim a site big enough
		grandCathedral = Random.bool( 0.15 );
		createWards();
		if (TownAudit.debug) debugPatches( "createWards" );
		// The lighthouse site is chosen before anything is drawn on the land, so copses and yards keep off it
		placeLighthouse();
		buildGeometry();
		addWarDamage();
		features = [];
		if (harborIsland != null) features.push( "harbor_island" );
		if (armoryHill != null) features.push( "armory_hill" );
		if (grandCathedral && patches.some( function( p ) return p.ward != null && Std.isOfType( p.ward, Cathedral ) && cast( p.ward, Cathedral ).grand ))
			features.push( "grand_cathedral" );
		if (warSector != null) features.push( "war_ruins" );
		if (lighthouse != null) features.push( "lighthouse" );
		ships = findMooredShips();
		generateNames();
		// The town is checked for contradictions (walls on bridges, towers in streets, houses in the
		// water, names that don't fit...). One that has any is built again from the next random state,
		// up to a limit; the last try is kept as it is, with its audit, if none came out clean.
		audit = TownAudit.check( this );
		if (!audited) { firstAudit = audit; audited = true; }
		if (audit.length > 0 && attempts < MAX_AUDIT_TRIES)
			throw new Error( "Town has contradictions: " + TownAudit.summary( audit ) );
	}

	// How many tries a town gets to come out without contradictions (1 = keep the first that builds)
	public static var MAX_AUDIT_TRIES = 12;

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
			var ph = coastAngle;
			function wobble( s:Float ):Float
				return Math.sin( s * 0.05 + ph ) * (estRadius * 0.12) + Math.sin( s * 0.13 + ph * 2.3 ) * (estRadius * 0.035);
			// The central cell stays on land
			for (v in patches[0].shape)
				coastOffset = Math.max( coastOffset,
					v.x * coastDir.x + v.y * coastDir.y + wobble( v.x * coastNormal.x + v.y * coastNormal.y ) + 4 );

			// The shoreline is the curve proj + wobble(perp) = offset; the sea lies beyond it
			coastCut = {
				f: function( p:Point ) return p.x * coastDir.x + p.y * coastDir.y + wobble( p.x * coastNormal.x + p.y * coastNormal.y ) - coastOffset,
				param: function( p:Point ) return p.x * coastNormal.x + p.y * coastNormal.y,
				at: function( s:Float ) return coastDir.scale( coastOffset - wobble( s ) ).add( coastNormal.scale( s ) ),
				step: 2.5
			};
		}

		var landPatches = coastCut == null ? patches :
			patches.filter( function( p:Patch ) return p == patches[0] || coastCut.f( p.shape.center ) <= 0 );
		if (landPatches.length < nPatches + 2) {
			coastCut = null;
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
		// Shore and bank points stay where the water put them
		for (w in waterbody.concat( riverbed ))
			for (v in w.shape)
				if (!reserved.contains( v ))
					reserved.push( v );

		if (innerWallNeeded && nPatches >= 15) {
			var coreCount = Math.round( nPatches * (0.35 + Random.float() * 0.15) );
			if (coreCount < 3) coreCount = 3;
			corePatches = inner.filter( function( p:Patch ) return cellRank.get( p ) < coreCount );
			for (p in corePatches)
				p.isCore = true;
			var coreWater = innerWater.filter( function( p:Patch ) return cellRank.get( p ) < coreCount );

			innerWall = new CurtainWall( true, this, corePatches.concat( coreWater ), reserved );
			degradeInnerWall();
		}

		border = new CurtainWall( wallsNeeded, this, inner.concat( innerWater ), reserved );
		if (wallsNeeded) {
			wall = border;
		}
		mergeInnerWall();

		var radius = border.getRadius();
		patches = patches.filter( function( p:Patch ) return p.shape.distance( center ) < radius * 3 );
		waterbody = waterbody.filter( function( p:Patch ) return patches.contains( p ) );
		riverbed = riverbed.filter( function( p:Patch ) return patches.contains( p ) );
		findCoastline();

		gates = border.gates;
		if (innerWall != null)
			gates = gates.concat( innerWall.gates );

		if (citadel != null) {
			var castle = new Castle( this, citadel );
			citadel.ward = castle;

			if (citadel.shape.compactness < 0.75)
				throw new Error( "Bad citadel shape!" );

			gates = gates.concat( castle.wall.gates );
			mergeInnerWall();
		}
	}

	// Where the inner wall runs along the town wall or the castle wall it is that wall: it isn't
	// built twice. Those stretches are dropped from the inner wall (and are no ruins either).
	public var merged : Array<Bool> = [];
	private function mergeInnerWall():Void {
		if (innerWall == null) return;
		var len = innerWall.shape.length;
		if (merged.length != len) merged = [for (_ in 0...len) false];
		for (w in [wall, citadel != null && citadel.ward != null ? cast( citadel.ward, Castle ).wall : null]) {
			if (w == null) continue;
			for (i in 0...len) {
				var a = innerWall.shape[i], b = innerWall.shape[(i + 1) % len];
				if (w.shape.findEdge( a, b ) != -1 || w.shape.findEdge( b, a ) != -1) {
					merged[i] = true;
					innerWall.segments[i] = false;
				}
			}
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
			if (index == -1 || result.length > A.length)
				throw new Error( "Broken outline!" );
		} while (index != 0);

		return result;
	}

	public function patchByVertex( v:Point ):Array<Patch> {
		return patches.filter(
			function( patch:Patch ) return patch.shape.contains( v )
		);
	}

	private function buildStreets():Void {

		// Wall points (gates above all: a road and a street joined through a gate have it in the middle)
		// stay put, or smoothing the street would bend the wall into it
		var fixedPts = new Map<Point, Bool>();
		for (w in [wall, innerWall, citadel != null ? cast( citadel.ward, Castle ).wall : null])
			if (w != null) for (v in w.shape) fixedPts.set( v, true );
		function smoothStreet( street:Street ):Void {
			var smoothed = street.smoothVertexEq( 3 );
			for (i in 1...street.length-1)
				if (!waterVerts.exists( street[i] ) && !fixedPts.exists( street[i] )) {
					var to = dryMove( street[i], smoothed[i] );
					// nor may it pull a street against a wall
					var old = street[i].clone();
					street[i].set( to );
					// nor across a bend of the river or a corner of the sea, nor so that a district's
					// outline swings over its neighbour's corners
					if (TownAudit.streetHugsWall( this, street[i - 1], street[i] ) != null || TownAudit.streetHugsWall( this, street[i], street[i + 1] ) != null ||
						(wetRun( street[i - 1], street[i] ) && !wetRun( street[i - 1], old )) || (wetRun( street[i], street[i + 1] ) && !wetRun( old, street[i + 1] )) ||
						!outlinesHold( street[i] ))
						street[i].set( old );
				}
		}

		// A gate no street can reach (its only way in runs along the wall) is walled up, and the
		// streets are laid out again without it; a wall left with no gate can't be used
		var walled = [wall, innerWall, citadel != null ? cast( citadel.ward, Castle ).wall : null, border];
		while (true) {
			streets = [];
			roads = [];
			topology = new Topology( this );
			var unreachable:Array<Point> = [];

			for (gate in gates) {
				// Each gate is connected to the nearest corner of the plaza or to the central junction
				var free = plaza != null ? plaza.shape.filter( function( v ) return !topology.isBlocked( v ) ) : [];
				var end:Point = free.length > 0 ?
					free.min( function( v ) return Point.distance( v, gate ) ) :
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
						else if (wall != null && distToWater( gate ) > 6) {
							// a town gate with no road out to the country (and no water to open on to)
							streets.remove( street );
							unreachable.push( gate );
						}
					}
				} else
					unreachable.push( gate );
			}

			if (unreachable.length == 0) break;
			for (g in unreachable) {
				gates.remove( g );
				for (w in walled) if (w != null) {
					w.gates.remove( g );
					if (w.gates.length == 0) throw new Error( "Unable to build a street!" );
				}
			}
		}

		// The ruined stretches of the inner wall become streets, but not where the wall still stands
		// at either end (a street would run into the end tower), nor across the water
		if (innerWall != null) {
			var len = innerWall.shape.length;
			var sh = innerWall.shape;
			var sg = innerWall.segments;
			for (i in 0...len)
				if (!sg[i] && !sg[(i + len - 1) % len] && !sg[(i + 1) % len] && !merged[i] &&
					!isWaterEdge( sh[i], sh[(i + 1) % len] ) &&
					!TownAudit.inWater( this, GeomUtils.interpolate( sh[i], sh[(i + 1) % len] ), 0 ) &&
					TownAudit.streetHugsWall( this, sh[i], sh[(i + 1) % len] ) == null)
					streets.push( [sh[i], sh[(i + 1) % len]] );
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
					// Every copy of v1 becomes v0: after an earlier merge a patch can hold the same
					// corner twice (duplicates are cleared at the end), and replacing only the first
					// copy left the other behind as a corner of that patch alone, poking into its
					// neighbour once v0 moved
					for (w1 in patchByVertex( v1 )) if (w1 != w) {
						for (i in 0...w1.shape.length) if (w1.shape[i] == v1) w1.shape[i] = v0;
						wards2clean.push( w1 );
					}

					v0.addEq( v1 );
					v0.scaleEq( 0.5 );

					while (w.shape.remove( v1 )) {}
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
			if (p.ward != null || p.withinCity || p.withinWater) return false;
			if (wall != null && p.withinWalls) return false;
			if (waterbody != null && waterbody.contains( p )) return false;
			return getNeighbours( p ).some( function( n:Patch ) return n.withinCity );
		} );
		if (cemeteryCandidates.length == 0) {
			cemeteryCandidates = patches.filter( function( p:Patch )
				return p.ward == null && !p.withinCity && !p.withinWater && (wall == null || !p.withinWalls)
			);
		}
		if (cemeteryCandidates.length > 0) {
			var bestCemetery = cemeteryCandidates.min( function( p:Patch )
				return p.shape.distance( center ) / (p.shape.compactness >= 0.5 ? 1.0 : 0.25)
			);
			bestCemetery.ward = new CemeteryWard( this, bestCemetery );
		}

		// 25% chance for coastal cities to spawn an offshore HarborWard island separated by a water channel
		harborIsland = null;
		if (coastNeeded && waterbody != null && waterbody.length >= 6 && nPatches >= 14 && Random.bool( 0.25 )) {
			var maxDist = border.getRadius() * 2.4;
			var islandCands = waterbody.filter( function( wp:Patch ) {
				var area = Math.abs( wp.shape.square );
				if (area < 70 || area > 3500 || wp.shape.compactness < 0.30) return false;
				if (wp.shape.distance( center ) > maxDist) return false;
				// Must not share an edge with any land patch so a real water channel separates it
				var touchesLand = getNeighbours( wp ).some( function( n:Patch ) return !n.withinWater );
				if (touchesLand) return false;
				// Must be near the coast (at least one neighbor borders land)
				return getNeighbours( wp ).some( function( nw:Patch )
					return getNeighbours( nw ).some( function( nl:Patch ) return !nl.withinWater )
				);
			} );
			if (islandCands.length > 0) {
				var island = islandCands.min( function( wp:Patch ) return wp.shape.distance( center ) );
				waterbody.remove( island );
				island.withinWater = false;
				island.withinCity = true;
				island.withinWalls = false;
				island.ward = new HarborWard( this, island );
				harborIsland = island;
			}
		}

		// 20%: a fortified armory on a hill just outside town
		armoryHill = null;
		if (Random.bool( 0.20 )) {
			var hillCands = patches.filter( function( p:Patch ) {
				if (p.ward != null || p.withinCity || p.withinWater || riverbed.indexOf( p ) != -1) return false;
				if (p.shape.compactness < 0.55) return false;
				var area = Math.abs( p.shape.square );
				if (area < 250 || area > 2500) return false;
				// next to town, but not crossed by the river or touching the sea
				var nb = getNeighbours( p );
				// (a neighbour test misses water that touches only at a corner or runs along an edge)
				return nb.some( function( n:Patch ) return n.withinCity ) && !nb.some( function( n:Patch ) return n.withinWater ) &&
					!touchesSea( p ) && !touchesRiver( p );
			} );
			if (hillCands.length > 0) {
				// the nearest good hill, so the fort overlooks the town
				var hill = hillCands.min( function( p:Patch ) return p.shape.centroid.length / p.shape.compactness );
				hill.ward = new ArmoryHill( this, hill );
				armoryHill = hill;
			}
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
				patch.ward = Random.bool( 0.78 ) ?
					new Farm( this, patch ) :
					new Ward( this, patch );
	}

	private function buildBridges():Void {
		bridges = [];
		if (bridgeLinks.length == 0) return;

		var isLink = new Map<Point, Array<Point>>();
		for (l in bridgeLinks) {
			if (!isLink.exists( l[0] )) isLink.set( l[0], [] );
			if (!isLink.exists( l[1] )) isLink.set( l[1], [] );
			isLink.get( l[0] ).push( l[1] );
			isLink.get( l[1] ).push( l[0] );
		}

		for (artery in arteries)
			for (i in 0...artery.length - 1) {
				var a0 = artery[i];
				var a1 = artery[i + 1];
				var l = isLink.get( a0 );
				if (l == null || l.indexOf( a1 ) == -1) continue;

				var bDir = a1.subtract( a0 );
				if (bDir.length < 0.001) continue;
				bDir.normalize( 1 );
				// From quay to quay, a little past each bank
				var pStart = a0.subtract( bDir.scale( 0.55 ) );
				var pEnd = a1.add( bDir.scale( 0.55 ) );
				var pt = GeomUtils.interpolate( a0, a1, 0.5 );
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
				var nearCore = Point.distance( pt, plazaPos ) < border.getRadius() * 0.52;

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

	// ---------- water ----------

	private static inline var SEA = 1;
	private static inline var RIVER = 2;

	// Too small or thin to build on: left to the water instead
	private static function isSliver( shape:Array<Point> ):Bool {
		var poly:Polygon = shape;
		var area = Math.abs( poly.square );
		return area < 16 || area / poly.perimeter < 0.7;
	}

	// The river's centre line, laid out before anything else is built
	private function riverCentre( radius:Float ):Array<Point> {
		var randomAngle = Random.float() * Math.PI * 2;
		var a = riverAngle != null ? riverAngle : (coastCut != null ? coastAngle : randomAngle);
		var dir = new Point( Math.cos( a ), Math.sin( a ) );
		var normal = new Point( -dir.y, dir.x );
		var extent = radius * 3.1;

		var side = Random.bool() ? 1.0 : -1.0;
		var midOffset = side * radius * (0.25 + Random.float() * 0.45);
		var mid = normal.scale( midOffset );
		var pStart = dir.scale( -extent ).add( normal.scale( midOffset + (Random.float() - 0.5) * radius * 0.8 ) );
		var pEnd = dir.scale( extent ).add( normal.scale( midOffset + (Random.float() - 0.5) * radius * 0.8 ) );

		var nCtrl = 19;
		var phase1 = Random.float() * Math.PI * 2;
		var phase2 = Random.float() * Math.PI * 2;
		var amp1 = radius * (0.20 + Random.float() * 0.16);
		var amp2 = radius * (0.07 + Random.float() * 0.06);

		// Keep clear of the central cell (the plaza or the central junction)
		var c0 = patches[0].shape;
		var cc = c0.center;
		var clear = 0.0;
		for (v in c0) clear = Math.max( clear, Point.distance( v, cc ) );
		clear += riverWidth / 2 + 4;

		var ctrl:Array<Point> = [];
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
			// Pushed sideways, across the river's course, not straight out from the centre: a
			// point pushed outward could land behind its neighbours and fold the river into a
			// hairpin tighter than its own width, where the banks cross over each other
			var q = pt.subtract( cc );
			if (q.length < clear) {
				var a = q.x * normal.x + q.y * normal.y;
				var b2 = q.x * q.x + q.y * q.y - a * a;
				var k = (a >= 0 ? 1 : -1) * Math.sqrt( Math.max( 0, clear * clear - b2 ) ) - a;
				pt = pt.add( normal.scale( k ) );
			}
			ctrl.push( pt );
		}

		var pts = ctrl;
		for (iter in 0...4) {
			var next:Array<Point> = [pts[0]];
			for (i in 0...pts.length - 1) {
				next.push( GeomUtils.interpolate( pts[i], pts[i + 1], 0.25 ) );
				next.push( GeomUtils.interpolate( pts[i], pts[i + 1], 0.75 ) );
			}
			next.push( pts[pts.length - 1] );
			pts = next;
		}

		// Ease any bend tighter than the river is wide (inside a bend that tight the banks
		// would cross), but never back into the clearance around the centre
		var half = riverWidth / 2;
		for (pass in 0...60) {
			var eased = false;
			for (i in 1...pts.length - 1) {
				if (turnRadius( pts[i - 1], pts[i], pts[i + 1] ) >= half * 1.8) continue;
				var m = new Point( (pts[i - 1].x + pts[i + 1].x) / 2, (pts[i - 1].y + pts[i + 1].y) / 2 );
				var np = GeomUtils.interpolate( pts[i], m, 0.6 );
				// (Chaikin's chords already dip a little inside the clearance; easing may go as far as
				// the river's half-width further in, which still keeps the water off the centre)
				if (Point.distance( np, cc ) < Math.min( clear, Point.distance( pts[i], cc ) ) - half) continue;
				pts[i] = np;
				eased = true;
			}
			if (!eased) break;
		}

		if (TownAudit.debug) {
			var mr = Math.POSITIVE_INFINITY, at = null;
			for (i in 1...pts.length - 1) { var r = turnRadius( pts[i - 1], pts[i], pts[i + 1] ); if (r < mr) { mr = r; at = pts[i]; } }
			trace( 'river: min radius $mr at $at, half $half, clear $clear, pts ${pts.length}' );
		}
		// Run straight on past the ends so every cell it reaches is cut cleanly
		var d0 = pts[0].subtract( pts[1] );
		d0.normalize( radius * 3 );
		var d1 = pts[pts.length - 1].subtract( pts[pts.length - 2] );
		d1.normalize( radius * 3 );
		pts.unshift( pts[0].add( d0 ) );
		pts.push( pts[pts.length - 1].add( d1 ) );

		// A river runs into the sea, never out of it
		if (coastCut != null && coastCut.f( pts[0] ) > coastCut.f( pts[pts.length - 1] ))
			pts.reverse();
		return pts;
	}

	// Radius of the circle through three points (infinite when they are in a line)
	static function turnRadius( a:Point, b:Point, c:Point ):Float {
		var ab = Point.distance( a, b ), bc = Point.distance( b, c ), ca = Point.distance( c, a );
		var cross = Math.abs( (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x) );
		return cross < 1e-9 ? Math.POSITIVE_INFINITY : ab * bc * ca / (2 * cross);
	}

	// Cuts the sea and the river out of the cells. Each cell becomes land, sea and river pieces
	// that share their edges, so the shore and banks are real edges of the town's layout.
	private function cutWater():Void {
		var rankOf = new Map<Patch, Int>();
		for (i in 0...inner.length) rankOf.set( inner[i], i );
		innerCells = inner.length;

		var coastWC = coastCut != null ? new WaterCut( coastCut ) : null;

		var line:CurveLine = null;
		var leftWC:WaterCut = null;
		var rightWC:WaterCut = null;
		if (riverNeeded) {
			var refIdx = Std.int( Math.min( nPatches, patches.length - 1 ) );
			line = new CurveLine( riverCentre( patches[refIdx].shape.center.length ) );
			riverLine = line;
			leftWC = new WaterCut( line.bank( riverWidth / 2, -1, 2.5 ) );
			rightWC = new WaterCut( line.bank( riverWidth / 2, 1, 2.5 ) );
		}

		var newPatches:Array<Patch> = [];
		var newInner:Array<Patch> = [];
		waterbody = [];
		riverbed = [];
		innerWater = [];
		cellRank = new Map();
		var citadelCut = false;

		for (cell in patches) {
			var pieces:Array<{shape:Array<Point>, kind:Int}> = [];

			if (coastWC != null) {
				var cut = coastWC.cut( cell.shape );
				for (pc in cut)
					pieces.push( {shape: pc.shape, kind: pc.pos || (cut.length > 1 && isSliver( pc.shape )) ? SEA : 0} );
			} else
				pieces.push( {shape: cell.shape, kind: 0} );

			if (line != null) {
				var next:Array<{shape:Array<Point>, kind:Int}> = [];
				for (pc in pieces) {
					if (pc.kind == SEA) {
						// The sea is not cut, but its edges take the bank points so they match the land's
						next.push( {shape: rightWC.insertOnly( leftWC.insertOnly( pc.shape ) ), kind: SEA} );
						continue;
					}
					var left = leftWC.cut( pc.shape );
					for (l in left) {
						if (!l.pos && !(left.length > 1 && isSliver( l.shape ))) {
							next.push( {shape: rightWC.insertOnly( l.shape ), kind: 0} );
							continue;
						}
						var right = rightWC.cut( l.shape );
						for (r in right)
							next.push( {shape: r.shape, kind: r.pos || (right.length > 1 && isSliver( r.shape )) ? RIVER : 0} );
					}
				}
				pieces = next;
			}

			var rank = rankOf.exists( cell ) ? rankOf.get( cell ) : -1;

			if (pieces.length == 1 && pieces[0].kind == 0) {
				// Untouched by water (perhaps with bank points added to its edges)
				var shape:Array<Point> = cell.shape;
				if (pieces[0].shape != shape) cell.shape = new Polygon( pieces[0].shape );
				newPatches.push( cell );
				if (rank >= 0) {
					newInner.push( cell );
					cellRank.set( cell, rank );
				}
				continue;
			}

			if (cell == plaza || cell == patches[0])
				throw new Error( "Water through the centre!" );
			var cityCell = cell.withinCity && cell != citadel;
			if (cell == citadel) citadelCut = true;

			for (pc in pieces) {
				var p = new Patch( pc.shape );
				switch (pc.kind) {
					case SEA:
						p.withinWater = true;
						waterbody.push( p );
					case RIVER:
						p.withinWater = true;
						p.withinCity = cityCell;
						p.withinWalls = cityCell && cell.withinWalls;
						riverbed.push( p );
						if (rank >= 0) {
							innerWater.push( p );
							cellRank.set( p, rank );
						}
					default:
						p.withinCity = cityCell;
						p.withinWalls = cityCell && cell.withinWalls;
						if (rank >= 0) {
							newInner.push( p );
							cellRank.set( p, rank );
						}
				}
				newPatches.push( p );
			}
		}

		patches = newPatches;
		inner = newInner;
		if (inner.length == 0)
			throw new Error( "No land for the town!" );

		if (citadelCut) {
			// The castle needs a whole cell beside the town
			citadel = null;
			var reach = 0.0;
			var area = 0.0;
			for (p in inner) {
				for (v in p.shape) reach = Math.max( reach, Point.distance( v, center ) );
				area = Math.max( area, Math.abs( p.shape.square ) );
			}
			for (p in patches)
				if (!p.withinWater && !p.withinCity && !cellRank.exists( p ) && p.shape.compactness >= 0.75 &&
					Math.abs( p.shape.square ) <= area * 1.5 && Point.distance( p.shape.centroid, center ) < reach * 1.3 &&
					getNeighbours( p ).some( function( n:Patch ) return cellRank.exists( n ) && !n.withinWater )) {
					citadel = p;
					citadel.withinCity = true;
					break;
				}
		}

		waterVerts = new Map();
		seaEdges = new Map();
		riverEdges = new Map();
		function addEdge( m:Map<Point, Array<Point>>, a:Point, b:Point ) {
			if (!m.exists( a )) m.set( a, [] );
			m.get( a ).push( b );
			if (!m.exists( b )) m.set( b, [] );
			m.get( b ).push( a );
		}
		for (w in waterbody) w.shape.forEdge( function( a, b ) { waterVerts.set( a, true ); addEdge( seaEdges, a, b ); } );
		for (w in riverbed) w.shape.forEdge( function( a, b ) { waterVerts.set( a, true ); addEdge( riverEdges, a, b ); } );

		if (line != null) {
			river = line.pts;
			// Ends a little way out to sea
			if (coastCut != null) {
				var end = river.length;
				for (i in 0...river.length)
					if (coastCut.f( river[i] ) > riverWidth * 2) {
						end = i + 1;
						break;
					}
				river = river.slice( 0, end );
			}

			// Where a river piece's outline goes from one bank to the other (along a cell edge,
			// perhaps through a cell corner standing in the water), a street can cross on a bridge
			var seen = new Map<Point, Array<Point>>();
			function bankOf( v:Point ):Int
				return leftWC.onCurve.exists( v ) ? -1 : (rightWC.onCurve.exists( v ) ? 1 : 0);
			for (w in riverbed) {
				var sh = w.shape;
				var len = sh.length;
				for (i in 0...len) {
					var a = sh[i];
					var sa = bankOf( a );
					if (sa == 0) continue;
					// Next bank point along the outline, past any points out in the water
					var j = 1;
					while (j < len && bankOf( sh[(i + j) % len] ) == 0) j++;
					if (j >= len) continue;
					var b = sh[(i + j) % len];
					if (bankOf( b ) != -sa) continue;
					if (seen.exists( b ) && seen.get( b ).indexOf( a ) != -1) continue;
					// A bridge goes across the river: not a long slant that runs along it
					if (!crossesSquarely( a, b )) continue;
					if (!seen.exists( a )) seen.set( a, [] );
					seen.get( a ).push( b );
					bridgeLinks.push( [a, b] );
				}
			}
		}
	}

	// Whether a bank-to-bank line crosses the river at 45 degrees or more and isn't much longer
	// than the river is wide
	public function crossesSquarely( a:Point, b:Point ):Bool {
		var d = b.subtract( a );
		var len = d.length;
		if (len < 0.001 || len > riverWidth * 2.5) return false;
		var t = nearestRiverDir( GeomUtils.interpolate( a, b, 0.5 ) );
		if (t == null || t.length < 0.001) return true;
		var cos = Math.abs( (d.x * t.x + d.y * t.y) / (len * t.length) );
		return cos <= Math.cos( Math.PI / 4 );
	}

	// Where a point being smoothed may go: back where it was if the move would put it in the water
	// (or within a step of the shore), so smoothing walls and streets never drags land into the sea
	public function dryMove( from:Point, to:Point ):Point {
		if (coastCut != null && coastCut.f( to ) > -1.0) return from;
		if (riverLine != null && Math.abs( riverLine.locate( to ).s ) < riverWidth / 2 + 1.0) return from;
		return to;
	}

	// Whether the straight line a-b runs through the water (other than as a river crossing)
	public function wetRun( a:Point, b:Point ):Bool {
		if (bridgeLinks != null && Lambda.exists( bridgeLinks, function( l ) return (l[0] == a && l[1] == b) || (l[0] == b && l[1] == a) )) return false;
		for (k in 1...8)
			if (TownAudit.inWater( this, GeomUtils.interpolate( a, b, k / 8 ), 0.5 )) return true;
		return false;
	}

	// Whether the straight line a-b runs inside the polygon and clear of the water
	public function chordInside( poly:Polygon, a:Point, b:Point ):Bool {
		for (k in 1...10) {
			var p = GeomUtils.interpolate( a, b, k / 10 );
			if (!pointInPolygon( p, poly ) || dryMove( null, p ) == null) return false;
		}
		return true;
	}

	public inline function isSeaEdge( a:Point, b:Point ):Bool
		return seaEdges != null && seaEdges.exists( a ) && seaEdges.get( a ).indexOf( b ) != -1;

	public inline function isRiverEdge( a:Point, b:Point ):Bool
		return riverEdges != null && riverEdges.exists( a ) && riverEdges.get( a ).indexOf( b ) != -1;

	public inline function isWaterEdge( a:Point, b:Point ):Bool
		return isSeaEdge( a, b ) || isRiverEdge( a, b );

	// The shore: edges between the sea and the land, joined into lines
	private function findCoastline():Void {
		coastline = shoreLines( waterbody );
		riverBanks = shoreLines( riverbed );
	}

	// Edges of the given water pieces that face land, chained into lines
	private function shoreLines( water:Array<Patch> ):Array<Array<Point>> {
		var lines:Array<Array<Point>> = [];
		if (water == null) return lines;
		var landDir = new Map<Point, Array<Point>>();
		for (p in patches) if (!p.withinWater && (riverbed == null || riverbed.indexOf( p ) == -1))
			p.shape.forEdge( function( a, b ) {
				if (!landDir.exists( a )) landDir.set( a, [] );
				landDir.get( a ).push( b );
			} );

		var segs:Array<Array<Point>> = [];
		var next = new Map<Point, Point>();
		var prev = new Map<Point, Point>();
		for (w in water)
			w.shape.forEdge( function( a, b ) {
				if (landDir.exists( b ) && landDir.get( b ).indexOf( a ) != -1) {
					segs.push( [a, b] );
					next.set( a, b );
					prev.set( b, a );
				}
			} );

		var used = new Map<Point, Bool>();
		for (seg in segs) {
			if (used.exists( seg[0] )) continue;
			var start = seg[0];
			var guard = 0;
			while (prev.exists( start ) && prev.get( start ) != seg[0] && guard++ < segs.length)
				start = prev.get( start );
			var l = [start];
			var cur = start;
			while (next.exists( cur ) && !used.exists( cur )) {
				used.set( cur, true );
				cur = next.get( cur );
				l.push( cur );
			}
			if (l.length >= 2) lines.push( l );
		}
		return lines;
	}

	// Wall stretches that cross the river: runs of wall with river water on both sides, bank to bank
	private function findWaterGates():Void {
		waterGates = [];
		var landEdges = new Map<Point, Array<Point>>();
		for (p in patches) if (!p.withinWater)
			p.shape.forEdge( function( a, b ) {
				if (!landEdges.exists( a )) landEdges.set( a, [] );
				landEdges.get( a ).push( b );
				if (!landEdges.exists( b )) landEdges.set( b, [] );
				landEdges.get( b ).push( a );
			} );
		function crossesWater( a:Point, b:Point ):Bool
			return isRiverEdge( a, b ) && !(landEdges.exists( a ) && landEdges.get( a ).indexOf( b ) != -1);

		// The castle first, then the town wall, then the inner wall: where two cross the river at the
		// same place, the bigger wall's bank towers stand and the other's don't
		var walls = [citadel != null ? cast( citadel.ward, Castle ).wall : null, wall, innerWall];
		var bankTowers:Array<{p:Point, r:Float}> = [];
		for (w in walls) if (w != null) {
			var len = w.shape.length;
			// Start from an edge on land so no run is split across the start of the loop
			var start = -1;
			for (i in 0...len)
				if (!crossesWater( w.shape[i], w.shape[(i + 1) % len] )) {
					start = i;
					break;
				}
			if (start == -1) continue;
			var runs:Array<{first:Int, n:Int}> = [];
			var k = 1;
			while (k <= len) {
				var i = (start + k) % len;
				if (!crossesWater( w.shape[i], w.shape[(i + 1) % len] )) {
					k++;
					continue;
				}
				var n = 0;
				while (n < len && crossesWater( w.shape[(i + n) % len], w.shape[(i + n + 1) % len] ))
					n++;
				runs.push( {first: i, n: n} );
				k += n;
			}
			// Two crossings a step apart (a sliver of bank between them) are one river gate
			var r = 0;
			while (r < runs.length - 1) {
				var a = runs[r], b = runs[r + 1];
				var gapEnd = (a.first + a.n) % len;
				var gap = 0.0, steps = 0;
				var j = gapEnd;
				while (j != b.first && steps < len) {
					gap += Point.distance( w.shape[j], w.shape[(j + 1) % len] );
					j = (j + 1) % len;
					steps++;
				}
				if (gap < 4.5) {
					a.n = a.n + steps + b.n;
					runs.splice( r + 1, 1 );
				} else
					r++;
			}
			var rT = TOWER_R * (w == innerWall ? 0.78 : 1.0) * 1.05;
			// A bank tower keeps off other bank towers and off the streets along the bank
			function free( p:Point ):Bool {
				for (q in bankTowers) if (Point.distance( q.p, p ) < (q.r + rT) * 0.9) return false;
				if (arteries != null)
					for (art in arteries) for (k in 0...art.length - 1)
						if (TownAudit.segPointDist( art[k], art[k + 1], p ) < rT + TownAudit.ROAD_HALF) return false;
				return true;
			}
			for (run in runs) {
				var standing = true;
				for (m in 0...run.n) standing = standing && w.segments[(run.first + m) % len];
				var pa = w.shape[run.first], pb = w.shape[(run.first + run.n) % len];
				var ta = standing && free( pa );
				if (ta) bankTowers.push( {p: pa, r: rT} );
				var tb = standing && free( pb );
				if (tb) bankTowers.push( {p: pb, r: rT} );
				waterGates.push( {wall: w, a: pa, b: pb, standing: standing, towerA: ta, towerB: tb} );
			}
		}
	}

	// ---------- where things are: water, bridges and the hill, for placing and naming ----------

	public function touchesSea( p:Patch ):Bool {
		if (seaEdges != null) for (v in p.shape) if (seaEdges.exists( v )) return true;
		return false;
	}

	public function touchesRiver( p:Patch ):Bool {
		if (riverEdges != null) for (v in p.shape) if (riverEdges.exists( v )) return true;
		return false;
	}

	public function hasWater():Bool
		return (waterbody != null && waterbody.length > 0) || (river != null && river.length >= 2);

	public function distToSea( pt:Point ):Float {
		var best = Math.POSITIVE_INFINITY;
		if (coastline != null)
			for (l in coastline) for (i in 0...l.length - 1) {
				var d = pointToSegmentDist( pt, l[i], l[i + 1] );
				if (d < best) best = d;
			}
		return best;
	}

	// Distance to the nearest shore or river bank
	public function distToWater( pt:Point ):Float
		return Math.min( distToSea( pt ), distToRiver( pt ) - riverWidth / 2 );

	// Whether a site (a landmark's footprint) has what it needs beside it: "sea", "river" or "water"
	public function siteHas( need:String, poly:Polygon ):Bool {
		var dSea = Math.POSITIVE_INFINITY, dRiv = Math.POSITIVE_INFINITY;
		for (v in poly) {
			dSea = Math.min( dSea, distToSea( v ) );
			dRiv = Math.min( dRiv, distToRiver( v ) - riverWidth / 2 );
		}
		return switch (need) {
			case "sea": dSea < 6;
			case "river": dRiv < 6;
			default: dSea < 6 || dRiv < 6;
		};
	}

	function bridgeNear( pt:Point, d:Float ):Bool {
		if (bridges != null) for (b in bridges)
			if (Point.distance( b.path[Std.int( b.path.length / 2 )], pt ) < d) return true;
		return false;
	}

	public function townPlace():PlaceWords.PlaceContext
		return {
			sea: waterbody != null && waterbody.length > 0,
			river: river != null && river.length >= 2,
			bridge: bridges != null && bridges.length > 0,
			hill: armoryHill != null,
			crops: null
		};

	public function wardPlace( patch:Patch ):PlaceWords.PlaceContext {
		var onBridge = false;
		if (bridges != null) for (b in bridges) {
			var mid = b.path[Std.int( b.path.length / 2 )];
			if (pointInPolygon( mid, patch.shape ) || TownAudit.polyPointDist( patch.shape, b.start ) < 3 || TownAudit.polyPointDist( patch.shape, b.end ) < 3) {
				onBridge = true;
				break;
			}
		}
		var crops:Array<String> = null;
		if (Std.isOfType( patch.ward, Farm )) {
			crops = [];
			var f:Farm = cast patch.ward;
			if (f.fields != null) for (fd in f.fields) if (crops.indexOf( fd.crop ) == -1) crops.push( fd.crop );
		}
		return {
			sea: touchesSea( patch ),
			river: touchesRiver( patch ),
			bridge: onBridge,
			hill: armoryHill != null && (patch == armoryHill || patch.shape.borders( armoryHill.shape )),
			crops: crops
		};
	}

	public function pointPlace( pt:Point ):PlaceWords.PlaceContext
		return {
			sea: distToSea( pt ) < 6,
			river: distToRiver( pt ) - riverWidth / 2 < 6,
			bridge: bridgeNear( pt, 10 ),
			hill: armoryHill != null && TownAudit.polyPointDist( armoryHill.shape, pt ) < 4,
			crops: null
		};

	public function streetPlace( street:Array<Point> ):PlaceWords.PlaceContext {
		var sea = false, riv = false, br = false;
		for (i in 0...street.length) {
			var v = street[i];
			if (seaEdges != null && seaEdges.exists( v )) sea = true;
			if (riverEdges != null && riverEdges.exists( v )) riv = true;
			if (i > 0) for (l in bridgeLinks)
				if ((l[0] == v && l[1] == street[i - 1]) || (l[1] == v && l[0] == street[i - 1])) br = true;
		}
		return {sea: sea, river: riv || br, bridge: br, hill: false, crops: null};
	}

	public function isWaterPoint( pt:Point ):Bool {
		for (w in waterbody) if (pointInPolygon( pt, w.shape )) return true;
		for (w in riverbed) if (pointInPolygon( pt, w.shape )) return true;
		return false;
	}

	// Boats moored at piers, out at sea and along the river. Each kind has its place: cogs and
	// fishing boats at the quays and at sea, barges, rowboats and fishing boats on the river, tied up
	// along a bank at uneven intervals with now and then one out in the stream. No boat lies on
	// land, under a bridge or on another boat.
	private function findMooredShips():Array<Ship> {
		var ships:Array<Ship> = [];
		function make( kind:String, sailing:Bool ):Ship {
			var len = switch (kind) {
				case "cog": 3.6 + Random.float() * 0.8;
				case "barge": 3.0 + Random.float() * 0.8;
				case "fishing": 2.1 + Random.float() * 0.5;
				default: 1.5 + Random.float() * 0.4;
			}
			var wid = len * (switch (kind) { case "cog": 0.4; case "barge": 0.36; case "fishing": 0.4; default: 0.4; });
			return {p: null, ang: 0, kind: kind, len: len, wid: wid, sailing: sailing, look: Random.int( 0, 1000 )};
		}
		// the whole hull afloat, off the bridges, and clear of the other boats
		function fits( sh:Ship, margin:Float ):Bool {
			var u = new Point( Math.cos( sh.ang ), Math.sin( sh.ang ) );
			var nn = new Point( -u.y, u.x );
			for (q in [sh.p, sh.p.add( u.scale( sh.len / 2 ) ), sh.p.subtract( u.scale( sh.len / 2 ) ),
				sh.p.add( nn.scale( sh.wid / 2 ) ), sh.p.subtract( nn.scale( sh.wid / 2 ) )])
				if (!TownAudit.inWater( this, q, margin )) return false;
			if (!clearOfBridges( sh.p, sh.len / 2 + 0.8 )) return false;
			for (o in ships) if (shipsClash( o, sh, 0.6 )) return false;
			// not lying across a pier (its own or the next one along)
			var hull = new Polygon( [sh.p.add( u.scale( sh.len * 0.45 ) ).add( nn.scale( sh.wid * 0.4 ) ), sh.p.add( u.scale( sh.len * 0.45 ) ).subtract( nn.scale( sh.wid * 0.4 ) ),
				sh.p.subtract( u.scale( sh.len * 0.45 ) ).subtract( nn.scale( sh.wid * 0.4 ) ), sh.p.subtract( u.scale( sh.len * 0.45 ) ).add( nn.scale( sh.wid * 0.4 ) )] );
			for (pt in patches) if (pt.ward != null && Std.isOfType( pt.ward, HarborWard )) {
				var hw:HarborWard = cast pt.ward;
				if (hw.piers != null) for (pier in hw.piers) if (Ward.polysOverlap( hull, pier, 0.15 )) return false;
			}
			// and no huddles: at most one other boat close by
			if (ships.filter( function( o ) return Point.distance( o.p, sh.p ) < 5.0 ).length >= 1 &&
				Lambda.exists( ships, function( o ) return Point.distance( o.p, sh.p ) < 5.0 &&
					ships.filter( function( o2 ) return o2 != o && Point.distance( o2.p, o.p ) < 5.0 ).length >= 1 )) return false;
			if (ships.filter( function( o ) return Point.distance( o.p, sh.p ) < 5.0 ).length >= 2) return false;
			return true;
		}

		// at the piers: alongside, bow to sea
		for (patch in patches)
			if (patch.ward != null && Std.isOfType( patch.ward, HarborWard )) {
				var hw:HarborWard = cast patch.ward;
				if (hw.piers != null)
					for (pier in hw.piers) {
						if (Random.bool( 0.25 )) continue;
						var sh = make( Random.bool( 0.35 ) ? "cog" : (Random.bool( 0.6 ) ? "fishing" : "rowboat"), false );
						var c = pier.centroid;
						var ang = Ward.longestEdgeAngle( pier );
						var side = Random.bool() ? 1 : -1;
						var off = sh.wid / 2 + 0.75;
						sh.p = c.add( new Point( Math.cos( ang + Math.PI * 0.5 ) * off * side, Math.sin( ang + Math.PI * 0.5 ) * off * side ) );
						sh.ang = ang + (Random.bool() ? 0 : Math.PI);
						if (fits( sh, -0.2 )) ships.push( sh );
					}
			}

		// out at sea: a few cogs under sail and fishing boats
		for (wp in waterbody) {
			var c = wp.shape.centroid;
			if (Point.distance( c, center ) < cityRadius * 1.45 && Math.abs( wp.shape.square ) > 45.0 && Random.bool( 0.45 )) {
				var sh = make( Random.bool( 0.45 ) ? "cog" : "fishing", true );
				sh.p = c;
				sh.ang = Random.float() * Math.PI * 2;
				if (fits( sh, 0.5 )) ships.push( sh );
			}
		}

		// along the river, near the town
		if (river.length >= 3) {
			var gap = 6.0 + Random.float() * 10.0;
			var walked = 0.0;
			for (i in 1...river.length) {
				var a = river[i - 1], b = river[i];
				var segLen = Point.distance( a, b );
				walked += segLen;
				if (walked < gap || segLen < 0.001) continue;
				if (Point.distance( b, center ) > cityRadius * 1.5) continue;
				walked = 0;
				gap = 6.0 + Random.float() * 12.0;
				if (Random.bool( 0.3 )) continue;
				var r = Random.float();
				var kind = r < 0.4 ? "rowboat" : (r < 0.7 ? "barge" : (r < 0.92 || riverWidth < 7 ? "fishing" : "cog"));
				var sh = make( kind, false );
				var u = b.subtract( a );
				u.normalize( 1 );
				var nn = new Point( -u.y, u.x );
				var flow = Math.atan2( u.y, u.x );
				if (Random.bool( 0.2 )) {
					// out in the stream, going with or against it
					sh.p = b.add( nn.scale( (Random.float() - 0.5) * riverWidth * 0.3 ) );
					sh.ang = flow + (Random.bool() ? 0 : Math.PI) + (Random.float() - 0.5) * 0.2;
				} else {
					// tied up by a bank, sometimes a little askew
					var side = Random.bool() ? 1 : -1;
					sh.p = b.add( nn.scale( side * (riverWidth / 2 - sh.wid / 2 - 0.55) ) );
					sh.ang = flow + (Random.bool() ? 0 : Math.PI) + (Random.float() - 0.5) * 0.35;
				}
				if (fits( sh, 0.15 )) ships.push( sh );
			}
		}

		return ships.slice( 0, Std.int( Math.min( 24, ships.length ) ) );
	}

	// Whether two boats lie on each other (each hull taken as a disc a little shorter than it is)
	public static function shipsClash( a:Ship, b:Ship, pad:Float=0 ):Bool
		return Point.distance( a.p, b.p ) < (a.len + b.len) * 0.5 * 0.85 + pad;

	// Whether a point is clear of every bridge deck by pad
	private function clearOfBridges( p:Point, pad:Float ):Bool {
		for (br in bridges)
			for (k in 0...br.path.length - 1)
				if (pointToSegmentDist( p, br.path[k], br.path[k + 1] ) < br.width / 2 + pad) return false;
		return true;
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

	public static function pointInPolygon( p:Point, poly:Polygon ):Bool {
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

	private function buildGeometry() {
		// Blocks already stop at the shore and river banks, so nothing needs clearing away afterwards
		for (patch in patches)
			if (patch.ward != null) {
				patch.ward.createGeometry();
				patch.ward.yardDetail = YardDetail.generate( this, patch.ward );
			}
	}

	// 18%: the town was besieged. One quarter, facing where the attack came from, is left with
	// burnt-out shells and patched-up houses; a few scars elsewhere.
	private function addWarDamage():Void {
		warSector = null;
		if (!Random.bool( 0.18 )) return;
		var ang:Float;
		if (gates != null && gates.length > 0) {
			var gt = gates[Random.int( 0, gates.length )];
			ang = Math.atan2( gt.y - center.y, gt.x - center.x );
		} else
			ang = Random.float() * Math.PI * 2;
		var spread = 0.45 + Random.float() * 0.35;
		warSector = {angle: ang, spread: spread};
		var r0 = cityRadius > 0 ? cityRadius : 40.0;
		for (patch in patches) {
			if (!patch.withinCity || patch.ward == null || patch.ward.buildings == null) continue;
			if (Std.isOfType( patch.ward, Castle )) continue;
			for (b in patch.ward.buildings) {
				var c = b.shape.centroid;
				var a = Math.atan2( c.y - center.y, c.x - center.x );
				var da = Math.abs( Math.atan2( Math.sin( a - ang ), Math.cos( a - ang ) ) );
				// damage is worst in the sector and toward the walls
				var hit = da < spread ? (1 - da / spread) * (0.45 + 0.55 * Math.min( 1, c.length / r0 )) : 0.0;
				var r = Random.float();
				if (r < hit * 0.55 + 0.02) {
					b.state = 2;
					b.ridges = [];
					b.hips = [];
				} else if (r < hit * 0.95 + 0.06)
					b.state = 1;
			}
		}
	}

	// 30% of coastal towns: a lighthouse on the most seaward point of the shore that has room for
	// it: out in the country, clear of streets, bridges, the river and the walls, with dry ground
	// behind it for the keeper's cottage
	private function placeLighthouse():Void {
		lighthouse = null;
		if (coastline == null || coastline.length == 0 || !Random.bool( 0.30 )) return;
		var dir = new Point( Math.cos( coastAngle ), Math.sin( coastAngle ) );
		var walls = TownAudit.allWalls( this );
		function clearOf( q:Point, pad:Float ):Bool {
			if (arteries != null)
				for (art in arteries) for (k in 0...art.length - 1)
					if (pointToSegmentDist( q, art[k], art[k + 1] ) < TownAudit.ROAD_HALF + pad) return false;
			if (!clearOfBridges( q, pad )) return false;
			if (riverLine != null && Math.abs( riverLine.locate( q ).s ) < riverWidth / 2 + pad) return false;
			for (w in walls) {
				var sh = w.wall.shape;
				for (i in 0...sh.length)
					if (pointToSegmentDist( q, sh[i], sh[(i + 1) % sh.length] ) < w.half + pad + 1.5) return false;
			}
			return true;
		}
		var best:Point = null;
		var bestSea = 0.0;
		var bestScore = -1e9;
		for (l in coastline) for (p in l) {
			var d = p.length;
			if (d < 8 || (cityRadius > 0 && d > cityRadius * 1.6)) continue;
			var score = p.x * dir.x + p.y * dir.y - d * 0.15;
			if (score <= bestScore) continue;
			var sea = seawardAt( p );
			var u = new Point( Math.cos( sea ), Math.sin( sea ) );
			var home = p.subtract( u.scale( LIGHTHOUSE_HOME ) );
			// the cottage stands on dry land, out in the country
			if (coastCut.f( home ) > -1.5 || coastCut.f( p.subtract( u.scale( LIGHTHOUSE_HOME + 1.2 ) ) ) > -1.5) continue;
			var at = patches.filter( function( q ) return q.shape.contains( home ) || pointInPolygon( home, q.shape ) );
			if (at.length == 0 || at[0].withinCity || at[0].withinWater) continue;
			if (!clearOf( p, 4.0 ) || !clearOf( home, 3.0 )) continue;
			bestScore = score;
			best = p;
			bestSea = sea;
		}
		if (best != null) {
			lighthouse = new Point( best.x, best.y );
			lighthouseSea = bestSea;
		}
	}

	// How far inland of the light the keeper's cottage stands
	public static inline var LIGHTHOUSE_HOME = 2.9;
	// Which way the sea lies from the light (an angle), set with it
	public var lighthouseSea : Float = 0;

	// The way out to sea at a point on the shore: up the slope of the coast's distance field
	private function seawardAt( p:Point ):Float {
		var e = 1.0;
		var gx = coastCut.f( new Point( p.x + e, p.y ) ) - coastCut.f( new Point( p.x - e, p.y ) );
		var gy = coastCut.f( new Point( p.x, p.y + e ) ) - coastCut.f( new Point( p.x, p.y - e ) );
		return gx * gx + gy * gy > 1e-9 ? Math.atan2( gy, gx ) : coastAngle;
	}

	// The ground the lighthouse takes: its tower and the keeper's cottage
	public function lighthouseGround():Array<Polygon> {
		if (lighthouse == null) return [];
		var u = new Point( Math.cos( lighthouseSea ), Math.sin( lighthouseSea ) );
		var tower = Polygon.regular( 8, 2.4 );
		tower.offset( lighthouse );
		var home = Polygon.rect( 2.9, 1.8 );
		home.rotate( lighthouseSea + Math.PI / 2 );
		home.offset( lighthouse.subtract( u.scale( LIGHTHOUSE_HOME ) ) );
		return [tower, home];
	}

	private function generateNames():Void {
		var gen = new NameGenerator();
		// Every name is chosen to fit where the place is: its water, bridges and hills
		name = gen.generateCityName( townPlace() );

		for (patch in patches)
			if (patch.ward != null)
				patch.ward.name = gen.generateWardName( patch.ward, wardPlace( patch ) );

		var castleGates = citadel != null ? cast( citadel.ward, Castle ).wall.gates : [];
		gateNames = [for (gate in gates)
			gen.generateGateName( gate, center, castleGates.contains( gate ), pointPlace( gate ) )
		];

		arteryNames = [for (a in arteries)
			gen.generateStreetName( streetPlace( a ) )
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
