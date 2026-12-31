extends Node

## SaveSystem - Manages game saves with quick save and save points
## Supports saving anywhere on overworld, at save points in dungeons/villages

signal save_started()
signal save_completed(save_slot: int)
signal save_failed(reason: String)
signal load_started()
signal load_completed(save_slot: int)
signal load_failed(reason: String)

## Fired by save_game/quick_save/auto_save BEFORE _create_save_data
## reads GameState. Listeners flush their runtime state into the
## serializable buckets — e.g. GameLoop._sync_party_to_game_state
## copies the live Combatant array into GameState.player_party so
## post-battle XP / HP / items aren't lost.
##
## Without this, the sync only happened when the overworld menu was
## opened — auto-saves from zone-transitions / boss-defeat / the
## 5-min timer wrote stale party state, losing any progress since
## the last menu open.
signal pre_save_sync()

## Save configuration
const SAVE_DIR = "user://saves/"
const MAX_SAVE_SLOTS = 3
const QUICK_SAVE_SLOT = 99  # Special slot for quick save
# Dedicated auto-save slot — kept OUT of the user slot range
# (0..MAX_SAVE_SLOTS-1) so the periodic / zone-transition auto-save never
# overwrites a manual save. (Bug fix: auto_save() used to write slot 0, which
# SaveScreen presents as "Slot 1", silently clobbering the player's manual save.)
const AUTO_SAVE_SLOT = 98

## Save data
var current_save_slot: int = -1
var auto_save_enabled: bool = true
var auto_save_interval: float = 300.0  # 5 minutes

## Auto-save timer
var time_since_last_auto_save: float = 0.0

## Why the last load_game() refused, in player-facing form, for a caller that FALLS BACK instead
## of stopping. `load_failed` carries a reason and has had ZERO listeners since the signal was
## declared — the state `save_failed` was in before tick 76 wired it to a toast.
##
## A PULL accessor rather than a second broadcast listener on purpose: SaveScreen's load path
## already writes its own banner, so a global handler would double-toast the one case that is
## already covered while fixing the one that is not.
##
## Read it IMMEDIATELY after load_game(), which clears it on entry. It is not a durable record:
## `_read_save_file` is also reached from get_save_info() and is_slot_resumable(), and those
## calls write this field too.
var _last_load_reason: String = ""

## Why the last save attempt produced no file, in player-facing form. `_write_save_file` has
## three failure exits — the file would not open, the write came up short, the rename into place
## failed — and all three diagnose precisely, push to `push_warning`, and return `false`.
## `save_game` then emitted the fixed string "Failed to write save file" to a toast that IS
## already wired (GameLoop._on_any_save_failed), so the player got a real notification carrying
## none of the diagnosis.
##
## 🔑 AND THE HALF BEING THROWN AWAY IS THE ONE THAT MATTERS MOST: two of those push_warnings end
## "the previous save in slot %d is intact and this save did not happen." A player whose save has
## just failed needs to know their OLD save survived, and that sentence never left the log.
##
## Sibling of `_last_load_reason` directly above, and of `last_import_reason()` /
## `last_export_reason()` on the share surface. Read it immediately after save_game(), which
## clears it on entry.
var _last_save_reason: String = ""


## One-shot tracking records
var one_shot_records: Dictionary = {}  # {monster_id: {count: int, best_rank: String, best_setup: int}}

## Autobattle victory tracking records
var autobattle_records: Dictionary = {}  # {monster_key: {count: int, best_turns: int, best_multiplier: float}}

## Tick 309: pending player position from a load — populated by
## _apply_save_data and consumed by GameLoop after _start_exploration
## creates the saved map's scene. Vector2.INF is the "no pending" sentinel
## so the consumer can distinguish "load wasn't called" from "load placed
## the player at (0, 0)". GameLoop must reset this back to INF after
## consuming it so subsequent _start_exploration calls don't snap the
## player back to a stale position.
var pending_player_position: Vector2 = Vector2.INF


func _ready() -> void:
	# Create save directory if it doesn't exist
	_ensure_save_directory()
	# Load persisted settings
	load_settings()
	web_saves = WebSaveStore.create()
	WebSaveStore.current = web_saves
	timer_held = OS.get_environment("COWIR_HOLD_AUTOSAVE_TIMER") == "1"


## Tick 329: how long to delay the next retry when the auto-save attempt
## was refused (e.g., player in battle / inside an interior). Pre-fix the
## timer reset to 0 regardless of success, so a refused auto-save meant
## the player waited another full auto_save_interval (default 5 min) for
## the next retry — during which any progress could be lost to a wipe.
## 30s is short enough that a quick boss battle yields a near-immediate
## retry post-victory, long enough not to spam can_quick_save() every
## frame.
const AUTO_SAVE_RETRY_BACKOFF: float = 30.0
## The last party-state refusal already warned about; cleared when a save gets past the party check.
var _last_party_refusal: String = ""
## Save slots whose old-scale migration has already been reported this session (the slot list re-reads every file).
var _migration_reported: Dictionary = {}


## True under tools/run_tests.sh: the timed autosave saved a test's mid-run state into the sandbox (the .760 leak).
var timer_held: bool = false


func _process(delta: float) -> void:
	if timer_held:
		return
	# Auto-save timer
	if auto_save_enabled:
		time_since_last_auto_save += delta
		if time_since_last_auto_save >= auto_save_interval:
			if auto_save():
				time_since_last_auto_save = 0.0
			else:
				# Refused (battle / interior / no SaveSystem state). Back the
				# timer off by the backoff window so we retry soon instead
				# of waiting another full interval. Clamp at 0.0 so a
				# pathologically small auto_save_interval can't underflow.
				time_since_last_auto_save = maxf(0.0, auto_save_interval - AUTO_SAVE_RETRY_BACKOFF)


## Save functions
## Tick 397: Time Mage meta-ability quicksave override flag. Set by
## force_quick_save() to bypass the can_quick_save battle/interior
## gate. Self-clearing after a single save_game call so it can't
## accidentally leak across other save paths.
var _meta_save_bypass: bool = false


func force_quick_save(slot: int = -1) -> bool:
	"""Bypass the battle/interior gate for meta-job quicksave abilities."""
	_meta_save_bypass = true
	# Default to QUICK_SAVE_SLOT when no slot specified — matches quick_save's
	# slot choice and keeps the meta save out of the manual user slots.
	if slot == -1:
		slot = QUICK_SAVE_SLOT
	return save_game(slot)


func save_game(slot: int = -1) -> bool:
	"""Save the current game state to a slot"""
	## Cleared on entry so `last_save_reason()` always describes THIS attempt, and every exit
	## below sets it — including the block path, because otherwise a blocked save would be
	## captioned by an older disk failure: specific, plausible, and about a different thing.
	_last_save_reason = ""
	# Force saves may cross a battle or interior gate, but never replace a loss recovery point; consumed before any return.
	var bypass_gate: bool = _meta_save_bypass and not _game_over_is_showing()
	_meta_save_bypass = false
	if slot == -1:
		slot = current_save_slot

	if slot < 0:
		_last_save_reason = "no save slot was selected"
		save_failed.emit("No save slot selected")
		return false

	# Gate on battle state — same as can_quick_save. Pre-fix (2026-04-30),
	# only quick_save() and auto_save() checked this; save_game(slot)
	# called from SaveScreen could write transient battle state (queued
	# actions, mid-animation HP, party still mid-revive) into the save.
	# Tick 75: pick the specific reason so SaveScreen can surface the
	# real blocker (interior, battle) instead of a misleading 'battle'
	# message when the player is actually inside a chapel.
	## Tick 397: meta-ability quicksave bypasses the gate. Consume the
	## flag on entry so it can't leak.
	if not bypass_gate and not can_quick_save():
		var reason: String = _save_block_reason()
		_last_save_reason = reason
		save_failed.emit(reason)
		print("[SAVE] save_game refused: %s" % reason)
		return false

	# Flush runtime state into the serializable GameState buckets
	# BEFORE reading them. Listeners (currently GameLoop) sync live
	# Combatant array → GameState.player_party so post-battle gains
	# don't disappear on save.
	# The early gate already ran on the pre-sync snapshot. A game-over autosave
	# (battle INACTIVE, party still the last healthy copy) flushes the KO'd
	# combatants here and would write them. Re-check after the flush, including
	# the meta bypass, and put the snapshot back so Retry can still save.
	# Quiet on purpose: save_failed toasts, and a refused autosave retries every 30s.
	var party_before_sync: Array[Dictionary] = _copy_party_snapshot()
	pre_save_sync.emit()
	var party_reason := ""
	if _party_is_absent():
		party_reason = "No party loaded — nothing to save yet"
	elif _party_is_wiped():
		party_reason = "Cannot save with the whole party down"
	if party_reason != "":
		_restore_party_snapshot(party_before_sync)
		## Once per streak: a game-over screen left idle retried every 30 s and logged this 292 times in one session.
		if party_reason != _last_party_refusal:
			push_warning("[SAVE] save_game refused: %s" % party_reason)
		_last_party_refusal = party_reason
		return false
	_last_party_refusal = ""

	save_started.emit()

	# Gather save data
	var save_data = _create_save_data()

	# Derive chapter + world from story flags (source of truth is
	# GameState.game_constants — see src/save/ChapterTitles.gd).
	var story := ChapterTitles.derive(GameState.game_constants if GameState else {})

	save_data["metadata"] = {
		"save_slot": slot,
		"save_time": Time.get_unix_time_from_system(),
		"save_date": Time.get_datetime_string_from_system(),
		"play_time": GameState.get_play_time() if GameState else 0.0,
		"play_time_formatted": GameState.get_playtime_formatted() if GameState else "00:00:00",
		"game_version": Version.semver(),
		"chapter": story.chapter,
		"chapter_title": story.title,
		"world": story.world,
		"world_name": story.world_name,
		"location_name": _current_location_display_name(),
		"party_summary": _get_party_summary()
	}

	# Write to file
	var success = _write_save_file(slot, save_data)

	if success:
		current_save_slot = slot
		save_settings()  # Persist settings alongside save
		## Tick 414: feed the rewind ring buffer on every save success.
		## record_history_checkpoint without force respects the
		## rewind_enabled gate, so pre-Time-Mage saves are cheap
		## (early return, no deep-duplicate). Documented contract from
		## the helper's docstring ("Public checkpoint hook: callers
		## SaveSystem on save success, BattleManager at battle start").
		if GameState and GameState.has_method("record_history_checkpoint"):
			GameState.record_history_checkpoint(false)
		_announce_saved(slot)
		return true
	else:
		## ⛔ "Failed to write save file" WAS THE WHOLE MESSAGE, on a toast that is wired, to a
		## player who just pressed Save. _write_save_file had already named which of its three
		## failures it was AND whether the previous save survived. Both stopped at push_warning.
		if _last_save_reason == "":
			_last_save_reason = "the save file could not be written"
		save_failed.emit(_last_save_reason)
		return false


