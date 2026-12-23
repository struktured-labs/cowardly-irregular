extends GutTest
## A fast grind plays a whole round, seven hits or more, inside one frame. Each crit added its own full-screen flash (14 screens of
## fill at the peak), its own "CRITICAL!" on top of the last one, and five copies of its number. The TV ran it at ~11 fps.

const BS := preload("res://src/battle/BattleScene.gd")

var _was_flashes: bool


class QuietScene extends BS:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _exit_tree() -> void:
		pass


func before_each() -> void:
	_was_flashes = GameState.reduce_flashes
	GameState.reduce_flashes = false


func after_each() -> void:
	GameState.reduce_flashes = _was_flashes


func _scene() -> BS:
	var scene := QuietScene.new()
	add_child_autofree(scene)
	return scene


func _rects(scene: Node) -> Array:
	return scene.get_children().filter(func(c): return c is ColorRect and c.visible)


func _until(check: Callable) -> bool:
	var started := Time.get_ticks_msec()
	while Time.get_ticks_msec() - started < 5000:
		if check.call():
			return true
		await get_tree().process_frame
	return false


func test_seven_crits_light_one_flash() -> void:
	var scene := _scene()
	var gold := Color(1.0, 0.95, 0.6, 0.5)
	for i in 7:
		scene._flash_screen(gold, 0.2)
	assert_eq(_rects(scene).size(), 1, "one full-screen rect, however many crits land together")
	assert_eq(_rects(scene)[0].color, gold, "at full strength")
	assert_true(await _until(func(): return _rects(scene).is_empty()), "it fades and is not painted at rest")
	scene._flash_screen(gold, 0.2)
	assert_eq(_rects(scene).size(), 1, "the next crit lights it again")
	assert_almost_eq(_rects(scene)[0].color.a, 0.5, 0.001, "from full strength, not from where the last fade ended")


func test_a_relit_flash_is_not_put_out_by_the_old_fade() -> void:
	var scene := _scene()
	var gold := Color(1.0, 0.95, 0.6, 0.5)
	scene._flash_screen(gold, 0.1)
	scene._flash_screen(gold, 1.5)
	var past_the_first := get_tree().create_timer(0.3)
	await past_the_first.timeout
	assert_eq(_rects(scene).size(), 1, "the first fade is long over, and its end did not put out the second flash")
	if _rects(scene).size() == 1:
		assert_gt(_rects(scene)[0].color.a, 0.2, "which is still running its own fade")


func test_two_colours_still_show_together() -> void:
	var scene := _scene()
	scene._flash_screen(Color(1.0, 0.15, 0.9, 0.16), 0.10)
	scene._flash_screen(Color(0.15, 1.0, 0.95, 0.12), 0.14)
	assert_eq(_rects(scene).size(), 2, "the corruption glitch keeps its magenta and its cyan trail")


func test_one_banner_per_target_per_frame() -> void:
	var scene := _scene()
	for i in 4:
		scene._spawn_crit_banner(Vector2(300, 200))
	scene._spawn_crit_banner(Vector2(500, 200))
	var words := func() -> int: return scene.get_children().filter(func(c): return c is Label and c.text == "CRITICAL!").size()
	assert_eq(words.call(), 2, "one per target, not one per hit")
	await get_tree().process_frame
	scene._spawn_crit_banner(Vector2(300, 200))
	assert_eq(words.call(), 3, "a crit in a later frame says so again")


func test_a_crowd_of_numbers_drops_the_halo_and_nothing_else() -> void:
	var host := Node2D.new()
	add_child_autofree(host)
	var before := DamageNumber._live
	var crits: Array = []
	for i in DamageNumber.GLOW_CROWD + 3:
		var n := DamageNumber.new()
		n.setup(120 + i, false, true)
		host.add_child(n)
		crits.append(n)
	assert_eq(crits[0]._glow.size(), 4, "the first crits keep their halo")
	assert_eq(crits[-1]._glow.size(), 0, "one landing on a crowded screen has none")
	assert_eq(crits[-1]._label.text, str(120 + DamageNumber.GLOW_CROWD + 2), "but still shows its number")
	for n in crits:
		n.free()
	assert_eq(DamageNumber._live, before, "every popup that leaves is counted out")
