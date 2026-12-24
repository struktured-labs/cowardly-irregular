extends CanvasLayer
class_name VirtualGamepadClass

## Virtual gamepad overlay for touch/mobile/web
## Renders D-pad + A/B/L/R/Start/Select buttons
## Presses real pad buttons (RealPads.TOUCH_ID), so everything a pad reaches, it reaches, and prompts name its buttons

const OPACITY = 0.45
const PRESSED_OPACITY = 0.7
const REFERENCE_HEIGHT = 480.0  # Sizes are designed for this viewport height

## The button each control presses, by POSITION: A is the east face, B the south, as on every pad this game reads.
const BUTTON_FOR := {
	"ui_up": JOY_BUTTON_DPAD_UP, "ui_down": JOY_BUTTON_DPAD_DOWN, "ui_left": JOY_BUTTON_DPAD_LEFT, "ui_right": JOY_BUTTON_DPAD_RIGHT,
	"ui_accept": JOY_BUTTON_B, "ui_cancel": JOY_BUTTON_A,
	"battle_defer": JOY_BUTTON_LEFT_SHOULDER, "battle_advance": JOY_BUTTON_RIGHT_SHOULDER,
	"ui_menu": JOY_BUTTON_START, "battle_toggle_auto": JOY_BUTTON_BACK,
}

## Computed sizes (scaled to viewport)
var _scale: float = 1.0
var _button_radius: float = 28.0
var _dpad_size: float = 72.0
var _dpad_button_size: float = 44.0
var _small_radius: float = 22.0
var _diamond_offset: float = 36.0
var _margin: float = 90.0
var _margin_y_bottom: float = 100.0
var _shoulder_y: float = 50.0
var _center_gap: float = 40.0
var _bottom_row_y: float = 36.0

## Whether to show the virtual gamepad
var _visible := false
var _buttons: Dictionary = {}
var _dpad_center: Vector2 = Vector2.ZERO
var _active_dpad: String = ""
var _touch_map: Dictionary = {}  # touch_index -> button_name
## The viewport size the current layout was computed for. Never the same as "is it built":
## a rebuild must be able to tell a real resize from a repeated size_changed.
var _built_for: Vector2 = Vector2.ZERO
var _listens_to_window := false
const EMULATED_MOUSE := -1  # the device id the engine gives a mouse made from a finger
var _mouse_at: Vector2 = Vector2.ZERO
var _mouse_finger: int = -1  # the finger standing in for the mouse, off every button


func _ready() -> void:
	layer = 100
	## window_input, not _input: a tutorial tip takes every event before an autoload sees it, a finger's lift included.
	if get_viewport() == get_tree().root:
		_listens_to_window = true
		get_tree().root.window_input.connect(_on_window_input)
	## ⛔ EVERY POSITION HERE IS BAKED FROM THE VIEWPORT AT BUILD TIME, so a rotation or a browser
	## resize left the pad anchored to the old screen. Measured 800x480 -> 480x800: the A button
	## stayed at x=746 in a 480-wide viewport — OFF SCREEN — and the d-pad stayed mid-screen at the
	## old bottom edge. On a touch device that is the player losing their action buttons.
	get_viewport().size_changed.connect(_on_viewport_resized)
	# Auto-detect touch device
	if _is_touch_device() and not OS.has_feature("android_tv"):
		_build()


## One build path, so the first-touch recovery and the resize rebuild cannot drift apart.
func _build() -> void:
	_visible = true
	_compute_scale()
	_create_buttons()
	_draw_dpad()
	_built_for = get_viewport().get_visible_rect().size
	_announce(true)


## Prompts follow the pad. The engine's own finger-to-mouse is off while it shows: it clicked whatever lay UNDER a button.
func _announce(shown: bool) -> void:
	if RealPads.touch_pad == shown:
		return
	RealPads.touch_pad = shown
	Input.emulate_mouse_from_touch = not shown
	var ipm := get_node_or_null("/root/InputProfileManager")
	if ipm:
		ipm.input_device_changed.emit.call_deferred(shown)


func _hide_pad() -> void:
	_teardown()
	_visible = false
	_announce(false)


func _exit_tree() -> void:
	_announce(false)


## A key or a real pad's button: the player has something better than the screen. Android's Back is a gesture, not a keyboard.
static func _is_other_hardware(event: InputEvent) -> bool:
	if event is InputEventKey:
		return event.pressed and not event.echo and not event.has_meta("android_back")
	return event is InputEventJoypadButton and event.pressed and event.device != RealPads.TOUCH_ID


