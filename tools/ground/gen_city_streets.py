"""Draw the five World 2–6 village floors. Run from the root like gen_frontier_roads.py."""
import hashlib
import re

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

from gen_frontier_roads import OUT, T, map_rows

# Ground dark to light, road dark to light, accents.
COLORS = {
    "MapleHeights": "265433 3d7444 53964c 73ac54 96c662 bfdb79 675653 a28b79 cdb6a0 e8d2ae fffcdd f89581",
    "Brasston": "382533 50373b 614341 765347 865f4c a57552 453035 825941 ac7d51 d39d54 ffce71 63b49d",
    "RivetRow": "1a1c2c 252836 303342 393e4b 4e5156 62626a 202334 46454d 696061 93817a e39d48 b95a38",
    "NodePrime": "0e0e2b 161637 1b2044 222750 2b3361 3a4382 101631 24547a 2d7291 4dadbd 72f6ef e663bf",
    "Vertex": "111021 151327 1a182c 201e32 272539 38354c 3f4056 505066 5a5a72 666780 b6bbd3 9b88bf",
}
# Coordinates in tiles. The sidewalk, coolant, fountain, barriers and gates
# are located from the live map. These paths link entrances across open ground.
LINKS = {
    "MapleHeights": [[(17, 18), (17, 16), (18, 15), (18, 11.5)], [(6, 9.5), (6, 7.5), (9, 7.5)], [(9.5, 7.5), (9.5, 3.5)]],
    "Brasston": [
        [(12, 18.5), (12, 12), (13, 10), (14, 8), (14, 1.5)],
        [(4.5, 7.5), (8.5, 7.5), (10, 9), (14, 9), (15.5, 7.5), (17, 7.5)],
        [(8, 12.5), (12, 12.5), (17, 12.5)],
        [(7.5, 15.5), (17.5, 15.5)],
    ],
    "RivetRow": [
        [(13, 16), (13, 12), (15, 10), (15, 7.5), (5.5, 7.5), (5.5, 10), (8, 10.5), (9, 12), (13, 12)],
        [(5.5, 14.5), (9, 14.5), (9, 12)], [(13, 7.5), (13, 3), (14, 1.5)],
    ],
    "NodePrime": [
        [(12, 18), (12, 7.5), (5.5, 7.5), (5.5, 7)],
        [(12, 7.5), (16.5, 7.5), (16.5, 5)],
        [(9, 7.5), (9, 4), (11, 1.5)],
    ],
    "Vertex": [],
}


