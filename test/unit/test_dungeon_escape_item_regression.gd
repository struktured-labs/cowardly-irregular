extends GutTest

## Coward's Clause is a cheap field consumable that returns the party to the
## dungeon's overworld entrance — the same landing as walking out the floor-1
## stairs. It is not an Escape Rope: the name is original, and the floor key
## is erased the same way walking out is, so crystal-warp re-entry (#396) is
## unchanged for anyone who actually left via a crystal.

const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const ITEM_ID := "cowards_clause"
const ITEM_NAME := "Coward's Clause"

var _saved_constants: Dictionary = {}
var _saved_state
var _saved_pp: Array = []
var _saved_ep: Array = []
var _saved_escape: bool = true


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true) if GameState else {}
	_saved_state = BattleManager.current_state
	_saved_pp = BattleManager.player_party.duplicate()
	_saved_ep = BattleManager.enemy_party.duplicate()
	_saved_escape = BattleManager.escape_allowed


func after_each() -> void:
	if GameState:
		GameState.game_constants = _saved_constants
	BattleManager.escape_allowed = _saved_escape
	BattleManager.current_state = _saved_state
	BattleManager.player_party.clear()
	for c in _saved_pp:
		BattleManager.player_party.append(c)
	BattleManager.enemy_party.clear()
	for c in _saved_ep:
		BattleManager.enemy_party.append(c)
	SoundState.restore()


func _item() -> Dictionary:
	return ItemSystem.get_item(ITEM_ID)


func _clause_user() -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Tester"
	c.max_hp = 100
	c.current_hp = 100
	c.is_alive = true
	c.add_item(ITEM_ID, 2)
	return c


func test_the_item_is_authored_as_a_cheap_field_escape() -> void:
	var item := _item()
	assert_false(item.is_empty(), "cowards_clause must exist in items.json")
	assert_eq(str(item.get("name", "")), ITEM_NAME)
	assert_eq(int(item.get("cost", -1)), 100,
		"priced like Smoke Bomb — a cheap village consumable, no other balance change")
	assert_true(bool(item.get("effects", {}).get("escape_dungeon", false)),
		"the effect key the field/battle gates and GameLoop warp are contracted on")
	assert_false(bool(item.get("effects", {}).get("escape_battle", false)),
		"this is not a battle-escape item; Smoke Bomb already covers that")
	assert_ne(str(item.get("description", "")), "", "needs a player-facing description")
	assert_ne(str(item.get("flavor", "")), "", "needs flavor in the items.json style")
	assert_true(ItemSystem.is_effect_key_handled("escape_dungeon"),
		"escape_dungeon must be in the handled-key contract or the coverage test is a silent consume")
	assert_eq(ItemSystem.dungeon_escape_use_message(), "The party withdraws to the entrance.")
	assert_eq(ItemIcons.icon_key(ITEM_ID), "scroll",
		"reuse the existing scroll icon; do not invent a new artist file")


func test_the_first_village_shop_sells_it_beside_the_smoke_bomb() -> void:
	assert_true(ITEM_ID in VillageShop.ITEM_INVENTORY,
		"the first village item shop must stock Coward's Clause")
	var shelf: Array = VillageShop.ITEM_INVENTORY
	var clause_at: int = shelf.find(ITEM_ID)
	var smoke_at: int = shelf.find("smoke_bomb")
	assert_gt(smoke_at, -1, "control: Smoke Bomb is still on the shelf")
	assert_eq(clause_at, smoke_at + 1,
		"keep it next to Smoke Bomb so the two exit tools read as a pair")


func test_it_is_refused_in_battle_and_is_not_consumed() -> void:
	var item := _item()
	var user := _clause_user()
	assert_eq(ItemSystem.ineffective_use_reason(ITEM_ID, [user], true),
		"%s can't be used in battle" % ITEM_NAME)
	assert_eq(ItemSystem.ineffective_use_reason(ITEM_ID, [user], false), "",
		"field use is location-gated, not a blanket field refusal")

	BattleManager.player_party.clear()
	BattleManager.player_party.append(user)
	BattleManager.escape_allowed = true
	watch_signals(BattleManager)
	BattleManager._execute_item(user, ITEM_ID, [user])
	assert_signal_not_emitted(BattleManager, "battle_ended",
		"a dungeon-exit item must not end a battle")
	assert_true(user.has_item(ITEM_ID, 2),
		"refusing in battle must not eat the item")


func test_it_is_refused_in_the_overworld_and_in_town() -> void:
	assert_eq(
		ItemSystem.dungeon_escape_blocked_reason(ITEM_ID, {"map_id": "overworld"}),
		"%s only works inside a dungeon" % ITEM_NAME)
	assert_eq(
		ItemSystem.dungeon_escape_blocked_reason(ITEM_ID, {"map_id": "harmonia_village"}),
		"%s only works inside a dungeon" % ITEM_NAME)
	assert_eq(
		ItemSystem.dungeon_escape_blocked_reason(ITEM_ID, {}),
		"%s only works inside a dungeon" % ITEM_NAME,
		"no map context fails closed — this is not a town-usable item")


