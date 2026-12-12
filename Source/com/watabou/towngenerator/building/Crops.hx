package com.watabou.towngenerator.building;

import com.watabou.utils.Random;

// How a crop looks from above. The map turns each into its own painted texture.
enum CropLook {
	Grain;		// close parallel drill rows
	Maize;		// wide rows of tall plants
	RowDots;	// rows of round heads (cabbage, lettuce, onion)
	Mound;		// ridged rows of earth with leaves (roots, tubers)
	Pulse;		// short broken rows (peas, beans, lentils)
	Flower;		// rows under a haze of flowers
	Orchard;	// a grid of tree crowns on grass
	Vine;		// staked rows of vines
	Hops;		// tall pole yards with wires
	Meadow;		// mottled grass with tufts
	Fallow;		// rough ploughed earth
	Paddy;		// flooded beds between bunds
	Fibre;		// dense tall stalks (hemp)
	Sprawl;		// big sprawling leaves (squash, melon)
	Berry;		// rows of small bushes
	Wetland;	// reeds and water
}

typedef Crop = {
	id			: String,	// short id used in exports
	name		: String,	// name as in the world's crop table
	look		: CropLook,
	base		: Int,		// ground colour
	main		: Int,		// row, plant or crown colour
	accent		: Int,		// flowers, fruit or highlights
	spacing		: Float		// distance between rows or plants, in town units
}

// Every farm crop and land use of the world's crop table, each with a look of its own
class Crops {

