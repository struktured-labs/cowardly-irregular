extends GutTest
## 2026-12-19 (cowir-story): a giver speaks its in_progress line from the step after the accept, so it must not quote a later step (Casper's "one digit off", the wall's overdue book, the stack's message).

## quest id -> {the step that first tells it (its target_npc or required_flag), the words it tells}
const TOLD_LATER := {
	"world2_wrong_blue": {"by": "surplus_teen_w2", "words": ["one digit", "digit off"]},
	"world1_thirty_seven": {"by": "guild_scholar_scriptura", "words": ["book", "overdue", "palace district"]},
	"world5_termination_condition": {"by": "quest_world5_termination_condition_stack_read", "words": ["message", "first person", "sender"]},
	"world2_forms_in_triplicate": {"by": "quest_world2_forms_in_triplicate_backlog_obtained", "words": ["forty-seven", "flagged", "review queue"]},
	"world5_allocated_never_freed": {"by": "quest_world5_allocated_never_freed_origin_found", "words": ["remember_all", "version 0.3", "wanted"]},
}


func _step_of(q: Dictionary, by: String) -> int:
	var objectives: Array = q.get("objectives", [])
	for i in range(objectives.size()):
		if by in [str(objectives[i].get("target_npc", "")), str(objectives[i].get("required_flag", ""))]:
			return i
	return -1


func test_a_givers_mid_quest_line_does_not_quote_a_later_step() -> void:
	for qid in TOLD_LATER:
		var q: Dictionary = QuestSystem.get_quest(qid)
		var told: Dictionary = TOLD_LATER[qid]
		assert_gt(_step_of(q, told.by), 0, "CONTROL: %s meets %s after the giver's own step" % [qid, told.by])
		var lines: Array = q.get("dialogue", {}).get("in_progress", [])
		assert_gt(lines.size(), 0, "CONTROL: %s has a mid-quest line" % qid)
		for l in lines:
			var t: String = str(l.get("text", "") if l is Dictionary else l).to_lower()
			for w in told.words:
				assert_false(t.contains(w), "%s: the giver's mid-quest line says '%s' before step '%s' has told it" % [qid, w, told.by])
