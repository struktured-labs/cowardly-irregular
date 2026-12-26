extends Control
class_name VirtualKeyboard

## Virtual Keyboard - Controller-friendly text input
## Used for naming profiles, characters, etc.
##
## Controller Mapping:
## - D-Pad: Navigate keys
## - A (Z): Press selected key
## - B (X): Backspace / Cancel
## - Start: Confirm
## - Select: Toggle case (lower/upper/symbols)

signal text_submitted(text: String)
signal cancelled()

## Current input text
var input_text: String = ""

## Maximum characters allowed
var max_length: int = 16

## Cursor position on keyboard grid
var cursor_row: int = 0
var cursor_col: int = 0

## Current character set (0=lower, 1=upper, 2=symbols)
var char_set: int = 0

## Hold-to-repeat, one per behaviour. The grid is 10 wide, so crossing a row is nine presses
## without this; and the backspace branch below has claimed to repeat since it was written.
var _nav_repeat := MenuRepeat.new()
var _backspace_repeat := MenuRepeat.new(PackedStringArray(["ui_cancel"]))

## Visual references
var _title_label: Label
var _input_display: Label
var _key_grid: Control
var _help_label: Label
var _cursor_rect: ColorRect

## Keyboard layouts
const LAYOUTS = [
	# Lowercase
	["a", "b", "c", "d", "e", "f", "g", "h", "i", "j"],
	["k", "l", "m", "n", "o", "p", "q", "r", "s", "t"],
	["u", "v", "w", "x", "y", "z", "0", "1", "2", "3"],
	["4", "5", "6", "7", "8", "9", " ", "⌫", "⇧", "OK"],
]

const LAYOUTS_UPPER = [
	# Uppercase
	["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"],
	["K", "L", "M", "N", "O", "P", "Q", "R", "S", "T"],
	["U", "V", "W", "X", "Y", "Z", "0", "1", "2", "3"],
	["4", "5", "6", "7", "8", "9", " ", "⌫", "⇧", "OK"],
]

const LAYOUTS_SYMBOLS = [
	# Symbols
	["!", "@", "#", "$", "%", "^", "&", "*", "(", ")"],
	["-", "_", "=", "+", "[", "]", "{", "}", "|", "\\"],
	[";", ":", "'", "\"", ",", ".", "<", ">", "/", "?"],
	["`", "~", " ", " ", " ", " ", " ", "⌫", "⇧", "OK"],
]

## Styling
const BG_COLOR = Color(0.1, 0.1, 0.15, 0.95)
const KEY_COLOR = Color(0.2, 0.2, 0.25)
const KEY_HIGHLIGHT = Color(0.3, 0.4, 0.5)
const KEY_SPECIAL = Color(0.25, 0.35, 0.25)
const TEXT_COLOR = Color(1.0, 1.0, 1.0)
const CURSOR_COLOR = Color(1.0, 1.0, 0.3, 0.5)

const KEY_SIZE = Vector2(40, 40)
const KEY_SPACING = 4
## Where the key grid starts inside the container — under the title and the input field.
const KEY_GRID_TOP := 60.0
## How far the panel overhangs its container, both sides: 20 left/right, and the 40 below (help line) counted above too since the container is what gets centred.
const PANEL_PAD := Vector2(40, 80)
const SCREEN_EDGE := 10.0
## The help line's authored size; the panel scale carries Text Size.
const HELP_FONT_PX := 14


## Text Size reaches the keyboard by scaling its whole panel, capped where the panel still fits the screen.
static func panel_scale(vp: Vector2, container: Vector2) -> float:
	var k := float(TextScale.scaled(100)) / 100.0
	if vp.x <= 0.0 or vp.y <= 0.0:
		return k
	var outer := container + PANEL_PAD
	return minf(k, minf((vp.x - 2.0 * SCREEN_EDGE) / outer.x, (vp.y - 2.0 * SCREEN_EDGE) / outer.y))


func _ready() -> void:
	_build_ui()
	PadCaptionRefresh.watch(self, _rebuild_for_pad)  # the help line names Type, Back, Case and Done


## The help line's wrapped height sizes the panel and its scale, so a new caption needs the whole layout again.
## What the player has typed, the cursor and the case live in members and survive; the title is carried across.
func _rebuild_for_pad() -> void:
	var title: String = _title_label.text if _title_label != null and is_instance_valid(_title_label) else ""
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_build_ui()
	if title != "":
		_title_label.text = title
	_refresh_display()
	_update_cursor()


