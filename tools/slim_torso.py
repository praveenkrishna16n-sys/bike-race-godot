"""Slim each rider's upper body: from the waist up to the shoulders the body is pulled in sideways (up to 22%),
so the head shows clearly from the chase camera. Hips and legs are untouched. Needs riders already split by
split_head.py, with their textures folder beside them; run dedupe_textures.py afterwards.

usage: blender -b --factory-startup --python tools/slim_torso.py -- assets/bikes
"""
import os, sys
import bpy

SLIM = 0.22  # how much narrower the shoulders get
TORSO = 0.55  # metres from the neck down to where the slimming starts (the waist)

folder = sys.argv[sys.argv.index("--") + 1]
for name in sorted(os.listdir(folder)):
    if not (name.startswith("SM_Rider_") and name.endswith(".glb")):
        continue
    path = os.path.join(folder, name)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    head = bpy.data.objects["Head"]
    body = [o for o in bpy.context.scene.objects if o.type == "MESH" and o is not head][0]
    neck = head.matrix_world.translation.z
    waist = neck - TORSO
    mw, inv = body.matrix_world, body.matrix_world.inverted()
    pts = [mw @ v.co for v in body.data.vertices]
    hips = [p.y for p in pts if waist - 0.1 < p.z < waist + 0.1]
    mid = sum(hips) / len(hips)  # the body's centre line, side to side (Blender y is the bike's width)
    moved = 0
    for v, p in zip(body.data.vertices, pts):
        t = min(max((p.z - waist) / (neck - waist), 0.0), 1.0)
        k = 1.0 - SLIM * t * t * (3 - 2 * t)  # smooth from the waist up
        if k < 1.0:
            p.y = mid + (p.y - mid) * k
            v.co = inv @ p
            moved += 1
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_image_format="AUTO", export_yup=True)
    print(f"SLIM {name}: {moved} of {len(pts)} body verts pulled in, waist {waist:.2f} m, neck {neck:.2f} m")
