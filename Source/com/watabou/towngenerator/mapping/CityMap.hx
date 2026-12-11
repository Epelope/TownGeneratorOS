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
				case CraftsmenWard, MerchantWard, GateWard, Slum, AdministrationWard, MilitaryWard, PatriciateWard, Farm:
					drawWardBuildings( g, patch.ward );
				case Park:
					var pk:Park = cast patch.ward;
					if (pk.lawn != null) {
						brush.setFill( g, palette.foliage, 0.24 );
						brush.noStroke( g );
						g.drawPolygon( pk.lawn );
						g.endFill();
					}
					brush.setFill( g, palette.foliage, 0.72 );
					brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.7, true, 0.45 );
					for (tree in patch.ward.geometry)
						g.drawPolygon( tree );
					g.endFill();
				case UniversityWard:
					drawBuilding( g, patch.ward.geometry, palette.medium, palette.dark, Brush.NORMAL_STROKE * 1.2 );
				case CemeteryWard:
					var cem:CemeteryWard = cast patch.ward;
					if (cem.enclosure != null) {
						brush.setFill( g, palette.foliage, 0.22 );
						brush.setStroke( g, palette.dark, Brush.THIN_STROKE, true, 0.6 );
						g.drawPolygon( cem.enclosure );
						g.endFill();
					}
					brush.setColor( g, palette.light, palette.dark, Brush.THIN_STROKE );
					for (stone in patch.ward.geometry)
						g.drawPolygon( stone );
				case HarborWard:
					brush.setColor( g, palette.light, palette.dark, Brush.NORMAL_STROKE * 1.1 );
					for (dock in patch.ward.geometry)
						g.drawPolygon( dock );
				case ArenaWard:
					drawBuilding( g, patch.ward.geometry, palette.medium, palette.dark, Brush.NORMAL_STROKE * 1.5 );
				default:
					patchDrawn = false;
			}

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

	private function drawWater( g:Graphics, model:Model ):Void {
		var hasSea = model.waterbody != null && model.waterbody.length > 0;
		var hasRiver = model.river != null && model.river.length >= 2;

		// 1. Draw all shorelines & riverbanks first so the river merges seamlessly into the sea
		if (hasSea) {
			g.lineStyle( Brush.NORMAL_STROKE * 3, palette.shore, 1, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			for (wp in model.waterbody) {
				wp.shape.forEdge( function( v0:Point, v1:Point ) {
					var n = model.getNeighbour( wp, v0 );
					if (n == null || !n.withinWater) {
						g.moveToPoint( v0 );
						g.lineToPoint( v1 );
					}
				} );
			}
		}

		if (hasRiver) {
			g.lineStyle( model.riverWidth + Brush.NORMAL_STROKE * 4, palette.shore, 1, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.drawPolyline( model.river );
		}

		// 2. Fill all water bodies and river channel on top of the bank strokes
		if (hasSea) {
			brush.noStroke( g );
			brush.setFill( g, palette.water );
			for (wp in model.waterbody)
				g.drawPolygon( wp.shape );
			g.endFill();
		}

		if (hasRiver) {
			g.lineStyle( model.riverWidth, palette.water, 1, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.drawPolyline( model.river );
		}
	}

	private function drawBridge( g:Graphics, bridge:Bridge ):Void {
		var dir = bridge.end.subtract( bridge.start );
		var len = dir.length;
		if (len < 0.001) return;
		var u = dir.clone();
		u.normalize( 1 );
		var n = new Point( -u.y, u.x );
		var halfW = bridge.width * 0.5;
		var parapetW = Brush.NORMAL_STROKE * 1.6;

		// 1. Subtle water shadow beneath bridge
		g.lineStyle( bridge.width + parapetW * 2, palette.dark, 0.18, false, null, CapsStyle.NONE );
		g.moveTo( bridge.start.x + 0.6, bridge.start.y + 0.6 );
		g.lineTo( bridge.end.x + 0.6, bridge.end.y + 0.6 );

		// 2. Stone abutments anchoring each end into the riverbanks
		var abutLen = 1.1;
		var abutW = halfW + parapetW + 0.55;
		brush.noStroke( g );
		brush.setFill( g, palette.dark );
		for (endPt in [bridge.start, bridge.end]) {
			var dirSign = endPt == bridge.start ? 1.0 : -1.0;
			var p0 = endPt.add( u.scale( dirSign * -0.4 ) ).add( n.scale( abutW ) );
			var p1 = endPt.add( u.scale( dirSign * abutLen ) ).add( n.scale( halfW + parapetW ) );
			var p2 = endPt.add( u.scale( dirSign * abutLen ) ).subtract( n.scale( halfW + parapetW ) );
			var p3 = endPt.add( u.scale( dirSign * -0.4 ) ).subtract( n.scale( abutW ) );
			g.moveToPoint( p0 );
			g.lineToPoint( p1 );
			g.lineToPoint( p2 );
			g.lineToPoint( p3 );
			g.lineToPoint( p0 );
		}
		g.endFill();

		// 3. Stone parapet walls & paved roadway deck
		g.lineStyle( bridge.width + parapetW * 2, palette.dark, 1, false, null, CapsStyle.NONE );
		g.moveToPoint( bridge.start );
		g.lineToPoint( bridge.end );

		g.lineStyle( bridge.width, palette.bridge, 1, false, null, CapsStyle.NONE );
		g.moveToPoint( bridge.start );
		g.lineToPoint( bridge.end );

		// 4. Central roadway highlight & subtle stone arch ribs
		g.lineStyle( bridge.width * 0.55, palette.paper, 0.55, false, null, CapsStyle.NONE );
		g.moveToPoint( bridge.start );
		g.lineToPoint( bridge.end );

		var nRibs = Std.int( Math.max( 2, Math.floor( len / 2.2 ) ) );
		g.lineStyle( Brush.THIN_STROKE * 0.85, palette.dark, 0.45, false, null, CapsStyle.NONE );
		for (i in 1...nRibs) {
			var t = i / nRibs;
			var c = new Point(
				bridge.start.x + dir.x * t,
				bridge.start.y + dir.y * t
			);
			g.moveToPoint( c.add( n.scale( halfW ) ) );
			g.lineToPoint( c.subtract( n.scale( halfW ) ) );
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
		g.lineStyle( Ward.MAIN_STREET + Brush.NORMAL_STROKE, palette.medium, false, null, CapsStyle.NONE );
		g.drawPolyline( smoothed );

		g.lineStyle( Ward.MAIN_STREET - Brush.NORMAL_STROKE, palette.paper );
		g.drawPolyline( smoothed );
	}

	private function drawWall( g:Graphics, wall:CurtainWall, large:Bool ):Void {
		g.lineStyle( Brush.THICK_STROKE, palette.dark );
		g.drawPolygon( wall.shape );

		for (gate in wall.gates)
			drawGate( g, wall.shape, gate );

		for (t in wall.towers)
			drawTower( g, t, Brush.THICK_STROKE * (large ? 1.5 : 1) );
	}

	private function drawInnerWall( g:Graphics, wall:CurtainWall ):Void {
		var stroke = Brush.THICK_STROKE * 0.65;
		g.lineStyle( stroke, palette.dark, 0.7 );
		var len = wall.shape.length;
		for (i in 0...len) {
			if (wall.segments[i]) {
				g.moveToPoint( wall.shape[i] );
				g.lineToPoint( wall.shape[(i + 1) % len] );
			}
		}

		for (gate in wall.gates) {
			g.lineStyle( Brush.THICK_STROKE * 1.3, palette.dark, 0.75, false, null, CapsStyle.NONE );
			var dir = wall.shape.next( gate ).subtract( wall.shape.prev( gate ) );
			dir.normalize( Brush.THICK_STROKE * 1.1 );
			g.moveToPoint( gate.subtract( dir ) );
			g.lineToPoint( gate.add( dir ) );
		}

		for (t in wall.towers) {
			brush.noStroke( g );
			g.beginFill( palette.dark, 0.75 );
			g.drawCircle( t.x, t.y, stroke );
			g.endFill();
		}
	}

	private function drawTower( g:Graphics, p:Point, r:Float ) {
		brush.noStroke( g );
		g.beginFill( palette.dark );
		g.drawCircle( p.x, p.y, r );
		g.endFill();
	}

	private function drawGate( g:Graphics, wall:Polygon, gate:Point ) {
		g.lineStyle( Brush.THICK_STROKE * 2, palette.dark, false, null, CapsStyle.NONE );

		var dir = wall.next( gate ).subtract( wall.prev( gate ) );
		dir.normalize( Brush.THICK_STROKE * 1.5 );
		g.moveToPoint( gate.subtract( dir ) );
		g.lineToPoint( gate.add( dir ) );
	}

	private function drawBuilding( g:Graphics, blocks:Array<Polygon>, fill:Int, line:Int, thickness:Float ):Void {
		brush.setStroke( g, line, thickness * 2 );
		for (block in blocks) {
			g.drawPolygon( block );
		}

		brush.noStroke( g );
		brush.setFill( g, fill );
		for (block in blocks) {
			g.drawPolygon( block );
		}
	}

	private function drawOffsetPolygon( g:Graphics, p:Polygon, off:Point ):Void {
		var last = p.length - 1;
		g.moveTo( p[last].x + off.x, p[last].y + off.y );
		for (v in p) {
			g.lineTo( v.x + off.x, v.y + off.y );
		}
	}

	private function drawWardBuildings( g:Graphics, ward:Ward ):Void {
		var buildings = ward.buildings;
		if (buildings == null || buildings.length == 0) {
			brush.setColor( g, palette.light, palette.dark );
			for (building in ward.geometry)
				g.drawPolygon( building );
			return;
		}

		// 1. Subtle drop shadows offset by heightTier beneath buildings
		brush.setShadow( g, 0.14 );
		for (b in buildings) {
			var off = new Point( 0.25 * b.heightTier, 0.25 * b.heightTier );
			drawOffsetPolygon( g, b.shape, off );
			if (b.courtyard != null)
				drawOffsetPolygon( g, b.courtyard, off );
		}
		g.endFill();

		// 2. Building footprints (including hollow courtyards)
		brush.setColor( g, palette.light, palette.dark );
		for (b in buildings) {
			g.drawPolygon( b.shape );
			if (b.courtyard != null)
				g.drawPolygon( b.courtyard );
		}
		g.endFill();

		// 3. Subtle roof hip lines
		brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.65, true, 0.22 );
		for (b in buildings) {
			for (hip in b.hips) {
				g.moveToPoint( hip.start );
				g.lineToPoint( hip.end );
			}
		}

		// 4. Clean roof ridge lines with subtle sunlit highlight
		brush.setStroke( g, palette.paper, Brush.THIN_STROKE * 0.9, true, 0.30 );
		for (b in buildings) {
			for (ridge in b.ridges) {
				g.moveTo( ridge.start.x - 0.14, ridge.start.y - 0.14 );
				g.lineTo( ridge.end.x - 0.14, ridge.end.y - 0.14 );
			}
		}

		brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.9, true, 0.55 );
		for (b in buildings) {
			for (ridge in b.ridges) {
				g.moveToPoint( ridge.start );
				g.lineToPoint( ridge.end );
			}
		}
	}

	private function buildLabels( model:Model ):Void {
		var placedBounds:Array<Rectangle> = [];
		var baseScale = Math.max( 0.45, model.cityRadius / 150 );

		// 1. Prioritized district/ward names (city title is rendered in TownScene HUD)
		var wardsToLabel = model.patches.filter( function( p )
			return p.withinCity && p.ward != null && p.ward.name != null );
		wardsToLabel.sort( function( a, b )
			return wardPriority( a.ward ) - wardPriority( b.ward ) );

		for (patch in wardsToLabel) {
			var c = patch.shape.center;
			tryPlaceLabel( patch.ward.name, c.x, c.y, baseScale * 0.18, 18, false, true, placedBounds, true );
		}

		// 3. Outer gate names
		if (model.border != null) {
			for (gate in model.border.gates) {
				var gateName = model.getGateName( gate );
				if (gateName == null) continue;
				var dir = gate.subtract( model.center );
				if (dir.length > 0)
					dir.normalize( 8 * baseScale + 4 );
				var pos = gate.add( dir );
				tryPlaceLabel( gateName, pos.x, pos.y, baseScale * 0.17, 16, false, false, placedBounds, true );
			}
		}
	}

	private static function wardPriority( ward:Ward ):Int {
		return switch (Type.getClass( ward )) {
			case Castle: 0;
			case Cathedral: 1;
			case Market: 2;
			case AdministrationWard: 3;
			case Park: 4;
			case PatriciateWard: 5;
			case MerchantWard: 6;
			case MilitaryWard: 7;
			case CraftsmenWard: 8;
			case GateWard: 9;
			case Slum: 10;
			case Farm: 11;
			default: 12;
		};
	}

	private function tryPlaceLabel( text:String, cx:Float, cy:Float, scale:Float, fontSize:Int, bold:Bool, italic:Bool, placed:Array<Rectangle>, allowNudge:Bool ):Bool {
		var label = new Sprite();
		var fmtMain = new TextFormat( "Georgia, Times New Roman, serif", fontSize, palette.dark, bold, italic, null, null, null, TextFormatAlign.CENTER );
		var fmtHalo = new TextFormat( "Georgia, Times New Roman, serif", fontSize, palette.paper, bold, italic, null, null, null, TextFormatAlign.CENTER );

		var tf = new TextField();
		tf.autoSize = TextFieldAutoSize.LEFT;
		tf.selectable = false;
		tf.mouseEnabled = false;
		tf.defaultTextFormat = fmtMain;
		tf.text = text;

		var w = tf.textWidth + 4;
		var h = tf.textHeight + 4;

		// 4-way paper halo so labels stay crisp over dark walls and roofs on HTML5 Canvas
		var haloOffsets = [[-1.2, 0.0], [1.2, 0.0], [0.0, -1.2], [0.0, 1.2]];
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
		var margin = 2.0;

		var offsets = allowNudge ? [0.0, -worldH * 1.1, worldH * 1.1] : [0.0];
		for (dy in offsets) {
			var rect = new Rectangle(
				cx - worldW / 2 - margin,
				cy + dy - worldH / 2 - margin,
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
			if (!overlaps) {
				label.x = cx;
				label.y = cy + dy;
				labelsLayer.addChild( label );
				placed.push( rect );
				return true;
			}
		}
		return false;
	}
}