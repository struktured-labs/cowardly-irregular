extends GutTest

## struktured 2026-12-23: the left log box was "pathetically small and the text wraps"; "build the log strip along the bottom". One event, one line;
## two lines above the hint bar while he chooses, three in its place while attacks play. Only events: what is being selected stays in the full log.

const SCREEN := Vector2(1280, 720)
const LONG := "[color=red]Cave Rat King[/color] calls on every rat in the castle at once and they arrive in [color=yellow]alphabetical order[/color], which takes a while and costs the party dearly, one bite at a time, all the way down the line"

var _scene: Control
var _saved_scale: float
var _menu_open := false


func before_each() -> void:
	_saved_scale = float(GameState.text_size_scale)
	GameState.text_size_scale = 1.0
	_scene = load("res://src/battle/BattleScene.tscn").instantiate()
	_scene.managed_by_game_loop = true
	add_child_autofree(_scene)
	await get_tree().process_frame
	await get_tree().process_frame
	_menu_open = false
	_strip().is_choosing = func() -> bool: return _menu_open
	_strip()._events.clear()  # the fight that opened with the scene has already spoken


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _strip() -> BattleLogStrip:
	return _scene._log_strip


func _state(choosing: bool) -> void:
	_menu_open = choosing
	if not choosing:
		_strip()._menu_seen_msec = -100000
		_strip()._hands_off = false
	_strip().refresh()


func _hint() -> Control:
	return _scene.get_node("UI/InputHintBar") as Control


func test_three_lines_while_attacks_play_and_two_above_the_hints_while_choosing() -> void:
	for i in 5:
		_scene.log_message("Rogue attacks for %d damage!" % i)
	_state(false)
	assert_eq(_strip().shown_lines(), ["Rogue attacks for 2 damage!", "Rogue attacks for 3 damage!", "Rogue attacks for 4 damage!"], "the last three, newest at the bottom")
	assert_eq(_hint().modulate.a, 0.0, "the hint bar steps aside while attacks play")
	_state(true)
	assert_eq(_strip().shown_lines(), ["Rogue attacks for 3 damage!", "Rogue attacks for 4 damage!"], "two while he chooses")
	assert_eq(_hint().modulate.a, 1.0, "and the hint bar is back")


func test_the_newest_line_is_the_brightest() -> void:
	for i in 3:
		_scene.log_message("hit %d" % i)
	_state(false)
	var rows: Array = _strip()._rows
	assert_eq(rows[2].modulate.a, 1.0, "newest at full strength")
	assert_lt(rows[1].modulate.a, rows[2].modulate.a, "one older is dimmer")
	assert_lt(rows[0].modulate.a, rows[1].modulate.a, "and the oldest dimmest")


func test_what_is_being_selected_stays_out_but_is_kept() -> void:
	_scene.log_message("Goblin attacks Fighter for 12 damage!")
	var fighter := Combatant.new()
	fighter.initialize({"name": "Fighter", "max_hp": 90, "max_mp": 30, "attack": 10, "defense": 10, "magic": 5, "speed": 8})
	add_child_autofree(fighter)
	_scene._on_round_ended(1)
	_scene._on_execution_phase_started()
	_state(false)
	assert_eq(_strip().shown_lines(), ["Goblin attacks Fighter for 12 damage!"], "a phase or round marker does not push the hit out")
	assert_true("\n".join(_scene._log_history).contains("Execution Phase"), "CONTROL: the marker is in the full log")
	assert_true("\n".join(_scene._log_history).contains("Round 1 complete"), "CONTROL: so is the round's end")


func test_speech_with_a_bubble_stays_out() -> void:
	_scene.log_message("Goblin attacks Fighter for 12 damage!")
	var mage := Combatant.new()
	mage.initialize({"name": "Vex", "max_hp": 40, "max_mp": 30, "attack": 5, "defense": 5, "magic": 10, "speed": 8})
	add_child_autofree(mage)
	BattleManager._emit_party_line(mage, "Calculating. Calculating. Right.")
	_state(false)
	assert_eq(_strip().shown_lines(), ["Goblin attacks Fighter for 12 damage!"], "her bubble says it")
	assert_true("\n".join(_scene._log_history).contains("Calculating"), "CONTROL: the full log keeps it")
	assert_false(BattleManager.log_line_is_speech, "and the next line is an event again")


