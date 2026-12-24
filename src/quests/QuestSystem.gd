extends Node

## QuestSystem — side-quest loader, state machine, and objective engine.
## Data: data/quests/*.json (one file per quest, schema per the 2026-07-01
## huddle: msgs 2107/2109/2111 — settled with cowir-story/main/autogrind/ai).
##
## State lives in GameState.quests: {quest_id: {state, objective_index}}
## with story-flag mirrors (flag_on_complete fields) so cutscenes, NPC
## dialogue, and the LLM prompt context can react without reading the dict.
##
## States: (absent) → "active" → "complete". "offered" is transient UI
## (decline keeps the quest offerable — no persistent offered state).
## Objective types v1: talk, custom (external flag emitters), fetch.
## kill_n arrives with the W3 hunts (gate: AutogrindSystem.is_battle_automated
## when manual_only — seam already merged and waiting).

signal quest_state_changed(quest_id: String, state: String)
signal objective_advanced(quest_id: String, objective_index: int)

const QUEST_DIR := "res://data/quests"
## Every file in QUEST_DIR, in listing order. Named here because an Android build stores files loose and asks the system about each one when a folder is listed (~1.2 s of boot on struktured's TV, 2026-12-22).
const QUEST_FILES: Array[String] = [
	"w1_eldertree_rangers_empty_house",
	"w1_frosthold_meltwater_clock",
	"w1_grimhollow_foremans_ledger",
	"w1_ironhaven_flame_speaks_wrong",
	"w1_sandrift_water_on_the_road",
	"world1_chapter_three",
	"world1_fools_spread",
	"world1_one_chicken_problem",
	"world1_thirty_seven",
	"world1_untested_edge",
	"world1_word_from_capital",
	"world2_acceptable_variance",
	"world2_configuration_pending",
	"world2_fine_print",
	"world2_forms_in_triplicate",
	"world2_relocated",
	"world2_wrong_blue",
	"world3_before_the_regulator",
	"world3_delay_in_everything",
	"world3_lamplighters_logic",
	"world3_scheduled_revelation",
	"world4_below_specification",
	"world4_deviation_report",
	"world4_form_exception_alpha",
	"world4_the_watercolors",
	"world4_words_per_conversation",
	"world5_allocated_never_freed",
	"world5_long_way_around",
	"world5_mutual_exclusion",
	"world5_termination_condition",
	"world6_before_she_left",
	"world6_last_appointment",
	"world6_the_last_thing",
]

var _quests: Dictionary = {}  # id → parsed quest JSON
var _last_reward_summary: String = ""  # set by _grant_rewards, consumed by _announce_rewards
## Orrery seam: cutscene_on_complete id stashed by _complete_quest, fired only after the turn-in dialogue unwinds (never mid-dialogue — it would letterbox over an open NPCDialogue and race the movement-lock restore)
var _pending_completion_cutscene: String = ""
## Most recently accepted/progressed quest — the HUD tracker follows
## this instead of arbitrary file-load order. Session-only (cosmetic).
var last_progressed_quest_id: String = ""


func _ready() -> void:
	_load_all()


func _load_all() -> void:
	_quests.clear()
	for quest_file in QUEST_FILES:
		var fname: String = quest_file + ".json"
		var path := QUEST_DIR + "/" + fname
		var text := FileAccess.get_file_as_string(path)
		if text == "":
			# Truncated write / export omission — as loud as a parse fail.
			push_warning("[QuestSystem] %s read EMPTY — skipped" % fname)
			continue
		var data = JSON.parse_string(text)
		if not (data is Dictionary) or not data.has("id"):
			push_warning("[QuestSystem] %s failed to parse — skipped" % fname)
			continue
		if not (data.get("objectives") is Array) or (data["objectives"] as Array).is_empty():
			# An objective-less quest accepts into a permanently
			# uncompletable "active" state — reject at load.
			push_warning("[QuestSystem] %s has no objectives — skipped" % fname)
			continue
		_quests[data["id"]] = data
	print("[QuestSystem] Loaded %d quests" % _quests.size())


## ── Read API (QuestLog UI + LLM prompt context consume these) ──

func get_quest(quest_id: String) -> Dictionary:
	return _quests.get(quest_id, {})


func get_all_ids() -> Array:
	return _quests.keys()


func get_state(quest_id: String) -> String:
	var entry: Dictionary = GameState.quests.get(quest_id, {})
	return entry.get("state", "")


func get_objective_index(quest_id: String) -> int:
	var entry: Dictionary = GameState.quests.get(quest_id, {})
	var idx: int = int(entry.get("objective_index", 0))
	# clamp out-of-range (shrunk quest data / save corruption is a shipped mechanic) — playable beats bricked
	var objectives: Array = get_quest(quest_id).get("objectives", [])
	if idx >= objectives.size() and not objectives.is_empty() and get_state(quest_id) == "active":
		push_warning("[QuestSystem] %s objective_index %d out of range (%d objectives) — clamped to final" % [quest_id, idx, objectives.size()])
		idx = objectives.size() - 1
		GameState.quests[quest_id]["objective_index"] = idx
	return idx


func get_by_state(state: String) -> Array:
	var out: Array = []
	for qid in _quests:
		if get_state(qid) == state:
			out.append(qid)
	return out


func get_active() -> Array:
	return get_by_state("active")


