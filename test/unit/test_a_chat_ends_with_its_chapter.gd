extends GutTest

## Party Chat kept offering "Find the Director" after the Director fell, and "Tempo's Chase" after the Tempo did. The boss-name
## guard in test_a_party_chat_stops_once_its_boss_is_beaten reads W1 names only, and that note is signed just "T.".

const PARTY_CHAT := preload("res://src/cutscene/PartyChatSystem.gd")
const GAME_STATE := preload("res://src/meta/GameState.gd")

## chat -> each flag that ends it. Chats left open on purpose (jokes, prices, moods) are not here.
const ENDS := {
	"world1_chapter5_forest": ["w1_tempo_defeated"],
	"world1_chapter9": ["world1_mordaine_defeated"],
	"world1_guidance_cave": ["rat_king_defeated"],
	"world1_guidance_forest": ["w1_tempo_defeated", "world1_mordaine_defeated"],
	"world1_guidance_capital": ["world1_mordaine_defeated"],
	"world2_guidance_explore": ["world2_complete"],
	"world3_guidance_mechanism": ["world3_complete"],
	"world3_chat_teatime_brasston": ["world3_complete"],
	"world3_chat_sprocket_drift": ["world3_complete"],
	"world4_guidance_director": ["world4_complete"],
	"world5_guidance_core": ["world5_complete"],
	"world6_guidance_question": ["world6_calibrant_defeated"],
}


## A real GameState (not in the tree), with this chat's own unlock flags set.
func _system_for(id: String) -> Array:
	var gs = GAME_STATE.new()
	autofree(gs)
	for flag in PARTY_CHAT.REGISTRY[id]["unlock"]:
		gs.game_constants[str(flag)] = true
	var pcs = PARTY_CHAT.new()
	autofree(pcs)
	pcs.game_state_override = gs
	return [pcs, gs]


func test_each_chat_is_offered_until_its_moment_passes() -> void:
	for id in ENDS:
		assert_true(PARTY_CHAT.REGISTRY.has(id), "%s is a registered chat" % id)
		for flag in ENDS[id]:
			var s: Array = _system_for(id)
			assert_true(s[0].is_available(id), "CONTROL: %s is offered while its chapter is open" % id)
			s[1].game_constants["cutscene_flag_" + str(flag)] = true
			assert_false(s[0].is_available(id), "%s must close once %s is set" % [id, flag])


## A new "where next" tip must say when it stops being true.
func test_every_guidance_tip_has_an_end() -> void:
	var open: Array = []
	var seen := 0
	for id in PARTY_CHAT.REGISTRY:
		if not str(id).contains("_guidance_"):
			continue
		seen += 1
		if PARTY_CHAT.REGISTRY[id].get("lock", []).is_empty():
			open.append(id)
	assert_gt(seen, 5, "CONTROL: the guidance tips are found, saw %d" % seen)
	assert_eq(open, [], "a tip that sends the party somewhere must close once they have been: %s" % [open])


func test_a_chat_with_no_deadline_stays() -> void:
	var s: Array = _system_for("world4_chat_manifest_denial")
	s[1].game_constants["cutscene_flag_world4_complete"] = true
	assert_true(s[0].is_available("world4_chat_manifest_denial"), "the egg is still off the manifest after the Director")
