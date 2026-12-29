extends Control
class_name ControlsMenu

## Controls Menu - Button remapping submenu for SettingsMenu.
## Follows RetroPanel border style and SettingsMenu patterns.

signal closed()

## UI State
var selected_index: int = 0  # 0=profile row, 1-6=action rows, 7=reset, 8=test buttons
var _capturing: bool = false
var _capture_action: String = ""
var _capture_timer: float = 0.0
## ⛔ THE WALK'S ONLY TWO EXITS, named once. The status line used to advertise a PAD button as the
## skip -- and `_handle_mapping_input` records every InputEventJoypadButton as the binding, so
## pressing it BOUND that button instead of skipping. Same advertised-vs-actual class as the Repeat
## row and the grid refusals. The caption derives from these consts, so the handler and the text
## cannot drift apart.
const MAPPING_SKIP_KEY := KEY_X
const MAPPING_CANCEL_KEY := KEY_ESCAPE

## ⛔ THE WALK'S PAD-REACHABLE WAY OUT OF THE WHOLE WALK, AND IT CLAIMS NO BUTTON -- which is why it is a
## clock. `_handle_mapping_input` binds every pad button on press, so a RESERVED button would steal one
## from the mapping being captured; a deadline takes nothing and cannot collide. Skipping ONE control by
## pad is the hold (MAPPING_HOLD_SKIP_SEC, struktured's long-press ruling 2026-11-01), which steals
## nothing either: it undoes the binding its own press made.
##
## 🔑 MEASURED FROM THE LAST PROGRESS, NOT THE LAST INPUT, and that is the whole fix. A player
## working through the walk resets it on every binding and never sees it. A player whose presses are
## all REFUSED -- a duplicate token, or a pad with no control the prompt will accept -- keeps
## pressing and still gets out. Keyed to input, it would strand exactly the flailing player it
## exists for, which is the population the row hint says is most likely to be in here.
const MAPPING_IDLE_LIMIT := 30.0

## The warning shows only inside this tail, so a calm walk is not run against a visible clock.
const MAPPING_IDLE_WARN_AT := 10.0

## The pad's own skip (struktured, via cowir-main 2026-11-01: "long-press to skip"). It steals no
## button: a press still binds at once, and holding that button this long UNDOES the binding it just
## made, leaving the control skipped. A press that was refused (an already-bound button) skips the
## control it was refused for. The clock is `_process` delta, like the deadline, so tests drive it.
const MAPPING_HOLD_SKIP_SEC := 1.0

const CAPTURE_TIMEOUT = 5.0
var _testing: bool = false

## Node references
var _panel: Control
var _rows_clip: Control
var _rows_content: Control
var _row_top: Dictionary = {}  # row index -> top in RowsContent
var _row_hgt: Dictionary = {}  # row index -> its drawn height (a wrapped binding grows its own row)
var _scroll_px: float = 0.0
var _more_rows: Label
var _profile_label: Label
var _action_labels: Dictionary = {}  # action -> Label showing current button
var _highlight_refs: Array = []
var _capture_overlay: Control
var _test_overlay: Control
var _test_result_label: Label
var _conflict_label: Label
var _device_label: Label
var _flash_label: Label
var _footer_label: Label
var _flash_timer: float = 0.0

## Layout. Row indices were three hardcoded magic numbers (0/7/8) across _build_ui, _input and
## _activate_row — inserting a row meant editing all three in step or dispatching to the wrong
## one silently. The tail rows are DERIVED from REMAPPABLE_ACTIONS so they cannot drift.
const ROW_PROFILE := 0
const ROW_NINTENDO := 1
const ROW_HELP := 2
const ROW_ACTION_FIRST := 3
const ROW_HEIGHT = 32
## The row font at 100%; _row_font never fits below it at a larger Text Size.
const ROW_FONT_DEFAULT := 14
## The column header's own band, between the option rows and the action rows.
## The air between the action rows and Reset/Test/Map. Named because the row-height cap has to
## subtract it: it was a bare 8 in the loop and absent from the cap, so the cap over-budgeted by
## exactly 8px and the last row crossed the footer at 2.0x.
const ACTION_BLOCK_GAP := 8.0
const HEADER_BAND = 18
const ROW_START_Y = 48

var _row_reset: int = 0
var _row_test: int = 0
var _row_map_pad: int = 0
var _item_count: int = 0
# How to Play, while open; it owns input then, as it does over the title screen and F1.
var _help_overlay: Control = null

## SDL-mapping capture state. Separate from _capturing, which remaps ONE action to a button
## the player picks; this walks the whole pad to build a mapping SDL doesn't have.
var _mapping: RefCounted = null
var _mapping_overlay: Control = null
var _mapping_prompt: Label = null
var _mapping_status: Label = null
## Seconds since the walk last ADVANCED. Its own label, so the deadline cannot clobber the
## duplicate-input refusal that shares _mapping_status.
var _mapping_idle: float = 0.0
var _mapping_idle_label: Label = null
## The held pad button, the control its press bound ("" if refused) and the walk index it was pressed on.
var _mapping_hold_button: int = -1
var _mapping_hold_control: String = ""
var _mapping_hold_index: int = -1
var _mapping_hold_t: float = 0.0


func _compute_row_indices() -> void:
	_row_reset = ROW_ACTION_FIRST + InputProfileManager.REMAPPABLE_ACTIONS.size()
	_row_test = _row_reset + 1
	_row_map_pad = _row_test + 1
	_item_count = _row_map_pad + 1

## Style (matches SettingsMenu)
const BG_COLOR = Color(0.05, 0.05, 0.1, 0.95)
const PANEL_COLOR = Color(0.1, 0.1, 0.15)
const BORDER_LIGHT = RetroPanel.BORDER_LIGHT
const BORDER_SHADOW = RetroPanel.BORDER_SHADOW
const SELECTED_COLOR = Color(0.2, 0.3, 0.5)
const TEXT_COLOR = Color(1.0, 1.0, 1.0)
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)
const WARN_COLOR = Color(1.0, 0.45, 0.35)
const OPTION_SELECTED = Color(0.3, 0.5, 0.8)
const CAPTURE_BG = Color(0.0, 0.0, 0.0, 0.85)


func _ready() -> void:
	_build_ui()
	# A pad can appear, sleep or change MODE while this screen is open — an 8BitDo Ultimate 2
	# re-enumerates under a different product id per mode, which changes its GUID and can void
	# its mapping. Keep the readout honest rather than frozen at open-time.
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	PadCaptionRefresh.watch(self, _refresh_captions_for_pad)  # a profile cycle, a rebind and the Nintendo toggle move Confirm/Back too


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	refresh_device_label()
	refresh_footer()
	_refresh_test_close_hint()


## The captions that name Confirm/Back, re-derived in place: a rebuild would drop the selected row and any open overlay.
func _refresh_captions_for_pad() -> void:
	refresh_footer()
	_refresh_test_close_hint()
	_set_row_value(ROW_NINTENDO, _get_nintendo_display())


## Re-derive the footer when a pad arrives or leaves; deriving it once at open-time is half the job.
func refresh_footer() -> void:
	if _footer_label != null and is_instance_valid(_footer_label):
		_footer_label.text = _footer_text()
		if KeyLabel.tv_remote and is_instance_valid(_rows_content):
			_refresh_tv_columns()
			_relayout_rows()
			_scroll_to_selection()


## Keep the pad profile visible for editing. Only the read-only columns
## change when the player picks up the remote or switches back to a pad.
func _refresh_tv_columns() -> void:
	var remote := KeyLabel.remote_only()
	_rows_content.get_node("ColHeaderMouse").hide()
	_rows_content.get_node("ColHeaderKeyboard").text = "Remote" if remote else "Keyboard"
	for action in _action_labels:
		var row: Node = _action_labels[action].get_parent()
		row.get_node("MouseBinding").hide()
		var keys: String = InputProfileManager.get_action_key_label(action)
		if remote and action not in ["ui_accept", "ui_cancel", "ui_field_menu"]:
			keys = "—"
		row.get_node("KeyBinding").text = keys


## A column label must end inside its column: "R / RB / R1 (Right Shoulder)" ran into the Keyboard column. Sized after add_child
## (a detached Label measures at the default font), it WRAPS at its own Text Size and its row grows (`_fit_column_label`).
## Until 2026-11-25 it stepped the font down to 10px and trimmed with an ellipsis, which took any Text Size straight back off.
##
## Only ever UPWARD (a text size may not shrink a shipped box), which is why the factor is floored
## at 1.0 while the FONTS still scale below it: smaller text in unchanged boxes is correct.
## ⛔ THE TOP BAND IS DERIVED FROM THE TWO LABELS IN IT, not scaled from ROW_START_Y. Scaling the
## literal reserved 96px at 2.0x for a title and subtitle that end around 67, and those ~29 wasted
## pixels were the whole reason the last row still covered the footer after the rows themselves
## had been made to fit. Same shape as the footer band below: the space a band needs is the height
## of the text in it.
##
## maxf against the authored 30 and 48 keeps 100% rendering the shipped layout exactly -- and the
## subtitle's y HAD to become derived regardless: it was a bare 30 while the title above it scales,
## so at 2.0x a 36px title drew straight through it.
func _title_h() -> float:
	var fnt: Font = get_theme_font("font", "Label")
	return fnt.get_height(TextScale.scaled(18)) if fnt else 24.0


