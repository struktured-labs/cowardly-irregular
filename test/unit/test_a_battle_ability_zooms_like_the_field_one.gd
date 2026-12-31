extends GutTest

## struktured's show-floor ask (main 23186), battle half of design 23190: the ability submenu's description zooms on
## AbilityZoom's button (west + A), grows AbilityZoom.FACTOR on top of Text Size, keeps Up/Down, makes Confirm and Advance
## inert, and un-zooms on Back without closing. West is Repeat elsewhere in battle; on the ability list it must zoom.
## v2 (main 23219): the zoom is AbilityZoomCard, a centred card whose description FILLS its box and whose rows are AbilityFacts.

const Win98MenuClass = preload("res://src/ui/Win98Menu.gd")
const LONG := "Calls down a pillar of lightning that strikes every foe at once, then lingers as static that may stun anything still standing when it clears."
const SHORTEST_ID := "slash"  # the shortest real description in abilities.json ("Slash with weapon")

var _saved_scale = null


class ProbeScene extends "res://test/unit/helpers/battle_scene_fixture.gd".Quiet:
	var repeats: int = 0
	func _repeat_previous_actions() -> void:
		repeats += 1


func before_each() -> void:
	_saved_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	return p


func _ability_rows() -> Array:
	var short: String = str(JobSystem.get_ability(SHORTEST_ID).get("description", ""))
	return [
		{"id": "ability_menu_thundaga", "label": "Thundaga", "tooltip": LONG, "submenu": [{"id": "ability_thundaga_enemy_0", "label": "Goblin"}]},
		{"id": "ability_menu_" + SHORTEST_ID, "label": "Slash", "tooltip": short, "submenu": [{"id": "ability_slash_enemy_0", "label": "Goblin"}]},
	]


## A root command menu with the Ability row opened, as the battle builds it. Returns [root, ability_list].
func _opened() -> Array:
	var holder := Control.new()
	add_child_autofree(holder)
	holder.size = Vector2(1280, 720)
	var root = Win98MenuClass.new()
	holder.add_child(root)
	# The ROOT carries quick-slot ability rows with the same ids (BattleCommandMenu's MRU/pins), as a real command menu does.
	var items := [{"id": "ability_menu", "label": "Ability", "submenu": _ability_rows()}, {"id": "attack_menu", "label": "Attack"},
		{"id": "ability_menu_thundaga", "label": "Thundaga", "tooltip": LONG, "submenu": [{"id": "ability_thundaga_enemy_0", "label": "Goblin"}]}]
	root.setup("Fighter", items, Vector2(400, 420), "fighter")
	for i in 3:
		await get_tree().process_frame
	root._can_accept_input = true
	root._do_open_submenu(0, items[0])
	for i in 3:
		await get_tree().process_frame
	var sub = root.submenu
	assert_not_null(sub, "CONTROL: the Ability submenu opened")
	if sub:
		sub._can_accept_input = true
	return [root, sub]


func _action(name: String) -> InputEventAction:
	var ev := InputEventAction.new()
	ev.action = name
	ev.pressed = true
	return ev


func _drawn_h(label: Label) -> float:
	return float(label.get_line_count()) * label.get_theme_font("font").get_height(label.get_theme_font_size("font_size"))


func test_the_zoom_action_is_the_shared_one() -> void:
	assert_true(InputMap.has_action(AbilityZoom.ACTION), "FLOOR: the shared ability_zoom action exists")
	var west := false
	var key_a := false
	for ev in InputMap.action_get_events(AbilityZoom.ACTION):
		west = west or (ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_X)
		key_a = key_a or (ev is InputEventKey and (ev.keycode == KEY_A or ev.physical_keycode == KEY_A))
	assert_true(west and key_a, "the battle zoom reads the same west + A as the field one")


func _zoom_and_settle(sub) -> AbilityZoomCard:
	sub._input(_action(AbilityZoom.ACTION))
	for i in 4:
		await get_tree().process_frame
	return sub.zoom_card()


