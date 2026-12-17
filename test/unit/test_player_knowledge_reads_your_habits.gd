extends GutTest

## Player Knowledge (the Meta Knight) says it "uses knowledge of the player's strategies" and authors
## scales_with: most_used_ability, but no path read it: it was a plain 2.0x spell. Both engines now count
## each party member's casts per battle and scale it by +10% per use of the target's favourite, capped at
## double, through BattleManager._magic_base. Decided 2026-12-16 (lanes decide).

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")
## Each side is summed over this many casts, so the 0.9-1.1 variance cannot decide a comparison.
const CASTS := 20


func before_each() -> void:
	for n in ["AutogrindSystem", "AutobattleSystem"]:
		var sys: Node = get_node_or_null("/root/" + n)
		if sys != null and "_test_disable_persistence" in sys:
			sys._test_disable_persistence = true
	BattleManager._ability_uses = {}


func after_each() -> void:
	BattleManager.enemy_party.clear()
	BattleManager.player_party.clear()
	BattleManager._ability_uses = {}


func _unit(nm: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": nm, "max_hp": 999999, "max_mp": 9999, "attack": 40, "defense": 20,
		"magic": 40, "magic_defense": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = c.max_mp
	return c


func _live_total(caster: Combatant, target: Combatant) -> int:
	BattleManager.enemy_party.assign([caster] as Array[Combatant])
	BattleManager.player_party.assign([target] as Array[Combatant])
	var pk: Dictionary = JobSystem.get_ability("player_knowledge")
	var hp0 := target.current_hp
	for i in CASTS:
		BattleManager._execute_magic_ability(caster, pk.duplicate(true), [target])
	return hp0 - target.current_hp


func _grind(caster: Combatant, target: Combatant):
	var res = ResolverScript.new()
	res._player_party = [target]
	res._enemy_party = [caster]
	return res


func _grind_total(res, caster: Combatant, target: Combatant) -> int:
	var hp0 := target.current_hp
	for i in CASTS:
		caster.current_mp = caster.max_mp
		res._resolve_ability(caster, "player_knowledge", [target])
	return hp0 - target.current_hp


func test_player_knowledge_still_promises_to_read_you() -> void:
	var pk: Dictionary = JobSystem.get_ability("player_knowledge")
	assert_eq(str(pk.get("type", "")), "magic", "CONTROL: Player Knowledge takes the magic executor")
	assert_eq(str(pk.get("scales_with", "")), "most_used_ability", "CONTROL: and scales with the target's habits")
	assert_string_contains(str(pk.get("description", "")), "strategies", "CONTROL: the promise this file defends")


func test_the_multiplier_grows_with_the_favourite_and_stops_at_double() -> void:
	assert_eq(BattleManager.knowledge_multiplier({}), 1.0, "a target who has cast nothing is not read at all")
	assert_almost_eq(BattleManager.knowledge_multiplier({"fire": 3, "cure": 1}), 1.3, 0.001, "the favourite counts, not the total")
	assert_almost_eq(BattleManager.knowledge_multiplier({"fire": 50}), 2.0, 0.001, "capped at double")


func test_live_hits_a_predictable_target_harder() -> void:
	var fresh := _live_total(_unit("Meta Knight"), _unit("Newcomer"))
	var habitual := _unit("Spammer")
	for i in 10:
		BattleManager.note_ability_use(BattleManager._ability_uses, habitual, "fire")
	var read := _live_total(_unit("Meta Knight"), habitual)
	gut.p("    live player_knowledge over %d casts: fresh %d · 10x fire %d" % [CASTS, fresh, read])
	assert_gt(fresh, 0, "CONTROL: Player Knowledge lands on a fresh target")
	assert_gt(read, int(fresh * 1.6), "a target who cast Fire ten times must take about double")


func test_the_grind_counts_casts_and_hits_harder_too() -> void:
	var k0 := _unit("Meta Knight")
	var n0 := _unit("Newcomer")
	var fresh := _grind_total(_grind(k0, n0), k0, n0)
	var knight := _unit("Meta Knight")
	var spammer := _unit("Spammer")
	var res = _grind(knight, spammer)
	for i in 10:
		spammer.current_mp = spammer.max_mp
		res._resolve_ability(spammer, "fire", [knight])
	assert_eq(int(res._ability_uses.get(spammer, {}).get("fire", 0)), 10, "the grind must count the party's own casts")
	var read := _grind_total(res, knight, spammer)
	gut.p("    grind player_knowledge over %d casts: fresh %d · 10x fire %d" % [CASTS, fresh, read])
	assert_gt(fresh, 0, "CONTROL: Player Knowledge lands in the grind")
	assert_gt(read, int(fresh * 1.6), "the grind's Player Knowledge must read habits as live does")


func test_an_ordinary_spell_does_not_read_habits() -> void:
	## CONTROL: only Player Knowledge reads the book; a plain spell on the same habitual target is unchanged.
	var habitual := _unit("Spammer")
	for i in 10:
		BattleManager.note_ability_use(BattleManager._ability_uses, habitual, "fire")
	var plain := {"id": "plain_bolt", "type": "magic", "damage_multiplier": 2.0, "target_type": "single_enemy"}
	assert_almost_eq(BattleManager._magic_base(_unit("Caster"), habitual, plain, BattleManager._ability_uses.get(habitual, {})),
		40.0, 0.001, "a plain spell's base is the caster's magic, whatever the target has been casting")
