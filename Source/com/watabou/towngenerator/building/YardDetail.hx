package com.watabou.towngenerator.building;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.wards.*;

using com.watabou.utils.PointExtender;

typedef YardPoly = {
	var shape	: Polygon;
	var role	: Int;	// 0=stone, 1=foliage, 2=water, 3=timber/dirt, 4=canvas, 5=dark/soot
	var alpha	: Float;
	var stroke	: Bool;
}

typedef YardLine = {
	var a		: Point;
	var b		: Point;
	var role	: Int;	// 0=dark, 1=stone/medium, 2=foliage
	var alpha	: Float;
	var width	: Float;
}

typedef YardDot = {
	var p		: Point;
	var r		: Float;
	var role	: Int;	// 0=dark, 1=foliage, 2=water, 3=timber, 4=canvas
	var alpha	: Float;
	var stroke	: Bool;
}

class YardDetail {

	/** Probability (0..1) that a district uses the universal common option instead of a district-specific theme. */
	public static var COMMON_THEME_CHANCE : Float = 0.5;

	public var theme	: Int;
	public var polys	: Array<YardPoly>;
	public var lines	: Array<YardLine>;
	public var dots		: Array<YardDot>;

	public function new( theme:Int ) {
		this.theme	= theme;
		this.polys	= [];
		this.lines	= [];
		this.dots	= [];
	}

	private static function isClearPoint( pt:Point, block:Polygon, occupied:Array<Polygon>, model:Model, pad:Float=0.4 ):Bool {
		if (!Building.pointInPolygon( pt, block )) return false;
		if (model != null && model.river != null && model.river.length >= 2) {
			if (model.distToRiver( pt ) < model.riverWidth * 0.55 + 0.9)
				return false;
		}
		for (op in occupied) {
			if (Building.pointInPolygon( pt, op )) return false;
			var len = op.length;
			for (i in 0...len) {
				if (Ward.pointToSegmentDist( pt, op[i], op[(i + 1) % len] ) < pad)
					return false;
			}
		}
		return true;
	}

	private static function isClearPoly( poly:Polygon, block:Polygon, occupied:Array<Polygon>, model:Model, pad:Float=0.25 ):Bool {
		if (!Ward.rectFitsPoly( block, poly )) return false;
		if (!Ward.polyClearsRiver( model, poly )) return false;
		if (!Ward.polyClearsTowers( model, poly )) return false;
		for (op in occupied)
			if (Ward.polysOverlap( poly, op, pad ))
				return false;
		return true;
	}

	private static function collectOccupied( ward:Ward ):Array<Polygon> {
		var occ:Array<Polygon> = [];
		if (ward.buildings != null)
			for (b in ward.buildings) occ.push( b.shape );
		if (ward.geometry != null)
			for (g in ward.geometry) occ.push( g );
		if (ward.heroStructures != null)
			for (hs in ward.heroStructures) occ.push( hs.bounds );
		return occ;
	}

