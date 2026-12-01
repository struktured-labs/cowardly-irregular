#!/usr/bin/env python3
"""The Fire cave's puzzle props, drawn at $0 to replace DungeonFire.gd's procedural placeholders (struktured via cowir-main
29782: "start" on the Fire cave rebuild; cowir-overworld 29798 named the swap points _bowl_texture, _flame_texture and the
55% ember ColorRect).

  assets/sprites/props/fire_cave/brazier_cold.png   32x32  iron bowl on a tripod, grey ash, no flame
  assets/sprites/props/fire_cave/brazier_lit.png    32x32  the same bowl full of glowing coals (the flame stands on top)
  assets/sprites/props/fire_cave/brazier_flame.png  8 x 20x24 looping flame for a lit brazier (tools/gen_hearth_fire.py)
  assets/sprites/props/fire_cave/carried_flame.png  8 x 12x16 the small flame the player holds overhead
  assets/sprites/props/fire_cave/lava_crust.png     32x32  cooled lava: dark basalt plates, seams still glowing, opaque, so it
                                                    replaces the tinted ColorRect over the floor tile
Palette: the artist ramps (gen_hearth_fire.RAMP / IRON) and the cave's own LAVA palette from TileGenerator.gd.
    uv run python tools/gen_fire_cave_props.py
"""
from __future__ import annotations

import math
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from gen_hearth_fire import FRAMES, IRON, RAMP, fire_strip  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/sprites/props/fire_cave"
OUTLINE = (24, 18, 20)
IRON_HI = (132, 126, 135)
# The bowl's own iron, a step lighter than the hearth grate's: on the cave's dark floor the first bowl (the grate ramp) all but
# vanished when cold (cowir-overworld's seat frames, 2026-12-01), so the rim and the legs carry a light edge.
BOWL = [(56, 54, 64), (92, 90, 104), (128, 126, 142), (176, 174, 188)]
ASH = [(112, 106, 102), (156, 150, 144), (198, 192, 184)]
# TileGenerator LAVA palette (deep / dark / base / mid / orange / hot) in 8-bit
LAVA = [(82, 13, 3), (133, 26, 5), (184, 46, 13), (209, 71, 15), (242, 140, 20), (255, 217, 38)]
CRUST = [(38, 15, 10), (64, 31, 20), (92, 50, 34), (118, 72, 52)]


def _put(im: Image.Image, x: int, y: int, c: tuple) -> None:
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), c + (255,))


def brazier(lit: bool) -> Image.Image:
    """A wide iron bowl at rows 13-19 on three splayed legs to row 28, outlined; lit = coals heaped in the mouth."""
    im = Image.new("RGBA", (32, 32))
    top, bot = 13, 19
    for y in range(top, bot + 1):
        inset = (y - top) // 2 + (1 if y == bot else 0)
        x0, x1 = 4 + inset, 27 - inset
        for x in range(x0, x1 + 1):
            shade = BOWL[2] if y <= top + 1 else BOWL[1] if x < 16 else BOWL[0]
            _put(im, x, y, shade)
        _put(im, x0 - 1, y, OUTLINE)
        _put(im, x0, y, BOWL[3])                              # a light left edge, so the bowl reads on dark stone
        _put(im, x1 + 1, y, OUTLINE)
    for x in range(3, 29):                                   # the rim, lit along its top
        _put(im, x, top - 1, OUTLINE if x in (3, 28) else BOWL[3])
    for x in range(7, 25):
        _put(im, x, bot + 1, OUTLINE)
    for (xa, xb) in ((10, 6), (16, 16), (22, 26)):            # three legs splaying to the floor
        for y in range(bot + 1, 29):
            t = (y - bot - 1) / (28 - bot - 1)
            x = round(xa + (xb - xa) * t)
            _put(im, x, y, BOWL[2] if xa == 10 else BOWL[1])
            _put(im, x + 1, y, OUTLINE)
    for x in range(5, 28):                                   # a faint ground shadow
        if x % 2 == 0:
            _put(im, x, 29, (30, 24, 22))
    for x in range(6, 26):                                   # the mouth: ash or coals, a dome rising above the rim
        h = 2 if 9 < x < 22 else 1
        for y in range(top - 1 - h, top):
            if lit:
                c = RAMP[4] if (x * 3 + y) % 5 == 0 else RAMP[2] if (x + y) % 3 else RAMP[1]
            else:
                c = ASH[2] if (x * 3 + y) % 5 == 0 else ASH[1] if (x + y) % 3 else ASH[0]
            _put(im, x, y, c)
    for x in (12, 13, 19):                                   # rivets on the bowl
        _put(im, x, top + 2, BOWL[3])
    return im


def lava_crust() -> Image.Image:
    """Cooled lava: basalt plates split by seams that still glow, deterministic."""
    im = Image.new("RGBA", (32, 32))
    cells = [(5, 6), (19, 4), (28, 14), (11, 19), (23, 25), (4, 28), (15, 11)]
    for y in range(32):
        for x in range(32):
            ds = sorted(math.hypot(min(abs(x - cx), 32 - abs(x - cx)), min(abs(y - cy), 32 - abs(y - cy))) for cx, cy in cells)
            edge = ds[1] - ds[0]                          # 0 on a seam between two plates, so the tile wraps
            if edge < 0.8:                                # a thin seam: dull red, hot only at a few points
                c = LAVA[4] if (x * 5 + y * 3) % 17 == 0 else LAVA[1]
            elif edge < 1.6:
                c = CRUST[0]                              # the plate's dark lip
            else:
                lift = min(3, int(ds[0] / 3.5))           # plates domed: lighter toward their centre
                c = CRUST[3 - lift] if (x * 7 + y * 13) % 23 else CRUST[0]
            _put(im, x, y, c)
    return im


def flame_strip(w: int, h: int) -> Image.Image:
    """A flame alone (no logs, no grate), its base on the bottom row."""
    tongues = [(0.5, 0.95, max(4, w // 3)), (0.32, 0.6, max(3, w // 5)), (0.68, 0.65, max(3, w // 5))]
    strip, _ = fire_strip(w, h + 5, tongues, bed=False)   # gen_hearth_fire's flames rise from 6 rows up; trim the empty base
    return strip.crop((0, 0, strip.width, h))


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    brazier(False).save(OUT / "brazier_cold.png")
    brazier(True).save(OUT / "brazier_lit.png")
    flame_strip(20, 24).save(OUT / "brazier_flame.png")
    flame_strip(12, 16).save(OUT / "carried_flame.png")
    lava_crust().save(OUT / "lava_crust.png")
    for f in sorted(OUT.glob("*.png")):
        print("wrote", f.relative_to(ROOT), Image.open(f).size, f"{FRAMES} frames" if "flame" in f.name else "")


if __name__ == "__main__":
    main()
