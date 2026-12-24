extends GutTest
## struktured, 2026-12-23: "stealing items is essential to steal skill we need to fix that". A landed Steal or Mug takes one item, named in the log;
## gold only when there is nothing to take. The same rule picks it live and in a grind.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const Resolver := preload("res://src/autogrind/HeadlessBattleResolver.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
## Trophies and proofs: never to be lifted off anyone.
const NEVER := ["crown_of_rats", "calibrant_token", "boss_trophy", "masterite_shard", "masterite_core", "masterite_badge", "fire_dragon_scale", "ice_dragon_scale", "lightning_dragon_scale", "shadow_dragon_scale"]
const W1_BOSSES := ["cave_rat_king", "fire_dragon", "ice_dragon", "lightning_dragon", "shadow_dragon", "chancellor_mordaine",
	"masterite_warden_medieval", "masterite_tempo_medieval", "masterite_arbiter_medieval", "masterite_curator_medieval"]

var _guard = null
var _gold: int
var _log: Array = []
var _pool: Dictionary = {}
var _was_grinding: bool


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_gold = GameState.party_gold
	_log = []
	_was_grinding = AutogrindSystem.is_grinding
	var gl := get_node_or_null("/root/GameLoop")
	_pool = gl.equipment_pool.duplicate(true) if gl != null else {}
	BattleManager.battle_log_message.connect(_on_log)


func after_each() -> void:
	BattleManager.battle_log_message.disconnect(_on_log)
	GameState.party_gold = _gold
	AutogrindSystem.is_grinding = _was_grinding
	var gl := get_node_or_null("/root/GameLoop")
	if gl != null:
		gl.equipment_pool = _pool
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _on_log(line: String) -> void:
	_log.append(line)


func _db() -> Dictionary:
	return EncounterSystem.monster_database


func _unit(who: String, monster: String = "") -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 500, "max_mp": 40, "attack": 10, "defense": 10, "magic": 10, "magic_defense": 10, "speed": 10})
	if monster != "":
		c.set_meta("monster_type", monster)
	else:
		c.job = {"id": "rogue"}
	add_child_autofree(c)
	return c


func _exists(id: String) -> bool:
	return not ItemSystem.get_item(id).is_empty() or not EquipmentSystem.get_weapon(id).is_empty() \
		or not EquipmentSystem.get_armor(id).is_empty() or not EquipmentSystem.get_accessory(id).is_empty()


func test_a_live_steal_puts_the_item_in_the_bag() -> void:
	var rogue := _unit("Rogue")
	var goblin := _unit("Goblin", "goblin")
	BattleManager.player_party.assign([rogue])
	BattleManager.enemy_party.assign([goblin])
	BattleManager._stolen_items = []
	var sure: Dictionary = JobSystem.get_ability("steal").duplicate(true)
	sure["success_rate"] = 1.0
	watch_signals(BattleManager)
	var gold: int = GameState.party_gold
	BattleManager._execute_support_ability(rogue, sure, [goblin])
	assert_eq(BattleManager._stolen_items.size(), 1, "one item")
	var took: String = BattleManager._stolen_items[0]["item"] if not BattleManager._stolen_items.is_empty() else ""
	assert_true(took in _db()["goblin"]["steal"].values(), "from what a goblin carries: %s" % took)
	assert_true(_log.any(func(l): return l.contains("stole %s from Goblin" % ItemNameResolver.resolve(took))), "named in the log: %s" % str(_log))
	assert_signal_emitted_with_parameters(BattleManager, "item_stolen", [rogue, goblin, took])
	assert_eq(GameState.party_gold, gold, "an item instead of gold, not both")
	if not ItemSystem.get_item(took).is_empty():
		assert_eq(rogue.get_item_count(took), 1, "and it is in the bag now, whatever becomes of the fight")
	BattleManager._execute_support_ability(rogue, sure, [goblin])
	assert_eq(BattleManager._stolen_items.size(), 1, "robbed once")


func test_a_grind_steals_items_and_keeps_them_in_defeat() -> void:
	var rogue := _unit("Rogue")
	var r = Resolver.new()
	r._player_party = [rogue]
	r._enemy_party = []
	r._roll_steal(rogue, {}, [_unit("Goblin", "goblin")], 1.0)
	assert_eq(r._stolen_items.size(), 1, "one item")
	assert_eq(r._stolen_gold, 0, "and no gold")
	assert_eq(r._build_results(false)["stolen_items"], r._stolen_items, "a lost fight keeps it, as it keeps stolen gold")


func test_the_rare_one_in_eight_and_the_glove() -> void:
	var row := {"steal": {"common": "potion", "rare": "ether"}}
	assert_eq(StealRules.pick(row, 0.0, 0.124, 0.0), "ether")
	assert_eq(StealRules.pick(row, 0.0, 0.126, 0.0), "potion")
	assert_eq(StealRules.pick(row, 0.5, 0.249, 0.0), "ether", "a Thief's Glove doubles it")


