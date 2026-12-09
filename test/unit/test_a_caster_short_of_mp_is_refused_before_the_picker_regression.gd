extends GutTest

## #525: a Cleric short of MP for Cure was shown "Usable here" and offered Cast; the target picker opened, the player
## chose a target, and only then heard "Not enough MP". The menu now says so on the detail line and refuses up front.


func _pc(name: String, hp: int = 100, mp: int = 50) -> Combatant:
	var c := Combatant.new()
	c.combatant_name = name
	c.max_hp = 200
	c.current_hp = hp
	c.max_mp = 60
	c.current_mp = mp
	c.magic = 10
	c.is_alive = hp > 0
	autofree(c)
	return c


func before_each() -> void:
	_clear_toasts()


func after_each() -> void:
	_clear_toasts()


func _clear_toasts() -> void:
	for l in Toast._active_layers:
		if is_instance_valid(l):
			l.free()
	Toast._active_layers.clear()


func _toasts() -> Array:
	var out: Array = []
	for l in Toast._active_layers:
		if is_instance_valid(l):
			var lbl := l.get_node_or_null("Text") as Label
			if lbl != null:
				out.append(lbl.text)
	return out


## The menu with Cure selected for this cleric; null if Cure is not in the list.
func _menu_on_cure(cleric: Combatant, party: Array):
	var menu = load("res://src/ui/AbilitiesMenu.gd").new()
	menu.setup(cleric, party)
	add_child_autofree(menu)
	await get_tree().process_frame
	for i in range(menu._abilities_list.size()):
		if menu._abilities_list[i]["id"] == "cure":
			menu.selected_index = i
			return menu
	return null


## The detail line and footer as the player sees them with Cure selected.
func _readout(menu) -> Dictionary:
	menu._build_ui()
	await get_tree().process_frame
	var field = menu.find_child("FieldUse", true, false)
	var footer = menu.find_child("Footer", true, false)
	return {"field": field.text if field != null else "<none>", "footer": footer.text if footer != null else "<none>"}


func test_a_cleric_short_of_mp_gets_no_picker_and_hears_why() -> void:
	var cleric := _pc("Cleric")
	cleric.learned_abilities.append("cure")
	cleric.current_mp = JobSystem.get_ability_mp_cost(cleric, "cure") - 1
	var hurt := _pc("Fighter", 20)
	var menu = await _menu_on_cure(cleric, [cleric, hurt])
	assert_not_null(menu, "PRECONDITION: cure is in the cleric's list")
	if menu == null:
		return
	var r: Dictionary = await _readout(menu)
	assert_true(str(r["field"]).contains("Not enough MP"), "the detail says why: " + str(r["field"]))
	assert_false(str(r["footer"]).contains("Cast"), "the footer offers no Cast: " + str(r["footer"]))
	menu._begin_cast()
	assert_false(menu._picking, "no target picker for a cast that can't be paid for")
	assert_true(str(_toasts()).contains("Not enough MP"), "the menu says why: " + str(_toasts()))
	assert_eq(hurt.current_hp, 20)


## CONTROL at the boundary: exactly the cost in MP reads Usable here, offers Cast and opens the picker.
func test_exactly_enough_mp_still_casts() -> void:
	var cleric := _pc("Cleric")
	cleric.learned_abilities.append("cure")
	cleric.current_mp = JobSystem.get_ability_mp_cost(cleric, "cure")
	var menu = await _menu_on_cure(cleric, [cleric, _pc("Fighter", 20)])
	assert_not_null(menu, "PRECONDITION: cure is in the cleric's list")
	if menu == null:
		return
	var r: Dictionary = await _readout(menu)
	assert_eq(str(r["field"]), "Usable here")
	assert_true(str(r["footer"]).contains("Cast"), str(r["footer"]))
	menu._begin_cast()
	assert_true(menu._picking, "Cure opens the target picker")
