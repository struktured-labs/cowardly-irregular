#!/usr/bin/env python3
"""Draw the sprite-strip layers of the proto_dash_slash prototype effect.

Each strip is SNES-style pixel art at its NATIVE size (the `frames` phase scales it up by an integer,
nearest-filtered): hard edges, binary alpha, colours taken only from flat steps of cowir's own ramps
(tools/vfx/ramps.py reads them out of FractalFX.PALETTES), so tools/vfx/check_strip.py can prove it.

Layers written (horizontal strips, one cell per frame):
  arc    the slash crescent sweeping across the target   steel core, void rim
  burst  the impact starburst on contact                  spark
  fade   the crescent's afterglow dissolving away         void, Bayer-dithered erosion

Usage: tools/vfx/gen_dash_slash_strips.py [--out DIR] [--take N]
"""
import argparse
import math
from pathlib import Path

from PIL import Image

import ramps

OUT = Path(__file__).resolve().parents[2] / "assets/vfx_proto"  # prototype root: outside the artist ledger
BAYER4 = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def _strip(cells: list) -> Image.Image:
    w, h = cells[0].size
    im = Image.new("RGBA", (w * len(cells), h), (0, 0, 0, 0))
    for i, c in enumerate(cells):
        im.paste(c, (i * w, 0))
    return im


def _crescent(w: int, h: int, a0: float, a1: float, thick: float, colours: list, head_bias: float) -> Image.Image:
    """A crescent band from angle a0 to a1 (degrees, screen space): thickest at the leading edge a1.

    colours = [core, body, rim, outline], hot to dark. Every pixel is one of them at alpha 255, or empty.
    """
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = im.load()
    cx, cy = w * 0.5, h * 0.62
    r_out = min(w * 0.46, h * 0.56)
    span = a1 - a0
    if abs(span) < 1e-3:
        return im
    for y in range(h):
        for x in range(w):
            dx, dy = x + 0.5 - cx, y + 0.5 - cy
            r = math.hypot(dx, dy)
            ang = math.degrees(math.atan2(dy, dx))
            u = (ang - a0) / span
            if not 0.0 <= u <= 1.0:
                continue
            band = thick * (0.25 + 0.75 * u ** head_bias)
            depth = r_out - r
            if depth < 0 or depth > band:
                continue
            f = depth / max(band, 1e-3)
            if f < 0.18:
                c = colours[0]
            elif f < 0.5:
                c = colours[1]
            elif f < 0.82:
                c = colours[2]
            else:
                c = colours[3]
            px[x, y] = c + (255,)
    return im


## The ramps each layer draws from; "fire" is Fire's own look (struktured 2026-12-16: the dash-slash on Ignis).
SCHEMES = {
    "slash": {"edge": "steel", "body": "void", "spark": "spark", "prefix": "dash_slash"},
    "fire": {"edge": "flame", "body": "ember", "spark": "fire", "prefix": "fire_slash"},
}
SCHEME = SCHEMES["slash"]


def arc_strip(pal: dict, frames: int = 6, w: int = 72, h: int = 48) -> Image.Image:
    steel = ramps.steps(SCHEME["edge"], 3, pal)
    void = ramps.steps(SCHEME["body"], 4, pal)
    colours = [steel[0], steel[1], void[1], void[3]]
    cells = []
    start, end = -10.0, -170.0  # right to left: the party stands right of what it cuts
    for i in range(frames):
        u = (i + 1) / frames
        lead = start + (end - start) * min(1.0, u * 1.25)
        tail = start + (end - start) * max(0.0, (u - 0.55) * 1.6)
        cells.append(_crescent(w, h, tail, lead, 9.0 + 3.0 * math.sin(u * math.pi), colours, 1.6))
    return _strip(cells)


def burst_strip(pal: dict, frames: int = 4, size: int = 40) -> Image.Image:
    spark = ramps.steps(SCHEME["spark"], 4, pal)
    cells = []
    c = size / 2
    for i in range(frames):
        im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        px = im.load()
        reach = c * (0.45 + 0.55 * (i + 1) / frames)
        core = c * 0.28 * (1.0 - i / frames)
        width = 2.2 - 0.4 * i
        for y in range(size):
            for x in range(size):
                dx, dy = x + 0.5 - c, y + 0.5 - c
                r = math.hypot(dx, dy)
                ang = math.atan2(dy, dx)
                spoke = min(abs(((ang + math.pi / 8) % (math.pi / 4)) - math.pi / 8) * r, 99)
                long_spoke = abs(math.sin(2 * ang)) < 0.2 or abs(math.cos(2 * ang)) < 0.2
                lim = reach if long_spoke else reach * 0.62
                if r <= core:
                    col = spark[0]
                elif r <= lim and spoke <= width * (1.0 - r / (lim + 1)) + 0.6:
                    col = spark[0] if r < lim * 0.4 else spark[1] if r < lim * 0.75 else spark[3]
                else:
                    continue
                if i == frames - 1 and (x + y) % 2:
                    continue  # last frame breaks up on a checker: the burst gutters out
                px[x, y] = col + (255,)
        cells.append(im)
    return _strip(cells)


def fade_strip(pal: dict, frames: int = 5, w: int = 72, h: int = 48) -> Image.Image:
    void = ramps.steps(SCHEME["body"], 4, pal)
    steel = ramps.steps(SCHEME["edge"], 3, pal)
    base = _crescent(w, h, -10.0, -170.0, 9.0, [steel[1], void[1], void[2], void[3]], 1.6)
    src = base.load()
    cells = []
    for i in range(frames):
        im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        px = im.load()
        keep = 16 - int(round(16 * (i + 1) / (frames + 1)))
        drift = i  # the afterglow drifts up a pixel per frame as it erodes
        for y in range(h):
            for x in range(w):
                p = src[x, y]
                if p[3] == 0 or BAYER4[y % 4][x % 4] >= keep:
                    continue
                ty = y - drift
                if ty < 0:
                    continue
                cool = [void[1], void[2], void[3]]
                col = p[:3] if i == 0 else cool[min(2, i // 2)] if p[:3] != void[3] else void[3]
                px[x, ty] = tuple(col) + (255,)
        cells.append(im)
    return _strip(cells)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--scheme", choices=sorted(SCHEMES), default="slash")
    args = ap.parse_args()
    global SCHEME
    SCHEME = SCHEMES[args.scheme]
    args.out.mkdir(parents=True, exist_ok=True)
    pal = ramps.load_palettes()
    for name, im in (("arc", arc_strip(pal)), ("burst", burst_strip(pal)), ("fade", fade_strip(pal))):
        p = args.out / f"{SCHEME['prefix']}_{name}.png"
        im.save(p)
        print(f"{p}  {im.size[0]}x{im.size[1]}")


if __name__ == "__main__":
    main()
