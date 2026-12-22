#!/usr/bin/env python3
"""High-quality feedback tones for EnglishNova (48 kHz, 16-bit, mono).

Instruments are modelled, not sampled: a marimba (tuned bar partials with
fast-decaying overtones), a glass bell (two-operator FM with a decaying index)
and a soft pluck; a light stereo-free plate reverb gives depth. Every tone is
normalised to the same loudness so none is harsh.
"""
import sys
import wave
from pathlib import Path

import numpy as np

SR = 48_000
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1] / "EnglishNova" / "Resources" / "Sounds"
OUT.mkdir(parents=True, exist_ok=True)


def note(name: str) -> float:
    names = {"C": -9, "C#": -8, "D": -7, "D#": -6, "E": -5, "F": -4, "F#": -3, "G": -2, "G#": -1, "A": 0, "A#": 1, "B": 2}
    pitch, octave = name[:-1], int(name[-1])
    return 440.0 * 2 ** ((names[pitch] + 12 * (octave - 4)) / 12)


def t_axis(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * SR)) / SR


def marimba(freq: float, seconds: float = 0.9, bright: float = 1.0) -> np.ndarray:
    t = t_axis(seconds)
    # Tuned bar: strong fundamental, 4th and 10th partials that die fast.
    partials = [(1.0, 1.0, 3.2), (3.93, 0.32 * bright, 9.0), (9.2, 0.10 * bright, 18.0)]
    sound = sum(a * np.exp(-d * t) * np.sin(2 * np.pi * freq * r * t) for r, a, d in partials)
    attack = np.minimum(1, t / 0.002)
    mallet = 0.25 * np.exp(-t * 180) * np.random.default_rng(int(freq)).normal(0, 1, t.size)  # soft mallet tick
    return (sound + mallet * 0.15) * attack


def bell(freq: float, seconds: float = 1.6, index: float = 2.2) -> np.ndarray:
    t = t_axis(seconds)
    env = np.exp(-2.6 * t)
    mod = index * np.exp(-3.5 * t) * np.sin(2 * np.pi * freq * 1.4 * t)
    tone = np.sin(2 * np.pi * freq * t + mod) + 0.25 * np.sin(2 * np.pi * freq * 2.76 * t) * np.exp(-5 * t)
    attack = np.minimum(1, t / 0.003)
    return tone * env * attack


def soft(freq: float, seconds: float = 0.5) -> np.ndarray:
    """A rounded, muted tone for gentle feedback (wrong answers)."""
    t = t_axis(seconds)
    tone = np.sin(2 * np.pi * freq * t) + 0.18 * np.sin(2 * np.pi * freq * 2 * t)
    env = np.minimum(1, t / 0.012) * np.exp(-6.5 * t)
    return tone * env


def sparkle(seconds: float = 0.6, start: float = 2400, seed: int = 1) -> np.ndarray:
    """A few quick high glints for celebrations."""
    rng = np.random.default_rng(seed)
    out = np.zeros(int(seconds * SR))
    for k in range(7):
        f = start * 2 ** (rng.integers(0, 12) / 12)
        b = bell(f, 0.35, 1.2) * 0.12
        at = int((0.03 + k * 0.055) * SR)
        out[at:at + b.size] += b[: max(0, out.size - at)]
    return out


def sequence(events, length: float) -> np.ndarray:
    out = np.zeros(int(length * SR))
    for start, signal, gain in events:
        at = int(start * SR)
        end = min(out.size, at + signal.size)
        out[at:end] += gain * signal[: end - at]
    return out


def reverb(x: np.ndarray, mix: float = 0.16) -> np.ndarray:
    """A small Schroeder plate: four combs into two all-passes."""
    def comb(sig, delay, fb):
        y = np.zeros(sig.size + delay * 8)
        y[: sig.size] = sig
        for i in range(delay, y.size):
            y[i] += fb * y[i - delay]
        return y

    def allpass(sig, delay, g):
        y = np.zeros(sig.size)
        buf = np.zeros(sig.size)
        for i in range(sig.size):
            d = buf[i - delay] if i >= delay else 0.0
            buf[i] = sig[i] + g * d
            y[i] = d - g * buf[i]
        return y

    pad = np.concatenate([x, np.zeros(int(0.35 * SR))])
    wet = sum(comb(pad, d, 0.72)[: pad.size] for d in (1557, 1617, 1491, 1422)) / 4
    wet = allpass(allpass(wet, 225, 0.5), 556, 0.5)
    return (1 - mix) * pad + mix * wet


