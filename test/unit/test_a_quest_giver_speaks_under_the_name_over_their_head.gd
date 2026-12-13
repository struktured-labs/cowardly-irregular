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
