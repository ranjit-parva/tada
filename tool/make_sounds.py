#!/usr/bin/env python3
"""Render Tada's celebration sounds: short, soft, original WAVs from small synth recipes.

    python3 tool/make_sounds.py               # render every sound into assets/sounds/
    python3 tool/make_sounds.py --only pop    # render one (repeat --only for more)
    python3 tool/make_sounds.py --check       # read the WAVs back, check them against the recipes

Every file is 44.1 kHz mono 16-bit PCM: the voices are summed, faded in and out over 2 ms,
the tail is trimmed once it stays below -60 dBFS, and the peak is normalised to the recipe's
`peak_db` (default -12 dBFS). Renders are deterministic: noise comes from a generator seeded
by the sound's name, so a recipe gives the same bytes on every run and git only shows a diff
when a recipe changes.

Add a sound: add a recipe to SOUNDS below (a dict with a list of voices; the keys are listed
under "Recipe keys"), run this script, and play the new file from the engine in lib/fun/.
Nothing to declare: pubspec.yaml lists the whole assets/sounds/ folder as an asset.
Python 3 standard library only. It never plays anything; listen in the app.
"""

import argparse
import math
import random
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 44100
OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "sounds"

# Recipe keys
#
# A sound:  voices (list), peak_db (default -12), max_ms (a hard cap: it warns if it has to
#           cut), filters (applied to the mix, same form as a voice's).
# A voice:  wave       "sine" | "triangle" | "square" | "saw" | "noise"
#           freq       Hz (440) or a note name ("C6", "F#5", "Bb4"); unused for noise
#           ratio      multiplies freq, for partials (2.01: a slightly sharp octave)
#           freq_to    glide exponentially to this pitch over glide_ms, then stay there
#           glide      [(to, ms), ...]: several glides one after another (instead of freq_to)
#           vibrato    (rate Hz, depth Hz)
#           gain       linear, relative to the other voices (the file is normalised after)
#           start_ms   when the voice starts in the file (arpeggios, layers)
#           attack_ms  raised-cosine rise (default 2)
#           hold_ms    time at full level after the attack (default 0)
#           decay_ms   exponential fall to -60 dB (default 300)
#           dur_ms     gate: the voice stops after this many ms, with a 1 ms release
#           filters    [{"type": "lowpass" | "highpass", "freq": Hz},   one-pole, 6 dB/octave
#                       {"type": "bandpass", "freq": Hz, "q": Q}]       RBJ biquad, 0 dB peak


def pling(note, at=0, gain=1.0, decay=420, attack=3, hold=0):
    """The glassy pling: a sine, a slightly sharp octave and a soft triangle twelfth.

    The upper partials die away faster than the fundamental, as on a struck glass.
    """
    common = {"freq": note, "start_ms": at, "attack_ms": attack, "hold_ms": hold}
    return [
        {**common, "wave": "sine", "gain": 0.60 * gain, "decay_ms": decay},
        {**common, "wave": "sine", "ratio": 2.01, "gain": 0.18 * gain, "decay_ms": decay * 0.6},
        {**common, "wave": "triangle", "ratio": 3.0, "gain": 0.06 * gain, "decay_ms": decay * 0.4},
    ]


def shimmer(notes, at=0, gain=0.08, attack=80, decay=1200):
    """High sines with a gentle 6 Hz vibrato: a sparkle that hangs in the air."""
    return [
        {"wave": "sine", "freq": n, "start_ms": at, "gain": gain, "attack_ms": attack,
         "decay_ms": decay, "vibrato": (6, 8)}
        for n in notes
    ]


# The reward chime and the combo steps: the pling up a major pentatonic. The top steps are a
# touch shorter and quieter, so a long combo climbs without getting shrill.
CHIME_NOTES = ["C6", "D6", "E6", "G6", "A6", "C7", "D7", "E7"]

