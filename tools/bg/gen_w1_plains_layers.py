#!/usr/bin/env python3
"""Draw the layered W1 plains battle backdrop (sky, far range, clouds, hills, ground) at native 320x180.

SNES-style: every colour sits on the 15-bit grid (multiples of 8), hard edges, binary alpha, ordered 4x4 Bayer dither
for gradients. The game draws each layer at an integer scale with nearest filtering (BattleBackground layered loader).
Clouds tile horizontally so the layer can drift; the grass layer carries 3 frames for a slow sway.

Usage: tools/bg/gen_w1_plains_layers.py [--out DIR] [--seed N]
"""
import argparse
import json
import math
import random
from pathlib import Path

from PIL import Image

W, H = 320, 180
OUT = Path(__file__).resolve().parents[2] / "assets/battle_backdrops/layered/w1_plains"
BAYER4 = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def snes(r: int, g: int, b: int) -> tuple:
    """Round to the SNES 15-bit grid."""
    return tuple(min(248, int(round(v / 8.0)) * 8) for v in (r, g, b))


SKY = [snes(*c) for c in [(56, 88, 160), (72, 104, 176), (96, 128, 192), (128, 160, 208), (168, 192, 224), (208, 224, 240)]]
RANGE = [snes(*c) for c in [(88, 104, 144), (112, 128, 168), (232, 240, 248)]]  # far rock, lit rock, snow
HILL = [snes(*c) for c in [(40, 88, 48), (56, 112, 56), (80, 136, 64), (24, 64, 32)]]  # shade, body, lit, tree dark
GROUND = [snes(*c) for c in [(64, 112, 48), (72, 120, 56), (56, 96, 40), (120, 104, 72), (96, 80, 56)]]  # grass x3, path x2
CLOUD = [snes(*c) for c in [(240, 248, 248), (200, 216, 232), (160, 184, 216)]]


def blank() -> Image.Image:
    return Image.new("RGBA", (W, H), (0, 0, 0, 0))


def sky() -> Image.Image:
    im = Image.new("RGBA", (W, H), (*SKY[0], 255))
    px = im.load()
    horizon = 118
    for y in range(H):
        t = min(1.0, y / horizon) * (len(SKY) - 1)
        i = min(len(SKY) - 2, int(t))
        f = t - i
        for x in range(W):
            px[x, y] = (*(SKY[i + 1] if f * 16 > BAYER4[y % 4][x % 4] else SKY[i]), 255)
    return im


def ridge(rng: random.Random, base: float, amp: float, freqs: list) -> list:
    phases = [rng.random() * math.tau for _ in freqs]
    return [base - amp * sum(math.sin(x * f + p) / (k + 1) for k, (f, p) in enumerate(zip(freqs, phases))) for x in range(W)]


def far_range(rng: random.Random) -> Image.Image:
    im = blank()
    px = im.load()
    top = ridge(rng, 92, 14, [0.031, 0.077, 0.19])
    for x in range(W):
        peak = top[x]
        for y in range(int(peak), 140):  # runs down behind the hills, so no sky shows between them
            depth = y - peak
            lit = (top[min(W - 1, x + 3)] - top[max(0, x - 3)]) > 1.0  # faces that rise to the right catch the light
            c = RANGE[2] if depth < 3 and peak < 84 else (RANGE[1] if lit else RANGE[0])
            px[x, y] = (*c, 255)
    return im


def cloud_puff(px, cx: int, cy: int, w: int, h: int) -> None:
    for y in range(cy - h, cy + h + 1):
        for x in range(cx - w, cx + w + 1):
            dx, dy = (x - cx) / w, (y - cy) / h
            r = dx * dx + dy * dy * 1.6
            if r > 1.0 or y < 0 or y >= H:
                continue
            c = CLOUD[0] if dy < -0.15 else (CLOUD[1] if dy < 0.45 else CLOUD[2])
            px[x % W, y] = (*c, 255)  # wraps, so the layer tiles when it drifts


def clouds(rng: random.Random) -> Image.Image:
    im = blank()
    px = im.load()
    for _ in range(5):
        cx, cy = rng.randrange(W), rng.randrange(14, 64)
        for k in range(rng.randint(3, 5)):
            cloud_puff(px, cx + k * rng.randint(7, 11) - 14, cy + rng.randint(-3, 3), rng.randint(9, 15), rng.randint(4, 6))
    return im


def hills(rng: random.Random) -> Image.Image:
    im = blank()
    px = im.load()
    top = ridge(rng, 124, 6, [0.022, 0.06])
    for x in range(W):
        for y in range(int(top[x]), 140):
            d = y - top[x]
            px[x, y] = (*(HILL[2] if d < 2 else (HILL[1] if d < 9 else HILL[0])), 255)
    for _ in range(9):  # tree clumps on the ridge
        tx = rng.randrange(W)
        ty = int(top[tx])
        for k in range(rng.randint(2, 4)):
            cx, r = tx + k * 5, rng.randint(4, 6)
            for y in range(ty - r * 2, ty + 2):
                for x in range(cx - r, cx + r + 1):
                    if ((x - cx) / r) ** 2 + ((y - (ty - r)) / r) ** 2 <= 1.0 and 0 <= y < H:
                        px[x % W, y] = (*(HILL[1] if x < cx - 1 and y < ty - r else HILL[3]), 255)
    return im


def ground(rng: random.Random, frame: int) -> Image.Image:
    """The battlefield. Low contrast on purpose: the actors stand on it and must read over it."""
    im = blank()
    px = im.load()
    top = 136
    for y in range(top, H):
        for x in range(W):
            c = GROUND[0] if (x // 3 + y) % 7 else GROUND[1]
            px[x, y] = (*c, 255)
    for y in range(top, top + 2):
        for x in range(W):
            px[x, y] = (*GROUND[2], 255)
    for y in range(150, 160):  # a worn path across the field
        for x in range(W):
            edge = (math.sin(x * 0.09) * 1.5)
            if 151 + edge <= y <= 158 + edge:
                px[x, y] = (*(GROUND[3] if (x + y) % 5 else GROUND[4]), 255)
    trng = random.Random(7)
    for _ in range(70):  # tufts sway one pixel across the 3 frames
        x, y = trng.randrange(W), trng.randrange(top + 4, H - 2)
        if 149 <= y <= 160:
            continue
        lean = (frame - 1) if trng.random() < 0.6 else 0
        for k in range(3):
            px[(x + (lean if k == 0 else 0)) % W, y - k] = (*GROUND[2], 255)
    return im


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--seed", type=int, default=11)
    a = ap.parse_args()
    rng = random.Random(a.seed)
    a.out.mkdir(parents=True, exist_ok=True)
    sky().save(a.out / "sky.png")
    far_range(rng).save(a.out / "far.png")
    clouds(rng).save(a.out / "clouds.png")
    hills(rng).save(a.out / "hills.png")
    frames = [ground(rng, f) for f in range(3)]
    strip = Image.new("RGBA", (W * 3, H), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        strip.paste(f, (i * W, 0))
    strip.save(a.out / "ground.png")
    layers = {"size": [W, H], "layers": [
        {"texture": "sky.png"},
        {"texture": "far.png"},
        {"texture": "clouds.png", "drift": -2.0},
        {"texture": "hills.png"},
        {"texture": "ground.png", "frames": 3, "fps": 1.5},
    ]}
    (a.out / "layers.json").write_text(json.dumps(layers, indent=1) + "\n")
    for p in sorted(a.out.glob("*.png")):
        print(f"wrote {p.relative_to(a.out.parents[3])} {p.stat().st_size} B")


if __name__ == "__main__":
    main()
