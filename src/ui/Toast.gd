extends RefCounted
class_name Toast

## Reusable top-banner toast. Call Toast.show(parent, "text") or use variants.
## Fires on CanvasLayer(layer=80). 0.3s fade-in, 2s hold, 0.5s fade-out.

const DEFAULT_COLOR := Color(1.0, 1.0, 0.4)
const SUCCESS_COLOR := Color(0.5, 1.0, 0.5)
const WARNING_COLOR := Color(1.0, 0.6, 0.3)
const DANGER_COLOR := Color(1.0, 0.4, 0.4)

# Tick 205: row offset between stacked toasts. Font-size 20 + 28px breathing room reads cleanly without crowding the screen.
const STACK_ROW_HEIGHT := 48.0
const BASE_Y := 80.0
const FONT_SIZE := 20
const PLATE_COLOR := Color(0.05, 0.05, 0.09, 0.82)
## The words and their shadow, this far apart, both stay inside the plate.
const SHADOW_PX := 2.0
# The band a single-line toast occupies. STACK_ROW_HEIGHT - LINE_BAND is the gap between rows.
const LINE_BAND := 40.0
# Tick 206: hard cap on visible stack so a burst of events (corruption cascade, status proc storm) can't fill the screen. Newer events are usually more relevant — evict oldest.
const MAX_STACK := 5

# Tick 205: track live toast layers so simultaneous events stack vertically instead of all rendering at y=80 as unreadable mush.
static var _active_layers: Array = []


## Side gutter a capped toast keeps from each screen edge, and the padding a short one keeps around its words.
const SIDE_MARGIN := 16.0
const TEXT_PAD := 12.0
## Space kept between a toast and a HUD block it settles under.
const HUD_GAP := 6.0
## TutorialHint joins this group so a toast can settle below an open hint (OverworldMinimap.HUD_GROUP is the HUD's).
const HINT_GROUP := &"tutorial_hints"
## A battle speech bubble joins this group: a toast seats clear of it, and the bubble steps clear of a toast (live_rects).
const SPEECH_GROUP := &"battle_speech_bubbles"
## A seated bubble floats this far up over its hold, so a toast keeps clear of where it will be, not only where it is.
const SPEECH_FLOAT_PX := 10.0
## A battle nameplate (BattleScene._add_name_plate): a toast keeps off it when a row allows, never at the cost of a toast (cowir-main 35994).
const NAMEPLATE_GROUP := &"battle_name_plates"
## Every open Win98Menu (it joins this in _ready): a toast keeps off the menu being chosen from, on the same soft terms.
const MENU_GROUP := &"win98_menus"


## The y of the first band [x, x+w) × `band_h` that overlaps no live toast and no HUD block already on screen; -1 if none
## fits above `view_h`. Candidates are the stack rows (BASE_Y + n rows), then the line just under each block in the way,
## so with nothing else up the rows are exactly the old stride.
static func _free_y(band_h: float, x: float = 0.0, w: float = 1280.0, view_h: float = 720.0, blocks: Array = [], vp: Viewport = null) -> float:
	var taken: Array = blocks.duplicate()
	var ys: Array = []
	for row in MAX_STACK:
		ys.append(BASE_Y + row * STACK_ROW_HEIGHT)
	for r in blocks:
		ys.append((r as Rect2).end.y + HUD_GAP)
	for live in _active_layers:
		if is_instance_valid(live) and (live as CanvasLayer).visible and (vp == null or not live.is_inside_tree() or live.get_viewport() == vp):
			var t := Rect2(float(live.get_meta("toast_x", 0.0)), float(live.get_meta("toast_y", BASE_Y)),
				float(live.get_meta("toast_w", 1280.0)), float(live.get_meta("toast_h", LINE_BAND)))
			taken.append(t)
			ys.append(t.end.y + STACK_ROW_HEIGHT - LINE_BAND)  # under a toast, the stack's own row gap
	ys.sort()
	for y in ys:
		if y < BASE_Y or y + band_h > view_h:
			continue
		var band := Rect2(x, y, w, band_h)
		var clear := true
		for r in taken:
			if band.intersects(r):
				clear = false
				break
		if clear:
			return y
	return -1.0


