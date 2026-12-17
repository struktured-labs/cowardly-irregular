#!/usr/bin/env python3
"""Draw the layered W1 Harmonia battle backdrop (sky, castle on its hill, timber-framed town, cobbled square, banners) at 320x180.

Same rules as gen_w1_plains_layers.py: 15-bit colours, binary alpha, Bayer dither for gradients, drawn at an integer
scale with nearest filtering by BattleBackground's layered loader. The clouds drift, the banners wave (3 frames) and the
chimney smoke curls (3 frames).

Usage: tools/bg/gen_w1_harmonia_layers.py [--out DIR] [--seed N]
"""
import argparse
import json
import random
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_w1_plains_layers import BAYER4, CLOUD, H, W, blank, cloud_puff, sky, snes  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets/battle_backdrops/layered/w1_harmonia"
GROUND = 104  # the square's top row: every fighter stands on cobbles, as in the forest and the cave
STONE = [snes(*c) for c in [(96, 96, 120), (128, 128, 152), (168, 168, 184), (64, 64, 88)]]  # shade, body, lit, slit
HILL = [snes(*c) for c in [(56, 96, 56), (72, 120, 64)]]
ROOF = [snes(*c) for c in [(136, 56, 40), (176, 80, 48), (104, 40, 32)]]  # body, lit, eave shadow
WALL = [snes(*c) for c in [(224, 208, 168), (192, 176, 136)]]  # plaster lit, plaster shade
BEAM = snes(88, 56, 40)
WINDOW = [snes(*c) for c in [(48, 56, 88), (248, 216, 112)]]  # glass, a lit pane
COBBLE = [snes(*c) for c in [(96, 88, 80), (104, 96, 88), (80, 72, 64), (72, 64, 56)]]  # two stones, far shade, seam: quiet, so fighters read
BANNER = [snes(*c) for c in [(48, 72, 160), (232, 192, 72)]]  # Harmonia blue, gold trim
SMOKE = [snes(*c) for c in [(200, 200, 208), (168, 168, 184)]]
HOUSES = [(4, 46, 58), (66, 40, 54), (124, 50, 70), (204, 44, 56), (264, 52, 60)]  # x, width, wall top (native y)
CHIMNEYS = [(34, 50), (232, 36)]  # x, top of the chimney


