package com.watabou.towngenerator.mapping;

import openfl.display.Shape;
import openfl.display.CapsStyle;
import openfl.display.JointStyle;
import openfl.display.Graphics;
import openfl.display.Sprite;
import openfl.geom.Point;
import openfl.geom.Rectangle;

import com.watabou.coogee.BitmapText;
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

		var waterLayer = new Shape();
		drawWater( waterLayer.graphics, model );
		addChild( waterLayer );

		for (road in model.roads) {
			var roadView = new Shape();
			drawRoad( roadView.graphics, road );
			addChild( roadView );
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
					brush.setColor( g, palette.medium );
					for (grove in patch.ward.geometry)
						g.drawPolygon( grove );
				case UniversityWard:
					drawBuilding( g, patch.ward.geometry, palette.medium, palette.dark, Brush.NORMAL_STROKE * 1.2 );
				case CemeteryWard:
					brush.setColor( g, palette.medium );
					g.drawPolygon( patch.ward.getCityBlock() );
					brush.setColor( g, palette.light, palette.dark, Brush.THIN_STROKE );
					for (stone in patch.ward.geometry)
						g.drawPolygon( stone );
				case HarborWard:
					brush.setColor( g, palette.paper, palette.dark, Brush.NORMAL_STROKE * 1.2 );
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
		if (model.waterbody != null && model.waterbody.length > 0) {
			brush.noStroke( g );
			brush.setFill( g, palette.water );
			for (wp in model.waterbody)
				g.drawPolygon( wp.shape );
			g.endFill();

			// Draw shoreline along edges bordering land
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

		if (model.river != null && model.river.length >= 2) {
			g.lineStyle( model.riverWidth + Brush.NORMAL_STROKE * 4, palette.shore, 1, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.drawPolyline( model.river );

			g.lineStyle( model.riverWidth, palette.water, 1, false, null, CapsStyle.ROUND, JointStyle.ROUND );
			g.drawPolyline( model.river );
		}
	}

	private function drawBridge( g:Graphics, bridge:Bridge ):Void {
		g.lineStyle( bridge.width + Brush.NORMAL_STROKE * 4, palette.dark, 1, false, null, CapsStyle.SQUARE );
		g.moveToPoint( bridge.start );
		g.lineToPoint( bridge.end );

		g.lineStyle( bridge.width, palette.bridge, 1, false, null, CapsStyle.NONE );
		g.moveToPoint( bridge.start );
		g.lineToPoint( bridge.end );
	}

	private function drawRoad( g:Graphics, road:Street ):Void {
		g.lineStyle( Ward.MAIN_STREET + Brush.NORMAL_STROKE, palette.medium, false, null, CapsStyle.NONE );
		g.drawPolyline( road );

		g.lineStyle( Ward.MAIN_STREET - Brush.NORMAL_STROKE, palette.paper );
		g.drawPolyline( road );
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
		brush.setShadow( g, 0.22 );
		for (b in buildings) {
			var off = new Point( 0.35 * b.heightTier, 0.35 * b.heightTier );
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

		// 3. Roof hip lines
		brush.setStroke( g, palette.dark, Brush.THIN_STROKE * 0.85, true, 0.35 );
		for (b in buildings) {
			for (hip in b.hips) {
				g.moveToPoint( hip.start );
				g.lineToPoint( hip.end );
			}
		}

		// 4. Roof ridge lines in darker/accented stroke
		brush.setStroke( g, palette.dark, Brush.NORMAL_STROKE * 0.95, true, 0.72 );
		for (b in buildings) {
			for (ridge in b.ridges) {
				g.moveToPoint( ridge.start );
				g.lineToPoint( ridge.end );
			}
		}
	}

	private function buildLabels( model:Model ):Void {
		if (Main.uiFont == null)
			return;

		var placedBounds:Array<Rectangle> = [];
		var baseScale = Math.max( 0.35, model.cityRadius / 180 );

		// 1. City title at top center
		if (model.name != null) {
			var titlePos = new Point( model.center.x, model.center.y - model.cityRadius * 1.15 );
			tryPlaceLabel( model.name, titlePos.x, titlePos.y, baseScale * 1.5, placedBounds, false );
		}

		// 2. Prioritized district/ward names
		var wardsToLabel = model.patches.filter( function( p )
			return p.withinCity && p.ward != null && p.ward.name != null );
		wardsToLabel.sort( function( a, b )
			return wardPriority( a.ward ) - wardPriority( b.ward ) );

		for (patch in wardsToLabel) {
			var c = patch.shape.center;
			tryPlaceLabel( patch.ward.name, c.x, c.y, baseScale * 0.8, placedBounds, true );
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
				tryPlaceLabel( gateName, pos.x, pos.y, baseScale * 0.85, placedBounds, true );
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

	private function tryPlaceLabel( text:String, cx:Float, cy:Float, scale:Float, placed:Array<Rectangle>, allowNudge:Bool ):Bool {
		var txt = new BitmapText( Main.uiFont, text );
		var padX = 2;
		var padY = 1;
		var w = txt.width + padX * 2;
		var h = txt.height + padY * 2;

		var label = new Sprite();
		label.graphics.beginFill( palette.dark, 0.85 );
		label.graphics.drawRect( -w / 2, -h / 2, w, h );
		label.graphics.endFill();

		txt.x = -txt.width / 2;
		txt.y = -txt.height / 2;
		label.addChild( txt );
		label.scaleX = label.scaleY = scale;

		var worldW = w * scale;
		var worldH = h * scale;
		var margin = 1.5;

		var offsets = allowNudge ? [0.0, -worldH * 0.9, worldH * 0.9] : [0.0];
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