extends GutTest

## Regression: OverworldMenu UX polish
##   1. Input is ignored while modulate.a < 1.0 (during the 0.15s fade-in tween).
##   2. Party cards that still overflow (e.g. five members at 200%) wrap in a
##      ScrollContainer. Five members at the default 720p size pack to fit instead.
##   3. _on_load_completed surfaces a Toast so the in-game menu Load path
##      mirrors the F3 quick-load path's confirmation.


const OVERWORLD_MENU_PATH := "res://src/ui/OverworldMenu.gd"


func test_input_blocked_during_fade_in() -> void:
	# Source-pin: the _input guard must check modulate.a before any handling.
	var file = FileAccess.open(OVERWORLD_MENU_PATH, FileAccess.READ)
	assert_not_null(file, "OverworldMenu.gd should exist")
	var text = file.get_as_text()
	file.close()
	assert_true(text.find("modulate.a < 1.0") > -1,
		"OverworldMenu._input must early-out while modulate.a < 1.0")


func test_scroll_container_for_large_party() -> void:
	# Source-pin: overflow still wraps in a ScrollContainer, but five members at
	# the default size are packed to fit (no hard ">= 5 means scroll" gate).
	var file = FileAccess.open(OVERWORLD_MENU_PATH, FileAccess.READ)
	var text = file.get_as_text()
	file.close()
	assert_true(text.find("ScrollContainer.new()") > -1,
		"OverworldMenu must wrap the party card list in a ScrollContainer when it still overflows")
	assert_true(text.find("func _pack_party_cards") > -1,
		"OverworldMenu packs five cards to fit the panel before scrolling")
	assert_true(text.find("party.size() >= 5") == -1,
		"a hard >=5 scroll gate would hide the last cards at 100%")


func test_load_completed_fires_toast() -> void:
	var file = FileAccess.open(OVERWORLD_MENU_PATH, FileAccess.READ)
	var text = file.get_as_text()
	file.close()
	assert_true(text.find("Game Loaded") > -1,
		"OverworldMenu._on_load_completed must surface a 'Game Loaded' toast")
