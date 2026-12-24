extends GutTest

## The Theater dropped every scene whose id contained "guidance", "encounter" or "npcs", commented "encounter barks aren't story beats".
## Measured 2026-12-03 on e6cb544ec: 24 dropped, 23 of them played, and 15 (4 Masterite encounters, 11 village intros) replayable nowhere.
## Now NOT_IN_THEATER names the only scenes left out, each with its reason, and these arms keep each reason true.

const GdSource := preload("res://test/unit/helpers/gd_source.gd")
const CUTSCENE_DIR := "res://data/cutscenes/"
## The Theater names its own exclusions; that is not a caller, so the reach scan skips this one file.
const GALLERY := "res://src/ui/CutsceneGallery.gd"
const PARTY_CHAT := "res://src/cutscene/PartyChatSystem.gd"
const PARTY_CHAT_REASON := "Party Chat replays"
const UNPLAYED_REASON := "nothing plays it"
const UNWIRED_EPILOGUE_REASON := "an unwired epilogue"
const MAP_ONLY_REASON := "named only by the completion map"
const GAME_LOOP := "res://src/GameLoop.gd"

const SRC_DIRS := ["res://src/"]

## A scene can be reachable with ZERO occurrences of its id in src/: QuestSystem:184 is
## play_cutscene(cs) where cs is a quest's `cutscene_on_complete`, read from JSON. So the reach
## blob is code AND data. data/cutscenes/ is excluded — one scene naming another inside its own
## steps is not a dispatch, and including it would read cross-references as callers.
const DATA_DIRS := ["res://data/"]
const DATA_EXCLUDE := "res://data/cutscenes/"


func _scene_ids() -> Array:
	var ids: Array = []
	var dir := DirAccess.open(CUTSCENE_DIR)
	if dir == null:
		return ids
	dir.list_dir_begin()
	var f := dir.get_next()
	while f != "":
		if f.ends_with(".json"):
			var fh := FileAccess.open(CUTSCENE_DIR + f, FileAccess.READ)
			if fh != null:
				var json := JSON.new()
				if json.parse(fh.get_as_text()) == OK and json.data is Dictionary:
					var d: Dictionary = json.data
					# The Gallery skips these before its exclusion list — match it exactly.
					if str(d.get("id", "")) != "" and int(d.get("world", 0)) > 0:
						ids.append(str(d["id"]))
				fh.close()
		f = dir.get_next()
	dir.list_dir_end()
	return ids


## A fragment gate's "after" names the farewell it waits behind, and _epilogue_done_or_unwired steps over one that nothing plays: naming it there is not a caller.
## Read as one, it kept 15 unplayable Masterite farewells in the Theater, locked for good (2026-12-23).
func _without_after(code: String) -> String:
	var re := RegEx.create_from_string("\"after\"\\s*:\\s*\"[^\"]*\"")
	return re.sub(code, "", true)


func _src_code_blob() -> String:
	var parts: PackedStringArray = []
	var stack: Array = SRC_DIRS.duplicate()
	while not stack.is_empty():
		var d: String = str(stack.pop_back())
		var dir := DirAccess.open(d)
		if dir == null:
			continue
		dir.list_dir_begin()
		var f := dir.get_next()
		while f != "":
			if dir.current_is_dir():
				if not f.begins_with("."):
					stack.append(d + f + "/")
			elif f.ends_with(".gd") and d + f != GALLERY:
				parts.append(_without_after(GdSource.code_of(d + f)))
			f = dir.get_next()
		dir.list_dir_end()
	return "\n".join(parts)


