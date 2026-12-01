#!/usr/bin/env python3
"""Synthesises Tidewater's sound effects (no recorded audio needed).
Writes 16-bit mono WAVs to assets/sound/. Run: python3 tools/make_sounds.py
Everything is soft and short: this is a cozy game."""
import os, wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sound")
rng = np.random.default_rng(7)


def t_of(sec):
    return np.arange(int(SR * sec)) / SR


def lowpass(x, cutoff):
    # one-pole low-pass, run twice for a gentler slope
    a = np.exp(-2.0 * np.pi * cutoff / SR)
    for _ in range(2):
        y = np.empty_like(x)
        acc = 0.0
        for i in range(len(x)):
            acc = (1 - a) * x[i] + a * acc
            y[i] = acc
        x = y
    return x


def env(n, attack, release):
    e = np.ones(n)
    a = max(1, int(SR * attack))
    r = max(1, int(SR * release))
    e[:a] = np.linspace(0, 1, a)
    e[-r:] *= np.linspace(1, 0, r) ** 2
    return e


def save(name, x, peak=0.8):
    x = np.asarray(x, dtype=np.float64)
    m = np.max(np.abs(x)) or 1.0
    x = np.clip(x / m * peak, -1, 1)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print("wrote", name, len(x) / SR, "s")


def loopable(x, fade=0.6):
    # crossfade the end into the start so it loops without a seam
    n = int(SR * fade)
    head = x[:n].copy()
    x = x[n:].copy()
    k = np.linspace(0, 1, n)
    x[-n:] = x[-n:] * (1 - k) + head * k
    return x


# the sea: low rumbling noise that swells like waves breaking, a loop
t = t_of(12.6)
noise = rng.standard_normal(len(t))
body = lowpass(noise, 380.0)
hiss = lowpass(rng.standard_normal(len(t)), 2200.0) - lowpass(rng.standard_normal(len(t)), 600.0)
swell = 0.55 + 0.45 * np.sin(2 * np.pi * t / 6.0 - 1.2) ** 2
crash = np.clip(np.sin(2 * np.pi * t / 6.0), 0, 1) ** 6
save("sea", loopable(body * swell + hiss * crash * 0.6), 0.5)

# a gull: two quick falling cries
def cry(dur, f0, f1):
    tt = t_of(dur)
    f = np.linspace(f0, f1, len(tt)) + 40 * np.sin(2 * np.pi * 28 * tt)
    ph = 2 * np.pi * np.cumsum(f) / SR
    tone = np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.15 * np.sin(3 * ph)
    return tone * env(len(tt), 0.015, dur * 0.6)
g = np.concatenate([cry(0.22, 1750, 1250), np.zeros(int(SR * 0.08)), cry(0.3, 1650, 1050)])
save("gull", g, 0.45)

# chop: a woody thunk
t = t_of(0.28)
thunk = np.sin(2 * np.pi * 140 * t) * np.exp(-t * 22) + 0.5 * np.sin(2 * np.pi * 260 * t) * np.exp(-t * 30)
crack = lowpass(rng.standard_normal(len(t)), 3000.0) * np.exp(-t * 60)
save("chop", thunk + crack * 0.7, 0.8)

# rock: a stony knock
t = t_of(0.22)
knock = lowpass(rng.standard_normal(len(t)), 1500.0) * np.exp(-t * 35) + 0.4 * np.sin(2 * np.pi * 420 * t) * np.exp(-t * 40)
save("rock", knock, 0.75)

# rustle: leaves for bushes
t = t_of(0.35)
rus = (lowpass(rng.standard_normal(len(t)), 4500.0) - lowpass(rng.standard_normal(len(t)), 900.0)) * env(len(t), 0.03, 0.25)
save("rustle", rus, 0.5)

# click: a soft UI tick
t = t_of(0.035)
save("click", np.sin(2 * np.pi * 1900 * t) * np.exp(-t * 160), 0.35)

# place: a soft thud and a little chime
t = t_of(0.55)
thud = np.sin(2 * np.pi * 95 * t) * np.exp(-t * 14)
chime = (np.sin(2 * np.pi * 880 * t) + 0.5 * np.sin(2 * np.pi * 1320 * t)) * np.exp(-t * 7) * (t > 0.04)
save("place", thud + chime * 0.35, 0.7)

# belt: a little rattle of slats
t = t_of(0.42)
rat = np.zeros(len(t))
for i in range(6):
    s = int(SR * (0.02 + i * 0.055))
    n = int(SR * 0.03)
    rat[s:s + n] += lowpass(rng.standard_normal(n), 2600.0) * np.exp(-np.arange(n) / SR * 90)
save("belt", rat, 0.6)

# remove: a soft poof
t = t_of(0.4)
poof = lowpass(rng.standard_normal(len(t)), 900.0) * env(len(t), 0.02, 0.32)
save("remove", poof, 0.55)

# horn: the boat's low two-tone horn
t = t_of(1.8)
f = np.where(t < 0.8, 155.0, 130.0)
ph = 2 * np.pi * np.cumsum(f) / SR
horn = (np.sin(ph) + 0.6 * np.sin(2 * ph) + 0.3 * np.sin(3 * ph) + 0.15 * np.sin(4 * ph)) * env(len(t), 0.08, 0.5)
horn *= 1 - 0.85 * ((t > 0.78) & (t < 0.86))
save("horn", lowpass(horn, 1400.0), 0.7)

# unlock: a little rising chime
t = t_of(1.1)
ch = np.zeros(len(t))
for i, fr in enumerate([523.25, 659.25, 783.99, 1046.5]):
    st = int(SR * i * 0.12)
    tt = t[: len(t) - st]
    ch[st:] += (np.sin(2 * np.pi * fr * tt) + 0.3 * np.sin(4 * np.pi * fr * tt)) * np.exp(-tt * 4.5)
save("unlock", ch, 0.6)

# machines: a gentle working hum with a soft rhythm, a loop
t = t_of(4.0)
hum = 0.6 * np.sin(2 * np.pi * 70 * t) + 0.3 * np.sin(2 * np.pi * 140 * t)
beat = (0.5 + 0.5 * np.cos(2 * np.pi * 2.0 * t)) ** 8
tock = lowpass(rng.standard_normal(len(t)), 1200.0) * beat
save("machines", loopable(hum * 0.5 + tock * 0.8, 0.4), 0.45)

# take: items into the stores, a soft pop
t = t_of(0.18)
f = np.linspace(500, 900, len(t))
save("take", np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 18), 0.5)
