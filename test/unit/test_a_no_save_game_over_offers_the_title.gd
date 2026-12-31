extends GutTest

## Issue #406 (cowir-player run 20261129-2342-9c33a26-machine-opening-cave): a brand-new file walked
## into Eldertree, met the inescapable Tempo of the Hunt, and wiped. Game Over hid Continue because no
## save existed, so Retry was the ONLY row — and Retry re-fights the same escape-disabled boss. The
## bot looped it 31 times. The second row is now always offered: Continue with a save, Title without.
## Retry itself is unchanged, including struktured's 2026-11-14 "a retry is played by hand" rule.


func _screen(has_save: bool) -> GameOverScreen:
	var screen := GameOverScreen.new()
	add_child_autofree(screen)
	screen.show_game_over(has_save)
	return screen


func test_no_save_still_offers_a_second_row() -> void:
	var screen := _screen(false)
	assert_true(screen._continue_label.visible,
		"#406: with no save the second row vanished and Retry was the only way off the screen")
	assert_eq(screen.second_option_label(), "Title")
	assert_string_contains(screen._continue_label.text, "Title")


func test_a_save_keeps_continue() -> void:
	var screen := _screen(true)
	assert_true(screen._continue_label.visible)
	assert_eq(screen.second_option_label(), "Continue")


func test_no_save_lets_the_cursor_reach_the_title_row() -> void:
	var screen := _screen(false)
	screen._active = true
	screen._selected_index = 0
	screen._on_continue_hover()
	assert_eq(screen._selected_index, 1, "hover must reach the Title row without a save")
	screen._update_selection()
	assert_string_contains(screen._continue_label.text, "> Title")
	var down := InputEventAction.new()
	down.action = "ui_down"
	down.pressed = true
	screen._selected_index = 0
	screen._input(down)
	assert_eq(screen._selected_index, 1, "a down press must reach the Title row without a save")


func _confirm_second_row(has_save: bool) -> Array:
	var screen := GameOverScreen.new()
	add_child_autofree(screen)
	screen._has_save = has_save
	screen._active = true
	screen._selected_index = 1
	var got := {"title": false, "continue": false, "retry": false}
	screen.title_selected.connect(func() -> void: got["title"] = true)
	screen.continue_selected.connect(func() -> void: got["continue"] = true)
	screen.retry_selected.connect(func() -> void: got["retry"] = true)
	screen._confirm_selection()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2000 and not (got["title"] or got["continue"] or got["retry"]):
		await get_tree().process_frame
	return [got["title"], got["continue"], got["retry"]]


func test_no_save_second_row_emits_title_not_continue() -> void:
	var r: Array = await _confirm_second_row(false)
	assert_true(r[0], "the no-save second row must emit title_selected")
	assert_false(r[1], "Continue must not fire with no save — GameLoop would start a fresh party")
	assert_false(r[2])


func test_save_second_row_still_emits_continue() -> void:
	var r: Array = await _confirm_second_row(true)
	assert_false(r[0])
	assert_true(r[1], "with a save the second row is Continue, as before")


func test_gameloop_routes_title_to_quit_to_title() -> void:
	var src: String = FileAccess.get_file_as_string("res://src/GameLoop.gd")
	assert_true(src.contains("game_over.title_selected.connect("),
		"GameLoop must listen for the no-save exit")
	var at: int = src.find("func _game_over_to_title()")
	assert_gt(at, -1, "the exit handler must exist")
	var body: String = src.substr(at, src.find("\nfunc ", at + 10) - at)
	assert_true(body.contains("_on_quit_to_title()"),
		"the exit takes the same road as the menu's Quit to Title")
	assert_true(body.contains("current_scene.queue_free()"),
		"the lost battle must be torn down before the title shows")
	assert_false(body.contains("_autobattle_off_for_retry"),
		"leaving is not a retry; the hand-play switch belongs to Retry only")
	assert_false(body.contains("_start_battle_async"), "Title must never re-fight the boss")


## Exercise the real ranking and party checks without creating files or looking at a player's slots.
class MemorySaves extends "res://src/save/SaveSystem.gd":
	var files := {}

	func save_exists(slot: int) -> bool:
		return files.has(slot)

	func _read_save_file(slot: int) -> Dictionary:
		return files.get(slot, {})


func test_a_save_without_a_party_cannot_replace_the_title_exit() -> void:
	var saves := MemorySaves.new()
	autofree(saves)
	var loop_script = load("res://src/GameLoop.gd")
	saves.files[SaveSystem.AUTO_SAVE_SLOT] = {"metadata": {"save_time": 20}, "game_state": {"player_party": []}}
	assert_true(saves.has_save(), "the old file-existence check would offer Continue")
	assert_false(loop_script.can_continue_after_loss(saves), "a partyless file cannot be resumed")
	saves.files[SaveSystem.QUICK_SAVE_SLOT] = {}
	assert_false(loop_script.can_continue_after_loss(saves), "an unreadable quicksave does not help")
	saves.files[0] = {"metadata": {"save_time": 10}, "game_state": {"player_party": [{"name": "Mage"}]}}
	assert_eq(saves.get_most_recent_slot(), 0, "the older party can be resumed from slot zero")
	assert_true(loop_script.can_continue_after_loss(saves), "the newer shell must not hide the playable save")


func test_both_loss_menus_check_for_a_resumable_slot() -> void:
	var source := preload("res://test/unit/helpers/gd_source.gd").code_of("res://src/GameLoop.gd")
	for method in ["_show_game_over_screen", "offer_spotlight_loss_choice"]:
		var start := source.find("func %s(" % method)
		assert_gt(start, -1)
		if start < 0:
			continue
		var body := source.substr(start).split("\nfunc ", true, 1)[0]
		assert_true(body.contains("can_continue_after_loss(SaveSystem)"), method)
		assert_true(body.contains("game_over.show_game_over(has_save)"), method)
