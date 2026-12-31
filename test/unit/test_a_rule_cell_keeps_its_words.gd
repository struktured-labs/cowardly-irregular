extends GutTest

## At 200% a rule cell drew "Defaul / t": the text grew and the 120 px cell did not, so the label split the word.
## And the cursor framed the cell of the rule BEFORE the edit: a rebuild leaves the old cells in the tree for the frame.

const GRIND := "res://src/ui/autogrind/AutogrindGridEditor.gd"
const BATTLE := "res://src/ui/autobattle/AutobattleGridEditor.gd"
const CONSOLE := "res://src/ui/autogrind/AutogrindUI.gd"
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const GRIND_RULES: Array = [{"enabled": true,
	"conditions": [{"type": "party_hp_avg", "op": "<", "value": 35}],
	"actions": [{"type": "stop_grinding"}]}]
const BATTLE_RULES: Array = [{"enabled": true,
	"conditions": [{"type": "always"}],
	"actions": [{"type": "attack", "target": "lowest_hp_enemy"}, {"type": "defer"}]}]  # nothing is drawn after a defer

## A word of each editor's rules that fits its cell at 100% and not at 200%.
const LONG_WORDS := {GRIND: "GRINDING", BATTLE: "ALWAYS"}

var _ag: Dictionary
var _scale: float = 1.0
var _grind_off := false
var _battle_off := false


func before_all() -> void:
	_scale = float(GameState.text_size_scale)
	_grind_off = AutogrindSystem._test_disable_persistence
	_battle_off = AutobattleSystem._test_disable_persistence


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true


func after_each() -> void:
	GameState.text_size_scale = _scale
	AutogrindState.restore(_ag)
	AutogrindSystem._test_disable_persistence = _grind_off
	AutobattleSystem._test_disable_persistence = _battle_off


func _open(path: String, scale: float, rules: Array) -> Control:
	GameState.text_size_scale = scale
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var ed: Control = load(path).new()
	ed.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.add_child(ed)
	await get_tree().process_frame
	if path == BATTLE:
		ed.setup("fighter", "Fighter")
	elif path == GRIND:
		ed.setup()
	ed.rules.assign(rules.duplicate(true))
	ed._refresh_grid()
	await get_tree().process_frame
	await get_tree().process_frame
	return ed


