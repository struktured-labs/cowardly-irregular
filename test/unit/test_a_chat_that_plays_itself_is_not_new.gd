extends GutTest

## cowir-cutscenes 2026-12-01 (sprites 29939): the two cave chats auto-play through the director, and only PartyChatMenu marked a chat viewed.
## So a chat the player had just watched stayed NEW in the Party Chat list, and the loot one also raised "new chat unlocked".

const PARTY_CHAT := "res://src/cutscene/PartyChatSystem.gd"
const LOOT := "res://src/exploration/FirstDungeonLoot.gd"
const CAVE := "res://src/maps/dungeons/WhisperingCave.gd"

var _unlocked: Array = []


func _system() -> Object:
	var holder_script := GDScript.new()
	holder_script.source_code = "extends Node\nvar game_constants: Dictionary = {}\n"
	holder_script.reload()
	var holder: Node = holder_script.new()
	add_child_autofree(holder)
	var sys: Object = load(PARTY_CHAT).new()
	autofree(sys)
	sys.game_state_override = holder
	_unlocked = []
	sys.event_chat_unlocked.connect(func(id: String, _title: String): _unlocked.append(id))
	return sys


func test_the_loot_chat_is_seen_once_it_has_played_itself() -> void:
	var Loot = load(LOOT)
	var plain := _system()
	plain.fire_event_flag(Loot.EVENT_FLAG)
	assert_true(plain.is_available(Loot.CHAT_ID), "CONTROL: the flag alone leaves the chat NEW in the list")
	assert_eq(_unlocked, [Loot.CHAT_ID], "CONTROL: and the flag alone raises the unlock toast")
	var sys := _system()
	assert_true(Loot.try_fire_complaint(sys), "CONTROL: the first chest fires the beat")
	assert_true(bool(sys.game_state_override.game_constants.get(Loot.EVENT_FLAG, false)), "the flag is still set on the save")
	assert_false(sys.is_available(Loot.CHAT_ID), "a chat that just played itself is not NEW in the Party Chat list")
	assert_eq(_unlocked, [], "and it raises no 'new chat unlocked' toast")


func test_the_stair_chat_marks_itself_seen_before_it_unlocks() -> void:
	## A text pin, said plainly: driving the cave needs a live floor. It holds the ORDER inside the one function that plays the chat.
	var src := FileAccess.get_file_as_string(CAVE)
	var start := src.find("func _maybe_play_stair_trope_chat")
	assert_gt(start, 0, "CONTROL: the function that plays the stair chat exists")
	var body := src.substr(start, src.find("\nfunc ", start + 1) - start)
	var seen := body.find("PartyChatSystem.mark_viewed(STAIR_TROPE_CHAT_ID)")
	var fired := body.find("PartyChatSystem.fire_event_flag(\"event_flag_cave_stair_trope\")")
	var played := body.find("_play_stair_trope_chat()")
	assert_gt(played, 0, "CONTROL: the body plays the chat")
	assert_gt(seen, 0, "the stair chat marks itself viewed")
	assert_gt(fired, seen, "and unlocks AFTER that, so the unlock raises no toast for a chat already playing")
	var sys := _system()
	sys.mark_viewed("event_chat_cave_stair_trope")
	sys.fire_event_flag("event_flag_cave_stair_trope")
	assert_false(sys.is_available("event_chat_cave_stair_trope"), "in that order the chat is not NEW")
	assert_eq(_unlocked, [], "and no toast is raised")