func setup(title: String, initial_text: String = "", max_chars: int = 16) -> void:
	"""Initialize keyboard with title and optional initial text"""
	max_length = max_chars
	input_text = initial_text.substr(0, max_length)
	if _title_label:
		_title_label.text = title
	_refresh_display()
	_refresh_keys()


## Case has no InputMap action — raw JOY_BUTTON_BACK (:363) or KEY_TAB (:370). With no pad the
## index helper returns "" rather than naming a button the player does not have.
func _case_hint() -> String:
	var pad := InputProfileManager.button_name_for_index(JOY_BUTTON_BACK)
	return pad if pad != "" else ("⇧ key" if KeyLabel.remote_only() else "Tab")


## ⛔ hint_for_action REPORTS THE BINDING, NOT THE REACHABLE BINDING. @cowir-autogrind 2026-09-11.
## ui_menu binds Enter and Escape — and BOTH are consumed earlier in this same elif chain:
## ui_accept (:347, Enter) presses the selected key, ui_cancel (:352, Escape) backspaces. So
## ui_menu is PAD-ONLY here, and "Enter:Done" — which I shipped in eeb260af an hour ago — names a
## key that types a character instead.
## A keyboard player submits by selecting the on-screen OK key (:421), which is what this says now.
func _done_hint() -> String:
	var pad := InputProfileManager.button_name_for_index(JOY_BUTTON_START)
	return pad if pad != "" else "OK key"


func _build_ui() -> void:
	"""Build the keyboard UI"""
	# Full screen semi-transparent background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Main container centered
	var container = Control.new()
	var container_width = KEY_SIZE.x * 10 + KEY_SPACING * 9 + 40
	## Derived, not 200. The key grid sits at y=60 and each row is KEY_SIZE.y + KEY_SPACING, so a
	## 4-row layout ends at 232 — but the literal 200 put the help line at 210, i.e. 22px INSIDE
	## the bottom row, drawn straight through "4 5 6 7 8 9 ⌫ ⇧ OK". Reading the layout means a
	## fifth row cannot reintroduce it either.
	var _rows: int = maxi(1, _get_current_layout().size())
	var container_height = int(KEY_GRID_TOP + float(_rows) * KEY_SIZE.y + float(_rows - 1) * KEY_SPACING)
	var box := Vector2(container_width, container_height)
	var k := panel_scale(size, box)
	container.scale = Vector2.ONE * k
	container.position = (size - box * k) / 2
	container.size = box
	add_child(container)

	# Panel background — height is finished after the help line is measured, so a wrapped
	# Cowir Pixel hint cannot run out of the painted box.
	var panel = ColorRect.new()
	panel.color = Color(0.15, 0.15, 0.2)
	panel.position = Vector2(-20, -20)
	panel.size = Vector2(container_width + 40, container_height + 60)
	container.add_child(panel)

	# Border
	_add_border(panel)

	# Title
	_title_label = Label.new()
	_title_label.text = "Enter Name"
	_title_label.position = Vector2(0, -10)
	_title_label.size = Vector2(container_width, 24)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 14)
	_title_label.add_theme_color_override("font_color", TEXT_COLOR)
	container.add_child(_title_label)

	# Input display box
	var input_bg = ColorRect.new()
	input_bg.color = Color(0.05, 0.05, 0.1)
	input_bg.position = Vector2(0, 20)
	input_bg.size = Vector2(container_width, 32)
	container.add_child(input_bg)

	_input_display = Label.new()
	_input_display.text = ""
	_input_display.position = Vector2(8, 24)
	_input_display.size = Vector2(container_width - 16, 24)
	_input_display.add_theme_font_size_override("font_size", 18)
	_input_display.add_theme_color_override("font_color", Color.CYAN)
	container.add_child(_input_display)

	# Keyboard grid
	_key_grid = Control.new()
	_key_grid.position = Vector2(0, KEY_GRID_TOP)
	container.add_child(_key_grid)

	# Create cursor highlight
	_cursor_rect = ColorRect.new()
	_cursor_rect.color = CURSOR_COLOR
	_cursor_rect.size = KEY_SIZE
	_key_grid.add_child(_cursor_rect)

	_refresh_keys()

	# Help text
	_help_label = Label.new()
	## A/B/Start are InputMap actions; Case is a RAW index (JOY_BUTTON_BACK, :350) with no action,
	## so it needs the index helper rather than hint_for_action. D-Pad is a direction — neutral.
	_help_label.text = "↑↓←→/D-pad:Move  %s:Type  %s:Back  %s:Case  %s:Done" % [
		InputProfileManager.hint_for_action("ui_accept"),
		InputProfileManager.hint_for_action("ui_cancel"),
		_case_hint(),
		_done_hint(),
	]
	## Authored px: Text Size reaches this line through the panel scale; a scaled px grew it twice (1.75x its share at 200%).
	var help_px: int = HELP_FONT_PX
	var help_font: Font = UiFont.display()
	_help_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_help_label.add_theme_font_size_override("font_size", help_px)
	_help_label.add_theme_color_override("font_color", Color(0.6, 0.6, 0.7))
	var help_h: float = 20.0
	if help_font != null:
		help_h = maxf(help_h, help_font.get_multiline_string_size(
			_help_label.text, HORIZONTAL_ALIGNMENT_CENTER, float(container_width), help_px).y)
	_help_label.position = Vector2(0, container_height + 10)
	_help_label.size = Vector2(container_width, help_h)
	container.add_child(_help_label)
	# Panel bottom in container space must clear the help: it starts at y=-20.
	panel.size = Vector2(container_width + 40, maxf(container_height + 60, container_height + 10 + help_h + 20))
	# Recap the scale from the FINISHED panel (help wrap can outgrow PANEL_PAD), then re-center.
	var outer: Vector2 = Vector2(
		maxf(box.x + PANEL_PAD.x, panel.size.x),
		maxf(box.y + PANEL_PAD.y, -panel.position.y + panel.size.y))
	k = panel_scale(size, outer - PANEL_PAD)
	# Cap k so a CENTRED container keeps the painted panel (offset by panel.position)
	# inside the viewport. Shifting after center broke the center assert; shrinking k
	# is what keeps both promises.
	var cs: Vector2 = container.size
	var half: Vector2 = size * 0.5 - Vector2(SCREEN_EDGE, SCREEN_EDGE)
	var top_c: float = panel.position.y - cs.y * 0.5
	if top_c < 0.0 and half.y > 0.0:
		k = minf(k, half.y / -top_c)
	var bot_c: float = panel.position.y + panel.size.y - cs.y * 0.5
	if bot_c > 0.0 and half.y > 0.0:
		k = minf(k, half.y / bot_c)
	var left_c: float = panel.position.x - cs.x * 0.5
	if left_c < 0.0 and half.x > 0.0:
		k = minf(k, half.x / -left_c)
	var right_c: float = panel.position.x + panel.size.x - cs.x * 0.5
	if right_c > 0.0 and half.x > 0.0:
		k = minf(k, half.x / right_c)
	k = maxf(0.05, k)
	container.scale = Vector2.ONE * k
	container.position = (size - cs * k) / 2.0


