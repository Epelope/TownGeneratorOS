package com.watabou.towngenerator.mapping;

import openfl.display.BitmapData;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.display.Shape;
import openfl.geom.Matrix;
import openfl.geom.Point;
import openfl.geom.Rectangle;

import com.watabou.towngenerator.building.Model;

// The lit view (?hd=1, or "Realistic lighting" in City Options): the map's own drawing, textured and
// lit on the graphics card. While CityMap draws, it also records here what each shape is made of, how
// tall it is and which way it slopes: red = material * 16, green = height in decimetres, blue = direction.
class HDView {

	public static inline var GRASS = 1;
	public static inline var COBBLE = 2;
	public static inline var DIRT = 3;
	public static inline var SOIL = 4;
	public static inline var WATER = 5;
	public static inline var TILE = 6;
	public static inline var SLATE = 7;
	public static inline var THATCH = 8;
	public static inline var TIMBER = 9;
	public static inline var STONE = 10;
	public static inline var LEAF = 11;
	public static inline var PLAIN = 12;	// keeps the map's own colour: cloth, paint, pools

	static inline var M = 4.0;			// metres per town unit, as the exporter counts them

	#if js
	// read at load: the app rewrites the address
	public static var on:Bool = new js.html.URLSearchParams( js.Browser.location.search ).get( "hd" ) == "1";
	#else
	public static var on:Bool = false;
	#end

	static var data:Shape = new Shape();

	public static function begin() {
		data.graphics.clear();
	}

	static function colour( id:Int, h:Float, dir:Null<Float> ):Int {
		var d = 0;
		if (dir != null) {
			var t = (dir / (Math.PI * 2)) % 1.0;
			d = 1 + Std.int( (t < 0 ? t + 1 : t) * 254 );
		}
		return (id * 16) << 16 | Std.int( Math.min( 255, h * 10 ) ) << 8 | d;
	}

	public static function poly( pts:Array<Point>, id:Int, h:Float=0, ?dir:Float ) {
		if (!on || pts == null || pts.length < 3) return;
		data.graphics.beginFill( colour( id, h, dir ) );
		data.graphics.moveTo( pts[0].x, pts[0].y );
		for (p in pts) data.graphics.lineTo( p.x, p.y );
		data.graphics.endFill();
	}

	public static function line( pts:Array<Point>, width:Float, id:Int, h:Float=0, closed:Bool=false ) {
		if (!on || pts == null || pts.length < 2) return;
		data.graphics.lineStyle( width, colour( id, h, null ) );
		data.graphics.moveTo( pts[0].x, pts[0].y );
		for (p in pts) data.graphics.lineTo( p.x, p.y );
		if (closed) data.graphics.lineTo( pts[0].x, pts[0].y );
		data.graphics.lineStyle();
	}

	public static function disc( x:Float, y:Float, r:Float, id:Int, h:Float ) {
		if (!on) return;
		data.graphics.beginFill( colour( id, h, null ) );
		data.graphics.drawCircle( x, y, r );
		data.graphics.endFill();
	}

	// A rounded heap, highest in the middle: a smooth gradient, so no terraces show close up
	public static function dome( x:Float, y:Float, r:Float, id:Int, base:Float, top:Float ) {
		if (!on) return;
		var box = new Matrix();
		box.createGradientBox( r * 2, r * 2, 0, x - r, y - r );
		var at = [0, 0.45, 0.65, 0.8, 0.9, 0.96, 1.0];
		data.graphics.beginGradientFill( openfl.display.GradientType.RADIAL,
			[for (t in at) colour( id, base + (top - base) * Math.sqrt( 1 - t * t ), null )], [for (t in at) 1.0],
			[for (t in at) Std.int( t * 255 )], box );
		data.graphics.drawCircle( x, y, r );
		data.graphics.endFill();
	}

	public static inline function crown( x:Float, y:Float, r:Float ) {
		dome( x, y, r, LEAF, 1, 1 + r * M );
	}

