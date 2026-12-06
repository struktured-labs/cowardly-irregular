#!/usr/bin/env python3
"""Distant treeline sprites for CastleVista, gpt-image-2 pass (STAND-IN, NOT ARTIST).

Replaces CastleVista._draw_treeline()'s solid-colour triangles (the green wedges that sit
between Castle Harmonia and Harmonia Village's brick wall on the after_cave pan) with
small pixel-art evergreens in the vista's style.

Usage (key from the approved env file only, never printed):
    set -a; . ~/projects/cowir-sprites/setenv.sh; set +a
    ../.venv or ~/projects/cowir-main/.venv/bin/python tools/gen_castle_treeline.py
    # writes tmp/castle_treeline/raw_vN.png and processed tree_*.png
    python tools/gen_castle_treeline.py --reprocess   # $0, from saved raws
    python tools/gen_castle_treeline.py --deploy      # copy picked trees into assets/sprites/vista/
"""
from __future__ import annotations

import argparse
import base64
import io
import json
import shutil
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
STAGE = ROOT / "tmp/castle_treeline"
OUT = ROOT / "assets/sprites/vista"
CASTLE = OUT / "castle_harmonia_vista.png"
MODEL = "gpt-image-2"
OUTLINE = (30, 30, 48)
# Distant-treeline ramp: darker and slightly bluer than the village's close topiary,
# centred on the old TREE_DAY fill (38, 77, 48) plus a short bark ramp.
PALETTE = [
    OUTLINE,
    (14, 32, 22),
    (22, 52, 34),
    (30, 68, 42),
    (38, 77, 48),
    (48, 92, 56),
    (58, 108, 66),
    (36, 28, 22),
    (52, 40, 30),
    (70, 54, 38),
]
# Target heights in world/art pixels (1 art px = 1 world px), tallest first.
# Matches the old triangle band (~14-40 px).
TARGET_HEIGHTS = (40, 36, 32, 28, 24)
MAX_WIDTH = 22


STYLE_SHARED = (
    "Draw a sprite sheet of five small DISTANT evergreen trees for a 16-bit SNES-era JRPG village "
    "vista, in the exact drawing style of the castle in the reference image (same crisp 1-pixel dark "
    "outline, same limited palette, same soft pixel shading, chunky visible pixels, lit from the "
    "upper left). These are mid-distance treeline pines that will be planted in a row between a "
    "castle and a brick village wall, seen from far away across a valley — not close-up hero trees, "
    "not round topiary bushes. Each tree is a slightly different height and silhouette: one tall "
    "narrow pine, one medium layered fir, one slightly fuller evergreen, one shorter squat pine, "
    "and one lopsided wind-leaning pine. Layered dark forest-green foliage (a few shades only), a "
    "thin brown trunk barely visible at the base. Straight-on front view, no perspective tilt. "
    "Chunky visible pixels, no anti-aliased gradients, no smooth airbrush, no text, no people, no "
    "ground, no grass, no sky, no shadow, no castle, no wall, no birds. Space the five trees apart "
    "on a single row with wide gaps of background between them so each tree can be cut out on its "
    "own. The background is one flat, solid, pure magenta (#FF00FF) colour with no gradient."
)

PROMPTS = {
    "v0": STYLE_SHARED + " Keep the silhouettes clearly pine-like (tapered stacked foliage), not triangles and not lollipops.",
    "v1": STYLE_SHARED + " Give each canopy a few distinct foliage clumps and a slightly irregular edge so a row of them does not read as a comb of identical triangles.",
    "v2": STYLE_SHARED + " Favour slightly wider, heavier mid-distance pines with two or three stacked foliage tiers and a very short trunk, still clearly trees, never cones.",
}


def _png_on_magenta(img: Image.Image, scale: int) -> io.BytesIO:
    img = img.convert("RGBA").resize((img.width * scale, img.height * scale), Image.NEAREST)
    bg = Image.new("RGBA", img.size, (255, 0, 255, 255))
    bg.alpha_composite(img)
    b = io.BytesIO()
    bg.convert("RGB").save(b, "PNG")
    b.seek(0)
    return b


