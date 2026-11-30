extends GutTest

## Party-chat viewed flags use the canonical key cutscene_flag_party_chat_viewed_<id>.
## Chat JSON set_flag stays bare (the director prefixes it). mark_viewed writes
## the same canonical key. Old saves that only have the bare key still count
## as viewed, and still unlock a chat chained on that viewed flag.

const PartyChatScript := preload("res://src/cutscene/PartyChatSystem.gd")
const CHAT_ID := "event_chat_level_10"
const STITCHES := "world1_chat_companion_stitches"
const LOYAL := "world1_chat_companion_loyal"
const JOIN_FLAG := "cutscene_flag_world1_companion_join_complete"

var _saved_constants: Dictionary = {}
var _sys: Node
var _holder: Node


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true)
	var holder_script := GDScript.new()
	holder_script.source_code = "extends Node\nvar game_constants: Dictionary = {}\n"
	holder_script.reload()
	_holder = holder_script.new()
	add_child_autofree(_holder)
	_sys = PartyChatScript.new()
	_sys.game_state_override = _holder
	add_child_autofree(_sys)


func after_each() -> void:
	GameState.game_constants = _saved_constants


func test_every_registry_viewed_unlock_uses_the_prefixed_form() -> void:
	var bad: Array = []
	for id in _sys.REGISTRY.keys():
		var entry: Dictionary = _sys.REGISTRY[id]
		for flag in entry.get("unlock", []):
			var f := str(flag)
			if "party_chat_viewed_" not in f:
				continue
			if not f.begins_with(PartyChatScript.VIEWED_FLAG_PREFIX):
				bad.append("%s unlock=%s" % [id, f])
				continue
			var viewed_id := f.substr(PartyChatScript.VIEWED_FLAG_PREFIX.length())
			if not _sys.REGISTRY.has(viewed_id):
				bad.append("%s unlock=%s (no registry entry '%s')" % [id, f, viewed_id])
	assert_eq(bad.size(), 0,
		"registry unlock conditions that name a viewed chat must use cutscene_flag_party_chat_viewed_<id>: %s" % str(bad))


func test_mark_viewed_writes_the_canonical_key() -> void:
	_sys.fire_event_flag("event_flag_level_10_reached")
	_sys.mark_viewed(CHAT_ID)
	var flags: Dictionary = _holder.game_constants
	assert_true(bool(flags.get(PartyChatScript.viewed_flag(CHAT_ID), false)),
		"mark_viewed must write cutscene_flag_party_chat_viewed_<id>")
	assert_true(_sys.is_viewed(CHAT_ID), "is_viewed must see the canonical key")
	assert_false(_sys.is_available(CHAT_ID), "a viewed chat must leave the menu")


func test_playing_a_chat_sets_the_canonical_key() -> void:
	# The play path: the director runs the chat's set_flag step, then the
	# menu calls mark_viewed on cutscene_finished. Use a one-step scene so
	# we don't have to drive dialogue.
	var director := CutsceneDirector.new()
	add_child_autofree(director)
	var bare := PartyChatScript.viewed_flag_bare(CHAT_ID)
	GameState.game_constants.erase(PartyChatScript.viewed_flag(CHAT_ID))
	GameState.game_constants.erase(bare)
	var data := {
		"id": CHAT_ID,
		"world": 1,
		"steps": [{"type": "set_flag", "flag": bare, "value": true}],
	}
	director.play_cutscene_from_data(CHAT_ID, data)
	await director.cutscene_finished
	var frames := 0
	while director.is_active() and frames < 60:
		await get_tree().process_frame
		frames += 1
	_sys.mark_viewed(CHAT_ID)
	assert_true(bool(GameState.game_constants.get(PartyChatScript.viewed_flag(CHAT_ID), false)),
		"playing a chat must leave the canonical viewed key set (director prefixes the set_flag)")
	assert_true(bool(_holder.game_constants.get(PartyChatScript.viewed_flag(CHAT_ID), false)),
		"the menu's mark_viewed on finish must also write the canonical key")


func test_skipping_a_chat_sets_the_canonical_key() -> void:
	# The skip path: remaining set_flag steps still fire, then the menu marks viewed.
	var director := CutsceneDirector.new()
	add_child_autofree(director)
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % CHAT_ID))
	assert_true(parsed is Dictionary, "event_chat_level_10 must parse")
	GameState.game_constants.erase(PartyChatScript.viewed_flag(CHAT_ID))
	GameState.game_constants.erase(PartyChatScript.viewed_flag_bare(CHAT_ID))
	director._skipping = true
	director._apply_remaining_set_flag_steps(parsed.get("steps", []), 0)
	assert_true(bool(GameState.game_constants.get(PartyChatScript.viewed_flag(CHAT_ID), false)),
		"skipping a chat must still apply its set_flag as the canonical prefixed key")
	_sys.mark_viewed(CHAT_ID)
	assert_true(bool(_holder.game_constants.get(PartyChatScript.viewed_flag(CHAT_ID), false)),
		"mark_viewed after a skip must write the canonical key too")


func test_an_old_save_with_only_the_bare_key_still_counts_as_viewed() -> void:
	_sys.fire_event_flag("event_flag_level_10_reached")
	assert_true(_sys.is_available(CHAT_ID), "precondition: the chat is offered")
	_holder.game_constants[PartyChatScript.viewed_flag_bare(CHAT_ID)] = true
	assert_false(_holder.game_constants.get(PartyChatScript.viewed_flag(CHAT_ID), false),
		"control: the canonical key is absent on this old save")
	assert_true(_sys.is_viewed(CHAT_ID), "the bare key from an old save must still count as viewed")
	assert_false(_sys.is_available(CHAT_ID), "a chat viewed on an old save must stay off the menu")


func test_an_old_save_bare_key_still_unlocks_a_chained_chat() -> void:
	# The loyal Snary chat unlocks on the prefixed stitches viewed flag.
	# An old save that only has the bare stitches key must still open it.
	_holder.game_constants[JOIN_FLAG] = true
	_holder.game_constants[PartyChatScript.viewed_flag_bare(STITCHES)] = true
	assert_true(_sys.is_viewed(STITCHES), "stitches counts as viewed from the bare key")
	assert_true(_sys.is_available(LOYAL),
		"the loyalty chat must unlock when the previous chat was viewed on an old save")
