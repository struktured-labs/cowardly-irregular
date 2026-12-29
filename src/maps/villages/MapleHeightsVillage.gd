extends BaseVillage

class_name MapleHeightsVillageScene

const SuburbanTileGeneratorScript = preload("res://src/exploration/SuburbanTileGenerator.gd")

## MapleHeightsVillage - Nostalgic 90s suburban neighborhood
## Features: Mom's Guest Room (Inn), Suburban Mart (Item Shop), Picket fences, Mailboxes, NPCs

const VillageInnScript = preload("res://src/exploration/VillageInn.gd")
const VillageShopScript = preload("res://src/exploration/VillageShop.gd")
const TreasureChestScript = preload("res://src/exploration/TreasureChest.gd")

## Map dimensions
const MAP_WIDTH: int = 30
const MAP_HEIGHT: int = 22


## Drawn building art per block, keyed by the block's top-left cell (manifest building_art, T1).
const BUILDING_ART := {
	Vector2i(5, 4): "maple_garage_sale_house",
	Vector2i(12, 8): "maple_mart",
	Vector2i(19, 8): "maple_moms_house",
	Vector2i(14, 12): "maple_house",
}


## ---- BaseVillage hooks ----

func _get_ground_art_tile_letters() -> String:
	return "Wfe"


func _get_area_id() -> String:
	return "maple_heights_village"


func _get_village_display_name() -> String:
	return "Maple Heights"


func _get_music_area_id() -> String:
	return "maple_heights_village"


func _get_map_pixel_size() -> Vector2i:
	return Vector2i(MAP_WIDTH * TILE_SIZE, MAP_HEIGHT * TILE_SIZE)


func _get_save_point_position() -> Vector2:
	return Vector2(13 * TILE_SIZE,10 * TILE_SIZE)


func _get_player_spawn_fallback() -> Vector2:
	return Vector2(480, 512)


## Concrete / brick grays, NOT medieval stone — struktured 2026-09-06 split-level elevation pass
func _get_cliff_palette() -> Dictionary:
	return {
		"face_dark": Color(0.14, 0.14, 0.15),
		"face_mid": Color(0.58, 0.56, 0.54),
		"face_light": Color(0.72, 0.70, 0.68),
		"lip": Color(0.85, 0.83, 0.80),
		"lip_shadow": Color(0.20, 0.19, 0.18, 0.85),
		"grass": Color(0.35, 0.68, 0.30),
		"grass_light": Color(0.48, 0.78, 0.38),
		"stair_tread": Color(0.75, 0.73, 0.70),
		"stair_riser": Color(0.45, 0.44, 0.42),
	}


