extends Node
class_name DungeonPuzzleLayer

## Reusable, additive puzzle vocabulary for DragonCave subclasses (struktured 2026-09-06).
## Chars: a-f portals (twin found by 2 occurrences, or a portal_links override), S pressure plate (auto), L lever (interact).
## switch_effects[id]: {"flip":[[x,y],...]} | {"reveal":"portal_c"} | {"trap":"encounter"|"warp"}; ids come from scan_switches.
## Switches persist in GameState.game_constants[cave_id + "_switches"]; static scan_*/*_destination fns are the single source of truth the solver test also uses.

const PORTAL_CHARS := ["a", "b", "c", "d", "e", "f"]
const TileGeneratorScript = preload("res://src/exploration/TileGenerator.gd")

var _cave: Node = null
var _container: Node2D = null
var _active: Dictionary = {}   ## switch_id -> true
var _revealed: Dictionary = {} ## reveal key ("portal_c", "stairs_up", ...) -> true
## The floor the last switch opened something on when it was not this one; 0 when none yet.
var last_remote_flip_floor: int = 0


## ---- static / pure data helpers (shared with the solver test) ----

static func scan_portals(floor_layouts: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var floors: Array = floor_layouts.keys()
	floors.sort()
	for f in floors:
		var rows: Array = floor_layouts[f]
		for y in range(rows.size()):
			var row: String = rows[y]
			for x in range(row.length()):
				var ch := row[x]
				if ch in PORTAL_CHARS:
					if not out.has(ch):
						out[ch] = []
					(out[ch] as Array).append({"floor": int(f), "cell": Vector2i(x, y)})
	return out


static func scan_switches(floor_layouts: Dictionary) -> Array:
	var out: Array = []
	var floors: Array = floor_layouts.keys()
	floors.sort()
	var idx := 0
	for f in floors:
		var rows: Array = floor_layouts[f]
		for y in range(rows.size()):
			var row: String = rows[y]
			for x in range(row.length()):
				var ch := row[x]
				if ch == "S" or ch == "L":
					out.append({
						"id": "sw%d" % idx,
						"floor": int(f),
						"cell": Vector2i(x, y),
						"kind": "plate" if ch == "S" else "lever",
					})
					idx += 1
	return out


## Empty Array = every portal id resolves to exactly 2 endpoints.
static func validate_portal_pairs(floor_layouts: Dictionary, portal_links: Dictionary) -> Array:
	var errors: Array = []
	var occ := scan_portals(floor_layouts)
	for ch in occ:
		var n: int = (occ[ch] as Array).size()
		if n == 2:
			continue
		if n == 1 and portal_links.has(ch):
			continue
		errors.append("portal '%s' has %d occurrence(s) in floor_layouts and no portal_links override" % [ch, n])
	return errors


## The OTHER endpoint of the portal standing at (from_floor, from_cell), or {} if none.
static func portal_destination(floor_layouts: Dictionary, portal_links: Dictionary, from_floor: int, from_cell: Vector2i) -> Dictionary:
	var ch := _char_at(floor_layouts, from_floor, from_cell)
	if ch == "" or not (ch in PORTAL_CHARS):
		return {}
	var occ: Array = scan_portals(floor_layouts).get(ch, [])
	for entry in occ:
		if int(entry["floor"]) == from_floor and (entry["cell"] as Vector2i) == from_cell:
			continue
		return entry
	if portal_links.has(ch):
		var link: Dictionary = portal_links[ch]
		if link.has("cell"):
			var c: Array = link["cell"]
			return {"floor": int(link.get("floor", from_floor)), "cell": Vector2i(int(c[0]), int(c[1]))}
	return {}


## portal_char -> the reveal key that unlocks it, derived from switch_effects.
static func gated_portal_chars(switch_effects: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for sw_id in switch_effects:
		var reveal = (switch_effects[sw_id] as Dictionary).get("reveal", "")
		if reveal is String and (reveal as String).begins_with("portal_"):
			out[(reveal as String).substr(7)] = reveal
	return out


## Floor each scanned switch lives on. An id with no S/L glyph (a one-floor fixture) is absent.
static func switch_home_floors(floor_layouts: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for sw in scan_switches(floor_layouts):
		out[str(sw["id"])] = int(sw["floor"])
	return out


## The floor a switch's flip opens: its own, unless the effect names another ({"floor": 4, "flip": [...]}).
static func flip_floor(effect: Dictionary, home: int) -> int:
	return int(effect.get("floor", home))


## A flip list is coordinates on its target floor (the switch's own by default). The same x,y elsewhere is a different wall.
static func is_walkable(floor_layouts: Dictionary, switch_effects: Dictionary, floor_num: int, cell: Vector2i, active: Dictionary) -> bool:
	var ch := _char_at(floor_layouts, floor_num, cell)
	if ch == "":
		return false
	if ch != "M" and ch != "l":
		return true
	var homes := switch_home_floors(floor_layouts)
	for sw_id in switch_effects:
		if not bool(active.get(sw_id, false)):
			continue
		var eff: Dictionary = switch_effects[sw_id]
		if homes.has(sw_id) and flip_floor(eff, int(homes[sw_id])) != floor_num:
			continue
		if not homes.has(sw_id) and eff.has("floor") and int(eff["floor"]) != floor_num:
			continue
		for pair in eff.get("flip", []):
			if int(pair[0]) == cell.x and int(pair[1]) == cell.y:
				return true
	return false


## Whether the portal sitting at (floor_num, cell) can be used given `active` switches.
static func portal_usable(switch_effects: Dictionary, floor_layouts: Dictionary, floor_num: int, cell: Vector2i, active: Dictionary) -> bool:
	var ch := _char_at(floor_layouts, floor_num, cell)
	if ch == "":
		return false
	var gated := gated_portal_chars(switch_effects)
	if not gated.has(ch):
		return true
	var reveal_key: String = gated[ch]
	for sw_id in switch_effects:
		var eff: Dictionary = switch_effects[sw_id]
		if str(eff.get("reveal", "")) == reveal_key and bool(active.get(sw_id, false)):
			return true
	return false


static func _char_at(floor_layouts: Dictionary, floor_num: int, cell: Vector2i) -> String:
	var rows: Array = floor_layouts.get(floor_num, [])
	if cell.y < 0 or cell.y >= rows.size():
		return ""
	var row: String = rows[cell.y]
	if cell.x < 0 or cell.x >= row.length():
		return ""
	return row[cell.x]


## ---- instance / scene wiring ----

func attach(cave: Node) -> void:
	_cave = cave
	_container = Node2D.new()
	_container.name = "PuzzleLayerNodes"
	cave.add_child(_container)
	_load_persisted_state()


func _load_persisted_state() -> void:
	_active.clear()
	_revealed.clear()
	var gs := get_node_or_null("/root/GameState")
	if gs == null or _cave == null:
		return
	var key: String = str(_cave.cave_id) + "_switches"
	var saved: Dictionary = gs.game_constants.get(key, {})
	for k in saved:
		_active[str(k)] = bool(saved[k])
	var effects: Dictionary = _cave.switch_effects
	for k in _active:
		if not _active[k] or not effects.has(k):
			continue
		var reveal = (effects[k] as Dictionary).get("reveal", "")
		if reveal is String and reveal != "":
			_revealed[reveal] = true


func _save_persisted_state() -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs == null or _cave == null:
		return
	gs.game_constants[str(_cave.cave_id) + "_switches"] = _active.duplicate()


## Wraps the player between opposite edges on a wrap_floors floor -- "infinite directions".
func _process(_delta: float) -> void:
	if _cave == null or _cave.player == null or not is_instance_valid(_cave.player):
		return
	if not (int(_cave.current_floor) in (_cave.wrap_floors as Array)):
		return
	var w: float = float(_cave.map_w() * _cave.TILE_SIZE)
	var h: float = float(_cave.map_h() * _cave.TILE_SIZE)
	var p: Vector2 = _cave.player.position
	var wrapped := Vector2(fposmod(p.x, w), fposmod(p.y, h))
	if wrapped != p:
		_cave.player.position = wrapped
		if _cave.camera:
			_cave.camera.reset_smoothing()
		var sm := get_node_or_null("/root/SoundManager")
		if sm:
			sm.play_ui("portal_enter")


## Clears and respawns every puzzle-layer node for floor_num from persisted state -- called on floor entry and after any switch fires.
func rebuild_floor(floor_num: int) -> void:
	if _cave == null or _container == null:
		return
	for c in _container.get_children():
		c.queue_free()
	_consume_bypass_puzzle()
	_apply_flip_tiles(floor_num)
	_spawn_portals(floor_num)
	_spawn_switches(floor_num)


## Skiptrotter's Bypass Puzzle resolves every non-trap switch dungeon-wide, same shape as QuestChicken's bypass; traps are untouched.
func _consume_bypass_puzzle() -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs == null or not bool(gs.game_constants.get("meta_auto_solve_puzzle_pending", false)):
		return
	var effects: Dictionary = _cave.switch_effects
	if effects.is_empty():
		return
	gs.game_constants["meta_auto_solve_puzzle_pending"] = false
	var solved := false
	for sw_id in effects:
		var eff: Dictionary = effects[sw_id]
		if eff.has("trap") or bool(_active.get(sw_id, false)):
			continue
		_active[sw_id] = true
		var reveal = eff.get("reveal", "")
		if reveal is String and reveal != "":
			_revealed[reveal] = true
		solved = true
	if solved:
		_save_persisted_state()
		if _cave and is_instance_valid(_cave):
			Toast.show_warning(_cave, "The puzzle concedes. Every honest switch in the warren has already been thrown.")


func _apply_flip_tiles(floor_num: int) -> void:
	var effects: Dictionary = _cave.switch_effects
	var homes := switch_home_floors(_cave.floor_layouts)
	var floor_atlas: Vector2i = _cave._get_atlas_coords(TileGeneratorScript.TileType.CAVE_FLOOR)
	for sw_id in effects:
		if not bool(_active.get(sw_id, false)):
			continue
		var eff: Dictionary = effects[sw_id]
		if homes.has(sw_id) and flip_floor(eff, int(homes[sw_id])) != floor_num:
			continue
		if not homes.has(sw_id) and eff.has("floor") and int(eff["floor"]) != floor_num:
			continue
		for pair in eff.get("flip", []):
			_cave.tile_map.set_cell(Vector2i(int(pair[0]), int(pair[1])), 0, floor_atlas)


func _spawn_portals(floor_num: int) -> void:
	var occ: Dictionary = scan_portals(_cave.floor_layouts)
	for ch in occ:
		for entry in (occ[ch] as Array):
			if int(entry["floor"]) != floor_num:
				continue
			var cell: Vector2i = entry["cell"]
			## A warped party never saw the lever; on the boss floor the portal is their stair (DragonCave.warped_here).
			var usable := portal_usable(_cave.switch_effects, _cave.floor_layouts, floor_num, cell, _active) or _warped_here()
			var pos := Vector2(cell.x * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2, cell.y * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2)
			var marker := _create_portal_marker(pos, ch)
			marker.visible = usable
			_container.add_child(marker)
			if not usable:
				continue
			var area := Area2D.new()
			area.name = "Portal_%s_%d_%d" % [ch, cell.x, cell.y]
			area.position = pos
			InteractGeometry.setup_trigger_collision(area, Vector2(24, 24))
			area.body_entered.connect(_on_portal_body_entered.bind(ch, floor_num, cell))
			_container.add_child(area)


func _warped_here() -> bool:
	return _cave.has_method("warped_here") and _cave.warped_here()


func _on_portal_body_entered(body: Node2D, ch: String, from_floor: int, from_cell: Vector2i) -> void:
	if not body.has_method("set_can_move"):
		return
	if _warped_here():
		if not bool(_cave._transitioning):
			_cave.leave_as_they_came()
		return
	var dest := portal_destination(_cave.floor_layouts, _cave.portal_links, from_floor, from_cell)
	if dest.is_empty():
		return
	var cell: Vector2i = dest["cell"]
	var landing := Vector2(cell.x * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2, cell.y * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2)
	_cave.puzzle_warp_to(int(dest["floor"]), landing)


func _spawn_switches(floor_num: int) -> void:
	for sw in scan_switches(_cave.floor_layouts):
		if int(sw["floor"]) != floor_num:
			continue
		var sw_id: String = sw["id"]
		var cell: Vector2i = sw["cell"]
		var pos := Vector2(cell.x * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2, cell.y * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2)
		var thrown: bool = bool(_active.get(sw_id, false))
		_container.add_child(_create_switch_marker(pos, str(sw["kind"]), thrown))
		if thrown:
			continue  # one-shot: already used
		if sw["kind"] == "plate":
			var area := Area2D.new()
			area.name = "Plate_%s" % sw_id
			area.position = pos
			InteractGeometry.setup_trigger_collision(area, Vector2(28, 28))
			area.body_entered.connect(_on_plate_entered.bind(sw_id))
			_container.add_child(area)
		else:
			var lever := LeverTrigger.new()
			lever.name = "Lever_%s" % sw_id
			lever.switch_id = sw_id
			lever.layer = self
			lever.position = pos
			InteractGeometry.setup_trigger_collision(lever, Vector2(28, 28))
			lever.add_to_group("interactables")
			_container.add_child(lever)


func _on_plate_entered(body: Node2D, sw_id: String) -> void:
	if body.has_method("set_can_move"):
		activate_switch.call_deferred(sw_id)  # rebuild_floor adds areas; never during a physics flush


## Public so LeverTrigger.interact() and plate body_entered can both call it.
func activate_switch(switch_id: String) -> void:
	if _cave == null or bool(_active.get(switch_id, false)):
		return
	var effects: Dictionary = (_cave.switch_effects as Dictionary).get(switch_id, {})
	_active[switch_id] = true
	var sm := get_node_or_null("/root/SoundManager")
	if effects.has("flip"):
		if sm:
			# A flip turns a wall cell into floor: a stone passage grinding open, not oak on hinges.
			sm.play_ui("passage_grind")
		if effects.has("floor") and int(effects["floor"]) != int(_cave.current_floor):
			last_remote_flip_floor = int(effects["floor"])
			if _cave.has_method("show_remote_flip_notice"):
				_cave.show_remote_flip_notice(last_remote_flip_floor)
	if effects.has("reveal"):
		_revealed[str(effects["reveal"])] = true
		if sm:
			sm.play_ui("portal_activate")
	var trap := str(effects.get("trap", ""))
	if trap == "encounter":
		if sm:
			sm.play_ui("surprised_chime")
		var es := get_node_or_null("/root/EncounterSystem")
		if es:
			es.forced_encounter_next_step = true
	elif trap == "warp":
		if sm:
			sm.play_ui("surprised_chime")
	_save_persisted_state()
	rebuild_floor(int(_cave.current_floor))
	if trap == "warp":
		_trap_warp_player()


func _trap_warp_player() -> void:
	var occ: Dictionary = scan_portals(_cave.floor_layouts)
	var all_entries: Array = []
	for ch in occ:
		all_entries.append_array(occ[ch] as Array)
	if all_entries.is_empty():
		return
	var pick: Dictionary = all_entries[randi() % all_entries.size()]
	var cell: Vector2i = pick["cell"]
	var landing := Vector2(cell.x * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2, cell.y * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2)
	_cave.puzzle_warp_to(int(pick["floor"]), landing)


## Procedural glowing rune portal -- one portal char, one hue, deterministic; no text, ever.
func _create_portal_marker(pos: Vector2, ch: String) -> Node2D:
	var marker := Node2D.new()
	marker.position = pos
	var hue: float = float(ch.unicode_at(0) % 6) / 6.0
	var tint := Color.from_hsv(hue, 0.65, 0.95, 1.0)
	var base := Sprite2D.new()
	base.texture = _portal_ring_texture(tint)
	base.centered = true
	marker.add_child(base)
	var core := Sprite2D.new()
	core.texture = _portal_core_texture(tint)
	core.centered = true
	marker.add_child(core)
	marker.ready.connect(func():
		var spin := marker.create_tween()
		spin.set_loops()
		spin.tween_property(core, "rotation", TAU, 2.4).from(0.0)
		var pulse := marker.create_tween()
		pulse.set_loops()
		pulse.tween_property(core, "modulate:a", 0.55, 0.6)
		pulse.tween_property(core, "modulate:a", 1.0, 0.6)
	)
	return marker


## Stone ring + hue ticks, one per portal pair -- the hue is the ONLY identity a pair shares.
func _portal_ring_texture(tint: Color) -> ImageTexture:
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var center := Vector2(size / 2.0, size / 2.0)
	var stone := Color(0.30, 0.30, 0.34, 0.95)
	var stone_dark := Color(0.16, 0.16, 0.20, 0.95)
	var ring := tint
	ring.a = 0.9
	for y in range(size):
		for x in range(size):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(center)
			if d > 15.0 and d <= 16.5:
				img.set_pixel(x, y, stone_dark)
			elif d > 12.5 and d <= 15.0:
				img.set_pixel(x, y, stone)
			elif d > 10.0 and d <= 12.5:
				var ang := atan2(y + 0.5 - center.y, x + 0.5 - center.x)
				var tick := fmod(ang + PI, PI / 3.0) < 0.35
				img.set_pixel(x, y, ring if tick else stone_dark)
	return ImageTexture.create_from_image(img)


## The spiral swirl that rotates and pulses -- deterministic shape, hue from the portal's pair.
func _portal_core_texture(tint: Color) -> ImageTexture:
	var size := 14
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var center := Vector2(size / 2.0, size / 2.0)
	var glow := tint
	glow.a = 0.95
	var bright := tint.lightened(0.5)
	bright.a = 1.0
	for y in range(size):
		for x in range(size):
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(center)
			if d > 6.0:
				continue
			var ang := atan2(p.y - center.y, p.x - center.x)
			var spiral := fmod(ang * 2.0 + d * 1.6, TAU)
			if spiral < 1.4:
				img.set_pixel(x, y, bright if d < 3.0 else glow)
	return ImageTexture.create_from_image(img)


## Stone plate (depresses when thrown) or lever (flips when thrown) -- no text, ever.
func _create_switch_marker(pos: Vector2, kind: String, thrown: bool) -> Node2D:
	var marker := Node2D.new()
	marker.position = pos
	var spr := Sprite2D.new()
	spr.texture = _pressure_plate_texture(thrown) if kind == "plate" else lever_look(thrown)
	spr.centered = true
	marker.add_child(spr)
	if thrown:
		spr.scale = Vector2(1.0, 0.7)  # one-shot settle: it visibly locks down / flips into place
		marker.ready.connect(func():
			var tween := marker.create_tween()
			tween.tween_property(spr, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		)
	else:
		marker.ready.connect(func():
			var tween := marker.create_tween()
			tween.set_loops()
			tween.tween_property(spr, "modulate:a", 0.75, 0.8)
			tween.tween_property(spr, "modulate:a", 1.0, 0.8)
		)
	return marker


## Octagonal stone plate; thrown = sunken, darker, with a locked metal latch bar across it.
func _pressure_plate_texture(thrown: bool) -> ImageTexture:
	var size := 28
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var stone := Color(0.30, 0.28, 0.22) if thrown else Color(0.55, 0.52, 0.40)
	var stone_light := Color(0.38, 0.35, 0.28) if thrown else Color(0.70, 0.66, 0.50)
	var stone_dark := Color(0.18, 0.16, 0.12) if thrown else Color(0.35, 0.32, 0.22)
	var outline := Color(0.10, 0.09, 0.06)
	for y in range(size):
		for x in range(size):
			if (x < 3 and y < 3) or (x < 3 and y > size - 4) or (x > size - 4 and y < 3) or (x > size - 4 and y > size - 4):
				continue  # clipped corners -- octagon, not a square
			if x == 2 or x == size - 3 or y == 2 or y == size - 3:
				img.set_pixel(x, y, outline)
			elif thrown and y > size - 10:
				img.set_pixel(x, y, stone_dark)
			elif not thrown and y < 10:
				img.set_pixel(x, y, stone_light)
			else:
				img.set_pixel(x, y, stone)
	if thrown:
		var metal := Color(0.72, 0.68, 0.35)
		var metal_dark := Color(0.45, 0.42, 0.18)
		for x in range(5, size - 5):
			img.set_pixel(x, size / 2 - 1, metal)
			img.set_pixel(x, size / 2, metal)
		img.set_pixel(4, size / 2 - 1, metal_dark)
		img.set_pixel(size - 5, size / 2 - 1, metal_dark)
	return ImageTexture.create_from_image(img)


## Every prop_art kind this layer reads (test_a_prop_is_drawn_not_painted asks).
const ART_KINDS := ["lever_off", "lever_on"]

## The drawn lever when its art is on disk, else the painted one.
func lever_look(thrown: bool) -> Texture2D:
	var art := DungeonMechanics.drawn_art("lever_on" if thrown else "lever_off")
	return art if art != null else _lever_texture(thrown)


## Stone base + metal arm; the arm angle MIRRORS across vertical when thrown -- an actual flip.
func _lever_texture(thrown: bool) -> ImageTexture:
	var size := 28
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	var base_stone := Color(0.32, 0.30, 0.34)
	var base_dark := Color(0.18, 0.17, 0.20)
	for y in range(size - 8, size):
		for x in range(6, size - 6):
			img.set_pixel(x, y, base_dark if (x == 6 or x == size - 7 or y == size - 1) else base_stone)
	var metal := Color(0.75, 0.65, 0.22) if not thrown else Color(0.55, 0.78, 0.40)
	var metal_bright := Color(0.92, 0.85, 0.45) if not thrown else Color(0.75, 0.95, 0.55)
	var pivot := Vector2(size / 2.0, size - 8.0)
	var tip_angle := deg_to_rad(-135.0) if not thrown else deg_to_rad(-45.0)
	var tip := pivot + Vector2(cos(tip_angle), sin(tip_angle)) * 16.0
	_stamp_thick_line(img, pivot, tip, metal, 2)
	_stamp_disc(img, tip, 2.2, metal_bright)
	_stamp_disc(img, pivot, 1.6, metal)
	return ImageTexture.create_from_image(img)


static func _stamp_disc(img: Image, center: Vector2, radius: float, color: Color) -> void:
	var r := int(ceil(radius))
	for y in range(int(center.y) - r, int(center.y) + r + 1):
		for x in range(int(center.x) - r, int(center.x) + r + 1):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			if Vector2(x + 0.5, y + 0.5).distance_to(center) <= radius:
				img.set_pixel(x, y, color)


static func _stamp_thick_line(img: Image, from_pt: Vector2, to_pt: Vector2, color: Color, thickness: int) -> void:
	var steps := int(ceil(from_pt.distance_to(to_pt)))
	for i in range(steps + 1):
		var t := float(i) / maxf(1.0, float(steps))
		_stamp_disc(img, from_pt.lerp(to_pt, t), float(thickness) / 2.0, color)


## Lever = requires interact(), unlike a pressure plate's auto-trigger.
class LeverTrigger extends Area2D:
	var switch_id: String = ""
	var layer: DungeonPuzzleLayer = null

	## ⛔ DEFERRED FOR THE SAME REASON THE PRESSURE PLATE IS (:323), which was fixed and this was not.
	## `activate_switch` -> `rebuild_floor` -> `_spawn_portals`/`_spawn_switches` construct `Area2D`s
	## with shapes, and `interact()` is dispatched from OverworldController right after its
	## `intersect_point` query — so building them here errored with "Can't change this state while
	## flushing queries ... area_set_shape_disabled". One occurrence in struktured's 2026-10-12
	## session, immediately after the trap's `surprised_chime`, which is what located it.
	func interact(_player: Node2D) -> void:
		if layer and is_instance_valid(layer):
			layer.activate_switch.call_deferred(switch_id)
