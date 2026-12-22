extends GutTest

## GameLoop's maps were preload consts, so a bad path or name failed at parse time. They now load by name from MAP_PATHS, where the same mistake waits until a player opens that map.

const GAMELOOP := "res://src/GameLoop.gd"


func _table() -> Dictionary:
	return (load(GAMELOOP) as GDScript).get_script_constant_map().get("MAP_PATHS", {})


func test_every_table_row_points_at_a_real_map() -> void:
	var table := _table()
	assert_gt(table.size(), 50, "CONTROL: GameLoop's map table was read")
	for key in table:
		assert_true(ResourceLoader.exists(table[key]), "%s points at %s, which does not exist" % [key, table[key]])


func test_every_map_asked_for_is_in_the_table() -> void:
	var table := _table()
	var src := FileAccess.get_file_as_string(GAMELOOP)
	var asked := {}
	for m in RegEx.create_from_string('_map_resource\\("(\\w+)"\\)').search_all(src):
		asked[m.get_string(1)] = true
	assert_gt(asked.size(), 50, "CONTROL: GameLoop asks for its maps by name")
	for key in asked:
		assert_true(table.has(key), "GameLoop asks for %s, which MAP_PATHS does not list" % key)
	for key in table:
		assert_true(asked.has(key), "MAP_PATHS lists %s, which nothing asks for" % key)
