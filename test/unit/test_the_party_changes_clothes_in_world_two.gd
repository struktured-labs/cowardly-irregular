extends GutTest

## The demo's last scene: the party steps into World 2 in its World 1 clothes and changes on screen, each on the line about their own (2026-12-23).

const HEROES := ["fighter", "cleric", "mage", "rogue", "bard"]

var _world: int
var _map: Node = null


func before_each() -> void:
	_world = GameState.current_world
	_map = MapSystem.current_map


func after_each() -> void:
	GameState.current_world = _world
	MapSystem.current_map = _map if is_instance_valid(_map) else null


func _steps() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world2_prologue.json"))["steps"]


func _worn(a) -> String:
	return a._frames["0_0"].atlas.resource_path.get_file()


func _director_on_a_stage() -> Node:
	var stage := Node2D.new()
	add_child_autofree(stage)
	MapSystem.current_map = stage
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	return d


func test_each_hero_arrives_in_armour_and_changes_once() -> void:
	GameState.current_world = 2
	var d := _director_on_a_stage()
	for hero in HEROES:
		var spawn: Array = _steps().filter(func(s): return s["type"] == "spawn_actor" and s["id"] == hero)
		var change: Array = _steps().filter(func(s): return s["type"] == "change_clothes" and s["id"] == hero)
		assert_eq([spawn.size(), change.size()], [1, 1], "CONTROL: %s arrives once and changes once" % hero)
		d._step_spawn_actor(spawn[0])
		var a = d._get_actor(hero)
		assert_eq(_worn(a), "overworld.png", "%s steps out in World 1's clothes" % hero)
		var step: Dictionary = change[0].duplicate()
		step["duration"] = 0.04
		await d._step_change_clothes(step)
		assert_eq(_worn(a), "overworld_suburban.png", "%s is dressed for World 2" % hero)
		assert_eq(a._sprite.modulate, Color.WHITE, "and the glare is gone")


func test_the_change_comes_right_before_the_words_about_it() -> void:
	var said := {"fighter": "gauntlets", "cleric": "robes had become scrubs", "mage": "The Mage came through", "rogue": "I know how this works", "bard": "lute"}
	var steps := _steps()
	for hero in HEROES:
		var at := -1
		for i in steps.size():
			if steps[i]["type"] == "change_clothes" and steps[i]["id"] == hero:
				at = i
		assert_gt(at, -1)
		assert_true(str(steps[at + 1].get("lines", "")).contains(said[hero]), "%s changes on their own line" % hero)


func test_a_skip_and_a_change_nobody_can_make() -> void:
	GameState.current_world = 2
	var d := _director_on_a_stage()
	d._step_spawn_actor({"id": "mage", "kind": "party", "job": "mage", "at": [0, 0], "wears": 1})
	d._skipping = true
	d._step_change_clothes({"id": "mage", "world": 2, "duration": 60.0})
	assert_eq(_worn(d._get_actor("mage")), "overworld_suburban.png", "a skip has the mage changed at once")
	var npc = CutsceneActor.build("lawn_guy", {"kind": "npc", "archetype": "farmer"})
	add_child_autofree(npc)
	var before := _worn(npc)
	assert_false(npc.wear(1), "someone who is not in the party has nothing to change into")
	assert_eq(_worn(npc), before, "and keeps what they have on")


func test_a_walk_can_be_told_from_where_they_stand() -> void:
	var d := _director_on_a_stage()
	d._step_spawn_actor({"id": "lawn_guy", "kind": "npc", "archetype": "farmer", "at": [100, 50]})
	d._skipping = true
	d._step_move_actor({"id": "lawn_guy", "by": [30, -10]})
	assert_eq(d._get_actor("lawn_guy").global_position, Vector2(130, 40))


## The street under the scene: nobody arrives inside a house, and the Lawn Guy does not walk through a car.
func test_the_street_has_room_for_them() -> void:
	var ow: Node = load("res://src/exploration/SuburbanOverworld.gd").new()
	add_child_autofree(ow)
	await get_tree().process_frame
	await get_tree().process_frame
	var here: Vector2 = ow.spawn_points["entrance"]
	const OPEN := "srlkcp"  # sidewalk, road, lawn, parking, courts
	var at := {}
	var judged := 0
	for s in _steps():
		var from: Vector2 = at.get(s.get("id", ""), Vector2.INF)
		var to := Vector2.INF
		if s["type"] == "spawn_actor":
			to = here + Vector2(s["at_offset"][0], s["at_offset"][1])
			from = to
		elif s["type"] == "move_actor":
			to = from + Vector2(s["by"][0], s["by"][1])
		if to == Vector2.INF:
			continue
		for i in 9:
			var feet := from.lerp(to, i / 8.0) + Vector2(0, 20)
			var tile := Vector2i((feet / 32.0).floor())
			judged += 1
			assert_true(OPEN.contains(str(ow.map_rows[tile.y])[tile.x]), "'%s' stands on '%s' at %s" % [s["id"], str(ow.map_rows[tile.y])[tile.x], tile])
		at[s["id"]] = to
	assert_gt(judged, 60, "CONTROL: marks were judged")
