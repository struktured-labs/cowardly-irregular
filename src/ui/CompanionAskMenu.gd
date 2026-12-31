extends Control
class_name CompanionAskMenu

## The "Ask <companion>" picker: a short topic list and a speech box with his portrait. Topics and answers come from CompanionAsk.

signal closed()

const ACTION := "companion_ask"
const PANEL_W := 300.0
const ROW_H := 30.0
const BOX_MIN_H := 112.0
const PORTRAIT_PX := 80.0
const PAD := 14.0
const SIDE_MARGIN := 40.0
const TITLE_FONT := 18
const ROW_FONT := 14
const NAME_FONT := 14
const ANSWER_FONT := 14
const HINT_FONT := 14

const PANEL_BG := Color(0.06, 0.08, 0.14, 0.96)
const BOX_BG := Color(0.05, 0.05, 0.1, 0.96)
const NAME_COLOR := Color(1.0, 0.78, 0.4)
const TEXT_COLOR := Color(0.92, 0.92, 0.95)
const ROW_COLOR := Color(0.85, 0.9, 1.0)
const SELECTED_COLOR := Color(1.0, 0.95, 0.6)
const HINT_COLOR := Color(0.6, 0.7, 0.85)
const PORTRAIT_BG := Color(0.2, 0.1, 0.08)

## Set before add_child to pin anything CompanionAsk would otherwise read live (the party's jobs, a test's data).
var context: Dictionary = {}

var _topics: Array = []
var _selection: int = 0
var _row_nodes: Array = []
var _box: Control = null
var _box_bg: ColorRect = null
var _portrait: Control = null
var _name_label: Label = null
var _answer: Label = null
var _hint: Label = null
var _vp: Vector2 = Vector2(1280, 720)


## A length at the current Text Size; identity at 100%.
static func k(v: float) -> float:
	return roundf(v * float(TextScale.scaled(100)) / 100.0)


## His portrait, or null while the art has not landed (the box then draws a lettered plate).
static func portrait_texture() -> Texture2D:
	if not ResourceLoader.exists(CompanionData.PORTRAIT):
		return null
	return load(CompanionData.PORTRAIT) as Texture2D


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_vp = get_viewport_rect().size
	if _vp.x <= 0.0:
		_vp = Vector2(1280, 720)
	_topics = CompanionAsk.get_topics(context)
	_build_ui()
	_show_text(CompanionAsk.greeting(context))
	_highlight()
	PadCaptionRefresh.watch(self, _refresh_hint_for_pad)  # the hint names Ask and Close; re-derive it in place when the pad comes, goes or is rebound


func _set_hint_text(hint: Label) -> void:
	hint.text = "%s Ask   %s Close" % [InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("ui_cancel")]


## In place, then re-seated by _show_text with the answer already showing: _build_ui adds a second panel rather than replacing one.
func _refresh_hint_for_pad() -> void:
	if _hint == null or not is_instance_valid(_hint) or _hint.is_queued_for_deletion():
		return
	_set_hint_text(_hint)
	_show_text(_answer.text)


func topic_labels() -> Array:
	var out: Array = []
	for t in _topics:
		out.append(str(t["label"]))
	return out


func shown_text() -> String:
	return _answer.text if _answer != null else ""


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.position = Vector2.ZERO
	dim.size = _vp
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	var row_h := k(ROW_H)
	var pw := minf(k(PANEL_W), _vp.x - 2.0 * SIDE_MARGIN)
	var ph := k(48) + row_h * float(_topics.size()) + k(12)
	var panel: Control = RetroPanel.create_panel(int(pw), int(ph), PANEL_BG, RetroPanel.BORDER_LIGHT, RetroPanel.BORDER_SHADOW)
	panel.position = Vector2(SIDE_MARGIN, k(40))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	var title := Label.new()
	title.text = CompanionData.ask_label()
	title.add_theme_font_size_override("font_size", TextScale.scaled(TITLE_FONT))
	title.add_theme_color_override("font_color", NAME_COLOR)
	title.position = Vector2(k(PAD), k(10))
	panel.add_child(title)

	for i in _topics.size():
		var row := Label.new()
		row.add_theme_font_size_override("font_size", TextScale.scaled(read_px(ROW_FONT)))
		row.position = Vector2(k(PAD), k(44) + row_h * float(i))
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_entered.connect(_on_row_hover.bind(i))
		row.gui_input.connect(_on_row_gui_input.bind(i))
		panel.add_child(row)
		row.size = Vector2(pw - 2.0 * k(PAD), row_h)
		_row_nodes.append(row)

	_box = Control.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_box_bg = ColorRect.new()
	_box_bg.color = BOX_BG
	_box_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_box_bg)

	_portrait = _build_portrait()
	_portrait.position = Vector2(k(PAD), k(PAD))
	_box.add_child(_portrait)

	_name_label = Label.new()
	_name_label.text = CompanionData.DISPLAY_NAME
	_name_label.add_theme_font_size_override("font_size", TextScale.scaled(read_px(NAME_FONT)))
	_name_label.add_theme_color_override("font_color", NAME_COLOR)
	_name_label.position = Vector2(_text_left(), k(PAD) - 2.0)
	_box.add_child(_name_label)

	_answer = Label.new()
	_answer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_answer.add_theme_font_size_override("font_size", TextScale.scaled(read_px(ANSWER_FONT)))
	_answer.add_theme_color_override("font_color", TEXT_COLOR)
	_box.add_child(_answer)

	_hint = Label.new()
	_set_hint_text(_hint)
	_hint.add_theme_font_size_override("font_size", TextScale.scaled(read_px(HINT_FONT)))
	_hint.add_theme_color_override("font_color", HINT_COLOR)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_box.add_child(_hint)