SOUNDS = {
    # Finger down on the check: a tiny, dry tick.
    "tick": {
        "peak_db": -20,
        "max_ms": 40,
        "voices": [
            {"wave": "noise", "attack_ms": 1, "decay_ms": 15, "dur_ms": 6,
             "filters": [{"type": "bandpass", "freq": 2500, "q": 1.0}]},
            {"wave": "sine", "freq": 2400, "gain": 0.35, "attack_ms": 1, "decay_ms": 15},
        ],
    },
    # The check lands: a soft bubbly pop that bends up and settles, with a tiny click.
    "pop": {
        "peak_db": -16,
        "max_ms": 180,
        "voices": [
            {"wave": "sine", "freq": 420, "glide": [(980, 50), (760, 60)],
             "attack_ms": 2, "decay_ms": 120},
            {"wave": "noise", "gain": 0.2, "attack_ms": 0.5, "decay_ms": 10, "dur_ms": 10,
             "filters": [{"type": "highpass", "freq": 1500}]},
        ],
    },
    **{
        f"chime_{step + 1}": {
            "peak_db": -12 - 0.37 * max(0, step - 1),
            "max_ms": 700,
            "filters": [{"type": "lowpass", "freq": 6000}],
            "voices": pling(note, decay=420 - 14 * step),
        }
        for step, note in enumerate(CHIME_NOTES)
    },
    # Untick: the pling stepping down a fourth, quiet.
    "undo": {
        "peak_db": -18,
        "max_ms": 300,
        "filters": [{"type": "lowpass", "freq": 6000}],
        "voices": pling("G5", gain=0.3, decay=200) + pling("D5", at=40, gain=0.3, decay=200),
    },
    # The day's first tick lights the streak: a warm upward swoop.
    "streak": {
        "peak_db": -18,
        "max_ms": 450,
        "voices": [
            {"wave": "sine", "freq": 220, "freq_to": 440, "glide_ms": 120,
             "attack_ms": 12, "hold_ms": 40, "decay_ms": 300},
            {"wave": "sine", "freq": 440, "freq_to": 880, "glide_ms": 120, "gain": 0.25,
             "attack_ms": 12, "hold_ms": 40, "decay_ms": 220},
        ],
    },
    # The rare jackpot: a rising arpeggio over a shimmer that lingers.
    "jackpot": {
        "peak_db": -12,
        "max_ms": 1800,
        "filters": [{"type": "lowpass", "freq": 7000}],
        "voices": pling("C6", 0) + pling("E6", 60) + pling("G6", 120) + pling("C7", 180)
        + pling("E7", 240, decay=900) + shimmer(["C7", "G7"], at=60, gain=0.1, decay=1500),
    },
    # A list cleared: "ta-ta-ta-daaa", three dyads up to a held major chord.
    "cleared": {
        "peak_db": -12,
        "max_ms": 1800,
        "filters": [{"type": "lowpass", "freq": 6500}],
        "voices": pling("C5", 0, decay=320) + pling("G5", 0, decay=320)
        + pling("E5", 140, decay=320) + pling("C6", 140, decay=320)
        + pling("G5", 280, decay=320) + pling("E6", 280, decay=320)
        + pling("C6", 420, hold=120, decay=900) + pling("G6", 420, hold=120, decay=900)
        + pling("C7", 420, gain=0.8, hold=120, decay=900)
        + shimmer(["C7", "G7"], at=420, gain=0.05, decay=900),
    },
}

# The engine ----------------------------------------------------------------------------------

NOTE_OFFSETS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
LN_1000 = math.log(1000.0)  # an exponential decay reaches -60 dB after decay_ms
SILENCE = 10 ** (-60 / 20)  # -60 dBFS
FADE_MS = 2.0
FILTER_TAIL_MS = 30.0  # rendered after a filtered voice ends, so the filter can ring out


def note_hz(value):
    """440 -> 440.0; "A4" -> 440.0; "C6" -> 1046.5; "F#5", "Bb4" work too."""
    if isinstance(value, (int, float)):
        return float(value)
    name = value.strip()
    semitone = NOTE_OFFSETS[name[0].upper()]
    rest = name[1:]
    if rest[:1] == "#":
        semitone, rest = semitone + 1, rest[1:]
    elif rest[:1] == "b":
        semitone, rest = semitone - 1, rest[1:]
    midi = 12 * (int(rest) + 1) + semitone
    return 440.0 * 2 ** ((midi - 69) / 12)


