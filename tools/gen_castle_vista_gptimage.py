#!/usr/bin/env python3
"""Castle Harmonia skyline for CastleVista, gpt-image-2 pass (STAND-IN, NOT ARTIST).

struktured 2026-11-30 approved an image-model pass on the after_cave castle (budget < $1). One images.edit call
(gpt-image-2, quality medium, 1536x1024) with two references: the hand-pixel castle from tools/gen_castle_vista.py
(composition) and the Harmonia Ironclad Arms facade (the village's drawn style). The result is keyed off magenta,
box-downscaled to the village's 1:1 density (300 px wide, bottom-aligned on a 300x200 canvas like the hand version),
quantized with no dither to a FIXED palette (the hand castle's 21 colours + 16 sampled from the Harmonia facades),
re-outlined 1px, and a night window mask is cut from small enclosed dark blobs.

Usage (key from the approved env file only, never printed):
    .venv/bin/python tools/gen_castle_vista_gptimage.py            # generate + process -> tmp/castle_vista_gpt/
    .venv/bin/python tools/gen_castle_vista_gptimage.py --reprocess  # re-run processing on the saved raw ($0)
    .venv/bin/python tools/gen_castle_vista_gptimage.py --deploy     # copy into assets/sprites/vista/
"""
from __future__ import annotations

import argparse
import base64
import io
import shutil
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
STAGE = ROOT / "tmp/castle_vista_gpt"
OUT = ROOT / "assets/sprites/vista"
HAND = OUT / "castle_harmonia_vista_hand.png"
FACADES = [ROOT / f"assets/sprites/buildings/medieval/harmonia_{k}.png" for k in ("arms", "inn", "chapel", "library")]
MODEL = "gpt-image-2"
W, H = 300, 200
OUTLINE = (30, 30, 48)

PROMPT = (
    "Redraw the castle in the FIRST image as a polished 16-bit SNES-era JRPG pixel-art castle, in the exact drawing "
    "style of the village building in the SECOND image (same crisp dark outline, same limited palette and soft "
    "pixel shading, same slate-blue roof tiles and grey stone). Think Final Fantasy VI / Bravely Default royal "
    "castle seen from far away across a valley: a tall central donjon with a conical slate-blue spire and a red "
    "pennant, two flanking keep towers with spires and pennants, round corner towers, a crenellated curtain wall, "
    "a gatehouse with an arched portcullis gate, small dark arched windows, coursed grey-blue stone lit from the "
    "upper left. Keep the same overall silhouette and proportions as the first image: wide and symmetrical, flat "
    "bottom edge. Straight-on front view, no perspective tilt. Chunky visible pixels, no anti-aliased gradients, "
    "no text, no people, no ground, no trees, no sky, no shadow. The whole castle is in frame with margin. The "
    "background is one flat, solid, pure magenta (#FF00FF) colour with no gradient."
)


def _png_on_magenta(img: Image.Image, scale: int) -> io.BytesIO:
    img = img.convert("RGBA").resize((img.width * scale, img.height * scale), Image.NEAREST)
    bg = Image.new("RGBA", img.size, (255, 0, 255, 255))
    bg.alpha_composite(img)
    b = io.BytesIO()
    bg.convert("RGB").save(b, "PNG")
    b.seek(0)
    return b


def generate() -> Path:
    from openai import OpenAI
    refs = [_png_on_magenta(Image.open(HAND), 4), _png_on_magenta(Image.open(FACADES[0]), 4)]
    for i, r in enumerate(refs):
        r.name = f"ref{i}.png"
    resp = OpenAI().images.edit(model=MODEL, image=refs, prompt=PROMPT, size="1536x1024", quality="medium", n=1)
    raw = Image.open(io.BytesIO(base64.b64decode(resp.data[0].b64_json)))
    STAGE.mkdir(parents=True, exist_ok=True)
    out = STAGE / "raw.png"
    raw.save(out)
    usage = getattr(resp, "usage", None)
    print(f"[gpt] raw {raw.size} saved; usage={usage}")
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
    # magenta fringe inside the silhouette (enclosed gaps between towers) also goes
    seen |= d < 60
    a[seen, 3] = 0
    # despill: anti-aliased magenta fringe on the stone (r and b both well above g) -> neutral stone grey,
    # or the fixed palette maps it to the pennant red. Pennants (b low) and roofs (r low) are untouched.
    rgb = a[:, :, :3].astype(int)
    spill = (rgb[:, :, 0] > rgb[:, :, 1] + 30) & (rgb[:, :, 2] > rgb[:, :, 1] + 30)
    g = rgb[:, :, 1]
    a[spill, 0] = np.clip(g[spill] + 4, 0, 255)
    a[spill, 2] = np.clip(g[spill] + 14, 0, 255)
    return Image.fromarray(a, "RGBA")


def palette() -> list[tuple[int, int, int]]:
    cols: set = set()
    hand = np.array(Image.open(HAND).convert("RGBA")).reshape(-1, 4)
    cols |= {tuple(int(v) for v in p[:3]) for p in hand if p[3]}
    fac = []
    for f in FACADES:
        if f.exists():
            a = np.array(Image.open(f).convert("RGBA")).reshape(-1, 4)
            fac.append(a[a[:, 3] > 0][:, :3])
    if fac:
        q = Image.fromarray(np.concatenate(fac)[None, :, :].astype(np.uint8), "RGB").quantize(16, method=Image.MEDIANCUT)
        p = q.getpalette()[: 16 * 3]
        cols |= {tuple(p[i:i + 3]) for i in range(0, len(p), 3)}
    return sorted(cols)


