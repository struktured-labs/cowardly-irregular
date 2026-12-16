extends GutTest

## Dark Slash (shadow_knight, bone_warden, dark_knight, castle_warden) promises "a slash infused with
## dark energy that drains life" and authors drain_percentage 30. Only the magic executor read the key,
## so the one physical drain healed its caster nothing in either engine. Both physical paths now drain
## the share of what they dealt, live through the same helper as magic. Decided 2026-12-16 (lanes decide).

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")


func before_each() -> void:
	for n in ["AutogrindSystem", "AutobattleSystem"]:
		var sys: Node = get_node_or_null("/root/" + n)
		if sys != null and "_test_disable_persistence" in sys:
			sys._test_disable_persistence = true


func after_each() -> void:
	BattleManager.enemy_party.clear()
	BattleManager.player_party.clear()


func _combatant(nm: String, hp: int, cur_hp: int = -1) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": nm, "max_hp": hp, "max_mp": 999,
		"attack": 60, "defense": 10, "magic": 40, "speed": 10})
	add_child_autofree(c)
	c.current_mp = c.max_mp
	if cur_hp >= 0:
		c.current_hp = cur_hp
	return c


func _live(ability_id: String, caster: Combatant, target: Combatant) -> Dictionary:
	BattleManager.enemy_party.assign([caster] as Array[Combatant])
	BattleManager.player_party.assign([target] as Array[Combatant])
	var hp0 := caster.current_hp
	var thp0 := target.current_hp
	BattleManager._execute_physical_ability(caster, JobSystem.get_ability(ability_id).duplicate(true), [target])
	return {"dealt": thp0 - target.current_hp, "healed": caster.current_hp - hp0}


func _grind(ability_id: String, caster: Combatant, target: Combatant) -> Dictionary:
	var res = ResolverScript.new()
	res._player_party = [target]
	res._enemy_party = [caster]
	var hp0 := caster.current_hp
	var thp0 := target.current_hp
	res._resolve_ability(caster, ability_id, [target])
	return {"dealt": thp0 - target.current_hp, "healed": caster.current_hp - hp0}


func test_dark_slash_is_still_a_physical_drain() -> void:
	var ab: Dictionary = JobSystem.get_ability("dark_slash")
	assert_eq(str(ab.get("type", "")), "physical", "CONTROL: Dark Slash takes the physical executor")
	assert_almost_eq(float(ab.get("drain_percentage", 0)), 30.0, 0.001, "CONTROL: and authors a 30% drain")
	assert_string_contains(str(ab.get("description", "")), "drains life", "CONTROL: the promise this file defends")


func test_live_dark_slash_drains_what_it_dealt() -> void:
	var got := _live("dark_slash", _combatant("Shadow Knight", 2000, 500), _combatant("Hero", 99999))
	assert_gt(int(got["dealt"]), 0, "CONTROL: the slash lands, or 'healed nothing' is vacuous")
	assert_eq(int(got["healed"]), int(got["dealt"] * 0.30), "live heals 30%% of %d dealt" % got["dealt"])


func test_the_grind_drains_the_same_share() -> void:
	var got := _grind("dark_slash", _combatant("Shadow Knight", 2000, 500), _combatant("Hero", 99999))
	assert_gt(int(got["dealt"]), 0, "CONTROL: the slash lands in the grind")
	assert_eq(int(got["healed"]), int(got["dealt"] * 0.30), "the grind heals 30%% of %d dealt, as live does" % got["dealt"])


func test_a_physical_strike_with_no_drain_heals_nobody() -> void:
	assert_false(JobSystem.get_ability("slash").has("drain_percentage"), "CONTROL: slash authors no drain")
	var live := _live("slash", _combatant("Knight", 2000, 500), _combatant("Hero", 99999))
	assert_gt(int(live["dealt"]), 0, "CONTROL: slash lands live")
	assert_eq(int(live["healed"]), 0, "a non-draining strike heals its caster nothing live")
	var grind := _grind("slash", _combatant("Knight", 2000, 500), _combatant("Hero", 99999))
	assert_gt(int(grind["dealt"]), 0, "CONTROL: slash lands in the grind")
	assert_eq(int(grind["healed"]), 0, "nor in the grind")


func test_a_full_health_slasher_is_not_healed_past_its_maximum() -> void:
	var caster := _combatant("Shadow Knight", 2000)
	var got := _live("dark_slash", caster, _combatant("Hero", 99999))
	assert_gt(int(got["dealt"]), 0, "CONTROL: the slash lands")
	assert_eq(caster.current_hp, caster.max_hp, "a full-HP caster stays at its maximum")
