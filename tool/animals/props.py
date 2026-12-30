"""The dream the animals play in: table, chairs, moon, sky and things to throw."""
from anatomy import *  # noqa: F403

PI = np.pi


class Model:
    """Rigid parts, each following one named node."""

    def __init__(self, name, texture=512, bones=None):
        self.name, self.texture, self.parts = name, texture, []
        self.bones = {'root': (None, (0, 0, 0))} | (bones or {})

    def add(self, field, lo, hi, step, tris, paint, bone='root', bump=None, detail=1.0):
        self.parts.append(Part(self.name, mesh_field(field, lo, hi, step, tris), paint, only(bone), bump, detail))
        return self


def box(q, half, r=0.0):
    d = np.abs(q) - v3(*half) + r
    return np.linalg.norm(np.maximum(d, 0), axis=1) + np.minimum(d.max(1), 0) - r


def cylinder(q, radius, half, r=0.0):
    """Upright, centred, with rounded rims."""
    a = np.linalg.norm(q[:, [0, 2]], axis=1) - radius + r
    b = np.abs(q[:, 1]) - half + r
    return np.minimum(np.maximum(a, b), 0) + np.linalg.norm(np.maximum(np.stack([a, b], 1), 0), axis=1) - r


def lathe(q, profile):
    """A turned shape: profile is [(y, radius), ...] from bottom to top."""
    ys, rs = np.array(profile, np.float32).T
    r = np.linalg.norm(q[:, [0, 2]], axis=1)
    d = (r - np.interp(q[:, 1], ys, rs)) * 0.7
    return np.maximum(d, np.maximum(ys[0] - q[:, 1], q[:, 1] - ys[-1]))


def solid(color, rough=0.6, metal=0.0, grain=0.12, freq=14):
    c = rgb(color)
    return lambda p, n: (c[None] * (1 - grain / 2 + grain * fractal(p, freq, 7))[:, None], rough, metal)


def wood(dark, light):
    a, b = rgb(dark), rgb(light)

    def paint(p, n):
        rings = np.sin((p[:, 0] * 1.4 + p[:, 2] * 0.5 + 0.10 * fractal(p, 5, 3)) * 90)
        fine = noise(p, (12, 160, 160), 4)
        return lay(np.tile(a, (len(p), 1)), b, 0.35 + 0.3 * rings + 0.3 * fine), 0.38, 0.0

    return paint


# --------------------------------------------------------------------- the moon


def moon():
    """A cratered ball that turns out to be an eyelid."""
    m = Model('moon', 1024, {'eye': ('root', (0, 0, 0)), 'lidTop': ('root', (0, 0, 0)), 'lidBottom': ('root', (0, 0, 0))})
    rng = np.random.default_rng(11)
    spots = rng.normal(size=(46, 3)).astype(np.float32)
    spots /= np.linalg.norm(spots, axis=1, keepdims=True)
    sizes = 0.05 + 0.20 * rng.random(46) ** 2.4

    def relief(p):
        u = p / np.maximum(np.linalg.norm(p, axis=1, keepdims=True), 1e-6)
        h = 0.02 * (fractal(u, 4, 2) - 0.5)
        for c, s in zip(spots, sizes):
            r = np.linalg.norm(u - c, axis=1) / s
            h = h + s * (0.14 * np.exp(-((r - 1.0) / 0.16) ** 2) - 0.16 * smoothstep(1.0, 0.55, r))
        return h

    def shell(p, sign):
        r = np.linalg.norm(p, axis=1)
        d = (r - 1.0 - relief(p)) * 0.8
        d = np.maximum(d, 0.945 - r)
        # Plump along the seam, like a lid.
        return blend(0.02, np.maximum(d, -sign * p[:, 1] + 0.004), np.sqrt((np.linalg.norm(p[:, [0, 2]], axis=1) - 0.985) ** 2 + (p[:, 1] - sign * 0.022) ** 2) - 0.026)

    pale, shade = rgb('f6e9d2'), rgb('a98fae')

    def paint(p, n):
        h = relief(p)
        col = lay(np.tile(pale, (len(p), 1)), shade, smoothstep(0.012, -0.03, h) * 0.75 + 0.35 * smoothstep(0.45, 0.7, fractal(p, 3, 9)))
        return col * (0.9 + 0.16 * fractal(p, 22, 5))[:, None], 0.95, 0.0

    grit = lambda p: 0.006 * fractal(p, 26, 3)  # noqa: E731
    m.add(lambda p: shell(p, 1), (-1.15, -0.1, -1.15), (1.15, 1.15, 1.15), 0.042, 4200, paint, 'lidTop', grit)
    m.add(lambda p: shell(p, -1), (-1.15, -1.15, -1.15), (1.15, 0.1, 1.15), 0.042, 4200, paint, 'lidBottom', grit)

    def spade(x, y):
        """Below zero inside a spade."""
        ax = np.abs(x)
        lobe = np.hypot(ax - 0.42, y + 0.12) - 0.46
        t = np.clip((y + 0.10) / 1.10, 0, 1)
        tip = np.where((y > -0.12) & (y < 1.0), ax - 0.86 * (1 - t) ** 0.85, 1.0)
        stem = np.where((y < -0.1) & (y > -0.95), ax - (0.07 + 0.30 * np.clip((-y - 0.5) / 0.45, 0, 1) ** 2), 1.0)
        return np.minimum(np.minimum(lobe, tip), stem)

    def iris(p, n):
        d = p / np.linalg.norm(p, axis=1, keepdims=True)
        a = np.arccos(np.clip(d[:, 2], -1, 1))
        around = np.arctan2(d[:, 1], d[:, 0])
        col = np.tile(rgb('fff4ea'), (len(p), 1))
        # Bloodshot, a little.
        veins = np.abs(np.sin(around * 11 + 2.2 * fractal(d, 6, 4))) < 0.035
        col = lay(col, rgb('e2596b'), veins * smoothstep(0.75, 1.2, a) * 0.8)
        col = lay(col, rgb('1d0b3a'), smoothstep(0.70, 0.66, a))
        swirl = np.stack([np.sin(around + a * 5) * 3, np.cos(around + a * 5) * 3, a * 9], 1)
        fibre = noise(np.stack([around * 14, a * 5, a * 0], 1), 1.0, 2)
        ring = lay(np.tile(rgb('14a59b'), (len(p), 1)), rgb('ffb02e'), smoothstep(0.52, 0.30, a) * 0.9 + 0.3 * (fibre - 0.5))
        ring = lay(ring, rgb('ff3d7f'), smoothstep(0.55, 0.75, fractal(swirl, 1.3, 6)) * 0.55)
        col = np.where((a < 0.64)[:, None], ring * (0.7 + 0.5 * fibre)[:, None], col)
        s = 0.40
        pupil = spade(d[:, 0] / s, (d[:, 1] + 0.02) / s)
        col = lay(col, rgb('0a0416'), smoothstep(0.03, -0.02, pupil) * (d[:, 2] > 0))
        spark = np.linalg.norm(d - v3(0.24, 0.30, 0.92), axis=1)
        return lay(col, v3(1, 1, 1), smoothstep(0.10, 0.075, spark)), 0.10, 0.0

    m.parts.append(Part('eye', mesh_ball((0, 0, 0), (0.93,) * 3, 24, 36), iris, only('eye'), detail=1.3))
    return m


# --------------------------------------------------------------- table & chairs

TABLE = (1.0, 1.35, 0.765)  # Half width, half length, height of the felt.


