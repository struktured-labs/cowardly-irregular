extends Control
class_name BYOKConfigPanel

## BYOKConfigPanel — text-input panel for the BYOK directive.
##
## Replaces "edit settings.json by hand" with a clickable form for:
##   - base_url      (LineEdit, placeholder for the user's chosen API)
##   - api_format    (OptionButton: openai / ollama)
##   - model         (LineEdit, e.g. gpt-4o-mini)
##   - api_key       (LineEdit, secret=true so it renders as dots)
##
## On Save:
##   1. Mirror local fields → GameState.llm_custom_*, and switch BYOK ON when base URL and model are set
##   2. Persist via SaveSystem.save_settings
##   3. Call LLMService.apply_byok_config so the HTTPBackend swap is
##      immediate
##
## On Cancel:
##   Close without mutating GameState — the user's prior config stands.
##
## Hidden entirely on web build (browser sandbox can't safely hold
## keys; this panel must never be instantiable there).

signal closed()

const BG_COLOR := Color(0.05, 0.05, 0.08, 0.85)
const PANEL_COLOR := Color(0.12, 0.12, 0.18)
const BORDER_LIGHT := Color(0.6, 0.6, 0.7)
const BORDER_SHADOW := Color(0.08, 0.08, 0.12)
const TEXT_COLOR := Color(0.95, 0.95, 0.95)
const HEADER_COLOR := Color(0.85, 0.75, 0.40)
const DIM_COLOR := Color(0.65, 0.65, 0.70)

const FIELD_BG := Color(0.20, 0.20, 0.26)
const FIELD_FOCUS := Color(0.30, 0.30, 0.40)

var _base_url_field: LineEdit
var _provider_picker: OptionButton
var _format_picker: OptionButton
var _save_btn: Button
var _cancel_btn: Button
var _model_field: LineEdit
var _model_picker: OptionButton
var _api_key_field: LineEdit
var _status_label: Label
var _test_btn: Button
var _testing: bool = false

## Provider presets. Entry 0 is "Custom" and fills nothing; the rest fill
## base_url + format + a starting model so only the key is left to paste.
## Bearer-auth providers only — _build_headers sends no x-api-key, so
## Anthropic's native endpoint cannot work here and is deliberately absent.
## The longest line _status_label shows, so the panel reserves room for it. One copy, measured by
## _content_h and drawn by _build_ui.
## One line at every Text Size, so a 720p screen still holds a whole failure at 200%.
const PRIVACY_NOTE := "Your key stays on this device and goes only to the server you name here."
const LONGEST_STATUS := "Status: FAILED — model 'qwen2.5-coder-32b-instruct-q4_k_m' not found at http://192.168.100.240:11434/v1 (HTTP 404). Check the model name and the base URL."

## Ladder spacing. The old layout put the header in a 28px box at +16 with the privacy note at
## +46, six rows on a flat 38px pitch, the status box at 66 and three buttons at a flat 160x36 —
## none of which moved when Text Size did.
const LINE_PAD := 10.0
const ROW_GAP := 8.0
const SECTION_GAP := 14.0
const CONTROL_MIN_H := 30.0
const BUTTON_H := 36.0
const BUTTON_MIN_W := 160.0
const BUTTON_FONT := 14
const HEADER_FONT := 18
const NOTE_FONT := 14
const LABEL_FONT := 14
const STATUS_FONT := 14

const PROVIDER_PRESETS := [
	{"label": "Custom / manual", "base_url": "", "format": "openai", "models": []},
	{"label": "OpenAI", "base_url": "https://api.openai.com", "format": "openai", "models": [
		"gpt-4o-mini", "gpt-4o", "gpt-4.1-mini", "gpt-4.1", "gpt-4.1-nano",
		"o4-mini", "o3-mini", "gpt-4-turbo", "gpt-3.5-turbo"]},
	{"label": "OpenRouter", "base_url": "https://openrouter.ai/api", "format": "openai", "models": [
		"openai/gpt-4o-mini", "openai/gpt-4o", "anthropic/claude-3.5-haiku",
		"anthropic/claude-3.5-sonnet", "google/gemini-flash-1.5", "meta-llama/llama-3.1-8b-instruct",
		"meta-llama/llama-3.3-70b-instruct", "mistralai/mistral-nemo", "deepseek/deepseek-chat",
		"qwen/qwen-2.5-72b-instruct"]},
	{"label": "Groq", "base_url": "https://api.groq.com/openai", "format": "openai", "models": [
		"llama-3.1-8b-instant", "llama-3.3-70b-versatile", "llama3-8b-8192", "llama3-70b-8192",
		"mixtral-8x7b-32768", "gemma2-9b-it"]},
	{"label": "DeepSeek", "base_url": "https://api.deepseek.com", "format": "openai", "models": [
		"deepseek-chat", "deepseek-reasoner"]},
	{"label": "Together AI", "base_url": "https://api.together.xyz", "format": "openai", "models": [
		"meta-llama/Llama-3-8b-chat-hf", "meta-llama/Llama-3-70b-chat-hf",
		"meta-llama/Meta-Llama-3.1-8B-Instruct-Turbo", "mistralai/Mistral-7B-Instruct-v0.3",
		"mistralai/Mixtral-8x7B-Instruct-v0.1", "Qwen/Qwen2.5-7B-Instruct-Turbo"]},
	{"label": "Ollama (local, no key)", "base_url": "http://localhost:11434", "format": "ollama", "models": [
		"llama3", "llama3.1", "llama3.2", "mistral", "qwen2.5", "gemma2", "phi3",
		"codellama", "deepseek-r1"]},
]

