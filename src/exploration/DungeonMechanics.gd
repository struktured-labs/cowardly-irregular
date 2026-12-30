extends Node
class_name DungeonMechanics

## Reusable opt-in key/door + bomb/crack puzzle vocabulary for DragonCave subclasses (struktured 2026-10-06 maze pass).
## Chars: K = small key pickup, Q = blast charge pickup, G = locked door (needs a key), Z = cracked wall (needs a charge).
## A pickup is collected once, permanently; a lock opens once a matching resource is held that hasn't been spent on an
## earlier lock of the same kind -- classic "any key opens any door of its type" Zelda small-key pooling, not 1:1 pairing.
## State persists in GameState.game_constants[cave_id + "_mechanics"]; static scan_*/lock_is_open are the single source
## of truth the solver test also uses, same shape as DungeonPuzzleLayer.

const KEY_CHAR := "K"
const BOMB_CHAR := "Q"
const DOOR_CHAR := "G"
const CRACK_CHAR := "Z"
const BIG_KEY_CHAR := "E"
const BIG_DOOR_CHAR := "V"
const RESOURCE_FOR_PICKUP := {"K": "key", "Q": "bomb", "E": "big_key"}
const RESOURCE_FOR_LOCK := {"G": "key", "Z": "bomb", "V": "big_key"}
## A cave's one Big Key is kept, not spent: it opens every big door in the cave, Zelda style.
const KEPT_RESOURCES := ["big_key"]
const TileGeneratorScript = preload("res://src/exploration/TileGenerator.gd")

var _cave: Node = null
var _container: Node2D = null
var _collected: Dictionary = {}  ## pickup_id -> true
var _opened: Dictionary = {}     ## lock_id -> true


## ---- static / pure data helpers (shared with the solver test) ----

static func scan_pickups(floor_layouts: Dictionary) -> Array:
	return _scan(floor_layouts, RESOURCE_FOR_PICKUP, "pk")


static func scan_locks(floor_layouts: Dictionary) -> Array:
	return _scan(floor_layouts, RESOURCE_FOR_LOCK, "lk")


static func _scan(floor_layouts: Dictionary, char_map: Dictionary, prefix: String) -> Array:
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
				if char_map.has(ch):
					out.append({"id": "%s%d" % [prefix, idx], "floor": int(f), "cell": Vector2i(x, y), "resource": char_map[ch]})
					idx += 1
	return out


static func lock_id_at(locks: Array, floor_num: int, cell: Vector2i) -> String:
	for lk in locks:
		if int(lk["floor"]) == floor_num and (lk["cell"] as Vector2i) == cell:
			return str(lk["id"])
	return ""


static func pickup_id_at(pickups: Array, floor_num: int, cell: Vector2i) -> String:
	for pk in pickups:
		if int(pk["floor"]) == floor_num and (pk["cell"] as Vector2i) == cell:
			return str(pk["id"])
	return ""


## True if `resource` has been collected more times than it has been spent opening earlier locks, per collected/opened sets.
static func resource_available(resource: String, pickups: Array, locks: Array, collected: Dictionary, opened: Dictionary) -> bool:
	var have := 0
	for pk in pickups:
		if str(pk["resource"]) == resource and bool(collected.get(str(pk["id"]), false)):
			have += 1
	if resource in KEPT_RESOURCES:
		return have > 0
	var spent := 0
	for lk in locks:
		if str(lk["resource"]) == resource and bool(opened.get(str(lk["id"]), false)):
			spent += 1
	return have > spent


## ---- instance / scene wiring ----

func attach(cave: Node) -> void:
	_cave = cave
	_container = Node2D.new()
	_container.name = "MechanicsLayerNodes"
	cave.add_child(_container)
	_load_persisted_state()
	_load_round2_state()


func _load_persisted_state() -> void:
	_collected.clear()
	_opened.clear()
	var gs := get_node_or_null("/root/GameState")
	if gs == null or _cave == null:
		return
	var key: String = str(_cave.cave_id) + "_mechanics"
	var saved: Dictionary = gs.game_constants.get(key, {})
	for k in (saved.get("collected", []) as Array):
		_collected[str(k)] = true
	for k in (saved.get("opened", []) as Array):
		_opened[str(k)] = true


func _save_persisted_state() -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs == null or _cave == null:
		return
	gs.game_constants[str(_cave.cave_id) + "_mechanics"] = {
		"collected": _collected.keys(),
		"opened": _opened.keys(),
	}


## Clears and respawns every pickup/lock node for floor_num from persisted state -- called on floor entry and after any lock opens.
func rebuild_floor(floor_num: int) -> void:
	if _cave == null or _container == null:
		return
	# A slide must not carry the player away from the next floor's arrival point.
	if _ice_sliding and floor_num != _ice_floor:
		if _ice_tween != null and _ice_tween.is_valid():
			_ice_tween.kill()
		_ice_tween = null
		_ice_sliding = false
	for c in _container.get_children():
		c.queue_free()
	_apply_opened_tiles(floor_num)
	_spawn_pickups(floor_num)
	_spawn_locks(floor_num)
	rebuild_floor_round2(floor_num)


func _apply_opened_tiles(floor_num: int) -> void:
	var floor_atlas: Vector2i = _cave._get_atlas_coords(TileGeneratorScript.TileType.CAVE_FLOOR)
	for lk in scan_locks(_cave.floor_layouts):
		if int(lk["floor"]) != floor_num:
			continue
		if bool(_opened.get(str(lk["id"]), false)):
			_cave.tile_map.set_cell(lk["cell"], 0, floor_atlas)


func _spawn_pickups(floor_num: int) -> void:
	for pk in scan_pickups(_cave.floor_layouts):
		if int(pk["floor"]) != floor_num:
			continue
		var pid: String = str(pk["id"])
		if bool(_collected.get(pid, false)):
			continue
		var cell: Vector2i = pk["cell"]
		var pos := Vector2(cell.x * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2, cell.y * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2)
		var marker := _create_pickup_marker(pos, str(pk["resource"]))
		_container.add_child(marker)
		var area := Area2D.new()
		area.name = "Pickup_%s" % pid
		area.position = pos
		InteractGeometry.setup_trigger_collision(area, Vector2(22, 22))
		area.body_entered.connect(_on_pickup_entered.bind(pid, marker))
		_container.add_child(area)


