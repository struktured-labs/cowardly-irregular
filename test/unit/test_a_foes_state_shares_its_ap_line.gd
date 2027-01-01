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
		c.initialize({"name": "Goblin %s" % ["A", "B", "C", "D", "E"][i], "max_hp": 76, "max_mp": 0, "attack": 5, "defense": 5, "magic": 5, "speed": 5})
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
		assert_eq(l.get_parsed_text(), "Healthy · AP: +0")


## The preset is DERIVED: which step first needs the short form depends on the face (150% at nominal 9, not at 10).
func test_the_short_form_is_only_for_a_line_that_needs_it() -> void:
	var judged := 0
	for scale in SettingsMenu.TEXT_SIZE_PRESETS:
		var lines: Array = await _lines(scale)
		var ui = _scene._ui_manager
		var l: RichTextLabel = lines[0]
		var tight: bool = ui._enemy_line_is_tight(l, 0, "Healthy")
		if tight:
			assert_eq(l.get_parsed_text(), "Healthy +0", "at %s the full line does not fit and the short one does" % scale)
			judged += 1
		elif not ui._enemy_line_overflows(l, 0, "Healthy"):
			assert_eq(l.get_parsed_text(), "Healthy · AP: +0", "at %s the full line fits and is kept" % scale)
	assert_gt(judged, 0, "CONTROL: at some Text Size the short form is needed")


## Three foes at 200% run past the panel: whatever shows, shows whole.
func test_the_list_never_ends_inside_a_line() -> void:
	var lines: Array = await _lines(2.0, 5)  # five: three ran over at nominal 9 and not at 10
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


## Voltharion at 200%: name, "AP: +0 [Blind 1] · HP:", and the number below the panel (playtest 40647).
func test_health_leads_the_line_before_any_status() -> void:
	var lines: Array = await _lines(2.0, 1)
	var foe: Combatant = _scene.test_enemies[0]
	foe.add_status("blind")
	_scene._ui_manager.reveal_enemy_stats(foe)
	await wait_process_frames(2)
	var text: String = lines[0].get_parsed_text()
	assert_string_contains(text, "Blind", "CONTROL: the status is on the line")
	assert_string_contains(text, "HP: 76/76", "CONTROL: a scanned foe shows its number")
	assert_lt(text.find("HP: 76/76"), text.find("Blind"), "the number comes before the status: '%s'" % text)


## "Volthario / n, the": a name wraps between words, and a word wider than the column ends in "…" (40865).
func test_a_name_never_breaks_inside_a_word() -> void:
	await _lines(2.0, 1)
	var ui = _scene._ui_manager
	var label: RichTextLabel = ui._enemy_status_boxes[0].get_node("Name")
	var font := label.get_theme_font("normal_font")
	var px := label.get_theme_font_size("normal_font_size")
	var room: float = label.size.x
	var long := "Voltharion, the Storm's Edge"
	if font.get_string_size("Voltharion,", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= room:
		long = "Voltharionvoltharion, the Storm's Edge"  # at a face where his first word fits, a longer word still must not break
	assert_gt(font.get_string_size(long.get_slice(" ", 0), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, room, "CONTROL: at 200% the first word is wider than the column")
	var shown: String = ui._name_in_whole_words(label, long)
	var given := long.split(" ")
	var got := shown.split(" ")
	assert_eq(got.size(), given.size(), "every word stays a word")
	for i in got.size():
		assert_lte(font.get_string_size(got[i], HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, room, "'%s' fits its column" % got[i])
		assert_true(got[i] == given[i] or (got[i].ends_with("…") and given[i].begins_with(got[i].trim_suffix("…"))), "'%s' is '%s' whole or marked cut" % [got[i], given[i]])
	assert_eq(ui._name_in_whole_words(label, "Goblin A"), "Goblin A", "a name that fits is untouched")
	var foe: Combatant = _scene.test_enemies[0]
	foe.combatant_name = long
	ui.update_enemy_status()
	await wait_process_frames(2)
	assert_eq(label.get_parsed_text(), shown, "the panel draws the name it fitted")


## At 200% "Healthy · AP: +0" wrapped as "Healthy" / "· AP: +0": a line that cannot fit breaks where the dot was (battle's 200% frame, 2027-01-01).
func test_a_line_that_cannot_fit_breaks_without_a_stray_dot() -> void:
	var lines: Array = await _lines(2.0, 1)
	var l: RichTextLabel = lines[0]
	var text: String = l.get_parsed_text()
	if not ("AP: " in text):
		pending("at this face the 200%% line takes the short form '%s', so nothing wraps" % text)
		return
	assert_gt(l.get_line_count(), 1, "CONTROL: at 200%% the foe's line takes more than one line: '%s'" % text.c_escape())
	assert_string_contains(text, "Healthy")
	assert_string_contains(text, "AP: +0")
	assert_false(" · " in text, "a broken line carries no separator to start its second line with: '%s'" % text.c_escape())
	assert_eq(text, "Healthy\nAP: +0")
