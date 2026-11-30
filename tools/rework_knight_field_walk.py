#!/usr/bin/env python3
"""Rework the fighter's overworld walk sheet from its OWN pixels (struktured 2026-11-29:
"I like the art" / "proportions and lack of body movement when walking are the main issues").

No redraw: every output pixel is a pixel of the input sheet. Two passes per facing row:
  1. PROPORTIONS -- sturdier/chibier: duplicate the least-visible interior columns (head a little,
     body more) and drop the least-visible leg/torso rows. Feet stay on the bottom row.
  2. WHOLE-BODY RIG -- the sheet is split into rigid parts (head, torso, arms+sword, legs) by a
     per-facing label map; contact frames (1, 3) get a 1px body drop, opposite arm swing,
     torso sway (front/back) or forward lean (sides). Parts move RIGIDLY, so the head never
     re-draws between frames (the 2026-05-02 "face swivels" complaint stays fixed).
Frame 0 stays the neutral pose because OverworldPlayer shows it as the idle frame.

Usage: rework_knight_field_walk.py IN.png OUT.png   (48px cells, rows down/left/right/up)
"""
import sys
import numpy as np
from PIL import Image

FS = 48
HEAD, TORSO, LEGS, ARM_A, ARM_B = 1, 2, 3, 4, 5

# Per-facing geometry in SOURCE pixels (read off the 2026-10-30 sheet, identical for its world
# variants). head_end = first non-head row; hip = first leg row. Arms are column/row boxes.
# sway/lean: torso dx per frame (lean also carries the head; sway leaves it so the face never slides).
FACING = {
    0: dict(name="down", head_end=18, hip=33, elbow=26, arm_a=((10, 17), (22, 47)), arm_b=((30, 37), (22, 33)),
            widen=(2, 6), cut=(1, 2), swing="vert", sway=(0, 1, 0, -1), lean=(0, 0, 0, 0)),
    3: dict(name="up", head_end=17, hip=35, elbow=28, arm_a=((12, 19), (24, 35)), arm_b=((29, 36), (24, 47)),
            widen=(2, 6), cut=(1, 2), swing="vert", sway=(0, -1, 0, 1), lean=(0, 0, 0, 0)),
    1: dict(name="left", head_end=19, hip=37, lean_split=28, arm_a=None, arm_b=None,
            widen=(1, 4), leg_widen=False, cut=(2, 0), swing="side", sway=(0, 0, 0, 0), lean=(0, -1, 0, -1)),
    2: dict(name="right", head_end=19, hip=37, lean_split=28, arm_a=None, arm_b=None,
            widen=(1, 4), leg_widen=False, cut=(2, 0), swing="side", sway=(0, 0, 0, 0), lean=(0, 1, 0, 1)),
}
BOB = (0, 1, 0, 1)            # contact frames sit 1px lower
ARM_A_LIFT = (0, -1, 0, 0)    # the arm swinging FORWARD reads as a 1px lift in a front/back view;
ARM_B_LIFT = (0, 0, 0, -1)    # A swings forward on frame 1, B on frame 3, the back arm just rides the bob


def labels_for(frame, cfg, col, facing):
    h, w = frame.shape[:2]
    lab = np.zeros((h, w), np.uint8)
    op = frame[..., 3] > 0
    yy, xx = np.mgrid[0:h, 0:w]
    lab[op & (yy < cfg["head_end"])] = HEAD
    lab[op & (yy >= cfg["head_end"]) & (yy < cfg["hip"])] = TORSO
    lab[op & (yy >= cfg["hip"])] = LEGS
    for key, tag in (("arm_a", ARM_A), ("arm_b", ARM_B)):
        box = cfg[key]
        if box:
            (x0, x1), (y0, y1) = box
            lab[op & (xx >= x0) & (xx < x1) & (yy >= y0) & (yy < y1) & (yy >= cfg["head_end"])] = tag
    if cfg["swing"] == "side":
        # The sword and the hand on it, picked by COLOUR: steel = low-saturation light pixels,
        # hand = skin tones, below the shoulder. They swing as one rigid piece.
        rgb = frame[..., :3].astype(int)
        mx, mn = rgb.max(-1), rgb.min(-1)
        steel = op & (mx - mn < 40) & (mx > 90) & (yy > cfg["head_end"] + 8)
        skin = op & (rgb[..., 0] > 170) & (rgb[..., 1] > 120) & (rgb[..., 2] > 80) & (rgb[..., 0] - rgb[..., 2] > 40) & (yy > cfg["head_end"] + 8)
        lab[steel | skin] = ARM_A
    return lab