## The browser's storage on web, where a written file is only in memory; null everywhere else.
var web_saves: WebSaveStore = null


## "Saved" is said when the save would survive the player leaving: at once on a real disk, on the browser's answer on web.
func _announce_saved(slot: int) -> void:
	if web_saves == null:
		save_completed.emit(slot)
		print("Game saved to slot %d" % slot)
		return
	_storing[slot] = Callable()
	var path := _get_save_path(slot)
	var id := web_saves.store(path, FileAccess.get_file_as_string(path), _on_browser_answer.bind(slot))
	get_tree().create_timer(WebSaveStore.ANSWER_SEC, true, false, true).timeout.connect(web_saves.expire.bind(id))


## Slots the browser has not answered for: {slot: what to do once it is really saved}.
var _storing: Dictionary = {}


## Runs `then` when the save just made is safe: now, or on the browser's answer. Never if it is refused.
func after_saved(slot: int, then: Callable) -> void:
	if _storing.has(slot):
		_storing[slot] = then
	else:
		then.call()


func _on_browser_answer(ok: bool, why: String, slot: int) -> void:
	var then: Callable = _storing.get(slot, Callable())
	if ok or why != WebSaveStore.NO_ANSWER:
		_storing.erase(slot)
	if ok:
		save_completed.emit(slot)
		print("Game saved to slot %d" % slot)
		if then.is_valid():
			then.call()
		return
	push_warning("[SAVE] the browser did not store slot %d: %s" % [slot, why])
	save_failed.emit(WebSaveStore.refusal_text(why))


func quick_save() -> bool:
	"""Quick save to dedicated slot"""
	# Check if quick save is allowed in current location
	if not can_quick_save():
		var reason: String = _save_block_reason()
		save_failed.emit(reason)
		print("Quick save not allowed: %s" % reason)
		return false

	print("Quick saving...")
	return save_game(QUICK_SAVE_SLOT)


func auto_save() -> bool:
	"""Auto-save to the dedicated AUTO_SAVE_SLOT.

	Writes to AUTO_SAVE_SLOT (NOT a manual user slot). Earlier versions
	wrote to slot 0, which SaveScreen renders as "Slot 1" — so the timed
	/ zone-transition auto-save silently overwrote whatever the player had
	manually saved there. Routing to the reserved slot keeps manual saves
	(0..MAX_SAVE_SLOTS-1) untouched."""
	if not can_quick_save():
		return false

	if _announces_autosave():
		print("Auto-saving...")
	return save_game(AUTO_SAVE_SLOT)


## Quiet inside a refusal streak: an idle game-over screen printed "Auto-saving..." 1401 times in one session.
func _announces_autosave() -> bool:
	return _last_party_refusal == ""


func can_quick_save() -> bool:
	"""Check if quick save is allowed in the current game state.

	Previous versions gated this on MapSystem.get_current_map_type(), but
	that API relied on an `enter_location`/`current_location_id` system
	that was never wired up (so it always returned OVERWORLD). Dungeon
	save points instead call quick_save() directly, meaning the only
	real gate is "not in a battle".

	Tick 74: also block while inside an interior. Interiors bypass
	MapSystem entirely (GameLoop loads them via direct scene-routing),
	so MapSystem.current_map_id is stale when the player is in one.
	Saving would record the wrong map and the resume path would either
	spawn in the wrong location or fail to load any map. Quick + auto
	saves both share this gate, so neither corrupts state."""
	if not BattleManager:
		return false
	if BattleManager.is_battle_active():
		return false
	if _is_player_inside_interior():
		return false
	if _is_cutscene_active():
		return false
	if _game_over_is_showing():
		return false
	if _party_is_wiped():
		return false
	if _party_is_absent():
		return false
	return true


## Specific reason save was blocked. Returns "" when save is allowed.
## Mirrors the can_quick_save check order so the surfaced message
## matches the actual blocker.
func _save_block_reason() -> String:
	if not BattleManager:
		return "Save system not ready"
	if BattleManager.is_battle_active():
		return "Cannot save during battle"
	if _is_player_inside_interior():
		return "Cannot save inside this room — leave to a village or overworld first"
	if _is_cutscene_active():
		return "Cannot save mid-cutscene — wait for the scene to finish"
	if _game_over_is_showing():
		return "Cannot save on the Game Over screen"
	if _party_is_absent():
		return "No party loaded — nothing to save yet"
	if _party_is_wiped():
		return "Cannot save with the whole party down"
	return ""


## The game-over-screen autosave hole (struktured 2026-08-15): after a wipe the battle is
## INACTIVE, so the 5-min timed autosave could snapshot the dead party — Continue then loaded
## it and the player explored with nobody alive. No save path may capture a full wipe.
## A party that was NEVER LOADED is a different state from one that is down, and _party_is_wiped
## deliberately returns false for it (7ef5dae9 scoped itself to a wipe). Without this, the timed
## autosave fires with nothing loaded and writes a 2.5KB shell that then outranks real saves on
## recency — struktured's slot 98, 2026-08-06 through 2026-08-22.
func _party_is_absent() -> bool:
	if not (GameState and "player_party" in GameState):
		return true
	return (GameState.player_party as Array).is_empty()


func _party_is_wiped() -> bool:
	if not (GameState and "player_party" in GameState) or GameState.player_party.is_empty():
		return false
	for m in GameState.player_party:
		if m is Dictionary and bool(m.get("is_alive", true)) and int(m.get("current_hp", 1)) > 0:
			return false
	return true


func _copy_party_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (GameState and "player_party" in GameState):
		return out
	for m in GameState.player_party:
		if m is Dictionary:
			out.append((m as Dictionary).duplicate(true))
	return out


func _restore_party_snapshot(snapshot: Array[Dictionary]) -> void:
	if not (GameState and "player_party" in GameState):
		return
	var restored: Array[Dictionary] = []
	for m in snapshot:
		restored.append(m.duplicate(true))
	GameState.player_party = restored


func _revive_wiped_party_snapshot() -> void:
	if not (GameState and "player_party" in GameState):
		return
	var party: Array = GameState.player_party
	if party.is_empty():
		return
	for m in party:
		if m is Dictionary and bool(m.get("is_alive", true)) and int(m.get("current_hp", 1)) > 0:
			return
	push_warning("[SAVE] Loaded a fully-KO'd party — reviving everyone at 1 HP (wipe-rescue floor)")
	for m in party:
		if m is Dictionary:
			m["is_alive"] = true
			m["current_hp"] = 1


func _is_player_inside_interior() -> bool:
	"""Returns true when GameLoop is currently showing an interior scene.
	Falls back to false when GameLoop isn't reachable (e.g. unit tests
	with no scene tree) — keeps the gate permissive in non-game contexts."""
	var root := get_tree().current_scene
	if root != null and root.has_method("is_inside_interior"):
		return root.is_inside_interior()
	return false


## A lost duel leaves four healthy heroes and the duelist down, so the wipe gate passes; the timed autosave then overwrote slot 98 with the dead duelist (#1253).
func _game_over_is_showing() -> bool:
	return is_inside_tree() and get_tree().get_first_node_in_group(GameOverScreen.SHOWING_GROUP) != null


