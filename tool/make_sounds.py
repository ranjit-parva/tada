#!/usr/bin/env python3
"""Render Tada's celebration sounds (look B, Pop) from the design prototype's WebAudio recipes.

    python3 tool/make_sounds.py                 # render every sound into assets/sounds/
    python3 tool/make_sounds.py --only squish   # render one (repeat --only for more)
    python3 tool/make_sounds.py --check         # read the WAVs back and check them

The engine mirrors `voice()` and `noise()` in design/prototype.html, so the app sounds like
the prototype: an oscillator (sine, triangle, square, sawtooth) whose pitch can ramp
exponentially (f -> f2 -> f3) or linearly (`sweep`), with an optional vibrato and lowpass,
under a gain that rises linearly from 0.0001 to g over `att` ms, holds, then falls
exponentially to 0.0001 over `dec` ms; and filtered white noise that starts at g and falls
the same way. Everything goes through the prototype's master gain of 0.55 and keeps the
prototype's relative loudness: a file is only scaled down if its peak would pass -12 dBFS,
never up. Then a 2 ms fade in, the tail trimmed once it stays below -60 dBFS, a 2 ms fade
out. Every file is 44.1 kHz mono 16-bit PCM. Renders are deterministic (noise and random
pitches come from generators seeded by name), so git only shows a diff when a recipe changes.

Add a sound: add a recipe to SOUNDS below (the keys are listed under "Recipe keys"), run
this script, and play the new file from the engine in lib/fun/ (a `FunSound` named like the
file). Nothing to declare: pubspec.yaml lists the whole assets/sounds/ folder as an asset.
Python 3 standard library only. It never plays anything; listen in the app.
"""

import argparse
import cmath
import math
import random
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 44100
OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "sounds"
MASTER = 0.55  # the prototype's master gain

# Recipe keys (the prototype's names, times in ms)
#
# A sound:  voices (list), max_ms (a hard cap: --check fails past it).
# A voice:  type   "sine" | "triangle" | "square" | "sawtooth"
#           f      Hz; f2 then f3: exponential ramps over gl then gl2 (default 60 each)
#           sweep  a linear ramp from f to this over gl (instead of f2)
#           g      peak gain; att (default 3), hold (default 0), dec (default 200)
#           lp     lowpass cutoff in Hz (RBJ biquad, Q 0.707)
#           vr, vd vibrato rate and depth in Hz (depth default 8)
#           at     start time in the file
# A noise:  noise True; ft "bandpass" (default) | "highpass" | "lowpass"; f cutoff Hz;
#           q (default 1); g starting gain; dec; at


def mf(midi):
    """A MIDI note's frequency: 69 -> 440 Hz, 84 -> C6."""
    return 440.0 * 2 ** ((midi - 69) / 12)


def pop(r, g, at=0):
    """SND.b.pop: a sine bending up 420 -> 980 Hz and settling at 700, times ratio r."""
    return {"type": "sine", "f": 420 * r, "f2": 980 * r, "f3": 700 * r, "gl": 60, "gl2": 60,
            "g": g, "att": 2, "dec": 140, "at": at}


# The combo steps climb the major scale: 0 2 4 5 7 9 11 12 semitones.
STEP_SEMITONES = [0, 2, 4, 5, 7, 9, 11, 12]


def hit(step):
    """A tick at combo `step`: SND.b.hit (the pop and its click) plus the 1.5x blip that the
    celebration plays 80 ms later."""
    r = 2 ** (STEP_SEMITONES[step - 1] / 12)
    return [
        pop(r, 0.5),
        {"noise": True, "ft": "highpass", "f": 1500, "g": 0.25, "dec": 10},
        pop(r * 1.5, 0.2, at=80),
    ]


_sparkle = random.Random("sparkle")  # str seeds are stable across runs and machines
SPARKLE_HZ = [2000 + _sparkle.random() * 2000 for _ in range(6)]

