extends GutTest

## Only Harmonia's people kept hours: in the other World 1 villages small children ran about at midnight.

const DIR := "res://src/maps/villages/"
const DAY := 0.3
const NIGHT := 0.8
const HOME_BY_NIGHT := {"HarmoniaVillage": "Young Pip", "EldertreeVillage": "Moss Kid Tilly", "FrostholdVillage": "Child Lumi",
	"IronhavenVillage": "Soot-Faced Pip", "SandriftVillage": "Camel Haggler Omid"}
## Out at midnight on purpose, both in the village of the dead.
const NEVER_SLEEPS := ["Creepy Child Wednesday", "Wisp the Boy"]

var _saved_phase: float = 0.0


func before_each() -> void:
	_saved_phase = GameState.day_phase


func after_each() -> void:
	GameState.day_phase = _saved_phase


func _village(stem: String, phase: float) -> Node2D:
	GameState.day_phase = phase
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var v: Node2D = (load(DIR + stem + ".gd") as GDScript).new()
	vp.add_child(v)
	return v


func _out(v: Node2D) -> Dictionary:
	var out := {}
	for n in v.npcs.get_children():
		if n.get("npc_name") != null and not n.is_queued_for_deletion():
			out[str(n.npc_name)] = n
	return out


func test_each_is_out_by_day_and_home_by_night() -> void:
	for stem in HOME_BY_NIGHT:
		var who: String = HOME_BY_NIGHT[stem]
		assert_true(_out(_village(stem, DAY)).has(who), "%s: %s is out by day" % [stem, who])
		assert_false(_out(_village(stem, NIGHT)).has(who), "%s: %s has gone home by night" % [stem, who])


func test_no_other_child_is_out_at_midnight() -> void:
	var by_day := 0
	for stem in HOME_BY_NIGHT.keys() + ["GrimhollowVillage"]:
		for phase in [DAY, NIGHT]:
			var out := _out(_village(stem, phase))
			for who in out:
				var is_child: bool = str(out[who].get("sprite_archetype")) == "child" or str(out[who].get("npc_type")) == "child"
				if is_child and phase == DAY:
					by_day += 1
				elif is_child:
					assert_true(NEVER_SLEEPS.has(who), "%s: %s is a child and out at midnight: give them hours" % [stem, who])
	assert_gt(by_day, 4, "control: children were found by day")


func test_a_walker_comes_back_to_the_same_line() -> void:
	var v := _village("EldertreeVillage", DAY)
	var line: Array = _out(v)["Moss Kid Tilly"].get_patrol()
	assert_eq(line.size(), 2, "control: a line to walk")
	for row in v._shifts:
		var again: Node = row["make"].call()
		if str(again.npc_name) == "Moss Kid Tilly":
			assert_eq(again.get_patrol(), line, "Tilly races the snail where she always does")
		again.free()
