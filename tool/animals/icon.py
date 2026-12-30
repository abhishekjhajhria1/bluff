#!/usr/bin/env python3
"""Draws the app icon: the dream's moon with its eye open.

python3 icon.py   (needs: pip install bpy pillow numpy)
"""
import json
import math
from pathlib import Path

import bpy
import numpy as np
from mathutils import Quaternion, Vector
from PIL import Image

root = Path(__file__).resolve().parents[2]
raw = root / 'build' / 'icon.png'
raw.parent.mkdir(exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
bpy.ops.import_scene.gltf(filepath=str(root / 'assets/models/moon.glb'))
rig = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
# Lids open about the world's sideways axis, whatever way the bones rest.
for name, angle in (('lidTop', -0.62), ('lidBottom', 0.50)):
    b = rig.pose.bones[name]
    rest = b.bone.matrix_local.to_quaternion()
    b.rotation_mode = 'QUATERNION'
    b.rotation_quaternion = rest.inverted() @ Quaternion((1, 0, 0), angle) @ rest


def light(at, size, power, color):
    d = bpy.data.lights.new('l', 'AREA')
    d.size, d.energy, d.color = size, power, color
    o = bpy.data.objects.new('l', d)
    o.location = at
    o.rotation_euler = (-Vector(at)).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(o)


light((-3, -4, 3.5), 2.5, 250, (1, 0.93, 0.84))
light((4, -2, -1.5), 3, 130, (1, 0.45, 0.62))
world = bpy.data.worlds.new('w')
world.use_nodes = True
world.node_tree.nodes['Background'].inputs[0].default_value = (0.30, 0.20, 0.32, 1)
scene.world = world
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
cam.data.lens = 85
cam.location = (0, -7.4, 0)
cam.rotation_euler = (math.pi / 2, 0, 0)
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = 'CYCLES'
scene.cycles.samples = 32
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.render.resolution_x = scene.render.resolution_y = 1024
scene.view_settings.view_transform = 'Standard'
scene.render.filepath = str(raw)
bpy.ops.render.render(write_still=True)

moon = Image.open(raw).convert('RGBA')
y = np.linspace(0, 1, 1024)[:, None, None]
stops = [(0.0, (46, 16, 92)), (0.45, (214, 52, 128)), (0.8, (255, 146, 84)), (1.0, (255, 200, 120))]
sky = np.zeros((1024, 1024, 3))
for (a, ca), (b, cb) in zip(stops, stops[1:]):
    t = np.clip((y - a) / (b - a), 0, 1)
    sky = np.where((y >= a), np.array(ca) * (1 - t) + np.array(cb) * t, sky)
sky = Image.fromarray(sky.astype(np.uint8)).convert('RGBA')


def icon(size, fill):
    """The moon filling [fill] of a square sky."""
    out = sky.copy()
    box = moon.getbbox()
    m = moon.crop(box)
    s = int(1024 * fill)
    m = m.resize((s, round(s * m.height / m.width)), Image.LANCZOS)
    out.alpha_composite(m, ((1024 - m.width) // 2, (1024 - m.height) // 2))
    return out.convert('RGB').resize((size, size), Image.LANCZOS)


res = root / 'android/app/src/main/res'
for name, k in (('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)):
    icon(int(48 * k), 0.86).save(res / f'mipmap-{name}/ic_launcher.png')
    # Adaptive icons are cropped to the middle two thirds.
    icon(int(108 * k), 0.58).save(res / f'mipmap-{name}/ic_launcher_full.png')
(res / 'mipmap-anydpi-v26').mkdir(exist_ok=True)
(res / 'mipmap-anydpi-v26/ic_launcher.xml').write_text(
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@mipmap/ic_launcher_full"/>\n'
    '    <foreground android:drawable="@android:color/transparent"/>\n'
    '</adaptive-icon>\n')
ios = root / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
for i in json.loads((ios / 'Contents.json').read_text())['images']:
    if 'filename' in i:
        px = float(i['size'].split('x')[0]) * int(i.get('scale', '1x')[0])
        icon(round(px), 0.86).save(ios / i['filename'])
icon(512, 0.86).save(raw)
