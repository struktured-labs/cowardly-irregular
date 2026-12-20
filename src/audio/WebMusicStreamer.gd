class_name WebMusicStreamer
extends Node
## Web-only: music ships as loose .ogg beside index.html and is fetched per track (Tesla tab OOM, 2026-12-06).
## Active only when the staged web build wrote INDEX_PATH; everywhere else load() serves music as before.

const INDEX_PATH := "res://data/web_music_stream.json"
## An AudioStreamOggVorbis holds only the compressed file (~1-4 MB at 96k mono).
const CACHE_MAX := 6

## path (res://...) -> AudioStream, most recently used last in _lru.
var _cache: Dictionary = {}
var _lru: Array[String] = []
## path -> Array[Callable] waiting for that fetch.
var _waiting: Dictionary = {}
## basenames the build actually shipped.
var _files: Dictionary = {}
var _base_url: String = ""
## fetch(url: String, done: Callable[PackedByteArray]) — swapped out by tests.
var fetcher: Callable


static func index_present() -> bool:
	return FileAccess.file_exists(INDEX_PATH)


## Reads the index the stage wrote. Returns false (and the caller keeps using load()) if absent.
func configure_from_index(base_href: String) -> bool:
	if not index_present():
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(INDEX_PATH))
	if not (parsed is Dictionary):
		push_error("[WebMusic] %s is not a JSON object — web music will be silent" % INDEX_PATH)
		return false
	configure(base_href, str(parsed.get("base", "music/")), parsed.get("files", []))
	return true


func configure(base_href: String, base: String, files: Array) -> void:
	_files.clear()
	for f in files:
		_files[str(f)] = true
	var dir := base_href
	var q := dir.find("?")
	if q >= 0:
		dir = dir.substr(0, q)
	dir = dir.substr(0, dir.rfind("/") + 1)
	_base_url = dir + base
	print("[WebMusic] streaming %d track(s) from %s" % [_files.size(), _base_url])


func ships(path: String) -> bool:
	return _files.has(path.get_file())


func url_for(path: String) -> String:
	return _base_url + path.get_file().uri_encode()


func cached(path: String) -> AudioStream:
	var s: AudioStream = _cache.get(path)
	if s != null:
		_lru.erase(path)
		_lru.append(path)
	return s


func is_fetching(path: String) -> bool:
	return _waiting.has(path)


## Fetches `path` unless cached or already in flight; `on_ready` gets the stream, or null on failure.
func request(path: String, on_ready: Callable = Callable()) -> void:
	var hit := cached(path)
	if hit != null:
		if on_ready.is_valid():
			on_ready.call(hit)
		return
	if _waiting.has(path):
		if on_ready.is_valid():
			(_waiting[path] as Array).append(on_ready)
		return
	_waiting[path] = [on_ready] if on_ready.is_valid() else []
	var f: Callable = fetcher if fetcher.is_valid() else _http_fetch
	f.call(url_for(path), func(body: PackedByteArray) -> void: _arrived(path, body))


func _arrived(path: String, body: PackedByteArray) -> void:
	var stream: AudioStream = null
	if body.is_empty():
		push_error("[WebMusic] fetch failed for %s — that track is silent" % url_for(path))
	else:
		var ogg := AudioStreamOggVorbis.load_from_buffer(body)
		if ogg == null:
			push_error("[WebMusic] %s did not decode as Ogg Vorbis — that track is silent" % url_for(path))
		else:
			ogg.take_over_path(path)
			stream = ogg
			_store(path, stream)
	var callbacks: Array = _waiting.get(path, [])
	_waiting.erase(path)
	for cb in callbacks:
		if (cb as Callable).is_valid():
			(cb as Callable).call(stream)


func _store(path: String, stream: AudioStream) -> void:
	_cache[path] = stream
	_lru.erase(path)
	_lru.append(path)
	while _lru.size() > CACHE_MAX:
		var old: String = _lru.pop_front()
		_cache.erase(old)


func cache_size() -> int:
	return _cache.size()


func _http_fetch(url: String, done: Callable) -> void:
	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		req.queue_free()
		done.call(body if result == HTTPRequest.RESULT_SUCCESS and code == 200 else PackedByteArray())
	, CONNECT_ONE_SHOT)
	var err := req.request(url)
	if err != OK:
		req.queue_free()
		done.call(PackedByteArray())