def table():
    m = Model('table', 1024)
    rx, rz, top = TABLE

    def oval(q):
        """Roughly the distance outside the table's edge."""
        k = np.sqrt((q[:, 0] / rx) ** 2 + (q[:, 2] / rz) ** 2)
        return (k - 1) * (rx + rz) / 2 * 0.9

    def felt(p):
        return np.maximum(oval(p) + 0.03, np.abs(p[:, 1] - top + 0.03) - 0.03)

    def rim(p):
        q = p - v3(0, top - 0.022, 0)
        d = np.sqrt((oval(q) + 0.005) ** 2 * 1.0 + (q[:, 1] * 0.9) ** 2) - 0.042
        return blend(0.02, d, np.maximum(oval(q) + 0.05, np.abs(q[:, 1] + 0.055) - 0.035))

    def paint_felt(p, n):
        col = np.tile(rgb('0c6e6a'), (len(p), 1)) * (0.88 + 0.2 * noise(p, 150, 2))[:, None]
        k = np.sqrt((p[:, 0] / rx) ** 2 + (p[:, 2] / rz) ** 2)
        gold = smoothstep(0.012, 0.007, np.abs(k - 0.80)) + smoothstep(0.007, 0.003, np.abs(k - 0.835))
        # Suits march around the gold line.
        col = lay(col, rgb('f0b93e'), np.clip(gold, 0, 1) * (n[:, 1] > 0.5))
        return col, 0.95, 0.0

    m.add(felt, (-rx - 0.1, top - 0.1, -rz - 0.1), (rx + 0.1, top + 0.05, rz + 0.1), 0.020, 900, paint_felt, bump=lambda p: 0.0010 * noise(p, 210, 5), detail=1.1)
    m.add(rim, (-rx - 0.12, top - 0.16, -rz - 0.12), (rx + 0.12, top + 0.06, rz + 0.12), 0.0145, 3000, wood('5a2414', 'a5522a'), detail=0.9)

    # Underneath, the table grows out of a rock that hangs in the air.
    def rock(p):
        q = p
        taper = np.interp(q[:, 1], [-1.35, -0.9, -0.2, 0.35, 0.64], [0.03, 0.26, 0.62, 0.80, 0.52]).astype(np.float32)
        d = (np.sqrt((q[:, 0] * 1.12) ** 2 + (q[:, 2] * 0.92) ** 2) - taper) * 0.75
        d = d + 0.20 * (fractal(q, 3.2, 21) - 0.5) + 0.05 * (noise(q, 11, 3) - 0.5)
        return np.maximum(d, np.maximum(q[:, 1] - 0.68, -1.4 - q[:, 1]))

    def paint_rock(p, n):
        col = lay(np.tile(rgb('6d4a63'), (len(p), 1)), rgb('c98f7e'), fractal(p * v3(0.4, 2.2, 0.4), 6, 3))
        moss = smoothstep(0.35, 0.75, n[:, 1] + 0.3 * (fractal(p, 9, 2) - 0.5))
        return lay(col, rgb('4d8a56'), moss), 0.95, 0.0

    m.add(rock, (-1.2, -1.5, -1.2), (1.2, 0.72, 1.2), 0.040, 2200, paint_rock, bump=lambda p: 0.02 * fractal(p, 12, 3), detail=0.5)
    return m


def chair():
    """A small floating throne."""
    m = Model('chair', 512)
    velvet = solid('8c1d3f', 0.85)

    def frame(p):
        q = mirror(p)
        seat = box(q - v3(0, 0.36, 0.05), (0.29, 0.035, 0.27), 0.03)
        post = chain(q, [(0.27, 0.36, -0.19), (0.29, 0.80, -0.25), (0.30, 1.22, -0.30)], [0.030, 0.026, 0.024])
        knob = sphere(q, (0.30, 1.275, -0.305), 0.042)
        crest = chain(q, [(0.30, 1.20, -0.30), (0.15, 1.30, -0.31), (0.0, 1.40, -0.315)], [0.022, 0.026, 0.034])
        arm = chain(q, [(0.285, 0.60, -0.22), (0.330, 0.615, 0.05), (0.325, 0.595, 0.17)], [0.020, 0.024, 0.032])
        rest = capsule(q, (0.315, 0.60, 0.12), (0.275, 0.37, 0.16), 0.018, 0.020)
        # Legs that end in little claw feet, standing on nothing.
        leg = chain(q, [(0.25, 0.34, 0.26), (0.29, 0.18, 0.31), (0.25, 0.03, 0.27), (0.27, 0.0, 0.33)], [0.036, 0.030, 0.018, 0.026])
        back_leg = chain(q, [(0.25, 0.34, -0.18), (0.27, 0.16, -0.24), (0.25, 0.0, -0.28)], [0.032, 0.026, 0.020])
        return blend(0.018, seat, post, knob, crest, arm, rest, leg, back_leg)

    def cushion(p):
        q = mirror(p)
        d = box(q - v3(0, 0.40, 0.05), (0.265, 0.045, 0.245), 0.04)
        lean = rotate(q, (0, 0.82, -0.255), (1, 0, 0), -7.5)
        back = box(lean - v3(0, 0.82, -0.255), (0.265, 0.40, 0.040), 0.038)
        # Buttoned upholstery.
        u, w = q[:, 0] / 0.13, (q[:, 1] - 0.5) / 0.15
        tuft = np.minimum(np.hypot((u + 0.5) % 1 - 0.5, (w + 0.5) % 1 - 0.5), np.hypot(u % 1 - 0.5, w % 1 - 0.5))
        return blend(0.02, d, back + 0.016 * smoothstep(0.35, 0.0, tuft) * (q[:, 1] > 0.5))

    m.add(frame, (-0.42, -0.06, -0.40), (0.42, 1.47, 0.40), 0.0125, 2000, solid('e2a63a', 0.28, 0.85, 0.2))
    m.add(cushion, (-0.33, 0.32, -0.38), (0.33, 1.30, 0.34), 0.016, 900, velvet, bump=lambda p: 0.0012 * noise(p, 170, 3))
    return m


# ------------------------------------------------------------------ the horizon


def fish():
    """A koi that swims in the air. Faces +Z."""
    m = Model('fish', 512, {'mid': ('root', (0, 0, -0.05)), 'tail': ('mid', (0, 0, -0.32))})

    def field(p):
        q = mirror(p)
        body = blend(0.05, ellipsoid(q, (0, 0, 0.10), (0.105, 0.145, 0.30)), ellipsoid(q, (0, 0.0, -0.18), (0.055, 0.085, 0.26)))
        ripple = 0.006 * np.sin((p[:, 1] * 1.2 + p[:, 2]) * 90)
        tail = np.maximum(np.abs(q[:, 0]) - 0.010, np.hypot((p[:, 2] + 0.62) * 0.75, np.abs(p[:, 1]) - 0.11 - (-p[:, 2] - 0.5) * 0.3) - 0.105 + ripple)
        dorsal = np.maximum(np.abs(q[:, 0]) - 0.009, np.hypot((p[:, 2] + 0.02) * 0.62, p[:, 1] - 0.12) - 0.105 + ripple)
        fin = rotate(q, (0.09, -0.06, 0.18), (0, 0, 1), 38)
        side = np.maximum(np.abs(fin[:, 1] + 0.06) - 0.008, np.hypot(fin[:, 0] - 0.18, (fin[:, 2] - 0.13) * 0.8) - 0.085 + ripple)
        whisker = capsule(q, (0.030, -0.045, 0.385), (0.075, -0.115, 0.41), 0.008, 0.004)
        return blend(0.016, body, tail * 0.8, dorsal * 0.8, side * 0.8, whisker)

    def paint(p, n):
        q = mirror(p)
        scale = np.sqrt(np.clip(np.abs(np.sin(p[:, 2] * 75 + np.floor(p[:, 1] * 24) * PI / 2)) * np.abs(np.sin(p[:, 1] * 75)), 0, 1))
        col = np.tile(rgb('fff3e2'), (len(p), 1)) * (0.86 + 0.16 * scale)[:, None]
        patch = smoothstep(0.50, 0.56, fractal(p, (7, 5, 5), 31, 2) + 0.35 * p[:, 1])
        col = lay(col, rgb('f0511d'), patch * (0.8 + 0.2 * scale))
        col = lay(col, rgb('ffb347'), smoothstep(0.115, 0.15, np.abs(p[:, 1])) * 0.6)
        eye = np.linalg.norm(q - v3(0.082, 0.035, 0.285), axis=1)
        col = lay(col, rgb('ffd23f'), smoothstep(0.034, 0.030, eye))
        return lay(col, rgb('120a14'), smoothstep(0.021, 0.017, eye)), 0.25, 0.0

    def bones(p):
        a, b = smoothstep(0.06, -0.14, p[:, 2]), smoothstep(-0.24, -0.42, p[:, 2])
        return {'root': 1 - a, 'mid': a * (1 - b), 'tail': a * b}

    m.parts.append(Part('fish', mesh_field(field, (-0.36, -0.32, -0.82), (0.36, 0.32, 0.46), 0.011, 2200), paint, bones))
    return m


