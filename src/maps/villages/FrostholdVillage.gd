extends BaseVillage
class_name FrostholdVillageScene

## FrostholdVillage - Nordic outpost in the frozen northwest
## Features: Nordic Lodge (inn), Fur Trader (items), Ice Chapel (magic shop)

const VillageInnScript = preload("res://src/exploration/VillageInn.gd")
const VillageShopScript = preload("res://src/exploration/VillageShop.gd")
const TreasureChestScript = preload("res://src/exploration/TreasureChest.gd")

## Map dimensions (22x18 ice village)
const MAP_WIDTH: int = 26
const MAP_HEIGHT: int = 22


## Drawn building art per block, keyed by the block's top-left cell (manifest building_art, T1).
const BUILDING_ART := {
	Vector2i(5, 4): "frosthold_lodge",
	Vector2i(14, 4): "frosthold_chapel",
	Vector2i(15, 9): "frosthold_furs",
}


## ---- BaseVillage hooks ----

func _get_area_id() -> String:
	return "frosthold_village"


func _get_village_display_name() -> String:
	return "Frosthold"


func _get_map_pixel_size() -> Vector2i:
	return Vector2i(MAP_WIDTH * TILE_SIZE, MAP_HEIGHT * TILE_SIZE)


## ⛔ WAS (10,10), WHERE the cairn's authored prose lost two of its approach cells to the crystal. Interaction is nearest-by-anchor and SAVE_RADIUS is 48 px — 1.5
## cells — so a crystal contests presses well beyond its own tile. Smallest move that resolves
## correctly in BOTH directions under the real probe, out of candidates ordered by distance.
func _get_save_point_position() -> Vector2:
	return Vector2(7 * TILE_SIZE, 10 * TILE_SIZE)


func _get_player_spawn_fallback() -> Vector2:
	return Vector2(320, 480)


func _generate_map() -> void:
	# Frosthold layout: stone walls, ice terrain
	# W = wall, . = floor, L = lodge (inn), F = fur trader, C = chapel
	# I = ice/snow decoration, X = exit
	# No T on rows 8 or 12: those are tier boundaries and HeightGrid derives cliff FACES there
	# T = snow-laden pine (SNOW_TREE) — walkable; its 0.5 rough-terrain speed is an OVERWORLD rule, and BaseVillage.get_terrain_speed_at short-circuits to stairs-only
	var map_data: Array[String] = [
		"WWWWWWWWWWWWWWWWWWWWWWWWWW",
		"WTTTTTTTTT.......TTTTTTTTW",
		"WTTTTT...T.......TT...TTTW",
		"WTTT.....TT...........TTTW",
		"WTT..LLL.T....CCC.....WTTW",
		"WT.T.LLL.TT...CCC....TWTTW",
		"WT...LLL......CCC....TWTTW",
		"W........................W",
		"W.......^IIII.......^....W",
		"WT..TTT..IIII..FFF.......W",
		"WT..TTT..IIII..FFF.......W",
		"W....T...IIII..FFF.....T.W",
		"W...........^.....^......W",
		"WT.....................TTW",
		"WTT............TT.....TTTW",
		"WTTT...................TTW",
		"WTTT................T.TTTW",
		"WTTTT...pppppp.....TTTTTTW",
		"WTTTTT..pppppp....TTTTTTTW",
		"WTTTTT...pppp...TTTTTTTTTW",
		"WTTTTT...pppp...TTTTTTTTTW",
		"WWWWWWWWWXXXXWWWWWWWWWWWWW",
	]
	# Elevation (ice terraces, 2026-09-06): high overlook (2) / mid ice shelf (1) / tundra floor (0), '^' stairs cascade down at cols 8/20 then 12/18
	var height_data: Array[String] = [
		"22222222222222222222222222",
		"22222222222222222222222222",
		"22222222222222222222222222",
		"22222222222222222222222222",
		"22222222222222222222222222",
		"22222222222222222222222222",
		"22222222222222222222222222",
		"22222222222222222222222222",
		"11111111111111111111111111",
		"11111111111111111111111111",
		"11111111111111111111111111",
		"11111111111111111111111111",
		"00000000000000000000000000",
		"00000000000000000000000000",
		"00000000000000000000000000",
		"00000000000000000000000000",
		"00000000000000000000000000",
		"00000000000000000000000000",
		"00000000000000000000000000",
		"00000000000000000000000000",
		"00000000000000000000000000",
		"00000000000000000000000000",
	]

	for y in range(MAP_HEIGHT):
		var row = map_data[y] if y < map_data.size() else ""
		for x in range(MAP_WIDTH):
			var char = row[x] if x < row.length() else "W"
			var tile_type = _char_to_tile_type(char)
			var atlas_coords = _get_atlas_coords(tile_type)
			tile_map.set_cell(Vector2i(x, y), 0, atlas_coords)

			if char == "X" and not spawn_points.has("exit"):
				spawn_points["exit"] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)

	_build_derived_layers(map_data, height_data)

	spawn_points["entrance"] = Vector2(10 * TILE_SIZE,15 * TILE_SIZE)
	spawn_points["default"] = spawn_points["entrance"]
	spawn_points["frosthold_entrance"] = spawn_points["entrance"]


