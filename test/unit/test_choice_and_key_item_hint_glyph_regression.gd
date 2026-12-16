extends GutTest

## The choice menu's hint row ("[A/Enter/Click] Confirm    [B/Esc/RClick] Cancel") and the
## key-item popup's "Press A / Z to continue" were the last two literal button caps on the
## cutscene lane's surfaces — the class tasks 1-2 fixed on the skip prompt and the dialogue
## advance hint. A frozen letter names Confirm on one pad family only, so on the others both
## named a button that does the other thing. Both now resolve the physical cap through
## InputProfileManager each time they are shown.

const XBOX := "Xbox Wireless Controller"
const NINTENDO := "8BitDo SN30 Pro"


## Literal expectations per convention — never derived from the functions under test.
func _confirm_caps() -> Dictionary:
	if InputProfileManager.nintendo_mode:
		return {XBOX: "Ⓑ", NINTENDO: "Ⓐ"}
	return {XBOX: "Ⓐ", NINTENDO: "Ⓑ"}


func _cancel_caps() -> Dictionary:
	if InputProfileManager.nintendo_mode:
		return {XBOX: "Ⓐ", NINTENDO: "Ⓑ"}
	return {XBOX: "Ⓑ", NINTENDO: "Ⓐ"}


func test_choice_menu_hint_names_the_physical_caps_per_pad_family() -> void:
	var ok := _confirm_caps()
	var no := _cancel_caps()
	for pad in [XBOX, NINTENDO]:
		assert_eq(DialogueChoiceMenu.hint_text(true, pad),
			"[%s/Enter/Click] Confirm    [%s/Esc/RClick] Cancel    (↑↓/D-pad)" % [ok[pad], no[pad]], pad)
		assert_eq(DialogueChoiceMenu.hint_text(false, pad),
			"[%s/Enter/Click] Confirm    (↑↓/D-pad)" % ok[pad], "%s, story choice" % pad)
	assert_ne(ok[XBOX], ok[NINTENDO], "control: the two families print different confirm caps")


func test_key_item_hint_names_the_physical_cap_per_pad_family() -> void:
	var ok := _confirm_caps()
	assert_eq(KeyItemPopup.continue_hint_text(XBOX), "Press %s / X to continue" % ok[XBOX])
	assert_eq(KeyItemPopup.continue_hint_text(NINTENDO), "Press %s / X to continue" % ok[NINTENDO])


func test_choice_menu_builds_its_hint_from_the_helper() -> void:
	var menu := DialogueChoiceMenu.new()
	add_child_autofree(menu)
	var runner := func() -> void:
		await menu.present(["Tell me more.", "Farewell."])
	runner.call()
	await get_tree().process_frame
	assert_not_null(menu._hint_label, "control: present() builds the hint row")
	if menu._hint_label:
		assert_eq(menu._hint_label.text, DialogueChoiceMenu.hint_text(true),
			"_build_ui must build the hint from hint_text, not a literal")
	menu.dismiss()
	await get_tree().process_frame
	await get_tree().process_frame


func test_key_item_popup_builds_its_hint_from_the_helper() -> void:
	var host := Node.new()
	add_child_autofree(host)
	var popup := KeyItemPopup.show_item(host, {"name": "Crimson Shard", "description": "A shard of the Elder Flame."})
	assert_not_null(popup._hint, "control: _present builds the hint label")
	if popup._hint:
		assert_eq(popup._hint.text, KeyItemPopup.continue_hint_text(),
			"_present must build the hint from continue_hint_text, not a literal")


func test_no_literal_cap_survives_in_either_surface() -> void:
	var menu_src := FileAccess.get_file_as_string("res://src/llm/DialogueChoiceMenu.gd")
	var popup_src := FileAccess.get_file_as_string("res://src/ui/KeyItemPopup.gd")
	assert_false(menu_src.is_empty() or popup_src.is_empty(), "control: both sources readable")
	assert_eq(menu_src.find("\"[A/"), -1, "DialogueChoiceMenu: literal '[A/' hint came back")
	assert_eq(menu_src.find("[B/Esc"), -1, "DialogueChoiceMenu: literal '[B/Esc' hint came back")
	assert_eq(popup_src.find("\"Press A /"), -1, "KeyItemPopup: literal 'Press A /' hint came back")


## ⛔ THE SAME NO-PAD HOLE, IN THE SIBLING SURFACE. `continue_hint_text()` took the xbox table for
## an empty device name, so every key-item reveal told a keyboard-only player "Press Ⓑ / Z to
## continue". `DialogueChoiceMenu.pad_token` one file over has carried the guard since it was
## written; the popup beside it never got it. Measured 2026-09-19.
func test_the_popup_names_no_cap_when_no_pad_is_attached() -> void:
	if not Input.get_connected_joypads().is_empty():
		pass_test("a pad is attached here, so the no-pad case is unreachable — not evidence either way")
		return
	assert_eq(KeyItemPopup.continue_hint_text(), "Press X to continue",
		"with no pad the popup must name the KEY alone; a family glyph is hardware the player does not have")
	assert_eq(KeyItemPopup.continue_hint_text(XBOX), "Press %s / X to continue" % _confirm_caps()[XBOX],
		"control: the POPUP still gets its cap for an explicitly NAMED device, so the guard is keyed to pad ABSENCE and not to the argument being omitted")
	assert_eq(DialogueChoiceMenu.hint_text(true), "[Enter/Click] Confirm    [Esc/RClick] Cancel    (↑↓/D-pad)",
		"control: the choice menu beside it already drops its cap with no pad — this is the shape the popup now matches")


