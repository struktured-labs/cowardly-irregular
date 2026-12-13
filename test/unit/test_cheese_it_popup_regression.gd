extends GutTest

## struktured 2026-11-30: "maybe we need a cheese animation to pop up on the screen"
## when the Rat King yells Cheese It!. The wedge appears only when the wall can
## actually spawn — a refused recast still gets the title card, not the cheese —
## and the node frees itself after the pop. Turbo and autogrind skip the splash
## so a grind is not waiting on a 1s tween.

const Fixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")

var _guard
var _scene: Node = null


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()


func after_each() -> void:
	_guard.restore()


func _king() -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Cave Rat King"
	c.max_mp = 99
	c.current_mp = 99
	c.max_hp = 1250
	c.current_hp = 1250
	c.is_alive = true
	c.job = {"id": "cave_rat_king", "abilities": ["cheese_it"]}
	c.set_meta("monster_type", "cave_rat_king")
	return c


func _make_scene() -> Node:
	_scene = Fixture.build()
	add_child_autofree(_scene)
	await get_tree().process_frame
	_scene.turbo_mode = false
	_scene.autogrind_console_mode = false
	return _scene


func _fire(scene: Node, king: Combatant) -> void:
	BattleManager.enemy_party = [king]
	BattleManager.player_party = []
	scene._on_action_executing(king, {"type": "ability", "ability_id": "cheese_it"})


func test_the_wedge_pops_when_cheese_it_fires() -> void:
	var scene: Node = await _make_scene()
	var king := _king()
	_fire(scene, king)
	await get_tree().process_frame
	var popup := scene.get_node_or_null("UI/CheeseItPopup")
	assert_not_null(popup, "Cheese It! that is allowed raises the cheese wedge")
	if popup:
		assert_not_null(popup.get_node_or_null("Wedge"), "the splash holds the wedge sprite")


func test_a_refused_recast_does_not_raise_the_wedge() -> void:
	var scene: Node = await _make_scene()
	var king := _king()
	# Cap is 2; spending it is a refused recast (standing wall / cooldown are the other gates).
	king.set_meta("cheese_it_uses", 2)
	_fire(scene, king)
	await get_tree().process_frame
	assert_null(scene.get_node_or_null("UI/CheeseItPopup"),
		"a refused Cheese It! must not raise the wedge")


func test_the_wedge_frees_itself() -> void:
	var scene: Node = await _make_scene()
	var king := _king()
	_fire(scene, king)
	await get_tree().process_frame
	var popup := scene.get_node_or_null("UI/CheeseItPopup")
	assert_not_null(popup, "CONTROL: the wedge spawned so a missing free is about the tween, not a missed spawn")
	if popup != null:
		await wait_for_signal(popup.tree_exited, float(scene.CHEESE_POPUP_SECS) + 1.0)
	assert_false(is_instance_valid(popup), "the wedge frees itself after the pop")


func test_turbo_and_autogrind_skip_the_wedge() -> void:
	var scene: Node = await _make_scene()
	var king := _king()
	BattleManager.enemy_party = [king]
	BattleManager.player_party = []
	scene.turbo_mode = true
	scene._on_action_executing(king, {"type": "ability", "ability_id": "cheese_it"})
	await get_tree().process_frame
	assert_null(scene.get_node_or_null("UI/CheeseItPopup"), "turbo skips the cheese splash")
	scene.turbo_mode = false
	scene.autogrind_console_mode = true
	scene._on_action_executing(king, {"type": "ability", "ability_id": "cheese_it"})
	await get_tree().process_frame
	assert_null(scene.get_node_or_null("UI/CheeseItPopup"), "autogrind skips the cheese splash")
