extends GutTest
## Web music is fetched per track instead of preloaded in a pck (Tesla tab OOM at New Game, 2026-12-06).

const TRACK := "title"
const OTHER := "overworld_medieval"
const PATH := "res://assets/audio/music/title.ogg"
const OTHER_PATH := "res://assets/audio/music/overworld_medieval.ogg"

var _streamer: WebMusicStreamer
## url -> Array[Callable] still waiting for bytes.
var _asked: Dictionary = {}


func before_each() -> void:
	SoundManager.stop_music()
	_asked.clear()
	_streamer = WebMusicStreamer.new()
	add_child_autofree(_streamer)
	_streamer.configure("https://html.example/123/index.html?v=1", "music/", ["title.ogg", "overworld_medieval.ogg"])
	_streamer.fetcher = func(url: String, done: Callable) -> void:
		if not _asked.has(url):
			_asked[url] = []
		(_asked[url] as Array).append(done)
	SoundManager._web_music = _streamer


func after_each() -> void:
	SoundManager.stop_music()
	SoundManager._web_music = null


func _deliver(path: String, bytes: PackedByteArray = PackedByteArray()) -> void:
	var url := _streamer.url_for(path)
	var body := bytes if not bytes.is_empty() else FileAccess.get_file_as_bytes(path)
	for done in _asked.get(url, []):
		(done as Callable).call(body)
	_asked.erase(url)


func _playing_path() -> String:
	var s: AudioStream = SoundManager._music_player.stream
	return s.resource_path if s != null else ""


func test_control_the_masters_are_raw_ogg_on_disk() -> void:
	assert_gt(FileAccess.get_file_as_bytes(PATH).size(), 10000, "CONTROL: the fake fetch serves real master bytes")
	assert_gt(FileAccess.get_file_as_bytes(OTHER_PATH).size(), 10000, "CONTROL: second master readable")


func test_the_url_is_beside_the_page_not_the_query() -> void:
	assert_eq(_streamer.url_for(PATH), "https://html.example/123/music/title.ogg")


func test_a_streamed_track_does_not_play_until_its_bytes_arrive() -> void:
	assert_true(SoundManager._try_play_from_manifest(TRACK), "a shipped track claims the request")
	assert_eq(_asked.size(), 1, "exactly one fetch went out")
	assert_ne(_playing_path(), PATH, "nothing plays before the bytes land")
	_deliver(PATH)
	assert_eq(_playing_path(), PATH, "the fetched track plays once it arrives")
	assert_true(SoundManager._music_player.stream is AudioStreamOggVorbis, "decoded as Ogg Vorbis")


func test_a_second_request_for_a_cached_track_does_not_fetch() -> void:
	SoundManager._try_play_from_manifest(TRACK)
	_deliver(PATH)
	SoundManager.stop_music()
	SoundManager._try_play_from_manifest(TRACK)
	assert_eq(_asked.size(), 0, "a cached track is not fetched again")
	assert_eq(_playing_path(), PATH)


func test_a_late_arrival_does_not_override_a_newer_request() -> void:
	SoundManager._try_play_from_manifest(TRACK)
	SoundManager._try_play_from_manifest(OTHER)
	_deliver(PATH)
	assert_ne(_playing_path(), PATH, "the superseded track must not start when its bytes land late")
	_deliver(OTHER_PATH)
	assert_eq(_playing_path(), OTHER_PATH, "the newest request plays")


func test_a_stop_cancels_a_pending_track() -> void:
	SoundManager._try_play_from_manifest(TRACK)
	SoundManager.stop_music()
	_deliver(PATH)
	assert_ne(_playing_path(), PATH, "a track stopped while fetching stays stopped")


func test_a_failed_fetch_plays_nothing_and_says_so() -> void:
	SoundManager._try_play_from_manifest(TRACK)
	var url := _streamer.url_for(PATH)
	for done in _asked[url]:
		(done as Callable).call(PackedByteArray())
	assert_ne(_playing_path(), PATH)
	assert_null(_streamer.cached(PATH), "a failure is not cached, so a later request retries")


func test_an_unshipped_track_is_absent_not_pending() -> void:
	_streamer.configure("https://x/index.html", "music/", ["title.ogg"])
	assert_false(SoundManager.music_file_in_build(OTHER), "availability comes from the index, not from load()")
	assert_true(SoundManager.music_file_in_build(TRACK))


func test_the_cache_is_bounded() -> void:
	var body := FileAccess.get_file_as_bytes(PATH)
	for i in WebMusicStreamer.CACHE_MAX + 3:
		var p := "res://assets/audio/music/zz_fake_%d.ogg" % i
		_streamer.request(p)
		_deliver(p, body)
	assert_eq(_streamer.cache_size(), WebMusicStreamer.CACHE_MAX, "old tracks are dropped, so tab memory stays flat")
