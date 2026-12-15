extends GutTest

## Fire Dragon Cave floor 5 placed a re-entering player beside its down stairs with the feet inside them: floor 5 became 4 by frame 10.
## Every DragonCave floor's default spawn is measured with the real body against the real stair areas.

const DUNGEONS := "res://src/maps/dungeons"
const STAIRS := ["StairsUp", "StairsDown"]


func _dungeons() -> Array:
	var base := load(DUNGEONS + "/DragonCave.gd")
	var out: Array = []
	for f in DirAccess.get_files_at(DUNGEONS):
		if f.ends_with(".gd") and f != "DragonCave.gd" and (load(DUNGEONS + "/" + f) as Script).get_base_script() == base:
			out.append(DUNGEONS + "/" + f)
	return out


func _build(path: String, floor_num: int) -> Node2D:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var cave: Node2D = load(path).new()
	cave.set("current_floor", floor_num)
	cave.set_meta("restoring_floor", true)
	vp.add_child(cave)
	return cave


func _stairs_touching(cave: Node2D, at: Vector2) -> Array:
	var player := cave.get("player") as CharacterBody2D
	var cs: CollisionShape2D = null
	for c in player.get_children():
		if c is CollisionShape2D:
			cs = c
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = cs.shape
	q.transform = Transform2D(0.0, at + cs.position)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	q.collision_mask = 0xFFFFFFFF
	var names: Array = []
	for h in cave.get_world_2d().direct_space_state.intersect_shape(q, 32):
		var n: Object = h["collider"]
		if n is Node and str((n as Node).name) in STAIRS:
			names.append(str((n as Node).name))
	return names


## Every solid body the player's own shape overlaps at a point, the player itself excluded.
func _walls_touching(cave: Node2D, at: Vector2) -> Array:
	var player := cave.get("player") as CharacterBody2D
	var cs: CollisionShape2D = null
	for c in player.get_children():
		if c is CollisionShape2D:
			cs = c
	var q := PhysicsShapeQueryParameters2D.new()
	q.shape = cs.shape
	q.transform = Transform2D(0.0, at + cs.position)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	q.collision_mask = player.collision_mask
	q.exclude = [player.get_rid()]
	var names: Array = []
	for h in cave.get_world_2d().direct_space_state.intersect_shape(q, 32):
		var n: Object = h["collider"]
		names.append(str((n as Node).name) if n is Node else str(n))
	return names


func test_the_wall_query_sees_a_wall_the_body_stands_in() -> void:
	var cave := _build(DUNGEONS + "/FireDragonCave.gd", 1)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var rows: Array = cave.get("floor_layouts")[1]
	var wall := Vector2i(-1, -1)
	for y in range(1, rows.size() - 1):
		var x := (rows[y] as String).find("M", 1)
		if x > 0:
			wall = Vector2i(x, y)
			break
	assert_ne(wall, Vector2i(-1, -1), "CONTROL: floor 1 has an inner wall cell to stand in")
	var at := Vector2(wall) * 32.0 + Vector2(16, 16) - InteractGeometry.PLAYER_COLLISION_OFFSET
	var hits := _walls_touching(cave, at)
	gut.p("  wall cell %s -> %s" % [str(wall), str(hits)])
	assert_false(hits.is_empty(), "CONTROL: a body whose feet stand in wall cell %s is reported touching a wall" % str(wall))


func test_the_query_sees_a_stair_the_body_stands_on() -> void:
	var cave := _build(DUNGEONS + "/FireDragonCave.gd", 2)
	await get_tree().physics_frame
	var down: Vector2 = cave.get("spawn_points")["stairs_down"]
	assert_has(_stairs_touching(cave, down), "StairsDown", "CONTROL: a body placed on the down stairs is reported touching them")


func test_every_floor_default_spawn_keeps_the_body_off_the_stairs() -> void:
	var paths := _dungeons()
	assert_gt(paths.size(), 10, "CONTROL: the dungeon list is derived, not empty (%d)" % paths.size())
	var bad: Array = []
	var walled: Array = []
	var floors := 0
	for path in paths:
		var total := 1
		var f := 1
		while f <= total:
			var cave := _build(path, f)
			total = int(cave.get("total_floors"))
			var spawn := (cave.get("player") as Node2D).global_position
			await get_tree().physics_frame
			await get_tree().physics_frame
			var touching := _stairs_touching(cave, spawn)
			var walls := _walls_touching(cave, spawn)
			for _i in range(30):
				await get_tree().physics_frame
			var after := int(cave.get("current_floor"))
			if not touching.is_empty() or after != f:
				bad.append("%s floor %d: spawn %s touches %s, floor after 30 frames %d" % [path.get_file(), f, str(spawn), str(touching), after])
			if not walls.is_empty():
				walled.append("%s floor %d: spawn %s cell %s overlaps %s" % [path.get_file(), f, str(spawn), str(Vector2i(spawn / 32.0)), str(walls)])
			floors += 1
			cave.get_parent().queue_free()
			await get_tree().process_frame
			f += 1
	gut.p("  dungeons %d  floors %d" % [paths.size(), floors])
	assert_gt(floors, paths.size(), "CONTROL: some dungeon has more than one floor")
	assert_eq(bad, [], "a dungeon arrival puts the body on its stairs: %s" % "; ".join(bad))
	assert_eq(walled, [], "a dungeon arrival puts the body inside a wall: %s" % "; ".join(walled))
