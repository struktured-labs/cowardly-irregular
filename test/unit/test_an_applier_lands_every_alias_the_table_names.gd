extends GutTest

## Combatant.STATUS_ALIASES maps an authored effect name (freeze, burn, ability_silence, ...) to the
## key the engine stores and reads. Rules, cue lookup and the editors all resolve through it. The
## two APPLIERS (live _apply_ability_status, the grind's _maybe_inflict_status) each kept a private
## if-chain copy of the same five renames, so a sixth alias added to the table would have reached
## every reader and neither writer: the status lands under its raw name and nothing reads it.
##
## The arms are derived from the table, so a new entry is checked on both engines without editing
## this file. The mutation that proves it adds an entry to the table and runs this file.

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")


func before_each() -> void:
	for n in ["AutogrindSystem", "AutobattleSystem"]:
		var sys: Node = get_node_or_null("/root/" + n)
		if sys != null and "_test_disable_persistence" in sys:
			sys._test_disable_persistence = true


func _combatant(nm: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": nm, "max_hp": 100, "max_mp": 99,
		"attack": 10, "defense": 10, "magic": 10, "speed": 10})
	add_child_autofree(c)
	return c


func _certain(effect: String) -> Dictionary:
	return {"type": "magic", "effect": effect, "effect_chance": 1.0, "duration": 3}


func test_the_table_has_entries_to_judge() -> void:
	## Floor: an empty table would make both loops below pass by iterating nothing.
	assert_gte(Combatant.STATUS_ALIASES.size(), 5, "the alias table must still hold the five shipped renames")


func test_live_lands_every_alias_under_its_stored_key() -> void:
	var bm: Node = get_node_or_null("/root/BattleManager")
	assert_not_null(bm, "BattleManager autoload must be present")
	if bm == null:
		return
	for authored in Combatant.STATUS_ALIASES:
		var stored: String = str(Combatant.STATUS_ALIASES[authored])
		var target := _combatant("Target")
		bm._apply_ability_status(_combatant("Caster"), target, _certain(str(authored)))
		assert_true(target.has_status(stored),
			"live: effect '%s' must land as '%s', the key the table says readers use" % [authored, stored])
		assert_false(target.has_status(str(authored)),
			"live: effect '%s' landed under its raw name, which nothing reads" % authored)


func test_the_grind_lands_every_alias_under_its_stored_key() -> void:
	var res = ResolverScript.new()
	for authored in Combatant.STATUS_ALIASES:
		var stored: String = str(Combatant.STATUS_ALIASES[authored])
		var target := _combatant("Target")
		res._maybe_inflict_status(_combatant("Caster"), target, _certain(str(authored)), "probe")
		assert_true(target.has_status(stored),
			"grind: effect '%s' must land as '%s', the key the table says readers use" % [authored, stored])
		assert_false(target.has_status(str(authored)),
			"grind: effect '%s' landed under its raw name, which nothing reads" % authored)


func test_an_unaliased_status_still_lands_as_written() -> void:
	## CONTROL: the lookup passes a name it does not know through unchanged.
	var res = ResolverScript.new()
	var target := _combatant("Target")
	res._maybe_inflict_status(_combatant("Caster"), target, _certain("poison"), "probe")
	assert_true(target.has_status("poison"), "poison is not an alias and must land as poison")

