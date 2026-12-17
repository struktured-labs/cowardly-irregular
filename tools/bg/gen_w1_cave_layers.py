#!/usr/bin/env python3
"""Draw the layered W1 cave battle backdrop (rock wall, glowing crystals, wall torches, stalactites, stone floor) at 320x180.

Same rules as gen_w1_plains_layers.py: 15-bit colours, binary alpha, Bayer dither for gradients, drawn at an integer
scale with nearest filtering by BattleBackground's layered loader. Crystals pulse and torches flicker over 3 frames.

Usage: tools/bg/gen_w1_cave_layers.py [--out DIR] [--seed N]
"""
import argparse
import json
import random
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_w1_plains_layers import BAYER4, H, W, blank, snes  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets/battle_backdrops/layered/w1_cave"
GROUND = 104  # the floor's top row, as in the forest: every fighter stands on stone
ROCK = [snes(*c) for c in [(16, 8, 24), (32, 24, 40), (48, 40, 64), (64, 56, 80), (88, 72, 104)]]
CRYSTAL = [snes(*c) for c in [(96, 48, 160), (152, 88, 216), (216, 176, 248)]]  # body, lit, glint
FLAME = [snes(*c) for c in [(200, 56, 24), (248, 152, 40), (248, 232, 136)]]
GLOW = snes(72, 48, 56)
STONE = [snes(*c) for c in [(40, 32, 48), (56, 48, 64), (72, 64, 88), (24, 16, 32)]]
TORCHES = [(58, 52), (262, 52)]


def wall(rng: random.Random) -> Image.Image:
    """The back wall: dark at the top and edges, a dithered lift toward the middle, with ledges and cracks."""
    im = Image.new("RGBA", (W, H), (*ROCK[0], 255))
    px = im.load()
    for y in range(H):
        for x in range(W):
            side = 1.0 - min(x, W - 1 - x) / (W / 2.0)  # 1 at the walls, 0 down the tunnel's middle
            t = max(0.0, min(1.0, 0.15 + 0.85 * side ** 1.6 - max(0, 40 - y) / 120.0)) * 3
            i = min(2, int(t))
            px[x, y] = (*(ROCK[i + 1] if (t - i) * 16 > BAYER4[y % 4][x % 4] else ROCK[i]), 255)
    for _ in range(26):  # ledges: a lit top edge over a shadowed underside
        x0, y0, w = rng.randrange(W), rng.randrange(20, GROUND - 6), rng.randint(10, 30)
        for x in range(x0, x0 + w):
            px[x % W, y0] = (*ROCK[3], 255)
            px[x % W, y0 + 1] = (*ROCK[0], 255)
    for _ in range(9):  # cracks wander downward
        x, y = rng.randrange(W), rng.randrange(10, 60)
        for _ in range(rng.randint(12, 30)):
            px[x % W, y] = (*ROCK[0], 255)
            y += 1
            x += rng.choice((-1, 0, 0, 1))
            if y >= GROUND:
                break
    for tx, ty in TORCHES:  # warm light pooled on the rock around each torch, dithered out
        for y in range(ty - 34, ty + 40):
            for x in range(tx - 34, tx + 35):
                d = ((x - tx) ** 2 + (y - ty) ** 2) ** 0.5 / 36.0
                if 0 <= x < W and 0 <= y < GROUND and d < 1 and (1 - d) * 20 > BAYER4[y % 4][x % 4]:
                    px[x, y] = (*GLOW, 255)
    return im


def crystals(frame: int) -> Image.Image:
    """Crystal clusters in the wall; the lit facet walks one step per frame, so they seem to pulse."""
    im = blank()
    px = im.load()
    rng = random.Random(41)
    for _ in range(9):
        cx, cy = rng.randrange(12, W - 12), rng.randrange(24, GROUND - 14)
        if any(abs(cx - tx) < 26 for tx, _ in TORCHES):
            continue
        for k, (dx, hgt) in enumerate([(-3, 6), (0, 10), (3, 7)]):
            lit = (k + frame) % 3 == 0
            for d in range(hgt):
                half = 1 if d < hgt - 2 else 0
                for x in range(cx + dx - half, cx + dx + half + 1):
                    c = CRYSTAL[1] if lit and x <= cx + dx else CRYSTAL[0]
                    px[x, cy - d + 10] = (*c, 255)
            if lit:
                px[cx + dx, cy - hgt + 11] = (*CRYSTAL[2], 255)
    return im


