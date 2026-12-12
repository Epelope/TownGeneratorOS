package com.watabou.towngenerator.building;

import Type;
import openfl.geom.Point;

import com.watabou.utils.MarkovChain;
import com.watabou.utils.Random;
import com.watabou.towngenerator.wards.*;

using com.watabou.utils.ArrayExtender;

class NameGenerator {

	private var cityChain	: MarkovChain<String>;
	private var rootChain	: MarkovChain<String>;

	private var usedWardNames	: Map<String, Bool>;
	private var usedGateNames	: Map<String, Bool>;
	private var usedStreetNames	: Map<String, Bool>;

	private static var CITY_SAMPLES:Array<Array<String>> = [
		["al", "den", "ford"], ["rav", "en", "wood"], ["oak", "en", "hold"],
		["ir", "on", "crest"], ["grey", "ha", "ven"], ["dun", "mere"],
		["sil", "ver", "brook"], ["high", "watch"], ["thorn", "bu", "ry"],
		["kings", "mead"], ["gold", "port"], ["storm", "helm"],
		["ash", "vale"], ["wind", "mere"], ["black", "wa", "ter"],
		["red", "cliff"], ["white", "hart"], ["sun", "spire"],
		["frost", "peak"], ["bright", "stead"], ["el", "der", "wick"],
		["stone", "gate"], ["am", "ber", "hearth"], ["moon", "well"],
		["fal", "con", "ridge"], ["bri", "ar", "ton"], ["wolf", "s", "burg"],
		["crow", "nest"], ["val", "en", "ham"], ["cas", "tle", "combe"],
		["west", "march"], ["east", "moor"], ["north", "keep"],
		["south", "bay"], ["green", "hol", "low"], ["deep", "delve"],
		["rush", "ing", "ford"], ["star", "fall"], ["shadow", "fen"],
		["gold", "en", "fields"], ["mist", "ha", "ven"], ["iron", "wick"],
		["drag", "on", "spire"], ["hart", "ford"], ["win", "ter", "bourne"],
		["sum", "mer", "hall"], ["daw", "n", "guard"], ["oak", "ridge"]
	];

	private static var ROOT_SAMPLES:Array<Array<String>> = [
		["al", "der"], ["ash", "en"], ["bar", "ley"], ["black", "thorn"],
		["bri", "ar"], ["cop", "per"], ["crow", "s"], ["deep", "wood"],
		["el", "der"], ["fal", "con"], ["fox", "glove"], ["gild", "ed"],
		["gold", "en"], ["green", "leaf"], ["grey", "stone"], ["hart", "s"],
		["haw", "thorn"], ["high", "land"], ["ir", "on"], ["king", "s"],
		["larch", "wood"], ["lin", "den"], ["mill", "er"], ["oak", "en"],
		["old", "en"], ["quick", "sil", "ver"], ["rav", "en"], ["red", "wood"],
		["riv", "er"], ["rose", "wood"], ["sil", "ver"], ["stone", "brook"],
		["sun", "ny"], ["thorn", "y"], ["white", "stone"], ["wil", "low"],
		["wind", "y"], ["wolf", "en"], ["wo", "od", "land"]
	];

	private static var STREET_SUFFIXES:Array<String> = [
		"Street", "Way", "Road", "Lane", "Row", "Causeway", "Avenue", "Walk"
	];

	private static var COMPASS_DIRS:Array<String> = PlaceWords.COMPASS;

	private static var GATE_PREFIXES:Array<String> = [
		"Old", "High", "Great", "Iron", "Stone", "New", "Lower", "Upper"
	];

	public function new() {
		cityChain = new MarkovChain<String>();
		for (sample in CITY_SAMPLES)
			cityChain.addSample( sample );

		rootChain = new MarkovChain<String>();
		for (sample in ROOT_SAMPLES)
			rootChain.addSample( sample );

		// One set for every kind of name: no ward, gate or street shares a name with another place
		usedWardNames = new Map();
		usedGateNames = usedWardNames;
		usedStreetNames = usedWardNames;
	}

