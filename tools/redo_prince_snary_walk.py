#!/usr/bin/env python3
"""Redo Prince Snary's overworld walk sheet to match his battle/portrait quality.

Keeps the game format: 128x128 RGBA, 32x32 cells, 4 rows
(walk_down, walk_left, walk_right, walk_up) x 4 frames.
walk_right is the horizontal mirror of walk_left (pipeline convention).

Usage (key already in the environment; never print it):
  /home/struktured/projects/cowir-sprites/.venv/bin/python tools/redo_prince_snary_walk.py
  ... --assemble-only   # reuse a saved raw 1024 sheet
"""
from __future__ import annotations

import argparse
import base64
import io
import json
import os
import sys
from pathlib import Path

from openai import OpenAI
from PIL import Image, ImageOps, ImageFilter
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
TMP = ROOT / "tmp" / "walk_redo"
TMP.mkdir(parents=True, exist_ok=True)

OW_PATH = ROOT / "assets/sprites/monsters/overworld/prince_snary.png"
BATTLE_PATH = ROOT / "assets/sprites/monsters/prince_snary.png"
PORTRAIT_PATH = ROOT / "assets/sprites/portraits/prince_snary.png"
FIGHTER_OW = ROOT / "assets/sprites/jobs/fighter/overworld.png"
GOBLIN_OW = ROOT / "assets/sprites/monsters/overworld/goblin.png"

# gpt-image-1 published list prices from cowir-sprites tools (2026-04).
# gpt-image-1.5 / gpt-image-2: prefer usage-token cost when the API returns it.
LIST_COST = {
    "gpt-image-1": {"low": 0.02, "medium": 0.07, "high": 0.19},
    "gpt-image-1.5": {"low": 0.02, "medium": 0.08, "high": 0.20},
    "gpt-image-2": {"low": 0.04, "medium": 0.10, "high": 0.25},
}
HARD_CAP = 4.50

CHAR_DESC = (
    "Prince Snary: a small goblin with a fire-dragon's head stitched onto his "
    "shoulders. The head is a black/charcoal fire-dragon skull with ember-orange "
    "cracks glowing in the scales, one short stubby orange horn on the snout, "
    "a slit glowing amber-orange eye, a tiny gold three-point crown perched on "
    "the head, and a visible snout and jaw (NOT a featureless black circle or "
    "blob). The body is a short stocky green-skinned goblin in a brown tunic "
    "or vest with a dark purple collar and a small gold buckle, bare green arms "
    "and legs, simple brown boots. A small dark cape may sit on the shoulders. "
    "He may carry a tiny curved scimitar in one hand, kept small so the 32-pixel "
    "silhouette stays readable. He is pompous and a little top-heavy because of "
    "the dragon head, but still a small companion, not a human knight."
)

PROMPT = f"""Generate a 4-direction walk-cycle sprite sheet for {CHAR_DESC}

Output format — match this exactly:
  - 1024x1024 canvas, transparent background (or flat mid-gray if transparency is unavailable), organized as a 4-row by 4-column GRID of 256x256 cells
  - Each cell contains ONE frame of the character. The character should fill about 75-85% of the cell vertically, feet near the bottom of the cell, horizontally centered, with a few pixels of padding and NO overflow into neighboring cells.
  - Top-down 3/4 JRPG overworld view (camera about 30 degrees above the horizon, classic 16-bit RPG overworld)

Row layout (top to bottom):
  Row 0: walking SOUTH (facing the viewer, front view — dragon face visible: snout, glowing eye, stubby orange horn, gold crown, ember cracks)
  Row 1: walking WEST (side profile facing left)
  Row 2: walking EAST (side profile facing right — a horizontal mirror of row 1, horn and crown stay on the same sides of his head)
  Row 3: walking NORTH (back view — character FACING AWAY from the camera. ONLY the back of the dragon head is visible — NO eyes, NO mouth, NO front of the snout. The crown and the stubby horn's rear are visible from behind, plus the cape/back of the brown tunic. THIS IS NOT NEGOTIABLE.)

Column layout (left to right) — standard 4-frame walk cycle:
  Col 0: standing / contact pose (legs together or slight stride)
  Col 1: right-foot-forward stride
  Col 2: standing / contact pose
  Col 3: left-foot-forward stride

Style:
  - 16-bit JRPG pixel-art aesthetic (Final Fantasy V, Chrono Trigger, EarthBound overworld sprites)
  - Crisp hard pixel boundaries, NO anti-aliasing, NO smooth airbrushed gradients, NO photorealism
  - Character identity (black fire-dragon head with ember cracks, stubby orange horn, gold crown, green goblin body, brown tunic, purple collar) MUST match Reference Image 1 (his portrait and battle sprite)
  - Walk-cycle craft, chibi proportions, and viewing angle should match the QUALITY of Reference Image 2 (a party overworld walk sheet). Do not copy that fighter's clothes, hair, or weapon. Snary is a small goblin with a dragon head.
  - This sheet will be downscaled to 32x32 pixel cells, so keep the silhouette bold and readable: clear head shape, clear crown, clear horn, clear torso, clear legs. Do not use tiny 1px noise.
  - Transparent background. Each cell is 256x256. No labels, no borders, no annotations, no watermark, no text.

Return only the 4x4 grid sprite sheet."""


