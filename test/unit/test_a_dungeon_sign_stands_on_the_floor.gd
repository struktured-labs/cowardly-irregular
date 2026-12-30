extends GutTest

## Every dungeon's lore sign was placed at `pos * TILE_SIZE` — a cell's top-left CORNER — so it straddled four cells and
## drew half in a wall or over the stairs (the W2 storm drain's two "→" signs flanking its ▼); the orientation signs used
## fixed offsets that landed inside maze walls. All of them now stand centred on a free plain-floor cell. Walks every
## floor of every dungeon that places signs and checks each live Signpost.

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

var _saved_constants: Dictionary = {}


func before_each() -> void:
	_saved_constants = GameState.game_constants.duplicate(true) if GameState else {}


func after_each() -> void:
	if GameState:
		GameState.game_constants = _saved_constants.duplicate(true)


func _signs(cave: Node) -> Array:
	var out: Array = []
	for c in cave.transitions.get_children():
		if c is Signpost and not c.is_queued_for_deletion():
			out.append(c)
	return out


func test_every_dungeon_sign_stands_centred_on_free_floor() -> void:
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
			var spawn_cells := {}
			for k in cave.spawn_points:
				if cave.spawn_points[k] is Vector2:
					spawn_cells[Vector2i(cave.spawn_points[k] / tile)] = k
			var used := {}
			for s in _signs(cave):
				var p: Vector2 = s.position
				var cell := Vector2i(p / tile)
				var label := "%s floor %d sign '%s'" % [path.get_file(), f, str(s.sign_text).substr(0, 24)]
				checked += 1
				assert_eq(p, (Vector2(cell) + Vector2(0.5, 0.5)) * tile, "%s sits at a cell centre, not a corner" % label)
				var ch := "?"
				if cell.y >= 0 and cell.y < rows.size() and cell.x >= 0 and cell.x < str(rows[cell.y]).length():
					ch = str(rows[cell.y])[cell.x]
				assert_true(ch in Signpost.SIGN_GROUND, "%s stands on plain floor, got '%s'" % [label, ch])
				assert_false(spawn_cells.has(cell), "%s is not on a spawn cell (%s)" % [label, str(spawn_cells.get(cell, ""))])
				assert_false(used.has(cell), "%s does not share a cell with another sign" % label)
				used[cell] = true
	assert_gt(checked, 60, "CONTROL: the walk reached real signs (%d)" % checked)


## The .946 Infernal Grotto picture: "▲ Pyrroth ⚠" stood two rows under another sign in one column, its words over that sign's post.
func test_no_two_signs_stand_inside_each_others_room() -> void:
	var room: Vector2i = (load("res://src/maps/dungeons/DragonCave.gd") as GDScript).get_script_constant_map().get("SIGN_ROOM", Vector2i.ZERO)
	assert_gt(room.y, 1, "CONTROL: a sign keeps more than one row clear (%s): a post two rows up still meets its words" % room)
	var pairs := 0
	for path in _dungeons():
		if path in NOT_A_DRAGON_CAVE_BUT_A_DUNGEON:
			continue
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
			var signs := _signs(cave)
			for i in signs.size():
				for j in range(i + 1, signs.size()):
					pairs += 1
					var d: Vector2i = Vector2i(signs[i].position / tile) - Vector2i(signs[j].position / tile)
					assert_false(absi(d.x) <= room.x and absi(d.y) <= room.y, "%s floor %d: '%s' and '%s' stand %s apart, inside a sign's room" % [path.get_file(), f, str(signs[i].sign_text).left(20), str(signs[j].sign_text).left(20), d])
	assert_gt(pairs, 30, "CONTROL: the walk reached floors with more than one sign (%d pairs)" % pairs)
