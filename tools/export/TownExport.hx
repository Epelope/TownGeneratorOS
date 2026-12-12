import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.CurtainWall;
import com.watabou.towngenerator.building.HeroStructure;
import com.watabou.towngenerator.mapping.Brush;
import com.watabou.towngenerator.wards.*;

/**
 * Headless town exporter for map pipelines.
 *
 * Builds a town with the same generator as the web app and writes it as GeoJSON in the layout of
 * Watabou's "Export as JSON" (feature ids: values, earth, roads, walls, rivers, planks, buildings,
 * prisms, squares, greens, fields, trees, districts, water), so tools written for that format can
 * read it unchanged. Extra collections (piers, landmarks, gates, towers) carry the features this
 * fork adds; readers that do not know them can ignore them.
 *
 * Coordinates: town centre at (0,0), y points north (GeoJSON convention), units scaled so a main
 * street is 8 wide, matching Watabou's export. No place names are written: districts carry only
 * their type (Market, Harbor, ...).
 *
 * Usage (node):
 *   node towngen-export.js --size 16 --seed 1037 --citadel 0 --plaza 1 --walls 1 --inner_wall 0 \
 *        --coast 0 --river 1 --out town.json
 *   node towngen-export.js --jobs jobs.json      (array of {out, size, seed, citadel, ...})
 */
class TownExport {

	static inline var VERSION = "1.0.0";
	// Model units -> export units. Ward.MAIN_STREET (2.0) becomes 8, like Watabou's roadWidth.
	static inline var S = 4.0;

	public static function main() {
		var args:Array<String> = js.Syntax.code("process.argv.slice(2)");
		var opts = parseArgs( args );

		var jobs:Array<Dynamic>;
		if (opts.exists( "jobs" )) {
			jobs = haxe.Json.parse( readFile( opts.get( "jobs" ) ) );
		} else {
			var job:Dynamic = {};
			for (k in opts.keys()) Reflect.setField( job, k, opts.get( k ) );
			jobs = [job];
		}

		var failed = 0;
		for (job in jobs) {
			var out:String = Reflect.field( job, "out" );
			try {
				var json = exportTown( job );
				if (out == null || out == "" || out == "-")
					js.Syntax.code("process.stdout.write({0} + '\\n')", json);
				else {
					writeFile( out, json );
					js.Syntax.code("console.error('exported ' + {0})", out);
				}
			} catch (e:Dynamic) {
				failed++;
				js.Syntax.code("console.error('FAILED ' + {0} + ': ' + {1})", out, Std.string( e ));
			}
		}
		if (failed > 0) js.Syntax.code("process.exitCode = 1");
	}

	static function parseArgs( args:Array<String> ):Map<String, String> {
		var m = new Map<String, String>();
		var i = 0;
		while (i < args.length) {
			var a = args[i];
			if (StringTools.startsWith( a, "--" )) {
				var key = a.substr( 2 );
				var eq = key.indexOf( "=" );
				if (eq >= 0) {
					m.set( key.substr( 0, eq ), key.substr( eq + 1 ) );
				} else if (i + 1 < args.length && !StringTools.startsWith( args[i + 1], "--" )) {
					m.set( key, args[i + 1] );
					i++;
				} else {
					m.set( key, "1" );
				}
			}
			i++;
		}
		return m;
	}

	static function num( job:Dynamic, key:String, def:Int ):Int {
		var v:Dynamic = Reflect.field( job, key );
		if (v == null) return def;
		if (Std.isOfType( v, Bool )) return v ? 1 : 0;
		var n = Std.parseInt( Std.string( v ) );
		return n == null ? def : n;
	}

	static function flag( job:Dynamic, key:String ):Null<Bool> {
		var v:Dynamic = Reflect.field( job, key );
		if (v == null) return null;
		return num( job, key, 0 ) != 0;
	}

