package com.watabou.towngenerator;

import openfl.display.Sprite;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;

import com.watabou.coogee.Scene;

import com.watabou.towngenerator.building.Model;
import com.watabou.towngenerator.mapping.CityMap;
import com.watabou.towngenerator.ui.Button;
import com.watabou.towngenerator.ui.CitySizeButton;
import com.watabou.towngenerator.ui.Tooltip;

class TownScene extends Scene {

	private var buttons	: Sprite;
	private var title	: Sprite;
	private var map		: CityMap;

	public function new() {
		super();

		map = new CityMap( Model.instance );
		addChild( map );

		title = new Sprite();
		title.mouseEnabled = false;
		title.mouseChildren = false;
		title.scaleX = title.scaleY = 0.42;
		if (Model.instance.name != null) {
			var cityName = Model.instance.name.toUpperCase();
			var fmtMain = new TextFormat( "Georgia, Times New Roman, serif", 16, CityMap.palette.dark, true );
			var fmtHalo = new TextFormat( "Georgia, Times New Roman, serif", 16, CityMap.palette.paper, true );
			for (ho in [[-1, 0], [1, 0], [0, -1], [0, 1]]) {
				var htf = new TextField();
				htf.autoSize = TextFieldAutoSize.LEFT;
				htf.selectable = false;
				htf.defaultTextFormat = fmtHalo;
				htf.text = cityName;
				htf.x = ho[0];
				htf.y = ho[1];
				title.addChild( htf );
			}
			var tf = new TextField();
			tf.autoSize = TextFieldAutoSize.LEFT;
			tf.selectable = false;
			tf.defaultTextFormat = fmtMain;
			tf.text = cityName;
			title.addChild( tf );
		}
		addChild( title );

		addChild( new Tooltip() );

		buttons = new Sprite();
		addChild( buttons );

		var smallTown = new CitySizeButton( "Small Town", 6, 10 );
		var largeTown = new CitySizeButton( "Large Town", 10, 15 );
		var smallCity = new CitySizeButton( "Small City", 15, 24 );
		var largeCity = new CitySizeButton( "Large City", 24, 40 );
		var labelsBtn = new Button( "Labels" );
		labelsBtn.click.add( function() {
			var vis = map.toggleLabels();
			title.visible = vis;
		} );

		var pos = 0.0;
		for (btn in [smallTown, largeTown, smallCity, largeCity, labelsBtn]) {
			btn.y = pos;
			pos += btn.height + 1;
			buttons.addChild( btn );
		}
	}

	private var scale(get,set) : Float;
	private inline function get_scale():Float
		return map.scaleX;
	private function set_scale( value:Float ):Float
		return (map.scaleX = map.scaleY = value);

	override public function layout():Void {
		map.x = rWidth / 2;
		map.y = rHeight / 2;

		var scaleX = rWidth / Model.instance.cityRadius;
		var scaleY = rHeight / Model.instance.cityRadius;
		var scMin = Math.min( scaleX, scaleY );
		var scMax = Math.max( scaleX, scaleY );
		scale = (scMax / scMin > 2 ? scMax / 2 : scMin) * 0.5;

		buttons.x = rWidth - buttons.width - 1;
		buttons.y = 1;

		title.x = 6;
		title.y = 4;
	}
}
