extends GutTest

## AUTO-BATTLE! sat 13px on the VICTORY title and first EXP card: since .558 the log walls the banner's band to 154px,
## and even at its 0.55 floor the headline did not fit beside the results. struktured 2026-11-28: "Play before the
## cards" — the banners play full size first, and the results arrive once they have faded. This drives the real
## victory finish on the real scene: nothing to overlap, because the results do not exist while a banner is up.

const BattleSceneFixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")
const SceneScript := preload("res://src/battle/BattleScene.gd")


class ProbeScene extends "res://src/battle/BattleScene.gd":
	var results_at: int = -1
	var banner_up_at_results: bool = false
	func _show_victory_results() -> void:
		results_at = Time.get_ticks_msec()
		banner_up_at_results = _victory_banner_up()


func _scene() -> Node:
	var s: Node = autofree(BattleSceneFixture.build(ProbeScene))
	add_child(s)
	await get_tree().process_frame
	return s


func _wait_until(cond: Callable, cap_ms: int) -> bool:
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < cap_ms:
		if cond.call():
			return true
		await get_tree().process_frame
	return bool(cond.call())


func _cap_ms() -> int:
	return int((SceneScript.VICTORY_BANNER_SEC / maxf(Engine.time_scale, 0.05) + 3.0) * 1000.0)


func test_control_with_no_banner_the_results_open_at_once() -> void:
	var s: Node = await _scene()
	s._finish_victory_after_boss_beat()
	assert_gt(s.results_at, -1, "CONTROL: an ordinary win shows its results in the same call, with no banner to wait on")
	assert_false(s.is_holding_for_boss_beat(), "CONTROL: and holds nothing")


func _results_wait_for(s: Node, flash_name: String) -> void:
	await get_tree().process_frame
	assert_not_null(s.get_node_or_null(flash_name), "CONTROL: the %s banner was built" % flash_name)
	s._finish_victory_after_boss_beat()
	for i in 3:
		await get_tree().process_frame
	assert_eq(s.results_at, -1, "the results opened while the %s banner was still up: they land on it" % flash_name)
	assert_true(s.is_holding_for_boss_beat(), "GameLoop's confirm must hold while the %s banner plays" % flash_name)
	assert_true(await _wait_until(func() -> bool: return s.results_at > -1, _cap_ms()), "the results never opened after the %s banner" % flash_name)
	assert_false(s.banner_up_at_results, "the results opened over a live %s banner" % flash_name)
	assert_false(s.is_holding_for_boss_beat(), "the hold must release once the %s banner is gone" % flash_name)


func test_the_results_wait_for_the_autobattle_banner_which_plays_full_size() -> void:
	var s: Node = await _scene()
	var enemies := s.find_child("EnemyStatusPanel", true, false) as Control
	assert_true(enemies != null and enemies.is_visible_in_tree(), "CONTROL: the real left column walls the band, as in a played battle")
	s._on_autobattle_victory(2.5, 10)
	await get_tree().process_frame
	var head: Label = null
	for c in s.get_node("AutobattleFlash").get_children():
		if c is Label and (c as Label).text == "AUTO-BATTLE!":
			head = c
	assert_not_null(head, "CONTROL: the AUTO-BATTLE! headline was built")
	if head != null:
		assert_eq(head.get_theme_font_size("font_size"), TextScale.scaled(42), "AUTO-BATTLE! must play at its full size, not shrunk to fit")
	await _results_wait_for(s, "AutobattleFlash")


func test_the_results_wait_for_the_one_shot_banner() -> void:
	var s: Node = await _scene()
	s._on_one_shot_achieved("S", 0)
	await _results_wait_for(s, "OneShotFlash")


func _frame_listeners() -> int:
	return get_tree().process_frame.get_connections().size()


## .855 gate GONE 1: the wait awaited process_frame in a loop, so a scene freed mid-banner resumed dead. It now waits on the banner's own exit.
func test_waiting_on_a_banner_puts_nothing_on_the_frame_signal() -> void:
	var s: Node = await _scene()
	s._on_one_shot_achieved("S", 0)
	await get_tree().process_frame
	var before := _frame_listeners()
	s._finish_victory_after_boss_beat()
	assert_true(s.is_holding_for_boss_beat(), "CONTROL: the finish is waiting on the banner")
	assert_eq(_frame_listeners(), before, "a banner wait must not poll the frame signal: a scene freed mid-wait would resume dead")


func test_a_scene_freed_mid_banner_never_opens_its_results() -> void:
	var s: Node = BattleSceneFixture.build(ProbeScene)
	add_child(s)
	await get_tree().process_frame
	s._on_autobattle_victory(2.5, 10)
	await get_tree().process_frame
	s._finish_victory_after_boss_beat()
	assert_true(s.is_holding_for_boss_beat(), "CONTROL: the scene is freed while its results still wait on the banner")
	var id := s.get_instance_id()
	s.queue_free()
	await get_tree().process_frame
	assert_false(is_instance_valid(instance_from_id(id)), "CONTROL: the scene is gone")
	var before := _frame_listeners()
	await _wait_until(func() -> bool: return false, 400)
	assert_eq(_frame_listeners(), before, "a freed scene leaves nothing behind to resume")


func test_confirm_advances_both_banners_only_after_the_bonus_is_visible() -> void:
	var s: Node = await _scene()
	var old_scale := Engine.time_scale
	Engine.time_scale = 0.25
	s._on_one_shot_achieved("S", 0)
	s._on_autobattle_victory(2.5, 10)
	s._finish_victory_after_boss_beat()
	var press := InputEventAction.new()
	press.action = "ui_accept"
	press.pressed = true
	s._input(press)
	await get_tree().process_frame
	assert_true(s._victory_banner_up(), "the winning press cannot dismiss an unread bonus")
	var visible := func() -> bool:
		for n in SceneScript.VICTORY_BANNER_NODES:
			var banner := s.get_node_or_null(n)
			if banner == null or not banner.has_meta("bonus_visible"):
				return false
		return true
	var ready := await _wait_until(visible, 1800)
	assert_true(ready, "even at 1x the bonuses appear in real time")
	assert_eq(s.results_at, -1, "the banners still have the stage")
	s._input(press)
	var opened := await _wait_until(func() -> bool: return s.results_at >= 0, 500)
	Engine.time_scale = old_scale
	assert_true(opened, "a fresh confirm skips the hold and fade")
	assert_false(s.banner_up_at_results, "both banners left before the cards appeared")
	assert_false(s.is_holding_for_boss_beat())