	public static function exportTown( job:Dynamic ):String {
		var size = num( job, "size", 15 );
		if (size < 6) size = 6;
		if (size > 40) size = 40;
		var seed = num( job, "seed", 1 );

		var model = new Model( size, seed,
			flag( job, "citadel" ), flag( job, "plaza" ), flag( job, "walls" ),
			flag( job, "coast" ), flag( job, "river" ), flag( job, "inner_wall" ) );

		var feats:Array<Dynamic> = [];

		var wallThickness = Brush.THICK_STROKE * 1.15 * S;
		var towerRadius = Brush.THICK_STROKE * 1.2 * S;
		feats.push( {
			type: "Feature", id: "values",
			roadWidth: Ward.MAIN_STREET * S,
			towerRadius: towerRadius,
			wallThickness: wallThickness,
			riverWidth: model.riverWidth * S,
			generator: "towngenerator-os",
			version: VERSION,
			size: size, seed: seed,
			citadel: model.citadelNeeded, plaza: model.plazaNeeded, walls: model.wallsNeeded,
			inner_wall: model.innerWallNeeded, coast: model.coastNeeded, river: model.riverNeeded
		} );

		// earth: everything the generator built, land and water
		var minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
		for (p in model.patches) for (v in p.shape) {
			if (v.x < minX) minX = v.x; if (v.x > maxX) maxX = v.x;
			if (v.y < minY) minY = v.y; if (v.y > maxY) maxY = v.y;
		}
		feats.push( polyFeature( "earth", [new Point( minX, minY ), new Point( maxX, minY ), new Point( maxX, maxY ), new Point( minX, maxY )] ) );

		// roads: main arteries, from the centre out past the gates
		var roads:Array<Dynamic> = [];
		for (a in model.arteries) if (a.length >= 2) roads.push( line( a, Ward.MAIN_STREET * S ) );
		feats.push( collection( "roads", roads ) );

		// walls: outer first, then inner wall, then the castle's own wall
		var walls:Array<Dynamic> = [];
		var towers:Array<Point> = [];
		var gates:Array<Point> = [];
		function addWall( w:CurtainWall, kind:String ) {
			if (w == null || w.shape == null || w.shape.length < 3) return;
			var g = polyGeom( w.shape );
			g.width = wallThickness;
			g.kind = kind;
			walls.push( g );
			for (t in w.towers) towers.push( t );
			for (t in w.gates) gates.push( t );
		}
		if (model.wallsNeeded) addWall( model.wall, "outer" );
		addWall( model.innerWall, "inner" );
		for (p in model.patches) if (Std.isOfType( p.ward, Castle )) addWall( (cast p.ward:Castle).wall, "castle" );
		feats.push( collection( "walls", walls ) );

		feats.push( collection( "rivers", model.river != null && model.river.length >= 2 ? [line( model.river, model.riverWidth * S )] : [] ) );

		var planks:Array<Dynamic> = [];
		if (model.bridges != null) for (b in model.bridges) {
			var g = line( b.path != null && b.path.length >= 2 ? b.path : [b.start, b.end], b.width * S );
			g.style = Std.string( b.style );
			planks.push( g );
		}
		feats.push( collection( "planks", planks ) );

		var buildings:Array<Polygon> = [];
		var prisms:Array<Polygon> = [];
		var squares:Array<Polygon> = [];
		var greens:Array<Polygon> = [];
		var fields:Array<Polygon> = [];
		var piers:Array<Polygon> = [];
		var trees:Array<Point> = [];
		var districts:Array<Dynamic> = [];
		var landmarks:Array<Dynamic> = [];

		for (p in model.patches) {
			var w = p.ward;
			if (w == null) continue;

			var label = w.getLabel();
			var type = Type.getClassName( Type.getClass( w ) ).split( "." ).pop();
			if (p.withinCity || label != null) {
				var d = polyGeom( p.shape );
				d.name = label != null ? label : "Outskirts";
				d.ward = type;
				d.withinWalls = p.withinWalls;
				districts.push( d );
			}

			if (Std.isOfType( w, Castle )) {
				// the castle's biggest building is its keep
				var keep:Polygon = null;
				for (b in w.buildings) if (keep == null || Math.abs( b.shape.square ) > Math.abs( keep.square )) keep = b.shape;
				for (b in w.buildings) (b.shape == keep ? prisms : buildings).push( b.shape );
			} else {
				for (b in w.buildings) buildings.push( b.shape );
			}

			if (w.heroStructures != null) for (h in w.heroStructures) {
				for (part in h.parts) switch (part.role) {
					case Water, Garden, Yard:
						greens.push( part.shape );
					default:
						buildings.push( part.shape );
				}
				var g = polyGeom( h.bounds );
				g.kind = h.name;
				g.ward = type;
				landmarks.push( g );
			}

			if (p == model.plaza) squares.push( p.shape );
			if (Std.isOfType( w, Market ) && p != model.plaza) squares.push( p.shape );

			if (Std.isOfType( w, Park )) {
				var pk:Park = cast w;
				if (pk.lawn != null) greens.push( pk.lawn );
			}
			if (Std.isOfType( w, MonasteryWard )) {
				var mw:MonasteryWard = cast w;
				if (mw.garth != null) greens.push( mw.garth );
				if (mw.garthTrees != null) for (t in mw.garthTrees) trees.push( t.center );
			}
			if (Std.isOfType( w, CemeteryWard )) {
				var cw:CemeteryWard = cast w;
				if (cw.enclosure != null) greens.push( cw.enclosure );
			}
			if (Std.isOfType( w, Farm )) {
				var fw:Farm = cast w;
				if (fw.fields != null) for (f in fw.fields) fields.push( f.shape );
			}
			if (Std.isOfType( w, HarborWard )) {
				var hw:HarborWard = cast w;
				if (hw.piers != null) for (pr in hw.piers) piers.push( pr );
			}
			if (w.yardDetail != null) for (dot in w.yardDetail.dots) if (dot.role == 1) trees.push( dot.p );
		}

		feats.push( multiPolyFeature( "buildings", buildings ) );
		feats.push( multiPolyFeature( "prisms", prisms ) );
		feats.push( multiPolyFeature( "squares", squares ) );
		feats.push( multiPolyFeature( "greens", greens ) );
		feats.push( multiPolyFeature( "fields", fields ) );
		feats.push( { type: "MultiPoint", id: "trees", coordinates: [for (t in trees) xy( t )] } );
		feats.push( collection( "districts", districts ) );

		var water:Array<Polygon> = [];
		if (model.waterbody != null) for (p in model.waterbody) water.push( p.shape );
		if (water.length > 0) feats.push( multiPolyFeature( "water", water ) );

		// extras from this fork
		feats.push( multiPolyFeature( "piers", piers ) );
		feats.push( collection( "landmarks", landmarks ) );
		feats.push( { type: "MultiPoint", id: "gates", coordinates: [for (t in gates) xy( t )] } );
		feats.push( { type: "MultiPoint", id: "towers", coordinates: [for (t in towers) xy( t )] } );

		return haxe.Json.stringify( { type: "FeatureCollection", features: feats } );
	}