def strider(name, king):
    """A chess piece crossing the horizon on legs far too long for it."""
    hips = {f'leg{i}': ('root', (0.17 * np.cos(a), 3.0, 0.17 * np.sin(a))) for i, a in enumerate((PI / 4, 3 * PI / 4, 5 * PI / 4, 7 * PI / 4))}
    knees = {f'shin{i}': (f'leg{i}', (p[0] * 1.9, 1.55, p[2] * 1.9)) for i, (_, p) in enumerate(hips.values())}
    m = Model(name, 512, hips | knees)
    shell, dark = ('fff1da', 'c9a27c') if king else ('33203f', '120a18')

    def piece(p):
        q = p - v3(0, 3.0, 0)
        d = lathe(q, [(-0.08, 0.02), (-0.05, 0.27), (0.03, 0.30), (0.08, 0.29), (0.12, 0.22), (0.18, 0.21), (0.24, 0.15), (0.55, 0.095), (0.78, 0.105), (0.82, 0.18), (0.86, 0.18), (0.89, 0.12), (0.93, 0.15), (0.96, 0.12), (1.22, 0.19), (1.25, 0.0)])
        if king:
            cross = np.minimum(box(q - v3(0, 1.42, 0), (0.030, 0.13, 0.026), 0.012), box(q - v3(0, 1.44, 0), (0.095, 0.030, 0.026), 0.012))
            return np.minimum(d, blend(0.02, cross, sphere(q, (0, 1.27, 0), 0.055)))
        angle = np.arctan2(q[:, 0], q[:, 2])
        spikes = np.hypot(np.hypot(q[:, 0], q[:, 2]) - 0.175, q[:, 1] - 1.255) - 0.012 - 0.022 * np.abs(np.cos(angle * 4))
        return np.minimum(np.minimum(d, spikes), sphere(q, (0, 1.31, 0), 0.062))

    def paint(p, n):
        q = p - v3(0, 3.0, 0)
        col = lay(np.tile(rgb(shell), (len(p), 1)), rgb(dark), 0.6 * fractal(p * v3(1, 0.3, 1), 9, 3))
        eye = np.linalg.norm((mirror(q) - v3(0.062, 1.03, 0.115)) * v3(1, 0.8, 0.3), axis=1)
        col = lay(col, rgb('fff8ec') if not king else rgb('2a1424'), smoothstep(0.036, 0.030, eye))
        gold = (np.abs(q[:, 1] - 0.84) < 0.030) | (q[:, 1] > 1.245)
        return np.where(gold[:, None], rgb('f2b53a'), col), np.where(gold, 0.25, 0.3), np.where(gold, 0.85, 0.0)

    m.add(piece, (-0.34, 2.9, -0.34), (0.34, 4.6, 0.34), 0.017, 1900, paint)
    for i, (_, hip) in enumerate(hips.values()):
        knee = knees[f'shin{i}'][1]
        foot = (hip[0] * 2.3, 0.0, hip[2] * 2.3)
        lo, hi = np.minimum(hip, knee) - 0.08, np.maximum(hip, knee) + 0.08
        m.add(lambda p, a=hip, b=knee: blend(0.02, capsule(p, a, b, 0.040, 0.020), sphere(p, b, 0.036)), lo, hi, 0.017, 150, paint, f'leg{i}', detail=0.6)
        lo, hi = np.minimum(foot, knee) - 0.08, np.maximum(foot, knee) + 0.08
        m.add(lambda p, a=knee, b=foot: blend(0.02, capsule(p, a, b, 0.021, 0.015), sphere(p, b, 0.035)), lo, hi, 0.017, 150, paint, f'shin{i}', detail=0.6)
    return m


def king():
    return strider('king', True)


def queen():
    return strider('queen', False)


def door():
    """A door standing in mid-air. Night is kept behind it."""
    m = Model('door', 512, {'leaf': ('root', (-0.42, 0, 0))})

    def frame(p):
        q = mirror(p)
        outer = box(p - v3(0, 1.0, 0), (0.56, 1.05, 0.09), 0.03)
        hole = box(p - v3(0, 0.95, 0), (0.43, 0.95, 0.5), 0.01)
        step = box(p - v3(0, -0.06, 0.08), (0.68, 0.06, 0.24), 0.02)
        crown = box(q - v3(0, 2.10, 0), (0.64, 0.05, 0.13), 0.02)
        return np.minimum(np.minimum(carve(outer, hole, 0.01), step), crown)

    m.add(frame, (-0.75, -0.16, -0.25), (0.75, 2.2, 0.38), 0.022, 700, solid('fff0d2', 0.55))

    def leaf(p):
        q = p - v3(0, 0.95, 0.03)
        d = box(q, (0.42, 0.94, 0.028), 0.008)
        panels = np.maximum.reduce([
            -box(q - v3(0, 0.46, 0.035), (0.28, 0.32, 0.018), 0.01),
            -box(q - v3(0, -0.42, 0.035), (0.28, 0.38, 0.018), 0.01),
        ])
        return np.minimum(np.maximum(d, panels), sphere(q, (0.34, 0.0, 0.065), 0.042))

    def paint_leaf(p, n):
        knob = np.linalg.norm(p - v3(0.34, 0.95, 0.095), axis=1) < 0.05
        col = np.where(knob[:, None], rgb('ffc84a'), rgb('d32f2f') * (0.9 + 0.2 * fractal(p, (30, 3, 30), 2))[:, None])
        return col, np.where(knob, 0.25, 0.4), np.where(knob, 0.9, 0.0)

    m.add(leaf, (-0.46, -0.03, -0.05), (0.46, 1.95, 0.16), 0.017, 700, paint_leaf, 'leaf')

    def night(p, n):
        col = lay(np.tile(rgb('0d0a2e'), (len(p), 1)), rgb('5a2a86'), smoothstep(0.4, 0.75, fractal(p, 2.4, 8)))
        stars = noise(p, 46, 13) * noise(p, 21, 5)
        return lay(col, rgb('fff6d8'), smoothstep(0.80, 0.86, stars)), 1.0, 0.0

    m.add(lambda p: box(p - v3(0, 0.95, -0.03), (0.44, 0.96, 0.012)), (-0.5, -0.06, -0.08), (0.5, 1.96, 0.02), 0.02, 60, night, detail=1.5)
    return m


def stairs():
    """A spiral staircase that starts nowhere and leads there."""
    m = Model('stairs', 512)

    def field(p):
        d = np.hypot(p[:, 0], p[:, 2]) - 0.045
        d = np.maximum(d, np.abs(p[:, 1] - 1.6) - 1.75)
        for i in range(17):
            a = i * 0.42
            q = np.stack([p[:, 0] * np.cos(a) + p[:, 2] * np.sin(a), p[:, 1] - i * 0.2, -p[:, 0] * np.sin(a) + p[:, 2] * np.cos(a)], 1)
            width = 0.05 + 0.22 * np.clip(q[:, 0], 0, 1)
            step = np.maximum(np.maximum(np.abs(q[:, 0] - 0.46) - 0.46, np.abs(q[:, 2]) - width), np.abs(q[:, 1]) - 0.032)
            rail = capsule(q, (0.88, 0, 0), (0.88, 0.46, 0), 0.014)
            d = np.minimum(np.minimum(d, step), np.minimum(rail, sphere(q, (0.88, 0.48, 0), 0.034)))
        return d

    m.add(field, (-1.05, -0.25, -1.05), (1.05, 3.85, 1.05), 0.030, 3000, solid('ffd9b8', 0.5))
    return m


def island():
    """A scrap of garden with one tree."""
    m = Model('island', 512)

    def ground(p):
        r = np.hypot(p[:, 0], p[:, 2])
        taper = np.interp(p[:, 1], [-1.1, -0.6, -0.15, 0.0, 0.10], [0.04, 0.34, 0.78, 0.86, 0.60]).astype(np.float32)
        d = (r - taper) * 0.7 + 0.16 * (fractal(p, 3.4, 5) - 0.5)
        return np.maximum(d, p[:, 1] - 0.08 - 0.05 * noise(p, 3, 9))

    def paint_ground(p, n):
        col = lay(np.tile(rgb('70485f'), (len(p), 1)), rgb('cf9079'), fractal(p * v3(0.4, 2, 0.4), 6, 3))
        return lay(col, rgb('5fae5a'), smoothstep(0.35, 0.7, n[:, 1])), 0.95, 0.0

    m.add(ground, (-1.1, -1.2, -1.1), (1.1, 0.25, 1.1), 0.040, 1300, paint_ground)
    trunk = [(0.10, 0.0, 0.0), (0.02, 0.35, 0.05), (0.16, 0.70, 0.0), (0.05, 1.10, -0.02)]
    m.add(lambda p: chain(p, trunk, [0.09, 0.055, 0.045, 0.030]), (-0.15, -0.1, -0.15), (0.32, 1.2, 0.2), 0.022, 300, solid('6a3a2a', 0.85))

    def leaves(p):
        puffs = [(0.05, 1.25, 0, 0.34), (0.32, 1.10, 0.10, 0.23), (-0.24, 1.12, -0.06, 0.25), (0.10, 1.05, 0.24, 0.20), (0.02, 1.52, -0.03, 0.22)]
        d = blend(0.05, *[sphere(p, c[:3], c[3]) for c in puffs])
        return d + 0.05 * (noise(p, 13, 4) - 0.5)

    m.add(leaves, (-0.6, 0.75, -0.45), (0.68, 1.85, 0.55), 0.032, 1100, lambda p, n: (lay(np.tile(rgb('e0567f'), (len(p), 1)), rgb('ffb3c0'), smoothstep(0.35, 0.7, noise(p, 16, 4) + 0.3 * n[:, 1])), 0.9, 0.0))
    return m


# ------------------------------------------------------------- things to throw


