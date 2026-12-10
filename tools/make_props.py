"""Builds the world's props in Blender and exports one GLB each to assets/props/: street lamp, traffic light,
railing, guard rail, start gantry, four traffic cars, nine buildings, trees, bush and rock.

Everything is modelled from code, so it is small and easy to change. Budgets: car 1-2k triangles, building under
1k (detail is in a tiling window texture with a night-glow map), tree under 500, posts and rails a few hundred.
Front of every model is +X, up is +Z (Godot: +X front, +Y up). Material names matter to the game: "Paint" is
recoloured per car, "Lamp" glows with the time of day, building textures have an emission map lit at night.

usage: blender -b --factory-startup -P tools/make_props.py -- assets/props
"""
import math, os, random, sys
import bmesh, bpy
import numpy as np
from mathutils import Matrix, Vector

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "assets/props"
os.makedirs(OUT, exist_ok=True)


# ---------------------------------------------------------------- basics
def reset(keep_images=False):
    if not keep_images:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        return
    for coll in (bpy.data.objects, bpy.data.meshes, bpy.data.materials):  # the facade textures stay loaded
        for item in list(coll):
            coll.remove(item)


def mat(name, color, rough=0.7, metal=0.0, glow=0.0, tex=None, glow_tex=None):
    key = name
    if key in bpy.data.materials:
        return bpy.data.materials[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if glow > 0:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = glow
    if tex:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = tex
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Base Color"])
    if glow_tex:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = glow_tex
        m.node_tree.links.new(t.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = 1.0
    return m


def obj(name, bm, material, smooth=False):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.data.materials.append(material)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    return o


def box(bm, centre, size, rot=None):
    m = Matrix.Translation(Vector(centre)) @ (rot or Matrix()) @ Matrix.Diagonal((*size, 1))
    bmesh.ops.create_cube(bm, size=1.0, matrix=m)


def cyl(bm, p0, p1, r0, r1=None, seg=8, caps=True):
    """A tube from p0 to p1 (radius r0 at p0, r1 at p1)."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    rot = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    m = Matrix.Translation((p0 + p1) / 2) @ rot
    bmesh.ops.create_cone(bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=r0,
                          radius2=r0 if r1 is None else r1, depth=d.length, matrix=m)


def blob(bm, centre, radius, scale=(1, 1, 1), noise=0.18, subdiv=2, seed=0):
    rng = random.Random(seed)
    ret = bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=radius,
                                     matrix=Matrix.Translation(Vector(centre)) @ Matrix.Diagonal((*scale, 1)))
    for v in ret["verts"]:
        v.co += (v.co - Vector(centre)).normalized() * radius * rng.uniform(-noise, noise)


def export(name, objs, smooth_angle=None):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    for m in o.modifiers:
        bpy.ops.object.modifier_apply(modifier=m.name)
    if smooth_angle:
        bpy.ops.object.shade_smooth_by_angle(angle=smooth_angle)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bm.to_mesh(o.data)
    bm.free()
    tris = sum(len(p.vertices) - 2 for p in o.data.polygons)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_image_format="WEBP", export_image_quality=85,
                              export_animations=False, export_materials="EXPORT")
    print(f"PROP {name}: {tris} tris")


def bevel(o, width, segments=2, angle=0.6):
    m = o.modifiers.new("Bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = angle
    m.harden_normals = False
    return o


# ---------------------------------------------------------------- street furniture
def street_lamp():
    reset()
    metal = mat("Metal", (0.06, 0.065, 0.07), 0.45, 0.7)
    parts = []
    bm = bmesh.new()
    box(bm, (0, 0, 0.25), (0.36, 0.36, 0.5))                       # plinth
    cyl(bm, (0, 0, 0.5), (0, 0, 7.6), 0.12, 0.075, seg=8)         # tapered pole
    # Arm: a quarter curve over the road (+Y; Godot -Z), then out to the head.
    pts = [Vector((0, 0.0, 7.6))]
    for k in range(1, 6):
        a = k / 5 * math.pi / 2
        pts.append(Vector((0, 0.55 * (1 - math.cos(a)), 7.6 + 0.55 * math.sin(a))))
    pts.append(Vector((0, 1.55, 8.15)))
    for a, b in zip(pts, pts[1:]):
        cyl(bm, a, b, 0.055, seg=6)
    parts.append(obj("pole", bm, metal, smooth=True))
    bm = bmesh.new()
    box(bm, (0, 1.75, 8.1), (0.32, 0.75, 0.16))                    # head
    parts.append(bevel(obj("head", bm, metal), 0.04))
    bm = bmesh.new()
    box(bm, (0, 1.78, 8.01), (0.24, 0.6, 0.03))                    # lens, underneath
    parts.append(obj("lens", bm, mat("Lamp", (1, 0.85, 0.6), 0.3, 0, 4.0)))
    export("SM_StreetLamp", parts, smooth_angle=0.7)


def traffic_light():
    reset()
    dark = mat("Housing", (0.05, 0.055, 0.06), 0.5, 0.5)
    parts = []
    bm = bmesh.new()
    box(bm, (0, 0, 0.15), (0.3, 0.3, 0.3))
    cyl(bm, (0, 0, 0.3), (0, 0, 5.4), 0.08, seg=8)
    parts.append(obj("pole", bm, dark, smooth=True))
    bm = bmesh.new()
    box(bm, (0, 0, 6.0), (0.3, 0.36, 1.05))                        # housing
    box(bm, (-0.16, 0, 6.0), (0.02, 0.56, 1.3))                    # backboard, faces the riders (-X)
    for k in range(3):
        z = 6.33 - k * 0.33
        box(bm, (-0.24, 0, z + 0.12), (0.16, 0.26, 0.025))         # visor over each light
    parts.append(bevel(obj("housing", bm, dark), 0.02, 1))
    colours = [("Red", (1, 0.05, 0), 6.0), ("Amber", (0.35, 0.18, 0.0), 0.0), ("Green", (0.0, 0.18, 0.06), 0.0)]
    for k, (name, c, glow) in enumerate(colours):
        bm = bmesh.new()
        cyl(bm, (-0.16, 0, 6.33 - k * 0.33), (-0.175, 0, 6.33 - k * 0.33), 0.11, seg=12)
        parts.append(obj(name, bm, mat(name, c, 0.2, 0, glow)))
    export("SM_TrafficLight", parts, smooth_angle=0.7)


def railing():
    """3 m of pedestrian railing: post at the origin, rails running +X."""
    reset()
    green = mat("Railing", (0.1, 0.27, 0.2), 0.45, 0.6)
    bm = bmesh.new()
    box(bm, (0, 0, 0.5), (0.07, 0.07, 1.0))
    box(bm, (0, 0, 1.02), (0.1, 0.1, 0.04))                        # post cap
    for z, r in ((0.98, 0.032), (0.55, 0.022), (0.15, 0.022)):
        cyl(bm, (0, 0, z), (3.0, 0, z), r, seg=6, caps=False)
    for k in range(1, 12):
        x = k * 0.25
        cyl(bm, (x, 0, 0.15), (x, 0, 0.98), 0.011, seg=4, caps=False)
    export("SM_Railing", [obj("railing", bm, green, smooth=True)], smooth_angle=0.9)


def guard_rail():
    """4 m of W-beam guard rail: post at the origin, beam on the road side (+Y; Godot -Z), running +X."""
    reset()
    steel = mat("Steel", (0.62, 0.63, 0.65), 0.35, 0.85)
    bm = bmesh.new()
    box(bm, (0, 0, 0.4), (0.1, 0.15, 0.8))                         # post
    box(bm, (0, 0.13, 0.6), (0.08, 0.12, 0.25))                    # spacer block
    parts = [obj("post", bm, steel)]
    # W profile (y, z), extruded along X.
    prof = [(0.19, 0.46), (0.25, 0.5), (0.25, 0.56), (0.2, 0.6), (0.25, 0.64), (0.25, 0.7), (0.19, 0.74)]
    bm = bmesh.new()
    rows = []
    for x in (0.0, 4.0):
        rows.append([bm.verts.new((x, y, z)) for y, z in prof])
    for i in range(len(prof) - 1):
        bm.faces.new((rows[0][i], rows[0][i + 1], rows[1][i + 1], rows[1][i]))
    sheet = mat("SteelSheet", (0.62, 0.63, 0.65), 0.35, 0.85)
    sheet.use_backface_culling = False                             # a thin sheet: seen from both sides
    parts.append(obj("beam", bm, sheet))
    export("SM_GuardRail", parts)


def gantry(span=12.5):
    """Start/finish gantry: two lattice towers and a truss across the road (+-span/2 on Y), red."""
    reset()
    red = mat("Frame", (0.75, 0.05, 0.04), 0.35, 0.2)
    bm = bmesh.new()
    h = 7.9
    for s in (-1, 1):
        y0 = s * span / 2
        corners = [(-0.3, y0 - 0.3), (0.3, y0 - 0.3), (0.3, y0 + 0.3), (-0.3, y0 + 0.3)]
        box(bm, (0, y0, 0.05), (0.9, 0.9, 0.1))                    # foot plate
        for x, y in corners:
            cyl(bm, (x, y, 0.1), (x, y, h), 0.05, seg=6, caps=False)
        z = 0.1
        while z < h - 0.7:                                         # zigzag bracing on each face
            for i in range(4):
                a, b = corners[i], corners[(i + 1) % 4]
                cyl(bm, (a[0], a[1], z), (b[0], b[1], z + 0.7), 0.025, seg=4, caps=False)
            z += 0.7
    # Truss across: four chords and diagonals.
    for x in (-0.3, 0.3):
        for z in (7.3, 7.9):
            cyl(bm, (x, -span / 2, z), (x, span / 2, z), 0.05, seg=6)
    n = 14
    for k in range(n):
        y0 = -span / 2 + k * span / n
        y1 = y0 + span / n
        for x in (-0.3, 0.3):
            cyl(bm, (x, y0, 7.3), (x, y1, 7.9), 0.025, seg=4, caps=False)
        cyl(bm, (-0.3, y0, 7.9), (0.3, y1, 7.9), 0.025, seg=4, caps=False)
    export("SM_Gantry", [obj("gantry", bm, red, smooth=True)], smooth_angle=0.9)


# ---------------------------------------------------------------- cars
def car_mats():
    return {
        "paint": mat("Paint", (0.6, 0.6, 0.62), 0.25, 0.4),
        "glass": mat("Glass", (0.03, 0.05, 0.07), 0.05, 0.6),
        "dark": mat("Trim", (0.03, 0.03, 0.035), 0.6, 0.0),
        "rubber": mat("Rubber", (0.02, 0.02, 0.02), 0.9, 0.0),
        "rim": mat("Rim", (0.7, 0.7, 0.72), 0.25, 0.9),
        "head": mat("HeadLamp", (1, 0.95, 0.85), 0.1, 0, 2.5),
        "tail": mat("TailLamp", (0.9, 0.03, 0.02), 0.2, 0, 2.0),
        "plate": mat("Plate", (0.92, 0.92, 0.88), 0.5, 0.0),
    }


def _taper_y(z, zlo, zhi, width, taper):
    k = 0.0 if zhi <= zlo else min(max((z - zlo) / (zhi - zlo), 0.0), 1.0)
    return width / 2 * (1 + (taper - 1) * k)


def extrude_profile(bm, pts, width, taper=1.0):
    """Side silhouette (x, z) extruded across Y; taper < 1 pulls the top in (tumblehome), linearly with height."""
    zlo = min(z for _, z in pts)
    zhi = max(z for _, z in pts)
    left = [bm.verts.new((x, -_taper_y(z, zlo, zhi, width, taper), z)) for x, z in pts]
    right = [bm.verts.new((x, _taper_y(z, zlo, zhi, width, taper), z)) for x, z in pts]
    n = len(pts)
    bm.faces.new(left[::-1])
    bm.faces.new(right)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((left[i], left[j], right[j], right[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)              # point every face outwards (Godot culls back faces)


def with_arches(rear, front, sill, top, wheels, wheel_r):
    """Body silhouette: bottom edge from rear to front, cut round each wheel, then the top line back (front to rear)."""
    ra = wheel_r + 0.07
    pts = [rear[0]]
    for wx in sorted(wheels):
        a0 = math.asin(max(-1.0, min(1.0, (sill - wheel_r) / ra)))
        for k in range(9):
            a = (math.pi - a0) + (a0 - (math.pi - a0)) * k / 8
            pts.append((wx + ra * math.cos(a), wheel_r + ra * math.sin(a)))
    pts += [front[0]] + front[1:] + top + rear[1:][::-1]
    return pts


def car(name, width, body, cabin, wheels, wheel_r, cabin_taper=0.84, lamps_z=0.75, bus=False, seams=()):
    reset()
    m = car_mats()
    parts = []
    bm = bmesh.new()
    extrude_profile(bm, body, width)
    parts.append(bevel(obj("body", bm, m["paint"]), 0.06, 2, 0.45))
    # Cabin: painted, with glass screens front and back.
    cw = width * 0.96
    bm = bmesh.new()
    extrude_profile(bm, cabin, cw, cabin_taper)
    o = obj("cabin", bm, m["paint"])
    o.data.materials.append(m["glass"])
    for p in o.data.polygons:
        if abs(p.normal.y) < 0.5 and p.normal.z < 0.92 and abs(p.normal.x) > 0.25:
            p.material_index = 1                                   # windscreen and rear screen
    parts.append(bevel(o, 0.03, 1, 0.5))
    # Side windows: the cabin outline inset 8 cm, lying on the tapered side, a hair proud of it.
    zlo = min(z for _, z in cabin)
    zhi = max(z for _, z in cabin)
    cx = sum(x for x, _ in cabin) / len(cabin)
    cz = sum(z for _, z in cabin) / len(cabin)
    win = []
    for x, z in cabin:
        dx, dz = cx - x, cz - z
        d = math.hypot(dx, dz) or 1
        win.append((x + dx / d * 0.1, max(z + dz / d * 0.1, zlo + 0.06)))
    bm = bmesh.new()
    for s in (-1, 1):
        vs = [bm.verts.new((x, s * (_taper_y(z, zlo, zhi, cw, cabin_taper) + 0.012), z)) for x, z in win]
        bm.faces.new(vs[::-1] if s > 0 else vs)                    # outline runs anticlockwise in x-z: face it outwards
    parts.append(obj("windows", bm, m["glass"]))
    # Pillars across the side windows, door seams on the body.
    bm = bmesh.new()
    wx0 = min(x for x, _ in win)
    wx1 = max(x for x, _ in win)
    pillars = [wx0 + (wx1 - wx0) * k / 6 for k in range(1, 6)] if bus else [wx0 + (wx1 - wx0) * 0.5]
    for x in pillars:
        for s in (-1, 1):
            zc = (zlo + zhi) / 2
            box(bm, (x, s * (_taper_y(zc, zlo, zhi, cw, cabin_taper) + 0.02), zc), (0.1, 0.02, zhi - zlo - 0.04),
                Matrix.Rotation(-s * math.atan((1 - cabin_taper) * cw / 2 / (zhi - zlo)), 4, "X"))
    parts.append(obj("pillars", bm, m["paint"]))
    bm = bmesh.new()
    for x in seams:
        for s in (-1, 1):
            box(bm, (x, s * (width / 2 + 0.002), (0.45 + zlo) / 2 + 0.05), (0.018, 0.01, zlo - 0.45))
    front = max(x for x, _ in body)
    rear = min(x for x, _ in body)
    for x in (front - 0.1, rear + 0.1):                            # bumpers
        box(bm, (x, 0, 0.42), (0.26, width + 0.05, 0.2))
    box(bm, (front + 0.01, 0, lamps_z - 0.08), (0.05, width * 0.42, 0.18))  # grille
    for s in (-1, 1):                                              # mirrors
        box(bm, (wx1 + 0.05 if not bus else front - 0.25, s * (width / 2 + 0.12), zlo + 0.1), (0.14, 0.18, 0.12))
    parts.append(bevel(obj("trim", bm, m["dark"]), 0.02, 1))
    bm = bmesh.new()
    for s in (-1, 1):
        box(bm, (front + 0.015, s * width * 0.35, lamps_z), (0.05, width * 0.22, 0.11))
    parts.append(obj("headlamps", bm, m["head"]))
    bm = bmesh.new()
    for s in (-1, 1):
        box(bm, (rear - 0.015, s * width * 0.38, lamps_z + 0.06), (0.05, width * 0.18, 0.13))
    parts.append(obj("taillamps", bm, m["tail"]))
    bm = bmesh.new()
    for x in (front + 0.04, rear - 0.04):
        box(bm, (x, 0, 0.42), (0.02, 0.5, 0.11))
    if bus:
        box(bm, (front + 0.02, 0, 2.62), (0.03, width * 0.7, 0.28))   # destination sign
    parts.append(obj("plates", bm, m["plate"]))
    for x in wheels:
        for s in (-1, 1):
            y = s * (width / 2 - 0.14)
            bm = bmesh.new()
            cyl(bm, (x, y - 0.12, wheel_r), (x, y + 0.12, wheel_r), wheel_r, seg=14)
            parts.append(obj("tyre", bm, m["rubber"], smooth=True))
            bm = bmesh.new()
            cyl(bm, (x, y + s * 0.1, wheel_r), (x, y + s * 0.127, wheel_r), wheel_r * 0.64, seg=10)
            parts.append(obj("rim", bm, m["rim"]))
    export(name, parts, smooth_angle=0.6)


def cars():
    # Bodies: rear and front ends (bottom corner first, then up the end), sill height, top line front to rear.
    car("SM_Car_Sedan", 1.82,
        with_arches([(-2.33, 0.32), (-2.38, 0.55), (-2.34, 0.8), (-2.2, 0.95)], [(2.33, 0.32), (2.38, 0.52), (2.34, 0.7), (2.2, 0.8)],
                    0.3, [(1.6, 0.86), (0.85, 0.93), (-1.5, 0.97)], [1.42, -1.38], 0.33),
        [(-1.58, 0.96), (0.8, 0.92), (0.05, 1.42), (-0.95, 1.43), (-1.75, 1.02)],
        [1.42, -1.38], 0.33, seams=(0.55, -0.45))
    car("SM_Car_Hatch", 1.76,
        with_arches([(-1.98, 0.32), (-2.03, 0.55), (-2.0, 0.9)], [(1.98, 0.32), (2.03, 0.5), (1.98, 0.7), (1.82, 0.8)],
                    0.3, [(1.2, 0.87), (0.6, 0.94)], [1.22, -1.24], 0.31),
        [(-1.92, 0.95), (0.58, 0.93), (-0.1, 1.48), (-1.6, 1.5), (-1.96, 1.12)],
        [1.22, -1.24], 0.31, seams=(0.4, -0.55))
    car("SM_Car_Van", 1.98,
        with_arches([(-2.58, 0.34), (-2.62, 1.1)], [(2.58, 0.34), (2.63, 0.62), (2.5, 0.95), (2.2, 1.08)],
                    0.32, [(1.6, 1.15)], [1.68, -1.62], 0.34),
        [(-2.58, 1.14), (1.55, 1.13), (0.92, 2.08), (-2.55, 2.12)],
        [1.68, -1.62], 0.34, cabin_taper=0.95, lamps_z=0.82, seams=(0.95, -0.1))
    car("SM_Car_Bus", 2.5,
        with_arches([(-5.48, 0.36), (-5.52, 1.3)], [(5.48, 0.36), (5.53, 1.3)], 0.33, [], [3.6, -3.3], 0.5),
        [(-5.46, 1.29), (5.5, 1.29), (5.42, 2.9), (-5.44, 2.9)],
        [3.6, -3.3], 0.5, cabin_taper=0.98, lamps_z=0.75, bus=True, seams=(4.6, 4.0))


# ---------------------------------------------------------------- buildings
def image(name, arr):
    h, w, _ = arr.shape
    img = bpy.data.images.new(name, w, h, alpha=False)
    img.pixels.foreach_set(np.ascontiguousarray(arr[::-1], dtype=np.float32).ravel())  # Blender rows start at the bottom
    img.file_format = "WEBP"
    img.pack()
    return img


def facade_textures(style, seed):
    """4 x 4 window bays (512 px, 128 per 3.2 m bay and storey) and the matching night-glow map."""
    rng = np.random.default_rng(seed)
    n = 512
    c = 128
    yy, xx = np.mgrid[0:n, 0:n]
    wall = {"Stone": (0.72, 0.66, 0.55), "Brick": (0.55, 0.22, 0.14), "Glass": (0.12, 0.2, 0.28)}[style]
    alb = np.ones((n, n, 4), np.float32)
    alb[..., :3] = wall
    alb[..., :3] *= (1 + rng.normal(0, 0.035, (n, n, 1))).astype(np.float32)  # grain
    if style == "Brick":  # brick courses with staggered joints
        row = yy // 6
        joint = (yy % 6 == 0) | (((xx + (row % 2) * 9) % 18) == 0)
        alb[joint, :3] = (0.62, 0.6, 0.55)
        alb[..., :3] *= (1 + 0.08 * np.sin(row * 1.7 + (xx + (row % 2) * 9) // 18 * 2.3))[..., None]
    if style == "Stone":  # stone courses
        alb[(yy % 32) == 0, :3] *= 0.8
    glow = np.zeros((n, n, 4), np.float32)
    glow[..., 3] = 1
    for by in range(4):
        for bx in range(4):
            x0, y0 = bx * c, by * c
            if style == "Glass":  # curtain wall: glass almost full, thin mullions
                wx0, wx1, wy0, wy1 = x0 + 6, x0 + c - 6, y0 + 10, y0 + c - 4
            else:
                wx0, wx1, wy0, wy1 = x0 + 30, x0 + c - 30, y0 + 26, y0 + c - 22
            frame_c = {"Stone": (0.92, 0.9, 0.85), "Brick": (0.9, 0.88, 0.82), "Glass": (0.55, 0.58, 0.6)}[style]
            alb[wy0 - 4:wy1 + 4, wx0 - 4:wx1 + 4, :3] = frame_c                     # frame
            g = np.linspace(0, 1, wy1 - wy0)[:, None, None]
            sky = np.array((0.32, 0.42, 0.52)) * (1 - g) + np.array((0.08, 0.1, 0.14)) * g  # reflection gradient
            alb[wy0:wy1, wx0:wx1, :3] = sky * rng.uniform(0.8, 1.1)
            if rng.random() < 0.35:  # curtains / blinds
                alb[wy0:wy0 + (wy1 - wy0) * rng.integers(2, 6) // 8, wx0:wx1, :3] = (0.75, 0.72, 0.62)
            if style != "Glass":
                alb[wy1 + 4:wy1 + 10, wx0 - 8:wx1 + 8, :3] = frame_c                # sill
                alb[wy0:wy1, (wx0 + wx1) // 2 - 2:(wx0 + wx1) // 2 + 2, :3] = frame_c  # glazing bar
            if rng.random() < 0.45:  # lit at night: warm or cool
                col = (1.0, 0.75, 0.4) if rng.random() < 0.75 else (0.75, 0.85, 1.0)
                glow[wy0:wy1, wx0:wx1, :3] = np.array(col) * rng.uniform(0.5, 1.0)
    return image(f"T_{style}", alb), image(f"T_{style}_Glow", glow)


def shop_textures(seed):
    """One shopfront per 4 m (256 px wide, 4.5 m tall): sign band, big window, door."""
    rng = np.random.default_rng(seed)
    w, h = 1024, 256
    alb = np.ones((h, w, 4), np.float32)
    glow = np.zeros((h, w, 4), np.float32)
    glow[..., 3] = 1
    alb[..., :3] = (0.2, 0.2, 0.22)
    signs = [(0.75, 0.1, 0.1), (0.1, 0.35, 0.6), (0.1, 0.45, 0.2), (0.85, 0.6, 0.1)]
    for k in range(4):
        x0 = k * 256
        sc = np.array(signs[k])
        alb[12:52, x0 + 10:x0 + 246, :3] = sc                                    # sign
        glow[12:52, x0 + 10:x0 + 246, :3] = sc * 0.6
        alb[64:236, x0 + 12:x0 + 170, :3] = (0.12, 0.16, 0.2)                   # window
        alb[64:236, x0 + 12:x0 + 170, :3] += np.linspace(0.25, 0, 172)[:, None, None]
        glow[70:230, x0 + 18:x0 + 164, :3] = (0.42, 0.34, 0.22)  # a soft glow, not a floodlight
        alb[84:246, x0 + 184:x0 + 238, :3] = (0.3, 0.2, 0.12)                   # door
        alb[96:180, x0 + 192:x0 + 230, :3] = (0.15, 0.18, 0.22)
    return image("T_Shop", alb), image("T_Shop_Glow", glow)


def map_uv(o, tile_u, tile_v, z0=0.0):
    """Wall UVs in metres: u along the face, v up, one texture repeat per tile."""
    me = o.data
    uv = me.uv_layers.new(name="UVMap")
    for p in me.polygons:
        n = p.normal
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            if abs(n.z) > 0.7:
                u, v = co.x, co.y
            elif abs(n.x) > abs(n.y):
                u, v = co.y * (1 if n.x > 0 else -1), co.z - z0
            else:
                u, v = co.x * (-1 if n.y > 0 else 1), co.z - z0
            uv.data[li].uv = (u / tile_u, v / tile_v)


def building(style, size, textures, shop):
    reset(keep_images=True)
    alb, glow = textures
    height = {"Low": 18.0, "Mid": 36.0, "High": 60.0}[size]
    W, D = 16.0, 20.0                     # along the road (X) and deep (Y), like the old cards
    G = 4.6                               # ground floor
    walls = mat(f"Facade_{style}", (1, 1, 1), 0.25 if style == "Glass" else 0.85, 0.3 if style == "Glass" else 0.0,
                tex=alb, glow_tex=glow)
    shopm = mat("Shopfront", (1, 1, 1), 0.5, 0.0, tex=shop[0], glow_tex=shop[1])
    trim_c = {"Stone": (0.82, 0.78, 0.68), "Brick": (0.78, 0.75, 0.68), "Glass": (0.3, 0.32, 0.35)}[style]
    trim = mat(f"Trim_{style}", trim_c, 0.8)
    roof = mat("Roof", (0.25, 0.25, 0.26), 0.9)
    parts = []
    top = height
    if style == "Glass" and size != "Low":
        top = height - 8.0                # the tower steps back at the top
    bm = bmesh.new()
    box(bm, (0, 0, (G + top) / 2), (W, D, top - G))
    o = obj("walls", bm, walls)
    map_uv(o, 12.8, 12.8, G)             # 4 bays x 4 storeys of 3.2 m per texture repeat
    parts.append(o)
    bm = bmesh.new()
    box(bm, (0, 0, G / 2), (W - 0.5, D - 0.5, G))   # shopfronts, set back under the first floor
    o = obj("shops", bm, shopm)
    map_uv(o, 16.0, G)
    parts.append(o)
    bm = bmesh.new()
    box(bm, (0, 0, G + 0.15), (W + 0.3, D + 0.3, 0.3))              # band over the shops
    box(bm, (0, 0, top + 0.45), (W + 0.6, D + 0.6, 0.9))            # cornice / parapet
    if style != "Glass":
        z = G + 3.2 * 4
        while z < top - 3:                                           # string courses every four storeys
            box(bm, (0, 0, z), (W + 0.16, D + 0.16, 0.22))
            z += 3.2 * 4
        for sx in (-1, 1):                                           # corner pilasters
            for sy in (-1, 1):
                box(bm, (sx * (W / 2 - 0.3), sy * (D / 2 - 0.3), (G + top) / 2), (0.75, 0.75, top - G))
    if top < height:                                                 # stepped crown
        box(bm, (0, 0, top + (height - top) / 2), (W - 4, D - 4, height - top))
    parts.append(obj("trim", bm, trim))
    bm = bmesh.new()
    box(bm, (0, 0, top + 0.06), (W - 0.2, D - 0.2, 0.12))            # roof deck
    rng = random.Random(hash((style, size)) & 0xFFFF)
    for k in range(rng.randint(2, 4)):                               # AC units and a stair hut
        box(bm, (rng.uniform(-5, 5), rng.uniform(-7, 7), top + 0.7), (rng.uniform(1.2, 2.2), rng.uniform(1.2, 2.0), 1.2))
    box(bm, (-4, 5, top + 1.4), (3, 3, 2.8))
    if style == "Brick":
        cyl(bm, (4, -5, top + 0.1), (4, -5, top + 4.5), 1.2, seg=10)  # water tank
    if style == "Glass":
        cyl(bm, (0, 0, height), (0, 0, height + 8), 0.12, 0.04, seg=6)  # antenna
    parts.append(obj("roof", bm, roof))
    export(f"SM_Building_{style}{size}", parts)


def buildings():
    reset()
    shop = shop_textures(7)
    for i, style in enumerate(("Stone", "Brick", "Glass")):
        tex = facade_textures(style, 10 + i)
        for size in ("Low", "Mid", "High"):
            building(style, size, tex, shop)


# ---------------------------------------------------------------- nature
def tree():
    reset()
    bark = mat("Bark", (0.25, 0.17, 0.1), 0.9)
    leaves = [mat("Leaves", (0.15, 0.25, 0.08), 0.85), mat("LeavesLight", (0.22, 0.31, 0.11), 0.85)]
    bm = bmesh.new()
    cyl(bm, (0, 0, 0), (0, 0, 3.6), 0.28, 0.16, seg=6)
    cyl(bm, (0, 0, 2.6), (0.9, 0.4, 4.0), 0.1, 0.06, seg=5)
    cyl(bm, (0, 0, 2.9), (-0.8, -0.5, 4.3), 0.1, 0.06, seg=5)
    parts = [obj("trunk", bm, bark)]
    rng = random.Random(3)
    blobs = [((0, 0, 5.6), 2.2), ((1.3, 0.6, 4.8), 1.6), ((-1.2, -0.7, 5.0), 1.7), ((0.4, -1.3, 4.6), 1.4),
             ((-0.5, 1.2, 4.7), 1.5), ((0.2, 0.1, 7.0), 1.4)]
    for i, (c, r) in enumerate(blobs):
        bm = bmesh.new()
        blob(bm, c, r, (1, 1, 0.85), 0.2, 2, i)
        parts.append(obj("crown", bm, leaves[i % 2]))
    export("SM_Tree", parts)


def pine():
    reset()
    bark = mat("Bark", (0.25, 0.17, 0.1), 0.9)
    needles = mat("Needles", (0.09, 0.17, 0.1), 0.85)
    bm = bmesh.new()
    cyl(bm, (0, 0, 0), (0, 0, 2.2), 0.22, 0.15, seg=6)
    parts = [obj("trunk", bm, bark)]
    bm = bmesh.new()
    for k, (z, r, h) in enumerate([(1.6, 2.4, 3.2), (3.4, 2.0, 3.0), (5.1, 1.6, 2.8), (6.7, 1.15, 2.5), (8.2, 0.7, 2.6)]):
        m = Matrix.Translation((0, 0, z + h / 2)) @ Matrix.Rotation(k * 0.5, 4, "Z")
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=9, radius1=r, radius2=0.05, depth=h, matrix=m)
    rng = random.Random(5)
    for v in bm.verts:
        if v.co.z > 1.6:
            v.co.x += rng.uniform(-0.12, 0.12)
            v.co.y += rng.uniform(-0.12, 0.12)
    parts.append(obj("needles", bm, needles))
    export("SM_Pine", parts)


def bush():
    reset()
    bm = bmesh.new()
    for i, (c, r) in enumerate([((0, 0, 0.45), 0.6), ((0.45, 0.2, 0.35), 0.45), ((-0.4, -0.15, 0.35), 0.45)]):
        blob(bm, c, r, (1, 1, 0.8), 0.18, 2, 20 + i)
    export("SM_Bush", [obj("bush", bm, mat("Leaves", (0.17, 0.26, 0.09), 0.85))])


def rock():
    reset()
    bm = bmesh.new()
    blob(bm, (0, 0, 0), 0.5, (1, 0.9, 0.7), 0.22, 2, 40)
    export("SM_Rock", [obj("rock", bm, mat("Rock", (0.45, 0.43, 0.4), 0.95))])


street_lamp()
traffic_light()
railing()
guard_rail()
gantry()
cars()
buildings()
tree()
pine()
bush()
rock()
