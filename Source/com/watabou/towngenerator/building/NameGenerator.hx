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
		["ir", "on", "crest"], ["grey", "ha", "ven"], ["dun", "wall"],
		["sil", "ver", "brook"], ["high", "watch"], ["thorn", "bu", "ry"],
		["kings", "bridge"], ["gold", "port"], ["storm", "helm"],
		["ash", "vale"], ["wind", "mere"], ["black", "wa", "ter"],
		["red", "cliff"], ["white", "hart"], ["sun", "spire"],
		["frost", "peak"], ["bright", "stead"], ["el", "der", "wick"],
		["stone", "gate"], ["am", "ber", "hearth"], ["moon", "well"],
		["fal", "con", "ridge"], ["bri", "ar", "ton"], ["wolf", "s", "burg"],
		["crow", "nest"], ["val", "en", "cia"], ["cas", "tle", "rock"],
		["west", "march"], ["east", "moor"], ["north", "keep"],
		["south", "bay"], ["green", "hol", "low"], ["deep", "delve"],
		["riv", "er", "run"], ["star", "fall"], ["shadow", "fen"],
		["gold", "en", "fields"], ["mist", "ha", "ven"], ["iron", "forge"],
		["drag", "on", "spire"], ["hart", "ford"], ["win", "ter", "fell"],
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

	private static var COMPASS_DIRS:Array<String> = [
		"East", "Southeast", "South", "Southwest",
		"West", "Northwest", "North", "Northeast"
	];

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

		usedWardNames = new Map();
		usedGateNames = new Map();
		usedStreetNames = new Map();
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

	public function generateCityName():String {
		return generateFromChain( cityChain, 5, 14 );
	}

	public function generateWardName( ward:Ward ):String {
		if (ward == null || ward.getLabel() == null)
			return null;

		var cls = Type.getClass( ward );
		for (_ in 0...30) {
			var candidate = buildWardCandidate( cls );
			if (!usedWardNames.exists( candidate )) {
				usedWardNames[candidate] = true;
				return candidate;
			}
		}

		// Guaranteed unique fallback
		var base = buildWardCandidate( cls );
		var idx = 2;
		while (usedWardNames.exists( base + " " + idx ))
			idx++;
		var finalName = base + " " + idx;
		usedWardNames[finalName] = true;
		return finalName;
	}

	private function buildWardCandidate( cls:Class<Ward> ):String {
		var root = generateFromChain( rootChain, 4, 10 );
		return switch (cls) {
			case Castle:
				[root + " Keep", root + " Citadel", "The " + root + " Hold", "High Bastion", "Crown Keep"].random();
			case Cathedral:
				["St. " + root + "'s", root + " Abbey", "Temple Quarter", "Sacred Close", root + " Sanctum"].random();
			case Market:
				[root + " Market", "Grand Bazaar", "Old Exchange", root + " Square", "Mercer's Plaza"].random();
			case CraftsmenWard:
				[root + " Guilds", "Smithy Row", root + " Foundry", "Tanner's End", "Artisan's Reach", "Cooper's Ward"].random();
			case MerchantWard:
				[root + " Row", "Merchant's Quarter", "Coin Ward", root + " Arcade", "Gilded Way"].random();
			case PatriciateWard:
				[root + " Heights", "Noble's Rise", "Crown Hill", root + " Terrace", "Manor Ward"].random();
			case AdministrationWard:
				["Chancery", "Townhall Ward", "Bailiff's Square", root + " Hall", "Civic Quarter"].random();
			case MilitaryWard:
				["Garrison Ward", root + " Barracks", "Watchman's Post", "Armory Quarter", "Shieldwall"].random();
			case GateWard:
				[root + " Gatehouse", "Watchgate", "Tollway", "Traveler's Rest", root + " Post"].random();
			case Slum:
				["Mudflat", "Rat's Alley", "Ashpit", "Sootward", root + " Bottom", "The Rookery", "Shantytown"].random();
			case Park:
				[root + " Grove", "King's Park", root + " Commons", "Willow Green", root + " Meadow"].random();
			case Farm:
				[root + "fields", root + "croft", "Barley Downs", "Wheatridge", "Millfields"].random();
			case TanneryWard:
				["Tanneries", "Dyers' Row", "Fullers' End", "Leatherworks", root + " Vats"].random();
			case MonasteryWard:
				["St. " + root + " Abbey", "Abbey Hospital", "Greyfriars", root + " Cloister", "Spital Ward"].random();
			case GranaryWard:
				["Grain Hall", root + " Granary", "Cornhouse", "Tithe Barns"].random();
			case UniversityWard:
				["The Academy", "Collegium", root + " College", "Scholars' Quad", "Lyceum"].random();
			case ArenaWard:
				["The Arena", "Amphitheater", "Tourney Field", root + " Ring", "Grand Circus"].random();
			case ArmoryHill:
				[root + " Arsenal", "Armory Hill", root + " Fort", "Powder Hill", root + " Redoubt"].random();
			case HarborWard:
				[root + " Harbor", root + " Quays", "Old Docks", "Port Ward", root + " Anchorage"].random();
			default:
				root + " Ward";
		};
	}

	public function generateGateName( gate:Point, center:Point, isCastleGate:Bool ):String {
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

		var root = generateFromChain( rootChain, 4, 9 );
		var named = root + " Gate";
		var idx = 2;
		while (usedGateNames.exists( named )) {
			named = root + " Gate " + idx;
			idx++;
		}
		usedGateNames[named] = true;
		return named;
	}

	public function generateStreetName():String {
		for (_ in 0...30) {
			var root = generateFromChain( rootChain, 4, 10 );
			var suffix = STREET_SUFFIXES.random();
			var candidate = root + " " + suffix;
			if (!usedStreetNames.exists( candidate )) {
				usedStreetNames[candidate] = true;
				return candidate;
			}
		}
		var fallback = generateFromChain( rootChain, 4, 8 ) + " " + STREET_SUFFIXES.random();
		var idx = 2;
		while (usedStreetNames.exists( fallback + " " + idx ))
			idx++;
		var finalName = fallback + " " + idx;
		usedStreetNames[finalName] = true;
		return finalName;
	}
}