func test_a_battle_manager_message_is_an_event() -> void:
	BattleManager.battle_log_message.emit("[color=yellow]Cleric uses Cure![/color] Fighter recovers 28 HP.")
	_state(false)
	assert_eq(_strip().shown_lines(), ["Cleric uses Cure! Fighter recovers 28 HP."])


func test_a_long_line_is_cut_never_wrapped() -> void:
	for s in [0.8, 1.0, 1.25, 1.5, 2.0]:
		GameState.text_size_scale = s
		_scene.log_message(LONG)
		_scene._fit_input_hint_bar()
		_state(false)
		var row: RichTextLabel = _strip()._rows.filter(func(r): return r.visible and r.text != "").back()
		var font: Font = row.get_theme_font("normal_font")
		var shown := BattleLogStrip.plain(row.text)
		assert_true(shown.ends_with("…"), "CONTROL: at %.2f the line is too long and is cut" % s)
		assert_lte(font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(BattleLogStrip.BASE_PX)).x, _strip().size.x - 20.0, "at %.2f it fits the strip" % s)
		assert_eq(row.get_line_count(), 1, "at %.2f one event is one line" % s)


func test_a_cut_line_keeps_its_colours_closed() -> void:
	var font: Font = _strip()._rows[0].get_theme_font("normal_font")
	var cut := BattleLogStrip.fit_line(LONG, font, 16, 260.0)
	assert_eq(cut.count("[color="), cut.count("[/color]"), "every colour opened is closed: %s" % cut)
	assert_eq(BattleLogStrip.fit_line("[color=red]Hi[/color]", font, 16, 260.0), "[color=red]Hi[/color]", "a line that fits is untouched")


func test_it_stays_between_the_panels_and_on_the_screen_at_every_text_size() -> void:
	for s in [0.8, 1.0, 1.25, 1.5, 2.0]:
		GameState.text_size_scale = s
		_scene.log_message("hit")
		_scene._fit_input_hint_bar()
		await get_tree().process_frame
		for choosing in [true, false]:
			_state(choosing)
			var r := _strip().get_global_rect()
			var screen: Vector2 = _scene.get_viewport_rect().size
			assert_gte(r.position.x, BattleUIManager.LEFT_COLUMN_RIGHT, "%.2f: right of the enemy column" % s)
			assert_lte(r.end.x, (_scene.get_node("UI/PartyStatusPanel") as Control).get_global_rect().position.x, "%.2f: left of the party" % s)
			assert_lte(r.end.y, screen.y, "%.2f: on screen" % s)
			assert_gt(r.position.y, screen.y * 0.75, "%.2f: in the bottom quarter" % s)
			if choosing:
				assert_lte(r.end.y, _hint().get_global_rect().position.y, "%.2f: above the hint bar while choosing" % s)


func test_the_turn_order_sits_under_the_enemy_list() -> void:
	_scene._ui_manager.update_turn_info()
	_scene._reposition_battle_log_panel_now()
	var enemies := _scene.get_node("UI/EnemyStatusPanel") as Control
	assert_false((_scene.get_node("UI/BattleLogPanel") as Control).visible, "the old box is gone")
	var card: Control = _scene._ui_manager._ctb_panel
	if card == null:
		pending("no turn-order card in a bare scene")
		return
	assert_almost_eq(card.offset_top + _scene.get_viewport_rect().size.y, enemies.position.y + enemies.size.y + _scene.LOG_PANEL_GAP, 1.0, "the card moved up under the enemies")


