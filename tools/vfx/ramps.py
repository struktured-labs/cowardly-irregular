#!/usr/bin/env python3
"""cowir's VFX colour ramps as hard pixel-art palettes.

FractalFX.PALETTES holds each ramp as Godot gradient stops (t, Color). A sprite strip drawn for the
`frames` phase kind cannot use a gradient: it is SNES-style pixel art, so it picks from a few flat
steps of the same ramp. `steps(name, n)` samples a ramp at n evenly spaced points and drops alpha,
which is what both the strip generators and the palette checker use, so an authored strip and its
check can never disagree about what "on-palette" means.
"""
import re
from pathlib import Path

FRACTAL_FX = Path(__file__).resolve().parents[2] / "src/battle/FractalFX.gd"

_STOP = re.compile(r"\[\s*([0-9.]+)\s*,\s*Color\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)\s*\)\s*\]")


def load_palettes(path: Path = FRACTAL_FX) -> dict:
    """Parse `const PALETTES := { "name": [[t, Color(r,g,b,a)], ...], ... }` out of FractalFX.gd."""
    src = path.read_text()
    start = src.index("const PALETTES := {")
    end = src.index("\n}\n", start)
    body = src[start:end] + '\n"'  # sentinel: the last entry needs a following key for the lookahead
    out: dict = {}
    for m in re.finditer(r'"([a-z0-9_]+)":\s*\[(.*?)\]\s*,?\s*(?=\n\s*(?:"|##|$))', body, re.S):
        stops = [(float(s[0]), tuple(float(v) for v in s[1:])) for s in _STOP.findall(m.group(2))]
        if stops:
            out[m.group(1)] = stops
    return out


def sample(stops: list, t: float) -> tuple:
    t = min(max(t, 0.0), 1.0)
    for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
        if t0 <= t <= t1:
            u = 0.0 if t1 == t0 else (t - t0) / (t1 - t0)
            return tuple(a + (b - a) * u for a, b in zip(c0, c1))
    return stops[-1][1]


def steps(name: str, n: int, palettes: dict | None = None, stop_at: float = 0.85) -> list:
    """n opaque RGB steps from the ramp's hot end to `stop_at` (its last stop is fully transparent)."""
    pal = (palettes or load_palettes())[name]
    out = []
    for i in range(n):
        r, g, b, _a = sample(pal, stop_at * i / max(n - 1, 1))
        out.append((round(r * 255), round(g * 255), round(b * 255)))
    return out


if __name__ == "__main__":
    for name, stops in load_palettes().items():
        print(f"{name:8s} {len(stops)} stops  4 steps: {steps(name, 4)}")