def generate(tag: str) -> Path:
    from openai import OpenAI
    prompt = PROMPTS[tag]
    refs = [_png_on_magenta(Image.open(CASTLE), 4)]
    refs[0].name = "castle_ref.png"
    resp = OpenAI().images.edit(
        model=MODEL, image=refs, prompt=prompt, size="1536x1024", quality="medium", n=1
    )
    raw = Image.open(io.BytesIO(base64.b64decode(resp.data[0].b64_json)))
    STAGE.mkdir(parents=True, exist_ok=True)
    out = STAGE / f"raw_{tag}.png"
    raw.save(out)
    usage = getattr(resp, "usage", None)
    usage_path = STAGE / f"usage_{tag}.json"
    if usage is not None:
        data = usage.model_dump() if hasattr(usage, "model_dump") else (
            dict(usage) if isinstance(usage, dict) else {"repr": str(usage)}
        )
        usage_path.write_text(json.dumps(data, indent=2, default=str))
    print(f"[gpt] {tag} raw {raw.size} saved; usage={usage}")
    return out


def key_out(img: Image.Image, tol: int = 110) -> Image.Image:
    a = np.array(img.convert("RGBA"))
    h, w = a.shape[:2]
    bg = np.array([255, 0, 255], float)
    d = np.sqrt(((a[:, :, :3].astype(float) - bg) ** 2).sum(axis=2))
    near = d < tol
    seen = np.zeros((h, w), bool)
    q = deque([(y, x) for x in range(w) for y in (0, h - 1)] + [(y, x) for y in range(h) for x in (0, w - 1)])
    while q:
        y, x = q.popleft()
        if y < 0 or x < 0 or y >= h or x >= w or seen[y, x] or not near[y, x]:
            continue
        seen[y, x] = True
        q.extend(((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)))
    a[seen, 3] = 0
    # despill: anti-aliased magenta fringe (r and b both well above g) -> neutral dark green
    rgb = a[:, :, :3].astype(int)
    spill = (a[:, :, 3] > 0) & (rgb[:, :, 0] > rgb[:, :, 1] + 30) & (rgb[:, :, 2] > rgb[:, :, 1] + 30)
    g = rgb[:, :, 1]
    a[spill, 0] = np.clip(g[spill] - 20, 0, 255)
    a[spill, 2] = np.clip(g[spill] - 10, 0, 255)
    return Image.fromarray(a, "RGBA")