func _on_pickup_entered(body: Node2D, pid: String, marker: Node2D) -> void:
	if not body.has_method("set_can_move") or bool(_collected.get(pid, false)):
		return
	_collected[pid] = true
	_save_persisted_state()
	if is_instance_valid(marker):
		marker.queue_free()
	var resource := ""
	for pk in scan_pickups(_cave.floor_layouts):
		if str(pk["id"]) == pid:
			resource = str(pk["resource"])
	var sm := get_node_or_null("/root/SoundManager")
	if sm:
		# A key on the floor is not a chest: no box, no lid, no latch. The Big Key is the one kept key and rings like it.
		sm.play_ui("big_key_obtain" if resource == "big_key" else "pickup_small")
	if _cave and is_instance_valid(_cave):
		Toast.show_success(_cave, PICKUP_TEXT.get(resource, "Found something."))


func _spawn_locks(floor_num: int) -> void:
	for lk in scan_locks(_cave.floor_layouts):
		if int(lk["floor"]) != floor_num:
			continue
		var lid: String = str(lk["id"])
		if bool(_opened.get(lid, false)):
			continue
		var cell: Vector2i = lk["cell"]
		var pos := Vector2(cell.x * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2, cell.y * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2)
		_container.add_child(_create_lock_marker(pos, str(lk["resource"])))
		var trigger := LockTrigger.new()
		trigger.lock_id = lid
		trigger.resource = str(lk["resource"])
		trigger.layer = self
		trigger.position = pos
		InteractGeometry.setup_trigger_collision(trigger, Vector2(30, 30))
		trigger.add_to_group("interactables")
		_container.add_child(trigger)


const PICKUP_TEXT := {"key": "Found a small key.", "bomb": "Found a blast charge.", "big_key": "Found the Big Key! It opens the great door."}
const LOCKED_TEXT := {"key": "It's locked. You need a key.", "bomb": "Cracked, but solid. You need a blast charge.", "big_key": "A great door with a great lock. Small keys need not apply."}


## Public so LockTrigger.interact() can call it.
func try_open(lock_id: String) -> void:
	if _cave == null or bool(_opened.get(lock_id, false)):
		return
	var locks := scan_locks(_cave.floor_layouts)
	var resource := ""
	for lk in locks:
		if str(lk["id"]) == lock_id:
			resource = str(lk["resource"])
	if resource == "":
		return
	if not resource_available(resource, scan_pickups(_cave.floor_layouts), locks, _collected, _opened):
		var sm_fail := get_node_or_null("/root/SoundManager")
		if sm_fail:
			sm_fail.play_ui("menu_error")
		if _cave and is_instance_valid(_cave):
			Toast.show_warning(_cave, LOCKED_TEXT.get(resource, "It won't open."))
		return
	_opened[lock_id] = true
	_save_persisted_state()
	var sm := get_node_or_null("/root/SoundManager")
	if sm:
		# A blast charge is not a door. The failure toast and the sprite already differentiate the lock kinds; this is the third surface.
		sm.play_ui("door_open" if resource == "key" else ("great_door_open" if resource == "big_key" else "wall_blast"))
	rebuild_floor(int(_cave.current_floor))


## Procedural diamond (key) / circle-with-fuse (bomb) marker -- no letters.
## Pickups that read on any cave floor: an outlined gold key, a round black bomb with a lit fuse. Each bobs and glints.
## Drawn art by resource (cowir-sprites, manifest prop_art); a missing key keeps the painted texture, and the Big Key its scale and tint.
const PICKUP_ART := {"key": "small_key", "big_key": "big_key"}
const LOCK_ART := {"key": "locked_door", "big_key": "great_door"}
const TIMED_PLATE_ART := "timed_plate"
const BARRIER_ART := "barrier"
## Every prop_art kind this layer reads (test_a_prop_is_drawn_not_painted asks).
const ART_KINDS := ["small_key", "big_key", "locked_door", "great_door", "timed_plate", "barrier"]

static func drawn_art(kind: String) -> Texture2D:
	if kind == "":
		return null
	var e: Dictionary = VillageProp.prop_art_entry(kind, "dungeon")
	return null if e.is_empty() else load(str(e["path"])) as Texture2D


func _create_pickup_marker(pos: Vector2, resource: String) -> Node2D:
	var marker := Node2D.new()
	marker.position = pos
	marker.set_meta(&"dm_role", "pickup_" + resource)
	var spr := Sprite2D.new()
	spr.texture = _bomb_texture() if resource == "bomb" else _key_texture()
	var drawn := drawn_art(PICKUP_ART.get(resource, ""))
	spr.set_meta(&"dm_drawn", drawn != null)
	if drawn != null:
		spr.texture = drawn
	elif resource == "big_key":
		spr.scale = Vector2(1.5, 1.5)
		spr.self_modulate = Color(1.0, 0.55, 0.35)
	spr.position = Vector2(0, -6)
	marker.add_child(spr)
	marker.ready.connect(func():
		var bob := marker.create_tween()
		bob.set_loops()
		bob.tween_property(spr, "position:y", -9.0, 0.6).set_trans(Tween.TRANS_SINE)
		bob.tween_property(spr, "position:y", -6.0, 0.6).set_trans(Tween.TRANS_SINE)
		var glint := marker.create_tween()
		glint.set_loops()
		glint.tween_property(spr, "modulate", Color(1.35, 1.3, 1.1), 0.5)
		glint.tween_property(spr, "modulate", Color(1, 1, 1), 0.9)
	)
	return marker


static func _outline(img: Image, ink: Color) -> void:
	var src := img.duplicate() as Image
	for y in img.get_height():
		for x in img.get_width():
			if src.get_pixel(x, y).a > 0.1:
				continue
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x >= 0 and q.y >= 0 and q.x < img.get_width() and q.y < img.get_height() and src.get_pixel(q.x, q.y).a > 0.1:
					img.set_pixel(x, y, ink)
					break


static func _key_texture() -> ImageTexture:
	var img := Image.create(16, 26, false, Image.FORMAT_RGBA8)
	var gold := Color(1.0, 0.84, 0.25)
	var hi := Color(1.0, 0.96, 0.7)
	var c := Vector2(7.5, 6.5)
	for y in 14:
		for x in 16:
			var d := Vector2(x, y).distance_to(c)
			if d <= 5.5 and d > 2.5:
				img.set_pixel(x, y, gold if d > 3.5 else hi)
	for y in range(12, 24):
		img.set_pixel(7, y, gold)
		img.set_pixel(8, y, gold.darkened(0.2))
	for y in [17, 18, 21, 22]:
		img.set_pixel(9, y, gold)
		img.set_pixel(10, y, gold.darkened(0.15))
	_outline(img, Color(0.25, 0.15, 0.02))
	return ImageTexture.create_from_image(img)


