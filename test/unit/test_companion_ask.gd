extends GutTest

## The Ask topics: every one resolves to a line for any map, no objective and empty pools, and the generated facts match the data.

const MAPS := ["overworld", "harmonia_village", "whispering_cave", "fire_dragon_cave", "castle_harmonia",
	"suburban_overworld", "steampunk_overworld", "industrial_overworld", "overworld_forest", "no_such_map", ""]
const POOLS := ["greet", "objective_prefix", "area_prefix", "enemy_prefix", "rules_tips", "idle_barks", "scout_intro"]
const WORLDS := ["1", "2", "3", "4"]
const SOURCES := ["res://src/companion/CompanionAsk.gd", "res://src/companion/CompanionBarks.gd",
	"res://src/ui/CompanionAskMenu.gd", "res://data/companion_lines.json"]

var _held_flags: Dictionary = {}


func before_each() -> void:
	_held_flags = GameState.story_flags.duplicate(true)


func after_each() -> void:
	GameState.story_flags = _held_flags


func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _rng(seed_value: int = 7) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func _answer(topics: Array, id: String) -> String:
	for t in topics:
		if str(t["id"]) == id:
			return str(t["answer"])
	return ""


func _assert_all_resolve(topics: Array, what: String) -> void:
	assert_eq(topics.size(), CompanionAsk.TOPIC_ORDER.size(), "%s: one entry per topic" % what)
	for i in topics.size():
		var t: Dictionary = topics[i]
		assert_eq(str(t.get("id", "")), str(CompanionAsk.TOPIC_ORDER[i]), "%s: topics keep their order" % what)
		assert_ne(str(t.get("label", "")).strip_edges(), "", "%s: %s has a label" % [what, t.get("id")])
		var answer := str(t.get("answer", ""))
		assert_ne(answer.strip_edges(), "", "%s: %s answers something" % [what, t.get("id")])
		assert_false(answer.contains("{") or answer.contains("}"), "%s: %s left a token unreplaced: %s" % [what, t.get("id"), answer])


func test_the_line_file_parses_and_is_marked_draft() -> void:
	var lines := _json(CompanionData.LINES_PATH)
	assert_false(lines.is_empty(), "companion_lines.json parses to an object")
	# Story's file uses _draft (needs a ruling). The ask-lane placeholder used _status PLACEHOLDER.
	var status := str(lines.get("_status", ""))
	var draft := str(lines.get("_draft", ""))
	assert_true(status.begins_with("PLACEHOLDER") or draft.to_lower().contains("draft") or draft.to_lower().contains("ruling"),
		"the text is marked as a draft awaiting a ruling")
	for pool in POOLS:
		var rows: Variant = lines.get(pool, null)
		assert_true(rows is Array and not (rows as Array).is_empty(), "pool '%s' is a non-empty list" % pool)
	var lore: Variant = lines.get("lore_wrong", null)
	assert_true(lore is Dictionary, "lore_wrong is keyed by world")
	for w in WORLDS:
		var rows: Variant = (lore as Dictionary).get(w, null) if lore is Dictionary else null
		assert_true(rows is Array and not (rows as Array).is_empty(), "lore_wrong has lines for world %s" % w)


func _every_line(lines: Dictionary) -> Array:
	var out: Array = []
	for key in lines:
		if str(key).begins_with("_"):
			continue
		var value: Variant = lines[key]
		var lists: Array = (value as Dictionary).values() if value is Dictionary else [value]
		for rows in lists:
			if rows is Array:
				out.append_array(rows)
	return out


