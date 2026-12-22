"""Makes the brewing sounds (no recorded audio: everything is synthesised, so no licences).

    python tool/make_sounds.py      -> assets/sounds/fire.wav, assets/sounds/bubbles.wav
Both loop seamlessly (the end crossfades into the start)."""
import os
import wave

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")
rng = np.random.default_rng(7)


def save(name, x, seconds):
    n = int(SR * seconds)
    fade = int(SR * 0.6)
    x = x[: n + fade].copy()
    t = np.linspace(0, 1, fade)
    x[:fade] = x[:fade] * t + x[n:n + fade] * (1 - t)  # loop seam
    x = x[:n]
    x = x / (np.abs(x).max() + 1e-9) * 0.9
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def lowpass(x, a):
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += a * (v - acc)
        y[i] = acc
    return y


def fire(seconds=8.0):
    n = int(SR * (seconds + 0.7))
    roar = lowpass(rng.normal(0, 1, n), 0.02) * 3.0
    roar *= 0.7 + 0.3 * lowpass(rng.normal(0, 1, n), 0.0005) * 8
    crackle = np.zeros(n)
    t = 0
    while t < n - 2000:
        burst = int(SR * rng.uniform(0.002, 0.012))
        env = np.exp(-np.linspace(0, 6, burst))
        crackle[t:t + burst] += rng.normal(0, 1, burst) * env * rng.uniform(0.3, 1.0)
        t += int(SR * rng.exponential(0.06 if rng.random() < 0.8 else 0.35))
    crackle -= lowpass(crackle, 0.2)  # keep the snap, lose the thud
    return roar * 0.55 + crackle * 0.9


def bubbles(seconds=6.0):
    n = int(SR * (seconds + 0.7))
    x = lowpass(rng.normal(0, 1, n), 0.01) * 0.6
    t = 0
    while t < n - 4000:
        dur = int(SR * rng.uniform(0.05, 0.11))
        f0 = rng.uniform(160, 420)
        ts = np.arange(dur) / SR
        freq = f0 * (1 + 1.6 * ts / ts[-1])
        blip = np.sin(2 * np.pi * np.cumsum(freq) / SR) * np.exp(-ts * 38)
        x[t:t + dur] += blip * rng.uniform(0.3, 0.9)
        t += int(SR * rng.uniform(0.04, 0.25))
    return x


os.makedirs(OUT, exist_ok=True)
save("fire.wav", fire(), 8.0)
save("bubbles.wav", bubbles(), 6.0)
print("ok")