static func _bomb_texture() -> ImageTexture:
	var img := Image.create(22, 24, false, Image.FORMAT_RGBA8)
	var c := Vector2(10.5, 14.5)
	for y in 24:
		for x in 22:
			var d := Vector2(x, y).distance_to(c)
			if d <= 8.5:
				img.set_pixel(x, y, Color(0.12, 0.12, 0.15) if d > 2.0 or y > 13 else Color(0.5, 0.5, 0.58))
	for p in [Vector2i(13, 5), Vector2i(14, 4), Vector2i(15, 3), Vector2i(16, 3)]:
		img.set_pixel(p.x, p.y, Color(0.75, 0.55, 0.3))
	for p in [Vector2i(17, 2), Vector2i(18, 1), Vector2i(17, 1), Vector2i(18, 2)]:
		img.set_pixel(p.x, p.y, Color(1.0, 0.75, 0.2))
	img.set_pixel(19, 0, Color(1.0, 0.95, 0.6))
	_outline(img, Color(0.55, 0.5, 0.6))
	return ImageTexture.create_from_image(img)


## The lock in the wall: a bound door with a keyhole for a key, crack lines across the masonry for a charge.
func _create_lock_marker(pos: Vector2, resource: String) -> Node2D:
	var marker := Node2D.new()
	marker.position = pos
	marker.set_meta(&"dm_role", "lock_" + resource)
	var spr := Sprite2D.new()
	spr.texture = _crack_texture() if resource == "bomb" else _door_texture()
	var drawn := drawn_art(LOCK_ART.get(resource, ""))
	spr.set_meta(&"dm_drawn", drawn != null)
	if drawn != null:
		spr.texture = drawn
	elif resource == "big_key":
		spr.self_modulate = Color(1.0, 0.6, 0.45)
	marker.add_child(spr)
	return marker


static func _door_texture() -> ImageTexture:
	var img := Image.create(30, 30, false, Image.FORMAT_RGBA8)
	var wood := Color(0.45, 0.28, 0.14)
	img.fill(wood)
	for x in range(0, 30, 6):
		for y in 30:
			img.set_pixel(x, y, wood.darkened(0.4))
	var iron := Color(0.35, 0.35, 0.4)
	for y in [5, 24]:
		for x in 30:
			img.set_pixel(x, y, iron)
			img.set_pixel(x, y + 1, iron.darkened(0.3))
	var brass := Color(0.95, 0.78, 0.3)
	for y in range(10, 20):
		for x in range(11, 19):
			img.set_pixel(x, y, brass)
	for p in [Vector2i(14, 12), Vector2i(15, 12), Vector2i(14, 13), Vector2i(15, 13), Vector2i(14, 14), Vector2i(15, 14), Vector2i(14, 15), Vector2i(15, 15), Vector2i(14, 16), Vector2i(15, 16), Vector2i(13, 13), Vector2i(16, 13)]:
		img.set_pixel(p.x, p.y, Color(0.08, 0.05, 0.03))
	return ImageTexture.create_from_image(img)


static func _crack_texture() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var crack := Color(0.05, 0.04, 0.04, 0.95)
	var lip := Color(0.75, 0.68, 0.6, 0.85)
	var paths := [[Vector2i(16, 2), Vector2i(13, 9), Vector2i(17, 15), Vector2i(12, 22), Vector2i(15, 30)],
		[Vector2i(17, 15), Vector2i(25, 12), Vector2i(30, 16)], [Vector2i(13, 9), Vector2i(5, 7), Vector2i(1, 11)],
		[Vector2i(12, 22), Vector2i(4, 25)]]
	for path in paths:
		for i in range(path.size() - 1):
			var a: Vector2i = path[i]
			var b: Vector2i = path[i + 1]
			var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
			for k in steps + 1:
				var t: float = float(k) / float(maxi(steps, 1))
				var x := int(round(lerp(float(a.x), float(b.x), t)))
				var y := int(round(lerp(float(a.y), float(b.y), t)))
				img.set_pixel(x, y, crack)
				if x + 1 < 32:
					img.set_pixel(x + 1, y, crack)
				if y > 0:
					img.set_pixel(x, y - 1, lip)
	return ImageTexture.create_from_image(img)


## Lever-style interactable: requires interact(), standing adjacent to the wall tile.
class LockTrigger extends Area2D:
	var lock_id: String = ""
	var resource: String = ""
	var layer: DungeonMechanics = null

	func interact(_player: Node2D) -> void:
		if layer and is_instance_valid(layer):
			layer.try_open.call_deferred(lock_id)  # interact runs inside a physics query flush; open after it


## ---- round 2 (struktured 2026-10-07 ruling: required Zelda-style puzzles) ----
## Chars: X push block, J block target (plate/pylon), O block gate (wall until its floor's
## block has touched its target, permanent once triggered -- geometry keeps the push one-way).
## Y timed plate (player, repeatable), W timed gate (wall except while the plate's timer runs).
## R mirror lever (toggle, persisted) swapping which of two wall-sets on its floor is open.
## 'j' slide ice (decorative 'i' never slides) -- ice_slide_landing models the slide-until-blocked rule.

const BLOCK_CHAR := "X"
const BLOCK_TARGET_CHAR := "J"
const BLOCK_GATE_CHAR := "O"
const TIMED_PLATE_CHAR := "Y"
const TIMED_GATE_CHAR := "W"
const MIRROR_LEVER_CHAR := "R"
const ICE_CHAR := "i"  ## decorative-only (TileGenerator.ICE); never slides -- see SLIDE_ICE_CHAR
const SLIDE_ICE_CHAR := "j"  ## the only char the Zelda-style slide rule applies to
const TIMED_PLATE_SECONDS := 6.0

var _block_pushed: Dictionary = {}   ## block_id -> true, permanent once the block has touched its target
var _mirror_state: Dictionary = {}   ## lever_id -> bool, persisted toggle
var _timed_open_until: Dictionary = {}  ## floor_num -> engine msec the timed gate(s) on that floor stay open; never persisted
var _timed_freed: Dictionary = {}  ## floor_num -> true once its timed gate was opened from the far side; never persisted
var _timed_tiles_open: Dictionary = {}  ## floor_num -> true while the plate has its gate tiles down to floor and they still have to go back up
var _far_side_checked := Vector3i(-1, -1, -1)  ## (x, y, floor) last asked, so the flood runs once per step
var _timed_gate_beat := Vector2i(-1, 0)  ## (floor, whole seconds left last sounded): the timed gate's audible clock


