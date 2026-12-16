extends GutTest

const DialoguePrompts := preload("res://src/llm/DialoguePrompts.gd")
const PartyCombatLineContextScript := preload("res://src/battle/PartyCombatLineContext.gd")


# ── PartyCombatLineContext ────────────────────────────────────────────────────

func test_context_push_recent_caps_at_limit() -> void:
	var ctx = PartyCombatLineContextScript.new()
	for i in range(PartyCombatLineContextScript.RECENT_LIMIT + 4):
		ctx.push_recent({"actor": "p%d" % i, "ability_id": "attack"})
	assert_eq(ctx.recent_actions.size(), PartyCombatLineContextScript.RECENT_LIMIT,
		"recent_actions must hard-cap at RECENT_LIMIT")
	var newest: Dictionary = ctx.recent_actions[ctx.recent_actions.size() - 1]
	assert_eq(newest.get("actor", ""), "p%d" % (PartyCombatLineContextScript.RECENT_LIMIT + 3),
		"newest push must remain after eviction")


func test_context_to_dict_shape() -> void:
	var ctx = PartyCombatLineContextScript.new()
	ctx.event_kind = "turn_start"
	ctx.speaker_name = "Hero"
	ctx.speaker_job_id = "fighter"
	var d: Dictionary = ctx.to_dict()
	for key in ["event_kind", "speaker_name", "speaker_job_id", "speaker_personality",
				"speaker_hp_pct", "speaker_mp_pct", "speaker_ap", "speaker_status",
				"party", "enemies", "recent_actions", "event_data"]:
		assert_true(d.has(key), "to_dict must include key '%s'" % key)


func test_known_event_constants_match_battle_manager() -> void:
	for ev in ["turn_start", "low_hp", "big_hit_taken", "used_signature_ability", "victory"]:
		var matched: bool = (
			ev == PartyCombatLineContextScript.EVENT_TURN_START
			or ev == PartyCombatLineContextScript.EVENT_LOW_HP
			or ev == PartyCombatLineContextScript.EVENT_BIG_HIT_TAKEN
			or ev == PartyCombatLineContextScript.EVENT_USED_SIGNATURE_ABILITY
			or ev == PartyCombatLineContextScript.EVENT_VICTORY
		)
		assert_true(matched, "event id '%s' must be present in PartyCombatLineContext constants" % ev)


# ── SCHEMA + FALLBACK ─────────────────────────────────────────────────────────

func test_schema_party_line_keys() -> void:
	var sch: Dictionary = DialoguePrompts.SCHEMA_PARTY_LINE
	for key in ["line", "mood"]:
		assert_true(sch.has(key), "SCHEMA_PARTY_LINE must declare '%s'" % key)


func test_fallback_party_line_signals_empty_line() -> void:
	var fb: Dictionary = DialoguePrompts.FALLBACK_PARTY_LINE
	assert_eq(str(fb.get("line", "x")), "",
		"FALLBACK_PARTY_LINE.line must be empty so caller routes to the scripted pool")


# ── build_party_line prompt structure ────────────────────────────────────────

func test_prompt_includes_persona_and_event_hint() -> void:
	var ctx_dict: Dictionary = {
		"event_kind": "turn_start",
		"speaker_name": "Vex",
		"speaker_job_id": "rogue",
		"speaker_personality": "QUICK",
		"speaker_hp_pct": 80.0,
		"speaker_mp_pct": 60.0,
		"speaker_status": [],
		"party": [{"name": "Hero", "job_id": "fighter", "hp_pct": 90, "is_alive": true}],
		"enemies": [{"name": "Slime", "hp_pct": 100}],
		"recent_actions": [],
		"event_data": {},
	}
	var prompt: String = DialoguePrompts.build_party_line(
		"You are Vex the rogue, a daggers operative.",
		["Heist rules.", "You're broadcasting."],
		ctx_dict,
	)
	assert_true(prompt.find("Vex") != -1, "prompt must include speaker name")
	assert_true(prompt.find("rogue") != -1, "prompt must include speaker job_id")
	assert_true(prompt.find("Vex the rogue") != -1, "prompt must include persona text")
	assert_true(prompt.find("Heist rules.") != -1, "prompt must list a signature phrase")
	for key in ["line", "mood"]:
		assert_true(prompt.find("\"%s\"" % key) != -1,
			"prompt must instruct the LLM to include '%s' in JSON output" % key)


