# Headless town export

Generates towns without a browser and writes them as GeoJSON in the same layout as Watabou's
"Export as JSON", so map pipelines built for that format can use this generator instead.

## Build

From the repo root (Haxe 4.3 with lime, openfl and msignal installed):

```
haxe tools/export/build.hxml
```

This writes `tools/export/bin/towngen-core.js` (not committed).

## Export one town

```
node tools/export/towngen-export.js --size 16 --seed 1037 --citadel 0 --plaza 1 --walls 1 --inner_wall 0 --coast 0 --river 1 --out town.json
```

Leave out `--out` to print to stdout. Settings left out are chosen at random by the seed, as in the web app.

| Setting | Meaning |
|---|---|
| `size` | 6 to 40 districts (Watabou-style size) |
| `seed` | fixed seed: the same settings always give the same town |
| `citadel`, `plaza`, `walls`, `inner_wall`, `coast`, `river` | 1 or 0 |
| `coast_dir` | compass bearing in degrees (0 = north, 90 = east) from the town to the sea |
| `river_dir` | compass bearing the river flows towards. With a coast it always flows into the sea |
| `crops` | what the farms grow: `"Winter rye:10,oats:5,Hops:2"` on the command line, or an object `{"Winter rye": 10}` in a job. Names are those of the world's crop table (or the ids in `building/Crops.hx`); weights are relative. Without it a lowland temperate mix is used |

The sea and river are laid out before the walls and streets, so these set where they are, not a rotation afterwards.

## Export many towns in one run

```
node tools/export/towngen-export.js --jobs jobs.json
```

`jobs.json` is an array of objects with the same settings plus `out`.

## Output

