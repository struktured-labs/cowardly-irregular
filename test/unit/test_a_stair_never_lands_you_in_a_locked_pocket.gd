extends GutTest

## struktured 2026-12-24 (v3.33.936): "stuck in fire embed dungeon trying to go back downstairs".
## Fire floor 4 is Y (plate), W (6 s gate), U in a one-tile pocket. Coming down lands on U with W shut and Y outside.
## The older solvers call a timed gate open for good once its plate was touched, so none of them could see it.

const FIRE := "res://src/maps/dungeons/FireDragonCave.gd"
const RIVET := "res://src/maps/dungeons/RivetRowTunnels.gd"
const FLOOR := 4
const PLATE := Vector2i(3, 5)
const GATE := Vector2i(4, 5)
const STAIR := Vector2i(5, 5)

var _saved: Dictionary = {}
var _area: String = ""
var _world: String = ""


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	_area = SoundManager._current_area
	_world = SoundManager._current_world_suffix
	for k in ["fire_dragon_cave_floor", "fire_dragon_cave_mechanics2", "rivet_row_tunnels_floor"]:
		GameState.game_constants.erase(k)


func after_each() -> void:
	GameState.game_constants = _saved.duplicate(true)
	## Rivet Row's cave starts World 4's music, and every later sound test then heard World 4's cues.
	SoundManager.stop_music()
	SoundManager._current_area = _area
	SoundManager._current_world_suffix = _world


## `at` is where a reload puts the player. Fire floor 4's own default is the plate, which would open the gate by itself.
func _cave_on(path: String, floor_num: int, at := Vector2i(-1, -1)) -> DragonCave:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = load(path).new()
	cave.current_floor = floor_num
	cave.set_meta("restoring_floor", true)
	if at.x >= 0:
		cave.floor_spawn_points[floor_num] = {"entrance": Vector2(at)}
	vp.add_child(cave)
	return cave


func _px(cell: Vector2i) -> Vector2:
	return Vector2(cell * 32) + Vector2(16, 16)


## Shut when the gate's tile carries a collision polygon, which is what stops a body.
func _is_solid(cave: DragonCave, cell: Vector2i) -> bool:
	var data := cave.tile_map.get_cell_tile_data(cell)
	return data == null or data.get_collision_polygons_count(0) > 0


func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


## Wait until the cave's stair lock is released, bounded in frames.
func _settled(cave: DragonCave) -> bool:
	for _i in 600:
		if not cave._transitioning:
			return true
		await get_tree().process_frame
	return false


## Put the player on a cell with the stairs held, so standing on U asks about the gate and not about the stair.
func _stand_on(cave: DragonCave, cell: Vector2i) -> void:
	cave._transitioning = true
	cave.player.teleport(_px(cell))
	await _frames(4)


## West with real collision until past `x`, bounded. Returns whether they got there.
func _walks_west_past(cave: DragonCave, x: float) -> bool:
	for _i in 90:
		await get_tree().physics_frame
		cave.player.move_and_collide(Vector2(-2, 0))
		if cave.player.position.x < x:
			return true
	return false


func test_the_floor_is_the_one_this_file_describes() -> void:
	var rows: Array = _cave_on(FIRE, FLOOR).floor_layouts[FLOOR]
	assert_eq(str(rows[PLATE.y])[PLATE.x], "Y", "the plate")
	assert_eq(str(rows[GATE.y])[GATE.x], "W", "the gate")
	assert_eq(str(rows[STAIR.y])[STAIR.x], "U", "the stair up")


func test_coming_down_from_floor_five_the_gate_is_open() -> void:
	var cave := _cave_on(FIRE, FLOOR + 1)
	cave._on_stairs_down_entered(cave.player)
	assert_true(await _settled(cave), "CONTROL: the stair must finish")
	assert_eq(cave.current_floor, FLOOR, "CONTROL: on floor 4")
	assert_eq(Vector2i(cave.player.position / 32.0), STAIR, "CONTROL: standing on the stair up, inside the pocket")
	await _frames(4)
	assert_false(_is_solid(cave, GATE), "behind the gate with its plate outside, the gate must be open")


func test_you_can_walk_out_of_the_pocket_and_back_up() -> void:
	var cave := _cave_on(FIRE, FLOOR + 1)
	cave._on_stairs_down_entered(cave.player)
	assert_true(await _settled(cave), "CONTROL: the stair must finish")
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(await _walks_west_past(cave, _px(PLATE).x), "the player must be able to walk west past the gate")
	for _i in 90:
		cave.player.move_and_collide(Vector2(2, 0))
		await get_tree().physics_frame
		if cave._transitioning:
			break
	assert_true(cave._transitioning, "and the stair up must take them again")
	assert_true(await _settled(cave), "CONTROL: that stair finishes too")
	assert_eq(cave.current_floor, FLOOR + 1, "back on floor 5")


