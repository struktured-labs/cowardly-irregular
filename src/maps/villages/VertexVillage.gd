extends BaseVillage
class_name VertexVillageScene

const AbstractTileGeneratorScript = preload("res://src/exploration/AbstractTileGenerator.gd")

## VertexVillage - Minimalist refuge in the void, stark geometry, existential calm
## Features: The Rest (inn), The Exchange (item shop), sparse NPCs in intentional emptiness

const VillageInnScript = preload("res://src/exploration/VillageInn.gd")
const VillageShopScript = preload("res://src/exploration/VillageShop.gd")
const TreasureChestScript = preload("res://src/exploration/TreasureChest.gd")

## Map dimensions
const MAP_WIDTH: int = 18
const MAP_HEIGHT: int = 16


## Drawn building art per block, keyed by the block's top-left cell (manifest building_art, T1).
const BUILDING_ART := {
	Vector2i(5, 3): "vertex_rest",
	Vector2i(11, 3): "vertex_exchange",
}


## ---- BaseVillage hooks ----

func _get_ground_art_tile_letters() -> String:
	return "W"


func _get_area_id() -> String:
	return "vertex_village"


func _get_village_display_name() -> String:
	return "The Vertex"


func _get_music_area_id() -> String:
	return "vertex_village"


func _get_map_pixel_size() -> Vector2i:
	return Vector2i(MAP_WIDTH * TILE_SIZE, MAP_HEIGHT * TILE_SIZE)


## ⛔ WAS (9,6), WHERE The Keeper lost two cells and the monolith examine lost four. Interaction is nearest-by-anchor and SAVE_RADIUS is 48 px — 1.5
## cells — so a crystal contests presses well beyond its own tile. Smallest move that resolves
## correctly in BOTH directions under the real probe, out of candidates ordered by distance.
func _get_save_point_position() -> Vector2:
	return Vector2(9 * TILE_SIZE, 8 * TILE_SIZE)


func _get_player_spawn_fallback() -> Vector2:
	return Vector2(288, 256)


