extends GutTest
## The 200% Ability-list shots (cowir-battle, .918): five "learned" toasts lay straight across the open command menu and its
## Ability list. A toast keeps off an open menu when some row allows it; like a nameplate, a menu never costs a toast.

const LINE := "Rogue learned Smoke Bomb and Shadow Step!"
const ITEMS := [{"id": "steal", "label": "Steal"}, {"id": "flee", "label": "Flee"}, {"id": "mug", "label": "Mug"}]

var _host: Control = null


func before_each() -> void:
	_clear_toasts()
	_host = Control.new()
	_host.size = Vector2(1280, 720)
	add_child(_host)


func after_each() -> void:
	_clear_toasts()
	if is_instance_valid(_host):
		_host.free()


func _clear_toasts() -> void:
	for l in Toast._active_layers:
		if is_instance_valid(l):
			l.free()
	Toast._active_layers.clear()


## A real Win98Menu, settled, over the toast column at `at`.
func _menu(at: Vector2) -> Win98Menu:
	var m := Win98Menu.new()
	_host.add_child(m)
	m.setup("Rogue", ITEMS, at, "rogue")
	for i in 30:
		await get_tree().process_frame
	return m


func _rects() -> Array:
	return Toast.live_rects(get_viewport())


func test_an_open_menu_is_one_a_toast_sees() -> void:
	var m := await _menu(Vector2(540, 70))
	assert_true(m.is_in_group(Toast.MENU_GROUP), "a Win98Menu joins the group a toast keeps off")


func test_a_toast_takes_a_row_clear_of_an_open_menu() -> void:
	Toast.show(_host, LINE, Toast.SUCCESS_COLOR)
	var first: Rect2 = _rects()[0]
	assert_eq(first.position.y, Toast.BASE_Y, "CONTROL: with no menu open the toast takes the first row")
	_clear_toasts()
	var m := await _menu(Vector2(540, 70))
	var box: Rect2 = m.get_global_rect()
	assert_true(first.intersects(box), "CONTROL: that first row runs across the menu at %s" % box)
	Toast.show(_host, LINE, Toast.SUCCESS_COLOR)
	var r: Rect2 = _rects()[0]
	assert_false(r.intersects(box), "the toast at %s keeps off the menu at %s" % [r, box])


func test_a_hidden_menu_is_not_in_the_way() -> void:
	var m := await _menu(Vector2(540, 70))
	m.hide()
	Toast.show(_host, LINE, Toast.SUCCESS_COLOR)
	assert_eq((_rects()[0] as Rect2).position.y, Toast.BASE_Y, "a closed menu does not push the toast down")


func test_a_menu_over_every_row_never_costs_a_toast() -> void:
	var wall := Panel.new()
	wall.position = Vector2(0, 0)
	wall.size = Vector2(1280, 720)
	wall.add_to_group(Toast.MENU_GROUP)
	_host.add_child(wall)
	var lines := ["Fighter learned Shield Bash!", "Mage learned Glacies!", "Bard learned Inspiring Melody!"]
	for l in lines:
		Toast.show(_host, l, Toast.SUCCESS_COLOR)
	var rects := _rects()
	assert_eq(rects.size(), lines.size(), "every toast is still up with a menu over every row")
	for i in rects.size():
		assert_eq((rects[i] as Rect2).position.y, Toast.BASE_Y + i * Toast.STACK_ROW_HEIGHT, "and they stack as they would with no menu (toast %d)" % i)
