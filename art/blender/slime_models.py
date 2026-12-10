"""SlimeWorld slime meshes (PROMPT 05b). Run: blender -b --python art/blender/slime_models.py

Every mesh is normalized to a 1x1x1 box centred at the origin (Y up in Roblox), so in the game a
SpecialMesh (FileMesh) with Scale = part size fills exactly the box the old ellipsoid/block filled.
Exports art/blender/slime_models.fbx (objects laid out 3 m apart) and a preview art/blender/slime_preview.png.

  body    — jelly body: flat base with a soft drip skirt, round top with a tiny peak (face area = ellipsoid)
  crystal — faceted hexagonal crystal (thorns, shards)
  spike   — round-tipped cone with ridges (spikes, needles)
  horn    — curved ringed horn (horns, tusks)
  flame   — teardrop flame with three tongues
  leaf    — leaf ear: thin X, tip up, midrib
  clover  — heart-shaped leaflet: flat (thin Y), point at -X, notch at +X
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector

ROOT = os.path.dirname(os.path.abspath(__file__))
OUT_FBX = os.path.join(ROOT, "slime_models.fbx")

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
built = []


def mesh_from(name, verts, faces, smooth=True, subsurf=0):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.validate()
    obj = bpy.data.objects.new(name, me)
    scene.collection.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = smooth
    if subsurf:
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("S", "SUBSURF")
        mod.levels = subsurf
        mod.render_levels = subsurf
        for o in scene.objects:
            o.select_set(o == obj)
        bpy.ops.object.modifier_apply(modifier="S")
    built.append(obj)
    return obj


def revolve(name, profile, segments=32, radial=None, smooth=True, subsurf=0):
    """profile: list of (r, z) from bottom to top; radial(theta, z) -> multiplier for r."""
    verts, faces = [], []
    rings = len(profile)
    for (r, z) in profile:
        for s in range(segments):
            t = s / segments * math.pi * 2
            k = radial(t, z) if radial else 1
            verts.append((math.cos(t) * r * k, math.sin(t) * r * k, z))
    for i in range(rings - 1):
        for s in range(segments):
            a = i * segments + s
            b = i * segments + (s + 1) % segments
            faces.append((a, b, b + segments, a + segments))
    bottom = len(verts)
    verts.append((0, 0, profile[0][1]))
    top = len(verts)
    verts.append((0, 0, profile[-1][1]))
    for s in range(segments):
        faces.append((bottom, (s + 1) % segments, s))
        faces.append((top, (rings - 1) * segments + s, (rings - 1) * segments + (s + 1) % segments))
    return mesh_from(name, verts, faces, smooth, subsurf)


def normalize(obj):
    """Blender Z-up box → [-0.5, 0.5]^3 per axis (Roblox: X, Y=up, Z)."""
    vs = obj.data.vertices
    lo = Vector((min(v.co.x for v in vs), min(v.co.y for v in vs), min(v.co.z for v in vs)))
    hi = Vector((max(v.co.x for v in vs), max(v.co.y for v in vs), max(v.co.z for v in vs)))
    size = hi - lo
    for v in vs:
        v.co = Vector(((v.co.x - lo.x) / size.x - 0.5, (v.co.y - lo.y) / size.y - 0.5, (v.co.z - lo.z) / size.z - 0.5))


# ---------------------------------------------------------------- body
def body():
    prof = []
    n = 28
    for i in range(n + 1):
        phi = -math.pi / 2 + math.pi * i / n
        c, s = math.cos(phi), math.sin(phi)
        expo = 2 / 2.7 if s < 0 else 1.0  # superellipse below the equator (fuller, flatter base), ellipse above
        r = abs(c) ** expo if s < 0 else c
        z = (abs(s) ** expo) * (-1 if s < 0 else 1) * 0.5
        z = max(z, -0.46)  # flat base
        if s > 0:
            z += 0.035 * math.exp(-(r / 0.28) ** 2)  # tiny peak
        prof.append((r * 0.5, z))
    # dedupe flat-base rings
    clean = [prof[0]]
    for p in prof[1:]:
        if abs(p[1] - clean[-1][1]) > 1e-4 or abs(p[0] - clean[-1][0]) > 1e-4:
            clean.append(p)

    def skirt(t, z):
        w = max(0.0, (-z - 0.2) / 0.26)  # only near the base
        return 1 + 0.055 * w * math.cos(t * 6)

    return revolve("body", clean, 48, skirt, True, 1)


def crystal():
    segs, verts, faces = 6, [], []
    rings = [(0.36, 0.0), (0.5, 0.1), (0.4, 0.5), (0.0, 1.0)]  # длинная острая верхушка
    for (r, z) in rings[:-1]:
        for s in range(segs):
            t = s / segs * math.pi * 2 + math.pi / 6
            verts.append((math.cos(t) * r, math.sin(t) * r, z))
    tip = len(verts)
    verts.append((0.04, 0.02, 1.0))
    base = len(verts)
    verts.append((0, 0, 0))
    for i in range(len(rings) - 2):
        for s in range(segs):
            a, b = i * segs + s, i * segs + (s + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    last = (len(rings) - 2) * segs
    for s in range(segs):
        faces.append((last + s, last + (s + 1) % segs, tip))
        faces.append((base, (s + 1) % segs, s))
    return mesh_from("crystal", verts, faces, smooth=False)


def spike():
    prof = []
    for i in range(13):
        h = i / 12
        r = 0.5 * (1 - h) ** 1.15 + 0.03
        prof.append((r, h))
    prof.append((0.0, 1.03))
    return revolve("spike", prof, 12, lambda t, z: 1 + 0.07 * math.cos(t * 6) * (1 - z), True, 1)


def horn():
    obj = revolve("horn", [((0.5 * (1 - i / 16) ** 0.9 + 0.02) * (1 + 0.06 * math.cos(i * 2.2)), i / 16) for i in range(17)] + [(0.0, 1.02)], 14, None, True, 1)
    for v in obj.data.vertices:
        h = v.co.z
        v.co.y += 0.35 * h * h  # curves backward (+Y in Blender)
    return obj


def flame():
    prof = []
    for i in range(1, 21):
        h = i / 21
        r = 0.5 * math.sqrt(math.sin(math.pi * h ** 0.7)) * (1 - h) ** 0.5
        prof.append((max(r, 0.01), h))
    prof.insert(0, (0.18, 0.0))
    prof.append((0.0, 1.0))
    obj = revolve("flame", prof, 24, lambda t, z: 1 + 0.25 * max(0, z - 0.3) * math.cos(t * 3), True, 1)
    for v in obj.data.vertices:  # языки: три доли выше, кончик слегка закручен
        ang = math.atan2(v.co.y, v.co.x)
        v.co.z += 0.12 * max(0, v.co.z - 0.45) * (1 + math.cos(ang * 3))
        tw = 0.9 * max(0, v.co.z - 0.3)
        x, y = v.co.x, v.co.y
        v.co.x, v.co.y = x * math.cos(tw) - y * math.sin(tw), x * math.sin(tw) + y * math.cos(tw)
    return obj


def flat_shape(name, outline, thick, rib_axis):
    """Puffy flat shape from a 2D outline (in XY), thickness along Z with a centre bulge, then Blender Z = thin axis."""
    bm = bmesh.new()
    n = len(outline)
    top = [bm.verts.new((x, y, thick)) for (x, y) in outline]
    bot = [bm.verts.new((x, y, -thick)) for (x, y) in outline]
    ct = bm.verts.new((sum(p[0] for p in outline) / n, sum(p[1] for p in outline) / n, thick * 2.2))
    cb = bm.verts.new((ct.co.x, ct.co.y, -thick * 1.6))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((top[i], top[j], ct))
        bm.faces.new((bot[j], bot[i], cb))
        bm.faces.new((top[j], top[i], bot[i], bot[j]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    scene.collection.objects.link(obj)
    for p in me.polygons:
        p.use_smooth = True
    bpy.context.view_layer.objects.active = obj
    for o in scene.objects:
        o.select_set(o == obj)
    mod = obj.modifiers.new("S", "SUBSURF")
    mod.levels = 2
    bpy.ops.object.modifier_apply(modifier="S")
    built.append(obj)
    return obj


def leaf():
    # outline in (x = width, y = length), pointed tip at +y; thin axis becomes Roblox X.
    pts = []
    for i in range(24):
        t = i / 24 * math.pi * 2
        y = -math.cos(t) * 0.5
        w = math.sin(t) * 0.5 * (math.sin(math.pi * (y + 0.5)) ** 0.7) * (1 - 0.35 * max(0, y))
        pts.append((w, y))
    obj = flat_shape("leaf", pts, 0.05, "y")
    # orient: Blender X ← thin (was Z), Blender Z (up) ← length (was Y), Blender Y ← width (was X)
    for v in obj.data.vertices:
        x, y, z = v.co.x, v.co.y, v.co.z
        v.co = Vector((z, x, y + 0.08 * x * x * 4))
    return obj


def clover():
    pts = []
    for i in range(40):
        t = i / 40 * math.pi * 2
        # heart: point at -x, notch at +x
        hx = 16 * math.sin(t) ** 3
        hy = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((-hy / 34, hx / 34))
    obj = flat_shape("clover", pts, 0.04, "x")
    # Blender Z is thin → Roblox Y thin. Keep X as X, Blender Y = Roblox Z.
    return obj


for build in (body, crystal, spike, horn, flame, leaf, clover):
    o = build()
    normalize(o)

for index, o in enumerate(built):
    o.location.x = index * 3
    mat = bpy.data.materials.new("M_" + o.name)
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.55, 0.85, 0.6, 1)
    o.data.materials.append(mat)

for o in scene.objects:
    o.select_set(o.type == "MESH")
bpy.ops.export_scene.fbx(filepath=OUT_FBX, use_selection=True, object_types={"MESH"}, mesh_smooth_type="FACE")
print("SLIME_EXPORT", [(o.name, len(o.data.polygons)) for o in built])

# preview: one shot per mesh
bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), 0, math.radians(30)))
bpy.context.active_object.data.energy = 3.5
bpy.ops.object.camera_add()
cam = bpy.context.active_object
scene.camera = cam
cam.data.type = "ORTHO"
cam.data.ortho_scale = 1.9
world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.95, 0.9, 0.8, 1)
scene.world = world
engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else engines[0]
scene.render.resolution_x = 300
scene.render.resolution_y = 300
for index, o in enumerate(built):
    target = Vector((index * 3, 0, 0))
    cam.location = target + Vector((1.6, -2.6, 1.3))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(ROOT, f"slime_{index}.png")
    bpy.ops.render.render(write_still=True)
print("SLIME_PREVIEW done")
