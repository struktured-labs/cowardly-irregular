extends GutTest

## cowir-cutscenes 2026-12-01 (main 29927): three Snary scenes reached main wired and still marked "DRAFT ... needs struktured's ruling".
## world1_mordaine_secondary_unlock shipped that way from .764 until anyone asked. The marker itself is judged: draft text belongs on a branch.

const DIR := "res://data/cutscenes"
const MARKER := "\\b(DRAFT|PLACEHOLDER)\\b"
## A scene shipped as a draft while its ruling is open, keyed to where he answers it. Strike the entry with the marker.
const PENDING := {
	"world1_mordaine_secondary_unlock.json": "review board, cutscenes: Mordaine's secondary-job unlock scene (2026-12-01)",
}


## The marker words found in a scene's metadata: every top-level string field, never its steps (a line may say "placeholder").
func _markers(scene: Dictionary) -> Array:
	var re := RegEx.create_from_string(MARKER)
	var out: Array = []
	for k in scene:
		if k != "steps" and scene[k] is String:
			for m in re.search_all(scene[k]):
				out.append("%s: %s" % [k, m.get_string()])
	return out


func _corpus() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".json"):
			var parsed = JSON.parse_string(FileAccess.get_file_as_string("%s/%s" % [DIR, f]))
			if parsed is Dictionary:
				out[f] = parsed
	return out


func test_no_scene_on_disk_calls_itself_a_draft() -> void:
	var scenes := _corpus()
	var described := 0
	var bad: Array = []
	for f in scenes:
		described += 1 if str(scenes[f].get("description", "")) != "" else 0
		var found := _markers(scenes[f])
		if not found.is_empty() and not PENDING.has(f):
			bad.append("%s (%s)" % [f, ", ".join(found)])
	assert_gt(scenes.size(), 100, "CONTROL: the walk read the cutscene corpus, got %d files" % scenes.size())
	assert_gt(described, 100, "CONTROL: the walk read real descriptions, got %d" % described)
	assert_eq(bad, [], "these scenes are in the shipped corpus and still marked as drafts: get the ruling and strike the marker, or keep the scene on a branch")


## A pending entry is true only while its scene still says DRAFT; once he rules and the marker goes, the entry must go too.
func test_every_pending_draft_is_still_a_draft() -> void:
	var scenes := _corpus()
	var stale: Array = []
	for f in PENDING:
		if not scenes.has(f) or _markers(scenes[f]).is_empty():
			stale.append("%s (%s)" % [f, PENDING[f]])
	assert_eq(stale, [], "these PENDING entries no longer name a draft on disk: the ruling landed, so strike the entry")


func test_the_marker_is_read_from_metadata_only() -> void:
	assert_eq(_markers({"description": "DRAFT (needs a ruling). Staging DRAFT: flat."}).size(), 2, "both markers in a description are found")
	assert_eq(_markers({"title": "PLACEHOLDER for story"}), ["title: PLACEHOLDER"], "any metadata field is judged")
	assert_eq(_markers({"description": "The rat was a placeholder. A first draft of a king.", "steps": [{"type": "narration", "text": "DRAFT"}]}), [], "lowercase prose and step text are not markers")
