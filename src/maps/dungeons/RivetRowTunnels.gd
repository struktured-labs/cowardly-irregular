extends DragonCave
class_name RivetRowTunnelsScene

## Rivet Row's maintenance tunnels (W4): the map three W4 quests were written against. No boss; floor 1 runs hot, floor 2 is the older Cogsworth-era section.

const _EXAMINE_PACK := "res://data/examine_texts.json"
## The Below Specification giver, at the hot section.
const JUNCTION_ID := "rat_patrol_junction"
const JUNCTION_MARK := [1, Vector2(6, 8)]
## What opens the hatch in Rivet Row: world3_orrery gives the key; the blueprint is the quests' other route, not yet an item.
const KEY_ITEMS := ["cogsworth_calibration_key", "redundant_blueprint"]


## Any member counts, so reordering the party cannot lock the hatch.
static func party_holds_a_key(party: Array) -> bool:
	for member in party:
		if member == null or not ("inventory" in member):
			continue
		for iid in KEY_ITEMS:
			if int((member.inventory as Dictionary).get(iid, 0)) > 0:
				return true
	return false


func _init() -> void:
	cave_name = "Rivet Row Maintenance Tunnels"
	cave_id = "rivet_row_tunnels"
	boss_id = ""
	boss_flag_key = "rivet_row_tunnels_cleared"
	total_floors = 2
	overworld_exit_spawn = "from_tunnels"
	overworld_exit_map = "rivet_row_village"
	floor_layouts = {
		1: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MU.....MMMMMMMMMMMMM",
			"MMM....MMMMMMMMMMMMM",
			"MMMMMM.......MMMMMMM",
			"MMMMMMMMMMMM.MMMMMMM",
			"MM.........M.MMMMMMM",
			"MM.MMMMMMM.M.MMMMMMM",
			"MM.M.....M.M.......M",
			"MM.M.....M.MMMMMMM.M",
			"MM.M....TM.........M",
			"MM.MMM.MMMMMMMMM.M.M",
			"MM...............M.M",
			"MMMMMMMMMMMMMMMMMM.M",
			"MMMMMMMMMMMMMMMMMD.M",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
		2: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MM.............D..MM",
			"MM.MMMMMMM....MMMMMM",
			"MM.MMMMMMMMMMMMMMMMM",
			"MM......MMMMMMMMMMMM",
			"MMMMMMM.MMMMMMMMMMMM",
			"MM..........MMMMMMMM",
			"MM.MMMMMMMM.MMMMMMMM",
			"MM.M.....TM.MMMMMMMM",
			"MM.M......M.....MMMM",
			"MM.M......MMMM..MMMM",
			"MM.MMMM.MMMMMM..MMMM",
			"MM...........M..MMMM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
	}
	floor_spawn_points = {
		1: {"entrance": Vector2(5, 2)},
		2: {"entrance": Vector2(12, 3)},
	}
	floor_encounter_pools = {
		1: ["conveyor_gremlin", "toxic_sludge"],
		2: ["conveyor_gremlin"],
	}


func _get_music_area_id() -> String:
	return "industrial_dungeon"


func _char_to_tile_type(char: String) -> int:
	return _remap_wall_floor(char, TileGeneratorScript.TileType.INDUSTRIAL_WALL, TileGeneratorScript.TileType.INDUSTRIAL_FLOOR)


func _get_ambient_fx_theme() -> String:
	return "steam"


## Floor 1 runs hot; floor 2 is the cooler Cogsworth-era section.
func _get_dungeon_ambient() -> Color:
	return Color(0.46, 0.34, 0.28) if current_floor == 1 else Color(0.32, 0.36, 0.40)


func _get_torch_tint() -> Color:
	return Color(1.0, 0.62, 0.30)


func _setup_transitions_for_floor(floor_num: int) -> void:
	super._setup_transitions_for_floor(floor_num)
	var pack := _load_examine_pack()
	match floor_num:
		1:
			_add_quest_point("world4_below_specification", "quest_world4_below_specification_problem_identified", "tunnels_scorch", Vector2(4, 7), pack, floor_num)
			_add_quest_point("world4_form_exception_alpha", "quest_world4_form_exception_alpha_submitted", "tunnels_message_tube", Vector2(3, 5), pack, floor_num)
		2:
			_add_quest_point("world4_below_specification", "quest_world4_below_specification_cool_section_found", "tunnels_cool_section", Vector2(7, 7), pack, floor_num)
			_add_quest_point("world4_below_specification", "quest_world4_below_specification_beacon_placed", "tunnels_beacon_niche", Vector2(15, 11), pack, floor_num)
			_add_quest_point("world4_the_watercolors", "quest_world4_the_watercolors_archive_reached", "tunnels_archive_placard", Vector2(6, 10), pack, floor_num)
	if int(JUNCTION_MARK[0]) == floor_num and _junction_is_out():
		_place_junction(pack.get(JUNCTION_ID, {}) if pack.get(JUNCTION_ID, {}) is Dictionary else {}, floor_num)


## One custom step's point; its words come from the examine pack under key.
func _add_quest_point(quest_id: String, flag: String, key: String, cell: Vector2, pack: Dictionary, floor_num: int) -> void:
	var entry: Dictionary = pack.get(key, {}) if pack.get(key, {}) is Dictionary else {}
	if str(entry.get("text", "")) == "":
		push_warning("[%s] quest point '%s' has no authored text; placing nothing rather than a silent examine" % [cave_id, key])
		return
	var point := QuestExaminePoint.new()
	point.name = "Quest_" + key
	point.quest_id = quest_id
	point.flag = flag
	point.examine_text = str(entry.get("text", ""))
	point.idle_text = str(entry.get("idle", ""))
	point.position = _sign_position(Vector2i(cell), floor_num)
	transitions.add_child(point)


## Below Specification's giver.spawn_flag: the rats appear after W4 chapter 2.
func _junction_is_out() -> bool:
	var gs = get_node_or_null("/root/GameState")
	return gs != null and gs.is_story_flag_set("cutscene_flag_world4_chapter2_complete")


func _place_junction(entry: Dictionary, floor_num: int) -> void:
	var npc := OverworldNPC.new()
	npc.name = "Junction_" + JUNCTION_ID
	npc.npc_id = "rat_patrol_junction"
	npc.npc_name = str(entry.get("name", "Clockwork Rat Patrol Junction"))
	npc.npc_type = "guard"  # not "mysterious": that is Orrery's look, and she is in this quest chain
	npc.sprite_archetype = "rat_patrol_junction"  # cowir-sprites' relay box with wind-up rats; falls back to procedural without it
	var lines: Array = []
	if str(entry.get("text", "")) != "":
		lines.append(str(entry["text"]))
	npc.dialogue_lines = lines
	npc.position = _person_position(Vector2i(JUNCTION_MARK[1] as Vector2), floor_num)
	transitions.add_child(npc)


## Only this map's entries, so a pack-wide key change cannot pull another scene's text in.
func _load_examine_pack() -> Dictionary:
	if not FileAccess.file_exists(_EXAMINE_PACK):
		push_warning("[%s] %s is missing" % [cave_id, _EXAMINE_PACK])
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(_EXAMINE_PACK))
	if not (parsed is Dictionary):
		return {}
	var mine: Dictionary = {}
	var all: Dictionary = (parsed as Dictionary).get("examines", {})
	for k in all.keys():
		if all[k] is Dictionary and str((all[k] as Dictionary).get("scene", "")) == cave_id:
			mine[str(k)] = all[k]
	return mine
