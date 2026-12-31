extends GutTest

## The companion's field-menu tip (struktured t366u): shown only once he walks with the party and the tips are on,
## seated clear of every menu row, a different line each open, and gone with the menu.

const FLAG := CompanionData.FLAG_WITH_PARTY
const MENU := "res://src/ui/OverworldMenu.gd"
const SETTINGS := "res://src/ui/SettingsMenu.gd"
const SETTINGS_PATH := "user://settings.json"
const BS := preload("res://src/battle/BattleScene.gd")

var _held_flags: Dictionary = {}
var _held_tips := true
var _held_rng: RandomNumberGenerator = null
var _backup: PackedByteArray = PackedByteArray()
var _had_file := false
var _saved_speed_index := 0
var _saved_default_speed: float = 0.0


func before_each() -> void:
	_held_flags = GameState.story_flags.duplicate(true)
	_held_tips = bool(GameState.companion_menu_tips)
	_held_rng = CompanionMenuPopup.rng
	_backup = FileAccess.get_file_as_bytes(SETTINGS_PATH)
	_had_file = not _backup.is_empty()
	_saved_speed_index = BS._battle_speed_index
	_saved_default_speed = GameState.default_battle_speed
	GameState.story_flags.erase(FLAG)
	GameState.companion_menu_tips = true
	CompanionMenuPopup.rng = _rng()
	CompanionMenuPopup.reset_rotation()


func after_each() -> void:
	for a in ["ui_cancel", "ui_accept", "ui_left", "ui_right"]:
		Input.action_release(a)
	GameState.story_flags = _held_flags
	GameState.companion_menu_tips = _held_tips
	CompanionMenuPopup.rng = _held_rng
	CompanionMenuPopup.reset_rotation()
	if _had_file:
		if FileAccess.get_file_as_bytes(SETTINGS_PATH) != _backup:
			var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
			if f != null:
				f.store_buffer(_backup)
				f.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)
	BS._battle_speed_index = _saved_speed_index
	GameState.default_battle_speed = _saved_default_speed


func _rng(seed_value: int = 11) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## A field menu as GameLoop builds it, with its deferred build done.
func _open_menu() -> Node:
	var menu = load(MENU).new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(menu)
	menu.setup([])
	for i in 3:
		await get_tree().process_frame
	return menu


func _popups_under(root: Node) -> Array:
	var out: Array = []
	for c in root.get_children():
		if c is CompanionMenuPopup:
			out.append(c)
	return out


## True once `node` is freed, within a bound.
func _freed_within(node: Node, frames: int = 120) -> bool:
	for i in frames:
		if not is_instance_valid(node):
			return true
		await get_tree().process_frame
	return not is_instance_valid(node)


## Every pool one line long, so each topic has exactly one answer.
func _fixed_context() -> Dictionary:
	return {
		"lines": {
			"objective_prefix": ["Our quest:"],
			"area_prefix": ["Behold."],
			"enemy_prefix": ["The vermin:"],
			"rules_tips": ["Put the important rule on top."],
		},
		"map_id": "overworld",
		"area_name": "the Overworld",
		"pool": ["slime"],
		"objective": "Reach the cave",
		"party_jobs": [],
		"rng": _rng(),
	}


func _answer(ctx: Dictionary, topic: String) -> String:
	for t in CompanionAsk.get_topics(ctx):
		if str(t["id"]) == topic:
			return str(t["answer"])
	return ""


func _write_settings(extra: Dictionary) -> void:
	var body := {
		"speed_scale_v2": true,
		"speed_scale_v3": true,
		"speed_scale_v4": true,
		"battle_speed_index": _saved_speed_index,
		"default_battle_speed": _saved_default_speed,
	}
	for key in extra.keys():
		body[key] = extra[key]
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	assert_not_null(f, "the fixture write must succeed")
	if f == null:
		return
	f.store_string(JSON.stringify(body))
	f.close()


