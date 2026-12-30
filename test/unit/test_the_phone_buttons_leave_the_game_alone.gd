extends GutTest

## The phone's buttons lay ON the game: over HP, turn order, the log and the hint bar, 46 px wide sideways and 26 upright.
## They stand in the bars now, or below the picture, 50 dp and more, and only those that do something are there.

const VG := preload("res://src/ui/VirtualGamepad.gd")
const PHONES := {"compact landscape": Vector2(568, 320), "compact portrait": Vector2(320, 568),
	"minimum portrait room": Vector2(320, 480), "short tablet": Vector2(800, 600),
	"square": Vector2(480, 480), "sideways": Vector2(844, 390), "long, sideways": Vector2(915, 412), "upright": Vector2(390, 844), "tablet": Vector2(1024, 768),
	"tablet upright": Vector2(768, 1024), "old 16:9 phone": Vector2(667, 375)}


func _picture(window: Vector2) -> Rect2:
	var k := minf(window.x / 1280.0, window.y / 720.0)
	var size := Vector2(1280, 720) * k
	return Rect2((window - size) * 0.5, size)


func after_each() -> void:
	VG.picture_uv = Vector4(0, 0, 1, 1)
	for a in InputMap.get_actions():
		Input.action_release(a)
	Input.flush_buffered_events()


func test_no_button_leaves_the_screen_or_touches_another() -> void:
	for name in PHONES:
		for thumb in [1.0, 3.0]:
			var window: Vector2 = PHONES[name] * thumb
			var picture := _picture(window)
			picture.position += TouchLayout.picture_shift(window, picture, thumb)
			for context in TouchLayout.CONTEXTS:
				var plan := TouchLayout.plan(window, picture, context, thumb)
				var buttons: Array = plan["buttons"]
				if name in ["minimum portrait room", "compact portrait", "tablet", "short tablet", "square"]:
					for b in buttons:
						assert_gte(b.at.y - b.radius, picture.end.y, "%s %s: %s below the picture" % [name, context, b.name])
					if plan.stick != null:
						assert_gte(plan.stick.y - TouchLayout.STICK_RADIUS * thumb, picture.end.y)
						assert_lte(plan.stick.y + TouchLayout.STICK_RADIUS * thumb, window.y)
				assert_gt(buttons.size(), 1, "CONTROL: %s, %s has buttons" % [name, context])
				if context == "menu":
					var names := buttons.map(func(b): return b["name"])
					names.sort()
					assert_eq(names, ["back", "l", "ok", "r", "select", "start", "x", "y"])
				var bad: Array = []
				for i in buttons.size():
					var a: Dictionary = buttons[i]
					if not Rect2(Vector2.ZERO, window).encloses(Rect2(a["at"] - Vector2.ONE * a["radius"], Vector2.ONE * a["radius"] * 2.0)):
						bad.append("%s is cut off" % a["name"])
					if a["radius"] < 25.0 * thumb:
						bad.append("%s is too small for a thumb" % a["name"])
					for j in i:
						if a["at"].distance_to(buttons[j]["at"]) < a["radius"] + buttons[j]["radius"]:
							bad.append("%s touches %s" % [a["name"], buttons[j]["name"]])
					if plan["stick"] != null and a["at"].distance_to(plan["stick"]) < a["radius"] + TouchLayout.STICK_RADIUS * thumb:
						bad.append("%s touches the stick" % a["name"])
				assert_eq(bad, [], "%s x%d, %s" % [name, thumb, context])


func test_in_battle_nothing_lies_on_the_picture_of_a_phone() -> void:
	for name in ["sideways", "long, sideways", "upright"]:
		var picture := _picture(PHONES[name])
		for b in TouchLayout.plan(PHONES[name], picture, "battle", 1.0)["buttons"]:
			var over := picture.intersection(Rect2(b["at"] - Vector2.ONE * b["radius"], Vector2.ONE * b["radius"] * 2.0))
			assert_lt(over.get_area(), 1.0, "%s: %s covers the game" % [name, b["name"]])


