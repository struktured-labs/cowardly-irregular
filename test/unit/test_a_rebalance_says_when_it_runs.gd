extends GutTest

## The Auto-Rebalance setting said it proposes nudges "after wipes / boss wins". GameLoop also fires
## it on every level-up and every area entered (his 12-12 log: four level_up and area_entered
## considerations, none for a wipe or a boss). The fired set is derived from GameLoop's own source,
## so a trigger wired later reds here until the description names it.

const GAME_LOOP := "res://src/GameLoop.gd"
const DAEMON := "res://src/llm/RebalanceDaemon.gd"
const SETTINGS := "res://src/ui/SettingsMenu.gd"

## The word a player reads for each trigger value. A fired trigger missing here is a red, not a skip.
const WORD_FOR := {
	"party_wipe": "wipe",
	"boss_defeat": "boss",
	"level_up": "level",
	"area_entered": "area",
	"manual": "",
}


func _fired_triggers() -> Array:
	var src: String = FileAccess.get_file_as_string(GAME_LOOP)
	var consts: Dictionary = load(DAEMON).get_script_constant_map()
	var re := RegEx.new()
	re.compile("rebalance_daemon\\.consider\\(\\s*RebalanceDaemonScript\\.(TRIGGER_[A-Z_]+)")
	var out: Array = []
	for m in re.search_all(src):
		var value: String = str(consts.get(m.get_string(1), "?" + m.get_string(1)))
		if not out.has(value):
			out.append(value)
	return out


func test_the_description_names_every_trigger_gameloop_fires() -> void:
	var fired: Array = _fired_triggers()
	gut.p("triggers GameLoop fires: %s" % str(fired))
	for known in ["party_wipe", "boss_defeat", "level_up", "area_entered"]:
		assert_true(fired.has(known), "CONTROL: the derivation missed %s, so this arm judges a subset" % known)
	var desc: String = str(load(SETTINGS).get_script_constant_map().get("REBALANCE_DESCRIPTION", ""))
	assert_ne(desc, "", "SettingsMenu.REBALANCE_DESCRIPTION is gone, so the row's text is no longer the one judged")
	for trigger in fired:
		assert_true(WORD_FOR.has(trigger), "GameLoop fires '%s' and this test has no word for it: add one, and to the description" % trigger)
		var word: String = str(WORD_FOR.get(trigger, ""))
		if word != "":
			assert_true(desc.to_lower().contains(word),
				"the setting never tells the player it runs on %s: '%s'" % [trigger, desc])


func test_the_row_shows_that_description() -> void:
	var src: String = FileAccess.get_file_as_string(SETTINGS)
	var i: int = src.find("\"LLM Auto-Rebalance (experimental)\"")
	assert_gt(i, -1, "CONTROL: the rebalance row's title must be found")
	assert_true(src.substr(i, 200).contains("REBALANCE_DESCRIPTION"),
		"the rebalance row must show the const this file judges, not a second copy of the text")
