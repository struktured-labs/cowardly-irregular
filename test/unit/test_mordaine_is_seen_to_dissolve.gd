extends GutTest

## World 1's last scene told its two biggest moments over an unchanging painting: she dissolves, and a suburb shows behind the walls (2026-12-24).

const SCENE := "res://data/cutscenes/world1_mordaine_defeat.json"
const WHO := "chancellor_mordaine"

var _d: Node
var _calm: bool


func before_each() -> void:
	_calm = GameState.reduce_flashes
	GameState.reduce_flashes = false
	_d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(_d)
	_d._try_load_backdrop_image({"background": "throne_room"})


func after_each() -> void:
	GameState.reduce_flashes = _calm


func _shown() -> String:
	return _d._background_texture.texture.resource_path.get_file().get_basename()


func test_the_scene_shows_each_moment_before_it_is_told() -> void:
	var order: Array = []
	for step in JSON.parse_string(FileAccess.get_file_as_string(SCENE))["steps"]:
		var kind := str(step.get("type", ""))
		if kind in ["show_figure", "hide_prop", "glimpse"]:
			order.append(kind)
		elif kind == "narration":
			var text := str(step.get("lines", [step.get("text", "")])[0])
			if text in ["She dissolved.", "The throne room flickered."]:
				order.append(text)
	assert_eq(order, ["show_figure", "hide_prop", "She dissolved.", "glimpse", "The throne room flickered."])


func test_she_stands_there_and_fades() -> void:
	_d._step_show_figure({"monster": WHO})
	var her = _d._props.get(WHO)
	assert_not_null(her, "she is on screen")
	if her == null:
		return
	assert_gt(her.sprite_frames.get_frame_count(&"idle"), 1, "and she breathes")
	assert_gt(her.get_index(), _d._background_dim.get_index(), "in front of the painting and its dimming")
	await _d._step_fade_prop({"prop": WHO, "fade": 0.1})
	assert_almost_eq(her.modulate.a, 0.0, 0.01, "she goes out slowly")
	_d._step_hide_prop({"prop": WHO})
	assert_false(_d._props.has(WHO))


func test_the_street_shows_and_the_room_settles_back() -> void:
	var seen := {}
	var look := func() -> void: seen[_shown()] = true
	get_tree().process_frame.connect(look)
	await _d._step_glimpse({"still": "maple_heights_street", "times": 1})
	get_tree().process_frame.disconnect(look)
	assert_true(seen.has("maple_heights_street"), "the street was there")
	assert_eq(_shown(), "throne_room", "then the room settled back into itself")
	assert_true(_d._background_dim.visible, "dimmed as before")


func test_reduce_flashes_gets_one_long_look() -> void:
	GameState.reduce_flashes = true
	var changes := [0, _shown()]
	var look := func() -> void:
		if _shown() != changes[1]:
			changes[0] += 1
			changes[1] = _shown()
	get_tree().process_frame.connect(look)
	await _d._step_glimpse({"still": "maple_heights_street", "times": 3})
	await get_tree().process_frame
	get_tree().process_frame.disconnect(look)
	assert_eq(changes[0], 2, "there once and back once, no flicker")


func test_a_skip_shows_nothing_and_leaves_the_room() -> void:
	_d._skipping = true
	await _d._step_glimpse({"still": "maple_heights_street"})
	assert_eq(_shown(), "throne_room")
	_d._skipping = false


func test_she_is_there_when_the_doors_open_and_she_is_looking_at_you() -> void:
	var steps: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_throne_room_approach.json"))["steps"]
	var shown := -1
	var told := -1
	for i in steps.size():
		if str(steps[i].get("type", "")) == "show_figure" and str(steps[i].get("monster", "")) == WHO:
			shown = i
		if str(steps[i].get("text", "")).begins_with("She is already looking at you"):
			told = i
	assert_gt(told, -1, "CONTROL: the line is in the scene")
	assert_gt(shown, -1, "she is on screen")
	assert_lt(shown, told, "before the line that says so")


func test_her_dark_room_is_dimmed_less_and_the_next_painting_as_ever() -> void:
	assert_true(_d._try_load_backdrop_image(JSON.parse_string(FileAccess.get_file_as_string(SCENE))))
	assert_almost_eq(_d._background_dim.color.a, 0.25, 0.001)
	assert_true(_d._try_load_backdrop_image({"background": "harmonia_inn"}))
	assert_almost_eq(_d._background_dim.color.a, float(_d.STILL_DIM), 0.001)