func test_no_popup_before_he_joins() -> void:
	var menu = await _open_menu()
	assert_gt(menu._menu_labels.size(), 5, "PRECONDITION: the menu built its rows")
	assert_false(CompanionMenuPopup.enabled(), "no companion, no tips")
	assert_eq(_popups_under(menu).size(), 0, "the menu opens without him")
	assert_eq(CompanionMenuPopup.last_line(), "", "and no line was drawn for a popup nobody saw")


func test_it_appears_on_open_and_leaves_on_close() -> void:
	GameState.set_story_flag(FLAG, true)
	var menu = await _open_menu()
	var found := _popups_under(menu)
	assert_eq(found.size(), 1, "with the party, the menu opens with his tip")
	if found.is_empty():
		return
	var popup: CompanionMenuPopup = found[0]
	assert_true(popup.is_visible_in_tree(), "it is on screen")
	assert_ne(popup.shown_text().strip_edges(), "", "he says something")
	assert_eq(popup._text_label.text, popup.shown_text(), "the bubble carries that line")
	assert_eq(popup._name_label.text, CompanionData.DISPLAY_NAME, "the speaker is named from CompanionData")
	assert_not_null(popup._figure.texture, "his figure has art")
	var face: Font = UiFont.display()
	assert_not_null(face, "PRECONDITION: the UI face is installed")
	assert_eq(UiFont.of(popup._text_label), face, "the line is drawn in the UI face, not a fallback")
	assert_eq(UiFont.of(popup._name_label), face, "and so is his name")
	menu._close_menu()
	assert_true(popup.is_dismissing(), "closing the menu sends him off")
	assert_ne(popup.get_parent(), menu, "on a layer of his own, so the freed menu does not cut the exit")
	var exit_layer: Node = popup.get_parent()
	assert_true(await _freed_within(popup), "he frees himself when the exit is done")
	await get_tree().process_frame
	assert_false(is_instance_valid(exit_layer), "and the exit layer goes with him")


## The pixel face snaps to whole steps: 13 px and under draw at 1x (~7 px tall), so his name and line ask for the body step.
func test_his_name_and_line_are_read_at_the_body_step_at_100_percent() -> void:
	assert_eq(UiFont.scale_for(UiFont.body_px() - 1), 1, "control: one under the body step no longer draws at 1x, so this arm judges nothing")
	assert_eq(UiFont.scale_for(UiFont.body_px()), 2, "control: the body step no longer draws at 2x")
	var gs = get_tree().root.get_node_or_null("GameState")
	assert_true(gs != null and "text_size_scale" in gs, "PRECONDITION: GameState carries the Text Size")
	if gs == null or not ("text_size_scale" in gs):
		return
	var held: float = float(gs.text_size_scale)
	gs.text_size_scale = 1.0
	GameState.set_story_flag(FLAG, true)
	var menu = await _open_menu()
	var found := _popups_under(menu)
	gs.text_size_scale = held
	assert_eq(found.size(), 1, "PRECONDITION: the tip is up")
	if found.is_empty():
		return
	var popup: CompanionMenuPopup = found[0]
	for label in [popup._name_label, popup._text_label]:
		var px: int = (label as Label).get_theme_font_size("font_size")
		assert_gte(UiFont.scale_for(px), 2, "at 100%% his %s asks for %d px, which draws at the ~7 px step" % [label.name, px])


