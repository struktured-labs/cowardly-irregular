class_name AmbientSoundscape
extends Node

## A place's living soundscape: one unpitched bed plus scheduled one-shots drawn from a data recipe.
## Owned by SoundManager. Never plays back identically, because every interval, level, pan and pitch is rolled.

const RECIPES_PATH := "res://data/ambient_recipes.json"
const VOICE_COUNT := 4
const VOICE_BUS_PREFIX := "AmbientEvent"
## While dialogue holds the duck, an event that comes due is pushed back by this much instead of playing.
const DIALOGUE_HOLD_S := 3.0
## An event with `at` rings from a spot on the map. Full pan is half a screen away; the level runs from NEAR_DB beside it to FAR_DB at REACH_TILES.
const TILE_PX := 32.0
const PAN_FULL_TILES := 10.0
const PAN_MAX := 0.85
const NEAR_TILES := 3.0
const REACH_TILES := 24.0
const NEAR_DB := 4.0
const FAR_DB := -8.0

static var _recipes: Dictionary = {}
static var _recipes_loaded: bool = false
static var _target_lu: float = 21.0

var _rng := RandomNumberGenerator.new()
var _place: String = ""
var _band: String = ""
var _layer: Dictionary = {}
## The weather bed nightfall took the layer from, handed back at dawn; "" when night displaced our own bed.
var _displaced: String = ""
var _due_in: Array = []
var _voices: Array = []
var _next_voice: int = 0
## Each fired event as {key, volume_db, pan, pitch}; tests read this, nothing in play does.
var fired: Array = []
## Tests turn this off to drive the schedule without creating buses or voices.
var audible: bool = true
## A/B capture knobs only: false plays today's untrimmed level; extra moves the whole soundscape (e.g. +3 for an -18 LU take).
var trim_enabled: bool = true
var trim_extra_db: float = 0.0
## Where the ears are, in map pixels. Vector2.INF asks the live camera; a test sets it.
var listener_override: Vector2 = Vector2.INF


static func load_recipes() -> Dictionary:
	if _recipes_loaded:
		return _recipes
	_recipes_loaded = true
	_recipes = {}
	var f := FileAccess.open(RECIPES_PATH, FileAccess.READ)
	if f == null:
		push_warning("[SOUNDSCAPE] %s could not be opened — no place has a soundscape" % RECIPES_PATH)
		return _recipes
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary) or not (parsed.get("places", null) is Dictionary):
		push_warning("[SOUNDSCAPE] %s has no `places` table — no place has a soundscape" % RECIPES_PATH)
		return _recipes
	_recipes = parsed["places"]
	_target_lu = float(parsed.get("target_lu_under_music", 21.0))
	return _recipes


## How far under its place's music a bed sits, in LU; recipe data, calibrated with cowir-music against the rain ruling.
static func target_lu() -> float:
	load_recipes()
	return _target_lu


static func has_place(place_id: String) -> bool:
	return load_recipes().has(place_id)


## dawn sounds like the day starting and dusk like the night coming, unless a recipe names the band itself.
static func phase_for_band(band: String) -> String:
	return "night" if band == "dusk" or band == "night" else "day"


static func layer_for(recipe: Dictionary, band: String) -> Dictionary:
	var phases: Dictionary = recipe.get("phases", {})
	if phases.has(band):
		return phases[band]
	return phases.get(phase_for_band(band), {})


func seed_rng(value: int) -> void:
	_rng.seed = value


func place() -> String:
	return _place


func band() -> String:
	return _band


func bed_key() -> String:
	return str(_layer.get("bed", ""))


func start(place_id: String, band_name: String) -> bool:
	var recipes := load_recipes()
	if not recipes.has(place_id):
		return false
	_place = place_id
	_apply_band(band_name, true)
	return true


func stop() -> void:
	_place = ""
	_band = ""
	_layer = {}
	_displaced = ""
	_due_in = []
	if _driver_refused():
		return
	for v in _voices:
		(v as AudioStreamPlayer).stop()


## Day turning to night swaps the layer; the bed restarts only when the new layer names a different one.
func set_band(band_name: String) -> void:
	if _place == "" or band_name == _band:
		return
	_apply_band(band_name, false)


