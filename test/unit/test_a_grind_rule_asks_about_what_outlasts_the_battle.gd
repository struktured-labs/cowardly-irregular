extends GutTest

## Grind rules are read BETWEEN battles (AutogrindController._evaluate_and_apply_rules is evaluate_autogrind_rules' only caller).
## The ring offered Enemy HP%, Lowest AP and Member AP there: no enemy stands between battles and every battle start zeroes AP,
## so those rules could never usefully fire, and their tests fed the evaluator through a seam the grind never has.
## A grind condition must answer from state that outlasts a battle. Arms: AP cannot change any answer · the battlefield cannot · the evaluator's source reads neither.

const SYSTEM := "res://src/autogrind/AutogrindSystem.gd"
const BATTLE_ONLY := ["enemy_party", "current_ap", "BattleManager"]

var _system: Node
var _party: Array[Combatant] = []
var _bm_enemies_was: Array = []


func before_each() -> void:
	_system = load(SYSTEM).new()
	add_child_autofree(_system)
	_system._test_disable_persistence = true
	_party.clear()
	for spec in [["cleric", 100], ["mage", 80], ["fighter", 120]]:
		var c := Combatant.new()
		c.initialize({"name": str(spec[0]).capitalize(), "max_hp": int(spec[1]), "max_mp": 40, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
		c.job = {"id": str(spec[0])}
		add_child_autofree(c)
		_party.append(c)
	_bm_enemies_was = BattleManager.enemy_party.duplicate()


func after_each() -> void:
	BattleManager.enemy_party.clear()
	for e in _bm_enemies_was:
		BattleManager.enemy_party.append(e)


## Every grind condition at its own seeded default, answered for the fixture party.
func _answers() -> Dictionary:
	var out: Dictionary = {}
	for type_id in _system.PARTY_CONDITION_TYPES:
		var d: Dictionary = _system.condition_defaults_for(str(type_id))
		out[str(type_id)] = _system._evaluate_party_condition(_party, {"type": str(type_id), "op": d["op"], "value": d["value"]})
	return out


func _set_ap(ap: int) -> void:
	for c in _party:
		c.current_ap = ap


func _differing(a: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	for k in a:
		if a[k] != b.get(k):
			out.append(k)
	return out


func test_leftover_ap_cannot_change_a_grind_rules_answer() -> void:
	_set_ap(Combatant.AP_FLOOR)
	var low: Dictionary = _answers()
	_set_ap(Combatant.AP_CEILING)
	assert_eq(_party[0].current_ap, Combatant.AP_CEILING, "CONTROL: the party's AP really moved from floor to ceiling")
	var high: Dictionary = _answers()
	assert_gt(low.size(), 15, "FLOOR: %d grind condition types judged" % low.size())
	assert_eq(_differing(low, high), [], "these grind conditions answer from AP, which the next battle start zeroes")


func test_the_last_battlefield_cannot_change_a_grind_rules_answer() -> void:
	BattleManager.enemy_party.clear()
	var empty: Dictionary = _answers()
	var foe := Combatant.new()
	foe.initialize({"name": "Foe", "max_hp": 100, "max_mp": 1, "attack": 1, "defense": 1, "magic": 1, "speed": 1})
	foe.current_hp = 10
	add_child_autofree(foe)
	BattleManager.enemy_party.append(foe)
	assert_eq(BattleManager.enemy_party.size(), 1, "CONTROL: a living 10% enemy stands on the battlefield")
	var with_foe: Dictionary = _answers()
	assert_gt(empty.size(), 15, "FLOOR: %d grind condition types judged" % empty.size())
	assert_eq(_differing(empty, with_foe), [], "these grind conditions answer from an enemy; between battles there is none")


## The evaluator's body plus every local helper it calls, so a read hidden one call down is still seen.
func _evaluator_reach(src: String) -> String:
	var a := src.find("func _evaluate_party_condition(")
	if a < 0:
		return ""
	var b := src.find("\nfunc ", a + 5)
	var body := src.substr(a, (b if b > 0 else src.length()) - a)
	var out := body
	var rx := RegEx.new()
	rx.compile("\\b(_[a-z_]+)\\(")
	var seen: Dictionary = {"_evaluate_party_condition": true}
	for m in rx.search_all(body):
		var name := m.get_string(1)
		if seen.has(name):
			continue
		seen[name] = true
		var h := src.find("\nfunc %s(" % name)
		if h < 0:
			continue
		var he := src.find("\nfunc ", h + 5)
		out += src.substr(h, (he if he > 0 else src.length()) - h)
	return out


func _battle_only_reads(reach: String) -> Array:
	var out: Array = []
	for token in BATTLE_ONLY:
		if reach.contains(token):
			out.append(token)
	return out


func test_the_grind_evaluator_reads_no_battle_only_state() -> void:
	var reach := _evaluator_reach(FileAccess.get_file_as_string(SYSTEM))
	assert_gt(reach.length(), 3000, "FLOOR: the evaluator and its helpers were found (%d chars)" % reach.length())
	assert_string_contains(reach, "\"party_hp_avg\"", "FLOOR: this is the condition evaluator")
	assert_string_contains(reach, "func _get_fallen_count(", "FLOOR: a helper one call down is in the reach")
	assert_eq(_battle_only_reads(reach), [], "the grind evaluator reads state that only means something inside a battle")


## CONTROL: the scanner must see a read hidden behind a helper, which is how enemy_hp_min reached BattleManager.
func test_a_read_hidden_one_helper_down_is_caught() -> void:
	var planted := "func _evaluate_party_condition(party, c):\n\treturn _peek(party)\n\nfunc _peek(party):\n\treturn bm.enemy_party.size() > 0\n\nfunc other():\n\tpass\n"
	assert_eq(_battle_only_reads(_evaluator_reach(planted)), [BATTLE_ONLY[0]], "a helper's battlefield read must be reported")
