#!/usr/bin/env python3
"""Draw the sprite strips of proto_fire_take3, Fire's flashier take 3 (struktured 2026-12-16).

SNES-style pixel art at native size, scaled by an integer in game: hard edges, binary alpha, colours only
from flat steps of cowir's own ramps (tools/vfx/ramps.py), so tools/vfx/check_strip.py can prove it.

  pillar  a flame column that grows, roars on the hit and dies down; bright bands rise through it frame
          by frame, which is palette cycling baked into the cells (FractalFX has no cycling kind)   fire, flame
  fade    the ember smudge left behind, dissolving through an ordered 4x4 Bayer threshold              ember

Usage: tools/vfx/gen_fire_take3_strips.py [--out DIR]
"""
import argparse
import math
from pathlib import Path

from PIL import Image

import ramps

OUT = Path(__file__).resolve().parents[2] / "assets/vfx_proto"  # prototype root: outside the artist ledger
BAYER4 = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
## Per frame: how tall and how wide the pillar stands (1.0 = the full cell). Frame 2 is the hit.
HEIGHT = [0.35, 0.72, 1.0, 0.96, 0.86, 0.7, 0.5, 0.3]
WIDTH = [0.55, 0.85, 1.0, 0.97, 0.88, 0.74, 0.58, 0.42]


def _strip(cells: list) -> Image.Image:
    w, h = cells[0].size
    im = Image.new("RGBA", (w * len(cells), h), (0, 0, 0, 0))
    for i, c in enumerate(cells):
        im.paste(c, (i * w, 0))
    return im


def _pillar_cell(frame: int, hot: list, rim: tuple, w: int, h: int) -> Image.Image:
    """One flame column. hot = the fire ramp's 4 steps, white-hot to dark; rim = the flame ramp's darkest."""
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = im.load()
    top = HEIGHT[frame] * (h - 2)
    half_max = WIDTH[frame] * (w * 0.5 - 1)
    cx = w * 0.5
    for y in range(h):
        up = h - 1 - y
        if up > top:
            continue
        v = up / max(top, 1.0)
        ## Tongues: each edge licks on its own phase, wilder toward the top, and the column sways.
        body = half_max * (1.0 - v ** 1.4)
        lick = 0.12 + 0.38 * v
        left = body * (1.0 + lick * math.sin(up * 0.37 + frame * 2.3))
        right = body * (1.0 + lick * math.sin(up * 0.29 - frame * 1.7 + 1.3))
        sway = half_max * 0.18 * v * math.sin(frame * 1.1 + up * 0.11)
        if max(left, right) < 0.6:
            continue
        for x in range(w):
            dx = x + 0.5 - cx - sway
            half = left if dx < 0 else right
            if half < 0.6:
                continue
            d = abs(dx) / half
            if d > 1.0:
                continue
            heat = 1.0 - max(d, v * 0.9)
            idx = 3 - min(3, int(heat * 4.0))
            ## The cycle: inside the core, a hot band rises one row-group per frame (heat surging up).
            if idx in (1, 2) and d < 0.6 and ((up // 5) - frame) % 4 == 0:
                idx -= 1
            px[x, y] = (*(rim if d > 0.86 else hot[idx]), 255)
    return im


def pillar_strip(frames: int = 8, w: int = 40, h: int = 64) -> Image.Image:
    hot = ramps.steps("fire", 4)
    rim = ramps.steps("flame", 4)[3]
    return _strip([_pillar_cell(f, hot, rim, w, h) for f in range(frames)])


def fade_strip(frames: int = 6, w: int = 40, h: int = 24) -> Image.Image:
    cols = ramps.steps("ember", 4)
    cells = []
    for f in range(frames):
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        px = im.load()
        keep = 16.0 * (1.0 - f / frames)  # Bayer threshold: fewer pixels survive each frame
        for y in range(h):
            for x in range(w):
                dx, dy = (x + 0.5 - w * 0.5) / (w * 0.5), (y + 0.5 - h * 0.7) / (h * 0.5)
                r = math.hypot(dx, dy)
                if r > 1.0 or BAYER4[y % 4][x % 4] >= keep:
                    continue
                px[x, y] = (*cols[min(3, int(r * 3.0) + (1 if f >= 3 else 0))], 255)
        cells.append(im)
    return _strip(cells)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", type=Path, default=OUT)
    a = ap.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    for name, im in (("pillar", pillar_strip()), ("fade", fade_strip())):
        p = a.out / f"fire3_{name}.png"
        im.save(p)
        print(f"wrote {p} {im.size[0]}x{im.size[1]}")


if __name__ == "__main__":
    main()
