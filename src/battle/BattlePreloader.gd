extends Node
## Reads a fight's pictures and song on worker threads WHILE its transition plays. GameLoop loads this by path.

const HybridSpriteLoaderClass := preload("res://src/battle/sprites/HybridSpriteLoader.gd")
const BACKGROUND_PATH := "res://src/battle/BattleBackground.gd"

## In the field one file at a time: the walk must not feel it. Once a fight is coming, the cores are the fight's.
const FIELD_LOADS := 1
const FIGHT_LOADS := 4
## How long a covered screen waits for the workers before the battle just loads what is left itself.
const SETTLE_MAX_MS := 6000

## The party's strips stay read between fights on the TV, where reading them is the wait. Its battle already held them all.
var keeps_party: bool = OS.has_feature("android")
## A browser build has no worker threads to read on.
var enabled: bool = not OS.has_feature("web")

var _party_files: Dictionary = {}  # path -> Resource, the current party's
var _fight_files: Dictionary = {}  # path -> Resource, the coming fight's
var _queue: Array[String] = []
var _in_flight: Array[String] = []
var _wanted_party: Dictionary = {}
var _fight_coming: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func _process(_delta: float) -> void:
	_collect()
	_start_more()
	if _queue.is_empty() and _in_flight.is_empty():
		set_process(false)


## The party's strips, read one file at a time in the field and kept. Asked after every map, so a job change swaps only its own files.
func keep_party(job_ids: Array) -> void:
	if not enabled or not keeps_party:
		return
	_want_party(job_ids)
	_queue.clear()
	for path in _party_files.keys():
		if not _wanted_party.has(path):
			_party_files.erase(path)
	for path in _wanted_party:
		_ask(path)


## A fight is about to start: read everything it will use, on every worker.
func ready_fight(job_ids: Array, monster_ids: Array, terrain: String, source: String, world_suffix: String) -> void:
	if not enabled:
		return
	_fight_coming = true
	_fight_files.clear()
	_queue.clear()
	_want_party(job_ids)
	# Monsters, backdrop and song first: on the TV the party is usually in already.
	var files := fight_files(monster_ids, terrain, source, world_suffix)
	files.append_array(PackedStringArray(_wanted_party.keys()))
	for path in files:
		_ask(path)
	_start_more()


## Waits, with frames still drawing, until the fight's files are in or the ceiling passes.
func settled(max_ms: int = SETTLE_MAX_MS) -> void:
	var deadline := Time.get_ticks_msec() + max_ms
	while not (_queue.is_empty() and _in_flight.is_empty()) and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if not is_inside_tree():
			return


## The battle scene holds its own references now. What this kept only for the fight goes; the party stays on the TV.
func release_fight() -> void:
	_fight_coming = false
	_fight_files.clear()
	if not keeps_party:
		_party_files.clear()
		_wanted_party.clear()


## Monsters, backdrop and bed. A wrong guess costs one spare read; the battle still loads what it really wants.
static func fight_files(monster_ids: Array, terrain: String, source: String, world_suffix: String) -> PackedStringArray:
	var out := PackedStringArray()
	for path in (load(BACKGROUND_PATH) as GDScript).backdrop_files(terrain, source):
		out.append(path)
	for id in monster_ids:
		for path in HybridSpriteLoaderClass.monster_battle_files(str(id)):
			if not out.has(path):
				out.append(path)
	var bed := bed_file(monster_ids, world_suffix)
	if bed != "":
		out.append(bed)
		## A song with a Muse plays beside its lifted copy, and the battle reads both.
		var lifted := SoloLift.lifted_file(bed.get_file().get_basename())
		if lifted != "":
			out.append(lifted)
	return out