def pick(costs, n, lo, hi, spacing=2):
    order = sorted(range(lo, hi), key=lambda i: costs[i])
    chosen = []
    for i in order:
        if len(chosen) == n:
            break
        if all(abs(i - c) >= spacing for c in chosen):
            chosen.append(i)
    return sorted(chosen)


def col_cost(stack, x):
    a, b = stack[:, :, x].astype(int), stack[:, :, x + 1].astype(int)
    alpha_mis = ((a[..., 3] > 0) != (b[..., 3] > 0)).sum() * 400
    both = (a[..., 3] > 0) & (b[..., 3] > 0)
    return alpha_mis + np.abs(a[..., :3] - b[..., :3]).sum(-1)[both].sum()


def row_cost(stack, y):
    a, b = stack[:, y].astype(int), stack[:, y + 1].astype(int)
    alpha_mis = ((a[..., 3] > 0) != (b[..., 3] > 0)).sum() * 400
    both = (a[..., 3] > 0) & (b[..., 3] > 0)
    return alpha_mis + np.abs(a[..., :3] - b[..., :3]).sum(-1)[both].sum()


def widen_band(frames, labs, y0, y1, n, cx, anchor_left=False, taper=0):
    """Duplicate n low-contrast interior columns in rows [y0,y1), keeping column cx fixed (or the
    LEFT edge fixed when anchor_left). With taper > 0 the last `taper` rows duplicate fewer columns,
    ramping down to none, so the widened band meets the unwidened one on a diagonal instead of a
    hard step (v2: the side torso used to overhang the hips by a 4px ledge)."""
    stack = np.stack([f[y0:y1] for f in frames])
    op = stack[..., 3].max(0).max(0) > 0
    xs = np.where(op)[0]
    if len(xs) == 0 or n == 0:
        return
    costs = {x: col_cost(stack, x) for x in range(xs[0] + 2, xs[-1] - 2)}
    ranked = sorted(pick(costs, n, xs[0] + 2, xs[-1] - 2), key=lambda x: costs[x])
    for y in range(y0, y1):
        k = n
        if taper and y >= y1 - taper:
            k = int(round(n * (y1 - y) / float(taper + 1)))
        dups = set(ranked[:k])
        src = []
        for x in range(FS):
            src.append(x)
            if x in dups:
                src.append(x)
        left = 0 if anchor_left else sum(1 for d in dups if d < cx)
        src = src[left:left + FS]
        for f, l in zip(frames, labs):
            f[y] = f[y][src]
            l[y] = l[y][src]


def cut_rows(frames, labs, rows):
    keep = [y for y in range(FS) if y not in rows]
    pad = len(rows)
    for i in range(len(frames)):
        f, l = frames[i], labs[i]
        nf = np.zeros_like(f); nl = np.zeros_like(l)
        nf[pad:] = f[keep]; nl[pad:] = l[keep]
        frames[i], labs[i] = nf, nl


