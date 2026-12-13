extends GutTest
## The Summary's stop advice keys on AutogrindSystem.last_interrupt_rule, which only the five safety checks set. A lost
## battle ("Party defeated") and the player's own Stop rule ended the grind with no advice line. Both now set a rule key.
const AutogrindState := preload("res://test/unit/helpers/autogrind_state.gd")
const SYSTEM := "res://src/autogrind/AutogrindSystem.gd"
const SUMMARY := "res://src/ui/autogrind/AutogrindSummary.gd"

var _ag: Dictionary
var _saved_rule: String = ""


func before_each() -> void:
	_ag = AutogrindState.snapshot()
	_saved_rule = str(AutogrindSystem.last_interrupt_rule)
	AutogrindSystem._test_disable_persistence = true
	AutobattleSystem._test_disable_persistence = true


func after_each() -> void:
	AutogrindSystem.last_interrupt_rule = _saved_rule
	AutogrindState.restore(_ag)


## A private system, grinding, with a party of one, so a stop touches no shared state.
func _system() -> Node:
	var s: Node = load(SYSTEM).new()
	add_child_autofree(s)
	s._test_disable_persistence = true
	var c := Combatant.new()
	c.initialize({"name": "LossTest", "max_hp": 50, "max_mp": 5, "attack": 5, "defense": 5, "magic": 5, "speed": 5})
	add_child_autofree(c)
	var party: Array[Combatant] = [c]
	s.grind_party = party
	s.permadeath_staking_enabled = false
	s.is_grinding = true
	s.last_interrupt_rule = ""
	return s


func _advice(rule: String) -> String:
	var s: Node = load(SUMMARY).new()
	add_child_autofree(s)
	return str(s._interrupt_advice(rule)) if s.has_method("_interrupt_advice") else ""


func test_the_floor_names_what_this_file_drives() -> void:
	var sys := _system()
	for m in ["on_battle_defeat", "on_meta_boss_defeat", "apply_autogrind_actions", "safety_retreat_reason", "stop_autogrind", "set_autogrind_rules", "_create_empty_autogrind_rules"]:
		assert_true(sys.has_method(m), "AutogrindSystem.%s must exist" % m)
	assert_true("last_interrupt_rule" in sys, "AutogrindSystem.last_interrupt_rule must exist")
	var s: Node = load(SUMMARY).new()
	add_child_autofree(s)
	assert_true(s.has_method("_interrupt_advice"), "AutogrindSummary._interrupt_advice must exist")
	var extra: Array = (load(SUMMARY) as GDScript).get_script_constant_map().get("ADVICE_BEYOND_INTERRUPT_RULES", [])
	for r in ["party_defeated", "player_rule"]:
		assert_has(extra, r, "'%s' is listed beside the advice, so the shared panel-fit guard measures it too" % r)


func test_a_lost_battle_names_its_own_rule() -> void:
	var sys := _system()
	sys.on_battle_defeat()
	assert_false(sys.is_grinding, "CONTROL: the defeat ended the grind")
	assert_eq(str(sys.last_interrupt_rule), "party_defeated", "the Summary can key advice on a lost battle")


func test_a_meta_boss_loss_names_the_same_rule() -> void:
	var sys := _system()
	sys.meta_corruption_level = 0.0
	sys.on_meta_boss_defeat({})
	assert_gt(float(sys.meta_corruption_level), 0.0, "CONTROL: the meta-boss loss was processed")
	assert_eq(str(sys.last_interrupt_rule), "party_defeated", "a meta-boss loss ends the grind with the same advice as any lost battle")


## A watched fight retreats mid-battle and the grind stops on that reason; the Summary needs to know which rule it was.
func test_a_retreat_at_low_hp_names_the_hp_rule() -> void:
	var sys := _system()
	sys.interrupt_rules["hp_threshold"] = 50
	## The shipped rules stop at alive_count <= 2, which a party of one always meets; only the HP stop is under test here.
	assert_true(sys.set_autogrind_rules(sys._create_empty_autogrind_rules()), "CONTROL: a rule set with no stop rule was accepted")
	var c: Combatant = sys.grind_party[0]
	assert_eq(str(sys.safety_retreat_reason(sys.grind_party)), "", "CONTROL: a healthy party does not retreat")
	assert_eq(str(sys.last_interrupt_rule), "", "CONTROL: and a check that finds nothing records nothing")
	c.current_hp = 5
	assert_ne(str(sys.safety_retreat_reason(sys.grind_party)), "", "CONTROL: a party under the HP stop retreats")
	assert_eq(str(sys.last_interrupt_rule), "hp_threshold", "the retreat keys the Stop at HP advice")


