#!/usr/bin/env python3
"""The Big Key and the great door (cowir-sfx, on overworld's DungeonMechanics): a key worth finding, a door worth it.

    python3 tools/gen_great_door_cues.py <cue_key> <out.ogg>
    python3 tools/gen_great_door_cues.py --all assets/audio/sfx
    python3 tools/gen_great_door_cues.py --list

DungeonMechanics played pickup_small (0.14 s, a small key off the floor) for "Found the Big Key!" and door_open (a
wooden dungeon door) for the great door it opens, so the cave's one kept key and its one great lock sounded like every
other key and door. big_key_obtain is three bright iron pings over a low bell: heavier and four times longer than the
small key, still shorter than a chest. great_door_open is weight: the lock clunks, the bolt draws, and the leaves groan
apart on a low rumble that ends in a boom. numpy synthesis at 44.1 kHz mono, deterministic seeds; it reads no master
and rewrites none.
"""
import math
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_sequence_beats import SR, N, at, bell, env, hp, lp, mix, sweep, t  # noqa: E402
from repo_scratch import scratch_file  # noqa: E402


def big_key_obtain(rng):
    ## Three iron pings, rising, each a struck bar with inharmonic partials; a low bell under them is the key's weight.
    pings = [at(.8 * bell(f, .35, 14.0, ((1, 1), (2.41, .5), (4.07, .3))), t0)
             for f, t0 in ((1480, 0.0), (1760, .09), (2217, .18))]
    weight = .7 * bell(330, .8, 5.0, ((1, 1), (2.0, .35), (3.01, .15)))
    tick = .3 * hp(rng.standard_normal(N(.012)), 3000) * env(N(.012), .0005, 60)
    return mix(weight, tick, *pings)


def great_door_open(rng):
    d = 1.7
    ## The lock: one heavy clunk.
    clunk = mix(1.4 * sweep(110, 55, .14) * env(N(.14), .002, 9), .6 * hp(rng.standard_normal(N(.03)), 1500) * env(N(.03), .0005, 50))
    ## The bolt drawing: a ratcheted iron scrape.
    m = N(.32)
    ratchet = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 38 * t(.32)))
    bolt = .5 * hp(lp(rng.standard_normal(m), 1800), 500) * ratchet * np.linspace(.6, 1, m)
    ## The leaves parting: a slow groan with a wobble, over stone rumbling in its track.
    g = N(1.0)
    tt = t(1.0)
    f = 62 * (46 / 62) ** tt * (1 + .04 * np.sin(2 * np.pi * 5.5 * tt))
    ph = 2 * np.pi * np.cumsum(f) / SR
    groan = lp(sum(np.sin(k * ph) / k for k in range(1, 12)), 700) * np.sin(np.pi * np.linspace(0, 1, g)) ** .6
    rumble = 1.2 * lp(rng.standard_normal(g), 180) * np.linspace(.4, 1, g)
    ## And it stops: the leaves meet the wall.
    boom = mix(1.6 * sweep(70, 32, .32) * env(N(.32), .003, 7), .8 * lp(rng.standard_normal(N(.32)), 400) * env(N(.32), .003, 10))
    y = mix(clunk, at(bolt, .16), at(mix(.8 * groan, rumble), .45), at(boom, 1.38))
    return y[:N(d)]


## key -> (function, seed, active-RMS target in dB). door_open and passage_grind measure -20.5 mean; pickup_small -16.6.
CUES = {
    "big_key_obtain": (big_key_obtain, 307, -18.0),
    "great_door_open": (great_door_open, 311, -18.5),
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