def tomato():
    m = Model('tomato', 256)

    def flesh(p):
        a = np.arctan2(p[:, 0], p[:, 2])
        r = np.linalg.norm(p * v3(1, 1.18, 1), axis=1)
        dip = 0.018 * np.exp(-(np.hypot(p[:, 0], p[:, 2]) / 0.03) ** 2) * (p[:, 1] > 0)
        return (r - 0.082 - 0.004 * np.cos(a * 5) + dip) * 0.85

    def leaf(p):
        a = np.arctan2(p[:, 0], p[:, 2])
        r = np.hypot(p[:, 0], p[:, 2])
        star = r - 0.014 - 0.045 * np.abs(np.cos(a * 2.5)) ** 3
        return blend(0.006, np.maximum(star * 0.6, np.abs(p[:, 1] - 0.066 + r * 0.22) - 0.004), capsule(p, (0, 0.06, 0), (0.008, 0.092, 0.004), 0.007))

    m.add(flesh, (-0.1,) * 3, (0.1,) * 3, 0.0065, 700, solid('e5281c', 0.16))
    m.add(leaf, (-0.07, 0.04, -0.07), (0.07, 0.1, 0.07), 0.0045, 260, solid('3f8f36', 0.6))
    return m


def egg():
    m = Model('egg', 256)
    return m.add(lambda p: ellipsoid(p, (0, 0, 0), (0.052, 0.068, 0.052)) + 0.10 * np.clip(p[:, 1], 0, 1) * 0.6, (-0.08,) * 3, (0.08,) * 3, 0.006, 500, solid('fff1de', 0.45, grain=0.06))


def slipper():
    m = Model('slipper', 256)

    def sole(p):
        w = np.interp(p[:, 2], [-0.14, -0.05, 0.07, 0.15], [0.040, 0.036, 0.052, 0.030]).astype(np.float32)
        end = np.maximum(np.abs(p[:, 2]) - 0.14, 0)
        return np.maximum(np.hypot(np.maximum(np.abs(p[:, 0]) - w + 0.02, 0), end) - 0.022, np.abs(p[:, 1]) - 0.010)

    def strap(p):
        q = mirror(p)
        return chain(q, [(0.0, 0.012, 0.085), (0.030, 0.045, 0.030), (0.050, 0.006, -0.010)], [0.010, 0.012, 0.010])

    m.add(sole, (-0.09, -0.02, -0.18), (0.09, 0.02, 0.18), 0.006, 500, solid('2f6fd6', 0.7))
    m.add(strap, (-0.08, -0.01, -0.04), (0.08, 0.07, 0.11), 0.0055, 300, solid('ffd23f', 0.6))
    return m


def balloon():
    m = Model('balloon', 256)
    skin = lambda p: blend(0.012, ellipsoid(p, (0, 0.012, 0), (0.078, 0.088, 0.078)), capsule(p, (0, -0.07, 0), (0, -0.094, 0), 0.010, 0.016))  # noqa: E731
    return m.add(skin, (-0.1, -0.12, -0.1), (0.1, 0.12, 0.1), 0.0065, 700, solid('36a8f0', 0.06, grain=0.05))


def cake():
    m = Model('cake', 256)
    m.add(lambda p: cylinder(p - v3(0, -0.045, 0), 0.125, 0.008, 0.006), (-0.14, -0.06, -0.14), (0.14, -0.03, 0.14), 0.008, 260, solid('e9edf5', 0.2, 0.7))
    m.add(lambda p: cylinder(p - v3(0, 0.0, 0), 0.096, 0.040, 0.012), (-0.12, -0.05, -0.12), (0.12, 0.05, 0.12), 0.008, 500, solid('f3a6bd', 0.5))

    def cream(p):
        a = np.arctan2(p[:, 0], p[:, 2])
        r = np.hypot(p[:, 0], p[:, 2])
        drip = 0.012 + 0.022 * np.abs(np.sin(a * 4 + 0.6))
        coat = np.maximum(np.maximum(r - 0.106, p[:, 1] - 0.052), 0.040 - drip - p[:, 1])
        d = coat
        for i in range(8):
            t = i * PI / 4
            d = blend(0.008, d, ellipsoid(p, (np.sin(t) * 0.075, 0.062, np.cos(t) * 0.075), (0.020, 0.018, 0.020)))
        return d

    m.add(cream, (-0.13, -0.02, -0.13), (0.13, 0.1, 0.13), 0.0075, 900, solid('fffaf0', 0.45, grain=0.04))
    m.add(lambda p: sphere(p, (0, 0.074, 0), 0.026), (-0.04, 0.03, -0.04), (0.04, 0.11, 0.04), 0.007, 160, solid('d3142f', 0.12))
    return m


def rose():
    m = Model('rose', 256)

    def bloom(p):
        a = np.arctan2(p[:, 0], p[:, 2])
        r = np.hypot(p[:, 0], p[:, 2])
        spiral = np.sin(a + r * 190 + p[:, 1] * 30)
        return (ellipsoid(p, (0, 0.10, 0), (0.052, 0.048, 0.052)) + 0.0065 * spiral) * 0.7

    m.add(bloom, (-0.08, 0.03, -0.08), (0.08, 0.17, 0.08), 0.0048, 900, solid('d8123a', 0.6, grain=0.3, freq=40))
    m.add(lambda p: np.minimum(capsule(p, (0, 0.07, 0), (0.012, -0.14, 0), 0.0065), np.minimum(ellipsoid(rotate(p, (0.03, -0.02, 0), (0, 0, 1), 35), (0.03, -0.02, 0), (0.030, 0.005, 0.014)), ellipsoid(rotate(p, (-0.02, -0.06, 0), (0, 0, 1), -35), (-0.02, -0.06, 0), (0.030, 0.005, 0.014)))),
          (-0.07, -0.16, -0.03), (0.07, 0.08, 0.03), 0.0052, 320, solid('2f7a38', 0.6))
    return m


def pie():
    m = Model('pie', 256)
    m.add(lambda p: lathe(p, [(-0.045, 0.088), (-0.036, 0.094), (0.008, 0.120)]), (-0.14, -0.06, -0.14), (0.14, 0.03, 0.14), 0.0075, 420, solid('dfe5ee', 0.25, 0.75))

    def crust(p):
        a = np.arctan2(p[:, 0], p[:, 2])
        ring = np.hypot(np.hypot(p[:, 0], p[:, 2]) - 0.116, p[:, 1] - 0.010 - 0.004 * np.cos(a * 18))
        return ring - 0.013 - 0.003 * np.cos(a * 18)

    def cream(p):
        a, r = np.arctan2(p[:, 0], p[:, 2]), np.hypot(p[:, 0], p[:, 2])
        # One long swirl, climbing to a point.
        top = np.interp(r, [0.0, 0.02, 0.06, 0.105, 0.112], [0.105, 0.082, 0.052, 0.022, -0.01]).astype(np.float32)
        return (p[:, 1] - top - 0.006 * np.sin(a * 2 + r * 210)) * 0.55

    m.add(crust, (-0.15, -0.02, -0.15), (0.15, 0.04, 0.15), 0.007, 700, solid('d58b3a', 0.7, grain=0.35, freq=60))
    m.add(lambda p: np.maximum(cream(p), np.maximum(-p[:, 1], np.hypot(p[:, 0], p[:, 2]) - 0.112)), (-0.13, -0.01, -0.13), (0.13, 0.13, 0.13), 0.0062, 1000, solid('fffaf0', 0.45, grain=0.04))
    return m


def trout():
    """A wet fish, for slapping. Lies along Z with its head at +Z."""
    m = Model('trout', 256)

    def field(p):
        q = mirror(p)
        body = blend(0.03, ellipsoid(q, (0, 0, 0.05), (0.034, 0.052, 0.125)), ellipsoid(q, (0, 0.004, -0.07), (0.016, 0.026, 0.09)))
        tail = np.maximum(np.abs(q[:, 0]) - 0.006, np.hypot((p[:, 2] + 0.185) * 0.8, np.abs(p[:, 1]) - 0.034 - (-p[:, 2] - 0.15) * 0.5) - 0.032)
        fin = np.maximum(np.abs(q[:, 0]) - 0.005, np.hypot((p[:, 2] - 0.01) * 0.6, p[:, 1] - 0.046) - 0.030)
        gape = ellipsoid(q, (0, -0.008, 0.176), (0.013, 0.010, 0.022))
        return carve(blend(0.010, body, tail * 0.8, fin * 0.8), gape, 0.006)

    def paint(p, n):
        q = mirror(p)
        scale = np.clip(np.abs(np.sin(p[:, 2] * 130 + np.floor(p[:, 1] * 44) * PI / 2)) * np.abs(np.sin(p[:, 1] * 138)), 0, 1) ** 0.5
        col = lay(np.tile(rgb('e9eef0'), (len(p), 1)), rgb('3f7f8c'), np.maximum(smoothstep(-0.015, 0.035, p[:, 1]), smoothstep(-0.12, -0.16, p[:, 2]))) * (0.84 + 0.2 * scale)[:, None]
        col = lay(col, rgb('f0868a'), smoothstep(0.011, 0.004, np.abs(p[:, 1] - 0.004)) * smoothstep(-0.15, -0.11, p[:, 2]) * 0.8)
        eye = np.linalg.norm(q - v3(0.024, 0.016, 0.130), axis=1)
        col = lay(col, rgb('fff3c0'), smoothstep(0.017, 0.014, eye))
        return lay(col, rgb('0c0a12'), smoothstep(0.010, 0.007, eye)), 0.12, 0.15

    m.parts.append(Part('trout', mesh_field(field, (-0.05, -0.09, -0.24), (0.05, 0.10, 0.20), 0.0058, 1100), paint, only('root')))
    return m


