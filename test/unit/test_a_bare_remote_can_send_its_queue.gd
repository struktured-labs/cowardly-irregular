extends GutTest

## struktured on his TV with only its remote, 2026-12-25: "I couldnt advance or defer". Right queued, but no row said so, and OK
## always added the highlighted action before sending. These use the arrows, OK and Back.

const ROWS := [{"id": "attack", "label": "Attack"}, {"id": "guard", "label": "Guard"},
	{"id": "defer", "label": "Defer", "data": null}, {"id": "advance_row", "label": Win98Menu.ADVANCE_ROW_OFF, "data": null, "turnless": true}]
const SEND := 3
const PAD_ID := 3

var _was: bool
var _sent: Array
var _single: Array


func before_each() -> void:
	_was = KeyLabel.tv_remote
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {}
	RealPads._proven.clear()
	RealPads.remote_in_hand = false
	_sent = []
	_single = []


func after_each() -> void:
	RealPads.fake_devices = null
	RealPads._proven.clear()
	RealPads.remote_in_hand = false
	KeyLabel.tv_remote = _was


func _menu(rows: Array = ROWS) -> Win98Menu:
	var m := Win98Menu.new()
	m.is_root_menu = true
	m.battle_mode = true
	m.expand_left = true
	add_child_autofree(m)
	m.setup("Command", rows.duplicate(true), Vector2(10, 10), "fighter")
	m._can_accept_input = true
	m.selected_index = 0
	m.set_max_queue_size(4)
	m.actions_submitted.connect(func(a): _sent.append(a.map(func(x): return x["id"])))
	m.item_selected.connect(func(id, _d): _single.append(id))
	return m


func _press(m: Win98Menu, key: Key) -> void:
	Win98Menu._last_advance_ms = -1000000
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = true
	m._input(ev)


func _down_to(m: Win98Menu, row: int) -> void:
	for i in m.menu_items.size():
		if m.selected_index == row:
			return
		_press(m, KEY_DOWN)
	assert_eq(m.selected_index, row, "PRECONDITION: Down reaches the row")


func test_two_actions_queued_and_sent_with_ok_alone() -> void:
	var m := _menu()
	_down_to(m, SEND)
	_press(m, KEY_ENTER)
	assert_eq([_sent, _single], [[], []], "turning it on ends nothing")
	_down_to(m, 0)
	_press(m, KEY_ENTER)
	assert_eq(m.get_queue_count(), 1, "OK queues while it is on")
	assert_eq(m.selected_index, SEND, "and stands on Send")
	assert_eq(m.menu_items[SEND]["label"], "Send 1 action")
	_down_to(m, 1)
	_press(m, KEY_ENTER)
	assert_eq(m.menu_items[SEND]["label"], "Send 2 actions")
	assert_eq(_sent, [], "still the player's turn")
	_press(m, KEY_ENTER)
	assert_eq(_sent, [["attack", "guard"]], "exactly what was queued, nothing added")


func test_right_then_send_adds_nothing() -> void:
	var m := _menu()
	_press(m, KEY_RIGHT)
	_press(m, KEY_RIGHT)
	_down_to(m, SEND)
	_press(m, KEY_ENTER)
	assert_eq(_sent, [["attack", "attack"]])


func test_one_queued_action_can_be_sent() -> void:
	var m := _menu()
	_press(m, KEY_RIGHT)
	_down_to(m, SEND)
	_press(m, KEY_ENTER)
	assert_eq(_single, ["attack"])


func test_back_takes_one_off_then_turns_it_off() -> void:
	var m := _menu()
	_down_to(m, SEND)
	_press(m, KEY_ENTER)
	_down_to(m, 0)
	_press(m, KEY_ENTER)
	_press(m, KEY_ESCAPE)
	assert_eq(m.get_queue_count(), 0)
	assert_eq(m.menu_items[SEND]["label"], "Advance: now pick one", "still queueing")
	_press(m, KEY_ESCAPE)
	assert_eq(m.menu_items[SEND]["label"], Win98Menu.ADVANCE_ROW_OFF)
	_down_to(m, 0)
	_press(m, KEY_ENTER)
	assert_eq(_single, ["attack"], "and OK acts at once again")