## ⛔ AUTHORED AHEAD OF ITS EMITTER. A custom objective advances ONLY through `notify_flag`, so a
## quest whose `required_flag` nothing in src/ or data/cutscenes/ ever sets can be ACCEPTED and then
## never advances — and there is no abandon, so it sits in the log and on the HUD tracker forever.
##
## ⚠️ MEASURED on this tree: 17 of 48 custom objectives across 10 quests had no emitter of any form,
## and THREE of those quests were reachably offerable from a PLACED giver —
## `world4_the_watercolors` (Shift Foreman Grix, Rivet Row, no prereq), `world5_termination_condition`
## (the Firewall Attendant, Node Prime, no prereq) and `world4_form_exception_alpha` (Dorrit, once
## the W4 chapter-2 cutscene has run). Talk, accept, and the quest is permanently stuck on step 2.
##
## 🔑 `markerless` was not enough: it suppresses the "!" in `giver_business_kind` and leaves the
## OFFER intact, so the quest is still acceptable by walking up and pressing the button.
## `wiring_pending` withholds the quest itself, and comes off in the same commit as its emitter —
## `test_a_custom_objective_has_an_emitter.gd` fails BOTH ways, so the key cannot outlive the gap
## it documents, or hide content that has since been wired.
## The ONLY reader of the key. Both consumers come through here so a rename cannot half-land,
## and so one mutation of this line can prove the whole gate.
func is_wiring_pending(quest_id: String) -> bool:
	return bool(get_quest(quest_id).get("wiring_pending", false))


## A quest is offerable when unstarted and its prereq flag (if any) is set.
## The giver's spawn_flag gates NPC VISIBILITY (plumbing side), not the offer.
func is_offerable(quest_id: String) -> bool:
	var q: Dictionary = get_quest(quest_id)
	if q.is_empty() or get_state(quest_id) != "":
		return false
	if is_wiring_pending(quest_id):
		return false
	var prereq: String = q.get("prereq_flag", "")
	return prereq == "" or _flag(prereq)


## ── State transitions ──

func accept(quest_id: String) -> void:
	if not is_offerable(quest_id):
		return
	GameState.quests[quest_id] = {"state": "active", "objective_index": 0}
	last_progressed_quest_id = quest_id
	quest_state_changed.emit(quest_id, "active")
	# Convention: when step 1 is talk-to-giver, accepting IS that talk.
	var q: Dictionary = get_quest(quest_id)
	var first: Dictionary = _objective(q, 0)
	if first.get("type", "") == "talk" and first.get("target_npc", "") == q.get("giver", {}).get("npc_id", ""):
		_complete_objective(quest_id, 0)


func _complete_objective(quest_id: String, index: int) -> void:
	var q: Dictionary = get_quest(quest_id)
	var obj: Dictionary = _objective(q, index)
	last_progressed_quest_id = quest_id
	# Fetch consumption (huddle + story ruling 2026-07-02): opt-in via
	# `"consume": true` on the objective — the item is narratively
	# TRADED (thirty_seven's returned book). Default keeps the item;
	# memento-shaped fetches (Rowan's-ribbon pattern) stay possible.
	if str(obj.get("type", "")) == "fetch" and bool(obj.get("consume", false)):
		var iid: String = str(obj.get("item_id", ""))
		var consume_count: int = int(obj.get("count", 1))
		var game_loop = get_tree().root.get_node_or_null("GameLoop")
		if iid != "" and game_loop and "party" in game_loop and not game_loop.party.is_empty():
			var holder = game_loop.party[0]
			if holder.has_method("remove_item"):
				holder.remove_item(iid, consume_count)
	var mirror: String = obj.get("flag_on_complete", "")
	if mirror != "":
		GameState.set_story_flag(mirror)
	var objectives: Array = q.get("objectives", [])
	if index + 1 < objectives.size():
		GameState.quests[quest_id]["objective_index"] = index + 1
		objective_advanced.emit(quest_id, index + 1)
	else:
		_complete_quest(quest_id)


func _complete_quest(quest_id: String) -> void:
	var q: Dictionary = get_quest(quest_id)
	GameState.quests[quest_id]["state"] = "complete"
	var mirror: String = q.get("flag_on_complete", "")
	if mirror != "":
		GameState.set_story_flag(mirror)
	_grant_rewards(q)
	# Turn-in flourish. Skipped when a completion cutscene follows — that scene
	# sets its own music and the stinger would be cut off mid-phrase.
	var chained: String = str(q.get("cutscene_on_complete", ""))
	if chained == "" and SoundManager:
		SoundManager.play_music("stinger_quest_complete")
	# Chain-quest cinematic (Orrery): stash only — the dialogue tail flushes it from a clean stack
	_pending_completion_cutscene = chained
	_record_quest_complete_event(quest_id, q)
	quest_state_changed.emit(quest_id, "complete")


## The finished quest as an EventLog fact, so an NPC's prompt can name it.
func _record_quest_complete_event(quest_id: String, q: Dictionary) -> void:
	var summary: String = EventLog.quest_complete_summary(str(q.get("title", "")))
	if summary == "" or GameState.event_log == null:
		return
	var giver: Variant = q.get("giver", {})
	GameState.event_log.record(
		EventLog.TYPE_QUEST_COMPLETE,
		summary,
		{"quest_id": quest_id, "giver": str((giver as Dictionary).get("npc_id", "")) if giver is Dictionary else ""}
	)


