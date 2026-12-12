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
		var wantGrand = model.grandCathedral && !model.patches.some( function( p ) return p.ward != this && Std.isOfType( p.ward, Cathedral ) && cast( p.ward, Cathedral ).grand );
		var nave = wantGrand ? Ward.fitRectInPoly( block, angle, 17.0, 5.2, 9.0, 3.6, null, model ) : null;
		if (nave != null) grand = true;
		else nave = Ward.fitRectInPoly( block, angle, 12.5, 4.0, 2.2, 1.4, null, model );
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

		if (grand) {
			addGrandParts( block, nc, u, n, halfU, halfN, crossCenter, angle );
			return;
		}

		// Crossing dome / rotunda
		var domeR = Math.max( 1.0, Math.min( 2.2, halfN * 1.15 ) );
		var dome = Polygon.regular( 8, domeR );
		dome.offset( crossCenter );
		if (Ward.rectFitsPoly( block, dome ) && Ward.polyClearsRiver( model, dome ))
			geometry.push( dome );
	}

	private function addGrandParts( block:Polygon, nc:Point, u:Point, n:Point, halfU:Float, halfN:Float, crossCenter:Point, angle:Float ):Void {
		function rect( c:Point, w:Float, h:Float ):Polygon {
			var r = Polygon.rect( w, h );
			r.rotate( angle );
			r.offset( c );
			return r;
		}
		function fits( p:Polygon ):Bool return Ward.rectFitsPoly( block, p ) && Ward.polyClearsRiver( model, p );

		// West end faces the plaza side: whichever end of the nave is nearer the town centre
		var endA = nc.add( u.scale( halfU ) ), endB = nc.subtract( u.scale( halfU ) );
		var westSign = Point.distance( endA, model.center ) < Point.distance( endB, model.center ) ? 1.0 : -1.0;
		var west = u.scale( westSign );
		var east = west.scale( -1 );

		// Twin west towers
		var tS = Math.min( 2.6, halfN * 0.95 );
		for (side in [-1.0, 1.0]) {
			var t = rect( nc.add( west.scale( halfU - tS * 0.35 ) ).add( n.scale( side * (halfN + tS * 0.15) ) ), tS, tS );
			if (fits( t )) geometry.push( t );
		}

		// Apse: half a polygon at the east end, ringed by small chapels
		var apseC = nc.add( east.scale( halfU ) );
		var apseR = halfN * 0.98;
		var apsePts = [];
		var baseAng = Math.atan2( east.y, east.x );
		for (k in 0...9) {
			var a = baseAng - Math.PI / 2 + k / 8 * Math.PI;
			apsePts.push( apseC.add( new Point( Math.cos( a ) * apseR, Math.sin( a ) * apseR ) ) );
		}
		var apse = new Polygon( apsePts );
		if (fits( apse )) {
			geometry.push( apse );
			for (k in 1...4) {
				var a = baseAng - Math.PI / 2 + k / 4 * Math.PI;
				var ch = Polygon.regular( 6, apseR * 0.32 );
				ch.offset( apseC.add( new Point( Math.cos( a ) * apseR * 1.05, Math.sin( a ) * apseR * 1.05 ) ) );
				if (fits( ch )) geometry.push( ch );
			}
		}

		// Buttresses along both sides of the nave
		var bays = Std.int( halfU * 2 / 1.7 );
		for (i in 1...bays) {
			var t = -halfU + i * (halfU * 2 / bays);
			for (side in [-1.0, 1.0]) {
				var b = rect( nc.add( u.scale( t ) ).add( n.scale( side * (halfN + 0.35) ) ), 0.38, 0.75 );
				b.rotate( 0 );
				if (fits( b )) geometry.push( b );
			}
		}

		// Crossing tower
		var ct = rect( crossCenter, halfN * 1.1, halfN * 1.1 );
		if (fits( ct )) geometry.push( ct );

		// Cloister on one side: four ranges around an open garth, with a chapter house beyond
		for (side in [1.0, -1.0]) {
			var cs = Math.min( halfU * 0.9, 7.5 );
			var cc = nc.add( west.scale( halfU * 0.35 ) ).add( n.scale( side * (halfN + 0.6 + cs / 2) ) );
			var outer = rect( cc, cs, cs );
			if (!fits( outer )) continue;
			var w = Math.max( 0.9, cs * 0.17 );
			var ranges = [
				rect( cc.add( n.scale( (cs - w) / 2 ) ), cs, w ),
				rect( cc.subtract( n.scale( (cs - w) / 2 ) ), cs, w ),
				rect( cc.add( u.scale( (cs - w) / 2 ) ), w, cs - w * 2 ),
				rect( cc.subtract( u.scale( (cs - w) / 2 ) ), w, cs - w * 2 )
			];
			// the range against the nave is skipped: the nave closes the square
			for (ri in 0...ranges.length) if (ri != (side > 0 ? 1 : 0)) geometry.push( ranges[ri] );
			garth = rect( cc, cs - w * 2, cs - w * 2 );
			var chC = cc.add( east.scale( cs / 2 + 1.6 ) );
			var chapter = Polygon.regular( 8, 1.5 );
			chapter.offset( chC );
			if (fits( chapter )) geometry.push( chapter );
			break;
		}
	}

	public static function rateLocation( model:Model, patch:Patch ):Float
		// Ideally the main temple should overlook the plaza,
		// otherwise it should be as close to the plaza as possible
		return if (model.plaza != null && patch.shape.borders( model.plaza.shape ))
			-1/patch.shape.square
		else
			patch.shape.distance( model.plaza != null ? model.plaza.shape.center : model.center ) * patch.shape.square;

	override public inline function getLabel() return "Temple";
}
