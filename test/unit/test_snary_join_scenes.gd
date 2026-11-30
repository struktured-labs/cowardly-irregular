extends GutTest

## Snary's W1 scenes as authored data: the join in a dragon cave after the Rat King, once, and the two party chats that follow it.
## Gate logic itself is covered in test_companion_join_gate.gd; this file pins the scene files to that gate and to the naming rule.

const GameLoopScript := preload("res://src/GameLoop.gd")
const GameStateScript := preload("res://src/meta/GameState.gd")
const PartyChatScript := preload("res://src/cutscene/PartyChatSystem.gd")

const JOIN := "world1_companion_join"
const STITCHES := "world1_chat_companion_stitches"
const LOYAL := "world1_chat_companion_loyal"
const SCENES := [JOIN, STITCHES, LOYAL]
const RAT_KING_SCENE_FLAG := "cutscene_flag_world1_rat_king_defeat_complete"
## Everything the W1 chain reads before the join, so an earlier gate does not answer instead of it.
const SPINE := [
	"cutscene_flag_prologue_complete", "cutscene_flag_chapter1_complete", "cutscene_flag_chapter2_complete",
	"cutscene_flag_chapter3_complete", "cutscene_flag_chapter4_complete", "cutscene_flag_world1_bram_shield_complete",
	"talked_to_theron", "talked_to_bram_smith", "cutscene_flag_spotlight_unlocked_cleric",
	"cutscene_flag_spotlight_unlocked_fighter", "cutscene_flag_spotlight_unlocked_mage",
	"cutscene_flag_spotlight_unlocked_rogue", "cutscene_flag_spotlight_unlocked_bard",
	"cutscene_flag_rat_king_defeated", RAT_KING_SCENE_FLAG,
	"cutscene_flag_world1_mordaine_secondary_unlock_complete", "cutscene_flag_world1_harmonia_after_cave_complete",
	"cutscene_flag_world1_mordaine_watch_road_complete", "cutscene_flag_world1_mordaine_watch_castle_complete",
	"cutscene_flag_world1_mordaine_speaks_complete", "cutscene_flag_world1_mordaine_procedure_complete",
]
## The name echoes the genre's fairy guide by sound only: no line may name the game it echoes.
const FOREIGN_NAMES := ["navi", "zelda", "hyrule", "hey, listen", "hey! listen"]

var _state = null


func before_each() -> void:
	_state = load("res://test/unit/helpers/companion_state.gd").new()
	_state.snapshot()
	GameState.story_flags = {}
	GameState.companion = CompanionData.default_state()
	GameState.current_world = 1
	GameState.worlds_unlocked = 1


func after_each() -> void:
	_state.restore()


func _scene(id: String) -> Dictionary:
	var path := "res://data/cutscenes/%s.json" % id
	assert_true(FileAccess.file_exists(path), "%s exists" % path)
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert_true(parsed is Dictionary, "%s parses to an object" % path)
	return parsed if parsed is Dictionary else {}


## Every {speaker, text} pair in a scene; narration comes back with speaker "".
func _lines(scene: Dictionary) -> Array:
	var out: Array = []
	for step in scene.get("steps", []):
		match str(step.get("type", "")):
			"dialogue":
				for line in step.get("lines", []):
					out.append({"speaker": str(line.get("speaker", "")), "text": str(line.get("text", ""))})
			"narration":
				if step.has("text"):
					out.append({"speaker": "", "text": str(step["text"])})
				for t in step.get("lines", []):
					out.append({"speaker": "", "text": str(t)})
	return out


func _set_flags(scene: Dictionary) -> Array:
	var out: Array = []
	for step in scene.get("steps", []):
		if str(step.get("type", "")) == "set_flag":
			out.append(str(step.get("flag", "")))
	return out


