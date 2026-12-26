extends GutTest

## In-place party pop (presentation:"pop" + the party_pop step): the staged-puppet machinery made
## lightweight. Covers the data contract, the first-chest and stair-puzzle restaging (no backdrop, no
## scene change), expand / step-out / collapse ordering, skip at any point, an absent speaker, the
## trigger registry, and that the village's staged scenes behave as before.

const DIRECTOR := "res://src/cutscene/CutsceneDirector.gd"
const CHEST := "res://data/cutscenes/event_chat_first_dungeon_loot.json"
const STAIR := "res://data/cutscenes/event_chat_cave_stair_trope.json"
const VILLAGE := ["res://data/cutscenes/world1_harmonia_after_cave.json", "res://data/cutscenes/world1_chapter1.json"]
const TEST_SCENE_ID := "party_pop_unit_test"
const TOUCHED := ["cutscene_flag_party_pop_unit_done", "cutscene_seen_party_pop_unit_test"]

var _saved_map = null
var _stage: Node2D = null
var _player: Node2D = null
var _shown: Array = []  ## outlives the panel, which the director frees at the end of a scene


## A stand-in dialogue panel: records when it was shown and what the stage looked like then.
class FakeDialogue extends CanvasLayer:
	signal dialogue_finished
	var shown: Array = []
	var on_show: Callable = Callable()
	var finish_on_show: bool = true
	func show_dialogue(lines: Array) -> void:
		shown.append(lines)
		if on_show.is_valid():
			on_show.call_deferred()  # the real panel is asynchronous: the director is awaiting by the time anything reacts
		if finish_on_show:
			dialogue_finished.emit.call_deferred()
	func skip_all() -> void:
		dialogue_finished.emit.call_deferred()


func before_each() -> void:
	_saved_map = MapSystem.current_map if MapSystem else null
	_shown = []
	_stage = Node2D.new()
	add_child_autofree(_stage)
	if MapSystem:
		MapSystem.current_map = _stage
	_player = Node2D.new()
	_player.add_to_group("player")
	_player.global_position = Vector2(300, 200)
	_stage.add_child(_player)
	for k in TOUCHED:
		GameState.game_constants.erase(k)


func after_each() -> void:
	if MapSystem:
		MapSystem.current_map = _saved_map
	for k in TOUCHED:
		GameState.game_constants.erase(k)
	for k in GameState.game_constants.keys():
		if str(k).begins_with("cutscene_seen_" + TEST_SCENE_ID) or str(k).find(TEST_SCENE_ID) >= 0:
			GameState.game_constants.erase(k)
	PartyPop.rows_override = null
	PartyPop.director_override = null
	PartyPop._scheduled.clear()


func _json(path: String) -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "%s parses" % path)
	return parsed if parsed is Dictionary else {}


func _line(speaker: String, text: String = "x") -> Dictionary:
	return {"speaker": speaker, "text": text, "theme": speaker.to_lower(), "portrait": speaker.to_lower()}


func _scene(step_extra: Dictionary = {}, speakers: Array = ["Rogue", "Fighter", "Rogue"]) -> Dictionary:
	var lines: Array = []
	for s in speakers:
		lines.append(_line(str(s)))
	var step := {"type": "party_pop", "speaker": "rogue", "lines": lines, "expand_sec": 0.06, "collapse_sec": 0.06}
	step.merge(step_extra, true)
	return {"id": TEST_SCENE_ID, "world": 1, "presentation": "pop",
		"steps": [step, {"type": "set_flag", "flag": "party_pop_unit_done", "value": true}]}


func _fake() -> FakeDialogue:
	var f := FakeDialogue.new()
	f.shown = _shown
	return f


func _director(fake: FakeDialogue = null) -> CutsceneDirector:
	var d := CutsceneDirector.new()
	add_child_autofree(d)
	if fake:
		d.add_child(fake)
		d._dialogue = fake
	return d


## Plays the scene, then lets the frame that resumed us finish, so no node is freed while a fake panel is still mid-emit.
func _play(d: CutsceneDirector, scene: Dictionary) -> void:
	await d.play_cutscene_from_data(TEST_SCENE_ID, scene)
	await get_tree().process_frame