static func scan_blocks(floor_layouts: Dictionary) -> Array:
	return _scan(floor_layouts, {BLOCK_CHAR: "block"}, "bk")


static func scan_block_targets(floor_layouts: Dictionary) -> Array:
	return _scan(floor_layouts, {BLOCK_TARGET_CHAR: "target"}, "bt")


static func scan_block_gates(floor_layouts: Dictionary) -> Array:
	return _scan(floor_layouts, {BLOCK_GATE_CHAR: "gate"}, "bg")


## One puzzle per floor that carries a block+target pair (round 2's level design never pairs
## two on one floor) -- {id, floor, block_cell, target_cell, from_cell, dir, gate_cells}.
static func block_puzzles(floor_layouts: Dictionary) -> Array:
	var out: Array = []
	var blocks := scan_blocks(floor_layouts)
	var targets := scan_block_targets(floor_layouts)
	var gates := scan_block_gates(floor_layouts)
	for bk in blocks:
		var f: int = int(bk["floor"])
		var bcell: Vector2i = bk["cell"]
		var tcell := Vector2i(-1, -1)
		for tg in targets:
			if int(tg["floor"]) == f:
				tcell = tg["cell"]
				break
		if tcell == Vector2i(-1, -1):
			continue
		var dir := Vector2i(sign(tcell.x - bcell.x), sign(tcell.y - bcell.y))
		var gate_cells: Array = []
		for gt in gates:
			if int(gt["floor"]) == f:
				gate_cells.append(gt["cell"])
		out.append({
			"id": "bp%d" % out.size(), "floor": f, "block_cell": bcell, "target_cell": tcell,
			"from_cell": bcell - dir, "dir": dir, "gate_cells": gate_cells,
		})
	return out


static func scan_timed_plates(floor_layouts: Dictionary) -> Array:
	return _scan(floor_layouts, {TIMED_PLATE_CHAR: "timer"}, "tp")


static func scan_timed_gates(floor_layouts: Dictionary) -> Array:
	return _scan(floor_layouts, {TIMED_GATE_CHAR: "timer"}, "tg")


static func scan_mirror_levers(floor_layouts: Dictionary) -> Array:
	return _scan(floor_layouts, {MIRROR_LEVER_CHAR: "mirror"}, "mr")


## One puzzle per floor that carries a timed plate -- {id, floor, plate_cell, gate_cells}, same
## shape as block_puzzles. Round 2's level design never pairs two timed plates on one floor.
static func timed_puzzles(floor_layouts: Dictionary) -> Array:
	var out: Array = []
	var plates := scan_timed_plates(floor_layouts)
	var gates := scan_timed_gates(floor_layouts)
	for tp in plates:
		var f: int = int(tp["floor"])
		var gate_cells: Array = []
		for tg in gates:
			if int(tg["floor"]) == f:
				gate_cells.append(tg["cell"])
		out.append({"id": "tp%d" % out.size(), "floor": f, "plate_cell": tp["cell"], "gate_cells": gate_cells})
	return out


## True when only timed gates stand between `cell` and every plate on its floor: the plate that opens them is out of reach.
static func behind_timed_gate(floor_layouts: Dictionary, floor_num: int, cell: Vector2i) -> bool:
	var start := _char_at(floor_layouts, floor_num, cell)
	if start == TIMED_GATE_CHAR:
		return true
	if start == "" or start == "M" or start == "l":
		return false
	var met_a_gate := false
	var seen := {cell: true}
	var stack: Array[Vector2i] = [cell]
	while not stack.is_empty():
		var cur: Vector2i = stack.pop_back()
		if _char_at(floor_layouts, floor_num, cur) == TIMED_PLATE_CHAR:
			return false
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = cur + d
			var ch := _char_at(floor_layouts, floor_num, n)
			if ch == TIMED_GATE_CHAR:
				met_a_gate = true
			elif ch != "" and ch != "M" and ch != "l" and not seen.has(n):
				seen[n] = true
				stack.append(n)
	return met_a_gate


## Pure BFS-shortest-path distance (tile count, 4-dir) between two cells on one floor treating
## every non-wall char as open -- used to prove a timed gate's far side is reachable in budget.
static func shortest_distance(floor_layouts: Dictionary, floor_num: int, from_cell: Vector2i, to_cell: Vector2i) -> int:
	var seen := {from_cell: true}
	var queue: Array = [from_cell]
	var dist := {from_cell: 0}
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == to_cell:
			return int(dist[cur])
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = cur + d
			var ch := _char_at(floor_layouts, floor_num, n)
			if ch == "" or ch == "M" or ch == "l":
				continue
			if not seen.has(n):
				seen[n] = true
				dist[n] = int(dist[cur]) + 1
				queue.append(n)
	return -1


## Slides from `enter_cell` (already known to be ice or lava) through contiguous ice/lava cells in
## `dir` until landing on solid ground, a wall, or the map edge -- classic "can't stop on ice" rule.
## Lava is a pass-through ONLY while already sliding; walking onto it directly is never offered.
static func ice_slide_landing(floor_layouts: Dictionary, floor_num: int, enter_cell: Vector2i, dir: Vector2i) -> Vector2i:
	var cur := enter_cell
	for _i in range(64):
		var ch := _char_at(floor_layouts, floor_num, cur)
		if ch != SLIDE_ICE_CHAR and ch != "l":
			return cur
		var nxt := cur + dir
		var nch := _char_at(floor_layouts, floor_num, nxt)
		if nch == "" or nch == "M":
			return cur
		cur = nxt
	return cur


static func _char_at(floor_layouts: Dictionary, floor_num: int, cell: Vector2i) -> String:
	var rows: Array = floor_layouts.get(floor_num, [])
	if cell.y < 0 or cell.y >= rows.size():
		return ""
	var row: String = rows[cell.y]
	if cell.x < 0 or cell.x >= row.length():
		return ""
	return row[cell.x]


## ---- round 2 instance / scene wiring ----

func _load_round2_state() -> void:
	_block_pushed.clear()
	_mirror_state.clear()
	var gs := get_node_or_null("/root/GameState")
	if gs == null or _cave == null:
		return
	var key: String = str(_cave.cave_id) + "_mechanics2"
	var saved: Dictionary = gs.game_constants.get(key, {})
	for k in (saved.get("blocks", []) as Array):
		_block_pushed[str(k)] = true
	for k in (saved.get("mirrors", {}) as Dictionary):
		_mirror_state[str(k)] = bool(saved["mirrors"][k])


