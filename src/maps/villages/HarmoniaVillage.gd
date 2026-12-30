extends BaseVillage
class_name HarmoniaVillageScene

## HarmoniaVillage - Starter village with full JRPG amenities
## Features: Inn, Shops, Bar with dancer, Fountain, Treasures, NPCs

const VillageInnScript = preload("res://src/exploration/VillageInn.gd")
const VillageShopScript = preload("res://src/exploration/VillageShop.gd")
const VillageBarScript = preload("res://src/exploration/VillageBar.gd")
const TreasureChestScript = preload("res://src/exploration/TreasureChest.gd")
const VillageFountainScript = preload("res://src/exploration/VillageFountain.gd")
const CastleVistaScript = preload("res://src/exploration/CastleVista.gd")
const ReadablePropScript = preload("res://src/exploration/ReadableProp.gd")

## Map dimensions (expanded for full village)
const MAP_WIDTH: int = 44
const MAP_HEIGHT: int = 34


## ---- BaseVillage hooks ----


## The town never heard a dragon fall; its sleeper counts them instead of sheep (one line per count, one to four).
const SLEEPER_COUNTS := [
	"Zzz... one dragon... counting dragons... to fall asleep...",
	"Zzz... two dragons... jumping over a fence...",
	"Zzz... three dragons... the fence is on fire...",
	"Zzz... four dragons... none left to count... can't... sleep...",
]
const DRAGON_FLAGS := ["fire_dragon_defeated", "ice_dragon_defeated", "lightning_dragon_defeated", "shadow_dragon_defeated"]


static func dragons_beaten(gs: Node) -> int:
	var n := 0
	for f in DRAGON_FLAGS:
		if gs != null and gs.is_story_flag_set(f):
			n += 1
	return n

func _get_area_id() -> String:
	return "harmonia_village"


## The capital owns a signature bed; the generic "village" default no longer routes here.
func _get_music_area_id() -> String:
	return "harmonia_village"


## Every prop_art piece this village stands up by name (test_a_prop_is_drawn_not_painted asks), so art nothing draws still reds.
const NAMED_PIECES := ["kneeling_knight", "cart_broken", "cart_mended", "cart_wheel", "washing_line", "bean_rows", "inn_notice", "bunting", "hoop", "tree_deep", "tree_gold", "poplar", "bush", "bush_pink", "cellar_hatch", "sword_rack"]

## #764: the prologue fires on first entry and plays cutscene_w1_conscription; starting the town bed first meant two songs fighting. Pick the prologue's lane from the load.
const PROLOGUE_MUSIC_TRACK := "cutscene_w1_conscription"

func _get_entry_music_track() -> String:
	if GameState and "game_constants" in GameState and not bool(GameState.game_constants.get("cutscene_flag_prologue_complete", false)):
		return PROLOGUE_MUSIC_TRACK
	return ""


func _get_village_display_name() -> String:
	return "Harmonia"


func _get_map_pixel_size() -> Vector2i:
	return Vector2i(MAP_WIDTH * TILE_SIZE, MAP_HEIGHT * TILE_SIZE)


## ⛔ WAS (13,10) — "near village fountain", and that is exactly what MUTED the fountain. The basin
## is a 5x5 block of unwalkable cells (x13-17, y8-12), so the nearest ground is x11-12; the crystal
## sat at (13,10) BETWEEN that ground and the fountain, and interaction is nearest-by-anchor. From
## (12,10) a faced press hits both, crystal anchor 22.6 px away against the fountain's 48, so the
## crystal won every approach and the fountain's five rotating lines could never be read.
## Three cells south keeps it at the fountain's edge, where it steals nothing.
func _get_save_point_position() -> Vector2:
	return Vector2(16 * TILE_SIZE, 15 * TILE_SIZE)


## On the road just inside the south gate.
const ENTRANCE_CELL := Vector2i(22, 30)


## Harmonia's well: Phil the Lost (28, 21) and his notebook (27, 21) are at its south-east kerb.
const WELL_CELL := Vector2i(25, 20)


## Readables beside the thing they describe. Clear of the staged scenes' walks: the square (x 18-28, y 14-17) and x 28 up to y 8.
const _READ_FROM := {
	"harmonia_well": WELL_CELL + Vector2i(0, 1),
	"harmonia_inn_notice": Vector2i(10, 14),
	"harmonia_market_prices": Vector2i(17, 26),
	"harmonia_grut_stall": Vector2i(26, 26),
	"harmonia_broken_cart": Vector2i(34, 26),  # two cells clear of "???", who stands at (36, 26)
	"harmonia_north_ridge": Vector2i(28, 3),
	"harmonia_green_house": Vector2i(10, 26),
	"harmonia_statue": Vector2i(17, 11),  # in front of the kneeling knight, at the square's north wall
}


## The "Stone Well" text is read from the road cell in front of the drawn well (the village sweep keeps a readable off solid cells).
func _examine_anchor_cell(examine_id: String) -> Vector2i:
	return _READ_FROM.get(examine_id, Vector2i(-1, -1))


func _get_player_spawn_fallback() -> Vector2:
	return Vector2(752, 768)


