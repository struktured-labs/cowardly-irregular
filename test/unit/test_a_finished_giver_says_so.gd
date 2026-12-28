extends GutTest
## 2026-11-28 (cowir-story): after the turn-in a giver has no quest business, so it fell back to its constructor lines, and the five
## W1 dragon-village givers kept describing their problem as still open (Kes: "There's a man in gold armor by the south gate. He won't
## move." after you moved him). A quest may author dialogue.idle_after_complete, which the scripted path speaks once it is complete.

const NPCScript := preload("res://src/exploration/OverworldNPC.gd")
const W1_GIVERS := {
	"w1_eldertree_rangers_empty_house": "elder_vesper",
	"w1_frosthold_meltwater_clock": "clockkeeper_yara",
	"w1_grimhollow_foremans_ledger": "miner_trude",
	"w1_ironhaven_flame_speaks_wrong": "temple_keeper_sella",
	"w1_sandrift_water_on_the_road": "caravan_master_kes",
}
## Harmonia's givers whose own lines describe the job as open (Bram: "One came BACK.", Rowan's unsent letter). 2026-11-28.
const HARMONIA_GIVERS := {
	"world1_one_chicken_problem": "farmer_aldwick",
	"world1_untested_edge": "bram_smith",
	"world1_word_from_capital": "rowan_harmonia",
	## Orrery's wagon on the east road: "The cards will keep", after she read them and sent you on. 2026-12-21.
	"world1_fools_spread": "madame_orrery_w1",
}
## Maple Heights givers whose own lines argue the problem (Gerald: "That flower is NOT a violation.", Casper: "the wrong blue"). 2026-11-28.
const W2_GIVERS := {
	"world2_acceptable_variance": "gerald_w2",
	"world2_wrong_blue": "casper_kid",
	## Reg's route gossip ("Kids not missing, exactly. Relocated.") and the teen's mall log, both still open. 2026-11-30.
	"world2_relocated": "mail_carrier_w2",
	"world2_configuration_pending": "surplus_teen_w2",
	## The Community Center board: its 14-18 month wait notice, after the seven complaints were processed. 2026-12-18.
	"world2_forms_in_triplicate": "community_bulletin_board",
}
## Later-world givers whose own lines still describe the mystery (Sprocket's seven seconds, Clem's thing in the pipes, the Traveler still walking). 2026-11-28.
const LATE_GIVERS := {
	"world3_delay_in_everything": "sprocket_brasston",
	"world3_lamplighters_logic": "clem_lamplighter",
	## Flux (npc_id from his name): "the pipes... someone else's problem now", after you found his old colleague. 2026-11-30.
	"world3_before_the_regulator": "brigadier_flux",
	"world6_before_she_left": "traveler_w6",
	## Node Prime's district: "keeping more than it can carry", true of neither ending. 2026-11-30.
	"world5_allocated_never_freed": "memory_leak_district",
	## Orrery at the Vertex: "The waiting doesn't mind", after the last appointment ended the wait. 2026-12-18.
	"world6_last_appointment": "madame_orrery_w6",
	## The Vertex Shopkeeper: "..." and waiting, after the party gave them the word for what this is. 2026-12-19.
	"world6_the_last_thing": "last_shopkeeper_w6",
}
## Rivet Row givers whose own lines still describe the grievance (Voss's shift log, Dorrit's training, Grix's stock orders). 2026-11-29.
const W4_GIVERS := {
	"world4_words_per_conversation": "union_rep_w4",
	"world4_form_exception_alpha": "dorrit_w4",
	"world4_the_watercolors": "foreman_w4",
	## The tunnels' junction: "a spring is ticking too fast", after the beacon walked the rats to the cool section. 2026-12-18.
	"world4_below_specification": "rat_patrol_junction",
}
const OPEN_LINE := "There's a man in gold armor by the south gate. He won't move."

var _saved_quests: Dictionary


func before_each() -> void:
	_saved_quests = GameState.quests.duplicate(true)


func after_each() -> void:
	GameState.quests = _saved_quests


func _giver(npc_id: String) -> Node:
	var npc: Node = NPCScript.new()
	npc.npc_name = "Giver"
	npc.npc_id = npc_id
	npc.dialogue_lines = [OPEN_LINE]
	add_child_autofree(npc)
	return npc