## Fires the stashed turn-in cinematic. Awaitable: holds the caller (and its movement lock) until the cutscene ends. Idempotent — clears the stash before playing.
func _flush_completion_cutscene() -> void:
	if _pending_completion_cutscene == "":
		return
	var cs := _pending_completion_cutscene
	_pending_completion_cutscene = ""
	# CutsceneDirector is GameLoop-owned (NOT an autoload) — reach it via the lazy accessor
	var game_loop = get_tree().root.get_node_or_null("GameLoop")
	if game_loop == null or not game_loop.has_method("get_cutscene_director"):
		push_warning("[QuestSystem] cutscene_on_complete '%s' dropped — no GameLoop/get_cutscene_director in tree" % cs)
		return
	await game_loop.get_cutscene_director().play_cutscene(cs)


func _grant_rewards(q: Dictionary) -> void:
	var rewards: Dictionary = q.get("rewards", {})
	var items: Array = rewards.get("items", [])
	# Per-lead-job reward swap (e.g. Bard gets the Unwritten Chord from Orrery).
	var variants: Dictionary = rewards.get("job_variants", {})
	var lead_job := _leader_job_id()
	if variants.has(lead_job):
		items = variants[lead_job].get("items", items)
	var summary_parts: Array = []
	var gold: int = int(rewards.get("gold", 0))
	if gold > 0:
		summary_parts.append("%d gold" % int(GameState.add_gold(gold)))
	var exp_total: int = int(rewards.get("exp", 0))
	var game_loop = get_tree().root.get_node_or_null("GameLoop")
	if exp_total > 0 and game_loop and "party" in game_loop:
		# Combatant's EXP method is gain_job_exp — the original
		# has_method("gain_exp") guard was ALWAYS false, so quest EXP
		# was silently never granted while the summary announced it.
		var exp_granted: bool = false
		for member in game_loop.party:
			if member.has_method("gain_job_exp"):
				member.gain_job_exp(exp_total)
				exp_granted = true
		if exp_granted:
			summary_parts.append("%d EXP" % exp_total)
	if game_loop and game_loop.party.size() > 0:
		for entry in items:
			var iid: String = entry.get("item_id", "")
			var count: int = int(entry.get("count", 1))
			if iid == "" or not game_loop.party[0].has_method("add_item"):
				continue
			## Weapons/armor/accessories must reach equipment_pool — the ONLY list the Equipment menu reads.
			if _route_reward_to_equipment_pool(game_loop, iid, count):
				summary_parts.append(_item_display_name(iid) + ("" if count <= 1 else " ×%d" % count))
				continue
			# An unresolvable id would become a phantom inventory entry
			# AND _item_display_name's pretty-case fallback would announce
			# the failure as success. Warn loudly; still grant (the id may
			# be a data-load ordering issue, not a typo).
			if ItemSystem and ItemSystem.get_item(iid).is_empty():
				push_warning("[QuestSystem] reward item '%s' does not resolve in items.json" % iid)
			game_loop.party[0].add_item(iid, count)
			summary_parts.append(_item_display_name(iid) + ("" if count <= 1 else " ×%d" % count))
	# Stashed for the completion dialogue to announce — grants happen
	# BEFORE the dialogue plays, so the summary rides until then.
	_last_reward_summary = "" if summary_parts.is_empty() else "Received: " + ", ".join(summary_parts) + "."


## world1_untested_edge rewards returned_sword (+140 atk); add_item alone made it a dead lore entry.
## Getters are called unguarded on purpose — a renamed catalog method must fail loudly, not skip silently.
## Fourth copy of this resolver (BattleManager/TreasureChest/ShopScene have their own); consolidation is a separate change.
func _route_reward_to_equipment_pool(game_loop, item_id: String, count: int) -> bool:
	if game_loop == null or EquipmentSystem == null or not "equipment_pool" in game_loop:
		return false
	var pool_key: String = ""
	if not EquipmentSystem.get_weapon(item_id).is_empty():
		pool_key = "weapons"
	elif not EquipmentSystem.get_armor(item_id).is_empty():
		pool_key = "armors"
	elif not EquipmentSystem.get_accessory(item_id).is_empty():
		pool_key = "accessories"
	if pool_key == "":
		return false
	if not game_loop.equipment_pool.has(pool_key):
		game_loop.equipment_pool[pool_key] = []
	## The pool is a multiset — equip_from_pool erases one entry, so count copies need count entries.
	for _i in range(maxi(1, count)):
		game_loop.equipment_pool[pool_key].append(item_id)
	if GameState:
		GameState.note_acquired(item_id)
	return true


## Was an ItemSystem-only copy of ItemNameResolver, blind to its ability and equipment steps, so a
## reward naming either announced a pretty-cased id. Tick 135 extracted the shared one after three
## such copies drifted apart and one locked in an "armor"/"armors" typo; this was a fourth.
func _item_display_name(item_id: String) -> String:
	return ItemNameResolver.resolve(item_id)


## Plays the stashed reward summary as a final dialogue line + the
## item_obtain chime. Rewards previously arrived in total silence —
## gold/EXP/items landed with no announcement of any kind.
func _announce_rewards(npc: Node) -> void:
	if _last_reward_summary == "":
		return
	var line: String = _last_reward_summary
	_last_reward_summary = ""
	if SoundManager:
		SoundManager.play_pickup("item_obtain")
	await _play_lines(npc, [{"speaker": "✦", "text": line}])


