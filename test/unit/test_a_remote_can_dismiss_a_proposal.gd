extends GutTest

## A TV remote has a D-pad, OK and Back. The rebalance review dismissed only on a pad's north face or the S key, so a remote could apply but never refuse.

const RD := preload("res://src/llm/RebalanceDaemon.gd")
var _was_tv: bool
var _was_daemon
var _daemon
var _panel


func before_each() -> void:
	_was_tv = KeyLabel.tv_remote
	_was_daemon = GameState.rebalance_daemon
	RealPads.fake_devices = {}
	_daemon = RD.new()
	GameState.rebalance_daemon = _daemon
	for why in ["first", "second", "third"]:
		_daemon.pending.append({"status": "needs_review", "verdict": "nudge_easier", "confidence": 0.9, "trigger": "party_wipe", "reason": why, "deltas": []})


func after_each() -> void:
	KeyLabel.tv_remote = _was_tv
	RealPads.fake_devices = null
	GameState.rebalance_daemon = _was_daemon


func _open(tv: bool) -> void:
	KeyLabel.tv_remote = tv
	_panel = load("res://src/ui/RebalanceReviewPanel.gd").new()
	add_child_autofree(_panel)


func _key(code: Key, echo: bool = false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	ev.echo = echo
	_panel._input(ev)


func _waiting() -> Array:
	return _daemon.pending.map(func(p): return p["reason"])


func test_left_dismisses_the_one_on_screen() -> void:
	_open(true)
	_key(KEY_DOWN)
	assert_eq(_panel._selected_idx, 1, "CONTROL: Down still moves")
	_key(KEY_LEFT)
	assert_eq(_waiting(), ["first", "third"], "only the one being read goes")
	assert_eq(_daemon.applied.size(), 1)
	assert_eq(str(_daemon.applied[-1].get("status", "")), "dismissed", "refused, not applied")


func test_a_held_left_dismisses_once() -> void:
	_open(true)
	_key(KEY_LEFT)
	_key(KEY_LEFT, true)
	_key(KEY_LEFT, true)
	assert_eq(_waiting(), ["second", "third"])


func test_right_still_cycles_on_a_remote() -> void:
	_open(true)
	_key(KEY_RIGHT)
	assert_eq(_panel._selected_idx, 1)
	assert_eq(_waiting().size(), 3, "Right refuses nothing")


func test_a_keyboard_and_a_pad_on_the_tv_keep_left_as_a_step() -> void:
	_open(false)
	_key(KEY_LEFT)
	assert_eq(_panel._selected_idx, 2, "a keyboard: Left wraps to the last")
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	_open(true)
	_key(KEY_LEFT)
	assert_eq(_panel._selected_idx, 2, "a pad on the TV")
	assert_eq(_waiting().size(), 3, "neither refused anything")


func test_the_footer_names_only_what_a_remote_has() -> void:
	_open(true)
	assert_eq(_panel._legend_text(), "↑/↓ Cycle    OK Apply    ← Dismiss    Back Close")
	_open(false)
	assert_string_contains(_panel._legend_text(), "S Dismiss")
