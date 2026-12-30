"""The eight animals: what makes each one itself."""
from anatomy import *  # noqa: F403


class Animal:
    def __init__(self, name, build, texture=1024):
        self.name, self.build, self.texture = name, build, texture
        self.parts, self.bones = [], dict(SKELETON)

    def scale_head(self, scale, shift=(0, -0.045, 0.012)):
        """Resizes the finished head, with everything attached to it."""
        joints = {'head'}
        for bone, (parent, _) in self.bones.items():
            if parent in joints:
                joints.add(bone)
        shift = v3(*shift)
        for part in self.parts:
            if set(part.bones(part.verts[:1])) & joints and part.name not in ('body', 'jacket', 'hands'):
                part.place = (HEAD, scale, shift)
        for bone in joints - {'head'}:
            parent, at = self.bones[bone]
            self.bones[bone] = (parent, tuple(HEAD + (v3(*at) - HEAD) * scale + shift))
        return self

    def add(self, *parts):
        for p in parts:
            self.parts += p if isinstance(p, list) else [p]

    def eyes(self, field, **kw):
        parts, bones = eyes(field, **kw)
        self.add(parts)
        self.bones |= bones

    def head(self, field, paint, bump, ear=None, jaw=None, jaw_paint=None, hinge=(0, -0.055, 0.02), tris=4200,
             reach=0.30, wide=0.27, top=0.32, low=0.25, bones=None, detail=1.35):
        """`ear` is (base, direction): what lies beyond the base moves with the ear."""
        self.bones['jaw'] = ('head', tuple(HEAD + v3(*hinge)))
        if ear:
            base, direction = v3(*ear[0]), v3(*ear[1]) / np.linalg.norm(ear[1])
            for side, s in (('L', 1), ('R', -1)):
                self.bones[f'ear{side}'] = ('head', tuple(HEAD + base * v3(s, 1, 1)))

        def weights(p):
            left = p[:, 0] >= 0
            q = mirror(p) - HEAD
            out = {}
            w = np.zeros(len(p), np.float32)
            if ear:
                w = smoothstep(0.0, 0.035, (q - base) @ direction)
                out['earL'], out['earR'] = np.where(left, w, 0), np.where(left, 0, w)
            if bones:
                extra = bones(p)
                for b, x in extra.items():
                    out[b] = x
                    w = w + x
            out['head'] = 1 - w
            return out

        lo, hi = HEAD + v3(-wide, -low, -0.26), HEAD + v3(wide, top, reach)
        self.add(Part('head', mesh_field(field, lo, hi, 0.0075, tris), paint, weights, bump, detail=detail))
        if jaw:
            self.add(Part('jaw', mesh_field(jaw, lo, hi, 0.0065, 700), jaw_paint or paint, only('jaw'), bump, detail=detail))

    def tail(self, points, radii, paint, bump):
        """A tail curling out from behind the chair on two joints."""
        self.bones['tail1'] = ('hips', points[0])
        self.bones['tail2'] = ('tail1', points[len(points) // 2])
        a, b, c = v3(*points[0]), v3(*points[len(points) // 2]), v3(*points[-1])

        def weights(p):
            t = smoothstep(0.35, 0.65, np.linalg.norm(p - a, axis=1) / (np.linalg.norm(p - a, axis=1) + np.linalg.norm(p - c, axis=1)))
            return {'tail1': 1 - t, 'tail2': t}

        lo, hi = np.min(points, 0) - 0.12, np.max(points, 0) + 0.12
        field = lambda p: chain(p, points, radii) + 0.004 * (noise(p, 60, 4) - 0.5)  # noqa: E731
        self.add(Part('tail', mesh_field(field, lo, hi, 0.010, 600), paint, weights, bump, detail=0.7))

    def body(self, fur, shirt='fffdf6', trousers='2a2538', shirt_to=1.075, arms='shirt', hand_paint=None, bump=None):
        """`fur(p)` colours bare skin. `arms`: 'shirt', 'rolled' or 'bare'."""
        shirt_c, trouser_c = rgb(shirt), rgb(trousers)
        b = self.build

        def paint(p, n):
            q = mirror(p)
            skin = fur(p)
            col = np.tile(shirt_c, (len(p), 1)) * (0.93 + 0.07 * fractal(p, 30, 2))[:, None]
            col = lay(col, skin, smoothstep(shirt_to - 0.004, shirt_to + 0.004, p[:, 1] - 0.10 * np.clip(p[:, 2], 0, 1)))
            if arms != 'shirt':
                arm = ((b.arms_only(q) < b.torso(q)) & (q[:, 0] > 0.20)) | ((q[:, 2] > 0.2) & (q[:, 1] > 0.68))
                along = q[:, 2] > 0.13 if arms == 'rolled' else np.ones(len(p), bool)
                col[arm & along] = skin[arm & along]
            legs = np.maximum(smoothstep(0.605, 0.595, p[:, 1]), smoothstep(0.17, 0.19, p[:, 2]) * (p[:, 1] < 0.68)) * (q[:, 0] < 0.24)
            col = lay(col, trouser_c, legs)
            col = lay(col, rgb('1b1014'), smoothstep(0.125, 0.12, p[:, 1]))
            return col, np.where(legs > 0.5, 0.8, 0.85), 0.0

        def skin_bump(p):
            q = mirror(p)
            bare = (p[:, 1] - 0.10 * np.clip(p[:, 2], 0, 1) > shirt_to) | (arms != 'shirt') & (q[:, 0] > 0.20)
            return np.where(bare, bump(p), weave_height(p)) if bump else weave_height(p)

        self.add(Part('body', mesh_field(b.body, (-0.50, -0.02, -0.26), (0.50, 1.25, 0.58), 0.0125, 3000), paint, body_bones, skin_bump, detail=0.75))
        self.add(Part('hands', mesh_field(b.hand, (-0.32, 0.73, 0.28), (0.32, 0.87, 0.54), 0.0062, 1500),
                      hand_paint or (lambda p, n: (fur(p), 0.85, 0.0)), hand_bones, bump))


# ----------------------------------------------------------------------- tiger


def tiger():
    a = Animal('tiger', Build(1.0, 0.0, 1.05, 1.05, 1.05))
    orange, cream, black = rgb('f08a24'), rgb('fff3dd'), rgb('1c1013')

    def skull(p):
        q = mirror(p) - HEAD
        return blend(
            0.045,
            ellipsoid(q, (0, 0.02, -0.01), (0.158, 0.150, 0.155)),
            ellipsoid(q, (0.088, -0.062, 0.025), (0.080, 0.078, 0.078)),
            ellipsoid(q, (0, 0.045, 0.095), (0.085, 0.062, 0.065)),
            capsule(q, (0, 0.045, 0.125), (0, -0.018, 0.185), 0.040, 0.034),
        )

    def muzzle(q):
        return blend(0.018, ellipsoid(q, (0.034, -0.058, 0.165), (0.049, 0.040, 0.053)), ellipsoid(q, (0, -0.045, 0.14), (0.05, 0.04, 0.06)))

    def jaw(p):
        q = mirror(p) - HEAD
        return blend(0.02, ellipsoid(q, (0, -0.112, 0.112), (0.058, 0.030, 0.080)), ellipsoid(q, (0, -0.126, 0.158), (0.034, 0.026, 0.028)))

    def field(p):
        q = mirror(p) - HEAD
        ear = ellipsoid(rotate(q, (0.108, 0.135, -0.02), (0, 0, 1), -28), (0.108, 0.150, -0.02), (0.050, 0.060, 0.030))
        ear = carve(ear, ellipsoid(rotate(q, (0.108, 0.135, -0.02), (0, 0, 1), -28), (0.106, 0.155, 0.016), (0.034, 0.045, 0.026)), 0.006)
        d = blend(0.022, blend(0.02, skull(p), muzzle(q)), ear)
        # Cheek fur ends in a ruff.
        d = d + 0.007 * (noise(p, (30, 70, 30), 6) - 0.5) * smoothstep(0.10, 0.17, q[:, 0]) * smoothstep(0.02, -0.06, q[:, 1])
        return carve(d, jaw(p) - 0.004, 0.004)

    def coat(p):
        q = mirror(p) - HEAD
        col = np.tile(orange, (len(p), 1))
        col = lay(col, rgb('d96a12'), smoothstep(0.02, 0.17, q[:, 1]) * 0.6)
        # Cream muzzle, cheeks, chin and eyebrow patches.
        light = np.maximum.reduce([
            smoothstep(0.012, -0.012, muzzle(q) - 0.004) * (q[:, 1] < -0.012),
            smoothstep(-0.075, -0.115, q[:, 1]) * (q[:, 2] > -0.12),
            smoothstep(0.050, 0.030, np.linalg.norm((q - v3(0.066, 0.092, 0.12)) * v3(1, 1.3, 0.6), axis=1)),
            smoothstep(0.075, 0.045, np.linalg.norm(q - v3(0.125, -0.06, 0.085), axis=1)),
        ])
        col = lay(col, cream, light * (0.9 + 0.1 * noise(p, 90, 3)))
        warp = (fractal(p, 13, 11) - 0.5) * 0.035
        # Bands sweeping back across the cheeks...
        side = np.sin((q[:, 1] * 1.0 + q[:, 2] * -0.35 + warp) * 118)
        side = smoothstep(0.42, 0.72, side) * smoothstep(0.082, 0.118, q[:, 0]) * smoothstep(0.17, 0.08, q[:, 2])
        # ...and arches climbing the forehead.
        r = np.sqrt((q[:, 0] * 1.15) ** 2 + ((q[:, 1] - 0.02) * 0.62) ** 2)
        crown = smoothstep(0.30, 0.62, np.sin((q[:, 1] + 0.9 * q[:, 0] ** 2 * 6 + warp) * 150))
        crown = crown * smoothstep(0.062, 0.085, q[:, 1]) * smoothstep(0.078, 0.06, q[:, 0]) * (q[:, 2] > -0.12)
        middle = smoothstep(0.0085, 0.005, np.abs(q[:, 0] + warp * 0.3)) * smoothstep(0.075, 0.10, q[:, 1]) * (r > 0)
        back = smoothstep(0.35, 0.65, np.sin((q[:, 2] * 0.9 + warp) * 95)) * smoothstep(-0.02, -0.06, q[:, 2])
        col = lay(col, black, np.maximum.reduce([side, crown, middle, back]))
        # Dark rims on the eyes and ears.
        ear = ellipsoid(rotate(q, (0.108, 0.135, -0.02), (0, 0, 1), -28), (0.108, 0.150, -0.02), (0.050, 0.060, 0.030)) < 0.004
        ear = ear & (q[:, 1] > 0.115 + 0.012 * noise(p, 70, 2))
        inside = ellipsoid(rotate(q, (0.108, 0.135, -0.02), (0, 0, 1), -28), (0.106, 0.155, 0.016), (0.034, 0.045, 0.026))
        col = lay(col, black, ear * smoothstep(0.0, 0.004, inside) * 0.92)
        col = lay(col, rgb('f4c9a8'), ear * smoothstep(0.003, -0.002, inside))
        eye = np.linalg.norm((q - v3(0.066, 0.036, 0.13)) * v3(1, 1.1, 0.25), axis=1)
        col = lay(col, black, smoothstep(0.047, 0.043, eye))
        return col

    def paint(p, n):
        q = p - HEAD
        flow = (0, -0.4, -1)
        return coat(p) * fur_shade(p, flow), 0.88, 0.0

    bump = lambda p: fur_height(p, (0, -0.4, -1))  # noqa: E731
    a.head(field, paint, bump, ear=((0.105, 0.120, -0.02), (0.45, 1, 0)), jaw=jaw,
           jaw_paint=lambda p, n: (np.tile(cream, (len(p), 1)) * fur_shade(p, (0, -0.4, -1)), 0.88, 0.0))
    a.eyes(field, x=0.064, y=0.036, r=0.034, iris='e8b21c', wide=0.05,
           lid_paint=lambda p, n: (np.tile(rgb('e07d1c'), (len(p), 1)), 0.8, 0.0), brow=('1c1013', 1.75, 0.0085))
    nose = lambda p: blend(0.008, ellipsoid(mirror(p) - HEAD, (0, -0.012, 0.218), (0.026, 0.015, 0.014)), ellipsoid(mirror(p) - HEAD, (0, -0.026, 0.216), (0.010, 0.014, 0.010)))  # noqa: E731
    a.add(Part('nose', mesh_field(nose, HEAD + v3(-0.05, -0.06, 0.18), HEAD + v3(0.05, 0.02, 0.25), 0.003, 260), flat('d8707a', 0.28), only('head')))
    c = HEAD
    a.add(mouth_inside(tuple(c + v3(0, -0.085, 0.105)), (0.046, 0.020, 0.075)), tongue(tuple(c + v3(0, -0.086, 0.130)), (0.028, 0.008, 0.052)))
    for s in (1, -1):
        a.add(fang(c + v3(0.027 * s, -0.082, 0.190), c + v3(0.026 * s, -0.112, 0.194), 0.0072, 'head'))
        a.add(fang(c + v3(0.021 * s, -0.095, 0.176), c + v3(0.021 * s, -0.073, 0.180), 0.0055, 'jaw'))

    def paws(p):
        q = p
        col = np.tile(orange, (len(p), 1))
        col = lay(col, black, smoothstep(0.35, 0.6, np.sin((q[:, 2] + (fractal(p, 16, 4) - 0.5) * 0.03) * 120)) * (q[:, 2] < 0.41))
        col = lay(col, cream, smoothstep(0.425, 0.455, q[:, 2]))
        return col * fur_shade(p, (0, 0, 1))

    a.body(paws, bump=lambda p: fur_height(p, (0, -0.3, 1)))
    velvet = rgb('0f6b4f')

    def cloth(p, n):
        q = mirror(p)
        edge = 0.115 * np.clip((q[:, 1] - 0.80) / 0.30, 0, 1.2)
        lapel = (np.abs(q[:, 0] - edge - 0.024) < 0.030) & (q[:, 2] > 0.02) & (q[:, 1] > 0.80)
        col = velvet[None] * (0.86 + 0.28 * fractal(p, 40, 9))[:, None]
        col = np.where(lapel[:, None], rgb('0a4636')[None], col)
        return col, np.where(lapel, 0.35, 0.72), 0.0

    a.add(jacket(a.build, cloth), collar(a.build), bow_tie(a.build, 'f2b632', rough=0.32, metal=0.6))
    a.add(buttons(a.build, 'e8b33c', (0.775, 0.70)))
    a.tail([(0.03, 0.52, -0.13), (0.10, 0.44, -0.30), (0.26, 0.50, -0.40), (0.36, 0.68, -0.40), (0.35, 0.84, -0.36)], [0.036, 0.034, 0.032, 0.030, 0.028],
           lambda p, n: (lay(np.tile(orange, (len(p), 1)), black, np.maximum(smoothstep(0.2, 0.5, np.sin((p[:, 1] + p[:, 0]) * 62)), smoothstep(0.78, 0.80, p[:, 1]))) * fur_shade(p, (0, 1, 0)), 0.88, 0.0),
           lambda p: fur_height(p, (0, 1, 0)))
    return a.scale_head(1.22)


# -------------------------------------------------------------------- elephant


def elephant():
    a = Animal('elephant', Build(1.18, 0.045, 1.25, 1.22, 1.15))
    grey, dark, pink = rgb('8d95a8'), rgb('5d6478'), rgb('d9a0a0')
    trunk_path = [(0, 0.01, 0.12), (0, -0.065, 0.205), (0, -0.145, 0.232), (0, -0.215, 0.222), (0, -0.262, 0.258)]
    trunk_path = [tuple(HEAD + v3(*p)) for p in trunk_path]
    trunk_r = [0.066, 0.052, 0.041, 0.034, 0.029]

    def trunk(p):
        d = chain(p, trunk_path, trunk_r)
        return carve(d, sphere(p, tuple(v3(*trunk_path[-1]) + v3(0, -0.012, 0.030)), 0.013), 0.006)

    def flap(q):
        """Space straightened so an ear is an upright oval."""
        return rotate(q, (0.13, 0.02, -0.02), (0, 1, 0), 24)

    def ears(q):
        e = flap(q)
        d = blend(0.03, ellipsoid(e, (0.245, 0.045, -0.03), (0.125, 0.150, 0.020)), ellipsoid(e, (0.225, -0.075, -0.03), (0.080, 0.105, 0.018)))
        return carve(d, ellipsoid(e, (0.250, 0.030, 0.004), (0.098, 0.125, 0.020)), 0.010)

    def jaw(p):
        q = mirror(p) - HEAD
        return ellipsoid(q, (0, -0.125, 0.085), (0.055, 0.030, 0.075))

    def field(p):
        q = mirror(p) - HEAD
        d = blend(
            0.05,
            ellipsoid(q, (0, 0.02, -0.02), (0.158, 0.165, 0.158)),
            sphere(q, (0.058, 0.105, 0.015), 0.088),
            ellipsoid(q, (0.075, -0.055, 0.055), (0.075, 0.080, 0.080)),
        )
        d = blend(0.035, d, trunk(p))
        d = blend(0.03, d, ears(q))
        return carve(d, jaw(p) - 0.004, 0.004)

    def along_trunk(p):
        return np.clip((HEAD[1] - 0.03 - p[:, 1]) / 0.23, 0, 1) * (trunk(p) < 0.02)

    def paint(p, n):
        q = mirror(p) - HEAD
        col = np.tile(grey, (len(p), 1)) * (0.82 + 0.34 * fractal(p, 24, 3))[:, None]
        rings = smoothstep(0.55, 0.95, np.sin(p[:, 1] * 330)) * (trunk(p) < 0.004) * smoothstep(0.17, 0.20, q[:, 2])
        col = lay(col, dark, rings * 0.55)
        e = flap(q)
        inner = smoothstep(0.004, -0.004, ellipsoid(e, (0.250, 0.030, 0.004), (0.094, 0.120, 0.022)))
        col = lay(col, pink * 0.95, inner * 0.85)
        eye = np.linalg.norm((q - v3(0.082, 0.028, 0.12)) * v3(1, 1.15, 0.25), axis=1)
        col = lay(col, dark, smoothstep(0.050, 0.036, eye) * 0.8)
        return col, 0.78, 0.0

    def bump(p):
        q = mirror(p) - HEAD
        rings = np.sin(p[:, 1] * 330) * 0.0016 * (trunk(p) < 0.006) * (q[:, 2] > 0.17)
        return fractal(p, 70, 5) * 0.0045 + rings

    def swing(p):
        t = along_trunk(p) * 3
        return {f'trunk{i + 1}': np.clip(1 - np.abs(t - (i + 0.8)), 0, 1) if i < 2 else np.clip(t - 1.8, 0, 1) for i in range(3)}

    for i in range(3):
        a.bones[f'trunk{i + 1}'] = ('head' if i == 0 else f'trunk{i}', trunk_path[i + 1 if i else 0])
    a.head(field, paint, bump, ear=((0.140, 0.02, -0.03), (1, 0, -0.35)), jaw=jaw, wide=0.40, reach=0.32, low=0.32, tris=5200, bones=swing, detail=1.2)
    a.bones['trunk1'] = ('head', trunk_path[0])
    a.eyes(field, x=0.080, y=0.030, r=0.030, iris='7a4a22', wide=0.22,
           lid_paint=lambda p, n: (np.tile(grey * 0.86, (len(p), 1)), 0.75, 0.0), brow=('4c5266', 1.85, 0.0075))
    for s in (1, -1):
        pts = [tuple(HEAD + v3(x * s, y, z)) for x, y, z in ((0.066, -0.080, 0.115), (0.086, -0.125, 0.185), (0.082, -0.122, 0.250), (0.070, -0.095, 0.292))]
        a.add(Part('tusk', mesh_field(lambda p, pts=pts: chain(p, pts, [0.020, 0.017, 0.012, 0.005]), np.min(pts, 0) - 0.03, np.max(pts, 0) + 0.03, 0.005, 260), flat('fff4d8', 0.3), only('head')))
    c = HEAD
    a.add(mouth_inside(tuple(c + v3(0, -0.100, 0.085)), (0.042, 0.020, 0.062)), tongue(tuple(c + v3(0, -0.102, 0.10)), (0.026, 0.008, 0.045)))

    def skin(p):
        col = np.tile(grey, (len(p), 1)) * (0.82 + 0.34 * fractal(p, 24, 3))[:, None]
        nails = smoothstep(0.484, 0.490, p[:, 2]) * (p[:, 1] > 0.788)
        return lay(col, rgb('f1e3cc'), nails)

    a.body(skin, bump=lambda p: fractal(p, 70, 5) * 0.004)

    def cloth(p, n):
        col = np.tile(rgb('1f2f63'), (len(p), 1)) * (0.92 + 0.12 * fractal(p, 40, 9))[:, None]
        q = mirror(p)
        pin = smoothstep(0.90, 0.97, np.sin(np.where(q[:, 0] > 0.235, q[:, 0] + q[:, 2] * 0.6, q[:, 0]) * 230))
        return lay(col, rgb('c9d3f2'), pin * 0.75), 0.75, 0.0

    a.add(jacket(a.build, cloth), collar(a.build), long_tie(a.build, 'c62a2a', 'f0c14a'))
    a.add(buttons(a.build, '10183a', (0.775, 0.70), metal=0.2))
    return a.scale_head(1.20, (0, -0.02, 0.02))


# ------------------------------------------------------------------------ bears


def _bear_head(a, coat, muzzle_len, ear_r, brow, iris, lid, nose_size=1.0):
    def snout(q):
        return blend(0.02, ellipsoid(q, (0, -0.055, 0.135 + muzzle_len * 0.4), (0.064, 0.050, 0.055 + muzzle_len)), ellipsoid(q, (0.030, -0.070, 0.150 + muzzle_len * 0.7), (0.036, 0.034, 0.040)))

    def jaw(p):
        return ellipsoid(mirror(p) - HEAD, (0, -0.112, 0.105 + muzzle_len * 0.5), (0.052, 0.028, 0.070 + muzzle_len * 0.5))

    ear_at = (0.120, 0.125, -0.02)

    def field(p):
        q = mirror(p) - HEAD
        skull = blend(
            0.05,
            ellipsoid(q, (0, 0.02, -0.01), (0.162, 0.150, 0.155)),
            ellipsoid(q, (0.085, -0.055, 0.025), (0.088, 0.080, 0.085)),
            ellipsoid(q, (0, 0.045, 0.090), (0.085, 0.060, 0.060)),
        )
        ear = carve(ellipsoid(q, ear_at, (ear_r, ear_r, 0.028)), ellipsoid(q, (0.122, 0.128, 0.014), (ear_r * 0.66, ear_r * 0.66, 0.022)), 0.006)
        d = blend(0.02, blend(0.022, skull, snout(q)), ear)
        d = d + 0.006 * (noise(p, (45, 45, 45), 6) - 0.5) * smoothstep(0.08, 0.15, np.linalg.norm(q[:, :2], axis=1))
        return carve(d, jaw(p) - 0.004, 0.004)

    paint = lambda p, n: (coat(p, mirror(p) - HEAD, snout) * fur_shade(p, (0, -0.4, -1)), 0.9, 0.0)  # noqa: E731
    a.head(field, paint, lambda p: fur_height(p, (0, -0.4, -1), 1.25), ear=((0.112, 0.105, -0.02), (0.6, 1, 0)), jaw=jaw)
    a.eyes(field, x=0.060, y=0.030, r=0.029, iris=iris, wide=0.06, lid_paint=lid, brow=brow)
    z = 0.180 + muzzle_len * 1.32
    k = nose_size
    nose = lambda p: blend(0.008, ellipsoid(mirror(p) - HEAD, (0, -0.026, z), (0.030 * k, 0.020 * k, 0.020)), ellipsoid(mirror(p) - HEAD, (0, -0.044, z), (0.010, 0.014, 0.012)))  # noqa: E731
    a.add(Part('nose', mesh_field(nose, HEAD + v3(-0.05, -0.08, z - 0.04), HEAD + v3(0.05, 0.02, z + 0.04), 0.0035, 260), flat('17121a', 0.22), only('head')))
    m = muzzle_len
    a.add(mouth_inside(tuple(HEAD + v3(0, -0.088, 0.100 + m * 0.5)), (0.044, 0.018, 0.066 + m * 0.4)), tongue(tuple(HEAD + v3(0, -0.088, 0.115 + m * 0.6)), (0.028, 0.008, 0.050 + m * 0.3)))
    for s in (1, -1):
        a.add(fang(HEAD + v3(0.026 * s, -0.086, 0.160 + m), HEAD + v3(0.025 * s, -0.106, 0.163 + m), 0.0065, 'head'))


def bear():
    a = Animal('bear', Build(1.14, 0.045, 1.2, 1.2, 1.15))
    brown, tan = rgb('8a5230'), rgb('d6a673')

    def coat(p, q, snout):
        col = np.tile(brown, (len(p), 1)) * (0.85 + 0.3 * fractal(p, 14, 7))[:, None]
        col = lay(col, tan, smoothstep(0.012, -0.004, snout(q)) * (q[:, 2] > 0.08))
        col = lay(col, tan, smoothstep(-0.10, -0.12, q[:, 1]) * (q[:, 2] > 0.05))
        col = lay(col, tan * 0.9, smoothstep(0.032, 0.026, np.linalg.norm((q - v3(0.122, 0.128, 0.0))[:, :2], axis=1)) * (q[:, 2] > -0.02))
        return col

    _bear_head(a, coat, 0.030, 0.050, ('5a3219', 1.9, 0.0095), '6b3d1a', lambda p, n: (np.tile(brown * 0.88, (len(p), 1)), 0.85, 0.0), 1.15)
    skin = lambda p: lay(np.tile(brown, (len(p), 1)), brown * 0.6, smoothstep(0.45, 0.49, p[:, 2])) * fur_shade(p, (0, 0, 1))  # noqa: E731
    a.body(skin, shirt='efe6d2', bump=lambda p: fur_height(p, (0, -0.3, 1), 1.2))

    def plaid(p, n):
        q = mirror(p)
        u = np.where(q[:, 0] > 0.24, q[:, 0] * 0.5 + q[:, 2], q[:, 0])
        w = np.where(q[:, 0] > 0.24, q[:, 1] * 0.6 - q[:, 2] * 0.6, q[:, 1])
        wide = smoothstep(0.1, 0.2, np.sin(u * 72)) * 0.5 + smoothstep(0.1, 0.2, np.sin(w * 72)) * 0.5
        thin = np.maximum(smoothstep(0.93, 0.97, np.sin(u * 72 + 2.2)), smoothstep(0.93, 0.97, np.sin(w * 72 + 2.2)))
        col = lay(np.tile(rgb('c22a22'), (len(p), 1)), rgb('2a1218'), wide)
        return lay(col, rgb('f2c46a'), thin * 0.65), 0.9, 0.0

    a.add(jacket(a.build, plaid, notch=0.085, notch_low=0.93, lapel=0.006), collar(a.build, 'a3221c', flare=0.022))
    a.add(buttons(a.build, 'f4ead2', (0.90, 0.82, 0.74, 0.66), metal=0.0, r=0.009))
    return a.scale_head(1.22)


def panda():
    a = Animal('panda', Build(1.12, 0.055, 1.2, 1.15, 1.1))
    white, black = rgb('fbf6ec'), rgb('1a171f')

    def coat(p, q, snout):
        col = np.tile(white, (len(p), 1)) * (0.95 + 0.06 * fractal(p, 14, 7))[:, None]
        r = q[:, :2] - v3(0.068, 0.018)
        c, s = np.cos(0.6), np.sin(0.6)
        u, w = r[:, 0] * c + r[:, 1] * s, -r[:, 0] * s + r[:, 1] * c
        col = lay(col, black, smoothstep(1.05, 0.95, np.sqrt((u / 0.042) ** 2 + (w / 0.058) ** 2)) * (q[:, 2] > 0))
        return lay(col, black, smoothstep(0.004, 0.0, ellipsoid(q, (0.120, 0.130, -0.02), (0.060, 0.056, 0.042))))

    _bear_head(a, coat, 0.012, 0.053, ('f4efe4', 2.0, 0.0085), '3b2415', lambda p, n: (np.tile(black * 1.5, (len(p), 1)), 0.85, 0.0))
    a.body(lambda p: np.where((p[:, 1] < 1.0)[:, None], black, white) * fur_shade(p, (0, 0, 1)), bump=lambda p: fur_height(p, (0, -0.3, 1), 1.2))

    def bomber(p, n):
        q = mirror(p)
        col = np.tile(rgb('f2b01e'), (len(p), 1)) * (0.9 + 0.16 * fractal(p, 22, 9))[:, None]
        rib = (q[:, 1] < 0.565) & (q[:, 0] < 0.26) | (q[:, 2] > 0.285)
        col = np.where(rib[:, None], rgb('1c2a4a') * (0.8 + 0.3 * (np.sin(q[:, 0] * 500 + q[:, 1] * 300) > 0))[:, None], col)
        band = (np.abs(q[:, 1] - 0.90) < 0.016) & (q[:, 0] > 0.20) | (np.abs(q[:, 1] - 0.86) < 0.010) & (q[:, 0] > 0.20)
        zipper = (q[:, 0] < 0.006) & (p[:, 2] > 0)
        col = np.where(band[:, None], rgb('fff8e8'), col)
        return np.where(zipper[:, None], rgb('d9dde6'), col), np.where(zipper, 0.3, 0.55), np.where(zipper, 0.8, 0.0)

    a.add(jacket(a.build, bomber, notch=0.05, notch_low=0.99, lapel=0.0), collar(a.build, '1c2a4a', flare=0.010))
    return a.scale_head(1.24)


# ------------------------------------------------------------------------- fox


def fox():
    a = Animal('fox', Build(0.86, -0.012, 0.88, 0.84, 0.85))
    red, white, dark = rgb('e4611b'), rgb('fff6e8'), rgb('2c1a1c')

    def ear_space(q):
        return (rotate(q, (0.085, 0.10, -0.02), (0, 0, 1), -14) - v3(0.085, 0.10, -0.02)) * v3(1, 1, 1.9)

    def ears(q):
        e = ear_space(q)
        d = capsule(e, (0, -0.01, 0), (0.004, 0.155, 0), 0.056, 0.006) * 0.6
        return carve(d, capsule(e, (0.0, 0.01, 0.055), (0.003, 0.125, 0.018), 0.040, 0.004) * 0.6, 0.004)

    def snout(q):
        return capsule(q, (0, -0.022, 0.09), (0, -0.058, 0.232), 0.058, 0.023)

    def jaw(p):
        return capsule(mirror(p) - HEAD, (0, -0.092, 0.06), (0, -0.090, 0.200), 0.036, 0.015)

    def field(p):
        q = mirror(p) - HEAD
        d = blend(0.04, ellipsoid(q, (0, 0.015, -0.01), (0.142, 0.128, 0.140)), ellipsoid(q, (0.065, -0.045, 0.045), (0.070, 0.060, 0.065)))
        d = blend(0.03, d, capsule(q, (0.085, -0.045, 0.015), (0.178, -0.092, -0.035), 0.052, 0.010))
        d = blend(0.03, d, snout(q))
        d = blend(0.018, d, ears(q))
        d = d + 0.008 * (noise(p, (50, 28, 50), 6) - 0.5) * smoothstep(0.09, 0.15, q[:, 0]) * (q[:, 1] < 0.03)
        return carve(d, jaw(p) - 0.003, 0.004)

    def paint(p, n):
        q = mirror(p) - HEAD
        col = np.tile(red, (len(p), 1)) * (0.9 + 0.2 * fractal(p, 14, 7))[:, None]
        # White runs from the lip up under the eyes and out along the cheeks.
        line = -0.040 + 0.10 * np.clip(q[:, 0] - 0.025, 0, 0.06) - 0.35 * np.clip(q[:, 0] - 0.10, 0, 1) + 0.006 * (noise(p, 60, 4) - 0.5)
        col = lay(col, white, smoothstep(0.005, -0.005, q[:, 1] - line) * (q[:, 2] > -0.09))
        tear = np.abs(q[:, 1] + 0.010 - (q[:, 2] - 0.13) * -0.55) + np.abs(q[:, 0] - 0.040) * 0.5
        col = lay(col, dark, smoothstep(0.014, 0.008, tear) * (q[:, 2] > 0.09) * 0.85)
        e = ear_space(q)
        on_ear = (e[:, 1] > 0.035) & (q[:, 1] > 0.115)
        inside = capsule(e, (0.0, 0.01, 0.055), (0.003, 0.125, 0.018), 0.040, 0.004)
        col = lay(col, dark, on_ear * smoothstep(0.075, 0.095, e[:, 1]))
        col = lay(col, dark, on_ear * (e[:, 2] < -0.012))
        col = lay(col, white * 0.95, on_ear * smoothstep(0.008, 0.0, inside))
        eye = np.linalg.norm((q - v3(0.056, 0.022, 0.12)) * v3(0.85, 1.2, 0.25), axis=1)
        col = lay(col, dark, smoothstep(0.036, 0.032, eye))
        return col * fur_shade(p, (0, -0.3, -1)), 0.88, 0.0

    a.head(field, paint, lambda p: fur_height(p, (0, -0.3, -1)), ear=((0.085, 0.115, -0.02), (0.2, 1, 0)), jaw=jaw,
           jaw_paint=lambda p, n: (white * fur_shade(p, (0, -0.3, -1)), 0.88, 0.0), top=0.34)
    a.eyes(field, x=0.056, y=0.022, r=0.028, iris='b8741a', wide=0.14, slit=True,
           lid_paint=lambda p, n: (np.tile(red * 0.8, (len(p), 1)), 0.85, 0.0), brow=('5a2413', 1.9, 0.0065))
    a.add(Part('nose', mesh_ball(tuple(HEAD + v3(0, -0.050, 0.252)), (0.017, 0.013, 0.013), 9, 14), flat('17121a', 0.2), only('head')))
    a.add(mouth_inside(tuple(HEAD + v3(0, -0.076, 0.115)), (0.030, 0.014, 0.080)), tongue(tuple(HEAD + v3(0, -0.076, 0.130)), (0.018, 0.006, 0.060)))
    for s in (1, -1):
        a.add(fang(HEAD + v3(0.015 * s, -0.072, 0.205), HEAD + v3(0.0145 * s, -0.092, 0.207), 0.0045, 'head'))
    a.body(lambda p: np.where((p[:, 1] < 1.0)[:, None], dark * 1.25, np.where((p[:, 2] > 0.03)[:, None], white, red)) * fur_shade(p, (0, 0, 1)),
           arms='rolled', bump=lambda p: fur_height(p, (0, -0.3, 1)))

    def damask(p, n):
        q = mirror(p)
        m = np.sin(q[:, 0] * 130) * np.sin(q[:, 1] * 130) + 0.5 * np.sin(q[:, 0] * 260 + 1) * np.sin(q[:, 1] * 260)
        shine = smoothstep(0.15, 0.35, m)
        return lay(np.tile(rgb('5c1f52'), (len(p), 1)), rgb('8a3a7a'), shine), 0.55 - 0.25 * shine, 0.0

    a.add(jacket(a.build, damask, notch=0.10, notch_low=0.86, sleeves=0, lapel=0.007), collar(a.build), bow_tie(a.build, '1d2a55'))
    a.add(buttons(a.build, 'e8b33c', (0.83, 0.77, 0.71, 0.65), r=0.008))
    a.tail([(-0.03, 0.52, -0.13), (-0.13, 0.47, -0.28), (-0.27, 0.56, -0.36), (-0.36, 0.75, -0.36), (-0.36, 0.95, -0.32)], [0.035, 0.066, 0.086, 0.076, 0.012],
           lambda p, n: (lay(np.tile(red, (len(p), 1)), white, smoothstep(0.79, 0.83, p[:, 1] + 0.03 * noise(p, 40, 2))) * fur_shade(p, (0, 1, 0)), 0.88, 0.0),
           lambda p: fur_height(p, (0, 1, 0), 1.4))
    return a.scale_head(1.24)


# --------------------------------------------------------------------- gorilla


def gorilla():
    a = Animal('gorilla', Build(1.26, 0.025, 1.4, 1.42, 1.35))
    fur, skin = rgb('2c2a35'), rgb('4d444c')

    def face(q):
        """Below zero on the bare skin of the face."""
        return np.minimum(
            np.linalg.norm((q - v3(0.050, 0.035, 0.13)) * v3(1, 1.15, 0.4), axis=1) - 0.062,
            np.linalg.norm((q - v3(0, -0.062, 0.13)) * v3(0.85, 1.05, 0.4), axis=1) - 0.080,
        )

    def jaw(p):
        return ellipsoid(mirror(p) - HEAD, (0, -0.122, 0.085), (0.075, 0.030, 0.075))

    def field(p):
        q = mirror(p) - HEAD
        d = blend(
            0.045,
            ellipsoid(q, (0, 0.03, -0.02), (0.140, 0.145, 0.150)),
            ellipsoid(q, (0, 0.135, -0.05), (0.060, 0.075, 0.110)),
            ellipsoid(q, (0.080, -0.060, 0.010), (0.070, 0.080, 0.085)),
        )
        d = blend(0.022, d, capsule(q, (0, 0.066, 0.118), (0.088, 0.062, 0.092), 0.028, 0.024))
        d = blend(0.03, d, ellipsoid(q, (0, -0.070, 0.100), (0.088, 0.062, 0.078)))
        d = blend(0.016, d, ellipsoid(q, (0.016, -0.016, 0.156), (0.032, 0.021, 0.022)))
        d = blend(0.010, d, ellipsoid(q, (0.152, 0.005, -0.015), (0.020, 0.036, 0.026)))
        d = carve(d, sphere(q, (0.018, -0.024, 0.182), 0.0085), 0.006)
        return carve(d, jaw(p) - 0.004, 0.004)

    def paint(p, n):
        q = mirror(p) - HEAD
        bare = smoothstep(0.006, -0.004, face(q) + 0.006 * (noise(p, 70, 4) - 0.5))
        bare = np.maximum(bare, smoothstep(0.142, 0.150, q[:, 0]) * (np.abs(q[:, 1]) < 0.05))
        hair = np.tile(fur, (len(p), 1)) * fur_shade(p, (0, -0.5, -1)) * 1.1
        col = lay(hair, skin * (0.9 + 0.2 * fractal(p, 40, 3))[:, None], bare)
        return col, 0.86 - 0.36 * bare, 0.0

    bump = lambda p: np.where(face(mirror(p) - HEAD) < 0, fractal(p, 80, 5) * 0.003, fur_height(p, (0, -0.5, -1), 1.3))  # noqa: E731
    a.head(field, paint, bump, ear=((0.145, 0.0, -0.015), (1, 0, 0)), jaw=jaw, jaw_paint=lambda p, n: (skin * (0.9 + 0.2 * fractal(p, 40, 3))[:, None], 0.5, 0.0))
    a.eyes(field, x=0.050, y=0.018, r=0.025, iris='7a3f14', wide=0.05, sunk=0.45, white='f3e6d3',
           lid_paint=lambda p, n: (np.tile(skin * 0.85, (len(p), 1)), 0.6, 0.0), brow=('17151c', 1.95, 0.0085))
    a.add(mouth_inside(tuple(HEAD + v3(0, -0.098, 0.085)), (0.062, 0.020, 0.070)), tongue(tuple(HEAD + v3(0, -0.098, 0.10)), (0.036, 0.008, 0.052)))
    for s in (1, -1):
        a.add(fang(HEAD + v3(0.030 * s, -0.098, 0.150), HEAD + v3(0.029 * s, -0.120, 0.153), 0.0075, 'head'))
    a.body(lambda p: np.where((p[:, 2] > 0.36)[:, None], skin, fur * 1.1) * fur_shade(p, (0, 0, 1)), arms='bare', shirt='34303c',
           hand_paint=lambda p, n: (lay(np.tile(skin, (len(p), 1)), fur, smoothstep(0.40, 0.37, p[:, 2])) * (0.9 + 0.2 * fractal(p, 40, 3))[:, None], 0.65, 0.0),
           bump=lambda p: fur_height(p, (0, -0.3, 1), 1.3))

    def aloha(p, n):
        col = np.tile(rgb('0e8f97'), (len(p), 1)) * (0.92 + 0.14 * fractal(p, 22, 9))[:, None]
        rng = np.random.default_rng(5)
        spots = []
        for i in rng.permutation(len(p)):  # Scatter blooms over the cloth itself.
            if all(np.linalg.norm(p[i] - s) > 0.058 for s in spots):
                spots.append(p[i])
            if len(spots) == 150:
                break
        tints = [rgb('ff5d6c'), rgb('ffd23f'), rgb('fff4e0'), rgb('0a5f55')]
        for i, s in enumerate(spots):
            d = p - s
            r = np.linalg.norm(d, axis=1)
            near = (r < 0.075) & (n @ n[np.argmin(r)] > 0.2)
            if not near.any():
                continue
            k = d[near]
            normal = n[np.argmin(r)]
            along = np.cross(normal, v3(0.1, 1, 0.2))
            angle = np.arctan2(k @ np.cross(normal, along), k @ along)
            leaf = i % 4 == 3
            petal = 0.022 + (0.030 if leaf else 0.017) * np.abs(np.sin(angle * (1.5 if leaf else 2.5) + i))
            col[near] = lay(col[near], tints[i % 4], smoothstep(petal + 0.002, petal - 0.002, r[near]))
            if not leaf:
                col[near] = lay(col[near], rgb('ffef9a'), smoothstep(0.010, 0.007, r[near]))
        return col, 0.6, 0.0

    a.add(jacket(a.build, aloha, notch=0.10, notch_low=0.90, sleeves=0, short=True, lapel=0.006), collar(a.build, '0c7f86', flare=0.024))
    a.add(buttons(a.build, 'fff4e0', (0.87, 0.79, 0.71, 0.63), metal=0.0, r=0.009))
    return a.scale_head(1.22, (0, -0.035, 0.02))


# ------------------------------------------------------------------- crocodile


def crocodile():
    a = Animal('crocodile', Build(1.02, 0.015, 1.2, 1.0, 1.0))
    green, dark, belly = rgb('6d9c3d'), rgb('3a5f27'), rgb('efe3a6')

    def snout(q):
        d = ellipsoid(q, (0, -0.018, 0.150), (0.088, 0.044, 0.215))
        d = blend(0.02, d, ellipsoid(q, (0, -0.014, 0.325), (0.055, 0.036, 0.050)))
        d = blend(0.012, d, sphere(q, (0.023, 0.012, 0.338), 0.020))
        return carve(d, sphere(q, (0.024, 0.022, 0.352), 0.0075), 0.004)

    def jaw(p):
        q = mirror(p) - HEAD
        return blend(0.02, ellipsoid(q, (0, -0.083, 0.130), (0.084, 0.026, 0.205)), ellipsoid(q, (0, -0.080, 0.310), (0.048, 0.022, 0.045)))

    def field(p):
        q = mirror(p) - HEAD
        d = blend(0.05, ellipsoid(q, (0, -0.005, -0.03), (0.130, 0.105, 0.145)), ellipsoid(q, (0.075, -0.045, 0.0), (0.070, 0.062, 0.085)))
        d = blend(0.03, d, snout(q))
        d = blend(0.02, d, sphere(q, (0.060, 0.078, 0.040), 0.046))
        # Ridges running back over the skull.
        for i, z in enumerate((-0.03, -0.085, -0.14)):
            d = blend(0.012, d, ellipsoid(q, (0.032, 0.090 - i * 0.012, z), (0.014, 0.026, 0.022)))
        return carve(d, jaw(p) - 0.003, 0.003)

    def scales(p):
        """Rounded plates."""
        q = np.stack([p[:, 0], p[:, 1] * 0.7, p[:, 2] + p[:, 1] * 0.7], 1) * 62
        row = np.floor(q[:, 2])
        u = q[:, 0] + (row % 2) * 0.5
        return np.sqrt(np.clip(np.sin((u % 1) * np.pi) * np.sin((q[:, 2] % 1) * np.pi), 0, 1))

    def paint(p, n):
        q = mirror(p) - HEAD
        col = np.tile(green, (len(p), 1)) * (0.72 + 0.32 * scales(p))[:, None]
        col = lay(col, dark, smoothstep(0.54, 0.66, fractal(p, 16, 12)) * 0.8)
        col = lay(col, belly, smoothstep(-0.040, -0.058, q[:, 1]) * (q[:, 2] > 0.02) * 0.8)
        return col, 0.48, 0.0

    bump = lambda p: scales(p) * 0.0034  # noqa: E731
    a.head(field, paint, bump, jaw=jaw, hinge=(0, -0.055, -0.03), reach=0.42, tris=4600,
           jaw_paint=lambda p, n: (lay(belly * (0.85 + 0.2 * scales(p))[:, None], green, smoothstep(-0.068, -0.058, p[:, 1] - HEAD[1]) * 0.6), 0.5, 0.0))
    a.eyes(field, x=0.060, y=0.088, r=0.034, iris='f0c419', wide=0.10, slit=True, sunk=0.40,
           lid_paint=lambda p, n: (np.tile(dark * 1.15, (len(p), 1)), 0.5, 0.0), brow=('2c4a1c', 0.95, 0.0095), on_eye=True)
    a.add(mouth_inside(tuple(HEAD + v3(0, -0.062, 0.120)), (0.070, 0.016, 0.180)), tongue(tuple(HEAD + v3(0, -0.062, 0.140)), (0.038, 0.007, 0.130)))
    for s in (1, -1):
        for i, z in enumerate((0.085, 0.130, 0.175, 0.220, 0.262, 0.300)):
            x = 0.0835 * np.sqrt(max(0.05, 1 - ((z - 0.13) / 0.225) ** 2)) if z < 0.28 else 0.044
            color = 'f4bf3a' if (s == 1 and i == 3) else 'fffaf0'
            a.add(fang(HEAD + v3(x * s * 0.95, -0.046, z), HEAD + v3(x * s * 0.985, -0.072 - 0.006 * (i % 2), z), 0.0078, 'head', color))
            if i < 5:
                a.add(fang(HEAD + v3(x * s * 0.90, -0.070, z + 0.022), HEAD + v3(x * s * 0.90, -0.046, z + 0.022), 0.0066, 'jaw'))
    skin = lambda p: np.tile(green, (len(p), 1)) * (0.72 + 0.32 * scales(p))[:, None]  # noqa: E731
    a.body(lambda p: np.where(((p[:, 1] > 1.0) & (p[:, 2] > 0.03))[:, None], belly, skin(p)), bump=bump,
           hand_paint=lambda p, n: (lay(skin(p), belly, smoothstep(0.482, 0.488, p[:, 2])), 0.5, 0.0))

    def tux(p, n):
        q = mirror(p)
        edge = 0.125 * np.clip((q[:, 1] - 0.76) / 0.34, 0, 1.2)
        satin = (np.abs(q[:, 0] - edge - 0.024) < 0.030) & (q[:, 2] > 0.02) & (q[:, 1] > 0.76)
        col = np.where(satin[:, None], rgb('2b2a38'), rgb('16151f') * (0.9 + 0.3 * fractal(p, 40, 9))[:, None])
        return col, np.where(satin, 0.22, 0.8), 0.0

    a.add(jacket(a.build, tux, notch=0.125, notch_low=0.76), collar(a.build), bow_tie(a.build, 'b3122a', rough=0.3))
    a.add(buttons(a.build, '0c0c12', (0.735,), metal=0.3))
    a.add(buttons(a.build, 'e8b33c', (0.93, 0.87, 0.81), r=0.006, grow=0.003))
    a.tail([(0.03, 0.52, -0.13), (0.12, 0.40, -0.32), (0.28, 0.30, -0.42), (0.44, 0.24, -0.44), (0.58, 0.22, -0.40)], [0.075, 0.066, 0.050, 0.034, 0.012],
           lambda p, n: (skin(p), 0.5, 0.0), bump)
    return a.scale_head(1.16, (0, -0.055, 0.0))


# ------------------------------------------------------------------------ lion


def lion():
    a = Animal('lion', Build(1.10, 0.012, 1.15, 1.12, 1.12))
    gold, cream, mane_c = rgb('dda24a'), rgb('ffedcc'), rgb('7a3a12')

    def muzzle(q):
        return blend(0.018, ellipsoid(q, (0.036, -0.062, 0.162), (0.052, 0.043, 0.056)), ellipsoid(q, (0, -0.050, 0.138), (0.055, 0.044, 0.060)))

    def jaw(p):
        q = mirror(p) - HEAD
        return blend(0.02, ellipsoid(q, (0, -0.118, 0.110), (0.060, 0.032, 0.080)), ellipsoid(q, (0, -0.140, 0.150), (0.036, 0.036, 0.030)))

    def ears(q):
        e = rotate(q, (0.108, 0.135, -0.02), (0, 0, 1), -24)
        return carve(ellipsoid(e, (0.112, 0.145, 0.010), (0.044, 0.048, 0.026)), ellipsoid(e, (0.112, 0.149, 0.038), (0.030, 0.034, 0.022)), 0.006)

    def field(p):
        q = mirror(p) - HEAD
        d = blend(
            0.045,
            ellipsoid(q, (0, 0.02, -0.01), (0.152, 0.148, 0.152)),
            ellipsoid(q, (0.080, -0.060, 0.030), (0.078, 0.076, 0.078)),
            ellipsoid(q, (0, 0.048, 0.100), (0.088, 0.060, 0.062)),
            capsule(q, (0, 0.045, 0.130), (0, -0.018, 0.186), 0.046, 0.040),
        )
        d = blend(0.022, blend(0.02, d, muzzle(q)), ears(q))
        return carve(d, jaw(p) - 0.004, 0.004)

    def paint(p, n):
        q = mirror(p) - HEAD
        col = np.tile(gold, (len(p), 1)) * (0.9 + 0.2 * fractal(p, 14, 7))[:, None]
        col = lay(col, cream, smoothstep(0.012, -0.012, muzzle(q) - 0.004) * (q[:, 1] < -0.015))
        col = lay(col, cream, smoothstep(0.040, 0.022, np.linalg.norm((q - v3(0.062, 0.085, 0.13)) * v3(1, 1.4, 0.5), axis=1)) * 0.7)
        col = lay(col, mane_c * 0.8, (q[:, 1] > 0.135) * smoothstep(0.012, 0.02, ellipsoid(rotate(q, (0.108, 0.135, -0.02), (0, 0, 1), -24), (0.112, 0.149, 0.038), (0.030, 0.034, 0.022))) * 0.6)
        eye = np.linalg.norm((q - v3(0.064, 0.034, 0.13)) * v3(1, 1.15, 0.25), axis=1)
        col = lay(col, rgb('4a2410'), smoothstep(0.045, 0.039, eye))
        dots = smoothstep(0.55, 0.75, np.sin(q[:, 1] * 420) * np.sin(q[:, 2] * 380)) * (muzzle(q) < 0.006) * (np.abs(q[:, 1] + 0.055) < 0.022) * (q[:, 0] > 0.03)
        col = lay(col, rgb('4a2410'), dots * 0.7)
        return col * fur_shade(p, (0, -0.4, -1)), 0.88, 0.0

    bump = lambda p: fur_height(p, (0, -0.4, -1))  # noqa: E731
    a.head(field, paint, bump, ear=((0.105, 0.120, 0.0), (0.45, 1, 0)), jaw=jaw,
           jaw_paint=lambda p, n: (lay(cream * 1.0, mane_c, smoothstep(-0.142, -0.165, p[:, 1] - HEAD[1])) * fur_shade(p, (0, -1, 0)), 0.88, 0.0))

    def tufts(q):
        angle = np.arctan2(q[:, 0], q[:, 1])
        lock = np.abs(np.sin(angle * 9 + q[:, 2] * 16 + 1.3 * noise(q, 9, 3)))
        return 0.030 * lock + 0.014 * np.abs(np.sin(angle * 21 + q[:, 2] * 30))

    def mane(p):
        q = p - HEAD
        d = blend(0.05, ellipsoid(q, (0, 0.010, -0.055), (0.232, 0.225, 0.140)), ellipsoid(q, (0, -0.165, 0.0), (0.180, 0.150, 0.130)), ellipsoid(q, (0, -0.02, -0.12), (0.190, 0.200, 0.120)))
        d = (d + 0.012 - tufts(q)) * 0.75
        return carve(d, ellipsoid(q, (0, -0.005, 0.10), (0.150, 0.150, 0.155)), 0.02)

    def mane_paint(p, n):
        q = p - HEAD
        out = smoothstep(0.13, 0.25, np.linalg.norm(q[:, :2], axis=1))
        lock = tufts(q) / 0.044
        col = lay(np.tile(rgb('b8621e'), (len(p), 1)), rgb('4a1f0c'), out)
        return col * (0.62 + 0.55 * lock)[:, None] * fur_shade(p, (0.2, -1, 0)), 0.9, 0.0

    a.add(Part('mane', mesh_field(mane, HEAD + v3(-0.31, -0.36, -0.28), HEAD + v3(0.31, 0.30, 0.17), 0.0095, 3200), mane_paint, only('head'), lambda p: fur_height(p, (0.2, -1, 0), 1.6)))
    a.eyes(field, x=0.064, y=0.034, r=0.032, iris='d98a12', wide=0.05,
           lid_paint=lambda p, n: (np.tile(gold * 0.86, (len(p), 1)), 0.8, 0.0), brow=('6b3412', 1.85, 0.0090))
    nose = lambda p: blend(0.008, ellipsoid(mirror(p) - HEAD, (0, -0.012, 0.224), (0.030, 0.017, 0.015)), ellipsoid(mirror(p) - HEAD, (0, -0.030, 0.220), (0.011, 0.016, 0.011)))  # noqa: E731
    a.add(Part('nose', mesh_field(nose, HEAD + v3(-0.05, -0.07, 0.18), HEAD + v3(0.05, 0.02, 0.26), 0.003, 260), flat('8a4038', 0.28), only('head')))
    a.add(mouth_inside(tuple(HEAD + v3(0, -0.090, 0.105)), (0.048, 0.020, 0.075)), tongue(tuple(HEAD + v3(0, -0.091, 0.130)), (0.030, 0.008, 0.052)))
    for s in (1, -1):
        a.add(fang(HEAD + v3(0.029 * s, -0.088, 0.188), HEAD + v3(0.028 * s, -0.122, 0.192), 0.0080, 'head'))

    def crown(p):
        q = rotate(p - HEAD - v3(0, 0.192, -0.015), (0, 0, 0), (1, 0, 0), -10)
        r = np.linalg.norm(q[:, [0, 2]], axis=1)
        angle = np.arctan2(q[:, 0], q[:, 2])
        rise = 0.030 + 0.052 * np.abs(np.cos(angle * 3.5)) ** 1.5
        ring = np.maximum(np.abs(r - 0.092 - q[:, 1] * 0.22) - 0.0065, np.maximum(q[:, 1] - rise, -0.012 - q[:, 1])) * 0.7
        base = np.sqrt((r - 0.092) ** 2 + (q[:, 1] + 0.004) ** 2) - 0.0105
        d = np.minimum(ring, base)
        for i in range(7):
            t = i * 2 * np.pi / 7
            d = np.minimum(d, sphere(q, (np.sin(t) * 0.112, 0.088, np.cos(t) * 0.112), 0.0125))
        return d

    def crown_paint(p, n):
        q = rotate(p - HEAD - v3(0, 0.192, -0.015), (0, 0, 0), (1, 0, 0), -10)
        angle = np.arctan2(q[:, 0], q[:, 2])
        gem = (np.abs(((angle * 7 / (2 * np.pi)) + 0.5) % 1 - 0.5) < 0.11) & (np.abs(q[:, 1] - 0.024) < 0.010)
        ruby = np.where((np.round(angle * 7 / (2 * np.pi)) % 2 == 0)[:, None], rgb('d3142f'), rgb('1f6fd0'))
        return np.where(gem[:, None], ruby, rgb('ffc84a')), np.where(gem, 0.08, 0.24), np.where(gem, 0.0, 0.92)

    a.add(Part('crown', mesh_field(crown, HEAD + v3(-0.15, 0.13, -0.17), HEAD + v3(0.15, 0.34, 0.15), 0.0048, 1700), crown_paint, only('head'), detail=1.2))
    a.body(lambda p: gold * fur_shade(p, (0, 0, 1)), bump=lambda p: fur_height(p, (0, -0.3, 1)))

    def royal(p, n):
        q = mirror(p)
        edge = 0.120 * np.clip((q[:, 1] - 0.78) / 0.32, 0, 1.2)
        trim = (np.abs(q[:, 0] - edge - 0.020) < 0.024) & (q[:, 2] > 0.02) & (q[:, 1] > 0.78) | (q[:, 2] > 0.292)
        swirl = smoothstep(0.55, 0.75, np.sin(q[:, 0] * 95 + 2 * np.sin(q[:, 1] * 60)) * np.sin(q[:, 1] * 95 + 2 * np.sin(q[:, 0] * 60)))
        col = lay(np.tile(rgb('9c1530'), (len(p), 1)) * (0.88 + 0.24 * fractal(p, 40, 9))[:, None], rgb('e0a93a'), swirl * 0.55)
        return np.where(trim[:, None], rgb('eab43f'), col), np.where(trim, 0.32, 0.7), np.where(trim, 0.7, 0.0)

    a.add(jacket(a.build, royal, notch=0.12, notch_low=0.78), collar(a.build), bow_tie(a.build, '5a1030', y=1.02))
    a.add(buttons(a.build, 'ffc84a', (0.755, 0.69)))
    a.tail([(0.03, 0.52, -0.13), (0.12, 0.42, -0.30), (0.28, 0.46, -0.40), (0.38, 0.64, -0.40), (0.38, 0.82, -0.36)], [0.030, 0.026, 0.024, 0.026, 0.050],
           lambda p, n: (lay(np.tile(gold, (len(p), 1)), mane_c * 0.8, smoothstep(0.72, 0.77, p[:, 1])) * fur_shade(p, (0, 1, 0)), 0.88, 0.0),
           lambda p: fur_height(p, (0, 1, 0), 1.5))
    return a.scale_head(1.16, (0, -0.02, 0.012))


ALL = [tiger, elephant, bear, panda, fox, gorilla, crocodile, lion]
