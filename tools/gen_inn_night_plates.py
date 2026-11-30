#!/usr/bin/env python3
"""Paint the inn night's two plates (InnNightSky): the Sleepy Slime Inn under a starry night, and the same view at dawn.

struktured 2026-11-30: "rework the inn sleep cutscene, its the right idea but gpt2image needs a pass on it". The
night stays the same scene (the sky over the inn, a moon crossing it, the last window going dark, dawn climbing); the
procedural blocks behind it become a painted 16-bit plate. STAND-IN art, not the artist's (see
docs/art/leo-request-list-2026-09-07.md).

gpt-image-2 paints the NIGHT with the inn's own building sprite as its reference, then the DAWN as an edit of that
night, so the two are the same picture. Both are cropped to 16:9, box-scaled to 640x360 (two screen pixels a plate pixel at 720p)
and quantized TOGETHER to one palette with no dither, so a crossfade between them never shimmers and every pixel is a
whole cell when the game draws it nearest-neighbour. The window-out plate is derived from the night (its lit windows
recoloured from the plate's own dark palette), never re-rolled.

Usage (key from the sprites checkout's setenv, OPENAI_API_KEY only):
    uv run python tools/gen_inn_night_plates.py              # paint + process into tmp/inn_night_plates/
    uv run python tools/gen_inn_night_plates.py --process    # re-process the staged raws, no API call
    uv run python tools/gen_inn_night_plates.py --deploy     # copy into assets/inn_night/
"""
from __future__ import annotations

import argparse
import base64
import io
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
STAGE = ROOT / "tmp/inn_night_plates"
OUT = ROOT / "assets/inn_night"
INN = ROOT / "assets/sprites/buildings/medieval/harmonia_inn.png"
MODEL = "gpt-image-2"
## Two screen pixels a plate pixel at 720p: the paint's own pixel scale. InnNightSky draws it nearest-neighbour.
W, H = 640, 360
COLOURS = 64
## How much of the 3:2 paint's top the 16:9 cut drops, so the rooftops sit low enough for the moon's arc to clear.
CROP_TOP = 0.117
## How much brighter than its cell's mean a point must be to keep its own colour (a star, a lit window).
SPARK = 60.0
## Not under cutscene_backdrops/: that folder is keyed by cutscene "background" names and audited as such.
PLATES = ("inn_night_sky", "inn_night_sky_dark", "inn_dawn_sky")

STYLE = ("A wide 16-bit SNES-era JRPG pixel-art cutscene background, in the hand-pixeled style of classic Square RPG "
         "towns: crisp dark outlines, chunky readable shapes, a limited palette, clean flat colour areas with simple "
         "shading, no gradients smeared across pixels, no painterly blur. Absolutely NO people, no animals, no text, "
         "no letters, no UI, no moon.")

NIGHT = ("A quiet medieval village at deep night, seen straight-on from a little above. The inn from the reference image "
         "(the same thatched roof, two dormer windows, timber-framed walls, the round blue slime sign) sits in the "
         "lower right, with a few neighbouring timber cottages and their dark roofs along the bottom of the picture. "
         "ALL the buildings stay in the BOTTOM QUARTER of the frame; the top three quarters are open night sky. "
         "The sky is a deep navy-to-indigo with many small crisp white and pale-blue pixel stars and a faint band of "
         "the Milky Way, and NO moon anywhere. Every window is dark EXCEPT one upstairs dormer window of the inn, which "
         "glows warm candle-gold. Cool blue moonlight on the thatch, a calm, cosy, sleepy mood.")

DAWN = ("The SAME picture as the reference image: identical composition, identical buildings in identical places, "
        "identical roofs and windows, the same camera. Only the time changes: it is now early dawn. The sky is a soft "
        "gradient from pale morning blue at the top to peach, rose and gold at the horizon, the stars have faded "
        "except two or three, there is no moon, every window is dark, and warm early light touches the thatch and "
        "the tops of the roofs. Same pixel-art style, same palette family, no people, no text.")


