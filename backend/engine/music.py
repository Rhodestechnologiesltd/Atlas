"""Music: a royalty-free soundtrack generated for every reel, so there is nothing to license.
Also beat detection for a song the user brings.

Each vibe is a small arrangement (drums, bass, chords, lead) rendered with numpy at 44.1 kHz.
It returns the exact beat times, so the editor can cut every shot on a beat.
"""
from __future__ import annotations

import wave
from dataclasses import dataclass

import numpy as np
from scipy.signal import butter, fftconvolve, sosfilt

from .media import run

SR = 44100


@dataclass
class Track:
    path: str
    bpm: float
    beats: list[float]  # seconds, from the reel's start
    source: str  # "generated" | "upload"


@dataclass(frozen=True)
class Vibe:
    name: str
    bpm: float
    root: int  # MIDI note of the key's root
    progression: tuple[tuple[int, ...], ...]  # chord tones, semitones above root
    beats_per_shot: tuple[int, ...]  # shot lengths the editor cycles through
    transition: str  # "cut" | "fade"


VIBES = {
    "energetic": Vibe("energetic", 124, 57, ((0, 3, 7), (-4, 0, 3), (3, 7, 10), (-2, 2, 5)), (2, 2, 4, 2), "cut"),
    "chill": Vibe("chill", 88, 53, ((0, 4, 7, 11), (-1, 2, 7, 11), (-3, 0, 4, 7), (-5, -1, 2, 5)), (4, 4, 6), "fade"),
    "cinematic": Vibe("cinematic", 78, 50, ((0, 3, 7), (-4, 0, 3), (3, 7, 10), (-2, 2, 5)), (4, 6, 4, 8), "fade"),
}


def _hz(midi: float) -> float:
    return 440.0 * 2 ** ((midi - 69) / 12)


def _env(n: int, a: float, d: float, s: float, r: float) -> np.ndarray:
    """ADSR envelope over n samples (a, d, r in seconds; s = sustain level)."""
    a_n, d_n, r_n = int(a * SR), int(d * SR), int(r * SR)
    s_n = max(n - a_n - d_n - r_n, 0)
    e = np.concatenate([np.linspace(0, 1, a_n, endpoint=False), np.linspace(1, s, d_n, endpoint=False),
                        np.full(s_n, s), np.linspace(s, 0, r_n)])
    return np.pad(e, (0, max(n - len(e), 0)))[:n]


def _tone(freq: float, seconds: float, harmonics: int = 1, bright: float = 1.0) -> np.ndarray:
    t = np.arange(int(seconds * SR)) / SR
    out = np.zeros_like(t)
    for k in range(1, harmonics + 1):
        if freq * k > 12000:
            break
        out += np.sin(2 * np.pi * freq * k * t) / (k ** (1.6 / bright))
    return out / max(np.abs(out).max(), 1e-9)


def _add(buf: np.ndarray, sig: np.ndarray, at: float, gain: float, pan: float = 0.0) -> None:
    i = int(at * SR)
    if i >= buf.shape[1]:
        return
    sig = sig[: buf.shape[1] - i]
    buf[0, i: i + len(sig)] += sig * gain * (1 - max(pan, 0))
    buf[1, i: i + len(sig)] += sig * gain * (1 + min(pan, 0))


def _kick() -> np.ndarray:
    t = np.arange(int(0.35 * SR)) / SR
    f = 50 + 110 * np.exp(-t * 35)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9)


def _clap(rng: np.random.Generator) -> np.ndarray:
    n = int(0.25 * SR)
    noise = rng.standard_normal(n)
    band = sosfilt(butter(2, [900, 4000], btype="band", fs=SR, output="sos"), noise)
    return band * np.exp(-np.arange(n) / SR * 18) * 0.9


def _hat(rng: np.random.Generator, length: float = 0.06) -> np.ndarray:
    n = int(length * SR)
    hp = sosfilt(butter(2, 7000, btype="high", fs=SR, output="sos"), rng.standard_normal(n))
    return hp * np.exp(-np.arange(n) / SR * 60)


