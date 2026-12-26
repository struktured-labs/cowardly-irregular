extends GutTest

## The rule lists had one fixed width, so with a pad in hand the footer's last word stood outside the box (picture of .938).

const AB := "res://src/ui/autobattle/AutobattleGridEditor.gd"
const ABProfiles := preload("res://test/unit/helpers/autobattle_profiles.gd")
const LONG := "A row with far more to say than three hundred and sixty pixels ever held"

var _entry: Dictionary = {}
var _was := false
var _size := 1.0
var _vp: SubViewport = null


func before_each() -> void:
	_entry = ABProfiles.snapshot(AutobattleSystem)
	_was = AutobattleSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true
	_size = GameState.text_size_scale
	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	add_child_autofree(_vp)


func after_each() -> void:
	RealPads.fake_devices = null
	GameState.text_size_scale = _size
	ABProfiles.restore(AutobattleSystem, _entry)
	AutobattleSystem._test_disable_persistence = _was


func _editor() -> Node:
	var ed: Node = load(AB).new()
	ed.size = Vector2(1280, 720)
	_vp.add_child(ed)
	ed.setup("hero", "Hero")
	await get_tree().process_frame
	return ed


func _panel(ed: Node) -> Rect2:
	for c in ed._option_picker.get_children():
		if c.has_meta("option_panel") and not c.is_queued_for_deletion():
			return Rect2(c.position, c.size)
	return Rect2()


## Every line's own drawn width; a row's Label is as wide as the box and would always seem to fit.
func _outside(ed: Node) -> Array:
	var box := _panel(ed)
	var out: Array = []
	var judged := 0
	for l in ed._option_picker.get_children():
		if not (l is Label) or l.is_queued_for_deletion():
			continue
		judged += 1
		var drawn: float = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		if l.position.x < box.position.x or l.position.x + drawn > box.end.x:
			out.append("'%s' ends at %d, box at %d" % [l.text, l.position.x + drawn, box.end.x])
	assert_gt(judged, 2, "CONTROL: a title, rows and a footer were judged")
	return out


func test_every_word_is_inside_at_every_text_size_and_pad() -> void:
	for device in ["", "Xbox Series Controller", "DualSense Wireless Controller", "Nintendo Switch Pro Controller"]:
		RealPads.fake_devices = {} if device == "" else {0: {"name": device, "known": true}}
		for preset in SettingsMenu.TEXT_SIZE_PRESETS:
			GameState.text_size_scale = float(preset)
			var ed := await _editor()
			ed._open_more_actions()
			assert_eq(_outside(ed), [], "%s at %s" % [device, preset])
			var box := _panel(ed)
			assert_true(Rect2(0, 0, 1280, 720).encloses(box), "%s at %s: the box is on the screen" % [device, preset])
			ed.free()


func test_a_long_row_widens_the_box_before_it_is_scrolled_to() -> void:
	var ed := await _editor()
	var options: Array = []
	for i in 40:
		options.append({"id": str(i), "label": LONG if i == 39 else "Short"})
	ed._open_option_picker({"title": "T", "kind": "none", "selected": 0, "options": options})
	var first := _panel(ed)
	var spec: Dictionary = ed._option_picker.get_meta("spec")
	spec["selected"] = 39
	ed._option_picker.set_meta("spec", spec)
	ed._build_option_picker()
	assert_eq(_outside(ed), [], "the long row is whole")
	assert_eq(_panel(ed), first, "and the box did not jump on the way to it")