func test_the_card_description_fills_its_box_at_every_text_size() -> void:
	var problems: Array = []
	for scale in _presets():
		GameState.text_size_scale = scale
		var pair: Array = await _opened()
		var sub = pair[1]
		if sub == null:
			continue
		var card := await _zoom_and_settle(sub)
		assert_not_null(card, "CONTROL: the zoom built its card at %s" % str(scale))
		if card == null:
			continue
		var d: Label = card.description_label()
		var px: int = d.get_theme_font_size("font_size")
		if px <= AbilityZoomCard.unzoomed_px():
			problems.append("@%s the card's %d px is not larger than the list's %d" % [str(scale), px, AbilityZoomCard.unzoomed_px()])
		if is_equal_approx(float(scale), 1.0) and px < int(AbilityZoom.MIN_FACTOR * AbilityZoomCard.unzoomed_px()):
			problems.append("@100%% the card's %d px is under %.1fx the list's %d" % [px, AbilityZoom.MIN_FACTOR, AbilityZoomCard.unzoomed_px()])
		if _drawn_h(d) > card.description_box().y + 0.5:
			problems.append("@%s the description draws %d px in a %d px box" % [str(scale), int(_drawn_h(d)), int(card.description_box().y)])
		var panel: Panel = card.card_panel()
		var card_r := Rect2(panel.global_position, panel.size).grow(1.0)
		for l in card.row_labels():
			var r := Rect2((l as Control).global_position, (l as Control).size)
			if r.size.x <= 0.0 or r.size.y <= 0.0:
				r.size = (l as Control).get_combined_minimum_size()
			if not card_r.encloses(r):
				problems.append("@%s fact '%s' leaves the card %s" % [str(scale), (l as Label).text, str(r)])
		if card.row_labels().size() < 4:
			problems.append("@%s the card shows %d fact labels" % [str(scale), card.row_labels().size()])
		pair[0].force_close()
	assert_eq(problems, [], "the zoomed card's description must fill its box at every Text Size, with its facts inside the card")


func test_the_shortest_real_description_fills_most_of_its_box() -> void:
	GameState.text_size_scale = 1.0
	var pair: Array = await _opened()
	var sub = pair[1]
	sub.selected_index = 1
	sub._update_tooltip()
	var card := await _zoom_and_settle(sub)
	assert_not_null(card, "CONTROL: the card opened on the shortest description")
	if card:
		var d: Label = card.description_label()
		assert_eq(d.text, str(JobSystem.get_ability(SHORTEST_ID).get("description", "")), "CONTROL: it is the shortest real one")
		var box: Vector2 = card.description_box()
		var px: int = d.get_theme_font_size("font_size")
		var w: float = d.get_theme_font("font").get_multiline_string_size(d.text, HORIZONTAL_ALIGNMENT_LEFT, box.x, px).x
		# The card is wide and short, so a one-liner meets an edge before the other: fill is measured on the edge it meets.
		var fill: float = maxf(w / box.x, _drawn_h(d) / box.y)
		gut.p("[FILL] %d px, %d lines, %.0f x %.0f in %s" % [px, d.get_line_count(), w, _drawn_h(d), str(box)])
		assert_gte(fill, 0.75, "a one-liner must reach an edge of its box (it fills %.0f%%), not sit small in it" % (fill * 100.0))
	pair[0].force_close()


func test_up_down_step_while_zoomed() -> void:
	var pair: Array = await _opened()
	var sub = pair[1]
	sub._input(_action(AbilityZoom.ACTION))
	await get_tree().process_frame
	var before: int = sub.selected_index
	sub._input(_action("ui_down"))
	await get_tree().process_frame
	assert_ne(sub.selected_index, before, "Down steps to the next ability while zoomed")
	assert_true(sub.is_zoomed(), "and the reading view stays zoomed")
	for i in 3:
		await get_tree().process_frame
	var card: AbilityZoomCard = sub.zoom_card()
	assert_not_null(card, "the card stays up while stepping")
	if card:
		assert_eq(card.description_label().text, str(JobSystem.get_ability(SHORTEST_ID).get("description", "")), "and shows the newly highlighted ability")
	pair[0].force_close()


func test_confirm_and_advance_are_inert_while_zoomed() -> void:
	var pair: Array = await _opened()
	var sub = pair[1]
	var root = pair[0]
	var opened: Array = []
	root.item_selected.connect(func(id, _d): opened.append(id))
	sub._input(_action(AbilityZoom.ACTION))
	await get_tree().process_frame
	sub._input(_action("ui_accept"))
	sub._input(_action("battle_advance"))
	await get_tree().process_frame
	assert_null(sub.submenu, "Confirm while zoomed opens no target list")
	assert_eq(opened, [], "and nothing is chosen")
	assert_eq(root._queued_actions.size(), 0, "Advance while zoomed queues nothing")
	root.force_close()