func _device_h() -> float:
	var fnt: Font = get_theme_font("font", "Label")
	return fnt.get_height(TextScale.scaled(14)) if fnt else 12.0


## ⛔ THE AUTHORED OFFSET SCALED, not the measured height stacked. Stacking `8 + get_height()` put
## the subtitle at 35 where the shipped layout has 30 -- a 3px shift at the DEFAULT setting, which
## is the regression my own F1 arm caught this morning in the other direction. The authored 30 sits
## INSIDE the title's line box on purpose (leading is not ink), so a height-derived stack can only
## over-reserve. Scaling keeps 100% exact and still clears the title at every larger step, which
## the guard asserts rather than this comment.
func _device_y() -> float:
	return 30.0 * _tf()


func _header_band_h() -> float:
	return maxf(float(HEADER_BAND) * _tf(), _device_h() + 2.0)


func _rows_top() -> float:
	return maxf(float(ROW_START_Y), _device_y() + _device_h() + 2.0)


## Every fixed overhead between the rows' top and the first bottom label, subtracted ONCE so the
## row-height cap and the layout cannot disagree about what space exists.
func _rows_avail() -> float:
	if not (_panel and is_instance_valid(_panel)):
		return 0.0
	return _flash_y(_panel.size.y) - _rows_top() - _header_band_h() - ACTION_BLOCK_GAP


func _tf() -> float:
	return maxf(1.0, float(TextScale.scaled(100)) / 100.0)


## The three binding columns, scaled. 160/110/120 are the authored widths.
func _col_w() -> Array:
	var f: float = _tf()
	return [160.0 * f, 110.0 * f, 120.0 * f]


## ⛔ PACKED, not scaled, and the authored layout is the f==1 case OF THIS ARITHMETIC rather than a
## separate branch: 12 + name, then 320 + 160 + 10 == 490 and 490 + 110 + 10 == 610, which are the
## literals this replaces. So 100% is reproduced by the same expression that widens 200%, and there
## is no second spelling to disagree with.
func _col_x() -> Array:
	var f: float = _tf()
	var w: Array = _col_w()
	var name_w: float = 0.0
	var fnt: Font = get_theme_font("font", "Label")
	if fnt:
		for action in InputProfileManager.REMAPPABLE_ACTIONS:
			name_w = maxf(name_w, fnt.get_string_size(str(InputProfileManager.ACTION_LABELS.get(action, action)),
				HORIZONTAL_ALIGNMENT_LEFT, -1, _row_font()).x)
	var x1: float = maxf(320.0, 12.0 + name_w + 20.0 * f)
	var x2: float = x1 + float(w[0]) + 10.0 * f
	var x3: float = x2 + float(w[1]) + 10.0 * f
	return [12.0, x1, x2, x3]


## The panel must contain the packed columns; 0.6 is the authored fraction and the floor.
func _panel_w_frac() -> float:
	var x: Array = _col_x()
	var w: Array = _col_w()
	var needed: float = float(x[3]) + float(w[2]) + 16.0
	if size.x <= 0.0:
		return 0.6
	return clampf(needed / size.x, 0.6, 0.96)


## Text grows with the setting and the row step follows its drawn line; the list scrolls when it outgrows the panel (main 26309).
func _row_font() -> int:
	return TextScale.scaled(ROW_FONT_DEFAULT)


func _row_h() -> int:
	var fnt: Font = get_theme_font("font", "Label")
	var line: float = fnt.get_height(_row_font()) if fnt else float(ROW_HEIGHT) - 8.0
	return int(maxf(float(ROW_HEIGHT), line + 8.0))


## ⛔ DERIVED FROM THE FOOTER, not scaled from 44. Scaling the literal reserved 88px at 2.0x for a
## two-line footer that draws ~60, and those 28 wasted pixels were enough to push the last row over
## the footer while the rows were ALREADY pinned at their 32 floor. The band a surface needs is the
## height of the text in it.
func _footer_line_h() -> float:
	var fnt: Font = get_theme_font("font", "Label")
	return fnt.get_height(TextScale.scaled(14)) if fnt else 12.0


func _bottom_gap() -> float:
	return maxf(44.0, _footer_line_h() * 3.0 + 12.0)


## The flash line is the topmost of the three stacked bottom labels, so it is what the rows must
## clear. One expression, read by both the label and the fit guard.
func _flash_y(panel_h: float) -> float:
	return panel_h - _bottom_gap() - _footer_line_h() * 2.0 - 8.0


## ⛔ THE PANEL GROWS IN HEIGHT TOO, for the same reason it grows in width: this screen does not
## scroll, so anything that does not fit is unreachable. Computed from the ROW_HEIGHT FLOOR rather
## than from _row_h(), which reads the panel back and would make this recursive.
func _panel_h_frac() -> float:
	if size.y <= 0.0:
		return 0.88
	var rows: int = ROW_ACTION_FIRST + InputProfileManager.REMAPPABLE_ACTIONS.size() + 3
	var needed: float = _rows_top() + float(rows) * maxf(float(ROW_HEIGHT), _device_h() + 8.0) \
		+ _header_band_h() + _bottom_gap() + _footer_line_h() * 2.0 + 16.0
	return clampf(needed / size.y, 0.88, 0.96)


## Wraps at its own Text Size inside its column and returns the wrapped height; its row grows to hold it (never shrink or trim).
func _fit_column_label(l: Label, width: float) -> float:
	l.set_meta("col_w", width)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.update_minimum_size()
	l.size = Vector2(width, l.size.y)
	## Measured from the font, not the Label's cached minimum: a rebind sets new text on a built label (row stayed 32).
	var fnt: Font = l.get_theme_font("font")
	var fs: int = l.get_theme_font_size("font_size")
	var line: float = fnt.get_height(fs)
	var lines: int = maxi(1, roundi(fnt.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, width, fs, -1,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y / line))
	var h: float = line * lines + float(l.get_theme_constant("line_spacing")) * (lines - 1)
	l.size = Vector2(width, h)
	l.update_minimum_size()
	return h


## A row is its authored height unless a wrapped binding needs more: 4 above and 4 below its text, as authored.
func _row_h_of(row: Control) -> float:
	var rh: float = float(_row_h())
	for c in row.get_children():
		if c is Label and c.has_meta("col_w"):
			rh = maxf(rh, (c as Label).position.y + _fit_column_label(c, float(c.get_meta("col_w"))) + 4.0)
	return rh


## Stacks the rows by their own heights; run after the build and whenever a binding's text changes.
func _relayout_rows() -> void:
	var y: float = 0.0
	for i in range(_highlight_refs.size()):
		var row: Control = _highlight_refs[i]
		if not (row and is_instance_valid(row)):
			continue
		if i == ROW_ACTION_FIRST:
			y += _header_band_h()
		if i == _row_reset:
			y += ACTION_BLOCK_GAP
		var rh: float = _row_h_of(row)
		row.position.y = y
		row.size.y = rh
		for c in row.get_children():
			if c is Button:
				(c as Button).size.y = rh
		_row_top[i] = y
		_row_hgt[i] = rh
		y += rh
		if i == ROW_HELP:
			y += HEADER_BAND * _tf()


	if _highlight_refs.size() > ROW_ACTION_FIRST and _highlight_refs[ROW_ACTION_FIRST]:
		var action_top: float = (_highlight_refs[ROW_ACTION_FIRST] as Control).position.y
		for n in ["ColHeaderAction", "ColHeaderGamepad", "ColHeaderKeyboard", "ColHeaderMouse"]:
			var hdr := _rows_content.get_node_or_null(n) as Label
			if hdr:
				hdr.position.y = action_top - _header_band_h()
				hdr.custom_minimum_size.y = _header_band_h()
				hdr.size.y = _header_band_h()


## A TV remote has only the arrows, OK and Back; a TV has no mouse at all.
const REMOTE_FOOTER := "↑↓: Select   ←→: Change   OK: Choose   Back: Close"
const MOUSE_CLAUSE := "     Mouse: LMB Click · RMB Back"


func _footer_text() -> String:
	if KeyLabel.remote_only():
		return REMOTE_FOOTER
	## Keys derived from the live InputMap: this line said "Z Confirm · X Back" after .555 swapped them to X/Z.
	var text := "%s     Keyboard: %s Confirm · %s Back · Enter Remap" % [
		_gamepad_column(),
		InputProfileManager.first_key_label("ui_accept", "X"),
		InputProfileManager.first_key_label("ui_cancel", "Z"),
	]
	return text if KeyLabel.tv_remote else text + MOUSE_CLAUSE