func test_turbo_and_the_grind_console_show_no_strip() -> void:
	_scene.log_message("hit")
	_state(false)
	assert_true(_strip().visible, "CONTROL: a played fight shows it")
	_scene.turbo_mode = true
	_state(false)
	assert_false(_strip().visible, "turbo has none")
	assert_eq(_hint().modulate.a, 1.0, "and gives the hint bar back")
	_scene.turbo_mode = false
	_scene.enable_autogrind_console()
	_scene._reposition_battle_log_panel_now()
	_state(false)
	assert_false(_strip().visible, "nor has the grind console")
	assert_true((_scene.get_node("UI/BattleLogPanel") as Control).visible, "which keeps its own frame")


func test_many_lines_in_one_frame_are_drawn_once() -> void:
	_state(false)
	var before := _strip().shown_lines()
	for i in 12:
		_scene.log_message("hit %d" % i)
	assert_eq(_strip().shown_lines(), before, "nothing is rebuilt per line")
	_strip().refresh()
	assert_eq(_strip().shown_lines(), ["hit 9", "hit 10", "hit 11"], "one rebuild at the frame's end")


## cowir-battle's catch: with everyone on Auto no menu ever opens, and the hint bar is where he reads how to stop it.
func test_an_autobattled_fight_keeps_the_hint_bar() -> void:
	_scene.log_message("hit")
	_menu_open = false
	_strip()._menu_seen_msec = -100000  # not the grace after a menu, which would keep the bar too
	_strip().selection_started()
	_strip().execution_started()
	_strip().refresh()
	assert_eq(_hint().modulate.a, 1.0, "no menu opened this round, so the hints stay")
	assert_lte(_strip().get_global_rect().end.y, _hint().get_global_rect().position.y, "with the strip above them")
	_strip().selection_started()
	_menu_open = true
	_strip().refresh()
	_menu_open = false
	_strip().execution_started()
	_strip()._menu_seen_msec = -100000
	_strip().refresh()
	assert_eq(_hint().modulate.a, 0.0, "CONTROL: a round he chose himself hides them while the attacks play")


func test_the_real_phase_handlers_drive_it() -> void:
	_scene.log_message("hit")
	_strip()._menu_this_round = true
	_scene._on_execution_phase_started()
	assert_false(_strip()._hands_off, "a round with a menu is his")
	_scene._on_selection_phase_started()
	_scene._on_execution_phase_started()
	assert_true(_strip()._hands_off, "a round without one is autobattle's")


func test_a_name_the_strip_would_cover_moves_up_and_back() -> void:
	_scene.log_message("hit")
	_state(false)
	var enemy := AnimatedSprite2D.new()
	enemy.scale = Vector2(2, 2)
	_scene.add_child(enemy)
	var plate := Panel.new()
	plate.name = "NamePlate"
	plate.size = Vector2(40, 10)
	enemy.add_child(plate)
	var strip := _strip().get_global_rect()
	plate.global_position = strip.position + Vector2(20, -8)
	var home: float = plate.position.y
	_scene._lift_name_above_strip(enemy, null, plate, plate)
	assert_lte(plate.global_position.y + 20.0, strip.position.y, "the name ends above the strip")
	var lifted: float = plate.position.y
	_scene._lift_name_above_strip(enemy, null, plate, plate)
	assert_eq(plate.position.y, lifted, "and holds still there")
	_strip().visible = false
	_scene._lift_name_above_strip(enemy, null, plate, plate)
	assert_almost_eq(plate.position.y, home, 0.01, "with no strip it goes home")


## Kept clear of the strip at 200%, the menu came down to one row and stood on the hero's feet (the .933 sweep).
func test_a_menu_gets_the_strips_room_at_large_text_only() -> void:
	_scene.log_message("hit")
	_state(true)
	assert_true(_strip().visible, "CONTROL: the strip is up")
	assert_almost_eq(_scene.menu_floor_y(), _strip().rect_for(true).position.y - 4.0, 0.5, "at 100% the menu ends above the strip")
	GameState.text_size_scale = 2.0
	assert_almost_eq(_scene.menu_floor_y(), _hint().get_global_rect().position.y - 4.0, 0.5, "at 200% it may use the strip's room, never the hint bar's")


