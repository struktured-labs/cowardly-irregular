extends GutTest

## Ring-expressible autogrind conditions: N fallen, HP%/AP thresholds, enemy HP, and a
## member_status rule that still has its status name after being picked from the type ring.


var _system
var _party: Array[Combatant] = []


func before_each() -> void:
	_system = preload("res://src/autogrind/AutogrindSystem.gd").new()
	add_child_autofree(_system)
	_system._test_disable_persistence = true
	_system._eval_enemy_party = null
	_party.clear()
	for spec in [["cleric", 100], ["mage", 80], ["fighter", 120]]:
		var c := Combatant.new()
		c.initialize({
			"name": str(spec[0]).capitalize(), "max_hp": int(spec[1]), "max_mp": 40,
			"attack": 10, "defense": 10, "magic": 10, "speed": 10
		})
		c.job = {"id": str(spec[0])}
		c.current_ap = 0
		add_child_autofree(c)
		_party.append(c)


func after_each() -> void:
	_system._eval_enemy_party = null


func _cond(d: Dictionary) -> bool:
	return _system._evaluate_party_condition(_party, d)


func test_fallen_count_is_false_when_everyone_stands() -> void:
	assert_false(_cond({"type": "fallen_count", "op": ">=", "value": 1}),
		"nobody is down — fallen_count >= 1 must be false")


func test_fallen_count_tracks_how_many_are_down() -> void:
	_party[0].is_alive = false
	assert_true(_cond({"type": "fallen_count", "op": ">=", "value": 1}),
		"one ally down must satisfy fallen >= 1")
	assert_false(_cond({"type": "fallen_count", "op": ">=", "value": 2}),
		"one ally down must not satisfy fallen >= 2 — that is the rule the boolean member_dead could not express")
	_party[1].is_alive = false
	assert_true(_cond({"type": "fallen_count", "op": ">=", "value": 2}),
		"two down must satisfy fallen >= 2")


func test_party_hp_min_fires_at_the_ring_thresholds() -> void:
	## The ring offers 25 / 50 / 75. A member at 20% is below 25 and 50, not below... wait they are
	## below all three if at 20. Put them at 40%: below 50 and 75, not below 25.
	_party[0].current_hp = 40  # cleric 40/100
	assert_false(_cond({"type": "party_hp_min", "op": "<", "value": 25}),
		"lowest HP is 40% — must not fire at the 25% ring stop")
	assert_true(_cond({"type": "party_hp_min", "op": "<", "value": 50}),
		"lowest HP is 40% — must fire at the 50% ring stop")
	assert_true(_cond({"type": "party_hp_min", "op": "<", "value": 75}),
		"lowest HP is 40% — must fire at the 75% ring stop")


func test_member_hp_any_ally_uses_the_lowest_living() -> void:
	_party[1].current_hp = 16  # mage 16/80 = 20%
	assert_true(_cond({"type": "member_hp", "op": "<", "value": 25}),
		"with no member key, any living ally below 25% must match")
	assert_false(_cond({"type": "member_hp", "member": "cleric", "op": "<", "value": 25}),
		"the named cleric is full — the fine tier must not ride the mage's HP")


func test_enemy_hp_min_is_false_without_a_battle() -> void:
	assert_false(_cond({"type": "enemy_hp_min", "op": "<", "value": 25}),
		"between battles there are no enemies — the condition must stay false, not invent a 0%")


func test_enemy_hp_min_reads_the_lowest_living_foe() -> void:
	var healthy := Combatant.new()
	healthy.initialize({"name": "Brute", "max_hp": 100, "max_mp": 1, "attack": 1, "defense": 1, "magic": 1, "speed": 1})
	var weak := Combatant.new()
	weak.initialize({"name": "Whelp", "max_hp": 100, "max_mp": 1, "attack": 1, "defense": 1, "magic": 1, "speed": 1})
	add_child_autofree(healthy)
	add_child_autofree(weak)
	# Combatant._ready() fills HP; wound them after they enter the tree.
	healthy.current_hp = 80
	weak.current_hp = 20
	_system._eval_enemy_party = [healthy, weak]
	assert_true(_cond({"type": "enemy_hp_min", "op": "<", "value": 25}),
		"a living enemy at 20% must satisfy Enemy HP < 25")
	assert_false(_cond({"type": "enemy_hp_min", "op": "<", "value": 10}),
		"20% must not satisfy < 10")
	weak.is_alive = false
	weak.current_hp = 0
	assert_false(_cond({"type": "enemy_hp_min", "op": "<", "value": 25}),
		"a corpse does not count — the remaining foe is at 80%")