## 2026-12-01 (cowir-story): five fallbacks had him call himself by the short name ({name}). His own lines use {self}.
func test_he_never_calls_himself_by_the_short_name() -> void:
	var own: Array = _every_line(_json(CompanionData.LINES_PATH))
	own.append_array(CompanionAsk.FALLBACKS.values())
	own.append_array([CompanionAsk.NO_OBJECTIVE, CompanionAsk.NO_SPAWNS, CompanionAsk.NO_ENEMIES])
	assert_gt(own.size(), 40, "PRECONDITION: pools, fallbacks and the three empty answers were read")
	assert_ne(CompanionData.DISPLAY_NAME, CompanionData.SELF_NAME, "CONTROL: the two names differ, so the rule can be judged")
	var named := 0
	for line in own:
		var shown := CompanionData.format_line(str(line))
		if shown.contains(CompanionData.DISPLAY_NAME):
			named += 1
		assert_eq(shown.replace(CompanionData.SELF_NAME, "").count(CompanionData.DISPLAY_NAME), 0, "in his own words he is %s: '%s'" % [CompanionData.SELF_NAME, shown])
	assert_gt(named, 4, "CONTROL: some of his lines do name him")


## 2026-12-01 (cowir-story): the three lead-in pools were written to run straight into a fragment ("It is called ", "we must "),
## but the code joins a lead-in and a whole sentence with one space, so he said "It is called  This is Whispering Cave."
func test_a_lead_in_reads_as_a_sentence_before_what_the_code_adds() -> void:
	var lines := _json(CompanionData.LINES_PATH)
	var ends := {"objective_prefix": [":"], "enemy_prefix": [":"], "area_prefix": [".", "!", "?"]}
	var judged := 0
	for pool in ends:
		for line in lines.get(pool, []):
			judged += 1
			var text := str(line)
			assert_eq(text, text.strip_edges(), "%s: a lead-in must not carry its own spacing: '%s'" % [pool, text])
			assert_true((ends[pool] as Array).has(text.right(1)), "%s: '%s' must end %s, since a whole sentence follows it" % [pool, text, ends[pool]])
	assert_gt(judged, 6, "PRECONDITION: the three pools were read")
	var area := {"lines": lines, "rng": _rng(), "area_name": "Whispering Cave"}
	for seed_value in 12:
		area["rng"] = _rng(seed_value)
		var said := CompanionAsk._answer_this_area(CompanionAsk._resolved(area, false))
		assert_false(said.contains("  "), "no doubled space in: %s" % said)
		assert_false(said.contains("called This is") or said.contains(", This is") or said.contains(": This is"), "the lead-in must not run into the area sentence: %s" % said)


## 2026-12-01 (cowir-story): five fallbacks had him call himself "Snary" ({name}). His own lines say "Prince Snary" ({self}).
func test_he_never_calls_himself_plain_snary() -> void:
	var own: Array = _every_line(_json(CompanionData.LINES_PATH))
	own.append_array(CompanionAsk.FALLBACKS.values())
	own.append_array([CompanionAsk.NO_OBJECTIVE, CompanionAsk.NO_SPAWNS, CompanionAsk.NO_ENEMIES])
	assert_gt(own.size(), 40, "PRECONDITION: pools, fallbacks and the three empty answers were read")
	assert_ne(CompanionData.DISPLAY_NAME, CompanionData.SELF_NAME, "CONTROL: the two names differ, so the rule can be judged")
	var named := 0
	for line in own:
		var shown := CompanionData.format_line(str(line))
		if shown.contains(CompanionData.DISPLAY_NAME):
			named += 1
		assert_eq(shown.replace(CompanionData.SELF_NAME, "").count(CompanionData.DISPLAY_NAME), 0, "in his own words he is %s: '%s'" % [CompanionData.SELF_NAME, shown])
	assert_gt(named, 4, "CONTROL: some of his lines do name him")


func test_every_token_in_the_line_file_is_known() -> void:
	assert_true(CompanionData.format_line("{no_such_token}").contains("{"), "CONTROL: an unknown token survives format_line")
	var all := _every_line(_json(CompanionData.LINES_PATH))
	assert_gt(all.size(), 30, "PRECONDITION: the sweep read the pools")
	var tokens := 0
	for line in all:
		assert_true(line is String and (line as String).strip_edges() != "", "every line is non-empty text")
		tokens += str(line).count("{")
		var shown := CompanionData.format_line(str(line))
		assert_false(shown.contains("{") or shown.contains("}"), "unknown token in: %s" % str(line))
	assert_gt(tokens, 0, "PRECONDITION: the pools really use tokens")


