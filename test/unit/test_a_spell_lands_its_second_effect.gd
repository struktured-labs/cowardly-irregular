extends GutTest

## Subset Drain (empty_set, pooled in abstract_overworld) promises "reducing magic and attack". It
## is magic, and neither engine's magic executor called _apply_secondary_effect, so only the attack
## cut ever landed. Physical gained that call for toxic_embrace; magic now has it too, on the
## targets the spell reached. Held for struktured as a W6 balance call; decided 2026-12-15 under the
## 2026-12-10 lanes-decide rule.

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")


func before_each() -> void:
	for n in ["AutogrindSystem", "AutobattleSystem"]:
		var sys: Node = get_node_or_null("/root/" + n)
		if sys != null and "_test_disable_persistence" in sys:
			sys._test_disable_persistence = true


func after_each() -> void:
	BattleManager.enemy_party.clear()
	BattleManager.player_party.clear()


func _combatant(nm: String, hp: int = 500) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": nm, "max_hp": hp, "max_mp": 999,
		"attack": 30, "defense": 10, "magic": 40, "speed": 10})
	add_child_autofree(c)
	c.current_mp = c.max_mp
	return c


func _drain() -> Dictionary:
	return JobSystem.get_ability("subset_drain").duplicate(true)


func _magic(c: Combatant) -> int:
	return c.get_buffed_stat("magic", c.magic)


func test_the_spell_still_promises_both_cuts() -> void:
	var ab: Dictionary = JobSystem.get_ability("subset_drain")
	assert_eq(str(ab.get("type", "")), "magic", "CONTROL: Subset Drain is magic, so it lands through the magic executor")
	assert_eq(str(ab.get("secondary_effect", "")), "magic_down", "CONTROL: and authors magic_down as its second effect")


func test_live_lowers_the_targets_magic() -> void:
	var caster := _combatant("Empty Set")
	var hero := _combatant("Hero")
	BattleManager.enemy_party.assign([caster] as Array[Combatant])
	BattleManager.player_party.assign([hero] as Array[Combatant])
	assert_eq(_magic(hero), 40, "CONTROL: an untouched hero has full magic")
	BattleManager._execute_magic_ability(caster, _drain(), [hero])
	assert_true(hero.is_alive, "CONTROL: the hero survives the hit, so the secondary has a target")
	assert_lt(_magic(hero), 40, "Subset Drain must reduce magic as its description promises, not attack alone")


func test_the_grind_lowers_the_targets_magic_too() -> void:
	var res = ResolverScript.new()
	var caster := _combatant("Empty Set")
	var hero := _combatant("Hero")
	res._player_party = [hero]
	res._enemy_party = [caster]
	res._resolve_ability(caster, "subset_drain", [hero])
	assert_true(hero.is_alive, "CONTROL: the hero survives the hit")
	assert_lt(_magic(hero), 40, "the grind's magic arm must apply the secondary as live's does")


func test_a_target_the_spell_kills_takes_no_secondary() -> void:
	## Mirrors physical: the secondary lands on struck targets that are still standing.
	var caster := _combatant("Empty Set")
	var hero := _combatant("Hero", 1)
	BattleManager.enemy_party.assign([caster] as Array[Combatant])
	BattleManager.player_party.assign([hero] as Array[Combatant])
	BattleManager._execute_magic_ability(caster, _drain(), [hero])
	assert_false(hero.is_alive, "CONTROL: a 1-HP hero dies to the spell")
	assert_eq(hero.active_debuffs.size(), 0, "a corpse must not be debuffed: %s" % str(hero.active_debuffs))


func test_a_spell_with_no_secondary_adds_nothing() -> void:
	## CONTROL that the new call is inert when nothing is authored.
	var caster := _combatant("Mage")
	var target := _combatant("Rat")
	BattleManager.player_party.assign([caster] as Array[Combatant])
	BattleManager.enemy_party.assign([target] as Array[Combatant])
	var fire: Dictionary = JobSystem.get_ability("fire").duplicate(true)
	assert_false(fire.has("secondary_effect"), "CONTROL: fire authors no secondary")
	BattleManager._execute_magic_ability(caster, fire, [target])
	assert_eq(_magic(target), 40, "a spell with no secondary must leave magic alone")
