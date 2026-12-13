"""3D preview of a blueprint with terrain, rendered in Blender (for judging the layout, not final art).

  blender -b -P tools/export/preview.py -- Export/blueprint/hill/manifest.json
Writes aerial.png and ground.png beside the manifest.
"""
import bpy, json, math, os, sys
import numpy as np
from mathutils import Vector

path = os.path.abspath(sys.argv[sys.argv.index('--') + 1])
out = os.path.dirname(path)
M = json.load(open(path, encoding='utf-8'))
T = M['terrain']
O = M['objects']
N, C, X0, Z0 = T['cells'], T['cellSize'], T['origin'][0], T['origin'][1]

bpy.ops.wm.read_factory_settings(use_empty=True)
img = bpy.data.images.load(os.path.join(out, T['file']))
img.colorspace_settings.name = 'Non-Color'
px = np.empty(N * N * 4, dtype=np.float32)
img.pixels.foreach_get(px)
H = T['heightMin'] + px.reshape(N, N, 4)[::-1, :, 0] * (T['heightMax'] - T['heightMin'])


def B(x, y, z):                     # blueprint (x east, y up, z south) to Blender (z up)
    return (x, -z, y)


def ground(x, z):
    c = min(max((x - X0) / C, 0), N - 1.001)
    r = min(max((z - Z0) / C, 0), N - 1.001)
    i, j = int(r), int(c)
    a, b = r - i, c - j
    return float((H[i, j] * (1 - b) + H[i, j + 1] * b) * (1 - a) + (H[i + 1, j] * (1 - b) + H[i + 1, j + 1] * b) * a)


mats = {}


def mat(rgb, rough=0.9):
    k = tuple(rgb)
    if k not in mats:
        m = bpy.data.materials.new('m%d' % len(mats))
        m.use_nodes = True
        p = m.node_tree.nodes['Principled BSDF']
        p.inputs['Base Color'].default_value = (*[(v / 255) ** 2.2 for v in rgb], 1)
        p.inputs['Roughness'].default_value = rough
        mats[k] = m
    return mats[k]


batches = {}


def face(rgb, pts):
    v, f = batches.setdefault(tuple(rgb), ([], []))
    f.append(list(range(len(v), len(v) + len(pts))))
    v.extend(pts)


def prism(ring, y0, y1, rgb, top=True):
    for (x1, z1), (x2, z2) in zip(ring, ring[1:] + ring[:1]):
        face(rgb, [B(x1, y0, z1), B(x2, y0, z2), B(x2, y1, z2), B(x1, y1, z1)])
    if top:
        face(rgb, [B(x, y1, z) for x, z in ring])


def poly_area(r):
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(r, r[1:] + r[:1]))) / 2


ROOFS = {'plain': (150, 120, 80), 'terracotta': (165, 82, 55), 'timber': (112, 84, 58), 'slate': (86, 92, 104)}
PLASTER, STONE = (214, 198, 168), (138, 134, 126)

# ---- terrain, coloured by what lies on it
colour = np.zeros((N, N, 3)) + np.array([112, 134, 72])
gz, gx = np.mgrid[0:N, 0:N]
gx, gz = X0 + gx * C, Z0 + gz * C


def inside(ring):
    res = np.zeros((N, N), dtype=bool)
    xs, zs = [p[0] for p in ring], [p[1] for p in ring]
    c0, c1 = max(0, int((min(xs) - X0) / C)), min(N, int((max(xs) - X0) / C) + 2)
    r0, r1 = max(0, int((min(zs) - Z0) / C)), min(N, int((max(zs) - Z0) / C) + 2)
    if c0 >= c1 or r0 >= r1:
        return res
    x, z = gx[r0:r1, c0:c1], gz[r0:r1, c0:c1]
    hit = np.zeros(x.shape, dtype=bool)
    for (ax, az), (bx, bz) in zip(ring, ring[1:] + ring[:1]):
        if az != bz:
            hit ^= ((az > z) != (bz > z)) & (x < (bx - ax) * (z - az) / (bz - az) + ax)
    res[r0:r1, c0:c1] = hit
    return res


CROPS = [(182, 160, 84), (150, 156, 70), (168, 130, 76), (128, 150, 68), (190, 172, 108), (140, 112, 76)]
for o in O:
    if o['category'] == 'field':
        colour[inside(o['footprint'])] = CROPS[sum(map(ord, o.get('crop', ''))) % len(CROPS)]
    elif o['category'] == 'plaza':
        colour[inside(o['footprint'])] = (168, 154, 128)
