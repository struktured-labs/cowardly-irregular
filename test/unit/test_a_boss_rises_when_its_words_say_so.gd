extends GutTest

## "A massive dragon of living ice unfurls from the cavern wall" was said over a figure two tiles tall (2026-12-24). It rises large, facing the player, in place of the small one.

const BOSSES := {
	"pyrroth": "fire_dragon", "glacius": "ice_dragon", "voltharion": "lightning_dragon",
	"umbraxis": "shadow_dragon", "cartographer_wraith": "cartographer_wraith", "rat_king": "cave_rat_king",
}


class Cave extends Node2D:
	pass


func _steps(id: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_%s_intro.json" % id))["steps"]


func test_each_rises_before_it_speaks_on_the_side_it_looks_away_from() -> void:
	var sheets: Dictionary = SpriteList.at("res://data/sprite_manifest.json")["monster_sheets"]
	for id in BOSSES:
		var shown := -1
		var spoke := -1
		var steps := _steps(id)
		for i in steps.size():
			if steps[i]["type"] == "show_figure" and shown < 0:
				shown = i
				assert_eq(str(steps[i]["monster"]), BOSSES[id])
				assert_gt(float(steps[i]["appear"]), 0.0, "%s comes out of nothing" % id)
				var looks_right: bool = str(sheets[BOSSES[id]].get("drawn_facing", "")) == "right"
				assert_eq(float(steps[i]["at"][0]) < 0.5, looks_right, "%s looks at the player in the middle" % id)
			elif steps[i]["type"] == "dialogue" and spoke < 0:
				spoke = i
		assert_between(shown, 1, spoke, "%s is there before the first word" % id)


func test_the_small_one_on_the_map_gives_way_and_comes_back() -> void:
	var was: Node = MapSystem.current_map
	var cave := Cave.new()
	var small := Node2D.new()
	small.name = "BossMarker"
	cave.add_child(small)
	add_child_autofree(cave)
	MapSystem.current_map = cave
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	d._show_the_place()
	assert_true(small.visible, "CONTROL: it waits on its tile")
	d._step_show_figure({"monster": "ice_dragon", "at": [0.75, 0.76], "scale": 2})
	assert_false(small.visible, "one dragon, not two")
	d._end_staging()
	assert_true(small.visible, "whoever runs from the fight finds it there")
	MapSystem.current_map = was if is_instance_valid(was) else null


func test_the_cave_names_what_it_puts_there() -> void:
	for cave in ["DragonCave", "WhisperingCave"]:
		var src := FileAccess.get_file_as_string("res://src/maps/dungeons/%s.gd" % cave)
		assert_true(src.contains("marker.name = \"BossMarker\""), "%s: the name the scene looks for" % cave)
