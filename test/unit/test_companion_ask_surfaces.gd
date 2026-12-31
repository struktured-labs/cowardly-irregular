extends GutTest

## Where Ask reaches the player: the field-menu row, the field key, the picker, and the unprompted barks. All gated on the companion being with the party.

const FLAG := CompanionData.FLAG_WITH_PARTY

var _held_flags: Dictionary = {}
var _gl


func before_each() -> void:
	_held_flags = GameState.story_flags.duplicate(true)
	GameState.story_flags.erase(FLAG)


func after_each() -> void:
	for a in ["ui_cancel", "ui_accept", CompanionAskMenu.ACTION]:
		Input.action_release(a)
	GameState.story_flags = _held_flags


func _rng(seed_value: int = 11) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _menu_row(menu: Node) -> Dictionary:
	for opt in menu._menu_options:
		if str(opt.get("id", "")) == "companion_ask":
			return opt
	return {}


func _new_field_menu() -> Node:
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	add_child_autofree(menu)
	menu.setup([])
	return menu


func test_the_menu_row_is_hidden_without_the_companion() -> void:
	var menu := _new_field_menu()
	assert_gt(menu._menu_options.size(), 5, "PRECONDITION: the menu built its rows")
	assert_true(_menu_row(menu).is_empty(), "no companion, no Ask row")


func test_the_menu_row_is_labelled_from_companion_data() -> void:
	GameState.set_story_flag(FLAG, true)
	var menu := _new_field_menu()
	var row := _menu_row(menu)
	assert_false(row.is_empty(), "with the party, the Ask row is listed")
	assert_eq(str(row.get("label", "")), CompanionData.ask_label(), "its label is CompanionData's")
	assert_true(bool(row.get("enabled", false)), "and it can be chosen")


func test_choosing_the_row_opens_the_picker() -> void:
	GameState.set_story_flag(FLAG, true)
	var menu := _new_field_menu()
	for i in 3:
		await get_tree().process_frame
	menu._handle_menu_action("companion_ask")
	var found: Node = null
	for c in menu.get_children():
		if c is CompanionAskMenu:
			found = c
	assert_not_null(found, "the row has a dispatch arm that opens the picker")
	assert_true(menu._submenu_open, "and the field menu knows a submenu is up")


func _open_picker(ctx: Dictionary = {}) -> CompanionAskMenu:
	var ask := CompanionAskMenu.new()
	ask.context = ctx
	add_child_autofree(ask)
	return ask


func _labels_under(root: Node) -> Array:
	var out: Array = []
	for c in root.get_children():
		if c is Label:
			out.append((c as Label).text)
		out.append_array(_labels_under(c))
	return out


func test_the_picker_lists_every_topic_and_answers_one() -> void:
	var ask := _open_picker({"map_id": "overworld", "rng": _rng()})
	var expected: Array = []
	for id in CompanionAsk.TOPIC_ORDER:
		expected.append(str(CompanionAsk.TOPIC_LABELS[id]))
	assert_eq(ask.topic_labels(), expected, "one row per topic, in order")
	var texts := _labels_under(ask)
	assert_true(texts.has(CompanionData.ask_label()), "the title is CompanionData's Ask label")
	assert_true(texts.has(CompanionData.DISPLAY_NAME), "the speech box names the speaker from CompanionData")
	var greeting := ask.shown_text()
	assert_ne(greeting.strip_edges(), "", "he greets on open")
	ask._nav_step(1)
	ask._ask_selected()
	var answer := ask.shown_text()
	assert_ne(answer.strip_edges(), "", "choosing a topic shows its answer")
	assert_true(answer.contains(CompanionAsk.NO_SPAWNS) or answer.contains("What spawns here"), "the second row is This area: %s" % answer)


func test_the_answer_fits_its_box() -> void:
	var pool: Array = ["goblin", "rat_guard", "diseased_rat", "ogre"]
	var ask := _open_picker({"map_id": "whispering_cave", "pool": pool, "rng": _rng()})
	ask._selection = CompanionAsk.TOPIC_ORDER.find(CompanionAsk.TOPIC_ENEMIES)
	ask._ask_selected()
	await get_tree().process_frame
	var answer: Label = ask._answer
	assert_gt(answer.text.length(), 80, "PRECONDITION: the longest topic is on screen")
	var need: float = answer.get_minimum_size().y
	assert_lte(need, answer.size.y + 0.5, "the wrapped answer is as tall as its label")
	assert_lte(answer.position.y + answer.size.y, ask._hint.position.y + 0.5, "the answer ends above the hint line")
	assert_lte(ask._box.position.y + ask._box.size.y, ask._vp.y, "the box ends on screen")
	assert_gte(ask._box.position.y, 0.0, "and starts on it")


