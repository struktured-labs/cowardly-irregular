class_name TouchLayout
extends RefCounted

## Where the phone's buttons sit, as pure geometry in window pixels. Held sideways they stand in the bars beside the 16:9
## picture, held upright below it; only a screen with no room for them (a tablet, a 16:9 phone) gets them over the edges.
## `thumb` is how many window pixels make one density-independent pixel, the unit a thumb is measured in.

## key: what the pad presses it as · button: the real one · word: what it does here.
const CATALOG := {
	"ok": {"key": "ui_accept", "button": JOY_BUTTON_B, "word": "OK", "tone": "go"},
	"talk": {"key": "ui_accept", "button": JOY_BUTTON_B, "word": "OK", "tone": "go"},
	"back": {"key": "ui_cancel", "button": JOY_BUTTON_A, "word": "Back", "tone": "stop"},
	"stop": {"key": "ui_cancel", "button": JOY_BUTTON_A, "word": "Stop", "tone": "stop"},
	"defer": {"key": "battle_defer", "button": JOY_BUTTON_LEFT_SHOULDER, "word": "Defer", "tone": "turn"},
	"advance": {"key": "battle_advance", "button": JOY_BUTTON_RIGHT_SHOULDER, "word": "Advance", "tone": "turn"},
	"chat": {"key": "battle_defer", "button": JOY_BUTTON_LEFT_SHOULDER, "word": "Chat", "tone": "calm"},
	"menu": {"key": "joy_3", "button": JOY_BUTTON_Y, "word": "Menu", "tone": "calm"},
	"heal": {"key": "field_auto_heal", "button": JOY_BUTTON_INVALID, "word": "Heal", "tone": "turn"},
	"speed": {"key": "joy_3", "button": JOY_BUTTON_Y, "word": "Speed", "tone": "calm"},
	"turbo": {"key": "joy_3", "button": JOY_BUTTON_Y, "word": "Turbo", "tone": "calm"},
	"repeat": {"key": "joy_2", "button": JOY_BUTTON_X, "word": "Repeat", "tone": "calm"},
	"auto": {"key": "battle_toggle_auto", "button": JOY_BUTTON_BACK, "word": "Auto", "tone": "calm"},
	"pause": {"key": "battle_toggle_auto", "button": JOY_BUTTON_BACK, "word": "Pause", "tone": "calm"},
	"rules": {"key": "ui_menu", "button": JOY_BUTTON_START, "word": "Rules", "tone": "calm"},
	"log": {"key": "battle_open_log", "button": JOY_BUTTON_LEFT_STICK, "word": "Log", "tone": "calm"},
	"x": {"key": "joy_3", "button": JOY_BUTTON_Y, "word": "", "tone": "calm"},
	"y": {"key": "joy_2", "button": JOY_BUTTON_X, "word": "", "tone": "calm"},
	"l": {"key": "battle_defer", "button": JOY_BUTTON_LEFT_SHOULDER, "word": "", "tone": "calm"},
	"r": {"key": "battle_advance", "button": JOY_BUTTON_RIGHT_SHOULDER, "word": "", "tone": "calm"},
	"select": {"key": "battle_toggle_auto", "button": JOY_BUTTON_BACK, "word": "", "tone": "calm"},
	"start": {"key": "ui_menu", "button": JOY_BUTTON_START, "word": "", "tone": "calm"},
}

## Per context: two columns, each read from the top and from the bottom, and whether a thumb steers.
const CONTEXTS := {
	"battle": {"left_top": ["auto", "speed"], "left_bottom": ["back", "defer"], "right_top": ["rules", "repeat"], "right_bottom": ["ok", "advance"], "stick": "upright", "upright_extra": ["log"]},
	"field": {"left_top": [], "left_bottom": [], "right_top": ["menu"], "right_bottom": ["talk"], "stick": "always"},
	"field_chat": {"left_top": ["chat"], "left_bottom": [], "right_top": ["menu"], "right_bottom": ["talk"], "stick": "always"},
	"field_heal": {"left_top": [], "left_bottom": [], "right_top": ["menu", "heal"], "right_bottom": ["talk"], "stick": "always"},
	"field_chat_heal": {"left_top": ["chat"], "left_bottom": [], "right_top": ["menu", "heal"], "right_bottom": ["talk"], "stick": "always"},
	"grind": {"left_top": ["pause"], "left_bottom": ["stop"], "right_top": ["rules"], "right_bottom": ["turbo"], "stick": "never"},
	"scene": {"left_top": [], "left_bottom": [], "right_top": [], "right_bottom": ["ok", "back"], "stick": "always"},
	"title": {"left_top": [], "left_bottom": [], "right_top": [], "right_bottom": ["ok", "back"], "stick": "always"},
	# Six buttons in one column leave only 42 dp each on a 320 dp screen.
	"menu": {"left_top": ["l", "select"], "left_bottom": [], "right_top": ["r", "start"], "right_bottom": ["ok", "back", "y", "x"], "stick": "always",
		"sideways_left_top": ["l", "select", "x"], "sideways_right_bottom": ["ok", "back", "y"]},
}

