package com.watabou.towngenerator.mapping;

import openfl.display.BitmapData;
import openfl.display.BlendMode;
import openfl.display.Graphics;
import openfl.display.Shape;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;

import com.watabou.towngenerator.building.Crops;

// Paints one seamless texture tile per crop, the way a hand-painted map shows a field from
// above: drill rows, ridges, tree crowns, flowers, all over a mottled ground. Rows run along x;
// the field's matrix turns them to its row angle.
class CropTextures {

	public static inline var TILE	= 256;		// tile size in pixels
	public static inline var PX		= 16.0;		// tile pixels per town unit

	static var cache = new Map<String, BitmapData>();

	public static function get( c:Crop ):BitmapData {
		var bmp = cache.get( c.id );
		if (bmp == null) {
			bmp = paint( c );
			cache.set( c.id, bmp );
		}
		return bmp;
	}

	// Tile pixels to town units, turned to the row angle and shifted so fields don't line up
	public static function matrix( angle:Float, ox:Float, oy:Float ):Matrix {
		var m = new Matrix();
		m.scale( 1 / PX, 1 / PX );
		m.rotate( angle );
		m.translate( ox, oy );
		return m;
	}

	// Small deterministic generator so each crop's tile is always the same
	static var seed:Int = 1;
	static inline function rnd():Float {
		seed = (seed * 16807) % 2147483647;
		return (seed - 1) / 2147483646;
	}

	static function mix( c1:Int, c2:Int, t:Float ):Int {
		var r = Std.int( ((c1 >> 16) & 0xff) * (1 - t) + ((c2 >> 16) & 0xff) * t );
		var g = Std.int( ((c1 >> 8) & 0xff) * (1 - t) + ((c2 >> 8) & 0xff) * t );
		var b = Std.int( (c1 & 0xff) * (1 - t) + (c2 & 0xff) * t );
		return (r << 16) | (g << 8) | b;
	}

	static inline var T = TILE;

	// Draws a circle and its copies across the tile edges, so the tile wraps without seams
	static function dot( g:Graphics, x:Float, y:Float, r:Float, col:Int, a:Float ) {
		g.beginFill( col, a );
		for (dx in [-T, 0, T]) for (dy in [-T, 0, T]) {
			var px = x + dx, py = y + dy;
			if (px + r < 0 || px - r > T || py + r < 0 || py - r > T) continue;
			g.drawCircle( px, py, r );
		}
		g.endFill();
	}

	static function stroke( g:Graphics, x1:Float, y1:Float, x2:Float, y2:Float, w:Float, col:Int, a:Float ) {
		g.lineStyle( w, col, a );
		for (dx in [-T, 0, T]) for (dy in [-T, 0, T]) {
			g.moveTo( x1 + dx, y1 + dy );
			g.lineTo( x2 + dx, y2 + dy );
		}
		g.lineStyle();
	}

	// Speckle of n dots of radius r in col
	static function speckle( g:Graphics, n:Int, r:Float, col:Int, a:Float ) {
		for (_ in 0...n) dot( g, rnd() * T, rnd() * T, r * (0.6 + rnd() * 0.8), col, a );
	}