## The song BattleScene._on_battle_started will ask for: a boss's song, else the commonest monster's own bed, else the world's.
static func bed_file(monster_ids: Array, world_suffix: String) -> String:
	if monster_ids.is_empty() or SoundManager == null:
		return ""
	var boss := boss_track(monster_ids, world_suffix)
	if boss != "":
		SoundManager._load_music_manifest()
		## play_music's own answer to a boss theme that does not exist: the world's boss bed.
		return _music_path(boss if SoundManager._music_manifest.has(boss) else "boss_" + world_suffix)
	var counts := {}
	for id in monster_ids:
		counts[id] = int(counts.get(id, 0)) + 1
	var lead: Variant = monster_ids[0]
	for id in counts:
		if counts[id] > counts[lead]:
			lead = id
	var record: Variant = EncounterSystem.monster_database.get(str(lead), {}) if EncounterSystem else {}
	var track := str(record.get("music_track", "")) if record is Dictionary else ""
	if track == "":
		track = "battle_" + str(lead)
	SoundManager._load_music_manifest()
	if not SoundManager._music_manifest.has(track):
		track = "battle_" + world_suffix
	return _music_path(track)


## BattleScene's boss order, for the first boss in the fight: its declared theme, a Masterite's, the Rat King's, Mordaine's, else the world's boss bed. "" for no boss.
static func boss_track(monster_ids: Array, world_suffix: String) -> String:
	var catalog: Dictionary = EncounterSystem.monster_database if EncounterSystem else {}
	var flagged: Array = []
	for id in monster_ids:
		var row: Variant = catalog.get(EncounterSystem.spawn_base_id(str(id)), {})
		flagged.append(row is Dictionary and (bool(row.get("boss", false)) or bool(row.get("miniboss", false))))
	var lead := BattleEnemySpawner.lead_boss_index(monster_ids, flagged, catalog)
	if lead < 0:
		return ""
	var id := EncounterSystem.spawn_base_id(str(monster_ids[lead]))
	var rec: Dictionary = catalog.get(id, {})
	var declared := str(rec.get("music_track", ""))
	if declared != "":
		return declared
	if bool(rec.get("masterite", false)):
		return "boss_%s_%s" % [str(rec.get("masterite_type", "")), world_suffix]
	match id:
		"cave_rat_king":
			return "boss_rat_king"
		"chancellor_mordaine":
			return "boss_mordaine"
	return "boss_" + world_suffix


static func _music_path(track: String) -> String:
	SoundManager._load_music_manifest()
	var path := str((SoundManager._music_manifest.get(track, {}) as Dictionary).get("file", ""))
	if path == "":
		return ""
	if not path.begins_with("res://"):
		path = "res://" + path
	return path if ResourceLoader.exists(path) else ""


func _want_party(job_ids: Array) -> void:
	_wanted_party.clear()
	for job_id in job_ids:
		for path in HybridSpriteLoaderClass.job_battle_files(str(job_id)):
			_wanted_party[path] = true


func _ask(path: String) -> void:
	if _party_files.has(path) or _fight_files.has(path) or _in_flight.has(path):
		return
	if not _queue.has(path):
		_queue.append(path)
	set_process(true)


func _start_more() -> void:
	var limit := FIGHT_LOADS if _fight_coming else FIELD_LOADS
	while _in_flight.size() < limit and not _queue.is_empty():
		var path: String = _queue.pop_front()
		if ResourceLoader.load_threaded_request(path) == OK:
			_in_flight.append(path)


func _collect() -> void:
	for path in _in_flight.duplicate():
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_in_flight.erase(path)
		if status != ResourceLoader.THREAD_LOAD_LOADED:
			push_warning("[PRELOAD] %s did not load ahead; the battle will read it itself" % path)
			continue
		var res := ResourceLoader.load_threaded_get(path)
		if _wanted_party.has(path):
			_party_files[path] = res
		elif _fight_coming:
			_fight_files[path] = res


func _exit_tree() -> void:
	# A request nobody collects is reported as a leak at exit.
	for path in _in_flight:
		ResourceLoader.load_threaded_get(path)
	_in_flight.clear()
	_queue.clear()
