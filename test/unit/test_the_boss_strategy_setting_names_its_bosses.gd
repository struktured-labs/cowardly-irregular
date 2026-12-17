extends GutTest

## The LLM Boss Strategy row said "W1 bosses pick phase posture via LLM", but the gate's allowlist is
## Mordaine and the four dragons: the Cave Rat King, a W1 boss, is excluded on purpose (see
## test_a_new_boss_persona_cannot_be_silently_excluded). The allowlist is read from BattleManager's
## own source, so a boss added or removed there reds here until the description agrees.

const BATTLE_MANAGER := "res://src/battle/BattleManager.gd"
const SETTINGS := "res://src/ui/SettingsMenu.gd"

## The words a player reads for each eligible persona. A persona missing here is a red, not a skip.
const WORD_FOR := {
	"chancellor_mordaine": "mordaine",
	"pyrroth": "dragon",
	"glacius": "dragon",
	"voltharion": "dragon",
	"umbraxis": "dragon",
	"cave_rat_king": "rat king",
}


func _allowlist() -> Array:
	var src: String = FileAccess.get_file_as_string(BATTLE_MANAGER)
	var start: int = src.find("func _should_use_llm_strategy(")
	assert_gt(start, -1, "CONTROL: the strategy gate must be found")
	var open_at: int = src.find("= [", src.find("const ALLOWLIST", start))
	var close_at: int = src.find("]", open_at)
	assert_gt(open_at, -1, "CONTROL: the gate's ALLOWLIST literal must be found")
	var re := RegEx.new()
	re.compile("\"([a-z_]+)\"")
	var out: Array = []
	for m in re.search_all(src.substr(open_at, close_at - open_at)):
		out.append(m.get_string(1))
	return out


func _description() -> String:
	return str(load(SETTINGS).get_script_constant_map().get("BOSS_STRATEGY_DESCRIPTION", "")).to_lower()


func test_the_description_names_every_boss_the_gate_allows() -> void:
	var allowed: Array = _allowlist()
	gut.p("strategy allowlist: %s" % str(allowed))
	for known in ["chancellor_mordaine", "pyrroth", "umbraxis"]:
		assert_true(allowed.has(known), "CONTROL: the derivation missed %s, so this arm judges a subset" % known)
	var desc: String = _description()
	assert_ne(desc, "", "SettingsMenu.BOSS_STRATEGY_DESCRIPTION is gone, so the row's text is no longer the one judged")
	for pid in allowed:
		assert_true(WORD_FOR.has(pid), "the gate allows '%s' and this test has no word for it: add one, and to the description" % pid)
		assert_true(desc.contains(str(WORD_FOR.get(pid, pid))), "the setting never names %s: '%s'" % [pid, desc])


func test_the_description_promises_no_boss_the_gate_refuses() -> void:
	var allowed: Array = _allowlist()
	var desc: String = _description()
	assert_false(allowed.has("cave_rat_king"), "PREMISE: the Rat King is excluded from LLM strategy")
	for pid in WORD_FOR:
		if allowed.has(pid):
			continue
		assert_false(desc.contains(str(WORD_FOR[pid])), "the setting names %s, which the gate refuses: '%s'" % [pid, desc])
	assert_false(desc.contains("w1 bosses"), "\"W1 bosses\" promises the Rat King, whom the gate refuses: '%s'" % desc)


func test_the_row_shows_that_description() -> void:
	var src: String = FileAccess.get_file_as_string(SETTINGS)
	var i: int = src.find("\"LLM Boss Strategy (experimental)\"")
	assert_gt(i, -1, "CONTROL: the boss strategy row's title must be found")
	assert_true(src.substr(i, 200).contains("BOSS_STRATEGY_DESCRIPTION"),
		"the row must show the const this file judges, not a second copy of the text")
