extends GutTest

## #758 moved the player's collider to the feet: a 6 px circle at (0,8) with safe_margin 2, where it was 4 px at the
## origin with safe_margin 4. Every grid-reachability test reads _is_cell_walkable and cannot see that. This one asks
## PHYSICS which cells are solid in real rooms, villages and cave floors, finds every reachable 1-tile passage on both
## axes, and drives the real OverworldPlayer through each with move_and_slide. A horizontal passage is the tight one:
## the offset puts the collider's bottom 2 px from the wall below.

const T := 32.0
const INTERIORS := "res://src/maps/interiors"
const VILLAGES := "res://src/maps/villages"
const CAVE := "res://src/maps/dungeons/WhisperingCave.gd"
const DUNGEONS := "res://src/maps/dungeons"
const MAX_PER_AXIS := 4
const BFS_CAP := 6000
const SPEED := 220.0
const FRAMES := 36
## The collider main shipped before #758, so a jam is judged against it in the same run.
const OLD_RADIUS := 4.0
const OLD_OFFSET := Vector2.ZERO
const OLD_MARGIN := 4.0

var _vp: SubViewport = null


func before_each() -> void:
	for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
		Input.action_release(a)
	_vp = SubViewport.new()
	_vp.world_2d = World2D.new()
	_vp.size = Vector2i(1280, 720)
	add_child(_vp)


func after_each() -> void:
	if is_instance_valid(_vp):
		_vp.free()
	_vp = null
	await get_tree().process_frame


