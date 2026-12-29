extends GutTest

## The dragon caves name their floor and say where each stair leads; the Whispering Cave, the one that teaches dungeons, said nothing.

var _saved: Dictionary = {}
var _party: Array[Dictionary] = []


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	_party = GameState.player_party
	var somebody: Array[Dictionary] = [{"name": "Hero"}]
	GameState.player_party = somebody


func after_each() -> void:
	GameState.game_constants = _saved
	GameState.player_party = _party


func _floor(n: int, beaten: bool = false) -> Node2D:
	GameState.game_constants["dungeon_flags"] = {"cave_rat_king_defeated": beaten}
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var cave: Node2D = (load("res://src/maps/dungeons/WhisperingCave.gd") as GDScript).new()
	cave.current_floor = n
	cave.set_meta("restoring_floor", true)
	vp.add_child(cave)
	return cave


func _signs(cave: Node2D) -> Array:
	var out: Array = []
	for n in cave.transitions.get_children():
		if n is Signpost and not n.is_queued_for_deletion():
			out.append(n.sign_text)
	return out


func test_each_floor_says_where_it_is_and_where_its_stairs_go() -> void:
	var want := {
		1: ["Whispering Cave · Floor 1 / 6", "▲ Floor 2", "▼ Exit"],
		3: ["Whispering Cave · Floor 3 / 6", "▲ Floor 4", "▼ Floor 2", "▶ The annex"],
		5: ["Whispering Cave · Floor 5 / 6", "▲ The Rat King ⚠", "▼ Floor 4"],
		6: ["Whispering Cave · Floor 6 / 6", "▼ Floor 5"],
		7: ["Whispering Cave · the annex", "◀ Floor 3"],  # its only stair; nothing pointed back
	}
	for n in want:
		var said := _signs(_floor(n))
		for text in want[n]:
			assert_has(said, text, "floor %d" % n)


func test_once_the_king_is_gone_the_warning_points_to_the_way_out() -> void:
	assert_has(_signs(_floor(5, true)), "▲ Floor 6 · way out")
	assert_does_not_have(_signs(_floor(5, true)), "▲ The Rat King ⚠")


## A sign stands on plain floor, on nothing that fires on touch and on no other sign's cell.
func test_no_two_signs_share_a_cell() -> void:
	for n in [1, 2, 3, 4, 5, 6, 7]:
		var cave := _floor(n)
		var cells := {}
		for s in cave.transitions.get_children():
			if s is Signpost and not s.is_queued_for_deletion():
				var c := Vector2i(s.position / 32.0)
				assert_false(cells.has(c), "floor %d: two signs on %s" % [n, c])
				cells[c] = true
				assert_true(str(cave.floor_layouts[n][c.y])[c.x] in ".i", "floor %d: '%s' stands on plain floor" % [n, s.sign_text])


func test_the_down_stair_sign_leaves_the_save_crystal_visible() -> void:
	var cave := _floor(3)
	var crystals: Array = cave.transitions.get_children().filter(func(n): return n is SavePoint and not n.is_queued_for_deletion())
	assert_eq(crystals.size(), 1)
	assert_has(_signs(cave), "▼ Floor 2")
	for crystal in crystals:
		for s in cave.transitions.get_children():
			if s is Signpost and not s.is_queued_for_deletion():
				assert_ne(s.position, crystal.position, s.sign_text)
