extends GutTest

## While a grind ran, its three legends offered a TV remote Y, T, P and R, keys it does not have; only Back did anything. Right
## now shows the dashboard and Up toggles turbo, and every legend names what the remote really has.

const Helper := preload("res://src/ui/autogrind/AutogrindInputHelper.gd")
const Dashboard := preload("res://src/ui/autogrind/AutogrindDashboard.gd")

var _was: bool


class StubController extends Node:
	var cycles := 0
	func cycle_tier() -> void:
		cycles += 1


class StubBattle extends Node:
	var turbo_mode := false


func before_each() -> void:
	assert_true(RealPads.none(), "PRECONDITION: no pad attached")
	_was = KeyLabel.tv_remote


func after_each() -> void:
	KeyLabel.tv_remote = _was
	BattleManager.turbo_mode = false


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	return e


func test_only_a_remotes_arrows_mean_something() -> void:
	KeyLabel.tv_remote = false
	assert_eq(Helper.remote_action(_key(KEY_RIGHT)), "", "a keyboard's arrows still do nothing here")
	assert_eq(Helper.classify_event(_key(KEY_T)), "tier_cycle", "CONTROL: its own key works")
	KeyLabel.tv_remote = true
	assert_eq(Helper.classify_event(_key(KEY_RIGHT)), "tier_cycle", "Right works on the dashboard's own screen too")
	assert_eq(Helper.remote_action(_key(KEY_UP)), "turbo")
	assert_eq(Helper.classify_event(_key(KEY_UP)), "", "turbo stays GameLoop's, as on every device")


func test_right_and_up_reach_the_running_grind() -> void:
	KeyLabel.tv_remote = true
	var gl = load("res://src/GameLoop.gd").new()
	add_child_autofree(gl)
	var controller := StubController.new()
	add_child_autofree(controller)
	var battle := StubBattle.new()
	add_child_autofree(battle)
	gl._autogrind_controller = controller
	gl.current_scene = battle
	gl.current_state = gl.LoopState.AUTOGRIND
	gl._input(_key(KEY_RIGHT))
	assert_eq(controller.cycles, 1, "Right shows the dashboard")
	gl._input(_key(KEY_UP))
	assert_true(battle.turbo_mode, "Up turns turbo on")
	gl._input(_key(KEY_UP))
	assert_false(battle.turbo_mode, "and off again")
	gl._autogrind_controller = null
	gl.current_scene = null


func test_every_legend_names_only_what_a_remote_has() -> void:
	KeyLabel.tv_remote = false
	assert_string_contains(Helper.grind_hud_strip(), "P: Pause", "CONTROL: a keyboard keeps its line")
	assert_eq(Dashboard.footer_rows().filter(func(r): return r == "").size(), 0, "CONTROL: and all four footer rows")
	KeyLabel.tv_remote = true
	assert_eq(Helper.grind_hud_strip(), "Up: Turbo    Right: Dashboard    Back: Exit")
	assert_eq(Dashboard.footer_rows(), ["", "", "Right: Dashboard", "Back: Exit"])
	var table := Helper.grind_reference_rows()
	for word in ["Up", "Right", "Back"]:
		assert_string_contains(table, word)
	assert_false(table.contains("Pause"), "Pause is not offered: a remote could not resume")
	var scene = load("res://src/battle/BattleScene.gd").new()
	assert_eq(scene._grind_console_controls(), Helper.grind_hud_strip(), "the battle console says the same")
	scene.free()
