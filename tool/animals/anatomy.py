"""The seated body every animal shares: one skeleton, one pose, many builds.

The rest pose sits on a chair with both paws on the table, close to how the
characters are posed in the game, so joints never bend far from it.
+X is the character's own left.
"""
import numpy as np

from sculpt import *  # noqa: F403

HEAD = v3(0, 1.33, 0.05)  # Centre of the skull; heads are sculpted around it.

SHOULDER, ELBOW, WRIST = (0.225, 0.985, 0.0), (0.335, 0.775, 0.09), (0.235, 0.800, 0.355)
KNUCKLE = (0.228, 0.798, 0.440)

SKELETON = {
    'hips': (None, (0, 0.50, 0)),
    'spine': ('hips', (0, 0.66, -0.01)),
    'chest': ('spine', (0, 0.86, 0)),
    'neck': ('chest', (0, 1.06, 0.0)),
    'head': ('neck', (0, 1.17, 0.03)),
}
for side, s in (('L', 1), ('R', -1)):
    def at(p, s=s):
        return (p[0] * s, p[1], p[2])
    SKELETON |= {
        f'arm{side}': ('chest', at(SHOULDER)),
        f'fore{side}': (f'arm{side}', at(ELBOW)),
        f'hand{side}': (f'fore{side}', at(WRIST)),
        f'fingers{side}': (f'hand{side}', at(KNUCKLE)),
    }

_SEGMENTS = {
    'hips': ((0, 0.45, 0), (0, 0.64, 0), 0.17),
    'spine': ((0, 0.70, 0), (0, 0.84, 0), 0.17),
    'chest': ((0, 0.92, 0), (0, 1.02, 0), 0.17),
    'neck': ((0, 1.09, 0.0), (0, 1.17, 0.03), 0.08),
    'head': ((0, 1.24, 0.04), (0, 1.36, 0.05), 0.15),
    'arm': (SHOULDER, ELBOW, 0.066),
    'fore': (ELBOW, WRIST, 0.050),
    'hand': (WRIST, KNUCKLE, 0.040),
}


def body_bones(p):
    """Soft weights from the distance to each bone."""
    left = p[:, 0] >= 0
    q = mirror(p)
    d = {b: capsule(q, a, c, r) for b, (a, c, r) in _SEGMENTS.items()}
    nearest = np.min(list(d.values()), 0)
    raw = {b: np.exp(-(x - nearest) / 0.022) for b, x in d.items()}
    raw = {b: np.where(x < 0.02, 0, x) for b, x in raw.items()}
    # Everything below the seat is planted.
    legs = smoothstep(0.62, 0.54, q[:, 1])
    lap = smoothstep(0.715, 0.695, q[:, 1]) * smoothstep(0.08, 0.14, q[:, 2]) * (q[:, 0] < 0.25)
    legs = np.maximum(legs, lap)
    for b in raw:
        raw[b] = raw[b] * (1 - legs)
    raw['hips'] = raw['hips'] + legs
    total = sum(raw.values())
    out = {}
    for b, x in raw.items():
        x = x / total
        if b in ('arm', 'fore', 'hand'):
            out[f'{b}L'], out[f'{b}R'] = np.where(left, x, 0), np.where(left, 0, x)
        else:
            out[b] = x
    return out


def only(bone):
    return lambda p: {bone: np.ones(len(p), np.float32)}


def sided(bone):
    def bones(p):
        left = p[:, 0] >= 0
        return {f'{bone}L': left.astype(np.float32), f'{bone}R': (~left).astype(np.float32)}
    return bones


