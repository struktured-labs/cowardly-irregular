## LLMContext — compact game-state metadata builder for LLM prompts.
##
## Static helpers only — no node state, no signals.  Call build() or build_json()
## from any script to get a ready-to-inject context snapshot.
##
## Output shape (~0.5–1.5 KB):
##   {
##     party: [ { name, job, lv, hp_pct } × ≤4 ],
##     progress: { world, worlds_unlocked, bosses:[ids], corruption, volatility },
##     recent_events: [ last ~8 EventLog summaries ]
##   }
##
## A budget guard truncates events → party detail if the JSON exceeds ~2 KB,
## keeping prompt injection predictable regardless of log size.
##
## Safety notes:
##   - Fields are deliberately cosmetic-safe: nothing that would tempt a caller
##     to treat LLM output as authoritative game state.
##   - All numeric fields are clamped/rounded to avoid floating-point noise.
##   - Missing or malformed GameState fields are handled gracefully (defaults).

class_name LLMContext
extends RefCounted

# ── Budget constants ───────────────────────────────────────────────────────────
const MAX_EVENTS_FULL:    int = 8    # Events included before budget check.
const MAX_EVENTS_TRIMMED: int = 4    # Events retained after budget trim.
## ⚠️ CORRECTED 2026-09-12. This said the pre-fix 4 meant "the 5th member was
## silently omitted from every LLM prompt — boss strategy / party dialogue / NPC
## context all saw a 4-PC party". That is FALSE: none of those three reads this
## file. They build their own party blocks (DialoguePrompts._format_party_state,
## build_boss_intent's party loop, build_party_line's) and none has ever capped —
## measured, 5 of 5 rendered in all three, pinned by
## test_every_party_member_reaches_the_prompt.
## LLMContext.build() has NO production caller; this constant governs a snapshot
## nothing currently requests. The bump to 5 is still correct for the day it is
## adopted — it is the justification that was wrong, not the value.
const MAX_PARTY_FULL:     int = 5    # Max party members in full detail (strict-5 party, CLAUDE.md). Per-member JSON is ~50 bytes; total well under MAX_JSON_BYTES=2048.
const MAX_JSON_BYTES:     int = 2048 # ~2 KB JSON budget guard.


## Whether this build can reach an LLM or voice server: a browser cannot, and the Android TV app ships without internet permission.
static func can_reach_a_server_for(is_web: bool, is_android: bool) -> bool:
	return not (is_web or is_android)


## The answer for the platform this build runs on; the server rows in Settings and the Rule Composer read it.
static func can_reach_a_server() -> bool:
	return can_reach_a_server_for(OS.has_feature("web"), OS.has_feature("android")) and not Version.is_demo()


## Whether anything could ever answer the LLM: never on Android, on a phone's browser or in a demo (a first-time player has no server), so its switches hide and the service stays off; a desktop browser keeps them, starting off.
static func llm_possible_for(is_android: bool, demo: bool = false) -> bool:
	return not (is_android or demo)


## A browser on a phone or tablet: the only server a web build could ask is one on the player's own machine, and a phone runs none.
static func is_phone_browser() -> bool:
	return OS.has_feature("web_android") or OS.has_feature("web_ios")


static func llm_possible() -> bool:
	return llm_possible_for(OS.has_feature("android") or is_phone_browser(), Version.is_demo())


## Whether the rule editors should offer Compose; reads the composer's own field, so the offer and its refusal cannot disagree.
static func compose_offered() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var rc: Node = tree.root.get_node_or_null("RuleComposer") if tree != null and tree.root != null else null
	return rc == null or not ("can_reach_servers" in rc) or bool(rc.get("can_reach_servers"))


## Dynamic Dialogue's default: off where no server can be reached. A demo is not named here on purpose: it shares settings.json with the full game, so it must save that game's default.
static func dynamic_dialogue_default_for(is_web: bool, is_android: bool) -> bool:
	return can_reach_a_server_for(is_web, is_android)


## The default for the platform this build runs on; every llm_enabled initialiser reads it.
static func dynamic_dialogue_default() -> bool:
	return dynamic_dialogue_default_for(OS.has_feature("web"), OS.has_feature("android"))


# ── Public API ────────────────────────────────────────────────────────────────

## Build a context Dictionary from the current GameState (must be an autoload).
## Returns an empty Dictionary if GameState is unavailable.
##
## Note: Engine.has_singleton("GameState") is ALWAYS FALSE in Godot 4 — autoloads
## live on the SceneTree root, not in the engine-singleton table.  Resolve via
## the main loop's root node instead.
static func build() -> Dictionary:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var gs: Object = null
	if tree != null and tree.root != null:
		gs = tree.root.get_node_or_null("GameState")
	if gs == null:
		push_warning("[LLMContext] GameState autoload not found — returning empty context.")
		return {}

	var ctx: Dictionary = {}

	# Party
	ctx["party"] = _build_party(gs)

	# Progress
	ctx["progress"] = _build_progress(gs)

	# Recent events (from EventLog on GameState, if present)
	ctx["recent_events"] = _build_events(gs)

	# Apply budget guard — trim events first, then party detail if still over.
	var json_str: String = JSON.stringify(ctx)
	if json_str.length() > MAX_JSON_BYTES:
		ctx["recent_events"] = _trim_events(ctx["recent_events"])
		json_str = JSON.stringify(ctx)

	if json_str.length() > MAX_JSON_BYTES:
		# Last resort: strip party jobs and trim to 2 members.
		ctx["party"] = _trim_party(ctx["party"])

	return ctx


## Build a compact JSON string suitable for direct prompt injection.
## Returns "{}" if GameState is unavailable.
static func build_json() -> String:
	var ctx: Dictionary = build()
	if ctx.is_empty():
		return "{}"
	return JSON.stringify(ctx)


