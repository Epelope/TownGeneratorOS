package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.building.Patch;

using com.watabou.utils.PointExtender;

class CemeteryWard extends Ward {

	public var enclosure : Polygon;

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

	private static function rectFits( poly:Polygon, rect:Polygon ):Bool {
		for (v in rect)
			if (!pointInPoly( poly, v ))
				return false;
		return true;
	}

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];

		// Anchor the cemetery plot near the edge of the patch closest to the city center
		// so outer Voronoi triangles do not turn into giant gray wedges.
		var v0:Point = block[0];
		var v1:Point = block[1 % block.length];
		var bestEdgeDist = Math.POSITIVE_INFINITY;
		block.forEdge( function( p0:Point, p1:Point ) {
			var mid = new Point( (p0.x + p1.x) * 0.5, (p0.y + p1.y) * 0.5 );
			var d = Point.distance( mid, model.center );
			if (d < bestEdgeDist) {
				bestEdgeDist = d;
				v0 = p0;
				v1 = p1;
			}
		} );

		var edgeMid = new Point( (v0.x + v1.x) * 0.5, (v0.y + v1.y) * 0.5 );
		var angle = Math.atan2( v1.y - v0.y, v1.x - v0.x );
		var nx = -Math.sin( angle );
		var ny = Math.cos( angle );
		var blockCenter = block.centroid;
		if ((blockCenter.x - edgeMid.x) * nx + (blockCenter.y - edgeMid.y) * ny < 0) {
			nx = -nx;
			ny = -ny;
		}

		// Try compact enclosure sizes anchored just inside the closest edge
		var plotW = Math.min( 11.0, Point.distance( v0, v1 ) * 0.7 );
		var plotH = 7.5;
		enclosure = null;
		for (scale in [1.0, 0.75, 0.55]) {
			var w = Math.max( 4.5, plotW * scale );
			var h = Math.max( 4.0, plotH * scale );
			var candidate = Polygon.rect( w, h );
			candidate.rotate( angle );
			var cx = edgeMid.x + nx * (h * 0.5 + 1.2);
			var cy = edgeMid.y + ny * (h * 0.5 + 1.2);
			candidate.offset( new Point( cx, cy ) );
			if (Ward.rectFitsPoly( block, candidate ) && Ward.polyClearsRiver( model, candidate ) && Ward.polyClearsTowers( model, candidate )) {
				enclosure = candidate;
				break;
			}
		}

		if (enclosure == null) {
			enclosure = Ward.fitRectInPoly( block, angle, 4.5, 3.8, 1.8, 1.4, null, model );
		}
		if (enclosure == null) return;

		var plotCenter = enclosure.centroid;
		var cosA = Math.cos( -angle );
		var sinA = Math.sin( -angle );

		var minX = Math.POSITIVE_INFINITY;
		var maxX = Math.NEGATIVE_INFINITY;
		var minY = Math.POSITIVE_INFINITY;
		var maxY = Math.NEGATIVE_INFINITY;
		for (v in enclosure) {
			var dx = v.x - plotCenter.x;
			var dy = v.y - plotCenter.y;
			var lx = dx * cosA - dy * sinA;
			var ly = dy * cosA + dx * sinA;
			if (lx < minX) minX = lx;
			if (lx > maxX) maxX = lx;
			if (ly < minY) minY = ly;
			if (ly > maxY) maxY = ly;
		}

		// Place 1 small mausoleum / chapel
		var mw = 1.8 + Random.float() * 0.6;
		var mh = 1.3 + Random.float() * 0.5;
		var crypt = Polygon.rect( mw, mh );
		crypt.rotate( angle );
		crypt.offset( plotCenter );
		var mausoleumPos:Point = null;
		if (rectFits( enclosure, crypt )) {
			geometry.push( crypt );
			mausoleumPos = plotCenter;
		}

		// Place neat rows of headstones inside the compact enclosure
		var stepX = 1.4;
		var stepY = 1.8;
		var x = minX + stepX * 0.8;
		while (x <= maxX - stepX * 0.8) {
			var y = minY + stepY * 0.8;
			while (y <= maxY - stepY * 0.8) {
				var wx = plotCenter.x + x * Math.cos( angle ) - y * Math.sin( angle );
				var wy = plotCenter.y + y * Math.cos( angle ) + x * Math.sin( angle );
				var pos = new Point( wx, wy );

				var nearMausoleum = mausoleumPos != null && Point.distance( pos, mausoleumPos ) < 2.2;
				if (!nearMausoleum) {
					var grave = Polygon.rect( 0.55, 0.95 );
					grave.rotate( angle );
					grave.offset( pos );
					if (rectFits( enclosure, grave ))
						geometry.push( grave );
				}
				y += stepY;
			}
			x += stepX;
		}
	}

	public static function rateLocation( model:Model, patch:Patch ):Float {
		if (model.wall != null && patch.withinWalls)
			return Math.POSITIVE_INFINITY;
		return patch.shape.distance( model.center );
	}

	override public inline function getLabel() return "Cemetery";
}