func _puppets() -> int:
	var n := 0
	for c in _stage.get_children():
		if c is CutsceneActor and not c.is_queued_for_deletion():
			n += 1
	return n


## ───────────────────────── data contract ─────────────────────────

func test_a_good_step_validates() -> void:
	var step: Dictionary = _scene()["steps"][0]
	assert_eq(PartyPop.validate_step(step), [], "a well-formed party_pop has no problems")


func test_a_bad_step_names_each_problem() -> void:
	assert_false(PartyPop.validate_step({"type": "party_pop", "lines": []}).is_empty(), "empty lines")
	assert_false(PartyPop.validate_step({"type": "party_pop", "lines": [_line("Rogue")], "speaker": "Elder Theron"}).is_empty(), "speaker must be a party member")
	assert_false(PartyPop.validate_step({"type": "party_pop", "lines": [_line("Theron")]}).is_empty(), "no party speaker at all")
	assert_false(PartyPop.validate_step({"type": "party_pop", "lines": [_line("Rogue")], "fallback": "explode"}).is_empty(), "unknown fallback")
	assert_false(PartyPop.validate_step({"type": "party_pop", "lines": [_line("Rogue")], "expand_sec": 99}).is_empty(), "out-of-range timing")
	assert_false(PartyPop.validate_step({"type": "party_pop", "lines": [_line("Rogue")], "party": ["rogue", "dragon"]}).is_empty(), "unknown party job")
	assert_false(PartyPop.validate_step({"type": "party_pop", "lines": [{"speaker": "Rogue", "text": ""}]}).is_empty(), "blank text")
	assert_false(PartyPop.validate_step({"type": "dialogue", "lines": [_line("Rogue")]}).is_empty(), "wrong type")


func test_a_pop_scene_may_not_leave_the_live_map() -> void:
	assert_eq(PartyPop.validate_scene(_scene()), [], "a clean pop scene validates")
	for bad in ["fade_to_black", "letterbox_in", "set_background", "camera_focus", "chapter_title", "battle", "show_prop"]:
		var s := _scene()
		(s["steps"] as Array).insert(0, {"type": bad})
		assert_false(PartyPop.validate_scene(s).is_empty(), "'%s' leaves the live map and must be refused" % bad)
	var with_bg := _scene()
	with_bg["background"] = "prologue_forest"
	assert_false(PartyPop.validate_scene(with_bg).is_empty(), "a pop scene names no backdrop")
	var staged := _scene()
	staged["presentation"] = "staged"
	assert_false(PartyPop.validate_scene(staged).is_empty(), "presentation must be 'pop'")


func test_helpers_resolve_speakers_and_the_formation() -> void:
	var step: Dictionary = _scene()["steps"][0]
	assert_eq(PartyPop.speaker_jobs(step), ["rogue", "fighter"], "primary first, no repeats")
	assert_eq(PartyPop.puppet_jobs(step, []), PartyPop.PARTY_JOBS, "no live party and no list -> all five")
	assert_eq(PartyPop.puppet_jobs(step, ["fighter", "rogue"]), ["fighter", "rogue"], "the live party")
	assert_eq(PartyPop.puppet_jobs({"party": ["mage", "rogue"]}, ["fighter"]), ["mage", "rogue"], "an explicit list wins")
	assert_eq(PartyPop.stepping_out(step, ["rogue", "mage"]), ["rogue"], "a speaker who is not on stage cannot step out")
	var row := PartyPop.formation_offsets(5, 20.0)
	assert_eq(row.size(), 5)
	assert_eq(row[2], Vector2.ZERO, "the middle puppet stands on the player")
	assert_eq(row[0], -row[4], "the row is centred")


## ───────────────────────── the restaged scenes ─────────────────────────

