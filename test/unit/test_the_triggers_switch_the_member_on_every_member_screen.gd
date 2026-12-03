extends GutTest

## struktured 2026-11-30: "I prefer L2/R2" for switching the party member, then "both L/R and L2/R2 doing it is fine", then
## "page flipping is important if there are tabs". So: ONE trigger pull steps the member on every member screen; where a
## screen pages a list, the L1/R1 buttons page it and do NOT step the member; and one press never does both. Abilities had
## it backwards (buttons = member, triggers = page) and the autobattle editor spent the triggers on add-AND / Simulate.

const OverworldScript = preload("res://src/ui/OverworldMenu.gd")
const PartyScript = preload("res://src/ui/PartyStatusScreen.gd")
const StatusScript = preload("res://src/ui/StatusMenu.gd")
const JobScript = preload("res://src/ui/JobMenu.gd")
const AbilitiesScript = preload("res://src/ui/AbilitiesMenu.gd")
const EquipScript = preload("res://src/ui/EquipmentMenu.gd")
const AB_EDITOR := "res://src/ui/autobattle/AutobattleGridEditor.gd"

var _abs
var _profiles_backup: Dictionary = {}
var _saved_persist: bool = false


func before_each() -> void:
	_saved_persist = AutobattleSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true
	_abs = get_tree().root.get_node_or_null("AutobattleSystem")
	_profiles_backup = (_abs.character_profiles as Dictionary).duplicate(true)


func after_each() -> void:
	var live: Dictionary = _abs.character_profiles
	live.clear()
	for k in _profiles_backup:
		live[k] = _profiles_backup[k]
	AutobattleSystem._test_disable_persistence = _saved_persist
	for a in ["battle_defer", "battle_advance"]:
		Input.action_release(a)


func _party(n: int) -> Array:
	var out: Array = []
	for i in n:
		var c := Combatant.new()
		c.combatant_name = "Member%d" % i
		add_child_autofree(c)
		out.append(c)
	return out


## One full trigger pull: past the deadzone, then back to rest (the release re-arms the one-step-per-pull latch).
func _pull(node: Node, right: bool) -> void:
	for v in [1.0, 0.0]:
		var ev := InputEventJoypadMotion.new()
		ev.axis = JOY_AXIS_TRIGGER_RIGHT if right else JOY_AXIS_TRIGGER_LEFT
		ev.axis_value = v
		node._input(ev)


func _shoulder(node: Node, right: bool) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = JOY_BUTTON_RIGHT_SHOULDER if right else JOY_BUTTON_LEFT_SHOULDER
		ev.pressed = pressed
		node._input(ev)


