extends GutTest

## Both dialogue boxes re-derived their advance hint ("X / Ⓐ / Click ▶") only when a line finished typing. A line then
## waits on a press for as long as the player likes, so a pad plugged in, pulled or rebound meanwhile left the shown hint
## naming the old controls until the next line. The waiting hint is now re-derived in place.

const LINE := {"speaker": "Theron", "text": "A short line.", "theme": "narrator", "portrait": "narrator"}


func _fire_each_change(hint: Label, expected: Callable, who: String) -> void:
	for fire in [func(): InputProfileManager.input_device_changed.emit(true), func(): InputProfileManager.bindings_changed.emit()]:
		hint.text = "ZZZ_STALE"
		await get_tree().process_frame
		assert_eq(hint.text, "ZZZ_STALE", "CONTROL: with nothing fired the sentinel survives (%s)" % who)
		fire.call()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_true(hint.visible, "the %s hint stays up while the line waits" % who)
		assert_eq(hint.text, expected.call(), "a pad or binding change left the waiting %s line's hint naming the old controls" % who)


func test_a_waiting_cutscene_line_hint_follows_a_pad_or_binding_change() -> void:
	var box := CutsceneDialogue.new()
	add_child_autofree(box)
	box.show_dialogue([LINE.duplicate()], true)
	box._finish_typing()
	var hint: Label = box._advance_hint
	assert_true(hint != null and hint.visible and not box._is_typing, "CONTROL: the line has typed out and waits with its hint up")
	if hint == null:
		return
	await _fire_each_change(hint, func(): return CutsceneDialogue.advance_hint_text() + box._backlog_hint_fragment(), "cutscene")


func test_a_waiting_boss_line_hint_follows_a_pad_or_binding_change() -> void:
	var box := BattleDialogue.new()
	add_child_autofree(box)
	box.show_dialogue([{"speaker": "Rat King", "text": "A short line."}])
	box._finish_typing()
	var hint: Label = box._advance_hint
	assert_true(hint != null and hint.visible and not box._is_typing, "CONTROL: the boss line has typed out and waits with its hint up")
	if hint == null:
		return
	await _fire_each_change(hint, func(): return BattleDialogue.advance_hint_text(), "boss")