func test_the_display_name_is_written_in_one_file_only() -> void:
	assert_true(FileAccess.get_file_as_string("res://src/companion/CompanionData.gd").contains(CompanionData.DISPLAY_NAME),
		"CONTROL: the scan can find the name where it is declared")
	var names: Array = [CompanionData.DISPLAY_NAME, "Cinderhorn"]
	var consts: Dictionary = (CompanionData as Script).get_script_constant_map()
	if consts.has("SHORT_NAME"):
		names.append(str(consts["SHORT_NAME"]))
	for path in SOURCES:
		var src := FileAccess.get_file_as_string(path)
		assert_gt(src.length(), 0, "PRECONDITION: %s is readable" % path)
		# companion_lines.json may mention the name in a _draft/_status note explaining the tokens;
		# only the spoken pools have to stay token-only.
		if path.ends_with("companion_lines.json"):
			var parsed := _json(path)
			src = ""
			for line in _every_line(parsed):
				src += str(line) + "\n"
		for n in names:
			assert_false(src.to_lower().contains(str(n).to_lower()), "%s spells the name '%s' instead of reading CompanionData" % [path, n])


func test_every_topic_resolves_on_real_maps() -> void:
	for map_id in MAPS:
		_assert_all_resolve(CompanionAsk.get_topics({"map_id": map_id, "rng": _rng()}), "map '%s'" % map_id)


func test_every_topic_resolves_with_no_objective_and_empty_pools() -> void:
	for map_id in MAPS:
		var ctx := {"map_id": map_id, "objective": "", "lines": {}, "pool": [], "party_jobs": [], "rng": _rng()}
		_assert_all_resolve(CompanionAsk.get_topics(ctx), "bare '%s'" % map_id)
	assert_eq(_answer(CompanionAsk.get_topics({"map_id": "overworld", "objective": "", "rng": _rng()}), "where_next"),
		CompanionAsk.NO_OBJECTIVE, "no objective says so rather than naming one")


func test_every_topic_resolves_with_no_context_at_all() -> void:
	_assert_all_resolve(CompanionAsk.get_topics(), "live")
	assert_ne(CompanionAsk.greeting().strip_edges(), "", "the greeting resolves live")


func test_malformed_pools_fall_back_to_a_line() -> void:
	var junk := {"greet": 5, "objective_prefix": [], "area_prefix": [null, "", 3], "enemy_prefix": "nope",
		"rules_tips": {}, "lore_wrong": {"1": []}, "scout_intro": [""]}
	var ctx := {"map_id": "overworld", "lines": junk, "pool": ["slime"], "objective": "Do the thing", "world": 1, "rng": _rng()}
	_assert_all_resolve(CompanionAsk.get_topics(ctx), "junk pools")
	assert_ne(CompanionAsk.greeting(ctx).strip_edges(), "", "a non-list pool still greets")
	assert_ne(CompanionAsk.scout_line(ctx).strip_edges(), "", "an empty intro pool still scouts")


func test_where_next_names_the_objective_it_is_given() -> void:
	var topics := CompanionAsk.get_topics({"map_id": "overworld", "objective": "Defeat the Cave Rat King", "rng": _rng()})
	assert_true(_answer(topics, "where_next").contains("efeat the Cave Rat King"), "the direction is the objective, verbatim (its first letter may be lowercased to fit his sentence)")