class Build:
    """How heavy an animal is."""

    def __init__(self, width=1.0, belly=0.0, neck=1.0, arms=1.0, shoulders=1.0):
        self.width, self.belly, self.neck = width, belly, neck
        self.arms, self.shoulders = arms, shoulders

    def torso(self, q, grow=0.0):
        w, g = self.width, grow
        return blend(
            0.075,
            ellipsoid(q, (0, 0.55, 0.0), (0.175 * w + g, 0.14 + g, 0.155 + g)),
            ellipsoid(q, (0, 0.73, 0.02 + self.belly * 0.6), (0.18 * w + self.belly * 0.6 + g, 0.17 + g, 0.15 + self.belly + g)),
            ellipsoid(q, (0, 0.92, 0.0), (0.205 * w + g, 0.155 + g, 0.145 * (w * 0.5 + 0.5) + g)),
            sphere(q, (0.185 * w, 0.965, -0.005), 0.080 * self.shoulders + g),
            capsule(q, (0.03, 1.07, -0.02), (0.17 * w, 0.985, -0.01), 0.055 * self.shoulders + g, 0.060 * self.shoulders + g),
        )

    def arms_only(self, q, grow=0.0, end=1.0):
        a, g = self.arms, grow
        tip = tuple(np.array(ELBOW) + (np.array(WRIST) - np.array(ELBOW)) * end)
        return blend(
            0.03,
            capsule(q, SHOULDER, ELBOW, 0.070 * a + g, 0.058 * a + g),
            capsule(q, ELBOW, tip, 0.058 * a + g, 0.046 * a + g),
        )

    def neck_only(self, q, grow=0.0):
        return capsule(q, (0, 0.98, -0.01), (0, 1.22, 0.035), 0.098 * self.neck + grow, 0.088 * self.neck + grow)

    def body(self, p):
        q = mirror(p)
        legs = blend(
            0.03,
            capsule(q, (0.10, 0.54, 0.02), (0.14, 0.53, 0.40), 0.09, 0.07),
            capsule(q, (0.14, 0.53, 0.40), (0.14, 0.12, 0.38), 0.062, 0.048),
            ellipsoid(q, (0.14, 0.055, 0.43), (0.055, 0.055, 0.115)),
        )
        return blend(0.045, self.torso(q), self.arms_only(q), self.neck_only(q), legs)

    def hand(self, p, claws=False):
        q = mirror(p)
        a = self.arms
        d = ellipsoid(q, (0.232, 0.798, 0.402), (0.047 * a, 0.027 * a, 0.056))
        d = blend(0.02, d, capsule(q, WRIST, (0.233, 0.799, 0.39), 0.040 * a, 0.032 * a))
        for x in (-0.031, 0.0, 0.031):
            d = blend(0.012, d, capsule(q, (0.231 + x, 0.798, 0.435), (0.226 + x * 1.15, 0.790, 0.492), 0.0195 * a, 0.0165 * a))
        return blend(0.012, d, capsule(q, (0.200, 0.795, 0.385), (0.166, 0.791, 0.428), 0.0185 * a, 0.0155 * a))


def hand_bones(p):
    left = p[:, 0] >= 0
    q = mirror(p)
    # Fingers bend at the knuckles; the thumb stays with the palm.
    bend = smoothstep(0.430, 0.462, q[:, 2]) * smoothstep(0.170, 0.190, q[:, 0])
    fore = smoothstep(0.365, 0.335, q[:, 2]) * 0.7
    out = {}
    for s, on in (('L', left), ('R', ~left)):
        out[f'fingers{s}'] = np.where(on, bend, 0)
        out[f'fore{s}'] = np.where(on, fore, 0)
        out[f'hand{s}'] = np.where(on, 1 - bend - fore, 0)
    return out


# ------------------------------------------------------------- hair and fabric


def fur_height(p, flow=(0, -1, 0.15), coarse=1.0):
    """Strands lying along `flow`, for the normal map."""
    f = v3(*flow) / np.linalg.norm(flow)
    side = np.cross(f, v3(0.37, 0.2, 0.9))
    side /= np.linalg.norm(side)
    up = np.cross(f, side)
    wobble = (noise(p, 28, 5) - 0.5) * 0.02
    q = np.stack([p @ f, p @ side + wobble, p @ up + wobble], 1)
    fine = noise(q, np.array([26, 210, 210]) / coarse, 1)
    clumps = noise(q, np.array([12, 70, 70]) / coarse, 2)
    return fine * 0.0011 * coarse + clumps * 0.0022 * coarse


