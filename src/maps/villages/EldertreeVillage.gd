extends BaseVillage
class_name EldertreeVillageScene

## EldertreeVillage - Elven treehouse village in the northern forest
## Features: Canopy Inn, Herb Garden (items), Training Hollow (weapons)

const VillageInnScript = preload("res://src/exploration/VillageInn.gd")
const VillageShopScript = preload("res://src/exploration/VillageShop.gd")
const TreasureChestScript = preload("res://src/exploration/TreasureChest.gd")

## Map dimensions (25x20 forest village)
const MAP_WIDTH: int = 30
const MAP_HEIGHT: int = 24


## Drawn building art per block, keyed by the block's top-left cell (manifest building_art, T1).
const BUILDING_ART := {
	Vector2i(5, 4): "eldertree_inn",
}


## ---- BaseVillage hooks ----

func _get_area_id() -> String:
	return "eldertree_village"


func _get_village_display_name() -> String:
	return "Eldertree"


func _get_map_pixel_size() -> Vector2i:
	return Vector2i(MAP_WIDTH * TILE_SIZE, MAP_HEIGHT * TILE_SIZE)


## ⛔ WAS (14,10), WHERE Elder Vesper and the crystal stole from each other, two approach cells each way. Interaction is nearest-by-anchor and SAVE_RADIUS is 48 px — 1.5
## cells — so a crystal contests presses well beyond its own tile. Smallest move that resolves
## correctly in BOTH directions under the real probe, out of candidates ordered by distance.
func _get_save_point_position() -> Vector2:
	return Vector2(16 * TILE_SIZE, 10 * TILE_SIZE)


func _get_player_spawn_fallback() -> Vector2:
	return Vector2(448, 544)


