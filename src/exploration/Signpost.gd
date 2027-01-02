extends Area2D
class_name Signpost

## Signpost — visual landmark with direction text.
## Shows a sign sprite and popup text when the player is nearby.

const TILE_SIZE: int = 32
## Authored world-space presentation, restored whenever a map is not running Mode 7.
const FLAT_OFFSET := Vector2(-40, -32)
const FLAT_FONT: int = 10

@export var sign_text: String = "→ Village"
const SEPARATOR := " · "
@export var sign_color: Color = Color(0.55, 0.35, 0.15)  # Wood brown
## manifest prop_art world for the drawn sign; "" = the current world's. Procedural post when it has none.
@export var art_world: String = ""
const ART_WORLDS := ["medieval", "suburban", "steampunk", "industrial", "futuristic", "abstract"]

var _sprite: Sprite2D
var _label: Label
var _player_nearby: bool = false
var _near_player: Node2D = null
## Signs in range of one player yield to the nearest: two side by side drew one text over the other.
const SIGN_GROUP := &"signposts"
## Mode 7 warps every world-space pixel, and a 10px sign label came out as an unreadable smudge.
var _prompt_layer: CanvasLayer


func _ready() -> void:
	add_to_group(Mode7Prompt.INFO_GROUP)
	add_to_group(SIGN_GROUP)
	add_to_group(Mode7Overlay.BILLBOARD_GROUP)
	_setup_sprite()
	_setup_collision()
	_setup_label()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


## The drawn sign for this world from manifest prop_art ("signpost_<world>"), or {} to keep the painted post.
func art_entry() -> Dictionary:
	var w := art_world
	if w == "":
		var i := int(GameState.current_world) - 1 if GameState else 0
		w = ART_WORLDS[clampi(i, 0, ART_WORLDS.size() - 1)]
	return VillageProp.prop_art_entry("signpost", w)


## How far the drawn sign stands above its tile: art taller than a tile grows upward from the tile's bottom edge.
var _art_rise: float = 0.0


## The lift a sign's art gives its caption, worked out the way _setup_sprite does, without building a sign: a placement estimate left it out and ran 32 px short.
static func art_rise_in(world: String = "") -> float:
	var w := world
	if w == "":
		var i := int(GameState.current_world) - 1 if GameState else 0
		w = ART_WORLDS[clampi(i, 0, ART_WORLDS.size() - 1)]
	var e := VillageProp.prop_art_entry("signpost", w)
	if e.is_empty():
		return 0.0
	var tex := load(str(e["path"])) as Texture2D
	return 0.0 if tex == null else maxf(0.0, float(tex.get_height() - TILE_SIZE))


func _setup_sprite() -> void:
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	var e := art_entry()
	if not e.is_empty():
		var tex := load(str(e["path"])) as Texture2D
		if tex != null:
			_sprite.texture = tex
			_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_sprite.centered = true
			_art_rise = maxf(0.0, float(tex.get_height() - TILE_SIZE))
			_sprite.offset = Vector2(0, -_art_rise / 2.0)
			add_child(_sprite)
			return
	var img = Image.create(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)

	# Wooden post
	var post_color = sign_color
	var post_dark = post_color.darkened(0.3)
	for y in range(8, 30):
		img.set_pixel(15, y, post_color)
		img.set_pixel(16, y, post_dark)

	# Sign board
	var board_color = sign_color.lightened(0.15)
	var board_dark = sign_color.darkened(0.1)
	for y in range(6, 16):
		for x in range(6, 26):
			if y == 6 or y == 15 or x == 6 or x == 25:
				img.set_pixel(x, y, board_dark)
			else:
				img.set_pixel(x, y, board_color)

	# Arrow on sign (pointing right by default)
	var arrow_color = Color(0.2, 0.15, 0.1)
	for x in range(10, 20):
		img.set_pixel(x, 10, arrow_color)
	for i in range(3):
		img.set_pixel(19 - i, 10 - 1 - i, arrow_color)
		img.set_pixel(19 - i, 10 + 1 + i, arrow_color)

	_sprite.texture = ImageTexture.create_from_image(img)
	_sprite.centered = true
	add_child(_sprite)


func _setup_collision() -> void:
	collision_layer = 4
	collision_mask = 2
	monitoring = true

	var col = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	shape.radius = InteractGeometry.SIGNPOST_RADIUS_MODE7 if InteractGeometry.is_mode7() else InteractGeometry.SIGNPOST_RADIUS_FLAT  # was 128 unconditional — a 4-tile label zone in flat villages (audit defect #5)
	col.shape = shape
	col.position = Vector2(0, 0)
	col.scale = Vector2(1.0, InteractGeometry.MODE7_Y_STRETCH)  # Y-stretch: matches Mode 7 billboard Y:X ratio (0.3:0.5)
	add_child(col)


