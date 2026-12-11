package com.watabou.towngenerator.wards;

import com.watabou.towngenerator.building.Patch;
import com.watabou.towngenerator.building.Model;

class CommonWard extends Ward {

	private var minSq		: Float;
	private var gridChaos	: Float;
	private var sizeChaos	: Float;
	private var emptyProb	: Float;

	public function new( model:Model, patch:Patch, minSq:Float, gridChaos:Float, sizeChaos:Float, emptyProb:Float=0.04 ) {
		super( model, patch );

		this.minSq = minSq;
		this.gridChaos = gridChaos;
		this.sizeChaos = sizeChaos;
		this.emptyProb = emptyProb;
	}

	override public function createGeometry() {
		var block = getCityBlock();
		var effMinSq = if (patch.isCore) minSq * 0.65 else if (model.innerWall != null) minSq * 1.15 else minSq;
		var effEmpty = patch.isCore ? emptyProb * 0.5 : emptyProb;
		var effAlley = patch.isCore ? Ward.ALLEY * 0.65 : Ward.ALLEY;
		geometry = Ward.createStreetBuildings( block, effMinSq, gridChaos, sizeChaos, effEmpty, effAlley );

		if (!model.isEnclosed( patch ))
			filterOutskirts();

		if (Std.is( this, PatriciateWard ) || Std.is( this, AdministrationWard )) {
			buildBuildings( 0.32, 0.30, 0.35 );
		} else if (Std.is( this, MerchantWard )) {
			buildBuildings( 0.18, 0.24, 0.32 );
		} else if (Std.is( this, CraftsmenWard ) || Std.is( this, GateWard )) {
			buildBuildings( 0.0, 0.08, 0.18 );
		} else {
			buildBuildings( 0.0, 0.0, 0.0 );
		}
	}
}
