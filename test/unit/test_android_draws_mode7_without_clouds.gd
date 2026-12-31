extends GutTest

## The Android TV build ran walk animation slow while music kept time, so the frame rate was low.
## Mode 7's sky runs three octaves of value noise on every sky pixel wherever a preset has clouds;
## on Android the overlay now draws no clouds, and keeps the Mode 7 ground itself (cowir-main 37332).


func _cloudy_presets() -> Array:
	var out: Array = []
	for world_id in Mode7Overlay.WORLD_PRESETS:
		if float((Mode7Overlay.WORLD_PRESETS[world_id] as Dictionary).get("cloud_density", 0.0)) > 0.0:
			out.append(world_id)
	return out


func _built_overlay(world_id: String, low_end: bool) -> Mode7Overlay:
	var scene := Node2D.new()
	add_child_autofree(scene)
	var player := Node2D.new()
	scene.add_child(player)
	var field := Mode7Overlay.new()
	add_child_autofree(field)
	field.low_end_device = low_end
	field.apply_preset(world_id)
	field.setup(scene, player)
	return field


func test_an_android_field_draws_no_clouds_and_keeps_mode7() -> void:
	var worlds := _cloudy_presets()
	assert_gt(worlds.size(), 2, "CONTROL: several world presets ask for clouds, or this arm has nothing to switch off")
	for world_id in worlds:
		var field := _built_overlay(world_id, true)
		assert_not_null(field._shader_mat, "%s: Mode 7 must still be built on Android" % world_id)
		if field._shader_mat == null:
			continue
		assert_eq(float(field._shader_mat.get_shader_parameter("cloud_density")), 0.0,
			"%s on Android still runs the cloud noise" % world_id)
		field.cleanup()


func test_a_desktop_field_keeps_its_presets_clouds() -> void:
	assert_false(OS.has_feature("android"),
		"CONTROL: the suite runs on desktop, so the default device is not low-end")
	var probe := Mode7Overlay.new()
	assert_false(probe.low_end_device, "a desktop build defaults to full clouds")
	probe.free()
	for world_id in _cloudy_presets():
		var field := _built_overlay(world_id, false)
		var want := float((Mode7Overlay.WORLD_PRESETS[world_id] as Dictionary)["cloud_density"])
		assert_almost_eq(float(field._shader_mat.get_shader_parameter("cloud_density")), want, 0.0001,
			"%s on desktop lost the preset's clouds" % world_id)
		field.cleanup()


func test_the_sky_matches_the_phone_before_the_player_has_a_texture() -> void:
	var saved := VirtualGamepadClass.picture_uv
	var sideways := Vector4(0.09, 0.0, 0.82, 1.0)
	var upright := Vector4(0.0, 0.06, 1.0, 0.26)
	VirtualGamepadClass.picture_uv = sideways
	var field := _built_overlay("steampunk", true)
	var initial: Variant = field._shader_mat.get_shader_parameter("picture")
	var tint: Variant = field._shader_mat.get_shader_parameter("time_tint")
	VirtualGamepadClass.picture_uv = upright
	field.process_frame()
	VirtualGamepadClass.picture_uv = saved
	assert_eq(initial, sideways)
	assert_eq(tint, Mode7Overlay.WORLD_PRESETS.steampunk.fixed_tint)
	assert_eq(field._shader_mat.get_shader_parameter("picture"), upright)
	field.cleanup()