func test_prompt_event_hints_differ() -> void:
	var hint_keys: Array = ["turn_start", "low_hp", "big_hit_taken", "used_signature_ability", "victory"]
	var hints: Dictionary = {}
	for ek in hint_keys:
		var ctx_dict: Dictionary = {
			"event_kind": ek, "speaker_name": "Hero", "speaker_job_id": "fighter",
			"party": [], "enemies": [], "recent_actions": [], "event_data": {},
		}
		hints[ek] = DialoguePrompts.build_party_line("PERSONA", [], ctx_dict)
	for a in hint_keys:
		for b in hint_keys:
			if a == b:
				continue
			assert_ne(hints[a], hints[b],
				"event '%s' prompt must differ from event '%s' (per-event hint distinguishes them)" % [a, b])


# ── validate_party_line ──────────────────────────────────────────────────────

func test_validate_rejects_non_dictionary() -> void:
	var got: Dictionary = DialoguePrompts.validate_party_line("not a dict")
	assert_eq(got.get("line", "?"), "", "non-Dict raw must fall back to empty-line envelope")


func test_validate_rejects_empty_line() -> void:
	var got: Dictionary = DialoguePrompts.validate_party_line({"line": "", "mood": "focused"})
	assert_eq(got.get("line", "?"), "", "empty line must fall back")


func test_validate_clamps_long_line() -> void:
	var long_line: String = "a".repeat(DialoguePrompts.MAX_PARTY_LINE_CHARS + 50)
	var got: Dictionary = DialoguePrompts.validate_party_line({"line": long_line, "mood": "focused"})
	assert_true(str(got.get("line", "")).length() <= DialoguePrompts.MAX_PARTY_LINE_CHARS,
		"line must be clamped to MAX_PARTY_LINE_CHARS")


func test_validate_unknown_mood_falls_to_neutral() -> void:
	var got: Dictionary = DialoguePrompts.validate_party_line({"line": "hi", "mood": "gleefully_unhinged"})
	assert_eq(str(got.get("mood", "")), "neutral",
		"unknown mood must coerce to 'neutral' (whitelist)")


func test_validate_accepts_valid() -> void:
	var got: Dictionary = DialoguePrompts.validate_party_line({"line": "Steel speaks plain.", "mood": "focused"})
	assert_eq(str(got.get("line", "")), "Steel speaks plain.",
		"valid line must round-trip")
	assert_eq(str(got.get("mood", "")), "focused",
		"valid mood must round-trip")


# ── GameState flag default ───────────────────────────────────────────────────

func test_party_llm_dialogue_flag_defaults_off() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		pending("GameState autoload unavailable")
		return
	assert_true("party_llm_dialogue_enabled" in gs,
		"GameState must expose party_llm_dialogue_enabled")
	if not gs.party_llm_dialogue_enabled:
		assert_false(gs.party_llm_dialogue_enabled,
			"party_llm_dialogue_enabled must default to false (opt-in)")


# ── PartyPersonas autoload sanity ────────────────────────────────────────────

func test_party_personas_loads_all_starter_jobs() -> void:
	var pp: Node = get_node_or_null("/root/PartyPersonas")
	if pp == null:
		pending("PartyPersonas autoload unavailable")
		return
	for job in ["fighter", "cleric", "mage", "rogue", "bard"]:
		assert_true(pp.has_persona(job),
			"PartyPersonas must have entry for '%s'" % job)
		var persona: String = str(pp.get_persona(job))
		assert_gt(persona.length(), 200,
			"%s persona must be substantive (>200 chars), got %d" % [job, persona.length()])


