extends GutTest
## 2026-12-22 (cowir-story): Brasston's clocks stop and the factory is deleted row by row, but on a return visit Pendle still said "If it stops, Brasston stops" and Kessler still threatened reassignment.

## map script -> {the flag its last chapter sets, and per villager: words only the old lines hold, words only the new ones do}
const WORLDS := {
	"res://src/exploration/SteampunkOverworld.gd": {"flag": "cutscene_flag_world3_complete", "who": {
		"Pendle": ["If it stops, Brasston stops", "Then it started again"],
		"Sprocket": ["Like a countdown", "Everything stopped"],
		"Brigadier Flux": ["the Regulator knows exactly", "the Regulator's gone"],
	}},
	"res://src/exploration/IndustrialOverworld.gd": {"flag": "cutscene_flag_world4_complete", "who": {
		"Foreman Kessler": ["uptime or reassignment", "Nobody's adjusted me"],
		"Worker #4471": ["Break ends in 6 minutes", "It starts with an N"],
		"Organizer Mara": ["Don't look at me directly", "You can look at me now"],
	}},
	"res://src/exploration/FuturisticOverworld.gd": {"flag": "cutscene_flag_world5_complete", "who": {
		"root@localhost": ["I'll be reformatted", "Nobody's coming to reformat me"],
		"THROUGHPUT": ["unauthorized emotional processing", "the word 'fun' is back"],
	}},
	"res://src/maps/villages/NodePrimeVillage.gd": {"flag": "cutscene_flag_world5_complete", "who": {
		"ADMIN-01": ["Unauthorized processes will be terminated", "is not watching"],
		"DEBUG-7": ["Something keeps rewriting", "Nothing's rewriting"],
	}},
	## Indoors: whoever sends you to a dungeon hears that you beat it.
	"res://src/maps/interiors/BrasstonClockworkLoftInterior.gd": {"flag": "cutscene_flag_world3_complete", "who": {
		"Magister Clavis": ["doesn't tolerate disagreement", "The pendulums stopped"],
	}},
	"res://src/maps/interiors/RivetRowUnionHallInterior.gd": {"flag": "cutscene_flag_warden_industrial_defeated", "who": {
		"Steward Vetch": ["Walks the line every cycle", "didn't walk the line"],
	}},
	"res://src/maps/interiors/NodePrimeDaemonLoungeInterior.gd": {"flag": "cutscene_flag_arbiter_futuristic_defeated", "who": {
		"SUDO-1": ["Now it kills back", "So you killed Process 1"],
	}},
	## World 1: the people who watch for a dragon, and the office that has been waiting for rain since Pyrroth came. 2026-12-23.
	"res://src/maps/interiors/FrostholdWardenHutInterior.gd": {"flag": "ice_dragon_defeated", "who": {
		"Warden Trygg": ["Shivering invites her", "I shivered this morning"],
	}},
	"res://src/maps/interiors/GrimhollowWitchHutInterior.gd": {"flag": "shadow_dragon_defeated", "who": {
		"Old Mire": ["Don't say it three times", "I said her name three times"],
	}},
	"res://src/maps/interiors/IronhavenStrikeRegistryInterior.gd": {"flag": "lightning_dragon_defeated", "who": {
		"Registrar Hessa": ["refuses to file", "I filed it"],
	}},
	"res://src/maps/interiors/IronhavenWatchtowerInterior.gd": {"flag": "lightning_dragon_defeated", "who": {
		"Drogal the Watcher": ["Always the east", "Storm came from the west"],
	}},
	"res://src/maps/interiors/SandriftGlassmakerInterior.gd": {"flag": "fire_dragon_defeated", "who": {
		"Senga the Glassblower": ["Now she stays in her cave", "The dunes are only dunes now"],
	}},
	"res://src/maps/interiors/SandriftRainLedgerInterior.gd": {"flag": "fire_dragon_defeated", "who": {
		"Recorder Amara": ["the book is nearly empty", "Everyone came outside"],
		"The Rain Ledger": ["It contains one entry", "It contains two entries"],
	}},
}

var _saved: Dictionary


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)


func after_each() -> void:
	for path in WORLDS:
		var flag: String = WORLDS[path].flag
		if _saved.has(flag):
			GameState.game_constants[flag] = _saved[flag]
		else:
			GameState.game_constants.erase(flag)


## The lines each named villager holds in a freshly built map.
func _lines(path: String, over: bool) -> Dictionary:
	GameState.game_constants[WORLDS[path].flag] = over
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var world: Node = load(path).new()
	vp.add_child(world)
	var out := {}
	for n in world.find_children("*", "", true, false):
		if n is OverworldNPC and WORLDS[path].who.has(n.npc_name):
			out[n.npc_name] = " | ".join(PackedStringArray(n.dialogue_lines))
	return out


func test_the_people_notice_once_their_world_is_over() -> void:
	for path in WORLDS:
		var before := _lines(path, false)
		var after := _lines(path, true)
		var who: Dictionary = WORLDS[path].who
		for name_ in who:
			assert_true(str(before.get(name_, "")).contains(who[name_][0]), "CONTROL: %s speaks their usual lines until then" % name_)
			assert_false(str(after.get(name_, "")).contains(who[name_][0]), "%s still talks as if nothing happened" % name_)
			assert_true(str(after.get(name_, "")).contains(who[name_][1]), "%s has noticed" % name_)
