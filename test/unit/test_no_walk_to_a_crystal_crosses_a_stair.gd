extends GutTest

const SoundState := preload("res://test/unit/helpers/sound_state.gd")

## 🐛 Playtest (.942, cowir-player): the Infernal Grotto's floor-1 crystal path ran past the exit. You arrive at the bottom,
## the crystal stood by the far stair, and the straight walk west to it crossed the exit, which fires on touch.
## The older guard passed because ONE shortest walk (a row higher) missed it; this asks that NO shortest walk touches one.
## Walkability and touch are measured with physics on the built floor, not with the resolver's layout model.

const DIR := "res://src/maps/dungeons"
const HARMLESS := ["Signpost", "ReadableProp", "TreasureChest", "SavePoint"]

var _vp: SubViewport = null
var _step := 32.0


func _subjects() -> Array:
	var out: Array = [DIR + "/WhisperingCave.gd"]
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".gd") and FileAccess.get_file_as_string(DIR + "/" + f).begins_with("extends DragonCave"):
			out.append(DIR + "/" + f)
	out.sort()
	return out


func _build(path: String, floor_n: int) -> Node2D:
	_vp = SubViewport.new()
	_vp.size = Vector2i(64, 64)
	_vp.world_2d = World2D.new()
	add_child_autofree(_vp)
	var d = load(path).new()
	d.current_floor = floor_n
	_vp.add_child(d)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_step = float(d.TILE_SIZE)
	return d


func _teardown(d: Node2D) -> void:
	d.queue_free()
	await get_tree().process_frame
	_vp.queue_free()
	await get_tree().process_frame


func _feet(cell: Vector2i) -> Transform2D:
	return Transform2D(0.0, (Vector2(cell) + Vector2(0.5, 0.5)) * _step + InteractGeometry.PLAYER_COLLISION_OFFSET)


func _query(cell: Vector2i, areas: bool) -> Array:
	var sh := CircleShape2D.new()
	sh.radius = InteractGeometry.PLAYER_COLLISION_RADIUS
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = sh
	q.transform = _feet(cell)
	q.collide_with_areas = areas
	q.collide_with_bodies = not areas
	q.collision_mask = InteractGeometry.LAYER_INTERACTABLE if areas else 1
	var out: Array = []
	for hit in _vp.world_2d.direct_space_state.intersect_shape(q, 32):
		var c = hit.get("collider")
		if c != null and is_instance_valid(c):
			out.append(c)
	return out


func _base(n: Node) -> String:
	return "Area2D" if n.get_script() == null else str(n.get_script().resource_path).get_file().get_basename()


## Whatever standing in this cell fires that moves the player or starts a fight.
func _fires(cell: Vector2i) -> Array:
	var out: Array = []
	for a in _query(cell, true):
		var b := _base(a)
		if b in HARMLESS:
			continue
		var nm := str(a.name)
		var auto: bool = b == "AreaTransition" and "require_interaction" in a and not bool(a.get("require_interaction"))
		if auto or nm.begins_with("Stairs") or nm.begins_with("Exit") or b == "BossTrigger":
			out.append(a)
	return out


func _steps(from: Vector2i, bounds: Rect2i) -> Dictionary:
	var d: Dictionary = {from: 0}
	var q: Array[Vector2i] = [from]
	var i := 0
	while i < q.size():
		var c: Vector2i = q[i]
		i += 1
		for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var m: Vector2i = c + n
			if d.has(m) or not bounds.has_point(m) or not _query(m, false).is_empty():
				continue
			d[m] = int(d[c]) + 1
			q.append(m)
	return d


func _crystals(d: Node) -> Array:
	var out: Array = []
	for n in d.find_children("*", "", true, false):
		if n is SavePoint:
			out.append(n)
	return out


## Every touch trigger on some shortest walk from each landing spot to `goal`; {"walks", "unreachable", "bad"}.
func _judge(d: Node2D, floor_n: int, goal: Vector2i) -> Dictionary:
	var res := {"walks": 0, "unreachable": 0, "bad": []}
	var bounds: Rect2i = d.tile_map.get_used_rect()
	for k in (["default"] if floor_n == 1 else ["stairs_down", "stairs_up"]):
		if not d.spawn_points.has(k):
			continue
		var from := Vector2i((d.spawn_points[k] as Vector2) / _step)
		var landed_in: Array = _fires(from)
		var ds := _steps(from, bounds)
		if not ds.has(goal):
			res["unreachable"] += 1
			continue
		res["walks"] += 1
		var dg := _steps(goal, bounds)
		for c in ds:
			if not dg.has(c) or int(ds[c]) + int(dg[c]) != int(ds[goal]):
				continue
			for t in _fires(c):
				if not landed_in.has(t):
					res["bad"].append("from %s %s, cell %s is inside %s '%s'" % [k, from, c, _base(t), t.name])
	return res


