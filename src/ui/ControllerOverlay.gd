extends Control
class_name ControllerOverlay

var _button_labels: Dictionary = {}

const OVERLAY_SIZE = Vector2(320, 190)
const BG_COLOR = Color(0.05, 0.04, 0.08, 0.65)
const BORDER_COLOR = Color(0.4, 0.35, 0.5, 0.5)
const BUTTON_COLOR = Color(0.12, 0.10, 0.18, 0.7)
const BUTTON_HIGHLIGHT = Color(0.25, 0.35, 0.5, 0.9)
const TEXT_COLOR = Color(0.9, 0.9, 0.95)
const LABEL_COLOR = Color(1.0, 1.0, 0.4)  # Bright yellow for action labels
const LINE_COLOR = Color(0.5, 0.8, 0.5, 0.4)  # Green connecting lines
const HINT_COLOR = Color(0.5, 0.5, 0.6)
const BUTTON_RADIUS = 10.0

## Gap from the viewport's bottom-right corner. Matches GameLoop's old inline 330/200 exactly
## (OVERLAY_SIZE is 320x190), so this is the same placement, recomputed instead of baked.
const SCREEN_MARGIN := 10.0
const DPAD_SIZE = 12.0

const BODY_CENTER = Vector2(160, 105)
const BODY_SIZE = Vector2(280, 140)

const POS_DPAD = Vector2(75, 95)
## Which joypad button each drawn face circle IS (Godot: A south, B east, X west, Y north). Drawing and every context read this.
const FACE_BUTTON := {"a": JOY_BUTTON_B, "b": JOY_BUTTON_A, "x": JOY_BUTTON_Y, "y": JOY_BUTTON_X}
## The other drawn buttons, as the joypad button each IS.
const OTHER_BUTTON := {"l": JOY_BUTTON_LEFT_SHOULDER, "r": JOY_BUTTON_RIGHT_SHOULDER, "select": JOY_BUTTON_BACK, "start": JOY_BUTTON_START}
const POS_A = Vector2(258, 100)
const POS_B = Vector2(238, 120)
const POS_X = Vector2(238, 80)
const POS_Y = Vector2(218, 100)
const POS_L = Vector2(55, 42)
const POS_R = Vector2(265, 42)
const POS_SELECT = Vector2(130, 100)
const POS_START = Vector2(190, 100)
const POS_PLUS = Vector2(210, 55)
const POS_MINUS = Vector2(110, 55)

## Every text the legend draws is 11 px, the title at this baseline; their rects come from ONE measure (drawn_text_rects).
const TEXT_PX := 14
const TITLE := "CONTROLS"
const TITLE_BASELINE := 16.0

const BUTTON_POS = {
	"dpad": POS_DPAD, "a": POS_A, "b": POS_B, "x": POS_X, "y": POS_Y, "l": POS_L, "r": POS_R,
	"select": POS_SELECT, "start": POS_START, "plus": POS_PLUS, "minus": POS_MINUS,
}

const LABEL_OFFSETS = {
	"dpad": Vector2(-55, -25),
	"a": Vector2(15, -8),
	"b": Vector2(15, 12),
	"x": Vector2(15, -8),
	"y": Vector2(-70, -8),
	"l": Vector2(-10, -18),
	"r": Vector2(-10, -18),
	"select": Vector2(-15, 18),
	"start": Vector2(-15, 18),
	"plus": Vector2(15, -4),
	"minus": Vector2(-55, -4),
}


## The pixel 14px title's ink is taller than the 16 px baseline left for it; drop the pad
## (and grow the legend) so the title and the shoulder labels no longer print through each other.
static func chrome_shift(font: Font = null) -> float:
	var f: Font = font if font != null else UiFont.display()
	if f == null:
		return 0.0
	var title_bot: float = 1.0 + f.get_height(TEXT_PX)
	var shoulder_top: float = POS_L.y + LABEL_OFFSETS["l"].y - f.get_ascent(TEXT_PX)
	return maxf(0.0, title_bot + 2.0 - shoulder_top)


