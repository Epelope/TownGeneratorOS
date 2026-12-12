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

import com.watabou.geom.Polygon;

import com.watabou.towngenerator.wards.*;
import com.watabou.towngenerator.building.CurtainWall;
import com.watabou.towngenerator.building.HeroStructure;
import com.watabou.towngenerator.building.Model;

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

		brush = new Brush( palette );

		var model = Model.instance;

		for (road in model.roads) {
			var roadView = new Shape();
			drawRoad( roadView.graphics, road );
			addChild( roadView );
		}

		// Ground-level ward fills (paved streets, farm patchwork, park lawns, cemetery grounds) sit beneath the river/sea layer
		var groundLayer = new Shape();
		for (patch in model.patches) {
			if (patch.withinWater || patch.ward == null) continue;
			if (patch.withinCity) {
				var streetTint = (patch.withinWalls && !Std.isOfType( patch.ward, Slum )) ?
					blendColor( palette.paper, 0xe8e1d3, 0.48 ) :
					blendColor( palette.paper, 0x9b866d, 0.24 );
				brush.setFill( groundLayer.graphics, streetTint, 0.60 );
				brush.noStroke( groundLayer.graphics );
				groundLayer.graphics.drawPolygon( patch.shape );
				groundLayer.graphics.endFill();
			}
			if (Std.isOfType( patch.ward, Farm )) {
				var fm:Farm = cast patch.ward;
				if (fm.fields != null) {
					for (f in fm.fields) {
						var fColor = switch (f.tint) {
							case 0: palette.foliage;
							case 1: 0x9fb074;
							case 2: 0xc7b67b;
							default: 0x879964;
						};
						brush.setFill( groundLayer.graphics, fColor, 0.34 );
						brush.noStroke( groundLayer.graphics );
						groundLayer.graphics.drawPolygon( f.shape );
						groundLayer.graphics.endFill();
					}
				}
				if (fm.hedgerows != null) {
					brush.setStroke( groundLayer.graphics, palette.foliage, Brush.THIN_STROKE * 1.4, false, 0.55 );
					for (hr in fm.hedgerows) {
						groundLayer.graphics.moveToPoint( hr.a );
						groundLayer.graphics.lineToPoint( hr.b );
					}
				}
			} else if (Std.isOfType( patch.ward, Park )) {
				var pk:Park = cast patch.ward;
				if (pk.lawn != null) {
					brush.setFill( groundLayer.graphics, palette.foliage, 0.24 );
					brush.noStroke( groundLayer.graphics );
					groundLayer.graphics.drawPolygon( pk.lawn );
					groundLayer.graphics.endFill();
				}
			} else if (Std.isOfType( patch.ward, CemeteryWard )) {
				var cem:CemeteryWard = cast patch.ward;
				if (cem.enclosure != null) {
					brush.setFill( groundLayer.graphics, palette.foliage, 0.22 );
					brush.setStroke( groundLayer.graphics, palette.dark, Brush.THIN_STROKE, true, 0.6 );
					groundLayer.graphics.drawPolygon( cem.enclosure );
					groundLayer.graphics.endFill();
				}
			} else if (Std.isOfType( patch.ward, MonasteryWard )) {
				var mon:MonasteryWard = cast patch.ward;
				if (mon.garth != null) {
					brush.setFill( groundLayer.graphics, palette.foliage, 0.30 );
					brush.noStroke( groundLayer.graphics );
					groundLayer.graphics.drawPolygon( mon.garth );
					groundLayer.graphics.endFill();
				}
			}
		}
		addChild( groundLayer );

		var waterLayer = new Shape();
		drawWater( waterLayer.graphics, model );
		addChild( waterLayer );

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
					drawBuilding( g, patch.ward.geometry, palette.light, palette.dark, Brush.NORMAL_STROKE * 2 );
				case Cathedral:
					drawBuilding( g, patch.ward.geometry, palette.light, palette.dark, Brush.NORMAL_STROKE );
				case Market:
					brush.setColor( g, palette.light, palette.dark );
					for (building in patch.ward.geometry)
						g.drawPolygon( building );
				case CraftsmenWard, MerchantWard, GateWard, Farm:
					drawWardBuildings( g, patch.ward );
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
						brush.setFill( g, palette.foliage, 0.65 );
						brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.65, true, 0.4 );
						for (tree in pat.gardens)
							g.drawPolygon( tree );
						g.endFill();
					}
				case MilitaryWard:
					drawWardBuildings( g, patch.ward );
					var mil:MilitaryWard = cast patch.ward;
					if (mil.tents != null && mil.tents.length > 0) {
						brush.setColor( g, palette.paper, palette.dark, Brush.THIN_STROKE * 0.85 );
						for (tent in mil.tents)
							g.drawPolygon( tent );
						g.endFill();
					}
				case TanneryWard:
					var tan:TanneryWard = cast patch.ward;
					if (tan.vats != null && tan.vats.length > 0) {
						brush.setColor( g, palette.water, palette.dark, Brush.THIN_STROKE * 0.9 );
						for (vat in tan.vats)
							g.drawPolygon( vat );
						g.endFill();
					}
					drawWardBuildings( g, patch.ward );
				case MonasteryWard:
					var mon:MonasteryWard = cast patch.ward;
					if (mon.garthTrees != null && mon.garthTrees.length > 0) {
						brush.setFill( g, palette.foliage, 0.72 );
						brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.65, true, 0.4 );
						for (tree in mon.garthTrees)
							g.drawPolygon( tree );
						g.endFill();
					}
					drawBuilding( g, patch.ward.geometry, palette.medium, palette.dark, Brush.NORMAL_STROKE * 1.1 );
				case Park:
					brush.setFill( g, palette.foliage, 0.72 );
					brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.7, true, 0.45 );
					for (tree in patch.ward.geometry)
						g.drawPolygon( tree );
					g.endFill();
				case UniversityWard:
					drawBuilding( g, patch.ward.geometry, palette.medium, palette.dark, Brush.NORMAL_STROKE * 1.2 );
				case CemeteryWard:
					brush.setColor( g, palette.light, palette.dark, Brush.THIN_STROKE );
					for (stone in patch.ward.geometry)
						g.drawPolygon( stone );
				case HarborWard:
					var harbor:HarborWard = cast patch.ward;
					if (harbor.piers != null && harbor.piers.length > 0) {
						var pierWood = blendColor( palette.light, 0x826040, 0.52 );
						brush.setShadow( g, 0.16 );
						for (dock in harbor.piers)
							drawOffsetPolygon( g, dock, new Point( 0.4, 0.4 ) );
						g.endFill();

						brush.setColor( g, pierWood, palette.dark, Brush.THIN_STROKE * 1.1 );
						for (dock in harbor.piers)
							g.drawPolygon( dock );
						g.endFill();
					}
					drawWardBuildings( g, patch.ward );
				case ArenaWard:
					var arena:ArenaWard = cast patch.ward;
					if (patch.ward.geometry != null && patch.ward.geometry.length > 0) {
						var outerRing = patch.ward.geometry[0];
						var innerRing = arena.innerRing;
						brush.setShadow( g, 0.16 );
						drawSmoothClosedCurve( g, outerRing, new Point( 0.5, 0.5 ) );
						if (innerRing != null) drawSmoothClosedCurve( g, innerRing, new Point( 0.5, 0.5 ) );
						g.endFill();

						brush.setColor( g, palette.medium, palette.dark, Brush.NORMAL_STROKE * 1.5, false );
						drawSmoothClosedCurve( g, outerRing );
						if (innerRing != null) drawSmoothClosedCurve( g, innerRing );
						g.endFill();
					}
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

		labelsLayer = new Sprite();
		labelsLayer.mouseEnabled = false;
		labelsLayer.mouseChildren = false;
		addChild( labelsLayer );
		buildLabels( model );
	}

	public static function computeCoastPolylines( model:Model ):{rawVerts:Int, perturbedVerts:Int, lines:Array<Array<Point>>} {
		var lines:Array<Array<Point>> = [];
		var rawVerts = 0;
		var perturbedVerts = 0;
		if (model != null && model.waterbody != null && model.waterbody.length > 0) {
			for (wp in model.waterbody) {
				wp.shape.forEdge( function( v0:Point, v1:Point ) {
					var n = model.getNeighbour( wp, v0 );
					if (n == null || !n.withinWater) {
						rawVerts += 2;
						var dx = v1.x - v0.x;
						var dy = v1.y - v0.y;
						var len = Math.sqrt( dx * dx + dy * dy );
						var segs = len > 12.0 ? 4 : (len > 5.0 ? 3 : 2);
						var nx = len > 1e-4 ? -dy / len : 0.0;
						var ny = len > 1e-4 ? dx / len : 0.0;
						var poly:Array<Point> = [v0];
						for (k in 1...segs) {
							var t = k / segs;
							var px = v0.x + dx * t;
							var py = v0.y + dy * t;
							var jitter = Math.sin( px * 0.41 + py * 0.67 ) * Math.min( 1.8, len * 0.10 );
							poly.push( new Point( px + nx * jitter, py + ny * jitter ) );
						}
						poly.push( v1 );
						perturbedVerts += poly.length;
						lines.push( poly );
					}
				} );
			}
		}
		return {rawVerts: rawVerts, perturbedVerts: perturbedVerts, lines: lines};
	}

	private function drawWater( g:Graphics, model:Model ):Void {
		var hasSea = model.waterbody != null && model.waterbody.length > 0;
		var hasRiver = model.river != null && model.river.length >= 2;

		var sandyShore = blendColor( palette.paper, 0xb8aa8e, 0.45 );
		var shallowWater = blendColor( palette.water, 0xc9dce3, 0.42 );
		var deepWater = blendColor( palette.water, 0x5c7c8f, 0.28 );

		// Build deterministic jittered coastline polylines so sea cliffs/beaches curve organically
		var coastLines = computeCoastPolylines( model ).lines;

		// 1. Outer sandy/rocky shore bank beneath water
		if (hasSea) {
			g.lineStyle( Brush.NORMAL_STROKE * 10.0, sandyShore, 0.85, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			for (cl in coastLines) g.drawPolyline( cl );
		}
		if (hasRiver) {
			g.lineStyle( model.riverWidth + Brush.NORMAL_STROKE * 9.0, sandyShore, 0.80, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.drawPolyline( model.river );
		}

		// 2. Deep inner sea fill + shallow turquoise-slate coastal band
		if (hasSea) {
			brush.noStroke( g );
			brush.setFill( g, deepWater );
			for (wp in model.waterbody)
				g.drawPolygon( wp.shape );
			g.endFill();

			// Shallow coastal shoals band along the organic coastline
			g.lineStyle( Brush.NORMAL_STROKE * 6.5, shallowWater, 0.72, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			for (cl in coastLines) g.drawPolyline( cl );

			// Crisp shoreline edge
			g.lineStyle( Brush.NORMAL_STROKE * 2.2, palette.shore, 0.92, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			for (cl in coastLines) g.drawPolyline( cl );

			// Subtle curved wave-ripple strokes across open water
			g.lineStyle( Brush.THIN_STROKE * 0.9, shallowWater, 0.36, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			for (wp in model.waterbody) {
				var c = wp.shape.centroid;
				if (Math.abs( wp.shape.square ) < 60.0) continue;
				var h = Math.sin( c.x * 0.37 + c.y * 0.53 );
				if (h < -0.2) continue;
				var rw = 2.5 + Math.abs( h ) * 2.5;
				g.moveTo( c.x - rw, c.y );
				g.curveTo( c.x, c.y - 0.55, c.x + rw, c.y );
			}
		}

		// 3. Multi-tone river (shallow bank + main channel + deeper center current)
		if (hasRiver) {
			g.lineStyle( model.riverWidth + Brush.NORMAL_STROKE * 4.0, palette.shore, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.drawPolyline( model.river );

			g.lineStyle( model.riverWidth, shallowWater, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.drawPolyline( model.river );

			g.lineStyle( model.riverWidth * 0.65, palette.water, 1.0, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.drawPolyline( model.river );
		}

		// 4. Scatter 8-20 small moored sailboats/barges along harbor piers, coastlines & river
		drawMooredShips( g, model, hasSea, hasRiver );
	}

	public static function isWaterPoint( pt:Point, model:Model ):Bool {
		if (model == null) return false;
		if (model.waterbody != null) {
			for (wp in model.waterbody)
				if (com.watabou.towngenerator.building.Building.pointInPolygon( pt, wp.shape ))
					return true;
		}
		if (model.river != null && model.river.length >= 2) {
			if (model.distToRiver( pt ) < model.riverWidth * 0.44)
				return true;
		}
		return false;
	}

	public static function computeMooredShips( model:Model ):Array<{p:Point, ang:Float}> {
		var spots:Array<{p:Point, ang:Float}> = [];
		var hasSea = model.waterbody != null && model.waterbody.length > 0;
		var hasRiver = model.river != null && model.river.length >= 2;

		// Near HarborWard piers
		for (patch in model.patches) {
			if (patch.ward != null && Std.isOfType( patch.ward, HarborWard )) {
				var hw:HarborWard = cast patch.ward;
				if (hw.piers != null) {
					for (pier in hw.piers) {
						var c = pier.centroid;
						var ang = Ward.longestEdgeAngle( pier );
						var off = new Point( Math.cos( ang + Math.PI * 0.5 ) * 1.4, Math.sin( ang + Math.PI * 0.5 ) * 1.4 );
						var cand = c.add( off );
						if (isWaterPoint( cand, model ))
							spots.push( {p: cand, ang: ang} );
						else if (isWaterPoint( c, model ))
							spots.push( {p: c, ang: ang} );
					}
				}
			}
		}

		// Along coastal waterbody edges near city
		if (hasSea) {
			for (wp in model.waterbody) {
				var c = wp.shape.centroid;
				if (Point.distance( c, model.center ) < model.cityRadius * 1.45 && Math.abs( wp.shape.square ) > 45.0) {
					var h = Math.sin( c.x * 0.91 + c.y * 0.47 );
					if (h > 0.15 && isWaterPoint( c, model ))
						spots.push( {p: c, ang: h * Math.PI} );
				}
			}
		}

		// Along river channel away from bridges
		if (hasRiver && model.river.length >= 3) {
			for (i in 1...(model.river.length - 1)) {
				if (i % 2 != 0) continue;
				var rp = model.river[i];
				var clearBridge = true;
				if (model.bridges != null) {
					for (br in model.bridges) {
						if (Point.distance( rp, br.start ) < 4.5 || Point.distance( rp, br.end ) < 4.5) {
							clearBridge = false;
							break;
						}
					}
				}
				if (clearBridge && isWaterPoint( rp, model )) {
					var dir = model.river[i + 1].subtract( model.river[i - 1] );
					spots.push( {p: rp, ang: Math.atan2( dir.y, dir.x )} );
				}
			}
		}

		var maxShips = Std.int( Math.min( 18, spots.length ) );
		return spots.slice( 0, maxShips );
	}

	private function drawMooredShips( g:Graphics, model:Model, hasSea:Bool, hasRiver:Bool ):Void {
		var ships = computeMooredShips( model );
		var hullWood = blendColor( palette.light, 0x826040, 0.65 );
		for (si in 0...ships.length) {
			var sp = ships[si];
			var len = 1.4 + (si % 3) * 0.35;
			var wid = 0.55 + (si % 2) * 0.18;
			var u = new Point( Math.cos( sp.ang ), Math.sin( sp.ang ) );
			var n = new Point( -u.y, u.x );
			var p0 = sp.p.add( u.scale( len * 0.55 ) );
			var p1 = sp.p.add( n.scale( wid * 0.5 ) );
			var p2 = sp.p.subtract( u.scale( len * 0.45 ) ).add( n.scale( wid * 0.35 ) );
			var p3 = sp.p.subtract( u.scale( len * 0.45 ) ).subtract( n.scale( wid * 0.35 ) );
			var p4 = sp.p.subtract( n.scale( wid * 0.5 ) );

			// Shadow
			brush.noStroke( g );
			brush.setFill( g, palette.dark, 0.20 );
			g.moveTo( p0.x + 0.3, p0.y + 0.3 );
			g.lineTo( p1.x + 0.3, p1.y + 0.3 );
			g.lineTo( p2.x + 0.3, p2.y + 0.3 );
			g.lineTo( p3.x + 0.3, p3.y + 0.3 );
			g.lineTo( p4.x + 0.3, p4.y + 0.3 );
			g.endFill();

			// Hull
			brush.setColor( g, hullWood, palette.dark, Brush.THIN_STROKE * 0.85 );
			g.moveToPoint( p0 );
			g.lineToPoint( p1 );
			g.lineToPoint( p2 );
			g.lineToPoint( p3 );
			g.lineToPoint( p4 );
			g.lineToPoint( p0 );
			g.endFill();

			// Tiny mast & sail line
			g.lineStyle( Brush.THIN_STROKE * 0.85, palette.paper, 0.9 );
			g.moveToPoint( sp.p.subtract( n.scale( wid * 0.8 ) ) );
			g.lineToPoint( sp.p.add( n.scale( wid * 0.8 ) ) );
			brush.noStroke( g );
			brush.setFill( g, palette.dark );
			g.drawCircle( sp.p.x, sp.p.y, 0.16 );
			g.endFill();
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
				}
				g.endFill();
			}
		}

		// 3. Curved deck fill & parapet walls
		brush.noStroke( g );
		brush.setFill( g, palette.bridge );
		g.drawPolygon( ribbon );
		g.endFill();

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
			for (tp in turrets)
				g.drawPolygon( tp );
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
			drawGate( g, wall.shape, gate, large );

		for (t in wall.towers) {
			var isCorner = wall.shape.contains( t );
			var r = Brush.THICK_STROKE * (large ? (isCorner ? 1.5 : 1.2) : (isCorner ? 1.15 : 0.92));
			drawTower( g, t, r, palette.medium, 1.0, isCorner );
		}
	}

	private function drawInnerWall( g:Graphics, wall:CurtainWall ):Void {
		var outerW = Brush.THICK_STROKE * 0.78 * 1.15;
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
			var prevPt = wall.shape.prev( gate );
			var nextPt = wall.shape.next( gate );
			var dPrev = prevPt.subtract( gate );
			var dNext = nextPt.subtract( gate );
			var tR = Brush.THICK_STROKE * 0.85;
			var dist = Ward.MAIN_STREET * 0.58 + tR * 0.38;
			var p1 = dPrev.length > 0.001 ? gate.add( dPrev.norm( Math.min( dist, dPrev.length * 0.42 ) ) ) : gate;
			var p2 = dNext.length > 0.001 ? gate.add( dNext.norm( Math.min( dist, dNext.length * 0.42 ) ) ) : gate;

			g.lineStyle( Brush.THICK_STROKE * 0.85, palette.dark, 0.92, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.moveToPoint( p1 );
			g.lineToPoint( gate );
			g.lineToPoint( p2 );
			g.lineStyle( Brush.THICK_STROKE * 0.35, palette.medium, 0.92, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.moveToPoint( p1 );
			g.lineToPoint( gate );
			g.lineToPoint( p2 );

			drawTower( g, p1, tR, palette.light, 0.92, true );
			drawTower( g, p2, tR, palette.light, 0.92, true );
		}

		for (t in wall.towers) {
			var isCorner = wall.shape.contains( t );
			drawTower( g, t, Brush.THICK_STROKE * 0.78 * (isCorner ? 1.25 : 1.0), palette.light, 0.92, isCorner );
		}
	}

	public static function computeWaterGates( wall:CurtainWall, model:Model ):Array<{hit:Point, t1:Point, t2:Point, rDir:Point, rPerp:Point, halfRiv:Float}> {
		var gates:Array<{hit:Point, t1:Point, t2:Point, rDir:Point, rPerp:Point, halfRiv:Float}> = [];
		if (wall == null || model == null || model.river == null || model.river.length < 2) return gates;
		var len = wall.shape.length;
		var halfRiv = model.riverWidth * 0.5 + 0.45;
		for (i in 0...len) {
			if (!wall.segments[i]) continue;
			var a = wall.shape[i];
			var b = wall.shape[(i + 1) % len];
			for (ri in 0...(model.river.length - 1)) {
				var r0 = model.river[ri];
				var r1 = model.river[ri + 1];
				var denom = (a.x - b.x) * (r0.y - r1.y) - (a.y - b.y) * (r0.x - r1.x);
				if (Math.abs( denom ) < 1e-6) continue;
				var t = ((a.x - r0.x) * (r0.y - r1.y) - (a.y - r0.y) * (r0.x - r1.x)) / denom;
				var u = -((a.x - b.x) * (a.y - r0.y) - (a.y - b.y) * (a.x - r0.x)) / denom;
				if (t >= 0.0 && t <= 1.0 && u >= 0.0 && u <= 1.0) {
					var hit = new Point( a.x + t * (b.x - a.x), a.y + t * (b.y - a.y) );
					var rDir = r1.subtract( r0 );
					if (rDir.length < 1e-4) continue;
					rDir.normalize( 1.0 );
					var rPerp = new Point( -rDir.y, rDir.x );
					var t1 = hit.add( rPerp.scale( halfRiv ) );
					var t2 = hit.subtract( rPerp.scale( halfRiv ) );
					gates.push( {hit: hit, t1: t1, t2: t2, rDir: rDir, rPerp: rPerp, halfRiv: halfRiv} );
				}
			}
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

			drawTower( g, wg.t1, towerR, palette.medium, 1.0, true );
			drawTower( g, wg.t2, towerR, palette.medium, 1.0, true );
		}
	}

	private function drawTower( g:Graphics, p:Point, r:Float, fill:Int, alpha:Float=1.0, crenellated:Bool=true ) {
		// Directional drop shadow
		brush.noStroke( g );
		g.beginFill( 0x000000, 0.22 * alpha );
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

	private function drawGate( g:Graphics, wall:Polygon, gate:Point, large:Bool ) {
		var prevPt = wall.prev( gate );
		var nextPt = wall.next( gate );
		var dPrev = prevPt.subtract( gate );
		var dNext = nextPt.subtract( gate );

		// Twin flanking round stone gatehouse bastions straddling the road gap
		var towerR = Brush.THICK_STROKE * (large ? 1.35 : 1.05);
		var dist = Ward.MAIN_STREET * 0.65 + towerR * 0.4;
		var p1 = dPrev.length > 0.001 ? gate.add( dPrev.norm( Math.min( dist, dPrev.length * 0.42 ) ) ) : gate;
		var p2 = dNext.length > 0.001 ? gate.add( dNext.norm( Math.min( dist, dNext.length * 0.42 ) ) ) : gate;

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

		drawTower( g, p1, towerR, palette.medium, 1.0, true );
		drawTower( g, p2, towerR, palette.medium, 1.0, true );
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

		// Concentric stepped-roof lines & lit dome highlight on major civic/castle keeps
		brush.setStroke( g, line, Brush.THIN_STROKE * 0.9, false, 0.30 );
		for (block in blocks) {
			if (block.length >= 4 && Math.abs( block.square ) >= 14.0) {
				var inset = block.shrinkEq( 0.65 );
				if (inset != null && inset.length >= 3 && Math.abs( inset.square ) >= 4.0) {
					brush.setFill( g, blendColor( roofColor, 0xfff5e4, 0.18 ), 0.55 );
					g.drawPolygon( inset );
					g.endFill();
				}
			}
			// Radial dome highlight if octagonal/circular
			if (block.length >= 8) {
				var c = block.centroid;
				var rad = Math.sqrt( Math.abs( block.square ) / Math.PI ) * 0.45;
				brush.noStroke( g );
				brush.setFill( g, 0xfff5e4, 0.24 );
				g.drawCircle( c.x - rad * 0.3, c.y - rad * 0.3, rad );
				g.endFill();
			}
		}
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
		}

		for (l in yd.lines) {
			brush.setStroke( g, lineColor( l.role ), l.width, false, l.alpha );
			g.moveTo( l.a.x, l.a.y );
			g.lineTo( l.b.x, l.b.y );
		}

		for (d in yd.dots) {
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
					case DarkFeature: blendColor( palette.medium, palette.dark, 0.45 );
				};
				var alpha = part.role == Garden ? 0.78 : 1.0;
				brush.setColor( g, fill, palette.dark, Brush.NORMAL_STROKE * part.strokeWidth, false, alpha );
				g.drawPolygon( part.shape );
				g.endFill();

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

	private function drawWardBuildings( g:Graphics, ward:Ward, ?roofFill:Int ):Void {
		var fill = roofFill != null ? roofFill : palette.light;
		var buildings = ward.buildings;
		if (buildings == null || buildings.length == 0) {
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
			brush.setColor( g, bFill, palette.dark );
			g.drawPolygon( b.shape );
			if (b.courtyard != null)
				g.drawPolygon( b.courtyard );
			g.endFill();

			// Directional 2-facet roof shading from ridges/centroid to each edge
			if (b.courtyard == null && b.ridges != null && b.ridges.length > 0) {
				var litFill = blendColor( bFill, 0xfff5e4, 0.22 );
				var darkFill = blendColor( bFill, palette.dark, 0.22 );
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