func test_party_ap_min_and_member_ap_compare_current_ap() -> void:
	_party[0].current_ap = 3
	_party[1].current_ap = 1
	_party[2].current_ap = 4
	assert_true(_cond({"type": "party_ap_min", "op": "<", "value": 2}),
		"lowest living AP is 1 — must satisfy < 2")
	assert_false(_cond({"type": "party_ap_min", "op": ">=", "value": 2}),
		"lowest living AP is 1 — must not satisfy >= 2")
	assert_true(_cond({"type": "member_ap", "member": "cleric", "op": ">=", "value": 2}),
		"the cleric has 3 AP")
	assert_false(_cond({"type": "member_ap", "member": "mage", "op": ">=", "value": 2}),
		"the mage has 1 AP — the named member must be the one compared")


func test_the_new_types_validate_and_describe() -> void:
	for t in ["fallen_count", "enemy_hp_min", "party_ap_min", "member_ap"]:
		assert_true(AutogrindSystem.PARTY_CONDITION_TYPES.has(t),
			"grammar must list %s so the ring can offer it" % t)
		var defaults: Dictionary = AutogrindSystem.condition_defaults_for(t)
		var rule := {
			"conditions": [{"type": t, "op": defaults.get("op", ">="), "value": defaults.get("value", 1)}],
			"actions": [{"type": "stop_grinding"}],
		}
		var errors: Array = _system.validate_rule(rule)
		assert_eq(errors.size(), 0, "%s must validate with its seeded defaults — got %s" % [t, str(errors)])
		var words: String = _system.describe_condition(rule["conditions"][0])
		assert_false(words == t, "describe_condition must have an arm for %s, not echo the raw id" % t)


func test_picking_member_status_from_the_type_table_keeps_a_real_status() -> void:
	## The ring used to honor has_value false and erase `value`, so a freshly picked status rule
	## asked has_status("") and could never fire.
	var ui_script := load("res://src/ui/autogrind/AutogrindUI.gd")
	var cond := {"type": "always"}
	var entry: Dictionary = {}
	for t in ui_script.CONDITION_TYPES:
		if str(t["id"]) == "member_status":
			entry = t
			break
	assert_false(entry.is_empty(), "the ring must offer Member Status")
	# Call the same seeder the ring uses, without instancing the full console.
	# _set_condition_type is an instance method — instantiate a bare node.
	var ui: Node = ui_script.new()
	add_child_autofree(ui)
	ui._set_condition_type(cond, entry)
	assert_eq(str(cond.get("type", "")), "member_status")
	assert_eq(typeof(cond.get("value", 0)), TYPE_STRING,
		"picking Member Status from the ring must seed a status NAME, not a number")
	assert_true(ui_script.member_status_ring().has(str(cond["value"])),
		"the seeded status must be one the status ring can land on")


func test_the_ring_offers_the_new_types_and_hp_stops() -> void:
	var ui := load("res://src/ui/autogrind/AutogrindUI.gd")
	var ids: Array = []
	for t in ui.CONDITION_TYPES:
		ids.append(str(t["id"]))
	for need in ["fallen_count", "enemy_hp_min", "party_ap_min", "member_ap"]:
		assert_true(ids.has(need), "the condition ring must offer %s" % need)
	assert_eq(ui.HP_PERCENT_RING, [25, 50, 75],
		"the threshold ring is the 25/50/75 stops struktured asked to express")
	assert_eq(ui.FALLEN_COUNT_RING, [1, 2, 3],
		"the fallen ring must offer 1, 2 and 3 allies down")


func test_lowest_living_hp_percent_ignores_corpses() -> void:
	var live := Combatant.new()
	live.initialize({"name": "Live", "max_hp": 50, "max_mp": 1, "attack": 1, "defense": 1, "magic": 1, "speed": 1})
	var dead := Combatant.new()
	dead.initialize({"name": "Dead", "max_hp": 50, "max_mp": 1, "attack": 1, "defense": 1, "magic": 1, "speed": 1})
	add_child_autofree(live)
	add_child_autofree(dead)
	# Combatant._ready() fills HP; apply wounds after they enter the tree.
	live.current_hp = 25  # 50%
	dead.current_hp = 0
	dead.is_alive = false
	assert_eq(_system._lowest_living_hp_percent([dead, live]), 50.0)
	assert_eq(_system._lowest_living_hp_percent([]), -1.0)
	assert_eq(_system._lowest_living_hp_percent([dead]), -1.0)
