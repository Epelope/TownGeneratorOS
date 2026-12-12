package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Building;
import com.watabou.towngenerator.building.Cutter;
import com.watabou.towngenerator.building.HeroStructure;
import com.watabou.towngenerator.building.TownAudit;
import com.watabou.towngenerator.building.Patch;
import com.watabou.towngenerator.building.Model;

using com.watabou.utils.ArrayExtender;
using com.watabou.utils.PointExtender;

class Ward {

	public static inline var MAIN_STREET	= 2.0;
	public static inline var REGULAR_STREET	= 1.0;
	public static inline var ALLEY			= 0.6;
	public static inline var QUAY			= 1.0;

	public var model : Model;
	public var patch : Patch;
	public var name  : String;

	public var geometry			: Array<Polygon>;
	public var buildings		: Array<Building>;
	public var heroStructures	: Array<HeroStructure>;
	public var yardDetail		: Null<com.watabou.towngenerator.building.YardDetail>;
	// Built-up blocks (the ground between them is streets and alleys)
	public var blocks			: Array<Polygon> = [];
	// The ward's land inside the surrounding streets
	public var cityBlock		: Null<Polygon>;

	public function new( model:Model, patch:Patch ) {
		this.model = model;
		this.patch = patch;
		this.buildings = [];
		this.heroStructures = [];
		this.yardDetail = null;
	}

	public function createGeometry() {
		geometry = [];
		buildings = [];
		heroStructures = [];
		yardDetail = null;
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
			// No house stands under a tower, across a wall, in a street or on a bridge
			if (!clearsFortifications( model, b.shape ) || !clearsWays( model, b.shape )) continue;
			var overlaps = false;
			for (prev in buildings) {
				if (polysOverlap( b.shape, prev.shape, 0.1 )) {
					overlaps = true;
					break;
				}
			}
			if (overlaps) continue;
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
			else if (model.isWaterEdge( v0, v1 ))
				// A quay along the shore or river bank
				insetDist.push( QUAY );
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

		cityBlock = patch.shape.isConvex() ?
			patch.shape.shrink( insetDist ) :
			patch.shape.buffer( insetDist );
		return cityBlock;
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
		var base = if (label == null) name else (name != null ? '$name ($label)' : label);
		if (heroStructures != null && heroStructures.length > 0) {
			var hNames = [for (h in heroStructures) h.name].join( ", " );
			return base != null ? '$base — $hNames' : hNames;
		}
		return base;
	}

	public function spawnHeroStructures( block:Polygon, districtKey:String, ?existingPolys:Array<Polygon>, maxAllowed:Int=3 ):Array<Polygon> {
		heroStructures = [];
		var placedBounds:Array<Polygon> = [];
		if (block == null || block.length < 3)
			return placedBounds;

		var blockArea = Math.abs( block.square );
		if (blockArea < 16.0)
			return placedBounds;

		var pool = HeroStructure.getPool( districtKey );
		if (pool == null || pool.length == 0)
			return placedBounds;

		var target = if (blockArea < 55.0) {
			Random.bool( 0.5 ) ? 1 : 0;
		} else if (blockArea < 180.0) {
			Random.int( 1, 3 ); // 1 or 2
		} else {
			Random.int( 1, 4 ); // 1, 2, or 3
		};
		if (target > maxAllowed) target = maxAllowed;
		if (target <= 0) return placedBounds;

		var specs = pool.copy();
		for (i in 0...specs.length) {
			var j = Random.int( 0, specs.length );
			var tmp = specs[i];
			specs[i] = specs[j];
			specs[j] = tmp;
		}

		var angle = longestEdgeAngle( block );
		var blockCenter = block.centroid;
		var boundsRect = block.getBounds();

		// Candidate anchor points: center first, then interior samples for 2nd/3rd hero structures
		var anchors:Array<Point> = [blockCenter];
		for (v in block)
			anchors.push( GeomUtils.interpolate( blockCenter, v, 0.45 ) );
		for (gx in 1...4)
			for (gy in 1...4) {
				var pt = new Point( boundsRect.left + boundsRect.width * (gx / 4.0), boundsRect.top + boundsRect.height * (gy / 4.0) );
				if (Building.pointInPolygon( pt, block ))
					anchors.push( pt );
			}

		var specIdx = 0;
		while (heroStructures.length < target && specIdx < specs.length) {
			var spec = specs[specIdx++];
			var chosen:Null<Polygon> = null;
			var need = HeroStructure.siteNeeds( spec.name );
			var ang = angle + (Random.bool( 0.35 ) ? Math.PI * 0.5 : 0.0);

			for (anchor in anchors) {
				var cand = Polygon.rect( spec.w, spec.h );
				cand.rotate( ang );
				cand.offset( anchor );
				if (!rectFitsPoly( block, cand ) || !polyClearsRiver( model, cand ) || !polyClearsTowers( model, cand ) || !clearsFortifications( model, cand ) || !clearsWays( model, cand ))
					continue;
				// a watermill needs its river, a lighthouse its sea
				if (need != null && !model.siteHas( need, cand ))
					continue;

				var hits = false;
				for (pb in placedBounds)
					if (polysOverlap( cand, pb, 0.65 )) { hits = true; break; }
				if (!hits && existingPolys != null) {
					for (ep in existingPolys)
						if (polysOverlap( cand, ep, 0.45 )) { hits = true; break; }
				}
				if (!hits) {
					chosen = cand;
					break;
				}
			}

			// Compact scaled fallback if full spec size didn't fit
			if (chosen == null) {
				var cand = fitRectInPoly( block, ang, spec.w, spec.h, spec.w * 0.62, spec.h * 0.62, null, model );
				if (cand != null && (need == null || model.siteHas( need, cand )) && clearsFortifications( model, cand ) && clearsWays( model, cand )) {
					var hits = false;
					for (pb in placedBounds)
						if (polysOverlap( cand, pb, 0.65 )) { hits = true; break; }
					if (!hits && existingPolys != null) {
						for (ep in existingPolys)
							if (polysOverlap( cand, ep, 0.45 )) { hits = true; break; }
					}
					if (!hits)
						chosen = cand;
				}
			}

			if (chosen != null) {
				heroStructures.push( HeroStructure.buildFromSpec( spec, chosen ) );
				placedBounds.push( chosen );
			}
		}

		return placedBounds;
	}

