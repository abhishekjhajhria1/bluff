#!/usr/bin/env python3
"""Photographs built models with Blender for the menus.

python3 portraits.py [names...]   (needs: pip install bpy pillow)
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector
from PIL import Image

root = Path(__file__).resolve().parents[2] / 'assets'
ANIMALS = 'tiger elephant bear panda fox gorilla crocodile lion'.split()
THINGS = (
    'tomato egg slipper balloon cake rose goldTomato pie trout duck cactus hive '
    'cloud anvil crown clock oddbox dreambox'
).split()
(root / 'portraits').mkdir(exist_ok=True)


def light(scene, at, aim, size, power, color):
    d = bpy.data.lights.new('l', 'AREA')
    d.size, d.energy, d.color = size, power, color
    o = bpy.data.objects.new('l', d)
    o.location = at
    o.rotation_euler = (aim - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(o)


def shoot(name):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    model = 'tomato' if name == 'goldTomato' else name
    bpy.ops.import_scene.gltf(filepath=str(root / 'models' / f'{model}.glb'))
    if name in ANIMALS:
        aim, back, turn, size = Vector((0, -0.05, 1.32)), 2.25, 0.32, 320
        if name == 'crocodile':
            aim, turn = Vector((0.03, -0.1, 1.28)), 0.62
    else:
        pts = [o.matrix_world @ Vector(c) for o in bpy.data.objects
               if o.type == 'MESH' and o.name != 'Icosphere' for c in o.bound_box]
        lo = Vector(map(min, zip(*pts)))
        hi = Vector(map(max, zip(*pts)))
        aim = (lo + hi) / 2
        back, turn, size = (hi - lo).length * 1.85, 0.5, 192
        if name.endswith('box'):
            size = 448
    for o in bpy.context.scene.objects:
        if name == 'goldTomato' and o.type == 'MESH':
            m = bpy.data.materials.new('gold')
            m.use_nodes = True
            b = m.node_tree.nodes['Principled BSDF'].inputs
            b['Base Color'].default_value = (1, 0.52, 0.06, 1)
            b['Metallic'].default_value = 0.9
            b['Roughness'].default_value = 0.25
            o.data.materials.clear()
            o.data.materials.append(m)
    s = back / 2.25
    light(scene, aim + Vector((-2, -2.5, 2)) * s, aim, 1.6 * s, (150 if name in ANIMALS else 95) * s * s, (1, 0.93, 0.82))
    light(scene, aim + Vector((2.4, -1.6, 0.3)) * s, aim, 2 * s, (70 if name in ANIMALS else 40) * s * s, (0.8, 0.85, 1))
    light(scene, aim + Vector((0.8, 2.2, 1.6)) * s, aim, 1.5 * s, 220 * s * s, (1, 0.62, 0.72))
    world = bpy.data.worlds.new('w')
    world.use_nodes = True
    world.node_tree.nodes['Background'].inputs[0].default_value = (0.55, 0.45, 0.5, 1)
    scene.world = world
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
    cam.data.lens = 85
    cam.location = aim + Vector((math.sin(turn), -math.cos(turn), 0.16)) * back
    if name not in ANIMALS:
        cam.location.z += back * 0.4
    cam.rotation_euler = (aim - cam.location).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 20
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.view_settings.view_transform = 'Standard'
    out = root / 'portraits' / f'{name}.png'
    scene.render.filepath = str(out)
    bpy.ops.render.render(write_still=True)
    Image.open(out).quantize(200, method=Image.Quantize.FASTOCTREE).save(out, optimize=True)


for n in sys.argv[1:] or ANIMALS + THINGS:
    shoot(n)