func _generate_map() -> void:
	# Layout key:
	# W = perimeter wall
	# H = house walls (impassable)
	# I = inn (Mom's Guest Room)
	# S = shop (Suburban Mart)
	# g = grass (mowed suburban lawn)
	# p = path (sidewalk / driveway)
	# f = flower bed (garden patches)
	# e = hedge (impassable fence line)
	# d = dirt (worn areas, backyard)
	# X = exit path (sidewalk leading out)
	# ^ = retaining-wall steps up onto the raised residential shelf (cols4-7, rows1-8)
	# Each row is exactly MAP_WIDTH (24) characters
	var map_data: Array[String] = [
		"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
		"W............................W",
		"W............................W",
		"W...ggggppppppppppppggfggg...W",
		"W...gHHHggggfggggggfgggggg...W",
		"W...gHHHggggggfgggggfggfgg...W",
		"W...gHHHgggfggggggggggggfg...W",
		"W...ggggppppppppppppppppgg...W",
		"W...ggfgpgggSSSggggIIIgpfg...W",
		"W...g^^epgggSSSggggIIIgpgg...W",
		"W...gfgepgggSSSggggIIIgpfg...W",
		"W...ggggppppppppppppppppgg...W",
		"W...gfgggggfggHHHggggggfgg...W",
		"W...gggggfgggHHHgggfgggggg...W",
		"W...ggfgggggfHHHgggggfgggf...W",
		"W...gggggggggggggggggggggg...W",
		"W...ggfggggfggggfgggggfggg...W",
		"W...gggggggggggggggfgggggg...W",
		"W...gfggggggggXXXXXXgggfgg...W",
		"W............................W",
		"W............................W",
		"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
	]
	# A modest raised residential shelf (struktured 2026-09-06): house #1 + its yard (cols4-7, rows1-8) sit one tier up, retaining wall on the south face, steps at row9
	var height_data: Array[String] = [
		"000000000000000000000000000000",
		"000011110000000000000000000000",
		"000011110000000000000000000000",
		"000011110000000000000000000000",
		"000011110000000000000000000000",
		"000011110000000000000000000000",
		"000011110000000000000000000000",
		"000011110000000000000000000000",
		"000011110000000000000000000000",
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
			var atlas_coords = _atlas_for(tile_type, Vector2i(x, y))
			tile_map.set_cell(Vector2i(x, y), 0, atlas_coords)

			if char == "X" and not spawn_points.has("exit"):
				spawn_points["exit"] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)

	_build_derived_layers(map_data, height_data)

	spawn_points["entrance"] = Vector2(15 * TILE_SIZE,16 * TILE_SIZE)
	spawn_points["default"] = spawn_points["entrance"]
	spawn_points["maple_heights_entrance"] = spawn_points["entrance"]


## W2 is suburbia — CrossCode phase 4 (struktured: "continue with next cross code phase")
func _get_tile_generator() -> Node:
	return SuburbanTileGeneratorScript.new()


func _get_fringe_ground_types() -> Array:
	return [SuburbanTileGeneratorScript.TileType.LAWN]


func _char_to_tile_type(char: String) -> int:
	match char:
		"W": return SuburbanTileGeneratorScript.TileType.PICKET_FENCE
		"H", "I", "S": return SuburbanTileGeneratorScript.TileType.HOUSE_WALL
		"g": return SuburbanTileGeneratorScript.TileType.LAWN
		"p": return SuburbanTileGeneratorScript.TileType.SIDEWALK
		"d": return SuburbanTileGeneratorScript.TileType.PARKING_LOT
		"f": return SuburbanTileGeneratorScript.TileType.FLOWER_BED
		"e": return SuburbanTileGeneratorScript.TileType.PICKET_FENCE
		"X": return SuburbanTileGeneratorScript.TileType.SIDEWALK
		_: return SuburbanTileGeneratorScript.TileType.LAWN


func _setup_transitions() -> void:
	var exit_trans = AreaTransitionScript.new()
	exit_trans.name = "Exit"
	exit_trans.target_map = "suburban_overworld"
	exit_trans.target_spawn = "maple_heights_entrance"
	exit_trans.require_interaction = false
	exit_trans.position = spawn_points.get("exit", Vector2(448, 608))
	_setup_transition_collision(exit_trans, Vector2(TILE_SIZE * 6, TILE_SIZE))
	exit_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(exit_trans)


