extends GutTest

## A phone's field has no L and R to press together, so Auto-Heal gets a button of its own, only while it would help.

const VG := preload("res://src/ui/VirtualGamepad.gd")

var _pad
var _hurt: Combatant
var _party: Array = []
var _bag: Array = []
var _sent: Array = []


func before_each() -> void:
	assert_true(RealPads.none(), "PRECONDITION: no pad attached")
	_sent.clear()
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	add_child_autofree(sv)
	_pad = VG.new()
	sv.add_child(_pad)
	var cleric := _pc("Cleric", 60)
	cleric.learned_abilities.append("cure")
	_hurt = _pc("Fighter", 0)
	_party = [cleric, _hurt]


func after_each() -> void:
	if get_tree().root.window_input.is_connected(_note):
		get_tree().root.window_input.disconnect(_note)
	Input.action_release("field_auto_heal")
	if is_instance_valid(_pad):
		_pad._hide_pad()
	RealPads.touch_pad = false
	RealPads.touch_words = {}
	Input.emulate_mouse_from_touch = true


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": cname.to_lower()}
	add_child_autofree(c)
	c.current_hp = 1000
	c.current_mp = mp
	return c


func _asked_now() -> bool:
	_pad._healing_asked_ms = -VG.HEAL_POLL_MS
	return _pad._healing_helps(_party)


func test_it_shows_only_while_it_would_help() -> void:
	assert_false(_asked_now(), "everyone is fine")
	_hurt.current_hp = 700
	assert_true(_asked_now(), "someone is hurt and the Cleric knows Cure")
	_party[0].current_mp = 0
	assert_false(_asked_now(), "hurt, but nobody can pay for it")


func _names(context: String) -> Array:
	return TouchLayout.plan(Vector2(844, 390), Rect2(75, 0, 693, 390), context, 1.0)["buttons"].map(func(b): return b["name"])


func test_only_the_healing_field_has_the_button() -> void:
	for context in TouchLayout.CONTEXTS:
		assert_eq(_names(context).has("heal"), context.ends_with("_heal"), context)


func _note(event: InputEvent) -> void:
	_sent.append(event)


func test_a_tap_presses_auto_heal_and_lets_go() -> void:
	_pad._buttons = {"field_auto_heal": {"name": "heal", "button": JOY_BUTTON_INVALID, "word": "Heal", "tone": "turn", "pos": Vector2(100, 100), "radius": 50.0, "pressed": false}}
	get_tree().root.window_input.connect(_note)
	_pad._send_button("field_auto_heal", true)
	_pad._send_button("field_auto_heal", false)
	Input.flush_buffered_events()
	await get_tree().process_frame
	var heals: Array = _sent.filter(func(e): return e.is_action("field_auto_heal"))
	assert_eq(heals.map(func(e): return e.is_pressed()), [true, false])
	assert_eq(_sent.filter(func(e): return e is InputEventJoypadButton).size(), 0, "and no pad button that means something else")
