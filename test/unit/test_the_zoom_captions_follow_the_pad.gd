extends GutTest

## The battle ability list's "<button>: Zoom" chip and its zoom card's "<button>: Back" were written once,
## when the row was highlighted. Win98Menu's pad handler refreshed only the hint bar, so a pad plugged in
## or pulled mid-battle left both naming the old device's button. The handler now re-derives them too.

const Win98MenuClass = preload("res://src/ui/Win98Menu.gd")
const LONG := "Calls down a pillar of lightning that strikes every foe at once, then lingers as static."


func _opened():
	var holder := Control.new()
	add_child_autofree(holder)
	holder.size = Vector2(1280, 720)
	var root = Win98MenuClass.new()
	holder.add_child(root)
	var rows := [{"id": "ability_menu_thundaga", "label": "Thundaga", "tooltip": LONG, "submenu": [{"id": "ability_thundaga_enemy_0", "label": "Goblin"}]}]
	var items := [{"id": "ability_menu", "label": "Ability", "submenu": rows}, {"id": "attack_menu", "label": "Attack"}]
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
	return sub


func _chip(sub) -> Label:
	if sub == null or sub._tooltip_label == null or not is_instance_valid(sub._tooltip_label):
		return null
	return sub._tooltip_label.get_node_or_null("ZoomChip") as Label


func _settle() -> void:
	for i in 3:
		await get_tree().process_frame


func test_the_zoom_chip_follows_a_pad_change() -> void:
	var sub = await _opened()
	var chip := _chip(sub)
	assert_not_null(chip, "PRECONDITION: the ability list shows its Zoom chip")
	if chip == null:
		return
	chip.text = "ZZZ_STALE"
	await _settle()
	assert_eq(chip.text, "ZZZ_STALE", "CONTROL: nothing rewrites the chip without a pad change")
	InputProfileManager.input_device_changed.emit(true)
	await _settle()
	assert_eq(_chip(sub).text, "%s: Zoom" % AbilityZoom.hint(), "the Zoom chip still names the old device's button")


func test_the_open_zoom_card_follows_a_pad_change() -> void:
	var sub = await _opened()
	if sub == null:
		return
	var ev := InputEventAction.new()
	ev.action = AbilityZoom.ACTION
	ev.pressed = true
	sub._input(ev)
	await _settle()
	var card: AbilityZoomCard = sub.zoom_card()
	assert_not_null(card, "PRECONDITION: the zoom built its card")
	if card == null:
		return
	card._back.text = "ZZZ_STALE"
	await _settle()
	assert_eq(card._back.text, "ZZZ_STALE", "CONTROL: nothing rewrites the card's Back without a pad change")
	InputProfileManager.input_device_changed.emit(false)
	await _settle()
	assert_true(sub.is_zoomed(), "a pad change must not un-zoom the card")
	assert_eq(sub.zoom_card()._back.text, "%s: Back" % AbilityZoom.hint(), "the open zoom card's Back still names the old device's button")
