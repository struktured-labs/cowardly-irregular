#!/usr/bin/env python3
"""Prince Snary (prince_snary; was Cinderhorn, the W4 "goblin (2)") dialogue portrait: one gpt-image edit, anchored on the derived battle composite. T1.

Identity comes from tools/gen_prince_snary.py's own battle idle frame (goblin body, fire-dragon head, one stubby horn,
coronet, stitched seam); style from the cleric portrait, as the story-portrait tools do.
gpt-image-1 is retired on our key (400 "does not exist", 2026-11-30); the default is its successor gpt-image-1.5.
    set -a; . ./setenv.sh; set +a; uv run python tools/gen_prince_snary_portrait.py [--quality high]
"""
from __future__ import annotations

import argparse
import base64
import io
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_prince_snary as g  # noqa: E402

ROOT = g.ROOT
STYLE = ROOT / "assets/sprites/portraits/cleric.png"
RAW = ROOT / "tmp/prince_snary_portrait"
COST = {"low": 0.011, "medium": 0.042, "high": 0.167}  # gpt-image-1 rates; 1.5 is billed at its own
PROMPT = (
    "16-bit JRPG pixel-art character portrait bust, in the exact style of the first reference image: bold dark "
    "outlines, soft cel shading, head fills about 60% of the frame, upper shoulders at the bottom, centered, on a "
    "fully transparent background, no scenery, no text, no weapons. Character (second reference image is his body): "
    "PRINCE SNARY, a small bragging coward. A fire-dragon HEAD of near-black scales with "
    "glowing orange lava cracks and one amber eye, facing three-quarter left, with exactly ONE short stubby orange "
    "horn he is proud of and a tiny gold coronet perched beside it, sitting on a scrawny GREEN goblin body in a "
    "brown leather vest with a purple cape collar. Where the dragon neck meets the goblin collar there is a clearly "
    "visible stitched seam: one thin pale-grey line with three or four small staples. The dragon scales and the goblin "
    "green never blend into each other. Expression: smug, chin up, faintly nervous. A thin wisp of grey smoke, not "
    "fire, curls from one nostril."
)


def png_bytes(img: Image.Image, name: str) -> tuple[str, bytes, str]:
    buf = io.BytesIO()
    img.save(buf, "PNG")
    return (name, buf.getvalue(), "image/png")


def white(img: Image.Image, size: int = 1024) -> Image.Image:
    """A reference on white at an integer upscale, so the model reads pixels rather than a thumbnail."""
    bg = Image.new("RGBA", img.size, (255, 255, 255, 255))
    bg.alpha_composite(img.convert("RGBA"))
    scale = size // max(img.size)
    return bg.convert("RGB").resize((img.width * scale, img.height * scale), Image.NEAREST)



def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--quality", choices=list(COST), default="high")
    ap.add_argument("--model", default="gpt-image-1.5")
    args = ap.parse_args()
    from openai import OpenAI
    RAW.mkdir(parents=True, exist_ok=True)
    idle = g.build_battle()[0]
    refs = [png_bytes(white(Image.open(STYLE)), "style.png"), png_bytes(white(idle), "body.png")]
    resp = OpenAI().images.edit(model=args.model, image=refs, prompt=PROMPT, size="1024x1024",
                                quality=args.quality, n=1, background="transparent",
                                output_format="png")
    raw = Image.open(io.BytesIO(base64.b64decode(resp.data[0].b64_json)))
    raw.save(RAW / f"raw_{args.quality}.png")
    small = raw.convert("RGBA").resize((256, 256), Image.BOX)
    px = small.load()  # BOX leaves a soft alpha fringe: harden it so the portrait has pixel-art edges
    for y in range(256):
        for x in range(256):
            r, gg, b, a = px[x, y]
            px[x, y] = (r, gg, b, 255) if a >= 128 else (0, 0, 0, 0)
    small.save(g.OUT_PORTRAIT)
    print(f"wrote {g.OUT_PORTRAIT.relative_to(ROOT)} ({args.model} {args.quality}, gpt-image-1 rate ~${COST[args.quality]:.3f})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
