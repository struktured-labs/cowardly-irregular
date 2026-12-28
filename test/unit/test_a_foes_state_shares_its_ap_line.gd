extends GutTest

## At 200% every foe took three lines, "Goblin B / AP: +0 · / Healthy", and the second "Healthy" was cut in half under the panel's
## edge (cowir-main's look at the pictures, 2026-12-26).

const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _bm: RefCounted
var _was: float
var _scene


func before_each() -> void:
	_bm = BattleStateHelper.new()
	_bm.snapshot()
	_was = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _was
	_bm.restore()


func after_all() -> void:
	SoundState.restore()


## The foes' AP lines at one text size, settled.
func _lines(scale: float, count: int = 2) -> Array:
	GameState.text_size_scale = scale
	var scene = load("res://src/battle/BattleScene.tscn").instantiate()
	add_child_autofree(scene)
	_scene = scene
	await wait_process_frames(6)
	var foes: Array[Combatant] = []
	for i in count:
		var c := Combatant.new()
		c.initialize({"name": "Goblin %s" % ["A", "B", "C"][i], "max_hp": 76, "max_mp": 0, "attack": 5, "defense": 5, "magic": 5, "speed": 5})
		add_child_autofree(c)
		foes.append(c)
	scene.test_enemies = foes
	for i in 3:
		scene._ui_manager.update_enemy_status()
		await wait_process_frames(2)
	return scene._ui_manager._enemy_status_boxes.map(func(b): return b.get_node("AP"))


func test_a_healthy_foe_takes_two_lines_up_to_150() -> void:
	for scale in SettingsMenu.TEXT_SIZE_PRESETS:
		if scale > 1.5:
			continue  # "+0 Healthy" itself is wider than the panel at 200%
		var lines: Array = await _lines(scale)
		assert_eq(lines.size(), 2, "CONTROL: both foes are on the panel at %s" % scale)
		for l in lines:
			assert_eq(l.get_line_count(), 1, "%s at %s: '%s'" % [l.size, scale, l.get_parsed_text()])
			assert_string_contains(l.get_parsed_text(), "Healthy")
			assert_string_contains(l.get_parsed_text(), "+0")


func test_with_room_the_line_is_as_it_was() -> void:
	for l in await _lines(1.0):
		assert_eq(l.get_parsed_text(), "AP: +0 · Healthy")


func test_the_short_form_is_only_for_a_line_that_needs_it() -> void:
	var lines: Array = await _lines(1.5)
	assert_eq(lines[0].get_parsed_text(), "+0 Healthy")


## Three foes at 200% run past the panel: whatever shows, shows whole.
func test_the_list_never_ends_inside_a_line() -> void:
	var lines: Array = await _lines(2.0, 3)
	var ui = _scene._ui_manager
	await wait_process_frames(4)
	ui._fit_enemy_scroll()
	await wait_process_frames(2)
	var shown: float = ui._enemy_scroll().size.y
	assert_lt(shown, ui._enemy_list().get_combined_minimum_size().y, "CONTROL: the list runs over")
	var cut: Array = []
	for i in lines.size():
		var l: RichTextLabel = lines[i]
		var top: float = l.get_parent().position.y + l.position.y
		for n in l.get_line_count():
			var h: float = l.size.y / l.get_line_count()
			if top + h * n < shown - 1.0 and top + h * (n + 1) > shown + 1.0:
				cut.append("foe %d line %d: %d to %d, shown %d" % [i, n, top + h * n, top + h * (n + 1), shown])
	assert_eq(cut, [])
