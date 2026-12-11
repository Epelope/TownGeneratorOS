package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

class CemeteryWard extends Ward {

	private static function pointInPoly( poly:Polygon, p:Point ):Bool {
		var inside = false;
		var len = poly.length;
		var j = len - 1;
		for (i in 0...len) {
			var vi = poly[i];
			var vj = poly[j];
			if (((vi.y > p.y) != (vj.y > p.y)) &&
				(p.x < (vj.x - vi.x) * (p.y - vi.y) / (vj.y - vi.y) + vi.x)) {
				inside = !inside;
			}
			j = i;
		}
		return inside;
	}

	private static function rectFits( block:Polygon, rect:Polygon ):Bool {
		for (v in rect)
			if (!pointInPoly( block, v ))
				return false;
		return true;
	}

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];

		// Align rows with the longest edge of the block
		var v0:Point = block[0];
		var v1:Point = block[1 % block.length];
		var maxLen = -1.0;
		block.forEdge( function( p0:Point, p1:Point ) {
			var len = Point.distance( p0, p1 );
			if (len > maxLen) {
				maxLen = len;
				v0 = p0;
				v1 = p1;
			}
		} );

		var angle = Math.atan2( v1.y - v0.y, v1.x - v0.x );
		var cosA = Math.cos( -angle );
		var sinA = Math.sin( -angle );
		var center = block.centroid;

		// Compute bounding box in local rotated space
		var minX = Math.POSITIVE_INFINITY;
		var maxX = Math.NEGATIVE_INFINITY;
		var minY = Math.POSITIVE_INFINITY;
		var maxY = Math.NEGATIVE_INFINITY;
		for (v in block) {
			var dx = v.x - center.x;
			var dy = v.y - center.y;
			var lx = dx * cosA - dy * sinA;
			var ly = dy * cosA + dx * sinA;
			if (lx < minX) minX = lx;
			if (lx > maxX) maxX = lx;
			if (ly < minY) minY = ly;
			if (ly > maxY) maxY = ly;
		}

		// Place 1-2 small mausoleums / crypts
		var mausoleums:Array<Point> = [];
		var nMausoleums = Random.bool( 0.5 ) ? 2 : 1;
		for (i in 0...nMausoleums) {
			var mw = 2.0 + Random.float() * 1.0;
			var mh = 1.5 + Random.float() * 0.8;
			var crypt = Polygon.rect( mw, mh );
			crypt.rotate( angle );
			var offsetLocalX = (i == 0 ? 0.0 : (Random.bool() ? 4.0 : -4.0));
			var offsetLocalY = (i == 0 ? 0.0 : (Random.bool() ? 3.0 : -3.0));
			var wx = center.x + offsetLocalX * Math.cos( angle ) - offsetLocalY * Math.sin( angle );
			var wy = center.y + offsetLocalY * Math.cos( angle ) + offsetLocalX * Math.sin( angle );
			var pos = new Point( wx, wy );
			crypt.offset( pos );
			if (rectFits( block, crypt )) {
				geometry.push( crypt );
				mausoleums.push( pos );
			}
		}

		// Place ordered grave / headstone rows
		var stepX = 1.5;
		var stepY = 2.1;
		var x = minX + stepX;
		while (x <= maxX - stepX) {
			var y = minY + stepY;
			while (y <= maxY - stepY) {
				var wx = center.x + x * Math.cos( angle ) - y * Math.sin( angle );
				var wy = center.y + y * Math.cos( angle ) + x * Math.sin( angle );
				var pos = new Point( wx, wy );

				var nearMausoleum = false;
				for (m in mausoleums)
					if (Point.distance( pos, m ) < 2.6) {
						nearMausoleum = true;
						break;
					}

				if (!nearMausoleum) {
					var grave = Polygon.rect( 0.65, 1.15 );
					grave.rotate( angle );
					grave.offset( pos );
					if (rectFits( block, grave ))
						geometry.push( grave );
				}
				y += stepY;
			}
			x += stepX;
		}

		if (geometry.length == 0) {
			var fallback = Polygon.rect( 1.6, 1.6 );
			fallback.rotate( angle );
			fallback.offset( center );
			geometry.push( fallback );
		}
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		if (model.wall != null && patch.withinWalls)
			return Math.POSITIVE_INFINITY;
		return patch.shape.distance( model.center );
	}

	override public inline function getLabel() return "Cemetery";
}
