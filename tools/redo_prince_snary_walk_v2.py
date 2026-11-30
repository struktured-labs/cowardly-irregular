#!/usr/bin/env python3
"""Prince Snary overworld walk v2: 192x192, 48px cells, gpt-image-2.6-sunburst.

Generate a flat pixel-art sheet on a solid magenta background, then
nearest-neighbor downscale + 16-24 color quantize (no smoothing).
walk_right is the horizontal mirror of walk_left.
"""
from __future__ import annotations

import argparse, base64, io, json, os, sys
from pathlib import Path

from openai import OpenAI
from PIL import Image, ImageOps
import numpy as np
from scipy.ndimage import label

ROOT = Path(__file__).resolve().parent.parent
TMP = ROOT / "tmp" / "walk_v2"
TMP.mkdir(parents=True, exist_ok=True)

BATTLE = ROOT / "assets/sprites/monsters/prince_snary.png"
PORTRAIT = ROOT / "assets/sprites/portraits/prince_snary.png"
FIGHTER = ROOT / "assets/sprites/jobs/fighter/overworld.png"

MODEL = "gpt-image-2.6-sunburst"
HARD_CAP = 1.50
OUTLINE = (18, 14, 16)
CELL = 48

RATE_TEXT_IN = 5e-6
RATE_IMG_IN = 8e-6
RATE_IMG_OUT = 30e-6

PROMPT = """Create a CLASSIC 16-bit JRPG overworld walk-cycle PIXEL ART sprite sheet of Prince Snary.

Character (must match Reference Image 1 — his portrait and battle sprite, not a generic dragon):
- Small stocky green-skinned goblin body in a brown tunic/vest with a dark purple collar and a tiny gold buckle, brown boots, bare green arms.
- Head is a black/charcoal fire-dragon head with ember-orange cracks in the scales, one short stubby orange horn, glowing amber eyes, a visible snout and jaw, and a tiny gold three-point crown. NOT a featureless black circle.
- He may hold a small steel scimitar. Keep it tiny so the silhouette stays readable.
- Pompous, slightly top-heavy because of the dragon head. Companion scale, not a human knight.

Output — match this EXACTLY:
- A 4-row by 4-column GRID of equal square cells on a SOLID FLAT MAGENTA background (RGB 255,0,255). No transparency, no drop shadows, no ground shadows, no glow, no vignette.
- This is FLAT PIXEL ART: hard 1-pixel dark outlines, a small bold palette of about 16-24 colors, NO anti-aliasing, NO smooth gradients, NO painterly blending, NO photorealism. Every edge is a crisp pixel stairstep.
- The character fills about 80% of each cell vertically, feet almost at the bottom of the cell, horizontally centered. No overflow into neighboring cells.
- Camera: top-down 3/4 overworld view, same chibi proportions and scale as Reference Image 2 (a 48-pixel party walk sheet). Do not copy that fighter's clothes or hair.

Rows, top to bottom:
  Row 0 SOUTH — facing the viewer: dragon face visible (eyes, snout, horn, crown, ember cracks).
  Row 1 WEST — left profile.
  Row 2 EAST — right profile, a horizontal mirror of row 1.
  Row 3 NORTH — back view ONLY (back of the dragon head, crown, cape/tunic back; NO face, NO eyes).

Columns, left to right: stand, right-foot stride, stand, left-foot stride.

No labels, no borders, no watermarks, no text. Only the 4x4 grid on magenta."""


def cost_of(resp) -> tuple[float, dict]:
    usage = getattr(resp, "usage", None)
    info = {"model": MODEL, "source": "token_rates"}
    if usage is None:
        info.update(cost=0.08, source="fallback_estimate")
        return 0.08, info
    def g(o, n, d=0):
        if o is None: return d
        return o.get(n, d) if isinstance(o, dict) else getattr(o, n, d)
    details = g(usage, "input_tokens_details", None)
    text_in = g(details, "text_tokens", 0) if details is not None else 0
    img_in = g(details, "image_tokens", 0) if details is not None else 0
    in_total = g(usage, "input_tokens", 0)
    out_total = g(usage, "output_tokens", 0)
    if not text_in and not img_in:
        text_in = in_total
    out_det = g(usage, "output_tokens_details", None)
    img_out = g(out_det, "image_tokens", 0) if out_det is not None else out_total
    cost = text_in * RATE_TEXT_IN + img_in * RATE_IMG_IN + img_out * RATE_IMG_OUT
    info.update(text_in=int(text_in), img_in=int(img_in), img_out=int(img_out),
                input_tokens=int(in_total), output_tokens=int(out_total),
                cost=round(cost, 4), usage_raw=str(usage)[:600])
    return cost, info


