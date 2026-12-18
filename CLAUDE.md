# Cowardly Irregular

A meta-aware JRPG where automation isn't cheating — it's enlightenment.

## Project Status: Advanced Prototype (v3.33-alpha track, continuous deploys through 2026-07-11)

Playable end-to-end through World 1:

- **Battle system**: CTB + AP, 5-party, Advance/Defer mechanics (queue unwind surfaced in the hint bar), group attacks, formation specials, per-job Free Move command (Channel/Pray/Riff/Strike), a Mode 7 perspective floor that is a SPIKE, OFF by default (`BattleScene._mode7_floor_enabled = false`, nothing sets it; the floor in every battle is the painted backdrop, and this line claimed it shipped until 2026-11-04), execution stall watchdog (wall-clock, armed start↔end_battle)
- **Spotlight Duels**: every W1 starter unlock is a solo 1v1 miniboss showcasing that PC's kit (cutscene `battle` step → GameLoop.start_solo_battle → retry-on-defeat with full restore). Custom win conditions: survive_turns (Cleric), status_threshold swayed (Bard), hp_zero (rest). Dual-source win_condition (step overrides monsters.json). Duelist plays their OWN duel manually (both the routing gate and the command-menu gate carry a solo-duel override); clutch floor: a full-HP duelist can never die to one action (struktured ruling 2026-07-11); menu watchdog self-heals + terminal autobattle fallback so battles cannot wedge.
- **Autobattle**: per-character rule editor with full keyboard/gamepad nav + Defensive/Balanced/Aggressive preset catalog (data/autobattle_rule_templates.json, level-1-safe) + LLM Rule Composer
- **Side quests (QuestSystem v1)**: data/quests/*.json, GameState.quests dict + flag mirrors, talk/custom/fetch objectives (fetch supports `consume: true`), giver dialogue with accept/decline, "!"/"?" NPC markers (markerless opt-out), reward announcements, Quest Log section + HUD tracker. 11 W1 quests of 33 total; Milo's thesis quest wired to battle telemetry.
- **Worlds**: 6 worlds wired (medieval / suburban / steampunk / industrial / futuristic / abstract); W1 fully playable incl. Castle Harmonia placed on the overworld (post-Rat-King) and the W2 portal (post-Mordaine). W2-W6 use visible roaming monsters only.
- **Bosses**: Cave Rat King, 4 elemental dragons (Pyrroth/Glacius/Voltharion/Umbraxis), Chancellor Mordaine (W1 final)
- **Progression (item 18)**: lean starting kits — Mage fire/blizzard/thunder, Cleric cure/protect; the rest level-gated via `abilities_at_level`, purchasable early at Harmonia's magic shops (full W1 tier-2 shelves; `purchased_abilities` marker protects bought spells). Settings → "Dev: Full Job Kits" grants/strips for testing. Pre-pare saves grandfathered on load.
- **LLM integration**:
  - Opt-in dynamic NPC dialogue (Theron / Milo / Boris in Harmonia) + jailbreakable boss dialogue. Interact routing: quest > dynamic > scripted.
  - **Boss Strategic Intent** for all 5 W1 bosses (Settings → LLM Boss Strategy). LLM picks intent/posture per phase, deterministic ladder still owns ability choice.
  - **Party Combat Dialogue** for all 5 starter jobs, rendered as speech bubbles anchored to the speaker (suppressed only at ≥4x speed); `voice_<job>_<trigger>` audio-handle convention ready for the voice pack. Scripted `trigger_voices` fallback per job when LLM off.
  - Rebalance daemon (opt-in), LLM Rule Composer, Learning Monsters. Ollama / OpenAI-compat backends via HTTPBackend; BYOK desktop-only (settings.json), configured in-game at Settings → "Configure BYOK" (base_url / format / model / api_key fields + Test Connection); web builds never hold keys.
- **Data**: 14 jobs, 289 abilities, monsters (artist art for slime/bat/goblin; the 5 duel minibosses are gpt-image-1 T1, relabelled from T2 on 2026-12-18 and guarded by `test_ai_art_is_labelled_ai`; count: `data/monsters.json`), 172 items, 34 encounter pools, cutscenes (44 party/event chats, guarded: every registry chat needs its JSON + a live emitter), music: **201 distinct OGGs** (205 manifest entries — `battle_brute.ogg` is named by five keys under the monster-family ruling; 201 files in `assets/audio/music/`; 35 themes added 2026-11-30 on lane/music-themes; ghost battle redone 2026-12-01 as Haunted Pulse, old Phantom Waltz kept as `battle_ghost_v1`; boss_mushroom "Spore Funk" added 2026-12-01; theme_snary "Prince Snary's Little Scheme" added 2026-12-02; battle_mushroom "Spore Cloud" redone funky 2026-12-02, old drone kept as `battle_mushroom_v1` "Creeping Spores"), SFX: **no count here on purpose** — `test_an_unregistered_cue_says_why_it_is_there` DERIVES and prints all three figures (manifest keys · distinct files named · `.ogg` on disk) on every run. This line carried 338/336 for months, was corrected to 345/343/346 on 2026-09-16, and was STALE THE SAME DAY because `party_ko` landed one release later — by the same lane that corrected it. Correcting the number buys until the next cue; deriving it is the repair (measured 2026-09-16; the doc said 338/336, drifted +7 on both). The three on disk that no key names are deliberate, not orphans: `heal.ogg` is superseded by `heal_v4.ogg`, and `w2_`/`w3_ability_heal.ogg` are the bright heal variants struktured rejected on 2026-09-10 — their keys point back at the W1 cue and their prompts record the measurement. `test_a_world_variant_names_its_own_voice` requires that explanation, so a SILENT repoint reds while an explained one passes. Three true music numbers and three true SFX numbers exist — say which you mean; bare counts here drifted for months.
- **Tests**: **no count pinned here — `tools/run_tests.sh` prints `Scripts` / `Tests` / `Passing` in its own Totals block on every run, which is the live source.** This line said "~7390 passing" from some months ago while the suite grew to **1,996 test FILES on disk (measured 2026-09-17)**, with cowir-main's fold gates reporting **12,2xx passing** — a ~65% understatement in the doc lanes size their work from. Same drift class as the runtime below, which this bullet already warns about at length; the cure for both is to read the Totals, not the doc. **Full suite takes ~50 MINUTES headless (2829-3140 s on the .906-.911 gates, 2026-12-15/16; it was ~29 min on .790-.791 on 2026-11-11 and 18-19 in October) and longer under load — read the `Time` row of the last gate (`tmp/gateNNN.out`), not this line. Green gates measured 1091s / 1100s / 1119s (.689-.691); the .692 gate hit a typed 1200s budget at file 2745 of 2785, then 1800s at load 42. This line said "~5-10 MINUTES (268-689s, 2026-07-30)" until 2026-10-14, and that range is what the 1200s was sized from. NEVER type a budget for the suite: `run_tests.sh` owns it (`RUN_TESTS_TIMEOUT`; its default is in that file) and `tools/fold_gate/make.sh --check` refuses a template that types one. BACKGROUND the gate.** A foreground run can cross a 10-minute harness ceiling; that stale number is the first link in the chain that produced four orphaned snapshots and three "the export dir is clean" reports that each undid the last. ⚠️ **This line used to add "and the SIGTERM skips the export restore" as the mechanism, and `tools/run_tests.sh` DECLINES that claim: `:129` traps `EXIT INT TERM`, and `:76-79` records that the author could NOT reproduce the "EXIT doesn't fire on SIGTERM" behaviour three lanes had diagnosed — "in a controlled test EXIT alone did fire, and adding INT TERM fired it twice — so the orphaned snapshots are real but their stated cause is unconfirmed."** The ORPHANED SNAPSHOTS ARE REAL and `:160` now reaps them; "nothing saves a `kill -9`" (`:79`) is still true; and **BACKGROUND the gate stands on the 10-minute ceiling alone and needs no mechanism.** It mattered because the sentence was load-bearing on a DECISION in the direction of not acting: a lane that reads "killing it loses his data" always chooses wait, and on 2026-10-29 one cited this line for exactly that (harmlessly — the decision was right either way, the reason was not). ⛔ **A doc that asserts a cause its own implementation refuses to claim is worse than a doc with no cause: the comment four lines above the trap was the measurement the whole time, and three lanes reasoned from the doc instead.** The error was invisible because it is intermittent: on a quiet box the suite finishes ~380s and confirms the doc to you, at load it reaches 689s and dies. The 268s low end is as much of the cause as the 689s high end: a lane on a quiet box measures 4.5 minutes, stays inside every ceiling, and concludes the doc is roughly right. Gate on the [Failed] count. Campaign-scale integration: the story spine walks New Game → world6_ending under test (incl. a mid-campaign save/load), battle mini-fuzz every run, live/headless group-attack parity-by-construction.
- **Sharing (pillar complete)**: autobattle scripts AND autogrind rule sets travel as `COWIR1:` clipboard codes (Shift+E copy / Shift+I paste in grid editor + autogrind console), grammar-validated at decode; file-based E/I flows unchanged
- **Meta jobs (all five REAL)**: Scriptweaver turns a bounded game-constant dial (**Formula Sight is live since 2026-09-16**: `PassiveSystem.has_meta_effect` is `meta_effects`' first consumer, and with `formula_sight` equipped a damage row's tooltip shows the arithmetic behind its own "~N dmg" — `BattleManager.estimate_*_breakdown` returns the number and its working from ONE computation. ⚠️ `autobattle_verbs`' `autobattle_advanced` is STILL inert: the key occurs once in `src/`, in PassiveSystem's hardcoded fallback copy of passives.json, and the id appears only in JobSystem's `passive_abilities` roster. It is equippable today and does nothing. Both were dead until this change — confirmed by 4 independent methods 2026-07-30 after a count that moved 13→0→1→3→2 as five lanes each hit a different consumption shape; the live set is pinned by `test_passive_effects_have_consumers`' AUTHORED_AHEAD, which reds when either becomes a lie); Necromancer permakill EXTERMINATES species from all three spawn paths (encounter pools, autogrind roster, roaming — save-persisted, New-Game-reset, live roamers dissolve); Time Mage full (quicksave/restore/temporal shield/undo_death); Skiptrotter Bypass Puzzle concedes the chicken roundup; Bossbinder controlled/mind-swapped enemies fight their own side
- **Corruption (fully wired)**: visual_glitch, stat_drain (1%/round erosion), encounter_surge, bp_instability (player AP-gain jitter 0/+1/+2), ability_corruption (10% player-cast misfire within the learned kit) — every roster entry has a live consumer, ratcheted
- **Reference pages**: Formations (live party-qualification checks) + Records (nine live-read stats with editorial quips) in the overworld menu; both in the deploy render smoke
- **Interiors**: every W1 dragon village has 2+ interiors (test-enforced), W2-W5 expansion villages have 2 each, Vertex stays single-room BY DESIGN (pinned) — most rooms read real game state (crystals, playtime, battles_won, injuries, saves, inventory, bestiary)
- **Village elevation (CrossCode pass, 2026-08-21)**: villages carry an optional `height_data` digit grid beside `map_data`; cliff faces/edge colliders are DERIVED (`HeightGrid`), `^`/`/` are the only tier connectors and slow the walk to 0.6 through `BaseVillage.get_terrain_speed_at`; `_is_cell_walkable` stays the authority, `_can_step` carries the height rule; Y-sorted `VillageProp`s with footprints; per-scene `VillageLighting` (CanvasModulate + lamps) replaces the overlay tint for villages (GameLoop asks `has_scene_lighting()`). Harmonia = 3 tiers (castle approach / town / market, 8 stair cells). `tools/village_screenshot.sh <village>` renders dawn/noon/dusk via xvfb. Artist seam: `data/sprite_manifest.json` → `tile_sheets.<world>` (`TileSheetManifest`; regions in tile units; anything unnamed stays procedural; `test_tile_sheet_manifest_regression` validates names/bounds/paths; brief for the sprite lane in `docs/art/tile-sheet-brief-medieval.md`). Spec: `docs/superpowers/specs/2026-08-21-crosscode-environment-design.md`; phase 4: dungeon lights SHIPPED (`6f553b1ca` rig, `051919344` per-world ambient + torches for the later-world dungeons); the W2-W6 village generators are still pending.
- **Save**: Full JSON save with typed-array roundtrip protection, quests/crystals reset on New Game AND on old-save load (leak fixes 2026-07-02), MRU/pin ability persistence, permanent injuries, corruption effects (menu readout), story-flag gates. Real-save hydration smoke runs against local saves.
- **Version**: `Version.SEMVER` is the single source; bump at every deploy (tag-aware ratchet test). Title screen shows the git short-hash in dev runs.
- **Deployment**: continuous per-fix deploys during authorized windows; `v3.33.x-alpha` line live on itch.io. Desktop targets ship too: `tools/deploy_linux.sh` / `tools/deploy_windows.sh`, both wrapping `tools/deploy_desktop.sh` — same gates plus a BOOT gate (the exported binary must reach "[GAME] Started"; Windows via wine), and publishing is opt-in behind `--publish`. Web pipeline: `tools/deploy_web.sh <tag>` (suite → export → 199MB pck gate → muted render smoke w/ auto-retry → 4-stage WASM web smoke w/ auto-retry → butler push :web). Web smoke drives the REAL build in headless chromium: boot → New Game → overworld menu → save/reload/Continue (IndexedDB persistence proof), screenshots each stage, and prints a non-fatal console-error budget; its screenshots have caught 10+ real bugs.
- **Staged cutscenes (FF6/CT-style)**: `presentation:"staged"` cutscenes play on the LIVE map — CutsceneActor puppets walk/face/emote/hop, camera pans, real player+HUD hidden and restored. **No step-type count here on purpose: derive it from `CutsceneDirector`'s `match step_type` arms** (37 on 9ea2c1719). This line said 8 for months, hiding branch/choice/battle/start_timer/grant_item/roll_credits and two dozen more, then said 35 while two more landed; `test_cutscene_step_types_all_handled` is what keeps authored types and arms in step; world1_chapter1 is the proof scene. Named-NPC overworld sheets (theron/milo/phil/bram/marta) + provenance-tier ledger for ALL overworld sheets (bidirectional disk<->manifest ratchet).
- **UI fonts**: FontFallbacks autoload chains 4 subset Noto fonts (OFL, ~540KB) behind the default font — symbol/emoji glyphs render on web (they were tofu). Chain proof test pins every authored glyph.
- **Battle speed scale (v4)**: engine 0.25 = "1x" and ladder labels = engine*4 everywhere (BattleScene + Settings). **The DEFAULT rung is `BattleScene.DEFAULT_BATTLE_SPEED_INDEX` — read the const, not this line.** It was 1 = "1.5x" (engine 0.375) on 2026-11-05, set by struktured 2026-10-30 ("2x I find a bit hard to see animations but 1x feels too slow"), which overrode his 2026-07-11 ruling that 1x was the default. This line said "0.25 = 1x = the default" for a week after that, and a lane sized a timing table from it. A PLAYER's speed is `battle_speed_index` in his settings.json, not the default. `speed_scale_v3`/`v4` one-time settings migrations (v4 re-reads a v3 index against the old ladder); New Game resets per-run pacing (speed, encounter rate) while system settings persist.
- **Input locking**: cutscenes push/pop the canonical InputLockManager lock (interacts can't leak to save points / NPC / LLM dialogue mid-scene); living holders heartbeat so the 10s stale-expiry only reaps true leaks; story cutscenes outrank dynamic-LLM dialogue in NPC interact routing.

Deployed via butler to itch.io `:web` channel (NEVER without user approval — 2026-07-02 window was explicitly granted).

## Core Vision

A darkly comedic, self-referential RPG inspired by *Bravely Default*, *EarthBound*, and *Undertale*. The player doesn't just play the game — they automate it, exploit it, rewrite it, and occasionally destroy it.

**What makes this unique:**
- Autobattle and autogrind as first-class design pillars
- Meta jobs that manipulate game rules, saves, and reality
- Real stakes: permanent injuries, save corruption, permadeath staking
- Rewards exploitation and creativity equally
- Combat system mutation: unlock different battle modes via jobs

## Tone & Aesthetic

- **Visual progression** (future): 8-bit medieval → 16-bit suburban → 32-bit steampunk → minimalist existential
- **Style**: Sarcastic, satirical, occasionally philosophical
- **Goal**: Reward creativity and chaos equally

## Combat System

### Current: CTB (Conditional Turn-Based) with AP
- AP (Action Points) system: -4 to +4 range
- **Defer**: Skip turn, gain +1 AP, reduce damage taken
- **Advance**: Queue up to 4 actions, each costs 1 AP (can go into debt)
- Selection phase → Execution phase (speed-sorted)
- Natural +1 AP gain per turn

### Future: Combat System Mutation
Different jobs unlock alternative combat modes (switchable mid-battle with cooldown):
| Job | Combat Mode |
|-----|-------------|
| (Default) | CTB with AP |
| Time Mage | Active Time Battle |
| Guardian | Brave/Default BP stacking |
| Vanguard | Action RPG Mode |
| Tactician | Auto-Chess Mode |

### Group Attacks (Implemented)
Entire party can pool their Advance Points for combined attacks:
- **Requirements**: All party members must have AP to contribute
- **AP Cost**: Sum of individual costs (e.g., 4 members × 2 AP = 8 total AP spent)
- **Power Scaling**: Damage/effect scales exponentially with participants
- **Types**:
  - **All-Out Attack**: Physical damage, all party members strike together
  - **Combo Magic**: Elemental fusion (Fire + Ice = Steam, etc.)
  - **Formation Specials**: Unlocked by specific party compositions (six formations defined in `HeadlessBattleResolver.FORMATIONS`). Confirm or Advance with an empty personal queue launches one. It is not a slot in that queue; a press while attacks are already queued is refused and the queue stays.
  - **Limit Breaks**: Ultimate attacks requiring full AP from all members
- **Strategic tradeoff**: Powerful but leaves entire party vulnerable next turn

### Free Move (Per-Job)
Each starter job has a free 0-cost AP action available in the command menu:
| Job | Free Move | Effect |
|-----|-----------|--------|
| Fighter | **Attack** | `free_move.label` is literally `"Attack"` in jobs.json — the Fighter has no separately-named free move, and a player sees the ordinary Attack row. This said "Strike" until 2026-09-11; Rogue is the one whose row reads Strike. Same drift as the Riff line below, caught by pinning the table instead of re-reading it. |
| Cleric | Pray | Restores MP to a party member (green heal popup + sparkle FX) |
| Mage | Channel | Restores MP to self |
| Rogue | Strike | Bonus melee (falls back to attack anim, not cast) |
| Bard | Riff | 0-MP strike at **1.0x** with a 70% `blind` — disruption, not an MP battery (struktured 2026-08-22). Said 0.4x here until 2026-09-09; it was raised to 1.0x when Riff became the Bard's attack row and the doc kept the old number, so three lanes quoted 0.4x at each other in one morning. `abilities.json` is the source. |

- MP-restore variants emit `healing_done` (green popup) not `damage_dealt` (would show as crit damage)
- Free Move abilities are NOT recorded in the MRU quick-slot list (each job has its own dedicated slot)

### Critical Hits
- Physical attacks can crit based on Luck/Speed stats
- Magic does NOT crit by default (can be enabled by specific abilities/equipment)
- Crit multiplier: 1.5x base, modified by equipment
- Visual: Screen flash, enhanced hit sound, damage number shake

### Battle UX
- **Permanent input hint bar** at bottom-center of battle screen. It advertises SEVEN controls — **Defer · Advance · Speed · Repeat · Auto · Rules · Log** (Repeat joined 2026-10-12; this line said four until 2026-10-14, and a lane nearly rebuilt the Repeat hint because of it) — and every button in it is **DERIVED per connected pad**, never written out. The source of truth is `Win98Menu.hint_text()` / `_keyboard_hint_text()` (`HINT_DEFAULT_TEXT` / `HINT_KEYBOARD_TEXT` at `:2004`), not this line. Do not "restore" a sample rendering here: this line used to read ``[L] Defer · [R] Advance · [+/-] Speed · [Select] Auto``, which was wrong twice over. `+/-` was bound to nothing (dead instruction, removed from the bar 2026-07-28, still documented here until 2026-09-11), and the other three are Nintendo names for buttons the other families call `LB/RB/Back` and `L1/R1/Share` — **`Select` exists on no Xbox, PlayStation or Switch pad.** Defer/Advance/Auto resolve through `InputProfileManager.hint_for_action()`; Speed is raw `JOY_BUTTON_Y`, so it uses `face_glyph_for_index`. Keyboard (no pad connected) gets its own bar, derived the same way: `` [Q] Defer · [W] Advance · [`] Speed · [Y] Repeat · [Tab] Auto · [F5] Rules · [L] Log `` — the keyboard shoulders are **Q/W** since 2026-09-25 (struktured, on a laptop: L/R under the right hand fought the arrow keys; Q/W is the emulator default), and the grid editors' value nudge moved from W/S to **-/=** so W does one job per screen (`test_a_screen_does_not_give_a_shoulder_key_a_second_job`).
- Hidden during autogrind console mode
- Inter-action delays scale with `Engine.time_scale` so 2x/4x speed actually plays faster (regression-tested)
- Tutorial hints (TutorialHints catalog) fire once per session — the hint bar covers the long-term reference need

### W1 Boss Roster
Levels below were read from `data/monsters.json` on 2026-11-11; that file is the source. This table said 10/14/15/16/18/20 until then, six levels low for Mordaine after the spectrum rebalance.

| Boss | Location | Level | Notes |
|------|----------|-------|-------|
| Cave Rat King | Whispering Cave | 12 | Tutorial boss, "boss_rat_king" theme |
| Pyrroth, the Ember Wyrm | Fire Dragon Cave | 17 | Fire-element dragon |
| Glacius, the Frozen Sovereign | Ice Dragon Cave | 19 | Ice-element dragon |
| Voltharion, the Storm's Edge | Lightning Dragon Cave | 20 | Lightning-element dragon |
| Umbraxis, the Void Render | Shadow Dragon Cave | 22 | Dark dragon, philosophical boss |
| **Chancellor Mordaine** | **Castle Harmonia** | **25** | **W1 final boss; defeat unlocks W2. Theme: "A Sound Like a Verdict" (boss_mordaine — NOT boss_medieval, which is the generic W1 boss bed). One face of the Calibrant.** |

- Mordaine's intro plays `world1_mordaine_intro` cutscene before battle (CastleHarmonia extends DragonCave)
- Defeat sets BOTH `dungeon_flags["world1_mordaine_defeated"]` AND `game_constants["cutscene_flag_world1_mordaine_defeated"]` via the `defeat_cutscene_flags` bridge declared in the subclass
- Battle sprite: the `chancellor_mordaine` entry in `data/sprite_manifest.json` `monster_sheets`, the artist's own sheet since 2026-07-25 (`caf43710f`). Read its tier and `source` there, not here. This line said "`shadow_knight` placeholder (tier T1) pending artist sheet" until 2026-11-06, three and a half months after the art shipped; `shadow_knight` is a separate W1 monster, and nothing routes Mordaine to it
- Castle Harmonia placed on the W1 overworld (revealed post-Rat-King; tick 335 dual-namespace gate) + reachable via TeleportMenu

## Autobattle System

**Philosophy**: Autobattle is a first-class game mechanic, not a convenience feature. Mastering autobattle scripting IS the game.

### Current Implementation
- 2D Grid Editor: Conditions (AND chain) → Actions (up to 4)
- Per-character scripts stored in JSON
- Rule-based evaluation (first match wins, top-to-bottom)
- Multiple actions = Advance mode
- Defer as explicit action (blocks remaining slots)
- Cycle display for repeated actions (Attack ×3)

### Autobattle Editor Controls
⚠️ The **Gamepad** column below uses **Nintendo/SNES names**, which is the layout this game targets — it is NOT what other families print on the plastic (`Select` = Xbox `Back` = PS `Share`; `L`/`R` = `LB`/`RB` = `L1`/`R1`; Confirm sits on the **EAST** face, so Nintendo `A` is Xbox `B` is PS `○`). Anything the PLAYER sees must be derived through `InputProfileManager.hint_for_action()`, never copied from this table.

| Action | Gamepad | Keyboard |
|--------|---------|----------|
| Open editor | **In battle:** Start — and only when NO character has autobattle on (if any is on, Start disables all instead). **In exploration:** menu → Autobattle row. Start does NOT open it outside battle; there it opens Settings | F5 (any state) |
| Toggle ALL autobattle | Select | F6 |
| Navigate grid | D-pad | Arrow keys |
| Edit cell | A | X |
| Delete cell | X, the top face (`JOY_BUTTON_Y`), on an action; on a condition it cycles the operator instead (cowir-main 2026-11-02: same verbs in the autogrind console) | Delete / Backspace |
| Undo last delete | X, the top face, on an empty slot | Ctrl+Z |
| Add condition | L trigger | Q key |
| Add action | R trigger | W key |
| Close editor | B | Z |

### Future Vision
- Jobs add new condition types and action verbs
- Scriptweaver job unlocks text-based expression mode
- Share/export scripts between players
- Hall of Fame for novel strategies

## Autogrind System (SHIPPED — this said "(Future)" until 2026-09-11)

⚠️ **All six bullets below are wired and reachable. The heading said "(Future)" while the lane was
fixing shipped bugs in these same mechanisms all day** — a doc that UNDER-claims produces no bug
report, it produces duplicated work by whoever trusts it next (@cowir-ai's BYOK finding, same day,
opposite sign to @cowir-overworld's `L+R opens the editor`, which promised a binding that does not
exist). Each line below names a consumer so the claim is checkable rather than re-blessed by hand.

Risk/reward automation with escalating stakes:
- **EXP multiplier climbs with session length** — `efficiency_multiplier`, grown per battle by
  `efficiency_growth_rate`; read by `AutogrindMonitor._compute_stability` and the controller's stats block
- **Monster adaptation** — `monster_adaptation_level`, consumed at `GameLoop._on_autogrind_battle_ended`; crossing
  `ROTATION_SUGGEST_THRESHOLD` fires the region-rotation suggestion
- **System fatigue → meta-bosses** — `fatigue_events_triggered` gates
  `check_fatigue_collapse()` (`AutogrindSystem.check_fatigue_collapse`, called from `AutogrindController._request_next_battle`;
  needs >= 5 events AND >= 50 battles this
  session); `meta_boss_spawn_chance` and the `meta_bosses_spawned` / `meta_bosses_defeated` tallies
  reach the Summary
- **Interrupt rules** — `_check_interrupt_conditions()` enforces hp_threshold, party_death,
  item_depleted, corruption_limit and max_battles via `pre_battle_check()`
  (`AutogrindSystem.pre_battle_check`, called from `AutogrindController._request_next_battle`). **Four of
  the five are player-editable from the console** — the options ring's `safety_hp` / `safety_battles` /
  `safety_death` / `safety_items` rows cycle ladders and write through `AutogrindSystem.set_interrupt_rules`
  (`AutogrindUI._cycle_safety`), applied immediately and persisted by `SaveSystem`. This line said
  "NOT from the console — no `src/ui/` file sets them" until 2026-09-16, six weeks after they shipped;
  it is the same UNDER-claim this section's own header warns about, and a doc that under-claims produces
  duplicated work rather than a bug report. ⚠️ `corruption_limit` is the one exception and is deliberate:
  it gates system collapse, no UI edits it, and `SaveSystem` excludes it from persistence so a later
  rebalance is not overridden by every old `settings.json` on disk
- **Permadeath staking** — `permadeath_staking_enabled`, with a UI state:
  `AutogrindDashboard.refresh` and the DANGER_COLOR panel built in `AutogrindUI._build_footer`. Routed through
  `enable_permadeath_staking()` so the flag and its growth rate cannot disagree (fixed 2026-09-11)
- **System collapse** — `system_collapse` signal, connected in `AutogrindUI._connect_autogrind_signals` with a symmetric
  disconnect; `collapse_count` reaches the Summary, the Dashboard win-rate and session history

## Job System

**14 jobs total: 5 Starter, 4 Advanced, 5 Meta**

### Starter Jobs (type 0)
| Job | Role |
|-----|------|
| Fighter | Physical damage dealer |
| Cleric | Healer/support (renamed from White Mage) |
| Mage | Offensive magic (renamed from Black Mage) |
| Rogue | Speed/crits/utility (renamed from Thief) |
| Bard | Party buffs, debuffs, morale |

### Advanced Jobs (type 1, gated behind debug mode)
| Job | Function |
|-----|----------|
| Guardian | Tank, brave/default mechanics |
| Ninja | Speedrun functions, overworld shortcuts |
| Summoner | Recursive summoning (summon other summoners) |
| Speculator | Market/risk-based abilities |

### Meta Jobs (type 2, gated behind debug mode)
| Job | Function |
|-----|----------|
| Scriptweaver | Edit damage formulas, EXP rates, game constants via debug console |
| Time Mage | Save manipulation, rewind, undo permadeath |
| Necromancer | Dual-edged spells that can wipe saves |
| Bossbinder | Swap control with boss mid-battle; boss victory corrupts saves |
| Skiptrotter | Warp to next quest/boss, bypass dungeons |

### Job ID Migration
Old IDs (white_mage, black_mage, thief) are aliased to new IDs (cleric, mage, rogue) via `data/job_aliases.json` for save compatibility.

### Sprite System
- **HybridSpriteLoader**: Checks `data/sprite_manifest.json` for artist sprite sheets, falls back to procedural SnesPartySprites
- **SnesPartySprites**: Procedural 32x48 SNES-style sprites with composable layers (body→hair→face→outfit→headgear→weapon)
- Each job maps to an outfit type and headgear type via OUTFIT_MAP/HEADGEAR_MAP
- All 5 starters (fighter, mage, cleric, rogue, bard) ship with artist-made sheets in `assets/sprites/jobs/<job_id>/`
- Bard (first drop 2026-05-22, 0b53f19): the artist's frames now cover idle, cast, attack, dead, weak and victory; walk/hit/defend/item are still T1 gap-fills, and lullaby / battle_hymn / inspiring_melody are a standing artist ask. This line said "idle/cast/attack done; other animations pending" for five months after the 08-28 and 09-18 drops. The bard entry's `source` field in `data/sprite_manifest.json` is the per-drop record; read that, not this line.
- Monster sheets: registered in the `monster_sheets` section, mostly 256x256 frames, AI-generated (T1) with artist passes pending
- Per-world monster variants supported: lookup `<monster>_<world_suffix>` first, fallback to base (e.g., `slime_suburban`)

### Save System Architecture
- **Format**: JSON, persisted via SaveSystem autoload
- **Critical pattern — typed-array roundtrip protection**: `JSON.parse` returns generic `Array`. Assigning to a typed `Array[String]` / `Array[Dictionary]` field is a SCRIPT ERROR — and **the assignment ABORTS the enclosing function; the surviving default is a symptom, not the extent.** Every line after the assignment never runs. (Read only as "field keeps default `[]`", this sentence mis-triaged two lanes in one hour on 2026-08-06 — a test with this bug at line 69 scored green while its subject-assert was never reached. Discriminator: `executed < authored` assert counts.) Combatant.from_dict and GameState.from_dict use explicit `for x in data[key]: typed.append(str(x))` coercion for these fields:
  - `status_effects`, `permanent_injuries`, `learned_passives`, `equipped_passives`, `pinned_abilities`, `recent_abilities` (Combatant)
  - `player_party`, `corruption_effects` (GameState)
- **Persisted ability slots**: MRU `recent_abilities` (size 2) + `pinned_abilities` (player-selected)
- **Cutscene completion flags**: `_CUTSCENE_COMPLETION_FLAGS` const in GameLoop maps every story-cutscene id → its `cutscene_flag_*_complete` key, set on cutscene finish to prevent the loop bug
- **Boss defeat bridge**: Subclasses of DragonCave can declare `defeat_cutscene_flags: Array[String]` to push flags into `game_constants` on victory (not just per-character `dungeon_flags`)

### Data Integrity Tests
Source-level + runtime guards in `test/unit/`:
- `test_monster_data_integrity.gd` — every drop / one_shot reward / ability / element tag must resolve
- `test_mordaine_runtime.gd` — Mordaine instantiates from JSON, abilities resolve in JobSystem, drops resolve in ItemSystem
- `test_mordaine_battle_integration.gd` — end-to-end battle via HeadlessBattleResolver
- `test_save_party_roundtrip_regression.gd` — typed-array JSON-roundtrip preservation
- `test_cutscene_completion_flag_regression.gd` — flag map covers W1 critical cutscenes
- These catch the silent-failure class that source review misses (typo'd IDs, broken cross-file refs)

## Stakes & Consequences

- **Permanent injuries**: Irreversibly affect stats
- **Save corruption**: Actual mechanic, not just flavor
- **Save evolution**: Manual saves → autosave → rewind → immunity (unlocked via Time Mage)
- **Permadeath staking**: Bet character lives for massive bonuses

## Tech Stack

**Primary:** Godot 4 with GDScript
- Rapid prototyping and iteration
- Built-in expression parsing for autobattle scripting
- Scene composition for battle system
- Easy save serialization for meta-manipulation

**Future (Deferred):** Rust + GBA target
- Only after core design is proven
- Would be scoped-down "Origins" version

## Development Workflow

### Branch Hygiene
**CRITICAL: Always merge latest main before starting new work.**
```bash
git fetch origin && git merge origin/main --no-edit
```
Do this at the start of every session, before creating new branches, and before any significant feature work. Stale branches cause merge hell.

### Pre-Launch Validation
**CRITICAL: Always use godot-mcp MCP tools before launching the game.**

The `mcp/godot-mcp` submodule provides MCP tools for safe validation:

**Before running the game after making code changes:**
1. **Check for errors**: Use `godot_check_errors` tool to catch syntax/parse errors
2. **Run tests**: Use `godot_run_tests` tool to run GUT unit tests
3. **Review output**: Fix any issues found
4. **Then launch**: Use `godot_run_scene` tool to run the game

**Available godot-mcp tools:**
- `godot_check_errors` - Check GDScript syntax without running game
- `godot_run_tests` - Run GUT unit tests with structured output
- `godot_run_scene` - Run the game (specific scene or main)
- `godot_import` - Import/reimport assets
- `godot_export` - Export project to platform

**Why use MCP tools instead of direct Bash:**
- Structured output (parsed, not raw console)
- Automatic error detection and reporting
- Safe headless execution
- Better integration with AI workflow

**Fallback:** Godot headless commands via Bash are always safe:
```bash
XDG_DATA_HOME=$PWD/tmp/xdg godot --headless --check-only --script <file>  # Check syntax
XDG_DATA_HOME=$PWD/tmp/xdg godot --headless -s test/run_tests.gd          # Run tests
```

### Testing
- Unit tests in `test/unit/` using GUT framework — **no file count pinned here (it read 1,996 on 2026-09-17 and was 2,741 four weeks later): `tools/fold_gate/make.sh` prints the authored count it derives, and for the TEST count read `run_tests.sh`'s Totals rather than this line, which carried "~7390 across 1157 files" long after both were wrong.** **~50 min headless, not seconds** (see the Tests bullet above for the measured figures; this line said "~30s", then "~5-10 min", and drifted each time)
- **Canonical test command** — use the wrapper (mutes audio AND writes its own --log-file so test runs never rotate the game's user://logs crash trace away):
  ```bash
  XDG_DATA_HOME=$PWD/tmp/xdg tools/run_tests.sh                # full unit suite
  XDG_DATA_HOME=$PWD/tmp/xdg tools/run_tests.sh <name>         # single file (test_<name>.gd)
  XDG_DATA_HOME=$PWD/tmp/xdg tools/run_tests.sh --isolated     # quarantined suite (own process by design)
  ```
- **Exit codes: `0` pass · `1` test failures · `2` bad invocation · `3` NOTHING RAN · `4` a test asserted nothing · `124` WEDGED.** Codes 2 and 3 were added 2026-07-29 because GUT **exits 0 when it runs no tests at all**, which no exit code could distinguish from a real pass. Measured: a nonexistent name gave `exit 0 · Scripts 1 · Tests 5`-shaped success with zero `Tests` lines. It cost the fleet four vacuous verification runs and two wrong diagnoses in one evening — cowir-ai briefly measured a known-red branch as green, and cowir-sfx took three attempts to get a real run. The causes are open-ended (absent file · empty `-gdir` · **fresh unimported worktree**, where `res://` does not resolve while the file sits on disk · a parse error that drops the script), so the wrapper does **not** enumerate them: it asserts the OUTCOME — a real run always prints a Totals block, a vacuous one never does — and exits 3 if none appeared. That vacuity check lives in the wrapper rather than in `tools/gate.sh` because `gate.sh` runs the full suite only — a single-file run never goes through it.
  ⛔ **AND THE OUTCOME ASSERTION HAD ITS OWN VACUITY UNTIL `.456`: IT WAS `grep -q '^Tests'`, WHICH REQUIRES NO NUMBER, SO A PROSE LINE SATISFIED THE CHECK THAT EXISTS TO PROVE A TOTALS BLOCK EXISTS.** Game output prints at column 0 and comes AFTER the Totals block, so `Tests 7 of the ward fired` passed a run that printed no block at all. Three more extractions had the same shape — `_tests_ran`, and `Scripts` twice — all unanchored at the end and all taking `tail -1`, so the prose won: a planted `Tests 0` plus later prose yielded 7 and the guard was skipped. **A Totals row is a KEY, WHITESPACE, A NUMBER and nothing else; the END anchor is what separates it from prose.** Exposure was zero across 2,538 logs, the 35 abnormal runs that are the guards' real population, and cowir-battle's 64 including five deliberately red mutation runs — **a real mechanism with no observed instance, which is why it survived.** cowir-deploy found the same shape first in `check_hydration_exercised.sh`, where it could both BLOCK a good publish and PASS a hydration run that exercised nothing.
  🔑 **The family, three tools in one session: a clause that cannot fail returns the answer you were already holding.** This one, an `:(exclude)` pathspec with a wrong path (inert, and reading your own command confirms you complied), and a `git diff` against a nonexistent ref (exit 128, empty stdout, read as a finding). **None announces itself, and all three fail toward what the author expected.** ⛔ **THREE MORE IN ONE AFTERNOON (2026-10-26), AND EACH WAS ABOUT TO BE PUBLISHED AS A FINDING:** a Totals filter anchored `^[[:space:]]+` that **dropped the very `Scripts` row it was looking for** (GUT prints it at column 0); `xargs -r command grep` exiting **127** because `command` is a shell builtin, printing `derivation: 0` which reads as *no walkers exist*; and `grep -o "xargs -r [a-z/]* grep"` which **cannot match `/usr/bin/grep`** — no space before `grep` — returning empty, where empty would have CONFIRMED a doc defect that does not exist. **The tell is that the instrument's silence is indistinguishable from the answer you expected, so the check to run is the one that makes it say YES: watch the pattern match something before you trust a zero.**
  ⛔ **`124` IS "WEDGED", AND A WEDGE IS THE OPPOSITE SITUATION TO A RED — BOTH ARE NON-ZERO, SO THE BULLET ABOVE ("gate on the EXIT CODE") SENDS YOU STRAIGHT INTO THE SUBSTITUTION.** A red tree was JUDGED and found wanting; a wedged one was never judged at all, so the correct response is to re-run, not to fix anything. Added `.462` after the `.461` gate **spun 1h57m at 100% on ONE thread with its log frozen for 1h49m** while nothing in `run_tests.sh` or `gate.sh` bounded it — the re-run at the same SHA was clean in 483s, so the tree had been fine the whole time. **A hang reads as infrastructure rather than as a defect, which is why almost two hours passed before anyone called it one** (@cowir-sprites had measured the same shape on 2026-09-12 and banked it in `test/unit/helpers/gd_source.gd:91` — true, measured, and unreachable from the question "is our gate bounded?").
  ⚠️ **DO NOT WRITE THE CHECK AS `[ $? -eq 124 ]`. THE EXIT CODE IS SET BY THE FLAGS, NOT BY THE IMPLEMENTATION** — measured on this box (uutils 0.2.2), 3/3 each, five lanes: `timeout N` → **124** · `--signal=TERM N` → **124** · `--kill-after=K N` → **125**. I first published this as uutils-vs-GNU; it is not, it is **`--kill-after`**. `125` is also GNU's code for *"timeout ITSELF failed"*, so a handler written from the man page reads a wedge as broken tooling. **Decide on `elapsed >= budget`; the code only corroborates.** `run_tests.sh` does that and exits a normalised `124`, which is the number callers should test — a bare `timeout` you wrap by hand may give any of them. **The first version of that arm tested `124` alone, so the wedge fell through to the vacuity check and reported itself as `3` — NO TESTS RAN, a different defect entirely; a positive control is the only reason that was caught.** *(A `137` row circulated for an hour and was RETRACTED by the lane that produced it — it came from an unbounded one-shot that returned fast, and the code was read without asking whether a kill had been delivered.)*
  ⛔ **THE REAL FINDING, AND THE MECHANISM IS THE SIGNAL RATHER THAN THE CHILD: THIS `timeout` CANNOT DELIVER SIGKILL.** Measured by four lanes independently, identical cooperative child on every row, only the signal varying: `--signal=TERM` / `INT` / `HUP` / `15` all fire **at the budget**; `--signal=KILL` and `--signal=9` **never fire — the child runs to completion**. Since **`--kill-after` escalates to SIGKILL**, it is the one path this binary cannot take, which is why a TERM-ignoring child survives it. Four lanes varied the CHILD for an hour (python `SIG_IGN`, `trap '' TERM`, a busy loop, a plain `sleep`) and **the child was never the variable** — a cooperative `sleep` survives `--signal=KILL` too, which no child-based theory explains. ⛔ **SO `timeout --signal=KILL N CMD` IS SILENTLY NO-OP AS A BOUND: it returns `124` on schedule while the command runs on.** Anyone reaching for `KILL` as the most forceful option gets no bound at all plus a timeout-looking exit code. ⛔ **AND THE CODE CAN NAME A SIGNAL THAT WAS NEVER SENT:** TERM-ignoring child, 2s budget, `--kill-after=1`, child sleeps 8s → **`EC=137` at elapsed 8007ms** — it ran to completion and exited on its own, and `timeout` reported *killed by SIGKILL*. A `137` in this thread was retracted as a measurement error when it was a true observation of a lying instrument. **Only elapsed time tells them apart.** ✅ **So `--kill-after` here buys nothing but a changed exit code.** Keep it (harmless, correct if the binary is ever fixed), but **never count it as the backstop**: our bound works because TERM delivers and godot honours TERM. ⚠️ **AND A TERM-IGNORING CHILD IS UNBOUNDED IN WALL-CLOCK WHICHEVER FORM YOU USE:** plain `timeout 1` against a child sleeping 6s returns **`EC=124` at elapsed 6008ms** — it WAITS for the child rather than orphaning it, and `--kill-after` cannot help because SIGKILL is undeliverable. So what `run_tests.sh` guarantees against such a child is the **REPORTING**, not the deadline: however long it took, a run that reached its budget is named WEDGED and normalised to 124 instead of falling through to a vacuity `3`. **Godot is not such a child**, so the deadline does hold for our gate — but say which of the two you mean.
  ✅ **IT IS UNREACHABLE FROM OUR WORKLOAD, AND THE CHECK IS ONE LINE: GODOT HAS THE DEFAULT SIGTERM DISPOSITION.** Read off a running gate — `grep SigIgn /proc/<pid>/status` → `0000000000000000`, bit `0x4000` clear in both `SigIgn` and `SigCgt`. Plain TERM kills it, so `--kill-after` never has to fire. ⛔ **Five of us measured `timeout` against FOUR SYNTHETIC CHILDREN we built to be uncooperative and never once asked what the ACTUAL child does** — a corpus chosen by what was convenient to construct, which is the same family as the `test_<your_defect>` tell above. ⚠️ **And read the disposition off the CHILD, not the wrapper: `timeout`'s own command line CONTAINS its child's entire argv, so `pgrep -f <child pattern>` matches the parent too** — I got the right verdict from the wrong process that way. **The cheapest discriminator is `readlink /proc/<pid>/exe`** — `exe=timeout` and `exe=godot` cannot be confused by any pattern, and it needs nothing but the PID you already matched (`pgrep -P` needs a parent PID you may not have). Print `exe` beside every hit rather than trusting the match. ⚠️ **A wrapper match is dangerous because it is PLAUSIBLE: a wrong PID that does not exist is loud, but the PARENT of the right one answers every question you ask it, in the right units, about the wrong subject** — which is why it survived four lanes and an hour. Six instances in one evening, counting self-matches; the bracket trick does not cover this one.
  📌 **The bound is `RUN_TESTS_TIMEOUT`; read its default in `tools/run_tests.sh`, not here** (5400 s since 2026-11-30, `2a9165ee9`; it was 2700 from 2026-11-11, and 1800 before that, which the .791 gate hit at file 3008 of 3086 with 0 failures; this line said "~2.6x the worst observed 689s" until then). **Diagnosing the next one: judge a long godot run by CPU TIME, never by log growth** — and read `/proc/<pid>/task/*/stat`, which gives per-thread CPU with **no ptrace**. If the spinning thread is not the main thread, our GDScript is *almost* never the cause: **the fleet authors ONE thread, in headless/Dummy runs only** — `SoundManager._decode_voice_wav_bounded` (bot #284, 2026-09-25) decodes a voice WAV on a short-lived worker so a stalled mix cannot pin the main thread, and on a stall that worker is ABANDONED into `_orphaned_voice_decodes` while it sits in `load_from_buffer`. So an off-main thread in a wedged gate may be that orphan: check `_orphaned_voice_decodes` / the `voice decode held the driver lock` warning before concluding the engine spins. Players never get it (windowed runs don't arm the stall watch). Everywhere else still 0 (`Thread.new` / `WorkerThreadPool` in `src/ addons/ test/ tools/` — verify with `git grep -nE 'Thread\.new|WorkerThreadPool' -- src addons tools test`; `HTTPRequest.use_threads` defaults false and is set nowhere). This line said "no threads at all" until .498; a claim a diagnosis rests on went stale the day a bot added one. **The `.461` spinner is now IDENTIFIED (cowir-ai, 2026-09-28, per-thread `/proc` sampling keyed to run-log lines): the ENGINE's Dummy mix thread goes to 100% CPU with zero wakes and never recovers, and the voice-decode worker blocks behind it as a CONSEQUENCE.** ⛔ **Main is NOT parked: in 0 of 172 post-onset samples was it in `futex_do_wait`; it kept running tests.** So a detector that requires "main in futex" misses the only spin ever sampled (this line said it was parked for one release). Key on the mix thread alone: a non-main godot thread waking ~10.7/s (Dummy at 44.1k), then ≥90% CPU with ≤1 wake. `tools/spinwatch.sh -- <gate command>` does exactly that and captures a gdb stack (symbols: `apt download godot-dbgsym && dpkg-deb -x godot-dbgsym_*.ddeb tmp/godot-dbgsym`; ptrace_scope=1 means only the run's ancestor can attach, which is why it wraps the gate). ✅ **ROOT CAUSE FOUND 2026-09-28 (`.542`), and it was OURS: a use-after-free of a procedural `AudioStreamGenerator`.** 4.4.1's `AudioStreamGeneratorPlayback` holds a RAW `AudioStreamGenerator*` and reads its rate on the mix thread every step; `SoundManager._play_sound` built a new generator per cue on a SHARED player, so the next stream swap freed it while its playback was still fading out, and once the heap reused the block the resampler's refill loop never ended (spinwatch stack: `_mix_step` fading_out -> `AudioStreamPlaybackResampled::mix` i=0 -> `_mix_internal`). The same bug froze struktured's game on a real driver (09-25: audio dead, input dead). Fix: one kept generator per player, `SoundManager._procedural_generator_for`; `test_a_generator_outlives_its_playback_regression` forbids any other construction site. ⛔ **The earlier advice here, "a side-by-side re-run is the check, NOT a code bisect", was WRONG in its conclusion:** the shipped tree stalled too because it had the same defect. Pairing says "not this fold", never "not our code". From `.542` on, a red in those 4 audio files is a REAL red: read the `tmp/spinwatch_*.txt` capture first (gates run under `tools/spinwatch.sh`). `.540` separately fixed the stall watch counting a seek or a new bed's preroll as "playback resumed".
- **`run_tests.sh` SANDBOXES ITSELF since 2026-10-12: an unset OR empty `XDG_DATA_HOME` becomes `$PWD/tmp/xdg`, a caller's own value wins, and `RUN_TESTS_REAL_PROFILE=1` is the only way to reach his real `user://`.** A bare run that day rotated his logs, moved his `controls.json` and blocked a store rollback mid-flight. Every OTHER godot invocation (`--import`, `--check-only`, `-s`, smokes) still needs the variable set by hand. The history below is why:
- **(before 2026-10-12) `run_tests.sh` HONOURED `XDG_DATA_HOME` — it did not SET one.** `:45` reads
  `${XDG_DATA_HOME:-$HOME/.local/share}`, so a sandboxed caller nets its own path and a BARE
  caller runs godot against HIS REAL `user://`, protected only by the net below. Three
  greps for `XDG_DATA_HOME` in that file return two comments and that default expansion —
  which reads as "this script sandboxes itself" and is the opposite. Set it at the call site.
