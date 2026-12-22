extends GutTest
## "Fighter loses muse_attack_up!": the two lines a buff is taken away on printed the row's internal id, or "Berserk" for a Battle Hymn.

const CombatantScript := preload("res://src/battle/Combatant.gd")

var _lines: Array[String] = []


func before_each() -> void:
	_lines.clear()
	BattleManager.battle_log_message.connect(_on_line)


func after_each() -> void:
	if BattleManager.battle_log_message.is_connected(_on_line):
		BattleManager.battle_log_message.disconnect(_on_line)


func _on_line(message: String) -> void:
	_lines.append(message)


func _person(who: String) -> Combatant:
	var c: Combatant = CombatantScript.new()
	c.combatant_name = who
	add_child_autofree(c)
	c.max_hp = 200
	c.current_hp = 200
	c.is_alive = true
	return c


func _line_after_dispel(hero: Combatant) -> String:
	_lines.clear()
	BattleManager._execute_support_ability(_person("Element"), {"id": "remove_element", "type": "support", "effect": "dispel_one"}, [hero])
	for l in _lines:
		if l.contains(" loses "):
			return l
	return ""


func test_an_internal_row_is_named_for_what_it_did() -> void:
	for row in [["muse_attack_up", "attack", "Attack Up"], ["iron_wall_def", "defense", "Defense Up"],
			["chaos_spd", "speed", "Speed Up"], ["enraged", "crit_rate", "Crit Rate Up"], ["Berserk", "attack", "Attack Up"]]:
		var hero := _person("Fighter")
		hero.add_buff(row[0], row[1], 1.2, 3)
		var line := _line_after_dispel(hero)
		assert_true(line.contains("Fighter loses %s!" % row[2]), "%s is announced as %s (got '%s')" % [row[0], row[2], line])
		assert_eq(hero.active_buffs.size(), 0, "CONTROL: the %s row really was removed" % row[0])


func test_a_named_row_keeps_its_name() -> void:
	var hero := _person("Fighter")
	hero.add_buff("Overhead Reduced", "speed", 1.2, 3)
	assert_true(_line_after_dispel(hero).contains("loses Overhead Reduced!"), "a row with its own name says it")


func test_a_status_is_shown_as_a_name() -> void:
	var hero := _person("Fighter")
	hero.add_status("physical_reflect", 3)
	assert_true(_line_after_dispel(hero).contains("loses Physical Reflect!"), "got %s" % str(_lines))


func test_optimization_names_what_it_removes() -> void:
	var src := FileAccess.get_file_as_string("res://src/battle/BattleManager.gd")
	var at := src.find("func _apply_strip_buffs_on_round_start")
	assert_gt(at, -1, "FLOOR: the round-start strip exists")
	var body := src.substr(at, src.find("\nfunc ", at + 1) - at)
	assert_true(body.contains("StatusNames.buff_label("), "Optimization's line goes through the same label")
	assert_false(body.contains('.get("effect", "buff")'), "and never prints the raw row id")
