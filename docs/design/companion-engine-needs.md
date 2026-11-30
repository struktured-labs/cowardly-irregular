# Companion Engine Needs: Cinderhorn / Grut (2)

**For:** cowir-main (engine side). **From:** cowir-story, lane/story-companion, 2026-11-30.
**Canon:** [`docs/character-profiles/cinderhorn.md`](../character-profiles/cinderhorn.md) and the story bible's "The Companion" section.
**Legend:** **EXISTS** means the code is cited as it is on origin/main at v3.33.858. **NEW** means it does not exist yet. Names marked NEW are proposals, and cowir-main owns the final names.

---

## 0. Summary

One small guest creature walks behind the party, speaks in scenes and party chats, scouts spawns and drops, and fights as a permanently autobattle-locked ally driven only by player-written rules. At a W4 story flag those rules are snapshotted into the save and drive a boss built on the same entity. In W5 he rejoins with `faction: "unspecified"`. Four story flags carry the arc.

---

## 1. Field follower sprite

**Sprite format (EXISTS, reuse):** overworld monster sheets in `data/sprite_manifest.json` → `overworld_monster_sheets`. The goblin entry is `res://assets/sprites/monsters/overworld/goblin.png`: 128x128, `frame_width` 32, `frame_height` 32, 4 rows (`walk_down` 0, `walk_left` 1, `walk_right` 2, `walk_up` 3), 4 frames per row, fps 6. That is the same row order as `OverworldPlayer._try_load_overworld_sheet()` (`src/exploration/OverworldPlayer.gd`, "Row order: down, left, right, up"). `HybridSpriteLoader` already loads `overworld_monster_sheets` (`src/battle/sprites/HybridSpriteLoader.gd:102`) and `RoamingMonster.gd` renders them.

