extends RefCounted
class_name PartyPop

## In-place "party pop": the party expands into puppets right where it stands, the speaker(s) step out
## and talk, then everyone collapses back into the player. No scene change, no backdrop, no camera move.
##
## It is the village's staged-puppet machinery (CutsceneDirector presentation:"staged") made lightweight:
## a scene opts in with `"presentation": "pop"` and a `party_pop` step. The director does the staging;
## this class holds the data contract (validation), the pure helpers the director and the tests share,
## and the trigger registry (data/party_pops.json) that fires a pop at a map, chest, tile, region or
## after a battle. Reference: docs/cutscenes/party_pop.md.

const STEP_TYPE: String = "party_pop"
const PRESENTATION: String = "pop"
const PARTY_JOBS: Array[String] = ["fighter", "cleric", "mage", "rogue", "bard"]
const FALLBACKS: Array[String] = ["skip", "box"]
## A pop scene may only carry steps that never leave the live map. Anything that paints a backdrop,
## moves the camera or hides the world (fades, letterbox, set_background, camera_focus, chapter_title,
## battle, ...) is refused by validate_scene.
const SCENE_STEP_TYPES: Array[String] = ["party_pop", "set_flag", "play_sfx", "wait", "give_item", "grant_item", "update_item"]
const TRIGGER_TYPES: Array[String] = ["map_enter", "chest_open", "interact", "region", "tile", "post_battle"]
const REGISTRY_PATH: String = "res://data/party_pops.json"
const FLAG_PREFIX: String = "cutscene_flag_"

const DEFAULT_SPACING_PX: float = 22.0
const DEFAULT_STEP_OUT_PX: float = 24.0
const DEFAULT_EXPAND_SEC: float = 0.35
const DEFAULT_COLLAPSE_SEC: float = 0.3
## A phase that has not landed after this long is snapped: a stuck tween must never hold the player.
const PHASE_TIMEOUT_SEC: float = 3.0

## Set by tests (and nothing else) to stand in for GameLoop's director.
static var director_override: Object = null
## Set by tests: rows to use instead of data/party_pops.json.
static var rows_override: Variant = null
## data/party_pops.json as first read. The watcher asks twice a frame, and nothing changes the file while the game runs.
static var _rows: Variant = null
static var _scheduled: Dictionary = {}
static var _won_enemies: Array = []


## ---------------------------------------------------------------- speakers & party

## The party job id a line's speaker label stands for ("Rogue" -> "rogue"), or "" for anyone else.
static func job_for_speaker(speaker: String) -> String:
	var s: String = speaker.strip_edges().to_lower()
	if s == "":
		return ""
	if PARTY_JOBS.has(s):
		return s
	if SoundManager != null and SoundManager.has_method("party_job_id"):
		return str(SoundManager.party_job_id(speaker))
	return ""


## The speaker who steps out first: the step's `speaker`, else the first line's speaker, as a job id ("" if neither is a party member).
static func primary_speaker(step: Dictionary) -> String:
	var explicit: String = str(step.get("speaker", "")).strip_edges()
	if explicit != "":
		return job_for_speaker(explicit)
	var lines: Variant = step.get("lines", [])
	if lines is Array and not (lines as Array).is_empty() and (lines as Array)[0] is Dictionary:
		return job_for_speaker(str(((lines as Array)[0] as Dictionary).get("speaker", "")))
	return ""