	public static function rateLocation(model:Model, patch:Patch ):Float return 0;

	public static function longestEdgeAngle( poly:Polygon ):Float {
		var bestLen = -1.0;
		var angle = 0.0;
		poly.forEdge( function( p0:Point, p1:Point ) {
			var dx = p1.x - p0.x;
			var dy = p1.y - p0.y;
			var len = dx * dx + dy * dy;
			if (len > bestLen) {
				bestLen = len;
				angle = Math.atan2( dy, dx );
			}
		} );
		return angle;
	}

	public static function pointToSegmentDist( p:Point, a:Point, b:Point ):Float {
		var dx = b.x - a.x;
		var dy = b.y - a.y;
		var lenSq = dx * dx + dy * dy;
		if (lenSq < 1e-8) return Point.distance( p, a );
		var t = ( (p.x - a.x) * dx + (p.y - a.y) * dy ) / lenSq;
		if (t < 0) t = 0 else if (t > 1) t = 1;
		return Point.distance( p, new Point( a.x + t * dx, a.y + t * dy ) );
	}

	public static function rectFitsPoly( poly:Polygon, rect:Polygon ):Bool {
		if (poly == null || poly.length < 3 || rect == null || rect.length < 3)
			return false;
		if (!Building.pointInPolygon( rect.centroid, poly ))
			return false;
		for (v in rect)
			if (!Building.pointInPolygon( v, poly ))
				return false;

		var rLen = rect.length;
		var pLen = poly.length;
		for (i in 0...rLen) {
			var a0 = rect[i];
			var a1 = rect[(i + 1) % rLen];
			var dax = a1.x - a0.x;
			var day = a1.y - a0.y;
			for (j in 0...pLen) {
				var b0 = poly[j];
				var b1 = poly[(j + 1) % pLen];
				var res = GeomUtils.intersectLines( a0.x, a0.y, dax, day, b0.x, b0.y, b1.x - b0.x, b1.y - b0.y );
				if (res != null && res.x > 1e-4 && res.x < 1.0 - 1e-4 && res.y > 1e-4 && res.y < 1.0 - 1e-4)
					return false;
			}
		}
		return true;
	}