**NEW art:**
- `overworld_monster_sheets.grut_2` → `assets/sprites/monsters/overworld/grut_2.png`. 128x128, 32x32 cells, same 4x4 layout. The figure is about 20x22 px, bottom-aligned to the party's foot line.
- **Two-rate animation baked into the sheet:** the goblin body repeats frames A,B,A,B across the 4 walk frames (the version 0.3 "two frames" canon), while the head and wings use 4 distinct frames. No engine work is needed for this.
- **Body source:** `assets/sprites/monsters/overworld/goblin.png` (the walk cycle) and `assets/sprites/monsters/goblin.pre_artist.png` (an older look, fitting the "v0.3" read). **Head and wing source:** `assets/sprites/monsters/fire_dragon.png` (Pyrroth's palette).
- **Seam palette:** keep the goblin and fire_dragon ramps separate and never blend them. Add a 1 px seam with 3 or 4 staple pixels in one neutral off color. Per world variants should get louder (the W1 to W6 list in the profile, §3). The W5 variant adds a magenta (#FF00FF) seam outline frame.
- **Per-world variants:** jobs already resolve `overworld_<suffix>.png` through `HybridSpriteLoader.job_asset_path(..., current_world_suffix())`. **NEW (verify):** the same suffix lookup for an `overworld_monster_sheets` key (`grut_2_<suffix>.png`). Fall back to the base sheet.
- **Battle sheets (NEW):** `monster_sheets.grut_2` in the goblin layout (128x128 cells, horizontal strip, idle/attack/hit/dead; see the goblin entry). `monster_sheets.grut_2_recalibrated` (the boss) in the fire_dragon layout (256x256 cells, idle 0 to 1, attack 2 to 3, hit 4 to 5, dead 6 to 7), with goblin legs under the full dragon rig.
- `data/artist_sprite_ledger.json` will need hashes when the art lands.

**Follower behavior (NEW, no follower system exists today):**
- `src/exploration/CompanionFollower.gd` (NEW). It keeps a breadcrumb queue of the player's last tile positions (`OverworldPlayer.STEP_DISTANCE` = 32), trails 1 tile behind, faces along its own step delta, has no collision, snaps to the player on map change, and hides during cutscenes unless the scene uses it as an actor.
- **Hook points:** wherever `GameLoop` instances the exploration scene for a map (`GameLoop.gd` ~5000, the `_create_*_scene` / `_create_dragon_cave_from_script` switch) and in village or interior scenes that spawn `OverworldPlayer`. Spawn only when `companion_with_party` is true (§6).
- Should use the cell-size declaration discipline already in `OverworldPlayer` (refuse a sheet that is not an exact grid).

---

## 2. Dialogue and hint hooks

**Story cutscenes (EXISTS pattern):** JSON in `data/cutscenes/`, gated in `GameLoop._get_pending_story_cutscene()`, completion flag registered in `GameLoop._CUTSCENE_COMPLETION_FLAGS` (`_set_cutscene_flag_and_mirror`). New files (NEW):

| File | Gate (proposed) | Completion flag |
|---|---|---|
| `world1_companion_join.json` | `cutscene_flag_world1_rat_king_defeat_complete` and not join flag; `_current_map_id` in `fire_dragon_cave`, `ice_dragon_cave`, `lightning_dragon_cave`, `shadow_dragon_cave`; fallback `castle_harmonia` floor 1 if all four `*_dragon_defeated` | `cutscene_flag_world1_companion_join_complete` |
| `world4_companion_flip.json` | `cutscene_flag_world4_chapter4_complete` and join flag and not flip flag. Must sit ABOVE the `world4_chapter5` gate, and `world4_chapter5` must also wait on `grut_2_recalibrated_defeated` when the join flag is set | `cutscene_flag_world4_companion_flip_complete` |
| `world5_companion_rejoin.json` | `cutscene_flag_world5_chapter2_complete` and flip flag and not rejoin flag; `futuristic_overworld` | `cutscene_flag_world5_companion_rejoin_complete` |

- Keep the demo boundary intact: the join gate is after `world1_rat_king_defeat`, and the demo short circuit returns `""` first.
- W1 does not use `world1_chapter2` (auto-completed via `_set_cutscene_flag_and_mirror("cutscene_flag_chapter2_complete")`) or chapters 5, 7, 8, 9 (auto-skipped in the chapter4 sweep, `GameLoop.gd` ~2617 to 2660).

**Presence lines inside existing scenes (EXISTS):** `CutsceneDirector._step_branch` supports `{"type":"branch","flag":"<flag>","if_true":[...],"if_false":[...]}` and reads every namespace through `GameState.is_story_flag_set`. Companion lines in existing scenes (the W3 drafting room sketch in `world3_chapter3.json`, the `world<N>_guidance_*` chats, the W6 No One aside) are branches on `companion_with_party`. No new step type is needed.

**Telegraph party chats (EXISTS system, NEW entries):** `src/cutscene/PartyChatSystem.gd` `REGISTRY` (`title`, `world`, `unlock`, `lock`). Proposed:

| id | unlock | lock |
|---|---|---|
| `world1_chat_companion_stitches` | `cutscene_flag_world1_companion_join_complete` | `cutscene_flag_world1_mordaine_defeated` |
| `world2_chat_companion_portal_gear` | join flag, `cutscene_flag_world2_prologue_complete` | `cutscene_flag_world2_complete` |
| `world3_chat_companion_nominal` | join flag, `cutscene_flag_world3_prologue_complete` | `cutscene_flag_world3_complete` |
| `world4_chat_companion_other_column` | join flag, `cutscene_flag_world4_prologue_complete` | `cutscene_flag_world4_companion_flip_complete` |

The CLAUDE.md guard applies: every registry chat needs its JSON and a live emitter.

**Scout hints (NEW):** a companion bark on first entry to an encounter area per save:
- **Spawns:** `EncounterSystem.enemy_pools` (`src/encounters/EncounterSystem.gd:24`, loaded from `data/enemy_pools.json`) for the current area.
- **Drops:** `data/monsters.json` `drop_table`.
- These are generated, so they are always right. Lore flavor lines come from an authored pool (NEW `data/companion_lines.json`: `{ "scout_intro": [...], "lore_wrong": {...per world...}, "ko_respawn": [...] }`).
- Dedupe with a per-save set, the same pattern as `GameState.pool_intro_heard` / `mark_pool_intro_heard`.
- Delivery: a small speech line (the `WorldToast` or `BattleSpeechBubble` style), not a modal. `TutorialHints` stays system-voice only.

**Speaker labels:** authored per file ("Cinderhorn" W1 to W4 and from the rejoin on; "Grut (2)" in the flip and the boss; "Exception" in W6). No engine aliasing is needed. Voice: `data/voice_cast.json` has `fire_dragon` → `pyrroth.wav`; a pitched-up variant for him is cowir-sfx's call.

---

## 3. Objective tie-ins

- **QuestLog (EXISTS):** `src/ui/QuestLog.gd` `CHAPTERS[].objectives` / `optional` (`{"flag": ..., "text": ...}`; bare names resolve the `cutscene_flag_` prefix). Proposed:
  - W1 optional: `{"flag": "world1_companion_join_complete", "text": "Meet the Last Ember of the Sky Lords"}`
  - W4 objective: `{"flag": "grut_2_recalibrated_defeated", "text": "Face the rules you wrote"}` (inserted before the Calibrant's adjustment row)
  - W5 objective: `{"flag": "world5_companion_rejoin_complete", "text": "Rewrite what was reverted"}`
- **Direction lines:** his "Where Next?" line names the active QuestLog objective, so direction is never wrong. `src/exploration/ObjectiveArrow.gd` and `QuestTracker.gd` are the existing pointers. Read the same active objective rather than authoring a second route table.

---

## 4. Battle presence: non-controllable autobattle ally

**Existing structures to reuse (EXISTS):**
- `src/autobattle/AutobattleSystem.gd` (autoload). Rule grid format: `{character_id, name, rules: [{conditions: [{type, op, value, ...}], actions: [{type, id, target}], enabled}]}`, first match wins, up to 5 actions (Advance). Storage is `character_profiles` (`{character_id: {profiles: [{name, script}], active}}`), persisted to `user://autobattle/profiles.json`. Entry points: `execute_grid_autobattle(combatant)`, `get_character_script`, `set_character_script`, `validate_rule`, `_rule_is_performable`, `get_rule_fire_counts`, `describe_rules_for_player`.
- `Combatant.autobattle_locked` plus the BattleManager lock routing (`src/battle/BattleManager.gd` ~2150). This is the spotlight lock that already forces a PC through autobattle.
- `BattleManager._process_grid_autobattle(combatant)` (~9332) already resolves allies and enemies by side (`combatant in player_party`). `AutobattleSystem._get_allies_for` / `_get_enemies_for` also flip by side.
- `src/ui/autobattle/AutobattleGridEditor.gd` `setup(char_id, char_name, combatant, party)`.

**NEW work:**
1. **Guest slot (NEW, decision needed).** The roster is strict five (`GameState` `MAX_PARTY_SIZE := 5`, CLAUDE.md, `LLMContext.MAX_PARTY_FULL`). The companion must NOT enter `GameLoop.party` or `GameState.player_party`. Build his `Combatant` from `GameState.companion` at battle start and append him to the `players` array passed to `BattleManager.start_battle(players, enemies)` (`BattleManager.gd:570`; called from `BattleScene.gd` ~998 and ~1291). Mark him `is_guest = true` (NEW field). Audit what counts `player_party.size()`: `BattleUIManager.gd:280`, the grid editor's `"ally_count": [0, 5]` range, group attack participation (`GROUP_AP_COST`, all-out attacks should exclude the guest), party wipe checks, EXP split, and victory pose.
2. **Permanent lock.** `autobattle_locked = true` always. `_reconcile_spotlight_locks()` only walks `GameLoop.party`, so it will not unlock him, but `GameState.debug_all_pcs_unlocked` and the solo-duel override at ~2160 must skip `is_guest`. The Start key's "disable all autobattle" must not turn him off (he has no manual mode).
3. **Stable rules id.** `AutobattleSystem._get_character_id()` derives the id from `combatant_name` (lowercased, spaces to underscores). Renaming him from Cinderhorn to Grut (2) would orphan his rules. NEW: a `Combatant.character_id_override` (`"grut_2"`) that `_get_character_id` checks first.
4. **Rules per save, not per machine (decision).** `user://autobattle/profiles.json` is shared by every save slot. His rules are the relationship and become a boss, so store his live script in the save (`GameState.companion.script`) and load it into `AutobattleSystem` on load. Party scripts can stay as they are.
5. **Editor access.** The grid editor must list him (cycling with R) even though he is not in `party`, with his small kit only. `validate_rule(rule, "grut_2")` / `get_deep_check_kit` must see that kit.
6. **Kit (NEW abilities in `data/abilities.json`):** `ember_cough` (weak fire, single target) and `cower` (self, guards behind the lead and is untargetable for 1 turn). Reuse the existing `slash` and `steal`. Fixed `max_hp` 9 with no growth on level up. Defaults: `cower` when `hp_percent < 100` and not yet used this battle, otherwise `ember_cough` on `lowest_hp_enemy`.
7. **KO respawn.** At battle end he returns at full HP (no permakill, no Phoenix Down needed). He is never counted in a party wipe.

---

## 5. Rules-to-boss plumbing

**At the flip (NEW, run as a step of `world4_companion_flip`, or from its completion handler):**
```
GameState.companion.rules_snapshot = AutobattleSystem.get_character_script("grut_2").duplicate(true)
GameState.companion.snapshot_meta  = {"playtime": GameState.playtime_seconds, "rule_count": n,
                                      "untouched": <script equals the default>}
GameState.companion.faction_override = ""        # the Calibrant reverts it
GameState.set_story_flag("companion_with_party", false)
GameState.set_story_flag("companion_rules_untouched", snapshot_meta.untouched)
```

**Boss (NEW):**
- `data/monsters.json` → `grut_2_recalibrated`. Boss stats on the W4 boss scale (cowir-main and balance own the numbers). Abilities `fire_breath`, `tail_sweep`, `flame_wall`, `steal` (all EXIST). New fields `"ai": "player_rules_snapshot"` and `"boss_kit_map": {"ember_cough": "fire_breath", "slash": "tail_sweep", "cower": "flame_wall", "steal": "steal"}`.
- **Routing:** in `BattleManager`'s enemy turn, before `_make_ai_decision` / `enemy_choice` (~2939), when the combatant's monster data has `ai == "player_rules_snapshot"`, call `_process_grid_autobattle(combatant)`. It already handles the enemy side.
- **Script source:** at battle start, remap the snapshot's action ids through `boss_kit_map` (unmapped → `attack`) and register it under `"grut_2_recalibrated"` with a NEW non-persisting call (for example `AutobattleSystem.set_transient_script(id, script)`). `set_character_script` writes `profiles.json` and must not be used here. Clear the script at battle end.
- **Performability:** the boss combatant must have learned the mapped abilities so `_rule_is_performable` / `_action_can_be_attempted` do not block rules.
- **Untouched snapshot:** run the default script anyway (an easy fight). Scenes branch on `companion_rules_untouched` for the Bard's line.
- **Readout (NEW):** after victory, read `AutobattleSystem.get_rule_fire_counts("grut_2_recalibrated")` and pass the top rule through `describe_rules_for_player` into the defeat beat (or the victory overlay) so the Mage can name it.
- **Victory:** set `grut_2_recalibrated_defeated` (the `fire_dragon_defeated` style boss flag, readable through `is_story_flag_set`'s dungeon_flags namespace). No permakill entry. He "respawns" off screen.
- **The Calibrant does not adjust this fight.** Exclude it from `RebalanceDaemon` and other live difficulty passes. The fight should be exactly what the player wrote.

**W5 hostile interlude (NEW):** `grut_2_hostile` in Node Prime pools (rare). Flees on turn 1 and drops `potion` (or `ether`). Fires `event_flag_companion_hostile_seen`.

**Save data (NEW block in `GameState._create_save_data` / `_apply_save_data`):**
```
"companion": {
  "state": "absent" | "with_party" | "hostile" | "rejoined",
  "faction": "enemy" | "unspecified",
  "faction_override": "party" | "",
  "script": { ...live rule grid... },
  "rules_snapshot": { ...frozen at flip... },
  "snapshot_meta": { "playtime": float, "rule_count": int, "untouched": bool },
  "scout_heard": { "<area_id>": true }
}
```
Missing on old saves means `state: "absent"`. See §7 for compatibility.

---

## 6. Faction field

- NEW `faction` and `faction_override` live in `GameState.companion` and are mirrored onto the guest `Combatant` at battle start.
- **Side resolution:** he joins the player side when `faction_override == "party"` or `faction == "unspecified"`. Otherwise he can only appear as an enemy (`grut_2_hostile`).
- **Lifecycle:** join sets `faction: "enemy"`, `faction_override: "party"`. The flip clears the override. The rejoin sets `faction: "unspecified"` and clears the override for good. The party can never write `"party"`.
- **W5 readout:** his floating label shows the raw fields (`encounter type`, `classification`, `faction`), the same treatment Node Prime gives everyone.
- **Post-game:** with `faction == "unspecified"` he can be picked for either side of the offline simulation battles.

---

## 7. Story flags

| Flag | Namespace | Set by |
|---|---|---|
| `cutscene_flag_world1_companion_join_complete` | `game_constants` (cutscene) | join scene completion |
| `companion_with_party` | `story_flags` | true at join and rejoin, false at flip. Read by follower spawn, guest slot, chat unlocks, branches |
| `cutscene_flag_world4_companion_flip_complete` | `game_constants` (cutscene) | flip scene completion (the betrayal) |
| `companion_rules_untouched` | `story_flags` | snapshot step |
| `grut_2_recalibrated_defeated` | boss or dungeon flag | boss victory |
| `event_flag_companion_hostile_seen` | `game_constants` (event) | first W5 hostile encounter |
| `cutscene_flag_world5_companion_rejoin_complete` | `game_constants` (cutscene) | rejoin scene completion |
| `companion_arc_skipped` | `story_flags` | save migration (below) |

**Save migration (NEW, in the style of `_retire_secondary_unlock_beat_for_old_saves`):**
- A save past `cutscene_flag_world4_chapter4_complete` with no join flag sets `companion_arc_skipped`. The companion never appears and W5 does not wait on him.
- A save in W2 to W4 (before chapter 4) with no join flag plays the join at the next world prologue map (a short variant scene, NEW `world_companion_late_join.json`).

---

## 8. Not asked of engine

Scene text, chat text and lore pools are cowir-story's. Art goes through cowir-sprites, voice through cowir-sfx, and boss numbers through balance.
