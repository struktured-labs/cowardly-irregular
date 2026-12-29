extends GutTest

## Two tips promised what no code did: "Higher speed = more risk" in autogrind (the danger grows with the session's length) and formations that "pair with Formation Specials" (those ask only for jobs) (2026-12-27).


func _words(id: String) -> String:
	var tip: Dictionary = TutorialHints.HINTS[id]
	return str(tip.get("body", "")) + " " + str(tip.get("remote_body", ""))


func test_autogrind_danger_grows_with_the_session() -> void:
	var words := _words("autogrind")
	assert_false(words.contains("Higher speed"), "speed is no risk")
	assert_true(words.contains("The longer you go"), "length is")
	assert_gt(AutogrindSystem.efficiency_growth_rate, 0.0, "CONTROL: rewards and danger climb per battle")


func test_formation_specials_ask_for_jobs_not_for_a_formation() -> void:
	for special in load("res://src/autogrind/HeadlessBattleResolver.gd").FORMATIONS:
		assert_true(special.has("required_jobs"), "%s asks who is there" % special.get("id", "?"))
		for key in special:
			assert_false(str(key) in ["stance", "party_formation"], "and not where they stand")
	assert_false(_words("first_formation").contains("pair with"), "so the tip must not say they pair")


## The numbers in the tip are the formations' own, so a rebalance that moves one reds here (2026-12-28).
func test_the_formation_numbers_are_the_formations_own() -> void:
	var said := _words("first_formation")
	assert_string_contains(said, "1 in %d blows" % roundi(1.0 / BattleFormation.TANK_STEPS_IN), "Diamond")
	assert_string_contains(said, "%d%% less" % roundi((1.0 - BattleFormation.SPREAD_WIDE) * 100.0), "Spread, party-wide")
	assert_string_contains(said, "%d%% more" % roundi((BattleFormation.SPREAD_SINGLE - 1.0) * 100.0), "Spread, single")
	assert_eq(BattleFormation.TANK_JOBS, ["guardian", "fighter"], "the tip names a Guardian or Fighter as Diamond's tank; a new tank job must reach its words")
	assert_string_contains(said, "a Guardian or Fighter", "Diamond")
