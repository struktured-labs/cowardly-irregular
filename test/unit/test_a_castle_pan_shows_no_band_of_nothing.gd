extends GutTest

## Castle Harmonia F4, after the Warden: world1_mordaine_speaks played there (the bot crossed F2/F3
## without it) and its camera_focus [512, 240] slid the floor left, leaving a ~370 px band of
## nothing down the right of the screen (cowir-player, .942, screenshots/warden_won.png).
## A floor is 20 tiles x 32 px = 640 px wide, exactly the 1280 px screen at the dungeon zoom of 2,
## and a pan moves the view by camera.offset, which the camera limits do not hold back.

const DIRECTOR := preload("res://src/cutscene/CutsceneDirector.gd")
const FLOOR := Rect2(0, 0, 640, 512)

var _vp: SubViewport
var _cam: Camera2D
var _director: Node


func before_each() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 720)
	_vp.world_2d = World2D.new()
	add_child(_vp)
	_cam = Camera2D.new()
	_cam.zoom = Vector2(2.0, 2.0)
	_cam.limit_left = 0
	_cam.limit_top = 0
	_cam.limit_right = int(FLOOR.size.x)
	_cam.limit_bottom = int(FLOOR.size.y)
	_vp.add_child(_cam)
	_cam.position = Vector2(320, 332)  # the follow camera, held at the floor's right/bottom edges
	_cam.make_current()
	_director = DIRECTOR.new()
	_vp.add_child(_director)


func after_each() -> void:
	if is_instance_valid(_vp):
		_vp.free()


func _view_rect() -> Rect2:
	var size: Vector2 = Vector2(_vp.size) / _cam.zoom
	return Rect2(_cam.get_screen_center_position() - size * 0.5, size)


func _settle() -> void:
	for i in range(90):
		await get_tree().process_frame


func test_mordaine_speaks_pan_keeps_the_castle_floor_on_screen() -> void:
	await get_tree().process_frame
	await _director._step_camera_focus({"type": "camera_focus", "target": [512, 240], "duration": 0.05})
	await _settle()
	var v := _view_rect()
	assert_gte(v.position.x, FLOOR.position.x - 0.5, "the pan must not show nothing left of the floor: %s" % v)
	assert_lte(v.end.x, FLOOR.end.x + 0.5, "the pan must not show nothing right of the floor (the gray band): %s" % v)
	assert_gte(v.position.y, FLOOR.position.y - 0.5, "the pan must not show nothing above the floor: %s" % v)
	assert_lte(v.end.y, FLOOR.end.y + 0.5, "the pan must not show nothing below the floor: %s" % v)


func test_a_pan_inside_a_larger_map_still_reaches_its_mark() -> void:
	# Control: a map wider and taller than the view keeps a pan that stays inside its limits.
	_cam.limit_right = 2048
	_cam.limit_bottom = 2048
	_cam.position = Vector2(1000, 1000)
	await get_tree().process_frame
	await _director._step_camera_focus({"type": "camera_focus", "target": [1100, 900], "duration": 0.05})
	await _settle()
	var c := _cam.get_screen_center_position()
	assert_almost_eq(c.x, 1100.0, 1.0, "an in-bounds pan still centres its mark (x): %s" % c)
	assert_almost_eq(c.y, 900.0, 1.0, "an in-bounds pan still centres its mark (y): %s" % c)


func test_every_castle_camera_focus_mark_keeps_the_floor_on_screen() -> void:
	await get_tree().process_frame
	for id in ["world1_mordaine_watch_castle", "world1_mordaine_speaks", "world1_mordaine_procedure", "world1_mordaine_intro"]:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id))
		for step in data.get("steps", []):
			if step.get("type") != "camera_focus" or not (step.get("target") is Array):
				continue
			_cam.offset = Vector2.ZERO
			await _director._step_camera_focus({"type": "camera_focus", "target": step["target"], "duration": 0.01})
			await _settle()
			var v := _view_rect()
			assert_true(v.position.x >= -0.5 and v.end.x <= FLOOR.size.x + 0.5 and v.position.y >= -0.5 and v.end.y <= FLOOR.size.y + 0.5,
				"%s camera_focus %s keeps the floor filling the screen: %s" % [id, step["target"], v])
			_director._stage_cam_base_offset = Vector2.INF


## Harmonia's castle reveal looks above the map's top row at a skyline drawn there on purpose; the clamp must not pull it back down.
func test_a_vista_marked_past_the_edge_still_reaches_above_the_map() -> void:
	_cam.limit_right = 2048
	_cam.limit_bottom = 2048
	_cam.position = Vector2(1000, 600)
	await get_tree().process_frame
	await _director._step_camera_focus({"type": "camera_focus", "target": [736, -60], "duration": 0.05})
	await _settle()
	assert_gt(_cam.get_screen_center_position().y, 100.0, "CONTROL: an unmarked pan above the map is held on the map")
	_director._stage_cam_base_offset = Vector2.INF
	_cam.offset = Vector2.ZERO
	await get_tree().process_frame
	await _director._step_camera_focus({"type": "camera_focus", "target": [736, -60], "duration": 0.05, "past_the_edge": true})
	await _settle()
	assert_almost_eq(_cam.get_screen_center_position().y, -60.0, 1.0, "a vista marked past_the_edge reaches its mark above the map")


func test_the_castle_reveal_is_the_vista_marked_past_the_edge() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_harmonia_after_cave.json"))
	var marked := 0
	for step in data.get("steps", []):
		if step.get("type") == "camera_focus" and step.get("target") is Array and float(step["target"][1]) < 0.0:
			assert_true(bool(step.get("past_the_edge", false)), "the look up at the castle must say it frames past the edge: %s" % [step])
			marked += 1
	assert_eq(marked, 1, "CONTROL: the castle reveal still has its one pan above the map")
