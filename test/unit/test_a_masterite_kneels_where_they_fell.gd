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
			assert_lt(Vector2(boss[0]["at"][0], boss[0]["at"][1]).distance_to(foe.global_position), 64.0, "%s kneels within a step or two of the fight (the Arbiter: beside the cart, not in it)" % arch)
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
	var a = CutsceneActor.build(actor_id, {"kind": "monster", "monster": "masterite_%s_medieval" % actor_id})
	add_child_autofree(a)
	d._actors[actor_id] = a
	return [d, a]


func _feet(a) -> float:
	return (a._sprite.offset.y + a._sprite.get_rect().size.y * 0.5) * a._sprite.scale.y


func test_a_kneel_lowers_the_head_and_keeps_the_ground() -> void:
	var da := _director_with("arbiter")  # has no drawn pose, so the figure itself sinks
	assert_null(da[1]._kneel_pose, "CONTROL: no pose for the Arbiter")
	var a = da[1]
	assert_true(a._frames.get("0_0") is AtlasTexture, "the boss figure loads, not a placeholder")
	var standing: Rect2 = a._sprite.get_rect()
	await da[0]._step_kneel({"id": "arbiter", "down": true, "duration": 0.05})
	var kneeling: Rect2 = a._sprite.get_rect()
	assert_lt(kneeling.size.y, standing.size.y, "kneeling is shorter than standing")
	assert_gt(kneeling.position.y, standing.position.y, "the head comes down")
	assert_almost_eq(kneeling.end.y, standing.end.y, 0.01, "the ground stays where it is")
	await da[0]._step_kneel({"id": "arbiter", "down": false, "duration": 0.05})
	assert_eq(a._sprite.get_rect(), standing, "and rising gives the figure back")


func test_a_skip_lands_on_the_pose_and_the_exit() -> void:
	var da := _director_with("warden")
	da[0]._skipping = true
	da[0]._step_kneel({"id": "warden", "down": true, "duration": 60.0})
	assert_eq(da[1]._kneel, 1.0, "a skipped kneel is already down")
	da[0]._step_fade_actor({"id": "warden", "fade": 60.0})
	assert_eq(da[1].modulate.a, 1.0, "a skipped fade starts nothing")


## Winning and leaving before the scene plays: the road goes on as if the fight had no scene, and the scene is there on a return.
func test_leaving_early_blocks_nothing_and_loses_nothing() -> void:
	var consts: Dictionary = GameState.game_constants.duplicate(true)
	var flags: Dictionary = GameState.story_flags.duplicate(true)
	var loop = load("res://src/GameLoop.gd").new()
	var road := ["overworld", "harmonia_village", "castle_harmonia", "fire_dragon_cave", "suburban_overworld"]
	var past := {"cutscene_flag_prologue_complete": true, "cutscene_flag_chapter1_complete": true, "cutscene_flag_chapter4_complete": true,
		"cutscene_flag_rat_king_defeated": true, "cutscene_flag_world1_mordaine_watch_road_complete": true}
	var some_beat := false
	for arch in VILLAGES:
		for map_id in road:
			loop._current_map_id = map_id
			GameState.game_constants = past.duplicate(true)
			GameState.story_flags = {}
			var without: String = loop._get_pending_story_cutscene()
			some_beat = some_beat or without != ""
			GameState.game_constants = past.duplicate(true)
			GameState.story_flags = {"w1_%s_defeated" % arch: true}
			assert_eq(loop._get_pending_story_cutscene(), without, "%s beaten, now in %s: the story is what it would have been" % [arch, map_id])
		loop._current_map_id = "%s_village" % VILLAGES[arch].to_lower()
		var intro := str(loop._VILLAGE_INTROS.get(loop._current_map_id, ""))
		if intro != "":
			GameState.game_constants["cutscene_flag_%s_complete" % intro] = true
		assert_eq(loop._get_pending_story_cutscene(), "world1_%s_defeat" % arch, "%s still says goodbye on a return" % arch)
	assert_true(some_beat, "CONTROL: the road has story beats of its own to compare")
	loop.free()
	GameState.game_constants = consts
	GameState.story_flags = flags


## The fragment is found where the fight was, and the king is met in the castle: the backdrop is the place itself. The Theater has no such place.
func test_a_live_backdrop_is_the_place_and_a_replay_shows_the_still() -> void:
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	for id in ["fragment_warden", "fragment_tempo", "fragment_arbiter", "fragment_curator", "chapter9"]:
		var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_%s.json" % id))
		d._replay = false
		assert_true(d._wants_live_backdrop(scene), "%s shows where the player stands" % id)
		d._replay = true
		assert_false(d._wants_live_backdrop(scene), "%s shows its still in the Theater" % id)
		assert_true(d._try_load_backdrop_image(scene), "and has one")
	d._replay = false
	assert_false(d._wants_live_backdrop({"background": "throne_room"}), "CONTROL: a scene that does not ask keeps its still")


## The words put the king in a small room with one chair; until this the picture behind them was the throne room (2026-12-23).
func test_the_king_is_met_in_his_small_room() -> void:
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	var steps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_chapter9.json"))["steps"]
	var turns: Array = steps.filter(func(s): return s["type"] == "set_background")
	assert_eq(turns.size(), 1, "CONTROL: the scene changes rooms once")
	d._step_set_background(turns[0])
	var shown: Texture2D = d._background_texture.texture
	assert_eq(shown.resource_path.get_file(), "kings_small_room.png", "his own room")
	var gone: Dictionary = turns[0].duplicate()
	gone["still"] = "no_such_still"
	d._step_set_background(gone)
	assert_ne(d._background_texture.texture, shown, "and a missing picture falls back to its colours")
	assert_true(d._background_texture.visible)
	var at := steps.find(turns[0])
	assert_true(str(steps.slice(at).filter(func(s): return s["type"] == "narration")[0].get("text", "")).contains("one good chair"), "it opens on the line that describes it")
