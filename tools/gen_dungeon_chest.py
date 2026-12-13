#!/usr/bin/env python3
"""Dungeon treasure chest, closed and open: a hand-drawn pixel pair that replaces the April objects/chest_*.png.

struktured 2026-11-30 (via cowir-main): "the treasure [chest, in dungeons] needs a sprite rework imho". The old pair
is a flat 18x17 box in a 32x32 cell from 79755f5aa, not artist work. This one is drawn here, $0, deterministic:
banded wood, iron straps, a gold lid rim and lock plate, a glint on the lid so it reads as loot in a dark cave,
and an open frame showing a heap of gold with a glow rising out of it.

Sizing: measured against the 48px party, not guessed. The fighter's overworld figure is 44 px tall (bbox 23x44 in its
48 cell). A chest stands about half a person, so the closed chest is 28x22 and the open one 28x27 with its lid up.
Both sit in the SAME 32x32 cell as the old pair, on the same bottom row (25) and centred, so TreasureChest's
centred Sprite2D and its collision do not move.

Palette: sampled from the artist's fighter/cleric/mage/rogue idle sheets (leather browns, buckle golds, steel greys).
Outputs (new files; the old objects/chest_*.png stay untouched, the manifest repoints prop_art chest_closed/_open):
  assets/sprites/props/chest/chest_closed.png
  assets/sprites/props/chest/chest_open.png
    uv run python tools/gen_dungeon_chest.py
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets/sprites/props/chest"
CELL = 32
X0, X1 = 2, 29          # chest spans x 2..29 (28 px)
BOTTOM = 25             # same bottom row as the old pair

# artist-sampled ramps
OUT = (34, 24, 20)                                       # outline, darker than the darkest leather
WOOD = [(55, 41, 35), (79, 53, 36), (111, 70, 43), (143, 86, 59), (187, 117, 71)]   # dark -> light
IRON = [(56, 54, 59), (89, 86, 82), (132, 126, 135), (190, 189, 195)]
GOLD = [(150, 98, 30), (234, 167, 44), (240, 191, 47), (246, 225, 51)]
GLINT = (255, 250, 228)
INSIDE = (30, 20, 18)


def _px(img: Image.Image, x: int, y: int, c: tuple) -> None:
    if 0 <= x < CELL and 0 <= y < CELL:
        img.putpixel((x, y), c + (255,))


def _body(img: Image.Image, top: int) -> None:
    """The box: planks with a lit upper half, two iron straps, a gold lock plate, outlined."""
    for y in range(top, BOTTOM + 1):
        for x in range(X0, X1 + 1):
            row = y - top
            shade = 3 if row <= 1 else 2 if row <= 5 else 1
            if (row + 1) % 4 == 0:
                shade = max(0, shade - 1)                    # plank seam
            _px(img, x, y, WOOD[shade])
    for sx in (X0 + 5, X1 - 5):                              # iron straps, lit on their left edge
        for y in range(top, BOTTOM + 1):
            _px(img, sx - 1, y, IRON[2])
            _px(img, sx, y, IRON[1])
            _px(img, sx + 1, y, IRON[0])
        for y in (top + 2, BOTTOM - 2):                      # rivets
            _px(img, sx, y, IRON[3])
    cx = (X0 + X1) // 2                                      # lock plate
    for y in range(top, top + 6):
        for x in range(cx - 2, cx + 3):
            _px(img, x, y, GOLD[2] if y < top + 2 else GOLD[1])
        _px(img, cx - 2, y, GOLD[0])
        _px(img, cx + 2, y, GOLD[0])
    _px(img, cx, top + 3, INSIDE)                            # keyhole
    _px(img, cx, top + 4, INSIDE)
    _px(img, cx - 1, top, GLINT)
    for x in range(X0, X1 + 1):                              # outline
        _px(img, x, BOTTOM, OUT)
    for y in range(top, BOTTOM + 1):
        _px(img, X0, y, OUT)
        _px(img, X1, y, OUT)
    for x in range(X0 + 1, X1):                              # ground shadow line under the box
        _px(img, x, BOTTOM - 1, WOOD[0])


def closed() -> Image.Image:
    img = Image.new("RGBA", (CELL, CELL))
    lid_top, lid_bot = BOTTOM - 21, BOTTOM - 13             # rows 4..12 dome, body 13..25
    for y in range(lid_top, lid_bot + 1):
        inset = {0: 4, 1: 2, 2: 1}.get(y - lid_top, 0)      # rounded dome
        for x in range(X0 + inset, X1 - inset + 1):
            row = y - lid_top
            shade = 4 if row <= 1 else 3 if row <= 4 else 2
            _px(img, x, y, WOOD[shade])
        _px(img, X0 + inset, y, OUT)
        _px(img, X1 - inset, y, OUT)
    for x in range(X0 + 4, X1 - 3):
        _px(img, x, lid_top, OUT)
    for sx in (X0 + 5, X1 - 5):                              # straps over the lid
        for y in range(lid_top + 1, lid_bot + 1):
            _px(img, sx - 1, y, IRON[3] if y <= lid_top + 2 else IRON[2])
            _px(img, sx, y, IRON[1])
            _px(img, sx + 1, y, IRON[0])
    for x in range(X0, X1 + 1):                              # gold rim where lid meets box
        _px(img, x, lid_bot, GOLD[1])
        _px(img, x, lid_bot - 1, GOLD[3] if X0 + 2 < x < X0 + 10 else GOLD[2])
    _px(img, X0, lid_bot, OUT)
    _px(img, X1, lid_bot, OUT)
    _body(img, lid_bot + 1)
    for (x, y) in ((X0 + 8, lid_top + 1), (X0 + 9, lid_top + 1), (X0 + 9, lid_top + 2),   # glint on the lid
                   (X0 + 8, lid_top + 2)):
        _px(img, x, y, GLINT)
    return img


def opened() -> Image.Image:
    img = Image.new("RGBA", (CELL, CELL))
    body_top = BOTTOM - 12                                   # same box as the closed one
    lid_top, lid_bot = 1, body_top - 4                       # the lid, tipped back, seen from inside
    for y in range(lid_top, lid_bot + 1):
        inset = 1 if y == lid_top else 0
        for x in range(X0 + 1 + inset, X1 - inset):
            _px(img, x, y, WOOD[0] if y > lid_top + 1 else WOOD[1])
        _px(img, X0 + 1 + inset, y, OUT)
        _px(img, X1 - 1 - inset, y, OUT)
    for x in range(X0 + 2, X1 - 1):
        _px(img, x, lid_top, OUT)
        _px(img, x, lid_bot, GOLD[1])
    for sx in (X0 + 5, X1 - 5):
        for y in range(lid_top + 1, lid_bot):
            _px(img, sx, y, IRON[1])
    # the open mouth: a dark interior band, then a heap of gold above the rim
    for y in range(lid_bot + 1, body_top):
        for x in range(X0 + 1, X1):
            _px(img, x, y, INSIDE)
        _px(img, X0, y, OUT)
        _px(img, X1, y, OUT)
    heap = [(X0 + 4, X1 - 4, body_top - 1), (X0 + 6, X1 - 6, body_top - 2), (X0 + 9, X1 - 9, body_top - 3)]
    for i, (a, b, y) in enumerate(heap):
        for x in range(a, b + 1):
            _px(img, x, y, GOLD[3] if (x + i) % 3 == 0 else GOLD[2] if (x + i) % 3 == 1 else GOLD[1])
    for x in range(X0, X1 + 1):                              # gold rim of the box
        _px(img, x, body_top, GOLD[2])
    _px(img, X0, body_top, OUT)
    _px(img, X1, body_top, OUT)
    _body(img, body_top + 1)
    # the glow rising out of it: sparkles above the heap
    for (x, y, c) in ((X0 + 11, body_top - 6, GLINT), (X0 + 17, body_top - 7, GOLD[3]), (X0 + 14, body_top - 9, GLINT),
                      (X0 + 8, body_top - 8, GOLD[3]), (X0 + 20, body_top - 5, GLINT), (X0 + 14, body_top - 5, GOLD[3])):
        _px(img, x, y, c)
    return img


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    closed().save(OUT_DIR / "chest_closed.png")
    opened().save(OUT_DIR / "chest_open.png")
    print(f"wrote {OUT_DIR.relative_to(ROOT)}/chest_closed.png and chest_open.png")


if __name__ == "__main__":
    main()
