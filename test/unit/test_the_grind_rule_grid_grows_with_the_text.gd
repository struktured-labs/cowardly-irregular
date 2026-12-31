extends GutTest

## The autogrind rule grid drew its condition and action cells at a literal 11 px in fixed 120x44 cells, so Text Size never
## reached the screen where a player writes grind rules (controller census 22697, routed by main 22699). It now follows the
## autobattle twin's design (test_the_rule_grid_grows_with_the_text): fonts through TextScale, the width fixed, the HEIGHT
## derived by measuring every real cell through the same break rule the labels draw with. Fixed-box glyphs (AND, OR, +AND,
## [+R], [++], the row toggle) take the setting until it would leave their box. Arms: grows · fits · never spills · floor.

const GE := "res://src/ui/autogrind/AutogrindGridEditor.gd"
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")

## Real formatters: a two-line cast, a member status, and ONE unbreakable token, without which WORD and WORD_SMART wrap alike.
const RULES: Array = [
	{"enabled": true,
	 "conditions": [{"type": "party_hp_min", "op": "<", "value": 30}, {"type": "member_status", "member": "cleric", "value": "petrification"}],
	 "actions": [{"type": "member_ability", "member": "cleric", "ability": "cure"}, {"type": "heal_party"}]},
	{"enabled": true,
	 "conditions": [{"type": "battles_done", "op": ">=", "value": 50}],
	 "actions": [{"type": "member_ability", "member": "mage", "ability": "unbreakablethaumaturgy"}]},
]
## Every cell one short line, so the authored 44 is held by the floor and nothing else.
const SHORT_RULES: Array = [
	{"enabled": true, "conditions": [{"type": "member_dead"}], "actions": [{"type": "stop_grinding"}]},
]

var _ag: Dictionary
var _saved: float = 1.0


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true
	_saved = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved
	AutogrindState.restore(_ag)


func _presets() -> Array:
	var consts: Dictionary = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map()
	var p: Array = consts.get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must resolve, got %s" % [p])
	return p


func _editor_at(scale: float, rules_in: Array = []) -> Control:
	GameState.text_size_scale = scale
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var layer := CanvasLayer.new()
	vp.add_child(layer)
	var ed: Control = load(GE).new()
	ed.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(ed)
	await get_tree().process_frame
	ed.setup()
	ed.rules = (rules_in if not rules_in.is_empty() else RULES).duplicate(true)
	ed._refresh_grid()
	await get_tree().process_frame
	await get_tree().process_frame
	return ed


## Every Label inside a grid cell, with its cell, plus the loose glyphs (OR) drawn straight on the grid.
func _grid_labels(ed: Control) -> Array:
	var out: Array = []
	for c in ed._grid_container.get_children():
		if c is Label and not (c as Node).is_queued_for_deletion():
			out.append({"cell": null, "label": c as Label})
		elif c is Control and (c as Control).has_meta("cell_type") and not (c as Node).is_queued_for_deletion():
			for l in (c as Control).get_children():
				if l is Label:
					out.append({"cell": c as Control, "label": l as Label})
	return out


## Read off the LABEL, never the subject's constant, so reverting the wrap mode changes what this measures.
func _break_flags_of(l: Label) -> int:
	match l.autowrap_mode:
		TextServer.AUTOWRAP_WORD:
			return TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND
		TextServer.AUTOWRAP_WORD_SMART:
			## What the Label draws: it force-breaks a word wider than its box (probed: 3 lines where ADAPTIVE measures 2).
			return TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_GRAPHEME_BOUND
		_:
			return TextServer.BREAK_MANDATORY


func _cell_label_px(ed: Control) -> int:
	for pair in _grid_labels(ed):
		var cell: Control = pair["cell"]
		if cell != null and str(cell.get_meta("cell_type")) in ["condition", "action"]:
			return int((pair["label"] as Label).get_theme_font_size("font_size"))
	return -1


func test_the_cell_font_grows_at_every_preset() -> void:
	var prev := -1
	for scale in _presets():
		var ed: Control = await _editor_at(float(scale))
		var px := _cell_label_px(ed)
		assert_gt(px, 0, "FLOOR: no condition/action cell was built at %sx" % scale)
		if prev > 0:
			assert_gt(px, prev, "the cell text did not grow from the step below %sx (%d -> %d)" % [scale, prev, px])
		prev = px


## "Battles" needs 111 px at 200% on the shipped pixel face. The old 108 px box shrank
## the whole condition. Judge the built label independently of the editor's inset.
func test_battles_keeps_the_full_text_size_at_200_percent() -> void:
	var ed: Control = await _editor_at(2.0)
	var found := 0
	for pair in _grid_labels(ed):
		var label := pair["label"] as Label
		if not label.text.begins_with("Battles\n"):
			continue
		found += 1
		var full := TextScale.scaled(int(ed.CELL_FONT))
		var width := label.get_theme_font("font").get_string_size("Battles", HORIZONTAL_ALIGNMENT_LEFT, -1, full).x
		var old_box: float = float(ed.CELL_WIDTH) - 12.0  # the .944 inset
		assert_gt(width, old_box, "CONTROL: the old %d px box would shrink this word (%d px)" % [int(old_box), int(width)])
		assert_lte(width, label.size.x, "the complete word fits at the requested size")
		assert_eq(label.get_theme_font_size("font_size"), full, "the battle count keeps the full 200%")
	assert_eq(found, 1, "CONTROL: the editor drew the battles_done condition once")


