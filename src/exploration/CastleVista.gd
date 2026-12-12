class_name CastleVista
extends Node2D
## Distant Castle Harmonia skyline for the after_cave "look north" pan.
## Origin sits ON the horizon; EVERYTHING draws above it (negative y), in the
## void beyond the map's top edge, so the village tilemap can never occlude it.
## Pinned by test_castle_vista_visibility_regression.
##
## The castle itself is a DRAWN sprite (manifest vista_art.castle_harmonia, STAND-IN T1 from
## tools/gen_castle_vista_gptimage.py, NOT artist work; the hand-pixel castle_harmonia_hand from
## tools/gen_castle_vista.py is the first fallback). struktured 2026-11-30 on the old draw_rect castle:
## "its a joke". The rect castle survives as _draw_castle_pre_rework(), the fallback when the
## sprite is missing, so a bad import can never leave the pan aimed at an empty ridge again.

const SPAN_X := 1500.0
const SKY_HEIGHT := 440.0
const SKY_BANDS := 44
## The drawn castle's foot sits just above the horizon so the treeline (drawn after it) hides the hard bottom edge.
## The treeline is a row of drawn evergreens (manifest vista_art.castle_harmonia_trees, STAND-IN T1 from
## tools/gen_castle_treeline.py). The original solid-triangle row survives as _draw_treeline_triangles().
const CASTLE_BASE := -6.0
## Drawn castle: 1 art px = 1 world px (the village facades' density), so scale stays 1 and pixels stay square.
const CASTLE_SCALE := 1.0
## Height of the drawn castle above CASTLE_BASE (the sprite's canvas, pennant headroom included).
const CASTLE_HEIGHT := 200.0
const VISTA_ART_KEY := "castle_harmonia"
## Tried in order when VISTA_ART_KEY's art is missing, before the pre-rework rect castle.
const VISTA_ART_FALLBACKS := ["castle_harmonia_hand"]
const TREE_ART_KEY := "castle_harmonia_trees"
const MANIFEST := "res://data/sprite_manifest.json"
## Night: the stone drops into the sky's blue and only the windows (drawn on top) stay warm.
const CASTLE_NIGHT_TINT := Color(0.30, 0.32, 0.52)
const RIDGE_HEIGHT := 58.0
const TREE_SPACING := 16.0
const HAZE := 0.22

const SKY_TOP_DAY := Color(0.36, 0.58, 0.85)
const SKY_HORIZON_DAY := Color(0.83, 0.87, 0.88)
const SKY_TOP_NIGHT := Color(0.04, 0.05, 0.16)
const SKY_HORIZON_NIGHT := Color(0.19, 0.20, 0.35)
const RIDGE_DAY := Color(0.57, 0.66, 0.73)
const RIDGE_NIGHT := Color(0.11, 0.13, 0.25)
const TREE_DAY := Color(0.15, 0.30, 0.19)
const TREE_NIGHT := Color(0.04, 0.08, 0.11)
## Multiply tint for the drawn treeline at night (triangles still use TREE_NIGHT as a fill).
const TREE_NIGHT_TINT := Color(0.24, 0.32, 0.46)

const STONE := Color(0.52, 0.54, 0.66)
const STONE_DARK := Color(0.42, 0.44, 0.56)
const ROOF := Color(0.30, 0.34, 0.58)
const BANNER := Color(0.72, 0.16, 0.20)
const WINDOW_DAY := Color(0.25, 0.27, 0.38)
const WINDOW_NIGHT := Color(1.0, 0.82, 0.45)

var _night: bool = false
var _poll: float = 0.0
var _castle_tex: Texture2D = null
var _windows_tex: Texture2D = null
var _art_key: String = ""
var _tree_texs: Array[Texture2D] = []


func _ready() -> void:
	z_index = -2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for key in [VISTA_ART_KEY] + VISTA_ART_FALLBACKS:
		if use_vista_art(str(key)):
			if key != VISTA_ART_KEY:
				push_warning("[VISTA] castle art '%s' missing; drawing fallback '%s'" % [VISTA_ART_KEY, key])
			_load_tree_art()
			return
	push_warning("[VISTA] no castle art loaded; drawing the pre-rework rect castle")
	_load_tree_art()