## Every STRING VALUE in data/, minus the cutscene corpus itself — not the raw text.
##
## ⛔ A RAW `contains` OVER-REPORTS, which is @cowir-autogrind's direction of the same defect: a
## literal with no consumer. An id mentioned in a `description` or a quest's dialogue would read as
## a dispatch, so the guard would call an unreachable scene LIVE and stay green while saying
## something false. Matching a whole VALUE is field-agnostic and cannot match prose ABOUT the id:
## a description containing it is not equal to it.
func _data_values() -> Dictionary:
	var out: Dictionary = {}
	var stack: Array = DATA_DIRS.duplicate()
	while not stack.is_empty():
		var d: String = str(stack.pop_back())
		if d.begins_with(DATA_EXCLUDE):
			continue
		var dir := DirAccess.open(d)
		if dir == null:
			continue
		dir.list_dir_begin()
		var f := dir.get_next()
		while f != "":
			if dir.current_is_dir():
				if not f.begins_with("."):
					stack.append(d + f + "/")
			elif f.ends_with(".json"):
				var json := JSON.new()
				if json.parse(FileAccess.get_file_as_string(d + f)) == OK:
					_collect_strings(json.data, out)
			f = dir.get_next()
		dir.list_dir_end()
	return out


func _collect_strings(node: Variant, out: Dictionary) -> void:
	if node is String:
		out[node] = true
	elif node is Array:
		for x in node:
			_collect_strings(x, out)
	elif node is Dictionary:
		for k in node:
			_collect_strings(node[k], out)


## Source lines with unbalanced-paren continuations JOINED, so a call wrapped across lines is one
## subject. A line-based scan sees `play_cutscene(` and an EMPTY argument when the id sits on the
## next line — invisible, in the direction that passes. Measured 2026-09-16: 12 call sites, 0
## wrapped, so this changes nothing today and stops the parser depending on that.
func _joined_code_lines(blob: String = "") -> Array:
	var out: Array = []
	var buf := ""
	for raw in (blob if blob != "" else _src_code_blob()).split("\n"):
		buf += (" " if buf != "" else "") + str(raw).strip_edges()
		if buf.count("(") <= buf.count(")"):
			out.append(buf)
			buf = ""
	if buf != "":
		out.append(buf)
	return out


## Every play_cutscene() argument in src/, comments stripped, as written.
func _play_cutscene_arguments(blob: String = "") -> Array:
	var out: Array = []
	for raw in _joined_code_lines(blob):
		var line: String = raw
		var at := line.find("play_cutscene(")
		while at >= 0:
			var start := at + "play_cutscene(".length()
			var end := start
			var depth := 0
			while end < line.length():
				var ch := line[end]
				if ch == "(":
					depth += 1
				elif ch == ")":
					if depth == 0:
						break
					depth -= 1
				elif ch == "," and depth == 0:
					break
				end += 1
			out.append(line.substr(start, end - start).strip_edges())
			at = line.find("play_cutscene(", end)
	return out


## ANTI-VACUITY: an empty corpus makes "every exclusion is declared" true by construction.
func test_the_cutscene_corpus_is_really_scanned() -> void:
	var ids := _scene_ids()
	assert_gt(ids.size(), 150, "expected the full cutscene corpus, read %d ids" % ids.size())
	assert_true(ids.has("world1_prologue"), "a known scene must be among them")


## ⛔ THE VERDICTS ABOVE REST ON EVERY ID BEING WRITTEN OUT. @cowir-battle's DERIVED KEY shape:
## a reader that builds its key by concatenation is invisible to a text search, and widening the
## corpus moves you further from the answer rather than closer. CLAUDE.md already records three
## spellings for a cutscene id — a literal, a loop variable, and a CONST whose name appears once at
## its declaration and never at the call.
##
## 🔑 A VARIABLE OR CONST ARGUMENT IS FINE AND IS NOT WHAT THIS ARM REFUSES: those carry ids that
## came from data, which the blob above now scans. What breaks the guard is a dispatch site that
## ASSEMBLES an id from pieces, because then the id exists in neither file as a string. Measured
## 2026-09-16: zero such sites today — so this arm ratchets a property rather than re-measuring an
## absence, which is the difference between a verdict that holds and one that happens to be true.
func test_no_cutscene_id_is_assembled_at_the_dispatch_site() -> void:
	var args := _play_cutscene_arguments()
	assert_gt(args.size(), 3,
		"ANTI-VACUITY: expected several play_cutscene call sites, found %d — a parser that reads " % args.size() +
		"none would ratchet nothing")

	var assembled: Array = []
	for a in args:
		var arg: String = str(a)
		if arg.contains("+") or arg.contains("%") or arg.contains(".format("):
			assembled.append(arg)
	assert_eq(assembled, [],
		"a cutscene id is being ASSEMBLED at the call, so it exists as a string nowhere and this " +
		"guard's LIVE/UNPLAYED column cannot see it. Either dispatch a whole id, or teach " +
		"_data_blob/_src_code_blob about the construction: %s" % [assembled])


