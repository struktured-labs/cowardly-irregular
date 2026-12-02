extends GutTest

## struktured 2026-12-01: "we need a way to adjust battle speed outside a battle conveniently".
## The field menu's Battle Speed row and the field shortcut (` / left trigger) must write the
## same persisted setting the in-battle control and Settings already use, and a later battle
## must start at that speed.

const BS := preload("res://src/battle/BattleScene.gd")
const OM := preload("res://src/ui/OverworldMenu.gd")
const GdSource := preload("res://test/unit/helpers/gd_source.gd")
const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")

const SETTINGS_PATH := "user://settings.json"

var _backup: PackedByteArray = PackedByteArray()
var _had_file := false
var _saved_index := 0
var _saved_default: float = 0.0
var _bm: RefCounted = null
var _scene: Node = null
var _saved_scale := 1.0


func before_each() -> void:
	_bm = BattleStateHelper.new()
	_bm.snapshot()
	_backup = FileAccess.get_file_as_bytes(SETTINGS_PATH)
	_had_file = not _backup.is_empty()
	_saved_index = BS._battle_speed_index
	_saved_default = GameState.default_battle_speed
	_saved_scale = Engine.time_scale


func after_each() -> void:
	if _scene and is_instance_valid(_scene):
		_scene.queue_free()
	_scene = null
	if _had_file:
		if FileAccess.get_file_as_bytes(SETTINGS_PATH) != _backup:
			var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
			if f != null:
				f.store_buffer(_backup)
				f.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)
	BS._battle_speed_index = _saved_index
	GameState.default_battle_speed = _saved_default
	Engine.time_scale = _saved_scale
	if _bm != null:
		_bm.restore()


func _party(n: int = 1) -> Array:
	var out: Array = []
	for i in n:
		var c := Combatant.new()
		c.combatant_name = "Member%d" % i
		add_child_autofree(c)
		out.append(c)
	return out


func _menu() -> OverworldMenu:
	var m: OverworldMenu = OM.new()
	add_child_autofree(m)
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.setup(_party(2))
	m.visible = true
	m.modulate.a = 1.0
	m._submenu_open = false
	return m


func _select_speed(m: OverworldMenu) -> int:
	for i in m._menu_options.size():
		if str(m._menu_options[i].get("id", "")) == "battle_speed":
			m.selected_index = i
			return i
	return -1


