extends GutTest
## struktured's ruling: Glacius is she; Pyrroth, Voltharion and Umbraxis are he. The jailbreak narrations (battle log + bubble) called all four "it".

const RULED := {"glacius": "she", "pyrroth": "he", "voltharion": "he", "umbraxis": "he"}
## The only "it"s left, each naming a thing rather than the dragon.
const THINGS := {
	"voltharion": ["the storm dumping its charge", "jams the storm completely; it stalls"],
	"umbraxis": ["the void holds its breath", "the contemplation itself"],
}
const OWN := {"she": "(?i)\\b(she|her|hers|herself)\\b", "he": "(?i)\\b(he|him|his|himself)\\b"}
const OTHER := {"she": "(?i)\\b(he|him|his|himself)\\b", "he": "(?i)\\b(she|her|hers|herself)\\b"}


func _narrations(boss: String) -> Array:
	var entry: Dictionary = (JSON.parse_string(FileAccess.get_file_as_string("res://data/boss_dialogue.json")) as Dictionary)[boss]
	var out: Array = []
	for v in entry.get("jailbreak_vulnerabilities", []):
		out.append(str(((v as Dictionary).get("consequence", {}) as Dictionary).get("params", {}).get("narration", "")))
	return out


func test_every_jailbreak_narration_uses_the_ruled_pronoun() -> void:
	var it := RegEx.create_from_string("(?i)\\b(it|its|itself)\\b")
	for boss in RULED:
		var lines := _narrations(boss)
		assert_eq(lines.size(), 3, "CONTROL: %s has its three jailbreak narrations" % boss)
		var own := RegEx.create_from_string(OWN[RULED[boss]])
		var other := RegEx.create_from_string(OTHER[RULED[boss]])
		var spoke_of := 0
		for line in lines:
			var rest: String = line
			for thing in THINGS.get(boss, []):
				rest = rest.replace(thing, "")
			assert_null(it.search(rest), "%s is not 'it': %s" % [boss, line])
			assert_null(other.search(line), "%s is %s: %s" % [boss, RULED[boss], line])
			if own.search(line) != null:
				spoke_of += 1
		assert_gt(spoke_of, 0, "CONTROL: some %s narration speaks of the dragon by pronoun" % boss)


func test_each_kept_it_still_names_its_thing() -> void:
	for boss in THINGS:
		var all := " ".join(_narrations(boss))
		for thing in THINGS[boss]:
			assert_true(all.contains(thing), "%s: the kept phrase '%s' is gone, so re-read what its 'it' names" % [boss, thing])


## Each dragon's own abilities (Bossbinder shows their descriptions): tail_sweep, frost_armor, overcharge and storm_gathering said "its"/"itself".
const MONSTER := {"glacius": "ice_dragon", "pyrroth": "fire_dragon", "voltharion": "lightning_dragon", "umbraxis": "shadow_dragon"}
const ABILITY_THINGS := ["while it glows and it chokes off", "Purgatio scrubs it off", "Breathes the void itself, erasing all that it touches"]


func test_a_dragon_only_ability_uses_the_ruled_pronoun() -> void:
	var monsters: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	monsters = monsters.get("monsters", monsters)
	var abilities: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/abilities.json"))
	abilities = abilities.get("abilities", abilities)
	var it := RegEx.create_from_string("(?i)\\b(it|its|itself)\\b")
	var owners := {}
	for mid in monsters:
		if monsters[mid] is Dictionary:
			for aid in (monsters[mid] as Dictionary).get("abilities", []):
				owners[aid] = int(owners.get(aid, 0)) + 1
	var judged := 0
	for boss in MONSTER:
		var other := RegEx.create_from_string(OTHER[RULED[boss]])
		for aid in (monsters[MONSTER[boss]] as Dictionary).get("abilities", []):
			if int(owners.get(aid, 0)) != 1:
				continue
			var desc := str((abilities.get(aid, {}) as Dictionary).get("description", ""))
			var rest := desc
			for thing in ABILITY_THINGS:
				rest = rest.replace(thing, "")
			assert_null(it.search(rest), "%s's %s is not 'it': %s" % [boss, aid, desc])
			assert_null(other.search(desc), "%s's %s is %s: %s" % [boss, aid, RULED[boss], desc])
			judged += 1
	assert_gt(judged, 15, "CONTROL: the dragons' own abilities were read (got %d)" % judged)
	var all := ""
	for aid in abilities:
		all += str((abilities[aid] as Dictionary).get("description", "")) + " " if abilities[aid] is Dictionary else ""
	for thing in ABILITY_THINGS:
		assert_true(all.contains(thing), "the kept phrase '%s' is gone, so re-read what its 'it' names" % thing)
