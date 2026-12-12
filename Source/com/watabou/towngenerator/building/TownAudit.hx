package com.watabou.towngenerator.building;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.towngenerator.wards.*;

using com.watabou.utils.ArrayExtender;
using com.watabou.utils.PointExtender;

typedef Violation = {
	var cat	: String;
	var msg	: String;
	var x	: Float;
	var y	: Float;
}

// Checks a finished town for spatial and semantic contradictions: walls and towers on bridges,
// roads and houses, roads in the water, wards and landmarks in places that don't fit them,
// and names that describe a place the thing isn't in. Model.build() runs it last and builds
// the town again if anything is found; the exporter's audit mode reports the counts.
@:access(com.watabou.towngenerator.building.Model)
class TownAudit {

	// Drawn sizes, model units (see CityMap.drawWall / drawInnerWall / drawWaterGates)
	public static inline var WALL_HALF		= 1.8 * 1.15 / 2;
	public static inline var INNER_HALF		= 1.8 * 0.78 * 1.15 / 2;
	public static inline var ROAD_HALF		= Ward.MAIN_STREET / 2;

	public static function check( model:Model ):Array<Violation> {
		var out:Array<Violation> = [];
		function add( cat:String, p:Point, msg:String )
			out.push( {cat: cat, msg: msg, x: p != null ? p.x : 0, y: p != null ? p.y : 0} );

		var walls = allWalls( model );
		var arteries = model.arteries != null ? model.arteries : [];

		// ---------- walls and towers against bridges, roads, buildings and water ----------
		for (w in walls) {
			var len = w.wall.shape.length;
			for (i in 0...len) if (w.wall.segments[i]) {
				var a = w.wall.shape[i], b = w.wall.shape[(i + 1) % len];

				for (br in model.bridges) {
					var path = br.path != null && br.path.length >= 2 ? br.path : [br.start, br.end];
					for (k in 0...path.length - 1)
						if (segSegDist( a, b, path[k], path[k + 1] ) < w.half + br.width / 2 - 0.2) {
							add( "wall_on_bridge", GeomMid( a, b ), '${w.kind} wall over a bridge' );
							break;
						}
				}

				for (patch in model.patches) if (patch.ward != null && patch.ward.buildings != null) {
					var found = false;
					for (bd in patch.ward.buildings)
						if (polySegDist( bd.shape, a, b ) < w.half - 0.1) { found = true; break; }
					if (!found && patch.ward.heroStructures != null)
						for (hs in patch.ward.heroStructures)
							if (polySegDist( hs.bounds, a, b ) < w.half - 0.1) { found = true; break; }
					if (found) { add( "wall_on_building", GeomMid( a, b ), '${w.kind} wall through a building in ${patch.ward.getLabel()}' ); break; }
				}
			}

			for (t in towersOf( model, w )) {
				for (art in arteries) {
					var hitRoad = -1;
					for (k in 0...art.length - 1)
						if (segPointDist( art[k], art[k + 1], t.p ) < t.r + ROAD_HALF - 0.3 && !nearAny( t.p, w.wall.gates, 0.01 )) {
							hitRoad = k;
							break;
						}
					if (hitRoad >= 0) {
						var how = art.indexOf( t.p ) != -1 ? "street runs through the tower's wall corner" :
							(w.wall.shape.indexOf( art[hitRoad] ) != -1 || w.wall.shape.indexOf( art[hitRoad + 1] ) != -1 ? "street leaves a gate beside it" :
							'street passes ${Math.round( segPointDist( art[hitRoad], art[hitRoad + 1], t.p ) * 10 ) / 10} from it');
						add( "tower_on_road", t.p, '${w.kind} tower stands in a street: $how' + (debug ? ' street ${fmt( art[hitRoad] )}-${fmt( art[hitRoad + 1] )} d=${segPointDist( art[hitRoad], art[hitRoad + 1], t.p )} r=${t.r} corner=${w.wall.shape.contains( t.p )} ' + edgeInfo( model, art[hitRoad], art[hitRoad + 1] ) : "") );
						break;
					}
				}
				for (br in model.bridges) {
					var path = br.path != null && br.path.length >= 2 ? br.path : [br.start, br.end];
					var hitB = false;
					for (k in 0...path.length - 1)
						if (segPointDist( path[k], path[k + 1], t.p ) < t.r + br.width / 2 - 0.3) { hitB = true; break; }
					if (hitB) { add( "tower_on_bridge", t.p, '${w.kind} tower on a bridge' ); break; }
				}
				if (inWater( model, t.p, t.r * 0.6 ))
					add( "tower_in_water", t.p, '${w.kind} tower out in the water' );
				for (patch in model.patches) if (patch.ward != null && patch.ward.buildings != null) {
					var found = false;
					for (bd in patch.ward.buildings)
						if (polyPointDist( bd.shape, t.p ) < t.r - 0.2) { found = true; break; }
					if (found) { add( "tower_on_building", t.p, '${w.kind} tower on a building' ); break; }
				}
			}
		}

		// A street may only pass a wall through one of its gates
		for (art in arteries) for (k in 0...art.length - 1) {
			var h = streetHugsWall( model, art[k], art[k + 1] );
			if (h != null)
				add( "wall_across_road", h.p, '${h.kind} wall runs into a street' +
					(debug ? ' wall ${fmt( h.a )}-${fmt( h.b )} street ${fmt( art[k] )}-${fmt( art[k + 1] )} ' + edgeInfo( model, art[k], art[k + 1] ) : "") );
		}

		// Towers that stand on top of each other (two walls meeting, a river gate beside a corner tower)
		var allTowers:Array<{p:Point, r:Float, kind:String}> = [];
		for (w in walls) for (t in towersOf( model, w )) allTowers.push( {p: t.p, r: t.r, kind: w.kind} );
		for (i in 0...allTowers.length) for (j in i + 1...allTowers.length) {
			var t1 = allTowers[i], t2 = allTowers[j];
			var d = Point.distance( t1.p, t2.p );
			if (d < (t1.r + t2.r) * 0.75)
				add( "towers_overlap", t1.p, '${t1.kind} and ${t2.kind} towers overlap' + (debug ? ' ${fmt( t1.p )} r${t1.r} ${fmt( t2.p )} r${t2.r} same=${t1.p == t2.p}' : "") );
		}

		// ---------- gates ----------
		for (w in walls) for (g in w.wall.gates) {
			var served = false;
			for (art in arteries) if (art.indexOf( g ) != -1) { served = true; break; }
			// a gate straight onto the market square needs no street
			if (model.plaza != null && model.plaza.shape.contains( g )) served = true;
			if (!served) add( "gate_without_road", g, '${w.kind} gate leads nowhere' );
			if (inWater( model, g, 0.3 )) add( "gate_in_water", g, '${w.kind} gate in the water' );
		}

		// ---------- roads ----------
		var links = new Map<Point, Array<Point>>();
		for (l in model.bridgeLinks) {
			if (!links.exists( l[0] )) links.set( l[0], [] );
			if (!links.exists( l[1] )) links.set( l[1], [] );
			links.get( l[0] ).push( l[1] );
			links.get( l[1] ).push( l[0] );
		}
		for (art in arteries) for (k in 0...art.length - 1) {
			var p0 = art[k], p1 = art[k + 1];
			var isBridge = links.exists( p0 ) && links.get( p0 ).indexOf( p1 ) != -1;
			if (isBridge) {
				var hasDeck = false;
				for (br in model.bridges)
					if (Point.distance( br.path[Std.int( br.path.length / 2 )], GeomMid( p0, p1 ) ) < 3) { hasDeck = true; break; }
				if (!hasDeck) add( "crossing_without_bridge", GeomMid( p0, p1 ), "street crosses the river with no bridge" );
				continue;
			}
			for (s in 1...8) {
				var p = Point.interpolate( p1, p0, s / 8 );
				if (inWater( model, p, 0.5 )) { add( "road_in_water", p, "street runs through the water" + (debug ? ' ${fmt( p0 )}-${fmt( p1 )} ${edgeInfo( model, p0, p1 )} sea=${model.coastCut != null ? Math.round( model.coastCut.f( p ) * 10 ) / 10 : 0} riv=${model.riverLine != null ? Math.round( model.riverLine.locate( p ).s * 10 ) / 10 : 0} w=${model.riverWidth}' : "") ); break; }
			}
		}
		for (br in model.bridges) {
			var mid = br.path[Std.int( br.path.length / 2 )];
			if (!inWater( model, mid, 0.0 )) add( "bridge_on_land", mid, "bridge over dry land" );
			// a bridge spans the river; one lying along it is a quay drawn as a bridge
			if (model.riverLine != null && !model.crossesSquarely( br.path[0], br.path[br.path.length - 1] ))
				add( "bridge_along_river", mid, "bridge runs along the river instead of across it" );
		}

		// ---------- houses, landmarks, fields and piers against streets, bridges and water ----------
		for (patch in model.patches) {
			var w = patch.ward;
			if (w == null) continue;
			var label = w.getLabel();
			var foots:Array<{poly:Polygon, what:String}> = [];
			if (w.buildings != null) for (bd in w.buildings) foots.push( {poly: bd.shape, what: "house"} );
			if (w.heroStructures != null) for (hs in w.heroStructures) foots.push( {poly: hs.bounds, what: hs.name} );
			for (f in foots) {
				var c = f.poly.centroid;
				if (inWater( model, c, 0.3 )) add( "building_in_water", c, '${f.what} (${label}) stands in the water' );
				var onRoad = false;
				for (art in arteries) {
					for (k in 0...art.length - 1)
						if (polySegDist( f.poly, art[k], art[k + 1] ) < ROAD_HALF - 0.15) { onRoad = true; break; }
					if (onRoad) break;
				}
				if (onRoad) add( "building_on_road", c, '${f.what} (${label}) on a street' );
				for (br in model.bridges) {
					var hitB = false;
					for (k in 0...br.path.length - 1)
						if (polySegDist( f.poly, br.path[k], br.path[k + 1] ) < br.width / 2 - 0.15) { hitB = true; break; }
					if (hitB) { add( "building_on_bridge", c, '${f.what} (${label}) on a bridge' ); break; }
				}
			}
			if (Std.isOfType( w, Farm )) {
				var fm:Farm = cast w;
				if (fm.fields != null) for (fd in fm.fields) {
					var hit = false;
					for (art in arteries) {
						for (k in 0...art.length - 1)
							if (polySegDist( fd.shape, art[k], art[k + 1] ) < ROAD_HALF - 0.3) { hit = true; break; }
						if (hit) break;
					}
					if (hit) { add( "field_on_road", fd.shape.centroid, "field ploughed across a road" ); break; }
				}
			}
			if (Std.isOfType( w, HarborWard )) {
				var hw:HarborWard = cast w;
				// a pier's far end is out in the water
				if (hw.piers != null) for (pier in hw.piers) {
					var wet = false;
					for (v in pier) if (inWater( model, v, 0.1 )) { wet = true; break; }
					if (!wet) add( "pier_on_land", pier.centroid, "pier with no water" );
				}
			}
		}
		for (i in 0...model.ships.length)
			for (j in i + 1...model.ships.length)
				if (Model.shipsClash( model.ships[i], model.ships[j] ))
					add( "ships_overlap", model.ships[i].p, "boats on top of each other" );
		for (sh in model.ships)
			for (br in model.bridges) {
				var hitS = false;
				for (k in 0...br.path.length - 1)
					if (segPointDist( br.path[k], br.path[k + 1], sh.p ) < br.width / 2 + 0.8) { hitS = true; break; }
				if (hitS) { add( "ship_under_bridge", sh.p, "boat moored on a bridge" ); break; }
			}
		// A town gate opens onto a road unless it gives straight onto the water
		if (model.wall != null)
			for (g in model.wall.gates) {
				var out = false;
				for (r in model.roads) if (r.indexOf( g ) != -1) { out = true; break; }
				if (!out && model.distToWater( g ) > 6) add( "gate_to_nowhere", g, "town gate with no road out" );
			}

		// ---------- trees, ponds and yard clutter: not in the street, the water or a house ----------
		for (patch in model.patches) {
			var w = patch.ward;
			if (w == null || w.yardDetail == null) continue;
			var spots:Array<{p:Point, r:Float}> = [for (d in w.yardDetail.dots) {p: d.p, r: d.r}];
			for (yp in w.yardDetail.polys) spots.push( {p: yp.shape.centroid, r: 0.3} );
			var roadHit = false, wetHit = false, houseHit = false;
			for (sp in spots) {
				if (!roadHit)
					for (art in arteries) {
						for (k in 0...art.length - 1)
							if (segPointDist( art[k], art[k + 1], sp.p ) < ROAD_HALF) { roadHit = true; break; }
						if (roadHit) { add( "yard_on_road", sp.p, 'tree or yard detail in a street (${w.getLabel()})' ); break; }
					}
				if (!wetHit && inWater( model, sp.p, 0.3 ) && (model.harborIsland == null || patch != model.harborIsland)) {
					wetHit = true;
					add( "yard_in_water", sp.p, 'tree or yard detail in the water (${w.getLabel()})' );
				}
				if (!houseHit && w.buildings != null)
					for (bd in w.buildings) if (Model.pointInPolygon( sp.p, bd.shape )) {
						houseHit = true;
						add( "yard_in_house", sp.p, 'tree or yard detail inside a house (${w.getLabel()})' );
						break;
					}
			}
		}

		// ---------- hedges: not in a road, the water or a farmhouse ----------
		for (patch in model.patches) if (patch.ward != null && Std.isOfType( patch.ward, Farm )) {
			var fm:Farm = cast patch.ward;
			if (fm.hedges == null) continue;
			var onRoad = false, wet = false, inHouse = false;
			for (h in fm.hedges) {
				if (!onRoad)
					for (art in arteries) {
						for (k in 0...art.length - 1)
							if (segPointDist( art[k], art[k + 1], h.p ) < ROAD_HALF + h.r * 0.4) { onRoad = true; break; }
						if (onRoad) { add( "hedge_on_road", h.p, "hedge growing across a road" ); break; }
					}
				if (!wet && inWater( model, h.p, h.r * 0.5 )) { wet = true; add( "hedge_in_water", h.p, "hedge growing in the water" ); }
				if (!inHouse && fm.buildings != null)
					for (bd in fm.buildings) if (polyPointDist( bd.shape, h.p ) < h.r * 0.4 || Model.pointInPolygon( h.p, bd.shape )) {
						inHouse = true; add( "hedge_on_building", h.p, "hedge growing through a farm building" + (debug ? ' r=${h.r} geomIdx=${fm.geometry.indexOf( bd.shape )} ruin=${bd.state} ' + [for (v in bd.shape) fmt( v )].join( "" ) : "") ); break;
					}
			}
		}

		// ---------- farmyard things: not in a road, the water, a building or each other ----------
		for (patch in model.patches) if (patch.ward != null && Std.isOfType( patch.ward, Farm )) {
			var fm:Farm = cast patch.ward;
			var solids:Array<Polygon> = fm.buildings != null ? [for (bd in fm.buildings) bd.shape] : [];
			if (fm.leanTos != null) for (l in fm.leanTos) solids.push( l.shape );
			if (fm.features != null) for (ft in fm.features) if (ft.shape != null) solids.push( ft.shape );
			// sheds, porches and stairs keep off roads and other buildings too
			for (k in (fm.buildings != null ? fm.buildings.length : 0)...solids.length) {
				var sd = solids[k];
				for (art in arteries) {
					var hit = false;
					for (j in 0...art.length - 1) if (polySegDist( sd, art[j], art[j + 1] ) < ROAD_HALF - 0.2) { hit = true; break; }
					if (hit) { add( "farm_part_on_road", sd.centroid, "farm shed, porch or stair in a road" ); break; }
				}
			}
			if (fm.props != null) for (pr in fm.props) {
				var bad:String = null;
				for (art in arteries) {
					for (j in 0...art.length - 1) if (segPointDist( art[j], art[j + 1], pr.p ) < ROAD_HALF + pr.size * 0.6) { bad = "in a road"; break; }
					if (bad != null) break;
				}
				if (bad == null && inWater( model, pr.p, pr.size * 0.6 )) bad = "in the water";
				if (bad == null) for (sd in solids) if (Model.pointInPolygon( pr.p, sd ) || polyPointDist( sd, pr.p ) < pr.size * 0.6) { bad = "in a building"; break; }
				if (bad == null) for (q in fm.props) if (q != pr && Point.distance( q.p, pr.p ) < (q.size + pr.size) * 0.6) { bad = "on another"; break; }
				if (bad != null) add( "farm_prop_misplaced", pr.p, '${pr.kind} $bad' );
			}
		}

		// ---------- boats and piers ----------
		for (patch in model.patches) if (patch.ward != null && Std.isOfType( patch.ward, HarborWard )) {
			var hw:HarborWard = cast patch.ward;
			if (hw.piers == null) continue;
			for (sh in model.ships) {
				var u = new Point( Math.cos( sh.ang ), Math.sin( sh.ang ) );
				var nn = new Point( -u.y, u.x );
				var hull = new Polygon( [sh.p.add( u.scale( sh.len * 0.45 ) ).add( nn.scale( sh.wid * 0.4 ) ), sh.p.add( u.scale( sh.len * 0.45 ) ).subtract( nn.scale( sh.wid * 0.4 ) ),
					sh.p.subtract( u.scale( sh.len * 0.45 ) ).subtract( nn.scale( sh.wid * 0.4 ) ), sh.p.subtract( u.scale( sh.len * 0.45 ) ).add( nn.scale( sh.wid * 0.4 ) )] );
				for (pier in hw.piers) if (bodiesOverlap( hull, pier ) || Ward.polysOverlap( hull, pier, -0.05 )) { add( "ship_on_pier", sh.p, '${sh.kind} lying on a pier' ); break; }
			}
		}

		// ---------- everything drawn in a ward (stalls, gardens, enclosures) keeps out of the streets ----------
		for (patch in model.patches) {
			var w = patch.ward;
			if (w == null || w.geometry == null || !patch.withinCity) continue;
			var hitG = false;
			for (g in w.geometry) {
				if (g == null || g.length < 3) continue;
				for (art in arteries) {
					for (k in 0...art.length - 1)
						if (polySegDist( g, art[k], art[k + 1] ) < ROAD_HALF - 0.2) { hitG = true; break; }
					if (hitG) break;
				}
				if (hitG) { add( "ward_shape_on_road", g.centroid, '${w.getLabel()} drawing reaches into a street' + (debug ? ' shape#${w.geometry.indexOf( g )} of ${w.geometry.length} ' + [for (v in g) fmt( v )].join( "" ) : "") ); break; }
			}
		}

		// ---------- a bridge carries a road: both its ends meet one ----------
		for (br in model.bridges) {
			for (end in [br.path[0], br.path[br.path.length - 1]]) {
				var met = false;
				for (art in arteries) {
					for (k in 0...art.length - 1)
						if (segPointDist( art[k], art[k + 1], end ) < 1.5) { met = true; break; }
					if (met) break;
				}
				if (!met) { add( "bridge_dead_end", end, "bridge with no road at one end" ); break; }
			}
		}

		// ---------- districts don't overlap: no patch's corner lies inside another patch ----------
		var overlapFound = false;
		for (pa in model.patches) {
			if (overlapFound) break;
			for (v in pa.shape) {
				// (two pieces of river water lying over each other show nothing, so only land counts)
				for (pb in model.patches) if (pb != pa && !(pa.withinWater && pb.withinWater) && pb.shape.indexOf( v ) == -1 &&
					Model.pointInPolygon( v, pb.shape ) && polyEdgeDist( pb.shape, v ) > 0.3) {
					add( "patches_overlap", v, 'district ${pa.ward != null ? pa.ward.getLabel() : "-"} reaches into ${pb.ward != null ? pb.ward.getLabel() : "-"}' +
						(debug ? ' owners=' + [for (q in model.patches) if (q.shape.indexOf( v ) != -1) (q.ward != null ? q.ward.getLabel() : "-") + (q.withinCity ? "/city" : "") + (q.withinWater ? "/water" : "")].join( "," ) +
						' street=${model.arteries.some( function( a ) return a.indexOf( v ) != -1 )} wall=${allWalls( model ).some( function( w ) return w.wall.shape.indexOf( v ) != -1 )} water=${model.waterVerts.exists( v )}' : "") );
					overlapFound = true;
					break;
				}
				if (overlapFound) break;
			}
		}

		// ---------- every house stands inside its own ward ----------
		for (patch in model.patches) {
			var w = patch.ward;
			if (w == null || w.buildings == null) continue;
			for (bd in w.buildings) {
				var out = false;
				for (v in bd.shape) if (!Model.pointInPolygon( v, patch.shape ) && polyEdgeDist( patch.shape, v ) > 0.3) { out = true; break; }
				if (out) { add( "building_outside_ward", bd.shape.centroid, '${w.getLabel()} house outside its ward' ); break; }
			}
		}

		// ---------- houses on top of each other (across districts too) ----------
		var grid = new Map<Int, Array<Polygon>>();
		inline function cell( x:Float, y:Float ) return (Math.floor( x / 8 ) + 1000) * 4000 + (Math.floor( y / 8 ) + 1000);
		var allFoot:Array<Polygon> = [];
		var footName = new Map<Polygon, String>();
		for (patch in model.patches) if (patch.ward != null) {
			if (patch.ward.buildings != null) for (bd in patch.ward.buildings) { allFoot.push( bd.shape ); footName.set( bd.shape, patch.ward.getLabel() + " house" ); }
			if (patch.ward.heroStructures != null) for (hs in patch.ward.heroStructures) { allFoot.push( hs.bounds ); footName.set( hs.bounds, patch.ward.getLabel() + " " + hs.name ); }
		}
		var overlaps = 0;
		for (f in allFoot) {
			var c = f.centroid;
			var key = cell( c.x, c.y );
			var hit = false;
			for (dx in -1...2) for (dy in -1...2) {
				var l = grid.get( cell( c.x + dx * 8, c.y + dy * 8 ) );
				if (l != null) for (o in l) if (bodiesOverlap( f, o )) { hit = true; if (debug) trace( footName.get( f ) + " / " + footName.get( o ) + " " + [for (v in f) fmt( v )].join( "" ) + " | " + [for (v in o) fmt( v )].join( "" ) ); break; }
			}
			if (hit) add( "buildings_overlap", c, "two buildings on top of each other" );
			if (!grid.exists( key )) grid.set( key, [] );
			grid.get( key ).push( f );
		}

		// ---------- walls standing out in the sea ----------
		for (w in walls) {
			var len = w.wall.shape.length;
			for (i in 0...len) if (w.wall.segments[i]) {
				var m = GeomMid( w.wall.shape[i], w.wall.shape[(i + 1) % len] );
				if (model.coastCut != null && model.coastCut.f( m ) > w.half + 0.5) {
					add( "wall_in_sea", m, '${w.kind} wall out in the sea' );
					break;
				}
			}
		}
		if (model.lighthouse != null) {
			var lh = model.lighthouse;
			// nothing grows or is stacked on the lighthouse rock
			var grown = false;
			for (patch in model.patches) if (!grown && patch.ward != null && patch.ward.yardDetail != null)
				for (d in patch.ward.yardDetail.dots) if (Point.distance( d.p, lh ) < d.r + 3.0) { grown = true; break; }
			if (grown) add( "lighthouse_overgrown", lh, "trees or yard clutter over the lighthouse" );
			// its ground is clear of houses, fields, streets and bridges, and the cottage is on land
			var ground = model.lighthouseGround();
			var clash = false;
			for (patch in model.patches) if (!clash && patch.ward != null) {
				var w = patch.ward;
				var polys:Array<Polygon> = [];
				if (w.buildings != null) for (bd in w.buildings) polys.push( bd.shape );
				if (w.heroStructures != null) for (hs in w.heroStructures) polys.push( hs.bounds );
				if (Std.isOfType( w, Farm )) { var fm:Farm = cast w; if (fm.fields != null) for (fd in fm.fields) polys.push( fd.shape ); }
				for (q in polys) for (g in ground) if (Ward.polysOverlap( q, g, 0.2 )) { clash = true; break; }
			}
			if (clash) add( "lighthouse_blocked", lh, "lighthouse or its cottage on a house or field" );
			for (g in ground) if (!Ward.clearsWays( model, g, -0.5 )) { add( "lighthouse_blocked", lh, "lighthouse on a street or bridge" ); break; }
			if (inWater( model, ground[1].centroid, 0.3 )) add( "lighthouse_blocked", lh, "keeper's cottage in the water" );
			for (patch in model.patches) if (patch.ward != null && patch.ward.buildings != null)
				for (bd in patch.ward.buildings) if (polyPointDist( bd.shape, lh ) < 1.0) { add( "lighthouse_blocked", lh, "lighthouse on a house" ); break; }
		}

		// ---------- wards and features in places that don't fit them ----------
		for (patch in model.patches) {
			var w = patch.ward;
			if (w == null) continue;
			var c = patch.shape.centroid;
			var label = w.getLabel();
			if (patch.withinWater && !Std.isOfType( w, HarborWard ))
				add( "ward_on_water", c, '$label on the water' );
			if (Std.isOfType( w, HarborWard ) && !model.touchesSea( patch ) && !model.touchesRiver( patch ))
				add( "harbor_inland", c, "harbor with no water" );
			if (Std.isOfType( w, Farm ) && (patch.withinWalls || patch.withinCity))
				add( "farm_in_town", c, "farm inside the town" );
			if (Std.isOfType( w, CemeteryWard ) && model.wall != null && patch.withinWalls)
				add( "cemetery_in_walls", c, "cemetery inside the walls" );
			if (Std.isOfType( w, GateWard ) && !patch.shape.some( function( v ) return model.gates.indexOf( v ) != -1 ))
				add( "gateward_without_gate", c, "gate quarter with no gate" );
			if (Std.isOfType( w, TanneryWard ) && model.hasWater() && model.distToWater( c ) > 26)
				add( "tannery_dry", c, "tannery far from any water" );
			if (Std.isOfType( w, ArmoryHill )) {
				if (patch.withinCity) add( "armory_misplaced", c, "armory hill inside the town" );
				if (model.touchesSea( patch ) || model.touchesRiver( patch )) add( "armory_misplaced", c, "armory hill on the shore" );
				if (!model.getNeighbours( patch ).some( function( n ) return n.withinCity )) add( "armory_misplaced", c, "armory hill away from town" );
			}
			if (Std.isOfType( w, Castle ) && !model.getNeighbours( patch ).some( function( n ) return n.withinCity && n != patch ))
				add( "castle_misplaced", c, "castle not beside the town" );
			if (w.heroStructures != null)
				for (hs in w.heroStructures) {
					var need = HeroStructure.siteNeeds( hs.name );
					if (need != null && !model.siteHas( need, hs.bounds ))
						add( "landmark_misplaced", hs.bounds.centroid, '${hs.name} needs $need' );
				}
		}
		if (model.lighthouse != null && model.distToSea( model.lighthouse ) > 3)
			add( "lighthouse_inland", model.lighthouse, "lighthouse away from the sea" );
		for (s in model.ships) {
			var u = new Point( Math.cos( s.ang ), Math.sin( s.ang ) );
			var dry = false;
			for (q in [s.p, s.p.add( u.scale( s.len / 2 ) ), s.p.subtract( u.scale( s.len / 2 ) )])
				if (!inWater( model, q, -0.3 )) dry = true;
			if (dry) add( "ship_on_land", s.p, '${s.kind} aground on land' );
		}
		// boats keep their distance along the river: no file of boats nose to tail
		for (i in 0...model.ships.length) {
			var near = 0;
			for (j in 0...model.ships.length)
				if (i != j && Point.distance( model.ships[i].p, model.ships[j].p ) < 5.0) near++;
			if (near >= 2) { add( "ships_crowded", model.ships[i].p, "boats crowded together" ); break; }
		}

		// ---------- names: none borrowed from elsewhere, none used twice ----------
		var b = PlaceWords.borrowed( model.name );
		if (b != null) add( "name_borrowed", new Point( 0, 0 ), b );
		var seenNames = new Map<String, Bool>();
		var allNames:Array<String> = [model.name];
		for (patch in model.patches) if (patch.ward != null && patch.ward.name != null) allNames.push( patch.ward.name );
		if (model.arteryNames != null) for (n in model.arteryNames) allNames.push( n );
		if (model.gateNames != null) for (n in model.gateNames) allNames.push( n );
		for (n in allNames) {
			if (PlaceWords.borrowed( n ) != null) add( "name_borrowed", new Point( 0, 0 ), PlaceWords.borrowed( n ) );
			if (seenNames.exists( n )) add( "name_twice", new Point( 0, 0 ), 'two places named "$n"' );
			seenNames.set( n, true );
		}

		// ---------- names against the geometry ----------
		var townCtx = model.townPlace();
		var why = PlaceWords.misfit( model.name, townCtx );
		if (why != null) add( "name_town", model.center, '${model.name}: $why' );
		for (patch in model.patches) {
			var w = patch.ward;
			if (w == null || w.name == null) continue;
			var why = PlaceWords.misfit( w.name, model.wardPlace( patch ) );
			if (why != null) add( "name_ward", patch.shape.centroid, '${w.name} (${w.getLabel()}): $why' );
		}
		if (model.gateNames != null)
			for (i in 0...model.gates.length) {
				var gname = model.gateNames[i];
				if (gname == null) continue;
				var dir = PlaceWords.compassIn( gname );
				if (dir != null) {
					var g = model.gates[i];
					var off = PlaceWords.compassError( dir, Math.atan2( g.y - model.center.y, g.x - model.center.x ) );
					if (off > 22.5 + 2) add( "name_gate_compass", g, '$gname faces ${PlaceWords.bearingName( g, model.center )}' );
				}
				var why = PlaceWords.misfit( gname, model.pointPlace( model.gates[i] ) );
				if (why != null) add( "name_gate", model.gates[i], '$gname: $why' );
			}
		if (model.arteryNames != null)
			for (i in 0...arteries.length) {
				if (i >= model.arteryNames.length || model.arteryNames[i] == null) continue;
				var why = PlaceWords.misfit( model.arteryNames[i], model.streetPlace( arteries[i] ) );
				if (why != null) add( "name_street", arteries[i][0], '${model.arteryNames[i]}: $why' );
			}

		return out;
	}

