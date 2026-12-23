extends GutTest
## Godot culls by a node's modulate, not by a ColorRect's own colour, so a full-screen rect at alpha 0 blends every pixel each frame.
## Two rested like that in battle: the weather tint in clear weather, and the big-cast dim after its first use.

const BS := preload("res://src/battle/BattleScene.gd")

var _saved: Array = []


class QuietScene extends BS:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _exit_tree() -> void:
		pass


func before_each() -> void:
	_saved = [GameState.weather_condition, GameState.weather_timer, GameState._weather_world]


func after_each() -> void:
	GameState.weather_condition = _saved[0]
	GameState.weather_timer = _saved[1]
	GameState._weather_world = _saved[2]


func _scene() -> BS:
	var scene := QuietScene.new()
	add_child_autofree(scene)
	return scene


func _weather(scene: BS, condition: String) -> void:
	GameState.set_weather(condition)
	assert_eq(GameState.get_weather(), condition, "PRECONDITION: the weather is %s" % condition)
	scene._process_weather_layer(0.016)


func test_clear_weather_paints_no_tint_and_rain_still_does() -> void:
	var scene := _scene()
	scene._build_weather_layer()
	assert_false(scene._weather_overlay.visible, "nothing is painted before the first weather read")
	_weather(scene, "clear")
	assert_false(scene._weather_overlay.visible, "clear weather paints nothing")
	for condition in BS.BATTLE_WEATHER_TINTS:
		_weather(scene, condition)
		assert_true(scene._weather_overlay.visible, "%s shows its tint" % condition)
		assert_eq(scene._weather_overlay.color, BS.BATTLE_WEATHER_TINTS[condition], "%s keeps its colour" % condition)
	_weather(scene, "clear")
	assert_false(scene._weather_overlay.visible, "and it goes again when the sky clears")


## A bounded wait for the condition, never a fixed one.
func _until(check: Callable) -> bool:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 5000:
		if check.call():
			return true
		await get_tree().process_frame
	return false


func test_the_big_cast_dim_is_put_away_after_it_fades() -> void:
	var scene := _scene()
	scene._full_render_set_dim(true)
	var dim: ColorRect = scene._full_render_dim_rect
	assert_true(await _until(func(): return dim.color.a > 0.37), "the dim comes up")
	assert_true(dim.visible, "and is seen")
	scene._full_render_set_dim(false)
	assert_true(dim.visible, "it fades, it does not vanish")
	assert_true(await _until(func(): return not dim.visible), "once faded it is not painted")
	assert_almost_eq(dim.color.a, 0.0, 0.01, "CONTROL: it was hidden at rest, not mid-fade")
	scene._full_render_set_dim(true)
	assert_true(dim.visible, "the next big cast dims again")


func test_a_fade_that_ends_under_a_new_dim_leaves_it_up() -> void:
	var scene := _scene()
	scene._full_render_set_dim(false)
	scene._full_render_set_dim(true)
	scene._rest_full_render_dim()
	assert_true(scene._full_render_dim_rect.visible, "the older fade must not put away the newer dim")
