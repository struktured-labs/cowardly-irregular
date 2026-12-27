#!/usr/bin/env python3
"""The dragon caves' floor traps (struktured 2026-12-24, cowir-overworld 39267): each rests, warns, then hurts, and can now be heard doing it.

    python3 tools/gen_trap_cues.py <cue_key> <out.ogg>
    python3 tools/gen_trap_cues.py --all assets/audio/sfx
    python3 tools/gen_trap_cues.py --list

The machinery repeats every two or three seconds, so it is short, dry and soft; only trap_hurt is meant to be noticed.
spike_warn fills the 0.45 s warning, vent_hiss covers the vent's 0.6 s warning and builds into its 1.1 s of gas. numpy
synthesis at 44.1 kHz mono, deterministic seeds; it reads no master and rewrites none.
"""
import math
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_sequence_beats import SR, N, at, bell, env, hp, lp, mix, sweep  # noqa: E402
from repo_scratch import scratch_file  # noqa: E402


def spike_warn(rng):
    ## A stone plate gives, then a ratchet climbs three teeth: "something under here is winding up".
    n = N(.09)
    out = mix(np.zeros(N(.42)), .8 * lp(rng.standard_normal(n), 900) * env(n, .002, 7))
    for i, x in enumerate((.12, .22, .32)):
        m = N(.05)
        tooth = mix(.6 * hp(lp(rng.standard_normal(m), 5000), 1400) * env(m, .0008, 11), .5 * bell(1150 * 1.12 ** i, .05, 60))
        out = mix(out, at((.65 + .15 * i) * tooth, x))
    return out[:N(.42)]


def spike_up(rng):
    ## Steel out of stone: a scrape of 50 ms that stops dead with a short, dull ring.
    m = N(.06)
    scrape = hp(lp(rng.standard_normal(m), np.linspace(2500, 7000, m)), 1200) * np.linspace(.3, 1, m)
    k = N(.09)
    stop = mix(1.0 * lp(rng.standard_normal(k), 650) * env(k, .001, 8), .45 * bell(1480, .28, 17, ((1, 1), (1.47, .6), (2.09, .35))))
    return mix(scrape, at(stop, .05))[:N(.34)]


def dart_fire(rng):
    ## A spring lets go in the wall and air tears after it, falling away as the dart leaves.
    k = N(.05)
    snap = mix(.9 * hp(lp(rng.standard_normal(k), 4200), 500) * env(k, .0006, 9), .7 * sweep(420, 150, .05) * env(k, .001, 5))
    m = N(.3)
    whip = 1.1 * hp(lp(rng.standard_normal(m), np.geomspace(6500, 1300, m)), 900) * env(m, .012, 4.5)
    return mix(snap, at(whip, .015))


def trap_hurt(rng):
    ## Two quick stabs and a low thud: hurt by a thing, not struck by a foe (damage_taken is a fight's sound).
    out = np.zeros(N(.45))
    for x, g in ((.0, 1.0), (.055, .75)):
        k = N(.05)
        out = mix(out, at(g * hp(lp(rng.standard_normal(k), 5200), 700) * env(k, .0008, 8), x))
    body = mix(1.0 * sweep(210, 85, .3) * env(N(.3), .003, 6), .5 * sweep(420, 170, .2) * env(N(.2), .003, 7))
    x = mix(out, at(body, .02))
    return np.tanh(1.8 * x / np.max(np.abs(x)))[:N(.45)]


def vent_hiss(rng):
    d = 1.7
    n = N(d)
    ## A spitting leak through the warning, opening into gas at 0.6 s and thinning out by 1.7 s.
    shape = np.interp(np.arange(n) / SR, [0, .08, .5, .66, 1.0, d], [0, .22, .38, 1.0, .75, 0]) ** 1.2
    spit = lp(np.abs(rng.standard_normal(n)), 28)
    spit = spit / np.max(spit)
    leak = np.interp(np.arange(n) / SR, [0, .5, .7, d], [1, .8, .1, 0])
    gas = hp(lp(rng.standard_normal(n), 4600), 1300)
    low = .5 * hp(lp(rng.standard_normal(n), 620), 180)
    return (gas * (1 - leak * .8 * (1 - spit)) + low) * shape


## key -> (function, seed, active-RMS target in dB). damage_taken plays on the same level as trap_hurt; the rest sits under it.
CUES = {
    "spike_warn": (spike_warn, 401, -20.0),
    "spike_up": (spike_up, 409, -18.0),
    "dart_fire": (dart_fire, 419, -18.0),
    "trap_hurt": (trap_hurt, 421, -13.0),
    "vent_hiss": (vent_hiss, 431, -23.0),
}


def render(key):
    fn, seed, target = CUES[key]
    y = np.asarray(fn(np.random.default_rng(seed)), dtype=float)
    fade = N(.012)
    y[-fade:] *= np.linspace(1, 0, fade)
    act = y[np.abs(y) > np.max(np.abs(y)) * 10 ** (-40 / 20)]
    y *= 10 ** ((target - 20 * math.log10(math.sqrt(float(np.mean(act ** 2))))) / 20)
    return y * min(1.0, 10 ** (-1 / 20) / float(np.max(np.abs(y))))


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
    print("wrote %s (%.2fs, peak %.1f dB)" % (out, len(y) / SR, 20 * math.log10(np.max(np.abs(y)))))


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
