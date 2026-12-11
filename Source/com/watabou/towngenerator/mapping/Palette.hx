package com.watabou.towngenerator.mapping;

class Palette {

	public var paper	: Int;
	public var light	: Int;
	public var medium	: Int;
	public var dark		: Int;
	public var water	: Int;
	public var shore	: Int;
	public var bridge	: Int;
	public var foliage	: Int;

	public inline function new( paper, light, medium, dark, water=0x98b4c4, shore=0x6d8491, bridge=0x8c7b6b, foliage=0x7c8f6b ) {
		this.paper	= paper;
		this.light	= light;
		this.medium	= medium;
		this.dark	= dark;
		this.water	= water;
		this.shore	= shore;
		this.bridge	= bridge;
		this.foliage = foliage;
	}

	public static var DEFAULT	= new Palette( 0xccc5b8, 0x99948a, 0x67635c, 0x1a1917, 0x98b4c4, 0x6d8491, 0x8c7b6b );
	public static var BLUEPRINT	= new Palette( 0x455b8d, 0x7383aa, 0xa1abc6, 0xfcfbff, 0x324673, 0xa1abc6, 0xfcfbff );
	public static var BW		= new Palette( 0xffffff, 0xcccccc, 0x888888, 0x000000, 0xd8d8d8, 0x666666, 0x444444 );
	public static var INK		= new Palette( 0xcccac2, 0x9a979b, 0x6c6974, 0x130f26, 0x9aa9b5, 0x586573, 0x6c6974 );
	public static var NIGHT		= new Palette( 0x000000, 0x402306, 0x674b14, 0x99913d, 0x0d1b2a, 0x2b4560, 0x8c6d23 );
	public static var ANCIENT	= new Palette( 0xccc5a3, 0xa69974, 0x806f4d, 0x342414, 0x94a89a, 0x5e6e63, 0x806f4d );
	public static var COLOUR	= new Palette( 0xfff2c8, 0xd6a36e, 0x869a81, 0x4c5950, 0x8ab8c7, 0x5a8594, 0xa87c56 );
	public static var SIMPLE	= new Palette( 0xffffff, 0x000000, 0x000000, 0x000000, 0xcccccc, 0x000000, 0x000000 );
}
