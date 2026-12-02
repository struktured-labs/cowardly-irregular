#!/usr/bin/env python3
"""Dungeon keys and the doors they open, drawn at $0 to replace DungeonMechanics.gd's procedural placeholders (art sweep
item 11; the Fire cave rebuild gave them a job: cowir-overworld 29847 put a Big Key and a great door on floors 3-5).

Until now the Big Key was the small key scaled 1.5x and tinted, and the great door the plain door tinted, so the pair the
whole cave turns on looked like a recolour. Here each is its own drawing and the pairs match: brass key / brass lock, and a
red-jewelled Big Key / the same jewel in the great door's lock.

  assets/sprites/props/dungeon/small_key.png    16x26  brass key, round bow (replaces _key_texture)
  assets/sprites/props/dungeon/big_key.png      24x34  heavy gold key, horned bow around a red jewel, three-tooth bit
  assets/sprites/props/dungeon/locked_door.png  32x32  bound plank door, brass lock plate (replaces _door_texture)
  assets/sprites/props/dungeon/great_door.png   32x32  dark iron double door, gold frame, the jewel lock
  assets/sprites/props/dungeon/timed_plate.png  26x26  stone plate with a lit hourglass (replaces _timed_plate_texture)
  assets/sprites/props/dungeon/barrier.png      32x32  iron portcullis, hot points (replaces _barrier_texture)
  assets/sprites/props/dungeon/lever_off/_on.png 28x28 lever on a stone base, red knob left / green knob right (_lever_texture)
    uv run python tools/gen_dungeon_keys.py
"""
from __future__ import annotations

import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/sprites/props/dungeon"
INK = (40, 24, 8)
BRASS = [(122, 82, 22), (184, 132, 40), (232, 188, 72), (255, 236, 150)]      # dark -> highlight
GOLD = [(140, 86, 14), (214, 150, 30), (250, 204, 62), (255, 246, 176)]
GEM = [(110, 12, 20), (196, 32, 36), (255, 110, 90), (255, 220, 200)]
WOOD = [(70, 42, 22), (104, 64, 32), (132, 86, 44)]
IRON = [(34, 34, 42), (58, 58, 70), (92, 92, 108), (138, 138, 152)]


def _put(im, x, y, c):
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), tuple(c) + (255,))


def _outline(im, ink=INK):
    src = im.copy()
    for y in range(im.height):
        for x in range(im.width):
            if src.getpixel((x, y))[3]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                q = (x + dx, y + dy)
                if 0 <= q[0] < im.width and 0 <= q[1] < im.height and src.getpixel(q)[3]:
                    _put(im, x, y, ink)
                    break


def _ring(im, cx, cy, r_out, r_in, ramp):
    """A ring lit from the upper left."""
    for y in range(im.height):
        for x in range(im.width):
            d = math.hypot(x - cx, y - cy)
            if r_in < d <= r_out:
                lit = (cx - x) + (cy - y)
                _put(im, x, y, ramp[3] if lit > r_out * 0.9 else ramp[2] if lit > -1 else ramp[1] if lit > -r_out else ramp[0])


def small_key() -> Image.Image:
    im = Image.new("RGBA", (16, 26))
    _ring(im, 7.5, 6.5, 5.0, 2.2, BRASS)
    for y in range(11, 24):                      # shaft, lit on its left
        _put(im, 7, y, BRASS[2])
        _put(im, 8, y, BRASS[1])
    for y in (12, 13):                           # collar under the bow
        for x in (6, 9):
            _put(im, x, y, BRASS[1])
    for y, w in ((18, 2), (19, 2), (22, 3), (23, 3)):   # two teeth
        for x in range(9, 9 + w):
            _put(im, x, y, BRASS[2] if y % 2 == 0 else BRASS[0])
    _outline(im)
    return im


