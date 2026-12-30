extends GutTest

## A fight's files load on worker threads while its transition plays (slow on the TV, 2026-12-27). It only helps if it names the files the battle really reads.

const Loader := preload("res://src/battle/sprites/HybridSpriteLoader.gd")
const Preloader := preload("res://src/battle/BattlePreloader.gd")
const Background := preload("res://src/battle/BattleBackground.gd")
const GameLoopScript := preload("res://src/GameLoop.gd")
const STARTERS := ["fighter", "cleric", "mage", "rogue", "bard"]

var _world := 1


func before_each() -> void:
	_world = GameState.current_world


func after_each() -> void:
	GameState.current_world = _world


func _preloader() -> Node:
	var p: Node = Preloader.new()
	p.enabled = true
	add_child_autofree(p)
	return p


func _files_drawn_by(frames: SpriteFrames) -> Array:
	var out: Array = []
	for anim in frames.get_animation_names():
		for i in frames.get_frame_count(anim):
			var atlas := frames.get_frame_texture(anim, i) as AtlasTexture
			if atlas and atlas.atlas and not out.has(atlas.atlas.resource_path):
				out.append(atlas.atlas.resource_path)
	return out


func test_every_party_sheet_a_battle_draws_is_named() -> void:
	for world in [1, 2, 4]:
		GameState.current_world = world
		for job in STARTERS:
			var named := Loader.job_battle_files(job)
			var drawn := _files_drawn_by(Loader.load_sprite_frames(null, job))
			assert_gt(drawn.size(), 5, "CONTROL: %s draws from several sheets in world %d" % [job, world])
			for path in drawn:
				assert_true(named.has(path), "world %d: %s is drawn by %s and would still load late" % [world, path, job])


func test_every_monster_sheet_a_battle_draws_is_named() -> void:
	Loader._load_manifest()
	var checked := 0
	for id in ["slime", "bat", "goblin", "skeleton", "cave_rat", "cave_rat_king", "fire_dragon"]:
		var frames := Loader.load_monster_sprite_frames(id)
		if frames == null:
			continue
		checked += 1
		GameState.current_world = 1
		var named := Loader.monster_battle_files(id)
		for path in _files_drawn_by(frames):
			assert_true(named.has(path), "%s is drawn by %s and would still load late" % [path, id])
	assert_gt(checked, 4, "CONTROL: the sample has sheets")


func test_a_costume_is_named_in_its_own_world() -> void:
	GameState.current_world = 2
	Loader._load_manifest()
	assert_true(Loader._monster_manifest.has("slime_suburban"), "CONTROL: the slime has a world 2 costume")
	assert_eq(Loader.monster_battle_files("slime"), PackedStringArray([str(Loader._monster_manifest["slime_suburban"]["path"])]))


func test_the_backdrop_is_named() -> void:
	var plains := Background.backdrop_files("plains", "overworld")
	assert_gt(plains.size(), 2, "a layered backdrop names each of its layers")
	assert_eq(Background.backdrop_files("ice", "overworld").size(), 1, "a painted one names its one picture")
	for path in plains:
		assert_true(ResourceLoader.exists(path), path)


func test_the_same_terrain_words_still_mean_the_same_ground() -> void:
	assert_eq(Background.terrain_named("lava_cave"), Background.TerrainType.CAVE)
	assert_eq(Background.terrain_named("Swamp"), Background.TerrainType.SWAMP)
	assert_eq(Background.terrain_named("nowhere"), Background.TerrainType.PLAINS)


func test_an_enemy_is_loaded_as_its_species() -> void:
	var elite := "slime" + str(EncounterSystem.ELITE_SUFFIX)
	var leveled := "bat" + str(EncounterSystem.LEVEL_MARK) + "7"
	assert_eq(GameLoopScript.enemy_base_ids([elite, leveled, {"type": "goblin"}, {"id": "imp"}]), ["slime", "bat", "goblin", "imp"])


func test_a_coming_fight_is_read_ahead_and_let_go() -> void:
	var p := _preloader()
	p.keeps_party = false
	p.ready_fight(["fighter"], ["slime"], "plains", "overworld", "medieval")
	await p.settled()
	var files: Array = Array(Loader.job_battle_files("fighter")) + Array(Loader.monster_battle_files("slime"))
	for path in files:
		assert_true(p._party_files.has(path) or p._fight_files.has(path), "%s was not read ahead" % path)
	assert_true(p._queue.is_empty() and p._in_flight.is_empty(), "settled() returned with work left")
	p.release_fight()
	assert_eq(p._party_files.size() + p._fight_files.size(), 0, "off the TV nothing outlives the fight")


func test_the_tv_keeps_the_party_and_only_the_party() -> void:
	var p := _preloader()
	p.keeps_party = true
	p.keep_party(["fighter", "mage"])
	await p.settled()
	p.ready_fight(["fighter", "mage"], ["slime"], "plains", "overworld", "medieval")
	await p.settled()
	p.release_fight()
	assert_eq(p._fight_files.size(), 0, "the monsters go with their fight")
	assert_eq(p._party_files.size(), Loader.job_battle_files("fighter").size() + Loader.job_battle_files("mage").size())
	p.keep_party(["fighter"])
	await p.settled()
	assert_eq(p._party_files.size(), Loader.job_battle_files("fighter").size(), "a job nobody has any more is let go")


func test_the_field_reads_one_file_at_a_time() -> void:
	var p := _preloader()
	p.keeps_party = true
	p.keep_party(["fighter", "mage"])
	for i in 6:
		await get_tree().process_frame
		assert_lte(p._in_flight.size(), Preloader.FIELD_LOADS, "the walk shares the cores with these reads")
	await p.settled()


func test_a_layer_is_measured_once() -> void:
	Background._used_rects.clear()
	var tex := load("res://assets/battle_backdrops/layered/w1_plains/hills.png") as Texture2D
	var first := Background.drawn_region(tex, Vector2(320, 180), 1, 0.0)
	assert_eq(first, Rect2(0, 28, 320, 152), "CONTROL: the hills start 28 rows down")
	Background._used_rects[tex.resource_path] = Rect2(1, 2, 3, 4)
	assert_eq(Background.drawn_region(tex, Vector2(320, 180), 1, 0.0), Rect2(1, 2, 3, 4), "asked again it reads the picture back again")
	Background._used_rects.clear()


func test_the_loads_start_before_the_transition() -> void:
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var body := src.substr(src.find("func _on_exploration_battle_triggered"))
	body = body.substr(0, body.find("\nfunc ", 1))
	var ready_at := body.find("preloader.ready_fight(")
	var play_at := body.find("await BattleTransition.play_battle_transition(")
	assert_gt(ready_at, -1)
	assert_lt(ready_at, play_at, "loading after the animation is the wait this removed")
	assert_lt(play_at, body.find("await preloader.settled()"), "and the battle is built once the files are in")