func _setup_label() -> void:
	_label = Label.new()
	_label.text = sign_text
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = FLAT_OFFSET
	_label.add_theme_font_size_override("font_size", FLAT_FONT)
	_label.add_theme_color_override("font_color", Color(0.95, 0.9, 0.7))
	_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	_label.visible = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Without this the sign reads from under the player who walked up to read it.
	Mode7Prompt.pin_above_sprites(_label)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_label)
	_layout_flat.call_deferred()  # the one-line minimum width is cached until the label has settled


## Lore signs carry whole sentences: wrap at FLAT_WIDTH, centred over the post, growing upward from it.
const FLAT_WIDTH: float = 220.0
const FLAT_BOTTOM: float = -18.0


## struktured 2026-11-30: sign text read too small beside the village dialogue box. On screen it is never smaller than that box's body text.
static func reading_px() -> int:
	return TextScale.scaled(CutsceneDialogue.BODY_FONT)


## Screen pixels per world pixel where this sign is drawn (a village camera is zoomed 2x).
func _canvas_scale() -> float:
	if not is_inside_tree():
		return 1.0
	var s: float = absf(get_global_transform_with_canvas().get_scale().y)
	return s if s > 0.01 else 1.0


## World-space font size that draws at least reading_px() on screen.
func flat_font_px() -> int:
	return maxi(FLAT_FONT, ceili(float(reading_px()) / _canvas_scale()))


## FLAT_WIDTH grows with the font so a line holds as many words, but never wider than the screen allows.
func flat_width() -> float:
	var w := FLAT_WIDTH * float(flat_font_px()) / float(FLAT_FONT)
	if is_inside_tree():
		w = minf(w, maxf(FLAT_WIDTH, (get_viewport_rect().size.x - 32.0) / _canvas_scale()))
	return w


## How wide the words draw inside the label's box, measured when it is laid out.
var _words_w: float = 0.0


func _layout_flat() -> void:
	if _label == null or not is_instance_valid(_label) or _prompt_layer != null:
		return
	_label.add_theme_font_size_override("font_size", flat_font_px())
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var w := flat_width()
	_label.text = flat_text(sign_text, w, flat_font_px())
	_label.size = Vector2(w, 0.0)
	_label.update_minimum_size()
	_label.position = Vector2(-w * 0.5, FLAT_BOTTOM - _art_rise - _label.get_minimum_size().y)
	_words_w = WorldToast.words_width(_label.text, w, flat_font_px())


## A line too long for the box breaks where its " · " was, not after it ("Rivet Row Maintenance Tunnels ·" / "Floor 2 / 2" at 200%).
static func flat_text(text: String, width: float, px: int) -> String:
	if not text.contains(SEPARATOR) or text.contains("\n"):
		return text
	var font: Font = UiFont.display()
	if font == null or font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return text
	return text.replace(SEPARATOR, "\n")


## Directions are info, not an action, so they take the upper row and never collide with an entrance prompt.
func _process(_delta: float) -> void:
	if _label == null:
		return
	if _player_nearby:
		_label.visible = not _a_nearer_sign_has(_near_player)
	if InteractGeometry.is_mode7():
		if _prompt_layer == null:
			_label.text = sign_text
			_prompt_layer = Mode7Prompt.lift(self, _label)
		var px := maxi(Mode7Prompt.FONT_SIZE, reading_px())
		if _label.get_theme_font_size("font_size") != px:
			_label.add_theme_font_size_override("font_size", px)
		if _player_nearby:
			Mode7Prompt.place(_label, get_viewport_rect().size, Mode7Prompt.ROW_INFO)
	elif _prompt_layer != null:
		Mode7Prompt.drop(self, _prompt_layer, _label, FLAT_OFFSET, FLAT_FONT)
		_label.visible = _player_nearby and not _a_nearer_sign_has(_near_player)
		_prompt_layer = null
		_layout_flat.call_deferred()
	elif _player_nearby:
		_slide_flat_label_in()
	Mode7Prompt.share_info_row(self, _label, InteractGeometry.is_mode7())


func _info_row_label() -> CanvasItem:
	return _label