static func pad_size(font: Font = null) -> Vector2:
	return OVERLAY_SIZE + Vector2(0, chrome_shift(font))


## ⛔ WATCHES BOTH THINGS IT IS DERIVED FROM, AND WATCHED NEITHER. The corner was computed once by
## GameLoop at creation and this overlay is cached for a whole autogrind session, so a resize
## stranded it: measured 1280x720 -> 640x480, position (950, 520) unchanged, right edge 1270 and
## bottom 710 — the whole thing off screen on both axes. And every face letter is resolved per pad
## in _draw, while queue_redraw was reachable only from set_context, so a pad plugged in mid-session
## never reached the letters. Six other files already listen for joy_connection_changed; the one
## surface that draws the buttons was outside that convention.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = pad_size()
	scale = Vector2.ONE * overlay_scale()
	Input.joy_connection_changed.connect(_on_pad_changed)
	# Cached for a whole grind session, so a Text Size change made meanwhile must reach it, shown or hidden.
	if has_node("/root/GameState") and GameState.has_signal("text_size_scale_changed"):
		GameState.text_size_scale_changed.connect(_on_text_size_changed)
	get_viewport().size_changed.connect(_reanchor)
	_reanchor()
	var show = true
	if has_node("/root/GameState") and "show_controller_overlay" in GameState:
		show = GameState.show_controller_overlay
	visible = show


## Bottom-right with a uniform margin — the same corner GameLoop computed inline, moved here so one
## owner both places the overlay and can re-place it.
##
## ⚠️ CLAMPED, because a viewport narrower than the overlay would otherwise anchor it to a NEGATIVE
## corner, which is off screen exactly as much as the bug this replaces. A zero-sized viewport is
## left alone rather than given a hardcoded 1280x720 fallback: size_changed re-anchors it the moment
## the real size arrives, and a baked guess is the defect above in miniature.
func _reanchor() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var drawn := drawn_size()
	var pos := Vector2(
		maxf(0.0, vp.x - drawn.x - SCREEN_MARGIN),
		maxf(0.0, vp.y - drawn.y - SCREEN_MARGIN))
	## The bottom-right corner is also where the battle's PARTY panel ends, so the legend sat on top of
	## the last two members' HP/MP for the whole grind. Slide left of whatever the caller protects.
	if keep_clear_rect.get_area() > 0.0 and Rect2(pos, drawn).intersects(keep_clear_rect):
		pos.x = keep_clear_rect.position.x - drawn.x - SCREEN_MARGIN
		## A viewport too narrow to hold both keeps the overlay ON SCREEN: a legend pushed to a negative
		## corner is exactly the off-screen defect this function already exists to prevent.
		pos.x = maxf(0.0, pos.x)
	position = pos


## A screen rect this overlay must not cover. Zero area means no constraint, which is every caller that
## does not set one, so the bottom-right corner is unchanged for them.
var keep_clear_rect: Rect2 = Rect2()


## Set by the owner that can see BOTH surfaces; this overlay cannot find a battle's panel by itself.
func set_keep_clear_rect(rect: Rect2) -> void:
	if rect.is_equal_approx(keep_clear_rect):
		return
	keep_clear_rect = rect
	if is_inside_tree():
		_reanchor()


## The whole legend scales with Text Size: its letters sit at fixed offsets from the buttons, so growing the text alone
## would push every label off its button. Exactly 1.0 at 100%, so the authored 320x190 is unchanged there.
static func overlay_scale() -> float:
	return float(TextScale.scaled(100)) / 100.0


## The legend's on-screen footprint at the current Text Size: what anchoring and the keep-clear slide must place.
func drawn_size() -> Vector2:
	return pad_size() * scale


func _on_text_size_changed(_scale: float) -> void:
	scale = Vector2.ONE * overlay_scale()
	if is_inside_tree():
		_reanchor()
	queue_redraw()


## A pad arriving or leaving changes every face letter _draw resolves, and nothing else asks.
func _on_pad_changed(_device: int, _connected: bool) -> void:
	queue_redraw()


