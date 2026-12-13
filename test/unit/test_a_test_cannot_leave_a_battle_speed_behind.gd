extends GutTest

## .856: a lane sandbox booted at 4x because test_an_open_boss_line_never_holds_an_autobattle_fight set rung 4 and its BattleState guard did not
## restore it; a later save_settings() wrote the static to settings.json. The guard now snapshots the rung and GameState.default_battle_speed.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SceneScript := preload("res://src/battle/BattleScene.gd")
const SETTINGS := "user://settings.json"

var _outer_index := 0
var _outer_default := 0.0


func before_each() -> void:
	_outer_index = SceneScript._battle_speed_index
	_outer_default = GameState.default_battle_speed


func after_each() -> void:
	SceneScript._battle_speed_index = _outer_index
	GameState.default_battle_speed = _outer_default


func _other_rung(than: int) -> int:
	return (than + 3) % SceneScript.BATTLE_SPEEDS.size()


func _settings_bytes() -> String:
	return FileAccess.get_file_as_string(SETTINGS) if FileAccess.file_exists(SETTINGS) else "<absent>"


func test_the_guard_puts_back_the_rung_a_test_set() -> void:
	var prior: int = SceneScript._battle_speed_index
	var guard = BattleStateGuard.new()
	guard.snapshot()
	var moved := _other_rung(prior)
	SceneScript._battle_speed_index = moved
	assert_ne(SceneScript._battle_speed_index, prior, "CONTROL: the test really moved the rung")
	guard.restore()
	assert_eq(SceneScript._battle_speed_index, prior, "the rung a test set must not outlive it: save_settings() writes this static to disk")
	assert_eq(SaveSystem.BATTLE_SCENE_SCRIPT._battle_speed_index, prior, "and the value save_settings() would serialise is the prior one")


func test_the_guard_puts_back_the_options_speed() -> void:
	var prior: float = GameState.default_battle_speed
	var guard = BattleStateGuard.new()
	guard.snapshot()
	GameState.default_battle_speed = prior + 1.0
	guard.restore()
	assert_eq(GameState.default_battle_speed, prior, "the Options speed a test set must not outlive it either")


func test_the_guard_restores_the_prior_rung_not_the_default() -> void:
	var dirty := _other_rung(SceneScript.DEFAULT_BATTLE_SPEED_INDEX)
	SceneScript._battle_speed_index = dirty
	var guard = BattleStateGuard.new()
	guard.snapshot()
	SceneScript._battle_speed_index = SceneScript.DEFAULT_BATTLE_SPEED_INDEX
	guard.restore()
	assert_eq(SceneScript._battle_speed_index, dirty, "a conduit, not a barrier: it restores what it found, so an upstream leaker stays findable")


func test_a_real_speed_change_under_the_guard_leaves_settings_untouched() -> void:
	var before := _settings_bytes()
	var prior: int = SceneScript._battle_speed_index
	var guard = BattleStateGuard.new()
	guard.snapshot()
	var scene = autofree(load("res://test/unit/helpers/battle_scene_fixture.gd").build())
	add_child(scene)
	await get_tree().process_frame
	scene._apply_battle_speed_index(_other_rung(prior))
	assert_ne(SceneScript._battle_speed_index, prior, "CONTROL: the scene's own speed path moved the rung")
	guard.restore()
	assert_eq(SceneScript._battle_speed_index, prior, "the scene's speed path is put back by the guard")
	assert_eq(_settings_bytes(), before, "settings.json is untouched by a guarded speed change")