	public static var debug = false;
	static function edgeInfo( model:Model, a:Point, b:Point ):String {
		var r = [];
		for (l in model.bridgeLinks) if ((l[0] == a && l[1] == b) || (l[0] == b && l[1] == a)) r.push( "bridgeLink" );
		function inList( ls:Array<Array<Point>>, nm:String ) for (st in ls) for (i in 0...st.length - 1) if ((st[i] == a && st[i + 1] == b) || (st[i] == b && st[i + 1] == a)) { r.push( nm ); return; }
		inList( model.streets, "street" );
		inList( model.roads, "road" );
		if (model.gates.indexOf( a ) != -1) r.push( "a=gate" );
		if (model.gates.indexOf( b ) != -1) r.push( "b=gate" );
		if (model.plaza != null && model.plaza.shape.contains( a )) r.push( "a=plaza" );
		if (model.plaza != null && model.plaza.shape.contains( b )) r.push( "b=plaza" );
		if (model.center == a || model.center == b) r.push( "center" );
		return r.join( "," );
	}
	static function fmt( p:Point ):String return '(${Math.round( p.x * 10 ) / 10},${Math.round( p.y * 10 ) / 10})';

	public static function counts( vs:Array<Violation> ):Map<String, Int> {
		var m = new Map<String, Int>();
		for (v in vs) m.set( v.cat, (m.exists( v.cat ) ? m.get( v.cat ) : 0) + 1 );
		return m;
	}