## ── Objective progression hooks (called by the plumbing) ──

## Dialogue emitters: talking to an NPC can satisfy a CUSTOM objective's flag
## (distinct from talk objectives, which target the NPC directly). The one v1
## case: the Guild scholar translating the Returned Sword's inscription —
## untested_edge step 2's dual-emitter path B (path A is the Mage light-spell
## interact at the rack). Table-driven so future dual-emitters slot in as data.
const DIALOGUE_EMITTERS: Dictionary = {
	# world3_before_the_regulator step 3 — Hartwick is not hidden behind a puzzle,
	# he is hidden behind nobody asking; the first talk after step 2 finds him.
	"cornelius_hartwick": [
		{"quest": "world3_before_the_regulator", "flag": "quest_world3_before_the_regulator_hartwick_found"},
	],
	"guild_scholar_scriptura": [
		{"quest": "world1_untested_edge", "flag": "quest_world1_untested_edge_inscription_read"},
	],
	# world2_relocated step 2 — learning where the Annex is. Any source fires:
	# Tyler's bike-kid intel or the mail carrier's route hint post-accept.
	"tyler_on_bike": [
		{"quest": "world2_relocated", "flag": "quest_world2_relocated_annex_found"},
	],
	# words_per_conversation step 2 — the compression puzzle. Voss restructures the petition
	# WITH the party; the emitter gates on the objective being current, so the accept-talk
	# (a talk objective) cannot satisfy it and the next conversation can.
	"union_rep_w4": [
		{"quest": "world4_words_per_conversation", "flag": "quest_world4_words_per_conversation_petition_restructured"},
	],
	"mail_carrier_w2": [
		{"quest": "world2_relocated", "flag": "quest_world2_relocated_annex_found"},
		# forms step 3 path (c): she files third-party as a federal employee —
		# the same talk then satisfies step 4's turn-in (one conversation).
		{"quest": "world2_forms_in_triplicate", "flag": "quest_world2_forms_in_triplicate_complaints_processed"},
	],
}

## Choice emitters: the current custom objective authors `choices` (label, optional requires_item, lines, optional sets); the player
## picks one at this NPC, its lines play, its `sets` variant flag and the step's flag are set. Cancel leaves the step open.
const CHOICE_EMITTERS: Dictionary = {
	"madame_orrery_w4": [
		{"quest": "world4_form_exception_alpha", "flag": "quest_world4_form_exception_alpha_countersigned"},
	],
	"union_rep_w4": [
		{"quest": "world4_form_exception_alpha", "flag": "quest_world4_form_exception_alpha_countersigned"},
	],
	"sprocket_brasston": [
		{"quest": "world4_below_specification", "flag": "quest_world4_below_specification_beacon_obtained"},
	],
	"dorrit_w4": [
		{"quest": "world4_the_watercolors", "flag": "quest_world4_the_watercolors_archive_located"},
	],
	"last_shopkeeper_w6": [
		{"quest": "world6_the_last_thing", "flag": "quest_world6_the_last_thing_items_recalled"},
	],
	"firewall_attendant_w5": [
		{"quest": "world5_termination_condition", "flag": "quest_world5_termination_condition_signal_sent"},
	],
	"race_condition_pair": [
		{"quest": "world5_mutual_exclusion", "flag": "quest_world5_mutual_exclusion_resolved"},
	],
	"memory_leak_district": [
		{"quest": "world5_allocated_never_freed", "flag": "quest_world5_allocated_never_freed_resolved"},
	],
	## `beats` instead of `choices`: one unheard beat per talk, any order, and the step flag waits for all of them.
	"traveler_w6": [
		{"quest": "world6_before_she_left", "flag": "quest_world6_before_she_left_fragments_gathered"},
	],
}


## Talk-tally emitters: a custom objective satisfied by talking to ALL NPCs in
## a set (any order) — the conversational sibling of the chicken 7-catch.
## Per-NPC progress persists as story flags "talked_<group_flag>_<npc_id>".
## v1 case: configuration_pending's three strip-mall owner interviews.
## W3's lamplighter route-follow reuses this shape when that lane opens.
const TALK_TALLY_EMITTERS: Dictionary = {
	"quest_world2_configuration_pending_owners_interviewed": {
		"quest": "world2_configuration_pending",
		"npcs": ["candle_shop_owner_w2", "armory_owner_w2", "yogurt_owner_w2"],
	},
}


