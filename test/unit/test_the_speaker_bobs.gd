extends GutTest

## In a staged scene up to eleven people stand together, and only the name in the box said who was talking (2026-12-27).

var _saved_map = null
var _stage: Node2D
var _d: Node


func before_each() -> void:
	_saved_map = MapSystem.current_map
	_stage = Node2D.new()
	add_child_autofree(_stage)
	MapSystem.current_map = _stage
	_d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(_d)


func after_each() -> void:
	MapSystem.current_map = _saved_map if is_instance_valid(_saved_map) else null


func _put(id: String, spec: Dictionary, at: Vector2 = Vector2.ZERO) -> CutsceneActor:
	var step := spec.duplicate()
	step.merge({"id": id, "at": [at.x, at.y]})
	_d._step_spawn_actor(step)
	return _d._get_actor(id)


func _bobs(a: CutsceneActor) -> bool:
	return a._bob_tween != null and a._bob_tween.is_valid()


func test_every_named_speaker_of_the_staged_scenes_finds_their_own_figure() -> void:
	var checked := 0
	for want in [["Elder Theron", "elder"], ["Scholar Milo", "milo"], ["Phil the Lost", "phil"], ["Lawn Guy", "lawn_guy"],
			["Villager at the Well", "well_villager"], ["Villager at the Pump", "pump_villager"], ["Child's Mother", "child_mother"],
			["Child", "child"], ["Rogue", "rogue"]]:
		for id in ["elder", "milo", "phil", "lawn_guy", "well_villager", "pump_villager", "stoop_villager", "child", "child_mother", "rogue", "bard"]:
			if _d._get_actor(id) == null:
				_put(id, {"kind": "npc", "archetype": "young_man"})
		assert_eq(_d._actor_who_says(want[0]), _d._get_actor(want[1]), want[0])
		checked += 1
	assert_eq(checked, 9)
	assert_null(_d._actor_who_says(""), "narration belongs to nobody")
	assert_null(_d._actor_who_says("???"), "nor does a stranger's voice")


func test_the_real_box_makes_its_speaker_bob_once_and_land() -> void:
	var rogue := _put("rogue", {"kind": "party", "job": "rogue"})
	var bard := _put("bard", {"kind": "party", "job": "bard"})
	var ground: float = rogue._sprite.position.y
	_d._get_or_create_dialogue().show_dialogue([{"speaker": "Rogue", "text": "Hm.", "theme": "rogue"}])
	assert_true(_bobs(rogue), "the Rogue bobs")
	assert_false(_bobs(bard), "the Bard is listening")
	var up := 0.0
	for _i in 120:
		await get_tree().process_frame
		up = maxf(up, ground - rogue._sprite.position.y)
		if not _bobs(rogue):
			break
	assert_gt(up, 0.5, "off the ground")
	assert_almost_eq(rogue._sprite.position.y, ground, 0.01, "and back on it")
	_d._on_line_shown("Rogue")
	assert_false(_bobs(rogue), "a second line in a row is the same breath")


func test_nobody_bobs_out_of_a_walk_a_kneel_or_a_boss() -> void:
	var a := _put("mage", {"kind": "party", "job": "mage"})
	a.set_kneel(1.0)
	_d._on_line_shown("Mage")
	assert_false(_bobs(a), "on one knee")
	a.set_kneel(0.0)
	a._walking = true
	a.bob()
	assert_false(_bobs(a), "walking")
	a._walking = false
	a.bob()
	assert_true(_bobs(a), "CONTROL: standing, they do")
	var m := _put("mordaine", {"kind": "npc", "archetype": "chancellor_mordaine"})
	var w := _put("warden", {"kind": "monster", "monster": "masterite_warden_medieval"})
	_d._on_line_shown("Mordaine")
	_d._on_line_shown("Warden")
	assert_false(_bobs(m) or _bobs(w), "a boss keeps still")


func test_in_a_party_pop_the_listeners_turn_to_each_speaker() -> void:
	_put("pop_rogue", {"kind": "party", "job": "rogue"}, Vector2(0, 0))
	_put("pop_fighter", {"kind": "party", "job": "fighter"}, Vector2(200, 0))
	var mage := _put("pop_mage", {"kind": "party", "job": "mage"}, Vector2(100, 0))
	_d._pop_listeners = ["mage"]
	_d._on_line_shown("Rogue")
	assert_eq(mage._facing, CutsceneActor.Dir.LEFT, "to the Rogue")
	_d._on_line_shown("Fighter")
	assert_eq(mage._facing, CutsceneActor.Dir.RIGHT, "then to the Fighter")
