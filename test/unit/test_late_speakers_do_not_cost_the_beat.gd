extends GutTest

## A TV plays sound late and the engine cannot measure it, so a press right on the beat you HEAR came in after the window.
## Settings has a Sound Delay for that. It moves the judgement of a press and nothing else.

const SETTINGS_PATH := "user://settings.json"
const Menu := preload("res://src/ui/SettingsMenu.gd")
const SONG := "__beat_120"

var _was_delay: int
var _was_file: PackedByteArray


func before_each() -> void:
	_was_delay = GameState.sound_delay_ms
	_was_file = FileAccess.get_file_as_bytes(SETTINGS_PATH)
	MusicMechanics.enabled_override = 1
	MusicRhythm.reset_for_tests()
	MusicRhythm.tracks()[SONG] = {"bpm": 120.0, "offset_ms": 0, "beats_per_bar": 4, "downbeat_confidence": 0.1}


func after_each() -> void:
	GameState.sound_delay_ms = _was_delay
	MusicMechanics.enabled_override = -1
	MusicRhythm.reset_for_tests()
	if not _was_file.is_empty():
		var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
		if f != null:
			f.store_buffer(_was_file)
			f.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)


## A press the player makes on beat 4 (2.0 s) as they hear it, on speakers `late` ms behind.
func _press_heard_on_the_beat(late: int) -> String:
	MusicRhythm.set_clock_for_tests(func(): return {"stem": SONG, "position_s": 2.0 + late / 1000.0, "pitch_scale": 1.0, "length_s": 0.0})
	return str(MusicRhythm.judge_now()["kind"])


func test_a_press_on_the_heard_beat_counts_on_late_speakers() -> void:
	GameState.sound_delay_ms = 0
	assert_eq(_press_heard_on_the_beat(0), "beat", "CONTROL: prompt speakers, no setting")
	assert_eq(_press_heard_on_the_beat(150), "", "CONTROL: 150 ms late costs the beat without the setting")
	GameState.sound_delay_ms = 150
	assert_eq(_press_heard_on_the_beat(150), "beat", "with it, the beat you hear is the beat that counts")
	assert_eq(_press_heard_on_the_beat(0), "", "and it is a real shift, not a wider window")


func test_a_muse_does_not_move() -> void:
	MusicRhythm.set_clock_for_tests(func(): return {"stem": SONG, "position_s": 2.0, "pitch_scale": 1.0, "length_s": 0.0})
	GameState.sound_delay_ms = 0
	var heard := MusicRhythm.heard_now()
	var beats := MusicRhythm.beats_now()
	assert_gt(beats.x, 0.0, "CONTROL: the clock runs")
	GameState.sound_delay_ms = 200
	assert_eq(MusicRhythm.heard_now(), heard, "her entrance and her solo's lift share the game's own clock")
	assert_eq(MusicRhythm.beats_now(), beats)


func test_the_row_sets_it_and_a_restart_keeps_it() -> void:
	GameState.sound_delay_ms = 0
	var menu: Node = Menu.new()
	add_child_autofree(menu)
	await get_tree().process_frame
	var row := -1
	for i in (menu._settings_items as Array).size():
		if str(menu._settings_items[i].get("id", "")) == "sound_delay":
			row = i
	assert_gte(row, 0, "Settings has a Sound Delay row")
	if row < 0:
		return
	menu.selected_index = row
	menu._adjust_setting(1)
	menu._adjust_setting(1)
	assert_eq(GameState.sound_delay_ms, int(Menu.SOUND_DELAY_PRESETS[2]), "two steps to the right")
	GameState.sound_delay_ms = 0
	SaveSystem.load_settings()
	assert_eq(GameState.sound_delay_ms, int(Menu.SOUND_DELAY_PRESETS[2]), "the file kept it")
	for i in Menu.SOUND_DELAY_PRESETS.size() + 2:
		menu._adjust_setting(1)
	assert_eq(GameState.sound_delay_ms, int(Menu.SOUND_DELAY_PRESETS.back()), "it stops at the last step")
	assert_eq(Menu.SOUND_DELAY_PRESETS.size(), Menu.SOUND_DELAY_LABELS.size(), "every step has its label")
	assert_lte(int(Menu.SOUND_DELAY_PRESETS.back()), GameState.SOUND_DELAY_MAX_MS, "and a load does not clip it")


## Every settings file written before .943 has no such key, and a damaged one may hold anything.
func test_an_older_settings_file_loads_as_it_did() -> void:
	SaveSystem.save_settings()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
	assert_true(saved.has("sound_delay_ms"), "CONTROL: a file written now has it")
	var was_flashes: bool = GameState.reduce_flashes
	saved.erase("sound_delay_ms")
	saved["reduce_flashes"] = not was_flashes
	_write(saved)
	GameState.sound_delay_ms = 0
	SaveSystem.load_settings()
	assert_eq(GameState.sound_delay_ms, 0, "no key, no delay: as before")
	assert_eq(GameState.reduce_flashes, not was_flashes, "and the rest of the file is still read")
	for odd: Array in [[9999, GameState.SOUND_DELAY_MAX_MS], [-50, 0], ["loud", 0]]:
		saved["sound_delay_ms"] = odd[0]
		_write(saved)
		SaveSystem.load_settings()
		assert_eq(GameState.sound_delay_ms, int(odd[1]), "a damaged value (%s) stays in range" % str(odd[0]))
	GameState.reduce_flashes = was_flashes


func _write(settings: Dictionary) -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify(settings))
	f.close()
