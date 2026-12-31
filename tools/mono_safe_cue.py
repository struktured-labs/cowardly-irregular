#!/usr/bin/env python3
"""Keep a stereo cue whole when a phone or TV plays it in mono.

    python3 tools/mono_safe_cue.py --audit [--over DB]
    python3 tools/mono_safe_cue.py --write
    python3 tools/mono_safe_cue.py <in.ogg> <out.ogg>
    python3 tools/mono_safe_cue.py --selftest

A mono speaker plays left plus right. Where the two channels work against each other they cancel: the EXP bar's top tick
lost 7.7 dB that way, the round's phase_select 4.8 (2026-12-29). A cue whose channels mostly oppose (correlation under
FLIP_BELOW) gets its right channel's polarity turned, which keeps both channels' sound and makes them add up; any other cue
that still loses over LOSS_DB keeps its middle and has its sides narrowed by NARROW. Loudness over the loudest 400 ms in
stereo is kept. Rate and channels are the input's own. Run it on the take from git, not on its own output.
--audit decodes only and writes nothing; it exits 1 for an unexplained loss over --over, 2 for an incomplete measurement
(a manifest file missing on disk, or no stereo cue found); --write refuses the same way. --selftest opens no file.
--write measures every stereo cue in the manifest into test/fixtures/sfx_mono_baseline.json, with each file's sha256, so
test_a_cue_survives_a_mono_speaker can hold the line in godot (it cannot do DSP) and red when a cue's bytes change unmeasured.
"""
import argparse
import hashlib
import json
import subprocess
import sys
from pathlib import Path

import numpy as np

REPO = Path(__file__).resolve().parent.parent
LOSS_DB = 3.5
FLIP_BELOW = -0.3
NARROW = 0.5
## Left as they are on purpose, with the reason. --audit lists them and does not fail on them.
ON_PURPOSE = {
    "advance_rogue_1": "the Rogue's falling Advance ladder, which struktured likes as it is; mono loss 5.9 dB, his call",
    "advance_rogue_2": "the same ladder; mono loss 4.3 dB, his call",
    "heal_v3": "in the heal family, whose level spread is an open decision with struktured (WIDE_PENDING in test_a_variant_varies_texture_not_level); made mono-safe alone it stood 5.4 LU over its siblings in mono; mono loss 6.3 dB, his call",
}


def loudest(x, sr):
    n = max(1, int(sr * 0.4))
    return max(float(np.mean(x[i:i + n] ** 2)) for i in range(0, max(1, len(x) - n + 1), n // 4)) + 1e-20


def mono_loss_db(lr, sr):
    """dB lost from the stereo average when left and right are summed (loudest 400 ms each)."""
    stereo = (loudest(lr[:, 0], sr) + loudest(lr[:, 1], sr)) / 2
    return 10 * np.log10(stereo / loudest(lr.mean(1), sr))


def make_safe(lr, sr):
    """(fixed, how): the polarity-turned or side-narrowed cue, at the same stereo loudness."""
    l, r = lr[:, 0], lr[:, 1]
    corr = float(np.corrcoef(l, r)[0, 1]) if l.std() > 0 and r.std() > 0 else 1.0
    if corr < FLIP_BELOW:
        out, how = np.column_stack([l, -r]), "right channel turned (correlation %.2f)" % corr
    else:
        m, s = (l + r) / 2, (l - r) / 2
        out, how = np.column_stack([m + NARROW * s, m - NARROW * s]), "sides narrowed to %.0f%% (correlation %.2f)" % (NARROW * 100, corr)
    before = (loudest(l, sr) + loudest(r, sr)) / 2
    after = (loudest(out[:, 0], sr) + loudest(out[:, 1], sr)) / 2
    out *= np.sqrt(before / after)
    ## Never quieter than the take for a peak it already had: a ladder rung must keep its place (advance_rogue_2, exp ticks).
    ceiling = min(1.0, max(10 ** (-1 / 20), float(np.max(np.abs(lr)))))
    peak = float(np.max(np.abs(out)))
    if peak > ceiling:
        out *= ceiling / peak
    return out, how


def probe(path):
    got = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "a:0", "-show_entries", "stream=sample_rate,channels",
                          "-of", "csv=p=0", str(path)], capture_output=True, text=True, check=True).stdout.strip().split(",")
    return int(got[0]), int(got[1])