	private function generateFromChain( chain:MarkovChain<String>, minLen:Int, maxLen:Int ):String {
		for (_ in 0...20) {
			var parts = chain.generate();
			if (parts.length == 0) continue;
			var raw = parts.join( "" );
			if (raw.length >= minLen && raw.length <= maxLen)
				return capitalize( raw );
		}
		var fallback = chain.generate().join( "" );
		return fallback.length > 0 ? capitalize( fallback ) : "Alden";
	}

	private static function capitalize( s:String ):String {
		if (s == null || s.length == 0) return s;
		return s.charAt( 0 ).toUpperCase() + s.substr( 1 );
	}

	// Names say where things are ("-port", "-bridge", "Hill", "Riverside"...), so every name is
	// drawn until one fits the place it is for (see PlaceWords)
	public function generateCityName( ?ctx:PlaceWords.PlaceContext ):String {
		var name = generateFromChain( cityChain, 5, 14 );
		for (_ in 0...60) {
			if ((ctx == null || PlaceWords.misfit( name, ctx ) == null) && PlaceWords.borrowed( name ) == null) {
				usedWardNames[name] = true;
				return name;
			}
			name = generateFromChain( cityChain, 5, 14 );
		}
		usedWardNames["Alden"] = true;
		return "Alden";
	}

	// A root word that says nothing the place contradicts ("River" inland, "High" on flat ground)
	private function fittingRoot( ctx:PlaceWords.PlaceContext, minLen:Int, maxLen:Int ):String {
		var root = generateFromChain( rootChain, minLen, maxLen );
		for (_ in 0...40) {
			if (ctx == null || PlaceWords.misfit( root, ctx ) == null) return root;
			root = generateFromChain( rootChain, minLen, maxLen );
		}
		return "Alder";
	}

	public function generateWardName( ward:Ward, ?ctx:PlaceWords.PlaceContext ):String {
		if (ward == null || ward.getLabel() == null)
			return null;

		var cls = Type.getClass( ward );
		for (_ in 0...30) {
			var candidate = buildWardCandidate( cls, ctx );
			if (!usedWardNames.exists( candidate )) {
				usedWardNames[candidate] = true;
				return candidate;
			}
		}

		// Guaranteed unique fallback
		var base = buildWardCandidate( cls, ctx );
		var idx = 2;
		while (usedWardNames.exists( base + " " + idx ))
			idx++;
		var finalName = base + " " + idx;
		usedWardNames[finalName] = true;
		return finalName;
	}

	private function buildWardCandidate( cls:Class<Ward>, ctx:PlaceWords.PlaceContext ):String {
		var root = fittingRoot( ctx, 4, 10 );
		var options = wardOptions( cls, root );
		var fitting = ctx == null ? options : options.filter( function( n ) return PlaceWords.misfit( n, ctx ) == null );
		return fitting.length > 0 ? fitting.random() : root + " Ward";
	}