func _set_state(qid: String, state: String) -> void:
	if state == "":
		GameState.quests.erase(qid)
	else:
		GameState.quests[qid] = {"state": state, "objective_index": 0}


func _authored(qid: String) -> Array:
	return (QuestSystem.get_quest(qid).get("dialogue", {}) as Dictionary).get("idle_after_complete", [])


func test_a_finished_giver_speaks_its_after_lines() -> void:
	var qid := "w1_sandrift_water_on_the_road"
	assert_false(_authored(qid).is_empty(), "CONTROL: the quest authors after-lines")
	var kes: Node = _giver(W1_GIVERS[qid])
	_set_state(qid, "complete")
	assert_eq(kes._static_source_lines(QuestSystem), _authored(qid), "a completed quest's giver speaks idle_after_complete")
	assert_false(kes._static_source_lines(QuestSystem).has(OPEN_LINE), "and no longer the line that says the road is blocked")


func test_an_unfinished_quest_keeps_the_givers_own_lines() -> void:
	var qid := "w1_sandrift_water_on_the_road"
	var kes: Node = _giver(W1_GIVERS[qid])
	for state in ["", "active"]:
		_set_state(qid, state)
		assert_eq(kes._static_source_lines(QuestSystem), [OPEN_LINE], "state '%s' keeps the constructor lines" % state)


func test_a_quest_without_after_lines_changes_nothing() -> void:
	var qid := "world1_chapter_three"
	assert_true(_authored(qid).is_empty(), "CONTROL: this quest authors none")
	var milo: Node = _giver("scholar_milo")
	_set_state(qid, "complete")
	assert_eq(milo._static_source_lines(QuestSystem), [OPEN_LINE], "no idle_after_complete means the giver's own lines")


func test_every_w1_giver_with_an_open_problem_has_after_lines() -> void:
	var gaps: Array = []
	var givers: Dictionary = W1_GIVERS.merged(HARMONIA_GIVERS).merged(W2_GIVERS).merged(LATE_GIVERS).merged(W4_GIVERS)
	for qid in givers:
		var q: Dictionary = QuestSystem.get_quest(qid)
		assert_eq(str(q.get("giver", {}).get("npc_id", "")), givers[qid], "CONTROL: %s is given by %s" % [qid, givers[qid]])
		var lines: Array = _authored(qid)
		if lines.size() < 2:
			gaps.append(qid)
		for l in lines:
			assert_true(l is String and not (l as String).strip_edges().is_empty(), "%s: a blank or non-string after-line" % qid)
	assert_eq(gaps, [], "W1 givers whose problem still reads as open after the turn-in")


## SteampunkOverworld places Flux by name alone (no npc_id), so his after-lines must reach him through the derived id.
func test_a_giver_named_but_not_ided_hears_the_ending() -> void:
	var qid := "world3_before_the_regulator"
	var flux: Node = NPCScript.new()
	flux.npc_name = "Brigadier Flux"
	flux.dialogue_lines = [OPEN_LINE]
	add_child_autofree(flux)
	assert_eq(flux.get_npc_id(), "brigadier_flux", "CONTROL: the name derives the quest's giver id")
	_set_state(qid, "complete")
	assert_eq(flux._static_source_lines(QuestSystem), _authored(qid), "Flux speaks his after-lines once Hartwick is found")
	_set_state(qid, "active")
	assert_eq(flux._static_source_lines(QuestSystem), [OPEN_LINE], "and his own lines before")


## The junction is placed by RivetRowTunnels with its examine text as its lines, so judge the real map's node, not a stand-in.
func test_the_tunnels_junction_stops_ticking_too_fast() -> void:
	var qid := "world4_below_specification"
	var gate := "cutscene_flag_world4_chapter2_complete"
	var had_gate: bool = GameState.story_flags.has(gate)
	var old_gate: Variant = GameState.story_flags.get(gate)
	GameState.set_story_flag(gate, true)
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave = load("res://src/maps/dungeons/RivetRowTunnels.gd").new()
	vp.add_child(cave)
	await get_tree().process_frame
	cave._generate_map_for_floor(1)
	cave._setup_transitions_for_floor(1)
	var junction: Node = null
	for c in cave.transitions.get_children():
		if c is OverworldNPC and not c.is_queued_for_deletion() and c.npc_id == "rat_patrol_junction":
			junction = c
	if had_gate:
		GameState.story_flags[gate] = old_gate
	else:
		GameState.story_flags.erase(gate)
	assert_not_null(junction, "CONTROL: the tunnels place the junction on floor 1")
	if junction == null:
		return
	var own: Array = junction.dialogue_lines.duplicate()
	assert_true(str(own).contains("ticking too fast"), "CONTROL: its own line still says the spring runs fast")
	_set_state(qid, "active")
	assert_eq(junction._static_source_lines(QuestSystem), own, "mid-quest it keeps its own line")
	_set_state(qid, "complete")
	var after: Array = junction._static_source_lines(QuestSystem)
	assert_eq(after, _authored(qid), "after the beacon it speaks the quest's after-lines")
	assert_false(str(after).contains("ticking too fast"), "and no longer the overwound spring")


