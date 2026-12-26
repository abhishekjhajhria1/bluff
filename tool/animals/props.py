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


ALL = [moon, table, chair, fish, king, queen, door, stairs, island, tomato, egg, slipper, balloon, cake, rose, splat]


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
