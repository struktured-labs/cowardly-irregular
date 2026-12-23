extends GutTest

## The TV keeps 96 sounds loaded. It dropped the oldest LOADED one, so a scene of voiced lines unloaded the menu cues played between them.

const LIMIT := 4
const CLICK := "zz_probe_click"

var _saved_cache: Dictionary = {}
var _saved_limit: int = 0
var _player: AudioStreamPlayer = null


func before_each() -> void:
	_saved_cache = SoundManager._sfx_stream_cache
	_saved_limit = SoundManager._sfx_cache_limit
	SoundManager._sfx_stream_cache = {}
	SoundManager._sfx_cache_limit = LIMIT
	SoundManager._sfx_manifest[CLICK] = {"file": "assets/audio/sfx/zz_not_on_disk.ogg"}
	_player = AudioStreamPlayer.new()
	add_child_autofree(_player)


func after_each() -> void:
	_player.stop()
	SoundManager._sfx_manifest.erase(CLICK)
	SoundManager._sfx_cooldowns.erase(CLICK)
	SoundManager._sfx_stream_cache = _saved_cache
	SoundManager._sfx_cache_limit = _saved_limit


func _tone() -> AudioStream:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	var silence := PackedByteArray()
	silence.resize(4410)
	wav.data = silence
	return wav


func _click() -> bool:
	SoundManager._sfx_cooldowns.erase(CLICK)
	return SoundManager._try_play_sfx_from_manifest(_player, CLICK)


func test_a_cue_played_between_lines_outlives_them() -> void:
	SoundManager._cache_sfx(CLICK, _tone())
	for i in LIMIT * 5:
		SoundManager._cache_sfx("line_%d" % i, _tone())
		assert_true(_click(), "after line %d the click had been unloaded, and its file has to be read again mid-play" % i)
	assert_eq(SoundManager._sfx_stream_cache.size(), LIMIT, "the limit still holds")
	assert_false(SoundManager._sfx_stream_cache.has("line_0"), "a line heard once is what goes")


func test_a_cue_nobody_plays_still_goes() -> void:
	SoundManager._cache_sfx(CLICK, _tone())
	for i in LIMIT:
		SoundManager._cache_sfx("line_%d" % i, _tone())
	assert_false(SoundManager._sfx_stream_cache.has(CLICK), "CONTROL: unused, it is the oldest and leaves")


func test_desktop_and_web_keep_every_sound() -> void:
	SoundManager._sfx_cache_limit = 0
	for i in LIMIT * 3:
		SoundManager._cache_sfx("line_%d" % i, _tone())
	assert_eq(SoundManager._sfx_stream_cache.size(), LIMIT * 3, "0 means no limit")
	assert_eq(_saved_limit, 96 if OS.has_feature("android") else 0, "only Android is limited")


func test_a_missing_sound_is_remembered_as_missing() -> void:
	SoundManager._cache_sfx(CLICK, null)
	assert_false(_click(), "a cue known to be missing does not play")
	assert_true(SoundManager._sfx_stream_cache.has(CLICK) and SoundManager._sfx_stream_cache[CLICK] == null, "and using it keeps the note, or the file is looked for every time")
