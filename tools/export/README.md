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

## Export many towns in one run

```
node tools/export/towngen-export.js --jobs jobs.json
```

`jobs.json` is an array of objects with the same settings plus `out`.

## Output

A `FeatureCollection` with the town centre at (0, 0), y pointing north, and units where a main street is
8 wide (as in Watabou's export).

| id | type | contents |
|---|---|---|
| `values` | – | `roadWidth`, `towerRadius`, `wallThickness`, `riverWidth`, and the settings used |
| `earth` | Polygon | extent of the generated area |
| `roads` | GeometryCollection of LineString (`width`) | main streets and the roads out through the gates |
| `walls` | GeometryCollection of Polygon (`width`, `kind`: outer / inner / castle) | curtain walls |
| `rivers` | GeometryCollection of LineString (`width`) | the river |
| `planks` | GeometryCollection of LineString (`width`, `style`) | bridges |
| `buildings` | MultiPolygon | all buildings, landmark roofs included |
| `prisms` | MultiPolygon | the castle keep |
| `squares` | MultiPolygon | plaza and market squares |
| `greens` | MultiPolygon | parks, cloister garths, cemeteries, landmark gardens and pools |
| `fields` | MultiPolygon | farm fields |
| `trees` | MultiPoint | trees in yards, gardens and copses |
| `districts` | GeometryCollection of Polygon (`name`, `ward`, `withinWalls`) | district outlines; `name` is the district type only (Market, Harbor, ...), never a place name |
| `water` | MultiPolygon | sea or lake, for coastal towns |
| `piers` | MultiPolygon | harbor piers (extra) |
| `landmarks` | GeometryCollection of Polygon (`kind`, `ward`) | landmark footprints and their building type (extra) |
| `gates`, `towers` | MultiPoint | gate and tower positions (extra) |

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