func _build_portrait() -> Control:
	var px := k(PORTRAIT_PX)
	var frame := Control.new()
	frame.size = Vector2(px, px)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ColorRect.new()
	bg.color = PORTRAIT_BG
	bg.size = frame.size
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(bg)
	var tex := portrait_texture()
	if tex != null:
		var image := TextureRect.new()
		image.texture = tex
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		image.size = frame.size
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(image)
	else:
		var letter := Label.new()
		letter.text = CompanionData.DISPLAY_NAME.substr(0, 1)
		letter.add_theme_font_size_override("font_size", TextScale.scaled(28))
		letter.add_theme_color_override("font_color", NAME_COLOR)
		letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		frame.add_child(letter)
		letter.size = frame.size
	RetroPanel.add_border(frame, frame.size, RetroPanel.BORDER_LIGHT, RetroPanel.BORDER_SHADOW)
	return frame


## A size a player reads: never under the face's body step, so a nominal change cannot leave it at 1x.
static func read_px(base: int) -> int:
	return maxi(base, UiFont.body_px())


func _text_left() -> float:
	return k(PAD) * 2.0 + k(PORTRAIT_PX)


## Seats the speech box along the bottom edge, as tall as the wrapped answer needs.
func _show_text(text: String) -> void:
	var box_w := _vp.x - 2.0 * SIDE_MARGIN
	var text_w := box_w - _text_left() - k(PAD)
	_answer.text = text
	var name_h := _name_label.get_minimum_size().y
	var hint_h := _hint.get_minimum_size().y
	var font: Font = _answer.get_theme_font("font")
	var text_h: float = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, text_w,
		TextScale.scaled(read_px(ANSWER_FONT)), -1, WorldToast.BREAK_FLAGS).y
	_answer.position = Vector2(_text_left(), k(PAD) + name_h)
	_answer.size = Vector2(text_w, text_h)
	var box_h := maxf(maxf(k(BOX_MIN_H), k(PORTRAIT_PX) + 2.0 * k(PAD)), k(PAD) + name_h + text_h + hint_h + k(PAD))
	box_h = minf(box_h, _vp.y - 8.0)
	_box.position = Vector2(SIDE_MARGIN, _vp.y - box_h - k(16))
	_box.size = Vector2(box_w, box_h)
	_box_bg.size = _box.size
	_hint.position = Vector2(_text_left(), box_h - hint_h - k(6))
	_hint.size = Vector2(text_w, hint_h)
	for old in _box.get_children():
		if old.has_meta("ask_border"):
			old.queue_free()
	var before := _box.get_child_count()
	RetroPanel.add_border(_box, _box.size, RetroPanel.BORDER_LIGHT, RetroPanel.BORDER_SHADOW)
	for i in range(before, _box.get_child_count()):
		_box.get_child(i).set_meta("ask_border", true)


func _highlight() -> void:
	for i in _row_nodes.size():
		var row: Label = _row_nodes[i]
		row.text = ("▸ " if i == _selection else "  ") + str(_topics[i]["label"])
		row.add_theme_color_override("font_color", SELECTED_COLOR if i == _selection else ROW_COLOR)


func _nav_step(step: int) -> void:
	if _row_nodes.is_empty():
		return
	_selection = (_selection + step + _row_nodes.size()) % _row_nodes.size()
	_highlight()
	if SoundManager:
		SoundManager.play_ui("menu_move")


## Asks again each time, so a repeated press draws a fresh line from the pool.
func _ask_selected() -> void:
	if _selection < 0 or _selection >= _topics.size():
		return
	var id := str(_topics[_selection]["id"])
	for t in CompanionAsk.get_topics(context):
		if str(t["id"]) == id:
			_show_text(str(t["answer"]))
			break
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _on_row_hover(idx: int) -> void:
	if idx == _selection or idx < 0 or idx >= _row_nodes.size():
		return
	_selection = idx
	_highlight()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _on_row_gui_input(event: InputEvent, idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_selection = idx
		_highlight()
		_ask_selected()
		accept_event()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_close()
		get_viewport().set_input_as_handled()
		return
	var nav := MenuNav.step(event)
	if nav == "ui_up" or nav == "ui_down":
		_nav_step(-1 if nav == "ui_up" else 1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		_ask_selected()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or (InputMap.has_action(ACTION) and event.is_action_pressed(ACTION)):
		_close()
		get_viewport().set_input_as_handled()


func _close() -> void:
	if SoundManager:
		SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()
