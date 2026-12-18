extends GutTest

## The Theater (CutsceneGallery) rebuilds itself when a pad is plugged, pulled or rebound, and the rebuild freed every
## child, including the CutsceneDirector a replay plays through. Mid-replay that killed the scene without its finish
## signal, so the gallery stayed hidden and ignored input; after a replay it left a freed director the next one called.
## The rebuild now keeps the director.

const GALLERY := preload("res://src/ui/CutsceneGallery.gd")
var _seen_key := ""


func after_each() -> void:
	if _seen_key != "":
		GameState.game_constants.erase(_seen_key)
	_seen_key = ""


## A gallery with its first world's first scene marked seen and selected.
func _gallery_with_a_seen_scene() -> Control:
	var probe: Control = GALLERY.new()
	add_child_autofree(probe)
	var world: int = probe._world_order[0]
	var id: String = str(probe._items_by_world[world][0]["id"])
	_seen_key = CutsceneDirector.SEEN_KEY_PREFIX + id
	GameState.game_constants[_seen_key] = true
	var g: Control = GALLERY.new()
	add_child_autofree(g)
	g._selected_world_idx = 0
	g._selected_item_idx = 0
	g._update_display()
	assert_true(bool(g._current_entry().get("unlocked", false)), "CONTROL: the selected scene is replayable")
	return g


func _end_the_scene(d: Node) -> void:
	var frames := 0
	while is_instance_valid(d) and d.is_active() and frames < 900:
		if frames % 20 == 0:
			d._trigger_skip()
		await get_tree().process_frame
		frames += 1


func _fire_pad_change() -> void:
	InputProfileManager.input_device_changed.emit(true)
	await get_tree().process_frame
	await get_tree().process_frame


func test_a_pad_change_mid_replay_keeps_the_scene_and_the_gallery_comes_back() -> void:
	var g := _gallery_with_a_seen_scene()
	g._try_replay_selected()
	var d: Node = g._cutscene_director
	assert_true(d != null and d.is_active() and g._playing, "CONTROL: the replay is playing")
	if d == null:
		return
	await _fire_pad_change()
	assert_true(is_instance_valid(d), "a pad change mid-replay must not free the director playing it")
	if not is_instance_valid(d):
		return
	assert_eq(d.get_parent(), g, "the director stays the gallery's")
	assert_true(d.is_active(), "and the scene is still playing")
	await _end_the_scene(d)
	assert_false(d.is_active(), "CONTROL: the scene ended within budget")
	assert_false(g._playing, "the gallery takes input again once the scene ends")
	assert_true(g.visible, "and shows itself again")


func test_a_pad_change_after_a_replay_leaves_a_director_the_next_replay_can_use() -> void:
	var g := _gallery_with_a_seen_scene()
	g._try_replay_selected()
	var d: Node = g._cutscene_director
	assert_not_null(d, "CONTROL: the first replay made a director")
	if d == null:
		return
	await _end_the_scene(d)
	assert_false(g._playing, "CONTROL: the first replay finished")
	await _fire_pad_change()
	assert_true(is_instance_valid(g._cutscene_director), "a pad change after a replay must not leave the gallery holding a freed director")
	if not is_instance_valid(g._cutscene_director):
		return
	g._try_replay_selected()
	assert_true(g._cutscene_director.is_active() and g._playing, "and the next replay plays")
	await _end_the_scene(g._cutscene_director)
