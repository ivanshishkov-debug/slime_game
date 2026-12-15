"""SlimeWorld meshes for Everwinter, backpack skins, the guide and the stag boss.
Run: blender -b --python art/blender/world_models.py

Same contract as slime_models.py: every mesh is normalized to a 1x1x1 box centred at the origin, so in the game
a SpecialMesh (FileMesh) with Scale = part size / 100 fills exactly that part. Natural proportions are printed as
ASPECT (Roblox X, Y, Z) and copied to shared/Visual/MeshLibrary.luau.
Front of a mesh is Blender +Y (Roblox -Z). One mesh = one colour; objects are assembled in code.
"""

import json
import math
import os
import random

import bpy
import bmesh
from mathutils import Vector, Matrix, noise

ROOT = os.path.dirname(os.path.abspath(__file__))
OUT_FBX = os.path.join(ROOT, "world_models.fbx")
random.seed(7)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
built = []
aspect = {}


def select_only(obj):
    for o in scene.objects:
        o.select_set(o == obj)
    bpy.context.view_layer.objects.active = obj


def add(name, verts, faces, smooth=True, subsurf=0):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.validate()
    obj = bpy.data.objects.new(name, me)
    scene.collection.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = smooth
    if subsurf:
        select_only(obj)
        mod = obj.modifiers.new("S", "SUBSURF")
        mod.levels = subsurf
        bpy.ops.object.modifier_apply(modifier="S")
    return obj


def join(name, objs):
    for o in scene.objects:
        o.select_set(o in objs)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = name
    return objs[0]


def revolve(name, profile, segments=24, radial=None, smooth=True, subsurf=0, closed=True):
    verts, faces = [], []
    for (r, z) in profile:
        for s in range(segments):
            t = s / segments * math.tau
            k = radial(t, z) if radial else 1
            verts.append((math.cos(t) * r * k, math.sin(t) * r * k, z))
    for i in range(len(profile) - 1):
        for s in range(segments):
            a, b = i * segments + s, i * segments + (s + 1) % segments
            faces.append((a, b, b + segments, a + segments))
    if closed:
        lo, hi = len(verts), len(verts) + 1
        verts += [(0, 0, profile[0][1]), (0, 0, profile[-1][1])]
        last = (len(profile) - 1) * segments
        for s in range(segments):
            faces.append((lo, (s + 1) % segments, s))
            faces.append((hi, last + s, last + (s + 1) % segments))
    return add(name, verts, faces, smooth, subsurf)