func test_a_retreat_on_the_players_rule_names_the_player_rule() -> void:
	var sys := _system()
	sys.interrupt_rules["hp_threshold"] = 0
	assert_true(sys.set_autogrind_rules([{"enabled": true, "conditions": [{"type": "always"}], "actions": [{"type": "stop_grinding"}]}]), "CONTROL: the stop rule was accepted")
	assert_ne(str(sys.safety_retreat_reason(sys.grind_party)), "", "CONTROL: the player's stop rule turns the party to retreat")
	assert_eq(str(sys.last_interrupt_rule), "player_rule", "the retreat keys the edit-your-rule advice")


## A watched fight records a retreat's rule mid-battle; a stop for any OTHER reason before it lands must not wear that advice.
func _sys_after_a_recorded_retreat() -> Node:
	var sys := _system()
	sys.interrupt_rules["hp_threshold"] = 50
	assert_true(sys.set_autogrind_rules(sys._create_empty_autogrind_rules()), "CONTROL: a rule set with no stop rule was accepted")
	(sys.grind_party[0] as Combatant).current_hp = 5
	sys.set_meta("retreat_reason", str(sys.safety_retreat_reason(sys.grind_party)))
	assert_eq(str(sys.last_interrupt_rule), "hp_threshold", "CONTROL: the retreat recorded its rule")
	return sys


func test_a_stop_for_another_reason_after_a_retreat_gives_no_advice() -> void:
	for other in ["Manual stop", "Battle timed out — this encounter cannot be resolved", "No party available"]:
		var sys := _sys_after_a_recorded_retreat()
		sys.stop_autogrind(other)
		assert_false(sys.is_grinding, "CONTROL: the stop ran")
		assert_eq(str(sys.last_interrupt_rule), "", "'%s' after a retreat shows no retreat advice" % other)


func test_the_retreats_own_stop_keeps_its_rule() -> void:
	var sys := _sys_after_a_recorded_retreat()
	sys.stop_autogrind(str(sys.get_meta("retreat_reason")))
	assert_eq(str(sys.last_interrupt_rule), "hp_threshold", "CONTROL: the stop the retreat recorded keeps its advice")


func test_the_players_stop_rule_names_its_own_rule() -> void:
	var sys := _system()
	sys.apply_autogrind_actions([{"type": "stop_grinding"}])
	assert_false(sys.is_grinding, "CONTROL: the rule ended the grind")
	assert_eq(str(sys.last_interrupt_rule), "player_rule", "the Summary can key advice on the player's own rule")


func test_each_new_ending_has_advice_that_names_where_to_change_it() -> void:
	var loss := _advice("party_defeated")
	var own := _advice("player_rule")
	assert_ne(loss, "", "a lost battle says what to change")
	assert_string_contains(loss, "\"Stop at HP\"", "and names the Options row that would have stopped it first")
	assert_ne(own, "", "the player's own rule says what to change")
	assert_string_contains(own, "rule", "and points back to the rules")
	assert_eq(_advice("not_a_rule"), "", "CONTROL: an unknown key still says nothing")


func _labels(n: Node, acc: Array) -> Array:
	if n is Label:
		acc.append(n)
	for c in n.get_children():
		_labels(c, acc)
	return acc


## The fit guard derives its corpus from interrupt_rules.keys(), which these two keys are not in, so this measures them.
func test_each_new_advice_line_reaches_the_summary_and_fits_its_panel() -> void:
	for rule in ["party_defeated", "player_rule"]:
		AutogrindSystem.last_interrupt_rule = rule
		var s: Node = load(SUMMARY).new()
		add_child_autofree(s)
		s.setup({"battles_won": 7, "total_exp": 120, "elapsed_seconds": 90.0}, "a stop")
		await wait_frames(3)
		var want := _advice(rule)
		var found: Label = null
		for lbl in _labels(s, []):
			if want != "" and str(lbl.text) == want:
				found = lbl
		assert_not_null(found, "'%s' advice is drawn on the Summary" % rule)
		if found == null:
			continue
		var panel: Control = found.get_parent()
		assert_lte(found.position.x + found.size.x, panel.size.x, "'%s' advice stays inside its panel" % rule)