func _setup_buildings() -> void:
	# === INN (Mom's Guest Room) ===
	var inn = VillageInnScript.new()
	inn.inn_name = "Mom's Guest Room"
	inn.position = Vector2(20.5 * TILE_SIZE,9 * TILE_SIZE)
	buildings.add_child(inn)

	# === ITEM SHOP (Suburban Mart) ===
	var shop = VillageShopScript.new()
	shop.shop_name = "Suburban Mart"
	shop.shop_type = VillageShopScript.ShopType.ITEM
	shop.keeper_name = "Donna"
	shop.position = Vector2(13 * TILE_SIZE,9 * TILE_SIZE)
	buildings.add_child(shop)

	# === EQUIPMENT (Handyman's Garage) ===
	var smith = VillageShopScript.new()
	smith.shop_name = "Handyman's Garage"
	smith.shop_type = VillageShopScript.ShopType.BLACKSMITH
	smith.keeper_name = "Greg"
	smith.position = Vector2(16 * TILE_SIZE,9 * TILE_SIZE)
	buildings.add_child(smith)

	# === MAGIC (Crystal Therapy Studio) ===
	var magic = VillageShopScript.new()
	magic.shop_name = "Crystal Therapy Studio"
	magic.shop_type = VillageShopScript.ShopType.WHITE_MAGIC
	magic.keeper_name = "Luna"
	magic.position = Vector2(9 * TILE_SIZE,9 * TILE_SIZE)
	buildings.add_child(magic)

	# === ARCADE DOOR ===
	# Pete's Glitch City Arcade — pays off Greenleaf's foreshadowing
	# from tick 37. First enterable W2 interior.
	spawn_points["arcade_exit"] = Vector2(8 * TILE_SIZE,13 * TILE_SIZE)
	_add_interior_door("ArcadeDoor", "maple_heights_arcade", "Enter Glitch City Arcade", Vector2(8 * TILE_SIZE,12 * TILE_SIZE))
	# === GARAGE SALE DOOR ===
	# South face of the HHH building (cols 2-4, rows 2-4) — the sale that never ends.
	spawn_points["garage_sale_exit"] = Vector2(6 * TILE_SIZE,7.5 * TILE_SIZE)
	_add_interior_door("GarageSaleDoor", "maple_garage_sale", "Enter Garage Sale", Vector2(6 * TILE_SIZE,6.5 * TILE_SIZE))

	# === STRIP MALL ROAD ===
	# Birchwood Commons — the rearranging strip mall (configuration_pending's
	# stage + Orrery's W2 booth). A road, not a door: it's its own lot.
	spawn_points["strip_mall_return"] = Vector2(23 * TILE_SIZE,15 * TILE_SIZE)
	_add_interior_door("StripMallRoad", "maple_heights_strip_mall", "Birchwood Commons (Strip Mall)", Vector2(23 * TILE_SIZE,14 * TILE_SIZE))

	# === COMMUNITY CENTER ===
	# Civic heart of the W2 quest hub — bulletin board (forms giver) +
	# front desk (forms / variance / fine_print turn-ins) live inside.
	spawn_points["community_center_exit"] = Vector2(17 * TILE_SIZE,16 * TILE_SIZE)
	_add_interior_door("CommunityCenterDoor", "maple_community_center", "Maple Heights Community Center", Vector2(17 * TILE_SIZE,15 * TILE_SIZE))

	# === ENRICHMENT ANNEX ===
	# At the neighborhood edge, past the last lawn — where the
	# "community-transferred" kids actually are (relocated step 2+).
	spawn_points["annex_exit"] = Vector2(24 * TILE_SIZE,6 * TILE_SIZE)
	_add_interior_door("AnnexDoor", "enrichment_annex", "Enrichment Annex", Vector2(24 * TILE_SIZE,5 * TILE_SIZE))


	# Suburbia: planters and street lamps, not barrels -- the clutter here is municipal.
	_add_lamp_post(Vector2i(8, 7))
	_add_lamp_post(Vector2i(23, 7))
	_add_lamp_post(Vector2i(8, 16))
	# NOT (10,15): Gerald is authored there, and a prop collider on his cell got him RELOCATED to
	# (304,464) — Neighborhood Dad's tile — where nearest-wins interaction can reach only one of them.
	_add_prop(VillagePropScript.Kind.PLANTER, Vector2i(8, 15))
	# Not (17,15): a prop collider reaches the y=(base+1)*TILE line, which IS community_center_exit
	_add_prop(VillagePropScript.Kind.PLANTER, Vector2i(19, 15))
	_add_prop(VillagePropScript.Kind.PLANTER, Vector2i(5, 12))
	_add_prop(VillagePropScript.Kind.FENCE, Vector2i(24, 14))
	_add_prop(VillagePropScript.Kind.FENCE, Vector2i(24, 15))
	# (22,12) was drawn into the strip-mall road's arch at (23,14); two cells out clears it.
	_add_prop(VillagePropScript.Kind.PLANTER, Vector2i(20, 12))
	_add_lamp_post(Vector2i(12, 3))
	## LAST, so the doors and stalls it must defer to already exist.
	_spawn_building_art(BUILDING_ART)