	static inline function toward( a:Point, b:Point, t:Float ):Point return new Point( a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t );

	static function middle( pts:Array<Point> ):Point {
		var x = 0.0, y = 0.0;
		for (p in pts) { x += p.x; y += p.y; }
		return new Point( x / pts.length, y / pts.length );
	}

	// A solid with rounded edges: `base` at its outline, `top` across its middle
	public static function bevel( pts:Array<Point>, id:Int, base:Float, top:Float ) {
		if (!on || pts.length < 3) return;
		var c = middle( pts );
		for (k in 0...6)
			poly( [for (p in pts) toward( p, c, k * 0.06 )], id, base + (top - base) * Math.sqrt( k / 5 ) );
	}

	// One roof face, climbing from its eave (v0, v1) to the ridge (r0, r1)
	public static function slope( v0:Point, v1:Point, r0:Point, r1:Point, id:Int, eave:Float, ridge:Float, dir:Float ) {
		if (!on) return;
		for (k in 0...10) {
			var a = k / 10, b = (k + 1) / 10;
			poly( [toward( v0, r0, a ), toward( v1, r1, a ), toward( v1, r1, b ), toward( v0, r0, b )], id, eave + (ridge - eave) * a, dir );
		}
	}

	// A lean-to: its eave is the two corners farthest from the wall it leans on
	public static function lean( pts:Array<Point>, wa:Point, wb:Point, id:Int, low:Float, high:Float ) {
		if (!on) return;
		if (pts.length != 4) {
			bevel( pts, id, low, high );
			return;
		}
		var dx = wb.x - wa.x, dy = wb.y - wa.y;
		function off( p:Point ) return Math.abs( (p.x - wa.x) * dy - (p.y - wa.y) * dx );
		var s = pts.copy();
		s.sort( function( p, q ) return off( p ) < off( q ) ? -1 : 1 );
		var r0 = s[0], r1 = s[1], v0 = s[2], v1 = s[3];
		if (Point.distance( v0, r1 ) + Point.distance( v1, r0 ) < Point.distance( v0, r0 ) + Point.distance( v1, r1 )) {
			r0 = s[1];
			r1 = s[0];
		}
		slope( v0, v1, r0, r1, id, low, high, fall( v0, v1, toward( r0, r1, 0.5 ) ) );
	}

	// A range of roofs round a courtyard: a ridge halfway, falling outwards and into the court
	public static function cloister( outer:Array<Point>, court:Array<Point>, id:Int, eave:Float ) {
		if (!on || outer.length != court.length) return;
		var inner = [for (p in outer) {
			var best = court[0];
			for (q in court) if (Point.distance( p, q ) < Point.distance( p, best )) best = q;
			best;
		}];
		var ridge = [for (i in 0...outer.length) toward( outer[i], inner[i], 0.5 )];
		for (i in 0...outer.length) {
			var j = (i + 1) % outer.length;
			var mid = toward( ridge[i], ridge[j], 0.5 );
			slope( outer[i], outer[j], ridge[i], ridge[j], id, eave, eave + 2.2, fall( outer[i], outer[j], mid ) );
			slope( inner[i], inner[j], ridge[i], ridge[j], id, eave, eave + 2.2, fall( inner[i], inner[j], mid ) );
		}
	}

	// Which way a roof face falls: square to its eave, away from a point up on the roof
	public static function fall( v0:Point, v1:Point, up:Point ):Float {
		var a = Math.atan2( v0.x - v1.x, v1.y - v0.y );
		return Math.cos( a ) * ((v0.x + v1.x) / 2 - up.x) + Math.sin( a ) * ((v0.y + v1.y) / 2 - up.y) < 0 ? a + Math.PI : a;
	}

	public static function roofMaterial( c:Int ):Int {
		var r = (c >> 16) & 0xff, g = (c >> 8) & 0xff, b = c & 0xff;
		return r - b > 70 && g > r * 0.75 ? THATCH : (r - b > 40 ? TILE : (r - b > 22 ? TIMBER : SLATE));
	}