func _apply_band(band_name: String, starting: bool) -> void:
	var old_bed := bed_key()
	_band = band_name
	_layer = layer_for(load_recipes()[_place], band_name)
	_due_in = []
	for ev in _events():
		## Staggered across the whole first interval, so a fresh entry does not fire everything at once.
		_due_in.append(_rng.randf_range(0.0, _range_of(ev, "every", [10.0, 20.0])[1]))
	if starting:
		restore_bed()
		return
	var now := _ambient_key_now()
	if now == old_bed or now == "":
		## Our bed held the layer. Dawn hands back the weather that nightfall displaced, else plays the new bed.
		if phase_for_band(band_name) == "day" and _displaced != "":
			_play_bed(_displaced)
			_displaced = ""
		elif bed_key() != old_bed or now == "":
			_play_bed(bed_key())
	elif phase_for_band(band_name) == "night":
		## Weather holds the layer: night outranks it, as SoundManager.set_night_ambience did before, and remembers it for dawn.
		_displaced = now
		_play_bed(bed_key())


## The trim that puts OUR bed target_lu() under the place's music by loudness; weather we hand back gets none.
func bed_trim_db() -> float:
	if not trim_enabled or _place == "":
		return 0.0
	var sm = get_parent()
	var offset: float = float(sm.AMBIENT_OFFSET_DB) if sm != null and "AMBIENT_OFFSET_DB" in sm else -16.0
	var music_lufs: float = float(load_recipes()[_place].get("music_lufs", 0.0))
	var bed_lufs: float = float(_layer.get("bed_lufs", 0.0))
	if music_lufs == 0.0 or bed_lufs == 0.0:
		return trim_extra_db
	return (music_lufs - target_lu()) - (bed_lufs + offset) + trim_extra_db


func _play_bed(key: String) -> void:
	var sm = get_parent()
	if sm == null:
		return
	if key != "" and sm.has_method("play_ambient"):
		var trim := bed_trim_db() if key == bed_key() else 0.0
		sm.play_ambient(key, trim)
	elif sm.has_method("stop_ambient"):
		sm.stop_ambient()


func _ambient_key_now() -> String:
	var sm = get_parent()
	return str(sm._current_ambient_key) if sm != null and "_current_ambient_key" in sm else ""


## Re-asserts this place's bed, e.g. after weather handed the ambient player back; nothing is displaced any more.
func restore_bed() -> void:
	_displaced = ""
	_play_bed(bed_key())


func _events() -> Array:
	return _layer.get("events", [])


func _process(delta: float) -> void:
	advance(delta)


## Time moves the schedule; separated from _process so a test can drive it without frames.
func advance(delta: float) -> void:
	if _place == "":
		return
	var events := _events()
	for i in events.size():
		_due_in[i] -= delta
		if _due_in[i] > 0.0:
			continue
		if _dialogue_holds():
			_due_in[i] = DIALOGUE_HOLD_S
			continue
		_fire(events[i])
		var every: Array = _range_of(events[i], "every", [10.0, 20.0])
		_due_in[i] = _rng.randf_range(every[0], every[1])


func _dialogue_holds() -> bool:
	var sm = get_parent()
	return sm != null and sm.has_method("is_music_ducked_for_dialogue") and sm.is_music_ducked_for_dialogue()


func _fire(ev: Dictionary) -> void:
	var keys: Array = ev.get("keys", [])
	if keys.is_empty():
		return
	var key: String = str(keys[_rng.randi_range(0, keys.size() - 1)])
	var vol: Array = _range_of(ev, "vol_db", [-12.0, -6.0])
	var pan: Array = _range_of(ev, "pan", [-0.6, 0.6])
	var pitch: Array = _range_of(ev, "pitch", [0.96, 1.04])
	var shot := {
		"key": key,
		"volume_db": _rng.randf_range(vol[0], vol[1]),
		"pan": _rng.randf_range(pan[0], pan[1]),
		"pitch": _rng.randf_range(pitch[0], pitch[1]),
	}
	_place_shot(ev, shot)
	fired.append(shot)
	if audible:
		_play(shot)