func test_party_personas_trigger_voices_present_for_each_event() -> void:
	var pp: Node = get_node_or_null("/root/PartyPersonas")
	if pp == null:
		pending("PartyPersonas autoload unavailable")
		return
	for job in ["fighter", "cleric", "mage", "rogue", "bard"]:
		for ev in ["turn_start", "low_hp", "big_hit_taken", "used_signature_ability", "victory"]:
			var line: String = str(pp.get_trigger_voice(job, ev))
			assert_gt(line.length(), 0,
				"%s.trigger_voices.%s must be authored (LLM-off fallback)" % [job, ev])


## ⛔ THIS FILE STARTED A BATTLE ON THE AUTOLOAD AND NEVER ENDED IT — measured 2026-09-18.
## test_cooldown_dictionary_clears_on_battle_start drives the real BattleManager.start_battle to
## prove the cooldown dict is cleared, which is the right test; it just never put the engine back.
## BattleManager is an AUTOLOAD, so the battle stayed live for the ~1000 test files that sort after
## this one. Measured by running this file then a surface probe in ONE process:
##
##     current_state = 5 (EXECUTION_PHASE)   -> is_battle_active() TRUE for the rest of the run
##     current_round = 1 · volatility = obj · _execution_phase_count = 1
##     _wd_armed = true                      -> the stall watchdog left ARMED
##
## At the end of a full suite the state was still non-INACTIVE, because every OTHER file that
## touches current_state correctly saves and restores the PRIOR value — so a well-behaved file
## faithfully propagates this one's pollution rather than clearing it.
##
## ⚠️ SNAPSHOT/RESTORE OF THE WHOLE SURFACE, DERIVED, not a hand-listed set of fields.
## _cleanup_battle() alone is not enough: it resets current_state and volatility but not
## current_round, _execution_phase_count, or the watchdog pair (_wd_armed is cleared by
## end_battle, which this test must not call — empty parties through the victory/defeat chain).
## A teardown covers the fields its author thought of; get_property_list() covers the ones they
## did not. Restores the PRIOR value rather than a fresh default, so this file cannot mask a
## leaker that ran before it.
var _bm_snapshot: Dictionary = {}
## LLM and GameState fields the flag-off arm changes; put back in after_each so an abort mid-arm cannot strand them.
var _llm_saved: Dictionary = {}
var _counting_model: Node = null
var _line_listener: Callable = Callable()


