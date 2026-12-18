extends GutTest

## Intro-side counterpart to test_defeat_cutscene_names_the_boss_that_triggered_it_regression: the aftermath side was repaired, the intro side was never asked.

const GdSource := preload("res://test/unit/helpers/gd_source.gd")
const DUNGEON_DIR := "res://src/maps/dungeons"
const CUTSCENE_DIR := "res://data/cutscenes"
const MONSTERS_PATH := "res://data/monsters.json"

## Scripts under the dungeon dir that declare a boss_id but are NOT a dungeon instance.
const NOT_A_DUNGEON_INSTANCE := {
	"DragonCave.gd": "base class — the four dragon caves extend it and set their own boss_id",
}

## ⛔ A SECOND LIST RATHER THAN A SECOND MEANING FOR THE FIRST. VertexAntechamber IS a dungeon
## instance, so filing it under NOT_A_DUNGEON_INSTANCE would make that const's NAME false — the
## exact shape the parity ledger's `target_type` entry had, where a reason true of half the system
## read as a complete one.
##
## ⚠️ AND THE EXEMPTION HAS A COST THIS FILE ALREADY NAMES: an unscraped script is silently outside
## every other assert here. Stated rather than absorbed. The coverage it would otherwise get lives in
## test_every_trial_fields_a_monster_that_exists, which checks that each trial's occupant exists in
## monsters.json and still carries the mechanic its trial is named for — derived from
## TrialRouting.TRIAL_MONSTERS, which is the thing this file cannot scrape.
const BOSS_ID_ROUTED_AT_RUNTIME := {
	"VertexAntechamber.gd": "boss_id is chosen by TrialRouting from how the save played, so there is no literal to scrape — the whole point of the routed arena. It authors no boss_cutscene_id either: the three intros are cowir-story's",
}

## A third reason, kept apart from the two above: a dungeon with no boss at all clears boss_id so DragonCave's default is never read.
const BOSSLESS_BY_DESIGN := {
	"RivetRowTunnels.gd": "the W4 maintenance tunnels are a quest map with no B tile; boss_id = \"\" so the base class's 'dragon' default never reaches a lookup",
}

var _monsters: Dictionary


func before_all() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(MONSTERS_PATH))
	_monsters = raw if raw is Dictionary else {}


## boss_id + boss_cutscene_id scraped from each dungeon script, keyed by script name.
func _dungeons() -> Dictionary:
	var out: Dictionary = {}
	var dir := DirAccess.open(DUNGEON_DIR)
	if dir == null:
		return out
	for f in dir.get_files():
		if not f.ends_with(".gd"):
			continue
		var src := GdSource.code_of("%s/%s" % [DUNGEON_DIR, f])
		var bid := _quoted_after(src, "boss_id")
		var cid := _quoted_after(src, "boss_cutscene_id")
		if bid != "" and cid != "":
			out[f] = {"boss_id": bid, "cutscene": cid}
	return out


func _quoted_after(src: String, field: String) -> String:
	var needle := "%s = \"" % field
	var i := src.find(needle)
	if i < 0:
		return ""
	var start := i + needle.length()
	var end := src.find("\"", start)
	return src.substr(start, end - start) if end > start else ""


func _scene(cid: String) -> Dictionary:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [CUTSCENE_DIR, cid]))
	return raw if raw is Dictionary else {}


func _masterite_portraits(scene: Dictionary) -> Array:
	var out: Dictionary = {}
	for step in scene.get("steps", []):
		if not (step is Dictionary):
			continue
		for line in (step as Dictionary).get("lines", []):
			if line is Dictionary:
				var p: String = str((line as Dictionary).get("portrait", ""))
				if p.begins_with("masterite_"):
					out[p] = true
	var keys: Array = out.keys()
	keys.sort()
	return keys


func _card_names(scene: Dictionary) -> Array:
	var out: Array = []
	for step in scene.get("steps", []):
		if step is Dictionary and (step as Dictionary).get("type") == "boss_intro":
			var n: String = str((step as Dictionary).get("name", ""))
			if n != "":
				out.append(n)
	return out


