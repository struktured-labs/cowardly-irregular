extends GutTest

## Leaving a World 1 cave puts you where one press enters THAT cave, never a neighbour's door and never open field.
##
## Every W1 dungeon names an overworld_exit_spawn, and OverworldScene keeps those spawns beside
## Mode 7 doors that sit 3 tiles above their landmark and overlap their neighbours (Whispering
## Cave next to Castle Harmonia, Stormspire next to Sandrift). Until now only source-text pins
## covered these exits. This builds the real W1 map, stands a marker on each exit spawn, and
## asks the door code itself (box containment plus AreaTransition._rank_distance) which door a
## press would open there.

const MapTable := preload("res://test/unit/helpers/gameloop_map_table.gd")
const DUNGEON_DIR := "res://src/maps/dungeons"

var _vp: SubViewport = null
var _worlds_was := 0
var _mordaine_was := false


## Late W1: every door is built (the castle and the W2 portal are gated), so every overlap is in play.
func before_each() -> void:
	_worlds_was = GameState.worlds_unlocked
	_mordaine_was = GameState.is_story_flag_set("world1_mordaine_defeated")
	GameState.worlds_unlocked = 6
	GameState.set_story_flag("world1_mordaine_defeated", true)


func after_each() -> void:
	GameState.worlds_unlocked = _worlds_was
	GameState.set_story_flag("world1_mordaine_defeated", _mordaine_was)
	if is_instance_valid(_vp):
		_vp.free()
	_vp = null
	await get_tree().process_frame


func _open(path: String) -> Node:
	_vp = SubViewport.new()
	_vp.world_2d = World2D.new()
	add_child(_vp)
	var res = load(path)
	var w: Node = res.instantiate() if res is PackedScene else res.new()
	_vp.add_child(w)
	await get_tree().process_frame
	await get_tree().process_frame
	return w


## Every DragonCave script whose exit is the W1 overworld, paired with the map id GameLoop builds it under.
func _w1_exits(table: Dictionary) -> Array:
	var by_path: Dictionary = {}
	for id in table:
		by_path[str(table[id])] = str(id)
	var out: Array = []
	for f in DirAccess.get_files_at(DUNGEON_DIR):
		if not f.ends_with(".gd"):
			continue
		var path := "%s/%s" % [DUNGEON_DIR, f]
		var src := FileAccess.get_file_as_string(path)
		if not src.begins_with("extends DragonCave"):
			continue
		var d = load(path).new()
		var exit_map := str(d.overworld_exit_map)
		var exit_spawn := str(d.overworld_exit_spawn)
		d.free()
		if exit_map != "overworld":
			continue
		var map_id := str(by_path.get(path, ""))
		if map_id == "":
			for p in by_path:
				if str(p).get_file().get_basename() == f.get_basename():
					map_id = by_path[p]
		out.append({"script": f, "map": map_id, "spawn": exit_spawn})
	out.append(_whispering_exit(by_path))
	return out


## The Whispering Cave is not a DragonCave; its exit is written inline, so read the spawn from its own source.
func _whispering_exit(by_path: Dictionary) -> Dictionary:
	var src := FileAccess.get_file_as_string("%s/WhisperingCave.gd" % DUNGEON_DIR)
	var re := RegEx.new()
	re.compile('target_map = "overworld"\\s*\\n\\s*exit_trans\\.target_spawn = "([a-z_]+)"')
	var m := re.search(src)
	var map_id := ""
	for p in by_path:
		if str(p).get_file().get_basename() == "WhisperingCave":
			map_id = by_path[p]
	return {"script": "WhisperingCave.gd", "map": map_id, "spawn": m.get_string(1) if m else ""}


func _box(t: AreaTransition) -> Rect2:
	for c in t.get_children():
		if c is CollisionShape2D and (c as CollisionShape2D).shape is RectangleShape2D:
			var s: Vector2 = ((c as CollisionShape2D).shape as RectangleShape2D).size
			return Rect2(t.global_position + (c as CollisionShape2D).position - s * 0.5, s)
	return Rect2()


func test_every_w1_cave_exit_opens_its_own_door() -> void:
	var table: Dictionary = MapTable.read()["table"]
	assert_true(table.has("overworld"), "CONTROL: GameLoop builds the W1 overworld under 'overworld'")
	var exits: Array = _w1_exits(table)
	assert_gt(exits.size(), 6, "CONTROL: the Whispering Cave, four dragon caves, Castle Harmonia and the Backwards Warren exit to W1; found %d: %s" % [exits.size(), str(exits)])

	var w: Node = await _open(table["overworld"])
	var doors: Array = []
	for n in w.find_children("*", "Area2D", true, false):
		if n is AreaTransition:
			doors.append(n)
	var spawns: Dictionary = w.get("spawn_points")
	var marker := Node2D.new()
	w.add_child(marker)

	var wrong: Array = []
	var judged := 0
	for e in exits:
		assert_ne(e["map"], "", "%s is built by no GameLoop map id" % e["script"])
		assert_ne(e["spawn"], "", "%s names no exit spawn" % e["script"])
		assert_true(spawns.has(e["spawn"]), "W1 has no spawn '%s' for %s's exit" % [e["spawn"], e["script"]])
		if e["map"] == "" or not spawns.has(e["spawn"]):
			continue
		var own: AreaTransition = null
		for d in doors:
			if str(d.target_map) == e["map"]:
				own = d
		assert_not_null(own, "W1 has no door into %s (%s)" % [e["map"], e["script"]])
		if own == null:
			continue
		marker.global_position = spawns[e["spawn"]]
		judged += 1
		if not _box(own).has_point(marker.global_position):
			wrong.append("%s exits at '%s' %s, outside its own door's box %s" % [e["map"], e["spawn"], marker.global_position, _box(own)])
			continue
		for d in doors:
			if d != own and _box(d).has_point(marker.global_position) and d._rank_distance(marker) < own._rank_distance(marker):
				wrong.append("%s exits at '%s' %s, where a press opens %s instead" % [e["map"], e["spawn"], marker.global_position, d.target_map])
	assert_eq(judged, exits.size(), "CONTROL: every W1 exit was judged")
	assert_eq(wrong, [], "%d W1 cave exit(s) do not land on their own door: %s" % [wrong.size(), "; ".join(wrong)])