	// --- GeoJSON helpers (y flipped to point north, scaled by S, 3 decimals) ---

	static inline function r3( v:Float ):Float return Math.round( v * 1000 ) / 1000;

	static function xy( p:Point ):Array<Float> return [r3( p.x * S ), r3( -p.y * S )];

	static function ring( poly:Array<Point> ):Array<Array<Float>> {
		var pts = [for (p in poly) xy( p )];
		// GeoJSON rings are closed and counter-clockwise
		var area = 0.0;
		for (i in 0...pts.length) {
			var a = pts[i], b = pts[(i + 1) % pts.length];
			area += a[0] * b[1] - b[0] * a[1];
		}
		if (area < 0) pts.reverse();
		if (pts.length > 0) pts.push( pts[0].copy() );
		return pts;
	}

	static function polyGeom( poly:Array<Point> ):Dynamic return { type: "Polygon", coordinates: [ring( poly )] };

	static function polyFeature( id:String, poly:Array<Point> ):Dynamic return { type: "Polygon", id: id, coordinates: [ring( poly )] };

	static function multiPolyFeature( id:String, polys:Array<Polygon> ):Dynamic
		return { type: "MultiPolygon", id: id, coordinates: [for (p in polys) if (p != null && p.length >= 3) [ring( p )]] };

	static function line( pts:Array<Point>, width:Float ):Dynamic
		return { type: "LineString", width: width, coordinates: [for (p in pts) xy( p )] };

	static function collection( id:String, geoms:Array<Dynamic> ):Dynamic
		return { type: "GeometryCollection", id: id, geometries: geoms };

	// --- file io (node) ---

	static function readFile( path:String ):String return js.Syntax.code("require('fs').readFileSync({0}, 'utf8')", path);

	static function writeFile( path:String, s:String ) {
		js.Syntax.code("var p = require('path'); require('fs').mkdirSync(p.dirname(p.resolve({0})), {recursive: true})", path);
		js.Syntax.code("require('fs').writeFileSync({0}, {1})", path, s);
	}
}