## Every party job that speaks in the step, primary first, no repeats.
static func speaker_jobs(step: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var first: String = primary_speaker(step)
	if first != "":
		out.append(first)
	var lines: Variant = step.get("lines", [])
	if lines is Array:
		for line in lines:
			if line is Dictionary:
				var job: String = job_for_speaker(str((line as Dictionary).get("speaker", "")))
				if job != "" and not out.has(job):
					out.append(job)
	return out


## The jobs that become puppets: the step's `party` list when given, else the live party, else all five.
static func puppet_jobs(step: Dictionary, live_party: Array) -> Array[String]:
	var source: Array = []
	var declared: Variant = step.get("party", null)
	if declared is Array and not (declared as Array).is_empty():
		source = declared
	elif not live_party.is_empty():
		source = live_party
	else:
		source = PARTY_JOBS
	var out: Array[String] = []
	for j in source:
		var id: String = str(j).strip_edges().to_lower()
		if PARTY_JOBS.has(id) and not out.has(id):
			out.append(id)
	return out


## Speakers that are also puppets, in speaking order: the ones who step out.
static func stepping_out(step: Dictionary, puppets: Array) -> Array[String]:
	var out: Array[String] = []
	for j in speaker_jobs(step):
		if puppets.has(j):
			out.append(j)
	return out


## True when the step's primary speaker is on stage. When false the step's `fallback` decides.
static func speaker_is_present(step: Dictionary, puppets: Array) -> bool:
	var first: String = primary_speaker(step)
	return first != "" and puppets.has(first)


## A centred row of `count` offsets, `spacing` apart.
static func formation_offsets(count: int, spacing: float = DEFAULT_SPACING_PX) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for i in count:
		out.append(Vector2((float(i) - float(count - 1) / 2.0) * spacing, 0.0))
	return out


## What an absent opener does when no speaker_fallback covers: "skip" (default, the pop is dropped) or "box" (the lines play in the plain panel, nobody steps out).
static func fallback_of(step: Dictionary) -> String:
	var f: String = str(step.get("fallback", "skip"))
	return f if FALLBACKS.has(f) else "skip"


## Resolve a step against the jobs actually on stage.
## -> {mode: "pop"|"box"|"skip", lines: Array, speakers: Array[String]}
##  - an absent opener is replaced by `speaker_fallback` (that member says the opener's lines, relabelled);
##  - a line marked `skip_if_absent` is dropped when its own speaker is not on stage;
##  - with no opener and no fallback the step's `fallback` decides: "skip" drops everything, "box" shows the lines in the plain panel.
static func resolve(step: Dictionary, puppets: Array) -> Dictionary:
	var raw: Variant = step.get("lines", [])
	var lines_in: Array = raw if raw is Array else []
	var opener: String = primary_speaker(step)
	var fb: String = str(step.get("speaker_fallback", "")).strip_edges().to_lower()
	var remap: String = ""
	if opener != "" and not puppets.has(opener) and PARTY_JOBS.has(fb) and puppets.has(fb) and fb != opener:
		remap = opener
	var lines: Array = []
	for item in lines_in:
		if not (item is Dictionary):
			continue
		var line: Dictionary = (item as Dictionary).duplicate()
		var job: String = job_for_speaker(str(line.get("speaker", "")))
		if remap != "" and job == remap:
			line["speaker"] = fb.capitalize()
			line["theme"] = fb
			line["portrait"] = fb
		elif job != "" and not puppets.has(job) and bool(line.get("skip_if_absent", false)):
			continue
		lines.append(line)
	var present: bool = (opener != "" and puppets.has(opener)) or remap != ""
	var mode: String = "pop"
	if not present:
		mode = "box" if fallback_of(step) == "box" else "skip"
	if lines.is_empty():
		mode = "skip"
	var lead: Dictionary = {"lines": lines, "speaker": fb if remap != "" else str(step.get("speaker", ""))}
	return {"mode": mode, "lines": lines, "speakers": stepping_out(lead, puppets)}


## ---------------------------------------------------------------- validation

static func validate_step(step: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	if str(step.get("type", "")) != STEP_TYPE:
		errs.append("type must be '%s'" % STEP_TYPE)
	var lines: Variant = step.get("lines", null)
	if not (lines is Array) or (lines as Array).is_empty():
		errs.append("lines must be a non-empty array")
	else:
		for i in (lines as Array).size():
			var line: Variant = (lines as Array)[i]
			if not (line is Dictionary):
				errs.append("lines[%d] must be an object" % i)
				continue
			if str((line as Dictionary).get("speaker", "")).strip_edges() == "":
				errs.append("lines[%d].speaker is required" % i)
			if str((line as Dictionary).get("text", "")).strip_edges() == "":
				errs.append("lines[%d].text is required" % i)
	if step.has("speaker"):
		if not (step["speaker"] is String) or job_for_speaker(str(step["speaker"])) == "":
			errs.append("speaker must name a party job (fighter, cleric, mage, rogue, bard) or its display name")
	elif errs.is_empty() and primary_speaker(step) == "":
		errs.append("no speaker: give `speaker`, or make lines[0].speaker a party member")
	if step.has("party"):
		var party: Variant = step["party"]
		if not (party is Array) or (party as Array).is_empty():
			errs.append("party must be a non-empty array of job ids")
		else:
			for j in party:
				if not PARTY_JOBS.has(str(j).strip_edges().to_lower()):
					errs.append("party has unknown job '%s'" % str(j))
	if step.has("speaker_fallback") and (not (step["speaker_fallback"] is String) or not PARTY_JOBS.has(str(step["speaker_fallback"]).to_lower())):
		errs.append("speaker_fallback must be a party job id")
	if step.has("fallback") and not FALLBACKS.has(str(step["fallback"])):
		errs.append("fallback must be one of %s" % str(FALLBACKS))
	_check_number(step, "expand_sec", 0.05, 2.0, errs)
	_check_number(step, "collapse_sec", 0.05, 2.0, errs)
	_check_number(step, "step_out_px", 8.0, 64.0, errs)
	_check_number(step, "spacing_px", 12.0, 48.0, errs)
	return errs


static func _check_number(step: Dictionary, key: String, lo: float, hi: float, errs: Array[String]) -> void:
	if not step.has(key):
		return
	var v: Variant = step[key]
	if not (v is float or v is int) or float(v) < lo or float(v) > hi:
		errs.append("%s must be a number between %s and %s" % [key, str(lo), str(hi)])


## A whole pop scene: presentation "pop", only in-place steps, at least one valid party_pop, no backdrop.
static func validate_scene(data: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	if str(data.get("presentation", "")) != PRESENTATION:
		errs.append("presentation must be '%s'" % PRESENTATION)
	if data.has("background") and str(data.get("background", "")) != "":
		errs.append("a pop scene must not name a background (it plays on the live map)")
	var steps: Variant = data.get("steps", null)
	if not (steps is Array) or (steps as Array).is_empty():
		errs.append("steps must be a non-empty array")
		return errs
	var pops: int = 0
	for i in (steps as Array).size():
		var step: Variant = (steps as Array)[i]
		if not (step is Dictionary):
			errs.append("steps[%d] must be an object" % i)
			continue
		var t: String = str((step as Dictionary).get("type", ""))
		if not SCENE_STEP_TYPES.has(t):
			errs.append("steps[%d] type '%s' leaves the live map; a pop scene allows %s" % [i, t, str(SCENE_STEP_TYPES)])
			continue
		if t == STEP_TYPE:
			pops += 1
			for e in validate_step(step):
				errs.append("steps[%d]: %s" % [i, e])
	if pops == 0:
		errs.append("a pop scene needs at least one party_pop step")
	return errs


## The unprefixed flag names the scene's set_flag steps write (the director stores each as cutscene_flag_<name>).
static func scene_flags(data: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var steps: Variant = data.get("steps", [])
	if steps is Array:
		for s in steps:
			if s is Dictionary and str((s as Dictionary).get("type", "")) == "set_flag":
				out.append(str((s as Dictionary).get("flag", "")))
	return out


## ---------------------------------------------------------------- registry

static func load_registry() -> Array:
	if rows_override is Array:
		return rows_override
	if _rows is Array:
		return _rows
	_rows = []
	if FileAccess.file_exists(REGISTRY_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY_PATH))
		if parsed is Dictionary and (parsed as Dictionary).get("pops", null) is Array:
			_rows = (parsed as Dictionary)["pops"]
	return _rows


## The unprefixed flag a once-only pop's scene sets. Defaults to the row id (story convention: id `party_pop_w1_x` -> cutscene_flag_party_pop_w1_x).
static func once_flag_of(row: Dictionary) -> String:
	var f: String = str(row.get("once_flag", ""))
	return f if f != "" else str(row.get("id", ""))


static func validate_row(row: Dictionary) -> Array[String]:
	var errs: Array[String] = []
	var id: String = str(row.get("id", ""))
	if id == "":
		errs.append("id is required")
	var scene_id: String = str(row.get("cutscene", ""))
	if scene_id == "":
		errs.append("cutscene is required")
	elif not FileAccess.file_exists("res://data/cutscenes/%s.json" % scene_id):
		errs.append("cutscene '%s' has no data/cutscenes file" % scene_id)
	var trig: Variant = row.get("trigger", null)
	if not (trig is Dictionary):
		errs.append("trigger must be an object")
		return errs
	var t: Dictionary = trig
	var kind: String = str(t.get("type", ""))
	if not TRIGGER_TYPES.has(kind):
		errs.append("trigger.type must be one of %s" % str(TRIGGER_TYPES))
		return errs
	match kind:
		"map_enter":
			if str(t.get("map", "")) == "":
				errs.append("map_enter needs trigger.map")
		"chest_open":
			if str(t.get("chest", "")) == "":
				errs.append("chest_open needs trigger.chest")
		"interact":
			if str(t.get("target", "")) == "":
				errs.append("interact needs trigger.target (the id the call site passes to PartyPop.notify)")
		"region":
			if str(t.get("map", "")) == "":
				errs.append("region needs trigger.map")
			var r: Variant = t.get("rect", null)
			if not (r is Array) or (r as Array).size() != 4 or float((r as Array)[2]) <= 0.0 or float((r as Array)[3]) <= 0.0:
				errs.append("region needs trigger.rect [x, y, w, h] with w,h > 0")
		"tile":
			if str(t.get("map", "")) == "":
				errs.append("tile needs trigger.map")
			var c: Variant = t.get("cell", null)
			if not (c is Array) or (c as Array).size() != 2:
				errs.append("tile needs trigger.cell [col, row]")
	if row.has("delay") and (not (row["delay"] is float or row["delay"] is int) or float(row["delay"]) < 0.0 or float(row["delay"]) > 10.0):
		errs.append("delay must be 0..10 seconds")
	if row.has("requires_flags") and not (row["requires_flags"] is Array):
		errs.append("requires_flags must be an array of full flag keys")
	if scene_id != "" and FileAccess.file_exists("res://data/cutscenes/%s.json" % scene_id) and bool(row.get("once", true)):
		var scene: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % scene_id))
		if scene is Dictionary and not scene_flags(scene).has(once_flag_of(row)):
			errs.append("a once-only pop's scene must set_flag '%s' (the registry reads cutscene_flag_%s)" % [once_flag_of(row), once_flag_of(row)])
	return errs


static func _flag_set(constants: Dictionary, key: String) -> bool:
	return bool(constants.get(key, false))


static func is_done(row: Dictionary, constants: Dictionary) -> bool:
	return bool(row.get("once", true)) and _flag_set(constants, FLAG_PREFIX + once_flag_of(row))


static func requirements_met(row: Dictionary, constants: Dictionary) -> bool:
	var req: Variant = row.get("requires_flags", [])
	if req is Array:
		for k in req:
			if not _flag_set(constants, str(k)):
				return false
	return true


## Does `row` fire for this event? ctx: {map, chest, enemies, pos}.
static func row_matches(row: Dictionary, kind: String, ctx: Dictionary, constants: Dictionary) -> bool:
	var t: Variant = row.get("trigger", null)
	if not (t is Dictionary) or str((t as Dictionary).get("type", "")) != kind:
		return false
	if is_done(row, constants) or not requirements_met(row, constants):
		return false
	var trig: Dictionary = t
	var map_id: String = str(trig.get("map", ""))
	if map_id != "" and str(ctx.get("map", "")) != "" and map_id != str(ctx.get("map", "")):
		return false
	match kind:
		"map_enter":
			return map_id != "" and map_id == str(ctx.get("map", ""))
		"chest_open":
			return str(trig.get("chest", "")) == str(ctx.get("chest", ""))
		"interact":
			return str(trig.get("target", "")) == str(ctx.get("target", ""))
		"post_battle":
			var enemy: String = str(trig.get("enemy", ""))
			return enemy == "" or (ctx.get("enemies", []) as Array).has(enemy)
		"region":
			var r: Array = trig.get("rect", [0, 0, 0, 0])
			var pos: Vector2 = ctx.get("pos", Vector2(-1.0e9, -1.0e9))
			return Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])).has_point(pos)
		"tile":
			var c: Array = trig.get("cell", [0, 0])
			var ts: float = float(trig.get("tile_size", ctx.get("tile_size", 32.0)))
			var p: Vector2 = ctx.get("pos", Vector2(-1.0e9, -1.0e9))
			return Vector2i(int(floor(p.x / ts)), int(floor(p.y / ts))) == Vector2i(int(c[0]), int(c[1]))
	return false


