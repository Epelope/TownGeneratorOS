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
	private static var keyCollapsed   : Bool = false;
	private static var labelsVisible  : Bool = true;
	private static var frameVisible   : Bool = true;
	private static var activeScene    : Null<TownScene> = null;
	private static var zoomAttached   : Bool = false;
	private static var resetZoomFn    : Null<Void->Void> = null;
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
		activeScene = this;
		map.showLabels = labelsVisible;
		title.visible = labelsVisible;
		buildHtmlOptionsPanel();
		buildHtmlMapKeyPanel();
		buildHtmlCartographyOverlay();
		attachZoomAndPanListeners();
		com.watabou.towngenerator.mapping.HDView.attach( map, title );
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
				#town-key-panel {
					position: fixed;
					bottom: 12px;
					left: 12px;
					width: 296px;
					background: rgba(26, 25, 23, 0.92);
					color: #e6dfd3;
					border: 1px solid rgba(204, 197, 184, 0.28);
					border-radius: 6px;
					font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
					font-size: 11px;
					box-shadow: 0 4px 16px rgba(0,0,0,0.38);
					z-index: 9998;
					user-select: none;
				}
				#town-key-panel.collapsed { width: auto; }
				#town-key-header {
					display: flex;
					align-items: center;
					justify-content: space-between;
					gap: 10px;
					padding: 7px 10px;
					border-bottom: 1px solid rgba(204, 197, 184, 0.16);
					font-size: 12px;
					font-weight: 600;
					letter-spacing: 0.4px;
					cursor: pointer;
				}
				#town-key-panel.collapsed #town-key-header { border-bottom: none; }
				#town-key-body {
					padding: 8px 10px 10px;
					max-height: 46vh;
					overflow-y: auto;
					display: flex;
					flex-direction: column;
					gap: 8px;
					scrollbar-width: thin;
					scrollbar-color: rgba(204, 197, 184, 0.35) transparent;
				}
				#town-key-panel.collapsed #town-key-body { display: none; }
				.tk-sec-title {
					font-size: 10px;
					font-weight: 700;
					text-transform: uppercase;
					letter-spacing: 0.7px;
					color: #98b4c4;
					border-bottom: 1px solid rgba(204, 197, 184, 0.14);
					padding-bottom: 2px;
					margin-bottom: 4px;
				}
				.tk-list { display: flex; flex-direction: column; gap: 4px; }
				.tk-item { display: flex; align-items: center; gap: 8px; line-height: 1.25; }
				.tk-swatch { flex: 0 0 28px; height: 18px; display: flex; align-items: center; justify-content: center; }
				.tk-label { color: #e6dfd3; }
				.tk-label strong { color: #fff; font-weight: 600; }
				.tk-sub { color: #b5aea1; font-size: 10px; }
				.tk-districts {
					display: grid;
					grid-template-columns: 1fr 1fr;
					gap: 3px 8px;
					font-size: 10px;
					color: #d6cfc2;
				}
				.tk-dist-item strong { color: #f3ede2; }
				#town-vignette {
					position: fixed;
					inset: 0;
					pointer-events: none;
					z-index: 9000;
					background: radial-gradient(ellipse at center, rgba(0,0,0,0) 56%, rgba(64, 46, 26, 0.24) 100%);
				}
				#town-border-frame {
					position: fixed;
					inset: 7px;
					pointer-events: none;
					z-index: 9001;
					border: 2px solid rgba(42, 34, 24, 0.52);
					box-shadow: inset 0 0 0 2px rgba(204, 197, 184, 0.35), inset 0 0 0 4px rgba(42, 34, 24, 0.38);
				}
				#town-cartography-bar {
					position: fixed;
					bottom: 14px;
					right: 16px;
					pointer-events: none;
					z-index: 9500;
					display: flex;
					align-items: flex-end;
					gap: 12px;
					background: rgba(232, 224, 208, 0.78);
					border: 1px solid rgba(26, 25, 23, 0.45);
					border-radius: 4px;
					padding: 5px 10px;
					box-shadow: 0 2px 8px rgba(0,0,0,0.18);
					font-family: Georgia, "Times New Roman", serif;
					color: #1a1917;
				}
				.tc-scale-title { font-size: 9px; font-weight: 700; letter-spacing: 0.9px; text-align: center; margin-bottom: 2px; }
				.tc-scale-ticks { display: flex; justify-content: space-between; font-size: 9px; font-weight: 600; margin-top: 1px; }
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
		addToggle( "Frame", frameVisible, function( v ) {
			frameVisible = v;
			var fr = doc.getElementById( "town-border-frame" );
			if (fr != null) fr.style.display = v ? "block" : "none";
		} );

		addToggle( "Realistic", com.watabou.towngenerator.mapping.HDView.on, function( v ) {
			com.watabou.towngenerator.mapping.HDView.on = v;
			StateManager.regenerate();
		} );

		body.appendChild( grid );

		var btnRow = doc.createDivElement();
		btnRow.className = "to-row";

		var cleanBtn = doc.createButtonElement();
		cleanBtn.className = "to-btn";
		cleanBtn.style.flex = "1";
		cleanBtn.textContent = "Clean Map";
		cleanBtn.onclick = function(_) {
			labelsVisible = !labelsVisible;
			map.showLabels = labelsVisible;
			title.visible = labelsVisible;
			if (!labelsVisible) {
				keyCollapsed = true;
				var kp = doc.getElementById( "town-key-panel" );
				if (kp != null) kp.className = "collapsed";
			}
			buildHtmlOptionsPanel();
		};

		var resetZoomBtn = doc.createButtonElement();
		resetZoomBtn.className = "to-btn";
		resetZoomBtn.style.flex = "1";
		resetZoomBtn.textContent = "Reset Zoom";
		resetZoomBtn.onclick = function(_) {
			resetZoom();
		};

		btnRow.appendChild( cleanBtn );
		btnRow.appendChild( resetZoomBtn );
		body.appendChild( btnRow );

		panel.appendChild( body );
		doc.body.appendChild( panel );
	}

	private function buildHtmlMapKeyPanel():Void {
		var doc = Browser.document;
		var existing = doc.getElementById( "town-key-panel" );
		if (existing != null && existing.parentNode != null)
			existing.parentNode.removeChild( existing );

		var panel = doc.createDivElement();
		panel.id = "town-key-panel";
		if (keyCollapsed) panel.className = "collapsed";

		var header = doc.createDivElement();
		header.id = "town-key-header";
		var titleSpan = doc.createSpanElement();
		titleSpan.textContent = "Map Key & Legend";
		var toggleSpan = doc.createSpanElement();
		toggleSpan.textContent = keyCollapsed ? " + " : " −";
		header.appendChild( titleSpan );
		header.appendChild( toggleSpan );
		header.onclick = function(_) {
			keyCollapsed = !keyCollapsed;
			panel.className = keyCollapsed ? "collapsed" : "";
			toggleSpan.textContent = keyCollapsed ? " + " : " −";
		};
		panel.appendChild( header );

		var body = doc.createDivElement();
		body.id = "town-key-body";

		inline function item( svgHtml:String, title:String, desc:String ):String {
			return '<div class="tk-item"><div class="tk-swatch">' + svgHtml + '</div><div class="tk-label"><strong>' + title + '</strong> <span class="tk-sub">— ' + desc + '</span></div></div>';
		}

		var html = '';

		// 1. Fortifications & Walls
		html += '<div><div class="tk-sec-title">Fortifications &amp; Defenses</div><div class="tk-list">';
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><line x1="2" y1="9" x2="26" y2="9" stroke="#1a1917" stroke-width="3.2"/><circle cx="7" cy="9" r="4" fill="#99948a" stroke="#1a1917" stroke-width="1.4"/><circle cx="7" cy="9" r="1.4" fill="none" stroke="#1a1917" stroke-width="0.9"/><circle cx="21" cy="9" r="4" fill="#99948a" stroke="#1a1917" stroke-width="1.4"/><circle cx="21" cy="9" r="1.4" fill="none" stroke="#1a1917" stroke-width="0.9"/></svg>',
			'Curtain Wall &amp; Drum Towers', 'Outer stone ramparts &amp; flanking bastions'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><line x1="2" y1="9" x2="26" y2="9" stroke="#1a1917" stroke-width="2.2"/><rect x="10" y="5" width="8" height="8" fill="#1a1917" stroke="#99948a" stroke-width="1"/></svg>',
			'Gatehouse', 'Fortified road entry through curtain wall'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><line x1="2" y1="9" x2="26" y2="9" stroke="#1a1917" stroke-width="2" stroke-dasharray="6 2"/></svg>',
			'Inner Wall', 'Older inner-district fortification ring'
		);
		html += '</div></div>';

		// 2. Streets & Waterways
		html += '<div><div class="tk-sec-title">Streets &amp; Water</div><div class="tk-list">';
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><path d="M2,13 Q14,7 26,5" fill="none" stroke="#1a1917" stroke-width="4.2" opacity="0.45"/><path d="M2,13 Q14,7 26,5" fill="none" stroke="#e4ddd0" stroke-width="2.6"/></svg>',
			'Main Streets &amp; Roads', 'Primary paved thoroughfares &amp; highways'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#98b4c4" stroke="#6d8491" stroke-width="1.8" rx="2"/></svg>',
			'River &amp; Sea', 'Navigable waterways with sloped shoreline'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#98b4c4" rx="2"/><path d="M4,11 Q14,5 24,11" fill="none" stroke="#8c7b6b" stroke-width="4"/><path d="M4,11 Q14,5 24,11" fill="none" stroke="#1a1917" stroke-width="0.9"/><rect x="10" y="4" width="3" height="3" fill="#a87c56" stroke="#1a1917" stroke-width="0.7"/><rect x="15" y="4" width="3" height="3" fill="#a87c56" stroke="#1a1917" stroke-width="0.7"/></svg>',
			'Bridges (4 Styles)', 'Stone Arch, Timber, Market (shop-lined), Fortified'
		);
		html += '</div></div>';

		// 3. Architecture & Landmarks
		html += '<div><div class="tk-sec-title">Architecture &amp; Landmarks</div><div class="tk-list">';
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><rect x="3" y="4" width="9" height="10" fill="#99948a" stroke="#1a1917" stroke-width="1"/><line x1="7.5" y1="4" x2="7.5" y2="14" stroke="#1a1917" stroke-width="0.6"/><path d="M15,4 h10 v5 h-5 v5 h-5 z" fill="#a28371" stroke="#1a1917" stroke-width="1"/></svg>',
			'Buildings &amp; Roof Tints', 'Rect, L/U/T, stepped &amp; octagonal stone/terracotta/timber/slate roofs'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><path d="M5,3 h18 v12 h-18 z M9,7 v4 h10 v-4 z" fill="#8b7d6b" fill-rule="evenodd" stroke="#1a1917" stroke-width="1"/></svg>',
			'Courtyard Halls', 'Hollow 4-sided manors, exchanges &amp; colleges'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><polygon points="14,2 20,5 22,11 18,16 10,16 6,11 8,5" fill="#9e7f68" stroke="#1a1917" stroke-width="1.2"/><polygon points="14,5 17,7 18,11 16,13 12,13 10,11 11,7" fill="none" stroke="#1a1917" stroke-width="0.8"/></svg>',
			'Hero Landmarks', '0–3 unique multi-part POIs per district (hover ward for names)'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><path d="M11,2 h6 v5 h5 v4 h-5 v5 h-6 v-5 h-5 v-4 h5 z" fill="#99948a" stroke="#1a1917" stroke-width="1.1"/></svg>',
			'Cathedral / Basilica', 'Cruciform church with vaulted transept'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><rect x="7" y="4" width="14" height="10" fill="#99948a" stroke="#1a1917" stroke-width="1.1"/><circle cx="7" cy="4" r="2.2" fill="#99948a" stroke="#1a1917" stroke-width="1"/><circle cx="21" cy="4" r="2.2" fill="#99948a" stroke="#1a1917" stroke-width="1"/><circle cx="7" cy="14" r="2.2" fill="#99948a" stroke="#1a1917" stroke-width="1"/><circle cx="21" cy="14" r="2.2" fill="#99948a" stroke="#1a1917" stroke-width="1"/></svg>',
			'Citadel Keep', 'Turreted stone keep inside walled bailey'
		);
		html += '</div></div>';

		// 4. Open Yards, Features & Terrain
		html += '<div><div class="tk-sec-title">Open Yards &amp; Environmental Details</div><div class="tk-list">';
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><circle cx="14" cy="9" r="5" fill="#1a1917" opacity="0.85"/><circle cx="14" cy="9" r="2.8" fill="#98b4c4"/></svg>',
			'Wayside Wells &amp; Fountains', 'Communal stone wells &amp; plaza basins'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><circle cx="9" cy="10" r="4.5" fill="#7c8f6b" stroke="#1a1917" stroke-width="0.9"/><circle cx="18" cy="8" r="5.5" fill="#7c8f6b" stroke="#1a1917" stroke-width="0.9"/></svg>',
			'Trees, Parks &amp; Gardens', 'Courtyard shade trees, hedges &amp; abbey lawns'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><rect x="4" y="4" width="8" height="10" fill="#98b4c4" stroke="#1a1917" stroke-width="0.9"/><circle cx="20" cy="9" r="4" fill="#98b4c4" stroke="#1a1917" stroke-width="0.9"/></svg>',
			'Dye Vats &amp; Tannery Pits', 'Water-filled vats &amp; lime pits'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#ccc5b8" rx="2"/><rect x="4" y="5" width="5" height="8" fill="#cfc09f" stroke="#1a1917" stroke-width="0.8"/><rect x="11" y="5" width="5" height="8" fill="#cfc09f" stroke="#1a1917" stroke-width="0.8"/><polygon points="23,4 26,9 23,14 19,14 19,4" fill="#cfc09f" stroke="#1a1917" stroke-width="0.8"/></svg>',
			'Market Stalls &amp; Tents', 'Canvas awnings, carts &amp; command pavilions'
		);
		html += item(
			'<svg width="28" height="18" viewBox="0 0 28 18"><rect x="1" y="1" width="26" height="16" fill="#b8beaa" stroke="#1a1917" stroke-width="1" rx="2"/><rect x="5" y="4" width="3" height="2" fill="#67635c"/><rect x="12" y="4" width="3" height="2" fill="#67635c"/><rect x="19" y="4" width="3" height="2" fill="#67635c"/><rect x="5" y="10" width="3" height="2" fill="#67635c"/><rect x="12" y="10" width="3" height="2" fill="#67635c"/></svg>',
			'Cemetery', 'Walled burial ground outside city walls'
		);
		html += '</div></div>';

		// 5. District Types
		html += '<div><div class="tk-sec-title">District Types (Hover Map for Details)</div><div class="tk-districts">';
		html += '<div class="tk-dist-item"><strong>Market:</strong> Plazas &amp; bazaars</div>';
		html += '<div class="tk-dist-item"><strong>Civic:</strong> Town hall &amp; courts</div>';
		html += '<div class="tk-dist-item"><strong>Patriciate:</strong> Noble estates</div>';
		html += '<div class="tk-dist-item"><strong>Merchant:</strong> Guilds &amp; inns</div>';
		html += '<div class="tk-dist-item"><strong>Craftsmen:</strong> Workshops &amp; homes</div>';
		html += '<div class="tk-dist-item"><strong>Slum:</strong> Dense tenements</div>';
		html += '<div class="tk-dist-item"><strong>Gate Ward:</strong> Inns &amp; tollhouses</div>';
		html += '<div class="tk-dist-item"><strong>Military:</strong> Barracks &amp; yards</div>';
		html += '<div class="tk-dist-item"><strong>Harbor:</strong> Quays &amp; drydocks</div>';
		html += '<div class="tk-dist-item"><strong>Tannery:</strong> Vats &amp; fulling mills</div>';
		html += '<div class="tk-dist-item"><strong>Monastery:</strong> Abbey &amp; cloister</div>';
		html += '<div class="tk-dist-item"><strong>Granary:</strong> Mills &amp; storehouses</div>';
		html += '<div class="tk-dist-item"><strong>University:</strong> Quads &amp; observatory</div>';
		html += '<div class="tk-dist-item"><strong>Park:</strong> Lawns, mazes &amp; ponds</div>';
		html += '</div></div>';

		body.innerHTML = html;
		panel.appendChild( body );
		doc.body.appendChild( panel );
	}

	private function buildHtmlCartographyOverlay():Void {
		var doc = Browser.document;
		for (id in ["town-vignette", "town-border-frame", "town-cartography-bar"]) {
			var old = doc.getElementById( id );
			if (old != null && old.parentNode != null) old.parentNode.removeChild( old );
		}

		var vig = doc.createDivElement();
		vig.id = "town-vignette";
		doc.body.appendChild( vig );

		var frame = doc.createDivElement();
		frame.id = "town-border-frame";
		frame.style.display = frameVisible ? "block" : "none";
		doc.body.appendChild( frame );

		var bar = doc.createDivElement();
		bar.id = "town-cartography-bar";
		bar.innerHTML =
			'<div>' +
				'<div class="tc-scale-title">FEET</div>' +
				'<svg id="tc-scale-svg" width="160" height="8" viewBox="0 0 160 8">' +
					'<rect x="0" y="1" width="40" height="6" fill="#1a1917"/>' +
					'<rect x="40" y="1" width="40" height="6" fill="#e8e0d0" stroke="#1a1917" stroke-width="1"/>' +
					'<rect x="80" y="1" width="40" height="6" fill="#1a1917"/>' +
					'<rect x="120" y="1" width="40" height="6" fill="#e8e0d0" stroke="#1a1917" stroke-width="1"/>' +
				'</svg>' +
				'<div class="tc-scale-ticks"><span>0</span><span>500</span><span>1000</span><span>1500</span><span>2000</span></div>' +
			'</div>' +
			'<svg width="34" height="34" viewBox="0 0 36 36">' +
				'<circle cx="18" cy="18" r="15" fill="none" stroke="#1a1917" stroke-width="0.9" opacity="0.55"/>' +
				'<polygon points="18,2 21,15 18,18 15,15" fill="#1a1917"/>' +
				'<polygon points="18,34 21,21 18,18 15,21" fill="#8b7d6b"/>' +
				'<polygon points="2,18 15,15 18,18 15,21" fill="#8b7d6b"/>' +
				'<polygon points="34,18 21,15 18,18 21,21" fill="#1a1917"/>' +
				'<text x="18" y="9" text-anchor="middle" font-size="6" font-weight="bold" fill="#1a1917">N</text>' +
			'</svg>';
		doc.body.appendChild( bar );
	}

	private function updateScaleBar( ?effectiveScale:Float ):Void {
		var scaleSvg = Browser.document.getElementById( "tc-scale-svg" );
		if (scaleSvg != null) {
			var s = effectiveScale != null ? effectiveScale : scale;
			// ~15 feet per map unit -> 2000 ft = ~133.3 map units
			var barPx = Std.int( Math.max( 80, Math.min( 360, 133.3 * s ) ) );
			scaleSvg.setAttribute( "width", Std.string( barPx ) );
		}
	}

	public function resetZoom():Void {
		if (resetZoomFn != null) resetZoomFn();
	}

	private static function attachZoomAndPanListeners():Void {
		if (zoomAttached) return;
		var canvas:Dynamic = Browser.document.querySelector( "canvas" );
		if (canvas == null) return;
		zoomAttached = true;

		Browser.document.body.style.overflow = "hidden";
		canvas.style.transformOrigin = "0 0";
		canvas.style.willChange = "transform";
		canvas.style.touchAction = "none";

		var targetScale = 1.0;
		var targetTx = 0.0;
		var targetTy = 0.0;
		var curScale = 1.0;
		var curTx = 0.0;
		var curTy = 0.0;
		var rafRunning = false;

		var dragging = false;
		var lastX = 0.0;
		var lastY = 0.0;
		var lastPinchDist = 0.0;
		var lastTouchX = 0.0;
		var lastTouchY = 0.0;

		function tickRaf( _:Float ):Void {
			if (activeScene == null) { rafRunning = false; return; }
			var lerp = dragging ? 0.65 : 0.28;
			curScale += (targetScale - curScale) * lerp;
			curTx += (targetTx - curTx) * lerp;
			curTy += (targetTy - curTy) * lerp;

			var done = Math.abs( targetScale - curScale ) < 0.0005 &&
					   Math.abs( targetTx - curTx ) < 0.2 &&
					   Math.abs( targetTy - curTy ) < 0.2;
			if (done) {
				curScale = targetScale;
				curTx = targetTx;
				curTy = targetTy;
				rafRunning = false;
				if (!dragging) activeScene.map.mouseChildren = true;
			} else {
				Browser.window.requestAnimationFrame( tickRaf );
			}

			if (Math.abs( curScale - 1.0 ) < 1e-4 && Math.abs( curTx ) < 0.2 && Math.abs( curTy ) < 0.2)
				canvas.style.transform = "";
			else
				canvas.style.transform = "translate3d(" + curTx + "px," + curTy + "px,0) scale(" + curScale + ")";

			activeScene.updateScaleBar( activeScene.scale * curScale );
		}

		inline function startRaf():Void {
			if (activeScene != null) activeScene.map.mouseChildren = false;
			if (!rafRunning) {
				rafRunning = true;
				Browser.window.requestAnimationFrame( tickRaf );
			}
		}

		resetZoomFn = function() {
			targetScale = 1.0;
			targetTx = 0.0;
			targetTy = 0.0;
			startRaf();
		};

		inline function zoomAroundClient( cx:Float, cy:Float, factor:Float ):Void {
			var nextScale = Math.max( 0.5, Math.min( 4.5, targetScale * factor ) );
			var ratio = nextScale / targetScale;
			targetTx = cx - (cx - targetTx) * ratio;
			targetTy = cy - (cy - targetTy) * ratio;
			targetScale = nextScale;
			startRaf();
		}

		canvas.addEventListener( "wheel", function( e:Dynamic ) {
			if (activeScene == null) return;
			e.preventDefault();
			var dy:Float = e.deltaY;
			if (e.deltaMode == 1) dy *= 16.0;
			dy = Math.max( -80.0, Math.min( 80.0, dy ) );
			var speed = e.ctrlKey ? 0.011 : 0.0022;
			var factor = Math.exp( -dy * speed );
			zoomAroundClient( e.clientX, e.clientY, factor );
		}, { passive: false } );

		canvas.addEventListener( "mousedown", function( e:Dynamic ) {
			if (e.button != 0) return;
			dragging = true;
			lastX = e.clientX;
			lastY = e.clientY;
			if (activeScene != null) activeScene.map.mouseChildren = false;
		} );

		Browser.window.addEventListener( "mousemove", function( e:Dynamic ) {
			if (!dragging || activeScene == null) return;
			var dx = e.clientX - lastX;
			var dy = e.clientY - lastY;
			lastX = e.clientX;
			lastY = e.clientY;
			targetTx += dx;
			targetTy += dy;
			startRaf();
		} );

		Browser.window.addEventListener( "mouseup", function( _:Dynamic ) {
			if (dragging) {
				dragging = false;
				if (!rafRunning && activeScene != null) activeScene.map.mouseChildren = true;
			}
		} );

		canvas.addEventListener( "dblclick", function( _:Dynamic ) {
			if (resetZoomFn != null) resetZoomFn();
		} );

		canvas.addEventListener( "touchstart", function( e:Dynamic ) {
			if (e.touches.length == 2) {
				var dx = e.touches[0].clientX - e.touches[1].clientX;
				var dy = e.touches[0].clientY - e.touches[1].clientY;
				lastPinchDist = Math.sqrt( dx * dx + dy * dy );
			} else if (e.touches.length == 1) {
				lastTouchX = e.touches[0].clientX;
				lastTouchY = e.touches[0].clientY;
			}
		}, { passive: true } );

		canvas.addEventListener( "touchmove", function( e:Dynamic ) {
			if (activeScene == null) return;
			if (e.touches.length == 2) {
				e.preventDefault();
				var dx = e.touches[0].clientX - e.touches[1].clientX;
				var dy = e.touches[0].clientY - e.touches[1].clientY;
				var dist = Math.sqrt( dx * dx + dy * dy );
				if (lastPinchDist > 1.0 && dist > 1.0) {
					var mx = (e.touches[0].clientX + e.touches[1].clientX) * 0.5;
					var my = (e.touches[0].clientY + e.touches[1].clientY) * 0.5;
					zoomAroundClient( mx, my, dist / lastPinchDist );
				}
				lastPinchDist = dist;
			} else if (e.touches.length == 1) {
				e.preventDefault();
				var dx = e.touches[0].clientX - lastTouchX;
				var dy = e.touches[0].clientY - lastTouchY;
				lastTouchX = e.touches[0].clientX;
				lastTouchY = e.touches[0].clientY;
				targetTx += dx;
				targetTy += dy;
				startRaf();
			}
		}, { passive: false } );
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
		if (StateManager.focus != null) {
			var f = StateManager.focus.copy();
			if (Math.isNaN( f[0] )) {
				var lh = Model.instance.lighthouse;
				if (StateManager.focusFarm) {
					lh = null;
					var best = Math.POSITIVE_INFINITY;
					for (p in Model.instance.patches)
						if (Std.isOfType( p.ward, com.watabou.towngenerator.wards.Farm ) && p.ward.buildings != null && p.ward.buildings.length > 0) {
							var c = p.ward.buildings[0].shape.centroid;
							if (c.length < best) { best = c.length; lh = c; }
						}
				}
				f[0] = lh != null ? lh.x : 0;
				f[1] = lh != null ? lh.y : 0;
			}
			scale = scale * f[2];
			map.x = rWidth / 2 - f[0] * scale;
			map.y = rHeight / 2 - f[1] * scale;
		}

		if (buttons != null) {
			buttons.x = rWidth - buttons.width - 1;
			buttons.y = 1;
		}

		title.x = 6;
		title.y = 4;

		#if html5
		updateScaleBar();
		#end
	}
}
