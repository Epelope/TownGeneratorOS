package com.watabou.towngenerator.ui;

import openfl.display.BitmapData;
import openfl.display.Bitmap;
import openfl.events.MouseEvent;
import openfl.geom.Point;

import com.watabou.coogee.BitmapText;

import com.watabou.towngenerator.mapping.CityMap;

using com.watabou.utils.DisplayObjectExtender;

#if html5
import js.Browser;
import js.html.DivElement;
import js.html.MouseEvent in JsMouseEvent;
#end

class Tooltip extends Bitmap {

	public static var instance : Tooltip;

	private static var cache : Map<String, BitmapData> = new Map();

	#if html5
	private static var htmlTip : DivElement;
	private static var listenerAdded : Bool = false;
	#end

	public function new() {
		instance = this;

		super();

		#if html5
		visible = false;
		ensureHtmlTooltip();
		#else
		this.onActivate( activation );
		#end

		set( null );
	}

	#if html5
	private static function ensureHtmlTooltip():Void {
		var doc = Browser.document;
		if (doc.getElementById( "town-tooltip-style" ) == null) {
			var style = doc.createStyleElement();
			style.id = "town-tooltip-style";
			style.textContent = '
				#town-tooltip {
					position: fixed;
					pointer-events: none;
					display: none;
					background: rgba(26, 25, 23, 0.92);
					color: #e6dfd3;
					border: 1px solid rgba(204, 197, 184, 0.30);
					border-radius: 4px;
					padding: 4px 8px;
					font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
					font-size: 12px;
					font-weight: 500;
					white-space: nowrap;
					box-shadow: 0 2px 8px rgba(0,0,0,0.35);
					z-index: 10000;
				}
			';
			doc.head.appendChild( style );
		}

		htmlTip = cast doc.getElementById( "town-tooltip" );
		if (htmlTip == null) {
			htmlTip = doc.createDivElement();
			htmlTip.id = "town-tooltip";
			doc.body.appendChild( htmlTip );
		}

		if (!listenerAdded) {
			listenerAdded = true;
			Browser.window.addEventListener( "mousemove", function( e:JsMouseEvent ) {
				if (htmlTip != null && htmlTip.style.display != "none") {
					var x = e.clientX + 14;
					var y = e.clientY + 14;
					var maxX = Browser.window.innerWidth - htmlTip.offsetWidth - 8;
					var maxY = Browser.window.innerHeight - htmlTip.offsetHeight - 8;
					if (x > maxX) x = e.clientX - htmlTip.offsetWidth - 10;
					if (y > maxY) y = e.clientY - htmlTip.offsetHeight - 10;
					htmlTip.style.left = x + "px";
					htmlTip.style.top = y + "px";
				}
			} );
		}
	}
	#end

	private function activation( active:Bool )
		if (active) {
			stage.addEventListener( MouseEvent.MOUSE_MOVE, onMouseMove );
			stage.addEventListener( MouseEvent.MOUSE_DOWN, onMouseMove );
		} else {
			stage.removeEventListener( MouseEvent.MOUSE_MOVE, onMouseMove );
			stage.removeEventListener( MouseEvent.MOUSE_DOWN, onMouseMove );
		}

	private function onMouseMove( e:MouseEvent ) {
		x = parent.mouseX + 4;
		y = parent.mouseY;
		e.updateAfterEvent();
	}

	public function set( txt:String ) {
		#if html5
		visible = false;
		if (htmlTip == null) ensureHtmlTooltip();
		if (txt != null && txt != "") {
			htmlTip.textContent = txt;
			htmlTip.style.display = "block";
		} else {
			htmlTip.style.display = "none";
		}
		#else
		visible = (txt != null);
		if (visible) {
			var bmp:BitmapData = cache[txt];
			if (bmp == null) {
				var txtBmp = new BitmapText( Main.uiFont, txt ).bitmapData;
				bmp = new BitmapData( txtBmp.width + 4, txtBmp.height + 2, false, CityMap.palette.dark );
				bmp.copyPixels( txtBmp, txtBmp.rect, new Point( 2, 1 ), null, null, true );
				cache[txt] = bmp;
			}
			bitmapData = bmp;
		}
		#end
	}
}
