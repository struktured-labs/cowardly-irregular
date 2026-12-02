#!/usr/bin/env python3
"""Prince Snary (prince_snary; was Cinderhorn, the W4 "goblin (2)"): a goblin body with a fire-dragon head, stitched at the neck. Derived T1, no API spend.

Brief: docs/character-profiles/snary.md (was cinderhorn.md) section 3 and docs/design/companion-engine-needs.md section 1
(lane/story-companion). Requested by cowir-main via grokbot (t344u), struktured asked for the full companion.

Outputs, all T1 and all new files (nothing existing is modified):
  assets/sprites/companion/prince_snary_overworld.png   128x128, 32px cells, rows down/left/right/up x 4 frames
  assets/sprites/monsters/prince_snary.png             goblin layout strip, 128px cells (idle 0-1, attack 2-3, hit 4, dead 5)
  assets/sprites/portraits/prince_snary.png            dialogue portrait, cut from the battle idle frame

Rules from the brief, and where each is kept:
  - body pixels are the goblin's, head and wing pixels are the fire dragon's, and the two palettes never blend
    (every composite here is an opaque paste, never an alpha mix across the seam);
  - a 1 px seam at the neck in one neutral colour with 3-4 staple pixels in one off colour;
  - two-rate animation: the body walks A,B,A,B (goblin frames 0,1,0,1) while the head and wings run 4 distinct frames.
Overworld body: assets/sprites/monsters/overworld/goblin.png (T1). Battle body: goblin.pre_artist.png (the pre-artist
AI goblin, the "v0.3" read), so the artist's T2 goblin.png is never cut up. Head: assets/sprites/monsters/fire_dragon.png.
"""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parent.parent
OW_GOBLIN = ROOT / "assets/sprites/monsters/overworld/goblin.png"
PRE_GOBLIN = ROOT / "assets/sprites/monsters/goblin.pre_artist.png"
DRAGON = ROOT / "assets/sprites/monsters/fire_dragon.png"
OUT_OW = ROOT / "assets/sprites/companion/prince_snary_overworld.png"
OUT_BATTLE = ROOT / "assets/sprites/monsters/prince_snary.png"
OUT_PORTRAIT = ROOT / "assets/sprites/portraits/prince_snary.png"

# Fire-dragon ramp for the small head: the battle sheet's near-black scales and its lava glow, reduced to 9 inks.
INK = {
    "O": (8, 10, 12),       # outline
    "D": (26, 32, 36),      # dark scale
    "M": (44, 52, 56),      # mid scale
    "H": (72, 82, 86),      # scale highlight
    "L": (215, 85, 25),     # lava
    "B": (255, 160, 50),    # lava, bright
    "E": (255, 214, 90),    # eye
    "R": (170, 55, 20),     # horn
    "r": (228, 108, 36),    # horn, lit
    "S": (176, 176, 172),   # smoke puff (not fire: he is a coward)
    "C": (236, 196, 70),    # the ducal coronet, lit
    "c": (168, 124, 34),    # the coronet, shade
}
CORONET = [
    "C.C.C",
    "cCCCc",
]
CORONET_AT = {"down": (12, 4), "left": (8, 4), "up": (11, 4)}
SEAM = (122, 112, 100)      # the stitch line: neutral, between both ramps
STAPLE = (198, 192, 182)    # the staples: one off colour
NECK_Y = 16                 # overworld goblin: head above, collar at 17
CLUB = {(140, 110, 70), (100, 70, 40)}  # the goblin's club keeps its pixels above the neck

HEAD_DOWN = [
    "..Rr........",
    "..RRO.......",
    "..OOOOOOOO..",
    ".OMMHHHMMMO.",
    "ODMMMMMMMMDO",
    "ODEBMMMMBEDO",
    "ODMMMMMMMMDO",
    ".ODMMLLMMDO.",
    ".ODDMMMMDDO.",
    "..ODDLLDDO..",
    "...OOOOOO...",
]
HEAD_LEFT = [
    "........rR..",
    ".......ORRO.",
    "...OOOOOOOOO",
    "..OMMHHMMMDO",
    ".OMMEBMMMMDO",
    "OMMMMMMMMMDO",
    "OLMMMMMMMDO.",
    "OODDDDMMMDO.",
    ".OOLLODDDDO.",
    "...OO.ODDO..",
    "......OOOO..",
]
HEAD_UP = [
    "........rR..",
    ".......ORR..",
    "..OOOOOOOO..",
    ".OMMHHHMMMO.",
    "ODMMMLMMMMDO",
    "ODMMMMLMMMDO",
    "ODMMMMLMMMDO",
    ".ODMMMLMMDO.",
    ".ODDMMLMDDO.",
    "..ODDDDDDO..",
    "...OOOOOO...",
]
WING = [
    "OO...",
    "OBO..",
    "OLLOO",
    ".OLLO",
    "..OOO",
]
WING_DY = [-1, 0, 1, 0]       # four wing frames against the body's two
HEAD_DY = [0, 0, 1, 0]        # the head dips on frame 2 only, out of step with the walk
SMOKE_FRAME = 3


