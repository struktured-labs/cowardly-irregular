extends GutTest

## struktured 2026-11-30 (via cowir-main 29782): each dragon cave gets one Big Key, found on a lower floor, that opens
## the elite door. E is the Big Key, V a great door. Unlike a small key it is kept, so one Big Key opens every great
## door in its cave, and a small key never opens one.

const LAYOUTS := {
	1: ["MMMMM", "MKGVM", "MMMMM"],
	2: ["MMMMM", "ME.VM", "MMMMM"],
}


func _ids() -> Dictionary:
	var pk := DungeonMechanics.scan_pickups(LAYOUTS)
	var lk := DungeonMechanics.scan_locks(LAYOUTS)
	var out := {"pickups": pk, "locks": lk}
	for p in pk:
		out[str(p["resource"])] = str(p["id"])
	for l in lk:
		out[str(l["resource"]) + "_door_f" + str(l["floor"])] = str(l["id"])
	return out


func test_the_floor_names_what_this_file_drives() -> void:
	var d := _ids()
	assert_true(d.has("big_key"), "CONTROL: E scans as the Big Key")
	assert_true(d.has("big_key_door_f1") and d.has("big_key_door_f2"), "CONTROL: V scans as a great door on both floors")
	assert_eq(DungeonMechanics.RESOURCE_FOR_LOCK.get("V", ""), "big_key", "V is a great door")


func test_a_small_key_does_not_open_a_great_door() -> void:
	var d := _ids()
	var collected := {d["key"]: true}
	assert_true(DungeonMechanics.resource_available("key", d["pickups"], d["locks"], collected, {}), "CONTROL: the small key is held")
	assert_false(DungeonMechanics.resource_available("big_key", d["pickups"], d["locks"], collected, {}), "and it is not the Big Key")


func test_the_big_key_is_kept_and_opens_every_great_door() -> void:
	var d := _ids()
	var collected := {d["big_key"]: true}
	assert_true(DungeonMechanics.resource_available("big_key", d["pickups"], d["locks"], collected, {}), "the Big Key opens the first door")
	var opened := {d["big_key_door_f1"]: true}
	assert_true(DungeonMechanics.resource_available("big_key", d["pickups"], d["locks"], collected, opened), "and still opens the second after the first")


func test_a_spent_small_key_is_still_spent() -> void:
	var d := _ids()
	var collected := {d["key"]: true}
	var opened := {d["key_door_f1"]: true}
	assert_false(DungeonMechanics.resource_available("key", d["pickups"], d["locks"], collected, opened), "CONTROL: small keys are still used up")


func test_a_great_door_draws_as_wall_until_opened() -> void:
	var c := FireDragonCaveScene.new()
	assert_eq(c._char_to_tile_type("V"), c._char_to_tile_type("M"), "a great door draws as wall")
	assert_eq(c._char_to_tile_type("E"), c._char_to_tile_type("."), "the Big Key lies on floor")
	c.free()


func test_a_painted_big_key_keeps_its_size_and_a_drawn_one_is_not_tinted() -> void:
	var m := DungeonMechanics.new()
	var marker: Node2D = m._create_pickup_marker(Vector2.ZERO, "big_key")
	var spr: Sprite2D = marker.get_child(0)
	if bool(spr.get_meta(&"dm_drawn", false)):
		assert_eq(spr.scale, Vector2.ONE, "the drawn Big Key is its own size")
		assert_eq(spr.self_modulate, Color.WHITE, "and its own colours")
	else:
		assert_eq(spr.scale, Vector2(1.5, 1.5), "the painted Big Key is the small key drawn large")
		assert_ne(spr.self_modulate, Color.WHITE, "and tinted")
	assert_eq(DungeonMechanics.drawn_art(""), null, "a resource with no art key stays painted")
	marker.free()
	m.free()