## Point the vista at one manifest vista_art entry; false (and nothing changed) when its art isn't on disk.
func use_vista_art(key: String) -> bool:
	var entry: Dictionary = vista_art_entry(key)
	var path: String = str(entry.get("path", ""))
	if path == "" or not ResourceLoader.exists(path):
		return false
	_castle_tex = load(path) as Texture2D
	_windows_tex = null
	var win_path: String = str(entry.get("windows", ""))
	if win_path != "" and ResourceLoader.exists(win_path):
		_windows_tex = load(win_path) as Texture2D
	_art_key = key
	queue_redraw()
	return _castle_tex != null


func art_key() -> String:
	return _art_key


func has_drawn_treeline() -> bool:
	return not _tree_texs.is_empty()


func tree_art_count() -> int:
	return _tree_texs.size()


func _load_tree_art() -> void:
	_tree_texs.clear()
	var entry: Dictionary = vista_art_entry(TREE_ART_KEY)
	var paths: Variant = entry.get("paths", [])
	if paths is Array:
		for p in paths:
			var path := str(p)
			if path == "" or not ResourceLoader.exists(path):
				continue
			var tex := load(path) as Texture2D
			if tex != null:
				_tree_texs.append(tex)
	if _tree_texs.is_empty():
		push_warning("[VISTA] no treeline art loaded; drawing the pre-rework triangles")
	queue_redraw()


## manifest vista_art: key -> its entry (path, windows, tier, source).
static func vista_art_entry(key: String) -> Dictionary:
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var sec: Variant = (m as Dictionary).get("vista_art", {}) if m is Dictionary else {}
	if sec is Dictionary and (sec as Dictionary).get(key) is Dictionary:
		return sec[key]
	return {}


func has_drawn_castle() -> bool:
	return _castle_tex != null


func _process(delta: float) -> void:
	_poll += delta
	if _poll < 0.5:
		return
	_poll = 0.0
	var gs = get_node_or_null("/root/GameState")
	var night_now: bool = gs != null and gs.has_method("is_night") and bool(gs.is_night())
	if night_now != _night:
		_night = night_now
		queue_redraw()


func _horizon_color() -> Color:
	return SKY_HORIZON_NIGHT if _night else SKY_HORIZON_DAY


## Distance haze — pulls a colour toward the horizon so the castle reads as far off.
func _hazed(c: Color) -> Color:
	return c.lerp(_horizon_color(), HAZE)


func _draw() -> void:
	_draw_sky()
	_draw_ridge()
	_draw_castle()
	_draw_treeline()


func _draw_sky() -> void:
	var top: Color = SKY_TOP_NIGHT if _night else SKY_TOP_DAY
	var horizon: Color = _horizon_color()
	var band_h: float = SKY_HEIGHT / float(SKY_BANDS)
	for i in SKY_BANDS:
		var t: float = float(i) / float(SKY_BANDS - 1)
		var y: float = -SKY_HEIGHT + float(i) * band_h
		# Overdraw by 1px so seams can't show between bands.
		draw_rect(Rect2(-SPAN_X * 0.5, y, SPAN_X, band_h + 1.0), top.lerp(horizon, t))


func _draw_ridge() -> void:
	var ridge: Color = RIDGE_NIGHT if _night else RIDGE_DAY
	var pts := PackedVector2Array()
	var half: float = SPAN_X * 0.5
	pts.append(Vector2(-half, 0))
	var x: float = -half
	while x <= half:
		var h: float = RIDGE_HEIGHT * (0.55 + 0.45 * sin(x * 0.011) * cos(x * 0.004))
		pts.append(Vector2(x, -h))
		x += 24.0
	pts.append(Vector2(half, 0))
	draw_colored_polygon(pts, ridge)