## Brevity when the family is knowable, completeness when it is not — and NEVER a guess: with no
## pad, face_glyph_for_index falls back to the xbox table, so a glyph here would be an Xbox answer
## printed unlabelled on the one screen a player opens to learn their buttons.
func _gamepad_column() -> String:
	var pads := RealPads.ids()
	if pads.is_empty():
		return "Gamepad: ←→ Profile · %s Remap · %s Back" % [
			InputProfileManager.get_action_button_label("ui_accept"),
			InputProfileManager.get_action_button_label("ui_cancel"),
		]
	var pad_name := RealPads.name_of(pads[0])
	return "Gamepad: ←→ Profile · %s Remap · %s Back" % [
		InputProfileManager.hint_for_action("ui_accept", pad_name),
		InputProfileManager.hint_for_action("ui_cancel", pad_name),
	]


## Pure text/severity decision, split out so it is testable without a physical pad attached.
## is_known == false means SDL has no mapping for this GUID, so Godot reports RAW device indices
## and every gamepad binding on this screen points at the wrong physical control.
## face_family/layout are optional so existing callers and their guards keep working; when
## supplied they name the RECOGNISED pad and show its printed face layout, which is the one
## thing a player can check against the controller in their hands.
func describe_pad_status(has_pad: bool, pad_name: String, is_known: bool, guid: String,
		face_family: String = "", layout: String = "") -> Dictionary:
	if not has_pad:
		return {"text": "No gamepad detected — keyboard bindings still apply", "warn": false}
	var ident := ""
	if face_family != "":
		ident = "  ·  %s layout   %s" % [face_family.capitalize(), layout]
	if is_known:
		return {"text": "%s — SDL mapping OK%s" % [pad_name, ident], "warn": false}
	# Points at the pre-existing F11 overlay rather than duplicating it. GamepadDiagnostic has shown
	# name/GUID/is_joy_known plus live button and axis reads since long before this readout existed —
	# the 2026-07-28 controller hunt was a DISCOVERABILITY failure as much as a diagnostic one, so the
	# one place a player looks when their pad misbehaves should name the deeper tool.
	return {
		"text": "%s — NO SDL MAPPING: the buttons below are WRONG for this pad (guid %s) · F11 for live button/axis readout" % [pad_name, guid],
		"warn": true,
	}


func refresh_device_label() -> void:
	if _device_label == null or not is_instance_valid(_device_label):
		return
	var pads := RealPads.ids()
	var has_pad := not pads.is_empty()
	var device: int = pads[0] if has_pad else -1
	var pad_name := Input.get_joy_name(device) if has_pad else ""
	var family := InputProfileManager.face_family_for_device(pad_name) if has_pad else ""
	var status := describe_pad_status(
		has_pad,
		pad_name,
		Input.is_joy_known(device) if has_pad else false,
		Input.get_joy_guid(device) if has_pad else "",
		family,
		InputProfileManager.face_layout_diagram(family) if has_pad else "",
	)
	_device_label.text = status["text"]
	_device_label.add_theme_color_override("font_color", WARN_COLOR if status["warn"] else DISABLED_COLOR)


func _build_ui() -> void:
	for child in get_children():
		child.queue_free()
	_highlight_refs.clear()
	_action_labels.clear()

	# Full screen background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Main panel
	_panel = Control.new()
	_panel.name = "Panel"
	_panel.position = Vector2((size.x - size.x * _panel_w_frac()) * 0.5, size.y * 0.1)
	## 0.80 until 2026-10-12: the field-menu row made eight remappable rows and the last one
	## ended 24px BELOW the conflict line. The footer lines are placed from the panel's bottom, so
	## growing the panel restores the gap without moving a single row.
	_panel.size = Vector2(size.x * _panel_w_frac(), size.y * _panel_h_frac())
	add_child(_panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(panel_bg)

	RetroPanel.add_border(_panel, _panel.size, BORDER_LIGHT, BORDER_SHADOW)

	# Title
	var title = Label.new()
	title.name = "Title"
	title.text = "CONTROLS"
	title.position = Vector2(16, 8)
	title.add_theme_font_size_override("font_size", TextScale.scaled(18))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	_panel.add_child(title)

	## Right end of the title line: which way more rows lie, shown only while the list is scrolled or cut off.
	_more_rows = Label.new()
	_more_rows.name = "MoreRows"
	_more_rows.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_more_rows.position = Vector2(_panel.size.x - 16.0 - 60.0 * _tf(), 8)
	_more_rows.size = Vector2(60.0 * _tf(), 0)
	_more_rows.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_more_rows.add_theme_color_override("font_color", TEXT_COLOR)
	_more_rows.visible = false
	_panel.add_child(_more_rows)

	# Subtitle carries LIVE DEVICE TRUTH rather than boilerplate. Nothing on screen used to say
	# whether SDL had a mapping for the attached pad, and unmapped every index below is a lie —
	# that absence is what made the 2026-07-25 controller hunt expensive.
	_device_label = Label.new()
	_device_label.name = "DeviceLabel"
	_device_label.position = Vector2(16, _device_y())
	_device_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_panel.add_child(_device_label)
	refresh_device_label()

	## The rows scroll inside a clipped window between the subtitle and the bottom band, so every row stays reachable at any Text Size.
	_rows_clip = Control.new()
	_rows_clip.name = "RowsClip"
	_rows_clip.clip_contents = true
	_rows_clip.position = Vector2(0, _rows_top())
	_rows_clip.size = Vector2(_panel.size.x, maxf(float(ROW_HEIGHT), _flash_y(_panel.size.y) - _rows_top() - 2.0))
	_rows_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	_panel.add_child(_rows_clip)
	_rows_content = Control.new()
	_rows_content.name = "RowsContent"
	_rows_content.mouse_filter = Control.MOUSE_FILTER_PASS
	_rows_clip.add_child(_rows_content)
	_row_top.clear()
	_row_hgt.clear()

	# Column header — only shown for the action rows so user knows what
	# the right-hand columns mean. Drawn just above the first action row.
	var xs: Array = _col_x()
	var ws: Array = _col_w()
	var col_widths: Array = [
		float(xs[1]) - float(xs[0]) - 8.0,
		float(ws[0]),
		float(ws[1]),
		float(ws[2]),
	]
	for pair in [["ColHeaderAction", "Action", 0], ["ColHeaderGamepad", "Gamepad", 1],
			["ColHeaderKeyboard", "Keyboard", 2], ["ColHeaderMouse", "Mouse", 3]]:
		var hdr := Label.new()
		hdr.name = str(pair[0])
		hdr.text = str(pair[1])
		var cw: float = maxf(40.0, float(col_widths[int(pair[2])]))
		hdr.position = Vector2(float(xs[int(pair[2])]), float(ROW_ACTION_FIRST * _row_h()) - _header_band_h())
		hdr.custom_minimum_size = Vector2(cw, _header_band_h())
		hdr.size = Vector2(cw, _header_band_h())
		hdr.clip_text = true
		hdr.add_theme_font_size_override("font_size", TextScale.scaled(14))
		hdr.add_theme_color_override("font_color", Color(0.55, 0.55, 0.65))
		_rows_content.add_child(hdr)

	# Build rows
	_compute_row_indices()
	var y: float = 0.0

	_add_row(ROW_PROFILE, y, "Profile", _get_profile_display(), true)
	y += _row_h()

	# Confirm sits on the EAST face when on — the SNES layout. Cycles like the profile row.
	_add_row(ROW_NINTENDO, y, "Nintendo Mode", _get_nintendo_display(), true)
	y += _row_h()

	# The full reference, reachable from inside the game. Sits here rather than only on the
	# title screen because that copy is unreachable once a session starts.
	_add_row(ROW_HELP, y, "How to Play", "View full reference", true)
	y += _row_h() + _header_band_h()

	var row_idx = ROW_ACTION_FIRST
	for action in InputProfileManager.REMAPPABLE_ACTIONS:
		var label_text = InputProfileManager.ACTION_LABELS.get(action, action)
		var btn_label = InputProfileManager.get_action_button_label(action)
		_add_row(row_idx, y, label_text, btn_label, false)
		_action_labels[action] = _highlight_refs[row_idx].get_meta("value_label")
		row_idx += 1
		y += _row_h()

	y += ACTION_BLOCK_GAP
	_add_row(_row_reset, y, "Reset to Default", "", false, true)
	y += _row_h()

	_add_row(_row_test, y, "Test Buttons", "", false, true)
	y += _row_h()

	_add_row(_row_map_pad, y, "Map This Pad", _map_pad_hint(), false, true)
	if KeyLabel.tv_remote:
		_refresh_tv_columns()
	_relayout_rows()

	# Conflict display
	_conflict_label = Label.new()
	_conflict_label.position = Vector2(16, _panel.size.y - _bottom_gap() - _footer_line_h())
	_conflict_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_conflict_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.3))
	_panel.add_child(_conflict_label)
	_update_conflict_display()

	# Flash message label (for "Switch to Custom" hint)
	_flash_label = Label.new()
	_flash_label.position = Vector2(16, _flash_y(_panel.size.y))
	_flash_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_flash_label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.3))
	_flash_label.visible = false
	_panel.add_child(_flash_label)

	# Footer — list ALL three input methods for transparency
	var footer = Label.new()
	_footer_label = footer
	footer.text = _footer_text()
	footer.position = Vector2(16, _panel.size.y - _bottom_gap())
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.max_lines_visible = 3
	footer.add_theme_font_size_override("font_size", TextScale.scaled(14))
	footer.add_theme_color_override("font_color", DISABLED_COLOR)
	_panel.add_child(footer)
	## Sized AFTER add_child (a detached Label clamps to its 16px-font minimum); wraps to two lines, since one cut the mouse hints off.
	footer.size = Vector2(_panel.size.x - 32, _footer_line_h() * 3.0 + 4.0)

	# Right-click to cancel
	MenuMouseHelper.add_right_click_cancel(bg, _close_menu)

	# Capture overlay (hidden)
	_build_capture_overlay()

	# Test overlay (hidden)
	_build_test_overlay()

	_update_selection()