func _a_nearer_sign_has(player: Node2D) -> bool:
	if player == null or not is_instance_valid(player) or not is_inside_tree():
		return false
	var mine: float = global_position.distance_to(player.global_position)
	for other in get_tree().get_nodes_in_group(SIGN_GROUP):
		if other == self or not other._player_nearby or other._near_player != player:
			continue
		var theirs: float = other.global_position.distance_to(player.global_position)
		# A tie (player square between two posts) goes to one sign, never both.
		if theirs < mine - 0.5 or (absf(theirs - mine) <= 0.5 and other.get_instance_id() < get_instance_id()):
			return true
	return false


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("set_can_move") or body.is_in_group("player"):
		_player_nearby = true
		_near_player = body
		_label.visible = true
		_keep_flat_label_on_screen()


## A sign by the map's top edge grew its wrapped text up off the screen; read it below the post there instead.
const FLAT_BELOW: float = 22.0


func _keep_flat_label_on_screen() -> void:
	if _prompt_layer != null or not is_inside_tree():
		return
	_layout_flat()
	var top: float = _label.get_global_transform_with_canvas().origin.y
	if top < 0.0:
		_label.position.y = FLAT_BELOW
	_slide_flat_label_in()


## Every frame while it is read: the camera moves with the reader, and beside a side wall it stops.
func _slide_flat_label_in() -> void:
	var at := get_global_transform_with_canvas()
	_label.position.x = -_label.size.x * 0.5 + WorldToast.side_shift(at.origin.x, _words_w, at.get_scale().x, get_viewport_rect().size.x)


func _on_body_exited(body: Node2D) -> void:
	if body.has_method("set_can_move") or body.is_in_group("player"):
		_player_nearby = false
		_label.visible = false


## Layout chars a sign may stand on: plain floor and decorative ice ("i" never slides; slide ice "j" is a puzzle cell).
const SIGN_GROUND := [".", "i"]


## Dungeon signs were set at a cell's top-left CORNER (pos * TILE_SIZE), straddling four cells and half in walls or stairs;
## stand one centred on the nearest unclaimed plain-floor cell to its mark instead. Marks the chosen cell in `taken`.
static func floor_spot(rows: Array, mark: Vector2i, tile: int, taken: Dictionary) -> Vector2:
	# Whole-map reach: the Ice cave's boss-stair corner has no plain floor within 6 cells (slide ice and lava all round).
	for r in 48:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := mark + Vector2i(dx, dy)
				if c.y < 0 or c.y >= rows.size() or c.x < 0 or c.x >= str(rows[c.y]).length():
					continue
				if not (str(rows[c.y])[c.x] in SIGN_GROUND) or taken.has(c):
					continue
				taken[c] = true
				return (Vector2(c) + Vector2(0.5, 0.5)) * tile
	return (Vector2(mark) + Vector2(0.5, 0.5)) * tile


## ⛔ THE HALO AROUND ANYTHING THAT FIRES ON TOUCH, for callers placing a PRESS TARGET.
## `taken_by_spawns` below excludes each spawn's OWN cell and nothing around it, which is right for a
## signpost (a passive label, harmless beside a stair) and wrong for anything needing a press: land a
## chest or a save crystal in the cell next to a stair and the stair becomes one of its approach
## cells, firing on touch before the player can press anything.
##
## Measured 2026-10-13: it put the Ice and Shadow pre-boss save crystals one cell from StairsUp, and
## it put a Whispering Cave chest where one of its only two approaches fires StairsDown — in the
## tutorial dungeon. Three subjects, one resolver, so the exclusion belongs here rather than being
## copied a third time.
##
## ✅ ONE RING IS PROVABLY ENOUGH: a stair's box is 48 px (24 px half) against 32 px cells, so a
## target two cells out has its nearest approach 32 px from the stair centre, outside the box; one
## cell out puts an approach ON it. The number comes from STAIRS_BOX, not from a map.
static func trigger_halo(spawn_points: Dictionary, tile: int, keys: Array) -> Dictionary:
	var out: Dictionary = {}
	for k in keys:
		if not spawn_points.has(k):
			continue
		var p: Variant = spawn_points[k]
		if not (p is Vector2):
			continue
		var c := Vector2i((p as Vector2) / float(tile))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				out[c + Vector2i(dx, dy)] = true
	return out


## Keys whose spawn teleports or starts a fight on touch.
const TOUCH_SPAWNS := ["stairs_up", "stairs_down", "entrance", "boss"]


## The cells a sign must never take: every spawn point (stairs, chests, the landing spot).
static func taken_by_spawns(spawn_points: Dictionary, tile: int) -> Dictionary:
	var taken := {}
	for k in spawn_points:
		var p: Variant = spawn_points[k]
		if p is Vector2:
			taken[Vector2i((p as Vector2) / tile)] = true
	return taken
