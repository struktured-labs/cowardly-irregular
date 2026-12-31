extends Control
class_name CompanionMenuPopup

## The companion's field-menu tip: a small bobbing figure and one speech bubble, seated in a corner clear of every menu row.
## The line is one of CompanionAsk's answers; the topic rotates per open and a line is never spoken twice running.

signal dismissed()

## Facts merged into every suggestion, for a test that must plant a line too long to seat anywhere.
static var extra_context: Dictionary = {}
const SUGGEST_TOPICS := [
	CompanionAsk.TOPIC_WHERE_NEXT,
	CompanionAsk.TOPIC_THIS_AREA,
	CompanionAsk.TOPIC_ENEMIES,
	CompanionAsk.TOPIC_RULES_TIPS,
]
## Corners in the order they are tried.
const CORNERS := ["bottom_right", "top_right", "bottom_left", "top_left"]

const SPRITE_PX := 128.0
## The battle sheet's own idle rate.
const IDLE_FPS := 6.0
const BUBBLE_W := 300.0
const PAD := 10.0
const SPRITE_OVERLAP := 20.0
const MARGIN := 10.0
const NAME_FONT := 14
## Tried in order; no small print, since anything under 14 draws at the pixel face's ~7 px step at 100%.
const BODY_FONTS := [14]
const MAX_HEIGHT_SHARE := 0.42
## At large Text Size the card narrows to the room beside the menu, then stands him above a bubble in the free strip.
const MIN_BUBBLE_W := 180.0
const NARROW_STEP := 20.0
const STACKED_HEIGHT_SHARE := 0.9
const SLIDE_PX := 56.0
const IN_SECONDS := 0.38
const OUT_SECONDS := 0.18
const BOB_PX := 4.0
const BOB_SECONDS := 0.55

## A test pins this; null draws a fresh one per open.
static var rng: RandomNumberGenerator = null
static var _last_line: String = ""
static var _opens: int = 0
static var _idle_frames_cache: Array = []

var _card: Control = null
var _figure: TextureRect = null
var _text_label: Label = null
var _name_label: Label = null
var _frames: Array = []
var _frame_at: int = 0
var _frame_clock: float = 0.0
var _home: Vector2 = Vector2.ZERO
var _corner: String = ""
var _line: String = ""
var _slide: Tween = null
var _bob: Tween = null
var _dismissing: bool = false


## A length at the current Text Size; identity at 100%.
static func k(v: float) -> float:
	return roundf(v * float(TextScale.scaled(100)) / 100.0)


## He is with the party and the player has not turned the tips off.
static func enabled() -> bool:
	if not CompanionAsk.is_available():
		return false
	return not ("companion_menu_tips" in GameState) or bool(GameState.companion_menu_tips)


static func reset_rotation() -> void:
	_last_line = ""
	_opens = 0


static func last_line() -> String:
	return _last_line


## The next tip: this open's topic, or the next topic whose answer differs from the line he spoke last.
static func next_suggestion(context: Dictionary = {}) -> String:
	var ctx := context.duplicate()
	ctx.merge(extra_context, true)
	ctx["brief"] = true
	if not (ctx.get("rng") is RandomNumberGenerator) and rng != null:
		ctx["rng"] = rng
	var start: int = _opens % SUGGEST_TOPICS.size()
	_opens += 1
	var chosen := ""
	for attempt in 3:
		var answers: Dictionary = {}
		for t in CompanionAsk.get_topics(ctx):
			answers[str(t["id"])] = str(t["answer"]).strip_edges()
		for step in SUGGEST_TOPICS.size():
			var line := str(answers.get(SUGGEST_TOPICS[(start + step) % SUGGEST_TOPICS.size()], ""))
			if line == "":
				continue
			if chosen == "":
				chosen = line
			if line != _last_line:
				_last_line = line
				return line
	_last_line = chosen
	return chosen


## The first corner of `bounds` where a `card`-sized box touches nothing in `keep_out`; ok is false when none is free.
static func pick_corner(card: Vector2, bounds: Rect2, keep_out: Array, margin: float = MARGIN) -> Dictionary:
	if card.x + 2.0 * margin <= bounds.size.x and card.y + 2.0 * margin <= bounds.size.y:
		for corner in CORNERS:
			var at := Vector2(bounds.position.x + margin, bounds.position.y + margin)
			if str(corner).ends_with("right"):
				at.x = bounds.end.x - margin - card.x
			if str(corner).begins_with("bottom"):
				at.y = bounds.end.y - margin - card.y
			var rect := Rect2(at, card)
			var free := true
			for other in keep_out:
				if other is Rect2 and rect.intersects(other as Rect2):
					free = false
					break
			if free:
				return {"ok": true, "corner": corner, "rect": rect}
	return {"ok": false, "corner": "", "rect": Rect2()}


