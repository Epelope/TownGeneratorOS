package com.watabou.towngenerator.building;

import openfl.errors.Error;
import openfl.geom.Point;

import com.watabou.geom.GeomUtils;
import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

using com.watabou.utils.ArrayExtender;
using com.watabou.utils.PointExtender;

class CurtainWall {

	public var shape	: Polygon;
	public var segments	: Array<Bool>;
	public var gates	: Array<Point>;
	public var towers	: Array<Point>;
	// The pair of towers flanking each gate (either may be missing where there's no room)
	public var gatehouses	: Map<Point, Array<Null<Point>>>;
	public var gatehouseR	: Float = 0;

	private var real	: Bool;
	private var patches	: Array<Patch>;

	public function new( real:Bool, model:Model, patches:Array<Patch>, reserved:Array<Point> ) {
		this.real = true;
		this.patches = patches;

		if (patches.length == 1)
			shape = patches[0].shape
		else {
			shape = Model.findCircumference( patches );

			if (real) {
				var smoothFactor = Math.min( 1, 40 / patches.length );
				shape.set( [for (v in shape)
					reserved.contains( v ) ? v : model.dryMove( v, shape.smoothVertex( v, smoothFactor ) )
				] );
			}
		}

		segments = [for (v in shape) true];

		buildGates( real, model, reserved );
	}

	private function buildGates( real:Bool, model:Model, reserved:Array<Point> ):Void {
		gates = [];

		// Entrances are vertices of the walls with more than 1 adjacent inner ward
		// so that a street could connect it to the city center
		var entrances:Array<Point> = if (patches.length > 1)
			shape.filter( function( v )
				return (!reserved.contains( v ) && patches.count(
					function( p:Patch ) return p.shape.contains( v )
				) > 1) )
		else
			shape.filter( function( v ) return !reserved.contains( v ) );

		if (entrances.length == 0)
			throw new Error( "Bad walled area shape!" );

		var landEntrances = entrances.filter( function( v )
			return !model.patchByVertex( v ).some( function( p:Patch ) return p.withinWater ) );
		if (landEntrances.length > 0)
			entrances = landEntrances;

		do {
			var index = Random.int( 0, entrances.length );
			var gate = entrances[index];
			gates.push( gate );

			if (real) {
				var outerWards = model.patchByVertex( gate ).filter( function( w:Patch ):Bool return !patches.contains( w ) && !w.withinWater );
				if (outerWards.length == 1) {
					// If there is no road leading from the walled patches,
					// we should make one by splitting an outer ward
					var outer:Patch = outerWards[0];
					if (outer.shape.length > 3) {
						var wall = shape.next( gate ).subtract( shape.prev( gate ) );
						var out = new Point( wall.y, -wall.x );

						var farthest = outer.shape.max( function( v:Point )
							if (shape.contains( v ) || reserved.contains( v ) || !model.chordInside( outer.shape, gate, v ))
								return Math.NEGATIVE_INFINITY;
							else {
								var dir = v.subtract( gate );
								return dir.dot( out ) / dir.length;
							}
						);
						// No straight cut stays on this ward's land (a curved shore in the way): leave it whole
						var canSplit = !shape.contains( farthest ) && !reserved.contains( farthest ) && model.chordInside( outer.shape, gate, farthest );

						var newPatches = !canSplit ? [] : [for (half in outer.shape.split( gate, farthest )) new Patch( half )];
						for (np in newPatches) {
							np.withinCity = outer.withinCity;
							np.withinWalls = outer.withinWalls;
							np.isCore = outer.isCore;
						}
						if (canSplit) {
							model.patches.replace( outer, newPatches );
							if (model.inner.contains( outer ))
								model.inner.replace( outer, newPatches );
						}
					}
				}
			}

			// Removing neighbouring entrances to ensure
			// that no gates are too close
			if (index == 0) {
				entrances.splice( 0, 2 );
				entrances.pop();
			} else if (index == entrances.length - 1) {
				entrances.splice( index - 1, 2 );
				entrances.shift();
			} else
				entrances.splice( index - 1, 3 );

		} while (entrances.length >= 3);

		if (gates.length == 0)
			throw new Error( "Bad walled area shape!" );

		// Smooth further sections of the wall with gates
		if (real)
			for (gate in gates)
				gate.set( model.dryMove( gate, shape.smoothVertex( gate ) ) );
	}