func _theater_ids() -> Array:
	var g := CutsceneGallery.new()
	g._scan_cutscenes()
	var out: Array = []
	for world in g._items_by_world:
		for e in g._items_by_world[world]:
			out.append(str(e["id"]))
	g.free()
	out.sort()
	return out


func test_every_exclusion_is_a_real_scene_with_a_reason() -> void:
	var ids := _scene_ids()
	assert_gt(CutsceneGallery.NOT_IN_THEATER.size(), 0, "CONTROL: the exclusion list is read")
	for id in CutsceneGallery.NOT_IN_THEATER:
		assert_true(ids.has(id), "NOT_IN_THEATER names %s, which is not a scene on disk: strike it" % id)
		assert_gt(str(CutsceneGallery.NOT_IN_THEATER[id]).length(), 10, "%s is left out with no reason" % id)


func test_the_theater_lists_every_scene_it_does_not_name() -> void:
	var expected: Array = []
	for id in _scene_ids():
		if not CutsceneGallery.NOT_IN_THEATER.has(id):
			expected.append(id)
	expected.sort()
	var listed := _theater_ids()
	assert_true(listed.has("world1_arbiter_encounter"), "CONTROL: a Masterite encounter is in the Theater")
	assert_true(listed.has("world1_harmonia_npcs"), "CONTROL: a village intro is in the Theater")
	assert_false(listed.has("world1_guidance_cave"), "CONTROL: a Party Chat tip is not")
	assert_eq(listed, expected, "the Theater leaves out a scene NOT_IN_THEATER does not name (or lists one it does): a silent exclusion is back")


func test_a_party_chat_reason_is_true() -> void:
	var registry: Dictionary = load(PARTY_CHAT).get_script_constant_map().get("REGISTRY", {})
	assert_gt(registry.size(), 8, "CONTROL: Party Chat's REGISTRY is read")
	for id in CutsceneGallery.NOT_IN_THEATER:
		if str(CutsceneGallery.NOT_IN_THEATER[id]).contains(PARTY_CHAT_REASON):
			assert_true(registry.has(id), "%s is left out because Party Chat replays it, but Party Chat's REGISTRY does not have it" % id)


func test_an_unplayed_reason_is_still_true() -> void:
	var blob := _src_code_blob()
	var data := _data_values()
	assert_true(blob.contains("_get_pending_story_cutscene"), "CONTROL: src/ was read")
	assert_true(data.has("world1_orrery"), "CONTROL: data/ string values were read (a quest's cutscene_on_complete)")
	var checked := 0
	for id in CutsceneGallery.NOT_IN_THEATER:
		if not str(CutsceneGallery.NOT_IN_THEATER[id]).begins_with(UNPLAYED_REASON):
			continue
		checked += 1
		assert_false(blob.contains("\"%s\"" % id) or data.has(id), "%s is left out as unplayed, but src/ or data/ now names it: let it into the Theater" % id)
	assert_gt(checked, 0, "CONTROL: at least one unplayed exclusion was checked")
	assert_false(blob.contains("NOT_IN_THEATER := {"), "CONTROL: the Theater's own list is not read as a caller")



## A scene nothing names can never be seen, so its Theater row stays "??? (locked)" and the count never reaches its total.
func test_every_theater_scene_is_named_by_something_that_could_play_it() -> void:
	var blob := _src_code_blob()
	var data := _data_values()
	var listed := _theater_ids()
	assert_gt(listed.size(), 150, "CONTROL: the Theater's own list is read")
	assert_true(blob.contains("\"world1_prologue\""), "CONTROL: a scene the story gate returns is found in src/")
	assert_true(data.has("world1_orrery"), "CONTROL: a quest's cutscene_on_complete is found in data/")
	var never: Array = []
	for id in listed:
		if not (blob.contains("\"%s\"" % id) or data.has(id)):
			never.append(id)
	assert_eq(never, [], "these Theater scenes are named nowhere in src/ or data/, so they stay locked forever: wire them, or leave them out in NOT_IN_THEATER with a 'nothing plays it' reason")


