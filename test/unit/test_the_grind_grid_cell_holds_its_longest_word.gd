extends GutTest

## At 200% the console's rule cells were a fixed 120 px, so "STOP / GRINDING" broke inside "GRINDING" and lost its
## last letters (cowir-adhoc's Text Size sweep, 30227/30238). A cell is now as wide as its longest word needs.
## Arms: no word in any rule cell is wider than its label at any Text Size · at 100% every cell keeps its 120 ·
## CONTROL: a 120 px cell at 200% is reported.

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


## The text label of every built rule cell (conditions and actions), with its cell.
func _cell_labels(ui: Control) -> Array:
	var out: Array = []
	for cell in ui._grid_container.get_children():
		var nm := String(cell.name)
		if not (nm.begins_with("R") and (nm.contains("Cond") or nm.contains("Act")) and not nm.contains("Add")):
			continue
		for ch in cell.get_children():
			if ch is Label and (ch as Label).text != "":
				out.append([cell, ch])
	return out


## Each word that is wider than the label it is drawn in, which the label must break inside.
func _split_words(ui: Control) -> Array:
	var bad: Array = []
	for pair in _cell_labels(ui):
		var l: Label = pair[1]
		var f: Font = l.get_theme_font("font")
		var px: int = l.get_theme_font_size("font_size")
		for word in l.text.replace("\n", " ").split(" ", false):
			var w: float = f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			if w > l.size.x + 0.5:
				bad.append("'%s' is %.0f px in a %.0f px label (%s)" % [word, w, l.size.x, pair[0].name])
	return bad


func test_no_rule_cell_splits_a_word_at_any_text_size() -> void:
	var bad: Array = []
	var judged := 0
	var widths: Array = []
	for s in _presets():
		var ui := await _console(float(s))
		judged += _cell_labels(ui).size()
		widths.append("%s: %.0f" % [s, ui._cell_w()])
		for m in _split_words(ui):
			bad.append("%sx: %s" % [s, m])
		ui.queue_free()
		await wait_frames(1)
	gut.p("rule cell width by Text Size: %s" % [widths])
	assert_eq(judged, 6 * _presets().size(), "FLOOR: three conditions and three actions judged at every size (%d)" % judged)
	assert_eq(bad, [], "a rule cell breaks a word it could have held whole")


func test_at_100_percent_every_cell_keeps_its_width() -> void:
	var ui := await _console(1.0)
	var cells: Array = _cell_labels(ui)
	assert_eq(cells.size(), 6, "FLOOR: six rule cells built")
	for pair in cells:
		assert_eq((pair[0] as Control).custom_minimum_size.x, 120.0, "%s keeps the 120 px it had at 100%%" % pair[0].name)


## CONTROL: the oracle reports a 200% cell held at the old fixed 120.
func test_a_fixed_width_cell_at_200_is_caught() -> void:
	var ui := await _console(2.0)
	assert_eq(_split_words(ui), [], "CONTROL: nothing is split before the mutation")
	for pair in _cell_labels(ui):
		(pair[1] as Label).size.x = 112.0
	assert_false(_split_words(ui).is_empty(), "a 112 px label at 200% must split 'GRINDING' and the oracle must say so")
