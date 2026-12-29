extends BaseVillage
class_name SandriftVillageScene

## SandriftVillage - Nomad camp/oasis in the southwestern desert
## Features: Oasis Inn, Bazaar (items+weapons), Nomad Elder's Tent

const VillageInnScript = preload("res://src/exploration/VillageInn.gd")
const VillageShopScript = preload("res://src/exploration/VillageShop.gd")
const TreasureChestScript = preload("res://src/exploration/TreasureChest.gd")

## Map dimensions (24x18 desert oasis)
const MAP_WIDTH: int = 30
const MAP_HEIGHT: int = 22


## Drawn building art per block, keyed by the block's top-left cell (manifest building_art, T1).
const BUILDING_ART := {
	Vector2i(6, 4): "sandrift_inn",
	Vector2i(16, 4): "sandrift_bazaar",
}


## ---- BaseVillage hooks ----

func _get_area_id() -> String:
	return "sandrift_village"


func _get_village_display_name() -> String:
	return "Sandrift"


func _get_map_pixel_size() -> Vector2i:
	return Vector2i(MAP_WIDTH * TILE_SIZE, MAP_HEIGHT * TILE_SIZE)


func _get_save_point_position() -> Vector2:
	# Moved off (13,10) — that cell is oasis WATER (impassable), so the save point was never reachable.
	return Vector2(13 * TILE_SIZE,7 * TILE_SIZE)


func _get_player_spawn_fallback() -> Vector2:
	return Vector2(480, 480)