func _is_cutscene_active() -> bool:
	"""Returns true when GameLoop.current_state == LoopState.CUTSCENE.
	Introduced with the Spotlight Duels spec (cowir-main msg 1964
	fallback path): saving mid-cutscene captures an ambiguous state
	(intro dialogue partially played, battle step not entered, etc.).
	The Spotlight Duel embeds a battle step inside the cutscene, so
	mid-cutscene = mid-narration OR mid-duel; neither is a clean save
	point. Falls back to false when GameLoop isn't reachable (unit
	tests, boot edge) — keeps the gate permissive in non-game contexts,
	same shape as _is_player_inside_interior."""
	var gl := get_tree().root.get_node_or_null("GameLoop")
	if gl == null:
		# GameLoop is the main scene root in production, so also try
		# current_scene for headless tests that load it that way.
		gl = get_tree().current_scene
	if gl == null or not "current_state" in gl:
		return false
	# LoopState.CUTSCENE == 4 per GameLoop's enum ordering
	# (TITLE=0, BATTLE=1, EXPLORATION=2, AUTOGRIND=3, CUTSCENE=4).
	# Comparing by ordinal avoids importing the enum type.
	return int(gl.current_state) == 4


## Place name from locations.json, else a title-cased map id. The area banner uses this too.
static func location_display_name(map_id: String) -> String:
	var fallback := map_id.replace("_", " ").capitalize()
	if map_id == "":
		return fallback
	var file := FileAccess.open("res://data/locations.json", FileAccess.READ)
	if file == null:
		return fallback
	var json := JSON.new()
	var parsed := json.parse(file.get_as_text())
	file.close()
	if parsed != OK or not (json.data is Dictionary):
		return fallback
	var data: Dictionary = json.data
	for key in data:
		var entry: Variant = data[key]
		if entry is Dictionary and str((entry as Dictionary).get("map_id", key)) == map_id:
			return str((entry as Dictionary).get("name", fallback))
	return fallback


## Best-effort human-readable name for the currently loaded map, used in the save slot summary.
func _current_location_display_name() -> String:
	if MapSystem and MapSystem.current_map_id:
		return location_display_name(str(MapSystem.current_map_id))
	return "Unknown"


func load_game(slot: int) -> bool:
	"""Load a saved game"""
	## ⛔ EVERY `return false` NAMES ITS REASON, AND load_failed CARRIES IT. The signal was
	## declared with a `reason: String` payload and emitted two fixed strings to nobody; the four
	## specific diagnoses — could not open, JSON parse error, root is not a Dictionary — were
	## computed one frame earlier in `_read_save_file` and handed to push_warning. Tick 181's own
	## comment there says what that costs: "load silently returned {} which the title-screen
	## CONTINUE button treated as 'no save'; player saw their save disappear with no hint why."
	_last_load_reason = ""
	if not save_exists(slot):
		_last_load_reason = "slot %d has no save file" % slot
		load_failed.emit(_last_load_reason)
		return false

	load_started.emit()

	var save_data = _read_save_file(slot)
	if save_data.is_empty():
		## _read_save_file set the specific diagnosis; only fall back if it somehow did not.
		if _last_load_reason == "":
			_last_load_reason = "the save in slot %d could not be read" % slot
		load_failed.emit(_last_load_reason)
		return false

	# Apply save data
	_apply_save_data(save_data)
	## The file has no playback position. A fight after the save must not seek the restored visit.
	if SoundManager and SoundManager.has_method("discard_interrupted_area_bed"):
		SoundManager.discard_interrupted_area_bed()

	current_save_slot = slot
	load_completed.emit(slot)
	print("Game loaded from slot %d" % slot)
	return true


## Why the last load_game() returned false, or "" when it succeeded.
func last_load_reason() -> String:
	return _last_load_reason


func save_exists(slot: int) -> bool:
	"""Check if a save file exists"""
	var file_path = _get_save_path(slot)
	return FileAccess.file_exists(file_path)


func has_save() -> bool:
	"""Check if any save file exists (for title screen Continue button)"""
	for slot in range(MAX_SAVE_SLOTS):
		if save_exists(slot):
			return true
	if save_exists(QUICK_SAVE_SLOT):
		return true
	if save_exists(AUTO_SAVE_SLOT):
		return true
	return false


static func rank_resumable_slots(candidates: Array) -> int:
	## Pure ranker: newest RESUMABLE candidate wins. A partyless shell must never outrank a real save on recency alone (struktured's slot 98, 2026-08-22).
	var best_slot := -1
	var best_time := -1.0
	for c in candidates:
		if not (c is Dictionary):
			continue
		var d: Dictionary = c
		if not bool(d.get("resumable", false)):
			continue
		var t := float(d.get("save_time", 0.0))
		if t > best_time:
			best_time = t
			best_slot = int(d.get("slot", -1))
	return best_slot


func is_slot_resumable(slot: int) -> bool:
	## A save with no party is a shell — Continue landing on one reads to a player as lost progress.
	if not save_exists(slot):
		return false
	var data: Dictionary = _read_save_file(slot)
	if data.is_empty():
		return false
	# GameState.from_dict replaces the legacy party when player_party is present.
	# Both readers discard non-dictionary entries, so [null] cannot restore a hero.
	var gs: Variant = data.get("game_state", {})
	var party: Variant = data.get("party", [])
	if not (gs is Dictionary) or not (party is Array):
		return false
	party = gs.get("player_party", party)
	if party is Array:
		for member in party:
			if member is Dictionary:
				return true
	return false


## Every slot Continue may resume from — extracted so tests can assert the SET, not source text
static func candidate_slots() -> Array:
	var slots: Array = []
	for slot in range(MAX_SAVE_SLOTS):
		slots.append(slot)
	slots.append(QUICK_SAVE_SLOT)
	slots.append(AUTO_SAVE_SLOT)
	return slots


func get_most_recent_slot() -> int:
	"""Find the most recently saved RESUMABLE slot. Returns -1 if none exist."""
	var candidates: Array = []
	for slot in candidate_slots():
		var info = get_save_info(slot)
		if info.is_empty():
			continue
		candidates.append({
			"slot": slot,
			"save_time": info.get("save_time", 0.0),
			"resumable": is_slot_resumable(slot)
		})
	return rank_resumable_slots(candidates)


func get_save_info(slot: int) -> Dictionary:
	"""Get save file metadata without loading the full save"""
	if not save_exists(slot):
		return {}

	var save_data = _read_save_file(slot)
	var raw_info: Variant = save_data.get("metadata", {})
	var info: Dictionary = (raw_info as Dictionary).duplicate() if raw_info is Dictionary else {}
	# Baked location_name is the title-cased map id ("Vertex Village"). The map id is the truth.
	var map_data: Variant = save_data.get("map", {})
	if map_data is Dictionary:
		var map_id := str((map_data as Dictionary).get("current_map_id", "")).strip_edges()
		if map_id != "":
			info["location_name"] = location_display_name(map_id)
	# Rebuild the party preview from the file's live party — pre-fix saves BAKED an all-fighter summary (job stored as string, read as dict; struktured cap 2026-07-16), so the stored metadata can't be trusted
	var gs_data: Variant = save_data.get("game_state", {})
	if gs_data is Dictionary:
		var party: Variant = (gs_data as Dictionary).get("player_party", [])
		if party is Array and not (party as Array).is_empty():
			info["party_summary"] = summarize_party(party)
	return info


## Why the last save attempt wrote no file, or "" when it wrote one.
func last_save_reason() -> String:
	return _last_save_reason


func delete_save(slot: int) -> bool:
	"""Delete a save file"""
	if not save_exists(slot):
		return false

	var file_path = _get_save_path(slot)
	var dir = DirAccess.open("user://")
	if dir:
		dir.remove(file_path)
		if web_saves != null:
			web_saves.forget(file_path)
		print("Deleted save slot %d" % slot)
		return true

	return false


## One-shot record management
func record_one_shot(monster_ids: Array, rank: String, setup_turns: int) -> void:
	"""Record a one-shot achievement for the given monster types"""
	for id in monster_ids:
		if not one_shot_records.has(id):
			one_shot_records[id] = {"count": 0, "best_rank": "C", "best_setup": 999}
		one_shot_records[id]["count"] += 1
		if _rank_value(rank) > _rank_value(one_shot_records[id]["best_rank"]):
			one_shot_records[id]["best_rank"] = rank
		if setup_turns < one_shot_records[id]["best_setup"]:
			one_shot_records[id]["best_setup"] = setup_turns
	print("[SAVE] One-shot recorded for monsters: %s (rank: %s, setup: %d)" % [monster_ids, rank, setup_turns])


func _rank_value(rank: String) -> int:
	"""Convert rank letter to numeric value for comparison"""
	match rank:
		"S":
			return 4
		"A":
			return 3
		"B":
			return 2
		"C":
			return 1
		_:
			return 0


func _get_one_shot_records() -> Dictionary:
	"""Get all one-shot records"""
	return one_shot_records


func record_autobattle_victory(monster_ids: Array, turns: int, multiplier: float) -> void:
	"""Record an autobattle victory for the given monster types"""
	var monster_key = "_".join(monster_ids) if monster_ids.size() > 0 else "unknown"
	if not autobattle_records.has(monster_key):
		autobattle_records[monster_key] = {"count": 0, "best_turns": 999, "best_multiplier": 0.0}
	autobattle_records[monster_key]["count"] += 1
	if turns < autobattle_records[monster_key]["best_turns"]:
		autobattle_records[monster_key]["best_turns"] = turns
	if multiplier > autobattle_records[monster_key]["best_multiplier"]:
		autobattle_records[monster_key]["best_multiplier"] = multiplier
	print("[SAVE] Autobattle victory recorded for monsters: %s (turns: %d, multiplier: %.1fx)" % [monster_key, turns, multiplier])


