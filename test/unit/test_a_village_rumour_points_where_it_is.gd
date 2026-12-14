extends GutTest

## A village line that points to a place on its world's overworld points the way that overworld puts it, from the village's own entrance.
## 2026-12-14 cowir-story: Maple Heights' Mail Carrier put "the caves" north; W2's only underground (the storm drains) opens 33 west, 21 south of the village.

## village script -> its overworld scene, the anchor placing the village entrance, and phrase -> the anchor placing that place.
const VILLAGES := {
	"res://src/maps/villages/MapleHeightsVillage.gd": {
		"scene": "res://src/exploration/SuburbanOverworld.gd",
		"here": "spawn_points[\"maple_heights_entrance\"] = ",
		"places": {"storm drain": "underground_trans.position = ", "cave": "underground_trans.position = ", "gear-shaped hole": "forward_portal.position = "},
	},
}
const DIRS := {"north": Vector2(0, -1), "south": Vector2(0, 1), "east": Vector2(1, 0), "west": Vector2(-1, 0), "northeast": Vector2(1, -1), "northwest": Vector2(-1, -1), "southeast": Vector2(1, 1), "southwest": Vector2(-1, 1)}
## Within 45 degrees of the true bearing.
const MIN_DOT := 0.7


## The cell a "<anchor>Vector2(X * MAP_SCALE * TILE_SIZE ..., Y * MAP_SCALE ...)" line places, or (-1, -1).
func _cell(src: String, anchor: String) -> Vector2:
	var i := src.find(anchor + "Vector2(")
	if i < 0:
		return Vector2(-1, -1)
	var m := RegEx.create_from_string("^Vector2\\((\\d+) \\* MAP_SCALE \\* TILE_SIZE[^,]*, (\\d+) \\* MAP_SCALE").search(src.substr(i + anchor.length(), 160))
	return Vector2(-1, -1) if m == null else Vector2(int(m.get_string(1)), int(m.get_string(2)))


## Every double-quoted string literal in a script.
func _lines(src: String) -> Array:
	var out: Array = []
	for m in RegEx.create_from_string("\"((?:[^\"\\\\\\n]|\\\\.)*)\"").search_all(src):
		out.append(m.get_string(1))
	return out


## [place, direction] for a line with exactly one compass word that names a place, else [].
func _claims(line: String, places: Array) -> Array:
	var low := line.to_lower()
	var dirs := RegEx.create_from_string("\\b(north(?:east|west)?|south(?:east|west)?|east|west)(?:ern)?\\b").search_all(low)
	if dirs.size() != 1:
		return []
	for place in places:
		if low.contains(place):
			return [place, dirs[0].get_string(1)]
	return []


## One message per claim more than 45 degrees off the bearing from here.
func _wrong(lines: Array, here: Vector2, at: Dictionary) -> Array:
	var out: Array = []
	for t in lines:
		var c := _claims(t, at.keys())
		if c.is_empty():
			continue
		var dot: float = (at[c[0]] - here).normalized().dot((DIRS[c[1]] as Vector2).normalized())
		if dot < MIN_DOT:
			out.append("'%s' says %s, but %s is at %s from %s (bearing off by %d deg)" % [t, c[1], c[0], at[c[0]], here, int(rad_to_deg(acos(clampf(dot, -1, 1))))])
	return out


func test_a_village_rumour_points_where_it_is() -> void:
	var judged := 0
	for village in VILLAGES:
		var v: Dictionary = VILLAGES[village]
		var scene := FileAccess.get_file_as_string(v["scene"])
		var here := _cell(scene, v["here"])
		assert_true(here.x >= 0, "FLOOR: %s places %s" % [(v["scene"] as String).get_file(), village.get_file()])
		var at := {}
		for place in v["places"]:
			var c := _cell(scene, v["places"][place])
			assert_true(c.x >= 0, "FLOOR: %s places %s" % [(v["scene"] as String).get_file(), place])
			at[place] = c
		var lines := _lines(FileAccess.get_file_as_string(village))
		assert_gt(lines.size(), 20, "FLOOR: %s's lines are read" % village.get_file())
		for t in lines:
			if not _claims(t, at.keys()).is_empty():
				judged += 1
		assert_eq(_wrong(lines, here, at), [], "a %s line points where its overworld puts the place" % village.get_file())
	assert_gte(judged, 1, "FLOOR: village lines pointing to a place are judged (%d)" % judged)


func test_the_rule_sees_a_wrong_direction() -> void:
	var at := {"cave": Vector2(10, 30)}
	assert_eq(_wrong(["Old Mrs. Petrov says the caves north of here started HUMMING."], Vector2(43, 9), at).size(), 1, "north of a place that lies southwest is caught")
	assert_eq(_wrong(["The caves out southwest started HUMMING."], Vector2(43, 9), at).size(), 0, "the overworld's bearing passes")
	assert_eq(_claims("The cave runs north to south.", ["cave"]), [], "a line with two compass words is not judged")
	assert_eq(_lines("a(\"one\", \"t\\\"wo\")"), ["one", "t\\\"wo"], "string literals are read, escaped quotes included")
