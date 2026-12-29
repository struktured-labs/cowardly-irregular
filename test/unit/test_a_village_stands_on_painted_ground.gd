extends GutTest

## A village may draw its whole floor as one picture painted from its map rows. Paint only: tiles still decide walking.

const MANIFEST := "res://data/sprite_manifest.json"
const STAND_IN := "res://assets/sprites/buildings/medieval/harmonia_library.png"


class PaintedHarmonia extends "res://src/maps/villages/HarmoniaVillage.gd":
	var stale := false
	func _ground_art_entry() -> Dictionary:
		return {"path": "res://assets/sprites/buildings/medieval/harmonia_library.png",
			"map_sha256": "old" if stale else ground_rows_hash(_map_rows)}


class TiledHarmonia extends "res://src/maps/villages/HarmoniaVillage.gd":
	func _ground_art_entry() -> Dictionary:
		return {}


func _build(v: Node2D) -> Node2D:
	var vp := SubViewport.new()
	vp.world_2d = World2D.new()
	add_child_autofree(vp)
	vp.add_child(v)
	return v


func _fringe_count(v: Node2D) -> int:
	return v.overlay_map.get_used_cells().size()


func test_the_picture_replaces_the_ground_and_nothing_else() -> void:
	var v := _build(PaintedHarmonia.new())
	var ground: Sprite2D = v.get_node_or_null("PaintedGround")
	var over: TileMapLayer = v.get_node_or_null("TilesOverGround")
	assert_not_null(ground, "the picture is drawn")
	assert_not_null(over, "with the wall and the hedge over it")
	if ground == null or over == null:
		return
	assert_false(ground.centered, "from the map's top-left corner")
	assert_eq(ground.position, Vector2.ZERO, "tile (0, 0) is the picture's corner")
	assert_false(v.tile_map.visible, "the ground is drawn once")
	assert_true(v.tile_map.collision_enabled, "the hidden tiles still stop the player")
	assert_false(over.collision_enabled, "and stop him once")
	assert_lt(v.tile_map.get_index(), ground.get_index(), "picture above the tiles")
	assert_lt(ground.get_index(), over.get_index(), "walls above the picture")
	assert_lt(over.get_index(), v.cliff_map.get_index(), "cliffs above them all")
	var seen := {}
	for y in v._map_rows.size():
		for x in str(v._map_rows[y]).length():
			var letter: String = str(v._map_rows[y])[x]
			var drawn: bool = over.get_cell_source_id(Vector2i(x, y)) != -1
			seen[letter] = seen.get(letter, 0) + 1
			if drawn != "We".contains(letter):
				assert_true(false, "letter %s at %d,%d: tile over the picture = %s" % [letter, x, y, drawn])
	assert_gt(int(seen.get("F", 0)), 0, "control: the fountain has its solid basin")
	assert_gt(int(seen.get("H", 0)), 0, "control: and building blocks, which the picture runs under")


class WholePicture extends "res://src/maps/villages/HarmoniaVillage.gd":
	func _ground_art_entry() -> Dictionary:
		return {"path": "res://assets/sprites/buildings/medieval/harmonia_library.png",
			"map_sha256": ground_rows_hash(_map_rows), "walls_in_picture": true}


## Harmonia's picture already shows its wall, hedge, ledges and stairs: the old ones must not cover them, and must still stop the player.
func test_a_picture_with_its_own_walls_has_nothing_drawn_over_it() -> void:
	var v := _build(WholePicture.new())
	var over: TileMapLayer = v.get_node_or_null("TilesOverGround")
	assert_not_null(over, "control: the picture is drawn")
	if over == null:
		return
	for y in v._map_rows.size():
		for x in str(v._map_rows[y]).length():
			if over.get_cell_source_id(Vector2i(x, y)) != -1:
				assert_true(false, "a tile covers the picture at %d,%d" % [x, y])
	assert_false(v.cliff_map.visible, "the ledges are in the picture")
	assert_false(v.overlay_map.visible, "and so are the stairs and their shadows")
	var part := _build(PaintedHarmonia.new())
	assert_true(part.cliff_map.visible and part.overlay_map.visible, "control: a picture of the ground alone keeps them")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var faces := 0
	for c in v._face_cells:
		faces += 1
		var q := PhysicsPointQueryParameters2D.new()
		q.position = (Vector2(c) + Vector2(0.5, 0.5)) * 32.0
		assert_gt(v.get_world_2d().direct_space_state.intersect_point(q).size(), 0, "the unseen ledge at %s still stops the body" % str(c))
	assert_gt(faces, 50, "control: Harmonia has two ledges")


