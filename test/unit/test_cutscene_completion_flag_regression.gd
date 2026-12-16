extends GutTest

## Regression test for the story cutscene completion flag bug
## (2026-05-20).
##
## Bug: GameLoop._play_story_cutscene played the cutscene but never set
## any completion flag. So _get_pending_story_cutscene's check pattern
## (`talked_to_theron AND not chapter1_complete`) stayed true forever,
## and the Elder Theron cutscene replayed on every map re-entry. Quest
## log also stayed showing "talk to Elder Theron" because it reads the
## same flag.
##
## Fix: added _CUTSCENE_COMPLETION_FLAGS const mapping cutscene_id →
## flag name. _play_story_cutscene now sets the flag when the cutscene
## finishes, breaking the loop.
##
## Tested structurally because instantiating CutsceneDirector + running
## a real cutscene end-to-end is fragile under GUT.


func _read(path: String) -> String:
	var file = FileAccess.open(path, FileAccess.READ)
	assert_not_null(file, "file should exist: %s" % path)
	var text = file.get_as_text()
	file.close()
	return text


func test_play_story_cutscene_sets_completion_flag() -> void:
	"""GameLoop._play_story_cutscene must set the completion flag when
	the cutscene finishes. Without this, the trigger condition stays
	true and the cutscene loops every time the player re-enters the
	triggering area."""
	var text = _read("res://src/GameLoop.gd")
	var idx = text.find("func _play_story_cutscene")
	assert_gt(idx, -1, "_play_story_cutscene must exist")
	var next_func = text.find("\nfunc ", idx + 1)
	if next_func == -1:
		next_func = text.length()
	var body = text.substr(idx, next_func - idx)
	# Must reference the completion-flag map AND set a flag in game_constants.
	assert_true(body.find("_CUTSCENE_COMPLETION_FLAGS") != -1,
		"_play_story_cutscene must reference _CUTSCENE_COMPLETION_FLAGS (regression: flag-set logic missing, cutscene loops)")
	assert_true(body.find("GameState.game_constants[") != -1,
		"_play_story_cutscene must write to GameState.game_constants on completion")


func test_completion_flag_map_covers_world1_critical_cutscenes() -> void:
	"""The W1 cutscenes that trigger via story flags (prologue, chapter1,
	chapter3, chapter4) MUST have entries in the completion-flag map.
	If chapter1 is removed, Elder Theron's loop bug reappears."""
	var text = _read("res://src/GameLoop.gd")
	# Anchor on the const DEFINITION specifically — tick 214 added other
	# const/var declarations elsewhere in the file that reference the
	# name in comments, so the bare `find("_CUTSCENE_COMPLETION_FLAGS")`
	# returns the wrong position.
	var map_idx = text.find("const _CUTSCENE_COMPLETION_FLAGS")
	assert_gt(map_idx, -1, "const _CUTSCENE_COMPLETION_FLAGS must exist")
	# Body between the const decl and the next "}" close
	var close_idx = text.find("}", map_idx)
	var map_body = text.substr(map_idx, close_idx - map_idx)
	# Each W1 cutscene id must have an entry mapping to its flag.
	for pair in [
		["world1_prologue",  "cutscene_flag_prologue_complete"],
		["world1_chapter1",  "cutscene_flag_chapter1_complete"],
		["world1_chapter3",  "cutscene_flag_chapter3_complete"],
		["world1_chapter4",  "cutscene_flag_chapter4_complete"],
	]:
		var cutscene_id = pair[0]
		var flag_name = pair[1]
		assert_true(map_body.find(cutscene_id) != -1,
			"completion map must include '%s' (regression: Elder Theron loop class)" % cutscene_id)
		assert_true(map_body.find(flag_name) != -1,
			"completion map must declare flag '%s'" % flag_name)


func test_get_pending_story_cutscene_still_checks_chapter1_flag() -> void:
	"""Sanity guard: the trigger that the fix breaks must still exist.
	If the trigger gets removed or restructured, this test fails to
	remind us to re-verify the completion-flag wiring."""
	var text = _read("res://src/GameLoop.gd")
	var idx = text.find("func _get_pending_story_cutscene")
	assert_gt(idx, -1, "_get_pending_story_cutscene must exist")
	var next_func = text.find("\nfunc ", idx + 1)
	if next_func == -1:
		next_func = text.length()
	var body = text.substr(idx, next_func - idx)
	# Confirm the chapter1 trigger pair (talked_to_theron + chapter1_complete)
	# is intact — those are the conditions the bug ran through.
	assert_true(body.find("talked_to_theron") != -1,
		"chapter1 trigger must still check talked_to_theron")
	assert_true(body.find("cutscene_flag_chapter1_complete") != -1,
		"chapter1 trigger must still check cutscene_flag_chapter1_complete")


## The arm above hand-lists four W1 ids. The gate returns SIXTY-THREE, and the
## fragment loop reaches twenty more whose id never appears beside a `return`.
## So fifty-nine gated cutscenes were defended by nothing, and a new gate added
## without a flag reds no test — while the symptom is the loop this file exists
## for. Derived from GameLoop's own source so the corpus cannot fall behind it.
func _slice(text: String, anchor: String) -> String:
	var i := text.find(anchor)
	assert_gt(i, -1, "anchor must exist: %s" % anchor)
	# Close on "\n}" rather than the first "}" — a brace inside a value or a
	# comment would otherwise truncate the slice and read as a short corpus.
	var close := text.find("\n}", i)
	return text.substr(i, close - i) if close > i else text.substr(i)


func _captures(pattern: String, text: String) -> Array:
	var re := RegEx.create_from_string(pattern)
	var out: Array = []
	for m in re.search_all(text):
		var s := m.get_string(1)
		if not out.has(s):
			out.append(s)
	return out


func test_every_gated_cutscene_has_a_completion_flag() -> void:
	var text := _read("res://src/GameLoop.gd")
	var flagged := _captures('(?m)^\\s*"([a-z0-9_]+)"\\s*:', _slice(text, "const _CUTSCENE_COMPLETION_FLAGS"))
	var fragments := _captures('(?m)^\\s*"([a-z0-9_]+)"\\s*:', _slice(text, "const _FRAGMENT_GATES"))
	var returned := _captures('return\\s+"([a-z0-9_]+)"', _slice(text, "func _get_pending_story_cutscene"))

	# Corpus floors: a mis-anchored slice yields a short list, and a short list
	# is indistinguishable from a clean one in the assertion below.
	assert_gt(flagged.size(), 60, "flag map should hold 80+ ids — read %d" % flagged.size())
	assert_gt(returned.size(), 50, "the gate returns 60+ ids literally — read %d" % returned.size())
	assert_gt(fragments.size(), 10, "the fragment table holds one id per masterite — read %d" % fragments.size())

	var unflagged: Array = []
	for id in returned:
		if not flagged.has(id):
			unflagged.append(id)
	for id in fragments:
		if not flagged.has(id):
			unflagged.append("%s (fragment loop)" % id)
	assert_eq(unflagged.size(), 0,
		"these cutscenes are gated but have no _CUTSCENE_COMPLETION_FLAGS entry, so each replays on every gate check (Elder Theron loop): %s" % str(unflagged))