def paint(cell: Image.Image, rows: list[str], x0: int, y0: int, mirror: bool = False) -> None:
    px = cell.load()
    for dy, line in enumerate(rows):
        line = line[::-1] if mirror else line
        for dx, ch in enumerate(line):
            if ch != "." and 0 <= x0 + dx < cell.width and 0 <= y0 + dy < cell.height:
                px[x0 + dx, y0 + dy] = INK[ch] + (255,)


def goblin_body(sheet: Image.Image, row: int, frame: int) -> Image.Image:
    """The goblin cell with its head erased: everything above the neck goes except the club."""
    cell = sheet.crop((frame * 32, row * 32, frame * 32 + 32, row * 32 + 32)).copy()
    px = cell.load()
    for y in range(NECK_Y + 1):
        for x in range(32):
            if px[x, y][3] and px[x, y][:3] not in CLUB:
                px[x, y] = (0, 0, 0, 0)
    return cell


def stitch(cell: Image.Image, x0: int, x1: int) -> None:
    """The 1 px seam on the neck line, with staples every other pixel pair: 3-4 of them."""
    px = cell.load()
    for x in range(x0, x1 + 1):
        px[x, NECK_Y] = SEAM + (255,)
    for x in range(x0 + 1, x1, 2)[:4]:
        px[x, NECK_Y] = STAPLE + (255,)


def overworld_cell(sheet: Image.Image, view: str, frame: int) -> Image.Image:
    row = {"down": 0, "left": 1, "up": 3}[view]
    body = goblin_body(sheet, row, frame % 2)
    cell = Image.new("RGBA", (32, 32))
    wdy, hdy = WING_DY[frame], HEAD_DY[frame]
    if view == "down":
        paint(cell, WING, 4, 13 + wdy)
        paint(cell, WING, 23, 13 + wdy, mirror=True)
    elif view == "left":
        paint(cell, WING, 17, 13 + wdy, mirror=True)
    cell.alpha_composite(body)
    if view == "up":
        paint(cell, WING, 5, 15 + wdy)
        paint(cell, WING, 22, 15 + wdy, mirror=True)
    head = {"down": (HEAD_DOWN, 8), "left": (HEAD_LEFT, 6), "up": (HEAD_UP, 8)}[view]
    paint(cell, head[0], head[1], 5 + hdy)
    cx, cy = CORONET_AT[view]
    paint(cell, CORONET, cx, cy + hdy)
    if view == "left":
        stitch(cell, 12, 16)
    else:
        stitch(cell, 11, 17)
    if frame == SMOKE_FRAME and view != "up":
        puff = [".S", "SS", "S."]
        if view == "down":
            paint(cell, puff, 19, 11 + hdy)
        else:
            paint(cell, puff, 3, 8 + hdy)
    return cell


def build_overworld() -> Image.Image:
    sheet = Image.open(OW_GOBLIN).convert("RGBA")
    out = Image.new("RGBA", (128, 128))
    for f in range(4):
        out.alpha_composite(overworld_cell(sheet, "down", f), (f * 32, 0))
        left = overworld_cell(sheet, "left", f)
        out.alpha_composite(left, (f * 32, 32))
        out.alpha_composite(ImageOps.mirror(left), (f * 32, 64))
        out.alpha_composite(overworld_cell(sheet, "up", f), (f * 32, 96))
    return out


