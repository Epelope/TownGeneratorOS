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
		blocks = [];
		var effMinSq = if (patch.isCore) minSq * 0.65 else if (model.innerWall != null) minSq * 1.15 else minSq;
		var effEmpty = patch.isCore ? emptyProb * 0.5 : emptyProb;
		var effAlley = patch.isCore ? Ward.ALLEY * 0.65 : Ward.ALLEY;

		var fullName = Type.getClassName( Type.getClass( this ) );
		var key = fullName.substr( fullName.lastIndexOf( "." ) + 1 );
		var heroBounds = spawnHeroStructures( block, key );

		geometry = Ward.createStreetBuildings( block, effMinSq, gridChaos, sizeChaos, effEmpty, effAlley, model, heroBounds, blocks, 3 );

		if (!model.isEnclosed( patch ))
			filterOutskirts();

		if (Std.is( this, PatriciateWard ) || Std.is( this, AdministrationWard )) {
			buildBuildings( 0.45, 0.45, 0.55 );
		} else if (Std.is( this, MerchantWard )) {
			buildBuildings( 0.28, 0.38, 0.48 );
		} else if (Std.is( this, CraftsmenWard ) || Std.is( this, GateWard )) {
			buildBuildings( 0.08, 0.28, 0.42 );
		} else {
			buildBuildings( 0.0, 0.14, 0.30 );
		}
	}
}