func test_walking_does_not_change() -> void:
	var painted := _build(PaintedHarmonia.new())
	var tiled := _build(TiledHarmonia.new())
	var open := 0
	for y in painted._map_rows.size():
		for x in str(painted._map_rows[y]).length():
			var c := Vector2i(x, y)
			assert_eq(painted._is_cell_walkable(c), tiled._is_cell_walkable(c), "walkability changed at %s" % str(c))
			open += int(tiled._is_cell_walkable(c))
	assert_gt(open, 300, "control: the village has ground to walk on")
	assert_null(tiled.get_node_or_null("PaintedGround"), "control: a village with no picture draws its tiles")
	assert_true(tiled.tile_map.visible, "control: and shows them")
	assert_lt(_fringe_count(painted), _fringe_count(tiled), "the tile fringe is left to the picture")


func test_a_picture_of_an_older_map_is_refused() -> void:
	var v := PaintedHarmonia.new()
	v.stale = true
	_build(v)
	assert_null(v.get_node_or_null("PaintedGround"), "a picture painted from other rows must not be drawn")
	assert_true(v.tile_map.visible, "the tiles draw the ground instead")


## Reds when a path moves and nobody repaints: the game would quietly fall back to tiles.
func test_every_shipped_picture_matches_todays_map() -> void:
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST)).get("ground_art", {})
	for area in rows:
		var stem := ""
		for part in str(area).split("_"):
			stem += part.capitalize()
		var v := _build((load("res://src/maps/villages/%s.gd" % stem) as GDScript).new())
		assert_false(v._painted_ground().is_empty(), "%s: repaint its ground from today's map rows (sha256 %s)" % [area, v.ground_rows_hash(v._map_rows)])
		var size: Vector2 = (load(str(rows[area]["path"])) as Texture2D).get_size()
		assert_eq(Vector2i(size), v._get_map_pixel_size(), "%s: the picture must cover the map exactly" % area)
	pass_test("%d ground pictures checked" % rows.size())


func test_roads_keep_the_village_obstacles_and_elevation_visible() -> void:
	var towns := {
		"Sandrift": "WOT", "Frosthold": "WTI", "Ironhaven": "WV", "Grimhollow": "WS",
		"MapleHeights": "Wfe", "Brasston": "WfeF", "RivetRow": "WV", "NodePrime": "WFc", "Vertex": "W",
	}
	for town in towns:
		var v := _build((load("res://src/maps/villages/%sVillage.gd" % town) as GDScript).new())
		var over: TileMapLayer = v.get_node_or_null("TilesOverGround")
		assert_not_null(over, "%s draws a road" % town)
		if over == null:
			continue
		assert_true(v.cliff_map.visible and v.overlay_map.visible, "%s keeps its ledges and stairs" % town)
		assert_true(v.tile_map.collision_enabled and not over.collision_enabled, "%s keeps one collision layer" % town)
		var seen := {}
		for y in v._map_rows.size():
			for x in str(v._map_rows[y]).length():
				var letter: String = str(v._map_rows[y])[x]
				seen[letter] = true
				var drawn := over.get_cell_source_id(Vector2i(x, y)) != -1
				if drawn != str(towns[town]).contains(letter):
					fail_test("%s tile %s at %d,%d drawn over road = %s" % [town, letter, x, y, drawn])
		for letter in str(towns[town]):
			assert_true(seen.has(letter), "%s includes %s" % [town, letter])


