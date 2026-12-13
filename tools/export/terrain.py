"""Give a blueprint manifest real ground: a height tile from the Noteborn map, shaped to the town.

  python -I tools/export/terrain.py manifest.json --place S0136
  python -I tools/export/terrain.py manifest.json --at 12.5,-3.0      (game km, as in places.geojson)

The large shapes come from the map's elevation, shrunk 1:10 both across and up so slopes stay as
steep as the map has them. Then, for the town: streets are graded, water is level with its land
above it, and every building, structure and tower gets a level pad, so nothing tilts or floats.
Writes height.png (16-bit) beside the manifest, sets every object's ground height, and prints an
audit. Map data is read from NOTEBORN_MAP (default ~/noteborn-map-data).
"""
import argparse, json, math, os
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.spatial import cKDTree

MAP = os.environ.get('NOTEBORN_MAP') or os.path.expanduser('~/noteborn-map-data')
SCALE = 10.0            # map metres per game metre
CELL = 3.0              # game metres per grid cell
MAP_CELL = 200.0        # map metres per elevation cell
MAP_X0, MAP_Y0 = -399900.0, 499900.0    # centre of the map grid's top-left cell
MAX_GRADE = 0.10        # steepest street
PADDED = ('building', 'structure', 'tower')


def smooth(t):
    t = np.clip(t, 0, 1)
    return t * t * (3 - 2 * t)


class Grid:
    def __init__(self, size_m):
        self.n = int(math.ceil(size_m / CELL)) + 1
        self.half = (self.n - 1) * CELL / 2
        a = np.arange(self.n) * CELL - self.half
        self.x, self.z = np.meshgrid(a, a)      # [row = z (south), col = x (east)]

    def mask(self, polys, holes=()):
        im = Image.new('L', (self.n, self.n), 0)
        d = ImageDraw.Draw(im)
        for val, group in ((1, polys), (0, holes)):
            for p in group:
                if len(p) >= 3:
                    d.polygon([((x + self.half) / CELL, (z + self.half) / CELL) for x, z in p], fill=val, outline=val)
        return np.array(im, dtype=bool)

    def sample(self, h, x, z):
        x, z = np.atleast_1d(x), np.atleast_1d(z)
        return ndimage.map_coordinates(h, [(z + self.half) / CELL, (x + self.half) / CELL],
                                       order=1, mode='nearest')


def densify(path, step=CELL):
    """Points every `step` metres along a [x, y, z] path."""
    out = []
    for a, b in zip(path, path[1:]):
        n = max(1, int(math.ceil(math.hypot(b[0] - a[0], b[2] - a[2]) / step)))
        out += [(a[0] + (b[0] - a[0]) * i / n, a[2] + (b[2] - a[2]) * i / n) for i in range(n)]
    out.append((path[-1][0], path[-1][2]))
    return np.array(out)


def grade(pts, y):
    """Smooth a street's height profile and hold it under MAX_GRADE."""
    y = ndimage.gaussian_filter1d(y, 30 / CELL, mode='nearest')
    d = np.hypot(*np.diff(pts, axis=0).T)
    up, down = y.copy(), y.copy()
    for i in range(1, len(y)):                       # limit from one end, then the other, and average
        up[i] = np.clip(up[i], up[i - 1] - MAX_GRADE * d[i - 1], up[i - 1] + MAX_GRADE * d[i - 1])
    for i in range(len(y) - 2, -1, -1):
        down[i] = np.clip(down[i], down[i + 1] - MAX_GRADE * d[i], down[i + 1] + MAX_GRADE * d[i])
    return (up + down) / 2


def map_height(g, gx_km, gy_km, seed):
    elev = np.load(MAP + '/styletest/full/data/elev_km.npy', mmap_mode='r')
    col = (gx_km * 1000 * SCALE + g.x * SCALE - MAP_X0) / MAP_CELL
    row = (MAP_Y0 - (gy_km * 1000 * SCALE - g.z * SCALE)) / MAP_CELL
    r0, c0 = int(row.min()) - 4, int(col.min()) - 4
    crop = np.array(elev[r0:int(row.max()) + 5, c0:int(col.max()) + 5]) * 1000 / SCALE
    h = ndimage.map_coordinates(crop, [row - r0, col - c0], order=3, mode='nearest')
    # the map only has a point every 20 game metres: add gentle small-scale relief
    rng = np.random.default_rng(seed)
    for wavelength, amp in ((90, 0.9), (30, 0.3)):
        noise = ndimage.gaussian_filter(rng.standard_normal(h.shape), wavelength / CELL / 4)
        h += noise / noise.std() * amp
    return h