func _on_window_input(event: InputEvent) -> void:
	if _visible and _is_other_hardware(event):
		_hide_pad()
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		_handle_touch(event.xformed_by(get_window().get_final_transform().affine_inverse()), event.position)


## ⛔ LIFTS EVERY FINGER THE PAD IS STILL HOLDING. A release only ever arrives as a touch-UP event,
## so any path that ends a hold without one leaves the action pressed with nothing able to lift it.
func _release_all_touches() -> void:
	for idx in _touch_map:
		_release_action(_touch_map[idx])
	_touch_map.clear()
	if _mouse_finger != -1:
		_mouse_finger = -1
		_send_mouse(_mouse_at, false)


## ⛔ THE APP GOING AWAY MID-PRESS IS THAT PATH, AND NOTHING COVERED IT. Backgrounding a tab or an
## app with a finger down delivers no touch-up at all, so the action stayed pressed for the rest of
## the session — the player returns to a character walking into a wall, or a menu repeating.
##
## Measured before the fix, on a real pad instance:
##     touch-down                     pressed true   _touch_map { 0: "ui_accept" }
##     APPLICATION_FOCUS_OUT          pressed TRUE   _touch_map { 0: "ui_accept" }
##     WM_WINDOW_FOCUS_OUT            pressed TRUE
##
## ⚠️ RELEASES ONLY — it does NOT tear the pad down. `_teardown` frees every button, and nothing
## rebuilds on focus RETURN (`_build` is reached from `_ready` and the resize path, neither of which
## fires here), so tearing down would hand the returning player a screen with no buttons on it.
## All three notifications are the same hazard on the three targets that can raise it: mobile
## background, desktop/web window blur, mobile pause.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT \
			or what == NOTIFICATION_APPLICATION_PAUSED:
		_release_all_touches()


## ⛔ RELEASES ANY HELD ACTION FIRST. A finger down when the device rotates would otherwise leave
## that action pressed with no button left to lift it — the same stuck-input shape as a menu closing
## mid-hold. _touch_map is dropped too: its indices refer to buttons that no longer exist.
func _teardown() -> void:
	_release_all_touches()
	for child in get_children().duplicate():
		remove_child(child)
		child.queue_free()
	_buttons.clear()
	_active_dpad = ""


func _on_viewport_resized() -> void:
	if not _visible:
		return
	var now: Vector2 = get_viewport().get_visible_rect().size
	## Rebuilding draws every button pixel by pixel, and size_changed fires repeatedly through a
	## drag-resize — so skip when the size has not actually moved.
	if now == _built_for:
		return
	_teardown()
	_build()


func _compute_scale() -> void:
	"""Scale all sizes relative to viewport height for DPI awareness"""
	var vp_h = get_viewport().get_visible_rect().size.y
	_scale = vp_h / REFERENCE_HEIGHT
	_button_radius = 28.0 * _scale
	_dpad_size = 72.0 * _scale
	_dpad_button_size = 44.0 * _scale
	_small_radius = 22.0 * _scale
	_diamond_offset = 36.0 * _scale
	_margin = 90.0 * _scale
	_margin_y_bottom = 100.0 * _scale
	_shoulder_y = 50.0 * _scale
	_center_gap = 40.0 * _scale
	_bottom_row_y = 36.0 * _scale


func _is_touch_device() -> bool:
	# REAL touch detection only — the old `web` blanket painted permanent
	# touch buttons over every desktop-browser player's screen. A false
	# negative recovers instantly: the first ScreenTouch event shows the pad.
	return DisplayServer.is_touchscreen_available()


