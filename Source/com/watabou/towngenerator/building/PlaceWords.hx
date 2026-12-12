package com.watabou.towngenerator.building;

import openfl.geom.Point;

// What a place is next to, read from the town's geometry
typedef PlaceContext = {
	var sea		: Bool;		// on the sea shore
	var river	: Bool;		// on a river bank
	var bridge	: Bool;		// at a bridge
	var hill	: Bool;		// on or against the town's hill (the armory hill is the only high ground drawn)
	var crops	: Null<Array<String>>;	// for farms: the crops actually grown
}

// Words in names that say where a place is, and whether a place fits them.
// Names are built from these rules (NameGenerator) and checked against them (TownAudit).
class PlaceWords {

	static var SEA		= ~/(bay|cliffs?)\b/i;
	static var WATER	= ~/(harbou?r|quays?|docks?|port|haven|wharf|piers?|anchorage|mudflats?|brook|mere|water|marsh|shore|strand|causeway|river)\b|river|\bfens?\b|owfen\b/i;
	static var FORD		= ~/ford\b/i;
	static var BRIDGE	= ~/bridge/i;
	static var HILL		= ~/(hill|heights|rise|crest|ridge|downs|peak|highlands?|mount)\b/i;
	static var LOW		= ~/(bottom|hollow|vale|dale|delve)\b/i;
	static var BARLEY	= ~/barley/i;
	static var WHEAT	= ~/wheat/i;

	// Why the name doesn't fit the place, or null if it does
	public static function misfit( name:String, ctx:PlaceContext ):Null<String> {
		if (name == null) return null;
		if (SEA.match( name ) && !ctx.sea) return 'says "${SEA.matched( 0 )}" but is not on the sea';
		if (WATER.match( name ) && !ctx.sea && !ctx.river) return 'says "${WATER.matched( 0 )}" but is not on the water';
		if (FORD.match( name ) && !ctx.river) return 'says "ford" but is not on the river';
		if (BRIDGE.match( name ) && !ctx.bridge) return 'says "bridge" but has no bridge';
		if (HILL.match( name ) && !ctx.hill) return 'says "${HILL.matched( 0 )}" but is on flat ground';
		if (LOW.match( name ) && !ctx.sea && !ctx.river) return 'says "${LOW.matched( 0 )}" but is not low ground by the water';
		if (ctx.crops != null) {
			if (BARLEY.match( name ) && !Lambda.exists( ctx.crops, function( c ) return StringTools.startsWith( c, "barley" ) ))
				return 'says "barley" but grows none';
			if (WHEAT.match( name ) && !Lambda.exists( ctx.crops, function( c ) return c == "wheat_w" || c == "wheat_s" || c == "durum" || c == "spelt" ))
				return 'says "wheat" but grows none';
		}
		return null;
	}

	public static var COMPASS:Array<String> = [
		"East", "Southeast", "South", "Southwest",
		"West", "Northwest", "North", "Northeast"
	];

	// The compass word in a name (longest match first, so "Northeast" isn't read as "North")
	public static function compassIn( name:String ):Null<String> {
		var best:String = null;
		for (d in COMPASS)
			if (name.indexOf( d ) != -1 && (best == null || d.length > best.length))
				best = d;
		return best;
	}

	// Degrees between the compass word's direction and an angle in map coordinates (x east, y down)
	public static function compassError( dir:String, angle:Float ):Float {
		var target = COMPASS.indexOf( dir ) * 45.0;
		var deg = angle * 180 / Math.PI;
		var d = Math.abs( deg - target ) % 360;
		return d > 180 ? 360 - d : d;
	}

	public static function sectorOf( angle:Float ):String {
		var deg = angle * 180 / Math.PI;
		if (deg < 0) deg += 360;
		return COMPASS[Math.round( deg / 45 ) % 8];
	}

	public static function bearingName( p:Point, from:Point ):String
		return sectorOf( Math.atan2( p.y - from.y, p.x - from.x ) );

	// Names of places from well-known books, films and games, and of real cities, that the name
	// chains could put together by chance: a town of this world never bears one
	public static var BORROWED:Array<String> = [
		"winterfell", "riverrun", "highgarden", "dragonstone", "casterlyrock", "kingslanding", "oldtown", "harrenhal",
		"stormsend", "sunspear", "eyrie", "dunwall", "karnaca", "ironforge", "stormwind", "dalaran", "orgrimmar",
		"undercity", "darnassus", "gilneas", "lordaeron", "whiterun", "riften", "markarth", "windhelm", "solitude",
		"falkreath", "winterhold", "dawnstar", "morthal", "rivendell", "mordor", "gondor", "rohan", "isengard",
		"minastirith", "bree", "hobbiton", "lothlorien", "erebor", "dale", "esgaroth", "edoras", "helmsdeep", "osgiliath",
		"hogwarts", "hogsmeade", "narnia", "neverwinter", "waterdeep", "baldursgate", "candlekeep", "novigrad", "vizima",
		"oxenfurt", "kaermorhen", "lankhmar", "castlerock", "derry", "valencia", "kingsbridge", "anor", "lothric",
		"anorlondo", "yharnam", "drangleic", "midgar", "kakariko", "hyrule", "ankhmorpork", "camelot", "avalon"
	];

	public static function borrowed( name:String ):Null<String> {
		var k = ~/[^a-z]/g.replace( name.toLowerCase(), "" );
		return BORROWED.indexOf( k ) != -1 ? 'a name taken from elsewhere ("$name")' : null;
	}
}
