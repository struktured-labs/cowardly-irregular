extends GutTest
## A TV remote has OK, Back and a d-pad: Defer had a menu row, Advance had only the W key and a pad shoulder, so a
## remote-only player could never queue a second action. Right now queues the highlighted one, and the captions say so.

const Hints := preload("res://src/ui/TutorialHints.gd")

var _was_remote: bool
var _was_limit: bool
var _was_lr: bool


func before_each() -> void:
	assert_true(Input.get_connected_joypads().is_empty(), "PRECONDITION: no pad")
	_was_remote = KeyLabel.tv_remote
	_was_limit = bool(GameState.advance_commits_at_limit)
	_was_lr = bool(GameState.left_right_confirm)
	GameState.advance_commits_at_limit = false
	GameState.left_right_confirm = false


func after_each() -> void:
	KeyLabel.tv_remote = _was_remote
	GameState.advance_commits_at_limit = _was_limit
	GameState.left_right_confirm = _was_lr


func _menu(battle: bool = true) -> Win98Menu:
	var m := Win98Menu.new()
	m.is_root_menu = true
	m.battle_mode = battle
	m.expand_left = true
	add_child_autofree(m)
	m.setup("Command", [{"id": "attack", "label": "Attack"}, {"id": "guard", "label": "Guard"}], Vector2(10, 10), "fighter")
	m._can_accept_input = true
	m.selected_index = 0
	m.set_max_queue_size(4)
	return m


func _key(m: Win98Menu, key: Key, echo: bool = false) -> void:
	Win98Menu._last_advance_ms = -1000000
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = true
	ev.echo = echo
	m._input(ev)


func test_right_queues_on_a_remote_and_back_takes_it_off() -> void:
	KeyLabel.tv_remote = true
	var m := _menu()
	_key(m, KEY_RIGHT)
	_key(m, KEY_RIGHT)
	assert_eq(m.get_queue_count(), 2, "two Rights queue two actions")
	_key(m, KEY_RIGHT, true)
	assert_eq(m.get_queue_count(), 2, "a held Right does not run the queue up")
	_key(m, KEY_ESCAPE)
	assert_eq(m.get_queue_count(), 1, "the remote's Back takes the last one off")


func test_ok_commits_what_right_queued() -> void:
	KeyLabel.tv_remote = true
	var m := _menu()
	var sent: Array = []
	m.actions_submitted.connect(func(a): sent.append(a.size()))
	_key(m, KEY_RIGHT)
	_key(m, KEY_ENTER)
	assert_eq(sent, [2], "OK adds the highlighted action and ends the turn")


func test_right_does_nothing_new_on_a_keyboard_or_in_a_shop() -> void:
	KeyLabel.tv_remote = false
	var m := _menu()
	_key(m, KEY_RIGHT)
	assert_eq(m.get_queue_count(), 0, "a keyboard has W; its Right arrow stays inert")
	KeyLabel.tv_remote = true
	var shop := _menu(false)
	_key(shop, KEY_RIGHT)
	assert_eq(shop.get_queue_count(), 0, "a shop list has no turn to queue")


## Settings > Left/Right Confirm makes Right go back (left-expanding) or confirm (right-expanding). On a remote Advance wins: Back and OK already do those.
func test_right_advances_even_with_left_right_confirm_on() -> void:
	KeyLabel.tv_remote = true
	GameState.left_right_confirm = true
	for expands_left in [true, false]:
		var m := _menu()
		m.expand_left = expands_left
		var ended: Array = []
		m.actions_submitted.connect(func(a): ended.append(a))
		m.item_selected.connect(func(id, _d): ended.append(id))
		_key(m, KEY_RIGHT)
		_key(m, KEY_RIGHT)
		assert_eq(m.get_queue_count(), 2, "Right queues, it does not go back or confirm (expand_left=%s)" % expands_left)
		assert_eq(ended, [], "and the turn is still open")
	assert_string_contains(Win98Menu.hint_text(), "[Right] Advance", "the hint says what Right does")
	KeyLabel.tv_remote = false
	var kb := _menu()
	_key(kb, KEY_RIGHT)
	assert_eq(kb.get_queue_count(), 0, "CONTROL: on a keyboard the option keeps Right for going back")


func test_right_on_a_row_with_targets_opens_them_and_queues_nothing_yet() -> void:
	KeyLabel.tv_remote = true
	var m := _menu()
	m.menu_items[0] = {"id": "attack_menu", "label": "Attack", "submenu": [
		{"id": "attack_0", "label": "Slime"}, {"id": "attack_1", "label": "Bat", "reject_reason": "Out of reach"}]}
	_key(m, KEY_RIGHT)
	assert_eq(m.get_queue_count(), 0, "a half-chosen action is never queued")
	assert_true(is_instance_valid(m.submenu), "Right opens the target list, like the pad's R")
	if not is_instance_valid(m.submenu):
		return
	var targets: Win98Menu = m.submenu
	targets._can_accept_input = true
	targets.selected_index = 1
	_key(targets, KEY_RIGHT)
	assert_eq(m.get_queue_count(), 0, "a target that cannot be picked is refused")
	targets.selected_index = 0
	_key(targets, KEY_RIGHT)
	assert_eq(m.get_queue_count(), 1, "a chosen target queues exactly one action")
	assert_eq(str(m._queued_actions[0].get("id", "")), "attack_0", "and it is the target, not the row that led to it")


func test_the_hint_bar_offers_only_what_a_remote_has() -> void:
	assert_string_contains(Win98Menu.hint_text(), "Speed", "CONTROL: the keyboard bar offers more")
	KeyLabel.tv_remote = true
	assert_eq(Win98Menu.hint_text(), "[OK] Choose  ·  [Right] Advance  ·  [Back] Undo")


func test_the_queued_line_names_no_key_a_remote_lacks() -> void:
	KeyLabel.tv_remote = true
	var bar := PanelContainer.new()
	bar.name = "InputHintBar"
	var label := Label.new()
	label.name = "HintLabel"
	bar.add_child(label)
	add_child_autofree(bar)
	var m := _menu()
	_key(m, KEY_RIGHT)
	assert_eq(label.text, "OK Add+Commit  ·  Back Undo  ·  queued 1/4")
	for i in 3:
		_key(m, KEY_RIGHT)
	assert_eq(label.text, "OK Commit  ·  Back Undo  ·  queued 4/4 FULL")


func test_the_battle_tips_name_the_remotes_way() -> void:
	var body := str(Hints.HINTS["advance_defer"]["body"])
	var keyboard := Hints.resolve_tokens(body)
	assert_false(keyboard.contains("Press Right"), "CONTROL: a keyboard is told its own key")
	KeyLabel.tv_remote = true
	var remote := Hints.resolve_tokens(body)
	assert_string_contains(remote, "Press Right to Advance")
	assert_string_contains(remote, "Press Defer in the menu to Defer")
	assert_string_contains(Hints.resolve_tokens(str(Hints.HINTS["first_battle"]["body"])), "Navigate menus with the D-pad.")
