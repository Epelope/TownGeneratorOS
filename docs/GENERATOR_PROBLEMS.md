# TownGeneratorOS: the deeper problems

Written 2026-12-11 from a reading of the generator's code and an audit of 120 towns (seeds 1–30 at four
settings: village size 6 with no walls or plaza; town size 16 with walls and river; port city size 28
with citadel and coast; capital size 40 with everything). The audit script is not part of the repo.

The visible faults (field grids, sea drawn as cells, villages with plazas, rivers that ignore streets,
an export missing what the app shows) each trace back to one of the six problems below.

## Not a problem: space between buildings

Housing districts place separate houses along each street (`Ward.createStreetBuildings`) instead of
Watabou's 2017 lot split (`Ward.createAlleys`), which filled blocks solid. Buildings now cover 29–38% of
a block, against 87–89% for the 2017 method on the same blocks. This is intentional: a video game needs
space between buildings for players to move through. It is listed here only so it isn't "fixed" by mistake.

## 1. Things are made first and deleted afterwards

The generator lays something out without knowing about the river, walls, towers or its neighbours, and
then deletes whatever conflicts. Checks like `polysOverlap`, `polyClearsRiver`, `polyClearsTowers` and
`rectFitsPoly` are called in 16 files, and `Model.buildGeometry` filtered every district's buildings and
landmarks against the river once they were built (gone on branch `water`, where blocks already stop at
the bank; the per-district checks remain). A deleted piece leaves an unplanned bare patch, and nothing fills it.
The river's no-build zone alone takes 3–7% of housing blocks in river towns.

The layout should be shaped by these constraints from the start (a block that ends at the river bank,
a lot that stops at the wall walk), not cleaned up after.

## 2. Water is added on top of a finished town (fixed on branch `water`)

The 2017 generator had no water, and the fork first added it after the fact: whole Voronoi cells past
a random line became sea with no real shoreline, and the river was a curve drawn after the walls and
streets, which then had houses deleted from under it.

Now the sea and river are laid out first (`Model.cutWater`, `WaterCut.hx`), straight after the cells:
- The land is cut along a smooth shoreline and along both river banks. Cells keep their shape on land,
  and the cut points are shared, so neighbours still fit together.
- Walls, streets and blocks are built on the land that is left. Blocks stop a quay's width from the
  water, smoothing never drags a wall, gate or street into it, and streets only cross the river on
  bridges joining one bank to the other.
- The river runs through the walled town: about half its length inside the walls, against about a
  third before (120-town audit). River gates are where the wall crosses it.
- The coastline, river gates and moored ships are made by the model, not the map drawing.
- `coast_dir` and `river_dir` set where the sea is and which way the river flows. A river always
  flows into the sea.
- Nothing is deleted afterwards: the after-the-fact river filter is gone, and in 120 test towns no
  house stands in the water.

Still open: same seed gives a different town than before (the water draws from the random sequence
differently), and a town is retried more often (109 retries over 120 towns, against 43), mostly
"Unable to build a street" and "Bad citadel shape" when water takes the cells they need.

## 3. The drawing code holds parts of the town the model doesn't

`CityMap` (drawing) computes things the model never stores: where labels go (the coastline, moored
ships and river gates have moved into the model on branch `water`). It also decides what each district's shape list means (keep
and turrets, church, stalls, headstones, park trees) by district type. Until today the model didn't even
record which shape each building got. Anything other than the web page (the export, a game engine) has
to copy drawing code to get the same town.

## 4. Every settlement is built as a small city

Size is just the number of Voronoi cells, and every size gets the same treatment: a centre, districts
from a table, gate districts, a market. Turning `plaza` off doesn't stop it, because the district table
adds a `Market` whenever there's no plaza.
- In all 30 villages a market district was built with plaza off.
- The 30 villages had 42 civic districts between them (cathedrals and the like).
- There's no village form: no street village along a road, no green village, no hamlet.

## 5. The countryside is mostly empty

Outside the town, each cell is either a `Farm` (17–18%) or left blank (78–81%). A farm is one cell cut
into a grid of equal fields: 18 per farm around villages, up to 100 around capitals. So fields don't
follow roads, don't radiate from the town, and sit in isolated patches. Watabou's current version has a
few large plots around the town edge.

## 6. Same seed, different town in a different build

The name generator walks a hash map, and the order depends on how the code is compiled. Building the
exporter with one extra compiler setting turned Redcliff into Eastmoor (same seed, same code). The
generator also restarts from scratch on internal errors ("Unable to build a street!", "Bad citadel
shape!") using the same random stream, so a small code change anywhere can change every later town.
A seed is only reproducible within one exact build.

## Corrections to what I said earlier

- **Walls aren't broken.** No outer wall crossed itself in 120 towns. The odd shape in City_01 was the
  castle wall meeting the outer wall.
- **Buildings outside the walls are by design.** 14–30% of a walled town's buildings are in gate
  suburbs outside the wall. That comes from the 2017 code and matches real medieval towns.

## Where each visible fault comes from

| Fault seen in the map | Problem |
|---|---|
| Unplanned bare patches near the river and towers | 1 |
| Field grids in isolated patches | 5 |
| Sea drawn as separate cells | 2, 3 (fixed on branch `water`) |
| Plaza and churches in villages | 4 |
| River ignores streets and walls | 1, 2 (fixed on branch `water`) |
| Export missing what the app shows | 3 |