func test_the_first_chest_pops_in_place_with_no_backdrop() -> void:
	var data := _json(CHEST)
	assert_eq(PartyPop.validate_scene(data), [], "the first chest is a valid pop scene")
	assert_eq(str(data.get("presentation", "")), "pop")
	assert_false(data.has("background"), "no backdrop — it plays on the dungeon floor, not over a forest")
	for step in data["steps"]:
		assert_false(["letterbox_in", "letterbox_out", "fade_to_black", "set_background", "camera_focus"].has(str(step["type"])), "no cut: %s" % step["type"])
	var texts: Array = []
	for line in data["steps"][0]["lines"]:
		texts.append(line["text"])
	assert_eq(texts, ["The first chest. And it is already better than the shop.", "The shop charged more for less.", "That is not a surprise. That is a policy."], "the ruled text is untouched")
	assert_eq(PartyPop.primary_speaker(data["steps"][0]), "rogue", "the rogue steps out first")


func test_the_stair_puzzle_pops_in_place_with_no_backdrop() -> void:
	var data := _json(STAIR)
	assert_eq(PartyPop.validate_scene(data), [], "the stair puzzle is a valid pop scene")
	assert_false(data.has("background"), "the wrong forest backdrop is gone")
	var texts: Array = []
	for line in data["steps"][0]["lines"]:
		texts.append(line["text"])
	assert_eq(texts, ["We went down a floor to get past a staircase.", "It was standing in the hallway.", "It was the hallway. One corridor, one stair, and somebody decided that was a puzzle.", "We solved it.", "We walked into it and came back. Do not tell the door."], "the ruled text is untouched")
	assert_true(PartyPop.scene_flags(data).has("party_chat_viewed_event_chat_cave_stair_trope"), "still marks the chat viewed")


func test_the_cave_plays_both_through_the_director_unchanged() -> void:
	var src := FileAccess.get_file_as_string("res://src/maps/dungeons/WhisperingCave.gd")
	assert_true(src.contains("director.play_cutscene(FirstDungeonLoot.CHAT_ID)"), "first chest still plays by id")
	assert_true(src.contains("director.play_cutscene(STAIR_TROPE_CHAT_ID)"), "stair puzzle still plays by id")


## ───────────────────────── staging: order, in place, restore ─────────────────────────

func test_expand_step_out_dialogue_collapse_in_that_order_and_nothing_cuts() -> void:
	var fake := _fake()
	var d := _director(fake)
	var seen := {}
	var cam := Camera2D.new()
	_stage.add_child(cam)
	cam.offset = Vector2(7, 9)
	fake.on_show = func():
		seen["player_visible"] = _player.visible
		seen["puppets"] = _puppets()
		seen["backdrop"] = d._background_texture.visible
		seen["cam"] = cam.offset
		seen["stage_same"] = MapSystem.current_map == _stage
	await _play(d, _scene())
	assert_eq(d.pop_trace, ["expand", "step_out:rogue", "step_out:fighter", "dialogue", "step_back:rogue", "step_back:fighter", "collapse", "restored"], "the pop runs in order")
	assert_false(seen["player_visible"], "the player gives the frame to its puppets while they talk")
	assert_eq(seen["puppets"], 5, "the whole party is on stage")
	assert_false(seen["backdrop"], "no backdrop is ever painted")
	assert_eq(seen["cam"], Vector2(7, 9), "the camera does not move")
	assert_true(seen["stage_same"], "the map never changes")
	assert_true(_player.visible, "the player is back")
	assert_eq(_puppets(), 0, "every puppet is gone")
	assert_eq(_player.global_position, Vector2(300, 200), "the player did not move")
	assert_eq(_shown.size(), 1, "the lines play once, in one panel")
	assert_true(bool(GameState.game_constants.get("cutscene_flag_party_pop_unit_done", false)), "the once-only flag lands (director prefix)")
	assert_false(InputLockManager.has_lock("cutscene"), "input is released")
	assert_false(d.is_active())