	public static var ALL:Array<Crop> = [
		// Cereals
		{id: "wheat_w",		name: "Winter wheat",					look: Grain,	base: 0xb89a52, main: 0x8f7436, accent: 0xd8bf72, spacing: 0.42},
		{id: "wheat_s",		name: "Spring wheat",					look: Grain,	base: 0xc2a865, main: 0x9a8445, accent: 0xe0cb88, spacing: 0.48},
		{id: "durum",		name: "Durum (hard) wheat",				look: Grain,	base: 0xc79a4a, main: 0x996f2c, accent: 0xe3b866, spacing: 0.38},
		{id: "spelt",		name: "Spelt / emmer (hulled wheat)",	look: Grain,	base: 0xa98a58, main: 0x7f6538, accent: 0xc9ad7c, spacing: 0.55},
		{id: "barley_w",	name: "Winter barley",					look: Grain,	base: 0xc9b674, main: 0xa29150, accent: 0xe4d498, spacing: 0.36},
		{id: "barley_s",	name: "Spring barley",					look: Grain,	base: 0xd1c283, main: 0xab9c5c, accent: 0xeadfa8, spacing: 0.44},
		{id: "rye",			name: "Winter rye",						look: Grain,	base: 0x9c9466, main: 0x77704a, accent: 0xbdb486, spacing: 0.40},
		{id: "oats",		name: "Oats",							look: Grain,	base: 0xb3ad78, main: 0x8c8656, accent: 0xd3cd9a, spacing: 0.52},
		{id: "millet",		name: "Broomcorn millet",				look: Grain,	base: 0xb5935e, main: 0x8a6a3c, accent: 0xd7b57c, spacing: 0.62},
		{id: "foxmillet",	name: "Foxtail millet",					look: Grain,	base: 0xa79f5c, main: 0x7f773a, accent: 0xc9c07c, spacing: 0.66},
		{id: "buckwheat",	name: "Buckwheat",						look: Flower,	base: 0x8f7a5e, main: 0x6f5a42, accent: 0xe8d8d0, spacing: 0.5},
		{id: "maize",		name: "Maize (flint)",					look: Maize,	base: 0x8d8a4e, main: 0x5d6a2e, accent: 0xc9b25a, spacing: 1.05},
		{id: "rice",		name: "Rice (paddy, temperate)",		look: Paddy,	base: 0x6f9c86, main: 0x8db35a, accent: 0x9f8f6a, spacing: 0.4},

		// Pulses
		{id: "pea",			name: "Field pea",						look: Pulse,	base: 0x8a7b55, main: 0x6f8a3e, accent: 0xb9c98a, spacing: 0.55},
		{id: "faba",		name: "Faba (broad) bean",				look: Pulse,	base: 0x7f6e4c, main: 0x4f6a32, accent: 0x8fa06a, spacing: 0.75},
		{id: "bean",		name: "Common bean",					look: Pulse,	base: 0x86704f, main: 0x5c7a38, accent: 0xa8b874, spacing: 0.68},
		{id: "lentil",		name: "Lentil",							look: Pulse,	base: 0x9a8760, main: 0x7d8a4c, accent: 0xb0ac70, spacing: 0.45},
		{id: "chickpea",	name: "Chickpea",						look: Pulse,	base: 0xa48e62, main: 0x86894a, accent: 0xc2b27a, spacing: 0.6},
		{id: "grasspea",	name: "Grass pea / vetch",				look: Pulse,	base: 0x8f8258, main: 0x6c7f46, accent: 0x9e88b4, spacing: 0.5},
		{id: "lupin",		name: "White lupin",					look: Flower,	base: 0x7c7a4c, main: 0x5c6634, accent: 0xe9e4d6, spacing: 0.6},

		// Roots and tubers
		{id: "potato",		name: "Potato",							look: Mound,	base: 0x6e5636, main: 0x55703a, accent: 0x8c7047, spacing: 0.8},
		{id: "turnip",		name: "Turnip / swede",					look: Mound,	base: 0x78603e, main: 0x6a8442, accent: 0xb48aa0, spacing: 0.7},
		{id: "beet",		name: "Beet / mangel",					look: Mound,	base: 0x6c5034, main: 0x5a7036, accent: 0x9a3e4c, spacing: 0.72},
		{id: "carrot",		name: "Carrot / parsnip",				look: Mound,	base: 0x7a5e3a, main: 0x7a9a48, accent: 0xd08a3c, spacing: 0.5},
		{id: "radish",		name: "Radish (daikon)",				look: Mound,	base: 0x806640, main: 0x86a050, accent: 0xe8e0d0, spacing: 0.55},

		// Vegetables
		{id: "cabbage",		name: "Cabbage / kale",					look: RowDots,	base: 0x6f5a3c, main: 0x7f9e72, accent: 0x5f7e5a, spacing: 0.7},
		{id: "onion",		name: "Onion / garlic / leek",			look: RowDots,	base: 0x86704a, main: 0x8aa064, accent: 0xd6ccb0, spacing: 0.38},
		{id: "greens",		name: "Lettuce / spinach / greens",		look: RowDots,	base: 0x76603e, main: 0x8ab24e, accent: 0x6c9a3c, spacing: 0.5},
		{id: "squash",		name: "Squash / pumpkin / cucumber",	look: Sprawl,	base: 0x7a6440, main: 0x5e8038, accent: 0xd69a32, spacing: 1.2},
		{id: "melon",		name: "Melon / watermelon",				look: Sprawl,	base: 0x9a8458, main: 0x6c8c3a, accent: 0x9fbe62, spacing: 1.1},

		// Oil, fibre, dye and spice
		{id: "flax",		name: "Flax (linen & linseed)",			look: Flower,	base: 0x7f8a5a, main: 0x60703e, accent: 0x7f9fd8, spacing: 0.34},
		{id: "camelina",	name: "Camelina (false flax)",			look: Flower,	base: 0x9a9658, main: 0x767238, accent: 0xe6df8a, spacing: 0.38},
		{id: "rapeseed",	name: "Rapeseed / mustard",				look: Flower,	base: 0x8c9a46, main: 0x6c7c32, accent: 0xf2d43c, spacing: 0.42},
		{id: "sunflower",	name: "Sunflower",						look: Flower,	base: 0x6f7a3c, main: 0x4f5e2a, accent: 0xf0b62c, spacing: 0.95},
		{id: "safflower",	name: "Safflower",						look: Flower,	base: 0x8a8448, main: 0x6a6630, accent: 0xe8782c, spacing: 0.5},
		{id: "poppy",		name: "Opium poppy (seed oil)",			look: Flower,	base: 0x7c8a5e, main: 0x5e6c44, accent: 0xd8463c, spacing: 0.45},
		{id: "spice",		name: "Coriander / caraway / mustard seed", look: Flower, base: 0x8e9462, main: 0x6c7446, accent: 0xf4f0e2, spacing: 0.4},
		{id: "hemp",		name: "Hemp (fibre)",					look: Fibre,	base: 0x4f6434, main: 0x34481f, accent: 0x6f8a46, spacing: 0.3},
		{id: "woad",		name: "Woad / madder (dyes)",			look: Flower,	base: 0x6f7c48, main: 0x52622f, accent: 0xe2d44a, spacing: 0.55},
		{id: "tobacco",		name: "Tobacco",						look: RowDots,	base: 0x7c6440, main: 0x6a8a3c, accent: 0xe6b8c4, spacing: 0.95},
		{id: "hops",		name: "Hops",							look: Hops,		base: 0x7a6c46, main: 0x557a32, accent: 0x9a8058, spacing: 1.1},

		// Fodder and grass
		{id: "hay",			name: "Hay meadow / pasture",			look: Meadow,	base: 0x7c8c4e, main: 0x657838, accent: 0x9aa660, spacing: 0.6},
		{id: "ley",			name: "Clover-grass ley (hay)",			look: Meadow,	base: 0x6c8a4a, main: 0x557236, accent: 0xc4a0b4, spacing: 0.5},
		{id: "alfalfa",		name: "Alfalfa (lucerne) hay",			look: Meadow,	base: 0x6a8448, main: 0x4f6a32, accent: 0x9c86c4, spacing: 0.45},
		{id: "fallow",		name: "Fallow (resting field)",			look: Fallow,	base: 0x8a7650, main: 0x6c5a3a, accent: 0x9a9a5a, spacing: 0.7},
		{id: "steppe",		name: "Steppe grazing (sheep, goats, horses)", look: Meadow, base: 0xa0985c, main: 0x847c44, accent: 0xc0b67a, spacing: 0.9},
		{id: "saltbush",	name: "Desert & saltbush grazing (camels, goats)", look: Meadow, base: 0xb0a274, main: 0x8a8c62, accent: 0xc8bc94, spacing: 1.0},
		{id: "alpine",		name: "Alpine summer pasture",			look: Meadow,	base: 0x7e9a58, main: 0x627e40, accent: 0xd8d0e0, spacing: 0.7},

		// Trees, vines and bushes
		{id: "apple",		name: "Apple / pear / quince",			look: Orchard,	base: 0x7c8c4e, main: 0x4c6a30, accent: 0xb8402c, spacing: 1.7},
		{id: "plum",		name: "Plum / cherry",					look: Orchard,	base: 0x76884a, main: 0x46602c, accent: 0x7a2c4a, spacing: 1.5},
		{id: "apricot",		name: "Apricot / peach / almond",		look: Orchard,	base: 0x8e8c54, main: 0x5a7034, accent: 0xe8a0a8, spacing: 1.6},
		{id: "fig",			name: "Fig / pomegranate",				look: Orchard,	base: 0x9a9060, main: 0x5e6c34, accent: 0xa8303a, spacing: 1.8},
		{id: "chestnut",	name: "Sweet chestnut",					look: Orchard,	base: 0x6c7c44, main: 0x3e5626, accent: 0x8a6a3a, spacing: 2.2},
		{id: "hazel",		name: "Hazel",							look: Orchard,	base: 0x74844a, main: 0x52682e, accent: 0x9a7a4a, spacing: 1.2},
		{id: "mulberry",	name: "White mulberry (silk)",			look: Orchard,	base: 0x80904e, main: 0x48662c, accent: 0xe8e4d4, spacing: 1.4},
		{id: "oleaster",	name: "Oleaster / sea buckthorn",		look: Orchard,	base: 0x9a9a6a, main: 0x8a9a7a, accent: 0xe8902c, spacing: 1.1},
		{id: "grape",		name: "Grapevine (wine & raisins)",		look: Vine,		base: 0x8e7a50, main: 0x5a6c2e, accent: 0x5a2c4a, spacing: 0.85},
		{id: "berry",		name: "Currant / raspberry / bilberry",	look: Berry,	base: 0x6c6040, main: 0x4e6a32, accent: 0x9a2c3c, spacing: 0.75},

		// Wet ground
		{id: "reed",		name: "Reedbed, fish & fowl",			look: Wetland,	base: 0x6a8a7a, main: 0x8a9a5a, accent: 0x5a7a8a, spacing: 0.5},
		{id: "cattail",		name: "Water chestnut / cattail",		look: Wetland,	base: 0x5e8a86, main: 0x7a8a4a, accent: 0x6a4a2c, spacing: 0.7},
		{id: "yard",		name: "Town yards and kitchen gardens",	look: Meadow,	base: 0xa8a67a, main: 0x8c935e, accent: 0xc2b98c, spacing: 0.7},
		{id: "common",		name: "Rough grazing (common land)",	look: Meadow,	base: 0x7a8652, main: 0x5e6c3a, accent: 0xa0a46a, spacing: 0.8},
		{id: "coppice",		name: "Coppice woodland (fuel, poles)",	look: Orchard,	base: 0x5a6c3a, main: 0x3a5224, accent: 0x5e7a3a, spacing: 0.9}
	];