def duck():
    """A rubber duck. Sits with its base at the origin, facing +Z."""
    m = Model('duck', 256)

    def rubber(p):
        q = mirror(p)
        body = blend(0.03, ellipsoid(q, (0, 0.050, -0.005), (0.062, 0.050, 0.078)), ellipsoid(q, (0, 0.078, -0.078), (0.026, 0.020, 0.034)))
        wing = ellipsoid(rotate(q, (0.058, 0.055, -0.01), (1, 0, 0), 14), (0.058, 0.055, -0.01), (0.013, 0.027, 0.045))
        head = sphere(q, (0, 0.122, 0.034), 0.045)
        return np.maximum(blend(0.012, blend(0.022, body, head), wing), -p[:, 1])

    def paint(p, n):
        q = mirror(p)
        col = np.tile(rgb('ffd21f'), (len(p), 1))
        eye = np.linalg.norm(q - v3(0.024, 0.134, 0.068), axis=1)
        col = lay(col, rgb('140d18'), smoothstep(0.0125, 0.0100, eye))
        return lay(col, v3(1, 1, 1), smoothstep(0.0050, 0.0035, np.linalg.norm(q - v3(0.021, 0.139, 0.072), axis=1))), 0.18, 0.0

    m.parts.append(Part('duck', mesh_field(rubber, (-0.09, -0.01, -0.13), (0.09, 0.18, 0.10), 0.0068, 1100), paint, only('root'), detail=1.3))
    m.add(lambda p: blend(0.004, ellipsoid(p, (0, 0.118, 0.082), (0.022, 0.0065, 0.024)), ellipsoid(p, (0, 0.110, 0.078), (0.018, 0.006, 0.018))), (-0.03, 0.09, 0.05), (0.03, 0.14, 0.12), 0.0045, 220, solid('ff7a1c', 0.25))
    return m


def cactus():
    """In a pot, with one flower and no regrets."""
    m = Model('cactus', 256)

    def ribs(p, c, r, h, n=9):
        q = p - v3(*c)
        a = np.arctan2(q[:, 0], q[:, 2])
        d = np.hypot(q[:, 0], q[:, 2]) - r * (1 + 0.10 * np.cos(a * n))
        return np.linalg.norm(np.stack([np.maximum(d + r, 0), np.maximum(np.abs(q[:, 1]) - h, 0)], 1), axis=1) - r

    def green(p):
        arm = chain(p, [(0.030, 0.035, 0), (0.078, 0.045, 0), (0.084, 0.095, 0)], [0.017, 0.019, 0.017])
        other = chain(p, [(-0.030, 0.060, 0), (-0.070, 0.072, 0), (-0.074, 0.112, 0)], [0.015, 0.016, 0.014])
        return blend(0.010, ribs(p, (0, 0.050, 0), 0.040, 0.055) * 0.8, arm, other)

    def paint(p, n):
        col = lay(np.tile(rgb('2f8f4e'), (len(p), 1)), rgb('7ccf62'), smoothstep(0.036, 0.046, np.hypot(p[:, 0], p[:, 2])) * 0.7)
        dots = np.abs(np.sin(p[:, 1] * 190)) * np.abs(np.sin(np.arctan2(p[:, 0], p[:, 2]) * 4.5))
        return lay(col, rgb('fff7dc'), smoothstep(0.86, 0.94, dots)), 0.6, 0.0

    m.add(green, (-0.11, -0.05, -0.07), (0.12, 0.17, 0.07), 0.0062, 1100, paint)
    m.add(lambda p: lathe(p, [(-0.095, 0.034), (-0.045, 0.047), (-0.044, 0.056), (-0.022, 0.058), (-0.020, 0.0)]), (-0.07, -0.11, -0.07), (0.07, 0.0, 0.07), 0.0065, 350, solid('c8623a', 0.75))

    def flower(p):
        a, r = np.arctan2(p[:, 0], p[:, 2]), np.hypot(p[:, 0], p[:, 2])
        petal = np.maximum(r - 0.016 - 0.018 * np.abs(np.cos(a * 2.5)), np.abs(p[:, 1] - 0.148 - r * 0.45) - 0.004)
        return np.minimum(petal * 0.6, sphere(p, (0, 0.152, 0), 0.010))

    m.add(flower, (-0.04, 0.13, -0.04), (0.04, 0.18, 0.04), 0.0045, 260, solid('ff4f93', 0.5))
    return m


def hive():
    m = Model('hive', 256)

    def field(p):
        r = np.hypot(p[:, 0], p[:, 2])
        d = 1.0
        for y, big, thick in ((-0.075, 0.034, 0.020), (-0.045, 0.058, 0.022), (-0.010, 0.068, 0.022), (0.025, 0.058, 0.022), (0.056, 0.038, 0.020), (0.080, 0.012, 0.016)):
            d = blend(0.006, d, np.hypot(np.maximum(r - big, 0), p[:, 1] - y) - thick) if y > -0.075 else np.hypot(np.maximum(r - big, 0), p[:, 1] - y) - thick
        hole = ellipsoid(p, (0, -0.012, 0.092), (0.026, 0.026, 0.040))
        return carve(d, hole, 0.004)

    def paint(p, n):
        col = lay(np.tile(rgb('f2a81d'), (len(p), 1)), rgb('b8650f'), 0.55 * fractal(p * v3(1, 4, 1), 26, 2))
        hole = np.linalg.norm((p - v3(0, -0.012, 0.080)) * v3(1, 1, 0.6), axis=1)
        return lay(col, rgb('2a1206'), smoothstep(0.031, 0.024, hole)), 0.7, 0.0

    m.add(field, (-0.11, -0.11, -0.11), (0.11, 0.11, 0.11), 0.0062, 1300, paint)
    return m


def bee():
    m = Model('bee', 128)

    def field(p):
        q = mirror(p)
        body = blend(0.004, ellipsoid(q, (0, 0, -0.004), (0.013, 0.012, 0.019)), sphere(q, (0, 0.002, 0.018), 0.010))
        return blend(0.002, body, capsule(q, (0.004, 0.010, 0.022), (0.008, 0.019, 0.029), 0.0016))

    def paint(p, n):
        q = mirror(p)
        stripe = np.sin(p[:, 2] * 420 + 0.6) > 0.05
        col = np.where(stripe[:, None], rgb('ffc71c'), rgb('1a1016'))
        eye = np.linalg.norm(q - v3(0.0055, 0.005, 0.026), axis=1) < 0.0045
        return np.where(eye[:, None], rgb('ffffff'), col), 0.45, 0.0

    m.add(field, (-0.02, -0.02, -0.03), (0.02, 0.025, 0.035), 0.0026, 260, paint)
    m.add(lambda p: ellipsoid(rotate(mirror(p), (0.008, 0.012, 0), (0, 0, 1), -28), (0.024, 0.012, -0.004), (0.017, 0.0022, 0.009)), (-0.05, 0.0, -0.02), (0.05, 0.04, 0.02), 0.0030, 90, solid('eaf6ff', 0.1))
    return m


def cloud():
    """Small, personal and in a bad mood."""
    m = Model('cloud', 256)

    def field(p):
        puffs = [(0.0, 0.020, 0.0, 0.088), (0.092, 0.0, 0.010, 0.062), (-0.092, -0.002, 0.012, 0.066), (0.048, 0.052, -0.012, 0.062), (-0.046, 0.058, -0.008, 0.068), (0.145, -0.018, 0.0, 0.040), (-0.148, -0.020, 0.0, 0.042)]
        d = blend(0.018, *[sphere(p, c[:3], c[3]) for c in puffs])
        # Clouds are flat underneath.
        return -blend(0.02, -d, p[:, 1] + 0.048) + 0.004 * noise(p, 40, 3)

    def paint(p, n):
        q = mirror(p)
        col = lay(np.tile(rgb('fbfcff'), (len(p), 1)), rgb('7c86ad'), smoothstep(0.02, -0.05, p[:, 1]) * 0.85)
        front = p[:, 2] > 0.03
        # Shut eyes and a frown.
        eye = np.abs(np.hypot(q[:, 0] - 0.034, p[:, 1] - 0.036) - 0.013) + np.maximum(p[:, 1] - 0.034, 0)
        frown = np.abs(np.hypot(p[:, 0], p[:, 1] + 0.012) - 0.017) + np.maximum(-0.008 - p[:, 1], 0)
        col = lay(col, rgb('2b2350'), smoothstep(0.0046, 0.0026, np.minimum(eye, frown)) * front)
        cheek = np.linalg.norm(q - v3(0.060, 0.012, 0.070), axis=1)
        return lay(col, rgb('f49ab0'), smoothstep(0.024, 0.008, cheek) * 0.7 * front), 0.9, 0.0

    m.parts.append(Part('cloud', mesh_field(field, (-0.21, -0.07, -0.11), (0.21, 0.15, 0.11), 0.0092, 1500), paint, only('root'), detail=1.5))
    return m


