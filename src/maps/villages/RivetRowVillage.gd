extends BaseVillage
class_name RivetRowVillageScene

const IndustrialTileGeneratorScript = preload("res://src/exploration/IndustrialTileGenerator.gd")

## RivetRowVillage - Workers' settlement on factory outskirts
## Features: Workers' Barracks, Company Store, canteen, smokestacks, graffiti wall

const VillageInnScript = preload("res://src/exploration/VillageInn.gd")
const VillageShopScript = preload("res://src/exploration/VillageShop.gd")
const TreasureChestScript = preload("res://src/exploration/TreasureChest.gd")
const VillageElevatorScript = preload("res://src/exploration/VillageElevator.gd")

## Map dimensions
const MAP_WIDTH: int = 26
const MAP_HEIGHT: int = 20


## ---- BaseVillage hooks ----

func _get_ground_art_tile_letters() -> String:
	return "WV"


func _get_area_id() -> String:
	return "rivet_row_village"


func _get_village_display_name() -> String:
	return "Rivet Row"


func _get_music_area_id() -> String:
	return "rivet_row_village"


func _get_map_pixel_size() -> Vector2i:
	return Vector2i(MAP_WIDTH * TILE_SIZE, MAP_HEIGHT * TILE_SIZE)


func _get_save_point_position() -> Vector2:
	# 2026-09-06: (12,8) sat inside the VVVVVVV chemical-barrel block — unreachable; moved clear.
	# (17,8) was Factory Kid Pell's own tile, so he stood on the crystal; two cells east is open floor.
	return Vector2(19 * TILE_SIZE,8 * TILE_SIZE)


func _get_player_spawn_fallback() -> Vector2:
	return Vector2(416, 384)


func _generate_map() -> void:
	# Rivet Row layout: industrial workers' settlement
	# W = perimeter wall, . = floor (concrete), d = village dirt (yard)
	# I = inn (barracks), G = general store (company store), C = canteen
	# V = lava channel (industrial runoff), X = exit
	# Each row is exactly MAP_WIDTH (22) characters
	var map_data: Array[String] = [
		"WWWWWWWWWWWWWWWWWWWWWWWWWW",
		"W........................W",
		"W............//..........W",
		"W........................W",
		"W...III..ddd..GGG........W",
		"W...III..ddd..GGG........W",
		"W...III..ddd..GGG........W",
		"W........................W",
		"W......VVVVVVV...........W",
		"W......VVVVVVV...........W",
		"W........................W",
		"W...CCC..................W",
		"W...CCC..................W",
		"W...CCC..................W",
		"W........................W",
		"W.........XXXXXX.........W",
		"W.........XXXXXX.........W",
		"W........................W",
		"W........................W",
		"WWWWWWWWWWWWWWWWWWWWWWWWWW",
	]
	# Elevation (CrossCode pass, 2026-09-06): tier 1 is row 1, the loading-dock platform; tier 0 is row 2 on (row2 is the mostly-blocked boundary, matching row0/row1's digit avoids a spurious north lip); the '/' pair at row1's south edge (row2) is the forklift ramp.
	var height_data: Array[String] = [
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
			var atlas_coords = _atlas_for(tile_type, Vector2i(x, y))
			tile_map.set_cell(Vector2i(x, y), 0, atlas_coords)

			if char == "X" and not spawn_points.has("exit"):
				spawn_points["exit"] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)

	_build_derived_layers(map_data, height_data)

	spawn_points["entrance"] = Vector2(13 * TILE_SIZE,12 * TILE_SIZE)
	spawn_points["default"] = spawn_points["entrance"]
	spawn_points["rivet_row_entrance"] = spawn_points["entrance"]
	spawn_points["dock_tier"] = Vector2(15 * TILE_SIZE + TILE_SIZE / 2, 1 * TILE_SIZE + TILE_SIZE / 2)


## W4 paints with its own world's generator — CrossCode phase 4
func _get_tile_generator() -> Node:
	return IndustrialTileGeneratorScript.new()


func _get_fringe_ground_types() -> Array:
	return []