## Called at the START of any NPC interaction. Progresses active talk
## objectives silently (the NPC's own lines still play — e.g. Phil in
## fools_spread step 2). Returns the quest_id it COMPLETED (final step)
## so the caller can run the completion dialogue with this NPC as
## presenter (thirty_seven turns in at the scholar, not the giver).
func notify_talk(npc_id: String) -> String:
	# Dialogue-emitter pass first: an NPC whose expertise satisfies a custom
	# objective sets its flag when talked to mid-quest.
	for emitter in DIALOGUE_EMITTERS.get(npc_id, []):
		var eq: String = emitter["quest"]
		if get_state(eq) != "active":
			continue
		var eobj: Dictionary = _objective(get_quest(eq), get_objective_index(eq))
		if eobj.get("type", "") == "custom" and eobj.get("required_flag", "") == emitter["flag"] \
				and not _flag(emitter["flag"]):
			GameState.set_story_flag(emitter["flag"])
			notify_flag(emitter["flag"])

	# Talk-tally pass: count this NPC toward any all-N-talks group objective.
	for group_flag in TALK_TALLY_EMITTERS:
		var tally: Dictionary = TALK_TALLY_EMITTERS[group_flag]
		if npc_id not in tally["npcs"] or _flag(group_flag):
			continue
		if get_state(tally["quest"]) != "active":
			continue
		var tobj: Dictionary = _objective(get_quest(tally["quest"]), get_objective_index(tally["quest"]))
		if tobj.get("type", "") != "custom" or tobj.get("required_flag", "") != group_flag:
			continue
		GameState.set_story_flag("talked_%s_%s" % [group_flag, npc_id])
		var all_done := true
		for n in tally["npcs"]:
			if not _flag("talked_%s_%s" % [group_flag, n]):
				all_done = false
				break
		if all_done:
			GameState.set_story_flag(group_flag)
			notify_flag(group_flag)

	for qid in get_active():
		var q: Dictionary = get_quest(qid)
		var idx := get_objective_index(qid)
		var obj: Dictionary = _objective(q, idx)
		if obj.get("type", "") != "talk":
			# A delivery fetch waits for the NPC the next step names. Any other talk used to consume the item.
			if obj.get("type", "") == "fetch" and _fetch_satisfied(obj) and _fetch_handoff_here(q, idx, npc_id):
				_complete_objective(qid, idx)
				# A FINAL fetch completes the quest right here — hand the
				# id back so the caller presents completion dialogue +
				# reward announcement (otherwise rewards landed silently
				# and the stashed announcement stranded). Latent: no W1
				# quest ends on a fetch yet.
				if get_state(qid) == "complete":
					return qid
				idx = get_objective_index(qid)
				obj = _objective(q, idx)
				if obj.get("type", "") != "talk":
					continue
			else:
				continue
		if obj.get("target_npc", "") != npc_id:
			continue
		var req: String = obj.get("required_flag", "")
		if req != "" and not _flag(req):
			continue
		var objectives: Array = q.get("objectives", [])
		var is_final: bool = idx + 1 >= objectives.size()
		_complete_objective(qid, idx)
		if is_final:
			return qid
	return ""


## Called by external emitters (chicken puzzle, tally wall, light-spell
## interact, battle telemetry) AFTER they set the custom flag.
func notify_flag(flag: String) -> void:
	for qid in get_active():
		var q: Dictionary = get_quest(qid)
		var idx := get_objective_index(qid)
		var obj: Dictionary = _objective(q, idx)
		if obj.get("type", "") != "custom":
			continue
		if obj.get("required_flag", "") == flag and _flag(flag):
			_complete_objective(qid, idx)


## ── Giver dialogue (the interact-routing quest path) ──

## True when this NPC currently OWNS quest dialogue: gives an offerable
## quest, or is mid-conversation-relevant for one it gave.
func has_giver_business(npc_id: String) -> bool:
	return _giver_quest_for(npc_id) != ""


## "offer" (!), "talk" (?), or "" — required_flag-gated like notify_talk so a "?" never lies; markerless quests opt out
func giver_business_kind(npc_id: String) -> String:
	for qid in _quests:
		var q: Dictionary = get_quest(qid)
		if bool(q.get("markerless", false)):
			continue
		if q.get("giver", {}).get("npc_id", "") == npc_id and is_offerable(qid):
			return "offer"
	for qid in get_active():
		var q: Dictionary = get_quest(qid)
		if bool(q.get("markerless", false)):
			continue
		var obj: Dictionary = _objective(q, get_objective_index(qid))
		if obj.get("type", "") != "talk" or obj.get("target_npc", "") != npc_id:
			continue
		var req: String = obj.get("required_flag", "")
		if req == "" or _flag(req):
			return "talk"
	if has_open_choice(npc_id):
		return "talk"
	return ""


## After the turn-in a giver has no business, so it falls back to its own lines. A quest may author dialogue.idle_after_complete for that.
func idle_after_complete_for(npc_id: String) -> Array:
	for qid in _quests:
		var q: Dictionary = _quests[qid]
		if q.get("giver", {}).get("npc_id", "") != npc_id or get_state(qid) != "complete":
			continue
		var lines: Variant = (q.get("dialogue", {}) as Dictionary).get("idle_after_complete", [])
		if lines is Array and not (lines as Array).is_empty():
			return lines
	return _helper_lines_after_complete(npc_id)


## A step NPC who gave no quest: helpers_after_complete {npc_id: [lines]}, once the quest they helped with is complete.
func _helper_lines_after_complete(npc_id: String) -> Array:
	for qid in _quests:
		var helpers: Variant = (_quests[qid] as Dictionary).get("helpers_after_complete", {})
		if helpers is Dictionary and (helpers as Dictionary).has(npc_id) and get_state(qid) == "complete":
			var lines: Variant = helpers[npc_id]
			if lines is Array and not (lines as Array).is_empty():
				return lines
	return []


