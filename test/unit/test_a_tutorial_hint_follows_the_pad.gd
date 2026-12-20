extends GutTest

## A tutorial hint stays up until dismissed, but its {confirm}-style tokens were resolved once on show, so a pad plugged in, pulled or rebound meanwhile left it teaching the old device's button.

const KEY := "pad_follow_probe"
const RAW := "Approach a glowing crystal and press {confirm} to save your progress."


func after_each() -> void:
	TutorialHint._shown_hints.erase(KEY)
	TutorialHint._shown_hints.erase("save_crystal")
	GameState.game_constants.erase("tutorial_" + KEY)
	GameState.game_constants.erase("tutorial_save_crystal")


func _fire_each_change(body: Label, raw: String) -> void:
	for fire in [func(): InputProfileManager.input_device_changed.emit(true), func(): InputProfileManager.bindings_changed.emit()]:
		body.text = "ZZZ_STALE"
		await get_tree().process_frame
		assert_eq(body.text, "ZZZ_STALE", "CONTROL: with nothing fired the sentinel survives")
		fire.call()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_eq(body.text, TutorialHints.resolve_tokens(raw), "a pad or binding change left the shown hint naming the old device's button")


func test_a_shown_hint_body_follows_a_pad_or_binding_change() -> void:
	var hint := TutorialHint.new()
	add_child_autofree(hint)
	hint.show_hint(KEY, "Save Crystal", TutorialHints.resolve_tokens(RAW))
	hint.follow_pad(RAW)
	assert_true(hint.visible, "CONTROL: the hint is up")
	assert_ne(TutorialHints.resolve_tokens(RAW), RAW, "CONTROL: the body really has a token to resolve")
	await _fire_each_change(hint._body_label, RAW)


func test_a_presented_hint_is_wired_to_follow_the_pad() -> void:
	GameState.game_constants.erase("tutorial_save_crystal")
	TutorialHint._shown_hints.erase("save_crystal")
	var parent := Node.new()
	add_child_autofree(parent)
	TutorialHints._present(parent, "save_crystal", "save_crystal")
	var hint: TutorialHint = null
	for c in parent.get_children():
		if c is TutorialHint:
			hint = c
	assert_not_null(hint, "CONTROL: presenting the save_crystal hint adds a TutorialHint")
	if hint == null:
		return
	await _fire_each_change(hint._body_label, str(TutorialHints.HINTS["save_crystal"]["body"]))
