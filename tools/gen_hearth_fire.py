#!/usr/bin/env python3
"""Animated hearth fire: one looping strip per fireplace opening, replacing the procedural GDScript flame.

struktured 2026-11-30 (via cowir-main 29746): "the fireplace fire is not up to par with the rest of the sprite work,
upgrade it." Drawn here, $0, deterministic: licking tongues that sway and stretch on integer cycles (so frame 8 runs
back into frame 1 with no seam), a white-hot core low in the fire, two charred logs with glowing cracks, a short iron
grate in front, and embers that rise and wink out. Each strip is sized to the opening of the hearth it sits in, and
each frame's "heat" (its mean brightness relative to the strip's) goes into the manifest so the room's light can
pulse with the drawing instead of on its own sine.

Palette: sampled from the artist's fighter/cleric/mage/rogue idle sheets (reds, oranges, golds, the warm white, the
leather browns for the logs).

Outputs (all new files; nothing existing is overwritten):
  assets/sprites/interiors/fire/hearth_fire_inn.png              8 x 48x40, the painted inn surround (55x43 opening)
  assets/sprites/interiors/fire/hearth_fire_tavern.png           8 x 56x46, the tavern firebox (68 wide)
  assets/sprites/interiors/fire/hearth_fire_harmonia_library.png 8 x 18x24, the library's small arch (21x30)
  assets/sprites/interiors/fire/hearth_fire_inn_harmonia.png     8 x 40x32, Harmonia's drawn hearth
  assets/sprites/interiors/harmonia/hearth_inn_open.png          that hearth with its painted fire cleared to soot
                                                                 (hearth_inn.png stays; the manifest repoints)
    uv run python tools/gen_hearth_fire.py [--preview]
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
FIRE_DIR = ROOT / "assets/sprites/interiors/fire"
HEARTH_SRC = ROOT / "assets/sprites/interiors/harmonia/hearth_inn.png"
HEARTH_OPEN = ROOT / "assets/sprites/interiors/harmonia/hearth_inn_open.png"
FRAMES = 8
HEARTH_FIRE_X = 57          # Harmonia hearth: centre of the cleared opening (x 35..80) in the 96x64 image
HEARTH_FLOOR_Y = 52         # ... and the opening's floor; the strip's bottom row sits on it

# heat ramp, coolest to hottest (artist-sampled)
RAMP = [(67, 35, 30), (157, 49, 35), (223, 113, 38), (234, 167, 44), (246, 225, 51), (254, 243, 192)]
LOG = [(49, 37, 30), (79, 53, 36), (111, 70, 43)]
IRON = [(34, 30, 34), (56, 54, 59), (89, 86, 82)]
SOOT = [(22, 15, 13), (31, 21, 17), (42, 28, 21)]

# (name, frame w, frame h, tongues) -- each tongue: (x as a fraction of w, height as a fraction of flame h, width px)
SIZES = {
    "inn": (48, 40, [(0.30, 0.62, 7), (0.50, 0.95, 9), (0.70, 0.70, 7), (0.40, 0.50, 5), (0.62, 0.55, 5)]),
    "tavern": (56, 46, [(0.26, 0.60, 8), (0.46, 0.95, 10), (0.62, 0.85, 9), (0.78, 0.55, 7), (0.36, 0.45, 5)]),
    "harmonia_library": (18, 24, [(0.38, 0.80, 4), (0.62, 0.95, 4)]),
    "inn_harmonia": (40, 32, [(0.30, 0.62, 6), (0.50, 0.95, 8), (0.70, 0.70, 6), (0.42, 0.48, 4)]),
}


def _heat(x: float, y: float, w: int, h: int, tongues: list, t: int) -> float:
    """Heat at (x, y) in frame t: the hottest tongue's value, 0 outside every tongue. Every phase is 2*pi*k*t/FRAMES."""
    base = h - 6                                     # the flames rise from the top of the log pile
    ph = 2 * math.pi * t / FRAMES
    best = 0.0
    for i, (fx, fh, fw) in enumerate(tongues):
        sway = 1.6 * math.sin(ph + i * 1.9) + 0.8 * math.sin(2 * ph + i * 0.7)
        height = fh * base * (0.86 + 0.14 * math.sin(ph * (1 + i % 2) + i * 2.3))
        if height < 2:
            continue
        rise = (base - y) / height                     # 0 at the base, 1 at the tip
        if rise < -0.15 or rise > 1.0:
            continue
        cx = fx * w + sway * max(0.0, rise) ** 1.3      # tips sway, roots stay put
        cx += 0.9 * math.sin(ph * 3 + y * 0.55 + i)     # a lick that runs up the tongue
        half = fw * (1.0 - max(0.0, rise)) ** 0.8 + 0.6
        d = abs(x - cx) / half
        if d >= 1.0:
            continue
        best = max(best, (1.0 - d * d) * (1.0 - 0.75 * max(0.0, rise)))
    return best


