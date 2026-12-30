extends GutTest

## Playtest 2026-12-29: the Boss Fight tip lay over the Rat King's round-1 bark, and Pyrroth's showed only "I". A bubble steps clear of an open tip as it does of a menu, or waits for it.

const SCENE := "res://src/battle/BattleScene.tscn"
const BattleState := preload("res://test/unit/helpers/battle_state.gd")
const HINT := "cutscenes_test_a_tip_and_a_bark"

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
	s.set_process(false)
	return s


func _has(rects: Array, r: Rect2) -> bool:
	for x in rects:
		if x is Rect2 and (x as Rect2).is_equal_approx(r):
			return true
	return false


func test_an_open_tip_is_a_place_a_bubble_keeps_out_of() -> void:
	var s: Node = await _scene()
	var h := TutorialHint.new()
	s.add_child(h)
	h.show_hint(HINT, "Boss Fight", "Bosses hit harder.")
	var r: Rect2 = h.panel_rect()
	assert_true(r.has_area(), "CONTROL: the tip is open and has a panel")
	assert_false(_has(s._bubble_keep_out_rects(), r), "CONTROL: the menus' own list does not hold the tip, so the arm below is about the bubbles' list")
	assert_true(_has(s._bubble_keep_out_with_tips(), r), "a bubble keeps out of an open tip's panel")
	h._dismiss()
	assert_false(_has(s._bubble_keep_out_with_tips(), r), "a dismissed tip no longer pushes a bubble")
	h.free()


func test_a_spoken_bubble_is_handed_the_list_with_tips() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/BattleScene.gd")
	var at := src.find("func _spawn_quip_bubble(")
	assert_gt(at, -1, "the bubble spawner exists")
	var body := src.substr(at, src.find("\nfunc ", at + 1) - at)
	assert_string_contains(body, "_bubble_keep_out_with_tips,", "every battle bubble is spawned with the list that holds the open tips")
