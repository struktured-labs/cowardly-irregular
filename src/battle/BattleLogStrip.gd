class_name BattleLogStrip
extends PanelContainer
## The fight's last events along the bottom of the field (struktured 2026-12-23: the left log box was "pathetically small and the text wraps").
## While he chooses: two lines above the hint bar. While attacks play: three lines in the hint bar's place. One event, one line; never wrapped.
## Rebuilt at most once a frame, however many lines a round logs. The full history stays in BattleScene (L).

const BASE_PX := 16
const SIDE_GAP := 6.0
const HINT_GAP := 2.0
const BOTTOM_GAP := 6.0
## The hint bar comes and goes with the menu; turns follow each other faster than this, so it does not flicker between two party members.
const CHOOSING_GRACE_MSEC := 180
const AGE_ALPHA := [1.0, 0.74, 0.52]
const TAG := "\\[/?(?:color|b|i|u|s|font|font_size|outline_color|outline_size|center|shake|wave|rainbow|pulse|url|hint|bgcolor|fgcolor)(?:[= ][^\\]]*)?\\]"

signal opened  ## clicked: the full log

## Set by BattleScene. Each is read live, so a Text Size change or a resized panel needs no call.
var is_choosing: Callable = Callable()
var is_wanted: Callable = Callable()
var hint_bar: Control = null
var party_panel: Control = null

## A line -> what to say when it does not fit even smaller. At 200% "Tip: You have 1 AP! Press W to que…" lost the part that teaches.
var short_lines: Dictionary = {}

var _events: Array[String] = []
var _rows: Array[RichTextLabel] = []
## No menu opened in the last round of choices: autobattle is playing. The hint bar then stays, since it is where he reads how to stop it.
var _hands_off := true
var _menu_this_round := false
var _choosing := true
var _menu_seen_msec := -100000
var _dirty := true
var _laid_out_for: Array = []


func _init() -> void:
	name = "BattleLogStrip"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.09, 0.82)
	style.set_corner_radius_all(3)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.name = "Rows"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	add_child(box)
	for i in AGE_ALPHA.size():
		var row := RichTextLabel.new()
		row.bbcode_enabled = true
		row.scroll_active = false
		row.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(row)
		_rows.append(row)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		opened.emit()
		accept_event()


func _process(_delta: float) -> void:
	refresh()


## A message can hold several lines and blank ones; each line with text is one event.
func push(message: String) -> void:
	for line in message.split("\n"):
		if not _has_words(plain(line)):
			continue
		_events.append(line.strip_edges())
		_dirty = true
	while _events.size() > AGE_ALPHA.size():
		_events.pop_front()


## A ruled line around a boss's name is decoration, not an event.
static func _has_words(text: String) -> bool:
	return RegEx.create_from_string("[\\p{L}\\p{N}]").search(text) != null


func selection_started() -> void:
	_menu_this_round = false


func execution_started() -> void:
	_hands_off = not _menu_this_round


func shows_choosing() -> bool:
	return _choosing


## What is on screen, oldest first, without markup.
func shown_lines() -> Array[String]:
	var out: Array[String] = []
	for row in _rows:
		if row.visible and row.text != "":
			out.append(plain(row.text))
	return out


func refresh() -> void:
	var on: bool = not _events.is_empty() and (not is_wanted.is_valid() or bool(is_wanted.call()))
	if is_choosing.is_valid() and bool(is_choosing.call()):
		_menu_seen_msec = Time.get_ticks_msec()
		_menu_this_round = true
		_hands_off = false
	var choosing: bool = _hands_off or Time.get_ticks_msec() - _menu_seen_msec < CHOOSING_GRACE_MSEC
	if visible != on:
		visible = on
		_dirty = true
	## Faded, not hidden: the party panel and the menus size themselves against the bar's place, and must not jump at every phase.
	if hint_bar != null and is_instance_valid(hint_bar):
		hint_bar.modulate.a = 1.0 if choosing or not on else 0.0
	if not on:
		return
	var r := rect_for(choosing)
	var px := TextScale.scaled(BASE_PX)
	var key: Array = [r, px, choosing]
	if key != _laid_out_for:
		_laid_out_for = key
		_choosing = choosing
		_dirty = true
	if _dirty:
		_dirty = false
		_fill(line_count(choosing, px), px, r.size.x)
		## After the rows: a panel cannot be set smaller than what it still holds.
		position = r.position
		size = r.size


## Fewer lines when each is taller, so the strip never climbs into the fight.
static func line_count(choosing: bool, px: int) -> int:
	var roomy: bool = px <= 20
	if choosing:
		return 2 if roomy else 1
	return 3 if roomy else 2


## At large text a menu needs the strip's room more than he needs its one line: kept clear of it, a menu came down to one row and stood on the hero's feet.
func keeps_its_place_under_a_menu() -> bool:
	return line_count(true, TextScale.scaled(BASE_PX)) > 1