func test_the_live_objective_is_the_quest_logs() -> void:
	var quest_log := QuestLog.new()
	assert_true(quest_log.has_method("_find_active_objective_text"), "FLOOR: QuestLog still answers the active objective")
	var expected := str(quest_log.call("_find_active_objective_text"))
	quest_log.free()
	var tracker := QuestTracker.new()
	assert_true(tracker.has_method("_entry_reached"), "FLOOR: QuestTracker still judges its entries")
	tracker.free()
	assert_ne(expected, "", "PRECONDITION: this state has an active objective")
	assert_eq(CompanionAsk.active_objective(), expected, "he reads the Quest Log's own next objective")
	assert_true(_answer(CompanionAsk.get_topics({"map_id": "overworld", "rng": _rng()}), "where_next").contains(expected.trim_suffix(".").substr(1)),
		"and Where next? says it")


func test_spawns_and_drops_come_from_the_data() -> void:
	var monsters := _json(CompanionAsk.MONSTERS_PATH)
	var items := _json(CompanionAsk.ITEMS_PATH)
	var pools := _json(CompanionAsk.ENEMY_POOLS_PATH)
	var pool: Array = pools.get("cave_floor_3", [])
	assert_gt(pool.size(), 1, "PRECONDITION: the pool under test is real")
	var topics := CompanionAsk.get_topics({"map_id": "whispering_cave", "pool": pool, "rng": _rng()})
	var area := _answer(topics, "this_area")
	var enemies := _answer(topics, "enemies")
	var checked := 0
	for id in pool:
		var row: Dictionary = monsters.get(str(id), {})
		assert_false(row.is_empty(), "PRECONDITION: %s is in the catalog" % id)
		assert_true(area.contains(str(row["name"])), "This area names %s" % row["name"])
		assert_true(enemies.contains(str(row["name"])), "Enemies names %s" % row["name"])
		for w in row.get("weaknesses", []):
			assert_true(enemies.contains(str(w)), "%s is weak to %s and he says so" % [id, w])
			checked += 1
		var best: Dictionary = {}
		for d in row.get("drop_table", []):
			if best.is_empty() or float(d["chance"]) > float(best["chance"]):
				best = d
		if not best.is_empty():
			var item_name := str((items.get(str(best["item"]), {}) as Dictionary).get("name", ""))
			assert_ne(item_name, "", "PRECONDITION: %s resolves in items.json" % best["item"])
			assert_true(enemies.contains("%s (%d%%)" % [item_name, int(round(float(best["chance"]) * 100.0))]),
				"%s's likeliest drop and its chance are stated: %s" % [id, enemies])
			checked += 1
	assert_gt(checked, 2, "the sweep judged real weaknesses and drops")


func test_a_levelled_spawn_id_is_named_as_its_species() -> void:
	var marked := "slime%s3" % EncounterSystem.LEVEL_MARK
	assert_eq(EncounterSystem.spawn_base_id(marked), "slime", "PRECONDITION: the id carries a level mark")
	var topics := CompanionAsk.get_topics({"map_id": "overworld", "pool": [marked, "slime"], "rng": _rng()})
	var area := _answer(topics, "this_area")
	assert_true(area.contains("Slime"), "the species is named")
	assert_eq(area.count("Slime"), 1, "and once, not once per level: %s" % area)
	assert_false(area.contains(EncounterSystem.LEVEL_MARK), "the level mark never reaches the player")


func test_a_safe_area_says_nothing_spawns() -> void:
	var topics := CompanionAsk.get_topics({"map_id": "harmonia_village", "pool": [], "rng": _rng()})
	assert_true(_answer(topics, "this_area").contains(CompanionAsk.NO_SPAWNS), "This area admits nothing spawns")
	assert_eq(_answer(topics, "enemies"), CompanionAsk.NO_ENEMIES, "Enemies has nobody to describe")
	assert_eq(CompanionAsk.scout_line({"map_id": "harmonia_village", "pool": [], "rng": _rng()}), "", "and there is no scout report")