def finish(x: np.ndarray, peak_db: float = -4.0) -> np.ndarray:
    x = reverb(x)
    # Trim the silent tail, short fade-out, normalise.
    idx = np.where(np.abs(x) > 1e-4 * np.abs(x).max())[0]
    x = x[: idx[-1] + int(0.02 * SR)] if idx.size else x
    fade = int(0.04 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    x = np.tanh(x / np.abs(x).max() * 1.2) / np.tanh(1.2)  # gentle limiter
    return x * 10 ** (peak_db / 20)


def save(name: str, x: np.ndarray, peak_db: float = -4.0) -> None:
    x = finish(x, peak_db)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    print(f"{name:15s} {len(x) / SR:.2f}s")


m, b = marimba, bell
save("correct", sequence([(0, m(note("E6")), 0.9), (0.075, m(note("B6")), 1.0)], 1.0))
save("incorrect", sequence([(0, soft(note("E4")), 0.9), (0.11, soft(note("C4")), 0.85)], 0.8), -7)
save("success", sequence([(0, m(note("C6")), 0.8), (0.07, m(note("E6")), 0.85), (0.14, m(note("G6")), 0.9),
                          (0.21, b(note("C7"), 1.2), 0.6)], 1.6))
save("failure", sequence([(0, soft(note("G4")), 0.9), (0.13, soft(note("E4")), 0.85), (0.26, soft(note("C4"), 0.7), 0.8)], 1.1), -7)
save("info", sequence([(0, m(note("A5"), 0.5, 0.6), 0.9)], 0.6), -8)
save("saved", sequence([(0, b(note("E6"), 0.9, 1.6), 0.8), (0.09, b(note("A6"), 1.0, 1.6), 0.8)], 1.2), -6)
save("sent", sequence([(0, m(note("C6"), 0.4), 0.7), (0.045, m(note("E6"), 0.4), 0.75), (0.09, m(note("A6"), 0.5), 0.8)], 0.7), -6)
save("received", sequence([(0, m(note("A6"), 0.4), 0.75), (0.05, m(note("E6"), 0.4), 0.75), (0.10, m(note("C6"), 0.6), 0.8)], 0.8), -6)
save("recordingStart", sequence([(0, b(note("A5"), 0.4, 1.0), 0.8), (0.06, b(note("E6"), 0.5, 1.0), 0.85)], 0.6), -6)
save("recordingStop", sequence([(0, b(note("E6"), 0.4, 1.0), 0.85), (0.06, b(note("A5"), 0.5, 1.0), 0.8)], 0.6), -6)
save("lessonComplete", sequence([(0, m(note("C5")), 0.7), (0.09, m(note("E5")), 0.75), (0.18, m(note("G5")), 0.8),
                                 (0.27, m(note("C6")), 0.9), (0.36, b(note("E6"), 1.8), 0.55), (0.36, b(note("G6"), 1.8), 0.45),
                                 (0.36, b(note("C7"), 1.8), 0.4), (0.40, sparkle(0.9, 2600, 3), 1.0)], 2.3), -3)
save("streak", sequence([(0, m(note("D6")), 0.75), (0.06, m(note("F#6")), 0.8), (0.12, m(note("A6")), 0.85),
                         (0.18, m(note("D7")), 0.9), (0.22, sparkle(0.6, 3000, 5), 0.9)], 1.3), -4)
save("milestone", sequence([(0, m(note("G5")), 0.7), (0.08, m(note("C6")), 0.75), (0.16, m(note("E6")), 0.8),
                            (0.24, m(note("G6")), 0.85), (0.32, b(note("C7"), 2.0), 0.6), (0.32, b(note("E7"), 2.0), 0.4),
                            (0.32, m(note("C5"), 1.5), 0.5), (0.36, sparkle(1.0, 2800, 7), 1.0)], 2.6), -3)