def connected_components(mask: np.ndarray) -> list[np.ndarray]:
    h, w = mask.shape
    seen = np.zeros_like(mask, dtype=bool)
    comps: list[np.ndarray] = []
    for y in range(h):
        for x in range(w):
            if not mask[y, x] or seen[y, x]:
                continue
            q = deque([(y, x)])
            seen[y, x] = True
            cells = []
            while q:
                cy, cx = q.popleft()
                cells.append((cy, cx))
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = cy + dy, cx + dx
                    if 0 <= ny < h and 0 <= nx < w and mask[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        q.append((ny, nx))
            comps.append(np.array(cells, dtype=int))
    return comps


def box_downscale(obj: Image.Image, nw: int, nh: int) -> Image.Image:
    a = np.array(obj).astype(float)
    a[:, :, :3] *= a[:, :, 3:4] / 255.0
    pm = Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGBA").resize((nw, nh), Image.BOX)
    p = np.array(pm).astype(float)
    al = p[:, :, 3]
    rgb = np.where(al[..., None] > 0, p[:, :, :3] * 255.0 / np.maximum(al[..., None], 1), 0)
    pal_img = Image.new("P", (1, 1))
    flat = [c for t in PALETTE for c in t]
    pal_img.putpalette(flat + [0] * (768 - len(flat)))
    q = Image.fromarray(rgb.clip(0, 255).astype(np.uint8), "RGB").quantize(
        palette=pal_img, dither=Image.Dither.NONE
    ).convert("RGB")
    out = np.array(q.convert("RGBA"))
    out[:, :, 3] = np.where(al >= 128, 255, 0)
    # 1px outline around the silhouette
    m = out[:, :, 3] > 0
    ring = np.zeros_like(m)
    ring[1:, :] |= m[:-1, :]
    ring[:-1, :] |= m[1:, :]
    ring[:, 1:] |= m[:, :-1]
    ring[:, :-1] |= m[:, 1:]
    # include diagonals so skinny tips don't go soft
    ring[1:, 1:] |= m[:-1, :-1]
    ring[1:, :-1] |= m[:-1, 1:]
    ring[:-1, 1:] |= m[1:, :-1]
    ring[:-1, :-1] |= m[1:, 1:]
    ring &= ~m
    out[ring] = (*OUTLINE, 255)
    return Image.fromarray(out, "RGBA")


def crop_component(img: Image.Image, cells: np.ndarray) -> Image.Image:
    ys, xs = cells[:, 0], cells[:, 1]
    y0, y1, x0, x1 = int(ys.min()), int(ys.max()) + 1, int(xs.min()), int(xs.max()) + 1
    return img.crop((x0, y0, x1, y1))


def process(raw_path: Path, tag: str) -> list[Path]:
    img = key_out(Image.open(raw_path))
    alpha = np.array(img.split()[3]) >= 128
    comps = connected_components(alpha)
    # drop dust / leftover fringe
    comps = [c for c in comps if len(c) >= 400]
    comps.sort(key=lambda c: c[:, 1].min())
    dest = STAGE / tag
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True, exist_ok=True)
    img.save(STAGE / f"keyed_{tag}.png")
    written: list[Path] = []
    # Assign target heights by current relative height (tallest -> 40, etc.)
    heights = [int(c[:, 0].max() - c[:, 0].min() + 1) for c in comps]
    order = sorted(range(len(comps)), key=lambda i: -heights[i])
    height_for = {}
    for rank, i in enumerate(order):
        height_for[i] = TARGET_HEIGHTS[rank] if rank < len(TARGET_HEIGHTS) else TARGET_HEIGHTS[-1]
    for i, comp in enumerate(comps):
        obj = crop_component(img, comp)
        if obj.width < 8 or obj.height < 8:
            continue
        nh = height_for[i]
        s = nh / obj.height
        nw = max(6, min(MAX_WIDTH, round(obj.width * s)))
        tree = box_downscale(obj, nw, nh)
        # trim excess transparent margin but keep 1px for the outline
        bbox = tree.getbbox()
        if bbox:
            tree = tree.crop(bbox)
        path = dest / f"tree_{i}.png"
        tree.save(path)
        written.append(path)
        print(f"[gpt] {tag} tree_{i} {obj.size} -> {tree.size}")
    # 4x preview strip of this candidate
    if written:
        gap = 4
        imgs = [Image.open(p) for p in written]
        tw = sum(im.width for im in imgs) + gap * (len(imgs) - 1)
        th = max(im.height for im in imgs)
        strip = Image.new("RGBA", (tw, th), (0, 0, 0, 0))
        x = 0
        for im in imgs:
            strip.alpha_composite(im, (x, th - im.height))
            x += im.width + gap
        preview = strip.resize((strip.width * 4, strip.height * 4), Image.NEAREST)
        # put on a mid-blue sky so edges are visible
        bg = Image.new("RGBA", preview.size, (120, 150, 180, 255))
        bg.alpha_composite(preview)
        bg.save(STAGE / f"preview_{tag}_4x.png")
        strip.save(STAGE / f"strip_{tag}.png")
    print(f"[gpt] {tag} processed {len(written)} trees")
    return written


def deploy(tag: str) -> None:
    src = STAGE / tag
    files = sorted(src.glob("tree_*.png"))
    if not files:
        raise SystemExit(f"no processed trees in {src}")
    OUT.mkdir(parents=True, exist_ok=True)
    # clear previous deployed treeline sprites we own
    for old in OUT.glob("castle_harmonia_tree_*.png"):
        old.unlink()
    deployed = []
    for i, f in enumerate(files):
        dest = OUT / f"castle_harmonia_tree_{i}.png"
        shutil.copy(f, dest)
        deployed.append(dest)
        print(f"[gpt] deployed {dest}")
    # 4x strip for review
    shutil.copy(STAGE / f"preview_{tag}_4x.png", STAGE / "trees_4x.png")
    print(f"[gpt] preview {STAGE / 'trees_4x.png'}")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--generate", nargs="*", default=None, help="tags to generate (default: all)")
    ap.add_argument("--reprocess", nargs="*", default=None, help="tags to reprocess from saved raws")
    ap.add_argument("--deploy", metavar="TAG")
    a = ap.parse_args()
    if a.deploy:
        deploy(a.deploy)
        return 0
    if a.reprocess is not None:
        tags = a.reprocess or list(PROMPTS)
        for tag in tags:
            raw = STAGE / f"raw_{tag}.png"
            if not raw.exists():
                raise SystemExit(f"missing {raw}")
            process(raw, tag)
        return 0
    tags = a.generate if a.generate else list(PROMPTS)
    for tag in tags:
        if tag not in PROMPTS:
            raise SystemExit(f"unknown tag {tag}; have {list(PROMPTS)}")
        raw = generate(tag)
        process(raw, tag)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
