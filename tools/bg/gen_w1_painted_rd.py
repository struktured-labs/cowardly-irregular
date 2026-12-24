#!/usr/bin/env python3
"""The painted W1 battle backdrops (cave, plains, Harmonia): one RetroDiffusion still each (T1) plus moving layers cut from it.

struktured on 2026-12-23: "world 1 art redo is good ship it". Stills: rd_pro__default, 320x180, 0.26 USD each, prompts in PROMPTS.

    uv run --no-project --with pillow python tools/bg/gen_w1_painted_rd.py cave|plains <still.png>
    ... harmonia <still without the castle.png> <still with it.png>

The still is raised so the ground starts near native y 104, where fighters stand; the foot is stretched to fill, mostly behind the log strip.

SINCE 2026-12-24 the shipped pictures also carry GROUND FOR THE TOP SEAT (cowir-main 38895), added by hand on top of this
script's output: a rise on the plains, a mossy boulder, a rock ledge, a raised street with steps. Rerunning this script alone
would take it away again; the finished PNGs in git are the source.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2] / "assets/battle_backdrops/layered"
W, H, FRAMES, FOOT = 320, 180, 3, 44
RAISE = {"cave": 14, "plains": 10, "harmonia": 27}
BAYER = ((0, 8, 2, 10), (12, 4, 14, 6), (3, 11, 1, 9), (15, 7, 13, 5))
PROMPTS = {
    "cave": "A storybook cave hall: rugged purple-grey rock with ledges and cracks, distant dim blue passage, wall torches with "
            "bright flames left and right, amethyst crystals, scattered pebbles at the back edge of a flat dusty floor.",
    "plains": "Rolling green meadows on a clear morning: distant snowy blue mountains in haze, soft hills with small woods and a "
              "winding stream, wildflowers and tall grass along the back edge of a calm short-grass field.",
    "harmonia": "A medieval village square: varied timber-framed houses with crooked red tile roofs, a bakery awning, flower boxes, "
                "a round stone well at the back, a white castle on a green hill far behind, calm pale cobblestone square.",
}


def snes(c) -> tuple[int, int, int]:
    return tuple(min(248, max(0, int(v)) // 8 * 8) for v in tuple(c)[:3])


def raised(still: Image.Image, up: int) -> Image.Image:
    still = still.convert("RGB")
    out = Image.new("RGB", (W, H))
    out.paste(still.crop((0, up, W, H - FOOT)), (0, 0))
    out.paste(still.crop((0, H - FOOT, W, H)).resize((W, FOOT + up), Image.Resampling.NEAREST), (0, H - FOOT - up))
    return out.point(lambda v: v // 8 * 8)


def torches_inward(im: Image.Image, by: int = 18) -> Image.Image:
    """The side panels cover native x 0-51 and 270-319, and the torches stood there. Take the quietest seams out of the rock
    between each torch and the tunnel, and fill the edge behind the panel with mirrored rock."""
    rows = [[im.getpixel((x, y)) for x in range(W)] for y in range(H)]

    def carve(lo: int, hi: int) -> None:
        def cost(row, x):
            return sum(abs(a - b) for a, b in zip(row[x - 1], row[x + 1]))
        table = [[cost(rows[0], x) for x in range(lo, hi)]]
        for y in range(1, H):
            up = table[-1]
            table.append([cost(rows[y], x) + min(up[max(0, x - lo - 1):x - lo + 2]) for x in range(lo, hi)])
        at = min(range(hi - lo), key=table[-1].__getitem__)
        for y in range(H - 1, -1, -1):
            del rows[y][lo + at]
            if y:
                at = min(range(max(0, at - 1), min(hi - lo, at + 2)), key=table[y - 1].__getitem__)
    for n in range(by):
        carve(76, 150 - n)
    for n in range(by):
        carve(175 - by, 246 - by - n)
    out = Image.new("RGB", (W, H))
    for y, row in enumerate(rows):
        full = row[by - 1::-1] + row + row[:-by - 1:-1]
        for x in range(W):
            out.putpixel((x, y), full[x])
    return out


def hush(im: Image.Image, share: float, haze=(200, 200, 192)) -> Image.Image:
    """Morning haze over the houses, so fighters read against the dark timber."""
    px = im.load()
    for y in range(H):
        for x in range(im.width):
            if px[x, y][3]:
                px[x, y] = (*snes(a + (b - a) * share for a, b in zip(px[x, y], haze)), 255)
    return im


def blank() -> Image.Image:
    return Image.new("RGBA", (W * FRAMES, H))


def sky() -> Image.Image:
    """Blue at the top, pale at the hills, in steps on the 15-bit grid."""
    top, low, out = (96, 152, 216), (208, 232, 240), Image.new("RGB", (W, H))
    px = out.load()
    for y in range(H):
        for x in range(W):
            t = min(1.0, max(0.0, y / 78 + (BAYER[y % 4][x % 4] / 16 - 0.5) / 9))
            t = round(t * 9) / 9
            px[x, y] = snes(a + (b - a) * t for a, b in zip(top, low))
    return out


def without_sky(base: Image.Image, near: int = 26) -> Image.Image:
    """The painted sky, cleared from the top edge down, so clouds can pass behind the hills and roofs."""
    im, src = base.convert("RGBA"), base.load()
    key, seen = src[W // 2, 0], set()
    todo = [(x, 0) for x in range(W)]
    while todo:
        x, y = todo.pop()
        if (x, y) in seen or not (0 <= x < W and 0 <= y < 110) or max(abs(a - b) for a, b in zip(src[x, y], key)) > near:
            continue
        seen.add((x, y))
        todo += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    px = im.load()
    for x, y in seen:
        px[x, y] = (0, 0, 0, 0)
    return im


def grass(base: Image.Image) -> Image.Image:
    """The tall grass at the field's back edge leans a pixel and back."""
    out, src = blank(), base.load()
    px = out.load()
    for f, push in enumerate((0, 1, -1)):
        for y in range(84, 114):
            for x in range(W):
                if x >= 78 and x < 246:  # the party and the foes stand here
                    continue
                lean = push if y < 106 and (x // 5) % 2 else 0
                px[f * W + x, y] = (*src[min(W - 1, max(0, x + lean)), y], 255)
    return out


def flames(base: Image.Image) -> Image.Image:
    """Each torch's flame licks up and down, and its light on the rock breathes."""
    out, src = blank(), base.load()
    px = out.load()
    hot = [(x, y) for y in range(20, 75) for x in range(W) if src[x, y][0] > 200 and src[x, y][1] > 90 and src[x, y][2] < 170]
    hot = [(x, y) for x, y in hot if x < 105 or x > 225]
    for side in (True, False):
        spot = [(x, y) for x, y in hot if (x < W // 2) == side]
        cx, cy = sum(x for x, _ in spot) / len(spot), sum(y for _, y in spot) / len(spot)
        for f, (reach, shift) in enumerate(((0, 0), (5, 1), (-4, -1))):
            for y in range(max(0, int(cy) - 34), min(H, int(cy) + 40)):
                for x in range(max(0, int(cx) - 34), min(W, int(cx) + 34)):
                    d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5
                    r, g, b = src[x, y]
                    if f and 6 < d < 24 + reach and BAYER[y % 4][x % 4] < 7 and r > b and r < 200:
                        k = 20 if reach > 0 else -14
                        px[f * W + x, y] = (*snes((r + k, g + k // 2, b)), 255)
            if f:
                top = min(y for _, y in spot)
                for x, y in spot:
                    if y < cy:  # only the tongue moves; the iron stays
                        px[f * W + x, y] = (*src[min(W - 1, max(0, x + (shift if (y - top) % 4 < 2 else 0))), y], 255)
                tip = min(spot, key=lambda p: p[1])
                for n in range(3 if shift > 0 else 1):
                    px[f * W + tip[0] + (n % 2) * shift, tip[1] - 1 - n] = (248, 176, 64, 255)
    return out


def crystals(base: Image.Image) -> Image.Image:
    """The lit facet walks through each amethyst."""
    out, src = blank(), base.load()
    px = out.load()
    for y in range(H):
        for x in range(W):
            r, g, b = src[x, y]
            if b > 140 and r > 90 and b > g + 40 and b >= r:
                for f in range(FRAMES):
                    if (x + y // 2) // 5 % FRAMES == f:
                        px[f * W + x, y] = (*snes((r + 32, g + 40, b + 24)), 255)
    return out


def chimneys(town: Image.Image) -> list[tuple[int, int]]:
    """Two brick chimneys on the far houses; returns where their smoke starts."""
    px, tops = town.load(), []
    for x0 in (149, 184):
        roof = next(y for y in range(H) if px[x0 + 1, y][3] and px[x0 + 1, y][0] > px[x0 + 1, y][1] + 12)
        for y in range(roof - 7, roof + 2):
            for x in range(x0, x0 + 4):
                brick = (152, 104, 88) if x < x0 + 2 else (112, 72, 64)
                px[x, y] = ((80, 56, 48) if y < roof - 5 else brick) + (255,)
        tops.append((x0 + 1, roof - 9))
    return tops


def smoke(tops: list[tuple[int, int]]) -> Image.Image:
    out = blank()
    px = out.load()
    for f in range(FRAMES):
        for cx, cy in tops:
            for n in range(4):
                x, y, r = cx + (0, 1, 2, 1)[(n + f) % 4], cy - n * 5 - f, 1 + n // 2
                for dy in range(-r, r + 1):
                    for dx in range(-r, r + 1):
                        if dx * dx + dy * dy <= r * r and 0 <= y + dy and (n < 2 or (x + dx + y + dy) % 2):
                            px[f * W + x + dx, y + dy] = (240, 240, 240, 255) if dy < 0 else (208, 216, 224, 255)
    return out


def castle(still: Image.Image, town: Image.Image, drop: int) -> Image.Image:
    """Castle Harmonia, alone, cut from the first still: it stands where the second one is sky or hill, so behind the roofs.
    Drawn only after Theron's reveal (layers.json "after"). Three frames of its blue pennant."""
    src, front, out = still.convert("RGB").load(), town.load(), blank()
    px = out.load()

    def open_air(x: int, y: int) -> bool:
        r, g, b, a = front[x, y]
        return not a or g >= r
    for f in range(FRAMES):
        for y in range(25, 58):
            for x in range(158, 212):
                r, g, b = src[x, y]
                if r > g - 3 and r > b + 4 and 0 <= y + drop < H and open_air(x, y + drop):
                    px[f * W + x, y + drop] = (*snes((r, g, b)), 255)
        top = 27 + drop
        for y in range(max(0, top - 7), top + 1):
            px[f * W + 187, y] = (72, 48, 40, 255)
        for n in range(9):
            droop = ((n + f * 2) // 3) % 2
            for y in range(top - 6 + droop, top - 2 + droop - n // 4):
                if y >= 0:
                    px[f * W + 188 + n, y] = (48, 80, 176, 255) if y < top - 4 + droop else (32, 56, 136, 255)
    return out


def shade(im: Image.Image, x_from: int = 196) -> Image.Image:
    """The right-hand houses stand in shade, so the Cleric's white robe reads against them."""
    px = im.load()
    for x in range(x_from, W):
        for y in range(24, 114 + (x - x_from) * 27 // 100):  # down to where the walls meet the square
            r, g, b, a = px[x, y]
            if a and r + g + b > 330 and r >= g:
                px[x, y] = (*snes((r * 0.74, g * 0.74, b * 0.82)), 255)
    return im


def save(place: str, layers: list[tuple[str, Image.Image, dict]]) -> None:
    out = ROOT / f"w1_{place}"
    for name, im, _ in layers:
        if im is not None:
            im.save(out / name, optimize=True)
    spec = {"size": [W, H], "layers": [{"texture": n, **extra} for n, _, extra in layers]}
    (out / "layers.json").write_text(json.dumps(spec, indent=1) + "\n")


if __name__ == "__main__":
    where, base = sys.argv[1], None
    base = raised(Image.open(sys.argv[2]), RAISE[where])
    if where == "cave":
        base = torches_inward(base)
    moving = lambda fps: {"frames": FRAMES, "fps": fps}
    if where == "cave":
        save(where, [("wall.png", base, {}), ("crystals.png", crystals(base), moving(1.2)), ("torches.png", flames(base), moving(6.0))])
    elif where == "plains":
        save(where, [("sky.png", sky(), {}), ("clouds.png", None, {"drift": -2.0}), ("hills.png", without_sky(base), {}),
                     ("ground.png", grass(base), moving(1.5))])
    else:
        town = shade(hush(without_sky(base), 0.3))
        keep = castle(Image.open(sys.argv[3]), town, drop=30 - RAISE[where] - 25)
        tops = chimneys(town)
        save(where, [("sky.png", sky(), {}), ("clouds.png", None, {"drift": -1.5}), ("town.png", town, {}),
                     ("castle.png", keep, {**moving(3.0), "after": "cutscene_flag_world1_harmonia_after_cave_complete"}),
                     ("smoke.png", smoke(tops), moving(2.0))])