func set_context(context: Dictionary) -> void:
	_context_source = Callable()
	_button_labels = context
	queue_redraw()


## A context built from the live bindings: rebuilt whenever a pad comes, goes or is rebound.
func set_context_source(source: Callable) -> void:
	set_context(source.call())
	_context_source = source
	PadCaptionRefresh.watch(self, _rebuild_context)


var _context_source: Callable = Callable()


func _rebuild_context() -> void:
	if _context_source.is_valid():
		_button_labels = _context_source.call()
		queue_redraw()


## A picture of a gamepad with L and R helps nobody who holds a TV remote; the console's own line names its keys (first remote run, 2026-12-28).
static func draws_a_pad() -> bool:
	return not KeyLabel.remote_only()


func _draw() -> void:
	if not draws_a_pad():
		return
	var dy := Vector2(0, chrome_shift())
	var bg_rect = Rect2(Vector2.ZERO, pad_size())
	draw_rect(bg_rect, BG_COLOR)
	draw_rect(bg_rect, BORDER_COLOR, false, 1.0)

	var body_rect = Rect2(BODY_CENTER + dy - BODY_SIZE / 2, BODY_SIZE)
	draw_rect(body_rect, Color(0.08, 0.07, 0.12, 0.6), true)
	draw_rect(body_rect, Color(0.25, 0.2, 0.35, 0.4), false, 1.5)

	_draw_shoulder(POS_L, "l", true)
	_draw_shoulder(POS_R, "r", false)

	_draw_dpad(POS_DPAD)

	# The POSITIONS are physical; only the letters on them were Nintendo's. Index per FACE_GLYPHS.
	_draw_face_button(POS_A, _face_print(FACE_BUTTON["a"], "E"), "a")
	_draw_face_button(POS_B, _face_print(FACE_BUTTON["b"], "S"), "b")
	_draw_face_button(POS_X, _face_print(FACE_BUTTON["x"], "N"), "x")
	_draw_face_button(POS_Y, _face_print(FACE_BUTTON["y"], "W"), "y")

	_draw_small_button(POS_SELECT, "select")
	_draw_small_button(POS_START, "start")

	_draw_small_button(POS_PLUS, "plus", "+")
	_draw_small_button(POS_MINUS, "minus", "-")

	var title_font = UiFont.display()
	if title_font:
		draw_string(title_font, title_pos(title_font), TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_PX, HINT_COLOR)


## Centred over the pad, between the two shoulder labels: at (10, 16) it printed through the L shoulder's "Tier (L+R)".
static func title_pos(font: Font) -> Vector2:
	var w: float = font.get_string_size(TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_PX).x
	# Baseline sits at TITLE_BASELINE, but the ink starts at baseline - ascent; never let that
	# climb out of the legend (pixel 14px ascent is 18, so a 16 baseline put the title at y=-2).
	var y: float = maxf(TITLE_BASELINE, font.get_ascent(TEXT_PX) + 1.0)
	return Vector2(roundf((OVERLAY_SIZE.x - w) / 2.0), y)


static func label_pos(button_id: String, font: Font = null) -> Vector2:
	return BUTTON_POS.get(button_id, Vector2.ZERO) + LABEL_OFFSETS.get(button_id, Vector2(15, -5)) + Vector2(0, chrome_shift(font))


static func clamp_label_at(at: Vector2, text: String, font: Font = null) -> Vector2:
	var f: Font = font if font != null else UiFont.display()
	if f == null or text == "":
		return at
	var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_PX).x
	var h: float = f.get_height(TEXT_PX)
	var box: Vector2 = pad_size(f)
	at.x = clampf(at.x, 0.0, maxf(0.0, box.x - w))
	at.y = clampf(at.y, f.get_ascent(TEXT_PX), box.y - (h - f.get_ascent(TEXT_PX)))
	return at


static func _text_rect(font: Font, baseline: Vector2, text: String) -> Rect2:
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_PX).x
	return Rect2(baseline.x, baseline.y - font.get_ascent(TEXT_PX), w, font.get_height(TEXT_PX))


