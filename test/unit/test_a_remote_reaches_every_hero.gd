extends GutTest

## The field menu's shoulders pick whose Equipment, Jobs, Status, Abilities and Auto Rules open. A TV remote has none, so it
## reached the first hero's only, and it could not take a piece of gear off: that is a pad's west face or the A key.

const RemoteInputState := preload("res://test/unit/helpers/remote_input_state.gd")
var _input_state: RemoteInputState


func before_each() -> void:
	_input_state = RemoteInputState.new()
	KeyLabel.tv_remote = true
	MenuNav._h_axis_held = false


func after_each() -> void:
	_input_state.restore()
	InputLockManager.pop_all()


func _party() -> Array:
	var out: Array = []
	for who in ["Hilda", "Mira", "Zack"]:
		var c := Combatant.new()
		c.initialize({"name": who, "max_hp": 50, "max_mp": 10, "attack": 5, "defense": 5, "magic": 5, "speed": 5})
		add_child_autofree(c)
		JobSystem.assign_job(c, "fighter")
		out.append(c)
	return out


func _press(node: Node, key: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = key
	ev.physical_keycode = key
	ev.pressed = true
	node._input(ev)


func _field_menu(party: Array) -> Control:
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	add_child_autofree(menu)
	menu.setup(party)
	await wait_process_frames(3)
	menu.modulate.a = 1.0
	return menu


func _at(menu: Control, id: String) -> void:
	menu.selected_index = menu._menu_options.map(func(o): return o["id"]).find(id)
	assert_gt(menu.selected_index, -1, "PRECONDITION: there is a %s row" % id)


func test_ok_on_the_hero_row_steps_through_everyone() -> void:
	var party := _party()
	var menu: Control = await _field_menu(party)
	_at(menu, "whose")
	var said: Array = []
	for i in 4:
		said.append(menu._menu_options[menu.selected_index]["label"])
		_press(menu, KEY_ENTER)
	assert_eq(said, ["Hero: Hilda", "Hero: Mira", "Hero: Zack", "Hero: Hilda"])


func test_the_screens_open_for_that_hero() -> void:
	var party := _party()
	var menu: Control = await _field_menu(party)
	_at(menu, "whose")
	_press(menu, KEY_ENTER)
	var got: Array = []
	menu.menu_action.connect(func(action, target): got.append([action, target]))
	menu._handle_menu_action("autobattle")
	assert_eq(got, [["autobattle", party[1]]])


func test_a_pad_or_a_lone_hero_has_no_such_row() -> void:
	var alone: Control = await _field_menu(_party().slice(0, 1))
	assert_does_not_have(alone._menu_options.map(func(o): return o["id"]), "whose")
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	var padded: Control = await _field_menu(_party())
	assert_does_not_have(padded._menu_options.map(func(o): return o["id"]), "whose")


func test_left_and_right_step_the_member_in_status_and_jobs() -> void:
	for path in ["res://src/ui/StatusMenu.gd", "res://src/ui/JobMenu.gd"]:
		var party := _party()
		var screen = load(path).new()
		screen.party = party
		screen.character = party[0]
		add_child_autofree(screen)
		await wait_process_frames(2)
		_press(screen, KEY_RIGHT)
		assert_eq(screen.character, party[1], path)
		_press(screen, KEY_LEFT)
		_press(screen, KEY_LEFT)
		assert_eq(screen.character, party[2], "%s wraps" % path)
		KeyLabel.tv_remote = false
		_press(screen, KEY_RIGHT)
		assert_eq(screen.character, party[2], "CONTROL: %s, a keyboard keeps Q and W" % path)
		KeyLabel.tv_remote = true


func test_left_takes_gear_off() -> void:
	var hero: Combatant = _party()[0]
	assert_true(EquipmentSystem.equip_weapon(hero, "iron_sword"), "PRECONDITION: a sword is on")
	var screen = load("res://src/ui/EquipmentMenu.gd").new()
	screen.character = hero
	add_child_autofree(screen)
	await wait_process_frames(2)
	screen.selected_slot = 0
	screen.mode = screen.Mode.ITEM_SELECT
	screen._build_ui()
	var footer: Label = screen.find_child("ScreenFooter", true, false)
	assert_string_contains(footer.text, "Left: Unequip")
	assert_false(footer.text.contains("A: Unequip"), footer.text)
	_press(screen, KEY_RIGHT)
	assert_eq(hero.equipped_weapon, "iron_sword", "CONTROL: Right does nothing here")
	_press(screen, KEY_LEFT)
	assert_eq(hero.equipped_weapon, "")


func test_job_choices_page_without_changing_the_hero() -> void:
	var party := _party()
	var screen = load("res://src/ui/JobMenu.gd").new()
	screen.party = party
	screen.character = party[0]
	add_child_autofree(screen)
	await wait_process_frames(2)
	screen.mode = screen.Mode.JOB_SELECT
	screen._build_ui()
	await wait_process_frames(2)
	var count: int = screen._get_available_jobs().size()
	assert_gt(count, 1, "a page must have somewhere to go")
	var hints: Array = []
	for child in screen.get_children():
		if child is Label:
			hints.append(child.text)
	assert_string_contains(" ".join(hints), "←→: Page")
	_press(screen, KEY_RIGHT)
	assert_eq(screen.selected_job_index, mini(MenuPaging.PAGE_ROWS, count - 1))
	assert_eq(screen.character, party[0])
	_press(screen, KEY_LEFT)
	assert_eq(screen.selected_job_index, 0)
	KeyLabel.tv_remote = false
	_press(screen, KEY_RIGHT)
	assert_eq(screen.selected_job_index, 0, "keyboard arrows still leave the job list alone")
