extends GutTest

## The end-of-grind Summary derived its "Press X or Z to continue" prompt ONCE, at build time. A player
## who finished the grind on keyboard and picked up a pad to dismiss it was told to press keys. Same
## defect as the Dashboard footer (test_the_grind_dashboard_footer_follows_the_pad); fixed the same way.

const SUMMARY := preload("res://src/ui/autogrind/AutogrindSummary.gd")
const XBOX := "Xbox Wireless Controller"
const PLAYSTATION := "DualSense Wireless Controller"
const STATS := {"battles_won": 8, "total_exp": 400, "total_gold": 300, "elapsed_seconds": 120.0}

var _saved_profile: String = ""


## Hermetic about the profile: these arms read button names from the live InputMap.
func before_all() -> void:
	_saved_profile = InputProfileManager.active_profile
	InputProfileManager.apply_profile("Standard")


func after_all() -> void:
	if _saved_profile != "":
		InputProfileManager.apply_profile(_saved_profile)


func _built_summary() -> Control:
	var s: Control = SUMMARY.new()
	add_child_autofree(s)
	s.setup(STATS, "HP threshold reached (20%)")
	await wait_frames(3)
	return s


## Returns false (and reds) when the Summary kept no prompt label, so later arms stop rather than abort.
func _has_prompt(s: Control) -> bool:
	var lbl = s.get("_dismiss_label")
	assert_true(lbl is Label and is_instance_valid(lbl), "the Summary keeps its dismiss prompt label")
	return lbl is Label and is_instance_valid(lbl)


func test_a_pad_changes_what_the_prompt_should_say() -> void:
	# CONTROL: without this, every later arm could pass with a pad and no pad reading the same.
	assert_ne(SUMMARY.dismiss_text(XBOX), SUMMARY.dismiss_text(), "an Xbox pad names different buttons than the keyboard")
	assert_ne(SUMMARY.dismiss_text(PLAYSTATION), SUMMARY.dismiss_text(XBOX), "PlayStation and Xbox name different buttons")


func test_the_prompt_re_derives_for_a_pad_plugged_in_on_the_summary() -> void:
	var s: Control = await _built_summary()
	if not _has_prompt(s):
		return
	var lbl: Label = s.get("_dismiss_label")
	assert_eq(lbl.text, SUMMARY.dismiss_text(), "built with no pad, the prompt names the keys")
	s.call("_refresh_input_hints", XBOX)
	assert_eq(lbl.text, SUMMARY.dismiss_text(XBOX), "an Xbox pad arriving re-derives the prompt")
	s.call("_refresh_input_hints", PLAYSTATION)
	assert_eq(lbl.text, SUMMARY.dismiss_text(PLAYSTATION), "and a PlayStation pad re-derives it again")
	assert_same(s.get("_dismiss_label"), lbl, "re-derived in place, not rebuilt")


func test_the_summary_listens_for_a_pad_arriving() -> void:
	var s: Control = await _built_summary()
	if not _has_prompt(s):
		return
	assert_true(Input.joy_connection_changed.is_connected(Callable(s, "_on_joy_connection_changed")),
		"the Summary is connected to Input.joy_connection_changed")
	var lbl: Label = s.get("_dismiss_label")
	lbl.text = "stale"
	s.call("_on_joy_connection_changed", 0, false)
	assert_eq(lbl.text, SUMMARY.dismiss_text(), "the handler re-derives the prompt")
