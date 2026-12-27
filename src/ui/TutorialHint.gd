extends CanvasLayer
class_name TutorialHint

## TutorialHint — non-intrusive first-time guidance popups.
## Shows a styled hint box at the top of screen, auto-dismisses or
## dismissed with any button press. Each hint fires once per save file.
##
## Usage:
##   TutorialHint.show_hint("autobattle_intro",
##       "Autobattle",
##       "Press F5 or L+R to open the Autobattle Editor. Design rules and let the system fight for you.")

signal hint_dismissed(hint_id: String)

## Singleton-style — hints shown across the session
static var _shown_hints: Dictionary = {}

## Active-hint count; battle _input handlers gate on is_any_active() so a dismiss press doesn't also fire a menu action.
static var _active_count: int = 0


static func is_any_active() -> bool:
	return _active_count > 0


## Session cache is not a save. It may hide a hint only when this file agrees, or when no file is loaded to disagree.
static func save_still_says_shown(hint_id: String) -> bool:
	var ml := Engine.get_main_loop()
	if ml == null or not (ml is SceneTree):
		return true
	var gs := (ml as SceneTree).root.get_node_or_null("GameState")
	if gs == null or not ("game_constants" in gs):
		return true
	return bool(gs.game_constants.get("tutorial_" + hint_id, false))

var _panel: PanelContainer
var _title_label: Label
var _body_label: Label
var _dismiss_label: Label
var _active: bool = false
var _current_hint_id: String = ""
var _auto_dismiss_timer: float = 0.0
## Blocks dismiss input for this many seconds after show — prevents mid-battle button-mashers from skipping a load-bearing hint (spotlight_unlock: playtest 2026-07-15 msg 2555).
var _min_dismiss_timer: float = 0.0
const AUTO_DISMISS_TIME: float = 8.0
const READY_DISMISS_TEXT: String = "Press any button to dismiss"
## Default sits above the game and below GameOverScreen (layer 99). Raised while that dimmer is up so the card stays readable.
const LAYER_ABOVE_GAME: int = 98
const LAYER_ABOVE_GAME_OVER: int = 100


var _saved_time_scale: float = 1.0

## ⛔ A HINT IS READ IN REAL SECONDS, AND `delta` IS BATTLE TIME. Battle runs Engine.time_scale at
## 0.25-0.375, so the 2.0 s min-dismiss lock (which swallows EVERY input) held a player 5-8 s, and
## the 8 s auto-dismiss lasted 21-32 s. Same defect MenuRepeat had; same fix — an injected clock,
## with `delta` only as the first frame's estimate.
var clock: Callable = func() -> float: return float(Time.get_ticks_usec()) / 1000000.0
var _last_t: float = -1.0

func _ready() -> void:
	layer = LAYER_ABOVE_GAME  # Above game, below game over — _sync_layer raises this when a Game Over dimmer is up
	add_to_group(Toast.HINT_GROUP)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false
	_sync_layer()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(200, 8)
	_panel.size = Vector2(880, 0)  # Auto-height
	if RealPads.touch_only():
		_panel.position.x = 100
		_panel.size.x = 1080

	# Style the panel
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.15, 0.92)
	style.border_color = Color(0.4, 0.35, 0.6, 0.8)
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(12)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", TextScale.scaled(16))
	_title_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.5))
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_title_label)

	_body_label = Label.new()
	_body_label.add_theme_font_size_override("font_size", TextScale.scaled(16 if RealPads.touch_only() else 14))  # the face grows in whole steps: 21 px draws like 14
	_body_label.add_theme_color_override("font_color", Color(0.85, 0.82, 0.75))
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	UiFont.as_body(_body_label)  # a hint is sentences: the reading tier, not the pixel face's whole steps
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_body_label)

	_dismiss_label = Label.new()
	_dismiss_label.text = "Press any button to dismiss"
	_dismiss_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_dismiss_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5, 0.7))
	_dismiss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_dismiss_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_dismiss_label)


