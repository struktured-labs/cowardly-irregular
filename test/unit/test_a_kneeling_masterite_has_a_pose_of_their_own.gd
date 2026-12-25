extends GutTest

## The "kneel" step only sank the standing figure, so the Curator read as a small fire and the Warden as half a man (2026-12-24, first photographs). A drawn pose is used where there is one.


func _pose() -> Texture2D:
	return ImageTexture.create_from_image(Image.create(72, 72, false, Image.FORMAT_RGBA8))


func _warden(mirrored_when: int) -> CutsceneActor:
	var a := CutsceneActor.build("warden", {"kind": "monster", "monster": "masterite_warden_medieval", "facing": "down"})
	a._kneel_pose = _pose()
	a._kneel_mirrored_when = mirrored_when
	add_child_autofree(a)
	return a


func test_down_shows_the_pose_and_up_gives_the_figure_back() -> void:
	var a := _warden(CutsceneActor.Dir.LEFT)
	var was := [a._sprite.texture, a._sprite.scale, a._sprite.flip_h]
	a.set_kneel(1.0)
	assert_eq(a._sprite.texture, a._kneel_pose)
	assert_eq(a._sprite.scale, Vector2.ONE, "the pose is drawn at map size")
	assert_false(a._sprite.region_enabled, "and shown whole")
	a.set_kneel(0.0)
	assert_eq([a._sprite.texture, a._sprite.scale, a._sprite.flip_h], was)


func test_the_pose_looks_the_way_the_figure_did() -> void:
	for mirrored_when in [CutsceneActor.Dir.LEFT, CutsceneActor.Dir.RIGHT]:
		var a := _warden(mirrored_when)
		a.set_kneel(1.0)
		for facing in ["left", "right", "down", "up"]:
			a.set_facing_name(facing)
			assert_eq(a._sprite.texture, a._kneel_pose, "turning does not stand them up")
			assert_eq(a._sprite.flip_h, a._facing == mirrored_when, facing)


func test_every_pose_on_disk_fits_a_masterite_and_the_map() -> void:
	for file in DirAccess.get_files_at("res://assets/sprites/monsters/overworld/kneel"):
		if not file.ends_with(".png"):
			continue
		var tex: Texture2D = load("res://assets/sprites/monsters/overworld/kneel/" + file)
		assert_true(ResourceLoader.exists(CutsceneActor.MONSTER_SHEET % file.get_basename()), "%s has a standing figure" % file)
		assert_between(tex.get_height(), 56, 88, "%s is drawn at map size" % file)
	var plain := CutsceneActor.build("x", {"kind": "monster", "monster": "slime"})
	assert_null(plain._kneel_pose, "CONTROL: whoever has no pose sinks as before")
	plain.free()
