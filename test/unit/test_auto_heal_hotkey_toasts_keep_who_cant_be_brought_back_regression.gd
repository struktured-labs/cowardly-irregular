extends GutTest

## #525: the H hotkey shows at most Toast.MAX_STACK lines and kept only the headline and the LAST line. A busy
## result put "Rogue can't be brought back" just before "still hurt", so it was the line dropped. Both now stay.


var _host: Control


func before_each() -> void:
	_clear_toasts()
	_host = Control.new()
	_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(_host)


func after_each() -> void:
	_clear_toasts()


func _clear_toasts() -> void:
	for l in Toast._active_layers:
		if is_instance_valid(l):
			l.free()
	Toast._active_layers.clear()


## The text of every toast still on screen, in stack order: what the hotkey player actually reads.
func _shown() -> Array:
	var out: Array = []
	for l in Toast._active_layers:
		if is_instance_valid(l) and (l as CanvasLayer).visible:
			var lbl := l.get_node_or_null("Text") as Label
			if lbl != null:
				out.append(lbl.text)
	return out


func _pc(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	add_child_autofree(c)
	c.current_mp = mp
	return c


## A revive, a cure and items happen, a member is permakilled, and wounds are left: more lines than the stack.
func _busy(gone: bool) -> Array:
	var cleric := _pc("Cleric", 0)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", 0)
	fighter.current_hp = 0
	fighter.is_alive = false
	var mage := _pc("Mage", 0)
	mage.add_status("poison")
	var bard := _pc("Bard", 0)
	bard.current_hp = 500
	cleric.inventory["phoenix_down"] = 1
	cleric.inventory["antidote"] = 1
	cleric.inventory["potion"] = 1
	var p := [cleric, fighter, mage, bard]
	if gone:
		var rogue := _pc("Rogue", 0)
		rogue.current_hp = 0
		rogue.is_alive = false
		rogue.status_effects.append("permakilled")
		assert_false(rogue.can_be_revived(), "PRECONDITION: permakilled can't be revived")
		p.append(rogue)
	return p


func test_a_busy_hotkey_readout_keeps_who_cant_be_brought_back() -> void:
	var r := AutoHeal.run(_busy(true))
	var lines: Array = r["lines"]
	assert_true(r["ok"], str(r["text"]))
	assert_gt(lines.size(), Toast.MAX_STACK, "PRECONDITION: more lines than the stack: " + str(lines))
	assert_true(lines.has("Rogue can't be brought back"), "PRECONDITION: the readout names them: " + str(lines))
	AutoHeal.announce(_host, r)
	var shown := _shown()
	assert_eq(shown.size(), Toast.MAX_STACK, str(shown))
	assert_eq(shown[0], lines[0], "the headline stays: " + str(shown))
	assert_true(shown.has("Rogue can't be brought back"), "the toasts name them: " + str(shown))
	assert_eq(shown.back(), lines.back(), "what is still left stays last: " + str(shown))


## CONTROL: a result without a tail count (one closing line) keeps the headline, the details in order and the last
## line, exactly as before.
func test_a_result_with_one_closing_line_is_toasted_as_before() -> void:
	var lines := ["Auto-Heal: 142 MP spent", "Revived Rogue (250/1000 HP)", "Fighter +812, Cleric +377",
		"Cured Mage (poison, blind)", "Used Phoenix Down x1, Hi-Potion x1", "Out of MP and items: 1 still hurt"]
	assert_gt(lines.size(), Toast.MAX_STACK, "PRECONDITION: more lines than the stack")
	AutoHeal.announce(_host, {"ok": true, "text": "", "lines": lines})
	var want: Array = lines.slice(0, Toast.MAX_STACK - 1)
	want.append(lines.back())
	assert_eq(_shown(), want, "the headline, the details in order, the last line")
