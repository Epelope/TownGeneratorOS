import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.geom.Segment;
import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Building;
import com.watabou.towngenerator.building.CurtainWall;
import com.watabou.towngenerator.building.HeroStructure;
import com.watabou.towngenerator.mapping.Brush;
import com.watabou.towngenerator.mapping.CityMap;
import com.watabou.towngenerator.building.Crops;
import com.watabou.towngenerator.wards.*;

/**
 * Headless town exporter.
 *
 * Builds a town with the same generator as the web app and writes everything it made as GeoJSON:
 * every building with its district, footprint type, height, roof, courtyard and roof lines; every
 * landmark with its name and parts; districts with their names; labels (city, districts, gates,
 * streets, landmarks); walls with towers, gates and demolished stretches; yard details; and the
 * coast, ships and river water-gates the map draws.
 *
 * The file also keeps the collections of Watabou's "Export as JSON" (values, earth, roads, walls,
 * rivers, planks, buildings, prisms, squares, greens, fields, trees, districts, water) with the same
 * ids, so tools written for that format still read it. Those are a summary; the full data is in the
 * other collections (see tools/export/README.md).
 *
 * Coordinates: town centre at (0,0), y points north, units scaled so a main street is 8 wide.
 *
 * Usage (node):
 *   node towngen-export.js --size 16 --seed 1037 --citadel 0 --plaza 1 --walls 1 --inner_wall 0 \
 *        --coast 0 --river 1 --out town.json
 *   node towngen-export.js --jobs jobs.json      (array of {out, size, seed, citadel, ...})
 *   node towngen-export.js --size 16 --seed 1037 --blueprint manifest.json   (see Blueprint.hx)
 */
class TownExport {

	static inline var VERSION = "2.0.0";
	// Model units -> export units. Ward.MAIN_STREET (2.0) becomes 8, like Watabou's roadWidth.
	static inline var S = 4.0;

	static var ROOF = ["plain", "terracotta", "timber", "slate"];
	// Yard detail types, named as the map colours them (CityMap.drawYardDetail); anything else is drawn
	// in the map's fallback colour, named here as that fallback.
	static function yardPolyRole( r:Int ):String return switch (r) {
		case 0: "stone"; case 1: "foliage"; case 2: "water"; case 3: "timber"; case 4: "canvas"; default: "dark";
	};
	static function yardLineRole( r:Int ):String return switch (r) {
		case 0: "dark"; case 1: "stone"; case 2: "foliage"; default: "timber";
	};
	static function yardDotRole( r:Int ):String return switch (r) {
		case 0: "dark"; case 1: "foliage"; case 2: "water"; case 3: "timber"; case 4: "canvas";
		case 6: "foliage_dark"; case 7: "foliage_dry"; default: "shadow";
	};

