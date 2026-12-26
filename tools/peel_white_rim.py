"""Takes the pale rim a white background left round a monster: peels near-grey, light pixels inward from the outside only.

    uv run --no-project --with pillow,numpy,scipy python tools/peel_white_rim.py <sheet.png> [--light=118] [--grey=34] [--fill=0] [--out=path]

Only pixels reachable from the empty outside are touched, so teeth, eyes and highlights inside the figure stay. Look at the result, then
declare the sheet again (tools/monster_facing_audit.py) and run tools/update_artist_ledger.py. For T1 sheets only: artist pixels stay as drawn.
"""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd


def peel(a: np.ndarray, light: int, grey: int, rounds: int = 40) -> np.ndarray:
    a = a.copy()
    c = a[..., :3].astype(int)
    pale = (c.min(-1) >= light) & (c.max(-1) - c.min(-1) <= grey)
    pale |= (c.min(-1) >= 176) & (c.max(-1) - c.min(-1) <= 2 * grey)
    solid = a[..., 3] > 0
    for _ in range(rounds):
        rim = solid & nd.binary_dilation(~solid, np.ones((3, 3), bool), border_value=1)
        gone = rim & pale
        if not gone.any():
            break
        solid &= ~gone
    bits, n = nd.label(solid, np.ones((3, 3), int))  # specks the rim held together
    size = nd.sum(solid, bits, range(1, n + 1))
    for i in np.where(np.array(size) <= 6)[0]:
        solid[bits == i + 1] = False
    a[~solid] = 0
    return a


def fill(a: np.ndarray, most: int) -> np.ndarray:
    """Closes enclosed pinholes of at most `most` pixels with the colour of the nearest solid pixel."""
    empty = a[..., 3] == 0
    bits, n = nd.label(empty)
    size = np.array(nd.sum(empty, bits, range(1, n + 1)))
    hole = np.isin(bits, np.where(size <= most)[0] + 1)
    near = nd.distance_transform_edt(empty, return_distances=False, return_indices=True)
    out = a.copy()
    out[hole] = a[near[0][hole], near[1][hole]]
    return out


if __name__ == "__main__":
    opt = dict(x[2:].split("=", 1) for x in sys.argv[1:] if x.startswith("--"))
    path = next(x for x in sys.argv[1:] if not x.startswith("--"))
    before = np.asarray(Image.open(path).convert("RGBA"))
    after = peel(before, int(opt.get("light", 118)), int(opt.get("grey", 34)))
    after = fill(after, int(opt["fill"])) if int(opt.get("fill", 0)) else after
    Image.fromarray(after).save(opt.get("out", path))
    print(path, "pixels taken:", int(((before[..., 3] > 0) & (after[..., 3] == 0)).sum()), "of", int((before[..., 3] > 0).sum()))
