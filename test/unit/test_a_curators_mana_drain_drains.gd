extends GutTest

## The six Curators' Mana Drain said it drains magic and authored no drain_mp; wired 2026-12-18 (cowir-battle) at no more than its cost.

const ResolverScript := preload("res://src/autogrind/HeadlessBattleResolver.gd")
const ID := "masterite_mana_drain"

var _saved_party: Array
var _saved_enemies: Array


func before_each() -> void:
	_saved_party = BattleManager.player_party.duplicate()
	_saved_enemies = BattleManager.enemy_party.duplicate()


func after_each() -> void:
	BattleManager.player_party.assign(_valid(_saved_party))
	BattleManager.enemy_party.assign(_valid(_saved_enemies))


func _valid(saved: Array) -> Array:
	return saved.filter(func(c): return is_instance_valid(c))


func _authored() -> Dictionary:
	return JobSystem.get_ability(ID)


## A caster at half MP, so a refill has room to show; a full caster absorbs nothing and would pass on no drain.
func _combatant(name_str: String, mp: int = 200) -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = name_str
	c.max_hp = 999999
	c.current_hp = 999999
	c.max_mp = mp
	c.current_mp = mp / 2
	c.attack = 10
	c.magic = 10
	c.defense = 0
	c.is_alive = true
	return c


func _live_gain(ability: Dictionary) -> int:
	var curator := _combatant("Curator")
	var hero := _combatant("Hero")
	BattleManager.enemy_party.assign([curator] as Array[Combatant])
	BattleManager.player_party.assign([hero] as Array[Combatant])
	var before: int = curator.current_mp
	BattleManager._execute_magic_ability(curator, ability, [hero])
	assert_lt(hero.current_hp, hero.max_hp, "CONTROL: the drain landed damage, so the siphon gate was reached")
	return curator.current_mp - before


func test_every_curator_still_casts_it() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	var monsters: Dictionary = raw.get("monsters", raw)
	var casters: Array = []
	for id in monsters:
		if ID in monsters[id].get("abilities", []):
			casters.append(id)
	casters.sort()
	gut.p("    casters: %s" % [casters])
	assert_eq(casters.size(), 6, "the six masterite_curator_* bosses cast it: %s" % [casters])
	for id in casters:
		assert_true(str(id).begins_with("masterite_curator_"), "%s casts the Curators' drain" % id)


func test_it_drains_without_funding_other_spells() -> void:
	var ab := _authored()
	assert_eq(str(ab.get("type", "")), "magic", "live reads drain_mp only on the magic path")
	var drain: int = int(ab.get("drain_mp", 0))
	var cost: int = int(ab.get("mp_cost", 0))
	assert_gt(drain, 0, "Masterite Mana Drain says it drains magical energy, so it must author a drain_mp")
	assert_lte(drain, cost, "a drain of %d on a %d MP cast nets the Curator MP for its other spells" % [drain, cost])


func test_a_live_cast_refills_the_curator() -> void:
	var ab := _authored()
	var drain: int = int(ab.get("drain_mp", 0))
	var gain: int = _live_gain(ab)
	assert_gt(gain, 0, "a live cast of the Curators' drain restores the Curator's MP")
	assert_eq(gain, drain, "a live cast restores the authored %d MP" % drain)


func test_without_the_key_a_live_cast_restores_nothing() -> void:
	var ab := _authored().duplicate()
	ab.erase("drain_mp")
	assert_eq(_live_gain(ab), 0, "CONTROL: the refill comes from drain_mp and nothing else")


func test_the_grind_drains_the_same() -> void:
	var ab := _authored()
	var res = ResolverScript.new()
	var curator := _combatant("Curator")
	var hero := _combatant("Hero")
	res._player_party = [hero]
	res._enemy_party = [curator]
	var before: int = curator.current_mp
	res._resolve_ability(curator, ID, [hero])
	assert_eq(curator.current_mp - before, int(ab.get("drain_mp", 0)) - int(ab.get("mp_cost", 0)),
		"the grind pays the cost and siphons the drain, as live does")
