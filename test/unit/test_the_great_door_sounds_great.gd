extends GutTest

## The Big Key is the cave's one kept key and the great door its one great lock, and they sounded like every small key
## and wooden door: pickup_small (0.14 s) and door_open. Each now has its own cue (tools/gen_great_door_cues.py).

const LAYOUTS := {
	1: ["MMMMMMM", "MK.G.EM", "M..V..M", "MMMMMMM"],
}
const CUES := ["big_key_obtain", "great_door_open"]
const SMALL := ["pickup_small", "door_open"]
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _saved: Dictionary = {}


## A stand-in for the player body a pickup Area2D reports.
class Walker extends Node2D:
	func set_can_move(_v: bool) -> void:
		pass


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	for k in GameState.game_constants.keys():
		if str(k).begins_with("fire_dragon_cave_"):
			GameState.game_constants.erase(k)
	for k in CUES + SMALL:
		SoundManager._sfx_cooldowns.erase(k)


func after_each() -> void:
	GameState.game_constants = _saved.duplicate(true)


func after_all() -> void:
	SoundState.restore()


func _mech() -> DungeonMechanics:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = FireDragonCaveScene.new()
	cave.floor_layouts[1] = LAYOUTS[1]
	vp.add_child(cave)
	cave.current_floor = 1
	cave.tile_map.clear()
	cave._generate_map_for_floor(1)
	return cave._mechanics_layer


func _id(rows: Array, resource: String) -> String:
	for r in rows:
		if str(r["resource"]) == resource:
			return str(r["id"])
	return ""


func _heard(key: String) -> bool:
	return SoundManager._sfx_cooldowns.has(key)


func _walk_over(mech: DungeonMechanics, resource: String) -> void:
	var w := Walker.new()
	autofree(w)
	mech._on_pickup_entered(w, _id(DungeonMechanics.scan_pickups(LAYOUTS), resource), null)


func test_the_floor_names_what_this_file_drives() -> void:
	var mech := _mech()
	assert_not_null(mech, "DragonCave builds a mechanics layer")
	for m in ["_on_pickup_entered", "try_open"]:
		assert_true(mech.has_method(m), "DungeonMechanics.%s must exist" % m)
	assert_true("_collected" in mech, "DungeonMechanics._collected must exist")
	for r in ["key", "big_key"]:
		assert_ne(_id(DungeonMechanics.scan_pickups(LAYOUTS), r), "", "CONTROL: the layout holds a %s pickup" % r)
		assert_ne(_id(DungeonMechanics.scan_locks(LAYOUTS), r), "", "CONTROL: and a %s lock" % r)


func test_each_cue_is_registered_with_a_file_and_its_generator() -> void:
	for k in CUES:
		var e: Dictionary = SoundManager._sfx_manifest.get(k, {})
		assert_false(e.is_empty(), "%s must be in the sfx manifest" % k)
		assert_true(ResourceLoader.exists("res://" + str(e.get("file", ""))), "%s must name a file that loads" % k)
		assert_eq(str(e.get("source", "")), "tools/gen_great_door_cues.py " + k, "%s must name the script that regenerates it" % k)


func test_the_big_key_rings_and_a_small_key_still_ticks() -> void:
	var mech := _mech()
	_walk_over(mech, "key")
	assert_true(_heard("pickup_small"), "CONTROL: a small key still ticks")
	assert_false(_heard("big_key_obtain"), "CONTROL: and does not ring like the Big Key")
	SoundManager._sfx_cooldowns.erase("pickup_small")
	_walk_over(mech, "big_key")
	assert_true(_heard("big_key_obtain"), "finding the Big Key must ring like the Big Key")
	assert_false(_heard("pickup_small"), "and not tick like a small key")


func test_the_great_door_groans_and_a_small_door_still_creaks() -> void:
	var mech := _mech()
	for pk in DungeonMechanics.scan_pickups(LAYOUTS):
		mech._collected[str(pk["id"])] = true
	mech.try_open(_id(DungeonMechanics.scan_locks(LAYOUTS), "key"))
	assert_true(_heard("door_open"), "CONTROL: a small locked door still opens as a door")
	assert_false(_heard("great_door_open"), "CONTROL: and not as the great door")
	SoundManager._sfx_cooldowns.erase("door_open")
	mech.try_open(_id(DungeonMechanics.scan_locks(LAYOUTS), "big_key"))
	assert_true(_heard("great_door_open"), "the great door must open like a great door")
	assert_false(_heard("door_open"), "and not like the wooden door beside it")


func test_a_great_door_without_its_key_only_refuses() -> void:
	var mech := _mech()
	SoundManager._sfx_cooldowns.erase("menu_error")
	mech.try_open(_id(DungeonMechanics.scan_locks(LAYOUTS), "big_key"))
	assert_true(_heard("menu_error"), "CONTROL: the press reached try_open and was refused out loud")
	assert_false(_heard("great_door_open"), "a great door with no Big Key held must not sound opened")
