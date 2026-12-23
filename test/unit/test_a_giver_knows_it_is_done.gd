extends GutTest

## The Warden, the Arbiter and the Curator stand in the open once the Rat King falls, so a player can beat them before meeting the
## villager who asks for help, who then described them as still there (World 1 read-through, 2026-12-23).

## quest -> [the boss's flag, words that are only true while the boss stands]
const OPEN_FIGHTS := {
	"w1_sandrift_water_on_the_road": ["w1_warden_defeated", "who won't move"],
	"w1_grimhollow_foremans_ledger": ["w1_arbiter_defeated", "There is a woman at the gate"],
	"w1_ironhaven_flame_speaks_wrong": ["w1_curator_defeated", "It has not moved since"],
}
const SPOKEN := ["offer", "accept", "in_progress"]

var _saved: Dictionary = {}
var _saved_story: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)
	for id in OPEN_FIGHTS:
		GameState.story_flags.erase(OPEN_FIGHTS[id][0])
		GameState.game_constants.erase(OPEN_FIGHTS[id][0])
		GameState.game_constants.erase("cutscene_flag_" + OPEN_FIGHTS[id][0])


func after_each() -> void:
	GameState.game_constants = _saved
	GameState.story_flags = _saved_story


func _said(id: String, key: String) -> String:
	var out := ""
	for l in QuestSystem.giver_lines(QuestSystem.get_quest(id), key):
		out += str(l["text"]) + "\n"
	return out


func test_the_offer_changes_once_the_fight_is_over() -> void:
	for id in OPEN_FIGHTS:
		var flag: String = OPEN_FIGHTS[id][0]
		var before := _said(id, "offer")
		assert_true(OPEN_FIGHTS[id][1] in before, "CONTROL: %s describes the boss while the boss stands" % id)
		GameState.set_story_flag(flag, true)
		var after := _said(id, "offer")
		assert_ne(after, "", "%s still has something to say" % id)
		assert_false(OPEN_FIGHTS[id][1] in after, "%s: the boss is gone, but the offer says: %s" % [id, after])


## The flag must be the one the quest's own fight step finishes on, or the giver would never notice.
func test_each_settled_flag_is_the_fights_own() -> void:
	var seen := 0
	for id in QuestSystem.get_all_ids():
		var q: Dictionary = QuestSystem.get_quest(id)
		if not q.has("settled_flag"):
			continue
		seen += 1
		assert_true(q["objectives"].any(func(o): return o.get("flag_on_complete", "") == q["settled_flag"]), "%s: no step ends on %s" % [id, q["settled_flag"]])
		assert_true(SPOKEN.any(func(k): return q["dialogue"].has(k + "_settled")), "%s names a flag and says nothing new" % id)
	assert_eq(seen, OPEN_FIGHTS.size(), "CONTROL: the three open fights")


func test_a_quest_without_the_flag_speaks_as_before() -> void:
	var id := "w1_eldertree_rangers_empty_house"
	GameState.set_story_flag("w1_tempo_defeated", true)
	assert_eq(QuestSystem.giver_lines(QuestSystem.get_quest(id), "offer"), QuestSystem.get_quest(id)["dialogue"]["offer"], "the Tempo waits for the quest, so nothing changes")
