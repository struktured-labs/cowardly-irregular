extends GutTest

## The Quest Log's "▲ More" sat at a fixed spot on the first row's band, and "▼ More" in a fixed 16 px gap
## above the footer. At 100% the authored lines end well before the marker, and a 1x marker fits the gap.
## At a large Text Size a wrapped line runs to the right edge under "▲ More", and the bigger "▼ More" runs into
## the footer. The up marker now takes its own band only when the first row reaches it, and the bottom gap
## grows to the marker's height. At 100% nothing moves.

const LONG := "      (2/3) Ask the lighthouse keeper on the northern cliffs about the lamp that went dark the night the caravan vanished"
## As long as the longest authored chapter objective ("The castle appears on the ridge — sealed behind four dragon sigils").
const AUTHORED := "  ·  The castle appears on the ridge — sealed behind four dragon sigils"


class ProbeLog extends "res://src/ui/QuestLog.gd":
	var body: Array = []
	var active: int = 0

	func _build_quest_lines() -> Array:
		return body

	func _find_active_objective_text() -> String:
		return ""

	func _find_active_line_index(_lines: Array) -> int:
		return active


var _saved_scale: float = 1.0


func before_each() -> void:
	_saved_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _presets() -> Array:
	var consts: Dictionary = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map()
	var p: Array = consts.get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must resolve with >1 step: " + str(p))
	return p


func _body(text: String, n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append({"text": text, "indent": 40.0, "size": 13, "color": Color.WHITE})
	return out


## Scrolled into the middle, so both markers are up.
func _open(scale: float, text: String) -> ProbeLog:
	GameState.text_size_scale = scale
	var ql := ProbeLog.new()
	ql.body = _body(text, 60)
	ql.active = 30
	add_child_autofree(ql)
	ql._build_ui()
	return ql


func _font_w(l: Label) -> float:
	return l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x


## Drawn extent. A clipped row draws at most its width; a centred footer is seated by its alignment.
func _ink(l: Label) -> Rect2:
	var h: float = l.get_minimum_size().y
	var w: float = _font_w(l)
	if l.clip_text:
		return Rect2(l.position, Vector2(minf(w, l.size.x), h))
	if l.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		return Rect2(Vector2(l.position.x + (l.size.x - w) / 2.0, l.position.y), Vector2(w, h))
	return Rect2(l.position, Vector2(w, h))


func _live(ql: Node) -> Array:
	var out: Array = []
	for c in ql.get_children():
		if c is Label and not c.is_queued_for_deletion():
			out.append(c)
	return out


func _rows(ql: Node) -> Array:
	var out: Array = []
	for c in _live(ql):
		if (c as Label).clip_text:
			out.append(c)
	out.sort_custom(func(a: Label, b: Label) -> bool: return a.position.y < b.position.y)
	return out


func _named(ql: Node, n: String) -> Label:
	for c in _live(ql):
		if c.name == n:
			return c
	return null


func _footer(ql: Node) -> Label:
	for c in _live(ql):
		if (c as Label).horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and (c as Label).text.contains("Close"):
			return c
	return null


func test_no_more_marker_meets_a_line_or_the_footer_at_any_size() -> void:
	var bad: Array = []
	var judged := 0
	var vp_w: float = get_viewport().get_visible_rect().size.x
	for scale in _presets():
		var ql := _open(float(scale), LONG)
		var up := _named(ql, "MoreUp")
		var dn := _named(ql, "MoreDown")
		var foot := _footer(ql)
		if up == null or dn == null or foot == null:
			bad.append("%.2fx CONTROL: up %s, down %s, footer %s must all be drawn" % [scale, up != null, dn != null, foot != null])
			continue
		for m in [up, dn]:
			var mr: Rect2 = _ink(m)
			judged += 1
			if mr.end.x > vp_w + 0.5:
				bad.append("%.2fx %s ends at %.0f, past the screen %.0f" % [scale, m.name, mr.end.x, vp_w])
			if mr.intersection(_ink(foot)).has_area():
				bad.append("%.2fx %s %s meets the footer %s" % [scale, m.name, mr, _ink(foot)])
			for r in _rows(ql):
				if mr.intersection(_ink(r)).has_area():
					bad.append("%.2fx %s %s meets the line '%s' %s" % [scale, m.name, mr, (r as Label).text.strip_edges().substr(0, 20), _ink(r)])
	assert_gt(judged, 4, "CONTROL: both markers at every preset must be judged")
	assert_eq(bad, [], "a More marker must keep clear of the text: %s" % [bad])


## CONTROL for the arm above: at 200% the first row really does reach the marker's column, so it had to move.
func test_at_200_a_wrapped_first_row_reaches_the_marker() -> void:
	var ql := _open(2.0, LONG)
	var up := _named(ql, "MoreUp")
	var rows: Array = _rows(ql)
	assert_not_null(up, "CONTROL: the up marker is drawn")
	assert_gt(rows.size(), 1, "CONTROL: rows are drawn")
	var first: Rect2 = _ink(rows[0])
	assert_gt(first.end.x, up.position.x, "CONTROL: at 200%% the first row's text (to %.0f) runs into the marker's column (%.0f)" % [first.end.x, up.position.x])
	assert_lte(_ink(up).end.y, first.position.y + 0.5, "so the marker sits in its own band above the list")


func test_the_default_text_size_keeps_the_authored_markers() -> void:
	var ql := _open(1.0, AUTHORED)
	var up := _named(ql, "MoreUp")
	var dn := _named(ql, "MoreDown")
	var foot := _footer(ql)
	var rows: Array = _rows(ql)
	var vp_w: float = get_viewport().get_visible_rect().size.x
	assert_not_null(up, "CONTROL: the up marker is drawn")
	assert_not_null(dn, "CONTROL: the down marker is drawn")
	assert_lt(_ink(rows[0]).end.x, up.position.x, "CONTROL: at 100% the longest authored objective ends before the marker")
	assert_eq(up.position, Vector2(vp_w - 80.0, (rows[0] as Label).position.y - 2.0), "the up marker stays at its authored spot")
	assert_eq(dn.position, Vector2(vp_w - 80.0, foot.position.y - 16.0), "the down marker stays 16 px above the footer")