	public static function main() {
		var args:Array<String> = js.Syntax.code("process.argv.slice(2)");
		var opts = parseArgs( args );
		if (opts.exists( "audit-town" )) {
			// --audit-town SIZE,SEED,COAST : every contradiction in one town
			var a = opts.get( "audit-town" ).split( "," );
			com.watabou.towngenerator.building.TownAudit.debug = true;
			// --first: the first town that builds, before any rebuild for contradictions
			if (opts.exists( "first" )) Model.MAX_AUDIT_TRIES = 1;
			var m = new Model( Std.parseInt( a[0] ), Std.parseInt( a[1] ), null, null, null, a[2] == "1" );
			var vs = opts.exists( "first" ) ? m.firstAudit : m.audit;
			var lines = ['${m.name}: ${vs.length} (tries ${m.attempts})'];
			for (v in vs) lines.push( '${v.cat}\t(${Math.round( v.x * 10 ) / 10},${Math.round( v.y * 10 ) / 10})\t${v.msg}' );
			if (opts.exists( "bridges" ))
				for (br in m.bridges) lines.push( 'bridge w${Math.round( br.width * 10 ) / 10} ' + [for (q in br.path) '(${Math.round( q.x )},${Math.round( q.y )})'].join( " " ) );
			js.Syntax.code("process.stdout.write({0} + '\\n')", lines.join( "\n" ));
			return;
		}
		if (opts.exists( "audit" )) {
			runAudit( opts );
			return;
		}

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
				if ((out == null || out == "") && Reflect.field( job, "blueprint" ) != null)
					js.Syntax.code("console.error('exported ' + {0})", Reflect.field( job, "blueprint" ));
				else if (out == null || out == "" || out == "-")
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

	// Generates many towns and counts the contradictions TownAudit finds in each:
	//   --audit --seeds 40 --sizes 6,10,15,24,36 [--first 1] [--samples 3] [--json 1]
	// "first" counts what the first try at each town had (before the generator built it again);
	// "final" counts what is left in the towns it hands out, which should be nothing.
	static function runAudit( opts:Map<String, String> ):Void {
		var nSeeds = opts.exists( "seeds" ) ? Std.parseInt( opts.get( "seeds" ) ) : 30;
		var seed0 = opts.exists( "seed0" ) ? Std.parseInt( opts.get( "seed0" ) ) : 1;
		var sizes = [for (s in (opts.exists( "sizes" ) ? opts.get( "sizes" ) : "6,10,15,24,36").split( "," )) Std.parseInt( s )];
		var nSamples = opts.exists( "samples" ) ? Std.parseInt( opts.get( "samples" ) ) : 3;
		var first = new Map<String, Int>();
		var fin = new Map<String, Int>();
		var samples = new Map<String, Array<String>>();
		var byMsg = new Map<String, Int>();
		var towns = 0, rebuilt = 0, extraTries = 0, dirtyFirst = 0, dirtyFinal = 0;
		var t0 = haxe.Timer.stamp();
		for (size in sizes) for (coast in [0, 1]) for (s in seed0...seed0 + nSeeds) {
			Model.cropMixOverride = null;
			var model = new Model( size, s, null, null, null, coast == 1 );
			towns++;
			if (model.attempts > 1) { rebuilt++; extraTries += model.attempts - 1; }
			if (model.firstAudit.length > 0) dirtyFirst++;
			if (model.audit.length > 0) dirtyFinal++;
			for (v in model.firstAudit) first.set( v.cat, (first.exists( v.cat ) ? first.get( v.cat ) : 0) + 1 );
			for (v in model.audit) {
				fin.set( v.cat, (fin.exists( v.cat ) ? fin.get( v.cat ) : 0) + 1 );
			}
			for (v in model.firstAudit) {
				var key = v.cat + ": " + ~/[0-9.]+|"[^"]*"|^[^:]*: /g.replace( v.msg, "#" );
				byMsg.set( key, (byMsg.exists( key ) ? byMsg.get( key ) : 0) + 1 );
				if (!samples.exists( v.cat )) samples.set( v.cat, [] );
				var l = samples.get( v.cat );
				if (l.length < nSamples)
					l.push( 'size=$size seed=$s coast=$coast  (${Math.round( v.x )},${Math.round( v.y )}) ${v.msg}' );
			}
		}
		var cats = [for (k in first.keys()) k];
		for (k in fin.keys()) if (cats.indexOf( k ) == -1) cats.push( k );
		cats.sort( function( a, b ) return a < b ? -1 : 1 );
		var lines = [];
		lines.push( 'towns: $towns  (sizes ${sizes.join( "," )}, seeds $seed0..${seed0 + nSeeds - 1}, coast 0 and 1)  ${Math.round( haxe.Timer.stamp() - t0 )}s' );
		lines.push( 'towns with contradictions: first try $dirtyFirst, handed out $dirtyFinal;  rebuilt $rebuilt towns ($extraTries extra tries)' );
		lines.push( StringTools.rpad( "category", " ", 26 ) + StringTools.lpad( "first", " ", 8 ) + StringTools.lpad( "final", " ", 8 ) );
		var tf = 0, tl = 0;
		for (c in cats) {
			var a = first.exists( c ) ? first.get( c ) : 0, b = fin.exists( c ) ? fin.get( c ) : 0;
			tf += a; tl += b;
			lines.push( StringTools.rpad( c, " ", 26 ) + StringTools.lpad( "" + a, " ", 8 ) + StringTools.lpad( "" + b, " ", 8 ) );
		}
		lines.push( StringTools.rpad( "TOTAL", " ", 26 ) + StringTools.lpad( "" + tf, " ", 8 ) + StringTools.lpad( "" + tl, " ", 8 ) );
		if (opts.exists( "msgs" )) {
			lines.push( "" );
			var ks = [for (k in byMsg.keys()) k];
			ks.sort( function( a, b ) return byMsg.get( b ) - byMsg.get( a ) );
			for (k in ks) lines.push( StringTools.lpad( "" + byMsg.get( k ), " ", 6 ) + "  " + k );
		}
		if (nSamples > 0) {
			lines.push( "" );
			for (c in cats) if (samples.exists( c )) {
				lines.push( c + ":" );
				for (l in samples.get( c )) lines.push( "  " + l );
			}
		}
		js.Syntax.code("process.stdout.write({0} + '\\n')", lines.join( "\n" ));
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

	// Compass bearing in degrees (0 north, 90 east) to an angle in model coordinates (x east, y down)
	static function bearing( job:Dynamic, key:String ):Null<Float> {
		var v:Dynamic = Reflect.field( job, key );
		if (v == null) return null;
		var b = Std.parseFloat( Std.string( v ) );
		if (Math.isNaN( b )) return null;
		var r = b * Math.PI / 180;
		return Math.atan2( -Math.cos( r ), Math.sin( r ) );
	}

	// "crops": {"Winter wheat": 30, "rye": 12} or "wheat_w:30,rye:12" (ids or names from the
	// world's crop table). Unknown names are reported and skipped.
	static function cropMix( job:Dynamic ):Null<Array<{id:String, w:Float}>> {
		var v:Dynamic = Reflect.field( job, "crops" );
		if (v == null) return null;
		var pairs:Array<{k:String, w:Float}> = [];
		if (Std.isOfType( v, String )) {
			for (part in (v:String).split( "," )) {
				var kv = part.split( ":" );
				if (kv[0] != "") pairs.push( {k: StringTools.trim( kv[0] ), w: kv.length > 1 ? Std.parseFloat( kv[1] ) : 1.0} );
			}
		} else
			for (k in Reflect.fields( v )) pairs.push( {k: k, w: Std.parseFloat( Std.string( Reflect.field( v, k ) ) )} );
		var mix = [];
		for (p in pairs) {
			var c = Crops.find( p.k );
			if (c == null) { trace( 'Unknown crop "${p.k}" skipped' ); continue; }
			if (!Math.isNaN( p.w ) && p.w > 0) mix.push( {id: c.id, w: p.w} );
		}
		return mix.length > 0 ? mix : null;
	}

	static function wardType( w:Ward ):String return Type.getClassName( Type.getClass( w ) ).split( "." ).pop();

	public static function exportTown( job:Dynamic ):String {
		var size = num( job, "size", 15 );
		if (size < 6) size = 6;
		if (size > 40) size = 40;
		var seed = num( job, "seed", 1 );

		Model.cropMixOverride = cropMix( job );
		var model = new Model( size, seed,
			flag( job, "citadel" ), flag( job, "plaza" ), flag( job, "walls" ),
			flag( job, "coast" ), flag( job, "river" ), flag( job, "inner_wall" ),
			bearing( job, "coast_dir" ), bearing( job, "river_dir" ) );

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
			name: model.name,
			size: size, seed: seed,
			citadel: model.citadelNeeded, plaza: model.plazaNeeded, walls: model.wallsNeeded,
			inner_wall: model.innerWallNeeded, coast: model.coastNeeded, river: model.riverNeeded,
			cityRadius: model.cityRadius * S,
			// rare features this town rolled
			features: model.features
		} );

