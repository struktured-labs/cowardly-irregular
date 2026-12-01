extends GutTest

## cowir-cutscenes 2026-12-01 (main 29927): three Snary scenes reached main wired and still marked "DRAFT ... needs struktured's ruling".
## A scene on disk can be wired six ways, so the marker itself is judged: draft text belongs on a branch, not in data/cutscenes.

const DIR := "res://data/cutscenes"
const MARKER := "\\b(DRAFT|PLACEHOLDER)\\b"


## The marker words found in a scene's metadata: every top-level string field, never its steps (a line may say "placeholder").
func _markers(scene: Dictionary) -> Array:
	var re := RegEx.create_from_string(MARKER)
	var out: Array = []
	for k in scene:
		if k != "steps" and scene[k] is String:
			for m in re.search_all(scene[k]):
				out.append("%s: %s" % [k, m.get_string()])
	return out


func test_no_scene_on_disk_calls_itself_a_draft() -> void:
	var bad: Array = []
	var files := 0
	var described := 0
	for f in DirAccess.get_files_at(DIR):
		if not f.ends_with(".json"):
			continue
		var parsed = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [DIR, f]))
		if not (parsed is Dictionary):
			continue
		files += 1
		described += 1 if str(parsed.get("description", "")) != "" else 0
		var found := _markers(parsed)
		if not found.is_empty():
			bad.append("%s (%s)" % [f, ", ".join(found)])
	assert_gt(files, 100, "CONTROL: the walk read the cutscene corpus, got %d files" % files)
	assert_gt(described, 100, "CONTROL: the walk read real descriptions, got %d" % described)
	assert_eq(bad, [], "these scenes are in the shipped corpus and still marked as drafts: get the ruling and strike the marker, or keep the scene on a branch")


func test_the_marker_is_read_from_metadata_only() -> void:
	assert_eq(_markers({"description": "DRAFT (needs a ruling). Staging DRAFT: flat."}).size(), 2, "both markers in a description are found")
	assert_eq(_markers({"title": "PLACEHOLDER for story"}), ["title: PLACEHOLDER"], "any metadata field is judged")
	assert_eq(_markers({"description": "The rat was a placeholder. A first draft of a king.", "steps": [{"type": "narration", "text": "DRAFT"}]}), [], "lowercase prose and step text are not markers")