func test_the_listeners_look_at_whoever_opened() -> void:
	var fake := _fake()
	var d := _director(fake)
	var checked := [0]
	fake.on_show = func():
		var opener: CutsceneActor = d._get_actor("pop_rogue")
		assert_eq(opener._facing, CutsceneActor.Dir.DOWN, "the opener talks to the player")
		for job in ["cleric", "mage", "bard"]:
			var a: CutsceneActor = d._get_actor("pop_%s" % job)
			var to: Vector2 = opener.global_position - a.global_position
			var want: int = (CutsceneActor.Dir.RIGHT if to.x > 0 else CutsceneActor.Dir.LEFT) if absf(to.x) > absf(to.y) else CutsceneActor.Dir.DOWN
			assert_eq(a._facing, want, "%s looks toward the rogue" % job)
			checked[0] += 1
	await _play(d, _scene())
	assert_eq(checked[0], 3, "CONTROL: all three listeners were looked at")


func test_a_pop_leaves_the_music_alone() -> void:
	var d := _director()
	assert_false(d._should_fade_music_for(_scene()), "a pop never fades the bed")
	var keep := _scene()
	keep["keep_music"] = false
	assert_true(d._should_fade_music_for(keep) == (SoundManager != null and (SoundManager._music_playing or not d._armed_bed().is_empty())), "unless the scene explicitly opts in")


func test_skip_during_the_expand_restores_everything() -> void:
	var fake := _fake()
	var d := _director(fake)
	var scene := _scene({"expand_sec": 1.5, "collapse_sec": 1.5})
	get_tree().create_timer(0.15).timeout.connect(func(): d._trigger_skip())
	await _play(d, scene)
	assert_false(d.pop_trace.has("collapse"), "a skip does not play the collapse")
	assert_eq(d.pop_trace.back(), "restored")
	assert_true(_player.visible, "player visible again")
	assert_eq(_puppets(), 0, "no puppet left behind")
	assert_eq(_shown.size(), 0, "the lines never showed")
	assert_true(bool(GameState.game_constants.get("cutscene_flag_party_pop_unit_done", false)), "a skipped pop still commits its flag")
	assert_false(InputLockManager.has_lock("cutscene"))
	assert_false(d.is_active())


func test_skip_during_the_dialogue_restores_everything() -> void:
	var fake := _fake()
	fake.finish_on_show = false
	var d := _director(fake)
	fake.on_show = func(): d._trigger_skip()
	await _play(d, _scene())
	assert_true(d.pop_trace.has("dialogue"))
	assert_false(d.pop_trace.has("collapse"), "skipped before the collapse")
	assert_eq(d.pop_trace.back(), "restored")
	assert_true(_player.visible)
	assert_eq(_puppets(), 0)
	assert_true(bool(GameState.game_constants.get("cutscene_flag_party_pop_unit_done", false)))
	assert_false(InputLockManager.has_lock("cutscene"))


func test_skip_during_the_collapse_restores_everything() -> void:
	var fake := _fake()
	var d := _director(fake)
	var scene := _scene({"collapse_sec": 1.5})
	var watcher := func():
		while not d.pop_trace.has("collapse"):
			await get_tree().process_frame
		await get_tree().create_timer(0.1).timeout
		d._trigger_skip()
	watcher.call()
	await _play(d, scene)
	assert_eq(d.pop_trace.back(), "restored")
	assert_true(_player.visible)
	assert_eq(_puppets(), 0)
	assert_false(InputLockManager.has_lock("cutscene"))


func test_a_pop_skip_does_not_dip_to_black() -> void:
	var fake := _fake()
	fake.finish_on_show = false
	var d := _director(fake)
	fake.on_show = func(): d._trigger_skip()
	await _play(d, _scene())
	assert_false(d._effects_rect.visible, "there was no cut, so nothing to hide behind black")


func test_a_speaker_who_is_not_in_the_party_falls_back_to_the_plain_panel() -> void:
	var fake := _fake()
	var d := _director(fake)
	await _play(d, _scene({"party": ["fighter", "cleric"], "fallback": "box"}))
	assert_eq(d.pop_trace, ["box"], "no stage, the lines still reach the player")
	assert_eq(_shown.size(), 1)
	assert_true(_player.visible, "nobody was hidden")
	assert_eq(_puppets(), 0)