def process(raw_path: Path) -> None:
    img = key_out(Image.open(raw_path))
    alpha = np.array(img.split()[3])
    box = Image.fromarray(alpha).getbbox()
    obj = img.crop(box)
    s = min((W - 2) / obj.width, (H - 18) / obj.height)
    nw, nh = max(1, round(obj.width * s)), max(1, round(obj.height * s))
    # premultiply so transparent magenta can't bleed into edge pixels when averaging
    a = np.array(obj).astype(float)
    a[:, :, :3] *= a[:, :, 3:4] / 255.0
    pm = Image.fromarray(a.clip(0, 255).astype(np.uint8), "RGBA").resize((nw, nh), Image.BOX)
    p = np.array(pm).astype(float)
    al = p[:, :, 3]
    rgb = np.where(al[..., None] > 0, p[:, :, :3] * 255.0 / np.maximum(al[..., None], 1), 0)
    pal = palette()
    pal_img = Image.new("P", (1, 1))
    flat = [c for t in pal for c in t]
    pal_img.putpalette(flat + [0] * (768 - len(flat)))
    q = Image.fromarray(rgb.clip(0, 255).astype(np.uint8), "RGB").quantize(palette=pal_img, dither=Image.Dither.NONE).convert("RGB")
    out = np.array(q.convert("RGBA"))
    out[:, :, 3] = np.where(al >= 128, 255, 0)
    canvas = np.zeros((H, W, 4), np.uint8)
    ox, oy = (W - nw) // 2, H - 1 - nh
    canvas[oy:oy + nh, ox:ox + nw] = out
    # 1px outline around the silhouette, like the village facades
    m = canvas[:, :, 3] > 0
    ring = np.zeros_like(m)
    ring[1:, :] |= m[:-1, :]; ring[:-1, :] |= m[1:, :]; ring[:, 1:] |= m[:, :-1]; ring[:, :-1] |= m[:, 1:]
    ring &= ~m
    canvas[ring] = (*OUTLINE, 255)
    # night window mask: small enclosed dark blobs (not the gate, not the outline ring)
    m2 = canvas[:, :, 3] > 0
    lum = canvas[:, :, :3].astype(float) @ np.array([0.3, 0.59, 0.11])
    dark = m2 & (lum < 62) & ~ring
    # drop dark pixels that touch transparency (outline/edge shading)
    edge = np.zeros_like(m2)
    t = ~m2
    edge[1:, :] |= t[:-1, :]; edge[:-1, :] |= t[1:, :]; edge[:, 1:] |= t[:, :-1]; edge[:, :-1] |= t[:, 1:]
    dark &= ~edge
    seen = np.zeros_like(dark)
    win = np.zeros_like(dark)
    for y in range(H):
        for x in range(W):
            if dark[y, x] and not seen[y, x]:
                comp, qq = [], deque([(y, x)])
                seen[y, x] = True
                while qq:
                    cy, cx = qq.popleft()
                    comp.append((cy, cx))
                    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        ny, nx = cy + dy, cx + dx
                        if 0 <= ny < H and 0 <= nx < W and dark[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            qq.append((ny, nx))
                ys = [c[0] for c in comp]; xs = [c[1] for c in comp]
                bw, bh = max(xs) - min(xs) + 1, max(ys) - min(ys) + 1
                y0, y1, x0, x1 = min(ys), max(ys), min(xs), max(xs)
                ring_ok = y0 > 0 and x0 > 0 and y1 < H - 1 and x1 < W - 1 and \
                    m2[y0 - 1:y1 + 2, x0 - 1:x1 + 2].all()  # enclosed by masonry on every side
                # a window is a small UPRIGHT slit, filled solid: mortar lines are wide, poles 1px, gaps open
                if ring_ok and 3 <= len(comp) <= 28 and 2 <= bw <= 4 and 3 <= bh <= 9 and bh > bw \
                        and len(comp) >= 0.6 * bw * bh:
                    for c in comp:
                        win[c] = True
    wm = np.zeros((H, W, 4), np.uint8)
    wm[win] = (255, 255, 255, 255)
    STAGE.mkdir(parents=True, exist_ok=True)
    Image.fromarray(canvas, "RGBA").save(STAGE / "castle_harmonia_vista.png")
    Image.fromarray(wm, "RGBA").save(STAGE / "castle_harmonia_vista_windows.png")
    ncol = len({tuple(c) for c in canvas[m2][:, :3]})
    print(f"[gpt] processed {nw}x{nh} on {W}x{H}, {ncol} colours (palette {len(pal)}), {int(win.sum())} window px")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--reprocess", action="store_true")
    ap.add_argument("--deploy", action="store_true")
    a = ap.parse_args()
    if a.deploy:
        for n in ("castle_harmonia_vista.png", "castle_harmonia_vista_windows.png"):
            shutil.copy(STAGE / n, OUT / n)
            print(f"[gpt] deployed {OUT / n}")
        return 0
    raw = STAGE / "raw.png" if a.reprocess else generate()
    process(raw)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
