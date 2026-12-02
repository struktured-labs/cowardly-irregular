#!/usr/bin/env python3
"""Prince Snary overworld walk v3 - raw generation (one paid images.edit call).
Run from the repo root on a machine whose env has OPENAI_API_KEY. Writes <out>.png and <out>.json (usage + cost).
usage: gen_raw.py OUT_STEM [--variant A|B]
"""
import base64, io, json, os, sys
from pathlib import Path
from openai import OpenAI
from PIL import Image

MODEL = "gpt-image-2.6-sunburst"
BATTLE = Path("assets/sprites/monsters/prince_snary.png")
PORTRAIT = Path("assets/sprites/portraits/prince_snary.png")
FIGHTER = Path("assets/sprites/jobs/fighter/overworld.png")

PROMPT = """Draw a 16-bit JRPG overworld WALK-CYCLE sprite sheet, as true low-resolution PIXEL ART, of the same character shown in Reference Image 1: Prince Snary.

DESIGN (identical in every one of the 16 cells - same proportions, same colours, same costume):
- A short stocky goblin-sized body, about 3 heads tall (big head, small body, chibi proportions like Reference Image 2).
- HEAD: a black / charcoal dragon head - a clearly readable snout with a jaw line, ONE short orange horn, a glowing amber eye, ember-orange crack lines in the scales, and a small gold three-point crown on top.
- BODY: a green tunic, a brown leather vest with a gold buckle, a dark purple cape collar around the neck, bare green hands, dark brown boots. A small steel curved dagger in one hand, kept close to the body so the silhouette stays compact.
- No smoke, no glow effects, no ground shadow, no props other than the dagger.

PIXEL ART RULES:
- Big, chunky, hand-placed pixels. Each frame is a tiny 48x48 sprite that has been enlarged, so every shape must be simple and bold.
- A solid 1-pixel near-black outline around the whole silhouette. Flat colour fills with 2-3 tone cel shading. About 20 colours total. NO anti-aliasing, NO gradients, NO painterly texture, NO blur, NO noise.
- Keep the silhouette identical from frame to frame; only the legs, arms and a 1-pixel body bob change.

LAYOUT: a strict 4 rows x 4 columns grid of equal square cells on a flat solid MAGENTA background (255,0,255). The character is centred in each cell, feet near the bottom, about 80% of the cell tall, never touching the cell edges. No grid lines, no labels, no text.

ROWS (top to bottom):
 Row 1 - walking toward the camera (facing south): face, snout, crown, horn and eyes visible.
 Row 2 - walking left (facing west): pure side profile.
 Row 3 - walking right (facing east): pure side profile, the exact mirror image of row 2.
 Row 4 - walking away from the camera (facing north): back of the head, crown, horn tip and the back of the cape and tunic only - NO face, NO eyes.
COLUMNS: 1 = standing neutral, 2 = mid-step with one foot forward, 3 = standing neutral (identical to column 1), 4 = mid-step with the other foot forward."""

def pad(img, size=1024):
    img = img.convert("RGBA"); w, h = img.size
    s = min(size / w, size / h)
    img = img.resize((max(1, int(w * s)), max(1, int(h * s))), Image.NEAREST)
    sq = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sq.paste(img, ((size - img.width) // 2, (size - img.height) // 2), img)
    b = io.BytesIO(); sq.save(b, "PNG"); b.seek(0); return b.getvalue()

def identity():
    plate = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    port = Image.open(PORTRAIT).convert("RGBA").resize((512, 512), Image.NEAREST)
    plate.paste(port, (0, 256), port)
    battle = Image.open(BATTLE).convert("RGBA")
    for i, y in enumerate((80, 400, 720)):
        fr = battle.crop((i * 128, 0, (i + 1) * 128, 128)).resize((256, 256), Image.NEAREST)
        plate.paste(fr, (700, y), fr)
    return plate

def main():
    stem = sys.argv[1]
    ident = identity()
    refs = [("ident.png", pad(ident), "image/png"), ("format.png", pad(Image.open(FIGHTER)), "image/png")]
    client = OpenAI()
    resp = client.images.edit(model=MODEL, image=refs, prompt=PROMPT, size="1536x1536", quality="high", n=1)
    raw = Image.open(io.BytesIO(base64.b64decode(resp.data[0].b64_json))).convert("RGBA")
    raw.save(stem + ".png")
    u = resp.usage
    def g(o, n, d=0):
        if o is None: return d
        return o.get(n, d) if isinstance(o, dict) else getattr(o, n, d)
    det = g(u, "input_tokens_details", None)
    t_in, i_in = g(det, "text_tokens"), g(det, "image_tokens")
    o_tok = g(u, "output_tokens")
    cost = t_in * 5e-6 + i_in * 8e-6 + o_tok * 30e-6
    json.dump({"model": MODEL, "text_in": t_in, "img_in": i_in, "out": o_tok, "cost": round(cost, 4), "size": raw.size}, open(stem + ".json", "w"))
    print("raw", raw.size, "cost", round(cost, 4))

main()
