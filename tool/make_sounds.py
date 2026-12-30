#!/usr/bin/env python3
"""Synthesises every sound effect into assets/sfx. Needs only numpy.

Run from the project root:  python3 tool/make_sounds.py
"""
import wave
from pathlib import Path

import numpy as np

RATE = 22050
rng = np.random.default_rng(7)


def time(sec):
    return np.arange(int(RATE * sec)) / RATE


def noise(sec):
    return rng.uniform(-1, 1, int(RATE * sec))


def low_pass(x, cutoff):
    """One-pole filter. `cutoff` may be a number or one value per sample."""
    a = 1 - np.exp(-2 * np.pi * np.broadcast_to(cutoff, x.shape) / RATE)
    out = np.empty_like(x)
    y = 0.0
    for i, v in enumerate(x):
        y += a[i] * (v - y)
        out[i] = y
    return out


def sweep(f0, f1, sec, shape=1.0):
    t = time(sec)
    f = f0 + (f1 - f0) * (t / sec) ** shape
    return 2 * np.pi * np.cumsum(f) / RATE


def decay(sec, rate):
    t = time(sec)
    return np.exp(-t * rate) * np.minimum(1, t / 0.004)


def tone(freq, sec, rate, harmonics=(1, 0.4, 0.15)):
    t = time(sec)
    wave_ = sum(h * np.sin(2 * np.pi * freq * (i + 1) * t) for i, h in enumerate(harmonics))
    return wave_ * decay(sec, rate)


def mix(sec, *parts):
    out = np.zeros(int(RATE * sec))
    for at, x in parts:
        i = int(at * RATE)
        x = x[: len(out) - i]
        out[i : i + len(x)] += x
    return out


def brass(freqs, sec, vibrato=0.0):
    t = time(sec)
    f = np.interp(t, np.linspace(0, sec, len(freqs)), freqs)
    phase = 2 * np.pi * np.cumsum(f * (1 + vibrato * np.sin(2 * np.pi * 6 * t))) / RATE
    x = sum(np.sin(phase * k) / k for k in range(1, 9))
    return low_pass(x, 1500) * np.minimum(1, t / 0.03) * np.minimum(1, (sec - t) / 0.06)


C5, D5, E5, G5, A5, C6, E6 = 523, 587, 659, 784, 880, 1047, 1319