func _setup_treasures() -> void:
	# Hidden behind the house — a forgotten lunchbox with supplies
	var chest1 = TreasureChestScript.new()
	chest1.chest_id = "maple_heights_chest_1"
	chest1.contents_type = "item"
	chest1.contents_id = "potion"
	chest1.contents_amount = 2
	chest1.position = Vector2(4.5 * TILE_SIZE,5 * TILE_SIZE)
	treasures.add_child(chest1)

	# Buried in the backyard — someone's old allowance
	var chest2 = TreasureChestScript.new()
	chest2.chest_id = "maple_heights_chest_2"
	chest2.contents_type = "gold"
	chest2.gold_amount = 80
	chest2.position = Vector2(23 * TILE_SIZE,13 * TILE_SIZE)
	treasures.add_child(chest2)

	# Under a garden flower patch — a dusty ether. Was (7,16), the Basement Developer's EXACT cell
	# 155 lines below: the chest took all six of his approach presses, so wrong_blue step 3 could
	# not be completed, and once looted it answered "The chest is empty." in his place forever.
	var chest3 = TreasureChestScript.new()
	chest3.chest_id = "maple_heights_chest_3"
	chest3.contents_type = "item"
	chest3.contents_id = "ether"
	chest3.contents_amount = 1
	chest3.position = Vector2(5 * TILE_SIZE,18 * TILE_SIZE)
	treasures.add_child(chest3)


## Chapter 11 is the scene in the Coordinator's empty office. Same pattern as W1's _chancellor_gone; read when the map is built.
func _coordinator_gone() -> bool:
	var gs = get_node_or_null("/root/GameState")
	return gs != null and gs.is_story_flag_set("chapter11_complete")