## Faded while a menu or its description lies over it, or its line reads through the menu's translucent face.
func yield_to(covers: Array) -> void:
	var covered := false
	for r in covers:
		covered = covered or (r as Rect2).intersects(get_global_rect())
	modulate.a = 0.0 if covered else 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE if covered else Control.MOUSE_FILTER_STOP


## Where the strip goes in either state; the battle menu asks for the choosing one before the strip has changed over.
func rect_for(choosing: bool) -> Rect2:
	var screen: Vector2 = get_viewport_rect().size
	var px := TextScale.scaled(BASE_PX)
	var left: float = BattleUIManager.LEFT_COLUMN_RIGHT + SIDE_GAP
	var right: float = screen.x - SIDE_GAP
	if party_panel != null and is_instance_valid(party_panel) and party_panel.is_visible_in_tree():
		right = minf(right, party_panel.get_global_rect().position.x - SIDE_GAP)
	var bottom: float = screen.y - BOTTOM_GAP
	if choosing and hint_bar != null and is_instance_valid(hint_bar) and hint_bar.is_visible_in_tree():
		bottom = hint_bar.get_global_rect().position.y - HINT_GAP
	var h: float = _row_height(px) * line_count(choosing, px) + get_theme_stylebox("panel").get_minimum_size().y
	return Rect2(left, bottom - h, maxf(0.0, right - left), h)


## The highest the strip reaches in either state: whoever stands above this stays clear of it all fight long.
func highest_top() -> float:
	return minf(rect_for(true).position.y, rect_for(false).position.y)


func _row_height(px: int) -> float:
	return ceilf(_font().get_height(px)) + 2.0


func _font() -> Font:
	return _rows[0].get_theme_font("normal_font")


func _fill(lines: int, px: int, width: float) -> void:
	var room: float = width - get_theme_stylebox("panel").get_minimum_size().x
	var first: int = _events.size() - lines
	for i in _rows.size():
		var row := _rows[i]
		row.visible = i < lines
		if not row.visible:
			continue
		row.custom_minimum_size.y = _row_height(px)
		var at: int = first + i
		var line: String = _events[at] if at >= 0 else ""
		if not fits(line, _font(), smallest(px), room):
			line = str(short_lines.get(line, short_form(line)))
		var own_px := px_for(line, _font(), px, room)
		for key in [&"normal_font_size", &"bold_font_size", &"italics_font_size"]:
			row.add_theme_font_size_override(key, own_px)
		row.text = fit_line(line, _font(), own_px, room)
		row.modulate.a = AGE_ALPHA[lines - 1 - i]


static func smallest(px: int) -> int:
	return maxi(mini(BASE_PX, px), ceili(px * 0.75))


static func fits(bbcode: String, font: Font, px: int, room: float) -> bool:
	return font.get_string_size(plain(bbcode), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= room


## A line a little too long for a large Text Size gives up some size before it loses its end: "CRITICAL!" comes last.
static func px_for(bbcode: String, font: Font, px: int, room: float) -> int:
	for p in range(px, smallest(px) - 1, -1):
		if fits(bbcode, font, p, room):
			return p
	return px


## Who, whom, the number and the crit, for a line that does not fit even smaller: "Rogue → Slime 38 CRIT". Any other line only drops its bracketed tail.
static func short_form(bbcode: String) -> String:
	var out := RegEx.create_from_string("\\s*\\([^()]*\\)\\s*$").sub(bbcode, "")
	if out.contains(" attacks ") and out.contains(" damage!"):
		out = out.replace(" attacks ", " → ").replace(" for ", " ")
	return out.replace(" damage!", "").replace("CRITICAL!", "CRIT")


static func plain(bbcode: String) -> String:
	return RegEx.create_from_string(TAG).sub(bbcode, "", true)


## `bbcode` on one line no wider than `room`: whole if it fits, else cut with "…" and its open tags closed.
static func fit_line(bbcode: String, font: Font, px: int, room: float) -> String:
	var text := plain(bbcode)
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= room:
		return bbcode
	var lo := 0
	var hi := text.length()
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if font.get_string_size(text.left(mid).strip_edges(false, true) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= room:
			lo = mid
		else:
			hi = mid - 1
	return _cut(bbcode, lo)


static func _cut(bbcode: String, keep: int) -> String:
	var out := ""
	var open: Array[String] = []
	var left := keep
	var at := 0
	for m in RegEx.create_from_string(TAG).search_all(bbcode):
		var chunk := bbcode.substr(at, m.get_start() - at)
		if chunk.length() >= left:
			at = -1
			out += chunk.left(left).strip_edges(false, true)
			break
		out += chunk + m.get_string()
		left -= chunk.length()
		var tag := m.get_string()
		if tag.begins_with("[/"):
			open.pop_back()
		else:
			open.append(tag.trim_prefix("[").trim_suffix("]").get_slice("=", 0).get_slice(" ", 0))
		at = m.get_end()
	if at >= 0:
		out += bbcode.substr(at).left(left).strip_edges(false, true)
	out += "…"
	while not open.is_empty():
		out += "[/%s]" % open.pop_back()
	return out