func _char_to_tile_type(char: String) -> int:
	match char:
		"W": return TileGeneratorScript.TileType.WALL
		"I": return TileGeneratorScript.TileType.ICE
		"^": return TileGeneratorScript.TileType.FLOOR  # stair ground; elevation lives in height_data
		"L": return TileGeneratorScript.TileType.WALL  # lodge (inn)
		"F": return TileGeneratorScript.TileType.WALL  # fur trader
		"C": return TileGeneratorScript.TileType.WALL  # chapel
		"p": return TileGeneratorScript.TileType.VILLAGE_PATH  # the road out to the gate
		"X": return TileGeneratorScript.TileType.VILLAGE_PATH  # exit
		"T": return TileGeneratorScript.TileType.SNOW_TREE
		_: return TileGeneratorScript.TileType.FLOOR


func _get_ground_art_tile_letters() -> String:
	return "WTI"


func _get_atlas_coords(tile_type: int) -> Vector2i:
	var tile_id = TileGeneratorScript.get_tile_id(tile_type)
	return Vector2i(tile_id % 5, tile_id / 5)


## Empty forces procedural cliffs — the shared medieval.png sheet art would otherwise outrank the icy palette below.
func _get_cliff_sheet_key() -> String:
	return ""


## Icy blue-whites so the terraces read as glacier shelves, not bare rock.
func _get_cliff_palette() -> Dictionary:
	return {
		"face_dark": Color(0.35, 0.48, 0.58),
		"face_mid": Color(0.55, 0.70, 0.80),
		"face_light": Color(0.78, 0.88, 0.94),
		"lip": Color(0.92, 0.97, 1.0),
		"lip_shadow": Color(0.30, 0.42, 0.52, 0.85),
		"grass": Color(0.65, 0.80, 0.88),
		"grass_light": Color(0.80, 0.90, 0.96),
		"stair_tread": Color(0.82, 0.90, 0.95),
		"stair_riser": Color(0.50, 0.65, 0.75),
	}


func _setup_transitions() -> void:
	var exit_trans = AreaTransitionScript.new()
	exit_trans.name = "Exit"
	exit_trans.target_map = "overworld"
	exit_trans.target_spawn = "frosthold_entrance"
	exit_trans.require_interaction = false
	exit_trans.position = spawn_points.get("exit", Vector2(320, 576))
	_setup_transition_collision(exit_trans, Vector2(TILE_SIZE * 4, TILE_SIZE))
	exit_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(exit_trans)


