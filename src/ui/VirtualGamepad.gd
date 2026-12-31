extends CanvasLayer
class_name VirtualGamepadClass

## The phone's buttons (struktured 2026-12-24: "The cell phone interface is still terrible"). TouchLayout says where they sit:
## in the bars beside the picture, or below it when the phone is upright, so nothing covers the game. Only the buttons that do
## something in this moment are shown, each with a word and the letter the prompts use.
## Presses real pad buttons (RealPads.TOUCH_ID), so everything a pad reaches, it reaches, and prompts name its buttons.

## Advance is dim while a press on it would take no further action.
var _can_advance: bool = true
const TONES := {"go": Color(0.09, 0.44, 0.32), "stop": Color(0.65, 0.20, 0.27), "turn": Color(0.24, 0.34, 0.63), "calm": Color(0.29, 0.31, 0.41)}
const COVER := Color(0.055, 0.055, 0.09)
const EMULATED_MOUSE := -1  # the device id the engine gives a mouse made from a finger
const CONTEXT_POLL := 0.12
const STICK_DEAD := 0.22
const STICK_RUN := 0.94  # pushed all the way: run
const STICK_STEP := 0.45  # off the field the stick is a d-pad, and this far counts as a press
const DPAD := {"ui_up": JOY_BUTTON_DPAD_UP, "ui_down": JOY_BUTTON_DPAD_DOWN, "ui_left": JOY_BUTTON_DPAD_LEFT, "ui_right": JOY_BUTTON_DPAD_RIGHT}

## The picture inside what the root viewport renders, as x, y, width, height from 0 to 1. Whole unless the bars are ours.
static var picture_uv := Vector4(0, 0, 1, 1)

var _visible := false
var _buttons: Dictionary = {}  # key -> {name, button, word, tone, pos, radius, pressed}, in the picture's own coordinates
var _touch_map: Dictionary = {}  # touch_index -> button key
var _context := ""
var _scale: float = 1.0  # picture pixels in one thumb pixel
var _built_for: Vector2 = Vector2.ZERO
var _bars: Array[Rect2] = []
var _shift: Vector2 = Vector2.ZERO  # window pixels the picture is moved from where the engine centres it
var _listens_to_window := false
var _face: Control = null
var _poll: float = 0.0
var _mouse_at: Vector2 = Vector2.ZERO
var _mouse_finger: int = -1  # the finger standing in for the mouse, off every button
var _stick_zone := Rect2()
var _stick_home = null  # Vector2, or null where nothing steers
var _stick_finger: int = -1
var _stick_from: Vector2 = Vector2.ZERO
var _stick_now: Vector2 = Vector2.ZERO
var _stick_step := ""
var _running := false


func _ready() -> void:
	layer = 126  # over every screen but How to Play, which has a close of its own
	## window_input, not _input: a tutorial tip takes every event before an autoload sees it, a finger's lift included.
	if get_viewport() == get_tree().root:
		_listens_to_window = true
		get_tree().root.window_input.connect(_on_window_input)
	get_viewport().size_changed.connect(_on_viewport_resized)
	# Auto-detect touch device
	if _is_touch_device() and not OS.has_feature("android_tv"):
		_build()


func _is_touch_device() -> bool:
	# REAL touch detection only — the old `web` blanket painted permanent
	# touch buttons over every desktop-browser player's screen. A false
	# negative recovers instantly: the first ScreenTouch event shows the pad.
	return DisplayServer.is_touchscreen_available()


