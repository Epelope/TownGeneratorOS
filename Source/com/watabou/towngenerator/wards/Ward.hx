package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Building;
import com.watabou.towngenerator.building.Cutter;
import com.watabou.towngenerator.building.Patch;
import com.watabou.towngenerator.building.Model;

using com.watabou.utils.ArrayExtender;
using com.watabou.utils.PointExtender;

class Ward {

	public static inline var MAIN_STREET	= 2.0;
	public static inline var REGULAR_STREET	= 1.0;
	public static inline var ALLEY			= 0.6;

	public var model : Model;
	public var patch : Patch;
	public var name  : String;

	public var geometry	: Array<Polygon>;
	public var buildings: Array<Building>;

	public function new( model:Model, patch:Patch ) {
		this.model = model;
		this.patch = patch;
		this.buildings = [];
	}

	public function createGeometry() {
		geometry = [];
		buildings = [];
	}

	private function computeHeightTier( poly:Polygon ):Int {
		var plazaCenter = model.plaza != null ? model.plaza.shape.center : model.center;
		var dist = Point.distance( poly.center, plazaCenter );
		var prox = model.cityRadius > 0 ? Math.max( 0.0, 1.0 - dist / model.cityRadius ) : 0.5;
		var area = Math.abs( poly.square );

		var score = prox * 1.2 + (area > 45 ? 0.35 : (area < 15 ? -0.35 : 0.0));

		if (Std.is( this, PatriciateWard ) || Std.is( this, AdministrationWard )) {
			score += 1.5;
		} else if (Std.is( this, MerchantWard ) || Std.is( this, MilitaryWard )) {
			score += 1.0;
		} else if (Std.is( this, CraftsmenWard ) || Std.is( this, GateWard )) {
			score += 0.45;
		} else if (Std.is( this, Slum ) || Std.is( this, Farm )) {
			score -= 0.3;
		}

		score += (Random.float() - 0.5) * 0.6;

		if (score >= 1.9) return 3;
		if (score >= 0.9) return 2;
		return 1;
	}

	private function buildBuildings( courtyardProb:Float=0.0, uProb:Float=0.0, lProb:Float=0.0 ) {
		buildings = [];
		var updatedGeometry:Array<Polygon> = [];
		for (lot in geometry) {
			var tier = computeHeightTier( lot );
			var b = Building.fromLot( lot, tier, courtyardProb, uProb, lProb );
			buildings.push( b );
			updatedGeometry.push( b.shape );
		}
		geometry = updatedGeometry;
	}

	public function getCityBlock():Polygon {
		var insetDist:Array<Float> = [];

		var innerPatch = model.wall == null || patch.withinWalls;
		patch.shape.forEdge( function( v0, v1 ) {
			if ((model.wall != null && model.wall.bordersBy( patch, v0, v1 )) ||
				(model.innerWall != null && model.innerWall.bordersBy( patch, v0, v1 )))
				// Not too close to the wall
				insetDist.push( MAIN_STREET/2 );
			else {
				var onStreet = innerPatch && (model.plaza != null && model.plaza.shape.findEdge( v1, v0 ) != -1);
				if (!onStreet)
					for (street in model.arteries)
						if (street.contains( v0 ) && street.contains( v1 )) {
							onStreet = true;
							break;
						}
				var regularWidth = patch.isCore ? REGULAR_STREET * 0.75 : REGULAR_STREET;
				insetDist.push( (onStreet ? MAIN_STREET : (innerPatch ? regularWidth : ALLEY)) / 2 );
			}
		} );

		return patch.shape.isConvex() ?
			patch.shape.shrink( insetDist ) :
			patch.shape.buffer( insetDist );
	}

