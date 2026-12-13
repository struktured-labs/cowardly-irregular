extends GutTest

## struktured 2026-11-29 on the knight's field sprite: "proportions and lack of body movement when
## walking are the main issues" (it looked thin, and only the legs moved). The sheet was re-rigged
## from its own pixels by tools/rework_knight_field_walk.py. This pins the three things he asked
## for, measured off the shipped PNG: a complete 4x4 walk set, a sturdier figure with its feet on
## the same row, and motion ABOVE the hips on the contact frames.

const SHEET := "res://assets/sprites/jobs/fighter/overworld.png"
const BEFORE := "res://assets/sprites/jobs/fighter/overworld.pre_rework.png"
const FS := 48


func _img(path: String) -> Image:
	assert_true(FileAccess.file_exists(path), "%s on disk" % path)
	var tex := load(path) as Texture2D
	assert_not_null(tex, "%s loads" % path)
	return tex.get_image() if tex else null


func _bbox(img: Image, row: int, col: int) -> Rect2i:
	var r := Rect2i()
	var any := false
	for y in FS:
		for x in FS:
			if img.get_pixel(col * FS + x, row * FS + y).a > 0.05:
				var p := Rect2i(x, y, 1, 1)
				r = p if not any else r.merge(p)
				any = true
	return r if any else Rect2i(-1, -1, 0, 0)


func _diff_above(img: Image, row: int, col: int, y_end: int) -> int:
	var n := 0
	for y in y_end:
		for x in FS:
			var a := img.get_pixel(x, row * FS + y)
			var b := img.get_pixel(col * FS + x, row * FS + y)
			if absf(a.a - b.a) > 0.02 or (a.a > 0.05 and (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) > 0.02):
				n += 1
	return n


func test_the_walk_set_is_complete() -> void:
	var img := _img(SHEET)
	var old := _img(BEFORE)
	if img == null or old == null:
		return
	assert_eq(HybridSpriteLoader.overworld_frame_size("fighter"), Vector2i(FS, FS), "declared 48px cell")
	assert_eq(img.get_size(), Vector2i(FS * 4, FS * 4), "4 frames x 4 facings")
	for row in 4:
		for col in 4:
			var bb := _bbox(img, row, col)
			assert_true(bb.position.x >= 0, "row %d frame %d is not empty" % [row, col])
			# Feet stay where the old sheet put them; a contact frame may carry the sword tip 1px lower
			# with the body drop, never higher (a raised bottom would float him off the tile).
			var feet := _bbox(old, row, col).end.y
			assert_between(bb.end.y, feet, feet + 1,
				"row %d frame %d: bottom at %d, the old sheet's feet were at %d" % [row, col, bb.end.y, feet])


func test_he_is_sturdier_than_before() -> void:
	var img := _img(SHEET)
	var old := _img(BEFORE)
	if img == null or old == null:
		return
	for row in 4:
		var now := _bbox(img, row, 0)
		var was := _bbox(old, row, 0)
		var ratio_now := float(now.size.x) / float(now.size.y)
		var ratio_was := float(was.size.x) / float(was.size.y)
		assert_gt(ratio_now, ratio_was * 1.12,
			"row %d idle: width/height %.2f should be well above the thin %.2f it replaced" % [row, ratio_now, ratio_was])


func test_the_body_moves_not_just_the_legs() -> void:
	var img := _img(SHEET)
	if img == null:
		return
	for row in 4:
		var bb := _bbox(img, row, 0)
		var hips := bb.position.y + int(bb.size.y * 0.65)
		for col in [1, 3]:
			assert_gt(_diff_above(img, row, col, hips), 40,
				"row %d contact frame %d: the upper body must move (bob/swing/lean), not sit frozen over the legs" % [row, col])