	public static function polysOverlap( a:Polygon, b:Polygon, minGap:Float=0.25 ):Bool {
		if (Building.pointInPolygon( a.centroid, b ) || Building.pointInPolygon( b.centroid, a ))
			return true;
		for (v in a)
			if (Building.pointInPolygon( v, b ))
				return true;
		for (v in b)
			if (Building.pointInPolygon( v, a ))
				return true;

		var aLen = a.length;
		var bLen = b.length;
		for (i in 0...aLen) {
			var a0 = a[i];
			var a1 = a[(i + 1) % aLen];
			var dax = a1.x - a0.x;
			var day = a1.y - a0.y;
			for (j in 0...bLen) {
				var b0 = b[j];
				var b1 = b[(j + 1) % bLen];
				var res = GeomUtils.intersectLines( a0.x, a0.y, dax, day, b0.x, b0.y, b1.x - b0.x, b1.y - b0.y );
				if (res != null && res.x >= 0.0 && res.x <= 1.0 && res.y >= 0.0 && res.y <= 1.0)
					return true;
			}
		}

		if (minGap > 0.0) {
			for (v in a) {
				for (j in 0...bLen) {
					if (pointToSegmentDist( v, b[j], b[(j + 1) % bLen] ) < minGap)
						return true;
				}
			}
			for (v in b) {
				for (i in 0...aLen) {
					if (pointToSegmentDist( v, a[i], a[(i + 1) % aLen] ) < minGap)
						return true;
				}
			}
		}
		return false;
	}

	public static function polyClearsTowers( model:Model, poly:Polygon ):Bool {
		if (model == null || poly == null || poly.length < 3)
			return true;

		inline function clearsList( towers:Array<Point>, minD:Float ):Bool {
			var ok = true;
			if (towers != null) {
				for (t in towers) {
					if (Building.pointInPolygon( t, poly )) {
						ok = false;
						break;
					}
					var n = poly.length;
					for (i in 0...n) {
						if (pointToSegmentDist( t, poly[i], poly[(i + 1) % n] ) < minD) {
							ok = false;
							break;
						}
					}
					if (!ok) break;
				}
			}
			return ok;
		}

		if (model.wall != null && !clearsList( model.wall.towers, 2.1 ))
			return false;
		if (model.innerWall != null && !clearsList( model.innerWall.towers, 1.45 ))
			return false;
		if (model.citadel != null && Std.isOfType( model.citadel.ward, Castle )) {
			var cw = cast( model.citadel.ward, Castle ).wall;
			if (cw != null && !clearsList( cw.towers, 2.9 ))
				return false;
		}
		return true;
	}

	// Whether a footprint keeps off every standing wall and tower as they are drawn
	public static function clearsFortifications( model:Model, poly:Polygon ):Bool {
		if (model == null || poly == null || poly.length < 3) return true;
		// the lighthouse and its keeper's cottage
		for (lg in model.lighthouseGround())
			if (polysOverlap( poly, lg, 0.4 )) return false;
		for (w in TownAudit.allWalls( model )) {
			var len = w.wall.shape.length;
			for (i in 0...len) if (w.wall.segments[i])
				if (TownAudit.polySegDist( poly, w.wall.shape[i], w.wall.shape[(i + 1) % len] ) < w.half + 0.15)
					return false;
			for (t in TownAudit.towersOf( model, w ))
				if (TownAudit.polyPointDist( poly, t.p ) < t.r + 0.15)
					return false;
		}
		return true;
	}

	// Whether a footprint keeps off the streets and the bridge decks
	public static function clearsWays( model:Model, poly:Polygon, margin:Float=0.15 ):Bool {
		if (model == null || poly == null || poly.length < 3) return true;
		if (model.arteries != null)
			for (art in model.arteries) for (k in 0...art.length - 1)
				if (TownAudit.polySegDist( poly, art[k], art[k + 1] ) < TownAudit.ROAD_HALF - margin) return false;
		if (model.bridges != null)
			for (br in model.bridges) for (k in 0...br.path.length - 1)
				if (TownAudit.polySegDist( poly, br.path[k], br.path[k + 1] ) < br.width / 2 - margin) return false;
		return true;
	}

	public static function polyClearsRiver( model:Model, poly:Polygon ):Bool {
		if (model == null || model.river == null || model.river.length < 2)
			return true;
		var minClearance = model.riverWidth * 0.55 + 0.8;
		if (model.distToRiver( poly.center ) <= minClearance)
			return false;
		var n = poly.length;
		for (i in 0...n) {
			var a = poly[i];
			var b = poly[(i + 1) % n];
			if (model.distToRiver( a ) <= minClearance * 0.85)
				return false;
			if (model.distToRiver( new Point( (a.x + b.x) * 0.5, (a.y + b.y) * 0.5 ) ) <= minClearance * 0.85)
				return false;
		}
		return true;
	}

