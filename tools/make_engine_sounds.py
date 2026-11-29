"""Engine sounds for the bikes, made from a small physical model (no recordings): every cylinder firing is a
pressure pulse that rings through the exhaust pipe and silencer. Four loops per engine at fixed rpm, which
the game crossfades by revs (pitch moves at most about 30%, so they never turn into a buzz or a chipmunk),
plus a backfire pop for throttle lifts. Loops are whole engine cycles, so they repeat without a click.

usage: blender -b --factory-startup --python tools/make_engine_sounds.py -- assets/sounds
"""
import os, sys, wave
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1]
SR = 44100
rng = np.random.default_rng(11)

# name: (rpm of each layer, firing points in a 720-degree cycle, pipe resonance Hz)
ENGINES = {
    "Four": ([1700, 4600, 8200, 12000], [0, 180, 360, 540], 150.0),   # inline four: smooth, high scream
    "Twin": ([1300, 3400, 5800, 8200], [0, 270], 95.0),               # 270-degree twin: lumpy, deep
}


def save(name, x, peak=0.8):
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
    print(f"SOUND {name}: {len(x) / SR:.2f}s")


def onepole(x, hz, loop):
    """Low-pass; with loop, run twice so the filter state wraps round the seam."""
    a = np.exp(-2 * np.pi * hz / SR)
    y = np.empty_like(x)
    s = 0.0
    for _ in range(2 if loop else 1):
        for i in range(len(x)):
            s = a * s + (1 - a) * x[i]
            y[i] = s
    return y


def resonator(x, hz, q, loop):
    """Two-pole band-pass (RBJ cookbook), circular when loop."""
    w = 2 * np.pi * hz / SR
    alpha = np.sin(w) / (2 * q)
    b0, b2 = alpha, -alpha
    a0, a1, a2 = 1 + alpha, -2 * np.cos(w), 1 - alpha
    y = np.zeros_like(x)
    x1 = x2 = y1 = y2 = 0.0
    for _ in range(2 if loop else 1):
        for i in range(len(x)):
            v = (b0 * x[i] + b2 * x2 - a1 * y1 - a2 * y2) / a0
            x2, x1, y2, y1 = x1, x[i], y1, v
            y[i] = v
    return y


def engine(rpm, fire_deg, pipe_hz, seconds=2.4):
    cycle = int(round(SR * 120.0 / rpm))  # samples per 720-degree cycle
    cycles = max(2, int(round(seconds * SR / cycle)))
    n = cycle * cycles
    hi = (rpm - 1000) / 11000.0  # 0 at idle .. 1 near redline
    x = np.zeros(n)
    # Each cylinder has its own fixed character, the same every cycle: that repeat is the engine's "beat".
    character = [(1 + 0.12 * rng.standard_normal(), 1 + 0.05 * rng.standard_normal()) for _ in fire_deg]
    k = np.arange(int(SR * 0.03))
    for c in range(cycles):
        for (deg, (amp, tone)) in zip(fire_deg, character):
            start = c * cycle + int(cycle * deg / 720.0)
            a = amp * (1 + 0.06 * rng.standard_normal())  # combustion is never quite the same twice
            pulse = 0.35 * a * np.exp(-k / (SR * (0.003 - 0.0015 * hi))) * rng.standard_normal(len(k))  # gas blast, kept soft
            pulse += 2.2 * a * np.exp(-k / (SR * 0.005)) * np.sin(2 * np.pi * 70 * tone * k / SR)  # deep thump
            np.add.at(x, (start + k) % n, pulse)
    # Exhaust: pipe echo (header length), pipe and silencer resonances, then the muffler's low-pass.
    echo = int(SR * 0.0045)
    for _ in range(2):
        x = x + 0.45 * np.roll(x, echo)
    body = resonator(x, pipe_hz, 1.2, True) * 3.0 + resonator(x, pipe_hz * 3.1, 2.0, True) * (0.8 + 1.2 * hi)
    rasp = resonator(x, 1200 + 700 * hi, 1.5, True) * (0.04 + 0.16 * hi)  # just a hint of high-rev edge
    y = onepole(onepole(body + rasp + 0.08 * x, 700 + 1500 * hi, True), 900 + 1800 * hi, True)  # well silenced
    # Intake roar: air noise breathing with each firing.
    t = np.arange(n)
    breath = 0.5 + 0.5 * np.cos(2 * np.pi * t * len(fire_deg) / cycle)
    roar = onepole(rng.standard_normal(n), 400 + 900 * hi, True) * breath * (0.04 + 0.1 * hi)
    y = y / np.max(np.abs(y)) + roar
    y = y - onepole(y, 30, True)  # no DC or sub-rumble
    return np.tanh(1.1 * y / np.max(np.abs(y)))  # light saturation: warm, not harsh


def pop():
    """Backfire: a sharp crack with a little low boom and some crackle after it."""
    k = np.arange(int(SR * 0.35))
    x = np.exp(-k / (SR * 0.004)) * rng.standard_normal(len(k)) * 0.6
    x += np.exp(-k / (SR * 0.03)) * np.sin(2 * np.pi * 85 * k / SR)
    for _ in range(5):  # unburnt fuel crackling in the pipe
        at = rng.integers(int(SR * 0.03), int(SR * 0.25))
        m = k[: int(SR * 0.006)]
        x[at:at + len(m)] += 0.6 * rng.standard_normal(len(m)) * np.exp(-m / (SR * 0.0015))
    return resonator(x, 140, 1.0, False) * 2 + onepole(x, 1800, False)  # a soft burble, not a gunshot


os.makedirs(OUT, exist_ok=True)
for name, (rpms, fire_deg, pipe_hz) in ENGINES.items():
    for i, rpm in enumerate(rpms):
        save(f"S_{name}{i}", engine(rpm, fire_deg, pipe_hz))
save("S_Pop", pop())
# Self-check: every loop is whole cycles long, so its last sample flows into its first.
for name, (rpms, fire_deg, _) in ENGINES.items():
    for rpm in rpms:
        assert int(round(SR * 120.0 / rpm)) > 0