func _key(action: String, pressed: bool = true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.pressed = pressed
	match action:
		"ui_left":
			ev.keycode = KEY_LEFT
		"ui_right":
			ev.keycode = KEY_RIGHT
		"ui_accept":
			ev.keycode = KEY_X
		_:
			ev.keycode = KEY_NONE
	return ev


func test_the_field_menu_names_the_live_speed() -> void:
	BS.set_battle_speed_index(2, false)
	var m := _menu()
	var row := _select_speed(m)
	assert_gte(row, 0, "the field menu must include a Battle Speed row")
	assert_eq(str(m._menu_options[row].get("label", "")), "Battle Speed: 2x",
		"the row must show the same label the in-battle readout uses")


func test_confirm_on_the_row_cycles_the_shared_setting() -> void:
	BS.set_battle_speed_index(1, false)
	var m := _menu()
	assert_gte(_select_speed(m), 0, "PRECONDITION: the Battle Speed row must exist")
	m._handle_menu_action("battle_speed")
	assert_eq(BS._battle_speed_index, 2, "Confirm steps one rung up")
	assert_eq(BS.battle_speed_label(), "2x")
	assert_almost_eq(float(GameState.default_battle_speed), BS.BATTLE_SPEEDS[2], 0.0001,
		"GameState must follow so Settings and the next battle agree")
	assert_eq(str(m._menu_options[_select_speed(m)].get("label", "")), "Battle Speed: 2x",
		"the row must refresh in place")


func test_confirm_wraps_from_the_fastest_rung() -> void:
	BS.set_battle_speed_index(BS.BATTLE_SPEEDS.size() - 1, false)
	var m := _menu()
	assert_gte(_select_speed(m), 0)
	m._handle_menu_action("battle_speed")
	assert_eq(BS._battle_speed_index, 0, "Confirm wraps from 64x back to 1x, like an in-battle tap")
	assert_eq(BS.battle_speed_label(), "1x")


func test_left_and_right_on_the_row_step_the_same_setting() -> void:
	BS.set_battle_speed_index(2, false)
	var m := _menu()
	assert_gte(_select_speed(m), 0)
	m._nav_step("ui_right")
	assert_eq(BS._battle_speed_index, 3, "right is one rung faster")
	m._nav_step("ui_left")
	m._nav_step("ui_left")
	assert_eq(BS._battle_speed_index, 1, "left is one rung slower")
	assert_almost_eq(float(GameState.default_battle_speed), BS.BATTLE_SPEEDS[1], 0.0001)


func test_left_and_right_clamp_at_the_ends() -> void:
	BS.set_battle_speed_index(0, false)
	var m := _menu()
	assert_gte(_select_speed(m), 0)
	m._nav_step("ui_left")
	assert_eq(BS._battle_speed_index, 0, "left at 1x stays, like Settings")
	BS.set_battle_speed_index(BS.BATTLE_SPEEDS.size() - 1, false)
	m._nav_step("ui_right")
	assert_eq(BS._battle_speed_index, BS.BATTLE_SPEEDS.size() - 1, "right at 64x stays")


func test_left_right_on_another_row_still_walk_the_columns() -> void:
	var m := _menu()
	# A two-column layout so a right press would move if this weren't the speed row.
	m._menu_cols = 2
	m._menu_per_col = 3
	m._menu_options = []
	for id in ["items", "equipment", "jobs", "status", "save"]:
		m._menu_options.append({"id": id, "label": id, "enabled": true})
	m.selected_index = 0
	var was: int = BS._battle_speed_index
	m._nav_step("ui_right")
	assert_eq(m.selected_index, 3, "right on a normal row still moves to the next column")
	assert_eq(BS._battle_speed_index, was, "and must not touch battle speed")


func test_the_field_shortcut_key_is_the_same_one_battle_uses() -> void:
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_QUOTELEFT
	assert_true(BS.is_field_speed_key_event(ev), "the US backtick must fire the field shortcut")
	ev.keycode = KEY_ASCIICIRCUM
	ev.physical_keycode = KEY_QUOTELEFT
	assert_true(BS.is_field_speed_key_event(ev), "the key left of 1 must fire it on QWERTZ too")
	ev.physical_keycode = KEY_EQUAL
	assert_false(BS.is_field_speed_key_event(ev), "a caret printed somewhere else must not")
	ev.pressed = false
	ev.keycode = KEY_QUOTELEFT
	ev.physical_keycode = KEY_QUOTELEFT
	assert_false(BS.is_field_speed_key_event(ev), "a release must not step the speed")


func test_the_field_shortcut_writes_the_same_setting() -> void:
	BS.set_battle_speed_index(1, false)
	var next: int = BS.cycle_battle_speed(1, true, true)
	assert_eq(next, 2)
	assert_eq(BS._battle_speed_index, 2)
	assert_eq(BS.field_speed_toast_text(), "Battle Speed: 2x")
	assert_almost_eq(float(GameState.default_battle_speed), BS.BATTLE_SPEEDS[2], 0.0001)


func test_the_value_persists_through_settings_round_trip() -> void:
	BS.set_battle_speed_index(1, false)
	BS.cycle_battle_speed(2, true, true)
	assert_eq(BS._battle_speed_index, 3, "CONTROL: the cycle must have moved the rung before we reload")
	var saved: int = BS._battle_speed_index
	var saved_speed: float = GameState.default_battle_speed
	BS._battle_speed_index = 0
	GameState.default_battle_speed = BS.BATTLE_SPEEDS[0]
	SaveSystem.load_settings()
	assert_eq(BS._battle_speed_index, saved, "a field change must still be the rung after load_settings")
	assert_almost_eq(float(GameState.default_battle_speed), saved_speed, 0.0001)


func test_a_later_battle_starts_at_the_field_rung() -> void:
	BS.set_battle_speed_index(3, true)  # 2.5x, engine 0.625 — set through the field writer
	_scene = load("res://src/battle/BattleScene.tscn").instantiate()
	add_child(_scene)
	await get_tree().process_frame
	# This is the restore _on_battle_started runs: the live scale follows the persisted index.
	_scene._set_battle_time_scale(BS.BATTLE_SPEEDS[BS._battle_speed_index])
	assert_almost_eq(float(_scene._hitlag_base_scale), 0.625, 0.0001,
		"a battle that starts after the field change must run at that speed")
	var src: String = GdSource.code_of("res://src/battle/BattleScene.gd")
	assert_true(src.contains("_set_battle_time_scale(BATTLE_SPEEDS[_battle_speed_index])"),
		"battle start must keep reading the shared static, not a second copy of the ladder")


func test_the_input_map_binds_the_field_shortcut() -> void:
	assert_true(InputMap.has_action(BS.FIELD_SPEED_ACTION),
		"cycle_battle_speed must be a real InputMap action")
	var has_key := false
	var has_trigger := false
	for ev in InputMap.action_get_events(BS.FIELD_SPEED_ACTION):
		if ev is InputEventKey and (ev as InputEventKey).keycode == KEY_QUOTELEFT:
			has_key = true
		if ev is InputEventJoypadMotion and (ev as InputEventJoypadMotion).axis == JOY_AXIS_TRIGGER_LEFT:
			has_trigger = true
	assert_true(has_key, "the action must bind the same backtick battle uses")
	assert_true(has_trigger, "and the left trigger, which is free while walking the field")
