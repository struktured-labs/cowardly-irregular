extends GutTest

## Party Chat opened on L or a mouse click only, so a TV remote could never see one, and the chip told it to press L.
## How to Play listed twenty keyboard keys there. The field menu now has a row, and the page says what a remote does.

const CHAT := "world1_chapter2"
const Chip := preload("res://src/ui/PartyChatIndicator.gd")

var _was: bool
var _held_flags: Dictionary = {}
var _held_constants: Dictionary = {}


func before_each() -> void:
	assert_true(RealPads.none(), "PRECONDITION: no pad attached")
	_was = KeyLabel.tv_remote
	_held_flags = GameState.story_flags.duplicate(true)
	_held_constants = GameState.game_constants.duplicate(true)
	for id in PartyChatSystem.REGISTRY:
		for flag in PartyChatSystem.REGISTRY[id].get("unlock", []):
			GameState.game_constants.erase(flag)
			GameState.story_flags.erase(flag)
	KeyLabel.tv_remote = true


func after_each() -> void:
	KeyLabel.tv_remote = _was
	GameState.story_flags = _held_flags
	GameState.game_constants = _held_constants
	InputLockManager.pop_all()
	SoundManager.stop_music()


func _unlock_a_chat() -> void:
	for flag in PartyChatSystem.REGISTRY[CHAT]["unlock"]:
		GameState.game_constants[flag] = true
	GameState.game_constants.erase("party_chat_viewed_" + CHAT)
	assert_true(PartyChatSystem.has_available_chats(), "CONTROL: %s is available" % CHAT)


func _row_ids() -> Array:
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	add_child_autofree(menu)
	menu.setup([])
	return menu._menu_options.map(func(o): return o["id"])


func test_the_row_is_there_only_for_a_remote_with_a_chat_waiting() -> void:
	assert_false(PartyChatSystem.has_available_chats(), "PRECONDITION: nothing unlocked")
	assert_does_not_have(_row_ids(), "party_chat", "no chat, no row")
	_unlock_a_chat()
	assert_has(_row_ids(), "party_chat")
	KeyLabel.tv_remote = false
	assert_does_not_have(_row_ids(), "party_chat", "a keyboard has L, so its menu is unchanged")


class Field extends Node:
	var paused := false
	func pause() -> void:
		paused = true
	func resume() -> void:
		paused = false


func test_choosing_the_row_opens_party_chat_with_the_field_paused() -> void:
	_unlock_a_chat()
	var gl = load("res://src/GameLoop.gd").new()
	add_child_autofree(gl)
	var field := Field.new()
	add_child_autofree(field)
	gl._exploration_scene = field
	gl._current_map_id = "overworld"
	gl.current_state = gl.LoopState.EXPLORATION
	gl._create_party()
	gl._open_overworld_menu()
	await wait_frames(3)
	var menu = gl._overworld_menu
	assert_true(field.paused, "CONTROL: the menu pauses the field")
	menu._handle_menu_action("party_chat")
	await wait_frames(3)
	assert_true(gl._party_chat_menu != null and is_instance_valid(gl._party_chat_menu), "Party Chat is up")
	assert_true(gl._overworld_menu == null or not is_instance_valid(gl._overworld_menu), "the field menu is gone")
	assert_true(field.paused, "and the field is still paused under it")
	gl._on_party_chat_closed("")
	assert_false(field.paused, "closing it gives the field back")


func test_the_chip_points_at_the_menu() -> void:
	assert_eq(Chip.text_for(2), "💬 Party Chat (2) in the menu")
	KeyLabel.tv_remote = false
	assert_string_contains(Chip.text_for(2), "L  Party Chat (2)", "CONTROL: a keyboard is told L")


func test_how_to_play_names_only_what_a_remote_has() -> void:
	var text := HowToPlayOverlay.build_text()
	for token in ["OK", "Back", Win98Menu.REMOTE_ADVANCE, AbilityZoom.REMOTE_HINT, "Party Chat", "Dash: Always On"]:
		assert_string_contains(text, token)
	for key in ["F1", "F2", "F5", "Shoulder", "Stick", "Keyboard", "Escape", " face"]:
		assert_false(text.contains(key), "'%s' is not on a remote" % key)
	var page := HowToPlayOverlay.new()
	add_child_autofree(page)
	assert_true(page._content_text().contains("Back to close"))
	KeyLabel.tv_remote = false
	assert_string_contains(HowToPlayOverlay.build_text(), "Quick Save", "CONTROL: a keyboard gets the full reference")


## The page sends the player to these rows, so they have to exist under these names.
func test_the_rows_the_page_names_exist() -> void:
	var labels: Array = load("res://src/ui/OverworldMenu.gd").BASE_MENU_OPTIONS.map(func(o): return o["label"])
	for label in ["Auto-Heal", "Auto Rules", "Autogrind", "Settings"]:
		assert_has(labels, label)
	assert_string_contains(FileAccess.get_file_as_string("res://src/ui/SettingsMenu.gd"), '"Dash: Always On"')
	var battle := FileAccess.get_file_as_string("res://src/battle/BattleCommandMenu.gd")
	for row in ['"label": "Defer"', '"label": "Auto: this turn"', '"Formation: %s"', '"Speed: %s"']:
		assert_string_contains(battle, row)
	assert_string_contains(BattleCommandMenu.formation_label(false), "Formation: ")