	// Towers at the corners and along long stretches. A tower never stands in a gate (this wall's or
	// another's on the same line), in a street, out in the water, or on top of another tower
	// (taken: towers already standing, such as a castle's where its wall runs along the town wall).
	// The bank towers of river gates are drawn with the river gate, so they count as taken here.
	public function buildTowers( model:Model, maxSpan:Float, rCorner:Float, rMid:Float, ?taken:Array<{p:Point, r:Float}> ) {
		towers = [];
		if (!real) return;
		var placed:Array<{p:Point, r:Float}> = taken != null ? taken.copy() : [];
		if (model.waterGates != null)
			for (wg in model.waterGates) {
				var rw = Model.TOWER_R * (wg.wall == model.innerWall ? 0.78 : 1.0) * 1.05;
				if (wg.towerA) placed.push( {p: wg.a, r: rw} );
				if (wg.towerB) placed.push( {p: wg.b, r: rw} );
			}
		var allGates = model.gates != null ? model.gates : gates;
		// this wall's gatehouse towers stand first
		var kind = this == model.innerWall ? "inner" : (this == model.wall ? "outer" : "castle");
		var rg = TownAudit.gatehouseR( kind );
		gatehouseR = rg;
		gatehouses = new Map();
		for (g in gates) {
			var pair = TownAudit.gatehouseTowers( model, this, g, rg, placed );
			gatehouses.set( g, pair );
			for (q in pair) if (q != null) placed.push( {p: q, r: rg} );
		}

		function fits( t:Point, r:Float ):Bool {
			for (q in placed)
				if (Point.distance( q.p, t ) < (q.r + r) * 0.9) return false;
			if (TownAudit.inWater( model, t, r * 0.5 )) return false;
			if (model.arteries != null)
				for (a in model.arteries) for (k in 0...a.length - 1)
					if (TownAudit.segPointDist( a[k], a[k + 1], t ) < r + TownAudit.ROAD_HALF) return false;
			return true;
		}

		var len = shape.length;
		var shore = model.waterVerts;
		var sinceLast = Math.POSITIVE_INFINITY;
		for (i in 0...len) {
			var t = shape[i];
			if (i > 0) sinceLast += Point.distance( shape[i - 1], t );
			if (allGates.contains( t ) || !(segments[(i + len - 1) % len] || segments[i]))
				continue;
			// Points that only trace a shore or river bank get towers by spacing, not one each
			var onShore = shore != null && shore.exists( t ) &&
				shore.exists( shape[(i + len - 1) % len] ) && shore.exists( shape[(i + 1) % len] );
			if (onShore && sinceLast < maxSpan * 0.75)
				continue;
			if (!fits( t, rCorner ))
				continue;
			towers.push( t );
			placed.push( {p: t, r: rCorner} );
			sinceLast = 0;
		}

		// Flanking towers along long straight stretches
		for (i in 0...len) {
			if (!segments[i]) continue;
			var v0 = shape[i];
			var v1 = shape[(i + 1) % len];
			var segLen = Point.distance( v0, v1 );
			if (segLen > maxSpan) {
				var nMid = Math.floor( segLen / maxSpan );
				for (k in 1...(nMid + 1)) {
					var pt = GeomUtils.interpolate( v0, v1, k / (nMid + 1) );
					var nearGate = false;
					for (g in allGates)
						if (Point.distance( pt, g ) < 4.5) {
							nearGate = true;
							break;
						}
					if (!nearGate && fits( pt, rMid )) {
						towers.push( pt );
						placed.push( {p: pt, r: rMid} );
					}
				}
			}
		}
	}

	// Towers of this wall with their drawn radii, to keep other towers off them
	public function towerDiscs( rCorner:Float, rMid:Float ):Array<{p:Point, r:Float}> {
		var ds = [for (t in towers) {p: t, r: shape.contains( t ) ? rCorner : rMid}];
		if (gatehouses != null) for (pair in gatehouses) for (q in pair) if (q != null) ds.push( {p: q, r: gatehouseR} );
		return ds;
	}

	public function getRadius():Float {
		var radius = 0.0;
		for (v in shape)
			radius = Math.max( radius, v.length );
		return radius;
	}

	public function bordersBy( p:Patch, v0:Point, v1:Point ):Bool {
		var index = patches.contains( p ) ?
			shape.findEdge( v0, v1 ) :
			shape.findEdge( v1, v0 );
		if (index != -1 && segments[index])
			return true;

		return false;
	}

	public function borders( p:Patch ):Bool {
		var withinWalls = patches.contains( p );
		var length = shape.length;

		for (i in 0...length) if (segments[i]) {
			var v0 = shape[i];
			var v1 = shape[(i + 1) % length];
			var index = withinWalls ?
				p.shape.findEdge( v0, v1 ) :
				p.shape.findEdge( v1, v0 );
			if (index != -1)
				return true;
		}

		return false;
	}
}
