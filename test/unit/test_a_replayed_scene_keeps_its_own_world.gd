extends GutTest

## From World 2, the Theater showed World 1's scenes with "Band Kid" and her hoodie in the box: names and faces came from where the player stood (2026-12-25).

const DirectorScript := preload("res://src/cutscene/CutsceneDirector.gd")

var _was: int


func before_each() -> void:
	_was = GameState.current_world


func after_each() -> void:
	GameState.current_world = _was


## The Bard's name in the box while a scene of `scene_world` plays with the player in `underfoot`.
func _tag(scene_world: int, underfoot: int, replay: bool) -> String:
	GameState.current_world = underfoot
	var d: Node = DirectorScript.new()
	add_child_autofree(d)
	d.play_cutscene_from_data("probe", {"id": "probe", "world": scene_world, "background": "throne_room", "steps": [{"type": "wait", "duration": 30.0}]}, replay)
	var tag: String = d._get_or_create_dialogue().speaker_label("Bard")
	d._skipping = true
	var until := Time.get_ticks_msec() + 5000
	while d.is_active() and Time.get_ticks_msec() < until:
		await get_tree().process_frame
	assert_false(d.is_active(), "CONTROL: the scene is over, nothing leaks into the next")
	return tag


func test_the_theater_shows_them_as_they_were() -> void:
	assert_eq(await _tag(1, 2, true), "Bard", "a World 1 scene, watched from World 2")
	assert_eq(await _tag(2, 1, true), "Band Kid", "and a World 2 scene, watched from World 1")


func test_a_scene_as_it_happens_still_follows_the_world_underfoot() -> void:
	assert_eq(await _tag(1, 2, false), "Band Kid", "CONTROL: only a replay asks the scene")


func test_a_scene_that_says_whose_names_is_believed_either_way() -> void:
	var d: Node = DirectorScript.new()
	add_child_autofree(d)
	for replay in [true, false]:
		d._replay = replay
		assert_eq(d._whose_names({"world": 2, "people_of_world": 1}), 1)
	d._replay = true
	assert_eq(d._whose_names({}), -1, "a scene with no world of its own follows the one underfoot")
