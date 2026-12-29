#!/usr/bin/env python3
"""Which sound cues does a TV or laptop speaker lose? Prints how many dB each one drops when nothing under 250 Hz is played.

    python3 tools/small_speaker_audit.py [--worst N] [--over DB] [--lines] [KEY ...]
    python3 tools/small_speaker_audit.py --selftest

A cue that drops more than LOST_DB is felt on big speakers and missing on small ones: poison, fear, the all-out attack and the
limit break shipped that way for months (2026-12-28), because every level check measured the whole band. tools/lift_low_cue.py
gives such a cue its own overtones. Being on the list is a question, not a fault: a layer that plays under another sound may
stay bass (ON_PURPOSE names those, with the reason). Exits 1 when a cue that is not on that list drops more than --over.
--selftest opens no file, runs no subprocess and writes nothing. Recorded lines (they carry a `line`) are skipped unless
--lines is given: on 2026-12-29 every speaker's lines lost 1 dB or less, the deep, pitched-down bosses included.
"""
import argparse
import json
import subprocess
import sys
from pathlib import Path

import numpy as np

REPO = Path(__file__).resolve().parent.parent
SR = 44100
CUT_HZ = 250.0
LOST_DB = 15.0
ON_PURPOSE = {
    "thump_med": "nothing plays the thump_* family yet; it is meant as body under another hit",
}


def weight(f):
    """A-weighting as power, so a rumble the ear hardly hears does not count as loudness lost."""
    f2 = np.maximum(f, 1.0) ** 2
    ra = (12194 ** 2 * f2 ** 2) / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194 ** 2))
    return (ra * 1.2589) ** 2


def lost_db(x):
    """How much quieter the cue's loudest 100 ms get when everything under CUT_HZ is gone."""
    n = SR // 10
    x = np.pad(x, (0, max(0, n - len(x))))
    f = np.fft.rfftfreq(n, 1 / SR)
    w = weight(f)
    small = 1 / (1 + (CUT_HZ / np.maximum(f, 1.0)) ** 8)
    whole, left = [], []
    for i in range(0, len(x) - n + 1, n // 2):
        p = np.abs(np.fft.rfft(x[i:i + n] * np.hanning(n))) ** 2 * w
        whole.append(p.sum())
        left.append((p * small).sum())
    return 10 * float(np.log10((max(whole) + 1e-20) / (max(left) + 1e-20)))


def read(path):
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").astype(float)


def selftest():
    ok = True

    def chk(name, cond):
        nonlocal ok
        ok &= bool(cond)
        print(("  ok    " if cond else "  FAIL  ") + name)

    t = np.arange(SR // 2) / SR
    tone = lambda hz: np.sin(2 * np.pi * hz * t)  # noqa: E731
    chk("a 60 Hz thud is lost", lost_db(tone(60)) > LOST_DB)
    chk("a 1 kHz blip is not", lost_db(tone(1000)) < 0.5)
    chk("the thud with a click on it is not lost", lost_db(tone(60) + .3 * tone(1500)) < 3)
    chk("a click shorter than the window still counts", lost_db(tone(1000)[:SR // 50]) < 1)
    chk("silence is no finding", lost_db(np.zeros(SR // 4)) < 0.5)
    print("selftest: %s" % ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def main(argv):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("keys", nargs="*")
    p.add_argument("--worst", type=int, default=25)
    p.add_argument("--over", type=float, default=LOST_DB)
    p.add_argument("--selftest", action="store_true")
    p.add_argument("--lines", action="store_true", help="also measure recorded dialogue lines")
    a = p.parse_args(argv)
    if a.selftest:
        return selftest()
    sfx = json.loads((REPO / "data/sfx_manifest.json").read_text(encoding="utf-8"))["sfx"]
    unknown = [k for k in a.keys if k not in sfx]
    if unknown:
        raise SystemExit("not in the sfx manifest: " + ", ".join(unknown))
    rows = []
    for k, e in sfx.items():
        if (a.keys and k not in a.keys) or (e.get("line") and not a.lines) or not e.get("file"):
            continue
        rows.append((lost_db(read(REPO / e["file"])), k))
    rows.sort(reverse=True)
    lost = [k for db, k in rows if db > a.over and k not in ON_PURPOSE]
    for db, k in rows[:a.worst]:
        print("%5.1f dB  %s%s" % (db, k, "  (on purpose: %s)" % ON_PURPOSE[k] if k in ON_PURPOSE else ""))
    print("%d cues measured, %d drop more than %.0f dB" % (len(rows), len(lost), a.over))
    return 1 if lost else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
