"""Geometry, painting and glTF plumbing for the animals.

Everything is sculpted as signed distance fields: smooth shapes that melt into
each other. Units are metres, +Y is up and characters face +Z.
"""
import io
import json
import struct

import fast_simplification
import numpy as np
import xatlas
from PIL import Image
from skimage.measure import marching_cubes

# ------------------------------------------------------------- distance fields


def v3(*a):
    return np.array(a, dtype=np.float32)


def ellipsoid(p, c, r):
    q = p - v3(*c)
    r = v3(*r)
    k0 = np.linalg.norm(q / r, axis=1)
    k1 = np.linalg.norm(q / (r * r), axis=1)
    return k0 * (k0 - 1) / np.maximum(k1, 1e-6)


def sphere(p, c, r):
    return np.linalg.norm(p - v3(*c), axis=1) - r


def capsule(p, a, b, ra, rb=None):
    """A tapered capsule from a to b."""
    rb = ra if rb is None else rb
    a, b = v3(*a), v3(*b)
    ab = b - a
    t = np.clip((p - a) @ ab / (ab @ ab), 0, 1)
    return np.linalg.norm(p - a - t[:, None] * ab, axis=1) - (ra + (rb - ra) * t)


def chain(p, points, radii):
    """Tapered capsules end to end, for trunks, tails and horns."""
    d = capsule(p, points[0], points[1], radii[0], radii[1])
    for i in range(1, len(points) - 1):
        d = np.minimum(d, capsule(p, points[i], points[i + 1], radii[i], radii[i + 1]))
    return d


def rotate(p, c, axis, degrees):
    """Space rotated about c, so shapes evaluated in it appear rotated."""
    a = np.radians(-degrees)
    x, y, z = v3(*axis) / np.linalg.norm(axis)
    co, s = np.cos(a), np.sin(a)
    m = np.array(
        [
            [co + x * x * (1 - co), x * y * (1 - co) - z * s, x * z * (1 - co) + y * s],
            [y * x * (1 - co) + z * s, co + y * y * (1 - co), y * z * (1 - co) - x * s],
            [z * x * (1 - co) - y * s, z * y * (1 - co) + x * s, co + z * z * (1 - co)],
        ],
        dtype=np.float32,
    )
    c = v3(*c)
    return (p - c) @ m.T + c


def mirror(p):
    q = p.copy()
    q[:, 0] = np.abs(q[:, 0])
    return q


def blend(k, *ds):
    """Smooth union: shapes flow into each other over about k metres."""
    out = ds[0]
    for d in ds[1:]:
        h = np.clip(0.5 + 0.5 * (d - out) / k, 0, 1)
        out = d + (out - d) * h - k * h * (1 - h)
    return out


def carve(a, b, k=0.0):
    """a with b cut out of it."""
    if k == 0:
        return np.maximum(a, -b)
    return -blend(k, -a, b)


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ----------------------------------------------------------------------- noise


def _hash(i, j, k, seed):
    n = (i * 374761393 + j * 668265263 + k * 2147483647 + seed * 1274126177) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF).astype(np.float32) / 65535


def noise(p, freq, seed=0):
    """Value noise in 0..1. `freq` may be per axis."""
    q = p * np.asarray(freq, dtype=np.float32)
    i = np.floor(q).astype(np.int64)
    f = (q - i).astype(np.float32)
    f = f * f * (3 - 2 * f)
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (
                    (f[:, 0] if dx else 1 - f[:, 0])
                    * (f[:, 1] if dy else 1 - f[:, 1])
                    * (f[:, 2] if dz else 1 - f[:, 2])
                )
                out = out + w * _hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)
    return out


def fractal(p, freq, seed=0, octaves=3):
    out, amp, total = 0, 1.0, 0.0
    for o in range(octaves):
        out = out + amp * noise(p, np.asarray(freq, np.float32) * 2**o, seed + o)
        total += amp
        amp *= 0.5
    return out / total


# ---------------------------------------------------------------------- meshes