static func first_match(rows: Array, kind: String, ctx: Dictionary, constants: Dictionary) -> Dictionary:
	for row in rows:
		if row is Dictionary and row_matches(row, kind, ctx, constants):
			return row
	return {}


## ---------------------------------------------------------------- firing

static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func _constants() -> Dictionary:
	var tree := _tree()
	if tree != null and tree.root.has_node("GameState"):
		var gs: Node = tree.root.get_node("GameState")
		if "game_constants" in gs and gs.game_constants is Dictionary:
			return gs.game_constants
	return {}


static func _director() -> Object:
	if director_override != null:
		return director_override
	var tree := _tree()
	var gl: Node = tree.root.get_node_or_null("GameLoop") if tree != null else null
	if gl != null and gl.has_method("get_cutscene_director"):
		return gl.get_cutscene_director()
	return null


## Fire the first matching, not-yet-done pop for this event. Returns the cutscene id it started or scheduled ("" if none).
## Honours the row's `delay` (a timer, not a coroutine, so callers never await); when it ends the pop re-checks that nothing else is playing.
static func notify(kind: String, ctx: Dictionary = {}) -> String:
	var row: Dictionary = first_match(load_registry(), kind, ctx, _constants())
	if row.is_empty():
		return ""
	var id: String = str(row.get("id", ""))
	if _scheduled.has(id):
		return ""
	var delay: float = float(row.get("delay", 0.0))
	if delay > 0.0:
		var tree := _tree()
		if tree == null:
			return ""
		_scheduled[id] = true
		tree.create_timer(delay).timeout.connect(func(): _fire(row), CONNECT_ONE_SHOT)
		return str(row.get("cutscene", ""))
	return str(row.get("cutscene", "")) if _fire(row) else ""


