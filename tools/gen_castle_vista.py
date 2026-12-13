#!/usr/bin/env python3
"""Draw Castle Harmonia's distant skyline sprite for CastleVista (the after_cave "tell me what you see" pan).

STAND-IN, NOT ARTIST: hand-authored procedural pixel art (no image model, $0). struktured 2026-11-30 on the old
draw_rect castle: "its a joke". This draws a 16-bit (SNES / FF6 / Bravely Default) castle at the village's 1:1 pixel
density (building facades are 192px for 6 tiles): round towers shaded as cylinders lit from the upper left, coursed
brick, crenellations on corbels, conical slate roofs with shingle courses, gold finials, red pennants, arched windows,
a gatehouse with a portcullis, and a 1px dark outline like the village facades.

Writes two PNGs (palette-limited, nearest-neighbour safe):
    castle_harmonia_vista_hand.png          the castle, windows dark (day)
    castle_harmonia_vista_hand_windows.png  white where a window is, for the night glow CastleVista draws on top

Usage: python3 tools/gen_castle_vista.py [out_dir]   (default assets/sprites/vista)
"""
from __future__ import annotations
import math
import os
import sys
from PIL import Image

W, H = 300, 200
OY = 16  # headroom for the donjon pennant; layout below is authored on a 184-tall grid

# Ramps dark -> light. Stone is a cool grey-blue with a little haze baked in (it is miles off);
# roof is the village's slate blue (harmonia facades) pushed a touch more saturated so it reads at distance.
OUTLINE = (30, 30, 48)
STONE = [(58, 60, 82), (82, 86, 110), (110, 114, 140), (140, 144, 168), (172, 176, 196), (204, 206, 220)]
ROOF = [(30, 36, 78), (44, 54, 108), (62, 76, 142), (86, 104, 176), (120, 138, 204)]
GOLD = [(140, 96, 30), (214, 170, 60), (250, 226, 130)]
RED = [(110, 22, 34), (172, 36, 48), (222, 70, 72)]
WINDOW = (24, 24, 40)
WIN_SILL = (50, 50, 72)
WOOD = [(60, 38, 30), (96, 62, 42)]
IRON = (40, 40, 56)

img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
px = img.load()
win = Image.new("L", (W, H), 0)
wpx = win.load()


def put(x, y, c):
    y += OY
    if 0 <= x < W and 0 <= y < H:
        px[x, y] = (*c, 255)


def cyl_shade(t: float, ramp: list) -> int:
    """t in [-1, 1] across a cylinder; light from the upper left peaks at t=-0.45."""
    lum = 1.0 - 0.75 * abs(t + 0.45) ** 1.3
    if t > 0.55:
        lum -= 0.25
    return max(0, min(len(ramp) - 1, int(round(lum * (len(ramp) - 1)))))


def tower(cx, top, bottom, r, merlons=True):
    for y in range(top, bottom + 1):
        row = (y - top) // 4
        for x in range(cx - r, cx + r + 1):
            t = (x - cx) / r
            s = cyl_shade(t, STONE[1:5]) + 1
            if (y - top) % 4 == 3:
                s -= 1  # mortar course
            elif abs(t) < 0.8 and (x + row * 3) % 7 == 0:
                s -= 1  # head joint (skip near the rim, where the curve would bunch them)
            put(x, y, STONE[max(0, s)])
    if merlons:
        # corbelled parapet: 1px wider each side, a shadow course under it
        pt = top - 6
        for y in range(pt, top):
            for x in range(cx - r - 1, cx + r + 2):
                t = (x - cx) / (r + 1)
                s = cyl_shade(t, STONE[1:6]) + 1
                if y == top - 1:
                    s = 0 if x % 2 == 0 else 1  # corbel teeth
                put(x, y, STONE[min(5, s)])
        for x in range(cx - r - 1, cx + r + 2):
            if ((x - (cx - r - 1)) % 4) < 2:
                for y in range(pt - 3, pt):
                    t = (x - cx) / (r + 1)
                    put(x, y, STONE[min(5, cyl_shade(t, STONE[1:6]) + 1)])
        return pt
    return top


def cone(cx, base, r, h, flag=False, flag_dir=1):
    for y in range(base - h, base + 1):
        f = (y - (base - h)) / h
        w = f * (r + 0.5)
        course = (y - (base - h)) % 3 == 2
        for x in range(int(math.floor(cx - w)), int(math.ceil(cx + w)) + 1):
            t = 0.0 if w < 0.5 else (x - cx) / max(w, 0.5)
            s = cyl_shade(max(-1, min(1, t)), ROOF[1:]) + 1
            if course:
                s -= 1
            put(x, y, ROOF[max(0, min(len(ROOF) - 1, s))])
    # eave: dark drip line one wider than the cone foot
    for x in range(cx - r - 1, cx + r + 2):
        put(x, base + 1, ROOF[0])
    # finial
    apex = base - h
    put(cx, apex - 1, GOLD[1]); put(cx, apex - 2, GOLD[2]); put(cx, apex - 3, GOLD[1])
    if flag:
        for y in range(apex - 14, apex - 3):
            put(cx, y, IRON)
        put(cx, apex - 15, GOLD[2])
        # swallow-tailed pennant
        for i in range(12):
            span = 3 if i < 9 else (1 if i % 2 else 2)
            for j in range(span + (1 if i < 6 else 0)):
                y = apex - 14 + j + (1 if i > 7 and i % 2 else 0)
                c = RED[2] if j == 0 else (RED[1] if j < span else RED[0])
                put(cx + flag_dir * (i + 1), y, c)