SOUNDS = {
    # The tick at each combo step (pop_1 is a lone tick).
    **{f"pop_{step}": {"max_ms": 400, "voices": hit(step)} for step in range(1, 9)},
    # Finger down on the check: a soft downward squish.
    "squish": {
        "max_ms": 150,
        "voices": [{"type": "sine", "f": 300, "f2": 180, "gl": 50, "g": 0.12, "dec": 40}],
    },
    # The day's first tick lights the streak: a small high pop.
    "streak": {"max_ms": 250, "voices": [pop(1.3, 0.2)]},
    # Untick (the prototype has none for B): the pop reversed, short and soft.
    "undo": {
        "max_ms": 250,
        "voices": [{"type": "sine", "f": 700, "f2": 420, "gl": 90, "g": 0.18, "att": 2,
                    "dec": 120}],
    },
    # The jackpot's toy piano: C6 E6 G6 C7 E7 G7, 55 ms apart.
    "pinata": {
        "max_ms": 800,
        "voices": [
            voice
            for i, midi in enumerate([84, 88, 91, 96, 100, 103])
            for voice in (
                {"type": "triangle", "f": mf(midi), "g": 0.3, "dec": 300, "at": i * 55},
                {"type": "sine", "f": 2 * mf(midi), "g": 0.1, "dec": 300, "at": i * 55},
            )
        ],
    },
    # The piñata bursts: six tiny high sines.
    "sparkle": {
        "max_ms": 500,
        "voices": [{"type": "sine", "f": hz, "g": 0.06, "att": 3, "dec": 30, "at": i * 70}
                   for i, hz in enumerate(SPARKLE_HZ)],
    },
    # A list cleared, as the balloons launch: the party toot.
    "toot": {
        "max_ms": 450,
        "voices": [{"type": "sawtooth", "f": 520, "sweep": 620, "gl": 300, "g": 0.12,
                    "att": 10, "hold": 260, "dec": 60, "lp": 1800, "vr": 9, "vd": 15}],
    },
}

# The engine ----------------------------------------------------------------------------------

FLOOR = 1e-4  # where the prototype's gain ramps start and end
LIMIT = 10 ** (-12 / 20)  # -12 dBFS: files are scaled down to this if louder, never up
SILENCE = 10 ** (-60 / 20)  # -60 dBFS: the tail is trimmed below this
FADE_MS = 2.0
FILTER_TAIL_MS = 30.0  # rendered after a filtered voice ends, so the filter can ring out


def biquad(samples, kind, freq, q):
    """RBJ cookbook biquad, in place: lowpass, highpass, or bandpass (0 dB peak)."""
    w0 = 2 * math.pi * freq / SAMPLE_RATE
    cos_w0, alpha = math.cos(w0), math.sin(w0) / (2 * q)
    if kind == "lowpass":
        b0, b1, b2 = (1 - cos_w0) / 2, 1 - cos_w0, (1 - cos_w0) / 2
    elif kind == "highpass":
        b0, b1, b2 = (1 + cos_w0) / 2, -(1 + cos_w0), (1 + cos_w0) / 2
    elif kind == "bandpass":
        b0, b1, b2 = alpha, 0.0, -alpha
    else:
        raise ValueError(f"unknown filter {kind!r}")
    a0, a1, a2 = 1 + alpha, -2 * cos_w0, 1 - alpha
    b0, b1, b2, a1, a2 = b0 / a0, b1 / a0, b2 / a0, a1 / a0, a2 / a0
    x1 = x2 = y1 = y2 = 0.0
    for i, x in enumerate(samples):
        y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2, x1, y2, y1 = x1, x, y1, y
        samples[i] = y


def poly_blep(phase, step):
    """Smooths the jump of a saw or square at phase 0, against aliasing."""
    if phase < step:
        t = phase / step
        return t + t - t * t - 1.0
    if phase > 1.0 - step:
        t = (phase - 1.0) / step
        return t * t + t + t + 1.0
    return 0.0


def oscillate(kind, phase, step):
    """One sample of a waveform that, like WebAudio's, starts at 0 going up."""
    if kind == "sine":
        return math.sin(2 * math.pi * phase)
    if kind == "triangle":
        return 1.0 - 4.0 * abs(((phase + 0.25) % 1.0) - 0.5)
    if kind == "sawtooth":
        p = (phase + 0.5) % 1.0
        return 2.0 * p - 1.0 - poly_blep(p, step)
    if kind == "square":
        value = 1.0 if phase < 0.5 else -1.0
        return value + poly_blep(phase, step) - poly_blep((phase + 0.5) % 1.0, step)
    raise ValueError(f"unknown oscillator {kind!r}")