func _generate_map() -> void:
	# Rich village layout with multiple terrain types:
	# W = stone wall (perimeter), H = house walls (impassable building)
	# I = inn, A = armor/magic shop, P = weapon shop, G = general store, B = bar
	# g = village grass (warm, sun-dappled)
	# p = cobblestone path (walkways between buildings)
	# d = bare dirt (worn areas, market square)
	# f = flower bed (decorative patches)
	# e = hedge (impassable) — the formal border ringing the verge, and the screen hiding the nook
	# F = fountain water
	# X = exit path (cobblestone leading out)
	# Each row is exactly MAP_WIDTH (36) characters
	var map_data: Array[String] = [
		"WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW",
		"Weeeeeeeeeeeeeeeeee.......eeeeeeeeeeeeeeeeeW",
		"We................eeeee.eee...............eW",
		"We..gfggpppppppgggggfffgfggpppggfffgfggg..eW",
		"We..ggHHHHHHgdppgfgAAAAAgddppggggggfgfgg..eW",
		"We..gfHHHHHHgdppgggAAAAAggdppgPPPPPPgfgg..eW",
		"We..gfHHHHHHgdppgggAAAAAggdppgPPPPPPgfgg..eW",
		"We..ggHHHHHHgdppggfAAAAAggdppgPPPPPPgfgg..eW",
		"We..ggggggggddppppppppppppppppppggggfggg..eW",
		"We..gfggggggdd^^ppppppppggd^^gggfffgfggg..eW",
		"We..ggIIIIIIgdppppppppppggdppGGGGGGgfggg..eW",
		"We..ggIIIIIIgdppppppppppggdppGGGGGGggfgg..eW",
		"We..ggIIIIIIgdppppFFFFppggdppGGGGGGggfgg..eW",
		"We..gfIIIIIIgdppppFFFFppggdppGGGGGGgfgfg..eW",
		"We..ggggggggddppppppppppggdppggggggggfgg..eW",
		"We..gfggggggddppppppppppppppppppgggfgfgg..eW",
		"We..gggggggggdppggggfffggggggdpppppggfgg..eW",
		"We..gfHHHHHHgdppgfgfggggfggdppggBBBBBfgg..eW",
		"We..ggHHHHHHgdppggggggggggfgdpppBBBBBfgg..eW",
		"We..ggHHHHHHgdppggggggggggfgdpppBBBBBfgg..eW",
		"We..ggHHHHHHgdppgfgggggggggdppggBBBBBfgg..eW",
		"We..gfgggggggdppppppppppppppppppggggfggg..eW",
		"We..ggggHHHHHgd^^ggfggggfgg^^ggggggfgfgg..eW",
		"We..gfggHHHHHgdppggggggggfggfgggfffgfgfg..eW",
		"We..gfggHHHHHgdppggggggggfggfgggfffgfgfg..eW",
		"We..ggggHHHHHgdppgfgggggggggggggfffggfgg..eW",
		"We..ggffggggggddpppppppppppggfggggggfggg..eW",
		"We..ggggffggggddppppppppppdppgggggggfggg..eW",
		"We..ggggggffggddppppppppppdppgffgggfgggg..eW",
		"We..gfggggggggddddddppppdddppggggggfgggg..eW",
		"We.................dppppd.................eW",
		"We.................dppppd.................eW",
		"WeeeeeeeeeeeeeeeeeeWppppWeeeeeeeeeeeeeeeeeeW",
		"WWWWWWWWWWWWWWWWWWWWXXXXWWWWWWWWWWWWWWWWWWWW",
	]
	# Elevation: castle approach (2) / town (1) / market + gate (0); cliffs are DERIVED, stairs are the '^' cells above
	var height_data: Array[String] = [
		"22222222222222222222222222222222222222222222",
		"22222222222222222222222222222222222222222222",
		"22222222222222222222222222222222222222222222",
		"22222222222222222222222222222222222222222222",
		"22222222222222222222222222222222222222222222",
		"22222222222222222222222222222222222222222222",
		"22222222222222222222222222222222222222222222",
		"22222222222222222222222222222222222222222222",
		"22222222222222222222222222222222222222222222",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"11111111111111111111111111111111111111111111",
		"00000000000000000000000000000000000000000000",
		"00000000000000000000000000000000000000000000",
		"00000000000000000000000000000000000000000000",
		"00000000000000000000000000000000000000000000",
		"00000000000000000000000000000000000000000000",
		"00000000000000000000000000000000000000000000",
		"00000000000000000000000000000000000000000000",
		"00000000000000000000000000000000000000000000",
		"00000000000000000000000000000000000000000000",
		"00000000000000000000000000000000000000000000",
		"00000000000000000000000000000000000000000000",
		"00000000000000000000000000000000000000000000",
	]

	for y in range(MAP_HEIGHT):
		var row = map_data[y] if y < map_data.size() else ""
		for x in range(MAP_WIDTH):
			var char = row[x] if x < row.length() else "W"
			var tile_type = _char_to_tile_type(char)
			var atlas_coords = _atlas_for(tile_type, Vector2i(x, y))
			tile_map.set_cell(Vector2i(x, y), 0, atlas_coords)

			# Mark special locations
			if char == "X" and not spawn_points.has("exit"):
				spawn_points["exit"] = Vector2(x * TILE_SIZE + TILE_SIZE / 2, y * TILE_SIZE + TILE_SIZE / 2)

	_build_derived_layers(map_data, height_data)

	# You arrive just inside the south gate, on the road, three tiles clear of the exit.
	spawn_points["entrance"] = Vector2(ENTRANCE_CELL * TILE_SIZE) + Vector2(TILE_SIZE / 2.0, TILE_SIZE / 2.0)
	spawn_points["default"] = spawn_points["entrance"]
	# Bar exit spawn (in front of The Dancing Lantern)
	spawn_points["bar_exit"] = Vector2(37 * TILE_SIZE + TILE_SIZE / 2, 21 * TILE_SIZE + TILE_SIZE / 2)
	# Chapel exit spawn (in front of the H cluster at columns 3-5, rows 13-15)
	spawn_points["chapel_exit"] = Vector2(8 * TILE_SIZE + TILE_SIZE / 2, 21 * TILE_SIZE + TILE_SIZE / 2)
	# Library exit spawn (in front of the top-left H cluster at cols 3-5, rows 2-4)
	spawn_points["library_exit"] = Vector2(8 * TILE_SIZE + TILE_SIZE / 2, 8 * TILE_SIZE + TILE_SIZE / 2)
	# Cartographer exit spawn (in front of the top-right PPP cluster at cols 22-24, rows 2-4)
	spawn_points["cartographer_exit"] = Vector2(31 * TILE_SIZE + TILE_SIZE / 2, 8 * TILE_SIZE + TILE_SIZE / 2)


func _char_to_tile_type(char: String) -> int:
	match char:
		"W": return TileGeneratorScript.TileType.WALL
		"H", "I", "A", "P", "G", "B": return TileGeneratorScript.TileType.WALL  # Building walls
		"g": return TileGeneratorScript.TileType.VILLAGE_GRASS
		"p": return TileGeneratorScript.TileType.VILLAGE_PATH
		"d": return TileGeneratorScript.TileType.VILLAGE_DIRT
		"f": return TileGeneratorScript.TileType.VILLAGE_FLOWER
		"e": return TileGeneratorScript.TileType.VILLAGE_HEDGE
		"F": return TileGeneratorScript.TileType.VILLAGE_PATH  # under the fountain's basin, which blocks it (_block_cells)
		"X": return TileGeneratorScript.TileType.VILLAGE_PATH  # Exit is also cobblestone
		"^", "/": return TileGeneratorScript.TileType.VILLAGE_PATH  # stair/ramp ground; elevation lives in height_data
		_: return TileGeneratorScript.TileType.VILLAGE_GRASS


func _get_atlas_coords(tile_type: int) -> Vector2i:
	# Map tile types to atlas coordinates (5-column layout)
	var tile_id = TileGeneratorScript.get_tile_id(tile_type)
	return Vector2i(tile_id % 5, tile_id / 5)


## The town wall and the hedge. F is the fountain's basin, which the fountain's own art covers.
func _get_ground_art_tile_letters() -> String:
	return "We"


func _setup_transitions() -> void:
	# Exit back to overworld
	var exit_trans = AreaTransitionScript.new()
	exit_trans.name = "Exit"
	exit_trans.target_map = "overworld"
	exit_trans.target_spawn = "village_entrance"
	exit_trans.require_interaction = false  # Auto-exit on touch
	exit_trans.position = spawn_points.get("exit", Vector2(704, 1072))
	_setup_transition_collision(exit_trans, Vector2(TILE_SIZE * 4, TILE_SIZE))
	exit_trans.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(exit_trans)

	# Rear entrance to the working forge behind Ironclad Arms — the
	# atmospheric BlacksmithInterior scene, not the shop buy-menu.
	var forge_entrance = AreaTransitionScript.new()
	forge_entrance.name = "ForgeEntrance"
	forge_entrance.target_map = "blacksmith_interior"
	forge_entrance.target_spawn = "entrance"
	forge_entrance.require_interaction = true
	forge_entrance.indicator_text = "The Forge (rear entrance)"
	# Against the smithy's east wall, not out on the lawn.
	forge_entrance.position = Vector2(37 * TILE_SIZE, 8 * TILE_SIZE)
	forge_entrance.cellar_hatch = true
	forge_entrance.cellar_hatch_art = _named_art("cellar_hatch")
	_setup_transition_collision(forge_entrance, Vector2(TILE_SIZE, TILE_SIZE))
	forge_entrance.transition_triggered.connect(_on_transition_triggered)
	transitions.add_child(forge_entrance)

	# Suburban portal — only spawned after W1 final boss (Mordaine) is defeated.
	var gs = get_node_or_null("/root/GameState")
	# 2026-07-16 dead-flag sweep: was gated on w1_boss_defeated, a flag with NO setter since the progression rework — this portal could NEVER spawn (the overworld WorldPortal got the tick-278 fix; this one was missed). Gate now mirrors the overworld portal exactly.
	if gs and (gs.is_world_unlocked(2) or gs.game_constants.get("cutscene_flag_world1_mordaine_defeated", false)):
		var suburban_portal = AreaTransitionScript.new()
		suburban_portal.name = "SuburbanPortal"
		suburban_portal.target_map = "suburban_overworld"
		suburban_portal.target_spawn = "entrance"
		suburban_portal.require_interaction = true
		suburban_portal.indicator_text = "Strange Device (90s???)"
		suburban_portal.position = Vector2(28 * TILE_SIZE, 15 * TILE_SIZE)
		_setup_transition_collision(suburban_portal, Vector2(TILE_SIZE, TILE_SIZE))
		suburban_portal.transition_triggered.connect(_on_transition_triggered)
		transitions.add_child(suburban_portal)


## Drawn building art per block, keyed by the block's top-left cell (manifest building_art, T1).
const BUILDING_ART := {
	Vector2i(6, 4): "harmonia_library",
	Vector2i(19, 4): "harmonia_arcana",
	Vector2i(30, 5): "harmonia_arms",
	Vector2i(6, 10): "harmonia_inn",
	Vector2i(29, 10): "harmonia_remedies",
	Vector2i(6, 17): "harmonia_chapel",
	Vector2i(32, 17): "harmonia_tavern",
	Vector2i(8, 22): "harmonia_house",
}


