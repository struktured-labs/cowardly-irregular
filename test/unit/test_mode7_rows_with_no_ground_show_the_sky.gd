extends GutTest

## With horizon 0 the sky branch covered row 0 only: no preset's clouds ever drew, and the ~40% above the ground seam was a flat fog slab.

const SHADER := "res://src/shaders/mode7.gdshader"
const OVERLAY := "res://src/exploration/Mode7Overlay.gd"


func _fragment_body() -> String:
	var src := FileAccess.get_file_as_string(SHADER)
	var at := src.find("void fragment()")
	return src.substr(at) if at >= 0 else ""


## The fraction of the screen above the seam, from the overlay's real dials and the shader's own seam formula.
func _seam(overlay: Object) -> float:
	return float(overlay.horizon) + exp(-float(overlay.ground_y) / maxf(float(overlay.near_scale), 0.001))


func test_every_cloudy_world_has_rows_above_its_seam_for_the_sky() -> void:
	var presets: Dictionary = load(OVERLAY).WORLD_PRESETS
	var cloudy := 0
	for world in presets:
		if float(presets[world].get("cloud_density", 0.0)) <= 0.0:
			continue
		cloudy += 1
		var o = load(OVERLAY).new()
		o.apply_preset(world)
		var seam := _seam(o)
		gut.p("%s: ground seam at %.1f%% of the screen" % [world, seam * 100.0])
		assert_gt(seam, 0.2, "%s: the clouds need sky rows to draw in" % world)
		o.free()
	assert_gte(cloudy, 3, "SCOPE: the presets that ask for clouds")


func test_the_clouds_are_drawn_by_the_rows_with_no_ground() -> void:
	var src := FileAccess.get_file_as_string(SHADER)
	var helper := src.find("vec4 sky_behind(")
	assert_gt(helper, -1, "CONTROL: the shared sky exists")
	var helper_body := src.substr(helper, src.find("\n}\n", helper) - helper)
	assert_true(helper_body.contains("cloud_fbm("), "the sky the empty rows draw carries the preset's clouds")
	var body := _fragment_body()
	assert_true(body.contains("result = mix(sky_behind(uv, h_raw), result, edge_y);"),
		"a row above the seam, with no texture behind it, shows the sky, not a fog slab")
	assert_true(body.contains("result = mix(fog_color, result, edge_x);"),
		"past the sides the far ground still fades to fog (cowir-adhoc: sky there reads as holes in a dark-sky world)")
	assert_false(body.contains("mix(fog_color, tex, edge)"), "the off-texture fog slab is gone")


func test_cloud_noise_stops_where_the_cloud_mask_reaches_zero() -> void:
	var shader := FileAccess.get_file_as_string(SHADER)
	var start := shader.find("vec4 sky_behind(")
	var cutoff := shader.find("cloud_density > 0.0 && sky_t < 1.0", start)
	assert_gt(cutoff, start)
	assert_gt(shader.find("cloud_fbm(", start), cutoff)
	assert_string_contains(_fragment_body(), "h_raw <= ground_seam()")
	assert_string_contains(_fragment_body(), "if (edge_y < 1.0)")