## The board is an Area2D, not an OverworldNPC, so its own read path must reach the after-lines too.
func test_the_bulletin_board_shows_the_processed_backlog() -> void:
	var qid := "world2_forms_in_triplicate"
	var board: Node = load("res://src/exploration/BulletinBoard.gd").new()
	add_child_autofree(board)
	var authored: Array = _authored(qid)
	assert_gt(authored.size(), 1, "CONTROL: the quest authors after-lines for the board")
	_set_state(qid, "")
	var before: String = board._idle_line(QuestSystem, board.IDLE_LINE)
	assert_false(authored.has(before), "before the quest the board reads its usual line")
	_set_state(qid, "complete")
	var read: Array = []
	for _i in range(authored.size()):
		read.append(board._idle_line(QuestSystem, board.IDLE_LINE))
	assert_eq(read, authored, "after it, each read shows the next after-line")


## The wagon's own line is her decline ("The cards will keep"), so after the reading it must not come back as an after-line either.
func test_orrery_stops_waiting_to_read_the_cards() -> void:
	var qid := "world1_fools_spread"
	var own: String = FileAccess.get_file_as_string("res://src/exploration/OverworldScene.gd")
	assert_true(own.contains("The cards will keep"), "CONTROL: the wagon's own line still says the cards will keep")
	var orrery: Node = _giver("madame_orrery_w1")
	_set_state(qid, "complete")
	var after: Array = orrery._static_source_lines(QuestSystem)
	assert_eq(after, _authored(qid), "after the reading she speaks the quest's after-lines")
	assert_false(str(after).contains("will keep"), "and no longer says the cards are still waiting")


## Helpers whose own lines go stale (Aldrin: "I write letters home I don't send", Hartwick hiding who he was). 2026-12-21.
const HELPERS := {
	"world1_word_from_capital": "aldrin_scriptura",
	"world3_before_the_regulator": "cornelius_hartwick",
}


func test_a_helper_remembers_how_the_quest_ended() -> void:
	for qid in HELPERS:
		var id: String = HELPERS[qid]
		var authored: Array = (QuestSystem.get_quest(qid).get("helpers_after_complete", {}) as Dictionary).get(id, [])
		assert_gt(authored.size(), 1, "%s authors after-lines for %s" % [qid, id])
		var npc: Node = _giver(id)
		for state in ["", "active"]:
			_set_state(qid, state)
			assert_eq(npc._static_source_lines(QuestSystem), [OPEN_LINE], "%s keeps their own lines in state '%s'" % [id, state])
		_set_state(qid, "complete")
		assert_eq(npc._static_source_lines(QuestSystem), authored, "%s speaks the after-lines once %s is done" % [id, qid])


## A helpers entry must name an NPC the quest really sends you to, or its lines can never be earned.
func test_every_helper_entry_names_a_step_npc() -> void:
	var seen: int = 0
	for qid in QuestSystem._quests:
		var q: Dictionary = QuestSystem.get_quest(qid)
		var targets: Array = (q.get("objectives", []) as Array).map(func(o): return str(o.get("target_npc", "")))
		for id in (q.get("helpers_after_complete", {}) as Dictionary):
			seen += 1
			assert_true(targets.has(id), "%s: '%s' is not the target of any step" % [qid, id])
			assert_ne(str(q.get("giver", {}).get("npc_id", "")), id, "%s: the giver uses idle_after_complete" % qid)
	assert_gte(seen, HELPERS.size(), "CONTROL: the helper entries were read")
