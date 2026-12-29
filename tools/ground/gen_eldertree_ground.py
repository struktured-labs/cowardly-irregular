"""Draw Eldertree from its map. Run from the root with the Harmonia painter's dependencies."""
import hashlib
import re
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

from gen_harmonia_ground import T, paint_ground


def build():
    source = Path("src/maps/villages/EldertreeVillage.gd").read_text()
    block = source.split("var map_data: Array[String] = [", 1)[1].split("]", 1)[0]
    rows = re.findall(r'"([^"]+)"', block)
    width, height = (int(re.search(rf"const MAP_{key}: int = (\d+)", source)[1])
                     for key in ("WIDTH", "HEIGHT"))
    if len(rows) != height or any(len(r) != width for r in rows):
        raise ValueError("Check Eldertree's map dimensions before painting")
    # Keep the forest, inn walls and trunk climbs in the engine's tile layers.
    # The training hollow is packed earth and the herb garden blooms.
    legend = str.maketrans({"G": "f", "H": "d", "N": "I", "/": "^", "T": "."})
    terrain = [r.translate(legend) for r in rows]
    trees = [(x, y) for y, r in enumerate(rows) for x, c in enumerate(r) if c == "T"]
    # Walks start at the top of a doorstep and join the next path 0.6 tiles down.
    # The road forks at the Grafting House and reaches both trunk climbs.
    walks = [
        (13.5, 8.5, 13.5, 13.5), (13.5, 12.9, 12.5, 16.5),
        (12.5, 15.9, 13.5, 19.5), (10, 11.9, 13.5, 13.5),
        (8.5, 8.5, 8.5, 10), (8.5, 9.4, 10, 12.5),
        (8.5, 5.9, 12, 6.5), (12, 5.9, 13.5, 6.5),
        (13.5, 5.9, 16, 6.5), (16, 5.9, 18.5, 5.5),
    ]
    ground, _ = paint_ground(terrain, "G1", 17, walks, trees)
    # Cool the grass under the canopy. Broad pools of shade reach past
    # the tree tiles without turning the paved way out green.
    y, x = np.ogrid[:height*T, :width*T]
    shade = np.zeros(ground.shape[:2], dtype=bool)
    noise = np.random.default_rng(42).standard_normal(shade.shape)
    leaves = gaussian_filter(noise, 4) * 2 + gaussian_filter(noise, 14) * 9
    radius = T * np.clip(1.4 + leaves, .5, 2.3)
    for tx, ty in trees:
        shade |= ((x - (tx + .7)*T)**2 + 1.5*(y - (ty + .8)*T)**2 < radius**2)
    grass = ground[:, :, 1] > ground[:, :, 0] + 20
    ground[grass] += [-16, 0, 8]
    ground[grass & shade] += [-16, -16, 0]
    return rows, Image.fromarray(ground.clip(0, 255).astype(np.uint8)).quantize(96, dither=Image.NONE)


if __name__ == "__main__":
    rows, image = build()
    image.save("assets/sprites/tiles/grounds/eldertree_village.png")
    print("map_sha256", hashlib.sha256("\n".join(rows).encode()).hexdigest(), image.size)
