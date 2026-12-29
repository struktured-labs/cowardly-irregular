#!/usr/bin/env python3
"""Give a bass-only cue overtones, so a TV or laptop speaker plays it too.

    python3 tools/lift_low_cue.py <in.ogg> <out.ogg> <amount> [<LUFS> [<bass trim in dB>]]
    python3 tools/lift_low_cue.py --selftest

A cue whose energy sits under 250 Hz is felt on big speakers and missing on small ones. This adds the harmonics of its own
low notes (asymmetric saturation, kept between 250 and 2600 Hz), following the cue's own shape, so nothing new is heard,
only more of the same sound. Loudness (LUFS over its loudest 400 ms) stays where it was unless you name one. The bass trim turns down what lies
under 110 Hz, for a cue whose sub-bass eats the whole peak. Rate and channels are the input's own.

Run it on the take from git, not on its own output: a second pass adds harmonics of harmonics.
--selftest opens no file, runs no subprocess and writes nothing.
"""
import subprocess
import sys

import numpy as np

LOW, HIGH = 250.0, 2600.0
PEAK_CEILING = 10 ** (-1.0 / 20)


def band(x, sr, lo, hi):
    """Zero-phase band with soft edges."""
    f = np.fft.rfftfreq(len(x), 1 / sr)
    g = 1 / (1 + (lo / np.maximum(f, 1)) ** 6) / (1 + (f / hi) ** 6)
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def lift(x, sr, amount):
    """x plus `amount` (relative to its own rms) of its overtones."""
    peak = float(np.max(np.abs(x)))
    y = x / peak
    ## Gain follows the envelope, so a quiet tail makes overtones as its loud start does.
    n = max(1, int(sr * .02))
    env = np.sqrt(np.convolve(y ** 2, np.ones(n) / n, "same")) + 1e-3
    driven = np.tanh(2.2 * y / env + .6) * env
    over = band(driven, sr, LOW, HIGH)
    rms = lambda v: float(np.sqrt(np.mean(v ** 2)))  # noqa: E731
    return x + over * (amount * rms(x) / max(rms(over), 1e-9))


def thin(x, sr, trim_db):
    f = np.fft.rfftfreq(len(x), 1 / sr)
    k = 10 ** (-trim_db / 20)
    return np.fft.irfft(np.fft.rfft(x) * (k + (1 - k) / (1 + (110 / np.maximum(f, 1)) ** 6)), len(x))


def probe(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries", "stream=sample_rate,channels",
                          "-of", "csv=p=0", path], capture_output=True, text=True, check=True).stdout.strip().split(",")
    return int(out[0]), int(out[1])


def loudness(x, sr, ch):
    pad = np.concatenate([x, np.zeros((sr, ch))]).astype("<f4").tobytes()
    log = subprocess.run(["ffmpeg", "-nostdin", "-hide_banner", "-f", "f32le", "-ar", str(sr), "-ac", str(ch), "-i", "-", "-af", "ebur128",
                          "-f", "null", "-"], input=pad, capture_output=True).stderr.decode("utf-8", "replace")
    ## The integrated figure skips quiet blocks, so on a 0.6 s cue it jumps by 6 dB with one block; the loudest 400 ms does not.
    got = [float(line.split("M:")[1].split()[0]) for line in log.splitlines() if " M:" in line]
    if not got or max(got) < -69:
        raise SystemExit("REFUSING: the cue would not measure, so its level would be a guess")
    return max(got)


def write(src, dst, amount, lufs=None, trim_db=0.0):
    sr, ch = probe(src)
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", src, "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, "<f4").astype(float).reshape(-1, ch)
    y = np.column_stack([thin(lift(x[:, c], sr, amount), sr, trim_db) for c in range(ch)])
    y *= 10 ** (((loudness(x, sr, ch) if lufs is None else lufs) - loudness(y, sr, ch)) / 20)
    ## The harmonics of a very low note arrive as spikes; round those off instead of turning the whole cue down for them.
    if float(np.max(np.abs(y))) > PEAK_CEILING:
        for _ in range(4):
            y = PEAK_CEILING * np.tanh(y / PEAK_CEILING)
            y *= 10 ** (((loudness(x, sr, ch) if lufs is None else lufs) - loudness(y, sr, ch)) / 20)
        y = np.clip(y, -PEAK_CEILING, PEAK_CEILING)
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-f", "f32le", "-ar", str(sr), "-ac", str(ch), "-i", "-", "-c:a", "libvorbis",
                    "-q:a", "6", dst], input=y.astype("<f4").tobytes(), check=True)
    print("wrote %s (%.2fs, %d Hz)" % (dst, len(y) / sr, sr))


def selftest():
    ok = True

    def chk(name, cond):
        nonlocal ok
        ok &= bool(cond)
        print(("  ok    " if cond else "  FAIL  ") + name)

    for sr in (44100, 48000):
        t = np.arange(sr) / sr
        x = np.sin(2 * np.pi * 70 * t) * np.exp(-3 * t)
        y = lift(x, sr, .5)
        small = lambda v: float(np.sum(band(v, sr, 300, 2400) ** 2))  # noqa: E731
        chk("%d: a 70 Hz note gains what a small speaker plays" % sr, small(y) > 50 * small(x))
        spec = np.abs(np.fft.rfft(y))
        chk("%d: only multiples of the note are added" % sr, spec[280] > 8 * spec[245] and spec[350] > 8 * spec[315])
        chk("%d: the length stays" % sr, len(y) == len(x))
        half = len(y) // 2
        chk("%d: it fades as the cue does" % sr, small(y[half:]) < .2 * small(y[:half]))
    chk("no amount changes nothing", np.allclose(lift(x, sr, 0.0), x))
    chk("no trim changes nothing", np.allclose(thin(x, sr, 0.0), x))
    chk("a 12 dB trim takes the 70 Hz note down, not a 400 Hz one", np.std(thin(x, sr, 12)) < .4 * np.std(x)
        and np.std(thin(np.sin(2 * np.pi * 400 * t), sr, 12)) > .95 * np.std(np.sin(2 * np.pi * 400 * t)))
    print("selftest: %s" % ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def main(argv):
    if argv == ["--selftest"]:
        return selftest()
    if 3 <= len(argv) <= 5 and argv[0] != argv[1]:
        write(argv[0], argv[1], *map(float, argv[2:]))
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