	// A lowland temperate mix, used when the caller doesn't say what grows here
	public static var DEFAULT_MIX:Array<{id:String, w:Float}> = [
		{id: "wheat_w", w: 16}, {id: "wheat_s", w: 5}, {id: "barley_w", w: 8}, {id: "barley_s", w: 7},
		{id: "rye", w: 10}, {id: "oats", w: 9}, {id: "spelt", w: 3}, {id: "fallow", w: 10},
		{id: "hay", w: 12}, {id: "ley", w: 7}, {id: "alfalfa", w: 2}, {id: "flax", w: 4},
		{id: "hemp", w: 2}, {id: "potato", w: 3}, {id: "turnip", w: 3}, {id: "beet", w: 1.5},
		{id: "cabbage", w: 2}, {id: "onion", w: 1}, {id: "carrot", w: 1}, {id: "pea", w: 3},
		{id: "faba", w: 3}, {id: "lentil", w: 1}, {id: "buckwheat", w: 1}, {id: "rapeseed", w: 1.5},
		{id: "woad", w: 1}, {id: "apple", w: 3}, {id: "plum", w: 2}, {id: "hazel", w: 1},
		{id: "grape", w: 1}, {id: "hops", w: 1}, {id: "berry", w: 1}
	];

	static var byId:Map<String, Crop>;

	public static function get( id:String ):Crop {
		if (byId == null) {
			byId = new Map();
			for (c in ALL) byId[c.id] = c;
		}
		return byId.exists( id ) ? byId[id] : ALL[0];
	}

	// Finds a crop by id or by its name in the world's crop table
	public static function find( key:String ):Null<Crop> {
		var k = key.toLowerCase();
		for (c in ALL)
			if (c.id == k || c.name.toLowerCase() == k) return c;
		return null;
	}

	public static function pick( mix:Array<{id:String, w:Float}> ):String {
		var total = 0.0;
		for (m in mix) total += m.w;
		var r = Random.float() * total;
		for (m in mix) {
			r -= m.w;
			if (r <= 0) return m.id;
		}
		return mix[mix.length - 1].id;
	}
}
