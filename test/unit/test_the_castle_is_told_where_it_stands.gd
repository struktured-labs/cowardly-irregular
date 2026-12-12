extends GutTest

## Text that gives Castle Harmonia a compass direction gives the one the W1 map puts it in, seen from Harmonia.
## 2026-12-12 cowir-story: five lines said "eastern ridge" / "look east" while the castle stands north of the village and the after-cave reveal turns the party UP.

const SCENE := "res://src/exploration/OverworldScene.gd"
const MAP_PNG := "res://data/maps/overworld_w1.png"
const REVEAL := "res://data/cutscenes/world1_harmonia_after_cave.json"
const CUTSCENE_DIR := "res://data/cutscenes/"
const WORLD := "medieval"
## OverworldScene._register_spawn_point anchors the castle this many cells east of the cave marker.
const CASTLE_OFFSET := Vector2(2, 0)
const COMPASS := ["north", "south", "east", "west"]


func _first(rows: Array, ch: String) -> Vector2:
	for y in rows.size():
		var x := (rows[y] as String).find(ch)
		if x >= 0:
			return Vector2(x, y)
	return Vector2(-1, -1)


## The compass word for the castle as seen from Harmonia, by its dominant axis; "" if either is missing.
func _castle_word() -> String:
	var rows: Array = MapImageLoader.load_rows(MAP_PNG, WORLD)
	var village := _first(rows, "V")
	var cave := _first(rows, "C")
	if village.x < 0 or cave.x < 0:
		return ""
	var to := cave + CASTLE_OFFSET - village
	if absf(to.y) >= absf(to.x):
		return "north" if to.y < 0 else "south"
	return "west" if to.x < 0 else "east"


func _texts_in(node, out: Array) -> void:
	if node is Dictionary:
		if node.get("text") is String:
			out.append(node["text"])
		for v in node.values():
			_texts_in(v, out)
	elif node is Array:
		for v in node:
			_texts_in(v, out)


## Lines that place the castle: W1 overworld strings and W1 cutscene lines that name it, plus every line of the reveal scene.
func _castle_lines() -> Array:
	var out: Array = []
	var lit := RegEx.create_from_string("\"([^\"\\n]{12,})\"")
	for m in lit.search_all(FileAccess.get_file_as_string(SCENE)):
		if m.get_string(1).to_lower().contains("castle"):
			out.append(m.get_string(1))
	for f in DirAccess.get_files_at(CUTSCENE_DIR):
		if not f.ends_with(".json"):
			continue
		var path := CUTSCENE_DIR + f
		var d = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (d is Dictionary) or int(d.get("world", 0)) != 1:
			continue
		var texts: Array = []
		_texts_in(d, texts)
		for t in texts:
			if path == REVEAL or (t as String).to_lower().contains("castle"):
				out.append(t)
	return out


## One message per line that gives the castle a compass word other than `want`.
func _wrong_way(lines: Array, want: String) -> Array:
	var out: Array = []
	var re := RegEx.create_from_string("(?i)\\b(north|south|east|west)(ern)?\\b")
	for t in lines:
		for m in re.search_all(t):
			if m.get_string(1).to_lower() != want:
				out.append("'%s' says %s; the castle stands %s of Harmonia" % [t, m.get_string(0), want])
	return out


func test_the_castle_is_told_where_it_stands() -> void:
	var want := _castle_word()
	assert_true(COMPASS.has(want), "FLOOR: the castle's direction from Harmonia is derived from the W1 map ('%s')" % want)
	var lines := _castle_lines()
	assert_gte(lines.size(), 20, "FLOOR: lines that place the castle are found (%d)" % lines.size())
	var placed := 0
	var re := RegEx.create_from_string("(?i)\\b(north|south|east|west)(ern)?\\b")
	for t in lines:
		if re.search(t) != null:
			placed += 1
	assert_gte(placed, 4, "FLOOR: lines giving the castle a compass word are judged (%d)" % placed)
	assert_eq(_wrong_way(lines, want), [], "text gives the castle the direction the map does")


func test_the_reveal_turns_the_party_the_way_the_line_says() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(REVEAL))
	assert_true(d is Dictionary, "the reveal scene parses")
	var faced := {}
	for s in (d as Dictionary).get("steps", []):
		if s is Dictionary and str(s.get("type", "")) == "face_actor":
			faced[str(s.get("dir", ""))] = true
	assert_true(faced.has("up"), "CONTROL: the reveal turns the party up, toward the vista at the village's top edge")
	assert_eq(_castle_word(), "north", "and up on the village is north on the W1 map")


func test_the_rule_sees_a_wrong_direction() -> void:
	assert_eq(_wrong_way(["That castle on the eastern ridge..."], "north").size(), 1, "an eastern castle is caught")
	assert_eq(_wrong_way(["Turn around. Look east."], "north").size(), 1, "a look east is caught")
	assert_eq(_wrong_way(["That castle on the northern ridge..."], "north").size(), 0, "the map's direction passes")
	assert_eq(_wrong_way(["The castle is showing itself now."], "north").size(), 0, "a line with no compass word is not judged")