## What a played set_flag step writes (CutsceneDirector._step_set_flag prefixes cutscene_flag_).
func _play_set_flags(scene: Dictionary, constants: Dictionary) -> void:
	for f in _set_flags(scene):
		constants["cutscene_flag_" + f] = true


func _loop(map_id: String, extra: Dictionary = {}) -> Node:
	var gl = GameLoopScript.new()
	add_child_autofree(gl)
	GameState.game_constants = {}
	for f in SPINE:
		GameState.game_constants[f] = true
	for k in extra:
		GameState.game_constants[k] = extra[k]
	gl._current_map_id = map_id
	gl._companion_join_scene_ready = -1  # read the shipped file, not a stub
	return gl


func _chats() -> Array:
	var gs: Node = GameStateScript.new()
	add_child_autofree(gs)
	gs.reset_game_state()
	var pc: Node = PartyChatScript.new()
	pc.game_state_override = gs
	add_child_autofree(pc)
	return [gs, pc]


func test_each_scene_parses_with_its_own_id_and_steps() -> void:
	for id in SCENES:
		var s := _scene(id)
		assert_eq(str(s.get("id", "")), id, "%s: id matches the file name" % id)
		assert_eq(int(s.get("world", 0)), 1, "%s is a World 1 scene" % id)
		assert_gt((s.get("steps", []) as Array).size(), 0, "%s has steps" % id)
		assert_gt(_lines(s).size(), 0, "%s has spoken lines" % id)


func test_the_shipped_join_file_is_authored_not_a_stub() -> void:
	assert_true(GameLoopScript.companion_join_scene_is_authored(CompanionData.JOIN_CUTSCENE_PATH), "the gate will play the shipped join")
	assert_eq(CompanionData.JOIN_CUTSCENE_ID, JOIN)


func test_the_join_does_not_play_before_the_rat_king() -> void:
	var gl := _loop("fire_dragon_cave", {RAT_KING_SCENE_FLAG: false})
	assert_ne(gl._get_pending_story_cutscene(), JOIN, "no join while the Rat King's defeat scene has not played")


func test_the_join_plays_in_a_dragon_cave_after_the_rat_king() -> void:
	var gl := _loop("fire_dragon_cave")
	assert_eq(gl._get_pending_story_cutscene(), JOIN, "the first dragon cave after the Rat King opens the join")


func test_the_join_plays_once_its_own_flag_step_closes_the_gate() -> void:
	var gl := _loop("fire_dragon_cave")
	assert_eq(gl._get_pending_story_cutscene(), JOIN, "control: open before it plays")
	_play_set_flags(_scene(JOIN), GameState.game_constants)
	assert_ne(gl._get_pending_story_cutscene(), JOIN, "the scene's own set_flag step closes the gate, even before completion runs")


func test_the_join_flag_step_writes_the_completion_flag_the_gate_reads() -> void:
	var flags := _set_flags(_scene(JOIN))
	assert_has(flags, CompanionData.FLAG_JOIN_COMPLETE.trim_prefix("cutscene_flag_"), "set_flag names the bare flag; the director adds cutscene_flag_")
	assert_eq(GameLoopScript._CUTSCENE_COMPLETION_FLAGS.get(JOIN, ""), CompanionData.FLAG_JOIN_COMPLETE, "completion map agrees with CompanionData")


func test_no_snary_scene_double_prefixes_a_flag() -> void:
	for id in SCENES:
		for f in _set_flags(_scene(id)):
			assert_false(str(f).begins_with("cutscene_flag_"), "%s: set_flag '%s' would be written as cutscene_flag_cutscene_flag_..." % [id, f])


func test_completing_the_join_puts_him_with_the_party() -> void:
	var gl := _loop("fire_dragon_cave")
	gl._mark_story_cutscene_complete(JOIN)
	assert_true(GameState.companion_joined(), "companion_with_party is set")
	assert_eq(str(GameState.companion["state"]), "with_party")
	assert_ne(gl._get_pending_story_cutscene(), JOIN, "and the join never replays")


