extends GutTest

## The New Game screen's instruction bar names six routes ("[↑↓] Option  [←→] Change  [X] Next Char  [Z] Back
## [Enter] Confirm  [Tab] Skip"). In the pixel face that one line is 720 px wide at 100%, and the panel is 620: the
## last two routes drew 120 px past the panel's right edge, on the second screen a new player sees (adhoc's text-fit
## sweep on a69d53bca, 100% and 200%). Now the bar packs whole routes onto as many lines as the panel holds, its last
## line keeps the old bar's place, and the panel is one line taller to make the room.

const CreationScript = preload("res://src/ui/CharacterCreationScreen.gd")
## 200% is NOT judged here: there the panel's scale and the 3x face both grow the bar, it would need three lines, and
## PANEL_HEIGHT holds one extra. It stays one line, as on main (test_at_200_the_bar_is_left_as_it_was).
const PRESETS: Array = [0.8, 1.0, 1.25, 1.5]
const LABELS: Array = ["80%", "100%", "125%", "150%"]

var _orig_scale: float = 1.0


func before_each() -> void:
	_orig_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _orig_scale


func _build_at(scale: float) -> Control:
	GameState.text_size_scale = scale
	var cc = CreationScript.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(cc)
	await wait_frames(3)
	return cc


func _bar(cc: Control) -> Label:
	for c in (cc._panel as Control).get_children():
		if c is Label and (c as Label).text.find("Option") != -1:
			return c
	return null


func _line_w(l: Label, line: String) -> float:
	return l.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


func test_control_the_one_line_bar_is_wider_than_the_panel() -> void:
	## The premise: if the six routes fitted on one line at 100%, there would be nothing to wrap.
	var cc: Control = await _build_at(1.0)
	var bar := _bar(cc)
	assert_not_null(bar, "CONTROL: the instruction bar exists")
	var whole: String = bar.text.replace("\n", "  ")
	assert_gt(_line_w(bar, whole), float(CreationScript.PANEL_WIDTH - 40),
		"CONTROL: at 100%% the six routes on one line are wider (%.0f) than the panel's text room" % _line_w(bar, whole))
	assert_gt(bar.text.count("\n"), 0, "so at 100% the bar wraps")


func test_every_line_of_the_bar_ends_inside_the_panel_at_every_size() -> void:
	for i in PRESETS.size():
		var cc: Control = await _build_at(PRESETS[i])
		var bar := _bar(cc)
		assert_not_null(bar, "CONTROL: the instruction bar exists at %s" % LABELS[i])
		var routes := 0
		for line in bar.text.split("\n"):
			routes += line.split("  ", false).size()
			assert_lte(bar.position.x + _line_w(bar, line), float(CreationScript.PANEL_WIDTH) - 2.0,
				"Text Size %s: '%s' ends at %.0f of a %d-wide panel" % [
					LABELS[i], line, bar.position.x + _line_w(bar, line), CreationScript.PANEL_WIDTH])
		assert_eq(routes, 6, "Text Size %s: all six routes are still named, none split or dropped" % LABELS[i])


func test_the_bar_sits_between_the_last_option_and_the_buttons() -> void:
	for i in PRESETS.size():
		var cc: Control = await _build_at(PRESETS[i])
		var bar := _bar(cc)
		var box: Control = cc._options_container
		var lowest := -9999.0
		for c in box.get_children():
			if c is Control:
				lowest = maxf(lowest, box.position.y + (c as Control).position.y + (c as Control).size.y)
		assert_gt(lowest, -9998.0, "CONTROL: option rows exist at %s" % LABELS[i])
		assert_lte(lowest, bar.position.y,
			"Text Size %s: the last option ends at %.0f and the bar starts at %.0f" % [LABELS[i], lowest, bar.position.y])
		var button: Label = cc._confirm_button
		## Ink, not boxes: the pixel face inks rows 4..22 of its line, so the bar's last descender ends 2/24 of a line
		## above its box and the button's capitals start 4/24 below its own.
		var lh: float = bar.get_minimum_size().y / float(bar.text.count("\n") + 1)
		var bar_ink_bottom: float = bar.position.y + bar.get_minimum_size().y - lh * 2.0 / 24.0
		var button_ink_top: float = button.position.y + button.get_minimum_size().y * 4.0 / 24.0
		assert_lte(bar_ink_bottom, button_ink_top,
			"Text Size %s: the bar's letters end at %.0f and START ADVENTURE's begin at %.0f" % [LABELS[i], bar_ink_bottom, button_ink_top])


func test_at_200_the_bar_is_left_as_it_was() -> void:
	## The known-open case, pinned so it cannot change silently: one line, all six routes, starting where it did.
	var cc: Control = await _build_at(2.0)
	var bar := _bar(cc)
	assert_not_null(bar, "CONTROL: the instruction bar exists at 200%")
	assert_eq(bar.text.count("\n"), 0, "at 200% the bar stays one line (three would land on the Job rows)")
	assert_eq(bar.position.y, float(CreationScript.PANEL_HEIGHT - 60), "and keeps the one-line bar's place")