func _create_buttons() -> void:
	var vp = get_viewport().get_visible_rect().size

	# D-pad (bottom-left)
	_dpad_center = Vector2(_margin, vp.y - _margin_y_bottom)
	_create_dpad_button("ui_up", _dpad_center + Vector2(0, -_dpad_button_size))
	_create_dpad_button("ui_down", _dpad_center + Vector2(0, _dpad_button_size))
	_create_dpad_button("ui_left", _dpad_center + Vector2(-_dpad_button_size, 0))
	_create_dpad_button("ui_right", _dpad_center + Vector2(_dpad_button_size, 0))

	# Action buttons (bottom-right) — full SNES diamond: Y(left) X(top) A(right) B(bottom)
	var action_center = Vector2(vp.x - _margin, vp.y - _margin_y_bottom)
	_create_action_button("ui_accept", action_center + Vector2(_diamond_offset, 0), "A", Color(0.2, 0.7, 0.3))
	_create_action_button("ui_cancel", action_center + Vector2(0, _diamond_offset), "B", Color(0.8, 0.3, 0.3))
	_create_joypad_button(JOY_BUTTON_Y, action_center + Vector2(0, -_diamond_offset), "X", Color(0.3, 0.4, 0.8))  # X is printed on the NORTH face
	_create_joypad_button(JOY_BUTTON_X, action_center + Vector2(-_diamond_offset, 0), "Y", Color(0.6, 0.5, 0.2))

	# L/R shoulder buttons (top corners)
	_create_action_button("battle_defer", Vector2(60 * _scale, _shoulder_y), "L", Color(0.5, 0.5, 0.7))
	_create_action_button("battle_advance", Vector2(vp.x - 60 * _scale, _shoulder_y), "R", Color(0.5, 0.5, 0.7))

	# Start/Select (bottom center)
	_create_action_button("ui_menu", Vector2(vp.x / 2 + _center_gap, vp.y - _bottom_row_y), "START", Color(0.5, 0.5, 0.5), true)
	_create_action_button("battle_toggle_auto", Vector2(vp.x / 2 - _center_gap, vp.y - _bottom_row_y), "SEL", Color(0.5, 0.5, 0.5), true)


func _create_dpad_button(action: String, pos: Vector2) -> void:
	var btn = _make_touch_area(action, pos, Vector2(_dpad_button_size, _dpad_button_size))
	_buttons[action] = {"node": btn, "pos": pos, "radius": _dpad_button_size / 2, "pressed": false}


func _create_joypad_button(button_index: int, pos: Vector2, label_text: String, color: Color) -> void:
	"""Create a button that sends InputEventJoypadButton (for X/Y that need raw button events)"""
	var radius = _button_radius
	var btn = _make_touch_area("joy_%d" % button_index, pos, Vector2(radius * 2, radius * 2))

	var circle = _draw_circle_texture(radius, color, label_text)
	circle.position = pos - Vector2(radius, radius)
	add_child(circle)

	var key = "joy_%d" % button_index
	_buttons[key] = {"node": btn, "pos": pos, "radius": radius, "pressed": false, "visual": circle, "joypad_button": button_index}


func _create_action_button(action: String, pos: Vector2, label_text: String, color: Color, small: bool = false) -> void:
	var radius = _button_radius if not small else _small_radius
	var btn = _make_touch_area(action, pos, Vector2(radius * 2, radius * 2))

	# Visual circle
	var circle = _draw_circle_texture(radius, color, label_text)
	circle.position = pos - Vector2(radius, radius)
	add_child(circle)

	_buttons[action] = {"node": btn, "pos": pos, "radius": radius, "pressed": false, "visual": circle}


func _make_touch_area(_action: String, pos: Vector2, btn_size: Vector2) -> Control:
	var area = Control.new()
	area.position = pos - btn_size / 2
	area.size = btn_size
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(area)
	return area


