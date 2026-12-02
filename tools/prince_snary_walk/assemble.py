#!/usr/bin/env python3
"""Prince Snary walk v3: raw 1536 sheet (alpha cut-out) -> 192x192 sheet of 48px cells, rows down/left/right/up.
Steps: cell crop -> one global scale -> area downsample -> one global palette -> clean (outline, strays)
-> foot-pivot + head-registration (no jitter) -> col3 := col1 (stand) -> right := mirror(left)."""
import sys, json
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import label

CELL = 48; RAW_CELL = 384; FOOT_Y = 46; TARGET_H = float(sys.argv[3]) if len(sys.argv) > 3 else 39.0
OUTLINE = (20, 15, 20)


def rgb2lab(rgb):
    c = np.asarray(rgb, np.float64) / 255.0
    c = np.where(c > 0.04045, ((c + 0.055) / 1.055) ** 2.4, c / 12.92)
    M = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
    xyz = c @ M.T / np.array([0.95047, 1.0, 1.08883])
    f = np.where(xyz > 0.008856, np.cbrt(xyz), 7.787 * xyz + 16 / 116)
    return np.stack([116 * f[:, 1] - 16, 500 * (f[:, 0] - f[:, 1]), 200 * (f[:, 1] - f[:, 2])], 1)

def lab2rgb(lab):
    fy = (lab[:, 0] + 16) / 116; fx = fy + lab[:, 1] / 500; fz = fy - lab[:, 2] / 200
    f = np.stack([fx, fy, fz], 1)
    xyz = np.where(f ** 3 > 0.008856, f ** 3, (f - 16 / 116) / 7.787) * np.array([0.95047, 1.0, 1.08883])
    Mi = np.linalg.inv(np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]]))
    c = np.clip(xyz @ Mi.T, 0, 1)
    c = np.where(c > 0.0031308, 1.055 * c ** (1 / 2.4) - 0.055, 12.92 * c)
    return c * 255

def cells(raw):
    a = np.array(raw.convert("RGBA")).astype(np.float32)
    a[..., 3] = np.where(a[..., 3] >= 128, 255, 0)
    out = []
    for r in range(4):
        row = []
        for c in range(4):
            cell = a[r*RAW_CELL:(r+1)*RAW_CELL, c*RAW_CELL:(c+1)*RAW_CELL]
            m = cell[..., 3] > 0
            lab, n = label(m)
            if n > 1:  # keep components touching the central mass only
                sizes = np.bincount(lab.ravel()); sizes[0] = 0
                keep = np.isin(lab, [i for i in range(1, n+1) if sizes[i] >= 40])
                cell = cell.copy(); cell[~keep] = 0
            row.append(cell)
        out.append(row)
    return out

def bbox(m):
    ys = np.where(m.any(1))[0]; xs = np.where(m.any(0))[0]
    return xs.min(), ys.min(), xs.max()+1, ys.max()+1

def down(cell, scale):
    """Area-average premultiplied RGBA from raw size to raw*scale, return float RGBA at final res (canvas CELL, feet at FOOT_Y, centred)."""
    m = cell[..., 3] > 0
    x0, y0, x1, y1 = bbox(m)
    fig = cell[y0:y1, x0:x1]
    h, w = fig.shape[:2]
    nh, nw = max(1, round(h*scale)), max(1, round(w*scale))
    pm = fig.copy(); pm[..., :3] *= (pm[..., 3:4] / 255.0)
    im = Image.fromarray(np.dstack([pm[..., :3], pm[..., 3]]).astype(np.uint8), "RGBA")
    # PIL premult-agnostic: resize channels separately with BOX
    ch = [Image.fromarray(pm[..., i].astype(np.float32), "F").resize((nw, nh), Image.BOX) for i in range(4)]
    arr = np.stack([np.array(c) for c in ch], -1)
    al = arr[..., 3]
    rgb = np.where(al[..., None] > 1, arr[..., :3] / np.maximum(al[..., None] / 255.0, 1e-3), 0)
    arr = np.dstack([rgb, np.where(al >= 127.5, 255, 0)])
    return arr, (x0, y0, x1, y1)

def main():
    raw = Image.open(sys.argv[1]).convert("RGBA")
    outp = Path(sys.argv[2])
    cs = cells(raw)
    hs = [bbox(c[..., 3] > 0)[3] - bbox(c[..., 3] > 0)[1] for r in cs for c in r]
    scale = TARGET_H / float(np.median(hs))
    print("median raw h", np.median(hs), "scale", round(scale, 4), "1/scale", round(1/scale, 2))
    frames = [[down(c, scale) for c in r] for r in cs]
    # global palette: k-means in Lab over the RAW cut-out colours (native flat fills), farthest-point init
    from scipy.cluster.vq import kmeans2
    K = int(sys.argv[4]) if len(sys.argv) > 4 else 24
    ra = np.array(raw.convert("RGBA")); rp = ra[ra[..., 3] >= 128][:, :3]
    rp = rp[np.random.RandomState(1).choice(len(rp), min(len(rp), 400000), replace=False)]
    lab = rgb2lab(rp)
    cent = [lab[0]]
    for _ in range(K - 1):
        d = np.min(((lab[::7, None, :] - np.array(cent)[None]) ** 2).sum(2), axis=1)
        cent.append(lab[::7][d.argmax()])
    cent, _ = kmeans2(lab, np.array(cent), iter=12, minit="matrix")
    pal = np.clip(np.round(lab2rgb(cent)), 0, 255).astype(np.int32)
    dark = np.argmin(pal.sum(1)); pal[dark] = OUTLINE
    print("palette", len(pal))
    def snap(arr):
        rgb = arr[..., :3].reshape(-1, 3)
        d = ((rgb2lab(rgb)[:, None, :] - rgb2lab(pal)[None]) ** 2).sum(2)
        idx = d.argmin(1)
        out = pal[idx].reshape(arr.shape[:2] + (3,))
        return np.dstack([out, arr[..., 3]]).astype(np.uint8)
    canvas = np.zeros((4, 4, CELL, CELL, 4), np.uint8)
    for r in range(4):
        for c in range(4):
            f = snap(frames[r][c][0]); h, w = f.shape[:2]
            ox = (CELL - w) // 2; oy = FOOT_Y + 1 - h
            canvas[r, c, max(oy, 0):max(oy, 0)+min(h, CELL), ox:ox+w] = f[:min(h, CELL), :min(w, CELL)]
    np.save(outp.with_suffix(".canvas.npy"), canvas)
    print("saved canvas")

main()