# ---- battle: composed at the source's 256 px, then halved (nearest, integer) into goblin-layout 128 px cells ----
# Coordinates are source pixels of goblin.pre_artist frame 0 and fire_dragon frame 0 (both face LEFT), measured at 4x.
G_HEAD = (70, 0, 190, 152)          # the goblin head lives above y 152 inside these columns
STEEL_KEEP_X = 168                  # the dagger: steel at x >= 168 survives the head erase
D_HEAD = (44, 58, 124, 146)         # the dragon head crop, horns to jaw
D_HORN_TOP = 93                     # canon: ONE stubby horn. Above this line only the stub survives
D_STUB = (66, 84, 80)               # the stub: source x 66..84, cut off at y 80
B_CORONET = (85, 94)                # source coords of the coronet's bottom-left: on the skull, beside the stub
D_BACK_X = 120                      # drop the dragon's own back: x > 120, outlined so the cut reads as an edge
D_AT = (44 + 33, 58 + 4)            # crop origin on the goblin: snout to its nose, jaw to its chin
D_WING = (140, 92, 232, 172)        # the dragon's near wing, shrunk 3x into an undersized one
WING_AT = (150, 108)
B_SEAM_Y = 150                      # where the head meets the collar
B_SEAM_X = (96, 156)


def _hsv(p):
    r, g, b = (c / 255 for c in p[:3])
    hi, lo = max(r, g, b), min(r, g, b)
    return hi, (hi - lo) / hi if hi else 0.0


def erase_goblin_head(cell: Image.Image) -> None:
    """Clear the head's skin, ears and eyes; keep steel, the cape, and outlines that still border them."""
    px = cell.load()
    x0, y0, x1, y1 = G_HEAD
    keep = set()
    for y in range(y0, y1):
        for x in range(x0, x1):
            p = px[x, y]
            if not p[3]:
                continue
            v, sat = _hsv(p)
            steel = sat < 0.25 and v > 0.45 and x >= STEEL_KEEP_X
            cape = p[2] > p[1] + 18 and p[0] < p[2] + 30 and v < 0.6
            if steel or cape:
                keep.add((x, y))
            elif v >= 0.2:
                px[x, y] = (0, 0, 0, 0)
    for y in range(y0, y1):
        for x in range(x0, x1):
            p = px[x, y]
            if p[3] and (x, y) not in keep:
                near = any((x + i, y + j) in keep for i in (-2, -1, 0, 1, 2) for j in (-2, -1, 0, 1, 2))
                if not near:
                    px[x, y] = (0, 0, 0, 0)


def dragon_head(dragon: Image.Image) -> Image.Image:
    head = dragon.crop(D_HEAD).copy()
    px = head.load()
    for y in range(head.height):
        for x in range(head.width):
            if x + D_HEAD[0] > D_BACK_X:
                px[x, y] = (0, 0, 0, 0)
    for y in range(head.height):
        for x in range(head.width):
            sx, sy = x + D_HEAD[0], y + D_HEAD[1]
            stub = D_STUB[0] <= sx <= D_STUB[1] and sy >= D_STUB[2]
            if sy < D_HORN_TOP and not stub:
                px[x, y] = (0, 0, 0, 0)
            elif (sx - 96) - (sy - D_HORN_TOP) > 0 and sy < D_HORN_TOP + 24:
                px[x, y] = (0, 0, 0, 0)  # round the back of the skull off diagonally, no box corner
    cut = [(x, y) for y in range(1, head.height - 1) for x in range(head.width - 1)
           if px[x, y][3] and x + D_HEAD[0] >= 84 and y + D_HEAD[1] <= D_HORN_TOP + 26
           and (not px[x, y - 1][3] or not px[x + 1, y][3])]
    for x, y in cut:
        px[x, y] = INK["O"] + (255,)
    cx, cy = B_CORONET[0] - D_HEAD[0], B_CORONET[1] - D_HEAD[1] - 8
    for j, line in enumerate(["C..C..C", "CC.C.CC", "CCCCCCC", "cCcCcCc"]):
        for i, ch in enumerate(line):
            for a in (0, 1):
                for b in (0, 1):
                    if ch != "." and 0 <= cx + 2 * i + a < head.width and 0 <= cy + 2 * j + b:
                        px[cx + 2 * i + a, cy + 2 * j + b] = INK[ch] + (255,)
    edge = D_BACK_X - D_HEAD[0]
    for y in range(head.height):
        if px[edge, y][3]:
            px[edge, y] = INK["O"] + (255,)
    return head


