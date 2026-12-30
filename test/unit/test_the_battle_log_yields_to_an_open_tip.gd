extends GutTest

## The Late Speakers tip at 200% lay over the battle log, and "Rogue uses Steal!" read through its sentences
## (cowir-music late_tip_200.png, .944 slot 6). The log fades under an open tip as it does under a menu.

const SCENE := "res://src/battle/BattleScene.tscn"
const BattleState := preload("res://test/unit/helpers/battle_state.gd")
const HINT := "adhoc_test_the_log_yields"

var _guard: RefCounted = null
var _held_active: int = 0


class Probe extends "res://src/battle/BattleScene.gd":
	func _start_test_battle() -> void:
		pass


func before_each() -> void:
	_guard = BattleState.new()
	_guard.snapshot()
	_held_active = TutorialHint._active_count


func after_each() -> void:
	TutorialHint._shown_hints.erase(HINT)
	if GameState:
		GameState.game_constants.erase("tutorial_" + HINT)
	TutorialHint._active_count = _held_active
	if _guard != null:
		_guard.restore()


func _scene() -> Node:
	var s = load(SCENE).instantiate()
	s.set_script(Probe)
	add_child_autofree(s)
	await get_tree().process_frame
	s.set_process(false)  # each arm runs the pass itself
	var strip := s._log_strip as Control
	if strip != null:
		strip.push("Rogue uses Steal!")  # an empty log never lays itself out and sits at (0, 0)
		strip.refresh()
	return s


## A real tip, its panel laid over `over`.
func _tip(s: Node, over: Rect2) -> TutorialHint:
	var h := TutorialHint.new()
	s.add_child(h)
	h.show_hint(HINT, "Late Speakers", "Settings → Sound Delay: try 150 ms.")
	h._panel.position = over.position + Vector2(0.0, -8.0)
	h._panel.size = Vector2(over.size.x, over.size.y + 16.0)
	return h


func test_an_open_tip_over_the_log_fades_it_and_a_closed_one_gives_it_back() -> void:
	var s: Node = await _scene()
	var strip := s._log_strip as Control
	assert_not_null(strip, "SCOPE: the fight has its log strip")
	if strip == null:
		return
	assert_gt(strip.get_global_rect().position.y, 200.0, "SCOPE: the log lies low in the fight, where the strip lays itself out")
	s._hide_name_plates_under_menus()
	assert_eq(strip.modulate.a, 1.0, "CONTROL: with nothing over it the log shows")
	var h := _tip(s, strip.get_global_rect())
	assert_true(h.panel_rect().intersects(strip.get_global_rect()), "CONTROL: the tip's panel lies over the log")
	s._hide_name_plates_under_menus()
	assert_eq(strip.modulate.a, 0.0, "the log does not read through an open tip")
	h._dismiss()
	s._hide_name_plates_under_menus()
	assert_eq(strip.modulate.a, 1.0, "a dismissed tip gives the log back")
	h.free()


func test_a_tip_elsewhere_leaves_the_log_up() -> void:
	var s: Node = await _scene()
	var strip := s._log_strip as Control
	assert_not_null(strip, "SCOPE: the fight has its log strip")
	if strip == null:
		return
	assert_gt(strip.get_global_rect().position.y, 200.0, "SCOPE: the log lies low in the fight, where the strip lays itself out")
	var box := strip.get_global_rect()
	var h := _tip(s, Rect2(Vector2(box.position.x, 8.0), Vector2(box.size.x, 40.0)))
	assert_false(h.panel_rect().intersects(box), "CONTROL: the tip sits at the top, clear of the log")
	assert_true(h.panel_rect().has_area(), "CONTROL: and it is open")
	s._hide_name_plates_under_menus()
	assert_eq(strip.modulate.a, 1.0, "a tip that does not cover the log leaves it up")
	h.free()
