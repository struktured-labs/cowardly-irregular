extends GutTest

## #525: a silenced caster's field cast is refused (silence blocks casting), but the Abilities menu still opened the
## target picker for a silenced cleric's Cure: the player chose a target, confirmed, and only then heard no. The menu
## now asks FieldCast.caster_refusal first and says why at once.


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


func test_a_silenced_cleric_gets_no_picker_and_hears_why() -> void:
	var cleric := _pc("Cleric")
	cleric.learned_abilities.append("cure")
	cleric.add_status("silence")
	var hurt := _pc("Fighter", 20)
	var menu = await _menu_on_cure(cleric, [cleric, hurt])
	assert_not_null(menu, "PRECONDITION: cure is in the cleric's list")
	if menu == null:
		return
	menu._begin_cast()
	assert_false(menu._picking, "no target picker for a cast that can never land")
	assert_true(str(_toasts()).contains("silenced"), "the menu says why: " + str(_toasts()))
	assert_eq(hurt.current_hp, 20)
	assert_eq(cleric.current_mp, 50)


## CONTROL: the same cleric without the silence gets the picker.
func test_without_silence_the_picker_opens() -> void:
	var cleric := _pc("Cleric")
	cleric.learned_abilities.append("cure")
	var hurt := _pc("Fighter", 20)
	var menu = await _menu_on_cure(cleric, [cleric, hurt])
	assert_not_null(menu, "PRECONDITION: cure is in the cleric's list")
	if menu == null:
		return
	menu._begin_cast()
	assert_true(menu._picking, "Cure opens the target picker")
	assert_false(str(_toasts()).contains("silenced"), str(_toasts()))


## The detail line and footer as the player sees them with Cure selected.
func _readout(menu) -> Dictionary:
	menu._build_ui()
	await get_tree().process_frame
	var field = menu.find_child("FieldUse", true, false)
	var footer = menu.find_child("Footer", true, false)
	return {"field": field.text if field != null else "<none>", "footer": footer.text if footer != null else "<none>"}


## The menu no longer offers what it will refuse: the detail says the Cleric is silenced, and the footer drops Cast.
func test_a_silenced_cleric_is_not_shown_cure_as_castable() -> void:
	var cleric := _pc("Cleric")
	cleric.learned_abilities.append("cure")
	cleric.add_status("silence")
	var menu = await _menu_on_cure(cleric, [cleric, _pc("Fighter", 20)])
	assert_not_null(menu, "PRECONDITION: cure is in the cleric's list")
	if menu == null:
		return
	var r: Dictionary = await _readout(menu)
	assert_true(str(r["field"]).contains("silenced"), "the detail says why: " + str(r["field"]))
	assert_false(str(r["field"]).contains("Usable here"), str(r["field"]))
	assert_false(str(r["footer"]).contains("Cast"), "the footer offers no Cast: " + str(r["footer"]))


## CONTROL: unsilenced, the same spell reads Usable here and the footer offers Cast.
func test_without_silence_cure_reads_usable_and_castable() -> void:
	var cleric := _pc("Cleric")
	cleric.learned_abilities.append("cure")
	var menu = await _menu_on_cure(cleric, [cleric, _pc("Fighter", 20)])
	assert_not_null(menu, "PRECONDITION: cure is in the cleric's list")
	if menu == null:
		return
	var r: Dictionary = await _readout(menu)
	assert_eq(str(r["field"]), "Usable here")
	assert_true(str(r["footer"]).contains("Cast"), str(r["footer"]))