func _generate_map() -> void:
	# Eldertree layout: forest canopy village, trees throughout
	# W = wall, . = floor, T = tree, N = canopy inn, G = herb garden, H = training hollow
	# X = exit
	var map_data: Array[String] = [
		"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
		"W............................W",
		"W............................W",
		"W.......T....T.....T.........W",
		"W....NNN..T.......HHH..T.....W",
		"W....NNN........T.HHH........W",
		"W....NNN..........HHH........W",
		"W.......T....T...............W",
		"W......./..../....T..........W",
		"W.....T..GGG.................W",
		"W........GGG.......T.........W",
		"W........GGG.................W",
		"W....T.........T.............W",
		"W..............T.....T.......W",
		"W.......T....................W",
		"W....T...........T...........W",
		"W............................W",
		"W.....T..........T...........W",
		"W............................W",
		"W.........pppppp.............W",
		"W.........pppppp.............W",
		"W..........pppp..............W",
		"W..........pppp..............W",
		"WWWWWWWWWWWXXXXWWWWWWWWWWWWWWW",
	]
	# Elevation (struktured's tree-trunk example, 2026-09-06): canopy (1) up in the branches / forest floor (0); the two '/' at row8 are trunk climbs
	var height_data: Array[String] = [
		"111111111111111111111111111111",
		"111111111111111111111111111111",
		"111111111111111111111111111111",
		"111111111111111111111111111111",
		"111111111111111111111111111111",
		"111111111111111111111111111111",
		"111111111111111111111111111111",
		"111111111111111111111111111111",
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

	spawn_points["entrance"] = Vector2(14 * TILE_SIZE,17 * TILE_SIZE)
	spawn_points["default"] = spawn_points["entrance"]
	spawn_points["eldertree_entrance"] = spawn_points["entrance"]


func _char_to_tile_type(char: String) -> int:
	match char:
		"W": return TileGeneratorScript.TileType.WALL
		"T": return TileGeneratorScript.TileType.FOREST
		"N": return TileGeneratorScript.TileType.WALL  # canopy inn -- a building, not a floor you walk through
		"G": return TileGeneratorScript.TileType.VILLAGE_FLOWER  # herb garden
		"H": return TileGeneratorScript.TileType.VILLAGE_DIRT  # training hollow, packed earth
		"p": return TileGeneratorScript.TileType.VILLAGE_PATH  # the road out to the gate
		"X": return TileGeneratorScript.TileType.VILLAGE_PATH  # exit, same convention as Harmonia
		"/": return TileGeneratorScript.TileType.VILLAGE_PATH  # trunk-climb ground; elevation lives in height_data
		# Default is village grass, not FLOOR: this is a forest canopy village and FLOOR is
		# the stone-floor tile, which rendered the whole place as flat tan brick. The layout
		# legend named an inn, a herb garden and a training hollow; all three fell through
		# to that same default, so four declared features drew as one surface.
		_: return TileGeneratorScript.TileType.VILLAGE_GRASS


## The canopy and boundary still use the same forest and wall tiles.
## The inn stands on the lawn. The height layer supplies both climbs.
func _get_ground_art_tile_letters() -> String:
	return "WT"


func _get_atlas_coords(tile_type: int) -> Vector2i:
	var tile_id = TileGeneratorScript.get_tile_id(tile_type)
	return Vector2i(tile_id % 5, tile_id / 5)


## Empty forces procedural cliffs — the shared medieval.png sheet art would otherwise outrank the bark palette below.
func _get_cliff_sheet_key() -> String:
	return ""


## Bark-brown so the derived cliff faces at the canopy's edge read as roots/trunk, not stone.
func _get_cliff_palette() -> Dictionary:
	return {
		"face_dark": Color(0.18, 0.11, 0.07),
		"face_mid": Color(0.32, 0.20, 0.12),
		"face_light": Color(0.46, 0.32, 0.18),
		"lip": Color(0.55, 0.42, 0.24),
		"lip_shadow": Color(0.14, 0.09, 0.05, 0.85),
		"grass": Color(0.28, 0.46, 0.20),
		"grass_light": Color(0.38, 0.56, 0.24),
		"stair_tread": Color(0.42, 0.30, 0.16),
		"stair_riser": Color(0.24, 0.15, 0.08),
	}


func _setup_transitions() -> void:
	var exit_trans = AreaTransitionScript.new()
	exit_trans.name = "Exit"
	exit_trans.target_map = "overworld"
	exit_trans.target_spawn = "eldertree_entrance"
	exit_trans.require_interaction = false
	exit_trans.position = spawn_points.get("exit", Vector2(416, 640))
	_setup_transition_collision(exit_trans, Vector2(TILE_SIZE * 4, TILE_SIZE))
	exit_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(exit_trans)


func _setup_buildings() -> void:
	# === CANOPY INN ===
	var inn = VillageInnScript.new()
	inn.inn_name = "Canopy Inn"
	inn.position = Vector2(5.5 * TILE_SIZE,5 * TILE_SIZE)
	buildings.add_child(inn)

	# === HERB GARDEN (Item Shop) ===
	var herb_garden = VillageShopScript.new()
	herb_garden.shop_name = "Herb Garden"
	herb_garden.shop_type = VillageShopScript.ShopType.ITEM
	herb_garden.keeper_name = "Thorn"
	herb_garden.position = Vector2(10 * TILE_SIZE,10 * TILE_SIZE)
	buildings.add_child(herb_garden)

	# === TRAINING HOLLOW (Weapon Shop) ===
	var training = VillageShopScript.new()
	training.shop_name = "Training Hollow"
	training.shop_type = VillageShopScript.ShopType.BLACKSMITH
	training.keeper_name = "Ranger Oak"
	training.position = Vector2(21 * TILE_SIZE,5 * TILE_SIZE)
	buildings.add_child(training)
	## The canopy inn is the one roofed block; the garden and hollow are open ground.
	_spawn_building_art(BUILDING_ART)

	# === HOLLOW TREE DOOR ===
	# One of the 'T' tiles (row 5 col 11) hides Greenleaf's sanctum.
	# Player walks up to it and gets the 'Enter The Hollow' prompt.
	# Spawn-back point is just south of the tree on walkable floor.
	# Cell-centred on the floor tile under the trunk-climb; the old ramp-corner point touched derived cliff colliders (gate-29 spawn audit).
	spawn_points["hollow_exit"] = Vector2(13 * TILE_SIZE + TILE_SIZE / 2, 9 * TILE_SIZE + TILE_SIZE / 2)
	_add_interior_door("HollowTreeDoor", "eldertree_hollow", "Enter The Hollow", Vector2(13 * TILE_SIZE + TILE_SIZE / 2,7 * TILE_SIZE + TILE_SIZE / 2))
	# === GRAFTING HOUSE DOOR ===
	# South face of the GGG herb garden (cols 7-9, rows 7-9) — Marrow Root's workshop grows out of it.
	spawn_points["grafting_exit"] = Vector2(10 * TILE_SIZE,12.5 * TILE_SIZE)
	_add_interior_door("GraftingHouseDoor", "eldertree_grafting_house", "Enter Grafting House", Vector2(10 * TILE_SIZE,11.5 * TILE_SIZE))


	# Forest village: herb beds by the garden, gear outside the Training Hollow, lamps at the road head.
	# (8,10) was drawn into the Grafting House arch at (10,11.5); one cell out keeps it flanking the door.
	_add_prop(VillagePropScript.Kind.PLANTER, Vector2i(7, 10))
	_add_prop(VillagePropScript.Kind.PLANTER, Vector2i(12, 10))
	_add_prop(VillagePropScript.Kind.CRATE, Vector2i(17, 7))
	_add_prop(VillagePropScript.Kind.BARREL, Vector2i(21, 7))
	_add_prop(VillagePropScript.Kind.CART, Vector2i(5, 8))
	_add_prop(VillagePropScript.Kind.WELL, Vector2i(24, 10))
	_add_prop(VillagePropScript.Kind.TREE, Vector2i(26, 15))
	# The unmarked grave, beside the tree that leans toward it; read from the cell in front.
	_add_prop(VillagePropScript.Kind.GRAVESTONE, Vector2i(25, 13))
	_add_prop(VillagePropScript.Kind.TREE, Vector2i(3, 18))
	_add_lamp_post(Vector2i(9, 18))
	_add_lamp_post(Vector2i(16, 18))

func _setup_treasures() -> void:
	# 3x Ether in herb garden
	var chest1 = TreasureChestScript.new()
	chest1.chest_id = "eldertree_chest_1"
	chest1.contents_type = "item"
	chest1.contents_id = "ether"
	chest1.contents_amount = 3
	chest1.position = Vector2(8 * TILE_SIZE,11 * TILE_SIZE)
	treasures.add_child(chest1)

	# Forest Amulet behind training grounds
	var chest2 = TreasureChestScript.new()
	chest2.chest_id = "eldertree_chest_2"
	chest2.contents_type = "equipment"
	chest2.contents_id = "elven_cloak"
	chest2.position = Vector2(24 * TILE_SIZE,4 * TILE_SIZE)
	treasures.add_child(chest2)


func _setup_npcs() -> void:
	_place_masterite_tempo()

	# Shared post-cave state check for Pip / Moss / Ivy branches. Same
	# spawn-time pattern as Sandrift/Harmonia (village re-instances on
	# entry; state refreshes on next visit). Gate = rat_king_defeated
	# (news reaches Eldertree via forest birds — Ivy's post lines seed
	# the lore: "News moves through the forest via the birds"). Thorn/
	# Dash/Spore untouched — timeless-gag voices, no cave hook.
	var _after_cave_gs = get_node_or_null("/root/GameState")
	var _after_cave_done: bool = false
	if _after_cave_gs:
		_after_cave_done = bool(_after_cave_gs.game_constants.get("cutscene_flag_rat_king_defeated", false))

	# Tutorial Fairy Pip (unwanted help)
	# Post-cave: melancholy turn — the player didn't need her hints. Faux-
	# brave dignity about obsolescence. Closes on pivot to moss tutorial.
	var _pip_pre := [
		"HEY! LISTEN!",
		"Did you know you can press buttons to do things?",
		"You're WELCOME!",
		"Also, did you know walking moves you FORWARD?",
		"I'm SO helpful. You'd be LOST without me.",
		"...Please don't mute me. I get lonely."
	]
	var _pip_post := [
		"HEY! ...oh. It's you. The cave one. You didn't need any of my hints for that, huh.",
		"I had a whole tutorial written. 'How to Cave.' Six pages. Nobody read it.",
		"You did it without me. That's... good? That's good. You're supposed to grow beyond the tutorial. That's development.",
		"I'll be over here. Not muted. Just... reflective. It's fine.",
		"...Do you want to hear about the moss? I have a moss tutorial. Six pages. Different mushrooms though."
	]
	# After Mordaine: the news reaches Eldertree. Reads every flag namespace, like the spine gate.
	var _chancellor_gs = get_node_or_null("/root/GameState")
	var _chancellor_gone: bool = _chancellor_gs != null and _chancellor_gs.is_story_flag_set("world1_mordaine_defeated")
	var _pip_after_chancellor := [
		"You beat World 1! That's... that's the whole tutorial!",
		"I had a speech prepared for this. It was mostly about the Defer button.",
		"*checks notes* 'And now, brave hero, the real game begins.' ...Wait. There's a REAL game?",
		"Nobody tells the tutorial fairy anything. Go on, the portal's that way. I'll be here. Tutorialing."
	]
	var pip = _create_npc("Tutorial Fairy Pip", "fairy", Vector2(14 * TILE_SIZE,7 * TILE_SIZE), _pip_after_chancellor if _chancellor_gone else (_pip_post if _after_cave_done else _pip_pre))
	npcs.add_child(pip)

	# Merchant Thorn (suspicious) — timeless voice, no branch.
	var thorn = _create_npc("Merchant Thorn", "merchant", Vector2(12 * TILE_SIZE,9 * TILE_SIZE), [
		"These goods? Oh, they fell off a caravan.",
		"Several caravans. Look, do you want them or not?",
		"I have potions, ethers, and 'definitely not stolen' equipment.",
		"No refunds. No questions. No eye contact."
	])
	npcs.add_child(thorn)

	# Speedrun Monk Dash (efficiency) — timeless voice, no branch.
	# Row 8 became the canopy's cliff-base row in the 2026-09-06 elevation pass; shifted 1 tile south so he isn't standing in the derived cliff face.
	var dash = _create_npc("Speedrun Monk Dash", "monk", Vector2(20 * TILE_SIZE,9 * TILE_SIZE), [
		"Words are experience points you're leaving on the table.",
		"Skip my dialogue. Go. NOW.",
		"...Why are you still reading?",
		"Every frame you spend here is a frame wasted.",
		"I've optimized my own dialogue to four lines. You're welcome."
	])
	npcs.add_child(dash)

	# Elder Moss (wisdom)
	# Post-cave: forest-remembers gag refracted — the trees have added a
	# chapter about the cave victory alongside their catalogue of the
	# party's slime deaths. Peak voice: mystical + comedic + on-tone.
	var _moss_pre := [
		"The forest remembers all who pass.",
		"It also remembers your embarrassing defeats.",
		"ALL of them.",
		"That time you died to a slime? The trees whisper about it.",
		"But fear not. Growth comes from failure. And fertilizer."
	]
	var _moss_post := [
		"The forest heard about the cave. Word travels faster on roots than roads. The trees have opinions. They usually don't.",
		"You died to a slime, once. The trees still whisper about it. They now whisper the slime AND the rat king. Balance.",
		"Growth comes from failure. It also comes, occasionally, from succeeding. The trees are noting the second thing today. Rarely useful, but noted.",
		"The forest remembers all who pass. It has added a chapter."
	]
	var moss = _create_npc("Elder Moss", "elder", Vector2(7 * TILE_SIZE,15 * TILE_SIZE), _moss_post if _after_cave_done else _moss_pre)
	npcs.add_child(moss)

	# Ranger Ivy (practical)
	# Post-cave: seeds the "Rangers' Empty House" W1 quest without
	# resolving it — quest owns the rangers' fate. Ivy notes news arrival
	# via birds (Eldertree's diegetic vector for the news-spreading beat).
	# The wolves-being-quieter line stays ominous, not celebratory.
	var _ivy_pre := [
		"Watch for wolves. They hunt in packs.",
		"And they've learned your autobattle patterns.",
		"I've seen one dodge a scripted Ignis.",
		"Nature adapts. Your scripts should too."
	]
	var _ivy_post := [
		"The wolves are quieter. Not fewer. Quieter.",
		"News moves through the forest via the birds. The birds are... editorial. What they said about you was mostly positive.",
		"The rangers still haven't come back. You did. That's data. I use data. But not this data. Not for what it's data of.",
		"Watch your scripts. The wolves haven't unlearned them. They just aren't attacking as often. That's worse."
	]
	var ivy = _create_npc("Ranger Ivy", "guard", Vector2(22 * TILE_SIZE,14 * TILE_SIZE), _ivy_post if _after_cave_done else _ivy_pre)
	npcs.add_child(ivy)

	# Mushroom Collector Spore (weird) — timeless voice, no branch.
	var spore = _create_npc("Mushroom Collector Spore", "villager", Vector2(17 * TILE_SIZE,16 * TILE_SIZE), [
		"The mushrooms here talk to me.",
		"They say you need more defense.",
		"The mushrooms are usually right.",
		"Last week they predicted the weather. And a boss fight.",
		"...I should probably stop eating them.",
		"Found a healing herb by the black sap. Ate it. Took damage.",
		"Not spoiled. Not poison. It healed. It healed the wrong direction.",
		"The mushrooms went quiet about that one."
	])
	npcs.add_child(spore)

	# Elder Vesper — rangers_empty_house giver, the village common by the herb garden.
	var vesper = _create_npc("Elder Vesper", "elder", Vector2(14 * TILE_SIZE,11 * TILE_SIZE), [
		"Four rangers went out on the patrol they have walked for eleven years.",
		"They are never late. Not once. That is the entire point of a ranger.",
		"Their house is empty and it is TIDY. Someone put it in order.",
		"Rangers do not tidy before a patrol. Somebody came back who was not them.",
	])
	# Without this the quest is UNSTARTABLE — QuestSystem.gd:125 matches npc_id to giver.npc_id.
	vesper.npc_id = "elder_vesper"
	npcs.add_child(vesper)

	_add_quest_examine_point("w1_eldertree_rangers_empty_house",
		"quest_w1_eldertree_rangers_empty_house_accepted", "Search the rangers' house",
		"Every arrow in the quiver sits at the same rotation. Rangers never store arrows that way. Someone who has never held a bow TIDIED this.",
		"The rangers' house, at the top of the path. Empty, and in perfect order.",
		Vector2(22.5 * TILE_SIZE,5.5 * TILE_SIZE))


## Tempo of the Hunt — L7 masterite ranging Eldertree's forest edge after
## the village's own rangers were hunted. Placed in the mid-village grass
## clearing so the party walks into the encounter while exploring the woods.
## Doc: docs/design/w1-progression-expansion.md.
func _place_masterite_tempo() -> void:
	var MasteriteScript = load("res://src/exploration/MasteriteEncounter.gd")
	if MasteriteScript == null:
		return
	var tempo = MasteriteScript.new()
	tempo.archetype = "tempo"
	tempo.monster_id = "masterite_tempo_medieval"
	tempo.display_name = "Tempo of the Hunt"
	tempo.cutscene_id = "world1_tempo_encounter"
	tempo.quest_flag = "quest_w1_eldertree_rangers_house_searched"
	tempo.prereq_flag = "quest_w1_eldertree_rangers_house_searched"  # #406: a new game's first walk north met an L9 boss with no escape
	tempo.position = Vector2(14 * TILE_SIZE,14 * TILE_SIZE)
	npcs.add_child(tempo)


## Ambient walkers: their lines are derived from this map's ground (BaseVillage._walker_runs).
func _get_ambient_walkers() -> Array:
	return [
		{"name": "Acorn Courier Fen", "archetype": "young_woman", "line": "Three hundred acorns, one address, no street names. Trees all look alike, apparently."},
		{"name": "Old Sap-Tapper Bryn", "archetype": "old_man", "line": "Tapped this trunk for sixty years. It tapped me back once. We don't discuss it."},
		{"name": "Moss Kid Tilly", "hours": "day", "archetype": "child", "line": "I'm racing the snail. I'm losing. Don't tell anybody."},
	]