func show_hint(hint_id: String, title: String, body: String, min_dismiss: float = 0.0) -> void:
	"""Show a tutorial hint if it hasn't been shown before."""
	# Belt-and-suspenders queue_free on early-return: hint_dismissed will not fire
	# (since _active stays false) so callers that depend on it for cleanup leak.
	if _shown_hints.get(hint_id, false) and save_still_says_shown(hint_id):
		queue_free()
		return
	if GameState and GameState.game_constants.get("tutorial_" + hint_id, false):
		queue_free()
		return

	# Mark as shown
	_shown_hints[hint_id] = true
	if GameState:
		GameState.game_constants["tutorial_" + hint_id] = true

	_current_hint_id = hint_id
	_title_label.text = title
	_body_label.text = body
	_auto_dismiss_timer = AUTO_DISMISS_TIME
	_min_dismiss_timer = maxf(0.0, min_dismiss)
	_last_t = -1.0
	_update_dismiss_label()
	visible = true
	_panel.position.y = PANEL_TOP
	_sync_layer()
	_seat()  # sized and placed before its first draw: a 0.8 census caught it 776 px tall on frame one

	# Input is blocked by _input consuming all events while _active
	_active = true
	_active_count += 1


## Countdown while _min_dismiss_timer > 0; standard prompt otherwise.
func _update_dismiss_label() -> void:
	if not is_instance_valid(_dismiss_label):
		return
	if _min_dismiss_timer > 0.0:
		_dismiss_label.text = "▶ [in %ds]" % ceili(_min_dismiss_timer)
	else:
		_dismiss_label.text = "Tap to close" if RealPads.touch_only() else READY_DISMISS_TEXT


## Yields its ground (a victory overlay docking under it) without spending its one showing: it shows again next time.
func step_aside() -> void:
	if not _active:
		return
	_shown_hints.erase(_current_hint_id)
	if GameState:
		GameState.game_constants.erase("tutorial_" + _current_hint_id)
	_dismiss()


func _dismiss() -> void:
	if not _active:
		return
	_active = false
	_active_count = maxi(0, _active_count - 1)

	# Input unblocked — _active = false stops consuming events

	if not is_instance_valid(_panel):
		hint_dismissed.emit(_current_hint_id)
		return

	visible = false
	hint_dismissed.emit(_current_hint_id)
	_current_hint_id = ""


## A hint waits on the player, so its body re-resolves its control tokens when a pad comes, goes or is rebound.
func follow_pad(raw_body: String, touch_body: String = "", remote_body: String = "") -> void:
	PadCaptionRefresh.watch(self, func(): _body_label.text = TutorialHints.words_of(raw_body, touch_body, remote_body))


func _exit_tree() -> void:
	# Freed while active (battle end / scene change) — release the input gate so it never sticks.
	if _active:
		_active = false
		_active_count = maxi(0, _active_count - 1)


func _process(delta: float) -> void:
	if not _active:
		return
	# Down only while shown: the arrival banner fades out under the hint, and a panel that climbed back would jump.
	# Game Over can open after the card is already up (the Autobattle tip under the dimmer, demo 2026-11-30).
	_sync_layer()
	_seat()

	var now: float = float(clock.call())
	var real_dt: float = delta if _last_t < 0.0 else maxf(0.0, now - _last_t)
	_last_t = now

	if _min_dismiss_timer > 0.0:
		_min_dismiss_timer = maxf(0.0, _min_dismiss_timer - real_dt)
		_update_dismiss_label()

	_auto_dismiss_timer -= real_dt
	if _auto_dismiss_timer <= 0:
		_dismiss()


func _input(event: InputEvent) -> void:
	if not _active:
		return

	# Block ALL input while hint is showing — nothing passes to battle
	get_viewport().set_input_as_handled()

	# Min-dismiss window: consume input (nothing leaks to battle) but do NOT dismiss yet.
	if _min_dismiss_timer > 0.0:
		return

	# Any keyboard / gamepad / mouse button dismisses
	# (Audit-fix 2026-05-04: mouse-only players had no way to close
	# tutorial hints — the dismiss handler skipped InputEventMouseButton.)
	if event is InputEventKey and event.pressed:
		_dismiss()
	elif event is InputEventJoypadButton and event.pressed:
		_dismiss()
	elif event is InputEventMouseButton and event.pressed:
		_dismiss()