	#if js
	static var map:CityMap;
	static var title:DisplayObject;
	static var app:js.html.CanvasElement;		// the map's own canvas, which the zoom and pan code moves
	static var view:js.html.DivElement;		// the lit picture, laid over it; clicks pass through
	static var ready = false;
	static var loading = false;
	static var drawn:{a:Float, x:Float, y:Float, key:String};
	static var seen = "";
	static var since = 0.0;

	// Follows the map: while it moves, the last picture moves with it; once it rests, it is redrawn
	public static function attach( m:CityMap, t:DisplayObject ) {
		var first = map == null;
		map = m;
		title = t;
		drawn = null;
		if (first) {
			app = cast js.Browser.document.querySelector( "canvas" );
			js.Browser.window.requestAnimationFrame( frame );
		}
	}

	static function frame( now:Float ) {
		js.Browser.window.requestAnimationFrame( frame );
		if (!on || map.stage == null) {
			if (view != null) view.style.display = "none";
			return;
		}
		if (!ready) {
			if (!loading) load();
			return;
		}
		var rect = app.getBoundingClientRect();
		var k = rect.width / map.stage.stageWidth;
		var c = map.transform.concatenatedMatrix;
		var a = c.a * k, x = rect.left + c.tx * k, y = rect.top + c.ty * k;
		var w:Int = js.Browser.window.innerWidth;
		var h:Int = js.Browser.window.innerHeight;
		var key = [a, x, y].map( function( v ) return Math.round( v * 100 ) ).join( "," ) + ',$w,$h,${map.showLabels}';
		if (key != seen) {
			seen = key;
			since = now;
		}
		if (drawn != null) {
			var s = a / drawn.a;
			view.style.transform = 'translate(${x - drawn.x * s}px,${y - drawn.y * s}px) scale($s)';
		}
		if ((drawn == null || drawn.key != key) && (drawn == null || now - since > 120)) {
			// with a margin all round, so that a drag does not uncover the flat map underneath
			var mx = Std.int( w * 0.12 ), my = Std.int( h * 0.12 );
			render( a, x + mx, y + my, w + 2 * mx, h + 2 * my, rect.left + mx, rect.top + my, k );
			view.style.left = -mx + "px";
			view.style.top = -my + "px";
			view.style.transformOrigin = '${mx}px ${my}px';
			drawn = {a: a, x: x, y: y, key: key};
			view.style.transform = "";
			view.style.display = "block";
		}
	}

	static function load() {
		loading = true;
		view = js.Browser.document.createDivElement();
		view.id = "hd";
		view.style.cssText = "position:fixed;left:0;top:0;transform-origin:0 0;pointer-events:none;z-index:1;display:none";
		js.Browser.document.body.appendChild( view );
		var script = js.Browser.document.createScriptElement();
		script.onload = function() js.Syntax.code( "window.hdLight.init({0}).then({1})", view, function() ready = true );
		script.src = "hd/light.js";
		js.Browser.document.body.appendChild( script );
	}

	// Draws what is on screen, at up to twice its resolution so that edges come out smooth
	static function render( a:Float, x:Float, y:Float, w:Int, h:Int, left:Float, top:Float, k:Float ) {
		var ss = Math.min( 2.0, Math.min( 4096 / Math.max( w, h ), Math.sqrt( 9e6 / (w * h) ) ) );
		var W = Std.int( w * ss ), H = Std.int( h * ss );
		var m = new Matrix( a * ss, 0, 0, a * ss, x * ss, y * ss );
		var seenBy = new Rectangle( -x / a, -y / a, w / a, h / a );		// in town units
		var labels = map.showLabels;
		map.showLabels = false;
		var restore = [];
		clip( map, seenBy, restore );
		clip( data, seenBy, restore );
		var flat = new BitmapData( W, H, false, CityMap.palette.paper );
		flat.draw( map, m, null, null, null, true );
		var mat = new BitmapData( W, H, false, colour( GRASS, 0, null ) );
		mat.draw( data, m );
		for (f in restore) f();
		map.showLabels = labels;

		var text = new BitmapData( W, H, true, 0 );
		var halos = [];
		hideHalos( map.labelsLayer, halos );
		hideHalos( title, halos );
		if (labels) text.draw( map.labelsLayer, m, null, null, null, true );
		if (title.visible) {
			var t = title.transform.concatenatedMatrix.clone();
			t.scale( k * ss, k * ss );
			t.translate( left * ss, top * ss );
			text.draw( title, t, null, null, null, true );
		}
		for (o in halos) o.visible = true;
		view.style.width = w + "px";
		view.style.height = h + "px";
		js.Syntax.code( "window.hdLight.draw({0}, {1}, {2}, {3}, {4}, {5})",
			canvas( flat ), canvas( mat ), canvas( text ), M / (a * ss), -x / a * M, -y / a * M );
	}

