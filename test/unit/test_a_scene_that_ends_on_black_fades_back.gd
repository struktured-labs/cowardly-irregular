extends GutTest

## cowir-cutscenes 2026-12-02: nine scenes end on a fade_to_black nothing lifts, and _end_cutscene cleared it in one frame, so play snapped from black to the map.
## Now the black holds through cutscene_finished and fades back in, unless a chained scene takes it over.

const DirectorScript := preload("res://src/cutscene/CutsceneDirector.gd")

var _d
var _rect_at_emit: Array = []
var _chain: Dictionary = {}


func before_each() -> void:
	_d = DirectorScript.new()
	add_child_autofree(_d)
	_rect_at_emit = []
	_chain = {}
	_d.cutscene_finished.connect(_on_finished)


func after_each() -> void:
	if _d and is_instance_valid(_d):
		_d._active = false


func _on_finished(_id: String) -> void:
	_rect_at_emit = [_d._effects_rect.visible, _d._effects_rect.color.a]
	if not _chain.is_empty():
		var next: Dictionary = _chain
		_chain = {}
		_d.play_cutscene_from_data("chained", next)


func _scene(steps: Array) -> Dictionary:
	return {"id": "t", "world": 1, "steps": steps}


func _play(data: Dictionary) -> void:
	_d.play_cutscene_from_data("t", data)
	var frames := 0
	while _rect_at_emit.is_empty() and frames < 600:
		await get_tree().process_frame
		frames += 1


func _wait_rect_hidden(budget: int = 240) -> int:
	var frames := 0
	while _d._effects_rect.visible and frames < budget:
		await get_tree().process_frame
		frames += 1
	return frames


func test_a_scene_ending_on_black_holds_it_then_fades_back() -> void:
	await _play(_scene([{"type": "fade_to_black", "duration": 0.05}]))
	assert_eq(_rect_at_emit.size(), 2, "CONTROL: the scene finished")
	assert_true(_rect_at_emit[0] and _rect_at_emit[1] >= 0.99, "the black is still up when the scene finishes, so play does not snap in: %s" % [_rect_at_emit])
	await get_tree().process_frame
	var mid: float = _d._effects_rect.color.a
	assert_true(_d._effects_rect.visible and mid > 0.0, "a frame later it is lifting, not gone: alpha %.2f" % mid)
	var frames := await _wait_rect_hidden()
	assert_false(_d._effects_rect.visible, "the black lifts within %d frames" % frames)
	assert_false(_d.visible, "the director hides once it has")


func test_a_scene_that_lifts_its_own_black_is_unchanged() -> void:
	await _play(_scene([{"type": "fade_to_black", "duration": 0.05}, {"type": "fade_from_black", "duration": 0.05}]))
	assert_eq(_rect_at_emit, [false, 0.0], "CONTROL: a scene that faded back finishes clear, as before")


func _until_step(step_type: String, budget: int = 240) -> float:
	var lowest := 1.0
	var frames := 0
	while _d._step_now != step_type and frames < budget:
		lowest = minf(lowest, _d._effects_rect.color.a if _d._effects_rect.visible else 0.0)
		await get_tree().process_frame
		frames += 1
	assert_eq(_d._step_now, step_type, "CONTROL: the chained scene reached its first step")
	return lowest


func _let_the_chain_finish() -> void:
	var frames := 0
	while (_d._active or _d._effects_rect.visible) and frames < 600:  # a chain that itself ends on black is still fading back; freeing the director mid-fade logs an engine error
		await get_tree().process_frame
		frames += 1
	assert_false(_d._effects_rect.visible, "CONTROL: the chain and any fade it started are done before the director is freed")


func test_a_chained_scene_without_a_fade_plays_over_the_map() -> void:
	_chain = _scene([{"type": "stop_music"}, {"type": "wait", "duration": 0.2}])
	await _play(_scene([{"type": "fade_to_black", "duration": 0.05}]))
	await _until_step("wait")
	assert_false(_d._effects_rect.visible, "a chained scene whose first visible step is not a fade plays over the map, not under the old black")
	await _let_the_chain_finish()


func test_a_chained_scene_that_opens_from_black_keeps_it() -> void:
	_chain = _scene([{"type": "stop_music"}, {"type": "fade_from_black", "duration": 0.3}, {"type": "wait", "duration": 0.1}])
	await _play(_scene([{"type": "fade_to_black", "duration": 0.05}]))
	var lowest := await _until_step("fade_from_black")
	assert_gt(lowest, 0.99, "the black stays up every frame until the chained scene's own fade takes it: no flash of the map between them")
	await _let_the_chain_finish()


func test_a_chained_scene_that_opens_by_fading_to_black_does_not_flash() -> void:
	_chain = _scene([{"type": "stop_music"}, {"type": "fade_to_black", "duration": 0.2}, {"type": "wait", "duration": 0.1}])
	await _play(_scene([{"type": "fade_to_black", "duration": 0.05}]))
	var lowest := await _until_step("wait")
	assert_gt(lowest, 0.99, "a chained scene that opens like the epilogues (fade_to_black) starts from the held black, not from clear")
	await _let_the_chain_finish()