func _save_round2_state() -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs == null or _cave == null:
		return
	var key: String = str(_cave.cave_id) + "_mechanics2"
	gs.game_constants[key] = {"blocks": _block_pushed.keys(), "mirrors": _mirror_state.duplicate()}


## Clears and respawns every round-2 node for floor_num -- called from rebuild_floor.
func rebuild_floor_round2(floor_num: int) -> void:
	if _cave == null or _container == null:
		return
	_apply_block_gate_tiles(floor_num)
	_apply_mirror_tiles(floor_num)
	_spawn_blocks(floor_num)
	_spawn_timed_plates_and_gates(floor_num)
	_spawn_mirror_lever(floor_num)


var _ice_sliding: bool = false
var _ice_tween: Tween = null
var _ice_floor: int = -1

## Classic "can't stop on ice" rule, polled rather than physics-driven (SLIDE_ICE_CHAR tiles can
## sit over a lava pass-through, which a CharacterBody2D would otherwise collide with). While
## standing on a slide-ice cell with a direction held, the player is teleported to the landing
## cell computed by DungeonMechanics.ice_slide_landing instead of moving normally.
## Which cue the timed gate's clock owes when its whole seconds left go from `last` to `now`: a tick per second lost, a slam at zero.
static func timed_gate_cue(last: int, now: int) -> String:
	if last > 0 and now == 0:
		return "timed_gate_shut"
	return "timed_gate_tick" if now > 0 and now < last else ""


## The timed gate heard: its bar is 28 px over a gate that is off-screen for most of the run to it.
func _sound_timed_gate() -> void:
	if _cave == null or not is_instance_valid(_cave):
		return
	var floor_num := int(_cave.current_floor)
	var left_ms: int = int(_timed_open_until.get(floor_num, 0)) - int(Time.get_ticks_msec())
	var now: int = int(ceil(left_ms / 1000.0)) if left_ms > 0 else 0
	var cue := timed_gate_cue(_timed_gate_beat.y, now) if _timed_gate_beat.x == floor_num else ""
	_timed_gate_beat = Vector2i(floor_num, now)
	var sm := get_node_or_null("/root/SoundManager")
	if cue != "" and sm:
		sm.play_ui(cue)


func _process(_delta: float) -> void:
	_sound_timed_gate()
	if _cave == null or not is_instance_valid(_cave) or _ice_sliding:
		return
	var player: Node2D = _cave.player
	if player == null or not is_instance_valid(player):
		return
	var tile: int = int(_cave.TILE_SIZE)
	var cell := Vector2i(int(player.position.x) / tile, int(player.position.y) / tile)
	_free_gate_from_behind(int(_cave.current_floor), cell)
	_shut_timed_gate(int(_cave.current_floor), player.position)
	if _char_at(_cave.floor_layouts, int(_cave.current_floor), cell) != SLIDE_ICE_CHAR:
		return
	var axis := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if axis == Vector2.ZERO:
		return
	var dir := Vector2i.ZERO
	if absf(axis.x) > absf(axis.y):
		dir = Vector2i(1, 0) if axis.x > 0.0 else Vector2i(-1, 0)
	else:
		dir = Vector2i(0, 1) if axis.y > 0.0 else Vector2i(0, -1)
	var landing := ice_slide_landing(_cave.floor_layouts, int(_cave.current_floor), cell, dir)
	if landing == cell:
		return
	_ice_sliding = true
	if player.has_method("set_can_move"):
		player.set_can_move(false)
	var dest := Vector2(landing.x * tile + tile / 2, landing.y * tile + tile / 2)
	var sm := get_node_or_null("/root/SoundManager")
	if sm:
		sm.play_ui("portal_enter")
	var tween := create_tween()
	_ice_tween = tween
	_ice_floor = int(_cave.current_floor)
	var dist: float = absf(landing.x - cell.x) + absf(landing.y - cell.y)
	tween.tween_property(player, "position", dest, clampf(dist * 0.08, 0.1, 0.6))
	tween.finished.connect(func():
		_ice_sliding = false
		_ice_tween = null
		if player and is_instance_valid(player) and player.has_method("set_can_move"):
			player.set_can_move(true)
	)


## Fire floor 4's stair down lands behind the gate (struktured 2026-12-24); only position is asked, so a reload is let out too.
func _free_gate_from_behind(floor_num: int, cell: Vector2i) -> void:
	if bool(_timed_freed.get(floor_num, false)) or int(Time.get_ticks_msec()) < int(_timed_open_until.get(floor_num, 0)):
		return
	var asked := Vector3i(cell.x, cell.y, floor_num)
	if asked == _far_side_checked:
		return
	_far_side_checked = asked
	if not behind_timed_gate(_cave.floor_layouts, floor_num, cell):
		return
	_timed_freed[floor_num] = true
	var sm := get_node_or_null("/root/SoundManager")
	if sm:
		sm.play_ui("passage_grind")
	Toast.show(_cave, "The gate opens from this side.")
	rebuild_floor(floor_num)


## The clock ran out: the gate is a wall again. It waits while any part of the player's feet is in it, and one opened from behind stays open.
func _shut_timed_gate(floor_num: int, player_pos: Vector2) -> void:
	if not bool(_timed_tiles_open.get(floor_num, false)) or int(Time.get_ticks_msec()) < int(_timed_open_until.get(floor_num, 0)):
		return
	var cells: Array[Vector2i] = []
	for tg in scan_timed_gates(_cave.floor_layouts):
		if int(tg["floor"]) == floor_num:
			cells.append(tg["cell"])
	for c in cells:
		if feet_touch_cell(player_pos, c, int(_cave.TILE_SIZE)):
			return
	_timed_tiles_open.erase(floor_num)
	for c in cells:
		_cave.tile_map.set_cell(c, 0, _cave._get_atlas_coords_at(_cave._char_to_tile_type(TIMED_GATE_CHAR), c))


## True while the player's collision circle, plus a pixel, reaches into `cell`.
static func feet_touch_cell(player_pos: Vector2, cell: Vector2i, tile: int) -> bool:
	var feet: Vector2 = player_pos + InteractGeometry.PLAYER_COLLISION_OFFSET
	var reach: float = InteractGeometry.PLAYER_COLLISION_RADIUS + 1.0
	return Rect2(feet - Vector2(reach, reach), Vector2(reach, reach) * 2.0).intersects(Rect2(Vector2(cell * tile), Vector2(tile, tile)))