## One build path, so the first-touch recovery, a turned phone and a new screen cannot drift apart.
func _build() -> void:
	_visible = true
	_context = _read_context()
	var window: Vector2 = _window_size()
	_shift = Vector2.ZERO
	_shift = TouchLayout.picture_shift(window, _picture(), _thumb()) if _may_take_the_bars() else Vector2.ZERO
	var picture := _picture()
	var to_picture := _to_picture()
	_built_for = window
	_scale = _thumb() * to_picture.get_scale().x
	var plan := TouchLayout.plan(window, picture, _context, _thumb())
	_buttons.clear()
	for b in plan["buttons"]:
		_buttons[b["key"]] = {"name": b["name"], "button": b["button"], "word": b["word"], "tone": b["tone"],
			"pos": to_picture * (b["at"] as Vector2), "radius": b["radius"] * to_picture.get_scale().x, "pressed": false}
	_stick_home = to_picture * (plan["stick"] as Vector2) if plan["stick"] != null else null
	_stick_zone = to_picture * (plan["stick_zone"] as Rect2)
	if _face == null or not is_instance_valid(_face):
		_face = Control.new()
		_face.name = "Face"
		_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_face.draw.connect(_draw_face)
		add_child(_face)
	_take_the_bars(window, picture, to_picture)
	_face.queue_redraw()
	_grow_the_text(_scale)
	_teach_the_words()
	_announce(true)
	print("[TOUCH] %s: %s, picture %s in %s, bars %s" % [_context, ", ".join(PackedStringArray(_buttons.values().map(func(b): return b["name"]))), picture, window, "ours" if not _bars.is_empty() else "none"])


## A prompt says what the button says. Where a menu wants L, R, X or Y the letter IS the name, so those keep it.
func _teach_the_words() -> void:
	var words := {}
	for key in _buttons:
		if _buttons[key]["word"] != "" and _buttons[key]["button"] != JOY_BUTTON_INVALID:
			words[int(_buttons[key]["button"])] = _buttons[key]["word"]
	if words == RealPads.touch_words:
		return
	RealPads.touch_words = words
	if RealPads.touch_pad:
		_tell_the_prompts(true)


## `per_thumb`: picture pixels in one thumb pixel. A phone held sideways has 1.8 of them, upright 3.3, a tablet 1.2.
func _grow_the_text(per_thumb: float) -> void:
	var factor := 2.0 if per_thumb > 2.4 else (1.5 if per_thumb > 1.5 else 0.0)
	var smallest := roundi(11.0 * per_thumb) if factor == 1.5 else 0
	var row := 48 if factor > 0.0 else 0
	var target := ceili(44.0 * per_thumb)
	if factor == TextScale.touch_factor and smallest == TextScale.touch_min_px and row == TextScale.touch_row_px and target == TextScale.touch_target_px:
		return
	TextScale.touch_factor = factor
	TextScale.touch_min_px = smallest
	TextScale.touch_row_px = row
	TextScale.touch_target_px = target
	if GameState:
		GameState.text_size_scale_changed.emit.call_deferred(maxf(GameState.text_size_scale, factor))


func _tell_the_prompts(shown: bool) -> void:
	var ipm := get_node_or_null("/root/InputProfileManager")
	if ipm:
		ipm.input_device_changed.emit.call_deferred(shown)


## Window pixels in one thumb pixel. A browser and Android both draw at the screen's own density.
static func _thumb() -> float:
	if OS.has_feature("web"):
		return maxf(1.0, DisplayServer.screen_get_scale())
	if OS.has_feature("android"):
		return maxf(1.0, DisplayServer.screen_get_dpi() / 160.0)
	return 1.0


func _window_size() -> Vector2:
	return Vector2(get_window().size) if _listens_to_window else get_viewport().get_visible_rect().size


## From window pixels to the coordinates the whole game is laid out in. Bars lie at negative ones.
func _to_picture() -> Transform2D:
	return get_window().get_final_transform().affine_inverse() * Transform2D(0.0, -_shift) if _listens_to_window else Transform2D.IDENTITY


func _picture() -> Rect2:
	return _to_picture().affine_inverse() * get_viewport().get_visible_rect()