def big_key() -> Image.Image:
    im = Image.new("RGBA", (24, 34))
    cx = 11.5
    _ring(im, cx, 9.5, 7.5, 4.2, GOLD)
    for k, (dx, dy) in enumerate(((-6, -7), (-7, -8), (-8, -8), (6, -7), (7, -8), (8, -8))):   # two horns on the bow
        _put(im, round(cx + dx), round(9.5 + dy), GOLD[2 if k < 3 else 1])
        _put(im, round(cx + dx), round(9.5 + dy) + 1, GOLD[1])
    for y in range(7, 13):                        # the jewel, a faceted lozenge
        half = 2 - abs(y - 9.5) // 1.5
        for x in range(int(cx - half), int(cx + half) + 2):
            _put(im, x, y, GEM[3] if (x, y) == (11, 8) else GEM[2] if x <= 11 and y <= 9 else GEM[1] if y <= 10 else GEM[0])
    for y in range(16, 32):                       # a thick shaft
        _put(im, 10, y, GOLD[3] if y < 20 else GOLD[2])
        _put(im, 11, y, GOLD[2])
        _put(im, 12, y, GOLD[1])
        _put(im, 13, y, GOLD[0])
    for y in (17, 18, 20):                        # collar bands
        for x in range(8, 16):
            _put(im, x, y, GOLD[1] if y != 18 else GOLD[3] if x < 11 else GOLD[2])
    for y0, w in ((23, 4), (26, 3), (29, 5)):     # three-tooth bit
        for y in (y0, y0 + 1):
            for x in range(14, 14 + w):
                _put(im, x, y, GOLD[2] if y == y0 else GOLD[0])
    _outline(im)
    return im


def locked_door() -> Image.Image:
    im = Image.new("RGBA", (32, 32))
    for y in range(32):
        for x in range(32):
            plank = x // 6
            c = WOOD[0] if x % 6 == 0 or x in (0, 31) or y in (0, 31) else WOOD[2] if (x % 6 == 1 and y % 9 != 4) else WOOD[1]
            if (x * 7 + y * 3 + plank * 5) % 29 == 0:
                c = WOOD[0]                       # grain flecks
            _put(im, x, y, c)
    for y0 in (5, 24):                            # two iron straps with rivets
        for x in range(1, 31):
            _put(im, x, y0, IRON[2])
            _put(im, x, y0 + 1, IRON[1])
            _put(im, x, y0 + 2, IRON[0])
        for x in (3, 15, 28):
            _put(im, x, y0, IRON[3])
    for y in range(11, 21):                       # brass lock plate
        for x in range(11, 21):
            edge = x in (11, 20) or y in (11, 20)
            _put(im, x, y, BRASS[0] if edge and (x == 20 or y == 20) else BRASS[3] if edge else BRASS[2] if x < 15 else BRASS[1])
    for x, y in ((15, 13), (16, 13), (14, 14), (15, 14), (16, 14), (17, 14), (15, 15), (16, 15), (15, 16), (16, 16), (15, 17), (16, 17)):
        _put(im, x, y, (16, 10, 6))               # keyhole
    return im


def great_door() -> Image.Image:
    im = Image.new("RGBA", (32, 32))
    for y in range(32):
        for x in range(32):
            leaf_x = x if x < 16 else 31 - x      # two mirrored leaves
            c = IRON[1]
            if leaf_x in (2, 3) or y in (2, 3, 28, 29):
                c = IRON[2] if (leaf_x == 2 or y in (2, 28)) else IRON[0]      # a raised panel border
            if leaf_x == 15:
                c = IRON[0]                       # the seam between the leaves
            if (x * 5 + y * 11) % 31 == 0:
                c = IRON[0]                       # pitting
            _put(im, x, y, c)
    for i in range(32):                           # gold frame
        for x, y in ((i, 0), (i, 31), (0, i), (31, i)):
            _put(im, x, y, GOLD[1] if (x == 0 or y == 0) else GOLD[0])
    for x in (4, 27):                             # studs down each leaf
        for y in (6, 12, 19, 25):
            _put(im, x, y, GOLD[3])
            _put(im, x + 1, y, GOLD[1])
            _put(im, x, y + 1, GOLD[1])
            _put(im, x + 1, y + 1, GOLD[0])
    for y in range(32):                           # the lock: a gold boss across the seam holding the Big Key's jewel
        for x in range(32):
            d = math.hypot(x - 15.5, y - 15.5)
            if d <= 7.2:
                lit = (15.5 - x) + (15.5 - y)
                _put(im, x, y, GOLD[3] if d > 6.2 and lit > 4 else GOLD[0] if d > 6.2 else GOLD[2] if lit > 0 else GOLD[1])
            if d <= 3.6:
                _put(im, x, y, GEM[3] if (x, y) in ((14, 13), (14, 14)) else GEM[2] if x <= 15 and y <= 15 else GEM[1] if y <= 16 else GEM[0])
    for x, y in ((15, 15), (16, 15), (15, 16), (16, 16), (15, 17), (16, 17), (15, 18), (16, 18)):
        _put(im, x, y, (20, 4, 8))                # keyhole cut into the jewel
    return im