def settle(gx_km, gy_km, reach=800, radius=300):
    """The gentlest dry ground within `reach` metres of a spot, as a real village would pick."""
    a = np.arange(-reach - radius, reach + radius + 1, 20.0)
    x, z = np.meshgrid(a, a)
    elev = np.load(MAP + '/styletest/full/data/elev_km.npy', mmap_mode='r')
    col = (gx_km * 1000 * SCALE + x * SCALE - MAP_X0) / MAP_CELL
    row = (MAP_Y0 - (gy_km * 1000 * SCALE - z * SCALE)) / MAP_CELL
    r0, c0 = int(row.min()) - 4, int(col.min()) - 4
    crop = np.array(elev[r0:int(row.max()) + 5, c0:int(col.max()) + 5]) * 1000 / SCALE
    h = ndimage.map_coordinates(crop, [row - r0, col - c0], order=3)
    dz, dx = np.gradient(h, 20.0)
    slope = np.hypot(dx, dz) + (h <= 0) * 10                     # never in the sea
    k = int(radius / 20)
    disc = np.hypot(*np.meshgrid(np.arange(-k, k + 1), np.arange(-k, k + 1))) <= k
    cost = ndimage.uniform_filter(slope, 2 * k + 1) + np.hypot(x, z) / reach * 0.02
    inside = (np.abs(x) <= reach) & (np.abs(z) <= reach)
    i = np.unravel_index(np.argmin(np.where(inside, cost, np.inf)), cost.shape)
    steep = float(np.percentile(slope[i[0] - k:i[0] + k + 1, i[1] - k:i[1] + k + 1][disc], 90))
    return gx_km + float(x[i]) / 1000, gy_km - float(z[i]) / 1000, round(steep * 100, 1)


