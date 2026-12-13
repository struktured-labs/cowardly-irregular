extends GutTest
## A cameo reads "<Name> the <creature> plays the <instrument>"; Tutti's "the three choristers plays the choir" broke it (2 choir-led battle tracks).

const SITES := ["res://src/battle/BattleScene.gd", "res://src/battle/BattleManager.gd"]
const SHAPE := "%s the %s plays the %s"
const COUNTS := ["two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "many", "some"]
const GROUPS := ["choir", "chorus", "band", "orchestra", "ensemble", "section", "quartet", "trio"]


## Empty when the creature names one musician and the instrument is something played, else why not.
func _why_not_one(creature: String, instrument: String) -> String:
	var words := creature.strip_edges().to_lower().split(" ", false)
	if words.is_empty():
		return "no creature"
	if words[0] in COUNTS:
		return "creature starts with a count: %s" % creature
	if words[-1].ends_with("s") and not words[-1].ends_with("ss"):
		return "creature reads plural: %s" % creature
	if instrument.strip_edges().to_lower().replace("_", " ") in GROUPS:
		return "instrument is a group of players: %s" % instrument
	return ""


func test_both_cameo_texts_use_the_shape_this_rule_judges() -> void:
	for path in SITES:
		var src := FileAccess.get_file_as_string(path)
		assert_true(src.contains(SHAPE), "%s builds the cameo text as '%s'" % [path, SHAPE])


func test_every_muse_is_one_musician_playing_something() -> void:
	var roster := MuseSystem.roster()
	assert_gte(roster.size(), 8, "the whole roster loaded")
	var offenders := []
	for id in roster:
		var m: Dictionary = roster[id]
		var why := _why_not_one(str(m.get("creature", "")), str(m.get("instrument", "")))
		if why != "":
			offenders.append("%s: %s -> '%s'" % [id, why, SHAPE % [m.get("name"), m.get("creature"), str(m.get("instrument")).replace("_", " ")]])
	assert_eq(offenders, [], "every cameo reads as one musician")


func test_the_rule_sees_a_crowd() -> void:
	assert_ne(_why_not_one("three choristers", "anthem"), "", "CONTROL: the old Tutti creature is a crowd")
	assert_ne(_why_not_one("chorister trio", "choir"), "", "CONTROL: the old Tutti instrument is a group")
	assert_ne(_why_not_one("shawled moths", "piano"), "", "a plural last word is caught without a count word")
	assert_eq(_why_not_one("chorister trio", "anthem"), "", "the fix reads as one")
	assert_eq(_why_not_one("owl librarian", "triangle"), "")
	assert_eq(_why_not_one("moon-bun", "celesta"), "")
	assert_eq(_why_not_one("mossy toad", "slide_whistle"), "")
	assert_eq(_why_not_one("hermit crab bass", "glass harp"), "", "-ss is not a plural")