def anvil():
    """Sits with its base at the origin."""
    m = Model('anvil', 256)

    def field(p):
        base = box(p - v3(0, 0.022, 0), (0.090, 0.022, 0.060), 0.008)
        waist = box(p - v3(0, 0.060, 0), (0.046, 0.040, 0.034), 0.010)
        top = box(p - v3(-0.012, 0.118, 0), (0.094, 0.026, 0.046), 0.006)
        horn = capsule(p, (0.060, 0.120, 0), (0.172, 0.132, 0), 0.027, 0.006)
        return blend(0.020, blend(0.026, base, waist), blend(0.012, top, horn))

    def paint(p, n):
        worn = smoothstep(0.55, 0.8, fractal(p, 24, 6) + 0.35 * (n[:, 1] > 0.8))
        return lay(np.tile(rgb('3b4152'), (len(p), 1)), rgb('a9b4c8'), worn), 0.42 - 0.12 * worn, 0.85

    m.add(field, (-0.13, -0.01, -0.08), (0.20, 0.16, 0.08), 0.0075, 1000, paint)
    return m


def crown():
    """Folded from paper, awarded by nobody. Rests on a head at the origin."""
    m = Model('crown', 256)

    def field(p):
        a, r = np.arctan2(p[:, 0], p[:, 2]), np.hypot(p[:, 0], p[:, 2])
        tooth = np.abs(((a / (2 * PI) * 7) % 1) - 0.5) * 2
        high = 0.045 + 0.070 * tooth
        ring = np.abs(r - 0.098 - 0.14 * np.maximum(p[:, 1], 0) * 0.35) - 0.0055
        return np.maximum(np.maximum(ring, (p[:, 1] - high) * 0.62), -p[:, 1])

    def paint(p, n):
        a = np.arctan2(p[:, 0], p[:, 2])
        k = (a / (2 * PI) * 7) % 1
        col = np.tile(rgb('ffbd1f'), (len(p), 1))
        gem = np.hypot((k - 0.5) * 0.095, p[:, 1] - 0.030)
        which = np.floor(a / (2 * PI) * 7).astype(int) % 3
        gems = np.stack([rgb('e2341d'), rgb('1fa5b8'), rgb('8a4fe0')])[which]
        col = np.where((gem < 0.0135)[:, None], gems, col)
        return np.where((p[:, 1] < 0.008)[:, None], rgb('fff0cc'), col), 0.35, 0.35

    m.add(field, (-0.13, -0.01, -0.13), (0.13, 0.13, 0.13), 0.0058, 1500, paint, detail=1.2)
    return m


def clock():
    """A soft watch: flat across the top of a head, then over the forehead."""
    m = Model('clock', 512)
    fold = 0.045

    def unroll(p):
        """Distance along the drape, and out from its surface."""
        y, z = p[:, 1], p[:, 2]
        corner = np.arctan2(z, np.minimum(y + fold, 1e9))
        s = np.where(z < 0, z, np.where(y > -fold, corner * fold, fold * PI / 2 - (y + fold)))
        d = np.where(z < 0, y, np.where(y > -fold, np.hypot(z, y + fold) - fold, z - fold))
        return s.astype(np.float32), d.astype(np.float32)

    def outline(p):
        s, d = unroll(p)
        # Rounder at the back, running and dripping towards the front.
        wide = 0.108 - 0.10 * np.clip(s - 0.07, 0, 1) + 0.010 * np.sin(s * 40)
        long = np.where(s > 0.02, (s - 0.02) * 0.68, (s - 0.02) * 1.0)
        r = np.hypot(p[:, 0] * 0.108 / np.maximum(wide, 0.03), long)
        return s, d, r

    def face(p):
        s, d, r = outline(p)
        return np.maximum((r - 0.106) * 0.7, np.abs(d) - 0.007)

    def rim(p):
        s, d, r = outline(p)
        drip = capsule(p, (0.020, -0.135, fold), (0.022, -0.178, fold + 0.002), 0.009, 0.013)
        return blend(0.012, np.hypot((r - 0.108) * 0.8, d) - 0.0105, drip)

    def paint(p, n):
        s, d, r = outline(p)
        a = np.arctan2(p[:, 0], (0.02 - s))
        col = np.tile(rgb('f4fbff'), (len(p), 1))
        tick = (np.abs(((a / (2 * PI) * 12 + 0.5) % 1) - 0.5) < 0.075) & (r > 0.076) & (r < 0.094)
        col = np.where(tick[:, None], rgb('1d1433'), col)

        def hand(turn, length, thick):
            along = (0.02 - s) * np.cos(turn) + p[:, 0] * np.sin(turn)
            aside = np.abs(-(0.02 - s) * np.sin(turn) + p[:, 0] * np.cos(turn) + 0.006 * np.sin(along * 60))
            return (along > -0.008) & (along < length) & (aside < thick)

        col = np.where((hand(-0.9, 0.050, 0.0055) | hand(2.5, 0.080, 0.0038) | (r < 0.009))[:, None], rgb('e2341d'), col)
        return np.where((d < 0)[:, None], rgb('d9a441'), col), 0.12, 0.0

    lo, hi = (-0.14, -0.20, -0.12), (0.14, 0.04, 0.09)
    m.add(face, lo, hi, 0.0056, 900, paint, detail=1.6)
    m.add(rim, lo, hi, 0.0062, 900, solid('f0b13c', 0.2, 0.9))
    return m


# --------------------------------------------------------- bits that fly about


def star():
    m = Model('star', 64)

    def field(p):
        a, r = np.arctan2(p[:, 0], p[:, 1]), np.hypot(p[:, 0], p[:, 1])
        k = np.abs(((a / (2 * PI) * 5) % 1) - 0.5) * 2
        edge = (r - (0.017 + 0.020 * k ** 1.3)) * 0.75
        return np.maximum(edge, np.abs(p[:, 2]) - 0.011 * np.clip(1 - r / 0.045, 0.1, 1))

    return m.add(field, (-0.045, -0.045, -0.015), (0.045, 0.045, 0.015), 0.0042, 180, solid('ffc928', 0.25, 0.4, 0.05))


def heart():
    m = Model('heart', 64)

    def field(p):
        x, y = np.abs(p[:, 0]) / 0.034, (p[:, 1] + 0.004) / 0.034
        r = np.sqrt(x * x + (1.18 * y - 0.78 * np.sqrt(x + 1e-4)) ** 2)
        return np.maximum((r - 1.0) * 0.024, np.abs(p[:, 2]) - 0.014 * np.sqrt(np.clip(1.05 - r, 0.02, 1)))

    return m.add(field, (-0.05, -0.05, -0.02), (0.05, 0.06, 0.02), 0.0042, 220, solid('ff3f74', 0.2, 0.0, 0.05))


def drop():
    m = Model('drop', 64)
    return m.add(lambda p: capsule(p, (0, 0, 0), (0, 0.030, 0), 0.0115, 0.002), (-0.02, -0.02, -0.02), (0.02, 0.04, 0.02), 0.0042, 90, solid('6cc9ff', 0.05, 0.0, 0.03))


def puff():
    m = Model('puff', 64)
    lumps = [(0, 0, 0, 0.030), (0.024, 0.006, 0.006, 0.020), (-0.022, 0.008, 0, 0.021), (0.004, 0.024, -0.004, 0.020), (0, -0.014, 0.014, 0.020)]
    return m.add(lambda p: blend(0.006, *[sphere(p, c[:3], c[3]) for c in lumps]), (-0.055,) * 3, (0.055,) * 3, 0.0072, 160, solid('fff7ee', 0.95, 0.0, 0.06))


def coin():
    m = Model('coin', 128)

    def field(p):
        r = np.hypot(p[:, 0], p[:, 1])
        thick = 0.0065 - 0.0025 * smoothstep(0.037, 0.034, r) + 0.0025 * smoothstep(0.020, 0.016, r)
        return np.maximum(r - 0.045, np.abs(p[:, 2]) - thick)

    return m.add(field, (-0.055, -0.055, -0.015), (0.055, 0.055, 0.015), 0.0038, 380, solid('ffbe2e', 0.22, 0.9, 0.1))


