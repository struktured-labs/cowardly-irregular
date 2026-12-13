extends GutTest

## On the title menu, Up on the first row and Down on the last moved nothing and played nothing, while every other list end in the game buzzes.
## A step past either end now plays menu_error and leaves the selection; a real step still plays menu_move. Read through cooldown stamps, whose CONTROL is the first arm.

const TitleScript = preload("res://src/ui/TitleScreen.gd")
const SfxState := preload("res://test/unit/helpers/sfx_state.gd")
## TitleScreen's _ready starts the title theme; restore what it moves, as test_four_more_menus_step_once_regression does.
const SM_FIELDS := ["_current_area", "_current_world_suffix", "_music_playing", "_current_music", "_current_ambient_key"]

var _saved_sm: Dictionary = {}


func before_all() -> void:
	for f in SM_FIELDS:
		_saved_sm[f] = SoundManager.get(f)


func after_all() -> void:
	SoundManager.stop_music()
	for f in SM_FIELDS:
		SoundManager.set(f, _saved_sm[f])


func before_each() -> void:
	SoundManager._sfx_cooldowns.clear()


func after_each() -> void:
	SoundManager._sfx_cooldowns.clear()
	SoundManager._sfx_suppressed_by_cooldown = false
	SfxState.release_streams()


func _stamped(key: String) -> bool:
	return SoundManager._sfx_cooldowns.has(key)


## A title menu of three enabled rows, the cursor on `at`.
func _title(at: int) -> Node:
	var m = TitleScript.new()
	add_child_autofree(m)
	m.visible = true
	m._can_input = true
	m._phase = TitleScript.Phase.MENU
	m.menu_items.clear()
	for label in ["Continue", "New Game", "Settings"]:
		m.menu_items.append({"label": label, "enabled": true})
	m.selected_index = at
	SoundManager._sfx_cooldowns.clear()
	return m


func test_the_cue_oracle_can_see_a_cue() -> void:
	assert_false(_stamped("menu_error"), "FLOOR: the stamp table starts clean")
	SoundManager.play_ui("menu_error")
	assert_true(_stamped("menu_error"), "CONTROL: play_ui leaves a stamp, or every arm here measures nothing")


func test_a_step_inside_the_menu_still_moves_and_clicks() -> void:
	var m = _title(0)
	m._move_selection(1)
	assert_eq(int(m.selected_index), 1, "CONTROL: Down moved one row")
	assert_true(_stamped("menu_move"), "a step that moved must still play menu_move")
	assert_false(_stamped("menu_error"), "a step that moved must not play the refusal")


func test_a_step_past_either_end_is_refused() -> void:
	var m = _title(0)
	m._move_selection(-1)
	assert_eq(int(m.selected_index), 0, "Up on the first row stayed there")
	assert_false(_stamped("menu_move"), "Up on the first row moved nothing and still played menu_move")
	assert_true(_stamped("menu_error"), "Up on the first row moved nothing and said nothing")
	var m2 = _title(2)
	m2._move_selection(1)
	assert_eq(int(m2.selected_index), 2, "Down on the last row stayed there")
	assert_false(_stamped("menu_move"), "Down on the last row moved nothing and still played menu_move")
	assert_true(_stamped("menu_error"), "Down on the last row moved nothing and said nothing")
