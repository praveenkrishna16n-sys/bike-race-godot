"""Calm menu music, synthesized: soft pads on a slow jazz-pop progression, a warm bass, sparse bell notes and
a gentle reverb. 16 bars at 72 bpm (about 53 s) that loop seamlessly (tails wrap round to the start).

usage: blender -b --factory-startup --python tools/make_music.py -- assets/sounds
"""
import os, sys, wave
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1]
SR = 32000
BEAT = 60.0 / 72
BAR = 4 * BEAT
rng = np.random.default_rng(5)

# One chord per bar (MIDI notes): Fmaj7 Em7 Dm7 Cmaj7 | Fmaj7 Em7 Am7 G6, played twice with a different melody.
CHORDS = [[53, 57, 60, 64], [52, 55, 59, 62], [50, 53, 57, 60], [48, 52, 55, 59],
          [53, 57, 60, 64], [52, 55, 59, 62], [45, 48, 52, 55], [43, 47, 50, 52]] * 2
N = int(len(CHORDS) * BAR * SR)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def add_wrapped(out, start, sig):
    idx = (start + np.arange(len(sig))) % len(out)  # tails wrap to the start: a seamless loop
    np.add.at(out, idx, sig)


def pad_note(f, seconds):
    t = np.arange(int(seconds * SR)) / SR
    env = np.minimum(1, t / 1.4) * np.minimum(1, np.maximum(0, (seconds - t) / 1.6))  # slow swell in and out
    x = np.zeros_like(t)
    for detune in (-0.004, 0.004):  # two voices a few cents apart: a gentle chorus
        for k in range(1, 7):
            x += np.sin(2 * np.pi * f * k * (1 + detune) * t + rng.uniform(0, 6.28)) / k ** 1.6
    return x * env * (1 + 0.15 * np.sin(2 * np.pi * 0.2 * t))


def bell(f, seconds=2.5):
    t = np.arange(int(seconds * SR)) / SR
    env = np.exp(-t / 0.7) * np.minimum(1, t / 0.004)
    return env * (np.sin(2 * np.pi * f * t) + 0.25 * np.sin(2 * np.pi * 2 * f * t) + 0.08 * np.sin(2 * np.pi * 3.01 * f * t))


def bass(f, seconds):
    t = np.arange(int(seconds * SR)) / SR
    env = np.minimum(1, t / 0.03) * np.exp(-t / 1.2)
    return env * (np.sin(2 * np.pi * f * t) + 0.2 * np.sin(2 * np.pi * 2 * f * t))


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    s = 0.0
    for _ in range(2):  # twice round, so the filter state wraps across the loop seam
        for i in range(len(x)):
            s = a * s + (1 - a) * x[i]
            y[i] = s
    return y


def comb(x, delay, g):
    """Feedback comb filter, block by block (each block only needs the one before), wrapped for the loop."""
    y = np.zeros(len(x))
    for _ in range(3):
        prev = y.copy()
        for i in range(0, len(x), delay):
            j = min(i + delay, len(x))
            src = (np.arange(i, j) - delay) % len(x)
            y[i:j] = x[i:j] + g * (y[src] if i >= delay else prev[src])
    return y


def reverb(x):
    wet = sum(comb(x, int(SR * d), 0.78) for d in (0.0297, 0.0371, 0.0411, 0.0437)) / 4
    return lowpass(wet, 3500)


pads = np.zeros(N)
bells = np.zeros(N)
low = np.zeros(N)
for bar, chord in enumerate(CHORDS):
    start = int(bar * BAR * SR)
    for m in chord:
        add_wrapped(pads, start, pad_note(hz(m), BAR + 1.6))
    for beat in (0, 2):
        add_wrapped(low, start + int(beat * BEAT * SR), bass(hz(chord[0] - 12), BEAT * 2))
    # Sparse melody on eighth notes, from the chord an octave or two up; quieter the second time round.
    for eighth in range(8):
        if rng.random() < (0.35 if bar < 8 else 0.25):
            m = chord[rng.integers(0, 4)] + (12 if rng.random() < 0.7 else 24)
            add_wrapped(bells, start + int(eighth * BEAT / 2 * SR), bell(hz(m)) * rng.uniform(0.5, 1.0))

pads = lowpass(pads, 1600)
mix = 0.55 * pads / np.max(np.abs(pads)) + 0.3 * bells / np.max(np.abs(bells)) + 0.35 * low / np.max(np.abs(low))
mix = mix + 0.35 * reverb(mix)
mix = np.tanh(1.2 * mix / np.max(np.abs(mix)))
mix = mix / np.max(np.abs(mix)) * 0.7
step = np.percentile(np.abs(np.diff(mix)), 99.9)
print(f"seam step {abs(mix[0] - mix[-1]):.4f}, typical big step {step:.4f}")
assert abs(mix[0] - mix[-1]) <= 1.5 * step, "loop seam must be about a normal step (a click is many times bigger)"  # self-check: no click
os.makedirs(OUT, exist_ok=True)
with wave.open(os.path.join(OUT, "S_Music.wav"), "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((mix * 32767).astype("<i2").tobytes())
print(f"SOUND S_Music: {N / SR:.1f}s")
