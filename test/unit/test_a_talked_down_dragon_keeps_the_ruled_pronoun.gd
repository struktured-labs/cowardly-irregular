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
