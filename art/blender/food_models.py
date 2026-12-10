"""SlimeWorld food meshes (PROMPT 04b). Run: blender -b --python art/blender/food_models.py

Builds 6 stylized foods out of smooth subdivided meshes and exports ONE FBX (art/blender/food_models.fbx).
Every mesh object is named "<itemId>_<Part>" (Body, Leaf1, Spot2, Wing1 ...): Roblox code (server/Assets/ItemModels)
recolours parts by that suffix, so the FBX carries shape only. Foods are laid out 10 m apart along X;
the game groups parts by prefix and centres each group itself. Also renders a preview: art/blender/food_preview.png.
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix

ROOT = os.path.dirname(os.path.abspath(__file__))
OUT_FBX = os.path.join(ROOT, "food_models.fbx")
OUT_PNG = os.path.join(ROOT, "food_preview.png")

# preview colours (the game recolours parts itself)
COLORS = {
    "Body": (0.8, 0.5, 0.3), "Leaf": (0.3, 0.75, 0.25), "Stem": (0.95, 0.9, 0.8), "Cap": (0.35, 0.95, 0.88),
    "Spot": (1, 1, 1), "Berry": (1, 0.62, 0.12), "Tail": (0.7, 0.45, 0.28), "Head": (0.25, 0.2, 0.32),
    "Wing": (0.95, 0.95, 1), "Antenna": (0.25, 0.2, 0.32), "Tip": (0.85, 1, 0.4), "Ember": (1, 0.6, 0.2),
    "Stalk": (0.25, 0.18, 0.14), "Eye": (1, 0.95, 0.8),
}

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def smooth(obj, levels=1):
    for poly in obj.data.polygons:
        poly.use_smooth = True
    if levels:
        mod = obj.modifiers.new("Subsurf", "SUBSURF")
        mod.levels = levels
        mod.render_levels = levels


def material_for(part):
    key = next((k for k in COLORS if part.startswith(k)), "Body")
    name = "M_" + key
    mat = bpy.data.materials.get(name)
    if mat is None:
        mat = bpy.data.materials.new(name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = (*COLORS[key], 1)
        bsdf.inputs["Roughness"].default_value = 0.45
    return mat


def finish(obj, food, part, x):
    obj.name = f"{food}_{part}"
    obj.data.name = obj.name
    obj.location.x += x
    obj.data.materials.clear()
    obj.data.materials.append(material_for(part))
    return obj


def sphere(radius=1.0, loc=(0, 0, 0), scale=(1, 1, 1), segs=16, rings=10):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=radius, location=loc)
    obj = bpy.context.active_object
    obj.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return obj


def deform(obj, fn):
    for v in obj.data.vertices:
        v.co = fn(v.co.copy())


def leaf(length=1.0, width=0.45, thick=0.08):
    """Flat pointed leaf along +Y with a midrib fold."""
    bm = bmesh.new()
    n = 8
    pts = []
    for i in range(n + 1):
        t = i / n
        w = math.sin(math.pi * t) ** 0.8 * width
        pts.append((t * length, w))
    top, bottom = [], []
    for (y, w) in pts:
        top.append(bm.verts.new((w, y, thick)))
        bottom.append(bm.verts.new((-w, y, thick)))
    mid = [bm.verts.new((0, y, 0)) for (y, _) in pts]
    for i in range(n):
        bm.faces.new((mid[i], top[i], top[i + 1], mid[i + 1]))
        bm.faces.new((mid[i + 1], bottom[i + 1], bottom[i], mid[i]))
    mesh = bpy.data.meshes.new("leaf")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("leaf", mesh)
    scene.collection.objects.link(obj)
    mod = obj.modifiers.new("Solid", "SOLIDIFY")
    mod.thickness = thick
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier="Solid")
    # gentle curl: tip bends down
    deform(obj, lambda c: Vector((c.x, c.y, c.z - 0.35 * (c.y / length) ** 2 * length)))
    return obj


def blob(loc, scale, rot=(0, 0, 0), segs=14, rings=8):
    """Sphere built at the origin, scaled and rotated in mesh space, then moved to loc (no transform surprises)."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=(0, 0, 0))
    obj = bpy.context.active_object
    m = Matrix.Diagonal((*scale, 1.0))
    r = Matrix.Rotation(math.radians(rot[2]), 4, "Z") @ Matrix.Rotation(math.radians(rot[1]), 4, "Y") @ Matrix.Rotation(math.radians(rot[0]), 4, "X")
    obj.data.transform(r @ m)
    obj.location = loc
    return obj


def place(obj, loc=(0, 0, 0), rot=(0, 0, 0)):
    obj.rotation_euler = [math.radians(a) for a in rot]
    obj.location = loc
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return obj


def cylinder(radius, depth, loc, verts=12):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc)
    return bpy.context.active_object


