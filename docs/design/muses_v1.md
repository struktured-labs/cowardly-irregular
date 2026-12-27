# Muses v1: design and plan (DRAFT)

> **2026-12-23, struktured:** the song playing decides which Muse answers the Bard, not the spell. The "Petitioned by"
> column and every one-spell-one-Muse line below are history. Live rules: `docs/music_mechanics.md`.

> **2026-12-09:** merged into lane/music-mechanics and unified with the music cameo. The live rules, including all four petition Muses live and the switch following the music kill switch, are in `docs/music_mechanics.md` (section Merge with lane/main-muses). This file is the original v1 design record.

Status: **DRAFT for struktured's approval.** Nothing here is on main. Every number is **PROVISIONAL**.
The names and lore are cowir-story's proposal on issue #502 (2026-12-05); canon changes stay in their lane.

## What a Muse is

A Muse is a small, vain god of accompaniment. Each one has a personality, and that personality decides
the status it causes, how it looks and the instrument it plays. Muses are not elemental. Only the Bard
has pull with them. Every other job does its work without knowing they exist.

## v1 roster (proposal: 4 of story's 8)

Each Muse maps to a status the game **already applies**, so v1 adds **no new status**.

| Muse | Personality | Status | Look (placeholder art only) | Instrument | Petitioned by |
|---|---|---|---|---|---|
| **Dolce** | drowsy host, guilt-trips you into seconds | `regen` on the party | moon-bun in a nightcap | celesta / music box | Lullaby |
| **Brava** | pompous diva | `attack_up` on the party | plumed bird in a ruff | brass fanfare | Battle Hymn |
| **Glissy** | prankster | `blind` on enemies | ribbon-eel with a monocle | flute (first drafted as a slide whistle) | Riff |
| **Basso** | grudge-holding toad | `defense_down` on enemies | waistcoated mossy toad | tuba | Discord |

Why these four: each has an existing status and a Bard song that already reads as its petition (mapping per cowir-story's
lore doc, `lane/story-muses-lore` @ babb582cd: Lullaby=Dolce, Battle Hymn=Brava, Discord=Basso, Riff=Glissy).
cowir-story picked the same four.
cowir-music reports Dolce is the best covered by tracks we already have. Glissy and Basso need new audio.
Stacc, Rubato, Tutti and Caesura wait for v2. Caesura's "free pause" and Tutti's charm need new mechanics.

## How the Bard interacts

- **A song is a petition.** When a player-side Bard casts a song, the song's Muse may answer it after the
  song lands. The answer chance is 25% (PROVISIONAL), rolled once per cast.
- **"Other jobs don't need to know" in code:** an answer is a battle event (`BattleManager.muse_answered`),
  not a job ability. Nothing is added to any job's kit, menu or autobattle verbs. A Fighter singing Lullaby
  (through a corrupted cast, for example) gets no Muse.
- **Favor / patronage (v2, not built):** a per-run favor counter per Muse that raises the answer chance.
  It would live in `GameState` as `muse_favor_<id>`.
- **Weather (v2, not built):** with no Bard in the party, a Muse may still turn up on its own, and might
  help or heckle. Whether it can hurt the party is decision D2 below.

## Hooks

| Where | v1 (this branch) | Later |
|---|---|---|
| `data/muses.json` | the roster: status, duration, chance, instrument, petitions, `live` flag | favor, weather odds, track ids |
| `src/battle/MuseSystem.gd` | `enabled` flag (OFF), `answer()`, `apply()` | favor, weather, speed rule |
| `BattleManager._execute_ability_resolve` | after a `song` resolves, `_muse_answer()` | — |
| `BattleManager.muse_answered(muse_id, targets)` | emitted on an answer | cowir-cutscenes stages the cameo here |
| `jobs.json` / `abilities.json` | **untouched** | troubadour / cantor `future_targets` may fold in (decision D6) |
| `data/music_manifest.json` | untouched | cowir-music's optional `"muse": {id, instrument, source, standout:[{t,dur}]}` per track; a Muse's call is a `muse_call_<id>` stinger entry, reusing the existing stinger playback path |
| `SoundManager` | untouched | play `muse_call_<id>` on an answer |
| Settings | none (flag is code-only) | a "Muses" toggle once approved |

## First vertical slice (on this branch)

- **Dolce answers Lullaby.** When a player Bard's Lullaby resolves and the 25% roll hits, every living
  party member gains `regen` for 2 turns (the existing 5% max HP per turn tick). The battle log says
  "♪ Dolce answers the petition." and `muse_answered` fires.
- Brava, Glissy and Basso are in the data with `live: false`, so they do nothing.
- **Behind `MuseSystem.enabled`, OFF by default.** Nothing sets it outside tests, so players see no change.
- Tests (`test_a_muse_answers_the_bards_petition.gd`): OFF does nothing even on a sure roll, ON + Bard
  gives the party regen and not the enemy, a non-Bard gets nothing, a missed roll gets nothing, and every
  roster status and petition resolves to something that already exists.
- No art, no sound, no cameo yet. Those belong to the sprites, music and cutscenes lanes, after approval.

## Lore constraints the mechanics must keep (from cowir-story)

- A Muse never has HP, a target, a turn or damage of its own. It acts only through mood and status.
- Only the Bard can call one. Nothing is built on the Summoner system.
- A cameo's instrument must match the track. With no instrument tag, show no cameo.
- No boss or the Calibrant commands or defeats a Muse in v1.
- W1/W2 text never says soundtrack, track, BGM, loop or cue.
- A Muse leaves only by choice, never because it was hit.

cowir-story's recommended answers to D2-D7 are in their lore doc and DM (31242).

## Lane split

- Lore, names, canon, the lore doc: **cowir-story**
- Cameo staging and animation: **cowir-cutscenes** (listens to `muse_answered`)
- Placeholder Muse sprites: **cowir-sprites**
- Instrument and track tags, the Muse call phrases: **cowir-music**
- Engine, data and hooks: **cowir-main**

## Decisions for struktured

- **D1.** First live Muse: **Dolce** (Lullaby → party Regen; cowir-music says it has the best existing audio) or
  **Brava** (Battle Hymn → Attack Up; cowir-story's pick, and story has already written her lines)? (Dolce / Brava)
- **D2.** Can a Muse ever hurt the party (heckle as "weather"), or only help? (help only / can hurt)
- **D3.** Without a Bard, do Muses show up at all? (never / rarely as weather)
- **D4.** Autobattle and high speed: story proposes "Muses perform for an audience; at high speed they sit
  out". (A: sit out above some speed / B: always on / C: off under autobattle)
- **D5.** Roster: start with these 4, or a different set? Same cast every world, or re-costumed per world?
- **D6.** Do the Bard's future jobs (troubadour, cantor) fold into the Muse design, or stay separate?
- **D7.** Should your Suno standout moments be tagged as Muse solos (cowir-music tags them)? (yes / no)
- **D8.** Answer chance 25% per song: fine to start, or tune? (PROVISIONAL either way)
