extends GutTest

## struktured, demo-ready: the Debug Log overlay used to default on, covering the turn-order
## panel with dev text. It is now off unless the player turns it on, including a settings.json
## that never mentions the key.

const SETTINGS := "res://src/ui/SettingsMenu.gd"
const SETTINGS_PATH := "user://settings.json"
const BS := preload("res://src/battle/BattleScene.gd")

var _backup: PackedByteArray = PackedByteArray()
var _had_file := false
var _saved_flag := false
var _saved_overlay := false
var _saved_speed_index := 0
var _saved_default_speed: float = 0.0


func before_each() -> void:
	_backup = FileAccess.get_file_as_bytes(SETTINGS_PATH)
	_had_file = not _backup.is_empty()
	_saved_flag = bool(GameState.debug_log_enabled)
	_saved_overlay = bool(DebugLogOverlay._enabled) if DebugLogOverlay else false
	_saved_speed_index = BS._battle_speed_index
	_saved_default_speed = GameState.default_battle_speed
	GameState.debug_log_enabled = false
	if DebugLogOverlay and DebugLogOverlay.has_method("set_enabled"):
		DebugLogOverlay.set_enabled(false)


func after_each() -> void:
	if _had_file:
		if FileAccess.get_file_as_bytes(SETTINGS_PATH) != _backup:
			var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
			if f != null:
				f.store_buffer(_backup)
				f.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)
	GameState.debug_log_enabled = _saved_flag
	if DebugLogOverlay and DebugLogOverlay.has_method("set_enabled"):
		DebugLogOverlay.set_enabled(_saved_overlay)
	BS._battle_speed_index = _saved_speed_index
	GameState.default_battle_speed = _saved_default_speed


func test_a_fresh_game_state_leaves_the_overlay_off() -> void:
	var fresh = load("res://src/meta/GameState.gd").new()
	assert_false(bool(fresh.debug_log_enabled), "a new GameState must leave Debug Log off")
	fresh.free()


func test_the_settings_row_and_overlay_also_default_off() -> void:
	var menu = load(SETTINGS).new()
	assert_false(bool(menu.debug_log_enabled), "SettingsMenu's own default must be off before it copies GameState")
	menu.free()
	var overlay = load("res://src/ui/DebugLogOverlay.gd").new()
	assert_false(bool(overlay._enabled), "the overlay must not paint itself on before _ready reads GameState")
	overlay.free()


func test_a_settings_file_without_the_key_stays_off_and_an_explicit_value_survives() -> void:
	GameState.debug_log_enabled = true
	if DebugLogOverlay and DebugLogOverlay.has_method("set_enabled"):
		DebugLogOverlay.set_enabled(true)
	_write_settings({})
	SaveSystem.load_settings()
	assert_false(GameState.debug_log_enabled, "a settings file with no key must load as off")
	assert_false(bool(DebugLogOverlay._enabled), "and the overlay must follow")
	_write_settings({"debug_log_enabled": true})
	SaveSystem.load_settings()
	assert_true(GameState.debug_log_enabled, "an explicit true must load as on")
	assert_true(bool(DebugLogOverlay._enabled), "and the overlay must turn on")
	GameState.debug_log_enabled = true
	_write_settings({"debug_log_enabled": false})
	SaveSystem.load_settings()
	assert_false(GameState.debug_log_enabled, "an explicit false must stay off")
	assert_false(bool(DebugLogOverlay._enabled), "and the overlay must stay off")


func test_the_settings_row_still_turns_it_on() -> void:
	GameState.debug_log_enabled = false
	if DebugLogOverlay and DebugLogOverlay.has_method("set_enabled"):
		DebugLogOverlay.set_enabled(false)
	var menu = load(SETTINGS).new()
	add_child_autofree(menu)
	var idx := _settings_row(menu, "debug_log")
	assert_gt(idx, -1, "Settings must offer Debug Log")
	assert_false(menu.debug_log_enabled, "the row starts off")
	menu.selected_index = idx
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	menu._input(accept)
	assert_true(menu.debug_log_enabled, "Confirm still toggles the row on")
	assert_true(GameState.debug_log_enabled, "and writes the choice onto GameState")
	assert_true(bool(DebugLogOverlay._enabled), "and the overlay turns on")
	menu._input(accept)
	assert_false(menu.debug_log_enabled, "Confirm still toggles the row back off")
	assert_false(GameState.debug_log_enabled, "and persists that too")
	assert_false(bool(DebugLogOverlay._enabled), "and the overlay turns off")


func _settings_row(menu, id: String) -> int:
	for i in menu._settings_items.size():
		if str(menu._settings_items[i].get("id", "")) == id:
			return i
	return -1


func _write_settings(extra: Dictionary) -> void:
	var body := {
		"speed_scale_v2": true,
		"speed_scale_v3": true,
		"speed_scale_v4": true,
		"battle_speed_index": _saved_speed_index,
		"default_battle_speed": _saved_default_speed,
	}
	for key in extra.keys():
		body[key] = extra[key]
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	assert_not_null(f, "the fixture write must succeed")
	if f == null:
		return
	f.store_string(JSON.stringify(body))
	f.close()