def torches(frame: int) -> Image.Image:
    """Two wall torches: an iron bracket and a flame whose tip and core shift each frame."""
    im = blank()
    px = im.load()
    for tx, ty in TORCHES:
        for y in range(ty, ty + 12):  # bracket
            px[tx, y] = (*STONE[3], 255)
            px[tx + 1, y] = (*STONE[3], 255)
        for x in range(tx - 2, tx + 4):
            px[x, ty] = (*STONE[2], 255)
        lean = (-1, 0, 1)[frame]
        for d in range(9 + (frame == 1)):  # flame, widest at the base
            half = max(0, 2 - d // 3)
            sway = lean if d > 4 else 0
            for x in range(tx - half + sway, tx + half + 2 + sway):
                c = FLAME[2] if d < 3 and abs(x - tx - 0.5 - sway) < 1 else (FLAME[1] if d < 6 else FLAME[0])
                px[x, ty - 1 - d] = (*c, 255)
    return im


def floor(rng: random.Random) -> Image.Image:
    """A packed stone floor: low contrast, so actors read over it, with a few rubble stones and a dark lip."""
    im = blank()
    px = im.load()
    for y in range(GROUND, H):
        for x in range(W):
            near = (y - GROUND) / float(H - GROUND)  # the back of the floor falls into shadow
            px[x, y] = (*(STONE[1] if near * 16 > BAYER4[y % 4][x % 4] + 2 else STONE[0]), 255)
    for x in range(W):
        px[x, GROUND] = (*STONE[2], 255)
        px[x, GROUND + 1] = (*STONE[3], 255)
    for _ in range(14):  # rubble
        x, y, r = rng.randrange(W), rng.randrange(GROUND + 6, H - 3), rng.randint(1, 3)
        for dx in range(-r, r + 1):
            px[(x + dx) % W, y] = (*STONE[2], 255)
            px[(x + dx) % W, y + 1] = (*STONE[3], 255)
    return im


def stalactites(rng: random.Random) -> Image.Image:
    """The ceiling's teeth across the top edge, lit on their left faces."""
    im = blank()
    px = im.load()
    for y in range(0, 6):
        for x in range(W):
            px[x, y] = (*ROCK[0], 255)
    x = 0
    while x < W:
        w, hgt = rng.randint(8, 18), rng.randint(10, 34)
        for d in range(hgt):
            half = int((w / 2) * (1 - d / hgt))
            for xx in range(x + w // 2 - half, x + w // 2 + half + 1):
                c = ROCK[3] if xx < x + w // 2 - half // 2 else (ROCK[2] if xx < x + w // 2 + half // 2 else ROCK[1])
                px[xx % W, 6 + d] = (*c, 255)
        x += w + rng.randint(0, 14)
    return im


def strip(frames: list) -> Image.Image:
    s = Image.new("RGBA", (W * len(frames), H), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        s.paste(f, (i * W, 0))
    return s


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--seed", type=int, default=9)
    a = ap.parse_args()
    rng = random.Random(a.seed)
    a.out.mkdir(parents=True, exist_ok=True)
    wall(rng).save(a.out / "wall.png")
    strip([crystals(f) for f in range(3)]).save(a.out / "crystals.png")
    strip([torches(f) for f in range(3)]).save(a.out / "torches.png")
    floor(rng).save(a.out / "floor.png")
    stalactites(rng).save(a.out / "stalactites.png")
    layers = {"size": [W, H], "layers": [
        {"texture": "wall.png"},
        {"texture": "crystals.png", "frames": 3, "fps": 1.2},
        {"texture": "torches.png", "frames": 3, "fps": 6.0},
        {"texture": "floor.png"},
        {"texture": "stalactites.png"},
    ]}
    (a.out / "layers.json").write_text(json.dumps(layers, indent=1) + "\n")
    for p in sorted(a.out.glob("*.png")):
        print(f"wrote {p.relative_to(a.out.parents[3])} {p.stat().st_size} B")


if __name__ == "__main__":
    main()