func test_every_action_of_the_hint_bar_has_a_button() -> void:
	var words: Array = TouchLayout.plan(PHONES["upright"], _picture(PHONES["upright"]), "battle", 1.0)["buttons"].map(func(b): return b["word"])
	for word in ["Defer", "Advance", "Speed", "Repeat", "Auto", "Rules", "Log", "OK", "Back"]:
		assert_has(words, word)


func test_the_stick_walks_runs_and_lets_go() -> void:
	var sv := SubViewport.new()
	sv.size = Vector2i(844, 390)
	add_child_autofree(sv)
	var pad = VG.new()
	sv.add_child(pad)
	pad._build()
	pad._context = "field"
	var reach: float = TouchLayout.STICK_RADIUS * pad._scale
	var from: Vector2 = pad._stick_zone.get_center()
	assert_eq(pad._get_button_at(from), "", "CONTROL: open ground under the left thumb")
	_touch(pad, from, true)
	_drag(pad, from + Vector2(reach * 0.6, 0))
	assert_gt(Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down", 0.2).x, 0.2, "pushed right, it walks right")
	assert_false(Input.is_action_pressed("dash"), "part of the way is walking")
	_drag(pad, from + Vector2(reach * 1.3, 0))
	assert_true(Input.is_action_pressed("dash"), "all the way is running")
	_touch(pad, from + Vector2(reach * 1.3, 0), false)
	assert_eq(Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down", 0.2), Vector2.ZERO, "the lifted thumb stops it")
	assert_false(Input.is_action_pressed("dash"))
	pad._hide_pad()


func test_off_the_field_the_stick_is_a_dpad() -> void:
	assert_eq(VG.step_for(Vector2(0.1, 0.2)), "", "a small nudge is nothing")
	assert_eq(VG.step_for(Vector2(0.2, 0.9)), "ui_down")
	assert_eq(VG.step_for(Vector2(-0.9, 0.3)), "ui_left")


func test_a_screenshot_is_the_picture_without_the_bars() -> void:
	var shot := Image.create(844, 390, false, Image.FORMAT_RGB8)
	assert_eq(VG.crop_to_picture(shot).get_size(), Vector2i(844, 390), "CONTROL: whole while the bars are nobody's")
	VG.picture_uv = Vector4(76.0 / 844.0, 0, 693.0 / 844.0, 1)
	assert_eq(VG.crop_to_picture(shot).get_size(), Vector2i(693, 390))


## Whoever reads the whole screen gets the bars too while they are in use. (file: why the bars may stay)
const READS_THE_BARS_ON_PURPOSE := {
	"res://src/GameLoop.gd": 2,  # the deploy smoke's own picture, and F8's bug report, which should show the buttons
}


func test_every_reader_of_the_screen_leaves_the_bars_out() -> void:
	var read := RegEx.create_from_string("(crop_to_picture\\()?(?:\\w+|get_viewport\\(\\))\\.get_texture\\(\\)\\.get_image\\(\\)")
	var cropped := 0
	var raw := {}
	for path in _scripts("res://src"):
		for m in read.search_all(FileAccess.get_file_as_string(path)):
			if m.get_string(1) != "":
				cropped += 1
			else:
				raw[path] = int(raw.get(path, 0)) + 1
	assert_gt(cropped, 0, "CONTROL: the cutscene backdrop is found")
	assert_string_contains(FileAccess.get_file_as_string("res://src/transitions/BattleTransition.gd"), "VirtualGamepadClass.picture_uv", "the battle transition copies the screen on the GPU, and crops the bars there")
	assert_eq(raw, READS_THE_BARS_ON_PURPOSE, "a new one needs VirtualGamepadClass.crop_to_picture, or a line above saying why not")


func _scripts(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir + "/" + d))
	return out


func _touch(pad, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.position = at
	e.pressed = down
	pad._input(e)
	Input.flush_buffered_events()


func _drag(pad, at: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.position = at
	pad._input(e)
	Input.flush_buffered_events()