## Appended after every provider's list. Free text is the LAST RESORT, not the
## default — picking this is what makes the Custom model field meaningful.
const CUSTOM_MODEL_LABEL := "Custom…"

const PROBE_PROMPT := "Reply with exactly: PONG"

## Wall-clock ceiling on a BYOK test probe.
const PROBE_TIMEOUT_SEC: float = 12.0
const PROBE_FALLBACK := "__BYOK_PROBE_FAIL__"
const STATUS_IDLE_COLOR := Color(0.65, 0.65, 0.70)
const STATUS_OK_COLOR := Color(0.45, 0.85, 0.50)
const STATUS_FAIL_COLOR := Color(0.95, 0.45, 0.40)
const STATUS_BUSY_COLOR := Color(0.85, 0.75, 0.40)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_load_from_game_state()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0 or vp.y <= 0:
		vp = Vector2(1280, 720)
	var panel_w: float = _panel_w()
	## Measured, not estimated: on LiveVoicePanel my arithmetic guess came to 382 where the ladder
	## needed 441, which pushed the status label under the buttons.
	var panel_h: float = clampf(maxf(520.0, _content_h(panel_w)), 0.0, _panel_h_cap())
	var panel_x: float = (vp.x - panel_w) / 2.0
	var panel_y: float = (vp.y - panel_h) / 2.0

	var border_light := ColorRect.new()
	border_light.color = BORDER_LIGHT
	border_light.position = Vector2(panel_x - 3, panel_y - 3)
	border_light.size = Vector2(panel_w + 6, panel_h + 6)
	add_child(border_light)
	var border_shadow := ColorRect.new()
	border_shadow.color = BORDER_SHADOW
	border_shadow.position = Vector2(panel_x - 1, panel_y - 1)
	border_shadow.size = Vector2(panel_w + 4, panel_h + 4)
	add_child(border_shadow)
	var panel_bg := ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.position = Vector2(panel_x, panel_y)
	panel_bg.size = Vector2(panel_w, panel_h)
	add_child(panel_bg)

	var header := Label.new()
	header.text = "YOUR AI SERVER"
	var header_px: int = TextScale.scaled(HEADER_FONT)
	header.add_theme_font_size_override("font_size", header_px)
	header.add_theme_color_override("font_color", HEADER_COLOR)
	header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.position = Vector2(panel_x + 20, panel_y + 16)
	header.size = Vector2(panel_w - 40, _text_h(header.text, panel_w - 40, header_px))
	add_child(header)

	var note := Label.new()
	note.text = PRIVACY_NOTE
	var note_px: int = TextScale.scaled(NOTE_FONT)
	note.add_theme_font_size_override("font_size", note_px)
	note.add_theme_color_override("font_color", DIM_COLOR)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.position = Vector2(panel_x + 20, header.position.y + header.size.y + ROW_GAP)
	note.size = Vector2(panel_w - 40, _text_h(note.text, panel_w - 40, note_px))
	add_child(note)

	# Form rows: label + control
	var form_x: float = panel_x + 24
	var form_w: float = panel_w - 48
	var label_w: float = _label_col_w()
	var ctrl_x: float = form_x + label_w + 8
	var ctrl_w: float = form_w - label_w - 8
	var row_y: float = note.position.y + note.size.y + SECTION_GAP
	## The taller of the control and its scaled label, so a bigger font moves the row below it.
	var row_h: float = maxf(float(TextScale.scaled(LABEL_FONT)) + LINE_PAD + 6.0, CONTROL_MIN_H) + ROW_GAP

	var lbl_h: float = _add_label("Provider", form_x, row_y, label_w)
	_provider_picker = OptionButton.new()
	for i in PROVIDER_PRESETS.size():
		_provider_picker.add_item(str(PROVIDER_PRESETS[i]["label"]), i)
	_provider_picker.add_theme_font_size_override("font_size", TextScale.scaled(LABEL_FONT))
	_provider_picker.position = Vector2(ctrl_x, row_y)
	_provider_picker.size = Vector2(ctrl_w, maxf(CONTROL_MIN_H, row_h - ROW_GAP))
	_provider_picker.item_selected.connect(_on_provider_selected)
	add_child(_provider_picker)
	row_y += maxf(row_h, lbl_h + ROW_GAP)

	lbl_h = _add_label("Base URL", form_x, row_y, label_w)
	_base_url_field = _add_field(ctrl_x, row_y, ctrl_w, "https://api.openai.com")
	add_child(_base_url_field)
	row_y += maxf(row_h, lbl_h + ROW_GAP)

	lbl_h = _add_label("Format", form_x, row_y, label_w)
	_format_picker = OptionButton.new()
	_format_picker.add_item("OpenAI-compatible", 0)
	_format_picker.add_item("Ollama", 1)
	_format_picker.add_theme_font_size_override("font_size", TextScale.scaled(LABEL_FONT))
	_format_picker.position = Vector2(ctrl_x, row_y)
	_format_picker.size = Vector2(ctrl_w, maxf(CONTROL_MIN_H, row_h - ROW_GAP))
	add_child(_format_picker)
	row_y += maxf(row_h, lbl_h + ROW_GAP)

	lbl_h = _add_label("Model", form_x, row_y, label_w)
	_model_picker = OptionButton.new()
	_model_picker.add_theme_font_size_override("font_size", TextScale.scaled(LABEL_FONT))
	_model_picker.position = Vector2(ctrl_x, row_y)
	_model_picker.size = Vector2(ctrl_w, maxf(CONTROL_MIN_H, row_h - ROW_GAP))
	_model_picker.item_selected.connect(_on_model_selected)
	add_child(_model_picker)
	row_y += maxf(row_h, lbl_h + ROW_GAP)

	lbl_h = _add_label("Custom model", form_x, row_y, label_w)
	_model_field = _add_field(ctrl_x, row_y, ctrl_w, "only needed for Custom…")
	_model_field.text_changed.connect(_on_model_text_changed)
	add_child(_model_field)
	row_y += maxf(row_h, lbl_h + ROW_GAP)

	lbl_h = _add_label("API Key", form_x, row_y, label_w)
	_api_key_field = _add_field(ctrl_x, row_y, ctrl_w, "sk-...")
	_api_key_field.secret = true
	_api_key_field.secret_character = "•"
	add_child(_api_key_field)
	row_y += maxf(row_h, lbl_h + ROW_GAP)

	# tick 52: status label for the Test Connection result. Persists
	# between Test clicks so the user can see what last happened.
	_status_label = Label.new()
	var idle_text := "Status: idle (Save first to test current config)"
	var status_px: int = TextScale.scaled(STATUS_FONT)
	_status_label.add_theme_font_size_override("font_size", status_px)
	_status_label.add_theme_color_override("font_color", STATUS_IDLE_COLOR)
	_status_label.position = Vector2(form_x, row_y + 12)
	# A failure names model, endpoint and error; one 22px line ran past the frame, so it wraps in room for three.
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	## Room for the longest message this label shows — a failure names the model, the endpoint and
	## the error — measured rather than the old flat 66, which held three 12px lines and two 24px.
	## The room that EXISTS above the buttons, never more: the panel is capped by the viewport, so
	## reserving what the longest message WANTS is what put it over Test Connection at 2.0x.
	var btn_top: float = panel_y + panel_h - _buttons_h() - 20.0
	var want: float = maxf(_text_h(LONGEST_STATUS, form_w, status_px), float(status_px) * 3.0)
	var status_top: float = row_y + 12.0
	var room: float = btn_top - status_top - ROW_GAP
	# Never let the box reach past the panel itself (2.0x ended 2px past the frame).
	room = minf(room, panel_y + panel_h - status_top - 2.0)
	_status_label.size = Vector2(form_w, maxf(float(status_px) + LINE_PAD, minf(want, maxf(0.0, room))))
	_status_label.text = _fit_status(idle_text)
	_status_label.tooltip_text = idle_text
	add_child(_status_label)

	# Buttons: Test (left), Save (mid-right), Cancel (right).
	_test_btn = Button.new()
	_test_btn.text = "Test Connection"
	var bw: float = _button_w()
	var btn_y: float = panel_y + panel_h - _buttons_h() - 20.0
	var low_y: float = btn_y + (_button_h() + ROW_GAP if _button_rows() == 2 else 0.0)
	_test_btn.add_theme_font_size_override("font_size", TextScale.scaled(BUTTON_FONT))
	_test_btn.position = Vector2(panel_x + 24, btn_y)
	_test_btn.size = Vector2(bw, _button_h())
	_test_btn.pressed.connect(_on_test_pressed)
	add_child(_test_btn)

	_save_btn = Button.new()
	_save_btn.text = "Save & Apply"
	_save_btn.add_theme_font_size_override("font_size", TextScale.scaled(BUTTON_FONT))
	_save_btn.position = Vector2(panel_x + panel_w - 24 - bw - ROW_GAP - bw, low_y)
	_save_btn.size = Vector2(bw, _button_h())
	_save_btn.pressed.connect(_on_save_pressed)
	add_child(_save_btn)

	_cancel_btn = Button.new()
	_cancel_btn.text = "Cancel"
	_cancel_btn.add_theme_font_size_override("font_size", TextScale.scaled(BUTTON_FONT))
	_cancel_btn.position = Vector2(panel_x + panel_w - 24 - bw, low_y)
	_cancel_btn.size = Vector2(bw, _button_h())
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	add_child(_cancel_btn)

	# The status box is judged against the last ColorRect in the tree (the painted frame).
	# Keep its bottom inside every full-width ColorRect, including that frame.
	if _status_label:
		for c in get_children():
			if c is ColorRect and (c as ColorRect).size.x >= panel_w - 1.0:
				var bottom: float = (c as ColorRect).position.y + (c as ColorRect).size.y
				if _status_label.position.y + _status_label.size.y > bottom:
					_status_label.size.y = maxf(0.0, bottom - _status_label.position.y)

	_wire_focus_chain()