## The pixel face snaps to whole steps: 13 px and under draw at 1x (~7 px tall), so every line he shows asks for the body step.
func test_every_line_in_the_picker_is_read_at_the_body_step_at_100_percent() -> void:
	assert_eq(UiFont.scale_for(UiFont.body_px() - 1), 1, "control: one under the body step no longer draws at 1x, so this arm judges nothing")
	assert_eq(UiFont.scale_for(UiFont.body_px()), 2, "control: the body step no longer draws at 2x")
	var gs = get_tree().root.get_node_or_null("GameState")
	assert_true(gs != null and "text_size_scale" in gs, "PRECONDITION: GameState carries the Text Size")
	if gs == null or not ("text_size_scale" in gs):
		return
	var held: float = float(gs.text_size_scale)
	gs.text_size_scale = 1.0
	var ask := _open_picker({"map_id": "overworld", "rng": _rng()})
	await get_tree().process_frame
	var labels := {"name": ask._name_label, "answer": ask._answer, "hint": ask._hint}
	for i in ask._row_nodes.size():
		labels["topic row %d" % i] = ask._row_nodes[i]
	gs.text_size_scale = held
	assert_gt(labels.size(), 3, "PRECONDITION: the picker built its topic rows")
	for what in labels:
		var px: int = (labels[what] as Label).get_theme_font_size("font_size")
		assert_gte(UiFont.scale_for(px), 2, "at 100%% his %s asks for %d px, which draws at the ~7 px step" % [what, px])


func test_a_missing_portrait_is_a_plate_not_an_error() -> void:
	var tex := CompanionAskMenu.portrait_texture()
	assert_eq(tex != null, ResourceLoader.exists(CompanionData.PORTRAIT), "a texture exactly when the art exists")
	var ask := _open_picker({"map_id": "overworld", "rng": _rng()})
	assert_not_null(ask._portrait, "the box has a portrait frame either way")
	assert_gt(ask._portrait.get_child_count(), 1, "and something is drawn in it")


func test_cancel_closes_the_picker() -> void:
	var ask := _open_picker({"map_id": "overworld", "rng": _rng()})
	watch_signals(ask)
	var e := InputEventAction.new()
	e.action = "ui_cancel"
	e.pressed = true
	ask._input(e)
	assert_signal_emitted(ask, "closed", "Cancel closes it")


func test_the_field_action_is_bound_and_collides_with_no_field_button() -> void:
	assert_true(InputMap.has_action(CompanionAskMenu.ACTION), "project.godot declares the action")
	var keys: Array = []
	var buttons: Array = []
	for ev in InputMap.action_get_events(CompanionAskMenu.ACTION):
		if ev is InputEventKey:
			keys.append(ev.keycode)
		elif ev is InputEventJoypadButton:
			buttons.append(ev.button_index)
	assert_eq(keys.size(), 1, "one key")
	assert_eq(buttons.size(), 1, "one pad button")
	for other in ["party_chat", "battle_toggle_auto", "ui_field_menu", "ui_menu", "ui_accept", "ui_cancel", "dash", "battle_open_log"]:
		assert_true(InputMap.has_action(other), "PRECONDITION: %s exists" % other)
		for ev in InputMap.action_get_events(other):
			if ev is InputEventJoypadButton:
				assert_false(buttons.has(ev.button_index), "pad button %d is also %s in the field" % [ev.button_index, other])
			elif ev is InputEventKey:
				assert_false(keys.has(ev.keycode), "key %s is also %s in the field" % [OS.get_keycode_string(ev.keycode), other])


func _make_loop() -> void:
	_gl = load("res://src/GameLoop.gd").new()
	add_child_autofree(_gl)
	var explore := Node.new()
	add_child_autofree(explore)
	_gl._exploration_scene = explore
	_gl._current_map_id = "overworld"
	_gl.current_state = _gl.LoopState.EXPLORATION
	for i in 3:
		await get_tree().process_frame


func _press_ask() -> void:
	var key := 0
	for ev in InputMap.action_get_events(CompanionAskMenu.ACTION):
		if ev is InputEventKey:
			key = ev.keycode
	var e := InputEventKey.new()
	e.keycode = key
	e.pressed = true
	Input.parse_input_event(e)
	for i in 3:
		await get_tree().process_frame
	var r := e.duplicate()
	r.pressed = false
	Input.parse_input_event(r)
	for i in 3:
		await get_tree().process_frame


func _ask_up() -> bool:
	return _gl._companion_ask_menu != null and is_instance_valid(_gl._companion_ask_menu)


