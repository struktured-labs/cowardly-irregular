extends GutTest
## A Muse lands on her solo's first beat, often while the player is choosing. Her effect was real, and the enemy panel went on saying only "Healthy" until somebody
## acted (cowir-cutscenes' muse_solo.png, 2026-12-23: both slimes hit by two Muses, the panel unchanged).

const Fixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")


class Quiet extends "res://src/battle/BattleScene.gd":
	func _start_test_battle() -> void:
		pass


var _guard = null


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()


func after_each() -> void:
	_guard.restore()


func _person(who: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 500, "max_mp": 10, "attack": 10, "defense": 10, "magic": 10, "magic_defense": 10, "speed": 10})
	c.job = {"id": "fighter", "name": who}
	add_child_autofree(c)
	return c


func _words(node: Node) -> String:
	var out := ""
	if node is RichTextLabel or node is Label:
		out += node.text + "\n"
	for child in node.get_children():
		out += _words(child)
	return out


func test_the_panel_names_what_she_did_without_waiting_for_a_turn() -> void:
	var hero := _person("Fighter")
	var foe := _person("Slime")
	foe.set_meta("monster_type", "slime")
	var scene = Fixture.build(Quiet)
	scene.party_members.assign([hero])
	scene.test_enemies.assign([foe])
	add_child_autofree(scene)
	BattleManager.player_party.assign([hero])
	BattleManager.enemy_party.assign([foe])
	BattleManager.all_combatants.assign([hero, foe])
	BattleManager.current_state = BattleManager.BattleState.PLAYER_SELECTING
	scene._create_battle_sprites()
	scene._update_ui()
	await get_tree().process_frame
	var panel: Node = scene._ui_manager._enemy_status_boxes[0]
	var word: String = StatNames.short_code("defense")
	assert_string_contains(_words(panel), "Healthy", "CONTROL: the slime's own box is being read")
	assert_false(_words(panel).contains(word + "-"), "CONTROL: nothing on him yet")
	var touched: Array = MuseSystem.apply(MuseSystem.muse("basso"), [hero], [foe])
	assert_eq(touched, [foe], "CONTROL: Basso's effect lands on the slime")
	scene._on_muse_answered("basso", touched)
	await get_tree().process_frame
	assert_string_contains(_words(panel), word + "-", "his lowered guard is in the panel, with no turn taken since")