func _add_border(panel: ColorRect) -> void:
	"""Add decorative border"""
	var border_color = Color(0.5, 0.5, 0.6)
	var border_width = 2

	# Top
	var top = ColorRect.new()
	top.color = border_color
	top.position = Vector2(0, 0)
	top.size = Vector2(panel.size.x, border_width)
	panel.add_child(top)

	# Left
	var left = ColorRect.new()
	left.color = border_color
	left.position = Vector2(0, 0)
	left.size = Vector2(border_width, panel.size.y)
	panel.add_child(left)

	# Bottom (darker)
	var bottom = ColorRect.new()
	bottom.color = border_color.darkened(0.3)
	bottom.position = Vector2(0, panel.size.y - border_width)
	bottom.size = Vector2(panel.size.x, border_width)
	panel.add_child(bottom)

	# Right (darker)
	var right = ColorRect.new()
	right.color = border_color.darkened(0.3)
	right.position = Vector2(panel.size.x - border_width, 0)
	right.size = Vector2(border_width, panel.size.y)
	panel.add_child(right)


func _refresh_keys() -> void:
	"""Refresh the keyboard display"""
	# Clear existing key labels (but not cursor)
	for child in _key_grid.get_children():
		if child != _cursor_rect:
			child.queue_free()

	var layout = _get_current_layout()

	for row in range(layout.size()):
		for col in range(layout[row].size()):
			var key_char = layout[row][col]
			var key_pos = Vector2(col * (KEY_SIZE.x + KEY_SPACING), row * (KEY_SIZE.y + KEY_SPACING))

			# Key background
			var key_bg = ColorRect.new()
			if key_char in ["⌫", "⇧", "OK"]:
				key_bg.color = KEY_SPECIAL
			else:
				key_bg.color = KEY_COLOR
			key_bg.position = key_pos
			key_bg.size = KEY_SIZE
			_key_grid.add_child(key_bg)

			# Key label
			var key_label = Label.new()
			key_label.text = key_char
			key_label.position = key_pos
			key_label.size = KEY_SIZE
			key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			key_label.add_theme_font_size_override("font_size", 16)
			key_label.add_theme_color_override("font_color", TEXT_COLOR)
			_key_grid.add_child(key_label)

			# Mouse-clickable overlay — hover moves cursor, click presses key.
			# (Audit-fix 2026-05-04: pre-fix character creation was kb/gamepad-
			# only; mouse users couldn't enter character names.)
			var btn = Button.new()
			btn.flat = true
			btn.position = key_pos
			btn.size = KEY_SIZE
			btn.mouse_filter = Control.MOUSE_FILTER_STOP
			btn.focus_mode = Control.FOCUS_NONE
			btn.pressed.connect(_on_key_clicked.bind(row, col))
			btn.mouse_entered.connect(_on_key_hovered.bind(row, col))
			_key_grid.add_child(btn)

	_update_cursor()


