extends GutTest

## Desperate Bite (Cave Rat King; the Cleric's duel target) said "deals double damage when below 30%
## HP" and authored condition/threshold keys that neither engine reads, so its 2.0 applied on every
## bite and its zoom card printed a "below 30% HP" row that never mattered. Wiring the condition
## would have halved the tutorial boss's main attack; the text now says what the game does.
## Neither engine has an HP-threshold reader, so no ability may promise one until one is built.

const THRESHOLD_PROMISE := "(?i)\\b(below|under|above|less than)\\s+\\d+\\s*%"


func _abilities() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/abilities.json"))


func test_the_pattern_can_see_the_old_promise() -> void:
	## CONTROL: the scan below is only a guard if it matches the sentence it was written against.
	var re := RegEx.create_from_string(THRESHOLD_PROMISE)
	assert_not_null(re.search("A powerful bite attack that deals double damage when below 30% HP"),
		"the pattern must match the text Desperate Bite used to carry")
	assert_null(re.search("A frenzied, desperate bite that deals double damage"), "and must pass the fixed text")


func test_no_description_promises_an_hp_threshold() -> void:
	var re := RegEx.create_from_string(THRESHOLD_PROMISE)
	var abilities := _abilities()
	assert_gt(abilities.size(), 250, "CONTROL: abilities.json must load (%d)" % abilities.size())
	var promising: Array = []
	for id in abilities:
		var d = abilities[id]
		if d is Dictionary and re.search(str(d.get("description", ""))) != null:
			promising.append("%s: %s" % [id, d["description"]])
	assert_eq(promising, [],
		"no engine reads an HP-threshold condition, so this text promises a mechanic the fight never has; build the reader or say what it does: " + str(promising))


func test_desperate_bite_keeps_its_strength_and_drops_the_dead_keys() -> void:
	var d: Dictionary = _abilities().get("desperate_bite", {})
	assert_false(d.is_empty(), "CONTROL: desperate_bite still exists")
	assert_almost_eq(float(d.get("damage_multiplier", 0.0)), 2.0, 0.001,
		"the fix is to the TEXT: the Rat King's bite keeps the 2.0 it was tuned with")
	assert_false(d.has("condition") or d.has("threshold"), "the unread condition keys are gone, so the zoom card no longer prints a condition")
