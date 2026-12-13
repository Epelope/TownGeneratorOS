/**
 * Blueprint manifest: every object the exporter wrote, with where it is and how big it is, for a
 * game engine to place in 3D.
 *
 * Units are metres (a house is about 9.5 x 6.7, a main street 8). Axes are Y-up: x east, y up,
 * z south. yaw is in degrees about y, counterclockwise from east, and lines up the long side.
 *
 * Every object has `pos` [x, y, z] at its base, y being the ground elevation there. The generator
 * lays towns out on flat ground, so elevation() is 0 until a terrain tile is plugged into it.
 * The generator stores building height only as a tier, so the metre heights below are estimates.
 */
class Blueprint {

	public static inline var VERSION = 1;
	static inline var STOREY = 3.0;

	// The one place ground height comes from
	static function elevation( x:Float, z:Float ):Float return 0;

	static var objects:Array<Dynamic>;
	static var counts:Map<String, Int>;

	public static function build( feats:Array<Dynamic> ):String {
		objects = [];
		counts = new Map();
		var by = new Map<String, Dynamic>();
		for (f in feats) if (f.id != null) by.set( f.id, f );
		var values:Dynamic = by.get( "values" );
		function each( id:String, fn:Dynamic->Void ) {
			var c:Dynamic = by.get( id );
			if (c == null) return;
			var gs:Array<Dynamic> = c.geometries;
			for (g in gs) fn( g );
		}

		each( "houses", function( g ) {
			var tier:Int = g.height;
			var eaves = g.kind == "barn" ? 3.5 : tier * STOREY;
			var o = area( "building", g.kind, g.coordinates, 0, "none" );
			var short:Float = o.size[2];
			o.eaves = eaves;
			o.size[1] = r( eaves + Math.min( short * 0.45, 5 ) );
			o.district = g.district; o.roof = g.roof; o.state = g.state; o.tier = tier;
			if (g.houseType != null) o.houseType = g.houseType;
		} );
		each( "structures", function( g ) {
			var o = area( "structure", g.kind, g.coordinates, structureHeight( g.kind ), "none" );
			o.district = g.district;
		} );
		each( "landmarks", function( g ) {
			// the bounds of a named place; its solid pieces are the landmark_part objects
			var o = area( "landmark", "bounds", g.coordinates, 0, null );
			o.name = g.name; o.district = g.district;
		} );
		each( "landmarkParts", function( g ) {
			if (g.type == "LineString") return;	// roof drawing strokes
			var role:String = g.role;
			var flat = role == "Water" || role == "Garden" || role == "Yard";
			var o = area( "landmark_part", role, g.coordinates, flat ? 0 : (role == "DarkFeature" ? 2 : 7), flat ? "yard" : "none" );
			o.landmark = g.landmark;
		} );
		each( "walls", function( g ) {
			// outline only; the solid stretches are the wall objects from wallParts
		} );
		each( "wallParts", function( g ) {
			if (!g.standing) return;
			var o = path( "wall", g.wall, g.coordinates, g.width, g.wall == "castle" ? 10 : (g.wall == "inner" ? 7 : 8), "none" );
		} );
		each( "towers", function( g ) {
			var o = point( "tower", g.wall, g.coordinates, g.radius * 2, g.wall == "castle" ? 16 : 12, "none" );
			o.corner = g.corner;
		} );
		each( "gates", function( g ) { var o = point( "gate", g.wall, g.coordinates, 8, 6, "street" ); o.name = g.name; } );
		each( "waterGates", function( g ) { path( "water_gate", g.wall, g.coordinates, values.wallThickness, 6, "none" ); } );
		each( "roads", function( g ) { var o = path( "road", "street", g.coordinates, g.width, 0, "street" ); o.name = g.name; } );
		each( "planks", function( g ) { var o = path( "bridge", g.style, g.coordinates, g.width, 0, "bridge" ); } );
		each( "rivers", function( g ) { path( "water", "river", g.coordinates, g.width, 0, "none" ); } );
		each( "coast", function( g ) { path( "shore", "coast", g.coordinates, 0, 0, "none" ); } );
		for (w in ["water", "riverbed", "squares", "greens", "fields"]) {
			var m:Dynamic = by.get( w );
			if (m == null || w == "fields") continue;	// fields come from details, with their crop
			var polys:Array<Dynamic> = m.coordinates;
			for (poly in polys)
				area( w == "squares" ? "plaza" : (w == "greens" ? "green" : "water"), w, poly, 0,
					w == "squares" ? "plaza" : (w == "greens" ? "yard" : "none") );
		}
		each( "ships", function( g ) {
			var h = switch (g.kind) { case "cog": 5; case "barge", "fishing": 2; default: 1; };
			var o = point( "boat", g.kind, g.coordinates, g.width, h, "none" );
			o.size = [r( g.length ), h, r( g.width )];
			o.yaw = r( g.angle * 180 / Math.PI );
			o.sailing = g.sailing;
		} );
		each( "lighthouses", function( g ) { point( "lighthouse", "lighthouse", g.coordinates, 8, 20, "none" ); } );
		each( "details", function( g ) {
			var kind:String = g.kind;
			var cat = kind == "field" ? "field" : (StringTools.startsWith( kind, "farmhouse_" ) ? "house_part" : "detail");
			var o:Dynamic = switch (g.type) {
				case "Point":
					var sz:Float = g.size != null ? g.size : (g.radius != null ? g.radius * 2 : 1);
					point( g.prop != null ? "prop" : cat, g.prop != null ? g.prop : kind, g.coordinates, sz, null, "none" );
				case "LineString":
					path( cat, kind, g.coordinates, g.width, kind == "hedgerow" ? 1.5 : 0, kind == "path" ? "street" : "none" );
				default:
					area( cat, kind, g.coordinates, null, kind == "field" ? "yard" : "none" );
			};
			o.district = g.district;
			if (g.angle != null) o.yaw = r( g.angle * 180 / Math.PI );
			if (g.crop != null) { o.crop = g.cropName; o.rowYaw = r( g.rowAngle * 180 / Math.PI ); }
		} );
		each( "yards", function( g ) {
			var o:Dynamic = switch (g.type) {
				case "Point": point( "yard_item", g.role, g.coordinates, g.radius * 2, null, "none" );
				case "LineString": path( "yard_item", g.role, g.coordinates, g.width, null, "none" );
				default: area( "yard_item", g.role, g.coordinates, null, "none" );
			};
			o.district = g.district;
		} );

		var districts:Array<Dynamic> = [];
		each( "districts", function( d ) {
			districts.push( {index: d.index, name: d.name, ward: d.ward, footprint: ground( d.coordinates[0] )} );
		} );

		return haxe.Json.stringify( {
			blueprintVersion: VERSION,
			units: "m",
			axes: "x east, y up, z south",
			terrain: "flat",
			town: {name: values.name, seed: values.seed, size: values.size, coast: values.coast, river: values.river},
			districts: districts,
			counts: countObject(),
			objects: objects
		} );
	}