# ---------------------------------------------------------------- foods
def rootbulb(x):
    f = "rootbulb"
    body = sphere(1.0, (0, 0, 1.0), (1, 1, 1.05), 20, 14)

    def bulb(c):
        z = c.z - 1.0
        if z < 0:  # taper to a root point
            k = 1 - 0.55 * (-z) ** 1.6
            c.x *= k
            c.y *= k
            c.z = 1.0 + z * 1.25
        ring = 1 - 0.04 * math.cos(c.z * 9)  # growth rings
        c.x *= ring
        c.y *= ring
        return c
    deform(body, bulb)
    smooth(body)
    finish(body, f, "Body", x)
    tail = sphere(0.18, (0, 0, -0.35), (1, 1, 3), 10, 8)
    deform(tail, lambda c: Vector((c.x + 0.12 * (c.z + 0.35) ** 2, c.y, c.z)))
    smooth(tail, 1)
    finish(tail, f, "Tail", x)
    for i, (ang, tilt, ln) in enumerate([(0, 25, 1.3), (120, 35, 1.1), (240, 30, 1.2)]):
        lf = leaf(ln, 0.38)
        place(lf, (0, 0, 0), (90 - tilt, 0, ang))
        lf.location = (0, 0, 1.9)
        smooth(lf, 1)
        finish(lf, f, f"Leaf{i + 1}", x)


def crunchcap(x):
    f = "crunchcap"
    stem = cylinder(0.42, 1.3, (0, 0, 0.65), 14)
    deform(stem, lambda c: Vector((c.x * (1.15 - 0.2 * c.z / 1.3), c.y * (1.15 - 0.2 * c.z / 1.3), c.z)))
    smooth(stem)
    finish(stem, f, "Stem", x)
    cap = sphere(1.15, (0, 0, 1.3), (1, 1, 0.7), 22, 14)

    def dome(c):
        z = c.z - 1.3
        if z < -0.05:  # flatten underside and curl the rim
            c.z = 1.3 - 0.05 - 0.15 * (math.hypot(c.x, c.y) / 1.15)
        return c
    deform(cap, dome)
    smooth(cap)
    finish(cap, f, "Cap", x)
    for i, (a, r, s) in enumerate([(20, 0.55, 0.22), (140, 0.62, 0.18), (250, 0.45, 0.2), (300, 0.85, 0.14), (80, 0.2, 0.16)]):
        ang = math.radians(a)
        px, py = math.cos(ang) * r, math.sin(ang) * r
        h = 1.3 + 0.8 * math.sqrt(max(0, 1 - (r / 1.15) ** 2)) - 0.04
        spot = sphere(s, (px, py, h), (1, 1, 0.35), 10, 6)
        smooth(spot, 1)
        finish(spot, f, f"Spot{i + 1}", x)


def sunberry(x):
    f = "sunberry"
    for i, (px, py, pz, r) in enumerate([(-0.5, 0, 0.6, 0.62), (0.5, 0.05, 0.6, 0.62), (0, 0.45, 0.55, 0.58), (0, 0.15, 1.25, 0.55)]):
        berry = sphere(r, (px, py, pz), (1, 1, 0.95), 16, 12)
        deform(berry, lambda c, cx=px, cy=py, cz=pz: Vector((c.x, c.y, c.z - 0.06 * math.cos(math.atan2(c.y - cy, c.x - cx) * 5) * max(0, c.z - cz) / r)))
        smooth(berry)
        finish(berry, f, f"Berry{i + 1}", x)
    stalk = cylinder(0.06, 0.5, (0, 0.15, 1.95), 8)
    smooth(stalk, 1)
    finish(stalk, f, "Stalk", x)
    for i, ang in enumerate([30, 200]):
        lf = leaf(0.95, 0.36)
        place(lf, (0, 0, 0), (-70, 0, ang))
        lf.location = (0, 0.15, 2.05)
        smooth(lf, 1)
        finish(lf, f, f"Leaf{i + 1}", x)


def glowmite(x):
    f = "glowmite"
    body = sphere(0.75, (0, -0.3, 0.8), (0.9, 1.25, 0.85), 18, 12)
    deform(body, lambda c: Vector((c.x * (1 - 0.06 * math.cos(c.y * 10)), c.y, c.z * (1 - 0.06 * math.cos(c.y * 10)))))
    smooth(body)
    finish(body, f, "Body", x)
    head = sphere(0.48, (0, 0.85, 1.0), (1, 0.9, 0.95), 14, 10)
    smooth(head)
    finish(head, f, "Head", x)
    for i, sx in enumerate((-1, 1)):
        eye = sphere(0.14, (sx * 0.22, 1.2, 1.12), (1, 0.6, 1), 10, 6)
        smooth(eye, 1)
        finish(eye, f, f"Eye{i + 1}", x)
        wing = blob((sx * 0.55, -0.1, 1.4), (0.38, 0.8, 0.05), (0, sx * -25, sx * 12))
        smooth(wing, 1)
        finish(wing, f, f"Wing{i + 1}", x)
        ant = cylinder(0.035, 0.7, (0, 0, 0), 6)
        place(ant, (0, 0, 0), (-35, sx * 25, 0))
        ant.location = (sx * 0.2, 1.15, 1.6)
        finish(ant, f, f"Antenna{i + 1}", x)
        tip = sphere(0.09, (sx * 0.35, 1.36, 1.9), (1, 1, 1), 8, 6)
        finish(tip, f, f"Tip{i + 1}", x)