func test_fallback_skip_drops_the_lines_when_the_speaker_is_absent() -> void:
	var fake := _fake()
	var d := _director(fake)
	await _play(d, _scene({"party": ["fighter", "cleric"], "fallback": "skip"}))
	assert_eq(d.pop_trace, ["fallback_skip"])
	assert_eq(_shown.size(), 0)
	assert_true(bool(GameState.game_constants.get("cutscene_flag_party_pop_unit_done", false)), "the flag still lands so the moment is not owed forever")


func test_with_no_player_or_stage_it_never_hangs() -> void:
	if MapSystem:
		MapSystem.current_map = null
	_player.remove_from_group("player")
	var fake := _fake()
	var d := _director(fake)
	await _play(d, _scene())
	assert_eq(_shown.size(), 1, "lines still play")
	assert_false(d.is_active(), "and the scene ends")


func test_a_player_who_starts_hidden_stays_hidden() -> void:
	_player.visible = false
	var fake := _fake()
	var d := _director(fake)
	await _play(d, _scene())
	assert_false(_player.visible, "the pop restores what it found, not what it assumes")
	assert_eq(_puppets(), 0)


func test_a_benched_opener_is_replaced_by_the_speaker_fallback() -> void:
	var step := {"type": "party_pop", "speaker": "rogue", "speaker_fallback": "cleric", "lines": [_line("Rogue", "a"), _line("Fighter", "b")]}
	var plan := PartyPop.resolve(step, ["fighter", "cleric"])
	assert_eq(plan["mode"], "pop")
	assert_eq(plan["lines"][0]["speaker"], "Cleric", "the fallback says the opener's line")
	assert_eq(plan["lines"][0]["portrait"], "cleric")
	assert_eq(plan["lines"][0]["text"], "a", "the text never changes")
	assert_eq(plan["lines"][1]["speaker"], "Fighter")
	assert_eq(plan["speakers"], ["cleric", "fighter"])
	assert_eq(PartyPop.resolve(step, ["fighter"])["mode"], "skip", "no opener and no fallback on stage: the pop is dropped (default)")
	assert_eq(PartyPop.resolve(step, ["rogue", "fighter"])["lines"][0]["speaker"], "Rogue", "an opener on stage is untouched")


func test_a_reply_marked_skip_if_absent_is_dropped_when_that_member_is_benched() -> void:
	var reply := _line("Fighter", "b")
	reply["skip_if_absent"] = true
	var step := {"type": "party_pop", "speaker": "rogue", "lines": [_line("Rogue", "a"), reply]}
	assert_eq(PartyPop.resolve(step, ["rogue", "mage"])["lines"].size(), 1, "benched Fighter's reply is dropped")
	assert_eq(PartyPop.resolve(step, ["rogue", "mage"])["speakers"], ["rogue"])
	assert_eq(PartyPop.resolve(step, ["rogue", "fighter"])["lines"].size(), 2, "present: kept")
	var plain := {"type": "party_pop", "speaker": "rogue", "lines": [_line("Rogue", "a"), _line("Fighter", "b")]}
	assert_eq(PartyPop.resolve(plain, ["rogue"])["lines"].size(), 2, "without the mark the line stays")


func test_the_default_fallback_is_to_skip() -> void:
	assert_eq(PartyPop.fallback_of({}), "skip")
	assert_eq(PartyPop.fallback_of({"fallback": "box"}), "box")
	assert_eq(PartyPop.resolve({"type": "party_pop", "speaker": "rogue", "lines": [_line("Rogue")]}, ["mage"])["mode"], "skip")
	assert_eq(PartyPop.resolve({"type": "party_pop", "speaker": "rogue", "fallback": "box", "lines": [_line("Rogue")]}, ["mage"])["mode"], "box")


func test_the_interact_trigger_matches_its_target() -> void:
	var row := _row({"type": "interact", "map": "harmonia_village", "target": "willow_shop"})
	assert_true(PartyPop.row_matches(row, "interact", {"map": "harmonia_village", "target": "willow_shop"}, {}))
	assert_false(PartyPop.row_matches(row, "interact", {"map": "harmonia_village", "target": "other"}, {}))
	assert_false(PartyPop.row_matches(row, "interact", {"map": "overworld", "target": "willow_shop"}, {}), "wrong map")
	assert_false(PartyPop.validate_row(_row({"type": "interact", "map": "m"})).is_empty(), "interact needs a target")