func _setup_npcs() -> void:
	# Neighborhood Dad (BBQ tips / gameplay hints)
	var dad = _create_npc("Neighborhood Dad", "villager", Vector2(9 * TILE_SIZE,14 * TILE_SIZE), [
		"Hey there, sport! You look like you could use some LIFE ADVICE.",
		"Always grill on medium heat. Never rush the char.",
		"Same applies to leveling up, by the way.",
		"Slow and steady. Unless you've got AUTOBATTLE running.",
		"Then honestly? Just let it rip.",
		"*flips imaginary burger*"
	])
	npcs.add_child(dad)

	# Mail Carrier (gossip / rumors) — ALSO world2_relocated's giver + the
	# forms_in_triplicate turn-in (quest data npc_id mail_carrier_w2). Her
	# route sees everything; QuestSystem owns her dialogue when quest
	# business exists, these lines are the idle fallback.
	var _reg_on_the_coordinator := "The Coordinator's mailbox is full, by the way. Nobody's emptying it." if _coordinator_gone() else "Nobody files about that one. You met the Coordinator yet?"
	var mailman = _create_npc("Mail Carrier Reg", "guard", Vector2(21 * TILE_SIZE,6 * TILE_SIZE), [
		"Mail call! Uh... none for you, actually.",
		"But I heard some things on my route today.",
		"Old Mrs. Petrov says the storm drains out southwest started HUMMING.",
		"The Hendersons got a new car. Very suspicious.",
		"And someone filed a complaint about reality 'feeling off'.",
		"Appliances going rogue. Kids not missing, exactly. Relocated.",
		_reg_on_the_coordinator,
		"Probably nothing. Here's a coupon."
	])
	mailman.npc_id = "mail_carrier_w2"
	npcs.add_child(mailman)

	# Kid on Bike (weird stuff / comedy)
	var kid = _create_npc("Tyler on Bike", "villager", Vector2(15 * TILE_SIZE,11 * TILE_SIZE), [
		"WHOOOOOAAA—",
		"*skids to stop*",
		"Dude. DUDE. There's something in the storm drain.",
		"It blinks at me every Tuesday.",
		"I've been documenting it in a notebook.",
		"Cool cosplay, by the way. What convention?",
		"...Wait. You're not in costume.",
		"Anyway, gotta go. Mom said dinner's at 6. BYE."
	])
	kid.sprite_archetype = "young_man"  ## pinned: the name-hash pair drew the other sex
	npcs.add_child(kid)

	# Surplus Ray — the last unrecovered voice from world2_maple_heights_npcs, a cutscene with no
	# caller. Every other speaker in it turned out to be a live NPC under a new name; this one had no
	# roster entry at all, so recovering the beat meant authoring the character rather than
	# re-speakering. He sells medieval surplus off a folding table beside the HOA-approved Mart, and
	# Mail Carrier Reg already NAMES the Coordinator; Ray is the first to say they are coming for you.
	var _ray_pre := [
		"Everything's half off. We got a huge shipment in from... I don't know, the warehouse?",
		"It just shows up. You want to know where it comes from? So do I. I just ring them up.",
		"The potions work. They're the only things that do.",
		"The weapons are decorative. I am legally required to say that.",
		"You're from the other side of the portal, aren't you. Don't worry about it.",
		"People come through sometimes. You get used to it.",
		"The HOA keeps tabs on everything. The Coordinator will find you within the day. Stock up first.",
	]
	var _ray_after_coordinator := [
		"Everything's still half off. Nobody's sent a new price list since the Coordinator's office went dark.",
		"The trucks still show up, though. I asked the driver who signs for them now. He'd been hoping I knew.",
		"The HOA mailed out a survey. One question: 'How are you?' No scale. I've been stuck on it all morning.",
		"The potions still work. The weapons are still decorative. I still have to say that. I checked.",
	]
	var surplus = _create_npc("Surplus Ray", "villager", Vector2(11 * TILE_SIZE,10 * TILE_SIZE), _ray_after_coordinator if _coordinator_gone() else _ray_pre)
	surplus.npc_id = "surplus_ray_w2"
	surplus.sprite_archetype = "young_man"  ## pinned: the name-hash pair drew the other sex
	npcs.add_child(surplus)

	# The one Oak Street voice with no equivalent anywhere — a W2 echo of Phil the Lost.
	var crossing = _create_npc("Crossing Guard", "guard", Vector2(13 * TILE_SIZE,11 * TILE_SIZE), [
		"Halt. No crossing without the signal.",
		"The absence of visible traffic does not indicate the absence of traffic.",
		"This intersection has been incident-free for a very long time. I intend to keep it that way.",
		"I have been here a long while. I don't know where I was before.",
		"It feels like longer than the neighborhood has been here. I don't dwell on it.",
		"...You may cross. Carefully."
	])
	npcs.add_child(crossing)

	# Retired Teacher (lore about how the world changed)
	var teacher = _create_npc("Ms. Finch", "elder", Vector2(6 * TILE_SIZE,11 * TILE_SIZE), [
		"Ah, a young traveler. Sit down. I used to teach history.",
		"Not the history in your textbooks — the REAL history.",
		"This neighborhood wasn't always... suburban.",
		"Something shifted. The aesthetics changed overnight.",
		"One morning: cobblestones and swords. Next: cul-de-sacs and minivans.",
		"I'm retired now. I don't ask questions anymore."
	])
	npcs.add_child(teacher)

	# Dog Walker (comedy relief)
	var dogwalker = _create_npc("Doug & Pretzel", "villager", Vector2(19 * TILE_SIZE,14 * TILE_SIZE), [
		"Oh, don't mind Pretzel. He barks at adventurers.",
		"*BORK BORK BORK*",
		"He once defeated a Level 12 Goblin by sitting on it.",
		"We didn't plan that. It just happened.",
		"Anyway, he gets three walks a day and is probably stronger than you.",
		"*tail wagging intensifies*"
	])
	npcs.add_child(dogwalker)

	# === W2 SIDE-QUEST CAST (QuestSystem owns dialogue when business exists) ===

	# Gerald — acceptable_variance giver, defending one wildflower from the HOA.
	# (He and the flower were inside the Suburban Mart block pre-2026-07-11 —
	# the giver was unreachable and the emitter sprite invisible. Now on the
	# garden row fronting the south houses.)
	var gerald = _create_npc("Gerald", "villager", Vector2(10 * TILE_SIZE,15 * TILE_SIZE), [
		"That flower is NOT a violation. It was here first.",
	])
	gerald.npc_id = "gerald_w2"
	npcs.add_child(gerald)

	# The wildflower itself — variance step-2 examine emitter, mid-lawn.
	var FlowerScript = load("res://src/exploration/WildflowerPatch.gd")
	if FlowerScript:
		var flower = FlowerScript.new()
		flower.position = Vector2(13 * TILE_SIZE,15 * TILE_SIZE)
		npcs.add_child(flower)

	# Mrs. Pemberton — front porch next door; watching since before the HOA.
	var pemberton = _create_npc("Mrs. Pemberton", "elder", Vector2(15 * TILE_SIZE,7 * TILE_SIZE), [
		"That flower was there before the houses. This was all a field.",
		"Gerald's lawn is built on top of the field. The flower knows that.",
		"It keeps trying to remind the ground what the ground used to be.",
	])
	pemberton.npc_id = "mrs_pemberton_w2"
	npcs.add_child(pemberton)

	# Retired Surveyor — Birch Court; configuration_pending step-3 target.
	# He measured this neighborhood when it was a field. Twice.
	var surveyor = _create_npc("Retired Surveyor", "elder", Vector2(10 * TILE_SIZE,12 * TILE_SIZE), [
		"I surveyed this whole tract in '61. Then again in '84.",
		"The numbers didn't match. Nobody wanted to hear that then either.",
	])
	surveyor.npc_id = "retired_surveyor_w2"
	npcs.add_child(surveyor)

	# The carrier's missing package — fine_print step-2 path A, a neighbor's
	# yard where a mailbox has stopped accepting the concept of routes.
	var PackageScript = load("res://src/exploration/MissingPackage.gd")
	if PackageScript:
		var pkg = PackageScript.new()
		pkg.position = Vector2(10 * TILE_SIZE,17 * TILE_SIZE)
		npcs.add_child(pkg)

	# Service alley behind the Community Center — fine_print's Rogue gap.
	var AlleyScript = load("res://src/exploration/CivicBackDoor.gd")
	if AlleyScript:
		var alley = AlleyScript.new()
		alley.position = Vector2(14 * TILE_SIZE,17 * TILE_SIZE)
		npcs.add_child(alley)

	# Basement Developer — wrong_blue step 3; rarely surfaces.
	var developer = _create_npc("Basement Developer", "villager", Vector2(7 * TILE_SIZE,16 * TILE_SIZE), [
		"I don't come up much. The light out here is... configured wrong.",
	])
	developer.npc_id = "basement_developer_w2"
	npcs.add_child(developer)

	# Casper — wrong_blue giver; only home after the Annex rescue.
	var gs = get_node_or_null("/root/GameState")
	if gs and gs.has_method("is_story_flag_set") and gs.is_story_flag_set("quest_world2_relocated_complete"):
		var casper = _create_npc("Casper", "child", Vector2(17 * TILE_SIZE,10 * TILE_SIZE), [
			"I'm home now. I keep looking at the sky though.",
			"It's the wrong blue. It's been the wrong blue since Tuesday.",
		])
		casper.npc_id = "casper_kid"
		npcs.add_child(casper)

	_place_masterites()


