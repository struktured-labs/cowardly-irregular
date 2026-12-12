extends GutTest

## Regression 2026-12-12: a staged face_actor "dir" turn that changes nothing reads as a missed beat.
## after_cave: the party spawned facing up, then turned "up" on Theron's "Turn around" (fixed #679).
## mordaine_watch_castle: she spawned facing down, then turned "down" to look at the party.
## Facing is only tracked while it is certain: a walk or a `toward` turn makes it unknown until the next explicit dir.

const CUTSCENE_DIR := "res://data/cutscenes"


## Returns "file:step id dir" for every dir turn that leaves the actor facing the way it already faced.
func _no_op_turns(scene_name: String, steps: Array) -> Array:
	var out: Array = []
	var facing := {}
	for i in steps.size():
		var s = steps[i]
		if typeof(s) != TYPE_DICTIONARY:
			continue
		var id := str(s.get("id", ""))
		match str(s.get("type", "")):
			"spawn_actor":
				facing[id] = str(s.get("facing", "down"))
			"face_actor":
				if s.has("dir"):
					var dir := str(s["dir"])
					if facing.get(id, "") == dir:
						out.append("%s:%d %s %s" % [scene_name, i, id, dir])
					facing[id] = dir
				else:
					facing.erase(id)
			"move_actor", "despawn_actor":
				facing.erase(id)
	return out


func _staged_scenes() -> Dictionary:
	var scenes := {}
	for f in DirAccess.get_files_at(CUTSCENE_DIR):
		if not f.ends_with(".json"):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [CUTSCENE_DIR, f]))
		if typeof(d) == TYPE_DICTIONARY and str(d.get("presentation", "")) == "staged":
			scenes[f] = d.get("steps", [])
	return scenes


func test_the_detector_flags_a_turn_that_changes_nothing() -> void:
	var steps := [
		{"type": "spawn_actor", "id": "a", "facing": "up"},
		{"type": "face_actor", "id": "a", "dir": "up"},
	]
	assert_eq(_no_op_turns("probe", steps).size(), 1, "a spawn facing up then a turn up must be flagged")


func test_the_detector_passes_a_real_turn_and_an_unknown_facing() -> void:
	var steps := [
		{"type": "spawn_actor", "id": "a", "facing": "up"},
		{"type": "face_actor", "id": "a", "dir": "left"},
		{"type": "move_actor", "id": "a", "to": [0, 0]},
		{"type": "face_actor", "id": "a", "dir": "left"},
		{"type": "face_actor", "id": "a", "toward": [1, 1]},
		{"type": "face_actor", "id": "a", "dir": "left"},
	]
	assert_eq(_no_op_turns("probe", steps), [], "a real turn, or a turn after a walk or a toward-turn, is not a no-op")


func test_an_unspecified_spawn_faces_down_like_the_engine() -> void:
	var steps := [
		{"type": "spawn_actor", "id": "a"},
		{"type": "face_actor", "id": "a", "dir": "down"},
	]
	assert_eq(_no_op_turns("probe", steps).size(), 1, "CutsceneActor spawns facing down when no facing is given")


func test_no_staged_turn_leaves_its_actor_facing_the_same_way() -> void:
	var scenes := _staged_scenes()
	var dir_turns := 0
	var found: Array = []
	for name in scenes:
		for s in scenes[name]:
			if typeof(s) == TYPE_DICTIONARY and str(s.get("type", "")) == "face_actor" and s.has("dir"):
				dir_turns += 1
		found.append_array(_no_op_turns(name, scenes[name]))
	assert_gt(dir_turns, 0, "the corpus must hold staged dir turns, or this guard judges nothing")
	assert_eq(found, [], "these turns change nothing on screen; spawn the actor facing elsewhere or drop the turn: %s" % str(found))
