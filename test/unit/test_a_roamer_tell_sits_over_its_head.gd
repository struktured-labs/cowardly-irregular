extends GutTest

## A roamer's mood tell sat at a fixed (-8,-34): "!" landed 5 px left of the monster's centre and its box ran 4 px into the sprite.

const RM := "res://src/exploration/RoamingMonster.gd"


func _make() -> Node:
	var host := Node2D.new()
	add_child_autofree(host)
	var m: Node = load(RM).new()
	host.add_child(m)
	return m


func _tell_rect_for(mood: int) -> Array:
	var m := _make()
	## No player in a test, so the monster's own tick would drop the mood back to calm.
	m.set_process(false)
	m.set_physics_process(false)
	m._mood = mood
	m._show_tell()
	await get_tree().process_frame
	var t: Label = m._tell
	return [t.text, t.visible, Rect2(t.position, t.size), float(load(RM).FRAME_H)]


func test_every_mood_tell_is_centred_over_the_monster_and_rests_on_its_head() -> void:
	var RMS = load(RM)
	for mood in [RMS.Mood.ALERTED, RMS.Mood.ANGRY, RMS.Mood.AFRAID]:
		var got: Array = await _tell_rect_for(mood)
		var r: Rect2 = got[2]
		var head: float = -float(got[3]) / 2.0
		assert_true(got[1], "CONTROL: mood %d shows a tell" % mood)
		assert_gt(r.size.x, 0.0, "CONTROL: the '%s' tell has laid out" % got[0])
		assert_almost_eq(r.get_center().x, 0.0, 1.0, "the '%s' tell is centred over the monster (center x %.1f)" % [got[0], r.get_center().x])
		assert_lte(r.end.y, head + 0.5, "the '%s' tell's box must not run into the sprite (bottom %.1f, head %.1f)" % [got[0], r.end.y, head])
		assert_gte(r.end.y, head - 2.0, "the '%s' tell rests on the head, not floating off it (bottom %.1f)" % [got[0], r.end.y])


func test_a_calm_roamer_shows_no_tell() -> void:
	var RMS = load(RM)
	var m := _make()
	m._mood = RMS.Mood.CALM
	m._show_tell()
	assert_false(m._tell.visible, "a monster with no mood shows nothing over its head")
