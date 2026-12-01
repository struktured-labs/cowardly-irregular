extends GutTest

## struktured 2026-11-30 (via cowir-main 29782): the Fire cave's own puzzle. Take flame from a lit brazier (F), carry
## it to a cold one (N) before it gutters, and that brazier lights for good and cools the lava beside it to a crust
## you can walk on. Without the flame a cold brazier does nothing.

const LAYOUTS := {
	1: ["MMMMMMMM", "MF.N.llM", "MMMMMMMM"],
}

var _saved: Dictionary = {}


func before_each() -> void:
	_saved = GameState.game_constants.duplicate(true)
	GameState.game_constants.erase("fire_dragon_cave_fire")


func after_each() -> void:
	GameState.game_constants = _saved.duplicate(true)


func _cave() -> DragonCave:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = FireDragonCaveScene.new()
	cave.floor_layouts[1] = LAYOUTS[1]
	cave.brazier_effects = {}  # ids are a global scan: this fixture's floor 1 would borrow the real cave's authored crust lists
	vp.add_child(cave)
	cave.current_floor = 1
	cave.tile_map.clear()
	cave._generate_map_for_floor(1)
	return cave


func _cold_id() -> String:
	for b in DungeonFire.scan_braziers(LAYOUTS):
		if not bool(b["eternal"]):
			return str(b["id"])
	return ""


func _eternal_id() -> String:
	for b in DungeonFire.scan_braziers(LAYOUTS):
		if bool(b["eternal"]):
			return str(b["id"])
	return ""


func test_the_floor_names_what_this_file_drives() -> void:
	var cave := _cave()
	assert_not_null(cave._fire_layer, "DragonCave builds a fire layer")
	for m in ["use_brazier", "carrying_flame", "lit_state", "rebuild_floor"]:
		assert_true(cave._fire_layer.has_method(m), "DungeonFire.%s must exist" % m)
	assert_ne(_cold_id(), "", "CONTROL: N scans as a cold brazier")
	assert_ne(_eternal_id(), "", "CONTROL: F scans as an eternal one")


func test_lighting_a_cold_brazier_crusts_only_the_lava_within_reach() -> void:
	var cold := _cold_id()
	assert_false(DungeonFire.is_crusted(LAYOUTS, {}, 1, Vector2i(5, 1), {}), "CONTROL: the lava is lava before")
	assert_true(DungeonFire.is_crusted(LAYOUTS, {}, 1, Vector2i(5, 1), {cold: true}), "a lit brazier crusts the lava two cells off")
	assert_false(DungeonFire.is_crusted(LAYOUTS, {}, 1, Vector2i(6, 1), {cold: true}), "and not the lava three cells off")
	assert_true(DungeonFire.is_crusted(LAYOUTS, {_cold_id(): {"crust": [[6, 1]]}}, 1, Vector2i(6, 1), {cold: true}), "an authored crust list wins")


func test_a_cold_brazier_needs_a_carried_flame() -> void:
	var cave := _cave()
	var said: String = cave._fire_layer.use_brazier(_cold_id())
	assert_string_contains(said, "needs a flame", "without a flame the cold brazier says so")
	assert_false(cave._fire_layer.lit_state().has(_cold_id()), "and stays cold")


func test_carrying_the_flame_lights_it_and_the_lava_stops_blocking() -> void:
	var cave := _cave()
	var lava := Vector2i(5, 1)
	var before: Vector2i = cave.tile_map.get_cell_atlas_coords(lava)
	cave._fire_layer.use_brazier(_eternal_id())
	assert_true(cave._fire_layer.carrying_flame(), "taking from the eternal brazier carries a flame")
	cave._fire_layer.use_brazier(_cold_id())
	assert_true(cave._fire_layer.lit_state().has(_cold_id()), "the cold brazier is lit")
	assert_ne(cave.tile_map.get_cell_atlas_coords(lava), before, "the lava cell beside it is repainted as crust")
	assert_eq(cave.tile_map.get_cell_atlas_coords(lava), cave._get_atlas_coords(TileGenerator.TileType.CAVE_FLOOR), "walkable floor")
	assert_true(GameState.game_constants.get("fire_dragon_cave_fire", {}).get("lit", []).has(_cold_id()), "and it stays lit across a save")


func test_a_drawn_strip_is_cut_into_its_frames() -> void:
	var img := Image.create(40, 6, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(10, 0, 10, 6), Color.RED)
	var fr := DungeonFire.strip_frames(ImageTexture.create_from_image(img), 4)
	assert_eq(fr.size(), 4, "four frames from a four-cell strip")
	assert_eq((fr[0] as Texture2D).get_width(), 10, "each a cell wide")
	assert_eq((fr[1] as Texture2D).get_image().get_pixel(0, 0), Color.RED, "and frame two is the second cell")
	assert_eq(DungeonFire.strip_frames(null, 4), [], "no art, no frames")


func test_without_drawn_art_the_painted_brazier_stands() -> void:
	if not DungeonFire.art_entry("brazier_cold").is_empty():
		pass_test("drawn art is present; the painted fallback is not in play")
		return
	var cave := _cave()
	var bowls := 0
	for m in cave._fire_layer._container.get_children():
		if str(m.get_meta(&"df_role", "")) == "brazier_cold":
			bowls += 1
			assert_false(bool(m.get_child(0).get_meta(&"df_drawn", true)), "the cold brazier falls back to the painted bowl")
	assert_gt(bowls, 0, "CONTROL: a cold brazier was built")


## A brazier drawn on a wall tile read as a block of rock with a bowl on it; it stands on floor and blocks with its own body.
func test_a_brazier_stands_on_floor_and_still_blocks() -> void:
	var cave := _cave()
	var cells := {}
	for b in DungeonFire.scan_braziers(LAYOUTS):
		var c: Vector2i = b["cell"]
		cells[(Vector2(c) + Vector2(0.5, 0.5)) * float(cave.TILE_SIZE)] = true
		assert_eq(cave._char_to_tile_type(str(LAYOUTS[1][c.y])[c.x]), TileGenerator.TileType.CAVE_FLOOR, "a brazier's cell draws as floor")
	assert_eq(cells.size(), 2, "CONTROL: both braziers were scanned")
	var bodies := 0
	for n in cave._fire_layer._container.get_children():
		if n is StaticBody2D and not n.is_queued_for_deletion():
			bodies += 1
			assert_true(cells.has(n.position), "a body stands at a brazier's cell centre")
			assert_eq(n.collision_layer & 1, 1, "on the layer the party collides with")
			assert_eq((n.get_child(0).shape as RectangleShape2D).size, Vector2(cave.TILE_SIZE, cave.TILE_SIZE), "and fills the cell")
	assert_eq(bodies, 2, "one body per brazier")