def pitch(voice):
    """The pitch over time, as voice() sets it: f, then ramps to f2 and f3, or a sweep."""
    f, gl = voice["f"], voice.get("gl", 60) / 1000
    segments = []  # (start s, end s, from Hz, to Hz, exponential?)
    if "f2" in voice:
        segments.append((0.0, gl, f, voice["f2"], True))
        if "f3" in voice:
            gl2 = voice.get("gl2", 60) / 1000
            segments.append((gl, gl + gl2, voice["f2"], voice["f3"], True))
    elif "sweep" in voice:
        segments.append((0.0, gl, f, voice["sweep"], False))
    final = segments[-1][3] if segments else f

    def at(t):
        for start, end, f0, f1, exponential in segments:
            if t < end:
                u = (t - start) / (end - start)
                return f0 * (f1 / f0) ** u if exponential else f0 + (f1 - f0) * u
        return final

    return at


def render_oscillator(voice):
    """voice(): oscillator -> gain envelope -> optional lowpass."""
    g = voice["g"]
    attack = voice.get("att", 3) / 1000
    hold = voice.get("hold", 0) / 1000
    decay = voice.get("dec", 200) / 1000
    length = attack + hold + decay
    filtered = "lp" in voice
    total = int(round((length + (FILTER_TAIL_MS / 1000 if filtered else 0)) * SAMPLE_RATE))
    freq_at = pitch(voice)
    vib_rate = voice.get("vr", 0.0)
    vib_depth = voice.get("vd", 8.0) if "vr" in voice else 0.0
    kind = voice["type"]

    out = [0.0] * total
    phase = 0.0
    for i in range(total):
        t = i / SAMPLE_RATE
        if t >= length:
            break  # the filter rings out over the zeros below
        if t < attack:
            env = FLOOR + (g - FLOOR) * t / attack
        elif t < attack + hold:
            env = g
        else:
            env = g * (FLOOR / g) ** ((t - attack - hold) / decay)
        freq = freq_at(t)
        if vib_depth:
            freq += vib_depth * math.sin(2 * math.pi * vib_rate * t)
        step = freq / SAMPLE_RATE
        out[i] = oscillate(kind, phase, step) * env
        phase = (phase + step) % 1.0
    if filtered:
        biquad(out, "lowpass", voice["lp"], 1 / math.sqrt(2))
    return out


def render_noise(voice, rng):
    """noise(): white noise -> filter -> gain falling exponentially from g."""
    g, decay = voice["g"], voice["dec"] / 1000
    total = int(round((decay + 0.02) * SAMPLE_RATE))
    out = [rng.uniform(-1.0, 1.0) for _ in range(total)]
    biquad(out, voice.get("ft", "bandpass"), voice["f"], voice.get("q", 1.0))
    for i in range(total):
        t = i / SAMPLE_RATE
        out[i] *= g * (FLOOR / g) ** (t / decay) if t < decay else FLOOR
    return out


def render(name, recipe):
    """The finished samples of one sound, as floats in -1..1."""
    voices = []
    for index, voice in enumerate(recipe["voices"]):
        rng = random.Random(f"{name}/{index}")
        samples = render_noise(voice, rng) if voice.get("noise") else render_oscillator(voice)
        voices.append((int(round(voice.get("at", 0) * SAMPLE_RATE / 1000)), samples))
    mix = [0.0] * max(offset + len(samples) for offset, samples in voices)
    for offset, samples in voices:
        for i, x in enumerate(samples):
            mix[offset + i] += x * MASTER

    peak = max(abs(x) for x in mix)
    scale = min(1.0, LIMIT / peak)  # down to -12 dBFS if louder; never up
    last = max(i for i, x in enumerate(mix) if abs(x) * scale >= SILENCE)
    mix = [x * scale for x in mix[: last + 1]]
    fade = int(FADE_MS * SAMPLE_RATE / 1000)
    for k in range(min(fade, len(mix))):
        ramp = 0.5 - 0.5 * math.cos(math.pi * k / fade)
        mix[k] *= ramp
        mix[len(mix) - 1 - k] *= ramp
    return mix


def write_wav(path, samples):
    ints = [max(-32768, min(32767, int(round(x * 32767)))) for x in samples]
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(SAMPLE_RATE)
        out.writeframes(struct.pack(f"<{len(ints)}h", *ints))


def read_wav(path):
    """The file's samples as floats, after checking it is 44.1 kHz mono 16-bit."""
    with wave.open(str(path), "rb") as src:
        params = (src.getframerate(), src.getnchannels(), src.getsampwidth())
        if params != (SAMPLE_RATE, 1, 2):
            raise ValueError(f"{path.name}: {params}, want ({SAMPLE_RATE}, 1, 2)")
        frames = src.readframes(src.getnframes())
    return [v / 32768 for v in struct.unpack(f"<{len(frames) // 2}h", frames)]


