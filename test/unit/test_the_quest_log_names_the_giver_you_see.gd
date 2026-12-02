extends GutTest

## 2026-12-02 (cowir-story): the quest log's "Giver" line read a different name from the one over the NPC's head for
## seven quests ("The Mail Carrier" for Carriers Reg, "Medieval Surplus Teenager" for the Surplus Teen, "The Foreman"
## for Shift Foreman Grix, "The Firewall Attendant" for FIREWALL-ALPHA, …), so the log sent you looking for someone
## nobody in town is called. QuestLog reads giver.display_name; the world draws _create_npc's first argument.
## Rule: where a quest's giver npc_id is placed by a literal `var x = _create_npc("Name", …)` + `x.npc_id = "id"`,
## the quest log names them exactly as the world does. Givers placed another way (a prop, a derived id) are not judged.

const ROOTS := ["res://src/maps", "res://src/exploration"]
const QUESTS := "res://data/quests"
## How far below the _create_npc call the npc_id assignment may sit.
const NPC_ID_WINDOW := 30


func _walk(dir: String, out: Dictionary) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out[dir + "/" + f] = FileAccess.get_file_as_string(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		_walk(dir + "/" + d, out)


## {npc_id: placed name} from `var x = _create_npc("Name", …)` followed by `x.npc_id = "id"`.
func _placed_names(sources: Dictionary) -> Dictionary:
	var out := {}
	var create := RegEx.create_from_string("^\\s*var (\\w+)\\s*=\\s*_create_npc\\(\"([^\"]+)\"")
	for path in sources:
		var lines: PackedStringArray = (sources[path] as String).split("\n")
		for i in lines.size():
			var m := create.search(lines[i])
			if m == null:
				continue
			var id_re := RegEx.create_from_string("^\\s*%s\\.npc_id\\s*=\\s*\"([^\"]+)\"" % m.get_string(1))
			for j in range(i + 1, mini(i + 1 + NPC_ID_WINDOW, lines.size())):
				var idm := id_re.search(lines[j])
				if idm != null:
					out[idm.get_string(1)] = m.get_string(2)
					break
	return out


func _givers() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(QUESTS):
		if not f.ends_with(".json"):
			continue
		var q = JSON.parse_string(FileAccess.get_file_as_string(QUESTS + "/" + f))
		if q is Dictionary and (q as Dictionary).get("giver") is Dictionary:
			out[f.get_basename()] = q["giver"]
	return out


func _mismatches(givers: Dictionary, placed: Dictionary) -> Array:
	var out: Array = []
	for qid in givers:
		var g: Dictionary = givers[qid]
		var nid := str(g.get("npc_id", ""))
		if placed.has(nid) and str(g.get("display_name", "")) != placed[nid]:
			out.append("%s: the log says %s, the world says %s" % [qid, g.get("display_name", ""), placed[nid]])
	out.sort()
	return out


func test_the_quest_log_names_the_giver_you_see() -> void:
	var sources := {}
	for r in ROOTS:
		_walk(r, sources)
	var placed := _placed_names(sources)
	var givers := _givers()
	var judged := 0
	for qid in givers:
		if placed.has(str((givers[qid] as Dictionary).get("npc_id", ""))):
			judged += 1
	assert_gt(givers.size(), 25, "FLOOR: every quest was read (%d)" % givers.size())
	assert_gt(judged, 20, "FLOOR: most givers are found placed (%d judged)" % judged)
	assert_true(placed.get("caravan_master_kes", "") == "Caravan Master Kes", "CONTROL: a known giver is read with its placed name")
	assert_eq(_mismatches(givers, placed), [], "a quest log names its giver as the world names them")


func test_the_rule_sees_a_renamed_giver() -> void:
	var placed := {"mail_carrier_w2": "Carriers Reg"}
	var wrong := {"q": {"npc_id": "mail_carrier_w2", "display_name": "The Mail Carrier"}}
	var right := {"q": {"npc_id": "mail_carrier_w2", "display_name": "Carriers Reg"}}
	var unplaced := {"q": {"npc_id": "a_prop", "display_name": "The Wall"}}
	assert_eq(_mismatches(wrong, placed).size(), 1, "a log name the world never draws is caught")
	assert_eq(_mismatches(right, placed).size(), 0, "the placed name passes")
	assert_eq(_mismatches(unplaced, placed).size(), 0, "a giver not placed by _create_npc is not judged")
	var src := {"v.gd": "func f():\n\tvar reg = _create_npc(\"Carriers Reg\", \"guard\", Vector2.ZERO, [])\n\treg.npc_id = \"mail_carrier_w2\"\n"}
	assert_eq(_placed_names(src).get("mail_carrier_w2", ""), "Carriers Reg", "CONTROL: the scan pairs a name with its npc_id")


## The same drift inside the quest's own dialogue: Reg spoke as "Mail Carrier", FIREWALL-ALPHA as "Firewall Attendant".
## A speaker may shorten the placed name ("Trude" for Miner Trude, "Union Rep" for Union Rep Voss), but a speaker that
## shares a word with the quest's own giver must be made of the giver's words; "(First)"-style suffixes are a delivery note, not the name.
## Placed names drawn in a world's style, whose speaker keeps the character's own name.
const STYLED_PLACED_NAMES := {"Orrery_v5": "World 5 labels Madame Orrery as a version string; she still speaks as herself"}


func _words(s: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cut := s.find("(")
	for w in (s.substr(0, cut) if cut != -1 else s).to_lower().replace("-", " ").replace("_", " ").split(" ", false):
		out.append(w.trim_suffix("s"))
	return out


func _speaker_drift(speaker: String, placed: String) -> bool:
	var have := _words(placed)
	var said := _words(speaker)
	var shares := false
	var inside := true
	for w in said:
		shares = shares or have.has(w)
		inside = inside and have.has(w)
	return shares and not inside


func _speakers(o, out: Dictionary) -> void:
	if o is Dictionary:
		if (o as Dictionary).has("speaker"):
			out[str(o["speaker"])] = true
		for v in (o as Dictionary).values():
			_speakers(v, out)
	elif o is Array:
		for v in o:
			_speakers(v, out)


func test_a_quest_speaks_with_its_givers_name() -> void:
	var sources := {}
	for r in ROOTS:
		_walk(r, sources)
	var placed := _placed_names(sources)
	var bad: Array = []
	var judged := 0
	for f in DirAccess.get_files_at(QUESTS):
		if not f.ends_with(".json"):
			continue
		var q = JSON.parse_string(FileAccess.get_file_as_string(QUESTS + "/" + f))
		if not q is Dictionary:
			continue
		var said := {}
		_speakers(q, said)
		var nid := str(((q as Dictionary).get("giver", {}) as Dictionary).get("npc_id", ""))
		if not placed.has(nid) or STYLED_PLACED_NAMES.has(placed[nid]):
			continue
		judged += 1
		for s in said:
			if _speaker_drift(s, placed[nid]):
				bad.append("%s: speaker %s, but the world calls them %s" % [f.get_basename(), s, placed[nid]])
	bad.sort()
	assert_gt(judged, 20, "FLOOR: most quests have a placed giver to judge (%d)" % judged)
	assert_eq(bad, [], "a speaker who shares a word with a placed NPC speaks with that NPC's name")


func test_the_speaker_rule_tells_a_short_name_from_a_drift() -> void:
	assert_false(_speaker_drift("Trude", "Miner Trude"), "a short form of the name passes")
	assert_false(_speaker_drift("Race Condition (First)", "The Race Condition"), "a delivery suffix is not the name")
	assert_false(_speaker_drift("Mage", "Carriers Reg"), "an unrelated speaker is not judged")
	assert_true(_speaker_drift("Mail Carrier", "Carriers Reg"), "a title the world never draws is caught")
	assert_true(_speaker_drift("Firewall Attendant", "FIREWALL-ALPHA"), "a renamed role is caught")


## The tracker's step text: "Show the mail carrier the receipt stamps" sent you to Reg by a title his sign doesn't carry.
## A talk step to a placed NPC names them by a word of their name, unless its wording is deliberate prose (pinned here).
const PROSE_STEPS := {
	"Return the notebook to its author.": "the author's name is the reveal",
	"Wait with him. That part matters too.": "Voss is named by the step before",
	"Interact with the packet taking the long way around.": "Orrery_v5 is met as a packet first",
	"Sit with the processes that stopped fighting.": "the Race Condition is two processes here",
	"See what they became.": "same scene, its last beat",
}


## Whole words, no plural trimming: "carrier" is not a word of "Carriers Reg".
func _plain_words(s: String) -> PackedStringArray:
	return RegEx.create_from_string("[a-z0-9]+").search_all(s.to_lower()).map(func(m): return m.get_string())


func _step_misses_name(desc: String, placed: String) -> bool:
	var said := _plain_words(desc)
	for w in _plain_words(placed):
		if w != "the" and said.has(w):
			return false
	return true


func test_a_talk_step_names_who_you_are_looking_for() -> void:
	var sources := {}
	for r in ROOTS:
		_walk(r, sources)
	var placed := _placed_names(sources)
	var bad: Array = []
	var judged := 0
	for f in DirAccess.get_files_at(QUESTS):
		if not f.ends_with(".json"):
			continue
		var q = JSON.parse_string(FileAccess.get_file_as_string(QUESTS + "/" + f))
		if not q is Dictionary:
			continue
		for o in (q as Dictionary).get("objectives", []):
			var t := str((o as Dictionary).get("target_npc", "")) if o is Dictionary else ""
			if str(o.get("type", "")) != "talk" or not placed.has(t):
				continue
			judged += 1
			var desc := str(o.get("description", ""))
			if not PROSE_STEPS.has(desc) and _step_misses_name(desc, placed[t]):
				bad.append("%s: \"%s\" never names %s" % [f.get_basename(), desc, placed[t]])
	bad.sort()
	assert_gt(judged, 50, "FLOOR: talk steps to placed NPCs were read (%d)" % judged)
	assert_eq(bad, [], "a talk step names who you are looking for")


func test_the_step_rule_tells_a_name_from_a_title() -> void:
	assert_false(_step_misses_name("Show Reg the receipt stamps.", "Carriers Reg"), "a word of the name passes")
	assert_true(_step_misses_name("Show the mail carrier the receipt stamps.", "Carriers Reg"), "a title the sign doesn't carry is caught")
	assert_false(_step_misses_name("Ask FIREWALL-ALPHA.", "FIREWALL-ALPHA"), "a hyphenated name passes")


## Cutscenes aren't tied to a giver, so the rule above can't judge them. Names retired for a placed NPC's own name stay
## retired everywhere a speaker is authored (2026-12-02: 4 cutscene lines as "Mail Carrier", 10 as "Firewall Attendant").
const RETIRED_SPEAKERS := {"Mail Carrier": "Carriers Reg", "Firewall Attendant": "FIREWALL-ALPHA"}


func test_a_retired_speaker_name_is_not_spoken_anywhere() -> void:
	var bad: Array = []
	var read := 0
	for dir in ["res://data/cutscenes", QUESTS]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".json"):
				continue
			var said := {}
			_speakers(JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + f)), said)
			read += 1
			for s in said:
				if RETIRED_SPEAKERS.has(s):
					bad.append("%s/%s: %s speaks as %s" % [dir.get_file(), f, RETIRED_SPEAKERS[s], s])
	assert_gt(read, 100, "FLOOR: cutscenes and quests were read (%d)" % read)
	bad.sort()
	assert_eq(bad, [], "a retired speaker name is not authored anywhere")


## The Civic front desk's no-credentials hint sent you to "the mail carrier", the one place outside quest data that pointed
## at Reg by a title alone. A hint names the person it sends you to.
func test_the_front_desk_hint_names_reg() -> void:
	var src := FileAccess.get_file_as_string("res://src/exploration/CivicFrontDesk.gd")
	assert_true(src.contains("Credentials?"), "CONTROL: the hint is still authored here")
	assert_true(src.contains("Reg, the mail carrier, might owe a favor."), "the hint names Reg")
