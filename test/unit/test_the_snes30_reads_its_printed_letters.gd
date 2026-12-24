extends GutTest

## struktured plays the TV with an 8BitDo SNES30 over Bluetooth. It sends the PRINTED letter and Android reads letters as
## positions, so A arrived as south and X as west: Confirm/Back were swapped, and Y opened the field menu. His log shows
## Confirm on button 1 at 17:00 and on button 0 by 19:44, so Nintendo Mode had been turned off to get A back.

const Mappings := preload("res://src/input/ControllerMappings.gd")
const NAME := "8Bitdo SNES30 GamePad"
## Android's KEYCODE_BUTTON_* as Godot 4.4.1 hands them over, and the pad's letters on them (grokbot's key log).
const SENT := {"A": 0, "B": 1, "X": 2, "Y": 3, "Select": 4, "Start": 6, "L": 9, "R": 10}
const SDL := {"a": JOY_BUTTON_A, "b": JOY_BUTTON_B, "x": JOY_BUTTON_X, "y": JOY_BUTTON_Y, "back": JOY_BUTTON_BACK,
	"start": JOY_BUTTON_START, "leftshoulder": JOY_BUTTON_LEFT_SHOULDER, "rightshoulder": JOY_BUTTON_RIGHT_SHOULDER}

var _was: bool
var _mode: bool
var _settled: bool
var _chosen: bool
var _had_config: bool
var _config: String


func before_each() -> void:
	_was = KeyLabel.tv_remote
	_mode = InputProfileManager.nintendo_mode
	_settled = InputProfileManager._label_pad_settled
	_chosen = InputProfileManager.profile_chosen_by_user
	_had_config = FileAccess.file_exists(InputProfileManager.CONFIG_PATH)
	_config = FileAccess.get_file_as_string(InputProfileManager.CONFIG_PATH) if _had_config else ""
	KeyLabel.tv_remote = true
	InputProfileManager._label_pad_settled = false
	RealPads.fake_devices = {0: {"name": NAME, "known": true}}
	RealPads._proven.clear()


func after_each() -> void:
	RealPads.fake_devices = null
	RealPads._proven.clear()
	KeyLabel.tv_remote = _was
	InputProfileManager.nintendo_mode = _mode
	InputProfileManager._label_pad_settled = _settled
	InputProfileManager.profile_chosen_by_user = _chosen
	InputProfileManager.apply_profile(InputProfileManager.active_profile)
	if _had_config:
		var f := FileAccess.open(InputProfileManager.CONFIG_PATH, FileAccess.WRITE)
		f.store_string(_config)
		f.close()
	elif FileAccess.file_exists(InputProfileManager.CONFIG_PATH):
		DirAccess.remove_absolute(InputProfileManager.CONFIG_PATH)


func _mapping() -> String:
	return Mappings.ANDROID_MAPPINGS[0]


## {raw button: Godot button} as the mapping string says.
func _raw_to_godot() -> Dictionary:
	var out := {}
	for part in _mapping().split(","):
		var kv := part.split(":")
		if kv.size() == 2 and SDL.has(kv[0]) and kv[1].begins_with("b"):
			out[int(kv[1].substr(1))] = SDL[kv[0]]
	return out


func test_the_mapping_is_keyed_the_way_android_names_a_pad() -> void:
	var m = Mappings.new()
	assert_true(m.is_wellformed(_mapping()))
	assert_eq(m.guid_of(_mapping()), NAME.substr(0, 16).to_utf8_buffer().hex_encode())
	assert_eq("virtual-search".to_utf8_buffer().hex_encode(), "7669727475616c2d736561726368", "CONTROL: the guid the TV logged for that name")
	assert_true(_mapping().contains("platform:Android"))
	assert_false(m.MAPPINGS.has(_mapping()), "and it is not among the Linux ones")
	m.free()


func test_each_printed_letter_does_its_nintendo_job() -> void:
	var map := _raw_to_godot()
	InputProfileManager.nintendo_mode = true
	for row in [["A", "ui_accept"], ["B", "ui_cancel"], ["X", "ui_field_menu"], ["Y", "dash"], ["Y", "ability_zoom"],
			["Select", "battle_toggle_auto"], ["Start", "ui_menu"], ["L", "battle_defer"], ["R", "battle_advance"]]:
		var sent: int = SENT[row[0]]
		assert_true(map.has(sent), "%s is mapped" % row[0])
		assert_has(InputProfileManager._pad_indices_for(row[1]), map.get(sent, -1), "printed %s is %s" % row)
	assert_false(InputProfileManager._pad_indices_for("ui_accept").has(SENT["A"]), "CONTROL: unmapped, A did not confirm")


func test_the_captions_name_the_printed_letters() -> void:
	InputProfileManager.nintendo_mode = true
	assert_eq(InputProfileManager.hint_for_action("ui_accept"), "Ⓐ")
	assert_eq(InputProfileManager.hint_for_action("ui_cancel"), "Ⓑ")
	assert_eq(InputProfileManager.hint_for_action("ui_field_menu"), "Ⓧ")


func _press() -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = JOY_BUTTON_B
	ev.pressed = true
	InputProfileManager._on_window_input(ev)


func test_the_workaround_is_undone_once_and_a_later_choice_stands() -> void:
	InputProfileManager.set_nintendo_mode(false)
	_press()
	assert_true(InputProfileManager.nintendo_mode, "Nintendo Mode off was how A was made to confirm; the mapping does that now")
	InputProfileManager.set_nintendo_mode(false)
	_press()
	assert_false(InputProfileManager.nintendo_mode, "turned off again, it is a choice")
	InputProfileManager._label_pad_settled = false
	InputProfileManager.load_config()
	assert_true(InputProfileManager._label_pad_settled, "and the next launch remembers it was settled")
	_press()
	assert_false(InputProfileManager.nintendo_mode, "so it stays off")


func test_other_pads_and_a_desktop_keep_their_setting() -> void:
	InputProfileManager.set_nintendo_mode(false)
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	_press()
	assert_false(InputProfileManager.nintendo_mode, "another pad on the TV")
	RealPads.fake_devices = {0: {"name": NAME, "known": true}}
	KeyLabel.tv_remote = false
	_press()
	assert_false(InputProfileManager.nintendo_mode, "the same pad on a desktop, where SDL already knows it")
