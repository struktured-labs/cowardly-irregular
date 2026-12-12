extends GutTest

## A dungeon boss's intro cutscene (its boss_intro banner and its own lines) uses the name the battle shows.
## 2026-12-12 cowir-story: three intros named the boss after its dungeon ("Warden of the Assembly Core") and the fight said "Warden of the Assembly Line".

const DUNGEON_DIR := "res://src/maps/"
const CUTSCENE_DIR := "res://data/cutscenes/"
const MONSTERS := "res://data/monsters.json"


func _norm(s: String) -> String:
	var n := s.strip_edges().to_lower()
	if n.begins_with("the "):
		n = n.substr(4)
	return n


func _files(dir: String, ext: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_files(dir.path_join(d), ext, out)


## The names a cutscene gives its boss: the boss_intro banner and every line spoken with the boss's own portrait.
func _names_for(node, boss_id: String, out: Array) -> void:
	if node is Dictionary:
		if str(node.get("type", "")) == "boss_intro" and node.has("name"):
			out.append(str(node["name"]))
		if str(node.get("portrait", "")) == boss_id and node.has("speaker"):
			out.append(str(node["speaker"]))
		for v in node.values():
			_names_for(v, boss_id, out)
	elif node is Array:
		for v in node:
			_names_for(v, boss_id, out)


## One message per name in the intro that shares no name with the battle's ("Pyrroth" inside "Pyrroth, the Ember Wyrm" is one name).
func _two_names(fights: Array, monsters: Dictionary, scenes: Dictionary) -> Array:
	var out: Array = []
	for f in fights:
		var boss_id: String = f["boss_id"]
		var fought := _norm(str(monsters.get(boss_id, {}).get("name", "")))
		var scene = scenes.get(f["cutscene_id"])
		if fought == "" or scene == null:
			continue
		var said: Array = []
		_names_for(scene, boss_id, said)
		for s in said:
			var n := _norm(s)
			if not (fought.contains(n) or n.contains(fought)):
				out.append("%s: the battle says '%s', its intro '%s' says '%s'" % [boss_id, fought, f["cutscene_id"], s])
	return out


func _fights() -> Array:
	var paths: Array = []
	_files(DUNGEON_DIR, ".gd", paths)
	var boss_re := RegEx.create_from_string("\\bboss_id\\s*=\\s*\"([^\"]+)\"")
	var scene_re := RegEx.create_from_string("\\bboss_cutscene_id\\s*=\\s*\"([^\"]+)\"")
	var out: Array = []
	for p in paths:
		var src := FileAccess.get_file_as_string(p)
		var b := boss_re.search(src)
		var c := scene_re.search(src)
		if b != null and c != null:
			out.append({"file": str(p).get_file(), "boss_id": b.get_string(1), "cutscene_id": c.get_string(1)})
	return out


func test_every_dungeon_boss_is_introduced_by_its_battle_name() -> void:
	var monsters = JSON.parse_string(FileAccess.get_file_as_string(MONSTERS))
	assert_true(monsters is Dictionary, "monsters.json parses")
	var fights := _fights()
	var scenes := {}
	var judged := 0
	for f in fights:
		var path: String = CUTSCENE_DIR + str(f["cutscene_id"]) + ".json"
		if not FileAccess.file_exists(path):
			continue
		scenes[f["cutscene_id"]] = JSON.parse_string(FileAccess.get_file_as_string(path))
		var said: Array = []
		_names_for(scenes[f["cutscene_id"]], f["boss_id"], said)
		if (monsters as Dictionary).has(f["boss_id"]) and not said.is_empty():
			judged += 1
	assert_gte(judged, 10, "FLOOR: dungeons whose boss intro names the boss are found (%d of %d fights)" % [judged, fights.size()])
	assert_eq(_two_names(fights, monsters, scenes), [], "a dungeon boss is introduced by the name it fights under")


func test_the_rule_sees_a_boss_with_two_names() -> void:
	var mon := {"w": {"name": "Warden of the Assembly Line"}, "d": {"name": "Pyrroth, the Ember Wyrm"}}
	var fight := [{"boss_id": "w", "cutscene_id": "s"}]
	var scene := func(banner: String, said: String) -> Dictionary:
		return {"s": {"steps": [{"type": "boss_intro", "name": banner}, {"type": "dialogue", "lines": [{"speaker": said, "portrait": "w", "text": "."}, {"speaker": "Line Worker", "portrait": "fighter", "text": "."}]}]}}
	assert_eq(_two_names(fight, mon, scene.call("Warden of the Assembly Core", "Warden of the Assembly Line")).size(), 1, "a banner naming the boss after its dungeon is caught")
	assert_eq(_two_names(fight, mon, scene.call("Warden of the Assembly Line", "Warden of the Assembly Core")).size(), 1, "a boss line under the dungeon's name is caught")
	assert_eq(_two_names(fight, mon, scene.call("Warden of the Assembly Line", "Warden of the Assembly Line")).size(), 0, "the battle name passes, and a party line is not judged")
	var dragon := [{"boss_id": "d", "cutscene_id": "s"}]
	var short := {"s": {"steps": [{"type": "boss_intro", "name": "Pyrroth"}]}}
	assert_eq(_two_names(dragon, mon, short).size(), 0, "a short form inside the battle name passes")