func test_coming_up_from_floor_three_the_gate_is_shut() -> void:
	var cave := _cave_on(FIRE, FLOOR - 1)
	cave._on_stairs_up_entered(cave.player)
	assert_true(await _settled(cave), "CONTROL: the stair must finish")
	assert_eq(cave.current_floor, FLOOR, "CONTROL: on floor 4")
	assert_true(_is_solid(cave, GATE), "nobody has touched the plate, so the gate is shut")
	await _stand_on(cave, Vector2i(2, 5))
	assert_false(await _walks_east_into_the_gate(cave), "and it stops a body")


## East over the plate with its sensor off: true if the gate let them through.
func _walks_east_into_the_gate(cave: DragonCave) -> bool:
	for a in cave._mechanics_layer._container.get_children():
		if a is Area2D:
			(a as Area2D).monitoring = false
	for _i in 60:
		await get_tree().physics_frame
		cave.player.move_and_collide(Vector2(2, 0))
		if cave.player.position.x >= _px(GATE).x:
			return true
	return false


func test_time_running_out_in_the_gate_or_behind_it_never_holds_you() -> void:
	for cell in [GATE, STAIR]:
		var cave := _cave_on(FIRE, FLOOR)
		var mech: DungeonMechanics = cave._mechanics_layer
		await _stand_on(cave, PLATE)
		mech._on_timed_plate_entered(cave.player, FLOOR)
		await _frames(3)
		assert_false(_is_solid(cave, GATE), "CONTROL: the plate opens the gate")
		await _stand_on(cave, cell)
		assert_false(bool(mech.get("_timed_freed").get(FLOOR, false)) if mech.get("_timed_freed") != null else false, "CONTROL: while the clock runs it is the plate's gate")
		mech._timed_open_until[FLOOR] = Time.get_ticks_msec() - 1
		mech.rebuild_floor(FLOOR)
		await _frames(4)
		assert_false(_is_solid(cave, GATE), "time ran out at %s and the gate must not close on them" % cell)
		assert_true(await _walks_west_past(cave, _px(PLATE).x), "from %s they can still walk out" % cell)


func test_a_reload_inside_the_pocket_gets_out() -> void:
	for cell in [STAIR, GATE]:
		var cave := _cave_on(FIRE, FLOOR, cell)
		assert_true(_is_solid(cave, GATE), "CONTROL: a freshly built floor has its gate shut")
		await _stand_on(cave, cell)
		assert_eq(int(cave._mechanics_layer._timed_open_until.get(FLOOR, 0)), 0, "CONTROL: nobody touched the plate")
		assert_false(_is_solid(cave, GATE), "a save made at %s must load into a pocket that opens" % cell)


func test_a_gate_opened_from_behind_does_not_tick_or_slam() -> void:
	var cave := _cave_on(FIRE, FLOOR, STAIR)
	await _stand_on(cave, STAIR)
	cave._mechanics_layer._on_timed_plate_entered(cave.player, FLOOR)
	assert_eq(int(cave._mechanics_layer._timed_open_until.get(FLOOR, 0)), 0, "an open gate has no clock for the plate to start")


func test_the_tunnels_second_floor_has_a_way_back() -> void:
	var cave := _cave_on(RIVET, 1)
	cave._on_stairs_up_entered(cave.player)
	assert_true(await _settled(cave), "CONTROL: the stair must finish")
	assert_eq(cave.current_floor, 2, "CONTROL: on the tunnels' second floor")
	assert_true(cave.spawn_points.has("stairs_down"), "its only stair pointed up from the last floor, which goes nowhere")
	if not cave.spawn_points.has("stairs_down"):
		return
	for _i in 30:
		await get_tree().physics_frame
	assert_eq(cave.current_floor, 2, "arriving on the stair must not send them straight back")
	assert_true(await _walks_west_past(cave, cave.spawn_points["stairs_down"].x - 64.0), "they can walk off it into the tunnels")
	for _i in 90:
		await get_tree().physics_frame
		cave.player.move_and_collide(Vector2(2, 0))
		if cave._transitioning:
			break
	assert_true(await _settled(cave), "CONTROL: the stair must finish")
	assert_eq(cave.current_floor, 1, "and it leads back to the way out")