	public static function fitRectInPoly( poly:Polygon, angle:Float, maxW:Float, maxH:Float, minW:Float=1.3, minH:Float=1.0, ?preferredCenter:Point, ?model:Model ):Null<Polygon> {
		if (poly == null || poly.length < 3 || Math.abs( poly.square ) < minW * minH)
			return null;

		var hasRiver = model != null && model.river != null && model.river.length >= 2;
		var riverClear = hasRiver ? (model.riverWidth * 0.55 + 0.8) : 0.0;

		var candidates:Array<Point> = [];
		if (preferredCenter != null && Building.pointInPolygon( preferredCenter, poly ))
			candidates.push( preferredCenter );

		var cCentroid = poly.centroid;
		if (Building.pointInPolygon( cCentroid, poly ))
			candidates.push( cCentroid );
		var cMean = poly.center;
		if (Building.pointInPolygon( cMean, poly ))
			candidates.push( cMean );

		// Sample interior points to find the widest dry belly of irregular/river-crossed polygons
		var bounds = poly.getBounds();
		for (gx in 1...5) {
			for (gy in 1...5) {
				var pt = new Point( bounds.left + bounds.width * (gx / 5.0), bounds.top + bounds.height * (gy / 5.0) );
				if (Building.pointInPolygon( pt, poly ))
					candidates.push( pt );
			}
		}

		if (candidates.length == 0)
			return null;

		// Order top centers by clearance from polygon edges and river
		var scored:Array<{pt:Point, d:Float}> = [];
		for (pt in candidates) {
			var minD = Math.POSITIVE_INFINITY;
			poly.forEdge( function( p0:Point, p1:Point ) {
				var d = pointToSegmentDist( pt, p0, p1 );
				if (d < minD) minD = d;
			} );
			if (hasRiver) {
				var rd = model.distToRiver( pt ) - riverClear;
				if (rd < minD) minD = rd;
			}
			scored.push( {pt: pt, d: minD} );
		}
		scored.sort( function( a, b ) return a.d > b.d ? -1 : (a.d < b.d ? 1 : 0) );

		var testCenters:Array<Point> = [];
		if (preferredCenter != null && Building.pointInPolygon( preferredCenter, poly ) && (!hasRiver || model.distToRiver( preferredCenter ) > riverClear))
			testCenters.push( preferredCenter );
		for (i in 0...Std.int( Math.min( 3, scored.length ) ))
			if (!hasRiver || scored[i].d > 0)
				testCenters.push( scored[i].pt );
		if (testCenters.length == 0)
			testCenters.push( scored[0].pt );

		var bestRect:Null<Polygon> = null;
		var bestArea = 0.0;
		var scales = [1.0, 0.84, 0.70, 0.56, 0.44, 0.34, 0.25];
		var angles = [angle, angle + Math.PI * 0.5];

		for (center in testCenters) {
			for (ang in angles) {
				for (sw in scales) {
					var w = maxW * sw;
					if (w < minW) continue;
					for (sh in scales) {
						var h = maxH * sh;
						if (h < minH) continue;
						if (w * h <= bestArea) continue;

						var rect = Polygon.rect( w, h );
						rect.rotate( ang );
						rect.offset( center );
						if (rectFitsPoly( poly, rect ) && polyClearsRiver( model, rect ) && polyClearsTowers( model, rect )) {
							bestArea = w * h;
							bestRect = rect;
						}
					}
				}
			}
		}

		return bestRect;
	}

