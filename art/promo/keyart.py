"""Key art for the Roblox page, rendered from the game's own meshes (art/blender/*.fbx).

blender -b --python art/promo/keyart.py -- <shot> <width> <height> <samples> <out.png>
shots: hero, winter, ranch (thumbnails 16:9), icon (1:1), community (1:1), cover (wide)
Axes: X right, Y away from the camera, Z up. A slime is 1 unit wide, stands on z=0 and looks at -Y.
"""
import math, os, random, sys
import bpy
from mathutils import Vector, Matrix, Euler, noise

args = sys.argv[sys.argv.index("--") + 1:]
SHOT, WIDTH, HEIGHT, SAMPLES, OUT = args[0], int(args[1]), int(args[2]), int(args[3]), args[4]
ROOT = os.path.dirname(os.path.abspath(__file__))
random.seed(11)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
for f in ("slime_models", "world_models"):
    bpy.ops.import_scene.fbx(filepath=os.path.join(ROOT, "..", "blender", f + ".fbx"))
MESH = {o.name: o.data for o in list(bpy.data.objects)}
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
ASPECT = {"antler": (0.83, 0.558, 1), "star": (1, 0.344, 0.951), "hat": (1, 1, 0.405), "shroom": (1, 1, 0.479),
          "pine": (0.985, 1, 0.952), "pinesnow": (0.857, 0.87, 1), "frosttree": (0.859, 0.789, 1), "fern": (0.883, 0.942, 1),
          "icecluster": (0.867, 0.837, 1)}


def rgb(h, a=1.0):
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c) + (a,)


MATS = {}


def mat(color, kind="soft", strength=1.0):
    key = (color, kind, strength)
    if key in MATS:
        return MATS[key]
    m = bpy.data.materials.new(f"{kind}_{color}")
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    c = rgb(color)
    b.inputs["Base Color"].default_value = c
    b.inputs["Roughness"].default_value = 0.55
    if kind == "jelly":
        b.inputs["Roughness"].default_value = 0.16
        b.inputs["Subsurface Weight"].default_value = 0.85
        b.inputs["Subsurface Radius"].default_value = (0.5 * c[0] + 0.15, 0.5 * c[1] + 0.15, 0.5 * c[2] + 0.15)
        b.inputs["Subsurface Scale"].default_value = 0.35
        b.inputs["Coat Weight"].default_value = 0.8
        b.inputs["Coat Roughness"].default_value = 0.05
        b.inputs["Emission Color"].default_value = c
        b.inputs["Emission Strength"].default_value = 0.2
    elif kind == "gloss":
        b.inputs["Roughness"].default_value = 0.18
        b.inputs["Coat Weight"].default_value = 0.6
    elif kind == "metal":
        b.inputs["Metallic"].default_value = 0.85
        b.inputs["Roughness"].default_value = 0.28
    elif kind == "glass":
        b.inputs["Roughness"].default_value = 0.02
        b.inputs["Transmission Weight"].default_value = 1.0
        b.inputs["IOR"].default_value = 1.12
        b.inputs["Coat Weight"].default_value = 1.0
        b.inputs["Coat Roughness"].default_value = 0.02
    elif kind == "glow":
        b.inputs["Emission Color"].default_value = c
        b.inputs["Emission Strength"].default_value = strength
    elif kind == "ghost":
        b.inputs["Emission Color"].default_value = c
        b.inputs["Emission Strength"].default_value = strength
        b.inputs["Alpha"].default_value = 0.2
    MATS[key] = m
    return m


def link(obj, parent=None, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1), material=None):
    scene.collection.objects.link(obj)
    obj.parent = parent
    obj.location, obj.rotation_euler, obj.scale = loc, rot, scale
    if material:
        obj.data.materials.clear()
        obj.data.materials.append(material)
    return obj


def use(key, parent, loc, dims, material, rot=(0, 0, 0)):
    o = bpy.data.objects.new(key, MESH[key].copy())
    link(o, parent, loc, rot, dims, material)
    for p in o.data.polygons:
        p.use_smooth = key not in ("crystal", "icecluster", "geode", "star")
    return o


_ball = None


def ball(parent, loc, dims, material, rot=(0, 0, 0)):
    global _ball
    if _ball is None:
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, segments=48, ring_count=24)
        tmp = bpy.context.object
        _ball = tmp.data
        for p in _ball.polygons:
            p.use_smooth = True
        bpy.data.objects.remove(tmp)
    return link(bpy.data.objects.new("ball", _ball.copy()), parent, loc, rot, dims, material)


def lathe(parent, profile, material, loc=(0, 0, 0), rot=(0, 0, 0), seg=64):
    verts, faces = [], []
    for r, z in profile:
        for s in range(seg):
            t = s / seg * math.tau
            verts.append((math.cos(t) * r, math.sin(t) * r, z))
    for i in range(len(profile) - 1):
        for s in range(seg):
            a, b = i * seg + s, i * seg + (s + 1) % seg
            faces.append((a, b, b + seg, a + seg))
    me = bpy.data.meshes.new("lathe")
    me.from_pydata(verts, [], faces)
    for p in me.polygons:
        p.use_smooth = True
    o = link(bpy.data.objects.new("lathe", me), parent, loc, rot, (1, 1, 1), material)
    bev = o.modifiers.new("e", "EDGE_SPLIT")
    bev.split_angle = math.radians(40)
    return o


