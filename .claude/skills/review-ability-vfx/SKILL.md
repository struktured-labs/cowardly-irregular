---
name: review-ability-vfx
description: "Second-pass review of a Cowardly Irregular ability VFX take: watch the rendered clip, find the FIRST moment that feels off, name the layer responsible, make ONE fix, render the new take and compare it against the old on the same clock. Use after compose-ability-vfx, when asked to review, critique, polish or iterate on an effect, or when someone says an effect 'feels off', 'is mushy', 'pops', 'is too long' or 'doesn't hit'."
---

# Review an ability VFX take (cowir)

The review finds the **first** thing that is wrong, not every thing. Later problems are often
caused by the first one (a hit that lands early makes the afterglow look late), so fixing them in
one take hides which change mattered.

## 1. Render the take and its numbers

```bash
tools/fx_clip.sh --seq-file=res://assets/vfx_proto/<id>.json --take=N
python3 tools/vfx/clipkit.py timeline tmp/fx/<id>_takeN --layers assets/vfx_proto/<id>.json --csv tmp/vfx/<id>_takeN.csv
python3 tools/vfx/clipkit.py sheet    tmp/fx/<id>_takeN --every 2
```

Open the sheet and the timeline images and LOOK at them. Then read the numbers.

## 2. Walk the timeline in order and stop at the first failure

Check each item in order. The first one that fails is the finding.

1. **Readable start.** In the first two or three frames after onset, can you tell WHO is acting?
   (Layer 1 should be at the caster.)
2. **Travel reads as one motion.** Afterimages and streaks form one continuous path, with no gap
   frame and no doubled smear over the artist's own drawn smear (`ghost_from` exists for that).
3. **The peak is the hit.** `timeline`'s peak lies within one frame of `impact`. If it doesn't,
   say which layer owns the earlier or later peak. Usually it is a `flash` in layer 1 or a
   strip in layer 6.
4. **The main shape is clear on the impact frame.** On the PEAK cell of the sheet, can you read
   the silhouette (arc, star, flower) without the previous frame?
5. **Impact is ONE moment.** `impact_frame`, `hitstop`, `flash` and `shake` share one `at`.
6. **Pixel integrity.** Strips stay crisp on screen: no blur, no half-pixel shimmer. Run
   `tools/vfx/check_strip.py` on each strip.
7. **The exit doesn't pop.** Activity falls off over several frames, not to zero in one. A cliff
   in the CSV is a pop.
8. **It clears the stage.** Activity returns to near baseline, and nothing lingers over the
   target's next pose. Settle should come within about 0.6 battle seconds of impact for a
   single-target strike.
9. **Its size suits the move.** Compare against a neighbouring sequence (`melee_backstab`,
   `strike_impact`). A basic strike should not out-shine a boss signature.

## 3. Write the finding

Use this format:

```
TAKE N: first off at f<file frame> (+<battle s>): <what you see, in plain words>
LAYER: <N name>   PHASE: <kind @ at>
FIX: <one change, with the key and the new value>
KEEP: <every other layer, by name; they must not move>
```

## 4. Make the fix, render take N+1, compare

```bash
tools/fx_clip.sh --seq-file=res://assets/vfx_proto/<id>.json --take=N+1
python3 tools/vfx/clipkit.py compare tmp/fx/<id>_takeN tmp/fx/<id>_takeN+1 --every 2
```

`compare` puts the two takes in rows aligned on onset, so the same column is the same battle time.
Confirm two things:
- **The finding is fixed**, at the frame you named.
- **The KEEP layers did not move.** Every frame before the fixed layer's window matches between
  the two rows. A difference there means the fix leaked into another layer.

Bump `"take"` in the sequence file, and keep both clips' sheets for the person: they judge a
before and after far faster than a description.

## 5. Stop when the first failure is taste, not defect

When every item in step 2 passes, the remaining calls ("more gold", "bigger flower") belong to
the person directing the effect. Hand over the sheets and the layer table, and ask by layer.