func _setup_buildings() -> void:
	# === CASTLE VISTA === north skyline the after_cave scene looks up at
	var castle_vista = CastleVistaScript.new()
	castle_vista.name = "CastleVista"
	# y=0 = the map's top edge; the vista draws ABOVE it, where no tile can occlude it.
	castle_vista.position = Vector2(23 * TILE_SIZE, 0)
	buildings.add_child(castle_vista)

	# === INN ===
	var inn = VillageInnScript.new()
	inn.inn_name = "Sleepy Slime Inn"
	inn.position = Vector2(7 * TILE_SIZE, 11 * TILE_SIZE)
	buildings.add_child(inn)

	# === BLACKSMITH ===
	var blacksmith = VillageShopScript.new()
	blacksmith.shop_name = "Ironclad Arms"
	blacksmith.shop_type = VillageShopScript.ShopType.BLACKSMITH
	blacksmith.keeper_name = "Brutus"
	blacksmith.position = Vector2(36 * TILE_SIZE, 6 * TILE_SIZE)
	buildings.add_child(blacksmith)

	# === WHITE MAGIC SHOP ===
	var white_magic_shop = VillageShopScript.new()
	white_magic_shop.shop_name = "Chapel of Light"
	white_magic_shop.shop_type = VillageShopScript.ShopType.WHITE_MAGIC
	white_magic_shop.keeper_name = "Sister Lenora"
	white_magic_shop.position = Vector2(16 * TILE_SIZE, 6 * TILE_SIZE)  ## an open-air stall, drawn in its holy palette
	buildings.add_child(white_magic_shop)

	# === ITEM SHOP ===
	var item_shop = VillageShopScript.new()
	item_shop.shop_name = "Mystic Remedies"
	item_shop.shop_type = VillageShopScript.ShopType.ITEM
	item_shop.keeper_name = "Willow"
	item_shop.position = Vector2(30 * TILE_SIZE, 11 * TILE_SIZE)
	buildings.add_child(item_shop)

	# === BLACK MAGIC SHOP ===
	var black_magic_shop = VillageShopScript.new()
	black_magic_shop.shop_name = "Mortimer's Arcana"
	black_magic_shop.shop_type = VillageShopScript.ShopType.BLACK_MAGIC
	black_magic_shop.keeper_name = "Mortimer"
	black_magic_shop.position = Vector2(24 * TILE_SIZE, 6 * TILE_SIZE)  ## at the arcana building, so the purple shop IS the dark one
	buildings.add_child(black_magic_shop)

	# === BAR ===
	var bar = VillageBarScript.new()
	bar.bar_name = "The Dancing Lantern"
	bar.position = Vector2(37 * TILE_SIZE, 19 * TILE_SIZE)
	bar.transition_triggered.connect(_on_transition_triggered)
	buildings.add_child(bar)

	# === CHAPEL DOOR ===
	# The H cluster at cols 3-5 rows 13-15 is the chapel exterior.
	# Door sits on the south face so the player walks into it from
	# the path at row 16. show_gate_visual draws the archway so the
	# player can SEE there's an interior here.
	_add_interior_door("ChapelDoor", "harmonia_chapel", "Enter Chapel", Vector2(8 * TILE_SIZE, 20.5 * TILE_SIZE))
	# === LIBRARY DOOR ===
	# Top-left H cluster (cols 3-5, rows 2-4). Door on the south face
	# at row 4.5 so the player walking on path row 5 hits it.
	_add_interior_door("LibraryDoor", "harmonia_library", "Enter Library", Vector2(8 * TILE_SIZE, 7.5 * TILE_SIZE))
	# === CARTOGRAPHER DOOR ===
	# Top-right PPP cluster (cols 22-24, rows 2-4), mirroring the library corner.
	## The Arms' drawn shop door is the smithy's (his log 2026-11-20: neither entrance stood under it); the attic's own way in is the facade's left corner, clear of it.
	_add_interior_door("CartographerDoor", "harmonia_cartographer", "Enter Attic", Vector2(30 * TILE_SIZE, 7.5 * TILE_SIZE))


## tick 37: _add_interior_door moved up to BaseVillage so every village
## can reuse it. Harmonia's calls are unchanged — inheritance does the
## rest.

	# === FOUNTAIN ===
	var fountain = VillageFountainScript.new()
	fountain.fountain_name = "Harmony Fountain"
	fountain.tree_type = "cherry"
	fountain.art_world = tile_generator._get_sheet_key()
	fountain.art_village = VillageProp.village_art_key(_get_area_id())
	## Its basin is the solid F block (cols 18-21, rows 12-13) in the paved square; the press area reaches every cell around that block.
	fountain.position = Vector2(20 * TILE_SIZE, 12 * TILE_SIZE)
	fountain.reach_tiles = Vector2(6, 6)
	buildings.add_child(fountain)
	_block_cells(Rect2i(18, 12, 4, 2))

	# === TIER DRESSING (CrossCode pass 2026-08-21) ===
	# Castle approach (tier 2): lamps flank the top path, trees soften the corners
	_add_lamp_post(Vector2i(26, 3))
	_add_lamp_post(Vector2i(15, 3))
	_add_prop(VillagePropScript.Kind.PLANTER, Vector2i(25, 3))
	# Farmer Aldwick's fence, along the top path they stand on.
	for x in range(10, 15):
		_add_prop(VillagePropScript.Kind.FENCE, Vector2i(x, 2))
	# Town (tier 1): trees at the edges, barrels behind the smithy
	_add_prop(VillagePropScript.Kind.BARREL, Vector2i(38, 10))
	_add_prop(VillagePropScript.Kind.CRATE, Vector2i(39, 10))
	# The well six shipped lines talk about and Phil sits at (main 24238): north of the road, at his kerb.
	_add_prop(VillagePropScript.Kind.WELL, WELL_CELL)
	# Market + gate (tier 0): stalls either side of the entrance, a cart, crates, lamps on the road
	_add_prop(VillagePropScript.Kind.STALL, Vector2i(17, 25))
	_add_prop(VillagePropScript.Kind.STALL, Vector2i(26, 25))
	_add_prop(VillagePropScript.Kind.CRATE, Vector2i(29, 28))
	_add_prop(VillagePropScript.Kind.BARREL, Vector2i(30, 28))
	_add_lamp_post(Vector2i(15, 29))
	_add_lamp_post(Vector2i(28, 29))
	for row in _PLANTS:
		_plant(row[0], row[1])
	_set_the_little_things()
	# The south gate: a lamp each side, and the gatehouse over the road that runs out through hedge and wall
	# Beside the gatehouse's towers, not behind them
	_add_lamp_post(Vector2i(17, 30))
	_add_lamp_post(Vector2i(26, 30))
	_stand_gatehouse()
	## LAST, so every door and building node it must defer to already exists. Roofs alternate so a
	## row of identical blocks reads as separate houses -- the cheapest variety a SNES town buys.
	_spawn_building_art(BUILDING_ART)
	_spawn_house_facades(["H", "I", "A", "P", "G", "B"], [
		Color(0.72, 0.20, 0.18), Color(0.20, 0.34, 0.68), Color(0.30, 0.46, 0.26),
	])

