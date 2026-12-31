extends Control
class_name WorldAtlasView

## The World Map proper: the current world's overworld drawn from its own map image, fogged where the party has not
## walked, with the places it has seen and where it stands. Opened from WorldMapMenu's card; Cancel closes it.

signal closed()

const FOG := Color8(13, 13, 23)  ## 8-bit exact, so an RGBA8 map pixel equals it
const FOG_EDGE := Color8(26, 26, 41)
const BG := Color(0.03, 0.03, 0.06, 0.97)
const TITLE_COLOR := Color(0.7, 0.85, 1.0)
const DIM := Color(0.55, 0.6, 0.75)
const YOU_COLOR := Color(1.0, 1.0, 1.0)
const ZOOMS := [1.0, 2.0, 4.0]  ## multiples of the fit-to-screen scale
const PAN_STEP := 6  ## tiles per pan press at fit zoom; divided by the zoom
const ICONS := "res://assets/sprites/ui/world_map_icons.png"  ## cowir-sprites' 12px strip, one cell per marker kind
const ICON_CELL := 12
const ICON_ORDER := ["village", "cave", "dragon", "castle", "portal", "you_are_here"]
const PIN_TIP := Vector2(5.5, 9.5)  ## where in its cell the you-are-here pin points
## The name this map prints, where the minimap's label is cut short: each is the name the place's own door or sign shows.
const FULL_NAMES := {
	"castle_entrance": "Castle Harmonia", "cave_entrance": "Whispering Cave", "ice_dragon_cave": "Glacial Sanctum",
	"shadow_dragon_cave": "Abyssal Hollow", "lightning_dragon_cave": "Stormspire", "fire_dragon_cave": "Infernal Grotto",
	"frosthold_entrance": "Frosthold", "eldertree_entrance": "Eldertree", "grimhollow_entrance": "Grimhollow",
	"sandrift_entrance": "Sandrift", "ironhaven_entrance": "Ironhaven", "scriptura_entrance": "Scriptura", "backwards_warren_cave": "Backwards Warren",
	"maple_heights_entrance": "Maple Heights", "rivet_row_entrance": "Rivet Row", "node_prime_entrance": "Node Prime",
	"server_farm": "Server Farm", "vertex_entrance": "The Vertex", "the_question": "The Question",
}
## W6's Vertex door and The Question are one cell: it reads The Vertex until the Calibrant falls, then The Question.
const QUESTION_FLAG := "cutscene_flag_world6_calibrant_defeat_complete"

var world: int = 1
var _zoom_i: int = 0
var _center := Vector2.ZERO  ## the tile shown at the middle of the frame
var _fit := 1.0
var _frame: Control  ## clips the map
var _map: TextureRect
var _markers: Control
var _you: Control
var _footer: Label
var _blink := 0.0
var _places: Dictionary = {}
var _labels: Array[Label] = []


func setup(world_id: int) -> void:
	world = world_id


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_build()
	MenuMouseHelper.add_right_click_cancel(self, _close)
	PadCaptionRefresh.watch(self, _refresh_footer_for_pad)


## The map image as the player is allowed to see it: terrain where explored, fog elsewhere, landmark pixels painted over.
static func render_image(world_id: int) -> Image:
	var rows: Array = WorldAtlas.rows(world_id)
	var size := WorldAtlas.map_size(world_id)
	if size == Vector2i.ZERO:
		return null
	var pal_world: String = WorldAtlas.WORLDS[world_id][1]
	var landmark := {}
	for ch in MapImageLoader.landmark_chars(pal_world):
		landmark[str(ch)] = true
	var cache := {}
	var img := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		var row: String = rows[y]
		for x in size.x:
			if not WorldAtlas.is_tile_known(world_id, Vector2i(x, y)):
				img.set_pixel(x, y, FOG_EDGE if ((x + y) % 4 == 0) else FOG)
				continue
			var ch := row[x]
			if landmark.has(ch):
				ch = _ground_beside(rows, x, y, landmark)
			if not cache.has(ch):
				var rgb: Array = MapImageLoader.palette_rgb(pal_world, ch)
				cache[ch] = Color8(rgb[0], rgb[1], rgb[2]) if rgb.size() == 3 else FOG
			img.set_pixel(x, y, cache[ch])
	return img