func _giver_quest_for(npc_id: String) -> String:
	## Remembered, never preferred: live business (offerable/active) still returns immediately,
	## so a giver who somehow owned both would offer the quest rather than refuse a locked one.
	var locked_fallback: String = ""
	for qid in _quests:
		var q: Dictionary = _quests[qid]
		if q.get("giver", {}).get("npc_id", "") != npc_id:
			continue
		if is_offerable(qid):
			return qid
		if get_state(qid) == "active":
			return qid
		## Prereq-locked WITH an authored refusal. Without this, run_giver_dialogue's locked
		## branch is unreachable and the Orrery arc's four out-of-sequence lines never play.
		## A withheld quest skips the locked refusal too — its giver has no business at all,
		## rather than an in-voice "not yet" for a gate that does not exist in the data.
		if is_wiring_pending(qid):
			continue
		if locked_fallback == "" and get_state(qid) == "" and (q.get("dialogue", {}) as Dictionary).has("locked"):
			locked_fallback = qid
	return locked_fallback


## Run the full giver-state dialogue with accept/decline on offer.
## `npc` is the OverworldNPC (for name/theme); `player` gets movement-locked
## by the caller. Uses NPCDialogue for rendering, same as scripted lines.
func run_giver_dialogue(npc_id: String, npc: Node) -> void:
	var qid := _giver_quest_for(npc_id)
	if qid == "":
		return
	var q: Dictionary = get_quest(qid)
	var dlg: Dictionary = q.get("dialogue", {})

	if is_offerable(qid):
		# An offer must not swallow OTHER quests' business here — a choice another quest asks at this NPC, then its talk
		await _run_choice_emitter(npc_id, npc)
		var other_qid := notify_talk(npc_id)
		if other_qid != "":
			await run_completion_dialogue(other_qid, npc)
		var held: Node = await _play_lines(npc, giver_lines(q, "offer"), true)
		var accepted := await _prompt_accept(npc, q)
		_dismiss_held_dialogue(held)
		if accepted:
			accept(qid)
			await _play_lines(npc, giver_lines(q, "accept"))
		else:
			await _play_lines(npc, dlg.get("decline", []))
		return

	# Prereq-locked giver (quest unstarted, not offerable): in-voice refusal instead of a silent non-offer or a wrong in_progress line
	if get_state(qid) == "" and dlg.has("locked"):
		await _play_lines(npc, dlg.get("locked", []))
		return

	# Active: a choice this NPC answers comes first, so the talk that follows it can complete the next step.
	await _run_choice_emitter(npc_id, npc)
	var completed_qid := notify_talk(npc_id)
	if completed_qid == qid:
		await _play_lines(npc, dlg.get("ready_to_turn_in", []))
		await _play_lines(npc, completion_lines(qid))
		await _play_site_job_beat(qid, npc)
		await _announce_rewards(npc)
		await _flush_completion_cutscene()
		return
	# Cross-quest final at a giver NPC (the mail carrier files forms while
	# she still owns relocated) — present it, don't let it land silently.
	if completed_qid != "":
		await run_completion_dialogue(completed_qid, npc)
	# Otherwise still mid-quest — flavor line.
	await _play_lines(npc, giver_lines(q, "in_progress"))


## A fight can be won before its quest is taken: once `settled_flag` is set, "<key>_settled" speaks where the quest has one.
func giver_lines(q: Dictionary, key: String) -> Array:
	var dlg: Dictionary = q.get("dialogue", {})
	var settled := str(q.get("settled_flag", ""))
	if settled != "" and dlg.has(key + "_settled") and _flag(settled):
		return dlg[key + "_settled"]
	return dlg.get(key, [])


## A path's own ending: dialogue "complete_<path>" plays when quest_<id>_<path> is set, else "complete".
func completion_lines(quest_id: String) -> Array:
	var dlg: Dictionary = get_quest(quest_id).get("dialogue", {})
	for key in dlg.keys():
		var k: String = str(key)
		if k.begins_with("complete_") and _flag("quest_%s_%s" % [quest_id, k.trim_prefix("complete_")]):
			return dlg[key]
	return dlg.get("complete", [])


## Completion presentation for non-giver final NPCs (notify_talk returned
## a quest the plumbing wants narrated by the current NPC).
func run_completion_dialogue(quest_id: String, npc: Node) -> void:
	var q: Dictionary = get_quest(quest_id)
	var dlg: Dictionary = q.get("dialogue", {})
	await _play_lines(npc, dlg.get("ready_to_turn_in", []))
	await _play_lines(npc, completion_lines(quest_id))
	await _play_site_job_beat(quest_id, npc)
	await _announce_rewards(npc)
	await _flush_completion_cutscene()


## Site key is the npc_id. Both turn-in paths call this — a giver who is also the final NPC used to skip it.
func _play_site_job_beat(quest_id: String, npc: Node) -> void:
	var site := str(npc.get_npc_id()) if npc.has_method("get_npc_id") else ""
	var beat := job_beat_at(quest_id, site)
	if beat != "":
		await _play_lines(npc, [{"text": beat, "theme": "villager"}])


func _play_lines(npc: Node, lines: Array, keep_visible: bool = false) -> Node:
	if lines.is_empty():
		return null
	var NPCDialogueClass = load("res://src/cutscene/NPCDialogue.gd")
	var dlg = NPCDialogueClass.new()
	npc.add_child(dlg)
	var shaped: Array = []
	for l in lines:
		shaped.append({
			"speaker": l.get("speaker", npc.npc_name if "npc_name" in npc else "???"),
			"text": l.get("text", ""),
			"theme": l.get("theme", "villager"),
			# Own key first — this read `theme` (copy-paste slip), silently
			# eating any authored portrait before story ever wrote one.
			"portrait": l.get("portrait", l.get("theme", "villager")),
		})
	await dlg.say_lines(shaped, keep_visible)
	if not keep_visible:
		dlg.queue_free()
		return null
	return dlg


