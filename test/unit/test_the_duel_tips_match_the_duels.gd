extends GutTest
## 2026-12-25 (cowir-story): the tips a player gets after losing a duel named a foe that does not exist, a Defend command nobody has, and an opening "every third round" no enemy keeps.

const DUELS := {
	"fighter": "fighter_skeleton_knight",
	"cleric": "cleric_survive_target",
	"rogue": "rogue_lockward",
	"mage": "mage_prismatic_construct",
	"bard": "bard_hostile_courtier",
}


func _table(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _bare(foe: String) -> String:
	return foe.trim_prefix("The ")


func _tip(job: String, tier: int) -> Dictionary:
	return TutorialHints.HINTS.get("spotlight_hint_%s_%d" % [job, tier], {})


func test_each_tip_is_titled_with_the_name_its_foe_fights_under() -> void:
	var monsters := _table("res://data/monsters.json")
	for job in DUELS:
		var foe: String = str((monsters.get(DUELS[job], {}) as Dictionary).get("name", ""))
		assert_ne(foe, "", "CONTROL: %s has a name" % DUELS[job])
		for tier in [1, 2, 3]:
			var title: String = str(_tip(job, tier).get("title", ""))
			assert_eq(_bare(title.get_slice(" — ", 0)), _bare(foe), "%s tip %d" % [job, tier])


func test_no_advice_names_a_command_or_a_rhythm_the_game_lacks() -> void:
	var monsters := _table("res://data/monsters.json")
	for job in DUELS:
		var advice: Array = [str(((monsters[DUELS[job]] as Dictionary)["one_shot"] as Dictionary)["setup_hint"])]
		for tier in [1, 2, 3]:
			advice.append(str(_tip(job, tier).get("body", "")))
		for line in advice:
			assert_ne(line, "", "CONTROL: %s has its advice" % job)
			assert_false("Defend" in line, "the command is Defer: %s" % line)
			assert_false("third round" in line, "the foe keeps no such count: %s" % line)
			assert_false("opposing element" in line, "the Construct is weak to its own colour: %s" % line)


func test_the_bards_recipe_names_only_songs_that_count_and_says_which_comes_later() -> void:
	var body: String = str(_tip("bard", 3)["body"])
	var abilities := _table("res://data/abilities.json")
	var bard: Dictionary = _table("res://data/jobs.json")["bard"]
	for id in ["lullaby", "discord"]:
		assert_string_contains(body, str(abilities[id]["name"]))
		assert_eq(str(abilities[id]["type"]), "song", "%s must be a song to sway" % id)
	assert_has(bard["abilities"], "lullaby", "the first song named is one every Bard has")
	assert_does_not_have(bard["abilities"], "discord", "CONTROL: Discord is learned, so the tip says once you know it")
	assert_string_contains(body, "once you know it")
	assert_ne(str(abilities["riff"]["type"]), "song", "a Riff does not sway, as the tip says")
	var need: int = int(_table("res://data/monsters.json")["bard_hostile_courtier"]["win_condition"]["value"])
	assert_eq(need, 3, "the tip says three songs")


func test_a_lullaby_that_fails_to_put_the_courtier_to_sleep_still_sways() -> void:
	var foe := Combatant.new()
	foe.initialize({"name": "Courtier", "max_hp": 9999, "max_mp": 99, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	add_child_autofree(foe)
	foe.set_meta("monster_type", "bard_hostile_courtier")
	var bard := Combatant.new()
	bard.initialize({"name": "Bard", "max_hp": 999, "max_mp": 999, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	add_child_autofree(bard)
	var song: Dictionary = JobSystem.get_ability("lullaby").duplicate(true)
	song["effect_chance"] = 0.0
	BattleManager._execute_support_ability(bard, song, [foe])
	assert_false(foe.has_status("sleep"), "CONTROL: this one missed")
	assert_eq(int(foe.get_meta("_swayed_stacks", 0)), 1, "a song that misses its sleep still counts")
	song["effect_chance"] = 1.0
	BattleManager._execute_support_ability(bard, song, [foe])
	assert_true(foe.has_status("sleep"), "CONTROL: this one landed")
	BattleManager._execute_support_ability(bard, song, [foe])
	assert_eq(int(foe.get_meta("_swayed_stacks", 0)), 3, "and singing to a sleeper counts too")


## 2026-12-27: the Knight now keeps a rhythm, so the tips teach it; these facts are what they say.
func test_the_knights_tips_count_the_rhythm_he_keeps() -> void:
	var knight: Dictionary = _table("res://data/monsters.json")["fighter_skeleton_knight"]
	var beat: Dictionary = knight["cadence"]
	assert_eq(int(beat["every"]), 2, "tip III says two plain turns")
	assert_eq(int(beat["charge_turns"]), 1, "and one wind-up")
	assert_has(knight["abilities"], str(beat["signature"]), "the heavy blow is one of his own")
	assert_gt(int((knight["oath"] as Dictionary)["patience"]), 0, "tip II says he holds his other blows while you guard")
	assert_has(knight["abilities"], "masterite_iron_guard", "the guard tip III names is his")
	assert_string_contains(str(_tip("fighter", 2)["body"]), "winds up")
	assert_string_contains(str(_tip("fighter", 3)["body"]), "Two plain turns, a wind-up, the heavy blow")
	assert_string_contains(str((knight["one_shot"] as Dictionary)["setup_hint"]), "winds up")
