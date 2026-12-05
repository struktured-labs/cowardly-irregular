"""Redraw the shared treasure chest pair (objects/chest_closed.png, chest_open.png, 32x32) with gpt-image-2.

Pattern follows tools/gen_castle_vista_gptimage.py: edit with the current art as a reference, flat magenta
background, key it out, box-downscale to the sprite's exact pixel size, lock to a small palette, 1px outline.

  gen_chest_gptimage.py --generate [--variant N]   one paid call -> tmp/chest_gpt/raw_N.png
  gen_chest_gptimage.py --process N                raw_N.png -> tmp/chest_gpt/out_N/chest_{closed,open}.png
  gen_chest_gptimage.py --deploy N                 copy out_N into assets/sprites/objects/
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
STAGE = ROOT / "tmp/chest_gpt"
OBJ = ROOT / "assets/sprites/objects"
REF = STAGE / "ref"
MODEL = "gpt-image-2"
S = 32
MODE_COLORS = 20
OUTLINE = (24, 16, 12)

BASE = (
    "A polished 16-bit SNES-era JRPG pixel-art treasure chest, shown TWICE side by side on one canvas: the CLOSED "
    "chest on the left and the same chest OPEN on the right, same size and same ground line. Think Final Fantasy VI "
    "or Chrono Trigger chest sprites. Front view, very slight top-down tilt, light from the upper left. "
    "VERY low resolution: each chest is only about 30 chunky square pixels wide, so every pixel is a big visible block "
    "(like a real 32x32 SNES sprite blown up). Big bold shapes, NO fine detail, NO wood-grain noise, NO anti-aliased gradients, "
    "at most 5 flat tones of wood. Strong dark-brown outline one pixel thick. Each chest fills most of its half of the canvas. "
    "Closed chest: a clearly separate rounded wooden lid on top of a wooden base, with a bright gold lock plate and "
    "keyhole at the seam, two bold MEDIUM-GREY steel bands (lighter than the outline, clearly visible) wrapping vertically across lid and base, warm brown plank wood "
    "with 2-3 tone shading, gold corner studs. "
    "Open chest: lid flipped back and standing up behind, showing a dark interior, a heap of gold coins glinting in "
    "the opening. Same wood, iron bands and lock as the closed one. "
    "No text, no people, no floor, no shadow, no sparkles outside the chest. The background is one flat, solid, "
    "pure magenta (#FF00FF) colour with no gradient, with generous margin around each chest."
)
VARIANTS = {
    0: BASE + " The first reference image shows the pair to redraw (keep its basic layout: wood lid, gold lock, iron bands); the second is a stronger style reference.",
    1: BASE + " Make the wood a rich warm medium brown with visible plank lines, the iron bands dark steel-blue-grey, the gold bright and saturated. Bold readable silhouette: wide and squat, lid clearly domed.",
    2: BASE + " Make it a sturdy dungeon-and-village chest: dark oak planks, riveted iron bands, an ornate gold lock. Bold readable silhouette: wide and squat, lid clearly domed, strong value contrast between lid and base.",
}


def _on_magenta(img: Image.Image, scale: int) -> io.BytesIO:
    img = img.convert("RGBA").resize((img.width * scale, img.height * scale), Image.NEAREST)
    bg = Image.new("RGBA", img.size, (255, 0, 255, 255))
    bg.alpha_composite(img)
    b = io.BytesIO()
    bg.convert("RGB").save(b, "PNG")
    b.seek(0)
    return b


def _pair(a: Path, b: Path) -> Image.Image:
    A, B = Image.open(a).convert("RGBA"), Image.open(b).convert("RGBA")
    c = Image.new("RGBA", (A.width * 2, A.height), (0, 0, 0, 0))
    c.alpha_composite(A, (0, 0))
    c.alpha_composite(B, (A.width, 0))
    return c


def generate(variant: int) -> Path:
    from openai import OpenAI
    refs = [_on_magenta(_pair(REF / "main_closed.png", REF / "main_open.png"), 8),
            _on_magenta(_pair(REF / "lane_closed.png", REF / "lane_open.png"), 8)]
    for i, r in enumerate(refs):
        r.name = f"ref{i}.png"
    resp = OpenAI().images.edit(model=MODEL, image=refs, prompt=VARIANTS[variant], size="1536x1024", quality="medium", n=1)
    raw = Image.open(io.BytesIO(base64.b64decode(resp.data[0].b64_json)))
    STAGE.mkdir(parents=True, exist_ok=True)
    out = STAGE / f"raw_{variant}.png"
    raw.save(out)
    print(f"[gpt] variant {variant} raw {raw.size} saved; usage={getattr(resp, 'usage', None)}")
    return out


def key_out(img: Image.Image, tol: int = 110) -> Image.Image:
    a = np.array(img.convert("RGBA"))
    h, w = a.shape[:2]
    d = np.sqrt(((a[:, :, :3].astype(float) - np.array([255, 0, 255], float)) ** 2).sum(axis=2))
    near = d < tol
    seen = np.zeros((h, w), bool)
    q = deque([(y, x) for x in range(w) for y in (0, h - 1)] + [(y, x) for y in range(h) for x in (0, w - 1)])
    while q:
        y, x = q.popleft()
        if y < 0 or x < 0 or y >= h or x >= w or seen[y, x] or not near[y, x]:
            continue
        seen[y, x] = True
        q.extend(((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)))
    seen |= d < 60
    # the ground shadow the model draws under the chest is dark magenta (r,b high, g near 0): not part of the sprite
    rgb0 = a[:, :, :3].astype(int)
    seen |= (rgb0[:, :, 0] > 70) & (rgb0[:, :, 2] > 70) & (rgb0[:, :, 1] < 0.45 * np.minimum(rgb0[:, :, 0], rgb0[:, :, 2]))
    a[seen, 3] = 0
    rgb = a[:, :, :3].astype(int)
    spill = (rgb[:, :, 0] > rgb[:, :, 1] + 30) & (rgb[:, :, 2] > rgb[:, :, 1] + 30)
    g = rgb[:, :, 1]
    a[spill, 0] = np.clip(g[spill] + 4, 0, 255)
    a[spill, 2] = np.clip(g[spill] + 4, 0, 255)
    return Image.fromarray(a, "RGBA")


def _split(img: Image.Image) -> list[Image.Image]:
    """The two chests are the two biggest alpha blobs; split at the widest empty column near the middle."""
    al = np.array(img.split()[3]) > 0
    cols = al.any(axis=0)
    w = len(cols)
    mid = w // 2
    best, bd = mid, 10 ** 9
    for x in range(w // 4, 3 * w // 4):
        if not cols[x] and abs(x - mid) < bd:
            best, bd = x, abs(x - mid)
    return [img.crop((0, 0, best, img.height)), img.crop((best, 0, w, img.height))]


def _palette() -> list[tuple[int, int, int]]:
    cols = set()
    for n in ("lane_closed", "lane_open"):
        arr = np.array(Image.open(REF / f"{n}.png").convert("RGBA")).reshape(-1, 4)
        cols |= {tuple(int(v) for v in p[:3]) for p in arr if p[3]}
    cols.add(OUTLINE)
    return sorted(cols)


def process(variant: int, fit: int = 30) -> Path:
    img = key_out(Image.open(STAGE / f"raw_{variant}.png"))
    halves = _split(img)
    objs = []
    for hlf in halves:
        al = np.array(hlf.split()[3])
        # drop stray specks: keep only the largest connected component
        m = al > 0
        lab = np.zeros(m.shape, int); n = 0; sizes = {}
        for y, x in zip(*np.nonzero(m)):
            if lab[y, x]:
                continue
            n += 1; lab[y, x] = n; qq = deque([(y, x)]); c = 0
            while qq:
                cy, cx = qq.popleft(); c += 1
                for dy in (-1, 0, 1):
                    for dx in (-1, 0, 1):
                        ny, nx = cy + dy, cx + dx
                        if 0 <= ny < m.shape[0] and 0 <= nx < m.shape[1] and m[ny, nx] and not lab[ny, nx]:
                            lab[ny, nx] = n; qq.append((ny, nx))
            sizes[n] = c
        keep = max(sizes, key=sizes.get)
        arr = np.array(hlf); arr[lab != keep, 3] = 0
        hlf = Image.fromarray(arr, "RGBA")
        objs.append(hlf.crop(hlf.split()[3].getbbox()))
    # one shared scale so closed and open stay the same chest; bottoms share the ground line
    inner = fit - 2  # leave 1px each side for the outline ring
    scale = min(min(inner / o.width, inner / o.height) for o in objs)
    out_dir = STAGE / f"out_{variant}"
    out_dir.mkdir(parents=True, exist_ok=True)
    # Downscale by per-cell MODE of palette-locked source pixels (crisp, keeps the lock/bands), not a box blur.
    both = np.concatenate([np.array(o)[:, :, :3][np.array(o)[:, :, 3] > 0] for o in objs])
    pal_img = Image.fromarray(both[None, :, :], "RGB").quantize(MODE_COLORS, method=Image.MEDIANCUT)
    pal = np.array(pal_img.getpalette()[:MODE_COLORS * 3]).reshape(-1, 3)
    scaled = []
    for o in objs:
        nw, nh = max(1, round(o.width * scale)), max(1, round(o.height * scale))
        arr = np.array(o)
        idx = np.array(Image.fromarray(arr[:, :, :3], "RGB").quantize(palette=pal_img, dither=Image.Dither.NONE))
        opaque = arr[:, :, 3] >= 128
        al = np.zeros((nh, nw)); rgb = np.zeros((nh, nw, 3), np.uint8)
        for y in range(nh):
            y0, y1 = int(y * o.height / nh), max(int((y + 1) * o.height / nh), int(y * o.height / nh) + 1)
            for x in range(nw):
                x0, x1 = int(x * o.width / nw), max(int((x + 1) * o.width / nw), int(x * o.width / nw) + 1)
                om = opaque[y0:y1, x0:x1]
                if om.mean() < 0.5:
                    continue
                cnt = np.bincount(idx[y0:y1, x0:x1][om], minlength=len(pal)).astype(float)
                # accent colours (dark outline, gold, bright) win a cell on a smaller share so thin features survive
                lum = pal @ np.array([0.3, 0.59, 0.11])
                sat = pal.max(axis=1) - pal.min(axis=1)
                w = 1.0 + 0.8 * (lum < 45) + 0.6 * ((sat > 120) & (lum > 120))
                c = int(np.argmax(cnt * w))
                al[y, x] = 255; rgb[y, x] = pal[c]
        scaled.append((nw, nh, al, rgb))
    pal_img = Image.new("P", (1, 1)); pal_img.putpalette([int(v) for v in pal.flatten()] + [0] * (768 - pal.size))
    for name, (nw, nh, al, rgb) in zip(("chest_closed", "chest_open"), scaled):
        q = Image.fromarray(rgb, "RGB").quantize(palette=pal_img, dither=Image.Dither.NONE).convert("RGBA")
        sp = np.array(q); sp[:, :, 3] = np.where(al >= 128, 255, 0)
        canvas = np.zeros((S, S, 4), np.uint8)
        ox, oy = (S - nw) // 2, S - 2 - nh  # one transparent row under the outline ring
        canvas[oy:oy + nh, ox:ox + nw] = sp
        m = canvas[:, :, 3] > 0
        ring = np.zeros_like(m)
        ring[1:, :] |= m[:-1, :]; ring[:-1, :] |= m[1:, :]; ring[:, 1:] |= m[:, :-1]; ring[:, :-1] |= m[:, 1:]
        ring &= ~m
        canvas[ring] = (*OUTLINE, 255)
        Image.fromarray(canvas, "RGBA").save(out_dir / f"{name}.png")
        print(f"[gpt] {name}: {nw}x{nh} scale {scale:.4f}")
    return out_dir


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--generate", action="store_true")
    ap.add_argument("--variant", type=int, default=0)
    ap.add_argument("--process", type=int)
    ap.add_argument("--deploy", type=int)
    a = ap.parse_args()
    if a.generate:
        generate(a.variant)
    if a.process is not None:
        process(a.process)
    if a.deploy is not None:
        for n in ("chest_closed.png", "chest_open.png"):
            shutil.copy(STAGE / f"out_{a.deploy}" / n, OBJ / n)
            print(f"[gpt] deployed {OBJ / n}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
