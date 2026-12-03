extends GutTest

## At 200% the Dashboard's stats strip wrapped to more rows than its band had, so it ran under the footer (struktured's (b) ruling).
## Above 100%, projections, battle log and stats strip become one-liners stacked on the right and session stats keep full height.
## Arms: nothing reaches the footer at any preset · the one-liners grow and fit on the built node · a shrunk panel is caught · 100% unmoved.

const DASHBOARD := "res://src/ui/autogrind/AutogrindDashboard.gd"
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const FOOTER_TOP := 720.0 - 32.0

var _ag: Dictionary
var _scale_was: float = 1.0


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true
	_scale_was = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _scale_was
	AutogrindState.restore(_ag)


func _presets() -> Array:
	var consts: Dictionary = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map()
	var p: Array = consts.get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must resolve, got %s" % [p])
	return p


func _dashboard_at(scale: float) -> Control:
	GameState.text_size_scale = scale
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var d: Control = load(DASHBOARD).new()
	d.size = Vector2(1280, 720)
	vp.add_child(d)
	await wait_frames(3)
	d.refresh({"battles_won": 9999, "total_exp": 9999999, "total_gold": 9999999, "consecutive_wins": 999}, "")
	for i in 4:
		d.add_battle_result(i % 2 == 0, 99, 99999)
	await wait_frames(2)
	return d


## Every direct child panel of the Dashboard that starts below the top band, except the footer itself.
func _bottom_band(d: Control) -> Array:
	var out: Array = []
	for c in d.get_children():
		if c is Control and not (c as Node).is_queued_for_deletion() and (c as Control).position.y > 300.0 and (c as Control).position.y < FOOTER_TOP - 1.0:
			out.append(c)
	return out


## A one-line label fits when its built rect (content minimum, not the box it was given) lies inside its panel.
func _fits(line: Label) -> bool:
	var panel: Control = line.get_parent() as Control
	var r := Rect2(line.position, Vector2(line.size.x, line.get_minimum_size().y))
	return Rect2(Vector2.ZERO, panel.size).encloses(r)


func test_nothing_in_the_bottom_band_reaches_the_footer_at_any_preset() -> void:
	var bad: Array = []
	var judged := 0
	for scale in _presets():
		var d: Control = await _dashboard_at(float(scale))
		var band: Array = _bottom_band(d)
		judged += band.size()
		for c in band:
			if (c as Control).position.y + (c as Control).size.y > FOOTER_TOP - 4.0 + 0.5:
				bad.append("%sx: %s ends at %.0f, under the footer at %.0f" % [scale, (c as Node).get_class(), (c as Control).position.y + (c as Control).size.y, FOOTER_TOP])
	assert_gt(judged, 8, "FLOOR: %d bottom-band panels judged across the presets" % judged)
	assert_eq(bad, [], "the Dashboard's bottom band ran into the footer: %s" % [bad])


func test_200_percent_collapses_the_three_lesser_panels_to_one_line() -> void:
	var d: Control = await _dashboard_at(2.0)
	assert_true(d.is_compact_bottom(), "at 200% the bottom band must take the one-line layout")
	assert_true(is_instance_valid(d._projection_line), "projections become one line")
	assert_true(is_instance_valid(d._battle_log_line), "the battle log becomes one line")
	assert_string_contains(d._battle_log_line.text, "turns", "the log line shows the last battle")
	assert_string_contains(d._projection_line.text, "Battles/min", "the projections line names its fields")


func test_the_one_liners_grow_and_fit_at_every_preset_above_100() -> void:
	var seen: Array = []
	for scale in _presets():
		if float(scale) <= 1.0:
			continue
		var d: Control = await _dashboard_at(float(scale))
		if not d.is_compact_bottom():
			continue
		for line in [d._projection_line, d._battle_log_line]:
			assert_true(_fits(line), "%sx: '%s' does not fit its one-line panel" % [scale, str((line as Label).text).left(30)])
		seen.append([scale, (d._projection_line as Label).get_theme_font_size("font_size")])
	assert_gt(seen.size(), 0, "FLOOR: at least one preset took the one-line layout")
	for s in seen:
		assert_gt(int(s[1]), 11, "the one-line text must GROW past its authored 11 px at %sx" % s[0])
	for i in range(1, seen.size()):
		assert_gte(int(seen[i][1]), int(seen[i - 1][1]), "a one-liner shrank as Text Size rose: %s" % [seen])


## A clipped line stays inside its panel while fields vanish behind the ellipsis, so the widest values are measured unclipped.
func test_the_widest_projections_are_not_cut_off_at_any_preset() -> void:
	var judged := 0
	for scale in _presets():
		var d: Control = await _dashboard_at(float(scale))
		if not d.is_compact_bottom():
			continue
		var line: Label = d._projection_line
		var built_w: float = line.size.x
		line.text = d._projection_text(d._projection_rows, true)
		line.clip_text = false
		line.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		judged += 1
		assert_lte(line.get_minimum_size().x, built_w + 0.5,"%sx: the widest projections row is cut off: '%s'" % [scale, line.text])
		assert_true(_fits(line), "%sx: the projection rows run past their panel" % scale)
		assert_string_contains(line.text, "Accuracy", "%sx: every field is still in the readout" % scale)
	assert_gt(judged, 0, "FLOOR: at least one preset took the compact layout")


## CONTROL: shrink the panel and leave the text scaled; the fit oracle must say no, or the arm above cannot either.
func test_a_shrunk_one_line_panel_is_caught() -> void:
	var d: Control = await _dashboard_at(2.0)
	var line: Label = d._projection_line
	assert_true(_fits(line), "CONTROL: it fits before the mutation")
	(line.get_parent() as Control).size.y = 20.0
	assert_false(_fits(line), "a 20 px panel cannot hold a 200% line, and the oracle must report it")


func test_100_percent_keeps_the_authored_bottom_band() -> void:
	var d: Control = await _dashboard_at(1.0)
	assert_false(d.is_compact_bottom(), "100% must keep the authored layout")
	assert_false(is_instance_valid(d._projection_line), "no one-line projections at 100%")
	assert_true(d._projection_labels.has("accuracy"), "the full projections panel is built at 100%")
