extends GutTest

## struktured 2026-11-30 (via cowir-main 29782, plan 29764): re-authoring a cave moves its floors and its puzzle ids, so a
## save made mid-cave against the old layout would put the party on a floor whose switches, keys and braziers mean
## other cells. A cave carries a layout_version; a save from another version restarts that cave at floor 1 with its
## puzzle state cleared. The dragon's defeat flag is not cave state and survives.

func _cave(version: int) -> DragonCave:
	var c: DragonCave = FireDragonCaveScene.new()
	c.layout_version = version
	return c


func _old_save() -> Dictionary:
	return {
		"fire_dragon_cave_floor": 3,
		"fire_dragon_cave_switches": {"sw0": true},
		"fire_dragon_cave_mechanics": {"collected": ["pk0"], "opened": []},
		"fire_dragon_cave_fire": {"lit": ["br1"]},
		"ice_dragon_cave_floor": 2,
		"dungeon_flags": {"fire_dragon_defeated": true},
	}


func test_the_floor_names_what_this_file_drives() -> void:
	var c := _cave(2)
	assert_true(c.has_method("reconcile_layout_version"), "DragonCave.reconcile_layout_version must exist")
	assert_true("layout_version" in c, "DragonCave.layout_version must exist")
	c.free()


func test_a_save_from_an_older_layout_restarts_that_cave_only() -> void:
	var c := _cave(2)
	var k := _old_save()
	assert_true(c.reconcile_layout_version(k), "the older save is reset")
	for suffix in ["_floor", "_switches", "_mechanics", "_fire"]:
		assert_false(k.has("fire_dragon_cave" + suffix), "fire_dragon_cave%s is cleared" % suffix)
	assert_eq(int(k.get("ice_dragon_cave_floor", 0)), 2, "another cave's floor is untouched")
	assert_true(bool(k["dungeon_flags"]["fire_dragon_defeated"]), "and the dragon stays beaten")
	assert_eq(int(k["fire_dragon_cave_layout_version"]), 2, "the save now records the new layout")
	c.free()


func test_a_save_from_the_same_layout_is_kept() -> void:
	var c := _cave(2)
	var k := _old_save()
	k["fire_dragon_cave_layout_version"] = 2
	assert_false(c.reconcile_layout_version(k), "a current save is not reset")
	assert_eq(int(k["fire_dragon_cave_floor"]), 3, "and keeps its floor")
	c.free()


func test_an_unchanged_cave_keeps_an_old_save() -> void:
	var c := _cave(1)
	var k := _old_save()
	assert_false(c.reconcile_layout_version(k), "CONTROL: a cave still on layout 1 keeps a save that predates versions")
	assert_eq(int(k["fire_dragon_cave_floor"]), 3, "with its floor")
	c.free()