func _scripts(dir: String, suffix: String, skip: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(suffix) and f != skip:
			out.append(dir + "/" + f)
	out.sort()
	return out


func _solid(space: PhysicsDirectSpaceState2D, player: CharacterBody2D, cell: Vector2i) -> bool:
	var q := PhysicsPointQueryParameters2D.new()
	q.position = Vector2(cell) * T + Vector2(T, T) * 0.5
	q.collide_with_bodies = true
	q.collide_with_areas = false
	q.collision_mask = player.collision_mask
	q.exclude = [player.get_rid()]
	return not space.intersect_point(q, 1).is_empty()


## {"h": [cells walked east-west between solid N and S], "v": [...north-south between solid E and W], "reached": n}
func _passages(player: CharacterBody2D) -> Dictionary:
	var space := player.get_world_2d().direct_space_state
	var start := Vector2i(int(floor(player.global_position.x / T)), int(floor(player.global_position.y / T)))
	var open := {}
	var solid := {}
	var queue: Array = [start]
	open[start] = true
	var i := 0
	while i < queue.size() and open.size() < BFS_CAP:
		var c: Vector2i = queue[i]
		i += 1
		for d in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var n: Vector2i = c + d
			if open.has(n) or solid.has(n):
				continue
			if _solid(space, player, n):
				solid[n] = true
			else:
				open[n] = true
				queue.append(n)
	var h: Array = []
	var v: Array = []
	for c in open:
		var ns: bool = solid.has(c + Vector2i.UP) and solid.has(c + Vector2i.DOWN)
		var ew: bool = solid.has(c + Vector2i.LEFT) and solid.has(c + Vector2i.RIGHT)
		if ns and open.has(c + Vector2i.LEFT) and open.has(c + Vector2i.RIGHT):
			h.append(c)
		elif ew and open.has(c + Vector2i.UP) and open.has(c + Vector2i.DOWN):
			v.append(c)
	h.sort()
	v.sort()
	return {"h": h.slice(0, MAX_PER_AXIS), "v": v.slice(0, MAX_PER_AXIS), "reached": open.size()}


## Does the body's own collider, centred in cell `c`, clear every wall by its safe margin? (The body settles off-centre
## in a gap; the shape fitting is the question.) A body that starts overlapping a wall can still be slid along, so moving alone cannot judge fit.
func _fits(player: CharacterBody2D, c: Vector2i) -> bool:
	var cs := player.get_node("Collision") as CollisionShape2D
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = cs.shape
	q.transform = Transform2D(0, Vector2(c) * T + Vector2(T, T) * 0.5)
	q.margin = player.safe_margin
	q.collide_with_bodies = true
	q.collide_with_areas = false
	q.collision_mask = player.collision_mask
	q.exclude = [player.get_rid()]
	return player.get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()


## Stand one cell before `c`, push along `dir`, and return how far past the start the body got.
func _drive(player: CharacterBody2D, c: Vector2i, dir: Vector2) -> float:
	if not _fits(player, c):
		return -1.0
	var from: Vector2 = (Vector2(c) - dir) * T + Vector2(T, T) * 0.5
	player.global_position = from
	player.velocity = Vector2.ZERO
	await get_tree().physics_frame
	for _i in range(FRAMES):
		player.velocity = dir * SPEED
		player.move_and_slide()
		await get_tree().physics_frame
	return (player.global_position - from).dot(dir)


## Re-drive with the pre-#758 collider on the same body; restore #758's afterwards.
func _old_collider_drive(player: CharacterBody2D, c: Vector2i, dir: Vector2) -> float:
	var cs := player.get_node("Collision") as CollisionShape2D
	var circle := cs.shape as CircleShape2D
	var keep := [circle.radius, cs.position, player.safe_margin]
	circle.radius = OLD_RADIUS
	cs.position = OLD_OFFSET
	player.safe_margin = OLD_MARGIN
	var d: float = await _drive(player, c, dir)
	circle.radius = keep[0]
	cs.position = keep[1]
	player.safe_margin = keep[2]
	return d


func _judge(label: String, scene: Node) -> Dictionary:
	var player := scene.get("player") as CharacterBody2D
	assert_not_null(player, "CONTROL: %s has a real player body" % label)
	if player == null:
		return {"walked": 0, "stuck": []}
	player.set_physics_process(false)
	## A walk that crosses a stair or door rebuilds the map under it, so later passages are judged against another floor.
	for a in scene.find_children("*", "Area2D", true, false):
		(a as Area2D).set_deferred("monitoring", false)
	## A puzzle portal polls the player's tile in _process and warps floors with no Area2D, so it pauses too.
	for n in scene.find_children("*", "Node", true, false):
		if n is DungeonPuzzleLayer:
			n.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().physics_frame
	await get_tree().physics_frame
	var p := _passages(player)
	var stuck: Array = []
	var walked := 0
	var both := 0
	var runs: Array = []
	for c in p["h"]:
		runs.append([c, Vector2.RIGHT, "E-W"])
		runs.append([c, Vector2.LEFT, "E-W"])
	for c in p["v"]:
		runs.append([c, Vector2.DOWN, "N-S"])
		runs.append([c, Vector2.UP, "N-S"])
	for run in runs:
		var d: float = await _drive(player, run[0], run[1])
		walked += 1
		if d >= T * 1.5:
			continue
		var old: float = await _old_collider_drive(player, run[0], run[1])
		if old < T * 1.5:
			both += 1
			gut.p("  PRE-EXISTING (old collider jams too): %s %s through %s going %s" % [label, run[2], str(run[0]), str(run[1])])
			continue
		stuck.append("%s: %s through %s going %s %s (the old collider moved %.1f)" % [label, run[2], str(run[0]), str(run[1]), "does not fit" if d < 0.0 else "moved %.1f px" % d, old])
	gut.p("  %-28s reached %4d  h %d  v %d  worse %d  pre-existing %d" % [label, p["reached"], (p["h"] as Array).size(), (p["v"] as Array).size(), stuck.size(), both])
	return {"walked": walked, "stuck": stuck}


func _run(paths: Array, prep: Callable = Callable()) -> Dictionary:
	var walked := 0
	var stuck: Array = []
	var floors: Array = []
	var floors_after: Array = []
	var totals: Array = []
	for path in paths:
		var scene: Node = load(path).new()
		if prep.is_valid():
			prep.call(scene)
		_vp.add_child(scene)
		## Off before the first physics step: Fire cave floor 5 spawns the body in its down stairs, which fire on frame 2.
		for a in scene.find_children("*", "Area2D", true, false):
			(a as Area2D).set_deferred("monitoring", false)
		await get_tree().process_frame
		floors.append(scene.get("current_floor"))
		var r: Dictionary = await _judge(str(path).get_file().get_basename(), scene)
		floors_after.append(scene.get("current_floor"))
		totals.append(scene.get("total_floors"))
		walked += int(r["walked"])
		stuck.append_array(r["stuck"])
		scene.free()
		await get_tree().process_frame
	return {"walked": walked, "stuck": stuck, "floors": floors, "floors_after": floors_after, "totals": totals}


func test_the_tightest_gap_is_still_passable_by_the_real_body() -> void:
	## Synthetic control in this file's own instrument: one horizontal and one vertical 1-tile passage.
	var body := StaticBody2D.new()
	_vp.add_child(body)
	for c in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]:
		var cs := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(T, T)
		cs.shape = rect
		cs.position = Vector2(c) * T + Vector2(T, T) * 0.5
		body.add_child(cs)
	var player := OverworldPlayer.new()
	player.position = Vector2(-T * 1.5, T * 1.5)
	_vp.add_child(player)
	player.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(_solid(player.get_world_2d().direct_space_state, player, Vector2i(1, 0)), "CONTROL: the probe sees a wall cell as solid")
	var d: float = await _drive(player, Vector2i(1, 1), Vector2.RIGHT)
	assert_true(_fits(player, Vector2i(1, 1)), "the real collider fits a 1-tile horizontal passage")
	assert_gt(d, T * 1.5, "the real body walks a 1-tile horizontal passage (moved %.1f px)" % d)
	var old: float = await _old_collider_drive(player, Vector2i(1, 1), Vector2.RIGHT)
	assert_gt(old, T * 1.5, "CONTROL: the old-collider comparison walks it too (moved %.1f px)" % old)
	assert_almost_eq((player.get_node("Collision").shape as CircleShape2D).radius, InteractGeometry.PLAYER_COLLISION_RADIUS, 0.01, "CONTROL: the comparison put #758's collider back")