	private function filterOutskirts() {
		var populatedEdges:Array<Dynamic> = [];

		function addEdge( v1:Point, v2:Point, factor=1.0 ) {
			var dx = v2.x - v1.x;
			var dy = v2.y - v1.y;
			var distances = new Map<Point,Float>();
			var d = patch.shape.max( function( v:Point )
				return distances[v] = (v != v1 && v != v2 ? GeomUtils.distance2line( v1.x, v1.y, dx, dy, v.x, v.y ) : 0) * factor);

			populatedEdges.push( {x: v1.x, y: v1.y, dx: dx, dy: dy, d: distances[d]} );
		}

		patch.shape.forEdge( function( v1:Point, v2:Point ) {
			var onRoad = false;
			for (street in model.arteries)
				if (street.contains( v1 ) && street.contains( v2 )) {
					onRoad = true;
					break;
				}

			if (onRoad)
				addEdge( v1, v2, 1 );
			else {
				var n = model.getNeighbour( patch, v1 );
				if (n != null)
					if (n.withinCity)
						addEdge( v1, v2, model.isEnclosed( n ) ? 1 : 0.4 );
			}
		} );

		// For every vertex: if this belongs only
		// to patches within city, then 1, otherwise 0
		var density = [for (v in patch.shape)
			if (model.gates.contains( v )) 1.0 else
				model.patchByVertex( v ).every( function( p:Patch ) return p.withinCity ) ? 2 * Random.float() : 0.0
		];

		geometry = geometry.filter( function( building:Polygon ) {
			var minDist = 1.0;
			for (edge in populatedEdges)
				for (v in building) {
					// Distance from the center of the building to the edge
					var d = GeomUtils.distance2line( edge.x, edge.y, edge.dx, edge.dy, v.x, v.y );
					var dist = d / edge.d;
					if (dist < minDist)
						minDist = dist;
				}

			var c = building.center;
			var i = patch.shape.interpolate( c );
			var p = 0.0;
			for (j in 0...i.length)
				p += density[j] * i[j];
			minDist /= p;

			return Random.fuzzy( 1 ) > minDist;
		} );
	}

	public function getLabel():String return null;

	public function getTooltip():String {
		var label = getLabel();
		if (label == null)
			return name;
		return name != null ? '$name ($label)' : label;
	}

	public static function rateLocation(model:Model, patch:Patch ):Float return 0;

	public static function createStreetBuildings( p:Polygon, minSq:Float, gridChaos:Float, sizeChaos:Float, emptyProb:Float=0.04, alleyWidth:Float=ALLEY ):Array<Polygon> {
		var blockArea = Math.abs( p.square );
		var subBlocks = blockArea > minSq * 10.0 ?
			createAlleys( p, minSq * 7.5, gridChaos, sizeChaos, 0.0, true, alleyWidth ) :
			[p];

		var result:Array<Polygon> = [];
		var baseSize = Math.max( 1.8, Math.min( 4.2, Math.sqrt( minSq ) * 0.72 ) );

		function rectFitsSub( sub:Polygon, rect:Polygon ):Bool {
			if (!Building.pointInPolygon( rect.centroid, sub )) return false;
			for (v in rect)
				if (!Building.pointInPolygon( v, sub ))
					return false;
			return true;
		}

		function overlapsAny( placed:Array<Polygon>, rect:Polygon ):Bool {
			var rc = rect.centroid;
			for (other in placed) {
				if (Point.distance( rc, other.centroid ) > baseSize * 2.8)
					continue;
				if (Building.pointInPolygon( rc, other ) || Building.pointInPolygon( other.centroid, rect ))
					return true;
				for (v in rect)
					if (Building.pointInPolygon( v, other ))
						return true;
				for (v in other)
					if (Building.pointInPolygon( v, rect ))
						return true;
			}
			return false;
		}

		for (sub in subBlocks) {
			if (Math.abs( sub.square ) < minSq * 0.8) continue;
			var subCenter = sub.centroid;
			var placed:Array<Polygon> = [];

			sub.forEdge( function( v0:Point, v1:Point ) {
				var edgeVec = v1.subtract( v0 );
				var edgeLen = edgeVec.length;
				if (edgeLen < baseSize * 0.9) return;

				var u = edgeVec.clone();
				u.normalize( 1.0 );
				var angle = Math.atan2( u.y, u.x );
				var n = new Point( -u.y, u.x );
				var mid = new Point( (v0.x + v1.x) * 0.5, (v0.y + v1.y) * 0.5 );
				if ((subCenter.x - mid.x) * n.x + (subCenter.y - mid.y) * n.y < 0)
					n = new Point( -n.x, -n.y );

				var cursor = 0.35;
				while (cursor + baseSize * 0.75 <= edgeLen - 0.35) {
					var w = baseSize * (0.85 + Random.float() * (0.55 + sizeChaos * 0.3));
					var d = baseSize * (0.62 + Random.float() * 0.35);
					if (cursor + w > edgeLen - 0.25)
						w = edgeLen - 0.25 - cursor;

					if (w >= baseSize * 0.65) {
						if (!Random.bool( emptyProb )) {
							var pos = v0.add( u.scale( cursor + w * 0.5 ) ).add( n.scale( d * 0.5 + 0.14 ) );
							var house = Polygon.rect( w, d );
							house.rotate( angle );
							house.offset( pos );
							if (rectFitsSub( sub, house ) && !overlapsAny( placed, house )) {
								placed.push( house );
							} else {
								// Try a slightly shallower townhouse if the block is narrow
								var d2 = d * 0.72;
								var pos2 = v0.add( u.scale( cursor + w * 0.5 ) ).add( n.scale( d2 * 0.5 + 0.14 ) );
								var house2 = Polygon.rect( w * 0.9, d2 );
								house2.rotate( angle );
								house2.offset( pos2 );
								if (rectFitsSub( sub, house2 ) && !overlapsAny( placed, house2 ))
									placed.push( house2 );
							}
						}
						cursor += w + 0.28 + Random.float() * 0.35;
					} else {
						break;
					}
				}
			} );

			for (h in placed)
				result.push( h );
		}

		// Fallback if a tiny irregular block couldn't fit perimeter houses
		if (result.length == 0)
			return createAlleys( p, minSq, gridChaos, sizeChaos, emptyProb, true, alleyWidth );

		return result;
	}

