extends GutTest

## A W1 overworld wanderer that points to a named place points the way the W1 map puts it, from the middle of the wanderer's own patrol.
## 2026-12-13 cowir-story: the Retired Guard put Harmonia "just south" (it is 12 west, 6 south), the Pilgrim put Frosthold "up north" (45 west, 10 north), the Merchant put the castle on a "northern ridge" (due west of him).

const SCENE := "res://src/exploration/OverworldScene.gd"
const MAP_PNG := "res://data/maps/overworld_w1.png"
const WORLD := "medieval"
## Wanderer paths are authored in the old 100x70 frame and placed at pt * MAP_SCALE.
const MAP_SCALE := 2
## Place word -> W1 map landmark char (data/maps/map_palette.json worlds.medieval.landmarks).
const PLACES := {"castle": "C", "harmonia": "V", "whispering cave": "C", "cave": "C", "frosthold": "W", "eldertree": "E", "grimhollow": "G", "sandrift": "D", "ironhaven": "I", "portal": "P"}
const DIRS := {"north": Vector2(0, -1), "south": Vector2(0, 1), "east": Vector2(1, 0), "west": Vector2(-1, 0), "northeast": Vector2(1, -1), "northwest": Vector2(-1, -1), "southeast": Vector2(1, 1), "southwest": Vector2(-1, 1)}
## OverworldScene anchors Castle Harmonia this many cells east of the cave marker.
const CASTLE_OFFSET := Vector2(2, 0)
## Within 45 degrees of the true bearing.
const MIN_DOT := 0.7


func _first(rows: Array, ch: String) -> Vector2:
	for y in rows.size():
		var x := (rows[y] as String).find(ch)
		if x >= 0:
			return Vector2(x, y)
	return Vector2(-1, -1)


## [{name, centre, texts}] for every wanderer dict in the scene source that has a "path".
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
			sum += Vector2(int(m.get_string(1)), int(m.get_string(2))) * MAP_SCALE
			n += 1
		if n == 0:
			continue
		var texts: Array = []
		for t in text.search_all(b.get_string(2)):
			texts.append(t.get_string(1))
		out.append({"name": b.get_string(1), "centre": sum / n, "texts": texts})
	return out


## [place, direction] claims in a line, said from the speaker; a line about the speaker's own walking or framed "of the village" is not one.
func _claims(line: String) -> Array:
	var low := line.to_lower()
	if low.contains("walking") or low.contains("of the village"):
		return []
	var dirs := RegEx.create_from_string("\\b(north(?:east|west)?|south(?:east|west)?|east|west)(?:ern)?\\b").search_all(low)
	if dirs.size() != 1:
		return []
	for place in PLACES:
		if RegEx.create_from_string("\\b" + place + "\\b").search(low) != null:
			return [place, dirs[0].get_string(1)]
	return []


## One message per claim more than 45 degrees off the map's bearing.
func _wrong(wanderers: Array, at: Dictionary) -> Array:
	var out: Array = []
	for w in wanderers:
		for t in w["texts"]:
			var c := _claims(t)
			if c.is_empty() or not at.has(c[0]):
				continue
			var to: Vector2 = at[c[0]] - w["centre"]
			var dot: float = to.normalized().dot((DIRS[c[1]] as Vector2).normalized())
			if dot < MIN_DOT:
				out.append("%s at %s: '%s' says %s, but %s is at %s (bearing off by %d deg)" % [w["name"], w["centre"], t, c[1], c[0], at[c[0]], int(rad_to_deg(acos(clampf(dot, -1, 1))))])
	return out


func test_a_w1_wanderer_points_where_it_stands() -> void:
	var rows: Array = MapImageLoader.load_rows(MAP_PNG, WORLD)
	var at := {}
	for place in PLACES:
		var p := _first(rows, PLACES[place])
		if p.x >= 0:
			at[place] = p + (CASTLE_OFFSET if place == "castle" else Vector2.ZERO)
	assert_eq(at.size(), PLACES.size(), "FLOOR: every named place is on the W1 map")
	var src := FileAccess.get_file_as_string(SCENE)
	var start := src.find("func _place_wanderers()")
	var end := src.find("\n\t]\n", start)
	assert_true(start >= 0 and end > start, "FLOOR: the wanderer list is found in OverworldScene._place_wanderers")
	var ws := _wanderers(src.substr(start, end - start))
	assert_gte(ws.size(), 3, "FLOOR: the W1 wanderers are found (%d)" % ws.size())
	var judged := 0
	for w in ws:
		for t in w["texts"]:
			if not _claims(t).is_empty():
				judged += 1
	assert_gte(judged, 5, "FLOOR: wanderer lines pointing to a place are judged (%d)" % judged)
	assert_eq(_wrong(ws, at), [], "a wanderer points where the map puts the place")


func test_the_rule_sees_a_wrong_direction() -> void:
	var w := [{"name": "G", "centre": Vector2(20, 44), "texts": ["Harmonia Village is just south of here."]}]
	var at := {"harmonia": Vector2(8, 50)}
	assert_eq(_wrong(w, at).size(), 1, "south of a place that lies west-southwest is caught")
	w[0]["texts"] = ["Harmonia Village is just southwest of here."]
	assert_eq(_wrong(w, at).size(), 0, "the map's bearing passes")
	assert_eq(_claims("I've been walking north for hours... is there a village up here?"), [], "the speaker's own walking is not a claim")
	assert_eq(_claims("Elder Theron mentioned a cave northwest of the village."), [], "a bearing from the village is not one from the speaker")
	assert_eq(_claims("Eldertree is in the forest."), [], "a line with no compass word is not judged")