def fur_shade(p, flow=(0, -1, 0.15)):
    """Light and dark strands, multiplied over the coat colour."""
    f = v3(*flow) / np.linalg.norm(flow)
    side = np.cross(f, v3(0.37, 0.2, 0.9))
    side /= np.linalg.norm(side)
    up = np.cross(f, side)
    q = np.stack([p @ f, p @ side, p @ up], 1)
    return (0.80 + 0.16 * noise(q, (22, 190, 190), 1) + 0.13 * noise(q, (10, 60, 60), 2) + 0.10 * fractal(p, 9, 8))[:, None]


def rgb(hex_):
    return v3(*(int(hex_[i : i + 2], 16) / 255 for i in (0, 2, 4)))


def lay(base, color, mask):
    """Paints `color` over `base` where mask is 1."""
    m = np.clip(mask, 0, 1)[:, None]
    return base * (1 - m) + (color if color.ndim == 2 else color[None]) * m


def flat(color, rough=0.6, metal=0.0):
    c = rgb(color)
    return lambda p, n: (np.tile(c, (len(p), 1)), rough, metal)


def weave_height(p):
    """Soft cloth: a little nap and some long, shallow creases."""
    return 0.0012 * noise(p, 160, 3) + 0.006 * noise(p, (9, 16, 9), 4)


# ----------------------------------------------------------------------- faces


def surface_z(field, x, y, start=0.45):
    """Where a head's front surface is at (x, y), in world coordinates."""
    z = np.linspace(start, -0.1, 600, dtype=np.float32)
    p = np.stack([np.full_like(z, x), np.full_like(z, y), z], 1)
    hit = np.argmax(field(p) < 0)
    return float(z[hit])


def eyes(field, x, y, r, iris, lid_paint, sunk=0.55, brow=None, white='fbf6ea', slit=False, wide=0.0, on_eye=False):
    """Eyeballs, lids that can blink, and brows that can scowl.

    Returns (parts, extra bones). x, y are relative to HEAD; `sunk` is how
    far the centre sits behind the skin, in eye radii.
    """
    ez = surface_z(field, x, HEAD[1] + y) - r * sunk
    c = (x, HEAD[1] + y, ez)
    iris_c, white_c = rgb(iris), rgb(white)
    parts, bones = [], {}
    for side, s in (('L', 1), ('R', -1)):
        center = (c[0] * s, c[1], c[2])
        toe = v3(-s * wide, 0, 1)
        toe /= np.linalg.norm(toe)

        def paint(p, n, center=center, toe=toe):
            d = (p - v3(*center)) / r
            a = np.arccos(np.clip(d @ toe, -1, 1))
            col = np.tile(white_c, (len(p), 1))
            ring = smoothstep(0.72, 0.66, a)
            col = lay(col, iris_c * 0.45, ring)
            spokes = 0.85 + 0.3 * noise(np.stack([np.arctan2(d[:, 1], d[:, 0]) * 6, a, a], 1), 1.6, 3)
            col = lay(col, iris_c[None] * spokes[:, None], smoothstep(0.64, 0.58, a))
            pupil = np.sqrt((d[:, 0] * (2.6 if slit else 1)) ** 2 + (d[:, 1] * (0.9 if slit else 1)) ** 2)
            col = lay(col, rgb('0b0710'), smoothstep(0.40, 0.35, pupil) * (d @ toe > 0))
            spark = np.linalg.norm(d - v3(0.26, 0.34, 0.9), axis=1)
            col = lay(col, v3(1, 1, 1), smoothstep(0.17, 0.12, spark))
            return col, 0.06, 0.0

        parts.append(Part(f'eye{side}', mesh_ball(center, (r, r, r), 12, 18), paint, only(f'eye{side}'), detail=1.6))
        m = v3(0, 0.80, -0.60)
        parts.append(Part(
            f'lid{side}',
            mesh_dome(center, r * 1.07, m),
            lid_paint, only(f'lid{side}'),
        ))
        bones |= {f'eye{side}': ('head', center), f'lid{side}': ('head', center)}
        if brow:
            color, lift, thick = brow
            bx0, bx1 = x - r * 0.95, x + r * 1.15
            by = HEAD[1] + y + r * lift
            a = (bx0 * s, by - r * 0.10, surface_z(field, bx0, by) - 0.001)
            b = (bx1 * s, by + r * 0.05, surface_z(field, bx1, by) - 0.003)
            if on_eye:  # No forehead to sit on: rest the brow on the eyelid.
                a = (bx0 * s, by - r * 0.10, ez + r * 0.75)
                b = (bx1 * s, by + r * 0.05, ez + r * 0.45)
            mid = tuple((np.array(a) + np.array(b)) / 2 + v3(0, r * 0.22, 0.002))

            def f(p, a=a, b=b, mid=mid, t=thick):
                return blend(0.006, capsule(p, a, mid, t * 0.85, t), capsule(p, mid, b, t, t * 0.55))

            lo = np.minimum(a, b) - 0.03
            hi = np.maximum(a, b) + 0.03
            shade = rgb(color)
            parts.append(Part(
                f'brow{side}', mesh_field(f, lo, hi, 0.003, 160),
                lambda p, n: (shade[None] * fur_shade(p, (1, 0, 0)), 0.85, 0.0),
                only(f'brow{side}'), lambda p: fur_height(p, (1, 0.1, 0)),
            ))
            bones[f'brow{side}'] = ('head', mid)
    return parts, bones