func test_a_target_is_queued_and_its_list_closes() -> void:
	var rows := ROWS.duplicate(true)
	rows[0] = {"id": "attack_menu", "label": "Attack", "submenu": [{"id": "attack_0", "label": "Slime"}, {"id": "attack_1", "label": "Bat"}]}
	var m := _menu(rows)
	_down_to(m, SEND)
	_press(m, KEY_ENTER)
	_down_to(m, 0)
	if not is_instance_valid(m.submenu):
		_press(m, KEY_ENTER)
	assert_true(is_instance_valid(m.submenu), "PRECONDITION: the target list is open")
	var targets: Win98Menu = m.submenu
	targets._can_accept_input = true
	targets.selected_index = 1
	_press(targets, KEY_ENTER)
	assert_eq(m._queued_actions.map(func(x): return x["id"]), ["attack_1"])
	assert_null(m.submenu, "the list is closed")
	assert_eq(m.selected_index, SEND)


func test_defer_works_with_ok_while_queueing_is_on() -> void:
	var m := _menu()
	_down_to(m, SEND)
	_press(m, KEY_ENTER)
	_down_to(m, 2)
	_press(m, KEY_ENTER)
	assert_eq(_single, ["defer"])


func _pad_button(index: JoyButton) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = index
	ev.device = PAD_ID
	ev.pressed = true
	return ev


func _key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	return ev


func test_what_was_pressed_last_is_in_hand() -> void:
	RealPads.fake_devices = {PAD_ID: {"name": "Xbox Wireless Controller", "known": true}}
	assert_false(KeyLabel.remote_only(), "PRECONDITION: a pad is connected")
	assert_false(RealPads.changed_hands(_key(KEY_ESCAPE)), "Android can send Back for a pad's button")
	assert_true(RealPads.changed_hands(_key(KEY_RIGHT)))
	assert_true(KeyLabel.remote_only(), "the remote was picked up")
	assert_string_contains(Win98Menu.hint_text(), "[Right] Advance")
	assert_false(RealPads.changed_hands(_key(KEY_DOWN)), "news once")
	assert_true(RealPads.changed_hands(_pad_button(JOY_BUTTON_DPAD_UP)))
	assert_false(KeyLabel.remote_only(), "the pad was picked up again")
	KeyLabel.tv_remote = false
	assert_false(RealPads.changed_hands(_key(KEY_RIGHT)), "a desktop keyboard beside a pad changes nothing")
	assert_eq(RealPads.ids(), [PAD_ID] as Array[int])


func test_the_switch_redraws_without_a_chime() -> void:
	RealPads.fake_devices = {PAD_ID: {"name": "Xbox Wireless Controller", "known": true}}
	watch_signals(InputProfileManager)
	InputProfileManager._on_window_input(_key(KEY_RIGHT))
	await wait_process_frames(2)
	assert_signal_emit_count(InputProfileManager, "input_device_changed", 1)
	InputProfileManager._on_window_input(_key(KEY_RIGHT))
	await wait_process_frames(2)
	assert_signal_emit_count(InputProfileManager, "input_device_changed", 1, "only when it changes")


func test_a_list_with_rows_out_of_sight_says_so() -> void:
	var rows: Array = []
	for i in 12:
		rows.append({"id": "row_%d" % i, "label": "Row %d" % i})
	var m := Win98Menu.new()
	m.is_root_menu = true
	m.battle_mode = true
	m.screen_floor_y = 260.0
	add_child_autofree(m)
	m.setup("Command", rows, Vector2(10, 10), "fighter")
	await wait_process_frames(3)
	m._can_accept_input = true
	assert_gt(m._max_visible_rows, 0, "PRECONDITION: the list is capped")
	var above := m.find_child("MoreAbove", true, false) as Polygon2D
	var below := m.find_child("MoreBelow", true, false) as Polygon2D
	assert_eq([above.visible, below.visible], [false, true], "at the top")
	_down_to(m, 6)
	assert_eq([above.visible, below.visible], [true, true], "in the middle")
	_down_to(m, 11)
	assert_eq([above.visible, below.visible], [true, false], "at the bottom")
	var short := _menu()
	await wait_process_frames(2)
	assert_null(short.find_child("MoreBelow", true, false), "CONTROL: a list that fits has none")


## cowir-main: a pad that is on and never touched is a live suspect for "I couldnt advance or defer".
func test_an_untouched_pad_does_not_take_the_remotes_buttons() -> void:
	RealPads.fake_devices = {PAD_ID: {"name": "SNES30", "known": true}}
	var m := _menu()
	var ev := _key(KEY_RIGHT)
	InputProfileManager._on_window_input(ev)
	Win98Menu._last_advance_ms = -1000000
	m._input(ev)
	assert_eq(m.get_queue_count(), 1, "the very first Right queues")
	assert_string_contains(Win98Menu.hint_text(), "[Right] Advance")