def cinder_plum(x):
    f = "cinder_plum"
    body = sphere(1.0, (0, 0, 1.0), (1, 0.95, 1.05), 22, 14)

    def crease(c):
        d = abs(c.x)
        if d < 0.35:
            k = 1 - 0.09 * (1 - d / 0.35) ** 2
            c.y = c.y * k
            c.z = 1.0 + (c.z - 1.0) * (1 - 0.04 * (1 - d / 0.35))
        if c.z > 1.85:  # dimple at the top
            c.z -= 0.12 * (1 - min(1, math.hypot(c.x, c.y) / 0.4))
        return c
    deform(body, crease)
    smooth(body)
    finish(body, f, "Body", x)
    stalk = cylinder(0.07, 0.5, (0, 0, 2.05), 8)
    place(stalk, (0, 0, 0), (0, 15, 0))
    stalk.location = (0.05, 0, 2.05)
    finish(stalk, f, "Stalk", x)
    lf = leaf(0.9, 0.34)
    place(lf, (0, 0, 0), (-65, 0, 60))
    lf.location = (0.1, 0, 2.15)
    smooth(lf, 1)
    finish(lf, f, "Leaf1", x)
    for i, (a, z) in enumerate([(200, 0.45), (250, 0.7), (320, 0.35)]):
        ang = math.radians(a)
        r = math.sqrt(max(0.05, 1 - (z - 1.0) ** 2)) * 1.0
        em = sphere(0.12, (math.cos(ang) * r, math.sin(ang) * r * 0.95, z), (1, 1, 0.45), 8, 6)
        finish(em, f, f"Ember{i + 1}", x)


def ashmoth(x):
    f = "ashmoth"
    body = sphere(0.32, (0, 0, 0.9), (1, 2.6, 1), 12, 10)
    smooth(body)
    finish(body, f, "Body", x)
    head = sphere(0.3, (0, 0.95, 0.95), (1, 1, 1), 12, 8)
    smooth(head)
    finish(head, f, "Head", x)
    for i, sx in enumerate((-1, 1)):
        for j, (len_, wid, yoff, ang) in enumerate([(1.6, 1.05, 0.25, 15), (1.15, 0.8, -0.45, -20)]):
            w = blob((sx * (0.25 + len_ * 0.45), yoff, 1.0), (len_ * 0.5, wid * 0.5, 0.06), (0, sx * 12, sx * ang), 16, 8)
            smooth(w, 1)
            finish(w, f, f"Wing{i * 2 + j + 1}", x)
        spot = sphere(0.2, (sx * 1.0, 0.3, 1.12), (1, 1, 0.3), 10, 6)
        finish(spot, f, f"Spot{i + 1}", x)
        ant = cylinder(0.03, 0.8, (0, 0, 0), 6)
        place(ant, (0, 0, 0), (-40, sx * 30, 0))
        ant.location = (sx * 0.22, 1.3, 1.25)
        finish(ant, f, f"Antenna{i + 1}", x)


FOODS = [rootbulb, crunchcap, sunberry, glowmite, cinder_plum, ashmoth]
for index, build in enumerate(FOODS):
    build(index * 10.0)

# apply modifiers on all meshes, then export
for obj in list(scene.objects):
    if obj.type != "MESH":
        continue
    bpy.context.view_layer.objects.active = obj
    for o in scene.objects:
        o.select_set(False)
    obj.select_set(True)
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)

for o in scene.objects:
    o.select_set(o.type == "MESH")
bpy.ops.export_scene.fbx(filepath=OUT_FBX, use_selection=True, apply_scale_options="FBX_SCALE_ALL", mesh_smooth_type="FACE", object_types={"MESH"})
tris = sum(len(o.data.polygons) for o in scene.objects if o.type == "MESH")
print("FOOD_EXPORT", OUT_FBX, len([o for o in scene.objects if o.type == "MESH"]), "objects", tris, "faces")

# preview render: one close-up per food, tiled into food_preview.png by the browser step
bpy.ops.object.light_add(type="SUN", location=(20, -20, 30), rotation=(math.radians(50), 0, math.radians(30)))
bpy.context.active_object.data.energy = 3.5
bpy.ops.object.light_add(type="SUN", location=(0, 20, 10), rotation=(math.radians(-60), 0, math.radians(200)))
bpy.context.active_object.data.energy = 1.2
bpy.ops.object.camera_add()
cam = bpy.context.active_object
scene.camera = cam
cam.data.type = "ORTHO"
cam.data.ortho_scale = 4.6
world = bpy.data.worlds.new("W")
world.use_nodes = True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.95, 0.9, 0.8, 1)
scene.world = world
engines = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items]
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else engines[0]
scene.render.resolution_x = 360
scene.render.resolution_y = 360
for index in range(len(FOODS)):
    cx = index * 10.0
    cam.location = (cx + 5.2, -6.4, 4.8)
    direction = Vector((cx, 0, 1.0)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(ROOT, f"food_{index}.png")
    bpy.ops.render.render(write_still=True)
print("FOOD_PREVIEW done")