func test_it_works_on_a_whispering_cave_floor_and_is_consumed() -> void:
	var cave = load("res://src/maps/dungeons/WhisperingCave.gd").new()
	autofree(cave)
	cave.current_floor = 4
	cave.boss_defeated = false
	var ctx := {"map_id": "whispering_cave", "scene": cave}
	assert_eq(ItemSystem.dungeon_escape_blocked_reason(ITEM_ID, ctx), "",
		"a mid-dungeon floor must accept the item")
	var dest: Dictionary = ItemSystem.dungeon_escape_destination(cave)
	assert_eq(str(dest.get("map", "")), "overworld")
	assert_eq(str(dest.get("spawn", "")), "cave_entrance",
		"same landing the floor-1 stairs hardcode")

	var user := _clause_user()
	assert_true(ItemSystem.use_item(user, ITEM_ID, [user]),
		"use_item itself is a no-op success; the menu consumes after the gates pass")
	assert_true(ItemSystem.take_party_item(user, [user], ITEM_ID))
	assert_false(user.has_item(ITEM_ID, 2), "consumed on a legal field use")
	assert_true(user.has_item(ITEM_ID, 1), "only one copy is spent")


func test_it_is_refused_in_a_boss_room_and_during_a_cutscene() -> void:
	var cave = load("res://src/maps/dungeons/WhisperingCave.gd").new()
	autofree(cave)
	cave.current_floor = 6
	cave.boss_defeated = false
	assert_eq(
		ItemSystem.dungeon_escape_blocked_reason(ITEM_ID, {
			"map_id": "whispering_cave", "scene": cave
		}),
		"%s won't work in a boss room" % ITEM_NAME)
	cave.boss_defeated = true
	assert_eq(
		ItemSystem.dungeon_escape_blocked_reason(ITEM_ID, {
			"map_id": "whispering_cave", "scene": cave
		}),
		"",
		"once the boss is down, the party may check out of the arena")
	assert_eq(
		ItemSystem.dungeon_escape_blocked_reason(ITEM_ID, {
			"map_id": "whispering_cave", "scene": cave, "in_cutscene": true
		}),
		"%s can't be used right now" % ITEM_NAME)


func test_walking_out_semantics_clear_the_saved_floor() -> void:
	GameState.game_constants["whispering_cave_floor"] = 4
	GameState.game_constants["fire_dragon_cave_floor"] = 2
	var cave = load("res://src/maps/dungeons/WhisperingCave.gd").new()
	autofree(cave)
	ItemSystem.clear_dungeon_floor_on_exit(cave)
	assert_false(GameState.game_constants.has("whispering_cave_floor"),
		"walking out (and this item) erase the cave's floor key so re-entry starts at floor 1")
	assert_eq(int(GameState.game_constants.get("fire_dragon_cave_floor", 0)), 2,
		"another cave's crystal-warp floor must be left alone")


func test_a_dragon_cave_uses_its_authored_overworld_door() -> void:
	var dungeon = load("res://src/maps/dungeons/FireDragonCave.gd").new()
	autofree(dungeon)
	var dest: Dictionary = ItemSystem.dungeon_escape_destination(dungeon)
	assert_eq(str(dest.get("map", "")), str(dungeon.overworld_exit_map))
	assert_eq(str(dest.get("spawn", "")), str(dungeon.overworld_exit_spawn))
	assert_eq(str(dest.get("spawn", "")), "fire_cave_entrance")


func test_leaving_whispering_cave_lands_at_its_overworld_door() -> void:
	var cave = load("res://src/maps/dungeons/WhisperingCave.gd").new()
	var dest: Dictionary = ItemSystem.dungeon_escape_destination(cave)
	cave.free()
	assert_eq(str(dest.get("map", "")), "overworld")
	assert_eq(str(dest.get("spawn", "")), "cave_entrance")

	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var world = OverworldScene.new()
	vp.add_child(world)
	await get_tree().physics_frame
	await get_tree().physics_frame

	assert_true(world.spawn_points.has("cave_entrance"),
		"the overworld must still name the spawn walking out uses")
	var door: Node2D = null
	var transitions: Node = world.get_node_or_null("Transitions")
	assert_not_null(transitions, "CONTROL: overworld Transitions node must exist")
	for child in transitions.get_children():
		if child is AreaTransition and str(child.target_map) == "whispering_cave":
			door = child
			break
	assert_not_null(door, "CONTROL: the Whispering Cave door must exist")
	assert_true(door.require_interaction,
		"landing on the door must not auto-warp back into the cave")

	var expected: Vector2 = world.spawn_points["cave_entrance"]
	world.spawn_player_at("cave_entrance")
	assert_eq(world.player.global_position, expected,
		"the item must land on the same spawn the floor-1 stairs use")
