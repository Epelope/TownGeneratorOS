package com.watabou.towngenerator;

import openfl.system.Capabilities;

import com.watabou.coogee.Game;
import com.watabou.coogee.BitmapText.BitmapFont;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.mapping.CityMap;

class Main extends Game {

	public static var uiFont	: BitmapFont;

	static inline var MAX_LAYER_PX = 4096;

	public function new () {
		// Each map layer is drawn into one bitmap. OpenFL lets it grow to the graphics card's
		// largest texture (16384 px a side, about 1 GB), and on a big or high-density screen the
		// river, sea and fields asked for more memory than the browser would give and came out
		// black. 4096 a side is sharp at any scale the map is shown at and always allocates.
		@:privateAccess openfl.display.Graphics.maxTextureWidth = MAX_LAYER_PX;
		@:privateAccess openfl.display.Graphics.maxTextureHeight = MAX_LAYER_PX;
		StateManager.pullParams();
		StateManager.pushParams();

		stage.color = CityMap.palette.paper;

		uiFont = BitmapFont.get( "font", CityMap.palette.paper );
		uiFont.letterSpacing = 1;
		uiFont.baseLine = 8;

		new Model(
			StateManager.size,
			StateManager.seed,
			StateManager.citadel,
			StateManager.plaza,
			StateManager.walls,
			StateManager.coast,
			StateManager.river,
			StateManager.innerWall
		);

		super( TownScene );
	}

	override public function getScale( w:Int, h:Int ):Float {
		var s = Std.int( Capabilities.screenDPI / 48 );
		return s < 2 ? 2 : (s > 3 ? 3 : s);
	}
}