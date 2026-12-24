extends GutTest

## 2026-12-24: the engine copies user:// to the browser some 26-30 frames late, so a tab closed right after a change lost settings, autobattle scripts, autogrind rules and controls, not only saves.

const TMP := "user://web_keep_probe.json"


class Page extends RefCounted:
	var stored: Array = []
	var forgotten: Array = []

	func store(id, path, text) -> void:
		stored.append([id, path, text])

	func forget(path) -> void:
		forgotten.append(path)


var _page: Page
var _before: WebSaveStore


func before_each() -> void:
	_before = WebSaveStore.current
	_page = Page.new()
	WebSaveStore.current = WebSaveStore.new()
	WebSaveStore.current._js = _page


func after_each() -> void:
	WebSaveStore.current = _before
	DirAccess.remove_absolute(TMP)


func _handed(user_path: String) -> Array:
	return _page.stored.filter(func(s): return s[1] == ProjectSettings.globalize_path(user_path))


func test_scripts_and_grind_rules_are_handed_over_as_written() -> void:
	for script in ["res://src/autobattle/AutobattleSystem.gd", "res://src/autogrind/AutogrindSystem.gd"]:
		_page.stored.clear()
		var system = load(script).new()
		assert_true(system._write_json_atomic(TMP, {"rule": "défend ✓"}, "probe"), "FLOOR: %s writes" % script)
		assert_eq(_handed(TMP).size(), 1, "%s hands its file to the browser once" % script)
		if not _page.stored.is_empty():
			assert_eq(_page.stored[0][2], FileAccess.get_file_as_string(TMP), "with the text that is on disk")
		system.free()


func test_settings_are_handed_over() -> void:
	SaveSystem.save_settings()
	assert_eq(_handed(SaveSystem.SETTINGS_PATH).size(), 1, "a changed setting survives closing the tab")


## A grind stopped cleanly must not offer Resume on the next visit (cowir-deploy): its snapshot is stored at once now, so its removal must be too.
func test_a_finished_grind_leaves_no_snapshot_in_the_browser() -> void:
	var system = load("res://src/autogrind/AutogrindSystem.gd").new()
	assert_true(system._write_json_atomic(system.SNAPSHOT_PATH, {"probe": true}, "probe"), "FLOOR: a snapshot is written")
	assert_eq(_handed(system.SNAPSHOT_PATH).size(), 1, "FLOOR: and handed to the browser")
	system.clear_grind_snapshot()
	assert_eq(_page.forgotten, [ProjectSettings.globalize_path(system.SNAPSHOT_PATH)], "clearing it removes the browser's copy")
	system.free()


func test_an_unanswered_browser_does_not_pile_up() -> void:
	assert_true(WebSaveStore.current._waiting.is_empty(), "CONTROL: nothing waits yet")
	for i in 250:
		WebSaveStore.keep(SaveSystem.SETTINGS_PATH)
	assert_lte(WebSaveStore.current._waiting.size(), 100, "changes nobody answers for are dropped, oldest first")


func test_a_failed_write_hands_over_nothing() -> void:
	var system = load("res://src/autobattle/AutobattleSystem.gd").new()
	assert_false(system._write_json_atomic("user://no_such_folder_here/x.json", {}, "probe"), "CONTROL: this write fails")
	assert_eq(_page.stored, [], "so the browser keeps the previous file")
	system.free()


func test_a_real_disk_is_left_alone() -> void:
	WebSaveStore.current = null
	WebSaveStore.keep(TMP)
	assert_eq(_page.stored, [], "nothing to do where files are files")


func test_a_refusal_never_logs_the_contents() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/save/WebSaveStore.gd")
	var at := src.find("static func keep(")
	assert_gt(at, -1, "FLOOR: keep() is found")
	var body := src.substr(at, src.find("\n\n\n", at) - at)
	assert_true(body.contains("user_path.get_file(), why]"), "the warning names the file and the reason only: settings.json may hold a key")


## The other half: a deleted file must be taken out of the browser. Removals of a staging sibling are not player data.
const REMOVED_ON_PURPOSE := {"res://src/llm/VoiceCache.gd": "a sound cache: a returning clip is only a cache hit, and web builds have no voice server"}


func test_every_removal_of_player_data_reaches_the_browser() -> void:
	var files: Array = []
	_gd_files("res://src", files)
	var seen := 0
	var forgot: Array = []
	for path in files:
		var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var line: String = lines[i].strip_edges()
			if line.begins_with("#") or line.contains("staged") or not (line.contains("DirAccess.remove_absolute(") or line.contains("dir.remove(")):
				continue
			seen += 1
			var after: String = "\n".join(lines.slice(i, i + 4))
			if not REMOVED_ON_PURPOSE.has(path) and not after.contains("WebSaveStore.gone(") and not after.contains("web_saves.forget("):
				forgot.append("%s:%d %s" % [path, i + 1, line])
	assert_gte(seen, 3, "FLOOR: the removals are found (%d)" % seen)
	assert_eq(forgot, [], "a web player gets these back on the next visit")


## Every writer that moves a finished file into user:// must hand it over; a new one that forgets reds here.
const HANDED_ANOTHER_WAY := {"res://src/save/SaveSystem.gd": 1}  ## _write_save_file: _announce_saved stores it and waits for the answer


func _gd_files(dir: String, out: Array) -> void:
	for d in DirAccess.get_directories_at(dir):
		_gd_files(dir.path_join(d), out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))


func test_every_writer_of_player_data_hands_its_file_over() -> void:
	var files: Array = []
	_gd_files("res://src", files)
	var writers := 0
	var forgot: Array = []
	for path in files:
		var src: String = FileAccess.get_file_as_string(path)
		var moves: int = src.count("DirAccess.rename_absolute(")
		if moves == 0:
			continue
		writers += 1
		var kept: int = src.count("WebSaveStore.keep(") + int(HANDED_ANOTHER_WAY.get(path, 0))
		if kept != moves:
			forgot.append("%s moves %d file(s) into place and hands over %d" % [path, moves, kept])
	assert_gte(writers, 8, "FLOOR: the staged writers are found (%d)" % writers)
	assert_eq(forgot, [], "a web player loses these by closing the tab right after a change")
