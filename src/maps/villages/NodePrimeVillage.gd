extends BaseVillage
class_name NodePrimeVillageScene

const FuturisticTileGeneratorScript = preload("res://src/exploration/FuturisticTileGenerator.gd")

## NodePrimeVillage - Digital rest stop / data hub in the futuristic overworld
## Features: Sleep.exe (inn), Cache Store (magic shop), holographic signs, geometric architecture

const VillageInnScript = preload("res://src/exploration/VillageInn.gd")
const VillageShopScript = preload("res://src/exploration/VillageShop.gd")
const TreasureChestScript = preload("res://src/exploration/TreasureChest.gd")
const VillageElevatorScript = preload("res://src/exploration/VillageElevator.gd")

## Map dimensions
const MAP_WIDTH: int = 24
const MAP_HEIGHT: int = 22


## Drawn building art per block, keyed by the block's top-left cell (manifest building_art, T1).
const BUILDING_ART := {
	Vector2i(4, 4): "nodeprime_inn",
	Vector2i(11, 4): "nodeprime_cache",
}


## ---- BaseVillage hooks ----

func _get_ground_art_tile_letters() -> String:
	return "WFc"


func _get_area_id() -> String:
	return "node_prime_village"


func _get_village_display_name() -> String:
	return "Node Prime"


func _get_music_area_id() -> String:
	return "node_prime_village"


func _get_map_pixel_size() -> Vector2i:
	return Vector2i(MAP_WIDTH * TILE_SIZE, MAP_HEIGHT * TILE_SIZE)


## ⛔ WAS (10,10), WHERE the terminal examine lost four cells to the crystal and the Daemon Lounge DOOR lost one. Interaction is nearest-by-anchor and SAVE_RADIUS is 48 px — 1.5
## cells — so a crystal contests presses well beyond its own tile. Smallest move that resolves
## correctly in BOTH directions under the real probe, out of candidates ordered by distance.
func _get_save_point_position() -> Vector2:
	return Vector2(10 * TILE_SIZE, 12 * TILE_SIZE)


func _get_player_spawn_fallback() -> Vector2:
	return Vector2(384, 384)