func test_the_card_covers_no_menu_item() -> void:
	GameState.set_story_flag(FLAG, true)
	var menu = await _open_menu()
	var found := _popups_under(menu)
	assert_eq(found.size(), 1, "PRECONDITION: the tip is up")
	if found.is_empty():
		return
	var popup: CompanionMenuPopup = found[0]
	var card := popup.card_rect()
	assert_true(card.has_area(), "PRECONDITION: the card has a size")
	assert_gt(menu._menu_labels.size(), 5, "PRECONDITION: there are rows to avoid")
	for item in menu._menu_labels:
		var row: Rect2 = (item as Control).get_global_rect()
		assert_false(card.intersects(row), "the card %s must not cover the row at %s" % [card, row])
	for other in menu.companion_popup_keep_out():
		assert_false(card.intersects(other), "the card %s must not cover %s" % [card, other])
	assert_true(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size).encloses(card), "and it sits on screen: %s" % card)
	var bubble: Control = popup._card.get_node("Bubble")
	var line: Label = popup._text_label
	var need: float = UiFont.of(line).get_multiline_string_size(line.text, HORIZONTAL_ALIGNMENT_LEFT, line.size.x,
		line.get_theme_font_size("font_size"), -1, WorldToast.BREAK_FLAGS).y
	assert_lte(line.position.y + need, bubble.size.y, "the wrapped line fits inside its bubble")


func test_a_taken_corner_is_passed_over() -> void:
	var bounds := Rect2(100, 50, 600, 500)
	var card := Vector2(200, 100)
	var free: Dictionary = CompanionMenuPopup.pick_corner(card, bounds, [], 10.0)
	assert_eq(str(free["corner"]), "bottom_right", "an empty panel seats him bottom-right")
	assert_eq(free["rect"], Rect2(490, 440, 200, 100), "inside the margin")
	var blocked: Dictionary = CompanionMenuPopup.pick_corner(card, bounds, [Rect2(650, 500, 20, 20)], 10.0)
	assert_eq(str(blocked["corner"]), "top_right", "a row in that corner moves him to the next one")
	assert_false((blocked["rect"] as Rect2).intersects(Rect2(650, 500, 20, 20)), "which is clear of it")
	var full: Dictionary = CompanionMenuPopup.pick_corner(card, bounds, [bounds], 10.0)
	assert_false(bool(full["ok"]), "no free corner, no seat")
	var tight: Dictionary = CompanionMenuPopup.pick_corner(Vector2(700, 100), bounds, [], 10.0)
	assert_false(bool(tight["ok"]), "a card wider than the panel is not seated either")


func test_a_menu_with_no_free_corner_shows_nothing() -> void:
	var popup := CompanionMenuPopup.new()
	add_child_autofree(popup)
	var bounds := Rect2(0, 0, 640, 400)
	assert_false(popup.present("A line.", bounds, [bounds]), "every corner taken: he stays away")
	assert_false(popup.visible, "and draws nothing")
	assert_null(popup._card, "no card was built")


func test_consecutive_opens_never_repeat_a_line() -> void:
	GameState.set_story_flag(FLAG, true)
	var spoken: Array = []
	for i in 3:
		var menu = await _open_menu()
		var found := _popups_under(menu)
		assert_eq(found.size(), 1, "PRECONDITION: open %d shows the tip" % i)
		if found.is_empty():
			return
		spoken.append((found[0] as CompanionMenuPopup).shown_text())
		menu._release_companion_popup(false)
	for i in 12:
		spoken.append(CompanionMenuPopup.next_suggestion({"map_id": "overworld", "pool": ["slime", "bat"]}))
	for i in range(1, spoken.size()):
		assert_ne(spoken[i], "", "open %d says something" % i)
		assert_ne(spoken[i], spoken[i - 1], "open %d repeats the line before it" % i)


