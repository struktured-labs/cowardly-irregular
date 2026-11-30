"""The Race Condition (W5 Node Prime) as two processes: one villager sheet drawn twice, the echo hue-shifted and offset behind.

T1, derived only from an existing T1 sheet (no API spend). Usage: uv run python tools/gen_race_condition_pair.py  (writes race_condition from young_man and race_condition_digital from young_man_digital)
"""
import argparse
import colorsys
from pathlib import Path

from PIL import Image

CELL = 48
DX = 7  # each figure moves this far from centre, so the pair spans ~2 bodies
DY = 0  # level: a 1px lift drags the echo's swinging hands into the head-lock band (rows below 31 move per frame)


def hue_shift(im: Image.Image, turns: float) -> Image.Image:
    px = im.load()
    out = im.copy()
    po = out.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            nr, ng, nb = colorsys.hsv_to_rgb((h + turns) % 1.0, s, v)
            po[x, y] = (round(nr * 255), round(ng * 255), round(nb * 255), a)
    return out


def shifted(cell: Image.Image, dx: int, dy: int) -> Image.Image:
    out = Image.new("RGBA", cell.size, (0, 0, 0, 0))
    out.paste(cell, (dx, dy), cell)
    return out


def build(base: Image.Image) -> Image.Image:
    sheet = Image.new("RGBA", base.size, (0, 0, 0, 0))
    echo_src = hue_shift(base, 0.5)
    for row in range(base.height // CELL):
        for col in range(base.width // CELL):
            box = (col * CELL, row * CELL, (col + 1) * CELL, (row + 1) * CELL)
            first = base.crop(box)
            second = echo_src.crop(box)
            # the original (skin-toned) figure leads the way a side row walks: left on walk_left, right on walk_right
            lead = 1 if row == 2 else -1
            cell = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
            cell.alpha_composite(shifted(second, -lead * DX, -DY))
            cell.alpha_composite(shifted(first, lead * DX, 0))
            sheet.paste(cell, box[:2])
    return sheet


# Each pair is drawn from the sheet of the same world, so a W5 player sees the digital pair and the face guard judges the plain one.
PAIRS = {"race_condition": "young_man", "race_condition_digital": "young_man_digital"}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-root", default="assets/sprites/npcs")
    a = ap.parse_args()
    for out_id, base_id in PAIRS.items():
        base = Image.open(f"assets/sprites/npcs/{base_id}/overworld.png").convert("RGBA")
        out = Path(a.out_root) / out_id / "overworld.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        build(base).save(out)
        print(f"wrote {out} from {base_id} {base.size}")


if __name__ == "__main__":
    main()
