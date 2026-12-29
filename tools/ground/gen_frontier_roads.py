"""Draw four World 1 village floors. From the repo root, run with Pillow, numpy and scipy.

The map supplies the walls, hazards, exits and buildings. The lines below are
footpaths in tile coordinates. Game tiles and elevation layers still draw over
the painting. Print the map hashes for sprite_manifest.json after regeneration.
"""
import hashlib
import re
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

T = 32
OUT = Path("assets/sprites/tiles/grounds")
# Shadow to highlight, then road shadow, border, fill and highlight.
PALETTES = {
    "Sandrift": "af603e d0834b e79c58 f1b766 f7c779 ffe093 75413c b76b49 e0a15c ffda86",
    "Frosthold": "536798 849ac1 aac1db bfd7e9 d2e6f1 f4fcff 435273 7385a8 98abc6 dce8f5",
    "Ironhaven": "241f32 352d3c 43394a 564756 64505a 936554 211f2d 47394a 846758 bd8a65",
    "Grimhollow": "142030 203240 284349 335754 446963 768855 151926 3e3431 775340 a57b51",
}
# Follow the ramps, with breaks at building footprints and pools.
ROUTES = {
    "Sandrift": [
        [(14, 19), (14, 15), (17.5, 13.5), (17.5, 11), (17.5, 8), (17, 7)],
        [(14, 15), (11, 13), (9, 12), (8, 9), (7.5, 7)],
        [(17.5, 13.5), (21.5, 13.5), (21.5, 11), (19, 11), (17.5, 11)],
    ],
    "Frosthold": [
        [(11, 19), (11, 15), (12.5, 12.5), (12.5, 11.5)],
        [(11, 15), (8, 14), (6, 14)],
        [(11, 15), (14, 13.5), (18.5, 13.5), (18.5, 11.5), (20.5, 9.5), (20.5, 8.5), (18, 7.5), (15.5, 7.5)],
        [(18.5, 11.5), (17.5, 11.5)],
        [(15.5, 7.5), (13, 7.5), (8.5, 7.5), (6.5, 7.5)],
        [(8.5, 7.5), (8.5, 11.5)],
    ],
    "Ironhaven": [
        [(14, 21), (14, 17), (12, 15), (9, 12), (9, 9), (6.5, 7.5)],
        [(9, 9), (11, 8.5), (14.5, 8.5), (20.5, 8.5), (25, 9), (25, 12), (21, 14), (21, 17.5), (15, 18.5), (14, 19)],
        [(12, 15), (9, 16.5), (5, 16.5), (4, 14.5)],
    ],
    "Grimhollow": [
        [(12, 18), (12, 13), (11, 10), (11, 7.5), (6.5, 7.5)],
        [(11, 7.5), (14, 7.5), (16, 7.5), (19, 8), (22, 8), (22, 6.5), (20, 6.5), (20, 4.5), (22, 4.5), (22, 2.5)],
        [(19, 8), (19, 10), (17, 11.5)],
        [(12, 13), (9, 13.5), (6, 12)],
    ],
}


def map_rows(town):
    src = Path(f"src/maps/villages/{town}Village.gd").read_text()
    block = src.split("var map_data: Array[String] = [", 1)[1].split("]", 1)[0]
    rows = re.findall('"([^"]+)"', block)
    w, h = (int(re.search(rf"const MAP_{key}: int = (\d+)", src)[1]) for key in ("WIDTH", "HEIGHT"))
    if len(rows) != h or any(len(row) != w for row in rows):
        raise ValueError(f"Check {town} dimensions")
    return rows


