extends GutTest

## Corruption Wave (corrupted_guardian, W1 boss) is a magic spell with effect `magic_down` at
## stat_modifier 0.75. Neither engine's _apply_stat_down had a magic_down arm, so the cast fell
## through to add_status and wrote an inert "magic_down" status: a MAG- badge and no lost magic.
## It sat on the awaiting-struktured list as a naming call only; decided 2026-12-15 as "Mind Fog",
## in the register of its siblings (Armor Break, Soul Sap, Weaken, Slow, Despair).

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")


func before_each() -> void:
	for n in ["AutogrindSystem", "AutobattleSystem"]:
		var sys: Node = get_node_or_null("/root/" + n)
		if sys != null and "_test_disable_persistence" in sys:
			sys._test_disable_persistence = true


func _combatant(nm: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": nm, "max_hp": 100, "max_mp": 99,
		"attack": 10, "defense": 10, "magic": 40, "speed": 10})
	add_child_autofree(c)
	return c


func _certain_wave() -> Dictionary:
	## The authored spell with its 0.4 roll removed, so the arms judge the landing and not the dice.
	var ab: Dictionary = JobSystem.get_ability("corruption_wave").duplicate(true)
	ab["effect_chance"] = 1.0
	return ab


func _fog_count(c: Combatant) -> int:
	var n: int = 0
	for d in c.active_debuffs:
		if str(d.get("effect", "")) == "Mind Fog":
			n += 1
	return n


func test_the_spell_is_still_what_this_file_defends() -> void:
	var ab: Dictionary = JobSystem.get_ability("corruption_wave")
	assert_eq(str(ab.get("type", "")), "magic", "CONTROL: Corruption Wave is magic, so it lands through _apply_ability_status")
	assert_eq(str(ab.get("effect", "")), "magic_down", "CONTROL: and authors magic_down")
	assert_almost_eq(float(ab.get("stat_modifier", 0.0)), 0.75, 0.001, "CONTROL: at the authored 0.75")


func test_live_lowers_magic_and_writes_no_junk_status() -> void:
	var target := _combatant("Hero")
	assert_eq(target.get_buffed_stat("magic", 40), 40, "CONTROL: an untouched hero has full magic")
	BattleManager._apply_ability_status(_combatant("Guardian"), target, _certain_wave())
	assert_eq(target.get_buffed_stat("magic", 40), 30, "Corruption Wave must cut magic to the authored 75%")
	assert_false(target.has_status("magic_down"), "and must not leave the inert magic_down status behind")
	assert_eq(_fog_count(target), 1, "it lands as one Mind Fog debuff")


func test_the_grind_lowers_magic_the_same_way() -> void:
	var target := _combatant("Hero")
	ResolverScript.new()._maybe_inflict_status(_combatant("Guardian"), target, _certain_wave(), "corruption_wave")
	assert_eq(target.get_buffed_stat("magic", 40), 30, "the grind must cut magic to the authored 75%, as live does")
	assert_false(target.has_status("magic_down"), "and must not write the inert status either")
	assert_eq(_fog_count(target), 1, "under the same debuff name, so a recast refreshes in both engines")


func test_a_second_wave_refreshes_rather_than_stacks() -> void:
	var target := _combatant("Hero")
	var caster := _combatant("Guardian")
	BattleManager._apply_ability_status(caster, target, _certain_wave())
	BattleManager._apply_ability_status(caster, target, _certain_wave())
	assert_eq(_fog_count(target), 1, "add_debuff keys on the name, so a second cast must refresh the one debuff")
	assert_eq(target.get_buffed_stat("magic", 40), 30, "and magic stays at 75%, not 56%")
