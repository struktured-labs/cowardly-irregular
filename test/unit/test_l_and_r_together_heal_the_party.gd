extends GutTest

## struktured 2026-12-24: L + R together on the field is Auto-Heal, and never Party Chat (L) or the companion (R) on the way.
## Two fingers never land in the same frame, so a shoulder alone acts when it is let go.

const UNLOCK := "cutscene_flag_chapter1_complete"
const VIEWED := "party_chat_viewed_world1_chapter2"
const COMPANION := CompanionData.FLAG_WITH_PARTY
const L := JOY_BUTTON_LEFT_SHOULDER
const R := JOY_BUTTON_RIGHT_SHOULDER

var _gl
var _hurt: Combatant
var _held: Dictionary = {}


func before_each() -> void:
	_held.clear()
	for k in [UNLOCK, VIEWED, COMPANION]:
		if GameState.game_constants.has(k):
			_held[k] = GameState.game_constants[k]
	GameState.game_constants[UNLOCK] = true
	GameState.game_constants.erase(VIEWED)
	GameState.game_constants[COMPANION] = true
	_gl = load("res://src/GameLoop.gd").new()
	add_child_autofree(_gl)
	var explore := Node.new()
	add_child_autofree(explore)
	_gl._exploration_scene = explore
	_gl._current_map_id = "overworld"
	_gl.current_state = _gl.LoopState.EXPLORATION
	for i in 3:
		await get_tree().process_frame
	var cleric := _pc("Cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	_hurt = _pc("Fighter", 1000, 0)
	_hurt.current_hp = 900
	_gl.party.clear()
	_gl.party.append(cleric)
	_gl.party.append(_hurt)
	assert_true(_gl._field_takes_a_shoulder(), "PRECONDITION: the field is open")
	assert_true(PartyChatSystem.has_available_chats(), "PRECONDITION: a chat is on offer")
	assert_true(CompanionAsk.is_available(), "PRECONDITION: the companion is with the party")


func after_each() -> void:
	InputLockManager.pop_lock("shoulder_test")
	for k in [UNLOCK, VIEWED, COMPANION]:
		if _held.has(k):
			GameState.game_constants[k] = _held[k]
		else:
			GameState.game_constants.erase(k)


func _pc(cname: String, hp: int, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": cname.to_lower()}
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = mp
	return c


func _shoulder(index: JoyButton, down: bool, device: int = 0) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = index
	e.pressed = down
	e.pressure = 1.0 if down else 0.0
	_gl._input(e)


func _healed() -> bool:
	return _hurt.current_hp > 900


func _chat() -> bool:
	return _gl._party_chat_menu != null and is_instance_valid(_gl._party_chat_menu)


func _ask() -> bool:
	return _gl._companion_ask_menu != null and is_instance_valid(_gl._companion_ask_menu)


func test_together_they_heal_and_open_nothing_in_either_order() -> void:
	for order in [[L, R], [R, L]]:
		_hurt.current_hp = 900
		_gl.party[0].current_mp = 60
		_shoulder(order[0], true)
		assert_false(_healed() or _chat() or _ask(), "the first alone does nothing yet")
		_shoulder(order[1], true)
		assert_true(_healed(), "the second heals at once")
		_shoulder(order[0], false)
		_shoulder(order[1], false)
		assert_false(_chat() or _ask(), "and letting go opens nothing")


func test_l_alone_opens_party_chat_when_let_go() -> void:
	_shoulder(L, true)
	assert_false(_chat(), "not yet")
	_shoulder(L, false)
	assert_true(_chat())
	assert_false(_healed())


func test_r_alone_asks_the_companion_when_let_go() -> void:
	_shoulder(R, true)
	assert_false(_ask(), "not yet")
	_shoulder(R, false)
	assert_true(_ask())
	assert_false(_healed())


func test_one_shoulder_works_again_after_a_heal() -> void:
	for b in [L, R]:
		_shoulder(b, true)
	_hurt.current_hp = 900
	_shoulder(R, false)
	_shoulder(R, true)
	assert_false(_healed(), "L still down: one squeeze heals once")
	_shoulder(R, false)
	_shoulder(L, false)
	assert_false(_chat() or _ask())
	_shoulder(L, true)
	_shoulder(L, false)
	assert_true(_chat(), "both up, so L is itself again")


func _both() -> void:
	for b in [L, R]:
		_shoulder(b, true)
	for b in [L, R]:
		_shoulder(b, false)


func test_nothing_happens_where_the_field_takes_no_press() -> void:
	for state in ["BATTLE", "CUTSCENE", "AUTOGRIND", "TITLE"]:
		_gl.current_state = _gl.LoopState[state]
		_both()
		assert_false(_healed() or _chat() or _ask(), state)
	_gl.current_state = _gl.LoopState.EXPLORATION
	_gl._transition_in_progress = true
	_both()
	assert_false(_healed() or _chat() or _ask(), "a map change")
	_gl._transition_in_progress = false
	InputLockManager.push_lock("shoulder_test")
	_both()
	assert_false(_healed() or _chat() or _ask(), "a scene or a dialogue")
	InputLockManager.pop_lock("shoulder_test")
	_both()
	assert_true(_healed(), "CONTROL: and the same press heals once all that is over")


func test_the_field_menu_keeps_its_shoulders() -> void:
	_gl._open_overworld_menu()
	for i in 3:
		await get_tree().process_frame
	_both()
	assert_false(_healed() or _chat() or _ask())


func test_a_shoulder_held_into_a_fight_is_forgotten() -> void:
	_shoulder(L, true)
	_gl.current_state = _gl.LoopState.BATTLE
	_shoulder(L, false)
	assert_false(_chat(), "let go in the fight")
	_gl.current_state = _gl.LoopState.EXPLORATION
	_shoulder(R, true)
	assert_false(_healed(), "and R afterwards is R alone")


func test_a_shoulder_pressed_in_a_fight_does_nothing_on_the_field() -> void:
	for side in [L, R]:
		_gl.current_state = _gl.LoopState.BATTLE
		_shoulder(side, true)
		_gl.current_state = _gl.LoopState.EXPLORATION
		_shoulder(side, false)
		assert_false(_chat() or _ask(), "the last Defer or Advance of the fight, let go outside")
	_shoulder(L, true)
	_shoulder(L, false)
	assert_true(_chat(), "CONTROL: a whole press on the field still opens it")


func test_a_pad_unplugged_mid_press_leaves_nothing_down() -> void:
	_shoulder(L, true)
	_gl._on_pad_came_or_went(0, false)
	_shoulder(R, true)
	assert_false(_healed())


func test_two_pads_do_not_make_one_chord() -> void:
	_shoulder(L, true, 0)
	_shoulder(R, true, 1)
	assert_false(_healed())


class StandIn extends SavePoint:
	var warps := 0
	func _ready() -> void:
		add_to_group("save_points")
		_player_in_zone = true
	func _process(_d: float) -> void:
		pass
	func _open_fast_travel() -> bool:
		warps += 1
		return true


func test_at_a_crystal_r_warps_and_the_chord_still_heals() -> void:
	var crystal := StandIn.new()
	add_child_autofree(crystal)
	var e := InputEventJoypadButton.new()
	e.button_index = R
	e.pressed = true
	assert_true(e.is_action_pressed("battle_advance"), "PRECONDITION: R is the crystal's warp button")
	crystal._last_fasttrav_ms = -1000
	crystal._input(e)
	assert_eq(crystal.warps, 0, "pressed: it waits")
	_both()
	assert_eq(crystal.warps, 0, "both: it heals, no warp")
	assert_true(_healed())
	_shoulder(R, true)
	_shoulder(R, false)
	assert_eq(crystal.warps, 1, "R alone warps")
	assert_false(_ask(), "and asks nobody")


func test_the_help_screen_names_both_shoulders() -> void:
	var row := ""
	for line in HowToPlayOverlay.build_text().split("\n"):
		if line.contains("Auto-Heal the party"):
			row = line
	assert_string_contains(row, "L + R together")
	assert_string_contains(row, "H")


func test_another_pads_release_does_not_open_chat_or_steal_a_chord() -> void:
	_shoulder(L, true, 1)
	_shoulder(L, false, 2)
	assert_false(_chat(), "only the pad that pressed L can open chat on release")
	_shoulder(R, true, 1)
	assert_true(_healed(), "the first pad still holds L")


func test_overlapping_left_presses_keep_their_own_releases() -> void:
	_shoulder(L, true, 1)
	_shoulder(L, true, 2)
	_shoulder(R, true, 1)
	assert_true(_healed(), "the second pad cannot overwrite the first pad's L")
	_shoulder(L, false, 2)
	assert_true(_chat(), "only the first pad spent its L on healing")