## The terrain a single-pixel landmark stands on, so the marker is drawn over ground rather than a stray colour.
static func _ground_beside(rows: Array, x: int, y: int, landmark: Dictionary) -> String:
	for d in [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		var yy: int = y + d.y
		var xx: int = x + d.x
		if yy >= 0 and yy < rows.size() and xx >= 0 and xx < str(rows[yy]).length():
			var c: String = str(rows[yy])[xx]
			if not landmark.has(c):
				return c
	return "."


func _build() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 0:
		vp = Vector2(1280, 720)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)

	var title := Label.new()
	title.name = "Title"
	title.text = "W%d  %s" % [world, WorldMapMenu.world_name(world)]
	title.add_theme_font_size_override("font_size", 24)
	TextScale.apply(title)
	title.add_theme_color_override("font_color", TITLE_COLOR)
	title.position = Vector2(24, 12)
	add_child(title)

	_footer = Label.new()
	_footer.name = "Footer"
	_footer.text = footer_text()
	_footer.add_theme_font_size_override("font_size", read_size())
	TextScale.apply(_footer)
	_footer.add_theme_color_override("font_color", DIM)
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer.size = Vector2(vp.x - 48, 0)
	add_child(_footer)
	var footer_h := ceilf(_footer.get_combined_minimum_size().y)
	_footer.position = Vector2(24, vp.y - 12 - footer_h)

	var top := 12.0 + ceilf(title.get_combined_minimum_size().y) + 8.0
	_frame = Control.new()
	_frame.name = "Frame"
	_frame.clip_contents = true
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	_frame.position = Vector2(24, top)
	_frame.size = Vector2(vp.x - 48, maxf(64.0, _footer.position.y - 8 - top))
	add_child(_frame)

	var size := WorldAtlas.map_size(world)
	_map = TextureRect.new()
	_map.name = "Terrain"
	_map.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_map.stretch_mode = TextureRect.STRETCH_SCALE
	_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map.mouse_filter = MOUSE_FILTER_IGNORE
	var img := render_image(world)
	if img != null:
		_map.texture = ImageTexture.create_from_image(img)
	_frame.add_child(_map)
	_markers = Control.new()
	_markers.name = "Markers"
	_markers.mouse_filter = MOUSE_FILTER_IGNORE
	_frame.add_child(_markers)

	if size != Vector2i.ZERO:
		_fit = minf(_frame.size.x / size.x, _frame.size.y / size.y)
	_places = shown_places(world)
	for key in _places:
		var color: Color = OverworldMinimap.DOT_COLORS.get(OverworldMinimap._get_dot_type(key), Color(0.8, 0.8, 0.8))
		var dot := marker(OverworldMinimap._get_dot_type(key), color)
		dot.name = "Place_" + key
		dot.set_meta("tile", _places[key])
		_markers.add_child(dot)
		var lbl := Label.new()
		lbl.name = "Name_" + key
		lbl.text = place_label(key)
		lbl.add_theme_font_size_override("font_size", read_size())
		TextScale.apply(lbl)
		lbl.add_theme_color_override("font_color", color.lightened(0.45))
		lbl.add_theme_constant_override("outline_size", 3)
		lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		lbl.set_meta("tile", _places[key])
		lbl.mouse_filter = MOUSE_FILTER_IGNORE
		_markers.add_child(lbl)
		_labels.append(lbl)
	_you = marker("you_are_here", YOU_COLOR)
	_you.name = "YouAreHere"
	_markers.add_child(_you)

	var at := party_tile()
	_center = Vector2(size) / 2.0
	if at.x >= 0 and _zoom_i > 0:
		_center = Vector2(at) + Vector2(0.5, 0.5)
	_layout()


## The name printed beside a place's dot: its full name, else the minimap's, else "" (never the raw spawn key).
static func place_label(key: String) -> String:
	return str(FULL_NAMES.get(key, OverworldMinimap.SHORT_NAMES.get(key, "")))


## The places seen in `world_id` that have a name, less whichever of W6's two one-cell keys the story is not sending the player to.
static func shown_places(world_id: int) -> Dictionary:
	var p: Dictionary = {}
	var seen := WorldAtlas.places(world_id)
	for key in seen:
		if place_label(key) != "":
			p[key] = seen[key]
	if not GameState.castle_harmonia_revealed():
		p.erase("castle_entrance")
	if p.has("vertex_entrance") and p.has("the_question"):
		p.erase("vertex_entrance" if GameState.game_constants.get(QUESTION_FLAG, false) else "the_question")
	return p