def castle(rng: random.Random) -> Image.Image:
    """Castle Harmonia on its hill behind the town: a green rise, curtain wall, two towers and a keep."""
    im = blank()
    px = im.load()
    for x in range(W):  # the hill
        top = int(60 + 0.0016 * (x - 160) ** 2)
        for y in range(top, GROUND):
            px[x, y] = (*(HILL[1] if (x + y) % 9 else HILL[0]), 255)
    def block(x0, x1, y0, y1, crenels=True):
        for y in range(y0, y1):
            for x in range(x0, x1):
                c = STONE[2] if x < x0 + 2 else (STONE[0] if x > x1 - 3 else STONE[1])
                px[x, y] = (*c, 255)
        if crenels:
            for x in range(x0, x1, 4):
                for y in range(y0 - 3, y0):
                    px[x, y] = (*STONE[1], 255)
                    px[min(x + 1, x1 - 1), y] = (*STONE[1], 255)
    block(120, 200, 46, 66)          # curtain wall
    block(112, 126, 30, 66)          # left tower
    block(194, 208, 30, 66)          # right tower
    block(146, 174, 18, 50)          # keep
    for x0 in (112, 194):            # conical tower roofs
        for d in range(12):
            for x in range(x0 + d // 2, x0 + 14 - d // 2):
                px[x, 30 - 1 - d] = (*ROOF[0], 255)
    for x, y in [(117, 40), (199, 40), (158, 28), (158, 38), (138, 54), (182, 54)]:  # arrow slits
        px[x, y] = px[x, y + 1] = px[x, y + 2] = (*STONE[3], 255)
    return im


def clouds(rng: random.Random) -> Image.Image:
    im = blank()
    px = im.load()
    for _ in range(6):
        cloud_puff(px, rng.randrange(W), rng.randrange(6, 26), rng.randint(18, 34), rng.randint(5, 8))
    return im


def town(rng: random.Random) -> Image.Image:
    """A row of timber-framed houses: plaster, dark beams, tiled roofs, a few lit panes."""
    im = blank()
    px = im.load()
    for x0, w, top in HOUSES:
        for y in range(top, GROUND):
            for x in range(x0, x0 + w):
                c = WALL[1] if x > x0 + w - 6 else WALL[0]
                if (x - x0) % 12 == 0 or y == top + 14 or x == x0 + w - 1:
                    c = BEAM
                px[x % W, y] = (*c, 255)
        peak = top - w // 3
        for y in range(peak, top + 1):  # roof: a gable over the wall, eaves overhanging by 2
            half = int((y - peak) * (w / 2 + 2) / max(1, top - peak))
            mid = x0 + w // 2
            for x in range(mid - half, mid + half + 1):
                c = ROOF[1] if x < mid else ROOF[0]
                if y == top:
                    c = ROOF[2]
                px[x % W, y] = (*c, 255)
        for wx in range(x0 + 4, x0 + w - 6, 12):  # windows on two storeys
            for wy in (top + 4, top + 20):
                if wy + 6 >= GROUND:
                    continue
                lit = rng.random() < 0.3
                for y in range(wy, wy + 6):
                    for x in range(wx, wx + 5):
                        px[x % W, y] = (*(WINDOW[1] if lit else WINDOW[0]), 255)
    for cx, ctop in CHIMNEYS:
        for y in range(ctop, ctop + 14):
            for x in range(cx, cx + 4):
                px[x, y] = (*(STONE[1] if x < cx + 3 else STONE[0]), 255)
    return im


def square(rng: random.Random) -> Image.Image:
    """The cobbled square: staggered stones, quiet in value so the fighters read, darker toward the houses."""
    im = blank()
    px = im.load()
    for y in range(GROUND, H):
        row = (y - GROUND) // 5
        for x in range(W):
            seam = (y - GROUND) % 5 == 0 or (x + row * 4) % 9 == 0
            far = (y - GROUND) < 10 and BAYER4[y % 4][x % 4] > (y - GROUND)
            c = COBBLE[3] if seam else (COBBLE[2] if far else COBBLE[(x // 9 + row) % 2])
            px[x, y] = (*c, 255)
    for x in range(W):
        px[x, GROUND] = (*COBBLE[3], 255)
    return im


def banners(frame: int) -> Image.Image:
    """Two Harmonia banners on poles at the square's edge; the cloth ripples a pixel across 3 frames."""
    im = blank()
    px = im.load()
    for bx in (58, 252):  # inside the native x 52-268 the side panels leave visible
        for y in range(GROUND - 46, GROUND + 6):  # pole
            px[bx, y] = (*BEAM, 255)
        for d in range(22):
            wave = (0, 1, 0, -1)[(d // 4 + frame) % 4]
            for x in range(bx + 1, bx + 10):
                c = BANNER[1] if x == bx + 9 or d == 21 else BANNER[0]
                px[x, GROUND - 44 + d + (wave if x > bx + 5 else 0)] = (*c, 255)
    return im


def smoke(frame: int) -> Image.Image:
    """Chimney smoke: three puffs rising, each a pixel higher and further downwind per frame."""
    im = blank()
    px = im.load()
    for cx, ctop in CHIMNEYS:
        for k in range(3):
            rise = k * 7 + frame * 2
            x0, y0, r = cx + 2 + rise // 3, ctop - 3 - rise, 2 + k // 2
            for y in range(y0 - r, y0 + r + 1):
                for x in range(x0 - r, x0 + r + 1):
                    if (x - x0) ** 2 + (y - y0) ** 2 <= r * r and y >= 0:
                        px[x, y] = (*(SMOKE[0] if y < y0 else SMOKE[1]), 255)
    return im


def strip(frames: list) -> Image.Image:
    s = Image.new("RGBA", (W * len(frames), H), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        s.paste(f, (i * W, 0))
    return s


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", type=Path, default=OUT)
    ap.add_argument("--seed", type=int, default=12)
    a = ap.parse_args()
    rng = random.Random(a.seed)
    a.out.mkdir(parents=True, exist_ok=True)
    sky().save(a.out / "sky.png")
    clouds(rng).save(a.out / "clouds.png")
    castle(rng).save(a.out / "castle.png")
    strip([smoke(f) for f in range(3)]).save(a.out / "smoke.png")
    town(rng).save(a.out / "town.png")
    square(rng).save(a.out / "square.png")
    strip([banners(f) for f in range(3)]).save(a.out / "banners.png")
    layers = {"size": [W, H], "layers": [
        {"texture": "sky.png"},
        {"texture": "clouds.png", "drift": -1.5},
        {"texture": "castle.png"},
        {"texture": "smoke.png", "frames": 3, "fps": 2.0},
        {"texture": "town.png"},
        {"texture": "square.png"},
        {"texture": "banners.png", "frames": 3, "fps": 3.0},
    ]}
    (a.out / "layers.json").write_text(json.dumps(layers, indent=1) + "\n")
    for p in sorted(a.out.glob("*.png")):
        print(f"wrote {p.relative_to(a.out.parents[3])} {p.stat().st_size} B")


if __name__ == "__main__":
    main()