	public static function summary( vs:Array<Violation> ):String {
		var m = counts( vs );
		return [for (k in m.keys()) '$k=${m.get( k )}'].join( ", " );
	}

	// ---------- walls ----------

	public static function allWalls( model:Model ):Array<{wall:CurtainWall, kind:String, half:Float, large:Bool, gateClear:Float}> {
		var ws = [];
		if (model.wall != null)
			ws.push( {wall: model.wall, kind: "outer", half: WALL_HALF, large: false, gateClear: 3.2} );
		if (model.innerWall != null)
			ws.push( {wall: model.innerWall, kind: "inner", half: INNER_HALF, large: false, gateClear: 3.0} );
		if (model.citadel != null && Std.isOfType( model.citadel.ward, Castle ))
			ws.push( {wall: cast( model.citadel.ward, Castle ).wall, kind: "castle", half: WALL_HALF, large: true, gateClear: 3.2} );
		return ws;
	}

	// Every tower as drawn: corner and flanking towers, plus the bank towers of river gates
	public static function towersOf( model:Model, w:{wall:CurtainWall, kind:String, half:Float, large:Bool, gateClear:Float} ):Array<{p:Point, r:Float}> {
		var ts = [];
		if (w.wall.towers != null)
			for (t in w.wall.towers) {
				var corner = w.wall.shape.contains( t );
				var r = w.kind == "inner" ? 1.8 * 0.78 * (corner ? 1.25 : 1.0) : (w.large ? 1.8 * (corner ? 1.5 : 1.2) : 1.8 * (corner ? 1.15 : 0.92));
				ts.push( {p: t, r: r} );
			}
		// Gatehouses: a pair of towers either side of each gate
		for (gate in w.wall.gates) for (q in gatehouseTowers( model, w.wall, gate, gatehouseR( w.kind ) ))
			if (q != null) ts.push( {p: q, r: gatehouseR( w.kind )} );
		if (model.waterGates != null)
			for (wg in model.waterGates) if (wg.wall == w.wall && wg.standing) {
				var r = 1.8 * (w.kind == "inner" ? 0.78 : 1.0) * 1.05;
				if (wg.towerA && !w.wall.towers.contains( wg.a )) ts.push( {p: wg.a, r: r} );
				if (wg.towerB && !w.wall.towers.contains( wg.b )) ts.push( {p: wg.b, r: r} );
			}
		return ts;
	}