func test_back_unzooms_without_closing() -> void:
	var pair: Array = await _opened()
	var root = pair[0]
	var sub = pair[1]
	sub._input(_action(AbilityZoom.ACTION))
	await get_tree().process_frame
	sub._input(_action("ui_cancel"))
	await get_tree().process_frame
	# A method call on a freed list from a resumed await segfaults (main 23304's stack), so liveness is asserted first.
	assert_true(is_instance_valid(sub), "Back while zoomed must not close the ability list")
	if not is_instance_valid(sub):
		return
	assert_false(sub.is_zoomed(), "Back un-zooms")
	assert_eq(root.submenu, sub, "and the ability list stays open")
	sub._input(_action("ui_cancel"))
	await get_tree().process_frame
	assert_null(root.submenu, "CONTROL: an unzoomed Back closes the list as before")
	root.force_close()


func test_west_zooms_on_the_ability_list_and_repeats_everywhere_else() -> void:
	var scene = preload("res://test/unit/helpers/battle_scene_fixture.gd").build(ProbeScene)
	add_child_autofree(scene)
	await get_tree().process_frame
	var pair: Array = await _opened()
	var root = pair[0]
	scene.active_win98_menu = root
	var west := InputEventJoypadButton.new()
	west.button_index = JOY_BUTTON_X
	west.pressed = true
	assert_true(scene.ability_list_open(), "CONTROL: the ability list is open")
	scene._input(west)
	assert_eq(scene.repeats, 0, "west on the ability list must not Repeat last turn")
	root.submenu.queue_free()
	root.submenu = null
	assert_false(root.is_ability_list(), "a command menu holding quick-slot ability rows is not the ability list")
	assert_false(scene.ability_list_open(), "CONTROL: back on the command menu")
	scene._input(west)
	assert_eq(scene.repeats, 1, "CONTROL: west on the command menu still Repeats")
	scene.active_win98_menu = null
	root.force_close()


func test_the_chip_names_the_derived_button() -> void:
	var pair: Array = await _opened()
	var sub = pair[1]
	sub._update_tooltip()
	var chip := sub._tooltip_label.get_node_or_null("ZoomChip") as Label
	assert_not_null(chip, "the ability list's description carries the zoom chip")
	if chip:
		assert_eq(chip.text, "%s: Zoom" % AbilityZoom.hint(), "named through the derived hint, never a typed letter")
	pair[0].force_close()


## The card's floor and Back hint read at the list tooltip's size, which never draws below the body's step (the 1x step at nominal 10 was 14 px).
func test_the_unzoomed_size_is_the_tooltips_and_reads_at_the_body_step() -> void:
	assert_eq(AbilityZoomCard.unzoomed_px(), TextScale.scaled(Win98Menu.description_px()), "the floor is the list tooltip's own size")
	assert_gte(UiFont.scale_for(AbilityZoomCard.unzoomed_px()), UiFont.scale_for(TextScale.scaled(UiFont.body_px())),
		"the unzoomed %d px draws a smaller step than the body's %d px" % [AbilityZoomCard.unzoomed_px(), UiFont.body_px()])


## The menu's small print (the Zoom chip, the AP count, each ability's cost) draws at least the body's step.
func test_the_menus_small_print_reads_at_the_body_step() -> void:
	var pair: Array = await _opened()
	var sub = pair[1]
	sub._update_tooltip()
	var body_step: int = UiFont.scale_for(TextScale.scaled(UiFont.body_px()))
	var chip := sub._tooltip_label.get_node_or_null("ZoomChip") as Label
	assert_not_null(chip, "CONTROL: the zoom chip is built")
	if chip:
		assert_gte(UiFont.scale_for(chip.get_theme_font_size("font_size")), body_step, "the zoom chip draws below the body's step")
	assert_gte(UiFont.scale_for(sub._cost_label_font_size()), body_step, "an ability's cost draws below the body's step")
	var ap: Label = pair[0]._ap_label
	if ap != null:
		assert_gte(UiFont.scale_for(ap.get_theme_font_size("font_size")), body_step, "the AP count draws below the body's step")
	pair[0].force_close()