## The icon for `kind` from the sprite strip, or a plain square of `color` if the strip is missing.
static func marker(kind: String, color: Color) -> Control:
	var i := ICON_ORDER.find(kind)
	var tex: Texture2D = load(ICONS) if i >= 0 and ResourceLoader.exists(ICONS) else null
	var c: Control
	if tex != null:
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(i * ICON_CELL, 0, ICON_CELL, ICON_CELL)
		var tr := TextureRect.new()
		tr.texture = at
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c = tr
	else:
		var r := ColorRect.new()
		r.color = color
		c = r
	c.set_meta("dot", kind)
	c.mouse_filter = MOUSE_FILTER_IGNORE
	return c


## Where the party is on this world's map: the live overworld if it is this world, else where it last stood.
func party_tile() -> Vector2i:
	var gl = get_tree().root.get_node_or_null("GameLoop") if is_inside_tree() else null
	var scene = gl.get("_exploration_scene") if gl != null and "_exploration_scene" in gl else null
	if scene != null and is_instance_valid(scene) and int(GameState.current_world) == world and "player" in scene \
			and scene.get("player") is Node2D and "TILE_SIZE" in scene and "MAP_WORLD" in scene:
		var p: Vector2 = (scene.get("player") as Node2D).position
		var ts: int = int(scene.get("TILE_SIZE"))
		return Vector2i(floori(p.x / ts), floori(p.y / ts))
	return WorldAtlas.last_tile(world)


func scale_px() -> float:
	return _fit * float(ZOOMS[_zoom_i])


func zoom_index() -> int:
	return _zoom_i


func center_tile() -> Vector2:
	return _center


func _clamp_center() -> void:
	var size := Vector2(WorldAtlas.map_size(world))
	var half := _frame.size / (2.0 * scale_px())
	_center.x = size.x / 2.0 if half.x * 2.0 >= size.x else clampf(_center.x, half.x, size.x - half.x)
	_center.y = size.y / 2.0 if half.y * 2.0 >= size.y else clampf(_center.y, half.y, size.y - half.y)


func tile_to_frame(t: Vector2) -> Vector2:
	return (t - _center) * scale_px() + _frame.size / 2.0


func _layout() -> void:
	_clamp_center()
	var s := scale_px()
	var size := Vector2(WorldAtlas.map_size(world))
	_map.position = tile_to_frame(Vector2.ZERO)
	_map.size = size * s
	var dot_px := float(ICON_CELL * (1 if _zoom_i == 0 else 2))  ## integer scale keeps the pixel icons crisp
	var taken: Array[Rect2] = []
	for c in _markers.get_children():
		if c.has_meta("dot") and c.has_meta("tile"):
			var t: Vector2i = c.get_meta("tile")
			c.size = Vector2(dot_px, dot_px)
			c.position = tile_to_frame(Vector2(t) + Vector2(0.5, 0.5)) - c.size / 2.0
			taken.append(Rect2(c.position, c.size))
	var at := party_tile()
	_labels.sort_custom(func(a: Label, b: Label) -> bool:
		return _dist(a, at) < _dist(b, at) or (_dist(a, at) == _dist(b, at) and a.name < b.name))
	var bounds := Rect2(Vector2.ZERO, _frame.size)
	for lbl in _labels:
		_place_name(lbl, dot_px, bounds, taken)
	_you.visible = at.x >= 0
	if _you.visible:
		_you.size = Vector2(dot_px, dot_px)
		var tip := PIN_TIP * (dot_px / ICON_CELL) if _you is TextureRect else _you.size / 2.0
		_you.position = tile_to_frame(Vector2(at) + Vector2(0.5, 0.5)) - tip


func _dist(lbl: Label, at: Vector2i) -> float:
	return Vector2(lbl.get_meta("tile")).distance_squared_to(Vector2(at))


