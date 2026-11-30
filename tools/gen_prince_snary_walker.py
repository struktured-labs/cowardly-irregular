#!/usr/bin/env python3
"""Prince Snary's overworld walk sheet, redrawn through the proven walker pipeline (tools/gen_npc_artist_walker.py).

struktured (t359u, via cowir-main): the hand-inked sheet looks crude beside his battle strip and portrait. The
first redo (lane/companion-walk-redo 49a8844eb) BOX-reduced a one-off regen and lost the green body and outlines.
This reuses the pipeline that drew the 145 villagers and the 14 party walkers: one gpt-image call with the artist
villagers (Rotha, Roy, Kid Acrees) as style and Snary's own portrait + battle idle as identity, then the pipeline's
row extraction, 4-frame walk, head lock and mirrored right row.

Outputs from ONE generation:
  assets/sprites/monsters/overworld/prince_snary.png   32px cells, the format the brief keeps (shipped)
  tmp/prince_snary_walker/prince_snary_48.png          48px cells at party scale, a candidate for cowir-main
Re-assemble from a saved raw with --raw <path> ($0).
    set -a; . ./setenv.sh; set +a; uv run python tools/gen_prince_snary_walker.py [--raw tmp/.../prince_snary_raw1.png]
"""
from __future__ import annotations

import argparse
import importlib.util
import sys
from pathlib import Path

from PIL import Image

REPO = Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("walker", REPO / "tools/gen_npc_artist_walker.py")
w = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(w)

ID = "prince_snary"
OUT_32 = REPO / "assets/sprites/monsters/overworld/prince_snary.png"
WORK = REPO / "tmp/prince_snary_walker"
OUT_48 = WORK / "prince_snary_48.png"
PORTRAIT = REPO / "assets/sprites/portraits/prince_snary.png"
BATTLE = REPO / "assets/sprites/monsters/prince_snary.png"
H48, H32 = 36, 27  # a goblin stands short: about 4/5 of a party adult (44 of 48); 27 of 32 matches the old goblin walker
DESC = (
    "Prince Snary, a SHORT scrawny GREEN-skinned goblin (green arms, green hands, green legs) whose head is a "
    "fire-dragon head: near-black scales with glowing orange lava cracks, amber eyes, exactly ONE short stubby "
    "orange horn, and a tiny gold crown perched beside the horn. A thin pale stitched seam with staples where the "
    "dragon neck meets the goblin collar. Brown leather vest, purple cape collar, brown belt, small dark bat-like "
    "dragon wings on his back. Swaggering, chin up"
)


def identity(_npc: str, _entries: dict) -> bytes:
    """Portrait (face, horn, crown) beside the battle idle (whole body, green limbs), x2 nearest."""
    p = Image.open(PORTRAIT).convert("RGBA")
    b = Image.open(BATTLE).convert("RGBA").crop((0, 0, 128, 128))
    b = b.crop(b.getbbox()).resize((b.getbbox()[2] - b.getbbox()[0], b.getbbox()[3] - b.getbbox()[1]))
    b = b.resize((b.width * 3, b.height * 3), Image.NEAREST)
    canvas = Image.new("RGBA", (p.width + b.width + 48, max(p.height, b.height) + 16), (0, 0, 0, 0))
    canvas.paste(p, (8, 8), p)
    canvas.paste(b, (p.width + 40, 8), b)
    return w.ow.pad_to_square(canvas, 1024)


ACCENT_PCT = 25  # a block whose bright warm pixels cover this much of it keeps them: small, but they ARE his face


def _accent(c: tuple[int, int, int]) -> bool:
    r, g, b = c
    return r >= 170 and r - b >= 90  # amber eye, orange lava, orange horn, gold crown


