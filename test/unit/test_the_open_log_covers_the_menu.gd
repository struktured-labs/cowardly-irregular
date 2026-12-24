extends GutTest

## The full battle log was drawn at the UI's own depth, so a hero's speech bubble (95) and the command menu (100) lay across its
## lines: exactly the state a player opens it in, while choosing. It also stayed up when the fight ended.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _guard
var _scene: Node = null


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_scene = SCENE.instantiate()
	_scene.encounter_enemies = ["goblin"]
	add_child_autofree(_scene)
	for i in 3:
		await get_tree().process_frame


func after_each() -> void:
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


## The depth `item` is really drawn at: z_index adds up through its parents while they are relative.
func _depth(item: CanvasItem) -> int:
	var z := 0
	var at: Node = item
	while at is CanvasItem:
		z += (at as CanvasItem).z_index
		if not (at as CanvasItem).z_as_relative:
			break
		at = at.get_parent()
	return z


func test_it_is_drawn_over_the_menu_and_a_bubble() -> void:
	_scene._command_menu.show_win98_command_menu(_scene.party_members[0])
	var menu = _scene.active_win98_menu
	assert_not_null(menu, "CONTROL: the command menu is up")
	BattleSpeechBubble.spawn(_scene, Vector2(600, 300), "Mage", "Stand back.")
	var bubble: CanvasItem = null
	for child in _scene.get_children():
		if child is BattleSpeechBubble:
			bubble = child
	assert_not_null(bubble, "CONTROL: a hero is talking")
	_scene._toggle_log_overlay()
	var log_view: CanvasItem = _scene._log_overlay
	assert_not_null(log_view, "CONTROL: the log opened")
	if menu == null or bubble == null or log_view == null:
		return
	assert_eq(log_view.get_canvas(), (menu as CanvasItem).get_canvas(), "SCOPE: same canvas, so depth decides")
	assert_gt(_depth(log_view), _depth(menu), "the menu does not lie across the log")
	assert_gt(_depth(log_view), _depth(bubble), "nor does a speech bubble")


func test_it_closes_when_the_fight_ends() -> void:
	_scene._toggle_log_overlay()
	assert_not_null(_scene._log_overlay, "CONTROL: the log is open")
	_scene.retire_battle_hud()
	assert_null(_scene._log_overlay, "the results own the screen")
	_scene.retire_battle_hud()
	assert_null(_scene._log_overlay, "and a second end does not open it again")