## Below, above, right, then left of its dot: the first spot inside the frame touching no other name or marker.
## A name with no such spot is hidden at this zoom (nearest the party placed first); zooming in spreads them out.
func _place_name(lbl: Label, dot_px: float, bounds: Rect2, taken: Array[Rect2]) -> void:
	var ms := lbl.get_combined_minimum_size()
	lbl.size = ms
	var centre := tile_to_frame(Vector2(lbl.get_meta("tile")) + Vector2(0.5, 0.5))
	var gap := dot_px / 2.0 + 1.0
	var own := Rect2(centre - Vector2(dot_px, dot_px) / 2.0, Vector2(dot_px, dot_px))
	for spot in [Vector2(centre.x - ms.x / 2.0, centre.y + gap), Vector2(centre.x - ms.x / 2.0, centre.y - gap - ms.y),
			Vector2(centre.x + gap, centre.y - ms.y / 2.0), Vector2(centre.x - gap - ms.x, centre.y - ms.y / 2.0)]:
		var r := Rect2(spot, ms)
		if not bounds.encloses(r):
			continue
		var clear := true
		for o in taken:
			if o != own and r.intersects(o):
				clear = false
				break
		if clear:
			lbl.position = spot
			lbl.visible = true
			taken.append(r)
			return
	lbl.visible = false


func footer_text() -> String:
	if KeyLabel.remote_only():
		return "↑↓←→ Pan   %s: Zoom   %s: Close" % [KeyLabel.first_key("ui_accept", "OK"), KeyLabel.first_key("ui_cancel", "Back")]
	return KeyLabel.on_tv("↑↓←→ Pan   %s / %s / Wheel: Zoom   %s / RClick: Close" % [InputProfileManager.hint_for_action("battle_defer"),
		InputProfileManager.hint_for_action("battle_advance"), InputProfileManager.hint_for_action("ui_cancel")])


## Re-derives the footer when the pad changes and keeps the map above it; the view itself is not rebuilt.
func _refresh_footer_for_pad() -> void:
	if not is_instance_valid(_footer) or not is_instance_valid(_frame):
		return
	_footer.text = footer_text()
	var vp := get_viewport_rect().size
	if vp.x <= 0:
		vp = Vector2(1280, 720)
	var footer_h := ceilf(_footer.get_combined_minimum_size().y)
	_footer.position = Vector2(24, vp.y - 12 - footer_h)
	_frame.size.y = maxf(64.0, _footer.position.y - 8 - _frame.position.y)
	_layout()


func set_zoom(i: int) -> void:
	var at := party_tile()
	var was := _zoom_i
	_zoom_i = clampi(i, 0, ZOOMS.size() - 1)
	if was == 0 and _zoom_i > 0 and at.x >= 0:
		_center = Vector2(at) + Vector2(0.5, 0.5)
	_layout()


func pan(dir: Vector2) -> void:
	_center += dir * (PAN_STEP / float(ZOOMS[_zoom_i]))
	_layout()


func _process(delta: float) -> void:
	_blink += delta
	if _you:
		_you.modulate = YOU_COLOR if fmod(_blink, 0.8) < 0.5 else Color(1.0, 0.85, 0.2)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close()
		get_viewport().set_input_as_handled()
		return
	## A TV remote has no shoulders: OK steps in, and from the closest view back out.
	if KeyLabel.remote_only() and event.is_action_pressed("ui_accept") and not event.is_echo():
		set_zoom((_zoom_i + 1) % ZOOMS.size())
		if SoundManager:
			SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
		return
	var zoom := 0
	if event.is_action_pressed("battle_advance") and not event.is_echo():
		zoom = 1
	elif event.is_action_pressed("battle_defer") and not event.is_echo():
		zoom = -1
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = 1
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = -1
	if zoom != 0:
		var before := _zoom_i
		set_zoom(_zoom_i + zoom)
		if SoundManager and _zoom_i != before:
			SoundManager.play_ui("menu_move")
		get_viewport().set_input_as_handled()
		return
	var dir := Vector2.ZERO
	match MenuNav.step(event):
		"ui_up": dir = Vector2.UP
		"ui_down": dir = Vector2.DOWN
		"ui_left": dir = Vector2.LEFT
		"ui_right": dir = Vector2.RIGHT
	if dir != Vector2.ZERO:
		pan(dir)
		get_viewport().set_input_as_handled()


func _close() -> void:
	if SoundManager:
		SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()


## 14, or the pixel face's smallest 2x size if larger, so a face change cannot leave this text at its small step.
static func read_size() -> int:
	return maxi(14, UiFont.body_px())
