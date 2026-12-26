#!/usr/bin/env python3
"""Renders built animals with Blender so they can be judged up close.

python3 preview.py out.png tiger elephant ...   (needs: pip install bpy)
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

out, *names = sys.argv[1:]
turn = 0.0
if names and names[0].startswith('--turn='):
    turn = math.radians(float(names.pop(0)[7:]))
models = Path(__file__).resolve().parents[2] / 'assets' / 'models'
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
gap = 1.0
for i, name in enumerate(names):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(models / f'{name}.glb'))
    for o in set(bpy.data.objects) - before:
        if o.parent is None:
            o.location.x += (i - (len(names) - 1) / 2) * gap
            o.rotation_mode = 'XYZ'
            o.rotation_euler.z += turn


def light(at, size, power, color):
    d = bpy.data.lights.new('l', 'AREA')
    d.size, d.energy, d.color = size, power, color
    o = bpy.data.objects.new('l', d)
    o.location = at
    o.rotation_euler = (Vector((0, 0, 1)) - Vector(at)).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(o)


light((-2, -2.5, 3), 1.6, 160, (1, 0.93, 0.82))
light((2.8, -1.6, 1.6), 2.0, 60, (0.75, 0.86, 1))
light((0.5, 2.5, 2.6), 1.5, 140, (1, 0.8, 0.6))
bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.72, 0.735))
table = bpy.context.object
table.scale = (gap * len(names) + 1, 0.9, 0.06)
mat = bpy.data.materials.new('felt')
mat.use_nodes = True
mat.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.02, 0.16, 0.10, 1)
table.data.materials.append(mat)
world = bpy.data.worlds.new('w')
world.use_nodes = True
world.node_tree.nodes['Background'].inputs[0].default_value = (0.09, 0.07, 0.10, 1)
scene.world = world
cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam'))
cam.data.lens = 60
wide = gap * len(names)
dist = max(2.2, wide * 1.62)
cam.location = (0, -dist, 1.42)
cam.rotation_euler = (Vector((0, 0, 1.10)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
scene.collection.objects.link(cam)
scene.camera = cam
scene.render.engine = 'CYCLES'
scene.cycles.samples = 24
scene.cycles.use_denoising = True
scene.render.resolution_x = min(2000, 700 * len(names))
scene.render.resolution_y = 700 if len(names) < 3 else 640
scene.view_settings.view_transform = 'Standard'
scene.render.filepath = out
bpy.ops.render.render(write_still=True)