def water_levels(g, h, manifest):
    """Where the water is, and its height at every grid cell: rivers only run downhill."""
    O = manifest['objects']
    water = g.mask([o['footprint'] for o in O if o['category'] == 'water' and 'footprint' in o])
    rivers = [o for o in O if o['category'] == 'water' and 'path' in o]
    soft = ndimage.gaussian_filter(h, 45 / CELL)
    pts, levels = [], []
    for o in rivers:
        line = densify(o['path'])
        water |= (ndimage.distance_transform_edt(~points_mask(g, line)) * CELL) <= o['width'] / 2
        y = g.sample(soft, line[:, 0], line[:, 1])
        flip = y[:len(y) // 4 + 1].mean() < y[-(len(y) // 4 + 1):].mean()
        y = y[::-1] if flip else y
        y = ndimage.gaussian_filter1d(np.minimum.accumulate(y), 30 / CELL, mode='nearest') - 1.0
        pts.append(line)
        levels.append(y[::-1] if flip else y)
    if not water.any():
        return water, None
    if manifest['town']['coast']:       # a port: one flat sea, which its river meets at the same height
        low = float(np.percentile(h[np.hypot(g.x, g.z) < 350], 10)) - 0.5
        return water, np.full(h.shape, low)
    if not pts:
        return water, np.full(h.shape, float(np.percentile(h[water], 15)) - 0.5)
    _, i = cKDTree(np.vstack(pts)).query(np.column_stack([g.x.ravel(), g.z.ravel()]))
    return water, np.concatenate(levels)[i].reshape(h.shape)


def shape(manifest, gx_km, gy_km):
    O = manifest['objects']
    reach = max(max(abs(o['pos'][0]), abs(o['pos'][2])) for o in O
                if o['category'] in ('building', 'structure', 'tower', 'field'))
    g = Grid(min(2400, max(1536, 2 * reach + 120)))
    h = map_height(g, gx_km, gy_km, manifest['town']['seed'])

    pads = [o for o in O if o['category'] in PADDED]
    centre = h[np.hypot(g.x, g.z) < 250]
    base = float(np.median(centre))
    h -= base

    # inside the built-up area, take the edge off the land
    built = ndimage.distance_transform_edt(~g.mask([pad_outline(o) for o in pads])) * CELL
    soft = ndimage.gaussian_filter(h, 24 / CELL)
    w = 1 - smooth((built - 10) / 60)
    h = h * (1 - 0.7 * w) + soft * 0.7 * w

    water, L = water_levels(g, h, manifest)
    if L is not None:       # open a valley along the water before anything is built
        d = ndimage.distance_transform_edt(~water) * CELL
        h = np.clip(h, L + 0.7, L + 1.5 + 0.22 * d)

    # market squares are one flat floor, whatever stands on them
    squares = g.mask([o['footprint'] for o in O if o['category'] == 'plaza']) & ~water
    square_y = float(np.median(h[squares])) if squares.any() else 0.0
    if squares.any() and L is not None:
        square_y = max(square_y, float(L[squares].max()) + 0.8)

    # streets
    road_pts, road_y, road_half = [], [], []
    for o in O:
        if o['category'] != 'road':
            continue
        pts = densify(o['path'])
        y = g.sample(h, pts[:, 0], pts[:, 1])
        if L is not None:
            y = np.maximum(y, g.sample(L, pts[:, 0], pts[:, 1]) + 1.0)
        y = grade(pts, y)
        road_pts.append(pts)
        road_y.append(y)
        road_half.append(np.full(len(y), o['width'] / 2))
    cells = np.column_stack([g.x.ravel(), g.z.ravel()])
    if len(road_pts) > 1:           # streets that meet must agree on their height
        pts = np.vstack(road_pts)
        near = cKDTree(pts).query_ball_point(pts, 8)
        ends = np.cumsum([0] + [len(p) for p in road_pts])
        ry = np.concatenate(road_y)
        for _ in range(6):
            ry = np.array([ry[j].mean() for j in near])
            road_y = [grade(p, ry[ends[k]:ends[k + 1]]) for k, p in enumerate(road_pts)]
            ry = np.concatenate(road_y)
    if squares.any():       # streets pass the square at its height, climbing away no steeper than MAX_GRADE
        by_square = ndimage.distance_transform_edt(~squares) * CELL
        for k, (p, y) in enumerate(zip(road_pts, road_y)):
            pin = g.sample(by_square, p[:, 0], p[:, 1]) < 20
            if pin.any():
                along = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))])
                reach = MAX_GRADE * np.abs(along[:, None] - along[pin][None, :]).min(axis=1)
                road_y[k] = np.clip(y, square_y - reach, square_y + reach)
    if road_pts:
        pts, ry, half = np.vstack(road_pts), np.concatenate(road_y), np.concatenate(road_half)
        tree = cKDTree(pts)
        dist, i = tree.query(cells)
        dist, i = dist.reshape(h.shape), i.reshape(h.shape)
        w = 1 - smooth((dist - half[i] - CELL) / 18)
        h = h * (1 - w) + ry[i] * w
    else:
        tree = None

    # level pads; a building beside a street sits at the street's height
    level_of = np.zeros(len(pads) + 1)
    ids = np.zeros(h.shape, dtype=int)
    for n, o in enumerate(pads, 1):
        outline = pad_outline(o)
        m = g.mask([outline]) & (ids == 0)
        under = h[m] if m.any() else g.sample(h, [p[0] for p in outline], [p[1] for p in outline])
        level = float(np.median(under))
        if tree is not None:
            d, k = tree.query([o['pos'][0], o['pos'][2]])       # not `i`: that is every cell's street point
            if d < half[k] + max(o['size'][0], o['size'][2]) / 2 + 4:
                level = float(ry[k])
        c = np.clip(np.round((np.array([o['pos'][0], o['pos'][2]]) + g.half) / CELL).astype(int), 0, g.n - 1)
        level_of[n] = square_y if squares[c[1], c[0]] else level
        ids[m] = n

    if L is not None:
        for n, o in enumerate(pads, 1):
            level_of[n] = max(level_of[n], float(g.sample(L, o['pos'][0], o['pos'][2])[0]) + 0.8)

    padded = ids > 0
    if padded.any():
        d, (ri, ci) = ndimage.distance_transform_edt(~padded, return_indices=True)
        target = level_of[ids[ri, ci]]
        w = 1 - smooth((d * CELL - CELL) / 9)
        h = np.where(padded, level_of[ids], h * (1 - w) + target * w)

    if L is not None:
        d = ndimage.distance_transform_edt(~water) * CELL
        h = np.where(water, L - 2.0, np.clip(h, L + 0.7, L + 0.9 + 0.6 * d))

    if squares.any():
        d = ndimage.distance_transform_edt(~squares) * CELL
        w = 1 - smooth((d - CELL) / 12)
        h = np.where(water, h, h * (1 - w) + square_y * w)

    # last, no ground may stand above a floor: where pads meet, the lowest wins and the
    # higher building stands on a stone base
    floor = np.full(h.shape, np.inf)
    for n, o in enumerate(pads, 1):
        m = covered(g, o)
        floor[m] = np.minimum(floor[m], level_of[n])
        o['floor'] = float(level_of[n])
    # away from a floor the ground may climb back only gradually, never as a wall (streets keep their grade)
    cap = floor
    for _ in range(30):
        cap = np.minimum(cap, ndimage.minimum_filter(cap, 3) + 0.6 * CELL)
    if tree is not None:
        cap = np.where(dist <= half[i] + 1, floor, cap)
    h = np.minimum(h, cap)
    if tree is not None:
        under = np.logical_or.reduce([covered(g, o) for o in pads])
        w = 1 - smooth((dist - half[i] - 2) / 9)
        h = np.where(under | water, h, h * (1 - w) + ry[i] * w)
        for k, o in enumerate(o for o in O if o['category'] == 'road'):
            o['surface'] = (road_pts[k], road_y[k])

    return g, h, water, L, base, pads, level_of