## Back stops Auto during the fight. The line under an all-Auto fight named only the menu's buttons, and no menu ever opened.
func test_the_line_under_an_auto_fight_says_how_to_stop_it() -> void:
	var hero := Combatant.new()
	hero.initialize({"name": "Zz Probe", "max_hp": 10, "max_mp": 0, "attack": 1, "defense": 1, "magic": 1, "speed": 1})
	add_child_autofree(hero)
	var party: Array = BattleManager.player_party.duplicate()
	var flags: Dictionary = AutobattleSystem.autobattle_enabled.duplicate()
	BattleManager.player_party.assign([hero])
	AutobattleSystem.autobattle_enabled = {"someone_else": true}
	var by_hand := Win98Menu.idle_hint_text()
	AutobattleSystem.autobattle_enabled = {"zz_probe": true}
	var on_auto := Win98Menu.idle_hint_text()
	KeyLabel.tv_remote = false
	var on_a_desktop := Win98Menu.idle_hint_text()
	var menu_line := Win98Menu.hint_text()
	BattleManager.player_party.assign(party)
	AutobattleSystem.autobattle_enabled = flags
	assert_string_contains(by_hand, "[Right] Advance", "nobody in this party is on Auto")
	assert_eq(on_auto, "[Back] Stop Auto and choose for yourself")
	assert_eq(on_a_desktop, menu_line, "a desktop's line is unchanged")


## The line was written before the party was known, so a fight that began on Auto kept the menu's line.
func test_the_auto_badge_brings_the_line_up_to_date() -> void:
	var scene = load("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(scene)
	await get_tree().process_frame
	var line := scene.find_child("HintLabel", true, false) as Label
	assert_not_null(line, "PRECONDITION: the fixture has a hint line")
	if scene._ui_manager._auto_toggle_button == null:
		scene._ui_manager._create_auto_toggle_button()
	assert_not_null(scene._ui_manager._auto_toggle_button, "PRECONDITION: and the badge")
	var hero := Combatant.new()
	hero.initialize({"name": "Zz Probe", "max_hp": 10, "max_mp": 0, "attack": 1, "defense": 1, "magic": 1, "speed": 1})
	add_child_autofree(hero)
	var party: Array = BattleManager.player_party.duplicate()
	var flags: Dictionary = AutobattleSystem.autobattle_enabled.duplicate()
	BattleManager.player_party.assign([hero])
	AutobattleSystem.autobattle_enabled = {"zz_probe": true}
	line.text = "stale"
	scene._ui_manager._update_auto_toggle_button()
	var said := line.text
	BattleManager.player_party.assign(party)
	AutobattleSystem.autobattle_enabled = flags
	assert_eq(said, "[Back] Stop Auto and choose for yourself")


## The fight menu at 200% held four rows: Auto, Trust, Attack, Ability. Defer was below them, unseen (cowir-main's picture, 2026-12-26).
func test_a_capped_menu_opens_with_defer_in_view() -> void:
	var rows := [{"id": "autobattle", "label": "Auto: this turn", "skip_default": true}, {"id": "trust_toggle", "label": "Trust", "skip_default": true},
		{"id": "attack", "label": "Attack"}, {"id": "ability_menu", "label": "Ability"}, {"id": "item_menu", "label": "Item"},
		{"id": "defer", "label": "Defer", "data": null}, {"id": "cycle_formation", "label": "Formation", "data": null, "turnless": true}]
	var m := Win98Menu.new()
	m.is_root_menu = true
	m.battle_mode = true
	add_child_autofree(m)
	m.anchor_position = Vector2(10, 10)
	m.screen_floor_y = 1.0
	m.setup("Command", rows, Vector2(10, 10), "fighter")
	var chrome := m.size.y - m._window_px
	m.screen_floor_y = Win98Menu.MENU_SCREEN_MARGIN * 2 + chrome + m._description_room + m._row_top(4) + 1.0
	m._build_menu()
	await wait_process_frames(3)
	m._can_accept_input = true
	assert_eq(m._max_visible_rows, 4, "PRECONDITION: four rows fit")
	assert_eq(m._scroll_offset, 2, "it opens on Attack")
	assert_gt(m._scroll_offset + m._max_visible_rows, 5, "so Defer is in view")
	assert_true((m.find_child("MoreAbove", true, false) as Polygon2D).visible, "and the arrow says Auto and Trust are above")
	_press(m, KEY_UP)
	assert_eq(m._scroll_offset, 1, "Up brings them back")