func _add_row(index: int, y: float, label_text: String, value_text: String, is_profile: bool, is_action_btn: bool = false) -> void:
	var highlight = ColorRect.new()
	highlight.position = Vector2(8, y)
	highlight.size = Vector2(_panel.size.x - 16, _row_h())
	highlight.color = Color.TRANSPARENT
	highlight.name = "Row_%d" % index
	_rows_content.add_child(highlight)
	_row_top[index] = y
	_highlight_refs.append(highlight)

	var label = Label.new()
	label.text = label_text
	label.position = Vector2(12, 4)
	label.add_theme_font_size_override("font_size", _row_font())
	if is_action_btn:
		label.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	else:
		label.add_theme_color_override("font_color", TEXT_COLOR)
	highlight.add_child(label)

	if is_profile:
		var arrows_left = Label.new()
		arrows_left.text = "<"
		arrows_left.position = Vector2(200.0 * _tf(), 4)
		arrows_left.add_theme_font_size_override("font_size", TextScale.scaled(14))
		arrows_left.add_theme_color_override("font_color", Color.YELLOW)
		highlight.add_child(arrows_left)

		var value = Label.new()
		value.text = value_text
		value.position = Vector2(220.0 * _tf(), 4)
		value.add_theme_font_size_override("font_size", TextScale.scaled(14))
		value.add_theme_color_override("font_color", Color.YELLOW)
		value.name = "ValueLabel"
		highlight.add_child(value)
		highlight.set_meta("value_label", value)

		var arrows_right = Label.new()
		arrows_right.text = ">"
		## After the value's drawn end, never on it: Nintendo Mode's value ran past the authored 420 at 100% (census 116c3b8a8).
		var value_end: float = 220.0 * _tf() + value.get_theme_font("font").get_string_size(value_text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(14)).x + 8.0 * _tf()
		arrows_right.position = Vector2(maxf(420.0 * _tf(), value_end), 4)
		arrows_right.add_theme_font_size_override("font_size", TextScale.scaled(14))
		arrows_right.add_theme_color_override("font_color", Color.YELLOW)
		highlight.add_child(arrows_right)
	elif not is_action_btn and value_text != "":
		# Dots + gamepad button label
		var dots = Label.new()
		dots.text = ".".repeat(120)
		dots.clip_text = true
		dots.add_theme_font_size_override("font_size", TextScale.scaled(14))
		dots.add_theme_color_override("font_color", Color(0.3, 0.3, 0.4))
		highlight.add_child(dots)
		# Runs from the end of the measured name to the binding column (it used to guess 9px a letter and stop short).
		var name_end: float = 12.0 + label.get_theme_font("font").get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, _row_font()).x + 8.0
		dots.position = Vector2(name_end, 6)
		dots.size = Vector2(maxf(0.0, _col_x()[1] - 8.0 - name_end), dots.size.y)

		var value = Label.new()
		value.text = value_text
		value.position = Vector2(_col_x()[1], 4)
		value.size = Vector2(_col_w()[0], _row_h() - 8)
		value.add_theme_font_size_override("font_size", TextScale.scaled(14))
		value.add_theme_color_override("font_color", OPTION_SELECTED)
		value.name = "ValueLabel"
		highlight.add_child(value)
		_fit_column_label(value, _col_w()[0])
		highlight.set_meta("value_label", value)

		# Profile, Nintendo Mode and How to Play sit above the actions, so the offset is ROW_ACTION_FIRST.
		var action_idx: int = index - ROW_ACTION_FIRST
		if action_idx >= 0 and action_idx < InputProfileManager.REMAPPABLE_ACTIONS.size():
			var action_id: String = InputProfileManager.REMAPPABLE_ACTIONS[action_idx]
			var kb_label_text := InputProfileManager.get_action_key_label(action_id)
			var kb_label = Label.new()
			kb_label.name = "KeyBinding"
			kb_label.text = kb_label_text
			kb_label.position = Vector2(_col_x()[2], 4)
			kb_label.size = Vector2(_col_w()[1], _row_h() - 8)
			kb_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			# Slightly muted color since it's not remappable here
			kb_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.95))
			highlight.add_child(kb_label)
			_fit_column_label(kb_label, _col_w()[1])

			var mouse_label_text := InputProfileManager.get_action_mouse_label(action_id)
			var mouse_label = Label.new()
			mouse_label.name = "MouseBinding"
			mouse_label.text = mouse_label_text
			mouse_label.position = Vector2(_col_x()[3], 4)
			mouse_label.size = Vector2(_col_w()[2], _row_h() - 8)
			mouse_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			mouse_label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.95))
			highlight.add_child(mouse_label)
			_fit_column_label(mouse_label, _col_w()[2])

	# Mouse support
	## The HIT AREA reads the same height as the drawn row -- two spellings here would land a
	## click on a different row than the one under the pointer at larger Text Sizes.
	MenuMouseHelper.make_clickable(highlight, index, _panel.size.x - 16, _row_h(),
		_on_row_click.bind(index), _on_row_hover.bind(index))


func _build_capture_overlay() -> void:
	_capture_overlay = Control.new()
	_capture_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_capture_overlay.visible = false
	_capture_overlay.z_index = 10
	add_child(_capture_overlay)

	var overlay_bg = ColorRect.new()
	overlay_bg.color = CAPTURE_BG
	overlay_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_capture_overlay.add_child(overlay_bg)

	var box = ColorRect.new()
	box.color = PANEL_COLOR
	box.position = Vector2(size.x * 0.25, size.y * 0.35)
	box.size = Vector2(size.x * 0.5, size.y * 0.3)
	box.name = "CaptureBox"
	_capture_overlay.add_child(box)

	RetroPanel.add_border(box, box.size, BORDER_LIGHT, BORDER_SHADOW)

	var prompt = Label.new()
	prompt.text = "Press a gamepad button..."
	prompt.position = Vector2(20, 30)
	prompt.add_theme_font_size_override("font_size", TextScale.scaled(16))
	prompt.add_theme_color_override("font_color", Color.YELLOW)
	prompt.name = "CapturePrompt"
	prompt.set_meta("stack_y", 30.0)
	box.add_child(prompt)

	var hint = Label.new()
	hint.text = _capture_cancel_hint()
	hint.name = "CaptureHint"
	hint.position = Vector2(20, 60)
	hint.set_meta("stack_y", 60.0)
	hint.add_theme_font_size_override("font_size", TextScale.scaled(14))
	hint.add_theme_color_override("font_color", DISABLED_COLOR)
	box.add_child(hint)

	var timer_label = Label.new()
	timer_label.text = "5.0s"
	timer_label.position = Vector2(20, 90)
	timer_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	timer_label.add_theme_color_override("font_color", TEXT_COLOR)
	timer_label.name = "TimerLabel"
	timer_label.set_meta("stack_y", 90.0)
	box.add_child(timer_label)
	box.set_meta("base_size", box.size)
	_restack_box(box)


func _build_test_overlay() -> void:
	_test_overlay = Control.new()
	_test_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_test_overlay.visible = false
	_test_overlay.z_index = 10
	add_child(_test_overlay)

	var overlay_bg = ColorRect.new()
	overlay_bg.color = CAPTURE_BG
	overlay_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_test_overlay.add_child(overlay_bg)

	var box = ColorRect.new()
	box.color = PANEL_COLOR
	box.position = Vector2(size.x * 0.2, size.y * 0.25)
	box.size = Vector2(size.x * 0.6, size.y * 0.5)
	box.name = "TestBox"
	_test_overlay.add_child(box)

	RetroPanel.add_border(box, box.size, BORDER_LIGHT, BORDER_SHADOW)

	var title = Label.new()
	title.text = "BUTTON TEST"
	title.position = Vector2(20, 16)
	title.set_meta("stack_y", 16.0)
	title.add_theme_font_size_override("font_size", TextScale.scaled(18))
	title.add_theme_color_override("font_color", Color.YELLOW)
	box.add_child(title)

	var prompt = Label.new()
	prompt.text = "Press any gamepad button..."
	prompt.position = Vector2(20, 52)
	prompt.add_theme_font_size_override("font_size", TextScale.scaled(14))
	prompt.add_theme_color_override("font_color", TEXT_COLOR)
	prompt.name = "TestPrompt"
	prompt.set_meta("stack_y", 52.0)
	box.add_child(prompt)

	_test_result_label = Label.new()
	_test_result_label.text = ""
	_test_result_label.position = Vector2(20, 90)
	_test_result_label.add_theme_font_size_override("font_size", TextScale.scaled(22))
	_test_result_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
	_test_result_label.name = "TestResult"
	_test_result_label.set_meta("stack_y", 90.0)
	box.add_child(_test_result_label)

	var raw_label = Label.new()
	raw_label.text = ""
	raw_label.position = Vector2(20, 126)
	raw_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	raw_label.add_theme_color_override("font_color", DISABLED_COLOR)
	raw_label.name = "TestRaw"
	raw_label.set_meta("stack_y", 126.0)
	box.add_child(raw_label)

	var hint = Label.new()
	## Cancel, not a frozen south-face index. Re-derived in _start_test: toggling the face
	## convention while this menu is open moves Cancel, and a caption baked here would not.
	hint.name = "TestCloseHint"
	hint.text = _test_close_hint()
	hint.position = Vector2(20, box.size.y - 36)
	hint.set_meta("stack_foot", 36.0)
	hint.add_theme_font_size_override("font_size", TextScale.scaled(14))
	hint.add_theme_color_override("font_color", DISABLED_COLOR)
	box.add_child(hint)
	box.set_meta("base_size", box.size)
	_restack_box(box)