for o in O:
    if o['category'] == 'road':
        for x, _, z in o['path']:
            colour[(gx - x) ** 2 + (gz - z) ** 2 <= (o['width'] / 2 + 1) ** 2] = (150, 124, 90)
dz, dx = np.gradient(H, C)
colour[np.hypot(dx, dz) > 0.7] = (128, 116, 100)        # bare rock on steep ground

verts = [B(X0 + c * C, float(H[r, c]), Z0 + r * C) for r in range(N) for c in range(N)]
faces = [(r * N + c, (r + 1) * N + c, (r + 1) * N + c + 1, r * N + c + 1) for r in range(N - 1) for c in range(N - 1)]
me = bpy.data.meshes.new('ground')
me.from_pydata(verts, [], faces)
att = me.color_attributes.new('col', 'FLOAT_COLOR', 'POINT')
att.data.foreach_set('color', np.concatenate([(colour / 255) ** 2.2, np.ones((N, N, 1))], axis=2).astype(np.float32).ravel())
gm = mat((1, 2, 3))
att_node = gm.node_tree.nodes.new('ShaderNodeAttribute')
att_node.attribute_name = 'col'
gm.node_tree.links.new(att_node.outputs['Color'], gm.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
me.materials.append(gm)
bpy.context.collection.objects.link(bpy.data.objects.new('ground', me))

# ---- everything standing on it
WATER = (72, 118, 140)
for o in O:
    c, k = o['category'], o['kind']
    x, y, z = o['pos']
    if c == 'water':
        if 'footprint' in o:
            face(WATER, [B(px_, y + 0.05, pz_) for px_, pz_ in o['footprint']])
        if 'path' in o:
            p = o['path']
            banks = []
            for i, a in enumerate(p):           # one continuous ribbon: neighbours share their edges
                u, v = p[max(i - 1, 0)], p[min(i + 1, len(p) - 1)]
                d = math.hypot(v[0] - u[0], v[2] - u[2]) or 1
                nx, nz = -(v[2] - u[2]) / d * o['width'] / 2, (v[0] - u[0]) / d * o['width'] / 2
                banks.append((B(a[0] + nx, a[1], a[2] + nz), B(a[0] - nx, a[1], a[2] - nz)))
            for (l0, r0), (l1, r1) in zip(banks, banks[1:]):
                face(WATER, [l0, l1, r1, r0])
    elif c == 'building' or (c == 'structure' and k not in ('tree', 'headstone', 'market_feature')):
        ring = o['footprint']
        total = o['size'][1]
        eaves = o.get('eaves', total * 0.7)
        base = o.get('foundation', 0)
        if base > 0.1:
            prism(ring, y - base - 0.5, y, STONE, top=False)
        wall = PLASTER if c == 'building' else (172, 166, 152)
        roof = ROOFS.get(o.get('roof', 'slate'), ROOFS['slate'])
        prism(ring, y - 0.3, y + eaves, wall, top=False)
        long, _, short = o['size']
        top = y + total
        if len(ring) == 4 or poly_area(ring) > 0.85 * long * short:      # gable along the long side
            t = math.radians(o['yaw'])
            ax, az = math.cos(t) * long / 2, -math.sin(t) * long / 2
            bx, bz = math.sin(t) * short / 2, math.cos(t) * short / 2
            E = [(x - ax - bx, z - az - bz), (x + ax - bx, z + az - bz), (x + ax + bx, z + az + bz), (x - ax + bx, z - az + bz)]
            R = [(x - ax, z - az), (x + ax, z + az)]
            e = [B(p[0], y + eaves, p[1]) for p in E]
            rg = [B(p[0], top, p[1]) for p in R]
            face(roof, [e[0], e[1], rg[1], rg[0]])
            face(roof, [e[2], e[3], rg[0], rg[1]])
            face(wall, [e[1], e[2], rg[1]])
            face(wall, [e[3], e[0], rg[0]])
        else:                                                             # hipped, following the outline
            up = [(x + (px_ - x) * 0.55, z + (pz_ - z) * 0.55) for px_, pz_ in ring]
            for i in range(len(ring)):
                j = (i + 1) % len(ring)
                face(roof, [B(ring[i][0], y + eaves, ring[i][1]), B(ring[j][0], y + eaves, ring[j][1]),
                            B(up[j][0], top, up[j][1]), B(up[i][0], top, up[i][1])])
            face(roof, [B(px_, top, pz_) for px_, pz_ in up])
    elif c == 'tower':
        r, h = o['size'][0] / 2, o['size'][1]
        ring = [(x + r * math.cos(a), z + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 13)[:-1]]
        prism(ring, y - o.get('foundation', 0) - 0.5, y + h, STONE)
        for i in range(12):
            a, b = ring[i], ring[(i + 1) % 12]
            face(ROOFS['slate'], [B(a[0], y + h, a[1]), B(b[0], y + h, b[1]), B(x, y + h + r * 0.9, z)])
    elif c == 'wall':
        h, w = o['size'][1], o['width'] * 0.4
        for a, b in zip(o['path'], o['path'][1:]):
            d = math.hypot(b[0] - a[0], b[2] - a[2]) or 1
            nx, nz = -(b[2] - a[2]) / d * w / 2, (b[0] - a[0]) / d * w / 2
            q = [(a[0] + nx, a[1], a[2] + nz), (b[0] + nx, b[1], b[2] + nz), (b[0] - nx, b[1], b[2] - nz), (a[0] - nx, a[1], a[2] - nz)]
            lo, hi = [B(p[0], p[1] - 2, p[2]) for p in q], [B(p[0], p[1] + h, p[2]) for p in q]
            face(STONE, hi)
            for i in range(4):
                face(STONE, [lo[i], lo[(i + 1) % 4], hi[(i + 1) % 4], hi[i]])
    elif c == 'bridge':
        for a, b in zip(o['path'], o['path'][1:]):
            d = math.hypot(b[0] - a[0], b[2] - a[2]) or 1
            nx, nz = -(b[2] - a[2]) / d * o['width'] / 2, (b[0] - a[0]) / d * o['width'] / 2
            face((160, 146, 124), [B(a[0] + nx, a[1] + .3, a[2] + nz), B(b[0] + nx, b[1] + .3, b[2] + nz),
                                   B(b[0] - nx, b[1] + .3, b[2] - nz), B(a[0] - nx, a[1] + .3, a[2] - nz)])
    elif c == 'yard_item' and k.startswith('foliage') and 'footprint' not in o and 'path' not in o:
        r = min(max(o['size'][0] / 2, 0.8), 3.5)
        g = ground(x, z)
        ring = [(x + r * math.cos(a), z + r * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 7)[:-1]]
        for i in range(6):
            a, b = ring[i], ring[(i + 1) % 6]
            face((66, 96, 52), [B(a[0], g + r * .5, a[1]), B(b[0], g + r * .5, b[1]), B(x, g + r * 3, z)])
            face((66, 96, 52), [B(b[0], g + r * .5, b[1]), B(a[0], g + r * .5, a[1]), B(x, g, z)])

for i, (rgb, (v, f)) in enumerate(batches.items()):
    me = bpy.data.meshes.new('b%d' % i)
    me.from_pydata(v, [], f)
    me.materials.append(mat(rgb, 0.25 if rgb == WATER else 0.9))
    bpy.context.collection.objects.link(bpy.data.objects.new('b%d' % i, me))

# ---- light and cameras
sc = bpy.context.scene
sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN'))
sun.data.energy = 3.5
sun.data.color = (1, 0.95, 0.85)
sun.data.angle = 0.02
sun.rotation_euler = (math.radians(52), 0, math.radians(-35))
sc.collection.objects.link(sun)
sc.world = bpy.data.worlds.new('w')
sc.world.use_nodes = True
bg = sc.world.node_tree.nodes['Background']
bg.inputs['Color'].default_value = (0.45, 0.6, 0.85, 1)
bg.inputs['Strength'].default_value = 0.7
sc.view_settings.view_transform = 'Standard'
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
cam.data.clip_end = 8000
sc.collection.objects.link(cam)
sc.camera = cam
sc.render.engine = 'BLENDER_EEVEE'
sc.render.resolution_x, sc.render.resolution_y = 1600, 900

houses = np.array([[o['pos'][0], o['pos'][2]] for o in O if o['category'] == 'building'])
mid = np.median(houses, axis=0)
mid_y = ground(*mid)


def shoot(name, eye, target, lens):
    cam.location = Vector(B(*eye))
    cam.rotation_euler = (Vector(B(*target)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    sc.render.filepath = os.path.join(out, name)
    bpy.ops.render.render(write_still=True)


shoot('aerial.png', (mid[0] + 230, mid_y + 300, mid[1] + 390), (mid[0], mid_y, mid[1]), 35)
eye = (mid[0] - 150, mid[1] + 130)
shoot('ground.png', (eye[0], ground(*eye) + 28, eye[1]), (mid[0], mid_y + 4, mid[1]), 30)