func test_without_a_row_it_is_the_enemys_own_loose_drops() -> void:
	var drops := [{"item": "key", "chance": 1.0}, {"item": "a", "chance": 0.3}, {"item": "b", "chance": 0.1}]
	assert_eq(StealRules.pick({"drop_table": drops}, 0.0, 0.0, 0.0), "a")
	assert_eq(StealRules.pick({"drop_table": drops}, 0.0, 0.0, 0.74), "a", "three in four, as they drop")
	assert_eq(StealRules.pick({"drop_table": drops}, 0.0, 0.0, 0.99), "b")
	assert_eq(StealRules.pick({"drop_table": drops, "boss": true}, 0.0, 0.0, 0.0), "", "a boss without a row keeps his treasures")
	assert_eq(StealRules.pick({"drop_table": [drops[0]]}, 0.0, 0.0, 0.0), "", "a certain drop is never up for stealing")


func test_nothing_stealable_is_missing_or_a_trophy() -> void:
	var bad: Array = []
	var looked := 0
	for id in _db():
		var row: Dictionary = _db()[id]
		var ids: Array = (row["steal"] as Dictionary).values() if row.has("steal") else ([] if row.get("boss", false) else StealRules._loose_drops(row).map(func(d): return d["item"]))
		for item in ids:
			looked += 1
			if not _exists(str(item)) or item in NEVER:
				bad.append("%s: %s" % [id, item])
	assert_gt(looked, 100, "CONTROL: the whole catalog was read")
	assert_eq(bad, [], "every stealable item is real, and none is a trophy")


func test_every_world_1_enemy_and_boss_has_something_worth_taking() -> void:
	var pools: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemy_pools.json"))
	var ids: Dictionary = {}
	for key in pools:
		if str(key).begins_with("cave_") or str(key) in JSON.parse_string(FileAccess.get_file_as_string("res://data/w1_pool_tiers.json"))["pools"]:
			for id in pools[key]:
				ids[EncounterSystem.spawn_base_id(str(id))] = true
	for id in W1_BOSSES:
		ids[id] = true
	assert_gt(ids.size(), 25, "CONTROL: World 1's roster")
	var empty: Array = ids.keys().filter(func(id): return not (_db().get(id, {}) as Dictionary).has("steal"))
	assert_eq(empty, [], "each has an authored steal")
	assert_false(_db()["rogue_lockward"].has("steal"), "the Lockward keeps his key and his own rules")


func _worth(id: String) -> int:
	for row in [ItemSystem.get_item(id), EquipmentSystem.get_weapon(id), EquipmentSystem.get_armor(id), EquipmentSystem.get_accessory(id)]:
		if not row.is_empty():
			return int(row.get("cost", 0))
	return 0


## Prints for cowir-main what 100 fights give: one try (the presets steal on turn 1) and trying all fight, beside the same fights' ordinary drops.
func test_a_grind_takes_at_most_one_item_an_enemy() -> void:
	var rogue := _unit("Rogue")
	var types := ["slime", "bat", "goblin"]
	var foes := types.map(func(t): return _unit(t, t))
	AutogrindSystem.is_grinding = true
	for tries in [1, 6]:
		var got := {"common": 0, "rare": 0, "worth": 0}
		var drops := {"n": 0, "worth": 0}
		for i in 100:
			var r = Resolver.new()
			for f in foes:
				f.remove_meta("_robbed")
			r._player_party = [rogue]
			r._enemy_party = foes
			for turn in tries:
				r._roll_steal(rogue, {}, [foes[(i + turn) % 3]], 0.5)
			var n := 0
			for item in r._stolen_items:
				var qty := int(r._stolen_items[item])
				n += qty
				var rare: bool = types.any(func(t): return _db()[t]["steal"]["rare"] == item)
				got["rare" if rare else "common"] += qty
				got["worth"] += qty * _worth(item)
			assert_lte(n, mini(tries, 3), "never more than one an enemy")
			var fell: Dictionary = r._roll_drop_tables(types, _db(), 1.0)["item_drops"]
			for item in fell:
				drops["n"] += int(fell[item])
				drops["worth"] += int(fell[item]) * _worth(item)
		gut.p("STEAL YIELD per 100 fights (slime+bat+goblin), %d tries at 1 in 4: %d common, %d rare, worth %d g in shops | ordinary drops: %d items, %d g" % [
			tries, got["common"], got["rare"], got["worth"], drops["n"], drops["worth"]])


## cowir-main, 2026-12-23: playing by hand gets the better loot, so an autogrind lands half its steals. Ordinary autobattle is by hand.
func test_an_autogrind_lands_half_its_steals() -> void:
	var share: float = float(JobSystem.get_ability("steal").get("grind_success_share", 0.0))
	assert_eq(share, 0.5, "the one number")
	var rogue := _unit("Rogue")
	var landed := {}
	for grinding in [false, true]:
		AutogrindSystem.is_grinding = grinding
		assert_almost_eq(BattleManager._steal_success_rate(rogue, 0.5), 0.5 * (share if grinding else 1.0), 0.001, "a watched battle, grinding=%s" % grinding)
		assert_almost_eq(BattleManager._steal_success_rate(rogue, 0.0, 1.0), 0.0, 0.001, "the glove's rare bonus is not halved")
		var r = Resolver.new()
		var foe := _unit("Slime", "slime")
		r._player_party = [rogue]
		r._enemy_party = [foe]
		for i in 400:
			foe.remove_meta("_robbed")
			r._roll_steal(rogue, {}, [foe], 1.0)
		var n := 0
		for q in r._stolen_items.values():
			n += int(q)
		landed[grinding] = n
	assert_eq(landed[false], 400, "CONTROL: a sure steal always lands outside a grind")
	assert_between(landed[true], 130, 270, "about half of 400 in one")
