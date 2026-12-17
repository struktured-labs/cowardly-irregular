#!/usr/bin/env python3
"""Draw the layered W1 forest battle backdrop (deep canopy, light shafts, trunks, leaf fringe, mossy floor) at 320x180.

Same rules as gen_w1_plains_layers.py: 15-bit colours, binary alpha, Bayer dither for gradients, drawn at an integer
scale with nearest filtering by BattleBackground's layered loader. The light shafts and the leaf fringe carry 3 frames.

Usage: tools/bg/gen_w1_forest_layers.py [--out DIR] [--seed N]
"""
import argparse
import json
import math
import random
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_w1_plains_layers import BAYER4, H, W, blank, snes  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets/battle_backdrops/layered/w1_forest"
DEEP = [snes(*c) for c in [(8, 24, 16), (16, 40, 24), (24, 56, 32), (40, 80, 40)]]
TRUNK = [snes(*c) for c in [(40, 32, 24), (64, 48, 32), (96, 72, 48), (24, 16, 16)]]  # shade, body, lit, crevice
LEAF = [snes(*c) for c in [(24, 64, 32), (40, 96, 40), (72, 136, 56), (16, 40, 24)]]
FLOOR = [snes(*c) for c in [(32, 64, 32), (40, 80, 40), (56, 104, 48), (72, 56, 40), (200, 64, 56), (232, 224, 208)]]
SHAFT = snes(96, 136, 72)
GROUND = 104  # the floor's top row: the party and the foes stand between native y 117 and 165, so all of them stand on moss


def deep(rng: random.Random) -> Image.Image:
    """The far wood: a dithered fall from near-black canopy to a lit green haze at the horizon, with far trunks."""
    im = Image.new("RGBA", (W, H), (*DEEP[0], 255))
    px = im.load()
    for y in range(H):
        t = max(0.0, min(1.0, (y - 14) / (GROUND - 14.0))) * (len(DEEP) - 1)
        i = min(len(DEEP) - 2, int(t))
        f = t - i
        for x in range(W):
            px[x, y] = (*(DEEP[i + 1] if f * 16 > BAYER4[y % 4][x % 4] else DEEP[i]), 255)
    for _ in range(14):  # far trunks, one flat shade darker than the haze behind them
        x0, w = rng.randrange(W), rng.randint(3, 6)
        for y in range(0, GROUND + 2):
            for x in range(x0, x0 + w):
                px[x % W, y] = (*DEEP[1], 255)
    return im


def shafts(frame: int) -> Image.Image:
    """Slanted light through the canopy: an ordered-dither stipple whose density shifts a step per frame."""
    im = blank()
    px = im.load()
    for cx, width, base in [(70, 14, 3), (150, 10, 2), (236, 18, 4)]:
        for y in range(10, GROUND + 6):
            off = int((y - 10) * 0.35)
            density = base + (frame if (y // 12) % 2 else 2 - frame)
            for x in range(cx + off - width // 2, cx + off + width // 2):
                if 0 <= x < W and BAYER4[y % 4][x % 4] < density:
                    px[x, y] = (*SHAFT, 255)
    return im


def trunks(rng: random.Random) -> Image.Image:
    im = blank()
    px = im.load()
    for x0, w in [(18, 22), (104, 16), (196, 26), (286, 18)]:
        x0 += rng.randint(-4, 4)
        for y in range(0, GROUND + 4):
            flare = max(0, (y - (GROUND - 10)) // 3)  # roots spread at the base
            for x in range(x0 - flare, x0 + w + flare):
                rel = (x - x0 + flare) / float(w + 2 * flare)
                c = TRUNK[2] if rel < 0.22 else (TRUNK[1] if rel < 0.7 else TRUNK[0])
                if (y + (x - x0) * 3) % 11 == 0 and 0.25 < rel < 0.8:
                    c = TRUNK[3]  # bark crevices
                px[x % W, y] = (*c, 255)
    return im


def fringe(frame: int) -> Image.Image:
    """Leaves hanging from the canopy's lower edge; each clump sways a pixel across the 3 frames."""
    im = blank()
    px = im.load()
    rng = random.Random(23)
    for y in range(0, 10):
        for x in range(W):
            px[x, y] = (*LEAF[3], 255)
    for _ in range(46):
        cx, depth = rng.randrange(W), rng.randint(8, 26)
        lean = (frame - 1) if rng.random() < 0.7 else 0
        for d in range(depth):
            half = max(1, int(5 * (1 - d / depth)) + 1)
            sway = lean if d > depth // 2 else 0
            for x in range(cx - half + sway, cx + half + sway):
                c = LEAF[2] if x < cx - half // 2 + sway else (LEAF[1] if d < depth - 3 else LEAF[0])
                px[x % W, 8 + d] = (*c, 255)
    return im


def floor(rng: random.Random) -> Image.Image:
    """The battlefield floor: low contrast moss, so the actors read over it, with roots and a few mushrooms."""
    im = blank()
    px = im.load()
    top = GROUND
    for y in range(top, H):
        for x in range(W):
            px[x, y] = (*(FLOOR[1] if (x // 4 + y // 2) % 5 else FLOOR[0]), 255)
    for x in range(W):
        px[x, top] = (*FLOOR[2], 255)
    for _ in range(7):  # roots crossing the floor
        x, y = rng.randrange(W), rng.randrange(top + 6, H - 4)
        for k in range(rng.randint(18, 40)):
            yy = y + int(2 * math.sin(k * 0.3))
            px[(x + k) % W, yy] = (*FLOOR[3], 255)
    for _ in range(5):  # red-capped mushrooms
        x, y = rng.randrange(W), rng.randrange(top + 4, H - 6)
        for dx in range(-2, 3):
            px[(x + dx) % W, y] = (*FLOOR[4], 255)
        px[x % W, y + 1] = (*FLOOR[5], 255)
        px[x % W, y + 2] = (*FLOOR[5], 255)
    return im


def strip(frames: list) -> Image.Image:
    s = Image.new("RGBA", (W * len(frames), H), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        s.paste(f, (i * W, 0))
    return s


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--seed", type=int, default=5)
    a = ap.parse_args()
    rng = random.Random(a.seed)
    a.out.mkdir(parents=True, exist_ok=True)
    deep(rng).save(a.out / "deep.png")
    strip([shafts(f) for f in range(3)]).save(a.out / "shafts.png")
    trunks(rng).save(a.out / "trunks.png")
    strip([fringe(f) for f in range(3)]).save(a.out / "fringe.png")
    floor(rng).save(a.out / "floor.png")
    layers = {"size": [W, H], "layers": [
        {"texture": "deep.png"},
        {"texture": "shafts.png", "frames": 3, "fps": 1.0},
        {"texture": "trunks.png"},
        {"texture": "floor.png"},
        {"texture": "fringe.png", "frames": 3, "fps": 1.5},
    ]}
    (a.out / "layers.json").write_text(json.dumps(layers, indent=1) + "\n")
    for p in sorted(a.out.glob("*.png")):
        print(f"wrote {p.relative_to(a.out.parents[3])} {p.stat().st_size} B")


if __name__ == "__main__":
    main()
