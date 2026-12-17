# proto_dash_slash: take history

Rendered headless with `tools/fx_clip.sh` (xvfb, sandboxed `user://`, pads hidden, battle speed
1.5x = engine 0.375, 30 fps) under `systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=0`.
The battle clock is anchored on the movie frame `play()` fired on (`[FXCLIP] play_frame=11`).

| file | what |
|---|---|
| `results/strips_4x.png` | the three drawn strips at 4x: arc (6 cells), burst (4), afterglow (5) |
| `results/take2_sheet.png` | take 2, every 2nd frame from onset to settle, PEAK marked |
| `results/take2_timeline.png` | take 2 activity over battle seconds, with each layer's start |
| `results/take1_vs_take2.png` | the two takes in rows, same column = same battle time |
| `results/take2.gif` | take 2 as played |

All three strips pass `check_strip.py`: whole cells, 0 semi-transparent px, 0 off-ramp colours,
3-4 colours each.

## Take 1, composed

Six layers as planned (README). Measured: peak +0.250 s (activity 9.1), settle +0.488 s.

Review (first off moment):
```
TAKE 1: first off at f20 (+0.01s): a full-width line hangs from caster to target until f40; reads as a beam, not a dash
LAYER: 2 dash   PHASE: streak @ 0.08
FIX: streak life 0.25 -> 0.08, width 1.4 -> 0.7 (the afterimages already carry the dash)
KEEP: 1 anticipation, 3 slash, 4 sparks, 5 impact, 6 afterglow
```

The review also caught a problem in the measuring tool. The first timeline started its clock from a
brightness onset, which the faint anticipation flash never tripped, so every layer marker drew 0.08 s
late. `fx_clip.gd` now logs `play_frame`, and `clipkit` anchors on it. A `timeline` that disagrees
with the sheet is a broken instrument, not a finding about the effect.

## Take 2, one change

Exactly one phase differs from take 1 (layer 2's `streak`). Measured on the same clock:
- The beam is gone. The dash reads as afterimages ending in the cut (`take1_vs_take2.png`, columns
  +0.137 to +0.325).
- Peak activity is 9.1 -> 7.6. Peak and settle times are unchanged: +0.250 / +0.488.
- **The KEEP layers did not move.** All 17 frames before the streak starts (< 0.08 s) are
  byte-identical in activity, and the max difference after 0.45 s is 0.0.

## Next finding (take 3, not made)

```
TAKE 2: peak at +0.250 s is 2.4 frames after impact (0.22); the skill wants <= 1
LAYER: 5 impact   PHASE: frames (burst) @ 0.22
FIX candidate: burst dur 0.12 -> 0.08 so its widest cell lands on the hit, or start it at 0.21
KEEP: 1, 2, 3, 4, 6
```

This one is close to taste: the burst *growing* through the hit-stop may be the look the person
wants. Per the review skill it goes back to the person, framed by layer.

## Fire (Ignis), .910: tried, lost, unwired for .911

The dash-slash, recoloured as fire and flourishing around the caster, shipped as Fire's look in
.910. struktured played it on moonshot (2026-12-16): "arguably worse than my prior version, less
impressive and flashy." **It lost because it is less flashy than the old Fire (`fire_battle`).**
Fire plays `fire_battle` again from .911.

Kept in the repo, unwired: the `proto_dash_slash` sequence, the fire strips, the skills and these
tools. `test_proto_dash_slash_plays` reds if any ability names the prototype.

**The bar for the next attempt:** a VFX replaces an existing look only after it beats that look
**side by side**, on the same clock (`clipkit compare`, old take vs new), before it is wired. Take 1
vs take 2 compared two prototypes with each other, so nobody ever put the prototype next to the look
it was replacing. That missing comparison is why this lost in play rather than in review.