def bolt():
    m = Model('bolt', 64)

    def field(p):
        zig = chain(p, [(0.0, 0.0, 0), (0.045, 0.13, 0), (-0.030, 0.15, 0), (0.020, 0.30, 0)], [0.006, 0.020, 0.022, 0.030])
        return np.maximum(zig, np.abs(p[:, 2]) - 0.010)

    return m.add(field, (-0.08, -0.02, -0.03), (0.10, 0.35, 0.03), 0.0075, 160, solid('fff2a0', 0.4, 0.0, 0.02))


def zip():
    """Closes a mouth. Runs along X, facing +Z."""
    m = Model('zip', 128)

    def field(p):
        x = np.abs(p[:, 0])
        tape = box(p, (0.105, 0.017, 0.004), 0.004)
        tooth = np.maximum(np.maximum(np.abs(((p[:, 0] * 62) % 1) - 0.5) / 62 - 0.0048, np.abs(p[:, 1]) - 0.010), np.abs(p[:, 2] - 0.005) - 0.005)
        pull = np.minimum(box(p - v3(0.092, 0, 0.010), (0.011, 0.013, 0.007), 0.003), box(p - v3(0.094, -0.030, 0.010), (0.007, 0.022, 0.003), 0.003))
        return np.minimum(np.minimum(tape, np.maximum(tooth, x - 0.098)), pull)

    def paint(p, n):
        metal = (np.abs(p[:, 1]) < 0.011) & (p[:, 2] > 0.004) | (p[:, 0] > 0.079) & (p[:, 2] > 0.005) | (p[:, 1] < -0.019)
        return np.where(metal[:, None], rgb('e6ebf4'), rgb('c93f78')), np.where(metal, 0.25, 0.8), np.where(metal, 0.8, 0.0)

    m.add(field, (-0.12, -0.06, -0.01), (0.12, 0.03, 0.025), 0.0040, 1100, paint)
    return m


def orb():
    """A crystal ball with weather in it."""
    m = Model('orb', 256)

    def paint(p, n):
        u = p / np.maximum(np.linalg.norm(p, axis=1, keepdims=True), 1e-6)
        a = np.arctan2(u[:, 2], u[:, 0])
        swirl = np.stack([np.sin(a + u[:, 1] * 4) * 2, u[:, 1] * 3, np.cos(a + u[:, 1] * 4) * 2], 1)
        col = lay(np.tile(rgb('5a2ab8'), (len(p), 1)), rgb('b48cff'), smoothstep(0.35, 0.65, fractal(swirl, 1.4, 6)))
        col = lay(col, rgb('6df0e0'), smoothstep(0.60, 0.78, fractal(swirl, 2.1, 9)))
        spark = np.linalg.norm(u - v3(-0.42, 0.62, 0.66), axis=1)
        return lay(col, v3(1, 1, 1), smoothstep(0.24, 0.16, spark)), 0.04, 0.1

    m.parts.append(Part('orb', mesh_ball((0, 0, 0), (0.085,) * 3, 18, 28), paint, only('root')))
    m.add(lambda p: lathe(p, [(-0.118, 0.066), (-0.100, 0.062), (-0.086, 0.040), (-0.066, 0.058)]), (-0.08, -0.13, -0.08), (0.08, -0.05, 0.08), 0.0068, 300, solid('e2a63a', 0.28, 0.85))
    return m


def flag():
    """Marks a booby-trapped pile."""
    m = Model('flag', 128)
    m.add(lambda p: np.minimum(capsule(p, (0, 0, 0), (0, 0.30, 0), 0.0065), sphere(p, (0, 0.305, 0), 0.013)), (-0.02, -0.01, -0.02), (0.02, 0.325, 0.02), 0.0055, 180, solid('f6e6c4', 0.4))

    def cloth(p):
        t = np.clip(p[:, 0] / 0.17, 0, 1)
        wave = 0.012 * np.sin(p[:, 0] * 48)
        return np.maximum(np.maximum(np.abs(p[:, 1] - 0.235) - 0.058 * (1 - t), np.abs(p[:, 2] - wave) - 0.0045), -p[:, 0]) * 0.8

    def paint(p, n):
        x, y = p[:, 0] - 0.050, p[:, 1] - 0.235
        mark = (np.abs(x) < 0.0065) & (y > -0.008) & (y < 0.034) | (np.hypot(x, y + 0.022) < 0.0085)
        return np.where(mark[:, None], rgb('fff4dc'), rgb('d81f2a')), 0.7, 0.0

    m.add(cloth, (-0.01, 0.16, -0.03), (0.18, 0.31, 0.03), 0.0055, 420, paint, detail=1.4)
    return m


def twister():
    """A tidy little tornado, standing on its point."""
    m = Model('twister', 256)

    def field(p):
        y = np.clip(p[:, 1], 0, 1.25)
        bend = np.stack([p[:, 0] - 0.07 * np.sin(y * 5), p[:, 1], p[:, 2] - 0.05 * np.cos(y * 4)], 1)
        a, r = np.arctan2(bend[:, 2], bend[:, 0]), np.hypot(bend[:, 0], bend[:, 2])
        wide = np.interp(y, [0, 0.3, 0.8, 1.15, 1.25], [0.035, 0.10, 0.25, 0.42, 0.40]).astype(np.float32)
        ridge = 0.026 * np.sin(a + y * 34) * (0.4 + y)
        return np.maximum((r - wide - ridge) * 0.55, np.maximum(-p[:, 1], p[:, 1] - 1.22))

    def paint(p, n):
        a = np.arctan2(p[:, 2], p[:, 0])
        band = 0.5 + 0.5 * np.sin(a + p[:, 1] * 34)
        return lay(np.tile(rgb('8f7fd0'), (len(p), 1)), rgb('fbeefc'), band ** 0.7), 0.8, 0.0

    m.add(field, (-0.58, -0.02, -0.58), (0.58, 1.26, 0.58), 0.022, 2200, paint)
    return m


# -------------------------------------------------------------- mystery boxes


