extends GutTest

## The TV sat ~35 s on the splash loading scripts, ~23 of them the battle's, pulled in by a speed ladder that Settings and saves read. GameLoop now loads the battle behind the title there, up front everywhere else.

const Loop = preload("res://src/GameLoop.gd")
const GdSource := preload("res://test/unit/helpers/gd_source.gd")

var _kept: Dictionary


func before_each() -> void:
	_kept = Loop._late
	Loop._late = _kept.duplicate()


func after_each() -> void:
	Loop._late = _kept


func test_nothing_outside_a_battle_preloads_the_battle_scene() -> void:
	var seen := 0
	for path in _scripts("res://src"):
		seen += 1
		var src := FileAccess.get_file_as_string(path)
		assert_false(src.contains("preload(\"res://src/battle/BattleScene"), "%s makes the title wait for the whole battle" % path)
	assert_gt(seen, 300, "CONTROL: src/ was read")
	## A class name loads its script when the namer loads; these are what boot (GameLoop, the autoloads, the hints) must not name.
	var late := RegEx.create_from_string("\\b(BattleAnimator|OverworldMenu|CutsceneDirector|HeadlessBattleResolver|BattleCommandMenu|OverworldScene|BaseVillage)\\b(?!\"|/)")
	for path in ["res://src/GameLoop.gd", "res://src/battle/BattleManager.gd", "res://src/ui/TutorialHints.gd", "res://src/ui/HowToPlayOverlay.gd"]:
		for line in GdSource.code_of(path).split("\n"):
			var m := late.search(RegEx.create_from_string("\"[^\"]*\"").sub(line, "", true))
			assert_null(m, "%s names %s, which loads it at boot: %s" % [path.get_file(), m.get_string(1) if m else "", line.strip_edges()])


## Continue, New Game and every save run these; a load() there would wait for the whole battle, on the first press.
func test_loading_a_save_does_not_load_the_battle() -> void:
	for path in ["res://src/meta/GameState.gd", "res://src/save/SaveSystem.gd", "res://src/ui/SettingsMenu.gd", "res://src/ui/TitleScreen.gd"]:
		var src := FileAccess.get_file_as_string(path)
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


func test_a_desktop_holds_every_late_path_before_the_title() -> void:
	assert_gt(Loop.LATE_PATHS.size(), 1, "CONTROL: something is late on a TV")
	for path in Loop.LATE_PATHS:
		assert_true(_kept.has(path), "GameLoop loaded %s when it started" % path)


## A press during the warm-up gets the resource being loaded, and the same one next time.
func test_a_press_during_the_warm_up_waits_for_it() -> void:
	for path in Loop.LATE_PATHS:
		Loop._late = {}
		ResourceLoader.load_threaded_request(path)
		var res: Resource = Loop.late(path)
		assert_not_null(res, "%s comes out of the warm-up" % path)
		assert_same(Loop.late(path), res, "%s is the same one next time" % path)


func test_a_press_with_no_warm_up_still_gets_it() -> void:
	for path in Loop.LATE_PATHS:
		Loop._late = {}
		assert_not_null(Loop.late(path), "%s loads on the spot" % path)
	assert_true(Loop.battle_scene_res().can_instantiate(), "and a fight can start")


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
