#!/usr/bin/env python3
"""Floor traps for the dragon caves, drawn at $0 for DungeonTraps.gd (cowir-overworld's spikes, darts and vents).

One picture pixel is one map pixel, like every other prop in assets/sprites/props/dungeon (a cell is 32x32).
Strips run left to right; every pixel is solid or empty and every colour is 15-bit.

  trap_spikes.png      96x32   3 frames: down, tips, up
  trap_dart_mouth.png  64x32   2 frames: at rest, glinting (centred, so it serves a wall on any side)
  trap_dart.png        22x9    1 frame, flying right; turn it by quarter turns for the other ways
  trap_vent.png        224x32  7 frames: 0 at rest, 1-2 warning (loop), 3-6 gas (loop)
    uv run --with pillow python tools/gen_floor_traps.py
"""
from __future__ import annotations

import math
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "assets/sprites/props/dungeon"
INK = (24, 16, 16)
STONE = [(56, 40, 40), (88, 64, 56), (120, 88, 72), (160, 120, 96)]
HOLE = (8, 8, 8)
STEEL = [(72, 72, 96), (120, 128, 152), (184, 192, 208), (248, 248, 248)]
BLOOD = (136, 32, 32)
WOOD = [(88, 48, 24), (144, 88, 40)]
FEATHER = [(136, 32, 32), (208, 64, 48)]
GAS = [(80, 88, 24), (128, 144, 32), (176, 192, 56), (224, 232, 136)]
HOT = (248, 224, 128)


def put(im, x, y, c):
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), tuple(v & 0xF8 for v in c) + (255,))


def box(im, x, y, w, h, c):
    for j in range(y, y + h):
        for i in range(x, x + w):
            put(im, i, j, c)


def plate(im):
    """A worn stone slab, lit from the upper left, set into the floor."""
    box(im, 2, 3, 28, 27, INK)
    box(im, 3, 4, 26, 25, STONE[1])
    box(im, 3, 4, 26, 1, STONE[3])
    box(im, 3, 4, 1, 25, STONE[2])
    box(im, 3, 28, 26, 1, STONE[0])
    box(im, 28, 5, 1, 24, STONE[0])
    for x, y in ((2, 3), (29, 3), (2, 29), (29, 29)):
        im.putpixel((x, y), (0, 0, 0, 0))
    for x, y in ((5, 7), (17, 6), (25, 17), (6, 18), (15, 27), (24, 26), (11, 16)):
        put(im, x, y, STONE[2])
        put(im, x + 1, y, STONE[0])


SOCKETS = [(8, 13), (16, 13), (24, 13), (8, 25), (16, 25), (24, 25)]