func test_every_interior_passage_admits_the_body() -> void:
	var rooms := _scripts(INTERIORS, "Interior.gd", "BaseInterior.gd")
	assert_gt(rooms.size(), 25, "CONTROL: the interiors were found (%d)" % rooms.size())
	var r: Dictionary = await _run(rooms)
	assert_gt(int(r["walked"]), 0, "CONTROL: some interior had a 1-tile passage to walk")
	assert_eq(r["stuck"], [], "the feet collider jams in a 1-tile interior passage: %s" % ", ".join(r["stuck"]))


func test_every_village_passage_admits_the_body() -> void:
	var villages := _scripts(VILLAGES, "Village.gd", "BaseVillage.gd")
	assert_gt(villages.size(), 8, "CONTROL: the villages were found (%d)" % villages.size())
	var r: Dictionary = await _run(villages)
	assert_gt(int(r["walked"]), 0, "CONTROL: some village had a 1-tile passage to walk")
	assert_eq(r["stuck"], [], "the feet collider jams in a 1-tile village passage: %s" % ", ".join(r["stuck"]))


func test_every_whispering_cave_passage_admits_the_body() -> void:
	var stuck: Array = []
	var walked := 0
	for f in range(1, 6):
		## restoring_floor keeps the floor we ask for: without it _ready takes GameState's saved cave floor, which other tests leave behind.
		var r: Dictionary = await _run([CAVE], func(s): s.set("current_floor", f); s.set_meta("restoring_floor", true))
		assert_eq(r["floors"], [f], "CONTROL: the cave built the floor this arm asked for")
		assert_eq(r["floors_after"], [f], "CONTROL: the walk judged floor %d alone; no stair moved it to another" % f)
		walked += int(r["walked"])
		for line in r["stuck"]:
			stuck.append("floor %d %s" % [f, line])
	assert_gt(walked, 0, "CONTROL: the cave had a 1-tile passage to walk")
	assert_eq(stuck, [], "the feet collider jams in a 1-tile cave passage: %s" % ", ".join(stuck))


func test_every_dungeon_floor_passage_admits_the_body() -> void:
	## Every DragonCave dungeon (dragon caves, Castle Harmonia, the W2-W6 dungeons), every floor, triggers off as above.
	var paths: Array = []
	for f in DirAccess.get_files_at(DUNGEONS):
		if f.ends_with(".gd") and f != "DragonCave.gd" and (load(DUNGEONS + "/" + f) as Script).get_base_script() == load(DUNGEONS + "/DragonCave.gd"):
			paths.append(DUNGEONS + "/" + f)
	assert_gt(paths.size(), 10, "CONTROL: the dungeon list is derived, not empty (%d)" % paths.size())
	var stuck: Array = []
	var walked := 0
	var floors_seen := 0
	for path in paths:
		var total := 1
		var f := 1
		while f <= total:
			var r: Dictionary = await _run([path], func(sc): sc.set("current_floor", f); sc.set_meta("restoring_floor", true))
			assert_eq(r["floors"], [f], "CONTROL: %s built floor %d" % [path.get_file(), f])
			assert_eq(r["floors_after"], [f], "CONTROL: %s floor %d alone was walked" % [path.get_file(), f])
			total = int(r["totals"][0])
			floors_seen += 1
			walked += int(r["walked"])
			for line in r["stuck"]:
				stuck.append("%s floor %d %s" % [path.get_file(), f, line])
			f += 1
	gut.p("  dungeons %d  floors %d  passages walked %d" % [paths.size(), floors_seen, walked])
	assert_gt(walked, 0, "CONTROL: some dungeon had a 1-tile passage to walk")
	assert_eq(stuck, [], "the feet collider jams in a 1-tile dungeon passage: %s" % ", ".join(stuck))
