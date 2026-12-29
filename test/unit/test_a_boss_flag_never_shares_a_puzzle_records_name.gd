extends GutTest

## Rivet Row's tunnels named their boss flag "rivet_row_tunnels_walked", which is also the name of the cave's walked-floors record
## (cave_id + DragonCave.WALKED_SUFFIX). GameState.is_story_flag_set reads both places, so the first reader would have got the wrong one.


func test_no_cave_names_its_boss_flag_like_its_own_records() -> void:
	var read := 0
	for f in DirAccess.get_files_at("res://src/maps/dungeons"):
		if not f.ends_with(".gd"):
			continue
		var script: Variant = load("res://src/maps/dungeons/" + f)
		if not (script is GDScript) or not (script as GDScript).can_instantiate():
			continue
		var cave: Variant = (script as GDScript).new()
		if not (cave is DragonCave):
			if cave is Node:
				cave.free()
			continue
		read += 1
		for suffix in DragonCave.PUZZLE_STATE_SUFFIXES:
			assert_ne(cave.boss_flag_key, cave.cave_id + suffix, "%s: the boss flag is not the %s record" % [f, suffix])
		cave.free()
	assert_gt(read, 10, "CONTROL: caves were read (%d)" % read)


func test_the_rivet_row_flag_was_the_clash() -> void:
	var cave = load("res://src/maps/dungeons/RivetRowTunnels.gd").new()
	assert_eq(cave.cave_id + DragonCave.WALKED_SUFFIX, "rivet_row_tunnels_walked", "CONTROL: the walked record's name")
	assert_ne(cave.boss_flag_key, "rivet_row_tunnels_walked")
	cave.free()
