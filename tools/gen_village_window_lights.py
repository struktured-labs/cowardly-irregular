#!/usr/bin/env python3
"""Night windows for Harmonia's drawn houses: one transparent PNG per house, same size, holding only its lit panes.

Panes are found by colour inside hand-placed rectangles, so frames, shutters and flower boxes stay dark.
Usage: gen_village_window_lights.py            writes assets/sprites/buildings/medieval/lights_<house>.png
Needs Pillow (uv run --with pillow). Reads the houses, never writes them.
"""
from pathlib import Path
from PIL import Image

HERE = Path(__file__).resolve().parent.parent / "assets/sprites/buildings/medieval"
TOP, LOW = (255, 222, 132), (248, 176, 80)      # warm glass, upper and lower part of a pane
GLASS = [(96, 128, 224), (208, 96, 112), (240, 200, 112)]  # the chapel's stained window
# house -> (dark panes, already lit panes, stained glass), rectangles as x, y, w, h in the picture's own pixels
HOUSES = {
    "harmonia_arcana": ([(20, 58, 8, 11), (50, 58, 7, 11), (103, 58, 7, 11), (133, 58, 7, 11)], [], []),
    "harmonia_arms": ([(35, 75, 12, 14), (88, 75, 12, 14), (141, 75, 12, 14)], [], []),
    "harmonia_chapel": ([(31, 95, 10, 16), (151, 95, 10, 16), (31, 139, 10, 16), (150, 139, 11, 16)], [], [(84, 86, 22, 36)]),
    # ONE window on purpose (cowir-story): its door says "Somebody is humming inside. Nobody answers." The other four,
    # left dark, are at (27, 65, 14, 15), (71, 65, 16, 12), (26, 108, 16, 15) and (118, 108, 17, 15).
    "harmonia_house": ([(120, 65, 15, 15)], [], []),
    "harmonia_library": ([(26, 73, 12, 23), (65, 73, 10, 23), (104, 73, 12, 23), (143, 73, 12, 23),
                          (26, 122, 12, 24), (56, 124, 11, 23), (115, 124, 11, 23), (144, 122, 12, 24)], [], []),
    "harmonia_remedies": ([(48, 37, 14, 14), (131, 37, 15, 14), (45, 67, 14, 16), (137, 67, 15, 16)], [], []),
    "harmonia_inn": ([], [(47, 45, 15, 15), (131, 45, 15, 15), (29, 100, 16, 20), (146, 100, 18, 20), (63, 100, 11, 22)], []),
    "harmonia_tavern": ([], [(31, 35, 12, 12), (75, 46, 11, 11), (117, 35, 12, 12), (29, 67, 16, 18), (72, 67, 16, 18),
                             (115, 67, 16, 18), (28, 113, 18, 21), (115, 113, 17, 21), (56, 118, 8, 11), (97, 118, 8, 11)], []),
}


def lights(img, dark, lit, stained):
    out = Image.new("RGBA", img.size, (0, 0, 0, 0))
    src, dst = img.load(), out.load()
    for rects, kind in ((dark, "dark"), (lit, "lit"), (stained, "stained")):
        for x0, y0, w, h in rects:
            for y in range(y0, min(y0 + h, img.height)):
                for x in range(x0, min(x0 + w, img.width)):
                    r, g, b, a = src[x, y]
                    if a < 255:
                        continue
                    if kind == "dark" and r + g + b < 230 and r - b < 30:
                        dst[x, y] = (TOP if y < y0 + h * 0.55 else LOW) + (255,)
                    elif kind == "lit" and r > 190 and g > 120 and r - b > 70:
                        dst[x, y] = (r, g, b, 255)
                    elif kind == "stained" and b > r + 12:
                        dst[x, y] = GLASS[(x // 3 + y // 4) % 3] + (255,)
    for rects in (dark,):
        for rect in rects:
            whole_panes(dst, rect)
    return out


def whole_panes(dst, rect):
    """Dark wood is close to dark glass in colour, so a raw cut is ragged: redraw it as whole panes between straight bars.

    A row or column belongs to the glass when enough of it was found; the bars are the gaps left between those."""
    x0, y0, w, h = rect
    cols = [sum(1 for y in range(y0, y0 + h) if dst[x, y][3]) for x in range(x0, x0 + w)]
    rows = [sum(1 for x in range(x0, x0 + w) if dst[x, y][3]) for y in range(y0, y0 + h)]
    keep_x = [c >= 0.5 * max(cols) for c in cols]
    keep_y = [r >= 0.5 * max(rows) for r in rows]
    for j in range(h):
        for i in range(w):
            on = keep_x[i] and keep_y[j]
            dst[x0 + i, y0 + j] = ((TOP if j < h * 0.55 else LOW) + (255,)) if on else (0, 0, 0, 0)


if __name__ == "__main__":
    for name, (dark, lit, stained) in HOUSES.items():
        out = lights(Image.open(HERE / f"{name}.png").convert("RGBA"), dark, lit, stained)
        n = sum(1 for p in out.getdata() if p[3])
        if n < 40:
            raise SystemExit(f"{name}: only {n} lit pixels; its rectangles no longer sit on its windows")
        out.save(HERE / f"lights_{name}.png")
        print(f"{name}: {n} lit pixels")