		// ---------- districts (one per generator patch that has a ward) ----------
		var districtIdx = new Map<Ward, Int>();
		var districts:Array<Dynamic> = [];
		for (p in model.patches) {
			var w = p.ward;
			if (w == null) continue;
			var d = polyGeom( p.shape );
			d.index = districts.length;
			d.name = w.name;
			d.label = w.getLabel();
			d.ward = wardType( w );
			d.withinCity = p.withinCity;
			d.withinWalls = p.withinWalls;
			d.core = p.isCore;
			d.plaza = p == model.plaza;
			d.citadel = p == model.citadel;
			districtIdx.set( w, districts.length );
			districts.push( d );
		}

		// earth: everything the generator built, land and water
		var minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
		for (p in model.patches) for (v in p.shape) {
			if (v.x < minX) minX = v.x; if (v.x > maxX) maxX = v.x;
			if (v.y < minY) minY = v.y; if (v.y > maxY) maxY = v.y;
		}
		feats.push( polyFeature( "earth", [new Point( minX, minY ), new Point( maxX, minY ), new Point( maxX, maxY ), new Point( minX, maxY )] ) );

		// ---------- streets and roads ----------
		var roads:Array<Dynamic> = [];
		for (i in 0...model.arteries.length) {
			var a = model.arteries[i];
			if (a.length < 2) continue;
			var g = line( a, Ward.MAIN_STREET * S );
			g.name = model.arteryNames != null && i < model.arteryNames.length ? model.arteryNames[i] : null;
			roads.push( g );
		}
		feats.push( collection( "roads", roads ) );