func test_a_fragment_waiting_behind_a_farewell_is_not_its_caller() -> void:
	var raw := GdSource.code_of(GAME_LOOP)
	assert_true(raw.contains("\"after\": \"world2_tempo_defeat\""), "CONTROL: GameLoop still names an unplayed farewell in a fragment gate")
	var read := _without_after(raw)
	assert_false(read.contains("\"world2_tempo_defeat\""), "and that is not read as playing it")
	assert_true(read.contains("\"world2_warden_defeat\""), "while a farewell a gate returns still is")
	assert_true(read.contains("\"world2_fragment_tempo\""), "and so is the fragment itself")
	assert_true(_theater_ids().has("world1_tempo_defeat"), "the World 1 farewells play now, so the Theater has them")


## GameLoop skips an epilogue that has no completion flag; once one gains a flag it plays, and leaving it out of the Theater would hide it.
func test_an_unwired_epilogue_reason_is_still_true() -> void:
	var flags: Dictionary = load(GAME_LOOP).get_script_constant_map().get("_CUTSCENE_COMPLETION_FLAGS", {})
	assert_gt(flags.size(), 50, "CONTROL: GameLoop's completion map is read")
	assert_true(flags.has("world1_epilogue"), "CONTROL: a wired epilogue reads as wired")
	var checked := 0
	for id in CutsceneGallery.NOT_IN_THEATER:
		if not str(CutsceneGallery.NOT_IN_THEATER[id]).begins_with(UNWIRED_EPILOGUE_REASON):
			continue
		checked += 1
		assert_false(flags.has(id), "%s is left out as an unwired epilogue, but GameLoop now gives it a completion flag, so it plays: let it into the Theater" % id)
	assert_eq(checked, 4, "CONTROL: the four unwired epilogues (worlds 2-5) were checked")


## Two scene guards skip this file because NOT_IN_THEATER names scenes NOT played; that holds only while the Theater replays entry.id and nothing else.
func test_the_theater_plays_no_scene_by_name() -> void:
	var code := GdSource.code_of(GALLERY)
	assert_true(code.contains("NOT_IN_THEATER"), "CONTROL: the Theater's own source is read")
	assert_eq(_play_cutscene_arguments(code), ["entry.id"], "the Theater plays a scene some other way than the replay of entry.id; test_orphan_boss_cutscene_registry and test_no_scene_cancels_another_scenes_gate_regression skip this file (THEATER_LIST), so drop that skip or keep the Theater playing only entry.id")


## The completion map records a flag for a scene; it does not play it, so a scene the map alone names never unlocks.
func test_a_map_only_reason_is_still_true() -> void:
	var blob := _src_code_blob()
	var at := blob.find("const _CUTSCENE_COMPLETION_FLAGS")
	assert_gt(at, -1, "CONTROL: GameLoop's completion map is in the src blob")
	var end := blob.find("\n}", at)
	assert_gt(end, at, "CONTROL: the completion map's closing brace is found")
	var rest := blob.substr(0, at) + blob.substr(end)
	assert_true(rest.contains("\"world1_prologue\""), "CONTROL: a scene a gate returns is still named outside the map")
	var data := _data_values()
	var checked := 0
	for id in CutsceneGallery.NOT_IN_THEATER:
		if not str(CutsceneGallery.NOT_IN_THEATER[id]).begins_with(MAP_ONLY_REASON):
			continue
		checked += 1
		assert_true(blob.substr(at, end - at).contains("\"%s\"" % id), "%s is left out as named only by the completion map, but the map no longer names it: fix the reason" % id)
		assert_false(rest.contains("\"%s\"" % id) or data.has(id), "%s is left out as named only by the completion map, but src/ or data/ now names it elsewhere, so something may play it: let it into the Theater" % id)
	assert_gt(checked, 0, "CONTROL: at least one map-only exclusion was checked")
