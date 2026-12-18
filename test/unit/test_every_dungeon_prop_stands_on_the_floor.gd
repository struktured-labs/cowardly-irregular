extends GutTest

## The sign and save-crystal fixes found the same mistake twice: a dungeon object placed at a fixed pixel offset or a
## cell CORNER rather than on a checked floor cell. This walks every floor of every dungeon and checks every chest,
## save crystal and quest examine point: centred on a cell, and that cell is not a wall.

const DUNGEON_DIR := "res://src/maps/dungeons"
## WhisperingCave predates DragonCave and extends Node2D, so the source scan cannot find it by its base class.
const NOT_A_DRAGON_CAVE_BUT_A_DUNGEON := ["res://src/maps/dungeons/WhisperingCave.gd"]
## Read from the folder: the hand list this replaced missed RivetRowTunnels, VertexAntechamber and VertexApex.
static func _dungeons() -> Array:
	var out: Array = NOT_A_DRAGON_CAVE_BUT_A_DUNGEON.duplicate()
	for f in DirAccess.get_files_at(DUNGEON_DIR):
		if f.ends_with(".gd") and FileAccess.get_file_as_string(DUNGEON_DIR + "/" + f).begins_with("extends DragonCave"):
			out.append(DUNGEON_DIR + "/" + f)
	out.sort()
	return out
## Layout chars that draw as wall until a puzzle opens them (DragonCave._char_to_tile_type).
const WALL_CHARS := ["M", "G", "Z", "V", "F", "N", "O", "W"]

var _saved_constants: Dictionary = {}


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true) if GameState else {}


func after_each() -> void:
	if GameState:
		GameState.game_constants = _saved_constants.duplicate(true)


func test_every_prop_is_centred_on_a_floor_cell() -> void:
	var checked := 0
	var dungeons := _dungeons()
	assert_true(dungeons.size() >= 15, "CONTROL: the folder scan found the dungeons (%s)" % str(dungeons))
	for named in ["RivetRowTunnels.gd", "VertexApex.gd", "WhisperingCave.gd"]:
		assert_has(dungeons, DUNGEON_DIR + "/" + named, "CONTROL: the scan reaches " + named)
	for path in dungeons:
		var vp := SubViewport.new()
		vp.size = Vector2i(64, 64)
		add_child_autofree(vp)
		var cave = load(path).new()
		vp.add_child(cave)
		await get_tree().process_frame
		var tile: int = cave.TILE_SIZE
		for f in range(1, int(cave.total_floors) + 1):
			cave._generate_map_for_floor(f)
			cave._setup_transitions_for_floor(f)
			var rows: Array = cave.floor_layouts.get(f, cave.floor_layouts.get(1, []))
			for c in cave.transitions.get_children():
				if c.is_queued_for_deletion() or not (c is SavePoint or c is TreasureChest or c is QuestExaminePoint):
					continue
				checked += 1
				var cell := Vector2i(c.position / tile)
				var ch := "?"
				if cell.y >= 0 and cell.y < rows.size() and cell.x >= 0 and cell.x < str(rows[cell.y]).length():
					ch = str(rows[cell.y])[cell.x]
				var label := "%s floor %d %s at %s" % [path.get_file(), f, c.get_class() if c.get_script() == null else c.get_script().get_global_name(), str(c.position)]
				assert_false(ch in WALL_CHARS or ch == "?", "%s stands on a wall cell '%s'" % [label, ch])
				assert_eq(c.position, (Vector2(cell) + Vector2(0.5, 0.5)) * tile, "%s sits at a cell centre" % label)
	assert_gt(checked, 30, "CONTROL: the walk reached real props (%d)" % checked)
