extends GutTest

## codex-sq-review (40891): playtest_trace_helper's cleanup deleted EVERY save that appeared in the sandbox during a replay, and its save replay built a cave before checking its reserved slot was free.

const Trace := preload("res://test/unit/helpers/playtest_trace_helper.gd")
const FOREIGN_SLOT := 92

var _made: Array = []


class Recorder extends Node:
	var failed: Array = []

	func fail_test(msg: String) -> void:
		failed.append(msg)


func _sandboxed() -> bool:
	return ProjectSettings.globalize_path("user://").begins_with(ProjectSettings.globalize_path("res://tmp/"))


## True when none of `paths` exists; a save already there is someone else's, so the test writes nothing and deletes nothing.
func _all_free(paths: Array) -> bool:
	for p in paths:
		if FileAccess.file_exists(p):
			fail_test("%s already exists; this test will not overwrite or delete it" % p)
			return false
	return true


func _write(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(SaveSystem.SAVE_DIR)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{}")
	f.close()
	_made.append(path)


func after_each() -> void:
	for p in _made:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	_made.clear()


func test_a_save_the_replay_did_not_write_survives_its_cleanup() -> void:
	if not _sandboxed():
		pending("needs a sandboxed user:// (run through tools/run_tests.sh)")
		return
	var own: String = SaveSystem._get_save_path(Trace.SAVE_SLOT)
	var foreign: String = SaveSystem._get_save_path(FOREIGN_SLOT)
	if not _all_free([own, foreign]):
		return
	var trace = Trace.new(self)
	trace.begin()
	trace._snapshot_files()
	_write(own)
	_write(foreign)
	trace.cleanup()
	assert_false(FileAccess.file_exists(own), "CONTROL: cleanup ran and removed the replay's own slot")
	assert_true(FileAccess.file_exists(foreign), "a slot another test or lane wrote meanwhile is left alone")


func test_an_occupied_slot_stops_the_replay_before_it_builds_a_cave() -> void:
	if not _sandboxed():
		pending("needs a sandboxed user:// (run through tools/run_tests.sh)")
		return
	var own: String = SaveSystem._get_save_path(Trace.SAVE_SLOT)
	if not _all_free([own]):
		return
	_write(own)
	var rec := Recorder.new()
	add_child_autofree(rec)
	var trace = Trace.new(rec)
	trace.begin()
	assert_true(trace._scenes.has("fire_dragon_cave"), "CONTROL: the case's cave is one the replay can build")
	var case := {"id": "occupied", "adapter": "save", "start": {"map": "fire_dragon_cave", "floor": 1, "tile": [9, 13], "switches": {}}}
	var ok: bool = await trace._save(case)
	assert_false(ok, "the replay refuses an occupied slot")
	assert_true(rec.failed.size() == 1 and str(rec.failed[0]).contains("already occupied"), "and says why: %s" % [rec.failed])
	assert_null(trace.vp, "before building a cave for it")
	trace.cleanup()