func _get_autobattle_records() -> Dictionary:
	"""Get all autobattle records"""
	return autobattle_records


## Save data creation
func _create_save_data() -> Dictionary:
	"""Create a dictionary of all save data"""
	var data = {}

	# Player data — find via group first (OverworldPlayer), fall back to
	# MapSystem.get_player() for other map types.
	var player = _find_active_player()
	if player:
		var step_count = player.step_count if "step_count" in player else 0
		data["player"] = {
			"position": {
				"x": player.position.x,
				"y": player.position.y
			},
			"step_count": step_count
		}

	# Party data (combatants)
	data["party"] = _serialize_party()

	# Map data (current_location_id was dropped along with the dead
	# MapSystem.enter_location() subsystem — it was always "").
	data["map"] = {
		"current_map_id": MapSystem.current_map_id,
	}

	# Tick 265: removed dead "inventory" field. Per-character inventories
	# already roundtrip via Combatant.to_dict / from_dict (lines 819-840).
	# The original intent — party-wide shared item pouch — was never
	# implemented; the field was a {} placeholder that took space in the
	# save file for nothing. _apply_save_data still tolerates legacy
	# saves that have an "inventory" key (silently ignored).

	# Game state flags/variables
	if GameState:
		data["game_state"] = GameState.to_dict()

	# Autogrind/autobattle stats
	data["automation"] = {
		"region_crack_levels": AutogrindSystem.region_crack_levels if AutogrindSystem else {},
		## Tick 418: read GameState.battles_won (the canonical
		## persistent counter) instead of the dead BattleManager
		## reference that never existed — the old read always took
		## the `else 0` fallback, silently saving 0 on every save
		## regardless of actual battle count.
		"total_battles": GameState.battles_won if GameState and "battles_won" in GameState else 0,
		"learned_patterns": AutogrindSystem.learned_patterns if AutogrindSystem else {}
	}

	# One-shot records
	data["one_shot_records"] = _get_one_shot_records()

	# Autobattle records
	data["autobattle_records"] = _get_autobattle_records()

	## Tick 417: persist encounter state so a Repel mid-use survives
	## save+quit. Pre-fix repel_steps_remaining = 0 on every game
	## restart — a player who used a 30-gold Repel, walked 3 steps,
	## then saved and quit lost the remaining 47 protected steps.
	## Same applies to steps_since_last_encounter (the minimum-steps
	## gate would reset, briefly allowing back-to-back encounters
	## right after a load).
	if EncounterSystem:
		data["encounter_state"] = {
			"repel_steps_remaining": EncounterSystem.repel_steps_remaining,
			"steps_since_last_encounter": EncounterSystem.steps_since_last_encounter,
		}

	return data


func _serialize_party() -> Array:
	"""Serialize party members"""
	if GameState and "player_party" in GameState:
		return GameState.player_party.duplicate(true)
	return []


func _get_party_summary() -> Array:
	"""Get summary of party members for save slot display"""
	var summary = []

	# Get party from GameState if available
	if GameState and "player_party" in GameState:
		for member in GameState.player_party:
			if member is Dictionary:
				## Tick 415: dropped the "customization" field. The
				## player_party member dict only ever holds the live
				## CharacterCustomization RefCounted reference (set by
				## GameLoop _save_customizations on creation); JSON
				## stringification turns RefCounted instances into null,
				## so the field landed in saves as "customization":
				## null. SaveScreen reads name/job_id/hp/max_hp only —
				## never customization — so the null entry was pure
				## bloat. Persistence of actual customization data
				## happens through GameLoop._save_customizations writing
				## to user://save_data.json (the global customization
				## file). No consumer is impacted by removing this.
				summary.append(_summarize_member(member))

	return summary


## Combatant.to_dict stores job as a STRING id (mirroring job_id); the old dict-only read stamped every member "fighter" in the slot preview.
static func summarize_party(party: Array) -> Array:
	var summary: Array = []
	for member in party:
		if member is Dictionary:
			summary.append(_summarize_member(member))
	return summary


static func _summarize_member(member: Dictionary) -> Dictionary:
	var job_field: Variant = member.get("job")
	var jid: String = str(member.get("job_id", ""))
	if jid == "" and job_field is Dictionary:
		jid = str((job_field as Dictionary).get("id", ""))
	if jid == "" and job_field is String:
		jid = str(job_field)
	if jid == "":
		jid = "fighter"
	var jname: String = str((job_field as Dictionary).get("name", jid.capitalize())) if job_field is Dictionary else jid.capitalize()
	return {
		"name": member.get("name", "Unknown"),
		"level": member.get("job_level", 1),
		"job": jname,
		"job_id": jid,
		"secondary_job_id": member.get("secondary_job_id", ""),
		"hp": member.get("current_hp", 0),
		"max_hp": member.get("max_hp", 1),
	}


# Tick 265: _serialize_inventory removed (was a {} stub since 2025
# with a stale "TODO: when InventorySystem is implemented" comment).
# Per-character inventory IS implemented via Combatant.to_dict —
# this stub was confusing future readers into thinking a separate
# party-wide system existed somewhere. If a party-shared item pouch
# is ever introduced, add it as a top-level save field with its own
# serializer/deserializer — don't resurrect this dead method.


## Find the active player node. Prefers the "player" group (OverworldPlayer),
## falls back to MapSystem.get_player() for dungeon/village scenes that
## register players through that API instead.
func _find_active_player() -> Node2D:
	var tree = Engine.get_main_loop() as SceneTree
	if tree:
		var in_group = tree.get_nodes_in_group("player")
		if in_group.size() > 0:
			return in_group[0] as Node2D
	if MapSystem:
		return MapSystem.get_player()
	return null


## Old files may store coordinates as numeric strings. Reject other shapes before converting them.
static func _is_coordinate(value: Variant) -> bool:
	return value is int or value is float or (value is String and value.is_valid_float())


