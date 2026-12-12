package com.watabou.towngenerator.wards;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.utils.Random;

import com.watabou.towngenerator.building.Patch;
import com.watabou.towngenerator.building.Model;
using com.watabou.utils.ArrayExtender;

using com.watabou.utils.PointExtender;

class Cathedral extends Ward {

	// A great cathedral: twin west towers, buttressed nave, apse with radiating chapels,
	// crossing tower, chapter house and a cloister
	public var grand : Bool = false;
	// The cloister's open garth, drawn as lawn
	public var garth : Null<Polygon>;
	// The cathedral close: the lawn the great church stands in
	public var close : Null<Polygon>;
	// Roof lines of the grand church: ridges, hips of the apse and tower spires
	public var ridges : Array<{a:Point, b:Point}> = [];
	public var spires : Array<Polygon> = [];
	public var rose : Null<Point>;
	public var roseR : Float = 0;

	override public function createGeometry() {
		var block = getCityBlock();
		geometry = [];
		if (block == null || block.length < 3 || Math.abs( block.square ) < 4.0)
			return;

		var angle = Ward.longestEdgeAngle( block );
		if (model.plaza != null) {
			patch.shape.forEdge( function( p0:Point, p1:Point ) {
				if (model.plaza.shape.findEdge( p1, p0 ) != -1) {
					angle = Math.atan2( p1.y - p0.y, p1.x - p0.x ) + Math.PI * 0.5;
				}
			} );
		}

		var u = new Point( Math.cos( angle ), Math.sin( angle ) );
		var n = new Point( -u.y, u.x );

		grand = false;
		garth = null;
		close = null;
		ridges = [];
		spires = [];
		rose = null;
		var wantGrand = model.grandCathedral && !model.patches.some( function( p ) return p.ward != this && Std.isOfType( p.ward, Cathedral ) && cast( p.ward, Cathedral ).grand );
		if (wantGrand && buildGrand( block, angle )) return;

		var nave = Ward.fitRectInPoly( block, angle, 12.5, 4.0, 2.2, 1.4, null, model );
		if (nave == null) return;

		geometry.push( nave );

		var nc = nave.centroid;
		var halfU = 0.0;
		var halfN = 0.0;
		for (v in nave) {
			var rel = v.subtract( nc );
			halfU = Math.max( halfU, Math.abs( rel.dot( u ) ) );
			halfN = Math.max( halfN, Math.abs( rel.dot( n ) ) );
		}

		// Orient nave so the longer axis is u
		if (halfN > halfU) {
			var tmpU = u;
			u = n;
			n = new Point( -tmpU.x, -tmpU.y );
			var tmp = halfU;
			halfU = halfN;
			halfN = tmp;
			angle += Math.PI * 0.5;
		}

		// Perpendicular transept forming a classic Latin cross
		var crossingShift = Random.bool( 0.5 ) ? halfU * 0.22 : -halfU * 0.22;
		var crossCenter = nc.add( u.scale( crossingShift ) );
		var placedTransept = false;

		for (shift in [crossingShift, 0.0]) {
			if (placedTransept) break;
			var cc = nc.add( u.scale( shift ) );
			for (scale in [1.0, 0.85, 0.72, 0.58]) {
				var tW = Math.max( 1.2, halfN * 1.55 * scale );
				var tH = Math.max( 2.4, halfU * 1.45 * scale );
				if (tH <= halfN * 2.25) continue;
				var transept = Polygon.rect( tW, tH );
				transept.rotate( angle );
				transept.offset( cc );
				if (Ward.rectFitsPoly( block, transept ) && Ward.polyClearsRiver( model, transept )) {
					geometry.push( transept );
					crossCenter = cc;
					placedTransept = true;
					break;
				}
			}
		}

		// Crossing dome / rotunda
		var domeR = Math.max( 1.0, Math.min( 2.2, halfN * 1.15 ) );
		var dome = Polygon.regular( 8, domeR );
		dome.offset( crossCenter );
		if (Ward.rectFitsPoly( block, dome ) && Ward.polyClearsRiver( model, dome ))
			geometry.push( dome );
	}

