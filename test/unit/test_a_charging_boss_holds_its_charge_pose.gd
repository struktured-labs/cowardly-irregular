extends GutTest

## cowir-sprites 29805: Pyrroth's sheet has charge frames (rearing, glowing maw) and nothing showed them on the glow turn.
## A charging boss wears its sheet's "charge" wherever idle would show, and the Inferno Rage face swaps him to the burning body.

const SCENE := "res://src/battle/BattleScene.gd"


func _animator(with_charge: bool) -> BattleAnimator:
	var frames := SpriteFrames.new()
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(img)
	for a in (["idle", "attack", "charge"] if with_charge else ["idle", "attack"]):
		if not frames.has_animation(a):
			frames.add_animation(a)
		frames.add_frame(a, tex)
		frames.set_animation_loop(a, a == "idle")
	var sprite := AnimatedSprite2D.new()
	sprite.sprite_frames = frames
	add_child_autofree(sprite)
	var anim := BattleAnimator.new()
	add_child_autofree(anim)
	anim.setup(sprite)
	anim.play_animation(BattleAnimator.AnimState.IDLE, true)
	return anim


func test_floor_the_symbols_exist() -> void:
	var anim := _animator(true)
	assert_true(anim.has_method("hold_pose"), "BattleAnimator.hold_pose exists")
	assert_true("held_pose" in anim, "BattleAnimator.held_pose exists")
	assert_eq(str(load(SCENE).get_script_constant_map().get("CHARGE_POSE", "")), "charge", "BattleScene.CHARGE_POSE names the sheet animation")


func test_a_held_pose_replaces_idle_and_is_dropped_again() -> void:
	var anim := _animator(true)
	assert_eq(str(anim.sprite.animation), "idle", "CONTROL: it starts on idle")
	anim.hold_pose("charge")
	assert_eq(str(anim.sprite.animation), "charge", "the charge pose is worn at once")
	anim.play_animation(BattleAnimator.AnimState.IDLE, true)
	assert_eq(str(anim.sprite.animation), "charge", "and a return to idle (after a hit) comes back to it")
	anim.hold_pose("")
	assert_eq(str(anim.sprite.animation), "idle", "the charge ending puts idle back")


func test_a_sheet_without_the_pose_keeps_its_idle() -> void:
	var anim := _animator(false)
	anim.hold_pose("charge")
	assert_eq(str(anim.sprite.animation), "idle", "no charge frames: nothing changes")


func test_dropping_the_pose_does_not_cut_the_release() -> void:
	var anim := _animator(true)
	anim.hold_pose("charge")
	anim.play_named_animation("attack")
	assert_eq(str(anim.sprite.animation), "attack", "CONTROL: the release is playing")
	anim.hold_pose("")
	assert_eq(str(anim.sprite.animation), "attack", "the charge flag clearing mid-release leaves the release on screen")


func test_the_scene_holds_the_pose_from_the_charge_signal() -> void:
	var src := FileAccess.get_file_as_string(SCENE)
	var i: int = src.find("func _on_boss_charge_changed")
	assert_gt(i, -1, "the charge handler exists")
	var body: String = src.substr(i, 420)
	assert_true(body.contains("hold_pose(CHARGE_POSE if charging else \"\")"), "it wears the pose while charging and drops it after")


func test_pyrroths_sheet_and_face_carry_the_art() -> void:
	var sm: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))["monster_sheets"]
	assert_true((sm["fire_dragon"]["animations"] as Dictionary).has("charge"), "Pyrroth's sheet has charge frames")
	var mons: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	var faces: Array = mons["fire_dragon"].get("phase_faces", [])
	assert_eq(faces.size(), 1, "FLOOR: one face")
	var sheet_id := str((faces[0] as Dictionary).get("sheet_id", ""))
	assert_ne(sheet_id, "", "the Inferno Rage face names a body")
	assert_true(sm.has(sheet_id), "and that body is a manifest key: %s" % sheet_id)
	assert_true(ResourceLoader.exists(str((sm[sheet_id] as Dictionary).get("path", ""))), "whose sheet exists")
	assert_ne(JSON.stringify((sm[sheet_id] as Dictionary)["animations"]["idle"]), JSON.stringify(sm["fire_dragon"]["animations"]["idle"]), "its idle is the burning one, not the calm one")