def pad_outline(o):
    if 'footprint' in o:
        pts = np.array(o['footprint'])
    else:                       # towers are points with a diameter
        r = o['size'][0] / 2
        a = np.linspace(0, 2 * math.pi, 13)[:-1]
        pts = np.column_stack([o['pos'][0] + r * np.cos(a), o['pos'][2] + r * np.sin(a)])
    c = pts.mean(axis=0)
    v = pts - c
    d = np.maximum(np.hypot(*v.T), 1e-6)
    return (c + v * (1 + 1.5 / d)[:, None]).tolist()      # 1.5 m margin


def covered(g, o):
    """Every grid cell that ground height under this building is read from."""
    m = g.mask([pad_outline(o)]) | g.mask([o.get('footprint') or pad_outline(o)])
    m = ndimage.binary_dilation(m, structure=np.ones((3, 3)))
    fp = o.get('footprint') or pad_outline(o)
    edge = (densify([[x, 0, z] for x, z in fp + fp[:1]], 1.0) + g.half) / CELL       # rasterising can miss a corner
    lo = np.floor(edge).astype(int)
    for di in (0, 1):
        for dj in (0, 1):
            m[np.clip(lo[:, 1] + di, 0, g.n - 1), np.clip(lo[:, 0] + dj, 0, g.n - 1)] = True
    return m


def points_mask(g, pts):
    m = np.zeros((g.n, g.n), dtype=bool)
    i = np.clip(np.round((pts + g.half) / CELL).astype(int), 0, g.n - 1)
    m[i[:, 1], i[:, 0]] = True
    return m


