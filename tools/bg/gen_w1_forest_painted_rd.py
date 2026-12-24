#!/usr/bin/env python3
"""W1 forest battle backdrop, painted: one still from RetroDiffusion (T1) plus two moving layers cut from it.

The still: rd_pro__default, 320x180, 0.26 USD, 2026-12-23. Prompt: "Native low-resolution 16-bit SNES JRPG battle background
... The lower 40 percent is a calm, evenly lit, nearly empty mossy clearing floor ... A quiet deep wood: rows of tall ancient
oaks fading into pale green mist, undergrowth and small mushrooms along the back edge of a clearing, dim dappled light."

    uv run --no-project --with pillow python tools/bg/gen_w1_forest_painted_rd.py <still.png>

deep.png   the still, raised so the clearing starts where the old floor did; 15-bit colours
shafts.png 3 frames of light in the mist, dithered, each pixel a lighter version of the painting under it
fringe.png 3 frames of the canopy's own leaves, a pixel to one side

SINCE 2026-12-24 the shipped pictures also carry GROUND FOR THE TOP SEAT (cowir-main 38895), added by hand on top of this
script's output: a rise on the plains, a mossy boulder, a rock ledge, a raised street with steps. Rerunning this script alone
would take it away again; the finished PNGs in git are the source.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "assets/battle_backdrops/layered/w1_forest"
W, H, RAISE, FRAMES, FOOT = 320, 180, 12, 3, 44
BAYER = ((0, 8, 2, 10), (12, 4, 14, 6), (3, 11, 1, 9), (15, 7, 13, 5))
SHAFTS = ((118, 15, 0.45), (150, 22, 0.45), (196, 12, 0.45))  # x at the top, width, lean


def snes(c) -> tuple[int, int, int]:
    return tuple(min(248, max(0, int(v)) // 8 * 8) for v in c[:3])


def deep(still: Image.Image) -> Image.Image:
    still = still.convert("RGB")
    out = Image.new("RGB", (W, H))
    out.paste(still.crop((0, RAISE, W, H - FOOT)), (0, 0))
    foot = still.crop((0, H - FOOT, W, H)).resize((W, FOOT + RAISE), Image.Resampling.NEAREST)  # mostly behind the log strip
    out.paste(foot, (0, H - FOOT - RAISE))
    return out.point(lambda v: v // 8 * 8)


def shafts(base: Image.Image) -> Image.Image:
    out, src = Image.new("RGBA", (W * FRAMES, H)), base.load()
    px = out.load()
    for f in range(FRAMES):
        for x0, wide, lean in SHAFTS:
            for y in range(14, 108):
                left = x0 + int(y * lean)
                for x in range(left, left + wide):
                    edge = min(x - left, left + wide - 1 - x) / (wide / 2)
                    strength = 9.0 * min(1.0, edge * 1.6) * (1 - max(0, y - 70) / 45) * (1.0, 0.75, 0.5)[(f + x0) % 3]
                    if BAYER[y % 4][x % 4] < strength:
                        r, g, b = src[x, y]
                        if r + g + b > 210:  # light hangs in the mist, not on the bark
                            px[f * W + x, y] = (*snes((r + 24, g + 28, b + 16)), 255)
    return out


def fringe(base: Image.Image) -> Image.Image:
    out, src = Image.new("RGBA", (W * FRAMES, H)), base.load()
    px = out.load()
    for f, push in enumerate((0, 1, -1)):
        for y in range(30):
            for x in range(W):
                sx = min(W - 1, max(0, x + (push if (x // 9 + y // 7) % 2 else 0)))
                r, g, b = src[sx, y]
                if g >= r and g > b + 8:
                    px[f * W + x, y] = (r, g, b, 255)
    return out


if __name__ == "__main__":
    base = deep(Image.open(sys.argv[1]))
    base.save(OUT / "deep.png", optimize=True)
    shafts(base).save(OUT / "shafts.png", optimize=True)
    fringe(base).save(OUT / "fringe.png", optimize=True)
    layers = [{"texture": "deep.png"}, {"texture": "shafts.png", "frames": FRAMES, "fps": 1.0},
              {"texture": "fringe.png", "frames": FRAMES, "fps": 1.5}]
    (OUT / "layers.json").write_text(json.dumps({"size": [W, H], "layers": layers}, indent=1) + "\n")
