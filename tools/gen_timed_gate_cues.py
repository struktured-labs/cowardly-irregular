#!/usr/bin/env python3
"""The timed gate's clock (cowir-sfx, DungeonMechanics): a tick for each second it has left, and the slam when it shuts.

    python3 tools/gen_timed_gate_cues.py <cue_key> <out.ogg>
    python3 tools/gen_timed_gate_cues.py --all assets/audio/sfx
    python3 tools/gen_timed_gate_cues.py --list

A timed plate opens its fire gate for TIMED_PLATE_SECONDS and the only clock was a 28 px bar over the gate, which is
off-screen for most of the run to it; the gate then closed in silence. timed_gate_tick is one dry iron ratchet tooth,
short enough to repeat every second without smearing. timed_gate_shut is the gate dropping: a rattle of chain, then
iron meeting stone. numpy synthesis at 44.1 kHz mono, deterministic seeds; it reads no master and rewrites none.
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


def timed_gate_tick(rng):
    ## One ratchet tooth: a hard iron click with a short woody knock under it.
    click = hp(rng.standard_normal(N(.02)), 2200) * env(N(.02), .0004, 45)
    ring = .5 * bell(1900, .09, 40.0, ((1, 1), (2.31, .4)))
    knock = .8 * sweep(260, 170, .06) * env(N(.06), .001, 22)
    return mix(click, ring, knock)


def timed_gate_shut(rng):
    ## The chain running out: a fast rattle of links, speeding up as the gate falls.
    n = N(.22)
    rate = np.linspace(28, 70, n)
    links = (np.sin(2 * np.pi * np.cumsum(rate) / SR) > .55).astype(float)
    rattle = .5 * hp(lp(rng.standard_normal(n), 5000), 1200) * links * np.linspace(.5, 1, n)
    ## Iron on stone: a hard clang over a low thud, and a short settle.
    clang = .9 * bell(520, .4, 9.0, ((1, 1), (2.13, .6), (3.4, .35), (5.2, .2)))
    thud = mix(1.5 * sweep(120, 45, .25) * env(N(.25), .002, 8), .7 * lp(rng.standard_normal(N(.2)), 500) * env(N(.2), .002, 12))
    return mix(rattle, at(mix(clang, thud), .2))


## key -> (function, seed, active-RMS target in dB). plate_engage, the cue that starts this clock, is the family.
CUES = {
    "timed_gate_tick": (timed_gate_tick, 401, -22.0),
    "timed_gate_shut": (timed_gate_shut, 409, -18.0),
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
