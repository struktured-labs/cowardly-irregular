extends GutTest
## 2026-12-29 (cowir-story, from cowir-battle's played Cleric duel): a chance-drawn line narrated "spreads filth across the party" on turns the Wound cast no Filth Spray.


func test_its_uncued_lines_narrate_nothing_it_may_not_have_done() -> void:
	var wound: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/boss_dialogue.json")) as Dictionary)["cleric_survive_target"]
	var uncued := 0
	for intent in wound["scripted_intents"]:
		if str(intent.get("cue", "")) != "":
			continue
		for line in intent["taunt_lines"]:
			uncued += 1
			assert_false("filth" in str(line).to_lower(), "only a cued line may say it sprayed: %s" % line)
	assert_gt(uncued, 2, "CONTROL: the chance-drawn lines were read")


func test_the_recorded_take_still_finds_its_line() -> void:
	var said := "The Grinding Wound presses in on the Cleric. 'Heal through it — do not swing at it.'"
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sfx_manifest.json"))
	var take: Dictionary = manifest["sfx"]["boss_line_grinding_wound_06"]
	assert_eq(take["line"], said)
	assert_eq(take["spoken"], "Heal through it, do not swing at it.")
	var bosses: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/boss_dialogue.json"))
	for intent in bosses["cleric_survive_target"]["scripted_intents"]:
		if intent["id"] == "grind":
			assert_has(intent["taunt_lines"], said)
			return
	fail_test("The Grinding Wound has no grind intent")