def paint(town, rows):
    rng = np.random.default_rng(sum(map(ord, town)))
    h, w = len(rows) * T, len(rows[0]) * T
    y, x = np.mgrid[:h, :w]
    cells = np.repeat(np.repeat(np.array([list(r) for r in rows]), T, 0), T, 1)
    shadow = nd.distance_transform_edt(~np.isin(cells, list("WHISBGCF")))
    broad = nd.gaussian_filter(rng.standard_normal((h, w)), 19)
    grain = nd.gaussian_filter(rng.standard_normal((h, w)), 1)
    tone = broad / broad.std() * .60 + grain / grain.std() * .22 - 1.4 * np.exp(-shadow / 11)
    ground = np.clip(np.floor(3.4 + tone), 0, 5).astype(np.uint8)
    links = Image.new("L", (w, h))
    for path in LINKS[town]:
        ImageDraw.Draw(links).line([(round(a*T), round(b*T)) for a, b in path], 255, width=29, joint="curve")
    road = (np.asarray(links) > 0) | (cells == "X")
    if town in ("MapleHeights", "NodePrime"):
        road |= cells == "p"
    if town == "Vertex":
        # The unlit strips are walkable. A thin broken thread crosses each gap.
        road |= cells != "D"
    if town == "Brasston":
        road |= cells == "d"
    d = nd.distance_transform_edt(road) - nd.distance_transform_edt(~road)
    ground[(d >= -3) & (d <= 0)] = 0
    ground[d > 0] = 6
    ground[d > 1] = 7
    ground[d > 3] = 8
    ground[(d > 4) & (tone > .7)] = 9
    if town == "MapleHeights":
        # Staggered expansion joints and small clusters of lawn flowers.
        joint = ((x + 11) % 47 == 0) | ((y + 7) % 43 == 0)
        ground[joint & (d > 3)] = 7
        ground[(d > 2) & (d < 4)] = 9
    elif town == "Brasston":
        # Brass inlays and rings of cobbles around the water feature.
        radius = np.hypot(x - 11.5*T, y - 6*T)
        rings = np.floor(radius / 9)
        angle = np.arctan2(y - 6*T, x - 11.5*T)
        joint = (radius % 9 < 1) | ((angle * np.maximum(1, np.round(rings * 3)) + rings) % (2*np.pi) < .36)
        ground[joint & (d < -3)] = 2
        ground[(d > 1) & (d < 3)] = 10
        ground[(radius < 51) & (d < 0)] = 11
        ground[np.abs(radius - 51) < 3] = 9
    elif town == "RivetRow":
        # Riveted metal plates, a chevron edge by the chemical barrels.
        u, v = (x + 37*(y//59)) % 89, y % 59
        ground[((u == 0) | (v == 0)) & (d < -3)] = 0
        ground[((u == 1) | (v == 1)) & (d < -3)] = 5
        studs = (np.minimum(u, 89-u) - 6)**2 + (np.minimum(v, 59-v) - 6)**2
        ground[(studs < 6) & (d < -3)] = 0
        ground[(studs < 2) & (d < -3)] = 5
        rim = nd.distance_transform_edt(cells != "V") < 7
        ground[rim] = np.where((x[rim]+y[rim]) % 16 < 8, 10, 0)
        ground[(d > 1) & (d < 3) & (x//12 % 2 == y//12 % 2)] = 11
    elif town == "NodePrime":
        ground[(d > 1) & (d < 3)] = 10
        ground[(d > 6) & (y % 5 == 0)] = 7
    else:
        ground[(d > 0) & (d < 2)] = 11
        ground[(cells == "D") & (abs(x - 9*T) <= 1) & (y > 4*T) & (y % 8 < 4)] = 10

    image = Image.fromarray(ground, "P")
    image.putpalette(bytes.fromhex(COLORS[town]))
    pen = ImageDraw.Draw(image)
    if town == "NodePrime":
        for _ in range(125):
            a, b = rng.integers(0, w), rng.integers(0, h)
            length = rng.integers(22, 92)
            if np.any(d[b:b+19, a:a+length+19] > -6):
                continue
            for offset in (0, 5, 10):
                pen.line((a, b+offset, a+length, b+offset, a+length+16, b+offset+16), 5)
                pen.rectangle((a-1, b+offset-1, a+1, b+offset+1), 11 if offset == 5 else 9)
    elif town in ("MapleHeights", "Vertex"):
        for _ in range(w*h // (180 if town == "MapleHeights" else 850)):
            a, b = rng.integers(0, w), rng.integers(0, h)
            if d[b, a] > -5:
                continue
            if town == "Vertex":
                pen.point((a, b), int(rng.choice([5, 8, 10])))
            else:
                pen.line((a-2, b, a, b+2, a+2, b-1), 2)
                pen.line((a, b, a, b-2), 5)
                if rng.random() < .065:
                    pen.rectangle((a-1, b-3, a+1, b-2), int(rng.choice([10, 11])))
    return image


if __name__ == "__main__":
    for name in COLORS:
        rows = map_rows(name)
        slug = re.sub(r"(?<!^)([A-Z])", r"_\1", name).lower()
        path = OUT / f"{slug}_village.png"
        paint(name, rows).save(path)
        print(path, hashlib.sha256("\n".join(rows).encode()).hexdigest())