	// Where the street p0-p1 runs on or beside a standing wall (away from the gates), or null.
	// The street network refuses such edges, and the audit counts any that are left.
	public static function streetHugsWall( model:Model, p0:Point, p1:Point ):Null<{p:Point, kind:String, a:Point, b:Point}> {
		for (w in allWalls( model )) {
			var len = w.wall.shape.length;
			var reach = w.half + ROAD_HALF - 0.25;
			for (i in 0...len) if (w.wall.segments[i]) {
				var a = w.wall.shape[i], b = w.wall.shape[(i + 1) % len];
				if (segSegDist( a, b, p0, p1 ) >= reach) continue;
				var n = Std.int( Math.max( 2, Point.distance( p0, p1 ) / 0.5 ) );
				for (s in 0...n + 1) {
					var p = Point.interpolate( p1, p0, s / n );
					if (nearAny( p, model.gates, w.gateClear )) continue;
					// the ruined stretches of the inner wall are streets now; they meet the standing ends
					if (w.kind == "inner" && nearRuinEnd( w.wall, p, ROAD_HALF + w.half + 0.3 )) continue;
					if (segPointDist( a, b, p ) < reach) return {p: p, kind: w.kind, a: a, b: b};
				}
			}
		}
		return null;
	}

	// Radius of the pair of gatehouse towers at a gate of this kind of wall (as CityMap draws them)
	public static function gatehouseR( kind:String ):Float
		return kind == "inner" ? 1.8 * 0.85 : (kind == "castle" ? 1.8 * 1.35 : 1.8 * 1.05);

