extends GutTest

## A quest giver's offer opens under a speaker label that shares a name with the nameplate over their head.
## 2026-12-11 cowir-story: "FIREWALL-ALPHA" offered as "Firewall Attendant" and "Carriers Reg" as "Mail Carrier", two names per person.

const QUEST_DIR := "res://data/quests/"
const SRC_DIR := "res://src/"


func _norm(s: String) -> String:
	var n := s.strip_edges().to_lower()
	if n.begins_with("the "):
		n = n.substr(4)
	return n


func _files(dir: String, ext: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_files(dir.path_join(d), ext, out)


## The _create_npc name of the var that is handed this npc_id; "" when no map spawns it that way.
func _nameplate(npc_id: String, sources: Array) -> String:
	if npc_id == "":
		return ""
	var assign := RegEx.create_from_string("(\\w+)\\.npc_id\\s*=\\s*\"" + npc_id + "\"")
	for src in sources:
		var m := assign.search(src)
		if m == null:
			continue
		var decl := RegEx.create_from_string("var " + m.get_string(1) + "\\s*=\\s*_create_npc\\(\"([^\"]+)\"")
		var hits := decl.search_all((src as String).substr(0, m.get_start()))
		if hits.size() > 0:
			return hits[-1].get_string(1)
		## Interiors build theirs by hand: quill.npc_name = "Scholar-Adept Quill".
		var named := RegEx.create_from_string("\\b" + m.get_string(1) + "\\.npc_name\\s*=\\s*\"([^\"]+)\"").search_all((src as String).substr(0, m.get_start()))
		if named.size() > 0:
			return named[-1].get_string(1)
	return ""


## The speaker of the offer's first line; "" when it opens in narration (a place, not a person, gives it).
func _opener(q: Dictionary) -> String:
	var offer = q.get("dialogue", {}).get("offer", [])
	if not (offer is Array) or (offer as Array).is_empty() or not (offer[0] is Dictionary):
		return ""
	return str(offer[0].get("speaker", ""))


## One message per spawned giver whose opening speaker and nameplate share no name ("Trude" in "Miner Trude" is one name).
func _two_names(quests: Dictionary, sources: Array) -> Array:
	var out: Array = []
	for qid in quests:
		var q: Dictionary = quests[qid]
		var plate := _norm(_nameplate(str(q.get("giver", {}).get("npc_id", "")), sources))
		var said := _norm(_opener(q))
		if plate == "" or said == "":
			continue
		if not (plate.contains(said) or said.contains(plate)):
			out.append("%s: the nameplate says '%s', the offer is spoken by '%s'" % [qid, plate, said])
	return out


func test_every_spawned_giver_offers_under_the_name_over_their_head() -> void:
	var qpaths: Array = []
	_files(QUEST_DIR, ".json", qpaths)
	var quests := {}
	for p in qpaths:
		var q = JSON.parse_string(FileAccess.get_file_as_string(p))
		if q is Dictionary:
			quests[str(p).get_file()] = q
	var spaths: Array = []
	_files(SRC_DIR, ".gd", spaths)
	var sources: Array = []
	for p in spaths:
		sources.append(FileAccess.get_file_as_string(p))
	var judged := 0
	for qid in quests:
		var q: Dictionary = quests[qid]
		if _nameplate(str(q.get("giver", {}).get("npc_id", "")), sources) != "" and _opener(q) != "":
			judged += 1
	assert_gte(judged, 20, "FLOOR: spawned givers whose offer opens with a speaker are found (%d of %d quests)" % [judged, quests.size()])
	assert_eq(_two_names(quests, sources), [], "a quest giver speaks under the name over their head")


func test_the_rule_sees_a_giver_with_two_names() -> void:
	var src := ["\tvar fw = _create_npc(\"FIREWALL-ALPHA\", \"guard\", Vector2.ZERO, [])\n\tfw.npc_id = \"f\"\n"]
	var q := func(said: String) -> Dictionary:
		return {"q": {"giver": {"npc_id": "f"}, "dialogue": {"offer": [{"speaker": said, "text": "."}]}}}
	assert_eq(_two_names(q.call("Firewall Attendant"), src).size(), 1, "a speaker sharing no name with the nameplate is caught")
	assert_eq(_two_names(q.call("FIREWALL-ALPHA"), src).size(), 0, "the nameplate itself passes")
	var titled := ["\tvar t = _create_npc(\"Miner Trude\", \"villager\", Vector2.ZERO, [])\n\tt.npc_id = \"f\"\n"]
	assert_eq(_two_names(q.call("Trude"), titled).size(), 0, "a short form inside the nameplate passes")
	assert_eq(_two_names(q.call(""), src).size(), 0, "an offer opening in narration is not judged")
	assert_eq(_two_names({"q": {"giver": {"npc_id": "board"}, "dialogue": {"offer": [{"speaker": "X", "text": "."}]}}}, src).size(), 0, "a giver no map spawns by _create_npc is not judged")


const PARTY := ["Fighter", "Cleric", "Mage", "Rogue", "Bard"]
## Hidden behind another name on purpose: the hand-in is where the Clock Repairman says who he is.
const ALIASED := ["cornelius_hartwick"]


## Every other line a quest NPC speaks: the giver's, and the hand-in's by whoever the last step sends you to. 2026-12-22.
func _strays(quests: Dictionary, sources: Array) -> Array:
	var out: Array = []
	var plates := {}
	for qid in quests:
		var q: Dictionary = quests[qid]
		var giver := str(q.get("giver", {}).get("npc_id", ""))
		var steps: Array = q.get("objectives", [])
		var last := str((steps[-1] as Dictionary).get("target_npc", "")) if not steps.is_empty() else ""
		var dlg: Dictionary = q.get("dialogue", {})
		for key in dlg:
			var hand_in: bool = key == "ready_to_turn_in" or str(key).begins_with("complete")
			var who := last if hand_in and last != "" else giver
			if not plates.has(who):
				plates[who] = _norm(_nameplate(who, sources))
			var plate: String = plates[who]
			if plate == "" or ALIASED.has(who) or not (dlg[key] is Array):
				continue
			for l in dlg[key]:
				var raw := str((l as Dictionary).get("speaker", "")) if l is Dictionary else ""
				var said := _norm(raw)
				if said == "" or PARTY.has(raw) or plate.contains(said) or said.contains(plate):
					continue
				var msg := "%s.%s: the nameplate says '%s', the line is spoken by '%s'" % [qid, key, plate, said]
				if not out.has(msg):
					out.append(msg)
	return out


func test_every_quest_line_is_spoken_under_the_name_over_their_head() -> void:
	var quests := {}
	for f in DirAccess.get_files_at(QUEST_DIR):
		if f.ends_with(".json"):
			quests[f] = JSON.parse_string(FileAccess.get_file_as_string(QUEST_DIR + f))
	var spaths: Array = []
	_files(SRC_DIR, ".gd", spaths)
	var sources: Array = spaths.map(func(p): return FileAccess.get_file_as_string(p)).filter(func(s): return s.contains(".npc_id"))
	assert_eq(_nameplate("guild_scholar_scriptura", sources), "Scholar-Adept Quill", "CONTROL: a hand-built interior NPC's nameplate is found")
	assert_eq(_strays(quests, sources), [], "quest lines spoken under a name the NPC does not carry")