def mesh_field(field, lo, hi, step, triangles):
    """Polygonises a distance field inside a box and thins it out."""
    lo, hi = np.array(lo, np.float32), np.array(hi, np.float32)
    n = np.ceil((hi - lo) / step).astype(int) + 1
    axes = [lo[i] + np.arange(n[i]) * step for i in range(3)]
    grid = np.stack(np.meshgrid(*axes, indexing='ij'), -1).reshape(-1, 3).astype(np.float32)
    d = np.concatenate([field(c) for c in np.array_split(grid, max(1, len(grid) // 400000))])
    verts, faces, _, _ = marching_cubes(d.reshape(n), 0, spacing=(step,) * 3)
    verts = verts.astype(np.float32) + lo
    faces = faces.astype(np.int32)
    if len(faces) > triangles:
        verts, faces = fast_simplification.simplify(
            verts, faces, target_reduction=1 - triangles / len(faces), agg=4
        )
    verts, faces = verts.astype(np.float32), faces.astype(np.int32)
    # Settle vertices back onto the true surface after thinning.
    for _ in range(3):
        verts = verts - field(verts)[:, None] * gradient(field, verts)
    return verts, faces, gradient(field, verts)


def gradient(field, p, e=0.0015):
    g = np.stack(
        [
            field(p + v3(e, 0, 0)) - field(p - v3(e, 0, 0)),
            field(p + v3(0, e, 0)) - field(p - v3(0, e, 0)),
            field(p + v3(0, 0, e)) - field(p - v3(0, 0, e)),
        ],
        1,
    )
    return (g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-8)).astype(np.float32)


def mesh_ball(center, radius, rings=12, segments=18, cut=None):
    """A UV sphere about +Z. `cut(p)` drops the faces where it is true."""
    verts, faces = [], []
    for i in range(rings + 1):
        a = np.pi * i / rings
        for j in range(segments):
            b = 2 * np.pi * j / segments
            verts.append([np.sin(a) * np.cos(b), np.sin(a) * np.sin(b), np.cos(a)])
    for i in range(rings):
        for j in range(segments):
            a, b = i * segments + j, i * segments + (j + 1) % segments
            c, d = a + segments, b + segments
            if i:
                faces.append([a, c, b])
            if i < rings - 1:
                faces.append([b, c, d])
    n = np.array(verts, np.float32)
    f = np.array(faces, np.int32)
    if cut is not None:
        f = f[~cut(n[f].mean(1))]
        used, inverse = np.unique(f, return_inverse=True)
        n, f = n[used], inverse.reshape(-1, 3).astype(np.int32)
    r = np.array(radius, np.float32)
    normals = n / r
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    return n * r + v3(*center), f, normals.astype(np.float32)


def mesh_dome(center, radius, axis, degrees=90, rings=7, segments=20):
    """The cap of a sphere within `degrees` of `axis`: an eyelid."""
    axis = v3(*axis) / np.linalg.norm(axis)
    side = np.cross(axis, v3(1, 0, 0) if abs(axis[0]) < 0.9 else v3(0, 1, 0))
    side /= np.linalg.norm(side)
    up = np.cross(axis, side)
    n, faces = [axis], []
    for i in range(1, rings + 1):
        a = np.radians(degrees) * i / rings
        for j in range(segments):
            b = 2 * np.pi * j / segments
            n.append(axis * np.cos(a) + (side * np.cos(b) + up * np.sin(b)) * np.sin(a))
    for j in range(segments):
        faces.append([0, 1 + j, 1 + (j + 1) % segments])
    for i in range(rings - 1):
        for j in range(segments):
            a = 1 + i * segments + j
            b = 1 + i * segments + (j + 1) % segments
            faces += [[a, a + segments, b], [b, a + segments, b + segments]]
    n = np.array(n, np.float32)
    return n * radius + v3(*center), np.array(faces, np.int32), n


class Part:
    """A mesh with functions that say how it looks and what moves it.

    paint(p, n) -> rgb (0-1 sRGB), roughness, metallic
    bump(p)     -> height in metres, turned into the normal map
    bones(p)    -> {bone name: weight}
    """

    def __init__(self, name, mesh, paint, bones, bump=None, detail=1.0):
        self.name = name
        self.verts, self.faces, self.normals = mesh
        self.paint, self.bones, self.bump = paint, bones, bump
        self.detail = detail
        # Placement applied after painting: scale about a point, then a shift.
        self.place = None

    def placed(self):
        if self.place is None:
            return self.verts
        about, scale, shift = self.place
        return about + (self.verts - about) * scale + shift


# ------------------------------------------------------------- baking & export


def _rasterise(uv, faces, size):
    """For each texel: which triangle covers it, and where in that triangle."""
    owner = np.full((size, size), -1, np.int32)
    bary = np.zeros((size, size, 3), np.float32)
    pts = uv * size - 0.5
    for t, tri in enumerate(faces):
        a, b, c = pts[tri]
        x0, y0 = np.floor(np.min([a, b, c], 0)).astype(int)
        x1, y1 = np.ceil(np.max([a, b, c], 0)).astype(int) + 1
        x0, y0, x1, y1 = max(x0, 0), max(y0, 0), min(x1, size), min(y1, size)
        area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(area) < 1e-9 or x1 <= x0 or y1 <= y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
        w1 = ((xs - a[0]) * (c[1] - a[1]) - (ys - a[1]) * (c[0] - a[0])) / area
        w2 = ((b[0] - a[0]) * (ys - a[1]) - (b[1] - a[1]) * (xs - a[0])) / area
        w0 = 1 - w1 - w2
        # Reach slightly past the edges so seams don't show.
        slack = -1.0 / max(1.0, np.sqrt(abs(area)))
        inside = (w0 >= slack) & (w1 >= slack) & (w2 >= slack)
        inside &= (owner[y0:y1, x0:x1] < 0) | ((w0 >= 0) & (w1 >= 0) & (w2 >= 0))
        owner[y0:y1, x0:x1][inside] = t
        bary[y0:y1, x0:x1][inside] = np.stack([w0, w1, w2], -1)[inside]
    return owner, bary


def _dilate(images, mask, rounds=6):
    for _ in range(rounds):
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            m2 = np.roll(mask, (dy, dx), (0, 1))
            new = m2 & ~mask
            for im in images:
                im[new] = np.roll(im, (dy, dx), (0, 1))[new]
            mask = mask | new
    return images


def _tangents(v, uv, n, f):
    e1, e2 = v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]
    d1, d2 = uv[f[:, 1]] - uv[f[:, 0]], uv[f[:, 2]] - uv[f[:, 0]]
    det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
    det = np.where(np.abs(det) < 1e-12, 1e-12, det)[:, None]
    t = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) / det
    b = (e2 * d1[:, :1] - e1 * d2[:, :1]) / det
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-12)
    b /= np.maximum(np.linalg.norm(b, axis=1, keepdims=True), 1e-12)
    vt, vb = np.zeros_like(v), np.zeros_like(v)
    for i in range(3):
        np.add.at(vt, f[:, i], t)
        np.add.at(vb, f[:, i], b)
    vt -= n * np.sum(vt * n, 1, keepdims=True)
    length = np.linalg.norm(vt, axis=1, keepdims=True)
    fallback = np.cross(n, np.where(np.abs(n[:, :1]) < 0.9, v3(1, 0, 0), v3(0, 1, 0)))
    vt = np.where(length > 1e-6, vt / np.maximum(length, 1e-6), fallback)
    vt /= np.linalg.norm(vt, axis=1, keepdims=True)
    # glTF's V runs down the image, which flips the bitangent.
    sign = np.where(np.sum(np.cross(n, vt) * vb, 1) < 0, -1.0, 1.0)
    return np.concatenate([vt, sign[:, None]], 1).astype(np.float32)