func test_both_chats_wait_for_the_join() -> void:
	var pair := _chats()
	var gs: Node = pair[0]
	var pc: Node = pair[1]
	assert_false(pc.is_available(STITCHES), "no stitches chat before he joins")
	assert_false(pc.is_available(LOYAL), "no loyalty chat before he joins")
	gs.game_constants[CompanionData.FLAG_JOIN_COMPLETE] = true
	assert_true(pc.is_available(STITCHES), "the stitches chat opens on the join")
	assert_false(pc.is_available(LOYAL), "the loyalty chat still waits for the stitches chat")


func test_the_loyalty_chat_follows_the_stitches_chat_as_played() -> void:
	var pair := _chats()
	var gs: Node = pair[0]
	var pc: Node = pair[1]
	gs.game_constants[CompanionData.FLAG_JOIN_COMPLETE] = true
	_play_set_flags(_scene(STITCHES), gs.game_constants)
	pc.mark_viewed(STITCHES)
	assert_false(pc.is_available(STITCHES), "the stitches chat is spent")
	assert_true(pc.is_available(LOYAL), "the stitches chat's own flag step opens the loyalty chat")
	_play_set_flags(_scene(LOYAL), gs.game_constants)
	pc.mark_viewed(LOYAL)
	assert_false(pc.is_available(LOYAL), "and it plays once")


func test_the_chats_close_once_mordaine_falls() -> void:
	var pair := _chats()
	var gs: Node = pair[0]
	var pc: Node = pair[1]
	gs.game_constants[CompanionData.FLAG_JOIN_COMPLETE] = true
	gs.set_story_flag("world1_mordaine_defeated", true)
	assert_false(pc.is_available(STITCHES), "W1 chats are not offered past W1's boss")


func test_his_speaker_tag_is_snary_and_his_own_mouth_says_prince_snary() -> void:
	for id in SCENES:
		var his_lines := 0
		for line in _lines(_scene(id)):
			var speaker: String = line["speaker"]
			var text: String = line["text"]
			assert_ne(speaker, CompanionData.SELF_NAME, "%s: the speaker tag is %s, never %s" % [id, CompanionData.DISPLAY_NAME, CompanionData.SELF_NAME])
			if speaker == CompanionData.DISPLAY_NAME:
				his_lines += 1
				var bare := text.replace(CompanionData.SELF_NAME, "")
				assert_false(bare.contains(CompanionData.DISPLAY_NAME), "%s: he never calls himself plain Snary: '%s'" % [id, text])
			else:
				assert_false(text.contains(CompanionData.SELF_NAME), "%s: only he says Prince Snary (%s: '%s')" % [id, speaker if speaker != "" else "narration", text])
		assert_gt(his_lines, 0, "%s: he speaks" % id)


func test_the_join_has_him_introduce_himself_as_prince_snary() -> void:
	var first := ""
	for line in _lines(_scene(JOIN)):
		if line["speaker"] == CompanionData.DISPLAY_NAME:
			first = line["text"]
			break
	assert_true(first.contains(CompanionData.SELF_NAME), "his first line names him: '%s'" % first)


func test_the_party_says_the_betrayal_to_his_face_in_each_scene() -> void:
	for id in SCENES:
		var said := false
		for line in _lines(_scene(id)):
			var t: String = str(line["text"]).to_lower()
			if line["speaker"] not in ["", CompanionData.DISPLAY_NAME] and (t.contains("betray") or t.contains("turn on us") or t.contains("stab us")):
				said = true
		assert_true(said, "%s: someone in the party brings up the betrayal" % id)


func test_no_line_names_the_game_his_name_echoes() -> void:
	for id in SCENES:
		for line in _lines(_scene(id)):
			var t: String = str(line["text"]).to_lower()
			for n in FOREIGN_NAMES:
				assert_false(t.contains(n), "%s: '%s' names another game" % [id, line["text"]])
