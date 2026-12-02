extends GutTest

## A schema-ignoring server writes "No Change" or "EXP_MULTIPLIER"; the guard and the daemon now read that as the listed member, and nothing outside the list.

const LS := preload("res://src/llm/LLMService.gd")
const DAEMON := preload("res://src/llm/RebalanceDaemon.gd")
const VERDICTS := ["nudge_easier", "nudge_harder", "no_change"]

var _svc = null


func before_each() -> void:
	_svc = LS.new()
	add_child_autofree(_svc)


func _verdict(word: String) -> Variant:
	var got: Variant = _svc._guard_json('{"verdict": "%s"}' % word, {"verdict": VERDICTS}, "FALLBACK")
	return (got as Dictionary)["verdict"] if got is Dictionary else got


func test_an_exact_member_still_passes() -> void:
	assert_eq(_verdict("no_change"), "no_change", "CONTROL: the authored spelling passes as before")


func test_a_member_in_the_models_own_case_is_that_member() -> void:
	for word in ["No_Change", "NO_CHANGE", "no change", "Nudge-Easier", " nudge_harder "]:
		var want: String = word.strip_edges().to_lower().replace(" ", "_").replace("-", "_")
		assert_eq(_verdict(word), want, "the model wrote %s, which is %s" % [word, want])


func test_a_non_member_still_falls_back() -> void:
	for word in ["explode", "no_changes", "nudge", ""]:
		assert_eq(_verdict(word), "FALLBACK", "%s is not a verdict" % word)
	assert_eq(_svc._guard_json('{"tier": "2"}', {"tier": [1, 2, 3]}, "FALLBACK"), "FALLBACK", "CONTROL: a string is still not a number")


func test_two_members_that_fold_alike_match_neither() -> void:
	var got: Variant = _svc._guard_json('{"k": "A B"}', {"k": ["a_b", "a-b"]}, "FALLBACK")
	assert_eq(got, "FALLBACK", "an ambiguous answer is refused, not guessed")


func test_a_dial_named_in_its_own_case_is_that_dial() -> void:
	var deltas: Array = [{"constant": "EXP_MULTIPLIER", "multiplier": 1.1}, {"constant": "gold multiplier", "multiplier": 0.9},
		{"constant": "Encounter-Rate", "multiplier": 1.0}, {"constant": "damage_multiplier", "multiplier": 2.0}]
	DAEMON._canonical_constants(deltas)
	assert_eq(deltas.map(func(d): return d["constant"]), ["exp_multiplier", "gold_multiplier", "encounter_rate", "damage_multiplier"],
		"listed dials take their listed spelling; an unlisted one is left for the safelist to refuse")
	assert_false("damage_multiplier" in DAEMON.ALLOWED_CONSTANTS, "CONTROL: the unlisted dial really is unlisted")


## Party lines: the guard required mood, which nothing reads and validate_party_line already defaults, so a bare line fell back.
func test_a_party_line_without_a_mood_is_kept() -> void:
	var DP = load("res://src/llm/DialoguePrompts.gd")
	assert_true(DP.SCHEMA_PARTY_LINE.has("mood"), "CONTROL: the server is still asked for a mood")
	var got: Variant = _svc._guard_json('{"line": "We hold."}', DP.PARTY_LINE_GUARD, "FALLBACK")
	assert_true(got is Dictionary, "THE DEFECT: a line without a mood was thrown away")
	assert_eq(str(DP.validate_party_line(got).get("line", "")), "We hold.", "and it reaches the bubble")
	assert_eq(_svc._guard_json('{"mood": "calm"}', DP.PARTY_LINE_GUARD, "FALLBACK"), "FALLBACK", "a reply with no line still falls back")


func test_the_party_line_server_schema_is_unchanged() -> void:
	var DP = load("res://src/llm/DialoguePrompts.gd")
	assert_eq(DP.party_line_wire_schema(), LS.to_json_schema(DP.SCHEMA_PARTY_LINE), "the server sees exactly what it saw before")


func test_both_party_line_asks_use_the_light_guard() -> void:
	for path in ["res://src/battle/BattleManager.gd", "res://src/llm/VoicePool.gd"]:
		var src: String = FileAccess.get_file_as_string(path)
		assert_gt(src.length(), 0, "CONTROL: %s is readable" % path)
		assert_false(src.contains("SCHEMA_PARTY_LINE"), "%s must not guard a party line with the mood-requiring schema" % path)
		assert_true(src.contains("PARTY_LINE_GUARD") and src.contains("party_line_wire_schema()"), "%s asks with the light guard and the full wire schema" % path)


## NPC conversations: the merged reply+choices ask lost the NPC's reply whenever the model left the choices out.
func test_a_combined_reply_without_choices_keeps_the_reply() -> void:
	var DP = load("res://src/llm/DialoguePrompts.gd")
	var got: Variant = _svc._guard_json('{"reply": "The well ran dry in spring."}', DP.COMBINED_REPLY_GUARD, "FALLBACK")
	assert_true(got is Dictionary, "THE DEFECT: a reply without choices was thrown away")
	var v: Dictionary = DP.validate_combined_reply(got, 3, 0)
	assert_eq(str(v.get("reply", "")), "The well ran dry in spring.", "the NPC says what the model wrote")
	assert_gt((v.get("choices", []) as Array).size(), 0, "and the player still gets choices to pick from")
	assert_eq(DP.combined_reply_wire_schema(), LS.to_json_schema(DP.SCHEMA_COMBINED_REPLY), "the server sees exactly what it saw before")
	var src: String = FileAccess.get_file_as_string("res://src/llm/DynamicConversation.gd")
	assert_false(src.contains("SCHEMA_COMBINED_REPLY"), "the merged ask no longer guards with the choices-requiring schema")
	assert_true(src.contains("COMBINED_REPLY_GUARD") and src.contains("combined_reply_wire_schema()"), "it guards lightly and sends the full wire schema")


## Rule Composer (plain JSON, no server schema): rules with no name or description were refused as an unreadable reply.
func test_a_composition_without_its_labels_keeps_its_rules() -> void:
	var DP = load("res://src/llm/DialoguePrompts.gd")
	var raw := '{"rules_json": [{"conditions": [{"type": "always"}], "actions": [{"type": "attack"}]}]}'
	assert_eq(_svc._guard_json(raw, DP.SCHEMA_RULE_COMPOSITION, "FALLBACK"), "FALLBACK", "CONTROL: the full schema refuses it, which is the defect")
	var got: Variant = _svc._guard_json(raw, DP.RULE_COMPOSITION_GUARD, "FALLBACK")
	assert_true(got is Dictionary, "the composer's guard keeps a reply that carries its rules")
	assert_eq(_svc._guard_json('{"name": "n", "description": "d"}', DP.RULE_COMPOSITION_GUARD, "FALLBACK"), "FALLBACK", "a reply with no rules still falls back")
	var src: String = FileAccess.get_file_as_string("res://src/llm/RuleComposer.gd")
	assert_true(src.contains("RULE_COMPOSITION_GUARD") and not src.contains("complete_json(prompt, DialoguePromptsScript.SCHEMA_RULE_COMPOSITION"), "the composer asks with the light guard")
