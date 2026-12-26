extends GutTest

## cowir-player, 2026-12-26: Pyrroth's cave sends you back a floor for the Big Key, and every step of the way back rolled as many fights
## as the first time. A floor you already walked out of on this visit rolls half. Coming in by the door again starts afresh.

const CAVE := "res://src/maps/dungeons/FireDragonCave.gd"
const KEY := "fire_dragon_cave_walked"
const FIRST_CAVE := "res://src/maps/dungeons/WhisperingCave.gd"
const FIRST_KEY := "whispering_cave_walked"

var _saved: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	for suffix in DragonCave.PUZZLE_STATE_SUFFIXES:
		GameState.game_constants.erase("fire_dragon_cave" + suffix)
		GameState.game_constants.erase("whispering_cave" + suffix)


func after_each() -> void:
	GameState.game_constants = _saved


func _cave(floor_num: int = 1, restoring: bool = false) -> DragonCave:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var cave: DragonCave = (load(CAVE) as GDScript).new()
	cave.current_floor = floor_num
	if restoring:
		cave.set_meta("restoring_floor", true)
	vp.add_child(cave)
	return cave


func test_the_way_back_rolls_half_and_a_new_floor_does_not() -> void:
	var cave := _cave()
	assert_eq(cave.cave_id + DragonCave.WALKED_SUFFIX, KEY, "CONTROL: the key this file reads")
	cave._update_floor_encounters(3)
	var third: float = cave.controller._encounter_rate
	cave._update_floor_encounters(4)
	var fourth: float = cave.controller._encounter_rate
	assert_gt(minf(third, fourth), 0.0, "CONTROL: both floors have fights")
	cave.current_floor = 3
	await cave._transition_to_floor(4, "up")
	assert_almost_eq(cave.controller._encounter_rate, fourth, 0.0001, "the first time on floor 4 is as it was")
	await cave._transition_to_floor(3, "down")
	assert_almost_eq(cave.controller._encounter_rate, third * DragonCave.WALKED_RATE, 0.0001, "back on floor 3 for the key: half")
	await cave._transition_to_floor(4, "up")
	assert_almost_eq(cave.controller._encounter_rate, fourth * DragonCave.WALKED_RATE, 0.0001, "and on floor 4 again: half")


## A fight on the way back rebuilds the cave, and a save hands every number back as a float.
func test_it_outlives_a_fight_and_a_save() -> void:
	GameState.game_constants[KEY] = JSON.parse_string(JSON.stringify([3]))
	var cave := _cave(3, true)
	var quiet: float = cave.controller._encounter_rate
	GameState.game_constants.erase(KEY)
	cave._update_floor_encounters(3)
	assert_almost_eq(quiet, cave.controller._encounter_rate * DragonCave.WALKED_RATE, 0.0001, "still half after the fight")


func test_coming_in_by_the_door_starts_afresh() -> void:
	GameState.game_constants[KEY] = [1, 2, 3]
	var cave := _cave()
	assert_false(GameState.game_constants.has(KEY), "a new visit, and whoever comes to train gets every fight")
	assert_false(DragonCave.has_walked(cave.cave_id, 3), "floor 3 is new again")


func test_the_boss_floor_stays_without_fights() -> void:
	var cave := _cave()
	GameState.game_constants[KEY] = [cave.total_floors]
	cave._update_floor_encounters(cave.total_floors)
	assert_eq(cave.controller._encounter_rate, 0.0)


func _first_cave(floor_num: int = 1, restoring: bool = false) -> Node2D:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var cave: Node2D = (load(FIRST_CAVE) as GDScript).new()
	cave.current_floor = floor_num
	if restoring:
		cave.set_meta("restoring_floor", true)
	vp.add_child(cave)
	return cave


func test_the_whispering_cave_does_the_same() -> void:
	var cave := _first_cave(2, true)
	var second: float = cave.controller._encounter_rate
	assert_gt(second, 0.0, "CONTROL: floor 2 has fights")
	await cave._transition_to_floor(3, "up")
	var third: float = cave.controller._encounter_rate
	assert_gt(third, second, "the first time on floor 3 is as it was: deeper is busier")
	await cave._transition_to_floor(2, "down")
	assert_almost_eq(cave.controller._encounter_rate, second * DragonCave.WALKED_RATE, 0.0001, "turning back to rest: half")


## The annex hangs off the middle of floor 3; a look inside must not thin the floor's own fights.
func test_the_annex_does_not_make_floor_three_quieter() -> void:
	var cave := _first_cave(3, true)
	var third: float = cave.controller._encounter_rate
	assert_gt(third, 0.0, "CONTROL: floor 3 has fights")
	await cave._transition_to_floor(cave.SIDE_FLOOR, "side")
	assert_eq(cave.controller._encounter_rate, 0.0, "CONTROL: we did go to the annex")
	await cave._transition_to_floor(3, "side")
	assert_almost_eq(cave.controller._encounter_rate, third, 0.0001)


func test_leaving_the_whispering_cave_forgets_the_walk() -> void:
	GameState.game_constants[FIRST_KEY] = [1, 2]
	var cave := _first_cave(1, true)
	assert_true(GameState.game_constants.has(FIRST_KEY), "CONTROL: a fight on floor 1 does not forget it")
	cave._on_transition_triggered("overworld", "default")
	assert_false(GameState.game_constants.has(FIRST_KEY), "every fight is back next time")