func _setup_treasures() -> void:
	# Hidden treasure behind house 1 (top left)
	var chest1 = TreasureChestScript.new()
	chest1.chest_id = "harmonia_chest_1"
	chest1.contents_type = "item"
	chest1.contents_id = "potion"
	chest1.contents_amount = 3
	chest1.position = Vector2(4.5 * TILE_SIZE, 7 * TILE_SIZE)
	treasures.add_child(chest1)

	# Treasure near bar
	var chest2 = TreasureChestScript.new()
	chest2.chest_id = "harmonia_chest_2"
	chest2.contents_type = "gold"
	chest2.gold_amount = 150
	chest2.position = Vector2(39 * TILE_SIZE, 17 * TILE_SIZE)
	treasures.add_child(chest2)

	# Treasure behind bottom left house
	var chest3 = TreasureChestScript.new()
	chest3.chest_id = "harmonia_chest_3"
	chest3.contents_type = "item"
	chest3.contents_id = "ether"
	chest3.contents_amount = 2
	chest3.position = Vector2(4.5 * TILE_SIZE, 26 * TILE_SIZE)
	treasures.add_child(chest3)

	# Equipment treasure (hidden corner)
	var chest4 = TreasureChestScript.new()
	chest4.chest_id = "harmonia_chest_4"
	chest4.contents_type = "equipment"
	chest4.contents_id = "lucky_charm"
	chest4.position = Vector2(39 * TILE_SIZE, 3.5 * TILE_SIZE)
	treasures.add_child(chest4)

	# Inside the hedge nook — reached only through the gap at (18,2). Flora hints at it.
	var chest5 = TreasureChestScript.new()
	chest5.chest_id = "harmonia_chest_hedge_nook"
	chest5.contents_type = "item"
	chest5.contents_id = "elixir"
	chest5.contents_amount = 1
	chest5.position = Vector2(19 * TILE_SIZE, 1 * TILE_SIZE)
	treasures.add_child(chest5)