## Save data application
func _apply_save_data(data: Dictionary) -> void:
	"""Apply loaded save data to game state.

	Apply order matters:
	  1. Map FIRST — load_map unloads the prior map and re-spawns the player
	     at its default spawn point. If player position were applied before
	     load_map, the saved coordinates would be lost on the spawn re-pos.
	     (Bug fix 2026-04-30 — saved positions never restored when map_id
	     differed from current.)
	  2. Player position SECOND — overrides the spawn point with saved coords.
	  3. Party — rehydrate Combatants from serialized state.
	  4. Inventory — items, gold.
	"""
	# Apply map/location: pre-set MapSystem.current_map_id (tick 308) as the
	# canonical hand-off — GameLoop's Continue / quick_load / in-game Load
	# flows all read it, tear down the current scene, and rebuild via
	# _start_exploration. The legacy MapSystem.load_map() call that used to
	# follow built a SECOND scene (Mode 7 overworld TWICE on web Continue —
	# stacked overlays, frozen shader uniforms, 2026-07-11 probe) and cached
	# the zombie in loaded_maps; every consumer rebuilds through GameLoop,
	# so state restore must never build scenes here.
	if data.has("map"):
		var map_data = data["map"]
		if map_data.has("current_map_id"):
			var saved_map_id: String = str(map_data["current_map_id"])
			if MapSystem and "current_map_id" in MapSystem:
				MapSystem.current_map_id = saved_map_id

	# Apply player position AFTER map load.
	# Tick 309: stash the saved position into pending_player_position so
	# GameLoop's Continue / quick_load flow can re-apply it AFTER it tears
	# down the current scene and instantiates the saved map's scene. Pre-
	# fix player.teleport() was applied to whatever player happened to be
	# in the tree NOW (typically the title-screen-residual or a stale
	# scene's player), which gets queue_free()'d a moment later when
	# GameLoop._start_exploration swaps to the saved scene — so the new
	# scene's player spawned at its default marker and the saved position
	# was silently lost. The in-place teleport is preserved as a best-effort
	# (live-scene saves like the in-overworld autosave still benefit), but
	# the stash is the canonical path Continue/quick_load now consume.
	## Tick 362: validate pos shape before reading x/y. Pre-fix a
	## hand-edited / partially-corrupt save with position=null or
	## position={} crashed with `Invalid get index 'x' on base: 'Nil'`
	## at pos["x"], leaving the player no recovery path. Now we
	## push_warning and skip the position restore — the player keeps
	## the scene's default spawn marker instead of crashing.
	pending_player_position = Vector2.INF
	var player_data: Variant = data.get("player", {})
	if not (player_data is Dictionary):
		push_warning("[SaveSystem] player block malformed — keeping default spawn")
	elif player_data.has("position"):
		var pos: Variant = player_data["position"]
		if pos is Dictionary and pos.has("x") and pos.has("y") \
				and _is_coordinate(pos["x"]) and _is_coordinate(pos["y"]):
			pending_player_position = Vector2(float(pos["x"]), float(pos["y"]))
		if not pending_player_position.is_finite():
			pending_player_position = Vector2.INF
			push_warning("[SaveSystem] _apply_save_data: player.position malformed (type=%s, value=%s) — keeping default spawn, no crash" % [typeof(pos), pos])
		else:
			var player = _find_active_player()
			if player:
				if player.has_method("teleport"):
					player.teleport(pending_player_position)
				else:
					player.position = pending_player_position

	# Apply party data
	if data.has("party"):
		_deserialize_party(data["party"])

	# Tick 265: legacy "inventory" field tolerated for backward compat
	# with pre-v3.x saves (carried a {} placeholder for an unimplemented
	# party-wide pouch). Per-character inventories live on Combatant
	# and load via the party path above — nothing to do here.

	# Apply game state
	if data.has("game_state") and GameState:
		GameState.from_dict(data["game_state"])
		# from_dict copies game_state.player_party over the party rescue above. Revive again when this file carried a party.
		var carried_party := data.has("party")
		var gs_variant: Variant = data["game_state"]
		if gs_variant is Dictionary and (gs_variant as Dictionary).has("player_party"):
			carried_party = true
		if carried_party:
			_revive_wiped_party_snapshot()
		# Pre-history files omit save_history. Clear here, not in GameState: rewind snapshots omit the key on purpose and must keep the live ring.
		if data["game_state"] is Dictionary and not (data["game_state"] as Dictionary).has("save_history") and "save_history" in GameState:
			GameState.save_history.clear()
		# Old files omit party_formation. Reset to V-Formation here, not in GameState: partial applies omit the key on purpose and must keep the live row.
		if data["game_state"] is Dictionary and not (data["game_state"] as Dictionary).has("party_formation") and GameState.has_method("_write_party_formation"):
			GameState._write_party_formation(0)

	## Tick 364: type-guard automation/records reads. Pre-fix a save
	## with automation=null/int/string crashed at automation_data.has()
	## with `Invalid call .has on Nil`, and the direct typed-Dictionary
	## assignments below crashed with `Trying to assign value of type
	## 'X' to a variable of type 'Dictionary'`. Same defensive shape as
	## tick 362/363's other save-load guards.
	# Apply automation stats
	if data.has("automation"):
		var automation_data: Variant = data["automation"]
		if automation_data is Dictionary:
			# Restore region crack levels
			if automation_data.has("region_crack_levels") and AutogrindSystem:
				var rcl: Variant = automation_data["region_crack_levels"]
				if rcl is Dictionary:
					AutogrindSystem.region_crack_levels = rcl
				else:
					push_warning("[SaveSystem] _apply_save_data: automation.region_crack_levels malformed (type=%s) — keeping current" % typeof(rcl))
			# Restore learned patterns for adaptive AI
			if automation_data.has("learned_patterns") and AutogrindSystem:
				var lp: Variant = automation_data["learned_patterns"]
				if lp is Dictionary:
					AutogrindSystem.learned_patterns = lp
				else:
					push_warning("[SaveSystem] _apply_save_data: automation.learned_patterns malformed (type=%s) — keeping current" % typeof(lp))
		else:
			push_warning("[SaveSystem] _apply_save_data: automation block malformed (type=%s) — skipping automation restore" % typeof(automation_data))

	# Restore one-shot records
	if data.has("one_shot_records"):
		var osr: Variant = data["one_shot_records"]
		if osr is Dictionary:
			one_shot_records = osr
		else:
			push_warning("[SaveSystem] _apply_save_data: one_shot_records malformed (type=%s) — keeping current" % typeof(osr))

	# Restore autobattle records
	if data.has("autobattle_records"):
		var ar: Variant = data["autobattle_records"]
		if ar is Dictionary:
			autobattle_records = ar
		else:
			push_warning("[SaveSystem] _apply_save_data: autobattle_records malformed (type=%s) — keeping current" % typeof(ar))

	## Tick 417: restore encounter state — pairs with the save-side
	## persistence in _create_save_data so a mid-Repel save+quit
	## doesn't lose the remaining protection.
	if data.has("encounter_state") and EncounterSystem:
		var raw_es: Variant = data["encounter_state"]
		if raw_es is Dictionary:
			# Per-field type-guarded reads so a partial save (missing
			# one of the two fields) doesn't reset the other to default.
			if raw_es.has("repel_steps_remaining"):
				EncounterSystem.repel_steps_remaining = max(0, int(raw_es["repel_steps_remaining"]))
			if raw_es.has("steps_since_last_encounter"):
				EncounterSystem.steps_since_last_encounter = max(0, int(raw_es["steps_since_last_encounter"]))
		else:
			push_warning("[SaveSystem] _apply_save_data: encounter_state malformed (type=%s) — keeping current" % typeof(raw_es))

	# The sprung plate is not in the file. Quit to Title leaves it armed; every load must drop it or the next step is a fight.
	if EncounterSystem:
		EncounterSystem.forced_encounter_next_step = false


func _deserialize_party(party_data: Array) -> void:
	"""Deserialize party members.

	Bug fix (2026-04-30): old saves with `white_mage`/`black_mage`/`thief`
	job IDs were stuffed into player_party verbatim. Combatant.from_dict
	resolves aliases at the live-Combatant level, but this dict array is
	consumed by menus / shops / load-time UI before Combatants are
	constructed — those readers saw the legacy IDs and rendered wrong
	job sprites/labels. Now we resolve aliases here too so player_party
	contains canonical IDs.
	"""
	if not (GameState and "player_party" in GameState):
		return
	var resolved: Array[Dictionary] = []
	var job_system = get_node_or_null("/root/JobSystem")
	for entry in party_data:
		if not (entry is Dictionary):
			continue
		var copy = entry.duplicate(true)
		if job_system:
			# Top-level job_id (used by both legacy synth and new to_dict).
			if copy.has("job_id") and copy["job_id"] is String:
				copy["job_id"] = job_system.resolve_job_id(copy["job_id"])
			# Legacy "job" string field used by old save metadata.
			if copy.has("job") and copy["job"] is String:
				copy["job"] = job_system.resolve_job_id(copy["job"])
			# Secondary job ID.
			if copy.has("secondary_job_id") and copy["secondary_job_id"] is String:
				copy["secondary_job_id"] = job_system.resolve_job_id(copy["secondary_job_id"])
			# job_profiles keys are "primary:secondary" tuples — re-key under
			# resolved IDs so per-job memory survives the rename.
			if copy.has("job_profiles") and copy["job_profiles"] is Dictionary:
				var resolved_profiles := {}
				for key in copy["job_profiles"]:
					var parts = key.split(":")
					var rk = job_system.resolve_job_id(parts[0])
					if parts.size() > 1 and parts[1] != "":
						rk += ":" + job_system.resolve_job_id(parts[1])
					else:
						rk += ":"
					resolved_profiles[rk] = copy["job_profiles"][key]
				copy["job_profiles"] = resolved_profiles
		resolved.append(copy)
	GameState.player_party = resolved
	# Existing poisoned saves must still load playable — a full KO comes back at 1 HP.
	_revive_wiped_party_snapshot()


# Tick 265: _deserialize_inventory removed alongside its sibling.
# Was an empty `pass` since 2025. Per-character inventory comes back
# via Combatant.from_dict on the party path.


## File I/O
func _write_save_file(slot: int, data: Dictionary) -> bool:
	"""Write save data to file"""
	## Cleared here as well as in save_game: the three exits below are the only places that know
	## WHICH failure it was, and a private helper that depends on every caller having cleared is
	## the dependence the share channel had to remove. Several tests call this directly.
	_last_save_reason = ""
	var file_path = _get_save_path(slot)

	## Serialized BEFORE any open: FileAccess.WRITE truncates on open, so every line between
	## the open and the store is a window in which the slot is 0 bytes on disk.
	var json_string = JSON.stringify(data, "\t")

	## Staged, then renamed into place. A process that dies mid-write leaves the .new file
	## rather than an empty slot, so the previous save survives until this one is complete.
	var staged = file_path + ".new"
	var file = FileAccess.open(staged, FileAccess.WRITE)
	if not file:
		## Tick 181: surface save-write failures via push_warning.
		## Pre-fix print() only — silent failure. SaveSystem returned
		## false, the save UI sometimes still showed "Saved!" toast
		## depending on caller. push_warning + FileAccess error code
		## gives diagnostic surface (perms / disk full / RO FS).
		_last_save_reason = "the save file could not be created (%s) — your previous save in slot %d is intact and this save did not happen" % [error_string(FileAccess.get_open_error()), slot]
		push_warning("[SaveSystem] _write_save_file: could not open '%s' for write (error: %s)" % [staged, FileAccess.get_open_error()])
		return false

	file.store_string(json_string)
	## ⛔ STAGING DOES NOT COVER A SHORT WRITE. `rename` is METADATA and SUCCEEDS on a full disk,
	## so a truncated payload is moved over the previous good save and this returns true.
	## The open-guard above names "disk full" and cannot see it: creating an empty file costs no
	## blocks — the failure lands here, at store_string. Checked BEFORE the rename so a partial
	## save never reaches the slot. Same idiom as the seven other staged writers in src/.
	var werr: int = file.get_error()
	file.close()
	if werr != OK:
		_last_save_reason = "only part of the save reached the disk (%s) — it may be full. Your previous save in slot %d is intact and this save did not happen" % [error_string(werr), slot]
		push_warning("[SaveSystem] _write_save_file: write to '%s' FAILED (error: %d) — disk full or quota. The previous save in slot %d is intact and this save did not happen." % [staged, werr, slot])
		DirAccess.remove_absolute(staged)
		return false

	var err := DirAccess.rename_absolute(staged, file_path)
	if err != OK:
		_last_save_reason = "the new save could not be moved into place (%s) — your previous save in slot %d is intact and this save did not happen" % [error_string(err), slot]
		push_warning("[SaveSystem] _write_save_file: could not move '%s' into place (error: %d) — the previous save in slot %d is intact and this save did not happen." % [staged, err, slot])
		DirAccess.remove_absolute(staged)
		return false

	return true