def fang(a, b, r, bone, color='fff6df'):
    lo = np.minimum(a, b) - r * 2.5
    hi = np.maximum(a, b) + r * 2.5
    return Part('fang', mesh_field(lambda p: capsule(p, a, b, r, r * 0.12), lo, hi, r * 0.45, 70), flat(color, 0.25), only(bone))


def mouth_inside(center, radius):
    """The dark throat behind the teeth."""
    return Part('throat', mesh_ball(center, radius, 8, 12), flat('4a0f16', 0.7), only('head'))


def tongue(center, radius):
    return Part('tongue', mesh_ball(center, radius, 8, 12), flat('e0626f', 0.35), only('jaw'))


# --------------------------------------------------------------------- clothes


def jacket(build, paint, notch=0.115, notch_low=0.80, sleeves=0.93, short=False, lapel=0.010, thick=0.015, hem=0.52, bump=weave_height, tris=2600):
    """A fitted top. `notch` is how wide it opens at the collar, `sleeves` how
    far down the forearm it reaches: 0 leaves the arms bare, unless `short`."""

    def field(p):
        q = mirror(p)
        # The opening runs from the collar down to a point.
        edge = notch * np.clip((q[:, 1] - notch_low) / (1.10 - notch_low), 0, 1.2)
        front = smoothstep(-0.02, 0.03, q[:, 2])
        band = smoothstep(0.050, 0.040, np.abs(q[:, 0] - edge - 0.022)) * front * smoothstep(notch_low - 0.01, notch_low + 0.03, q[:, 1])
        grow = thick + lapel * band
        torso = build.torso(q, 0.0) - grow
        d = torso
        if sleeves > 0:
            d = blend(0.045, torso, build.arms_only(q, thick * 0.9, sleeves))
        elif short:
            cuff = tuple(np.array(SHOULDER) + (np.array(ELBOW) - np.array(SHOULDER)) * 0.70)
            sleeve = capsule(q, SHOULDER, cuff, 0.070 * build.arms + 0.022, 0.066 * build.arms + 0.030)
            along = (q - v3(*SHOULDER)) @ (v3(*ELBOW) - v3(*SHOULDER)) / 0.265
            d = blend(0.045, torso, np.maximum(sleeve, along - 0.185))
        else:
            d = np.maximum(d, q[:, 0] - 0.190 * build.width)
        d = np.maximum(d, hem - q[:, 1])
        d = np.maximum(d, q[:, 1] - 1.135)
        neck_hole = build.neck_only(q, 0.016)
        d = carve(d, neck_hole, 0.008)
        opening = np.maximum(q[:, 0] - edge, 0.02 - q[:, 2])
        return np.maximum(d, -opening) if notch > 0 else d

    mesh = mesh_field(field, (-0.56, 0.46, -0.32), (0.56, 1.17, 0.46), 0.0105, tris)
    return Part('jacket', mesh, paint, body_bones, bump)


