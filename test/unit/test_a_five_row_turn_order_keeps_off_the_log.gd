extends GutTest

## Five turn-order rows grow the card upward; the log and enemy list must budget against its real top.

const SCENE := "res://src/battle/BattleScene.tscn"
## ⛔ Adding a BattleScene to the tree STARTS A BATTLE on the BattleManager autoload, and this
## file instantiates one. Without a restore, test_battle_state_not_leaked_by_tests reds after
## it ("state=3") — which is how the first version of this stack was dropped from .691.
## The helper derives its surface from get_property_list(), so a field added tomorrow is
## covered without editing anything; a hand-written teardown covers only the fields its
## author thought of, which is the failure its own docstring records twice.
const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")
## Every preset fits since the enemy list scrolls above the card (five-enemy fix, .860); through .859 the log was lost at 1.5x and 2.0x.
const FITTING: Array = [0.8, 1.0, 1.25, 1.5, 2.0]

var _saved_scale: float = 1.0
var _scene: Node = null
var _battle_state: RefCounted = null
var _file_state: RefCounted = null


## ⛔ BACKSTOP UNDER THE PER-TEST RESTORE, AND IT IS NOT BELT-AND-BRACES. after_each puts the
## restore LAST, because queue_free()ing the scene can re-dirty the autoload — correct, and it leaves
## the restore ABORT-EXPOSED: a GDScript error in the lines above it kills the enclosing function, so
## the restore never runs and the file is green either way. The helper's own note names this exact
## shape and names the repair: a file-scope snapshot a per-test abort cannot skip. This stack was
## dropped from .691 for precisely that leak, one signal over.
func before_all() -> void:
	_file_state = BattleStateHelper.new()
	_file_state.snapshot()


func after_all() -> void:
	if _file_state != null:
		_file_state.restore()


func before_each() -> void:
	_battle_state = BattleStateHelper.new()
	_battle_state.snapshot()
	_saved_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved_scale
	if _scene and is_instance_valid(_scene):
		_scene.queue_free()
	_scene = null
	## LAST, not first: queue_free()ing the scene above can re-dirty the autoload, and the
	## helper's own note says a restore must follow any line that does.
	if _battle_state != null:
		_battle_state.restore()

const SCALES: Array = [1.0, 1.5, 2.0]


func _scene_with_five_turn_rows() -> Node:
	_scene = load(SCENE).instantiate()
	add_child(_scene)
	await get_tree().process_frame
	var enemies: Array[Combatant] = []
	for i in range(5):
		var c := Combatant.new()
		add_child_autofree(c)
		c.combatant_name = "Goblin %d" % i
		c.max_hp = 40
		c.current_hp = 40
		c.is_alive = true
		enemies.append(c)
	_scene.test_enemies.assign(enemies)
	_scene._ui_manager.update_enemy_status()
	BattleManager.selection_order.assign(enemies)
	BattleManager.selection_index = 0
	_scene._ui_manager._update_turn_order_strip()
	for i in 4:
		await get_tree().process_frame
	_scene._reposition_battle_log_panel_now()
	await get_tree().process_frame
	return _scene


## The turn-order card grows upward with five rows; the log used to be budgeted against its resting top, so the two overlapped.
func test_the_log_never_overlaps_the_enemy_list_or_the_turn_order() -> void:
	for s in SCALES:
		GameState.text_size_scale = float(s)
		var scene: Node = await _scene_with_five_turn_rows()
		var log_panel := scene.get_node("UI/BattleLogPanel") as Control
		var enemy := scene.get_node("UI/EnemyStatusPanel") as Control
		var ctb := scene.get_node("UI/CTBTimeline") as Control
		assert_true(log_panel.visible, "the log stays visible at %sx" % str(s))
		var log_rect := log_panel.get_global_rect()
		assert_false(log_rect.intersects(ctb.get_global_rect()),
			"%sx: log %s overlaps the turn-order card %s" % [str(s), str(log_rect), str(ctb.get_global_rect())])
		assert_false(log_rect.intersects(enemy.get_global_rect()),
			"%sx: log %s overlaps the enemy list %s" % [str(s), str(log_rect), str(enemy.get_global_rect())])
		assert_false(enemy.get_global_rect().intersects(ctb.get_global_rect()),
			"%sx: enemy list %s overlaps the turn-order card %s" % [str(s), str(enemy.get_global_rect()), str(ctb.get_global_rect())])
		assert_gte(log_rect.size.y, 40.0, "%sx: the log keeps room for real lines" % str(s))
		_scene.queue_free()
		_scene = null
		await get_tree().process_frame


## CONTROL: the card really is taller than its resting box with five rows, so the test above is not vacuous.
func test_five_rows_really_outgrow_the_resting_card() -> void:
	GameState.text_size_scale = 2.0
	var scene: Node = await _scene_with_five_turn_rows()
	var ctb := scene.get_node("UI/CTBTimeline") as Control
	assert_gt(ctb.size.y, 230.0 - 10.0, "five rows at 2x outgrow the 220px resting card")
