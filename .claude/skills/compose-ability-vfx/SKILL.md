---
name: compose-ability-vfx
description: "Compose a battle ability's visual effect for Cowardly Irregular as LAYERED passes (anticipation, travel, main shape, particles, impact, afterglow) on the FractalFX sequence path, with SNES-style pixel sprite strips drawn from cowir's own colour ramps. Use when asked to make, design, build or prototype an ability VFX, a slash, a burst, a starburst, a spell effect or an attack animation overlay, or when someone gives a loose brief like 'a flashy slash with a flower at the end'. Pair with review-ability-vfx for the second pass."
---

# Compose an ability VFX (cowir)

An effect here is a **sequence**: a list of phases, each one layer, each with an `at` in
**battle seconds** (they scale with battle speed, like every other battle animation). FractalFX
(`src/battle/FractalFX.gd`) plays it. You do not write engine code to make an effect. You write
a sequence and, where a layer needs a drawn shape, a pixel-art strip.

The workflow has five steps. Do not skip step 2: a plan you can show is what lets the person
direct you BY LAYER afterwards, which is the whole point.

## 0. Rules that outrank the brief

- **Overlay only.** Never edit a character or monster sprite (`assets/sprites/jobs`, `monsters`).
  Afterimages are tinted COPIES (`lunge` does this). The artist's frames are not a VFX surface.
- **Pacing and balance are not VFX knobs.** An effect must not change when damage lands or how
  long a turn takes. `impact` (battle s) is when damage numbers show; keep it where the move
  already lands it unless asked.
- **Pixel art, not HD-2D.** Strips are drawn at native size, then scaled by an INTEGER
  (`"scale": 2.0` or `3.0`). Hard edges, binary alpha, nearest filtering (the `frames` kind sets
  it). No blur, no soft glow baked into a sprite: glow comes from the procedural layers.
- **Colours come from cowir's ramps.** `FractalFX.PALETTES` (17 named ramps: steel, spark, void,
  flame, frost, holy, ...). A strip uses flat steps of those ramps. A new ramp is a design change:
  say so; don't sneak one in.
- **Prototypes stay out of shipped data.** A new effect lives in `assets/vfx_proto/<id>.json`
  plus its strips beside it until someone promotes it into `data/vfx_sequences.json` and names
  it from an ability's `vfx.sequence`. Strips under `assets/sprites/` are pinned by the artist
  ledger (`tools/update_artist_ledger.py`); generated prototype art does not go there.
- **Headless, sandboxed, capped.** Every godot run sets `XDG_DATA_HOME=$PWD/tmp/...`, runs
  `--audio-driver Dummy` under a timeout, and in the fleet runs inside
  `systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=0`. `tools/fx_clip.sh` sandboxes
  `user://` itself.

## 1. Look at the game first

Before planning, read what already exists for this kind of move:

```bash
python3 -c "import json;s=json.load(open('data/vfx_sequences.json'))['sequences'];print('\n'.join(sorted(s)))"
python3 tools/vfx/ramps.py            # every ramp, as the 4 flat steps a strip may use
```

Render two neighbours (e.g. `melee_backstab`, `strike_impact`) and look at a sheet of each (step 4
shows how). Match the game's scale: a cowir hit is quick. Most strikes are 0.3 to 0.7 battle
seconds from wind-up to settle.

## 2. Plan the layers WITH the person

Turn the loose brief into a table and show it before building. Six layers cover almost every
attack; drop the ones the move doesn't need.

| # | layer | job | typical kinds | typical window (battle s) |
|---|-------|-----|---------------|---------------------------|
| 1 | anticipation | tell the eye where to look | `flash`/`ring` at `origin: caster`, `gather` | 0.00-0.10 |
| 2 | travel / dash | carry the eye to the target | `lunge` (afterimages), `streak`, `bolt`, `ribbon`, dust `puff` | 0.05-0.25 |
| 3 | main shape | THE silhouette people remember | a `frames` strip (slash arc, starburst, flower), `slash`/`arc` light under it | lands on `impact` |
| 4 | particles | energy leaving the hit | `emit` (sparks), `spin_fling`, `glyphs` | `impact` to +0.3 |
| 5 | impact | the hit FEELS like a hit | `impact_frame`, `hitstop`, `flash`, `shake`, `knockback`, a burst strip | exactly `impact` |
| 6 | afterglow / dissolve | let it go without a pop | a dithered fade strip, `puff`, slow `ring` | `impact`+0.1 to +0.6 |

