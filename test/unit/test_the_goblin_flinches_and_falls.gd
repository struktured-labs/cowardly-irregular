extends GutTest

## The goblin neither flinched nor fell: Leo drew Idle and ATK only, so the manifest mapped
## hit -> the attack windup (frame 3) and dead -> a plain idle (frame 0). gpt-image could not draw
## the reaction poses (it laid the figure flat, 2026-07-28). Fixed 2026-12-19 with two gap-fill
## frames (9 hit, 10 dead) from RetroDiffusion's edit mode on Leo's idle frame; see the manifest source.
## Judged on the PIXELS the loader hands the battle, not on the manifest numbers.

const ID := "goblin"


func _frames() -> SpriteFrames:
	return HybridSpriteLoader.load_monster_sprite_frames(ID)


func _img(frames: SpriteFrames, anim: String, i: int) -> Image:
	var tex := frames.get_frame_texture(anim, i) as AtlasTexture
	return tex.atlas.get_image().get_region(Rect2i(tex.region))


func _all(frames: SpriteFrames, anim: String) -> Array[Image]:
	var out: Array[Image] = []
	for i in frames.get_frame_count(anim):
		out.append(_img(frames, anim, i))
	return out


func _same(a: Image, b: Image) -> bool:
	return a.get_size() == b.get_size() and a.get_data() == b.get_data()


func _bottom_row(img: Image) -> int:
	return img.get_used_rect().end.y


func test_control_the_instrument_tells_two_artist_frames_apart() -> void:
	var f := _frames()
	assert_not_null(f, "the goblin sheet must load")
	var idle := _all(f, "idle")
	var attack := _all(f, "attack")
	assert_gt(idle.size(), 0, "idle has frames")
	assert_gt(attack.size(), 0, "attack has frames")
	assert_true(_same(idle[0], _img(f, "idle", 0)), "CONTROL: a frame equals itself")
	assert_false(_same(idle[0], attack[0]), "CONTROL: the idle and the attack windup differ in pixels")


func test_the_hit_frame_is_not_a_reused_idle_or_attack_frame() -> void:
	var f := _frames()
	var hit := _all(f, "hit")
	assert_gt(hit.size(), 0, "the goblin has a hit animation")
	for h in hit:
		for anim in ["idle", "attack"]:
			for other in _all(f, anim):
				assert_false(_same(h, other), "the goblin's hit frame reuses a %s frame, so he does not flinch" % anim)


func test_the_dead_frame_is_not_a_reused_idle_or_attack_frame() -> void:
	var f := _frames()
	var dead := _all(f, "dead")
	assert_gt(dead.size(), 0, "the goblin has a dead animation")
	for d in dead:
		for anim in ["idle", "attack", "hit"]:
			for other in _all(f, anim):
				assert_false(_same(d, other), "the goblin's dead frame reuses a %s frame, so he does not fall" % anim)


func test_the_reactions_stand_on_leos_baseline() -> void:
	var f := _frames()
	var base := _bottom_row(_img(f, "idle", 0))
	assert_gt(base, 0, "the idle frame has opaque pixels")
	for anim in ["hit", "dead"]:
		var img := _img(f, anim, 0)
		assert_false(img.get_used_rect().size == Vector2i.ZERO, "the %s frame is not empty" % anim)
		assert_eq(_bottom_row(img), base, "the %s frame's feet sit on the idle's baseline" % anim)
