extends GutTest

## The grind Dashboard derived its footer and paused hint ONCE, at build time. Open it with no pad and
## the footer reads "P: Pause"; plug a pad in mid-grind and it kept saying P while the player held a
## controller. The console (AutogrindUI) already re-derives on Input.joy_connection_changed; the
## Dashboard never did, and a full rebuild would drop its battle log, so it now re-derives in place.

const DASHBOARD := preload("res://src/ui/autogrind/AutogrindDashboard.gd")
const XBOX := "Xbox Wireless Controller"
const PLAYSTATION := "DualSense Wireless Controller"

var _saved_profile: String = ""


## Hermetic about the profile: these arms read button names from the live InputMap.
func before_all() -> void:
	_saved_profile = InputProfileManager.active_profile
	InputProfileManager.apply_profile("Standard")


func after_all() -> void:
	if _saved_profile != "":
		InputProfileManager.apply_profile(_saved_profile)


func _dashboard() -> Control:
	var d: Control = DASHBOARD.new()
	add_child_autofree(d)
	return d


func _footer_texts(d: Control) -> Array:
	var out: Array = []
	for lbl in d.get("_footer_labels"):
		out.append(lbl.text)
	return out


## Returns false (and reds) when the Dashboard keeps no footer labels, so later arms stop rather than abort.
func _has_footer(d: Control) -> bool:
	assert_true("_footer_labels" in d, "PRECONDITION: the Dashboard must keep its footer labels")
	if not "_footer_labels" in d:
		return false
	assert_eq(d.get("_footer_labels").size(), 4, "PRECONDITION: the footer has four rows")
	return d.get("_footer_labels").size() == 4


func test_a_pad_changes_what_the_footer_should_say() -> void:
	## CONTROL: without this the arms below could pass on a helper that ignores the pad.
	var keys: Array = DASHBOARD.footer_rows()
	var xbox: Array = DASHBOARD.footer_rows(XBOX)
	assert_eq(keys.size(), 4, "CONTROL: four footer rows")
	for i in range(4):
		assert_ne(xbox[i], keys[i], "CONTROL: row %d must read differently with an Xbox pad than with none" % i)


func test_the_footer_re_derives_for_a_pad_plugged_in_mid_grind() -> void:
	var d := _dashboard()
	await wait_frames(2)
	if not _has_footer(d):
		return
	var before: Array = d.get("_footer_labels").duplicate()
	assert_eq(_footer_texts(d), d.footer_rows(), "CONTROL: built with no pad, the footer names the keys")
	d.call("_refresh_input_hints", XBOX)
	assert_eq(_footer_texts(d), d.footer_rows(XBOX), "with an Xbox pad the footer must name the Xbox buttons")
	assert_string_contains(_footer_texts(d)[0], "Back", "pause is Back on Xbox")
	d.call("_refresh_input_hints", PLAYSTATION)
	assert_string_contains(_footer_texts(d)[0], "Share", "and Share on PlayStation, so it follows the pad in hand")
	for i in range(4):
		assert_same(d.get("_footer_labels")[i], before[i], "re-derived in place: a rebuild would drop the battle log")


func test_the_dashboard_listens_for_a_pad_arriving() -> void:
	var d := _dashboard()
	await wait_frames(2)
	if not _has_footer(d):
		return
	assert_true(d.has_method("_on_joy_connection_changed"), "PRECONDITION: the Dashboard has a pad-change handler")
	if not d.has_method("_on_joy_connection_changed"):
		return
	assert_true(Input.joy_connection_changed.is_connected(Callable(d, "_on_joy_connection_changed")),
		"the Dashboard must hear a pad connect or disconnect")
	for lbl in d.get("_footer_labels"):
		lbl.text = "stale"
	d.call("_on_joy_connection_changed", 0, false)
	assert_eq(_footer_texts(d), d.footer_rows(), "the handler must re-derive the footer, not just be connected")


func test_the_paused_hint_follows_the_pad_too() -> void:
	var d := _dashboard()
	await wait_frames(2)
	if not _has_footer(d):
		return
	d.set_paused(true)
	d.call("_refresh_input_hints", XBOX)
	assert_eq(d._paused_label.text, d.paused_text(XBOX), "a paused grind names the pad's pause button")
	assert_string_contains(d._paused_label.text, "Back", "which is Back on Xbox")
	d.set_paused(false)
	d.call("_refresh_input_hints", XBOX)
	assert_eq(d._paused_label.text, "", "CONTROL: a running grind's paused hint stays empty")
