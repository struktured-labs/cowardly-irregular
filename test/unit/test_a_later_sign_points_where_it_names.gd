extends GutTest

## A W2-W6 signpost's arrow points toward the door it names. 2026-12-16: "↓ The Grand Mechanism" stood two cells WEST of its door, "↓ Assembly Core" six west, and "↓ Null Chamber" two SOUTH.

const MapTable := preload("res://test/unit/helpers/gameloop_map_table.gd")
const COS_LIMIT := 0.38  ## within 67.5 degrees of the arrow, as test_a_w1_sign_points_where_it_names
const ARROWS := {"←": Vector2(-1, 0), "→": Vector2(1, 0), "↑": Vector2(0, -1), "↓": Vector2(0, 1)}
## Words a later sign uses for a place -> the target_map of the door that leads there.
const NAMES := {
	"Overworld (W1)": "overworld", "Mundane Sprawl": "suburban_overworld", "Clockwork Dominion": "steampunk_overworld",
	"Assembly Line": "industrial_overworld", "Source Layer": "futuristic_overworld", "The Absence": "abstract_overworld",
	"Maple Heights": "maple_heights_village", "Brasston": "brasston_village", "Rivet Row": "rivet_row_village",
	"Node Prime": "node_prime_village", "Suburban Underground": "suburban_underground",
	"Grand Mechanism": "steampunk_mechanism", "Assembly Core": "assembly_core", "Root Process": "root_process",
	"Null Chamber": "null_chamber",
}

var _vp: SubViewport = null
var _worlds_was := 1


func before_each() -> void:
	_worlds_was = GameState.worlds_unlocked
	GameState.worlds_unlocked = 6


func after_each() -> void:
	GameState.worlds_unlocked = _worlds_was
	if is_instance_valid(_vp):
		_vp.free()
	_vp = null
	await get_tree().process_frame


## script path of every later overworld GameLoop builds.
func _later_worlds() -> Dictionary:
	var table: Dictionary = MapTable.read()["table"]
	var out := {}
	for id in table:
		if str(id).ends_with("_overworld"):
			out[id] = table[id]
	return out


## [pos, text] of every sign the script's _place_signposts authors, in sign cells.
func _signs(path: String) -> Array:
	var src := FileAccess.get_file_as_string(path)
	var start := src.find("func _place_signposts")
	if start < 0:
		return []
	var end := src.find("\nfunc ", start + 10)
	var body := src.substr(start, (end - start) if end > 0 else -1)
	var re := RegEx.create_from_string("\\{\"pos\": Vector2\\((\\d+), (\\d+)\\), \"text\": \"([^\"]+)\"")
	var out: Array = []
	for m in re.search_all(body):
		out.append([Vector2(int(m.get_string(1)), int(m.get_string(2))), m.get_string(3)])
	return out


## {target_map: where the door stands, in sign cells}. A Mode 7 door is built MODE7_TRIGGER_Y_OFFSET north of its anchor; undo that.
func _doors(path: String) -> Dictionary:
	if is_instance_valid(_vp):
		_vp.free()
	_vp = SubViewport.new()
	_vp.world_2d = World2D.new()
	add_child(_vp)
	var w: Node = load(path).new()
	_vp.add_child(w)
	await get_tree().process_frame
	var src := FileAccess.get_file_as_string(path)
	var scale := float(RegEx.create_from_string("const MAP_SCALE: int = (\\d+)").search(src).get_string(1))
	var tile := float(RegEx.create_from_string("const TILE_SIZE: int = (\\d+)").search(src).get_string(1))
	var cell := scale * tile
	var shift := Vector2(0, -InteractGeometry.MODE7_TRIGGER_Y_OFFSET) if w.get("mode7_enabled") else Vector2.ZERO
	var out := {}
	for n in w.find_children("*", "Area2D", true, false):
		if n is AreaTransition and n.get_parent() == w.get("transitions"):
			out[n.target_map] = (n.position + shift - Vector2(tile, tile) * 0.5) / cell
	return out


## Every arrow segment of every sign in `path` that names a door: [world, sign pos, text, arrow, door pos or null].
func _judged(world_id: String, path: String) -> Array:
	var doors: Dictionary = await _doors(path)
	var seg_re := RegEx.create_from_string("([←→↑↓])\\s*([^←→↑↓]+)")
	var out: Array = []
	for s in _signs(path):
		for m in seg_re.search_all(s[1]):
			for n in NAMES:
				if m.get_string(2).contains(n):
					out.append([world_id, s[0], s[1], ARROWS[m.get_string(1)], doors.get(NAMES[n])])
	return out


func test_every_named_door_is_built() -> void:
	var worlds := _later_worlds()
	assert_eq(worlds.size(), 5, "CONTROL: GameLoop builds five later overworlds: %s" % str(worlds.keys()))
	var judged := 0
	for id in worlds:
		for j in await _judged(id, worlds[id]):
			assert_not_null(j[4], "%s: '%s' names a door the world builds" % [j[0], j[2]])
			judged += 1
	assert_gt(judged, 15, "CONTROL: the later signs that name a door were found")


func test_every_later_arrow_points_toward_the_door_it_names() -> void:
	var worlds := _later_worlds()
	var bad: Array = []
	for id in worlds:
		for j in await _judged(id, worlds[id]):
			if j[4] == null:
				continue
			var to: Vector2 = (j[4] as Vector2) - (j[1] as Vector2)
			## A sign within one cell of its door stands at it; its arrow cannot point away.
			if to.length() >= 1.0 and to.normalized().dot(j[3]) < COS_LIMIT:
				bad.append("%s: '%s' at %s, its door at %s" % [j[0], j[2], j[1], (j[4] as Vector2).snappedf(0.1)])
	assert_eq(bad, [], "an arrow points away from the door it names:\n" + "\n".join(bad))