		// ---------- walls ----------
		var walls:Array<Dynamic> = [];
		var wallParts:Array<Dynamic> = [];
		var towers:Array<Dynamic> = [];
		var gates:Array<Dynamic> = [];
		function addWall( w:CurtainWall, kind:String, large:Bool ) {
			if (w == null || w.shape == null || w.shape.length < 3) return;
			var g = polyGeom( w.shape );
			g.width = wallThickness;
			g.kind = kind;
			walls.push( g );
			// standing stretches (the inner wall is partly demolished)
			var n = w.shape.length;
			for (i in 0...n) {
				var standing = w.segments == null || i >= w.segments.length || w.segments[i];
				var seg = line( [w.shape[i], w.shape[(i + 1) % n]], wallThickness );
				seg.wall = kind;
				seg.standing = standing;
				wallParts.push( seg );
			}
			for (t in w.towers) {
				var corner = w.shape.contains( t );
				var r = Brush.THICK_STROKE * (large ? (corner ? 1.5 : 1.2) : (corner ? 1.15 : 0.92)) * S;
				towers.push( {type: "Point", coordinates: xy( t ), wall: kind, corner: corner, radius: r} );
			}
			for (t in w.gates)
				gates.push( {type: "Point", coordinates: xy( t ), wall: kind, name: model.getGateName( t )} );
		}
		if (model.wallsNeeded) addWall( model.wall, "outer", false );
		addWall( model.innerWall, "inner", false );
		for (p in model.patches) if (Std.isOfType( p.ward, Castle )) addWall( (cast p.ward:Castle).wall, "castle", true );
		if (!model.wallsNeeded && model.border != null) for (t in model.border.gates)
			gates.push( {type: "Point", coordinates: xy( t ), wall: "none", name: model.getGateName( t )} );
		feats.push( collection( "walls", walls ) );

		// ---------- water ----------
		feats.push( collection( "rivers", model.river != null && model.river.length >= 2 ? [line( model.river, model.riverWidth * S )] : [] ) );

		var planks:Array<Dynamic> = [];
		if (model.bridges != null) for (b in model.bridges) {
			var g = line( b.path != null && b.path.length >= 2 ? b.path : [b.start, b.end], b.width * S );
			g.style = Std.string( b.style );
			planks.push( g );
		}
		feats.push( collection( "planks", planks ) );