	public static function createAlleys( p:Polygon, minSq:Float, gridChaos:Float, sizeChaos:Float, emptyProb:Float=0.04, split=true, alleyWidth:Float=ALLEY ):Array<Polygon> {
		// Looking for the longest edge to cut it
		var v:Point = null;
		var length = -1.0;
		p.forEdge( function( p0, p1 ) {
			var len = Point.distance( p0, p1 );
			if (len > length) {
				length = len;
				v = p0;
			}
		} );

		var spread = 0.8 * gridChaos;
		var ratio = (1 - spread) / 2 + Random.float() * spread;

		// Trying to keep buildings rectangular even in chaotic wards
		var angleSpread = Math.PI / 6 * gridChaos * (p.square < minSq * 4 ? 0.0 : 1);
		var b = (Random.float() - 0.5) * angleSpread;

		var halves = Cutter.bisect( p, v, ratio, b, split ? alleyWidth : 0.0 );

		var buildings = [];
		for (half in halves) {
			if (half.square < minSq * Math.pow( 2, 4 * sizeChaos * (Random.float() - 0.5) )) {
				if (!Random.bool( emptyProb ))
					buildings.push( half );
			} else {
				buildings = buildings.concat( createAlleys( half, minSq, gridChaos, sizeChaos, emptyProb, half.square > minSq / (Random.float() * Random.float()), alleyWidth ) );
			}
		}

		return buildings;
	}

	private static function findLongestEdge( poly:Polygon ):Point
		return poly.min( function( v ) return -poly.vector( v ).length );

	public static function createOrthoBuilding( poly:Polygon, minBlockSq:Float, fill:Float ):Array<Polygon> {
		function slice( poly:Polygon, c1:Point, c2:Point ):Array<Polygon> {
			var v0 = findLongestEdge( poly );
			var v1 = poly.next( v0 );
			var v = v1.subtract( v0 );

			var ratio = 0.4 + Random.float() * 0.2;
			var p1 = GeomUtils.interpolate( v0, v1, ratio );

			var c:Point = if (Math.abs( GeomUtils.scalar( v.x, v.y, c1.x, c1.y ) ) < Math.abs( GeomUtils.scalar( v.x, v.y, c2.x, c2.y ) )) c1 else c2;

			var halves = poly.cut( p1, p1.add( c ) );
			var buildings = [];
			for (half in halves) {
				if (half.square < minBlockSq * Math.pow( 2, Random.normal() * 2 - 1 )) {
					if (Random.bool( fill ))
						buildings.push( half );
				} else {
					buildings = buildings.concat( slice( half, c1, c2 ) );
				}
			}
			return buildings;
		}

		if (poly.square < minBlockSq) {
			return [poly];
		} else {
			var c1 = poly.vector( findLongestEdge( poly ) );
			var c2 = c1.rotate90();
			while (true) {
				var blocks = slice( poly, c1, c2 );
				if (blocks.length > 0)
					return blocks;
			}
		}
	}
}
