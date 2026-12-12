package com.watabou.towngenerator.building;

import openfl.geom.Point;

import com.watabou.geom.Polygon;
import com.watabou.geom.Segment;
import com.watabou.utils.Random;

using com.watabou.utils.PointExtender;

enum HeroPartRole {
	RoofStone;
	RoofSlate;
	RoofTerracotta;
	RoofTimber;
	RoofCanvas;
	Water;
	Garden;
	Yard;
	DarkFeature;
}

typedef HeroPart = {
	var shape		: Polygon;
	var role		: HeroPartRole;
	var strokeWidth	: Float;
	var isStepped	: Bool;
	var hasRidge	: Bool;
}

typedef HeroSpec = {
	var name	: String;
	var w		: Float;
	var h		: Float;
	var builder	: Point->Point->Point->Float->Float->Array<HeroPart>->Array<Segment>->Void;
}

class HeroStructure {

	public var name		: String;
	public var bounds	: Polygon;
	public var parts	: Array<HeroPart>;
	public var lines	: Array<Segment>;

	public function new( name:String, bounds:Polygon ) {
		this.name	= name;
		this.bounds	= bounds;
		this.parts	= [];
		this.lines	= [];
	}

	private static function makeRect( c:Point, u:Point, n:Point, du:Float, dn:Float, w:Float, h:Float, rot:Float=0.0 ):Polygon {
		var r = Polygon.rect( Math.max( 0.35, w ), Math.max( 0.35, h ) );
		r.rotate( Math.atan2( u.y, u.x ) + rot );
		r.offset( c.add( u.scale( du ) ).add( n.scale( dn ) ) );
		return r;
	}

	private static function makePoly( c:Point, u:Point, n:Point, du:Float, dn:Float, sides:Int, rad:Float, rot:Float=0.0 ):Polygon {
		var p = Polygon.regular( sides, Math.max( 0.3, rad ) );
		p.rotate( Math.atan2( u.y, u.x ) + rot );
		p.offset( c.add( u.scale( du ) ).add( n.scale( dn ) ) );
		return p;
	}

	private static function addPart( parts:Array<HeroPart>, shape:Polygon, role:HeroPartRole, stroke:Float=1.0, stepped:Bool=false, ridge:Bool=false ):Void {
		parts.push( {
			shape: shape,
			role: role,
			strokeWidth: stroke,
			isStepped: stepped,
			hasRidge: ridge
		} );
	}

	private static function addLine( lines:Array<Segment>, c:Point, u:Point, n:Point, u0:Float, n0:Float, u1:Float, n1:Float ):Void {
		lines.push( new Segment(
			c.add( u.scale( u0 ) ).add( n.scale( n0 ) ),
			c.add( u.scale( u1 ) ).add( n.scale( n1 ) )
		) );
	}

	// Reusable architectural motifs
	private static function buildCourtHall( c:Point, u:Point, n:Point, w:Float, h:Float, parts:Array<HeroPart>, role:HeroPartRole, ?centerRole:HeroPartRole ):Void {
		var d = Math.min( w, h ) * 0.25;
		addPart( parts, makeRect( c, u, n, 0, h * 0.5 - d * 0.5, w, d ), role, 1.0, false, true );
		addPart( parts, makeRect( c, u, n, 0, -h * 0.5 + d * 0.5, w, d ), role, 1.0, false, true );
		addPart( parts, makeRect( c, u, n, -w * 0.5 + d * 0.5, 0, d, h - d * 1.6 ), role, 1.0, false, true );
		addPart( parts, makeRect( c, u, n, w * 0.5 - d * 0.5, 0, d, h - d * 1.6 ), role, 1.0, false, true );
		if (centerRole != null)
			addPart( parts, makePoly( c, u, n, 0, 0, 12, Math.min( w, h ) * 0.14 ), centerRole, 0.8 );
	}

	private static function buildLHall( c:Point, u:Point, n:Point, w:Float, h:Float, parts:Array<HeroPart>, role:HeroPartRole, stepped:Bool=false ):Void {
		addPart( parts, makeRect( c, u, n, 0, -h * 0.22, w, h * 0.48 ), role, 1.0, stepped, true );
		addPart( parts, makeRect( c, u, n, -w * 0.26, h * 0.14, w * 0.44, h * 0.64 ), role, 1.0, stepped, true );
	}

	private static function buildUHall( c:Point, u:Point, n:Point, w:Float, h:Float, parts:Array<HeroPart>, role:HeroPartRole ):Void {
		var d = Math.min( w, h ) * 0.28;
		addPart( parts, makeRect( c, u, n, 0, -h * 0.5 + d * 0.5, w, d ), role, 1.0, false, true );
		addPart( parts, makeRect( c, u, n, -w * 0.5 + d * 0.5, 0, d, h * 0.92 ), role, 1.0, false, true );
		addPart( parts, makeRect( c, u, n, w * 0.5 - d * 0.5, 0, d, h * 0.92 ), role, 1.0, false, true );
	}

	private static function buildCruciform( c:Point, u:Point, n:Point, w:Float, h:Float, parts:Array<HeroPart>, role:HeroPartRole ):Void {
		addPart( parts, makeRect( c, u, n, 0, 0, w * 0.92, h * 0.36 ), role, 1.1, true, true );
		addPart( parts, makeRect( c, u, n, w * 0.12, 0, w * 0.30, h * 0.92 ), role, 1.1, true, true );
		addPart( parts, makePoly( c, u, n, w * 0.12, 0, 8, Math.min( w, h ) * 0.22, Math.PI / 8 ), role, 1.1 );
	}