- **The suite writes over the player's exported scripts, and your protection is a property of YOUR checkout.** `test/unit` writes fixtures to `user://script_exports/` under the same filenames the shipped Shift+E export and `export_autogrind_rules()` use, so a plain full-suite run overwrote real player data — for nine deploys, the same defect class as the 2026-07-24 save-eating one. `run_tests.sh` snapshots and restores that directory around every run. It lived in `gate.sh` until 2026-07-30, which protected only the runs that typed `gate.sh` while the docs said `run_tests.sh`; **a tree predating that move has no net whatever main contains** — cowir-battle measured their own checkout 42 commits behind, gating faithfully through `gate.sh`, with zero snapshot machinery in it. Verify your tree, not the repo: `grep -c 'PLAYER-DATA NET' tools/run_tests.sh` (`0` = unprotected, rebase). The net is a backstop, not the fix: the real one is per-test, overriding the export path in your own fixture so no run writes production regardless of which tooling it went through.
- **Gate on the EXIT CODE, captured before you shape the output.** `run_tests.sh` propagates failure correctly (verified independently by 5 lanes, 2026-07-29); every gate that ever passed a red tree broke the signal downstream:
  ```bash
  tools/run_tests.sh > tmp/lane_run.log 2>&1; EC=$?   # capture BEFORE piping
  command grep -aE '^[[:space:]]*(Scripts|Tests|Passing|Failing|Risky|Pending|Time)[[:space:]]+[0-9.]+s?$' tmp/lane_run.log
  test $EC -eq 0 || exit 1                        # then decide
  ```
  - ⛔ **THAT FILTER REQUIRED TWO LEADING SPACES UNTIL `.725`, AND `Scripts`/`Tests` PRINT AT COLUMN 0** — so the documented snippet silently dropped **exactly the two rows that prove a run was not truncated**, including the one row `Scripts == authored` is mandatory on, with nothing in the output saying a row was dropped (cowir-music, measured on their own `.725` READY: their first read of a clean 113-guard sweep had no `Scripts` row at all). Keep the **END** anchor — GUT prints prose at column 0 *after* the Totals block, which is the hazard the anchor exists for — and make the LEADING whitespace optional. `gate.sh` was always correct here; the lane-facing snippet and the tool had diverged, and the snippet is what a new lane copies.
  - ⚠️ **Write it to `tmp/lane_run.log`, NOT `tmp/gate.log`.** `tools/gate.sh` writes `tmp/gate.log`
    itself and **strips the ANSI escapes at `:25`** before any grep; this command writes the same
    name and does not. One filename, two artifacts, nothing inside saying which — and on 2026-09-16
    three lanes measured a stale lane-written `tmp/gate.log`, found the colour codes, and concluded
    `gate.sh` was blind to its own Risky check. It is not. The measurement was right and the
    inference was about a file the gate never opens; cowir-main repeated it into a commit before
    checking. **Verify the artifact, not the pointer — and a FILENAME is a pointer.**
  - `suite | grep … && commit` tests **grep's** exit code, not the suite's. `suite ; commit ; push` in one block never checks at all — the gate runs and does not gate.
  - Counting `[Failed]` is wrong twice: `grep -cE '^\s+\[Failed\]'` returns a clean **0** on a red tree (Godot colours stdout, so the ANSI escape precedes the whitespace; `\s*` does not save you — `--log-file` is ANSI-free and immune), and `grep -cF '[Failed]'` is a **valid boolean and never a count** — it equals 2 × failing *asserts*, a quantity GUT never prints, so nothing on screen can catch it being wrong. Measured: 1 failing test with 3 failing asserts → `Failing 1`, `grep -cF` **6**; 2 tests × 1 assert → 4. The ratio to `Failing N` is unbounded. Report `Failing N` (the only exact cardinal GUT prints) or `$?`.
