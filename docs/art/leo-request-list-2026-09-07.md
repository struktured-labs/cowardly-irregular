# Art Requests for Leo — 2026-09-07

Prioritized top-down: #1 is the stuff only you can do well. Everything further
down either has an AI placeholder already in the game or gets one this week —
your versions replace those whenever they land, at your pace. Same drop flow as
always: `.aseprite` into the usual Drive folders, tags on the animations, we
ingest by tag.

## Authoring notes (small, saves us both rework)

- **128×128 frames**, tags name the animations (your `Idle` / `Weak` / `Dead` /
  `ATK` convention is exactly what the pipeline reads — keep naming them
  whatever feels right, we map by tag).
- **Monsters face RIGHT, party characters face LEFT.** Your goblin faces right;
  the rat came in facing left and we mirrored it on ingest — fine either way,
  but as-drawn saves a step.
- Hide or delete backdrop layers before saving (the rogue drop had "Layer 1"
  visible — the exporter now catches it, but it cost a pass).
- The `Weak` / `Dead` split you did for the five heroes is now fully wired
  in-game: Weak plays below 25% HP, Dead is the collapse. It looks great.

## 1. Monster HIT and DEATH frames — highest value, AI cannot do these

AI generation fails on reaction poses every single time (bodies come back
rotated/sprawled). Right now these monsters visibly **neither flinch nor fall**
— they reuse an idle or wind-up frame:

- **Rat** (your 2026-08-20 drop): a hit reaction + a death
- **Goblin**: a hit reaction + a death
- Any other monster you own (bat, slime, spider, skeleton…) that you'd like to
  give real reactions — same two poses each, 1-3 frames apiece is plenty

