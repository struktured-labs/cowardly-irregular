extends GutTest

## On a TV at 200% the words on doors, chests, crystals and stones were the smallest text on the screen (cowir-main, 2026-12-28): they were
## the only ones that did not follow Text Size. They grow upward, so the thing below them and the player stay clear.

const SIZES := [1.0, 1.5, 2.0]

var _was_size: float = 1.0
var _was_mode7: bool = false


func before_each() -> void:
	_was_size = GameState.text_size_scale
	_was_mode7 = Mode7Overlay.is_active
	GameState.story_flags.erase("chest_test_prompt_words")


func after_each() -> void:
	Mode7Overlay.is_active = _was_mode7
	GameState.set_text_size_scale(_was_size)


func _door() -> AreaTransition:
	var d := AreaTransition.new()
	d.indicator_text = "The Forge (rear entrance)"
	add_child_autofree(d)
	return d


func _chest() -> TreasureChest:
	var c := TreasureChest.new()
	c.chest_id = "test_prompt_words"
	add_child_autofree(c)
	return c


func _px(l: Label) -> int:
	return l.get_theme_font_size("font_size")


## Built at each size, and again when Settings changes it under a standing door.
func test_a_door_and_a_chest_grow_upward_on_a_flat_map() -> void:
	Mode7Overlay.is_active = false
	for live in [false, true]:
		GameState.set_text_size_scale(1.0)
		var door := _door()
		var chest := _chest()
		await get_tree().process_frame
		await get_tree().process_frame
		var foot := [door._indicator_label.position.y + door._indicator_label.get_minimum_size().y, chest.name_label.position.y + chest.name_label.get_minimum_size().y]
		var base := [_px(door._indicator_label), _px(chest.name_label)]
		for size in SIZES:
			GameState.set_text_size_scale(size)
			if not live:
				door = _door()
				chest = _chest()
			await get_tree().process_frame
			await get_tree().process_frame
			var labels := [door._indicator_label, chest.name_label]
			for i in 2:
				assert_eq(_px(labels[i]), TextScale.scaled(base[i]), "%d%%: %s" % [int(size * 100), labels[i].text])
				assert_almost_eq(labels[i].position.y + labels[i].get_minimum_size().y, foot[i], 2.0, "%d%%: '%s' keeps its foot" % [int(size * 100), labels[i].text])
				assert_almost_eq(labels[i].position.x + labels[i].size.x * 0.5, 0.0, 1.0, "%d%%: '%s' stays centred" % [int(size * 100), labels[i].text])


func test_the_two_rows_of_a_mode7_map_grow_apart() -> void:
	var view := Vector2(1280, 720)
	var feet := []
	for size in SIZES:
		GameState.set_text_size_scale(size)
		var action := Label.new()
		var info := Label.new()
		action.text = "Road to Scriptura (Capital)"
		info.text = "← Scriptura Plaza · Scriptweaver's Guild"
		for l in [action, info]:
			add_child_autofree(l)
		for i in 3:
			Mode7Prompt.place(action, view, Mode7Prompt.ROW_ACTION)
			Mode7Prompt.place(info, view, Mode7Prompt.ROW_INFO)
			await get_tree().process_frame
		assert_eq(_px(action), TextScale.scaled(Mode7Prompt.FONT_SIZE))
		var tall := func(l: Label) -> float: return l.get_line_count() * l.get_line_height()
		feet.append(action.position.y + tall.call(action))
		assert_lte(info.position.y + tall.call(info), action.position.y + 1.0, "%d%%: the sign stands clear above the door's words" % int(size * 100))
		assert_gt(info.position.y, 0.0, "%d%%: and on the screen" % int(size * 100))
	assert_almost_eq(feet[2], feet[0], 2.0, "the lower row's foot never comes down on the player")


func test_the_chest_says_which_way_it_lies() -> void:
	var here := Vector2(500, 500)
	for row in [[Vector2(500, 580), " ↓"], [Vector2(500, 420), " ↑"], [Vector2(580, 510), " →"], [Vector2(420, 510), " ←"], [Vector2(505, 503), ""]]:
		assert_eq(TreasureChest.way_to(here, row[0]), row[1], "from %s to %s" % [here, row[0]])