## A pad plugged in while a choice is open: the open menu re-derives its hint and keeps the highlighted row, with one panel and one backdrop.
func test_an_open_choice_menu_rebuilds_its_hint_on_a_pad_change() -> void:
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var menu := DialogueChoiceMenu.new()
	layer.add_child(menu)
	menu.present(["Ask about the mill.", "Ask about the river.", "Farewell."])
	await get_tree().process_frame
	menu._selection = 1
	menu._highlight()
	var old_panel: Control = menu._panel
	menu._hint_label.text = "STALE"
	assert_eq(menu._hint_label.text, "STALE", "CONTROL: the sentinel is on the open hint")
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_ne(menu._panel, old_panel, "a pad change left the open menu's panel as it was")
	assert_eq(menu._hint_label.text, DialogueChoiceMenu.hint_text(menu.cancellable), "a pad change left the open choice hint naming the old buttons")
	assert_eq(menu._selection, 1, "a pad change moved the highlighted choice")
	var panels := 0
	var dims := 0
	for c in menu.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is ColorRect:
			dims += 1
		elif c is Control:
			panels += 1
	assert_eq([panels, dims], [1, 1], "a rebuild must leave one panel and one backdrop, not stack them")
	menu.dismiss()
	await get_tree().process_frame


## A cutscene or an LLM conversation places the menu below its prompt ONCE, at open, and makes a story choice uncancellable: a pad change keeps both.
func test_a_placed_story_choice_keeps_its_place_and_its_lock_across_a_pad_change() -> void:
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var menu := DialogueChoiceMenu.new()
	menu.cancellable = false
	layer.add_child(menu)
	menu.present(["Trust the Arbiter.", "Refuse."])
	await get_tree().process_frame
	var default_top: float = menu._panel.position.y
	menu._panel.position.y = default_top + 137.0
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_eq(menu._panel.position.y, default_top + 137.0, "a pad change put a placed choice menu back over its prompt")
	assert_false(menu.cancellable, "a pad change made a story choice cancellable")
	assert_false(menu._hint_label.text.contains("Cancel"), "a pad change offered Cancel on a story choice")
	assert_eq(menu._hint_label.text, DialogueChoiceMenu.hint_text(false), "the rebuilt hint is the uncancellable one")
	menu.dismiss()
	await get_tree().process_frame


## A carried top that no longer fits (the new hint wraps to a longer panel) is lifted until the panel's bottom is on screen, and no further.
func test_a_carried_top_that_no_longer_fits_is_lifted_onto_the_screen() -> void:
	var layer := CanvasLayer.new()
	add_child_autofree(layer)
	var menu := DialogueChoiceMenu.new()
	layer.add_child(menu)
	menu.present(["Ask about the mill.", "Farewell."])
	await get_tree().process_frame
	var vp_h: float = menu.get_viewport_rect().size.y
	var h: float = menu._panel.size.y
	assert_gt(h, 0.0, "CONTROL: the panel has a height")
	menu._panel.position.y = vp_h - h + 40.0
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_almost_eq(menu._panel.position.y + menu._panel.size.y, vp_h, 0.5, "a rebuilt panel taller than its carried top allows must end at the screen's bottom edge")
	menu.dismiss()
	await get_tree().process_frame


## The reveal waits on a press for as long as the player likes, so a pad plugged in or pulled, a rebind
## or the Nintendo toggle can land while it is up: the hint is re-derived in place.
func test_an_open_key_item_hint_follows_a_pad_or_binding_change() -> void:
	var host := Node.new()
	add_child_autofree(host)
	var popup := KeyItemPopup.show_item(host, {"name": "Crimson Shard", "description": "A shard of the Elder Flame."})
	var hint: Label = popup._hint
	assert_not_null(hint, "CONTROL: the reveal keeps its hint to refresh")
	for fire in [func(): InputProfileManager.input_device_changed.emit(true), func(): InputProfileManager.bindings_changed.emit()]:
		hint.text = "ZZZ_STALE"
		await get_tree().process_frame
		assert_eq(hint.text, "ZZZ_STALE", "CONTROL: with nothing fired the sentinel survives")
		fire.call()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_true(is_instance_valid(popup) and not popup.is_queued_for_deletion() and not popup._dismissing,
			"a pad change must not free or dismiss the reveal: a grant_item cutscene waits on it and would end the reveal unpressed")
		assert_eq(popup._hint, hint, "the hint was re-derived in place, not rebuilt")
		assert_eq(hint.text, KeyItemPopup.continue_hint_text(), "a pad or binding change left the key-item hint naming the old button")

