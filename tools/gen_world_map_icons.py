#!/usr/bin/env python3
"""World Map place icons: one 12px strip for cowir-overworld's WorldAtlasView (lane/the-world-map-is-a-map, 29705).

Hand-inked, $0, deterministic. Each icon keeps its OverworldMinimap.DOT_COLORS hue as the body colour, so the map,
its legend and the minimap still agree on what colour a cave is.
Cells, left to right, 12x12 each, transparent:
  0 village   1 cave   2 dragon   3 castle   4 portal   5 you_are_here
    uv run python tools/gen_world_map_icons.py
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets/sprites/ui/world_map_icons.png"
CELL = 12
ORDER = ("village", "cave", "dragon", "castle", "portal", "you_are_here")

INK = {
    "O": (16, 14, 20),       # outline
    "W": (250, 246, 232),    # highlight
    # village: DOT_COLORS green 0.2,0.8,0.2 roofs, wall cream
    "g": (51, 204, 51), "G": (28, 128, 36), "w": (222, 206, 168), "d": (120, 84, 52),
    # cave: DOT_COLORS orange 0.8,0.4,0.1 rock
    "c": (204, 102, 26), "C": (140, 64, 16), "k": (36, 22, 14),
    # dragon: DOT_COLORS red 1.0,0.2,0.2
    "r": (255, 51, 51), "R": (168, 24, 32), "y": (255, 214, 90),
    # castle: DOT_COLORS gold 1.0,0.84,0.3
    "a": (255, 214, 77), "A": (178, 136, 34),
    # portal: DOT_COLORS purple 0.6,0.3,0.9
    "p": (153, 77, 230), "P": (92, 40, 150), "l": (220, 190, 255),
    # you are here: white with a red heart of a pin, reads on every terrain
    "u": (255, 255, 255), "U": (200, 40, 48),
}

ICONS = {
    "village": [
        "............",
        "....OO......",
        "...OggO.....",
        "..OggggO.OO.",
        ".OGGGGGGOggO",
        "..OwwwwOGGGG",
        "..OwddwOwwwO",
        "..OwddwOwdwO",
        "..OOOOOOOOOO",
        "............",
        "............",
        "............",
    ],
    "cave": [
        "............",
        "....OOOO....",
        "...OccccOO..",
        "..OcccccccO.",
        ".OccOOOOccCO",
        ".OcOkkkkOcCO",
        "OccOkkkkkOCO",
        "OcOkkkkkkOCO",
        "OCOkkkkkkOCO",
        "OOOOOOOOOOOO",
        "............",
        "............",
    ],
    "dragon": [
        "O.........O.",
        "OO.......OO.",
        "ORO.OOO.ORO.",
        ".ORORrrOROO.",
        "..ORryrrRO..",
        "..ORrrrrrO..",
        "...ORrrrRO..",
        "...ORrWrRO..",
        "....ORrRO...",
        ".....OrO....",
        "......O.....",
        "............",
    ],
    "castle": [
        "............",
        "O.O....O.O..",
        "OaO....OaO..",
        "OaOOOOOOaO..",
        "OaaOaOaOaaO.",
        "OaaaaaaaaaO.",
        "OaAaaOOaaAO.",
        "OaAaOkkOaAO.",
        "OaAaOkkOaAO.",
        "OOOOOOOOOOO.",
        "............",
        "............",
    ],
    "portal": [
        "....OOOO....",
        "...OppppO...",
        "..OpPPPPpO..",
        ".OpPlllPPpO.",
        ".OpPlWWlPpO.",
        ".OpPlWWlPpO.",
        ".OpPlllPPpO.",
        ".OpPPPPPPpO.",
        "..OpPPPPpO..",
        "...OppppO...",
        "....OOOO....",
        "............",
    ],
    "you_are_here": [
        "...OOOOO....",
        "..OUUUUUO...",
        ".OUUuuuUUO..",
        ".OUuuuuuUO..",
        ".OUuuuuuUO..",
        ".OUUuuuUUO..",
        "..OUUUUUO...",
        "...OUUUO....",
        "....OUO.....",
        ".....O......",
        "............",
        "............",
    ],
}


def build() -> Image.Image:
    out = Image.new("RGBA", (CELL * len(ORDER), CELL))
    px = out.load()
    for i, name in enumerate(ORDER):
        rows = ICONS[name]
        assert len(rows) == CELL and all(len(r) == CELL for r in rows), name
        for y, line in enumerate(rows):
            for x, ch in enumerate(line):
                if ch != ".":
                    px[i * CELL + x, y] = INK[ch] + (255,)
    return out


if __name__ == "__main__":
    OUT.parent.mkdir(parents=True, exist_ok=True)
    build().save(OUT)
    print(f"wrote {OUT.relative_to(ROOT)} ({CELL}px cells: {', '.join(ORDER)})")