const RADIUS := 32.0
const BIG_RADIUS := 40.0
const GAP := 9.0
const EDGE := 7.0
const STICK_RADIUS := 60.0
const SIDE_STICK_BOTTOM := 76.0
## Below the picture, this much is room enough for the handheld layout.
const UPRIGHT_ROOM := 295.0
## Upright the picture hangs at the top, below the clock and the camera hole, and leaves the rest to the thumbs.
const UPRIGHT_TOP := 52.0


## How far the engine's centred picture is moved on this screen, in window pixels.
static func picture_shift(window: Vector2, picture: Rect2, thumb: float) -> Vector2:
	if window.y <= window.x or picture.position.y <= UPRIGHT_TOP * thumb:
		return Vector2.ZERO
	return Vector2(0, UPRIGHT_TOP * thumb - picture.position.y).round()


static func is_upright(window: Vector2, picture: Rect2, thumb: float) -> bool:
	return window.y > window.x and window.y - picture.end.y >= UPRIGHT_ROOM * thumb


## {"buttons": [{name, key, button, word, tone, at, radius}], "stick": Vector2 or null, "stick_zone": Rect2}
static func plan(window: Vector2, picture: Rect2, context: String, thumb: float) -> Dictionary:
	var ctx: Dictionary = CONTEXTS.get(context, CONTEXTS["menu"])
	var upright := is_upright(window, picture, thumb)
	var spots: Dictionary = _upright(window, picture, ctx, thumb) if upright else _sideways(window, picture, ctx, thumb)
	var buttons: Array = []
	for name in spots:
		var entry: Dictionary = (CATALOG[name] as Dictionary).duplicate()
		entry["name"] = name
		entry["at"] = spots[name][0]
		entry["radius"] = spots[name][1]
		buttons.append(entry)
	var steers: bool = ctx["stick"] == "always" or (ctx["stick"] == "upright" and upright)
	var home := Vector2((STICK_RADIUS + EDGE) * thumb, window.y - SIDE_STICK_BOTTOM * thumb)
	if upright:
		# Leave the lower right for Back and the second shortcut row above the stick.
		home.x = clampf(window.x * 0.23, (STICK_RADIUS + EDGE) * thumb, 100.0 * thumb)
		home.y = window.y - 84.0 * thumb
	var zone := Rect2()
	if steers:
		zone = Rect2(0, picture.end.y, window.x * 0.5, window.y - picture.end.y) if upright else Rect2(0, window.y * 0.3, window.x * 0.45, window.y * 0.7)
	return {"buttons": buttons, "stick": home if steers else null, "stick_zone": zone}


static func _sideways(window: Vector2, picture: Rect2, ctx: Dictionary, thumb: float) -> Dictionary:
	var out := {}
	for side in ["left", "right"]:
		var top: Array = ctx.get("sideways_" + side + "_top", ctx[side + "_top"])
		var bottom: Array = ctx.get("sideways_" + side + "_bottom", ctx[side + "_bottom"])
		var count := maxi(1, top.size() + bottom.size())
		var available := window.y - 2.0 * EDGE * thumb
		if side == "left" and ctx["stick"] == "always":
			available -= (SIDE_STICK_BOTTOM + STICK_RADIUS) * thumb
		var radius := minf(RADIUS * thumb, (available - (count - 1) * GAP * thumb) / (2.0 * count))
		var x := maxf(picture.position.x * 0.5, radius + EDGE * thumb)
		if side == "right":
			x = window.x - x
		var step := radius * 2.0 + GAP * thumb
		for i in top.size():
			out[top[i]] = [Vector2(x, EDGE * thumb + radius + step * i), radius]
		for i in bottom.size():
			out[bottom[i]] = [Vector2(x, window.y - EDGE * thumb - radius - step * i), radius]
	return out


static func _upright(window: Vector2, picture: Rect2, ctx: Dictionary, thumb: float) -> Dictionary:
	var out := {}
	var top: Array = ctx["left_top"] + ctx.get("upright_extra", []) + ctx["right_top"]
	var radius := minf(28.0 * thumb, window.x / maxi(1, top.size()) * 0.5 - GAP * thumb * 0.5)
	var y := picture.end.y + 12.0 * thumb + 28.0 * thumb
	for i in top.size():
		var x: float = window.x * (i + 0.5) / top.size() if top.size() > 2 else (46.0 * thumb if top[i] in ctx["left_top"] else window.x - (46.0 + 70.0 * ctx["right_top"].find(top[i])) * thumb)
		out[top[i]] = [Vector2(x, y), radius]
	var corner := window - Vector2(56.0, 98.0) * thumb
	var second := y + 28.0 * thumb + GAP * thumb + 30.0 * thumb
	var left_x := 46.0 * thumb
	var right_x := window.x - 46.0 * thumb
	for name in ctx["left_bottom"] + ctx["right_bottom"]:
		var tone: String = CATALOG[name]["tone"]
		if tone == "go":
			out[name] = [corner, BIG_RADIUS * thumb]
		elif tone == "stop":
			out[name] = [window - Vector2(128.0, 48.0) * thumb, RADIUS * thumb]
		elif name in ctx["left_bottom"]:
			out[name] = [Vector2(left_x, second), 30.0 * thumb]
			left_x += (60.0 + GAP) * thumb
		else:
			out[name] = [Vector2(right_x, second), 30.0 * thumb]
			right_x -= (60.0 + GAP) * thumb
	return out
