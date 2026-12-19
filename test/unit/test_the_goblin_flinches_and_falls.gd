extends GutTest

## The goblin neither flinched nor fell: Leo drew Idle and ATK only, so the manifest mapped
## hit -> the attack windup (frame 3) and dead -> a plain idle (frame 0). gpt-image could not draw
## the reaction poses (it laid the figure flat, 2026-07-28). Fixed 2026-12-19 with two AI gap-fill
## frames from RetroDiffusion's edit mode, kept in their OWN T1 file so Leo's goblin.png is untouched
## (struktured's ruling). Judged on the PIXELS the loader hands the battle, not on manifest numbers.

const ID := "goblin"
const LEO := "res://assets/sprites/monsters/goblin.png"
const REACTIONS := "res://assets/sprites/monsters/goblin_reactions.png"


func _frames() -> SpriteFrames:
	return HybridSpriteLoader.load_monster_sprite_frames(ID)


func _tex(frames: SpriteFrames, anim: String, i: int) -> AtlasTexture:
	return frames.get_frame_texture(anim, i) as AtlasTexture


func _img(frames: SpriteFrames, anim: String, i: int) -> Image:
	var tex := _tex(frames, anim, i)
	return tex.atlas.get_image().get_region(Rect2i(tex.region))


func _all(frames: SpriteFrames, anim: String) -> Array[Image]:
	var out: Array[Image] = []
	for i in frames.get_frame_count(anim):
		out.append(_img(frames, anim, i))
	return out


func _same(a: Image, b: Image) -> bool:
	return a.get_size() == b.get_size() and a.get_data() == b.get_data()


func test_control_the_instrument_tells_two_artist_frames_apart() -> void:
	var f := _frames()
	assert_not_null(f, "the goblin sheet must load")
	var idle := _all(f, "idle")
	var attack := _all(f, "attack")
	assert_gt(idle.size(), 0, "idle has frames")
	assert_gt(attack.size(), 0, "attack has frames")
	assert_true(_same(idle[0], _img(f, "idle", 0)), "CONTROL: a frame equals itself")
	assert_false(_same(idle[0], attack[0]), "CONTROL: the idle and the attack windup differ in pixels")


func test_the_reactions_come_from_their_own_file_and_leos_from_his() -> void:
	var f := _frames()
	for anim in ["idle", "attack"]:
		assert_eq(_tex(f, anim, 0).atlas.resource_path, LEO, "%s is cut from Leo's goblin.png" % anim)
	for anim in ["hit", "dead"]:
		assert_gt(f.get_frame_count(anim), 0, "the goblin has a %s animation" % anim)
		assert_eq(_tex(f, anim, 0).atlas.resource_path, REACTIONS, "%s is cut from the AI file, not from Leo's" % anim)


func test_the_hit_and_dead_frames_are_not_reused_idle_or_attack_frames() -> void:
	var f := _frames()
	for anim in ["hit", "dead"]:
		for r in _all(f, anim):
			for other_anim in ["idle", "attack"]:
				for other in _all(f, other_anim):
					assert_false(_same(r, other), "the goblin's %s reuses a %s frame, so he does not react" % [anim, other_anim])
	assert_false(_same(_img(f, "hit", 0), _img(f, "dead", 0)), "hit and dead are different poses")


func test_the_reactions_stand_on_leos_baseline() -> void:
	var f := _frames()
	var base := _img(f, "idle", 0).get_used_rect().end.y
	assert_gt(base, 0, "the idle frame has opaque pixels")
	for anim in ["hit", "dead"]:
		var img := _img(f, anim, 0)
		assert_false(img.get_used_rect().size == Vector2i.ZERO, "the %s frame is not empty" % anim)
		assert_eq(img.get_used_rect().end.y, base, "the %s frame's feet sit on the idle's baseline" % anim)
