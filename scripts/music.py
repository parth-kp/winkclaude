"""Makes the intro's sound: python3 scripts/music.py (needs numpy and macOS's afconvert)."""
import os, subprocess, sys, tempfile, wave
import numpy as np
R = 44100
out = os.path.join(os.path.dirname(__file__), "..", "Resources")
hz = lambda n: 440 * 2 ** ((n - 69) / 12)

def track(n): return np.zeros((int(n * R), 2))
def add(b, at, x, pan=0.0, vol=1.0):
    i = int(at * R); x = x[: len(b) - i]
    b[i:i + len(x), 0] += x * vol * np.cos((pan + 1) * np.pi / 4); b[i:i + len(x), 1] += x * vol * np.sin((pan + 1) * np.pi / 4)
def T(d): return np.arange(int(d * R)) / R
def bell(n, d=1.8):
    t = T(d); f = hz(n)
    return (np.sin(2 * np.pi * f * t) * np.exp(-t * 3) + .35 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 7) + .15 * np.sin(2 * np.pi * f * 5.4 * t) * np.exp(-t * 14)) * np.minimum(1, t / .003)
def pad(n, d, env):
    t = T(d); f = hz(n)
    x = sum(np.sin(2 * np.pi * f * k * (1 + c) * t + k) / k ** 1.8 for k in (1, 2, 3, 4) for c in (-.0016, .0016))
    return x * env(t)
def thump(d=.7):
    t = T(d); return np.sin(2 * np.pi * (46 * t + 26 * (1 - np.exp(-t * 22)) / 6)) * np.exp(-t * 6.5)
def air(d, up=True):
    t = T(d); x = np.random.default_rng(4).standard_normal(len(t)); k = np.exp(-np.arange(200) / 22); x = np.convolve(x, k / k.sum(), "same")
    return x * ((t / d) ** 2.2 if up else np.exp(-t * 3.4))
breath = lambda per, p=1.6: (lambda t: ((1 - np.cos(t / per * 2 * np.pi)) / 2) ** p)
swell = lambda a, r, d: (lambda t: np.minimum(1, t / a) * np.minimum(1, np.maximum(0, d - t) / r))

def save(name, b, tail=.6):
    e = np.zeros_like(b)
    for d, g in ((.031, .30), (.047, .26), (.073, .22), (.113, .17), (.171, .13), (.257, .09), (.389, .06)):
        k = int(d * R); e[k:] += b[:-k, ::-1] * g
    b = np.tanh((b + e) * 1.15)
    n = int(tail * R); b[-n:] *= np.linspace(1, 0, n)[:, None] ** 1.5
    b *= .72 / np.abs(b).max()
    with tempfile.TemporaryDirectory() as d:
        p = os.path.join(d, "x.wav")
        with wave.open(p, "wb") as w: w.setnchannels(2); w.setsampwidth(2); w.setframerate(R); w.writeframes((b * 32767).astype("<i2").tobytes())
        subprocess.run(["afconvert", "-f", "m4af", "-d", "aac", "-b", "128000", p, os.path.join(out, name + ".m4a")], check=True)

f = track(10.6)
for n, p in ((38, 0), (50, -.4), (57, .4)): add(f, 0, pad(n, 3.3, breath(1.65)), p, .16)
add(f, 1.9, air(1.5), 0, .5)
for n, p in ((38, 0), (50, -.5), (57, .5), (62, -.2), (66, .3)): add(f, 3.4, pad(n, 1.75, swell(.01, 1.2, 1.75)), p, .11)
add(f, 3.4, thump(), 0, .95); add(f, 3.4, air(1.2, False), 0, .22)
for i, n in enumerate((74, 78, 81, 86)): add(f, 3.4 + i * .055, bell(n), (-.5, .5, -.2, .3)[i], .13)
for n, p in ((43, 0), (55, -.4), (59, .4), (66, .1)): add(f, 5, pad(n, 1.6, breath(1.6)), p, .17)
add(f, 5.55, thump(), 0, .3)
for n, p in ((45, 0), (52, -.4), (57, .4)): add(f, 6.65, pad(n, 1.6, swell(.12, .5, 1.6)), p, .09)
for i, at in enumerate((6.95, 7.23)): add(f, at, bell(85 + 4 * i, 1.2), (-.35, .35)[i], .3); add(f, at, thump(.25), 0, .35)
add(f, 7.5, air(.75), 0, .28)
for n, p in ((38, 0), (45, -.3), (54, .4), (57, -.5), (62, .5), (69, 0)): add(f, 8.25, pad(n, 2.35, swell(.18, 1.7, 2.35)), p, .1)
add(f, 8.25, thump(), 0, .8)
for i, n in enumerate((74, 81, 86, 90)): add(f, 8.27 + i * .07, bell(n, 2.2), (-.4, .4, -.1, .2)[i], .11)
save("film", f)

r = track(8.4)
for s in (0, 2.8):
    for n, p in ((38, 0), (50, -.4), (57, .3), (66, .5)): add(r, s, pad(n, 2, breath(2, 1.8)), p, .15)
for i, at in enumerate((5.8, 6.08)): add(r, at, bell(85 + 4 * i, 1.6), (-.35, .35)[i], .34); add(r, at, thump(.25), 0, .35)
save("real", r)

b = track(3.2)
for n, p in ((50, 0), (57, -.4), (66, .4), (69, 0)): add(b, 0, pad(n, 3, swell(.05, 2.4, 3)), p, .1)
for i, n in enumerate((74, 78, 81, 86)): add(b, i * .07, bell(n, 2.4), (-.5, .5, -.2, .3)[i], .16)
save("bloom", b, 1)
