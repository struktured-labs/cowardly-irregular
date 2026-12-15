extends GutTest

## #798's sibling: a door into a village, dungeon or room names its arrival spot, and every spawn_player_at ignores a name it lacks.
## So a typo'd or removed spot puts the player at the map's default, or leaves them where the old scene stood.
## The map table is derived from GameLoop's own dispatch; every scene is built once and every door is judged against its target.

const GAMELOOP := "res://src/GameLoop.gd"
## The debug teleport list (his playtest route into any map) hands its spot to the same spawn_player_at.
const TELEPORT := "res://src/ui/TeleportMenu.gd"
const DOOR_DIRS := ["res://src/maps/villages", "res://src/maps/dungeons", "res://src/maps/interiors"]
const WORLDS := ["overworld", "suburban_overworld", "steampunk_overworld", "industrial_overworld", "futuristic_overworld", "abstract_overworld"]
## A story flag that earns Castle Harmonia, the Scriptura road and the W2 portal; set for the build and restored after.
const W1_DONE := "cutscene_flag_world1_mordaine_defeated"

var _vp: SubViewport = null
var _had_w1_done := false
var _w1_done_was = null


func before_each() -> void:
	for a in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept"]:
		Input.action_release(a)
	_vp = SubViewport.new()
	_vp.world_2d = World2D.new()
	_vp.size = Vector2i(1280, 720)
	add_child(_vp)
	_had_w1_done = GameState.game_constants.has(W1_DONE)
	_w1_done_was = GameState.game_constants.get(W1_DONE)


func after_each() -> void:
	if _had_w1_done:
		GameState.game_constants[W1_DONE] = _w1_done_was
	else:
		GameState.game_constants.erase(W1_DONE)
	if is_instance_valid(_vp):
		_vp.free()
	_vp = null
	await get_tree().process_frame


## {"table": {map_id: res path}, "unresolved": [map ids whose arm names no preloaded scene]}, from GameLoop's dispatch.
func _map_table() -> Dictionary:
	var src := FileAccess.get_file_as_string(GAMELOOP)
	var consts := {}
	for m in RegEx.create_from_string('(?m)^const (\\w+)\\s*=\\s*preload\\("([^"]+)"\\)').search_all(src):
		consts[m.get_string(1)] = m.get_string(2)
	var lines := src.split("\n")
	var start := -1
	for i in lines.size():
		if lines[i] == "\tmatch _current_map_id:" and i + 2 < lines.size() and lines[i + 2].contains("exploration_scene ="):
			start = i
			break
	var table := {}
	var unresolved: Array = []
	var arm := RegEx.create_from_string('^\\t\\t"([a-z0-9_]+)":\\s*$')
	var ref := RegEx.create_from_string("\\b(\\w+(?:Script|Res))\\b")
	var helper := RegEx.create_from_string("\\b(_create_\\w+)\\(")
	var i := start + 1
	while start >= 0 and i < lines.size() and not lines[i].begins_with("\t\t_:"):
		var a := arm.search(lines[i])
		if a != null:
			var body: String = lines[i + 1]
			var h := helper.search(body)
			if h != null and not body.contains("_from_script"):
				var at := src.find("\nfunc %s(" % h.get_string(1))
				var stop := src.find("\nfunc ", at + 1)
				body = src.substr(at, stop - at) if at >= 0 else ""
			var path := ""
			for r in ref.search_all(body):
				if consts.has(r.get_string(1)):
					path = consts[r.get_string(1)]
					break
			if path == "":
				unresolved.append(a.get_string(1))
			else:
				table[a.get_string(1)] = path
		i += 1
	return {"table": table, "unresolved": unresolved}


func _declares_non_node(path: String) -> bool:
	return RegEx.create_from_string("(?m)^extends\\s+(RefCounted|Resource|Object)\\b").search(FileAccess.get_file_as_string(path)) != null


## The built scene, or null when it did not load or did not make a Node; the caller judges which.
func _build(path: String) -> Node:
	var res = load(path)
	if res == null:
		return null
	var made = res.instantiate() if res is PackedScene else res.new()
	if not (made is Node):
		return null
	var scene: Node = made
	_vp.add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	return scene


func _scripts() -> Array:
	var out: Array = []
	for dir in DOOR_DIRS:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd") and not f.begins_with("Base") and f != "DragonCave.gd":
				out.append(dir + "/" + f)
	return out


