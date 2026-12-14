extends GutTest
## Regression: a staged walk is a straight line, and world1_chapter1's Mage walked through the Rogue.

const CUTSCENE_DIR := "res://data/cutscenes"
const CLEARANCE := 16.0
const UNCERTAIN_STEPS := ["branch", "choice", "party_pop", "nearby_scatter"]


func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len2 := ab.length_squared()
	var t := 0.0 if len2 == 0.0 else clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _point(v) -> Variant:
	if v is Array and v.size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return null


## Each walk that passes within CLEARANCE of an actor standing still, as "step N: who -> through whom".
func _walks_through(steps: Array) -> Array:
	var bad: Array = []
	var pos: Dictionary = {}
	for i in steps.size():
		var s = steps[i]
		if not s is Dictionary:
			continue
		var t := str(s.get("type", ""))
		var id := str(s.get("id", ""))
		if t in UNCERTAIN_STEPS:
			pos.clear()
		elif t == "spawn_actor":
			var at = _point(s.get("at"))
			if at != null:
				pos[id] = at
			else:
				pos.erase(id)
		elif t == "despawn_actor":
			pos.erase(id)
		elif t == "move_actor":
			var to = _point(s.get("to"))
			if to == null:
				continue
			if pos.has(id):
				for other in pos:
					if other != id and _segment_distance(pos[other], pos[id], to) < CLEARANCE:
						bad.append("step %d: %s walks through %s" % [i, id, other])
			pos[id] = to
	return bad


func _staged_scenes() -> Dictionary:
	var out: Dictionary = {}
	for f in DirAccess.get_files_at(CUTSCENE_DIR):
		if not f.ends_with(".json"):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(CUTSCENE_DIR + "/" + f))
		if d is Dictionary and str(d.get("presentation", "")) == "staged":
			out[f] = d.get("steps", [])
	return out


func test_the_detector_sees_a_walk_through_and_passes_a_walk_around() -> void:
	var through := [
		{"type": "spawn_actor", "id": "a", "at": [0, 0]},
		{"type": "spawn_actor", "id": "b", "at": [64, 0]},
		{"type": "move_actor", "id": "a", "to": [128, 0]},
	]
	var around := [
		{"type": "spawn_actor", "id": "a", "at": [0, 0]},
		{"type": "spawn_actor", "id": "b", "at": [64, 0]},
		{"type": "move_actor", "id": "a", "to": [0, 32]},
		{"type": "move_actor", "id": "a", "to": [128, 32]},
	]
	assert_eq(_walks_through(through).size(), 1, "CONTROL: a walk across a standing actor is seen")
	assert_eq(_walks_through(around), [], "a walk a tile clear of a standing actor passes")


func test_no_staged_walk_passes_through_a_standing_actor() -> void:
	var scenes := _staged_scenes()
	assert_gt(scenes.size(), 0, "staged scenes were read")
	var walks := 0
	var bad: Array = []
	for f in scenes:
		for s in scenes[f]:
			if s is Dictionary and str(s.get("type", "")) == "move_actor":
				walks += 1
		for b in _walks_through(scenes[f]):
			bad.append("%s %s" % [f, b])
	assert_gt(walks, 0, "staged walks were checked")
	assert_eq(bad, [], "a walk passes through a standing actor: %s" % [bad])