func _generate_map() -> void:
	# Sandrift layout: desert oasis with tents and bazaar
	# W = wall, . = floor (sand base), O = oasis water, I = oasis inn, B = bazaar, E = elder tent
	# T = hidden tent, X = exit
	var map_data: Array[String] = [
		"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
		"W............................W",
		"W............................W",
		"W............................W",
		"W.....III.......BBB..........W",
		"W.....III.......BBB..........W",
		"W.....III.......BBB..........W",
		"W............................W",
		"W..........OOOO..............W",
		"W..........OOOO...EEE........W",
		"W..........OOOO...EEE........W",
		"W..........OOOO...EEE........W",
		"W................/.../.......W",
		"W.....TT.....................W",
		"W.....TT.....................W",
		"W............................W",
		"W............................W",
		"W..........pppppp............W",
		"W..........pppppp............W",
		"W...........pppp.............W",
		"W...........pppp.............W",
		"WWWWWWWWWWWWXXXXWWWWWWWWWWWWWW",
	]
	# Elevation (low sandstone mesa, 2026-09-06): the Elder's tent overlooks the oasis from a raised ledge (1), '/' dune-climbs flank the tent at row 12
	var height_data: Array[String] = [
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000001111110000000",
		"000000000000000001111110000000",
		"000000000000000001111110000000",
		"000000000000000001111110000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
		"000000000000000000000000000000",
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

	spawn_points["entrance"] = Vector2(15 * TILE_SIZE,15 * TILE_SIZE)
	spawn_points["default"] = spawn_points["entrance"]
	spawn_points["sandrift_entrance"] = spawn_points["entrance"]


func _char_to_tile_type(char: String) -> int:
	match char:
		"W": return TileGeneratorScript.TileType.WALL
		"O": return TileGeneratorScript.TileType.WATER
		".": return TileGeneratorScript.TileType.SAND
		"/": return TileGeneratorScript.TileType.SAND  # dune-climb ground; elevation lives in height_data
		"E": return TileGeneratorScript.TileType.SAND  # tent footprint has no overlay sprite, so it's exposed — keep it sandy, not grey FLOOR
		"I": return TileGeneratorScript.TileType.WALL  # oasis inn
		"B": return TileGeneratorScript.TileType.WALL  # bazaar
		"T": return TileGeneratorScript.TileType.WALL  # hidden tent
		"p": return TileGeneratorScript.TileType.VILLAGE_PATH  # the road out to the gate
		"X": return TileGeneratorScript.TileType.VILLAGE_PATH  # exit
		_: return TileGeneratorScript.TileType.FLOOR


func _get_ground_art_tile_letters() -> String:
	return "WOT"


func _get_atlas_coords(tile_type: int) -> Vector2i:
	var tile_id = TileGeneratorScript.get_tile_id(tile_type)
	return Vector2i(tile_id % 5, tile_id / 5)


## Empty forces procedural cliffs — the shared medieval.png sheet art would otherwise outrank the sandstone palette below.
func _get_cliff_sheet_key() -> String:
	return ""


## Warm sandstone so the mesa's ledge reads as sun-baked rock, not grey stone.
func _get_cliff_palette() -> Dictionary:
	return {
		"face_dark": Color(0.42, 0.28, 0.16),
		"face_mid": Color(0.62, 0.44, 0.26),
		"face_light": Color(0.78, 0.60, 0.38),
		"lip": Color(0.88, 0.74, 0.50),
		"lip_shadow": Color(0.36, 0.24, 0.14, 0.85),
		"grass": Color(0.70, 0.56, 0.32),
		"grass_light": Color(0.80, 0.66, 0.40),
		"stair_tread": Color(0.72, 0.56, 0.34),
		"stair_riser": Color(0.46, 0.32, 0.18),
	}


func _setup_transitions() -> void:
	var exit_trans = AreaTransitionScript.new()
	exit_trans.name = "Exit"
	exit_trans.target_map = "overworld"
	exit_trans.target_spawn = "sandrift_entrance"
	exit_trans.require_interaction = false
	exit_trans.position = spawn_points.get("exit", Vector2(448, 576))
	_setup_transition_collision(exit_trans, Vector2(TILE_SIZE * 4, TILE_SIZE))
	exit_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(exit_trans)


func _setup_buildings() -> void:
	# === OASIS INN ===
	var inn = VillageInnScript.new()
	inn.inn_name = "Oasis Inn"
	inn.position = Vector2(6.5 * TILE_SIZE,5 * TILE_SIZE)
	buildings.add_child(inn)

	# === BAZAAR (Item + Weapon Shop) ===
	var bazaar_items = VillageShopScript.new()
	bazaar_items.shop_name = "Desert Bazaar"
	bazaar_items.shop_type = VillageShopScript.ShopType.ITEM
	bazaar_items.keeper_name = "Shifty"
		# Moved to the building's face 2026-09-09: the shop sat at the block's CENTRE, which was reachable only while the building rendered as walk-through floor.
	bazaar_items.position = Vector2(17 * TILE_SIZE,3 * TILE_SIZE)
	buildings.add_child(bazaar_items)

	var bazaar_weapons = VillageShopScript.new()
	bazaar_weapons.shop_name = "Bazaar Arms"
	bazaar_weapons.shop_type = VillageShopScript.ShopType.BLACKSMITH
	bazaar_weapons.keeper_name = "Dune"
	# (17,7.5) is the Rain Ledger door's press zone and its exit spawn; two cells east, same front row.
	bazaar_weapons.position = Vector2(19 * TILE_SIZE,7.5 * TILE_SIZE)
	buildings.add_child(bazaar_weapons)

	# === GLASSMAKER'S WORKSHOP DOOR ===
	# Senga's hut on the open south-east tundra of the village map.
	# She foreshadows Pyrroth (W1 fire dragon) through the desert
	# glass she collects from sand fused by the dragon's breath.
	spawn_points["glassmaker_exit"] = Vector2(11 * TILE_SIZE,13 * TILE_SIZE)
	_add_interior_door("GlassmakerDoor", "sandrift_glassmaker", "Enter Glassmaker's Workshop", Vector2(11 * TILE_SIZE,12 * TILE_SIZE))
	# === RAIN LEDGER DOOR ===
	# South face of the BBB building (cols 13-15, rows 2-4) — four centuries of hope, one entry.
	spawn_points["ledger_exit"] = Vector2(17 * TILE_SIZE,7.5 * TILE_SIZE)
	_add_interior_door("RainLedgerDoor", "sandrift_rain_ledger", "Enter Rain Ledger", Vector2(17 * TILE_SIZE,6.5 * TILE_SIZE))


	# Trade road: stalls at the inn, a caravan cart, a well that matters in a desert.
	_add_prop(VillagePropScript.Kind.STALL, Vector2i(10, 4))
	_add_prop(VillagePropScript.Kind.STALL, Vector2i(19, 6))
	# NOT (8,16): Sand Sage Mirage is authored there and a prop on his cell relocates him.
	_add_prop(VillagePropScript.Kind.CART, Vector2i(9, 16))
	_add_prop(VillagePropScript.Kind.BARREL, Vector2i(10, 7))
	_add_prop(VillagePropScript.Kind.CRATE, Vector2i(23, 7))
	_add_prop(VillagePropScript.Kind.WELL, Vector2i(23, 13))
	_add_prop(VillagePropScript.Kind.FENCE, Vector2i(4, 10))
	_add_prop(VillagePropScript.Kind.FENCE, Vector2i(4, 11))
	_add_lamp_post(Vector2i(10, 16))
	_add_lamp_post(Vector2i(17, 16))
	# The caravan marker stands at the road out; (18,17), not (17,17), whose art would grow over the lamp at (17,16).
	_add_prop(VillagePropScript.Kind.SIGNPOST, Vector2i(18, 17))
	## LAST, so it defers to every building above. Adobe; never T, the hidden tent is a secret.
	_spawn_building_art(BUILDING_ART)
	_spawn_house_facades(["I", "B"], [Color(0.74, 0.58, 0.38)], "adobe")


func _setup_treasures() -> void:
	# 500 Gold in hidden tent
	var chest1 = TreasureChestScript.new()
	chest1.chest_id = "sandrift_chest_1"
	chest1.contents_type = "gold"
	chest1.gold_amount = 500
	chest1.position = Vector2(5 * TILE_SIZE,14 * TILE_SIZE)
	treasures.add_child(chest1)

	# Speed Boots in bazaar back room
	var chest2 = TreasureChestScript.new()
	chest2.chest_id = "sandrift_chest_2"
	chest2.contents_type = "equipment"
	chest2.contents_id = "speed_boots"
	chest2.position = Vector2(20 * TILE_SIZE,4 * TILE_SIZE)
	treasures.add_child(chest2)


func _setup_npcs() -> void:
	_place_masterite_warden()

	# Shared post-cave state check for Gramps / Dune / Kit branches.
	# Gate = cutscene_flag_rat_king_defeated (set the moment the cave
	# boss falls, before the party leaves the cave). Remote villages
	# hear via travelers/dust-borne rumor — the delay is diegetic. Same
	# spawn-time pattern as Harmonia; village re-instances on entry so
	# state refreshes on next visit. Rex/Shifty/Mirage untouched — their
	# voices are timeless comedy or dragon-lore focused.
	var _after_cave_gs = get_node_or_null("/root/GameState")
	var _after_cave_done: bool = false
	if _after_cave_gs:
		_after_cave_done = bool(_after_cave_gs.game_constants.get("cutscene_flag_rat_king_defeated", false))

	# Conspiracy Theorist Rex (paranoid) — timeless, no cave hook.
	# After Mordaine: the news reaches Sandrift. Reads every flag namespace, like the spine gate.
	var _chancellor_gs = get_node_or_null("/root/GameState")
	var _chancellor_gone: bool = _chancellor_gs != null and _chancellor_gs.is_story_flag_set("world1_mordaine_defeated")
	var _rex_after_chancellor := [
		"The Chancellor is GONE and NOBODY will tell me where she WENT!",
		"Official story: 'defeated'. Convenient. No body. No trial. Just a portal that opened the SAME DAY.",
		"I'm not saying she's in the next world. I'm saying the timing is SUSPICIOUS.",
		"...Write that down. When she turns up somewhere with a different face, I want credit."
	]
	var rex = _create_npc("Conspiracy Theorist Rex", "villager", Vector2(9 * TILE_SIZE,8 * TILE_SIZE), _rex_after_chancellor if _chancellor_gone else [
		"The encounter rate is RIGGED!",
		"I've done the math. It's supposed to be 5%...",
		"But I SWEAR it's higher when you're low on potions!",
		"It's a CONSPIRACY by the random number generator!",
		"...Don't look at me like that. The RNG has EYES."
	])
	rex.sprite_archetype = "young_man"  ## pinned: the name-hash pair drew the other sex
	npcs.add_child(rex)

	# Retired Hero Gramps (nostalgic)
	# Post-cave: brief recognition, then reasserts grumpy nostalgia. He
	# still has his grudges. And his badge.
	var _gramps_pre := [
		"Back in MY game, we walked BOTH ways through the dungeon.",
		"Uphill. In 8-bit. And we LIKED it.",
		"No autobattle, no save states, no 'quality of life.'",
		"We had QUALITY OF DEATH and we were GRATEFUL.",
		"Kids these days with their scripts and their 'fun'..."
	]
	var _gramps_post := [
		"You came out of a cave I would not have entered. That's data. I don't like data.",
		"In my day we would have called that reckless. In my day I would have been wrong.",
		"You'll pardon me if I don't hand you the badge. I still have my grudges. And my badge.",
		"Kids these days with their scripts and their... audacity. Fine. Audacity.",
		"Now go do it again. I want to see if it was luck. In my day we needed a second data point."
	]
	var gramps = _create_npc("Retired Hero Gramps", "elder", Vector2(21 * TILE_SIZE,10 * TILE_SIZE), _gramps_post if _after_cave_done else _gramps_pre)
	npcs.add_child(gramps)

	# Script Dealer Shifty (shady) — timeless comedic voice, no branch.
	var shifty = _create_npc("Script Dealer Shifty", "villager", Vector2(19 * TILE_SIZE,8 * TILE_SIZE), [
		"Psst. Got some premium autogrind configs.",
		"One-shot setups. Very efficient.",
		"...Totally not stolen from the dev console.",
		"50 gold each. No refunds. No questions.",
		"And definitely don't tell the Scriptweaver's Guild."
	])
	npcs.add_child(shifty)

	# Caravan Leader Dune (practical)
	# Post-cave: the wind on the road has changed. Practical man notices
	# practical shifts. Doesn't overinterpret — but records the data.
	var _dune_pre := [
		"The desert teaches patience.",
		"Also, bring water. Lots of water.",
		"The game doesn't have a thirst mechanic yet, but still.",
		"Better safe than sorry. Or dehydrated."
	]
	var _dune_post := [
		"The road east is quieter. Everything is quieter. I don't know if that means safer or the opposite.",
		"The desert taught me patience. Whatever you did taught the desert. The wind is different this week.",
		"Bring water. Bring some for the road ahead of you and some for what's behind you now.",
		"News moves faster than caravans. It got here two days before it should have. Somebody's carrying it fast."
	]
	var dune = _create_npc("Caravan Leader Dune", "villager", Vector2(13 * TILE_SIZE,12 * TILE_SIZE), _dune_post if _after_cave_done else _dune_pre)
	npcs.add_child(dune)

	# Sand Sage Mirage (cryptic) — dragon-lore focused; after Voltharion falls, Mirage has noticed.
	# Post-dragon: the village noticed. Reads every flag namespace, like the spine gate.
	var _voltharion_gs = get_node_or_null("/root/GameState")
	var _voltharion_down: bool = _voltharion_gs != null and _voltharion_gs.is_story_flag_set("lightning_dragon_defeated")
	var _mirage_post_dragon := [
		"The lightning dragon is still. I did not foresee this, which is how I know it is true.",
		"It moved at the speed of thought. You, it seems, moved at the speed of deciding.",
		"The storm over the desert has stopped arguing with itself.",
		"Keep the rubber boots. Trust me."
	]
	var mirage = _create_npc("Sand Sage Mirage", "elder", Vector2(8 * TILE_SIZE,16 * TILE_SIZE), _mirage_post_dragon if _voltharion_down else [
		"The lightning dragon moves at the speed of thought.",
		"Which, if your thoughts are anything like mine...",
		"...isn't that fast.",
		"It guards the Storm Scale in the desert caves.",
		"Bring rubber boots. Trust me."
	])
	npcs.add_child(mirage)

	# Young Adventurer Kit (enthusiastic)
	# Post-cave: awe + reverent questions. Loops back to Rex ("Did the
	# RNG actually have EYES?") — small cross-NPC comedic thread.
	var _kit_pre := [
		"I'm gonna be the very best!",
		"Like no one ever-- wait, wrong franchise.",
		"I mean, I'm gonna automate the very best!",
		"My autobattle scripts are gonna be LEGENDARY!",
		"...As soon as I figure out how conditions work."
	]
	var _kit_post := [
		"YOU came from the cave? THE CAVE? The one Gramps talks about?",
		"What was it like? Was it like the songs? Were there SIX kinds of skeleton?",
		"I'm gonna write scripts as good as yours someday. My conditions section is getting better. It's still mostly IF-THEN-TRUE though.",
		"Wait. Wait. Did the RNG actually have EYES? I need to go talk to Rex.",
		"Sign my journal? I don't have a journal. Sign my arm. My mom won't mind."
	]
	var _kit_post_dragon := [
		"You beat the LIGHTNING dragon? It's faster than anything! Were you faster?",
		"Or did you just decide first? Mirage says that's a thing.",
		"I wrote a rule about it. IF dragon, THEN you.",
		"I've tested it one time and it works."
	]
	var kit = _create_npc("Young Adventurer Kit", "villager", Vector2(23 * TILE_SIZE,14 * TILE_SIZE), _kit_post_dragon if _voltharion_down else (_kit_post if _after_cave_done else _kit_pre))
	kit.sprite_archetype = "young_woman"
	npcs.add_child(kit)

	# Caravan Master Kes — water_on_the_road giver, east edge of the bazaar.
	# Before the cave there is no trouble yet: whoever it is about has not come, and the quest is not offered.
	var _kes_before := [
		"Forty barrels of water and a route. That's the whole trade.",
		"We rest here a night, then out by the south gate at dawn. Same as every month.",
		"The desert will argue with you. The road never has.",
	]
	var kes = _create_npc("Caravan Master Kes", "traveler", Vector2(22 * TILE_SIZE,5 * TILE_SIZE), _kes_before if not _after_cave_done else [
		"Nine days camped at the edge of a town I was supposed to pass through.",
		"There's a man in gold armor by the south gate. He won't move.",
		"He doesn't want a toll. He wants PROOF. Of legitimate business.",
		"I have forty barrels of water and a route. What proof is that?",
	])
	# Without this the quest is UNSTARTABLE — QuestSystem.gd:125 matches npc_id to giver.npc_id.
	kes.npc_id = "caravan_master_kes"
	npcs.add_child(kes)



## Warden of the Old Guard — L7 masterite blocking the trade road until
## the party can prove "legitimate business" (Rat King defeated). Placement
## on the south exit tile so a first entry post-Harmonia walks straight into
## the encounter. Doc: docs/design/w1-progression-expansion.md.
func _place_masterite_warden() -> void:
	var MasteriteScript = load("res://src/exploration/MasteriteEncounter.gd")
	if MasteriteScript == null:
		return
	var warden = MasteriteScript.new()
	warden.archetype = "warden"
	warden.monster_id = "masterite_warden_medieval"
	warden.prereq_flag = "cave_rat_king_defeated"
	warden.display_name = "Warden of the Old Guard"
	# warden.cutscene_id stays empty — TallyWall:145 already plays world1_warden_encounter.
	warden.quest_flag = "quest_w1_sandrift_water_on_the_road_accepted"
	warden.position = Vector2(14 * TILE_SIZE,16 * TILE_SIZE)
	npcs.add_child(warden)


## Ambient walkers: their lines are derived from this map's ground (BaseVillage._walker_runs).
func _get_ambient_walkers() -> Array:
	return [
		{"name": "Water Carrier Asha", "archetype": "young_woman", "line": "Forty miles to the next well. I counted. Twice. Out loud."},
		{"name": "Camel Haggler Omid", "hours": "day", "archetype": "merchant", "line": "I sell camels. Not the camel you're thinking of. That one's the camel's idea."},
		{"name": "Dune Pilgrim Sefa", "archetype": "traveler", "line": "The sand says walk north. Last week it said walk south. Sand's indecisive."},
	]
