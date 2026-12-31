extends GutTest


func test_heal_and_hit_pixels_have_clear_corners_and_a_symmetric_core() -> void:
	for rows in [EffectSystem.HEAL_CROSS, EffectSystem.HIT_GLINT]:
		var img := EffectSystem._pixel_particle(rows, [Color.RED, Color.YELLOW, Color.WHITE, Color.CYAN])
		assert_eq(img.get_pixel(0, 0).a, 0.0)
		var mid := img.get_width() / 2
		assert_eq(img.get_pixel(mid, mid).a, 1.0)
		assert_ne(img.get_pixel(mid, mid), img.get_pixel(mid, 0))
		for y in img.get_height():
			for x in img.get_width():
				assert_eq(img.get_pixel(x, y), img.get_pixel(y, x))
				assert_eq(img.get_pixel(x, y), img.get_pixel(img.get_width() - 1 - x, y))