func _on_key_clicked(row: int, col: int) -> void:
	"""Mouse click on a virtual key — move cursor to it and press."""
	cursor_row = row
	cursor_col = col
	_update_cursor()
	_press_key()


func _on_key_hovered(row: int, col: int) -> void:
	"""Mouse hover moves the highlight cursor (no key press)."""
	if cursor_row == row and cursor_col == col:
		return
	cursor_row = row
	cursor_col = col
	_update_cursor()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _get_current_layout() -> Array:
	"""Get the current character layout based on char_set"""
	match char_set:
		0: return LAYOUTS
		1: return LAYOUTS_UPPER
		2: return LAYOUTS_SYMBOLS
		_: return LAYOUTS


func _refresh_display() -> void:
	"""Update the input text display"""
	if _input_display:
		# Show text with cursor
		var display_text = input_text
		if display_text.length() < max_length:
			display_text += "_"  # Cursor
		_input_display.text = display_text


func _update_cursor() -> void:
	"""Update cursor position"""
	if _cursor_rect:
		var pos = Vector2(
			cursor_col * (KEY_SIZE.x + KEY_SPACING),
			cursor_row * (KEY_SIZE.y + KEY_SPACING)
		)
		_cursor_rect.position = pos


func _input(event: InputEvent) -> void:
	"""Handle keyboard input"""
	if not visible:
		return

	var layout = _get_current_layout()
	if layout.is_empty() or layout[0].is_empty():
		return
	var max_row = layout.size() - 1
	var max_col = layout[0].size() - 1

	# Navigation. The echo guards are belt-and-braces: is_action_pressed defaults allow_echo=false,
	# so an echo already reads as not-pressed. Held repeat comes from MenuRepeat in _process.
	# MenuNav, not a raw read: the four directions bind the left stick's axes as well as the d-pad,
	# and an axis has no echo flag — so one stick push used to walk five keys across the grid.
	var nav := MenuNav.step(event)
	if nav != "":
		_nav_step(nav)
		get_viewport().set_input_as_handled()

	# Press key (A button)
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_press_key()
		get_viewport().set_input_as_handled()

	# Backspace, or cancel when the field is already empty.
	# ⛔ The old comment here said "allow echo for backspace-like behavior". It never did:
	# is_action_pressed defaults allow_echo=false, so an echo reads as not-pressed — measured.
	# Holding never deleted a second character on a keyboard, and a pad emits no echo at all.
	# The repeat is real now and lives in _process; it only ever DELETES (see _backspace_step).
	elif event.is_action_pressed("ui_cancel"):
		if input_text.length() > 0 and not event.has_meta("android_back"):
			_backspace_step()
		else:
			# Android Back cancels without erasing the text.
			SoundManager.play_ui("menu_close")
			cancelled.emit()
		get_viewport().set_input_as_handled()

	# Toggle case (Select button / Tab key)
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK:
		char_set = (char_set + 1) % 3
		_refresh_keys()
		SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()

	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		char_set = (char_set + 1) % 3
		_refresh_keys()
		SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()

	# Confirm (Start button)
	elif event.is_action_pressed("ui_menu"):  # Start
		_submit_text()
		get_viewport().set_input_as_handled()

	# Physical keyboard support
	elif event is InputEventKey and event.pressed and not event.echo:
		var key = event as InputEventKey
		if key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
			_submit_text()
			get_viewport().set_input_as_handled()
		elif key.keycode == KEY_ESCAPE:
			SoundManager.play_ui("menu_close")
			cancelled.emit()
			get_viewport().set_input_as_handled()
		elif key.keycode == KEY_BACKSPACE:
			if input_text.length() > 0:
				input_text = input_text.substr(0, input_text.length() - 1)
				_refresh_display()
				SoundManager.play_ui("menu_cancel")
			get_viewport().set_input_as_handled()
		elif key.unicode > 0 and key.unicode < 128:
			var char = String.chr(key.unicode)
			if input_text.length() < max_length:
				input_text += char
				_refresh_display()
				SoundManager.play_ui("menu_select")
			get_viewport().set_input_as_handled()


