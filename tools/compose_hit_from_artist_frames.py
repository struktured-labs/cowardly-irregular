#!/usr/bin/env python3
"""Compose the take-damage ("hit") sheet of a job from ITS OWN frames. $0, deterministic, no API.

struktured 2026-12-01 (playing the moonshot build): "def missing take dmg animations ... for mage and
cleric at minimum". Root cause: mage/hit.png and cleric/hit.png were v3 LoRA gap-fills (2026-04-17) of
the OLD character designs. HybridSpriteLoader loads them (they are in the manifest animations list), so
on every hit the artist's green-robed mage / tall cleric swapped for a different, smaller blue wizard /
chibi cleric for half a second. The five meta jobs (necromancer, scriptweaver, skiptrotter, time_mage,
bossbinder) ship idle.png only, so a hit played nothing at all ("Animation 'hit' not found", skipped).
The bard's hit was four identical frames (a freeze).

Same rule as tools/compose_bard_artist_anims.py ("prefer the artist's frames over old T1 art"), now with
a real flinch instead of a freeze. Every pixel is the job's own pixel; the only operations are whole-pixel
translation and, where the job has no hurt pose of its own, a bottom-anchored nearest-neighbour squash.
No recolour: the engine's white hit flash (BattleJuice.flash_sprite) supplies the impact colour.

Sheet facing: artist/party sheets face LEFT (the enemy side) with no flip_h, so "back" is +x.

  hit (4f @ 8 fps, same count/rate as the sheets it replaces):
    f0  idle 0,            dx +8   contact: the whole figure snaps back
    f1  hurt pose 0,       dx +14  hunched, furthest from the blow
    f2  hurt pose 1,       dx +8   recovering
    f3  idle 0,            dx +2   back toward the ground line
  "hurt pose" = the artist's own `weak` strip when the job has one (mage, cleric, bard); otherwise idle 0
  squashed to 92% height, feet pinned to the same ground line.

Usage:  python3 tools/compose_hit_from_artist_frames.py [--dry-run]
"""
import argparse
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from tools.artist_guard import assert_writable  # refuses a write over artist pixels

ROOT = Path(__file__).resolve().parent.parent
JOBS = ROOT / "assets" / "sprites" / "jobs"
FRAME = 256

# (job, uses own `weak` strip?)
TARGETS = [
    ("mage", True), ("cleric", True), ("bard", True),
    ("necromancer", False), ("scriptweaver", False), ("skiptrotter", False),
    ("time_mage", False), ("bossbinder", False),
]
DX = [8, 14, 8, 2]
SQUASH = 0.92


def frame(sheet: Image.Image, i: int) -> Image.Image:
    return sheet.crop((i * FRAME, 0, (i + 1) * FRAME, FRAME))


def shift(img: Image.Image, dx: int) -> Image.Image:
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(img, (dx, 0))
    return out


def squash(img: Image.Image, factor: float) -> Image.Image:
    """Bottom-anchored vertical squash of the figure's own bbox, nearest-neighbour (crisp)."""
    bb = img.getchannel("A").getbbox()
    if bb is None:
        return img
    fig = img.crop(bb)
    h = max(1, round(fig.height * factor))
    fig = fig.resize((fig.width, h), Image.NEAREST)
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(fig, (bb[0], bb[3] - h))
    return out


def compose(job: str, own_weak: bool) -> Image.Image:
    idle = Image.open(JOBS / job / "idle.png").convert("RGBA")
    i0 = frame(idle, 0)
    if own_weak:
        weak = Image.open(JOBS / job / "weak.png").convert("RGBA")
        hurt = [frame(weak, 0), frame(weak, 1 if weak.width // FRAME > 1 else 0)]
    else:
        hurt = [squash(i0, SQUASH), squash(i0, SQUASH)]
    seq = [i0, hurt[0], hurt[1], i0]
    sheet = Image.new("RGBA", (FRAME * 4, FRAME), (0, 0, 0, 0))
    for k, (img, dx) in enumerate(zip(seq, DX)):
        sheet.paste(shift(img, dx), (k * FRAME, 0))
    return sheet


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    for job, own_weak in TARGETS:
        out = JOBS / job / "hit.png"
        sheet = compose(job, own_weak)
        print(f"{job}: hit.png 4f ({'own weak strip' if own_weak else 'idle squash'})")
        if not args.dry_run:
            assert_writable(str(out.relative_to(ROOT)))
            sheet.save(out)


if __name__ == "__main__":
    main()