def process_row(sheet, r):
    cfg = FACING[r]
    frames = [sheet[r * FS:(r + 1) * FS, c * FS:(c + 1) * FS].copy() for c in range(4)]
    labs = [labels_for(f, cfg, c, r) for c, f in enumerate(frames)]
    op = np.stack(frames)[..., 3].max(0) > 0
    xs = np.where(op.any(0))[0]
    ys = np.where(op.any(1))[0]
    cx = int(round((xs[0] + xs[-1]) / 2))
    bottom = ys[-1]
    # 1. proportions
    nh, nb = cfg["widen"]
    widen_band(frames, labs, 0, cfg["head_end"], nh, cx, anchor_left=not cfg.get("leg_widen", True))
    if cfg.get("leg_widen", True):
        widen_band(frames, labs, cfg["head_end"], FS, nb, cx)
    else:
        # Side-on strides are diagonals: duplicating or cutting leg columns/rows breaks them, so
        # the side facings widen the torso only and keep the legs exactly as drawn.
        # Front edge (the travel side) stays put over the feet; the extra width goes to the back and
        # tapers out over the last rows above the hips.
        widen_band(frames, labs, cfg["head_end"], cfg["hip"], nb, cx, anchor_left=True, taper=5)
    n_torso, n_legs = cfg["cut"]
    stack = np.stack(frames)
    tc = {y: row_cost(stack, y) for y in range(cfg["head_end"] + 3, cfg["hip"] - 2)}
    lc = {y: row_cost(stack, y) for y in range(cfg["hip"] + 2, bottom - 4)}
    rows = pick(tc, n_torso, cfg["head_end"] + 3, cfg["hip"] - 2) + (pick(lc, n_legs, cfg["hip"] + 2, bottom - 4) if n_legs else [])
    cut_rows(frames, labs, rows)
    # Source rows -> cut-sheet rows: everything above a dropped row slides down one.
    post = lambda y: y + sum(1 for r_ in rows if r_ > y)
    # 2. rig -- v2 (struktured 2026-11-30: "seams are only ok not great").
    # v1 slid parts past each other (shoulder pads labelled head stayed while the torso swayed,
    # boxed arms lifted out of their sockets, the side sword left holes). v2 moves the WHOLE upper
    # body as one piece and puts every remaining join on a row the art already breaks at, then
    # repairs the joins pixel by pixel (cleanup()).
    # ONE head for the whole row: frame 0's. The input's heads were locked only to within a few
    # pixels, and widening doubles any stray hair pixel that sits in a duplicated column.
    h0 = labs[0] == HEAD
    for c in range(1, 4):
        hc = labs[c] == HEAD
        frames[c][hc] = 0
        labs[c][hc] = 0
        frames[c][h0] = frames[0][h0]
        labs[c][h0] = HEAD
    out = []
    for c in range(4):
        f, l = frames[c], labs[c]
        bob = BOB[c]
        udx = cfg["sway"][c] + cfg["lean"][c]
        canvas = np.zeros_like(f)
        edge = edge_mask(f)
        cedge = np.zeros(edge.shape, bool)
        chead = np.zeros(edge.shape, bool)
        upper = (l == HEAD) | (l == TORSO) | (l == ARM_A) | (l == ARM_B)
        legs = l == LEGS
        if cfg["swing"] == "side":
            # The lean is a SHEAR, not a slide: rows above the torso's quietest row lean, rows below
            # stay over the hips, so the outline gets a single clean 1px step (how pixel art draws a
            # lean) instead of a torso sliding off its belt.
            split = post(cfg["lean_split"])
            yy = np.arange(FS)[:, None]
            lean_part = upper & (yy < split)
            hip_part = upper & (yy >= split)
            layers = [(legs, 0, 0), (hip_part, 0, bob), (lean_part, udx, bob)]
        else:
            # Arm swing bends at the ELBOW: only the forearm/hand/sword below the arm's quietest row
            # lifts, and it lifts INTO the arm (one upper-arm row is folded away), so the shoulder
            # never leaves its socket.
            fa_a = (l == ARM_A) & (np.arange(FS)[:, None] >= post(cfg["elbow"]))
            fa_b = (l == ARM_B) & (np.arange(FS)[:, None] >= post(cfg["elbow"]))
            body = upper & ~fa_a & ~fa_b
            layers = [(legs, 0, 0), (body, udx, bob),
                      (fa_a, udx, bob + ARM_A_LIFT[c]), (fa_b, udx, bob + ARM_B_LIFT[c])]
        for m, dx, dy in layers:
            ys_, xs_ = np.where(m)
            ny, nx = ys_ + dy, xs_ + dx
            ok = (ny >= 0) & (ny < FS) & (nx >= 0) & (nx < FS)
            canvas[ny[ok], nx[ok]] = f[ys_[ok], xs_[ok]]
            cedge[ny[ok], nx[ok]] = edge[ys_[ok], xs_[ok]]
            chead[ny[ok], nx[ok]] = (l == HEAD)[ys_[ok], xs_[ok]]
        if c in (1, 3):
            fixed = cleanup(canvas, cedge)
            # The head is never touched up: it moved rigidly, and the head-lock gate (and the
            # 2026-05-02 swivel complaint behind it) needs it pixel-identical to frame 0.
            # Gap-filling also must not plug the notches in his hair, so every row the head
            # occupies is restored wholesale.
            hrows = np.where(chead.any(1))[0]
            if len(hrows):
                fixed[:hrows[-1] + 1] = canvas[:hrows[-1] + 1]
            canvas = fixed
        out.append(canvas)
    return out


