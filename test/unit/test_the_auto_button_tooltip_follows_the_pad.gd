extends GutTest

## The battle's AUTO button tooltip names the controller's autobattle toggle ("Same as <button> / F6.").
## It was derived once, when the button was built, so a pad that woke or slept mid-battle, or a rebind,
## left it naming the old button. It now re-derives through PadCaptionRefresh. Built on a REAL BattleScene.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _guard


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()


func after_each() -> void:
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _button() -> Button:
	var scene = SCENE.instantiate()
	scene.encounter_enemies = ["goblin"]
	add_child_autofree(scene)
	await wait_frames(6)
	return scene.find_child("AutoToggleButton", true, false) as Button


func test_the_tooltip_is_built_from_the_helper() -> void:
	var b: Button = await _button()
	assert_not_null(b, "CONTROL: the battle builds its AUTO button")
	if b == null:
		return
	assert_eq(b.tooltip_text, BattleUIManager.auto_toggle_tooltip(), "the tooltip comes from the derived helper")
	assert_true(b.tooltip_text.ends_with(" / F6."), "the keyboard half survives")


func test_the_tooltip_follows_a_pad_or_binding_change() -> void:
	var b: Button = await _button()
	assert_not_null(b, "CONTROL: the battle builds its AUTO button")
	if b == null:
		return
	for fire in [func(): InputProfileManager.input_device_changed.emit(true), func(): InputProfileManager.bindings_changed.emit()]:
		b.tooltip_text = "ZZZ_STALE"
		await get_tree().process_frame
		assert_eq(b.tooltip_text, "ZZZ_STALE", "CONTROL: with nothing fired the sentinel survives")
		fire.call()
		await get_tree().process_frame
		await get_tree().process_frame
		assert_eq(b.tooltip_text, BattleUIManager.auto_toggle_tooltip(), "a pad or binding change left the AUTO tooltip naming the old button")
