extends GutTest

## The Warden and the Tempo spoke before their fights as a portrait over a dimmed village, their own figure two tiles tall (2026-12-26). The dragons already come up large.

const WHO := {"world1_warden_encounter": "masterite_warden_medieval", "world1_tempo_encounter": "masterite_tempo_medieval"}

var _d: Node


func before_each() -> void:
	_d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(_d)


func _steps(id: String) -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id))["steps"]


func test_each_is_standing_there_before_the_first_word() -> void:
	var sheets: Dictionary = SpriteList.at("res://data/sprite_manifest.json")["monster_sheets"]
	_d._skipping = true
	for id in WHO:
		var spoke := false
		for step in _steps(id):
			if step["type"] in ["branch", "dialogue"]:
				spoke = true
				break
			if step["type"] in ["show_figure", "move_figure"]:
				_d._execute_step(step)
		assert_true(spoke, "CONTROL: %s has words" % id)
		var spr = _d._props.get(WHO[id], null)
		assert_not_null(spr, "%s is there" % WHO[id])
		if spr == null:
			continue
		var at: Vector2 = spr.position / _d.get_viewport().get_visible_rect().size
		var looks_right: bool = str(sheets[WHO[id]].get("drawn_facing", "")) == "right"
		assert_eq(at.x < 0.5, looks_right, "%s looks at the party in the middle" % id)
		assert_between(at.y, 0.6, 0.85, "%s stands on the ground" % id)


func test_each_arrives_to_a_sound() -> void:
	for id in WHO:
		var steps := _steps(id)
		for i in steps.size():
			if steps[i]["type"] == "show_figure":
				assert_eq(str(steps[i - 1]["type"]), "play_sfx", "%s: the cue starts with the figure" % id)
				assert_true(SoundManager._sfx_manifest.has(str(steps[i - 1].get("sfx", ""))), "%s: and it is a real one" % id)


func test_the_small_one_in_the_village_gives_way_and_comes_back() -> void:
	var was: Node = MapSystem.current_map
	var village := Node2D.new()
	var encounter = load("res://src/exploration/MasteriteEncounter.gd").new()
	encounter.monster_id = "masterite_tempo_medieval"
	encounter._build_silhouette()
	village.add_child(encounter)
	add_child_autofree(village)
	MapSystem.current_map = village
	var small: Node2D = encounter.get_node("MasteriteSilhouette")
	assert_true(small.visible, "CONTROL: it waits on its tile")
	_d._show_the_place()
	_d._step_show_figure({"monster": "masterite_tempo_medieval", "at": [0.68, 0.76], "scale": 2})
	assert_false(small.visible, "one Tempo, not two")
	_d._end_staging()
	assert_true(small.visible, "whoever runs from the fight finds it there")
	MapSystem.current_map = was if is_instance_valid(was) else null