## Local rects of every string this context draws ("title" plus one per labelled button), as _draw places them.
static func drawn_text_rects(context: Dictionary, font: Font = null) -> Dictionary:
	var f: Font = font if font != null else UiFont.display()
	var out := {"title": _text_rect(f, title_pos(f), TITLE)}
	for id in context:
		if str(context[id]) != "" and BUTTON_POS.has(id):
			out[id] = _text_rect(f, clamp_label_at(label_pos(id, f), str(context[id]), f), str(context[id]))
	return out


## What THIS pad prints at a face position. With no pad the position itself is the only true
## answer — face_glyph_for_index would hand back the xbox table's letter as if it were neutral.
func _face_print(index: int, position_initial: String) -> String:
	if RealPads.none() or not InputProfileManager:
		return position_initial
	var g: String = InputProfileManager.face_glyph_for_index(index)
	return position_initial if g == "" or g == "?" else g


func _draw_face_button(pos: Vector2, letter: String, button_id: String) -> void:
	pos += Vector2(0, chrome_shift())
	var has_label = _button_labels.has(button_id) and _button_labels[button_id] != ""
	var color = BUTTON_HIGHLIGHT if has_label else BUTTON_COLOR
	draw_circle(pos, BUTTON_RADIUS, color)
	draw_arc(pos, BUTTON_RADIUS, 0, TAU, 24, Color(0.4, 0.35, 0.5, 0.5), 1.0)

	var font = UiFont.display()
	if font:
		draw_string(font, pos + Vector2(-4, 5), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, TEXT_COLOR)

	_draw_label_for(button_id, pos)


func _draw_shoulder(pos: Vector2, button_id: String, is_left: bool) -> void:
	pos += Vector2(0, chrome_shift())
	var has_label = _button_labels.has(button_id) and _button_labels[button_id] != ""
	var color = BUTTON_HIGHLIGHT if has_label else BUTTON_COLOR
	var rect = Rect2(pos - Vector2(25, 8), Vector2(50, 16))
	draw_rect(rect, color)
	draw_rect(rect, Color(0.4, 0.35, 0.5, 0.5), false, 1.0)

	var font = UiFont.display()
	if font:
		var letter = "L" if is_left else "R"
		draw_string(font, pos + Vector2(-3, 5), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, TEXT_COLOR)

	_draw_label_for(button_id, pos)


func _draw_dpad(center: Vector2) -> void:
	center += Vector2(0, chrome_shift())
	var s = DPAD_SIZE
	draw_rect(Rect2(center - Vector2(s * 1.5, s * 0.5), Vector2(s * 3, s)), BUTTON_COLOR)
	draw_rect(Rect2(center - Vector2(s * 0.5, s * 1.5), Vector2(s, s * 3)), BUTTON_COLOR)
	draw_rect(Rect2(center - Vector2(s * 1.5, s * 0.5), Vector2(s * 3, s)), Color(0.3, 0.25, 0.4, 0.4), false, 1.0)
	draw_rect(Rect2(center - Vector2(s * 0.5, s * 1.5), Vector2(s, s * 3)), Color(0.3, 0.25, 0.4, 0.4), false, 1.0)

	_draw_label_for("dpad", center)

func _draw_small_button(pos: Vector2, button_id: String, symbol: String = "") -> void:
	pos += Vector2(0, chrome_shift())
	var has_label = _button_labels.has(button_id) and _button_labels[button_id] != ""
	var color = BUTTON_HIGHLIGHT if has_label else BUTTON_COLOR
	draw_circle(pos, 6, color)
	draw_arc(pos, 6, 0, TAU, 16, Color(0.3, 0.25, 0.4, 0.4), 1.0)

	if symbol != "":
		var font = UiFont.display()
		if font:
			draw_string(font, pos + Vector2(-3, 4), symbol, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, TEXT_COLOR)

	_draw_label_for(button_id, pos)


