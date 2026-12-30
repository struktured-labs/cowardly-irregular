extends GutTest
## 2026-12-28 (cowir-story, after cowir-battle played the Mage's duel): the Construct said a wrong element was absorbed, "I felt nothing", "immune". It lands at normal damage.

const SAYS_IT_DID_NOTHING := ["felt nothing", "untouched", "immune", "absorbs the spell", "nothing happens"]


func test_its_mismatch_lines_admit_the_spell_landed() -> void:
	var construct: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/boss_dialogue.json")) as Dictionary)["mage_prismatic_construct"]
	var lines: Array = []
	for intent in construct["scripted_intents"]:
		if str(intent.get("cue", "")) == "cast_mismatched":
			lines.append_array(intent["taunt_lines"])
	assert_eq(lines.size(), 2, "CONTROL: both mismatch lines were read")
	for line in lines:
		for claim in SAYS_IT_DID_NOTHING:
			assert_false(claim in str(line).to_lower(), "a wrong element lands, so not '%s': %s" % [claim, line])
		assert_string_contains(str(line), "scratch")
	for line in construct["defeat_lines"]:
		assert_false("untouched" in str(line).to_lower(), "a Mage who lost still landed spells: %s" % line)


func test_a_wrong_element_really_lands_at_full() -> void:
	var foe := Combatant.new()
	add_child_autofree(foe)
	foe.elemental_weaknesses.assign(["fire"])
	assert_eq(foe.calculate_elemental_modifier("ice"), 1.0, "the Construct resists nothing but physical, so a wrong element lands whole")
	assert_eq(foe.calculate_elemental_modifier("fire"), 1.5)
