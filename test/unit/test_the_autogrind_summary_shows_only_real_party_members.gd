extends GutTest

## 2026-12-01, moonshot: struktured's AUTOGRIND COMPLETE screen showed PERMADEAD  TestChar0.
## user://autogrind/permadead.json still held that fixture (mtime 2026-06-20) from a suite run
## that wrote test party names into the live save. The isolation flag stopped later overwrites
## but nothing scrubbed the leftover name on load or at the summary. Real fallen members (Bard,
## etc.) must still appear; test-prefixed names must not.

const GdSource := preload("res://test/unit/helpers/gd_source.gd")

const RUNTIME_DIRS := ["res://src/autogrind", "res://src/ui/autogrind"]
## Quoted fixture names that must not live in runtime sources (comments already stripped).
## The filter itself may mention the prefix "test"; it must not hardcode TestChar0 as data.
const FIXTURE_LITERALS := ["TestChar0", "TestChar1", "TestGhostChar", "TestChar"]


func _build_summary(stats: Dictionary) -> Control:
	var s = load("res://src/ui/autogrind/AutogrindSummary.gd").new()
	add_child_autofree(s)
	s.setup(stats, "HP threshold reached (20%)")
	await wait_frames(3)
	return s


func _joined_labels(s: Control) -> String:
	var texts: PackedStringArray = []
	for l in s.find_children("*", "Label", true, false):
		texts.append(l.text)
	return "\n".join(texts)


func test_the_summary_keeps_a_real_fallen_member_and_hides_testchar0() -> void:
	var s: Control = await _build_summary({
		"battles_won": 8, "total_exp": 400, "total_gold": 300, "elapsed_seconds": 120.0,
		"permadead": ["TestChar0", "Bard", "testGhost"],
	})
	var joined := _joined_labels(s)
	assert_string_contains(joined, "PERMADEAD", "a real fallen member must keep the PERMADEAD row")
	assert_string_contains(joined, "Bard", "Bard is a real party member and must remain listed")
	assert_false(joined.contains("TestChar0"), "TestChar0 must not appear on the summary")
	assert_false(joined.contains("testGhost"), "test-prefixed fixture names must not appear")
	assert_false(joined.contains("TestChar"), "no test-prefixed name residue on the summary")


func test_the_summary_omits_the_permadead_row_when_only_fixtures_remain() -> void:
	var s: Control = await _build_summary({
		"battles_won": 8, "total_exp": 400, "total_gold": 300, "elapsed_seconds": 120.0,
		"permadead": ["TestChar0"],
	})
	var joined := _joined_labels(s)
	assert_false(joined.contains("PERMADEAD"), "an empty real list must not show a PERMADEAD row")
	assert_false(joined.contains("TestChar0"), "TestChar0 must not appear when it is the only name")


func test_load_drops_fixture_names_and_keeps_real_ones() -> void:
	var system: Node = preload("res://src/autogrind/AutogrindSystem.gd").new()
	add_child_autofree(system)
	system._test_disable_persistence = true
	system.permadead_characters.clear()
	# Same ingest path _load_permadead_characters uses, without touching user://.
	for n in AutogrindSystem.filter_runtime_character_names(["TestChar0", "Bard", "TestGhostChar", "Cleric", "Bard"]):
		if n not in system.permadead_characters:
			system.permadead_characters.append(n)
	assert_eq(system.permadead_characters.size(), 2, "exactly the two real names remain")
	assert_eq(system.permadead_characters[0], "Bard")
	assert_eq(system.permadead_characters[1], "Cleric")
	assert_eq(system.runtime_permadead_names().size(), 2)
	assert_eq(system.runtime_permadead_names()[0], "Bard")
	assert_eq(system.runtime_permadead_names()[1], "Cleric")


func test_filter_recognizes_test_prefixed_names_only() -> void:
	assert_true(AutogrindSystem.is_fixture_character_name("TestChar0"), "TestChar0 is a fixture")
	assert_true(AutogrindSystem.is_fixture_character_name("  testghost  "), "prefix check is case-insensitive and trimmed")
	assert_false(AutogrindSystem.is_fixture_character_name("Bard"), "Bard is a real party member")
	assert_false(AutogrindSystem.is_fixture_character_name("Fighter"), "Fighter is a real party member")
	assert_false(AutogrindSystem.is_fixture_character_name("Snary"), "companions are real party members")
	assert_false(AutogrindSystem.is_fixture_character_name(""), "empty is not a fixture name to classify")


func test_save_writes_only_real_names() -> void:
	## run_tests.sh sandboxes user://; still snapshot/restore so a shared sandbox file is unchanged.
	var system: Node = preload("res://src/autogrind/AutogrindSystem.gd").new()
	add_child_autofree(system)
	system._test_disable_persistence = false
	var path := "user://autogrind/permadead.json"
	var pre_existed := FileAccess.file_exists(path)
	var pre_bytes := FileAccess.get_file_as_bytes(path) if pre_existed else PackedByteArray()
	system.permadead_characters.clear()
	system.permadead_characters.append("TestChar0")
	system.permadead_characters.append("Bard")
	system._save_permadead_characters()
	assert_true(FileAccess.file_exists(path), "CONTROL: a production save must write the file")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "permadead.json must be an object")
	var names: Array = (parsed as Dictionary).get("permadead", [])
	assert_eq(names.size(), 1, "a save must persist only the real name")
	assert_eq(str(names[0]), "Bard", "a save must persist Bard and drop TestChar0")
	# Restore whatever the sandbox had so later tests see the pre-call file.
	if pre_existed:
		var restore := FileAccess.open(path, FileAccess.WRITE)
		restore.store_buffer(pre_bytes)
		restore.close()
	else:
		DirAccess.remove_absolute(path)


func test_runtime_sources_do_not_embed_fixture_character_names() -> void:
	var hits: Array = []
	var stack: Array = RUNTIME_DIRS.duplicate()
	while not stack.is_empty():
		var d: String = str(stack.pop_back())
		for sub in DirAccess.get_directories_at(d):
			stack.append("%s/%s" % [d, sub])
		for f in DirAccess.get_files_at(d):
			if not str(f).ends_with(".gd"):
				continue
			var path: String = "%s/%s" % [d, f]
			var code: String = GdSource.strip_comments(GdSource.code_of(path))
			for lit in FIXTURE_LITERALS:
				var needle: String = "\"%s\"" % lit
				if needle in code:
					hits.append("%s contains %s" % [path, needle])
	assert_eq(hits, [], "runtime autogrind sources must not embed test-prefixed character names: %s" % [hits])