func _dismiss_held_dialogue(dlg: Node) -> void:
	if dlg == null or not is_instance_valid(dlg):
		return
	if dlg.has_method("dismiss_held_line"):
		dlg.dismiss_held_line()
	dlg.queue_free()


## Accept/Decline via the shared DialogueChoiceMenu (same UI the LLM
## conversations use). Cancel (B) counts as decline.
func _prompt_accept(npc: Node, q: Dictionary) -> bool:
	var accept_label: String = "Accept \"%s\"" % q.get("title", "the quest")
	return await _present_choices(npc, "QuestOfferChoice", [accept_label, "Not now"]) == accept_label


## Offers the current objective's authored choices; true when one was taken and its flag set.
func _run_choice_emitter(npc_id: String, npc: Node) -> bool:
	for emitter in CHOICE_EMITTERS.get(npc_id, []):
		var qid: String = emitter["quest"]
		var flag: String = emitter["flag"]
		if get_state(qid) != "active" or _flag(flag):
			continue
		var obj: Dictionary = _objective(get_quest(qid), get_objective_index(qid))
		if obj.get("type", "") != "custom" or obj.get("required_flag", "") != flag:
			continue
		if obj.has("beats"):
			return await _run_beats(qid, flag, obj, npc)
		var offered: Array = []
		var labels: Array = []
		var addressed := 0
		for c in obj.get("choices", []):
			if not _choice_addressed_to(c, npc_id):
				continue
			addressed += 1
			if _choice_open(c):
				offered.append(c)
				labels.append(str(c.get("label", "")))
		if offered.is_empty():
			if addressed > 0:
				push_warning("[QuestSystem] %s: no authored choice is open to this party, so %s cannot be set" % [qid, flag])
			continue
		var i: int = labels.find(await _present_choices(npc, "QuestChoice", labels))
		if i < 0:
			return false
		await _play_lines(npc, offered[i].get("lines", []))
		var gift: String = str(offered[i].get("grants_item", ""))
		if gift != "":
			await _grant_choice_item(npc, gift)
		var variant: String = str(offered[i].get("sets", ""))
		if variant != "":
			GameState.set_story_flag(variant)
		GameState.set_story_flag(flag)
		notify_flag(flag)
		return true
	return false


## A choice with `at_npc` is asked only at that NPC; one without is asked at every NPC its quest lists in CHOICE_EMITTERS.
func _choice_addressed_to(c: Dictionary, npc_id: String) -> bool:
	var at: String = str(c.get("at_npc", ""))
	return at == "" or at == npc_id


## Open when the party holds `requires_item`, has `requires_flag`, and lacks `unless_flag` (each optional).
func _choice_open(c: Dictionary) -> bool:
	var item: String = str(c.get("requires_item", ""))
	if item != "" and not _holds_item(item):
		return false
	var need: String = str(c.get("requires_flag", ""))
	if need != "" and not _flag(need):
		return false
	var bar: String = str(c.get("unless_flag", ""))
	return bar == "" or not _flag(bar)


## True when a CHOICE_EMITTERS step is current and this NPC has a choice open for it now (markerless quests excluded).
func has_open_choice(npc_id: String) -> bool:
	for emitter in CHOICE_EMITTERS.get(npc_id, []):
		var qid: String = emitter["quest"]
		if get_state(qid) != "active" or _flag(emitter["flag"]) or bool(get_quest(qid).get("markerless", false)):
			continue
		var obj: Dictionary = _objective(get_quest(qid), get_objective_index(qid))
		if obj.get("type", "") != "custom" or obj.get("required_flag", "") != emitter["flag"]:
			continue
		if obj.has("beats"):
			return true
		for c in obj.get("choices", []):
			if _choice_addressed_to(c, npc_id) and _choice_open(c):
				return true
	return false


## The choice path for an NPC with no giver business of its own; true when a choice was taken.
func run_open_choice(npc_id: String, npc: Node) -> bool:
	return await _run_choice_emitter(npc_id, npc)


## A choice's own keepsake (`grants_item`), given and announced the moment it is chosen, not at the turn-in.
func _grant_choice_item(npc: Node, iid: String) -> void:
	var game_loop = get_tree().root.get_node_or_null("GameLoop")
	if game_loop == null or not ("party" in game_loop) or game_loop.party.is_empty() or not game_loop.party[0].has_method("add_item"):
		push_warning("[QuestSystem] no party to hold the chosen item '%s'" % iid)
		return
	if ItemSystem and ItemSystem.get_item(iid).is_empty():
		push_warning("[QuestSystem] chosen item '%s' does not resolve in items.json" % iid)
	game_loop.party[0].add_item(iid, 1)
	await _play_lines(npc, [{"speaker": "", "text": "Received: %s." % _item_display_name(iid), "theme": "narrator"}])


## The flag a heard beat leaves, so a beat is offered once and survives a save.
static func beat_flag(quest_id: String, beat_id: String) -> String:
	return "quest_%s_beat_%s" % [quest_id, beat_id]