		// ---------- everything inside the districts ----------
		var houses:Array<Dynamic> = [];
		var landmarks:Array<Dynamic> = [];
		var landmarkParts:Array<Dynamic> = [];
		var yards:Array<Dynamic> = [];
		var details:Array<Dynamic> = [];
		var labels:Array<Dynamic> = [];
		var structures:Array<Dynamic> = [];

		// Watabou-compatible summaries
		var buildings:Array<Array<Array<Array<Float>>>> = [];
		var prisms:Array<Array<Array<Array<Float>>>> = [];
		var squares:Array<Polygon> = [];
		var greens:Array<Polygon> = [];
		var fields:Array<Polygon> = [];
		var blocks:Array<Polygon> = [];
		var trees:Array<Point> = [];

		function detail( geom:Dynamic, kind:String, w:Ward ):Void {
			geom.kind = kind;
			geom.district = districtIdx.get( w );
			details.push( geom );
		}

		for (p in model.patches) {
			var w = p.ward;
			if (w == null) continue;
			var di = districtIdx.get( w );
			var type = wardType( w );

			// Wards the map draws from their own shape list (CityMap: castle keep and turrets, church,
			// market fountain and stalls, abbey, park trees, college, headstones, arena)
			var structKind = structureKind( w );
			if (structKind != null && w.geometry != null) for (i in 0...w.geometry.length) {
				var shp = w.geometry[i];
				if (shp == null || shp.length < 3) continue;
				var k = structKind;
				if (Std.isOfType( w, Castle )) k = i == 0 ? "keep" : "castle_part";	// Castle.createGeometry pushes the keep first
				var sg = polyGeom( shp );
				sg.kind = k; sg.district = di; sg.ward = type;
				structures.push( sg );
				switch (k) {
					case "keep": prisms.push( [ring( shp )] );
					case "tree": trees.push( shp.center ); greens.push( shp );
					case "headstone": // too small for the summary
					default: buildings.push( [ring( shp )] );
				}
			}

			// buildings
			for (b in w.buildings) {
				var rings = b.courtyard != null ? [ring( b.shape ), ring( b.courtyard, true )] : [ring( b.shape )];
				houses.push( {
					type: "Polygon", coordinates: rings,
					district: di, ward: type,
					kind: b.kind, state: ["sound", "shabby", "ruined"][b.state], height: b.heightTier, roof: b.roofTint >= 0 && b.roofTint < ROOF.length ? ROOF[b.roofTint] : "plain", roofId: b.roofTint,
					ridges: [for (s in b.ridges) [xy( s.start ), xy( s.end )]],
					hips: [for (s in b.hips) [xy( s.start ), xy( s.end )]],
					material: b.material,
					houseType: b.kind == "farmhouse" && Std.isOfType( w, Farm ) ? (cast w:Farm).houseType : null
				} );
				buildings.push( rings );
			}

			// landmarks
			if (w.heroStructures != null) for (h in w.heroStructures) {
				var li = landmarks.length;
				var g = polyGeom( h.bounds );
				g.index = li;
				g.name = h.name;
				g.district = di;
				g.ward = type;
				landmarks.push( g );
				for (part in h.parts) {
					var pg = polyGeom( part.shape );
					pg.landmark = li;
					pg.role = Std.string( part.role );
					pg.stepped = part.isStepped;
					pg.ridge = part.hasRidge;
					pg.strokeWidth = part.strokeWidth * S;
					landmarkParts.push( pg );
					switch (part.role) {
						case Water, Garden, Yard: greens.push( part.shape );
						default: buildings.push( [ring( part.shape )] );
					}
				}
				for (s in h.lines) {
					var lg = line( [s.start, s.end], 0 );
					lg.landmark = li;
					lg.role = "line";
					landmarkParts.push( lg );
				}
				var c = h.bounds.centroid;
				labels.push( {type: "Point", coordinates: xy( c ), text: h.name, kind: "landmark", district: di} );
			}

			// ward-specific ground and features
			if (p == model.plaza) squares.push( p.shape );
			if (Std.isOfType( w, Market ) && p != model.plaza) squares.push( p.shape );
			if (Std.isOfType( w, Park )) {
				var pk:Park = cast w;
				if (pk.lawn != null) { detail( polyGeom( pk.lawn ), "lawn", w ); greens.push( pk.lawn ); }
			}
			if (Std.isOfType( w, MonasteryWard )) {
				var mw:MonasteryWard = cast w;
				if (mw.garth != null) { detail( polyGeom( mw.garth ), "garth", w ); greens.push( mw.garth ); }
				if (mw.garthTrees != null) for (t in mw.garthTrees) { detail( polyGeom( t ), "garth_tree", w ); trees.push( t.center ); }
			}
			if (Std.isOfType( w, CemeteryWard )) {
				var cw:CemeteryWard = cast w;
				if (cw.enclosure != null) { detail( polyGeom( cw.enclosure ), "cemetery", w ); greens.push( cw.enclosure ); }
			}
			if (w.blocks != null) for (b in w.blocks) blocks.push( b );
			if (Std.isOfType( w, Farm )) {
				var fw:Farm = cast w;
				if (fw.fields != null) for (f in fw.fields) {
					var fg = polyGeom( f.shape );
					fg.tint = f.tint;
					fg.crop = f.crop;
					fg.cropName = Crops.get( f.crop ).name;
					fg.rowAngle = f.angle;
					detail( fg, "field", w );
					fields.push( f.shape );
				}
				if (fw.hedgerows != null) for (h in fw.hedgerows) detail( line( [h.a, h.b], 0 ), "hedgerow", w );
				// the farmstead: lean-to sheds, the farmhouse's porch, stair, dormer, chimneys and the like, yard props
				if (fw.leanTos != null) for (l in fw.leanTos) detail( polyGeom( l.shape ), "lean_to", w );
				if (fw.features != null) for (ft in fw.features) {
					var fg:Dynamic = ft.shape != null ? polyGeom( ft.shape ) : {type: "Point", coordinates: xy( ft.a )};
					fg.houseType = fw.houseType;
					detail( fg, "farmhouse_" + ft.kind, w );
				}
				if (fw.props != null) for (pr in fw.props) {
					var pg:Dynamic = {type: "Point", coordinates: xy( pr.p )};
					pg.prop = pr.kind; pg.size = pr.size * S; pg.angle = pr.ang;
					detail( pg, "farm_prop", w );
				}
			}
			if (Std.isOfType( w, ArmoryHill )) {
				var ah:ArmoryHill = cast w;
				for (k in 0...ah.contours.length) {
					var cg = polyGeom( ah.contours[k] );
					cg.level = k + 1;
					detail( cg, "contour", w );
				}
				if (ah.curtain != null) detail( polyGeom( ah.curtain ), "fort_wall", w );
				if (ah.path.length >= 2) detail( line( ah.path, 0.8 * S ), "path", w );
				if (ah.gate != null) detail( {type: "Point", coordinates: xy( ah.gate )}, "fort_gate", w );
			}
			if (Std.isOfType( w, Cathedral )) {
				var cw:Cathedral = cast w;
				if (cw.garth != null) { detail( polyGeom( cw.garth ), "cloister_garth", w ); greens.push( cw.garth ); }
				if (cw.close != null) { detail( polyGeom( cw.close ), "cathedral_close", w ); greens.push( cw.close ); }
				for (r in cw.ridges) detail( line( [r.a, r.b], 0 ), "roof_ridge", w );
				for (sp in cw.spires) detail( polyGeom( sp ), "spire", w );
				if (cw.rose != null) { var rg:Dynamic = {type: "Point", coordinates: xy( cw.rose )}; rg.radius = cw.roseR * S; detail( rg, "rose_window", w ); }
			}
			if (Std.isOfType( w, HarborWard )) {
				var hw:HarborWard = cast w;
				if (hw.piers != null) for (pr in hw.piers) detail( polyGeom( pr ), "pier", w );
			}
			if (Std.isOfType( w, TanneryWard )) {
				var tw:TanneryWard = cast w;
				if (tw.vats != null) for (v in tw.vats) detail( polyGeom( v ), "vat", w );
			}
			if (Std.isOfType( w, MilitaryWard )) {
				var mw:MilitaryWard = cast w;
				if (mw.tents != null) for (t in mw.tents) detail( polyGeom( t ), "tent", w );
			}
			if (Std.isOfType( w, PatriciateWard )) {
				var pw:PatriciateWard = cast w;
				if (pw.gardens != null) for (gd in pw.gardens) { detail( polyGeom( gd ), "garden", w ); greens.push( gd ); }
			}
			if (Std.isOfType( w, ArenaWard )) {
				var aw:ArenaWard = cast w;
				if (aw.innerRing != null) detail( polyGeom( aw.innerRing ), "arena_floor", w );
			}

			// yard details (wells, stalls, trees, gardens, copses, ...)
			var yd = w.yardDetail;
			if (yd != null) {
				for (yp in yd.polys) {
					var g = polyGeom( yp.shape );
					g.role = yardPolyRole( yp.role ); g.roleId = yp.role;
					g.alpha = yp.alpha; g.stroke = yp.stroke; g.district = di; g.theme = yd.theme;
					yards.push( g );
				}
				for (yl in yd.lines) {
					var g = line( [yl.a, yl.b], yl.width * S );
					g.role = yardLineRole( yl.role ); g.roleId = yl.role;
					g.alpha = yl.alpha; g.district = di; g.theme = yd.theme;
					yards.push( g );
				}
				for (dot in yd.dots) {
					yards.push( {type: "Point", coordinates: xy( dot.p ), radius: dot.r * S, role: yardDotRole( dot.role ), roleId: dot.role,
						alpha: dot.alpha, stroke: dot.stroke, district: di, theme: yd.theme} );
					if (dot.role == 1 || dot.role == 6 || dot.role == 7) trees.push( dot.p );
				}
			}

			// district label, where the map puts it
			if (p.withinCity && w.name != null)
				labels.push( {type: "Point", coordinates: xy( p.shape.center ), text: w.name, kind: "district",
					district: di, priority: wardPriority( w )} );
		}