## THE BARS. The window goes on believing in its 16:9 picture; only the render server is told that the picture covers the whole
## window, shifted to its middle. Nothing the game lays out moves, and what pokes out of the picture is covered here.
## Window sets all three back on every resize, so this runs again after one.
func _take_the_bars(window: Vector2, picture: Rect2, to_picture: Transform2D) -> void:
	_bars.clear()
	picture_uv = Vector4(0, 0, 1, 1)
	if not _may_take_the_bars():
		return
	for bar in [Rect2(0, 0, picture.position.x, window.y), Rect2(picture.end.x, 0, window.x - picture.end.x, window.y),
			Rect2(0, 0, window.x, picture.position.y), Rect2(0, picture.end.y, window.x, window.y - picture.end.y)]:
		if bar.size.x >= 1.0 and bar.size.y >= 1.0:
			_bars.append(to_picture * bar)
	if _bars.is_empty():
		return
	_render_root(window, Rect2(Vector2.ZERO, window), picture.position)
	picture_uv = Vector4(picture.position.x / window.x, picture.position.y / window.y, picture.size.x / window.x, picture.size.y / window.y)


func _may_take_the_bars() -> bool:
	return _listens_to_window and DisplayServer.get_name() != "headless"


func _give_the_bars_back() -> void:
	if _bars.is_empty():
		return
	_bars.clear()
	picture_uv = Vector4(0, 0, 1, 1)
	_shift = Vector2.ZERO
	var picture := _picture()
	_render_root(picture.size, picture, Vector2.ZERO)


## `size`, `offset`: window pixels. With the "viewport" stretch (Android) the root renders one pixel per picture pixel instead.
func _render_root(size: Vector2, on_screen: Rect2, offset: Vector2) -> void:
	var root := get_window()
	var picture_scale: Vector2 = root.get_final_transform().get_scale()
	var density: Vector2 = picture_scale if root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS else Vector2.ONE
	var pixels: Vector2 = (size / picture_scale * density).round()
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_size(rid, int(pixels.x), int(pixels.y))
	RenderingServer.viewport_set_global_canvas_transform(rid, Transform2D(0.0, density, 0.0, offset / picture_scale * density))
	RenderingServer.viewport_attach_to_screen(rid, on_screen, root.get_window_id())


## The picture's part of a screenshot of the root, which holds the bars too while they are ours.
static func crop_to_picture(image: Image) -> Image:
	if image == null or picture_uv == Vector4(0, 0, 1, 1):
		return image
	return image.get_region(Rect2i(Vector2i(roundi(picture_uv.x * image.get_width()), roundi(picture_uv.y * image.get_height())),
		Vector2i(roundi(picture_uv.z * image.get_width()), roundi(picture_uv.w * image.get_height()))))


## Prompts follow the pad. The engine's own finger-to-mouse is off while it shows: it clicked whatever lay UNDER a button.
func _announce(shown: bool) -> void:
	if RealPads.touch_pad == shown:
		return
	RealPads.touch_pad = shown
	Input.emulate_mouse_from_touch = not shown
	if not shown:
		RealPads.touch_words = {}
		_grow_the_text(0.0)
	_tell_the_prompts(shown)


func _hide_pad() -> void:
	_teardown()
	_visible = false
	_give_the_bars_back()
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
		_handle_touch(event.xformed_by(_to_picture()), event.position - _shift)  # the engine still looks for the picture in the middle


## ⛔ LIFTS EVERY FINGER THE PAD IS STILL HOLDING. A release only ever arrives as a touch-UP event,
## so any path that ends a hold without one leaves the action pressed with nothing able to lift it.
func _release_all_touches() -> void:
	for idx in _touch_map.keys():
		_track_button(idx, "")
	_let_go_of_the_stick()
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
	_buttons.clear()
	_stick_home = null
	if _face != null and is_instance_valid(_face):
		_face.free()
	_face = null


func _on_viewport_resized() -> void:
	if not _visible:
		return
	if _window_size() != _built_for:
		_teardown()
		_build()
	## The Window sets the root back to its own picture AFTER this signal: without a second take the turned phone was squashed.
	_retake_the_bars.call_deferred()


func _retake_the_bars() -> void:
	if not _visible or _face == null:
		return
	_take_the_bars(_window_size(), _picture(), _to_picture())
	_face.queue_redraw()


