extends Control

## What OK opens on a cell of the autogrind rule grid when a TV remote is all there is: it has no key for the comparison, the
## number, the profile or delete. Up/Down choose a row, Left/Right change it, OK is one step on, Back is done.
## The editor owns every change; this draws the rows and says which one was asked for.

signal stepped(id: String, dir: int)
signal done()

const FONT := 14
const PAD := 12.0
const ROW_GAP := 6.0
const HINT := "↑↓:Choose  ◀▶:Change  OK:Next  Back:Done"
const PANEL_BG := Color(0.08, 0.12, 0.09, 0.98)
const EDGE := Color(0.45, 0.65, 0.45)
const CHOSEN_BG := Color(0.25, 0.42, 0.28)
const TEXT := Color(0.92, 0.96, 0.92)
const CHOSEN_TEXT := Color(1.0, 1.0, 0.4)

## {"id": String, "label": String, "dial": bool} each; a dial row answers Left/Right.
var rows: Array = []
var selected: int = 0
var title: String = ""
## The cell it is about, in this control's own pixels: the panel never covers it while there is room above or below.
var beside := Rect2()
var panel: Panel = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)


## The same row stays chosen when the rows change under it (a condition with no number loses that row).
func show_rows(new_title: String, new_rows: Array) -> void:
	var was := chosen_id()
	title = new_title
	rows = new_rows
	selected = 0
	for i in rows.size():
		if str(rows[i]["id"]) == was:
			selected = i
	_draw_panel()


func chosen_id() -> String:
	return str(rows[selected]["id"]) if selected >= 0 and selected < rows.size() else ""


func _dial(dir: int) -> void:
	if bool(rows[selected]["dial"]):
		stepped.emit(chosen_id(), dir)
	else:
		SoundManager.play_ui("menu_error")


## One direction, from a press or from a hold.
func nav(action: String) -> void:
	if rows.is_empty():
		return
	match action:
		"ui_up", "ui_down":
			var was := selected
			selected = wrapi(selected + (-1 if action == "ui_up" else 1), 0, rows.size())
			MenuPaging.play_step_cue(was, selected)
			_draw_panel()
		"ui_left":
			_dial(-1)
		"ui_right":
			_dial(1)


func press(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("ui_cancel"):
		done.emit()
	elif event.is_action_pressed("ui_accept") and not rows.is_empty():
		stepped.emit(chosen_id(), 1)


func _line(text: String, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	panel.add_child(l)
	return l


func _draw_panel() -> void:
	if panel != null and is_instance_valid(panel):
		remove_child(panel)
		panel.queue_free()
	panel = Panel.new()
	var box := StyleBoxFlat.new()
	box.bg_color = PANEL_BG
	box.border_color = EDGE
	box.set_border_width_all(2)
	panel.add_theme_stylebox_override("panel", box)
	add_child(panel)
	var px: int = TextScale.scaled(FONT)
	var font: Font = panel.get_theme_font("font", "Label")
	var row_h: float = font.get_height(px) + ROW_GAP
	var texts: Array[String] = [title]
	for row in rows:
		texts.append(("◀ %s ▶" if bool(row["dial"]) else "%s") % str(row["label"]))
	texts.append(HINT)
	var widest := 0.0
	for t in texts:
		widest = maxf(widest, font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	panel.size = Vector2(widest + PAD * 2.0, row_h * texts.size() + PAD * 2.0)
	for i in texts.size():
		var y: float = PAD + row_h * i
		var chosen: bool = i == selected + 1
		if chosen:
			var bar := ColorRect.new()
			bar.color = CHOSEN_BG
			bar.position = Vector2(4.0, y - ROW_GAP * 0.5)
			bar.size = Vector2(panel.size.x - 8.0, row_h)
			panel.add_child(bar)
		var l := _line(texts[i], px, CHOSEN_TEXT if chosen else (EDGE if i == 0 or i == texts.size() - 1 else TEXT))
		l.position = Vector2(PAD, y)
	panel.position = _spot(panel.size)


## Under the cell, else above it, else wherever it fits whole.
func _spot(want: Vector2) -> Vector2:
	var view: Vector2 = size if size.x > 0.0 else get_viewport_rect().size
	var x: float = clampf(beside.position.x, 8.0, maxf(8.0, view.x - want.x - 8.0))
	var under: float = beside.end.y + 8.0
	if under + want.y <= view.y - 8.0:
		return Vector2(x, under)
	var over: float = beside.position.y - want.y - 8.0
	return Vector2(x, over if over >= 8.0 else maxf(8.0, view.y - want.y - 8.0))