## A line's height wrapped to `width`, measured from its font (a Label's cached minimum lags a text change).
func _wrapped_h(l: Label, width: float) -> float:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.update_minimum_size()
	l.size = Vector2(width, l.size.y)
	var fnt: Font = l.get_theme_font("font")
	var fs: int = l.get_theme_font_size("font_size")
	var line: float = fnt.get_height(fs)
	var lines: int = maxi(1, roundi(fnt.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, width, fs, -1,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y / line))
	var h: float = line * lines + float(l.get_theme_constant("line_spacing")) * (lines - 1)
	l.size = Vector2(width, h)
	return h


## Stacks an overlay box's lines under each other by their drawn height (authored y is the floor, so 100% stays as built),
## keeps the foot line last, and grows the box and its border to hold them, never off screen. Run after any text change.
func _restack_box(box: Control) -> void:
	if box == null or not is_instance_valid(box) or not box.has_meta("base_size"):
		return
	var base: Vector2 = box.get_meta("base_size")
	var inner: float = base.x - 40.0
	var bottom: float = 0.0
	var foot: Label = null
	for c in box.get_children():
		if not (c is Label and (c.has_meta("stack_y") or c.has_meta("stack_foot"))):
			continue
		if c.has_meta("stack_foot"):
			foot = c
			continue
		var lh: float = _wrapped_h(c, inner)
		c.position.y = maxf(float(c.get_meta("stack_y")), bottom + 4.0 if bottom > 0.0 else 0.0)
		bottom = c.position.y + lh
	var want_h: float = maxf(base.y, bottom + 12.0)
	if foot:
		var fh: float = _wrapped_h(foot, inner)
		foot.position.y = maxf(base.y - float(foot.get_meta("stack_foot")), bottom + 8.0)
		want_h = maxf(want_h, foot.position.y + fh + 12.0)
	var want_w: float = base.x
	# If the stacked height would leave a 720p screen, widen the box so the same
	# words wrap to fewer lines, then cap to the screen and clip any remainder.
	if size.y > 0.0 and want_h > size.y - 16.0 and size.x > base.x + 8.0:
		want_w = minf(size.x - 16.0, maxf(base.x, size.x - 16.0))
		inner = want_w - 40.0
		bottom = 0.0
		for c in box.get_children():
			if not (c is Label and (c.has_meta("stack_y") or c.has_meta("stack_foot"))):
				continue
			if c.has_meta("stack_foot"):
				continue
			var lh2: float = _wrapped_h(c, inner)
			(c as Control).size.x = inner
			c.position.y = maxf(float(c.get_meta("stack_y")), bottom + 4.0 if bottom > 0.0 else 0.0)
			bottom = c.position.y + lh2
		want_h = maxf(base.y, bottom + 12.0)
		if foot:
			var fh2: float = _wrapped_h(foot, inner)
			(foot as Control).size.x = inner
			foot.position.y = maxf(base.y - float(foot.get_meta("stack_foot")), bottom + 8.0)
			want_h = maxf(want_h, foot.position.y + fh2 + 12.0)
	if size.y > 0.0:
		want_h = minf(want_h, maxf(base.y, size.y - 16.0))
	if absf(want_h - box.size.y) < 0.5 and absf(want_w - box.size.x) < 0.5:
		return
	box.size = Vector2(want_w, want_h)
	if size.y > 0.0 and box.position.y + want_h > size.y - 8.0:
		box.position.y = maxf(8.0, size.y - 8.0 - want_h)
	box.clip_contents = true
	for c in box.get_children():
		if c is ColorRect:
			box.remove_child(c)
			c.queue_free()
	RetroPanel.add_border(box, box.size, BORDER_LIGHT, BORDER_SHADOW)


## ⛔ THREE PAD-ONLY FLOWS ON THIS SCREEN AND ONLY ONE GUARDED. _start_pad_mapping already refuses
## with "Connect a pad first"; remap-capture and Test Buttons did not, so a keyboard player on a
## screen that ALREADY SAYS "No gamepad detected" could open "press a button…" and a button tester,
## both of which only ever answer to InputEventJoypadButton. Both are escapable (Esc/X, and capture
## times out in 5s) — this is not a lock, it is being offered a control you do not have, which is
## the same thing this lane spent .308-.338 removing from captions.
func _needs_a_pad(message: String) -> bool:
	if not RealPads.none():
		return false
	_show_flash(message)
	if SoundManager:
		SoundManager.play_ui("menu_move")
	return true


func _test_close_hint(device_name: String = "") -> String:
	return KeyLabel.on_tv("%s / Escape to close" % InputProfileManager.hint_for_action("ui_cancel", device_name))


func _refresh_test_close_hint() -> void:
	if _test_overlay == null or not is_instance_valid(_test_overlay):
		return
	var hint := _test_overlay.get_node_or_null("TestBox/TestCloseHint")
	if hint:
		hint.text = _test_close_hint()
	_restack_box(_test_overlay.get_node_or_null("TestBox"))


func _start_test() -> void:
	if _needs_a_pad("Connect a controller to test its buttons"):
		return
	_testing = true
	_refresh_test_close_hint()
	_test_overlay.visible = true
	var result = _test_overlay.get_node_or_null("TestBox/TestResult")
	if result:
		result.text = ""
	var raw = _test_overlay.get_node_or_null("TestBox/TestRaw")
	if raw:
		raw.text = ""
	_restack_box(_test_overlay.get_node_or_null("TestBox"))
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _stop_test() -> void:
	_testing = false
	_test_overlay.visible = false
	if SoundManager:
		SoundManager.play_ui("menu_close")


func _handle_test_input(event: InputEvent) -> void:
	# Close on Cancel, wherever it is bound. Index 0 is Cancel only in Nintendo mode; with the
	# Xbox/PlayStation convention, or after a rebind, it is a different button — and the caption
	# above names ui_cancel, so closing on the south face dismissed Confirm and ignored Cancel.
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		_stop_test()
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed:
		return

	if event is InputEventJoypadButton and event.pressed:
		var btn = event.button_index
		var label_str = InputProfileManager.get_button_label(btn)
		var result = _test_overlay.get_node_or_null("TestBox/TestResult")
		if result:
			result.text = "Button %d: %s" % [btn, label_str]
		var raw = _test_overlay.get_node_or_null("TestBox/TestRaw")
		if raw:
			# Show which action this maps to in the active profile, if any
			var mapped_actions = []
			## ⛔ ASKS WHAT IS BOUND, NOT WHAT THE TABLE STORES. `btn` is the PHYSICAL button the
			## player just pressed; the profile table holds PRE-convention indices, so with the
			## Xbox/PlayStation convention on this overlay named the wrong action for Confirm and
			## Cancel — on the screen whose entire job is telling the player what a button does.
			var bindings = InputProfileManager.get_profile_bindings(InputProfileManager.active_profile)
			for action in bindings:
				if btn in InputProfileManager.get_current_button_indices(action):
					var action_label = InputProfileManager.ACTION_LABELS.get(action, action)
					mapped_actions.append(action_label)
			if mapped_actions.is_empty():
				raw.text = "(no action mapped)"
			else:
				raw.text = "Mapped to: %s" % " / ".join(mapped_actions)
		_restack_box(_test_overlay.get_node_or_null("TestBox"))

		get_viewport().set_input_as_handled()
		return

	if event is InputEventJoypadMotion or event is InputEventKey:
		get_viewport().set_input_as_handled()


func _get_profile_display() -> String:
	return InputProfileManager.active_profile


func _update_selection() -> void:
	for i in range(_highlight_refs.size()):
		_highlight_refs[i].color = SELECTED_COLOR if i == selected_index else Color.TRANSPARENT
	_scroll_to_selection()


## Moves the window only when the selection would leave it (MenuScroll's rule, in pixels: the header band makes rows uneven).
func _scroll_to_selection() -> void:
	if not (_rows_clip and is_instance_valid(_rows_clip) and _row_top.has(selected_index)):
		return
	var top: float = float(_row_top[selected_index])
	if selected_index == ROW_ACTION_FIRST:
		top -= float(HEADER_BAND) * _tf()  # the column header comes into view with its first row
	var bottom: float = float(_row_top[selected_index]) + float(_row_hgt.get(selected_index, _row_h()))
	var view: float = _rows_clip.size.y
	if top < _scroll_px:
		_scroll_px = top
	elif bottom > _scroll_px + view:
		_scroll_px = bottom - view
	_scroll_px = clampf(_scroll_px, 0.0, maxf(0.0, rows_content_height() - view))
	_rows_content.position.y = -_scroll_px
	_refresh_more_rows()


