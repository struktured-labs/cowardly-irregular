#!/usr/bin/env python3
"""Put back the piece a cell edge cut off a monster's fallen pose.

When these sheets were sliced, the left end of each fallen pose (a foot, a boot, a hem) stayed behind as a scrap on the
right edge of the hit frame, so it floated beside the monster when it was hit. The fallen pose has room on its right: it
is moved over by the scrap's width and the same pixels are joined on. Nothing is redrawn or rescaled.

Usage: uv run --with pillow --with numpy --with scipy python tools/rejoin_cut_frames.py <monster id> ... [--write]
Prints the row match for each pair; without --write it only reports. T1 sheets only.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

REPO = Path(__file__).resolve().parents[1]


def scrap_of(cell):
    """The largest detached piece that ends in a flat cut on the cell's right edge, as a mask, or None."""
    labels, n = ndimage.label(cell[..., 3] > 0, np.ones((3, 3)))
    if n < 2:
        return None
    sizes = np.bincount(labels.ravel())
    sizes[0] = 0
    on_edge = [i for i in set(labels[:, -1]) - {0, int(sizes.argmax())} if (labels[:, -1] == i).sum() >= 8]
    return labels == max(on_edge, key=lambda i: sizes[i]) if on_edge else None


def rejoin(sheet, w, hit, dead):
    a, b = sheet[:, hit * w:(hit + 1) * w], sheet[:, dead * w:(dead + 1) * w]
    mask = scrap_of(a)
    if mask is None:
        return "no scrap in frame %d" % hit
    ys, xs = np.where(mask)
    piece = np.where(mask[..., None], a, 0)[ys.min():ys.max() + 1, xs.min():]
    height, width = piece.shape[:2]
    room = w - 1 - int(np.where((b[..., 3] > 0).any(0))[0].max())
    if room < width:
        return "frame %d has %d px of room, the piece needs %d" % (dead, room, width)
    # The two frames may stand at different heights: line the cut up where the colours on both sides of it agree best.
    seam = piece[:, -1].astype(int)
    best = None
    for y in range(b.shape[0] - height + 1):
        other = b[y:y + height, 0].astype(int)
        outside = int((b[:y, 0, 3] > 0).sum() + (b[y + height:, 0, 3] > 0).sum())
        cost = np.abs(seam - other).sum() / height + 40 * outside
        if best is None or cost < best[0]:
            best = (cost, y)
    y = best[1]
    joined = np.zeros_like(b)
    joined[:, width:] = b[:, :w - width]
    joined[y:y + height, :width] = piece
    b[:] = joined
    a[mask] = 0
    return "frame %d -> %d: %dx%d px, up/down %+d, mean colour step at the seam %.0f" % (hit, dead, width, height, y - ys.min(), best[0])


def main(argv):
    ids = [x for x in argv if not x.startswith("--")]
    rows = json.loads((REPO / "data/sprite_manifest.json").read_text())["monster_sheets"]
    for mid in ids:
        row = rows[mid]
        if row.get("tier") != "T1":
            print(mid, "REFUSED: not T1")
            continue
        path = REPO / row["path"].removeprefix("res://")
        sheet = np.array(Image.open(path).convert("RGBA"))
        hits, dead = row["animations"]["hit"], row["animations"]["dead"]
        for k in range(hits["end"] - hits["start"] + 1):
            print(mid, rejoin(sheet, int(row["frame_width"]), hits["start"] + k, dead["start"] + k))
        if "--write" in argv:
            Image.fromarray(sheet).save(path)


if __name__ == "__main__":
    main(sys.argv[1:])