## Dock cliffs read as poured-concrete platform sides with a hazard-striped edge, not rock.
func _get_cliff_palette() -> Dictionary:
	return {
		"face_dark": Color(0.17, 0.17, 0.18), "face_mid": Color(0.40, 0.40, 0.42), "face_light": Color(0.60, 0.60, 0.62),
		"lip": Color(0.72, 0.36, 0.16), "lip_shadow": Color(0.12, 0.10, 0.09, 0.85),
		"stair_tread": Color(0.55, 0.30, 0.14), "stair_riser": Color(0.26, 0.26, 0.26),
	}


func _char_to_tile_type(char: String) -> int:
	match char:
		"W": return IndustrialTileGeneratorScript.TileType.BRICK_WALL
		"V": return IndustrialTileGeneratorScript.TileType.CHEMICAL_BARREL
		"d": return IndustrialTileGeneratorScript.TileType.FACTORY_FLOOR
		"X": return IndustrialTileGeneratorScript.TileType.IRON_GRATING
		"I": return TileGeneratorScript.TileType.WALL  # inn (barracks)
		"G": return TileGeneratorScript.TileType.WALL  # general store
		"C": return TileGeneratorScript.TileType.WALL  # canteen
		_: return IndustrialTileGeneratorScript.TileType.FACTORY_FLOOR


func _setup_transitions() -> void:
	var exit_trans = AreaTransitionScript.new()
	exit_trans.name = "Exit"
	exit_trans.target_map = "industrial_overworld"
	exit_trans.target_spawn = "rivet_row_entrance"
	exit_trans.require_interaction = false
	exit_trans.position = spawn_points.get("exit", Vector2(416, 512))
	_setup_transition_collision(exit_trans, Vector2(TILE_SIZE * 6, TILE_SIZE))
	exit_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(exit_trans)


func _setup_buildings() -> void:
	# === WORKERS' BARRACKS (Inn) ===
	var inn = VillageInnScript.new()
	inn.inn_name = "Workers' Barracks"
	inn.position = Vector2(4.5 * TILE_SIZE,5 * TILE_SIZE)
	buildings.add_child(inn)

	# === COMPANY STORE (Item Shop) ===
	var store = VillageShopScript.new()
	store.shop_name = "Company Store"
	store.shop_type = VillageShopScript.ShopType.ITEM
	store.keeper_name = "Overseer Brack"
	store.position = Vector2(14.5 * TILE_SIZE,5 * TILE_SIZE)
	buildings.add_child(store)

	# === SHOP FLOOR FORGE (Equipment) ===
	var forge = VillageShopScript.new()
	forge.shop_name = "Shop Floor Forge"
	forge.shop_type = VillageShopScript.ShopType.BLACKSMITH
	forge.keeper_name = "Mag"
	forge.position = Vector2(14.5 * TILE_SIZE,10 * TILE_SIZE)
	buildings.add_child(forge)

	# === BOILERMAN'S APOTHECARY (Magic) ===
	var magic = VillageShopScript.new()
	magic.shop_name = "Boilerman's Apothecary"
	magic.shop_type = VillageShopScript.ShopType.BLACK_MAGIC
	magic.keeper_name = "Slag"
	magic.position = Vector2(8 * TILE_SIZE,10 * TILE_SIZE)
	buildings.add_child(magic)

	# === UNION HALL DOOR ===
	# Steward Vetch keeps the strike ledgers. Foreshadows the
	# Assembly Core dungeon AND the warden_industrial boss.
	spawn_points["union_hall_exit"] = Vector2(9 * TILE_SIZE,13 * TILE_SIZE)
	_add_interior_door("UnionHallDoor", "rivet_row_union_hall", "Enter Union Hall", Vector2(9 * TILE_SIZE,12 * TILE_SIZE))
	# === INCIDENT BOARD DOOR ===
	# South face of the GGG building (cols 12-14, rows 2-4) — the safety office.
	spawn_points["incident_exit"] = Vector2(15 * TILE_SIZE,7.5 * TILE_SIZE)
	_add_interior_door("IncidentBoardDoor", "rivet_row_incident_board", "Enter Incident Board", Vector2(15 * TILE_SIZE,6.5 * TILE_SIZE))
	_add_tunnels_hatch()

	# === FREIGHT ELEVATOR === hauls pallets (and the player) up to the dock tier, alongside the ramp at row2.
	# armor_clank was a medieval plate-armour SALUTE (its W1 warden cue); this is a W4 pallet lift.
	var freight_lift = VillageElevatorScript.create(VillageElevatorScript.Style.HAZARD,
		Vector2(18 * TILE_SIZE,3 * TILE_SIZE), Vector2(18 * TILE_SIZE,1 * TILE_SIZE), "freight_lift")
	freight_lift.name = "FreightElevator"
	buildings.add_child(freight_lift)

	# === DOCK DRESSING === crate + barrel on the platform, clear of the ramp (cols12-13) and lift (col18)
	# Row 1 is the upper ledge and it is ONE tile tall, so a prop there is a wall across it
	_add_prop(VillagePropScript.Kind.CRATE, Vector2i(10, 2))
	_add_prop(VillagePropScript.Kind.BARREL, Vector2i(20, 2))
	## LAST, so it defers to every building above. Rusted and galvanised sheet.
	_spawn_house_facades(["I", "G", "C"], [Color(0.50, 0.30, 0.20), Color(0.40, 0.42, 0.44)], "corrugated")