## ▲ when rows are hidden above the window, ▼ when below; hidden when every row is in view.
func _refresh_more_rows() -> void:
	if not (_more_rows and is_instance_valid(_more_rows)):
		return
	var above: bool = _scroll_px > 0.5
	var below: bool = _scroll_px + _rows_clip.size.y < rows_content_height() - 0.5
	_more_rows.text = ("▲" if above else "") + ("▼" if below else "")
	_more_rows.visible = above or below


## Height of the whole row list, from the last row's top.
func rows_content_height() -> float:
	var h: float = 0.0
	for k in _row_top:
		h = maxf(h, float(_row_top[k]) + float(_row_hgt.get(k, _row_h())))
	return h


func _update_all_labels() -> void:
	_set_row_value(ROW_PROFILE, _get_profile_display())
	_set_row_value(ROW_NINTENDO, _get_nintendo_display())

	# Update action labels
	for action in _action_labels:
		_action_labels[action].text = InputProfileManager.get_action_button_label(action)
	_relayout_rows()

	_update_conflict_display()


func _set_row_value(row: int, text: String) -> void:
	if row < 0 or row >= _highlight_refs.size():
		return
	if not _highlight_refs[row].has_meta("value_label"):
		return
	var val_label = _highlight_refs[row].get_meta("value_label")
	if val_label:
		val_label.text = text


## Reads as the glyph PRINTED on the attached pad rather than the position — a player holding
## an Xbox pad should be told "Ⓑ", not the Nintendo name for the same physical button.
func _get_nintendo_display() -> String:
	var on: bool = InputProfileManager.nintendo_mode
	var face: String = "east" if on else "south"
	if RealPads.none():
		return "%s   Confirm = %s face" % ["ON" if on else "OFF", face]
	var glyph: String = InputProfileManager.glyph_for_action("ui_accept")
	return "%s   Confirm = %s  (%s face)" % ["ON" if on else "OFF", glyph, face]


## An already-mapped pad rarely needs this; an unmapped one always does, so the row says which.
func _map_pad_hint() -> String:
	var pads := RealPads.ids()
	if pads.is_empty():
		return "no pad connected"
	## ⛔ WARNS BEFORE THE PLAYER COMMITS, and the warning CHANGED when the deadline landed: it used
	## to say a pad-only player "can only finish it", which was true and is now false. Skipping one
	## control and cancelling on the spot are still keyboard keys; being released is not.
	var secs: int = int(MAPPING_IDLE_LIMIT)
	if Input.is_joy_known(pads[0]):
		return "SDL knows this pad — recapture only if it misbehaves (hold a button or keyboard skips a control; a stall releases it after %ds)" % secs
	return "THIS PAD IS UNMAPPED — capture it (hold a button or keyboard skips a control; a stall releases it after %ds)" % secs


func _start_pad_mapping() -> void:
	var pads := RealPads.ids()
	if pads.is_empty():
		_show_flash("Connect a pad first")
		return
	var device: int = pads[0]
	var CaptureScript = load("res://src/input/ControllerMappingCapture.gd")
	_mapping = CaptureScript.new(Input.get_joy_guid(device), Input.get_joy_name(device))
	_mapping_idle = 0.0
	_clear_mapping_hold()
	_build_mapping_overlay()
	_mapping_overlay.visible = true
	_refresh_mapping_prompt()
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _refresh_mapping_prompt() -> void:
	if _mapping_prompt == null or _mapping == null:
		return
	_mapping_prompt.text = _mapping.current_prompt()
	_update_mapping_idle_label()
	if _mapping_status:
		## Keyboard only, and it says so: every pad button here is a BINDING, so there is no pad
		## button left to mean "skip". The key names come from the consts the handler reads.
		_mapping_status.text = "%s   ·   %s\nHold any pad button %.0fs = skip this control   ·   Keyboard %s = skip   ·   Keyboard %s = cancel" % [
			_mapping.pad_name, _mapping.guid, MAPPING_HOLD_SKIP_SEC,
			OS.get_keycode_string(MAPPING_SKIP_KEY), OS.get_keycode_string(MAPPING_CANCEL_KEY)]
	_restack_mapping()


## Consumes raw pad events during a mapping walk. Keyboard is NOT bindable here — an SDL
## mapping describes a gamepad, and accepting a keypress would emit a token SDL ignores.
func _handle_mapping_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.is_echo():
		var kc := (event as InputEventKey).keycode
		if kc == MAPPING_CANCEL_KEY:
			_cancel_mapping()
			return
		if kc == MAPPING_SKIP_KEY:
			_mapping.skip()
			_advance_mapping()
			return
		return
	if event is InputEventJoypadButton and not (event as InputEventJoypadButton).pressed:
		if (event as InputEventJoypadButton).button_index == _mapping_hold_button:
			_clear_mapping_hold()
		return
	var pressed_index: int = _mapping.index
	var pressed_control: String = _mapping.current_control()
	if _mapping.record(event):
		if event is InputEventJoypadButton:
			_start_mapping_hold((event as InputEventJoypadButton).button_index, pressed_control, pressed_index)
		_advance_mapping()
		return
	if event is InputEventJoypadButton:
		_start_mapping_hold((event as InputEventJoypadButton).button_index, "", pressed_index)
	# A refused event must SAY why — a walk that silently ignores you reads as a frozen screen.
	var token: String = _mapping.binding_token(event)
	if token != "" and _mapping_status:
		var owner: String = _mapping.control_using(token)
		if owner != "":
			_mapping_status.text = "That input is already '%s'. Use a DIFFERENT control, hold it to skip, or keyboard %s to skip." % [owner, OS.get_keycode_string(MAPPING_SKIP_KEY)]
			_restack_mapping()


func _start_mapping_hold(button: int, bound_control: String, at_index: int) -> void:
	_mapping_hold_button = button
	_mapping_hold_control = bound_control
	_mapping_hold_index = at_index
	_mapping_hold_t = 0.0


func _clear_mapping_hold() -> void:
	_mapping_hold_button = -1
	_mapping_hold_control = ""
	_mapping_hold_index = -1
	_mapping_hold_t = 0.0


## The hold reached MAPPING_HOLD_SKIP_SEC: the control that press was about ends up skipped.
func _skip_by_hold() -> void:
	var control: String = _mapping_hold_control
	var at_index: int = _mapping_hold_index
	_clear_mapping_hold()
	if control != "":
		_mapping.bindings.erase(control)
		_mapping_idle = 0.0
		_refresh_mapping_prompt()
	elif _mapping.index == at_index:
		_mapping.skip()
		_advance_mapping()
	else:
		return
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _advance_mapping() -> void:
	_mapping_idle = 0.0
	if _mapping.is_complete():
		_finish_mapping()
		return
	_refresh_mapping_prompt()


## Writes the captured mapping to user:// and registers it live, so the pad is correct in this
## session rather than only after a restart. Refuses to persist an incomplete mapping — SDL
## would accept it silently and then report the wrong physical controls.
func _finish_mapping() -> void:
	var mapping: String = _mapping.build()
	if mapping == "":
		var missing: Array = _mapping.missing_required()
		_show_flash("Incomplete — missing %s. Nothing saved." % ", ".join(missing))
		_cancel_mapping()
		return
	Input.add_joy_mapping(mapping, true)
	var saved := _append_user_mapping(mapping)
	_cancel_mapping()
	refresh_device_label()
	_update_all_labels()
	_show_flash("Mapped. %s" % ("Saved for next launch." if saved else "NOT saved — see log."))


