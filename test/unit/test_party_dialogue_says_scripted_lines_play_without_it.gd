extends GutTest

## The Party Dialogue row said "Party speaks in-character battle lines via LLM", which reads as silence
## when it is off. Off, BattleManager still plays each job's scripted line; the toggle only swaps who
## writes it. The text must say so, and the fallback it promises must still be on the off branch.

const SETTINGS := "res://src/ui/SettingsMenu.gd"
const BATTLE := "res://src/battle/BattleManager.gd"


func _desc() -> String:
	return str(load(SETTINGS).get_script_constant_map().get("PARTY_DIALOGUE_DESCRIPTION", ""))


func test_the_text_says_what_plays_when_it_is_off() -> void:
	var desc: String = _desc().to_lower()
	assert_ne(desc, "", "SettingsMenu.PARTY_DIALOGUE_DESCRIPTION is gone, so the row's text is no longer the one judged")
	assert_true(desc.contains("instead of scripted"), "off still plays scripted lines; the text must name them: '%s'" % desc)
	assert_true(desc.contains("needs dynamic dialogue on"), "the LLM path needs the master switch; the text must say so: '%s'" % desc)


func test_off_still_plays_the_scripted_line() -> void:
	var src: String = FileAccess.get_file_as_string(BATTLE)
	var gate: int = src.find("if not _party_line_wants_llm(")
	assert_gt(gate, -1, "CONTROL: BattleManager's LLM-or-scripted gate must be found")
	var end: int = src.find("\n\n", gate)
	assert_gt(end, gate, "CONTROL: the off branch must end at a blank line")
	var branch: String = src.substr(gate, end - gate)
	assert_true(branch.contains("_emit_party_line(combatant, fallback"),
		"with the toggle off the scripted line must still be emitted, or 'instead of scripted' is a lie")


func test_the_row_shows_the_const() -> void:
	var src: String = FileAccess.get_file_as_string(SETTINGS)
	var row_at: int = src.find("\"LLM Party Dialogue (experimental)\"")
	assert_gt(row_at, -1, "CONTROL: the Party Dialogue row must be found")
	assert_true(src.substr(row_at, 200).contains("PARTY_DIALOGUE_DESCRIPTION"),
		"the row must show the const this file judges, not a second copy of the text")