func _setup_buildings() -> void:
	# === NORDIC LODGE (Inn) ===
	var inn = VillageInnScript.new()
	inn.inn_name = "Nordic Lodge"
	inn.position = Vector2(5.5 * TILE_SIZE,5 * TILE_SIZE)
	buildings.add_child(inn)

	# === FUR TRADER (Item Shop) ===
	var fur_trader = VillageShopScript.new()
	fur_trader.shop_name = "Fur Trader"
	fur_trader.shop_type = VillageShopScript.ShopType.ITEM
	fur_trader.keeper_name = "Helga"
	fur_trader.position = Vector2(17 * TILE_SIZE,10 * TILE_SIZE)
	buildings.add_child(fur_trader)

	# === ICE CHAPEL (Magic Shop) ===
	var chapel = VillageShopScript.new()
	chapel.shop_name = "Ice Chapel"
	chapel.shop_type = VillageShopScript.ShopType.WHITE_MAGIC
	chapel.keeper_name = "Brother Frost"
	chapel.position = Vector2(16 * TILE_SIZE,5 * TILE_SIZE)
	buildings.add_child(chapel)

	# === WARDEN'S HUT DOOR ===
	# Standalone hut on the empty south-west tundra. Trygg foreshadows
	# the Glacius fight. Spawn-back point is just south of the door.
	spawn_points["warden_hut_exit"] = Vector2(6 * TILE_SIZE,14 * TILE_SIZE)
	_add_interior_door("WardenHutDoor", "frosthold_warden_hut", "Enter Warden's Hut", Vector2(6 * TILE_SIZE,13 * TILE_SIZE))
	# === MELTWATER CLOCK DOOR ===
	# South face of the CCC building (cols 12-14, rows 2-4) — Frosthold's timekeeping.
	spawn_points["clock_exit"] = Vector2(13 * TILE_SIZE,7.5 * TILE_SIZE)
	_add_interior_door("MeltwaterClockDoor", "frosthold_meltwater_clock", "Enter Meltwater Clock", Vector2(13 * TILE_SIZE,6.5 * TILE_SIZE))  ## beside the chapel, not on its facade: the chapel's drawn door is the chapel's


	# Snow: warm lamps read hardest against the ice, and a wind break along the west wall.
	_add_lamp_post(Vector2i(3, 7))
	_add_lamp_post(Vector2i(19, 7))
	_add_lamp_post(Vector2i(6, 16))
	_add_lamp_post(Vector2i(16, 16))
	_add_prop(VillagePropScript.Kind.BARREL, Vector2i(12, 4))
	_add_prop(VillagePropScript.Kind.CRATE, Vector2i(13, 4))
	_add_prop(VillagePropScript.Kind.CART, Vector2i(18, 4))
	_add_prop(VillagePropScript.Kind.FENCE, Vector2i(3, 12))
	_add_prop(VillagePropScript.Kind.WELL, Vector2i(20, 14))
	_add_prop(VillagePropScript.Kind.TREE, Vector2i(24, 9))
	## LAST, so it defers to every building above. Snow-laden roofs.
	_spawn_building_art(BUILDING_ART)
	_spawn_house_facades(["L", "F", "C"], [Color(0.82, 0.88, 0.95), Color(0.36, 0.50, 0.66)], "timber")


func _setup_treasures() -> void:
	# 2x Hi-Potion behind lodge
	var chest1 = TreasureChestScript.new()
	chest1.chest_id = "frosthold_chest_1"
	chest1.contents_type = "item"
	chest1.contents_id = "hi_potion"
	chest1.contents_amount = 2
	chest1.position = Vector2(3.5 * TILE_SIZE,7 * TILE_SIZE)
	treasures.add_child(chest1)

	# Ice Charm in chapel corner
	var chest2 = TreasureChestScript.new()
	chest2.chest_id = "frosthold_chest_2"
	chest2.contents_type = "equipment"
	chest2.contents_id = "resist_ring"
	chest2.position = Vector2(19 * TILE_SIZE,4 * TILE_SIZE)
	treasures.add_child(chest2)