func _draw_label_for(button_id: String, button_pos: Vector2) -> void:
	if not _button_labels.has(button_id) or _button_labels[button_id] == "":
		return

	var label_text = _button_labels[button_id]
	var at: Vector2 = clamp_label_at(label_pos(button_id), label_text)

	var font = UiFont.display()
	if font:
		# Connecting line + small dot at button end
		var line_end = at + Vector2(0, 6)
		draw_line(button_pos, line_end, LINE_COLOR, 1.0)
		draw_circle(button_pos, 2.0, LINE_COLOR)
		# Label text with shadow for readability
		draw_string(font, at + Vector2(1, 1), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_PX, Color(0, 0, 0, 0.5))
		draw_string(font, at, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_PX, LABEL_COLOR)


## Tier 0: the overlay is the ONLY thing on screen, so every label here must be reachable from
## GameLoop's AUTOGRIND branch. Speed+/Speed- were bound to nothing (dead since 2026-07-28, the
## same pair removed from the battle hint bar); Navigate reaches no d-pad handler; and Rules needs
## the dashboard, which tier 0 does not show — it is correct in the ludicrous context below.
static func autogrind_context() -> Dictionary:
	var ctx := {
		"l": "Tier (L+R)",
		"r": "Tier (L+R)",
	}
	# GameLoop toggles turbo on raw JOY_BUTTON_Y, the NORTH face; the label hung on the west circle until .926.
	ctx[face_id_for(JOY_BUTTON_Y)] = "Turbo"
	# Exit and Pause are ACTIONS in the grind branch (ui_cancel, battle_toggle_auto), so they sit where the player bound them.
	_put(ctx, action_id("ui_cancel", "b"), "Exit")
	_put(ctx, action_id("battle_toggle_auto", "select"), "Pause")
	return ctx


## The drawn button the action's first pad binding lands on, or `fallback` when none is drawn.
static func action_id(action: String, fallback: String) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var ipm: Node = tree.root.get_node_or_null(^"InputProfileManager") if tree else null
	if ipm == null:
		return fallback
	for idx in ipm.get_current_button_indices(action):
		var id := button_id_for(int(idx))
		if id != "":
			return id
	return fallback


## Any drawn button (face, shoulder, Select, Start) that IS joypad button `index`, or "".
static func button_id_for(index: int) -> String:
	var face := face_id_for(index)
	if face != "":
		return face
	for id in OTHER_BUTTON:
		if int(OTHER_BUTTON[id]) == index:
			return id
	return ""


## Two controls on one button share its label rather than one silently replacing the other.
static func _put(ctx: Dictionary, id: String, label: String) -> void:
	ctx[id] = label if not ctx.has(id) else "%s / %s" % [ctx[id], label]


## The drawn face circle that IS joypad button `index`, or "" when it is not a face button.
static func face_id_for(index: int) -> String:
	for id in FACE_BUTTON:
		if int(FACE_BUTTON[id]) == index:
			return id
	return ""

## Rules belongs where the DASHBOARD is up, because its classify_event maps JOY_BUTTON_START ->
## adjust_rules. The dashboard appears in ludicrous (GameLoop:5593) and at tier 1 (:6236); the
## overlay has no tier-1 context, so ludicrous is the only context here that can carry the label.
## ✅ REACHABLE AND GUARDED since cf0e0135 landed: `GameLoop:6890` connects the dashboard's
## `adjust_rules_requested` to `_on_dashboard_adjust_rules`, which opens the rules editor. This note
## used to say the opposite — correctly, when written — and a note that decays into claiming a
## WORKING control is dead is worse than none: the next reader deletes an honest label.
## `test_autogrind_adjust_rules_has_a_route_regression.test_the_live_dashboard_signal_is_connected`
## pins the connection, so this stays true without a second guard here.
static func autogrind_ludicrous_context() -> Dictionary:
	# The dashboard classifies Pause and Rules on RAW Back/Start; Exit is still the ui_cancel action.
	var ctx := {
		"l": "Tier (L+R)",
		"r": "Tier (L+R)",
		"select": "Pause",
		"start": "Rules",
	}
	_put(ctx, action_id("ui_cancel", "b"), "Exit")
	return ctx

