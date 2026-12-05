extends GutTest

## struktured 2026-12-02: "you shouldn't lose items when spotlight resets, they should restore" (and a duel he could not get out of).
## A lost spotlight attempt retries in place; what the failed attempt spent must come back. Also: the old BattleScene stayed wired to
## the duelist's signals while the retry's scene started, and its handler ran out of tree (the "!is_inside_tree()" error each retry).

const GameLoopScript := preload("res://src/GameLoop.gd")
const BattleSceneScript := preload("res://src/battle/BattleScene.gd")


func _pc(pc_name: String, bag: Dictionary) -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = pc_name
	c.inventory = bag.duplicate(true)
	return c


func test_restore_puts_back_what_a_failed_attempt_spent() -> void:
	var fighter := _pc("Fighter", {"potion": 5, "hi_potion": 2, "phoenix_down": 1})
	var cleric := _pc("Cleric", {"ether": 3})
	var snap: Array = GameLoopScript.snapshot_party_inventories([fighter, cleric])
	fighter.remove_item("hi_potion", 2)
	fighter.remove_item("phoenix_down", 1)
	cleric.remove_item("ether", 2)
	fighter.add_item("elixir", 1)  # a drop picked up mid-duel does not outlive the attempt either
	GameLoopScript.restore_party_inventories(snap)
	assert_eq(fighter.inventory, {"potion": 5, "hi_potion": 2, "phoenix_down": 1}, "the duelist's bag is back to the duel's start")
	assert_eq(cleric.inventory, {"ether": 3}, "a benched member's bag too")


func test_snapshot_is_a_copy_not_an_alias() -> void:
	var fighter := _pc("Fighter", {"potion": 5})
	var snap: Array = GameLoopScript.snapshot_party_inventories([fighter])
	fighter.inventory["potion"] = 0
	GameLoopScript.restore_party_inventories(snap)
	assert_eq(fighter.get_item_count("potion"), 5)
	fighter.inventory["potion"] = 1
	GameLoopScript.restore_party_inventories(snap)
	assert_eq(fighter.get_item_count("potion"), 5, "restoring twice (two losses) works from the same snapshot")


func test_restore_skips_a_freed_member() -> void:
	var gone := Combatant.new()
	gone.inventory = {"potion": 1}
	var snap: Array = GameLoopScript.snapshot_party_inventories([gone])
	gone.free()
	GameLoopScript.restore_party_inventories(snap)
	pass_test("no crash on a freed member")


func test_start_solo_battle_snapshots_and_restores_on_defeat() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var start: int = src.find("func start_solo_battle(")
	var body: String = src.substr(start, src.find("\n\n\n", start) - start)
	assert_true(body.contains("snapshot_party_inventories(_spotlight_saved_party)"), "the bag is snapshotted per attempt")
	var awaited: int = body.find("await spotlight_battle_ended")
	var restored: int = body.find("restore_party_inventories(bag_snapshot)")
	assert_true(awaited > 0 and restored > awaited, "restored after the duel ends")
	assert_true(body.substr(awaited, restored - awaited).contains("if not result"), "only a loss restores; a win keeps what was earned")
	assert_true(body.contains("party_gold = gold_snapshot"), "gold returns with the bag")


func test_retired_scene_drops_its_party_connections() -> void:
	var scene = BattleSceneScript.new()
	autofree(scene)
	var fighter := _pc("Fighter", {})
	scene.party_members.assign([fighter])
	fighter.ap_changed.connect(scene._on_party_ap_changed.bind(0))
	fighter.hp_changed.connect(scene._on_party_hp_changed.bind(0))
	assert_eq(fighter.ap_changed.get_connections().size(), 1)
	scene._disconnect_party_signals()
	assert_eq(fighter.ap_changed.get_connections().size(), 0, "no stale scene is left listening to the duelist")
	assert_eq(fighter.hp_changed.get_connections().size(), 0)