## Size the panel to its content at its own width and seat it below the reserved HUD. A PanelContainer only grows, and an
## autowrap Label not yet sorted measures at width 0 (one word a line), so the labels get the panel's inner width first.
func _seat() -> void:
	if not is_inside_tree() or not is_instance_valid(_panel):
		return
	var inner_w: float = _panel.size.x - _panel.get_theme_stylebox("panel").get_minimum_size().x
	for l in [_title_label, _body_label, _dismiss_label]:
		(l as Label).size.x = inner_w
		(l as Label).update_minimum_size()  # a Label's resize does not drop the cached minimum the panel clamps to
	_panel.size = Vector2(_panel.size.x, 0.0)
	var view_h: float = get_viewport().get_visible_rect().size.y
	var clear: float = top_clear_of(_panel.position.x, _panel.size, _reserved_rects())
	if RealPads.touch_only() and clear + _panel.size.y > view_h:
		_panel.position.y = PANEL_TOP  # no room below the open menu: cover its title, not its rows and the party's HP
		return
	_panel.position.y = fit_on_screen(maxf(_panel.position.y, clear), _panel.size.y, view_h)


## The open panel's screen rect (empty when no hint is showing), so a toast can settle below it.
func panel_rect() -> Rect2:
	if not _active or not visible or not is_instance_valid(_panel):
		return Rect2()
	return Rect2(_panel.position, _panel.size)


## The panel's resting top; on a world arrival it shares that band with the quest tracker and the zone banner.
const PANEL_TOP: float = 8.0


## A visible Game Over dimmer is on layer 99; the card must climb above it or it disappears under the fade.
func _game_over_is_up() -> bool:
	if not is_inside_tree():
		return false
	for n in get_tree().get_nodes_in_group(OverworldMinimap.HUD_GROUP):
		if n is GameOverScreen and (n as CanvasLayer).visible:
			return true
	return false


func _sync_layer() -> void:
	layer = LAYER_ABOVE_GAME_OVER if _game_over_is_up() else LAYER_ABOVE_GAME


func _reserved_rects() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	for n in get_tree().get_nodes_in_group(OverworldMinimap.HUD_GROUP):
		if n.has_method("reserved_rect") and n.get_viewport() == get_viewport():  # another screen's HUD is not in the way
			var r: Rect2 = n.reserved_rect()
			if r.has_area():
				out.append(r)
	# An open command/field menu is never covered: the battle hint sat on the command menu (demo 2026-11).
	for m in get_tree().get_nodes_in_group("win98_menus"):
		if m is Control and (m as Control).is_visible_in_tree() and m.get_viewport() == get_viewport():
			var mr: Rect2 = (m as Control).get_global_rect()
			if mr.has_area():
				out.append(mr)
	return out


## The "New World" hint covered the arrival banner and cut the quest tracker off mid-word: start below any
## reserved HUD block in the panel's columns that would overlap it at PANEL_TOP.
## Never push the panel off the bottom edge while clearing a tall menu.
static func fit_on_screen(y: float, panel_h: float, view_h: float) -> float:
	return clampf(y, PANEL_TOP, maxf(PANEL_TOP, view_h - panel_h - 8.0))


## Repeats until no block is in the way: one pass missed a block listed BEFORE the one that pushed it down (field census, .802).
static func top_clear_of(panel_x: float, panel_size: Vector2, reserved: Array) -> float:
	var y := PANEL_TOP
	for _pass in reserved.size() + 1:
		var moved := false
		for r in reserved:
			var band := Rect2(panel_x, y, panel_size.x, maxf(panel_size.y, 1.0))
			if band.intersects(r):
				y = r.end.y + 6.0
				moved = true
		if not moved:
			break
	return y