def mode_reduce(img: Image.Image, size: tuple[int, int], colours: int = 64) -> Image.Image:
    """A pixel-art reduction: each output pixel takes the MOST COMMON colour of its source block (after a
    colours-level quantize), not the block's mean. BOX averaging turned the eyes, lava and outlines into mud."""
    src = img.convert("RGBA")
    rgb = Image.new("RGB", src.size, (0, 0, 0))
    rgb.paste(src, mask=src.getchannel("A"))
    q = rgb.quantize(colours, method=Image.Quantize.MAXCOVERAGE).convert("RGB")
    sp, ap = q.load(), src.getchannel("A").load()
    out = Image.new("RGBA", size)
    op = out.load()
    W, H = src.size
    for oy in range(size[1]):
        y0, y1 = oy * H // size[1], max(oy * H // size[1] + 1, (oy + 1) * H // size[1])
        for ox in range(size[0]):
            x0, x1 = ox * W // size[0], max(ox * W // size[0] + 1, (ox + 1) * W // size[0])
            counts: dict = {}
            opaque = 0
            for y in range(y0, y1):
                for x in range(x0, x1):
                    if ap[x, y] >= 128:
                        opaque += 1
                        c = sp[x, y]
                        counts[c] = counts.get(c, 0) + 1
            if opaque * 2 >= (y1 - y0) * (x1 - x0):
                hot = {c: n for c, n in counts.items() if _accent(c)}
                if hot and sum(hot.values()) * 100 >= ACCENT_PCT * opaque:  # eyes, lava, horn, crown
                    op[ox, oy] = max(hot, key=hot.get) + (255,)
                else:
                    op[ox, oy] = max(counts, key=counts.get) + (255,)
    return out


def ink_edges(grid: Image.Image) -> Image.Image:
    """Darken the silhouette's rim one step so he reads against grass, as the party walkers do."""
    out = grid.copy()
    px, src = out.load(), grid.load()
    for y in range(grid.height):
        for x in range(grid.width):
            if not src[x, y][3]:
                continue
            edge = any(not (0 <= x + i < grid.width and 0 <= y + j < grid.height) or not src[x + i, y + j][3]
                       for i, j in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge:
                px[x, y] = tuple(int(c * 0.55) for c in src[x, y][:3]) + (255,)
    return out


def assemble(raw: Image.Image, cell: int, figure_h: int) -> Image.Image:
    w.CELL = cell
    real_resize = Image.Image.resize

    def resize(self, size, resample=None, *a, **k):  # build_grid's figure shrink is the one BOX call
        if resample == Image.BOX and self.width > 3 * size[0]:
            return mode_reduce(self, size)
        return real_resize(self, size, resample, *a, **k)

    Image.Image.resize = resize
    try:
        grid = w.assemble_artist_grid(raw, figure_h)
    finally:
        Image.Image.resize = real_resize
    w.ow.refuse_hollow_grid(grid, ID, target=cell)
    # gpt-image-2 drew his side view facing LEFT (snout left, by eye on raw1), while the pipeline assumes RIGHT
    # for that model: swap rows 1 and 2 so the as-drawn side sits on walk_left and its mirror on walk_right.
    left, right = grid.crop((0, cell, cell * 4, cell * 2)), grid.crop((0, cell * 2, cell * 4, cell * 3))
    grid.paste(right, (0, cell))
    grid.paste(left, (0, cell * 2))
    return ink_edges(grid)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", type=Path, help="re-assemble a saved raw, no API call")
    ap.add_argument("--quality", choices=["low", "medium", "high"], default="high")
    args = ap.parse_args()
    WORK.mkdir(parents=True, exist_ok=True)
    if args.raw:
        raw = Image.open(args.raw).convert("RGBA")
    else:
        from openai import OpenAI
        w.WORK = WORK
        w.describe = lambda _npc: DESC
        w.identity_reference = identity
        w.HEIGHT[ID] = H48
        w.generate(OpenAI(), ID, {}, args.quality)  # saves WORK/prince_snary_raw<n>.png; re-rolls a cropped raw
        raw = Image.open(sorted(WORK.glob(f"{ID}_raw*.png"))[-1]).convert("RGBA")
    assemble(raw, 48, H48).save(OUT_48)
    assemble(raw, 32, H32).save(OUT_32)
    print(f"wrote {OUT_32.relative_to(REPO)} and {OUT_48.relative_to(REPO)} ({w.MODEL})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