func _process(delta: float) -> void:
	if not _visible:
		return
	var can_advance := _context != "battle" or Win98Menu.advance_has_room(get_tree())
	if can_advance != _can_advance:
		_can_advance = can_advance
		_face.queue_redraw()
	_poll += delta / maxf(Engine.time_scale, 0.0001)
	if _poll < CONTEXT_POLL:
		return
	_poll = 0.0
	# Never under a finger: a button must not change its meaning while it is held.
	if _touch_map.is_empty() and _stick_finger == -1 and _read_context() != _context:
		_teardown()
		_build()
	_mention_the_other_way()


## Upright everything works and nothing is large. Said once, and never again.
const TURN_FLAG := "phone_turn_mentioned"

func _mention_the_other_way() -> void:
	if not _context.begins_with("field") or GameState == null or GameState.game_constants.get(TURN_FLAG, false):
		return
	if _built_for.y > _built_for.x and TextScale.touch_factor >= 2.0 and Toast:
		GameState.game_constants[TURN_FLAG] = true
		Toast.show(self, "Turn your phone sideways for a bigger picture")


## Which screen the player is on, as TouchLayout.CONTEXTS names them.
func _read_context() -> String:
	var gl := get_node_or_null("/root/GameLoop")
	if gl == null:
		return "menu"
	var context := context_for(gl)
	return context + "_heal" if context.begins_with("field") and _healing_helps(gl.party) else context


## Someone is hurt and Auto-Heal could do something about it. Asked twice a second, for it plans the whole heal.
const HEAL_POLL_MS := 500
var _healing_asked_ms: int = -HEAL_POLL_MS
var _healing_answer: bool = false

func _healing_helps(party: Array) -> bool:
	var now := Time.get_ticks_msec()
	if now - _healing_asked_ms >= HEAL_POLL_MS:
		_healing_asked_ms = now
		_healing_answer = AutoHeal.can_act(party)
	return _healing_answer


static func context_for(gl: Node) -> String:
	if gl._autogrind_ui_open():
		return "menu"
	match gl.current_state:
		gl.LoopState.BATTLE:
			var scene = gl.current_scene
			if scene == null or not is_instance_valid(scene) or scene.get_node_or_null("VictoryResults") != null:
				return "scene"
			if gl._field_editor_open():
				return "menu"
			var talk = scene.get("_battle_dialogue")
			return "scene" if talk != null and is_instance_valid(talk) and talk.visible else "battle"
		gl.LoopState.AUTOGRIND:
			return "grind"
		gl.LoopState.CUTSCENE:
			return "scene"
		gl.LoopState.TITLE:
			return "menu" if gl._field_modal_open() else "title"
		gl.LoopState.EXPLORATION:
			if gl._a_screen_owns_the_field():
				return "menu"
			if InputLockManager.is_locked():
				return "scene"
			return "field_chat" if PartyChatSystem.has_available_chats() else "field"
	return "menu"


## The button itself supplies the circle. Use the same pixel lettering as L/R
## without changing the circled glyphs that prompts use in running text.
static func face_letter(button: int) -> String:
	var glyph := InputProfileManager.button_name_for_index(button, RealPads.TOUCH_NAME) if InputProfileManager else ""
	return glyph.replace("Ⓧ", "X").replace("Ⓨ", "Y")