## Offers the beats not yet heard; the one picked plays and is remembered. Cancel keeps every beat already heard.
func _run_beats(qid: String, flag: String, obj: Dictionary, npc: Node) -> bool:
	var unheard: Array = []
	var labels: Array = []
	for b in obj.get("beats", []):
		if not _flag(beat_flag(qid, str(b.get("id", "")))):
			unheard.append(b)
			labels.append(str(b.get("label", "")))
	if not unheard.is_empty():
		var i: int = labels.find(await _present_choices(npc, "QuestChoice", labels))
		if i < 0:
			return false
		await _play_lines(npc, unheard[i].get("lines", []))
		GameState.set_story_flag(beat_flag(qid, str(unheard[i].get("id", ""))))
		if unheard.size() > 1:
			return true
	GameState.set_story_flag(flag)
	notify_flag(flag)
	return true


func _present_choices(npc: Node, menu_name: String, labels: Array) -> String:
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 60
	var root_attach: Node = get_tree().current_scene
	if root_attach == null:
		root_attach = npc
	root_attach.add_child(ui_layer)
	var menu := DialogueChoiceMenu.new()
	menu.name = menu_name
	ui_layer.add_child(menu)
	var chosen: String = await menu.present(labels)
	if is_instance_valid(menu):
		menu.queue_free()
	if is_instance_valid(ui_layer):
		ui_layer.queue_free()
	return chosen


func _holds_item(iid: String) -> bool:
	var game_loop = get_tree().root.get_node_or_null("GameLoop")
	if game_loop == null or not ("party" in game_loop) or game_loop.party.is_empty():
		return false
	var member = game_loop.party[0]
	return "inventory" in member and int(member.inventory.get(iid, 0)) > 0


## ── Internals ──

func _objective(q: Dictionary, index: int) -> Dictionary:
	var objectives: Array = q.get("objectives", [])
	if index < 0 or index >= objectives.size():
		return {}
	return objectives[index]


## A fetch followed by a talk is a trade with that NPC. Holding the items is not the handoff.
func _fetch_handoff_here(q: Dictionary, index: int, npc_id: String) -> bool:
	var objectives: Array = q.get("objectives", [])
	if index + 1 >= objectives.size():
		return true
	var nxt: Dictionary = _objective(q, index + 1)
	if str(nxt.get("type", "")) != "talk":
		return true
	if str(nxt.get("target_npc", "")) != npc_id:
		return false
	var req: String = str(nxt.get("required_flag", ""))
	return req == "" or _flag(req)


func _fetch_satisfied(obj: Dictionary) -> bool:
	var req: String = obj.get("required_flag", "")
	if req != "" and not _flag(req):
		return false
	var iid: String = obj.get("item_id", "")
	var count: int = int(obj.get("count", 1))
	var game_loop = get_tree().root.get_node_or_null("GameLoop")
	if iid == "" or game_loop == null or not ("party" in game_loop) or game_loop.party.is_empty():
		return false
	var member = game_loop.party[0]
	if not ("inventory" in member):
		return false
	return int(member.inventory.get(iid, 0)) >= count


## Public fetch progress for the Quest Log / HUD tracker: how many of the
## required item the fetch holder (party[0], matching _fetch_satisfied) carries
## vs the count the objective needs, capped at need. Returns Vector2i(-1, -1)
## for non-fetch objectives so callers can skip the "have/need" readout.
func fetch_progress(obj: Dictionary) -> Vector2i:
	if str(obj.get("type", "")) != "fetch":
		return Vector2i(-1, -1)
	var iid: String = str(obj.get("item_id", ""))
	var need: int = int(obj.get("count", 1))
	if iid == "":
		return Vector2i(-1, -1)
	var game_loop = get_tree().root.get_node_or_null("GameLoop")
	if game_loop == null or not ("party" in game_loop) or game_loop.party.is_empty():
		return Vector2i(0, need)
	var member = game_loop.party[0]
	if not ("inventory" in member):
		return Vector2i(0, need)
	var have: int = int(member.inventory.get(iid, 0))
	return Vector2i(mini(have, need), need)


func _flag(flag: String) -> bool:
	if GameState.has_method("is_story_flag_set"):
		return GameState.is_story_flag_set(flag)
	return GameState.get_story_flag(flag)


## The lead job's authored beat for a named SITE, or "". Sites are interactables and NPCs,
## not only examine points — 16 of these sat in quest data rendered by nothing.
func job_beat_at(quest_id: String, site: String) -> String:
	var job: String = _leader_job_id()
	if job == "":
		return ""
	var v = get_quest(quest_id).get("rewards", {}).get("job_variants", {}).get(job, {})
	if not (v is Dictionary):
		return ""
	## The site key scopes the beat: a quest's single job read must not fire at every
	## interactable the quest touches.
	if str(v.get("dialogue_at", "")) != site:
		return ""
	return str(v.get("dialogue_text", ""))


func _leader_job_id() -> String:
	var game_loop = get_tree().root.get_node_or_null("GameLoop")
	if game_loop == null or not ("party" in game_loop) or game_loop.party.is_empty():
		return ""
	var idx: int = clampi(GameState.party_leader_index, 0, game_loop.party.size() - 1)
	var leader = game_loop.party[idx]
	if leader.job is Dictionary:
		return leader.job.get("id", "")
	elif leader.job is String:
		return leader.job
	return ""