def chest(name, wood_, iron, gum):
    """A box that is awake. The lid hinges at the back; it stands on shoes."""
    w, h, d = 0.20, 0.125, 0.145
    m = Model(name, 512, {
        'body': ('root', (0, 0.055, 0)),
        'lid': ('body', (0, 0.055 + 2 * h, -d)),
        'eyeL': ('lid', (0.078, 0.055 + 2 * h + 0.128, 0.055)),
        'eyeR': ('lid', (-0.078, 0.055 + 2 * h + 0.128, 0.055)),
        'tongue': ('body', (0, 0.055 + 2 * h - 0.030, 0.03)),
        'shoeL': ('root', (0.095, 0.075, 0.0)),
        'shoeR': ('root', (-0.095, 0.075, 0.0)),
    })
    mid, top = 0.055 + h, 0.055 + 2 * h

    def body(p):
        shell = box(p - v3(0, mid, 0), (w, h, d), 0.022)
        return carve(shell, box(p - v3(0, mid + 0.03, 0), (w - 0.022, h, d - 0.022), 0.015), 0.006)

    def straps(p):
        q = mirror(p)
        out = box(p - v3(0, mid, 0), (w + 0.007, h + 0.004, d + 0.007), 0.024)
        # An edge is where two faces are near.
        near = np.stack([w - q[:, 0], d - np.abs(p[:, 2]), np.minimum(p[:, 1] - 0.055, top - p[:, 1])])
        band = np.sort(near, axis=0)[1] - 0.030
        inner = box(p - v3(0, mid + 0.02, 0), (w - 0.004, h + 0.02, d - 0.004), 0.018)
        return np.maximum(np.maximum(out, band), -inner)

    def paint_body(p, n):
        planks = np.abs(((p[:, 1] * 15) % 1) - 0.5) > 0.46
        col = wood(*wood_)(p, n)[0] * np.where(planks, 0.45, 1.0)[:, None]
        # Inside is somewhere else entirely.
        within = (np.abs(p[:, 0]) < w - 0.018) & (np.abs(p[:, 2]) < d - 0.018) & (p[:, 1] > 0.085)
        night = lay(np.tile(rgb('150a3a'), (len(p), 1)), rgb('7a35b8'), smoothstep(0.4, 0.75, fractal(p, 11, 8)))
        night = lay(night, rgb('fff6d8'), smoothstep(0.80, 0.86, noise(p, 150, 13) * noise(p, 90, 5)))
        return np.where(within[:, None], night, col), np.where(within, 1.0, 0.5), 0.0

    brass = solid(iron, 0.25, 0.85)
    lo, hi = (-w - 0.03, 0.03, -d - 0.03), (w + 0.03, top + 0.03, d + 0.03)
    m.add(body, lo, hi, 0.0105, 1100, paint_body, 'body')
    m.add(straps, lo, hi, 0.0085, 1200, brass, 'body', detail=0.7)

    def arch(p, grow=0.0):
        """The lid's rounded top, along X."""
        q = p - v3(0, top, 0)
        r = np.hypot(q[:, 1] * 1.32, q[:, 2]) - d - grow
        return np.maximum(np.maximum(r * 0.75, np.abs(q[:, 0]) - w - grow), 0.004 - q[:, 1])

    def lid(p):
        return carve(arch(p), arch(p - v3(0, -0.018, 0), -0.022), 0.006)

    def lid_straps(p):
        round_ = d - np.hypot((p[:, 1] - top) * 1.32, p[:, 2])
        band = np.sort(np.stack([w - np.abs(p[:, 0]), p[:, 1] - top, round_]), axis=0)[1] - 0.026
        return np.maximum(np.maximum(arch(p, 0.008), band), -arch(p - v3(0, -0.010, 0), -0.004))

    def paint_lid(p, n):
        planks = np.abs(((np.arctan2(p[:, 1] - top, p[:, 2]) * 2.4) % 1) - 0.5) > 0.45
        col = wood(*wood_)(p, n)[0] * np.where(planks, 0.45, 1.0)[:, None]
        within = arch(p - v3(0, -0.004, 0), -0.010) < 0
        return np.where(within[:, None], rgb(gum), col), 0.5, 0.0

    lo, hi = (-w - 0.03, top - 0.02, -d - 0.03), (w + 0.03, top + 0.15, d + 0.03)
    m.add(lid, lo, hi, 0.0105, 900, paint_lid, 'lid')
    m.add(lid_straps, lo, hi, 0.0085, 900, brass, 'lid', detail=0.7)

    def teeth(p, sign):
        out = np.full(len(p), 9.0, np.float32)
        for i in range(7):
            x = (i - 3) * 0.048
            tall = 0.040 + 0.012 * ((i * 5) % 3)
            out = np.minimum(out, capsule(p, (x, top + sign * 0.004, d - 0.022), (x, top - sign * tall, d - 0.014), 0.014, 0.004))
        return out

    ivory = solid('fff4dc', 0.25)
    m.add(lambda p: teeth(p, 1), (-0.18, top - 0.08, d - 0.05), (0.18, top + 0.03, d + 0.02), 0.0062, 420, ivory, 'lid')

    def tongue(p):
        return chain(p * v3(0.42, 1, 1), [(0, top - 0.050, -0.02), (0, top - 0.012, 0.06), (0, top - 0.004, d), (0, top - 0.055, d + 0.040)], [0.020, 0.020, 0.018, 0.022])

    m.add(tongue, (-0.09, top - 0.10, -0.06), (0.09, top + 0.03, d + 0.08), 0.0085, 420, solid('ef4f78', 0.2), 'tongue')

    for side, sx in (('L', 1), ('R', -1)):
        c = v3(sx * 0.078, top + 0.128, 0.055)

        def ball(p, n, c=c):
            u = (p - c) / np.maximum(np.linalg.norm(p - c, axis=1, keepdims=True), 1e-6)
            a = np.arccos(np.clip(u @ (v3(0, 0.05, 1) / np.linalg.norm(v3(0, 0.05, 1))), -1, 1))
            col = lay(np.tile(rgb('fffaf0'), (len(p), 1)), rgb(gum), smoothstep(0.62, 0.58, a))
            col = lay(col, rgb('0d0716'), smoothstep(0.36, 0.32, a))
            return lay(col, v3(1, 1, 1), smoothstep(0.17, 0.13, np.linalg.norm(u - v3(0.22, 0.30, 0.93), axis=1))), 0.08, 0.0

        m.parts.append(Part(f'eye{side}', mesh_ball(tuple(c), (0.046,) * 3, 14, 20), ball, only(f'eye{side}'), detail=1.2))

        def shoe(p, sx=sx):
            leg = capsule(p, (sx * 0.095, 0.085, 0), (sx * 0.100, 0.030, 0.0), 0.022)
            toe = ellipsoid(p, (sx * 0.108, 0.026, 0.052), (0.046, 0.030, 0.078))
            return np.maximum(blend(0.012, leg, toe), -p[:, 1])

        def paint_shoe(p, n):
            sole = p[:, 1] < 0.010
            col = np.where(sole[:, None], rgb('fff0cc'), rgb(gum))
            return np.where((p[:, 1] > 0.055)[:, None], rgb('f4efe6') * (0.75 + 0.25 * (np.sin(p[:, 1] * 330) > 0))[:, None], col), 0.3, 0.0

        m.add(shoe, (min(sx * 0.17, sx * 0.05), -0.01, -0.05), (max(sx * 0.17, sx * 0.05), 0.12, 0.15), 0.0085, 420, paint_shoe, f'shoe{side}')
    return m


def oddbox():
    return chest('oddbox', ('0c4a52', '2f9a94'), 'e8a93a', 'e2341d')


def dreambox():
    return chest('dreambox', ('3a1470', '9a4fe0'), 'ffd76a', 'ff5fa8')


def splat():
    """What's left on a face. White, so the game can tint it."""
    m = Model('splat', 128)

    def field(p):
        a = np.arctan2(p[:, 0], p[:, 1])
        r = np.hypot(p[:, 0], p[:, 1])
        edge = 0.085 + 0.020 * np.sin(a * 5 + 0.7) + 0.012 * np.sin(a * 9)
        d = np.hypot(np.maximum(r - edge + 0.02, 0), p[:, 2] * 1.3) - 0.020
        for x, y, s in ((0.03, -0.13, 0.016), (-0.045, -0.115, 0.013), (0.12, 0.05, 0.014), (-0.115, 0.06, 0.017), (-0.02, 0.125, 0.012)):
            d = blend(0.018, d, ellipsoid(p, (x, y, 0), (s, s * 1.4, 0.012)))
        return d * 0.8

    return m.add(field, (-0.16, -0.18, -0.03), (0.16, 0.16, 0.03), 0.008, 700, solid('ffffff', 0.12, grain=0.1, freq=30))


ALL = [
    moon, table, chair, fish, king, queen, door, stairs, island,
    tomato, egg, slipper, balloon, cake, rose, splat,
    pie, trout, duck, cactus, hive, bee, cloud, anvil, crown, clock,
    oddbox, dreambox,
    star, heart, drop, puff, coin, bolt, zip, orb, flag, twister,
]


# --------------------------------------------------------------------- the sky


def sky(width=2048):
    """An equirectangular dusk that is several times of day at once."""
    h = width // 2
    lat = (0.5 - (np.arange(h) + 0.5) / h) * PI
    lon = (np.arange(width) + 0.5) / width * 2 * PI - PI
    lon, lat = np.meshgrid(lon, lat)
    d = np.stack([np.cos(lat) * np.sin(lon), np.sin(lat), -np.cos(lat) * np.cos(lon)], -1).reshape(-1, 3).astype(np.float32)
    up = d[:, 1]
    stops = [(-1, '2a1550'), (-0.02, 'ffb98a'), (0.0, 'ffd2a0'), (0.06, 'ff9f7a'), (0.16, 'f0607f'), (0.32, 'a63d8f'), (0.55, '4a2a86'), (0.8, '1b1650'), (1, '0d0b34')]
    ys = [s[0] for s in stops]
    cs = np.stack([rgb(s[1]) for s in stops])
    col = np.stack([np.interp(up, ys, cs[:, i]) for i in range(3)], -1).astype(np.float32)
    # One side of the sky is already morning.
    side = smoothstep(-0.2, 1.0, d[:, 0]) * smoothstep(0.75, 0.0, np.abs(up))
    col = lay(col, rgb('5fd0cf'), side * 0.55)
    stars = noise(d, 170, 13) * noise(d, 90, 5)
    col = lay(col, rgb('fff8e4'), smoothstep(0.80, 0.88, stars) * smoothstep(0.30, 0.60, up))
    swirl = np.sin(7 * np.hypot(d[:, 0] + 0.35, d[:, 2] + 0.25) * 3 + np.arctan2(d[:, 2] + 0.25, d[:, 0] + 0.35) * 2 + 2 * fractal(d, 3, 7))
    col = lay(col, rgb('7f5fd6'), smoothstep(0.3, 1.0, swirl) * smoothstep(0.45, 0.85, up) * 0.45)
    # Flat-bottomed clouds, lit from beneath.
    for level, thick, seed, tint, glow in ((0.10, 0.075, 3, 'ffd9c4', 'ff7f7a'), (0.27, 0.10, 17, 'ffc4d2', 'c2549a'), (0.02, 0.045, 29, 'fff0d8', 'ffab7e')):
        q = np.stack([d[:, 0] * 2.6, (up - level) * 9, d[:, 2] * 2.6], 1)
        puff = fractal(q, 1.7, seed, 5)
        above = (up - level) / thick
        shape = puff - 0.50 - 0.20 * np.clip(above, 0, 3) - 0.9 * np.clip(-above * 3, 0, 1)
        mask = smoothstep(0.0, 0.05, shape)
        c = lay(np.tile(rgb(glow), (len(d), 1)), rgb(tint), np.clip(above * 0.9 + (puff - 0.5) * 2.0 + 0.15, 0, 1))
        col = lay(col, c, mask * 0.95)
    return col.reshape(h, width, 3)
