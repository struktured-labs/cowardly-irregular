extends GutTest

## Anya said the blight came "from the east, from the capital's direction" and Theron sent the party "east" to Eldertree; on the painted map the capital is southwest of her and Eldertree northeast of him (2026-12-27).

const MapImage := preload("res://src/exploration/MapImageLoader.gd")
## The road to Scriptura stands this far from Harmonia's marker (OverworldScene._setup_transitions).
const ROAD_FROM_HARMONIA := Vector2(7, 3)
const NAMES := ["east", "northeast", "north", "northwest", "west", "southwest", "south", "southeast"]


func _tile(letter: String) -> Vector2:
	var rows: Array = MapImage.load_rows("res://data/maps/overworld_w1.png", "medieval")
	for y in rows.size():
		var x: int = str(rows[y]).find(letter)
		if x >= 0:
			return Vector2(x, y)
	fail_test("%s is not on the map" % letter)
	return Vector2.ZERO


func _toward(from: Vector2, to: Vector2) -> String:
	var angle: float = fposmod(rad_to_deg(atan2(from.y - to.y, to.x - from.x)), 360.0)
	return NAMES[int((angle + 22.5) / 45.0) % 8]


func _text(id: String) -> String:
	return FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id)


func test_anya_points_at_the_capital() -> void:
	var way := _toward(_tile("E"), _tile("V") + ROAD_FROM_HARMONIA)
	assert_true(_text("world1_eldertree_npcs").contains("It comes from the %s. From the capital's direction." % way), "from Eldertree the capital lies %s" % way)


func test_theron_points_at_eldertree() -> void:
	var way := _toward(_tile("V"), _tile("E"))
	assert_true(_text("world1_guidance_forest").contains("Head %s on the road." % way), "from Harmonia Eldertree lies %s" % way)
	assert_true(_text("world1_guidance_forest").contains("spreading %s." % way), "and so does the blight's way there")
