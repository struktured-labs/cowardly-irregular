#!/usr/bin/env python3
"""Look at an FX clip the way a reviewer does: frames on a sheet, two takes side by side, the peak.

Input is a clip directory written by tools/fx_clip.sh (tmp/fx/<name>/f00000001.png ..., 30 fps real
time, battle speed --speed). Frame 0 precedes the stage and is skipped; frame 1 is the empty stage,
the BASELINE every measure below subtracts.

  clipkit.py sheet    CLIP [--every N] [--cols C] [--out PNG]      contact sheet from onset to settle
  clipkit.py compare  CLIP_A CLIP_B [--every N] [--out PNG]        take A over take B, aligned on onset
  clipkit.py timeline CLIP [--out PNG] [--layers SEQ.json]         activity over battle time + the peak

Battle time is measured from ONSET, the first frame that differs from the baseline by more than
--onset (mean abs difference, 0-255), so a sheet's "+0.10s" is 0.10 battle seconds into the effect,
the same clock as a phase's `at`. Activity = mean absolute difference from the baseline: it rises
with anything the effect draws (flash, sprite, particles, shake), so its argmax is the PEAK MOMENT.
"""
import argparse
import json
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageStat

FPS = 30.0
BG = (20, 16, 34)
INK = (220, 220, 235)


def frames(clip: Path) -> list:
    out = sorted(p for p in clip.glob("f*.png") if p.stem != "f00000000")
    if len(out) < 3:
        sys.exit(f"{clip}: {len(out)} frames — not an fx_clip.sh clip directory")
    return out


def activity(paths: list, scale: int = 4) -> list:
    """Mean abs difference of each frame from frame 1, on a downsampled greyscale copy (fast, shake-tolerant)."""
    def small(p):
        im = Image.open(p).convert("L")
        return im.resize((im.width // scale, im.height // scale), Image.BILINEAR)
    base = small(paths[0])
    return [ImageStat.Stat(ImageChops.difference(small(p), base)).mean[0] for p in paths]


def play_index(paths: list) -> int | None:
    """List index of the movie frame play() fired on, from fx_clip's own log (<clip>.log beside the directory)."""
    log = paths[0].parent.with_suffix(".log")
    if not log.exists():
        return None
    for line in log.read_text(errors="replace").splitlines():
        if line.startswith("[FXCLIP] play_frame="):
            n = int(line.split("=", 1)[1])
            return next((i for i, p in enumerate(paths) if int(p.stem[1:]) >= n), None)
    return None


def onset_and_settle(act: list, onset: float, paths: list | None = None) -> tuple:
    ## The logged play() frame is exact; a brightness onset misses a faint anticipation layer (take 1 read 0.08 s late).
    exact = play_index(paths) if paths else None
    on = exact if exact is not None else next((i for i, a in enumerate(act) if a > onset), 0)
    peak = max(range(len(act)), key=act.__getitem__)
    settle = len(act) - 1
    floor = max(onset, act[peak] * 0.04)
    for i in range(len(act) - 1, peak, -1):
        if act[i] > floor:
            settle = min(len(act) - 1, i + 2)
            break
    return on, peak, settle


def fno(paths: list, i: int) -> int:
    """The FILE's frame number (fNNNNNNNN.png): list index i is off by one because frame 0 is skipped."""
    return int(paths[i].stem[1:])


def battle_t(i: int, on: int, speed: float) -> float:
    return (i - on) / FPS * speed


def _label(im: Image.Image, text: str) -> None:
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, im.width, 13), fill=BG)
    d.text((3, 1), text, fill=INK)


def _thumb(p: Path, width: int) -> Image.Image:
    im = Image.open(p).convert("RGB")
    return im.resize((width, round(im.height * width / im.width)), Image.NEAREST)


