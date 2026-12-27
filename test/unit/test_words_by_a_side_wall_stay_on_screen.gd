extends GutTest

## Whispering Cave floor 4 (cowir-player, 2026-12-26): the key's sign stands one tile from the left wall. The camera stops at the wall,
## the words stayed centred on the post, and the start of every line was cut off.

const VIEW := Vector2i(1280, 720)

var _was_size: float = 1.0
var _was_mode7: bool = false


func before_each() -> void:
	_was_size = GameState.text_size_scale
	_was_mode7 = Mode7Overlay.is_active
	Mode7Overlay.is_active = false


func after_each() -> void:
	GameState.text_size_scale = _was_size
	Mode7Overlay.is_active = _was_mode7


## [left, right] of the drawn words on screen, not of the box around them.
func _words(l: Label) -> Vector2:
	var w := WorldToast.words_width(l.text, l.size.x, l.get_theme_font_size("font_size"))
	var xf := l.get_global_transform_with_canvas()
	var mid: float = (xf * Vector2(l.size.x * 0.5, 0.0)).x
	return Vector2(mid - w * xf.get_scale().x * 0.5, mid + w * xf.get_scale().x * 0.5)


## A map `wide` px across, seen through a 2x camera that stops at its edges, as in every cave.
func _view(wide: int, look_at: Vector2) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = VIEW
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	var cam := Camera2D.new()
	cam.zoom = Vector2(2, 2)
	cam.limit_left = 0
	cam.limit_right = wide
	cam.position = look_at
	vp.add_child(cam)
	cam.make_current()
	return vp


func test_the_rule() -> void:
	assert_eq(WorldToast.side_shift(640.0, 200.0, 2.0, 1280.0), 0.0, "words in the middle are not moved")
	assert_almost_eq(WorldToast.side_shift(96.0, 200.0, 2.0, 1280.0), (WorldToast.VIEW_MARGIN_PX + 200.0 - 96.0) / 2.0, 0.01, "by the left wall they move right, in world px")
	assert_almost_eq(WorldToast.side_shift(1184.0, 200.0, 2.0, 1280.0), -(WorldToast.VIEW_MARGIN_PX + 200.0 - 96.0) / 2.0, 0.01, "by the right wall, left")
	assert_eq(WorldToast.side_shift(-300.0, 200.0, 2.0, 1280.0), 0.0, "a prop out of view does not send its words into it")


func test_a_sign_by_either_wall_can_be_read() -> void:
	for text_size in [1.0, 2.0]:
		GameState.text_size_scale = text_size
		for x in [48.0, 752.0]:
			var vp := _view(800, Vector2(x, 300))
			var s := Signpost.new()
			s.sign_text = "A key. It opens a door. You are growing up so fast."
			s.position = Vector2(x, 300)
			vp.add_child(s)
			await get_tree().process_frame
			await get_tree().process_frame
			var post: float = s.get_global_transform_with_canvas().origin.x
			var wide: float = _words(s._label).y - _words(s._label).x
			assert_true(post - wide * 0.5 < 0.0 or post + wide * 0.5 > VIEW.x, "CONTROL: at x %d, %d%%, centred words would be cut" % [int(x), int(text_size * 100)])
			s._player_nearby = true
			await get_tree().process_frame
			await get_tree().process_frame
			var ends := _words(s._label)
			assert_gte(ends.x, 0.0, "x %d at %d%%: the words start on screen" % [int(x), int(text_size * 100)])
			assert_lte(ends.y, float(VIEW.x), "x %d at %d%%: and end on it" % [int(x), int(text_size * 100)])


## The rule must not touch a sign with room on both sides.
func test_a_sign_in_the_open_stays_over_its_post() -> void:
	var vp := _view(2400, Vector2(1200, 300))
	var s := Signpost.new()
	s.sign_text = "A key. It opens a door. You are growing up so fast."
	s.position = Vector2(1200, 300)
	vp.add_child(s)
	s._player_nearby = true
	for i in 3:
		await get_tree().process_frame
	assert_almost_eq(s._label.position.x + s._label.size.x * 0.5, 0.0, 0.01, "centred on the post")


func test_a_toast_by_either_wall_can_be_read() -> void:
	for x in [48.0, 752.0]:
		var vp := _view(800, Vector2(x, 300))
		var host := Node2D.new()
		host.position = Vector2(x, 300)
		vp.add_child(host)
		await get_tree().process_frame
		await get_tree().process_frame
		var l: Label = WorldToast.show(host, "Somebody has scratched a tally into the wall, and then another tally of the tallies.", 300.0, -52.0, Color.WHITE)
		assert_not_null(l, "CONTROL: the toast is built")
		if l == null:
			return
		var ends := _words(l)
		assert_gt(ends.y - ends.x, 200.0, "CONTROL: wide enough to reach the edge")
		assert_gte(ends.x, 0.0, "x %d: the words start on screen" % int(x))
		assert_lte(ends.y, float(VIEW.x), "x %d: and end on it" % int(x))


## Every sign on every floor of the first cave, with the reader standing at it.
func test_every_sign_in_the_whispering_cave_can_be_read() -> void:
	var judged := 0
	for floor_num in range(1, 8):
		var vp := SubViewport.new()
		vp.size = VIEW
		vp.world_2d = World2D.new()
		add_child_autofree(vp)
		var cave: Node = load("res://src/maps/dungeons/WhisperingCave.gd").new()
		cave.current_floor = floor_num
		cave.set_meta("restoring_floor", true)
		vp.add_child(cave)
		cave._transitioning = true  # a sign beside a stair must not take the reader to another floor
		for sign in cave.transitions.get_children():
			if not sign is Signpost or sign.is_queued_for_deletion():
				continue
			cave.player.teleport(sign.position)
			cave.camera.reset_smoothing()
			sign._player_nearby = true
			for i in 3:
				await get_tree().process_frame
			var ends := _words(sign._label)
			judged += 1
			assert_gte(ends.x, 0.0, "floor %d, '%s' starts on screen" % [floor_num, sign.sign_text])
			assert_lte(ends.y, float(VIEW.x), "floor %d, '%s' ends on it" % [floor_num, sign.sign_text])
			sign._player_nearby = false
		vp.queue_free()
	assert_gt(judged, 3, "CONTROL: the cave's signs were read, on every floor (%d)" % judged)
