package com.watabou.towngenerator.mapping;

import openfl.display.Shape;
import openfl.display.CapsStyle;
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

		for (road in model.roads) {
			var roadView = new Shape();
			drawRoad( roadView.graphics, road );
			addChild( roadView );
		}

		patches = [];
		for (patch in model.patches) {
			var patchView = new PatchView( patch );
			var patchDrawn = true;

			var g = patchView.graphics;
			switch (Type.getClass( patch.ward )) {
				case Castle:
					drawBuilding( g, patch.ward.geometry, palette.light, palette.dark, Brush.NORMAL_STROKE * 2 );
				case Cathedral:
					drawBuilding( g, patch.ward.geometry, palette.light, palette.dark, Brush.NORMAL_STROKE );
				case Market, CraftsmenWard, MerchantWard, GateWard, Slum, AdministrationWard, MilitaryWard, PatriciateWard, Farm:
					brush.setColor( g, palette.light, palette.dark );
					for (building in patch.ward.geometry)
						g.drawPolygon( building );
				case Park:
					brush.setColor( g, palette.medium );
					for (grove in patch.ward.geometry)
						g.drawPolygon( grove );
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