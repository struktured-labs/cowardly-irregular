extends DragonCave
class_name AssemblyCoreScene

## Assembly Core — W4 Industrial dungeon.
## A three-floor descent through jammed conveyors, scrap pits, and a
## collapsed production line. The Masterite Warden runs the line and
## refuses to admit quota can ever be "enough".

func _init() -> void:
	cave_name = "Assembly Core"
	cave_id = "assembly_core"
	boss_id = "masterite_warden_industrial"
	boss_flag_key = "assembly_core_cleared"
	boss_cutscene_id = "world4_assembly_boss"
	# (Tick 105: defeat_cutscene removed. The W4 warden defeat plays via
	# the GameLoop gate on cutscene_flag_warden_industrial_defeated in
	# assembly_core.)
	total_floors = 4
	overworld_exit_spawn = "from_assembly"
	overworld_exit_map = "industrial_overworld"
	unlock_story_flag = "w4_dungeon_cleared"
	# Bridge to game_constants — GameLoop:876 gates world3_chapter4 on
	# `cutscene_flag_warden_industrial_defeated`. (Same bridge as
	# SuburbanUnderground; see 40c54ae for the underlying class of bug.)
	defeat_cutscene_flags = ["cutscene_flag_warden_industrial_defeated"]

	# struktured 2026-10-07 ("we need more maze complexity"): entrance maze -> plate-forced encounter + lever-vault maze -> portal-catwalk maze -> warden. Corridors are 1-wide throughout; the old open rooms are gone.
	floor_layouts = {
		1: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MU................MM",
			"MMMMMMMMMMMMMMM.M.MM",
			"M.....MTM...M.....MM",
			"M.MMM.M.M.M.M.MMMMMM",
			"M...M...M.M...MD..MM",
			"M.M.M.MMM.MMMMMM..MM",
			"MTM.M.M...M.......MM",
			"MMM.M.M.MMMMM.MMM.MM",
			"M...M.M.....M.M...MM",
			"M.M.M.MMMMM.M.MMMMMM",
			"M...M.M.....M.....MM",
			"M.M.M.M.MMMMMMMMM.MM",
			"M.M...............MM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
		2: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MM..............SMMM",
			"MM.MMMMM.MMM.MMMMMMM",
			"MM.....M.M.M....LMTM",
			"MMMMMM.M.M.MMMMM.MMM",
			"MM..UM.M.....M...MMM",
			"MM.MMM.MMMMMMM.M.MMM",
			"MM...M.M.......M.MMM",
			"MM.M.M.M.MMMMMMM.MMM",
			"MM.M.M.M...MDM...MMM",
			"MM.M.M.MMM.M...M.MMM",
			"MM.M.......M.....MMM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
		3: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MaMU.....aM.......MM",
			"M.MMM.M.MMM.MMMMM.MM",
			"M...M.M.........M.MM",
			"MMM.M.MMMMMMMMMMM.MM",
			"M.M.M.M...M.......MM",
			"M.M.M.M.M.M.MMMMM.MM",
			"M.M.....M...M.....MM",
			"M.M.MMMMMMMMM.MMMMMM",
			"M.....M.....M.M...MM",
			"M.MMM.M.M.M.M.M...MM",
			"M...M.M.M.M.M.MDM.MM",
			"MMM.M.M.M.MMM.MMM.MM",
			"M...M...M.........MM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
		4: [
			"MMMMMMMMMMMMMMMMMMMM",
			"M..................M",
			"M..................M",
			"M..................M",
			"M....MMMM..MMMM....M",
			"M....M........M....M",
			"M....M........M....M",
			"M.........B........M",
			"M....M........M....M",
			"M....M........M....M",
			"M....MMMM..MMMM....M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M.........D........M",
			"MMMMMMMMMMMMMMMMMMMM",
		],
	}

	floor_spawn_points = {
		1: {"entrance": Vector2(17, 6)},
		2: {"entrance": Vector2(13, 12)},
		3: {"entrance": Vector2(16, 10)},
		4: {"entrance": Vector2(3, 7)},
	}

	floor_encounter_pools = {
		1: ["conveyor_gremlin", "toxic_sludge"],
		2: ["conveyor_gremlin", "toxic_sludge", "assembly_line_automaton"],
		3: ["conveyor_gremlin", "assembly_line_automaton"],
		4: [],
	}

	# sw0: floor2's plate (16,2) -- forces an encounter when crossed. sw1: floor2's lever (16,4) -- optional bonus-vault door.
	switch_effects = {
		"sw0": {"trap": "encounter"},
		"sw1": {"flip": [[17, 4]]},
	}
	forced_item_chests = {
		"assembly_core_f1_c1": "scrap_metal",
		"assembly_core_f2_c0": "circuit_board",
	}


func _get_boss_intro_dialogue() -> Array:
	return [
		"The conveyor belts grind to a halt. The air smells like burnt oil.",
		"",
		"A man in a dented hardhat steps off the gantry. His clipboard is a",
		"shield. His pen is a stylus. His nametag reads WARDEN.",
		"",
		"Masterite Warden: 'Quota is 5000 units. We're at 4998.'",
		"Masterite Warden: 'You wandered in here during QUALIFYING MINUTES.'",
		"Masterite Warden: 'That is TWO DEFECTIVE UNITS.'",
		"",
		"Hero: 'We're not units.'",
		"",
		"Masterite Warden: 'Everything is a unit. That's the point.'",
		"Masterite Warden: 'Once you accept that, the line never stops.'",
		"Masterite Warden: *unclips a time clock and winds it back*",
		"Masterite Warden: 'We're going to work overtime.'",
	]


