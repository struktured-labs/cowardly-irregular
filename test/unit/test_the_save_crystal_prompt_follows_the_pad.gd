extends GutTest

## The save crystal floats "[A] Save · [R] Warp" over itself, derived when the map loaded and again
## only after a save. A pad plugged in, unplugged or rebound in between left it naming the old
## device's buttons. Headless has no pads, so the arm EMITS InputProfileManager's signals and a
## planted sentinel shows the re-derive.

const STALE := "ZZZ_STALE"


func test_the_crystal_prompt_follows_the_pad() -> void:
	var sp := SavePoint.new()
	add_child_autofree(sp)
	await get_tree().process_frame
	var label: Label = sp._indicator
	assert_not_null(label, "CONTROL: the crystal must build its prompt")
	if label == null:
		return
	label.text = STALE
	await get_tree().process_frame
	assert_eq(label.text, STALE, "CONTROL: nothing rewrites the prompt on its own, so a change below is the pad's")

	InputProfileManager.input_device_changed.emit(true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(label.text, sp._indicator_text(), "a pad arrived and the save crystal still names the old device's buttons")

	label.text = STALE
	InputProfileManager.bindings_changed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(label.text, sp._indicator_text(), "a rebind left the save crystal naming the old binding")