## The 8x6 pond became a paved square: people cross it, and only the fountain's basin and the kneeling knight stop them.
func test_the_fountain_square_can_be_crossed() -> void:
	var v := _build(TiledHarmonia.new())
	for y in range(10, 15):
		for x in range(16, 24):
			var basin: bool = x >= 18 and x <= 21 and (y == 12 or y == 13)
			var knight: bool = y == 10 and x <= 18
			assert_eq(v._is_cell_walkable(Vector2i(x, y)), not (basin or knight), "square cell %d,%d" % [x, y])
	var query := PhysicsPointQueryParameters2D.new()
	query.position = Vector2(20, 13) * 32.0
	await get_tree().physics_frame
	assert_gt(v.get_world_2d().direct_space_state.intersect_point(query).size(), 0, "the basin stops the body, not only the rule")
	var fountain: Node2D = null
	for b in v.buildings.get_children():
		if "fountain_name" in b:
			fountain = b
	assert_not_null(fountain, "control: the fountain stands")
	if fountain == null:
		return
	var reach := Rect2(fountain.position - fountain.reach_tiles * 16.0, fountain.reach_tiles * 32.0)
	for c in [Vector2(17, 12), Vector2(22, 13), Vector2(19, 11), Vector2(20, 14)]:
		assert_true(reach.has_point((c + Vector2(0.5, 0.5)) * 32.0), "the fountain can be read from beside it, at %s" % str(c))


## The painter's little path to the green house ran one row below its door, so the door opened onto grass.
func test_the_green_house_door_opens_onto_its_path() -> void:
	var v := _build(TiledHarmonia.new())
	var picture: Image = (load("res://assets/sprites/tiles/grounds/harmonia_village.png") as Texture2D).get_image()
	var door: Vector2i = v._examine_anchor_cell("harmonia_green_house")
	assert_eq(str(v._map_rows[door.y - 1])[door.x], "H", "control: the house stands right above the cell")
	var road := door
	while str(v._map_rows[road.y])[road.x] != "d" and road.x < 30:
		assert_true(_is_dirt(picture, road), "cell %s between the door and the road is painted as path" % str(road))
		road.x += 1
	assert_eq(str(v._map_rows[road.y])[road.x], "d", "control: the walk reached the road")
	assert_gt(road.x, door.x, "control: and there was a walk")
	assert_false(_is_dirt(picture, door + Vector2i(0, 2)), "control: the lawn below is not path")


func _is_dirt(picture: Image, cell: Vector2i) -> bool:
	var hits := 0
	for dy in range(12, 20, 2):
		for dx in range(12, 20, 2):
			var c := picture.get_pixel(cell.x * 32 + dx, cell.y * 32 + dy)
			hits += int(c.r > c.g + 0.1)
	return hits >= 12


func test_eldertree_keeps_its_trees_and_both_climbs_over_the_meadow() -> void:
	var v := _build(EldertreeVillageScene.new())
	var over := v.get_node_or_null("TilesOverGround") as TileMapLayer
	assert_not_null(over)
	if over == null:
		return
	assert_false(v.tile_map.visible)
	assert_true(v.tile_map.collision_enabled)
	assert_false(over.collision_enabled)
	assert_true(v.cliff_map.visible)
	assert_true(v.overlay_map.visible)
	var climbs := 0
	var wrong := []
	for c in v.tile_map.get_used_cells():
		var letter := str(v._map_rows[c.y])[c.x]
		if (over.get_cell_source_id(c) != -1) != (letter in "WT"):
			wrong.append(c)
		if letter == "/":
			climbs += 1
			assert_ne(v.overlay_map.get_cell_source_id(c), -1, "visible trunk climb at %s" % str(c))
	assert_eq(climbs, 2)
	assert_eq(wrong, [], "only trees and boundary walls cover the picture")
