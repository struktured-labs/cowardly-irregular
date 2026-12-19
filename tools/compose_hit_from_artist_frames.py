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

  --choreo-from-base (for world costumes whose job already has an artist-authored base `hit.png`, e.g.
  rogue's 5-frame Dec 3 flinch): measures per-frame height squash, whole-pixel horizontal/vertical shift,
  and near-white impact-streak pixels directly from the base `hit.png` vs `idle.png`, then transfers that
  exact choreography onto `idle_<suffix>.png` frame 0 (nearest-neighbour, $0, deterministic). Never writes
  over the base `hit.png` (requires a non-empty `--suffix`).

Usage:
  python3 tools/compose_hit_from_artist_frames.py [--dry-run] [--job JOB] [--suffix WORLD]
  python3 tools/compose_hit_from_artist_frames.py --choreo-from-base --job rogue --suffix suburban ...
  python3 tools/compose_hit_from_artist_frames.py --selftest
"""
import argparse
import sys
from pathlib import Path
from typing import List, Optional, Tuple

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
ALPHA_THRESHOLD = 10
STREAK_MIN_PIXELS = 16


def frame(sheet: Image.Image, i: int) -> Image.Image:
    return sheet.crop((i * FRAME, 0, (i + 1) * FRAME, FRAME))


def shift(img: Image.Image, dx: int, dy: int = 0) -> Image.Image:
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    out.paste(img, (dx, dy))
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


def _is_near_white(r: int, g: int, b: int, a: int) -> bool:
    if a < 200:
        return False
    mn = min(r, g, b)
    mx = max(r, g, b)
    return mn >= 225 and (mx - mn) <= 25


def _body_metrics(
    img: Image.Image,
    exclude_near_white: bool = False,
) -> Tuple[Tuple[int, int, int, int], float, Optional[Image.Image], int]:
    """Return (body_bbox, body_cx, streak_layer_or_none, streak_count) for one RGBA frame."""
    w, h = img.size
    px = img.load()
    min_x, min_y = w, h
    max_x, max_y = -1, -1
    sum_x = 0
    count = 0
    streak_coords: List[Tuple[int, int, Tuple[int, int, int, int]]] = []

    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a <= ALPHA_THRESHOLD:
                continue
            if exclude_near_white and _is_near_white(r, g, b, a):
                streak_coords.append((x, y, (r, g, b, a)))
                continue
            if x < min_x:
                min_x = x
            if x > max_x:
                max_x = x
            if y < min_y:
                min_y = y
            if y > max_y:
                max_y = y
            sum_x += x
            count += 1

    if count == 0:
        bb = img.getchannel("A").getbbox() or (0, 0, w, h)
        return bb, (bb[0] + bb[2]) / 2.0, None, 0

    streak_img: Optional[Image.Image] = None
    if len(streak_coords) >= STREAK_MIN_PIXELS:
        streak_img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        spx = streak_img.load()
        for x, y, rgba in streak_coords:
            spx[x, y] = rgba

    return (min_x, min_y, max_x + 1, max_y + 1), sum_x / count, streak_img, len(streak_coords)


def measure_choreography(
    base_idle0: Image.Image,
    base_hit: Image.Image,
) -> Tuple[float, int, List[Tuple[float, int, int, Optional[Image.Image]]]]:
    """Measure per-frame (h_ratio, dx, dy_bot, streak_layer) from base_hit relative to base_idle0."""
    ib, base_cx, _, _ = _body_metrics(base_idle0, exclude_near_white=True)
    ih = max(1, ib[3] - ib[1])
    n_frames = base_hit.width // FRAME
    if n_frames < 1:
        raise ValueError(f"base hit sheet too narrow: {base_hit.size}")
    steps: List[Tuple[float, int, int, Optional[Image.Image]]] = []
    for k in range(n_frames):
        f = frame(base_hit, k)
        bb, cx, streak, _ = _body_metrics(f, exclude_near_white=True)
        h_ratio = max(0.5, min(1.15, (bb[3] - bb[1]) / ih))
        dx = round(cx - base_cx)
        dy_bot = bb[3] - ib[3]
        steps.append((h_ratio, dx, dy_bot, streak))
    return base_cx, ib[3], steps


def transfer_choreography(
    base_idle0: Image.Image,
    base_hit: Image.Image,
    world_idle0: Image.Image,
) -> Image.Image:
    """Apply base_hit's measured flinch choreography and impact streaks onto world_idle0."""
    base_cx, base_by1, steps = measure_choreography(base_idle0, base_hit)
    wb, world_cx, _, _ = _body_metrics(world_idle0, exclude_near_white=False)
    streak_dx = round(world_cx - base_cx)
    streak_dy = wb[3] - base_by1

    sheet = Image.new("RGBA", (FRAME * len(steps), FRAME), (0, 0, 0, 0))
    for k, (h_ratio, dx, dy_bot, streak) in enumerate(steps):
        posed = shift(squash(world_idle0, h_ratio), dx, dy_bot)
        if streak is not None:
            aligned_streak = shift(streak, streak_dx, streak_dy)
            posed = Image.alpha_composite(posed, aligned_streak)
        sheet.paste(posed, (k * FRAME, 0))
    return sheet


def compose_choreo_from_base(job: str, suffix: str) -> Image.Image:
    """Compose hit_<suffix>.png by transferring base hit.png choreography onto idle_<suffix>.png."""
    if not suffix:
        raise ValueError("--choreo-from-base requires a non-empty --suffix (never overwrites base hit.png)")
    base_idle = Image.open(JOBS / job / "idle.png").convert("RGBA")
    base_hit = Image.open(JOBS / job / "hit.png").convert("RGBA")
    world_idle = Image.open(JOBS / job / f"idle_{suffix}.png").convert("RGBA")
    return transfer_choreography(frame(base_idle, 0), base_hit, frame(world_idle, 0))


def compose(job: str, own_weak: bool, suffix: str = "") -> Image.Image:
    """Compose a 4-frame hit strip from this job's own idle (and weak, when present).

    suffix="" writes the base artist sheet. A world suffix (e.g. "suburban") reads
    idle_<suffix>.png and, if it exists, weak_<suffix>.png, so a world costume
    flinches facing the same way as its (already correct) idle.
    """
    tag = f"_{suffix}" if suffix else ""
    idle = Image.open(JOBS / job / f"idle{tag}.png").convert("RGBA")
    i0 = frame(idle, 0)
    weak_path = JOBS / job / f"weak{tag}.png"
    if own_weak and weak_path.exists():
        weak = Image.open(weak_path).convert("RGBA")
        hurt = [frame(weak, 0), frame(weak, 1 if weak.width // FRAME > 1 else 0)]
    else:
        hurt = [squash(i0, SQUASH), squash(i0, SQUASH)]
    seq = [i0, hurt[0], hurt[1], i0]
    sheet = Image.new("RGBA", (FRAME * 4, FRAME), (0, 0, 0, 0))
    for k, (img, dx) in enumerate(zip(seq, DX)):
        sheet.paste(shift(img, dx), (k * FRAME, 0))
    return sheet


def _selftest() -> int:
    """Self-test choreography transfer on synthetic RGBA frames (zero disk writes)."""
    from PIL import ImageDraw

    # 1. Build synthetic base idle (100px tall figure, bottom at y=200, centered at x=120)
    base_idle0 = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
    ImageDraw.Draw(base_idle0).rectangle((90, 100, 149, 199), fill=(40, 80, 140, 255))

    # 2. Build synthetic 5-frame base hit with known squashes, shifts, and a white impact streak on f0
    spec = [
        (0.92, 0, -4, True),
        (0.88, -2, -4, False),
        (0.86, -1, -2, False),
        (0.78, 1, 0, False),
        (0.85, 1, 0, False),
    ]
    base_hit = Image.new("RGBA", (FRAME * len(spec), FRAME), (0, 0, 0, 0))
    for k, (ratio, dx, dy, has_streak) in enumerate(spec):
        f = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
        d = ImageDraw.Draw(f)
        h = round(100 * ratio)
        y1 = 199 + dy
        y0 = y1 - h + 1
        d.rectangle((90 + dx, y0, 149 + dx, y1), fill=(40, 80, 140, 255))
        if has_streak:
            # 36 near-white streak pixels (> STREAK_MIN_PIXELS)
            d.rectangle((86, 120, 91, 125), fill=(250, 250, 250, 255))
        base_hit.paste(f, (k * FRAME, 0))

    # 3. Build synthetic world costume shifted +10px right, distinct colour
    world_idle0 = Image.new("RGBA", (FRAME, FRAME), (0, 0, 0, 0))
    ImageDraw.Draw(world_idle0).rectangle((100, 100, 159, 199), fill=(160, 60, 50, 255))

    out1 = transfer_choreography(base_idle0, base_hit, world_idle0)
    out2 = transfer_choreography(base_idle0, base_hit, world_idle0)

    assert out1.size == (FRAME * 5, FRAME), f"expected 5 frames, got {out1.size}"
    assert out1.tobytes() == out2.tobytes(), "transfer_choreography is not deterministic"

    frames = [frame(out1, k) for k in range(5)]
    assert len({f.tobytes() for f in frames}) == 5, "all 5 output frames must be distinct"

    # Frame 0 must carry the 36 aligned white streak pixels; frame 2 must have 0 white pixels
    _, _, s0, c0 = _body_metrics(frames[0], exclude_near_white=True)
    _, _, s2, c2 = _body_metrics(frames[2], exclude_near_white=True)
    assert s0 is not None and c0 == 36, f"expected 36 streak pixels on f0, got {c0}"
    assert s2 is None and c2 == 0, f"expected 0 streak pixels on f2, got {c2}"

    # Frame 3 deepest crouch height must match 0.78 * 100 within +-1px
    bb3, _, _, _ = _body_metrics(frames[3], exclude_near_white=False)
    assert abs((bb3[3] - bb3[1]) - 78) <= 1, f"expected f3 height ~78, got {bb3[3] - bb3[1]}"

    # Empty suffix must be refused
    refused = False
    try:
        compose_choreo_from_base("rogue", "")
    except ValueError:
        refused = True
    assert refused, "compose_choreo_from_base must refuse empty suffix"

    print("compose_hit_from_artist_frames.py selftest: OK (5 checks)")
    return 0


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--selftest", action="store_true",
                    help="Run in-memory self-test and exit 0 on pass.")
    ap.add_argument("--choreo-from-base", action="store_true",
                    help="Transfer choreography + impact streaks from base hit.png onto idle_<suffix>.png.")
    ap.add_argument("--job", action="append", dest="jobs", default=None,
                    help="Only this job (repeatable). Default: every TARGETS job.")
    ap.add_argument("--suffix", action="append", dest="suffixes", default=None,
                    help="World costume suffix (e.g. suburban). Repeatable. Empty default is the base hit.png.")
    args = ap.parse_args()

    if args.selftest:
        raise SystemExit(_selftest())

    jobs = args.jobs or [j for j, _ in TARGETS]
    known = {j: own for j, own in TARGETS}
    suffixes = args.suffixes if args.suffixes is not None else [""]

    for job in jobs:
        if not args.choreo_from_base and job not in known:
            raise SystemExit(f"unknown job {job}; known: {', '.join(known)}")
        for suffix in suffixes:
            name = f"hit_{suffix}.png" if suffix else "hit.png"
            out = JOBS / job / name
            idle_name = f"idle_{suffix}.png" if suffix else "idle.png"
            idle_path = JOBS / job / idle_name
            if not idle_path.exists():
                raise SystemExit(f"missing source {idle_path}")
            if args.choreo_from_base:
                if not suffix:
                    raise SystemExit("--choreo-from-base requires a non-empty --suffix")
                sheet = compose_choreo_from_base(job, suffix)
                n_f = sheet.width // FRAME
                print(f"{job}: {name} {n_f}f (choreo from base hit.png)")
            else:
                own_weak = known[job]
                sheet = compose(job, own_weak, suffix)
                src = "own weak strip" if own_weak and (JOBS / job / (f"weak_{suffix}.png" if suffix else "weak.png")).exists() else "idle squash"
                print(f"{job}: {name} 4f ({src})")
            if not args.dry_run:
                assert_writable(str(out.relative_to(ROOT)))
                sheet.save(out)


if __name__ == "__main__":
    main()
