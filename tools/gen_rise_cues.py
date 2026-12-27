#!/usr/bin/env python3
"""Six World 1 bosses rise at twice their battle size in their introductions (cowir-cutscenes 39211); each comes up to a sound of its own.

    python3 tools/gen_rise_cues.py <cue_key> <out.ogg>
    python3 tools/gen_rise_cues.py --all assets/audio/sfx
    python3 tools/gen_rise_cues.py --list

The figure takes 1.2 s to come up and the next line starts then, so every cue peaks at about 1.0 to 1.2 s and its tail lies
under the words. Only Pyrroth had cues of his own, and those come after his first line. numpy synthesis at 44.1 kHz mono,
deterministic seeds; it reads no master and rewrites none.
"""
import math
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_sequence_beats import SR, N, at, env, hp, lp, mix, sweep, t  # noqa: E402
from repo_scratch import scratch_file  # noqa: E402


def _crackle(rng, d, rate, lo, hi, decay):
    """Random short cracks, `rate` a second, thinning out by `decay` (negative: thickening)."""
    out = np.zeros(N(d))
    x = 0.0
    while x < d - .1:
        n = N(rng.uniform(.012, .07))
        c = hp(lp(rng.standard_normal(n), hi), lo) * env(n, .001, rng.uniform(30, 70)) * rng.uniform(.35, 1.0) * math.exp(-decay * x)
        i = N(x)
        out[i:i + n] += c[:len(out) - i]
        x += rng.exponential(1.0 / rate)
    return out


def _swell(n, peak):
    """0 to 1 at `peak` (share of the length), then away."""
    k = int(n * peak)
    return np.concatenate([np.linspace(0, 1, k) ** 2, np.linspace(1, 0, n - k) ** 1.4])


def _grit(x, drive):
    """Saturation: overtones, so a low sound still speaks on a TV or laptop speaker that has no bass."""
    x = x / float(np.max(np.abs(x)))
    return np.tanh(drive * x) / math.tanh(drive)


def pyrroth_rise(rng):
    d = 2.2
    n = N(d)
    ## Lava heaving up: a floor rumble, fat bubbles bursting closer together, then the surge as he clears the pool.
    floor = mix(.7 * lp(rng.standard_normal(n), 170), 1.1 * hp(lp(rng.standard_normal(n), 900), 220)) * _swell(n, .5)
    out = mix(floor, .6 * sweep(38, 66, d) * _swell(n, .5))
    for x, g in ((.15, .4), (.42, .5), (.63, .6), (.8, .75), (.93, .85)):
        out = mix(out, at(g * sweep(rng.uniform(95, 130), rng.uniform(210, 290), .11) * env(N(.11), .01, 16), x))
    m = N(1.0)
    out = 1.3 * _grit(out, 2.0)
    return mix(out, at(1.3 * hp(lp(rng.standard_normal(m), 2600), 160) * env(m, .05, 4.5), 1.04))[:n]


def glacius_rise(rng):
    d = 2.3
    n = N(d)
    ## Ice under strain: a groan sliding down while cracks run through it, then the wall gives.
    groan = 1.1 * _grit(sweep(236, 118, d) + .8 * sweep(357, 181, d) + .5 * sweep(120, 62, d), 2.2) * _swell(n, .46) * (1 + .35 * np.sin(2 * np.pi * 7.3 * np.arange(n) / SR))
    cracks = 1.5 * _crackle(rng, 1.15, 11, 900, 6000, -.6)
    m = N(.9)
    give = mix(1.0 * lp(rng.standard_normal(m), 700) * env(m, .004, 5), 1.7 * hp(lp(rng.standard_normal(m), 5200), 900) * env(m, .002, 8))
    return _grit(mix(groan, cracks, at(give, 1.08), at(.8 * _crackle(rng, .9, 14, 2500, 8000, 3.0), 1.18))[:n], 2.4)


def voltharion_rise(rng):
    d = 2.1
    m = N(1.02)
    ## Static climbing: a buzz that rises and thickens, sparks over it, a held breath, then the clap and its roll.
    buzz = .8 * np.sign(sweep(48, 190, 1.02)) * np.linspace(.05, 1, m) ** 2
    buzz = lp(hp(buzz, 120), np.linspace(700, 3800, m))
    buzz[-N(.02):] *= np.linspace(1, 0, N(.02))
    sparks = 1.1 * _crackle(rng, 1.02, 22, 2200, 9000, -.9)
    c = N(1.0)
    roll = 1 + .5 * np.sin(2 * np.pi * 9 * np.arange(c) / SR)
    clap = mix(2.0 * hp(lp(rng.standard_normal(c), 7000), 200) * env(c, .001, 16), 1.6 * lp(rng.standard_normal(c), 240) * env(c, .01, 4) * roll)
    return _grit(mix(buzz, sparks, at(1.2 * clap, 1.08))[:N(d)], 2.6)


