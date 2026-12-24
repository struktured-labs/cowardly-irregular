#!/usr/bin/env python3
"""Ghost and Cursed Armor, one creature per sheet (T1, RetroDiffusion). The old sheets held a different creature in each frame.

struktured on 2026-12-23: "world 1 art redo is good ship it". Per monster one rd_pro__default still at 128 px, then four
rd_advanced_animation__custom_action strips of 4 frames. Looked at, facing right throughout. Raw strips: tmp/mon/ (gitignored).

    uv run --no-project --with pillow python tools/gen_ghost_and_armor_rd.py      # tmp/mon/ -> the two sheets and their rows

Prompts: "a restless swamp ghost: a pale blue-white hooded spirit with a hollow face, two cold glowing eyes, long tattered robe
that ends in wisps" / "an empty haunted suit of dark iron plate armor, purple ghost fire behind the visor and in the joints,
tattered crimson cape, a broad greatsword".
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
RAW, MANIFEST = ROOT / "tmp/mon", ROOT / "data/sprite_manifest.json"
CELL, OUT = 128, 256
USE = {
    "ghost": {"idle": [0, 1, 2, 3], "attack": [3, 0, 1, 2], "hit": [1, 2], "dead": [0, 1, 2, 3]},
    "cursed_armor": {"idle": [0, 1, 2, 3], "attack": [0, 1, 2, 3], "hit": [2, 3], "dead": [0, 1, 2, 3]},
}
BACK = {"ghost": (120, 70, 40), "cursed_armor": (40, 110, 60)}


def cut(cell: Image.Image, back: tuple[int, int, int]) -> Image.Image:
    """Clear the flat colour behind it everywhere, gaps in the robe included."""
    im = cell.convert("RGBA")
    rim = [im.getpixel(p)[:3] for i in range(CELL) for p in ((i, 0), (i, CELL - 1), (0, i), (CELL - 1, i))]
    key, px = max(set(rim), key=rim.count), im.load()
    assert max(abs(a - b) for a, b in zip(key, back)) < 24, f"unexpected background {key}"
    for y in range(CELL):
        for x in range(CELL):
            r, g, b, _ = px[x, y]
            near = max(abs(r - key[0]), abs(g - key[1]), abs(b - key[2])) < 26
            px[x, y] = (0, 0, 0, 0) if near else (r, g, b, 255)
    return im


def without_arc(im: Image.Image) -> Image.Image:
    """The swing came with a purple arc cut off by the frame's edge. The battle draws its own slash, so only the armor stays."""
    px = im.load()
    for y in range(CELL):
        for x in range(CELL):
            r, g, b, a = px[x, y]
            if a and (x >= 88 or y < 12 or (x >= 80 and y < 22)) and ((b > 120 and b > g + 40) or min(r, g, b) > 200):
                px[x, y] = (0, 0, 0, 0)
    left = {(x, y) for y in range(CELL) for x in range(CELL) if px[x, y][3]}
    while left:  # sparks of it that touch nothing
        spot, todo = set(), [left.pop()]
        while todo:
            x, y = todo.pop()
            spot.add((x, y))
            near = {(x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1)} & left
            left -= near
            todo += near
        for x, y in spot if len(spot) < 14 and max(x for x, _ in spot) >= 80 else ():
            px[x, y] = (0, 0, 0, 0)
    return im


def build(who: str) -> dict:
    frames, ranges = [], {}
    for anim, keep in USE[who].items():
        strip = Image.open(RAW / f"{who}_{anim}.png")
        ranges[anim] = {"start": len(frames), "end": len(frames) + len(keep) - 1}
        for i in keep:
            x, y = i % 2 * CELL, i // 2 * CELL
            frame = cut(strip.crop((x, y, x + CELL, y + CELL)), BACK[who])
            frames.append(without_arc(frame) if (who, anim) == ("cursed_armor", "attack") and i > 1 else frame)
    down = CELL - max(f.getbbox()[3] for f in frames[:4]) - 4
    sheet = Image.new("RGBA", (OUT * len(frames), OUT))
    for n, f in enumerate(frames):
        cell = Image.new("RGBA", (CELL, CELL))
        cell.paste(f, (0, down))
        sheet.paste(cell.resize((OUT, OUT), Image.Resampling.NEAREST), (n * OUT, 0))
    path = ROOT / f"assets/sprites/monsters/{who}.png"
    sheet.save(path, optimize=True)
    return {"animations": ranges, "drawn_facing": "right", "facing_reviewed": hashlib.sha256(path.read_bytes()).hexdigest(),
            "tier": "T1", "source": "AI (T1), RetroDiffusion rd_pro__default still + rd_advanced_animation__custom_action, 128 px "
            "doubled, 2026-12-23 (tools/gen_ghost_and_armor_rd.py). One creature in all frames; replaces a legacy sheet that held "
            "several, whose idle and attack were pinned to single frames (ruling 23683)."}


if __name__ == "__main__":
    data = json.loads(MANIFEST.read_text())
    for who in USE:
        row = data["monster_sheets"][who]
        for stale in ("flip_h", "flip_h_reason", "generator", "facing_baked_frames"):  # all about the old picture
            row.pop(stale, None)
        row.update(build(who))
    MANIFEST.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n")