def stats(path, samples):
    peak = max(abs(x) for x in samples)
    rms = math.sqrt(sum(x * x for x in samples) / len(samples))
    return {
        "ms": len(samples) * 1000 / SAMPLE_RATE,
        "peak": 20 * math.log10(peak),
        "rms": 20 * math.log10(rms),
        "kb": path.stat().st_size / 1024,
    }


def fft(values):
    """Iterative radix-2 FFT; len(values) must be a power of two."""
    n = len(values)
    a = list(values)
    j = 0
    for i in range(1, n):
        bit = n >> 1
        while j & bit:
            j ^= bit
            bit >>= 1
        j |= bit
        if i < j:
            a[i], a[j] = a[j], a[i]
    size = 2
    while size <= n:
        w_step = cmath.exp(-2j * math.pi / size)
        for start in range(0, n, size):
            w = 1.0
            for k in range(size // 2):
                u, v = a[start + k], a[start + k + size // 2] * w
                a[start + k], a[start + k + size // 2] = u + v, u - v
                w *= w_step
        size *= 2
    return a


def strongest_hz(samples, window=4096, pad=16384, floor_hz=150):
    """The loudest frequency in the first `window` samples (Hann window, zero-padded)."""
    chunk = samples[:window]
    hann = [x * (0.5 - 0.5 * math.cos(2 * math.pi * i / (len(chunk) - 1)))
            for i, x in enumerate(chunk)]
    spectrum = fft(hann + [0.0] * (pad - len(hann)))
    low = int(floor_hz * pad / SAMPLE_RATE)
    best = max(range(low, pad // 2), key=lambda b: abs(spectrum[b]))
    return best * SAMPLE_RATE / pad


def print_row(name, s, note=""):
    print(f"{name + '.wav':<14} {s['ms']:>7.0f} {s['peak']:>9.1f} {s['rms']:>8.1f} "
          f"{s['kb']:>7.1f}  {note}".rstrip())


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--only", action="append", metavar="NAME",
                        help="render only this sound (e.g. squish or pop_3); repeatable")
    parser.add_argument("--check", action="store_true",
                        help="render nothing; read the WAVs back and check them")
    parser.add_argument("--out", type=Path, default=OUT_DIR,
                        help=f"output folder (default {OUT_DIR})")
    args = parser.parse_args()

    names = list(SOUNDS)
    if args.only:
        wanted = [n.removesuffix(".wav") for n in args.only]
        unknown = [n for n in wanted if n not in SOUNDS]
        if unknown:
            parser.error(f"unknown sound(s): {', '.join(unknown)}; known: {', '.join(SOUNDS)}")
        names = wanted

    args.out.mkdir(parents=True, exist_ok=True)
    print(f"{'file':<14} {'ms':>7} {'peak dBFS':>9} {'RMS dBFS':>8} {'KB':>7}")
    problems, total_kb, pop_hz = 0, 0.0, []
    for name in names:
        recipe, path = SOUNDS[name], args.out / f"{name}.wav"
        note = ""
        if args.check:
            samples = read_wav(path)
            s = stats(path, samples)
            if s["peak"] > -12 + 0.05:
                note, problems = "peak above -12 dBFS", problems + 1
            if s["ms"] > recipe["max_ms"]:
                note, problems = f"longer than {recipe['max_ms']} ms", problems + 1
            if name.startswith("pop_"):
                hz = strongest_hz(samples)
                pop_hz.append((name, hz))
                note = note or f"strongest {hz:.0f} Hz"
        else:
            samples = render(name, recipe)
            write_wav(path, samples)
            s = stats(path, samples)
        total_kb += s["kb"]
        print_row(name, s, note)
    print(f"{'total':<14} {'':>7} {'':>9} {'':>8} {total_kb:>7.1f}")
    for (name_a, hz_a), (name_b, hz_b) in zip(pop_hz, pop_hz[1:]):
        if hz_b <= hz_a:
            print(f"{name_b} ({hz_b:.0f} Hz) is not above {name_a} ({hz_a:.0f} Hz)")
            problems += 1
    if problems:
        raise SystemExit(f"{problems} problem(s)")


if __name__ == "__main__":
    main()