def bake(parts, size):
    """Unwraps all the parts into one texture set and paints it."""
    v = np.concatenate([p.placed() for p in parts])
    sculpted = np.concatenate([p.verts for p in parts])
    n = np.concatenate([p.normals for p in parts])
    offsets = np.cumsum([0] + [len(p.verts) for p in parts])
    f = np.concatenate([p.faces + o for p, o in zip(parts, offsets)])
    part_of_face = np.concatenate([np.full(len(p.faces), i) for i, p in enumerate(parts)])

    # Parts with more detail get more texture: unwrap them at a larger scale.
    scale = np.concatenate([np.full(len(p.verts), p.detail) for p in parts])[:, None]
    atlas = xatlas.Atlas()
    atlas.add_mesh(v * scale, f.astype(np.uint32), n)
    chart = xatlas.ChartOptions()
    chart.max_cost = 4.0
    pack = xatlas.PackOptions()
    pack.resolution, pack.padding, pack.bilinear = size, 3, True
    atlas.generate(chart, pack)
    remap, f, uv = atlas[0]
    f = f.astype(np.int32)
    v, n, sculpted = v[remap], n[remap], sculpted[remap]
    uv = uv.astype(np.float32)
    tangent = _tangents(v, uv, n, f)

    owner, bary = _rasterise(uv, f, size)
    mask = owner >= 0
    tri, w = f[owner[mask]], bary[mask]

    def lerp(a):
        return np.einsum('ij,ijk->ik', w, a[tri])

    tp, tn, tt = lerp(sculpted), lerp(n), lerp(tangent)
    tn /= np.linalg.norm(tn, axis=1, keepdims=True)
    tb = np.cross(tn, tt[:, :3]) * np.sign(tt[:, 3:])
    tpart = part_of_face[owner[mask]]

    rgb = np.zeros((mask.sum(), 3), np.float32)
    rough = np.zeros(mask.sum(), np.float32)
    metal = np.zeros(mask.sum(), np.float32)
    bent = np.tile(v3(0, 0, 1), (mask.sum(), 1))
    for i, part in enumerate(parts):
        s = tpart == i
        if not s.any():
            continue
        c, r, m = part.paint(tp[s], tn[s])
        rgb[s], rough[s], metal[s] = c, r, m
        if part.bump is not None:
            e = 0.0012
            h0 = part.bump(tp[s])
            g = np.stack([(part.bump(tp[s] + d) - h0) / e for d in (v3(e, 0, 0), v3(0, e, 0), v3(0, 0, e))], 1)
            g -= tn[s] * np.sum(g * tn[s], 1, keepdims=True)
            pn = tn[s] - g
            pn /= np.linalg.norm(pn, axis=1, keepdims=True)
            t = tt[s, :3]
            bent[s] = np.stack([np.sum(pn * t, 1), np.sum(pn * tb[s], 1), np.sum(pn * tn[s], 1)], 1)

    def image(values, channels=3):
        out = np.zeros((size, size, channels), np.float32)
        out[mask] = values
        return out

    base = image(rgb)
    normal = image(bent * 0.5 + 0.5)
    orm = image(np.stack([np.ones_like(rough), rough, metal], 1))
    base, normal, orm = _dilate([base, normal, orm], mask.copy())
    normal[~mask & (normal.sum(-1) == 0)] = (0.5, 0.5, 1)

    names, weights = [], []
    for i, part in enumerate(parts):
        verts_of = np.unique(f[part_of_face == i])
        for bone, value in part.bones(sculpted[verts_of]).items():
            if bone not in names:
                names.append(bone)
                weights.append(np.zeros(len(v), np.float32))
            weights[names.index(bone)][verts_of] = value
    return dict(v=v, n=n, uv=uv, t=tangent, f=f, names=names, weights=np.stack(weights, 1),
                base=base, normal=normal, orm=orm)