def generate(vibe_name: str, seconds: float, out_path: str, seed: int = 7) -> Track:
    v = VIBES[vibe_name]
    rng = np.random.default_rng(seed)
    beat = 60 / v.bpm
    bars = int(np.ceil((seconds + 1.5) / (beat * 4))) + 1
    total = bars * 4 * beat + 3
    buf = np.zeros((2, int(total * SR)))
    pads = np.zeros_like(buf)
    kick, clap = _kick(), _clap(rng)

    for bar in range(bars):
        chord = v.progression[bar % len(v.progression)]
        t0 = bar * 4 * beat
        intro = bar == 0 and v.name != "energetic"
        # --- chords (pad), with a soft attack, panned slightly wide
        for i, semis in enumerate(chord):
            f = _hz(v.root + 12 + semis)
            if v.name == "chill":
                sig = _tone(f, 4 * beat, 3, 0.7) * _env(int(4 * beat * SR), 0.02, 1.2, 0.35, 0.6)
                sig *= 1 + 0.15 * np.sin(2 * np.pi * 4.5 * np.arange(len(sig)) / SR)  # tremolo, electric-piano feel
            else:
                sig = _tone(f, 4 * beat + 0.4, 6, 0.8) * _env(int((4 * beat + 0.4) * SR), 0.35, 0.5, 0.75, 0.6)
            _add(pads, sig, t0, 0.11, pan=(-0.3, 0.3, 0, 0.15)[i % 4])
        # --- bass on the root
        bass_f = _hz(v.root - 12 + chord[0])
        if v.name == "energetic":
            for e in range(8):  # driving off-beat eighths
                if e % 2 == 1:
                    _add(buf, _tone(bass_f, beat / 2, 3) * _env(int(beat / 2 * SR), 0.005, 0.1, 0.6, 0.05), t0 + e * beat / 2, 0.32)
        else:
            _add(buf, _tone(bass_f, 4 * beat, 2) * _env(int(4 * beat * SR), 0.02, 0.8, 0.6, 0.4), t0, 0.3)
        # --- lead: arpeggio over the chord (energetic / cinematic pulse)
        if v.name in ("energetic", "cinematic") and not intro:
            steps = 8 if v.name == "energetic" else 8
            for s in range(steps):
                note = v.root + 24 + chord[s % len(chord)] + (12 if s % 4 == 3 and v.name == "energetic" else 0)
                d = beat / 2
                sig = _tone(_hz(note), d, 4, 1.2) * _env(int(d * SR), 0.003, d * 0.6, 0.0, 0.01)
                _add(buf, sig, t0 + s * d, 0.07 if v.name == "energetic" else 0.05, pan=0.35 if s % 2 else -0.35)
        # --- drums
        if intro:
            continue
        for b in range(4):
            tb = t0 + b * beat
            if v.name == "energetic":
                _add(buf, kick, tb, 0.9)
                if b in (1, 3):
                    _add(buf, clap, tb, 0.45)
                _add(buf, _hat(rng), tb + beat / 2, 0.22, pan=0.2)
            elif v.name == "chill":
                if b == 0 or (b == 2 and bar % 2):
                    _add(buf, kick, tb, 0.55)
                if b == 2:
                    _add(buf, clap, tb, 0.25)
                for h in range(2):
                    _add(buf, _hat(rng, 0.04), tb + h * beat / 2 + (0.02 if h else 0), 0.1, pan=0.25)
            else:  # cinematic: a deep hit on each bar, a pulse on 3
                if b == 0:
                    _add(buf, kick, tb, 0.9)
                    _add(buf, _tone(_hz(v.root - 24), 2.5, 2) * np.exp(-np.arange(int(2.5 * SR)) / SR * 1.6), tb, 0.35)
                if b == 2:
                    _add(buf, kick, tb, 0.4)

    # Room: a short synthetic reverb on the pads only, so drums stay punchy.
    ir_n = int(1.6 * SR)
    ir = rng.standard_normal(ir_n) * np.exp(-np.arange(ir_n) / SR * 3.2)
    ir /= np.abs(ir).sum() / 6
    wet = np.stack([fftconvolve(pads[c], ir)[: pads.shape[1]] for c in range(2)])
    mix = buf + pads * 0.8 + wet * 0.35
    mix = sosfilt(butter(2, 30, btype="high", fs=SR, output="sos"), mix, axis=1)  # remove rumble
    mix = np.tanh(mix * 1.4) / np.tanh(1.4)  # gentle glue / limiting
    mix = mix[:, : int((seconds + 0.05) * SR)]
    fade = int(min(1.5, seconds / 4) * SR)
    mix[:, -fade:] *= np.linspace(1, 0, fade) ** 1.5
    mix /= max(np.abs(mix).max(), 1e-9) / 0.89
    _write_wav(out_path, mix)
    beats = [i * beat for i in range(int(seconds / beat) + 1)]
    return Track(out_path, v.bpm, beats, "generated")


