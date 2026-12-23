extends GutTest

## A TV remote has OK, Back and a d-pad, so it could not zoom an ability's text (west face / keyboard A), and the prompts
## named A. Left now zooms on both ability lists; Right stays inert while zoomed; on Passives Left is still the tab key.

const Win98MenuClass := preload("res://src/ui/Win98Menu.gd")
const MENU := preload("res://src/ui/AbilitiesMenu.gd")
const CombatantScript := preload("res://src/battle/Combatant.gd")

var _was: bool
var _was_lr: bool


func before_each() -> void:
	_was = KeyLabel.tv_remote
	_was_lr = bool(GameState.left_right_confirm)
	GameState.left_right_confirm = false
	assert_true(Input.get_connected_joypads().is_empty(), "PRECONDITION: no pad attached")


func after_each() -> void:
	KeyLabel.tv_remote = _was
	GameState.left_right_confirm = _was_lr


func _key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	return ev


## The battle's ability submenu, opened from a root command menu.
func _battle_list() -> Win98Menu:
	var holder := Control.new()
	add_child_autofree(holder)
	holder.size = Vector2(1280, 720)
	var rows := [{"id": "ability_menu_slash", "label": "Slash", "tooltip": "Slash with weapon", "submenu": [{"id": "ability_slash_enemy_0", "label": "Goblin"}]}]
	var items := [{"id": "ability_menu", "label": "Ability", "submenu": rows}, {"id": "attack_menu", "label": "Attack"}]
	var root = Win98MenuClass.new()
	holder.add_child(root)
	root.setup("Fighter", items, Vector2(400, 420), "fighter")
	for i in 3:
		await get_tree().process_frame
	root._can_accept_input = true
	root._do_open_submenu(0, items[0])
	for i in 3:
		await get_tree().process_frame
	var sub = root.submenu
	assert_not_null(sub, "CONTROL: the Ability submenu opened")
	if sub:
		assert_true(sub.is_ability_list(), "CONTROL: it is the ability list")
		sub._can_accept_input = true
	return sub


func _field_menu() -> Control:
	var pc = CombatantScript.new()
	pc.combatant_name = "Mira"
	pc.job = JobSystem.get_job("mage")
	add_child_autofree(pc)
	var m: Control = MENU.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(m)
	m.setup(pc)
	m._build_ui()
	await get_tree().process_frame
	return m


func _footer(m: Control) -> String:
	for l in m.get_children():
		if l is Label and str(l.name).begins_with("Footer") and not l.is_queued_for_deletion():
			return (l as Label).text
	return ""


func test_on_a_keyboard_left_does_not_zoom_and_the_hint_is_the_bound_key() -> void:
	assert_false(AbilityZoom.pressed(_key(KEY_LEFT)))
	assert_eq(AbilityZoom.hint(), InputProfileManager.hint_for_action(String(AbilityZoom.ACTION)))
	var sub := await _battle_list()
	if sub:
		sub._input(_key(KEY_LEFT))
		assert_false(sub.is_zoomed())


func test_left_zooms_the_battle_list_and_left_or_back_leaves() -> void:
	KeyLabel.tv_remote = true
	var sub := await _battle_list()
	if sub == null:
		return
	sub._update_tooltip()
	var chip := sub._tooltip_label.get_node_or_null("ZoomChip") as Label
	assert_eq(chip.text if chip else "", "Left: Zoom", "the chip names a button the remote has")
	sub._input(_key(KEY_LEFT))
	assert_true(sub.is_zoomed(), "Left zooms")
	sub._input(_key(KEY_LEFT))
	assert_false(sub.is_zoomed(), "Left again un-zooms")
	sub._input(_key(KEY_LEFT))
	if not sub.is_zoomed():
		return
	sub._input(_key(KEY_ESCAPE))
	assert_false(sub.is_zoomed(), "Back un-zooms")
	assert_false(sub._is_closing or sub.is_queued_for_deletion(), "and does not close the list")


## Settings → Left/Right Confirm makes Left confirm here; on a remote the button the chip names wins (cowir-main 37744).
func test_zoom_wins_over_left_right_confirm_on_a_remote() -> void:
	GameState.left_right_confirm = true
	var keyboard := await _battle_list()
	if keyboard:
		keyboard._input(_key(KEY_LEFT))
		assert_false(keyboard.is_zoomed(), "CONTROL: with a keyboard Left does not zoom")
		assert_not_null(keyboard.submenu, "CONTROL: it confirms, opening the target list")
	KeyLabel.tv_remote = true
	var sub := await _battle_list()
	if sub:
		sub._input(_key(KEY_LEFT))
		assert_true(sub.is_zoomed(), "Left zooms, as the chip says")
		assert_true(sub.submenu == null, "and confirms nothing")


## A stick push is many events with no echo flag; each one toggling the zoom would flicker it.
func test_a_stick_push_is_not_the_remotes_left() -> void:
	KeyLabel.tv_remote = true
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = -1.0
	assert_true(stick.is_action_pressed("ui_left"), "CONTROL: the stick does press ui_left")
	assert_false(AbilityZoom.pressed(stick), "but it does not zoom")
	assert_true(AbilityZoom.pressed(_key(KEY_LEFT)), "CONTROL: the remote's Left does")


func test_right_queues_nothing_while_zoomed() -> void:
	KeyLabel.tv_remote = true
	var sub := await _battle_list()
	if sub == null:
		return
	sub._input(_key(KEY_LEFT))
	assert_true(sub.is_zoomed(), "PRECONDITION: zoomed")
	sub._input(_key(KEY_RIGHT))
	assert_true(sub.is_zoomed(), "Right leaves the reading view up")
	assert_eq(sub._get_root_menu()._queued_actions.size(), 0, "and queues no action")
	assert_true(sub.submenu == null, "and opens no target list")


func test_left_zooms_the_field_abilities_tab_only() -> void:
	KeyLabel.tv_remote = true
	var m := await _field_menu()
	assert_true(m._has_selection(), "PRECONDITION: an ability is highlighted")
	assert_string_contains(_footer(m), "Left: Zoom")
	assert_string_contains(_footer(m), "→: Passives")
	assert_false(_footer(m).contains("Click"), "a TV has no mouse")
	m._input(_key(KEY_LEFT))
	assert_true(m._zoomed, "Left zooms on Abilities")
	if not m._zoomed:
		return  # Back would close and free the menu this test goes on to use
	m._input(_key(KEY_ESCAPE))
	assert_false(m._zoomed, "Back un-zooms")
	await get_tree().process_frame
	m._input(_key(KEY_RIGHT))
	await get_tree().process_frame
	assert_eq(m.current_tab, m.Tab.PASSIVES, "Right still changes tab")
	assert_false(_footer(m).contains("Zoom"), "no zoom is offered where Left is the tab key")
	m._input(_key(KEY_LEFT))
	assert_eq(m.current_tab, m.Tab.ABILITIES, "Left goes back to Abilities")
	assert_false(m._zoomed, "without zooming")