func _setup_npcs() -> void:
	# Shared post-cave state check — consumed by the Greta / Pip / Flora
	# pre/post branches below. Single lookup so all three read the same
	# GameState at spawn time. Village re-instances on entry, so state
	# refreshes on the next Harmonia visit after world1_harmonia_after_cave
	# has fired. Theron uses his own chapter1 gate (see his block).
	var _after_cave_gs = get_node_or_null("/root/GameState")
	var _after_cave_done: bool = false
	var _is_night: bool = false
	if _after_cave_gs:
		_after_cave_done = bool(_after_cave_gs.game_constants.get("cutscene_flag_world1_harmonia_after_cave_complete", false))
		# 2026-07-16 (msg 2683): day/night clock landed —
		# GameState.is_night() returns true for the "night" band of the
		# 24-min cycle. Boris/Flora branch on the 2x2 matrix
		# (day/night × pre/post). Other villagers (Greta/Pip) don't
		# get night variants — their voices are day-of tempered.
		# has_method() guard for isolated test harnesses without the
		# autoload; falls through to day lines cleanly.
		if _after_cave_gs.has_method("is_night"):
			_is_night = bool(_after_cave_gs.is_night())

	# === STORY/LORE NPCs ===

	# Village Elder (near fountain)
	# Wave D showcase NPC #1 — lore-load-bearing elder (already gates the
	# W1 prologue via talked_to_theron). Persona text + fallback lines
	# live in data/cutscenes/npc_showcase_personas.json and are hydrated
	# at _ready() via OverworldNPC._setup_persona_data().
	# Pre-chapter1: anticipation hook — no reveals, plant a question the
	# cutscene pays off. The rehearsed-sentence line is the tell; when
	# chapter1's briefing lands ("you'll do" + the changed-monsters beat),
	# the player recognizes it AS the rehearsed thing. Post-chapter1:
	# quiet ambient, no reruns of the briefing, tired-curmudgeon warmth.
	# Branch selects at NPC creation; village scene re-instances on entry
	# so the flag is picked up on the next visit after chapter1 lands.
	var _theron_pre := [
		"Hm. Wait by the square.",
		"There's a thing that needs saying.",
		"I've been rehearsing it, and it only works once."
	]
	var _theron_post := [
		"You've heard the once. I don't do second versions.",
		"Come back when there's something. I'll be sitting."
	]
	var _theron_chapter1_done: bool = false
	var _theron_gs = get_node_or_null("/root/GameState")
	if _theron_gs:
		_theron_chapter1_done = bool(_theron_gs.game_constants.get("cutscene_flag_chapter1_complete", false))
	var elder = _create_npc("Elder Theron", "elder", Vector2(14 * TILE_SIZE, 10 * TILE_SIZE), _theron_post if _theron_chapter1_done else _theron_pre)
	elder.dynamic = true
	# Named canon sheet (2fd985bb); must match his staged-cutscene puppet (HARMONIA_NPC_CANON).
	elder.sprite_archetype = "elder_theron"
	npcs.add_child(elder)

	# === AUTOBATTLE HINT NPCs ===

	# Scholar (hints about automation)
	# Wave D showcase NPC #2 — fourth-wall-aware autobattle townie.
	# Persona text + fallback lines hydrated from the same JSON cache.
	## (25,11), not (24,10): centred on the pond's edge, half of him stood in the water under the tier wall (the .771 store frame).
	var scholar = _create_npc("Scholar Milo", "villager", Vector2(25 * TILE_SIZE, 11 * TILE_SIZE), [
		"Ah, a fellow seeker of knowledge!",
		"I've been studying an ancient art called 'AUTOBATTLE'.",
		"F5 opens the Autobattle Editor. On a pad it's the start button mid-battle — Start, Options or Plus, depending whose plastic you're holding — but only while Auto's off. Or pick Auto Rules from the menu!",
		"You can create rules like 'If HP < 25%, use Potion'.",
		"The system executes your script when it's your turn.",
		"It's not cheating - it's ENLIGHTENMENT!"
	])
	scholar.dynamic = true
	# Named canon sheet (2fd985bb); must match his staged-cutscene puppet (HARMONIA_NPC_CANON).
	scholar.sprite_archetype = "scholar_milo"
	npcs.add_child(scholar)

	# Retired Adventurer (autogrind hints)
	# Post-cave: her "be careful, it adapts" pre-warning reads stale after
	# the party has clearly out-adapted it. Post lines carry retired-
	# adventurer respect + a hook to come back for her stashed cave-story.
	var _greta_pre := [
		"*cough* In my day, we ground levels by HAND!",
		"But these young folk... they let the game PLAY ITSELF.",
		# battle_toggle_auto: F6, or joypad button 4, whose NAME differs across all three profiles.
		"Press F6 — or whatever your pad calls Select. Back. Share. Minus. No Select button? The menu's Auto row does it. In MY day it was ONE button!",
		"Some say it's lazy. I say it's WISDOM.",
		"Why waste time when monsters await?",
		"Just... be careful in that cave. It... adapts."
	]
	var _greta_post := [
		"*cough* So it did adapt. And you adapted back. That's not many people's answer to a cave.",
		"In my day we would have said you got lucky. In my day we would have been jealous.",
		"I'm going to sit here with my cough and hope you keep doing what you're doing.",
		"Come back later. I have a story about the cave from *my* year. Now I finally know whether to tell it."
	]
	# After Mordaine: the town notices the Chancellor is gone. Reads every flag namespace, like the spine gate.
	var _chancellor_gs = get_node_or_null("/root/GameState")
	var _chancellor_gone: bool = _chancellor_gs != null and _chancellor_gs.is_story_flag_set("world1_mordaine_defeated")
	var _greta_after_chancellor := [
		"*cough* The Chancellor's gone. I've outlived three of them, and she never once coughed.",
		"She kept a ledger with everyone in this town in it. I hope somebody burns it. I hope they read my page first.",
		"In my day you didn't beat a Chancellor. You waited one out.",
		"You didn't wait. I'm still deciding whether that's the young way or the right one."
	]
	var retired = _create_npc("Greta the Grey", "elder", Vector2(5 * TILE_SIZE, 21 * TILE_SIZE), _greta_after_chancellor if _chancellor_gone else (_greta_post if _after_cave_done else _greta_pre))
	retired.sprite_archetype = "old_woman"  ## pinned: the name-hash pair drew the other sex
	npcs.add_child(retired)

	# === HUMOROUS NPCs ===

	# Existential Villager
	# His NAME carried the premise and nothing he said did — so the notebook beside him had no reason to exist.
	var existential = _create_npc("Phil the Lost", "villager", Vector2(28 * TILE_SIZE, 21 * TILE_SIZE), [
		"Phil. Phil the Lost. Called that because I lose things.",
		"Mostly I lose track of what's happened before.",
		"That's why I write it down. In the book. I can't hold it myself.",
		"Do you ever wonder if we're just... NPCs?",
		"Standing here... saying the same things...",
		"Waiting for someone to talk to us...",
		"What if there's someone CONTROLLING us?!",
		"...",
		"Nah, that's ridiculous. Carry on!"
	])
	# Named canon sheet (2fd985bb); must match his staged-cutscene puppet (HARMONIA_NPC_CANON).
	existential.sprite_archetype = "phil"
	npcs.add_child(existential)

	# Phil's notebook, on the well kerb beside him — the game already establishes that his memory lives in objects other people carry.
	var notebook = ReadablePropScript.new()
	notebook.name = "PhilNotebook"
	# Cell-CENTRED at (22,18) beside Phil: a 28px prop parked on a cell corner sits 24px off every axis-aligned probe (reachability audit); (24,18) was also the chicken's cell.
	notebook.position = Vector2(27 * TILE_SIZE + TILE_SIZE / 2, 21 * TILE_SIZE + TILE_SIZE / 2)
	notebook.setup("Phil's Notebook", _phil_notebook_entries)
	npcs.add_child(notebook)

	# Chicken Chaser wannabe
	var chicken = _create_npc("Excitable Ned", "villager", Vector2(14 * TILE_SIZE, 25 * TILE_SIZE), [
		"HAVE YOU SEEN ALDWICK'S CHICKENS?!",
		"They escaped during the last monster attack!",
		"Aldwick says seven. I counted SEVENTEEN.",
		"...They move around a lot. Some of them twice.",
		"Every village needs a chicken guy!",
		"*bawk bawk*"
	])
	chicken.sprite_archetype = "young_man"  # the look he had as "Cluck Norris"; a villager's look otherwise follows a hash of the name
	npcs.add_child(chicken)

	# Fourth Wall Breaker
	var meta = _create_npc("???", "villager", Vector2(36 * TILE_SIZE, 26 * TILE_SIZE), [
		"Psst... hey... over here...",
		"I know things. SECRET things.",
		"Like how the save file is just JSON.",
		"Or how the monsters in the cave scale with you.",
		"The more you fight, the STRONGER they get.",
		"But also... so do YOU. Funny how that works."
	])
	npcs.add_child(meta)

	# Sleeping NPC
	var _dreams := [
		"Zzz...",
		"Zzz... five more minutes...",
		"Zzz... no... I don't want to fight slimes...",
		"Zzz... automate... the farming...",
		"Zzz... *snore* ...",
		"ZZZ!!!"
	]
	var _counted: int = dragons_beaten(_chancellor_gs)
	if _counted > 0:
		_dreams.insert(1, SLEEPER_COUNTS[_counted - 1])
	var sleepy = _create_npc("Zzz...", "villager", Vector2(5 * TILE_SIZE, 8 * TILE_SIZE), _dreams)
	npcs.add_child(sleepy)

	# === HELPFUL NPCs ===

	# Guard near exit
	# Wave D showcase NPC #3 — gruff skeptic guard at the south gate
	# (foreshadows the Whispering Cave). Persona text hydrated from
	# npc_showcase_personas.json; his `fallbacks[]` was deleted alongside
	# this branching commit (Theron precedent — silent shadow bug: the
	# JSON's fallbacks array unconditionally overrides the constructor's
	# dialogue_lines at _ready). Constructor lines are the sole static
	# source now, LLM-off falls through to them.
	# Post-cave: he shares the "paying attention" theory he refused to
	# share pre-cave (persona: "will not share unless directly pressed").
	# Running-joke update on the running "not paid in eight weeks" —
	# nine weeks now, and it's the vehicle for his gruff thanks.
	var _boris_pre := [
		"Halt! ...Oh, you're heading OUT? Carry on then.",
		"I'm here to keep monsters from getting IN.",
		"The overworld isn't too dangerous...",
		"Slimes, bats, goblins - nothing you can't handle.",
		"But the cave... *shudder* ...don't ask."
	]
	var _boris_pre_night := [
		"Halt. ...You're heading out. Now. At this hour.",
		"The gate is closed at sundown. Not by rule. By preference. Both mine and the cave's.",
		"The cave is paying attention right now. That's a private theory. I've never said it to anyone. I just said it to you. Forget I said it.",
		"There is a moon and there is the cave. On nights like this they look at each other. I try not to be between them.",
		"If you must go — go quickly and come back louder than you left. It likes quiet."
	]
	var _boris_post := [
		"You're back. That's not what I expected. It's not what I've been expecting for nineteen years.",
		"The cave was paying attention. It has stopped paying attention to you. I don't know what that means. I don't want to.",
		"Someone should write down what you did in there. That someone will not be me. My hand hurts.",
		"I have not been paid in nine weeks now. But you have my thanks anyway. Which is worth about eight weeks of my back pay.",
		"Halt when you leave next. Just for the ceremony of it."
	]
	var _boris_post_night := [
		"You're back. In the dark. That's a specific thing to be. I approve of the specificity.",
		"The cave is not paying attention. Sundown is doing its old job — general, ambient, not aimed. Better.",
		"Nine weeks unpaid. Tonight I don't care. A sky like this is currency of a different kind. Tomorrow it will be currency again, but not tonight.",
		"The moon is at the cave and the cave is at the moon and NEITHER of them is looking at us. That's the nicest sentence I've said in nineteen years.",
		"Take the road slow. It's dark. There's dark and there's DARK and this is only the first kind."
	]
	var _boris_lines: Array = (_boris_post_night if _is_night else _boris_post) if _after_cave_done else (_boris_pre_night if _is_night else _boris_pre)
	var guard = _create_npc("Guard Boris", "guard", Vector2(14 * TILE_SIZE, 27 * TILE_SIZE), _boris_lines)
	guard.dynamic = true
	npcs.add_child(guard)
	_speaks_by_the_hour.append([guard, _boris_post if _after_cave_done else _boris_pre, _boris_post_night if _after_cave_done else _boris_pre_night])

	# Kid by fountain
	# Post-cave: child logic of a world-updating claim — his mom's
	# Tuesday quote will have to be revised. The unfinished imaginary
	# swing lands the awe as a body motion, not a sentence.
	var _pip_pre := [
		"Wow! A real adventurer!",
		"I'm gonna be just like you when I grow up!",
		"I practice swinging my stick every day!",
		"Mom says I can't go near the cave though.",
		"Something about 'infinite loops'?",
		"Whatever that means!"
	]
	var _pip_post := [
		"You did it. You actually went in there.",
		"Mom said nobody had ever come out. She said that on TUESDAY. She'll have to change what she says.",
		"Can I see your sword? *pause* Just the handle. The handle-part. I'm not allowed to touch swords.",
		"I'm gonna go to the cave when I'm older. Just to look at where you were.",
		"Not IN. Just at.",
		"*swings imaginary sword, one time, at nothing*"
	]
	var _pip_after_chancellor := [
		"Mom says the Chancellor isn't the Chancellor anymore.",
		"She says it in a whisper, like the Chancellor can still hear. Can she?",
		"*checks over shoulder*",
		"I'm still gonna be just like you when I grow up. But I'm never writing anybody down in a ledger. Ever."
	]
	# a child is in bed by night
	_on_shift(false, func(): return _create_npc("Young Pip", "child", Vector2(25 * TILE_SIZE, 14 * TILE_SIZE), _pip_after_chancellor if _chancellor_gone else (_pip_post if _after_cave_done else _pip_pre)))

	# === SIDE-QUEST GIVERS (dialogue owned by QuestSystem when quest business exists) ===

	# Farmer Aldwick — one_chicken_problem giver, north fence
	var aldwick = _create_npc("Farmer Aldwick", "farmer", Vector2(13 * TILE_SIZE, 4 * TILE_SIZE), [
		"Seven chickens. Seven names. One mistake per name.",
	])
	# Without this the quest is UNSTARTABLE — QuestSystem.gd:125 matches npc_id to giver.npc_id.
	aldwick.npc_id = "farmer_aldwick"
	npcs.add_child(aldwick)

	# one_chicken_problem step-2 puzzle: 4 of the 7 hens roost in Harmonia.
	# (Cave approach + Inn kitchen + the Scriptura Guild carry the other
	# three — the guild hen moved home 2026-07-11; its temp spot here sat
	# inside the Inn wall block and was uncatchable, live playtest find.)
	_place_chicken("chicken_harmonia_market", Vector2(23 * TILE_SIZE, 16 * TILE_SIZE))
	_place_chicken("chicken_harmonia_flowerbed", Vector2(37 * TILE_SIZE, 4 * TILE_SIZE))
	_place_chicken("chicken_harmonia_backlot", Vector2(6 * TILE_SIZE, 25 * TILE_SIZE))
	# The unnamed seventh — beside Phil the Lost at the well. Phil's line lands
	# on catch (the hen keeps returning to him, mirroring Phil to Harmonia).
	_place_chicken("chicken_phil_well", Vector2(29 * TILE_SIZE, 21 * TILE_SIZE),
		"Phil: \"It keeps coming back to me. Maybe it knows something.\"")

	# Bram the smith's apprentice — untested_edge giver, by Ironclad Arms.
	# 2026-09-06 (struktured): at (27,9) he was boxed in — item-shop footprint S/W, sword
	# rack + barrel + crate E, tier cliff N — "u gotta go around him to backside to talk".
	var bram = _create_npc("Bram Smith", "blacksmith", Vector2(35 * TILE_SIZE, 14 * TILE_SIZE), [
		"Master Brutus forges them. I catalogue them. One came BACK.",
	])
	bram.npc_id = "bram_smith"
	# Named canon sheet (2fd985bb); must match his staged-cutscene puppet (HARMONIA_NPC_CANON).
	bram.sprite_archetype = "bram"
	npcs.add_child(bram)

	# The Returned Sword on its rack beside Bram (untested_edge step-2
	# emitter, Mage light-spell path; the Guild-scholar path is the alt).
	var SwordScript = load("res://src/exploration/SwordInscription.gd")
	if SwordScript:
		var sword = SwordScript.new()
		sword.position = Vector2(37 * TILE_SIZE, 14 * TILE_SIZE)
		sword.rack_art = _named_art("sword_rack")
		npcs.add_child(sword)

	# Rowan the courier — word_from_capital giver, by the fountain square
	var rowan = _create_npc("Rowan", "traveler", Vector2(19 * TILE_SIZE, 8 * TILE_SIZE), [
		"A letter for Scriptura. No stamp, no seal, no sender. Typical.",
	])
	rowan.npc_id = "rowan_harmonia"
	npcs.add_child(rowan)

	# Flower Lady
	# Post-cave: the world REACTS. Her flowers opened for the first time
	# in weeks. Object-doing-exposition beat that echoes leaning_ember
	# (Ironhaven) — small things in Harmonia start reacting to the
	# resolution the party made in the cave.
	var _flora_pre := [
		"*humming* La la la~",
		"Oh! Would you like to buy some flowers?",
		"...I don't actually sell them. Just ask.",
		"They remind me of the old days.",
		"Before the cave started... changing.",
		"Take care of yourself out there.",
		"...The north hedge has a gap in it. I didn't cut it. I keep meaning to close it."
	]
	var _flora_pre_night := [
		"*humming softly to herself, alone at her stall*",
		"Oh — didn't see you. The flowers close at dusk. So do I, mostly.",
		"Nights are for the flowers to think. Days are for me to talk about them.",
		"The moon does a nicer light on them than the sun. I don't tell the sun.",
		"Come back when they're open. Or don't — I'll be here either way.",
		"Mind the north hedge after dark. There's a gap. Somebody uses it."
	]
	var _flora_post := [
		"Oh — you're back! *the humming trails off, then picks back up softly*",
		"The cave changed. Whatever you did, the cave changed *again*.",
		"I picked these ones this morning. They opened. They haven't opened in weeks.",
		"You can have one. They mean more when they cost nothing.",
		"Take care of yourself. The story isn't finished.",
		"I finally went through the gap in the north hedge. Someone left something in there. I put it back."
	]
	var _flora_post_night := [
		"*humming — but with the melody more of a question than a song*",
		"They're still open. At night. They've never done that. I don't know if it's you or the moon or both.",
		"I picked one this evening. I thought it would close in my hand. It stayed open. I've been holding it since.",
		"Take one. They mean more when they cost nothing. They mean MORE more when they mean it at night.",
		"The story isn't finished. That's true both hours.",
		"The gap in the north hedge is still there. I've stopped meaning to close it."
	]
	var _flora_after_chancellor := [
		"The castle bells rang this morning. Nobody pulled the ropes.",
		"The flowers along the castle road opened all at once. All of them. I counted.",
		"She used to have them cut back. 'Untidy,' the notice said. It's still pinned up. Nobody's taken it down yet.",
		"Take one. Nobody's writing them down anymore."
	]
	var _flora_lines: Array = _flora_after_chancellor if _chancellor_gone else ((_flora_post_night if _is_night else _flora_post) if _after_cave_done else (_flora_pre_night if _is_night else _flora_pre))
	var flower = _create_npc("Flora", "villager", Vector2(25 * TILE_SIZE, 16 * TILE_SIZE), _flora_lines)
	npcs.add_child(flower)
	if not _chancellor_gone:
		_speaks_by_the_hour.append([flower, _flora_post if _after_cave_done else _flora_pre, _flora_post_night if _after_cave_done else _flora_pre_night])

	# === PORTAL GUIDE ===

	# Dr. Temporal (near suburban portal) — uses dedicated sprite_archetype
	# rather than the generic "mysterious" NPC type so other mysterious NPCs
	# (if any) keep their procedural fallback.
	# ui_accept is the EAST face, so a frozen "press A" was right on Nintendo only; {confirm} resolves when he SPEAKS, so a pad plugged in mid-visit is named.
	var temporal = _create_npc("Dr. Temporal", "mysterious", Vector2(26 * TILE_SIZE, 15 * TILE_SIZE), [
		"This device materialized overnight... it hums with a '16-bit' frequency.",
		"My instruments detect suburban housing developments on the other side.",
		"Strip malls. Parking lots. The horror.",
		"Step on the pad and press {confirm} to activate. If you dare."
	])
	if transitions.get_node_or_null("SuburbanPortal") == null:  # built earlier in this village's setup, and only once Mordaine has fallen
		temporal.dialogue_lines = [
			"My instruments say something will be standing here. Right here. I have cleared a space for it.",
			"They won't say what. They won't say when. They say 'after'.",
			"I asked them after WHAT. The needle bent.",
			"You're standing in the spot, actually. ...No, stay. It won't be today."
		]
	temporal.sprite_archetype = "dr_temporal"
	npcs.add_child(temporal)

	_setup_working_villagers(_after_cave_done, _chancellor_gone)

	# === WANDERING VILLAGERS ===
	# Three ambient NPCs walk short loops to make the village feel lived-in.
	# Each uses a 4-frame walk-cycle archetype shipped in bb60068 (head-locked).
	# Patrol paths chosen to stay on cobblestone rows 5/11/16/20 which are
	# clear of buildings (W/H/I/A/P/G/B/F tiles); WanderingNPC has no
	# collision check, so a path that crosses a wall looks like the NPC
	# is phasing through it. Fixed 2026-05-03 after audit.

	# Wandering merchant — short horizontal patrol on the row-11 path,
	# between the fountain and the right-side path junction.
	var market_loop: Array[Vector2] = [
		Vector2(19 * TILE_SIZE, 15 * TILE_SIZE),
		Vector2(28 * TILE_SIZE, 15 * TILE_SIZE),
	]
	_on_shift(false, func(): return _create_wandering_npc(
		"Wandering Merchant", "merchant", "Wares! Wonders! Wholly unwise purchases!", market_loop, "merchant", "merchant"))

	# Patrolling guard — north horizontal path at row 5 (clear from x=10
	# through x=20 between the magic / armor shops and the weapon shop).
	var patrol_loop: Array[Vector2] = [
		Vector2(17 * TILE_SIZE, 8 * TILE_SIZE),
		Vector2(28 * TILE_SIZE, 8 * TILE_SIZE),
	]
	var patroller = _create_wandering_npc(
		"Patroller Sven",
		"guard",
		"Eyes peeled, traveler. The world isn't getting safer.",
		patrol_loop,
		"guard",
		"guard"
	)
	npcs.add_child(patroller)

	# Wandering scholar — south horizontal path at row 16, between the
	# bottom-row buildings. Clear path from x=10 through x=22.
	var scholar_loop: Array[Vector2] = [
		Vector2(19 * TILE_SIZE, 21 * TILE_SIZE),
		Vector2(28 * TILE_SIZE, 21 * TILE_SIZE),
	]
	var wandering_scholar = _create_wandering_npc(
		"Apprentice Vex",
		"scholar",
		"Lost my notes again. Have you seen any loose parchment?",
		scholar_loop,
		"scholar",
		"scholar"
	)
	npcs.add_child(wandering_scholar)

	# Rotha — the artist's first overworld villager (2026-10-08 drop), on the open lower-left ground, clear of the exit road and the other loops.
	var rotha_loop: Array[Vector2] = [
		Vector2(3 * TILE_SIZE, 27 * TILE_SIZE),
		Vector2(10 * TILE_SIZE, 27 * TILE_SIZE),
	]
	var rotha = _create_wandering_npc(
		"Rotha",
		"rotha",
		"Everyone here walks the same four steps and calls it a life. I at least vary the route.",
		rotha_loop,
		"villager",
		"rotha"
	)
	npcs.add_child(rotha)

	# Roy — the artist's second overworld villager (2026-10-11 drop), on the lower-right green opposite Rotha, clear of the crate and barrel at (24-25, 24) with a tile to spare.
	var roy_loop: Array[Vector2] = [
		Vector2(35 * TILE_SIZE, 28 * TILE_SIZE),
		Vector2(39 * TILE_SIZE, 28 * TILE_SIZE),
	]
	var roy = _create_wandering_npc(
		"Roy",
		"roy",
		"I walk this side. Rotha walks that side. We have never discussed it.",
		roy_loop,
		"villager",
		"roy"
	)
	npcs.add_child(roy)

	# Kid Acrees — the artist's third overworld villager (2026-10-13 drop), on the grass north of the stall and cart.
	var acrees_loop: Array[Vector2] = [
		Vector2(29 * TILE_SIZE, 23 * TILE_SIZE),
		Vector2(37 * TILE_SIZE, 23 * TILE_SIZE),
	]
	var acrees = _create_wandering_npc(
		"Kid Acrees",
		"kid_acrees",
		"Mom says I can walk as far as the cart. The cart has never moved, so that's not very far.",
		acrees_loop,
		"villager",
		"kid_acrees"
	)
	npcs.add_child(acrees)

	# Granny Kaya — the artist's fourth overworld villager (2026-10-15 drop), on the grass just south of the fountain.
	var kaya_loop: Array[Vector2] = [
		Vector2(16 * TILE_SIZE, 16 * TILE_SIZE),
		Vector2(23 * TILE_SIZE, 16 * TILE_SIZE),
	]
	var kaya = _create_wandering_npc(
		"Granny Kaya",
		"granny_kaya",
		"Sixty years I've watched that fountain. Not once has it done anything interesting. I keep my hopes up.",
		kaya_loop,
		"villager",
		"granny_kaya"
	)
	npcs.add_child(kaya)

	# Bill — the artist's fifth overworld villager (2026-10-25 drop), pacing the open grass along the south wall, sword on his back.
	var bill_loop: Array[Vector2] = [
		Vector2(32 * TILE_SIZE, 31 * TILE_SIZE),
		Vector2(37 * TILE_SIZE, 31 * TILE_SIZE),
	]
	var bill = _create_wandering_npc(
		"Bill",
		"bill",
		"I walk the south wall. Nobody asked me to. Nobody's asked me to stop, either.",
		bill_loop,
		"villager",
		"bill"
	)
	npcs.add_child(bill)

	# The Village Knight — the artist's sixth overworld villager (2026-11-03 drop), on watch along the south wall's west end.
	var knight_loop: Array[Vector2] = [
		Vector2(6 * TILE_SIZE, 31 * TILE_SIZE),
		Vector2(11 * TILE_SIZE, 31 * TILE_SIZE),
	]
	var knight = _create_wandering_npc(
		"Village Knight",
		"village_knight",
		"I stand watch over the south wall. The wall has not moved in eleven years. I consider this a success.",
		knight_loop,
		"villager",
		"village_knight"
	)
	npcs.add_child(knight)
	for walker in npcs.get_children():
		var later: Array = _WALKERS_LATER.get(str(walker.get("npc_name")), [])
		if not later.is_empty():
			walker.dialogue_hints = [{"flag": "rat_king_defeated", "text": later[0]}, {"flag": "world1_mordaine_defeated", "text": later[1]}]