def pad_to_square(img: Image.Image, size: int = 1024) -> bytes:
    img = img.convert("RGBA")
    w, h = img.size
    s = min(size / w, size / h)
    nw, nh = max(1, int(w * s)), max(1, int(h * s))
    img = img.resize((nw, nh), Image.NEAREST)
    sq = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    sq.paste(img, ((size - nw) // 2, (size - nh) // 2), img)
    buf = io.BytesIO(); sq.save(buf, format="PNG"); return buf.getvalue()


def identity_plate() -> Image.Image:
    plate = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    port = Image.open(PORTRAIT).convert("RGBA").resize((512, 512), Image.NEAREST)
    plate.paste(port, (0, 256), port)
    battle = Image.open(BATTLE).convert("RGBA")
    for i, y in enumerate((80, 400, 720)):
        fr = battle.crop((i * 128, 0, (i + 1) * 128, 128)).resize((256, 256), Image.NEAREST)
        plate.paste(fr, (700, y), fr)
    return plate


def chromakey(img: Image.Image, seed=(255, 0, 255), tol=48) -> Image.Image:
    a = np.array(img.convert("RGBA"))
    rgb = a[:, :, :3].astype(int)
    dist = np.abs(rgb - np.array(seed)).max(axis=2)
    bg = dist <= tol
    bg |= a[:, :, 3] < 16
    lab, _ = label(bg)
    border = set(np.unique(lab[0, :])) | set(np.unique(lab[-1, :])) | set(np.unique(lab[:, 0])) | set(np.unique(lab[:, -1]))
    border.discard(0)
    if border:
        a[np.isin(lab, list(border))] = (0, 0, 0, 0)
    a[a[:, :, 3] < 16] = (0, 0, 0, 0)
    return Image.fromarray(a, "RGBA")


def bands_1d(density, min_len=20, thresh=0.01):
    mask = density > thresh
    out = []; inb = False
    for i, v in enumerate(mask):
        if v and not inb:
            s = i; inb = True
        elif not v and inb:
            if i - s >= min_len:
                out.append((s, i))
            inb = False
    if inb and len(mask) - s >= min_len:
        out.append((s, len(mask)))
    return out


def detect_grid(img: Image.Image):
    a = np.array(img.convert("RGBA"))
    ink = a[:, :, 3] > 128
    rows = bands_1d(ink.mean(1), 30, 0.01)
    cells = []
    for y0, y1 in rows:
        xs = bands_1d(ink[y0:y1].mean(0), 30, 0.015)
        cells.append([(x0, y0, x1, y1) for x0, x1 in xs])
    return cells


def nn_to_cell(fig: Image.Image, cell: int = CELL, fill=0.84) -> Image.Image:
    fig = fig.convert("RGBA")
    a = np.array(fig)
    a[:, :, 3] = np.where(a[:, :, 3] >= 128, 255, 0)
    a[a[:, :, 3] == 0] = (0, 0, 0, 0)
    fig = Image.fromarray(a, "RGBA")
    bb = fig.getbbox()
    if not bb:
        return Image.new("RGBA", (cell, cell), (0, 0, 0, 0))
    fig = fig.crop(bb)
    w, h = fig.size
    target_h = max(8, int(round(cell * fill)))
    scale = target_h / h
    nw, nh = max(1, int(round(w * scale))), max(1, int(round(h * scale)))
    if nw > cell - 2:
        s = (cell - 2) / w
        nw, nh = cell - 2, max(1, int(round(h * s)))
    if nh > cell:
        s = cell / h
        nw, nh = max(1, int(round(w * s))), cell
    small = fig.resize((nw, nh), Image.NEAREST)
    out = Image.new("RGBA", (cell, cell), (0, 0, 0, 0))
    out.paste(small, ((cell - nw) // 2, cell - nh), small)
    return out


def add_outline(frame: Image.Image, color=OUTLINE) -> Image.Image:
    a = np.array(frame.convert("RGBA"))
    opa = a[:, :, 3] >= 128
    if not opa.any():
        return frame
    h, w = opa.shape
    ring = np.zeros_like(opa)
    for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
        shifted = np.zeros_like(opa)
        y0, y1 = max(0, dy), h + min(0, dy)
        x0, x1 = max(0, dx), w + min(0, dx)
        shifted[y0:y1, x0:x1] = opa[y0 - dy:y1 - dy, x0 - dx:x1 - dx]
        ring |= shifted
    ring &= ~opa
    a[ring] = (*color, 255)
    return Image.fromarray(a, "RGBA")


def drop_stray(frame: Image.Image, min_size=3) -> Image.Image:
    a = np.array(frame.convert("RGBA"))
    opa = a[:, :, 3] >= 128
    lab, n = label(opa)
    if n == 0:
        return frame
    sizes = np.bincount(lab.ravel()); sizes[0] = 0
    keep = sizes >= min_size
    keep[sizes.argmax()] = True
    a[~keep[lab]] = (0, 0, 0, 0)
    return Image.fromarray(a, "RGBA")


def snap_feet(frame: Image.Image, cell: int = CELL) -> Image.Image:
    bb = frame.getbbox()
    if not bb:
        return Image.new("RGBA", (cell, cell), (0, 0, 0, 0))
    out = Image.new("RGBA", (cell, cell), (0, 0, 0, 0))
    cropped = frame.crop(bb)
    x = (cell - cropped.width) // 2
    y = cell - cropped.height
    if y < 0:
        cropped = cropped.crop((0, cropped.height - cell, cropped.width, cropped.height))
        y = 0
    out.paste(cropped, (x, y), cropped)
    return out


def quantize_sheet(grid: Image.Image, colors: int = 22) -> Image.Image:
    a = np.array(grid.convert("RGBA"))
    al = a[:, :, 3]
    rgb = Image.fromarray(a[:, :, :3], "RGB")
    q = rgb.quantize(colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert("RGB")
    out = np.array(q.convert("RGBA"))
    out[:, :, 3] = np.where(al >= 128, 255, 0)
    out[out[:, :, 3] == 0] = (0, 0, 0, 0)
    return Image.fromarray(out, "RGBA")


def assemble(raw: Image.Image, cell: int = CELL) -> Image.Image:
    keyed = chromakey(raw)
    if np.array(keyed)[:, :, 3].mean() < 5:
        arr = np.array(raw.convert("RGBA"))
        h, w = arr.shape[:2]
        seeds = [tuple(int(x) for x in arr[y, x, :3]) for y, x in ((0, 0), (0, w - 1), (h - 1, 0), (h - 1, w - 1)) if arr[y, x, 3] > 16]
        if seeds:
            keyed = chromakey(raw, seed=seeds[0], tol=40)
    cells = detect_grid(keyed)
    print(f"[assemble] detected {len(cells)} rows, counts={[len(r) for r in cells]}")
    if len(cells) >= 4 and all(len(r) >= 4 for r in cells[:4]):
        use = cells[:4]; layout = "4row"
    elif len(cells) >= 3 and all(len(r) >= 2 for r in cells[:3]):
        use = cells[:3]; layout = "3row"
    else:
        W, H = keyed.size
        use = [[(c * W // 4, r * H // 4, (c + 1) * W // 4, (r + 1) * H // 4) for c in range(4)] for r in range(4)]
        layout = "even"
    print(f"[assemble] layout={layout}")

    def row_frames(boxes):
        out = []
        for box in boxes[:4]:
            x0, y0, x1, y1 = box
            pad = 8
            crop = keyed.crop((max(0, x0 - pad), max(0, y0 - pad), min(keyed.width, x1 + pad), min(keyed.height, y1 + pad)))
            fr = snap_feet(add_outline(drop_stray(nn_to_cell(crop, cell))), cell)
            out.append(fr)
        while len(out) < 4:
            out.append(out[-1] if out else Image.new("RGBA", (cell, cell), (0, 0, 0, 0)))
        return out

    if layout == "3row":
        front = row_frames(use[0]); side = row_frames(use[1]); back = row_frames(use[2])
        rows = [front, side, [ImageOps.mirror(f) for f in side], back]
    else:
        rows = [row_frames(r) for r in use]
        rows[2] = [ImageOps.mirror(f) for f in rows[1]]

    grid = Image.new("RGBA", (cell * 4, cell * 4), (0, 0, 0, 0))
    for r, frames in enumerate(rows):
        for c, f in enumerate(frames):
            grid.paste(snap_feet(f, cell), (c * cell, r * cell), f)
    fixed = Image.new("RGBA", grid.size, (0, 0, 0, 0))
    for r in range(4):
        for c in range(4):
            fr = snap_feet(grid.crop((c * cell, r * cell, (c + 1) * cell, (r + 1) * cell)), cell)
            fixed.paste(fr, (c * cell, r * cell), fr)
    return quantize_sheet(fixed, 22)


def call_model(client, refs, size, quality, already):
    ceiling = 0.35 if ("1536" in size or "2048" in size) else 0.20
    if already + ceiling > HARD_CAP:
        raise SystemExit(f"cap ${HARD_CAP} would be exceeded (already {already}+ceiling {ceiling})")
    kwargs = dict(model=MODEL, image=list(refs), prompt=PROMPT, size=size, quality=quality, n=1)
    try:
        resp = client.images.edit(**kwargs, complexity="high")
    except TypeError:
        resp = client.images.edit(**kwargs)
    except Exception as e:
        if "complexity" in str(e).lower() or "unexpected" in str(e).lower() or "unknown" in str(e).lower():
            resp = client.images.edit(**kwargs)
        else:
            raise
    raw_b64 = resp.data[0].b64_json
    raw = Image.open(io.BytesIO(base64.b64decode(raw_b64))).convert("RGBA")
    return raw, resp


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--assemble-only", action="store_true")
    ap.add_argument("--raw", type=Path, default=TMP / "gpt_raw.png")
    ap.add_argument("--size", default="1536x1536")
    ap.add_argument("--quality", default="high")
    ap.add_argument("--already-spent", type=float, default=0.0)
    args = ap.parse_args()

    if not args.assemble_only:
        if not os.environ.get("OPENAI_API_KEY"):
            print("ERROR: OPENAI_API_KEY is not set", file=sys.stderr); return 1
        ident = identity_plate(); ident.save(TMP / "ref_identity.png")
        fmt = Image.open(FIGHTER).convert("RGBA"); fmt.save(TMP / "ref_format.png")
        refs = [
            ("ref_identity.png", pad_to_square(ident, 1024), "image/png"),
            ("ref_format.png", pad_to_square(fmt, 1024), "image/png"),
        ]
        client = OpenAI()
        size = args.size
        print(f"[gen] {MODEL} quality={args.quality} size={size}")
        try:
            raw, resp = call_model(client, refs, size, args.quality, args.already_spent)
        except Exception as e:
            if size != "1024x1024":
                print(f"[gen] {size} failed: {type(e).__name__}: {e}\n[gen] falling back to 1024x1024")
                size = "1024x1024"
                raw, resp = call_model(client, refs, size, args.quality, args.already_spent)
            else:
                raise
        raw.save(args.raw)
        cost, info = cost_of(resp)
        info.update(size=size, quality=args.quality, already_spent=args.already_spent,
                    total=round(args.already_spent + cost, 4))
        (TMP / "spend.json").write_text(json.dumps(info, indent=2) + "\n")
        print(f"[gen] saved {args.raw} {raw.size} cost=${cost:.4f} total=${info['total']:.4f} via {info['source']}")
        if info["total"] > HARD_CAP:
            print(f"WARNING: exceeded cap ${HARD_CAP}", file=sys.stderr)
    else:
        if not args.raw.exists():
            print(f"ERROR: no raw at {args.raw}", file=sys.stderr); return 1
        raw = Image.open(args.raw).convert("RGBA")
        print(f"[assemble] loaded {args.raw} {raw.size}")

    grid = assemble(raw, CELL)
    out = TMP / "prince_snary_overworld_v2.png"
    grid.save(out)
    print(f"[assemble] wrote {out} {grid.size}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
