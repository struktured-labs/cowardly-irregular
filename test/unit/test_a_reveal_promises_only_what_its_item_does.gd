extends GutTest

## A key-item reveal whose item has no effects must not promise a stat, a restore or a passive; the popup shows the promise and nothing keeps it.
## 2026-12-16 cowir-story: 19 fragment reveals promised one ("Grants +30 DEF", "expire in half their normal time"); every item's effects were empty and no code read them.

const CUTSCENES := "res://data/cutscenes"
const ITEMS := "res://data/items.json"
const PROMISE := "(?i)\\bGrants?\\b|\\bRestores\\b|\\+\\d|\\bpassive\\b|\\b(?:half|double|twice) (?:their|its|the)\\b|\\b(?:less|more|extra|bonus) (?:damage|HP|MP|defen[cs]e|speed)\\b|\\bonce per (?:battle|dungeon|turn|round)\\b|\\b(?:each|every|per) (?:battle|turn|round)\\b|\\bcasts\\b|\\b(?:on|in) (?:round|turn) (?:one|two|three|\\d)"


func _promises(text: String) -> bool:
	return RegEx.create_from_string(PROMISE).search(text) != null


## Item ids whose items.json entry carries no effects.
func _inert() -> Dictionary:
	var out := {}
	var items = JSON.parse_string(FileAccess.get_file_as_string(ITEMS))
	if items is Dictionary:
		for id in items:
			if items[id] is Dictionary and (items[id] as Dictionary).get("effects", {}).is_empty():
				out[str(id)] = true
	return out


## [scene, item id, description] for every grant_item step.
func _reveals() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(CUTSCENES):
		if not f.ends_with(".json"):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(CUTSCENES.path_join(f)))
		if not (d is Dictionary):
			continue
		for s in d.get("steps", []):
			if s is Dictionary and str(s.get("type", "")) == "grant_item":
				out.append([f.get_basename(), str(s.get("item", "")), str(s.get("description", ""))])
	return out


func test_the_promise_reader_knows_a_promise_from_flavour() -> void:
	assert_true(_promises("A stop sign. Grants +30 DEF. Tooltip: \"You may cross.\""), "CONTROL: a stat grant is a promise")
	assert_true(_promises("Grants the passive Passage: once per dungeon, bypass one door."), "CONTROL: a passive is a promise")
	assert_true(_promises("Restores 30% MP and SP to all party members."), "CONTROL: a restore is a promise")
	assert_true(_promises("status effects expire in half their normal time"), "CONTROL: a prose duration change is a promise (adhoc 35159)")
	assert_true(_promises("The bearer takes less damage from the first hit in each battle."), "CONTROL: prose damage and per-battle promises are caught")
	assert_true(_promises("Once per dungeon, bypass one locked door."), "CONTROL: a once-per allowance is a promise, case aside")
	assert_true(_promises("Casts a minor AoE fire spell on round one of battle."), "CONTROL: a spell it casts is a promise (the Carried Flame, 2026-12-28)")
	assert_false(_promises("Tooltip: \"Simulation 4001. Sample size: 1. Confidence: 100%.\""), "CONTROL: a number in a tooltip is flavour")
	assert_false(_promises("A calling card, worn at the edges. The Tempo's mark."), "CONTROL: plain flavour is not a promise")


func test_no_reveal_promises_what_its_item_cannot_do() -> void:
	var inert := _inert()
	var reveals := _reveals()
	assert_gte(reveals.size(), 20, "FLOOR: the authored reveals are read (%d)" % reveals.size())
	var judged := 0
	var bad: Array = []
	for r in reveals:
		if not inert.has(r[1]):
			continue
		judged += 1
		if _promises(r[2]):
			bad.append("%s grants %s: %s" % [r[0], r[1], (r[2] as String).substr(0, 100)])
	assert_gte(judged, 18, "FLOOR: the effect-less reveals are judged (%d), every fragment among them" % judged)
	assert_eq(bad, [], "a reveal promises a bonus its item has no effects to give")


## Eighteen reveals read `Tooltip: "Good run."` to the player: an authoring word (2026-12-28).
func test_no_reveal_shows_our_own_notes() -> void:
	var noted: Array = _reveals().filter(func(r): return str(r[2]).contains("Tooltip")).map(func(r): return r[0])
	assert_eq(noted, [], "the popup shows its description word for word")


## The bag shows an item's description too; flavour is exempt, as it hedges ("May grant access...") rather than promises.
## 2026-12-16 cowir-story: the Research Pass promised "one free translation at any Scriptweaver's Guild branch"; nothing reads it.
func test_no_effectless_item_describes_a_bonus_in_the_bag() -> void:
	var items = JSON.parse_string(FileAccess.get_file_as_string(ITEMS))
	assert_true(items is Dictionary, "CONTROL: items.json parses")
	if not (items is Dictionary):
		return
	var inert := _inert()
	assert_gt(inert.size(), 100, "FLOOR: the effect-less items are judged (%d)" % inert.size())
	var bad: Array = []
	for id in inert:
		var text := str((items[id] as Dictionary).get("description", ""))
		if _promises(text):
			bad.append("%s: %s" % [id, text.substr(0, 100)])
	assert_eq(bad, [], "an item with no effects describes a bonus in the bag")