	// The gatehouse towers either side of a gate, set along the wall just far enough out that the
	// streets through the gate pass between them. A side with no room for one gets none (null).
	public static function gatehouseTowers( model:Model, wall:CurtainWall, gate:Point, r:Float, ?avoid:Array<{p:Point, r:Float}> ):Array<Null<Point>> {
		// decided once, when the wall's towers go up
		if (avoid == null && wall.gatehouses != null && wall.gatehouses.exists( gate )) return wall.gatehouses.get( gate );
		var res:Array<Null<Point>> = [];
		for (other in [wall.shape.prev( gate ), wall.shape.next( gate )]) {
			var d = other.subtract( gate );
			var len = d.length;
			var found:Point = null;
			if (len > 0.001) {
				var s = r * 0.9;
				while (s <= len * 0.45) {
					var p = gate.add( d.norm( s ) );
					var clear = true;
					if (model.arteries != null)
						for (art in model.arteries) {
							for (k in 0...art.length - 1)
								if (segPointDist( art[k], art[k + 1], p ) < r + ROAD_HALF) { clear = false; break; }
							if (!clear) break;
						}
					if (clear && avoid != null)
						for (q in avoid) if (Point.distance( q.p, p ) < (q.r + r) * 0.9) { clear = false; break; }
					if (clear) { found = p; break; }
					s += 0.25;
				}
			}
			res.push( found );
		}
		return res;
	}