## His idle frames off the battle sheet (the manifest names them), else his portrait, else nothing.
static func idle_frames() -> Array:
	if not _idle_frames_cache.is_empty():
		return _idle_frames_cache
	var out: Array = []
	var first: AtlasTexture = HybridSpriteLoader.monster_frame_texture(CompanionData.ID, "idle")
	if first != null and first.atlas != null:
		out.append(first)
		var next_x: float = first.region.position.x + first.region.size.x
		if next_x + first.region.size.x <= float(first.atlas.get_width()):
			var second := AtlasTexture.new()
			second.atlas = first.atlas
			second.region = Rect2(Vector2(next_x, first.region.position.y), first.region.size)
			out.append(second)
	elif ResourceLoader.exists(CompanionData.PORTRAIT):
		var portrait := load(CompanionData.PORTRAIT) as Texture2D
		if portrait != null:
			out.append(portrait)
	_idle_frames_cache = out
	return out


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func shown_text() -> String:
	return _line


func corner() -> String:
	return _corner


func is_dismissing() -> bool:
	return _dismissing


## Where the card rests once the slide is done, in global coordinates.
func card_rect() -> Rect2:
	if _card == null:
		return Rect2()
	return Rect2(global_position + _home, _card.size)


## Seats the card in a free corner of `bounds` and slides it in. False (and nothing shown) when no corner is free.
func present(line: String, bounds: Rect2, keep_out: Array) -> bool:
	if _card != null or _dismissing:
		return false
	_line = line
	var font: Font = UiFont.display()
	var plan: Dictionary = {}
	for shape in _shapes():
		var layout := _layout(line, int(BODY_FONTS[0]), font, float(shape["bubble_w"]), float(shape["sprite"]), bool(shape["stacked"]))
		var seat := pick_corner(layout["card"], bounds, keep_out, k(MARGIN))
		if bool(seat["ok"]) and float(layout["card"].y) <= bounds.size.y * float(shape["share"]):
			plan = layout
			plan["seat"] = seat
			break
	if plan.is_empty():
		visible = false
		return false
	visible = true
	_corner = str(plan["seat"]["corner"])
	_home = (plan["seat"]["rect"] as Rect2).position - global_position
	_build_card(plan)
	_slide_in()
	return true


## The card shapes to try, widest first: as authored, then narrowed with his figure at its own size, then stacked.
static func _shapes() -> Array:
	var out: Array = [{"bubble_w": k(BUBBLE_W), "sprite": k(SPRITE_PX), "stacked": false, "share": MAX_HEIGHT_SHARE}]
	for stacked in [false, true]:
		var w := k(BUBBLE_W)
		while w >= MIN_BUBBLE_W:
			out.append({"bubble_w": w, "sprite": SPRITE_PX, "stacked": stacked, "share": STACKED_HEIGHT_SHARE if stacked else MAX_HEIGHT_SHARE})
			w -= NARROW_STEP
	return out


## Sizes for one body font: the bubble as tall as the wrapped line needs, the figure beside it or above it.
func _layout(line: String, base: int, font: Font, bubble_w: float = -1.0, sprite: float = -1.0, stacked: bool = false) -> Dictionary:
	var fs: int = TextScale.scaled(CompanionAskMenu.read_px(base))
	var name_fs: int = TextScale.scaled(CompanionAskMenu.read_px(NAME_FONT))
	var pad := k(PAD)
	if bubble_w <= 0.0:
		bubble_w = k(BUBBLE_W)
	if sprite <= 0.0:
		sprite = k(SPRITE_PX)
	var text_w := bubble_w - 2.0 * pad
	var name_h: float = float(name_fs) * 1.4 if font == null else font.get_height(name_fs)
	var text_h: float = float(fs) * 1.4
	if font != null:
		text_h = font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, text_w, fs, -1, WorldToast.BREAK_FLAGS).y
	var bubble_h := pad + name_h + 2.0 + text_h + pad
	var card := Vector2(bubble_w + sprite - k(SPRITE_OVERLAP), maxf(bubble_h, sprite))
	if stacked:
		card = Vector2(maxf(bubble_w, sprite), sprite + bubble_h)
	return {"card": card, "bubble": Vector2(bubble_w, bubble_h), "text": Vector2(text_w, text_h), "name_h": name_h, "font": fs, "sprite": sprite, "stacked": stacked}


