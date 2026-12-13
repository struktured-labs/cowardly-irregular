extends GutTest

## The stair arrow in both cave families sat at a fixed (-8,-12) offset, so the 24 px glyph's box hung below its 32 px tile.

const TILE := 32.0


func _built_label(cave: Node2D, is_up: bool) -> Label:
	var marker: Node2D = cave.call("_create_stair_marker", Vector2.ZERO, is_up)
	add_child_autofree(marker)
	for c in marker.get_children():
		if c is Label:
			return c
	return null


func _arrow_rects(cave: Node2D) -> Array:
	var out: Array = []
	for is_up in [true, false]:
		var lbl := _built_label(cave, is_up)
		assert_not_null(lbl, "%s: a stair marker must carry its arrow label" % cave.get_script().resource_path)
		if lbl == null:
			continue
		await get_tree().process_frame
		out.append([lbl.text, Rect2(lbl.position, lbl.size)])
	return out


func _check_centered(cave: Node2D) -> void:
	var path: String = cave.get_script().resource_path
	var rects: Array = await _arrow_rects(cave)
	assert_eq(rects.size(), 2, "%s: both arrows must build" % path)
	for pair in rects:
		var r: Rect2 = pair[1]
		assert_gt(r.size.y, 0.0, "CONTROL %s %s: the label must have laid out" % [path, pair[0]])
		var c := r.get_center()
		assert_almost_eq(c.x, 0.0, 1.0, "%s %s: arrow box is centred on its tile across (center %s)" % [path, pair[0], c])
		assert_almost_eq(c.y, 0.0, 1.0, "%s %s: arrow box is centred on its tile down (center %s)" % [path, pair[0], c])
		assert_lte(r.end.y, TILE / 2.0 + 2.0, "%s %s: arrow box must not hang below its tile (%s)" % [path, pair[0], r])


func test_a_dragon_cave_stair_arrow_is_centred_on_its_tile() -> void:
	var cave: Node2D = autofree(DragonCave.new())
	await _check_centered(cave)


func test_a_whispering_cave_stair_arrow_is_centred_on_its_tile() -> void:
	var cave: Node2D = autofree(WhisperingCaveScene.new())
	await _check_centered(cave)


func test_the_arrow_still_points_the_right_way() -> void:
	var cave: Node2D = autofree(DragonCave.new())
	assert_eq(_built_label(cave, true).text, "▲", "an up-stair shows the up arrow")
	assert_eq(_built_label(cave, false).text, "▼", "a down-stair shows the down arrow")