func _draw_face() -> void:
	for bar in _bars:
		_face.draw_rect(bar.grow(1.0), COVER)
	var font := UiFont.of(_face)
	var solid := 1.0 if not _bars.is_empty() else 0.72
	for key in _buttons:
		var b: Dictionary = _buttons[key]
		var at: Vector2 = b["pos"]
		var r: float = b["radius"]
		var tone: Color = TONES[b["tone"]]
		var idle: bool = b["name"] == "advance" and not _can_advance
		if idle:
			tone = tone.darkened(0.55)
		if b["pressed"]:
			tone = tone.darkened(0.22)
		var over: bool = Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).grow(-r * 0.4).has_point(at)
		var rim := Color.WHITE if b["pressed"] else tone.lightened(0.46)
		var stroke := r * (0.11 if b["pressed"] else 0.055)
		_face.draw_circle(at, r, Color(tone, 0.86 if over else solid))
		_face.draw_arc(at, r - stroke * 0.5, 0.0, TAU, 40, rim, stroke, true)
		var word: String = b["word"]
		if word == "":  # a menu asks for this button by its letter
			_word(font, face_letter(b["button"]), at, r * 0.6, r * 1.7, 0.95)
		else:
			_word(font, word, at, r * 0.60, r * 1.72, 0.65 if idle else 1.0)
	if _stick_home != null:
		var base: Vector2 = _stick_from if _stick_finger != -1 else _stick_home
		var reach := TouchLayout.STICK_RADIUS * _scale
		var held := _stick_finger != -1
		var faint := 1.0 if held or not Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).intersects(Rect2(base - Vector2.ONE * reach, Vector2.ONE * reach * 2.0)) else 0.6
		_face.draw_circle(base, reach, Color(0.16, 0.18, 0.28, 0.5 * faint))
		_face.draw_arc(base, reach, 0.0, TAU, 48, Color(1, 1, 1, 0.45 * faint), maxf(1.5, reach * 0.03), true)
		if _context.begins_with("field"):
			_face.draw_circle(base + _stick_vector() * reach * 0.62, reach * 0.44, Color(0.82, 0.84, 0.92, 0.9 if held else 0.55 * faint))
		else:
			_draw_dpad(base, reach)


func _draw_dpad(base: Vector2, reach: float) -> void:
	for direction: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		var active := step_for(direction) == _stick_step
		var center := base + direction * reach * 0.66
		var wing := direction.orthogonal() * reach * 0.16
		var back := center - direction * reach * 0.10
		var tip := center + direction * reach * 0.14
		_face.draw_circle(center, reach * 0.30, Color("abeed6") if active else Color("26314d"))
		_face.draw_colored_polygon(PackedVector2Array([back - wing, tip, back + wing]), COVER if active else Color.WHITE)


## A long word may be a little narrower than the letters on OK. Keep
## three quarters of its proportions so Advance still has readable capitals.
static func word_fit(width: float, height: float, measured: float, ascent: float) -> Vector2:
	var vertical := height / maxf(1.0, ascent)
	var horizontal := minf(vertical, width / maxf(measured, 1.0))
	return Vector2(horizontal, minf(vertical, horizontal / 0.75))


