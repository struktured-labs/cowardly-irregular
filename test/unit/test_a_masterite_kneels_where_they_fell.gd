extends GutTest

## The four World 1 Masterite farewells play on the live village, at the spot of the fight, with the figure the player fought (2026-12-23).

const VILLAGES := {"warden": "Sandrift", "tempo": "Eldertree", "arbiter": "Grimhollow", "curator": "Ironhaven"}
const TILE := 32.0


func _scene(arch: String) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_%s_defeat.json" % arch))
	return d if d is Dictionary else {}


func _village(arch: String) -> Node:
	var v: Node = load("res://src/maps/villages/%sVillage.gd" % VILLAGES[arch]).new()
	add_child_autofree(v)
	await get_tree().process_frame
	await get_tree().process_frame
	return v


func _encounter(v: Node, arch: String) -> Node2D:
	for n in v.find_children("*", "Area2D", true, false):
		if "archetype" in n and "monster_id" in n and str(n.archetype) == arch:
			return n
	return null


func test_each_one_kneels_where_the_fight_was_as_who_was_fought() -> void:
	for arch in VILLAGES:
		var foe := _encounter(await _village(arch), arch)
		assert_not_null(foe, "CONTROL: %s has its %s" % [VILLAGES[arch], arch])
		if foe == null:
			continue
		var scene := _scene(arch)
		assert_eq(str(scene.get("presentation", "")), "staged", "%s plays on the live map" % arch)
		var spawns: Array = scene.get("steps", []).filter(func(s): return s.get("type") == "spawn_actor")
		var boss: Array = spawns.filter(func(s): return s["id"] == arch)
		assert_eq(boss.size(), 1, "%s is on stage once" % arch)
		if boss.size() == 1:
			assert_eq(str(boss[0].get("monster", "")), str(foe.monster_id), "%s is the figure from the fight" % arch)
			assert_eq(Vector2(boss[0]["at"][0], boss[0]["at"][1]), foe.global_position, "%s kneels on the spot" % arch)
		assert_eq(spawns.filter(func(s): return s["kind"] == "party").size(), 5, "%s: the whole party is there" % arch)


func test_nobody_stands_in_or_walks_through_a_wall() -> void:
	for arch in VILLAGES:
		var v := await _village(arch)
		var at := {}
		var judged := 0
		for s in _scene(arch).get("steps", []):
			var mark = s.get("at") if s.get("type") == "spawn_actor" else (s.get("to") if s.get("type") == "move_actor" else null)
			if mark == null:
				continue
			var to := Vector2(mark[0], mark[1])
			var from: Vector2 = at.get(s["id"], to)
			for i in 9:
				var p := from.lerp(to, i / 8.0)
				judged += 1
				assert_true(v._is_cell_walkable(Vector2i((p / TILE).floor())), "%s: '%s' is in scenery at %s" % [arch, s["id"], p])
			at[s["id"]] = to
		assert_gt(judged, 50, "CONTROL: %s has marks to judge" % arch)


func _director_with(actor_id: String) -> Array:
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	var a = CutsceneActor.build(actor_id, {"kind": "monster", "monster": "masterite_warden_medieval"})
	add_child_autofree(a)
	d._actors[actor_id] = a
	return [d, a]


func _feet(a) -> float:
	return (a._sprite.offset.y + a._sprite.get_rect().size.y * 0.5) * a._sprite.scale.y


func test_a_kneel_lowers_the_head_and_keeps_the_ground() -> void:
	var da := _director_with("warden")
	var a = da[1]
	assert_true(a._frames.get("0_0") is AtlasTexture, "the boss figure loads, not a placeholder")
	var standing: Rect2 = a._sprite.get_rect()
	await da[0]._step_kneel({"id": "warden", "down": true, "duration": 0.05})
	var kneeling: Rect2 = a._sprite.get_rect()
	assert_lt(kneeling.size.y, standing.size.y, "kneeling is shorter than standing")
	assert_gt(kneeling.position.y, standing.position.y, "the head comes down")
	assert_almost_eq(kneeling.end.y, standing.end.y, 0.01, "the ground stays where it is")
	await da[0]._step_kneel({"id": "warden", "down": false, "duration": 0.05})
	assert_eq(a._sprite.get_rect(), standing, "and rising gives the figure back")


func test_a_skip_lands_on_the_pose_and_the_exit() -> void:
	var da := _director_with("warden")
	da[0]._skipping = true
	da[0]._step_kneel({"id": "warden", "down": true, "duration": 60.0})
	assert_eq(da[1]._kneel, 1.0, "a skipped kneel is already down")
	da[0]._step_fade_actor({"id": "warden", "fade": 60.0})
	assert_eq(da[1].modulate.a, 1.0, "a skipped fade starts nothing")


func test_a_farewell_waits_for_the_village_it_is_staged_in() -> void:
	var consts: Dictionary = GameState.game_constants.duplicate(true)
	var flags: Dictionary = GameState.story_flags.duplicate(true)
	var loop = load("res://src/GameLoop.gd").new()
	for arch in VILLAGES:
		GameState.story_flags = {"w1_%s_defeated" % arch: true}
		GameState.game_constants = {"cutscene_flag_prologue_complete": true}
		loop._current_map_id = "overworld"
		assert_ne(loop._get_pending_story_cutscene(), "world1_%s_defeat" % arch, "%s: not out on the road" % arch)
	loop.free()
	GameState.game_constants = consts
	GameState.story_flags = flags
