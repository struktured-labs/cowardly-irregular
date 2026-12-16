# AI-authored ability VFX: prototype skill set

**PROTOTYPE ONLY** (branch `proto/ai-vfx-skillset`, never folded). This prototype tests whether
an agent can compose a cowir battle effect from **layered passes** and review it to a better second
take. It is modelled on the public description of the "After the Wind" developer's Compose/Review
VFX skills. The paid pack itself was never seen. Everything here is written against cowir's own
FractalFX path.

## Pieces

| piece | what it does |
|---|---|
| `.claude/skills/compose-ability-vfx/SKILL.md` | look at the game, plan six layers with the person, build strips + sequence, render, hand to review |
| `.claude/skills/review-ability-vfx/SKILL.md` | find the FIRST off moment, name its layer, one fix per take, compare takes on one clock |
| `tools/vfx/ramps.py` | reads `FractalFX.PALETTES` (17 ramps) as flat pixel steps; strips and the checker share it |
| `tools/vfx/check_strip.py` | proves a strip is cowir pixel art: whole cells, binary alpha, on-ramp colours, few colours, no empty cell (`--self-test` reds each check on its own plant) |
| `tools/vfx/clipkit.py` | `sheet` (contact sheet, onset→settle, PEAK marked), `compare` (two takes aligned on onset), `timeline` (activity over battle seconds + layer starts + the peak frame) |
| `tools/vfx/gen_dash_slash_strips.py` | draws the example's three strips from the ramps (re-runnable after feedback) |
| `tools/fx_clip.gd/.sh` | gain `--seq-file=` (a prototype's own JSON), `--take=N`, and a sequence's `clip{job,anim,physical}` |
| `assets/vfx_proto/` | the example sequence and strips, outside `data/` (consumer guards) and `assets/sprites/` (artist ledger) |
| `test/unit/test_proto_dash_slash_plays.gd` | kinds derived from `FractalFX._run`, six tagged layers, whole-cell strips, one impact moment, plays headless |

## How the effect fits FractalFX

`proto_dash_slash` is an ordinary sequence: phases with `at` in battle seconds, played by
`FractalFX.play`. The only addition is a `"layer"` tag on each phase. FractalFX ignores it, while the
skills and `clipkit timeline` use it. The three drawn layers use the existing `frames` kind, a horizontal
strip at an integer scale, nearest-filtered. The light, motion and impact layers use the existing kinds
(`flash`, `ring`, `lunge` afterimages, `streak`, `slash`, `emit`, `impact_frame`, `hitstop`, `shake`,
`knockback`, `puff`). No engine code changed.

Promoting it would mean moving the entry into `data/vfx_sequences.json`, moving the strips to a
registered effects path, and naming the sequence from an ability's `vfx.sequence` (Backstab, for
example). That step is a design call and was not taken.

Known limit: `handed: true` mirrors offsets for an enemy caster but does not flip a `frames` strip,
so an enemy using this slash would sweep the party's way. A `flip_with_hand` key on `_frames`
would fix it.

## Layers (take history and frame sheets in `RESULTS.md`, `results/`)

| # | layer | phases |
|---|---|---|
| 1 | anticipation | caster `flash` + `void` `ring` |
| 2 | dash | `lunge` with violet afterimages, `void` `streak`, dust `puff` |
| 3 | slash | `dash_slash_arc` strip (6 cells, steel core / void rim) over a `steel` `slash` |
| 4 | sparks | `spark` `emit`, 120° cone away from the caster |
| 5 | impact | `dash_slash_burst` strip, `impact_frame`, `hitstop`, `flash`, `shake`, all at 0.22; `knockback` |
| 6 | afterglow | `dash_slash_fade` strip (Bayer-dithered erosion, drifts up), `void` `puff` |

## Reproduce

```bash
python3 tools/vfx/gen_dash_slash_strips.py
for s in arc:6 burst:4 fade:5; do python3 tools/vfx/check_strip.py assets/vfx_proto/dash_slash_${s%:*}.png --cells ${s#*:}; done
XDG_DATA_HOME=$PWD/tmp/xdg_vfx godot --headless --audio-driver Dummy --import --quit
tools/fx_clip.sh --seq-file=res://assets/vfx_proto/proto_dash_slash.json --take=1
python3 tools/vfx/clipkit.py timeline tmp/fx/proto_dash_slash_take1 --layers assets/vfx_proto/proto_dash_slash.json
python3 tools/vfx/clipkit.py sheet tmp/fx/proto_dash_slash_take1 --every 2
```
