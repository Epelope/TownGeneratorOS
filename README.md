# TownGeneratorOS v1

A procedural medieval town generator for Noteborn. Give it a size and a seed and it lays out a whole
town: walls and gates, streets, districts and houses, a river or coast with bridges, harbours and boats,
landmarks, and the farmland around it, all drawn as a map. The same size and seed always give the same
town.

It began as a fork of Watabou's
[Medieval Fantasy City Generator](https://github.com/watabou/TownGeneratorOS) (Haxe/OpenFL, GPL-3.0)
and has been extended a long way past it.

## New: realistic lighting (David, look here)

![The same town before and with realistic lighting](docs/realistic.jpg)

![Close up, with realistic lighting](docs/realistic-close.jpg)

The map can now be drawn with photo textures, one sun with real shadows, depth on houses, boats, wells
and walls, and lit water. It is the same town and the same drawing, done by the generator itself.

**Turn it on:** tick **Realistic** in City Options, or add `&hd=1` to the address.

- It follows zoom and pan, and works with New Seed and the other options.
- Loading takes about 2 to 7 seconds longer with it on (bigger towns take longer).
- Needs a browser with WebGL2. The textures (about 10 MB, [Poly Haven](https://polyhaven.com), CC0)
  are fetched only when it is switched on.

## New for the game: town data and terrain (David, start here)

The exporter can now write a **blueprint manifest**: every building, road, wall, tree and prop with its
position, size, rotation and height in metres, ready to place in an engine.

```
haxe tools/export/build.hxml
node tools/export/towngen-export.js --size 16 --seed 1037 --blueprint manifest.json
```

Field by field: [Blueprint manifest](tools/export/README.md#blueprint-manifest-for-game-engines).

A second step can fit the town to real terrain from the Noteborn map
([Terrain](tools/export/README.md#terrain-real-ground-from-the-noteborn-map)). It needs the map data,
which is not in this repository, and it shapes the ground to suit the town. It does **not** yet fit a
town onto terrain that must stay unchanged, or make ground textures, and the town's coast and river do
not follow the map's.

## Run it

You need [Haxe 4.3](https://haxe.org/download/) (built and tested with 4.3.7). Then, once:

```
haxelib install lime 8.3.2
haxelib install openfl 9.5.2
haxelib install msignal 1.2.5
```

Build and open the web version:

```
haxelib run lime test html5
```

That builds into `Export/html5/bin` and opens it in the browser. (`haxelib run lime build html5` only
builds; serve `Export/html5/bin` with any static file server.)

### In the app

- The **City Options** panel sets size (Town, City, Metro), seed, citadel, walls, plaza, inner wall,
  coast, river, labels and frame. **New Seed** makes a new town.
- Scroll to zoom, drag to pan. Hover over a district for its name.

### URL options

Everything in the panel is also a URL parameter, e.g. `?size=15&seed=8&coast=1&river=1`. For checking:

| Parameter | What it does |
|---|---|
| `audit=1` | Rings every contradiction the town check found (there should be none) |
| `audit=first` | Shows the first try of a town instead of the rebuilt one, to see what the check caught |
| `focus=x,y,zoom` | Centres the view on a point; `focus=lighthouse,2` or `focus=farm,5` centre on those |
| `farmhouse=TYPE` | Builds every farmhouse as one type: `crossgable`, `longhouse`, `lhouse`, `bastle`, `hall` |

## Export towns as data (no browser)

`tools/export` generates towns headlessly and writes GeoJSON in the same layout as Watabou's
"Export as JSON", with everything the app draws (buildings with roofs, fields and crops, walls and
towers, bridges, boats, landmarks, farm details, names):

```
haxe tools/export/build.hxml
node tools/export/towngen-export.js --size 16 --seed 1037 --coast 1 --out town.json
```

Full options, batch jobs and the town audit are in [tools/export/README.md](tools/export/README.md).
`tools/export/noteborn_towns.py` builds every Noteborn settlement's plan from the map pipeline's data.

## What's in v1

- **Towns that make sense.** Every town is checked when it's built: no walls or towers across roads or
  rivers, no houses in streets, water or each other, bridges that cross rivers squarely and meet a road
  at both ends, boats only in water, gates that lead somewhere, districts that don't overlap, names
  that fit the place and are never used twice. A town that fails is rebuilt from the next seed step.
  Over 800 test towns, none handed out has a problem.
- **Water.** The sea and river are laid out first, so walls, streets and blocks are built around them:
  real shorelines and banks, quays, bridges in four styles, harbours with piers, boats of several kinds
  (cogs, fishing boats, barges, rowboats) moored or under sail, and lighthouses on open shore.
- **Districts and landmarks.** Craftsmen, merchants, patricians, slums, harbour, market, castle,
  cathedral (and a rare grand cathedral precinct), monastery, university, arena, military, granary,
  tannery, cemetery, armoury hill and parks, each with its own buildings and landmarks.
- **Farmland.** Fields of the world's crops, each with its own painted look, hedgerows, copses, and
  farmsteads: five farmhouse types (cross-gable with porch, thatched longhouse, slate L-house, stone
  bastle, tiled stepped hall), gabled barns with lean-to sheds, and yards with woodpiles, haystacks,
  carts, wells, barrels and crates.
- **Map drawing.** Roofs with ridges, hips and real coverings (shingle, thatch, slate, stone, tile),
  towered walls, painted water and fields, labels, a scale bar and compass. Renders correctly on big
  and high-density screens.

## Rules of the project

- **Fix the generator, never its output.** A wrong town means a rule in `Source/` is wrong; files the
  exporter writes are never hand-edited or post-processed.
- **The space between buildings is deliberate.** Houses stand apart along streets instead of filling
  blocks solid, so players can move between them. Don't "fix" it.
- **Every new kind of thing gets a check.** When the generator learns to place something new, add a
  rule to `TownAudit` so a contradiction involving it is caught and the town rebuilt.

## Where things are

| Path | What it is |
|---|---|
| `Source/com/watabou/towngenerator/building/Model.hx` | Builds a town: cells, water, walls, streets, districts, bridges, boats, names |
| `.../building/TownAudit.hx` | The contradiction check run on every town |
| `.../building/Building.hx` | House footprints and roofs, including the farmhouse types |
| `.../building/NameGenerator.hx`, `PlaceWords.hx` | Town, district, gate and street names that fit the place |
| `.../building/WaterCut.hx` | Cuts the sea and river out of the town's cells |
| `.../wards/` | One file per district type (Farm, HarborWard, Cathedral, ...) |
| `.../mapping/CityMap.hx` | Draws the map |
| `.../TownScene.hx`, `StateManager.hx`, `ui/` | The app: view, zoom, options panel, URL parameters |
| `tools/export/` | Headless exporter, audit and the Noteborn batch script |
| `docs/GENERATOR_PROBLEMS.md` | Notes on the deeper design problems found in the original generator |

## License

GPL-3.0, as the original. See [LICENSE](LICENSE).