## The forge's two doors at 200%: their grown words met. Where they meet, only the nearer door's show; at 100% both show.
func test_two_doors_side_by_side_never_mix_their_words() -> void:
	Mode7Overlay.is_active = false
	for size in [1.0, 2.0]:
		GameState.set_text_size_scale(size)
		var player := Node2D.new()
		player.add_to_group("player")
		add_child_autofree(player)
		var a := _door()
		var b := _door()
		a.indicator_text = "Enter Attic"
		b.indicator_text = "The Forge (rear entrance)"
		a.position = Vector2(400, 300)
		b.position = Vector2(520, 300)
		player.position = Vector2(530, 340)
		a._indicator_label.text = "Enter Attic"
		b._indicator_label.text = "The Forge (rear entrance)"
		a._centre_indicator()
		b._centre_indicator()
		for i in 3:
			await get_tree().process_frame
		var meet: bool = a._indicator_label.get_global_rect().intersects(b._indicator_label.get_global_rect())
		var shown := [a._indicator_label.self_modulate.a > 0.5, b._indicator_label.self_modulate.a > 0.5]
		if size == 1.0:
			assert_false(meet, "CONTROL: at 100% the two never meet")
			assert_eq(shown, [true, true], "and both show")
		else:
			assert_true(meet, "CONTROL: at 200% they meet")
			assert_eq(shown, [false, true], "only the nearer door's words show")
		for n in [a, b, player]:
			n.free()


## Road to Scriptura at 200%: "Treasure ↓" hung over the player and pointed at the gate. On Mode 7 the word stands over its own drawn chest.
func test_a_mode7_chest_word_stands_over_its_own_chest() -> void:
	Mode7Overlay.is_active = true
	for size in [1.0, 1.5, 2.0]:
		GameState.set_text_size_scale(size)
		var c := _chest()
		var top := Vector2(615.0, 640.0)
		Mode7Overlay.drawn_tops[c.get_instance_id()] = top
		c.name_label.visible = true
		c._process(0.0)
		var l: Label = c.name_label
		var foot := Vector2(l.position.x + l.size.x * 0.5, l.position.y + l.size.y)
		assert_eq(l.text, "Treasure", "no arrow over the chest itself at %s" % size)
		assert_lt(foot.distance_to(top), Mode7Overlay.cell_px, "the word's foot is within a tile of the chest at %s" % size)
		assert_true(l.size.x <= 1280.0 and l.position.x >= 0.0, "on screen")
		Mode7Overlay.drawn_tops.erase(c.get_instance_id())
		c._process(0.0)
		assert_true(l.text.begins_with("Treasure"), "CONTROL: with no drawn chest it falls back to the head row")
		assert_gt(l.size.x, 1000.0, "CONTROL: the head row spans the screen")
		c.free()


## The rule is not doors-only: a chest beside a door at 200% kept both words in one spot. The nearer thing keeps its words.
func test_a_chest_and_a_door_side_by_side_never_mix_their_words() -> void:
	Mode7Overlay.is_active = false
	GameState.set_text_size_scale(2.0)
	var player := Node2D.new()
	player.add_to_group("player")
	add_child_autofree(player)
	var d := _door()
	var c := _chest()
	d.position = Vector2(400, 300)
	c.position = Vector2(420, 252)  # a chest's words hang 48 px lower than a door's, so a chest just north of a door is where they meet
	d._indicator_label.text = "Enter Attic"
	d._centre_indicator()
	c.name_label.visible = true
	for near in [c, d]:
		player.position = near.position + (Vector2(0, -30) if near == c else Vector2(0, 30))
		for i in 3:
			await get_tree().process_frame
		var meet: bool = d._indicator_label.get_global_rect().intersects(c.name_label.get_global_rect())
		assert_true(meet, "CONTROL: their grown words meet")
		var far: Node2D = d if near == c else c
		var near_l: Control = c.name_label if near == c else d._indicator_label
		var far_l: Control = d._indicator_label if near == c else c.name_label
		assert_gt(near_l.self_modulate.a, 0.5, "%s is nearer and keeps its words" % near.get_class())
		assert_lt(far_l.self_modulate.a, 0.5, "%s yields" % far.get_class())
	GameState.set_text_size_scale(1.0)
	for i in 3:
		await get_tree().process_frame
	assert_gt(d._indicator_label.self_modulate.a, 0.5, "back at 100%, the door's words come back")
	assert_gt(c.name_label.self_modulate.a, 0.5, "and the chest's")
