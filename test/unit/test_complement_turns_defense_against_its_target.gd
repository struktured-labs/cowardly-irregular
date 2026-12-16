extends GutTest

## Complement (cast by the pooled empty_set) says it "inverts a target's defense, turning it against
## them" and authors scales_with: target_defense, but no magic path read it, so it scaled from the
## caster's magic like any spell. Both engines now take its base from the TARGET's defense through
## BattleManager._magic_base. Decided 2026-12-16 (lanes decide).

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")
## Each side is summed over this many casts, so the 0.9-1.1 variance cannot decide a comparison.
const CASTS := 20


func before_each() -> void:
	for n in ["AutogrindSystem", "AutobattleSystem"]:
		var sys: Node = get_node_or_null("/root/" + n)
		if sys != null and "_test_disable_persistence" in sys:
			sys._test_disable_persistence = true


func after_each() -> void:
	BattleManager.enemy_party.clear()
	BattleManager.player_party.clear()


## Same magic defense on every target, so only physical DEFENSE differs between them.
func _unit(nm: String, defense: int, magic: int = 40) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": nm, "max_hp": 999999, "max_mp": 9999, "attack": 40, "defense": defense,
		"magic": magic, "magic_defense": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = c.max_mp
	return c


func _live_total(ability: Dictionary, caster: Combatant, target: Combatant) -> int:
	BattleManager.enemy_party.assign([caster] as Array[Combatant])
	BattleManager.player_party.assign([target] as Array[Combatant])
	var hp0 := target.current_hp
	for i in CASTS:
		BattleManager._execute_magic_ability(caster, ability.duplicate(true), [target])
	return hp0 - target.current_hp


func _grind_total(ability_id: String, caster: Combatant, target: Combatant) -> int:
	var res = ResolverScript.new()
	res._player_party = [target]
	res._enemy_party = [caster]
	var hp0 := target.current_hp
	for i in CASTS:
		caster.current_mp = caster.max_mp
		res._resolve_ability(caster, ability_id, [target])
	return hp0 - target.current_hp


func test_complement_still_promises_to_turn_defense() -> void:
	var c: Dictionary = JobSystem.get_ability("complement")
	assert_eq(str(c.get("type", "")), "magic", "CONTROL: Complement takes the magic executor")
	assert_eq(str(c.get("scales_with", "")), "target_defense", "CONTROL: and scales from the target's defense")
	assert_string_contains(str(c.get("description", "")), "defense", "CONTROL: the promise this file defends")


func test_live_hits_the_armoured_target_harder() -> void:
	var c: Dictionary = JobSystem.get_ability("complement")
	var soft := _live_total(c, _unit("Empty Set", 10), _unit("Mage", 20))
	var hard := _live_total(c, _unit("Empty Set", 10), _unit("Knight", 200))
	gut.p("    live complement over %d casts: DEF 20 -> %d · DEF 200 -> %d" % [CASTS, soft, hard])
	assert_gt(soft, 0, "CONTROL: Complement lands on the soft target")
	assert_gt(hard, soft * 4, "live Complement must turn a 10x defense into far more damage, not the same")


func test_the_grind_hits_the_armoured_target_harder_too() -> void:
	var soft := _grind_total("complement", _unit("Empty Set", 10), _unit("Mage", 20))
	var hard := _grind_total("complement", _unit("Empty Set", 10), _unit("Knight", 200))
	gut.p("    grind complement over %d casts: DEF 20 -> %d · DEF 200 -> %d" % [CASTS, soft, hard])
	assert_gt(soft, 0, "CONTROL: Complement lands in the grind")
	assert_gt(hard, soft * 4, "the grind's Complement must scale from the target's defense as live does")


func test_complement_ignores_the_casters_own_magic() -> void:
	var c: Dictionary = JobSystem.get_ability("complement")
	var weak := _live_total(c, _unit("Empty Set", 10, 5), _unit("Knight", 200))
	var strong := _live_total(c, _unit("Empty Set", 10, 500), _unit("Knight", 200))
	assert_lt(absf(float(strong - weak)), float(weak) * 0.5, "Complement's power is the target's defense, not the caster's magic")


func test_an_ordinary_spell_does_not_care_about_defense() -> void:
	## CONTROL: the fallback is untouched. A spell with no scales_with reads the caster's magic.
	var plain := {"id": "plain_bolt", "type": "magic", "damage_multiplier": 1.4, "target_type": "single_enemy"}
	var soft := _live_total(plain, _unit("Caster", 10), _unit("Mage", 20))
	var hard := _live_total(plain, _unit("Caster", 10), _unit("Knight", 200))
	assert_gt(soft, 0, "CONTROL: the plain spell lands")
	assert_lt(absf(float(hard - soft)), float(soft) * 0.5, "an ordinary spell hits both alike: defense is not its base")