## Spawn a QuestChicken for the one_chicken_problem 7-catch puzzle.
func _place_chicken(chicken_id: String, pos: Vector2, catch_line: String = "") -> void:
	var ChickenScript = load("res://src/exploration/QuestChicken.gd")
	if ChickenScript == null:
		return
	var hen = ChickenScript.new()
	hen.chicken_id = chicken_id
	hen.catch_line = catch_line
	hen.position = pos
	npcs.add_child(hen)


## Phil's notebook. Re-invoked on every open -- reads live corruption so the book
## degrades with the player's own file rather than on a story track.
func _phil_notebook_entries() -> Array:
	var c: float = GameState.corruption_level if GameState else 0.0
	var pages: Array = [
		"Things I have noticed, in the order I noticed them.\nNumbered so I can tell when one goes missing.\n\nThey do.",

		{"heading": "Entry 4", "body": "The inn sign has been repainted. I asked the keeper when. She said it has not been repainted in eleven years.\n\nI looked again and she was right. I want it recorded that for one moment she was wrong, and that the moment was mine and not hers."},

		{"heading": "Entry 7", "body": "Carried the water up from the well the way I always carry it. Arrived tired the way I never arrive.\n\nNothing about the well changed. Nothing about the hill changed. Something about the carrying did."},

		{"heading": "Entry 11", "body": "Walked the east road. Four things wanted a fight.\n\nWalked it again the next day, same hour: six. The road is the same length. I have started counting, because counting is the part I can still do."},
	]

	if c >= 0.15:
		pages.append_array([
			{"heading": "Entry 12, or 13", "body": "Held back to gather myself before acting, the way everyone does, the way I have done ten thousand times. Got less out than I put in.\n\nDid it again. Got more out than I put in. I did not do anything differently either time.\n\nI have stopped relying on the gathering."},

			{"heading": "Entry 19", "body": "Said the words right. I am certain I said them right.\n\nSomething else happened. Not nothing -- something else. It looked the same going out.\n\nI do not know how to check a thing that looks the same going out."},
		])

	if c >= 0.4:
		pages.append_array([
			{"heading": "Entry 23", "body": "Tired earlier than yesterday."},
			{"heading": "Entry 24", "body": "Same."},
			{"heading": "Entry 26", "body": "Same."},
			{"heading": "Entry 31", "body": "The well is a good place to sit, because you can see who is coming and they think you are resting."},
		])

	if c >= 0.6:
		pages.append_array([
			{"heading": "Entry 31, some pages later, in a different hand", "body": "The well is a good place to sit, because you can see who is coming and they think you are resting."},

			{"heading": "Entry 34", "body": "Ask about the mountain."},
		])

	pages.append_array([
		{"heading": "Entry 40", "body": "If you are reading this and you are not me, that is the arrangement. I write things down and then I give them to somebody who can hold them.\n\nThe paper by the well is not this. Do not confuse them. That one I do not understand. This one I understand exactly.\n\nThis one is only the list of what it costs."},

		{"heading": "Entry 41", "body": "The scholar says the corruption is in the forest.\n\nHe is right. He has not said where else it is, because he has not looked at anyone recently."},
	])
	return pages


