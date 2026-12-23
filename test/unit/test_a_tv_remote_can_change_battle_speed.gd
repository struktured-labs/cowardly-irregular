extends GutTest

## Battle speed is a raw pad face or the backtick key, so with a TV remote it could only be set from Settings, outside
## battle. The command menu now has a Speed row there, beside Formation and like it free of the turn.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BS := preload("res://src/battle/BattleScene.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _guard
var _was: bool
var _saved_scale := 1.0
var _saved_speed := 1.0
var _saved_index := 0


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_was = KeyLabel.tv_remote
	_saved_scale = Engine.time_scale
	_saved_speed = GameState.default_battle_speed
	_saved_index = BS._battle_speed_index
	BS._battle_speed_index = BS.DEFAULT_BATTLE_SPEED_INDEX
	assert_true(RealPads.none(), "PRECONDITION: no pad attached")


func after_each() -> void:
	KeyLabel.tv_remote = _was
	BS._battle_speed_index = _saved_index  # static: it outlives the scene
	GameState.default_battle_speed = _saved_speed
	Engine.time_scale = _saved_scale
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _battle() -> Node:
	var scene = SCENE.instantiate()
	scene.encounter_enemies = ["goblin"]
	add_child_autofree(scene)
	for i in 3:
		await get_tree().process_frame
	return scene


func _row(scene: Node) -> Dictionary:
	var items: Array = BattleCommandMenu.new(scene).build_command_menu_items_with_targets(scene.party_members[0])
	assert_gt(items.size(), 2, "CONTROL: the command menu built its rows")
	for item in items:
		if str(item.get("id", "")) == "battle_speed":
			return item
	return {}


func test_only_a_remote_gets_the_row() -> void:
	var scene := await _battle()
	KeyLabel.tv_remote = false
	assert_true(_row(scene).is_empty(), "a keyboard and a pad have a button, so their menu is unchanged")
	KeyLabel.tv_remote = true
	var row := _row(scene)
	assert_eq(str(row.get("label", "")), "Speed: %s" % scene.BATTLE_SPEED_LABELS[scene._battle_speed_index])
	assert_true(bool(row.get("turnless", false)), "it never spends the turn")


func test_ok_and_right_on_the_row_step_the_speed_and_queue_nothing() -> void:
	KeyLabel.tv_remote = true
	var scene := await _battle()
	var cmd := BattleCommandMenu.new(scene)
	var menu := Win98Menu.new()
	menu.is_root_menu = true
	menu.battle_mode = true
	add_child_autofree(menu)
	menu.setup("Command", [_row(scene)], Vector2(10, 10), "fighter")
	menu._can_accept_input = true
	menu.selected_index = 0
	menu.turnless_row_activated.connect(cmd._on_win98_turnless_row)
	scene.active_win98_menu = menu
	var start: int = scene._battle_speed_index
	menu._submit_actions()
	assert_eq(scene._battle_speed_index, start + 1, "OK is one step faster")
	assert_eq(str(menu.menu_items[0]["label"]), "Speed: %s" % scene.BATTLE_SPEED_LABELS[start + 1], "and the row says so")
	Win98Menu._last_advance_ms = -1000000
	menu._handle_advance_input()
	assert_eq(scene._battle_speed_index, start + 2, "Right steps it too")
	assert_eq(menu.get_queue_count(), 0, "and queues nothing")
	scene._battle_speed_index = scene.BATTLE_SPEEDS.size() - 1
	menu._submit_actions()
	assert_eq(scene._battle_speed_index, 0, "past the fastest it is the slowest again")
	scene.active_win98_menu = null