func _build_card(plan: Dictionary) -> void:
	var on_right := _corner.ends_with("right")
	var card_size: Vector2 = plan["card"]
	var bubble_size: Vector2 = plan["bubble"]
	var sprite: float = plan["sprite"]
	var pad := k(PAD)
	_card = Control.new()
	_card.name = "Card"
	_card.size = card_size
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)

	_frames = idle_frames()
	_figure = TextureRect.new()
	_figure.name = "Figure"
	_figure.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_figure.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_figure.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_figure.size = Vector2(sprite, sprite)
	## The sheet is drawn facing left; he looks at his own bubble either way.
	_figure.flip_h = not on_right
	_figure.position = Vector2(card_size.x - sprite if on_right else 0.0, card_size.y - sprite)
	if bool(plan.get("stacked", false)):
		_figure.position.y = 0.0
	if not _frames.is_empty():
		_figure.texture = _frames[0]
	_card.add_child(_figure)

	var bubble: Control = RetroPanel.create_panel(int(bubble_size.x), int(bubble_size.y),
		CompanionAskMenu.BOX_BG, RetroPanel.BORDER_LIGHT, RetroPanel.BORDER_SHADOW)
	bubble.name = "Bubble"
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.position = Vector2(0.0 if on_right else card_size.x - bubble_size.x, card_size.y - bubble_size.y)
	if bool(plan.get("stacked", false)):
		bubble.position.x = card_size.x - bubble_size.x if on_right else 0.0
	_card.add_child(bubble)
	for part in bubble.get_children():
		if part is Control:
			(part as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE

	_name_label = Label.new()
	_name_label.name = "Speaker"
	_name_label.text = CompanionData.DISPLAY_NAME
	_name_label.add_theme_font_size_override("font_size", TextScale.scaled(CompanionAskMenu.read_px(NAME_FONT)))
	_name_label.add_theme_color_override("font_color", CompanionAskMenu.NAME_COLOR)
	_name_label.position = Vector2(pad, pad - 2.0)
	_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.add_child(_name_label)

	_text_label = Label.new()
	_text_label.name = "Line"
	_text_label.text = _line
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.add_theme_font_size_override("font_size", int(plan["font"]))
	_text_label.add_theme_color_override("font_color", CompanionAskMenu.TEXT_COLOR)
	_text_label.position = Vector2(pad, pad + float(plan["name_h"]) + 2.0)
	_text_label.size = plan["text"]
	_text_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble.add_child(_text_label)


func _slide_in() -> void:
	var from := _home + Vector2(0.0, k(SLIDE_PX) if _corner.begins_with("bottom") else -k(SLIDE_PX))
	_card.position = from
	_card.modulate.a = 0.0
	_slide = create_tween()
	_slide.set_parallel(true)
	_slide.tween_property(_card, "position", _home, IN_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_slide.tween_property(_card, "modulate:a", 1.0, IN_SECONDS * 0.5)
	var rest_y := _figure.position.y
	_bob = create_tween().set_loops()
	_bob.tween_property(_figure, "position:y", rest_y - k(BOB_PX), BOB_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_bob.tween_property(_figure, "position:y", rest_y, BOB_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _process(delta: float) -> void:
	if _figure == null or _frames.size() < 2:
		return
	_frame_clock += delta
	var step := 1.0 / IDLE_FPS
	if _frame_clock >= step:
		_frame_clock = fmod(_frame_clock, step)
		_frame_at = (_frame_at + 1) % _frames.size()
		_figure.texture = _frames[_frame_at]


## Slides back out and frees itself. Safe mid-slide, and safe to call twice.
func dismiss() -> void:
	if _dismissing:
		return
	_dismissing = true
	if _slide != null and _slide.is_valid():
		_slide.kill()
	if _card == null or not is_inside_tree():
		_finish()
		return
	var to := _home + Vector2(0.0, k(SLIDE_PX) if _corner.begins_with("bottom") else -k(SLIDE_PX))
	_slide = create_tween()
	_slide.set_parallel(true)
	_slide.tween_property(_card, "position", to, OUT_SECONDS).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_slide.tween_property(_card, "modulate:a", 0.0, OUT_SECONDS)
	_slide.chain().tween_callback(_finish)


func _finish() -> void:
	dismissed.emit()
	queue_free()


## Leaves a closing menu and finishes its exit on a layer of its own, which goes with it.
func dismiss_detached(layer_index: int = 50) -> void:
	if _dismissing:
		return
	var tree := get_tree() if is_inside_tree() else null
	if tree == null or tree.root == null or _card == null:
		dismiss()
		return
	var layer := CanvasLayer.new()
	layer.name = "CompanionMenuPopupExit"
	layer.layer = layer_index
	tree.root.add_child(layer)
	var at := card_rect().position
	var was := _card.position - _home
	reparent(layer, false)
	position = Vector2.ZERO
	_home = at
	_card.position = at + was
	dismissed.connect(layer.queue_free)
	dismiss()