def tube(points, radius, material, parent=None, taper=None):
    cu = bpy.data.curves.new("tube", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = radius
    cu.bevel_resolution = 6
    sp = cu.splines.new("NURBS")
    sp.points.add(len(points) - 1)
    for i, p in enumerate(points):
        sp.points[i].co = (*p, 1)
        sp.points[i].radius = taper(i / (len(points) - 1)) if taper else 1
    sp.use_endpoint_u = True
    sp.order_u = 4
    o = bpy.data.objects.new("tube", cu)
    scene.collection.objects.link(o)
    o.parent = parent
    cu.materials.append(material)
    return o


def root(loc, size, yaw=0, pitch=0, roll=0, stretch=1.0):
    e = bpy.data.objects.new("rig", None)
    scene.collection.objects.link(e)
    w = 1 / math.sqrt(stretch)
    e.location, e.scale = loc, (size * w, size * w, size * stretch)
    e.rotation_euler = (math.radians(pitch), math.radians(roll), math.radians(yaw))
    return e


H, CZ = 0.86, 0.43
INK = "2B2140"


def front(x, z):
    return -0.5 * math.sqrt(max(1 - (x / 0.5) ** 2 - ((z - CZ) / (H / 2)) ** 2, 0))


def face(r, mood="joy", ez=0.47, look=0.0):
    ink, white = mat(INK, "gloss"), mat("FFFFFF", "glow", 1.2)
    for side in (-1, 1):
        x, z = side * 0.17 + look * 0.03, ez
        y = front(x, z)
        if mood == "laugh" or (mood == "wink" and side > 0):
            # прищуренный счастливый глаз: дуга
            pts = [(x + math.cos(a) * 0.075, front(x + math.cos(a) * 0.075, z) - 0.012, z - 0.03 + math.sin(a) * 0.075) for a in [math.pi * k / 8 for k in range(9)]]
            tube(pts, 0.017, ink, r)
        else:
            ball(r, (x, y + 0.02, z), (0.165, 0.1, 0.25), ink)
            ball(r, (x - 0.025 + look * 0.01, y - 0.03, z + 0.06), (0.07, 0.04, 0.078), white)
            ball(r, (x + 0.032, y - 0.025, z - 0.055), (0.036, 0.03, 0.036), white)
        ball(r, (side * 0.3, front(side * 0.3, 0.35) + 0.012, 0.35), (0.13, 0.04, 0.07), mat("FF8F86", "soft"), (0, 0, side * 0.6))
    mz = ez - 0.15
    if mood in ("joy", "laugh"):
        ball(r, (0, front(0, mz) + 0.012, mz - 0.01), (0.19, 0.07, 0.15), mat("7A2B3A"))
        ball(r, (0, front(0, mz) - 0.008, mz - 0.048), (0.12, 0.05, 0.06), mat("FF7F8C"))
    else:
        pts = [(x, front(x, mz) - 0.008, mz - 0.03 + (x / 0.075) ** 2 * 0.032) for x in [(-0.075 + 0.015 * k) for k in range(11)]]
        tube(pts, 0.014, ink, r)
    g = ball(r, (-0.25, front(-0.25, 0.67) + 0.02, 0.67), (0.16, 0.05, 0.075), mat("FFFFFF", "glow", 0.9), (math.radians(-30), math.radians(-28), 0))
    return g


def slime(color, loc, size, **k):
    mood, look = k.pop("mood", "joy"), k.pop("look", 0)
    ez = k.pop("ez", 0.47)
    r = root(loc, size, **k)
    use("body", r, (0, 0, CZ), (1, 1, H), mat(color, "jelly"))
    face(r, mood, ez, look)
    return r


def button(loc, size, **k):
    """Button, the guide: matches client/UI/GuidePuppet."""
    r = slime("FFD23A", loc, size, **k)
    use("hat", r, (0, 0.05, 0.97), (1.2, 1.2, 0.47), mat("9A6232"))
    lathe(r, [(0.325, 0), (0.34, 0.03), (0.33, 0.1), (0.31, 0.12)], mat("D94F45"), (0, 0.05, 0.87))
    lathe(r, [(0, 0.035), (0.085, 0.035), (0.1, 0.02), (0.1, 0)], mat("8FE3FF", "gloss"), (0, -0.28, 0.94), (math.radians(80), 0, 0))
    for dx, dz in ((-0.03, 0.03), (0.03, 0.03), (-0.03, -0.03), (0.03, -0.03)):
        ball(r, (dx, -0.316, 0.945 + dz), (0.03, 0.02, 0.03), mat(INK))
    use("leaf", r, (0.33, 0.1, 1.12), (0.1, 0.18, 0.36), mat("7CCB5A"), (0.2, math.radians(34), 0))
    lathe(r, [(0.44, 0.1), (0.505, 0.12), (0.52, 0.16), (0.5, 0.2), (0.45, 0.22)], mat("3FB2C9"))
    for i, (x, y, z) in enumerate(((0.36, 0.42, 0.24), (0.5, 0.62, 0.3), (0.6, 0.84, 0.4))):
        ball(r, (x, y, z), (0.2, 0.34, 0.11), mat("3FB2C9" if i % 2 == 0 else "2F9AB3"), (0.3, 0.2, -0.5))
    for s in (-1, 1):
        ball(r, (s * 0.22, -0.18, 0.05), (0.25, 0.3, 0.13), mat("F4A52A", "jelly"))
    return r


def mossbun(loc, size, **k):
    r = slime("6FD05A", loc, size, **k)
    ball(r, (0, 0.04, 0.82), (0.84, 0.84, 0.24), mat("3F9A35"))
    for i in range(46):
        a, d = random.random() * math.tau, math.sqrt(random.random()) * 0.4
        ball(r, (math.cos(a) * d, 0.04 + math.sin(a) * d, 0.93 - d * d * 0.5), (0.09, 0.09, 0.07), mat(random.choice(("4FB040", "3F9A35", "68C752"))))
    for s in (-1, 1):
        use("leaf", r, (s * 0.27, 0.05, 1.05), (0.17, 0.3, 0.5), mat("6CC45E"), (0, math.radians(s * 25), 0))
    return r


def petalpuff(loc, size, **k):
    r = slime("FFA3CB", loc, size, **k)
    for i in range(6):
        a = i / 6 * math.tau
        ball(r, (math.cos(a) * 0.19, math.sin(a) * 0.19, 0.9), (0.33, 0.18, 0.08), mat("FF6FA6" if i % 2 else "FFD6E6"), (0, math.radians(-20), a))
    ball(r, (0, 0, 0.94), (0.18, 0.18, 0.12), mat("FFD23F"))
    return r


def frostfawn(loc, size, **k):
    r = slime("86E3DA", loc, size, **k)
    for s in (-1, 1):
        dx, dy, dz = (v * 0.66 for v in ASPECT["antler"])
        use("antler", r, (s * (0.12 + dx * 0.42), 0.06, 0.84 + dz * 0.42), (dx, dy, dz), mat("E4FBFF", "glow", 0.35), (0, 0, 0 if s > 0 else math.pi))
        ball(r, (s * 0.46, 0.04, 0.75), (0.36, 0.1, 0.17), mat("A8EBDF", "jelly"), (0, math.radians(-s * 14), 0))
    return r


def globelin(loc, size, **k):
    r = slime("7FCBF2", loc, size, **k)
    ball(r, (0, 0, 0.5), (1.34, 1.34, 1.32), mat("F4FDFF", "glass"))
    lathe(r, [(0, -0.2), (0.56, -0.2), (0.6, -0.14), (0.6, -0.02), (0.54, 0.02), (0, 0.02)], mat("8A5A40"))
    for i in range(14):
        a, b = random.random() * math.tau, random.uniform(0.2, 1.3)
        ball(r, (math.cos(a) * 0.57 * math.sin(b), math.sin(a) * 0.57 * math.sin(b), 0.5 + math.cos(b) * 0.57), (0.05,) * 3, mat("FFFFFF", "glow", 1.5))
    return r


def lumi(loc, size, **k):
    r = slime("B79BFF", loc, size, **k)
    for s in (-1, 1):
        tube([(s * 0.12, 0, 0.8), (s * 0.2, 0, 1.02), (s * 0.3, -0.04, 1.14)], 0.018, mat("7B5FD0"), r)
        ball(r, (s * 0.31, -0.04, 1.17), (0.13,) * 3, mat("FFF0A0", "glow", 6))
    return r


def magma(loc, size, **k):
    r = slime("FF6A35", loc, size, **k)
    use("flame", r, (0, 0.02, 1.05), (0.34, 0.34, 0.52), mat("FFC03A", "glow", 2.2))
    return r


def vacuum(loc, rot, size):
    """Stylized vacuum: muzzle looks along local +Z."""
    e = root(loc, size)
    e.rotation_mode = "QUATERNION"
    e.rotation_quaternion = rot
    purple, deep, gold, dark = mat("8F6BFF", "gloss"), mat("5B3FC4", "gloss"), mat("FFC93C", "gloss"), mat("2E2545", "gloss")
    lathe(e, [(0, -1.5), (0.34, -1.48), (0.46, -1.3), (0.5, -0.9), (0.5, -0.2), (0.42, 0.0), (0.34, 0.1)], purple)
    lathe(e, [(0.52, -0.95), (0.56, -0.92), (0.56, -0.78), (0.52, -0.75)], gold)
    lathe(e, [(0.52, -0.32), (0.555, -0.3), (0.555, -0.18), (0.5, -0.15)], gold)
    lathe(e, [(0.3, 0.05), (0.33, 0.12), (0.3, 0.2), (0.33, 0.28), (0.3, 0.36), (0.33, 0.44), (0.3, 0.52)], dark)
    lathe(e, [(0.3, 0.5), (0.36, 0.6), (0.48, 0.85), (0.72, 1.2), (0.78, 1.24), (0.8, 1.32), (0.74, 1.36), (0.66, 1.3), (0.42, 0.86), (0.28, 0.6)], deep)
    lathe(e, [(0.76, 1.2), (0.86, 1.24), (0.88, 1.34), (0.8, 1.42), (0.72, 1.36)], gold)
    ball(e, (0, 0, 0.75), (0.5, 0.5, 0.2), mat("8FF6FF", "glow", 7))
    # бак со слаймом
    tank = root((0, -0.62, -0.55), 1)
    tank.parent = e
    lathe(tank, [(0, -0.42), (0.3, -0.42), (0.34, -0.36), (0.34, 0.36), (0.3, 0.42), (0, 0.42)], mat("DDF8FF", "glass"))
    for z in (-0.44, 0.44):
        lathe(tank, [(0, -0.07), (0.34, -0.07), (0.38, -0.03), (0.38, 0.03), (0.34, 0.07), (0, 0.07)], gold, (0, 0, z))
    return e, tank


def ground_height(x, y):
    h = 0.35 * noise.noise(Vector((x * 0.11, y * 0.11, 3))) + 0.12 * noise.noise(Vector((x * 0.4, y * 0.4, 9)))
    return h * min(1, max(0, (y + 9) / 8)) + max(0, y - 10) * 0.05


def meadow(grass=True, color="57B33C"):
    n, span = 150, 60
    verts = []
    for j in range(n + 1):
        for i in range(n + 1):
            x, y = (i / n - 0.5) * span * 1.3, -10 + j / n * span
            verts.append((x, y, ground_height(x, y)))
    faces = [(j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i) for j in range(n) for i in range(n)]
    me = bpy.data.meshes.new("ground")
    me.from_pydata(verts, [], faces)
    for p in me.polygons:
        p.use_smooth = True
    o = link(bpy.data.objects.new("ground", me), material=mat(color))
    if not grass:
        return o
    # травинки: пучки-лепестки, гуще у камеры
    blade = bpy.data.meshes.new("blade")
    vs, fs = [], []
    for b in range(5):
        a = b / 5 * math.tau + random.random()
        lean, w, hh = random.uniform(0.05, 0.13), 0.022, random.uniform(0.2, 0.36)
        c, s = math.cos(a), math.sin(a)
        base = len(vs)
        vs += [(-s * w, c * w, 0), (s * w, -c * w, 0), (c * lean * 0.5 + s * w * 0.8, s * lean * 0.5 - c * w * 0.8, hh * 0.6), (c * lean * 0.5 - s * w * 0.8, s * lean * 0.5 + c * w * 0.8, hh * 0.6), (c * lean * 1.4, s * lean * 1.4, hh)]
        fs += [(base, base + 1, base + 2, base + 3), (base + 3, base + 2, base + 4)]
    blade.from_pydata(vs, [], fs)
    shades = []
    for col in ("6CCB45", "55B838", "83D955", "4AA834"):
        m = blade.copy()
        m.materials.append(mat(col))
        shades.append(m)
    for _ in range(16000):
        y = -8 + (random.random() ** 1.7) * 34
        x = random.uniform(-1, 1) * (9 + (y + 8) * 0.8)
        t = bpy.data.objects.new("tuft", random.choice(shades))
        scene.collection.objects.link(t)
        t.location = (x, y, ground_height(x, y) - 0.02)
        k = random.uniform(0.7, 1.35)
        t.scale, t.rotation_euler = (k, k, k), (0, 0, random.random() * 6.28)
    for _ in range(170):
        y = -6 + (random.random() ** 1.5) * 20
        x = random.uniform(-1, 1) * (8 + (y + 6) * 0.7)
        z = ground_height(x, y)
        col = random.choice(("FFFFFF", "FFD95A", "FF9CC6", "C9A9FF"))
        tube([(x, y, z), (x, y, z + 0.32)], 0.012, mat("4AA834"))
        for i in range(5):
            a = i / 5 * math.tau
            ball(None, (x + math.cos(a) * 0.055, y + math.sin(a) * 0.055, z + 0.34), (0.1, 0.06, 0.03), mat(col), (0, 0, a))
        ball(None, (x, y, z + 0.35), (0.055, 0.055, 0.045), mat("FFC93C"))
    return o


def mountain(x, y, w, h, color, cap=None, seed=0, crater=False):
    n = 60
    verts, faces, capf = [], [], []
    for j in range(n + 1):
        for i in range(n + 1):
            u, v = i / n * 2 - 1, j / n * 2 - 1
            d = math.sqrt(u * u + v * v)
            k = max(0, 1 - d) ** 1.25
            k += 0.16 * k ** 0.5 * noise.noise(Vector((u * 4 + seed, v * 4, seed))) if k > 0 else 0
            if crater:
                k = min(k, 0.78 - max(0, 0.2 - d) * 0.9)
            verts.append((x + u * w, y + v * w, max(k, 0) * h - 0.5))
    for j in range(n):
        for i in range(n):
            f = (j * (n + 1) + i, j * (n + 1) + i + 1, (j + 1) * (n + 1) + i + 1, (j + 1) * (n + 1) + i)
            faces.append(f)
    me = bpy.data.meshes.new("mountain")
    me.from_pydata(verts, [], faces)
    o = link(bpy.data.objects.new("mountain", me), material=mat(color))
    if cap:
        me.materials.append(mat(cap))
        for p in me.polygons:
            c = p.center
            if c.z > h * (0.42 + 0.1 * noise.noise(Vector((c.x * 0.6, c.y * 0.6, seed)))):
                p.material_index = 1
    return o


def tree(x, y, s, color="58B840"):
    z = ground_height(x, y)
    tube([(x, y, z - 0.2), (x + 0.05 * s, y, z + 0.7 * s), (x, y, z + 1.4 * s)], 0.16 * s, mat("8A5A3A"))
    for dx, dy, dz, k in ((0, 0, 1.9, 1.5), (-0.55, 0.1, 1.5, 1.05), (0.6, 0, 1.55, 1.1), (0.1, -0.35, 1.45, 1.0), (0.15, 0, 2.45, 0.95)):
        ball(None, (x + dx * s, y + dy * s, z + dz * s), (k * s, k * s, k * 0.88 * s), mat(color))


def shroom(x, y, s, color, glow):
    z = ground_height(x, y)
    tube([(x, y, z - 0.2), (x + 0.08 * s, y, z + 0.6 * s), (x, y, z + 1.15 * s)], 0.13 * s, mat("E9DBFF"))
    use("shroom", None, (x, y, z + 1.3 * s), (1.7 * s, 1.7 * s, 0.82 * s), mat(color, "glow", glow))
    for i in range(7):
        a, d = i * 2.4, 0.25 + 0.06 * i
        ball(None, (x + math.cos(a) * d * s, y + math.sin(a) * d * s, z + (1.69 - d * d * 0.75) * s), (0.17 * s, 0.17 * s, 0.08 * s), mat("F7EEFF", "glow", 1.4))


def pine(x, y, s):
    z = ground_height(x, y)
    tube([(x, y, z - 0.3), (x, y, z + 0.5 * s)], 0.12 * s, mat("6B4632"))
    ax, ay, az = ASPECT["pine"]
    use("pine", None, (x, y, z + 1.35 * s), (ax * 1.9 * s, ay * 1.9 * s, az * 2.2 * s), mat("2F8B78"))
    ax, ay, az = ASPECT["pinesnow"]
    use("pinesnow", None, (x, y, z + 1.43 * s), (ax * 2.05 * s, ay * 2.05 * s, az * 2.1 * s), mat("F3FAFF"))


def cloud(x, y, z, s):
    for dx, dz, k in ((-2.2, 0, 1.3), (-1.1, 0.35, 1.9), (0.1, 0.75, 2.5), (1.3, 0.3, 1.9), (2.3, 0, 1.3), (0.4, -0.05, 2.2), (-0.7, -0.05, 2.0)):
        ball(None, (x + dx * s, y + random.uniform(-0.3, 0.3) * s, z + dz * s), (k * s, k * 0.8 * s, k * 0.72 * s), mat("FFFFFF", "glow", 0.25))


def aurora(y=46, z0=13):
    for k, (c1, sh) in enumerate((("5BFFC0", 0), ("7BD6FF", 2.2), ("B98CFF", 4.1))):
        verts, faces = [], []
        n = 90
        for i in range(n + 1):
            u = i / n
            x = (u - 0.5) * 130 + sh
            yy = y + math.sin(u * 16 + k * 2) * 2.5
            zz = z0 + k * 1.9 + math.sin(u * 12 + k) * 1.6
            verts += [(x, yy, zz), (x, yy, zz + 5)]
        faces = [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(n)]
        me = bpy.data.meshes.new("aurora")
        me.from_pydata(verts, [], faces)
        uv = me.uv_layers.new()
        for p in me.polygons:
            for li in p.loop_indices:
                v = me.loops[li].vertex_index
                uv.data[li].uv = ((v // 2) / n, v % 2)
        m = bpy.data.materials.new("aurora")
        m.use_nodes = True
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (0, 0, 0, 1)
        b.inputs["Emission Color"].default_value = rgb(c1)
        b.inputs["Emission Strength"].default_value = 1.6
        tc, sep, ramp = nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeSeparateXYZ"), nt.nodes.new("ShaderNodeValToRGB")
        ramp.color_ramp.elements[0].color = (0, 0, 0, 1)
        ramp.color_ramp.elements[0].position = 0
        e = ramp.color_ramp.elements.new(0.16)
        e.color = (0.55, 0.55, 0.55, 1)
        ramp.color_ramp.elements[-1].color = (0, 0, 0, 1)
        nt.links.new(tc.outputs["UV"], sep.inputs[0])
        nt.links.new(sep.outputs["Y"], ramp.inputs[0])
        nt.links.new(ramp.outputs["Color"], b.inputs["Alpha"])
        link(bpy.data.objects.new("aurora", me), material=m)


def sky(top, mid, low, strength=1.0):
    w = bpy.data.worlds.new("sky")
    scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    tc, sep, ramp = nt.nodes.new("ShaderNodeTexCoord"), nt.nodes.new("ShaderNodeSeparateXYZ"), nt.nodes.new("ShaderNodeValToRGB")
    el = ramp.color_ramp.elements
    el[0].position, el[0].color = 0.0, rgb(low)
    el[1].position, el[1].color = 0.55, rgb(top)
    m = el.new(0.2)
    m.color = rgb(mid)
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs["Z"], ramp.inputs[0])
    nt.links.new(ramp.outputs["Color"], nt.nodes["Background"].inputs[0])
    nt.nodes["Background"].inputs[1].default_value = strength


def sun(rot, color, energy, angle=3):
    l = bpy.data.lights.new("sun", "SUN")
    l.energy, l.color, l.angle = energy, rgb(color)[:3], math.radians(angle)
    o = bpy.data.objects.new("sun", l)
    scene.collection.objects.link(o)
    o.rotation_euler = [math.radians(v) for v in rot]


def area(loc, target, size, color, energy):
    l = bpy.data.lights.new("area", "AREA")
    l.energy, l.color, l.size = energy, rgb(color)[:3], size
    o = bpy.data.objects.new("area", l)
    scene.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()


def camera(loc, target, lens, focus=None, fstop=4):
    c = bpy.data.cameras.new("cam")
    o = bpy.data.objects.new("cam", c)
    scene.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    c.lens = lens
    c.clip_end = 500
    if focus:
        c.dof.use_dof = True
        c.dof.focus_distance = focus
        c.dof.aperture_fstop = fstop
    scene.camera = o


def swirl(a, b, r0, r1, turns, color, phase, width, strength=2.2):
    """Suction ribbon from the muzzle a to the open end b."""
    a, b = Vector(a), Vector(b)
    axis = b - a
    q = axis.to_track_quat("Z", "Y")
    pts = []
    n = 70
    for i in range(n + 1):
        u = i / n
        ang = phase + u * turns * math.tau
        rr = r0 + (r1 - r0) * u
        pts.append(a + q @ Vector((math.cos(ang) * rr, math.sin(ang) * rr, u * axis.length)))
    tube(pts, width, mat(color, "ghost", strength), None, lambda u: math.sin(min(u * 1.15, 1) * math.pi) ** 0.7 + 0.02)


def sparkles(center, spread, count):
    for _ in range(count):
        p = Vector(center) + Vector((random.gauss(0, spread[0]), random.gauss(0, spread[1]), random.gauss(0, spread[2])))
        s = random.uniform(0.05, 0.16)
        use("star", None, p, (s, s * 0.35, s), mat(random.choice(("FFF3B0", "BFFBFF", "FFFFFF")), "glow", 5), (0, random.random() * 3, random.uniform(-0.5, 0.5)))


def world(hero=True):
    meadow()
    sky("1F5FD8", "58B6FF", "D9F1FF", 0.85)
    sun((52, 12, -38), "FFDCA0", 4.4)
    area((-9, -9, 7), (0, 0, 1.5), 8, "BFD8FF", 420)
    area((7, 9, 7), (0, 0, 2), 6, "FFB56B", 700)  # контровой
    # центр и левее: снежные пики под сиянием; справа вулкан; слева лес Gloomwood
    mountain(-5, 46, 15, 17, "7C8FC9", "F4FAFF", 2)
    mountain(9, 54, 17, 14, "8A9BD2", "F4FAFF", 5)
    mountain(-20, 50, 16, 12, "7A79C4", "EDF4FF", 8)
    mountain(21.5, 40, 13, 14.5, "7A3B3B", None, 4, True)
    ball(None, (21.5, 40, 10.6), (5.4, 5.4, 0.9), mat("FF7A1F", "glow", 5))
    for i, (dx, l) in enumerate(((-1.2, 5.5), (0.7, 7.5), (2.1, 4))):
        tube([(21.5 + dx, 37.2, 10.9), (21.5 + dx * 1.5, 35.4, 10.2 - l * 0.35), (21.5 + dx * 2.0, 33.2, 10.0 - l)], 0.42, mat("FF8A2A", "glow", 5))
    for dx, dz, k in ((0, 1.2, 2.6), (0.9, 2.6, 3.0), (-0.2, 3.4, 2.4), (2.2, 4.0, 3.4), (1.0, 4.9, 2.8), (3.6, 5.6, 3.6)):
        ball(None, (21.5 + dx, 41, 11.5 + dz), (k, k, k * 0.85), mat("C9A9C0"))
    aurora()
    for x, y, s in ((-13, 15, 1.9), (-9.6, 18, 2.4), (-16.5, 19, 2.8), (-11.8, 23, 2.6), (-7.6, 25, 1.9), (-19, 25, 3)):
        shroom(x, y, s, random.choice(("9B6BFF", "7C5CF0", "C07BFF")), 0.55)
    for x, y, s in ((-2.5, 27, 1.5), (0.5, 29, 1.8), (3.2, 27, 1.5), (6, 30, 1.9), (-5, 31, 1.9), (9.2, 28, 1.6)):
        pine(x, y, s)
    for x, y, s in ((13, 17, 1.8), (16.8, 20, 2.1), (10.8, 22, 1.7), (20, 18, 2.0)):
        tree(x, y, s, random.choice(("63C244", "52B038", "78CE4E")))
    for x, y, z, s in ((-14, 40, 15.5, 1.7), (13, 44, 16.5, 1.9), (1, 48, 20, 1.5)):
        cloud(x, y, z, s)


def stream(a, b, u, offset=(0, 0, 0)):
    return Vector(a).lerp(Vector(b), u) + Vector(offset)


if SHOT in ("hero", "cover"):
    world()
    muzzle_dir = Vector((-0.78, 0.05, 0.60)).normalized()
    base = Vector((3.75, -2.1, 1.45))
    aim = muzzle_dir.to_track_quat("Z", "Y")
    # бак смотрит на зрителя и вверх: слайм внутри должен быть виден
    best = max(range(0, 360, 5), key=lambda g: (aim @ Euler((0, 0, math.radians(g))).to_quaternion() @ Vector((0, -1, 0))).dot(Vector((-0.1, -0.7, 0.75))))
    e, tank = vacuum(base, aim @ Euler((0, 0, math.radians(best))).to_quaternion(), 1.25)
    t = slime("FF9BD0", (0, 0, 0), 0.5, mood="laugh")
    t.parent, t.location = tank, (0, 0, -0.2)
    mouth = base + muzzle_dir * 1.72
    far = mouth + Vector((-5.3, 3.0, 2.6))
    for k, c in enumerate(("7FF2FF", "C8FDFF", "9AF0FF")):
        swirl(mouth, far, 0.55, 1.5, 1.15, c, 0.6 + k * math.tau / 3, 0.15, 1.5)
    button((-2.85, -3.4, 0.5), 2.3, yaw=12, roll=-7, mood="wink", stretch=1.05)
    mossbun(stream(mouth, far, 0.2, (0, -0.2, 0.1)), 1.25, yaw=-18, roll=26, pitch=-8, stretch=1.08)
    petalpuff(stream(mouth, far, 0.53, (0.15, -0.2, 0.25)), 1.35, yaw=10, roll=-24, pitch=8, mood="laugh")
    globelin(stream(mouth, far, 0.8, (-0.75, 0, -0.7)), 1.25, yaw=14, roll=14)
    magma(stream(mouth, far, 1.05, (0.7, 0.4, 0.35)), 1.1, yaw=-6, roll=20)
    frostfawn((0.35, -1.6, ground_height(0.35, -1.6)), 1.25, yaw=-14, mood="joy", look=1)
    lumi((-5.6, 0.4, ground_height(-5.6, 0.4)), 1.5, yaw=24, mood="laugh")
    sparkles(stream(mouth, far, 0.5), (2.2, 1, 1.3), 34)
    camera((0, -13.2, 2.5), (0, 0, 2.75) if SHOT == "hero" else (0, 0, 2.5), 35 if SHOT == "hero" else 24, 10, 5.6)
elif SHOT == "winter":
    meadow(False, "E9F3FF")
    sky("0B1140", "2A2C86", "6C6FD0", 0.75)
    sun((48, 18, -30), "B9CCFF", 2.0)
    area((-8, -8, 7), (0, 0, 1.5), 7, "A9C6FF", 520)
    area((6, 8, 6), (0, 0, 2), 6, "63F5D0", 900)
    for m in ((-14, 44, 16, 15, 2), (3, 52, 18, 18, 5), (20, 46, 16, 14, 8)):
        mountain(m[0], m[1], m[2], m[3], "4A4FA0", "E6EEFF", m[4])
    aurora(44, 12)
    for _ in range(90):
        a = (random.uniform(-34, 34), 58, random.uniform(9, 34))
        ball(None, a, (0.13,) * 3, mat("FFFFFF", "glow", 5))
    for x, y, k in ((-9, 12, 2.3), (-12.5, 16, 2.8), (-6.8, 19, 2), (9.5, 13, 2.4), (13, 17, 2.8), (7.2, 20, 2), (-15, 22, 2.6), (16, 23, 2.7)):
        pine(x, y, k)
    for x, y, k, r in ((-5.2, 1.5, 2.2, 0.2), (5.6, 2.2, 2.7, 1.4), (-7.4, 6, 2.6, 2.2), (7.8, 7, 2.3, 0.6), (6.6, -1.6, 1.2, 2)):
        use("icecluster", None, (x, y, ground_height(x, y) + k * 0.45), (0.87 * k, 0.84 * k, k), mat("7FDCFF", "glow", 0.5), (0, 0, r))
    # Hoarhorn: огромный, гордый, сонный, с короной рогов
    h = root((0.5, 5.2, -0.1), 5.6, yaw=0)
    use("body", h, (0, 0, CZ), (1.1, 1, H), mat("5E86D8", "jelly"))
    for sd in (-1, 1):
        dx, dy, dz = (v * 0.8 for v in ASPECT["antler"])
        use("antler", h, (sd * (0.14 + dx * 0.44), 0.05, 0.8 + dz * 0.4), (dx, dy, dz), mat("BFF4FF", "glow", 0.9), (0, 0, 0 if sd > 0 else math.pi))
        ball(h, (sd * 0.18, front(sd * 0.18, 0.5) + 0.0, 0.5), (0.17, 0.1, 0.19), mat("1B2450", "gloss"))
        ball(h, (sd * 0.18 - 0.03, front(sd * 0.18, 0.5) - 0.045, 0.53), (0.055, 0.03, 0.055), mat("FFFFFF", "glow", 1.5))
        ball(h, (sd * 0.18, front(sd * 0.18, 0.55) - 0.012, 0.565), (0.21, 0.09, 0.09), mat("4A6DC0"), (0, math.radians(sd * -10), 0))
        ball(h, (sd * 0.15, front(0.1, 0.31) - 0.01, 0.31), (0.36, 0.14, 0.17), mat("F2F8FF"), (0, math.radians(sd * 14), 0))
    ball(h, (0, front(0, 0.37) - 0.045, 0.385), (0.13, 0.09, 0.09), mat("2B3A7A", "gloss"))
    for i in range(16):
        a = i / 16 * math.tau
        ball(h, (math.cos(a) * 0.5, math.sin(a) * 0.48, 0.14), (0.26, 0.26, 0.2), mat("F2F8FF"))
    button((-3.6, -3.1, ground_height(-3.6, -3.1) - 0.05), 1.75, yaw=24, mood="joy", look=1)
    frostfawn((3.1, -2.4, ground_height(3.1, -2.4) - 0.05), 1.45, yaw=-22, mood="laugh")
    globelin((4.9, -0.6, ground_height(4.9, -0.6) + 0.35), 1.15, yaw=-18)
    slime("DCEBFF", (-1.35, -3.2, ground_height(-1.35, -3.2) - 0.05), 1.15, yaw=8, mood="laugh")
    for _ in range(260):
        x, y = random.uniform(-9, 9), random.uniform(-9, 12)
        ball(None, (x, y, random.uniform(0.2, 8)), (random.uniform(0.03, 0.07),) * 3, mat("FFFFFF", "glow", 1.2))
    camera((0, -13.6, 2.2), (0, 0, 2.62), 34, 11, 6)
elif SHOT == "ranch":
    world()
    wood, rail = mat("9A6238"), mat("B87845")
    for i in range(-5, 6):
        x = i * 1.5
        z = ground_height(x, 4.5)
        tube([(x, 4.5, z - 0.2), (x, 4.5, z + 0.7), (x, 4.5, z + 1.45)], 0.11, wood)
        if i < 5:
            x2 = x + 1.5
            for hgt in (0.55, 1.1):
                tube([(x - 0.1, 4.4, z + hgt), ((x + x2) / 2, 4.4, z + hgt + 0.03), (x2 + 0.1, 4.4, ground_height(x2, 4.5) + hgt)], 0.075, rail)
    # рюкзаки-витрина не нужны: главное — довольные слаймы и их добыча
    mossbun((-3.4, -1.9, ground_height(-3.4, -1.9) - 0.04), 1.9, yaw=18, mood="laugh")
    petalpuff((-1.0, -0.4, ground_height(-1, -0.4) + 0.55), 1.75, yaw=8, roll=-8, mood="joy")
    lumi((1.35, -1.4, ground_height(1.35, -1.4) - 0.04), 1.6, yaw=-10, mood="joy")
    magma((3.05, 0.7, ground_height(3.05, 0.7) - 0.04), 1.6, yaw=-16, mood="laugh")
    button((4.55, -1.9, ground_height(4.55, -1.9) - 0.04), 1.55, yaw=-28, mood="wink")
    globelin((-5.4, 1.3, ground_height(-5.4, 1.3) + 0.35), 1.45, yaw=22)
    for x, y, c, k in ((-2.1, -4.6, "8FE36A", 0.5), (-0.5, -4.2, "FF9CC6", 0.6), (0.6, -5.0, "B79BFF", 0.5), (2.4, -4.4, "FFB04A", 0.55), (-3.4, -4.9, "7FDCFF", 0.45)):
        use("crystal", None, (x, y, ground_height(x, y) + k * 0.62), (k * 0.62, k * 0.62, k), mat(c, "glow", 0.7), (0.2, 0.15, x))
    sparkles((0, -2.5, 1.6), (3, 1.4, 0.8), 30)
    camera((0, -13.2, 2.7), (0, 0, 1.75), 37, 11, 5.6)
elif SHOT in ("icon", "community"):
    sky("1A6FE8", "4FB8FF", "BFEFFF", 0.9) if SHOT == "icon" else sky("3B2BA8", "5B43D6", "8A5CF0", 0.9)
    sun((50, 14, -32), "FFE7BD", 4.0)
    area((-5, -6, 5), (0, 0, 1), 5, "D6E6FF", 260)
    area((4, 5, 5), (0, 0, 1), 4, "FFC27A", 600)
    if SHOT == "icon":
        meadow()
        for x, y, z, s in ((-5, 22, 5.5, 1.2), (5.5, 24, 6.5, 1.3)):
            cloud(x, y, z, s)
        button((-0.05, -2.4, 0.0), 2.85, yaw=9, roll=-5, mood="joy", stretch=1.0)
        petalpuff((1.55, -1.2, 0.2), 1.35, yaw=-16, roll=8, mood="laugh")
        mossbun((-1.75, -0.9, 0.2), 1.35, yaw=22, roll=-8, mood="joy")
        camera((0, -10.5, 2.0), (0.02, 0, 1.78), 62, 8.0, 4)
    else:
        for i in range(60):
            a = random.random() * math.tau
            d = random.uniform(2.4, 5)
            use("star", None, (math.cos(a) * d, 3, 1.3 + math.sin(a) * d), (0.14, 0.05, 0.14), mat("FFF3B0", "glow", 3), (0, a, 0))
        use("star", None, (0, 1.4, 1.35), (5.2, 0.5, 5.0), mat("FF8FC7", "gloss"))
        button((0, -1.2, 0.0), 2.6, yaw=0, mood="wink")
        camera((0, -11, 1.9), (0, 0, 1.45), 62)

scene.render.engine = "CYCLES"
prefs = bpy.context.preferences.addons["cycles"].preferences
prefs.compute_device_type = "OPTIX"
prefs.get_devices()
for d in prefs.devices:
    d.use = d.type == "OPTIX"
scene.cycles.device = "GPU"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 8
scene.cycles.transparent_max_bounces = 24
scene.render.resolution_x, scene.render.resolution_y = WIDTH, HEIGHT
scene.render.resolution_percentage = 100
scene.view_settings.view_transform = "Khronos PBR Neutral"
scene.view_settings.exposure = -0.1
scene.view_settings.use_curve_mapping = True
curve = scene.view_settings.curve_mapping.curves[3]
curve.points.new(0.25, 0.215)
curve.points.new(0.72, 0.765)
scene.view_settings.curve_mapping.update()
scene.render.image_settings.file_format = "PNG"
scene.render.filepath = OUT
bpy.ops.render.render(write_still=True)
