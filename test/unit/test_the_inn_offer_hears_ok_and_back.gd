extends GutTest

## Issue #1254: at the inn's rest offer, Back did nothing (the walking player took it as "open the menu") and Confirm
## replayed the innkeeper before charging (her own _input took it first). The offer now holds an input lock, which both obey.
## Real events through the viewport, with the real innkeeper and player in the scene.

const INN := "res://src/maps/interiors/InnInterior.gd"

var _inn: Node2D
var _gold: int
var _menu_asks: int = 0
var _field_toggles := 0


func before_each() -> void:
	_gold = GameState.party_gold
	GameState.party_gold = 500
	InputLockManager.pop_all()
	_menu_asks = 0
	_field_toggles = 0
	_inn = load(INN).new()
	add_child_autofree(_inn)
	await get_tree().process_frame
	_inn.player.menu_requested.connect(func(): _menu_asks += 1)
	# Stand at the innkeeper, so her own talk handler is live exactly as when the offer came up.
	_inn.player.global_position = _inn._keeper_npc.global_position
	_inn._keeper_npc._player_nearby = true


func after_each() -> void:
	GameState.party_gold = _gold
	InputLockManager.pop_all()


func _press(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	get_viewport().push_input(ev)
	await get_tree().process_frame
	await get_tree().process_frame


func test_control_without_an_offer_both_handlers_take_the_buttons() -> void:
	assert_false(_inn._rest_pending)
	await _press("ui_cancel")
	assert_eq(_menu_asks, 1, "CONTROL: with no offer up, Back is the walking player's menu button")
	await _press("ui_accept")
	assert_true(_inn._keeper_npc._is_talking, "CONTROL: with no offer up, OK talks to the innkeeper; else this file cannot see the bug")


func test_back_leaves_the_offer_and_charges_nothing() -> void:
	_inn._on_rest_request()
	assert_true(_inn._rest_pending, "CONTROL: the offer is up")
	assert_true(InputLockManager.has_lock(_inn.REST_LOCK), "the offer holds the lock")
	await _press("ui_cancel")
	assert_false(_inn._rest_pending, "Back must leave the offer")
	assert_eq(_menu_asks, 0, "Back went to the field menu instead of the offer")
	assert_false(InputLockManager.has_lock(_inn.REST_LOCK), "and the lock goes with it")
	await _press("ui_accept")
	assert_eq(GameState.party_gold, 500, "an OK after Back must charge nothing")


# Stand in for the parent GameLoop's locked field-menu branch. An
# InputEventAction("ui_cancel") alone never reaches that branch.
func _input(event: InputEvent) -> void:
	if FieldMenuKey.is_toggle_event(event) and InputLockManager.is_locked():
		_field_toggles += 1
		get_viewport().set_input_as_handled()


func test_remote_escape_reaches_the_offer_before_the_field_toggle() -> void:
	var back := InputEventKey.new()
	back.keycode = KEY_ESCAPE
	back.pressed = true
	assert_true(back.is_action_pressed("ui_cancel"))
	InputLockManager.push_lock("test_field_transition")
	get_viewport().push_input(back)
	InputLockManager.pop_lock("test_field_transition")
	assert_eq(_field_toggles, 1, "CONTROL: the field takes Escape during a lock")
	_inn._on_rest_request()
	get_viewport().push_input(back)
	assert_false(_inn._rest_pending, "the remote's Back closes the offer")
	assert_eq(_field_toggles, 1, "the offer consumed Escape before the field")
	assert_eq(GameState.party_gold, 500)
	assert_false(InputLockManager.has_lock(_inn.REST_LOCK))


func test_ok_rests_without_replaying_the_innkeeper() -> void:
	_inn._on_rest_request()
	await _press("ui_accept")
	assert_false(_inn._keeper_npc._is_talking, "OK on the offer replayed the innkeeper")
	assert_eq(GameState.party_gold, 500 - _inn.REST_COST, "OK on the offer rests and pays")
	assert_false(InputLockManager.has_lock(_inn.REST_LOCK), "the lock is gone once the night starts")


func test_a_long_look_at_the_offer_keeps_the_lock() -> void:
	_inn._on_rest_request()
	InputLockManager._locks[_inn.REST_LOCK] = Time.get_ticks_msec() - InputLockManager.STALE_TIMEOUT_MS + 50
	await get_tree().process_frame
	await get_tree().create_timer(0.1).timeout
	assert_true(InputLockManager.has_lock(_inn.REST_LOCK), "an offer left up past 10 s lost its lock, and the bug came back")


func test_leaving_the_inn_lets_go() -> void:
	_inn._on_rest_request()
	remove_child(_inn)
	assert_false(InputLockManager.has_lock(_inn.REST_LOCK), "an inn left with the offer up kept the field locked")
	add_child(_inn)