def fire_strip(w: int, h: int, tongues: list, bed: bool = True) -> tuple[Image.Image, list[float]]:
    """bed=False draws the flame and embers alone (a brazier or a carried flame brings its own bowl)."""
    strip = Image.new("RGBA", (w * FRAMES, h))
    px = strip.load()
    totals = []
    for t in range(FRAMES):
        ox = t * w
        total = 0
        for y in range(h):
            for x in range(w):
                v = _heat(x + 0.5, y + 0.5, w, h, tongues, t)
                if v <= 0.04:
                    continue
                core = max(0.0, 1.0 - abs(x - w / 2) / (w * 0.22)) * max(0.0, 1.0 - (h - 6 - y) / (h * 0.45))
                v = min(1.0, v + 0.32 * core)
                lvl = min(len(RAMP) - 1, int(v * len(RAMP)))
                px[ox + x, y] = RAMP[lvl] + (255,)
                total += sum(RAMP[lvl])
        # logs: two charred logs crossed low in the fire, cracks glowing in step with the flames
        for y in range(h - 6, h - 1) if bed else ():
            for x in range(int(w * 0.12), int(w * 0.88)):
                upper = abs((y - (h - 6)) - (x - w * 0.12) * 4 / (w * 0.76)) < 1.6
                lower = abs((y - (h - 6)) - (4 - (x - w * 0.12) * 4 / (w * 0.76))) < 1.6
                if upper or lower:
                    shade = LOG[2] if y == h - 6 else LOG[1] if y < h - 3 else LOG[0]
                    if (x * 7 + y * 3 + t) % 11 == 0:
                        shade = RAMP[3] if (x + t) % 2 else RAMP[2]
                    px[ox + x, y] = shade + (255,)
        # grate: a bar along the bottom and short posts at either end, lit on top
        for x in range(int(w * 0.10), int(w * 0.90) + 1) if bed else ():
            px[ox + x, h - 1] = IRON[1] + (255,)
        for gx in (int(w * 0.10), int(w * 0.90)) if bed else ():
            for y in range(h - 4, h):
                px[ox + gx, y] = (IRON[2] if y == h - 4 else IRON[0]) + (255,)
        # embers: rise from the fire, drift, wink out near the top
        for k in range(max(2, w // 8)):
            life = ((t / FRAMES) + k * 0.37) % 1.0
            ex = int(w * (0.25 + 0.5 * ((k * 0.618) % 1.0)) + 2 * math.sin(2 * math.pi * life + k))
            ey = int((h - 8) - life * (h - 4))
            if 0 <= ex < w and 0 <= ey < h and life < 0.85:
                px[ox + ex, ey] = (RAMP[4] if life < 0.4 else RAMP[2]) + (255,)
        totals.append(total)
    mean = sum(totals) / len(totals)
    return strip, [round(v / mean, 3) for v in totals]


def open_hearth() -> Image.Image:
    """Harmonia's drawn hearth with the painted fire and grate cleared to a soot back wall (the strip brings its own)."""
    im = Image.open(HEARTH_SRC).convert("RGBA")
    px = im.load()
    for y in range(15, 52):
        for x in range(35, 81):
            top = 15 + int(4 * ((x - 57.5) / 23.0) ** 4)  # the arch's shoulders
            if y < top:
                continue
            course = (y - 15) // 5
            mortar = (y - 15) % 5 == 4 or (x + course * 4) % 9 == 0
            base = SOOT[0] if mortar else SOOT[1 + ((x * 31 + y * 17) % 7 == 0)]  # speckle, like the painted stone
            # the back wall catches the fire: a warm falloff around the fire's heart, quantised to 3 steps
            d = math.hypot((x - HEARTH_FIRE_X) / 22.0, (y - 46) / 16.0)
            warm = max(0.0, 1.0 - d)
            step = min(2, int(warm * 3.2))
            tint = [(0, 0, 0), (26, 10, 2), (58, 24, 6)][step]
            px[x, y] = tuple(min(255, c + t) for c, t in zip(base, tint)) + (255,)
    return im


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--print-heat", action="store_true", help="print each strip's per-frame heat (the manifest values)")
    args = ap.parse_args()
    FIRE_DIR.mkdir(parents=True, exist_ok=True)
    heats = {}
    for name, (w, h, tongues) in SIZES.items():
        strip, heat = fire_strip(w, h, tongues)
        strip.save(FIRE_DIR / f"hearth_fire_{name}.png")
        heats[name] = heat
        print(f"wrote {(FIRE_DIR / f'hearth_fire_{name}.png').relative_to(ROOT)}  {FRAMES} x {w}x{h}")
    open_hearth().save(HEARTH_OPEN)
    print(f"wrote {HEARTH_OPEN.relative_to(ROOT)}")
    if args.print_heat:
        print(json.dumps(heats))


if __name__ == "__main__":
    main()