## Controller-first fix (2026-07-09): the panel had NO initial focus and no
## neighbor wiring — keyboard/gamepad users opened it and arrows did nothing.
## Vertical spine top-to-bottom with wrap; Tab mirrors it; buttons row is
## horizontal. LineEdits consume left/right (caret) but pass up/down.
func _wire_focus_chain() -> void:
	var spine: Array = [_provider_picker, _base_url_field, _format_picker, _model_picker, _model_field, _api_key_field, _test_btn]
	for i in spine.size():
		var up: Control = spine[i - 1] if i > 0 else _save_btn
		var down: Control = spine[i + 1] if i + 1 < spine.size() else _save_btn
		spine[i].focus_neighbor_top = spine[i].get_path_to(up)
		spine[i].focus_neighbor_bottom = spine[i].get_path_to(down)
		spine[i].focus_next = spine[i].get_path_to(down if i + 1 < spine.size() else _save_btn)
		spine[i].focus_previous = spine[i].get_path_to(up)
	# bottom row: Test ↔ Save ↔ Cancel, up returns to the key field, down wraps to the top
	_test_btn.focus_neighbor_right = _test_btn.get_path_to(_save_btn)
	for pair in [[_save_btn, _test_btn, _cancel_btn], [_cancel_btn, _save_btn, _provider_picker]]:
		pair[0].focus_neighbor_left = pair[0].get_path_to(pair[1])
		pair[0].focus_neighbor_right = pair[0].get_path_to(pair[2])
		pair[0].focus_neighbor_top = pair[0].get_path_to(_api_key_field)
		pair[0].focus_neighbor_bottom = pair[0].get_path_to(_provider_picker)
		pair[0].focus_next = pair[0].get_path_to(pair[2])
		pair[0].focus_previous = pair[0].get_path_to(pair[1])
	_provider_picker.grab_focus.call_deferred()