func _setup_treasures() -> void:
	# Contraband stash behind the barracks
	var chest1 = TreasureChestScript.new()
	chest1.chest_id = "rivet_row_chest_1"
	chest1.contents_type = "item"
	chest1.contents_id = "potion"
	chest1.contents_amount = 2
	chest1.position = Vector2(3.5 * TILE_SIZE,3.5 * TILE_SIZE)
	treasures.add_child(chest1)

	# Union dues hidden under canteen floorboard
	var chest2 = TreasureChestScript.new()
	chest2.chest_id = "rivet_row_chest_2"
	chest2.contents_type = "gold"
	chest2.gold_amount = 80
	chest2.position = Vector2(3.5 * TILE_SIZE,13 * TILE_SIZE)
	treasures.add_child(chest2)


	# The catwalk runs the whole length of the row and ends in someone's stash
	var ledge_chest = TreasureChestScript.new()
	ledge_chest.chest_id = "rivet_row_chest_3"
	ledge_chest.contents_type = "gold"
	ledge_chest.gold_amount = 350
	ledge_chest.position = Vector2(2 * TILE_SIZE,1 * TILE_SIZE)
	treasures.add_child(ledge_chest)

func _setup_npcs() -> void:
	# Shift Foreman (work-related hints)
	var foreman = _create_npc("Shift Foreman Grix", "guard", Vector2(10 * TILE_SIZE,5 * TILE_SIZE), [
		"Shift starts when the whistle blows. No excuses.",
		"We run three shifts here: early, late, and 'extended late'.",
		"Management calls it 'optimization.' I call it Tuesday.",
		"If your HP drops below twenty-five percent, REST. That's an ORDER.",
		"A dead worker is an inefficient worker. And inefficiency is UNACCEPTABLE."
	])
	foreman.npc_id = "foreman_w4"
	npcs.add_child(foreman)

	# Union Rep (subversive)
	var union_rep = _create_npc("Union Rep Voss", "villager", Vector2(19 * TILE_SIZE,11 * TILE_SIZE), [
		"*whispers* Keep your voice down.",
		"The foreman tracks output. Every action you take is LOGGED.",
		"They called it 'optimization gone wrong' — I call it working as designed.",
		"They automate us. We automate back. Fair is fair.",
		"If you find out how to edit the shift log... come find me.",
		"I'll make it worth your while."
	])
	union_rep.npc_id = "union_rep_w4"
	npcs.add_child(union_rep)

	# Canteen Cook (heals party, humor)
	var cook = _create_npc("Canteen Cook Murl", "villager", Vector2(5 * TILE_SIZE,14 * TILE_SIZE), [
		"Welcome to the canteen! Today's special is Mystery Stew.",
		"Yesterday's special was also Mystery Stew.",
		"Every day is Mystery Stew. We haven't solved the mystery yet.",
		"...Actually, eat up. Your whole party looks terrible.",
		"*the stew restores the party's spirits, if not their dignity*"
	])
	npcs.add_child(cook)

	# Factory Kid (aspirational)
	var kid = _create_npc("Factory Kid Pell", "villager", Vector2(17 * TILE_SIZE,8 * TILE_SIZE), [
		"I'm gonna be Employee of the Month someday!",
		"I swept the east corridor TWICE yesterday.",
		"The quota is once. I am TWICE the worker.",
		"Management gave me a certificate. It said 'satisfactory.'",
		"...I'm going to frame it."
	])
	kid.sprite_archetype = "child"
	npcs.add_child(kid)

	# Dorrit — giver for world4_form_exception_alpha. Counts her own words; twelve is quota.
	var dorrit = _create_npc("Dorrit", "villager", Vector2(14 * TILE_SIZE,10 * TILE_SIZE), [
		"Twelve words is optimal. I'm already over.",
		"The line runs. I watch it run. That's the role now.",
		"I asked a question last spring. They scheduled me for training.",
		"After training, twelve words felt like plenty. That lasted four months.",
		"The questions come back. The Director's recalibration doesn't hold perfectly.",
		"There are always deviations. I'm one. You're a bigger one."
	])
	dorrit.npc_id = "dorrit_w4"
	npcs.add_child(dorrit)

	# Madame Orrery — giver for world4_deviation_report. Same merchant, W4 consulting office.
	# (8,12) was the Union Hall door's press zone, under its gate; one cell west, same row.
	var orrery = _create_npc("Madame Orrery", "mysterious", Vector2(8 * TILE_SIZE,11 * TILE_SIZE), [
		"Close the door. Doors are the last technology in this building that still works for the occupant.",
		"I sold goods across worlds. Here they gave me a title and an office and called it a promotion.",
		"'Consultant.' It means they file what I write and never read it.",
		"So I write in their format. Forty pages, correct headers, findings section.",
		"Camouflage is just knowing what a thing is WORTH to the person holding it.",
		"You have the look of someone who travels between worlds. I'm documenting that."
	])
	orrery.sprite_archetype = "traveler"  # the travelling merchant keeps her look; plain "mysterious" is the hooded figure
	# Re-enabled: union_rep_w4 now answers to Voss, so deviation_report step 2 can complete.
	orrery.npc_id = "madame_orrery_w4"
	npcs.add_child(orrery)

	# Graffiti Wall (interactable object)
	var graffiti = _create_npc("Graffiti Wall", "villager", Vector2(21 * TILE_SIZE,4 * TILE_SIZE), [
		"Scrawled on the wall:",
		"'AUTOMATE THE FOREMAN'",
		"'QUOTA IS A LIE'",
		"'THE CAVE DOESN'T LOG YOUR HOURS'",
		"'EMPLOYEE OF THE MONTH IS RIGGED — ASK VOSS'",
		"Someone has drawn a surprisingly accurate map of the overworld. In crayon."
	])
	graffiti.is_object = true  ## an object, not a person
	graffiti.object_art = "res://assets/sprites/objects/graffiti_wall.png"
	npcs.add_child(graffiti)

	_setup_quest_points()
	_place_masterites()


