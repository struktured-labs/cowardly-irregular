"""Goblin hit/dead gap-fill frames from RetroDiffusion, in their own T1 sheet beside Leo's.

Leo drew the goblin's Idle (frames 0-2) and ATK (3-8) tags only, so the game reused the
attack windup as "hit" and a plain idle as "dead". gpt-image could not draw reaction poses
(it rotated/sprawled the figure every time). RetroDiffusion's rd_pro__edit mode, given Leo's
idle frame and his palette, keeps the goblin upright, on-model and on his baseline.

Usage (RD_API_KEY from setenv.sh):
  uv run --no-project --with requests --with pillow python tools/gen_goblin_reactions_rd.py --check   # free price check
  uv run --no-project --with requests --with pillow python tools/gen_goblin_reactions_rd.py --generate  # ~$1.28 -> tmp/rdtest/
  uv run --no-project --with requests --with pillow python tools/gen_goblin_reactions_rd.py --splice    # writes goblin_reactions.png

Chosen 2026-12-19 by eye: D_edit_dead_0 (slumped to his knees) from tmp/rdtest/compare.png, and
E_edit_hit_2 (staggering back, wincing, sword low) from tmp/rdtest/hit_round2.png. The first hit
pick, C_edit_hit_1, was dropped on review: it read as a sword raised overhead, with impact sparks
baked into the sprite. E_edit_hit asks for no effects; run it with --generate --only=E_edit_hit. Generation is not deterministic (no seed), so a
re-run gives new candidates that need choosing again by eye.
"""
from __future__ import annotations

import base64
import io
import json
import os
import sys
import time
import uuid
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "tmp" / "rdtest"
SHEET = ROOT / "assets" / "sprites" / "monsters" / "goblin.png"
API = "https://api.retrodiffusion.ai/v2/inferences"
FRAME = 128
ARTIST_FRAMES = 9  # Leo's frames 0-8 in goblin.png (read only)
HIT_PICK, DEAD_PICK = "E_edit_hit_2", "D_edit_dead_0"
BASELINE_Y = 94  # bottom opaque row of Leo's idle feet (getbbox bottom 95 is exclusive)


def artist_frames() -> list[Image.Image]:
    sheet = Image.open(SHEET).convert("RGBA")
    return [sheet.crop((i * FRAME, 0, (i + 1) * FRAME, FRAME)) for i in range(ARTIST_FRAMES)]


def b64(im: Image.Image) -> str:
    buf = io.BytesIO()
    im.save(buf, "PNG")
    return base64.b64encode(buf.getvalue()).decode()


def flat(im: Image.Image, bg=(40, 40, 48)) -> Image.Image:
    base = Image.new("RGB", im.size, bg)
    base.paste(im, mask=im.split()[3])
    return base


def jobs(frames: list[Image.Image]) -> list[tuple[str, dict]]:
    desc = "the same small green goblin, same outfit and colours, facing left, full body, plain background"
    hit = f"{desc}, recoiling from a hit: flinching backwards, head snapped back, eyes squeezed shut, still standing upright"
    refs = [b64(flat(frames[i])) for i in (0, 1, 3, 5)]
    idle = b64(flat(frames[0]))
    return [
        ("A_pro_hit", {"prompt_style": "rd_pro__default", "reference_images": refs, "prompt": hit}),
        ("B_core_hit", {"prompt_style": "rd_core__default", "reference_images": refs, "prompt": hit}),
        ("C_edit_hit", {"prompt_style": "rd_pro__edit", "input_image": idle,
                        "prompt": "make the goblin flinch backwards as if just hit, head snapped back, eyes squeezed shut, keep him standing upright and facing left"}),
        ("E_edit_hit", {"prompt_style": "rd_pro__edit", "input_image": idle, "num_images": 4,
                        "prompt": "the goblin staggers backwards from a blow to the chest: torso and head leaning back, wincing with eyes shut, sword arm lowered and hanging down, both feet on the ground, facing left, no effects, no sparks, no motion lines"}),
        ("D_edit_dead", {"prompt_style": "rd_pro__edit", "input_image": idle,
                         "prompt": "make the goblin defeated: knocked out, slumped down onto his knees, head drooping, eyes as X marks, facing left"}),
    ]


def generate(check: bool) -> None:
    import requests

    key = os.environ["RD_API_KEY"]
    frames = artist_frames()
    cols = sorted({p[:3] for f in frames for p in f.getdata() if p[3] > 0})
    pal = Image.new("RGB", (len(cols), 1))
    pal.putdata(cols)
    OUT.mkdir(parents=True, exist_ok=True)

    def post(payload: dict) -> dict:
        headers = {"X-RD-Token": key}
        if not payload.get("check_cost"):
            headers["Idempotency-Key"] = str(uuid.uuid4())
        r = requests.post(API, headers=headers, json=payload, timeout=60)
        if r.status_code >= 400:
            raise SystemExit(f"HTTP {r.status_code}: {r.text[:500]}")
        return r.json()

    total = 0.0
    only = [a.split("=", 1)[1] for a in sys.argv if a.startswith("--only=")]
    for name, extra in jobs(frames):
        if only and name not in only:
            continue
        payload = {"width": FRAME, "height": FRAME, "num_images": 2, "remove_bg": True,
                   "input_palette": b64(pal), **extra}
        if check:
            d = post({**payload, "check_cost": True})
            print(f"{name}: ${d.get('balance_cost')}")
            total += float(d.get("balance_cost") or 0)
            continue
        task_id = post(payload)["task_id"]
        while True:
            t = requests.get(f"{API}/tasks/{task_id}", headers={"X-RD-Token": key}, timeout=60).json()
            if t["status"] not in ("pending", "running", "queued", "accepted"):
                break
            time.sleep(3)
        if "result" not in t:
            print(f"{name}: FAILED {json.dumps(t)[:300]}")
            continue
        res = t["result"]
        for i, im in enumerate(res.get("base64_images", [])):
            (OUT / f"{name}_{i}.png").write_bytes(base64.b64decode(im))
        print(f"{name}: ${res.get('balance_cost')}, remaining ${res.get('remaining_balance')}")
        total += float(res.get("balance_cost") or 0)
    print(f"TOTAL ${total:.2f}")


REACTIONS = ROOT / "assets" / "sprites" / "monsters" / "goblin_reactions.png"


def splice() -> None:
    """Write the chosen frames to their OWN T1 sheet; Leo's goblin.png is never opened for writing."""
    out = Image.new("RGBA", (FRAME * 2, FRAME), (0, 0, 0, 0))
    for slot, pick in ((0, HIT_PICK), (1, DEAD_PICK)):
        im = Image.open(OUT / f"{pick}.png").convert("RGBA")
        dy = BASELINE_Y - (im.getbbox()[3] - 1)  # sit the feet on Leo's baseline
        out.paste(im, (FRAME * slot, dy), im)
    out.save(REACTIONS)
    print(f"wrote {REACTIONS.relative_to(ROOT)} {out.size}  (frame 0 = hit, 1 = dead)")


if __name__ == "__main__":
    if "--splice" in sys.argv:
        splice()
    elif "--generate" in sys.argv or "--check" in sys.argv:
        generate(check="--check" in sys.argv)
    else:
        print(__doc__)