## W2's Arbiter and Curator, as real fights. Until now GameLoop auto-set both defeat flags the
## instant the preceding cutscene ended -- its own comment called the battles "off-screen
## narrative beats" because nothing triggered them -- so two authored Masterites, their intros
## and their defeat scenes were unreachable. Same MasteriteEncounter the four W1 Masterites use;
## each names the cutscene_flag_* its world's gates were already waiting for.
func _place_masterites() -> void:
	var MasteriteScript = load("res://src/exploration/MasteriteEncounter.gd")
	if MasteriteScript == null:
		return

	## ON THE MAIN EAST-WEST PATH, not tucked beside the Annex its intro scene is set in: with the
	## auto-set gone, chapter5 waits on this defeat, so a player who never walks into the corner
	## would stall. Row 11 is the path every crossing of this village uses.
	var arbiter = MasteriteScript.new()
	arbiter.archetype = "arbiter"
	arbiter.monster_id = "masterite_arbiter_suburban"
	arbiter.defeat_flag_name = "cutscene_flag_arbiter_suburban_defeated"
	arbiter.prereq_flag = "cutscene_flag_arbiter_suburban_intro_complete"
	arbiter.display_name = "Arbiter of the Grade"
	## NO cutscene_id, DELIBERATELY. world2_arbiter_intro writes
	## cutscene_flag_arbiter_suburban_intro_complete, which is the flag world2_chapter4 is gated on
	## NOT having -- so wiring that scene lets it cancel chapter4 permanently. ChapterTitles already
	## names chapter4 "Arbiter's Appeal": chapter4 IS this boss's intro beat, and the separate scene
	## is a second authoring of it. test_no_scene_cancels_another_scenes_gate_regression declares the
	## pair latent and asks for the choice to be made deliberately; this is the choice.
	arbiter.position = Vector2(20 * TILE_SIZE,11 * TILE_SIZE)
	npcs.add_child(arbiter)

	## Out in the neighbourhood, which is where its own scenes are set.
	var curator = MasteriteScript.new()
	curator.archetype = "curator"
	curator.monster_id = "masterite_curator_suburban"
	curator.defeat_flag_name = "cutscene_flag_curator_suburban_defeated"
	curator.prereq_flag = "cutscene_flag_world2_chapter5_complete"
	curator.display_name = "Curator of the Budget"
	curator.cutscene_id = "world2_curator_intro"
	curator.position = Vector2(21 * TILE_SIZE,16 * TILE_SIZE)
	npcs.add_child(curator)

	## W2's fourth. Tempo of the Rush Hour is level 10 -- the Warden's level, which is why it sits this
	## early -- and world2_fragment_tempo waits on its defeat. Row 7 is the sidewalk the north half is
	## crossed on; its own intro scene had no dispatcher until this placement.
	var tempo = MasteriteScript.new()
	tempo.archetype = "tempo"
	tempo.monster_id = "masterite_tempo_suburban"
	tempo.defeat_flag_name = "cutscene_flag_tempo_suburban_defeated"
	tempo.prereq_flag = "cutscene_flag_world2_chapter3_complete"
	tempo.display_name = "Tempo of the Rush Hour"
	tempo.cutscene_id = "world2_tempo_intro"
	tempo.position = Vector2(11 * TILE_SIZE,7 * TILE_SIZE)
	npcs.add_child(tempo)


## Ambient walkers: their lines are derived from this map's ground (BaseVillage._walker_runs).
func _get_ambient_walkers() -> Array:
	return [
		{"name": "Power-Walker Deb", "archetype": "noblewoman", "line": "Two laps around the cul-de-sac! Ten thousand steps! Shoes from the catalog!"},
		{"name": "Paper Route Kenny", "archetype": "child", "line": "Gotta finish before the dog wakes up. The dog always wakes up."},
		{"name": "Lawn Guy Randy", "archetype": "farmer", "line": "Mowed it Tuesday. It's Thursday. It knows."},
	]