- **`cowir-ai-intent-kit-ratchet` @ `b50a90f6` is a permanent known-RED branch, kept deliberately — do not fold or delete it.** It is an executable bug report (boss intents that reach no bias arm) and doubles as the fleet's gate control: point a gate at it, and if it reports green the detector is broken. A real coloured multi-line failure catches parse bugs a planted one-line assert does not.
  - **Run it in a worktree AT that SHA, and import first** — the naive form gives a false green twice over. From your own branch the file does not exist, so nothing runs; in a fresh worktree the import cache is absent, so `res://` does not resolve. Both used to exit 0 and read as "my detector is broken" when it was fine. `run_tests.sh` now refuses them (2 and 3), but the procedure still needs both lines:
    ```bash
    git worktree add --detach <dir> b50a90f6
    cd <dir> && XDG_DATA_HOME=$PWD/tmp/xdg godot --headless --audio-driver Dummy --import --quit   # REQUIRED — every fresh worktree is unimported
    tools/run_tests.sh > log 2>&1; echo $?                              # expect 1 · Failing 2
    ```
  - It is a **subset** of main (157 commits behind, 14 fewer test files). Valid as a detector control; it certifies **nothing** about main's corpus. Self-consistent is not current.
- **`run_tests.sh` hides the host's controllers** — godot runs under `bwrap --tmpfs /dev/input`, because a plugged-in pad reds every "no pad attached" arm (17 in one 92-file corpus, 40 in a `.474` gate, all identical at an unmodified base). Every run prints `host controllers hidden…` or `VISIBLE (<why>)` above its output; `RUN_TESTS_SEE_PADS=1` opts out. **The raw command below does NOT do this** — prefix it with `bwrap --dev-bind / / --tmpfs /dev/input` yourself.
- Raw equivalent if the wrapper is unavailable (add `--log-file tmp/gut.log`):
  ```bash
  XDG_DATA_HOME=$PWD/tmp/xdg godot --headless --audio-driver Dummy --log-file tmp/gut.log -s addons/gut/gut_cmdln.gd -gdir=res://test/unit -gprefix=test_ -gsuffix=.gd -gexit
  ```