	// Moves every edge of a simple polygon d inwards. Null when an edge would vanish or flip,
	// or the result crosses itself (the block is too narrow for that depth).
	public static function offsetRing( p:Polygon, d:Float ):Null<Polygon> {
		var n = p.length;
		if (n < 3 || d <= 0) return null;
		var dirs = [for (i in 0...n) { var e = p[(i + 1) % n].subtract( p[i] ); if (e.length < 1e-6) return null; e.normalize( 1.0 ); e; }];
		var sign = p.square > 0 ? 1.0 : -1.0;
		var m0 = GeomUtils.interpolate( p[0], p[1] );
		var probe = new Point( m0.x - dirs[0].y * sign * 0.01, m0.y + dirs[0].x * sign * 0.01 );
		if (!Building.pointInPolygon( probe, p )) sign = -sign;
		var norms = [for (u in dirs) new Point( -u.y * sign, u.x * sign )];
		var out:Array<Point> = [];
		for (i in 0...n) {
			var j = (i + n - 1) % n;
			var a = p[j].add( norms[j].scale( d ) );
			var b = p[i].add( norms[i].scale( d ) );
			var cross = dirs[j].x * dirs[i].y - dirs[j].y * dirs[i].x;
			if (Math.abs( cross ) < 1e-3)
				out.push( b );
			else {
				var x = GeomUtils.intersectLines( a.x, a.y, dirs[j].x, dirs[j].y, b.x, b.y, dirs[i].x, dirs[i].y );
				if (x == null) return null;
				out.push( new Point( a.x + dirs[j].x * x.x, a.y + dirs[j].y * x.x ) );
			}
		}
		for (i in 0...n) {
			var e = out[(i + 1) % n].subtract( out[i] );
			if (e.length < 0.2 || e.x * dirs[i].x + e.y * dirs[i].y <= 0) return null;
		}
		for (i in 0...n) for (k in (i + 2)...n) {
			if (i == 0 && k == n - 1) continue;
			if (segmentsCross( out[i], out[(i + 1) % n], out[k], out[(k + 1) % n] )) return null;
		}
		var res = new Polygon( out );
		for (v in res) if (!Building.pointInPolygon( v, p )) return null;
		return res;
	}

	static function segmentsCross( a:Point, b:Point, c:Point, d:Point ):Bool {
		inline function orient( p:Point, q:Point, r:Point ) return (q.x - p.x) * (r.y - p.y) - (q.y - p.y) * (r.x - p.x);
		var o1 = orient( a, b, c ), o2 = orient( a, b, d ), o3 = orient( c, d, a ), o4 = orient( c, d, b );
		return o1 * o2 < 0 && o3 * o4 < 0;
	}

	// Drops corners next to edges shorter than thr, cutting convex corners off (so the result
	// stays inside the block), until no edge is that short
	public static function dropShortEdges( p:Polygon, thr:Float ):Polygon {
		var pts = [for (v in p) v];
		var sign = p.square > 0 ? 1.0 : -1.0;
		inline function turn( i:Int ):Float {
			var n = pts.length;
			var a = pts[(i + n - 1) % n], v = pts[i], c = pts[(i + 1) % n];
			return ((v.x - a.x) * (c.y - v.y) - (v.y - a.y) * (c.x - v.x)) * sign;
		}
		var guard = 0;
		while (pts.length > 3 && guard++ < 64) {
			var n = pts.length;
			var best = -1, bestLen = thr;
			for (i in 0...n) {
				var l = Point.distance( pts[i], pts[(i + 1) % n] );
				if (l < bestLen) { bestLen = l; best = i; }
			}
			if (best == -1) break;
			var i0 = best, i1 = (best + 1) % n;
			var c0 = turn( i0 ) > 0, c1 = turn( i1 ) > 0;
			if (c0 && (!c1 || Point.distance( pts[(i0 + n - 1) % n], pts[i0] ) < Point.distance( pts[i1], pts[(i1 + 1) % n] )))
				pts.splice( i0, 1 );
			else if (c1)
				pts.splice( i1, 1 );
			else break;
		}
		return new Polygon( pts );
	}