func test_the_field_key_does_nothing_without_the_companion() -> void:
	await _make_loop()
	await _press_ask()
	assert_false(_ask_up(), "no companion: the key opens nothing")


func test_the_field_key_opens_and_closes_the_picker() -> void:
	GameState.set_story_flag(FLAG, true)
	await _make_loop()
	await _press_ask()
	assert_true(_ask_up(), "with the party: the key opens the picker")
	assert_true(_gl._field_modal_open(), "and the field counts it as a modal, so no menu opens over it")
	await _press_ask()
	assert_false(_ask_up(), "the same key closes it")
	assert_false(_gl._field_modal_open(), "and the field is free again")


func _barks(start: float = 1000.0) -> Array:
	var barks := CompanionBarks.new()
	barks.rng = _rng()
	var now := [start]
	barks.clock = func() -> float: return now[0]
	return [barks, now]


func test_no_bark_without_the_companion() -> void:
	var b: Array = _barks()
	assert_eq(b[0].on_area_entered("overworld", {"pool": ["slime", "bat"]}), "", "no companion, no bark")
	assert_true(b[0].heard_areas().is_empty(), "and the area is not spent")


func test_a_first_entry_scouts_and_a_second_is_silent() -> void:
	GameState.set_story_flag(FLAG, true)
	var b: Array = _barks()
	var barks: CompanionBarks = b[0]
	var line := barks.on_area_entered("overworld", {"pool": ["slime", "bat"]})
	assert_true(line.begins_with(CompanionData.DISPLAY_NAME + ": "), "the toast names the speaker: %s" % line)
	assert_true(line.contains("Slime") and line.contains("Bat"), "and reports what spawns: %s" % line)
	assert_false(line.contains("{"), "with every token replaced")
	b[1][0] += CompanionBarks.COOLDOWN_SEC * 3.0
	assert_eq(barks.on_area_entered("overworld", {"pool": ["slime", "bat"]}), "", "the same area is reported once")
	assert_ne(barks.on_area_entered("overworld", {"pool": ["goblin"]}), "", "CONTROL: new spawns on the same map are a new report")


func test_the_cooldown_holds_a_report_without_spending_the_area() -> void:
	GameState.set_story_flag(FLAG, true)
	var b: Array = _barks()
	var barks: CompanionBarks = b[0]
	assert_ne(barks.on_area_entered("overworld", {"pool": ["slime"]}), "", "PRECONDITION: the first report fires")
	b[1][0] += CompanionBarks.COOLDOWN_SEC - 1.0
	assert_eq(barks.on_area_entered("fire_dragon_cave", {"pool": ["goblin"]}), "", "inside the cooldown he stays quiet")
	b[1][0] += 2.0
	assert_ne(barks.on_area_entered("fire_dragon_cave", {"pool": ["goblin"]}), "", "and the area he skipped is still owed its report")


func test_idle_barks_are_occasional_and_repeatable() -> void:
	GameState.set_story_flag(FLAG, true)
	var runs: Array = []
	for run in 2:
		var b: Array = _barks()
		var said: Array = []
		for i in 200:
			b[1][0] += CompanionBarks.COOLDOWN_SEC + 1.0
			said.append(b[0].on_area_entered("village_%d" % i, {"pool": []}))
		runs.append(said)
	assert_eq(runs[0], runs[1], "the same seed barks at the same doors")
	var spoken := 0
	for line in runs[0]:
		if line != "":
			spoken += 1
			assert_true(str(line).begins_with(CompanionData.DISPLAY_NAME + ": "), "an idle bark names the speaker")
			assert_false(str(line).contains("{"), "with every token replaced")
	assert_between(spoken, 30, 120, "about %d%% of quiet places get a bark (got %d of 200)" % [int(CompanionBarks.IDLE_CHANCE * 100.0), spoken])


func test_the_heard_set_round_trips_for_a_save() -> void:
	GameState.set_story_flag(FLAG, true)
	var b: Array = _barks()
	assert_ne(b[0].on_area_entered("overworld", {"pool": ["slime"]}), "", "PRECONDITION: one area is heard")
	var keys: Array = b[0].heard_areas()
	assert_eq(keys.size(), 1, "one key per heard area")
	var c: Array = _barks()
	c[0].restore_heard(keys)
	assert_eq(c[0].on_area_entered("overworld", {"pool": ["slime"]}), "", "a restored set stays quiet about what was heard")
	c[0].reset()
	assert_ne(c[0].on_area_entered("overworld", {"pool": ["slime"]}), "", "and a reset (New Game) hears it again")
