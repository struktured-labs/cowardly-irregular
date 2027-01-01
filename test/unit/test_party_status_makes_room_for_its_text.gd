extends GutTest

## Party Status at 200% (adhoc 41500): the 14 px rows draw a step taller, but the card and the equipment rows kept their 100% spacing.
## So the class line sat on the name, the MAG row fell off the card, and each slot name was drawn over its item.
## Judged on the glyphs each label draws (_ink), not its line box, which is taller than the ink even where the shipped layout reads fine.

const STATUS_PATH := "res://src/ui/PartyStatusScreen.gd"
const COMBATANT_PATH := "res://src/battle/Combatant.gd"

var _saved_scale = null


func before_each() -> void:
	_saved_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step (%s)" % [p])
	return p


func _member(name_str: String):
	var c = load(COMBATANT_PATH).new()
	c.initialize({"name": name_str, "max_hp": 120, "max_mp": 40, "attack": 12, "defense": 9, "magic": 7, "speed": 8})
	c.job = {"id": "fighter", "name": "Fighter"}
	return c


func _screen(party: Array) -> Node:
	var s = load(STATUS_PATH).new()
	add_child_autofree(s)
	s.party = party
	s.focused_index = 0
	s._build_ui()
	await get_tree().process_frame
	await get_tree().process_frame
	return s


func _labels(root: Node) -> Array:
	var out: Array = []
	for c in root.get_children():
		if c is Label and (c as Label).visible and (c as Label).text.strip_edges() != "" and not c.is_queued_for_deletion():
			out.append(c)
	return out


## The rows a label's glyphs cover: a line box is 12 face rows, and the ink runs from 2 rows under its top to the descender at 11.
## Line boxes are taller than the ink, so boxes that touch (the shipped 100% card, 20 px rows in 24 px boxes) are not crossing text.
func _ink(l: Label) -> Rect2:
	var s: int = UiFont.scale_for(l.get_theme_font_size("font_size"))
	var lines: int = maxi(1, l.get_line_count())
	var lh: float = float(l.get_line_height(0))
	var content: float = lh * lines
	var voff := 0.0
	if l.vertical_alignment == VERTICAL_ALIGNMENT_CENTER:
		voff = (l.size.y - content) * 0.5
	elif l.vertical_alignment == VERTICAL_ALIGNMENT_BOTTOM:
		voff = l.size.y - content
	var top: float = l.position.y + voff + (UiFont.ASCENT - UiFont.ROWS) * s
	var bottom: float = l.position.y + voff + lh * (lines - 1) + (UiFont.ASCENT + UiFont.DESCENT_ROWS) * s
	return Rect2(l.position.x, top, l.size.x, bottom - top)


## Pairs whose glyphs share both a column and some rows; a label is compared only with the labels of its own container.
func _crossings(labels: Array) -> Array:
	var out: Array = []
	for i in labels.size():
		for j in range(i + 1, labels.size()):
			var a: Rect2 = _ink(labels[i])
			var b: Rect2 = _ink(labels[j])
			var x_shared: float = minf(a.end.x, b.end.x) - maxf(a.position.x, b.position.x)
			var y_shared: float = minf(a.end.y, b.end.y) - maxf(a.position.y, b.position.y)
			if x_shared > 0.5 and y_shared > 0.5:
				out.append("'%s' ink %s / '%s' ink %s by %.1f px" % [labels[i].text, a, labels[j].text, b, y_shared])
	return out


## The instrument: a label stacked on another inside one card must be reported, or every arm below passes by seeing nothing.
func test_control_two_stacked_labels_are_a_crossing() -> void:
	var a := Label.new()
	a.text = "Hero"
	a.position = Vector2(0, 6)
	var b := Label.new()
	b.text = "Fighter  Lv 1"
	b.position = Vector2(0, 10)
	add_child_autofree(a)
	add_child_autofree(b)
	await get_tree().process_frame
	assert_eq(String(a.get_theme_font("font").get_font_name()), UiFont.FACE_NAME, "CONTROL: the label draws the pixel face, the face _ink() models")
	assert_eq(_crossings([a, b]).size(), 1, "CONTROL: two labels 4 px apart cross (%s, %s)" % [_ink(a), _ink(b)])


func test_a_card_keeps_every_row_apart_and_inside_at_every_size() -> void:
	var judged := 0
	for s in _presets():
		GameState.text_size_scale = float(s)
		var party := [_member("Hero"), _member("Mira"), _member("Rogue")]
		var screen = await _screen(party)
		var card: Control = screen._cards[0]
		var labels: Array = _labels(card)
		assert_gte(labels.size(), 6, "CONTROL at %s: name, class, HP, MP, EXP and stats are labels in the card (%d)" % [s, labels.size()])
		assert_eq(_crossings(labels), [], "at %s%%: the card's rows do not cross" % [s * 100])
		for l in labels:
			var r: Rect2 = _ink(l)
			assert_lte(r.end.y, card.size.y + 0.5, "at %s%%: '%s' ends inside its card (%.1f of %.1f)" % [s * 100, l.text, r.end.y, card.size.y])
		judged += 1
		for m in party:
			m.free()
	assert_eq(judged, _presets().size(), "every Text Size was judged")


func test_each_equipment_slot_sits_above_its_item_at_every_size() -> void:
	var judged := 0
	for s in _presets():
		GameState.text_size_scale = float(s)
		var party := [_member("Hero")]
		var screen = await _screen(party)
		var panel: Control = screen._detail_panel
		var left: Array = []
		var right: Array = []
		for l in _labels(panel):
			if (l as Label).position.x < panel.size.x * 0.5:
				left.append(l)
			else:
				right.append(l)
		assert_gte(left.size(), 7, "CONTROL at %s: EQUIPMENT plus three slots and three items are labels (%d)" % [s, left.size()])
		assert_eq(_crossings(left), [], "at %s%%: no slot name is drawn over its item" % [s * 100])
		assert_eq(_crossings(right), [], "at %s%%: the ABILITIES and PASSIVES lines do not cross" % [s * 100])
		for l in left:
			assert_lte(_ink(l).end.y, panel.size.y + 0.5, "at %s%%: '%s' ends inside the panel" % [s * 100, l.text])
		judged += 1
		party[0].free()
	assert_eq(judged, _presets().size(), "every Text Size was judged")


## At 100% the layout is the one that shipped: the card is still 184 tall.
func test_the_100_percent_card_is_unchanged() -> void:
	GameState.text_size_scale = 1.0
	var party := [_member("Hero")]
	var screen = await _screen(party)
	assert_eq((screen._cards[0] as Control).size.y, 184.0, "the 100% card keeps its height")
	party[0].free()