	// The grand cathedral fills a precinct: west front with twin towers and a rose window, an
	// aisled and buttressed nave, transept with a crossing tower, choir, apse ringed by chapels,
	// and a cloister with a chapter house on the south side, all standing in a lawned close.
	private function buildGrand( block:Polygon, angle:Float ):Bool {
		var env:Polygon = null;
		var envAng = angle;
		for (a in [angle, angle + Math.PI / 2]) {
			env = Ward.fitRectInPoly( block, a, 30.0, 17.0, 17.0, 10.0, null, model );
			if (env != null) { envAng = a; break; }
		}
		if (env == null) return false;

		var c = env.centroid;
		var u = new Point( Math.cos( envAng ), Math.sin( envAng ) );
		var n = new Point( -u.y, u.x );
		var L = 0.0, W = 0.0;
		for (v in env) {
			var r = v.subtract( c );
			L = Math.max( L, Math.abs( r.dot( u ) ) * 2 );
			W = Math.max( W, Math.abs( r.dot( n ) ) * 2 );
		}
		if (W > L) {
			var t = u; u = n; n = new Point( -t.x, -t.y );
			var tl = L; L = W; W = tl;
			envAng += Math.PI / 2;
		}
		// West front toward the town centre (or the plaza)
		var focus = model.plaza != null ? model.plaza.shape.center : model.center;
		if (focus.subtract( c ).dot( u ) > 0) { u = u.scale( -1 ); n = n.scale( -1 ); }
		// The church on the side nearer the focus, the cloister away from it
		if (focus.subtract( c ).dot( n ) > 0) n = n.scale( -1 );
		// now -u is west, +u east, and the church band (-n side) faces the town

		inline function at( x:Float, y:Float ):Point return c.add( u.scale( x ) ).add( n.scale( y ) );
		function rect( x:Float, y:Float, w:Float, h:Float ):Polygon {
			var r = Polygon.rect( w, h );
			r.rotate( Math.atan2( u.y, u.x ) );
			r.offset( at( x, y ) );
			return r;
		}

		close = env;
		grand = true;

		var cw = W * 0.5;					// church band width (transept length)
		var y0 = -W / 2 + cw / 2;			// church axis
		var nw = cw * 0.5;					// nave width
		var ts = Math.min( nw * 0.62, 3.2 );	// tower size
		var x0 = -L / 2 + 0.6;				// west front
		var apseR = nw / 2;
		var xE = L / 2 - apseR - 0.8;		// east end of the choir
		var xT = x0 + (xE - x0) * 0.62;		// crossing
		var tw = nw * 0.95;					// transept width (along the axis)

		// Nave and choir, west to east
		var nave = rect( (x0 + ts * 0.5 + xT - tw / 2) / 2, y0, (xT - tw / 2) - (x0 + ts * 0.5), nw );
		var choir = rect( (xT + tw / 2 + xE) / 2, y0, xE - (xT + tw / 2), nw * 0.92 );
		var transept = rect( xT, y0, tw, cw );
		// Aisles: lower side roofs along the nave
		var aisleW = nw * 0.28;
		var naveLen = (xT - tw / 2) - (x0 + ts * 0.5);
		var naveX = (x0 + ts * 0.5 + xT - tw / 2) / 2;
		for (side in [-1.0, 1.0])
			geometry.push( rect( naveX, y0 + side * (nw / 2 + aisleW / 2 - 0.05), naveLen, aisleW ) );
		geometry.push( nave );
		geometry.push( choir );
		geometry.push( transept );

		// Apse with radiating chapels
		var apseC = at( xE, y0 );
		var apsePts = [];
		var nA = 9;
		var e0 = Math.atan2( u.y, u.x );
		for (k in 0...nA) {
			var a = e0 - Math.PI / 2 + k / (nA - 1) * Math.PI;
			apsePts.push( apseC.add( new Point( Math.cos( a ) * apseR, Math.sin( a ) * apseR ) ) );
		}
		geometry.push( new Polygon( apsePts ) );
		for (k in 1...nA - 1) ridges.push( {a: apseC, b: apsePts[k]} );
		for (k in 1...4) {
			var a = e0 - Math.PI / 2 + k / 4 * Math.PI;
			var ch = Polygon.regular( 6, apseR * 0.36 );
			ch.offset( apseC.add( new Point( Math.cos( a ) * apseR * 1.08, Math.sin( a ) * apseR * 1.08 ) ) );
			geometry.push( ch );
		}

		// West front: twin towers flanking the portal, rose window between them
		for (side in [-1.0, 1.0]) {
			var t = rect( x0 + ts / 2, y0 + side * (nw / 2 + aisleW - ts / 2 + 0.25), ts, ts );
			geometry.push( t );
			spires.push( t );
		}
		var front = rect( x0 + ts * 0.35, y0, ts * 0.7, nw );
		geometry.push( front );
		rose = at( x0 + ts * 0.35, y0 );
		roseR = nw * 0.26;

		// Crossing tower
		var ct = rect( xT, y0, tw * 0.82, tw * 0.82 );
		geometry.push( ct );
		spires.push( ct );

		// Buttresses along the aisles and choir, and flying arches drawn as their roof lines
		var bays = Std.int( naveLen / 1.6 );
		for (i in 0...bays + 1) {
			var x = x0 + ts * 0.5 + 0.3 + i * (naveLen - 0.6) / Math.max( 1, bays );
			for (side in [-1.0, 1.0])
				geometry.push( rect( x, y0 + side * (nw / 2 + aisleW + 0.35), 0.4, 0.8 ) );
		}
		var choirLen = xE - (xT + tw / 2);
		var cb = Std.int( choirLen / 1.6 );
		for (i in 1...cb + 1) {
			var x = xT + tw / 2 + i * choirLen / (cb + 1);
			for (side in [-1.0, 1.0])
				geometry.push( rect( x, y0 + side * (nw * 0.46 + 0.4), 0.4, 0.8 ) );
		}

		// Roof ridges
		ridges.push( {a: at( x0 + ts * 0.7, y0 ), b: at( xE, y0 )} );
		ridges.push( {a: at( xT, y0 - cw / 2 ), b: at( xT, y0 + cw / 2 )} );
		for (side in [-1.0, 1.0])
			ridges.push( {a: at( x0 + ts, y0 + side * (nw / 2 + aisleW * 0.5) ), b: at( xT - tw / 2, y0 + side * (nw / 2 + aisleW * 0.5) )} );

		// Cloister against the nave's far side, with a chapter house to its east
		var yC0 = y0 + cw / 2 + 0.2;
		var cs = Math.min( W / 2 - yC0 - 0.4, naveLen * 0.95 );
		if (cs > 4.0) {
			var cx = naveX;
			var cy = yC0 + cs / 2 - 0.2;
			var w = Math.max( 0.9, cs * 0.16 );
			var ranges = [
				rect( cx, cy + (cs - w) / 2, cs, w ),
				rect( cx - (cs - w) / 2, cy, w, cs - w * 2 ),
				rect( cx + (cs - w) / 2, cy, w, cs - w * 2 ),
				rect( cx, cy - (cs - w) / 2, cs, w )
			];
			for (r in ranges) geometry.push( r );
			ridges.push( {a: at( cx - cs / 2 + w / 2, cy + (cs - w) / 2 ), b: at( cx + cs / 2 - w / 2, cy + (cs - w) / 2 )} );
			ridges.push( {a: at( cx - cs / 2 + w / 2, cy - (cs - w) / 2 ), b: at( cx + cs / 2 - w / 2, cy - (cs - w) / 2 )} );
			ridges.push( {a: at( cx - (cs - w) / 2, cy - cs / 2 + w / 2 ), b: at( cx - (cs - w) / 2, cy + cs / 2 - w / 2 )} );
			ridges.push( {a: at( cx + (cs - w) / 2, cy - cs / 2 + w / 2 ), b: at( cx + (cs - w) / 2, cy + cs / 2 - w / 2 )} );
			garth = rect( cx, cy, cs - w * 2, cs - w * 2 );
			var chR = Math.min( 2.2, cs * 0.28 );
			var chC = at( cx + cs / 2 + chR + 0.5, cy );
			if (Point.distance( chC, c ) < L / 2 - chR) {
				var chapter = Polygon.regular( 8, chR );
				chapter.rotate( envAng + Math.PI / 8 );
				chapter.offset( chC );
				geometry.push( chapter );
				for (v in chapter) ridges.push( {a: chC, b: v} );
				geometry.push( rect( cx + cs / 2 + 0.25, cy, 0.8, chR * 0.8 ) );
			}
		}
		return true;
	}

	public static function rateLocation( model:Model, patch:Patch ):Float
		// A grand cathedral needs room for its close: the largest site near the centre.
		// Otherwise the main temple should overlook the plaza, or be as close to it as possible.
		return if (model.grandCathedral)
			(patch.shape.distance( model.plaza != null ? model.plaza.shape.center : model.center ) + 25) /
				Math.pow( Math.abs( patch.shape.square ), 1.5 ) / Math.max( 0.3, patch.shape.compactness )
		else if (model.plaza != null && patch.shape.borders( model.plaza.shape ))
			-1/patch.shape.square
		else
			patch.shape.distance( model.plaza != null ? model.plaza.shape.center : model.center ) * patch.shape.square;

	override public inline function getLabel() return "Temple";
}
