extends GutTest

## Left/Right on a Settings ladder row (encounter rate, volumes, speeds, Text Size) clamps at either end, and every one played menu_move when it stood still.
## They now share MenuPaging.play_step_cue: a step that moved plays menu_move, one at the end plays menu_error. Read through cooldown stamps, whose CONTROL is the first arm.

const SETTINGS_PATH := "user://settings.json"
const SettingsMenuScript := preload("res://src/ui/SettingsMenu.gd")
const SfxState := preload("res://test/unit/helpers/sfx_state.gd")
const GdSource := preload("res://test/unit/helpers/gd_source.gd")

var _settings_backup: PackedByteArray = PackedByteArray()
var _had_settings: bool = false
var _orig_rate: float = 1.0


func before_each() -> void:
	_settings_backup = FileAccess.get_file_as_bytes(SETTINGS_PATH)
	_had_settings = not _settings_backup.is_empty()
	_orig_rate = GameState.encounter_rate_multiplier
	SoundManager._sfx_cooldowns.clear()


func after_each() -> void:
	GameState.encounter_rate_multiplier = _orig_rate
	if _had_settings:
		if FileAccess.get_file_as_bytes(SETTINGS_PATH) != _settings_backup:
			var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
			if f != null:
				f.store_buffer(_settings_backup)
				f.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)
	SoundManager._sfx_cooldowns.clear()
	SoundManager._sfx_suppressed_by_cooldown = false
	SfxState.release_streams()


func _stamped(key: String) -> bool:
	return SoundManager._sfx_cooldowns.has(key)


## The menu with the cursor on the encounter-rate row at preset `at`.
func _menu_on_encounter(at: int) -> Node:
	var menu: Node = SettingsMenuScript.new()
	add_child_autofree(menu)
	await get_tree().process_frame
	var row := -1
	for i in (menu._settings_items as Array).size():
		if str(menu._settings_items[i].get("id", "")) == "encounter_rate":
			row = i
	assert_gte(row, 0, "CONTROL: Settings has an encounter-rate row")
	menu.selected_index = maxi(row, 0)
	menu.encounter_preset_index = at
	SoundManager._sfx_cooldowns.clear()
	return menu


func test_the_cue_oracle_can_see_a_cue() -> void:
	assert_false(_stamped("menu_error"), "FLOOR: the stamp table starts clean")
	SoundManager.play_ui("menu_error")
	assert_true(_stamped("menu_error"), "CONTROL: play_ui leaves a stamp, or every arm here measures nothing")


func test_a_step_inside_the_ladder_still_moves_and_clicks() -> void:
	var menu: Node = await _menu_on_encounter(1)
	menu._adjust_setting(1)
	assert_eq(int(menu.encounter_preset_index), 2, "CONTROL: Right moved one preset")
	assert_true(_stamped("menu_move"), "a step that moved must still play menu_move")
	assert_false(_stamped("menu_error"), "a step that moved must not play the refusal")


func test_a_step_past_either_end_is_refused() -> void:
	var top: int = SettingsMenuScript.ENCOUNTER_PRESETS.size() - 1
	var menu: Node = await _menu_on_encounter(0)
	menu._adjust_setting(-1)
	assert_eq(int(menu.encounter_preset_index), 0, "Left at the lowest preset stayed there")
	assert_false(_stamped("menu_move"), "Left at the lowest preset moved nothing and still played menu_move")
	assert_true(_stamped("menu_error"), "Left at the lowest preset was not refused")
	var menu2: Node = await _menu_on_encounter(top)
	menu2._adjust_setting(1)
	assert_eq(int(menu2.encounter_preset_index), top, "Right at the highest preset stayed there")
	assert_false(_stamped("menu_move"), "Right at the highest preset moved nothing and still played menu_move")
	assert_true(_stamped("menu_error"), "Right at the highest preset was not refused")


## DERIVED: every ladder row in _adjust_setting clamps `<x> + delta` and must hand both sides to play_step_cue.
func test_every_clamped_settings_row_uses_the_shared_cue() -> void:
	var code: String = GdSource.code_of("res://src/ui/SettingsMenu.gd")
	var re := RegEx.new()
	re.compile("(\\w+) = clampi\\(\\1 \\+ delta,")
	var rows: Array = []
	var offenders: Array = []
	for m in re.search_all(code):
		var name := m.get_string(1)
		rows.append(name)
		if not code.substr(m.get_start(), 600).contains("play_step_cue(%s_was, %s)" % [name, name]):
			offenders.append(name)
	assert_gte(rows.size(), 6, "CONTROL: the scan finds the ladder rows, got %s" % [rows])
	assert_eq(offenders, [], "these Settings rows clamp a step without MenuPaging.play_step_cue, so a step at the end still sounds like a move: %s" % [offenders])