func _get_music_area_id() -> String:
	return "industrial_dungeon"


## Phase-4 tileset: concrete/hazard stripes, not the medieval cave look.
func _char_to_tile_type(char: String) -> int:
	return _remap_wall_floor(char, TileGeneratorScript.TileType.INDUSTRIAL_WALL, TileGeneratorScript.TileType.INDUSTRIAL_FLOOR)


const _LORE := {
	1: [
		{"pos": Vector2(7, 4), "text": "QUOTA REMINDER: the line does not stop for lunch. The line does not know what lunch is."},
		{"pos": Vector2(1, 6), "text": "A defective unit was here. Management assures you it has been 'processed'."},
	],
	2: [
		{"pos": Vector2(12, 11), "text": "INSPECTION CHECKPOINT AHEAD. Compliance is not optional. Neither, it turns out, is the corridor."},
	],
	3: [
		{"pos": Vector2(15, 10), "text": "The express portal skips the line. Management would very much like to know how you found it."},
	],
}


func _setup_transitions_for_floor(floor_num: int) -> void:
	super._setup_transitions_for_floor(floor_num)
	for entry in (_LORE.get(floor_num, []) as Array):
		var sign := Signpost.new()
		sign.sign_text = str(entry["text"])
		sign.position = _signpost_position(Vector2i(entry["pos"] as Vector2), floor_num, sign.sign_text)
		transitions.add_child(sign)
	_place_core_examines(floor_num)


## ---- The authored examine (data/examine_texts.json) ----

## `pipeline_gauge` has been authored since **2026-04-21** and read by nobody. It is the LAST of the
## pack's 26 entries to reach a player: the castle took 11, the villages 13, and this plus W6's
## footprint are the two that live in neither a village nor the castle.
##
## ⚠️ SECOND COPY OF THIS LOADER, DELIBERATELY. `CastleHarmonia` has the first, and lifting it into
## `DragonCave` so both inherit is the better shape — except that `test_the_castle_can_be_read`
## asserts the castle's OWN source names the pack, so the lift reds a guard on main and belongs in
## its own change. This repo's rule for exactly this situation is `GdSource`'s: a second copy is
## tolerated, **a third consumer moves it to the base class and deletes the copies.**
##
## 🔑 Floor 2 is the inspection checkpoint, which is where a gauge whose own tolerance is "under
## review" belongs — its neighbour sign reads "COMPLIANCE IS NOT OPTIONAL". The mark resolves
## through `_sign_position`, so it cannot land on a sign, a stair or another prop.
const _EXAMINE_PACK := "res://data/examine_texts.json"
const _EXAMINE_MARKS := {
	2: {"pipeline_gauge": Vector2(10, 8)},
}


## Only this dungeon's entries, so a pack-wide key change cannot pull another scene's text in.
func _load_examine_pack() -> Dictionary:
	if not FileAccess.file_exists(_EXAMINE_PACK):
		push_warning("[%s] %s is missing — the core keeps its signposts" % [cave_id, _EXAMINE_PACK])
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(_EXAMINE_PACK))
	if not (parsed is Dictionary):
		push_warning("[%s] %s did not parse" % [cave_id, _EXAMINE_PACK])
		return {}
	var all: Dictionary = (parsed as Dictionary).get("examines", {})
	var mine: Dictionary = {}
	for k in all.keys():
		var e = all[k]
		if e is Dictionary and str((e as Dictionary).get("scene", "")) == cave_id:
			mine[str(k)] = e
	return mine


## A mark with no authored entry, or an entry with no text, is SKIPPED WITH A WARNING rather than
## placed — a readable with nothing to read advertises a read it cannot give.
func _place_core_examines(floor_num: int) -> void:
	var authored: Dictionary = _load_examine_pack()
	for examine_id in (_EXAMINE_MARKS.get(floor_num, {}) as Dictionary).keys():
		var entry: Dictionary = authored.get(examine_id, {}) if authored.get(examine_id, {}) is Dictionary else {}
		if entry.is_empty():
			push_warning("[%s] examine '%s' has a cell but no authored entry" % [cave_id, examine_id])
			continue
		var text: String = str(entry.get("text", ""))
		if text == "":
			push_warning("[%s] examine '%s' is authored with no text" % [cave_id, examine_id])
			continue
		var prop := ReadableProp.new()
		prop.name = "Examine_" + str(examine_id)
		prop.position = _sign_position(Vector2i((_EXAMINE_MARKS[floor_num] as Dictionary)[examine_id] as Vector2), floor_num)
		prop.setup(str(entry.get("name", "Examine")), func(): return [text])
		transitions.add_child(prop)


## Ambient FX: factory floor: vents, not cave crystals.
func _get_ambient_fx_theme() -> String:
	return "steam"


## Ambient: work lamps on grey plant concrete
func _get_dungeon_ambient() -> Color:
	return Color(0.40, 0.36, 0.32)


## Torch: sodium work lamp
func _get_torch_tint() -> Color:
	return Color(1.0, 0.70, 0.28)
