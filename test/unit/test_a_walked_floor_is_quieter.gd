extends GutTest

## cowir-player, 2026-12-26: Pyrroth's cave sends you back a floor for the Big Key, and every step of the way back rolled as many fights
## as the first time. A floor you already walked out of on this visit rolls half. Coming in by the door again starts afresh.

const CAVE := "res://src/maps/dungeons/FireDragonCave.gd"
const KEY := "fire_dragon_cave_walked"

var _saved: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	for suffix in DragonCave.PUZZLE_STATE_SUFFIXES:
		GameState.game_constants.erase("fire_dragon_cave" + suffix)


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
	assert_false(cave._has_walked(3), "floor 3 is new again")


func test_the_boss_floor_stays_without_fights() -> void:
	var cave := _cave()
	GameState.game_constants[KEY] = [cave.total_floors]
	cave._update_floor_encounters(cave.total_floors)
	assert_eq(cave.controller._encounter_rate, 0.0)