def poly_blep(phase, step):
    """Smooths the jump of a saw or square at phase 0, against aliasing."""
    if phase < step:
        t = phase / step
        return t + t - t * t - 1.0
    if phase > 1.0 - step:
        t = (phase - 1.0) / step
        return t * t + t + t + 1.0
    return 0.0


def oscillate(kind, phase, step, rng):
    if kind == "sine":
        return math.sin(2 * math.pi * phase)
    if kind == "triangle":
        return 1.0 - 4.0 * abs(((phase + 0.25) % 1.0) - 0.5)
    if kind == "saw":
        return 2.0 * phase - 1.0 - poly_blep(phase, step)
    if kind == "square":
        value = 1.0 if phase < 0.5 else -1.0
        return value + poly_blep(phase, step) - poly_blep((phase + 0.5) % 1.0, step)
    if kind == "noise":
        return rng.uniform(-1.0, 1.0)
    raise ValueError(f"unknown wave {kind!r}")


def pitch_track(voice):
    """The voice's glide segments as (start s, end s, from Hz, to Hz), and its base pitch."""
    if voice["wave"] == "noise":
        return 0.0, []
    base = note_hz(voice["freq"]) * voice.get("ratio", 1.0)
    glides = list(voice.get("glide", []))
    if "freq_to" in voice:
        glides.insert(0, (voice["freq_to"], voice.get("glide_ms", 100)))
    segments, start, current = [], 0.0, base
    for target, ms in glides:
        target_hz = note_hz(target) * voice.get("ratio", 1.0)
        segments.append((start, start + ms / 1000, current, target_hz))
        start, current = start + ms / 1000, target_hz
    return base, segments


def frequency_at(t, base, segments):
    freq = base
    for start, end, f0, f1 in segments:
        if t < start:
            break
        if t < end:
            return f0 * (f1 / f0) ** ((t - start) / (end - start))
        freq = f1
    return freq


def apply_filters(samples, filters):
    for spec in filters:
        kind, cutoff = spec["type"], spec["freq"]
        if kind in ("lowpass", "highpass"):
            a = 1.0 - math.exp(-2 * math.pi * cutoff / SAMPLE_RATE)
            low = 0.0
            for i, x in enumerate(samples):
                low += a * (x - low)
                samples[i] = low if kind == "lowpass" else x - low
        elif kind == "bandpass":
            w0 = 2 * math.pi * cutoff / SAMPLE_RATE
            alpha = math.sin(w0) / (2 * spec.get("q", 1.0))
            a0 = 1 + alpha
            b0, b2 = alpha / a0, -alpha / a0
            a1, a2 = -2 * math.cos(w0) / a0, (1 - alpha) / a0
            x1 = x2 = y1 = y2 = 0.0
            for i, x in enumerate(samples):
                y = b0 * x + b2 * x2 - a1 * y1 - a2 * y2
                x2, x1, y2, y1 = x1, x, y1, y
                samples[i] = y
        else:
            raise ValueError(f"unknown filter {kind!r}")


def render_voice(voice, rng):
    attack = voice.get("attack_ms", 2) / 1000
    hold = voice.get("hold_ms", 0) / 1000
    decay = voice.get("decay_ms", 300) / 1000
    length = attack + hold + decay
    gate = voice.get("dur_ms")
    gate = gate / 1000 if gate is not None else None
    release = 0.001
    if gate is not None:
        length = min(length, gate + release)
    filters = voice.get("filters", [])
    total = int(round((length + (FILTER_TAIL_MS / 1000 if filters else 0)) * SAMPLE_RATE))
    base, segments = pitch_track(voice)
    vib_rate, vib_depth = voice.get("vibrato", (0.0, 0.0))
    gain = voice.get("gain", 1.0)
    kind = voice["wave"]

    out = [0.0] * total
    phase = 0.0
    for i in range(total):
        t = i / SAMPLE_RATE
        if t >= length:
            break  # silence; the filters ring out over the zeros below
        if t < attack:
            env = 0.5 - 0.5 * math.cos(math.pi * t / attack)
        elif t < attack + hold:
            env = 1.0
        else:
            env = math.exp(-(t - attack - hold) * LN_1000 / decay)
        if gate is not None and t > gate:
            env *= max(0.0, 1.0 - (t - gate) / release)
        freq = frequency_at(t, base, segments)
        if vib_depth:
            freq += vib_depth * math.sin(2 * math.pi * vib_rate * t)
        step = freq / SAMPLE_RATE
        out[i] = oscillate(kind, phase, step, rng) * env * gain
        phase = (phase + step) % 1.0
    apply_filters(out, filters)
    return out