def small_wing(dragon: Image.Image) -> Image.Image:
    w = dragon.crop(D_WING)
    return w.resize((w.width // 3, w.height // 3), Image.NEAREST)


def paste_opaque(dst: Image.Image, src: Image.Image, at: tuple[int, int]) -> None:
    """Pixels land whole or not at all: the two ramps never blend across an edge."""
    sp, dp = src.load(), dst.load()
    for y in range(src.height):
        for x in range(src.width):
            if sp[x, y][3] >= 128:
                X, Y = at[0] + x, at[1] + y
                if 0 <= X < dst.width and 0 <= Y < dst.height:
                    dp[X, Y] = sp[x, y][:3] + (255,)


def battle_stitch(cell: Image.Image, dy: int = 0) -> None:
    px = cell.load()
    y = B_SEAM_Y + dy
    for x in range(*B_SEAM_X):
        if px[x, y - 1][3] or px[x, y + 1][3]:
            px[x, y] = SEAM + (255,)
    for x in range(B_SEAM_X[0] + 6, B_SEAM_X[1] - 4, 11)[:4]:
        for j in (-2, -1, 0, 1, 2):
            px[x, y + j] = STAPLE + (255,)


def smoke(cell: Image.Image, x: int, y: int, size: int) -> None:
    """A grey puff with two embers: what comes out when he means fire."""
    px = cell.load()
    for j in range(-size, size + 1):
        for i in range(-size, size + 1):
            if i * i + j * j <= size * size and 0 <= x + i < cell.width and 0 <= y + j < cell.height:
                px[x + i, y + j] = ((176, 176, 172) if (i + j) % 3 else (140, 140, 136)) + (255,)
    for i, j in ((0, 0), (size // 2, -size // 2)):
        px[x + i, y + j] = INK["B"] + (255,)


def battle_frame(body: Image.Image, head: Image.Image, wing: Image.Image, dx: int = 0,
                 head_dx: int = 0, head_dy: int = 0, puff: int = 0) -> Image.Image:
    cell = Image.new("RGBA", (256, 256))
    paste_opaque(cell, wing, (WING_AT[0] + dx, WING_AT[1]))
    shifted = Image.new("RGBA", (256, 256))
    shifted.alpha_composite(body, (dx, 0))
    paste_opaque(cell, shifted, (0, 0))
    paste_opaque(cell, head, (D_AT[0] + dx + head_dx, D_AT[1] + head_dy))
    battle_stitch(cell, head_dy if head_dy > 0 else 0) if head_dx == 0 else battle_stitch(cell)
    if puff:
        smoke(cell, D_AT[0] + dx + head_dx - 4, D_AT[1] + head_dy + 72, puff)
    return cell


def build_battle() -> list[Image.Image]:
    """idle 0-1, attack 2-3, hit 4, dead 5 at 256 px (halved on save)."""
    body = Image.open(PRE_GOBLIN).convert("RGBA").crop((0, 0, 256, 256)).copy()
    erase_goblin_head(body)
    dragon = Image.open(DRAGON).convert("RGBA")
    head0 = dragon_head(dragon.crop((0, 0, 256, 256)))
    head1 = dragon_head(dragon.crop((256, 0, 512, 256)))
    wing = small_wing(dragon.crop((0, 0, 256, 256)))
    return [
        battle_frame(body, head0, wing),
        battle_frame(body, head1, wing, head_dy=2),
        battle_frame(body, head0, wing, dx=-8, puff=5),
        battle_frame(body, head0, wing, dx=-16, puff=9),
        battle_frame(body, head0, wing, dx=8, head_dx=4),
        battle_frame(body, head0, wing, head_dx=-4, head_dy=8),
    ]


def strip(frames: list[Image.Image]) -> Image.Image:
    out = Image.new("RGBA", (128 * len(frames), 128))
    for i, f in enumerate(frames):
        out.alpha_composite(f.resize((128, 128), Image.NEAREST), (i * 128, 0))
    return out


def portrait(idle: Image.Image) -> Image.Image:
    face = idle.crop((52, 46, 180, 174))
    return face.resize((256, 256), Image.NEAREST)


def main() -> None:
    # The walk sheet is no longer derived: it is the 48px redraw in tools/prince_snary_walk/ (this composite was 32px and crude).
    # Opt back in with --derived-overworld; it would overwrite the redraw with the 128x128 stand-in.
    if "--derived-overworld" in sys.argv:
        OUT_OW.parent.mkdir(parents=True, exist_ok=True)
        build_overworld().save(OUT_OW)
    frames = build_battle()
    strip(frames).save(OUT_BATTLE)
    if "--derived-portrait" in sys.argv:  # the shipped portrait is tools/gen_prince_snary_portrait.py's; this is the $0 fallback
        portrait(frames[0]).save(OUT_PORTRAIT)
    for p in ((OUT_OW,) if "--derived-overworld" in sys.argv else ()) + (OUT_BATTLE,):
        print(f"wrote {p.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
