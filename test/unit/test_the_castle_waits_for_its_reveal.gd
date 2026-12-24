extends GutTest
## Castle Harmonia stood in the village's battle backdrop from the first hour, long before Theron's reveal: "It has always been there. It has not always been visible"
## (world1_harmonia_after_cave; cowir-story, 2026-12-23). A backdrop layer may now wait for a story flag.

const BG := preload("res://src/battle/BattleBackground.gd")
const FOLDER := "res://assets/battle_backdrops/layered/w1_harmonia/"
const REVEAL := "cutscene_flag_world1_harmonia_after_cave_complete"

var _was: Variant


func before_each() -> void:
	_was = GameState.game_constants.get(REVEAL, null)


func after_each() -> void:
	if _was == null:
		GameState.game_constants.erase(REVEAL)
	else:
		GameState.game_constants[REVEAL] = _was


func _drawn() -> Array:
	return (BG.load_layer_spec(FOLDER)["layers"] as Array).filter(func(l): return BG.layer_is_revealed(l)).map(func(l): return l["texture"])


func test_the_castle_waits_for_therons_reveal() -> void:
	GameState.game_constants.erase(REVEAL)
	var before := _drawn()
	GameState.game_constants[REVEAL] = true
	var after := _drawn()
	assert_gt(before.size(), 1, "CONTROL: the village itself is there from the start")
	assert_eq(after.filter(func(t): return not t in before), ["castle.png"], "only the castle appears, and only then")


func test_every_waited_for_flag_is_one_the_story_sets() -> void:
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var seen := 0
	for folder in BG.all_layered_folders():
		for layer in BG.load_layer_spec(folder).get("layers", []):
			if layer.has("after"):
				seen += 1
				assert_true(src.contains("\"%s\"," % layer["after"]), "%s waits for %s, which nothing sets: it would never be drawn" % [folder, layer["after"]])
	assert_gt(seen, 0, "CONTROL: a layer that waits")
