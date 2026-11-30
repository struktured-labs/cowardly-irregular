# Hero voice-line manifest

**Owner: cowir-story.** This directory is the source of truth for optional hero story-line voicing. cowir-music renders from these keys; cowir-main plays them with the existing `SoundManager.voiced_line_clip(speaker, text)` lookup (same contract as boss lines). Do not invent a parallel id scheme.

Rendering stays on hold until Carmelo confirms scope.

## Files

- `hero_lines_manifest.json` — source of truth (keys, freeze hashes, sources, delivery notes).
- `hero_lines_manifest.csv` — the same rows flattened for a recording/render sheet.
- `tools/check_hero_voice_manifest.py` — verifies `frozen_text_sha1` against current cutscene text; reports stale, missing, and unmanifested lines. It does **not** renumber.

World 1 only in this first revision. Later worlds are appended, never inserted.

## Numbering

Keys are `hero_line_<job>_<nnnn>` (zero-padded, per job). Assigned once, in stable order: `world`, `source_file`, `step_path`.

- **Append-only.** New lines get the next unused number for that job. Never reuse a key. Never renumber existing keys.
- **Retired** keys stay in the file with `"status": "retired"`.
- One key per unique `(authored speaker tag, exact text)`. If the same line is used in two places, there is one key and `additional_sources` lists the rest. If one occurrence is later edited, that occurrence gets a **new** key; the old key remains for any unedited occurrence.
- cowir-story owns the numbering. Music does not assign keys.

`step_path` is a stable pointer into the cutscene JSON, including branch cases, for example `steps[9].cases.fighter[1].lines[0]`.

## Text freeze

Each row has `frozen_text_sha1`: SHA-1 of the UTF-8 bytes of the exact `text` field as authored (no trimming, no normalization).

Process when story text changes:

1. Edit the cutscene JSON as usual (this manifest does not license drive-by rewrites).
2. Run `python3 tools/check_hero_voice_manifest.py`. A manifested line whose text no longer hashes to `frozen_text_sha1` is reported **stale**.
3. cowir-story updates that row: new `text`, new `spoken` if needed, new `frozen_text_sha1`, and sets a re-render flag in the delivery note or a `"needs_rerender": true` field. **The key does not change** unless the line split from a shared entry (see above).
4. cowir-music re-renders only stale / new keys and refreshes the `sfx_manifest` `source_sha` (which already hashes `line` text).

Speaker-tag edits also break runtime lookup (`voiced_line_clip` matches authored speaker + on-screen text). Treat a speaker change as a stale clip even if the hash of `text` alone is unchanged; the check script flags speaker drift too.

`spoken` is the TTS/recording form (emphasis asterisks stripped). Lookup and freeze always use exact `text`.

## Phases (W1)

| Phase | What | Occurrence count | Unique keys (active) |
|---|---|---:|---:|
| `1` | Forced W1 main path (prologue, ch.1–4, Rat King, Warden, Mordaine, dragon intros, orrery, epilogue, transition, main-path spotlights, etc.) | 149 including 4 retired `...` lines; **145 active occurrences** | 144 (Rogue's "It was never really that heavy." is shared by two lead-job cases) |
| `1b` | The 11 W1 event chats | 83 (82 unique; Rogue's "Yes." is used twice in `event_chat_first_group_attack`) | 82 |
| `hold` | Skipped W1 ch.5 / 5_forest / 7 / 8 / 9 and the forest/capital beats that ride with them (including `world1_spotlight_bard_ch7`) | 60 | 60 |
| retired | Ellipsis-only `...` (leave unvoiced) | 4 occurrences, 3 keys | — |

cowir-music's **205** is reproducible: every W1 hero line outside event chats, minus the four `...` lines. That 205 is **145 Phase 1 active + 60 hold**, not a different extract of Phase 1.

There are no LLM-generated lines in this manifest. Authored `lead_job` (31) and `playstyle` (12) branch takes are included; each play is mutually exclusive, but every take still needs a clip if that branch can fire.

## Rogue gender (open question for Carmelo)

The Rogue has no gendered pronouns in tests or direction. Manifest `voice_gender` is **`unspecified`**. The existing free-engine ref (`voice_refs/rogue.wav`, LibriTTS-R 8224, `voice_gender: ambiguous` in `sfx_manifest`) should not be recast as a distinctly male or female performance unless Carmelo rules otherwise. In-script "he"/"she" in Rogue lines refer to other characters (the king, etc.).

## What to render, once scope is confirmed

Until Carmelo confirms, render nothing.

Recommended first render if he confirms the story-lane scope: **Phase 1 active only (144 keys / 145 occurrences)**. Add Phase 1b (82 keys / 83 occurrences) if event chats are in scope. Do not render `hold` or `retired` unless he says to include the skipped-path chapters.