func _apply_block_gate_tiles(floor_num: int) -> void:
	var floor_atlas: Vector2i = _cave._get_atlas_coords(TileGeneratorScript.TileType.CAVE_FLOOR)
	for bp in block_puzzles(_cave.floor_layouts):
		if int(bp["floor"]) != floor_num or not bool(_block_pushed.get(str(bp["id"]), false)):
			continue
		for gc in (bp["gate_cells"] as Array):
			_cave.tile_map.set_cell(gc, 0, floor_atlas)


func _apply_mirror_tiles(floor_num: int) -> void:
	var floor_atlas: Vector2i = _cave._get_atlas_coords(TileGeneratorScript.TileType.CAVE_FLOOR)
	var wall_atlas: Vector2i = _cave._get_atlas_coords(TileGeneratorScript.TileType.CAVE_WALL)
	var effects: Dictionary = _cave.mirror_effects
	for mr in scan_mirror_levers(_cave.floor_layouts):
		if int(mr["floor"]) != floor_num:
			continue
		var mid: String = str(mr["id"])
		var eff: Dictionary = effects.get(mid, {})
		var active: bool = bool(_mirror_state.get(mid, false))
		var open_set: Array = (eff.get("b", []) if active else eff.get("a", [])) as Array
		var closed_set: Array = (eff.get("a", []) if active else eff.get("b", [])) as Array
		for pair in open_set:
			_cave.tile_map.set_cell(Vector2i(int(pair[0]), int(pair[1])), 0, floor_atlas)
		for pair in closed_set:
			_cave.tile_map.set_cell(Vector2i(int(pair[0]), int(pair[1])), 0, wall_atlas)


func _spawn_blocks(floor_num: int) -> void:
	for bp in block_puzzles(_cave.floor_layouts):
		if int(bp["floor"]) != floor_num:
			continue
		var bid: String = str(bp["id"])
		var cell: Vector2i = bp["target_cell"] if bool(_block_pushed.get(bid, false)) else bp["block_cell"]
		var block := PushBlock.new()
		block.block_id = bid
		block.layer = self
		block.cell = cell
		block.target_cell = bp["target_cell"]
		block.name = "Block_%s" % bid
		block.position = Vector2(cell.x * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2, cell.y * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2)
		_container.add_child(block)
		block.build()
		var solved: bool = bool(_block_pushed.get(bid, false))
		var tc: Vector2i = bp["target_cell"]
		_container.add_child(_create_block_target_marker(_cell_centre(tc), solved))
		if not solved:
			for gc in (bp["gate_cells"] as Array):
				_container.add_child(_create_block_gate_marker(_cell_centre(gc)))


## The push puzzle drew only a plain brown square: no target, and its gate was an ordinary wall.
func _cell_centre(c: Vector2i) -> Vector2:
	var tile: int = int(_cave.TILE_SIZE)
	return Vector2(c.x * tile + tile / 2, c.y * tile + tile / 2)


## A pylon socket: a dark ring with a contact that glows once the block is seated on it.
func _create_block_target_marker(pos: Vector2, lit: bool) -> Node2D:
	var marker := Node2D.new()
	marker.name = "BlockTarget"
	marker.set_meta(&"dm_role", "block_target")
	marker.position = pos
	var spr := Sprite2D.new()
	spr.texture = _socket_texture(lit)
	marker.add_child(spr)
	if not lit:
		marker.ready.connect(func():
			var t := marker.create_tween()
			t.set_loops()
			t.tween_property(spr, "modulate:a", 0.55, 0.7)
			t.tween_property(spr, "modulate:a", 1.0, 0.7))
	return marker


static func _socket_texture(lit: bool) -> ImageTexture:
	var img := Image.create(28, 28, false, Image.FORMAT_RGBA8)
	var c := Vector2(13.5, 13.5)
	var glow := Color(1.0, 0.85, 0.3) if lit else Color(0.45, 0.75, 1.0)
	for y in 28:
		for x in 28:
			var d := Vector2(x, y).distance_to(c)
			if d <= 13.0 and d > 10.0:
				img.set_pixel(x, y, Color(0.12, 0.12, 0.16, 0.95))
			elif d <= 10.0 and d > 8.5:
				img.set_pixel(x, y, glow.darkened(0.35))
			elif d <= 4.0:
				img.set_pixel(x, y, glow)
	return ImageTexture.create_from_image(img)


## The gate a seated block opens: crackling bars across the wall cell, gone once it opens.
func _create_block_gate_marker(pos: Vector2) -> Node2D:
	var marker := Node2D.new()
	marker.name = "BlockGate"
	marker.set_meta(&"dm_role", "block_gate")
	marker.position = pos
	var spr := Sprite2D.new()
	spr.texture = barrier_look()
	marker.add_child(spr)
	marker.ready.connect(func():
		var t := marker.create_tween()
		t.set_loops()
		t.tween_property(spr, "modulate", Color(1.3, 1.3, 1.6), 0.25)
		t.tween_property(spr, "modulate", Color(1, 1, 1), 0.45))
	return marker


## The drawn barrier when its art is on disk, else the painted one.
static func barrier_look() -> Texture2D:
	var art := drawn_art(BARRIER_ART)
	return art if art != null else _barrier_texture()


static func _barrier_texture() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var bar := Color(0.55, 0.8, 1.0, 0.9)
	var frame := Color(0.3, 0.32, 0.4, 1.0)
	for y in 32:
		for x in [1, 2, 29, 30]:
			img.set_pixel(x, y, frame)
		for bx in [8, 15, 22]:
			img.set_pixel(bx, y, bar)
			img.set_pixel(bx + 1, y, bar.darkened(0.3))
	for x in range(1, 31):
		img.set_pixel(x, 1, frame)
		img.set_pixel(x, 30, frame)
	return ImageTexture.create_from_image(img)


