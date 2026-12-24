extends GutTest

## After confirming a menu save slot, the player should hear a satisfying
## success chime. Pre-fix, _do_save played menu_select and then _close()
## immediately replaced it with menu_close on the same UI player, so a
## confirmed save was only the 60ms dismiss thud. Hover, the overwrite
## prompt opening, and a failed save must not play the success chime.

const SfxState := preload("res://test/unit/helpers/sfx_state.gd")
const SAVE_SCREEN := "res://src/ui/SaveScreen.gd"
const SUCCESS_KEY := "save_crystal_activate"
const SLOT := 91

var _saved_party: Array[Dictionary] = []
var _saved_battle_state: int = 0
var _saved_slot: int = 0


func before_each() -> void:
	_saved_party = GameState.player_party.duplicate(true)
	_saved_battle_state = BattleManager.current_state
	BattleManager.current_state = BattleManager.BattleState.INACTIVE
	_saved_slot = SaveSystem.current_save_slot
	_clear_streams()


func after_each() -> void:
	if SaveSystem.save_exists(SLOT):
		SaveSystem.delete_save(SLOT)
	SaveSystem.current_save_slot = _saved_slot
	GameState.player_party = _saved_party
	BattleManager.current_state = _saved_battle_state
	SfxState.release_streams()


func _clear_streams() -> void:
	SoundManager._sfx_cooldowns.erase(SUCCESS_KEY)
	SoundManager._sfx_cooldowns.erase("menu_select")
	SoundManager._sfx_cooldowns.erase("menu_move")
	SoundManager._sfx_cooldowns.erase("menu_error")
	SoundManager._sfx_cooldowns.erase("menu_close")
	SoundManager._sfx_suppressed_by_cooldown = false
	if SoundManager._ui_player:
		SoundManager._ui_player.stream = null
	if SoundManager._pickup_player:
		SoundManager._pickup_player.stream = null


func _file(key: String) -> String:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/sfx_manifest.json"))
	var sfx: Dictionary = (parsed as Dictionary).get("sfx", {}) if parsed is Dictionary else {}
	return str((sfx.get(key, {}) as Dictionary).get("file", ""))


func _heard(player: AudioStreamPlayer) -> String:
	if player == null or player.stream == null:
		return ""
	return str(player.stream.resource_path).trim_prefix("res://")


func _set_party(arr: Array) -> void:
	var typed: Array[Dictionary] = []
	for m in arr:
		typed.append(m)
	GameState.player_party = typed


func _living_party() -> Array:
	return [
		{"name": "Fighter", "job_id": "fighter", "is_alive": true, "current_hp": 40, "max_hp": 40},
		{"name": "Cleric", "job_id": "cleric", "is_alive": true, "current_hp": 28, "max_hp": 28},
	]


func _wiped_party() -> Array:
	return [
		{"name": "Fighter", "job_id": "fighter", "is_alive": false, "current_hp": 0},
		{"name": "Cleric", "job_id": "cleric", "is_alive": false, "current_hp": 0},
	]


func test_a_confirmed_menu_save_plays_the_success_chime() -> void:
	_set_party(_living_party())
	var screen = load(SAVE_SCREEN).new()
	add_child_autofree(screen)
	screen._do_save(SLOT)
	assert_true(SaveSystem.save_exists(SLOT), "CONTROL: the save must actually succeed")
	assert_eq(_heard(SoundManager._pickup_player), _file(SUCCESS_KEY),
		"a confirmed menu save must play save_crystal_activate where menu_close cannot replace it")
	assert_eq(_heard(SoundManager._ui_player), _file("menu_close"),
		"CONTROL: the screen still dismisses with menu_close — if that landed on the pickup voice, the chime would be gone")


func test_hovering_a_slot_does_not_play_the_success_chime() -> void:
	var screen = load(SAVE_SCREEN).new()
	add_child_autofree(screen)
	screen.selected_slot = 0
	screen._on_save_slot_hover(1)
	assert_eq(_heard(SoundManager._pickup_player), "",
		"hovering a slot must not play the save-success chime")
	assert_eq(_heard(SoundManager._ui_player), _file("menu_move"),
		"CONTROL: hover still plays the cursor move blip")


func test_opening_the_overwrite_prompt_does_not_play_the_success_chime() -> void:
	var screen = load(SAVE_SCREEN).new()
	add_child_autofree(screen)
	screen._show_overwrite_confirmation(0)
	assert_eq(_heard(SoundManager._pickup_player), "",
		"opening the overwrite prompt must not play the save-success chime")
	assert_eq(_heard(SoundManager._ui_player), _file("menu_select"),
		"CONTROL: the prompt still confirms it opened with menu_select")


func test_a_failed_menu_save_does_not_play_the_success_chime() -> void:
	_set_party(_wiped_party())
	var screen = load(SAVE_SCREEN).new()
	add_child_autofree(screen)
	screen._do_save(SLOT)
	assert_false(SaveSystem.save_exists(SLOT), "CONTROL: a wiped party must not write the slot")
	assert_eq(_heard(SoundManager._pickup_player), "",
		"a failed save must not play the save-success chime")
	assert_eq(_heard(SoundManager._ui_player), _file("menu_error"),
		"CONTROL: a refused save still plays the error sound")


func test_autosave_and_hotkey_quick_save_do_not_call_the_menu_payoff() -> void:
	var screen := FileAccess.get_file_as_string(SAVE_SCREEN)
	var savesystem := FileAccess.get_file_as_string("res://src/save/SaveSystem.gd")
	var gameloop := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	assert_true(screen.contains("play_ui_payoff.bind(\"%s\")" % SUCCESS_KEY),
		"the menu success path must stay on play_ui_payoff so menu_close cannot eat the chime")
	assert_false(savesystem.contains("play_ui_payoff"),
		"autosave / SaveSystem must not start playing the menu confirm chime")
	assert_false(gameloop.contains("play_ui_payoff"),
		"F2 quick-save must not start playing the menu confirm chime")
	assert_false(savesystem.contains(SUCCESS_KEY),
		"SaveSystem itself must not play the crystal chime")
