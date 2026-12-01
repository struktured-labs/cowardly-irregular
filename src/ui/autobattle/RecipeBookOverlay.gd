extends Control
class_name RecipeBookOverlay

## The recipe book: every autobattle recipe card for one character, earned or not, with an Install
## button that puts the card's rule on their autobattle grid. Opened from the grid editor (G, or
## More Actions on a pad). It owns no data: the editor hands it RecipeInstaller entries, hears
## `install_requested`, installs, and calls `refresh` with the new entries and a message.

signal install_requested(recipe_id: String)
signal closed()

const RARITY_COLOR := {"common": Color(0.72, 0.72, 0.76), "rare": Color(0.45, 0.68, 1.0), "epic": Color(1.0, 0.82, 0.35)}
const OK_COLOR := Color(0.55, 1.0, 0.6)
const WARN_COLOR := Color(1.0, 0.7, 0.4)
const LOCKED_COLOR := Color(0.55, 0.55, 0.62)

var _entries: Array = []
var _selected: int = 0
var _title: String = "Recipe Cards"
var _message: String = ""
var _message_color: Color = OK_COLOR
var _style: Dictionary = {}
var _view_size: Vector2 = Vector2(1280, 720)
var _first_row: int = 0
## Click targets from the last build, by entry index, so tests and the mouse reach the same place.
var _row_nodes: Array = []
var _install_button: Button = null


## `entries`: RecipeInstaller.entries(); each may carry "rule_text" (String) the editor drew from its own formatters.
func open(entries: Array, style: Dictionary, view_size: Vector2, title: String, select_id: String = "") -> void:
	_entries = entries
	_style = style
	_view_size = view_size
	_title = title
	_selected = 0
	if select_id != "":
		for i in _entries.size():
			if str(_entries[i].get("id", "")) == select_id:
				_selected = i
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	## Over the grid cursor and the legend, which draw above ordinary siblings.
	z_index = 100
	_build()


func refresh(entries: Array, message: String = "", ok: bool = true) -> void:
	_entries = entries
	_selected = clampi(_selected, 0, maxi(0, _entries.size() - 1))
	_message = message
	_message_color = OK_COLOR if ok else WARN_COLOR
	_build()


func selected_id() -> String:
	if _selected < 0 or _selected >= _entries.size():
		return ""
	return str(_entries[_selected].get("id", ""))


func selected_entry() -> Dictionary:
	if _selected < 0 or _selected >= _entries.size():
		return {}
	return _entries[_selected]


func install_button() -> Button:
	return _install_button


func message_text() -> String:
	return _message