func test_the_strip_fades_under_a_menu_and_comes_back() -> void:
	_scene.log_message("hit")
	_state(true)
	var strip := _strip().get_global_rect()
	_strip().yield_to([Rect2(strip.position - Vector2(0, 200), Vector2(100, 190))])
	assert_eq(_strip().modulate.a, 1.0, "a menu that ends above it leaves it alone")
	_strip().yield_to([Rect2(strip.position - Vector2(0, 200), Vector2(100, 210))])
	assert_eq(_strip().modulate.a, 0.0, "one that lies over it hides its line")
	_scene._hide_name_plates_under_menus()
	assert_eq(_strip().modulate.a, 1.0, "with no menu open the scene brings it back")


func test_no_name_is_drawn_across_the_open_full_log() -> void:
	var enemy := AnimatedSprite2D.new()
	_scene.add_child(enemy)
	enemy.position = Vector2(230, 330)  # left of every command menu, so only the log can hide it
	_scene._command_menu.close_win98_menu()
	for bubble in _scene.get_children().filter(func(c): return c is BattleSpeechBubble):
		bubble.free()
	var plate := Panel.new()
	plate.name = "NamePlate"
	plate.size = Vector2(40, 10)
	enemy.add_child(plate)
	_scene.enemy_sprite_nodes.append(enemy)
	_scene._hide_name_plates_under_menus()
	assert_eq(plate.self_modulate.a, 1.0, "CONTROL: it shows during the fight")
	_scene._toggle_log_overlay()
	_scene._hide_name_plates_under_menus()
	assert_eq(plate.self_modulate.a, 0.0, "gone while the full log is open")
	_scene._toggle_log_overlay()
	_scene._hide_name_plates_under_menus()
	assert_eq(plate.self_modulate.a, 1.0, "and back once it closes")
	_scene.enemy_sprite_nodes.erase(enemy)


## cowir-deploy's catch in the 200% shot: "Rogue attacks Slime for 38 damage! C…".
func test_a_critical_is_still_read_at_the_largest_text() -> void:
	GameState.text_size_scale = 2.0
	_scene._fit_input_hint_bar()
	_scene.log_message("Rogue attacks [color=red]Slime[/color] for [color=yellow]38[/color] damage! [color=orange]CRITICAL![/color]")
	_state(false)
	assert_eq(_strip().shown_lines().back(), "Rogue attacks Slime for 38 damage! CRITICAL!", "the whole line shows")
	var px: int = _strip()._rows[1].get_theme_font_size("normal_font_size")
	assert_gte(px, int(TextScale.scaled(BattleLogStrip.BASE_PX) * 0.75), "and stays large (%d px)" % px)
	assert_eq(BattleLogStrip.px_for(LONG, _strip()._font(), 32, 700.0), 32, "a line that would not fit even so keeps its size and is cut")


