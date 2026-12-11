extends GutTest

## The Quest Log's "from X" must be a name the player met: the giver's nameplate or a speaker label in its own quest.
## 2026-12-11 cowir-story: configuration_pending's log said "from Medieval Surplus Teenager"; the map and every line say "Surplus Teen".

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


func _speakers(node, out: Dictionary) -> void:
	if node is Dictionary:
		if (node as Dictionary).has("speaker"):
			out[_norm(str(node["speaker"]))] = true
		for v in (node as Dictionary).values():
			_speakers(v, out)
	elif node is Array:
		for v in node:
			_speakers(v, out)


## The _create_npc name of the var that is handed this npc_id; "" when no map spawns it that way.
func _nameplate(npc_id: String, sources: Array) -> String:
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


## One message per spawned giver whose log name is neither its nameplate nor a speaker in its quest.
func _misnamed(quests: Dictionary, sources: Array) -> Array:
	var out: Array = []
	for qid in quests:
		var q: Dictionary = quests[qid]
		var giver: Dictionary = q.get("giver", {})
		var plate := _nameplate(str(giver.get("npc_id", "")), sources)
		if plate == "":
			continue
		var met := {_norm(plate): true}
		_speakers(q, met)
		var shown := str(giver.get("display_name", ""))
		if shown != "" and not met.has(_norm(shown)):
			out.append("%s: the log says 'from %s'; the world calls them %s" % [qid, shown, met.keys()])
	return out


func test_every_spawned_quest_giver_is_logged_by_a_name_the_player_met() -> void:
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
	var spawned := 0
	for qid in quests:
		if _nameplate(str((quests[qid] as Dictionary).get("giver", {}).get("npc_id", "")), sources) != "":
			spawned += 1
	assert_gte(spawned, 20, "FLOOR: quest givers spawned by _create_npc are found (%d of %d quests)" % [spawned, quests.size()])
	assert_eq(_misnamed(quests, sources), [], "the Quest Log names each giver the way the world does")


func test_the_rule_sees_a_giver_logged_under_another_name() -> void:
	var src := ["\tvar teen = _create_npc(\"Surplus Teen\", \"villager\", Vector2.ZERO, [])\n\tteen.npc_id = \"t\"\n"]
	var q := func(shown: String, speaker: String) -> Dictionary:
		return {"q": {"giver": {"npc_id": "t", "display_name": shown}, "dialogue": {"offer": [{"speaker": speaker, "text": "."}]}}}
	assert_eq(_misnamed(q.call("Medieval Surplus Teenager", "Surplus Teen"), src).size(), 1, "a log name nobody in the world uses is caught")
	assert_eq(_misnamed(q.call("Surplus Teen", "Someone"), src).size(), 0, "the nameplate passes")
	assert_eq(_misnamed(q.call("The Mail Carrier", "Mail Carrier"), src).size(), 0, "a speaker label passes, with or without 'The'")
	assert_eq(_misnamed({"q": {"giver": {"npc_id": "board", "display_name": "Bulletin Board"}}}, src).size(), 0, "a giver no map spawns by _create_npc is not judged")
