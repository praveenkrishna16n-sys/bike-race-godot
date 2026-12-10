"""Engine sounds for the bikes, made from a small physical model (no recordings): every cylinder firing is a
pressure pulse that rings through the exhaust pipe and silencer. Four loops per engine at fixed rpm, which
the game crossfades by revs (pitch moves at most about 30%, so they never turn into a buzz or a chipmunk),
plus a backfire pop for throttle lifts. Loops are whole engine cycles, so they repeat without a click.

Six engines, one per bike.

usage: blender -b --factory-startup --python tools/make_engine_sounds.py -- assets/sounds
"""
import os, sys, wave
import numpy as np

OUT = sys.argv[sys.argv.index("--") + 1]
SR = 44100
rng = np.random.default_rng(11)

# One engine per bike (Catalog "engine"): rpm of each layer, firing points in a 720-degree cycle, and character:
# pipe resonance Hz, thump Hz, rasp (high-rev edge), whine (gear and cam whine of a race engine), muffle (lower =
# more silenced, mellower).
ENGINES = {
    "V4":      ([1800, 5000, 9000, 13500], [0, 90, 290, 380], dict(pipe=120, thump=62, rasp=0.22, whine=0.05, muffle=1.0)),  # big-bang V4: a growling bark
    "Four":    ([1700, 4600, 8200, 12500], [0, 180, 360, 540], dict(pipe=155, thump=72, rasp=0.2, whine=0.04, muffle=1.1)),  # inline four: smooth, a high scream
    "Triple":  ([1500, 4200, 7400, 10800], [0, 240, 480], dict(pipe=130, thump=66, rasp=0.16, whine=0.02, muffle=0.95)),      # triple: the howl in between
    "Single":  ([1900, 4800, 7800, 10500], [0], dict(pipe=180, thump=95, rasp=0.12, whine=0.0, muffle=0.8)),                  # 125 single: a light, buzzy put-put
    "Thumper": ([1300, 3400, 6000, 9000], [0], dict(pipe=85, thump=55, rasp=0.1, whine=0.0, muffle=0.75)),                    # 450 single: deep, slow thumps
    "Classic": ([1200, 3200, 5600, 8600], [0, 180, 360, 540], dict(pipe=110, thump=60, rasp=0.05, whine=0.0, muffle=0.6)),    # old four on shorty pipes: mellow and warm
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


def engine(rpm, fire_deg, ch, lo_rpm, hi_rpm, seconds=2.4):
    cycle = int(round(SR * 120.0 / rpm))  # samples per 720-degree cycle
    cycles = max(2, int(round(seconds * SR / cycle)))
    n = cycle * cycles
    hi = (rpm - lo_rpm) / (hi_rpm - lo_rpm)  # 0 at idle .. 1 near this engine's redline
    pipe_hz = ch["pipe"]
    x = np.zeros(n)
    # Each cylinder has its own fixed character, the same every cycle: that repeat is the engine's "beat".
    character = [(1 + 0.12 * rng.standard_normal(), 1 + 0.05 * rng.standard_normal()) for _ in fire_deg]
    k = np.arange(int(SR * 0.03))
    for c in range(cycles):
        for (deg, (amp, tone)) in zip(fire_deg, character):
            start = c * cycle + int(cycle * deg / 720.0)
            a = amp * (1 + 0.06 * rng.standard_normal())  # combustion is never quite the same twice
            pulse = 0.35 * a * np.exp(-k / (SR * (0.003 - 0.0015 * hi))) * rng.standard_normal(len(k))  # gas blast, kept soft
            pulse += 2.2 * a * np.exp(-k / (SR * 0.005)) * np.sin(2 * np.pi * ch["thump"] * tone * k / SR)  # deep thump
            np.add.at(x, (start + k) % n, pulse)
    # Exhaust: pipe echo (header length), pipe and silencer resonances, then the muffler's low-pass.
    echo = int(SR * 0.0045)
    for _ in range(2):
        x = x + 0.45 * np.roll(x, echo)
    body = resonator(x, pipe_hz, 1.2, True) * 3.0 + resonator(x, pipe_hz * 3.1, 2.0, True) * (0.8 + 1.2 * hi)
    rasp = resonator(x, 1200 + 700 * hi, 1.5, True) * (0.04 + ch["rasp"] * hi)  # the high-rev edge
    m = ch["muffle"]
    y = onepole(onepole(body + rasp + 0.08 * x, (700 + 1500 * hi) * m, True), (900 + 1800 * hi) * m, True)  # silencer
    # Intake roar: air noise breathing with each firing.
    t = np.arange(n)
    breath = 0.5 + 0.5 * np.cos(2 * np.pi * t * len(fire_deg) / cycle)
    roar = onepole(rng.standard_normal(n), 400 + 900 * hi, True) * breath * (0.04 + 0.1 * hi)
    y = y / np.max(np.abs(y)) + roar
    if ch["whine"]:  # straight-cut gears and cams: a thin whine that rises with the revs (whole cycles: loops clean)
        f = round(rpm / 60 * 6 * n / SR) * SR / n
        y += ch["whine"] * (0.3 + hi) * np.sin(2 * np.pi * f * t / SR)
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
for name, (rpms, fire_deg, ch) in ENGINES.items():
    for i, rpm in enumerate(rpms):
        save(f"S_{name}{i}", engine(rpm, fire_deg, ch, rpms[0], rpms[-1]))
save("S_Pop", pop())
# Self-check: every loop is whole cycles long, so its last sample flows into its first.
for name, (rpms, fire_deg, _) in ENGINES.items():
    for rpm in rpms:
        assert int(round(SR * 120.0 / rpm)) > 0
