extends GutTest

const Loop = preload("res://src/GameLoop.gd")


func test_tv_scales_a_720p_frame() -> void:
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode.android"), "viewport")
	assert_eq(ProjectSettings.get_setting("display/window/stretch/mode"), "canvas_items")


func test_map_registry_resolves_scripts_and_scenes() -> void:
	for key in Loop.MAP_PATHS:
		var res = Loop._map_resource(key)
		if Loop.MAP_PATHS[key].ends_with(".tscn"):
			assert_true(res is PackedScene and res.can_instantiate(), key)
		else:
			assert_true(res is GDScript and res.can_instantiate(), key)
		assert_same(res, Loop._map_resource(key), key)


func test_walk_catches_up_and_keeps_fractional_time() -> void:
	var player := OverworldPlayer.new()
	autofree(player)
	player.velocity = Vector2.RIGHT * player.move_speed
	player._update_animation(0.26)
	assert_eq(player._anim_frame, 3)
	assert_almost_eq(player._anim_timer, 0.02, 0.0001)
	player._update_animation(0.07)
	assert_eq(player._anim_frame, 0)
	assert_almost_eq(player._anim_timer, 0.01, 0.0001)


func test_roamer_catches_up_after_a_stall() -> void:
	var mob := RoamingMonster.new()
	autofree(mob)
	mob._dir = Vector2.RIGHT
	mob._tick_anim(0.55)
	assert_eq(mob._anim_frame, 3)
	assert_almost_eq(mob._anim_timer, 0.05, 0.0001)
