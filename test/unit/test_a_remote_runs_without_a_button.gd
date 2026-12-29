extends GutTest

## Running is a held button, and a TV remote has none to hold: its player walked everywhere at the slowest pace unless they found
## "Dash: Always On". With only a remote the party runs, the row says so and can turn it off, and a pad still holds to run.

const PlayerScript := preload("res://src/exploration/OverworldPlayer.gd")
const PAD := {0: {"name": "Xbox Wireless Controller", "known": true}}

var _held: Array
const SETTINGS := "user://settings.json"
var _file_was: String = ""
var _flashes_was: bool


func before_each() -> void:
	_held = [KeyLabel.tv_remote, GameState.dash_always_on, GameState.remote_walks]
	_file_was = FileAccess.get_file_as_string(SETTINGS) if FileAccess.file_exists(SETTINGS) else ""
	_flashes_was = GameState.reduce_flashes
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {}
	GameState.dash_always_on = false
	GameState.remote_walks = false


func after_each() -> void:
	KeyLabel.tv_remote = _held[0]
	GameState.dash_always_on = _held[1]
	GameState.remote_walks = _held[2]
	GameState.reduce_flashes = _flashes_was
	if _file_was != "":
		_write_text(_file_was)
	elif FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	RealPads.fake_devices = null


func _write_text(text: String) -> void:
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _pace() -> float:
	var player := PlayerScript.new()
	add_child_autofree(player)
	return player._dash_multiplier()


func test_a_bare_remote_runs() -> void:
	assert_eq(_pace(), PlayerScript.DASH_MULTIPLIER)
	RealPads.fake_devices = PAD
	assert_eq(_pace(), 1.0, "a pad on the TV holds its button")
	KeyLabel.tv_remote = false
	RealPads.fake_devices = {}
	assert_eq(_pace(), 1.0, "and so does a keyboard")


func test_it_can_be_turned_off_and_a_pad_never_notices() -> void:
	GameState.set_runs_without_holding(false)
	assert_eq(_pace(), 1.0, "the player chose to walk")
	GameState.set_runs_without_holding(true)
	assert_eq(_pace(), PlayerScript.DASH_MULTIPLIER)
	assert_false(GameState.dash_always_on, "the pad's own setting is untouched")
	GameState.dash_always_on = true
	GameState.set_runs_without_holding(false)
	assert_eq(_pace(), 1.0, "Off means off, whatever was set before")


func test_the_settings_row_shows_what_is_true() -> void:
	for walks in [false, true]:
		GameState.remote_walks = walks
		var menu = load("res://src/ui/SettingsMenu.gd").new()
		menu.size = Vector2(1280, 720)
		add_child_autofree(menu)
		await wait_process_frames(2)
		assert_eq(menu.dash_always_on, not walks)


func test_the_choice_is_kept() -> void:
	GameState.remote_walks = true
	SaveSystem.save_settings()
	GameState.remote_walks = false
	SaveSystem.load_settings()
	assert_true(GameState.remote_walks, "Off survives a restart")


## Every settings file written before .944 has no such key, and a damaged one may hold anything (cowir-deploy 40421).
func test_an_older_settings_file_loads_as_it_did() -> void:
	SaveSystem.save_settings()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS))
	assert_true(saved.has("remote_walks"), "CONTROL: a file written now has it")
	var was_flashes: bool = GameState.reduce_flashes
	saved.erase("remote_walks")
	saved["reduce_flashes"] = not was_flashes
	_write(saved)
	GameState.remote_walks = true
	SaveSystem.load_settings()
	assert_false(GameState.remote_walks, "no key: a remote runs, as the new default says")
	assert_eq(GameState.reduce_flashes, not was_flashes, "and the rest of the file is still read")
	for odd in ["loud", 7, null, {"a": 1}]:
		saved["remote_walks"] = odd
		saved["reduce_flashes"] = was_flashes
		_write(saved)
		SaveSystem.load_settings()
		assert_false(GameState.remote_walks, "a damaged value (%s) reads as running" % str(odd))
		assert_eq(GameState.reduce_flashes, was_flashes, "and still loads the rest")


func _write(settings: Dictionary) -> void:
	var f := FileAccess.open(SETTINGS, FileAccess.WRITE)
	f.store_string(JSON.stringify(settings))
	f.close()
