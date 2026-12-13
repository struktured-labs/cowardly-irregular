extends GutTest

## Regression for #406: on a new game Eldertree's Tempo of the Hunt (L7, escape disabled) fought a level-1 party,
## and Game Over's Retry re-ran the same fight with no save to Continue from — a softlock in the first two minutes.
## The fight resolves a step of a quest that only opens after the Rat King; Sandrift's Warden waited for that, and
## Tempo, Arbiter and Curator did not. Corpus is DERIVED: every village's `_place_masterite_*`, paired with the quest
## whose flags name its quest_flag, judged on whether it can be walked into before that quest can even be offered.

const VILLAGE_DIR := "res://src/maps/villages"
const QUEST_DIR := "res://data/quests"

var _saved_flags: Dictionary
var _saved_constants: Dictionary


func before_each() -> void:
	_saved_flags = GameState.story_flags.duplicate(true)
	_saved_constants = GameState.game_constants.duplicate(true)


func after_each() -> void:
	GameState.story_flags = _saved_flags
	GameState.game_constants = _saved_constants


func _fresh_save() -> void:
	GameState.story_flags = {}
	GameState.game_constants = {"dungeon_flags": {}}


## quest flag -> the quest's own prereq_flag, for every quest that has one.
func _quest_prereqs() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(QUEST_DIR):
		if not str(f).ends_with(".json"):
			continue
		var q = JSON.parse_string(FileAccess.get_file_as_string(QUEST_DIR + "/" + str(f)))
		if not (q is Dictionary) or str(q.get("prereq_flag", "")) == "":
			continue
		for o in q.get("objectives", []):
			for key in ["required_flag", "flag_on_complete"]:
				var flag := str(o.get(key, ""))
				if flag != "":
					out[flag] = str(q["prereq_flag"])
	return out


## [{village, masterite}] for every masterite any village script places, built off-tree.
func _placements() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(VILLAGE_DIR):
		if not str(f).ends_with(".gd"):
			continue
		var script: Script = load(VILLAGE_DIR + "/" + str(f))
		var methods: Array = []
		for m in script.get_script_method_list():
			if str(m["name"]).begins_with("_place_masterite"):
				methods.append(str(m["name"]))
		if methods.is_empty():
			continue
		var village = script.new()
		village.npcs = Node2D.new()
		for m in methods:
			village.call(m)
		for child in village.npcs.get_children():
			if child is MasteriteEncounter:
				village.npcs.remove_child(child)
				out.append({"village": str(f).get_basename(), "masterite": child})
		village.npcs.free()
		village.free()
	return out


func _quest_gated(placements: Array, prereqs: Dictionary) -> Array:
	return placements.filter(func(p): return prereqs.has(str(p["masterite"].quest_flag)))


func _free_all(placements: Array) -> void:
	for p in placements:
		if is_instance_valid(p["masterite"]) and not p["masterite"].is_inside_tree():
			p["masterite"].free()


func test_the_corpus_reaches_every_w1_masterite() -> void:
	var placements := _placements()
	var gated := _quest_gated(placements, _quest_prereqs())
	var names: Array = gated.map(func(p): return str(p["masterite"].monster_id))
	_free_all(placements)
	assert_gt(gated.size(), 3, "CONTROL: only %d quest-step masterites found (%s); the corpus is broken and the arms below pass for free" % [gated.size(), names])
	for id in ["masterite_tempo_medieval", "masterite_arbiter_medieval", "masterite_curator_medieval", "masterite_warden_medieval"]:
		assert_has(names, id, "the derived corpus must reach %s" % id)


func test_no_masterite_can_be_walked_into_before_its_quest_opens() -> void:
	_fresh_save()
	var prereqs := _quest_prereqs()
	var placements := _placements()
	var live: Array = []
	for p in _quest_gated(placements, prereqs):
		var m: MasteriteEncounter = p["masterite"]
		add_child_autofree(m)
		if m.monitoring or m.visible:
			live.append("%s's %s (its quest needs %s)" % [p["village"], m.monster_id, prereqs[str(m.quest_flag)]])
	_free_all(placements)
	assert_eq(live, [], "a new game can walk into a masterite whose quest is not open yet — escape is disabled and Retry re-runs it: %s" % ", ".join(live))


func test_the_rat_king_win_opens_them() -> void:
	_fresh_save()
	var prereqs := _quest_prereqs()
	GameState.game_constants["dungeon_flags"]["cave_rat_king_defeated"] = true  # what WhisperingCave writes on the win
	for flag in prereqs.values():
		GameState.game_constants[flag] = true
	var placements := _placements()
	var gated := _quest_gated(placements, prereqs)
	var hidden: Array = []
	for p in gated:
		var m: MasteriteEncounter = p["masterite"]
		add_child_autofree(m)
		if not m.monitoring:
			hidden.append(str(m.monster_id))
	_free_all(placements)
	assert_gt(gated.size(), 3, "PRECONDITION: the corpus is not empty")
	assert_eq(hidden, [], "CONTROL: after the Rat King every quest's masterite must be fightable, or the gate is a wall: %s" % ", ".join(hidden))
