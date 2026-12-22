extends GutTest

## A door that leads to an overworld names the spot you arrive at, and GameLoop hands that name to spawn_player_at.
## OverworldScene.spawn_player_at does nothing for a name it lacks, so a mistyped or removed spot puts you at the world's default.
## Every door to an overworld, built from its real scene, must name a spawn point that overworld really builds.
## Worlds are built as they stand after W1 (Mordaine beaten), because Scriptura's road and its return spot appear together.

const OVERWORLDS := {
	"overworld": "res://src/exploration/OverworldScene.tscn",
	"suburban_overworld": "res://src/exploration/SuburbanOverworld.gd",
	"steampunk_overworld": "res://src/exploration/SteampunkOverworld.gd",
	"industrial_overworld": "res://src/exploration/IndustrialOverworld.gd",
	"futuristic_overworld": "res://src/exploration/FuturisticOverworld.gd",
	"abstract_overworld": "res://src/exploration/AbstractOverworld.gd",
}
const DOOR_DIRS := ["res://src/maps/villages", "res://src/maps/dungeons", "res://src/maps/interiors"]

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


## True when a script's own source says it is not a scene, so it holds no door (InteriorPlacementSweep today).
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


## [[target_map, target_spawn, door name]] for every AreaTransition in the scene that leads to an overworld.
func _doors_to_worlds(scene: Node) -> Array:
	var out: Array = []
	for n in scene.find_children("*", "Area2D", true, false):
		if n is AreaTransition and OVERWORLDS.has((n as AreaTransition).target_map):
			out.append([n.target_map, n.target_spawn, str(n.name)])
	return out


func _door_scripts() -> Array:
	var out: Array = []
	for dir in DOOR_DIRS:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd") and not f.begins_with("Base") and f != "DragonCave.gd":
				out.append(dir + "/" + f)
	out.sort()
	return out


func test_the_world_table_is_the_one_gameloop_dispatches() -> void:
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var table: Dictionary = preload("res://test/unit/helpers/gameloop_map_table.gd").read()["table"]
	for id in OVERWORLDS:
		assert_true(src.contains('"%s":' % id), "CONTROL: GameLoop dispatches a map id '%s'" % id)
		## World 1 is the dispatch's default arm, a preloaded scene; the other worlds are rows of its map table.
		var built: String = str(table.get(id, ""))
		if id == "overworld" and src.contains('preload("%s")' % OVERWORLDS[id]):
			built = OVERWORLDS[id]
		assert_eq(built, OVERWORLDS[id], "CONTROL: GameLoop builds %s from %s" % [id, OVERWORLDS[id]])


func test_every_door_to_a_world_names_a_spot_that_world_has() -> void:
	GameState.game_constants[W1_DONE] = true
	var spots := {}
	for id in OVERWORLDS:
		var w: Node = await _build(OVERWORLDS[id])
		spots[id] = (w.get("spawn_points") as Dictionary).keys()
		w.free()
		await get_tree().process_frame
	for id in spots:
		assert_gt((spots[id] as Array).size(), 1, "CONTROL: %s built its spawn points" % id)
	assert_true((spots["overworld"] as Array).has("scriptura_return"), "CONTROL: W1 is built as it stands after Mordaine, Scriptura's return spot included")
	var sources: Array = _door_scripts()
	sources.append_array(OVERWORLDS.values())
	var doors := 0
	var built := 0
	var bad: Array = []
	var skipped: Array = []
	var unbuilt: Array = []
	for path in sources:
		if _declares_non_node(path):
			skipped.append(path.get_file())
			continue
		var scene: Node = await _build(path)
		if scene == null:
			unbuilt.append(path.get_file())
			continue
		built += 1
		for d in _doors_to_worlds(scene):
			doors += 1
			if not (spots[d[0]] as Array).has(d[1]):
				bad.append("%s door '%s' -> %s spot '%s'" % [path.get_file(), d[2], d[0], d[1]])
		scene.free()
		await get_tree().process_frame
	gut.p("  %d doors to a world across %d scenes built of %d scripts" % [doors, built, sources.size()])
	assert_eq(unbuilt, [], "a map script did not build, so its doors went unjudged: %s" % ", ".join(unbuilt))
	assert_eq(built + skipped.size(), sources.size(), "CONTROL: every script was built or skipped by its own declaration (skipped: %s)" % ", ".join(skipped))
	assert_gt(doors, 15, "CONTROL: doors to the overworlds were found")
	assert_eq(bad, [], "a door to a world names a spot that world does not build: %s" % "; ".join(bad))
