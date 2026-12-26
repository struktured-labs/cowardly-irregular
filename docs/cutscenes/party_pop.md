# Party pop: an in-place aside

A **party pop** is a short moment that plays right where the party stands: the party expands into puppets
(the same machinery as the village's staged scenes), the speaker steps out and talks, a second member may answer,
then everyone steps back and collapses into the player. **No scene change, no backdrop, no camera move, no letterbox,
the music keeps playing.** Always skippable. Built from `presentation:"staged"` (CutsceneDirector), made lightweight.

Code: `src/cutscene/PartyPop.gd` (contract, validation, registry, firing), `CutsceneDirector._step_party_pop`,
`src/cutscene/PartyPopWatcher.gd` (region/tile polling). Tests: `test/unit/test_party_pop.gd`.
Live examples: `event_chat_first_dungeon_loot` (first chest), `event_chat_cave_stair_trope` (stair puzzle).

## 1. The scene file (`data/cutscenes/<id>.json`)

```json
{
  "id": "party_pop_w1_example",
  "world": 1,
  "trigger": "party_pop_w1_example",
  "presentation": "pop",
  "steps": [
    { "type": "party_pop",
      "speaker": "rogue",
      "speaker_fallback": "cleric",
      "fallback": "skip",
      "lines": [
        { "speaker": "Rogue",   "theme": "rogue",   "portrait": "rogue",   "story_key": "party_pop_w1_example.rogue_1", "text": "..." },
        { "speaker": "Fighter", "theme": "fighter", "portrait": "fighter", "story_key": "party_pop_w1_example.fighter_1", "text": "...", "skip_if_absent": true }
      ] },
    { "type": "set_flag", "flag": "party_pop_w1_example", "value": true }
  ]
}
```

Scene level: `presentation` **must be `"pop"`**. Do **not** set `background`, `keep_music`, letterbox, fades, camera or
battle steps. A pop scene may contain only `party_pop`, `set_flag`, `play_sfx`, `wait`, `give_item`, `grant_item`,
`update_item` (`PartyPop.validate_scene` and a test enforce it).

### `party_pop` step fields

| Field | Req | Meaning |
|---|---|---|
| `type` | yes | `"party_pop"` |
| `lines` | yes | Non-empty array. Same line objects as a `dialogue` step: `speaker` (required), `text` (required), `theme`, `portrait`, `story_key`. Text is never altered. |
| `speaker` | no | The opener, a party job id (`fighter cleric mage rogue bard`) or its display name. Defaults to `lines[0].speaker`. Must resolve to a party member. |
| `speaker_fallback` | no | Party job id that says the opener's lines (relabelled with its own name/portrait) when the opener is not on stage. |
| `fallback` | no | `"skip"` (default) or `"box"`. What happens when the opener is absent and no `speaker_fallback` covers it: `skip` drops the whole pop; `box` plays the lines in the plain dialogue panel with nobody stepping out. |
| `party` | no | Array of job ids to use as puppets. Default: the live party (falls back to all five if none can be read). |
| `expand_sec` `collapse_sec` `step_out_px` `spacing_px` | no | Timing and layout. Defaults 0.35, 0.3, 24, 22. Ranges are validated. |

Per line: `skip_if_absent: true` drops that line when its own speaker is benched (a reply that only makes sense from that member).
`voice_clip_id` is informational: voice is found by **speaker + exact text** in `data/sfx_manifest.json` (see Voice).

Every member whose speaker label appears in `lines` and is on stage steps out (the opener first); the others stay in formation.

`spacing_px` and `step_out_px` are what the scene asks for, not a promise: `PartyPopGround` asks the live map first. Nobody
stands in a wall, on a stair, chest, sign, crystal, person or trap, or anywhere the hero could not walk straight to. In a
corridor the party queues along it, and a speaker with no floor in front talks from its place.

### Once only
The scene ends with `{"type":"set_flag","flag":"<id>"}`. The director stores it as **`cutscene_flag_<id>`**
(it adds the `cutscene_flag_` prefix itself; do not write the prefix in the step). Registry rows read the same flag
(see below), so use the row `id` as the flag name: id `party_pop_w1_remedies_counter` -> `cutscene_flag_party_pop_w1_remedies_counter`.
A **skipped** pop still sets its flag (skip commits `set_flag` steps), so the moment is never owed again.

### Skip
Tap **cancel** (B / Esc) at any moment: the pop ends at once, puppets are removed, the player reappears, input is
released, nothing dips to black. Confirm advances lines (hold to fast-forward), as in every scene. Skipping mid-expand,
mid-dialogue or mid-collapse all land in the same restored state. A phase that does not finish in 3 s is snapped, so a
stuck tween cannot hold the player.

### Absent speaker
Resolved against the live party (`GameLoop.party`):
1. opener on stage: normal pop;
2. opener benched, `speaker_fallback` on stage: the fallback steps out and says the opener's lines;
3. otherwise `fallback`: `"skip"` (default) drops the pop (the flag is still set so it is not owed), `"box"` shows the lines plain.
A `skip_if_absent` line is dropped whenever its speaker is benched. The party-chat gallery replays a pop as plain dialogue.

### Voice
The dialogue panel looks up a recorded clip by `speaker` and `text` (`SoundManager.voiced_line_clip`). If a clip exists
in `data/sfx_manifest.json` and Voiced Dialogue is on, the line is voiced while its puppet is out; otherwise it is silent text.
To record: `tools/render_dialogue_voice.py --apply data/cutscenes/<id>.json` (the Fighter's lines are skipped there, ElevenLabs).
No new field is needed; keep line text exact once recorded or the clip stops matching.

## 2. Triggers: `data/party_pops.json`

```json
{ "pops": [
  { "id": "party_pop_w1_cave_chain_mail",
    "cutscene": "party_pop_w1_cave_chain_mail",
    "trigger": { "type": "chest_open", "chest": "cave_f2", "map": "whispering_cave" },
    "delay": 2.2,
    "once": true,
    "once_flag": "party_pop_w1_cave_chain_mail",
    "requires_flags": ["cutscene_flag_rat_king_defeated"] }
] }
```

Row fields: `id`, `cutscene` (scene id, required); `trigger` (required); `delay` seconds 0..10 (use ~2.2 on a chest so
"Found X!" lands first); `once` (default true); `once_flag` (unprefixed, default = `id`; the scene must `set_flag` it,
a test checks); `requires_flags` (full keys, e.g. `cutscene_flag_...`, all must be true).

| `trigger.type` | Fields | Fires when | Wired by |
|---|---|---|---|
| `chest_open` | `chest` (TreasureChest `chest_id`), `map?` | that chest is opened | `TreasureChest._open_chest` |
| `map_enter` | `map` | an exploration map finishes building (no story cutscene took the moment) | `GameLoop._start_exploration` |
| `post_battle` | `enemy?` (any id in the won fight; omit = any win), `map?` | back in exploration after a **victory** | `GameLoop._on_battle_ended` + `_start_exploration` |
| `region` | `map`, `rect [x,y,w,h]` (px) | player stands in the rect | `PartyPopWatcher` (added only to maps with such a row) |
| `tile` | `map`, `cell [col,row]`, `tile_size?` (32) | player stands on that tile | `PartyPopWatcher` |
| `interact` | `target`, `map?` | a call site runs `PartyPop.notify("interact", {"map": id, "target": "<target>"})` | **no call site wired yet**: each interactable (shop, NPC, crystal, inn rest, lever) adds that one line after its own interaction closes |

`once_flag` makes first-win-only rows (`post_battle`) work: after the first fire the flag silences the row.
Never fires while another cutscene plays (a refused fire is retried at the next trigger, not lost).
`PartyPop.validate_row` and a test validate every shipped row (scene exists, once flag set by the scene, trigger fields).

## 3. Rules for authors
- Party speakers only; no NPC enters, no backdrop, no new map.
- Do not touch `story_key` text after approval; keep line text identical to what was ruled.
- Review items go on the review board (https://struktured-labs.github.io/cowir-review/), not in chat.