def place_objects(manifest, g, h, L):
    for o in manifest['objects']:
        x, _, z = o['pos']
        surface = o.pop('surface', None)
        c = o['category']
        if c in ('water', 'shore', 'boat') and L is not None:
            y = float(g.sample(L, x, z)[0])
        elif 'floor' in o:
            y = o.pop('floor')
            outline = o.get('footprint') or pad_outline(o)
            pts = densify([[a, 0, b] for a, b in outline + outline[:1]], 1.5)
            o['foundation'] = round(max(0.0, y - float(g.sample(h, pts[:, 0], pts[:, 1]).min())), 2)
        else:
            y = float(g.sample(h, x, z)[0])
        o['pos'][1] = round(y, 3)
        if 'path' in o:
            px = np.array([p[0] for p in o['path']])
            pz = np.array([p[2] for p in o['path']])
            if surface is not None:                     # streets keep their graded profile
                pts, py = surface
                o['pos'][1] = round(float(py[len(py) // 2]), 3)
                o['path'] = [[round(float(a), 3), round(float(b), 3), round(float(d), 3)] for (a, d), b in zip(pts, py)]
                continue
            if c in ('road', 'wall', 'bridge'):         # follow the ground between the corners too
                pts = densify(o['path'], 6)
                px, pz = pts[:, 0], pts[:, 1]
            if c in ('water', 'shore') and L is not None:
                py = g.sample(L, px, pz)
            elif c == 'bridge':                         # a level deck from bank to bank
                ends = g.sample(h, px[[0, -1]], pz[[0, -1]])
                if L is not None:
                    ends = np.maximum(ends, g.sample(L, px[[0, -1]], pz[[0, -1]]) + 1.0)
                py = np.linspace(ends[0], ends[1], len(px))
            else:
                py = g.sample(h, px, pz)
            o['path'] = [[round(float(a), 3), round(float(b), 3), round(float(c_), 3)] for a, b, c_ in zip(px, py, pz)]


def audit(manifest, g, h, water, L, pads):
    floating, buried = 0, 0
    for o in manifest['objects']:
        if o['category'] not in PADDED:
            continue
        if 'footprint' in o:
            pts = densify([[x, 0, z] for x, z in o['footprint'] + o['footprint'][:1]], 1.5)
        else:
            pts = np.array([[o['pos'][0], o['pos'][2]]])
        ground = g.sample(h, pts[:, 0], pts[:, 1])
        floating += int(o['pos'][1] - ground.min() > o['foundation'] + 0.05)
        buried += int(ground.max() - o['pos'][1] > 0.5)
    # walls of earth: ground within 6 m of a building standing well above its floor
    walled = sum(1 for o in manifest['objects'] if o['category'] in PADDED and 'footprint' in o
                 and h[ndimage.binary_dilation(covered(g, o))].max() - o['pos'][1] > 4)
    off = [0.0]         # the ground under a street must be at the street's height, away from buildings and water
    free = ~ndimage.binary_dilation(np.logical_or.reduce([covered(g, o) for o in pads]) | water, iterations=2)
    for o in manifest['objects']:
        if o['category'] == 'road':
            p = np.array(o['path'])
            p = p[(np.abs(p[:, [0, 2]]) < g.half).all(axis=1)]
            p = p[g.sample(free.astype(float), p[:, 0], p[:, 2]) > 0.99]
            off += list(np.abs(g.sample(h, p[:, 0], p[:, 2]) - p[:, 1]))
    grades = []
    for o in manifest['objects']:
        if o['category'] == 'road':
            p = np.array(o['path'])
            d = np.hypot(np.diff(p[:, 0]), np.diff(p[:, 2]))
            grades += list(np.abs(np.diff(p[:, 1]))[d > 1] / d[d > 1])
    dry = ndimage.binary_dilation(water, iterations=3) & ~water
    return {
        'buildings_and_towers': len(pads),
        'floating_unsupported': floating,
        'earth_wall_over_4m': walled,
        'ground_off_street_99th_m': round(float(np.percentile(off, 99)), 2),
        'stone_base_over_1.5m': sum(o.get('foundation', 0) > 1.5 for o in manifest['objects']),
        'stone_base_max_m': max((o.get('foundation', 0) for o in manifest['objects']), default=0),
        'buried_over_0.5m': buried,
        'street_grade_max_pct': round(float(max(grades, default=0)) * 100, 1),
        'street_grade_99th_pct': round(float(np.percentile(grades, 99)) * 100, 1) if grades else 0,
        'land_below_water_cells': int((h[dry] < L[dry]).sum()) if L is not None else 0,
        'relief_in_tile_m': round(float(h.max() - h.min()), 1),
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('manifest')
    where = ap.add_mutually_exclusive_group(required=True)
    where.add_argument('--place', help='place id from places.geojson')
    where.add_argument('--at', help='x,y in game km')
    ap.add_argument('--exact', action='store_true', help='build right on the spot, however steep')
    a = ap.parse_args()
    if a.place:
        places = json.load(open(MAP + '/feudal/out/option_C/game/places.geojson', encoding='utf-8'))['features']
        p = next(f['properties'] for f in places if f['properties']['id'] == a.place)
        gx, gy = p['game_xy_km']
    else:
        gx, gy = (float(v) for v in a.at.split(','))

    manifest = json.load(open(a.manifest, encoding='utf-8'))
    steep = None
    if not a.exact:
        gx, gy, steep = settle(gx, gy)
    g, h, water, L, base, pads, _ = shape(manifest, gx, gy)
    place_objects(manifest, g, h, L)

    lo, hi = float(h.min()), float(h.max())
    png = os.path.join(os.path.dirname(os.path.abspath(a.manifest)), 'height.png')
    Image.fromarray(np.round((h - lo) / max(hi - lo, 1e-6) * 65535).astype(np.uint16)).save(png)
    manifest['terrain'] = {
        'file': 'height.png', 'cells': g.n, 'cellSize': CELL,
        'origin': [-g.half, -g.half],                   # x, z of the first pixel; rows run south
        'heightMin': round(lo, 3), 'heightMax': round(hi, 3),       # pixel 0 and 65535
        'waterLevels': None if L is None else [round(float(L[water].min()), 2), round(float(L[water].max()), 2)],
        'townSlope90thPct': steep,
        'worldGameKm': [gx, gy], 'mapElevationAtZero': round(base, 2), 'place': a.place,
    }
    manifest['audit'] = audit(manifest, g, h, water, L, pads)
    print('spot', [round(gx, 2), round(gy, 2)], 'town slope (90th pct) %', steep, 'water', manifest['terrain']['waterLevels'])
    with open(a.manifest, 'w', encoding='utf-8') as f:
        json.dump(manifest, f, separators=(',', ':'))
    print(json.dumps(manifest['audit'], indent=1))
    if manifest['audit']['floating_unsupported'] or manifest['audit']['buried_over_0.5m']:
        raise SystemExit('audit failed: floating or buried buildings')


if __name__ == '__main__':
    main()
