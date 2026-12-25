extends GutTest

## The phone pictures of .938 drew "CRITICAL!" across the 22 it was about: the word sat at a height fitted to small text.

const BS := preload("res://src/battle/BattleScene.gd")
const AT := Vector2(400, 330)

var _size: float


class QuietScene extends BS:
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func _exit_tree() -> void:
		pass


func before_each() -> void:
	_size = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _size
	TextScale.touch_factor = 0.0


func _crit(at: Vector2, amount: int, stack: float = 0.0) -> Array:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var scene := QuietScene.new()
	vp.add_child(scene)
	var number := DamageNumber.new()
	number.setup(amount, false, true)
	number.position = at + Vector2(10, -30 - stack)
	scene.add_child(number)
	scene._spawn_crit_banner(at)
	var word: Label = null
	for c in scene.get_children():
		if c is Label and c.text == "CRITICAL!":
			word = c
	return [number, word]


## The number's ink, wherever its hop, pop and shake have it now.
func _ink(number: DamageNumber) -> Rect2:
	var out := Rect2()
	for g in number._label.glyph_sprites:
		var r: Rect2 = Rect2(number.position + number._label.position + g.position, g.texture.get_size() * g.scale)
		out = r if out.size == Vector2.ZERO else out.merge(r)
	return out


## Followed from the hit until the word is gone.
func _worst_overlap(number: DamageNumber, word: Label) -> float:
	var worst := 0.0
	var frames := 0
	while is_instance_valid(word) and is_instance_valid(number) and frames < 3000:
		if word.scale.x <= 1.0 and word.modulate.a > 0.05 and number.modulate.a > 0.05:
			worst = maxf(worst, Rect2(word.position, word.size).intersection(_ink(number)).size.y)
		frames += 1
		await get_tree().process_frame
	assert_gt(frames, 3, "CONTROL: the word was followed while it showed")
	return worst


func test_the_word_never_covers_the_number() -> void:
	for preset in SettingsMenu.TEXT_SIZE_PRESETS:
		GameState.text_size_scale = float(preset)
		for amount in [22, 180]:
			var made := _crit(AT, amount)
			assert_not_null(made[1], "PRECONDITION: the word is up")
			assert_eq(await _worst_overlap(made[0], made[1]), 0.0, "%s, %d damage" % [preset, amount])


func test_nor_on_a_phone() -> void:
	GameState.text_size_scale = 1.0
	TextScale.touch_factor = 1.5
	var made := _crit(AT, 22)
	assert_eq(await _worst_overlap(made[0], made[1]), 0.0)


func test_a_number_pushed_up_by_others_pushes_the_word_too() -> void:
	GameState.text_size_scale = 1.0
	var made := _crit(AT, 22, 54.0)
	assert_eq(await _worst_overlap(made[0], made[1]), 0.0)


## cowir-battle: the back-row Fighter stands near the top, and at 200% the word was pinned to the edge, over the number.
func test_with_no_room_above_it_goes_under() -> void:
	GameState.text_size_scale = 2.0
	var made := _crit(Vector2(400, 146), 22)
	assert_gt(made[1].position.y, made[0].position.y, "it is under the number")
	assert_eq(await _worst_overlap(made[0], made[1]), 0.0)
	GameState.text_size_scale = 1.0
	made = _crit(Vector2(400, 146), 22)
	assert_lt(made[1].position.y, made[0].position.y, "CONTROL: small text has the room, so it stays above")


func test_it_stays_on_the_screen() -> void:
	GameState.text_size_scale = 2.0
	for at in [Vector2(30, 90), Vector2(1260, 90)]:
		var word: Label = _crit(at, 180)[1]
		assert_true(Rect2(0, 0, 1280, 720).encloses(Rect2(word.position, word.size)), "%s: %s" % [at, word.position])


func test_it_is_centred_on_its_target() -> void:
	for preset in [1.0, 2.0]:
		GameState.text_size_scale = preset
		var word: Label = _crit(AT, 22)[1]
		assert_almost_eq(word.position.x + word.size.x / 2.0, AT.x, 1.0, str(preset))


## The pop and a downward shake together are up to chance in a fight; here they are forced.
func test_the_number_stays_inside_the_room_it_asks_for() -> void:
	for preset in SettingsMenu.TEXT_SIZE_PRESETS:
		GameState.text_size_scale = float(preset)
		for amount in [22, 180]:
			var number: DamageNumber = _crit(AT, amount)[0]
			var px: int = number._px
			for shake in [-px, px]:
				number._set_px(px + 1, px + 1)
				number._shake_to(Vector2(0, shake))
				var ink := _ink(number)
				assert_gt(ink.size.y, 0.0, "CONTROL: there is a number")
				assert_true(ink.end.y <= number.lowest_y(), "%s, %d: %s below %s" % [preset, amount, ink.end.y, number.lowest_y()])
				assert_true(ink.position.y >= number.highest_y(), "%s, %d: %s above %s" % [preset, amount, ink.position.y, number.highest_y()])