## words_per_conversation step 3 — Form 99-Theta, filed at the complaints window in the east yard.
## Sited away from Voss (19,11) and the graffiti (21,4) so the filing is a trip, not a second click.
func _setup_quest_points() -> void:
	var ExamineScript = load("res://src/exploration/QuestExaminePoint.gd")
	if ExamineScript == null:
		return
	var window = ExamineScript.new()
	window.quest_id = "world4_words_per_conversation"
	window.flag = "quest_world4_words_per_conversation_petition_submitted"
	window.indicator_verb = "File Form 99-Theta"
	window.examine_text = "Form 99-Theta: EMPLOYEE EXPRESSION REQUEST. Forty pages. Twelve are relevant. Twenty-eight are the same page, reprinted, asking whether you are certain. You are. You write it twelve words at a time, the way he taught you, and the tray accepts it without comment."
	window.idle_text = "A filing window, shuttered at the bottom, with a tray worn smooth by forms."
	window.position = Vector2(23 * TILE_SIZE, 8 * TILE_SIZE)
	npcs.add_child(window)


## W4's three village Masterites. The Assembly Core already fights warden_industrial; these are the other
## three this world was designed for, and each writes the flag its fragment reveal waits on
## (world3_fragment_arbiter/curator/tempo -- those filenames run one world behind the theme).
## Their intros were authored with zero dispatchers; these fights are their first callers.
func _place_masterites() -> void:
	var MasteriteScript = load("res://src/exploration/MasteriteEncounter.gd")
	if MasteriteScript == null:
		return

	## Row 10 is the corridor north out of the entrance: the barrel bank closes cols 7-13 above it.
	var tempo = MasteriteScript.new()
	tempo.archetype = "tempo"
	tempo.monster_id = "masterite_tempo_industrial"
	tempo.defeat_flag_name = "cutscene_flag_tempo_industrial_defeated"
	tempo.prereq_flag = "cutscene_flag_world4_chapter1_complete"
	tempo.display_name = "Tempo of the Shift"
	tempo.cutscene_id = "world3_tempo_intro"
	tempo.position = Vector2(11 * TILE_SIZE,10 * TILE_SIZE)
	npcs.add_child(tempo)

	## The east yard on row 7, clear of Pell (17,8) and the graffiti wall (21,4).
	var arbiter = MasteriteScript.new()
	arbiter.archetype = "arbiter"
	arbiter.monster_id = "masterite_arbiter_industrial"
	arbiter.defeat_flag_name = "cutscene_flag_arbiter_industrial_defeated"
	arbiter.prereq_flag = "cutscene_flag_world4_chapter2_complete"
	arbiter.display_name = "Arbiter of Efficiency"
	arbiter.cutscene_id = "world3_arbiter_intro"
	# (19,7) was one cell off the save crystal, so the 2x2 trigger covered it.
	arbiter.position = Vector2(19 * TILE_SIZE,5 * TILE_SIZE)
	npcs.add_child(arbiter)

	## The north strip on row 3, the approach to the barracks and the loading floor.
	var curator = MasteriteScript.new()
	curator.archetype = "curator"
	curator.monster_id = "masterite_curator_industrial"
	curator.defeat_flag_name = "cutscene_flag_curator_industrial_defeated"
	curator.prereq_flag = "cutscene_flag_world4_chapter3_complete"
	curator.display_name = "Curator of the Pipeline"
	curator.cutscene_id = "world3_curator_intro"
	curator.position = Vector2(8 * TILE_SIZE,3 * TILE_SIZE)
	npcs.add_child(curator)