func _setup_npcs() -> void:
	# Shared post-cave state check for Ingrid / Kael / Lumi — closes the
	# six-village sweep. Same spawn-time pattern, gate = rat_king_defeated.
	# Björn (ice-dragon exposition), Helga + Fynn (timeless meta gags)
	# untouched — no cave hook, and their jokes don't want a sequel.
	var _after_cave_gs = get_node_or_null("/root/GameState")
	var _after_cave_done: bool = false
	if _after_cave_gs:
		_after_cave_done = bool(_after_cave_gs.game_constants.get("cutscene_flag_rat_king_defeated", false))

	# Post-dragon: the village noticed. Reads every flag namespace, like the spine gate.
	var _glacius_gs = get_node_or_null("/root/GameState")
	var _glacius_down: bool = _glacius_gs != null and _glacius_gs.is_story_flag_set("ice_dragon_defeated")
	var _bjorn_post_dragon := [
		"Glacius is gone? It has been on that peak since the first compile.",
		"...The first winter. I keep doing that.",
		"The ice on the river is already talking about leaving. Ice always knows first.",
		"Keep that Ice Scale somewhere cold. Out of respect."
	]
	# Old Man Björn (exposition)
	var bjorn = _create_npc("Old Man Björn", "elder", Vector2(8 * TILE_SIZE,9 * TILE_SIZE), _bjorn_post_dragon if _glacius_down else [
		"The ice dragon Glacius has been here since the first compile...",
		"I mean, the first winter.",
		"It guards the frozen peak with breath that freezes code— er, BONE.",
		"If you seek the Ice Scale, you'll need more than warm clothes."
	])
	npcs.add_child(bjorn)

	# Guard Ingrid (pessimistic)
	# Post-cave: she called them underleveled and was wrong. Concedes on
	# the record without stopping being herself, then ends warm.
	var _ingrid_pre := [
		"Turn back. You're clearly not high enough level.",
		"I can see your stats from here.",
		"...What? No, I can't literally SEE them.",
		"It's a figure of speech. But seriously, you look weak."
	]
	var _ingrid_post := [
		"You're back. And alive. I had you at 'not high enough level.'",
		"I was wrong. I want that on the record, because I am never wrong, and this is the exception.",
		"...I still cannot literally see your stats. But I would revise the estimate. Upward. Slightly.",
		"Don't let it go to your head. Plenty out there I would still turn you back from.",
		"Turn back from THOSE. Not this one. This one you earned."
	]
	# Beside the exit, not on it: (10,16) stood on the gate once the gate sat on its X tiles (BaseVillage.exit_centre_of).
	var ingrid = _create_npc("Guard Ingrid", "guard", Vector2(8 * TILE_SIZE,16 * TILE_SIZE), _ingrid_post if _after_cave_done else _ingrid_pre)
	npcs.add_child(ingrid)

	# Hermit Kael (autobattle)
	# Post-cave: the cave victory earns him an actual character beat — he
	# revises "automate EVERYTHING" down to "keep one part manual." First
	# advice he has changed in eleven years.
	var _kael_pre := [
		"I automated my entire LIFE, friend.",
		"Breakfast? Automated. Conversations? Scripted.",
		"Do I regret it? ...That's also scripted.",
		# F5 reaches GameLoop's KEY_F5 arm -> _toggle_autobattle_editor(); on a pad it is the overworld
		# menu's "Auto Rules" row -> _on_overworld_menu_action("autobattle") -> _open_autobattle_for_character().
		"Press F5. Or the menu, then Auto Rules, if you're holding a pad. Trust me.",
		"Once you automate combat, you'll want to automate EVERYTHING."
	]
	var _kael_post := [
		"You went into a cave. Did you automate it, or did you do it by hand?",
		"I ask because I automated my regrets, and now I cannot find them.",
		"...That was scripted. Obviously. But lately I wonder who wrote it.",
		"Automate the combat. Keep the walking-back-out-alive part manual. That is my new advice.",
		"It is the first advice I have changed in eleven years."
	]
	var kael = _create_npc("Hermit Kael", "villager", Vector2(12 * TILE_SIZE,13 * TILE_SIZE), _kael_post if _after_cave_done else _kael_pre)
	kael.sprite_archetype = "young_man"  ## pinned: the name-hash pair drew the other sex
	npcs.add_child(kael)

	# Merchant Helga (shivering)
	# After Mordaine: the news reaches Frosthold. Reads every flag namespace, like the spine gate.
	var _chancellor_gs = get_node_or_null("/root/GameState")
	var _chancellor_gone: bool = _chancellor_gs != null and _chancellor_gs.is_story_flag_set("world1_mordaine_defeated")
	var _helga_after_chancellor := [
		"The Chancellor's gone. Word came up the pass with the last caravan.",
		"First thing they did in the capital? Lit every hearth in the castle. Every one.",
		"N-nobody's sent any of that heat up here yet.",
		"I'll wait. I'm v-very good at waiting. It's the only skill this tile has."
	]
	var helga = _create_npc("Merchant Helga", "merchant", Vector2(18 * TILE_SIZE,13 * TILE_SIZE), _helga_after_chancellor if _chancellor_gone else [
		"B-buy something warm, please.",
		"The d-developer forgot to add heating.",
		"I've been standing here since the scene loaded.",
		"Do you know how COLD a 32x32 tile gets?!"
	])
	npcs.add_child(helga)

	# Scholar Fynn (lore)
	# (6,13) was the Warden Hut door's own tile: he stood in the doorway. Two cells west, same row.
	# He is the one person who said what beating all four would do, so he is the one who hears that it did.
	var _all_four := true
	for flag in ["fire_dragon_defeated", "ice_dragon_defeated", "lightning_dragon_defeated", "shadow_dragon_defeated"]:
		_all_four = _all_four and _glacius_gs != null and _glacius_gs.is_story_flag_set(flag)
	var _fynn_after_all_four := [
		"All four. You collected ALL FOUR. Do you know what happens next?",
		"A castle opens! It was in the text the whole time. Somebody had folded the page over.",
		"Well. It says 'castle'. After that it says 'TODO' again.",
		"I have written your names in the margin. In ink. That is a kind of patch."
	]
	var fynn = _create_npc("Scholar Fynn", "scholar", Vector2(4 * TILE_SIZE,13 * TILE_SIZE), _fynn_after_all_four if _all_four else [
		"Legend says four dragons guard four elemental scales.",
		"Collect them all and... actually, nobody remembers what happens next.",
		"The ancient texts just say 'TODO: implement endgame.'",
		"I'm sure it'll be patched eventually."
	])
	npcs.add_child(fynn)

	# Child Lumi (cheerful)
	# Post-cave: keeps her programming-gag register, but the joke resolves
	# into something sincere. "Not crashing is the whole thing" is the
	# closing note of the whole six-village sweep.
	var _lumi_pre := [
		"I built a snowman! I named him 'Null Reference.'",
		"He keeps crashing.",
		"Every time I try to give him a nose, he throws an exception!",
		"Mom says I should try-catch him but that sounds mean."
	]
	var _lumi_post := [
		"You went in the CAVE? The real one? With the—",
		"I made a new snowman and I named him after you. He doesn't crash.",
		"He doesn't do anything else either. He just stands there, being fine.",
		"It's the best one I ever made. Mom says that's not how you judge snowmen.",
		"Mom is wrong. Not crashing is the whole thing."
	]
	var _lumi_post_dragon := [
		"The ice dragon's gone! My snowman found out first. He was facing that way.",
		"I made a little Glacius so the mountain won't be lonely. She has her own hat.",
		"She doesn't guard anything. She's off duty now. I think that's nice.",
		"Mom says she's blocking the door. So she guards ONE thing."
	]
	# In bed by night.
	_on_shift(false, func(): return _create_npc("Child Lumi", "child", Vector2(13 * TILE_SIZE,6 * TILE_SIZE), _lumi_post_dragon if _glacius_down else (_lumi_post if _after_cave_done else _lumi_pre)))

	# Clockkeeper Yara — meltwater_clock giver, on the approach to the Meltwater Clock door at
	# (15,6.5). Stood at (17,6) until measured: from there she won all three of the ICE CHAPEL's
	# approach cells, so the magic shop could not be opened at all. One cell east clears it, and
	# she is easier to reach herself (7 -> 13 of her own (cell,facing) presses).
	var yara = _create_npc("Clockkeeper Yara", "elder", Vector2(18 * TILE_SIZE,6 * TILE_SIZE), [
		"Two minutes fast. Every day. The same two minutes.",
		"A clock that breaks runs wrong by a DIFFERENT amount each day. That's what broken means.",
		"This one is wrong on purpose. Someone is melting the source pool on a schedule.",
		"I've kept this clock for thirty-one years. I would like to know whose schedule.",
	])
	# Without this the quest is UNSTARTABLE — QuestSystem.gd:125 matches npc_id to giver.npc_id.
	yara.npc_id = "clockkeeper_yara"
	yara.sprite_archetype = "old_woman"  ## pinned: the name-hash pair drew the other sex
	npcs.add_child(yara)

	_add_quest_examine_point("w1_frosthold_meltwater_clock",
		"quest_w1_frosthold_meltwater_clock_accepted", "Examine the source pool",
		"A rune cut into the pool's lip, melting the ice on a schedule. An expert hand cut it. Whoever paid never came here.",
		"Meltwater runs from the pool above the village. Steady. Too steady.",
		Vector2(12.5 * TILE_SIZE,2.5 * TILE_SIZE))


## Ambient walkers: their lines are derived from this map's ground (BaseVillage._walker_runs).
func _get_ambient_walkers() -> Array:
	return [
		{"name": "Ice-Cutter Sven", "archetype": "farmer", "line": "Cut the ice, haul the ice, sell the ice. Then it melts. Good business, ice."},
		{"name": "Lantern Girl Saga", "archetype": "young_woman", "line": "Night lasts nine weeks here. I walk this line so it lasts eight."},
		{"name": "Pensioner Olaf", "archetype": "old_man", "line": "Walked this route every day since the war. Which war? The one with the walking."},
	]