static func _fire(row: Dictionary) -> bool:
	var id: String = str(row.get("id", ""))
	var director: Object = _director()
	var scene_id: String = str(row.get("cutscene", ""))
	if director == null or bool(director.call("is_active")) or not bool(director.call("can_play", scene_id)):
		_scheduled.erase(id)  # refused: leave it for the next trigger, not lost
		return false
	if bool(row.get("once", true)):
		_scheduled[id] = true
	else:
		_scheduled.erase(id)
	director.call("play_cutscene", scene_id)
	return true


static func note_battle_won(enemies: Array) -> void:
	_won_enemies = enemies.duplicate()


## GameLoop calls this once an exploration map is built (and no story cutscene took the moment).
static func on_map_ready(map_id: String, scene: Node) -> void:
	if not _won_enemies.is_empty():
		var enemies: Array = _won_enemies
		_won_enemies = []
		if notify("post_battle", {"map": map_id, "enemies": enemies}) != "":
			return
	notify("map_enter", {"map": map_id})
	install_watcher(scene, map_id)


static func has_positional_rows(map_id: String, constants: Dictionary) -> bool:
	for row in load_registry():
		if not (row is Dictionary) or is_done(row, constants):
			continue
		var t: Variant = (row as Dictionary).get("trigger", {})
		if t is Dictionary and ["region", "tile"].has(str((t as Dictionary).get("type", ""))) and str((t as Dictionary).get("map", "")) == map_id:
			return true
	return false


## A node on the map that watches the player for region/tile rows. Null when this map has none.
static func install_watcher(scene: Node, map_id: String) -> Node:
	if scene == null or not is_instance_valid(scene) or not has_positional_rows(map_id, _constants()):
		return null
	var old: Node = scene.get_node_or_null("PartyPopWatcher")
	if old != null:
		return old
	var w: Node = load("res://src/cutscene/PartyPopWatcher.gd").new()
	w.name = "PartyPopWatcher"
	w.map_id = map_id
	scene.add_child(w)
	return w
