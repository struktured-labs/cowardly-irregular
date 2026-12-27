extends GutTest

## "The Fighter stepped through first" was said over a painting that stayed where it was, and the words after the crossing still had Harmonia behind them (2026-12-24).

var _d: Node


func before_each() -> void:
	_d = load("res://src/cutscene/CutsceneDirector.gd").new()
	add_child_autofree(_d)
	_d._try_load_backdrop_image({"background": "harmonia_square_portal"})
	_d._background_texture.size = Vector2(1280, 720)


func _covers_the_screen() -> bool:
	var t: TextureRect = _d._background_texture
	var a: Vector2 = t.position + t.pivot_offset * (1.0 - t.scale.x)
	var b: Vector2 = a + t.size * t.scale.x
	return a.x <= 0.5 and a.y <= 0.5 and b.x >= t.size.x - 0.5 and b.y >= t.size.y - 0.5


func test_the_scene_goes_through_it_and_leaves_harmonia() -> void:
	var order: Array = []
	for step in JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_transition.json"))["steps"]:
		var kind := str(step.get("type", ""))
		if str(step).contains("stepped through first"):
			order.append("told")
		elif kind in ["zoom_background", "set_background"]:
			order.append(kind)
		elif str(step).contains("medieval world"):
			order.append("across")
	assert_eq(order, ["told", "zoom_background", "set_background", "across"])


func test_no_edge_of_the_painting_shows_on_the_way_in() -> void:
	var zoom: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_transition.json"))["steps"].filter(func(s): return s["type"] == "zoom_background")[0]
	var share := Vector2(zoom["to"][0], zoom["to"][1])
	_d._background_texture.pivot_offset = _d._background_texture.size * share
	for i in 21:
		_d._zoom_painting(i / 20.0, share, float(zoom["scale"]))
		assert_true(_covers_the_screen(), "at %d%%" % (i * 5))
	var t: TextureRect = _d._background_texture
	assert_almost_eq((t.position + t.pivot_offset).x, 640.0, 1.0, "and the portal is in the middle at the end")


func test_a_skip_is_there_at_once_and_the_next_painting_is_as_ever() -> void:
	_d._skipping = true
	_d._step_zoom_background({"to": [0.672, 0.275], "scale": 5.0, "duration": 60.0})
	assert_eq(_d._background_texture.scale, Vector2.ONE * 5.0)
	_d._step_set_background({"still": "harmonia_inn"})
	assert_eq([_d._background_texture.scale, _d._background_texture.position], [Vector2.ONE, Vector2.ZERO])
	_d._step_zoom_background({"to": [0.5, 0.5], "duration": 60.0})
	_d._clear_background()
	assert_eq(_d._background_texture.scale, Vector2.ONE, "nor does the next scene inherit it")
	_d._skipping = false


func test_a_held_button_hurries_it_and_it_still_arrives() -> void:
	Input.action_press("ui_accept")
	await _d._step_zoom_background({"to": [0.672, 0.275], "scale": 5.0, "duration": 0.6})
	Input.action_release("ui_accept")
	assert_eq(_d._background_texture.scale, Vector2.ONE * 5.0, "all the way in, no half zoom")
	_d._step_set_background({"top": "#0a1526", "bottom": "#2c5a86"})
	assert_eq([_d._background_texture.scale, _d._background_texture.position], [Vector2.ONE, Vector2.ZERO], "the blue between the worlds fills the screen")


func test_the_painting_stays_sharp() -> void:
	assert_eq(int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")), 0, "nearest, project-wide")
	assert_eq(_d._background_texture.texture_filter, CanvasItem.TEXTURE_FILTER_PARENT_NODE, "and the painting does not opt out")


## The scene plays after the map has become World 2's, so the Bard was "Band Kid" with Harmonia still behind her (seen in the first real picture, 2026-12-25).
func test_they_are_still_themselves_until_they_are_across() -> void:
	var was: int = GameState.current_world
	GameState.current_world = 2
	var scene: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_transition.json"))
	_d._people_of_world = int(scene.get("people_of_world", -1))
	var box: Node = _d._get_or_create_dialogue()
	assert_eq(box.speaker_label("Bard"), "Bard")
	var before: Texture2D = box.portrait_art("bard")
	box.people_of_world = -1
	assert_eq(box.speaker_label("Bard"), "Band Kid", "CONTROL: World 2 has its own name for her")
	var after: Texture2D = box.portrait_art("bard")
	GameState.current_world = was
	assert_not_null(before)
	assert_ne(before, after, "and her own face with it")
