extends GutTest

## A W2-W5 overworld wanderer that points to a named place points the way its own scene puts it, from the middle of the wanderer's patrol.
## 2026-12-13 cowir-story: W2's Dog Walker put Maple Heights "up north" (26 east, 8 north) and the W3 portal "south of the park" (it stands 30 east of the walker, at the mall's east end).

## Every scene authors wanderer paths and places in the same cell frame (pt * MAP_SCALE * TILE_SIZE), so cells compare directly.
## phrase -> the source text that opens the Vector2 placing that place.
const WORLDS := {
	"res://src/exploration/SuburbanOverworld.gd": {"maple heights": "spawn_points[\"maple_heights_entrance\"] = ", "gear-shaped hole": "forward_portal.position = "},
	"res://src/exploration/SteampunkOverworld.gd": {"brasston": "spawn_points[\"brasston_entrance\"] = "},
	"res://src/exploration/IndustrialOverworld.gd": {"rivet row": "spawn_points[\"rivet_row_entrance\"] = "},
	"res://src/exploration/FuturisticOverworld.gd": {"node prime": "spawn_points[\"node_prime_entrance\"] = "},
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


## [{name, centre, texts}] for every wanderer dict with a "path" in a _place_wanderers list.
func _wanderers(src: String) -> Array:
	var out: Array = []
	var block := RegEx.create_from_string("(?s)\"name\": \"([^\"]+)\"(.*?)(?=\"name\": \"|\\z)")
	var pt := RegEx.create_from_string("Vector2\\((\\d+),\\s*(\\d+)\\)")
	var path := RegEx.create_from_string("(?s)\"path\": \\[(.*?)\\]")
	var text := RegEx.create_from_string("\"(?:text|dialogue)\": \"([^\"]+)\"")
	for b in block.search_all(src):
		var p := path.search(b.get_string(2))
		if p == null:
			continue
		var sum := Vector2.ZERO
		var n := 0
		for m in pt.search_all(p.get_string(1)):
			sum += Vector2(int(m.get_string(1)), int(m.get_string(2)))
			n += 1
		if n == 0:
			continue
		var texts: Array = []
		for t in text.search_all(b.get_string(2)):
			texts.append(t.get_string(1))
		out.append({"name": b.get_string(1), "centre": sum / n, "texts": texts})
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


## One message per claim more than 45 degrees off the scene's bearing.
func _wrong(wanderers: Array, at: Dictionary) -> Array:
	var out: Array = []
	for w in wanderers:
		for t in w["texts"]:
			var c := _claims(t, at.keys())
			if c.is_empty():
				continue
			var to: Vector2 = at[c[0]] - w["centre"]
			var dot: float = to.normalized().dot((DIRS[c[1]] as Vector2).normalized())
			if dot < MIN_DOT:
				out.append("%s at %s: '%s' says %s, but %s is at %s (bearing off by %d deg)" % [w["name"], w["centre"], t, c[1], c[0], at[c[0]], int(rad_to_deg(acos(clampf(dot, -1, 1))))])
	return out


func test_a_sprawl_wanderer_points_where_it_stands() -> void:
	var judged := 0
	for scene in WORLDS:
		var src := FileAccess.get_file_as_string(scene)
		var at := {}
		for place in WORLDS[scene]:
			var c := _cell(src, WORLDS[scene][place])
			assert_true(c.x >= 0, "FLOOR: %s places %s" % [scene.get_file(), place])
			at[place] = c
		var start := src.find("func _place_wanderers()")
		var end := src.find("\n\t]\n", start)
		assert_true(start >= 0 and end > start, "FLOOR: the wanderer list is found in %s" % scene.get_file())
		var ws := _wanderers(src.substr(start, end - start))
		assert_eq(ws.size(), 2, "FLOOR: %s's wanderers are found" % scene.get_file())
		for w in ws:
			for t in w["texts"]:
				if not _claims(t, at.keys()).is_empty():
					judged += 1
		assert_eq(_wrong(ws, at), [], "a %s wanderer points where its scene puts the place" % scene.get_file())
	assert_gte(judged, 5, "FLOOR: wanderer lines pointing to a place are judged (%d)" % judged)


func test_the_rule_sees_a_wrong_direction() -> void:
	var w := [{"name": "D", "centre": Vector2(17.5, 17.5), "texts": ["Maple Heights is up north — nice neighborhood."]}]
	var at := {"maple heights": Vector2(43, 9)}
	assert_eq(_wrong(w, at).size(), 1, "north of a place that lies east-northeast is caught")
	w[0]["texts"] = ["Maple Heights is out east, just off the main road."]
	assert_eq(_wrong(w, at).size(), 0, "the scene's bearing passes")
	assert_eq(_claims("The factory floor runs north to south.", ["factory"]), [], "a line with two compass words is not judged")
	assert_eq(_claims("Brasston has a fountain.", ["brasston"]), [], "a line with no compass word is not judged")
	assert_eq(_cell("x = Vector2(43 * MAP_SCALE * TILE_SIZE + TILE_SIZE / 2, 9 * MAP_SCALE * TILE_SIZE)", "x = "), Vector2(43, 9), "a placed cell is read")
