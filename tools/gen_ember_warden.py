#!/usr/bin/env python3
"""The Ember Warden's own sheet, step 1 at $0 (cowir-battle 29855: he shipped as a placeholder alias of cursed_armor.png;
"a forge-hot plate sheet under ember_warden is the ask").

Derived from the Cursed Armor's one clean standing pose (frames 3-4, the range both entries already idle on), re-plated:
the blue-violet steel becomes soot-black iron with a red-brown cast, the orange trim climbs to forge heat, plate pixels
touching a hot seam pick up an ember bounce, and the sword's steel stays cold so it still reads as a blade. Same silhouette
and ground line, so every guard that measured the alias measures this the same way. Two frames only: attack / hit / dead
keep pointing at the idle picture (as the alias did) until the paid motion regen draws them from THIS idle.

    uv run python tools/gen_ember_warden.py            # writes assets/sprites/monsters/ember_warden.png + tmp/ember_warden.png
"""
from __future__ import annotations

import numpy as np
from PIL import Image

SRC = "assets/sprites/monsters/cursed_armor.png"
OUT = "assets/sprites/monsters/ember_warden.png"
FW = 256
FRAMES = (3, 4)
IRON = np.array([(18, 12, 14), (38, 24, 24), (62, 40, 36), (92, 62, 54), (128, 92, 80)])     # soot iron, dark -> lit
HEAT = np.array([(150, 40, 24), (214, 86, 28), (246, 150, 40), (255, 214, 96), (255, 246, 190)])
BOUNCE = np.array([70, 22, 0])


def replate(f: np.ndarray) -> np.ndarray:
    out = f.copy()
    r, g, b = (f[..., i].astype(int) for i in range(3))
    solid = f[..., 3] >= 128
    lum = (r * 3 + g * 6 + b) // 10
    warm = solid & (r > g + 25) & (r > b + 50)
    cold_steel = solid & ~warm & (abs(r - g) < 14) & (abs(g - b) < 22) & (lum > 120)          # the blade: near-grey, bright
    plate = solid & ~warm & ~cold_steel
    out[plate, :3] = IRON[np.clip(lum[plate] * len(IRON) // 150, 0, len(IRON) - 1)]
    out[warm, :3] = HEAT[np.clip((lum[warm] - 60) * len(HEAT) // 130, 0, len(HEAT) - 1)]
    pad = np.pad(warm, 1)
    near = pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]
    glow = plate & near
    out[glow, :3] = np.clip(out[glow, :3].astype(int) + BOUNCE, 0, 255)
    return out


def main() -> None:
    sheet = np.array(Image.open(SRC).convert("RGBA"))
    frames = [replate(sheet[:, i * FW:(i + 1) * FW]) for i in FRAMES]
    Image.fromarray(np.concatenate(frames, axis=1)).save(OUT)
    look = Image.new("RGBA", (FW * 4, FW), (128, 128, 128, 255))
    for k, i in enumerate(FRAMES):
        look.alpha_composite(Image.fromarray(sheet[:, i * FW:(i + 1) * FW]), (k * FW, 0))
        look.alpha_composite(Image.fromarray(frames[k]), ((2 + k) * FW, 0))
    look.crop((0, 60, FW * 4, 256)).save("tmp/ember_warden.png")
    print("wrote", OUT, "and tmp/ember_warden.png (cursed armor 3-4 | ember warden 0-1)")


if __name__ == "__main__":
    main()