## True when the press was this overlay's.
func handle_input(event: InputEvent, nav: String = "") -> bool:
	if _entries.is_empty():
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
			_close()
			return true
		return false
	if nav == "ui_up":
		_move(-1)
		return true
	if nav == "ui_down":
		_move(1)
		return true
	if event.is_action_pressed("ui_accept") and not event.is_echo():
		_install_selected()
		return true
	if (event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_menu")) and not event.is_echo():
		_close()
		return true
	if event is InputEventKey and event.pressed and not event.is_echo() and event.keycode in [KEY_ESCAPE, KEY_G]:
		_close()
		return true
	return false


func _move(step: int) -> void:
	_selected = (_selected + step + _entries.size()) % _entries.size()
	_message = ""
	SoundManager.play_ui("menu_move")
	_build()


func _select(i: int) -> void:
	if i == _selected:
		return
	_selected = i
	_message = ""
	SoundManager.play_ui("menu_move")
	_build()


func _install_selected() -> void:
	var e := selected_entry()
	if e.is_empty():
		return
	install_requested.emit(str(e["id"]))


func _close() -> void:
	SoundManager.play_ui("menu_close")
	closed.emit()


func _k() -> float:
	return float(TextScale.scaled(100)) / 100.0


func _label(text: String, pos: Vector2, w: float, px: int, color: Color, wrap: bool = false) -> Label:
	var l := Label.new()
	var fs := TextScale.scaled(px)
	l.position = pos
	l.size = Vector2(w, 0)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", color)
	## Wrapped by hand: Label autowrap in this face ran past its width, and a card line must stay in the panel.
	l.text = text
	l.clip_text = not wrap
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	## Measured IN the tree: out of it a Label reads another face (the pixel face draws 2x wider).
	if wrap:
		l.text = _wrapped(l, text, w, fs)
	return l


## Greedy word wrap to `w` pixels in the label own font; paragraph breaks in `text` are kept.
func _wrapped(l: Label, text: String, w: float, fs: int) -> String:
	var font: Font = UiFont.of(l)
	if font == null:
		return text
	var out: Array[String] = []
	for para in text.split("\n"):
		var line := ""
		for word in para.split(" "):
			var trial := word if line == "" else line + " " + word
			if line != "" and font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
				out.append(line)
				line = word
			else:
				line = trial
		out.append(line)
	return "\n".join(out)


func _rect(pos: Vector2, sz: Vector2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = sz
	r.color = color
	add_child(r)
	return r


func _build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_row_nodes.clear()
	_install_button = null
	var k := _k()
	var text_col: Color = _style.get("text", Color.WHITE)
	var hi_text: Color = _style.get("highlight_text", Color.YELLOW)
	var hi_bg: Color = _style.get("highlight_bg", Color(0.3, 0.3, 0.5))
	_rect(Vector2.ZERO, _view_size, Color(0, 0, 0, 0.75))
	var pw := minf(_view_size.x - 48.0, 940.0 * k)
	var ph := _view_size.y - 72.0
	var origin := Vector2((_view_size.x - pw) / 2.0, (_view_size.y - ph) / 2.0 - 8.0)
	_rect(origin, Vector2(pw, ph), _style.get("bg", Color(0.1, 0.1, 0.2)))
	var bc: Color = _style.get("border", Color.WHITE)
	var bs: Color = _style.get("border_shadow", Color.GRAY)
	_rect(origin, Vector2(pw, 2), bc)
	_rect(origin, Vector2(2, ph), bc)
	_rect(origin + Vector2(0, ph - 2), Vector2(pw, 2), bs)
	_rect(origin + Vector2(pw - 2, 0), Vector2(2, ph), bs)
	var earned := RecipeInstaller.earned_count(_entries)
	_label("%s   %d/%d earned" % [_title, earned, _entries.size()], origin + Vector2(14, 8), pw - 28, 16, hi_text)

	## Left: the list.
	var list_x := origin.x + 12.0
	var list_w := minf(pw * 0.40, 330.0 * k)
	var step := 30.0 * k
	var list_top := origin.y + 40.0 * k
	var list_h := ph - 40.0 * k - 56.0 * k
	var visible_rows := maxi(1, int(list_h / step))
	if _selected < _first_row:
		_first_row = _selected
	elif _selected >= _first_row + visible_rows:
		_first_row = _selected - visible_rows + 1
	_first_row = clampi(_first_row, 0, maxi(0, _entries.size() - visible_rows))
	var y := list_top
	for i in range(_first_row, mini(_entries.size(), _first_row + visible_rows)):
		var e: Dictionary = _entries[i]
		var is_sel := i == _selected
		var row := ColorRect.new()
		row.position = Vector2(list_x, y)
		row.size = Vector2(list_w, step - 2.0)
		row.color = hi_bg if is_sel else Color(1, 1, 1, 0.04)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.gui_input.connect(_on_row_gui_input.bind(i))
		add_child(row)
		_row_nodes.append(row)
		var is_earned: bool = bool(e.get("earned", false))
		var rc: Color = RARITY_COLOR.get(str(e.get("rarity", "common")), RARITY_COLOR["common"]) if is_earned else LOCKED_COLOR
		_rect(Vector2(list_x + 4, y + 4 * k), Vector2(4 * k, step - 10.0 * k), rc)
		var nm: String = str(e.get("name", "")) if is_earned else "? ? ?"
		var status_w := 92.0 * k
		_label("%s %s" % ["▶" if is_sel else " ", nm], Vector2(list_x + 14, y + 3), list_w - status_w - 18, 14,
			hi_text if is_sel else (text_col if is_earned else LOCKED_COLOR))
		var st := ""
		var st_col := LOCKED_COLOR
		if is_earned and bool(e.get("installed", false)):
			st = "Installed"
			st_col = OK_COLOR
		elif is_earned:
			st = "Ready"
			st_col = hi_text
		else:
			st = "%d/%d" % [int(e.get("progress", 0)), int(e.get("threshold", 0))]
		var sl := _label(st, Vector2(list_x + list_w - status_w - 6, y + 3), status_w, 14, st_col)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		y += step
	if _entries.size() > visible_rows:
		_label("%d-%d of %d" % [_first_row + 1, mini(_entries.size(), _first_row + visible_rows), _entries.size()],
			Vector2(list_x, y + 2), list_w, 14, LOCKED_COLOR)

	## Right: the selected card.
	var dx := list_x + list_w + 18.0
	var dw := origin.x + pw - dx - 14.0
	var e := selected_entry()
	if not e.is_empty():
		var is_earned2: bool = bool(e.get("earned", false))
		var rarity := str(e.get("rarity", "common"))
		var rcol: Color = RARITY_COLOR.get(rarity, RARITY_COLOR["common"])
		var dy := list_top
		if is_earned2:
			var nl := _label(str(e.get("name", "")), Vector2(dx, dy), dw, 20, rcol)
			dy += 30.0 * k
			_label(rarity.capitalize(), Vector2(dx, dy), dw, 14, LOCKED_COLOR)
			dy += 22.0 * k
			var fl := _label("\"%s\"" % str(e.get("flavour", "")), Vector2(dx, dy), dw, 14, Color(0.65, 0.78, 0.65), true)
			dy += fl.get_minimum_size().y + 10.0 * k
			var ln := _label("Earned by: %s" % str(e.get("line", "")), Vector2(dx, dy), dw, 14, text_col, true)
			dy += ln.get_minimum_size().y + 10.0 * k
			_label("What it does", Vector2(dx, dy), dw, 14, LOCKED_COLOR)
			dy += 20.0 * k
			var rt := _label(str(e.get("rule_text", "")), Vector2(dx, dy), dw, 14, hi_text, true)
			dy += rt.get_minimum_size().y + 8.0 * k
		else:
			_label("? ? ?", Vector2(dx, dy), dw, 20, LOCKED_COLOR)
			dy += 30.0 * k
			_label("Locked", Vector2(dx, dy), dw, 14, LOCKED_COLOR)
			dy += 22.0 * k
			var hint := _label("Earn it by playing by hand: %s" % str(e.get("line", "")), Vector2(dx, dy), dw, 14, text_col, true)
			dy += hint.get_minimum_size().y + 10.0 * k
			## Pips, so how far along reads at a glance.
			var th := maxi(1, int(e.get("threshold", 1)))
			var pr := clampi(int(e.get("progress", 0)), 0, th)
			var pip := 12.0 * k
			for p in th:
				_rect(Vector2(dx + p * (pip + 4), dy), Vector2(pip, pip), OK_COLOR if p < pr else Color(1, 1, 1, 0.15))
			dy += pip + 6.0 * k
			_label("%d of %d" % [pr, th], Vector2(dx, dy), dw, 14, LOCKED_COLOR)

		## The Install button.
		var btn := Button.new()
		var label_text := ""
		var can := false
		if not is_earned2:
			label_text = "Locked"
		elif bool(e.get("installed", false)):
			label_text = "Installed (rule %d)" % (int(e.get("installed_row", 0)) + 1)
		elif not (e.get("missing", []) as Array).is_empty():
			label_text = "Needs %s" % ", ".join(e["missing"])
		else:
			label_text = "Install  (%s)" % InputProfileManager.hint_for_action("ui_accept")
			can = true
		btn.text = label_text
		btn.disabled = not can
		btn.focus_mode = Control.FOCUS_NONE
		btn.position = Vector2(dx, origin.y + ph - 54.0 * k - 40.0 * k)
		btn.size = Vector2(minf(dw, 300.0 * k), 36.0 * k)
		btn.add_theme_font_size_override("font_size", TextScale.scaled(14))
		btn.pressed.connect(_install_selected)
		add_child(btn)
		_install_button = btn
		if _message != "":
			var ml := _label(_message, Vector2(dx, btn.position.y - 4.0 * k - 40.0 * k), dw, 14, _message_color, true)
			ml.position.y = btn.position.y - ml.get_minimum_size().y - 6.0 * k
	_label("\u2191\u2193:Select   %s:Install   %s:Close   Click a card or Install" % [
		InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_cancel")],
		origin + Vector2(14, ph - 26.0 * k), pw - 28, 14, text_col.darkened(0.2))


func _on_row_gui_input(event: InputEvent, i: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_select(i)