		// gate and street labels, city name
		if (model.border != null) for (gate in model.border.gates) {
			var name = model.getGateName( gate );
			if (name == null) continue;
			var dir = gate.subtract( model.center );
			if (dir.length > 0) dir.normalize( 15 );
			labels.push( {type: "Point", coordinates: xy( gate.add( dir ) ), text: name, kind: "gate"} );
		}
		for (i in 0...model.arteries.length) {
			var a = model.arteries[i];
			if (a.length < 2 || model.arteryNames == null || i >= model.arteryNames.length) continue;
			var m = Std.int( (a.length - 1) / 2 );
			var p0 = a[m], p1 = a[m + 1];
			labels.push( {type: "Point", coordinates: xy( new Point( (p0.x + p1.x) / 2, (p0.y + p1.y) / 2 ) ),
				text: model.arteryNames[i], kind: "street", angle: Math.atan2( -(p1.y - p0.y), p1.x - p0.x )} );
		}
		if (model.name != null)
			labels.push( {type: "Point", coordinates: xy( model.center ), text: model.name, kind: "city"} );

		// ---------- shore, river gates, boats ----------
		var coast:Array<Dynamic> = [for (l in model.coastline) if (l.length >= 2) line( l, 0 )];
		var ships = [for (s in model.ships) {type: "Point", coordinates: xy( s.p ), angle: -s.ang,
			kind: s.kind, length: r3( s.len * S ), width: r3( s.wid * S ), sailing: s.sailing}];
		var waterGates:Array<Dynamic> = [];
		for (wg in model.waterGates) {
			var g:Dynamic = {type: "LineString", coordinates: [xy( wg.a ), xy( wg.b )], standing: wg.standing, towers: [wg.towerA, wg.towerB]};
			g.wall = wg.wall == model.wall ? "outer" : (wg.wall == model.innerWall ? "inner" : "castle");
			waterGates.push( g );
		}
		var riverbed:Array<Polygon> = [for (p in model.riverbed) p.shape];