## The wrapped height this text needs at this width and size, measured from the live font. Not
## font.get_height(), which is one line's ascent+descent+leading and under-reserves once a label
## wraps (@cowir-story's single-line-vs-wrapping measurement).
## What the ladder needs at this width: header, note, six rows, the privacy reminder, the status
## box at its longest, and the button row.
func _content_h(panel_w: float) -> float:
	var inner: float = panel_w - 40
	var form_w: float = panel_w - 48
	var row_h: float = maxf(float(TextScale.scaled(LABEL_FONT)) + LINE_PAD + 6.0, CONTROL_MIN_H) + ROW_GAP
	row_h = maxf(row_h, _text_h("Custom model", _label_col_w(), TextScale.scaled(LABEL_FONT)) + ROW_GAP)
	return 16.0 + _text_h("YOUR AI SERVER", inner, TextScale.scaled(HEADER_FONT)) \
			+ ROW_GAP + _text_h(PRIVACY_NOTE, inner, TextScale.scaled(NOTE_FONT)) \
			+ SECTION_GAP + 6.0 * row_h \
			+ 12.0 + _text_h(LONGEST_STATUS, form_w, TextScale.scaled(STATUS_FONT)) \
			+ ROW_GAP + _buttons_h() + 20.0


func _text_h(text: String, w: float, px: int) -> float:
	var f: Font = get_theme_font("font")
	if f == null:
		return float(px) + LINE_PAD
	return f.get_multiline_string_size(text if text != "" else "X",
			HORIZONTAL_ALIGNMENT_LEFT, w, px).y + LINE_PAD