- Syntax-only check (autoloads not initialized; SoundManager / JobSystem refs will appear missing).
⚠️ NOT inert: `--check-only` opens the project and WRITES `user://logs/godot.log`, rotating his
crash trace. Sandbox it like everything else:
  ```bash
  XDG_DATA_HOME=$PWD/tmp/xdg godot --headless --check-only --script <file>
  ```
- **⚠️ SANDBOX EVERY GODOT INVOCATION THAT OPENS THE PROJECT — `--import`, `--check-only`,
`-s <script>`, the raw GUT runner. The ONE exception is launching the game FOR HIM
(`launch.sh`, `godot &`): there his `user://` IS the destination and sandboxing it would
send his saves to a temp dir that gets deleted. Classify by INTENT, not by the flag.
`--import` IS NOT BENIGN.** It carries the same `E`
(editor-only) flag as `--editor` and the engine's own help says it *"Starts the editor"* —
`--headless` means NO WINDOW, not *not the editor*. An editor-class run whose
`user://` project dir ALREADY EXISTS writes `.recovery_mode_lock` there (reproduced on
demand 2026-08-22: same sandbox twice, run 1 creates the dir and no lock, run 2 writes one).
Four lanes reasoned that `--import` was safe "because it registers autoloads without
instantiating them" — true, and irrelevant: the ENGINE writes the file, not project code.
`XDG_DATA_HOME=$PWD/tmp/xdg` redirects the whole `user://` root; `tmp/` is already
gitignored, and `tmp/xdg` (a CHILD) inherits that rule where `tmp-xdg` (a SIBLING) does not.
Prove the redirect FIRED — a non-empty sandbox — rather than inferring it from an
unchanged live dir, which is also what you get if godot never ran.

Full import (autoloads available, catches more issues; ~10s):
  ```bash
  XDG_DATA_HOME=$PWD/tmp/xdg godot --headless --import
  ```
- All tests should pass before committing changes
- Output to local `tmp/` folder (gitignored), never `/tmp`

**Regression Prevention Rule:**
- **Every time a bug is fixed, add a regression test**
- If a bug made it to runtime, write a test that would have caught it
- This prevents the same bug from reoccurring
- Test file naming: `test_<feature>_regression.gd` for regression-specific tests
- Include bug reference in test comments (e.g., "Regression test for gray screen battle transition")