	public static function generate( model:Model, ward:Ward ):YardDetail {
		var theme = Random.float() < COMMON_THEME_CHANCE ? -1 : Random.int( 0, 3 );
		var yd = new YardDetail( theme );
		var patch = ward.patch;
		if (patch == null || patch.withinWater) return yd;

		// Outer non-city countryside patches (plain Ward or empty Farm)
		if (!patch.withinCity && (Type.getClass( ward ) == Ward || Std.isOfType( ward, Farm ))) {
			generateCountryside( model, patch.shape, yd );
			return yd;
		}

		var block = Std.isOfType( ward, Castle ) ?
			patch.shape.shrinkEq( Ward.MAIN_STREET * 2 ) :
			ward.getCityBlock();
		if (block == null || block.length < 3 || Math.abs( block.square ) < 8.0)
			return yd;

		var occ = collectOccupied( ward );
		var cls = Type.getClass( ward );
		var angle = Ward.longestEdgeAngle( block );
		var u = new Point( Math.cos( angle ), Math.sin( angle ) );
		var n = new Point( -u.y, u.x );
		var bounds = block.getBounds();

		// Find open sample points inside block clear of buildings/heroes/river
		var openPts:Array<Point> = [];
		for (gx in 1...6) {
			for (gy in 1...6) {
				var pt = new Point(
					bounds.left + bounds.width * (gx / 6.0) + (Random.float() - 0.5) * 0.6,
					bounds.top + bounds.height * (gy / 6.0) + (Random.float() - 0.5) * 0.6
				);
				if (isClearPoint( pt, block, occ, model, 0.45 ))
					openPts.push( pt );
			}
		}

		inline function addPavingGrid( spacing:Float, role:Int, alpha:Float ) {
			var c = block.centroid;
			for (k in -3...4) {
				var p0 = c.add( u.scale( k * spacing ) ).subtract( n.scale( 18.0 ) );
				var p1 = c.add( u.scale( k * spacing ) ).add( n.scale( 18.0 ) );
				var seg = Building.clipSegment( p0, p1, block, null, 0.04 );
				if (seg != null && Ward.polyClearsRiver( model, new Polygon( [seg.start, seg.end, seg.end] ) ))
					yd.lines.push( {a: seg.start, b: seg.end, role: role, alpha: alpha, width: 0.14} );
			}
			for (k in -3...4) {
				var p0 = c.add( n.scale( k * spacing ) ).subtract( u.scale( 18.0 ) );
				var p1 = c.add( n.scale( k * spacing ) ).add( u.scale( 18.0 ) );
				var seg = Building.clipSegment( p0, p1, block, null, 0.04 );
				if (seg != null)
					yd.lines.push( {a: seg.start, b: seg.end, role: role, alpha: alpha, width: 0.14} );
			}
		}

		inline function addOpenRects( maxCount:Int, w:Float, h:Float, role:Int, alpha:Float, stroke:Bool ) {
			var added = 0;
			for (pt in openPts) {
				if (added >= maxCount) break;
				var r = Polygon.rect( w, h );
				r.rotate( angle + (Random.bool( 0.4 ) ? Math.PI * 0.5 : 0.0) );
				r.offset( pt );
				if (isClearPoly( r, block, occ, model, 0.2 )) {
					yd.polys.push( {shape: r, role: role, alpha: alpha, stroke: stroke} );
					occ.push( r );
					added++;
				}
			}
		}

		inline function addOpenDots( maxCount:Int, minR:Float, maxR:Float, role:Int, alpha:Float, stroke:Bool ) {
			var added = 0;
			for (pt in openPts) {
				if (added >= maxCount) break;
				var r = minR + Random.float() * (maxR - minR);
				if (isClearPoint( pt, block, occ, model, r + 0.2 )) {
					yd.dots.push( {p: pt, r: r, role: role, alpha: alpha, stroke: stroke} );
					added++;
				}
			}
		}

		inline function addFenceLines( count:Int, role:Int, alpha:Float ) {
			var added = 0;
			for (pt in openPts) {
				if (added >= count) break;
				var dir = Random.bool( 0.5 ) ? u : n;
				var seg = Building.clipSegment( pt.subtract( dir.scale( 2.8 ) ), pt.add( dir.scale( 2.8 ) ), block, null, 0.02 );
				if (seg != null && seg.length >= 1.5) {
					var mid = new Point( (seg.start.x + seg.end.x) * 0.5, (seg.start.y + seg.end.y) * 0.5 );
					if (isClearPoint( mid, block, occ, model, 0.35 )) {
						yd.lines.push( {a: seg.start, b: seg.end, role: role, alpha: alpha, width: 0.16} );
						added++;
					}
				}
			}
		}

		if (theme == -1) {
			// Universal common option (50%): Shaded Courtyards & Wayside Wells
			addOpenDots( 3, 0.45, 0.72, 1, 0.65, true );	// shade trees
			var wellIdx = openPts.length > 0 ? Random.int( 0, openPts.length ) : -1;
			if (wellIdx >= 0) {
				var wp = openPts[wellIdx];
				if (isClearPoint( wp, block, occ, model, 0.55 )) {
					yd.dots.push( {p: wp, r: 0.42, role: 0, alpha: 0.85, stroke: true} );
					yd.dots.push( {p: wp, r: 0.24, role: 2, alpha: 0.95, stroke: false} );
				}
			}
		} else switch (cls) {
			case Market, AdministrationWard:
				if (theme == 0) {
					addPavingGrid( 2.4, 0, 0.14 );
				} else if (theme == 1) {
					addOpenRects( 4, 1.3, 0.85, 4, 0.85, true ); // canvas awnings / carts
					addOpenDots( 2, 0.45, 0.65, 2, 0.9, true );   // stone wells
				} else {
					addPavingGrid( 3.2, 0, 0.10 );
					addOpenDots( 3, 0.45, 0.7, 1, 0.6, true );    // plaza trees
				}

			case PatriciateWard:
				if (theme == 0) {
					addOpenRects( 4, 1.8, 1.2, 1, 0.38, true );  // walled rose/hedge beds
				} else if (theme == 1) {
					addOpenRects( 2, 2.0, 1.2, 2, 0.85, true );  // reflecting pools
					addOpenDots( 4, 0.45, 0.7, 1, 0.65, true );
				} else {
					addPavingGrid( 2.8, 0, 0.10 );
					addFenceLines( 4, 0, 0.24 );
				}

			case Cathedral, MonasteryWard:
				if (theme == 0) {
					addOpenRects( 4, 1.6, 1.1, 1, 0.36, true );  // herb beds
					addOpenDots( 1, 0.5, 0.65, 2, 0.9, true );   // cloister well
				} else if (theme == 1) {
					addPavingGrid( 2.2, 0, 0.15 );
				} else {
					addFenceLines( 3, 0, 0.22 );
					addOpenDots( 4, 0.55, 0.85, 1, 0.65, true ); // memorial trees
				}

			case CraftsmenWard:
				if (theme == 0) {
					addOpenRects( 3, 1.6, 1.0, 3, 0.45, true );  // timber workyards
					addOpenDots( 2, 0.45, 0.6, 5, 0.85, true );  // forge hearths
				} else if (theme == 1) {
					addOpenDots( 6, 0.28, 0.42, 3, 0.85, true ); // barrel/crate stacks
				} else {
					addFenceLines( 4, 0, 0.25 );
					addOpenRects( 3, 1.1, 0.65, 3, 0.8, true );  // parked carts
				}

			case MerchantWard:
				if (theme == 0) {
					addOpenRects( 4, 1.2, 0.7, 4, 0.85, true );  // caravan wagons
				} else if (theme == 1) {
					addPavingGrid( 2.6, 0, 0.12 );
					addOpenDots( 4, 0.3, 0.45, 3, 0.8, true );   // cargo crates
				} else {
					addOpenRects( 3, 1.5, 1.0, 4, 0.75, true );  // awnings
					addOpenDots( 2, 0.5, 0.75, 1, 0.6, true );   // courtyard trees
				}

			case Slum:
				if (theme == 0) {
					addFenceLines( 6, 0, 0.28 );                 // crooked shanty fences
					addOpenDots( 4, 0.25, 0.38, 3, 0.75, true ); // scrap/barrel piles
				} else if (theme == 1) {
					addOpenDots( 3, 0.45, 0.70, 2, 0.65, true ); // muddy puddles/wells
					addOpenDots( 3, 0.30, 0.45, 5, 0.75, true );
				} else {
					addOpenRects( 3, 1.1, 0.8, 4, 0.75, true );  // lean-to tents
					addOpenDots( 3, 0.35, 0.5, 5, 0.8, true );   // firepits
				}

			case MilitaryWard, Castle:
				if (theme == 0) {
					addFenceLines( 4, 1, 0.35 );                 // drill tracks
					addOpenDots( 3, 0.45, 0.65, 4, 0.85, true ); // archery targets
				} else if (theme == 1) {
					addOpenRects( 4, 1.25, 1.15, 4, 0.85, true );// canvas camp tents
				} else {
					addPavingGrid( 3.0, 0, 0.10 );
					addOpenDots( 3, 0.35, 0.55, 3, 0.8, true );  // supply barrels
				}

			case HarborWard, TanneryWard, GranaryWard:
				if (theme == 0) {
					addPavingGrid( 2.0, 0, 0.14 );               // planked/stone quay
					addOpenDots( 5, 0.28, 0.42, 3, 0.85, true ); // cargo barrels
				} else if (theme == 1) {
					addOpenRects( 3, 1.3, 0.8, 3, 0.8, true );   // carts/skids
					addOpenDots( 4, 0.30, 0.45, 2, 0.8, true );  // water/dye tubs
				} else {
					addFenceLines( 5, 0, 0.26 );                 // drying racks / skids
					addOpenDots( 3, 0.40, 0.60, 5, 0.75, true ); // ash/rope coils
				}

			case UniversityWard:
				if (theme == 0) {
					addPavingGrid( 2.4, 0, 0.15 );               // quad paving
				} else if (theme == 1) {
					addOpenRects( 4, 1.5, 1.0, 1, 0.38, true );  // herb beds
				} else {
					addOpenDots( 4, 0.55, 0.80, 1, 0.65, true ); // quad trees
				}

			case GateWard:
				if (theme == 0) {
					addOpenRects( 3, 1.2, 0.7, 4, 0.85, true );  // traveler wagons/tents
				} else if (theme == 1) {
					addFenceLines( 4, 0, 0.26 );                 // mule paddock
					addOpenDots( 2, 0.4, 0.55, 2, 0.8, true );   // water trough
				} else {
					addPavingGrid( 2.6, 0, 0.12 );
					addOpenDots( 2, 0.4, 0.55, 5, 0.8, true );   // watch brazier
				}

			case Park:
				if (theme == 0) {
					addFenceLines( 4, 1, 0.35 );                 // gravel footpaths
				} else if (theme == 1) {
					addOpenRects( 2, 1.8, 1.2, 2, 0.75, true );  // ornamental ponds
				} else {
					addOpenDots( 3, 0.45, 0.65, 0, 0.7, true );  // stone plinths
				}

			default:
		}

		// Pervasive interior block backyard gardens in residential/artisan/merchant blocks
		if (cls == CraftsmenWard || cls == MerchantWard || cls == PatriciateWard) {
			addOpenRects( cls == PatriciateWard ? 3 : 2, 1.7, 1.15, 1, 0.24, true );
			addOpenDots( 2, 0.42, 0.65, 1, 0.62, true );
		}

		return yd;
	}

