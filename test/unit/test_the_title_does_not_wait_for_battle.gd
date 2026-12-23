extends GutTest

## The TV sat ~35 s on the splash loading scripts, ~23 of them the battle's, pulled in by a speed ladder that Settings and saves read. GameLoop now loads the battle behind the title there, up front everywhere else.

const Loop = preload("res://src/GameLoop.gd")
const GdSource := preload("res://test/unit/helpers/gd_source.gd")

var _kept: PackedScene


func before_each() -> void:
	_kept = Loop._battle_scene


func after_each() -> void:
	Loop._battle_scene = _kept


func test_nothing_outside_a_battle_preloads_the_battle_scene() -> void:
	var seen := 0
	for path in _scripts("res://src"):
		seen += 1
		var src := FileAccess.get_file_as_string(path)
		assert_false(src.contains("preload(\"res://src/battle/BattleScene"), "%s makes the title wait for the whole battle" % path)
	assert_gt(seen, 300, "CONTROL: src/ was read")
	assert_null(RegEx.create_from_string("\\bBattleAnimator\\.(?!gd\")").search(GdSource.code_of("res://src/GameLoop.gd")),
		"GameLoop names BattleAnimator, which loads it at boot")


## Continue, New Game and every save run these; a load() there would wait for the whole battle, on the first press.
func test_loading_a_save_does_not_load_the_battle() -> void:
	for path in ["res://src/meta/GameState.gd", "res://src/save/SaveSystem.gd", "res://src/ui/SettingsMenu.gd", "res://src/ui/TitleScreen.gd"]:
		var src: String = GdSource.code_of(path)
		assert_gt(src.length(), 1000, "CONTROL: %s was read" % path)
		assert_false(src.contains("load(\"res://src/battle/BattleScene"), "%s loads the whole battle" % path)


func test_a_tv_boot_skips_the_canaries_that_load_the_battle() -> void:
	assert_eq(Loop.boot_canaries(true), [], "a TV loads no canary script before its title")
	assert_true(Loop.boot_canaries(false).has("res://src/battle/BattleScene.gd"), "a desktop still checks the battle script at boot")


func test_the_battle_scene_and_the_save_share_one_formation() -> void:
	var scene: GDScript = load("res://src/battle/BattleScene.gd")
	var was: int = BattleFormation.current
	scene.current_formation = 2
	assert_eq(GameState._read_party_formation(), 2, "the row chosen in battle is the row saved")
	GameState._write_party_formation(99)
	assert_eq(scene.current_formation, BattleFormation.NAMES.size() - 1, "a saved row out of range is clamped to the last one")
	assert_eq(scene.PartyFormation.size(), BattleFormation.NAMES.size(), "every formation has its name")
	BattleFormation.current = was


func test_a_desktop_holds_the_battle_before_the_title() -> void:
	assert_not_null(_kept, "GameLoop loaded the battle scene when it started")


func test_a_fight_during_the_warm_up_waits_for_it() -> void:
	Loop._battle_scene = null
	Loop.warm_battle_scene()
	Loop.warm_battle_scene()
	var res: PackedScene = Loop.battle_scene_res()
	assert_true(res != null and res.can_instantiate(), "the fight gets its scene from the warm-up")
	assert_same(Loop.battle_scene_res(), res, "and the same one next time")


func test_a_fight_with_no_warm_up_still_gets_its_scene() -> void:
	Loop._battle_scene = null
	var res: PackedScene = Loop.battle_scene_res()
	assert_true(res != null and res.can_instantiate(), "loaded on the spot")


func test_the_battle_scene_and_the_ladder_share_one_rung() -> void:
	var scene: GDScript = load("res://src/battle/BattleScene.gd")
	var was: int = BattleSpeed.index
	scene._battle_speed_index = 4
	assert_eq(BattleSpeed.index, 4, "a rung set in battle is the rung saved")
	BattleSpeed.index = 2
	assert_eq(scene._battle_speed_index, 2, "and a rung loaded from settings is the battle's")
	BattleSpeed.index = was


func _scripts(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir + "/" + d))
	return out