def _ref_inn() -> io.BytesIO:
    src = Image.open(INN).convert("RGBA")
    s = max(1, 768 // max(src.size))
    big = src.resize((src.width * s, src.height * s), Image.NEAREST)
    canvas = Image.new("RGBA", (1024, 1024), (255, 255, 255, 255))
    canvas.alpha_composite(big, ((1024 - big.width) // 2, (1024 - big.height) // 2))
    buf = io.BytesIO()
    canvas.convert("RGB").save(buf, "PNG")
    buf.seek(0)
    buf.name = "inn.png"
    return buf


def _png(path: Path) -> io.BytesIO:
    buf = io.BytesIO(path.read_bytes())
    buf.name = path.name
    return buf


def _edit(client, ref: io.BytesIO, prompt: str, quality: str) -> tuple[Image.Image, dict]:
    r = client.images.edit(model=MODEL, image=[ref], prompt=f"{STYLE}\n\n{prompt}", size="1536x1024",
                           quality=quality, n=1)
    usage = r.usage.model_dump() if getattr(r, "usage", None) is not None else {}
    return Image.open(io.BytesIO(base64.b64decode(r.data[0].b64_json))).convert("RGB"), usage


def paint(quality: str, only: str | None) -> None:
    from openai import OpenAI
    client = OpenAI()
    STAGE.mkdir(parents=True, exist_ok=True)
    log = STAGE / "usage.jsonl"
    if only in (None, "night"):
        night, u = _edit(client, _ref_inn(), NIGHT, quality)
        night.save(STAGE / "night_raw.png")
        with log.open("a") as f:
            f.write(json.dumps({"plate": "night", "quality": quality, "usage": u}) + "\n")
        print(f"painted night {u}")
    if only in (None, "dawn"):
        dawn, u = _edit(client, _png(STAGE / "night_raw.png"), DAWN, quality)
        dawn.save(STAGE / "dawn_raw.png")
        with log.open("a") as f:
            f.write(json.dumps({"plate": "dawn", "quality": quality, "usage": u}) + "\n")
        print(f"painted dawn {u}")


def _cell(raw: Image.Image) -> Image.Image:
    """16:9 from the 3:2 paint, cut CROP_TOP from the top so the rooftops sit low (the moon's arc must clear them)."""
    h = round(raw.width * 9 / 16)
    top = min(raw.height - h, round(raw.height * CROP_TOP))
    return raw.crop((0, top, raw.width, top + h))


def _pixelize(img: Image.Image) -> Image.Image:
    """Box-average each cell, except a cell holding a point much brighter than its mean (a star, the lit window),
    which takes that point: a plain box filter greys every star into the sky."""
    a = np.asarray(img).astype(np.float32)
    ys = np.linspace(0, a.shape[0], H + 1).astype(int)
    xs = np.linspace(0, a.shape[1], W + 1).astype(int)
    out = np.zeros((H, W, 3), np.float32)
    lum = np.array([0.30, 0.59, 0.11], np.float32)
    for j in range(H):
        for i in range(W):
            b = a[ys[j]:ys[j + 1], xs[i]:xs[i + 1]].reshape(-1, 3)
            L = b @ lum
            k = int(L.argmax())
            out[j, i] = b[k] if L[k] - L.mean() > SPARK else b.mean(0)
    return Image.fromarray(out.clip(0, 255).astype(np.uint8))


def _lit(p) -> bool:
    r, g, b = (int(v) for v in p[:3])
    return r > 150 and g > 95 and r - b > 60 and r >= g


def process() -> None:
    night = _pixelize(_cell(Image.open(STAGE / "night_raw.png").convert("RGB")))
    dawn = _pixelize(_cell(Image.open(STAGE / "dawn_raw.png").convert("RGB")))
    ## One palette for both: quantize them side by side, no dither, so the crossfade is between the same inks.
    both = Image.new("RGB", (W * 2, H))
    both.paste(night, (0, 0))
    both.paste(dawn, (W, 0))
    pal = both.quantize(colors=COLOURS, method=Image.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")
    night_q = pal.crop((0, 0, W, H))
    dawn_q = pal.crop((W, 0, W * 2, H))
    ## The window going out: a strict lit pixel seeds it, its warm glow around it (a few pixels, warmer than blue) goes
    ## with it, and each takes the darkest cool ink nearby, so no orange rim is left where the candle was.
    dark = night_q.copy()
    px = dark.load()
    src = night_q.load()
    seeds = [(x, y) for y in range(int(H * 0.55), H) for x in range(W) if _lit(src[x, y])]
    glow = set()
    for sx, sy in seeds:
        for x in range(max(0, sx - 4), min(W, sx + 5)):
            for y in range(max(0, sy - 4), min(H, sy + 5)):
                r, g, b = src[x, y][:3]
                if r - b > 20 and r > 70:
                    glow.add((x, y))
    ## One dark-glass ink per window (per seed cluster), so the pane goes out as a pane, not as speckle.
    todo = set(glow)
    while todo:
        cluster, stack = set(), [todo.pop()]
        while stack:
            cx, cy = stack.pop()
            cluster.add((cx, cy))
            for n in ((cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)):
                if n in todo:
                    todo.discard(n)
                    stack.append(n)
        x0 = min(x for x, _ in cluster) - 6
        x1 = max(x for x, _ in cluster) + 6
        y0 = min(y for _, y in cluster) - 6
        y1 = max(y for _, y in cluster) + 6
        near = [src[nx, ny] for nx in range(max(0, x0), min(W, x1 + 1)) for ny in range(max(0, y0), min(H, y1 + 1))
                if (nx, ny) not in glow and src[nx, ny][2] >= src[nx, ny][0]]
        ink = min(near, key=sum) if near else (12, 14, 30)
        for x, y in cluster:
            px[x, y] = ink
    lit = len(glow)
    print(f"window-out: {lit} lit pixels recoloured")
    for name, img in zip(PLATES, (night_q, dark, dawn_q)):
        img.convert("RGBA").save(STAGE / f"{name}.png")
        print(f"staged tmp/inn_night_plates/{name}.png {img.size}")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--process", action="store_true", help="re-process staged raws only")
    ap.add_argument("--deploy", action="store_true", help="copy the staged plates into assets/inn_night/")
    ap.add_argument("--only", choices=["night", "dawn"], help="paint one plate (dawn re-uses the staged night)")
    ap.add_argument("--quality", choices=["low", "medium", "high"], default="medium",
                    help="medium is plenty: the plate is box-scaled to 640x360")
    args = ap.parse_args()
    if args.deploy:
        OUT.mkdir(parents=True, exist_ok=True)
        for name in PLATES:
            (OUT / f"{name}.png").write_bytes((STAGE / f"{name}.png").read_bytes())
            print(f"deployed assets/inn_night/{name}.png")
        return 0
    if not args.process:
        paint(args.quality, args.only)
    process()
    return 0


if __name__ == "__main__":
    sys.exit(main())
