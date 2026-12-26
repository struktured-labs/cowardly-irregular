#!/usr/bin/env python3
"""Left/Right flips a one-or-all spell between one target and everyone. Two cues say which way it went.

    python3 tools/gen_aim_cues.py <cue_key> <out.ogg>
    python3 tools/gen_aim_cues.py --all assets/audio/sfx
    python3 tools/gen_aim_cues.py --list
    python3 tools/gen_aim_cues.py --selftest

Both are built from the shipped cursor tick (menu_move.ogg), which struktured ruled stays, so they belong to the same
menu: menu_aim_all is three quick ticks climbing (it spreads out), menu_aim_one is two falling back to the plain tick.
Levelled to menu_move, so the flip is no louder than moving the cursor. Rendered at 44.1 kHz mono.

--selftest checks the shapes on a made-up tick: it opens no file, runs no subprocess and writes nothing.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_bolt_cues import _wav, lufs  # noqa: E402
from gen_sequence_beats import SR, N, at, mix  # noqa: E402
from repo_scratch import scratch_file  # noqa: E402

TICK = Path(__file__).resolve().parent.parent / "assets/audio/sfx/menu_move.ogg"
## key -> [(start in seconds, pitch, gain)]. 1.0 is the plain tick; 1.26 and 1.5 are a major third and a fifth above.
CUES = {
    "menu_aim_all": [(.0, 1.0, .8), (.05, 1.26, .9), (.10, 1.5, 1.0)],
    "menu_aim_one": [(.0, 1.5, .7), (.06, 1.0, 1.0)],
}
PEAK_CEILING = 10 ** (-3.0 / 20)


def shape(key, tick):
    parts = []
    for start, pitch, gain in CUES[key]:
        where = np.arange(0, len(tick) - 1, pitch)
        parts.append(at(np.interp(where, np.arange(len(tick)), tick) * gain, start))
    y = mix(*parts)
    fade = N(.01)
    y[-fade:] *= np.linspace(1, 0, fade)
    return y


def read_tick():
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(TICK), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<f4").astype(float)


def loudness(y):
    ## ebur128 needs a 400 ms block, so the probe is padded; the asset never is.
    with scratch_file("probe.wav") as tmp:
        _wav(np.concatenate([y, np.zeros(max(0, N(.6) - len(y)))]), tmp)
        got = lufs(tmp)
    if got is None or got < -69:
        raise SystemExit("REFUSING: the sound would not measure, so its level would be a guess")
    return got


def write(key, out):
    tick = read_tick()
    y = shape(key, tick)
    y *= 10 ** ((loudness(tick) - loudness(y)) / 20)
    y *= min(1.0, PEAK_CEILING / float(np.max(np.abs(y))))
    with scratch_file("cue.wav") as wav:
        _wav(y, wav)
        Path(out).parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(wav), "-c:a", "libvorbis", "-q:a", "5", str(out)], check=True)
    print("wrote %s (%.2fs)" % (out, len(y) / SR))


def _pitch(y):
    spec = np.abs(np.fft.rfft(y * np.hanning(len(y)), 1 << 16))
    return float(np.argmax(spec)) * SR / (1 << 16)


def selftest():
    ok = True

    def chk(name, cond):
        nonlocal ok
        ok &= bool(cond)
        print(("  ok    " if cond else "  FAIL  ") + name)

    n = N(.045)
    tick = np.sin(2 * np.pi * 800 * np.arange(n) / SR) * np.hanning(n)
    up, down = shape("menu_aim_all", tick), shape("menu_aim_one", tick)
    first, last = _pitch(up[:N(.045)]), _pitch(up[N(.10):])
    chk("everyone climbs", last > first * 1.3)
    chk("back to one falls", _pitch(down[N(.06):]) < _pitch(down[:N(.03)]) * .8)
    chk("back to one ends on the plain tick", abs(_pitch(down[N(.06):]) - 800) < 40)
    chk("both start at once, so the press is answered", all(np.max(np.abs(y[:N(.04)])) > .3 for y in (up, down)))
    print("selftest: %s" % ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def main(argv):
    if argv[:1] == ["--selftest"]:
        return selftest()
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
