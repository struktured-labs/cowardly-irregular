#!/usr/bin/env python3
"""The Skeleton Knight's wind-up turn: plate settling twice under a blade dragged up. It rises and stops without a hit.

    python3 tools/gen_knight_windup.py <out.ogg>
    python3 tools/gen_knight_windup.py --selftest

Built from two shipped cues, armor_clank.ogg and sword_draw_heavy.ogg, both read and never rewritten. He has no wind-up
pose, so the sound and his lean carry the warning; the blow itself lands a turn later with its own hit sound.
Levelled to -21.5 LUFS, where Pyrroth's "brace now" rumble stood when it was made. Rendered at 44.1 kHz mono.

--selftest checks the shape on made-up sources: it opens no file, runs no subprocess and writes nothing.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_bolt_cues import _wav, lufs  # noqa: E402
from gen_sequence_beats import SR, N, at, mix  # noqa: E402
from repo_scratch import scratch_file  # noqa: E402

SFX = Path(__file__).resolve().parent.parent / "assets/audio/sfx"
SECONDS = .95
LEVEL_LUFS = -21.5
PEAK_CEILING = 10 ** (-3.0 / 20)


def resample(y, rates):
    where = np.cumsum(rates)
    return np.interp(where, np.arange(len(y)), y, right=0.0)


def shape(plate, blade):
    n = N(SECONDS)
    t = np.linspace(0, 1, n)
    ## The blade speeds up as it rises, so its scrape climbs and swells instead of fading like a drawn sword.
    drag = resample(blade, .72 + .5 * t) * (.15 + .85 * t ** 1.5)
    low = resample(plate, np.full(N(.45), .7)) * np.linspace(1, 0, N(.45))
    parts = [low * .8, at(resample(plate, np.full(N(.30), .85)) * np.linspace(1, 0, N(.30)) * .45, .42), drag]
    y = mix(*parts)[:n]
    fade = N(.06)
    y[-fade:] *= np.linspace(1, 0, fade)
    return y


def read(key):
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(SFX / (key + ".ogg")), "-ac", "1", "-ar", str(SR),
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    y = np.frombuffer(raw, dtype="<f4").astype(float)
    return y / float(np.max(np.abs(y)))


def loudness(path):
    got = lufs(path)
    if got is None or got < -69:
        raise SystemExit("REFUSING: %s would not measure, so the level would be a guess" % path)
    return got


def write(out):
    y = shape(read("armor_clank"), read("sword_draw_heavy"))
    with scratch_file("windup.wav") as wav:
        _wav(y, wav)
        y *= 10 ** ((LEVEL_LUFS - loudness(wav)) / 20)
        y *= min(1.0, PEAK_CEILING / float(np.max(np.abs(y))))
        _wav(y, wav)
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-i", str(wav), "-c:a", "libvorbis", "-q:a", "5", str(out)], check=True)
    print("wrote %s (%.2fs)" % (out, len(y) / SR))


def _pitch(y):
    return float(np.argmax(np.abs(np.fft.rfft(y * np.hanning(len(y)), 1 << 16)))) * SR / (1 << 16)


def _rms(y):
    return float(np.sqrt(np.mean(y ** 2)))


def selftest():
    ok = True

    def chk(name, cond):
        nonlocal ok
        ok &= bool(cond)
        print(("  ok    " if cond else "  FAIL  ") + name)

    k = np.arange(N(1.2))
    blade, silence = np.sin(2 * np.pi * 1000 * k / SR), np.zeros(N(.8))
    plate = np.sin(2 * np.pi * 300 * k / SR) * np.exp(-k / N(.2))
    drag = shape(silence, blade)
    chk("the blade climbs", _pitch(drag[N(.7):N(.88)]) > _pitch(drag[:N(.18)]) * 1.3)
    chk("the blade swells", _rms(drag[N(.65):N(.85)]) > 2 * _rms(drag[N(.1):N(.3)]))
    chk("the plate answers at once", _rms(shape(plate, silence)[:N(.05)]) > .2)
    chk("it ends in silence, not a cut", abs(shape(plate, blade)[-1]) < 1e-6)
    print("selftest: %s" % ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def main(argv):
    if argv == ["--selftest"]:
        return selftest()
    if len(argv) == 1 and not argv[0].startswith("-"):
        write(argv[0])
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
