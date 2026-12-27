extends GutTest

## struktured 2026-12-24: "u can advanced a defer and it shows a "?" queued". The card was the small half: the commit knows
## only attacks, abilities and items, so the Defer behind it was dropped and the player who asked to defend took full damage.
## Address (speak to a boss) had the same hole.

const W98 := "res://src/ui/Win98Menu.gd"
const MenuClass = preload("res://src/battle/BattleCommandMenu.gd")
const DEFER := {"id": "defer", "label": "Defer", "data": null, "reject_reason": ""}
const ATTACK := {"id": "attack_0", "label": "Attack", "data": {"action": "attack", "target_idx": 0}}
const ADDRESS := {"id": "address_0_yield", "label": "Yield", "data": {"action": "address", "target_idx": 0, "persona_id": "x", "directive": "yield"}}
## What _on_win98_actions_submitted turns into an action.
const COMMITTED := ["attack_", "ability_", "item_"]

var _saved_enemy: Array = []
var _saved_player: Array = []
var _got: Array = []
var _submitted: Array = []


func before_each() -> void:
	_got = []
	_submitted = []
	_saved_enemy = BattleManager.enemy_party.duplicate()
	_saved_player = BattleManager.player_party.duplicate()
	BattleManager.enemy_party.assign(_saved_enemy.filter(func(e): return is_instance_valid(e)))
	BattleManager.player_party.assign(_saved_player.filter(func(p): return is_instance_valid(p)))


func after_each() -> void:
	BattleManager.enemy_party.assign(_saved_enemy.filter(func(e): return is_instance_valid(e)))
	BattleManager.player_party.assign(_saved_player.filter(func(p): return is_instance_valid(p)))


func _menu(rows: Array) -> Node:
	var m = load(W98).new()
	m.is_root_menu = true
	m.battle_mode = true
	add_child_autofree(m)
	m.setup("Command", rows.map(func(r): return (r as Dictionary).duplicate(true)), Vector2(10, 10), "fighter")
	m._can_accept_input = true
	m.set_max_queue_size(4)
	m.item_selected.connect(func(id, _d): _got.append(id))
	m.actions_submitted.connect(func(a): _submitted.append(a))
	return m


func _advance(m: Node, index: int) -> void:
	m.selected_index = index
	Win98Menu._last_advance_ms = -1000000
	m._handle_advance_input()


func test_advance_on_defer_adds_nothing_and_spends_no_turn() -> void:
	for row in [DEFER, ADDRESS]:
		var m = _menu([ATTACK, row])
		var said: Label = autofree(Label.new())
		m._hint_label_cache = said
		_advance(m, 1)
		assert_string_contains(said.text, "can't be queued", "%s: the player is told why" % row["id"])
		assert_eq(m.get_queue_count(), 0, "%s with an empty queue" % row["id"])
		_advance(m, 0)
		assert_eq(m.get_queue_count(), 1, "CONTROL: an attack queues")
		_advance(m, 1)
		assert_eq(m.get_queue_count(), 1, "%s with an attack queued" % row["id"])
		assert_eq(_got, [], "no turn is spent")
		assert_eq(_submitted, [])


func test_confirm_on_defer_never_sends_a_held_queue() -> void:
	for row in [DEFER, ADDRESS]:
		var m = _menu([ATTACK, row])
		_advance(m, 0)
		m.selected_index = 1
		m._submit_actions()
		assert_eq(_submitted, [], "%s: asked to defend, the attack must not go off instead" % row["id"])
		assert_eq(m.get_queue_count(), 1, "and the queue is as it was")


func test_confirm_on_defer_alone_still_defers() -> void:
	var m = _menu([ATTACK, DEFER])
	m.selected_index = 1
	m._submit_actions()
	assert_eq(_got, ["defer"])


func test_the_queue_itself_refuses_them() -> void:
	for row in [DEFER, ADDRESS]:
		var m = _menu([row])
		m._queue_current_action(m.menu_items[0])
		assert_eq(m.get_queue_count(), 0, str(row["id"]))


func test_a_card_without_a_name_wears_its_rows_words() -> void:
	assert_eq(AdvanceQueueCards.describe(null, null, "Something new")["name"], "Something new")
	assert_false(str(AdvanceQueueCards.describe(null, null)["name"]).contains("?"))
	assert_false(str(AdvanceQueueCards.describe_action({})["name"]).contains("?"))


func test_an_autobattle_rule_may_still_defer() -> void:
	var pc := Combatant.new()
	add_child_autofree(pc)
	assert_eq(BattleManager._convert_autobattle_action(pc, {"type": "defer"}, [pc], []).get("type", ""), "defer")


func _leaves(rows: Array, out: Array) -> void:
	for r in rows:
		if r is Dictionary and (r as Dictionary).has("submenu"):
			_leaves((r as Dictionary)["submenu"], out)
		elif r is Dictionary:
			out.append(r)


## Every row the real builder makes: Advance either refuses it, or queues something the card can name AND the commit knows.
## describe() is asked WITHOUT the label, so the safety net cannot hide the next hole.
func test_every_row_is_refused_or_named_and_committed() -> void:
	var scene: Node = preload("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(scene)
	await get_tree().process_frame
	var enemies: Array = []
	for i in 2:
		var e := Combatant.new()
		add_child_autofree(e)
		e.combatant_name = "Dummy%d" % i
		e.max_hp = 10
		e.current_hp = 10
		enemies.append(e)
	scene.test_enemies.assign(enemies)
	var queued := 0
	var refused: Dictionary = {}
	var bad: Array = []
	for job in ["fighter", "cleric", "mage", "rogue", "bard"]:
		var pc := Combatant.new()
		add_child_autofree(pc)
		pc.combatant_name = job.capitalize()
		pc.max_hp = 30
		pc.current_hp = 30
		pc.max_mp = 200
		pc.current_mp = 200
		pc.job = JobSystem.get_job(job)
		var rows: Array = []
		_leaves(MenuClass.new(scene).build_command_menu_items_with_targets(pc), rows)
		var m = _menu([ATTACK])
		for row in rows:
			m._queued_actions.clear()
			if Win98Menu.row_kind(row) in ["whole_turn", "hands_turn", "turnless", "commits_alone"]:
				refused[str(row["id"])] = true
			m._queue_current_action(row)
			if m.get_queue_count() == 0:
				continue
			queued += 1
			var id := str(row.get("id", ""))
			var name := str(AdvanceQueueCards.describe(row.get("data", {}), scene)["name"])
			if name in ["", "?", "Action"]:
				bad.append("%s: the card cannot name %s" % [job, id])
			if not COMMITTED.any(func(p): return id.begins_with(p)):
				bad.append("%s: the commit drops %s" % [job, id])
	assert_gt(queued, 20, "CONTROL: real rows were queued (%d)" % queued)
	assert_true(refused.has("defer"), "CONTROL: the Defer row was among them")
	assert_eq(bad, [])
