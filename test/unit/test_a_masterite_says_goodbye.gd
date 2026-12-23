extends GutTest

## The four World 1 Masterite farewells were finished scenes nothing played: a fight ended and only the fragment came (2026-12-23).

const ARCHETYPES := ["warden", "tempo", "arbiter", "curator"]
const HOMES := {"warden": "sandrift_village", "tempo": "eldertree_village", "arbiter": "grimhollow_village", "curator": "ironhaven_village"}

var _loop: Node
var _saved: Dictionary = {}
var _saved_story: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	_saved_story = GameState.story_flags.duplicate(true)
	for k in GameState.game_constants.keys():
		if str(k).begins_with("cutscene_flag_"):
			GameState.game_constants.erase(k)
	GameState.story_flags.clear()
	_loop = load("res://src/GameLoop.gd").new()


func after_each() -> void:
	if is_instance_valid(_loop):
		_loop.free()
	GameState.game_constants = _saved
	GameState.story_flags = _saved_story


func _done(id: String) -> void:
	GameState.game_constants[str(_loop._CUTSCENE_COMPLETION_FLAGS[id])] = true


## The village introduction is not what is being tested, so it has already played.
func _stand_in(arch: String) -> void:
	_loop._current_map_id = HOMES[arch]
	var intro := str(_loop._VILLAGE_INTROS.get(HOMES[arch], ""))
	if intro != "":
		GameState.game_constants["cutscene_flag_%s_complete" % intro] = true


func test_the_farewell_plays_once_between_the_fight_and_the_fragment() -> void:
	for arch in ARCHETYPES:
		_clean_slate()
		_stand_in(arch)
		var farewell := "world1_%s_defeat" % arch
		var fragment := "world1_fragment_%s" % arch
		assert_eq(_loop._get_pending_story_cutscene(), "", "CONTROL: nothing waits before the %s falls" % arch)
		GameState.set_story_flag("w1_%s_defeated" % arch, true)
		assert_eq(_loop._get_pending_story_cutscene(), farewell, "the %s speaks first" % arch)
		_done(farewell)
		assert_eq(_loop._get_pending_story_cutscene(), fragment, "then the fragment is found")
		_done(fragment)
		assert_eq(_loop._get_pending_story_cutscene(), "", "and neither plays again")


func test_an_old_save_past_the_fragment_is_not_called_back() -> void:
	for arch in ARCHETYPES:
		_clean_slate()
		_stand_in(arch)
		GameState.set_story_flag("w1_%s_defeated" % arch, true)
		_done("world1_fragment_%s" % arch)
		assert_eq(_loop._get_pending_story_cutscene(), "", "%s: the moment has passed" % arch)


func _clean_slate() -> void:
	for k in GameState.game_constants.keys():
		if str(k).begins_with("cutscene_flag_"):
			GameState.game_constants.erase(k)
	GameState.story_flags.clear()
	GameState.game_constants["cutscene_flag_prologue_complete"] = true


## Each scene was written for the novella's places; these are the ones the fights moved away from.
func test_each_farewell_happens_where_the_fight_did() -> void:
	const ELSEWHERE := {"warden": ["chamber", "underground", "cave", "wolf pack"], "tempo": ["market", "palace", "ridge"],
		"arbiter": ["clearing", "sealed passage"], "curator": ["antechamber", "throne room"]}
	for arch in ELSEWHERE:
		for id in ["world1_%s_defeat" % arch, "world1_fragment_%s" % arch]:
			var said := _prose(JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id))).to_lower()
			assert_gt(said.length(), 400, "CONTROL: %s is read" % id)
			for place in ELSEWHERE[arch]:
				assert_false(place in said, "the %s is fought in %s, but %s says '%s'" % [arch, HOMES[arch], id, place])


## Every spoken or narrated string: a narration step holds `text` or a `lines` array of strings.
func _prose(v: Variant) -> String:
	var out := ""
	if v is Dictionary:
		if v.get("text") is String:
			out += str(v["text"]) + "\n"
		for k in v:
			out += _prose(v[k])
	elif v is Array:
		for x in v:
			out += (str(x) + "\n") if x is String else _prose(x)
	return out
