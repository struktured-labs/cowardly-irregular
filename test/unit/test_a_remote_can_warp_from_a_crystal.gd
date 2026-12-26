extends GutTest

## At a save crystal the warp menu opens on R or the W key. A TV remote has neither, and the crystal told it to press W.

var _was: bool
var _held: Array



func before_each() -> void:
	_was = KeyLabel.tv_remote
	KeyLabel.tv_remote = true
	RealPads.fake_devices = {}
	RealPads.remote_in_hand = false
	_held = GameState.activated_crystals.duplicate()
	GameState.activated_crystals.clear()


func after_each() -> void:
	KeyLabel.tv_remote = _was
	RealPads.fake_devices = null
	GameState.activated_crystals.clear()
	for id in _held:
		GameState.activated_crystals.append(id)
	InputLockManager.pop_all()


func _crystal(standing: bool = true) -> SavePoint:
	var c := SavePoint.new()
	add_child_autofree(c)
	c._player_in_zone = standing
	return c


func _rows() -> Array:
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	add_child_autofree(menu)
	menu.setup([])
	return menu._menu_options.map(func(o): return o["id"])


func test_the_row_is_there_only_while_standing_at_a_crystal_with_somewhere_to_go() -> void:
	var c := _crystal()
	assert_does_not_have(_rows(), "crystal_warp", "nowhere to go")
	GameState.activated_crystals.append("far_away")
	assert_has(_rows(), "crystal_warp")
	c._player_in_zone = false
	assert_does_not_have(_rows(), "crystal_warp", "walked off it")
	c._player_in_zone = true
	RealPads.fake_devices = {0: {"name": "Xbox Wireless Controller", "known": true}}
	assert_does_not_have(_rows(), "crystal_warp", "a pad has R, so its menu is unchanged")


func test_the_prompt_names_only_what_a_remote_has() -> void:
	GameState.activated_crystals.append("far_away")
	assert_eq(_crystal()._indicator_text(), "OK Save · Back for the menu: Warp")
	KeyLabel.tv_remote = false
	assert_string_contains(_crystal()._indicator_text(), "W Warp", "CONTROL: a keyboard is told its key")


func test_choosing_it_opens_the_warp_menu_once_the_field_menu_is_gone() -> void:
	GameState.activated_crystals.append("far_away")
	_crystal()
	var gl = load("res://src/GameLoop.gd").new()
	add_child_autofree(gl)
	gl.current_state = gl.LoopState.EXPLORATION
	gl._create_party()
	gl._open_overworld_menu()
	await wait_process_frames(3)
	assert_not_null(gl._overworld_menu, "PRECONDITION: the field menu is up")
	gl._overworld_menu._handle_menu_action("crystal_warp")
	await wait_process_frames(6)
	var found: Array = get_tree().root.find_children("*", "FastTravelMenu", true, false)
	assert_eq(found.size(), 1, "the warp menu is up")
	for menu in found:
		var said: Array = menu.find_children("*", "Label", true, false).map(func(l): return l.text)
		assert_eq(said.filter(func(t): return t.contains("W to page") or t.contains("()")), [], "and names no key a remote lacks")
		menu.closed.emit()
	await wait_process_frames(2)


func test_a_warp_row_with_no_crystal_left_does_nothing() -> void:
	var gl = load("res://src/GameLoop.gd").new()
	add_child_autofree(gl)
	await gl._warp_from_the_menu()
	assert_eq(get_tree().root.find_children("*", "FastTravelMenu", true, false).size(), 0)
