extends GutTest

## Left/Right flips a one-or-all spell between one target and everyone; the two ways sound different (tools/gen_aim_cues.py).

const KEYS := ["menu_aim_all", "menu_aim_one"]

var _was_lr: bool
var _was_tv: bool


func before_each() -> void:
	_was_lr = bool(GameState.left_right_confirm)
	_was_tv = KeyLabel.tv_remote
	GameState.left_right_confirm = false
	KeyLabel.tv_remote = false
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	MenuNav._h_axis_held = false
	_forget()


func after_each() -> void:
	GameState.left_right_confirm = _was_lr
	KeyLabel.tv_remote = _was_tv
	RealPads.fake_devices = null
	MenuNav._h_axis_held = false
	_forget()


func _forget() -> void:
	for k in KEYS + ["menu_move"]:
		SoundManager._sfx_cooldowns.erase(k)


func _asked() -> Array:
	return (KEYS + ["menu_move"]).filter(func(k): return SoundManager._sfx_cooldowns.has(k))


func _list(everyone: bool) -> Win98Menu:
	var rows: Array = []
	if everyone:
		rows.append({"id": "all", "label": "All", "data": {"ability_id": "fire", "target_all": true, "target_type": "enemy"}})
	for i in 3:
		rows.append({"id": "t%d" % i, "label": "T%d" % i, "data": {"ability_id": "fire", "target_idx": i, "target_type": "enemy", "target_pos": Vector2(200, 150 + i * 120)}})
	var m := Win98Menu.new()
	m.battle_mode = true
	add_child_autofree(m)
	m.setup("Fire", rows, Vector2(500, 300), "mage")
	m._can_accept_input = true
	return m


func _press(m: Win98Menu, button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = true
	m._input(ev)


func test_each_way_has_its_own_cue() -> void:
	var m := _list(true)
	m.selected_index = 1
	_press(m, JOY_BUTTON_DPAD_RIGHT)
	assert_eq(m.selected_index, 0, "it is on everyone")
	assert_eq(_asked(), ["menu_aim_all"])
	_forget()
	_press(m, JOY_BUTTON_DPAD_RIGHT)
	assert_eq(m.selected_index, 1, "back on the one")
	assert_eq(_asked(), ["menu_aim_one"])


func test_moving_the_cursor_keeps_the_plain_tick() -> void:
	var m := _list(true)
	m.selected_index = 1
	_press(m, JOY_BUTTON_DPAD_DOWN)
	assert_eq(_asked(), ["menu_move"])


func test_a_list_with_no_everyone_never_uses_them() -> void:
	var m := _list(false)
	_press(m, JOY_BUTTON_DPAD_RIGHT)
	for k in KEYS:
		assert_false(k in _asked(), k)


func test_both_are_recorded_and_say_where_they_came_from() -> void:
	for k in KEYS:
		var e: Dictionary = SoundManager._sfx_manifest.get(k, {})
		assert_true(ResourceLoader.exists("res://" + str(e.get("file", ""))), "%s is imported" % k)
		assert_eq(str(e.get("source", "")), "tools/gen_aim_cues.py " + k)