## Ambient walkers: their lines are derived from this map's ground (BaseVillage._walker_runs).
func _get_ambient_walkers() -> Array:
	return [
		{"name": "Night-Shift Ola", "archetype": "young_woman", "line": "Clocked out at dawn. Clocked in at dawn. Same dawn? Hard to say anymore."},
		{"name": "Rivet Counter Hobb", "archetype": "old_man", "line": "Four million and twelve. Four million and thirteen. Don't talk to me."},
		{"name": "Lunch-Pail Tess", "archetype": "child", "line": "Bringing Dad his lunch. It's a sandwich. It's always a sandwich."},
	]


## The pre-factory tunnels: world3_orrery's key opens this hatch, which "otherwise has no apparent function".
const TUNNELS_HATCH_POS := Vector2(22 * TILE_SIZE, 17 * TILE_SIZE)


func _add_tunnels_hatch(party: Variant = null) -> void:
	spawn_points["from_tunnels"] = Vector2(22 * TILE_SIZE, 18 * TILE_SIZE)  # inside the hatch's press box, one row south of it
	if RivetRowTunnelsScene.party_holds_a_key(party if party is Array else _current_party()):
		_add_interior_door("TunnelsHatch", "rivet_row_tunnels", "Enter Tunnels", TUNNELS_HATCH_POS)
		return
	var hatch := ReadableProp.new()
	hatch.name = "TunnelsHatch"
	hatch.position = TUNNELS_HATCH_POS + Vector2(0, TILE_SIZE * 0.5)
	hatch.setup("Maintenance Hatch", func(): return ["A maintenance hatch, older than the factory around it. The lock takes no key anyone here has ever been issued."])
	buildings.add_child(hatch)


func _current_party() -> Array:
	var gl = get_tree().root.get_node_or_null("GameLoop") if is_inside_tree() else null
	return gl.party if gl != null and "party" in gl else []