## One owner for a cursor step, shared by the press path and the hold. Wraps on both axes, as
## the press path always has.
func _nav_step(action: String) -> void:
	var layout = _get_current_layout()
	if layout.is_empty() or layout[0].is_empty():
		return
	match action:
		"ui_up":
			cursor_row = (cursor_row - 1 + layout.size()) % layout.size()
		"ui_down":
			cursor_row = (cursor_row + 1) % layout.size()
		"ui_left":
			cursor_col = (cursor_col - 1 + layout[0].size()) % layout[0].size()
		"ui_right":
			cursor_col = (cursor_col + 1) % layout[0].size()
		_:
			return
	_update_cursor()
	SoundManager.play_ui("menu_move")


## Delete one character. DELETING ONLY — a held cancel must never reach the cancel branch, or
## holding it to clear the field would close the dialog the moment the field emptied.
func _backspace_step() -> void:
	if input_text.is_empty():
		return
	input_text = input_text.substr(0, input_text.length() - 1)
	_refresh_display()
	SoundManager.play_ui("menu_cancel")


## Hold-to-repeat. These guards MIRROR _input's, and they have to: MenuRepeat polls Input, so it
## inherits none of the refusals the event path makes for itself.
func _process(delta: float) -> void:
	# is_queued_for_deletion too: none of these hide before queue_free(), so a menu closed
	# mid-hold stays visible one more frame and the ramped repeat steps a dying node.
	if not visible or is_queued_for_deletion():
		_nav_repeat.reset()
		_backspace_repeat.reset()
		return
	var nav := _nav_repeat.tick(delta)
	if nav != "":
		_nav_step(nav)
	if _backspace_repeat.tick(delta) != "":
		_backspace_step()


func _press_key() -> void:
	"""Handle pressing the currently selected key"""
	var layout = _get_current_layout()
	var key_char = layout[cursor_row][cursor_col]

	## ⛔ EVERY REFUSAL SAYS SO. At max_length a keypress did nothing and made no sound, and so did
	## backspace on an empty field — the player presses, the field does not move, and nothing tells
	## them why. `menu_error` is the established answer elsewhere (ItemsMenu on an empty list,
	## JobMenu on an unavailable job); this keyboard had a cue for every ACCEPTED press and none for
	## a refused one.
	match key_char:
		"⌫":  # Backspace
			if input_text.length() > 0:
				input_text = input_text.substr(0, input_text.length() - 1)
				_refresh_display()
				SoundManager.play_ui("menu_cancel")
			else:
				SoundManager.play_ui("menu_error")
		"⇧":  # Shift/Case toggle
			char_set = (char_set + 1) % 3
			_refresh_keys()
			SoundManager.play_ui("menu_move")
		"OK":  # Submit
			_submit_text()
		" ":  # Space
			if input_text.length() < max_length:
				input_text += " "
				_refresh_display()
				SoundManager.play_ui("menu_select")
			else:
				SoundManager.play_ui("menu_error")
		_:  # Regular character
			if input_text.length() < max_length:
				input_text += key_char
				_refresh_display()
				SoundManager.play_ui("menu_select")
			else:
				SoundManager.play_ui("menu_error")


func _submit_text() -> void:
	"""Submit the entered text"""
	if input_text.strip_edges().length() > 0:
		SoundManager.play_ui("menu_select")
		text_submitted.emit(input_text.strip_edges())
	else:
		# Empty text - just cancel
		SoundManager.play_ui("menu_close")
		cancelled.emit()
