package com.watabou.towngenerator;

import com.watabou.coogee.Game;
import com.watabou.towngenerator.building.Model;
import com.watabou.utils.Random;

#if html5
import js.Browser;
import js.html.URLSearchParams;
#end

class StateManager {

	private static inline var SIZE = "size";
	private static inline var SEED = "seed";
	private static inline var CITADEL = "citadel";
	private static inline var PLAZA = "plaza";
	private static inline var WALLS = "walls";
	private static inline var COAST = "coast";
	private static inline var RIVER = "river";
	private static inline var INNER_WALL = "inner_wall";

	public static var size		: Int = 15;
	public static var seed		: Int = -1;
	public static var citadel	: Null<Bool> = null;
	public static var plaza		: Null<Bool> = null;
	public static var walls		: Null<Bool> = null;
	public static var coast		: Null<Bool> = null;
	public static var river		: Null<Bool> = null;
	public static var innerWall	: Null<Bool> = null;
	public static var focusFarm = false;
	// ?audit=1 rings every contradiction TownAudit found, for checking the generator
	public static var showAudit	: Bool = false;
	// focus=x,y,zoom : open centred on a model point, zoomed in (for close inspection)
	public static var focus		: Null<Array<Float>> = null;

	private static function parseBoolParam( params:Dynamic, key:String ):Null<Bool> {
		#if html5
		var v = params.get( key );
		if (v == "1" || v == "true") return true;
		if (v == "0" || v == "false") return false;
		#end
		return null;
	}

	public static function pullParams() {
		#if html5
		var params = new URLSearchParams( Browser.location.search );
		if (params != null) {
			var size1 = Std.parseInt( params.get( SIZE ) );
			if (size1 != null) size = (size1 >= 6 ? (size1 <= 40 ? size1 : 40) : 6);

			var seed1 = Std.parseInt( params.get( SEED ) );
			if (seed1 != null) seed = (seed1 > 0 ? seed1 : -1);

			citadel = parseBoolParam( params, CITADEL );
			plaza = parseBoolParam( params, PLAZA );
			walls = parseBoolParam( params, WALLS );
			coast = parseBoolParam( params, COAST );
			river = parseBoolParam( params, RIVER );
			innerWall = parseBoolParam( params, INNER_WALL );
			// audit=1 rings every contradiction; audit=first also keeps the first try instead of rebuilding
			showAudit = params.get( "audit" ) == "1" || params.get( "audit" ) == "first";
			if (params.get( "focus" ) != null) {
				var parts = params.get( "focus" ).split( "," );
				// focus=lighthouse,ZOOM centres on the town's lighthouse
				if (parts[0] == "lighthouse") parts = ["nan", "nan"].concat( parts.slice( 1 ) );
				// focus=farm,ZOOM centres on the farmhouse nearest the town
				if (parts[0] == "farm") { focusFarm = true; parts = ["nan", "nan"].concat( parts.slice( 1 ) ); }
				var f = [for (v in parts) Std.parseFloat( v )];
				if (f.length >= 3 && Math.isNaN( f[0] ) && !Math.isNaN( f[2] )) focus = f;
				else if (f.length >= 3 && !Math.isNaN( f[0] ) && !Math.isNaN( f[1] ) && !Math.isNaN( f[2] )) focus = f;
			}
			if (params.get( "audit" ) == "first") com.watabou.towngenerator.building.Model.MAX_AUDIT_TRIES = 1;
			// farmhouse=TYPE builds every farmhouse as one type (crossgable, longhouse, lhouse, bastle, hall)
			if (params.get( "farmhouse" ) != null) com.watabou.towngenerator.wards.Farm.forceType = params.get( "farmhouse" );
		}
		#end
	}

	public static function pushParams() {
		if (seed == -1) {
			Random.reset();
			seed = Random.getSeed();
		}

		#if html5
		var parts = ['?$SIZE=$size', '$SEED=$seed'];
		if (citadel != null) parts.push( '$CITADEL=' + (citadel ? "1" : "0") );
		if (plaza != null) parts.push( '$PLAZA=' + (plaza ? "1" : "0") );
		if (walls != null) parts.push( '$WALLS=' + (walls ? "1" : "0") );
		if (coast != null) parts.push( '$COAST=' + (coast ? "1" : "0") );
		if (river != null) parts.push( '$RIVER=' + (river ? "1" : "0") );
		if (innerWall != null) parts.push( '$INNER_WALL=' + (innerWall ? "1" : "0") );

		if (com.watabou.towngenerator.mapping.HDView.on) parts.push( "hd=1" );

		var loc = Browser.location;
		var search1 = loc.search;
		var search2 = parts.join( "&" );
		var url = search1 != "" ? loc.href.split( search1 ).join( search2 ) : loc.href + search2;
		Browser.window.history.replaceState( {size: size, seed: seed}, getStateName(), url );
		#end
	}

	public static function regenerate():Void {
		pushParams();
		new Model( size, seed, citadel, plaza, walls, coast, river, innerWall );
		Game.switchScene( TownScene );
	}

	private static function getStateName():String {
		return if (size >= 6 && size < 10)
			"Small Town"
		else if (size >= 10 && size < 15)
			"Large Town"
		else if (size >= 15 && size < 24)
			"Small City"
		else if (size >= 24 && size < 40)
			"Large City"
		else if (size >= 40)
			"Metropolis"
		else
			"Unknown state";
	}
}
