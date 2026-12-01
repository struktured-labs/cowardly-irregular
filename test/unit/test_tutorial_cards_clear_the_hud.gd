extends GutTest

## Demo 2026-11-30: the first-battle "Battle Controls" card sat on the "Round 1 — EXECUTE" header, and a later
## "Toggle Autobattle" card drew under the Game Over dimmer (TutorialHint layer 98, GameOverScreen layer 99).
## The header and the Game Over labels now reserve their rects, and the hint climbs above the dimmer.

const PANEL_SIZE := Vector2(880, 120)
## TurnInfoPanel in BattleScene.tscn: centered, offset_left -200, offset_top 10, offset_right 200, offset_bottom 50.
const TURN_INFO := Rect2(440, 10, 400, 40)


func after_each() -> void:
	TutorialHint._active_count = 0
	TutorialHint._shown_hints.clear()


func test_the_round_header_pushes_the_card_below_it() -> void:
	var y := TutorialHint.top_clear_of(200.0, PANEL_SIZE, [TURN_INFO])
	assert_gt(y, TURN_INFO.end.y, "the Battle Controls card must start below Round 1 (y %.0f)" % y)
	var card := Rect2(200, y, PANEL_SIZE.x, PANEL_SIZE.y)
	assert_false(card.intersects(TURN_INFO), "the seated card still overlaps the round header")


func test_a_live_hint_seats_below_a_reserved_round_header() -> void:
	var header := _HeaderReserve.new()
	header.position = TURN_INFO.position
	header.size = TURN_INFO.size
	header.add_to_group(OverworldMinimap.HUD_GROUP)
	add_child_autofree(header)
	var saved = GameState.game_constants.get("tutorial_first_battle", null)
	GameState.game_constants.erase("tutorial_first_battle")
	TutorialHint._shown_hints.erase("first_battle")
	var hint := TutorialHint.new()
	add_child_autofree(hint)
	hint.show_hint("first_battle", "Battle Controls", "Navigate menus. Confirm. Cancel. Advance. Defer.")
	for i in 4:
		await get_tree().process_frame
	var card: Rect2 = hint.panel_rect()
	assert_true(card.has_area(), "the Battle Controls card must be on screen")
	assert_gt(card.position.y, TURN_INFO.end.y - 0.5, "it must sit below the Round 1 header (card y %.0f)" % card.position.y)
	assert_false(card.intersects(TURN_INFO), "the live card still covers the Round 1 header")
	_restore_flag("tutorial_first_battle", saved)


func test_battle_scene_reserves_the_round_header() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/BattleScene.gd")
	assert_gt(src.length(), 1000, "CONTROL: read a real file")
	assert_true(src.contains("add_to_group(OverworldMinimap.HUD_GROUP)"), "BattleScene must join the reserved-HUD group")
	assert_true(src.contains("func reserved_rect()"), "and report the TurnInfo panel's rect")


func test_the_hint_climbs_above_a_visible_game_over() -> void:
	var go := GameOverScreen.new()
	add_child_autofree(go)
	assert_eq(go.layer, 99, "CONTROL: Game Over stays on layer 99")
	assert_true(go.is_in_group(OverworldMinimap.HUD_GROUP), "Game Over joins the reserved-HUD group so the card can clear its labels")
	var hint := TutorialHint.new()
	add_child_autofree(hint)
	assert_eq(hint.layer, TutorialHint.LAYER_ABOVE_GAME, "with Game Over hidden the hint stays under it")
	go.visible = true
	hint._sync_layer()
	assert_gt(hint.layer, go.layer, "a visible Game Over dimmer must not cover the card (hint %d vs game-over %d)" % [hint.layer, go.layer])
	go.visible = false
	hint._sync_layer()
	assert_eq(hint.layer, TutorialHint.LAYER_ABOVE_GAME, "hiding Game Over puts the hint back under the default ceiling")


func test_game_over_reserves_its_words_not_the_dimmer() -> void:
	var go := GameOverScreen.new()
	add_child_autofree(go)
	assert_false(go.reserved_rect().has_area(), "CONTROL: a hidden Game Over reserves nothing")
	go.show_game_over(false)
	await get_tree().process_frame
	var reserved: Rect2 = go.reserved_rect()
	assert_true(reserved.has_area(), "a visible Game Over reserves its title and buttons")
	assert_lt(reserved.size.x * reserved.size.y, 1280.0 * 720.0 * 0.8, "it must not reserve the full-screen dimmer (%.0f px)" % (reserved.size.x * reserved.size.y))
	assert_gt(reserved.position.y, 100.0, "the reserved band is the GAME OVER copy, not the top margin a card can use")


func test_a_card_over_game_over_stays_readable_and_clear_of_the_buttons() -> void:
	var go := GameOverScreen.new()
	add_child_autofree(go)
	go.show_game_over(false)
	await get_tree().process_frame
	var saved = GameState.game_constants.get("tutorial_autobattle_toggle", null)
	GameState.game_constants.erase("tutorial_autobattle_toggle")
	TutorialHint._shown_hints.erase("autobattle_toggle")
	var hint := TutorialHint.new()
	add_child_autofree(hint)
	hint.show_hint("autobattle_toggle", "Toggle Autobattle", "Press F6 to toggle autobattle ON/OFF for all party members.")
	for i in 4:
		await get_tree().process_frame
	assert_gt(hint.layer, go.layer, "the Autobattle card must draw above the dimmer")
	var card: Rect2 = hint.panel_rect()
	assert_true(card.has_area(), "the Autobattle card must be on screen")
	var reserved: Rect2 = go.reserved_rect()
	assert_false(card.intersects(reserved), "the card covers Game Over HUD (card %s vs reserved %s)" % [card, reserved])
	_restore_flag("tutorial_autobattle_toggle", saved)


func _restore_flag(key: String, saved) -> void:
	if saved == null:
		GameState.game_constants.erase(key)
	else:
		GameState.game_constants[key] = saved


class _HeaderReserve extends Control:
	func reserved_rect() -> Rect2:
		return get_global_rect() if is_visible_in_tree() else Rect2()
