extends GutTest
## A grind round is chosen inside one frame: seven fighters, and each one's turn rebuilt the turn-order strip and both side panels.
## Only the last picture was ever drawn. .930's closing probe: one slow frame a round, ~600 new nodes, right at "Execution Phase".

const Fixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")


class Counted extends "res://src/battle/BattleScene.gd":
	var strips: int = 0
	var panels: int = 0
	func _start_test_battle() -> void:
		pass
	func _update_turn_info() -> void:
		strips += 1
		super._update_turn_info()
	func _update_ui() -> void:
		panels += 1
		super._update_ui()


var _guard = null
var _persist: bool
var _enabled: Dictionary


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_persist = AutobattleSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true
	_enabled = AutobattleSystem.autobattle_enabled.duplicate()


func after_each() -> void:
	AutobattleSystem.autobattle_enabled = _enabled
	AutobattleSystem._test_disable_persistence = _persist
	_guard.restore()


func _person(who: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 5000, "max_mp": 10, "attack": 10, "defense": 10, "magic": 10, "magic_defense": 10, "speed": 10})
	c.job = {"id": "fighter", "name": who}
	add_child_autofree(c)
	return c


func _stage(auto: bool) -> Array:
	var party: Array = [_person("Fighter"), _person("Cleric"), _person("Rogue"), _person("Mage"), _person("Bard")]
	var foe := _person("Slime")
	foe.set_meta("monster_type", "slime")
	var scene = Fixture.build(Counted)
	scene.party_members.assign(party)
	scene.test_enemies.assign([foe])
	add_child_autofree(scene)
	var bm = BattleManager
	bm.player_party.assign(party)
	bm.enemy_party.assign([foe])
	bm.all_combatants.assign(party + [foe])
	bm.pending_actions.clear()
	bm.execution_order.clear()
	bm.selection_order.assign(party)
	bm.selection_index = 0
	bm.current_state = bm.BattleState.SELECTION_PHASE
	scene._create_battle_sprites()
	for m in party:
		AutobattleSystem.autobattle_enabled[bm._get_character_id(m)] = auto
	await get_tree().process_frame
	scene.strips = 0
	scene.panels = 0
	return [scene, party, foe]


## The five picks alone: the scene's handlers fired the way BattleManager fires them, inside one frame.
func _five_picks(scene, party: Array, auto: bool) -> void:
	for m in party:
		BattleManager.current_combatant = m
		BattleManager.opening_auto_turn = auto
		scene._on_selection_turn_started(m)
		BattleManager.opening_auto_turn = false
		scene._on_selection_turn_ended(m)


func test_five_automatic_picks_paint_once() -> void:
	var s: Array = await _stage(true)
	var scene = s[0]
	_five_picks(scene, s[1], true)
	assert_eq(scene.strips, 0, "nothing is painted while the picks are still being made")
	await get_tree().process_frame
	assert_eq(scene.strips, 1, "the turn order is rebuilt once for the round, not once per fighter")
	assert_eq(scene.panels, 1, "and so are the side panels")
	assert_string_contains(scene.turn_info.text, "Bard", "the picture is the last pick's, the one that used to survive")


func test_a_players_own_turn_is_painted_at_once() -> void:
	var s: Array = await _stage(false)
	var scene = s[0]
	BattleManager.current_combatant = s[1][0]
	BattleManager.current_state = BattleManager.BattleState.PLAYER_SELECTING
	scene._on_selection_turn_started(s[1][0])
	assert_eq(scene.strips, 1, "the menu opens over an up-to-date strip, in the same call")
	assert_string_contains(scene.turn_info.text, "Fighter", "naming who is choosing")


func test_the_next_frame_paints_again() -> void:
	var s: Array = await _stage(true)
	var scene = s[0]
	scene._repaint_soon()
	await get_tree().process_frame
	scene._repaint_soon()
	await get_tree().process_frame
	assert_eq(scene.strips, 2, "one paint a frame that asks for one, never fewer")


func test_a_battle_that_left_is_not_painted() -> void:
	var s: Array = await _stage(true)
	var scene = s[0]
	scene._repaint_soon()
	remove_child(scene)
	await get_tree().process_frame
	assert_eq(scene.strips, 0, "a scene out of the tree has nothing to paint")


func test_a_rebuild_never_holds_two_sets_of_rows() -> void:
	var s: Array = await _stage(true)
	var scene = s[0]
	scene._update_turn_info()
	var rows: VBoxContainer = scene.get_node("UI/CTBTimeline").find_child("Timeline", true, false)
	var first: int = rows.get_child_count()
	assert_gt(first, 1, "CONTROL: the strip has rows")
	scene._update_turn_info()
	assert_eq(rows.get_child_count(), first, "the old rows are out before the new ones go in")
	assert_true(str(rows.get_child(0).name).begins_with("CTBEntryCard"), "so the new ones keep their names")


func test_five_ap_gains_redraw_the_panels_once() -> void:
	var s: Array = await _stage(true)
	var scene = s[0]
	for i in 5:
		scene._on_party_ap_changed(0, 1, i)
	assert_eq(scene.panels, 0, "nothing is redrawn while the round is still being set up")
	await get_tree().process_frame
	assert_eq(scene.panels, 1, "five fighters' +1 AP is one redraw")
	assert_eq(scene.strips, 0, "and the turn order, which nobody moved in, is left alone")


func test_a_hit_shows_its_new_hp_in_the_same_frame() -> void:
	var s: Array = await _stage(true)
	var scene = s[0]
	var hero: Combatant = s[1][0]
	hero.current_hp = 1234
	scene._on_party_hp_changed(5000, 1234, 0)
	await get_tree().process_frame
	var label: Label = scene._ui_manager._party_status_boxes[0].find_child("HPLabel", true, false)
	assert_string_contains(label.text, "1234", "the panel shows the hit by the time the frame is drawn")


func test_a_players_turn_is_not_painted_twice() -> void:
	var s: Array = await _stage(false)
	var scene = s[0]
	BattleManager.current_combatant = s[1][0]
	BattleManager.current_state = BattleManager.BattleState.PLAYER_SELECTING
	scene._on_party_ap_changed(0, 1, 0)
	scene._on_selection_turn_started(s[1][0])
	await get_tree().process_frame
	assert_eq(scene.panels, 1, "the turn's own paint covers the change that came before it")