func _draw_treeline() -> void:
	if _tree_texs.is_empty():
		_draw_treeline_triangles()
		return
	var tint: Color = TREE_NIGHT_TINT if _night else Color.WHITE
	var half: float = SPAN_X * 0.5
	var x: float = -half
	var n: int = _tree_texs.size()
	while x <= half:
		# Irregular index + flip so a 5-tree set doesn't repeat as a comb.
		var slot: int = int(floor((x + half) / TREE_SPACING))
		var tex: Texture2D = _tree_texs[posmod(slot * 3 + int(slot / 5.0), n)]
		var flip: bool = posmod(slot, 2) == 1
		var tw: float = float(tex.get_width())
		var th: float = float(tex.get_height())
		# Integer origin, feet just below the horizon, same as the old triangles.
		var origin := Vector2(floorf(x - tw * 0.5), 2.0 - th)
		if flip:
			draw_texture_rect(tex, Rect2(origin.x + tw, origin.y, -tw, th), false, tint)
		else:
			draw_texture(tex, origin, tint)
		x += TREE_SPACING


## The original solid-triangle treeline (kept only as the missing-art fallback).
func _draw_treeline_triangles() -> void:
	var tree: Color = TREE_NIGHT if _night else TREE_DAY
	var half: float = SPAN_X * 0.5
	var x: float = -half
	# Original 26 px spacing — the triangles are narrower than the sprite trees.
	var spacing := 26.0
	while x <= half:
		# Two incommensurate frequencies so the ridge doesn't read as a comb.
		var h: float = 20.0 + 14.0 * abs(sin(x * 0.037)) + 6.0 * sin(x * 0.0091)
		var w: float = 9.0 + 4.0 * abs(cos(x * 0.023))
		draw_colored_polygon(PackedVector2Array([
			Vector2(x - w, 2), Vector2(x + w, 2), Vector2(x, -h)]), tree)
		x += spacing


func _draw_castle() -> void:
	if _castle_tex == null:
		_draw_castle_pre_rework()
		return
	var size: Vector2 = _castle_tex.get_size()
	# Integer origin, bottom-centred on the base line: nearest-filtered pixels stay crisp.
	var origin := Vector2(floorf(-size.x * 0.5), CASTLE_BASE - size.y)
	draw_texture(_castle_tex, origin, CASTLE_NIGHT_TINT if _night else Color.WHITE)
	if _night and _windows_tex != null:
		draw_texture(_windows_tex, origin, WINDOW_NIGHT)


## The original draw_rect castle (kept only as the missing-art fallback).
func _draw_castle_pre_rework() -> void:
	var win: Color = _hazed(WINDOW_NIGHT if _night else WINDOW_DAY)
	var stone: Color = _hazed(STONE)
	var stone_dark: Color = _hazed(STONE_DARK)
	var roof: Color = _hazed(ROOF)
	var banner: Color = _hazed(BANNER)
	draw_set_transform(Vector2(0, CASTLE_BASE), 0.0, Vector2(1.35, 1.35))
	# Flanking towers
	for side in [-1, 1]:
		var tx: float = side * 92.0
		draw_rect(Rect2(tx - 16, -76, 32, 76), stone_dark)
		draw_colored_polygon(PackedVector2Array([
			Vector2(tx - 20, -76), Vector2(tx + 20, -76), Vector2(tx, -104)]), roof)
		draw_rect(Rect2(tx - 4, -58, 8, 12), win)
		draw_rect(Rect2(tx - 4, -34, 8, 12), win)
	# Curtain wall linking towers to the keep
	draw_rect(Rect2(-92, -34, 184, 34), stone_dark)
	for i in range(-4, 5):
		draw_rect(Rect2(i * 20 - 5, -42, 10, 8), stone_dark)
	# Central keep
	draw_rect(Rect2(-52, -70, 104, 70), stone)
	for i in range(-2, 3):
		draw_rect(Rect2(i * 19 - 6, -78, 12, 8), stone)
	# Keep windows + gate
	for i in [-1, 0, 1]:
		draw_rect(Rect2(i * 30 - 5, -56, 10, 14), win)
	draw_rect(Rect2(-12, -22, 24, 22), stone_dark)
	draw_circle(Vector2(0, -22), 12.0, stone_dark)
	# Banner spire
	draw_line(Vector2(0, -78), Vector2(0, -100), stone_dark, 2.0)
	draw_colored_polygon(PackedVector2Array([
		Vector2(0, -100), Vector2(22, -94), Vector2(0, -88)]), banner)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