	// Fills a block with rings of lots that follow its outline and turn its corners, like a
	// medieval block: houses on every frontage with L-shaped houses on the corners, a second
	// ring behind them in deep blocks, and a yard left in the middle. Lot sides run square to
	// the street. The gap between neighbouring houses is the usual one.
	public static function fillBlockRings( sub:Polygon, baseSize:Float, emptyProb:Float, maxRings:Int, ?model:Model, ?avoidBounds:Array<Polygon> ):Null<Array<Polygon>> {
		var placed:Array<Polygon> = [];
		var front = dropShortEdges( sub, baseSize * 0.6 );
		var rings = 0;

		function tryPlace( house:Polygon, minComp:Float ):Bool {
			inline function no( r:String ) { #if debug_rings trace( 'WHY ' + r ); #end return false; }
			if (Math.abs( house.square ) < 1.0 || house.compactness < minComp) return no( 'shape' );
			var shortest = Math.POSITIVE_INFINITY;
			house.forEdge( function( a, b ) shortest = Math.min( shortest, Point.distance( a, b ) ) );
			if (shortest < 0.45) return no( 'short' );
			if (!polyClearsTowers( model, house )) return no( 'tower' );
			if (!polyClearsRiver( model, house )) return no( 'river' );
			if (avoidBounds != null)
				for (ab in avoidBounds) if (polysOverlap( house, ab, 0.25 )) return no( 'hero' );
			for (o in placed) if (Point.distance( o.centroid, house.centroid ) < baseSize * 4 && polysOverlap( house, o, 0.1 )) return no( 'overlap' );
			#if debug_rings trace( 'WHY ok' ); #end
			placed.push( house );
			return true;
		}

		while (rings < maxRings && front != null && front.length >= 3) {
			var depth = baseSize * (0.95 + Random.float() * 0.2);
			var back:Polygon = null;
			while (back == null && depth >= baseSize * 0.6) {
				back = offsetRing( front, depth );
				if (back == null) depth *= 0.8;
			}
			if (back == null) break;

			var n = front.length;
			var us = [for (i in 0...n) { var e = front[(i + 1) % n].subtract( front[i] ); e.normalize( 1.0 ); e; }];
			var ls = [for (i in 0...n) Point.distance( front[i], front[(i + 1) % n] )];
			// Inward normal of each edge
			var ns = [for (i in 0...n) { var d = back[i].subtract( front[i] ); var nn = new Point( -us[i].y, us[i].x ); if (nn.x * d.x + nn.y * d.y < 0) nn = new Point( us[i].y, -us[i].x ); nn; }];
			// Where the back line of edge i starts and ends, measured along edge i
			var tLo = [for (i in 0...n) Math.max( 0.0, back[i].subtract( front[i] ).dot( us[i] ) )];
			var tHi = [for (i in 0...n) Math.min( ls[i], back[(i + 1) % n].subtract( front[i] ).dot( us[i] ) )];

			// L-shaped corner houses: wing along the previous edge (wIn) and along this edge (wOut)
			var cornerIn = [for (i in 0...n) 0.0];
			var cornerOut = [for (i in 0...n) 0.0];
			for (i in 0...n) {
				var j = (i + n - 1) % n;
				var cosT = us[j].x * us[i].x + us[j].y * us[i].y;
				if (cosT > 0.82 || cosT < -0.5) continue;
				var A = front[i], A2 = back[i];
				var needIn = A.subtract( A2 ).dot( us[j] ), needOut = A2.subtract( A ).dot( us[i] );
				if (needIn < 0 || needOut < 0) continue;
				var wIn = Math.max( needIn + 0.6, baseSize * (0.75 + Random.float() * 0.4) );
				var wOut = Math.max( needOut + 0.6, baseSize * (0.75 + Random.float() * 0.4) );
				if (wIn > ls[j] * 0.45 || wOut > ls[i] * 0.45) continue;
				var e0 = A.subtract( us[j].scale( wIn ) ), f0 = e0.add( ns[j].scale( depth ) );
				var e1 = A.add( us[i].scale( wOut ) ), f1 = e1.add( ns[i].scale( depth ) );
				var corner = new Polygon( [
					e0.add( ns[j].scale( 0.14 ) ), A.add( ns[j].scale( 0.14 ) ).add( ns[i].scale( 0.14 ) ), e1.add( ns[i].scale( 0.14 ) ),
					f1, A2, f0
				] );
				if (!Random.bool( emptyProb ) && tryPlace( corner, 0.3 )) {
					cornerIn[i] = wIn;
					cornerOut[i] = wOut;
				}
			}

			for (i in 0...n) {
				var A = front[i];
				var cornerHere = cornerOut[i] > 0, cornerNext = cornerIn[(i + 1) % n] > 0;
				var tStart = cornerHere ? cornerOut[i] : tLo[i];
				var tEnd = cornerNext ? ls[i] - cornerIn[(i + 1) % n] : tHi[i];
				var span = tEnd - tStart;
				if (span < baseSize * 0.55) continue;

				// Lot widths, stretched so they fill the whole frontage
				var widths:Array<Float> = [];
				var gaps:Array<Float> = [];
				var used = 0.0;
				while (true) {
					var roll = Random.float();
					var w = roll < 0.2 ? baseSize * (1.5 + Random.float() * 0.6) :
						(roll > 0.8 ? baseSize * (0.6 + Random.float() * 0.2) : baseSize * (0.85 + Random.float() * 0.5));
					var g = 0.28 + Random.float() * 0.35;
					if (used + g + w > span) break;
					widths.push( w );
					gaps.push( g );
					used += g + w;
				}
				if (widths.length == 0) {
					widths.push( span - 0.6 );
					gaps.push( 0.3 );
					used = span - 0.3;
				}
				var lead = cornerHere ? gaps[0] : gaps[0] * 0.5;
				var endGap = cornerNext ? 0.28 + Random.float() * 0.35 : 0.15;
				var innerGaps = 0.0;
				for (k in 1...gaps.length) innerGaps += gaps[k];
				var wSum = 0.0;
				for (w in widths) wSum += w;
				var stretch = (span - lead - innerGaps - endGap) / wSum;
				if (stretch <= 0.3) continue;

				var t = tStart + lead;
				for (k in 0...widths.length) {
					if (k > 0) t += gaps[k];
					var t0 = t;
					t += widths[k] * stretch;
					if (Random.bool( emptyProb )) continue;
					var f = depth * (0.68 + Random.float() * 0.32);
					var p0 = A.add( us[i].scale( t0 ) ), p1 = A.add( us[i].scale( t ) );
					var house = new Polygon( [
						p0.add( ns[i].scale( 0.14 ) ), p1.add( ns[i].scale( 0.14 ) ),
						p1.add( ns[i].scale( f ) ), p0.add( ns[i].scale( f ) )
					] );
					tryPlace( house, 0.3 );
				}
			}
			rings++;

			// The next ring starts behind a narrow back yard
			var next = offsetRing( back, 0.35 + Random.float() * 0.3 );
			if (next != null) next = dropShortEdges( next, baseSize * 0.6 );
			front = next;
			if (next == null || Math.abs( next.square ) < baseSize * baseSize * 3.0)
				break;
		}
		if (rings == 0) return null;

		// A sizeable yard left in the middle sometimes gets an outbuilding
		if (front != null && Math.abs( front.square ) > baseSize * baseSize * 2.2 && Random.bool( 0.45 )) {
			var shed = fitRectInPoly( front, longestEdgeAngle( front ), baseSize * 1.2, baseSize * 0.9, 1.2, 1.0, null, model );
			if (shed != null) tryPlace( shed, 0.3 );
		}
		return placed;
	}

	public static function createStreetBuildings( p:Polygon, minSq:Float, gridChaos:Float, sizeChaos:Float, emptyProb:Float=0.04, alleyWidth:Float=ALLEY, ?model:Model, ?avoidBounds:Array<Polygon>, ?blocksOut:Array<Polygon>, maxRings:Int=2 ):Array<Polygon> {
		var blockArea = Math.abs( p.square );
		if (blockArea < 3.0 || p.length < 3)
			return [];

		var subBlocks = blockArea > minSq * 10.0 ?
			createAlleys( p, minSq * 7.5, gridChaos * 0.65, sizeChaos, 0.0, true, alleyWidth ) :
			[p];

		var result:Array<Polygon> = [];
		var baseSize = Math.max( 1.8, Math.min( 4.6, Math.sqrt( minSq ) * 0.72 ) );

		function overlapsAny( placed:Array<Polygon>, rect:Polygon ):Bool {
			var rc = rect.centroid;
			for (other in placed) {
				if (Point.distance( rc, other.centroid ) > baseSize * 4.5)
					continue;
				if (polysOverlap( rect, other, 0.25 ))
					return true;
			}
			if (avoidBounds != null) {
				for (ab in avoidBounds) {
					if (polysOverlap( rect, ab, 0.25 ))
						return true;
				}
			}
			return false;
		}

		for (sub in subBlocks) {
			if (Math.abs( sub.square ) < 3.5 || sub.length < 3) continue;
			if (blocksOut != null) blocksOut.push( sub );
			var ringLots = fillBlockRings( sub, baseSize, emptyProb, maxRings, model, avoidBounds );
			#if debug_rings
			trace( 'RING ' + (ringLots == null ? 'null' : '' + ringLots.length) + ' area=' + Std.int( Math.abs( sub.square ) ) + ' n=' + sub.length + ' base=' + Std.int( baseSize * 10 ) );
			#end
			if (ringLots != null && ringLots.length > 0) {
				for (h in ringLots) result.push( h );
				continue;
			}
			var subCenter = sub.centroid;
			var placed:Array<Polygon> = [];

			sub.forEdge( function( v0:Point, v1:Point ) {
				var edgeVec = v1.subtract( v0 );
				var edgeLen = edgeVec.length;
				if (edgeLen < baseSize * 0.75) return;

				var u = edgeVec.clone();
				u.normalize( 1.0 );
				var angle = Math.atan2( u.y, u.x );
				var n = new Point( -u.y, u.x );
				var mid = new Point( (v0.x + v1.x) * 0.5, (v0.y + v1.y) * 0.5 );
				if ((subCenter.x - mid.x) * n.x + (subCenter.y - mid.y) * n.y < 0)
					n = new Point( -n.x, -n.y );

				var cursor = 0.3;
				while (cursor + baseSize * 0.55 <= edgeLen - 0.3) {
					var avail = edgeLen - 0.25 - cursor;
					var w:Float;
					var d:Float;
					var tierRoll = Random.float();
					if (tierRoll < 0.22 && avail >= baseSize * 1.85) {
						// Large anchor hall (triggers L/U/T/courtyard/annex/octagon footprints)
						w = baseSize * (1.8 + Random.float() * 0.6);
						d = baseSize * (1.1 + Random.float() * 0.35);
					} else if (tierRoll > 0.78) {
						// Small cottage
						w = baseSize * (0.55 + Random.float() * 0.22);
						d = baseSize * (0.52 + Random.float() * 0.18);
					} else {
						// Medium townhouse
						w = baseSize * (0.85 + Random.float() * (0.55 + sizeChaos * 0.3));
						d = baseSize * (0.62 + Random.float() * 0.35);
					}

					if (cursor + w > edgeLen - 0.25)
						w = edgeLen - 0.25 - cursor;

					if (w >= baseSize * 0.50) {
						var didPlace = false;
						var usedW = w;
						if (Random.bool( emptyProb )) {
							didPlace = true;
						} else {
							var pos = v0.add( u.scale( cursor + w * 0.5 ) ).add( n.scale( d * 0.5 + 0.14 ) );
							var house = Polygon.rect( w, d );
							house.rotate( angle );
							house.offset( pos );
							if (rectFitsPoly( sub, house ) && polyClearsTowers( model, house ) && polyClearsRiver( model, house ) && !overlapsAny( placed, house )) {
								placed.push( house );
								didPlace = true;
							} else {
								// Try a slightly shallower townhouse if the block is narrow
								var d2 = Math.max( 1.1, d * 0.72 );
								var w2 = Math.max( 1.3, w * 0.85 );
								var pos2 = v0.add( u.scale( cursor + w2 * 0.5 ) ).add( n.scale( d2 * 0.5 + 0.14 ) );
								var house2 = Polygon.rect( w2, d2 );
								house2.rotate( angle );
								house2.offset( pos2 );
								if (rectFitsPoly( sub, house2 ) && polyClearsTowers( model, house2 ) && polyClearsRiver( model, house2 ) && !overlapsAny( placed, house2 )) {
									placed.push( house2 );
									didPlace = true;
									usedW = w2;
								} else {
									// Compact cottage fallback for tight corners
									var d3 = Math.max( 1.0, Math.min( d * 0.52, baseSize * 0.58 ) );
									var w3 = Math.max( 1.2, Math.min( w * 0.72, baseSize * 0.75 ) );
									var pos3 = v0.add( u.scale( cursor + w3 * 0.5 ) ).add( n.scale( d3 * 0.5 + 0.14 ) );
									var house3 = Polygon.rect( w3, d3 );
									house3.rotate( angle );
									house3.offset( pos3 );
									if (rectFitsPoly( sub, house3 ) && polyClearsTowers( model, house3 ) && polyClearsRiver( model, house3 ) && !overlapsAny( placed, house3 )) {
										placed.push( house3 );
										didPlace = true;
										usedW = w3;
									}
								}
							}
						}
						if (didPlace)
							cursor += usedW + 0.28 + Random.float() * 0.35;
						else
							cursor += Math.max( 0.6, baseSize * 0.35 );
					} else {
						break;
					}
				}
			} );

			// If a compact sub-block couldn't fit perimeter houses, fit a clean centered rect inside it
			if (placed.length == 0 && Math.abs( sub.square ) >= 5.0 && !Random.bool( emptyProb )) {
				var fallback = fitRectInPoly( sub, longestEdgeAngle( sub ), baseSize * 1.4, baseSize * 1.0, 1.3, 1.0, null, model );
				if (fallback != null && !overlapsAny( placed, fallback ))
					placed.push( fallback );
			}

			for (h in placed)
				result.push( h );
		}

		// Clean rectangular fallback if the block was too irregular for perimeter placement
		if (result.length == 0 && !Random.bool( emptyProb )) {
			var fallback = fitRectInPoly( p, longestEdgeAngle( p ), baseSize * 1.6, baseSize * 1.15, 1.2, 1.0, null, model );
			if (fallback != null && !overlapsAny( result, fallback ))
				result.push( fallback );
		}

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