func test_the_short_form_keeps_who_whom_the_number_and_the_crit() -> void:
	var hit := "[color=white]%s[/color] attacks [color=%s]%s[/color] for [color=yellow]%d[/color] damage!%s" % ["Rogue", "red", "Slime", 38, " [color=orange]CRITICAL![/color]"]
	assert_eq(BattleLogStrip.plain(BattleLogStrip.short_form(hit)), "Rogue → Slime 38 CRIT")
	assert_eq(BattleLogStrip.plain(BattleLogStrip.short_form("  → Cave Rat King takes 41 fire damage! (terrain 1.20x weather 1.00x)")).strip_edges(), "→ Cave Rat King takes 41 fire")
	assert_eq(BattleLogStrip.short_form("Cleric uses Cure! Fighter recovers 28 HP."), "Cleric uses Cure! Fighter recovers 28 HP.", "a line of another kind is left alone")
	assert_true(FileAccess.get_file_as_string("res://src/battle/BattleManager.gd").contains("[/color] attacks [color=%s]%s[/color] for [color=yellow]%d[/color] damage!%s"), "CONTROL: that is still how the fight words a hit")
	GameState.text_size_scale = 2.0
	_scene._fit_input_hint_bar()
	var longest := ""
	for row in (JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json")) as Dictionary).values():
		if row is Dictionary and str(row.get("name", "")).length() > longest.length():
			longest = str(row["name"])
	assert_gt(longest.length(), 15, "CONTROL: the catalog's longest name is a long one: %s" % longest)
	_scene.log_message(hit.replace("Slime", longest).replace("38", "9999"))
	_state(false)
	var shown: String = _strip().shown_lines().back()
	assert_true(shown.contains("9999") and (shown.ends_with("CRIT") or shown.ends_with("CRITICAL!")), "the longest enemy name still leaves the number and the crit: %s" % shown)


## struktured: "concerned the bard might lose real estate".
func test_every_formation_stands_above_the_strip_with_its_shape_kept() -> void:
	var aura := load("res://src/battle/AdvanceAura.gd")
	assert_eq(_scene.party_sprite_nodes.size(), 5, "CONTROL: a party of five stands on the field")
	var closed_up := 0
	for f in _scene.PartyFormation.size():
		_scene.current_formation = f
		_scene._place_party(false)
		var top: float = _strip().highest_top()
		var slots: Array = range(5).map(func(i): return _scene._party_slot(i).y)
		var homes: Array = range(5).map(func(i): return _scene._party_home(i).y)
		for i in 5:
			var feet: float = homes[i] + aura.figure_rect_in_sprite(_scene.party_sprite_nodes[i], &"idle").end.y
			assert_lte(feet, top, "formation %d: member %d stands above the strip (%.0f, strip %.0f)" % [f, i, feet, top])
			assert_eq(_scene._party_base_positions[i].y, homes[i], "formation %d: member %d returns to that same spot" % [f, i])
			for j in 5:
				if slots[i] < slots[j]:
					assert_lt(homes[i], homes[j], "formation %d keeps its order" % f)
		assert_gte(homes.min(), slots.min() - 0.01, "formation %d: the top member never goes higher" % f)
		var ground: Array = _scene._formation_ys(5, f)
		var lift: Array = _scene._party_lift if _scene._party_lift.size() == 5 else [0.0, 0.0, 0.0, 0.0, 0.0]
		for i in range(2, 5):
			var was: float = absf(ground[i] - ground[i - 2])
			assert_gte(absf((ground[i] - lift[i]) - (ground[i - 2] - lift[i - 2])), minf(was, _scene.SAME_RANK_MIN_Y) - 0.5, "formation %d: members %d and %d of one rank keep apart" % [f, i - 2, i])
		gut.p("formation %d: ground %s, lifted by %s" % [f, str(ground), str(lift)])
		closed_up += 1 if homes != slots else 0
	assert_gt(closed_up, 0, "CONTROL: at least one formation had to close up")


func test_at_large_text_the_party_keeps_its_slots() -> void:
	_scene.current_formation = 0
	_scene._place_party(false)
	assert_gt(_scene._party_lift.size(), 0, "CONTROL: at 100% this formation closes up")
	GameState.text_size_scale = 2.0
	_scene._place_party(false)
	assert_eq(_scene._party_lift.size(), 0, "at 200% the menus need the room above a hero")


func test_a_bubble_waits_while_the_full_log_is_open() -> void:
	_scene._command_menu.close_win98_menu()
	var said := BattleSpeechBubble.spawn(_scene, SCREEN / 2.0, "Mage", "Compiling spell.", Color.WHITE, 30.0, "", false, 0.0,
		BattleSpeechBubble.TOP_MARGIN, _scene._bubble_keep_out_rects)
	assert_not_null(said, "FLOOR: a bubble spawns")
	if said == null:
		return
	for i in 4:
		await get_tree().process_frame
	assert_true(said._panel.visible, "CONTROL: it is drawn during the fight")
	_scene._toggle_log_overlay()
	for i in 4:
		await get_tree().process_frame
	assert_false(said._panel.visible, "not drawn over the open log")
	_scene._toggle_log_overlay()
	for i in 4:
		await get_tree().process_frame
	assert_true(said._panel.visible, "and back once it closes")
	said.queue_free()


func test_no_enemy_name_or_bar_starts_behind_the_strip_at_any_text_size() -> void:
	for s in [1.0, 1.5, 2.0]:
		GameState.text_size_scale = s
		var scene: Control = load("res://src/battle/BattleScene.tscn").instantiate()
		scene.managed_by_game_loop = true
		scene.forced_enemies = ["slime", "bat", "goblin"]
		add_child_autofree(scene)
		for i in 4:
			await get_tree().process_frame
		assert_eq(scene.enemy_sprite_nodes.size(), 3, "CONTROL: three enemies stand at %.1f" % s)
		scene._seat_enemies_above_the_log()
		for sprite in scene.enemy_sprite_nodes:
			var plate := sprite.get_node_or_null("NamePlate") as Control
			assert_not_null(plate, "CONTROL: it has a name")
			if plate == null:
				continue
			var end: float = (plate.get_global_transform() * Rect2(Vector2.ZERO, plate.size)).end.y
			assert_lte(end, scene._log_strip.highest_top(), "%.1f: %s stands clear" % [s, (sprite.get_node("NameLabel") as Label).text])
			assert_eq(sprite.get_meta("home_position"), scene._enemy_base_positions[scene.enemy_sprite_nodes.find(sprite)], "both books agree")


## cowir-battle's catch: it runs again after layout, so it must not add to itself or catch a lunger mid-swing.
func test_seating_the_enemies_twice_changes_nothing_and_spares_a_lunger() -> void:
	GameState.text_size_scale = 2.0
	var scene: Control = load("res://src/battle/BattleScene.tscn").instantiate()
	scene.managed_by_game_loop = true
	scene.forced_enemies = ["slime", "bat", "goblin"]
	add_child_autofree(scene)
	for i in 4:
		await get_tree().process_frame
	scene._seat_enemies_above_the_log()
	var rests: Array = scene.enemy_sprite_nodes.map(func(s): return s.get_meta("home_position"))
	assert_true(scene.enemy_sprite_nodes.any(func(s): return s.has_meta("log_lifted_from")), "CONTROL: at 200% somebody had to be lifted")
	var lunger: Node2D = scene.enemy_sprite_nodes[0]
	lunger.position += Vector2(140, 20)
	var mid: Vector2 = lunger.position
	scene._seat_enemies_above_the_log()
	assert_eq(scene.enemy_sprite_nodes.map(func(s): return s.get_meta("home_position")), rests, "the rests do not creep up")
	assert_eq(lunger.position, mid, "an enemy mid-lunge is left to its own tween")


## cowir-music's catch: in Spread the Fighter's head stood behind the round line, before the strip and after it.
func test_the_top_member_shows_a_head_under_the_round_line() -> void:
	var aura := load("res://src/battle/AdvanceAura.gd")
	var banner: Rect2 = _scene.reserved_rect()
	assert_true(banner.has_area(), "CONTROL: the round line is up")
	for f in _scene.PartyFormation.size():
		_scene.current_formation = f
		_scene._place_party(false)
		var head: float = _scene._party_home(0).y + aura.figure_rect_in_sprite(_scene.party_sprite_nodes[0], &"idle").position.y
		assert_gte(head, banner.end.y - 1.0, "formation %d: the Fighter's head (%.0f) is under the round line (%.0f)" % [f, head, banner.end.y])


func test_a_pair_squeezed_from_both_ends_keeps_its_order() -> void:
	var banner := _scene.turn_info.get_parent() as Control
	banner.custom_minimum_size.y = 430.0
	banner.size.y = 430.0
	assert_gt(_scene._highest_seat(), _scene._formation_ys(2, 0)[1], "CONTROL: the round line reaches past where the second one stands")
	_scene.current_formation = 0
	_scene._party_rank_x.clear()
	_scene._seat_above_the_log(2)
	var ys: Array = _scene._formation_ys(2, 0)
	var lift: Array = _scene._party_lift
	assert_eq(lift.size(), 2, "CONTROL: they were re-seated")
	if lift.size() == 2:
		assert_lt(ys[0] - lift[0], ys[1] - lift[1], "the first still stands above the second")
