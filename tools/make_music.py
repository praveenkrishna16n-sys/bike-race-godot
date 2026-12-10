"""Pre-race music, synthesized: a driving electronic loop for the menus and lobby, getting you ready to ride.
A minor, i-VI-III-VII (Am F C G) at 112 bpm: four-on-the-floor kick, claps, offbeat hats, a pumping 16th-note
bass, side-chained pads and a synth hook in the second half. 16 bars (about 34 s) that loop seamlessly (tails
wrap round to the start).

usage: blender -b --factory-startup --python tools/make_music.py -- assets/sounds
"""
import os, sys, wave
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1]
SR = 32000
BEAT = 60.0 / 112
BAR = 4 * BEAT
rng = np.random.default_rng(9)

# One chord per bar (MIDI): Am F C G, four times; the hook comes in on bar 9.
CHORDS = [[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]] * 4
HOOK = [76, 74, 72, 74, 76, 79, 76, 72, 74, 72, 71, 72, 74, 71, 67, 69]  # one note per eighth, two bars
N = int(len(CHORDS) * BAR * SR)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def add_wrapped(out, start, sig):
    idx = (start + np.arange(len(sig))) % len(out)  # tails wrap to the start: a seamless loop
    np.add.at(out, idx, sig)


def saw(f, t, voices=(-0.006, 0.0, 0.006)):
    x = np.zeros_like(t)
    for d in voices:  # a few detuned saws: wide and warm
        ph = (f * (1 + d) * t + rng.uniform(0, 1)) % 1.0
        x += 2 * ph - 1
    return x / len(voices)


def pad_note(f, seconds):
    t = np.arange(int(seconds * SR)) / SR
    env = np.minimum(1, t / 0.25) * np.minimum(1, np.maximum(0, (seconds - t) / 0.4))
    return saw(f, t) * env


def kick():
    t = np.arange(int(0.32 * SR)) / SR
    f = 45 + 110 * np.exp(-t / 0.035)  # pitch drops: a punchy thump
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.12)


def noise_hit(seconds, decay, hp):
    k = np.arange(int(seconds * SR))
    x = rng.standard_normal(len(k)) * np.exp(-k / (SR * decay))
    return x - lowpass(x, hp, loop=False)  # high-passed noise


def clap():
    x = noise_hit(0.25, 0.05, 900) * 0.8
    for d in (0.008, 0.016):  # three quick slaps
        x[int(d * SR):] += noise_hit(0.25 - d, 0.01, 900)[: len(x) - int(d * SR)] * 0.6
    return x


def pluck(f, seconds=0.5):
    t = np.arange(int(seconds * SR)) / SR
    env = np.exp(-t / 0.18) * np.minimum(1, t / 0.003)
    sq = np.sign(np.sin(2 * np.pi * f * t)) * 0.6 + np.sin(2 * np.pi * 2 * f * t) * 0.3
    return sq * env


def lowpass(x, cutoff, loop=True):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    s = 0.0
    for _ in range(2 if loop else 1):  # twice round, so the filter state wraps across the loop seam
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
    wet = sum(comb(x, int(SR * d), 0.7) for d in (0.0297, 0.0371, 0.0411, 0.0437)) / 4
    return lowpass(wet, 3000)


pads = np.zeros(N)
bassl = np.zeros(N)
drums = np.zeros(N)
lead = np.zeros(N)
K, C = kick(), clap()
for bar, chord in enumerate(CHORDS):
    start = int(bar * BAR * SR)
    for m in chord:
        add_wrapped(pads, start, pad_note(hz(m), BAR))
    root = chord[0] - 24
    for s16 in range(16):  # pumping 16th-note bass: root, octave on the offbeats
        m = root + (12 if s16 % 4 == 2 else 0)
        t = np.arange(int(BEAT / 4 * SR * 0.9)) / SR
        add_wrapped(bassl, start + int(s16 * BEAT / 4 * SR), saw(hz(m), t, (0.0,)) * np.exp(-t / 0.09))
    for beat in range(4):
        b0 = start + int(beat * BEAT * SR)
        add_wrapped(drums, b0, K)
        if beat % 2 == 1 and bar >= 2:
            add_wrapped(drums, b0, C * 0.5)
        if bar >= 1:
            add_wrapped(drums, b0 + int(BEAT / 2 * SR), noise_hit(0.06, 0.015, 6000) * 0.35)  # offbeat hat
    if bar >= 8:  # the hook
        for e in range(8):
            add_wrapped(lead, start + int(e * BEAT / 2 * SR), pluck(hz(HOOK[(bar % 2) * 8 + e])))

# Side-chain pump: pads and bass duck on every kick, the classic dance-music breathing.
t = (np.arange(N) / SR) % BEAT
pump = 1 - 0.65 * np.exp(-t / 0.09)
pads = lowpass(pads, 1400) * pump
bassl = lowpass(bassl, 600) * pump
lead = lowpass(lead, 3500)
norm = lambda x: x / (np.max(np.abs(x)) + 1e-9)
mix = 0.4 * norm(pads) + 0.5 * norm(bassl) + 0.6 * norm(drums) + 0.3 * norm(lead)
mix = mix + 0.25 * reverb(0.4 * norm(pads) + 0.3 * norm(lead))
mix = np.tanh(1.3 * mix / np.max(np.abs(mix)))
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