## Each shown nameplate's and open menu's screen rect, with the HUD gap round it.
static func _soft_rects(parent: Node) -> Array:
	var out: Array = []
	if parent == null or not parent.is_inside_tree():
		return out
	var vp: Viewport = parent.get_viewport()
	for p in parent.get_tree().get_nodes_in_group(NAMEPLATE_GROUP) + parent.get_tree().get_nodes_in_group(MENU_GROUP):
		var c := p as Control
		if c == null or c.get_viewport() != vp or not c.is_visible_in_tree() or c.modulate.a <= 0.0:
			continue
		var r: Rect2 = c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)
		if r.has_area():
			out.append(r.grow(HUD_GAP))
	return out


## Every HUD block a toast must not land on: the reserved HUD (minimap, quest tracker, zone banner) and an open hint.
static func _hud_blocks(parent: Node) -> Array:
	var out: Array = []
	if parent == null or not parent.is_inside_tree():
		return out
	var vp: Viewport = parent.get_viewport()
	for n in parent.get_tree().get_nodes_in_group(OverworldMinimap.HUD_GROUP):
		if n.has_method("reserved_rect") and n.get_viewport() == vp:  # only this screen's HUD
			var r: Rect2 = n.reserved_rect()
			if r.has_area():
				out.append(r)
	for h in parent.get_tree().get_nodes_in_group(HINT_GROUP):
		if h.has_method("panel_rect") and h.get_viewport() == vp:
			var r: Rect2 = h.panel_rect()
			if r.has_area():
				out.append(r)
	for b in parent.get_tree().get_nodes_in_group(SPEECH_GROUP):
		if b.has_method("drawn_rect") and b.get_viewport() == vp:
			var r: Rect2 = b.drawn_rect()
			if r.has_area():
				out.append(r.grow_individual(0.0, SPEECH_FLOAT_PX, 0.0, 0.0))
	return out


## The screen rects of the toasts drawn now on `vp`.
static func live_rects(vp: Viewport) -> Array:
	var out: Array = []
	for live in _active_layers:
		if _on(live, vp) and (live as CanvasLayer).visible:
			out.append(_rect_of(live))
	return out


## The toasts that gave way to a speech bubble and wait, hidden with their clock paused.
static func waiting_count(vp: Viewport) -> int:
	return _active_layers.filter(func(l): return _on(l, vp) and bool(l.get_meta("toast_waiting", false))).size()


static func _on(live, vp: Viewport) -> bool:
	return is_instance_valid(live) and live.is_inside_tree() and (vp == null or live.get_viewport() == vp)


static func _rect_of(live: Node) -> Rect2:
	return Rect2(float(live.get_meta("toast_x", 0.0)), float(live.get_meta("toast_y", BASE_Y)),
		float(live.get_meta("toast_w", 1280.0)), float(live.get_meta("toast_h", LINE_BAND)))


## A speech bubble just seated over `rect`: each toast under it moves to a clear row, else waits hidden with its clock paused.
static func make_room(rect: Rect2, vp: Viewport) -> void:
	if vp == null or not rect.has_area():
		return
	var cover := rect.grow_individual(0.0, SPEECH_FLOAT_PX, 0.0, 0.0)
	for live in _active_layers.duplicate():
		if not _on(live, vp) or not (live as CanvasLayer).visible or not _rect_of(live).intersects(cover):
			continue
		live.visible = false
		if not _reseat(live, vp, [cover]):
			live.set_meta("toast_waiting", true)
			_set_clock(live, false)


## A bubble left: every waiting toast that now has a clear row shows again and its clock resumes.
## With no bubble left to wait for and still no row, it is dropped: kept, a later battle's bubble would bring it back out of context (adhoc 35996).
static func resume_waiting(vp: Viewport) -> void:
	for live in _active_layers.duplicate():
		if not _on(live, vp) or not bool(live.get_meta("toast_waiting", false)):
			continue
		if _reseat(live, vp, []):
			live.set_meta("toast_waiting", false)
			_set_clock(live, true)
		elif not _bubble_on(live.get_tree(), vp):
			_active_layers.erase(live)
			live.queue_free()