	private function wardOptions( cls:Class<Ward>, root:String ):Array<String> {
		return switch (cls) {
			case Castle:
				[root + " Keep", root + " Citadel", "The " + root + " Hold", "High Bastion", "Crown Keep"];
			case Cathedral:
				["St. " + root + "'s", root + " Abbey", "Temple Quarter", "Sacred Close", root + " Sanctum"];
			case Market:
				[root + " Market", "Grand Bazaar", "Old Exchange", root + " Square", "Mercer's Plaza"];
			case CraftsmenWard:
				[root + " Guilds", "Smithy Row", root + " Foundry", "Wright's End", "Artisan's Reach", "Cooper's Ward"];
			case MerchantWard:
				[root + " Row", "Merchant's Quarter", "Coin Ward", root + " Arcade", "Gilded Way"];
			case PatriciateWard:
				[root + " Heights", "Noble's Rise", "Crown Hill", root + " Terrace", "Manor Ward", root + " Gardens", "Lords' Close"];
			case AdministrationWard:
				["Chancery", "Townhall Ward", "Bailiff's Square", root + " Hall", "Civic Quarter"];
			case MilitaryWard:
				["Garrison Ward", root + " Barracks", "Watchman's Post", "Armory Quarter", "Shieldwall"];
			case GateWard:
				[root + " Gatehouse", "Watchgate", "Tollway", "Traveler's Rest", root + " Post"];
			case Slum:
				["Mudflat", "Rat's Alley", "Ashpit", "Sootward", root + " Bottom", "The Rookery", "Shantytown", "The Warrens"];
			case Park:
				[root + " Grove", "King's Park", root + " Commons", "Willow Green", root + " Meadow"];
			case Farm:
				[root + "fields", root + "croft", "Barley Downs", "Wheatridge", "Millfields", "Barleycroft", "Wheatfields", root + " Farm"];
			case TanneryWard:
				["Tanneries", "Dyers' Row", "Fullers' End", "Leatherworks", root + " Vats"];
			case MonasteryWard:
				["St. " + root + " Abbey", "Abbey Hospital", "Greyfriars", root + " Cloister", "Spital Ward"];
			case GranaryWard:
				["Grain Hall", root + " Granary", "Cornhouse", "Tithe Barns"];
			case UniversityWard:
				["The Academy", "Collegium", root + " College", "Scholars' Quad", "Lyceum"];
			case ArenaWard:
				["The Arena", "Amphitheater", "Tourney Field", root + " Ring", "Grand Circus"];
			case ArmoryHill:
				[root + " Arsenal", "Armory Hill", root + " Fort", "Powder Hill", root + " Redoubt"];
			case HarborWard:
				[root + " Harbor", root + " Quays", "Old Docks", "Port Ward", root + " Anchorage"];
			default:
				[root + " Ward"];
		};
	}

	public function generateGateName( gate:Point, center:Point, isCastleGate:Bool, ?ctx:PlaceWords.PlaceContext ):String {
		if (isCastleGate) {
			var castleNames = ["Castle Gate", "Citadel Gate", "Keep Gate", "Inner Gate", "Postern Gate"];
			for (n in castleNames) {
				if (!usedGateNames.exists( n )) {
					usedGateNames[n] = true;
					return n;
				}
			}
		}

		// Bearing from center: +x is East, -y is North (screen coords)
		var angle = Math.atan2( gate.y - center.y, gate.x - center.x );
		var deg = angle * 180 / Math.PI;
		if (deg < 0) deg += 360;
		var sector = Math.round( deg / 45 ) % 8;
		var dir = COMPASS_DIRS[sector];

		var primary = dir + "gate";
		if (!usedGateNames.exists( primary )) {
			usedGateNames[primary] = true;
			return primary;
		}

		for (prefix in GATE_PREFIXES) {
			var alt = prefix + " " + dir + "gate";
			if (!usedGateNames.exists( alt )) {
				usedGateNames[alt] = true;
				return alt;
			}
		}

		var root = fittingRoot( ctx, 4, 9 );
		var named = root + " Gate";
		var idx = 2;
		while (usedGateNames.exists( named )) {
			named = root + " Gate " + idx;
			idx++;
		}
		usedGateNames[named] = true;
		return named;
	}

	public function generateStreetName( ?ctx:PlaceWords.PlaceContext ):String {
		// A causeway carries a street over water or wet ground
		var suffixes = ctx != null && (ctx.river || ctx.sea) ? STREET_SUFFIXES : STREET_SUFFIXES.filter( function( s ) return s != "Causeway" );
		for (_ in 0...30) {
			var root = fittingRoot( ctx, 4, 10 );
			var suffix = suffixes.random();
			var candidate = root + " " + suffix;
			if (!usedStreetNames.exists( candidate ) && (ctx == null || PlaceWords.misfit( candidate, ctx ) == null)) {
				usedStreetNames[candidate] = true;
				return candidate;
			}
		}
		var fallback = fittingRoot( ctx, 4, 8 ) + " " + suffixes.random();
		var idx = 2;
		while (usedStreetNames.exists( fallback + " " + idx ))
			idx++;
		var finalName = fallback + " " + idx;
		usedStreetNames[finalName] = true;
		return finalName;
	}
}
