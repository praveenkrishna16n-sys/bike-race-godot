"""App icon: the Naked Triple and rider (no big sponsor logos) rendered at a low three-quarter angle, leaning into a corner, on a
warm sunset tile with speed streaks. Writes a 1024 px icon plus the Android adaptive-icon layers.

usage: blender -b --factory-startup --python tools/make_icon.py -- assets/bikes assets/ui
"""
import math, os, sys
import bpy
import numpy as np

SRC, OUT = sys.argv[sys.argv.index("--") + 1:][:2]
S = 1024
FRONT, REAR = (0.725, 0.295), (-0.725, 0.305)  # Catalog: Naked wheel x and radius, metres

bpy.ops.wm.read_factory_settings(use_empty=True)
for name, loc in (("SM_Bike_Naked", None), ("SM_Rider_Naked", None),
                  ("SM_Bike_Naked_WheelF", FRONT), ("SM_Bike_Naked_WheelR", REAR)):
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name + ".glb"))
    if loc:  # wheels are modelled round their axle
        for o in set(bpy.context.scene.objects) - before:
            if o.parent is None:
                o.location = (loc[0], 0, loc[1])
rig = bpy.data.objects.new("Rig", None)
bpy.context.scene.collection.objects.link(rig)
for o in bpy.context.scene.objects:
    if o.parent is None and o is not rig:
        o.parent = rig
rig.rotation_euler = (math.radians(-14), 0, 0)  # leaning into a corner

scene = bpy.context.scene
scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items.keys() else "BLENDER_EEVEE"
scene.render.resolution_x = scene.render.resolution_y = S
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
scene.collection.objects.link(cam)
scene.camera = cam
cam.data.lens = 50
cam.location = (2.6, -2.75, 0.5)  # front-left, low: the bike looks fast and big
target = bpy.data.objects.new("Target", None)
scene.collection.objects.link(target)
target.location = (-0.02, 0, 0.66)
track = cam.constraints.new("TRACK_TO")
track.target = target
track.track_axis = "TRACK_NEGATIVE_Z"
track.up_axis = "UP_Y"
for energy, rot in ((4.5, (50, 0, -40)), (2.0, (60, 0, 140))):  # warm key from the front, cool rim from behind
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = energy
    sun.rotation_euler = [math.radians(a) for a in rot]
    scene.collection.objects.link(sun)
world = bpy.data.worlds.new("W")
world.color = (0.5, 0.45, 0.42)
scene.world = world
path = os.path.join(OUT, "_bike_alpha.png")
scene.render.filepath = path
bpy.ops.render.render(write_still=True)

# Composite: rounded sunset tile, speed streaks, the bike with a soft shadow.
img = bpy.data.images.load(path)
bike = np.array(img.pixels[:]).reshape(S, S, 4)[::-1]  # Blender rows run bottom-up
rows, cols = np.nonzero(bike[..., 3] > 0.05)
bike = np.roll(bike, (S // 2 - (rows.min() + rows.max()) // 2, S // 2 - (cols.min() + cols.max()) // 2), axis=(0, 1))  # centre it
left = (S // 2 - (cols.max() - cols.min()) // 2) / S  # where the rear wheel now starts
y, x = np.mgrid[0:S, 0:S] / S
top, bottom = np.array([1.0, 0.62, 0.12]), np.array([0.86, 0.12, 0.22])
tile = top * (1 - y[..., None]) + bottom * y[..., None]
tile *= 1 - 0.35 * ((x[..., None] - 0.5) ** 2 + (y[..., None] - 0.45) ** 2)  # vignette
for sy, start in ((0.36, 0.0), (0.46, 0.06), (0.58, 0.02), (0.68, 0.1)):  # speed streaks trailing the bike
    length = left + 0.04
    band = np.exp(-((y - sy) / 0.008) ** 2) * (x > start) * (x < length) * ((x - start) / (length - start))
    tile = tile * (1 - 0.45 * band[..., None]) + 0.45 * band[..., None]
shadow = np.roll(bike[..., 3], (18, 14), axis=(0, 1)) * 0.35
tile *= 1 - shadow[..., None]
a = bike[..., 3:4]
rgb = tile * (1 - a) + bike[..., :3] * a
r, pad = 0.18, 0.06  # rounded tile with a clear margin, as Mac icons are drawn
cx, cy = np.clip(x, pad + r, 1 - pad - r), np.clip(y, pad + r, 1 - pad - r)
mask = np.clip((r - np.hypot(x - cx, y - cy)) * S + 0.5, 0, 1)


def save(name, pixels, alpha):
    out = bpy.data.images.new(name, S, S, alpha=True)
    out.pixels = np.dstack([pixels, alpha])[::-1].ravel()
    out.filepath_raw = os.path.join(OUT, name + ".png")
    out.file_format = "PNG"
    out.save()


save("icon", rgb, mask)
# Android adaptive icon: the launcher crops to a circle or squircle, so the bike layer keeps to the middle 70%.
idx = (np.arange(S) - S * 0.15) / 0.7
ok = (idx >= 0) & (idx < S)
src = np.clip(idx, 0, S - 1).astype(int)
fg = bike[src][:, src] * (ok[:, None] & ok[None, :])[..., None]
save("icon_foreground", fg[..., :3], fg[..., 3])  # ...bike layer...
save("icon_background", tile, np.ones((S, S)))         # ...and the tile behind it
os.remove(path)
assert mask[S // 2, S // 2] == 1 and mask[0, 0] == 0 and a.max() > 0.9, "icon has a tile, corners and a bike"
print("ICON written")