func _spawn_timed_plates_and_gates(floor_num: int) -> void:
	var freed := bool(_timed_freed.get(floor_num, false))
	var now_ok := freed or int(Time.get_ticks_msec()) < int(_timed_open_until.get(floor_num, 0))
	var floor_atlas: Vector2i = _cave._get_atlas_coords(TileGeneratorScript.TileType.CAVE_FLOOR)
	for tg in scan_timed_gates(_cave.floor_layouts):
		if int(tg["floor"]) != floor_num:
			continue
		if now_ok:
			_cave.tile_map.set_cell(tg["cell"], 0, floor_atlas)
			_timed_tiles_open[floor_num] = not freed
		if freed:
			continue
		var ring := TimedGateRing.new()
		ring.layer = self
		ring.cell = tg["cell"]
		ring.name = "TimedGate_%s" % str(tg["cell"])
		ring.position = Vector2(int(tg["cell"].x) * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2, int(tg["cell"].y) * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2)
		_container.add_child(ring)
	for tp in scan_timed_plates(_cave.floor_layouts):
		if int(tp["floor"]) != floor_num:
			continue
		var cell: Vector2i = tp["cell"]
		var pos := Vector2(cell.x * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2, cell.y * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2)
		_container.add_child(_create_timed_plate_marker(pos))
		var area := Area2D.new()
		area.name = "TimedPlate_%d_%d" % [cell.x, cell.y]
		area.position = pos
		InteractGeometry.setup_trigger_collision(area, Vector2(28, 28))
		area.body_entered.connect(_on_timed_plate_entered.bind(floor_num))
		_container.add_child(area)


func _on_timed_plate_entered(body: Node2D, floor_num: int) -> void:
	if not body.has_method("set_can_move"):
		return
	if bool(_timed_freed.get(floor_num, false)):
		return
	var was_open := int(Time.get_ticks_msec()) < int(_timed_open_until.get(floor_num, 0))
	_timed_open_until[floor_num] = int(Time.get_ticks_msec()) + int(TIMED_PLATE_SECONDS * 1000.0)
	var sm := get_node_or_null("/root/SoundManager")
	if sm:
		# A stone plate underfoot is not a wooden door. Second of the four door_open sites to get its own voice.
		sm.play_ui("plate_engage")
	if not was_open and int(_cave.current_floor) == floor_num:
		rebuild_floor.call_deferred(floor_num)  # rebuild adds areas; never inside the plate's physics callback


func _spawn_mirror_lever(floor_num: int) -> void:
	for mr in scan_mirror_levers(_cave.floor_layouts):
		if int(mr["floor"]) != floor_num:
			continue
		var mid: String = str(mr["id"])
		var cell: Vector2i = mr["cell"]
		var pos := Vector2(cell.x * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2, cell.y * int(_cave.TILE_SIZE) + int(_cave.TILE_SIZE) / 2)
		_container.add_child(_create_mirror_marker(pos, bool(_mirror_state.get(mid, false))))
		var trigger := MirrorTrigger.new()
		trigger.mirror_id = mid
		trigger.layer = self
		trigger.position = pos
		InteractGeometry.setup_trigger_collision(trigger, Vector2(28, 28))
		trigger.add_to_group("interactables")
		_container.add_child(trigger)


## Public so MirrorTrigger.interact() can call it.
func toggle_mirror(mirror_id: String) -> void:
	if _cave == null:
		return
	_mirror_state[mirror_id] = not bool(_mirror_state.get(mirror_id, false))
	_save_round2_state()
	var sm := get_node_or_null("/root/SoundManager")
	if sm:
		# Glass and metal on a pivot, not oak on hinges. Third of the four door_open sites to get its own voice.
		sm.play_ui("mirror_turn")
	rebuild_floor(int(_cave.current_floor))


## Public so PushBlock can call it once it lands on its target. Permanent -- opening a
## block gate never re-locks, matching every other lock in this file.
func mark_block_on_target(block_id: String) -> void:
	if bool(_block_pushed.get(block_id, false)):
		return
	_block_pushed[block_id] = true
	_save_round2_state()
	var sm := get_node_or_null("/root/SoundManager")
	if sm:
		# Stone seating into stone, not oak on hinges. Last of the four door_open sites.
		sm.play_ui("block_seat")
	if _cave and is_instance_valid(_cave):
		Toast.show_success(_cave, "The pylon hums to life.")
	rebuild_floor(int(_cave.current_floor))


## True if `cell` is open for `block_id` to move into: inside the floor, not a wall/lava/lock, and
## not occupied by another block.
func _block_dest_open(floor_num: int, cell: Vector2i) -> bool:
	var ch := _char_at(_cave.floor_layouts, floor_num, cell)
	if ch == "" or ch == "M" or ch == "l":
		return false
	for bp in block_puzzles(_cave.floor_layouts):
		if int(bp["floor"]) != floor_num:
			continue
		var occupied: Vector2i = bp["target_cell"] if bool(_block_pushed.get(str(bp["id"]), false)) else bp["block_cell"]
		if occupied == cell:
			return false
	return true


## Procedural stone block -- no letters.
## A stone plate with a flame glyph: step on it and the fire gate opens for TIMED_PLATE_SECONDS.
func _create_timed_plate_marker(pos: Vector2) -> Node2D:
	var marker := Node2D.new()
	marker.position = pos
	marker.set_meta(&"dm_role", "timed_plate")
	var spr := Sprite2D.new()
	var plate_art := drawn_art(TIMED_PLATE_ART)
	spr.texture = plate_art if plate_art != null else _timed_plate_texture()
	marker.add_child(spr)
	return marker


static func _timed_plate_texture() -> ImageTexture:
	var img := Image.create(26, 26, false, Image.FORMAT_RGBA8)
	var stone := Color(0.46, 0.40, 0.36)
	img.fill(stone)
	for i in 26:
		for k in 2:
			img.set_pixel(i, k, stone.lightened(0.3))
			img.set_pixel(k, i, stone.lightened(0.2))
			img.set_pixel(i, 25 - k, stone.darkened(0.45))
			img.set_pixel(25 - k, i, stone.darkened(0.35))
	var flame := Color(1.0, 0.55, 0.15)
	var core := Color(1.0, 0.88, 0.4)
	for y in range(6, 21):
		var half: int = int(round(5.0 * sin(PI * float(y - 6) / 15.0)))
		for x in range(13 - half, 13 + half + 1):
			img.set_pixel(x, y, core if absi(x - 13) < half - 2 and y > 11 else flame)
	return ImageTexture.create_from_image(img)


## A framed mirror on a pedestal: bright when it is turned (the hidden route open), dull when not.
func _create_mirror_marker(pos: Vector2, active: bool) -> Node2D:
	var marker := Node2D.new()
	marker.position = pos
	marker.set_meta(&"dm_role", "mirror")
	var spr := Sprite2D.new()
	spr.texture = _mirror_texture(active)
	spr.position = Vector2(0, -6)
	marker.add_child(spr)
	if not active:
		marker.ready.connect(func():
			var t := marker.create_tween()
			t.set_loops()
			t.tween_property(spr, "modulate:a", 0.65, 0.8)
			t.tween_property(spr, "modulate:a", 1.0, 0.8))
	return marker


