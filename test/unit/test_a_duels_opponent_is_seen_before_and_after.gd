extends GutTest

## The cave's three duels described their opponent at length over an empty floor (2026-12-24). It stands there before the fight, lies there after, and goes with its own words.
## The Cleric's stays unseen: the party "could not see what she was fighting".

const DUELS := {
	"fighter_ch2": "fighter_skeleton_knight",
	"rogue_ch3": "rogue_lockward",
	"mage_ch3": "mage_prismatic_construct",
}


func _steps(id: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_spotlight_%s.json" % id))["steps"]


func test_it_stands_there_falls_and_goes() -> void:
	for id in DUELS:
		var order: Array = []
		for step in _steps(id):
			match str(step.get("type", "")):
				"show_figure":
					assert_eq(str(step["monster"]), DUELS[id])
					order.append(str(step.get("pose", "idle")))
				"battle":
					assert_true(step["enemies"].has(DUELS[id]), "CONTROL: %s fights whom it shows" % id)
					order.append("battle")
				"hide_prop":
					assert_gt(float(step.get("fade", 0.0)), 0.0)
					order.append("gone")
		assert_eq(order, ["idle", "battle", "dead", "gone"], id)


func test_the_clerics_opponent_stays_unseen() -> void:
	assert_false(_steps("cleric_ch1").any(func(s): return s.get("type") == "show_figure"))
	assert_true(str(_steps("cleric_ch1")).contains("see what she was fighting"), "CONTROL: the words still say so")


func test_a_figure_can_come_out_of_nothing() -> void:
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	var step := {"monster": "mage_prismatic_construct", "appear": 0.1}
	d._step_show_figure(step)
	d._step_appear_prop(step)
	assert_eq(d._props["mage_prismatic_construct"].modulate.a, 0.0, "it starts from nothing")
	d._skipping = true
	d._step_show_figure(step)
	d._step_appear_prop(step)
	assert_eq(d._props["mage_prismatic_construct"].modulate.a, 1.0, "a skip has it there")
	d._skipping = false