def _png(a, size=None):
    im = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
    if size and im.width != size:
        im = im.resize((size, size), Image.LANCZOS)
    out = io.BytesIO()
    im.save(out, 'PNG', optimize=True)
    return out.getvalue()


def write_glb(path, name, baked, skeleton):
    """skeleton: {bone: (parent or None, (x, y, z))} in rest pose, parents first."""
    blob, views, accessors = bytearray(), [], []

    def view(data, target=None):
        while len(blob) % 4:
            blob.append(0)
        views.append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': len(data)} | ({'target': target} if target else {}))
        blob.extend(data)
        return len(views) - 1

    def accessor(a, kind, component, target=None, bounds=False):
        acc = {'bufferView': view(a.tobytes(), target), 'componentType': component, 'count': len(a), 'type': kind}
        if bounds:
            acc |= {'min': a.min(0).tolist(), 'max': a.max(0).tolist()}
        accessors.append(acc)
        return len(accessors) - 1

    order = list(skeleton)
    v, w = baked['v'], baked['weights']
    top = np.argsort(-w, 1)[:, :4]
    top_w = np.take_along_axis(w, top, 1)
    top_w /= top_w.sum(1, keepdims=True)
    to_joint = np.array([order.index(b) for b in baked['names']], np.uint8)
    joints = to_joint[top]
    if joints.shape[1] < 4:
        joints = np.pad(joints, ((0, 0), (0, 4 - joints.shape[1])))
        top_w = np.pad(top_w, ((0, 0), (0, 4 - top_w.shape[1])))
    joints[top_w == 0] = 0

    attributes = {
        'POSITION': accessor(v.astype('<f4'), 'VEC3', 5126, 34962, True),
        'NORMAL': accessor(baked['n'].astype('<f4'), 'VEC3', 5126, 34962),
        'TANGENT': accessor(baked['t'].astype('<f4'), 'VEC4', 5126, 34962),
        'TEXCOORD_0': accessor(baked['uv'].astype('<f4'), 'VEC2', 5126, 34962),
        'JOINTS_0': accessor(joints.astype(np.uint8), 'VEC4', 5121, 34962),
        'WEIGHTS_0': accessor(top_w.astype('<f4'), 'VEC4', 5126, 34962),
    }
    indices = accessor(baked['f'].astype('<u4').reshape(-1), 'SCALAR', 5125, 34963)

    if len(order) == 1:
        # Nothing bends, so it's a plain mesh with no skeleton.
        del attributes['JOINTS_0'], attributes['WEIGHTS_0']

    nodes, at = [], {b: np.array(p, float) for b, (_, p) in skeleton.items()}
    for b, (parent, _) in skeleton.items():
        local = at[b] - (at[parent] if parent else 0)
        node = {'name': b, 'translation': local.tolist()}
        children = [order.index(c) for c in order if skeleton[c][0] == b]
        if children:
            node['children'] = children
        nodes.append(node)
    rigid = len(order) == 1
    inverse = np.tile(np.eye(4, dtype='<f4'), (len(order), 1, 1))
    for i, b in enumerate(order):
        inverse[i, 3, :3] = -at[b]
    ibm = accessor(inverse.reshape(-1, 16), 'MAT4', 5126)
    nodes.append({'name': f'{name}_body', 'mesh': 0} | ({} if rigid else {'skin': 0}))
    roots = [order.index(b) for b in order if skeleton[b][0] is None]
    nodes.append({'name': name, 'children': roots + [len(nodes) - 1]})

    size = baked['base'].shape[0]
    images = [_png(baked['base']), _png(baked['normal']), _png(baked['orm'], size // 2)]
    gltf = {
        'asset': {'version': '2.0', 'generator': 'bluff animal workshop'},
        'scene': 0,
        'scenes': [{'nodes': [len(nodes) - 1]}],
        'nodes': nodes,
        'meshes': [{'name': name, 'primitives': [{'attributes': attributes, 'indices': indices, 'material': 0}]}],
        'skins': [] if rigid else [{'joints': list(range(len(order))), 'inverseBindMatrices': ibm, 'skeleton': roots[0]}],
        'materials': [{
            'name': name,
            'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicRoughnessTexture': {'index': 2}},
            'normalTexture': {'index': 1},
        }],
        'textures': [{'source': i, 'sampler': 0} for i in range(3)],
        'samplers': [{'magFilter': 9729, 'minFilter': 9987}],
        'images': [{'bufferView': view(d), 'mimeType': 'image/png'} for d in images],
        'accessors': accessors,
        'bufferViews': views,
    }
    while len(blob) % 4:
        blob.append(0)
    if rigid:
        del gltf['skins']
    gltf['buffers'] = [{'byteLength': len(blob)}]
    head = json.dumps(gltf, separators=(',', ':')).encode()
    head += b' ' * (-len(head) % 4)
    with open(path, 'wb') as out:
        out.write(struct.pack('<4sII', b'glTF', 2, 28 + len(head) + len(blob)))
        out.write(struct.pack('<I4s', len(head), b'JSON') + head)
        out.write(struct.pack('<I4s', len(blob), b'BIN\0') + bytes(blob))