def read(path, ch):
    raw = subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-i", str(path), "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, "<f4").astype(float).reshape(-1, ch)


def write(src, dst):
    if Path(dst).exists() and Path(src).samefile(dst):
        raise SystemExit("REFUSING: input and output are the same file")
    sr, ch = probe(src)
    if ch != 2:
        raise SystemExit("REFUSING: %s has %d channel(s); only a stereo cue can cancel in mono" % (src, ch))
    lr = read(src, 2)
    out, how = make_safe(lr, sr)
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-f", "f32le", "-ar", str(sr), "-ac", "2", "-i", "-", "-c:a", "libvorbis",
                    "-q:a", "6", str(dst)], input=out.astype("<f4").tobytes(), check=True)
    print("wrote %s: %s; mono loss %.1f -> %.1f dB" % (dst, how, mono_loss_db(lr, sr), mono_loss_db(read(dst, 2), sr)))


BASELINE = REPO / "test/fixtures/sfx_mono_baseline.json"


def measure_all():
    sfx = json.loads((REPO / "data/sfx_manifest.json").read_text(encoding="utf-8"))["sfx"]
    rows, missing = {}, []
    for k, e in sfx.items():
        rel = str(e.get("file") or "")
        f = REPO / rel
        if not rel or not f.is_file():
            missing.append(k)
            continue
        if f.suffix != ".ogg":
            continue
        sr, ch = probe(f)
        if ch == 2:
            rows[k] = (round(float(mono_loss_db(read(f, 2), sr)), 1), rel, hashlib.sha256(f.read_bytes()).hexdigest())
    if missing or not rows:
        print("incomplete measurement: %d stereo cues, missing files: %s" % (len(rows), ", ".join(missing) or "none"), file=sys.stderr)
        return None
    return rows


