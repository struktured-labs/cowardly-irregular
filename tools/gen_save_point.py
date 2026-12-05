#!/usr/bin/env python3
"""The save crystal, drawn at $0 (art sweep item 3: SavePoint.gd paints a soft blue diamond in code, the same one in every
village, cave and interior; it showed as a flat lozenge beside the drawn props in the Fire cave frames of 2026-12-01).

  assets/sprites/props/save/save_crystal.png   6 x 32x32  a faceted crystal hovering over a stone seat, looping:
                                               a light band runs down its facets, it bobs one pixel, a glint turns.
The frame is SavePoint's own 32x32 and the crystal is centred as the painted diamond was, so the collision circle, the
prompt offset and the pulse (SavePoint._process modulates the sprite) all stay as they are.
    uv run python tools/gen_save_point.py
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/sprites/props/save/save_crystal.png"
FRAMES = 6
INK = (14, 22, 62)
BLUE = [(30, 58, 150), (58, 104, 206), (98, 158, 240), (150, 204, 255), (226, 242, 255)]     # deep -> white
STONE = [(46, 44, 56), (78, 76, 92), (114, 112, 130), (156, 154, 170)]
GLOW = (120, 180, 255)
BOB = [0, 0, -1, -1, -1, 0]


def _put(im, x, y, c, a=255):
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), tuple(c) + (a,))


def _half_width(y: int, top: int, bot: int) -> int:
    """A long hexagon: a point, a straight shaft, a point."""
    if y < top or y > bot:
        return -1
    return min(5, y - top, bot - y)


def frame(k: int) -> Image.Image:
    im = Image.new("RGBA", (32, 32))
    for y in (27, 28, 29):                                   # the seat: a low stone ring
        w = 9 if y == 28 else 7
        for x in range(16 - w, 16 + w):
            edge = x in (16 - w, 16 + w - 1)
            _put(im, x, y, STONE[0] if edge or y == 29 else STONE[3] if y == 27 and x < 16 else STONE[2] if y == 27 else STONE[1])
    for x in range(12, 20):                                  # the glow it throws on its seat
        _put(im, x, 27, GLOW, 150 if k in (2, 3, 4) else 90)
    top, bot = 3 + BOB[k], 24 + BOB[k]
    band = top + 2 + (k * (bot - top - 3)) // (FRAMES - 1)   # the light band's row this frame
    for y in range(top, bot + 1):
        hw = _half_width(y, top, bot)
        for x in range(16 - hw, 16 + hw):
            left = x < 14
            mid = 14 <= x < 17
            c = BLUE[3] if left else BLUE[2] if mid else BLUE[1]
            if x >= 16 + hw - 2 and hw >= 3:
                c = BLUE[0]                                  # the shaded right facet
            if y == band and hw >= 2:
                c = BLUE[4] if left else BLUE[3] if mid else BLUE[2]         # the band of light, brightest on the lit facet
            elif abs(y - band) == 1 and hw >= 2 and left:
                c = BLUE[4]
            _put(im, x, y, c)
        if hw >= 3:
            _put(im, 14, y, BLUE[4] if abs(y - band) <= 3 else BLUE[3])      # the lit ridge between facets
    for y in range(top - 1, bot + 2):                        # outline
        for x in range(8, 24):
            if im.getpixel((x, y))[3] == 0 and y < 27:
                if any(0 <= x + dx < 32 and 0 <= y + dy < 32 and im.getpixel((x + dx, y + dy))[:3] in [tuple(b) for b in BLUE]
                       and im.getpixel((x + dx, y + dy))[3] == 255 for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    _put(im, x, y, INK)
    gx, gy = [(11, 8), (10, 9), (11, 8), (21, 15), (22, 16), (21, 15)][k]    # a glint that turns from one shoulder to the other
    gy += BOB[k]
    for dx, dy in ((0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)):
        if (dx, dy) == (0, 0) or k in (1, 4):
            _put(im, gx + dx, gy + dy, BLUE[4])
    return im


def main() -> None:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    strip = Image.new("RGBA", (32 * FRAMES, 32))
    for k in range(FRAMES):
        strip.alpha_composite(frame(k), (k * 32, 0))
    strip.save(OUT)
    print("wrote", OUT.relative_to(ROOT), strip.size, f"{FRAMES} frames")


if __name__ == "__main__":
    main()
