extends GutTest

## cowir-cutscenes 2026-11-30: world6_calibrant_defeat ended on a letterbox_out it never opened, so the game's last scene played barless.
## Each scene hides its own bars at its end (_end_cutscene), so a scene's first letterbox step must be an IN.

const DIR := "res://data/cutscenes"


func _walk(node, seq: Array, counts: Dictionary) -> void:
	if node is Dictionary:
		var t := str(node.get("type", ""))
		if t == "letterbox_in" or t == "letterbox_out":
			seq.append(t)
			counts[t] += 1
		for v in node.values():
			_walk(v, seq, counts)
	elif node is Array:
		for v in node:
			_walk(v, seq, counts)


func _first_is_out(parsed) -> Array:
	var seq: Array = []
	var counts := {"letterbox_in": 0, "letterbox_out": 0}
	_walk(parsed, seq, counts)
	return [not seq.is_empty() and seq[0] == "letterbox_out", counts]


func test_no_scene_closes_bars_it_never_opened() -> void:
	var bad: Array = []
	var files := 0
	var ins := 0
	for f in DirAccess.get_files_at(DIR):
		if not f.ends_with(".json"):
			continue
		files += 1
		var r: Array = _first_is_out(JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [DIR, f])))
		ins += int(r[1]["letterbox_in"])
		if r[0]:
			bad.append(f)
	assert_gt(files, 100, "CONTROL: the walk read the cutscene corpus, got %d files" % files)
	assert_gt(ins, 100, "CONTROL: the walk found the authored letterbox_in steps, got %d" % ins)
	assert_eq(bad, [], "these scenes close letterbox bars they never opened, so they play barless: add a letterbox_in near the start")


func test_the_walk_sees_an_out_before_any_in() -> void:
	var planted := {"steps": [{"type": "wait"}, {"type": "branch", "then": [{"type": "letterbox_out"}]}, {"type": "letterbox_in"}]}
	var r: Array = _first_is_out(planted)
	assert_true(r[0], "a nested out ahead of the first in is caught")
	assert_eq(r[1], {"letterbox_in": 1, "letterbox_out": 1}, "both steps are counted")
	assert_false(_first_is_out({"steps": [{"type": "letterbox_in"}, {"type": "letterbox_out"}]})[0], "an in-then-out scene passes")
