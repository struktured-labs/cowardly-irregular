extends GutTest

## World 2's arrival put five heroes and the Lawn Guy on a map drawn through the Mode 7 tilt, which stands up only the player: none of them could be seen (2026-12-24, first photographs).


class Stage extends Node2D:
	var _mode7: Mode7Overlay


var _was_active: bool
var _map: Node


func before_each() -> void:
	_was_active = Mode7Overlay.is_active
	_map = MapSystem.current_map


func after_each() -> void:
	Mode7Overlay.is_active = _was_active
	MapSystem.current_map = _map if is_instance_valid(_map) else null


func _tilted() -> Array:
	var stage := Stage.new()
	add_child_autofree(stage)
	var player := Node2D.new()
	var cam := Camera2D.new()
	cam.name = "Camera"
	player.add_child(cam)
	stage.add_child(player)
	Mode7Overlay.apply_camera(cam, true)
	stage._mode7 = Mode7Overlay.new()
	stage.add_child(stage._mode7)
	stage._mode7.setup(stage, player)
	MapSystem.current_map = stage
	return [stage, cam]


func _director(flat: bool) -> Node:
	var d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(d)
	d._flat_view = flat
	return d


func test_the_tilt_steps_aside_and_comes_back() -> void:
	var t := _tilted()
	var m: Mode7Overlay = t[0]._mode7
	var tilted_zoom: Vector2 = t[1].zoom
	var tilted_offset: Vector2 = t[1].offset
	assert_true(m._mode7_layer.visible, "CONTROL: the map is tilted")
	var d := _director(true)
	d._begin_staging(false)
	assert_false(m._mode7_layer.visible, "seen from above")
	assert_false(m._player_overlay_layer.visible, "without the tilt's own copy of the player")
	assert_gt(t[1].zoom.x, tilted_zoom.x, "and near enough to see them")
	d._end_staging()
	assert_true(m._mode7_layer.visible, "then tilted again")
	assert_eq([t[1].zoom, t[1].offset, m.enabled], [tilted_zoom, tilted_offset, true])


func test_a_scene_that_does_not_ask_keeps_the_tilt() -> void:
	var t := _tilted()
	_director(false)._begin_staging(false)
	assert_true(t[0]._mode7._mode7_layer.visible)


func test_the_scenes_with_a_crowd_on_an_overworld_ask() -> void:
	for id in ["world2_prologue", "demo_end"]:
		var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id))
		assert_true(bool(scene.get("flat_view", false)), id)