def paint(town, rows):
    rng = np.random.default_rng(sum(map(ord, town)))
    h, w = len(rows) * T, len(rows[0]) * T
    y, x = np.mgrid[:h, :w]
    chars = np.repeat(np.repeat(np.array([list(row) for row in rows]), T, 0), T, 1)

    def noise(scale):
        a = nd.gaussian_filter(rng.standard_normal((h, w)), scale)
        return a / a.std()

    haze, grain, fleck = noise(16), noise(4), noise(1)
    near = nd.distance_transform_edt(~np.isin(chars, list("WT" if town == "Frosthold" else "W")))
    # Larger patches of tone break up the original square grid.
    field = haze * .72 + grain * .25 + fleck * .09 - 1.25 * np.exp(-near / 12)
    ground = np.clip(np.floor(3.6 + field), 1, 5).astype(np.uint8)
    if town == "Sandrift":
        ripple = (y + np.floor(3 * np.sin(x / 26) + 2 * haze)) % 17
        ground[(ripple == 0) & (grain > .4)] = 5
        ground[(ripple == 1) & (grain > .4)] = 2
        ground[nd.distance_transform_edt(chars != "O") < 5] = 1
    elif town == "Ironhaven":
        # Split plates of basalt and a warm reflected rim around the forge pool.
        veins = np.abs(haze + grain * .3)
        ground[(veins < .045) & (fleck > -.6)] = 1
        ground[nd.distance_transform_edt(chars != "V") < 7 + 2 * grain] = 5
    elif town == "Grimhollow":
        ground[chars == "G"] = 1
        ground[nd.distance_transform_edt(chars != "S") < 8 + 2 * grain] = 0
    else:
        ground[nd.distance_transform_edt(chars != "I") < 6 + 2 * grain] = 2

    marks = Image.new("L", (w, h))
    pen = ImageDraw.Draw(marks)
    for trail in ROUTES[town]:
        pen.line([(int(a*T), int(b*T)) for a, b in trail], 255, width=31, joint="curve")
    road = (np.asarray(marks) > 0) | (chars == "p") | (chars == "X")
    inside = nd.distance_transform_edt(road) - nd.distance_transform_edt(~road)
    line = inside + 2.6 * grain + 1.7 * haze + .55 * fleck
    ground[(line > -3) & (line <= 0)] = 1
    ground[line > 0] = 6
    ground[line > 1.5] = 7
    ground[line > 3] = 8
    ground[(line > 4) & (field > .6)] = 9
    # Broken courses of paving. Each course has its own joint offsets.
    if town in ("Ironhaven", "Frosthold"):
        seam = (x + rng.integers(0, 20, h // 8)[y // 8]) % 19
        ground[(line > 2) & ((y % 8 == 0) | (seam == 0))] = 7
        ground[(line > 3) & (y % 8 == 1) & (seam > 0)] = 9
    elif town == "Grimhollow":
        # Boardwalk through marshy ground.
        plank = (y + np.floor(1.4 * np.sin(x / 22))) % 7
        ground[(line > 2) & (plank == 0)] = 6
        ground[(line > 2) & (plank == 1)] = 9
        ground[(line > 3) & (plank == 4) & (grain > .4)] = 7

    image = Image.fromarray(ground, "P")
    image.putpalette(bytes.fromhex(PALETTES[town]))
    pen = ImageDraw.Draw(image)
    # Pebbles, snow stars, tufts and rivets use a few clustered pixels.
    for _ in range(h * w // 171):
        a, b = int(rng.integers(3, w-3)), int(rng.integers(3, h-3))
        if abs(line[b, a]) < 5:
            continue
        if line[b, a] > 0:
            if rng.random() < .4:
                pen.line((a, b, a+2, b), 7)
                pen.point((a, b-1), 9)
            continue
        if town == "Grimhollow":
            pen.line((a-2, b, a+2, b), 1)
            pen.line((a, b-2, a, b), 5)
            pen.point((a+1, b-1), 4)
        elif town == "Frosthold":
            pen.line((a-1, b, a+1, b), 5)
            if grain[b, a] > .8:
                pen.line((a, b-1, a, b+1), 5)
        else:
            pen.line((a, b, a+2, b), 1)
            pen.point((a, b-1), 5)
    return image


if __name__ == "__main__":
    for town in ROUTES:
        rows = map_rows(town)
        path = OUT / f"{town.lower()}_village.png"
        paint(town, rows).save(path)
        print(path, hashlib.sha256("\n".join(rows).encode()).hexdigest())