def render(name, recipe):
    """The finished samples of one sound, as floats in -1..1, and whether max_ms cut it."""
    voices = []
    for index, voice in enumerate(recipe["voices"]):
        rng = random.Random(f"{name}/{index}")  # str seeds are stable across runs
        offset = int(round(voice.get("start_ms", 0) * SAMPLE_RATE / 1000))
        voices.append((offset, render_voice(voice, rng)))
    mix = [0.0] * max(offset + len(samples) for offset, samples in voices)
    for offset, samples in voices:
        for i, x in enumerate(samples):
            mix[offset + i] += x
    apply_filters(mix, recipe.get("filters", []))

    fade = int(FADE_MS * SAMPLE_RATE / 1000)
    for i in range(min(fade, len(mix))):
        mix[i] *= 0.5 - 0.5 * math.cos(math.pi * i / fade)

    peak = max(abs(x) for x in mix)
    scale = 10 ** (recipe.get("peak_db", -12) / 20) / peak
    last = max(i for i, x in enumerate(mix) if abs(x) * scale >= SILENCE)
    mix = mix[: last + 1]

    capped = False
    max_ms = recipe.get("max_ms")
    if max_ms is not None and len(mix) > max_ms * SAMPLE_RATE / 1000:
        capped = True
        mix = mix[: int(max_ms * SAMPLE_RATE / 1000)]
        fade = int(20 * SAMPLE_RATE / 1000)  # a longer fade where the cap cuts a live tail
    for k in range(min(fade, len(mix))):
        mix[len(mix) - 1 - k] *= 0.5 - 0.5 * math.cos(math.pi * k / fade)

    peak = max(abs(x) for x in mix)  # unchanged by the fades unless the sound is tiny
    scale = 10 ** (recipe.get("peak_db", -12) / 20) / peak
    return [x * scale for x in mix], capped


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


def print_row(name, s, note=""):
    print(f"{name + '.wav':<14} {s['ms']:>7.0f} {s['peak']:>9.1f} {s['rms']:>8.1f} "
          f"{s['kb']:>7.1f}  {note}".rstrip())


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--only", action="append", metavar="NAME",
                        help="render only this sound (e.g. pop or chime_3); repeatable")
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
    problems, total_kb = 0, 0.0
    for name in names:
        recipe, path = SOUNDS[name], args.out / f"{name}.wav"
        note = ""
        if args.check:
            samples = read_wav(path)
            s = stats(path, samples)
            target, max_ms = recipe.get("peak_db", -12), recipe.get("max_ms")
            if abs(s["peak"] - target) > 0.2:
                note, problems = f"peak off target {target:.1f}", problems + 1
            if max_ms is not None and s["ms"] > max_ms:
                note, problems = f"longer than {max_ms} ms", problems + 1
        else:
            samples, capped = render(name, recipe)
            write_wav(path, samples)
            s = stats(path, samples)
            if capped:
                note = f"cut at max_ms {recipe['max_ms']}: shorten its decay"
        total_kb += s["kb"]
        print_row(name, s, note)
    print(f"{'total':<14} {'':>7} {'':>9} {'':>8} {total_kb:>7.1f}")
    if problems:
        raise SystemExit(f"{problems} problem(s)")


if __name__ == "__main__":
    main()