func _draw_circle_texture(radius: float, color: Color, label_text: String) -> TextureRect:
	var s = int(radius * 2)
	var img = Image.create(s, s, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx = s / 2.0
	for y in range(s):
		for x in range(s):
			var dist = sqrt(pow(x - cx, 2) + pow(y - cx, 2))
			if dist < radius - 2:
				var t = dist / radius
				var c = color.darkened(t * 0.3)
				img.set_pixel(x, y, Color(c.r, c.g, c.b, OPACITY))
			elif dist < radius:
				img.set_pixel(x, y, Color(color.r * 0.6, color.g * 0.6, color.b * 0.6, OPACITY))

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Label on button
	var lbl = Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", int((11 if label_text.length() <= 2 else 8) * _scale))
	lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.add_child(lbl)

	return rect


func _draw_dpad() -> void:
	var s = int(_dpad_size * 2.4)
	var img = Image.create(s, s, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx = s / 2.0
	var arm_w = _dpad_button_size * 0.7
	var arm_len = _dpad_size * 0.9
	var color = Color(0.4, 0.4, 0.5)

	# Cross shape
	for y in range(s):
		for x in range(s):
			var dy = abs(y - cx)
			var dx = abs(x - cx)
			if (dy < arm_w / 2 and dx < arm_len / 2) or (dx < arm_w / 2 and dy < arm_len / 2):
				var dist = max(dx, dy) / (arm_len / 2)
				img.set_pixel(x, y, Color(color.r, color.g, color.b, OPACITY * (1.0 - dist * 0.3)))

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = _dpad_center - Vector2(s / 2.0, s / 2.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)

	# Arrow labels
	var arrow_offset = 30.0 * _scale
	var font_sz = int(14 * _scale)
	for dir_data in [["^", Vector2(0, -arrow_offset)], ["v", Vector2(0, arrow_offset)], ["<", Vector2(-arrow_offset, 0)], [">", Vector2(arrow_offset, 0)]]:
		var lbl = Label.new()
		lbl.text = dir_data[0]
		lbl.add_theme_font_size_override("font_size", font_sz)
		lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.position = _dpad_center + dir_data[1] - Vector2(8 * _scale, 10 * _scale)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(lbl)


## Only where no window feeds it (a test's SubViewport).
func _input(event: InputEvent) -> void:
	if not _listens_to_window and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		_handle_touch(event, event.position)


## `event` is in the pad's own coordinates, `raw` in the window's, which is where a mouse event has to be sent.
func _handle_touch(event: InputEvent, raw: Vector2) -> void:
	# First-touch recovery: a real finger on a device we mis-detected as
	# non-touch summons the pad immediately (covers touch laptops + web quirks)
	if not _visible:
		if event is InputEventScreenTouch and event.pressed:
			_build()
			_mouse_finger = event.index  # the engine already sent this finger's click; from here its lift is ours to send
			_mouse_at = raw
		return

	if event is InputEventScreenTouch and event.pressed:
		var action := _get_button_at(event.position)
		if action != "":
			_touch_map[event.index] = action
			_press_action(action)
		elif _mouse_finger == -1:
			_mouse_finger = event.index
			_send_mouse(raw, true)
	elif event is InputEventScreenTouch:
		if _touch_map.has(event.index):
			_release_action(_touch_map[event.index])
			_touch_map.erase(event.index)
		elif event.index == _mouse_finger:
			_mouse_finger = -1
			_send_mouse(raw, false)
	elif _touch_map.has(event.index):
		var old_action: String = _touch_map[event.index]
		var new_action := _get_button_at(event.position)
		if new_action != old_action:
			_release_action(old_action)
			if new_action != "":
				_touch_map[event.index] = new_action
				_press_action(new_action)
			else:
				_touch_map.erase(event.index)
	elif event.index == _mouse_finger:
		_move_mouse(raw, event.relative, MOUSE_BUTTON_MASK_LEFT)


## A finger off every button is a click, as the engine would have sent it: move there first, so the row under it lights up.
func _send_mouse(at: Vector2, pressed: bool) -> void:
	if pressed:
		_move_mouse(at, Vector2.ZERO, 0)
	_mouse_at = at
	var click := InputEventMouseButton.new()
	click.device = EMULATED_MOUSE
	click.button_index = MOUSE_BUTTON_LEFT
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	click.pressed = pressed
	click.position = at
	click.global_position = at
	Input.parse_input_event(click)


func _move_mouse(at: Vector2, relative: Vector2, mask: int) -> void:
	_mouse_at = at
	var motion := InputEventMouseMotion.new()
	motion.device = EMULATED_MOUSE
	motion.position = at
	motion.global_position = at
	motion.relative = relative
	motion.button_mask = mask
	Input.parse_input_event(motion)


func _get_button_at(pos: Vector2) -> String:
	for action in _buttons:
		var btn = _buttons[action]
		var dist = pos.distance_to(btn["pos"])
		if dist < btn["radius"] * 1.3:  # Slightly generous hitbox
			return action
	return ""


func _press_action(action: String) -> void:
	_send_button(action, true)


func _release_action(action: String) -> void:
	_send_button(action, false)


func _send_button(action: String, pressed: bool) -> void:
	var index: int = BUTTON_FOR.get(action, JOY_BUTTON_INVALID)
	if _buttons.has(action):
		var btn: Dictionary = _buttons[action]
		btn["pressed"] = pressed
		if btn.has("visual"):
			btn["visual"].modulate.a = PRESSED_OPACITY / OPACITY if pressed else 1.0
		index = btn.get("joypad_button", index)
	var ev := InputEventJoypadButton.new()
	ev.device = RealPads.TOUCH_ID
	ev.button_index = index
	ev.pressed = pressed
	ev.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)