func test_the_rules_tip_adds_a_fact_from_the_partys_jobs() -> void:
	var jobs := _json(CompanionAsk.JOBS_PATH)
	var label := str((jobs["bard"] as Dictionary)["free_move"]["label"])
	assert_ne(label, "", "PRECONDITION: the Bard has a free move")
	var with_job := _answer(CompanionAsk.get_topics({"map_id": "overworld", "party_jobs": ["bard"], "rng": _rng()}), "rules_tips")
	var without := _answer(CompanionAsk.get_topics({"map_id": "overworld", "party_jobs": [], "rng": _rng()}), "rules_tips")
	assert_true(with_job.contains(label), "the Bard's free move is named: %s" % with_job)
	assert_false(without.contains("AP, so"), "CONTROL: no party, no generated fact")


func test_about_you_draws_from_the_worlds_own_lore() -> void:
	var lines := _json(CompanionData.LINES_PATH)
	for w in WORLDS:
		var answer := _answer(CompanionAsk.get_topics({"map_id": "overworld", "world": int(w), "lines": lines, "rng": _rng(int(w))}), "about_you")
		var pool: Array = []
		for raw in lines["lore_wrong"][w]:
			pool.append(CompanionData.format_line(str(raw)))
		assert_true(pool.has(answer), "world %s answers from its own pool: %s" % [w, answer])
	_assert_all_resolve(CompanionAsk.get_topics({"map_id": "overworld", "world": 6, "lines": lines, "rng": _rng()}), "a world with no lore yet")


func test_the_flag_gates_availability() -> void:
	GameState.story_flags.erase(CompanionData.FLAG_WITH_PARTY)
	assert_false(CompanionAsk.is_available(), "no companion, nothing to ask")
	GameState.set_story_flag(CompanionData.FLAG_WITH_PARTY, true)
	assert_true(CompanionAsk.is_available(), "with the party, he answers")
	GameState.set_story_flag(CompanionData.FLAG_WITH_PARTY, false)
	assert_false(CompanionAsk.is_available(), "and stops when the flag is cleared")


## t366u follow-up: a lead-in plus the quest objective reads as one sentence.
func test_a_lead_in_joins_its_fact_cleanly() -> void:
	assert_eq(CompanionAsk.join_prefix("The ancient path is clear. We ", "Speak with Elder Theron in Harmonia."), "The ancient path is clear. We speak with Elder Theron in Harmonia.")
	assert_eq(CompanionAsk.join_prefix("My grandfather would say we must ", "Defeat the Rat King."), "My grandfather would say we must defeat the Rat King.")
	assert_eq(CompanionAsk.join_prefix("Our quest, as I decreed it: ", "Speak with Elder Theron."), "Our quest, as I decreed it: Speak with Elder Theron.")
	assert_eq(CompanionAsk.join_prefix("We ", "Elder Theron awaits."), "We Elder Theron awaits.", "a proper noun keeps its capital")
	assert_eq(CompanionAsk.join_prefix("Behold,  ", "  Harmonia."), "Behold, Harmonia.")


func test_no_answer_has_a_double_space_or_a_capital_after_a_mid_sentence_lead_in() -> void:
	var pools: Dictionary = {}
	var raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/companion_lines.json"))
	if raw is Dictionary:
		pools = raw
	for key in ["objective_prefix", "area_prefix", "enemy_prefix"]:
		for lead in pools.get(key, []):
			for fact in ["Speak with Elder Theron in Harmonia.", "Overworld.", "Slime: drops potion."]:
				var joined := CompanionAsk.join_prefix(CompanionData.format_line(str(lead)), fact)
				assert_false(joined.contains("  "), "no double space: %s" % joined)
				var lead_s := CompanionData.format_line(str(lead)).strip_edges()
				if not (lead_s.right(1) in [".", "!", "?", ":", ";"]) and fact.begins_with("Speak"):
					assert_true(joined.contains(" speak with"), "mid-sentence lead-in lowercases the verb: %s" % joined)