func _key(node: Node, code: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		node._input(ev)


func test_the_floor_and_the_bindings_the_arms_press() -> void:
	var r := InputEventJoypadMotion.new()
	r.axis = JOY_AXIS_TRIGGER_RIGHT
	r.axis_value = 1.0
	assert_true(r.is_action_pressed("battle_advance"), "PRECONDITION: R2 binds battle_advance")
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_RIGHT_SHOULDER
	b.pressed = true
	assert_true(b.is_action_pressed("battle_advance"), "PRECONDITION: R1 binds battle_advance")
	for s in [AbilitiesScript, StatusScript, JobScript, EquipScript, PartyScript]:
		assert_true((s as GDScript).get_script_method_list().any(func(f): return str(f["name"]) in ["_cycle_character", "_cycle_member"]), "%s must keep its member step" % (s as GDScript).resource_path)
	assert_true(InputProfileManager.has_method("trigger_pair_hint"), "InputProfileManager.trigger_pair_hint must exist")


func test_a_trigger_pull_steps_the_member_on_status_jobs_equipment_and_party() -> void:
	var p := _party(3)
	var st = StatusScript.new()
	add_child_autofree(st)
	st.setup(p[0], p)
	_pull(st, true)
	assert_eq(st.character, p[1], "R2 on Status shows the next member")
	var jb = JobScript.new()
	add_child_autofree(jb)
	jb.setup(p[0], p)
	_pull(jb, false)
	assert_eq(jb.character, p[2], "L2 on the Jobs slot screen wraps to the previous member")
	var ps = PartyScript.new()
	add_child_autofree(ps)
	ps.setup(p, 0)
	ps.focused_index = 0
	_pull(ps, false)
	assert_eq(int(ps.focused_index), 2, "L2 on Party wraps to the last member")


func test_a_trigger_pull_steps_the_overworld_menus_member() -> void:
	var m = OverworldScript.new()
	add_child_autofree(m)
	m.visible = true
	m.modulate.a = 1.0
	m._submenu_open = false
	m.party = _party(4)
	m._menu_options = [{"id": "items", "label": "items", "enabled": true}]
	m._menu_cols = 1
	m._menu_per_col = 1
	m.selected_index = 0
	m.selected_character = 0
	_pull(m, true)
	assert_eq(m.selected_character, 1, "R2 on the field menu steps to the next member")


## The screen that had it backwards: a trigger steps the member, a shoulder BUTTON pages and leaves the member alone.
func test_abilities_triggers_step_the_member_and_its_buttons_do_not() -> void:
	var p := _party(3)
	var a = AbilitiesScript.new()
	add_child_autofree(a)
	a.setup(p[0], p)
	_shoulder(a, true)
	assert_eq(a.character, p[0], "R1 pages Abilities and must not step the member (one press never does both)")
	_pull(a, true)
	assert_eq(a.character, p[1], "R2 steps the member on Abilities")
	_pull(a, false)
	assert_eq(a.character, p[0], "L2 steps it back")
	_key(a, KEY_PAGEDOWN)
	assert_eq(a.character, p[0], "PgDn pages; it must not step the member")
	_key(a, KEY_W)
	assert_eq(a.character, p[1], "the keyboard's Advance key (W) steps the member, as on every member screen")


func test_the_abilities_footer_names_page_and_member_from_the_device() -> void:
	var p := _party(3)
	var a = AbilitiesScript.new()
	add_child_autofree(a)
	a.setup(p[0], p)
	await get_tree().process_frame
	var f: Label = a.find_child("Footer", true, false)
	assert_not_null(f, "PRECONDITION: the footer is built")
	if Input.get_connected_joypads().is_empty():
		assert_string_contains(f.text, "PgUp/PgDn: Page", "keyboard: PgUp/PgDn page")
		assert_string_contains(f.text, "%s/%s: Member" % [InputProfileManager.hint_for_action("battle_defer"), InputProfileManager.hint_for_action("battle_advance")], "keyboard: Q/W step the member")


func test_the_trigger_names_follow_the_pad_family() -> void:
	assert_eq(InputProfileManager.trigger_pair_hint("Xbox Series Controller"), "LT/RT")
	assert_eq(InputProfileManager.trigger_pair_hint("DualSense Wireless Controller"), "L2/R2")
	assert_eq(InputProfileManager.trigger_pair_hint("Nintendo Switch Pro Controller"), "ZL/ZR")
	if Input.get_connected_joypads().is_empty():
		assert_eq(InputProfileManager.trigger_pair_hint(), "", "no pad: no trigger name, the caller names the key")


func _editor(party: Array) -> Node:
	var ed: Node = load(AB_EDITOR).new()
	ed.size = Vector2(1280, 720)
	add_child_autofree(ed)
	await get_tree().process_frame
	ed.setup("hero", "Hero", party[0], party)
	await get_tree().process_frame
	return ed


## The editor spent the triggers on add-AND (L) and Simulate (R). The triggers now step the member; the buttons keep those jobs.
func test_the_autobattle_editor_switches_the_member_on_a_trigger_and_not_on_a_button() -> void:
	var p := _party(3)
	var ed: Node = await _editor(p)
	assert_eq(int(ed.current_party_index), 0, "CONTROL: the editor opens on the first member")
	_pull(ed, true)
	assert_eq(int(ed.current_party_index), 1, "R2 steps the editor to the next member")
	_pull(ed, false)
	assert_eq(int(ed.current_party_index), 0, "L2 steps it back")
	_shoulder(ed, false)
	assert_eq(int(ed.current_party_index), 0, "L1 keeps its own job (add-AND/split) and must not step the member")