def tube(name, points, radii, sides=8, smooth=True):
    """Pipe along a polyline with rounded tips."""
    pts = [Vector(p) for p in points]
    verts, faces = [], []
    normal = None
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        if normal is None:
            normal = d.orthogonal().normalized()
        normal = (normal - d * normal.dot(d)).normalized()
        side = d.cross(normal)
        for s in range(sides):
            t = s / sides * math.tau
            verts.append(p + (normal * math.cos(t) + side * math.sin(t)) * radii[i])
    for i in range(len(pts) - 1):
        for s in range(sides):
            a, b = i * sides + s, i * sides + (s + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    verts += [pts[0], pts[-1]]
    lo, hi, last = len(verts) - 2, len(verts) - 1, (len(pts) - 1) * sides
    for s in range(sides):
        faces.append((lo, (s + 1) % sides, s))
        faces.append((hi, last + s, last + (s + 1) % sides))
    return add(name, verts, faces, smooth)


def curve(a, b, bend, n=8):
    a, b, bend = Vector(a), Vector(b), Vector(bend)
    return [a * (1 - t) ** 2 + bend * 2 * t * (1 - t) + b * t * t for t in [i / n for i in range(n + 1)]]


def taper(n, r0, r1):
    return [r0 + (r1 - r0) * i / n for i in range(n + 1)]


def shard(name, at, height, width, tilt, yaw, sides=6):
    obj = revolve(name, [(width * 0.4, -0.1 * height), (width * 0.5, 0.12 * height), (width * 0.4, 0.68 * height), (0.012, height)], sides, None, False)
    m = Matrix.Translation(Vector(at)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
    obj.data.transform(m)
    return obj


# ------------------------------------------------------------------ boss and creatures
def antler():
    """Right antler of the stag, grows up and out (+X); ice crown of tines."""
    parts = [tube("a", curve((0, 0, 0), (0.62, -0.1, 1.15), (0.75, -0.25, 0.3), 12), taper(12, 0.1, 0.035), 8)]
    main = curve((0, 0, 0), (0.62, -0.1, 1.15), (0.75, -0.25, 0.3), 12)
    for index, (tip, r) in {2: ((0.22, 0.5, 0.42), 0.07), 5: ((0.98, 0.28, 0.72), 0.06), 8: ((1.02, -0.05, 1.12), 0.05), 10: ((0.32, 0.12, 1.2), 0.045)}.items():
        base = main[index]
        tip = Vector(tip)
        mid = (base + tip) / 2 + Vector((0.05, 0.08, -0.1))
        parts.append(tube("t", curve(base, tip, mid, 6), taper(6, r, 0.012), 7))
    return join("antler", parts)


def mitten():
    hand = revolve("h", [(0.16, 0), (0.24, 0.04), (0.3, 0.25), (0.31, 0.5), (0.25, 0.72), (0.1, 0.84)], 14, None, True, 1)
    for v in hand.data.vertices:
        v.co.y *= 0.7
    thumb = tube("t", curve((0.2, 0, 0.18), (0.46, 0, 0.52), (0.44, 0, 0.2), 6), [0.1, 0.11, 0.115, 0.11, 0.1, 0.08, 0.03], 8)
    cuff = revolve("c", [(0.24, -0.16), (0.3, -0.14), (0.31, -0.04), (0.25, 0.0)], 14, None, True, 1)
    return join("mitten", [hand, thumb, cuff])


def star():
    verts, faces = [], []
    for i in range(10):
        r = 0.5 if i % 2 == 0 else 0.25
        t = i / 10 * math.tau + math.pi / 2
        verts.append((math.cos(t) * r, 0, math.sin(t) * r))
    verts += [(0, 0.16, 0), (0, -0.16, 0)]
    for i in range(10):
        j = (i + 1) % 10
        faces += [(i, j, 10), (j, i, 11)]
    obj = add("star", verts, faces, False)
    select_only(obj)
    mod = obj.modifiers.new("B", "BEVEL")
    mod.width, mod.segments, mod.limit_method = 0.03, 2, "NONE"
    bpy.ops.object.modifier_apply(modifier="B")
    return obj


def hat():
    """Explorer hat: dented crown and a soft wavy brim."""
    prof = [(0.5, 0.02), (0.5, 0.05), (0.36, 0.06), (0.27, 0.08), (0.26, 0.2), (0.23, 0.33), (0.15, 0.36), (0.05, 0.31)]
    obj = revolve("hat", prof, 28, None, True, 1)
    for v in obj.data.vertices:
        r = math.hypot(v.co.x, v.co.y)
        if r > 0.3:
            v.co.z += 0.055 * math.cos(2 * math.atan2(v.co.y, v.co.x)) * (r - 0.3) / 0.2 * -1.6
    return obj


# ------------------------------------------------------------------ backpacks
def snail():
    """Spiral shell lying on its side: a tube whose radius grows along a logarithmic spiral with a raised apex."""
    n, sides = 66, 10
    pts, radii = [], []
    for i in range(n + 1):
        t = i / n
        ang = t * math.tau * 2.6
        grow = math.exp(1.9 * (t - 1))
        r = 0.36 * grow
        pts.append((0.2 * (1 - t) ** 1.2, math.cos(ang) * r, math.sin(ang) * r))
        radii.append(0.26 * grow * (1 + 0.05 * math.cos(i * 1.9)))
    return join("snail", [tube("s", pts, radii, sides)])


def shroom():
    prof = [(0.12, 0.02), (0.3, 0.0), (0.46, 0.03), (0.5, 0.1), (0.47, 0.22), (0.37, 0.35), (0.22, 0.44), (0.07, 0.47)]
    return revolve("shroom", prof, 22, lambda t, z: 1 + (0.03 * math.cos(t * 5) if z < 0.2 else 0), True, 1)


def basket():
    """Woven basket, open at the top, thick rolled rim."""
    rows, segs = 11, 32
    prof = []
    for i in range(rows + 1):
        h = i / rows
        prof.append((0.34 + 0.13 * math.sin(h * 1.9), h * 0.8))
    inner = [(r - 0.06, z) for r, z in reversed(prof)]
    rim = [(prof[-1][0] + 0.035, 0.8), (prof[-1][0] + 0.035, 0.88), (prof[-1][0] - 0.06, 0.88)]

    count = {"i": 0}
    rings = prof + rim + inner[1:]
    verts, faces = [], []
    for i, (r, z) in enumerate(rings):
        for s in range(segs):
            t = s / segs * math.tau
            weave = 0.016 * (1 if (s // 2 + i) % 2 == 0 else -1) if 0 < i <= rows else 0
            verts.append((math.cos(t) * (r + weave), math.sin(t) * (r + weave), z))
    for i in range(len(rings) - 1):
        for s in range(segs):
            a, b = i * segs + s, i * segs + (s + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    verts += [(0, 0, 0), (0, 0, inner[-1][1])]
    last = (len(rings) - 1) * segs
    for s in range(segs):
        faces.append((len(verts) - 2, (s + 1) % segs, s))
        faces.append((len(verts) - 1, last + s, last + (s + 1) % segs))
    return add("basket", verts, faces, True)


def rounded_box(name, size, bevel, segments=3):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=segments, profile=0.5, affect="EDGES")
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    scene.collection.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = True
    return obj


def satchel():
    """Soft canvas pack: pear-shaped body."""
    obj = rounded_box("satchel", (0.9, 0.5, 1.0), 0.16, 4)
    for v in obj.data.vertices:
        h = (v.co.z + 0.5)
        k = 1.06 - 0.22 * h ** 2
        v.co.x *= k
        v.co.y *= 1.08 - 0.3 * h ** 2
    return obj


def flap():
    obj = rounded_box("flap", (0.9, 0.56, 0.5), 0.14, 4)
    for v in obj.data.vertices:
        if v.co.z < 0:
            v.co.y = v.co.y * 1.05 - 0.02
            v.co.z *= 1.0 + 0.35 * (1 - (v.co.x / 0.45) ** 2)
    return obj


def geode():
    """Rocky half shell, open toward -Y (away from the back)."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.5)
    cut = [f for f in bm.faces if f.calc_center_median().y < -0.12]
    bmesh.ops.delete(bm, geom=cut, context="FACES")
    for v in bm.verts:
        n = noise.noise(v.co * 4.0) * 0.07
        v.co *= 1 + n
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new("geode")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("geode", me)
    scene.collection.objects.link(obj)
    select_only(obj)
    mod = obj.modifiers.new("T", "SOLIDIFY")
    mod.thickness = 0.09
    mod.offset = -1
    bpy.ops.object.modifier_apply(modifier="T")
    for p in obj.data.polygons:
        p.use_smooth = False
    return obj


def cage():
    """Lantern frame: base, cap with a finial and six ribs."""
    parts = [
        revolve("b", [(0.4, 0), (0.42, 0.05), (0.36, 0.11)], 18),
        revolve("t", [(0.36, 0.82), (0.43, 0.86), (0.3, 0.97), (0.12, 1.06), (0.06, 1.12), (0.08, 1.16), (0.03, 1.22)], 18),
    ]
    for i in range(6):
        a = i / 6 * math.tau
        c, s = math.cos(a), math.sin(a)
        parts.append(tube("r", curve((c * 0.36, s * 0.36, 0.08), (c * 0.36, s * 0.36, 0.86), (c * 0.5, s * 0.5, 0.47), 6), [0.025] * 7, 6))
    return join("cage", parts)


# ------------------------------------------------------------------ Everwinter nature
def pine(name, snow):
    """Tiered fir. pine = needles, pinesnow = matching snow caps that sit on the same tiers."""
    parts = []
    for i in range(4):
        z = 0.14 + i * 0.2
        r = 0.4 - i * 0.085
        h = 0.36 - i * 0.03
        points = 9

        def ragged(t, zz, points=points, i=i):
            low = max(0.0, 1 - (zz - z) / (h * 0.55))
            return 1 + 0.16 * low * math.cos(t * points + i)

        if snow:
            prof = [(r * 0.55, z + h * 0.42), (r * 0.8, z + h * 0.27), (r * 0.74, z + h * 0.37), (r * 0.45, z + h * 0.66), (0.015, z + h * 1.04)]
        else:
            prof = [(r * 0.3, z + h * 0.1), (r, z), (r * 0.86, z + h * 0.17), (r * 0.42, z + h * 0.62), (0.01, z + h)]
        parts.append(revolve("p", prof, 27, ragged))
    return join(name, parts)


def frosttree():
    """Bare branching tree of ice."""
    parts = []

    def branch(a, d, length, r, depth):
        a = Vector(a)
        d = Vector(d).normalized()
        b = a + d * length
        bend = (a + b) / 2 + Vector((random.uniform(-1, 1), random.uniform(-1, 1), 0)) * length * 0.16
        parts.append(tube("b", curve(a, b, bend, 4), taper(4, r, r * 0.62), 6 if depth else 5))
        if depth == 0:
            return
        count = 3 if depth > 1 else 2
        start = random.uniform(0, math.tau)
        for i in range(count):
            t = start + i / count * math.tau + random.uniform(-0.3, 0.3)
            nd = d * 0.8 + Vector((math.cos(t), math.sin(t), 0.25)) * 0.75
            branch(b, nd, length * random.uniform(0.62, 0.78), r * 0.6, depth - 1)

    branch((0, 0, 0), (0.06, 0, 1), 0.42, 0.075, 3)
    return join("frosttree", parts)


def fern():
    """Frozen fern: curled fronds in a rosette."""
    parts = []
    for i in range(7):
        a = i / 7 * math.tau + random.uniform(-0.15, 0.15)
        c, s = math.cos(a), math.sin(a)
        h = random.uniform(0.75, 1.0)
        pts = []
        for k in range(15):
            t = k / 14
            if t < 0.6:
                u = t / 0.6
                rr, zz = 0.3 * u ** 1.4, h * u
            else:
                w = (t - 0.6) / 0.4 * math.tau * 1.05
                cr = 0.12 * (1 - (t - 0.6) / 0.4 * 0.75)
                rr, zz = 0.3 + 0.12 - cr * math.cos(w), h + cr * math.sin(w)
            pts.append((c * rr, s * rr, zz))
        parts.append(tube("f", pts, taper(14, 0.035, 0.016), 5))
    return join("fern", parts)


def icearch():
    """Rough natural arch: an angular tube with frozen drips."""
    pts, radii = [], []
    for i in range(15):
        t = i / 14
        a = math.pi * t
        pts.append((-math.cos(a) * 0.8, random.uniform(-0.04, 0.04), math.sin(a) * 0.85 - (0.12 if i in (0, 14) else 0)))
        radii.append(0.2 + 0.13 * abs(math.cos(a)) ** 1.5 + random.uniform(-0.02, 0.03))
    parts = [tube("a", pts, radii, 7, False)]
    for x, length in ((-0.42, 0.3), (-0.2, 0.2), (0.02, 0.34), (0.2, 0.16), (0.44, 0.28)):
        top = math.sqrt(max(0, 1 - (x / 0.8) ** 2)) * 0.85 - 0.14
        parts.append(tube("d", [(x, 0, top), (x, 0, top - length * 0.5), (x, 0, top - length)], [0.06, 0.035, 0.006], 5, False))
    return join("icearch", parts)


def icecluster():
    parts = [shard("s", (0, 0, 0), 1.0, 0.34, 0.06, 0.4)]
    for i in range(8):
        a = i / 8 * math.tau + random.uniform(-0.2, 0.2)
        parts.append(shard("s", (math.cos(a) * 0.2, math.sin(a) * 0.2, 0), random.uniform(0.4, 0.78), random.uniform(0.16, 0.26), random.uniform(0.3, 0.6), a - math.pi / 2 + math.pi))
    return join("icecluster", parts)


def rib():
    pts = curve((0, 0, 0), (0.1, 0, 1.0), (0.85, 0, 0.45), 14)
    radii = [0.085 - 0.06 * (i / 14) ** 2 for i in range(15)]
    return join("rib", [tube("r", pts, radii, 8)])


def drift():
    """Wind-carved snow drift with a curled crest."""
    nx, ny = 22, 14
    verts, faces = [], []
    for j in range(ny + 1):
        for i in range(nx + 1):
            u, v = i / nx * 2 - 1, j / ny * 2 - 1
            edge = max(0, 1 - u * u) * max(0, 1 - v * v)
            crest = math.exp(-((v - 0.15) / 0.42) ** 2)
            h = edge ** 0.6 * (0.35 + 0.65 * crest) * 0.5 * (1 + 0.15 * math.sin(u * 5))
            verts.append((u, v * 0.6 + 0.16 * h * (1 if v > 0 else 0.4), h))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    return add("drift", verts, faces, True)


def normalize(obj):
    vs = obj.data.vertices
    lo = Vector([min(v.co[k] for v in vs) for k in range(3)])
    hi = Vector([max(v.co[k] for v in vs) for k in range(3)])
    size = hi - lo
    for v in vs:
        v.co = Vector([(v.co[k] - lo[k]) / size[k] - 0.5 for k in range(3)])
    m = max(size)
    aspect[obj.name] = [round(size.x / m, 3), round(size.z / m, 3), round(size.y / m, 3)]


BUILD = [
    antler, mitten, star, hat, snail, shroom, basket, satchel, flap, geode, cage,
    lambda: pine("pine", False), lambda: pine("pinesnow", True), frosttree, fern, icearch, icecluster, rib, drift,
]
for fn in BUILD:
    o = fn()
    select_only(o)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0004)
    if o.name != "drift":
        bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.mesh.quads_convert_to_tris()
    bpy.ops.object.mode_set(mode="OBJECT")
    raw = o.copy()  # preview keeps natural proportions
    raw.data = o.data.copy()
    raw.name = "raw_" + o.name
    scene.collection.objects.link(raw)
    normalize(o)
    built.append((o, raw))

for index, (o, raw) in enumerate(built):
    o.location.x = index * 3
    raw.location = (index * 3, 50, 0)
    mat = bpy.data.materials.new("M_" + o.name)
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.5, 0.75, 0.95, 1)
    o.data.materials.append(mat)
    raw.data.materials.append(mat)

for o in scene.objects:
    o.select_set(o.type == "MESH" and not o.name.startswith("raw_"))
bpy.ops.export_scene.fbx(filepath=OUT_FBX, use_selection=True, object_types={"MESH"}, mesh_smooth_type="FACE")
print("TRIS", {o.name: len(o.data.polygons) for o, _ in built})
print("ASPECT", json.dumps(aspect))

# ------------------------------------------------------------------ preview sheet
bpy.ops.object.light_add(type="SUN", rotation=(math.radians(45), 0, math.radians(35)))
bpy.context.active_object.data.energy = 3.2
bpy.ops.object.camera_add()
cam = bpy.context.active_object
scene.camera = cam
cam.data.type = "ORTHO"
world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.72, 0.68, 1)
scene.world = world
engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
scene.render.resolution_x = scene.render.resolution_y = 1400
COLS = 5
for index, (o, raw) in enumerate(built):
    o.hide_render = True
    vs = raw.data.vertices
    lo = Vector([min(v.co[k] for v in vs) for k in range(3)])
    hi = Vector([max(v.co[k] for v in vs) for k in range(3)])
    k = 1 / max(hi - lo)
    raw.scale = (k, k, k)
    raw.rotation_euler = (0, 0, math.radians(205))
    mid = (lo + hi) / 2 * k
    mid.rotate(raw.rotation_euler)
    raw.location = Vector(((index % COLS) * 1.5, 50, -(index // COLS) * 1.5)) - mid
cam.location = Vector(((COLS - 1) * 0.75, 40, -2.2 + 2.2))
target = Vector(((COLS - 1) * 0.75, 50, -2.2))
cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.ortho_scale = 7.8
scene.render.filepath = os.path.join(ROOT, "world_preview.png")
bpy.ops.render.render(write_still=True)