	private static function buildHerbGrid( c:Point, u:Point, n:Point, w:Float, h:Float, parts:Array<HeroPart>, role:HeroPartRole, centerWater:Bool=false ):Void {
		var bw = w * 0.36;
		var bh = h * 0.36;
		for (su in [-0.24, 0.24])
			for (sn in [-0.24, 0.24])
				addPart( parts, makeRect( c, u, n, w * su, h * sn, bw, bh ), role, 0.7 );
		if (centerWater)
			addPart( parts, makePoly( c, u, n, 0, 0, 12, Math.min( w, h ) * 0.12 ), Water, 0.8 );
	}

	// What a landmark must stand beside to make sense: "sea", "river", "water" (either), or null
	public static function siteNeeds( name:String ):Null<String> {
		return switch (name) {
			case "Port Lighthouse" | "Harbor Chain-Tower" | "Shipyard Drydock" | "Great Harbor Crane" | "Smugglers' Boathouse": "sea";
			case "Waterwheel Fulling Mill" | "Watermill House": "river";
			case "Sewer Sluice Gatehouse" | "Smugglers' Washhouse" | "Fish Smokehouse": "water";
			default: null;
		};
	}

	public static function getPool( districtKey:String ):Array<HeroSpec> {
		return switch (districtKey) {
			case "CraftsmenWard": [
				{ name: "Grand Guildhall", w: 6.2, h: 4.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.82,h*0.72), RoofSlate, 1.2, true, true);
					addPart(p, makeRect(c,u,n,0,-h*0.32,w*0.42,h*0.24), Yard, 0.8);
				}},
				{ name: "Master Forge", w: 5.4, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					buildLHall(c,u,n,w,h,p,RoofTimber);
					addPart(p, makePoly(c,u,n,w*0.24,h*0.2,8,Math.min(w,h)*0.18), DarkFeature, 0.9);
				}},
				{ name: "Bell Foundry", w: 5.5, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.18,0,w*0.52,h*0.78), RoofTerracotta, 1.0, false, true);
					addPart(p, makePoly(c,u,n,w*0.25,0,12,Math.min(w,h)*0.30), DarkFeature, 1.0);
				}},
				{ name: "Glassworks", w: 5.6, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.18,0,w*0.52,h*0.76), RoofTerracotta, 1.0, false, true);
					addPart(p, makePoly(c,u,n,w*0.26,-h*0.20,12,Math.min(w,h)*0.18), DarkFeature, 0.9);
					addPart(p, makePoly(c,u,n,w*0.26,h*0.20,12,Math.min(w,h)*0.18), DarkFeature, 0.9);
				}},
				{ name: "Alchemist Lab", w: 5.2, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,-w*0.22,0,8,Math.min(w,h)*0.34,Math.PI/8), RoofSlate, 1.1, true);
					buildHerbGrid(c.add(u.scale(w*0.22)), u, n, w*0.44, h*0.75, p, Garden, false);
				}},
				{ name: "Clockmaker's Tower", w: 4.8, h: 3.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.15,0,w*0.58,h*0.72), RoofSlate, 1.0, false, true);
					addPart(p, makeRect(c,u,n,w*0.24,0,h*0.52,h*0.52), RoofStone, 1.3, true);
				}},
				{ name: "Rope-Walk", w: 8.6, h: 2.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.95,h*0.56), RoofTimber, 1.0, false, true);
				}},
				{ name: "Lumber Mill", w: 5.8, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.20,0,w*0.48,h*0.74), RoofTimber, 1.0, false, true);
					addPart(p, makeRect(c,u,n,w*0.22,0,w*0.36,h*0.74), Yard, 0.7);
					for (k in [-0.22, 0.0, 0.22])
						addLine(l, c, u, n, w*0.08, h*k, w*0.36, h*k);
				}},
				{ name: "Potters' Kilns", w: 5.8, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,-h*0.20,w*0.86,h*0.42), RoofTerracotta, 1.0, false, true);
					for (kx in [-0.26, 0.0, 0.26])
						addPart(p, makePoly(c,u,n,w*kx,h*0.22,12,Math.min(w,h)*0.17), DarkFeature, 0.9);
				}},
				{ name: "Runesmith's Vault", w: 4.2, h: 3.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.82,h*0.78), DarkFeature, 1.5, true);
				}}
			];

			case "MerchantWard": [
				{ name: "Merchant Exchange", w: 6.4, h: 5.2, builder: function(c,u,n,w,h,p,l) {
					buildCourtHall(c,u,n,w,h,p,RoofSlate,Water);
				}},
				{ name: "Cloth Hall", w: 7.4, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.92,h*0.82), RoofTerracotta, 1.2, true, true);
				}},
				{ name: "Golden Griffin Inn", w: 6.2, h: 4.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.92,h*0.88), Yard, 0.7);
					buildUHall(c,u,n,w*0.92,h*0.88,p,RoofTimber);
					addPart(p, makePoly(c,u,n,0,h*0.18,12,Math.min(w,h)*0.14), Garden, 0.7);
				}},
				{ name: "Thieves' Fence", w: 5.0, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,w*0.12,h*0.12,w*0.58,h*0.58), Yard, 0.8);
					buildLHall(c,u,n,w*0.9,h*0.9,p,DarkFeature);
				}},
				{ name: "Goldsmiths' Vault", w: 5.2, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.76,h*0.72), RoofSlate, 1.5, true);
					for (su in [-0.36, 0.36]) for (sn in [-0.34, 0.34])
						addPart(p, makePoly(c,u,n,w*su,h*sn,8,Math.min(w,h)*0.15), DarkFeature, 1.0);
				}},
				{ name: "Spice Bazaar", w: 6.0, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,-h*0.18,w*0.86,h*0.44), RoofTerracotta, 1.0, false, true);
					for (kx in [-0.28, 0.0, 0.28])
						addPart(p, makeRect(c,u,n,w*kx,h*0.24,w*0.20,h*0.22), RoofCanvas, 0.8);
				}},
				{ name: "Vintners' Cellar", w: 6.2, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,-h*0.22,w*0.86,h*0.42), RoofTimber, 1.0, false, true);
					for (row in [0.14, 0.34])
						addLine(l, c, u, n, -w*0.38, h*row, w*0.38, h*row);
				}},
				{ name: "Cartographer's Guild", w: 5.4, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,-w*0.18,0,8,Math.min(w,h)*0.34,Math.PI/8), RoofSlate, 1.1, true);
					addPart(p, makeRect(c,u,n,w*0.20,0,w*0.42,h*0.56), RoofStone, 1.0, false, true);
				}},
				{ name: "Caravan Yard", w: 6.4, h: 4.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.92,h*0.88), Yard, 0.8);
					buildLHall(c,u,n,w*0.88,h*0.84,p,RoofTimber);
					for (wx in [0.1, 0.28])
						addPart(p, makeRect(c,u,n,w*wx,h*0.18,0.8,0.45), RoofCanvas, 0.7);
				}},
				{ name: "Counting House", w: 5.0, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.84,h*0.76), RoofSlate, 1.3, true, true);
				}}
			];

			case "PatriciateWard": [
				{ name: "Ducal Town Palace", w: 6.8, h: 5.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.92,h*0.88), Yard, 0.8);
					buildUHall(c,u,n,w*0.92,h*0.88,p,RoofSlate);
					addPart(p, makePoly(c,u,n,0,h*0.16,12,Math.min(w,h)*0.14), Water, 0.8);
				}},
				{ name: "Turreted Manor", w: 5.8, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.78,h*0.72), RoofStone, 1.2, true, true);
					for (su in [-0.36, 0.36]) for (sn in [-0.32, 0.32])
						addPart(p, makePoly(c,u,n,w*su,h*sn,12,Math.min(w,h)*0.15), RoofSlate, 0.9);
				}},
				{ name: "Hedge Maze Estate", w: 6.4, h: 5.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.24,0,w*0.36,h*0.78), RoofTerracotta, 1.0, false, true);
					addPart(p, makeRect(c,u,n,w*0.20,0,w*0.44,h*0.78), Garden, 0.8);
					for (k in [-0.2, 0.0, 0.2])
						addLine(l, c, u, n, w*0.04, h*k, w*0.36, h*k);
				}},
				{ name: "Reflecting Pool & Gardens", w: 6.0, h: 5.0, builder: function(c,u,n,w,h,p,l) {
					buildHerbGrid(c,u,n,w*0.9,h*0.9,p,Garden,false);
					addPart(p, makeRect(c,u,n,0,0,w*0.28,h*0.62), Water, 0.9);
				}},
				{ name: "Glass Conservatory", w: 5.4, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.65,h*0.58), Water, 1.0);
					for (su in [-0.35, 0.35]) for (sn in [-0.32, 0.32])
						addPart(p, makePoly(c,u,n,w*su,h*sn,12,Math.min(w,h)*0.15), Garden, 0.7);
				}},
				{ name: "Grand Stables & Falconry Mews", w: 6.2, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.18,0,w*0.54,h*0.66), RoofTimber, 1.0, false, true);
					addPart(p, makePoly(c,u,n,w*0.26,0,12,Math.min(w,h)*0.26), RoofTerracotta, 1.0);
				}},
				{ name: "Duelist's Court", w: 5.6, h: 4.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.84), Yard, 1.0);
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.30), RoofCanvas, 0.9);
				}},
				{ name: "Family Chapel", w: 5.2, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					buildCruciform(c,u,n,w,h,p,RoofStone);
				}},
				{ name: "Clock-Tower Villa", w: 5.4, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.14,0,w*0.62,h*0.72), RoofTerracotta, 1.0, false, true);
					addPart(p, makePoly(c,u,n,w*0.24,0,8,Math.min(w,h)*0.26,Math.PI/8), RoofSlate, 1.2, true);
				}},
				{ name: "Masquerade Pavilion", w: 5.2, h: 4.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.34,Math.PI/8), RoofCanvas, 1.0);
					for (su in [-0.34, 0.34]) for (sn in [-0.34, 0.34])
						addPart(p, makePoly(c,u,n,w*su,h*sn,12,Math.min(w,h)*0.14), Garden, 0.7);
				}}
			];

			case "AdministrationWard": [
				{ name: "Town Hall", w: 6.4, h: 5.0, builder: function(c,u,n,w,h,p,l) {
					buildCourtHall(c,u,n,w,h,p,RoofSlate);
					addPart(p, makePoly(c,u,n,0,-h*0.36,8,Math.min(w,h)*0.20,Math.PI/8), RoofStone, 1.2, true);
				}},
				{ name: "Gallows & Pillory Square", w: 5.2, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.84), Yard, 0.8);
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.26), RoofStone, 1.0, true);
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.08), DarkFeature, 0.8);
				}},
				{ name: "City Gaol & Dungeon", w: 5.8, h: 4.8, builder: function(c,u,n,w,h,p,l) {
					buildCourtHall(c,u,n,w,h,p,DarkFeature);
				}},
				{ name: "Royal Mint & Treasury", w: 5.4, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.84,h*0.78), DarkFeature, 1.5, true);
				}},
				{ name: "Courthouse", w: 6.0, h: 4.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,-h*0.20,w*0.88,h*0.44), RoofSlate, 1.1, true, true);
					addPart(p, makeRect(c,u,n,0,h*0.16,w*0.38,h*0.56), RoofSlate, 1.1, true, true);
				}},
				{ name: "Council Rotunda", w: 5.2, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.38,Math.PI/8), RoofSlate, 1.2, true);
					addPart(p, makeRect(c,u,n,-w*0.32,0,w*0.26,h*0.42), RoofStone, 1.0);
				}},
				{ name: "Civic Archive", w: 6.2, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.10,0,w*0.74,h*0.74), RoofSlate, 1.1, true, true);
					addPart(p, makeRect(c,u,n,w*0.32,0,h*0.56,h*0.56), DarkFeature, 1.2);
				}},
				{ name: "Tax & Census Hall", w: 5.8, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					buildLHall(c,u,n,w,h,p,RoofSlate,true);
				}},
				{ name: "Bailiff & Executioner's House", w: 4.8, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.84), Yard, 0.8);
					addPart(p, makeRect(c,u,n,-w*0.16,0,w*0.48,h*0.58), DarkFeature, 1.1, false, true);
				}},
				{ name: "Charter Monument", w: 4.2, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.36,Math.PI/8), RoofStone, 1.1, true);
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.16), DarkFeature, 0.9);
				}}
			];

			case "Market": [
				{ name: "Grand Market Hall", w: 5.8, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.78), RoofTerracotta, 1.1, true, true);
				}},
				{ name: "Livestock Auction Ring", w: 4.8, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.84), Yard, 0.9);
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.30), RoofTimber, 0.9);
				}},
				{ name: "Monumental Fountain", w: 3.8, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.40), RoofStone, 1.0);
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.28), Water, 0.8);
				}},
				{ name: "Pillory & Bounty Stage", w: 3.6, h: 3.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.75,h*0.75), RoofTimber, 1.0, true);
					addPart(p, makePoly(c,u,n,0,0,8,0.35), DarkFeature, 0.8);
				}},
				{ name: "Festival Pavilion", w: 4.4, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.40), RoofCanvas, 1.0);
					addLine(l,c,u,n,-w*0.35,0,w*0.35,0);
					addLine(l,c,u,n,0,-h*0.35,0,h*0.35);
				}},
				{ name: "Cloth Arcade", w: 6.2, h: 3.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,-h*0.24,w*0.88,h*0.32), RoofCanvas, 0.9, false, true);
					addPart(p, makeRect(c,u,n,0,h*0.24,w*0.88,h*0.32), RoofCanvas, 0.9, false, true);
				}},
				{ name: "Fishmongers' Hall", w: 5.0, h: 3.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.16,0,w*0.54,h*0.72), RoofSlate, 1.0, false, true);
					addPart(p, makeRect(c,u,n,w*0.26,-h*0.18,w*0.22,h*0.28), Water, 0.8);
					addPart(p, makeRect(c,u,n,w*0.26,h*0.18,w*0.22,h*0.28), Water, 0.8);
				}},
				{ name: "Charter Pillar", w: 3.2, h: 3.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.38,Math.PI/8), RoofStone, 1.0, true);
				}},
				{ name: "Caravan Market", w: 5.2, h: 3.6, builder: function(c,u,n,w,h,p,l) {
					for (cx in [-0.28, 0.0, 0.28]) for (cy in [-0.22, 0.22])
						addPart(p, makeRect(c,u,n,w*cx,h*cy,0.95,0.55), RoofCanvas, 0.7);
				}},
				{ name: "Roofed Well-House", w: 3.2, h: 3.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,12,Math.min(w,h)*0.36), RoofTimber, 1.0);
					addPart(p, makePoly(c,u,n,0,0,12,Math.min(w,h)*0.16), Water, 0.8);
				}}
			];

			case "Slum": [
				{ name: "Thieves' Den Courtyard", w: 5.2, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					buildCourtHall(c,u,n,w,h,p,DarkFeature);
				}},
				{ name: "Underground Fighting Pit", w: 4.2, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.40), DarkFeature, 1.2);
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.22), Yard, 0.8);
				}},
				{ name: "Smugglers' Washhouse", w: 5.0, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.18,0,w*0.50,h*0.72), DarkFeature, 1.0, false, true);
					addPart(p, makeRect(c,u,n,w*0.24,0,w*0.28,h*0.64), Water, 0.9);
				}},
				{ name: "Black-Market Fence", w: 4.6, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.84), Yard, 0.8);
					buildLHall(c,u,n,w*0.86,h*0.82,p,DarkFeature);
				}},
				{ name: "Scavenger's Yard", w: 4.8, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.84), Yard, 0.9);
					addPart(p, makeRect(c,u,n,-w*0.22,-h*0.18,1.1,0.9), RoofTimber, 0.8);
					addPart(p, makeRect(c,u,n,w*0.20,h*0.18,1.2,0.8), RoofTimber, 0.8);
				}},
				{ name: "Seedy Alley Tavern", w: 4.8, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					buildLHall(c,u,n,w,h,p,RoofTimber);
					addPart(p, makePoly(c,u,n,w*0.22,h*0.20,8,0.45), DarkFeature, 0.7);
				}},
				{ name: "Communal Bakehouse", w: 4.4, h: 3.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.16,0,w*0.52,h*0.70), DarkFeature, 1.0, false, true);
					addPart(p, makePoly(c,u,n,w*0.24,0,12,Math.min(w,h)*0.28), RoofTerracotta, 1.0);
				}},
				{ name: "Plague & Alms House", w: 5.8, h: 3.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.84), Yard, 0.8);
					addPart(p, makeRect(c,u,n,0,0,w*0.78,h*0.46), RoofSlate, 1.0, false, true);
				}},
				{ name: "Fortune-Teller's Tent", w: 3.4, h: 3.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.40), RoofCanvas, 1.0);
				}},
				{ name: "Shanty Shrine & Well", w: 3.4, h: 3.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.34), RoofStone, 0.9, true);
					addPart(p, makePoly(c,u,n,0,0,12,Math.min(w,h)*0.15), DarkFeature, 0.8);
				}}
			];

			case "MilitaryWard": [
				{ name: "Great Arsenal", w: 7.4, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.90,h*0.82), RoofSlate, 1.3, true, true);
				}},
				{ name: "Jousting Lists", w: 8.6, h: 3.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.92,h*0.82), Yard, 0.9);
					addLine(l,c,u,n,-w*0.38,0,w*0.38,0);
					addPart(p, makeRect(c,u,n,-w*0.38,0,0.7,h*0.5), RoofCanvas, 0.7);
					addPart(p, makeRect(c,u,n,w*0.38,0,0.7,h*0.5), RoofCanvas, 0.7);
				}},
				{ name: "Archery Range", w: 7.8, h: 3.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.92,h*0.82), Garden, 0.8);
					for (ny in [-0.24, 0.0, 0.24])
						addPart(p, makePoly(c,u,n,w*0.36,h*ny,12,0.35), RoofCanvas, 0.8);
				}},
				{ name: "Siege-Engine Yard", w: 6.2, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.90,h*0.84), Yard, 0.8);
					addPart(p, makeRect(c,u,n,-w*0.22,0,w*0.38,h*0.72), RoofTimber, 1.0, false, true);
					addLine(l,c,u,n,w*0.12,-h*0.2,w*0.32,h*0.2);
					addLine(l,c,u,n,w*0.12,h*0.2,w*0.32,-h*0.2);
				}},
				{ name: "Captain's Keep", w: 5.0, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.72,h*0.72), RoofStone, 1.4, true);
					for (su in [-0.34, 0.34]) for (sn in [-0.34, 0.34])
						addPart(p, makePoly(c,u,n,w*su,h*sn,8,Math.min(w,h)*0.16), DarkFeature, 1.0);
				}},
				{ name: "Cavalry Stables", w: 6.8, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.90,h*0.84), Yard, 0.8);
					addPart(p, makeRect(c,u,n,0,-h*0.28,w*0.82,h*0.28), RoofTimber, 1.0, false, true);
					addPart(p, makeRect(c,u,n,0,h*0.28,w*0.82,h*0.28), RoofTimber, 1.0, false, true);
				}},
				{ name: "Mercenary Command Tent", w: 4.6, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.40), RoofCanvas, 1.1);
					addLine(l,c,u,n,-w*0.32,0,w*0.32,0);
				}},
				{ name: "Powder Magazine Tower", w: 4.0, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.40,Math.PI/8), DarkFeature, 1.4, true);
				}},
				{ name: "Signal Beacon Tower", w: 3.8, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.38), RoofStone, 1.2);
					addPart(p, makePoly(c,u,n,0,0,12,Math.min(w,h)*0.16), DarkFeature, 0.8);
				}},
				{ name: "Garrison Infirmary", w: 6.2, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,-h*0.16,w*0.86,h*0.48), RoofSlate, 1.0, false, true);
					addPart(p, makeRect(c,u,n,0,h*0.24,w*0.76,h*0.24), Garden, 0.7);
				}}
			];

			case "HarborWard": [
				{ name: "Port Lighthouse", w: 4.2, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.42), RoofStone, 1.3);
					addPart(p, makePoly(c,u,n,0,0,12,Math.min(w,h)*0.18), RoofCanvas, 0.9);
				}},
				{ name: "Great Harbor Crane", w: 4.8, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,-w*0.18,0,8,Math.min(w,h)*0.34,Math.PI/8), RoofTimber, 1.1);
					addLine(l,c,u,n,-w*0.18,0,w*0.45,h*0.15);
				}},
				{ name: "Shipyard Drydock", w: 7.0, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.92,h*0.82), Water, 1.0);
					addPart(p, makeRect(c,u,n,0,0,w*0.74,h*0.44), RoofTimber, 1.0, false, true);
				}},
				{ name: "Customs House", w: 5.8, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					buildCourtHall(c,u,n,w,h,p,RoofSlate);
				}},
				{ name: "Sailors' Tavern", w: 5.2, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					buildLHall(c,u,n,w,h,p,RoofTimber);
				}},
				{ name: "Harbor Chain-Tower", w: 4.2, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.42), DarkFeature, 1.4, true);
				}},
				{ name: "Smugglers' Boathouse", w: 5.2, h: 3.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.15,0,w*0.58,h*0.74), DarkFeature, 1.0, false, true);
					addPart(p, makeRect(c,u,n,w*0.24,0,w*0.26,h*0.70), Water, 0.8);
				}},
				{ name: "Rope & Sail Loft", w: 8.2, h: 2.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.94,h*0.64), RoofCanvas, 1.0, false, true);
				}},
				{ name: "Fish Smokehouse", w: 5.0, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.15,0,w*0.56,h*0.72), DarkFeature, 1.0, false, true);
					addPart(p, makePoly(c,u,n,w*0.24,-h*0.18,12,0.45), RoofStone, 0.9);
					addPart(p, makePoly(c,u,n,w*0.24,h*0.18,12,0.45), RoofStone, 0.9);
				}},
				{ name: "Admiralty Office", w: 5.4, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.80,h*0.74), RoofSlate, 1.2, true, true);
					addPart(p, makePoly(c,u,n,w*0.36,h*0.32,8,0.55), RoofStone, 1.0);
				}}
			];

			case "TanneryWard": [
				{ name: "Dyeworks Vat-Hall", w: 5.8, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,-h*0.22,w*0.86,h*0.40), RoofTimber, 1.0, false, true);
					for (cx in [-0.28, 0.0, 0.28]) for (cy in [0.12, 0.34])
						addPart(p, makeRect(c,u,n,w*cx,h*cy,0.95,0.65), Water, 0.8);
				}},
				{ name: "Waterwheel Fulling Mill", w: 5.4, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.12,0,w*0.64,h*0.74), RoofTimber, 1.1, false, true);
					addPart(p, makeRect(c,u,n,w*0.30,0,0.7,h*0.60), Water, 0.9);
				}},
				{ name: "Drying Tower", w: 4.8, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.16,0,w*0.54,h*0.70), RoofTimber, 1.0, false, true);
					addPart(p, makeRect(c,u,n,w*0.24,0,h*0.54,h*0.54), RoofSlate, 1.2, true);
				}},
				{ name: "Furrier's Hide Barn", w: 5.8, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,-h*0.16,w*0.84,h*0.50), RoofTimber, 1.0, false, true);
					for (kx in [-0.28, 0.0, 0.28])
						addLine(l,c,u,n,w*kx,h*0.16,w*kx,h*0.38);
				}},
				{ name: "Lime-Pits Yard", w: 5.2, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.84), Yard, 0.9);
					addPart(p, makePoly(c,u,n,-w*0.20,0,12,Math.min(w,h)*0.24), Water, 0.9);
					addPart(p, makePoly(c,u,n,w*0.20,0,12,Math.min(w,h)*0.24), Water, 0.9);
				}},
				{ name: "Slaughterhouse", w: 5.6, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.84,h*0.72), DarkFeature, 1.1, false, true);
				}},
				{ name: "Charcoal Kiln Mounds", w: 5.4, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.22,0,w*0.40,h*0.64), RoofTimber, 1.0, false, true);
					for (ky in [-0.20, 0.20])
						addPart(p, makePoly(c,u,n,w*0.22,h*ky,12,Math.min(w,h)*0.20), DarkFeature, 1.0);
				}},
				{ name: "Glue & Tallow House", w: 4.8, h: 3.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.16,0,w*0.54,h*0.70), DarkFeature, 1.0, false, true);
					addPart(p, makePoly(c,u,n,w*0.24,0,12,Math.min(w,h)*0.24), RoofStone, 0.9);
				}},
				{ name: "Parchment Loft", w: 6.4, h: 3.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,-h*0.16,w*0.88,h*0.44), RoofCanvas, 1.0, false, true);
					addPart(p, makeRect(c,u,n,0,h*0.24,w*0.78,h*0.28), Yard, 0.7);
				}},
				{ name: "Sewer Sluice Gatehouse", w: 4.4, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.18,0,w*0.48,h*0.70), RoofStone, 1.1, false, true);
					addPart(p, makeRect(c,u,n,w*0.20,0,w*0.32,h*0.76), Water, 1.1);
				}}
			];

			case "MonasteryWard": [
				{ name: "Abbey Basilica", w: 6.4, h: 5.2, builder: function(c,u,n,w,h,p,l) {
					buildCruciform(c,u,n,w,h,p,RoofSlate);
				}},
				{ name: "Abbey Hospital", w: 7.4, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.12,0,w*0.70,h*0.64), RoofStone, 1.1, true, true);
					addPart(p, makeRect(c,u,n,w*0.32,0,w*0.22,h*0.80), RoofSlate, 1.1, false, true);
				}},
				{ name: "Octagonal Chapter House", w: 4.6, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.42,Math.PI/8), RoofSlate, 1.2, true);
				}},
				{ name: "Reliquary Bell-Tower", w: 3.8, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.76,h*0.76), RoofSlate, 1.4, true);
				}},
				{ name: "Physic Herb Garden", w: 5.2, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					buildHerbGrid(c,u,n,w,h,p,Garden,true);
				}},
				{ name: "Scriptorium & Library", w: 6.4, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.74), RoofSlate, 1.1, true, true);
				}},
				{ name: "Pilgrims' Hospice", w: 5.8, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					buildUHall(c,u,n,w,h,p,RoofTerracotta);
				}},
				{ name: "Round Dovecote", w: 3.6, h: 3.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.40), RoofStone, 1.1);
				}},
				{ name: "Abbot's Manor", w: 5.4, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					buildLHall(c,u,n,w,h,p,RoofTerracotta);
					addPart(p, makePoly(c,u,n,w*0.22,h*0.20,12,Math.min(w,h)*0.16), Garden, 0.7);
				}},
				{ name: "Abbey Fishpond & Orchard", w: 5.8, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.20,0,w*0.44,h*0.72), Water, 0.9);
					for (sn in [-0.24, 0.24])
						addPart(p, makePoly(c,u,n,w*0.24,h*sn,12,Math.min(w,h)*0.16), Garden, 0.7);
				}}
			];

			case "GranaryWard": [
				{ name: "Great Grain Hall", w: 7.4, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.92,h*0.82), RoofTimber, 1.3, true, true);
				}},
				{ name: "Windmill Tower", w: 4.6, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.30,Math.PI/8), RoofStone, 1.2);
					addLine(l,c,u,n,-w*0.45,-h*0.45,w*0.45,h*0.45);
					addLine(l,c,u,n,-w*0.45,h*0.45,w*0.45,-h*0.45);
				}},
				{ name: "Watermill House", w: 5.4, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.12,0,w*0.64,h*0.74), RoofTimber, 1.1, false, true);
					addPart(p, makeRect(c,u,n,w*0.30,0,0.7,h*0.60), Water, 0.9);
				}},
				{ name: "Malt-Kiln & Brewery", w: 5.6, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.16,0,w*0.56,h*0.74), RoofTimber, 1.0, false, true);
					addPart(p, makePoly(c,u,n,w*0.25,0,12,Math.min(w,h)*0.28), RoofTerracotta, 1.0);
				}},
				{ name: "Civic Bakehouse", w: 5.8, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.18,0,w*0.52,h*0.76), RoofTerracotta, 1.0, false, true);
					addPart(p, makePoly(c,u,n,w*0.24,-h*0.20,12,Math.min(w,h)*0.18), DarkFeature, 0.9);
					addPart(p, makePoly(c,u,n,w*0.24,h*0.20,12,Math.min(w,h)*0.18), DarkFeature, 0.9);
				}},
				{ name: "Tithe Barn", w: 7.0, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.90,h*0.76), RoofTimber, 1.2, true, true);
				}},
				{ name: "Salt Vault", w: 4.6, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.80,h*0.78), RoofSlate, 1.5, true);
				}},
				{ name: "Cooperage", w: 5.4, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.18,0,w*0.50,h*0.72), RoofTimber, 1.0, false, true);
					for (sn in [-0.22, 0.0, 0.22])
						addPart(p, makePoly(c,u,n,w*0.22,h*sn,10,0.40), RoofStone, 0.7);
				}},
				{ name: "Horse-Mill Rotunda", w: 4.8, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,-w*0.12,0,16,Math.min(w,h)*0.36), RoofTimber, 1.1);
					addPart(p, makeRect(c,u,n,w*0.26,0,w*0.30,h*0.48), RoofStone, 1.0);
				}},
				{ name: "Siege-Ration Bunker", w: 5.4, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.84,h*0.78), DarkFeature, 1.4, true);
				}}
			];

			case "UniversityWard": [
				{ name: "Astronomical Observatory", w: 4.6, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.40), RoofSlate, 1.2, true);
					addPart(p, makePoly(c,u,n,0,0,12,Math.min(w,h)*0.18), RoofStone, 0.9);
				}},
				{ name: "Grand Lecture Rotunda", w: 5.2, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.38,Math.PI/8), RoofSlate, 1.2, true);
					addPart(p, makeRect(c,u,n,-w*0.32,0,w*0.26,h*0.42), RoofStone, 1.0);
				}},
				{ name: "Chained Arcane Library", w: 6.4, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.08,0,w*0.76,h*0.74), RoofSlate, 1.2, true, true);
					addPart(p, makePoly(c,u,n,w*0.32,0,12,Math.min(w,h)*0.22), DarkFeature, 1.0);
				}},
				{ name: "Scholars' College Quad", w: 6.2, h: 5.0, builder: function(c,u,n,w,h,p,l) {
					buildCourtHall(c,u,n,w,h,p,RoofSlate,Water);
				}},
				{ name: "Alchemical Herb Garden", w: 5.2, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					buildHerbGrid(c,u,n,w,h,p,Garden,true);
				}},
				{ name: "Clock & Bell Tower", w: 3.8, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.76,h*0.76), RoofSlate, 1.4, true);
				}},
				{ name: "Printing House", w: 5.2, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.84), Yard, 0.8);
					buildLHall(c,u,n,w*0.86,h*0.82,p,RoofTimber);
				}},
				{ name: "Disputation Amphitheater", w: 5.2, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.40), RoofSlate, 1.2);
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.20), Yard, 0.8);
				}},
				{ name: "Scholars' Chapel", w: 5.0, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					buildCruciform(c,u,n,w,h,p,RoofSlate);
				}},
				{ name: "Provost's Villa", w: 5.4, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.14,0,w*0.58,h*0.72), RoofTerracotta, 1.1, false, true);
					addPart(p, makePoly(c,u,n,w*0.26,-h*0.18,12,Math.min(w,h)*0.16), Garden, 0.7);
					addPart(p, makePoly(c,u,n,w*0.26,h*0.18,12,Math.min(w,h)*0.16), Garden, 0.7);
				}}
			];

			case "GateWard": [
				{ name: "Crossroads Coaching Inn", w: 5.8, h: 4.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.90,h*0.86), Yard, 0.7);
					buildUHall(c,u,n,w*0.90,h*0.86,p,RoofTimber);
				}},
				{ name: "Toll-House", w: 4.0, h: 3.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.80,h*0.76), RoofSlate, 1.2, true, true);
				}},
				{ name: "Farrier & Blacksmith", w: 5.0, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,-w*0.16,0,w*0.54,h*0.72), DarkFeature, 1.0, false, true);
					addPart(p, makePoly(c,u,n,w*0.24,0,12,Math.min(w,h)*0.24), Yard, 0.9);
				}},
				{ name: "Caravan Stockyard", w: 5.6, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.90,h*0.84), Yard, 0.9);
					addPart(p, makeRect(c,u,n,-w*0.22,0,w*0.36,h*0.70), RoofTimber, 1.0, false, true);
				}},
				{ name: "Quarantine Watch-Post", w: 5.2, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.84), Yard, 0.9);
					addPart(p, makeRect(c,u,n,0,0,w*0.64,h*0.46), RoofSlate, 1.1, false, true);
				}},
				{ name: "Wheelwright's Yard", w: 5.0, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.82), Yard, 0.8);
					buildLHall(c,u,n,w*0.86,h*0.80,p,RoofTimber);
				}},
				{ name: "Pilgrim Hostel", w: 6.0, h: 3.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.72), RoofTerracotta, 1.0, false, true);
				}},
				{ name: "Wayside Shrine", w: 3.4, h: 3.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.36,Math.PI/8), RoofStone, 1.0, true);
				}},
				{ name: "Pack-Mule Stables", w: 6.2, h: 3.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.90,h*0.70), RoofTimber, 1.0, false, true);
				}},
				{ name: "Watch-Tower Annex", w: 3.8, h: 3.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.76,h*0.76), RoofSlate, 1.3, true);
				}}
			];

			case "Park": [
				{ name: "Hedge Maze", w: 5.4, h: 5.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.88), Garden, 0.9);
					for (k in [-0.26, 0.0, 0.26]) {
						addLine(l,c,u,n,-w*0.32,h*k,w*0.32,h*k);
						addLine(l,c,u,n,w*k,-h*0.32,w*k,h*0.32);
					}
				}},
				{ name: "Ornamental Lake & Island Gazebo", w: 5.8, h: 4.8, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.42), Water, 0.9);
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.16), RoofStone, 0.9);
				}},
				{ name: "Sacred World-Tree", w: 4.2, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.40), RoofStone, 1.0);
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.34), Garden, 1.0);
				}},
				{ name: "Archery & Festival Green", w: 6.2, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,-w*0.24,0,8,Math.min(w,h)*0.24), RoofCanvas, 0.9);
					for (ny in [-0.22, 0.0, 0.22])
						addPart(p, makePoly(c,u,n,w*0.32,h*ny,12,0.34), RoofTerracotta, 0.8);
				}},
				{ name: "Sunken Rose Garden", w: 5.2, h: 4.8, builder: function(c,u,n,w,h,p,l) {
					buildHerbGrid(c,u,n,w,h,p,Garden,true);
				}},
				{ name: "Botanical Conservatory", w: 5.0, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.66,h*0.60), Water, 1.0);
					for (su in [-0.36, 0.36]) for (sn in [-0.34, 0.34])
						addPart(p, makePoly(c,u,n,w*su,h*sn,12,Math.min(w,h)*0.14), Garden, 0.7);
				}},
				{ name: "Triumphal Arch / Obelisk", w: 4.0, h: 3.6, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.36,Math.PI/8), RoofStone, 1.2, true);
				}},
				{ name: "Swan-Pond & Footbridge", w: 5.6, h: 4.4, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,16,Math.min(w,h)*0.40), Water, 0.9);
					addPart(p, makeRect(c,u,n,0,0,w*0.86,0.75), RoofTimber, 0.9);
				}},
				{ name: "Falconry Mews", w: 5.0, h: 4.0, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makeRect(c,u,n,0,0,w*0.88,h*0.82), Yard, 0.8);
					addPart(p, makePoly(c,u,n,-w*0.18,0,8,Math.min(w,h)*0.26), RoofTimber, 1.0);
				}},
				{ name: "Memorial Statue Plaza", w: 4.2, h: 4.2, builder: function(c,u,n,w,h,p,l) {
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.40), Yard, 0.9);
					addPart(p, makePoly(c,u,n,0,0,8,Math.min(w,h)*0.16), RoofStone, 1.0, true);
				}}
			];

			default: [];
		};
	}

	public static function buildFromSpec( spec:HeroSpec, bounds:Polygon ):HeroStructure {
		var hs = new HeroStructure( spec.name, bounds );
		var c = bounds.centroid;
		var v0 = bounds[0];
		var v1 = bounds[1];
		var v2 = bounds[2];
		var u = v1.subtract( v0 );
		var w = u.length;
		if (w > 0.001) u.normalize( 1.0 ) else u = new Point( 1, 0 );
		var n = v2.subtract( v1 );
		var h = n.length;
		if (h > 0.001) n.normalize( 1.0 ) else n = new Point( -u.y, u.x );

		spec.builder( c, u, n, w, h, hs.parts, hs.lines );
		return hs;
	}
}