func _read_save_file(slot: int) -> Dictionary:
	"""Read save data from file"""
	var file_path = _get_save_path(slot)

	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file:
		## Tick 181: surface save-read failures. Pre-fix print()
		## only — load silently returned {} which the title-screen
		## CONTINUE button treated as "no save"; player saw their
		## save disappear with no hint why.
		_last_load_reason = "the save file could not be opened (%s)" % error_string(FileAccess.get_open_error())
		push_warning("[SaveSystem] _read_save_file: could not open '%s' for read (error: %s)" % [file_path, FileAccess.get_open_error()])
		return {}

	var json_string = file.get_as_text()
	file.close()

	var json = JSON.new()
	if json.parse(json_string) != OK:
		## +1 because JSON.get_error_line() is 0-BASED and anything the player opens the file in
		## counts from 1. A "line 0" is a number that cannot be found.
		_last_load_reason = "the save file is not valid JSON — %s (line %d)" % [json.get_error_message(), json.get_error_line() + 1]
		push_warning("[SaveSystem] _read_save_file: failed to parse '%s' as JSON: %s" % [file_path, json.get_error_message()])
		return {}

	# Validate that parsed data is a Dictionary
	if not json.data is Dictionary:
		_last_load_reason = "the save file is valid JSON but not a save — its top level is a %s, not an object" % ["list" if json.data is Array else "single value"]
		push_warning("[SaveSystem] _read_save_file: '%s' parsed but root is not a Dictionary (type=%s) — invalid save" % [file_path, typeof(json.data)])
		return {}

	_backup_before_migrate(file_path, json.data)
	return _migrate_stat_denomination(json.data, slot)


## Bring a save written at an older stat scale up to the current one.
##
## Lives HERE, at the file boundary, not in Combatant.from_dict — that deserializer is also fed by
## tests, time-rewind restore and in-memory snapshots whose values are already current, and
## migrating there multiplied fixtures that were never saves (14 red tests said so).
## A file on disk is the only input that can predate the denomination.
## The values a load just APPLIED, for the log: a setting is otherwise visible only when changed. Never BYOK.
const LOGGED_SETTINGS := ["text_size_scale", "color_blind_mode", "reduce_flashes", "screen_shake_enabled", "default_battle_speed", "encounter_rate_multiplier", "dash_always_on", "sound_delay_ms", "llm_enabled", "voiced_dialogue_enabled"]


static func applied_settings_summary() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var gs: Node = tree.root.get_node_or_null("GameState") if tree and tree.root else null
	if gs == null:
		return "GameState unavailable"
	var parts: PackedStringArray = []
	for key in LOGGED_SETTINGS:
		if key in gs:
			parts.append("%s=%s" % [key, str(gs.get(key))])
	return ", ".join(parts)


## The balance spectrum (.758) rewrites an old save's stat blocks; this suffix keeps the untouched original beside it.
const PRE_SPECTRUM_BACKUP_SUFFIX := ".pre-balance"
## What .758 named the same backup (cowir-main 20831): one already on disk under it still counts as the backup.
const LEGACY_SPECTRUM_BACKUP_SUFFIXES := [".pre-v757"]


## Copy a save's original bytes aside the first time it is loaded in an older denomination, so reverting the build plus this file undoes the migration.
func _backup_before_migrate(file_path: String, data: Dictionary) -> void:
	var gs: Variant = data.get("game_state")
	var party: Variant = (gs as Dictionary).get("player_party") if gs is Dictionary else null
	if not (party is Array):
		return
	var stale := false
	for entry in (party as Array):
		if entry is Dictionary and Combatant.save_needs_migration(entry as Dictionary):
			stale = true
			break
	var backup := file_path + PRE_SPECTRUM_BACKUP_SUFFIX
	if not stale or FileAccess.file_exists(backup):
		return
	for legacy in LEGACY_SPECTRUM_BACKUP_SUFFIXES:
		if FileAccess.file_exists(file_path + str(legacy)):
			return
	var bytes := FileAccess.get_file_as_bytes(file_path)
	if bytes.is_empty():
		push_warning("[SaveSystem] could not read '%s' to back it up before migrating it" % file_path)
		return
	## Written aside and renamed into place, so a backup that exists is always complete (cowir-adhoc 20758).
	var staged := backup + ".tmp"
	var out := FileAccess.open(staged, FileAccess.WRITE)
	if out == null:
		push_warning("[SaveSystem] could not back up '%s' before migrating it (%s)" % [file_path, error_string(FileAccess.get_open_error())])
		return
	## store_string, the one write form this file allows (a save is UTF-8 JSON); the byte compare below refuses any other file.
	out.store_string(bytes.get_string_from_utf8())
	out.close()
	if FileAccess.get_file_as_bytes(staged) != bytes or DirAccess.rename_absolute(staged, backup) != OK:
		push_warning("[SaveSystem] the backup of '%s' did not complete; it will be retried on the next load" % file_path)
		DirAccess.remove_absolute(staged)
		return
	WebSaveStore.keep(backup)
	print("[SAVE] backed up %s to %s before the stat migration" % [file_path, backup])


func _migrate_stat_denomination(data: Dictionary, slot: int = -1) -> Dictionary:
	var gs: Variant = data.get("game_state")
	if not (gs is Dictionary):
		return data
	var party: Variant = (gs as Dictionary).get("player_party")
	if not (party is Array):
		return data
	var migrated: int = 0
	for i in (party as Array).size():
		var entry: Variant = (party as Array)[i]
		if not (entry is Dictionary):
			continue
		var before: int = int((entry as Dictionary).get("max_hp", 0))
		(party as Array)[i] = Combatant.migrate_stat_scale(entry as Dictionary)
		if int(((party as Array)[i] as Dictionary).get("max_hp", 0)) != before:
			migrated += 1
	if migrated > 0 and (slot < 0 or not _migration_reported.has(slot)):
		_migration_reported[slot] = true
		push_warning("[SaveSystem] migrated %d party member(s) to stat scale ×%d — this save "
			% [migrated, Combatant.STAT_SCALE]
			+ "was written in an older stat denomination (the 2026-10-31 spectrum curve divides ×10-era stats back down and moves levels onto its ladder)")
	return data


func _get_save_path(slot: int) -> String:
	"""Get file path for a save slot"""
	return SAVE_DIR + "save_%02d.json" % slot


func _ensure_save_directory() -> void:
	"""Create save directory if it doesn't exist"""
	var dir = DirAccess.open("user://")
	if dir:
		if not dir.dir_exists("saves"):
			dir.make_dir("saves")
			print("Created save directory: user://saves/")


const SETTINGS_PATH = "user://settings.json"


## A v3 battle_speed_index on today's ladder: the old default (index 0) moves to the new default,
## every other rung keeps the exact speed the player picked. -1 for an index the old ladder lacked.
static func migrate_v3_speed_index(v3_index: int) -> int:
	var legacy: Array[float] = BattleSpeed.LEGACY_V3_BATTLE_SPEEDS
	if v3_index < 0 or v3_index >= legacy.size():
		return -1
	if v3_index == 0:
		return BattleSpeed.DEFAULT_BATTLE_SPEED_INDEX
	return BattleSpeed.BATTLE_SPEEDS.find(legacy[v3_index])


## A v4 battle_speed_index on today's ladder: every rung keeps the exact speed the player picked. -1 for an index the v4 ladder lacked.
static func migrate_v4_speed_index(v4_index: int) -> int:
	var legacy: Array[float] = BattleSpeed.LEGACY_V4_BATTLE_SPEEDS
	if v4_index < 0 or v4_index >= legacy.size():
		return -1
	return BattleSpeed.BATTLE_SPEEDS.find(legacy[v4_index])