def collar(build, color='fffdf6', y=1.055, flare=0.016):
    """A shirt collar standing around the neck."""
    r = 0.098 * build.neck + 0.012

    def field(p):
        q = p - v3(0, y, 0.004)
        q = rotate(q, (0, 0, 0), (1, 0, 0), 14)
        ring = np.linalg.norm(q[:, [0, 2]], axis=1) - r - flare * smoothstep(0.0, -0.03, q[:, 1])
        d = np.sqrt(ring**2 + np.maximum(np.abs(q[:, 1]) - 0.022, 0) ** 2) - 0.0065
        gap = np.abs(q[:, 0]) - np.clip((-q[:, 1] + 0.024) * 0.55, 0, 1)
        return np.maximum(d, -np.maximum(gap, 0.03 - q[:, 2]))

    return Part('collar', mesh_field(field, (-0.19, y - 0.09, -0.19), (0.19, y + 0.09, 0.21), 0.0055, 520), flat(color, 0.7), only('chest'), weave_height)


def bow_tie(build, color, y=1.035, rough=0.4, metal=0.0):
    z = 0.098 * build.neck + 0.040

    def field(p):
        q = mirror(p) - v3(0, y, z)
        wing = ellipsoid(q, (0.040, 0, 0), (0.036, 0.027, 0.013))
        wing = np.maximum(wing, np.abs(q[:, 1]) - (0.009 + q[:, 0] * 0.42))
        return blend(0.004, wing, ellipsoid(q, (0, 0, 0.004), (0.013, 0.014, 0.013)))

    return Part('tie', mesh_field(field, (-0.09, y - 0.05, z - 0.03), (0.09, y + 0.05, z + 0.04), 0.004, 420), flat(color, rough, metal), only('chest'))


def long_tie(build, color, stripe=None, y=1.045):
    def path(t):
        yy = y - t * 0.20
        q = np.array([[0, yy, 0]], np.float32)
        z = np.linspace(0.45, 0, 500, dtype=np.float32)
        p = np.stack([np.zeros_like(z), np.full_like(z, yy), z], 1)
        return float(z[np.argmax(build.body(p) < 0)]) + 0.012

    ys = np.linspace(0, 1, 9)
    zs = np.array([path(t) for t in ys])

    def field(p):
        t = np.clip((y - p[:, 1]) / 0.20, 0, 1)
        z = np.interp(t, ys, zs)
        half = np.interp(t, [0, 0.10, 0.16, 0.85, 1.0], [0.020, 0.013, 0.014, 0.034, 0.004])
        d = np.maximum(np.abs(p[:, 0]) - half, np.abs(p[:, 2] - z) - 0.006)
        return np.maximum(d, np.maximum(y - 0.20 - p[:, 1], p[:, 1] - y)) - 0.003

    a, b = rgb(color), rgb(stripe or color)

    def paint(p, n):
        s = smoothstep(0.35, 0.55, np.sin((p[:, 1] + p[:, 0]) * 150))
        return lay(np.tile(a, (len(p), 1)), b, s), 0.35, 0.0

    return Part('tie', mesh_field(field, (-0.06, y - 0.28, zs.min() - 0.03), (0.06, y + 0.02, zs.max() + 0.03), 0.0045, 420), paint, body_bones)


def buttons(build, color, ys, x=0.0, r=0.010, metal=1.0, grow=0.017):
    out = []
    for y in ys:
        z = np.linspace(0.45, 0, 700, dtype=np.float32)
        p = np.stack([np.full_like(z, abs(x)), np.full_like(z, y), z], 1)
        at = float(z[np.argmax(build.torso(p, grow) < 0)])
        out.append(Part('button', mesh_ball((x, y, at), (r, r, 0.005), 5, 10), flat(color, 0.3, metal), body_bones))
    return out
