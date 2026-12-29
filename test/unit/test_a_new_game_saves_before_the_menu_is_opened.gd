extends GutTest

## Every save's gate and every shop read GameState.player_party, which only the field menu filled: a new game that walked out without opening it had no autosave and no shop buyer (cowir-main 40449, 2026-12-28).


func _body_of(src: String, header: String) -> String:
	var at := src.find(header)
	if at < 0:
		return ""
	return src.substr(at, src.find("\nfunc ", at + 1) - at)


func test_a_new_party_fills_the_copy_the_saves_read() -> void:
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	for header in ["func _create_party() -> void:", "func _create_party_from_customizations("]:
		var body := _body_of(src, header)
		assert_ne(body, "", "%s exists" % header)
		assert_string_contains(body, "_sync_party_to_game_state()", "%s fills the copy" % header)


func test_a_loaded_party_is_not_replaced_by_a_fresh_one() -> void:
	var src := FileAccess.get_file_as_string("res://src/GameLoop.gd")
	var body := _body_of(src, "func _restore_party_from_save_data() -> bool:")
	assert_ne(body, "", "the load path exists")
	var call := RegEx.create_from_string("\\n\\t+(await )?_create_party(_from_customizations)?\\(")
	assert_null(call.search(body), "the load path builds from the save, never from the defaults the sync would then write")


func test_an_empty_copy_still_refuses() -> void:
	var saved: Array = GameState.player_party.duplicate(true)
	GameState.player_party.clear()
	assert_eq(SaveSystem._save_block_reason(), "No party loaded — nothing to save yet", "nothing loaded: still refused, no empty shell written")
	GameState.player_party.assign(saved)


func test_a_wiped_copy_still_refuses() -> void:
	var saved: Array = GameState.player_party.duplicate(true)
	GameState.player_party.clear()
	GameState.player_party.append({"name": "Fighter", "is_alive": false, "current_hp": 0})
	assert_eq(SaveSystem._save_block_reason(), "Cannot save with the whole party down", "a wiped party: still refused")
	GameState.player_party.clear()
	GameState.player_party.append({"name": "Fighter", "is_alive": true, "current_hp": 10})
	assert_ne(SaveSystem._save_block_reason(), "Cannot save with the whole party down", "CONTROL: a standing party is not refused for that")
	GameState.player_party.assign(saved)