For Mordaine specifically: story canon is she **dissolves** ("the way a thought
dissolves") rather than falls — if you'd rather sketch 2-3 dissolve keyframes
than a collapse, that's the better ask.

## 2. Cartographer Wraith — new boss, currently a generic specter

New optional W1 dungeon (The Backwards Warren, a map-logic maze) has a boss
called the **Cartographer Wraith** — a ghost that redraws the map around you.
Concept space: spectral surveyor, unrolled charts, compass/quill motifs.
Idle + attack tags minimum; Weak/Dead welcome. We're generating a placeholder
in the meantime, so no rush — but this one deserves your hand.

## 3. Three broken boss frames — repair, not redraw

These sheets are yours-adjacent in style but specific frames are corrupt
(multi-subject/garbled). Generation attempts made them worse, so they're a
surgical fix only you can do:

- `meta_knight` — frames 0, 3, 4
- `masterite_tempo_futuristic` — frame 4
- `masterite_arbiter_futuristic` — frame 6

We can put the current PNGs wherever convenient if you want to patch over them.

## 4. Remaining hero animations (the five starters)

You've delivered Idle / Weak / Dead / attack sets for all five. Still AI-filled
and worth replacing eventually, roughly in play-visibility order:

- **hit** (flinch) — most visible in battle after the ones you've done
- **victory** — end-of-battle pose, every fight
- **walk**, **defend**, **item** — lower priority

## 5. The nine advanced/meta job characters — fully AI today

Guardian, Ninja, Summoner, Speculator, Scriptweaver, Time Mage, Necromancer,
Bossbinder, Skiptrotter. Zero artist art on any of them. Even just an Idle +
ATK per character (your usual base-sprite format) would move them from "AI
mannequin" to "yours" — the rest can be gap-filled. Meta jobs also unlock
portraits downstream, so these ripple further than most sheets.

## 6. Village/tile props — 10 pieces

The medieval village tile seam takes named regions; these are wanted as small
tiles (32 or 64px): TREE, LAMP_POST, BARREL, CRATE, STALL, FENCE, WELL, BANNER,
CART, PLANTER. Whenever, no urgency.

## 7. Overworld walk cycles — optional, AI is passable here

Roaming monsters and NPCs walk the overworld at 32px. We derive/generate these
(they're tiny), so only grab any you personally care about — e.g. the slime or
goblin waddling. Format: 128×128 sheet, 4×4 grid, rows = down/left/right/up.

## 8. Level-up celebration, one per hero (added 2026-11-29)

struktured, after a win: the level-up moment "should celebrate somehow". Today the
victory screen's EXP gauge runs to full, plays the level-up jingle, and the hero does
a code-driven hop + gold flash and replays their **victory** pose. That is a
stand-in; the real thing is yours:

- **A short `Level Up` tag per starter** (Fighter, Cleric, Rogue, Mage, Bard): a
  2-6 frame burst of joy distinct from Victory (a jump, a fist-pump, a power-up
  glow pose, whatever reads as "I just got stronger"). It plays once, then the game
  settles back into the last Victory frame, so it can start and end anywhere.
- Fighter's 2026-11-23 drop already has a `Celebration` tag (frames 4-14); it is
  wired as his Victory today. If that was meant as this pose, say so and we will
  map it here instead.
- Same 128×128 / facing-left / tag-named format. The battle code already plays a
  hero's `level_up` animation when their sheet has one, so ingesting the tag is the
  only step on our side.
- No AI stand-in frames have been made for this (no generation was run), so there
  is nothing of ours to match or replace — draw it however you like.

## 9. Party overworld walk — the Fighter/knight first (added 2026-11-29)

struktured on the knight's field walk: "its proportions annoy me ... lack of movement of its whole
body (rn its just legs), looks too thin, generally crude, needs my style and effects and love. all
the heroes of course but start with him." A stand-in re-rig of the current sheet is in game now
(sturdier proportions, body bob, arm/sword swing — `tools/rework_knight_field_walk.py`), but it is
built from the AI sheet's pixels, not drawn. Wanted from you: the **Fighter's overworld/dungeon
walk** in your battle-sprite style — 48×48 cells, 4×4 grid, rows = down/left/right/up, 4-frame
walk with whole-body motion (bob, arm swing, armor/hair follow-through), feet on the bottom row;
an idle breathing loop is a bonus. Then the other four heroes in the same format.

## 10. Castle Harmonia skyline — stand-in today

The distant castle the party sees from Harmonia after the first cave
(`assets/sprites/vista/castle_harmonia_vista.png`, 300×200 at 1:1, transparent,
plus a white window mask for night glow). Today it is a STAND-IN: a gpt-image-2 pass
quantized to the village palette (tools/gen_castle_vista_gptimage.py), with a
hand-pixel procedural fallback (`castle_harmonia_vista_hand.png`,
tools/gen_castle_vista.py), both added 2026-11-30 after Carmelo called the old
one "a joke". Your own castle at the same size would replace it outright.
The green triangle trees that sat between that castle and the village wall are also a
STAND-IN today (`assets/sprites/vista/castle_harmonia_tree_0.png`–`_4.png`, five evergreens
at 16–22×24–40, gpt-image-2 via tools/gen_castle_treeline.py, added 2026-12-05). Your own
distant treeline at the same scale would replace them.


## 11. Inn night — painted plates are STAND-IN (added 2026-11-30)

struktured on the inn rest scene: "its the right idea but gpt2image needs a pass on it". The night
is now three painted plates (`assets/inn_night/inn_night_sky.png`, `inn_night_sky_dark.png`,
`inn_dawn_sky.png`, 640×360, one palette) made with gpt-image-2 by `tools/gen_inn_night_plates.py` —
**STAND-IN, not your art.** If you ever want it: the Sleepy Slime Inn and its street under a starry
night (bottom quarter buildings, open sky above, one dormer window lit), the same view with that
window dark, and the same view at dawn — same framing in all three, no moon (the game draws it).
Also STAND-IN (2026-11-30, struktured t339u): the optional party-in-beds shot that opens the night,
`assets/inn_night/inn_beds_room.png` (guest room, five empty beds, gpt-image-2 via
`tools/gen_inn_beds_plate.py`). The heroes in it are YOUR sprites — heads cut from each job's idle frame 0
and tucked under the quilt in code, never repainted. A drawn version would be the room plus sleeping heads
(eyes closed) for the five starters. Off with one line: `InnRestSequence.SHOW_PARTY_BEDS`.

---
*Anything here can be reordered by whatever you're excited to draw — priority
is our read of impact, not a schedule. — Carmelo & the sprite pipeline*
