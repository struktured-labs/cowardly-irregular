#!/usr/bin/env python3
"""Royal Flush (the Cave Rat King's one spell, struktured t337u) battle FX art.

gpt-image-2 draws two source plates on flat magenta: the sewage GEYSER at its peak and the SPLAT puddle it leaves.
This script keys them out, palette-reduces them to pixel art, and cuts the geyser into an 8-frame strip by revealing
it bottom-up (rise), wobbling the crown (peak), then squashing it back into the ground (collapse) -- so every frame is
the same drawing and the strip never flickers between AI takes.

Usage (key from cowir-sprites/setenv.sh, never printed):
    OPENAI_API_KEY=... python3 tools/gen_royal_flush_fx.py generate   # writes tmp/royal_flush/*_raw.png (paid)
    python3 tools/gen_royal_flush_fx.py build                         # raw -> assets/sprites/effects/royal_flush_*.png
"""
from __future__ import annotations

import base64
import json
import os
import sys
import urllib.request
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
STAGE = ROOT / "tmp/royal_flush"
OUT = ROOT / "assets/sprites/effects"
MODEL = "gpt-image-2"

STYLE = ("16-bit SNES-era JRPG battle effect sprite, pixel art, crisp dark outline, limited palette, chunky readable "
         "shapes, no text, no people, no floor line, no shadow, nothing else in the picture. The background is one "
         "flat, solid, pure magenta (#FF00FF) colour with no gradient. The subject is centred and fills the frame.")
PLATES = {
    "geyser": ("1024x1536", "A towering geyser of disgusting sewer sludge erupting straight up out of the ground: a thick "
               "column of bilious yellow-green and brown muck, frothing and bubbling, with globs, a fish skeleton, a "
               "rat-tail and a soggy cheese rind caught in the spray, the top bursting outward into a ragged splash "
               "shaped vaguely like a crown, droplets flying off the sides. Gross but cartoonish, sickly green glow."),
    "splat": ("1024x1024", "A flat splat puddle of sewer sludge seen from a low top-down angle, wide and short like an "
              "oval stain on the ground: bilious green and brown muck with a few bubbles and small globs splashed "
              "around its edge. Gross but cartoonish."),
}


def key_out(img: Image.Image, tol: int = 90) -> Image.Image:
    a = np.array(img.convert("RGBA"))
    h, w = a.shape[:2]
    corners = np.array([a[0, 0, :3], a[0, w - 1, :3], a[h - 1, 0, :3], a[h - 1, w - 1, :3]], dtype=float)
    bg = np.median(corners, axis=0)
    near = np.sqrt(((a[:, :, :3].astype(float) - bg) ** 2).sum(axis=2)) < tol
    seen = np.zeros((h, w), bool)
    q = deque([(y, x) for x in range(w) for y in (0, h - 1)] + [(y, x) for y in range(h) for x in (0, w - 1)])
    while q:
        y, x = q.popleft()
        if y < 0 or x < 0 or y >= h or x >= w or seen[y, x] or not near[y, x]:
            continue
        seen[y, x] = True
        q.extend(((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)))
    a[seen, 3] = 0
    # magenta fringe left inside: anything strongly magenta goes transparent too
    r, g, b = a[:, :, 0].astype(int), a[:, :, 1].astype(int), a[:, :, 2].astype(int)
    a[(r > 180) & (b > 180) & (g < 110), 3] = 0
    return Image.fromarray(a, "RGBA")


def pixelate(img: Image.Image, height: int, colours: int) -> Image.Image:
    img = key_out(img)
    alpha = img.split()[3].point(lambda v: 255 if v >= 128 else 0)
    img.putalpha(alpha)
    box = alpha.getbbox()
    obj = img.crop(box)
    s = height / obj.height
    obj = obj.resize((max(1, round(obj.width * s)), height), Image.LANCZOS)
    rgb = obj.convert("RGB").quantize(colors=colours, method=Image.MEDIANCUT).convert("RGB")
    al = obj.split()[3].point(lambda v: 255 if v >= 128 else 0)
    out = rgb.convert("RGBA")
    out.putalpha(al)
    return out


