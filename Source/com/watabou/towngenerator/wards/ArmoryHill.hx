package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

using com.watabou.utils.PointExtender;

// A fortified armory on a hill just outside town: contoured slopes, a star-shaped fort on the
// summit with bastions, a keep, the arsenal hall and a powder magazine, and a switchback road up.
class ArmoryHill extends Ward {

	public var contours	: Array<Polygon> = [];			// hill contours, foot first
	public var hachures	: Array<{a:Point, b:Point}> = [];	// slope strokes between the lowest contours
	public var curtain	: Null<Polygon>;					// the fort's wall line, bastions included
	public var path		: Array<Point> = [];				// switchback road from the foot to the gate
	public var gate		: Null<Point>;

	public function new( model:Model, patch:Patch ) {
		super( model, patch );
	}

	// Distance from c to the polygon's edge along direction a
	static function reach( poly:Polygon, c:Point, a:Float ):Float {
		var dx = Math.cos( a ), dy = Math.sin( a );
		var best = 1e9;
		var n = poly.length;
		for (i in 0...n) {
			var p = poly[i], q = poly[(i + 1) % n];
			var ex = q.x - p.x, ey = q.y - p.y;
			var den = dx * ey - dy * ex;
			if (Math.abs( den ) < 1e-9) continue;
			var t = ((p.x - c.x) * ey - (p.y - c.y) * ex) / den;
			var s = ((p.x - c.x) * dy - (p.y - c.y) * dx) / den;
			if (t > 0 && s >= 0 && s <= 1 && t < best) best = t;
		}
		return best;
	}

	override public function createGeometry() {
		geometry = [];
		contours = [];
		hachures = [];
		path = [];
		curtain = null;
		var shape = patch.shape;
		var c = shape.centroid;

		// Rays from the summit to the patch edge give the hill its footprint
		var N = 40;
		var rays = [for (i in 0...N) reach( shape, c, i / N * Math.PI * 2 )];
		var ph1 = Random.float() * 6.28, ph2 = Random.float() * 6.28;
		var levels = [0.88, 0.70, 0.53, 0.38, 0.26];
		for (lv in levels) {
			var pts = [];
			for (i in 0...N) {
				var a = i / N * Math.PI * 2;
				var wob = 1 + 0.07 * Math.sin( 3 * a + ph1 ) + 0.05 * Math.sin( 5 * a + ph2 ) + (Random.float() - 0.5) * 0.04;
				var r = rays[i] * lv * wob;
				pts.push( new Point( c.x + Math.cos( a ) * r, c.y + Math.sin( a ) * r ) );
			}
			contours.push( new Polygon( pts ) );
		}

		// Slope strokes from the foot contour toward the next one up
		var foot = contours[0], next = contours[1];
		for (i in 0...N) for (k in 0...3) {
			var t = (i + k / 3) / N;
			var j = Std.int( t * N ) % N, j1 = (j + 1) % N, f = t * N - Std.int( t * N );
			var a = new Point( foot[j].x + (foot[j1].x - foot[j].x) * f, foot[j].y + (foot[j1].y - foot[j].y) * f );
			var b = new Point( next[j].x + (next[j1].x - next[j].x) * f, next[j].y + (next[j1].y - next[j].y) * f );
			var len = 0.35 + Random.float() * 0.3;
			hachures.push( {a: b.add( a.subtract( b ).scale( 0.1 ) ), b: b.add( a.subtract( b ).scale( 0.1 + len ) )} );
		}

		// Star fort on the summit, fitted inside the top contour
		var top = contours[contours.length - 1];
		var rTop = 1e9;
		for (p in top) rTop = Math.min( rTop, Point.distance( p, c ) );
		var nB = rTop > 9 ? 5 : 4;
		var rc = Math.min( 9.0, rTop * 0.78 );
		if (rc < 2.5) return;
		var rot = Random.float() * Math.PI;
		var pts = [];
		for (i in 0...nB) {
			var a = rot + i / nB * Math.PI * 2;
			var a1 = rot + (i + 1) / nB * Math.PI * 2;
			// bastion: two flanks and a point
			var tip = new Point( c.x + Math.cos( a ) * rc * 1.32, c.y + Math.sin( a ) * rc * 1.32 );
			var fl = new Point( c.x + Math.cos( a - 0.28 ) * rc * 0.95, c.y + Math.sin( a - 0.28 ) * rc * 0.95 );
			var fr = new Point( c.x + Math.cos( a + 0.28 ) * rc * 0.95, c.y + Math.sin( a + 0.28 ) * rc * 0.95 );
			var sl = new Point( c.x + Math.cos( a - 0.2 ) * rc * 0.8, c.y + Math.sin( a - 0.2 ) * rc * 0.8 );
			var sr = new Point( c.x + Math.cos( a + 0.2 ) * rc * 0.8, c.y + Math.sin( a + 0.2 ) * rc * 0.8 );
			pts.push( sl );
			pts.push( fl );
			pts.push( tip );
			pts.push( fr );
			pts.push( sr );
		}
		curtain = new Polygon( pts );

		// Buildings inside: keep, arsenal hall, magazine, barracks
		var u = new Point( Math.cos( rot ), Math.sin( rot ) );
		var n = new Point( -u.y, u.x );
		inline function rect( du:Float, dn:Float, w:Float, h:Float ):Polygon {
			var r = Polygon.rect( w, h );
			r.rotate( rot );
			r.offset( c.add( u.scale( du ) ).add( n.scale( dn ) ) );
			return r;
		}
		var s = rc / 6;
		geometry.push( rect( -0.4 * s, -1.6 * s, 2.6 * s, 2.6 * s ) );		// keep
		geometry.push( rect( 1.2 * s, 1.5 * s, 5.0 * s, 1.7 * s ) );		// arsenal hall
		geometry.push( rect( -2.6 * s, 1.6 * s, 1.4 * s, 1.4 * s ) );		// powder magazine
		geometry.push( rect( 2.4 * s, -1.9 * s, 1.6 * s, 3.2 * s ) );		// barracks

		// Gate on the side facing town, and a switchback road down to the foot
		var toTown = model.center.subtract( c );
		var ga = Math.atan2( toTown.y, toTown.x );
		var best = 0;
		var bestD = 1e9;
		for (i in 0...nB) {
			var a = rot + (i + 0.5) / nB * Math.PI * 2;
			var d = Math.abs( Math.atan2( Math.sin( a - ga ), Math.cos( a - ga ) ) );
			if (d < bestD) { bestD = d; best = i; }
		}
		var gAng = rot + (best + 0.5) / nB * Math.PI * 2;
		gate = new Point( c.x + Math.cos( gAng ) * rc * 0.82, c.y + Math.sin( gAng ) * rc * 0.82 );
		var footR = reach( shape, c, gAng ) * 0.97;
		var gu = new Point( Math.cos( gAng ), Math.sin( gAng ) );
		var gn = new Point( -gu.y, gu.x );
		path.push( gate );
		var turns = 4;
		for (k in 1...turns + 1) {
			var t = k / turns;
			var r = rc * 0.82 + (footR - rc * 0.82) * t;
			var side = (k % 2 == 0 ? 1 : -1) * (k == turns ? 0 : 1);
			var w = Math.min( 4.5, footR * 0.25 ) * side;
			path.push( c.add( gu.scale( r ) ).add( gn.scale( w ) ) );
		}
	}

	override public inline function getLabel() return "Armory";
}
