extends GutTest

## struktured 2026-11-30 (via cowir-main 29782): multi-floor puzzles, "a switch on F2 opens F4". A switch effect may
## name a target floor ({"floor": 4, "flip": [...]}); its flip then opens that floor's wall, not the same x,y on its
## own, and the player is told which way the stone moved.

const LAYOUTS := {
	1: ["MMMM", "MLMM", "MMMM"],
	2: ["MMMM", "MMMM", "MMMM"],
}


func _cell() -> Vector2i:
	return Vector2i(2, 1)


func test_the_floor_names_what_this_file_drives() -> void:
	var p := DungeonPuzzleLayer.new()
	assert_true(p.has_method("activate_switch"), "DungeonPuzzleLayer.activate_switch must exist")
	p.free()
	var c := FireDragonCaveScene.new()
	for m in ["remote_flip_text", "show_remote_flip_notice"]:
		assert_true(c.has_method(m), "DragonCave.%s must exist" % m)
	c.free()
	assert_eq(DungeonPuzzleLayer.scan_switches(LAYOUTS).size(), 1, "CONTROL: the lever on floor 1 is scanned")


func test_a_targeted_flip_opens_the_named_floor_only() -> void:
	var sw := str(DungeonPuzzleLayer.scan_switches(LAYOUTS)[0]["id"])
	var fx := {sw: {"floor": 2, "flip": [[2, 1]]}}
	assert_false(DungeonPuzzleLayer.is_walkable(LAYOUTS, fx, 2, _cell(), {}), "CONTROL: floor 2's wall is shut before")
	assert_true(DungeonPuzzleLayer.is_walkable(LAYOUTS, fx, 2, _cell(), {sw: true}), "the lever opens floor 2's wall")
	assert_false(DungeonPuzzleLayer.is_walkable(LAYOUTS, fx, 1, _cell(), {sw: true}), "and not the same cell on its own floor")


func test_an_untargeted_flip_still_opens_its_own_floor() -> void:
	var sw := str(DungeonPuzzleLayer.scan_switches(LAYOUTS)[0]["id"])
	var fx := {sw: {"flip": [[2, 1]]}}
	assert_true(DungeonPuzzleLayer.is_walkable(LAYOUTS, fx, 1, _cell(), {sw: true}), "an old effect opens its own floor")
	assert_false(DungeonPuzzleLayer.is_walkable(LAYOUTS, fx, 2, _cell(), {sw: true}), "and nothing below")


func test_the_player_is_told_which_way_the_stone_moved() -> void:
	var c := FireDragonCaveScene.new()
	c.current_floor = 2
	assert_string_contains(c.remote_flip_text(4), "above", "the cave climbs (▲ stairs, the caldera on top), so a higher floor is above")
	assert_string_contains(c.remote_flip_text(4), "4", "and which floor")
	assert_string_contains(c.remote_flip_text(1), "below", "and below for a lower one, as Fire floor 4's sign says: its chain runs down")
	c.free()
