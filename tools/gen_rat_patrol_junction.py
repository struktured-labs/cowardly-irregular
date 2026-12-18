"""The Rat Patrol Junction (W4 Rivet Row tunnels quest giver): a brass relay box with three wind-up rats on it.

T1, drawn entirely in code (no API spend, no source image). Usage: uv run python tools/gen_rat_patrol_junction.py
Writes assets/sprites/npcs/rat_patrol_junction/overworld.png (4 rows (walk_down, walk_left, walk_right, walk_up)
x 4 frames of 48px cells. It never walks; the frames are its idle (keys turn, the relay lamp blinks, a rat twitches).
walk_right is walk_left mirrored to the byte), and assets/sprites/portraits/npcs/rat_patrol_junction.png, its dialogue
face: the top rat, conduit and gauge cropped from the DOWN frame and scaled 9x, so the face is the body it rides.
"""
import argparse
from pathlib import Path

from PIL import Image

CELL = 48
FRAMES = 4

OUTLINE = (34, 26, 22, 255)
SHADOW = (0, 0, 0, 70)
BRASS = (184, 140, 60, 255)
BRASS_HI = (232, 196, 104, 255)
BRASS_LO = (122, 86, 36, 255)
IRON = (86, 90, 98, 255)
IRON_HI = (128, 134, 142, 255)
DIAL = (226, 220, 196, 255)
NEEDLE = (150, 30, 30, 255)
LAMP_ON = (120, 230, 110, 255)
LAMP_OFF = (40, 90, 46, 255)
FUR = (122, 112, 104, 255)
FUR_LO = (82, 74, 68, 255)
PINK = (214, 150, 150, 255)
EYE = (20, 16, 14, 255)


def rect(im, x0, y0, x1, y1, c):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if 0 <= x < im.width and 0 <= y < im.height:
                im.putpixel((x, y), c)


def px(im, x, y, c):
    if 0 <= x < im.width and 0 <= y < im.height:
        im.putpixel((x, y), c)


def shadow(im):
    cx, cy, rx, ry = 24, 43, 15, 3
    for y in range(cy - ry, cy + ry + 1):
        for x in range(cx - rx, cx + rx + 1):
            if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1.0:
                im.putpixel((x, y), SHADOW)


def outline(im):
    """A 1px dark rim around every opaque, non-shadow pixel, drawn onto transparent neighbours."""
    src = im.copy()
    for y in range(im.height):
        for x in range(im.width):
            if src.getpixel((x, y))[3] != 0:
                continue
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < im.width and 0 <= ny < im.height and src.getpixel((nx, ny))[3] == 255:
                    im.putpixel((x, y), OUTLINE)
                    break


# Rat templates, facing LEFT: '#' fur, 'd' dark fur, 'p' pink, 'e' eye, 'k' where the key stands.
RAT_SIDE = [
    "....p..k....",
    "..###.......",
    ".#e#######..",
    "p#########d.",
    "..dddddddd.p",
    "...d....d.pp",
]
RAT_FRONT = [
    "p..k..p",
    "#.....#",
    "#######",
    "#e###e#",
    "##dpd##",
    "ddddddd",
]
RAT_BACK = [
    "#..k..#",
    "#######",
    "#######",
    "#######",
    "ddddddd",
    "...p...",
    "....p..",
]
INK = {"#": FUR, "d": FUR_LO, "p": PINK, "e": EYE}


def key(im, x, y, f):
    """A wind-up key whose stem sits at (x, y): the bow turns through 4 poses."""
    px(im, x, y, BRASS_LO)
    poses = [((-1, -1), (1, -1)), ((0, -2), (0, -1)), ((-1, -1), (1, -1)), ((-1, -2), (1, -2))]
    for dx, dy in poses[f % 4]:
        px(im, x + dx, y + dy, BRASS_HI)


def stamp(im, rows, x, y, f, mirror=False, lift=0):
    w = len(rows[0])
    for j, line in enumerate(rows):
        for i, ch in enumerate(line):
            xi = x + (w - 1 - i if mirror else i)
            yj = y + j - (lift if j < 4 else 0)
            if ch == "k":
                key(im, xi, yj, f)
            elif ch in INK:
                px(im, xi, yj, INK[ch])


def rat_side(im, x, y, f, facing_left, twitch):
    stamp(im, RAT_SIDE, x, y, f, mirror=not facing_left, lift=1 if twitch else 0)


def rat_front(im, x, y, f, twitch):
    stamp(im, RAT_FRONT, x - 3, y, f + 1, lift=1 if twitch else 0)


def rat_back(im, x, y, f):
    stamp(im, RAT_BACK, x - 3, y, f)


# The box spans x 16..31, y 21..40; its conduit rises to y 15, so a rat on top sits clear of the head band.
BX0, BX1, BY0, BY1 = 16, 31, 21, 40


def conduit(im):
    rect(im, 22, 16, 25, BY0 - 1, IRON)
    rect(im, 22, 16, 22, BY0 - 1, IRON_HI)
    rect(im, 20, 15, 27, 16, IRON)


