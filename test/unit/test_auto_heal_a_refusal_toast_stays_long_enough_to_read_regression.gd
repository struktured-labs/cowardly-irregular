extends GutTest

## #525: on the H hotkey a refusal is the whole explanation of why nothing happened, often a long sentence, yet it
## went up as a default warning toast: 2 s held, gone ~2.8 s after it appeared, while each detail line of a success
## is held 4 s. The refusal is now held at least as long, and longer for a long sentence.
## Time is counted in GAME seconds frame by frame (Engine.time_scale sped up), never by a wall-clock wait.

const LONG := "Cleric is silenced, and there's nothing to cure it with; nobody knows a revival spell for Fighter. Rogue can't be brought back."

var _host: Control


func before_each() -> void:
	_clear_toasts()
	_host = Control.new()
	_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(_host)


func after_each() -> void:
	Engine.time_scale = 1.0
	_clear_toasts()


func _clear_toasts() -> void:
	for l in Toast._active_layers:
		if is_instance_valid(l):
			l.free()
	Toast._active_layers.clear()


func _on_screen(text: String) -> bool:
	for l in Toast._active_layers:
		if is_instance_valid(l) and (l as CanvasLayer).visible:
			var lbl := l.get_node_or_null("Text") as Label
			if lbl != null and lbl.text == text:
				return true
	return false


## Let `seconds` of game time pass, sped up; false if the frame bound ran out first.
func _advance(seconds: float) -> bool:
	Engine.time_scale = 8.0
	var t := 0.0
	for _i in range(20000):
		await get_tree().process_frame
		t += get_process_delta_time()
		if t >= seconds:
			Engine.time_scale = 1.0
			return true
	Engine.time_scale = 1.0
	return false


func test_a_short_refusal_outlasts_a_default_toast() -> void:
	var c := Combatant.new()
	c.initialize({"name": "Fighter", "max_hp": 1000, "max_mp": 0, "attack": 10, "defense": 10, "magic": 1, "speed": 10})
	add_child_autofree(c)
	var r := AutoHeal.run([c])
	assert_false(r["ok"], "PRECONDITION: nothing to do is a refusal: " + str(r["text"]))
	var why := str(r["text"])
	AutoHeal.announce(_host, r)
	assert_true(_on_screen(why), "PRECONDITION: the refusal is shown")
	assert_true(await _advance(3.5), "PRECONDITION: 3.5 s of game time passed")
	assert_true(_on_screen(why), "the refusal is still up 3.5 s later, as a detail line would be: " + why)


func test_a_long_refusal_is_held_long_enough_to_read() -> void:
	AutoHeal.announce(_host, {"ok": false, "text": LONG, "lines": [LONG]})
	assert_true(_on_screen(LONG), "PRECONDITION: the refusal is shown")
	assert_true(await _advance(7.0), "PRECONDITION: 7 s of game time passed")
	assert_true(_on_screen(LONG), "a %d-character refusal is still up 7 s later" % LONG.length())


## CONTROL: the clock really moves. A success headline is a default toast and is gone by 3.5 s; its detail line is held 4 s.
func test_the_clock_retires_a_default_toast_and_keeps_a_detail_line() -> void:
	AutoHeal.announce(_host, {"ok": true, "lines": ["Auto-Heal: 12 MP spent", "Fighter +300"]})
	assert_true(_on_screen("Auto-Heal: 12 MP spent"), "PRECONDITION: the headline is shown")
	assert_true(await _advance(3.5), "PRECONDITION: 3.5 s of game time passed")
	assert_false(_on_screen("Auto-Heal: 12 MP spent"), "the default 2 s headline is gone by 3.5 s")
	assert_true(_on_screen("Fighter +300"), "the 4 s detail line is still up")