## What the walkers say once the Rat King has fallen, and once the Chancellor has. Until then each keeps the line set where they are made.
const _WALKERS_LATER := {
	"Patroller Sven": ["Quiet road last night. I don't trust it. I'm enjoying it, but I don't trust it.",
		"Nothing to report. I wrote that down, and then I remembered nobody collects the reports."],
	"Apprentice Vex": ["Found my notes. The rats had been using them. They'd corrected the spelling.",
		"The castle is giving back everything it confiscated. Eleven boxes of my notes. I'd only lost nine."],
	"Rotha": ["The road's open again, so I've added a fifth step. Don't tell Roy.",
		"The Chancellor had my route on file. Every step, with the times. I've started skipping."],
	"Roy": ["Rotha has a fifth step now. We have not discussed it.",
		"I waved at Rotha today. Rotha waved back. We will not be discussing it."],
	"Kid Acrees": ["The cart has two wheels now. Mom changed the rule to 'as far as the wall'. She saw me looking at the wheels.",
		"Mom says I can walk as far as the castle road. I asked if the castle can walk as far as me. She's thinking about it."],
	"Granny Kaya": ["The fountain did something. It went 'glup'. Sixty years, and I was looking the other way.",
		"The castle wants to know what has changed here in sixty years. I told them about the 'glup'."],
	"Bill": ["Somebody asked me to keep walking the south wall. Officially. I nearly stopped.",
		"The castle sent word that I can stop now. Nobody ever asked me to stop before. I'm thinking it over. While walking."],
	"Village Knight": ["The wall still hasn't moved. You went and moved a king. We each serve in our own way.",
		"The castle asked me to come and guard something important. I told them about the wall."],
}


