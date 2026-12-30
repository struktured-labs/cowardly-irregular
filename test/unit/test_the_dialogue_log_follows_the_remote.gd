extends GutTest

var _tv: bool
var _devices
var _remote: bool


func before_each() -> void:
	_tv = KeyLabel.tv_remote
	_devices = RealPads.fake_devices
	_remote = RealPads.remote_in_hand
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	RealPads.remote_in_hand = false


func after_each() -> void:
	KeyLabel.tv_remote = _tv
	RealPads.fake_devices = _devices
	RealPads.remote_in_hand = _remote


func test_a_tv_reveal_names_only_the_button_in_hand() -> void:
	assert_eq(KeyItemPopup.continue_hint_text(), "Press %s to continue" % CutsceneDialogue.confirm_glyph())
	RealPads.fake_devices = {}
	assert_eq(KeyItemPopup.continue_hint_text(), "Press OK to continue")


func test_switching_to_the_remote_keeps_the_log_open_at_the_same_row() -> void:
	var dlg := CutsceneDialogue.new()
	add_child_autofree(dlg)
	dlg.visible = true
	for i in CutsceneDialogue.BACKLOG_MAX:
		dlg._record_in_backlog("Theron", "Line %d\nSecond row\nThird row" % i)
	dlg.open_backlog()
	for i in 4:
		await get_tree().process_frame
	var scroll := dlg._backlog_scroll
	var hint := dlg._backlog_hint
	var pad_caption := hint.text
	scroll.scroll_vertical = 32
	assert_gt(scroll.scroll_vertical, 0, "control: the log scrolls")
	var before := scroll.scroll_vertical
	RealPads.remote_in_hand = true
	InputProfileManager.input_device_changed.emit(false)
	for i in 3:
		await get_tree().process_frame
	assert_eq(dlg._backlog_scroll, scroll)
	assert_eq(scroll.scroll_vertical, before)
	assert_ne(hint.text, pad_caption)
	assert_string_contains(hint.text, "[Back] Close")
	hint.text = "stale"
	InputProfileManager.bindings_changed.emit()
	for i in 3:
		await get_tree().process_frame
	assert_string_contains(hint.text, "[Back] Close")
	dlg.close_backlog()
	assert_null(dlg._backlog_hint)