## Appends to the captured-mappings file, replacing any entry for the same GUID so recapturing
## a pad corrects it rather than stacking duplicates SDL resolves by order.
func _append_user_mapping(mapping: String) -> bool:
	var CM = load("res://src/input/ControllerMappings.gd")
	var path: String = CM.USER_MAPPINGS_PATH
	var entries: Array = []
	if FileAccess.file_exists(path):
		var rf := FileAccess.open(path, FileAccess.READ)
		if rf == null:
			push_warning("[ControlsMenu] %s exists but could not be opened (error %d) — REFUSING to overwrite it, because its contents are the pads captured before this one and cannot be read back to preserve them." % [path, FileAccess.get_open_error()])
			return false
		var raw: String = rf.get_as_text()
		rf.close()
		var parsed = JSON.parse_string(raw)
		if parsed is Array:
			entries = parsed
		elif raw.strip_edges() != "" and not _preserve_unreadable(path, raw):
			return false
	var guid: String = mapping.split(",")[0]
	var kept: Array = []
	for e in entries:
		if e is String and e.split(",")[0] != guid:
			kept.append(e)
	kept.append(mapping)
	var dir := DirAccess.open("user://")
	if dir and not dir.dir_exists("input"):
		dir.make_dir("input")
	var staged: String = path + ".new"
	var wf := FileAccess.open(staged, FileAccess.WRITE)
	if wf == null:
		push_warning("[ControlsMenu] Could not write %s (error %d) — the captured mapping applies to this session only and will be lost on restart." % [staged, FileAccess.get_open_error()])
		return false
	wf.store_string(JSON.stringify(kept, "\t"))
	## ⛔ ASK BEFORE CLOSING. `store_string` returns nothing, so a full disk or a quota gives a SHORT
	## write that staging cannot catch — the rename would carry the partial file into place just as
	## happily as a whole one. Refusing here leaves the previous mappings as the only thing on disk,
	## which is the right answer when we cannot produce a complete replacement.
	##
	## 📌 DELIBERATELY NOT A READ-BACK HERE, THOUGH `_preserve_unreadable` USES ONE — the asymmetry is
	## bought, not an oversight, and flattening it is the "fix" a reader will reach for. `get_error()`
	## is one call; re-reading doubles the I/O of a write the player triggers on every rebind. The
	## sidecar earns the stronger form because it gates a DESTRUCTIVE step: the caller overwrites the
	## original the moment it returns true, so an unverified rescue is worse than no rescue. Here the
	## worst case is a refused save with the previous file intact.
	var werr := wf.get_error()
	wf.close()
	if werr != OK:
		push_warning("[ControlsMenu] Write to %s was incomplete (error %d) — REFUSING to replace %s, so the previously captured pads stay intact. The new mapping applies to this session only." % [staged, werr, path])
		DirAccess.remove_absolute(staged)
		return false
	var err := DirAccess.rename_absolute(staged, path)
	if err != OK:
		push_warning("[ControlsMenu] Could not move %s into place (error %d) — the previous mappings are intact and the new one applies to this session only." % [staged, err])
		DirAccess.remove_absolute(staged)
		return false
	WebSaveStore.keep(path)
	return true


## Copies bytes we could not parse to a sidecar BEFORE the caller overwrites the file, so an
## unreadable mappings file costs the player a manual recovery rather than every pad they ever
## captured. Returns false when even the copy fails, which is the caller's signal to refuse.
##
## ⚠️ An EMPTY file is deliberately not routed here: 0 bytes hold no mappings, so there is nothing
## to preserve and a sidecar would be litter. The destructive case is bytes we cannot READ, not
## bytes that are absent.
func _preserve_unreadable(path: String, raw: String) -> bool:
	var sidecar: String = path + ".unreadable"
	var bf := FileAccess.open(sidecar, FileAccess.WRITE)
	if bf == null:
		push_warning("[ControlsMenu] %s is not valid JSON and could not be copied to %s (error %d) — REFUSING to overwrite it rather than discarding the pads it holds." % [path, sidecar, FileAccess.get_open_error()])
		return false
	bf.store_string(raw)
	bf.close()
	## ⛔ VERIFY THE RESCUE BEFORE THE CALLER DESTROYS THE ORIGINAL. `store_string` returns nothing,
	## so a short write — a full disk, a quota — is undetectable at the call. Unverified, this
	## returns true, the caller overwrites the file, and the player is left with a PARTIAL backup and
	## no original. Staging cannot help here: a rename would move the partial copy into place just
	## as happily. Reading it back is the only thing that distinguishes a rescue from a gesture.
	var check := FileAccess.open(sidecar, FileAccess.READ)
	var landed: String = check.get_as_text() if check != null else ""
	if check != null:
		check.close()
	if landed != raw:
		push_warning("[ControlsMenu] Copy of %s to %s is INCOMPLETE (%d of %d bytes) — REFUSING to overwrite the original, which is still the only copy of those pads." % [path, sidecar, landed.length(), raw.length()])
		return false
	push_warning("[ControlsMenu] %s is not valid JSON — its %d byte(s) were moved to %s and the new mapping starts a fresh file. Previously captured pads are recoverable from the sidecar." % [path, raw.length(), sidecar])
	return true


## Releases a stalled walk and SAYS what it discarded. A screen that simply vanishes reads as a
## crash, and the partial capture is worth naming: `build()` refuses an incomplete mapping anyway,
## so nothing was ever going to be saved from here.
func _expire_mapping() -> void:
	var bound: int = 0
	if _mapping != null:
		bound = (_mapping.bindings as Dictionary).size()
	_cancel_mapping()
	_show_flash("Pad mapping released after %ds with no progress. %d captured control(s) discarded, nothing saved." % [int(MAPPING_IDLE_LIMIT), bound])


## Silent until the walk is actually stalling, then it names the way out rather than only counting.
func _update_mapping_idle_label() -> void:
	if _mapping_idle_label == null or not is_instance_valid(_mapping_idle_label):
		return
	var left: float = MAPPING_IDLE_LIMIT - _mapping_idle
	var was: String = _mapping_idle_label.text
	if _mapping == null or left > MAPPING_IDLE_WARN_AT:
		_mapping_idle_label.text = ""
	else:
		_mapping_idle_label.text = "No progress — releasing this screen in %.0fs.\nPress the control the prompt asks for to carry on." % max(0.0, left)
	if _mapping_idle_label.text != was:
		_restack_mapping()


func _cancel_mapping() -> void:
	_mapping = null
	_mapping_idle = 0.0
	if _mapping_idle_label and is_instance_valid(_mapping_idle_label):
		_mapping_idle_label.text = ""
	if _mapping_overlay and is_instance_valid(_mapping_overlay):
		_mapping_overlay.visible = false


func _build_mapping_overlay() -> void:
	if _mapping_overlay and is_instance_valid(_mapping_overlay):
		return
	_mapping_overlay = Control.new()
	_mapping_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mapping_overlay.visible = false
	add_child(_mapping_overlay)

	var bg := ColorRect.new()
	bg.color = CAPTURE_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mapping_overlay.add_child(bg)

	var title := Label.new()
	title.name = "MappingTitle"
	title.text = "MAP THIS PAD"
	title.position = Vector2(size.x * 0.5 - 80, size.y * 0.32)
	title.add_theme_font_size_override("font_size", TextScale.scaled(18))
	_mapping_overlay.add_child(title)

	_mapping_prompt = Label.new()
	_mapping_prompt.position = Vector2(size.x * 0.5 - 240, size.y * 0.42)
	_mapping_prompt.size = Vector2(480, 30)
	_mapping_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mapping_prompt.add_theme_font_size_override("font_size", TextScale.scaled(15))
	_mapping_overlay.add_child(_mapping_prompt)

	_mapping_status = Label.new()
	_mapping_status.position = Vector2(size.x * 0.5 - 240, size.y * 0.52)
	_mapping_status.size = Vector2(480, 50)
	_mapping_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mapping_status.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_mapping_status.add_theme_color_override("font_color", DISABLED_COLOR)
	_mapping_overlay.add_child(_mapping_status)

	_mapping_idle_label = Label.new()
	_mapping_idle_label.position = Vector2(size.x * 0.5 - 240, size.y * 0.62)
	_mapping_idle_label.size = Vector2(480, 40)
	_mapping_idle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mapping_idle_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_mapping_idle_label.add_theme_color_override("font_color", WARN_COLOR)
	_mapping_overlay.add_child(_mapping_idle_label)
	_restack_mapping()


## The walk's four lines, top to bottom, with the screen fraction each was authored at (its floor).
func _mapping_lines() -> Array:
	return [[_mapping_overlay.get_node_or_null("MappingTitle"), 0.32], [_mapping_prompt, 0.42], [_mapping_status, 0.52], [_mapping_idle_label, 0.62]]


## Wraps the walk's lines to one centred column (480 px at 100%, wider with Text Size, never off screen) and stacks each
## under the one before, so a long status or a large Text Size cannot run them together or past the edge. Run after any text change.
func _restack_mapping() -> void:
	if _mapping_overlay == null or not is_instance_valid(_mapping_overlay) or size.x <= 32.0:
		return
	var w: float = minf(480.0 * _tf(), size.x - 32.0)
	var x: float = (size.x - w) * 0.5
	var bottom: float = 0.0
	for pair in _mapping_lines():
		var l: Label = pair[0]
		if l == null:
			continue
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var h: float = _wrapped_h(l, w) if l.text != "" else 0.0
		l.position = Vector2(x, maxf(size.y * float(pair[1]), bottom + 8.0 if bottom > 0.0 else 0.0))
		bottom = l.position.y + h
	if bottom > size.y - 16.0:
		var lift: float = bottom - (size.y - 16.0)
		for pair in _mapping_lines():
			if pair[0] != null:
				(pair[0] as Label).position.y = maxf(16.0, (pair[0] as Label).position.y - lift)


func _toggle_nintendo_mode() -> void:
	InputProfileManager.set_nintendo_mode(not InputProfileManager.nintendo_mode)
	_update_all_labels()
	refresh_device_label()
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _update_conflict_display() -> void:
	if not _conflict_label:
		return
	var conflicts = InputProfileManager.detect_conflicts()
	if conflicts.is_empty():
		_conflict_label.text = "Conflicts: None"
		_conflict_label.add_theme_color_override("font_color", Color(0.4, 0.7, 0.4))
	else:
		var parts = []
		for c in conflicts:
			var action_names = []
			for a in c["actions"]:
				action_names.append(InputProfileManager.ACTION_LABELS.get(a, a))
			parts.append("%s: %s" % [c["label"], " & ".join(action_names)])
		_conflict_label.text = "Conflicts: %s" % ", ".join(parts)
		_conflict_label.add_theme_color_override("font_color", Color(1.0, 0.5, 0.3))