static func _mirror_texture(active: bool) -> ImageTexture:
	var img := Image.create(24, 32, false, Image.FORMAT_RGBA8)
	var frame := Color(0.62, 0.5, 0.78)
	var glass := Color(0.85, 0.8, 1.0) if active else Color(0.32, 0.28, 0.42)
	var c := Vector2(11.5, 11.5)
	for y in 24:
		for x in 24:
			var d := Vector2((x - c.x) / 10.5, (y - c.y) / 11.5).length()
			if d <= 1.0:
				img.set_pixel(x, y, glass if d < 0.78 else frame)
	for x in range(5, 7):
		for y in range(4, 9):
			img.set_pixel(x + (y - 4), y, Color(1, 1, 1, 0.8 if active else 0.35))
	for y in range(23, 32):
		for x in range(9, 15):
			img.set_pixel(x, y, frame.darkened(0.35))
	for x in range(5, 19):
		img.set_pixel(x, 31, frame.darkened(0.5))
	return ImageTexture.create_from_image(img)


## Lever-style interactable for the mirror toggle.
class MirrorTrigger extends Area2D:
	var mirror_id: String = ""
	var layer: DungeonMechanics = null

	func interact(_player: Node2D) -> void:
		if layer and is_instance_valid(layer):
			layer.toggle_mirror.call_deferred(mirror_id)  # same flush as LockTrigger


## Countdown ring over a timed gate -- pure visual, no letters; ticks down while the window is open.
class TimedGateRing extends Node2D:
	var layer: DungeonMechanics = null
	var cell: Vector2i = Vector2i.ZERO
	var _arc: ColorRect = null
	var _barrier: Sprite2D = null

	func _ready() -> void:
		set_meta(&"dm_role", "timed_gate")
		# Closed, the gate read as plain wall; it now burns as a barrier until the plate opens it.
		_barrier = Sprite2D.new()
		_barrier.texture = DungeonMechanics.barrier_look()
		_barrier.modulate = Color(1.6, 0.7, 0.3)
		add_child(_barrier)
		var track := ColorRect.new()
		track.size = Vector2(28, 4)
		track.position = Vector2(-14, -22)
		track.color = Color(0.1, 0.06, 0.04, 0.8)
		add_child(track)
		_arc = ColorRect.new()
		_arc.size = Vector2(28, 4)
		_arc.position = Vector2(-14, -22)
		_arc.color = Color(1.0, 0.75, 0.3, 0.95)
		add_child(_arc)

	func _process(_delta: float) -> void:
		if layer == null or not is_instance_valid(layer):
			return
		var until: int = int(layer._timed_open_until.get(int(layer._cave.current_floor), 0))
		var remaining: float = max(0.0, float(until - Time.get_ticks_msec()) / 1000.0)
		var open := remaining > 0.0
		_barrier.visible = not open
		for c in get_children():
			if c is ColorRect:
				c.visible = open
		if open:
			_arc.size.x = 28.0 * remaining / TIMED_PLATE_SECONDS


## A carved stone block: lit top-left bevel, shadowed bottom-right, an amber rune that says "this moves".
static func _block_texture() -> ImageTexture:
	var img := Image.create(28, 28, false, Image.FORMAT_RGBA8)
	var face := Color(0.52, 0.48, 0.42)
	img.fill(face)
	for i in 28:
		for k in 3:
			img.set_pixel(i, k, face.lightened(0.35))
			img.set_pixel(k, i, face.lightened(0.25))
			img.set_pixel(i, 27 - k, face.darkened(0.45))
			img.set_pixel(27 - k, i, face.darkened(0.35))
	var rune := Color(1.0, 0.72, 0.2)
	for p in [Vector2i(15, 7), Vector2i(14, 8), Vector2i(13, 9), Vector2i(12, 10), Vector2i(11, 11), Vector2i(12, 12), Vector2i(13, 12),
			Vector2i(14, 12), Vector2i(15, 12), Vector2i(16, 13), Vector2i(15, 14), Vector2i(14, 15), Vector2i(13, 16), Vector2i(12, 17)]:
		img.set_pixel(p.x, p.y, rune)
		img.set_pixel(p.x + 1, p.y, rune.darkened(0.25))
	return ImageTexture.create_from_image(img)


## Pushable block: walking into it from the correct side shoves it one tile toward its
## target plate/pylon; once it touches the target the linked gate opens permanently.
class PushBlock extends StaticBody2D:
	var block_id: String = ""
	var layer: DungeonMechanics = null
	var cell: Vector2i = Vector2i.ZERO
	var target_cell: Vector2i = Vector2i.ZERO
	var _pushing: bool = false

	func build() -> void:
		collision_layer = 1
		collision_mask = 0
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(28, 28)
		shape.shape = rect
		add_child(shape)
		var body := Sprite2D.new()
		body.name = "Body"
		body.texture = DungeonMechanics._block_texture()
		add_child(body)
		var detector := Area2D.new()
		detector.collision_layer = InteractGeometry.LAYER_INTERACTABLE
		detector.collision_mask = InteractGeometry.MASK_PLAYER
		var dshape := CollisionShape2D.new()
		var drect := RectangleShape2D.new()
		drect.size = Vector2(36, 36)
		dshape.shape = drect
		detector.add_child(dshape)
		detector.body_entered.connect(_on_body_entered)
		add_child(detector)

	func _on_body_entered(body: Node2D) -> void:
		if _pushing or cell == target_cell or not body.has_method("set_can_move"):
			return
		if layer == null or not is_instance_valid(layer):
			return
		var delta: Vector2 = body.global_position - global_position
		var push_dir: Vector2i
		if abs(delta.x) > abs(delta.y):
			push_dir = Vector2i(1, 0) if delta.x < 0 else Vector2i(-1, 0)
		else:
			push_dir = Vector2i(0, 1) if delta.y < 0 else Vector2i(0, -1)
		var dest: Vector2i = cell + push_dir
		if not layer._block_dest_open(int(layer._cave.current_floor), dest):
			return
		_pushing = true
		cell = dest
		var tile: int = int(layer._cave.TILE_SIZE)
		var tween := create_tween()
		tween.tween_property(self, "position", Vector2(dest.x * tile + tile / 2, dest.y * tile + tile / 2), 0.15)
		tween.finished.connect(func():
			_pushing = false
			if cell == target_cell:
				layer.mark_block_on_target(block_id)
		)