func _generate_map() -> void:
	# Node Prime layout: clean geometric digital architecture
	# W = wall, . = floor (polished), p = path (grid lines)
	# I = inn (Sleep.exe), C = cache store, F = firewall barrier (wall)
	# X = exit
	# c = coolant channel (walkable floor grate, blue mist) — from the firewall and the
	#     cache store to the south trunk and up the east riser
	# NOT "W = water": W was declared TWICE in this legend, as wall and as coolant, and
	# the second never reached the map. FuturisticTileGenerator has had COOLING_VENT all along.
	# Each row is exactly MAP_WIDTH (24) characters
	var map_data: Array[String] = [
		"WWWWWWWWWWWWWWWWWWWWWWWW",
		"W..........ccc......c..W",
		"W.........^^...........W",
		"W...................c..W",
		"W...III....CCC......c..W",
		"W...III....CCC......c..W",
		"W...III....CCC......c..W",
		"W...................c..W",
		"W.....pppppppp......c..W",
		"W.....pppppppp......c..W",
		"W.....ccc...........c..W",
		"W..cccccccccccccccccc..W",
		"W....FFFF...........c..W",
		"W....FFFF...........c..W",
		"W....FFFF...........c..W",
		"W......................W",
		"W......................W",
		"W........XXXXXX........W",
		"W........XXXXXX........W",
		"W......................W",
		"W......................W",
		"WWWWWWWWWWWWWWWWWWWWWWWW",
	]
	# Elevation (CrossCode pass, 2026-09-06): tier 1 is row 1, the raised data platform; row 0 matches row 1's digit so the outer wall doesn't paint a spurious lip; row 2 on is tier 0, the mostly-blocked boundary except the '^' stair.
	var height_data: Array[String] = [
		"111111111111111111111111",
		"111111111111111111111111",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
		"000000000000000000000000",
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

	spawn_points["entrance"] = Vector2(12 * TILE_SIZE,12 * TILE_SIZE)
	spawn_points["default"] = spawn_points["entrance"]
	spawn_points["node_prime_entrance"] = spawn_points["entrance"]
	spawn_points["data_platform"] = Vector2(15 * TILE_SIZE + TILE_SIZE / 2, 1 * TILE_SIZE + TILE_SIZE / 2)


## W5 paints with its own world's generator — CrossCode phase 4
func _get_tile_generator() -> Node:
	return FuturisticTileGeneratorScript.new()


func _get_fringe_ground_types() -> Array:
	return [FuturisticTileGeneratorScript.TileType.PIXEL_GARDEN]


## Data-platform cliffs read as a dark substrate edge with a neon cyan tint, not rock.
func _get_cliff_palette() -> Dictionary:
	return {
		"face_dark": Color(0.04, 0.05, 0.08), "face_mid": Color(0.09, 0.11, 0.17), "face_light": Color(0.16, 0.20, 0.28),
		"lip": Color(0.25, 0.95, 0.95), "lip_shadow": Color(0.05, 0.20, 0.20, 0.85),
		"stair_tread": Color(0.11, 0.19, 0.23), "stair_riser": Color(0.05, 0.09, 0.11),
	}


func _char_to_tile_type(char: String) -> int:
	match char:
		"W": return FuturisticTileGeneratorScript.TileType.NEON_WALL
		"F": return FuturisticTileGeneratorScript.TileType.NEON_WALL
		"p": return FuturisticTileGeneratorScript.TileType.DATA_HIGHWAY
		"X": return FuturisticTileGeneratorScript.TileType.DATA_HIGHWAY
		"c": return FuturisticTileGeneratorScript.TileType.COOLING_VENT
		"I": return TileGeneratorScript.TileType.WALL  # inn (Sleep.exe)
		"C": return TileGeneratorScript.TileType.WALL  # cache store
		_: return FuturisticTileGeneratorScript.TileType.CIRCUIT_FLOOR


func _setup_transitions() -> void:
	var exit_trans = AreaTransitionScript.new()
	exit_trans.name = "Exit"
	exit_trans.target_map = "futuristic_overworld"
	exit_trans.target_spawn = "node_prime_entrance"
	exit_trans.require_interaction = false
	exit_trans.position = spawn_points.get("exit", Vector2(384, 576))
	_setup_transition_collision(exit_trans, Vector2(TILE_SIZE * 6, TILE_SIZE))
	exit_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(exit_trans)


func _setup_buildings() -> void:
	# === SLEEP.EXE (Inn) ===
	var inn = VillageInnScript.new()
	inn.inn_name = "Sleep.exe"
	inn.position = Vector2(4.5 * TILE_SIZE,5 * TILE_SIZE)
	buildings.add_child(inn)

	# === CACHE STORE (White Magic Shop) ===
	var cache_store = VillageShopScript.new()
	cache_store.shop_name = "Cache Store"
	cache_store.shop_type = VillageShopScript.ShopType.WHITE_MAGIC
	cache_store.keeper_name = "CACHE-1"
		# Moved to the building's face 2026-09-09: the shop sat at the block's CENTRE, which was reachable only while the building rendered as walk-through floor.
	cache_store.position = Vector2(12 * TILE_SIZE,3 * TILE_SIZE)
	buildings.add_child(cache_store)

	# === HEAP (Item Shop) ===
	var heap = VillageShopScript.new()
	heap.shop_name = "Heap Allocator"
	heap.shop_type = VillageShopScript.ShopType.ITEM
	heap.keeper_name = "MALLOC-7"
	heap.position = Vector2(8 * TILE_SIZE,5 * TILE_SIZE)
	buildings.add_child(heap)

	# === KERNEL SMITHY (Equipment) ===
	var smith = VillageShopScript.new()
	smith.shop_name = "Kernel Smithy"
	smith.shop_type = VillageShopScript.ShopType.BLACKSMITH
	smith.keeper_name = "COMPILE-R"
	smith.position = Vector2(16 * TILE_SIZE,5 * TILE_SIZE)
	buildings.add_child(smith)

	# === DAEMON LOUNGE DOOR ===
	# SUDO-1's terminal room. Foreshadows RootProcess (W5) AND
	# NullChamber (W6) — the only W5 interior, so it does double
	# duty.
	spawn_points["daemon_lounge_exit"] = Vector2(8 * TILE_SIZE,11 * TILE_SIZE)
	_add_interior_door("DaemonLoungeDoor", "node_prime_daemon_lounge", "Enter Daemon Lounge", Vector2(8 * TILE_SIZE,10 * TILE_SIZE))
	# === CACHE DOOR ===
	# South face of the CCC building (cols 9-11, rows 2-4) — where the world keeps what it might render again.
	spawn_points["cache_exit"] = Vector2(12 * TILE_SIZE,7.5 * TILE_SIZE)
	_add_interior_door("CacheDoor", "node_prime_cache", "Enter The Cache", Vector2(12 * TILE_SIZE,6.5 * TILE_SIZE))

	# === TELEPORT PAD === neon pad up to the data platform, alongside the row2 access stair.
	var pad = VillageElevatorScript.create(VillageElevatorScript.Style.NEON,
		Vector2(15 * TILE_SIZE,3 * TILE_SIZE), Vector2(15 * TILE_SIZE,1 * TILE_SIZE), "portal_activate")
	pad.name = "DataPlatformPad"
	buildings.add_child(pad)

	# === PLATFORM DRESSING === data crates flanking the stair (cols9-10) and pad (col15)
	# Row 1 is the upper ledge and it is ONE tile tall, so a prop there is a wall across it
	_add_prop(VillagePropScript.Kind.CRATE, Vector2i(7, 2))
	_add_prop(VillagePropScript.Kind.CRATE, Vector2i(17, 2))
	## LAST, so it defers to every building above. Never F, the firewall is a barrier not a building.
	_spawn_building_art(BUILDING_ART)
	_spawn_house_facades(["I", "C"], [Color(0.10, 0.12, 0.20)], "neon")


func _setup_treasures() -> void:
	# Corrupted data packet — unclaimed memory
	var chest1 = TreasureChestScript.new()
	chest1.chest_id = "node_prime_chest_1"
	chest1.contents_type = "item"
	chest1.contents_id = "ether"
	chest1.contents_amount = 2
	chest1.position = Vector2(19 * TILE_SIZE,3.5 * TILE_SIZE)
	treasures.add_child(chest1)

	# Archived gold — old transaction log
	var chest2 = TreasureChestScript.new()
	chest2.chest_id = "node_prime_chest_2"
	chest2.contents_type = "gold"
	chest2.gold_amount = 200
	chest2.position = Vector2(19 * TILE_SIZE,15 * TILE_SIZE)
	treasures.add_child(chest2)


	# Far end of the maintenance ledge, where nobody has any reason to walk
	var ledge_chest = TreasureChestScript.new()
	ledge_chest.chest_id = "node_prime_chest_3"
	ledge_chest.contents_type = "item"
	ledge_chest.contents_id = "hi_ether"
	ledge_chest.contents_amount = 2
	ledge_chest.position = Vector2(2 * TILE_SIZE,1 * TILE_SIZE)
	treasures.add_child(ledge_chest)

## Chapter 5 fades this world to white, then it is still here when you come back. Read when the map is built.
func _world_faded_out() -> bool:
	var gs = get_node_or_null("/root/GameState")
	return gs != null and gs.is_story_flag_set("world5_complete")


func _setup_npcs() -> void:
	var _after_the_white_out := _world_faded_out()
	# System Admin ADMIN-01 (terminal commands)
	var _admin_pre := [
		"> QUERY: purpose_of_visit",
		"> INPUT RECEIVED: adventurer",
		"> STATUS: access_granted",
		"Proceed to designated rest nodes. Unauthorized processes will be terminated.",
		"> NOTE: the optimization layer is watching",
		"> END TRANSMISSION"
	]
	var _admin_post := [
		"> QUERY: purpose_of_visit",
		"> INPUT RECEIVED: came back",
		"> STATUS: access_granted. There was no one to ask, so I granted it.",
		"Unauthorized processes may stay. I am no longer told which ones they are.",
		"> NOTE: the optimization layer is not watching. I checked. Nothing checked back.",
		"> END TRANSMISSION. You can keep talking. It just says that.",
	]
	var admin = _create_npc("ADMIN-01", "guard", Vector2(9 * TILE_SIZE,4 * TILE_SIZE), _admin_post if _after_the_white_out else _admin_pre)
	npcs.add_child(admin)

	# Debugger DEBUG-7 (glitches)
	var _debugger_pre := [
		"Oh good, you can see me. That means the render pass is working.",
		"I've been flagging anomalies in sector nine for three cycles.",
		"Something keeps rewriting the encounter tables.",
		"I call it a 'glitch.' The admin calls it 'intended behavior.'",
		"...The admin is lying.",
		"Also, your HP display flickered on my end. You might want to check that."
	]
	var _debugger_post := [
		"You're still rendering. After everything went white, I wasn't sure anyone would.",
		"Nothing's rewriting the encounter tables any more. I keep refreshing them anyway.",
		"The admin apologized. It came through as a changelog entry. 'Fixed: DEBUG-7 was right.'",
		"Sector nine's clean. I don't know what to do with a clean sector. I gave it a name.",
		"Your HP display's steady, by the way. I checked. I always check.",
	]
	var debugger = _create_npc("DEBUG-7", "villager", Vector2(16 * TILE_SIZE,9 * TILE_SIZE), _debugger_post if _after_the_white_out else _debugger_pre)
	npcs.add_child(debugger)

	# Tourist Program TOURIST.EXE (confused)
	var tourist = _create_npc("TOURIST.EXE", "villager", Vector2(12 * TILE_SIZE,14 * TILE_SIZE), [
		"ERROR: context_mismatch — expected 'scenic overlook', received 'data hub'",
		"I booked a package tour. The brochure said 'breathtaking vistas.'",
		"This is a floor. It is very flat. I am not taking breath.",
		"...Is this the scenic route?",
		"I will leave a review. It will be two stars.",
		"One star for the floor. One star for you. You seem nice."
	])
	npcs.add_child(tourist)

	# Data Archivist (lore keeper)
	var archivist = _create_npc("Data Archivist", "elder", Vector2(5 * TILE_SIZE,11 * TILE_SIZE), [
		"Before the optimization, this place had a name.",
		"A real name. Not a designation.",
		"People lived here. They had routines that were not mandated.",
		"The system said efficiency required... simplification.",
		"I kept the old records. In here.",
		"*taps head* They cannot optimize what they cannot index."
	])
	npcs.add_child(archivist)

	# The Race Condition, two processes at the coolant junction they share: gives world5_mutual_exclusion after chapter 2
	var _pair_gs = get_node_or_null("/root/GameState")
	if _pair_gs and _pair_gs.has_method("is_story_flag_set") and _pair_gs.is_story_flag_set("cutscene_flag_world5_chapter2_complete"):
		_place_race_condition()


	# Firewall Guard (blocks path, future content hint). After world5_termination_condition step 3 the attendant
	# speaks to the answer the party sent the stack (QuestSystem choice `sets`); the original message earns the reply
	# its _wiring_notes authored. Same shape as the W1 dragon villages: lines chosen when the village is built.
	var firewall = _create_npc("Firewall Attendant", "guard", Vector2(5 * TILE_SIZE,15 * TILE_SIZE), _attendant_lines())
	firewall.npc_id = "firewall_attendant_w5"
	npcs.add_child(firewall)
	# The answer is sent mid-conversation; re-pick his lines when the quest moves so the next talk already knows it.
	var _fw_qs = get_node_or_null("/root/QuestSystem")
	if _fw_qs != null:
		_fw_qs.objective_advanced.connect(_refresh_attendant.bind(firewall).unbind(2))
		_fw_qs.quest_state_changed.connect(_refresh_attendant.bind(firewall).unbind(2))
	# The overflow the Firewall Attendant guards without reading: world5_termination_condition step 2
	_add_quest_examine_point("world5_termination_condition", "quest_world5_termination_condition_stack_read", "Read the stack",
		"Frame after frame, one parameter shifting, the same call spells it out: STATUS REPORT. GRAND MECHANISM. ALL FUNCTIONS NOMINAL. AWAITING ACKNOWLEDGEMENT. The first frame is three years old. Nobody ever wrote back.",
		"A stack overflow, still running. Every frame is the same call, retried. Seventeen smaller processes are sheltering in its noise.", Vector2(2.5 * TILE_SIZE, 15.5 * TILE_SIZE))
	_place_orrery()
	_place_masterites()
	_place_memory_leak()


## Orrery_v5, the packet taking the long way round: gives world5_long_way_around (its prereq keeps the W4 step first).
func _place_orrery() -> void:
	var orrery = _create_npc("Orrery_v5", "mysterious", Vector2(17 * TILE_SIZE, 16 * TILE_SIZE), [
		"Transit time: an unreasonable duration. I prefer the scenic route.",
		"Deprecated nodes only. Nobody inspects a road they think is closed."
	])
	orrery.sprite_archetype = "traveler"  # the travelling merchant keeps her look, as in Rivet Row
	orrery.npc_id = "madame_orrery_w5"
	npcs.add_child(orrery)
	# Step 2: the compressed object she carries opens to a compiler's touch; the Mage reads it (no hard gate, per the notes).
	_add_quest_examine_point("world5_long_way_around", "quest_world5_long_way_around_decrypted", "Decrypt the object",
		"Your Mage reads the cipher the way a spell is read, and it gives. The object unfolds into a blueprint, every margin crowded with angular notation.",
		"A compressed data object, humming in an unreasonable number of directions at once.", Vector2(19.5 * TILE_SIZE, 17.5 * TILE_SIZE))



## world5_allocated_never_freed: the stuttering south-west quarter gives it, two examine points trace it, the Cached Memory hears the answer.
func _place_memory_leak() -> void:
	var district = _create_npc("The Stuttering District", "mysterious", Vector2(3 * TILE_SIZE, 19 * TILE_SIZE), [
		"The floor here renders a beat late, then catches up.",
		"A held frame. Another. Somewhere underneath, something is keeping more than it can carry."
	])
	district.npc_id = "memory_leak_district"
	npcs.add_child(district)
	_add_quest_examine_point("world5_allocated_never_freed", "quest_world5_allocated_never_freed_leak_diagnosed", "Trace the stutter",
		"The hitch keeps time with conversation: one held frame each time someone in the district says hello. Under the floor a single call fires once per encounter, and every call keeps what it took.",
		"The floor tiles here arrive a frame after the rest of the street.", Vector2(6.5 * TILE_SIZE, 19.5 * TILE_SIZE))
	_add_quest_examine_point("world5_allocated_never_freed", "quest_world5_allocated_never_freed_origin_found", "Read the process table",
		"remember_all(), version 0.3. One block per encounter, every detail of the interaction, and no free() anywhere in the file. Whoever wrote it meant to keep everything. They never wrote the part where it lets go.",
		"A process table, scrolling. One entry near the bottom has been open since World 1.", Vector2(1.5 * TILE_SIZE, 20.5 * TILE_SIZE))
	var cached = _create_npc("Cached Memory", "mysterious", Vector2(10 * TILE_SIZE, 7 * TILE_SIZE), [
		"I hold what the world might render again.",
		"Lately I have been asked to hold a great deal more than that."
	])
	cached.npc_id = "cached_memory_w5"
	npcs.add_child(cached)


const ATTENDANT_DEFAULT_LINES: Array = [
	"HALT. Access to sector twelve is restricted.",
	"Clearance level required: DELTA.",
	"Your current clearance level: NONE.",
	"When you have acquired sufficient system permissions, return.",
	"...I will be here. I am always here.",
	"I have been here for four hundred cycles. I am fine. Everything is fine."
]
## world5_long_way_around step 3: the notation recognised on delivery (its _wiring_notes), while the quest is still open.
const ATTENDANT_BLUEPRINT_LINES: Array = [
	"This is administrative notation. The Calibrant didn't just build the worlds. They annotated them.",
	"They kept asking why. They kept not answering."
]
## The filing line varies with the overflow: the shelter the seventeen left once it is resolved (_wiring_notes).
const ATTENDANT_FILED_LINE := "I have filed it where the builder does not read. There is one shelf like that. I check it every cycle."
const ATTENDANT_FILED_IN_SHELTER_LINE := "I have filed it in the shelter the seventeen left empty. It fits. I suspect it was always going to."
## After the turn-in the first sighting is over: one past-tense line leads instead.
const ATTENDANT_BLUEPRINT_AFTER_LINE := "The notation you brought me is still on its shelf. It has not answered anything. Neither has the builder."


## The Firewall Attendant's lines: the blueprint beat once delivered, then the answer sent the stack, else the post.
func _attendant_lines() -> Array:
	var answer: Array = _attendant_answer_lines()
	var base: Array = (answer if not answer.is_empty() else ATTENDANT_DEFAULT_LINES).duplicate()
	var gs = get_node_or_null("/root/GameState") if is_inside_tree() else null
	if gs == null or not gs.is_story_flag_set("quest_world5_long_way_around_delivered"):
		return base
	var qs = get_node_or_null("/root/QuestSystem")
	if qs != null and qs.get_state("world5_long_way_around") == "complete":
		return [ATTENDANT_BLUEPRINT_AFTER_LINE] + base
	var resolved: bool = gs.is_story_flag_set("quest_world5_termination_condition_signal_sent")
	return ATTENDANT_BLUEPRINT_LINES + [ATTENDANT_FILED_IN_SHELTER_LINE if resolved else ATTENDANT_FILED_LINE] + base


## The Firewall Attendant's lines for the answer sent the stack (world5_termination_condition `sets`); [] before any answer.
func _attendant_answer_lines() -> Array:
	var _fw_gs = get_node_or_null("/root/GameState") if is_inside_tree() else null
	var _fw_lines: Array = []
	if _fw_gs != null and _fw_gs.is_story_flag_set("quest_world5_termination_condition_sent_original"):
		_fw_lines = [
			"The Mechanism sent me a thank you. In its own notation. I didn't know it could do that.",
			"It took eleven cycles to compose. I watched every one.",
			"The seventeen processes have moved out of the noise. They left a forwarding address. Here. With me.",
			"Access to sector twelve is still restricted. I am telling you that more gently than before."
		]
	elif _fw_gs != null and _fw_gs.is_story_flag_set("quest_world5_termination_condition_sent_terminated"):
		_fw_lines = [
			"Acknowledged. Awaiting next directive. That was the last thing it said.",
			"It is still awaiting. I checked. It will be awaiting for a long time.",
			"The seventeen processes moved out. It is very quiet where the stack was.",
			"I will be here. Someone should be."
		]
	elif _fw_gs != null and _fw_gs.is_story_flag_set("quest_world5_termination_condition_sent_task_complete"):
		_fw_lines = [
			"The stack is gone. Every frame, closed, in order. Nothing left over.",
			"It was a very clean ending. I keep looking at where it was.",
			"The seventeen processes moved out. They did not say where.",
			"Access to sector twelve is restricted. That part, at least, did not change."
		]
	return _fw_lines


func _refresh_attendant(firewall: Node) -> void:
	if not is_instance_valid(firewall):
		return
	firewall.dialogue_lines = _attendant_lines()


## W5's three village Masterites. The Root Process already fights arbiter_futuristic; these are the other
## three, each writing the flag its world5_fragment_* reveal waits on. world4_warden/tempo/curator_intro
## had no dispatcher until these placements.
func _place_masterites() -> void:
	var MasteriteScript = load("res://src/exploration/MasteriteEncounter.gd")
	if MasteriteScript == null:
		return

	## Directly north of the entrance, on the circuit floor above the cooling-vent band.
	var warden = MasteriteScript.new()
	warden.archetype = "warden"
	warden.monster_id = "masterite_warden_futuristic"
	warden.defeat_flag_name = "cutscene_flag_warden_futuristic_defeated"
	warden.prereq_flag = "cutscene_flag_world5_chapter1_complete"
	warden.display_name = "Warden of the Firewall"
	warden.cutscene_id = "world4_warden_intro"
	warden.position = Vector2(12 * TILE_SIZE,10 * TILE_SIZE)
	npcs.add_child(warden)

	## Row 12 west of the entrance, the only way past the neon block at cols 5-8.
	var tempo = MasteriteScript.new()
	tempo.archetype = "tempo"
	tempo.monster_id = "masterite_tempo_futuristic"
	tempo.defeat_flag_name = "cutscene_flag_tempo_futuristic_defeated"
	tempo.prereq_flag = "cutscene_flag_world5_chapter2_complete"
	tempo.display_name = "Tempo of the Clock Cycle"
	tempo.cutscene_id = "world4_tempo_intro"
	# (10,12) was the save crystal's own cell — the 2x2 trigger swallowed the save point.
	tempo.position = Vector2(10 * TILE_SIZE,15 * TILE_SIZE)
	npcs.add_child(tempo)

	## The open row-7 corridor between the data highway and the north shops.
	var curator = MasteriteScript.new()
	curator.archetype = "curator"
	curator.monster_id = "masterite_curator_futuristic"
	curator.defeat_flag_name = "cutscene_flag_curator_futuristic_defeated"
	curator.prereq_flag = "cutscene_flag_world5_chapter3_complete"
	curator.display_name = "Curator of the Memory Pool"
	curator.cutscene_id = "world4_curator_intro"
	curator.position = Vector2(15 * TILE_SIZE,7 * TILE_SIZE)
	npcs.add_child(curator)


## Ambient walkers: their lines are derived from this map's ground (BaseVillage._walker_runs).
func _get_ambient_walkers() -> Array:
	return [
		{"name": "PACKET-LOSS", "archetype": "traveler", "line": "I was on my way somewhere. Part of me arrived. Part of me is still—"},
		{"name": "GARBAGE.COLLECTOR", "archetype": "monk", "line": "Sweeping unreferenced objects. You are referenced. For now."},
		{"name": "CRON_JOB_04", "archetype": "guard", "line": "I walk this path every 60 seconds. I have done so 41,000,000 times. I am fulfilled."},
	]


## The quest giver for world5_mutual_exclusion; its JSON gates it on chapter 2, and the call site repeats that gate.
func _place_race_condition() -> void:
	var pair = _create_npc("The Race Condition", "villager", Vector2(17 * TILE_SIZE, 13 * TILE_SIZE), [
		"First: We both reached for the junction at the same instant.",
		"Second: We both reached for the junction at the same instant. We have been reaching ever since."
	])
	pair.npc_id = "race_condition_pair"
	# Two processes, one body each: the doubled sheet reads as a pair (its face is registered in PORTRAIT_SPRITES).
	pair.sprite_archetype = "race_condition"
	_refresh_race_condition(pair)
	npcs.add_child(pair)
	var _pair_qs = get_node_or_null("/root/QuestSystem")
	if _pair_qs != null:
		_pair_qs.objective_advanced.connect(_refresh_race_condition.bind(pair).unbind(2))
		_pair_qs.quest_state_changed.connect(_refresh_race_condition.bind(pair).unbind(2))


## After step 2 the pair speak as what the party made them: idle_after_resolved, keyed by the path flag that answer set.
func _race_condition_lines() -> Array:
	var gs = get_node_or_null("/root/GameState")
	var qs = get_node_or_null("/root/QuestSystem")
	if gs == null or qs == null:
		return []
	var by_path: Dictionary = qs.get_quest("world5_mutual_exclusion").get("idle_after_resolved", {})
	for path in by_path:
		if gs.is_story_flag_set(str(path)):
			return by_path[path]
	return []


func _refresh_race_condition(pair: Node) -> void:
	if not is_instance_valid(pair):
		return
	var lines: Array = _race_condition_lines()
	if not lines.is_empty():
		pair.dialogue_lines = lines