def sheet(clip: Path, every: int, cols: int, width: int, speed: float, onset: float) -> Image.Image:
    paths = frames(clip)
    act = activity(paths)
    on, peak, settle = onset_and_settle(act, onset, paths)
    picks = list(range(max(on - 1, 0), settle + 1, every))
    if peak not in picks:
        picks = sorted(picks + [peak])
    thumbs = []
    for i in picks:
        t = _thumb(paths[i], width)
        _label(t, f"f{fno(paths, i):03d} {battle_t(i, on, speed):+.3f}s" + ("  PEAK" if i == peak else ""))
        thumbs.append(t)
    rows = (len(thumbs) + cols - 1) // cols
    th = thumbs[0].height
    out = Image.new("RGB", (cols * width, rows * th + 18), BG)
    for k, t in enumerate(thumbs):
        out.paste(t, ((k % cols) * width, 18 + (k // cols) * th))
    _label(out, f"{clip.name}: onset f{fno(paths, on)}, peak f{fno(paths, peak)} (+{battle_t(peak, on, speed):.3f} battle s), settle f{fno(paths, settle)}, every {every}")
    return out


def compare(a: Path, b: Path, every: int, width: int, speed: float, onset: float) -> Image.Image:
    rows = []
    span = 0
    meta = []
    for clip in (a, b):
        paths = frames(clip)
        act = activity(paths)
        on, peak, settle = onset_and_settle(act, onset, paths)
        meta.append((clip, paths, on, peak, settle))
        span = max(span, settle - on + 2)
    cols = list(range(-1, span, every))
    for clip, paths, on, peak, _ in meta:
        row = []
        for off in cols:
            i = min(max(on + off, 0), len(paths) - 1)
            t = _thumb(paths[i], width)
            _label(t, f"{clip.name[-14:]} {battle_t(i, on, speed):+.3f}s" + (" PEAK" if abs(i - peak) < every / 2 + 0.5 else ""))
            row.append(t)
        rows.append(row)
    th = rows[0][0].height
    out = Image.new("RGB", (len(cols) * width, 2 * th + 18), BG)
    for r, row in enumerate(rows):
        for c, t in enumerate(row):
            out.paste(t, (c * width, 18 + r * th))
    pa, pb = (battle_t(m[3], m[2], speed) for m in meta)
    _label(out, f"A {a.name} (peak +{pa:.3f}s)  over  B {b.name} (peak +{pb:.3f}s), aligned on onset, every {every} frames")
    return out


def timeline(clip: Path, speed: float, onset: float, layers: Path | None) -> tuple:
    paths = frames(clip)
    act = activity(paths)
    on, peak, settle = onset_and_settle(act, onset, paths)
    w, h, pad = 900, 260, 34
    out = Image.new("RGB", (w, h), BG)
    d = ImageDraw.Draw(out)
    t_max = battle_t(len(act) - 1, on, speed)
    t_min = battle_t(0, on, speed)
    top = max(act) or 1.0
    x = lambda t: pad + (t - t_min) / max(t_max - t_min, 1e-6) * (w - 2 * pad)
    y = lambda a: h - pad - a / top * (h - 2 * pad)
    if layers is not None:
        seq = json.loads(layers.read_text())
        seen = {}
        for ph in seq.get("phases", []):
            seen.setdefault(str(ph.get("layer", ph.get("kind"))), float(ph.get("at", 0.0)))
        for k, (name, at) in enumerate(sorted(seen.items(), key=lambda kv: kv[1])):
            d.line((x(at), pad, x(at), h - pad), fill=(70, 60, 110))
            d.text((x(at) + 2, pad + 11 * (k % 6)), name, fill=(150, 140, 200))
    pts = [(x(battle_t(i, on, speed)), y(a)) for i, a in enumerate(act)]
    d.line(pts, fill=(255, 210, 90), width=2)
    d.line((x(0), pad, x(0), h - pad), fill=(120, 200, 255))
    px, py = pts[peak]
    d.ellipse((px - 4, py - 4, px + 4, py + 4), outline=(255, 255, 255), width=2)
    d.line((pad, h - pad, w - pad, h - pad), fill=INK)
    for k in range(0, 11):
        t = t_min + (t_max - t_min) * k / 10
        d.text((x(t) - 12, h - pad + 4), f"{t:+.2f}", fill=INK)
    summary = (f"{clip.name}: onset f{fno(paths, on)}  peak f{fno(paths, peak)} at +{battle_t(peak, on, speed):.3f} battle s "
               f"(activity {act[peak]:.1f})  settle f{fno(paths, settle)} at +{battle_t(settle, on, speed):.3f} s")
    d.text((pad, 8), summary, fill=INK)
    d.text((w - pad - 120, h - 14), "battle seconds", fill=INK)
    return out, summary, act, on, peak, settle


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = ap.add_subparsers(dest="verb", required=True)
    for v in ("sheet", "compare", "timeline"):
        s = sub.add_parser(v)
        s.add_argument("clips", nargs=2 if v == "compare" else 1, type=Path)
        s.add_argument("--out", type=Path)
        s.add_argument("--speed", type=float, default=0.375, help="the clip's battle speed (fx_clip.sh --speed)")
        s.add_argument("--onset", type=float, default=1.5, help="mean abs diff that counts as the effect starting")
        if v != "timeline":
            s.add_argument("--every", type=int, default=3)
            s.add_argument("--width", type=int, default=320)
        if v == "sheet":
            s.add_argument("--cols", type=int, default=6)
        if v == "timeline":
            s.add_argument("--layers", type=Path, help="the sequence JSON: draws each layer's start on the plot")
            s.add_argument("--csv", type=Path)
    a = ap.parse_args()
    if a.verb == "sheet":
        im = sheet(a.clips[0], a.every, a.cols, a.width, a.speed, a.onset)
    elif a.verb == "compare":
        im = compare(a.clips[0], a.clips[1], a.every, a.width, a.speed, a.onset)
    else:
        im, summary, act, on, *_ = timeline(a.clips[0], a.speed, a.onset, a.layers)
        print(summary)
        if a.csv:
            fr = frames(a.clips[0])
            a.csv.write_text("file_frame,battle_s,activity\n" + "".join(
                f"{fno(fr, i)},{battle_t(i, on, a.speed):.4f},{v:.3f}\n" for i, v in enumerate(act)))
    out = a.out or Path("tmp/vfx") / f"{a.clips[0].name}_{a.verb}.png"
    out.parent.mkdir(parents=True, exist_ok=True)
    im.save(out)
    print(f"wrote {out}  {im.width}x{im.height}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