## People with something to do, on the lawns nobody stood on; by night they have gone home and the lamplighter walks the square.
## [name, type, look, cell, lines before the cave, after it, after Mordaine]
const _WORKING_VILLAGERS := [
	["Berit", "villager", "old_woman", Vector2i(23, 18), [
		"Mind the washing. That's the Elder's other robe. He has two, and he'd like it known.",
		"The well water used to be good for linen. Lately it comes up cold enough to hum."
	], [
		"Whites are coming up white again. I'm not saying that was you. I'm saying it was Tuesday.",
		"Five sets of cave clothes, if I'm any judge. Leave them by the well. No charge. Well. Some charge."
	], [
		"The castle sent its sheets down. Four hundred years of sheets.",
		"They asked nicely. Nobody up there has ever asked nicely."
	]],
	["Market Seller Odette", "merchant", "young_woman", Vector2(20, 25), [
		"Turnips and onions. The rest is a list of things I don't have.",
		"The carts stopped coming three weeks ago. I still set out the empty baskets. It looks like optimism."
	], [
		"A cart came! With wheels! Please buy some cheese.",
		"I don't know whose cheese it was. I have decided not to know."
	], [
		"Somebody from the castle bought ONE onion and said thank you. I had to sit down.",
		"No more ledger at the gate. I sold a turnip this morning and nobody wrote it down."
	]],
	["Gardener Nessa", "villager", "farmer", Vector2i(7, 28), [
		"Beans here, cabbages there, and that bit is where I shout at the hens.",
		"Something's been at the roots. From underneath. I've stopped planting carrots. It felt like feeding it."
	], [
		"The roots are quiet. I put in a row of carrots, to be brave.",
		"If you find a hen in the beans, it's Aldwick's. If you find seven, tell me first."
	], [
		"She taxed by the row, you know. So everyone planted one very long row.",
		"I'm going to dig a second row. Just because."
	]],
	["Wheelwright Corbin", "villager", "old_man", Vector2i(32, 27), [
		"Chewed. Not cracked, not split. CHEWED. In forty years I've never had to order a wheel by flavour.",
		"Marta wants it by Friday. I told her Friday was up to the rats."
	], [
		"Two wheels, round as the day they were cut. Go on, give it a push. Not that hard.",
		"No teeth marks in nine days. I'm nearly out of work. Thank you, I think."
	], [
		"They want new axles for the castle carts. Paid in advance. In ADVANCE.",
		"I bit the coin. It's a habit now."
	]],
]


## What people here work at and what the texts describe. Marta's cart and the bunting follow the same flags as the words.
func _set_the_little_things() -> void:
	var road_is_safe: bool = ReadableProp._has_happened("rat_king_defeated")
	_set_piece("kneeling_knight", Rect2i(16, 10, 3, 1))
	if _set_piece("cart_mended" if road_is_safe else "cart_broken", Rect2i(35, 25, 2, 1)) == null:
		_add_prop(VillagePropScript.Kind.CART, Vector2i(35, 25))
	if not road_is_safe:
		_set_piece("cart_wheel", Rect2i(33, 27, 1, 1))
	# One row below the marks where the Fighter and the Cleric see the castle appear.
	_set_piece("washing_line", Rect2i(18, 19, 3, 1))
	_set_piece("bean_rows", Rect2i(8, 30, 3, 1))
	_set_piece("inn_notice", Rect2i(8, 13, 2, 1), false, 22.0)
	if ReadableProp._has_happened("world1_mordaine_defeated"):
		# From stall to stall over seven cells; only the pole in the middle stops anybody.
		if _set_piece("bunting", Rect2i(19, 25, 7, 1), false) != null:
			_block_cells(Rect2i(22, 25, 1, 1))


## This village's drawing of a thing that owns its own script; null when there is none.
func _named_art(piece: String) -> Texture2D:
	var path: String = VillagePropScript.prop_art_path(piece, "", VillagePropScript.village_art_key(_get_area_id()))
	return load(path) if path != "" else null


## The hoop he runs behind.
func _with_a_hoop(boy: Node2D) -> Node2D:
	var path: String = VillagePropScript.prop_art_path("hoop", "", VillagePropScript.village_art_key(_get_area_id()))
	if path != "":
		var hoop := Sprite2D.new()
		hoop.name = "Hoop"
		hoop.texture = load(path)
		hoop.position = Vector2(18, 6)
		boy.add_child(hoop)
	return boy


## Crowns are three tiles wide and three high, so each stands where nothing is behind it; one golden tree in the village.
## In twos and threes and at house corners, with bare hedge between: an even row along the edge reads as a park.
const _PLANTS := [
	["tree_deep", Vector2i(4, 5)], ["bush_pink", Vector2i(3, 5)],
	["tree", Vector2i(40, 7)],
	["tree_gold", Vector2i(4, 14)], ["bush", Vector2i(5, 15)],
	["tree_deep", Vector2i(39, 14)], ["bush_pink", Vector2i(38, 15)],
	["bush", Vector2i(17, 20)], ["bush_pink", Vector2i(6, 21)], ["bush", Vector2i(31, 24)],
	["tree", Vector2i(40, 27)], ["tree_deep", Vector2i(39, 30)], ["bush_pink", Vector2i(38, 31)],
	["tree", Vector2i(4, 30)], ["bush", Vector2i(3, 31)],
	["poplar", Vector2i(12, 30)], ["poplar", Vector2i(31, 30)],
]


func _setup_working_villagers(after_cave: bool, chancellor_gone: bool) -> void:
	var round_of_lamps: Array[Vector2] = [Vector2(19 * TILE_SIZE, 15 * TILE_SIZE), Vector2(28 * TILE_SIZE, 15 * TILE_SIZE)]
	_on_shift(true, func(): return _create_wandering_npc("Lamplighter Tam", "young_man",
		"Five lamps. I light them, I walk round, and by the fifth the first wants me again. It's nice to be wanted.",
		round_of_lamps, "young_man", "villager"))
	for w in _WORKING_VILLAGERS:
		_on_shift(false, _working_villager.bind(w, after_cave, chancellor_gone))
	var hoop: Array[Vector2] = [Vector2(19 * TILE_SIZE, 20 * TILE_SIZE), Vector2(22 * TILE_SIZE, 20 * TILE_SIZE)]
	_on_shift(false, func(): return _with_a_hoop(_create_wandering_npc("Hoop Boy Wim", "child",
		"I can go all the way there AND back. I've done it nine hundred times. Nobody's told me what it's for.", hoop, "child", "child")))


func _working_villager(w: Array, after_cave: bool, chancellor_gone: bool) -> Node2D:
	var lines: Array = w[6] if chancellor_gone else (w[5] if after_cave else w[4])
	var npc = _create_npc(str(w[0]), str(w[1]), Vector2(w[3] * TILE_SIZE), lines.duplicate())
	npc.sprite_archetype = str(w[2])
	return npc
