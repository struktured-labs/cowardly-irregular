extends GutTest

## #1367 (.944 speedrun, Ice Dragon Cave F1): the first fight was a 34 HP Slime, while F1 lists only ice_wolf and bat at L15.
## Caves configure their floor BEFORE adding the OverworldController, and its push to EncounterSystem skipped silently
## outside the tree, so floor 1 (and any floor re-entered from a save) fought the overworld's pool until the first stair.

const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const DECOY: Array[String] = ["slime", "goblin", "bat"]

var _es: Node
var _was: Array[String] = []


func before_each() -> void:
	_es = get_tree().root.get_node_or_null("EncounterSystem")
	assert_not_null(_es, "CONTROL: the EncounterSystem autoload exists")
	_was = _es.current_enemy_pool.duplicate()
	_es.set_enemy_pool(DECOY)


func after_each() -> void:
	if _es:
		_es.set_enemy_pool(_was)


func test_a_pool_set_before_the_controller_joins_the_tree_reaches_the_encounter_system() -> void:
	var c: Node = load("res://src/exploration/OverworldController.gd").new()
	c.set_area_config("ice_dragon_cave_f1", false, 0.06, ["ice_wolf@L15", "bat@L15"])
	assert_eq(_es.current_enemy_pool, DECOY, "CONTROL: outside the tree nothing reaches EncounterSystem yet")
	add_child_autofree(c)
	assert_eq(_es.current_enemy_pool, ["ice_wolf@L15", "bat@L15"], "joining the tree must hand over the floor's pool")


func test_a_controller_already_in_the_tree_still_pushes_at_once() -> void:
	var c: Node = load("res://src/exploration/OverworldController.gd").new()
	add_child_autofree(c)
	c.set_area_config("fire_dragon_cave_f2", false, 0.08, ["imp@L14"])
	assert_eq(_es.current_enemy_pool, ["imp@L14"], "CONTROL: the ordinary in-tree push is unchanged")


func test_the_ice_cave_opens_on_its_own_floor_1_pool() -> void:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var cave = load("res://src/maps/dungeons/IceDragonCave.gd").new()
	cave.current_floor = 1
	vp.add_child(cave)
	await get_tree().process_frame
	var want: Array[String] = []
	for e in cave.floor_encounter_pools.get(cave.current_floor, []):
		want.append(str(e))
	assert_false(want.is_empty(), "CONTROL: the floor the Ice cave opened on (%d) authors a pool" % cave.current_floor)
	assert_ne(want, DECOY, "CONTROL: the floor's pool differs from the overworld decoy")
	assert_eq(_es.current_enemy_pool, want, "entering the cave must fight its opening floor's monsters, not the overworld's")
	cave.queue_free()
	await get_tree().process_frame


func test_the_first_cave_opens_on_its_own_floor_1_pool() -> void:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var cave = load("res://src/maps/dungeons/WhisperingCave.gd").new()
	cave.current_floor = 1
	vp.add_child(cave)
	await get_tree().process_frame
	assert_ne(_es.current_enemy_pool, DECOY, "the Whispering Cave builds its controller the same way and must not keep the overworld pool")
	cave.queue_free()
	await get_tree().process_frame


func after_all() -> void:
	SoundState.restore()