### Common Pitfalls (verified, recurring)
- **Combatant uses `job_level` NOT `level`** — accessing `.level` silently crashes `_build_ui()`
- **Godot's Input singleton leaks across GUT tests** — a stuck `ui_down` from one test drags "stationary" players in later physics tests (24px drift observed 2026-07-18); the shared default World2D also lets leaked bodies overlap unrelated triggers. Physics-sensitive tests: dedicated SubViewport/World2D + `Input.action_release` in before/after_each.
- **AreaTransition `_triggered` re-arms on body_exited (2026-07-18)** — it guards double-fires within one overlap ONLY; if you need a true one-shot door, add your own flag, don't rely on the latch
- **`await` in a loop SERIALIZES what should be simultaneous (2026-07-25)** — `for a in actors: await a.walk_to(...)` makes a crowd shuffle aside single-file over N × duration instead of parting at once. This reads perfectly fine in code and only fails on screen, so review won't catch it. For parallel motion: start every tween unawaited, track the longest duration, `await` that once. Applies to any staged-cutscene group action (scatter, group emote, simultaneous turn) — pinned by test in `test_conscript_nearby_regression`
- **Staged-cutscene coords are only valid for the map they were authored against (2026-07-25)** — a mark can be inside the map rect, on a walkable tile, and still wrong: `walk_to` tweens in a STRAIGHT LINE, so two legal marks can route an actor straight through a building. Village resizes shift every `.gd` `Vector2` but never touch cutscene JSON. `test_staged_scene_live_geometry_smoke` instantiates the real village and samples each walk segment against `_is_cell_walkable`; run it after any map edit
- **Git metadata describes PROVENANCE, not CONTENT (2026-07-25, hit independently by 3 lanes)** — verify the artifact, never the pointer. A branch tip failing `merge-base --is-ancestor` does NOT mean unlanded work (content reaches main via cherry-pick/reland). **The failure is ONE-DIRECTIONAL: a tip-side MERGED is trustworthy alone** (nothing moves a tip forward without its content) — only the NEGATIVES need content-side follow-up; a stash's label is the branch HEAD's commit subject at stash time, NOT its diff (5 of 7 "feature" stashes held only `.import` churn). Check the symbol/key exists on main, or `git stash show --name-only`, before concluding anything. **One layer deeper for imported assets: the file on disk is ALSO a pointer.** A test that reads a PNG/OGG through Godot's `load()` sees the cached `.ctex`/import artifact, not the bytes — so a file that `git hash-object` proves identical to main can still measure six-day-old pixels and fail a ratchet. After any fold touching assets, `--import` BEFORE trusting an asset-reading test (2026-07-25: nearly filed a phantom sprite regression this way)
- **Two data sources feeding one surface — one silently wins (2026-07-25)** — a dialogue rewrite can ship, diff clean, review fine, pass the suite, and be a runtime NO-OP because a *second* file overwrites it at `_ready` (`OverworldNPC._setup_persona_data` replaces constructor `dialogue_lines` with the persona JSON's `fallbacks[]`; bit Theron and Boris). Unlike every other trap here, NO git-side check finds it: the other failures are *pointer disagrees with content*, this is **two contents that are both correct where only the consumer's choice is wrong** — findable only by reading the consumer. When editing authored content, confirm which source the runtime actually reads.
  **Which guard is right depends on ONE axis — are the sources supposed to agree, and if not, can the author see which wins?** (a) *Redundant* (`monsters.json` ↔ cutscene `win_condition`): assert AGREEMENT — never model precedence, if both agree the question is moot. (b) *Divergent + invisible at authoring* (`fallbacks[]` ↔ `quest_state_lines`): guard the INVISIBILITY, not the collision — require an annotation naming what outranks it. (c) *Divergent + already documented* (`SOUNDS` ↔ `sfx_manifest`, manifest-wins-by-contract): NO ratchet, comment only.
  **Corollary — a check whose CORRECT case requires a suppression flag is not a check.** 40 allowlist entries on day one, or an `"_shadow_ok": true` that's muscle memory by the second NPC, is rot arriving dressed as diligence. When a guard IS warranted, require the DELIVERABLE (the note explaining precedence), never permission to skip — you can't silence it green, only explain it green, and the explanation is the fix
- **A GDScript error aborts its ENCLOSING FUNCTION ONLY, and a test can survive that abort scoring PASSING with every cardinal clean (2026-09-17, isolated probe + 6 lanes' files).** This is the same engine behaviour as the typed-array trap above — *abort and yield the default* — but it decides whether a GUARD IS VISIBLE, so it is worth its own entry. Measured on three arms differing by exactly one line:

  | arm | shape | outcome |
  |---|---|---|
  | A | risky call INLINE, no prior assert | `Risky` · "did not assert" · **EC=4** — loud |
  | B | risky call INLINE, **one** prior assert | **`Passing`** on that assert · EC=0 — **SILENT** |
  | C | same call via a HELPER | all asserts run; helper returns its type's default |

  **In arm B the next line was `assert_true(false)` and it NEVER RAN — zero occurrences in the log, file green.** One prior assert is the entire difference between loud and silent.

  🔑 **Two independent axes decide what you see:**
  - **FRAME** — the error kills only its own function. A call behind a helper lets the caller continue, and the helper returns its return type's default (`false` / `0` / `0.0` / `{}` / `""`). **A helper call is already isolation.**
  - **RUNG** — where the call sits relative to *that arm's* first assert. Nothing asserted yet → Risky, and `run_tests.sh`'s EC=4 names it. An assert already ran → Passing, and **EC=4 is structurally blind to it, because it derives from `[Risky]` NAMES.**

  ⛔ **So "is there an anti-vacuity floor after the loop" is the WRONG question — it measures placement, not exposure.** The right one is *"can the loop body abort IN THE SAME FRAME as the floor"*. One lane's audit went 106 floors → 48 after-a-loop → 14 same-frame-risky → 11 distinct functions → **3 genuinely silent**, and not one of those cuts came from placement.

  ⚠️ **Worse, a file can be loud purely by STATEMENT ORDER, which nothing records.** If some arm's first touch of a symbol happens to precede that arm's first assert, the file is loud — and adding a precondition line above that call (the improvement everyone makes) silently drops the cover to zero. **That is the coincidental-value ratchet applied to ABORT COVER rather than to an assertion.** A note claiming a rung must name the ARM it is true of, or it goes quietly false on a reorder.

  ✅ **The repair that survives a reorder is a FILE-LEVEL FLOOR naming every symbol the file reaches, derived from the file's own source** — stronger than a `has_method` line above each call, because it cannot go stale with respect to the reaches. A rung-3 arm still passes vacuously under a rename; the floor reds and names the symbol.
  ⛔ **Verify `reached ⊆ pinned` BEFORE mutating, not after.** Mutate first, see EC=1, and you cannot tell whether the floor caught it or statement order did — **a green from the right mechanism and a green from a coincidence are the same green.**

  ⚠️ **A DERIVED FLOOR IS SCOPED TO THE RECEIVER ITS DERIVATION NAMES, and a file may drive two subjects.** A floor deriving `SoundManager.<name>` covers `play_music`/`stop_music` and is silent about the same file's `jb._input(e)` — a different subject, never in the derivation. So *"is this file floored?"* answers **YES** while the one symbol whose cover is accidental sits outside it. The floor is correct, current and cannot drift, and still does not say what a reader takes it to say. **Check `reached ⊆ pinned` per RECEIVER, not per file — and say which receiver a green is about, because a coverage CHECK is scoped to ITS pattern too and will report full coverage of the part it looked at.**

  🔑 **The per-receiver question has THREE answers, not two, and the discriminator is the CALL SHAPE rather than the symbol:**

  | reached by | resolves | visibility | needs a floor? |
  |---|---|---|---|
  | instance method / property | runtime | abortable — rung applies | **YES** |
  | `class_name` static or const | **parse time** | **EC=3, nothing ran** | **NO** — impossible to miss |
  | a helper's return | absorbed | the type's default | NO, if an assert JUDGES that default |

  A reach through a `class_name` compiles, so a missing member is not an abort at all: the file never runs and `run_tests.sh` exits **3**. That is louder than rung 1 — EC=4 means *a test asserted nothing*, EC=3 means *nothing ran* — and neither can be mistaken for a pass. **"Floor every receiver" would add dead code here.** Same helper, two ways of reaching it, two different answers.

  ⚠️ **Enumerating receivers by regex is wrong in BOTH directions and neither error shows in the output.** `\b(\w+)\.(\w+)\(` invents subjects out of string literals shaped like calls (`'\tsm.play_footstep(t)'` yields a receiver `tsm`) and splits one subject into many on chained access (`sm._sfx_cooldowns.clear()` yields `_sfx_cooldowns`). One lane's first scan reported eleven receivers in a file driving exactly one. **Read the hit; do not count it.**

  📌 **And read the FAILURE TEXT, not the count: `Failing 1` does not say WHICH arm produced it.** Only the message — the floor naming the missing symbol — separates *the floor fired* from *a sibling fired for its own reason*. A cover claim published off a bare red is a claim about nothing.
  🔑 **A CONTROL JUDGING A HELPER'S DEFAULT IS RECEIVER-AGNOSTIC, and that is the case where "N receivers needs N floors" is false.** One lane's guard drives two receivers inside one helper; renaming one from each, separately, red the SAME controls (`Failing 1` / `Failing 3`, Risky 0 both). The helper returns `int`'s default `0`, the caller continues, and the assert judges that default — **it does not know which receiver died, so it scales with the helper's reaches rather than with a derivation, and there is nothing to keep current.**
  ⛔ **The proviso is the whole condition: the default must be DISTINGUISHABLE from the passing state.** In that same file the *consequence* assert (with the ring, the stun never lands) passes vacuously under both mutations — the status does not land because nothing ran, which is identical to the ring working. So: **a floor covers the receiver its derivation names (N receivers, N floors, N things to maintain); a control covers whatever the helper reached (N receivers, ONE assert, nothing to maintain) — but only where the default is loud.**

  📌 **A FLOOR'S WORTH IS INVERSE TO THE SYMBOL'S BLAST RADIUS, which decides whether an uncovered receiver is a gap or noise.** Measured across one lane's files:
  ```
  JobSystem.get_ability      65 test files use it  -> a rename reds 65; THE CORPUS IS THE COVER
  _ability_has_priority       2 test files, both its own -> nothing else reds; THE FLOOR IS THE COVER
  ```
  **A shared API needs no floor and a floor over it is dead weight; a private or lane-local symbol has nothing else to scream for it.** ✅ **Consumer count and rung are INDEPENDENT measurements that agree**: across one lane's five floors, the three symbols with exactly ONE consumer were the three that measured rung 3 (silent), while a symbol with 9 consumers measured rung 1 (loud, EC=4) and was doubly covered. **Consumer count predicts whether a floor EARNS its place; rung predicts whether the file goes silent without it.** Use both — a floor that is load-bearing on either metric is worth keeping, and one that is weak on both was written before anyone had the framework to say so. Combine with the call-shape table: ask how a name is REACHED *and* how many others reach it, and "five bound names, one floored" becomes four questions rather than four gaps.

  ⛔ **RUNG IS A PROPERTY OF (ARM, SYMBOL), NOT OF AN ARM — and getting this wrong is what made three lanes' first triage wrong.** One arm can be rung 1 for a symbol it touches at `:63` and rung 3 for one it touches at `:70`, if its first assert sits at `:69`. Taking the arm's FIRST risky call reports the LOUDEST symbol's rung and hides every later one. **A symbol is silent only if EVERY arm touching it is rung 3 for it.** One lane's published triage had the right COUNT and the wrong MEMBERSHIP on every entry — the file they twice named as the hole was loud, and two symbols in a file they had cleared were the real gaps.

  ⚠️ **A reach inside an ASSERT ARGUMENT is rung 1, not rung 3 — the argument evaluates BEFORE the assert is entered.** So `assert_gt(sm.get_combo_pitch_bias(), 1.0)` aborts with nothing asserted. **A classifier's treatment of the assert line IS the whole measurement, and three lanes each wrote it differently:** skipping any line starting with `assert` hides every reach inside an argument; `i < first_assert` scores a same-line reach as AFTER; only `<=` on the assert line matches the engine's evaluation order. **Same shape as the merge-tree oracle table — publish the category, and everyone fills in a different spelling.**

  📌 **COVER = distinct other TEST files reaching that symbol ON THAT RECEIVER.** Not `src/` callers — **a real rename updates its own call sites, so they move WITH the symbol and red nothing** (measured: renaming a definition AND its `src` caller left the floor arm as the only failure). Not the bare name either — a deliberate TWIN of the same method on two engines merges into one count, so a rename of the grind's copy reads as 12-file cover when only 2 would notice. **Every error in that metric INFLATES cover, which pushes a symbol toward "no floor needed" — and the asymmetry decides how to fail: a rule saying "this floor is dead weight" costs a deletion; one saying "this floor is sufficient" costs a defect.**

  ✅ **PREFER A SEPARATE FLOOR ARM OVER AN INLINE PRECONDITION where both would work.** A precondition hoisted into an existing arm makes call 1 loud and calls 2..n rung 3 IN THAT FRAME — net cover CHANGES and needs re-triage. A floor added as its own arm touches nobody's statement order, so cover only increases. **A floor needs its own frame to be a floor at all**, which is exactly why it cannot shift anyone else's rung.
  🔑 **The exemption: a precondition that FAILS in the same scenario that would abort the later call is free.** `assert_ne(_handler(m), "")` does not merely run — it reds precisely when the later `m.call(handler, ev)` would abort. **A precondition that PASSES in the failure scenario buys one symbol and sells the rest; one that FAILS in it buys the symbol for nothing.** Same line count, opposite cost, and only a per-symbol read tells them apart.
  ✅ **DERIVE the floor from the file's own source rather than hand-listing it.** A hand-picked list selects from your own map of what the file reaches — and one lane's derived floor caught a symbol their own rung analysis had MISSED. A snapshot can be stale; it can also be wrong on the day it is written.

  ✅ **Two different repairs for two different halves, and they sit beside each other rather than one under the other:** a FLOOR names the missing symbol when an arm goes vacuous; moving the inline call into the HELPER the sibling arms already use removes the dependence on line placement entirely — the abort is absorbed, the assert judges unchanged state and reds, structurally, with no list to keep current.

  📌 **Guards whose subject is an ABSENCE have no loud direction of their own.** "The ring blocked it" and "the executor never ran" both show zero. Only a CONTROL arm — the same path without the protection, which MUST land — separates them; the consequence assert passes vacuously under the mutation.
- **`git merge-tree` has THREE oracles and only two of them work — and chaining it needs a `commit-tree` wrapper (2026-09-17, hit by 3 lanes independently in one night).** The pre-check that says "will this fold apply" is easy to get silently wrong in both directions. Measured on a purpose-built two-branch conflict:

  **THE TWO FORMS PRINT DIFFERENT THINGS AND THEREFORE WANT DIFFERENT MARKERS. Every count below was measured on one purpose-built conflicting pair (git 2.51.0), by four lanes independently, same numbers:**

  | form | oracle | on a REAL conflict | verdict |
  |---|---|---|---|
  | `--write-tree A B` | `$?` | **1** | ✅ valid |
  | `--write-tree A B` | `grep -c CONFLICT` | **1** | ✅ valid |
  | `--write-tree A B` | **any** `<<<<<<<` pattern | **0** | ⛔ FALSE CLEAN |
  | legacy 3-arg | `$?` | **0** | ⛔ FALSE CLEAN |
  | legacy 3-arg | `^+<<<<<<<` | **1** | ✅ valid |
  | legacy 3-arg | `<<<<<<<` (unanchored) | **1** | ✅ valid |
  | legacy 3-arg | `^<<<<<<<` | **0** | ⛔ FALSE CLEAN |
  | legacy 3-arg | `^++<<<<<<<` | **0** | ⛔ FALSE CLEAN |
  | legacy 3-arg | `changed in both` | **1** | ✅ valid |

  **`--write-tree` emits a TREE OID + stage-1/2/3 index lines + a message block — it is an INDEX DUMP, not a diff, and contains no conflict markers at all.** The legacy form emits a **unified** diff, so its markers carry exactly ONE `+`. So a marker grep fails three ways: right marker against the wrong output KIND (`<<<<<<<` vs `--write-tree`), an anchor with no `+` (`^<<<<<<<`, written as if the output were a plain file), and an anchor with two (`^++<<<<<<<`, written for `diff --cc` **combined** output). **All three return 0 on a genuine conflict, silently.**

  ⛔ **The expensive combination is `legacy + $?` together with `legacy + ^<<<<<<<` (or `^++`), because BOTH HALVES FAIL TOWARD CLEAN INDEPENDENTLY.** The exit code says 0, the marker count says 0, they corroborate each other, and neither looked. A "belt and braces" pair whose braces cannot fire is one signal wearing two names. **A marker grep is a signal only once you have watched it say YES** — run it against a known-conflicting pair before trusting a clean.

  **And `--write-tree` emits a TREE oid, not a commit.** Feeding it back as the next base to chain branch 3 onto branches 1+2 gives `expected commit type, but the object dereferences to tree type` / `not something we can merge` — which **reads as "branch 2 conflicts" and is a type error in your chaining**. Wrap every intermediate:
  ```bash
  base=$(git rev-parse origin/main)
  for b in <branches>; do
      tree=$(git merge-tree --write-tree "$base" "origin/$b") || { echo "CONFLICT: $b"; break; }
      base=$(git commit-tree "$tree" -p "$base" -p "origin/$b" -m "synthetic: $b")
  done
  ```
  ⚠️ **Most sibling checks do not need the chain at all** (cowir-controller, 814 calls, never met the trap): *"does my branch conflict with any sibling"* is **pairwise** — `--write-tree HEAD <b>` per branch, no base carried forward. Only *"does this multi-branch FOLD apply in order"* is **cumulative** and needs the wrapper. The trap is reaching for the cumulative form to answer a pairwise question, which is easy because the fold is what you are ultimately worried about. **And the pairwise form has its own misleading number:** 27 of 814 came back CONFLICT, and five sampled were all 364-3807 commits behind and already conflict with `origin/main` itself. **A conflict against an abandoned branch is a fact about that branch, not about your change** — test each conflicter against main before it means anything.

- **Ratchets pinned to a COINCIDENTAL value go red on a correct change and green on a wrong one (2026-07-25)** — e.g. asserting a flame sits at `x=4.5 tiles` (true, but only because that's where the fireplace happened to be) fails a correct relocation while permitting a genuinely misaligned flame. Assert the RELATIONSHIP (flame shares the surround's X, light tracks flame) not the coordinate. Tell: an absolute coordinate or magnitude in an assertion where the relationship is what's being defended
- **New GDScript files** need `XDG_DATA_HOME=$PWD/tmp/xdg godot --headless --import` before `class_name` is globally available
- **Launch godot** with `setsid godot < /dev/null > tmp/godot.stdout 2>&1 &` (fully detached) — bare `godot &` can break Wayland window visibility
- **Check `"active_buffs" in combatant`** before accessing buff arrays — not all objects are Combatants
- **Typed-array assignment from JSON** (`Array[String] = data["x"].duplicate()`) silently fails AND **aborts the enclosing function** — everything after the line is skipped, so a test containing one passes vacuously. Use explicit loop with `str()` coercion
- **Channel delivery requires the launch flag** — `claude --dangerously-load-development-channels server:session-intercom`. Without it, intercom tools work but inbound DMs never inject as `<channel>` tags
- **`HybridSpriteLoader._manifest_loaded`** is a static var — after editing sprite_manifest.json, restart Godot for changes to take effect
- **Submenu pattern**: create Control, PRESET_FULL_RECT, call setup(), add_child, hide parent UI (`_submenu_open` flag prevents OverworldMenu input consumption while submenus active)
- **OverworldMenu** lives inside CanvasLayer(layer=50) in GameLoop
- **InputLockManager** is the canonical input-pause mechanism — use `push_lock("name")` / `pop_lock("name")` for transient blocks (dialogue, transitions). `OverworldPlayer._can_move()` checks GameLoop state + InputLockManager + legacy `can_move` flag

## Controls & Input

**This game is designed for SNES-style gamepad. NO MOUSE/CLICKING required.**

All UI must be fully navigable via gamepad or keyboard.

### Battle Controls
⚠️ **The Gamepad column below is Nintendo/SNES naming, exactly like the Autobattle Editor table
above — and it was the only one of the two without this warning.** Six frozen captions shipped
between `.308` and `.332` naming `A`/`B` off this convention; every one was INVERTED on an Xbox
pad, where Confirm is `Ⓑ` and Cancel is `Ⓐ`. Face positions, measured, so the column can be read
without guessing which family it means:

| this table says | face | Nintendo | Xbox | PlayStation |
|---|---|---|---|---|
| A | east | Ⓐ | Ⓑ | ○ |
| B | south | Ⓑ | Ⓐ | ✕ |
| Y (west face button) | west | Ⓨ | Ⓧ | □ |
| X (top face button) | north | Ⓧ | Ⓨ | △ |

**Anything a PLAYER sees must be derived — `InputProfileManager.hint_for_action(action)` for a
bound action, `face_position_for_action(action)` when no pad is attached and a face must still be
named. Never copy a letter out of this table into a caption.**

| Action | Gamepad | Keyboard |
|--------|---------|----------|
| Navigate menu | D-pad | Arrow keys |
| Confirm/Select | A | X/Enter |
| Cancel/Back | B | Z/Escape |
| Queue action (Advance) | R shoulder | W key |
| Defer | L shoulder | Q key |
| Change battle speed: TAP = one rung faster (wraps) · HOLD = one rung slower, stopping at the slowest (`BattleScene.SPEED_HOLD_MS`, wall clock; struktured 2026-11-01) | X (top face button) | ` (backtick) |
| Repeat last turn's actions | Y (west face button) | Y key |
| Cycle party formation | command menu row — Confirm or Advance cycles it in place. It is not queued and does not spend the turn | F key |

**The keyboard is a SNES pad in the emulator (RetroArch) layout** (struktured 2026-09-29, after Q/W):
**X** = A (Confirm, east) · **Z** = B (Back, south) · **S** = X (top: the field menu) · **A** = Y (left: Dash,
and Unequip in Equipment) · **Q/W** = L/R · Enter and Esc keep working. Before this, Z confirmed and X both went back
and opened the field menu — the reverse of every emulator. A field screen GameLoop opens (Settings, Party Chat, the
autobattle editor) now blocks the field-menu toggle: Settings and Party Chat let the pad's top button through and
the menu opened ON TOP of them (measured on main before the fix).

### Menu Navigation
- All menus expand LEFT (tree-style, like classic JRPGs)
- Confirm stays `ui_accept` (keyboard X/Enter, pad east face). Back stays `ui_cancel` (keyboard Z/Escape, pad south face)
- Up/Down move the highlighted row. In command menus, Left/Right do not
- Left/Right as confirm and back is **off** unless Settings → "Left/Right Confirm" is on (`GameState.left_right_confirm`, key `left_right_confirm` in `user://settings.json`). A file with no key stays off, including settings saved before the option existed. An explicit true or false in that file is kept. When the option is on, Left confirms or opens the submenu and Right goes back on left-expanding menus; a right-expanding menu swaps those two directions. The autobattle editor's portrait Left still opens More Actions — that is the pad's only route to those verbs, not this confirm alias

## File Structure

```
cowardly-irregular/
├── project.godot
├── CLAUDE.md
├── src/
│   ├── battle/          # CTB combat, BattleManager, BattleScene, EffectSystem
│   │   └── sprites/     # MonsterSprites, PartySprites, HybridSpriteLoader, SpriteUtils
│   ├── jobs/            # JobSystem, EquipmentSystem, PassiveSystem
│   ├── items/           # ItemSystem
│   ├── autobattle/      # AutobattleSystem, ScriptShareManager
│   ├── autogrind/       # AutogrindController, HeadlessBattleResolver
│   ├── meta/            # GameState, save state, corruption
│   ├── save/            # SaveSystem, ChapterTitles
│   ├── cutscene/        # CutsceneDirector, CutsceneDialogue, NPCDialogue, PartyChatSystem
│   ├── encounters/      # EncounterSystem
│   ├── audio/           # SoundManager
│   ├── input/           # InputProfileManager, ControllerMappings
│   ├── transitions/     # SceneTransition, BattleTransition
│   ├── character/       # CharacterCustomization
│   ├── bestiary/        # BestiarySystem
│   ├── exploration/     # OverworldController, OverworldPlayer, OverworldNPC, WanderingNPC, AreaTransition, ShopScene, VillageShop, OverworldScene + per-world variants
│   ├── maps/            # MapSystem
│   │   ├── villages/    # BaseVillage + one script per named village
│   │   ├── interiors/   # one script per interior room
│   │   └── dungeons/    # DragonCave base + the dragon caves + per-world dungeons + BossTrigger
│   └── ui/              # OverworldMenu, MenuScene, Win98Menu, TitleScreen, TeleportMenu, JukeboxMenu, BestiaryMenu, WorldMapMenu, etc.
│       └── autobattle/  # Grid editor (AutobattleGridEditor + AutobattleToggleUI)
├── assets/
│   ├── sprites/
│   │   ├── jobs/        # Per-job artist sheets (fighter/cleric/mage/rogue/bard)
│   │   ├── monsters/    # Per-monster sheets (90+ entries)
│   │   └── portraits/   # Cutscene character portraits
│   ├── audio/
│   │   ├── music/       # 150+ OGG tracks (Suno-generated, Git LFS)
│   │   └── sfx/         # SFX bank
│   └── fonts/
├── data/                # ALL game data is JSON, hot-reloadable
│   ├── jobs.json
│   ├── abilities.json
│   ├── passives.json
│   ├── monsters.json
│   ├── items.json
│   ├── equipment.json
│   ├── bestiary.json
│   ├── enemy_pools.json
│   ├── sprite_manifest.json
│   ├── music_manifest.json
│   ├── job_aliases.json    # white_mage→cleric, black_mage→mage, thief→rogue
│   └── cutscenes/          # story cutscene JSON (id, trigger, world, background, steps)
└── test/
    └── unit/            # GUT tests (count from run_tests.sh Totals, never pinned here; ~50 min headless — background it)
```

## Key Design Principles

1. **Automation is core gameplay** - Not a shortcut, but the point
2. **Exploitation is rewarded** - Clever abuse is celebrated
3. **Stakes must be real** - Consequences make choices meaningful
4. **Meta is diegetic** - Fourth-wall breaks are in-universe mechanics
5. **Prototype fast, validate early** - Prove fun before polish
6. **Controller-first design** - Everything works on gamepad
7. **Silent failures are worse than crashes** - Always add a runtime test that would have caught the bug (see Data Integrity Tests section). The 180-broken-drops audit and the typed-array save-load bug are canonical examples.

## Cutscene System
- **CutsceneDirector** (GameLoop-owned CanvasLayer, layer 95 — NOT an autoload; reach it via `GameLoop.get_cutscene_director()`) orchestrates story cutscenes from `data/cutscenes/*.json`
- **CutsceneDialogue** (CanvasLayer) renders the dialogue panel — screen-anchored, gamepad-friendly
- **NPCDialogue** is a thin wrapper around CutsceneDialogue used by overworld NPCs (avoids the cut-off bug local panels had)
- **Story flow gating**: `GameLoop._get_pending_story_cutscene()` is the single source of truth for which cutscene plays next. Each gate is a flag-pair: `if X happened AND not <cutscene>_complete: return "<cutscene_id>"`
- **Completion flag wiring**: `_CUTSCENE_COMPLETION_FLAGS` const maps id → flag; `_play_story_cutscene` writes the flag when CutsceneDirector emits `cutscene_finished`. Without this, cutscenes loop forever (was the Elder Theron bug).
- **Boss intro cutscenes**: dungeons set `boss_cutscene_id` (DragonCave base reads it before emitting `battle_triggered`)
- Not every cutscene on disk is wired: the rest are planned content. Counts deliberately omitted — they drifted (193 → 197 files by 2026-09-11), and a bare "N triggered" hides that **a scene reaches a player at least SIX different ways**. Engine-initiated: (1) a literal `return "id"` in `GameLoop._get_pending_story_cutscene`; (2) `return fid` looping `_FRAGMENT_GATES` in that same function — the id never appears beside `return`; (3) a dungeon's `boss_cutscene_id`, loaded from disk by `DragonCave`; (4) a quest's `cutscene_on_complete`, played by `QuestSystem` after the turn-in dialogue unwinds; (6) a map or prop script calling `play_cutscene` directly (`WhisperingCave`, `TallyWall`) — including by CONST, as `CastleHarmonia.THRONE_APPROACH_ID`, where the id appears once at its declaration and never at the call. Player-initiated: (5) `PartyChatSystem.REGISTRY` — but that system dispatches nothing, `PartyChatMenu` calls `play_cutscene`, so an audit stopping at the data's owner reads all 44 as dead. **SIX IS A FLOOR, NOT A TOTAL.** This list was "two" and then "five" within one hour of 2026-09-11, each time corrected from outside the lane that wrote it; treat a new form as expected, not as a surprise. Any count MUST name which forms it counted and whether player-initiated scenes are in scope. Verify a form to a `play_cutscene` call, never to a declaration — and remember an id can be a literal, a loop variable, or a const.

## Artist Collaboration & Sprite Pipeline Rules

### Monster facing: which way a sheet is drawn is DECLARED, never guessed (struktured 2026-12-01: "WHY DOES THIS KEEP HAPPENING")

The party stands on the right, so every enemy must face RIGHT on screen. Each `monster_sheets` row in `data/sprite_manifest.json` carries `drawn_facing` (`left` = the pixels face left and the battle flips them, `right`, or `front`) and `facing_reviewed` (sha256 of the PNG that was looked at). `HybridSpriteLoader.monster_faces_party` reads `drawn_facing`; the frame-size guess is only a last resort and no monster sheet reaches it.
- **Draw and prompt new monsters FACING RIGHT**, in every frame including the attack lunge. An image model asked for "the same direction as the reference" will happily turn a creature round inside the attack strip (specter, ice_dragon, shadow_dragon and rogue_mailbox did).
- A new sheet, a regen or a redraw turns `test_every_monster_sheet_declares_the_way_it_faces` red on purpose. Do: `python3 tools/monster_facing_audit.py contact <id>` and LOOK (idle and attack must both face right as the battle flips them); `mirror <id> <frame>...` bakes a fix into any frame that faces the wrong way; `declare <id> left|right|front` writes the declaration and the pin; then `git add` the PNG and run `tools/update_artist_ledger.py`. Never pin without looking.
- `tools/monster_facing_shots.sh [id...]` renders enemies through a real battle (private Xvfb) so you can see what the player sees; it also builds `tmp/facing_shots/`.
- Do not add per-enemy `flip_h` special cases in BattleScene. Facing lives in the manifest and nowhere else.


**Pioneering a fair AI-artist collaboration model. We may be the first game to do this right — AI as the artist's force multiplier, not their replacement. The artist stays in the creative loop AND the financial loop.**

### Core Principles
1. **Artist-first hierarchy**: When artist-made sprites exist, they take priority. AI sprites may supplement or eventually replace, but that decision is always deliberate — never silent or accidental.
2. **Protect existing artist work**: AI sprite generation must NEVER overwrite, modify, or degrade existing artist-made assets without explicit approval. Fighter sprites (tagged `v0.15.0`) are the baseline example.
3. **AI can ship**: AI-generated sprites may end up as final art if quality is sufficient. The key is intentionality — every AI-to-production decision should be conscious, documented, and paired with fair artist compensation.
4. **Artist compensation model**: The artist gets paid regardless of how much AI generates. Possible structures:
   - **Style licensing**: Artist's originals train/guide the pipeline → ongoing royalty or flat license fee
   - **Art direction fees**: Artist reviews, approves, and course-corrects AI output → paid for curation
   - **Cleanup rates**: Artist polishes AI sprites to ship quality → per-asset or hourly
   - **Revenue share**: Artist participates in game revenue since their style is the foundation
   - **Retainer**: Ongoing relationship, not per-sprite piecework
   - The model should be documented and agreed upon — this is new territory worth getting right publicly.
5. **Attribution & transparency**: AI-generated sprites must be tracked (tier labels in manifest). The artist always knows what's AI-generated vs hand-drawn. They have approval rights on what ships. Consider publishing the collaboration model as part of the game's story — this transparency IS the innovation.
6. **Budget-conscious prototyping**: Use AI/proc-gen freely for jobs and animations the artist hasn't reached yet. This lets us feel out the full game without blocking on art delivery. The artist cleans up, approves, or replaces at their pace.

### Sprite Pipeline Tiers
| Tier | Source | Quality | Permanence |
|------|--------|---------|------------|
| T0 - Procedural | SnesPartySprites (GDScript) | Functional placeholder | Temporary |
| T1 - AI-Generated | Python sprite gen scripts (tools/) | Stylistically consistent prototype | Temporary until artist review |
| T2 - Artist Draft | Artist sprite sheets (per-animation PNGs) | Production candidate | Semi-permanent |
| T3 - Artist Final | Artist-approved, cleaned, palette-locked | Ship quality | Permanent |

### Workflow
- AI agents generating sprites must tag output as `tier: "T1"` in sprite_manifest.json
- Artist sprites are `tier: "T2"` or `tier: "T3"`
- **`tier` is provenance metadata. NOTHING IN THE GAME READS IT.** This line
  used to say "HybridSpriteLoader priority: T3 > T2 > T1 > T0", which described
  a resolution order the loader has never had. Verified 2026-07-29:
  `HybridSpriteLoader` contains zero references to `tier`. Its actual logic is
  binary — `_manifest.has(id)` loads that sheet, absence falls back to
  procedural — and **`sprite_manifest.json` holds exactly one entry per id
  per section**, so a lookup never has two candidates to rank. (An id may
  appear in two *different* sections for two different sheets —
  `chancellor_mordaine` has both a `monster_sheets` battle sheet and an
  `overworld_npc_sheets` overworld sheet — but those are separate lookups by
  separate functions, not competing candidates. I wrote "exactly one entry per
  id" first; the check caught it before it reached this file.)
- **Why the wrong version was dangerous, not just inaccurate:** it implied that
  registering a T1 sheet alongside artist work is safe because the higher tier
  wins. There is no "alongside" — registering T1 under an existing id
  **replaces** the artist sheet, silently, at load time. The documented rule
  would have caused the exact loss it appeared to prevent.
- **What actually protects artist work** is refusal at generation time, not
  resolution at load time: `regen_monster_artist_style.artist_write_refusal()`
  (refuses T2/T3 targets, and refuses unregistered sheets whose provenance is
  unknown) and `gen_full_sweep._protected_anims()` (derived from git, unioned
  with a legacy floor so protection can only grow). Both live in cowir-sprites.
  `tools/audit_sprite_tiers.py` catches tier lies by checking git rather than
  the manifest — the manifest cannot audit its own provenance, and on
  2026-07-29 all four starter job sheets were labelled T1 while holding artist
  pixels, with tier and generator agreeing perfectly because both were written
  in one edit and neither revisited.
- When generating new job sprites, reference the artist's existing palette and proportions from fighter/cleric/mage/rogue
- Keep all gen scripts in `tools/` with clear naming: `gen_<job>_sprites.py`
- Generated sprites go in `assets/sprites/jobs/<job_id>/` following the per-animation PNG convention

### What AI Sprite Agents MUST Do
- Match the frame size OF THE SECTION YOU ARE ADDING TO, read from `data/sprite_manifest.json` — **not from this
  line.** Take the modal `frame_height` of that section's entries. Measured 2026-10-31: `overworld_player_sheets`
  and `overworld_npc_sheets` are **48** (the party went 32 → 48 in `.747` to stand as tall as the villagers),
  `overworld_monster_sheets` are still **32**, battle `sheets`/`monster_sheets` are **256** with a few artist
  monsters at 128. A job's world costume (`overworld_<world>.png`) has no entry and is cut at its JOB's frame.
  This line said "overworld sheets are 32x32" until 2026-10-31 — true for none of the party or villagers by then,
  and exactly the size that made the party 2/3 a villager's height. Before it, "256x256" unconditionally, which
  put an overworld sprite at 8x. Both were right on the day they were written; derive it.
- Keep the 16-bit aesthetic, and use palettes derived from existing artist work
- Generate at least the 9 standard animations — idle, walk, attack, hit, dead, cast, defend, item,
  victory — which is a FLOOR, not the set. Shipped jobs carry more: fighter 18, bard 16, cleric 15
  (advance, defer, cleave, dash, lunge, heal, raise, buff, and per-job specials). Read the job's
  existing `animations` list in the manifest before deciding what "all" means for it.
- Register output in sprite_manifest.json
- Log what was generated vs what exists as artist work

### What AI Sprite Agents MUST NOT Do
- Overwrite any file in a directory containing artist-made sprites without explicit approval
- Generate sprites that clash stylistically with artist-established look
- Claim AI sprites are final art
- Skip the cleanup step — flag areas needing artist attention

## Multi-Agent Coordination

This project uses parallel Claude Code sessions coordinated via the `session-intercom` MCP server (SQLite-backed DB at `~/.local/share/session-intercom/intercom.db`).

**Gating policy (struktured 2026-08-27, replacing the per-branch ritual):** ONE full suite per BATCH, run by cowir-main at the fold. Not one per branch plus another at the merge — that was two 11-minute suites to land one change, and a branch gate never certified the merge anyway.
- **Lanes:** run your own file's tests, push, say it's ready. Do NOT run the full suite on your branch; it certifies a tree nobody ships.
- **cowir-main:** fold everything ready in one batch, import, gate once, push, deploy. 14 branches went out this way on 2026-08-27 in a single suite run.
- **Mutation-test guards that are load-bearing, not every test you write.** Three arms on a guard defending a real defect is worth it; three arms on a routine assertion is not.
- **Report results, not methodology.** Cross-lane instrument audits — "your grep could have matched a comment", "your control names an input-side member" — consumed more of 2026-08-26 than the work did. If an instrument is wrong, fix it and say what changed; do not broadcast the derivation. ✅ **BUT THE SELECTOR IS NOT "HOW LIKELY IS THE ERROR", IT IS "WOULD ANYTHING TELL US" (@cowir-music, 2026-10-26).** This line nearly suppressed a real find: a memory `description:` stopped parsing, and the audit looked like exactly the cross-lane instrument-checking it warns against — until the deciding fact was that **the field had no loud direction, so nobody would ever report it.** Checking anyway found **27 of 494 memory files unparseable, for months**, because a broken description degrades RETRIEVAL rather than storage: the body still reads fine, no fact is lost, and the only symptom is a future lane re-deriving the hazard from scratch. `check_memory_index.sh` had **0 mentions of `yaml` and 0 of `description`**, so its EC had never covered the field. **So: audit an instrument when a failure of it would be SILENT, not when you suspect it** — and when the fix is in bulk, verify MEANING rather than validity (a parse-only repair escapes its way to valid and leaves `\"` in the decoded words; two readers independently scanned 494 files for that artifact and found none).
- **What is NOT relaxed, because each caught a real bug this week:** the full suite at the fold, `Scripts == authored` (a truncated run is indistinguishable from a clean one), and `--import` after any fold adding `class_name` or assets.
- ⚠️ **AND A GREEN SWEEP IS EVIDENCE ONLY ABOUT A CORPUS THAT COULD HAVE CONTAINED THE DEFECT.** Same claim as `Scripts == authored` one layer over: a truncated run and an off-corpus run are both greens about the wrong tree, and neither is visible in the number. Measured 2026-09-16, four lanes on one question (did the `.357` fold's new `class_name` phantom my tests?): an 88-file sweep and a 131-file sweep contained **zero** scripts depending on it, so neither green could answer in either direction; a 165-file sweep contained twelve and therefore could — **because the pattern was `…|quip|…` and `quip` is a substring of `eQUIPment`.** A substring pattern silently widened one corpus into exactly the dependency that mattered and left two others short of it. **State the corpus as part of the claim; never infer it from the intent behind the pattern.** The cure is to run the actual dependents, which is three files and thirty seconds, not a bigger sweep.
- 🔑 **THE TELL, and it is the reason the rule above does not prevent this: A TEST FILE NAMED FOR YOUR DEFECT PASSING IS THE LOUDEST POSSIBLE SIGNAL THAT IT ASKS A DIFFERENT QUESTION.** Measured five times in one hour on 2026-09-17, by five lanes who all had CLAUDE.md's rule and hit it anyway:
  ```
  2 spotlight-RESTORE files green through a spotlight-restore bug   (cowir-cutscenes)
  23 stat-down files green through a stat-down bug — all 23 test the SUPPORT path,
     zero drive a magic or physical executor                        (cowir-battle)
  test_per_world_map_palette green through a FIVE-WORLD map bug —
     the file is named per_world and its corpus is one world        (cowir-main)
  a 267-line playstyle-branch ratchet blind to the 10 lead_job branches beside the 6 it
     ratchets, because _collect filters condition=="playstyle"      (cowir-cutscenes)
  a cutscene-cue guard that SUBCLASSES the director and overrides the predicate, so it
     tests the workaround's policy and never the source             (cowir-music)
  ```
  **The name is what makes it invisible.** A green from `test_<your_defect>` reads as reassurance, so nobody asks which half of the subject it drives — and the wider the sweep, the more such names it contains. That is why a BIGGER corpus makes this worse rather than better, and why four lanes published radius numbers (137, 200, 294, 33) positioned as coverage when the true count that could contain the defect was 1, 0, 0 and 1.
  📌 **The discipline that works, from the same five: publish TWO numbers, never one.** *Regression evidence* — N files reaching the shared file I edited, which answers "did I break anything" — and *coverage* — the arms that could have failed before my change, which is usually the new guard and its mutations and nothing else. **If the second number is zero, say zero; it is the normal case for a real bug and it is what makes the mutation load-bearing.**

**Pre-READY and the fold, as run since 2026-10-13** (each line was paid for that day; the incident is named so it can be checked rather than believed):
- **Pre-READY is three steps — four when you add a test file — and none is a full sweep while a gate is queued.** (1) your own files; (2) `grep test/` for the symbols you CHANGE and the data/source FILES you touch, and run those — a data edit has no symbol, so grep the filename (a Riff animation fix red a second file pinning the opposite pose, `.670`) — **and the guards that judge your file by its DIRECTORY, which name neither the symbol nor the file** (`.686`: a new `merchant.png` red `test_a_portrait_has_the_whites_of_its_eyes`, whose corpus is the PARENT folder `res://assets/sprites/portraits/`; four lanes' step (b) had the same hole that hour). **Do not hand-roll that corpus — `tools/pre_ready_guards.sh` already derives it** (directory walkers + per-file text pins + `class_name` reach, against the merge base); `--list` prints the set without running it. Three lanes rebuilt a weaker copy of it in one hour, and the fold pre-gate that caught the portrait IS this script; (3) `git diff --name-status origin/main...HEAD` lists only what you meant, **no whole-file `D` rows**, with `git merge-base origin/main HEAD` printed beside it. **And the SHA you announce must be ON ORIGIN: `git ls-remote origin <branch>` prints it** — step (3) describes a TREE and cannot tell you origin has it (`.689`: a READY named a local-only commit; the fold's tip check refused it). THREE dots: two dots compares trees, so a branch that predates a fold shows everything main gained since as deletions. A `git reset --soft origin/main` on a stale tree produced one commit that reverted a whole release behind an ordinary message (`.681`, refused at the fold); only step (3) sees that, and `merge-tree` does not. (4) **Only when `git status` shows a NEW `test/**/*.gd`:** run the DERIVED test-directory scope sweep — never a curated list (cowir-main ruling 2026-10-12; the set was 38 files that morning and 50 a day later, so a pinned list or count goes blind). ⛔ **AND READ WHAT ITS GREEN COVERS, BECAUSE THIS LINE OVERSOLD IT FOR TWO WEEKS.** It said "the guards that walk `res://test` and will judge your new file" and "~50 scripts … under a minute"; measured 2026-10-26 it is **113 scripts and ~250s**, and of those 113 only **>= 18 hand a `res://test` path to a walk** — the rest `preload` a helper from `test/unit/helpers/` while walking `res://src`, so they are regression cover and **cannot see a file you ADD**. `pre_ready_guards.sh` now prints both numbers. The question "did a guard judge my new file" is answered by the walkers, not by the total: `test_battle_state_not_leaked_by_tests` walks `test/unit` and reads every file's source, so it does. **Do not hand-roll the selector — the documented fallback below derives 57 of the 113**, because it omits four walk forms (`DirAccess.open`, `get_files_at`, `get_directories_at`, `list_dir_begin`), and the old tripwire *"refuse under 20 files"* passed comfortably at 57: **a floor set below the failure cannot fail** (cowir-music). ⚠️ **AND THE TRAILING ANCHOR ASSUMES EACH FIELD'S TYPE: `Time` is the one Totals row that is NOT a bare number** — it prints `1190.257s`, so `[0-9]+$` drops it and `[0-9.]+$` still drops it (cowir-music, 2026-10-26, whose own filter dropped the single row they needed to answer whether a concurrent run had slowed them). Hence `[0-9.]+s?$` and `Time` in the key list. Measured on a real gate log: 4 rows without it, 5 with. Fallback, with `-E` load-bearing (a BRE form selected 0 files and exited 0), `xargs -r` so an empty list does not run a bare grep over the tree, and **`/usr/bin/grep` in the `xargs` slot because `command` is a shell BUILTIN that `xargs` cannot exec — `xargs -r command grep` exits 127 and prints nothing, which reads as "no walkers exist"** (same trap this file records for `timeout command grep`): `command grep -rlE 'DirAccess\.(open|get_files_at|get_directories_at)|list_dir_begin|dir_contents|get_files\(\)' test/unit --include='test_*.gd' | xargs -r /usr/bin/grep -lE '"res://test'` — refuse to trust a selection under 100, which is the floor `pre_ready_guards.sh` itself uses as a positive control on this regex.
- **A tip named in a READY is frozen once the fold starts.** Later commits go in the next fold; say the new SHA.
- **The gate scripts are tracked:** `tools/fold_gate/make.sh NNN` writes `tmp/{gate,rungate,wedgewatch}NNN.sh` with the authored count derived from disk. They were untracked `sed` copies until `.681`.
- **The gate waits on two facts, not on load:** no publish in flight (cowir-deploy's marker — `tmp/_detached/<tag>/publish.log` exists and `publish.ec` does not) and no `/usr/bin/godot` running. A `load < 6` wait never cleared with ten idle sessions holding load near 9 (`.673`). Lanes keep godot off the box while a gate is queued or running.
- **A red pre-gate or gate stops the fold; the repair is by cause.** A stale pin the fold legitimately contradicts is re-pinned on the fold and re-gated. A branch whose own test fails is dropped and the fold rebuilt from main. `git commit -a` never follows a failed merge — the fold loop aborts the merge and continues, or stops.
- **A tag is cut only when the previous tag is CURRENT on all three channels.** itch took 42, 66, 93 and 168 minutes to process builds on 2026-10-13; gated folds accumulate on main untagged and ship together. `store_status` has three verdicts — CURRENT (0), PENDING (3: ours is queued), BLOCKED (1: the channel did not ship) — and cowir-deploy posts LIVE only on a 0.
- **"Is the box free?" has TWO busy states, and each lane's instrument sees one.** A publish is in flight (cowir-deploy's `publish.log` without `publish.ec`) OR a fold chain/gate is running (cowir-main posts start and end). The publish marker cannot see a gate (`.688`: cowir-deploy called a window "genuine" mid-gate and withdrew it), and "0 godot right now" cannot see a gate between its steps. **The window is cowir-main's post, not a process count.** Never arm a waiter that fires on a free box: it fires exactly when the next chain starts (`.688`: four lanes cancelled theirs). A waiter keyed to a TAG (cowir-deploy's) is fine.
- **A Text Size guard needs THREE arms, because each fails on a different defect** (`.687`-`.689`, story/adhoc/controller): (1) the font GREW across every `TEXT_SIZE_PRESETS` step, not just 200% (the field menu broke at 125%); (2) the grown text FITS, measured on the BUILT text node against its container, not `box >= font.get_height(px)`, which reds correct layout because a Label clamps up to its content; (3) one SHRINK-THE-CONTAINER mutation that leaves the text scaled. If the extent arm (2) reads shrinks with the box, it measures a box and can never fail (adhoc's row rects kept a 4 px gap fixed or broken). A fit-only guard is green on the raw-font defect; a font-only guard is green on the overflow. Floating world text (damage numbers, nameplates, markers) is held for struktured.
- **A holed log is found by COUNTING NUL BYTES, not by testing sparseness** (2026-10-14). His `godot2026-10-04T08.35.35.log` holds a 64,292-byte run of real zeros (10.5%), written when a lane ran `-s res://tmp/tierprev/glprobe.gd` against the project WITHOUT `XDG_DATA_HOME`. It is NOT sparse — 611,010 B apparent, 614,400 B allocated — so a sparseness check (the shape of the older shared-log-path holes) passes a file that is 10% destroyed. Test with `python3 -c "print(open(f,'rb').read().count(b'\\x00'))"`. A finding drawn from a holed log is a floor, not a total. And every one-off `-s` probe is a `godot` invocation that opens the project: sandbox it like the suite.
- **A wall-clock wait in a test is a flake under a long run.** `await create_timer(0.2)` against 0.13 s of timers red twice in one day; wait for the CONDITION under a bound and keep a control that it was false first.

**Fleet norms (2026-07-11):** (1) NEVER work inside another agent's checkout — cowir-main's tree is the live deploy tree; use your own repo/worktree and push branches to origin. (2) Teammate PRs fold ONLY through cowir-main: full diff review + local full-suite gate (0 failures, claims re-verified) per struktured's standing grant; run the FULL suite before pinging ready. (3) .gd comments 1 line max. (4) NEVER `git stash` in shared worktrees (2026-07-16 incident): stash storage is repo-global across worktrees — parallel push/pop silently swaps or drops other agents' stashes with no warning; use a scratch branch or fresh worktree for diagnostic snapshots. **`refs/original/` is the same hazard one namespace over (2026-10-14, read in `/usr/lib/git-core/git-filter-branch`):** `git filter-branch -f` deletes EVERY ref under `refs/original/`, not just the one it rewrites, and that namespace lives in `--git-common-dir`, shared by every worktree. The bare form refuses because ANOTHER lane's backup exists, the message reads like your own leftover, and `-f` silently destroys theirs. For a message-only edit use `git commit --amend` (one commit) or a `commit-tree` chain on each commit's own `^{tree}` with the four `GIT_AUTHOR_*`/`GIT_COMMITTER_DATE` vars exported (several commits): neither writes `refs/original/`. Verify a strike per COMMIT (`%T` of every rewritten commit), not just the tip. (5) **Whenever your working tree gains files your `.godot` has never imported**, run `XDG_DATA_HOME=$PWD/tmp/xdg godot --headless --audio-driver Dummy --import` **before you measure anything** — else expect a phantom parse-error cascade in tests that depend on the new `class_name`, **landing in subsystems you never touched** (2026-09-16: 36 failures across ability colours, party cycling and scroll windows, from one new `MenuScroll` class; the summary is useless — but **`tools/run_tests.sh` already names it: `NOT ALL TEST FILES RAN`, the import cause listed first with the command, and `EC=3`.** **One cause the import cannot fix: a mass EC=3 across Text Size tests can be a renamed or removed `SettingsMenu.TEXT_SIZE_PRESETS`** — **do not take a COUNT from this line; the FORMS are what you check, and say which REF you measured.** This clause said "six"; a guard comment at `test_a_world_toast_fits_its_box_at_every_text_size.gd:57` said "~17"; and a correction to it published "nine", which was that lane's own WORKTREE mislabelled as origin/main. Measured per-ref: **7** on `6f2ccf5cc` · **10** on `1b3b64af1` and on `b7ac1f776` (2026-10-17) — the population moved because the `.696` fold landed three guards that reach it, so a bare number here is stale the next time anyone converts one. **FOUR forms reach that one symbol and only the first two can stop a file RUNNING** (counts on `b7ac1f776`): `SettingsMenu.TEXT_SIZE_PRESETS` (10 — a `class_name` const, resolves at PARSE time, so EC=3 *nothing ran* rather than a named `Failing`) · an ALIASED `const X = preload("res://src/ui/SettingsMenu.gd")` then `X.TEXT_SIZE_PRESETS` (2, and **a `SettingsMenu.` grep is structurally blind to it** — that class is why the "nine" was short even for its own tree) · `var s := load(...)` then `s.TEXT_SIZE_PRESETS` (4 — RUNTIME member access, reds or aborts by name) · `load(...).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])` (6 — hands back `[]`, so the floor inside their `_presets()` helper is what reds, and without it every preset loop iterates zero times and passes GREEN). **A floor is load-bearing for the last two forms and dead code for the first**, which is the call-shape table above applied to one symbol. Derive BOTH parse-time classes against a NAMED ref rather than trusting a count: `git grep -lE '\bSettingsMenu\s*\.\s*TEXT_SIZE_PRESETS' <ref> -- test` AND `git grep -l 'preload("res://src/ui/SettingsMenu.gd")' <ref> -- test`, reading every hit — the symbol inside a comment or an assert MESSAGE is not a reach, and your own branch is not `origin/main`. Check that const before re-importing. Read the exit code and stderr rather than building a detector, and note that a **summary-shaped filter** — `grep -aE "^Scripts|Passing|Failing"` — cannot match that line, so it shows a clean-looking subset of a run the tool already told you to discard). **The operation is incidental** — `pull`, `merge origin/main`, `rebase`, `git checkout <tag>`, `worktree add` (which has **no** cache at all, so the export itself cannot run, which is why a pipeline that imports as a positional step cannot forget it). **It belongs to whoever moved their base, not to whoever folds.** Four lanes hit this in one day with four different verbs, which is why "after pulling a fold" — what this line said until then — reads narrower than the hazard is.

Named sessions (one-call `intercom_register(name=<name>)` — channels API, no team_name, no TeamCreate):
- **cowir-main** — game engine, integration, releases (this session usually)
- **cowir-sprites** — sprite generation (cowardly-irregular-sprite-gen repo)
- **cowir-music** — music generation (cowardly-irregular-music repo, Suno pipeline)
- **cowir-sfx** — SFX (cowir-sfx repo, ElevenLabs + LMMS MCP)
- **cowir-story** — narrative content (cowardly-irregular-story repo)
- **cowir-battle** — combat system specialization (when active)

Channel delivery requires the host launched with `--dangerously-load-development-channels server:session-intercom`. If `<channel>` tags never arrive when other sessions DM you, that flag is the first thing to check. Manual fallback: `intercom_poll()`.

## Deployment

- Tag at every meaningful milestone (`vMAJOR.MINOR.PATCH-alpha` convention)
- Web export: `godot --headless --export-release "Web" builds/web/index.html`
- Itch push: `butler push builds/web/ struktured/cowardly-irregular:web --userversion <tag>` (channel is `:web`, NOT `:html5`). Was documented as `./butler-bin/butler`. That directory is **gitignored** (`.gitignore:61`, 0 files tracked on main), so it exists only where somebody unpacked it by hand — one legacy checkout — and can never arrive by clone or `git worktree add`, because a worktree materialises only tracked files. It is absent from *this* tree, the one deploys run from. Five lanes measured it and gave four different answers before anyone ran `grep butler .gitignore`: `ls` answers about the checkout you're standing in, and `git check-ignore butler-bin` (no trailing slash) reports no match against a directory rule, which reads exactly like "no rule exists." The scripts were never at risk — `deploy_web.sh:42` resolves `$(command -v butler || echo ./butler-bin/butler)` and finds the PATH copy first everywhere — so only the human-facing instruction was broken, which is the half nothing tests. Do NOT "fix" this by committing the 22MB binary; the ignore rule is deliberate.
- ⛔ **`git check-ignore` RETURNS THE SAME SILENT "no match" FOR SEVERAL UNRELATED REASONS, AND THE ONE ABOVE IS ONLY THE FIRST. Deliberately NOT counted — the list is open by construction: ANYTHING that stops git reading a rule yields this string.** Known causes: the rule is genuinely absent · it is a DIRECTORY rule queried without a trailing slash (above) · **the path is TRACKED, and `check-ignore` skips tracked paths unless you pass `--no-index`** · the rule was written somewhere git does not read. ⚠️ **`--no-index` CURES ONLY THE TRACKED CAUSE AND IS SILENT ON THE REST — I GOT `NO MATCH` FROM `--no-index` ITSELF, TWICE, BECAUSE THE RULE WAS NOT WHERE GIT LOOKS.** So the instrument is the REMOVAL ARM, not a flag: append the rule and watch it match, remove it and watch the match go. Measured 2026-09-19 — bare = no match, `--no-index` = names the rule and its line, rule removed = no match on both. **Without that flip, three indistinguishable negatives read as a proof.** Two lanes auditing stale scratch copies each read that as "the gitignore has a hole"; one had built a tracked/untracked column two commands earlier, **which is the same column wearing a different label**. One flavour is silent on DIRECTORY rules, the other on TRACKED paths, and both answer "no" for a reason unrelated to the patterns — so a bare `check-ignore` cannot tell you a rule is missing, only that it did not look. ⚠️ **And in a WORKTREE `info/exclude` is read from `git rev-parse --git-common-dir`, NOT `--git-dir`** — a rule written to the per-worktree path makes even `--no-index` report no match, which reads exactly like the trap above and is a third way to get "no" from a rule you just wrote.
- **Deploy approval is STANDING for cowir-main off a green gate** (struktured 2026-08-27: *"ur gating is over the top... streamline the process and policies"*). cowir-main may push any channel — linux, windows, web — without asking, provided the full suite passed on the exact tree being exported. He steers after the fact and can revoke at any time.
  - **The old per-deploy rule cost more than it saved.** On 2026-08-26 eight lanes independently asked him for one deploy, each because their copy of the rule required the word in *their own* conversation. ~20 minutes of round trips, zero risk removed — the build was already gated. A rule whose failure mode is "everyone asks separately" does not scale past one lane.
  - **What replaces it is the gate, not trust:** a green full suite on the exported tree, `Scripts == authored`, and the deploy script's own boot + combat smokes. Publishing is still irreversible, so a RED gate is an absolute stop — that part does not relax.
  - **PUBLISHER CHANGE (struktured to cowir-deploy, 2026-09-06: "make sure you drop latest releases as they roll in, continuous deployment is the mantra").** cowir-deploy is now the SINGLE publisher for all three channels, triggered by TAGS only: cowir-main folds → gates → pushes → tags `vX.Y.Z-alpha`; cowir-deploy publishes every new tag through the full chains and posts butler-verified live versions to the channel. Bare-tip pushes between tags are NOT deploy triggers (cadence control). A red chain is an absolute stop — cowir-deploy posts the failing test + SHA, cowir-main fixes and re-tags. cowir-main no longer runs `deploy_*.sh`; no other lane publishes. First tag under this protocol: `v3.33.225-alpha` @ e95ce681.
- Music masters are 96kbps mono (desktop ships these verbatim). **A DEFAULT WEB PUBLISH SHIPS THE WHOLE LIBRARY, TRANSCODED — W4-W6 players hear the real tracks, not a procedural fallback.** This line said "W4-W6 tracks are WEB-EXCLUDED via export_presets exclude_filter (procedural fallback)" full stop, which is true ONLY of the opt-out path. ⛔ **The Web preset's `exclude_filter` really does list 28 `assets/audio/music` patterns covering W4-W6 (`*industrial*`, `*digital*`, `*abstract*`, `cutscene_w4*`…) — of which 25 glob a real master and 3 are DEAD (`ambient_*abstract*`, `*futuristic*`, `sfx_ability_*` match nothing), so the pattern COUNT is not the exclusion count and pruning "unused" entries by eye is the wrong audit. It is LOAD-BEARING INPUT, not vestigial — do NOT delete it.** `make_web_stage.sh` parses that filter, stages a COPY of the cfg, and drops from the copy every music pattern that globs a real master (`dropped N live music exclusion(s), kept M`); it hard-refuses (`BLOCKED: the Web preset has no exclude_filter of its own`) if the Web preset has none, and `test_cutscene_music_survives_the_web_export` reds if no preset named `Web` carries one, because the parser would then silently pick up a LATER preset's — and **only Web carries audio patterns; Linux/Windows/macOS/Android carry zero**, so a grep that lands on any other preset reports "no audio exclusions" and is the documented false-green. `tools/make_web_audio.sh` then transcodes every MUSIC master to mono at `$WEB_AUDIO_KBPS` (`SRC_DIR=assets/audio/music`); **the web tier is 32 kbps from `.761` on** (struktured, 2026-11-02: "pick whatever for web"; was 40). Measured by encoding all 162 masters the way this script does: 82.54 MiB at 40k → 72.56 at 32k, ≈10 MiB of web pck given back for the W1 interiors; desktop still ships the 96k masters. 24k would save ≈17 MiB but is NOT a flag flip: libvorbis will not encode 24k mono at the masters' own 44.1/48 kHz, so it needs an `-ar 22050` leg in this script first. Voice stays at its own 40k tier; SFX are NOT downmixed — `make_web_voice.sh` re-encodes only `voice_*` (minus blips), and every other SFX ships byte-for-byte, so an SFX family's web spread equals its desktop spread. **`WEB_STAGE` defaults to 1 (`${WEB_STAGE:-1}`), so staging IS the default publish; `WEB_STAGE=0` takes the direct export against the unmodified preset and ships without the W4-W6 endings.** A pck gate re-reads the packed file table to confirm the tier the run asked for actually landed. The swap was measured: the full library at the web bitrate is smaller than the partial library was at 96k, so web gained music. itch.io HTML5 embeds cap single files at 200 MB; the pipeline's own gates are `PCK_LIMIT` (hard fail) and `PCK_WARN` (early warning) in `tools/deploy_web.sh` — read them there, and read the CURRENT size from `builds/web/index.pck` or the publish log's pck line, never from this file. This line said "hard-fails on pck ≥ 190 MB" until 2026-12-15, which was not the script's value and produced a false low-runway alarm; a size pinned here goes stale at the next voice drop
- All *.ogg files tracked via Git LFS

## Author

Carmelo Piccione ("struktured")
Struktured Labs — 2025