	static function nearRuinEnd( wall:CurtainWall, p:Point, d:Float ):Bool {
		var len = wall.shape.length;
		for (i in 0...len)
			if (wall.segments[i] != wall.segments[(i + len - 1) % len] && Point.distance( wall.shape[i], p ) < d)
				return true;
		return false;
	}

	// ---------- water ----------

	// Whether p is in the water by more than margin (a point on a bank or shore is dry)
	public static function inWater( model:Model, p:Point, margin:Float ):Bool {
		if (model.coastCut != null && model.coastCut.f( p ) > margin) {
			// the harbour island is land standing in the sea
			if (model.harborIsland != null && Model.pointInPolygon( p, model.harborIsland.shape )) return false;
			return true;
		}
		if (model.riverLine != null && model.river.length >= 2) {
			var s = model.riverLine.locate( p ).s;
			if (Math.abs( s ) < model.riverWidth / 2 - margin) return true;
		}
		return false;
	}

	// ---------- geometry ----------

	static inline function GeomMid( a:Point, b:Point ):Point return new Point( (a.x + b.x) / 2, (a.y + b.y) / 2 );

	static function nearAny( p:Point, pts:Array<Point>, d:Float ):Bool {
		for (q in pts) if (Point.distance( p, q ) < d) return true;
		return false;
	}

