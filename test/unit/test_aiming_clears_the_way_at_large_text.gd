extends GutTest

## At 150 and 200% the faded menus behind a target list drew their rows and spell icons over the enemy panel, and the spell's
## description and "A: Zoom" stood on the turn order (cowir-main's look at the pictures, 2026-12-27). There they go fully away.

const TARGETS := [{"id": "t0", "label": "Goblin A", "data": {"target_idx": 0, "target_pos": Vector2(300, 260)}},
	{"id": "t1", "label": "Goblin B", "data": {"target_idx": 1, "target_pos": Vector2(300, 400)}}]

var _was


func before_each() -> void:
	_was = GameState.text_size_scale
	RealPads.fake_devices = {}


func after_each() -> void:
	GameState.text_size_scale = _was
	RealPads.fake_devices = null


## [root, spell list, target list] with the cursor moved once, so the list has faded.
func _aim(scale: float) -> Array:
	GameState.text_size_scale = scale
	var root := Win98Menu.new()
	root.is_root_menu = true
	root.battle_mode = true
	root.expand_left = true
	add_child_autofree(root)
	var spells: Array = [{"id": "ability_menu_fire", "label": "Ignis", "tooltip": "Fire magic damage to one enemy", "submenu": TARGETS.duplicate(true)}]
	root.setup("Mage", [{"id": "ability_menu", "label": "Ability", "submenu": spells}, {"id": "defer", "label": "Defer", "data": null}], Vector2(537, 200), "mage")
	var menu: Win98Menu = root
	for level in 2:
		await wait_process_frames(3)
		if is_instance_valid(menu._submenu_timer):
			menu._submenu_timer.stop()
		menu._open_submenu(0, menu.menu_items[0])
		menu = menu.submenu
		menu.battle_mode = true
		menu._can_accept_input = true
	await wait_seconds(0.3)
	menu.selected_index = 1
	menu._update_selection()
	return [root, root.submenu, menu]


func test_the_menus_behind_go_away_and_come_back() -> void:
	for scale in [1.5, 2.0]:
		var got: Array = await _aim(scale)
		var tip: Label = got[1]._tooltip_label
		assert_not_null(tip, "PRECONDITION: the spell list has its description")
		assert_almost_eq(got[0].modulate.a, 0.0, 0.001, "the command menu at %s" % scale)
		assert_almost_eq(got[1].modulate.a, 0.0, 0.001, "the spell list at %s" % scale)
		assert_gt(got[2].modulate.a, 0.5, "CONTROL: the target list is there to read")
		assert_false(tip.visible, "and the description, with its Zoom chip")
		got[2]._cleanup_target_highlight()
		got[2]._cleanup_tooltip()
		assert_gt(got[1].modulate.a, 0.5, "Back brings the spell list back")
		assert_true(tip.visible, "and what the spell does")
		assert_false(got[0]._stepped_aside or got[1]._stepped_aside)
		got[0].force_close()
		await wait_process_frames(2)


func test_at_100_they_stay_faint() -> void:
	var got: Array = await _aim(1.0)
	assert_almost_eq(got[0].modulate.a, 0.35, 0.001)
	assert_true(got[1]._tooltip_label.visible, "there is room for the description")


## A menu nobody can see takes no click and no hover.
func test_a_menu_that_went_away_takes_no_mouse() -> void:
	var got: Array = await _aim(2.0)
	got[0]._can_accept_input = true
	got[0]._on_item_hover(1)
	got[0]._on_item_pressed(1)
	assert_eq(got[0].selected_index, 0)
	assert_true(is_instance_valid(got[2]) and got[1].submenu == got[2], "the target list is still open")
	got[2]._cleanup_target_highlight()
	got[0]._on_item_hover(1)
	assert_eq(got[0].selected_index, 1, "CONTROL: once back, it does")


## cowir-adhoc 39948: at alpha 0 they still counted as visible, so a name plate stayed hidden and a bubble dodged a menu nobody sees.
func test_nothing_keeps_clear_of_a_menu_that_went_away() -> void:
	var scene = load("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(scene)
	await wait_process_frames(1)
	var got: Array = await _aim(2.0)
	scene.active_win98_menu = got[0]
	assert_eq(scene._bubble_keep_out_rects(), [got[2].get_global_rect()], "only the list being read")
	got[2]._cleanup_target_highlight()
	assert_has(scene._bubble_keep_out_rects(), got[0].get_global_rect(), "CONTROL: a menu on screen counts")
	scene.active_win98_menu = null