SOUNDS = {
    'card': low_pass(noise(0.09), 3800) * decay(0.09, 45),
    'deal': mix(0.75, *[(i * 0.085, low_pass(noise(0.07), 4200) * decay(0.07, 55)) for i in range(8)]),
    'whoosh': low_pass(noise(0.35), 500 + 2600 * np.sin(np.pi * time(0.35) / 0.35)) * np.sin(np.pi * time(0.35) / 0.35),
    'splat': mix(0.45,
                 (0, low_pass(noise(0.3), np.linspace(2600, 250, int(RATE * 0.3))) * decay(0.3, 13) * 2.2),
                 (0, np.sin(sweep(210, 55, 0.18)) * decay(0.18, 18)),
                 (0.12, low_pass(noise(0.2), 900) * decay(0.2, 20) * 0.8)),
    'thwack': mix(0.3, (0, noise(0.04) * decay(0.04, 60) * 1.4), (0, np.sin(sweep(420, 120, 0.2)) * decay(0.2, 22))),
    'splash': low_pass(noise(0.6), np.linspace(5200, 700, int(RATE * 0.6))) * decay(0.6, 7),
    'bluff': mix(0.7, (0, brass([196, 196], 0.14)), (0.15, brass([294, 294, 285], 0.5, 0.01))),
    'liar': mix(1.5, (0, brass([311, 300], 0.3)), (0.32, brass([294, 283], 0.3)),
                (0.64, brass([277, 262, 208, 175], 0.8, 0.03))),
    'honest': mix(0.9, (0, tone(C5, 0.6, 6)), (0.1, tone(E5, 0.6, 6)), (0.2, tone(G5, 0.6, 6)), (0.3, tone(C6, 0.6, 5))),
    'burn': mix(1.1, (0, low_pass(noise(1.1), 700) * np.sin(np.pi * time(1.1) / 1.1) * 1.6),
                *[(float(p), noise(0.02) * decay(0.02, 180)) for p in rng.uniform(0.1, 0.95, 22)]),
    'freeze': mix(0.9, *[(i * 0.05, tone(f, 0.5, 9, (1, 0, 0.3))) for i, f in enumerate([2093, 2637, 3136, 2349, 3520])]),
    'power': np.sin(sweep(240, 1400, 0.38, 2)) * np.sin(np.pi * time(0.38) / 0.38),
    'turn': mix(0.5, (0, tone(A5, 0.3, 11)), (0.11, tone(E6, 0.38, 9))),
    'tick': tone(1400, 0.05, 70, (1,)),
    'coin': mix(0.45, (0, tone(1568, 0.1, 18, (1, 0.5))), (0.07, tone(2093, 0.36, 9, (1, 0.5)))),
    'win': mix(1.7, *[(at, brass([f, f], d) * 0.8) for f, at, d in
                      [(392, 0, 0.14), (523, 0.15, 0.14), (659, 0.3, 0.14), (784, 0.45, 0.3), (659, 0.77, 0.14), (784, 0.92, 0.7)]]),
    # A rubber duck: a pinched reed that slides up, then lets go.
    'squeak': mix(0.42, *[(at, low_pass(np.sign(np.sin(sweep(a, b, d))) * 0.6 + np.sin(sweep(a * 2, b * 2, d)), 3600) * np.sin(np.pi * time(d) / d) ** 0.5)
                          for at, a, b, d in [(0, 620, 1150, 0.13), (0.17, 1100, 720, 0.18)]]),
    'slap': mix(0.4, (0, noise(0.05) * decay(0.05, 55) * 1.5), (0.01, low_pass(noise(0.3), np.linspace(3800, 500, int(RATE * 0.3))) * decay(0.3, 17) * 1.6),
                (0, np.sin(sweep(300, 90, 0.12)) * decay(0.12, 26))),
    'bees': low_pass(sum(np.sin(2 * np.pi * np.cumsum(f * (1 + 0.06 * np.sin(2 * np.pi * w * time(2.2) + w))) / RATE) ** 3 for f, w in [(196, 1.3), (211, 2.1), (233, 1.7), (189, 2.9)]), 1800)
            * np.minimum(1, time(2.2) / 0.2) * np.minimum(1, (2.2 - time(2.2)) / 0.6),
    'thunder': mix(1.8, (0, noise(0.08) * decay(0.08, 30) * 1.3), (0.03, low_pass(noise(1.7), np.linspace(520, 90, int(RATE * 1.7))) * decay(1.7, 2.4) * 5),
                   *[(float(a), low_pass(noise(0.5), 240) * decay(0.5, 7) * 3) for a in (0.25, 0.55, 0.9)]),
    # Whistles all the way down.
    'fall': np.sin(sweep(1900, 420, 0.75, 0.8) + 0.8 * np.sin(2 * np.pi * 7 * time(0.75))) * np.minimum(1, time(0.75) / 0.05) * 0.8,
    'clang': mix(1.5, (0, noise(0.03) * decay(0.03, 80)), *[(0, np.sin(2 * np.pi * f * time(1.5)) * decay(1.5, r) * a) for f, r, a in [(523, 3, 1), (1187, 4, 0.8), (1871, 5, 0.6), (2744, 7, 0.5), (311, 2.6, 0.7)]],
                 (0, np.sin(sweep(130, 40, 0.3)) * decay(0.3, 9) * 1.6)),
    'warp': np.sin(sweep(900, 110, 1.1, 0.5) * (1 + 0.02 * np.sin(2 * np.pi * 5 * time(1.1)))) * np.sin(np.pi * time(1.1) / 1.1) ** 0.6,
    'rattle': mix(0.5, *[(float(a), low_pass(noise(0.05), 1400) * decay(0.05, 60) + 0.6 * np.sin(2 * np.pi * float(f) * time(0.05)) * decay(0.05, 70))
                         for a, f in zip([0, 0.07, 0.13, 0.21, 0.28, 0.36], [240, 310, 220, 330, 260, 290])]),
    'jackpot': mix(1.6, (0, np.sin(sweep(180, 900, 0.16)) * decay(0.16, 9)), *[(0.12 + i * 0.075, tone(f, 0.7, 5, (1, 0.35, 0.2))) for i, f in enumerate([523, 659, 784, 1047, 1319, 1568, 2093])]),
    'gust': low_pass(noise(1.6), 260 + 1500 * np.sin(np.pi * time(1.6) / 1.6) ** 2 * (1 + 0.3 * np.sin(2 * np.pi * 3 * time(1.6)))) * np.sin(np.pi * time(1.6) / 1.6),
    'burp': low_pass(np.sign(np.sin(sweep(62, 96, 0.9) + 2.5 * np.sin(2 * np.pi * 11 * time(0.9)))) * (0.7 + 0.5 * noise(0.9)), 420 + 500 * np.sin(np.pi * time(0.9) / 0.9))
            * np.sin(np.pi * time(0.9) / 0.9) ** 0.5,
    'zip': low_pass(noise(0.32) * (np.sin(sweep(90, 260, 0.32)) > 0), np.linspace(1800, 6500, int(RATE * 0.32))) * np.minimum(1, time(0.32) / 0.02),
    'boing': np.sin(sweep(150, 420, 0.55, 0.4) + 3.2 * np.sin(2 * np.pi * 17 * time(0.55)) * decay(0.55, 6)) * decay(0.55, 6),
    'tap': low_pass(noise(0.03), 2200) * decay(0.03, 110),
}

out = Path('assets/sfx')
out.mkdir(parents=True, exist_ok=True)
for name, x in SOUNDS.items():
    x = x / np.max(np.abs(x)) * (0.35 if name in ('tick', 'tap', 'card', 'whoosh', 'bees') else 0.7)
    with wave.open(str(out / f'{name}.wav'), 'wb') as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((x * 32767).astype('<i2').tobytes())
print(f'{len(SOUNDS)} sounds written')