func test_the_map_table_is_derived_from_gameloop() -> void:
	var t: Dictionary = _map_table()
	gut.p("  map table: %d ids derived, unresolved %s" % [(t["table"] as Dictionary).size(), str(t["unresolved"])])
	assert_gt((t["table"] as Dictionary).size(), 50, "CONTROL: GameLoop's dispatch yields the map table")
	assert_eq(t["unresolved"], [], "a dispatch arm names no preloaded scene, so its doors cannot be judged: %s" % str(t["unresolved"]))
	assert_eq(t["table"].get("harmonia_village", ""), "res://src/maps/villages/HarmoniaVillage.tscn", "CONTROL: a helper arm (_create_village_scene) resolves through its body")
	assert_true(str(t["table"].get("fire_dragon_cave", "")).ends_with("FireDragonCave.gd"), "CONTROL: a dragon arm resolves to its own script")


func test_every_door_names_a_spot_its_map_has() -> void:
	GameState.game_constants[W1_DONE] = true
	var table: Dictionary = _map_table()["table"]
	var paths := {}
	for p in _scripts():
		paths[p] = true
	for id in table:
		paths[table[id]] = true
	var keys: Array = paths.keys()
	keys.sort()
	var spots := {}
	var crystals: Array = []
	var doors: Array = []
	var unbuilt: Array = []
	var skipped := 0
	for path in keys:
		if (path as String).ends_with(".gd") and _declares_non_node(path):
			skipped += 1
			continue
		var scene: Node = await _build(path)
		if scene == null:
			unbuilt.append((path as String).get_file())
			continue
		var sp = scene.get("spawn_points")
		spots[path] = (sp as Dictionary).keys() if sp is Dictionary else []
		for n in scene.find_children("*", "Area2D", true, false):
			if n is SavePoint:
				crystals.append(path)
			if n is AreaTransition:
				doors.append([(path as String).get_file(), str(n.name), n.target_map, n.target_spawn])
		scene.free()
		await get_tree().process_frame
	var judged := 0
	var bad: Array = []
	for d in doors:
		if WORLDS.has(d[2]) or not table.has(d[2]):
			continue
		judged += 1
		if not (spots.get(table[d[2]], []) as Array).has(d[3]):
			bad.append("%s door '%s' -> %s spot '%s'" % [d[0], d[1], d[2], d[3]])
	gut.p("  %d scenes built, %d skipped by declaration; %d doors, %d judged" % [spots.size(), skipped, doors.size(), judged])
	assert_eq(unbuilt, [], "a map script did not build, so its doors and spots went unread: %s" % ", ".join(unbuilt))
	assert_gt(judged, 40, "CONTROL: doors into villages, dungeons and rooms were judged")
	assert_eq(bad, [], "a door names a spot its map does not build: %s" % "; ".join(bad))
	var dests: Array = load(TELEPORT).get_script_constant_map().get("DESTINATIONS", [])
	assert_gt(dests.size(), 40, "CONTROL: the teleport list was read (%d)" % dests.size())
	var tp_bad: Array = []
	var tp_judged := 0
	for e in dests:
		var id := str((e as Dictionary).get("id", ""))
		var path := str(table.get(id, ""))
		if path == "" or not spots.has(path):
			tp_bad.append("'%s' is not a map the table builds" % id)
			continue
		tp_judged += 1
		if not (spots[path] as Array).has(str(e.get("spawn", ""))):
			tp_bad.append("%s spot '%s'" % [id, e.get("spawn", "")])
	gut.p("  teleport: %d of %d destinations judged" % [tp_judged, dests.size()])
	assert_eq(tp_bad, [], "a teleport destination names a spot its map does not build: %s" % "; ".join(tp_bad))
	## A crystal makes its map a fast-travel destination, and FastTravelMenu.spot_for names where you arrive.
	var ft_bad: Array = []
	var ft_judged := 0
	for id in table:
		if not crystals.has(table[id]):
			continue
		ft_judged += 1
		if not (spots[table[id]] as Array).has(FastTravelMenu.spot_for(id)):
			ft_bad.append("%s spot '%s'" % [id, FastTravelMenu.spot_for(id)])
	gut.p("  fast travel: %d crystal maps judged" % ft_judged)
	assert_gt(ft_judged, 10, "CONTROL: maps that build a save crystal were found")
	assert_eq(ft_bad, [], "a fast travel to a crystal's map names a spot it does not build: %s" % "; ".join(ft_bad))