STONE = [(52, 44, 42), (84, 72, 66), (118, 102, 92), (150, 134, 120)]
HOT = [(150, 40, 24), (226, 104, 30), (252, 190, 60), (255, 240, 170)]
KNOB = {False: [(140, 36, 30), (214, 70, 50), (255, 150, 120)], True: [(40, 110, 44), (88, 190, 80), (190, 250, 160)]}


def timed_plate() -> Image.Image:
    """A bevelled stone plate with an hourglass cut into it, the sand lit: it opens a gate only for a while."""
    im = Image.new("RGBA", (26, 26))
    for y in range(26):
        for x in range(26):
            rim = min(x, y, 25 - x, 25 - y)
            c = STONE[3] if rim < 2 and (x < 2 or y < 2) else STONE[0] if rim < 2 else STONE[1] if rim == 2 else STONE[2]
            if rim > 2 and (x * 5 + y * 9) % 19 == 0:
                c = STONE[1]
            _put(im, x, y, c)
    for y in range(6, 20):                          # hourglass: two triangles meeting at the waist
        half = abs(y - 12.5)
        w = int(round(half * 0.8)) + 1
        for x in range(13 - w, 13 + w):
            edge = x in (13 - w, 13 + w - 1)
            upper = y < 13
            sand = (upper and y >= 9) or (not upper and y >= 17)
            _put(im, x, y, STONE[0] if edge else HOT[2 if upper else 1] if sand else (24, 18, 18))
    for x in range(8, 18):                          # caps
        _put(im, x, 5, STONE[0])
        _put(im, x, 20, STONE[0])
    _put(im, 12, 14, HOT[3])                        # a falling grain
    _put(im, 12, 15, HOT[2])
    return im


def barrier() -> Image.Image:
    """An iron portcullis filling its cell: five bars and two cross-straps, the points glowing from the heat below."""
    im = Image.new("RGBA", (32, 32))
    for bx in (3, 9, 15, 21, 27):
        for y in range(0, 31):
            _put(im, bx, y, IRON[3] if y < 2 else IRON[2])
            _put(im, bx + 1, y, IRON[1])
        for k, c in enumerate((HOT[1], HOT[2])):    # a spear point at the foot, hot
            _put(im, bx, 29 + k, c)
            _put(im, bx + 1, 29 + k, HOT[0] if k == 0 else HOT[1])
    for y0 in (6, 20):
        for x in range(1, 31):
            _put(im, x, y0, IRON[3])
            _put(im, x, y0 + 1, IRON[1])
            _put(im, x, y0 + 2, IRON[0])
        for bx in (3, 9, 15, 21, 27):               # a rivet where each bar crosses
            _put(im, bx, y0 + 1, GOLD[2])
    _outline(im, (16, 14, 20))
    return im


def lever(thrown: bool) -> Image.Image:
    """A lever on a stone base; the arm leans left with a red knob until thrown, then right with a green one."""
    im = Image.new("RGBA", (28, 28))
    for y in range(20, 27):                         # the base, a bevelled block with a slot
        for x in range(5, 23):
            c = STONE[3] if y == 20 else STONE[0] if y == 26 or x == 22 else STONE[1] if x == 5 else STONE[2]
            _put(im, x, y, c)
    for x in range(10, 18):
        _put(im, x, 21, (24, 18, 18))
    px, py = 13.5, 21.0
    ang = math.radians(-50 if thrown else -130)
    for t in range(0, 15):                          # the arm, two pixels thick, lit on top
        x = px + math.cos(ang) * t
        y = py + math.sin(ang) * t
        _put(im, round(x), round(y), IRON[3])
        _put(im, round(x), round(y) + 1, IRON[1])
    kx, ky = px + math.cos(ang) * 16, py + math.sin(ang) * 16
    k = KNOB[thrown]
    for y in range(28):
        for x in range(28):
            d = math.hypot(x - kx, y - ky)
            if d <= 3.2:
                _put(im, x, y, k[2] if (kx - x) + (ky - y) > 2 else k[1] if (kx - x) + (ky - y) > -2 else k[0])
    _outline(im, (20, 16, 18))
    return im


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name, fn in (("small_key", small_key), ("big_key", big_key), ("locked_door", locked_door), ("great_door", great_door),
                     ("timed_plate", timed_plate), ("barrier", barrier), ("lever_off", lambda: lever(False)), ("lever_on", lambda: lever(True))):
        fn().save(OUT / f"{name}.png")
        print("wrote", (OUT / f"{name}.png").relative_to(ROOT), fn().size)


if __name__ == "__main__":
    main()