		// ---------- Watabou-compatible collections ----------
		feats.push( {type: "MultiPolygon", id: "buildings", coordinates: buildings} );
		feats.push( {type: "MultiPolygon", id: "prisms", coordinates: prisms} );
		feats.push( multiPolyFeature( "squares", squares ) );
		feats.push( multiPolyFeature( "greens", greens ) );
		feats.push( multiPolyFeature( "fields", fields ) );
		// Built-up blocks; the ground between them in town is streets and alleys
		feats.push( multiPolyFeature( "blocks", blocks ) );
		feats.push( {type: "MultiPoint", id: "trees", coordinates: [for (t in trees) xy( t )]} );
		feats.push( collection( "districts", districts ) );
		var water:Array<Polygon> = [];
		if (model.waterbody != null) for (p in model.waterbody) water.push( p.shape );
		if (water.length > 0) feats.push( multiPolyFeature( "water", water ) );
		if (riverbed.length > 0) feats.push( multiPolyFeature( "riverbed", riverbed ) );

		// ---------- full data ----------
		feats.push( collection( "houses", houses ) );
		feats.push( collection( "structures", structures ) );
		feats.push( collection( "landmarks", landmarks ) );
		feats.push( collection( "landmarkParts", landmarkParts ) );
		feats.push( collection( "details", details ) );
		feats.push( collection( "yards", yards ) );
		feats.push( collection( "wallParts", wallParts ) );
		feats.push( collection( "towers", towers ) );
		feats.push( collection( "gates", gates ) );
		feats.push( collection( "labels", labels ) );
		feats.push( collection( "coast", coast ) );
		feats.push( collection( "ships", ships ) );
		feats.push( collection( "lighthouses", model.lighthouse != null ? [{type: "Point", coordinates: xy( model.lighthouse )}] : [] ) );
		feats.push( collection( "waterGates", waterGates ) );

