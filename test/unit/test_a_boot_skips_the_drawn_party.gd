extends GutTest
## The pre-art sprites are drawn by code no job or monster needs: each has a sheet. The loader preloaded 68 KB of it, the battle 313 KB.

const Loader := preload("res://src/battle/sprites/HybridSpriteLoader.gd")
const Animator := preload("res://src/battle/BattleAnimator.gd")
const Scene := preload("res://src/battle/BattleScene.gd")
## The same three as Script objects: a preloaded class_name is the class, which has no resource_path or constant map to ask.
const LOADER_PATH := "res://src/battle/sprites/HybridSpriteLoader.gd"
const ANIMATOR_PATH := "res://src/battle/BattleAnimator.gd"
const SCENE_PATH := "res://src/battle/BattleScene.gd"
const GdSource := preload("res://test/unit/helpers/gd_source.gd")


func test_the_loader_does_not_pull_the_drawn_party_in() -> void:
	var held: Array[String] = []
	var consts: Dictionary = (load(LOADER_PATH) as Script).get_script_constant_map()
	assert_true(consts.has("DRAWN_PARTY"), "CONTROL: the constants are readable")
	for name in consts:
		if consts[name] is Script:
			held.append((consts[name] as Script).resource_path)
	assert_false(held.has(Loader.DRAWN_PARTY), "preloaded again: %s" % [held])


func test_a_job_without_a_sheet_is_still_drawn() -> void:
	var frames: SpriteFrames = Loader.load_sprite_frames(null, "no_such_job")
	assert_not_null(frames)
	assert_gt(frames.get_frame_count(&"idle"), 0, "the fallback still draws an idle")


func test_every_job_has_a_sheet_so_the_fallback_is_not_a_players_first_wait() -> void:
	var sheets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))["sheets"]
	var missing: Array = JobSystem.jobs.keys().filter(func(id): return not sheets.has(id))
	assert_gt(JobSystem.jobs.size(), 10, "CONTROL: the jobs loaded")
	assert_eq(missing, [], "this job would load the fallback in the middle of a fight")


func test_the_battle_does_not_pull_the_drawn_sprites_in() -> void:
	var drawn: Array = [Animator.DRAWN_PARTY, Animator.DRAWN_MONSTERS, Animator.DRAWN_MONSTERS_EXTRA, Loader.DRAWN_PARTY]
	var held: Array[String] = []
	for path in [ANIMATOR_PATH, SCENE_PATH]:
		for value in (load(path) as Script).get_script_constant_map().values():
			if value is Script and (value as Script).resource_path in drawn:
				held.append((value as Script).resource_path)
	assert_eq(held, [] as Array[String], "every fight would load 313 KB of drawing code again")
	## A class_name in the code pulls its script in just as a preload does.
	for path in [ANIMATOR_PATH, SCENE_PATH]:
		var code: String = GdSource.code_of(path)
		assert_true(code.contains("DRAWN_MONSTERS"), "CONTROL: %s was read" % path)
		assert_false(RegEx.create_from_string("\\b(MonsterSprites|MonsterSpritesExtra|PartySprites|SnesPartySprites)\\.(?!gd\\b)").search(code) != null, "%s names a drawn class" % path)


func test_every_monster_has_a_sheet_so_no_fight_waits_for_the_fallback() -> void:
	var sheets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))["monster_sheets"]
	var monsters: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	var ids: Array = monsters.keys().filter(func(id): return not str(id).begins_with("_"))
	assert_gt(ids.size(), 100, "CONTROL: the monsters loaded")
	assert_eq(ids.filter(func(id): return not sheets.has(id)), [], "this monster would load the fallback in the middle of a fight")


func test_the_drawn_monsters_still_draw() -> void:
	assert_gt(Animator.create_slime_sprite_frames().get_frame_count(&"idle"), 0, "MonsterSprites")
	assert_gt(Animator.create_hero_sprite_frames().get_frame_count(&"idle"), 0, "PartySprites")
	assert_gt(load(Animator.DRAWN_MONSTERS_EXTRA).create_spiteful_crow_sprite_frames().get_frame_count(&"idle"), 0, "MonsterSpritesExtra")
	var scene = autofree(Scene.new())
	assert_gt(scene._get_monster_sprite_frames("no_such_monster").get_frame_count(&"idle"), 0, "an unknown monster is still a slime")


func test_entering_an_area_draws_none_of_them() -> void:
	## Every area entry on desktop and web drew the old stand-ins for its monsters and the party, pixel by pixel, for sheets to replace.
	var code: String = GdSource.code_of("res://src/GameLoop.gd")
	assert_true(code.contains("func _start_exploration("), "CONTROL: GameLoop was read")
	assert_false(code.contains("_prewarm_area_sprites"), "the area entry draws stand-ins again")


func test_every_drawn_fallback_names_a_function_that_is_there() -> void:
	## load(path).create_x() is not checked when the script is parsed: a wrong name would show only when somebody needed it.
	## test_monster_sprite_generation_coverage draws every monster one; the party's three are drawn here.
	var paths := {"DRAWN_PARTY": Animator.DRAWN_PARTY, "DRAWN_MONSTERS": Animator.DRAWN_MONSTERS, "DRAWN_MONSTERS_EXTRA": Animator.DRAWN_MONSTERS_EXTRA}
	var has := {}
	for key in paths:
		has[key] = (load(paths[key]) as Script).get_script_method_list().map(func(m): return m["name"])
	var calls := RegEx.create_from_string("load\\((?:BattleAnimatorClass\\.)?(DRAWN_\\w+)\\)\\.(\\w+)\\(")
	var seen := 0
	var wrong: Array[String] = []
	for path in [ANIMATOR_PATH, SCENE_PATH]:
		for hit in calls.search_all(GdSource.code_of(path)):
			seen += 1
			if hit.get_string(2) not in has[hit.get_string(1)]:
				wrong.append("%s: %s has no %s()" % [path.get_file(), hit.get_string(1), hit.get_string(2)])
	assert_gte(seen, 80, "CONTROL: the calls were found")
	assert_eq(wrong, [] as Array[String])
	assert_not_null(Animator.create_hero_sprite_frames())
	assert_not_null(Animator.create_mage_sprite_frames())
	assert_not_null(Animator.create_thief_sprite_frames())
