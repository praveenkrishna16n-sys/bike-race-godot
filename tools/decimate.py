"""Cut each GLB down to a triangle budget (Blender's collapse decimation keeps UVs and shape), re-embedding
its textures. Run dedupe_textures.py afterwards to pull the textures back out.

usage: blender -b -P tools/decimate.py -- assets/bikes
"""
import os, sys
import bpy

BUDGET = {"Rider": 18000, "Wheel": 2500, "Bike": 28000}  # triangles per file, by name


def budget(name):
    for key in ("Rider", "Wheel"):
        if key in name:
            return BUDGET[key]
    return BUDGET["Bike"]


def tris(objs):
    return sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)


folder = sys.argv[sys.argv.index("--") + 1]
for name in sorted(os.listdir(folder)):
    if not name.endswith(".glb"):
        continue
    path = os.path.join(folder, name)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    before = tris(meshes)
    ratio = budget(name) / max(before, 1)
    if ratio >= 1.0:
        print(f"{name}: {before} tris, kept")
        continue
    for o in meshes:
        m = o.modifiers.new("Decimate", "DECIMATE")
        m.ratio = ratio
        m.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=m.name)
    after = tris(meshes)
    assert after <= budget(name) * 1.2, (name, after)  # self-check: the budget was met
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_image_format="AUTO", export_yup=True)
    print(f"{name}: {before} -> {after} tris")
