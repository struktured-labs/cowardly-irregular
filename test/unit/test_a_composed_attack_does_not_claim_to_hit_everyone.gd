extends GutTest

## The composer may now write "all_enemies" for spells that spread. On a plain Attack, or a skill that strikes one foe,
## the rule read "All Enemies" and hit only the lowest-HP one.

const RC := preload("res://src/llm/RuleComposer.gd")


func _rule(action: Dictionary) -> Array:
	return [{"conditions": [{"type": "always"}], "actions": [action], "enabled": true}]


func _notes(rules: Array) -> Array:
	var rc = RC.new()
	add_child_autofree(rc)
	return rc._narrow_moves_that_hit_one(rules)


func _ability(want: Callable) -> String:
	for aid in JobSystem.abilities:
		if want.call(JobSystem.get_ability(str(aid))):
			return str(aid)
	return ""


func test_an_attack_at_everyone_names_the_one_it_hits() -> void:
	var rules: Array = _rule({"type": "attack", "target": "all_enemies"})
	var notes: Array = _notes(rules)
	assert_eq(rules[0]["actions"][0]["target"], "lowest_hp_enemy")
	assert_eq(notes.size(), 1, "and the player is told")
	assert_string_contains("|".join(notes), AutobattleSystem.TARGET_TYPES["lowest_hp_enemy"], "in the menu's words")


func test_a_skill_that_strikes_one_foe_is_narrowed_too() -> void:
	var aid: String = _ability(func(a): return str(a.get("target_type", "")) == "single_enemy" and not GroupCast.can_be_either(a))
	assert_ne(aid, "", "CONTROL: such a skill exists")
	var rules: Array = _rule({"type": "ability", "id": aid, "target": "all_enemies"})
	var notes: Array = _notes(rules)
	assert_eq(rules[0]["actions"][0]["target"], "lowest_hp_enemy")
	assert_string_contains("|".join(notes), AbilityIcons.name_of(aid))


func test_what_really_reaches_everyone_keeps_its_target() -> void:
	var spreads: String = _ability(func(a): return str(a.get("target_type", "")) == "single_enemy" and GroupCast.can_be_either(a))
	var always: String = _ability(func(a): return str(a.get("target_type", "")) == "all_enemies")
	assert_ne(spreads, "", "CONTROL: a one-or-all spell exists")
	assert_ne(always, "", "CONTROL: a spell that always hits everyone exists")
	for aid in [spreads, always]:
		var rules: Array = _rule({"type": "ability", "id": aid, "target": "all_enemies"})
		assert_eq(_notes(rules), [], "%s needs no note" % aid)
		assert_eq(rules[0]["actions"][0]["target"], "all_enemies", "%s hits everyone" % aid)


func test_an_attack_at_one_is_left_alone() -> void:
	var rules: Array = _rule({"type": "attack", "target": "highest_hp_enemy"})
	assert_eq(_notes(rules), [])
	assert_eq(rules[0]["actions"][0]["target"], "highest_hp_enemy")


## The repair must run in a real composition, not only when called by hand.
func test_compose_runs_it() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/llm/RuleComposer.gd")
	var body: String = src.substr(src.find("func compose_async("))
	body = body.substr(0, body.find("\nfunc "))
	assert_string_contains(body, "_narrow_moves_that_hit_one(v[\"rules\"])")
