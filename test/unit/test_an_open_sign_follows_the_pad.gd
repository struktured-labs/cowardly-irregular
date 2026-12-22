extends GutTest

## A sign, notebook or plaque (ReadableProp) wrote "[<cancel>] Close" once, when it opened, and the
## panel holds the player for as long as they read. A pad plugged in or a Controls rebind mid-read
## left the footer naming the old button. The footer now re-derives on every pad change while open.

var _saved_cancel: Array = []


func before_each() -> void:
	_saved_cancel = InputMap.action_get_events("ui_cancel").duplicate()


func after_each() -> void:
	InputMap.action_erase_events("ui_cancel")
	for e in _saved_cancel:
		InputMap.action_add_event("ui_cancel", e)


func _open(pages: Array) -> ReadableProp:
	var prop := ReadableProp.new()
	add_child_autofree(prop)
	prop.setup("Notebook", func() -> Array: return pages)
	prop.interact(null)
	return prop


func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


func test_nothing_rewrites_the_footer_without_a_pad_change() -> void:
	var prop := _open(["only page"])
	assert_true(prop.is_open(), "PRECONDITION: the panel opened")
	prop._footer_label.text = "ZZZ_STALE"
	await _settle()
	assert_eq(prop._footer_label.text, "ZZZ_STALE", "CONTROL: a change below is the signal's, not a per-frame redraw")
	prop._close_panel()


func test_the_footer_follows_a_pad_coming_and_going() -> void:
	for fire in [func(): InputProfileManager.input_device_changed.emit(true), func(): InputProfileManager.bindings_changed.emit()]:
		var prop := _open(["one", "two"])
		prop._page = 1
		prop._render_page()
		prop._footer_label.text = "ZZZ_STALE"
		fire.call()
		await _settle()
		assert_true(prop._footer_label.text.ends_with("[%s] Close" % ReadableProp.close_glyph()),
			"the open sign's footer was not re-derived: %s" % prop._footer_label.text)
		assert_true(prop._footer_label.text.begins_with("2 / 2"), "re-deriving the button must keep the page the player is on")
		prop._close_panel()


## The effect, not just the refresh: rebind Cancel's key mid-read and the footer names the new key.
func test_a_rebind_mid_read_names_the_new_button() -> void:
	var prop := _open(["only page"])
	var before: String = prop._footer_label.text
	InputMap.action_erase_events("ui_cancel")
	var k := InputEventKey.new()
	k.physical_keycode = KEY_K
	InputMap.action_add_event("ui_cancel", k)
	for e in _saved_cancel:
		if e is InputEventJoypadButton:
			InputMap.action_add_event("ui_cancel", e)
	var now := ReadableProp.close_glyph()
	assert_false(before.ends_with("[%s] Close" % now), "PRECONDITION: the rebind changed what Close is called (%s)" % now)
	InputProfileManager.bindings_changed.emit()
	await _settle()
	assert_true(prop._footer_label.text.ends_with("[%s] Close" % now),
		"Cancel was rebound mid-read and the footer still names the old button: %s" % prop._footer_label.text)
	prop._close_panel()


func test_a_closed_sign_ignores_a_later_pad_change() -> void:
	var prop := _open(["only page"])
	prop._close_panel()
	await _settle()
	InputProfileManager.bindings_changed.emit()
	await _settle()
	assert_false(prop.is_open(), "a pad change must not reopen or touch a closed panel")
	assert_null(prop._footer_label, "the closed panel's footer reference stays cleared")