func _generate_map() -> void:
	# The Vertex layout: sparse, intentional emptiness
	# W = perimeter wall, D = dark ground (void), . = floor (sparse island)
	# I = inn (The Rest), G = shop (The Exchange)
	# X = exit path
	# Emptiness is deliberate — the void is the point
	# Each row is exactly MAP_WIDTH (18) characters
	var map_data: Array[String] = [
		"WWWWWWWWWWWWWWWWWW",
		"WDDDDDDDDDDDDDDDDW",
		"WDDD..........DDDW",
		"WDDD.II....GG.DDDW",
		"WDDD.II....GG.DDDW",
		"WDDD..........DDDW",
		"WDDDDDDDDDDDDDDDDW",
		"WDDD..........DDDW",
		"WDDD..........DDDW",
		"WDDDDDDDDDDDDDDDDW",
		"WDDD..........DDDW",
		"WDDD..........DDDW",
		"WDDDDDDDDDDDDDDDDW",
		"WDD....XXXX....DDW",
		"WDD....XXXX....DDW",
		"WWWWWWWWWWWWWWWWWW",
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

	# Vertex builds no derived layers, so keep the glyph rows the drawn buildings flood from (BaseVillage._spawn_building_art).
	_map_rows = map_data
	# Vertex builds no derived layers, so centre its exit here (BaseVillage.exit_centre_of).
	var exit_at := exit_centre_of(map_data, TILE_SIZE)
	if exit_at != Vector2.INF:
		spawn_points["exit"] = exit_at
	spawn_points["entrance"] = Vector2(9 * TILE_SIZE, 8 * TILE_SIZE)
	spawn_points["default"] = spawn_points["entrance"]
	spawn_points["vertex_entrance"] = spawn_points["entrance"]


## W6 paints with its own world's generator — CrossCode phase 4
func _get_tile_generator() -> Node:
	return AbstractTileGeneratorScript.new()


func _get_fringe_ground_types() -> Array:
	return []


func _char_to_tile_type(char: String) -> int:
	match char:
		"W": return AbstractTileGeneratorScript.TileType.ECHO_WALL
		"D": return AbstractTileGeneratorScript.TileType.SHADOW_TILE
		"X": return AbstractTileGeneratorScript.TileType.GRID_LINE
		"I": return TileGeneratorScript.TileType.WALL  # inn (The Rest)
		"G": return TileGeneratorScript.TileType.WALL  # shop (The Exchange)
		_: return AbstractTileGeneratorScript.TileType.VOID_GRAY


func _setup_transitions() -> void:
	var exit_trans = AreaTransitionScript.new()
	exit_trans.name = "Exit"
	exit_trans.target_map = "abstract_overworld"
	exit_trans.target_spawn = "vertex_entrance"
	exit_trans.require_interaction = false
	exit_trans.position = spawn_points.get("exit", Vector2(288, 448))
	_setup_transition_collision(exit_trans, Vector2(TILE_SIZE * 5, TILE_SIZE))
	exit_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(exit_trans)


func _setup_buildings() -> void:
	# === THE REST (Inn) ===
	var inn = VillageInnScript.new()
	inn.inn_name = "The Rest"
	inn.position = Vector2(4.5 * TILE_SIZE, 4 * TILE_SIZE)
	buildings.add_child(inn)

	# === THE EXCHANGE (Item Shop) ===
	var exchange = VillageShopScript.new()
	exchange.shop_name = "The Exchange"
	exchange.shop_type = VillageShopScript.ShopType.ITEM
	exchange.keeper_name = "The Keeper"
	exchange.position = Vector2(11.5 * TILE_SIZE, 4 * TILE_SIZE)
	buildings.add_child(exchange)

	# === THE RECALL (Magic) ===
	# Remembers a few spells that used to exist.
	var recall = VillageShopScript.new()
	recall.shop_name = "The Recall"
	recall.shop_type = VillageShopScript.ShopType.WHITE_MAGIC
	recall.keeper_name = "The Archivist"
	## One cell clear of the Rest: at 7.5 its stall reached into that building, so the Rest's one drawn door had two claimants and stood between them.
	recall.position = Vector2(8.5 * TILE_SIZE, 4 * TILE_SIZE)
	buildings.add_child(recall)

	# === THE REMAINDER (Equipment) ===
	# Sells what wasn't optimized away.
	var remainder = VillageShopScript.new()
	remainder.shop_name = "The Remainder"
	remainder.shop_type = VillageShopScript.ShopType.BLACKSMITH
	remainder.keeper_name = "The Smith"
	remainder.position = Vector2(4.5 * TILE_SIZE, 10 * TILE_SIZE)
	buildings.add_child(remainder)

	# === THE THRESHOLD DOOR ===
	# The Witness — pays off the player's visits to every prior
	# interior by naming them all. Foreshadows the Calibrant (W6
	# final boss).
	spawn_points["threshold_exit"] = Vector2(11 * TILE_SIZE, 8 * TILE_SIZE)
	_add_interior_door("ThresholdDoor", "vertex_threshold", "Enter The Threshold", Vector2(11 * TILE_SIZE, 7 * TILE_SIZE))
	## LAST, so the doors and stalls it must defer to already exist.
	_spawn_building_art(BUILDING_ART)


func _setup_treasures() -> void:
	# Something left behind — no explanation given
	var chest1 = TreasureChestScript.new()
	chest1.chest_id = "vertex_chest_1"
	chest1.contents_type = "item"
	chest1.contents_id = "elixir"
	chest1.contents_amount = 1
	chest1.position = Vector2(15 * TILE_SIZE, 2 * TILE_SIZE)
	treasures.add_child(chest1)


func _setup_npcs() -> void:
	# The Keeper (philosophical fragments)
	var keeper = _create_npc("The Keeper", "elder", Vector2(9 * TILE_SIZE, 4 * TILE_SIZE), [
		"You arrived.",
		"That is sufficient.",
		"Most things are not sufficient. This is.",
		"The void does not ask why you came.",
		"Neither do I.",
		"Rest if you need to. Leave when you are ready. That is all."
	])
	npcs.add_child(keeper)

	# The Shape (geometric entity, cryptic hints)
	var shape = _create_npc("The Shape", "mysterious", Vector2(4 * TILE_SIZE, 8 * TILE_SIZE), [
		"I have no name. I have a form.",
		"The form is: triangle. The meaning is: up.",
		"You are going somewhere. You have always been going somewhere.",
		"The path ahead is shaped like a question.",
		"The answer is shaped like a choice.",
		"Both are correct. Neither is safe."
	])
	npcs.add_child(shape)

	# The Echo (references player's battle history)
	var echo = _create_npc("The Echo", "villager", Vector2(14 * TILE_SIZE, 10 * TILE_SIZE), [
		"I remember the battles.",
		"All of them. Even the ones you'd rather forget.",
		"You have fought. You have won. You have also lost.",
		"The numbers don't lie — but they don't tell the whole truth either.",
		"What matters is that you kept going.",
		"...Or maybe the autobattle kept going. Close enough."
	])
	npcs.add_child(echo)

	# The Absence (empty NPC slot)
	var absence = _create_npc("The Absence", "villager", Vector2(9 * TILE_SIZE, 11 * TILE_SIZE), [
		"There is nothing here.",
		"That is the point.",
		"...You're still talking to it, though. Which means it isn't, quite.",
		"Thank you. That's an odd kind of gift."
	])
	npcs.add_child(absence)

	# The Shopkeeper, at the Exchange's corner: gives world6_the_last_thing
	var shopkeeper = _create_npc("The Shopkeeper", "shopkeeper", Vector2(13 * TILE_SIZE, 2 * TILE_SIZE), [
		"...",
		"I'll be here. Being here is the part I've always been good at."
	])
	shopkeeper.npc_id = "last_shopkeeper_w6"
	npcs.add_child(shopkeeper)

	# The Traveler, by the way out toward the Calibrant: gives world6_before_she_left once the Shopkeeper's quest is done
	var traveler = _create_npc("The Traveler", "mysterious", Vector2(14 * TILE_SIZE, 13 * TILE_SIZE), [
		"I've walked through every world you have. After you, mostly.",
		"Walking is always still available. That's been the whole problem."
	])
	traveler.sprite_archetype = "traveler"  # draws her own traveler sheet in each world; plain "mysterious" is the hooded figure
	traveler.npc_id = "traveler_w6"
	npcs.add_child(traveler)
	_place_orrery()
	_place_masterites()


## world6_last_appointment: the Orrery chain's finale. Five Fool Card marks call her here, mirroring the Traveler across the way out.
func _place_orrery() -> void:
	if not GameState.is_story_flag_set("quest_wiring_fool_card_five_marks"):
		return
	var orrery = _create_npc("Madame Orrery", "mysterious", Vector2(4 * TILE_SIZE, 13 * TILE_SIZE), [
		"Six worlds of notes to compare.",
		"The waiting doesn't mind. The waiting is the one thing that has never minded."
	])
	orrery.npc_id = "madame_orrery_w6"
	orrery.modulate = Color(1.0, 1.0, 1.0, 0.7)  # a presence more than a person, as the quest's notes ask
	npcs.add_child(orrery)
	_add_quest_examine_point("world6_last_appointment", "quest_world6_last_appointment_route_heard", "Sit with her",
		"She tells it plainly. A wagon on a castle road. A strip mall. A foundry, a factory, a network that sent her the long way. Here, where the road stops. Six worlds, one question, asked of strangers.",
		"Two places to sit, worn into the gray. One of them is still warm.", Vector2(6.5 * TILE_SIZE, 14.5 * TILE_SIZE))


## W6's three village Masterites. The Null Chamber already fights curator_abstract; these are the other
## three, each writing the flag its world6_fragment_* reveal waits on. With these, all four abstract
## Masterites the Calibrant's intro names on screen can actually be met.
func _place_masterites() -> void:
	var MasteriteScript = load("res://src/exploration/MasteriteEncounter.gd")
	if MasteriteScript == null:
		return

	## The west half of the row-7/8 band, on the way to The Shape.
	var warden = MasteriteScript.new()
	warden.archetype = "warden"
	warden.monster_id = "masterite_warden_abstract"
	warden.defeat_flag_name = "cutscene_flag_warden_abstract_defeated"
	warden.prereq_flag = "cutscene_flag_world6_chapter1_complete"
	warden.display_name = "Warden of Form"
	warden.cutscene_id = "world5_warden_intro"
	warden.position = Vector2(6 * TILE_SIZE,8 * TILE_SIZE)
	npcs.add_child(warden)

	## The lower band, which every walk to the exit crosses.
	var tempo = MasteriteScript.new()
	tempo.archetype = "tempo"
	tempo.monster_id = "masterite_tempo_abstract"
	tempo.defeat_flag_name = "cutscene_flag_tempo_abstract_defeated"
	tempo.prereq_flag = "cutscene_flag_world6_chapter2_complete"
	tempo.display_name = "Tempo of Sequence"
	tempo.cutscene_id = "world5_tempo_intro"
	tempo.position = Vector2(12 * TILE_SIZE,11 * TILE_SIZE)
	npcs.add_child(tempo)

	## The east end of the same band, clear of the Threshold door at (11,7).
	var arbiter = MasteriteScript.new()
	arbiter.archetype = "arbiter"
	arbiter.monster_id = "masterite_arbiter_abstract"
	arbiter.defeat_flag_name = "cutscene_flag_arbiter_abstract_defeated"
	arbiter.prereq_flag = "cutscene_flag_world6_chapter3_complete"
	arbiter.display_name = "Arbiter of Function"
	arbiter.cutscene_id = "world5_arbiter_intro"
	arbiter.position = Vector2(13 * TILE_SIZE,8 * TILE_SIZE)
	npcs.add_child(arbiter)


## No ambient walkers, by measurement: four shops, a door, five NPCs and three masterites fill every floor island,
## so no 5-cell line clears them. Vertex stays sparse by design; anyone added here would stand in someone's way.
func _get_ambient_walkers() -> Array:
	return []