def write_baseline():
    rows = measure_all()
    if rows is None:
        return 2
    cues = {}
    for k in sorted(rows):
        db, rel, sha = rows[k]
        cues[k] = {"file": rel, "mono_loss_db": db, "sha256": sha}
        if k in ON_PURPOSE:
            cues[k]["on_purpose"] = ON_PURPOSE[k]
    doc = {"_note": "written by tools/mono_safe_cue.py --write; test_a_cue_survives_a_mono_speaker pins these hashes",
           "loss_max_db": LOSS_DB, "cues": cues}
    BASELINE.write_text(json.dumps(doc, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print("wrote %s: %d stereo cues, %d over %.1f dB (all on purpose: %s)" % (
        BASELINE.relative_to(REPO), len(cues), sum(c["mono_loss_db"] > LOSS_DB for c in cues.values()), LOSS_DB,
        all(k in ON_PURPOSE for k, c in cues.items() if c["mono_loss_db"] > LOSS_DB)))
    return 0


def audit(over):
    measured = measure_all()
    if measured is None:
        return 2
    rows = [(db, k) for k, (db, _rel, _sha) in measured.items()]
    rows.sort(reverse=True)
    for db, k in rows[:15]:
        print("%5.1f dB  %s%s" % (db, k, "  (on purpose: %s)" % ON_PURPOSE[k] if k in ON_PURPOSE else ""))
    bad = [k for db, k in rows if db > over and k not in ON_PURPOSE]
    print("%d stereo cues measured, %d lose more than %.1f dB in mono" % (len(rows), len(bad), over))
    return 1 if bad else 0


def selftest():
    import contextlib
    import io
    from unittest.mock import patch
    ok = True

    def chk(name, cond):
        nonlocal ok
        ok &= bool(cond)
        print(("  ok    " if cond else "  FAIL  ") + name)

    def refused(args):
        with contextlib.redirect_stderr(io.StringIO()):
            try:
                options(args)
            except SystemExit as exc:
                return exc.code == 2
        return False

    chk("a missing, mistyped or non-finite threshold is refused",
        all(refused(["--audit", *a]) for a in (["--over"], ["--ove", "2"], ["--over", "nan"], ["--over", "inf"], ["--over", "-1"])))
    chk("--over is refused outside --audit, and two modes at once are refused",
        refused(["--write", "--over", "2"]) and refused(["--audit", "--write"]) and refused(["a.ogg"]))
    chk("CONTROL: zero is a valid threshold and a rewrite takes two files",
        options(["--audit", "--over", "0"]).over == 0 and options(["a.ogg", "b.ogg"]).files == ["a.ogg", "b.ogg"])
    with patch.object(Path, "read_text", return_value='{"sfx":{"cue":{"file":"cue.ogg"}}}'), patch.object(Path, "is_file") as exists, \
            patch(__name__ + ".probe", return_value=(44100, 1)), patch.object(Path, "write_text") as wrote, \
            contextlib.redirect_stderr(io.StringIO()), contextlib.redirect_stdout(io.StringIO()):
        exists.return_value = False
        missing = (audit(LOSS_DB), write_baseline())
        exists.return_value = True
        mono_only = (audit(LOSS_DB), write_baseline())
    chk("a missing file or a bank with no stereo cue cannot pass the audit or be written", missing == mono_only == (2, 2))
    chk("...and nothing was written", not wrote.called)

    sr = 44100
    t = np.arange(sr // 2) / sr
    a, b = np.sin(2 * np.pi * 440 * t), np.random.default_rng(1).standard_normal(len(t)) * .2
    opposed = np.column_stack([a, -a * .9])
    chk("opposed channels lose a lot in mono", mono_loss_db(opposed, sr) > 10)
    fixed, how = make_safe(opposed, sr)
    chk("their fix turns the right channel and loses nothing", "turned" in how and mono_loss_db(fixed, sr) < .5)
    wide = np.column_stack([a * .3 + b, a * .3 - b])
    chk("CONTROL: the wide fixture is not opposed", np.corrcoef(wide[:, 0], wide[:, 1])[0, 1] > FLIP_BELOW)
    w2, how2 = make_safe(wide, sr)
    chk("a wide cue is narrowed, not turned, and stops losing", "narrowed" in how2 and mono_loss_db(wide, sr) > 2.5 and mono_loss_db(w2, sr) < 1)
    chk("stereo loudness is kept", abs(10 * np.log10(loudest(w2[:, 0], sr) / loudest(wide[:, 0], sr))) < 1)
    hot = np.column_stack([a * .98, -a * .97])
    chk("a take that already peaks near full scale is not turned down", abs(np.max(np.abs(make_safe(hot, sr)[0])) - .98) < .01)
    chk("a centred cue loses nothing to begin with", mono_loss_db(np.column_stack([a, a]), sr) < .01)
    print("selftest: %s" % ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def options(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0], allow_abbrev=False)
    modes = parser.add_mutually_exclusive_group()
    for m in ("--selftest", "--audit", "--write"):
        modes.add_argument(m, action="store_true")
    parser.add_argument("--over", type=float, metavar="DB")
    parser.add_argument("files", nargs="*", metavar="FILE")
    args = parser.parse_args(argv)
    if len(args.files) != (0 if args.audit or args.selftest or args.write else 2):
        parser.error("give an input and an output file only for a rewrite")
    if args.over is not None and (not args.audit or not np.isfinite(args.over) or args.over < 0):
        parser.error("--over needs --audit and a finite threshold of 0 or more")
    return args


def main(argv):
    args = options(argv)
    if args.selftest:
        return selftest()
    if args.write:
        return write_baseline()
    if args.audit:
        return audit(LOSS_DB if args.over is None else args.over)
    write(*args.files)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
