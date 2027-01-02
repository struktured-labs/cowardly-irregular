#!/usr/bin/env python3
""":"
echo "$0 is a Python script: run it with python3, not bash" >&2; exit 2
":"""
USAGE = """Was each solo lifted at the song positions music_rhythm.json names, as the GAME saw it?

usage: python3 tools/check_muse_lift_log.py tmp/muse_solo/../<listen log> <stem>
       python3 tools/check_muse_lift_log.py --selftest

muse_solo_listen.gd prints, once a second, the song position and the lifted copy's volume. This reads those lines, so it
is blind to pitch: a low party speeds the song up and check_muse_solo.py (which lines the tape up against the song at its
own speed) can no longer judge it, while this still can. It samples once a second, so it proves the solo was up INSIDE its
window and down well outside it, never the edge to the beat; check_muse_solo.py is the one for timing.
Exit 0 when every solo was up and nothing was up elsewhere, 1 when not, 2 when unreadable."""
import json, re, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent
LINE = re.compile(r"^\[LISTEN\] (-?[0-9.]+) round=\d+ speed=[0-9.]+ pitch=([0-9.]+) lifted=(-?[0-9.]+) dB")
INSIDE, AFTER, BEFORE = 0.3, 1.5, 0.5  # s: a fade in or out may still be running that close to an edge
UP, DOWN = -3.0, -40.0  # dB


def samples(text):
    return [(float(m[1]), float(m[2]), float(m[3])) for m in map(LINE.match, text.splitlines()) if m]


def judge(rows, solos):
    """List of (ok, words); empty rows or solos is one failing line."""
    if not rows:
        return [(False, "no [LISTEN] position lines: the listen never reached the song")]
    if not solos:
        return [(False, "no solos for this song in music_rhythm.json")]
    out = []
    for s in solos:
        lo, hi = float(s.get("pickup", s["start"])), float(s["end"])
        inside = [r for r in rows if lo + INSIDE <= r[0] <= hi - INSIDE]
        low = [r for r in inside if r[2] < UP]
        pitch = max((r[1] for r in inside), default=1.0)
        if not inside:
            out.append((False, "%s %.2f-%.2f: the song never sounded inside it" % (s.get("instrument", "?"), lo, hi)))
        else:
            out.append((not low, "%s %.2f-%.2f: %d of %d samples up, pitch up to %.3f%s" % (
                s.get("instrument", "?"), lo, hi, len(inside) - len(low), len(inside), pitch,
                "" if not low else ", down at %s" % ", ".join("%.2f" % r[0] for r in low))))
    def near(p):
        return any(float(s.get("pickup", s["start"])) - BEFORE <= p <= float(s["end"]) + AFTER for s in solos)
    stray = [r for r in rows if not near(r[0]) and r[2] > DOWN]
    out.append((not stray, "outside the solos: %s" % ("never up" if not stray else "up at " + ", ".join("%.2f" % r[0] for r in stray[:6]))))
    return out


def selftest():
    solos = [{"start": 10.0, "end": 14.0, "instrument": "brass"}]
    def log(f):
        return "\n".join("[LISTEN] %.2f round=1 speed=0.375 pitch=1.102 lifted=%.1f dB" % (p, f(p)) for p in [x * 1.02 for x in range(20)])
    cases = [
        log(lambda p: 0.0 if 10 <= p <= 14 else -80.0),          # right, at a sped-up pitch
        log(lambda p: -80.0),                                     # never lifted
        log(lambda p: 0.0 if 10 <= p <= 14 or p > 17 else -80.0), # lifted where no solo is
        "",                                                       # nothing played
    ]
    got = [sum(not ok for ok, _ in judge(samples(c), solos)) for c in cases]
    print("selftest", got, "want [0, 1, 1, 1]")
    return got == [0, 1, 1, 1]


def main():
    if sys.argv[1:] == ["--selftest"]:
        sys.exit(0 if selftest() else 1)
    if len(sys.argv) != 3:
        print(USAGE)
        sys.exit(2)
    try:
        text = Path(sys.argv[1]).read_text(errors="replace")
        rows = json.loads((ROOT / "assets/audio/music_rhythm.json").read_text())
    except OSError:
        sys.exit(2)
    rows_t = rows.get("tracks", rows)
    solos = (rows_t.get(sys.argv[2]) or {}).get("solos", [])
    res = judge(samples(text), solos)
    for ok, words in res:
        print(("ok   " if ok else "FAIL ") + words)
    bad = sum(not ok for ok, _ in res)
    print("VERDICT", "the game lifted every solo in its window and nowhere else" if not bad else "%d FAILED" % bad)
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