	private static function generateCountryside( model:Model, shape:Polygon, yd:YardDetail ):Void {
		var area = Math.abs( shape.square );
		if (area < 40.0) return;

		var bounds = shape.getBounds();
		var nCopses = Std.int( Math.min( 4, Math.max( 1, area / 600.0 ) ) );

		function isClearCountry( pt:Point ):Bool {
			if (!Building.pointInPolygon( pt, shape )) return false;
			if (model.river != null && model.river.length >= 2 && model.distToRiver( pt ) < model.riverWidth + 3.0) return false;
			if (model.border != null && Building.pointInPolygon( pt, model.border.shape )) return false;
			if (model.roads != null) {
				for (rd in model.roads) {
					for (i in 0...(rd.length - 1)) {
						if (Ward.pointToSegmentDist( pt, rd[i], rd[i + 1] ) < 3.5)
							return false;
					}
				}
			}
			return true;
		}

		for (_ in 0...nCopses) {
			var pt = new Point(
				bounds.left + (0.12 + Random.float() * 0.76) * bounds.width,
				bounds.top + (0.12 + Random.float() * 0.76) * bounds.height
			);
			if (!isClearCountry( pt )) continue;

			if (yd.theme == -1 || yd.theme == 1) {
				// Clustered multi-scale woodland copse (5-12 overlapping trees in 3 foliage tones)
				var nTrees = Random.int( 5, 13 );
				for (ti in 0...nTrees) {
					var ang = Random.float() * Math.PI * 2;
					var rad = Random.float() * 3.8;
					var tp = new Point( pt.x + Math.cos( ang ) * rad, pt.y + Math.sin( ang ) * rad );
					if (!isClearCountry( tp )) continue;
					var tr = 0.75 + Random.float() * 1.15;
					var tone = ti % 4 == 0 ? 7 : (ti % 2 == 0 ? 6 : 1);
					yd.dots.push( {p: tp, r: tr, role: tone, alpha: 0.72, stroke: true} );
				}
				if (yd.theme == -1 && Random.bool( 0.25 )) {
					var wp = new Point( pt.x + 2.6, pt.y + 1.4 );
					if (isClearCountry( wp )) {
						yd.dots.push( {p: wp, r: 0.48, role: 0, alpha: 0.80, stroke: true} );
						yd.dots.push( {p: wp, r: 0.26, role: 2, alpha: 0.92, stroke: false} );
					}
				}
			} else if (yd.theme == 0) {
				// Meadow grass tufts + small shrub cluster
				for (_ in 0...3) {
					var gp = new Point( pt.x + (Random.float() - 0.5) * 4.0, pt.y + (Random.float() - 0.5) * 4.0 );
					if (!isClearCountry( gp )) continue;
					yd.lines.push( {a: new Point( gp.x - 0.5, gp.y + 0.3 ), b: new Point( gp.x - 0.8, gp.y - 0.4 ), role: 0, alpha: 0.28, width: 0.14} );
					yd.lines.push( {a: new Point( gp.x, gp.y + 0.3 ), b: new Point( gp.x, gp.y - 0.6 ), role: 0, alpha: 0.28, width: 0.14} );
					yd.lines.push( {a: new Point( gp.x + 0.5, gp.y + 0.3 ), b: new Point( gp.x + 0.8, gp.y - 0.4 ), role: 0, alpha: 0.28, width: 0.14} );
				}
			} else {
				// Topographic ridge / cliff hachure ticks
				for (hi in 0...4) {
					var hx = pt.x + (hi - 1.5) * 1.4;
					var hy = pt.y + Math.sin( hi * 0.9 ) * 0.6;
					yd.lines.push( {a: new Point( hx, hy ), b: new Point( hx + 0.4, hy + 1.1 ), role: 0, alpha: 0.24, width: 0.15} );
				}
			}
		}

		// Coastal cliff / bluff hachures along outer sea edges
		if (model.waterbody != null && model.waterbody.length > 0) {
			shape.forEdge( function( v0:Point, v1:Point ) {
				var bordersSea = false;
				for (w in model.waterbody)
					if (w.shape.findEdge( v1, v0 ) != -1) { bordersSea = true; break; }
				if (!bordersSea) return;
				var dx = v1.x - v0.x;
				var dy = v1.y - v0.y;
				var len = Math.sqrt( dx * dx + dy * dy );
				if (len < 4.0) return;
				var nx = -dy / len;
				var ny = dx / len;
				if ((shape.centroid.x - v0.x) * nx + (shape.centroid.y - v0.y) * ny < 0) {
					nx = -nx; ny = -ny;
				}
				var steps = Std.int( Math.min( 8, len / 1.6 ) );
				for (k in 1...steps) {
					var t = k / steps;
					var bx = v0.x + dx * t;
					var by = v0.y + dy * t;
					if (!isClearCountry( new Point( bx + nx * 1.0, by + ny * 1.0 ) )) continue;
					yd.lines.push( {a: new Point( bx + nx * 0.3, by + ny * 0.3 ), b: new Point( bx + nx * 1.3, by + ny * 1.3 ), role: 0, alpha: 0.28, width: 0.15} );
				}
			} );
		}
	}
}
