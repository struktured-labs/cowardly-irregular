extends GutTest

## While the EXP tally counted, the victory prompt read "X: finish · X: continue": the same button named twice on one
## line, for two things that happen one after the other. It names the one thing the press does now.

const Overlay := preload("res://src/battle/VictoryOverlay.gd")


func test_the_tally_prompt_names_the_button_once() -> void:
	var text: String = Overlay.tally_prompt("X")
	assert_eq(text.count("X:"), 1, "the confirm button appears once in '%s'" % text)
	assert_false("·" in text, "one action, not a list ('%s')" % text)


func test_the_live_prompt_is_built_from_it() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/VictoryOverlay.gd")
	var i := src.find("func _build_prompt")
	assert_gt(i, -1, "CONTROL: the prompt builder exists")
	var next := src.find("\nfunc ", i + 1)
	var body := src.substr(i) if next < 0 else src.substr(i, next - i)
	assert_true("prompt.text = tally_prompt(_confirm_token())" in body, "the on-screen prompt uses the single-action text")
	assert_false(": finish" in body, "the doubled wording is gone")


## The prompt waits on Confirm for as long as the player likes, so a pad plugged in or pulled, a rebind or
## the Nintendo toggle can land while it is up: it is re-derived in place, keeping which word it shows.
func test_the_waiting_prompt_follows_a_pad_or_binding_change() -> void:
	var o: Control = Overlay.new()
	add_child_autofree(o)
	o._build_prompt()
	var p: Label = o._prompt
	assert_not_null(p, "CONTROL: the prompt is kept to refresh")
	for state in [false, true]:
		if state:
			o.complete_now()
		var want: String = p.text
		assert_true(want.ends_with(": continue") if state else want.ends_with(": skip"), "CONTROL: the prompt shows '%s'" % want)
		for fire in [func(): InputProfileManager.input_device_changed.emit(true), func(): InputProfileManager.bindings_changed.emit()]:
			p.text = "ZZZ_STALE"
			fire.call()
			await get_tree().process_frame
			await get_tree().process_frame
			assert_eq(o._prompt, p, "the prompt was re-derived in place, not rebuilt")
			assert_eq(p.text, want, "a pad or binding change left the victory prompt stale (or changed its word)")