func _word_labels(ed: Control) -> Array:
	var out: Array = []
	for cell in ed._grid_container.get_children():
		if cell.is_queued_for_deletion() or not cell.has_meta("cell_type"):
			continue
		if str(cell.get_meta("cell_type")) in ["condition", "action", "collapsed_action"]:
			for l in cell.get_children():
				if l is Label and (l as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
					out.append(l)
	return out


func test_no_word_is_split_at_any_text_size() -> void:
	var presets: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(presets.size(), 1, "FLOOR: the Text Size steps must resolve")
	var split: Array = []
	var too_small: Array = []
	var judged := 0
	for scale in presets:
		for pair in [[GRIND, GRIND_RULES], [BATTLE, BATTLE_RULES]]:
			var ed: Control = await _open(pair[0], float(scale), pair[1])
			var drawn: String = " ".join(_word_labels(ed).map(func(l: Label) -> String: return l.text))
			assert_true(drawn.contains(LONG_WORDS[pair[0]]), "CONTROL: the cell with the long word is drawn: %s" % drawn)
			for l: Label in _word_labels(ed):
				var px: int = l.get_theme_font_size("font_size")
				var fnt: Font = l.get_theme_font("font")
				if px < mini(ed.cell_font(), TextScale.scaled(ed.cell_font())):
					too_small.append("%sx '%s' at %d px" % [scale, l.text, px])
				for word in l.text.replace("\n", " ").split(" ", false):
					judged += 1
					var w: float = fnt.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
					if w > l.size.x:
						split.append("%sx '%s' is %.0f px in %.0f" % [scale, word, w, l.size.x])
	assert_gt(judged, 20, "FLOOR: %d words judged" % judged)
	assert_eq(split, [], "a word wider than its cell is split in two")
	assert_eq(too_small, [], "keeping a word whole must not take it under its authored size")


## A word too wide even at the authored size wraps there; the text does not shrink away to nothing.
func test_a_word_that_never_fits_stops_at_the_authored_size() -> void:
	GameState.text_size_scale = 2.0
	var probe := Label.new()
	add_child_autofree(probe)
	var fnt: Font = probe.get_theme_font("font")
	assert_gt(fnt.get_string_size("Unbreakablethaumaturgy", HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, 82.0, "CONTROL: it does not fit at 14 px")
	assert_eq(TextScale.scaled_to_words("Unbreakablethaumaturgy", 14, 82.0, fnt), 14)


## cowir-main, cowir-ai and cowir-music saw it in battle_200.png: the next rule's cell cut "OR" in half; DEFER touched "+ACTION".
func test_the_or_tag_and_the_cell_after_a_defer_have_their_room() -> void:
	var rules: Array = [{"enabled": true, "conditions": [{"type": "always"}], "actions": [{"type": "defer"}]},
		{"enabled": true, "conditions": [{"type": "always"}], "actions": [{"type": "defer"}]}]
	for scale in [1.0, 1.5, 2.0]:
		var ed: Control = await _open(BATTLE, scale, rules)
		var tag: Label = null
		var cells: Array = []
		for c in ed._grid_container.get_children():
			if c.is_queued_for_deletion():
				continue
			if c is Label and (c as Label).text == "OR":
				tag = c
			elif c.has_meta("cell_type"):
				cells.append(c)
		assert_not_null(tag, "CONTROL: two rules have an OR between them")
		assert_gt(cells.size(), 6, "CONTROL: both rules are drawn")
		if tag == null:
			return
		if scale > 1.0:  # at 100% the line's box is taller than its ink and nothing touched
			var ink := Rect2(tag.position, Vector2(tag.size.x, tag.get_theme_font("font").get_height(tag.get_theme_font_size("font_size"))))
			for c: Control in cells:
				assert_false(Rect2(c.position, Vector2(ed.CELL_WIDTH, ed._cell_h())).intersects(ink), "at %s the OR is clear of the %s cell" % [scale, c.get_meta("cell_type")])
		var defer_x := -1.0
		var next_x := INF
		for c: Control in cells:
			if str(c.get_meta("cell_type")) == "action" and int(c.get_meta("row")) == 0:
				defer_x = c.position.x
		for c: Control in cells:
			if int(c.get_meta("row")) == 0 and c.position.x > defer_x:
				next_x = minf(next_x, c.position.x)
		assert_gt(defer_x, 0.0, "CONTROL: the DEFER cell is found")
		assert_gte(next_x - defer_x - ed.CELL_WIDTH, float(ed.CELL_PADDING), "at %s what follows a DEFER does not touch it" % scale)


func _cast(path: String, id: String) -> Array:
	var action := {"type": "ability", "id": id, "target": "lowest_hp_ally"} if path == BATTLE else {"type": "member_ability", "member": "cleric", "ability": id}
	return [{"enabled": true, "conditions": [{"type": "always"}], "actions": [action]}]


func _icon_and_label(ed: Control) -> Array:
	for cell in ed._grid_container.get_children():
		if cell.is_queued_for_deletion() or str(cell.get_meta("cell_type", "")) != "action":
			continue
		for icon in cell.find_children("AbilityIcon*", "TextureRect", true, false):
			for l in cell.get_children():
				if l is Label and (l as Label).autowrap_mode != TextServer.AUTOWRAP_OFF:
					return [icon, l]
	return []


## "Praesidium" beside its icon was two pieces at every Text Size. Under the icon it has the whole cell, at the size the player chose or the authored one.
func test_a_long_spell_name_goes_under_its_icon_whole() -> void:
	var presets: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(presets.size(), 1, "FLOOR: the Text Size steps resolve")
	for path in [BATTLE, GRIND]:
		for scale in presets:
			var ed: Control = await _open(path, float(scale), _cast(path, "protect"))
			var pair := _icon_and_label(ed)
			assert_eq(pair.size(), 2, "CONTROL: %s draws the cast with its icon at %s" % [path, scale])
			if pair.size() != 2:
				continue
			var icon: TextureRect = pair[0]
			var l: Label = pair[1]
			var px: int = l.get_theme_font_size("font_size")
			assert_true(l.text.contains("Praesidium"), "CONTROL: '%s'" % l.text)
			assert_gte(px, mini(ed.cell_font(), TextScale.scaled(ed.cell_font())), "at %s it is not shrunk to fit" % scale)
			assert_lte(l.get_theme_font("font").get_string_size("Praesidium", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, l.size.x, "at %s, %d px, it is one word" % [scale, px])
			if TextScale.scaled(ed.cell_font()) >= ed.cell_font():  # at 80% the word fits beside its icon and nothing needs to move
				assert_lte(icon.position.y + icon.size.y, l.position.y, "at %s the icon stands above the text" % scale)
			assert_lte(l.position.y + l.size.y, float(ed._cell_h()), "at %s the text ends inside the cell" % scale)


## At nominal 10 the cells asked 14, which that face draws at the 1x step: "Praesidium" then fit beside its icon at ~7 px.
func test_a_rule_cell_draws_the_body_step_at_100_percent() -> void:
	assert_eq(UiFont.scale_for(UiFont.body_px() - 1), 1, "CONTROL: one under the body size draws the small step on this face")
	for path in [BATTLE, GRIND]:
		var ed: Control = await _open(path, 1.0, _cast(path, "protect"))
		var pair := _icon_and_label(ed)
		assert_eq(pair.size(), 2, "CONTROL: %s draws the cast with its icon" % path)
		if pair.size() == 2:
			var px: int = (pair[1] as Label).get_theme_font_size("font_size")
			assert_eq(UiFont.scale_for(px), UiFont.scale_for(UiFont.body_px()), "%s: the cell asks %d px, which draws a smaller step than the body's %d" % [path, px, UiFont.body_px()])


func test_a_short_spell_name_stays_beside_its_icon() -> void:
	for path in [BATTLE, GRIND]:
		var ed: Control = await _open(path, 1.0, _cast(path, "fire"))
		var pair := _icon_and_label(ed)
		assert_eq(pair.size(), 2, "CONTROL: %s draws the cast with its icon" % path)
		if pair.size() == 2:
			assert_eq((pair[0] as TextureRect).position.x, 4.0, "the icon keeps the cell's left edge")
			assert_gte((pair[1] as Label).position.x, (pair[0] as TextureRect).position.x + (pair[0] as TextureRect).size.x, "and the text its right")


## cowir-controller's remote pictures at 200%: "AND" between two conditions read "AN", cut by the next cell.
func test_the_and_between_two_conditions_is_whole() -> void:
	var presets: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	var rules: Array = [{"enabled": true, "conditions": [{"type": "hp_percent", "op": "<", "value": 50}, {"type": "mp_percent", "op": ">=", "value": 27}], "actions": [{"type": "defer"}]}]
	var judged := 0
	for path in [BATTLE, GRIND]:
		for scale in presets:
			var ed: Control = await _open(path, float(scale), rules if path == BATTLE else [{"enabled": true, "conditions": [GRIND_RULES[0]["conditions"][0], GRIND_RULES[0]["conditions"][0]], "actions": GRIND_RULES[0]["actions"]}])
			for c in ed._grid_container.get_children():
				if c.is_queued_for_deletion():
					continue
				for l in c.get_children():
					if l is Label and (l as Label).text == "AND":
						judged += 1
						var px: int = (l as Label).get_theme_font_size("font_size")
						var w: float = (l as Label).get_theme_font("font").get_string_size("AND", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
						assert_gte(l.position.x, 0.0, "%s at %s starts inside its gap" % [path.get_file(), scale])
						assert_lte(l.position.x + w, float(ed.CONNECTOR_WIDTH), "%s at %s ends before the next cell" % [path.get_file(), scale])
	assert_eq(judged, presets.size() * 2, "CONTROL: one AND a size in each editor")


## cowir-main, .943's pictures: in one row "Ignis Low HP Foe" stood large and "Attack Low HP Foe" small, for one pixel.
func test_the_commonest_action_takes_the_whole_text_size() -> void:
	var ed: Control = await _open(BATTLE, 2.0, [{"enabled": true, "conditions": [{"type": "always"}],
		"actions": [{"type": "ability", "id": "fire", "target": "lowest_hp_enemy"}, {"type": "attack", "target": "lowest_hp_enemy"}]}])
	var sizes: Dictionary = {}
	for l: Label in _word_labels(ed):
		sizes[l.text.split("\n")[0]] = l.get_theme_font_size("font_size")
	assert_eq(sizes.get("Ignis", 0), TextScale.scaled(ed.cell_font()), "CONTROL: the short spell is at the full 200%: %s" % sizes)
	assert_eq(sizes.get("Attack", 0), TextScale.scaled(ed.cell_font()), "and the attack beside it is the same size: %s" % sizes)



## The grind grid's cells take the battle grid's side margin: "Attack" stood small at 12 px, and the grind grid had the same 12.
func test_the_grind_grid_keeps_the_battle_grids_margin() -> void:
	var battle: Control = await _open(BATTLE, 2.0, BATTLE_RULES)
	var grind: Control = await _open(GRIND, 2.0, GRIND_RULES)
	var b := _word_labels(battle)
	var g := _word_labels(grind)
	assert_gt(b.size(), 0, "CONTROL: the battle grid drew word cells")
	assert_gt(g.size(), 0, "CONTROL: the grind grid drew word cells")
	if b.is_empty() or g.is_empty():
		return
	var b_margin: float = float(battle.CELL_WIDTH) - (b[0] as Label).size.x
	var g_margin: float = float(grind.CELL_WIDTH) - (g[0] as Label).size.x
	assert_gt(b_margin, 0.0, "CONTROL: a battle cell's words leave a margin (%.0f px)" % b_margin)
	assert_eq(g_margin, b_margin, "a grind cell's words have the same side room as a battle cell's")

## Only a cell with a long word gives way: one whose words fit keeps the whole Text Size.
func test_a_cell_of_short_words_keeps_the_full_size() -> void:
	var ed: Control = await _open(GRIND, 2.0, GRIND_RULES)
	var labels := _word_labels(ed)
	assert_eq(labels.size(), 2, "CONTROL: one condition and one action")
	if labels.size() == 2:
		assert_eq((labels[0] as Label).get_theme_font_size("font_size"), TextScale.scaled(ed.cell_font()), "'%s' fits at 200%%" % (labels[0] as Label).text)
		assert_gt((labels[1] as Label).get_theme_font_size("font_size"), 14, "'%s' still grows" % (labels[1] as Label).text)


## The frame is read in the frame of the edit, when the old cells are still in the tree.
func test_the_cursor_frames_the_new_cell_after_an_edit() -> void:
	var tall := {"type": "member_status", "member": "cleric", "value": "petrification"}
	for path in [GRIND, CONSOLE]:
		var rules: Array = GRIND_RULES.duplicate(true)
		rules[0]["conditions"] = [tall]
		await _check_cursor(path, rules, GRIND_RULES)
	var long_rules: Array = BATTLE_RULES.duplicate(true)
	long_rules[0]["actions"] = [{"type": "ability", "id": "unbreakablethaumaturgy", "target": "lowest_hp_ally"}]
	await _check_cursor(BATTLE, long_rules, [{"enabled": true, "conditions": [{"type": "always"}], "actions": [{"type": "defer"}]}])


func _check_cursor(path: String, before: Array, after: Array) -> void:
	var ed: Control = await _open(path, 2.0, before)
	ed.cursor_row = 0
	ed.cursor_col = 0
	ed._update_cursor()
	var old_cell: Control = ed._get_cell_at_cursor()
	assert_not_null(old_cell, "FLOOR: %s has a cell under the cursor" % path)
	if old_cell == null:
		return
	ed.rules.assign(after.duplicate(true))
	ed._refresh_grid()
	var cell: Control = ed._get_cell_at_cursor()
	assert_true(old_cell.is_queued_for_deletion() and old_cell.is_inside_tree(), "CONTROL: %s still holds the old cell this frame" % path)
	assert_not_null(cell, "%s lost its cell after an edit" % path)
	assert_ne(cell, old_cell, "%s's cursor frames the cell from before the edit" % path)
