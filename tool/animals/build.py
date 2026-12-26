#!/usr/bin/env python3
"""Builds the animals, props and sky into assets/models. See README.md here."""
import sys
import time
from multiprocessing import Pool
from pathlib import Path

import numpy as np
from PIL import Image

import props
import species
from sculpt import bake, write_glb

OUT = Path(__file__).resolve().parents[2] / 'assets' / 'models'
MAKERS = {f.__name__: f for f in species.ALL + props.ALL}


def make(name):
    t = time.time()
    OUT.mkdir(parents=True, exist_ok=True)
    if name == 'sky':
        path = OUT / 'sky.jpg'
        Image.fromarray((np.clip(props.sky(), 0, 1) * 255 + 0.5).astype(np.uint8)).save(path, quality=90)
        return f'sky: {path.stat().st_size // 1024} KB, {time.time() - t:.0f}s'
    a = MAKERS[name]()
    baked = bake(a.parts, a.texture)
    path = OUT / f'{a.name}.glb'
    write_glb(path, a.name, baked, a.bones)
    return f'{a.name}: {len(baked["f"])} triangles, {len(a.bones)} joints, {path.stat().st_size // 1024} KB, {time.time() - t:.0f}s'


if __name__ == '__main__':
    names = sys.argv[1:] or [*MAKERS, 'sky']
    with Pool(min(3, len(names))) as pool:
        for line in pool.imap_unordered(make, names):
            print(line, flush=True)
