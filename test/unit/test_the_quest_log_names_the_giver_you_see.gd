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