A `FeatureCollection` with the town centre at (0, 0), y pointing north, and units where a main street is
8 wide (as in Watabou's export). It holds everything the generator made, with the generator's own names.

### Full data

| id | contents |
|---|---|
| `values` | settings used, city `name`, `roadWidth`, `towerRadius`, `wallThickness`, `riverWidth`, `cityRadius`, `features` (rare features this town rolled: `harbor_island` 25% of coastal towns, `armory_hill` 20%, `grand_cathedral` 15%, `war_ruins` 18%, `lighthouse` 30% of coastal towns) |
| `districts` | every district: `name`, `label` (type, e.g. Market), `ward` (class), `withinCity`, `withinWalls`, `core`, `plaza`, `citadel`, `index` |
| `houses` | every building: `district`, `ward`, `kind` (rect, corner, l, u, t, annex, octagon, courtyard), `state` (sound, shabby, ruined), `height` (1–3), `roof` (plain, terracotta, timber, slate), courtyard as a hole, `ridges`, `hips` |
| `structures` | what castles, churches, markets, abbeys, parks, colleges, cemeteries and arenas are drawn from: `kind` (keep, castle_part, church, market_feature, abbey, tree, college, headstone, arena) |
| `landmarks` | each landmark's footprint, `name`, `district` |
| `landmarkParts` | landmark parts: `landmark`, `role` (RoofStone, RoofSlate, RoofTerracotta, RoofTimber, RoofCanvas, Water, Garden, Yard, DarkFeature, line), `stepped`, `ridge`, `strokeWidth` |
| `details` | `kind`: field (`crop` id, `cropName` from the world's crop table, `rowAngle`, `tint`), hedgerow, contour (`level`, armory hill), fort_wall, fort_gate, path, cloister_garth, cathedral_close, roof_ridge, spire, rose_window (`radius`), lawn, garth, garth_tree, cemetery, garden, pier, vat, tent, arena_floor |
| `yards` | yard details (wells, stalls, paving, trees, copses...): polygons, lines and points with `role` (named as the map colours them), `roleId`, `alpha`, `radius`, `theme` |
| `roads` | main streets and roads out through the gates, with `name` |
| `walls`, `wallParts` | wall outlines (`kind`: outer, inner, castle) and each stretch with `standing` (false where the inner wall is demolished) |
| `towers`, `gates` | towers with `radius`, `corner`; gates with `name` |
| `rivers`, `planks` | river; bridges with `style` |
| `labels` | text the map shows: `kind` city, district (`priority`), gate, street (`angle`), landmark |
| `water`, `coast`, `ships`, `waterGates` | sea, the shoreline the land was cut along, moored ships (`angle`), river gates in the walls (LineStrings with `standing` and `wall`: outer, inner or castle) |
| `riverbed` | the river's water surface between its banks, as cut out of the land |
| `blocks` | built-up blocks; the ground between them in town is streets and alleys |
| `lighthouses` | the lighthouse, if the town has one |

### Watabou-compatible summary

`earth`, `buildings`, `prisms` (the castle keep), `squares`, `greens`, `fields`, `trees` keep Watabou's ids and
shapes so tools written for its export can read the file; they repeat what the full data holds in less detail.

## Noteborn map pipeline

`noteborn_towns.py` makes every settlement of the Noteborn map with this exporter and fits them with the
pipeline's own fit step (`N:/styletest/scripts/watabou_towns.py`), writing separate files so the Watabou
results stay untouched:

```
python -I tools/export/noteborn_towns.py export fit           # test crop
$env:MAP='full'; python -I tools/export/noteborn_towns.py      # whole map
```

Outputs: `<DATA>/towngen/<id>.json`, `<DATA>/plans_towngen.geojson`, `plan_labels_towngen.geojson`,
`settlement_footprints_towngen.geojson`. Add `--force` to regenerate cached towns.

## Checking towns for contradictions

Every town is checked by `TownAudit` when it is built (walls across roads or rivers, houses in
streets or water, overlapping buildings or districts, boats on land or piers, hedges on roads,
names that don't fit the place, names used twice, and more). A town that fails is rebuilt from
the next seed step, up to `Model.MAX_AUDIT_TRIES` (12) times.

```
node tools/export/towngen-export.js --audit --seeds 30 --sizes 6,10,15,24,36 --samples 3 --msgs 1
```
Builds every size × seed × coast/no coast and prints, per category, how many problems the first
try had and how many were left in the town handed out (this should be 0). `--seed0 N` starts
at another seed.

```
node tools/export/towngen-export.js --audit-town 24,61,1 --first 1
```
Checks one town (size, seed, coast) with debug traces; `--first 1` keeps the first try instead
of rebuilding, to see a problem the rebuild would hide.

In the web view, `?audit=1` draws a red ring on each problem, `?audit=first` shows the first
try, and `?focus=x,y,zoom` (or `?focus=lighthouse,2`, `?focus=farm,5`) centres the view on a
point. `?farmhouse=TYPE` builds every farmhouse as one type, to look at it: `crossgable`
(hipped range, gabled front wing, porch, shingles), `longhouse` (thatched, byre under the same
roof, smoke louvre, midden), `lhouse` (two slate wings round the yard), `bastle` (stone farm
tower, flag roof, outside stair, byre outshut) or `hall` (tiled hall with a lower annex,
dormer, gable stacks).

Farm exports carry the farmhouse `houseType` and roof `material` on its building, and
`lean_to`, `farmhouse_<feature>` (porch, stair, dormer, midden, door, chimney, louvre, finial)
and `farm_prop` (woodpile, barrels, haystack, cart, well, crates) details.

## Blueprint manifest (for game engines)

```
node tools/export/towngen-export.js --size 16 --seed 1037 --blueprint manifest.json
```

Add `--out town.json` to get the GeoJSON too. In a jobs file, use a `blueprint` field.

One list, `objects`, holds everything in the town. Units are metres; axes are x east, y up, z south.

| Field | What it is |
|---|---|
| `id`, `category`, `kind` | Stable for the same settings and generator version |
| `pos` | [x, y, z] at the base; y is the ground elevation |
| `size` | [long side, height, short side] |
| `yaw` | Degrees about y, counterclockwise from east, along the long side |
| `footprint`, `holes` | Ground outline as [x, z] points (polygon objects) |
| `path`, `width` | Centre line as [x, y, z] points (roads, walls, bridges, rivers) |
| `walk` | `street`, `plaza`, `bridge`, `yard` or `none` |

The manifest comes out on flat ground; add terrain with the step below. Building, wall and tower heights in metres are estimates from the
generator's height tiers, set in `Blueprint.hx`. Small painted details have a height of `null`.

## Terrain (real ground from the Noteborn map)

```
python -I tools/export/terrain.py manifest.json --place S0136
blender -b -P tools/export/preview.py -- manifest.json
```

`terrain.py` takes the map's elevation around a place (`--place` id, or `--at x,y` in game km), shrunk
1:10 across and up, and shapes it to the town: the town moves to the gentlest ground within 800 m
(`--exact` to stop that), buildings get level pads with a stone base (`foundation`, metres) where
neighbours sit lower, squares are flat, streets are held to a 10% grade, rivers run downhill and a
coastal town gets one flat sea. It writes `height.png` (16-bit; see `terrain` in the manifest for its
scale), sets every object's ground height, and stores an `audit`. It needs numpy, scipy and Pillow,
and reads the map from `NOTEBORN_MAP` (default `~/noteborn-map-data`).

`preview.py` renders `aerial.png` and `ground.png` for judging the layout; it is not final art.

Not handled yet: the town's sea and river don't follow the map's own coastline and rivers.