## ───────────────────────── trigger registry ─────────────────────────

func _row(trigger: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var r := {"id": "unit", "cutscene": "event_chat_first_dungeon_loot", "trigger": trigger}
	r.merge(extra, true)
	return r


func test_each_trigger_type_matches_only_its_event() -> void:
	var c := {}
	assert_true(PartyPop.row_matches(_row({"type": "map_enter", "map": "whispering_cave"}), "map_enter", {"map": "whispering_cave"}, c))
	assert_false(PartyPop.row_matches(_row({"type": "map_enter", "map": "whispering_cave"}), "map_enter", {"map": "overworld"}, c))
	assert_true(PartyPop.row_matches(_row({"type": "chest_open", "chest": "cave_f2"}), "chest_open", {"chest": "cave_f2"}, c))
	assert_false(PartyPop.row_matches(_row({"type": "chest_open", "chest": "cave_f2"}), "chest_open", {"chest": "cave_f1"}, c))
	var region := _row({"type": "region", "map": "m", "rect": [100, 100, 64, 64]})
	assert_true(PartyPop.row_matches(region, "region", {"map": "m", "pos": Vector2(120, 120)}, c))
	assert_false(PartyPop.row_matches(region, "region", {"map": "m", "pos": Vector2(10, 10)}, c))
	var tile := _row({"type": "tile", "map": "m", "cell": [3, 4]})
	assert_true(PartyPop.row_matches(tile, "tile", {"map": "m", "pos": Vector2(3 * 32 + 5, 4 * 32 + 5)}, c))
	assert_false(PartyPop.row_matches(tile, "tile", {"map": "m", "pos": Vector2(0, 0)}, c))
	var post := _row({"type": "post_battle", "enemy": "cave_rat_king"})
	assert_true(PartyPop.row_matches(post, "post_battle", {"enemies": ["cave_rat_king", "x"]}, c))
	assert_false(PartyPop.row_matches(post, "post_battle", {"enemies": ["goblin"]}, c))
	assert_true(PartyPop.row_matches(_row({"type": "post_battle"}), "post_battle", {"enemies": ["goblin"]}, c), "no enemy named = any victory")


func test_once_and_requirements_gate_a_row() -> void:
	var row := _row({"type": "map_enter", "map": "m"}, {"requires_flags": ["cutscene_flag_needed"]})
	assert_false(PartyPop.row_matches(row, "map_enter", {"map": "m"}, {}), "unmet requirement")
	assert_true(PartyPop.row_matches(row, "map_enter", {"map": "m"}, {"cutscene_flag_needed": true}))
	assert_false(PartyPop.row_matches(row, "map_enter", {"map": "m"}, {"cutscene_flag_needed": true, "cutscene_flag_unit": true}), "done flag (cutscene_flag_ + once_flag) silences it")
	assert_true(PartyPop.row_matches(_row({"type": "map_enter", "map": "m"}, {"once": false}), "map_enter", {"map": "m"}, {"cutscene_flag_unit": true}), "once:false repeats")


func test_registry_rows_validate() -> void:
	for r in PartyPop.load_registry():
		assert_eq(PartyPop.validate_row(r), [], "registry row %s" % str(r.get("id", "?")))
	assert_false(PartyPop.validate_row(_row({"type": "teleport"})).is_empty(), "unknown trigger type")
	assert_false(PartyPop.validate_row(_row({"type": "region", "map": "m"})).is_empty(), "region needs a rect")
	assert_false(PartyPop.validate_row({"id": "x", "cutscene": "no_such_scene", "trigger": {"type": "map_enter", "map": "m"}}).is_empty(), "scene must exist")
	assert_false(PartyPop.validate_row(_row({"type": "map_enter", "map": "m"}, {"once_flag": "not_set_by_the_scene"})).is_empty(), "a once-only row's scene must set its flag")
	assert_eq(PartyPop.validate_row(_row({"type": "map_enter", "map": "m"}, {"once_flag": "party_chat_viewed_event_chat_first_dungeon_loot"})), [], "a good row")


class FakeDirector extends Node:
	var played: Array = []
	var active: bool = false
	func is_active() -> bool:
		return active
	func can_play(_id: String) -> bool:
		return true
	func play_cutscene(id: String) -> void:
		played.append(id)


func test_notify_plays_a_matching_pop_once_and_not_while_busy() -> void:
	var fd := FakeDirector.new()
	add_child_autofree(fd)
	PartyPop.director_override = fd
	PartyPop.rows_override = [_row({"type": "chest_open", "chest": "c1"}, {"once_flag": "party_chat_viewed_event_chat_first_dungeon_loot"})]
	GameState.game_constants.erase("cutscene_flag_party_chat_viewed_event_chat_first_dungeon_loot")
	fd.active = true
	assert_eq(PartyPop.notify("chest_open", {"chest": "c1"}), "", "refused while another scene plays")
	fd.active = false
	assert_eq(PartyPop.notify("chest_open", {"chest": "c1"}), "event_chat_first_dungeon_loot", "plays when free (the busy refusal was not lost)")
	assert_eq(fd.played, ["event_chat_first_dungeon_loot"])
	assert_eq(PartyPop.notify("chest_open", {"chest": "other"}), "", "other chest, nothing")


func test_the_hooks_are_wired() -> void:
	var gl := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	assert_true(gl.contains("PartyPop.on_map_ready(_current_map_id, exploration_scene)"), "map_enter / post_battle / region / tile")
	assert_true(gl.contains("PartyPop.note_battle_won(_last_battle_enemies)"), "post_battle")
	assert_true(FileAccess.get_file_as_string("res://src/exploration/TreasureChest.gd").contains("PartyPop.notify(\"chest_open\""), "chest_open")


## ───────────────────────── the village is unchanged ─────────────────────────

func test_the_villages_staged_scenes_are_still_staged_puppet_scenes() -> void:
	var d := _director()
	for path in VILLAGE:
		var data := _json(path)
		assert_eq(str(data.get("presentation", "")), "staged", "%s keeps presentation:staged" % path)
		assert_true(d._scene_spawns_party_puppet(data), "%s still spawns the party as puppets" % path)
		assert_false(PartyPop.validate_scene(data).is_empty(), "%s is not a pop scene" % path)


func test_a_staged_scene_still_hides_the_world_and_a_pop_does_not() -> void:
	var npc := OverworldNPC.new()
	_stage.add_child(npc)
	var d := _director()
	d._begin_staging(true)
	assert_false(_player.visible, "staged: the player is hidden")
	assert_false(npc.visible, "staged: live NPCs are hidden")
	d._end_staging()
	assert_true(_player.visible and npc.visible, "staged teardown restores them")
	d._begin_pop_staging()
	assert_true(_player.visible and npc.visible, "a pop hides nothing on entry")
	assert_false(d._pop, "_pop is only set by a pop scene")
	d._end_staging()


func test_a_staged_scene_does_not_become_a_pop_and_keeps_its_music_fade() -> void:
	var d := _director()
	var staged := {"presentation": "staged", "steps": []}
	assert_eq(d._should_fade_music_for(staged), d._should_fade_music_for({"steps": []}), "staged music behaviour is the overlay default, not the pop's")


## The watcher reads the registry twice a frame on a map with a region or tile pop; each read used to open and parse the file.
func test_the_registry_is_parsed_once() -> void:
	PartyPop.rows_override = null
	PartyPop._rows = null
	var first: Array = PartyPop.load_registry()
	assert_true(is_same(first, PartyPop.load_registry()), "the second ask must hand back the first read, not parse the file again")
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PartyPop.REGISTRY_PATH))
	assert_eq(first, parsed["pops"], "CONTROL: and it is what the file says")
	var planted: Array = [_row({"type": "chest_open", "chest": "c1"}, {})]
	PartyPop.rows_override = planted
	assert_true(is_same(planted, PartyPop.load_registry()), "a test's own rows still win over the kept ones")
