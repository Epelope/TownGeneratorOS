package com.watabou.towngenerator.building;

import openfl.geom.Point;
import com.watabou.geom.Graph;
import com.watabou.towngenerator.wards.Castle;
import com.watabou.towngenerator.wards.Ward;

using com.watabou.utils.ArrayExtender;

class Topology {

	private var model	: Model;

	private var graph	: Graph;

	public var pt2node	: Map<Point, Node>;
	public var node2pt	: Map<Node, Point>;

	private var blocked	: Array<Point>;

	public var inner	: Array<Node>;
	public var outer	: Array<Node>;

	public function new( model:Model ) {
		this.model = model;

		graph = new Graph();
		pt2node = new Map();
		node2pt = new Map();

		inner = [];
		outer = [];

		// Building a list of all blocked points (shore + walls excluding gates)
		blocked = [];
		if (model.citadel != null)
			blocked = blocked.concat( model.citadel.shape );
		if (model.wall != null)
			blocked = blocked.concat( model.wall.shape );
		if (model.innerWall != null) {
			var len = model.innerWall.shape.length;
			for (i in 0...len) {
				var v = model.innerWall.shape[i];
				// Block every vertex the standing wall reaches, its ends included, so streets pass only
				// through gates and the gaps where the wall is gone
				if (model.innerWall.segments[i] || model.innerWall.segments[(i + len - 1) % len])
					blocked.push( v );
			}
		}
		// Gates are the way through. The plaza's corners stay blocked where the square backs onto a
		// wall: a street there would run through the wall (streets end at the square's free corners).
		blocked = blocked.difference( model.gates );
		if (model.center != null)
			blocked.remove( model.center );

		var border = model.border.shape;

		for (p in model.patches) {
			if (p.withinWater) continue;

			var withinCity = p.withinCity;

			var v1 = p.shape.last();
			var n1 = processPoint( v1 );

			for (i in 0...p.shape.length) {
				var v0 = v1; v1 = p.shape[i];
				var n0 = n1; n1 = processPoint( v1 );

				if (n0 != null && !border.contains( v0 ))
					if (withinCity)
						inner.add( n0 )
					else
						outer.add( n0 );
				if (n1 != null && !border.contains( v1 ))
					if (withinCity )
						inner.add( n1 )
					else
						outer.add( n1 );

				// A street never runs along or beside a standing wall: it meets the wall only at a gate,
				// and never cuts across a bend of the river or a corner of the sea (it crosses on bridges)
				if (n0 != null && n1 != null && !n0.links.exists( n1 ) && TownAudit.streetHugsWall( model, v0, v1 ) == null &&
					!model.wetRun( v0, v1 ))
					n0.link( n1, Point.distance( v0, v1 ) );
			}
		}

		// Streets cross the river only where a cell edge spans it; crossing costs extra,
		// so streets share bridges rather than each making its own
		if (model.bridgeLinks != null)
			for (l in model.bridgeLinks) {
				var a = l[0], b = l[1];
				if (!pt2node.exists( a ) || !pt2node.exists( b ) || blocked.contains( a ) || blocked.contains( b ))
					continue;
				// No bridge where a wall crosses the river: the wall would stand on its deck
				if (nearWall( a, b ))
					continue;
				pt2node[a].link( pt2node[b], Point.distance( a, b ) + BRIDGE_COST );
			}
	}

	public inline function isBlocked( v:Point ):Bool
		return blocked.contains( v );

	private static inline var BRIDGE_COST = 4.0;
	// Half the widest bridge deck (a market bridge) and the biggest tower
	private static inline var DECK_HALF = Ward.MAIN_STREET * 1.95 / 2;
	private static inline var TOWER_MAX = Model.TOWER_R * 1.5;

	private function nearWall( a:Point, b:Point ):Bool {
		for (w in [model.wall, model.innerWall, model.citadel != null ? cast( model.citadel.ward, Castle ).wall : null]) {
			if (w == null) continue;
			var len = w.shape.length;
			for (i in 0...len) {
				var p = w.shape[i];
				var standing = w.segments[i] || w.segments[(i + len - 1) % len];
				if (standing && TownAudit.segPointDist( a, b, p ) < TOWER_MAX + DECK_HALF + 0.3) return true;
				if (w.segments[i] && TownAudit.segSegDist( a, b, p, w.shape[(i + 1) % len] ) < TownAudit.WALL_HALF + DECK_HALF + 0.3) return true;
			}
		}
		return false;
	}

	private function processPoint( v:Point ):Node {
		var n:Node;

		if (pt2node.exists( v ))
			n = pt2node[v]
		else {
			pt2node[v] = n = graph.add();
			node2pt[n] = v;
		}

		return blocked.contains( v ) ? null : n;
	}

	public function buildPath( from:Point, to:Point, exclude:Array<Node>=null ):Array<Point> {
		if (!pt2node.exists( from ) || !pt2node.exists( to ))
			return null;
		var path = graph.aStar( pt2node[from], pt2node[to], exclude );
		return path == null ? null : [for (n in path) node2pt[n]];
	}
}