## The DRAWN text (line count x line height) fits its cell, at every preset.
func test_no_cell_text_overflows_its_cell_at_any_preset() -> void:
	var bad: Array = []
	var judged := 0
	for scale in _presets():
		var ed: Control = await _editor_at(float(scale))
		var h: float = float(ed._cell_h())
		for pair in _grid_labels(ed):
			var cell: Control = pair["cell"]
			if cell == null or not (str(cell.get_meta("cell_type")) in ["condition", "action"]):
				continue
			var l: Label = pair["label"] as Label
			judged += 1
			var drawn: float = float(l.get_line_count()) * float(l.get_line_height())
			if drawn > h:
				bad.append("%sx: '%s' draws %.0f in a %.0f cell" % [scale, l.text.replace("\n", "/"), drawn, h])
	assert_gt(judged, 20, "FLOOR: %d cell labels judged" % judged)
	assert_eq(bad, [], "cell text must fit its cell at every Text Size step: %s" % [bad])


## And sideways: a cell's text measured THROUGH its wrap, a fixed-box glyph (+AND, [+R], [++], AND, the toggle) by its width, against its cell.
func test_no_grid_text_spills_sideways_at_any_preset() -> void:
	var bad: Array = []
	for scale in _presets():
		var ed: Control = await _editor_at(float(scale))
		for pair in _grid_labels(ed):
			var l: Label = pair["label"] as Label
			var fnt: Font = l.get_theme_font("font")
			var px: int = l.get_theme_font_size("font_size")
			if fnt == null:
				continue
			var cell: Control = pair["cell"]
			if cell != null and str(cell.get_meta("cell_type")) in ["condition", "action"]:
				## Wrapped at the CELL's inner width, never l.size.x: that is the width that clamps up, and it always "fits" itself.
				var inner: float = _cell_inner()
				var wrapped: float = fnt.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, inner, px, -1, _break_flags_of(l)).x
				if wrapped > inner + 1.0:
					bad.append("%sx: '%s' wraps to %.0f in %.0f" % [scale, l.text.replace("\n", "/"), wrapped, inner])
			elif cell != null:
				var room: float = cell.custom_minimum_size.x - l.position.x
				var w: float = fnt.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
				if w > room + 1.0:
					bad.append("%sx: '%s' is %.0f wide with %.0f of room" % [scale, l.text, w, room])
	assert_eq(bad, [], "grid text must stay inside its box: %s" % [bad])


## The cell's inner width, read off the script (CELL_WIDTH - CELL_INSET, the cell labels' authored inset), not off any label.
func _cell_inner() -> float:
	var w: int = int((load(GE) as GDScript).get_script_constant_map().get("CELL_WIDTH", -1))
	assert_gt(w, 0, "FLOOR: CELL_WIDTH must resolve")
	return float(w) - float((load(GE) as GDScript).get_script_constant_map()["CELL_INSET"])


## The BUILT label keeps the cell's width. A Label sized while not yet wrapping clamps to its whole line (201 px in a 108 px
## cell at 1.5x, .781's red), and every arm that measures at the label's own width agrees with that clamp.
func test_every_built_cell_label_keeps_the_cell_width() -> void:
	var bad: Array = []
	var judged := 0
	for scale in _presets():
		var ed: Control = await _editor_at(float(scale))
		var inner := _cell_inner()
		for pair in _grid_labels(ed):
			var cell: Control = pair["cell"]
			if cell == null or not (str(cell.get_meta("cell_type")) in ["condition", "action"]):
				continue
			var l: Label = pair["label"] as Label
			judged += 1
			if l.size.x > inner + 1.0:
				bad.append("%sx: '%s' is %.0f wide in a %.0f cell" % [scale, l.text.replace("\n", "/"), l.size.x, inner])
	assert_gt(judged, 20, "CONTROL: %d cell labels measured" % judged)
	assert_eq(bad, [], "a cell label clamped wider than its cell: %s" % [bad])


## A cast's text starts right of its ability icon at every preset: centred across the full cell, a wrapped line ran under it.
func test_a_cast_label_clears_its_icon() -> void:
	var casts := 0
	var bad: Array = []
	for scale in _presets():
		var ed: Control = await _editor_at(float(scale))
		for c in ed._grid_container.get_children():
			if not (c is Control) or not (c as Control).has_meta("cell_type") or str((c as Control).get_meta("cell_type")) != "action":
				continue
			var icon: Control = null
			var label: Label = null
			for k in (c as Control).get_children():
				if k is TextureRect:
					icon = k
				elif k is Label:
					label = k
			if icon == null or label == null:
				continue
			casts += 1
			if label.position.x < icon.position.x + icon.size.x:
				bad.append("%sx: '%s' starts at %.0f under an icon ending at %.0f" % [scale, label.text.replace("\n", "/"), label.position.x, icon.position.x + icon.size.x])
	assert_gt(casts, 4, "CONTROL: %d cast cells carried an icon" % casts)
	assert_eq(bad, [], "a cast's text starts under its icon: %s" % [bad])


## The floor holds only in its own direction: no preset renders a cell under the authored 44, and the height never shrinks as the setting rises.
func test_the_cell_height_only_ever_grows() -> void:
	var consts: Dictionary = (load(GE) as GDScript).get_script_constant_map()
	var authored: int = int(consts.get("CELL_HEIGHT", -1))
	assert_gt(authored, 0, "FLOOR: the authored CELL_HEIGHT must still exist")
	var seen: Array = []
	for scale in _presets():
		var ed: Control = await _editor_at(float(scale), SHORT_RULES)
		var h: int = int(ed._cell_h())
		assert_gte(h, authored, "at %sx the cell height %d fell below the authored %d" % [scale, h, authored])
		seen.append(h)
	for i in range(1, seen.size()):
		assert_gte(int(seen[i]), int(seen[i - 1]), "the cell height shrank as Text Size rose: %s" % [seen])
