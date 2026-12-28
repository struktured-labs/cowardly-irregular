extends GutTest

## At 150% and 200% text the fight menu lay over "Round 1 - SELECT: Rogue (AP: +1)" and both texts showed at once
## (cowir-controller's remote pictures, 2026-12-26). The banner fades while a menu covers it and keeps its box.

const SCENE := "res://src/battle/BattleScene.tscn"
const BattleState := preload("res://test/unit/helpers/battle_state.gd")
const Win98MenuClass := preload("res://src/ui/Win98Menu.gd")

var _guard: RefCounted = null


class Probe extends "res://src/battle/BattleScene.gd":
	func _start_test_battle() -> void:
		pass


func before_each() -> void:
	_guard = BattleState.new()
	_guard.snapshot()


func after_each() -> void:
	if _guard != null:
		_guard.restore()


func _scene() -> Node:
	var s = load(SCENE).instantiate()
	s.set_script(Probe)
	add_child_autofree(s)
	await get_tree().process_frame
	s.set_process(false)  # each arm runs the pass itself
	return s


func _banner(s: Node) -> Control:
	return s.get_node_or_null("UI/TurnInfoPanel") as Control


## A bare menu of a known size: only its box matters here, not its rows.
func _menu(s: Node, rect: Rect2) -> Control:
	var m = Win98MenuClass.new()
	s.add_child(m)
	m.size = rect.size
	m.global_position = rect.position
	s.active_win98_menu = m
	return m


func test_a_menu_over_the_banner_fades_it_and_its_box_stays() -> void:
	var s: Node = await _scene()
	var banner := _banner(s)
	assert_not_null(banner, "SCOPE: the round banner exists")
	if banner == null:
		return
	var box := banner.get_global_rect()
	assert_gt(box.size.y, 20.0, "CONTROL: the banner has a real box")
	_menu(s, Rect2(box.position + Vector2(box.size.x * 0.4, 16.0), Vector2(300, 240)))
	s._hide_name_plates_under_menus()
	assert_eq(banner.modulate.a, 0.0, "the banner does not show through the menu")
	assert_true(banner.is_visible_in_tree(), "but it still counts as there")
	assert_eq(banner.get_global_rect(), box, "and keeps its box, which menus and captions are placed by")


func test_the_banner_comes_back_when_the_menu_goes() -> void:
	var s: Node = await _scene()
	var banner := _banner(s)
	assert_not_null(banner, "SCOPE: the round banner exists")
	if banner == null:
		return
	var m := _menu(s, banner.get_global_rect().grow(4.0))
	s._hide_name_plates_under_menus()
	assert_eq(banner.modulate.a, 0.0, "CONTROL: covered, it is faded")
	m.visible = false  # as while a boss line owns the screen
	s._hide_name_plates_under_menus()
	assert_eq(banner.modulate.a, 1.0, "a hidden menu covers nothing")
	m.visible = true
	s._hide_name_plates_under_menus()
	assert_eq(banner.modulate.a, 0.0, "CONTROL: and covers it again when it shows")
	m.free()
	s._hide_name_plates_under_menus()
	assert_eq(banner.modulate.a, 1.0, "a closed menu gives the banner back")


func test_a_menu_beside_or_brushing_the_banner_leaves_it_up() -> void:
	var s: Node = await _scene()
	var banner := _banner(s)
	assert_not_null(banner, "SCOPE: the round banner exists")
	if banner == null:
		return
	var box := banner.get_global_rect()
	var touch: float = s.BANNER_TOUCH_PX
	var m := _menu(s, Rect2(Vector2(box.position.x, box.end.y + 4.0), Vector2(300, 240)))
	s._hide_name_plates_under_menus()
	assert_eq(banner.modulate.a, 1.0, "a list just below the banner leaves it alone")
	m.global_position.y = box.end.y - touch
	s._hide_name_plates_under_menus()
	assert_eq(banner.modulate.a, 1.0, "a list sliding in under it does not make it blink")
	m.global_position.y = box.end.y - touch - 2.0
	s._hide_name_plates_under_menus()
	assert_eq(banner.modulate.a, 0.0, "CONTROL: two pixels further and it counts as covered")


## The submenu is a sibling under the scene, so a pass that only read the root menu would miss it.
func test_a_submenu_over_the_banner_fades_it_too() -> void:
	var s: Node = await _scene()
	var banner := _banner(s)
	assert_not_null(banner, "SCOPE: the round banner exists")
	if banner == null:
		return
	var box := banner.get_global_rect()
	var root := _menu(s, Rect2(Vector2(box.position.x, box.end.y + 60.0), Vector2(200, 200)))
	s._hide_name_plates_under_menus()
	assert_eq(banner.modulate.a, 1.0, "CONTROL: the root menu alone is clear of it")
	var sub := _menu(s, box.grow(4.0))
	s.active_win98_menu = root
	root.set("submenu", sub)
	s._hide_name_plates_under_menus()
	assert_eq(banner.modulate.a, 0.0, "the open list over it fades it")


func test_the_battle_runs_the_pass_every_frame() -> void:
	var s: Node = await _scene()
	var banner := _banner(s)
	assert_not_null(banner, "SCOPE: the round banner exists")
	if banner == null:
		return
	_menu(s, banner.get_global_rect().grow(4.0))
	s._process(0.016)
	assert_eq(banner.modulate.a, 0.0, "a frame of the battle is enough; nobody has to ask for it")