def wall(x0, x1, top, bottom, merlon_w=3, gap=2):
    for y in range(top, bottom + 1):
        row = (y - top) // 4
        for x in range(x0, x1 + 1):
            s = 3
            if (y - top) % 4 == 3:
                s = 2
            elif (x + row * 4) % 8 == 0:
                s = 2
            if y - top < 2:
                s = 1  # shadow under the walkway lip
            put(x, y, STONE[s])
    # parapet with merlons
    for y in range(top - 3, top):
        for x in range(x0, x1 + 1):
            put(x, y, STONE[4 if y == top - 3 else 3])
    period = merlon_w + gap
    for x in range(x0, x1 + 1):
        if ((x - x0) % period) < merlon_w:
            for y in range(top - 6, top - 3):
                put(x, y, STONE[4 if (x - x0) % period == 0 else 3])


def window(x, y, w=2, h=5, arch=True):
    for yy in range(y, y + h):
        for xx in range(x, x + w):
            if arch and yy == y and w >= 3 and xx in (x, x + w - 1):
                continue
            put(xx, yy, WINDOW)
            wpx[xx, yy + OY] = 255
    for xx in range(x - (1 if w >= 3 else 0), x + w + (1 if w >= 3 else 0)):
        put(xx, y + h, WIN_SILL)


def gate(cx, bottom, w, h):
    x0 = cx - w // 2
    for y in range(bottom - h, bottom + 1):
        for x in range(x0, x0 + w):
            # round arch head
            dy = (bottom - h + w // 2) - y
            if dy > 0 and (x - cx + 0.5) ** 2 + dy ** 2 > (w / 2) ** 2:
                continue
            c = WOOD[0] if y > bottom - h // 2 else WINDOW
            if (x - x0) % 3 == 1 or (y - (bottom - h)) % 3 == 1:
                c = IRON  # portcullis lattice
            put(x, y, c)
    # voussoirs
    r = w / 2 + 1.2
    for a in range(0, 181, 6):
        x = int(round(cx - 0.5 + r * math.cos(math.radians(a))))
        y = int(round(bottom - h + w // 2 - r * math.sin(math.radians(a))))
        put(x, y, STONE[4] if a > 90 else STONE[2])


def outline():
    a = [[px[x, y][3] for x in range(W)] for y in range(H)]
    for y in range(H):
        for x in range(W):
            if a[y][x]:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                xx, yy = x + dx, y + dy
                if 0 <= xx < W and 0 <= yy < H and a[yy][xx]:
                    px[x, y] = (*OUTLINE, 255)
                    break


B = H - 1 - OY
CX = W // 2
# --- back: the donjon (tallest), then the two keep towers
t = tower(CX, 62, 140, 15)
cone(CX, t - 4, 17, 44, flag=True)
window(CX - 2, 78, 3, 7); window(CX - 2, 100, 3, 7)
for cx, d in ((CX - 48, -1), (CX + 48, 1)):
    t = tower(cx, 86, 150, 10)
    cone(cx, t - 4, 12, 30, flag=True, flag_dir=d)
    window(cx - 1, 100, 2, 6); window(cx - 1, 118, 2, 6)
# --- the keep hall between them, with a row of tall lancets
wall(CX - 38, CX + 38, 112, 168, merlon_w=3, gap=3)
for i in range(-3, 4):
    if i != 0:
        window(CX + i * 10 - 1, 124, 3, 9)
window(CX - 3, 122, 6 - 1, 11)
# --- curtain wall and the round corner towers
wall(14, W - 15, 148, B)
for cx, d in ((22, -1), (W - 23, 1)):
    t = tower(cx, 122, B, 13)
    cone(cx, t - 4, 15, 34, flag=True, flag_dir=d)
    window(cx - 1, 136, 2, 6); window(cx - 1, 156, 2, 6)
# buttress turrets on the curtain
for cx in (CX - 88, CX + 88):
    t = tower(cx, 138, B, 6)
    cone(cx, t - 4, 7, 18)
    window(cx, 150, 1, 4, arch=False)
# --- gatehouse
wall(CX - 20, CX + 20, 142, B, merlon_w=2, gap=2)
for cx in (CX - 20, CX + 20):
    t = tower(cx, 130, B, 6)
    cone(cx, t - 4, 7, 16)
gate(CX, B, 14, 22)
window(CX - 1, 148, 3, 6)
outline()

out = sys.argv[1] if len(sys.argv) > 1 else "assets/sprites/vista"
os.makedirs(out, exist_ok=True)
img.save(os.path.join(out, "castle_harmonia_vista_hand.png"))
m = Image.new("RGBA", (W, H), (0, 0, 0, 0))
m.putalpha(win)
mm = m.load()
for y in range(H):
    for x in range(W):
        if mm[x, y][3]:
            mm[x, y] = (255, 255, 255, 255)
m.save(os.path.join(out, "castle_harmonia_vista_hand_windows.png"))
cols = {px[x, y][:3] for x in range(W) for y in range(H) if px[x, y][3]}
print(f"castle {W}x{H}, {len(cols)} colours")