	static function countObject():Dynamic {
		var o:Dynamic = {};
		for (k in counts.keys()) Reflect.setField( o, k, counts.get( k ) );
		return o;
	}

	static function structureHeight( kind:String ):Float return switch (kind) {
		case "keep": 22; case "castle_part": 14; case "church": 16; case "abbey", "college", "arena": 12;
		case "tree": 7; case "headstone": 1; default: 2;
	};

	static inline function r( v:Float ):Float return Math.round( v * 1000 ) / 1000;

	static function add( category:String, kind:String, o:Dynamic ):Dynamic {
		var n = counts.exists( category ) ? counts.get( category ) : 0;
		counts.set( category, n + 1 );
		o.id = category + "_" + n;
		o.category = category;
		o.kind = kind;
		objects.push( o );
		return o;
	}

	// GeoJSON [x, north] to ground-plane [x, z]
	static function flip( p:Array<Float> ):Array<Float> return [p[0], r( -p[1] )];

	static function ground( ring:Array<Array<Float>> ):Array<Array<Float>> {
		var pts = [for (p in ring) flip( p )];
		if (pts.length > 1) pts.pop();	// GeoJSON rings repeat their first point
		return pts;
	}

	static function at( x:Float, z:Float ):Array<Float> return [r( x ), elevation( x, z ), r( z )];

	static function point( category:String, kind:String, c:Dynamic, width:Float, height:Null<Float>, walk:String ):Dynamic {
		var p = flip( c );
		return add( category, kind, {pos: at( p[0], p[1] ), size: [r( width ), height, r( width )], yaw: 0.0, walk: walk} );
	}

	static function path( category:String, kind:String, cs:Dynamic, width:Float, height:Null<Float>, walk:String ):Dynamic {
		var list:Array<Array<Float>> = cs;
		var pts = [for (c in list) flip( c )];
		var x = 0.0, z = 0.0, len = 0.0;
		for (p in pts) { x += p[0] / pts.length; z += p[1] / pts.length; }
		for (i in 1...pts.length) len += Math.sqrt( Math.pow( pts[i][0] - pts[i - 1][0], 2 ) + Math.pow( pts[i][1] - pts[i - 1][1], 2 ) );
		var a = pts[0], b = pts[pts.length - 1];
		return add( category, kind, {pos: at( x, z ), size: [r( len ), height, r( width )],
			yaw: r( Math.atan2( a[1] - b[1], b[0] - a[0] ) * 180 / Math.PI ),
			path: [for (p in pts) at( p[0], p[1] )], width: r( width ), walk: walk} );
	}

	// A polygon: pos is the centre of its smallest enclosing rectangle, size [long, height, short]
	static function area( category:String, kind:String, ringData:Dynamic, height:Null<Float>, walk:String ):Dynamic {
		var rings:Array<Array<Array<Float>>> = ringData;
		var pts = ground( rings[0] );
		var best = 1e18, cx = 0.0, cz = 0.0, long = 0.0, short = 0.0, yaw = 0.0;
		for (i in 0...pts.length) {
			var a = pts[i], b = pts[(i + 1) % pts.length];
			var th = Math.atan2( b[1] - a[1], b[0] - a[0] ), c = Math.cos( th ), s = Math.sin( th );
			var u0 = 1e18, u1 = -1e18, v0 = 1e18, v1 = -1e18;
			for (p in pts) {
				var u = p[0] * c + p[1] * s, v = -p[0] * s + p[1] * c;
				if (u < u0) u0 = u; if (u > u1) u1 = u;
				if (v < v0) v0 = v; if (v > v1) v1 = v;
			}
			var w = u1 - u0, d = v1 - v0;
			if (w * d >= best) continue;
			best = w * d;
			var um = (u0 + u1) / 2, vm = (v0 + v1) / 2;
			cx = um * c - vm * s; cz = um * s + vm * c;
			long = Math.max( w, d ); short = Math.min( w, d );
			// direction of the long side; z points south, so negate it for a counterclockwise yaw
			var dir = w >= d ? th : th + Math.PI / 2;
			yaw = -dir * 180 / Math.PI;
		}
		while (yaw <= -90) yaw += 180;
		while (yaw > 90) yaw -= 180;
		var o:Dynamic = {pos: at( cx, cz ), size: [r( long ), height, r( short )], yaw: r( yaw ), footprint: pts, walk: walk};
		if (rings.length > 1) o.holes = [for (i in 1...rings.length) ground( rings[i] )];
		return add( category, kind, o );
	}
}