Rules of thumb that hold in this engine:
- Layer 5 lives on ONE moment. Stack `impact_frame`, `hitstop`, `flash` and `shake` on the same
  `at`; a 20 ms spread reads as mush.
- The main shape (3) should be most readable on the impact frame. Make its strip's brightest,
  widest cell land on `impact`, not before.
- Space bright bursts. Two full-screen `flash` phases closer than ~0.06 battle s read as one
  flicker. Light can repeat; flashes should not.
- Every phase carries `"layer": "N name"`. FractalFX ignores the key; the review pass and the
  person use it to say "keep layer 3, shorten layer 6".

## 3. Build

**Strips.** Draw them with a script, not by hand-editing PNGs, so a take can be regenerated
after feedback. Copy `tools/vfx/gen_dash_slash_strips.py` as the pattern:
- `ramps.steps(name, n)` gives the flat colours; use 3-4 per strip.
- One cell per frame, horizontal strip, every cell the same size (that is what `hframes` slices).
- 4-8 frames per strip. Fewer reads as a pop, more wastes a scale-3 sprite's resolution.
- Dissolves: erode with an ordered 4x4 Bayer threshold, not alpha. Alpha fades are the `fade`
  key's job, on the whole sprite, at the end.
- Draw facing the PARTY's direction (party right, enemies left): a party slash sweeps right to
  left. `handed: true` mirrors phase offsets for an enemy caster but does NOT flip a strip.

Check every strip before you use it:

```bash
python3 tools/vfx/check_strip.py assets/vfx_proto/<strip>.png --cells N --palettes steel,void,spark
```

It fails on a non-dividing width, any semi-transparent pixel, an off-ramp colour, too many
colours, or an empty cell. `--self-test` proves each check can fail.

**Sequence.** `assets/vfx_proto/<id>.json`:

```json
{"id": "proto_x", "take": 1, "label": "...", "handed": true, "impact": 0.22,
 "clip": {"job": "rogue", "anim": "attack", "physical": true},
 "phases": [{"layer": "1 anticipation", "kind": "flash", "origin": "caster", "at": 0.0, ...}, ...]}
```

`clip` tells the renderer which caster and pose to stage; FractalFX ignores it. Phase keys per
kind are in `FractalFX._run` and the function each `match` arm calls; read the function before
using a key, because unknown keys are silently ignored.

`frames` keys: `texture`, `hframes`, `dur` (the cells play across it), `hold`, `fade`, `scale`,
`anchor` (`bottom` default, or `center`), `offset`, `z` (over or under the actors), `alpha`.

## 4. Render and look

```bash
XDG_DATA_HOME=$PWD/tmp/xdg_vfx godot --headless --audio-driver Dummy --import --quit   # once, for new PNGs
tools/fx_clip.sh --seq-file=res://assets/vfx_proto/<id>.json --take=1      # -> tmp/fx/<id>_take1/ + .mp4/.gif
python3 tools/vfx/clipkit.py timeline tmp/fx/<id>_take1 --layers assets/vfx_proto/<id>.json
python3 tools/vfx/clipkit.py sheet tmp/fx/<id>_take1 --every 2
```

`timeline` prints the PEAK frame in battle seconds and draws each layer's start on the plot.
**The peak should sit on (or within one frame of) `impact`.** A peak before impact means the wind-up
outshines the hit; a peak well after means the afterglow does.

Then LOOK at the sheet image. Reading numbers is not looking.

## 5. Hand off to review

Run **review-ability-vfx** on the take. Do not call a take done on your own first look.

## Prompting patterns (for the person directing you)

- **Start loose.** "A quick shadowy dash-slash that ends in a burst." You produce the layer table.
- **Then direct by layer.** "Keep the dash and the burst. Make layer 3's arc land a frame later
  so it's widest on the hit. Leave layer 6 exactly as it is."
- **Name what to keep.** Every revision lists the layers it does NOT touch, and the review
  checks they really did not change (`clipkit.py compare` shows both takes on one clock).
- **One problem per take.** A take that fixes three things cannot say which fix worked.
