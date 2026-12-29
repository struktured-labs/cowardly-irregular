extends GutTest
## 2026-12-27 (cowir-story): Sella's flame leaned "precisely east" and "pointed at the capital", and the storm-watchers looked east for Voltharion. On the painted map both lie west of Ironhaven.

const MapImage := preload("res://src/exploration/MapImageLoader.gd")
## The road to Scriptura stands this far from Harmonia's marker (OverworldScene._setup_transitions).
const ROAD_FROM_HARMONIA := Vector2(7, 3)

const FLAME_TEXTS := [
	"res://data/quests/w1_ironhaven_flame_speaks_wrong.json",
	"res://data/cutscenes/world1_curator_defeat.json",
	"res://src/maps/villages/IronhavenVillage.gd",
]


func _tile(letter: String) -> Vector2:
	var rows: Array = MapImage.load_rows("res://data/maps/overworld_w1.png", "medieval")
	for y in rows.size():
		var x: int = str(rows[y]).find(letter)
		if x >= 0:
			return Vector2(x, y)
	return Vector2(-1, -1)


## Degrees north of due west, from Ironhaven.
func _north_of_west(to: Vector2) -> float:
	var step: Vector2 = to - _tile("I")
	return rad_to_deg(atan2(-step.y, -step.x))


func test_the_capital_is_west_northwest_of_the_flame() -> void:
	for letter in ["I", "V", "3"]:
		assert_ne(_tile(letter), Vector2(-1, -1), "CONTROL: %s is on the map" % letter)
	assert_almost_eq(_north_of_west(_tile("V") + ROAD_FROM_HARMONIA), 22.5, 6.0, "west-northwest is 22.5 degrees north of west")
	assert_true("Vector2(TILE_SIZE * 7, TILE_SIZE * 3)" in FileAccess.get_file_as_string("res://src/exploration/OverworldScene.gd"), "CONTROL: the road still stands where this test puts it")


func test_nobody_says_the_flame_leans_east() -> void:
	var east := RegEx.create_from_string("(?i)\\beast\\b")
	for path in FLAME_TEXTS:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if line.strip_edges().begins_with("#") or not ("flame" in line.to_lower() or "lean" in line or "recisely" in line):
				continue
			assert_null(east.search(line), "%s: %s" % [path.get_file(), line.strip_edges().left(120)])
	assert_string_contains(FileAccess.get_file_as_string(FLAME_TEXTS[0]), "Precisely west-northwest")
	var ember: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json")) as Dictionary)["leaning_ember"]
	assert_null(east.search(str(ember["description"]) + str(ember.get("flavor", ""))), "the ember leans the same way")


func test_the_storm_comes_from_where_voltharion_lives() -> void:
	assert_almost_eq(_north_of_west(_tile("3")), 0.0, 11.25, "the lightning dragon's cave is due west of Ironhaven")
	assert_string_contains(FileAccess.get_file_as_string("res://src/maps/interiors/IronhavenWatchtowerInterior.gd"), "Storm comes from the west.")
	assert_string_contains(FileAccess.get_file_as_string("res://src/maps/interiors/IronhavenWatchtowerInterior.gd"), "Storm came from the east yesterday. The EAST.", "once she is beaten the next storm comes from the side he never watched")
	assert_string_contains(FileAccess.get_file_as_string("res://src/maps/interiors/IronhavenStrikeRegistryInterior.gd"), "cave far west of here")
