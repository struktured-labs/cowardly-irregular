extends GutTest

## World 1's small map: Ironhaven's name wrapped from the bottom corner to the top one, beside two other towns, and "Shadow" ran
## over the map's edge. Judged on the real map's own places, with each label's real width.

const OverworldSceneScript := preload("res://src/exploration/OverworldScene.gd")
const MinimapScript := preload("res://src/exploration/OverworldMinimap.gd")

var _map: Node = null
var _saved: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	GameState.game_constants["cutscene_flag_world1_harmonia_after_cave_complete"] = true
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var scene: Node = OverworldSceneScript.new()
	vp.add_child(scene)
	await get_tree().process_frame
	for n in scene.find_children("*", "", true, false) + scene.get_children():
		if n.get_script() == MinimapScript:
			_map = n
	if _map == null and "_minimap" in scene:
		_map = scene._minimap


func after_each() -> void:
	GameState.game_constants = _saved
	Mode7Overlay.is_active = false


func _panel() -> Rect2:
	return Rect2(_map._bg.position + Vector2(4, 4), Vector2.ONE * MinimapScript.MAP_SIZE)


func _dots() -> Dictionary:
	var out := {}
	for key in _map._transitions:
		var name: String = MinimapScript.SHORT_NAMES.get(key, "")
		if name != "" and _map._transitions[key] != Vector2.ZERO:
			out[name] = _map._world_to_minimap(_map._transitions[key])
	return out


func test_every_name_is_nearest_its_own_dot_or_close_to_it() -> void:
	assert_not_null(_map, "control: World 1 has its small map")
	var dots := _dots()
	assert_gt(_map._labels.size(), 10, "control: its places are named")
	for lbl in _map._labels:
		var box := Rect2(lbl.position, Vector2(lbl.get_combined_minimum_size().x, 9.0))
		var dot: Vector2 = dots[lbl.text]
		var away: float = dot.distance_to(dot.clamp(box.position, box.end))
		assert_lt(away, 24.0, "'%s' stands %.0f px from its dot" % [lbl.text, away])


func test_no_name_runs_over_the_edge_or_another_name() -> void:
	var boxes: Array[Rect2] = []
	for lbl in _map._labels:
		var box := Rect2(lbl.position, Vector2(lbl.get_combined_minimum_size().x, 9.0))
		assert_true(_panel().encloses(box), "'%s' leaves the map: %s" % [lbl.text, str(box)])
		for other in boxes:
			assert_false(other.intersects(box), "'%s' lies on another name" % lbl.text)
		boxes.append(box)