## .947 gate red: a pool leaked from earlier tests made the enemies line too long for any corner, and he went silent.
func test_a_line_too_long_for_any_corner_hands_the_open_to_the_next_topic() -> void:
	var held_pool: Array[String] = EncounterSystem.current_enemy_pool.duplicate()
	var long_pool: Array[String] = []
	for id in CompanionAsk._read_dict("res://data/monsters.json").keys():
		long_pool.append(str(id))
	EncounterSystem.current_enemy_pool = long_pool
	GameState.set_story_flag(FLAG, true)
	var enemies := ""
	for t in CompanionAsk.get_topics({}):
		if str(t["id"]) == CompanionAsk.TOPIC_ENEMIES:
			enemies = str(t["answer"]).strip_edges()
	var first = await _open_menu()
	first._release_companion_popup(false)
	var probe := CompanionMenuPopup.new()
	first.add_child(probe)
	var fits: bool = probe.present(enemies, first._menu_panel.get_global_rect(), first.companion_popup_keep_out())
	assert_ne(enemies, "", "PRECONDITION: the live pool gives an enemies line")
	assert_false(fits, "CONTROL: the enemies line for this pool fits no free corner (%d chars)" % enemies.length())
	CompanionMenuPopup.reset_rotation()
	var shown := 0
	for i in CompanionMenuPopup.SUGGEST_TOPICS.size():
		var menu = await _open_menu()
		var found := _popups_under(menu)
		if found.size() == 1 and (found[0] as CompanionMenuPopup).visible and (found[0] as CompanionMenuPopup).shown_text() != "":
			shown += 1
		menu._release_companion_popup(false)
	EncounterSystem.current_enemy_pool = held_pool
	assert_eq(shown, CompanionMenuPopup.SUGGEST_TOPICS.size(), "every open shows a tip, even the one whose topic is too long to seat")


func test_the_topic_rotates_and_a_repeat_is_skipped() -> void:
	var ctx := _fixed_context()
	var where := _answer(ctx, CompanionAsk.TOPIC_WHERE_NEXT)
	var area := _answer(ctx, CompanionAsk.TOPIC_THIS_AREA)
	assert_ne(where, area, "PRECONDITION: the two topics answer differently")
	assert_true(where.contains("Reach the cave"), "PRECONDITION: the first topic is the objective: %s" % where)
	CompanionMenuPopup.reset_rotation()
	assert_eq(CompanionMenuPopup.next_suggestion(ctx), where, "CONTROL: the first open asks where next")
	assert_eq(CompanionMenuPopup.next_suggestion(ctx), area, "the second open moves to the next topic")
	CompanionMenuPopup.reset_rotation()
	CompanionMenuPopup._last_line = where
	assert_eq(CompanionMenuPopup.next_suggestion(ctx), area, "a line he just spoke is skipped for the next topic's")
	var seen: Dictionary = {}
	CompanionMenuPopup.reset_rotation()
	for i in CompanionMenuPopup.SUGGEST_TOPICS.size():
		seen[CompanionMenuPopup.next_suggestion(ctx)] = true
	assert_eq(seen.size(), CompanionMenuPopup.SUGGEST_TOPICS.size(), "four opens visit all four topics")
	assert_false(CompanionMenuPopup.SUGGEST_TOPICS.has(CompanionAsk.TOPIC_ABOUT_YOU), "lore is for asking, not for tips")


func test_the_setting_off_means_no_popup() -> void:
	GameState.set_story_flag(FLAG, true)
	GameState.companion_menu_tips = false
	var menu = await _open_menu()
	assert_gt(menu._menu_labels.size(), 5, "PRECONDITION: the menu built its rows")
	assert_eq(_popups_under(menu).size(), 0, "tips off: the menu opens without him")
	GameState.companion_menu_tips = true
	var again = await _open_menu()
	assert_eq(_popups_under(again).size(), 1, "CONTROL: tips on, same save, he is there")


func test_an_old_settings_file_gets_the_tips_and_a_choice_survives() -> void:
	GameState.companion_menu_tips = false
	_write_settings({})
	SaveSystem.load_settings()
	assert_true(GameState.companion_menu_tips, "a settings file with no key loads as ON")
	_write_settings({"companion_menu_tips": false})
	SaveSystem.load_settings()
	assert_false(GameState.companion_menu_tips, "an explicit false stays off")
	SaveSystem.save_settings()
	GameState.companion_menu_tips = true
	SaveSystem.load_settings()
	assert_false(GameState.companion_menu_tips, "saving Off comes back Off")
	GameState.companion_menu_tips = true
	SaveSystem.save_settings()
	GameState.companion_menu_tips = false
	SaveSystem.load_settings()
	assert_true(GameState.companion_menu_tips, "saving On comes back On")