def _write_wav(path: str, stereo: np.ndarray) -> None:
    pcm = (np.clip(stereo.T, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


# ---------------------------------------------------------------- user songs

def analyze_song(path: str, seconds: float, out_path: str) -> Track:
    """Find the tempo and beats of an uploaded song, skip a quiet intro, and cut it to length."""
    sr = 22050
    raw = run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(sr), "-f", "f32le", "-"], timeout=300)
    y = np.frombuffer(raw, dtype=np.float32)
    if len(y) < sr * 3:
        raise ValueError("song is too short")
    bpm, beats = detect_beats(y, sr)

    # Start on the first beat where the song is properly going (skips silent / quiet intros).
    hop = 512
    rms = np.sqrt(np.convolve(y ** 2, np.ones(hop) / hop, mode="same")[::hop])
    loud = np.percentile(rms, 60) * 0.5
    start = next((b for b in beats if rms[min(int(b * sr / hop), len(rms) - 1)] > loud), beats[0] if beats else 0.0)
    if start + seconds > len(y) / sr:  # short song: start earlier rather than run out
        start = max(0.0, len(y) / sr - seconds - 0.1)
        start = min(beats, key=lambda b: abs(b - start)) if beats else start
    fade = min(1.5, seconds / 4)
    run(["ffmpeg", "-v", "error", "-y", "-ss", f"{start:.3f}", "-t", f"{seconds:.3f}", "-i", path,
         "-af", f"afade=t=in:d=0.05,afade=t=out:st={max(seconds - fade, 0):.3f}:d={fade:.3f}",
         "-ac", "2", "-ar", str(SR), out_path], capture=False)
    rel = [b - start for b in beats if start - 1e-6 <= b <= start + seconds]
    return Track(out_path, bpm, rel, "upload")


def detect_beats(y: np.ndarray, sr: int) -> tuple[float, list[float]]:
    """Tempo by autocorrelation of a spectral-flux onset envelope; beats by best grid phase."""
    n_fft, hop = 1024, 512
    frames = 1 + (len(y) - n_fft) // hop
    idx = np.arange(n_fft)[None, :] + hop * np.arange(frames)[:, None]
    spec = np.abs(np.fft.rfft(y[idx] * np.hanning(n_fft), axis=1))
    spec = np.log1p(spec * 10)
    flux = np.maximum(spec[1:] - spec[:-1], 0).sum(axis=1)
    flux = np.concatenate([[0], flux])
    flux -= np.convolve(flux, np.ones(16) / 16, mode="same")  # remove slow loudness changes
    flux = np.maximum(flux, 0)
    fps = sr / hop

    ac = np.correlate(flux, flux, mode="full")[len(flux) - 1:]
    best_bpm, best = 120.0, -1.0
    for bpm in np.arange(70, 181, 0.5):
        lag = fps * 60 / bpm
        lo, hi = int(np.floor(lag)), int(np.ceil(lag))
        if hi >= len(ac):
            continue
        val = ac[lo] + (ac[hi] - ac[lo]) * (lag - lo)
        val *= np.exp(-0.5 * (np.log2(bpm / 120) / 0.9) ** 2)  # mild preference for common tempos
        if val > best:
            best, best_bpm = val, float(bpm)

    # Refine tempo and phase together: the grid that lands on the most onset energy wins.
    def grid_fit(bpm: float) -> tuple[float, float]:
        period = fps * 60 / bpm
        phases = np.arange(0, period, 0.5)
        sums = [flux[np.round(np.arange(p, len(flux), period)).astype(int).clip(0, len(flux) - 1)].mean()
                for p in phases]
        i = int(np.argmax(sums))
        return float(sums[i]), float(phases[i])

    fits = {b: grid_fit(b) for b in np.arange(best_bpm - 1.5, best_bpm + 1.51, 0.05)}
    best_bpm = round(float(max(fits, key=lambda b: fits[b][0])), 2)
    phase = fits[min(fits, key=lambda b: abs(b - best_bpm))][1]
    period = fps * 60 / best_bpm
    beats = list(np.arange(phase, len(flux), period) / fps)
    return best_bpm, [float(b) for b in beats]