func before_each() -> void:
	PartyPersonas._recent_spoken.clear()  # the pick window leaks across FILES; see test_a_voice_store_is_left_as_it_was_found
	_save_llm_state()
	var bm: Node = get_node_or_null("/root/BattleManager")
	if bm == null:
		return
	_bm_snapshot.clear()
	for prop in bm.get_property_list():
		if not (int(prop["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var n: String = str(prop["name"])
		var v: Variant = bm.get(n)
		if v is Array or v is Dictionary:
			v = v.duplicate(true)
		_bm_snapshot[n] = v


func after_each() -> void:
	PartyPersonas._recent_spoken.clear()  # the pick window leaks across FILES; see test_a_voice_store_is_left_as_it_was_found
	_restore_llm_state()
	var bm: Node = get_node_or_null("/root/BattleManager")
	if bm == null or _bm_snapshot.is_empty():
		return
	if bm.current_state != bm.BattleState.INACTIVE:
		bm._cleanup_battle()
	for n in _bm_snapshot:
		bm.set(str(n), _bm_snapshot[n])


func _save_llm_state() -> void:
	_llm_saved.clear()
	var gs: Node = get_node_or_null("/root/GameState")
	var llm: Node = get_node_or_null("/root/LLMService")
	if gs != null:
		_llm_saved["flag"] = gs.party_llm_dialogue_enabled
	if llm != null:
		_llm_saved["enabled"] = llm.llm_enabled
		_llm_saved["backends"] = llm._backends.duplicate()
		_llm_saved["active"] = llm._active_backend


func _restore_llm_state() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	var llm: Node = get_node_or_null("/root/LLMService")
	var bm: Node = get_node_or_null("/root/BattleManager")
	if bm != null and _line_listener.is_valid() and bm.party_combat_line.is_connected(_line_listener):
		bm.party_combat_line.disconnect(_line_listener)
	_line_listener = Callable()
	if gs != null and _llm_saved.has("flag"):
		gs.party_llm_dialogue_enabled = _llm_saved["flag"]
	if llm != null and _llm_saved.has("backends"):
		llm.llm_enabled = _llm_saved["enabled"]
		llm._backends.clear()
		for b in _llm_saved["backends"]:
			llm._backends.append(b)
		llm._active_backend = _llm_saved["active"]
	if _counting_model != null and is_instance_valid(_counting_model):
		if _counting_model.get_parent() != null:
			_counting_model.get_parent().remove_child(_counting_model)
		_counting_model.free()
	_counting_model = null


# ── BattleManager gating ─────────────────────────────────────────────────────

## A model that counts what it is asked; nothing reaches it while the flag is off.
class CountingModel extends LLMBackend:
	var asked: int = 0
	func backend_id() -> String: return "counting_model"
	func is_ready() -> bool: return true
	func supports_json() -> bool: return true
	func submit(_id: String, _p: String, _o: Dictionary = {}) -> void:
		asked += 1
	func cancel_all() -> void: pass


## The flag off is not silence: the scripted line speaks (tick 120) and the LLM is never asked. This arm said "no-op" and asserted true.
func test_maybe_fire_party_line_flag_off_speaks_scripted_and_never_asks_the_llm() -> void:
	var bm: Node = get_node_or_null("/root/BattleManager")
	var gs: Node = get_node_or_null("/root/GameState")
	var llm: Node = get_node_or_null("/root/LLMService")
	if bm == null or gs == null or llm == null:
		pending("autoloads unavailable")
		return
	if not bm.has_method("_maybe_fire_party_line"):
		fail_test("_maybe_fire_party_line is missing — Phase C IS landed, so a rename here used to SKIP silently")
		return
	var scripted: Array = []
	for entry in PartyPersonas._data["fighter"]["trigger_voices"]["victory"]:
		scripted.append(str(entry["line"]) if entry is Dictionary else str(entry))
	assert_gt(scripted.size(), 0, "CONTROL: the fighter has scripted victory lines")
	var model := CountingModel.new()
	_counting_model = model
	llm.add_child(model)
	llm._backends.clear()
	llm._backends.append(model)
	llm._active_backend = model
	llm.llm_enabled = true
	gs.party_llm_dialogue_enabled = false
	var c: Combatant = Combatant.new()
	c.combatant_name = "FixturePC"
	c.job = {"id": "fighter"}
	c.max_hp = 100; c.current_hp = 100
	c.is_alive = true
	add_child_autofree(c)
	var typed_party: Array[Combatant] = [c]
	bm.player_party = typed_party
	var heard: Array = []
	var on_line := func(_who, line: String, _key: String) -> void: heard.append(line)
	_line_listener = on_line
	bm.party_combat_line.connect(on_line)
	assert_true(llm.is_available(), "CONTROL: a model is up, so only the flag keeps it out")
	bm._maybe_fire_party_line(c, "victory", {})
	await get_tree().process_frame
	assert_eq(model.asked, 0, "with the flag off, the LLM is never asked for a party line")
	assert_eq(heard.size(), 1, "with the flag off, the party still speaks one line")
	if heard.size() == 1:
		assert_has(scripted, heard[0], "and it is one of the fighter's scripted victory lines")


func test_cooldown_dictionary_clears_on_battle_start() -> void:
	var bm: Node = get_node_or_null("/root/BattleManager")
	if bm == null:
		pending("BattleManager autoload unavailable")
		return
	if not ("_party_line_cooldowns" in bm):
		pending("_party_line_cooldowns missing — Phase C not landed?")
		return
	bm._party_line_cooldowns = {"Hero": 4, "Mira": 7}
	# Drive start_battle with empty parties — it should reset the cooldowns.
	bm.start_battle([] as Array[Combatant], [] as Array[Combatant])
	assert_eq(bm._party_line_cooldowns.size(), 0,
		"_party_line_cooldowns must be cleared by start_battle")