func test_no_shortest_walk_to_a_crystal_steps_on_a_stair() -> void:
	var bad: Array = []
	var walks := 0
	var crystals := 0
	var unreachable := 0
	for path in _subjects():
		var probe = await _build(path, 1)
		var floors: int = int(probe.total_floors)
		await _teardown(probe)
		for fl in range(1, floors + 1):
			var d = await _build(path, fl)
			for sp in _crystals(d):
				crystals += 1
				var r := _judge(d, fl, Vector2i((sp as Node2D).position / _step))
				walks += int(r["walks"])
				unreachable += int(r["unreachable"])
				for b in r["bad"]:
					bad.append("%s floor %d crystal: %s" % [path.get_file().get_basename(), fl, b])
			await _teardown(d)
	gut.p("  %d crystals, %d walks judged, %d landings with no walk to the crystal" % [crystals, walks, unreachable])
	assert_gt(crystals, 20, "CONTROL: only %d crystals found; the sweep would clear vacuously" % crystals)
	assert_gt(walks, crystals, "CONTROL: only %d walks judged for %d crystals" % [walks, crystals])
	bad.sort()
	assert_eq(bad, [], "a shortest walk to a save crystal steps on a stair or exit that fires on touch: %s" % "; ".join(bad))


## A crystal beside a chest makes two prompts fight for one press (five entry floors, measured offline).
func test_no_crystal_stands_beside_a_chest() -> void:
	var bad: Array = []
	var pairs := 0
	for path in _subjects():
		var probe = await _build(path, 1)
		var floors: int = int(probe.total_floors)
		await _teardown(probe)
		for fl in range(1, floors + 1):
			var d = await _build(path, fl)
			var chests: Array = []
			for n in d.find_children("*", "", true, false):
				if n is TreasureChest:
					chests.append(n)
			for sp in _crystals(d):
				for c in chests:
					pairs += 1
					var gap: Vector2 = ((c as Node2D).global_position - (sp as Node2D).global_position).abs() / _step
					if maxf(gap.x, gap.y) < 1.5:
						bad.append("%s floor %d: crystal at %s, chest '%s' at %s" % [path.get_file().get_basename(), fl, Vector2i((sp as Node2D).position / _step), c.name, Vector2i((c as Node2D).position / _step)])
			await _teardown(d)
	assert_gt(pairs, 10, "CONTROL: only %d crystal/chest pairs measured" % pairs)
	bad.sort()
	assert_eq(bad, [], "a save crystal stands beside a chest: %s" % "; ".join(bad))


## POSITIVE CONTROL: the crystal where it stood before this fix, by the Grotto's far stair, must be reported.
func test_the_grotto_crystal_by_the_far_stair_is_reported() -> void:
	var d = await _build(DIR + "/FireDragonCave.gd", 1)
	var up := Vector2i((d.spawn_points["stairs_up"] as Vector2) / _step)
	var r := _judge(d, 1, up + Vector2i(-2, 0))
	assert_eq(int(r["walks"]), 1, "CONTROL: the old crystal spot is reachable from where you arrive")
	assert_gt((r["bad"] as Array).size(), 0, "the old floor-1 crystal's walk crosses the exit and must be reported")
	await _teardown(d)


## The rule the resolver uses agrees with the physics measurement on that same old spot.
func test_the_resolver_sees_the_old_walk_cross_the_exit() -> void:
	var d = await _build(DIR + "/FireDragonCave.gd", 1)
	var up := Vector2i((d.spawn_points["stairs_up"] as Vector2) / _step)
	assert_true(d._crystal_walk_crosses(up + Vector2i(-2, 0), 1, d.floor_layouts[1]), "the resolver must reject the old far-stair crystal spot")
	await _teardown(d)


func after_all() -> void:
	SoundState.restore()
