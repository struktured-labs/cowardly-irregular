#!/usr/bin/env python3
"""The Fire cave's brazier cues (cowir-sfx, on overworld's DungeonFire): taking the flame, lighting a cold bowl, losing it.

    python3 tools/gen_brazier_cues.py <cue_key> <out.ogg>
    python3 tools/gen_brazier_cues.py --all assets/audio/sfx
    python3 tools/gen_brazier_cues.py --list

DungeonFire.use_brazier borrowed pickup_small (a small key off the floor) for taking flame and passage_grind (a stone
passage) for lighting a brazier, and the carried flame died in silence. brazier_take_flame is a soft catch: a breath of
fire fluttering onto the brand. brazier_light is the payoff: the bowl whoomphs alight, settles into a flutter, and the
lava beside it hisses as it dulls to crust. flame_gutter is the loss: the flutter slows, drops and ends in a puff, so a
player who ran out of time HEARS that the flame is gone and must be fetched again (a lit brazier and its crust stay). numpy synthesis at 44.1 kHz mono, deterministic seeds; it
reads no master and rewrites none.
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


def _flutter(n, f0, f1, depth):
    """A flame's amplitude flutter, its rate gliding from f0 to f1 Hz."""
    rate = np.linspace(f0, f1, n)
    return 1.0 - depth * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(rate) / SR))


def brazier_take_flame(rng):
    d = .5
    n = N(d)
    ## The catch: a quick breath of fire, its band opening as it takes, then a short flutter on the brand.
    catch = hp(lp(rng.standard_normal(n), np.linspace(700, 3200, n)), 250) * env(n, .03, 7) * _flutter(n, 22, 14, .55)
    body = .5 * sweep(180, 240, d) * env(n, .02, 11)
    return mix(catch, body)


def brazier_light(rng):
    d = 1.3
    n = N(d)
    ## The whoomph: air pulled into the bowl and lit, on a low thump.
    whoomph = mix(1.6 * lp(rng.standard_normal(N(.35)), 900) * env(N(.35), .012, 9),
                  1.0 * sweep(95, 48, .35) * env(N(.35), .004, 8))
    ## The bowl burning: a mid roar that settles into a steady flutter.
    burn = .8 * hp(lp(rng.standard_normal(n), 2400), 300) * env(n, .08, 1.6) * _flutter(n, 17, 11, .5)
    ## The lava answering: a high hiss that swells and dies as the crust forms.
    m = N(.8)
    hiss = .35 * hp(lp(rng.standard_normal(m), 7500), 3200) * np.sin(np.pi * np.linspace(0, 1, m)) ** 1.5
    return mix(whoomph, burn, at(hiss, .4))


def flame_gutter(rng):
    d = .45
    n = N(d)
    ## The flutter slows and thins as the flame starves.
    dying = hp(lp(rng.standard_normal(n), np.linspace(2600, 600, n)), 250) * np.linspace(1, .15, n) ** 1.3 * _flutter(n, 16, 5, .8)
    ## The last puff: a tiny dull breath where the flame was.
    puff = .7 * lp(rng.standard_normal(N(.09)), 500) * env(N(.09), .01, 30)
    return mix(dying, at(puff, .34))


## key -> (function, seed, active-RMS target in dB). The family they sit in: passage_grind and door_open measure -20.5 mean.
CUES = {
    "brazier_take_flame": (brazier_take_flame, 211, -21.0),
    "brazier_light": (brazier_light, 223, -19.0),
    "flame_gutter": (flame_gutter, 227, -23.0),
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
