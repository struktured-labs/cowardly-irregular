extends GutTest

## Regression: overworld_w1.png painted Whispering Cave twice; the stray at (6,40) drew a cave mouth with no door on the north path, and only raster order kept the real one live.

const SCENE := "res://src/exploration/OverworldScene.gd"
const LOADER := "res://src/exploration/MapImageLoader.gd"


## {char: [spawn keys it writes]} for every W1 landmark char, asked of the scene's own _register_spawn_point.
func _places() -> Dictionary:
	var out := {}
	for ch in load(LOADER).landmark_chars(load(SCENE).MAP_WORLD):
		var scene: Node = load(SCENE).new()
		scene.spawn_points = {}
		scene._register_spawn_point(ch, 10, 10)
		if not scene.spawn_points.is_empty():
			out[ch] = scene.spawn_points.keys()
		scene.free()
	return out


func _painted() -> Dictionary:
	var counts := {}
	for row in load(LOADER).load_rows(load(SCENE).MAP_IMAGE, load(SCENE).MAP_WORLD):
		for ch in str(row):
			counts[ch] = counts.get(ch, 0) + 1
	return counts


func test_the_places_are_derived_from_the_scene() -> void:
	var places := _places()
	assert_gt(places.size(), 10, "CONTROL: _register_spawn_point names %d W1 places" % places.size())
	assert_true(places.has("C"), "CONTROL: Whispering Cave is a place: %s" % str(places))
	assert_false(places.has("H"), "CONTROL: a hidden passage writes no spawn point, so it may repeat")


func test_every_w1_place_is_painted_exactly_once() -> void:
	var places := _places()
	var painted := _painted()
	assert_gt(painted.size(), 5, "CONTROL: the map loaded %d distinct chars" % painted.size())
	var wrong: Array = []
	for ch in places:
		if painted.get(ch, 0) != 1:
			wrong.append("%s %s painted %d times" % [ch, places[ch], painted.get(ch, 0)])
	assert_eq(wrong, [], "a W1 place pixel must appear once: a second one draws a door-less landmark, none loses the place")
