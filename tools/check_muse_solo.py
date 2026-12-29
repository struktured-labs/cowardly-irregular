#!/usr/bin/env python3
""":"
echo "$0 is a Python script: run it with python3, not bash" >&2; exit 2
":"""
USAGE = """Did the song's own solos step forward in a recorded fight, on time and only then?

usage: python3 tools/check_muse_solo.py tmp/muse_solo/fight.wav [stem]     (after tools/muse_solo_listen.sh)
       python3 tools/check_muse_solo.py --selftest

The bed and its lifted copy are the same take, so every moment of the recording is a*bed + b*lifted. Solving for a and b
says which one was playing: b/(a+b) is 0 on the bed and 1 on the lifted copy, whatever the volume or a duck did. Outside a
solo the two are alike and the answer means nothing, so only the solos of music_rhythm.json are judged, plus the level
before, between and after them. Exit 0 when each solo was up and the song never jumped, 1 when not, 2 when unreadable."""
import json, os, subprocess, sys
os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")  # many tiny products: a thread pool spins longer than it works
from pathlib import Path
import numpy as np
RATE = 48000
ROOT = Path(__file__).resolve().parent.parent


def load(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"], capture_output=True)
    if raw.returncode or not raw.stdout:
        sys.exit(2)
    return np.frombuffer(raw.stdout, "<f4").astype(float)


def lag_of(rec, bed, at):
    """Where in `rec` the second of bed starting at `at` s sits, in samples."""
    bit = bed[int(at * RATE):int((at + 2) * RATE)]
    n = 1 << int(np.ceil(np.log2(len(rec) + len(bit))))
    c = np.fft.irfft(np.fft.rfft(rec, n) * np.conj(np.fft.rfft(bit, n)), n)[:len(rec)]
    return int(np.argmax(np.abs(c)))


def share(rec, bed, lifted):
    """(b/(a+b), a+b, how much of the recording the pair explains) for one stretch."""
    A = np.stack([bed, lifted], 1)
    (a, b), *_ = np.linalg.lstsq(A, rec, rcond=None)
    left = rec - A @ np.array([a, b])
    return b / (a + b) if abs(a + b) > 1e-9 else 0.0, a + b, 1 - (left ** 2).sum() / max((rec ** 2).sum(), 1e-12)


def aligned(rec, bed, lifted, i, n, start):
    """(recording, bed, lifted) for n samples of song from i, moved to where the recording really has them: the mixer's clock
    runs a few parts in a million off the file's, 0.4 ms over a fight, and that alone hid every solo from the fit."""
    m = 64 + int(1.5 * i / RATE)  # the drift grows with the song: ~0.7 samples a second measured
    x = rec[i + start:i + start + n]
    best = max(range(-m, m + 1), key=lambda k: abs(float(x @ (bed[i + k:i + k + n] + lifted[i + k:i + k + n]))))
    f = np.fft.rfftfreq(n + 2 * m)
    refs = [np.fft.rfft(y[i + best - m:i + best + n + m]) for y in (bed, lifted)]
    out = None
    for part in np.arange(-0.75, 0.76, 0.125):
        a, b = (np.fft.irfft(y * np.exp(2j * np.pi * f * part), n + 2 * m)[m:m + n] for y in refs)
        got = share(x, a, b)
        if out is None or got[2] > out[2]:
            out = got
    return out


def judge(rec, bed, lifted, solos):
    start = lag_of(rec, bed, 10.0) - int(10.0 * RATE)
    out, bad, gains = [], 0, []
    for s in solos:
        p, q = min(s["start"], s.get("pickup", s["start"])), s["end"]
        # A surviving quarter-second can fit perfectly even when the rest of the act was cut off.
        if int(p * RATE) + start < 0 or int(np.ceil(q * RATE)) + start > len(rec):
            out.append(f"FAIL {s['instrument']} {p:.2f}-{q:.2f}: recording does not cover the full solo")
            bad += 1
            continue
        rows = []
        t = p
        while t + 0.25 <= q:
            i = int(t * RATE); j = i + int(0.25 * RATE)
            rows.append(aligned(rec, bed, lifted, i, j - i, start))
            t += 0.25
        if not rows:
            out.append(f"FAIL {s['instrument']} {p:.2f}-{q:.2f}: not in the recording"); bad += 1; continue
        m, first, fit = float(np.median([r[0] for r in rows])), rows[0][0], float(np.median([r[2] for r in rows]))
        ok = m > 0.9 and first > 0.8 and fit > 0.9
        bad += 0 if ok else 1
        out.append(f"{'ok  ' if ok else 'FAIL'} {s['instrument']} {p:.2f}-{q:.2f}: lifted share {m:.2f}, in its first 0.25 s {first:.2f}, explained {fit:.3f}")
        gains += [r[1] for r in rows]
    for t in np.arange(12.0, max(s["end"] for s in solos) + 1.5, 0.25):
        i = int(t * RATE); j = i + int(0.25 * RATE)
        if j + start <= len(rec):
            gains.append(aligned(rec, bed, lifted, i, j - i, start)[1])
    if not gains or np.median(gains) <= 0:
        out.append("FAIL no measurable song level")
        return max(1, bad), out
    g = 20 * np.log10(np.clip(np.array(gains) / np.median(gains), 1e-6, None))
    out.append(f"level of the song through it all: {g.min():+.1f} to {g.max():+.1f} dB around its median (a duck shows here)")
    return bad, out


def selftest():
    r = np.random.default_rng(1); n = 42 * RATE
    k = np.ones(8) / 8
    bed = np.convolve(r.normal(size=n), k, "same"); solo = np.convolve(r.normal(size=n), k, "same")
    w = np.zeros(n); S = [{"start": 20.0, "end": 22.0, "instrument": "flute"}, {"start": 30.0, "end": 33.0, "pickup": 29.5, "instrument": "guitar"}]
    for s in S:
        w[int((s.get("pickup", s["start"]) - 0.1) * RATE):int((s["end"] + 0.1) * RATE)] = 1
    bed = bed + solo * w * 0.5; lifted = bed + solo * w * 0.4
    good = np.concatenate([np.zeros(12345), 0.3 * (bed * (1 - w) + lifted * w)])
    never = np.concatenate([np.zeros(12345), 0.3 * bed])
    late = w.copy(); late[int(29.0 * RATE):int(30.5 * RATE)] = 0
    lately = np.concatenate([np.zeros(12345), 0.3 * (bed * (1 - late) + lifted * late)])
    t = np.arange(len(good)); drift = np.interp(t * (1 + 28e-6), t, good)  # twice the clock drift measured
    # Leave exactly one good window of the guitar pickup. Also cut the first solo and the level check entirely.
    short = good[:12345 + int(29.75 * RATE)]
    empty = good[:12345 + 12 * RATE]
    got = [judge(x, bed, lifted, S)[0] for x in (good, never, lately, drift, short, empty)]
    print("selftest", got, "want [0, 2, 1, 0, 1, 2]")
    return 0 if got == [0, 2, 1, 0, 1, 2] else 1


if __name__ == "__main__":
    if sys.argv[1:] == ["--selftest"]:
        sys.exit(selftest())
    if len(sys.argv) < 2:
        sys.exit(USAGE)
    stem = sys.argv[2] if len(sys.argv) > 2 else "battle_slime"
    table = json.loads((ROOT / "assets/audio/music_rhythm.json").read_text())["tracks"][stem]["solos"]
    bad, lines = judge(load(sys.argv[1]), load(ROOT / f"assets/audio/music/{stem}.ogg"), load(ROOT / f"assets/audio/music_solo/{stem}.ogg"), table)
    print("\n".join(lines)); print("VERDICT", "every solo stepped forward on time" if not bad else f"{bad} FAILED")
    sys.exit(1 if bad else 0)
