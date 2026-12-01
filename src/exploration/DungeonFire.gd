extends Node
class_name DungeonFire

## Fire-cave vocabulary (struktured 2026-11-30, cowir-main 29782): braziers and carried flame.
## Chars: F = an eternal brazier (always lit), N = a cold brazier. Both stand on a floor cell they block, and are interacted with.
## Take flame from any lit brazier and it lasts FLAME_SECONDS; touch a cold brazier while carrying it and that brazier
## lights for good, and the lava around it (cave.brazier_effects[id].crust, else every lava cell within CRUST_RADIUS)
## cools to a walkable crust. A lit cold brazier is itself a flame source. State persists in
## GameState.game_constants[cave_id + "_fire"]; the static scan/crust helpers are what the solver test walks.

const ETERNAL_CHAR := "F"
const COLD_CHAR := "N"
const FLAME_SECONDS := 10.0
## The walking distance a carried flame fairly covers before it gutters, in tiles (timed plates: 6 s for 10 tiles).
const FLAME_BUDGET_TILES := 16
const CRUST_RADIUS := 2
const TileGeneratorScript = preload("res://src/exploration/TileGenerator.gd")
## Drawn art (cowir-sprites, manifest prop_art): the lit bowl's coals sit on this row, and a strip plays at this many seconds a frame.
const COAL_ROW := 12
const FLAME_FRAME_SECONDS := 0.12
## Every prop_art kind this layer reads (test_a_prop_is_drawn_not_painted asks).
const ART_KINDS := ["brazier_cold", "brazier_lit", "brazier_flame", "carried_flame", "lava_crust"]

var _cave: Node = null
var _container: Node2D = null
var _lit: Dictionary = {}  ## cold brazier id -> true once lit
var _flame_until_ms: int = 0
var _carried: Sprite2D = null


static func scan_braziers(floor_layouts: Dictionary) -> Array:
	var out: Array = []
	var floors: Array = floor_layouts.keys()
	floors.sort()
	for f in floors:
		var rows: Array = floor_layouts[f]
		for y in rows.size():
			var row: String = rows[y]
			for x in row.length():
				if row[x] == ETERNAL_CHAR or row[x] == COLD_CHAR:
					out.append({"id": "br%d" % out.size(), "floor": int(f), "cell": Vector2i(x, y), "eternal": row[x] == ETERNAL_CHAR})
	return out


static func brazier_at(braziers: Array, floor_num: int, cell: Vector2i) -> Dictionary:
	for b in braziers:
		if int(b["floor"]) == floor_num and (b["cell"] as Vector2i) == cell:
			return b
	return {}


static func is_lit(brazier: Dictionary, lit: Dictionary) -> bool:
	return bool(brazier.get("eternal", false)) or bool(lit.get(str(brazier.get("id", "")), false))


## The lava cells a lit brazier cools: its authored crust list, else every lava cell within CRUST_RADIUS of it.
static func crust_of(floor_layouts: Dictionary, brazier_effects: Dictionary, brazier: Dictionary) -> Array:
	var eff: Dictionary = brazier_effects.get(str(brazier["id"]), {})
	if eff.has("crust"):
		var authored: Array = []
		for p in eff["crust"]:
			authored.append(Vector2i(int(p[0]), int(p[1])))
		return authored
	var out: Array = []
	var c: Vector2i = brazier["cell"]
	var rows: Array = floor_layouts.get(int(brazier["floor"]), [])
	for dy in range(-CRUST_RADIUS, CRUST_RADIUS + 1):
		for dx in range(-CRUST_RADIUS, CRUST_RADIUS + 1):
			var q := c + Vector2i(dx, dy)
			if q.y < 0 or q.y >= rows.size() or q.x < 0 or q.x >= str(rows[q.y]).length():
				continue
			if str(rows[q.y])[q.x] == "l":
				out.append(q)
	return out


## Whether lava at (floor_num, cell) has crusted over, given which cold braziers are lit.
static func is_crusted(floor_layouts: Dictionary, brazier_effects: Dictionary, floor_num: int, cell: Vector2i, lit: Dictionary) -> bool:
	for b in scan_braziers(floor_layouts):
		if int(b["floor"]) != floor_num or bool(b["eternal"]) or not is_lit(b, lit):
			continue
		if cell in crust_of(floor_layouts, brazier_effects, b):
			return true
	return false


## ---- instance / scene wiring ----

func attach(cave: Node) -> void:
	_cave = cave
	_container = Node2D.new()
	_container.name = "FireLayerNodes"
	cave.add_child(_container)
	_load()