	static function paint( c:Crop ):BitmapData {
		seed = 7;
		for (ch in 0...c.id.length) seed = (seed * 31 + c.id.charCodeAt( ch )) % 2147483647;
		if (seed <= 0) seed += 2147483646;

		// Whole number of rows per tile, so rows wrap cleanly
		var rows = Std.int( Math.max( 2, Math.round( T / (c.spacing * PX) ) ) );
		var rp = T / rows;
		var light = mix( c.base, 0xfff4d8, 0.22 );
		var dark = mix( c.base, 0x1e1a10, 0.35 );

		var s = new Shape();
		var g = s.graphics;
		g.beginFill( c.base );
		g.drawRect( 0, 0, T, T );
		g.endFill();
		// Mottled ground under everything
		speckle( g, 60, rp * 1.2, light, 0.10 );
		speckle( g, 60, rp * 1.2, dark, 0.10 );

		switch (c.look) {
			case Grain:
				for (r in 0...rows) {
					var y = (r + 0.5) * rp;
					stroke( g, 0, y, T, y, rp * 0.42, c.main, 0.55 );
					stroke( g, 0, y - rp * 0.25, T, y - rp * 0.25, rp * 0.16, c.accent, 0.55 );
				}
				speckle( g, 900, rp * 0.13, c.accent, 0.45 );
				speckle( g, 500, rp * 0.12, c.main, 0.4 );
			case Maize:
				for (r in 0...rows) {
					var y = (r + 0.5) * rp;
					stroke( g, 0, y, T, y, rp * 0.18, dark, 0.35 );
					var n = Std.int( T / (rp * 0.45) );
					for (k in 0...n) {
						var x = (k + 0.5) * T / n;
						dot( g, x + 0.8, y + 0.8, rp * 0.27, dark, 0.35 );
						dot( g, x, y, rp * 0.25, c.main, 0.95 );
						dot( g, x - rp * 0.06, y - rp * 0.08, rp * 0.08, c.accent, 0.9 );
					}
				}
			case RowDots:
				for (r in 0...rows) {
					var y = (r + 0.5) * rp;
					var n = Std.int( T / (rp * 0.9) );
					var off = (r % 2) * 0.5;
					for (k in 0...n) {
						var x = (k + 0.5 + off) * T / n;
						var rr = rp * (0.28 + rnd() * 0.08);
						dot( g, x + 0.9, y + 0.9, rr, dark, 0.4 );
						dot( g, x, y, rr, c.main, 0.95 );
						dot( g, x - rr * 0.25, y - rr * 0.25, rr * 0.45, c.accent, 0.8 );
					}
				}
			case Mound:
				for (r in 0...rows) {
					var y = (r + 0.5) * rp;
					stroke( g, 0, y + rp * 0.18, T, y + rp * 0.18, rp * 0.5, dark, 0.5 );
					stroke( g, 0, y, T, y, rp * 0.45, light, 0.45 );
					var n = Std.int( T / (rp * 0.38) );
					for (k in 0...n)
						dot( g, (k + rnd() * 0.6) * T / n, y + (rnd() - 0.5) * rp * 0.2, rp * (0.13 + rnd() * 0.08), c.main, 0.9 );
				}
				speckle( g, 60, rp * 0.09, c.accent, 0.8 );
			case Pulse:
				for (r in 0...rows) {
					var y = (r + 0.5) * rp;
					var x = rnd() * rp;
					while (x < T) {
						var l = rp * (0.6 + rnd() * 0.8);
						stroke( g, x, y, x + l, y, rp * 0.42, c.main, 0.85 );
						x += l + rp * (0.15 + rnd() * 0.35);
					}
				}
				speckle( g, 260, rp * 0.1, c.accent, 0.7 );
			case Flower:
				for (r in 0...rows) {
					var y = (r + 0.5) * rp;
					stroke( g, 0, y, T, y, rp * 0.5, c.main, 0.45 );
				}
				speckle( g, 1400, rp * 0.14, c.accent, 0.75 );
				speckle( g, 300, rp * 0.1, mix( c.accent, 0xffffff, 0.4 ), 0.6 );
			case Orchard:
				speckle( g, 400, rp * 0.1, mix( c.base, 0x9fb070, 0.4 ), 0.35 );
				for (r in 0...rows) {
					var y = (r + 0.5) * rp;
					var n = rows;
					var off = (r % 2) * 0.5;
					for (k in 0...n) {
						var x = (k + 0.5 + off) * T / n + (rnd() - 0.5) * rp * 0.1;
						var rr = rp * (0.36 + rnd() * 0.07);
						dot( g, x + rr * 0.35, y + rr * 0.35, rr, 0x1c2410, 0.35 );
						dot( g, x, y, rr, c.main, 1.0 );
						dot( g, x - rr * 0.25, y - rr * 0.3, rr * 0.55, mix( c.main, 0xe8f0b0, 0.25 ), 0.85 );
						for (_ in 0...3)
							dot( g, x + (rnd() - 0.5) * rr * 1.2, y + (rnd() - 0.5) * rr * 1.2, rr * 0.09, c.accent, 0.9 );
					}
				}
			case Vine:
				for (r in 0...rows) {
					var y = (r + 0.5) * rp;
					stroke( g, 0, y, T, y, rp * 0.08, dark, 0.7 );
					var n = Std.int( T / (rp * 0.32) );
					for (k in 0...n) {
						var x = (k + 0.5) * T / n;
						dot( g, x, y + (rnd() - 0.5) * rp * 0.12, rp * (0.15 + rnd() * 0.05), c.main, 0.95 );
					}
					speckle( g, 6, rp * 0.07, c.accent, 0.9 );
				}
			case Hops:
				for (r in 0...rows) {
					var y = (r + 0.5) * rp;
					stroke( g, 0, y, T, y, rp * 0.06, dark, 0.7 );
					stroke( g, y, 0, y, T, rp * 0.04, dark, 0.45 );
					for (k in 0...rows) {
						var x = (k + 0.5) * rp;
						dot( g, x + 1, y + 1, rp * 0.28, dark, 0.35 );
						dot( g, x, y, rp * 0.26, c.main, 0.95 );
						dot( g, x - rp * 0.07, y - rp * 0.07, rp * 0.11, mix( c.main, 0xe0f0a0, 0.35 ), 0.9 );
					}
				}
			case Meadow:
				// Mown strips, then tufts and flowers
				for (r in 0...rows)
					if (r % 2 == 0) {
						var y = (r + 0.5) * rp;
						stroke( g, 0, y, T, y, rp, light, 0.16 );
					}
				for (_ in 0...420) {
					var x = rnd() * T, y = rnd() * T;
					var l = rp * (0.15 + rnd() * 0.2);
					stroke( g, x, y, x + (rnd() - 0.5) * l, y - l, rp * 0.07, c.main, 0.55 );
				}
				speckle( g, 280, rp * 0.08, c.accent, 0.6 );
			case Fallow:
				for (r in 0...rows) {
					var y = (r + 0.5) * rp;
					var x = 0.0;
					while (x < T) {
						var l = rp * (1.5 + rnd() * 3);
						stroke( g, x, y + (rnd() - 0.5) * rp * 0.25, x + l, y + (rnd() - 0.5) * rp * 0.25, rp * 0.28, c.main, 0.5 );
						x += l;
					}
				}
				speckle( g, 200, rp * 0.16, c.accent, 0.55 );
				speckle( g, 120, rp * 0.1, light, 0.5 );
			case Paddy:
				var cell = rp * 4;
				var nCell = Std.int( Math.max( 1, Math.round( T / cell ) ) );
				cell = T / nCell;
				for (k in 0...nCell) {
					stroke( g, 0, k * cell, T, k * cell, rp * 0.35, c.accent, 0.9 );
					stroke( g, k * cell, 0, k * cell, T, rp * 0.35, c.accent, 0.9 );
				}
				for (r in 0...rows) for (k in 0...rows)
					dot( g, (k + 0.5) * rp, (r + 0.5) * rp, rp * 0.14, c.main, 0.85 );
			case Fibre:
				for (_ in 0...1500) {
					var x = rnd() * T, y = rnd() * T;
					var l = rp * (0.5 + rnd() * 0.6);
					stroke( g, x, y, x + rp * 0.08, y + l, rp * 0.16, rnd() < 0.5 ? c.main : c.accent, 0.75 );
				}
			case Sprawl:
				for (_ in 0...Std.int( rows * rows * 1.4 )) {
					var x = rnd() * T, y = rnd() * T;
					var rr = rp * (0.25 + rnd() * 0.25);
					dot( g, x + 0.8, y + 0.8, rr, dark, 0.3 );
					dot( g, x, y, rr, c.main, 0.85 );
				}
				speckle( g, Std.int( rows * rows * 0.25 ), rp * 0.16, c.accent, 0.95 );
			case Berry:
				for (r in 0...rows) {
					var y = (r + 0.5) * rp;
					var n = Std.int( T / (rp * 0.55) );
					for (k in 0...n) {
						var x = (k + 0.5) * T / n;
						var rr = rp * (0.26 + rnd() * 0.06);
						dot( g, x + 0.8, y + 0.8, rr, dark, 0.4 );
						dot( g, x, y, rr, c.main, 0.95 );
						if (rnd() < 0.35) dot( g, x + (rnd() - 0.5) * rr, y + (rnd() - 0.5) * rr, rr * 0.22, c.accent, 0.95 );
					}
				}
			case Wetland:
				speckle( g, 40, rp * 1.4, c.accent, 0.35 );
				for (_ in 0...260) {
					var x = rnd() * T, y = rnd() * T;
					for (k in 0...4) {
						var a = -Math.PI / 2 + (rnd() - 0.5) * 1.2;
						var l = rp * (0.35 + rnd() * 0.3);
						stroke( g, x, y, x + Math.cos( a ) * l, y + Math.sin( a ) * l, rp * 0.06, c.main, 0.8 );
					}
				}
		}

		var bmp = new BitmapData( T, T, false, c.base );
		bmp.draw( s );

		// Painterly unevenness: seamless noise laid over the whole tile
		var noise = new BitmapData( T, T, false, 0x808080 );
		noise.perlinNoise( T / 3, T / 3, 3, seed % 1000, true, true, 7, true );
		bmp.draw( noise, null, new ColorTransform( 1, 1, 1, 0.22 ), BlendMode.OVERLAY );
		noise.dispose();
		// Punch the contrast up to match the inked buildings: stretch every channel around mid-grey
		var k = 1.45;
		bmp.colorTransform( bmp.rect, new ColorTransform( k, k, k, 1, 128 * (1 - k), 128 * (1 - k), 128 * (1 - k), 0 ) );
		return bmp;
	}
}