func _show_flash(msg: String) -> void:
	if _flash_label:
		_flash_label.text = msg
		_flash_label.visible = true
		_flash_timer = 1.5


func _process(delta: float) -> void:
	## Every timer on this screen is in the player's hand, so all of them count REAL seconds, as
	## MenuRepeat does: battle runs Engine.time_scale 0.25 for "1x", so a 5 s capture took 20 there.
	var real: float = delta / maxf(Engine.time_scale, 0.0001)
	# Flash message timer
	if _flash_timer > 0:
		_flash_timer -= real
		if _flash_timer <= 0 and _flash_label:
			_flash_label.visible = false

	# The mapping walk's no-progress deadline. There was no arm here at all: the sibling
	# single-action capture below has timed out since it shipped, and the walk never did.
	if _mapping == null:
		_clear_mapping_hold()
	elif _mapping_hold_button >= 0:
		_mapping_hold_t += real
		if _mapping_hold_t >= MAPPING_HOLD_SKIP_SEC:
			_skip_by_hold()
	if _mapping != null:
		_mapping_idle += real
		_update_mapping_idle_label()
		if _mapping_idle >= MAPPING_IDLE_LIMIT:
			_expire_mapping()

	# Capture timeout
	if _capturing:
		_capture_timer -= real
		# Update timer display
		var timer_label = _capture_overlay.get_node_or_null("CaptureBox/TimerLabel")
		if timer_label:
			timer_label.text = "%.1fs" % max(0, _capture_timer)
		if _capture_timer <= 0:
			_cancel_capture()


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if _help_overlay != null and is_instance_valid(_help_overlay):
		return

	if _mapping != null:
		_handle_mapping_input(event)
		get_viewport().set_input_as_handled()
		return

	if _capturing:
		_handle_capture_input(event)
		return

	if _testing:
		_handle_test_input(event)
		return

	# MenuNav, not a raw read: the stick's Y axis carries no echo flag, so one push stepped five
	# rows — and on left/right cycled the profile setting five times.
	var nav := MenuNav.step(event)
	## The wheel is an Up/Down step (clamped, after the capture and mapping modes have had the event); the rows scroll but ignored it.
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		nav = "ui_up" if event.button_index == MOUSE_BUTTON_WHEEL_UP else "ui_down"

	if nav == "ui_up":
		selected_index = max(0, selected_index - 1)
		_update_selection()
		if SoundManager:
			SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()

	elif nav == "ui_down":
		selected_index = min(_item_count - 1, selected_index + 1)
		_update_selection()
		if SoundManager:
			SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()

	elif nav == "ui_left":
		match selected_index:
			ROW_PROFILE: _cycle_profile(-1)
			ROW_NINTENDO: _toggle_nintendo_mode()
		get_viewport().set_input_as_handled()

	elif nav == "ui_right":
		match selected_index:
			ROW_PROFILE: _cycle_profile(1)
			ROW_NINTENDO: _toggle_nintendo_mode()
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_activate_row()
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close_menu()
		get_viewport().set_input_as_handled()


func _cycle_profile(delta: int) -> void:
	InputProfileManager.cycle_profile(delta)
	_update_all_labels()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _open_how_to_play() -> void:
	if _help_overlay != null and is_instance_valid(_help_overlay):
		return
	var overlay := HowToPlayOverlay.new()
	overlay.closed.connect(func(): _help_overlay = null)
	add_child(overlay)
	_help_overlay = overlay
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _activate_row() -> void:
	if selected_index == ROW_PROFILE:
		# Profile row - cycle forward on A press
		_cycle_profile(1)
		return

	if selected_index == ROW_NINTENDO:
		_toggle_nintendo_mode()
		return

	if selected_index == ROW_HELP:
		_open_how_to_play()
		return

	if selected_index == _row_reset:
		# Reset to default
		InputProfileManager.reset_custom_to_preset()
		_update_all_labels()
		if SoundManager:
			SoundManager.play_ui("menu_select")
		_show_flash("Reset to defaults")
		return

	if selected_index == _row_test:
		# Test Buttons diagnostic
		_start_test()
		return

	if selected_index == _row_map_pad:
		_start_pad_mapping()
		return

	var action_idx = selected_index - ROW_ACTION_FIRST
	if action_idx < 0 or action_idx >= InputProfileManager.REMAPPABLE_ACTIONS.size():
		return

	# Only allow remapping in Custom profile
	if InputProfileManager.active_profile != "Custom":
		_show_flash("Switch to Custom profile to remap")
		if SoundManager:
			SoundManager.play_ui("menu_move")
		return

	if _needs_a_pad("Connect a controller — these rows rebind PAD buttons, not keys"):
		return
	_start_capture(InputProfileManager.REMAPPABLE_ACTIONS[action_idx])


## The escape hatch out of pad capture, named for the pad in the player's hands. "B" was right on
## Nintendo ONLY: cancel is RAW INDEX 0 (south face), which is Ⓐ on Xbox and ✕ on PlayStation — and
## any OTHER index is captured as the binding, so an Xbox player obeying the old hint bound Ⓑ to the
## action they were remapping. button_name_for_index returns "" with no pad; face_glyph_for_index
## would hand a keyboard player an xbox glyph instead.
func _capture_cancel_hint(device_name: String = "") -> String:
	var keys := "%s/Esc" % KeyLabel.first_key("ui_cancel", "Back")
	var secs := "%ds" % int(CAPTURE_TIMEOUT)
	var pad: String = InputProfileManager.button_name_for_index(0, device_name) if InputProfileManager else ""
	if pad == "":
		return "%s to cancel  |  %s timeout" % [keys, secs]
	return "%s or %s to cancel  |  %s timeout" % [pad, keys, secs]


func _start_capture(action: String) -> void:
	_capturing = true
	_capture_action = action
	_capture_timer = CAPTURE_TIMEOUT
	_capture_overlay.visible = true
	var prompt = _capture_overlay.get_node_or_null("CaptureBox/CapturePrompt")
	if prompt:
		var label = InputProfileManager.ACTION_LABELS.get(action, action)
		prompt.text = "Remap '%s' — press a button..." % label
	var hint_lbl = _capture_overlay.get_node_or_null("CaptureBox/CaptureHint")
	if hint_lbl:
		hint_lbl.text = _capture_cancel_hint()   # re-derived: a pad may have arrived since _ready
	_restack_box(_capture_overlay.get_node_or_null("CaptureBox"))
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _cancel_capture() -> void:
	_capturing = false
	_capture_action = ""
	_capture_overlay.visible = false


func _handle_capture_input(event: InputEvent) -> void:
	# Cancel on B/ui_cancel key press
	if event is InputEventKey and event.pressed:
		if event.is_action_pressed("ui_cancel"):
			_cancel_capture()
			get_viewport().set_input_as_handled()
			return

	# Cancel on RAW INDEX 0 — the SOUTH face: Ⓑ Nintendo, Ⓐ Xbox, ✕ PlayStation. Not "the B button".
	if event is InputEventJoypadButton and event.pressed:
		# Button 0 always cancels capture (consistent with SNES B = cancel)
		if event.button_index == 0:
			_cancel_capture()
			if SoundManager:
				SoundManager.play_ui("menu_close")
			get_viewport().set_input_as_handled()
			return

		# Any other button = capture it
		var btn = event.button_index
		var trap: Dictionary = InputProfileManager.binding_would_trap_the_player(_capture_action, [btn])
		if trap.get("trapped", false):
			_show_flash(str(trap.get("reason", "")))
			_cancel_capture()
			if SoundManager:
				SoundManager.play_ui("menu_close")
			get_viewport().set_input_as_handled()
			return
		InputProfileManager.set_custom_binding(_capture_action, [btn])
		## The bind STANDS -- this only names a cost the player cannot otherwise discover: the two
		## battle controls on the north and west faces have no InputMap action, so they are absent
		## from every row on this screen and go dead silently when an action is moved on top.
		var shadow: Dictionary = InputProfileManager.binding_would_shadow_a_fixed_control(_capture_action, [btn])
		_cancel_capture()
		_update_all_labels()
		if shadow.get("shadows", false):
			_show_flash(str(shadow.get("reason", "")))
		if SoundManager:
			SoundManager.play_ui("menu_select")
		get_viewport().set_input_as_handled()
		return

	# Consume all other input during capture
	if event is InputEventJoypadMotion or event is InputEventKey:
		get_viewport().set_input_as_handled()


func _on_row_click(index: int) -> void:
	selected_index = index
	_update_selection()
	_activate_row()


func _on_row_hover(index: int) -> void:
	if index != selected_index:
		selected_index = index
		_update_selection()
		if SoundManager:
			SoundManager.play_ui("menu_move")


func _close_menu() -> void:
	if SoundManager:
		SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()