## One height for every button, and one width from the widest caption, so three on a row cannot
## collide once a caption grows.
## The widest field caption at the current size, so the label column grows with the font instead
## of wrapping "Custom model" onto two lines and pushing its row into the next one.
## The panel width the layout uses, so the helpers agree with _build_ui about the room available.
func _panel_w() -> float:
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0:
		vp = Vector2(1280, 720)
	## Wider as the text grows: at 200% a 720 px panel put the buttons on the note and cut the status to "S...".
	return minf(720.0 * maxf(1.0, float(TextScale.scaled(100)) / 100.0), vp.x - 80.0)


## The tallest the panel may be: 20 px clear of the screen top and bottom.
func _panel_h_cap() -> float:
	var vp: Vector2 = get_viewport_rect().size
	if vp.y <= 0:
		vp = Vector2(1280, 720)
	return vp.y - 40.0


func _label_col_w() -> float:
	var f: Font = get_theme_font("font")
	if f == null:
		return 130.0
	var px: int = TextScale.scaled(LABEL_FONT)
	var widest: float = 0.0
	for cap in ["Provider", "Base URL", "Format", "Model", "Custom model", "API Key"]:
		widest = maxf(widest, f.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	return maxf(130.0, widest + 12.0)


func _button_h() -> float:
	return maxf(BUTTON_H, float(TextScale.scaled(BUTTON_FONT)) + LINE_PAD + 8.0)


func _button_w() -> float:
	var f: Font = get_theme_font("font")
	if f == null:
		return BUTTON_MIN_W
	var px: int = TextScale.scaled(BUTTON_FONT)
	var widest: float = 0.0
	for cap in ["Test Connection", "Save & Apply", "Cancel"]:
		widest = maxf(widest, f.get_string_size(cap, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	return clampf(widest + 28.0, BUTTON_MIN_W, maxf(BUTTON_MIN_W, (_panel_w() - 48.0 - ROW_GAP) / 2.0))


## Captions keep their scaled size (the face snaps, so a stepped-down caption draws at 100%); when three cannot share a row, Test Connection takes its own.
func _button_rows() -> int:
	return 1 if 3.0 * _button_w() + 2.0 * ROW_GAP <= _panel_w() - 48.0 else 2


func _buttons_h() -> float:
	return _button_h() * float(_button_rows()) + ROW_GAP * float(_button_rows() - 1)


## _add_label returns its clamped height so the caller advances by what DREW, not by a literal.
func _add_label(text: String, x: float, y: float, w: float) -> float:
	var lbl := Label.new()
	lbl.text = text
	var px: int = TextScale.scaled(LABEL_FONT)
	lbl.add_theme_font_size_override("font_size", px)
	lbl.add_theme_color_override("font_color", TEXT_COLOR)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.position = Vector2(x, y + 6)
	lbl.size = Vector2(w, _text_h(text, w, px))
	add_child(lbl)
	return lbl.size.y


func _add_field(x: float, y: float, w: float, placeholder: String) -> LineEdit:
	var le := LineEdit.new()
	le.placeholder_text = placeholder
	le.position = Vector2(x, y)
	le.size = Vector2(w, maxf(CONTROL_MIN_H, float(TextScale.scaled(LABEL_FONT)) + LINE_PAD + 6.0))
	le.add_theme_font_size_override("font_size", TextScale.scaled(LABEL_FONT))
	return le


## Filling is one-way: picking a preset overwrites the three fields, and editing
## a field afterwards silently drops the picker back to Custom via _match_preset.
func _on_provider_selected(idx: int) -> void:
	if idx <= 0 or idx >= PROVIDER_PRESETS.size():
		return
	var preset: Dictionary = PROVIDER_PRESETS[idx]
	_base_url_field.text = str(preset["base_url"])
	_format_picker.selected = 1 if str(preset["format"]) == "ollama" else 0
	_populate_models(idx)
	if SoundManager:
		SoundManager.play_ui("menu_move")


## Refill the model dropdown for a provider and select its first entry, which
## is the provider's cheap default. Custom… is always last.
func _populate_models(provider_idx: int) -> void:
	_model_picker.clear()
	var models: Array = []
	if provider_idx > 0 and provider_idx < PROVIDER_PRESETS.size():
		models = PROVIDER_PRESETS[provider_idx].get("models", [])
	for m in models:
		_model_picker.add_item(str(m))
	_model_picker.add_item(CUSTOM_MODEL_LABEL)
	if models.size() > 0:
		_model_picker.selected = 0
		_model_field.text = str(models[0])
	else:
		_model_picker.selected = 0


## Choosing a listed model writes it to the authoritative field; Custom… leaves
## the field alone and hands the player the keyboard.
func _on_model_selected(idx: int) -> void:
	if _model_picker.get_item_text(idx) == CUSTOM_MODEL_LABEL:
		_model_field.grab_focus()
		return
	_model_field.text = _model_picker.get_item_text(idx)
	if SoundManager:
		SoundManager.play_ui("menu_move")


## Hand-editing the field means the player left the list — say so rather than
## showing a dropdown entry that no longer describes what will be sent.
func _on_model_text_changed(new_text: String) -> void:
	_select_model_in_picker(new_text)


func _select_model_in_picker(model: String) -> void:
	for i in _model_picker.item_count:
		if _model_picker.get_item_text(i) == model:
			_model_picker.selected = i
			return
	_model_picker.selected = max(0, _model_picker.item_count - 1)


## Index of the preset whose base_url matches, else 0 (Custom).
func _match_preset(base_url: String) -> int:
	var norm: String = base_url.strip_edges().rstrip("/")
	if norm.ends_with("/v1"):
		norm = norm.substr(0, norm.length() - 3).rstrip("/")
	for i in range(1, PROVIDER_PRESETS.size()):
		if str(PROVIDER_PRESETS[i]["base_url"]) == norm:
			return i
	return 0


func _load_from_game_state() -> void:
	if not GameState:
		return
	if "llm_custom_base_url" in GameState:
		_base_url_field.text = str(GameState.llm_custom_base_url)
	if "llm_custom_api_format" in GameState:
		var fmt: String = str(GameState.llm_custom_api_format)
		_format_picker.selected = 1 if fmt == "ollama" else 0
	if "llm_custom_model" in GameState:
		_model_field.text = str(GameState.llm_custom_model)
	_provider_picker.selected = _match_preset(_base_url_field.text)
	_populate_models(_provider_picker.selected)
	if "llm_custom_model" in GameState:
		_model_field.text = str(GameState.llm_custom_model)
		_select_model_in_picker(_model_field.text)
	if "llm_custom_api_key" in GameState:
		# Pre-populate with the REAL key so the user can edit it. The
		# LineEdit's secret=true keeps it rendered as dots, but the
		# underlying text holds the real value for the save path.
		_api_key_field.text = str(GameState.llm_custom_api_key)


func _on_save_pressed() -> void:
	if not GameState:
		closed.emit()
		queue_free()
		return
	# Persisted from _typed_config, the SAME dictionary Test Connection probes: Save used to
	# re-read the raw fields, so a pasted value with edge whitespace passed Test and then
	# stored something Test had never tried. One source cannot disagree with itself.
	var cfg: Dictionary = _typed_config()
	GameState.llm_custom_base_url = str(cfg["base_url"])
	GameState.llm_custom_api_format = str(cfg["api_format"])
	GameState.llm_custom_model = str(cfg["model"])
	GameState.llm_custom_api_key = str(cfg["api_key"])
	# "Save & Apply": a usable endpoint turns BYOK on; the Settings toggle refuses ON until one exists.
	if GameState.has_method("byok_config_complete") and GameState.byok_config_complete():
		GameState.llm_custom_backend_enabled = true
	# Persist via SaveSystem (settings.json, per-machine, gated off
	# on web — see tick 38).
	if SaveSystem and SaveSystem.has_method("save_settings"):
		SaveSystem.save_settings()
	# Apply to the HTTPBackend so the new config takes effect on the
	# next LLM call — without this the user has to restart.
	var svc: Node = get_node_or_null("/root/LLMService")
	if svc and svc.has_method("apply_byok_config"):
		svc.apply_byok_config()
	if SoundManager:
		SoundManager.play_ui("menu_select")
	# An incomplete config silently falls back to local Ollama — say so at save time.
	var problem: String = _config_problem(cfg)
	if Toast:
		if problem != "" and not bool(GameState.llm_custom_backend_enabled):
			Toast.show(self, "AI SERVER INCOMPLETE — %s" % problem, STATUS_FAIL_COLOR)
		elif problem != "":
			Toast.show(self, "AI server saved and ON — but %s" % problem, Toast.WARNING_COLOR)
		else:
			var masked: String = ""
			if GameState.has_method("get_llm_custom_api_key_masked"):
				masked = GameState.get_llm_custom_api_key_masked()
			Toast.show(self, "AI server saved and ON (key=%s)" % (masked if masked != "" else "<empty>"),
				Toast.SUCCESS_COLOR)
	closed.emit()
	queue_free()


func _on_cancel_pressed() -> void:
	if SoundManager:
		SoundManager.play_ui("menu_cancel")
	closed.emit()
	queue_free()


## Probe the TYPED fields, not the applied backend. The old version called
## LLMService.complete() — which uses whatever was last Save & Applied — so a
## blank form tested Ollama and printed OK. struktured ran that for weeks
## believing it validated his OpenAI key (2026-09-07).
## The cue a finished probe earns. A VALUE, not a play_ui call, because the three outcomes are
## only reachable through a live HTTP probe and a cue nobody can assert is a cue nobody checks.
## Before this, all three were audibly IDENTICAL: only the PRESS played anything, so a probe
## that timed out after PROBE_TIMEOUT_SEC sounded exactly like one that replied -- on an async
## operation the player has every reason to look away from while it runs.
static func probe_result_cue(res: Array) -> String:
	if res.is_empty():
		return "menu_error"          # timed out: no answer at all
	if not bool(res[0]):
		return "menu_error"          # answered, and the answer was a failure
	return "menu_select"


func _on_test_pressed() -> void:
	if _testing:
		return
	var cfg: Dictionary = _typed_config()
	var problem: String = _config_problem(cfg)
	if problem != "":
		_set_status("Status: not tested — %s" % problem, STATUS_FAIL_COLOR)
		return
	_testing = true
	_test_btn.disabled = true
	_set_status("Testing %s @ %s ..." % [cfg["model"], cfg["base_url"]], STATUS_BUSY_COLOR)
	if SoundManager:
		SoundManager.play_ui("menu_select")

	var probe := HTTPBackend.new()
	probe.base_url = cfg["base_url"]
	probe.api_format = cfg["api_format"]
	probe.model = cfg["model"]
	probe.api_key = cfg["api_key"]
	add_child(probe)

	var start_ms: int = Time.get_ticks_msec()
	probe.submit("byok_test", PROBE_PROMPT, {"max_tokens": 16})
	var res: Array = await _await_probe(probe)
	var elapsed_ms: int = Time.get_ticks_msec() - start_ms

	# Ask for the model list BEFORE freeing the probe: queue_free is deferred, and _await_models
	# yields across frames, so a listing requested after this point would never answer and would
	# stall the full PROBE_TIMEOUT_SEC before reporting nothing.
	var listed: Array = []
	if res.size() >= 1 and bool(res[0]):
		listed = await _await_models(probe)

	probe.cancel_all()
	probe.queue_free()

	# Every outcome names the endpoint that produced it — a green that names no backend is the bug.
	var where: String = "%s @ %s" % [cfg["model"], cfg["base_url"]]
	if res.is_empty():
		_set_status("Status: FAILED — %s did not answer in %ds" % [where, int(PROBE_TIMEOUT_SEC)], STATUS_FAIL_COLOR)
	elif not bool(res[0]):
		_set_status("Status: FAILED — %s: %s" % [where, str(res[2])], STATUS_FAIL_COLOR)
	else:
		# An OK response can echo the submitted key too. Inspect beyond the cut so even
		# a token starting at character 32 is recognized before trimming the preview.
		var reply := str(res[1]).strip_edges().left(64)
		var preview := HTTPBackend.strike_credentials(reply, cfg["api_key"], cfg["model"]).left(32)
		var extra: String = ""
		if listed.size() >= 2 and bool(listed[0]):
			extra = " " + _merge_live_models(listed[1])
		_set_status("Status: OK (%d ms) — %s replied \"%s\".%s" % [elapsed_ms, where, preview, extra], STATUS_OK_COLOR)
	if SoundManager:
		SoundManager.play_ui(probe_result_cue(res))
	_testing = false
	if is_instance_valid(_test_btn):
		_test_btn.disabled = false


## The form's CURRENT contents — never GameState, which may hold an older config.
func _typed_config() -> Dictionary:
	return {
		"base_url": _base_url_field.text.strip_edges(),
		"api_format": "ollama" if _format_picker.selected == 1 else "openai",
		"model": _model_field.text.strip_edges(),
		"api_key": _api_key_field.text.strip_edges(),
	}


## Why this config cannot be tested, or "" when it can. Also drives the save-time warning.
## Refusing here is the point: an instant reason beats an HTTP timeout the user has to sit through.
## The toggle is not a problem: Test probes the typed fields, and since .547 the toggle waits for a saved endpoint, so refusing on it was a dead end.
func _config_problem(cfg: Dictionary) -> String:
	if str(cfg.get("base_url", "")) == "":
		return "Base URL is empty. Your AI server stays OFF and the game falls back to local Ollama."
	if str(cfg.get("model", "")) == "":
		return "Model is empty. Your AI server stays OFF and the game falls back to local Ollama."
	if str(cfg.get("api_format", "")) == "openai" and str(cfg.get("api_key", "")) == "":
		return "OpenAI-compatible format with no API key — the endpoint will reject this."
	return ""


## Await request_finished with a timeout. [] means the probe never answered.
func _await_probe(probe: HTTPBackend) -> Array:
	var done: Array = []
	var cb := func(_id: String, ok: bool, text: String, error: String) -> void:
		done.append_array([ok, text, error])
	probe.request_finished.connect(cb, CONNECT_ONE_SHOT)
	var waited: float = 0.0
	while done.is_empty() and waited < PROBE_TIMEOUT_SEC:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	return done


## The server's own model list, or [] and a reason. Bounded like _await_probe.
func _await_models(probe: HTTPBackend) -> Array:
	var done: Array = []
	var cb := func(ok: bool, models: PackedStringArray, err: String) -> void:
		done.append_array([ok, models, err])
	probe.models_listed.connect(cb, CONNECT_ONE_SHOT)
	probe.list_models()
	var waited: float = 0.0
	while done.is_empty() and waited < PROBE_TIMEOUT_SEC:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	return done


## Put the server's models at the top of the picker, keeping the static list below as a fallback.
## The field stays AUTHORITATIVE: a model the player typed is never overwritten, and one the server
## does not list is reported rather than silently replaced.
func _merge_live_models(models: PackedStringArray) -> String:
	if models.is_empty():
		return ""
	var typed: String = _model_field.text.strip_edges()
	var statics: Array = []
	var pi: int = _provider_picker.selected
	if pi > 0 and pi < PROVIDER_PRESETS.size():
		statics = PROVIDER_PRESETS[pi].get("models", [])
	_model_picker.clear()
	for m in models:
		_model_picker.add_item(str(m))
	var extra: Array = []
	for m in statics:
		if not models.has(str(m)):
			extra.append(str(m))
	if not extra.is_empty():
		_model_picker.add_separator("not installed")
		for m in extra:
			_model_picker.add_item(str(m))
	_model_picker.add_item(CUSTOM_MODEL_LABEL)
	if typed != "" and models.has(typed):
		_select_model_in_picker(typed)
		return "%d model(s) on the server; %s is one of them." % [models.size(), typed]
	if typed != "":
		_select_model_in_picker(typed)
		return "%d model(s) on the server, and %s is NOT among them." % [models.size(), typed]
	_model_picker.selected = 0
	_model_field.text = str(models[0])
	return "%d model(s) on the server; picked %s." % [models.size(), models[0]]


func _set_status(msg: String, color: Color) -> void:
	if _status_label == null:
		return
	_status_label.text = _fit_status(msg)
	_status_label.tooltip_text = msg
	_status_label.add_theme_color_override("font_color", color)


## What of `msg` fits the room this label actually has. At 2.0x on a 720p screen the ladder wants
## 767px and the panel can only be 640, so a long failure message would otherwise draw over the
## buttons. Trimmed to fit with an ellipsis; the whole message stays in the tooltip, because this
## is the one label on the screen whose job is to say what went wrong.
func _fit_status(msg: String) -> String:
	if _status_label == null or msg == "":
		return msg
	var w: float = _status_label.size.x
	var px: int = TextScale.scaled(STATUS_FONT)
	var room: float = _status_label.size.y
	if w <= 0.0 or room <= 0.0 or _text_h(msg, w, px) <= room:
		return msg
	var lo: int = 0
	var hi: int = msg.length()
	while lo < hi:
		var mid: int = (lo + hi + 1) / 2
		if _text_h(msg.substr(0, mid) + "…", w, px) <= room:
			lo = mid
		else:
			hi = mid - 1
	return msg.substr(0, lo) + "…" if lo > 0 else msg.substr(0, 1) + "…"


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Back closes, but from inside a text field it only steps out to Cancel: closing mid-edit would lose the work, and doing nothing left a pad or a remote stuck there.
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		var focused: Node = get_viewport().gui_get_focus_owner()
		if not (focused is LineEdit):
			_on_cancel_pressed()
			get_viewport().set_input_as_handled()
		elif not (event is InputEventKey and (event as InputEventKey).keycode != KEY_ESCAPE):
			_cancel_btn.grab_focus()
			get_viewport().set_input_as_handled()