## Moves a rolled shot to its event's spot; without `at`, or without a camera to hear from, the recipe's own pan stands.
func _place_shot(ev: Dictionary, shot: Dictionary) -> void:
	var spots: Array = ev.get("at", [])
	var ears := _listener()
	if spots.is_empty() or not ears.is_finite():
		return
	var spot: Array = spots[_rng.randi_range(0, spots.size() - 1)]
	var away := (Vector2(float(spot[0]) + 0.5, float(spot[1]) + 0.5) * TILE_PX - ears) / TILE_PX
	shot["pan"] = pan_for(away)
	shot["volume_db"] = float(shot["volume_db"]) + distance_db(away.length())


static func pan_for(away_tiles: Vector2) -> float:
	return clampf(away_tiles.x / PAN_FULL_TILES, -1.0, 1.0) * PAN_MAX


static func distance_db(tiles: float) -> float:
	return remap(clampf(tiles, NEAR_TILES, REACH_TILES), NEAR_TILES, REACH_TILES, NEAR_DB, FAR_DB)


func _listener() -> Vector2:
	if listener_override.is_finite():
		return listener_override
	var camera := get_viewport().get_camera_2d() if is_inside_tree() else null
	return camera.get_screen_center_position() if camera != null else Vector2.INF


func _range_of(ev: Dictionary, field: String, fallback: Array) -> Array:
	var r: Variant = ev.get(field, fallback)
	if r is Array and (r as Array).size() == 2:
		return [float(r[0]), float(r[1])]
	return fallback


func _play(shot: Dictionary) -> void:
	var stream := _stream_for(str(shot["key"]))
	if stream == null:
		push_warning("[SOUNDSCAPE] '%s' (%s) resolved no stream — that event stays silent" % [shot["key"], _place])
		return
	if _driver_refused():
		return
	_ensure_voices()
	var i := _next_voice
	_next_voice = (_next_voice + 1) % VOICE_COUNT
	var player: AudioStreamPlayer = _voices[i]
	var bus_idx := AudioServer.get_bus_index(player.bus)
	if bus_idx != -1 and AudioServer.get_bus_effect_count(bus_idx) > 0:
		(AudioServer.get_bus_effect(bus_idx, 0) as AudioEffectPanner).pan = float(shot["pan"])
	player.stream = stream
	player.set_meta("offset_db", float(shot["volume_db"]))
	player.volume_db = base_db() + float(shot["volume_db"])
	player.pitch_scale = float(shot["pitch"])
	player.play()


## A wedged headless mix never returns the driver mutex that stream assignment, play and stop take (issue #224).
func _driver_refused() -> bool:
	var sm = get_parent()
	return sm != null and sm.has_method("wav_commit_refused") and sm.wav_commit_refused()


## The music slider re-applies each voice's rolled offset, so a sound already playing follows it like the bed does.
func refresh_levels() -> void:
	for v in _voices:
		var p: AudioStreamPlayer = v
		p.volume_db = base_db() + float(p.get_meta("offset_db", 0.0))


func voices() -> Array:
	return _voices


## Events sit relative to OUR bed, so they ride its trim too; read at play time so the music slider is live.
func base_db() -> float:
	var sm = get_parent()
	if sm == null or not ("_music_base_db" in sm):
		return -28.0
	return float(sm._music_base_db) + float(sm.AMBIENT_OFFSET_DB) + bed_trim_db()


func _stream_for(key: String) -> AudioStream:
	var sm = get_parent()
	if sm == null or not ("_sfx_manifest" in sm):
		return null
	if sm.has_method("_load_sfx_manifest"):
		sm._load_sfx_manifest()
	var entry: Dictionary = sm._sfx_manifest.get(key, {})
	var path: String = str(entry.get("file", ""))
	if path == "":
		return null
	if not path.begins_with("res://"):
		path = "res://" + path
	return load(path) as AudioStream


func ensure_voices() -> void:
	_ensure_voices()


func _ensure_voices() -> void:
	if not _voices.is_empty():
		return
	var send := "MusicDuck" if AudioServer.get_bus_index("MusicDuck") != -1 else "Master"
	for i in VOICE_COUNT:
		var bus_name := "%s%d" % [VOICE_BUS_PREFIX, i]
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.bus_count = idx + 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, send)
			AudioServer.add_bus_effect(idx, AudioEffectPanner.new())
		var p := AudioStreamPlayer.new()
		p.name = "AmbientEventVoice%d" % i
		p.bus = bus_name
		add_child(p)
		_voices.append(p)