# ── Internal builders ─────────────────────────────────────────────────────────

## A party member's job, preferring the STABLE key and treating an empty value as absent.
##
## Two hazards in one read, both from `Combatant.to_dict`:
##   `job_id` is the only key stable across runs (its own comment says so) and this built
##   the row from `job`, the DERIVED one — written as `data["job"] = data.get("job_id", "")`
##   UNCONDITIONALLY, so a member serialized before a job was assigned carries `job: ""`.
## A plain `get("job", "?")` then returns "" and the "?" default cannot fire.
##
## Sibling of the same defect in DynamicConversation, found by sweeping this lane for reads
## of a DERIVED key after cowir-controller bounded the class: a derived key always exists,
## so its absence can never signal anything.
static func _member_job(d: Dictionary) -> String:
	for key in ["job_id", "job"]:
		var v: String = str(d.get(key, "")).strip_edges()
		if v != "":
			return v
	return "?"


static func _build_party(gs: Object) -> Array:
	var raw_party: Variant = gs.get("player_party")
	var party_list: Array = []
	if not (raw_party is Array):
		return party_list
	var count: int = mini((raw_party as Array).size(), MAX_PARTY_FULL)
	for i in range(count):
		var member: Variant = (raw_party as Array)[i]
		if not (member is Dictionary):
			continue
		var d: Dictionary = member as Dictionary
		var max_hp: float = float(d.get("max_hp", 1))
		if max_hp <= 0.0:
			max_hp = 1.0
		var hp_pct: int = int(round(float(d.get("current_hp", max_hp)) / max_hp * 100.0))
		hp_pct = clampi(hp_pct, 0, 100)
		party_list.append({
			"name": str(d.get("name", "?")),
			"job":  _member_job(d),
			"lv":   int(d.get("level", 1)),
			"hp_pct": hp_pct,
		})
	return party_list


static func _build_progress(gs: Object) -> Dictionary:
	# Tick 312: collect defeated boss ids from game_constants (the
	# canonical store) matching "cutscene_flag_*_defeated". Pre-fix
	# this read story_flags (wrong dict — bosses live in game_constants
	# per the tick 277-281 dead-flag audit) and matched "*_boss_defeated"
	# (wrong pattern — no flag in the codebase uses that suffix). Result:
	# the `bosses` array was ALWAYS empty regardless of which bosses the
	# player had killed. Boss-strategy LLM prompts saw a fresh-game
	# context for every fight; the W3 Tempo boss talked to you the same
	# way it would in a no-prior-bosses W1 save.
	#
	# Real flags: cutscene_flag_rat_king_defeated,
	# cutscene_flag_world1_mordaine_defeated,
	# cutscene_flag_warden_suburban_defeated, etc. (see WorldMapMenu's
	# unlock list for the full set).
	#
	# We strip the "cutscene_flag_" prefix and "_defeated" suffix so the
	# LLM-visible array is short ids like ["rat_king", "world1_mordaine"]
	# rather than the full flag names — keeps the prompt token budget
	# tight and the LLM reads them as proper boss names.
	var raw_consts: Variant = gs.get("game_constants")
	var consts: Dictionary = raw_consts as Dictionary if raw_consts is Dictionary else {}
	var bosses: Array[String] = []
	for key in consts.keys():
		var k: String = str(key)
		if not k.begins_with("cutscene_flag_"):
			continue
		if not k.ends_with("_defeated"):
			continue
		if consts[key] != true:
			continue
		var trimmed: String = k.substr(len("cutscene_flag_"))
		trimmed = trimmed.substr(0, len(trimmed) - len("_defeated"))
		if trimmed != "":
			bosses.append(trimmed)

	var raw_world: Variant    = gs.get("current_world")
	var raw_unlocked: Variant = gs.get("worlds_unlocked")
	var raw_corrupt: Variant  = gs.get("corruption_level")
	var raw_volatil: Variant  = gs.get("macro_volatility")

	return {
		"world":           int(raw_world)    if raw_world    != null else 1,
		"worlds_unlocked": int(raw_unlocked) if raw_unlocked != null else 1,
		"bosses":          bosses,
		"corruption":      snappedf(float(raw_corrupt) if raw_corrupt != null else 0.0, 0.01),
		"volatility":      snappedf(float(raw_volatil) if raw_volatil != null else 0.0, 0.01),
	}


static func _build_events(gs: Object) -> Array:
	# EventLog is a RefCounted stored directly on gs.
	var log: Variant = gs.get("event_log")
	if log == null:
		return []
	var log_obj: Object = log as Object
	if log_obj == null or not log_obj.has_method("recent"):
		return []
	var entries: Variant = log_obj.call("recent", MAX_EVENTS_FULL)
	if not (entries is Array):
		return []
	var summaries: Array = []
	for entry in (entries as Array):
		if entry is Dictionary:
			summaries.append(str((entry as Dictionary).get("summary", "")))
	return summaries


static func _trim_events(events: Array) -> Array:
	if events.size() <= MAX_EVENTS_TRIMMED:
		return events
	return events.slice(events.size() - MAX_EVENTS_TRIMMED, events.size())


static func _trim_party(party: Array) -> Array:
	# Minimal fallback: keep first 2 members, drop job field.
	var trimmed: Array = []
	var count: int = mini(party.size(), 2)
	for i in range(count):
		var m: Variant = party[i]
		if m is Dictionary:
			var d: Dictionary = m as Dictionary
			trimmed.append({"name": d.get("name", "?"), "lv": d.get("lv", 1), "hp_pct": d.get("hp_pct", 100)})
	return trimmed
