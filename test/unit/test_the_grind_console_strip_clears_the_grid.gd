extends GutTest

## At 200% the console's hint strip sat in a 268 px column beside the two toggles, wrapped to 9 lines and climbed over
## the rule grid ('Alive / <= 2', '+AND', '=>'), because the space under the panels was reserved for ONE line (adhoc's
## Text Size sweep, main 30060). It now takes a full-width row above the toggles when that is shorter, sized from its
## tallest wording; the header band, a scaled 80 px for one line at 200%, gives the grid that row back (adhoc 30227).
## Arms: the strip text grows · it clears both panels, both toggles and the screen at every size and wording · the
## header band holds its own text and no more · the old side column at 200% is caught.

const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const UI := "res://src/ui/autogrind/AutogrindUI.gd"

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
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must resolve, got %s" % [p])
	return p


## The sweep's screen: one member and three rules shaped like the shipped defaults, so a second row sits where the strip climbed.
func _console(scale: float) -> Control:
	GameState.text_size_scale = scale
	assert_true(AutogrindSystem.set_autogrind_rules([
		{"enabled": true, "conditions": [{"type": "party_hp_avg", "op": "<", "value": 30}], "actions": [{"type": "heal_party"}]},
		{"enabled": true, "conditions": [{"type": "alive_count", "op": "<=", "value": 2}], "actions": [{"type": "stop_grinding"}]},
		{"enabled": true, "conditions": [{"type": "always"}], "actions": [{"type": "heal_party"}]},
	]), "FLOOR: the fixture's rules must be accepted, or this judges the default grid")
	var c := Combatant.new()
	autofree(c)
	c.initialize({"name": "Bram", "max_hp": 66, "max_mp": 20})
	var party: Array[Combatant] = [c]
	var ui: Control = load(UI).new()
	ui.size = Vector2(1280, 720)
	add_child_autofree(ui)
	ui.setup(party, "Harmonia Fields")
	await wait_frames(3)
	return ui


func _strip_rect(ui: Control) -> Rect2:
	var f: Label = ui._footer_label
	return Rect2(f.position, Vector2(f.size.x, float(f.get_line_count() * f.get_line_height())))


func _rect_of(ui: Control, node_name: String) -> Rect2:
	var n := ui.find_child(node_name, false, false) as Control
	return Rect2(n.position, n.size) if n != null else Rect2()


## Everything the strip must not touch, by name.
func _misfits(ui: Control) -> Array:
	var bad: Array = []
	var strip := _strip_rect(ui)
	var screen_h: float = ui.get_viewport().get_visible_rect().size.y
	for nm in ["RulesPanel", "StatusPanel", "LudicrousToggle", "PermadeathToggle"]:
		var r := _rect_of(ui, nm)
		if r.size == Vector2.ZERO:
			bad.append("%s was not built" % nm)
		elif strip.intersects(r):
			bad.append("the strip %s crosses %s %s" % [strip, nm, r])
	if strip.end.y > screen_h + 0.5:
		bad.append("the strip ends at %.0f, past the screen's %.0f" % [strip.end.y, screen_h])
	return bad


func _at(ui: Control, row: int, col: int) -> void:
	ui.cursor_row = row
	ui.cursor_col = col
	ui._update_cursor()


func test_the_strip_text_grows_at_every_text_size() -> void:
	var sizes: Array = []
	for s in _presets():
		var ui := await _console(float(s))
		assert_not_null(ui._footer_label, "FLOOR: the strip is built at %s" % s)
		sizes.append(ui._footer_label.get_theme_font_size("font_size"))
		ui.queue_free()
		await wait_frames(1)
	for i in range(1, sizes.size()):
		assert_gt(int(sizes[i]), int(sizes[i - 1]), "the strip text must grow at each Text Size step: %s" % [sizes])


func test_the_strip_clears_the_grid_at_every_text_size_and_wording() -> void:
	var bad: Array = []
	var judged := 0
	var grid_h: Array = []
	for s in _presets():
		var ui := await _console(float(s))
		var grid := ui.find_child("Grid", true, false) as Control
		grid_h.append("%s: %.0f" % [s, grid.size.y if grid != null else -1.0])
		for spot in [[0, 0], [0, 2], [ui.rules.size(), 0], [1, 0]]:
			_at(ui, int(spot[0]), int(spot[1]))
			judged += 1
			for m in _misfits(ui):
				bad.append("%sx at %s (%s): %s" % [s, spot, ui._footer_label.text.left(24), m])
		ui.queue_free()
		await wait_frames(1)
	gut.p("rules grid height by Text Size: %s" % [grid_h])
	assert_gt(judged, 15, "FLOOR: %d strip placements judged across the presets" % judged)
	assert_eq(bad, [], "the console's hint strip runs into the screen it explains")


func _header_labels(ui: Control) -> Array:
	var out: Array = []
	for n in ui.get_children():
		if n is Label and ((n as Label).text.begins_with("AUTOGRIND RULES") or (n as Label).text.begins_with("Eff:") or (n as Label).text.begins_with("Corr:") or (n as Label).text.begins_with("Battles:")):
			out.append(n)
	return out


## Every header line inside the band, and the band no taller than its tallest line plus 8 px a side (or the 40 px it was at 100%).
func _header_misfits(ui: Control) -> Array:
	var bad: Array = []
	var band := _rect_of(ui, "Header")
	var tallest := 0.0
	for l in _header_labels(ui):
		var r := Rect2((l as Label).position, (l as Label).get_minimum_size())
		tallest = maxf(tallest, r.size.y)
		if not band.encloses(r):
			bad.append("'%s' %s leaves the header %s" % [l.text, r, band])
	if band.size.y > maxf(40.0, tallest + 16.0) + 0.5:
		bad.append("the header is %.0f px for a %.0f px line" % [band.size.y, tallest])
	return bad


func test_the_header_band_holds_its_line_and_no_more() -> void:
	var bad: Array = []
	var judged := 0
	for s in _presets():
		var ui := await _console(float(s))
		judged += _header_labels(ui).size()
		for m in _header_misfits(ui):
			bad.append("%sx: %s" % [s, m])
		ui.queue_free()
		await wait_frames(1)
	assert_eq(judged, 4 * _presets().size(), "FLOOR: the title and three stats were found at every size (%d)" % judged)
	assert_eq(bad, [], "the console's header band does not fit its one line")


## CONTROL: put the strip back in the side column at 200% with the one-line reserve; the oracle above must say no.
func test_the_old_side_column_is_caught() -> void:
	var ui := await _console(2.0)
	assert_eq(_misfits(ui), [], "CONTROL: it fits before the mutation")
	var vp: Vector2 = ui.get_viewport().get_visible_rect().size
	var tog: Control = ui.find_child("LudicrousToggle", false, false)
	ui._footer_label.size = Vector2(vp.x - 16.0 - (vp.x - tog.position.x), 0.0)
	ui._footer_bottom = vp.y
	ui._anchor_footer()
	assert_false(_misfits(ui).is_empty(), "a side-column strip at 200%% wraps over the grid, and the oracle must report it (%s)" % [_strip_rect(ui)])
	assert_eq(_header_misfits(ui), [], "CONTROL: the header fits before its mutation")
	var band := ui.find_child("Header", false, false) as Control
	band.size.y = 80.0
	assert_false(_header_misfits(ui).is_empty(), "a scaled 80 px band for one line at 200% must be reported")
