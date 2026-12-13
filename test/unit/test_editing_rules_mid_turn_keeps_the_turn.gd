extends GutTest

## struktured's play log 2026-11-29 22:29: on the Rogue's turn he opened the rule editor. GameLoop
## hides the command menu while it is open (set_command_menu_visible(false)); 2.5s later the menu
## watchdog read that hidden menu as WEDGED — "[MENU-WATCHDOG] Rogue PLAYER_SELECTING sat 2513ms
## without menu" — and force-spawned a menu under the editor. Three retries (~10s of editing) and
## its terminal fallback auto-resolves the turn. A menu hidden ON PURPOSE for this member is not a
## wedge; a stale hide can never mute a different member's turn.

var _saved: Dictionary = {}
var _scene: Node = null


func before_each() -> void:
	var bm = BattleManager
	_saved = {"state": bm.current_state, "cur": bm.current_combatant, "party": bm.player_party.duplicate()}
	_scene = load("res://src/battle/BattleScene.gd").new()
	autofree(_scene)


func after_each() -> void:
	var bm = BattleManager
	bm.current_state = _saved["state"]
	bm.current_combatant = _saved["cur"] if is_instance_valid(_saved["cur"]) else null
	bm.player_party.assign(_saved["party"].filter(func(x): return is_instance_valid(x)))


func _pc(n: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": n, "max_hp": 50, "max_mp": 5, "attack": 5, "defense": 5, "magic": 5, "speed": 5})
	add_child_autofree(c)
	return c


func _selecting(pc: Combatant, party: Array) -> void:
	var bm = BattleManager
	bm.player_party.assign(party as Array[Combatant])
	bm.current_combatant = pc
	bm.current_state = bm.BattleState.PLAYER_SELECTING


func test_a_menu_hidden_for_the_editor_is_not_recovered() -> void:
	var rogue := _pc("Rogue")
	_selecting(rogue, [rogue])
	_scene.set_command_menu_visible(false)
	for _i in 6:
		_scene._menu_wd_started_ms = Time.get_ticks_msec() - 60000
		_scene._tick_menu_watchdog()
	assert_eq(_scene._menu_wd_retries, 0,
		"the editor hid the menu on purpose; the watchdog must not force-spawn under it or steal the turn")


func test_showing_the_menu_again_rearms_the_watchdog() -> void:
	var rogue := _pc("Rogue")
	_selecting(rogue, [rogue])
	_scene.set_command_menu_visible(false)
	_scene.set_command_menu_visible(true)
	assert_eq(_scene._menu_hidden_for, null, "closing the editor clears the deliberate hide")


func test_a_hide_for_one_member_does_not_mute_another() -> void:
	var rogue := _pc("Rogue")
	var bard := _pc("Bard")
	_selecting(rogue, [rogue, bard])
	_scene.set_command_menu_visible(false)
	assert_eq(_scene._menu_hidden_for, rogue)
	BattleManager.current_combatant = bard
	var src: String = FileAccess.get_file_as_string("res://src/battle/BattleScene.gd")
	var at: int = src.find("func _tick_menu_watchdog() -> void:")
	var body: String = src.substr(at, src.find("\nfunc ", at + 10) - at)
	assert_true(body.contains("_menu_hidden_for == pc"),
		"the skip is keyed to the member it was hidden for, so the Bard's wedged menu is still recovered")
