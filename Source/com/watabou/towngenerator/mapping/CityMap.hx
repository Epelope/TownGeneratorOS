package com.watabou.towngenerator.mapping;

import openfl.display.Shape;
import openfl.display.CapsStyle;
import openfl.display.JointStyle;
import openfl.display.Graphics;
import openfl.display.Sprite;
import openfl.filters.GlowFilter;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;
import openfl.text.TextFormatAlign;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;

import com.watabou.towngenerator.wards.*;
import com.watabou.towngenerator.building.CurtainWall;
import com.watabou.towngenerator.building.HeroStructure;
import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Crops;

using com.watabou.utils.ArrayExtender;
using com.watabou.utils.GraphicsExtender;
using com.watabou.utils.PointExtender;

class CityMap extends Sprite {

	public static var palette = Palette.DEFAULT;

	private var patches	: Array<PatchView>;

	private var brush	: Brush;

	public var labelsLayer	: Sprite;
	public var showLabels(get, set) : Bool;
	private inline function get_showLabels():Bool return labelsLayer.visible;
	private inline function set_showLabels( value:Bool ):Bool return (labelsLayer.visible = value);

	public function toggleLabels():Bool {
		return (showLabels = !showLabels);
	}

	public function new( model:Model ) {
		super();

		var p = Palette.DEFAULT;		// lit view: the sun is computed, so no painted-on dark outlines
		palette = HDView.on ? new Palette( p.paper, p.light, p.medium, 0x4a4238, p.water, p.shore, p.bridge ) : p;
		HDView.begin();
		brush = new Brush( palette );

		var model = Model.instance;


		// Ground-level ward fills (paved streets, farm patchwork, park lawns, cemetery grounds) sit beneath the river/sea layer
		// One shape per cell: the renderer draws each shape into a bitmap of its own, and one
		// shape for the whole countryside outgrew the largest bitmap a graphics card takes on
		// big or high-density screens, leaving the ground black
		var groundLayer = new Sprite();
		for (patch in model.patches) {
			if (patch.withinWater || patch.ward == null) continue;
			var groundShape = new Shape();
			groundLayer.addChild( groundShape );
			if (patch.withinCity) {
				// Everything in a built-up cell that isn't a block is street, lane or alley
				var paved = (patch.withinWalls || (model.wall == null && patch.shape.centroid.length < model.cityRadius * 0.6)) && !Std.isOfType( patch.ward, Slum );
				var g0 = groundShape.graphics;
				brush.noStroke( g0 );
				brush.setFill( g0, paved ? STREET_PAVED : STREET_DIRT, 1.0 );
				g0.drawPolygon( patch.shape );
				g0.endFill();
				HDView.poly( patch.shape, paved ? HDView.COBBLE : HDView.DIRT );

				var lots = patch.ward.blocks != null && patch.ward.blocks.length > 0 ? patch.ward.blocks :
					(patch.ward.cityBlock != null && !Std.isOfType( patch.ward, Market ) && !Std.isOfType( patch.ward, Park ) ? [patch.ward.cityBlock] : []);
				if (lots.length > 0) {
					// Block interiors are yards and gardens behind the houses; in the suburbs, crofts
					// growing vegetables, fruit and hay
					var yard = Crops.get( "yard" );
					var crofts = ["cabbage", "onion", "greens", "berry", "apple", "hay", "potato", "plum"];
					for (lot in lots) {
						var c = lot.centroid;
						var h = Math.abs( Math.sin( c.x * 12.9898 + c.y * 78.233 ) * 43758.5453 ) % 1.0;
						// A block nobody lives on outside the town's closed streets is farmed: a croft or orchard.
						// Blocks with houses keep their yards and kitchen gardens.
						var suburb = !(patch.withinWalls || (model.wall == null && model.isEnclosed( patch )));
						var crop = suburb ? Crops.get( crofts[Std.int( h * crofts.length )] ) : yard;
						g0.lineStyle( Brush.THIN_STROKE * 1.2, CURB, 0.55, false, null, CapsStyle.ROUND, JointStyle.ROUND );
						g0.beginBitmapFill( CropTextures.get( crop ), CropTextures.matrix( Ward.longestEdgeAngle( lot ), c.x, c.y ), true, true );
						drawRoundedPolygon( g0, lot, 0.6 );
						g0.endFill();
						HDView.poly( lot, suburb ? HDView.SOIL : HDView.GRASS, 0, suburb ? Ward.longestEdgeAngle( lot ) : null );
						if (suburb && patch.ward.geometry != null) {
							// each house in the outskirts has its own small yard among the crofts
							brush.noStroke( g0 );
							g0.beginBitmapFill( CropTextures.get( yard ), CropTextures.matrix( 0, c.x, c.y ), true, true );
							for (bp in patch.ward.geometry) {
								var bc = bp.centroid;
								if (!pointInPoly( bc, lot )) continue;
								drawRoundedPolygon( g0, new Polygon( [for (v in bp) new Point( bc.x + (v.x - bc.x) * 1.9, bc.y + (v.y - bc.y) * 1.9 )] ), 0.8 );
							}
							g0.endFill();
						}
						if (!suburb && !paved) {
							// Poor quarters: trodden, bare yards
							brush.noStroke( g0 );
							g0.beginFill( BLOCK_GROUND_POOR, 0.45 );
							drawRoundedPolygon( g0, lot, 0.6 );
							g0.endFill();
						}
					}
				}
			}
			if (!patch.withinCity && !Std.isOfType( patch.ward, Farm )) {
				// Open country around cemeteries, woods and empty cells: rough grazing
				var wild = Crops.get( "common" );
				var c = patch.shape.centroid;
				groundShape.graphics.beginBitmapFill( CropTextures.get( wild ), CropTextures.matrix( 0.3, c.x, c.y ), true, true );
				groundShape.graphics.drawPolygon( patch.shape );
				groundShape.graphics.endFill();
			}
			if (Std.isOfType( patch.ward, ArmoryHill )) {
				var hill:ArmoryHill = cast patch.ward;
				var gh = groundShape.graphics;
				// Each contour up lighter, lit from the north-west; brown contour lines; slope strokes
				for (k in 0...hill.contours.length) {
					var t = (k + 1) / hill.contours.length;
					brush.noStroke( gh );
					gh.beginFill( blendColor( 0x7d8a52, 0xd9d4a0, t * 0.75 ), 0.55 );
					drawSmoothClosedCurve( gh, hill.contours[k], new Point( 0, 0 ) );
					gh.endFill();
					gh.beginFill( 0x3c3a22, 0.10 );
					drawSmoothClosedCurve( gh, hill.contours[k], new Point( 0.9, 0.9 ) );
					gh.endFill();
				}
				for (k in 0...hill.contours.length) {
					gh.lineStyle( 0.28, 0x6b5a3a, 0.6, false, null, CapsStyle.ROUND, JointStyle.ROUND );
					drawSmoothClosedCurve( gh, hill.contours[k], new Point( 0, 0 ) );
				}
				gh.lineStyle( 0.22, 0x5a4a2e, 0.55, false, null, CapsStyle.ROUND, JointStyle.ROUND );
				for (h in hill.hachures) {
					gh.moveToPoint( h.a );
					gh.lineToPoint( h.b );
				}
				gh.lineStyle();
			}
			if (Std.isOfType( patch.ward, Farm )) {
				var fm:Farm = cast patch.ward;
				var gf = groundShape.graphics;
				// Hedgerow bands first: the fields sit on them, so only the gaps between fields show green
				if (fm.hedgerows != null && fm.hedgerows.length > 0) {
					gf.lineStyle( 1.9, HEDGE_DARK, 0.95, false, null, CapsStyle.ROUND, JointStyle.ROUND );
					for (hr in fm.hedgerows) {
						gf.moveToPoint( hr.a );
						gf.lineToPoint( hr.b );
					}
					gf.lineStyle();
				}
				if (fm.yard != null) {
					var yc = Crops.get( "hay" );
					gf.beginBitmapFill( CropTextures.get( yc ), CropTextures.matrix( 0, 0, 0 ), true, true );
					gf.drawPolygon( fm.yard );
					gf.endFill();
					gf.beginFill( 0xe8dcb0, 0.25 );
					gf.drawPolygon( fm.yard );
					gf.endFill();
				}
				if (fm.fields != null) {
					for (f in fm.fields) {
						var crop = Crops.get( f.crop );
						var c = f.shape.centroid;
						// Shift each field's texture so neighbouring fields don't line up
						var shift = (Math.sin( c.x * 12.9898 + c.y * 78.233 ) * 43758.5453) % 1.0;
						gf.lineStyle( Brush.THIN_STROKE * 1.5, palette.dark, 0.8, false, null, CapsStyle.ROUND, JointStyle.ROUND );
						gf.beginBitmapFill( CropTextures.get( crop ), CropTextures.matrix( f.angle, c.x + shift * 7, c.y - shift * 5 ), true, true );
						gf.drawPolygon( f.shape );
						gf.endFill();
						HDView.poly( f.shape, HDView.SOIL, 0, f.angle );
						gf.lineStyle();
					}
				}
				// Bushes and hedgerow trees on top of the bands
				if (fm.hedges != null && fm.hedges.length > 0) {
					for (hg in fm.hedges)
						drawCanopy( gf, hg.p.x, hg.p.y, hg.r, HEDGE_MID );
				}
			} else if (Std.isOfType( patch.ward, Park )) {
				var pk:Park = cast patch.ward;
				if (pk.lawn != null) {
					brush.setFill( groundShape.graphics, palette.foliage, 0.24 );
					brush.noStroke( groundShape.graphics );
					groundShape.graphics.drawPolygon( pk.lawn );
					groundShape.graphics.endFill();
				}
			} else if (Std.isOfType( patch.ward, CemeteryWard )) {
				var cem:CemeteryWard = cast patch.ward;
				if (cem.enclosure != null) {
					brush.setFill( groundShape.graphics, palette.foliage, 0.22 );
					brush.setStroke( groundShape.graphics, palette.dark, Brush.THIN_STROKE, true, 0.6 );
					groundShape.graphics.drawPolygon( cem.enclosure );
					groundShape.graphics.endFill();
				}
			} else if (Std.isOfType( patch.ward, MonasteryWard )) {
				var mon:MonasteryWard = cast patch.ward;
				if (mon.garth != null) {
					brush.setFill( groundShape.graphics, palette.foliage, 0.30 );
					brush.noStroke( groundShape.graphics );
					groundShape.graphics.drawPolygon( mon.garth );
					groundShape.graphics.endFill();
				}
			}
		}
		addChild( groundLayer );

		// Roads out of town and the main streets, above the fields so nothing hides them
		var roadLayer = new Shape();
		for (road in model.roads)
		{
			drawRoad( roadLayer.graphics, road );
			HDView.line( [for (v in road) v], Ward.MAIN_STREET * 0.8, HDView.COBBLE );
		}
		addChild( roadLayer );

		addChild( buildWater( model ) );
		var shipLayer = new Shape();
		drawMooredShips( shipLayer.graphics, model,
			model.waterbody != null && model.waterbody.length > 0, model.river != null && model.river.length >= 2 );
		addChild( shipLayer );
		if (model.lighthouse != null) {
			var lh = new Shape();
			drawLighthouse( lh.graphics, model.lighthouse );
			addChild( lh );
		}

		if (model.bridges != null && model.bridges.length > 0) {
			var bridgeLayer = new Shape();
			for (bridge in model.bridges)
				drawBridge( bridgeLayer.graphics, bridge );
			addChild( bridgeLayer );
		}

		patches = [];
		for (patch in model.patches) {
			if (patch.withinWater)
				continue;

			var patchView = new PatchView( patch );
			var patchDrawn = true;

			var g = patchView.graphics;
			switch (Type.getClass( patch.ward )) {
				case Castle:
					HDView.poly( patch.shape, HDView.DIRT );
					drawBuilding( g, patch.ward.geometry, palette.light, palette.dark, Brush.NORMAL_STROKE * 2 );
				case Cathedral:
					var cat:Cathedral = cast patch.ward;
					if (cat.close != null) {
						// the close: lawn with a gravel walk round the church
						brush.noStroke( g );
						g.beginBitmapFill( CropTextures.get( Crops.get( "hay" ) ), CropTextures.matrix( 0, 0, 0 ), true, true );
						drawRoundedPolygon( g, cat.close, 1.2 );
						g.endFill();
						g.lineStyle( 0.9, 0xd8cdb0, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
						var cc = cat.close.centroid;
						g.drawPolygon( new Polygon( [for (v in cat.close) new Point( cc.x + (v.x - cc.x) * 0.9, cc.y + (v.y - cc.y) * 0.9 )] ) );
						g.lineStyle();
					}
					if (cat.garth != null) {
						brush.noStroke( g );
						g.beginFill( 0x8fa060, 1.0 );
						g.drawPolygon( cat.garth );
						g.endFill();
						// a cross of paths and a well in the garth
						var gc = cat.garth.centroid;
						g.lineStyle( 0.35, 0xd8cdb0, 1.0 );
						for (i in 0...2) {
							var a = cat.garth[i], b = cat.garth[i + 1];
							var m = GeomUtils.interpolate( a, b, 0.5 );
							g.moveToPoint( m );
							g.lineTo( gc.x * 2 - m.x, gc.y * 2 - m.y );
						}
						g.lineStyle();
						brush.setColor( g, 0x6f8fa0, palette.dark, Brush.THIN_STROKE );
						g.drawCircle( gc.x, gc.y, 0.45 );
						g.endFill();
					}
					drawBuilding( g, patch.ward.geometry, palette.light, palette.dark, cat.grand ? Brush.NORMAL_STROKE * 1.1 : Brush.NORMAL_STROKE );
					if (cat.grand) drawCathedralRoofs( g, cat );
				case ArmoryHill:
					var hill:ArmoryHill = cast patch.ward;
					if (hill.path.length >= 2) {
						g.lineStyle( 1.3, 0x8a7a58, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
						g.drawPolyline( hill.path );
						g.lineStyle( 0.8, STREET_DIRT, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
						g.drawPolyline( hill.path );
						g.lineStyle();
					}
					if (hill.curtain != null) {
						// glacis, then the stone rampart
						g.lineStyle( 3.2, 0xcfc7a0, 0.85, false, null, CapsStyle.ROUND, JointStyle.ROUND );
						g.drawPolygon( hill.curtain );
						g.lineStyle();
						HDView.line( [for (v in hill.curtain) v], Brush.THICK_STROKE * 0.9, HDView.STONE, 6, true );
						brush.setShadow( g, 0.25 );
						drawOffsetPolygon( g, hill.curtain, new Point( 0.6, 0.6 ) );
						g.endFill();
						g.lineStyle( Brush.THICK_STROKE * 0.9, palette.dark, 1.0, false, null, CapsStyle.ROUND, JointStyle.MITER );
						g.beginFill( blendColor( palette.paper, 0x8a8070, 0.45 ) );
						g.drawPolygon( hill.curtain );
						g.endFill();
						g.lineStyle( Brush.THICK_STROKE * 0.45, blendColor( palette.light, 0xb0a890, 0.5 ), 1.0, false, null, CapsStyle.ROUND, JointStyle.MITER );
						g.drawPolygon( hill.curtain );
						g.lineStyle();
						// parade ground
						brush.noStroke( g );
						g.beginFill( 0xc9b994, 1.0 );
						var cc = hill.curtain.centroid;
						g.drawPolygon( new Polygon( [for (v in hill.curtain) new Point( cc.x + (v.x - cc.x) * 0.84, cc.y + (v.y - cc.y) * 0.84 )] ) );
						g.endFill();
					}
					drawBuilding( g, patch.ward.geometry, palette.light, palette.dark, Brush.NORMAL_STROKE * 1.3 );
					if (hill.gate != null) {
						brush.setColor( g, palette.medium, palette.dark, Brush.THIN_STROKE );
						g.drawCircle( hill.gate.x, hill.gate.y, 0.7 );
						g.endFill();
					}
				case Market:
					drawMarket( g, patch.ward.geometry );
				case CraftsmenWard, MerchantWard, GateWard:
					drawWardBuildings( g, patch.ward );
				case Farm:
					var fw:Farm = cast patch.ward;
					// sheds and the porch sit under the main roofs' eaves, so they go first
					drawFarmSheds( g, fw );
					drawWardBuildings( g, patch.ward, 0xa08060 );
					drawFarmRoofDetail( g, fw );
					drawFarmProps( g, fw );
				case Slum:
					drawWardBuildings( g, patch.ward, blendColor( palette.light, palette.medium, 0.42 ) );
				case AdministrationWard:
					drawWardBuildings( g, patch.ward, blendColor( palette.light, palette.medium, 0.28 ) );
				case GranaryWard:
					drawWardBuildings( g, patch.ward, palette.medium );
				case PatriciateWard:
					drawWardBuildings( g, patch.ward );
					var pat:PatriciateWard = cast patch.ward;
					if (pat.gardens != null && pat.gardens.length > 0) {
						for (tree in pat.gardens) {
							var tc = tree.centroid;
							drawCanopy( g, tc.x, tc.y, polyRadius( tree ), palette.foliage );
						}
					}
				case MilitaryWard:
					drawWardBuildings( g, patch.ward );
					var mil:MilitaryWard = cast patch.ward;
					if (mil.tents != null && mil.tents.length > 0) {
						// canvas tents: two sloping sides meeting at a ridge pole, striped in the garrison's colours
						for (tent in mil.tents) {
							brush.setShadow( g, 0.2 );
							drawOffsetPolygon( g, tent, new Point( 0.3, 0.3 ) );
							g.endFill();
							drawRoofFacets( g, tent, blendColor( palette.paper, 0xd8c8a0, 0.5 ), palette.dark, HDView.PLAIN, 0.4, 2.4 );
							if (tent.length == 4) {
								var e0 = Point.distance( tent[0], tent[1] ), e1 = Point.distance( tent[1], tent[2] );
								var a0 = e0 >= e1 ? tent[0] : tent[1], a1 = e0 >= e1 ? tent[1] : tent[2];
								var b0 = e0 >= e1 ? tent[3] : tent[0], b1 = e0 >= e1 ? tent[2] : tent[3];
								g.lineStyle( Brush.THIN_STROKE * 1.2, 0x9c3a34, 0.55 );
								for (k in 1...4) {
									var t = k / 4;
									g.moveToPoint( GeomUtils.interpolate( a0, a1, t ) );
									g.lineToPoint( GeomUtils.interpolate( b0, b1, t ) );
								}
								g.lineStyle();
							}
						}
					}
				case TanneryWard:
					var tan:TanneryWard = cast patch.ward;
					if (tan.vats != null && tan.vats.length > 0) {
						// stone-rimmed pits of dye and lime: indigo, madder, weld, oak-bark brown, lime
						var dyes = [0x3b4f8c, 0x9c3a34, 0xc9a83a, 0x6b4a2c, 0xd8d6c4, 0x4f7a5a];
						for (vat in tan.vats) {
							var vc = vat.centroid;
							var hv = Math.abs( Math.sin( vc.x * 12.9898 + vc.y * 78.233 ) * 43758.5453 ) % 1.0;
							brush.setColor( g, blendColor( palette.light, 0xa89a82, 0.5 ), palette.dark, Brush.THIN_STROKE * 0.9 );
							g.drawPolygon( vat );
							g.endFill();
							var inner = new Polygon( [for (v in vat) new Point( vc.x + (v.x - vc.x) * 0.7, vc.y + (v.y - vc.y) * 0.7 )] );
							brush.noStroke( g );
							var dye = dyes[Std.int( hv * dyes.length )];
							g.beginFill( dye, 1.0 );
							g.drawPolygon( inner );
							HDView.line( [for (v in vat) v], 0.3, HDView.STONE, 0.8, true );
							HDView.poly( [for (v in inner) v], HDView.PLAIN, 0.2 );
							g.endFill();
							g.beginFill( 0xffffff, 0.22 );
							g.drawCircle( vc.x - 0.15, vc.y - 0.15, Math.sqrt( Math.abs( inner.square ) ) * 0.18 );
							g.endFill();
						}
					}
					drawWardBuildings( g, patch.ward );
				case MonasteryWard:
					var mon:MonasteryWard = cast patch.ward;
					if (mon.garthTrees != null && mon.garthTrees.length > 0) {
						for (tree in mon.garthTrees) {
							var tc = tree.centroid;
							drawCanopy( g, tc.x, tc.y, polyRadius( tree ), palette.foliage );
						}
					}
					drawBuilding( g, patch.ward.geometry, palette.medium, palette.dark, Brush.NORMAL_STROKE * 1.1 );
				case Park:
					for (tree in patch.ward.geometry) {
						var tc = tree.centroid;
						drawCanopy( g, tc.x, tc.y, polyRadius( tree ), palette.foliage );
					}
				case UniversityWard:
					drawBuilding( g, patch.ward.geometry, palette.medium, palette.dark, Brush.NORMAL_STROKE * 1.2 );
				case CemeteryWard:
					brush.setColor( g, palette.light, palette.dark, Brush.THIN_STROKE );
					for (stone in patch.ward.geometry) {
						g.drawPolygon( stone );
						HDView.bevel( [for (v in stone) v], HDView.STONE, 0.5, 1 );
					}
				case HarborWard:
					var harbor:HarborWard = cast patch.ward;
					if (harbor.piers != null && harbor.piers.length > 0) {
						var pierWood = blendColor( palette.light, 0x826040, 0.52 );
						brush.setShadow( g, 0.16 );
						for (dock in harbor.piers)
							drawOffsetPolygon( g, dock, new Point( 0.4, 0.4 ) );
						g.endFill();

						brush.setColor( g, pierWood, palette.dark, Brush.THIN_STROKE * 1.1 );
						for (dock in harbor.piers) {
							g.drawPolygon( dock );
							HDView.poly( [for (v in dock) v], HDView.TIMBER, 1.0 );
						}
						g.endFill();
					}
					drawWardBuildings( g, patch.ward );
				case ArenaWard:
					var arena:ArenaWard = cast patch.ward;
					if (arena.outerR > 0) drawArena( g, arena );
				default:
					patchDrawn = false;
			}

			if (patch.ward != null && patch.ward.yardDetail != null) {
				var yd = patch.ward.yardDetail;
				if (yd.polys.length > 0 || yd.lines.length > 0 || yd.dots.length > 0) {
					drawYardDetail( g, yd );
					patchDrawn = true;
				}
			}

			if (patchDrawn && patch.ward != null && patch.ward.heroStructures != null && patch.ward.heroStructures.length > 0)
				drawHeroStructures( g, patch.ward );

			patches.push( patchView );
			if (patchDrawn)
				addChild( patchView );
		}

		for (patch in patches)
			addChild( patch.hotArea );

		var walls = new Shape();
		addChild( walls );

		if (model.innerWall != null)
			drawInnerWall( walls.graphics, model.innerWall );

		if (model.wall != null)
			drawWall( walls.graphics, model.wall, false );

		if (model.citadel != null)
			drawWall( walls.graphics, cast( model.citadel.ward, Castle).wall, true );

		if (com.watabou.towngenerator.StateManager.showAudit && model.audit != null) {
			var marks = new Shape();
			addChild( marks );
			for (v in model.audit) {
				marks.graphics.lineStyle( 0.6, 0xff0000, 0.9 );
				marks.graphics.drawCircle( v.x, v.y, 3.0 );
			}
		}

		labelsLayer = new Sprite();
		labelsLayer.mouseEnabled = false;
		labelsLayer.mouseChildren = false;
		addChild( labelsLayer );
		buildLabels( model );
	}

	// The shoreline is part of the model; the map just draws it
	public static function computeCoastPolylines( model:Model ):{rawVerts:Int, perturbedVerts:Int, lines:Array<Array<Point>>} {
		var lines = model != null && model.coastline != null ? model.coastline : [];
		var n = 0;
		for (l in lines) n += l.length;
		return {rawVerts: n, perturbedVerts: n, lines: lines};
	}

	// Sea and river colours, deep to shallow, as on a painted coastal map
	static inline var SEA_DEEP		= 0x1d5a86;
	static inline var SEA_MID		= 0x2479a3;
	static inline var SEA_TEAL		= 0x2f9db3;
	static inline var SEA_TURQ		= 0x4cc0c0;
	static inline var SEA_SHALLOW	= 0x86d8cb;
	static inline var FOAM			= 0xeaf7f1;
	static inline var BEACH			= 0xdcc792;
	static inline var RIVER_DEEP	= 0x23789a;
	static inline var RIVER_BANK	= 0x9a8a62;

	static var waterTile:openfl.display.BitmapData;

	// Rippled deep-water texture, seamless
	static function getWaterTile():openfl.display.BitmapData {
		if (waterTile != null) return waterTile;
		var T = 256;
		var bmp = new openfl.display.BitmapData( T, T, false, SEA_DEEP );
		var noise = new openfl.display.BitmapData( T, T, false, 0x808080 );
		noise.perlinNoise( 96, 40, 4, 17, true, true, 7, true );
		bmp.draw( noise, null, new openfl.geom.ColorTransform( 1, 1, 1, 0.30 ), openfl.display.BlendMode.OVERLAY );
		noise.perlinNoise( 24, 10, 2, 91, true, true, 7, true );
		bmp.draw( noise, null, new openfl.geom.ColorTransform( 1, 1, 1, 0.16 ), openfl.display.BlendMode.OVERLAY );
		noise.dispose();
		return waterTile = bmp;
	}

	// Chaikin smoothing of an open or closed polyline
	static function smoothLine( l:Array<Point>, passes:Int ):Array<Point> {
		var pts = l;
		for (_ in 0...passes) {
			if (pts.length < 3) return pts;
			var closed = pts[0].equals( pts[pts.length - 1] );
			var out = [pts[0]];
			for (i in 0...pts.length - 1) {
				var a = pts[i], b = pts[i + 1];
				out.push( GeomUtils.interpolate( a, b, 0.25 ) );
				out.push( GeomUtils.interpolate( a, b, 0.75 ) );
			}
			out.push( pts[pts.length - 1] );
			if (closed) { out.shift(); out.pop(); out.push( out[0] ); }
			pts = out;
		}
		return pts;
	}

	// The polyline moved d toward the water; null where the side can't be told
	static function offsetLine( l:Array<Point>, d:Float, side:Float ):Array<Point> {
		var out:Array<Point> = [];
		for (i in 0...l.length) {
			var a = l[i > 0 ? i - 1 : i], b = l[i < l.length - 1 ? i + 1 : i];
			var dx = b.x - a.x, dy = b.y - a.y;
			var len = Math.sqrt( dx * dx + dy * dy );
			if (len < 1e-6) continue;
			out.push( new Point( l[i].x - dy / len * d * side, l[i].y + dx / len * d * side ) );
		}
		return out;
	}

	// Which side of the shore line the water is on: +1 or -1, 0 if unclear
	static function waterSide( l:Array<Point>, model:Model ):Float {
		var votes = 0;
		var step = Std.int( Math.max( 1, l.length / 8 ) );
		var i = 0;
		while (i < l.length - 1) {
			var a = l[i], b = l[i + 1];
			var dx = b.x - a.x, dy = b.y - a.y;
			var len = Math.sqrt( dx * dx + dy * dy );
			if (len > 1e-6) {
				var m = new Point( (a.x + b.x) / 2, (a.y + b.y) / 2 );
				var n = new Point( -dy / len * 0.8, dx / len * 0.8 );
				var wp = model.isWaterPoint( m.add( n ) ), wm = model.isWaterPoint( m.subtract( n ) );
				if (wp && !wm) votes++;
				else if (wm && !wp) votes--;
			}
			i += step;
		}
		return votes > 0 ? 1 : (votes < 0 ? -1 : 0);
	}

	static inline function hash( x:Float, y:Float ):Float {
		var h = Math.sin( x * 12.9898 + y * 78.233 ) * 43758.5453;
		return h - Math.floor( h );
	}

	// Broken, wavy foam line along a shore line
	static function drawFoam( g:Graphics, l:Array<Point>, seedOff:Float, dashMin:Float, gapMax:Float ) {
		var i = 0;
		var k = 0;
		while (i < l.length - 1) {
			var r = hash( l[i].x + seedOff, l[i].y - seedOff );
			var dashPts = Std.int( 2 + r * dashMin );
			var gap = Std.int( 1 + hash( l[i].y + k, l[i].x + seedOff ) * gapMax );
			g.moveTo( l[i].x, l[i].y );
			var j = i + 1;
			while (j <= Math.min( l.length - 1, i + dashPts )) {
				g.lineTo( l[j].x, l[j].y );
				j++;
			}
			i = j + gap;
			k++;
		}
	}

	// The painted water: a clipped sprite of textured deep water, shallows banded toward every
	// shore, foam lines, wave marks on open sea, and a current down the river
	private function buildWater( model:Model ):Sprite {
		var sprite = new Sprite();
		var water = (model.waterbody != null ? model.waterbody : []).concat( model.riverbed != null ? model.riverbed : [] );
		if (water.length == 0) return sprite;

		var mask = new Shape();
		mask.graphics.beginFill( 0 );
		for (w in water) mask.graphics.drawPolygon( w.shape );
		mask.graphics.endFill();

		var art = new Shape();
		var g = art.graphics;

		// Deep water everywhere, textured
		var m = new openfl.geom.Matrix();
		m.scale( 1 / 7, 1 / 7 );
		m.rotate( 0.35 );
		g.beginBitmapFill( getWaterTile(), m, true, true );
		for (w in water) g.drawPolygon( w.shape );
		g.endFill();
		for (w in water) HDView.poly( w.shape, HDView.WATER );

		var sea = model.coastline != null ? model.coastline.map( function( l ) return smoothLine( l, 2 ) ) : [];
		var banks = model.riverBanks != null ? model.riverBanks.map( function( l ) return smoothLine( l, 2 ) ) : [];

		// River: a deeper channel with turquoise margins
		if (model.riverbed != null && model.riverbed.length > 0) {
			brush.noStroke( g );
			g.beginFill( RIVER_DEEP, 0.55 );
			for (w in model.riverbed) g.drawPolygon( w.shape );
			g.endFill();
		}
		var rw = model.riverWidth;
		// Many soft bands, so the shallows fade smoothly instead of in stripes
		var ramp = [SEA_MID, SEA_TEAL, SEA_TURQ, SEA_SHALLOW];
		inline function rampColor( t:Float ):Int {
			var x = Math.min( 0.999, Math.max( 0, t ) ) * (ramp.length - 1);
			var i = Std.int( x );
			return blendColor( ramp[i], ramp[i + 1], x - i );
		}
		var nr = 10;
		for (k in 0...nr) {
			var t = k / (nr - 1);
			g.lineStyle( rw * (0.78 * Math.pow( 1 - t, 1.2 ) + 0.06), rampColor( 0.2 + t * 0.8 ), 0.45, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			for (l in banks) g.drawPolyline( l );
		}
		g.lineStyle( rw * 0.06, RIVER_BANK, 0.85, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		for (l in banks) g.drawPolyline( l );

		var ns = 18;
		for (k in 0...ns) {
			var t = k / (ns - 1);
			g.lineStyle( 52 * Math.pow( 1 - t, 1.35 ) + 3.0, rampColor( t ), k == 0 ? 0.35 : 0.42, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			for (l in sea) g.drawPolyline( l );
		}
		g.lineStyle( 2.4, BEACH, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		for (l in sea) g.drawPolyline( l );

		// Foam: broken wavy lines just off the beach and on the shallows' edge
		for (l in sea) {
			var side = waterSide( l, model );
			if (side == 0) continue;
			var fine = smoothLine( l, 1 );
			g.lineStyle( 0.45, FOAM, 0.95, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			drawFoam( g, offsetLine( fine, 1.9, side ), 0, 10, 3 );
			g.lineStyle( 0.35, FOAM, 0.7, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			drawFoam( g, offsetLine( fine, 3.6, side ), 3.1, 7, 6 );
			g.lineStyle( 0.3, FOAM, 0.45, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			drawFoam( g, offsetLine( fine, 6.4, side ), 7.7, 5, 9 );
		}
		for (l in banks) {
			var side = waterSide( l, model );
			if (side == 0) continue;
			g.lineStyle( 0.3, FOAM, 0.6, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			drawFoam( g, offsetLine( smoothLine( l, 1 ), rw * 0.13, side ), 1.3, 6, 5 );
		}
		// River current: pale streaks down the middle
		if (model.river != null && model.river.length >= 2) {
			g.lineStyle( 0.3, FOAM, 0.35, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			var mid = smoothLine( model.river, 3 );
			drawFoam( g, offsetLine( mid, rw * 0.12, 1 ), 2.2, 4, 6 );
			drawFoam( g, offsetLine( mid, rw * 0.12, -1 ), 5.4, 4, 6 );
		}

		// Wave marks on open sea: small crescents, away from the shore
		if (model.waterbody != null && model.waterbody.length > 0 && sea.length > 0) {
			var shorePts:Array<Point> = [];
			for (l in sea) for (p in l) shorePts.push( p );
			var minX = 1e9, minY = 1e9, maxX = -1e9, maxY = -1e9;
			for (w in model.waterbody) for (p in w.shape) {
				if (p.x < minX) minX = p.x; if (p.y < minY) minY = p.y;
				if (p.x > maxX) maxX = p.x; if (p.y > maxY) maxY = p.y;
			}
			var cell = 9.0;
			var gy = minY;
			while (gy < maxY) {
				var gx = minX;
				while (gx < maxX) {
					var h1 = hash( gx, gy ), h2 = hash( gy + 3.7, gx - 1.3 );
					var p = new Point( gx + h1 * cell, gy + h2 * cell );
					gx += cell;
					if (hash( p.x, p.y ) < 0.5 || !model.isWaterPoint( p )) continue;
					var dmin = 1e9;
					for (q in shorePts) {
						var dd = Point.distance( p, q );
						if (dd < dmin) dmin = dd;
					}
					if (dmin < 14) continue;
					var len = 1.4 + h1 * 1.6;
					var tilt = (h2 - 0.5) * 0.35;
					var ux = Math.cos( tilt ), uy = Math.sin( tilt );
					g.lineStyle( 0.35, FOAM, 0.35 + h2 * 0.35, false, null, CapsStyle.ROUND, JointStyle.ROUND );
					g.moveTo( p.x - ux * len, p.y - uy * len );
					g.curveTo( p.x + uy * len * 0.5, p.y - ux * len * 0.5, p.x + ux * len, p.y + uy * len );
					if (h1 > 0.55) {
						g.moveTo( p.x - ux * len * 0.6 + uy * 0.9, p.y - uy * len * 0.6 + 0.9 );
						g.curveTo( p.x + uy * len * 0.2 + uy * 0.9, p.y - ux * len * 0.2 + 0.9, p.x + ux * len * 0.5 + uy * 0.9, p.y + uy * len * 0.5 + 0.9 );
					}
				}
				gy += cell;
			}
		}
		g.lineStyle();

		sprite.addChild( art );
		sprite.addChild( mask );
		art.mask = mask;
		return sprite;
	}

	public static function isWaterPoint( pt:Point, model:Model ):Bool
		return model != null && model.isWaterPoint( pt );

	public static function computeMooredShips( model:Model ):Array<com.watabou.towngenerator.building.Model.Ship>
		return model != null && model.ships != null ? model.ships : [];

	// A hull outline from its kind's half-breadth along the length (t from -1 stern to 1 bow)
	static function hullOutline( kind:String, len:Float, wid:Float, inset:Float=1.0 ):Array<Point> {
		function half( t:Float ):Float {
			var bow = Math.max( 0, t ), stern = Math.max( 0, -t );
			return switch (kind) {
				// lapstrake rowboat: pointed both ends, fullest just aft of middle
				case "rowboat": Math.pow( Math.max( 0, 1 - Math.pow( Math.abs( t + 0.08 ), 2.0 ) ), 0.75 );
				// fishing boat: fine bow, square transom
				case "fishing": t >= 0 ? Math.pow( Math.max( 0, 1 - bow * bow ), 0.62 ) : 1 - 0.38 * Math.pow( stern, 2.4 );
				// river barge: long and blunt
				case "barge": Math.pow( Math.max( 0, 1 - Math.pow( Math.abs( t ), 5.0 ) ), 0.3 );
				// cog: deep round belly, bluff bow, round stern
				default: t >= 0 ? Math.pow( Math.max( 0, 1 - bow * bow ), 0.42 ) : Math.pow( Math.max( 0, 1 - Math.pow( stern, 2.6 ) ), 0.38 );
			}
		}
		var pts:Array<Point> = [];
		var n = 14;
		for (i in 0...n + 1) {
			var t = -1 + 2 * i / n;
			pts.push( new Point( t * len / 2 * inset, half( t ) * wid / 2 * inset ) );
		}
		for (i in 0...n + 1) {
			var t = 1 - 2 * i / n;
			pts.push( new Point( t * len / 2 * inset, -half( t ) * wid / 2 * inset ) );
		}
		return pts;
	}

	private function drawMooredShips( g:Graphics, model:Model, hasSea:Bool, hasRiver:Bool ):Void {
		var ships = computeMooredShips( model );
		// a few paints of wood and tar, and sail cloths, chosen per boat
		var woods = [0x8a6440, 0x6e4c30, 0x9c7a52, 0x4a3a2c, 0x7d6a55];
		var trims = [0xa64635, 0x3f5f7a, 0xd8c79c, 0x5b6e3c, 0x2e2a26];
		var cloths = [0xeee4c8, 0xe3d2a8, 0xd9b48a, 0xf2ece0];
		for (sh in ships) {
			var u = new Point( Math.cos( sh.ang ), Math.sin( sh.ang ) );
			var nn = new Point( -u.y, u.x );
			inline function at( x:Float, y:Float ):Point
				return new Point( sh.p.x + u.x * x + nn.x * y, sh.p.y + u.y * x + nn.y * y );
			inline function poly( pts:Array<Point>, ox:Float=0, oy:Float=0 ) {
				for (i in 0...pts.length) {
					var q = at( pts[i].x, pts[i].y );
					if (i == 0) g.moveTo( q.x + ox, q.y + oy ) else g.lineTo( q.x + ox, q.y + oy );
				}
			}
			var wood = woods[sh.look % woods.length];
			var trim = trims[Std.int( sh.look / 5 ) % trims.length];
			var cloth = cloths[Std.int( sh.look / 25 ) % cloths.length];
			var L = sh.len, W = sh.wid;
			var outer = hullOutline( sh.kind, L, W );
			var deck = hullOutline( sh.kind, L, W, 0.8 );

			// shadow on the water, then a pale wake line at the stern for boats under way
			brush.noStroke( g );
			g.beginFill( 0x0a2030, 0.25 );
			poly( outer, 0.35, 0.35 );
			g.endFill();
			if (sh.sailing) {
				g.lineStyle( Brush.THIN_STROKE * 1.2, 0xffffff, 0.35 );
				var w0 = at( -L * 0.5, 0 );
				var w1 = at( -L * 1.3, W * 0.35 ), w2 = at( -L * 1.3, -W * 0.35 );
				g.moveTo( w1.x, w1.y ); g.lineTo( w0.x, w0.y ); g.lineTo( w2.x, w2.y );
				g.lineStyle();
			}

			// hull with a painted sheer strake, and the deck or bilge inside it
			g.lineStyle( Brush.THIN_STROKE * 0.9, palette.dark );
			g.beginFill( trim );
			poly( outer );
			g.endFill();
			g.lineStyle( Brush.THIN_STROKE * 0.5, palette.dark, 0.7 );
			g.beginFill( wood );
			poly( deck );
			g.endFill();
			// a high curved side round a sunken deck
			var rail = [for (q in outer) at( q.x, q.y )];
			HDView.bevel( rail, HDView.TIMBER, 0.7, 1.7 );
			HDView.poly( [for (q in deck) at( q.x, q.y )], HDView.TIMBER, 0.6 );
			HDView.line( [at( -L * 0.2, W * 0.36 ), at( -L * 0.2, -W * 0.36 )], W * 0.12, HDView.TIMBER, 1.2 );
			HDView.line( [at( L * 0.15, W * 0.36 ), at( L * 0.15, -W * 0.36 )], W * 0.12, HDView.TIMBER, 1.2 );
			if (sh.kind != "rowboat") {
				var mast = at( L * 0.1, 0 );
				HDView.dome( mast.x, mast.y, W * 0.14, HDView.TIMBER, 4, 7 );
				var bale = at( -L * 0.25, 0 );
				HDView.dome( bale.x, bale.y, W * 0.25, HDView.PLAIN, 0.8, 1.8 );
			}
			// planking along the length
			g.lineStyle( Brush.THIN_STROKE * 0.4, palette.dark, 0.35 );
			for (k in [-0.18, 0.18]) {
				var q0 = at( -L * 0.34, W * k ), q1 = at( L * 0.3, W * k );
				g.moveTo( q0.x, q0.y ); g.lineTo( q1.x, q1.y );
			}
			g.lineStyle();

			switch (sh.kind) {
				case "rowboat":
					// thwarts and a pair of oars shipped along the gunwales or out to the sides
					g.lineStyle( Brush.THIN_STROKE * 0.8, blendColor( wood, 0xffffff, 0.35 ) );
					for (x in [-0.2, 0.15]) {
						var a0 = at( L * x, W * 0.36 ), a1 = at( L * x, -W * 0.36 );
						g.moveTo( a0.x, a0.y ); g.lineTo( a1.x, a1.y );
					}
					g.lineStyle( Brush.THIN_STROKE * 0.7, 0x5a4632 );
					var out = sh.look % 2 == 0;
					for (sd in [-1, 1]) {
						var o0 = at( -L * 0.02, sd * W * 0.45 );
						var o1 = out ? at( -L * 0.3, sd * W * 1.35 ) : at( -L * 0.42, sd * W * 0.42 );
						g.moveTo( o0.x, o0.y ); g.lineTo( o1.x, o1.y );
					}
					g.lineStyle();
				case "fishing":
					// a stepped mast with its furled sail, and the net heaped in the stern
					g.lineStyle( Brush.THIN_STROKE * 1.4, cloth );
					var s0 = at( L * 0.12, -W * 0.05 ), s1 = at( -L * 0.3, W * 0.05 );
					g.moveTo( s0.x, s0.y ); g.lineTo( s1.x, s1.y );
					g.lineStyle( Brush.THIN_STROKE * 0.5, palette.dark, 0.6 );
					g.beginFill( 0x6d7a6a, 0.85 );
					var nc = at( -L * 0.3, 0 );
					g.drawCircle( nc.x, nc.y, W * 0.22 );
					g.endFill();
					g.lineStyle();
					brush.setFill( g, palette.dark );
					var mc = at( L * 0.12, 0 );
					g.drawCircle( mc.x, mc.y, W * 0.09 );
					g.endFill();
				case "barge":
					// cargo of crates and barrels, a tarpaulin, and the steering sweep
					brush.setColor( g, blendColor( wood, 0xd8c79c, 0.45 ), palette.dark, Brush.THIN_STROKE * 0.5 );
					var crates = 2 + sh.look % 2;
					for (k in 0...crates) {
						var cx = -L * 0.25 + k * L * 0.22;
						var q = at( cx, 0 );
						var bx = new com.watabou.geom.Polygon( [at( cx - L * 0.08, -W * 0.25 ), at( cx + L * 0.08, -W * 0.25 ), at( cx + L * 0.08, W * 0.25 ), at( cx - L * 0.08, W * 0.25 )] );
						g.drawPolygon( bx );
					}
					g.endFill();
					brush.setColor( g, 0x8a7a5c, palette.dark, Brush.THIN_STROKE * 0.5 );
					var bq = at( L * 0.3, 0 );
					g.drawCircle( bq.x, bq.y, W * 0.16 );
					g.endFill();
					g.lineStyle( Brush.THIN_STROKE * 0.9, 0x4a3a2c );
					var r0 = at( -L * 0.46, 0 ), r1 = at( -L * 0.72, W * 0.12 );
					g.moveTo( r0.x, r0.y ); g.lineTo( r1.x, r1.y );
					g.lineStyle();
				default:
					// cog: raised castles fore and aft, a single mast with its square sail
					brush.setColor( g, blendColor( wood, 0xffffff, 0.18 ), palette.dark, Brush.THIN_STROKE * 0.6 );
					g.drawPolygon( new com.watabou.geom.Polygon( [at( -L * 0.44, -W * 0.3 ), at( -L * 0.24, -W * 0.36 ), at( -L * 0.24, W * 0.36 ), at( -L * 0.44, W * 0.3 )] ) );
					g.drawPolygon( new com.watabou.geom.Polygon( [at( L * 0.3, -W * 0.22 ), at( L * 0.42, -W * 0.12 ), at( L * 0.42, W * 0.12 ), at( L * 0.3, W * 0.22 )] ) );
					g.endFill();
					if (sh.sailing) {
						// the sail spread across the beam, bellied forward, with a stripe
						var bel = L * 0.12;
						g.lineStyle( Brush.THIN_STROKE * 0.7, palette.dark, 0.8 );
						g.beginFill( cloth );
						var p0 = at( L * 0.02, -W * 0.95 ), p1 = at( L * 0.02, W * 0.95 );
						var pc = at( L * 0.02 + bel, 0 );
						var pb = at( L * 0.02 - L * 0.06, 0 );
						g.moveTo( p0.x, p0.y );
						g.curveTo( pc.x, pc.y, p1.x, p1.y );
						g.curveTo( pb.x, pb.y, p0.x, p0.y );
						g.endFill();
						g.lineStyle( Brush.THIN_STROKE * 0.9, trim, 0.9 );
						var t0 = at( L * 0.06, -W * 0.7 ), t1 = at( L * 0.06, W * 0.7 ), tc = at( L * 0.1 + bel * 0.6, 0 );
						g.moveTo( t0.x, t0.y ); g.curveTo( tc.x, tc.y, t1.x, t1.y );
						g.lineStyle();
					} else {
						// sail furled on its yard
						g.lineStyle( Brush.THIN_STROKE * 1.6, cloth );
						var y0 = at( L * 0.02, -W * 0.7 ), y1 = at( L * 0.02, W * 0.7 );
						g.moveTo( y0.x, y0.y ); g.lineTo( y1.x, y1.y );
						g.lineStyle();
					}
					brush.setFill( g, palette.dark );
					var mc = at( L * 0.02, 0 );
					g.drawCircle( mc.x, mc.y, W * 0.08 );
					g.endFill();
			}
		}
	}

	private function drawBridge( g:Graphics, bridge:Bridge ):Void {
		var path = (bridge.path != null && bridge.path.length >= 2) ? bridge.path : [bridge.start, bridge.end];
		var nPts = path.length;
		var len = Point.distance( bridge.start, bridge.end );
		if (len < 0.001) return;

		var halfW = bridge.width * 0.5;
		var parapetW = bridge.style == WoodenTimber ? Brush.NORMAL_STROKE * 0.95 : Brush.NORMAL_STROKE * 1.6;

		// Compute per-vertex tangents & normals along the curved centerline
		var tangents:Array<Point> = [];
		var normals:Array<Point> = [];
		for (i in 0...nPts) {
			var prev = path[i > 0 ? i - 1 : 0];
			var next = path[i < nPts - 1 ? i + 1 : nPts - 1];
			var t = next.subtract( prev );
			if (t.length < 0.001) t = new Point( 1, 0 ) else t.normalize( 1 );
			tangents.push( t );
			normals.push( new Point( -t.y, t.x ) );
		}

		// Align end normals with local riverbank contour so bridge ends sit flush with banks
		function bankAlignedNormal( fallbackN:Point, bankDir:Point ):Point {
			if (bankDir == null || bankDir.length < 0.001) return fallbackN;
			var bn = bankDir.clone();
			bn.normalize( 1 );
			if (bn.x * fallbackN.x + bn.y * fallbackN.y < 0)
				bn.scaleEq( -1 );
			var blended = new Point( fallbackN.x * 0.3 + bn.x * 0.7, fallbackN.y * 0.3 + bn.y * 0.7 );
			if (blended.length > 0.001) blended.normalize( 1 );
			return blended;
		}
		var startN = bankAlignedNormal( normals[0], bridge.startBankDir );
		var endN = bankAlignedNormal( normals[nPts - 1], bridge.endBankDir );
		normals[0] = startN;
		normals[nPts - 1] = endN;

		// Build ribbon edges
		var leftEdge:Array<Point> = [];
		var rightEdge:Array<Point> = [];
		for (i in 0...nPts) {
			leftEdge.push( path[i].add( normals[i].scale( halfW ) ) );
			rightEdge.push( path[i].subtract( normals[i].scale( halfW ) ) );
		}

		// Closed ribbon polygon (left forward, right backward)
		var ribbon = new Polygon( leftEdge.concat( [for (i in 0...nPts) rightEdge[nPts - 1 - i]] ) );

		// 1. Subtle water shadow beneath bridge
		brush.noStroke( g );
		brush.setFill( g, palette.dark, 0.18 );
		drawOffsetPolygon( g, ribbon, new Point( 0.6, 0.6 ) );
		g.endFill();

		// 2. Style-specific piers / abutments beneath the deck
		if (bridge.style == WoodenTimber) {
			// Timber pilings at corners & mid-span edges
			brush.noStroke( g );
			brush.setFill( g, palette.dark );
			for (i in 0...nPts) {
				if (i == 0 || i == nPts - 1 || i % 2 == 0) {
					var rPost = (i == 0 || i == nPts - 1) ? 0.42 : 0.32;
					g.drawCircle( leftEdge[i].x, leftEdge[i].y, rPost );
					g.drawCircle( rightEdge[i].x, rightEdge[i].y, rPost );
				}
			}
			g.endFill();
		} else {
			// Bank-aligned flared stone abutments at both ends
			brush.noStroke( g );
			brush.setFill( g, palette.dark );
			var abutLen = 1.05;
			var abutExtra = parapetW + 0.55;
			for (idx in [0, nPts - 1]) {
				var pt = path[idx];
				var dirSign = idx == 0 ? 1.0 : -1.0;
				var uEnd = tangents[idx];
				var nEnd = normals[idx];
				var p0 = pt.add( uEnd.scale( dirSign * -0.35 ) ).add( nEnd.scale( halfW + abutExtra ) );
				var p1 = pt.add( uEnd.scale( dirSign * abutLen ) ).add( nEnd.scale( halfW + parapetW ) );
				var p2 = pt.add( uEnd.scale( dirSign * abutLen ) ).subtract( nEnd.scale( halfW + parapetW ) );
				var p3 = pt.add( uEnd.scale( dirSign * -0.35 ) ).subtract( nEnd.scale( halfW + abutExtra ) );
				g.moveToPoint( p0 );
				g.lineToPoint( p1 );
				g.lineToPoint( p2 );
				g.lineToPoint( p3 );
				g.lineToPoint( p0 );
			}
			g.endFill();

			// Pointed stone cutwater piers for wide MarketBridge
			if (bridge.style == MarketBridge) {
				var pierIndices = nPts >= 9 ? [3, 5] : [Std.int( nPts / 2 )];
				brush.noStroke( g );
				brush.setFill( g, palette.dark );
				for (pi in pierIndices) {
					var pc = path[pi];
					var pu = tangents[pi];
					var pn = normals[pi];
					var jut = halfW + 1.45;
					var pw = 0.7;
					var cutwater = new Polygon( [
						pc.add( pn.scale( jut ) ),
						pc.add( pu.scale( pw ) ).add( pn.scale( halfW ) ),
						pc.add( pu.scale( pw ) ).subtract( pn.scale( halfW ) ),
						pc.subtract( pn.scale( jut ) ),
						pc.subtract( pu.scale( pw ) ).subtract( pn.scale( halfW ) ),
						pc.subtract( pu.scale( pw ) ).add( pn.scale( halfW ) )
					] );
					g.drawPolygon( cutwater );
					HDView.bevel( [for (v in cutwater) v], HDView.STONE, 1, 2 );
				}
				g.endFill();
			}
		}

		// 3. Curved deck fill & parapet walls
		brush.noStroke( g );
		brush.setFill( g, palette.bridge );
		g.drawPolygon( ribbon );
		g.endFill();
		var span = bridge.style == WoodenTimber ? HDView.TIMBER : HDView.STONE;
		HDView.poly( [for (v in ribbon) v], bridge.style == WoodenTimber ? HDView.TIMBER : HDView.COBBLE, 2.2 );
		HDView.line( leftEdge, parapetW, span, 3.2 );
		HDView.line( rightEdge, parapetW, span, 3.2 );

		g.lineStyle( parapetW, palette.dark, 1, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		g.drawPolyline( leftEdge );
		g.drawPolyline( rightEdge );

		// 4. Central roadway highlight
		var roadW = bridge.style == MarketBridge ? bridge.width * 0.28 : bridge.width * 0.52;
		g.lineStyle( roadW, palette.paper, 0.58, false, null, CapsStyle.NONE, JointStyle.ROUND );
		g.drawPolyline( path );

		// 5. Arch ribs (stone) or closely spaced planks (wooden)
		if (bridge.style == WoodenTimber) {
			g.lineStyle( Brush.THIN_STROKE * 0.75, palette.dark, 0.45, false, null, CapsStyle.NONE );
			for (i in 0...nPts - 1) {
				var a = path[i];
				var b = path[i + 1];
				var na = normals[i];
				var nb = normals[i + 1];
				for (sub in [0.33, 0.67]) {
					var c = new Point( a.x + (b.x - a.x) * sub, a.y + (b.y - a.y) * sub );
					var nc = new Point( na.x + (nb.x - na.x) * sub, na.y + (nb.y - na.y) * sub );
					nc.normalize( halfW * 0.92 );
					g.moveToPoint( c.add( nc ) );
					g.lineToPoint( c.subtract( nc ) );
				}
			}
		} else {
			g.lineStyle( Brush.THIN_STROKE * 0.85, palette.dark, 0.42, false, null, CapsStyle.NONE );
			for (i in 1...nPts - 1) {
				if (bridge.style == MarketBridge && (i == 1 || i == nPts - 2)) continue;
				if (i % 2 == 1) {
					g.moveToPoint( leftEdge[i] );
					g.lineToPoint( rightEdge[i] );
				}
			}
		}

		// 6. Old London Bridge style shops along both sides of MarketBridge
		if (bridge.style == MarketBridge) {
			var shopDepth = Math.max( 0.85, bridge.width * 0.27 );
			var shopWidth = Math.max( 1.0, len / 6.2 );
			var shops:Array<Polygon> = [];
			var shopRidges:Array<{a:Point, b:Point}> = [];

			for (i in 1...nPts - 1) {
				if (i % 2 == 0 && nPts >= 9) continue;
				var pc = path[i];
				var pu = tangents[i];
				var pn = normals[i];
				var ang = Math.atan2( pu.y, pu.x );
				var latOff = halfW - shopDepth * 0.5 - 0.12;

				for (side in [-1.0, 1.0]) {
					var sPos = pc.add( pn.scale( side * latOff ) );
					var shop = Polygon.rect( shopWidth, shopDepth );
					shop.rotate( ang );
					shop.offset( sPos );
					shops.push( shop );
					shopRidges.push( {
						a: sPos.subtract( pu.scale( shopWidth * 0.35 ) ),
						b: sPos.add( pu.scale( shopWidth * 0.35 ) )
					} );
				}
			}

			brush.setShadow( g, 0.18 );
			for (s in shops)
				drawOffsetPolygon( g, s, new Point( 0.3, 0.3 ) );
			g.endFill();

			brush.setColor( g, palette.light, palette.dark, Brush.THIN_STROKE );
			for (s in shops)
				g.drawPolygon( s );
			g.endFill();

			brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.85, true, 0.55 );
			for (s in shops) HDView.bevel( [for (v in s) v], HDView.TILE, 4, 6 );
			for (r in shopRidges) {
				g.moveToPoint( r.a );
				g.lineToPoint( r.b );
			}
		}

		// 7. Flanking octagonal stone gatehouse turrets on FortifiedBridge
		if (bridge.style == FortifiedBridge) {
			var turretR = Math.max( 0.75, halfW * 0.52 );
			var turrets:Array<Polygon> = [];
			for (idx in [0, nPts - 1]) {
				var pt = path[idx];
				var nEnd = normals[idx];
				for (side in [-1.0, 1.0]) {
					var tPoly = Polygon.regular( 8, turretR );
					tPoly.offset( pt.add( nEnd.scale( side * (halfW + parapetW * 0.5) ) ) );
					turrets.push( tPoly );
				}
			}
			brush.setColor( g, palette.medium, palette.dark, Brush.NORMAL_STROKE * 1.1 );
			for (tp in turrets) {
				g.drawPolygon( tp );
				HDView.bevel( [for (v in tp) v], HDView.STONE, 7, 9 );
			}
			g.endFill();
		}
	}

	private static function smoothRoad( road:Street ):Array<Point> {
		if (road.length < 3) return road;
		var pts:Array<Point> = [road[0]];
		for (i in 0...road.length - 1) {
			var a = road[i];
			var b = road[i + 1];
			if (i > 0)
				pts.push( new Point( a.x + (b.x - a.x) * 0.22, a.y + (b.y - a.y) * 0.22 ) );
			if (i < road.length - 2)
				pts.push( new Point( a.x + (b.x - a.x) * 0.78, a.y + (b.y - a.y) * 0.78 ) );
		}
		pts.push( road[road.length - 1] );
		return pts;
	}

	private function drawRoad( g:Graphics, road:Street ):Void {
		var smoothed = smoothRoad( road );
		var wall = Model.instance != null ? Model.instance.wall : null;
		var dirtFill = blendColor( palette.paper, 0x9b866d, 0.35 );
		var pavedFill = blendColor( palette.paper, 0xe8e1d3, 0.45 );

		for (i in 0...(smoothed.length - 1)) {
			var a = smoothed[i];
			var b = smoothed[i + 1];
			var mid = new Point( (a.x + b.x) * 0.5, (a.y + b.y) * 0.5 );
			var isInner = wall != null && com.watabou.towngenerator.building.Building.pointInPolygon( mid, wall.shape );

			g.lineStyle( Ward.MAIN_STREET + Brush.NORMAL_STROKE, palette.medium, isInner ? 0.85 : 0.45, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.moveToPoint( a );
			g.lineToPoint( b );

			g.lineStyle( Ward.MAIN_STREET - Brush.NORMAL_STROKE, isInner ? pavedFill : dirtFill, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.moveToPoint( a );
			g.lineToPoint( b );
		}
	}

	static inline var HEDGE_DARK		= 0x2a4630;
	static inline var HEDGE_MID			= 0x3f6a40;
	static inline var HEDGE_LIGHT		= 0x7a9a68;
	static inline var STREET_PAVED		= 0xddd2bb;
	static inline var STREET_DIRT		= 0xcbb994;
	static inline var CURB				= 0x7d6f5a;
	static inline var BLOCK_GROUND		= 0xb3a58a;
	static inline var BLOCK_GROUND_POOR	= 0xa69676;

	// A polygon with its corners rounded off by up to r
	private function drawRoundedPolygon( g:Graphics, p:Polygon, r:Float ):Void {
		var n = p.length;
		if (n < 3) return;
		inline function cornerPt( i:Int, toward:Int ):Point {
			var a = p[i], b = p[toward];
			var d = Point.distance( a, b );
			var t = d > 0 ? Math.min( r, d * 0.4 ) / d : 0;
			return new Point( a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t );
		}
		var start = cornerPt( 0, 1 );
		g.moveTo( start.x, start.y );
		for (k in 1...(n + 1)) {
			var i = k % n;
			var inPt = cornerPt( i, (i + n - 1) % n );
			var outPt = cornerPt( i, (i + 1) % n );
			g.lineTo( inPt.x, inPt.y );
			g.curveTo( p[i].x, p[i].y, outPt.x, outPt.y );
		}
		g.lineTo( start.x, start.y );
	}

	private function drawSmoothClosedCurve( g:Graphics, p:Polygon, ?off:Point ):Void {
		var len = p.length;
		if (len < 3) return;
		var ox = off != null ? off.x : 0.0;
		var oy = off != null ? off.y : 0.0;

		var last = p[len - 1];
		var first = p[0];
		g.moveTo( (last.x + first.x) * 0.5 + ox, (last.y + first.y) * 0.5 + oy );
		for (i in 0...len) {
			var curr = p[i];
			var next = p[(i + 1) % len];
			g.curveTo(
				curr.x + ox, curr.y + oy,
				(curr.x + next.x) * 0.5 + ox, (curr.y + next.y) * 0.5 + oy
			);
		}
	}

	private function drawWall( g:Graphics, wall:CurtainWall, large:Bool ):Void {
		var outerW = Brush.THICK_STROKE * 1.15;
		var walkW = Brush.THICK_STROKE * 0.52;
		HDView.line( [for (v in wall.shape) v], outerW, HDView.STONE, 7, true );

		// 1. Directional wall drop shadow
		g.lineStyle( outerW, palette.dark, 0.25, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		drawOffsetPolygon( g, wall.shape, new Point( 0.8, 0.8 ) );

		// 2. Outer thick dark parapet border
		g.lineStyle( outerW, palette.dark, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		g.drawPolygon( wall.shape );

		// 3. Inner stone wall-walk + subtle inner parapet line
		g.lineStyle( walkW, palette.light, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		g.drawPolygon( wall.shape );
		g.lineStyle( Brush.THIN_STROKE * 0.6, palette.dark, 0.35, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		g.drawPolygon( wall.shape );

		// River water-gates where wall crosses river
		drawWaterGates( g, wall, Model.instance, 1.0 );

		for (gate in wall.gates)
			drawGate( g, wall, gate, large );

		for (t in wall.towers) {
			var isCorner = wall.shape.contains( t );
			var r = Brush.THICK_STROKE * (large ? (isCorner ? 1.5 : 1.2) : (isCorner ? 1.15 : 0.92));
			drawTower( g, t, r, palette.medium, 1.0, isCorner );
		}
	}

	private function drawInnerWall( g:Graphics, wall:CurtainWall ):Void {
		var outerW = Brush.THICK_STROKE * 0.78 * 1.15;
		for (i in 0...wall.shape.length)
			if (wall.segments[i]) HDView.line( [wall.shape[i], wall.shape[(i + 1) % wall.shape.length]], outerW, HDView.STONE, 5 );
		var walkW = Brush.THICK_STROKE * 0.78 * 0.52;

		inline function drawActiveSegments( offX:Float, offY:Float ) {
			var len = wall.shape.length;
			for (i in 0...len) {
				if (wall.segments[i]) {
					var a = wall.shape[i];
					var b = wall.shape[(i + 1) % len];
					g.moveTo( a.x + offX, a.y + offY );
					g.lineTo( b.x + offX, b.y + offY );
				}
			}
		}

		// 1. Drop shadow
		g.lineStyle( outerW, palette.dark, 0.22, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		drawActiveSegments( 0.65, 0.65 );

		// 2. Outer dark parapet border (0.78x outer wall)
		g.lineStyle( outerW, palette.dark, 0.92, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		drawActiveSegments( 0, 0 );

		// 3. Inner stone wall-walk
		g.lineStyle( walkW, palette.light, 0.92, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		drawActiveSegments( 0, 0 );

		// River water-gates on inner wall
		drawWaterGates( g, wall, Model.instance, 0.78 );

		// Twin-towered gatehouses along inner wall
		for (gate in wall.gates) {
			var tR = com.watabou.towngenerator.building.TownAudit.gatehouseR( "inner" );
			// the model's gatehouse towers, set wide enough for the street to pass between them
			var gt = com.watabou.towngenerator.building.TownAudit.gatehouseTowers( Model.instance, wall, gate, tR );
			var p1 = gt[0] != null ? gt[0] : gate;
			var p2 = gt[1] != null ? gt[1] : gate;

			g.lineStyle( Brush.THICK_STROKE * 0.85, palette.dark, 0.92, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.moveToPoint( p1 );
			g.lineToPoint( gate );
			g.lineToPoint( p2 );
			g.lineStyle( Brush.THICK_STROKE * 0.35, palette.medium, 0.92, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.moveToPoint( p1 );
			g.lineToPoint( gate );
			g.lineToPoint( p2 );

			if (gt[0] != null) drawTower( g, p1, tR, palette.light, 0.92, true );
			if (gt[1] != null) drawTower( g, p2, tR, palette.light, 0.92, true );
		}

		for (t in wall.towers) {
			var isCorner = wall.shape.contains( t );
			drawTower( g, t, Brush.THICK_STROKE * 0.78 * (isCorner ? 1.25 : 1.0), palette.light, 0.92, isCorner );
		}
	}

	// River gates are wall stretches the model found spanning the river; towers stand on the banks
	public static function computeWaterGates( wall:CurtainWall, model:Model ):Array<{hit:Point, t1:Point, t2:Point, rDir:Point, rPerp:Point, halfRiv:Float, tower1:Bool, tower2:Bool}> {
		var gates:Array<{hit:Point, t1:Point, t2:Point, rDir:Point, rPerp:Point, halfRiv:Float, tower1:Bool, tower2:Bool}> = [];
		if (wall == null || model == null || model.waterGates == null) return gates;
		for (wg in model.waterGates) {
			if (wg.wall != wall || !wg.standing) continue;
			var rPerp = wg.b.subtract( wg.a );
			var half = rPerp.length / 2;
			if (half < 1e-4) continue;
			rPerp.normalize( 1.0 );
			gates.push( {hit: GeomUtils.interpolate( wg.a, wg.b, 0.5 ), t1: wg.a, t2: wg.b,
				rDir: new Point( -rPerp.y, rPerp.x ), rPerp: rPerp, halfRiv: half, tower1: wg.towerA, tower2: wg.towerB} );
		}
		return gates;
	}

	private function drawWaterGates( g:Graphics, wall:CurtainWall, model:Model, wallScale:Float ):Void {
		var wGates = computeWaterGates( wall, model );
		var towerR = Brush.THICK_STROKE * wallScale * 1.05;
		for (wg in wGates) {
			// Arched stone span & recessed dark portcullis across the river channel
			g.lineStyle( Brush.THICK_STROKE * wallScale * 0.95, palette.dark, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.moveToPoint( wg.t1 );
			g.lineToPoint( wg.t2 );
			g.lineStyle( Brush.THICK_STROKE * wallScale * 0.40, palette.light, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.moveToPoint( wg.t1 );
			g.lineToPoint( wg.t2 );
			g.lineStyle( Brush.THIN_STROKE * 1.1, palette.dark, 0.75 );
			g.moveToPoint( wg.hit.add( wg.rDir.scale( 0.45 ) ).add( wg.rPerp.scale( wg.halfRiv * 0.7 ) ) );
			g.lineToPoint( wg.hit.add( wg.rDir.scale( 0.45 ) ).subtract( wg.rPerp.scale( wg.halfRiv * 0.7 ) ) );

			// one tower per bank: where another wall's river gate already has one, it serves both
			if (wg.tower1) drawTower( g, wg.t1, towerR, palette.medium, 1.0, true );
			if (wg.tower2) drawTower( g, wg.t2, towerR, palette.medium, 1.0, true );
		}
	}

	private function drawTower( g:Graphics, p:Point, r:Float, fill:Int, alpha:Float=1.0, crenellated:Bool=true ) {
		HDView.disc( p.x, p.y, r, HDView.STONE, 12 );
		// Directional drop shadow
		brush.noStroke( g );
		g.beginFill( 0x000000, HDView.on ? 0 : 0.22 * alpha );
		g.drawCircle( p.x + 0.55, p.y + 0.55, r );
		g.endFill();

		// Stone drum body with crisp dark masonry ring
		g.lineStyle( Math.max( Brush.NORMAL_STROKE * 1.35, r * 0.28 ), palette.dark, alpha );
		g.beginFill( fill, alpha );
		g.drawCircle( p.x, p.y, r );
		g.endFill();

		// Inner roof cap (slate-blue / crimson / stone) on bastions & corner towers
		if (crenellated && r >= 1.1) {
			var capColor = r >= 1.8 ? blendColor( fill, 0xa64635, 0.42 ) : blendColor( fill, 0x4f6473, 0.42 );
			g.lineStyle( Brush.THIN_STROKE * 0.85, palette.dark, 0.55 * alpha );
			g.beginFill( capColor, alpha );
			g.drawCircle( p.x, p.y, r * 0.58 );
			g.endFill();
		}

		// Central conical roof finial dot
		brush.noStroke( g );
		g.beginFill( palette.dark, alpha );
		g.drawCircle( p.x, p.y, Math.max( 0.25, r * 0.20 ) );
		g.endFill();
	}

	private function drawGate( g:Graphics, cw:CurtainWall, gate:Point, large:Bool ) {
		// Twin flanking round stone gatehouse bastions straddling the road, placed by the model
		// so the streets through the gate pass between them
		var towerR = com.watabou.towngenerator.building.TownAudit.gatehouseR( large ? "castle" : "outer" );
		var gt = com.watabou.towngenerator.building.TownAudit.gatehouseTowers( Model.instance, cw, gate, towerR );
		var p1 = gt[0] != null ? gt[0] : gate;
		var p2 = gt[1] != null ? gt[1] : gate;

		// Stone gatehouse arch/lintel + recessed dark portcullis slot bridging the road
		g.lineStyle( Brush.THICK_STROKE * 1.15, palette.dark, 1, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		g.moveToPoint( p1 );
		g.lineToPoint( gate );
		g.lineToPoint( p2 );

		g.lineStyle( Brush.THICK_STROKE * 0.48, palette.light, 1, false, null, CapsStyle.ROUND, JointStyle.ROUND );
		g.moveToPoint( p1 );
		g.lineToPoint( gate );
		g.lineToPoint( p2 );

		// Recessed dark portcullis/archway mark at gate center
		brush.noStroke( g );
		g.beginFill( palette.dark, 0.92 );
		g.drawCircle( gate.x, gate.y, Brush.THICK_STROKE * 0.42 );
		g.endFill();

		if (gt[0] != null) drawTower( g, p1, towerR, palette.medium, 1.0, true );
		if (gt[1] != null) drawTower( g, p2, towerR, palette.medium, 1.0, true );
	}

	private function drawBuilding( g:Graphics, blocks:Array<Polygon>, fill:Int, line:Int, thickness:Float ):Void {
		// Drop shadow beneath civic/castle keep
		brush.setShadow( g, 0.20 );
		for (block in blocks)
			drawOffsetPolygon( g, block, new Point( 0.65, 0.65 ) );
		g.endFill();

		// Subtle crimson/slate accent on major civic/castle/cathedral roofs
		var roofColor = thickness > Brush.NORMAL_STROKE * 1.2 ?
			blendColor( fill, 0x4f6473, 0.34 ) :	// slate-blue castle keep
			blendColor( fill, 0xa64635, 0.30 );		// crimson/terracotta cathedral roof

		brush.setStroke( g, line, thickness * 2, false );
		for (block in blocks) {
			g.drawPolygon( block );
		}

		brush.noStroke( g );
		for (block in blocks) {
			brush.setFill( g, roofColor );
			g.drawPolygon( block );
			g.endFill();
		}

		// Pitched roofs: rectangles get a hipped roof along their long axis, round and many-sided
		// parts a cone; every face is lit or shaded by the north-west sun
		for (block in blocks) drawRoofFacets( g, block, roofColor, line );
	}

	private function drawRoofFacets( g:Graphics, block:Polygon, roofColor:Int, line:Int, ?id:Int, eave:Float=4.5, ridge:Float=8 ):Void {
		var n = block.length;
		if (n < 3 || Math.abs( block.square ) < 0.8) return;
		var sun = new Point( -0.707, -0.707 );
		var lit = HDView.on ? roofColor : blendColor( roofColor, 0xfff5e4, 0.26 );
		var dark = HDView.on ? roofColor : blendColor( roofColor, palette.dark, 0.26 );
		var c = block.centroid;
		// ridge: for a rectangle, along the long axis, short of the ends by half the width
		var ra = c, rb = c;
		if (n == 4) {
			var e0 = Point.distance( block[0], block[1] ), e1 = Point.distance( block[1], block[2] );
			var long0 = e0 >= e1;
			var a = long0 ? GeomUtils.interpolate( block[1], block[2], 0.5 ) : GeomUtils.interpolate( block[0], block[1], 0.5 );
			var b = long0 ? GeomUtils.interpolate( block[3], block[0], 0.5 ) : GeomUtils.interpolate( block[2], block[3], 0.5 );
			var w = Math.min( e0, e1 ), l = Math.max( e0, e1 );
			var t = l > 0 ? (w / 2) / l : 0.5;
			ra = GeomUtils.interpolate( a, b, Math.min( 0.5, t ) );
			rb = GeomUtils.interpolate( a, b, Math.max( 0.5, 1 - t ) );
		}
		for (i in 0...n) {
			var v0 = block[i], v1 = block[(i + 1) % n];
			// the ridge end nearer this edge
			var m = GeomUtils.interpolate( v0, v1, 0.5 );
			var r0 = Point.distance( v0, ra ) <= Point.distance( v0, rb ) ? ra : rb;
			var r1 = Point.distance( v1, ra ) <= Point.distance( v1, rb ) ? ra : rb;
			var mid = r0 == r1 ? r0 : GeomUtils.interpolate( ra, rb, 0.5 );
			var face = new Point( m.x - mid.x, m.y - mid.y );
			var dot = face.x * sun.x + face.y * sun.y;
			brush.noStroke( g );
			g.beginFill( dot > 0 ? lit : dark, 1.0 );
			g.moveToPoint( v0 ); g.lineToPoint( v1 ); g.lineToPoint( r1 );
			if (r0 != r1) g.lineToPoint( r0 );
			g.lineToPoint( v0 );
			g.endFill();
			HDView.slope( v0, v1, r0, r1, id != null ? id : HDView.roofMaterial( roofColor ), eave, ridge, HDView.fall( v0, v1, mid ) );
		}
		// hips and ridge
		g.lineStyle( Brush.THIN_STROKE * 0.7, line, 0.45 );
		for (i in 0...n) {
			var v = block[i];
			g.moveToPoint( v );
			g.lineToPoint( Point.distance( v, ra ) <= Point.distance( v, rb ) ? ra : rb );
		}
		if (ra != rb) { g.moveToPoint( ra ); g.lineToPoint( rb ); }
		g.lineStyle( Brush.THIN_STROKE, line, 0.85 );
		g.drawPolygon( block );
		g.lineStyle();
	}

	private function drawOffsetPolygon( g:Graphics, p:Polygon, off:Point ):Void {
		var last = p.length - 1;
		g.moveTo( p[last].x + off.x, p[last].y + off.y );
		for (v in p) {
			g.lineTo( v.x + off.x, v.y + off.y );
		}
	}

	private static function blendColor( c1:Int, c2:Int, t:Float ):Int {
		var r1 = (c1 >> 16) & 0xff; var g1 = (c1 >> 8) & 0xff; var b1 = c1 & 0xff;
		var r2 = (c2 >> 16) & 0xff; var g2 = (c2 >> 8) & 0xff; var b2 = c2 & 0xff;
		var r = Std.int( r1 + (r2 - r1) * t );
		var g = Std.int( g1 + (g2 - g1) * t );
		var b = Std.int( b1 + (b2 - b1) * t );
		return (r << 16) | (g << 8) | b;
	}

	private function drawYardDetail( g:Graphics, yd:com.watabou.towngenerator.building.YardDetail ):Void {
		inline function polyColor( role:Int ):Int {
			return switch (role) {
				case 0: palette.light;
				case 1: palette.foliage;
				case 2: palette.water;
				case 3: blendColor( palette.light, 0x7d6245, 0.35 );
				case 4: blendColor( palette.paper, 0xd4a45a, 0.42 );
				default: palette.dark;
			};
		}
		inline function lineColor( role:Int ):Int {
			return switch (role) {
				case 0: palette.dark;
				case 1: palette.medium;
				case 2: palette.foliage;
				default: blendColor( palette.light, 0x7d6245, 0.55 );
			};
		}
		inline function dotColor( role:Int ):Int {
			return switch (role) {
				case 0: palette.dark;
				case 1: palette.foliage;
				case 2: palette.water;
				case 3: blendColor( palette.light, 0x7d6245, 0.40 );
				case 4: blendColor( palette.paper, 0xd4a45a, 0.45 );
				case 6: 0x677d56;
				case 7: 0xa88f59;
				default: blendColor( palette.medium, palette.dark, 0.45 );
			};
		}

		for (p in yd.polys) {
			var fill = polyColor( p.role );
			if (p.stroke)
				brush.setColor( g, fill, palette.dark, Brush.THIN_STROKE * 0.85, false, p.alpha );
			else
				brush.setColor( g, fill, fill, 0, false, p.alpha );
			g.drawPolygon( p.shape );
			g.endFill();
			if (p.stroke && p.alpha > 0.5) {
				var pts = [for (v in p.shape) v];
				if (p.role == 2) HDView.line( pts, 0.3, HDView.STONE, 0.8, true );	// a pool inside its curb
				else HDView.bevel( pts, p.role == 3 || p.role == 4 ? HDView.TIMBER : HDView.PLAIN, 0.3, 0.9 );
			}
		}

		for (l in yd.lines) {
			brush.setStroke( g, lineColor( l.role ), l.width, false, l.alpha );
			g.moveTo( l.a.x, l.a.y );
			g.lineTo( l.b.x, l.b.y );
			if (l.alpha > 0.5) HDView.line( [l.a, l.b], l.width, HDView.TIMBER, 1.1 );
		}

		for (d in yd.dots) {
			// trees: foliage, olive and autumn crowns
			if (d.r >= 0.18 && (d.role == 1 || d.role == 6 || d.role == 7)) {
				drawCanopy( g, d.p.x, d.p.y, d.r, dotColor( d.role ), Math.max( 0.85, d.alpha ) );
				continue;
			}
			if (d.r >= 0.7 && (d.role == 1 || d.role == 6 || d.role == 7)) {
				brush.noStroke( g );
				brush.setFill( g, palette.dark, 0.14 );
				g.drawCircle( d.p.x + 0.35, d.p.y + 0.35, d.r );
				g.endFill();
			}
			var fill = dotColor( d.role );
			if (d.stroke)
				brush.setColor( g, fill, palette.dark, Brush.THIN_STROKE * 0.85, false, d.alpha );
			else
				brush.setColor( g, fill, fill, 0, false, d.alpha );
			g.drawCircle( d.p.x, d.p.y, d.r );
			g.endFill();
			if (d.alpha > 0.5) {
				if (d.role == 2) {		// a well: stone ring round dark water
					HDView.disc( d.p.x, d.p.y, d.r * 1.35, HDView.STONE, 1.2 );
					HDView.disc( d.p.x, d.p.y, d.r * 0.8, HDView.PLAIN, 0.1 );
				} else HDView.dome( d.p.x, d.p.y, d.r, HDView.PLAIN, 0.2, 0.3 + Math.min( 1.5, d.r * 3 ) );
			}
		}
	}

	private function drawHeroStructures( g:Graphics, ward:Ward ):Void {
		for (hs in ward.heroStructures) {
			// 1. Drop shadows beneath solid roofed parts
			brush.setShadow( g, 0.16 );
			for (part in hs.parts) {
				switch (part.role) {
					case RoofStone, RoofSlate, RoofTerracotta, RoofTimber, RoofCanvas, DarkFeature:
						drawOffsetPolygon( g, part.shape, new Point( 0.4, 0.4 ) );
					default:
				}
			}
			g.endFill();

			// 2. Render each architectural part with role-specific color & stroke
			for (part in hs.parts) {
				var fill = switch (part.role) {
					case RoofStone: palette.light;
					case RoofSlate: blendColor( palette.medium, 0x4f6473, 0.48 );
					case RoofTerracotta: blendColor( palette.light, 0xa64635, 0.52 );
					case RoofTimber: blendColor( palette.light, 0x826040, 0.45 );
					case RoofCanvas: blendColor( palette.paper, 0xd4a45a, 0.48 );
					case Water: palette.water;
					case Garden: palette.foliage;
					case Yard: blendColor( palette.paper, palette.light, 0.30 );
					case DarkFeature: HDView.on ? blendColor( palette.medium, palette.light, 0.5 ) : blendColor( palette.medium, palette.dark, 0.45 );
				};
				var alpha = part.role == Garden ? 0.78 : 1.0;
				if (HDView.on && (part.role == RoofTimber || part.role == DarkFeature)) fill = blendColor( fill, 0xfff0d8, 0.3 );
				brush.setColor( g, fill, palette.dark, Brush.NORMAL_STROKE * part.strokeWidth, false, alpha );
				g.drawPolygon( part.shape );
				g.endFill();
				var pts = [for (v in part.shape) v];
				switch (part.role) {
					case RoofStone, RoofSlate, RoofTerracotta, RoofTimber, RoofCanvas:
						var id = part.role == RoofCanvas ? HDView.PLAIN : HDView.roofMaterial( fill );
						var ridged = part.hasRidge && pts.length == 4
							? com.watabou.towngenerator.building.Building.fromLot( part.shape, 1, 0, 0, 0 ).ridges : null;
						if (ridged != null && ridged.length > 0) {
							var ra = ridged[0].start, rb = ridged[0].end;
							for (i in 0...4) {
								var v0 = pts[i], v1 = pts[(i + 1) % 4];
								var q0 = Point.distance( v0, ra ) <= Point.distance( v0, rb ) ? ra : rb;
								var q1 = Point.distance( v1, ra ) <= Point.distance( v1, rb ) ? ra : rb;
								HDView.slope( v0, v1, q0, q1, id, 5, 8, HDView.fall( v0, v1, part.shape.centroid ) );
							}
						} else HDView.bevel( pts, id, 4, 8 );
					case DarkFeature: HDView.bevel( pts, HDView.STONE, 2, 3.5 );
					case Water: HDView.line( pts, 0.3, HDView.STONE, 0.8, true );
					default:
				}

				// Radial dome highlight on octagonal/circular hero roofs
				if (part.shape.length >= 8 && (part.role == RoofTerracotta || part.role == RoofSlate || part.role == RoofStone)) {
					var c = part.shape.centroid;
					var rad = Math.sqrt( Math.abs( part.shape.square ) / Math.PI ) * 0.55;
					brush.noStroke( g );
					brush.setFill( g, 0xfff5e4, 0.22 );
					g.drawCircle( c.x - rad * 0.25, c.y - rad * 0.25, rad );
					g.endFill();
				}

				// Stepped roof tier line
				if (part.isStepped && part.shape.length >= 4 && Math.abs( part.shape.square ) >= 5.0) {
					var inset = part.shape.shrinkEq( 0.42 );
					if (inset != null && inset.length >= 3 && Math.abs( inset.square ) >= 1.5) {
						brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.85, false, 0.32 );
						g.drawPolygon( inset );
					}
				}

				// Roof ridge along longest axis for rectangular halls
				if (part.hasRidge && part.shape.length == 4) {
					var b = com.watabou.towngenerator.building.Building.fromLot( part.shape, 1, 0, 0, 0 );
					if (b.ridges != null) {
						brush.setStroke( g, palette.paper, Brush.THIN_STROKE * 0.85, true, 0.32 );
						for (ridge in b.ridges) {
							g.moveTo( ridge.start.x - 0.12, ridge.start.y - 0.12 );
							g.lineTo( ridge.end.x - 0.12, ridge.end.y - 0.12 );
						}
						brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.9, true, 0.58 );
						for (ridge in b.ridges) {
							g.moveToPoint( ridge.start );
							g.lineToPoint( ridge.end );
						}
					}
				}
			}

			// 3. Fine architectural lines (windmill sails, crane booms, mazes, timber stacks, trellises)
			if (hs.lines != null && hs.lines.length > 0) {
				brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 1.2, true, 0.75 );
				for (seg in hs.lines) {
					g.moveToPoint( seg.start );
					g.lineToPoint( seg.end );
				}
			}

			// 4. Glowing harbor beacon on Port Lighthouse / Harbor Chain-Tower
			if (hs.name == "Port Lighthouse" || hs.name == "Harbor Chain-Tower") {
				var bc = hs.bounds.centroid;
				brush.noStroke( g );
				brush.setFill( g, 0xfff2b2, 0.24 );
				g.drawCircle( bc.x, bc.y, 4.2 );
				brush.setFill( g, 0xfff8d6, 0.45 );
				g.drawCircle( bc.x, bc.y, 1.8 );
				g.endFill();
			}
		}
	}

	static function pointInPoly( p:Point, poly:Polygon ):Bool {
		var inside = false;
		var n = poly.length;
		var j = n - 1;
		for (i in 0...n) {
			var a = poly[i], b = poly[j];
			if (((a.y > p.y) != (b.y > p.y)) && (p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x))
				inside = !inside;
			j = i;
		}
		return inside;
	}

	// A tree seen from above: a lumpy crown of leaf clusters with a cast shadow, darker clusters on
	// the shaded side and sunlit tufts toward the light (north-west)
	private function drawCanopy( g:Graphics, x:Float, y:Float, r:Float, col:Int, alpha:Float=1.0 ):Void {
		var h = Math.sin( x * 12.9898 + y * 78.233 ) * 43758.5453;
		h -= Math.floor( h );
		var dark = blendColor( col, 0x16200f, 0.5 );
		var shade = blendColor( col, 0x16200f, 0.3 );
		var light = blendColor( col, 0xf2f0b8, 0.4 );
		var small = r < 0.6;
		var lobes = small ? 4 : 6 + Std.int( h * 3 );
		HDView.crown( x, y, r );
		brush.noStroke( g );
		g.beginFill( 0x14180e, HDView.on ? 0 : 0.38 * alpha );
		g.drawCircle( x + r * 0.42, y + r * 0.42, r * 0.98 );
		g.endFill();
		// inked silhouette, as heavy as the buildings' outlines
		var ink = Math.max( 0.09, Math.min( 0.2, r * 0.12 ) );
		g.beginFill( palette.dark, alpha );
		for (k in 0...lobes) {
			var a = k / lobes * Math.PI * 2 + h * 6.28;
			var d = r * (0.46 + 0.08 * Math.sin( k * 2.3 + h * 9 ));
			var lr = r * (0.5 + 0.1 * Math.sin( k * 1.7 + h * 5 ));
			g.drawCircle( x + Math.cos( a ) * d, y + Math.sin( a ) * d, lr + ink );
			g.endFill();
			g.beginFill( palette.dark, alpha );
		}
		g.drawCircle( x - r * 0.05, y - r * 0.05, r * 0.52 + ink );
		g.endFill();
		// leaf clusters round the rim, each outlined so the crown reads as lumps of foliage
		g.lineStyle( Math.max( 0.06, r * 0.06 ), dark, 0.55 * alpha );
		for (k in 0...lobes) {
			var a = k / lobes * Math.PI * 2 + h * 6.28;
			var d = r * (0.46 + 0.08 * Math.sin( k * 2.3 + h * 9 ));
			var lr = r * (0.5 + 0.1 * Math.sin( k * 1.7 + h * 5 ));
			var lx = x + Math.cos( a ) * d, ly = y + Math.sin( a ) * d;
			// clusters facing the light are brighter, the far side darker
			var lit = Math.cos( a ) * -0.707 + Math.sin( a ) * -0.707;
			g.beginFill( lit > 0.3 ? col : (lit < -0.3 ? shade : blendColor( col, shade, 0.5 )), alpha );
			g.drawCircle( lx, ly, lr );
			g.endFill();
		}
		g.beginFill( col, alpha );
		g.drawCircle( x - r * 0.05, y - r * 0.05, r * 0.52 );
		g.endFill();
		g.lineStyle();
		// sunlit tufts
		g.beginFill( light, 0.75 * alpha );
		var tufts = small ? 1 : 3;
		for (k in 0...tufts) {
			var a = Math.PI * 1.25 + (k - 1) * 0.6 + h;
			g.drawCircle( x + Math.cos( a ) * r * 0.38, y + Math.sin( a ) * r * 0.38, r * (small ? 0.3 : 0.2) );
		}
		g.endFill();
		// a few dark gaps between clusters on the shaded side
		if (!small) {
			g.beginFill( dark, 0.45 * alpha );
			for (k in 0...2) {
				var a = Math.PI * 0.25 + (k - 0.5) * 0.9 + h;
				g.drawCircle( x + Math.cos( a ) * r * 0.42, y + Math.sin( a ) * r * 0.42, r * 0.1 );
			}
			g.endFill();
		}
	}

	static inline function polyRadius( p:Polygon ):Float return Math.sqrt( Math.abs( p.square ) / Math.PI );

	// An amphitheatre from above: arcaded outer wall, tiers of stone seating stepping down into
	// the bowl with stairways between the wedges, two main gates on the long axis, the podium
	// wall and a sanded floor
	private function drawArena( g:Graphics, ar:ArenaWard ):Void {
		var N = 64;
		function ring( r:Float ):Polygon
			return new Polygon( [for (i in 0...N) ar.ellipsePoint( r, i / N * Math.PI * 2 )] );
		var R = ar.outerR, r0 = ar.innerR;
		var stone = blendColor( palette.light, 0xb8a888, 0.45 );
		var stoneDark = blendColor( stone, palette.dark, 0.28 );
		var stoneLit = blendColor( stone, 0xfff4dc, 0.35 );

		// shadow and outer wall
		brush.setShadow( g, 0.22 );
		drawSmoothClosedCurve( g, ring( R ), new Point( 0.7, 0.7 ) );
		g.endFill();
		brush.setColor( g, stoneDark, palette.dark, Brush.NORMAL_STROKE * 1.4 );
		drawSmoothClosedCurve( g, ring( R ) );
		g.endFill();
		HDView.poly( [for (v in ring( R )) v], HDView.STONE, 9 );

		// seating tiers, lit on the far (south-east) side of the bowl and shaded on the near side
		var tiers = 6;
		for (k in 0...tiers) {
			var ro = R * 0.93 - k * (R * 0.93 - r0 * 1.06) / tiers;
			var ri = R * 0.93 - (k + 1) * (R * 0.93 - r0 * 1.06) / tiers;
			for (i in 0...N) {
				var t0 = i / N * Math.PI * 2, t1 = (i + 1) / N * Math.PI * 2;
				var a = ar.ellipsePoint( ro, t0 ), b = ar.ellipsePoint( ro, t1 );
				var c = ar.ellipsePoint( ri, t1 ), d = ar.ellipsePoint( ri, t0 );
				var mid = ar.ellipsePoint( (ro + ri) / 2, (t0 + t1) / 2 );
				var facing = (mid.x - ar.center.x) * 0.707 + (mid.y - ar.center.y) * 0.707;
				var base = k % 2 == 0 ? stone : blendColor( stone, stoneLit, 0.4 );
				var col = facing > 0 ? blendColor( base, stoneLit, 0.35 * Math.min( 1, facing / R ) ) :
					blendColor( base, stoneDark, 0.45 * Math.min( 1, -facing / R ) );
				brush.noStroke( g );
				g.beginFill( col, 1.0 );
				g.moveToPoint( a ); g.lineToPoint( b ); g.lineToPoint( c ); g.lineToPoint( d ); g.lineToPoint( a );
				HDView.poly( [a, b, c, d], HDView.STONE, 1 + (tiers - k) * 1.1 );
				g.endFill();
			}
			g.lineStyle( Brush.THIN_STROKE * 0.55, palette.dark, 0.35 );
			drawSmoothClosedCurve( g, ring( ri ) );
			g.lineStyle();
		}

		// stairways between the seating wedges
		g.lineStyle( Brush.THIN_STROKE * 0.9, stoneDark, 0.9 );
		var wedges = 16;
		for (i in 0...wedges) {
			var t = (i + 0.5) / wedges * Math.PI * 2;
			g.moveToPoint( ar.ellipsePoint( R * 0.93, t ) );
			g.lineToPoint( ar.ellipsePoint( r0 * 1.06, t ) );
		}
		g.lineStyle();

		// arcade of the outer wall: a ring of openings
		brush.noStroke( g );
		g.beginFill( palette.dark, 0.55 );
		var arches = 40;
		for (i in 0...arches) {
			var t = i / arches * Math.PI * 2;
			var p = ar.ellipsePoint( R * 0.965, t );
			g.drawCircle( p.x, p.y, R * 0.018 + 0.05 );
		}
		g.endFill();

		// main gates on the long axis: passages through the seating
		for (t in [0.0, Math.PI]) {
			var dt = 0.09;
			var pts = [ar.ellipsePoint( R * 1.01, t - dt ), ar.ellipsePoint( R * 1.01, t + dt ),
				ar.ellipsePoint( r0, t + dt * 1.4 ), ar.ellipsePoint( r0, t - dt * 1.4 )];
			brush.setColor( g, blendColor( palette.paper, 0xd2bf8e, 0.6 ), palette.dark, Brush.THIN_STROKE );
			g.drawPolygon( new Polygon( pts ) );
			g.endFill();
		}

		// podium wall and the sand
		brush.setColor( g, 0xd9c592, palette.dark, Brush.NORMAL_STROKE * 1.3 );
		drawSmoothClosedCurve( g, ring( r0 ) );
		g.endFill();
		HDView.poly( [for (v in ring( r0 )) v], HDView.DIRT, 0.1 );
		g.lineStyle( Brush.THIN_STROKE * 0.5, 0xb59f6a, 0.6 );
		var rakes = 7;
		for (k in 1...rakes) {
			var rr = r0 * k / rakes;
			drawSmoothClosedCurve( g, ring( rr ) );
		}
		g.lineStyle();
		// shadow the podium casts on the sand
		brush.noStroke( g );
		g.beginFill( 0x3a2e1e, 0.18 );
		for (i in 0...N) {
			var t0 = i / N * Math.PI * 2, t1 = (i + 1) / N * Math.PI * 2;
			var a = ar.ellipsePoint( r0, t0 );
			var facing = (a.x - ar.center.x) * -0.707 + (a.y - ar.center.y) * -0.707;
			if (facing <= 0) continue;
			g.moveToPoint( a ); g.lineToPoint( ar.ellipsePoint( r0, t1 ) );
			g.lineToPoint( ar.ellipsePoint( r0 * 0.9, t1 ) ); g.lineToPoint( ar.ellipsePoint( r0 * 0.9, t0 ) );
			g.lineToPoint( a );
		}
		g.endFill();
	}

	// The market: a fountain (stone basin, water, spout) or a statue on its plinth, and stalls
	// under striped canvas awnings
	private function drawMarket( g:Graphics, geom:Array<Polygon> ):Void {
		var awnings = [0xa84a3c, 0x3e6a8c, 0xc79a3e, 0x5c7a48, 0xe2d6b8, 0x7a4a6a];
		for (i in 0...geom.length) {
			var p = geom[i];
			var c = p.centroid;
			var rad = Math.sqrt( Math.abs( p.square ) / Math.PI );
			if (i == 0 && p.length >= 8) {
				brush.setShadow( g, 0.2 );
				g.drawCircle( c.x + 0.3, c.y + 0.3, rad );
				g.endFill();
				brush.setColor( g, blendColor( palette.light, 0xb8ab90, 0.5 ), palette.dark, Brush.THIN_STROKE );
				g.drawCircle( c.x, c.y, rad );
				g.endFill();
				brush.noStroke( g );
				g.beginFill( 0x4f93a8, 1.0 );
				g.drawCircle( c.x, c.y, rad * 0.78 );
				g.endFill();
				g.lineStyle( 0.08, 0xd8eef0, 0.7 );
				g.drawCircle( c.x, c.y, rad * 0.55 );
				g.drawCircle( c.x, c.y, rad * 0.35 );
				g.lineStyle();
				brush.setColor( g, blendColor( palette.light, 0xb8ab90, 0.4 ), palette.dark, Brush.THIN_STROKE );
				g.drawCircle( c.x, c.y, rad * 0.2 );
				g.endFill();
				HDView.disc( c.x, c.y, rad, HDView.STONE, 1.1 );
				HDView.disc( c.x, c.y, rad * 0.78, HDView.PLAIN, 0.3 );
				HDView.dome( c.x, c.y, rad * 0.22, HDView.STONE, 1, 3 );
			} else if (i == 0) {
				// statue: stepped plinth with the figure on top
				brush.setShadow( g, 0.25 );
				drawOffsetPolygon( g, p, new Point( 0.35, 0.35 ) );
				g.endFill();
				brush.setColor( g, blendColor( palette.light, 0xb8ab90, 0.5 ), palette.dark, Brush.THIN_STROKE );
				g.drawPolygon( p );
				g.endFill();
				brush.setColor( g, blendColor( palette.light, 0xd8cdb5, 0.5 ), palette.dark, Brush.THIN_STROKE * 0.7 );
				g.drawPolygon( new Polygon( [for (v in p) new Point( c.x + (v.x - c.x) * 0.65, c.y + (v.y - c.y) * 0.65 )] ) );
				g.endFill();
				brush.setColor( g, 0x6d7a72, palette.dark, Brush.THIN_STROKE * 0.7 );
				g.drawCircle( c.x, c.y, rad * 0.22 );
				g.endFill();
				HDView.bevel( [for (v in p) v], HDView.STONE, 0.5, 1.2 );
				HDView.dome( c.x, c.y, rad * 0.24, HDView.STONE, 1.5, 4 );
			} else {
				var h = Math.abs( Math.sin( c.x * 12.9898 + c.y * 78.233 ) * 43758.5453 ) % 1.0;
				var col = awnings[Std.int( h * awnings.length )];
				brush.setShadow( g, 0.2 );
				drawOffsetPolygon( g, p, new Point( 0.25, 0.25 ) );
				g.endFill();
				drawRoofFacets( g, p, col, palette.dark );
				// stripes across the awning
				if (p.length == 4) {
					var e0 = Point.distance( p[0], p[1] ), e1 = Point.distance( p[1], p[2] );
					var a0 = e0 >= e1 ? p[0] : p[1], a1 = e0 >= e1 ? p[1] : p[2];
					var b0 = e0 >= e1 ? p[3] : p[0], b1 = e0 >= e1 ? p[2] : p[3];
					g.lineStyle( 0.13, 0xf4eedc, 0.7 );
					for (k in 1...5) {
						var t = k / 5;
						g.moveToPoint( GeomUtils.interpolate( a0, a1, t ) );
						g.lineToPoint( GeomUtils.interpolate( b0, b1, t ) );
					}
					g.lineStyle();
				}
				HDView.bevel( [for (v in p) v], HDView.PLAIN, 1.8, 2.8 );	// stretched cloth, not tiles
			}
		}
	}

	// Roof lines, spires and the rose window of a grand cathedral
	private function drawCathedralRoofs( g:Graphics, cat:Cathedral ):Void {
		// lead-grey ridges with a lit edge
		g.lineStyle( Brush.THIN_STROKE * 1.1, palette.dark, 0.7, false, null, CapsStyle.ROUND );
		for (r in cat.ridges) { g.moveToPoint( r.a ); g.lineToPoint( r.b ); }
		g.lineStyle( Brush.THIN_STROKE * 0.7, palette.paper, 0.45, false, null, CapsStyle.ROUND );
		for (r in cat.ridges) { g.moveTo( r.a.x - 0.12, r.a.y - 0.12 ); g.lineTo( r.b.x - 0.12, r.b.y - 0.12 ); }
		// spires: four faces, lit and shaded, meeting at the tip
		var sun = new Point( -0.707, -0.707 );
		for (sp in cat.spires) {
			var c = sp.centroid;
			var nv = sp.length;
			for (i in 0...nv) {
				var a = sp[i], b = sp[(i + 1) % nv];
				var m = new Point( (a.x + b.x) / 2 - c.x, (a.y + b.y) / 2 - c.y );
				var lit = m.x * sun.x + m.y * sun.y > 0;
				HDView.slope( a, b, c, c, HDView.SLATE, 12, 24, HDView.fall( a, b, c ) );
				brush.noStroke( g );
				g.beginFill( lit ? blendColor( 0x6f7a84, 0xffffff, 0.35 ) : blendColor( 0x6f7a84, palette.dark, 0.35 ), 1.0 );
				g.moveToPoint( a ); g.lineToPoint( b ); g.lineToPoint( c ); g.lineToPoint( a );
				g.endFill();
			}
			g.lineStyle( Brush.THIN_STROKE * 0.8, palette.dark, 0.85 );
			for (v in sp) { g.moveToPoint( v ); g.lineToPoint( c ); }
			g.drawPolygon( sp );
			g.lineStyle();
			brush.noStroke( g );
			g.beginFill( 0xd9b84a, 1.0 );
			g.drawCircle( c.x, c.y, 0.18 );
			g.endFill();
		}
		// rose window over the west portal
		if (cat.rose != null) {
			var r = cat.roseR;
			brush.setColor( g, 0x3d5f8a, palette.dark, Brush.THIN_STROKE );
			g.drawCircle( cat.rose.x, cat.rose.y, r );
			g.endFill();
			g.lineStyle( Brush.THIN_STROKE * 0.6, 0xe8d9a8, 0.9 );
			for (k in 0...8) {
				var a = k / 8 * Math.PI * 2;
				g.moveTo( cat.rose.x, cat.rose.y );
				g.lineTo( cat.rose.x + Math.cos( a ) * r * 0.9, cat.rose.y + Math.sin( a ) * r * 0.9 );
			}
			g.drawCircle( cat.rose.x, cat.rose.y, r * 0.45 );
			g.lineStyle();
		}
	}

	// A round stone lighthouse on a rock, with its beam's glow
	private function drawLighthouse( g:Graphics, p:Point ):Void {
		// A medieval light, seen from above: an eight-sided stone tower on a rocky point, a
		// crenellated parapet round its flat roof, an iron fire basket burning in the middle,
		// and the keeper's cottage tucked against it on the landward side
		var m = Model.instance;
		var sea = m != null ? m.lighthouseSea : 0.0;
		var u = new Point( Math.cos( sea ), Math.sin( sea ) );
		var n = new Point( -u.y, u.x );

		// rocks the tower stands on, spilling a little into the surf
		var rocks = [{d: 0.0, s: 0.0, r: 3.0}, {d: 2.2, s: -1.6, r: 1.1}, {d: 2.6, s: 1.2, r: 0.8}, {d: 1.2, s: 2.4, r: 0.7}];
		for (rk in rocks) {
			brush.setColor( g, blendColor( palette.medium, 0x5c5750, 0.45 ), palette.dark, Brush.THIN_STROKE );
			var c = p.add( u.scale( rk.d ) ).add( n.scale( rk.s ) );
			var k = 7;
			var rock:Array<Point> = [];
			for (i in 0...k + 1) {
				var ang = i / k * Math.PI * 2 + rk.d;
				var rr = rk.r * (0.82 + ((i * 37 + Std.int( rk.d * 10 )) % 5) * 0.06);
				rock.push( new Point( c.x + Math.cos( ang ) * rr, c.y + Math.sin( ang ) * rr ) );
				if (i == 0) g.moveTo( c.x + Math.cos( ang ) * rr, c.y + Math.sin( ang ) * rr )
				else g.lineTo( c.x + Math.cos( ang ) * rr, c.y + Math.sin( ang ) * rr );
			}
			g.endFill();
			HDView.bevel( rock, HDView.STONE, 0.3, 1.6 );
		}

		// keeper's cottage, on the landward side
		var ground = m != null ? m.lighthouseGround() : [];
		if (ground.length > 1) drawBuilding( g, [ground[1]], palette.light, palette.dark, Brush.NORMAL_STROKE );

		// the tower: an octagon of dressed stone with its shadow
		inline function oct( c:Point, r:Float ) {
			for (i in 0...9) {
				var ang = sea + Math.PI / 8 + i * Math.PI / 4;
				if (i == 0) g.moveTo( c.x + Math.cos( ang ) * r, c.y + Math.sin( ang ) * r )
				else g.lineTo( c.x + Math.cos( ang ) * r, c.y + Math.sin( ang ) * r );
			}
		}
		brush.noStroke( g );
		g.beginFill( 0x000000, 0.25 );
		oct( new Point( p.x + 0.6, p.y + 0.6 ), 2.0 );
		g.endFill();
		g.lineStyle( Brush.NORMAL_STROKE * 1.4, palette.dark );
		g.beginFill( palette.medium );
		oct( p, 2.0 );
		g.endFill();
		HDView.disc( p.x, p.y, 2.0, HDView.STONE, 14 );
		// merlons round the parapet
		brush.setColor( g, blendColor( palette.medium, 0xffffff, 0.25 ), palette.dark, Brush.THIN_STROKE );
		for (i in 0...8) {
			var ang = sea + i * Math.PI / 4;
			var c = p.add( new Point( Math.cos( ang ) * 1.65, Math.sin( ang ) * 1.65 ) );
			var mer = Polygon.rect( 0.55, 0.42 );
			mer.rotate( ang );
			mer.offset( c );
			g.drawPolygon( mer );
			HDView.poly( [for (v in mer) v], HDView.STONE, 15.5 );
		}
		g.endFill();
		// flat stone roof inside the parapet
		g.lineStyle( Brush.THIN_STROKE, palette.dark, 0.6 );
		g.beginFill( blendColor( palette.medium, 0x3e3a36, 0.35 ) );
		oct( p, 1.25 );
		g.endFill();
		HDView.disc( p.x, p.y, 1.25, HDView.STONE, 13 );
		HDView.dome( p.x, p.y, 0.7, HDView.PLAIN, 13.5, 15 );

		// the fire: a soft glow, the iron basket, and the flames
		brush.noStroke( g );
		g.beginFill( 0xffb347, 0.18 );
		g.drawCircle( p.x, p.y, 3.2 );
		g.endFill();
		g.beginFill( 0xffb347, 0.25 );
		g.drawCircle( p.x, p.y, 1.9 );
		g.endFill();
		g.lineStyle( Brush.THIN_STROKE, 0x2a2622 );
		g.beginFill( 0x3a332c );
		g.drawCircle( p.x, p.y, 0.72 );
		g.endFill();
		brush.noStroke( g );
		g.beginFill( 0xe0562a );
		g.drawCircle( p.x, p.y, 0.55 );
		g.endFill();
		g.beginFill( 0xffc94a );
		g.drawCircle( p.x - 0.08, p.y - 0.08, 0.32 );
		g.endFill();
		g.beginFill( 0xfff3b0 );
		g.drawCircle( p.x - 0.12, p.y - 0.12, 0.13 );
		g.endFill();
	}

	// Burnt-out shells: a scorched floor, broken stretches of wall and rubble
	private function drawRuins( g:Graphics, ruins:Array<com.watabou.towngenerator.building.Building> ):Void {
		for (b in ruins) {
			var p = b.shape;
			var c = p.centroid;
			var n = p.length;
			var size = Math.sqrt( Math.abs( p.square ) );
			inline function hsh( x:Float, y:Float ):Float {
				var h = Math.sin( x * 12.9898 + y * 78.233 ) * 43758.5453;
				return h - Math.floor( h );
			}
			// open to the sky: a charred floor
			brush.noStroke( g );
			g.beginFill( 0x948a76, 1.0 );
			g.drawPolygon( p );
			g.endFill();
			HDView.poly( [for (v in p) v], HDView.DIRT, 0.1 );
			g.beginFill( 0x2e2620, 0.30 );
			for (k in 0...3) {
				var v = p[k % n];
				var sp = GeomUtils.interpolate( c, v, 0.15 + hsh( v.x, v.y ) * 0.35 );
				g.drawCircle( sp.x, sp.y, size * (0.10 + hsh( v.y, v.x ) * 0.08) );
			}
			g.endFill();
			// fallen roof beams
			g.lineStyle( 0.16, 0x3a2e24, 0.85, false, null, CapsStyle.SQUARE );
			for (k in 0...2) {
				var v0 = p[k % n], v1 = p[(k + 2) % n];
				var t = 0.2 + hsh( v0.x + k, v1.y ) * 0.25;
				HDView.line( [GeomUtils.interpolate( v0, v1, t ), GeomUtils.interpolate( v0, v1, 1 - t )], 0.16, HDView.TIMBER, 0.5 );
				g.moveToPoint( GeomUtils.interpolate( v0, v1, t ) );
				g.lineToPoint( GeomUtils.interpolate( v0, v1, 1 - t ) );
			}
			// stone walls still standing, with gaps where they came down
			var stubs:Array<{a:Point, b:Point}> = [];
			for (i in 0...n) {
				var a = p[i], q = p[(i + 1) % n];
				var h = hsh( a.x, a.y );
				if (h < 0.15) continue;
				if (h < 0.55) stubs.push( {a: a, b: GeomUtils.interpolate( a, q, 0.35 + h * 0.5 )} );
				else if (h < 0.8) {
					stubs.push( {a: a, b: GeomUtils.interpolate( a, q, 0.3 )} );
					stubs.push( {a: GeomUtils.interpolate( a, q, 0.55 + (h - 0.55) ), b: q} );
				} else stubs.push( {a: a, b: q} );
			}
			g.lineStyle( Brush.NORMAL_STROKE * 1.9, palette.dark, 1.0, false, null, CapsStyle.SQUARE, JointStyle.MITER );
			for (st in stubs) { g.moveToPoint( st.a ); g.lineToPoint( st.b ); }
			for (st in stubs) HDView.line( [st.a, st.b], Brush.NORMAL_STROKE * 1.9, HDView.STONE, 2.4 );
			g.lineStyle( Brush.NORMAL_STROKE * 0.9, 0xd6ccb8, 1.0, false, null, CapsStyle.SQUARE, JointStyle.MITER );
			for (st in stubs) { g.moveToPoint( st.a ); g.lineToPoint( st.b ); }
			g.lineStyle();
			// rubble spilled from the fallen stretches
			for (k in 0...7) {
				var v = p[k % n];
				var h1 = hsh( c.x + k, c.y ), h2 = hsh( c.y - k, c.x );
				var rp = GeomUtils.interpolate( c, v, 0.55 + h1 * 0.6 );
				g.beginFill( k % 2 == 0 ? 0xc9bfa9 : 0x7a6e60, 1.0 );
				g.drawCircle( rp.x + (h2 - 0.5) * 0.5, rp.y + (h1 - 0.5) * 0.5, 0.12 + h2 * 0.14 );
				HDView.dome( rp.x + (h2 - 0.5) * 0.5, rp.y + (h1 - 0.5) * 0.5, 0.12 + h2 * 0.14, HDView.STONE, 0.2, 0.8 );
				g.endFill();
			}
		}
	}

	// The covering of one roof face, from its eave v0-v1 up to the ridge rA-rB: courses of
	// shingles, slates, stone flags or tiles parallel to the eave, or thatch combed down the slope
	private function drawRoofCovering( g:Graphics, material:String, v0:Point, v1:Point, rA:Point, rB:Point, em:Point, lit:Bool, dark:Int, light:Int ):Void {
		inline function L( t:Float ):Point return new Point( v0.x + (rA.x - v0.x) * t, v0.y + (rA.y - v0.y) * t );
		inline function R( t:Float ):Point return new Point( v1.x + (rB.x - v1.x) * t, v1.y + (rB.y - v1.y) * t );
		var rm = new Point( (rA.x + rB.x) / 2, (rA.y + rB.y) / 2 );
		var depth = Point.distance( em, rm );
		if (depth < 0.2) return;
		if (material == "thatch") {
			// straw combed down from the ridge: short strokes in two shades
			var len = Point.distance( v0, v1 );
			var nStroke = Std.int( len / 0.11 );
			for (i in 0...nStroke) {
				var f = (i + 0.5) / nStroke;
				var h = Math.abs( Math.sin( v0.x * 9.7 + v0.y * 4.1 + i * 2.3 ) );
				var t0 = h * 0.35, t1 = Math.min( 1.0, t0 + 0.35 + h * 0.4 );
				var a = GeomUtils.interpolate( L( t0 ), R( t0 ), f ), z = GeomUtils.interpolate( L( t1 ), R( t1 ), f );
				g.lineStyle( Brush.THIN_STROKE * 0.5, i % 3 == 0 ? light : dark, lit ? 0.45 : 0.6, false, null, CapsStyle.ROUND );
				g.moveToPoint( a ); g.lineToPoint( z );
			}
			// the thick thatch eave
			g.lineStyle( Brush.THIN_STROKE * 1.4, dark, 0.7, false, null, CapsStyle.ROUND );
			g.moveToPoint( GeomUtils.interpolate( v0, rA, 0.06 ) ); g.lineToPoint( GeomUtils.interpolate( v1, rB, 0.06 ) );
			g.lineStyle();
			return;
		}
		var spacing = switch (material) { case "slate": 0.19; case "flag": 0.26; case "tile": 0.2; default: 0.24; };
		var joint = switch (material) { case "slate": 0.3; case "flag": 0.38; case "tile": 0.28; default: 0.0; };
		var weight = material == "flag" ? 0.9 : 0.7;
		// at least three courses on even the narrowest face, so every covering shows
		var courses = Std.int( Math.max( 3, depth / spacing ) );
		// each course's lower edge in shadow, with a sunlit lip just above it
		var lip = 0.18 / courses;
		g.lineStyle( Brush.THIN_STROKE * weight * 0.8, light, lit ? 0.55 : 0.3, false, null, CapsStyle.NONE, JointStyle.ROUND );
		for (k in 1...courses) {
			var t = k / courses + lip;
			g.moveToPoint( L( t ) ); g.lineToPoint( R( t ) );
		}
		g.lineStyle( Brush.THIN_STROKE * weight, dark, lit ? 0.75 : 0.9, false, null, CapsStyle.NONE, JointStyle.ROUND );
		for (k in 1...courses) {
			var t = k / courses;
			g.moveToPoint( L( t ) ); g.lineToPoint( R( t ) );
		}
		// joints between the slates, flags or tiles, staggered course by course
		if (joint > 0) {
			g.lineStyle( Brush.THIN_STROKE * weight * 0.7, dark, lit ? 0.6 : 0.75, false, null, CapsStyle.NONE );
			for (k in 0...courses) {
				var t0 = k / courses, t1 = (k + 1) / courses;
				var a0 = L( t0 ), b0 = R( t0 ), a1 = L( t1 ), b1 = R( t1 );
				var bandLen = (Point.distance( a0, b0 ) + Point.distance( a1, b1 )) / 2;
				if (bandLen < joint) continue;
				var nj = Std.int( bandLen / joint );
				for (j in 0...nj) {
					var f = (j + (k % 2 == 0 ? 0.5 : 1.0)) / (nj + 0.5);
					if (f <= 0.02 || f >= 0.98) continue;
					g.moveToPoint( GeomUtils.interpolate( a0, b0, f ) ); g.lineToPoint( GeomUtils.interpolate( a1, b1, f ) );
				}
			}
		}
		g.lineStyle();
	}

	// Lean-to sheds against the barns and the farmhouse porch: low single-pitch roofs
	private function drawFarmSheds( g:Graphics, fm:Farm ):Void {
		var shed = 0x8a6a48;
		inline function pitch( shape:Polygon, wa:Point, wb:Point, col:Int ) {
			brush.setShadow( g, 0.18 );
			drawOffsetPolygon( g, shape, new Point( 0.3, 0.3 ) );
			g.endFill();
			brush.setColor( g, col, palette.dark );
			g.drawPolygon( shape );
			g.endFill();
			HDView.lean( [for (v in shape) v], wa, wb, HDView.roofMaterial( col ), 2, 3.6 );
			// boards running down the slope, away from the wall
			var along = wb.subtract( wa );
			var len = along.length;
			if (len < 0.01) return;
			along.normalize( 1 );
			var far = 0.0;
			var c = shape.centroid;
			var nrm = new Point( -along.y, along.x );
			if (c.subtract( wa ).dot( nrm ) < 0) nrm = nrm.scale( -1 );
			for (v in shape) far = Math.max( far, v.subtract( wa ).dot( nrm ) );
			g.lineStyle( Brush.THIN_STROKE * 0.5, blendColor( col, palette.dark, 0.45 ), 0.8, false, null, CapsStyle.NONE );
			var k = 0.22;
			while (k < len - 0.05) {
				var p = wa.add( along.scale( k ) );
				g.moveToPoint( p );
				g.lineToPoint( p.add( nrm.scale( far ) ) );
				k += 0.22;
			}
			// the wall it leans on, in shadow under the main roof
			g.lineStyle( Brush.THIN_STROKE * 1.2, palette.dark, 0.7, false, null, CapsStyle.NONE );
			g.moveToPoint( wa );
			g.lineToPoint( wb );
			g.lineStyle();
		}
		if (fm.leanTos != null) for (l in fm.leanTos) pitch( l.shape, l.wallA, l.wallB, shed );
		if (fm.features != null) for (ft in fm.features) switch (ft.kind) {
		case "midden":
			// a heap of muck and straw by the byre door
			var mc = ft.shape.centroid;
			HDView.bevel( [for (v in ft.shape) v], HDView.DIRT, 0.3, 1 );
			brush.setColor( g, 0x5a4428, palette.dark, Brush.THIN_STROKE * 0.6 );
			drawSmoothClosedCurve( g, ft.shape, new Point( 0, 0 ) );
			g.endFill();
			brush.noStroke( g );
			for (k in 0...7) {
				var h1 = Math.abs( Math.sin( mc.x * 3.1 + k * 1.7 ) ), h2 = Math.abs( Math.sin( mc.y * 2.3 + k * 2.9 ) );
				g.beginFill( k % 2 == 0 ? 0x3e2e1a : 0xb89a50, 0.9 );
				g.drawCircle( mc.x + (h1 - 0.5) * 0.6, mc.y + (h2 - 0.5) * 0.3, 0.05 + h2 * 0.04 );
				g.endFill();
			}
		case "stair":
			// stone steps along the wall
			brush.setShadow( g, 0.2 );
			drawOffsetPolygon( g, ft.shape, new Point( 0.2, 0.2 ) );
			g.endFill();
			brush.setColor( g, 0xa8a294, palette.dark, Brush.THIN_STROKE * 0.8 );
			g.drawPolygon( ft.shape );
			HDView.bevel( [for (v in ft.shape) v], HDView.STONE, 0.6, 1.4 );
			g.endFill();
			var steps = 5;
			for (k in 1...steps) {
				var t = k / steps;
				g.lineStyle( Brush.THIN_STROKE * 0.5, palette.dark, 0.25 + 0.6 * t );
				g.moveToPoint( GeomUtils.interpolate( ft.shape[0], ft.shape[1], t ) );
				g.lineToPoint( GeomUtils.interpolate( ft.shape[3], ft.shape[2], t ) );
			}
			g.lineStyle();
		case "porch":
			var pc = ft.shape;
			pitch( pc, ft.a, ft.b, 0x9a7a56 );
			// posts along the front
			brush.noStroke( g );
			g.beginFill( palette.dark, 0.9 );
			var a = pc[3], b = pc[2];
			var nPosts = Std.int( Math.max( 2, Point.distance( a, b ) / 0.55 ) );
			for (i in 0...nPosts + 1) {
				var p = GeomUtils.interpolate( a, b, i / nPosts );
				g.drawCircle( p.x, p.y, 0.07 );
			}
			g.endFill();
		default:
		}
	}

	// What stands on or against the farmhouse roof: chimneys, smoke louvre, finial, dormer, door
	private function drawFarmRoofDetail( g:Graphics, fm:Farm ):Void {
		if (fm.features == null) return;
		for (ft in fm.features) switch (ft.kind) {
			case "chimney":
				var p = ft.a;
				HDView.poly( [new Point( p.x - 0.3, p.y - 0.3 ), new Point( p.x + 0.3, p.y - 0.3 ), new Point( p.x + 0.3, p.y + 0.3 ), new Point( p.x - 0.3, p.y + 0.3 )], HDView.STONE, 10 );
				brush.setShadow( g, 0.25 );
				g.drawRect( p.x - 0.18, p.y - 0.18, 0.62, 0.62 );
				g.endFill();
				brush.setColor( g, 0x8f8a80, palette.dark, Brush.THIN_STROKE );
				g.drawRect( p.x - 0.3, p.y - 0.3, 0.6, 0.6 );
				g.endFill();
				g.lineStyle( Brush.THIN_STROKE * 0.4, palette.dark, 0.5 );
				g.moveTo( p.x - 0.3, p.y ); g.lineTo( p.x + 0.3, p.y );
				g.lineStyle();
				brush.noStroke( g );
				g.beginFill( 0x2e2a26, 0.95 );
				g.drawRect( p.x - 0.14, p.y - 0.14, 0.28, 0.28 );
				g.endFill();
			case "louvre":
				// a little gabled hood over the smoke hole in the thatch
				var d = ft.b.subtract( ft.a );
				d.normalize( 1 );
				var nn = new Point( -d.y, d.x );
				var hood = new Polygon( [ft.a.add( d.scale( -0.32 ) ).add( nn.scale( -0.24 ) ), ft.a.add( d.scale( 0.32 ) ).add( nn.scale( -0.24 ) ),
					ft.a.add( d.scale( 0.32 ) ).add( nn.scale( 0.24 ) ), ft.a.add( d.scale( -0.32 ) ).add( nn.scale( 0.24 ) )] );
				brush.setShadow( g, 0.25 );
				drawOffsetPolygon( g, hood, new Point( 0.18, 0.18 ) );
				g.endFill();
				brush.setColor( g, 0x6e5232, palette.dark, Brush.THIN_STROKE * 0.8 );
				g.drawPolygon( hood );
				HDView.bevel( [for (v in hood) v], HDView.TIMBER, 8.5, 9.5 );
				g.endFill();
				g.lineStyle( Brush.THIN_STROKE * 0.6, palette.dark, 0.8 );
				g.moveToPoint( ft.a.add( d.scale( -0.32 ) ) ); g.lineToPoint( ft.a.add( d.scale( 0.32 ) ) );
				g.lineStyle();
				// a wisp of smoke
				g.beginFill( 0xd8d4cc, 0.35 );
				g.drawCircle( ft.a.x + 0.35, ft.a.y - 0.4, 0.22 );
				g.drawCircle( ft.a.x + 0.7, ft.a.y - 0.75, 0.3 );
				g.endFill();
			case "finial":
				// the stone cap where the four roof faces meet
				brush.setColor( g, 0x7a756a, palette.dark, Brush.THIN_STROKE * 0.7 );
				g.drawRect( ft.a.x - 0.16, ft.a.y - 0.16, 0.32, 0.32 );
				HDView.disc( ft.a.x, ft.a.y, 0.2, HDView.STONE, 9 );
				g.endFill();
			case "dormer":
				// a small gabled window breaking the front slope
				var sh = ft.shape;
				brush.setShadow( g, 0.25 );
				drawOffsetPolygon( g, sh, new Point( 0.15, 0.15 ) );
				g.endFill();
				brush.setColor( g, blendColor( 0xb0603c, 0xfff5e4, 0.12 ), palette.dark, Brush.THIN_STROKE * 0.8 );
				g.drawPolygon( sh );
				HDView.bevel( [for (v in sh) v], HDView.TILE, 6.5, 8 );
				g.endFill();
				g.lineStyle( Brush.THIN_STROKE * 0.7, palette.dark, 0.7 );
				g.moveToPoint( ft.a ); g.lineToPoint( ft.b );
				g.lineStyle();
				// its window, at the front edge
				brush.noStroke( g );
				g.beginFill( 0x2c3440, 0.9 );
				var w0 = GeomUtils.interpolate( sh[3], sh[2], 0.3 ), w1 = GeomUtils.interpolate( sh[3], sh[2], 0.7 );
				var inn = ft.a.subtract( ft.b );
				inn.normalize( 0.12 );
				g.moveToPoint( w0 ); g.lineToPoint( w1 ); g.lineToPoint( w1.add( inn ) ); g.lineToPoint( w0.add( inn ) ); g.lineToPoint( w0 );
				g.endFill();
			case "door":
				g.lineStyle( Brush.THIN_STROKE * 2.2, 0x2a2018, 0.9, false, null, CapsStyle.SQUARE );
				g.moveToPoint( ft.a ); g.lineToPoint( ft.b );
				g.lineStyle();
			default:
		}
	}

	// Woodpiles, barrels, haystacks, carts, wells and crates about the farmyard
	private function drawFarmProps( g:Graphics, fm:Farm ):Void {
		if (fm.props == null) return;
		for (pr in fm.props) {
			var u = new Point( Math.cos( pr.ang ), Math.sin( pr.ang ) );
			var n = new Point( -u.y, u.x );
			var c = pr.p, s = pr.size;
			inline function at( x:Float, y:Float ):Point return new Point( c.x + u.x * x + n.x * y, c.y + u.y * x + n.y * y );
			brush.setShadow( g, 0.2 );
			g.drawCircle( c.x + 0.18, c.y + 0.18, s * 0.75 );
			g.endFill();
			switch (pr.kind) {
				case "woodpile":
					// a stack of split logs, ends showing
					brush.setColor( g, 0x6e5232, palette.dark, Brush.THIN_STROKE * 0.8 );
					g.drawPolygon( new Polygon( [at( -s / 2, -0.28 ), at( s / 2, -0.28 ), at( s / 2, 0.28 ), at( -s / 2, 0.28 )] ) );
					HDView.bevel( [at( -s / 2, -0.28 ), at( s / 2, -0.28 ), at( s / 2, 0.28 ), at( -s / 2, 0.28 )], HDView.TIMBER, 0.5, 1 );
					g.endFill();
					var nl = Std.int( s / 0.19 );
					for (i in 0...nl) for (row in 0...2) {
						var lp = at( -s / 2 + 0.1 + i * (s - 0.2) / Math.max( 1, nl - 1 ), row == 0 ? -0.13 : 0.13 );
						brush.setColor( g, 0xc9a26a, 0x5a4026, Brush.THIN_STROKE * 0.5 );
						g.drawCircle( lp.x, lp.y, 0.1 );
						g.endFill();
					}
				case "barrels":
					for (k in 0...3) {
						var bp = at( (k - 1) * 0.36, k == 1 ? 0.18 : -0.05 );
						brush.setColor( g, 0x8a5e34, palette.dark, Brush.THIN_STROKE * 0.7 );
						g.drawCircle( bp.x, bp.y, 0.17 );
						HDView.dome( bp.x, bp.y, 0.17, HDView.TIMBER, 0.7, 1.1 );
						g.endFill();
						g.lineStyle( Brush.THIN_STROKE * 0.5, 0x3a2a1a, 0.9 );
						g.drawCircle( bp.x, bp.y, 0.1 );
						g.lineStyle();
					}
				case "haystack":
					brush.setColor( g, 0xd8b85a, 0x7a6230, Brush.THIN_STROKE * 0.8 );
					g.drawCircle( c.x, c.y, s * 0.62 );
					HDView.dome( c.x, c.y, s * 0.62, HDView.THATCH, 0.3, 2.4 );
					g.endFill();
					// straw swirling up to the top
					g.lineStyle( Brush.THIN_STROKE * 0.5, 0xa8883a, 0.85 );
					var steps = 28;
					for (i in 0...steps) {
						var a0 = i / steps * Math.PI * 5, a1 = (i + 1) / steps * Math.PI * 5;
						var r0 = s * 0.55 * (1 - i / steps), r1 = s * 0.55 * (1 - (i + 1) / steps);
						g.moveTo( c.x + Math.cos( a0 ) * r0, c.y + Math.sin( a0 ) * r0 );
						g.lineTo( c.x + Math.cos( a1 ) * r1, c.y + Math.sin( a1 ) * r1 );
					}
					g.lineStyle();
					g.beginFill( 0xf0dc90, 0.8 );
					g.drawCircle( c.x - s * 0.1, c.y - s * 0.1, s * 0.14 );
					g.endFill();
				case "cart":
					brush.setColor( g, 0x8a6440, palette.dark, Brush.THIN_STROKE * 0.8 );
					g.drawPolygon( new Polygon( [at( -0.45, -0.28 ), at( 0.35, -0.28 ), at( 0.35, 0.28 ), at( -0.45, 0.28 )] ) );
					HDView.bevel( [at( -0.45, -0.28 ), at( 0.35, -0.28 ), at( 0.35, 0.28 ), at( -0.45, 0.28 )], HDView.TIMBER, 0.6, 1 );
					g.endFill();
					g.lineStyle( Brush.THIN_STROKE * 0.45, 0x4a3420, 0.8 );
					for (k in 1...4) { g.moveToPoint( at( -0.45 + k * 0.2, -0.28 ) ); g.lineToPoint( at( -0.45 + k * 0.2, 0.28 ) ); }
					// shafts and wheels
					g.lineStyle( Brush.THIN_STROKE * 0.8, 0x4a3420, 1.0 );
					g.moveToPoint( at( 0.35, -0.2 ) ); g.lineToPoint( at( 0.85, -0.16 ) );
					g.moveToPoint( at( 0.35, 0.2 ) ); g.lineToPoint( at( 0.85, 0.16 ) );
					g.lineStyle();
					for (side in [-1, 1]) {
						var w0 = at( -0.22, side * 0.36 ), w1 = at( 0.08, side * 0.36 );
						g.lineStyle( Brush.THIN_STROKE * 1.6, 0x3a2a1a, 1.0, false, null, CapsStyle.ROUND );
						g.moveToPoint( w0 ); g.lineToPoint( w1 );
						g.lineStyle();
					}
				case "well":
					brush.setColor( g, 0x9a948a, palette.dark, Brush.THIN_STROKE );
					g.drawCircle( c.x, c.y, 0.48 );
					g.endFill();
					brush.noStroke( g );
					g.beginFill( 0x2c4a5c, 1.0 );
					HDView.disc( c.x, c.y, 0.48, HDView.STONE, 1.1 );
					HDView.disc( c.x, c.y, 0.27, HDView.PLAIN, 0.1 );
					HDView.line( [at( -0.6, 0 ), at( 0.6, 0 )], 0.14, HDView.TIMBER, 2 );
					g.drawCircle( c.x, c.y, 0.27 );
					g.endFill();
					// the windlass beam over it
					g.lineStyle( Brush.THIN_STROKE * 1.1, 0x5a4026, 1.0 );
					g.moveToPoint( at( -0.6, 0 ) ); g.lineToPoint( at( 0.6, 0 ) );
					g.lineStyle();
				default: // crates
					for (k in 0...2) {
						var cp = at( k * 0.42 - 0.2, k * 0.12 );
						var sz = 0.34 - k * 0.06;
						HDView.poly( [cp.add( u.scale( -sz / 2 ) ).add( n.scale( -sz / 2 ) ), cp.add( u.scale( sz / 2 ) ).add( n.scale( -sz / 2 ) ), cp.add( u.scale( sz / 2 ) ).add( n.scale( sz / 2 ) ), cp.add( u.scale( -sz / 2 ) ).add( n.scale( sz / 2 ) )], HDView.TIMBER, 0.9 );
						brush.setColor( g, 0xb08a58, palette.dark, Brush.THIN_STROKE * 0.6 );
						g.drawPolygon( new Polygon( [cp.add( u.scale( -sz / 2 ) ).add( n.scale( -sz / 2 ) ), cp.add( u.scale( sz / 2 ) ).add( n.scale( -sz / 2 ) ),
							cp.add( u.scale( sz / 2 ) ).add( n.scale( sz / 2 ) ), cp.add( u.scale( -sz / 2 ) ).add( n.scale( sz / 2 ) )] ) );
						g.endFill();
						g.lineStyle( Brush.THIN_STROKE * 0.4, 0x5a4026, 0.8 );
						g.moveToPoint( cp.add( u.scale( -sz / 2 ) ).add( n.scale( -sz / 2 ) ) ); g.lineToPoint( cp.add( u.scale( sz / 2 ) ).add( n.scale( sz / 2 ) ) );
						g.lineStyle();
					}
			}
		}
	}

	private function drawWardBuildings( g:Graphics, ward:Ward, ?roofFill:Int ):Void {
		var fill = roofFill != null ? roofFill : palette.light;
		var buildings = ward.buildings;
		var ruins = buildings != null ? buildings.filter( function( b ) return b.state == 2 ) : [];
		if (ruins.length > 0) {
			drawRuins( g, ruins );
			buildings = buildings.filter( function( b ) return b.state != 2 );
		}
		if (buildings == null || buildings.length == 0) {
			if (ruins.length > 0) return;
			brush.setColor( g, fill, palette.dark );
			for (building in ward.geometry)
				g.drawPolygon( building );
			return;
		}

		// 1. Directional drop shadows scaled by heightTier beneath buildings
		brush.setShadow( g, 0.18 );
		for (b in buildings) {
			var sOff = 0.35 + b.heightTier * 0.18;
			var off = new Point( sOff, sOff );
			drawOffsetPolygon( g, b.shape, off );
			if (b.courtyard != null)
				drawOffsetPolygon( g, b.courtyard, off );
		}
		g.endFill();

		var sun = new Point( -0.707, -0.707 );

		// 2. Building footprints (including hollow courtyards) with rich material tints & 2-facet directional roof shading
		for (b in buildings) {
			var bFill = switch (b.roofTint) {
				case 1: blendColor( fill, 0xb55a3c, 0.36 );	// warm terracotta
				case 2: blendColor( fill, 0x826040, 0.34 );	// russet timber
				case 3: blendColor( fill, 0x5e666e, 0.36 );	// weathered slate
				default: fill;
			};
			// Farm roofs show what they are covered with
			if (b.material != null) bFill = switch (b.material) {
				case "thatch": 0xc2a25e;
				case "slate": 0x66707a;
				case "flag": 0x8e897c;
				case "tile": 0xb0603c;
				default: 0x8f6c4a;	// shingle
			};
			// Shabby houses: weathered, patched roofs
			if (b.state == 1) bFill = blendColor( bFill, 0x6a5f52, 0.38 );
			brush.setColor( g, bFill, palette.dark );
			g.drawPolygon( b.shape );
			if (b.courtyard != null)
				g.drawPolygon( b.courtyard );
			g.endFill();
			var roof = b.material == "thatch" ? HDView.THATCH : HDView.roofMaterial( bFill );
			var eaves = 3.0 * (b.heightTier + 1);
			HDView.poly( [for (v in b.shape) v], roof, eaves );	// flat unless ridges give slopes below

			if (b.courtyard != null) HDView.cloister( [for (v in b.shape) v], [for (v in b.courtyard) v], roof, eaves );

			// Directional 2-facet roof shading from ridges/centroid to each edge
			if (b.courtyard == null && b.ridges != null && b.ridges.length > 0) {
				var litFill = HDView.on ? bFill : blendColor( bFill, 0xfff5e4, 0.22 );
				var darkFill = HDView.on ? bFill : blendColor( bFill, palette.dark, 0.22 );
				var poly = b.shape;
				var nVerts = poly.length;

				for (ei in 0...nVerts) {
					var v0 = poly[ei];
					var v1 = poly[(ei + 1) % nVerts];
					var emx = (v0.x + v1.x) * 0.5;
					var emy = (v0.y + v1.y) * 0.5;

					// Find nearest ridge segment to this edge midpoint
					var bestR = b.ridges[0];
					var bestD = Math.POSITIVE_INFINITY;
					for (r in b.ridges) {
						var rmx = (r.start.x + r.end.x) * 0.5;
						var rmy = (r.start.y + r.end.y) * 0.5;
						var d = (emx - rmx) * (emx - rmx) + (emy - rmy) * (emy - rmy);
						if (d < bestD) { bestD = d; bestR = r; }
					}

					var d0s = Point.distance( v0, bestR.start );
					var d0e = Point.distance( v0, bestR.end );
					var rA = d0s <= d0e ? bestR.start : bestR.end;
					var d1s = Point.distance( v1, bestR.start );
					var d1e = Point.distance( v1, bestR.end );
					var rB = d1s <= d1e ? bestR.start : bestR.end;

					var rMidX = (bestR.start.x + bestR.end.x) * 0.5;
					var rMidY = (bestR.start.y + bestR.end.y) * 0.5;
					var cx:Float;
					var cy:Float;
					if (rA == rB) {
						cx = (v0.x + v1.x + rA.x) / 3.0;
						cy = (v0.y + v1.y + rA.y) / 3.0;
					} else {
						cx = (v0.x + v1.x + rA.x + rB.x) * 0.25;
						cy = (v0.y + v1.y + rA.y + rB.y) * 0.25;
					}
					var dot = (cx - rMidX) * sun.x + (cy - rMidY) * sun.y;
					var facetFill = dot > 0 ? litFill : darkFill;

					brush.noStroke( g );
					brush.setFill( g, facetFill );
					g.moveTo( v0.x, v0.y );
					g.lineTo( v1.x, v1.y );
					g.lineTo( rB.x, rB.y );
					if (rA != rB) g.lineTo( rA.x, rA.y );
					g.lineTo( v0.x, v0.y );
					g.endFill();
					HDView.slope( v0, v1, rA, rB, roof, eaves, eaves + 2.6, HDView.fall( v0, v1, new Point( cx, cy ) ) );

					if (b.material != null)
						drawRoofCovering( g, b.material, v0, v1, rA, rB, new Point( emx, emy ), dot > 0,
							blendColor( bFill, palette.dark, 0.55 ), blendColor( bFill, 0xfff5e4, 0.35 ) );
				}

				// Crisp outer wall outline over facets
				brush.setStroke( g, palette.dark, Brush.NORMAL_STROKE, true );
				g.drawPolygon( poly );
			}
		}

		// 3. Subtle roof hip lines
		brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.65, true, 0.24 );
		for (b in buildings) {
			for (hip in b.hips) {
				g.moveToPoint( hip.start );
				g.lineToPoint( hip.end );
			}
		}

		// 4. Clean roof ridge lines with subtle sunlit highlight
		brush.setStroke( g, palette.paper, Brush.THIN_STROKE * 0.9, true, 0.34 );
		for (b in buildings) {
			for (ridge in b.ridges) {
				g.moveTo( ridge.start.x - 0.14, ridge.start.y - 0.14 );
				g.lineTo( ridge.end.x - 0.14, ridge.end.y - 0.14 );
			}
		}

		brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.9, true, 0.58 );
		for (b in buildings) {
			for (ridge in b.ridges) {
				g.moveToPoint( ridge.start );
				g.lineToPoint( ridge.end );
			}
		}

		// 5. Tiny dark chimneys on heightTier >= 1 buildings
		brush.noStroke( g );
		brush.setFill( g, palette.dark, 0.85 );
		for (b in buildings) {
			if (b.heightTier < 1 || b.ridges == null || b.ridges.length == 0) continue;
			// farm buildings carry their own stone chimneys
			if (b.material != null) continue;
			var r0 = b.ridges[0];
			var rLen = Point.distance( r0.start, r0.end );
			if (rLen < 0.8) continue;
			// Deterministic hash from position
			var hash = Math.abs( Math.sin( r0.start.x * 12.9898 + r0.start.y * 78.233 ) );
			if (b.heightTier == 1 && hash < 0.52) continue;

			var dx = (r0.end.x - r0.start.x) / rLen;
			var dy = (r0.end.y - r0.start.y) / rLen;
			var nx = -dy;
			var ny = dx;
			var t = 0.28 + (hash * 0.44);
			var cx = r0.start.x + (r0.end.x - r0.start.x) * t + nx * 0.35;
			var cy = r0.start.y + (r0.end.y - r0.start.y) * t + ny * 0.35;
			g.drawRect( cx - 0.22, cy - 0.22, 0.45, 0.45 );

			if (b.heightTier >= 2 && rLen >= 2.2) {
				var cx2 = r0.start.x + (r0.end.x - r0.start.x) * 0.72 - nx * 0.35;
				var cy2 = r0.start.y + (r0.end.y - r0.start.y) * 0.72 - ny * 0.35;
				g.drawRect( cx2 - 0.22, cy2 - 0.22, 0.45, 0.45 );
			}
		}
		g.endFill();
	}

	private static function brightenColor( c:Int, amount:Float ):Int {
		var r = (c >> 16) & 0xff;
		var g = (c >> 8) & 0xff;
		var b = c & 0xff;
		r = Std.int( Math.min( 255, r + (255 - r) * amount ) );
		g = Std.int( Math.min( 255, g + (255 - g) * amount ) );
		b = Std.int( Math.min( 255, b + (255 - b) * amount ) );
		return (r << 16) | (g << 8) | b;
	}

	private function buildLabels( model:Model ):Void {
		var placedBounds:Array<Rectangle> = [];
		var baseScale = Math.max( 0.45, model.cityRadius / 150 );

		// Collect obstacle points/rects so labels avoid thick walls, towers, and landmarks
		var wallPolys:Array<Polygon> = [];
		var towers:Array<Point> = [];
		if (model.wall != null) {
			wallPolys.push( model.wall.shape );
			for (t in model.wall.towers) towers.push( t );
		}
		if (model.innerWall != null) {
			wallPolys.push( model.innerWall.shape );
			for (t in model.innerWall.towers) towers.push( t );
		}
		if (model.citadel != null && Std.isOfType( model.citadel.ward, Castle )) {
			var cw = cast( model.citadel.ward, Castle ).wall;
			if (cw != null) {
				wallPolys.push( cw.shape );
				for (t in cw.towers) towers.push( t );
			}
		}

		// 1. Prioritized district/ward names (city title is rendered in TownScene HUD)
		var wardsToLabel = model.patches.filter( function( p )
			return p.withinCity && p.ward != null && p.ward.name != null );
		wardsToLabel.sort( function( a, b )
			return wardPriority( a.ward ) - wardPriority( b.ward ) );

		for (patch in wardsToLabel) {
			var c = patch.shape.center;
			var isMajor = wardPriority( patch.ward ) <= 5;
			tryPlaceLabel( patch.ward.name, c.x, c.y, baseScale * 0.19, 19, isMajor, !isMajor, placedBounds, true, model, wallPolys, towers );
		}

		// 2. Outer gate names
		if (model.border != null) {
			for (gate in model.border.gates) {
				var gateName = model.getGateName( gate );
				if (gateName == null) continue;
				var dir = gate.subtract( model.center );
				if (dir.length > 0)
					dir.normalize( 10 * baseScale + 5 );
				var pos = gate.add( dir );
				tryPlaceLabel( gateName, pos.x, pos.y, baseScale * 0.17, 17, false, false, placedBounds, true, model, wallPolys, towers );
			}
		}
	}

	private static function wardPriority( ward:Ward ):Int {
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

	private function labelObstaclePenalty( rect:Rectangle, model:Model, wallPolys:Array<Polygon>, towers:Array<Point> ):Float {
		var penalty = 0.0;
		var cx = rect.x + rect.width * 0.5;
		var cy = rect.y + rect.height * 0.5;
		var samples = [
			new Point( cx, cy ),
			new Point( rect.left + rect.width * 0.2, cy ),
			new Point( rect.right - rect.width * 0.2, cy ),
			new Point( cx, rect.top ),
			new Point( cx, rect.bottom )
		];

		for (t in towers) {
			if (rect.contains( t.x, t.y ) || Point.distance( new Point( cx, cy ), t ) < Math.max( rect.width, rect.height ) * 0.5 + 2.2)
				penalty += 12.0;
		}

		for (wp in wallPolys) {
			wp.forEdge( function( p0:Point, p1:Point ) {
				for (sp in samples) {
					if (Ward.pointToSegmentDist( sp, p0, p1 ) < 1.8) {
						penalty += 8.0;
						break;
					}
				}
			} );
		}

		if (model.river != null && model.river.length >= 2) {
			var rClear = model.riverWidth * 0.6;
			for (sp in samples) {
				if (model.distToRiver( sp ) < rClear) {
					penalty += 5.0;
					break;
				}
			}
		}

		return penalty;
	}

	private function tryPlaceLabel( text:String, cx:Float, cy:Float, scale:Float, fontSize:Int, bold:Bool, italic:Bool, placed:Array<Rectangle>, allowNudge:Bool, model:Model, wallPolys:Array<Polygon>, towers:Array<Point> ):Bool {
		var label = new Sprite();
		var isLightPaper = (((palette.paper >> 16) & 0xff) + ((palette.paper >> 8) & 0xff) + (palette.paper & 0xff)) > 380;
		var haloColor = isLightPaper ? brightenColor( palette.paper, 0.82 ) : palette.paper;

		var fmtMain = new TextFormat( "Georgia, Times New Roman, serif", fontSize, palette.dark, bold, italic, null, null, null, TextFormatAlign.CENTER );
		var fmtHalo = new TextFormat( "Georgia, Times New Roman, serif", fontSize, haloColor, bold, italic, null, null, null, TextFormatAlign.CENTER );

		var tf = new TextField();
		tf.autoSize = TextFieldAutoSize.LEFT;
		tf.selectable = false;
		tf.mouseEnabled = false;
		tf.defaultTextFormat = fmtMain;
		tf.text = text;

		var w = tf.textWidth + 4;
		var h = tf.textHeight + 4;

		// 12-way thick bright halo so labels stay crisp over dark walls, roofs, and bridges
		var haloOffsets = [
			[-2.4, 0.0], [2.4, 0.0], [0.0, -2.4], [0.0, 2.4],
			[-1.8, -1.8], [1.8, -1.8], [-1.8, 1.8], [1.8, 1.8],
			[-1.2, 0.0], [1.2, 0.0], [0.0, -1.2], [0.0, 1.2]
		];
		for (ho in haloOffsets) {
			var htf = new TextField();
			htf.autoSize = TextFieldAutoSize.LEFT;
			htf.selectable = false;
			htf.mouseEnabled = false;
			htf.defaultTextFormat = fmtHalo;
			htf.text = text;
			htf.x = -w / 2 + ho[0];
			htf.y = -h / 2 + ho[1];
			label.addChild( htf );
		}

		tf.x = -w / 2;
		tf.y = -h / 2;
		label.addChild( tf );
		label.scaleX = label.scaleY = scale;

		var worldW = w * scale;
		var worldH = h * scale;
		var margin = 2.6;

		var candidateOffsets:Array<{dx:Float, dy:Float}> = [{dx: 0.0, dy: 0.0}];
		if (allowNudge) {
			candidateOffsets.push( {dx: 0.0, dy: -worldH * 1.15} );
			candidateOffsets.push( {dx: 0.0, dy: worldH * 1.15} );
			candidateOffsets.push( {dx: -worldW * 0.35, dy: 0.0} );
			candidateOffsets.push( {dx: worldW * 0.35, dy: 0.0} );
			candidateOffsets.push( {dx: 0.0, dy: -worldH * 2.1} );
			candidateOffsets.push( {dx: 0.0, dy: worldH * 2.1} );
		}

		var bestRect:Null<Rectangle> = null;
		var bestX = cx;
		var bestY = cy;
		var bestScore = Math.POSITIVE_INFINITY;

		for (idx in 0...candidateOffsets.length) {
			var off = candidateOffsets[idx];
			var rect = new Rectangle(
				cx + off.dx - worldW / 2 - margin,
				cy + off.dy - worldH / 2 - margin,
				worldW + margin * 2,
				worldH + margin * 2
			);
			var overlaps = false;
			for (other in placed) {
				if (rect.intersects( other )) {
					overlaps = true;
					break;
				}
			}
			if (overlaps) continue;

			// Prefer centered spot slightly unless obstacles push it away
			var score = idx * 0.35 + labelObstaclePenalty( rect, model, wallPolys, towers );
			if (score < bestScore) {
				bestScore = score;
				bestRect = rect;
				bestX = cx + off.dx;
				bestY = cy + off.dy;
				if (score == 0.0) break;
			}
		}

		if (bestRect != null) {
			label.x = bestX;
			label.y = bestY;
			labelsLayer.addChild( label );
			placed.push( bestRect );
			return true;
		}
		return false;
	}
}