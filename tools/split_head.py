"""Split each rider's helmet off into its own node ("Head", pivot at the neck) so the game can turn the head.
The helmet (and the face inside it) use their own materials, so the head is the materials lying wholly above the neck.
Run dedupe_textures.py afterwards (Blender re-embeds the textures on export).

usage: blender -b --factory-startup --python tools/split_head.py -- assets/bikes
"""
import os, sys
import bpy
from mathutils import Vector

HELMET = 0.40  # metres: materials wholly within this distance of the top of the rider form the head

folder = sys.argv[sys.argv.index("--") + 1]
for name in sorted(os.listdir(folder)):
    if not (name.startswith("SM_Rider_") and name.endswith(".glb")):
        continue
    path = os.path.join(folder, name)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    assert len(meshes) == 1, (name, "already split?")
    body = meshes[0]
    mw = body.matrix_world
    top = max((mw @ v.co).z for v in body.data.vertices)
    neck = top - HELMET
    # The head is every material lying wholly above the neck: the helmet plus the face and eyes inside it.
    low = {}
    for p in body.data.polygons:
        z = min((mw @ body.data.vertices[k].co).z for k in p.vertices)
        low[p.material_index] = min(low.get(p.material_index, z), z)
    head_mats = {m for m, z in low.items() if z > neck}
    for v in body.data.vertices:  # imported meshes start fully selected
        v.select = False
    for e in body.data.edges:
        e.select = False
    for p in body.data.polygons:
        p.select = p.material_index in head_mats
        if p.select:
            for k in p.vertices:
                body.data.vertices[k].select = True
    helmet = [p for p in body.data.polygons if p.select]
    assert helmet, (name, "no helmet found")
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    head = [o for o in bpy.context.scene.objects if o.type == "MESH" and o is not body][0]
    head.name = "Head"
    # Pivot at the neck: under the helmet's middle, at its bottom edge.
    pts = [head.matrix_world @ v.co for v in head.data.vertices]
    pivot = Vector(((min(p.x for p in pts) + max(p.x for p in pts)) / 2, (min(p.y for p in pts) + max(p.y for p in pts)) / 2, min(p.z for p in pts)))
    bpy.context.scene.cursor.location = pivot
    bpy.ops.object.select_all(action="DESELECT")
    head.select_set(True)
    bpy.context.view_layer.objects.active = head
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_image_format="AUTO", export_yup=True)
    print(f"SPLIT {name}: head {len(helmet)} faces, body {len(body.data.polygons)} faces, neck at {pivot.z:.2f} m")