def spike(im, cx, foot, tall):
    """A four-sided steel point: light face left, dark face right, ink outside."""
    half = 3 if tall > 6 else 1
    for k in range(tall):                       # k counts down from the tip
        w = min(half, k * (half + 1) // tall)
        y = foot - tall + 1 + k
        for x in range(cx - w - 1, cx + w + 2):
            put(im, x, y, INK)
        for x in range(cx - w, cx + w + 1):
            put(im, x, y, STEEL[2] if x < cx else STEEL[3] if x == cx and k < tall * 2 // 3 else STEEL[1] if x <= cx + 1 else STEEL[0])
    put(im, cx, foot - tall, INK)


def spikes(state):
    im = Image.new("RGBA", (32, 32))
    plate(im)
    for cx, y in SOCKETS:
        box(im, cx - 3, y - 1, 7, 3, INK)
        box(im, cx - 2, y - 1, 5, 2, HOLE)
        box(im, cx - 2, y + 2, 5, 1, STONE[2])
    if state == 0:
        for cx, y in SOCKETS:                   # the points wait just inside
            put(im, cx, y, STEEL[1])
    for n, (cx, y) in enumerate(SOCKETS):
        if state == 1:
            spike(im, cx, y, 4)
        elif state == 2:
            spike(im, cx, y, 11)
            if n in (1, 3):                     # an old stain on two of them
                put(im, cx, y - 7, BLOOD)
                put(im, cx + 1, y - 6, BLOOD)
    return im


def mouth(glint):
    """A stone face with an open mouth."""
    im = Image.new("RGBA", (32, 32))
    for y in range(32):
        for x in range(32):
            d = math.hypot(x - 15.5, y - 15.5)
            if d <= 10.6:
                lit = (15.5 - x) + (15.5 - y)
                put(im, x, y, INK if d > 9.6 else STONE[3] if lit > 7 else STONE[2] if lit > -1 else STONE[1] if lit > -8 else STONE[0])
            if d <= 5.4:
                put(im, x, y, INK if d > 4.4 else HOLE)
    for a in range(4):                          # four rivets
        rx, ry = round(15.5 + 7.2 * math.cos(math.pi / 4 + a * math.pi / 2)), round(15.5 + 7.2 * math.sin(math.pi / 4 + a * math.pi / 2))
        put(im, rx, ry, INK)
    if glint:
        for x, y in ((15, 13), (16, 13), (14, 14), (17, 14), (15, 17), (16, 17), (14, 16), (17, 16), (13, 15), (18, 15)):
            put(im, x, y, STEEL[1])
        box(im, 14, 15, 4, 1, STEEL[3])
        box(im, 15, 14, 2, 3, STEEL[3])
        for x, y in ((15, 11), (16, 11), (15, 19), (16, 19), (11, 15), (20, 15)):
            put(im, x, y, HOT)
    else:
        box(im, 15, 15, 2, 2, STEEL[0])         # a dull point, far back
    return im


def dart():
    im = Image.new("RGBA", (22, 9))
    box(im, 2, 3, 14, 3, INK)
    box(im, 1, 4, 14, 1, WOOD[1])
    box(im, 9, 4, 2, 1, WOOD[0])
    for k in range(6):                          # two vanes, swept back from the shaft
        for d in range(1, 4):
            x = k + 3 - d
            if x < 8:
                put(im, x, 4 - d, INK if d == 3 or k == 5 else FEATHER[1])
                put(im, x, 4 + d, INK if d == 3 or k == 5 else FEATHER[0])
    for k in range(7):                          # the head
        w = max(0, 3 - k // 2)
        for y in range(4 - w, 5 + w):
            put(im, 15 + k, y, INK if abs(y - 4) == w and w else STEEL[3] if y < 4 else STEEL[2] if y == 4 else STEEL[1])
    return im


def grate(im):
    plate(im)
    box(im, 6, 8, 20, 17, INK)
    box(im, 7, 9, 18, 15, HOLE)
    for x in (9, 13, 17, 21):                   # iron bars
        box(im, x, 9, 2, 15, STEEL[0])
        box(im, x, 9, 1, 15, STEEL[1])
    box(im, 7, 16, 18, 1, STEEL[0])
    for x, y in ((8, 25), (14, 25), (21, 26), (10, 7)):   # stained by what comes out
        put(im, x, y, GAS[0])


def cloud(im, puffs):
    """Puffs melted into one bank of gas: shaded as a whole, its rim broken up in a checker so it reads as thin."""
    lit_at = {}
    for y in range(1, 31):
        for x in range(1, 31):
            best = max(1 - math.hypot((x - cx) / 1.25, y - cy) / r for cx, cy, r in puffs)
            if best > 0:
                lit_at[(x, y)] = best
    for (x, y), depth in lit_at.items():
        if depth < 0.34 and (x + y) % 2:
            continue
        rise = depth - lit_at.get((x - 1, y - 2), 0.0)     # brighter where the bank falls away up and left
        put(im, x, y, GAS[3] if rise > 0.42 and depth > 0.4 else GAS[2] if rise > 0.06 else GAS[1])


def vent(n):
    im = Image.new("RGBA", (32, 32))
    grate(im)
    if n in (1, 2):                             # wisps leaking between the bars
        for k, (x, y) in enumerate(((11, 20), (19, 16), (15, 23))):
            sway = (n + k) % 2
            for j, dx in enumerate((0, 1, 1, 0, -1, -1)):
                put(im, x + (dx if sway else -dx), y - j - 2 * sway, GAS[3 if j < 4 else 2])
                put(im, x + 1 + (dx if sway else -dx), y - j - 2 * sway, GAS[2 if j < 4 else 1])
    elif n >= 3:                                # billows, each climbing a quarter of its way a frame
        t = n - 3
        puffs = []
        for k, (x, off) in enumerate(((9, 0), (22, 1), (15, 2), (19, 3), (11, 2), (23, 3), (8, 1), (16, 0))):
            p = ((t + off) % 4) / 4.0
            puffs.append((x + 2.2 * math.sin(k + p * 6), 25 - p * 20, 5.8 - 3.0 * p))
        cloud(im, puffs)
    return im


def strip(frames):
    w, h = frames[0].size
    im = Image.new("RGBA", (w * len(frames), h))
    for i, f in enumerate(frames):
        im.paste(f, (i * w, 0))
    return im


def main():
    for name, im in {"trap_spikes": strip([spikes(s) for s in range(3)]), "trap_dart_mouth": strip([mouth(False), mouth(True)]),
                     "trap_dart": dart(), "trap_vent": strip([vent(n) for n in range(7)])}.items():
        im.save(OUT / f"{name}.png")
        solid = [p for p in im.get_flattened_data() if p[3]]
        assert all(p[3] == 255 and not any(v & 7 for v in p[:3]) for p in solid), name
        print(name, im.size, len(set(solid)), "colours")


if __name__ == "__main__":
    main()
