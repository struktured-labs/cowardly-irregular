extends GutTest

## His 12-18 and 12-21 logs: every level-up and area entry asked the model whether to retune, 9 answered, 9 said "no_change".
## The service runs one request at a time, so each held up dialogue; on a paid API each cost money.

const DAEMON := "res://src/llm/RebalanceDaemon.gd"
const GAME_LOOP := "res://src/GameLoop.gd"
const QUIET := [
	{"type": "area_entered", "summary": "Entered Harmonia"},
	{"type": "level_up", "summary": "Mage reached level 22"},
	{"type": "item_obtained", "summary": "Obtained Potion x1"},
]


func _consts() -> Dictionary:
	return load(DAEMON).get_script_constant_map()


func test_a_routine_trigger_with_nothing_to_judge_is_not_asked() -> void:
	var routine: Array = _consts().get("NO_EVIDENCE_TRIGGERS", [])
	assert_gt(routine.size(), 0, "CONTROL: NO_EVIDENCE_TRIGGERS must be found")
	for t in routine:
		assert_false(RebalanceDaemon.worth_asking(t, []), "'%s' with no history has nothing to judge" % t)
		assert_false(RebalanceDaemon.worth_asking(t, QUIET), "'%s' after only walking, levelling and loot has nothing to judge" % t)


func test_a_recent_wipe_or_boss_win_is_still_asked_about() -> void:
	var evidence: Array = _consts().get("EVIDENCE_EVENTS", [])
	assert_eq(evidence.size(), 2, "CONTROL: a wipe and a boss win")
	for t in _consts().get("NO_EVIDENCE_TRIGGERS", []):
		for e in evidence:
			assert_true(RebalanceDaemon.worth_asking(t, QUIET + [{"type": e, "summary": "x"}]), "'%s' after a recent '%s' must still ask" % [t, e])


func test_a_trigger_that_is_evidence_always_asks() -> void:
	var routine: Array = _consts().get("NO_EVIDENCE_TRIGGERS", [])
	var asked := 0
	for k in _consts():
		if str(k).begins_with("TRIGGER_") and _consts()[k] not in routine:
			asked += 1
			assert_true(RebalanceDaemon.worth_asking(str(_consts()[k]), []), "'%s' must ask even with an empty history" % k)
	assert_gte(asked, 3, "CONTROL: a wipe, a boss win and a manual request")


func test_the_evidence_types_are_ones_the_game_logs() -> void:
	var logged: Dictionary = EventLog.new().get_script().get_script_constant_map()
	for e in _consts().get("EVIDENCE_EVENTS", []):
		assert_true(logged.values().has(e), "'%s' is not an EventLog type, so it could never count as evidence" % e)


func test_a_skipped_proposal_leaves_the_queue_and_says_so() -> void:
	var d := RebalanceDaemon.new()
	var said: Array = []
	d.logged.connect(func(l): said.append(l))
	assert_true(d.consider("area_entered", {"map_id": "x"}), "CONTROL: the trigger is still considered")
	assert_eq(d.pending.size(), 1, "CONTROL: and queued")
	said.clear()
	assert_true(d.skip_if_nothing_to_judge(0, QUIET), "a quiet history skips it")
	assert_eq(d.pending.size(), 0, "a skipped proposal must not sit in the queue as if an answer were coming")
	assert_eq(said.size(), 1, "the log promised an answer, so the skip must say there is none")
	assert_false(d.skip_if_nothing_to_judge(5, QUIET), "an index outside the queue is left for request_llm_proposal to report")


## A boss win and its level-up are queued in one frame and fetched later BY INDEX; removing the first lost the second.
func test_skipping_one_does_not_move_another_waiting_on_its_index() -> void:
	var d := RebalanceDaemon.new()
	assert_true(d.consider("level_up", {}), "CONTROL: the level-up is queued first")
	assert_true(d.consider("boss_defeat", {}), "CONTROL: the boss win is queued behind it")
	assert_true(d.skip_if_nothing_to_judge(0, QUIET), "CONTROL: the level-up is skipped")
	assert_eq(d.pending.size(), 2, "the boss win still sits at index 1, where its fetch will look")
	assert_eq(str(d.pending[1].get("trigger", "")) if d.pending.size() > 1 else "", "boss_defeat", "and it is the boss win")
	assert_eq(d.needs_review_count(), 0, "a skipped proposal must not read as waiting for the player")
	d.pending.pop_back()
	d.pending.append({"trigger": "area_entered", "status": "stub"})
	assert_true(d.skip_if_nothing_to_judge(1, QUIET), "CONTROL: a later quiet trigger is skipped too")
	assert_eq(d.pending.size(), 0, "and skipped entries do not pile up and push out proposals waiting for review")


func test_a_proposal_with_evidence_stays_queued() -> void:
	var d := RebalanceDaemon.new()
	d.consider("party_wipe", {})
	assert_false(d.skip_if_nothing_to_judge(0, []), "a wipe is never skipped")
	assert_eq(d.pending.size(), 1, "and stays queued for the model")


func test_the_game_checks_before_it_asks() -> void:
	var src: String = FileAccess.get_file_as_string(GAME_LOOP)
	var at: int = src.find("func _kick_off_rebalance_fetch")
	var body: String = src.substr(at, src.find("\nfunc ", at + 1) - at)
	var skip: int = body.find("if GameState.rebalance_daemon.skip_if_nothing_to_judge(proposal_idx, recent):\n\t\treturn")
	assert_gt(skip, -1, "GameLoop must skip a request with nothing to judge")
	assert_gt(body.find("await GameState.rebalance_daemon.request_llm_proposal"), skip, "and do it before asking the model")