static func _bubble_on(tree: SceneTree, vp: Viewport) -> bool:
	return tree.get_nodes_in_group(SPEECH_GROUP).any(func(b): return b.get_viewport() == vp)


static func _set_clock(live: Node, running: bool) -> void:
	if not live.has_meta("toast_tween"):
		return
	var tw = live.get_meta("toast_tween")
	if tw is Tween and (tw as Tween).is_valid():
		if running:
			(tw as Tween).play()
		else:
			(tw as Tween).pause()


## Moves a hidden toast to the first clear row and shows it; false if no row is clear.
static func _reseat(live: Node, vp: Viewport, extra: Array) -> bool:
	var t := _rect_of(live)
	var blocks: Array = _hud_blocks(live.get_parent())
	blocks.append_array(extra)
	var y := _free_y(t.size.y, t.position.x, t.size.x, vp.get_visible_rect().size.y, blocks, vp)
	if y < 0.0:
		return false
	live.set_meta("toast_y", y)
	for c in live.get_children():
		if c is Control:
			(c as Control).position.y = y + (SHADOW_PX if c.name == "Shadow" else 0.0)
	live.visible = true
	return true


static func show(parent: Node, text: String, color: Color = DEFAULT_COLOR, hold_s: float = 2.0, custom_font: Font = null) -> void:
	if parent == null or not is_instance_valid(parent):
		return

	# Tick 205: prune dead layers (parent freed, manual queue_free elsewhere) before computing stack offset so a finished toast doesn't keep its slot.
	_active_layers = _active_layers.filter(func(l): return is_instance_valid(l))
	var vp_size := Vector2(1280, 720)
	if parent.has_method("get_viewport"):
		var vp := parent.get_viewport()
		if vp:
			vp_size = vp.get_visible_rect().size
			if vp_size.x <= 0:
				vp_size = Vector2(1280, 720)

	# Text Size: built per show, so the live scale is read here; the band below is measured at it.
	var px: int = TextScale.scaled(FONT_SIZE)
	var band_h: float = LINE_BAND
	## As wide as its words, centred, never past the side gutters: a full-screen-wide label lay across the minimap and the
	## quest tracker on every row (field census, .801).
	var w: float = vp_size.x - 2.0 * SIDE_MARGIN
	var font: Font = custom_font if custom_font != null else ThemeDB.fallback_font
	if font != null:
		w = minf(w, ceilf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1, px).x) + 2.0 * TEXT_PAD)
		band_h = maxf(LINE_BAND, font.get_multiline_string_size(
			text, HORIZONTAL_ALIGNMENT_CENTER, w - SHADOW_PX, px).y + SHADOW_PX)
	var x: float = floorf((vp_size.x - w) / 2.0)
	var blocks: Array = _hud_blocks(parent)
	var y_clear := -1.0
	var plates: Array = _soft_rects(parent)
	if not plates.is_empty() and _active_layers.size() < MAX_STACK:
		y_clear = _free_y(band_h, x, w, vp_size.y, blocks + plates, parent.get_viewport())

	## A toast takes the first ROW whose band is clear of every live toast, by their recorded rects. The stack used to
	## place by COUNT (`size() * row`), so once an older toast had faded the next one landed on a row still in use, and
	## a burst past MAX_STACK put every extra toast on the last row, one on top of another (struktured 2026-11-11).
	## At the cap, or with no clear row, the oldest goes at once (hidden this frame, not just queued) and its row is free.
	while not _active_layers.is_empty() and (_active_layers.size() >= MAX_STACK or _free_y(band_h, x, w, vp_size.y, blocks, parent.get_viewport()) < 0.0):
		var oldest: Node = _active_layers.pop_front()
		if is_instance_valid(oldest):
			oldest.visible = false
			oldest.queue_free()
	var y: float = maxf(BASE_Y, _free_y(band_h, x, w, vp_size.y, blocks, parent.get_viewport()))
	if y_clear >= 0.0:
		y = y_clear

	var layer := CanvasLayer.new()
	layer.layer = 80
	layer.name = "Toast"
	layer.set_meta("toast_x", x)
	layer.set_meta("toast_w", w)
	layer.set_meta("toast_y", y)
	layer.set_meta("toast_h", band_h)
	parent.add_child(layer)
	_active_layers.append(layer)

	## Without a plate the words ran straight across HP bars and menu rows (cowir-ai's web shots, 2026-12-24). It fills the toast's own rect, so nothing seats differently.
	var plate := Panel.new()
	plate.name = "Plate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := StyleBoxFlat.new()
	face.bg_color = PLATE_COLOR
	face.set_corner_radius_all(3)
	plate.add_theme_stylebox_override("panel", face)
	plate.position = Vector2(x, y)
	plate.size = Vector2(w, band_h)
	plate.modulate.a = 0.0
	layer.add_child(plate)

	var shadow := Label.new()
	shadow.name = "Shadow"
	shadow.text = text
	shadow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shadow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shadow.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shadow.position = Vector2(x + SHADOW_PX, y + SHADOW_PX)
	shadow.add_theme_font_size_override("font_size", px)
	shadow.add_theme_color_override("font_color", Color(0, 0, 0, 0.6))
	if custom_font != null:
		shadow.add_theme_font_override("font", custom_font)

	## Tick 207: neither label carried an autowrap_mode, so a message of ANY length was drawn as
	## ONE line at content width and the ends fell off both screen edges. That is not a
	## hypothetical length: GameLoop's bug-report toast interpolates an ABSOLUTE path on purpose
	## ("a tester cannot act on user://"), so the length is the player's home directory. Measured
	## at font size 20 in Open Sans SemiBold, that message is 1282px wide on a 1280px viewport —
	## it clips once the username reaches 9 characters.
	##
	## Both labels are sized BEFORE add_child, which is correct ONLY because they now wrap:
	## with autowrap the content can never be wider than the width assigned, so there is nothing
	## for the Control to expand to. Assigning the width while wrap is still OFF instead lets the
	## content win (measured: 1280 became 1331, and it then wrapped at 1331 and still clipped),
	## and assigning the size AFTER add_child leaves the minimum size that was cached at width
	## zero, giving a correct 2-line draw inside a 3892px rect.
	shadow.size = Vector2(w - SHADOW_PX, band_h - SHADOW_PX)
	shadow.modulate.a = 0.0
	layer.add_child(shadow)

	var label := Label.new()
	label.name = "Text"
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.position = Vector2(x, y)
	label.size = Vector2(w - SHADOW_PX, band_h - SHADOW_PX)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	if custom_font != null:
		label.add_theme_font_override("font", custom_font)
	label.modulate.a = 0.0
	layer.add_child(label)

	layer.set_meta("toast_extra_h", band_h - LINE_BAND)

	var tween := layer.create_tween()
	layer.set_meta("toast_tween", tween)
	tween.tween_property(label, "modulate:a", 1.0, 0.3)
	tween.parallel().tween_property(shadow, "modulate:a", 1.0, 0.3)
	tween.parallel().tween_property(plate, "modulate:a", 1.0, 0.3)
	tween.tween_interval(hold_s)
	tween.tween_property(label, "modulate:a", 0.0, 0.5)
	tween.parallel().tween_property(shadow, "modulate:a", 0.0, 0.5)
	tween.parallel().tween_property(plate, "modulate:a", 0.0, 0.5)
	# Tick 205: drop layer from active list as it fades — next toast won't inherit a stale slot.
	tween.tween_callback(func(): _active_layers.erase(layer))
	tween.tween_callback(func(): resume_waiting(layer.get_viewport()) if layer.is_inside_tree() else null)
	tween.tween_callback(layer.queue_free)


static func show_save(parent: Node, location: String = "") -> void:
	## "Game Saved ✓" plus an optional location tag so the player can confirm
	## WHERE they saved at a glance (useful when juggling multiple save slots
	## across worlds). Empty location keeps the legacy short form.
	var text = "Game Saved ✓"
	if location != "":
		text = "Game Saved ✓ — " + location
	show(parent, text, SUCCESS_COLOR)


static func show_success(parent: Node, text: String) -> void:
	show(parent, text, SUCCESS_COLOR)


static func show_warning(parent: Node, text: String) -> void:
	show(parent, text, WARNING_COLOR)