func _load() -> void:
	_lit.clear()
	var gs := get_node_or_null("/root/GameState")
	if gs == null or _cave == null:
		return
	for k in (gs.game_constants.get(str(_cave.cave_id) + "_fire", {}).get("lit", []) as Array):
		_lit[str(k)] = true


func _save() -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs == null or _cave == null:
		return
	gs.game_constants[str(_cave.cave_id) + "_fire"] = {"lit": _lit.keys()}


func lit_state() -> Dictionary:
	return _lit.duplicate()


func carrying_flame() -> bool:
	return Time.get_ticks_msec() < _flame_until_ms


func rebuild_floor(floor_num: int) -> void:
	if _cave == null or _container == null:
		return
	for c in _container.get_children():
		c.queue_free()
	var braziers := scan_braziers(_cave.floor_layouts)
	var crust_atlas: Vector2i = _cave._get_atlas_coords(TileGeneratorScript.TileType.CAVE_FLOOR)
	for b in braziers:
		if int(b["floor"]) != floor_num:
			continue
		var cell: Vector2i = b["cell"]
		var ts := int(_cave.TILE_SIZE)
		var pos := Vector2(cell.x * ts + ts / 2, cell.y * ts + ts / 2)
		var marker := _brazier_marker(pos, is_lit(b, _lit))
		_container.add_child(marker)
		_container.add_child(_brazier_body(pos, ts))
		var trigger := BrazierTrigger.new()
		trigger.brazier_id = str(b["id"])
		trigger.layer = self
		trigger.position = pos
		InteractGeometry.setup_trigger_collision(trigger, Vector2(30, 30))
		trigger.add_to_group("interactables")
		_container.add_child(trigger)
		if bool(b["eternal"]) or not is_lit(b, _lit):
			continue
		for q in crust_of(_cave.floor_layouts, _cave.brazier_effects, b):
			_cave.tile_map.set_cell(q, 0, crust_atlas)
			_container.add_child(_crust_node(q, ts))


## Public so BrazierTrigger.interact() can call it: take flame from a lit brazier, or light a cold one with it.
func use_brazier(brazier_id: String) -> String:
	if _cave == null:
		return ""
	var b: Dictionary = {}
	for x in scan_braziers(_cave.floor_layouts):
		if str(x["id"]) == brazier_id:
			b = x
	if b.is_empty():
		return ""
	var sm := get_node_or_null("/root/SoundManager")
	var said := ""
	if is_lit(b, _lit):
		_flame_until_ms = Time.get_ticks_msec() + int(FLAME_SECONDS * 1000.0)
		_show_carried_flame()
		said = "You take the flame. It won't last long."
		if sm:
			sm.play_ui("brazier_take_flame")
	elif carrying_flame():
		_lit[brazier_id] = true
		_save()
		said = "The brazier catches. The lava nearby dulls to a crust."
		if sm:
			sm.play_ui("brazier_light")
		rebuild_floor(int(_cave.current_floor))
	else:
		said = "Cold. It needs a flame."
		if sm:
			sm.play_ui("menu_error")
	if is_instance_valid(_cave):
		Toast.show(_cave, said)
	return said


func _show_carried_flame() -> void:
	var p: Node2D = _cave.get("player")
	if p == null or not is_instance_valid(p):
		return
	if _carried == null or not is_instance_valid(_carried):
		_carried = Sprite2D.new()
		_carried.name = "CarriedFlame"
		_carried.texture = _flame_texture()
		_carried.position = Vector2(0, -34)
		var drawn := strip_frames(art_texture("carried_flame"), int(art_entry("carried_flame").get("frames", 1)))
		if not drawn.is_empty():
			_carried.texture = drawn[0]
			_carried.set_meta(&"df_frames", drawn)
		p.add_child(_carried)
	_carried.visible = true


func _process(_delta: float) -> void:
	if _carried != null and is_instance_valid(_carried) and _carried.visible:
		var left := float(_flame_until_ms - Time.get_ticks_msec()) / 1000.0
		if left <= 0.0:
			_carried.visible = false
			var sm := get_node_or_null("/root/SoundManager")
			if sm:
				sm.play_ui("flame_gutter")
		else:
			_carried.scale = Vector2.ONE * clampf(0.5 + left / FLAME_SECONDS, 0.5, 1.2)
			var fr: Array = _carried.get_meta(&"df_frames", [])
			if not fr.is_empty():
				_carried.texture = fr[int(Time.get_ticks_msec() / (FLAME_FRAME_SECONDS * 1000.0)) % fr.size()]