## `text` centred on `at`, as big as `height` allows inside `width`.
func _word(font: Font, text: String, at: Vector2, height: float, width: float, alpha: float) -> void:
	if text == "":
		return
	# The bitmap face snaps to whole steps. Fit its actual ink with a draw
	# transform so a seven-letter word cannot snap back out over the rim.
	var px := maxi(UiFont.nominal() * 2, roundi(height))
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var fit := word_fit(width, height, w, font.get_ascent(px))
	_face.draw_set_transform(at, 0.0, fit)
	var baseline := Vector2(-w * 0.5, (font.get_ascent(px) - font.get_descent(px)) * 0.5)
	_face.draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(1, 1, 1, alpha))
	_face.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Only where no window feeds it (a test's SubViewport).
func _input(event: InputEvent) -> void:
	if not _listens_to_window and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		_handle_touch(event, event.position)


## `event` is in the picture's coordinates, `raw` in the window's, which is where a mouse event has to be sent.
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
			_track_button(event.index, action)
		elif _stick_finger == -1 and _stick_takes(event.position):
			_stick_finger = event.index
			# A field drag starts under the thumb. A menu arrow also accepts a tap.
			_stick_from = event.position if _context.begins_with("field") else _stick_home
			_move_the_stick(event.position)
		elif _mouse_finger == -1 and get_viewport().get_visible_rect().has_point(event.position):
			_mouse_finger = event.index
			_send_mouse(raw, true)
	elif event is InputEventScreenTouch:
		if _touch_map.has(event.index):
			_track_button(event.index, "")
		elif event.index == _stick_finger:
			_let_go_of_the_stick()
		elif event.index == _mouse_finger:
			_mouse_finger = -1
			_send_mouse(raw, false)
	elif _touch_map.has(event.index):
		_track_button(event.index, _get_button_at(event.position))
	elif event.index == _stick_finger:
		_move_the_stick(event.position)
	elif event.index == _mouse_finger:
		_move_mouse(raw, event.relative, MOUSE_BUTTON_MASK_LEFT)


## Two fingers can share a button while sliding between controls. Keep the
## pressed ring and the pad event paired until the last finger leaves.
func _track_button(index: int, action: String) -> void:
	var old: String = _touch_map.get(index, "")
	if old == action:
		return
	if old != "":
		_touch_map.erase(index)
		if not _touch_map.values().has(old):
			_release_action(old)
	if action != "":
		var held := _touch_map.values().has(action)
		_touch_map[index] = action
		if not held:
			_press_action(action)


## In the field the left thumb may land anywhere on its side. Elsewhere rows need their taps, so only the drawn stick answers.
func _stick_takes(at: Vector2) -> bool:
	if _stick_home == null:
		return false
	if at.distance_to(_stick_home) <= TouchLayout.STICK_RADIUS * _scale * 1.15:
		return true
	return _context.begins_with("field") and _stick_zone.has_point(at)


func _stick_vector() -> Vector2:
	if _stick_finger == -1:
		return Vector2.ZERO
	return ((_stick_now - _stick_from) / (TouchLayout.STICK_RADIUS * _scale)).limit_length(1.0)


func _move_the_stick(at: Vector2) -> void:
	_stick_now = at
	var push := _stick_vector()
	if _context.begins_with("field"):
		var walk := push if push.length() > STICK_DEAD else Vector2.ZERO
		_send_axis(JOY_AXIS_LEFT_X, walk.x)
		_send_axis(JOY_AXIS_LEFT_Y, walk.y)
		_run(push.length() >= STICK_RUN)
	else:
		_step_to(step_for(push))
	if _face != null:
		_face.queue_redraw()


static func step_for(push: Vector2) -> String:
	if push.length() < STICK_STEP:
		return ""
	if absf(push.x) > absf(push.y):
		return "ui_right" if push.x > 0.0 else "ui_left"
	return "ui_down" if push.y > 0.0 else "ui_up"


func _step_to(step: String) -> void:
	if step == _stick_step:
		return
	if _stick_step != "":
		_send_pad_button(DPAD[_stick_step], false)
	_stick_step = step
	if step != "":
		_send_pad_button(DPAD[step], true)


func _run(on: bool) -> void:
	if on == _running:
		return
	_running = on
	_send_pad_button(JOY_BUTTON_X, on)  # the dash button


func _let_go_of_the_stick() -> void:
	if _stick_finger == -1:
		return
	_stick_finger = -1
	_send_axis(JOY_AXIS_LEFT_X, 0.0)
	_send_axis(JOY_AXIS_LEFT_Y, 0.0)
	_run(false)
	_step_to("")
	if _face != null:
		_face.queue_redraw()


func _send_axis(axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = RealPads.TOUCH_ID
	ev.axis = axis
	ev.axis_value = value
	Input.parse_input_event(ev)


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
	var best := ""
	var nearest := INF
	for action in _buttons:
		var btn: Dictionary = _buttons[action]
		var dist: float = pos.distance_to(btn["pos"])
		if dist < btn["radius"] * 1.2 and dist < nearest:  # Slightly generous hitbox; the nearest where two touch
			best = action
			nearest = dist
	return best


func _press_action(action: String) -> void:
	_send_button(action, true)


func _release_action(action: String) -> void:
	_send_button(action, false)


func _send_button(action: String, pressed: bool) -> void:
	if not _buttons.has(action):
		return
	_buttons[action]["pressed"] = pressed
	if _buttons[action]["button"] == JOY_BUTTON_INVALID:  # no pad button does it alone
		var act := InputEventAction.new()
		act.action = action
		act.pressed = pressed
		Input.parse_input_event(act)
	else:
		_send_pad_button(_buttons[action]["button"], pressed)
	if _face != null:
		_face.queue_redraw()


func _send_pad_button(index: JoyButton, pressed: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = RealPads.TOUCH_ID
	ev.button_index = index
	ev.pressed = pressed
	ev.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)
