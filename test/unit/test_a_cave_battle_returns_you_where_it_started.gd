extends GutTest

## Regression (struktured 2026-10-05, Shadow Dragon Cave): "getting attacked in caves, when i finish battle im respawned not where battle
## started". His log: "[CAVE] Restoring to floor 3" then "[POSITION] Dropped return tile ... the cave opened on a different floor", then
## the floor-1 stairs fired and threw him out to the overworld. DragonCave's _ready re-read the saved floor key and, with the boss
## cleared, reset to floor 1, overriding the floor GameLoop had just restored. A rebuild marked restoring_floor now keeps its floor.

const ShadowCave := preload("res://src/maps/dungeons/ShadowDragonCave.gd")

var _saved_constants: Dictionary = {}
var _saved_party: Array[Dictionary] = []


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true)
	_saved_party = GameState.player_party.duplicate(true)
	var p: Array[Dictionary] = [{"name": "Fighter", "job_id": "fighter", "is_alive": true, "current_hp": 10}]
	GameState.player_party = p


func after_each() -> void:
	GameState.game_constants = _saved_constants
	GameState.player_party = _saved_party


func _cleared_cave_with_stale_key() -> void:
	var flags: Dictionary = GameState.game_constants.get("dungeon_flags", {}).duplicate()
	flags["shadow_dragon_defeated"] = true
	GameState.game_constants["dungeon_flags"] = flags
	GameState.game_constants["shadow_dragon_cave_floor"] = 1


func _build(floor_n: int, restoring: bool) -> Node:
	var cave = ShadowCave.new()
	cave.current_floor = floor_n
	if restoring:
		cave.set_meta("restoring_floor", true)
	add_child_autofree(cave)
	return cave


func test_a_battle_return_keeps_the_floor_the_fight_started_on() -> void:
	_cleared_cave_with_stale_key()
	var cave := _build(3, true)
	await get_tree().process_frame
	assert_eq(int(cave.current_floor), 3, "a restore after battle must open on floor 3, not the boss-cleared floor 1")


func test_a_fresh_entry_into_a_cleared_cave_still_starts_at_the_entrance() -> void:
	_cleared_cave_with_stale_key()
	var cave := _build(3, false)
	await get_tree().process_frame
	assert_eq(int(cave.current_floor), 1, "CONTROL: re-entering a cleared cave still starts at floor 1 (Tick 153's rule)")


## In-memory slot. Exercise load_game's success signal without changing the live map, party or save files.
class FloorSave extends "res://src/save/SaveSystem.gd":
	var saved_floor := 2

	func save_exists(slot: int) -> bool:
		return slot == 0

	func _read_save_file(_slot: int) -> Dictionary:
		return {"game_state": {"game_constants": {"shadow_dragon_cave_floor": saved_floor}}}

	func _apply_save_data(data: Dictionary) -> void:
		GameState.game_constants = data.game_state.game_constants.duplicate(true)


func _load_after_fight(fight_floor: int, saved_floor: int) -> void:
	var loop = autofree(load("res://src/GameLoop.gd").new())
	var saves := FloorSave.new()
	autofree(saves)
	saves.saved_floor = saved_floor
	loop._watch_slot_loads(saves)
	loop._current_cave_floor = fight_floor
	loop._player_position = Vector2(144, 208)
	loop._position_floor = fight_floor
	loop._position_layout = 2
	loop._held_cave_duel = "world1_spotlight_rogue_ch3"
	assert_false(saves.load_game(1), "a failed load leaves the return intact")
	assert_eq(loop._current_cave_floor, fight_floor)
	assert_eq(loop._position_layout, 2, "a failed load keeps the return layout")
	assert_true(saves.load_game(0))
	assert_eq(loop._held_cave_duel, "world1_spotlight_rogue_ch3", "Continue after losing a duel keeps the hold")
	assert_eq(loop._player_position, Vector2.ZERO, "a file without a tile cannot inherit the defeat tile")
	assert_eq(loop._position_floor, 0)
	assert_eq(loop._position_layout, 0, "a slot without a tile has no layout tag")
	var cave: Node = loop._create_dragon_cave_from_script(ShadowCave)
	add_child_autofree(cave)
	await get_tree().process_frame
	assert_eq(int(cave.current_floor), saved_floor, "the loaded cave must open on the file's floor")


func test_continue_after_a_floor_four_loss_opens_the_saved_second_floor() -> void:
	await _load_after_fight(4, 2)


func test_continue_on_the_same_floor_keeps_it() -> void:
	await _load_after_fight(3, 3)


## The arms above wire a fake; the game's own SaveSystem must be watched from GameLoop._ready, or a real load keeps the fight's floor.
func test_the_game_watches_its_own_save_system() -> void:
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var start := src.find("func _ready() -> void:")
	assert_gt(start, -1, "CONTROL: GameLoop has a _ready")
	var end := src.find("\nfunc ", start + 1)
	assert_true(src.substr(start, end - start).contains("_watch_slot_loads(SaveSystem)"), "GameLoop._ready watches SaveSystem's loads")
