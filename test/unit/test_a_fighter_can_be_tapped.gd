extends GutTest

## Choosing a target took a tap on the row "Goblin", never on the goblin: the sprite's own click area listened only to the
## old popup, which no player sees. On a phone the row is a third of a thumb high and the goblin is not.

var _field: Control  # the battle scene: what the menus and the fighters both stand in
var _root: Win98Menu
var _targets: Win98Menu


func before_each() -> void:
	_field = Control.new()
	_field.size = Vector2(1280, 720)
	add_child_autofree(_field)
	_root = _menu([{"id": "attack_menu", "label": "Attack", "data": null}], Vector2(700, 100), null)
	_targets = _menu([
		{"id": "attack_0", "label": "Slime", "data": {"target_idx": 0, "target_pos": Vector2(300, 200)}},
		{"id": "attack_1", "label": "Goblin", "data": {"target_idx": 1, "target_pos": Vector2(300, 320)}},
		{"id": "attack_2", "label": "No place", "data": {"target_idx": 2}},
	], Vector2(500, 100), _root)
	_root.submenu = _targets
	watch_signals(_root)


func _menu(rows: Array, at: Vector2, parent) -> Win98Menu:
	var m := Win98Menu.new()
	m.battle_mode = true
	m.is_root_menu = parent == null
	m.parent_menu = parent
	_field.add_child(m)
	m.setup("Menu", rows, at, "fighter")
	m._can_accept_input = true
	return m


func _click(at: Vector2) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at
	e.global_position = at
	return e


func test_the_fighter_under_the_finger_is_the_target() -> void:
	_targets._input(_click(Vector2(320, 340)))
	assert_signal_emitted_with_parameters(_root, "item_selected", ["attack_1", {"target_idx": 1, "target_pos": Vector2(300, 320)}])


func test_between_two_the_nearer_one_answers() -> void:
	assert_eq(_targets._row_aimed_at(Vector2(300, 255)), 0, "a little nearer the slime")
	assert_eq(_targets._row_aimed_at(Vector2(300, 265)), 1, "a little nearer the goblin")


func test_nothing_else_picks_a_target() -> void:
	assert_eq(_targets._row_aimed_at(Vector2(60, 650)), -1, "open ground")
	assert_eq(_targets._row_aimed_at(_targets.get_global_rect().get_center()), -1, "the menu itself: its rows answer for themselves")
	_targets.menu_items[0]["data"]["target_pos"] = _root.get_global_rect().get_center()
	assert_eq(_targets._row_aimed_at(_root.get_global_rect().get_center()), -1, "nor a fighter hidden behind the parent menu")
	assert_eq(_root._row_aimed_at(Vector2(300, 200)), -1, "a menu without targets has none")
	assert_signal_not_emitted(_root, "item_selected")