func _brazier_marker(pos: Vector2, lit: bool) -> Node2D:
	var m := Node2D.new()
	m.position = pos
	m.set_meta(&"df_role", "brazier_lit" if lit else "brazier_cold")
	var bowl := Sprite2D.new()
	var bowl_art := art_texture("brazier_lit" if lit else "brazier_cold")
	bowl.texture = bowl_art if bowl_art != null else _bowl_texture()
	bowl.set_meta(&"df_drawn", bowl_art != null)
	m.add_child(bowl)
	if lit:
		m.add_child(_brazier_flame(bowl.texture.get_height()))
	return m


## The brazier's cell draws as floor, so this body is what stops the party walking through the bowl.
func _brazier_body(pos: Vector2, ts: int) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	body.set_meta(&"df_role", "brazier_body")
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(ts, ts)
	shape.shape = rect
	body.add_child(shape)
	return body


## A drawn flame strip loops as an AnimatedSprite2D with its bottom on the coals; otherwise the painted flame.
func _brazier_flame(bowl_h: int) -> Node2D:
	var drawn := strip_frames(art_texture("brazier_flame"), int(art_entry("brazier_flame").get("frames", 1)))
	if drawn.is_empty():
		var fl := Sprite2D.new()
		fl.texture = _flame_texture()
		fl.position = Vector2(0, -12)
		return fl
	var sf := SpriteFrames.new()
	sf.set_animation_speed(&"default", 1.0 / FLAME_FRAME_SECONDS)
	for t in drawn:
		sf.add_frame(&"default", t)
	var an := AnimatedSprite2D.new()
	an.sprite_frames = sf
	an.position = Vector2(0, COAL_ROW - bowl_h / 2.0 - (drawn[0] as Texture2D).get_height() / 2.0)
	an.set_meta(&"df_drawn", true)
	an.play(&"default")
	return an


func _crust_node(q: Vector2i, ts: int) -> Node:
	var art := art_texture("lava_crust")
	if art != null:
		var sp := Sprite2D.new()
		sp.texture = art
		sp.centered = false
		sp.position = Vector2(q.x * ts, q.y * ts)
		sp.set_meta(&"df_role", "crust")
		return sp
	var crust := ColorRect.new()
	crust.color = Color(0.35, 0.12, 0.06, 0.55)
	crust.size = Vector2(ts, ts)
	crust.position = Vector2(q.x * ts, q.y * ts)
	crust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crust.set_meta(&"df_role", "crust")
	return crust


static func art_entry(kind: String) -> Dictionary:
	return VillageProp.prop_art_entry(kind, "fire_cave")


static func art_texture(kind: String) -> Texture2D:
	var e := art_entry(kind)
	return null if e.is_empty() else load(str(e["path"])) as Texture2D


## A horizontal strip of `frames` equal cells, cut into one texture each; [] for no texture.
static func strip_frames(tex: Texture2D, frames: int) -> Array:
	if tex == null:
		return []
	var n := maxi(frames, 1)
	var img := tex.get_image()
	var w := img.get_width() / n
	var out: Array = []
	for i in n:
		out.append(ImageTexture.create_from_image(img.get_region(Rect2i(i * w, 0, w, img.get_height()))))
	return out


static func _bowl_texture() -> ImageTexture:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	var iron := Color(0.3, 0.28, 0.3)
	for y in range(8, 14):
		for x in range(3 + (y - 8) / 2, 21 - (y - 8) / 2):
			img.set_pixel(x, y, iron.lightened(0.15) if y == 8 else iron)
	for y in range(14, 22):
		img.set_pixel(11, y, iron.darkened(0.2))
		img.set_pixel(12, y, iron)
	for x in range(7, 17):
		img.set_pixel(x, 22, iron.darkened(0.3))
	return ImageTexture.create_from_image(img)


static func _flame_texture() -> ImageTexture:
	var img := Image.create(12, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		var half := int(round(5.0 * sin(PI * float(y) / 16.0)))
		for x in range(6 - half, 6 + half):
			var core := absi(x - 6) < half / 2 and y > 6
			img.set_pixel(x, y, Color(1.0, 0.9, 0.4) if core else Color(1.0, 0.45, 0.1, 0.9))
	return ImageTexture.create_from_image(img)


class BrazierTrigger extends Area2D:
	var brazier_id: String = ""
	var layer: DungeonFire = null

	func interact(_player: Node2D) -> void:
		if layer and is_instance_valid(layer):
			layer.use_brazier.call_deferred(brazier_id)  # lighting rebuilds the floor; interact runs inside a physics query flush
