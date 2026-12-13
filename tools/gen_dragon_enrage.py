#!/usr/bin/env python3
"""A dragon's ENRAGE frames, derived from its own idle at $0 (struktured via cowir-main 29781: every boss gets a 50% phase,
and the dragons get "charge, release and enrage frames").

No new drawing: each idle frame is heated. The element's glowing pixels (warm cracks for Pyrroth) climb one or two steps up
a hotter ramp, the dark scales take a faint ember tint, and a 1-px rim of the element's colour wraps the silhouette, pulsing
between the two frames. Same pixels, same pose and ground line, so it reads as the SAME creature, angrier.

    uv run python tools/gen_dragon_enrage.py fire_dragon [--write]       # appends "enrage" as 2 new frames
    python3 tools/gen_dragon_enrage.py --selftest

Without --write it only renders tmp/enrage_<monster>.png on grey for an eye check. Refuses a sheet that is not T1, and an
animation name the sheet already has (as append_motion_frames does).
"""
from __future__ import annotations

import json
import sys

import numpy as np
from PIL import Image

MANIFEST = "data/sprite_manifest.json"
# element -> (is_glow(rgb) predicate params, hotter ramp, rim colour pair, scale tint)
ELEMENTS = {
    "fire_dragon": {"ramp": [(157, 49, 35), (223, 113, 38), (240, 191, 47), (254, 243, 192)],
                    "rim": [(223, 113, 38), (246, 225, 51)], "tint": (22, 4, 0)},
}


def _glow_mask(a: np.ndarray) -> np.ndarray:
    """Warm, bright, saturated pixels: the lava cracks, eyes and wing membrane glow."""
    r, g, b = (a[..., i].astype(int) for i in range(3))
    return (a[..., 3] >= 128) & (r > 120) & (r > g + 30) & (r > b + 60)


def heat(frame: np.ndarray, cfg: dict, pulse: int) -> np.ndarray:
    out = frame.copy()
    solid = frame[..., 3] >= 128
    glow = _glow_mask(frame)
    ramp = np.array(cfg["ramp"])
    lum = frame[..., :3].astype(int).sum(axis=2)
    # each glowing pixel steps up the ramp from where its brightness already sits; pulse 1 climbs one step further
    idx = np.clip(np.searchsorted(ramp.sum(axis=1), lum) + 1 + pulse, 0, len(ramp) - 1)
    out[glow, :3] = ramp[idx[glow]]
    dark = solid & ~glow
    out[dark, :3] = np.clip(frame[dark, :3].astype(int) + np.array(cfg["tint"]), 0, 255)
    # 1-px rim just outside the silhouette
    pad = np.pad(solid, 1)
    near = pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]
    rim = near & ~solid
    out[rim] = list(cfg["rim"][pulse]) + [255]
    return out


def build(monster: str) -> tuple[np.ndarray, list[np.ndarray]]:
    m = json.load(open(MANIFEST))
    e = m["monster_sheets"][monster]
    sheet = np.array(Image.open(e["path"].replace("res://", "")).convert("RGBA"))
    fw = e["frame_width"]
    idle = e["animations"]["idle"]
    frames = [sheet[:, i * fw:(i + 1) * fw] for i in range(idle["start"], idle["end"] + 1)]
    return sheet, [heat(f, ELEMENTS[monster], k % 2) for k, f in enumerate(frames)]


def selftest() -> int:
    f = np.zeros((8, 8, 4), np.uint8)
    f[2:6, 2:6] = (30, 30, 30, 255)
    f[3, 3] = (200, 60, 30, 255)                       # one crack pixel
    cfg = ELEMENTS["fire_dragon"]
    h = heat(f, cfg, 0)
    fails = []
    if tuple(h[3, 3, :3]) == (200, 60, 30):
        fails.append("the crack did not heat")
    if h[1, 3, 3] != 255 or tuple(h[1, 3, :3]) != cfg["rim"][0]:
        fails.append("no rim outside the silhouette")
    if h[0, 0, 3] != 0:
        fails.append("the rim spread past one pixel")
    if tuple(h[2, 2, :3]) == (30, 30, 30):
        fails.append("the scales took no tint")
    if not (heat(f, cfg, 1)[1, 3, :3] != h[1, 3, :3]).any():
        fails.append("the rim does not pulse between frames")
    for x in fails:
        print("SELFTEST FAIL:", x)
    print("selftest:", "FAIL" if fails else "ok")
    return 1 if fails else 0


def main() -> int:
    if "--selftest" in sys.argv:
        return selftest()
    monster = sys.argv[1]
    m = json.load(open(MANIFEST))
    e = m["monster_sheets"][monster]
    if e.get("tier") != "T1":
        print(f"REFUSED: {monster} is {e.get('tier')}, not T1"); return 2
    if "enrage" in e["animations"]:
        print(f"REFUSED: {monster} already has enrage"); return 2
    sheet, frames = build(monster)
    look = Image.new("RGBA", (256 * (2 + len(frames)), 256), (128, 128, 128, 255))
    fw = e["frame_width"]
    for k in range(2):
        look.alpha_composite(Image.fromarray(sheet[:, k * fw:(k + 1) * fw]), (k * 256, 0))
    for k, f in enumerate(frames):
        look.alpha_composite(Image.fromarray(f), ((2 + k) * 256, 0))
    look.save(f"tmp/enrage_{monster}.png")
    print(f"look: tmp/enrage_{monster}.png")
    if "--write" in sys.argv:
        start = sheet.shape[1] // fw
        Image.fromarray(np.concatenate([sheet] + frames, axis=1)).save(e["path"].replace("res://", ""))
        e["animations"]["enrage"] = {"start": start, "end": start + len(frames) - 1}
        e["source"] += (f" -- enrage {start}-{start + len(frames) - 1} APPENDED by tools/gen_dragon_enrage.py ($0): the idle "
                        "frames heated (cracks up the ramp, ember tint, a pulsing 1-px rim) for the 50% phase "
                        "(struktured via cowir-main 29781). Earlier frames untouched.")
        open(MANIFEST, "w").write(json.dumps(m, indent=2, ensure_ascii=False) + "\n")
        print(f"appended enrage {start}-{start + len(frames) - 1}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