def umbraxis_rise(rng):
    d = 2.4
    n = N(d)
    ## Almost no attack: two low tones leaning on each other, a dark breath, and it closes instead of hitting.
    low = (.7 * sweep(41, 58, d) + sweep(103, 146, d) + .8 * sweep(109, 139, d) + .6 * sweep(206, 277, d)) * _swell(n, .5)
    breath = .7 * lp(rng.standard_normal(n), np.concatenate([np.linspace(180, 1000, n // 2), np.linspace(1000, 200, n - n // 2)])) * _swell(n, .48)
    whisper = .5 * hp(lp(rng.standard_normal(n), 1300), 380) * _swell(n, .47) ** 1.5
    return mix(_grit(hp(low, 30), 4.0) * _swell(n, .5) ** .5, breath, whisper)


def cartographer_rise(rng):
    d = 2.0
    n = N(d)
    ## Dry paper lifting, sheet over sheet, in cold air.
    air = .5 * hp(lp(rng.standard_normal(n), 1500), 350) * _swell(n, .52)
    sheets = np.zeros(n)
    for x, g in ((.12, .5), (.36, .6), (.56, .75), (.72, .85), (.86, 1.0), (1.0, 1.0), (1.3, .5)):
        m = N(rng.uniform(.14, .26))
        s = hp(lp(rng.standard_normal(m), 7800), 1700) * np.sin(np.pi * np.linspace(0, 1, m)) ** .7
        s *= 1 + .8 * np.sin(2 * np.pi * rng.uniform(38, 62) * np.arange(m) / SR)
        i = N(x)
        sheets[i:i + m] += (g * s)[:n - i]
    return mix(air, .8 * sheets, .35 * sweep(210, 160, d) * _swell(n, .52))


def rat_king_rise(rng):
    d = 1.8
    ## Rubble shoved aside in three heaves, the last the biggest, claws catching stone between them.
    out = np.zeros(N(d))
    for x, g in ((.0, .6), (.46, .85), (1.0, 1.25)):
        m = N(.6)
        out = mix(out, at(g * mix(1.3 * lp(rng.standard_normal(m), 520) * env(m, .012, 5), .9 * _crackle(rng, .6, 34, 500, 3200, 1.0)), x))
    for x in (.32, .38, .82, .87, .92):
        m = N(.05)
        out = mix(out, at(.7 * hp(lp(rng.standard_normal(m), 6000), 2200) * env(m, .002, 45), x))
    return _grit(out[:N(d)], 2.6)


## key -> (function, seed, active-RMS target in dB). They sit with pyrroth_roar (-17.9 LUFS) and boss_intro_stinger (-18.1).
CUES = {
    "pyrroth_rise": (pyrroth_rise, 311, -16.0),
    "glacius_rise": (glacius_rise, 313, -18.0),
    "voltharion_rise": (voltharion_rise, 317, -19.0),
    "umbraxis_rise": (umbraxis_rise, 331, -16.5),
    "cartographer_rise": (cartographer_rise, 337, -20.0),
    "rat_king_rise": (rat_king_rise, 347, -16.5),
}


def render(key):
    fn, seed, target = CUES[key]
    y = fn(np.random.default_rng(seed)).astype(float)
    fade = N(.02)
    y[-fade:] *= np.linspace(1, 0, fade)
    act = y[np.abs(y) > np.max(np.abs(y)) * 10 ** (-40 / 20)]
    y *= 10 ** ((target - 20 * math.log10(math.sqrt(float(np.mean(act ** 2))))) / 20)
    y *= min(1.0, 10 ** (-1 / 20) / float(np.max(np.abs(y))))
    return y


def write(key, out):
    y = render(key)
    with scratch_file("cue.wav") as wav:
        with wave.open(str(wav), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes((np.clip(y, -1, 1) * 32767).astype("<i2").tobytes())
        Path(out).parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(wav), "-c:a", "libvorbis", "-q:a", "5", str(out)], check=True)
    print("wrote %s (%.2fs)" % (out, len(y) / SR))


def main(argv):
    if argv[:1] == ["--list"]:
        print("\n".join(sorted(CUES)))
        return 0
    if len(argv) == 2 and argv[0] == "--all":
        for key in sorted(CUES):
            write(key, Path(argv[1]) / (key + ".ogg"))
        return 0
    if len(argv) == 2 and argv[0] in CUES:
        write(argv[0], argv[1])
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