N4 = ((-1, 0), (1, 0), (0, -1), (0, 1))


def edge_mask(f):
    """Opaque pixels on the silhouette (a 4-neighbour is transparent or off-cell)."""
    op = f[..., 3] > 0
    pad = np.pad(op, 1)
    inner = pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:]
    return op & ~inner


def luma(px):
    return 0.299 * int(px[0]) + 0.587 * int(px[1]) + 0.114 * int(px[2])


def cleanup(img, was_edge):
    """Repair the joins a 1px part move leaves, using only colours already beside them."""
    img = img.copy()
    for _ in range(2):
        op = img[..., 3] > 0
        # a. GAPS: a transparent pixel walled in on two opposite sides is a hole the move tore,
        #    not silhouette. Fill from the wall above (the part that moved down left it), else left.
        fill = []
        for y in range(1, FS - 1):
            for x in range(1, FS - 1):
                if op[y, x]:
                    continue
                if op[y - 1, x] and op[y + 1, x]:
                    fill.append((y, x, img[y - 1, x]))
                elif op[y, x - 1] and op[y, x + 1]:
                    darker = img[y, x - 1] if luma(img[y, x - 1]) < luma(img[y, x + 1]) else img[y, x + 1]
                    fill.append((y, x, darker))
        for y, x, px in fill:
            img[y, x] = px
    op = img[..., 3] > 0
    # b. ORPHANS: a pixel with no 4-neighbour is a sliver left on the wrong side of a seam.
    for y in range(FS):
        for x in range(FS):
            if op[y, x] and not any(0 <= y + dy < FS and 0 <= x + dx < FS and op[y + dy, x + dx] for dy, dx in N4):
                img[y, x] = 0
    # c. OUTLINE: a pixel that was INTERIOR in its own part but now sits on the silhouette is an
    #    exposed cut face -- give it the darkest neighbouring colour so the outline stays unbroken.
    now_edge = edge_mask(img)
    src = img.copy()
    for y, x in zip(*np.where(now_edge & ~was_edge)):
        if luma(src[y, x]) < 70:
            continue
        nb = [src[y + dy, x + dx] for dy in (-1, 0, 1) for dx in (-1, 0, 1)
              if (dy or dx) and 0 <= y + dy < FS and 0 <= x + dx < FS and src[y + dy, x + dx][3] > 0]
        if nb:
            dark = min(nb, key=luma)
            if luma(dark) < luma(src[y, x]) - 30:
                img[y, x] = dark
    return img


def main(src, dst):
    sheet = np.array(Image.open(src).convert("RGBA"))
    assert sheet.shape[:2] == (FS * 4, FS * 4), sheet.shape
    res = np.zeros_like(sheet)
    for r in (0, 1, 3):
        for c, fr in enumerate(process_row(sheet, r)):
            res[r * FS:(r + 1) * FS, c * FS:(c + 1) * FS] = fr
    # RIGHT is the mirror of the reworked LEFT, cell by cell. The input's right row already was
    # (test_overworld_facing_regression pins it), and re-deriving it separately let the two rows
    # pick different columns to widen -- 12 sample diffs where that gate allows 8.
    for c in range(4):
        cell = res[1 * FS:2 * FS, c * FS:(c + 1) * FS]
        res[2 * FS:3 * FS, c * FS:(c + 1) * FS] = cell[:, ::-1]
    Image.fromarray(res).save(dst)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
