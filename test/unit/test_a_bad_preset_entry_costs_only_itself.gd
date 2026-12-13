extends GutTest

## AutogrindUI._load_custom_presets assigned the parsed array straight to _custom_presets. The file is user-editable
## (the loader's own warnings say so), and one entry that is not a preset dictionary reached preset.get() in
## _build_status_panel, which aborted the panel build: the console opened with no status panel at all. A file with
## more than MAX_CUSTOM_PRESETS entries listed slots [10]+ that no number key loads. Each entry is now checked on load.

const UI := "res://src/ui/autogrind/AutogrindUI.gd"

var _ag_persist: bool = false


func before_each() -> void:
	_ag_persist = AutogrindSystem._test_disable_persistence
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true


func after_each() -> void:
	AutogrindSystem._test_disable_persistence = _ag_persist


func _ui() -> Control:
	var ui: Control = load(UI).new()
	autofree(ui)
	return ui


func _preset(name: String) -> Dictionary:
	return {"name": name, "rules": [{"conditions": [], "actions": []}], "ludicrous": false, "permadeath": false}


func test_the_floor_names_what_this_file_drives() -> void:
	var methods: Array = (load(UI) as GDScript).get_script_method_list().map(func(m): return str(m["name"]))
	for f in ["_presets_from_json", "_keep_dropped_presets_copy", "_build_status_panel"]:
		assert_has(methods, f, "AutogrindUI.%s must exist" % f)
	assert_gt(int((load(UI) as GDScript).get_script_constant_map().get("MAX_CUSTOM_PRESETS", 0)), 0, "MAX_CUSTOM_PRESETS must exist")


func test_a_bad_entry_is_skipped_and_the_good_ones_load() -> void:
	var ui := _ui()
	var kept: Array = ui._presets_from_json([_preset("Alpha"), "junk", 7, {"name": "No rules"}, {"name": "Bad rules", "rules": "x"}, _preset("Beta")])
	assert_eq(kept.size(), 2, "only the two real presets load: %s" % [kept])
	if kept.size() == 2:
		assert_eq(str(kept[0]["name"]), "Alpha", "in file order")
		assert_eq(str(kept[1]["name"]), "Beta", "in file order")


func test_a_file_over_the_cap_loads_only_what_a_key_can_reach() -> void:
	var cap: int = int((load(UI) as GDScript).get_script_constant_map().get("MAX_CUSTOM_PRESETS", 0))
	var data: Array = []
	for i in cap + 2:
		data.append(_preset("P%d" % i))
	var kept: Array = _ui()._presets_from_json(data)
	assert_eq(kept.size(), cap, "a file of %d presets loads the %d the number keys reach" % [cap + 2, cap])


func test_a_name_that_is_not_text_becomes_text() -> void:
	var p := _preset("x")
	p["name"] = 42
	var kept: Array = _ui()._presets_from_json([p])
	assert_eq(kept.size(), 1, "CONTROL: the preset itself is fine")
	if kept.size() == 1:
		assert_eq(typeof(kept[0]["name"]), TYPE_STRING, "its name is drawn as text")


func test_the_status_panel_builds_from_a_file_with_a_bad_entry() -> void:
	var ui := _ui()
	ui.set("_custom_presets", ui._presets_from_json([_preset("Alpha"), "junk", _preset("Beta")]))
	var panel: Control = ui._build_status_panel(Vector2(424, 600))
	assert_not_null(panel, "the panel is built, not aborted")
	if panel == null:
		return
	autofree(panel)
	var texts: Array = []
	var stack: Array = [panel]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label:
			texts.append((n as Label).text)
		stack.append_array(n.get_children())
	assert_has(texts, "BATTLE LOG", "the panel reaches its last section, past the presets list")
	assert_eq(texts.filter(func(t): return str(t).contains("Alpha") or str(t).contains("Beta")).size(), 2, "both real presets are listed: %s" % [texts])


## The next save writes only the kept presets (cowir-adhoc 33193), so a load that drops entries keeps every entry beside it.
func test_a_load_that_drops_entries_keeps_the_original_file() -> void:
	var path := "user://test_a_bad_preset_entry_%d.json" % OS.get_process_id()
	var entries: Array = [_preset("Alpha"), "junk"]
	assert_eq(_ui()._keep_dropped_presets_copy(entries, path), "", "CONTROL: with persistence off (every test) nothing is written")
	AutogrindSystem._test_disable_persistence = false
	var kept_at: String = _ui()._keep_dropped_presets_copy(entries, path)
	AutogrindSystem._test_disable_persistence = true
	assert_eq(kept_at, path + ".dropped", "the copy sits beside the presets file and says what it is")
	var back: Variant = JSON.parse_string(FileAccess.get_file_as_string(kept_at))
	assert_eq(back, JSON.parse_string(JSON.stringify(entries)), "and holds every entry the file had, junk included")
	if kept_at != "":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(kept_at))
	assert_false(FileAccess.file_exists(path), "CONTROL: the presets path itself was never written")
