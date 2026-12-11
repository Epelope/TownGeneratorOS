package com.watabou.towngenerator;

import openfl.display.Sprite;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;

import com.watabou.coogee.Scene;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.mapping.CityMap;
import com.watabou.towngenerator.ui.Button;
import com.watabou.towngenerator.ui.CitySizeButton;
import com.watabou.towngenerator.ui.Tooltip;

#if html5
import js.Browser;
import js.html.InputElement;
import js.html.Element;
#end

class TownScene extends Scene {

	private var buttons	: Sprite;
	private var title	: Sprite;
	private var map		: CityMap;

	#if html5
	private static var panelCollapsed : Bool = false;
	private static var labelsVisible  : Bool = true;
	#end

	public function new() {
		super();

		map = new CityMap( Model.instance );
		addChild( map );

		title = new Sprite();
		title.mouseEnabled = false;
		title.mouseChildren = false;
		title.scaleX = title.scaleY = 0.85;
		if (Model.instance.name != null) {
			var cityName = Model.instance.name.toUpperCase();
			var fmtMain = new TextFormat( "Georgia, Times New Roman, serif", 16, CityMap.palette.dark, true );
			var fmtHalo = new TextFormat( "Georgia, Times New Roman, serif", 16, CityMap.palette.paper, true );
			for (ho in [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
				var htf = new TextField();
				htf.autoSize = TextFieldAutoSize.LEFT;
				htf.selectable = false;
				htf.defaultTextFormat = fmtHalo;
				htf.text = cityName;
				htf.x = ho[0];
				htf.y = ho[1];
				title.addChild( htf );
			}
			var tf = new TextField();
			tf.autoSize = TextFieldAutoSize.LEFT;
			tf.selectable = false;
			tf.defaultTextFormat = fmtMain;
			tf.text = cityName;
			title.addChild( tf );
		}
		addChild( title );

		addChild( new Tooltip() );

		#if html5
		map.showLabels = labelsVisible;
		title.visible = labelsVisible;
		buildHtmlOptionsPanel();
		#else
		buttons = new Sprite();
		addChild( buttons );

		var smallTown = new CitySizeButton( "Small Town", 6, 10 );
		var largeTown = new CitySizeButton( "Large Town", 10, 15 );
		var smallCity = new CitySizeButton( "Small City", 15, 24 );
		var largeCity = new CitySizeButton( "Large City", 24, 40 );
		var labelsBtn = new Button( "Labels" );
		labelsBtn.click.add( function() {
			var vis = map.toggleLabels();
			title.visible = vis;
		} );

		var pos = 0.0;
		for (btn in [smallTown, largeTown, smallCity, largeCity, labelsBtn]) {
			btn.y = pos;
			pos += btn.height + 1;
			buttons.addChild( btn );
		}
		#end
	}

	#if html5
	private function buildHtmlOptionsPanel():Void {
		var doc = Browser.document;
		if (doc.getElementById( "town-options-style" ) == null) {
			var style = doc.createStyleElement();
			style.id = "town-options-style";
			style.textContent = '
				#town-options-panel {
					position: fixed;
					top: 12px;
					right: 12px;
					width: 224px;
					background: rgba(26, 25, 23, 0.90);
					color: #e6dfd3;
					border: 1px solid rgba(204, 197, 184, 0.28);
					border-radius: 6px;
					font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
					font-size: 12px;
					box-shadow: 0 4px 16px rgba(0,0,0,0.35);
					z-index: 9999;
					user-select: none;
				}
				#town-options-panel.collapsed { width: auto; }
				#town-options-header {
					display: flex;
					align-items: center;
					justify-content: space-between;
					padding: 7px 10px;
					border-bottom: 1px solid rgba(204, 197, 184, 0.16);
					font-weight: 600;
					letter-spacing: 0.4px;
					cursor: pointer;
				}
				#town-options-panel.collapsed #town-options-header { border-bottom: none; }
				#town-options-body { padding: 9px 10px; display: flex; flex-direction: column; gap: 8px; }
				#town-options-panel.collapsed #town-options-body { display: none; }
				.to-row { display: flex; align-items: center; justify-content: space-between; gap: 6px; }
				.to-presets { display: flex; gap: 4px; }
				.to-btn {
					background: rgba(204, 197, 184, 0.14);
					color: #e6dfd3;
					border: 1px solid rgba(204, 197, 184, 0.25);
					border-radius: 4px;
					padding: 3px 7px;
					font-size: 11px;
					cursor: pointer;
				}
				.to-btn:hover { background: rgba(204, 197, 184, 0.26); }
				.to-btn.primary { background: #6d8491; border-color: #98b4c4; color: #fff; font-weight: 600; }
				.to-btn.primary:hover { background: #7b94a3; }
				.to-input {
					width: 96px;
					background: rgba(0, 0, 0, 0.35);
					color: #e6dfd3;
					border: 1px solid rgba(204, 197, 184, 0.28);
					border-radius: 4px;
					padding: 3px 6px;
					font-size: 11px;
				}
				.to-slider { width: 100%; accent-color: #98b4c4; cursor: pointer; }
				.to-grid {
					display: grid;
					grid-template-columns: 1fr 1fr;
					gap: 5px 8px;
					padding-top: 2px;
					border-top: 1px solid rgba(204, 197, 184, 0.12);
				}
				.to-check { display: flex; align-items: center; gap: 5px; cursor: pointer; font-size: 11px; }
				.to-check input { accent-color: #98b4c4; cursor: pointer; margin: 0; }
			';
			doc.head.appendChild( style );
		}

		var existing = doc.getElementById( "town-options-panel" );
		if (existing != null && existing.parentNode != null)
			existing.parentNode.removeChild( existing );

		var m = Model.instance;
		var panel = doc.createDivElement();
		panel.id = "town-options-panel";
		if (panelCollapsed) panel.className = "collapsed";

		var header = doc.createDivElement();
		header.id = "town-options-header";
		var titleSpan = doc.createSpanElement();
		titleSpan.textContent = "City Options";
		var toggleSpan = doc.createSpanElement();
		toggleSpan.textContent = panelCollapsed ? " + " : " −";
		header.appendChild( titleSpan );
		header.appendChild( toggleSpan );
		header.onclick = function(_) {
			panelCollapsed = !panelCollapsed;
			panel.className = panelCollapsed ? "collapsed" : "";
			toggleSpan.textContent = panelCollapsed ? " + " : " −";
		};
		panel.appendChild( header );

		var body = doc.createDivElement();
		body.id = "town-options-body";

		// Size slider + label
		var sizeRow = doc.createDivElement();
		sizeRow.className = "to-row";
		var sizeLabel = doc.createSpanElement();
		sizeLabel.textContent = "Size: " + StateManager.size;
		var presets = doc.createDivElement();
		presets.className = "to-presets";
		for (p in [{label: "Town", val: 8}, {label: "City", val: 18}, {label: "Metro", val: 35}]) {
			var b = doc.createButtonElement();
			b.className = "to-btn";
			b.textContent = p.label;
			b.onclick = function(_) {
				StateManager.size = p.val;
				StateManager.regenerate();
			};
			presets.appendChild( b );
		}
		sizeRow.appendChild( sizeLabel );
		sizeRow.appendChild( presets );
		body.appendChild( sizeRow );

		var slider:InputElement = cast doc.createInputElement();
		slider.type = "range";
		slider.min = "6";
		slider.max = "40";
		slider.value = Std.string( StateManager.size );
		slider.className = "to-slider";
		slider.oninput = function(_) {
			sizeLabel.textContent = "Size: " + slider.value;
		};
		slider.onchange = function(_) {
			var v = Std.parseInt( slider.value );
			if (v != null) {
				StateManager.size = v;
				StateManager.regenerate();
			}
		};
		body.appendChild( slider );

		// Seed row
		var seedRow = doc.createDivElement();
		seedRow.className = "to-row";
		var seedInput:InputElement = cast doc.createInputElement();
		seedInput.type = "number";
		seedInput.className = "to-input";
		seedInput.value = Std.string( StateManager.seed );
		seedInput.onchange = function(_) {
			var s = Std.parseInt( seedInput.value );
			if (s != null && s > 0) {
				StateManager.seed = s;
				StateManager.regenerate();
			}
		};
		var newSeedBtn = doc.createButtonElement();
		newSeedBtn.className = "to-btn primary";
		newSeedBtn.textContent = "New Seed";
		newSeedBtn.onclick = function(_) {
			StateManager.seed = -1;
			StateManager.regenerate();
		};
		seedRow.appendChild( seedInput );
		seedRow.appendChild( newSeedBtn );
		body.appendChild( seedRow );

		// Feature toggles grid
		var grid = doc.createDivElement();
		grid.className = "to-grid";

		function addToggle( labelText:String, checked:Bool, onChange:Bool->Void ):Void {
			var lbl = doc.createLabelElement();
			lbl.className = "to-check";
			var cb:InputElement = cast doc.createInputElement();
			cb.type = "checkbox";
			cb.checked = checked;
			cb.onchange = function(_) onChange( cb.checked );
			var sp = doc.createSpanElement();
			sp.textContent = labelText;
			lbl.appendChild( cb );
			lbl.appendChild( sp );
			grid.appendChild( lbl );
		}

		addToggle( "Citadel", m.citadelNeeded, function( v ) {
			StateManager.citadel = v;
			StateManager.regenerate();
		} );
		addToggle( "Plaza", m.plazaNeeded, function( v ) {
			StateManager.plaza = v;
			StateManager.regenerate();
		} );
		addToggle( "Walls", m.wallsNeeded, function( v ) {
			StateManager.walls = v;
			StateManager.regenerate();
		} );
		addToggle( "Inner Wall", m.innerWallNeeded, function( v ) {
			StateManager.innerWall = v;
			StateManager.regenerate();
		} );
		addToggle( "Coast", m.coastNeeded, function( v ) {
			StateManager.coast = v;
			StateManager.regenerate();
		} );
		addToggle( "River", m.riverNeeded, function( v ) {
			StateManager.river = v;
			StateManager.regenerate();
		} );
		addToggle( "Labels", labelsVisible, function( v ) {
			labelsVisible = v;
			map.showLabels = v;
			title.visible = v;
		} );

		body.appendChild( grid );
		panel.appendChild( body );
		doc.body.appendChild( panel );
	}
	#end

	private var scale(get,set) : Float;
	private inline function get_scale():Float
		return map.scaleX;
	private function set_scale( value:Float ):Float
		return (map.scaleX = map.scaleY = value);

	override public function layout():Void {
		map.x = rWidth / 2;
		map.y = rHeight / 2;

		var scaleX = rWidth / Model.instance.cityRadius;
		var scaleY = rHeight / Model.instance.cityRadius;
		var scMin = Math.min( scaleX, scaleY );
		var scMax = Math.max( scaleX, scaleY );
		scale = (scMax / scMin > 2 ? scMax / 2 : scMin) * 0.5;

		if (buttons != null) {
			buttons.x = rWidth - buttons.width - 1;
			buttons.y = 1;
		}

		title.x = 6;
		title.y = 4;
	}
}