	// Whether two footprints really overlap (houses sharing a party wall don't): a point well
	// inside one lies inside the other
	static function bodiesOverlap( a:Polygon, b:Polygon ):Bool {
		for (pair in [[a, b], [b, a]]) {
			var p = pair[0], q = pair[1];
			var c = p.centroid;
			if (Model.pointInPolygon( c, q ) && polyEdgeDist( q, c ) > 0.2) return true;
			for (v in p) {
				var t = Point.interpolate( v, c, 0.6 );
				if (Model.pointInPolygon( t, q ) && polyEdgeDist( q, t ) > 0.2 && polyEdgeDist( p, t ) > 0.2) return true;
			}
		}
		return false;
	}

	static function polyEdgeDist( poly:Polygon, p:Point ):Float {
		var best = Math.POSITIVE_INFINITY;
		for (i in 0...poly.length) best = Math.min( best, segPointDist( poly[i], poly[(i + 1) % poly.length], p ) );
		return best;
	}

	public static function segPointDist( a:Point, b:Point, p:Point ):Float {
		var dx = b.x - a.x, dy = b.y - a.y;
		var l2 = dx * dx + dy * dy;
		var t = l2 > 0 ? ((p.x - a.x) * dx + (p.y - a.y) * dy) / l2 : 0.0;
		if (t < 0) t = 0 else if (t > 1) t = 1;
		var x = a.x + t * dx - p.x, y = a.y + t * dy - p.y;
		return Math.sqrt( x * x + y * y );
	}