def pad_to_square(img: Image.Image, size: int = 1024) -> bytes:
    img = img.convert("RGBA")
    w, h = img.size
    scale = min(size / w, size / h)
    nw, nh = max(1, int(w * scale)), max(1, int(h * scale))
    img = img.resize((nw, nh), Image.NEAREST)
    sq = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sq.paste(img, ((size - nw) // 2, (size - nh) // 2), img)
    buf = io.BytesIO()
    sq.save(buf, format="PNG")
    return buf.getvalue()


def battle_idle() -> Image.Image:
    im = Image.open(BATTLE_PATH).convert("RGBA")
    return im.crop((0, 0, 128, 128))


def make_identity_plate() -> Image.Image:
    """Portrait + battle idle (and a couple of battle poses) on a transparent 1024 canvas."""
    plate = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    portrait = Image.open(PORTRAIT_PATH).convert("RGBA")
    # 2x nearest so pixels stay hard
    portrait = portrait.resize((512, 512), Image.NEAREST)
    plate.paste(portrait, (0, 256), portrait)

    battle = Image.open(BATTLE_PATH).convert("RGBA")
    # first three frames (idle + start of attack), stacked
    for i, y in enumerate((80, 400, 720)):
        if i >= 3:
            break
        fr = battle.crop((i * 128, 0, (i + 1) * 128, 128)).resize((256, 256), Image.NEAREST)
        plate.paste(fr, (700, y), fr)
    return plate


def _strip_white_bg(img: Image.Image, color_tol: int = 28) -> Image.Image:
    from scipy.ndimage import label

    arr = np.array(img.convert("RGBA"))
    h, w = arr.shape[:2]
    rgb = arr[:, :, :3].astype(int)
    alpha = arr[:, :, 3]
    bg_candidate = np.zeros((h, w), dtype=bool)
    for sy, sx in [(0, 0), (0, w - 1), (h - 1, 0), (h - 1, w - 1)]:
        if alpha[sy, sx] == 0:
            continue
        seed_rgb = rgb[sy, sx]
        diff = np.abs(rgb - seed_rgb).max(axis=2)
        bg_candidate |= (diff <= color_tol)
    # also treat near-black uniform canvas as bg if corners are black/opaque
    # (some models fill with dark gray instead of white)
    bg_candidate |= (alpha == 0)
    labelled, n_components = label(bg_candidate)
    if n_components == 0:
        return img
    border_labels = set()
    border_labels.update(np.unique(labelled[0, :]))
    border_labels.update(np.unique(labelled[-1, :]))
    border_labels.update(np.unique(labelled[:, 0]))
    border_labels.update(np.unique(labelled[:, -1]))
    border_labels.discard(0)
    if not border_labels:
        return img
    bg_mask = np.isin(labelled, list(border_labels))
    arr[bg_mask] = (0, 0, 0, 0)
    return Image.fromarray(arr, "RGBA")


def _binarize_alpha(img: Image.Image, threshold: int = 128) -> Image.Image:
    r, g, b, a = img.split()
    a = a.point(lambda v: 255 if v >= threshold else 0)
    return Image.merge("RGBA", (r, g, b, a))


def _cell_to_chibi(cell: Image.Image, target: int = 32) -> Image.Image:
    cell = _strip_white_bg(cell.copy())
    bbox = cell.getbbox()
    if bbox:
        cell = cell.crop(bbox)
    cw, ch = cell.size
    side = max(cw, ch)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(cell, ((side - cw) // 2, (side - ch) // 2), cell)
    intermediate = max(target, target * 2 + target // 2)
    chibi = sq.resize((intermediate, intermediate), Image.LANCZOS).resize((target, target), Image.NEAREST)
    return _binarize_alpha(chibi)


def bottom_align(frame: Image.Image, target: int = 32, foot_pad: int = 0) -> Image.Image:
    """Place the figure in a target cell, feet at the bottom, horizontally centered."""
    frame = frame.convert("RGBA")
    bbox = frame.getbbox()
    if not bbox:
        return Image.new("RGBA", (target, target), (0, 0, 0, 0))
    cropped = frame.crop(bbox)
    cw, ch = cropped.size
    # If the crop is larger than the cell, scale down (nearest) to fit, keeping aspect.
    max_h = target - foot_pad
    max_w = target
    if cw > max_w or ch > max_h:
        scale = min(max_w / cw, max_h / ch)
        nw, nh = max(1, int(round(cw * scale))), max(1, int(round(ch * scale)))
        cropped = cropped.resize((nw, nh), Image.NEAREST)
        cw, ch = cropped.size
    out = Image.new("RGBA", (target, target), (0, 0, 0, 0))
    x = (target - cw) // 2
    y = target - foot_pad - ch
    if y < 0:
        y = 0
    out.paste(cropped, (x, y), cropped)
    return out


def extract_grid_cells(raw: Image.Image, rows: int, cols: int) -> list[list[Image.Image]]:
    raw = raw.convert("RGBA")
    # trim if the model returned a slightly non-square image
    w, h = raw.size
    cell_w, cell_h = w // cols, h // rows
    cells = []
    for r in range(rows):
        row = []
        for c in range(cols):
            row.append(raw.crop((c * cell_w, r * cell_h, (c + 1) * cell_w, (r + 1) * cell_h)))
        cells.append(row)
    return cells


def detect_row_count(raw: Image.Image) -> int:
    """Guess 3 vs 4 content rows from horizontal alpha density valleys."""
    img = _strip_white_bg(raw.convert("RGBA"))
    arr = np.array(img)
    alpha = arr[:, :, 3] > 0
    row_density = alpha.mean(axis=1)
    H = len(row_density)
    # count deep valleys in the interior
    # Prefer 4 if density is fairly even across 4 bands; else 3.
    def band_mass(n):
        masses = []
        for i in range(n):
            a, b = i * H // n, (i + 1) * H // n
            masses.append(float(row_density[a:b].mean()))
        return masses

    m4 = band_mass(4)
    m3 = band_mass(3)
    # A used band should have substantial ink
    used4 = sum(1 for m in m4 if m > 0.02)
    used3 = sum(1 for m in m3 if m > 0.02)
    if used4 == 4:
        return 4
    if used3 == 3 and used4 < 4:
        return 3
    return 4 if used4 >= used3 else 3


def head_lock_row(row_frames: list[Image.Image], head_frac: float = 0.55) -> list[Image.Image]:
    """Lock the upper body of frames 1+ to frame 0; animate legs only.

    0.55 (not 0.65) because Snary is top-heavy: the dragon head + tunic should
    stay still, but a 65% lock on a 32px sprite eats into the legs.
    """
    if len(row_frames) < 2:
        return row_frames
    f0_arr = np.array(row_frames[0])
    if f0_arr.shape[2] != 4:
        return row_frames
    alpha0 = f0_arr[:, :, 3] > 0
    if not alpha0.any():
        return row_frames
    ys = np.where(alpha0.any(axis=1))[0]
    y_top = int(ys.min())
    y_bot = int(ys.max())
    head_h = max(1, int((y_bot - y_top + 1) * head_frac))
    y_lock_end = min(f0_arr.shape[0], y_top + head_h)
    head_slice = f0_arr[y_top:y_lock_end, :, :].copy()
    out = [row_frames[0]]
    for f in row_frames[1:]:
        a = np.array(f).copy()
        a[y_top:y_lock_end, :, :] = head_slice
        out.append(Image.fromarray(a, "RGBA"))
    return out


def sample_palette(max_colors: int = 31) -> Image.Image:
    """Build a small RGBA palette from the approved battle + portrait art."""
    srcs = []
    portrait = Image.open(PORTRAIT_PATH).convert("RGBA")
    srcs.append(portrait)
    battle = Image.open(BATTLE_PATH).convert("RGBA")
    srcs.append(battle)
    # flatten opaque pixels
    pixels = []
    for im in srcs:
        arr = np.array(im)
        mask = arr[:, :, 3] > 128
        pts = arr[mask][:, :3]
        # subsample
        if len(pts) > 4000:
            idx = np.linspace(0, len(pts) - 1, 4000).astype(int)
            pts = pts[idx]
        pixels.append(pts)
    pts = np.concatenate(pixels, axis=0)
    # median-cut via PIL
    tmp = Image.new("RGB", (len(pts), 1))
    tmp.putdata([tuple(map(int, p)) for p in pts])
    pal = tmp.quantize(colors=max_colors, method=Image.Quantize.MEDIANCUT)
    pal_img = pal.convert("P")
    return pal_img


def quantize_to_palette(frame: Image.Image, pal_img: Image.Image) -> Image.Image:
    """Map opaque pixels onto the locked palette; keep transparency crisp."""
    frame = frame.convert("RGBA")
    arr = np.array(frame)
    alpha = arr[:, :, 3]
    rgb = Image.fromarray(arr[:, :, :3], "RGB")
    # Use a palette image. quantize with dither OFF for crisp pixels.
    q = rgb.quantize(palette=pal_img, dither=Image.Dither.NONE)
    q_rgb = q.convert("RGB")
    out = q_rgb.convert("RGBA")
    out_arr = np.array(out)
    out_arr[:, :, 3] = np.where(alpha >= 128, 255, 0)
    # clear RGB on transparent
    trans = out_arr[:, :, 3] == 0
    out_arr[trans] = (0, 0, 0, 0)
    return Image.fromarray(out_arr, "RGBA")


def assemble_from_4x4(raw: Image.Image, target: int = 32) -> Image.Image:
    cells = extract_grid_cells(raw, 4, 4)
    pal = sample_palette()
    rows = []
    for r in range(4):
        frames = []
        for c in range(4):
            chibi = _cell_to_chibi(cells[r][c], target)
            chibi = bottom_align(chibi, target, foot_pad=0)
            chibi = quantize_to_palette(chibi, pal)
            frames.append(chibi)
        frames = head_lock_row(frames, head_frac=0.55)
        frames = [bottom_align(f, target, foot_pad=0) for f in frames]
        rows.append(frames)
    # Force walk_right (row 2) to be the mirror of walk_left (row 1),
    # using whichever side profile looks more complete (more opaque pixels).
    def ink(frames):
        return sum(int((np.array(f)[:, :, 3] > 0).sum()) for f in frames)

    if ink(rows[2]) >= ink(rows[1]):
        src = rows[2]
        rows[1] = [ImageOps.mirror(f) for f in src]
        rows[2] = src
    else:
        src = rows[1]
        rows[2] = [ImageOps.mirror(f) for f in src]
        rows[1] = src

    # Re-align after mirror (mirror keeps alignment)
    grid = Image.new("RGBA", (target * 4, target * 4), (0, 0, 0, 0))
    for r, frames in enumerate(rows):
        for c, f in enumerate(frames):
            grid.paste(f, (c * target, r * target), f)
    return grid


def assemble_from_3row(raw: Image.Image, target: int = 32) -> Image.Image:
    """Front / right-side / back bands, then mirror the side into left/right."""
    H = raw.height
    row_h = H // 3
    pal = sample_palette()

    def row_chibis(y0, y1):
        band = raw.crop((0, y0, raw.width, y1))
        band = _strip_white_bg(band)
        # equal 4 slices if the band looks gridded, else try detection
        w = band.width
        frames = []
        for c in range(4):
            cell = band.crop((c * w // 4, 0, (c + 1) * w // 4, band.height))
            if cell.getbbox():
                frames.append(cell)
        if len(frames) < 2:
            # fall back to whole band as one figure
            frames = [band]
        # pad to 4 with stand/stride/stand/stride
        if len(frames) == 1:
            frames = [frames[0]] * 4
        elif len(frames) == 2:
            frames = [frames[0], frames[1], frames[0], frames[1]]
        elif len(frames) == 3:
            frames = [frames[0], frames[1], frames[0], frames[2]]
        else:
            frames = frames[:4]
        out = []
        for f in frames:
            chibi = _cell_to_chibi(f, target)
            chibi = bottom_align(chibi, target, foot_pad=0)
            chibi = quantize_to_palette(chibi, pal)
            out.append(chibi)
        out = head_lock_row(out, head_frac=0.55)
        return [bottom_align(f, target, foot_pad=0) for f in out]

    front = row_chibis(0, row_h)
    side = row_chibis(row_h, 2 * row_h)
    back = row_chibis(2 * row_h, 3 * row_h)
    left = [ImageOps.mirror(f) for f in side]
    grid = Image.new("RGBA", (target * 4, target * 4), (0, 0, 0, 0))
    for col, f in enumerate(front):
        grid.paste(f, (col * target, 0), f)
    for col, f in enumerate(left):
        grid.paste(f, (col * target, target), f)
    for col, f in enumerate(side):
        grid.paste(f, (col * target, target * 2), f)
    for col, f in enumerate(back):
        grid.paste(f, (col * target, target * 3), f)
    return grid


def usage_cost(resp, model: str, quality: str) -> tuple[float, dict]:
    info = {"model": model, "quality": quality, "source": "list_price"}
    usage = getattr(resp, "usage", None)
    if usage is not None:
        # Newer image models report token usage. Approximate if present.
        def g(obj, name, default=0):
            if obj is None:
                return default
            if isinstance(obj, dict):
                return obj.get(name, default)
            return getattr(obj, name, default)

        in_tok = g(usage, "input_tokens", 0) or g(usage, "input_tokens_details", 0)
        out_tok = g(usage, "output_tokens", 0)
        total = g(usage, "total_tokens", 0)
        # Some SDKs nest input_tokens_details
        info.update({
            "input_tokens": int(in_tok) if isinstance(in_tok, (int, float)) else 0,
            "output_tokens": int(out_tok) if isinstance(out_tok, (int, float)) else 0,
            "total_tokens": int(total) if isinstance(total, (int, float)) else 0,
            "usage_raw": str(usage)[:500],
        })
        # gpt-image-2 published-ish rates used in this project's spend log
        # (medium gens were ~$0.06 from 170 in / 1372 out, and ~$0.06 from 136 in / 1756 out).
        # Use a conservative token estimate only when tokens exist:
        # $5 / 1M input, $40 / 1M output is a safe ceiling; prefer list if tokens look empty.
        if info["output_tokens"] or info["input_tokens"]:
            est = info["input_tokens"] * 5e-6 + info["output_tokens"] * 40e-6
            info["source"] = "token_estimate"
            info["cost"] = round(est, 4)
            return est, info
    est = LIST_COST.get(model, LIST_COST["gpt-image-1"]).get(quality, 0.20)
    info["cost"] = est
    return est, info


def call_model(client: OpenAI, refs: list[tuple[str, bytes]], model: str, quality: str) -> tuple[Image.Image, object]:
    kwargs = dict(
        model=model,
        image=list(refs),
        prompt=PROMPT,
        size="1024x1024",
        quality=quality,
        n=1,
    )
    # transparent background is supported on some newer models
    try:
        resp = client.images.edit(**kwargs, background="transparent")
    except TypeError:
        resp = client.images.edit(**kwargs)
    except Exception as e:
        msg = str(e).lower()
        if "background" in msg or "unexpected" in msg or "unknown" in msg:
            resp = client.images.edit(**kwargs)
        else:
            raise
    raw_b64 = resp.data[0].b64_json
    raw_img = Image.open(io.BytesIO(base64.b64decode(raw_b64))).convert("RGBA")
    return raw_img, resp


def save_preview(grid: Image.Image, path: Path, scale: int = 4, gap: int = 2) -> None:
    """4x nearest preview of the 4x4 sheet with a thin gutter so cells don't touch."""
    cell = grid.width // 4
    out = Image.new("RGBA", (4 * (cell * scale + gap) + gap, 4 * (cell * scale + gap) + gap), (40, 40, 44, 255))
    for r in range(4):
        for c in range(4):
            fr = grid.crop((c * cell, r * cell, (c + 1) * cell, (r + 1) * cell))
            fr = fr.resize((cell * scale, cell * scale), Image.NEAREST)
            out.paste(fr, (gap + c * (cell * scale + gap), gap + r * (cell * scale + gap)), fr)
    path.parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--assemble-only", action="store_true")
    ap.add_argument("--raw", type=Path, default=TMP / "gpt_raw_1024.png")
    ap.add_argument("--model", default="gpt-image-1.5")
    ap.add_argument("--quality", default="high", choices=["low", "medium", "high"])
    ap.add_argument("--fallback-model", default="gpt-image-1")
    ap.add_argument("--rows", type=int, default=0, help="force 3 or 4 content rows; 0 = autodetect")
    ap.add_argument("--already-spent", type=float, default=0.0)
    args = ap.parse_args()

    spend_log = []
    raw_path = args.raw

    if not args.assemble_only:
        if not os.environ.get("OPENAI_API_KEY"):
            print("ERROR: OPENAI_API_KEY is not set", file=sys.stderr)
            return 1
        # Prepare refs
        ident = make_identity_plate()
        ident_path = TMP / "ref_identity.png"
        ident.save(ident_path)
        ident_bytes = pad_to_square(ident, 1024)

        if not FIGHTER_OW.exists():
            print(f"ERROR: missing format ref {FIGHTER_OW}", file=sys.stderr)
            return 1
        fmt = Image.open(FIGHTER_OW).convert("RGBA")
        fmt_path = TMP / "ref_format_fighter_ow.png"
        fmt.save(fmt_path)
        fmt_bytes = pad_to_square(fmt, 1024)

        refs = [
            ("ref_identity.png", ident_bytes, "image/png"),
            ("ref_format.png", fmt_bytes, "image/png"),
        ]
        # Cost pre-check (list price ceiling)
        ceiling = LIST_COST.get(args.model, LIST_COST["gpt-image-1"]).get(args.quality, 0.25)
        if args.already_spent + ceiling > HARD_CAP:
            print(f"ERROR: cap ${HARD_CAP:.2f} would be exceeded (already {args.already_spent:.2f} + ceiling {ceiling:.2f})",
                  file=sys.stderr)
            return 1

        client = OpenAI()
        model = args.model
        print(f"[gen] {model} quality={args.quality} size=1024x1024 refs=2 (identity, fighter-ow format)")
        try:
            raw_img, resp = call_model(client, refs, model, args.quality)
        except Exception as e:
            print(f"[gen] {model} failed: {type(e).__name__}: {e}")
            if not args.fallback_model or args.fallback_model == model:
                return 1
            model = args.fallback_model
            ceiling = LIST_COST.get(model, LIST_COST["gpt-image-1"]).get(args.quality, 0.25)
            if args.already_spent + ceiling > HARD_CAP:
                print("ERROR: fallback would exceed cap", file=sys.stderr)
                return 1
            print(f"[gen] falling back to {model}")
            raw_img, resp = call_model(client, refs, model, args.quality)

        raw_img.save(raw_path)
        cost, info = usage_cost(resp, model, args.quality)
        info["already_spent"] = args.already_spent
        info["total"] = round(args.already_spent + cost, 4)
        (TMP / "spend.json").write_text(json.dumps(info, indent=2) + "\n")
        print(f"[gen] saved {raw_path} size={raw_img.size} cost=${cost:.4f} via {info['source']} running_total=${info['total']:.4f}")
        if info["total"] > HARD_CAP:
            print(f"WARNING: running total exceeded cap ${HARD_CAP:.2f}", file=sys.stderr)
        spend_log.append(info)
    else:
        if not raw_path.exists():
            print(f"ERROR: no raw sheet at {raw_path}", file=sys.stderr)
            return 1
        raw_img = Image.open(raw_path).convert("RGBA")
        print(f"[assemble] loaded {raw_path} size={raw_img.size}")

    rows = args.rows or detect_row_count(raw_img)
    print(f"[assemble] using {rows} content rows")
    if rows == 3:
        grid = assemble_from_3row(raw_img, 32)
    else:
        grid = assemble_from_4x4(raw_img, 32)

    out_tmp = TMP / "prince_snary_overworld_new.png"
    grid.save(out_tmp)
    save_preview(grid, TMP / "prince_snary_overworld_new_4x.png", scale=4)
    # also 8x for inspection
    save_preview(grid, TMP / "prince_snary_overworld_new_8x.png", scale=8)
    print(f"[assemble] wrote {out_tmp} {grid.size}")
    print(f"[assemble] previews: {TMP / 'prince_snary_overworld_new_4x.png'} and _8x.png")
    return 0


if __name__ == "__main__":
    sys.exit(main())