func test_the_dungeon_scan_finds_real_dungeons() -> void:
	var d := _dungeons()
	assert_gt(d.size(), 8, "CONTROL: the dungeon scrape should find most of the dungeon scripts, found %d" % d.size())
	assert_true(d.has("RootProcess.gd"), "CONTROL: a known dungeon with both fields must be found")
	assert_false(d.has("ZzzNotADungeon.gd"), "CONTROL: a fabricated dungeon must not be found")
	## DragonCave and WhisperingCave are the only dungeon scripts carrying `\"\"\"` fences, so they are the
	## only two where the strip does region parity rather than a line pass — floor them by name.
	assert_true(GdSource.code_of("%s/DragonCave.gd" % DUNGEON_DIR).contains("func _ready"),
		"CONTROL: DragonCave's code must survive comment-stripping")
	assert_true(GdSource.code_of("%s/WhisperingCave.gd" % DUNGEON_DIR).contains("func _transition_to_floor"),
		"CONTROL: WhisperingCave's code must survive comment-stripping — 26 docstring fences, so parity is live here")
	for f in d:
		assert_true(_scene(d[f]["cutscene"]).has("steps"),
			"%s dispatches '%s' but that scene did not parse" % [f, d[f]["cutscene"]])


func test_the_scraper_covers_every_script_that_declares_a_boss() -> void:
	var scraped := _dungeons()
	var unscraped: Array = []
	var dir := DirAccess.open(DUNGEON_DIR)
	assert_not_null(dir, "the dungeon dir must open")
	if dir == null:
		return
	for f in dir.get_files():
		if not f.ends_with(".gd") or scraped.has(f):
			continue
		if GdSource.code_of("%s/%s" % [DUNGEON_DIR, f]).contains("boss_id"):
			unscraped.append(f)
	unscraped.sort()
	var excused: Array = NOT_A_DUNGEON_INSTANCE.keys()
	excused.append_array(BOSS_ID_ROUTED_AT_RUNTIME.keys())
	excused.append_array(BOSSLESS_BY_DESIGN.keys())
	excused.sort()
	assert_eq(unscraped, excused,
		("a script under %s declares a boss_id but the scrape below did not capture it, so it is "
		+ "SILENTLY OUTSIDE every other assert in this file. The scrape reads the literal form "
		+ "`boss_id = \"...\"`; it does not see `var boss_id: String = \"...\"`, a constant, or a "
		+ "computed id — and a miss drops coverage without failing anything. That is the shape that "
		+ "made cowir-battle's ninja guard score 5/5 green against the commit falsifying it. Either "
		+ "teach _quoted_after the new form or excuse the file here with a reason. Unscraped: %s") % [DUNGEON_DIR, str(unscraped)])


func test_every_masterite_dungeon_intro_shows_the_boss_it_spawns() -> void:
	var offenders: Array = []
	var checked := 0
	var d := _dungeons()
	for f in d:
		var bid: String = d[f]["boss_id"]
		if not bid.begins_with("masterite_"):
			continue
		checked += 1
		var ports := _masterite_portraits(_scene(d[f]["cutscene"]))
		if ports.is_empty():
			continue
		if ports != [bid]:
			offenders.append("%s spawns %s but its intro shows %s" % [f, bid, str(ports)])
	assert_gt(checked, 3, "CONTROL: several dungeons must have a masterite boss, saw %d" % checked)
	assert_eq(offenders, [],
		("a dungeon's intro scene must show the masterite it actually spawns. A portrait id is not prose: "
		+ "masterite_arbiter_abstract is 'Arbiter of Function' (W6), a different character from "
		+ "masterite_arbiter_futuristic 'Arbiter of the Benchmark' (W5). RootProcess showed the wrong one "
		+ "while its own aftermath showed the right one. Offenders: %s") % str(offenders))


## Card names: test_a_boss_is_introduced_by_the_name_it_fights_under (2026-12-12 reversed the dungeon-framed pin).