		var blueprint:String = Reflect.field( job, "blueprint" );
		if (blueprint != null) writeFile( blueprint, Blueprint.build( feats ) );

		return haxe.Json.stringify( { type: "FeatureCollection", features: feats } );
	}

	// What a ward's own shape list holds, for wards the map draws from it (null: it draws buildings)
	static function structureKind( w:Ward ):String {
		return switch (Type.getClass( w )) {
			case Castle: "castle";
			case Cathedral: "church";
			case Market: "market_feature";
			case MonasteryWard: "abbey";
			case Park: "tree";
			case UniversityWard: "college";
			case CemeteryWard: "headstone";
			case ArenaWard: "arena";
			default: null;
		};
	}

	// Same order the map uses to decide which district names win space
	static function wardPriority( ward:Ward ):Int {
		return switch (Type.getClass( ward )) {
			case Castle: 0;
			case Cathedral: 1;
			case Market: 2;
			case AdministrationWard: 3;
			case MonasteryWard: 4;
			case GranaryWard: 5;
			case Park: 6;
			case PatriciateWard: 7;
			case TanneryWard: 8;
			case MerchantWard: 9;
			case MilitaryWard: 10;
			case CraftsmenWard: 11;
			case GateWard: 12;
			case Slum: 13;
			case Farm: 14;
			default: 15;
		};
	}

	// --- GeoJSON helpers (y flipped to point north, scaled by S, 3 decimals) ---

	static inline function r3( v:Float ):Float return Math.round( v * 1000 ) / 1000;

	static function xy( p:Point ):Array<Float> return [r3( p.x * S ), r3( -p.y * S )];

	// Closed ring; outer rings counter-clockwise, holes clockwise
	static function ring( poly:Array<Point>, hole:Bool=false ):Array<Array<Float>> {
		var pts = [for (p in poly) xy( p )];
		var area = 0.0;
		for (i in 0...pts.length) {
			var a = pts[i], b = pts[(i + 1) % pts.length];
			area += a[0] * b[1] - b[0] * a[1];
		}
		if ((area < 0) != hole) pts.reverse();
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
