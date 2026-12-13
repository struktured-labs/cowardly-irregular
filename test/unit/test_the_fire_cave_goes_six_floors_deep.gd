extends GutTest

## struktured 2026-11-30 ("start" on the Fire rebuild, cowir-main 29782; plan 29764): the Infernal Grotto is six floors,
## its floors grow as they climb, it rests the party on floors 1, 3 and 5, and a save from the five-floor cave restarts it.
## Whether the boss can be reached through the new puzzles is test_w1_dungeon_depth_solver's job, not this file's.

var _saved: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)


func after_each() -> void:
	GameState.game_constants = _saved.duplicate(true)


func _area(cave: DragonCave, f: int) -> int:
	var sz := cave.floor_size(f)
	return sz.x * sz.y


func test_the_floor_names_what_this_file_drives() -> void:
	var cave: DragonCave = FireDragonCaveScene.new()
	for m in ["floor_size", "reconcile_layout_version"]:
		assert_true(cave.has_method(m), "DragonCave.%s must exist" % m)
	assert_true("extra_save_floors" in cave and "layout_version" in cave and "brazier_effects" in cave, "DragonCave carries the rebuild's knobs")
	cave.free()


func test_six_floors_that_grow_toward_the_gate() -> void:
	var cave: DragonCave = FireDragonCaveScene.new()
	assert_eq(int(cave.total_floors), 6, "six floors")
	assert_eq((cave.floor_layouts as Dictionary).size(), 6, "each authored")
	assert_gt(_area(cave, 3), _area(cave, 2), "floor 3 is bigger than floor 2")
	assert_gt(_area(cave, 5), _area(cave, 4), "and floor 5 bigger than floor 4")
	assert_eq(cave.floor_size(6), Vector2i(cave.MAP_WIDTH, cave.MAP_HEIGHT), "the caldera is one screen")
	cave.free()


func test_the_big_key_is_below_the_door_it_opens() -> void:
	var cave: DragonCave = FireDragonCaveScene.new()
	var key_floor := 0
	var door_floor := 0
	for pk in DungeonMechanics.scan_pickups(cave.floor_layouts):
		if str(pk["resource"]) == "big_key":
			key_floor = int(pk["floor"])
	for lk in DungeonMechanics.scan_locks(cave.floor_layouts):
		if str(lk["resource"]) == "big_key":
			door_floor = int(lk["floor"])
	assert_gt(key_floor, 0, "CONTROL: Fire authors a Big Key")
	assert_eq(door_floor, int(cave.total_floors) - 1, "the great door stands on the floor before the caldera")
	assert_lt(key_floor, door_floor, "and its key lies on a lower floor")
	cave.free()


func test_the_party_can_rest_on_floors_one_three_and_five() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = FireDragonCaveScene.new()
	vp.add_child(cave)
	var with_crystal: Array = []
	for f in range(1, int(cave.total_floors) + 1):
		cave.current_floor = f
		cave.tile_map.clear()
		cave._generate_map_for_floor(f)
		for c in cave.transitions.get_children():
			if c is SavePoint and not c.is_queued_for_deletion():
				with_crystal.append(f)
				break
	assert_eq(with_crystal, [1, 3, 5], "save crystals on the first floor, the middle and the one before the boss")


func test_a_bigger_floor_fights_less_often_per_step() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = FireDragonCaveScene.new()
	vp.add_child(cave)
	cave._update_floor_encounters(2)
	var small: float = cave.controller._encounter_rate
	cave._update_floor_encounters(5)
	var big: float = cave.controller._encounter_rate
	assert_gt(small, 0.0, "CONTROL: floor 2 has encounters")
	assert_gt(big, 0.0, "and floor 5 still does")
	assert_lt(big, small, "floor 5 is 2.4 times floor 2's area, so each step there rolls a fight less often")


func test_a_save_from_the_five_floor_cave_restarts_it() -> void:
	GameState.game_constants["fire_dragon_cave_floor"] = 4
	GameState.game_constants["fire_dragon_cave_switches"] = {"sw2": true}
	GameState.game_constants.erase("fire_dragon_cave_layout_version")
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = FireDragonCaveScene.new()
	vp.add_child(cave)
	assert_eq(int(cave.current_floor), 1, "the party restarts at floor 1")
	assert_false(GameState.game_constants.has("fire_dragon_cave_switches"), "with the old lever state gone")
	assert_eq(int(GameState.game_constants.get("fire_dragon_cave_layout_version", 0)), 2, "and the save now on layout 2")
