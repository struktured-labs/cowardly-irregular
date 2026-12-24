extends GutTest

## The first picture of the game, behind the prologue, showed Castle Harmonia on its ridge: the castle Theron's scene reveals an act later (2026-12-24).

const REVEAL := "world1_harmonia_after_cave_complete"

var _flags: Dictionary
var _consts: Dictionary
var _d: Node


func before_each() -> void:
	_flags = GameState.story_flags.duplicate(true)
	_consts = GameState.game_constants.duplicate(true)
	GameState.story_flags = {}
	for k in GameState.game_constants.keys():
		if str(k).begins_with("cutscene_flag_"):
			GameState.game_constants.erase(k)
	_d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(_d)


func after_each() -> void:
	GameState.story_flags = _flags
	GameState.game_constants = _consts


func _shown() -> String:
	assert_true(_d._try_load_backdrop_image({"background": "harmonia_square"}))
	return _d._background_texture.texture.resource_path.get_file().get_basename()


func test_the_square_has_no_castle_until_theron_shows_it() -> void:
	if GameState.is_world_unlocked(2):
		pass_test("this run already has World 2 open")
		return
	assert_eq(_shown(), "harmonia_square_early", "the opening shows a wooded ridge")
	GameState.set_story_flag(REVEAL, true)
	assert_eq(_shown(), "harmonia_square", "and the castle once it has appeared")


func test_every_twin_is_painted_and_the_opening_uses_one() -> void:
	for with_castle in _d.BEFORE_THE_CASTLE:
		for key in [with_castle, _d.BEFORE_THE_CASTLE[with_castle]]:
			assert_true(ResourceLoader.exists(_d.BACKDROP % key), "%s is painted" % key)
	var opening: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_prologue.json"))
	assert_true(_d.BEFORE_THE_CASTLE.has(str(opening["background"])), "CONTROL: the prologue's picture is one of them")


func test_a_painting_with_no_castle_is_left_alone() -> void:
	assert_eq(_d._still_for_now("harmonia_inn"), "harmonia_inn")