func save_settings() -> void:
	"""Save global game settings (battle speed, audio, display options)."""
	var settings = {
		"version": 2,
		"speed_scale_v2": true,
		"speed_scale_v3": true,
		"speed_scale_v4": true,
		"speed_scale_v5": true,
		"battle_speed_index": BattleSpeed.index,
		"show_controller_overlay": GameState.show_controller_overlay if GameState else true,
		"battle_fx_flags": GameState.battle_fx_flags if GameState else {},
		"master_volume": AudioServer.get_bus_volume_db(0),
	}
	## Autogrind safety limits (.310 made them settable; per-session until now, so a player who set
	## stop-at-50% silently got 20% next launch — worse for a safety net than for a speed preference).
	## ⚠️ ONLY the four a player can actually change. corruption_limit is deliberately excluded: it
	## gates system collapse, no UI edits it, and persisting a value only CODE sets means a later
	## rebalance is silently overridden by every old settings.json on disk.
	var ag: Node = get_node_or_null("/root/AutogrindSystem")
	if ag != null and "interrupt_rules" in ag:
		var keep := {}
		for k in ["hp_threshold", "max_battles", "party_death", "item_depleted"]:
			if ag.interrupt_rules.has(k):
				keep[k] = ag.interrupt_rules[k]
		settings["autogrind_interrupt_rules"] = keep
	if GameState:
		settings["music_volume"] = GameState.music_volume
		settings["sfx_volume"] = GameState.sfx_volume
		settings["voice_volume"] = GameState.voice_volume
		settings["text_speed"] = GameState.text_speed
		# Tick 222: accessibility text scale.
		if "text_size_scale" in GameState:
			settings["text_size_scale"] = GameState.text_size_scale
		# Tick 226: color-blind palette.
		if "color_blind_mode" in GameState:
			settings["color_blind_mode"] = GameState.color_blind_mode
		if "reduce_flashes" in GameState:
			settings["reduce_flashes"] = GameState.reduce_flashes
		settings["sound_delay_ms"] = GameState.sound_delay_ms
		settings["encounter_rate_multiplier"] = GameState.encounter_rate_multiplier
		settings["screen_shake_enabled"] = GameState.screen_shake_enabled
		settings["advance_commits_at_limit"] = GameState.advance_commits_at_limit
		settings["left_right_confirm"] = GameState.left_right_confirm
		if "voiced_dialogue_enabled" in GameState:
			settings["voiced_dialogue_enabled"] = GameState.voiced_dialogue_enabled
		settings["companion_menu_tips"] = GameState.companion_menu_tips
		settings["default_battle_speed"] = GameState.default_battle_speed
		settings["debug_log_enabled"] = GameState.debug_log_enabled
		settings["debug_all_pcs_unlocked"] = GameState.debug_all_pcs_unlocked
		# Wave C: persist the dynamic-dialogue master switch alongside other
		# UX preferences so the SettingsMenu toggle survives a relaunch.
		if "llm_enabled" in GameState:
			settings["llm_enabled"] = GameState.llm_enabled
		# Phase 1: persist the LLM-strategic-boss flag (opt-in).
		if "boss_llm_strategy_enabled" in GameState:
			settings["boss_llm_strategy_enabled"] = GameState.boss_llm_strategy_enabled
		# Party LLM dialogue flag (opt-in).
		if "party_llm_dialogue_enabled" in GameState:
			settings["party_llm_dialogue_enabled"] = GameState.party_llm_dialogue_enabled
		# tick 42: LLM-guided rebalance daemon flag (opt-in).
		if "llm_rebalance_enabled" in GameState:
			settings["llm_rebalance_enabled"] = GameState.llm_rebalance_enabled
		# Item 9: dash always-on toggle (testing/accessibility).
		if "dash_always_on" in GameState:
			settings["dash_always_on"] = GameState.dash_always_on
			settings["remote_walks"] = GameState.remote_walks
		# BYOK (Bring Your Own Key) — user-provided cloud LLM config.
		# Gated off in web builds (browser sandbox can't hold secrets
		# safely). Same gate as llm_enabled. The API key is sensitive;
		# treat the settings.json file as containing a secret. Per-
		# machine, NOT per-save.
		if not OS.has_feature("web"):
			if "llm_custom_backend_enabled" in GameState:
				settings["llm_custom_backend_enabled"] = GameState.llm_custom_backend_enabled
			if "llm_custom_base_url" in GameState:
				settings["llm_custom_base_url"] = GameState.llm_custom_base_url
			if "llm_custom_api_format" in GameState:
				settings["llm_custom_api_format"] = GameState.llm_custom_api_format
			if "llm_custom_model" in GameState:
				settings["llm_custom_model"] = GameState.llm_custom_model
			if "llm_custom_api_key" in GameState:
				settings["llm_custom_api_key"] = GameState.llm_custom_api_key
			for f in ["tts_live_enabled", "tts_server_url", "tts_model", "llm_local_server_path", "llm_local_model_path"]:
				if f in GameState:
					settings[f] = GameState.get(f)
	## Same staging as _write_save_file, and for a sharper reason: load_settings' own docstring
	## records that a crash mid-write has ALREADY left an empty settings.json in the wild.
	var json_string := JSON.stringify(settings, "\t")
	var staged := SETTINGS_PATH + ".new"
	var file = FileAccess.open(staged, FileAccess.WRITE)
	if file == null:
		## Was a bare `if file:` with no else — a settings save that could not open said nothing
		## at all, which is why the truncation it caused was never traced back to this line.
		push_warning("[SaveSystem] save_settings: could not open '%s' for write (error: %s) — settings NOT saved." % [staged, FileAccess.get_open_error()])
		return
	file.store_string(json_string)
	## Same short-write hole as _write_save_file: the rename succeeds on a full disk and moves a
	## truncated settings.json into place. Load-bearing here for the reason the removal below is —
	## this file holds the BYOK API key, and a half-written one is what load_settings' docstring
	## already records seeing in the wild.
	var werr: int = file.get_error()
	file.close()
	if werr != OK:
		push_warning("[SaveSystem] save_settings: write to '%s' FAILED (error: %d) — disk full or quota. The previous settings, including any BYOK key, are intact and this save did not happen." % [staged, werr])
		DirAccess.remove_absolute(staged)
		return
	var err := DirAccess.rename_absolute(staged, SETTINGS_PATH)
	if err != OK:
		## The removal is LOAD-BEARING here and merely tidy in _write_save_file, which is the one
		## asymmetry the shared idiom does not encode: settings.json holds the BYOK API key.
		push_warning("[SaveSystem] save_settings: could not move '%s' into place (error: %d) — the previous settings, including any BYOK key, are intact and this save did not happen." % [staged, err])
		var rm := DirAccess.remove_absolute(staged)
		if rm != OK:
			## A same-named staging file IS truncated by the next save — but a player who
			## configures BYOK once may never trigger another one, so this orphan is unbounded.
			push_error("[SaveSystem] save_settings: '%s' could NOT be removed (error: %d) and may contain your API key in plaintext. Delete it manually." % [staged, rm])
		return
	WebSaveStore.keep(SETTINGS_PATH)