def sicken(img: Image.Image) -> Image.Image:
    """The model drew olive-gold muck that reads as GOLD under the battle tint: push the yellows to a sickly
    yellow-green (browns stay brown), then give the shape the 1px dark outline the game's sprites carry."""
    a = np.array(img.convert("RGBA")).astype(float)
    rgb = a[:, :, :3] / 255.0
    mx, mn = rgb.max(axis=2), rgb.min(axis=2)
    d = mx - mn + 1e-6
    r, g, b = rgb[:, :, 0], rgb[:, :, 1], rgb[:, :, 2]
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60.0
    s = np.where(mx > 0, d / (mx + 1e-6), 0)
    v = mx
    shift = np.where((h > 38) & (h < 85), 30.0, np.where((h >= 85) & (h < 110), 12.0, 0.0))
    h = (h + shift) % 360
    s = np.clip(s * np.where(shift > 0, 1.12, 1.0), 0, 1)
    c = v * s
    x = c * (1 - np.abs((h / 60.0) % 2 - 1))
    m = v - c
    hi = (h // 60).astype(int) % 6
    out = np.zeros_like(rgb)
    for i, (rr, gg, bb) in enumerate([(c, x, 0), (x, c, 0), (0, c, x), (0, x, c), (x, 0, c), (c, 0, x)]):
        sel = hi == i
        for ch, val in enumerate((rr, gg, bb)):
            vv = val if np.ndim(val) else np.full_like(c, val)
            out[:, :, ch][sel] = (vv + m)[sel]
    a[:, :, :3] = out * 255.0
    alpha = a[:, :, 3] > 0
    pad = np.pad(alpha, 1)
    ring = (pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]) & ~alpha
    a[ring] = [22, 34, 10, 255]
    return Image.fromarray(a.clip(0, 255).astype(np.uint8))


def generate() -> None:
    key = os.environ.get("OPENAI_API_KEY", "")
    if not key:
        raise SystemExit("OPENAI_API_KEY unset")
    STAGE.mkdir(parents=True, exist_ok=True)
    for pid, (size, desc) in PLATES.items():
        body = json.dumps({"model": MODEL, "prompt": f"{STYLE}\n\nThe subject: {desc}", "size": size, "n": 1,
                           "quality": "medium"}).encode()
        req = urllib.request.Request("https://api.openai.com/v1/images/generations", data=body,
                                     headers={"Authorization": f"Bearer {key}", "Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=300) as r:
            data = json.load(r)
        (STAGE / f"{pid}_raw.png").write_bytes(base64.b64decode(data["data"][0]["b64_json"]))
        print(pid, "usage", json.dumps(data.get("usage", {})))


FRAMES = 8


def build() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    geyser = sicken(pixelate(Image.open(STAGE / "geyser_raw.png"), 118, 28))
    w, h = geyser.size
    strip = Image.new("RGBA", (w * FRAMES, h), (0, 0, 0, 0))
    # rise: reveal bottom-up with a squashed-then-stretched body; peak: wobble; collapse: squash down into the ground
    plan = [("rise", 0.18), ("rise", 0.45), ("rise", 0.8), ("peak", 1.06), ("peak", 0.97), ("peak", 1.02),
            ("fall", 0.55), ("fall", 0.22)]
    for i, (kind, k) in enumerate(plan):
        if kind == "rise":
            part = geyser.crop((0, 0, w, h)).resize((w, max(1, round(h * k))), Image.NEAREST)
            # keep the head readable: show the top of the drawing squashed into the visible height
        elif kind == "peak":
            sx = 1.0 + (1.0 - k) * 1.5
            part = geyser.resize((max(1, round(w * min(sx, 1.08))), max(1, min(h, round(h * k)))), Image.NEAREST)
        else:
            part = geyser.resize((min(w, round(w * (1.0 + (1.0 - k) * 0.25))), max(1, round(h * k))), Image.NEAREST)
        cell = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        cell.paste(part, ((w - part.width) // 2, h - part.height), part)
        strip.paste(cell, (i * w, 0), cell)
    strip.save(OUT / "royal_flush_geyser.png")
    splat = sicken(pixelate(Image.open(STAGE / "splat_raw.png"), 28, 14))
    splat.save(OUT / "royal_flush_splat.png")
    print("geyser strip", strip.size, "frame", (w, h), "splat", splat.size)


if __name__ == "__main__":
    {"generate": generate, "build": build}[sys.argv[1] if len(sys.argv) > 1 else "build"]()
