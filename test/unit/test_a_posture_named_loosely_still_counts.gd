extends GutTest

## A boss's LLM pick names a listed posture in its own spelling ("Aggress", "`turtle`.", "ember judge"); it must count as that posture, never as a new one.

const DP := preload("res://src/llm/DialoguePrompts.gd")
const PYRROTH := ["scorch", "guard_scales", "ember_judge", "eruption"]
const MORDAINE := ["aggress", "turtle", "exploit_pattern"]


func _pick(answer: String, available: Array) -> String:
	return str(DP.validate_boss_intent({"intent_id": answer, "taunt": "Kneel."}, available).get("intent_id", "?"))


func test_an_exact_id_still_counts() -> void:
	for id in MORDAINE:
		assert_eq(_pick(id, MORDAINE), id, "CONTROL: the exact id %s is honoured" % id)


func test_a_loosely_spelled_id_counts_as_the_listed_one() -> void:
	var cases := {
		"Aggress": "aggress",
		"AGGRESS": "aggress",
		"`turtle`": "turtle",
		"\"turtle\".": "turtle",
		" Exploit_Pattern ": "exploit_pattern",
		"exploit pattern": "exploit_pattern",
		"aggress: press the attack": "aggress",
		"- turtle": "turtle",
	}
	for answer in cases:
		assert_eq(_pick(answer, MORDAINE), cases[answer], "the model answered %s, which names %s" % [answer, cases[answer]])
	assert_eq(_pick("Ember Judge", PYRROTH), "ember_judge", "a spaced name finds its snake_case id")
	assert_eq(_pick("ember-judge", PYRROTH), "ember_judge", "a hyphenated name finds its snake_case id")


func test_nothing_outside_the_list_gets_through() -> void:
	for answer in ["ragequit", "aggressive", "turtle_aggress", "", "   ", "``", "rage: aggress"]:
		assert_eq(_pick(answer, MORDAINE), "", "%s names no listed posture, so the scripted pick stands" % answer)
	assert_eq(_pick("Eruption", ["scorch", "guard_scales"]), "", "a real posture filtered out of this phase stays out")
	assert_eq(_pick("aggress", []), "", "with no postures listed, nothing is picked")


func test_the_taunt_still_rides_with_a_loose_pick() -> void:
	var got: Dictionary = DP.validate_boss_intent({"intent_id": "Turtle", "taunt": "Hide, then.", "reason": "low hp"}, MORDAINE)
	assert_eq(str(got.get("intent_id", "")), "turtle", "the canonical id is what the battle reads")
	assert_eq(str(got.get("taunt", "")), "Hide, then.", "the model's taunt is kept with the pick")