	static function cross( o:Point, a:Point, b:Point ):Float
		return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x);

	public static function segsCross( a:Point, b:Point, c:Point, d:Point ):Bool {
		var d1 = cross( c, d, a ), d2 = cross( c, d, b ), d3 = cross( a, b, c ), d4 = cross( a, b, d );
		return ((d1 > 0 && d2 < 0) || (d1 < 0 && d2 > 0)) && ((d3 > 0 && d4 < 0) || (d3 < 0 && d4 > 0));
	}

	public static function segSegDist( a:Point, b:Point, c:Point, d:Point ):Float {
		if (segsCross( a, b, c, d )) return 0;
		return Math.min( Math.min( segPointDist( a, b, c ), segPointDist( a, b, d ) ),
			Math.min( segPointDist( c, d, a ), segPointDist( c, d, b ) ) );
	}

	// Distance from a segment to a polygon (0 if it crosses or lies inside)
	public static function polySegDist( poly:Polygon, a:Point, b:Point ):Float {
		if (Model.pointInPolygon( a, poly ) || Model.pointInPolygon( b, poly )) return 0;
		var best = Math.POSITIVE_INFINITY;
		var n = poly.length;
		for (i in 0...n) {
			var d = segSegDist( a, b, poly[i], poly[(i + 1) % n] );
			if (d < best) best = d;
		}
		return best;
	}

	public static function polyPointDist( poly:Polygon, p:Point ):Float {
		if (Model.pointInPolygon( p, poly )) return 0;
		var best = Math.POSITIVE_INFINITY;
		var n = poly.length;
		for (i in 0...n) {
			var d = segPointDist( poly[i], poly[(i + 1) % n], p );
			if (d < best) best = d;
		}
		return best;
	}
}