func load_settings() -> void:
	"""Load and apply global game settings.

	Tick 347: 3-stage loud-fail on the post-existence failure paths
	(open / parse / non-Dict root). Pre-fix every failure mode silently
	returned and the player lost ALL their settings (volume, text speed,
	controller overlay, etc.) with zero diagnostic. Common cause: game
	crashed mid-write, leaving an empty / truncated settings.json.

	The file-missing case stays silent — first-launch players don't
	have a settings file.
	"""
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var file = FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if not file:
		push_warning("[SaveSystem] settings.json exists but FileAccess.open failed (error %d) — settings reset to defaults this session" % FileAccess.get_open_error())
		return
	var json = JSON.new()
	var parse_result: int = json.parse(file.get_as_text())
	file.close()
	if parse_result != OK:
		push_warning("[SaveSystem] settings.json parse error: %s — likely corrupted by interrupted write; settings reset to defaults" % json.get_error_message())
		return
	if not (json.data is Dictionary):
		push_warning("[SaveSystem] settings.json parsed but root is not a Dictionary (got %s) — file shape changed; settings reset to defaults" % typeof(json.data))
		return

	var settings = json.data
	# Battle speed — speed_scale_v3 migration (struktured 2026-07-11: the
	# old "0.5x" pacing IS the correct default, relabeled "1x" = engine
	# 0.25). Pre-v3 files one-time reset to the new default; users re-pick
	# if they want fast. Same pattern as the v2 raw-engine-label reset.
	# applied_speed_index stays -1 unless this file's index was actually stored.
	## speed_scale_v4 (struktured 2026-10-30): a 1.5x rung went in at index 1 and became the default.
	## A v3 file's index is read against the old ladder; only the old default moves to the new one.
	var applied_speed_index := -1
	if not settings.get("speed_scale_v3", false):
		BattleSpeed.index = BattleSpeed.DEFAULT_BATTLE_SPEED_INDEX
		if GameState:
			GameState.default_battle_speed = BattleSpeed.DEFAULT_BATTLE_SPEED
	elif settings.has("battle_speed_index"):
		var idx = int(settings["battle_speed_index"])
		if not settings.get("speed_scale_v4", false):
			idx = migrate_v3_speed_index(idx)
		elif not settings.get("speed_scale_v5", false):
			idx = migrate_v4_speed_index(idx)
		if idx >= 0 and idx < BattleSpeed.BATTLE_SPEEDS.size():
			BattleSpeed.index = idx
			applied_speed_index = idx

	## Autogrind safety limits. Through set_interrupt_rules, which MERGES and CLAMPS — so an old or
	## hand-edited settings.json cannot inject an out-of-range stop (a net that never fires looks
	## exactly like one switched off) and an absent key simply keeps the shipped default.
	var ag_load: Node = get_node_or_null("/root/AutogrindSystem")
	if ag_load != null and ag_load.has_method("set_interrupt_rules") and settings.has("autogrind_interrupt_rules"):
		var stored = settings["autogrind_interrupt_rules"]
		if stored is Dictionary:
			ag_load.set_interrupt_rules(stored)
		else:
			push_warning("[SaveSystem] autogrind_interrupt_rules is %s, not a Dictionary — hand-edited; autogrind safety limits keep their defaults" % typeof(stored))

	# Controller overlay
	if GameState and settings.has("show_controller_overlay"):
		GameState.show_controller_overlay = settings["show_controller_overlay"]

	if GameState and settings.has("battle_fx_flags") and settings["battle_fx_flags"] is Dictionary:
		GameState.battle_fx_flags = settings["battle_fx_flags"]

	# Master volume — clamp to safe range. Pre-fix (2026-04-30) a corrupt
	# or hand-edited settings.json could push the bus to +60 dB, instant
	# ear damage. Godot's documented audio bus range is -80..+24 dB; we
	# cap at +6 dB to leave 18 dB of headroom against clipping.
	if settings.has("master_volume"):
		var mv = clampf(float(settings["master_volume"]), -80.0, 6.0)
		AudioServer.set_bus_volume_db(0, mv)

	# Extended settings — every numeric field clamped to its sane range.
	const VALID_TEXT_SPEEDS = ["slow", "normal", "fast", "instant"]
	if GameState:
		if settings.has("music_volume"):
			GameState.music_volume = clampi(int(settings["music_volume"]), 0, 100)
			if SoundManager and SoundManager.has_method("set_music_volume"):
				SoundManager.set_music_volume(GameState.music_volume / 100.0)
		if settings.has("sfx_volume"):
			GameState.sfx_volume = clampi(int(settings["sfx_volume"]), 0, 100)
			if SoundManager and SoundManager.has_method("set_sfx_volume"):
				SoundManager.set_sfx_volume(GameState.sfx_volume / 100.0)
		if settings.has("voice_volume"):
			GameState.voice_volume = clampi(int(settings["voice_volume"]), 0, 100)
			if SoundManager and SoundManager.has_method("set_voice_volume"):
				SoundManager.set_voice_volume(GameState.voice_volume / 100.0)
		if settings.has("text_speed"):
			var ts = str(settings["text_speed"])
			GameState.text_speed = ts if ts in VALID_TEXT_SPEEDS else "normal"
		if settings.has("text_size_scale"):
			# Tick 222: clamp to the valid preset range [0.8, 2.0] — defends against legacy/corrupt saves.
			## Also through the setter: loading a save changes the scale as surely as Settings does, and the
			## setter clamps to the same [0.8, 2.0] range this line did.
			GameState.set_text_size_scale(float(settings["text_size_scale"]))
		if settings.has("color_blind_mode"):
			# Tick 226: bool flag, no clamping needed but coerce to bool defensively.
			GameState.color_blind_mode = bool(settings["color_blind_mode"])
		if settings.has("reduce_flashes"):
			GameState.reduce_flashes = bool(settings["reduce_flashes"])
		if settings.has("sound_delay_ms"):
			GameState.sound_delay_ms = clampi(int(settings["sound_delay_ms"]), 0, GameState.SOUND_DELAY_MAX_MS)
		if settings.has("encounter_rate_multiplier"):
			# UI exposes 0.0 (off) to 2.0 (double rate); clamp accordingly.
			GameState.encounter_rate_multiplier = clampf(float(settings["encounter_rate_multiplier"]), 0.0, 2.0)
		if settings.has("screen_shake_enabled"):
			GameState.screen_shake_enabled = bool(settings["screen_shake_enabled"])
		if settings.has("advance_commits_at_limit"):
			GameState.advance_commits_at_limit = bool(settings["advance_commits_at_limit"])
		# Absent key stays off. An old settings.json must not inherit confirm-on-Left.
		if settings.has("left_right_confirm"):
			GameState.left_right_confirm = bool(settings["left_right_confirm"])
		elif "left_right_confirm" in GameState:
			GameState.left_right_confirm = false
		# Absent key stays off until struktured rules a default.
		if settings.has("voiced_dialogue_enabled") and "voiced_dialogue_enabled" in GameState:
			GameState.voiced_dialogue_enabled = bool(settings["voiced_dialogue_enabled"])
		elif "voiced_dialogue_enabled" in GameState:
			GameState.voiced_dialogue_enabled = false
		# Absent key is ON: a settings.json from before the tips existed gets them.
		GameState.companion_menu_tips = bool(settings.get("companion_menu_tips", true))
		# v3-gated: a pre-v3 file's stale engine value silently UNDID the speed migration 40 lines above
		if settings.has("default_battle_speed") and settings.get("speed_scale_v3", false):
			# Validate against actual BATTLE_SPEEDS — fall back to the default if drift.
			var raw_speed = float(settings["default_battle_speed"])
			if not settings.get("speed_scale_v4", false) and is_equal_approx(raw_speed, BattleSpeed.LEGACY_V3_BATTLE_SPEEDS[0]):
				raw_speed = BattleSpeed.DEFAULT_BATTLE_SPEED
			GameState.default_battle_speed = raw_speed if (raw_speed in BattleSpeed.BATTLE_SPEEDS) else BattleSpeed.DEFAULT_BATTLE_SPEED
		# Index is what the next battle applies; a stale default lit the wrong chip after save.
		if applied_speed_index >= 0:
			GameState.default_battle_speed = BattleSpeed.BATTLE_SPEEDS[applied_speed_index]
		# Absent key stays off. An old settings.json that never set this must not turn the overlay on.
		if settings.has("debug_log_enabled"):
			GameState.debug_log_enabled = bool(settings["debug_log_enabled"])
			if DebugLogOverlay and DebugLogOverlay.has_method("set_enabled"):
				DebugLogOverlay.set_enabled(GameState.debug_log_enabled)
		elif "debug_log_enabled" in GameState:
			GameState.debug_log_enabled = false
			if DebugLogOverlay and DebugLogOverlay.has_method("set_enabled"):
				DebugLogOverlay.set_enabled(false)
		if settings.has("debug_all_pcs_unlocked"):
			GameState.debug_all_pcs_unlocked = bool(settings["debug_all_pcs_unlocked"])
		# Wave C: dynamic-dialogue preference. Push to LLMService so the
		# autoload's runtime gate matches the persisted choice.
		if settings.has("llm_enabled") and "llm_enabled" in GameState:
			GameState.llm_enabled = bool(settings["llm_enabled"])
			var svc: Node = get_node_or_null("/root/LLMService")
			if svc and "llm_enabled" in svc:
				svc.llm_enabled = GameState.llm_enabled
		# Phase 1: load the LLM-strategic-boss flag if present.
		if settings.has("boss_llm_strategy_enabled") and "boss_llm_strategy_enabled" in GameState:
			GameState.boss_llm_strategy_enabled = bool(settings["boss_llm_strategy_enabled"])
		if settings.has("party_llm_dialogue_enabled") and "party_llm_dialogue_enabled" in GameState:
			GameState.party_llm_dialogue_enabled = bool(settings["party_llm_dialogue_enabled"])
		if settings.has("llm_rebalance_enabled") and "llm_rebalance_enabled" in GameState:
			GameState.llm_rebalance_enabled = bool(settings["llm_rebalance_enabled"])
		if settings.has("dash_always_on") and "dash_always_on" in GameState:
			GameState.dash_always_on = bool(settings["dash_always_on"])
		# Only a real true: an older file has no key, and a damaged one must not stop the rest loading.
		GameState.remote_walks = str(settings.get("remote_walks", false)) == "true"
		# BYOK load. Web build skips this — the fields stay at their
		# struct-default empty strings, so even a settings.json
		# transplanted FROM a desktop save into a web export can't
		# leak the key into web logic. Belt-and-suspenders.
		if not OS.has_feature("web"):
			if settings.has("llm_custom_backend_enabled") and "llm_custom_backend_enabled" in GameState:
				GameState.llm_custom_backend_enabled = bool(settings["llm_custom_backend_enabled"])
			if settings.has("llm_custom_base_url") and "llm_custom_base_url" in GameState:
				GameState.llm_custom_base_url = str(settings["llm_custom_base_url"])
			if settings.has("llm_custom_api_format") and "llm_custom_api_format" in GameState:
				var fmt: String = str(settings["llm_custom_api_format"])
				GameState.llm_custom_api_format = fmt if fmt in ["openai", "ollama"] else "openai"
			if settings.has("llm_custom_model") and "llm_custom_model" in GameState:
				GameState.llm_custom_model = str(settings["llm_custom_model"])
			if settings.has("llm_custom_api_key") and "llm_custom_api_key" in GameState:
				GameState.llm_custom_api_key = str(settings["llm_custom_api_key"])
			if settings.has("tts_live_enabled") and "tts_live_enabled" in GameState:
				GameState.tts_live_enabled = bool(settings["tts_live_enabled"])
			if settings.has("tts_server_url") and "tts_server_url" in GameState and str(settings["tts_server_url"]).strip_edges() != "":
				GameState.tts_server_url = str(settings["tts_server_url"]).strip_edges()
			if settings.has("tts_model") and "tts_model" in GameState and str(settings["tts_model"]).strip_edges() != "":
				GameState.tts_model = str(settings["tts_model"]).strip_edges()
			for f in ["llm_local_server_path", "llm_local_model_path"]:
				if settings.has(f) and f in GameState:
					GameState.set(f, str(settings[f]).strip_edges())

	print("[SAVE] Settings loaded (%s)" % applied_settings_summary())
