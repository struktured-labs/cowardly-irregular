extends GutTest

## A taunt ("taunted_<name>", from Provoke or a monster's Taunt/Lure) drew no badge: the icon row skipped it as "internal targeting", so a hero whose swing #736 now turns on the taunter had nothing on the panel to say why.

var _scene = null


func before_each() -> void:
	_scene = load("res://src/battle/BattleScene.gd").new()


func after_each() -> void:
	if _scene != null and is_instance_valid(_scene):
		_scene.free()
	_scene = null


func _combatant(statuses: Array, durations: Dictionary = {}) -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Hero"
	for s in statuses:
		c.status_effects.append(str(s))
	for k in durations:
		c.status_durations[k] = durations[k]
	return c


func _row_for(c: Combatant) -> HBoxContainer:
	var row := HBoxContainer.new()
	add_child_autofree(row)
	_scene._status_icon_containers[c] = row
	return row


func _badges(row: HBoxContainer) -> Array:
	var out: Array = []
	for ch in row.get_children():
		if ch.is_queued_for_deletion():
			continue
		for l in ch.get_children():
			if l is Label:
				out.append(l.text)
	return out


func test_the_subject_exposes_what_these_arms_drive() -> void:
	assert_true(_scene.has_method("_refresh_status_icons"), "the icon row's builder")
	assert_true("_status_icon_containers" in _scene, "the per-combatant row map")
	assert_true(_scene.STATUS_ICON_CONFIG.has("taunted"), "the one key every taunter's name folds to")


func test_a_taunted_hero_shows_a_taunt_badge_with_its_turns() -> void:
	var c := _combatant(["taunted_Crow"], {"taunted_Crow": 1})
	var row := _row_for(c)
	_scene._refresh_status_icons(c, false)
	assert_eq(_badges(row), ["TAUN 1"], "the taunt draws its own badge, counting the turns the status table holds")


func test_two_taunters_show_one_badge() -> void:
	var c := _combatant(["taunted_Crow", "taunted_Mimic"], {"taunted_Crow": 1, "taunted_Mimic": 2})
	var row := _row_for(c)
	_scene._refresh_status_icons(c, false)
	assert_eq(_badges(row).size(), 1, "one TAUN badge, not two nodes fighting over one name: %s" % str(_badges(row)))


func test_control_other_statuses_beside_a_taunt_still_draw() -> void:
	var c := _combatant(["stun", "taunted_Crow"], {"stun": 2, "taunted_Crow": 1})
	var row := _row_for(c)
	_scene._refresh_status_icons(c, false)
	assert_eq(_badges(row), ["STUN 2", "TAUN 1"], "CONTROL: the stun beside it is untouched")
