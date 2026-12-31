extends DragonCave
class_name NullChamberScene

## Null Chamber — W6 Abstract dungeon.
## Three rooms that dispute their own existence. The Curator archives
## what's been removed; you are the only thing still being rendered.

func _init() -> void:
	cave_name = "Null Chamber"
	cave_id = "null_chamber"
	boss_id = "masterite_curator_abstract"
	boss_flag_key = "null_chamber_cleared"
	boss_cutscene_id = "world6_null_chamber_boss"
	# Its three sibling masterite dungeons all declare this; without it world5_curator_defeat is unreachable.
	defeat_cutscene_flags = ["cutscene_flag_curator_abstract_defeated"]
	total_floors = 3
	overworld_exit_spawn = "catalog"
	overworld_exit_map = "abstract_overworld"
	unlock_story_flag = "w6_dungeon_cleared"

	# struktured 2026-10-07 ("we need more maze complexity"): stays modest by design (Vertex
	# Apex is the true minimalist finale) -- a portal pair, a lever, a maybe-chest, now real mazes.
	floor_layouts = {
		1: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MU..M............aMM",
			"MMM.M.MMMMMMM.M.MMMM",
			"M...M.....M...M...MM",
			"M.MMMMMMM.M.M.MMM.MM",
			"M...........M...M.MM",
			"MMMMMMMMMMMMMMM.M.MM",
			"M..........aM...M.MM",
			"M.MMMMM.M.MMM.MMM.MM",
			"M.M.....M.M...MT..MM",
			"M.M.MMMMM.M.MMMMM.MM",
			"M...M.....M.M.....MM",
			"M...MMMMMMM.M.M.M.MM",
			"MDM...........M...MM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
		2: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMT..M..........LMTM",
			"MMMM.M..MM.MMMMM.MMM",
			"MM...MDM.........MMM",
			"MM.M.MMM.MMMMMMMMMMM",
			"MM.M...M.........MMM",
			"MM.M.M.MMMMMMMMM.MMM",
			"MM.M.M.........M.MMM",
			"MM.M.MMMMMMMMM.M.MMM",
			"MM.M.....M.M...M.MMM",
			"MM.MMMMM.M.M.MMM.MMM",
			"MM..U....M.......MMM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
		3: [
			"MMMMMMMMMMMMMMMMMMMM",
			"M..................M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M.........B........M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M.........D........M",
			"M..................M",
			"MMMMMMMMMMMMMMMMMMMM",
		],
	}

	floor_spawn_points = {
		1: {"entrance": Vector2(2, 12)},
		2: {"entrance": Vector2(7, 3)},
		3: {"entrance": Vector2(3, 7)},
	}

	floor_encounter_pools = {
		1: ["null_entity", "forgotten_variable"],
		2: ["null_entity", "forgotten_variable", "empty_set", "the_absence"],
		3: [],
	}

	# sw0: floor2's lever (16,2) -- flips open the door at (17,2) to an uncatalogued chest. Entirely optional.
	switch_effects = {"sw0": {"flip": [[17, 2]]}}
	trap_chests = ["null_chamber_f2_c1"]
	forced_item_chests = {
		"null_chamber_f1_c0": "void_dust",
	}


func _get_boss_intro_dialogue() -> Array:
	return [
		"The room does not exist. You are standing in the citation of a",
		"room that used to exist. The walls are parenthetical.",
		"",
		"A figure steps out of a footnote. They are holding a label maker.",
		"",
		"Masterite Curator: 'Everything you've collected — I removed from",
		"the registry. You're welcome.'",
		"",
		"Hero: 'Why?'",
		"",
		"Masterite Curator: 'Inventory shrinkage. No surface area. Clean.'",
		"Masterite Curator: 'You are the last unoptimized thing.'",
		"Masterite Curator: *raises the label maker*",
		"Masterite Curator: 'Hold still. This won't take.'",
	]


func _get_music_area_id() -> String:
	return "abstract_dungeon"


## Phase-4 tileset: void/geometry, not the medieval cave look.
func _char_to_tile_type(char: String) -> int:
	return _remap_wall_floor(char, TileGeneratorScript.TileType.ABSTRACT_WALL, TileGeneratorScript.TileType.ABSTRACT_FLOOR)


func _get_dungeon_ambient() -> Color:
	return Color(0.22, 0.19, 0.32)


## Torch: no source, just the parts still being rendered
func _get_torch_tint() -> Color:
	return Color(0.90, 0.86, 0.98)


func _get_ambient_fx_theme() -> String:
	return "shadow"


const _LORE := {
	1: [
		{"pos": Vector2(1, 12), "text": "Two doors that lead to the same nowhere. Take whichever one you already took."},
	],
	2: [
		{"pos": Vector2(6, 3), "text": "A locked door implies a locked thing. The Curator finds this reasoning charming."},
	],
	3: [
		{"pos": Vector2(4, 7), "text": "You are the only thing in this room still being rendered."},
	],
}


func _setup_transitions_for_floor(floor_num: int) -> void:
	super._setup_transitions_for_floor(floor_num)
	for entry in (_LORE.get(floor_num, []) as Array):
		var sign := Signpost.new()
		sign.sign_text = str(entry["text"])
		sign.position = _signpost_position(Vector2i(entry["pos"] as Vector2), floor_num, sign.sign_text)
		transitions.add_child(sign)