func _confirm(menu) -> void:
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	menu._input(accept)


func _settings_row(menu, id: String) -> int:
	for i in menu._settings_items.size():
		if str(menu._settings_items[i].get("id", "")) == id:
			return i
	return -1


func test_the_settings_row_toggles_it_once_he_has_joined() -> void:
	var before = load(SETTINGS).new()
	add_child_autofree(before)
	await get_tree().process_frame
	assert_gt(before._settings_items.size(), 5, "PRECONDITION: Settings built its rows")
	assert_eq(_settings_row(before, "companion_menu_tips"), -1, "no row for a companion the player has not met")
	GameState.set_story_flag(FLAG, true)
	var menu = load(SETTINGS).new()
	add_child_autofree(menu)
	await get_tree().process_frame
	var idx := _settings_row(menu, "companion_menu_tips")
	assert_gt(idx, -1, "with the party, Settings offers the tips row")
	if idx < 0:
		return
	assert_true(menu.companion_menu_tips, "it starts on")
	menu.selected_index = idx
	_confirm(menu)
	assert_false(menu.companion_menu_tips, "Confirm turns it off")
	assert_false(GameState.companion_menu_tips, "and writes the choice onto GameState")
	_confirm(menu)
	assert_true(GameState.companion_menu_tips, "and back on")


func test_a_submenu_hides_him_and_a_rebuild_keeps_one() -> void:
	GameState.set_story_flag(FLAG, true)
	var menu = await _open_menu()
	var found := _popups_under(menu)
	assert_eq(found.size(), 1, "PRECONDITION: the tip is up")
	if found.is_empty():
		return
	var popup: CompanionMenuPopup = found[0]
	var line := popup.shown_text()
	menu._handle_menu_action("companion_ask")
	assert_false(popup.visible, "a submenu hides him with the rest of the menu")
	menu._on_submenu_closed()
	assert_true(popup.visible, "and he is back when it closes")
	menu._ui_built = false
	menu._build_ui()
	await get_tree().process_frame
	assert_eq(_popups_under(menu), [popup], "a rebuild keeps the one popup")
	assert_eq(menu.get_child(menu.get_child_count() - 1), popup, "above the rebuilt panels")
	assert_eq(popup.shown_text(), line, "still saying the same line")


func test_the_menu_dying_mid_slide_takes_him_cleanly() -> void:
	GameState.set_story_flag(FLAG, true)
	var menu = load(MENU).new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(menu)
	menu.setup([])
	await get_tree().process_frame
	await get_tree().process_frame
	var found := _popups_under(menu)
	assert_eq(found.size(), 1, "PRECONDITION: the tip is sliding in")
	if found.is_empty():
		menu.free()
		return
	var popup: CompanionMenuPopup = found[0]
	assert_true(popup._slide != null and popup._slide.is_running(), "PRECONDITION: the slide is still running")
	menu.free()
	assert_false(is_instance_valid(popup), "freed with the menu, mid-tween")
	await get_tree().process_frame
	assert_eq(get_tree().root.get_node_or_null("CompanionMenuPopupExit"), null, "and no exit layer was left behind")


func test_closing_mid_slide_still_ends_in_a_free() -> void:
	GameState.set_story_flag(FLAG, true)
	var menu = load(MENU).new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(menu)
	menu.setup([])
	await get_tree().process_frame
	await get_tree().process_frame
	var found := _popups_under(menu)
	assert_eq(found.size(), 1, "PRECONDITION: the tip is sliding in")
	if found.is_empty():
		return
	var popup: CompanionMenuPopup = found[0]
	menu._close_menu()
	popup.dismiss()
	popup.dismiss_detached()
	assert_true(popup.is_dismissing(), "a second and third dismissal change nothing")
	assert_true(await _freed_within(popup), "he still frees himself")
