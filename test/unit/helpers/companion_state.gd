extends RefCounted
## Snapshot/restore of the GameState fields the companion tests write, so none of it outlives a test.

var _saved: Dictionary = {}


func snapshot() -> void:
	_saved = {
		"game_constants": GameState.game_constants.duplicate(true),
		"story_flags": GameState.story_flags.duplicate(true),
		"companion": GameState.companion.duplicate(true),
		"current_world": GameState.current_world,
		"worlds_unlocked": GameState.worlds_unlocked,
		"player_party": GameState.player_party.duplicate(true),
	}


func restore() -> void:
	if _saved.is_empty():
		return
	GameState.game_constants = _saved["game_constants"]
	GameState.story_flags = _saved["story_flags"]
	GameState.companion = _saved["companion"]
	GameState.current_world = _saved["current_world"]
	GameState.worlds_unlocked = _saved["worlds_unlocked"]
	GameState.player_party = _saved["player_party"]
	_saved = {}