def box_front(im, f):
    rect(im, BX0, BY0, BX1, BY1, BRASS)
    rect(im, BX0, BY0, BX1, BY0 + 1, BRASS_HI)
    rect(im, BX1 - 1, BY0 + 2, BX1, BY1, BRASS_LO)
    rect(im, BX0, BY1 - 1, BX1, BY1, BRASS_LO)
    for rx, ry in ((BX0 + 1, BY0 + 3), (BX1 - 2, BY0 + 3), (BX0 + 1, BY1 - 3), (BX1 - 2, BY1 - 3)):
        px(im, rx, ry, BRASS_LO)
    rect(im, 19, 24, 26, 30, IRON)
    rect(im, 20, 25, 25, 29, DIAL)
    tip = [(21, 26), (22, 25), (24, 26), (22, 25)][f % 4]
    px(im, 22, 28, NEEDLE)
    px(im, tip[0], tip[1], NEEDLE)
    rect(im, 28, 25, 28, 26, LAMP_ON if f % 2 == 0 else LAMP_OFF)
    for vy in (33, 35):
        rect(im, 19, vy, 27, vy, BRASS_LO)
    conduit(im)


def box_side(im, f):
    rect(im, BX0 + 1, BY0, BX1 - 1, BY1, BRASS)
    rect(im, BX0 + 1, BY0, BX1 - 1, BY0 + 1, BRASS_HI)
    rect(im, BX0 + 1, BY1 - 1, BX1 - 1, BY1, BRASS_LO)
    rect(im, BX0 + 1, BY0 + 2, BX0 + 1, BY1, BRASS_HI)
    for vy in (25, 28, 31, 34):
        rect(im, 20, vy, 27, vy, BRASS_LO)
    rect(im, BX0 + 2, 23, BX0 + 2, 24, LAMP_ON if f % 2 == 0 else LAMP_OFF)
    conduit(im)


def box_back(im, f):
    rect(im, BX0, BY0, BX1, BY1, BRASS_LO)
    rect(im, BX0, BY0, BX1, BY0 + 1, BRASS)
    for rx, ry in ((BX0 + 1, BY0 + 3), (BX1 - 1, BY0 + 3), (BX0 + 1, BY1 - 2), (BX1 - 1, BY1 - 2)):
        px(im, rx, ry, OUTLINE)
    rect(im, 19, 25, 28, 34, BRASS)
    rect(im, 19, 25, 28, 25, BRASS_HI)
    rect(im, 23, 29, 24, 30, LAMP_ON if f % 2 == 0 else LAMP_OFF)
    conduit(im)


def cell(row: int, f: int) -> Image.Image:
    """Row 0 faces the player, 1 faces left (row 2 is its mirror), 3 shows the back."""
    im = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    body = Image.new("RGBA", (CELL, CELL), (0, 0, 0, 0))
    if row == 0:
        box_front(body, f)
        rat_front(body, 19, 9, f, f == 2)
        rat_side(body, 6, 35, f, False, f == 1)
        rat_side(body, 30, 35, f, True, f == 3)
    elif row == 3:
        box_back(body, f)
        rat_back(body, 28, 8, f)
        rat_back(body, 12, 34, f + 1)
        rat_back(body, 35, 34, f + 2)
    else:
        box_side(body, f)
        rat_side(body, 18, 9, f, True, f == 2)
        rat_side(body, 7, 35, f, True, f == 1)
        rat_side(body, 29, 35, f, True, f == 3)
    outline(body)
    shadow(im)
    im.alpha_composite(body)
    return im


def build() -> Image.Image:
    sheet = Image.new("RGBA", (CELL * FRAMES, CELL * 4), (0, 0, 0, 0))
    for f in range(FRAMES):
        for row in (0, 1, 3):
            sheet.paste(cell(row, f), (f * CELL, row * CELL))
        sheet.paste(cell(1, f).transpose(Image.FLIP_LEFT_RIGHT), (f * CELL, 2 * CELL))
    return sheet


## The portrait's crop of the DOWN frame 0 cell: the top rat, the conduit, the gauge and the lamp.
BUST = (10, 4, 38, 32)
PORTRAIT = 256


def portrait(sheet: Image.Image) -> Image.Image:
    bust = sheet.crop((0, 0, CELL, CELL)).crop(BUST)
    scale = PORTRAIT // bust.width
    big = bust.resize((bust.width * scale, bust.height * scale), Image.NEAREST)
    out = Image.new("RGBA", (PORTRAIT, PORTRAIT), (0, 0, 0, 0))
    out.alpha_composite(big, ((PORTRAIT - big.width) // 2, (PORTRAIT - big.height) // 2))
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="assets/sprites/npcs/rat_patrol_junction/overworld.png")
    ap.add_argument("--portrait-out", default="assets/sprites/portraits/npcs/rat_patrol_junction.png")
    args = ap.parse_args()
    sheet = build()
    for path, image in ((Path(args.out), sheet), (Path(args.portrait_out), portrait(sheet))):
        path.parent.mkdir(parents=True, exist_ok=True)
        image.save(path)
        print(f"wrote {path}")


if __name__ == "__main__":
    main()