	// A label is its halo copies with the lettering last
	static function hideHalos( o:DisplayObject, hidden:Array<DisplayObject> ) {
		if (!Std.isOfType( o, DisplayObjectContainer )) return;
		var box:DisplayObjectContainer = cast o;
		var n = box.numChildren;
		var label = n > 1 && Std.isOfType( box.getChildAt( n - 1 ), openfl.text.TextField );
		for (i in 0...n) {
			var c = box.getChildAt( i );
			if (label && i < n - 1) {
				if (c.visible) {
					c.visible = false;
					hidden.push( c );
				}
			} else hideHalos( c, hidden );
		}
	}

	static function canvas( b:BitmapData ):js.html.CanvasElement {
		lime._internal.graphics.ImageCanvasUtil.convertToCanvas( b.image );
		lime._internal.graphics.ImageCanvasUtil.sync( b.image, false );
		return cast @:privateAccess b.image.buffer.__srcCanvas;
	}

	// OpenFL draws each shape whole, however little of it is on screen: zoomed in, the fields and the
	// river would need bitmaps far beyond the graphics card. So every shape is cut to the screen while
	// we draw it, on a canvas of its own, and then given its old state back.
	@:access(openfl.geom.Rectangle)
	@:access(openfl.display.DisplayObject)
	@:access(openfl.display.Graphics)
	static function clip( o:DisplayObject, seenBy:Rectangle, restore:Array<Void->Void> ) {
		if (!o.visible || o.__isMask) return;
		var local = seenBy;
		if (o != map && o != data) {		// into this object's own coordinates
			var i = o.transform.matrix.clone();
			if (i.a != 1 || i.b != 0 || i.c != 0 || i.d != 1 || i.tx != 0 || i.ty != 0) {
				i.invert();
				local = seenBy.clone();
				local.__transform( local, i );
			}
		}
		var g = o.__graphics;
		if (g != null && g.__bounds != null) {
			var bounds = g.__bounds, cv = g.__canvas, ctx = g.__context, bmp = g.__bitmap;
			var gw = g.__width, gh = g.__height, soft = g.__softwareDirty, dirty = g.__dirty;
			var rt = g.__renderTransform.clone(), wt = g.__worldTransform.clone();
			g.__bounds = bounds.intersection( local );
			g.__canvas = null;
			g.__context = null;
			g.__bitmap = null;
			g.__width = 0;
			g.__height = 0;
			g.__dirty = true;
			g.__softwareDirty = true;
			restore.push( function() {
				g.__bounds = bounds;
				g.__canvas = cv;
				g.__context = ctx;
				g.__bitmap = bmp;
				g.__width = gw;
				g.__height = gh;
				g.__dirty = dirty;
				g.__softwareDirty = soft;
				g.__renderTransform.copyFrom( rt );
				g.__worldTransform.copyFrom( wt );
			} );
		}
		if (Std.isOfType( o, DisplayObjectContainer )) {
			var box:DisplayObjectContainer = cast o;
			for (i in 0...box.numChildren) clip( box.getChildAt( i ), local, restore );
		}
	}
	#end
}
