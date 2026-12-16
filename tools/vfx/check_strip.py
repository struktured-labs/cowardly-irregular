#!/usr/bin/env python3
"""Check a VFX sprite strip is cowir pixel art: on-palette, binary alpha, whole cells.

  tools/vfx/check_strip.py STRIP.png --cells N [--palettes steel,void] [--steps 4] [--max-colours 8]

Checks, each printed PASS/FAIL, exit 1 on any FAIL:
  cells      the width divides into N equal cells (what the `frames` phase's hframes assumes)
  alpha      every pixel is fully opaque or fully clear: a soft edge is a filtered/HD image, not pixel art
  palette    every opaque colour is a flat step of the named FractalFX ramps (within --tolerance per channel)
  colours    at most --max-colours distinct colours (an SNES sprite layer uses a handful)
  non-empty  every cell draws something (an empty cell is a dead frame in the effect)

`--self-test` plants one violation of each kind and asserts each check reds on its own plant.
"""
import argparse
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ramps  # noqa: E402


def allowed_colours(names: list, n_steps: int, pal: dict) -> list:
    out = []
    for name in names:
        for k in range(2, n_steps + 1):
            out += ramps.steps(name, k, pal)
    return out


def check(im: Image.Image, cells: int, allowed: list, max_colours: int, tol: int) -> list:
    im = im.convert("RGBA")
    w, h = im.size
    data = list(im.getdata())
    res = []
    res.append(("cells", w % cells == 0, f"{w} px / {cells} cells"))
    soft = sum(1 for p in data if 0 < p[3] < 255)
    res.append(("alpha", soft == 0, f"{soft} semi-transparent px"))
    opaque = {p[:3] for p in data if p[3] == 255}
    off = [c for c in opaque if not any(all(abs(a - b) <= tol for a, b in zip(c, q)) for q in allowed)]
    res.append(("palette", not off, f"{len(off)} off-ramp colour(s) {sorted(off)[:4]}"))
    res.append(("colours", len(opaque) <= max_colours, f"{len(opaque)} distinct (max {max_colours})"))
    if w % cells == 0:
        cw = w // cells
        empty = [i for i in range(cells) if im.crop((i * cw, 0, (i + 1) * cw, h)).getbbox() is None]
    else:
        empty = []
    res.append(("non-empty", not empty, f"empty cells {empty}"))
    return res


def _self_test() -> int:
    pal = ramps.load_palettes()
    allowed = allowed_colours(["steel"], 4, pal)
    good = Image.new("RGBA", (8, 4), (0, 0, 0, 0))
    good.putpixel((1, 1), ramps.steps("steel", 3, pal)[0] + (255,))
    good.putpixel((5, 1), ramps.steps("steel", 3, pal)[1] + (255,))
    base = {n: ok for n, ok, _ in check(good, 2, allowed, 8, 2)}
    assert all(base.values()), f"CONTROL: the clean plant must pass every check, got {base}"
    plants = {
        "cells": lambda im: im.crop((0, 0, 7, 4)),
        "alpha": lambda im: (im.putpixel((2, 2), (255, 255, 255, 128)), im)[1],
        "palette": lambda im: (im.putpixel((2, 2), (255, 0, 0, 255)), im)[1],
        "colours": lambda im: (im.putpixel((2, 2), (255, 0, 0, 255)), im)[1],
        "non-empty": lambda im: (im.putpixel((5, 1), (0, 0, 0, 0)), im)[1],
    }
    for name, plant in plants.items():
        mx = 2 if name == "colours" else 8
        r = {n: ok for n, ok, _ in check(plant(good.copy()), 2, allowed, mx, 2)}
        assert not r[name], f"{name} must red on its own plant, got {r}"
    print("self-test: CONTROL passes clean; every check reds on its own plant (5/5)")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("strip", nargs="?", type=Path)
    ap.add_argument("--cells", type=int, default=1)
    ap.add_argument("--palettes", default="steel,void,spark")
    ap.add_argument("--steps", type=int, default=4, help="ramp steps an author may use per palette (2..N)")
    ap.add_argument("--max-colours", type=int, default=8)
    ap.add_argument("--tolerance", type=int, default=2)
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return _self_test()
    if a.strip is None:
        ap.error("a strip path is required")
    allowed = allowed_colours(a.palettes.split(","), a.steps, ramps.load_palettes())
    res = check(Image.open(a.strip), a.cells, allowed, a.max_colours, a.tolerance)
    for name, ok, why in res:
        print(f"  {'PASS' if ok else 'FAIL'}  {name:9s} {why}")
    return 0 if all(ok for _, ok, _ in res) else 1


if __name__ == "__main__":
    sys.exit(main())
