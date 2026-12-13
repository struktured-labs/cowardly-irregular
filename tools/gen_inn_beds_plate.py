#!/usr/bin/env python3
"""Paint the inn night's optional first shot (InnBedsShot): the guest room at night, five empty beds in a row.

struktured 2026-11-30 (t339u), "mildly curious about the heroes tucked": a brief interior beat before the painted
street, the CURRENT party asleep in the inn's beds. The room is painted here; the heroes are NOT painted: the game draws
each member's own battle sprite head on a pillow, tucked under the quilt (InnBedsShot). STAND-IN art, not the
artist's (docs/art/leo-request-list-2026-09-07.md).

gpt-image-2 paints the room with the night street plate's raw paint as its style reference, then the frame is cut to
16:9, cell-pixelized like the street plates (tools/gen_inn_night_plates.py) and quantized to the street night plate's
OWN palette, so the shot and the plates share inks. The five pillow anchors the game tucks heads into are measured
from the staged plate by hand and live in InnBedsShot.PILLOWS.

Usage (key from the sprites checkout's setenv, OPENAI_API_KEY only):
    uv run python tools/gen_inn_beds_plate.py              # paint + process into tmp/inn_night_plates/
    uv run python tools/gen_inn_beds_plate.py --process    # re-process the staged raw, no API call
    uv run python tools/gen_inn_beds_plate.py --deploy     # copy into assets/inn_night/
"""
from __future__ import annotations

import argparse
import base64
import io
import json
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_inn_night_plates as plates  # noqa: E402

ROOT = plates.ROOT
STAGE = plates.STAGE
OUT = plates.OUT
NAME = "inn_beds_room"

ROOM = ("The SAME 16-bit SNES JRPG pixel-art style, palette family and crisp outlines as the reference image, but now "
        "INSIDE the inn: a cosy guest room at night, seen straight-on from the foot of the beds and a little above. "
        "FIVE identical single wooden beds stand side by side in one row, evenly spaced across the whole width of the "
        "picture, their headboards against the back wall. Each bed has one plain pale pillow at its head and a "
        "patchwork quilt pulled smoothly up to just below the pillow. ALL FIVE BEDS ARE EMPTY: no people, no bodies, "
        "no lumps under the quilts. On the back wall above the beds: timber beams, one small window showing the starry "
        "night sky, a little framed picture. Between two beds a nightstand with a single candle giving a small warm "
        "glow; the rest of the room is in cool blue moonlight. Wooden plank floor in the foreground. No text, no "
        "letters, no UI, no people, no animals.")


def paint(quality: str) -> None:
    from openai import OpenAI
    client = OpenAI()
    ref = plates._png(STAGE / "night_raw.png")
    img, usage = plates._edit(client, ref, ROOM, quality)
    STAGE.mkdir(parents=True, exist_ok=True)
    img.save(STAGE / "beds_raw.png")
    with (STAGE / "usage.jsonl").open("a") as f:
        f.write(json.dumps({"plate": "beds", "quality": quality, "usage": usage}) + "\n")
    print(f"painted beds {usage}")


def process() -> None:
    raw = Image.open(STAGE / "beds_raw.png").convert("RGB")
    h = round(raw.width * 9 / 16)
    top = (raw.height - h) // 2
    cell = plates._pixelize(raw.crop((0, top, raw.width, top + h)))
    ## The street night plate's own inks: quantize onto its palette, no dither.
    pal_src = Image.open(STAGE / "inn_night_sky.png").convert("RGB").quantize(colors=plates.COLOURS, method=Image.MEDIANCUT,
                                                                             dither=Image.Dither.NONE)
    both = Image.new("RGB", (plates.W * 3, plates.H))
    both.paste(Image.open(STAGE / "inn_night_sky.png").convert("RGB"), (0, 0))
    both.paste(Image.open(STAGE / "inn_dawn_sky.png").convert("RGB"), (plates.W, 0))
    both.paste(cell, (plates.W * 2, 0))
    ## One shared 64-ink palette across the street plates and the room, so the room uses no ink the night does not.
    pal = both.quantize(colors=plates.COLOURS, method=Image.MEDIANCUT, dither=Image.Dither.NONE)
    room = cell.quantize(palette=pal, dither=Image.Dither.NONE).convert("RGBA")
    del pal_src
    room.save(STAGE / f"{NAME}.png")
    print(f"staged tmp/inn_night_plates/{NAME}.png {room.size}")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--process", action="store_true")
    ap.add_argument("--deploy", action="store_true")
    ap.add_argument("--quality", choices=["low", "medium", "high"], default="medium")
    args = ap.parse_args()
    if args.deploy:
        OUT.mkdir(parents=True, exist_ok=True)
        (OUT / f"{NAME}.png").write_bytes((STAGE / f"{NAME}.png").read_bytes())
        print(f"deployed assets/inn_night/{NAME}.png")
        return 0
    if not args.process:
        paint(args.quality)
    process()
    return 0


if __name__ == "__main__":
    sys.exit(main())
