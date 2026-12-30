extends GutTest

## struktured 2026-11-30 (via cowir-main 29699): the World Map was a list of worlds with percentages and no map.
## Confirm on a world's card now opens WorldAtlasView: that world's overworld drawn from its own map image, fogged
## where the party has not walked (WorldAtlas, saved in GameState.world_atlas), with the places seen and YOU ARE HERE.

const W := 2  ## Suburban: no landmark pixels and its progress flags are unset in a fresh test run
var _saved_atlas: Dictionary = {}
var _saved_world := 1
var _saved_consts: Dictionary = {}
var _saved_scale := 1.0


func before_each() -> void:
	_saved_atlas = GameState.world_atlas.duplicate(true)
	_saved_world = int(GameState.current_world)
	_saved_consts = GameState.game_constants.duplicate(true)
	_saved_scale = float(GameState.text_size_scale)
	GameState.world_atlas = {}
	for f in WorldMapMenu.PROGRESS_FLAGS[W] + WorldMapMenu.PROGRESS_FLAGS[1]:
		GameState.game_constants.erase(f)
	GameState.game_constants["cutscene_flag_world1_mordaine_defeated"] = true


func after_each() -> void:
	GameState.world_atlas = _saved_atlas
	GameState.current_world = _saved_world
	GameState.game_constants = _saved_consts
	GameState.set_text_size_scale(_saved_scale)


func _a_tile_of(world: int, ch: String) -> Vector2i:
	var rows: Array = WorldAtlas.rows(world)
	for y in rows.size():
		var x: int = str(rows[y]).find(ch)
		if x >= 0:
			return Vector2i(x, y)
	return Vector2i(-1, -1)


func test_the_floor_names_what_this_file_drives() -> void:
	for f in ["reveal", "is_tile_known", "places", "last_tile", "has_map", "rows", "map_size", "chunk_of"]:
		assert_true(WorldAtlas.new().has_method(f), "WorldAtlas.%s must exist" % f)
	assert_true("world_atlas" in GameState, "GameState.world_atlas must exist")
	var menu := WorldMapMenu.new()
	assert_true(menu.has_method("open_map"), "WorldMapMenu.open_map must exist")
	menu.free()
	var v := WorldAtlasView.new()
	for m in ["setup", "render_image", "set_zoom", "pan", "scale_px", "party_tile", "tile_to_frame", "zoom_index"]:
		assert_true(v.has_method(m), "WorldAtlasView.%s must exist" % m)
	v.free()


func test_every_world_has_a_map_to_draw() -> void:
	for w in range(1, 7):
		assert_ne(WorldAtlas.map_size(w), Vector2i.ZERO, "world %d's map image decodes" % w)


func test_walking_reveals_the_ground_around_the_party_and_nothing_far_away() -> void:
	var size := WorldAtlas.map_size(W)
	var here := Vector2i(10, 10)
	var far := size - Vector2i(2, 2)
	assert_false(WorldAtlas.is_tile_known(W, here), "CONTROL: nothing is known before the party walks")
	assert_false(WorldAtlas.has_map(W), "CONTROL: so there is no map yet")
	WorldAtlas.reveal(W, here, {}, 32)
	assert_true(WorldAtlas.is_tile_known(W, here), "the tile underfoot is seen")
	assert_true(WorldAtlas.is_tile_known(W, here + Vector2i(WorldAtlas.REVEAL_RADIUS, 0)), "and the ground within reach")
	assert_false(WorldAtlas.is_tile_known(W, far), "the far corner stays fogged")
	assert_eq(WorldAtlas.last_tile(W), here, "and the map remembers where the party stood")
	assert_true(WorldAtlas.has_map(W), "now there is a map")


func test_the_map_is_drawn_from_the_overworlds_own_image_with_fog_where_unwalked() -> void:
	var size := WorldAtlas.map_size(W)
	var here := Vector2i(10, 10)
	WorldAtlas.reveal(W, here, {}, 32)
	var img: Image = WorldAtlasView.render_image(W)
	assert_eq(img.get_size(), size, "one pixel per tile, the overworld's own size")
	var ch: String = str(WorldAtlas.rows(W)[here.y])[here.x]
	var rgb: Array = MapImageLoader.palette_rgb("suburban", ch)
	assert_eq(img.get_pixel(here.x, here.y), Color8(rgb[0], rgb[1], rgb[2]), "a walked tile is drawn in its own terrain colour ('%s')" % ch)
	var far := size - Vector2i(2, 2)
	var fog: Color = img.get_pixel(far.x, far.y)
	assert_true(fog == WorldAtlasView.FOG or fog == WorldAtlasView.FOG_EDGE, "an unwalked tile is fog, not terrain: %s" % fog)


func test_a_finished_world_is_shown_whole() -> void:
	assert_false(WorldAtlas.is_finished(W), "CONTROL: the world is not finished")
	for f in WorldMapMenu.PROGRESS_FLAGS[W]:
		GameState.game_constants[f] = true
	assert_true(WorldAtlas.is_tile_known(W, WorldAtlas.map_size(W) - Vector2i.ONE), "every flag done: the far corner is shown")
	assert_true(WorldAtlas.has_map(W), "and an old save with no walking recorded still has a map")


func test_a_named_place_is_remembered_once_its_ground_is_seen() -> void:
	var near := Vector2(12 * 32 + 16, 10 * 32 + 16)
	var far := Vector2(Vector2(WorldAtlas.map_size(W) - Vector2i(3, 3)) * 32.0)
	var tr := {"maple_heights_entrance": near, "brasston_entrance": far, "entrance": near}
	WorldAtlas.reveal(W, Vector2i(10, 10), tr, 32)
	var p := WorldAtlas.places(W)
	assert_eq(p.get("maple_heights_entrance"), Vector2i(12, 10), "a named place in sight is remembered at its tile")
	assert_false(p.has("brasston_entrance"), "a place in the fog is not shown")
	assert_false(p.has("entrance"), "an unnamed arrival point is never a place")


func test_the_minimap_is_what_tells_the_map_where_the_party_walks() -> void:
	GameState.current_world = W
	var host := Node2D.new()
	add_child_autofree(host)
	var player := Node2D.new()
	host.add_child(player)
	var mm := OverworldMinimap.new()
	host.add_child(mm)
	var size := WorldAtlas.map_size(W)
	mm.setup(host, player, size.x, size.y, 32, {})
	var t := Vector2i(30, 20)
	assert_false(WorldAtlas.is_tile_known(W, t), "CONTROL: unwalked")
	mm.update(Vector2(t) * 32.0 + Vector2(16, 16))
	assert_true(WorldAtlas.is_tile_known(W, t), "the overworld's per-frame minimap update reveals where the party stands")


## On a GameState of its own: applying a whole save to the autoload would reset every other field the suite shares.
func test_the_explored_map_survives_a_save_and_load() -> void:
	var gs: Node = load("res://src/meta/GameState.gd").new()
	add_child_autofree(gs)
	gs.world_atlas = {"2": {"chunks": [0, 1], "places": {"maple_heights_entrance": [12, 10]}, "at": [10, 10]}}
	var data: Dictionary = gs.to_dict()
	assert_true(data.has("world_atlas"), "the save carries the map")
	var back: Variant = JSON.parse_string(JSON.stringify(data))
	gs.world_atlas = {}
	gs.from_dict(back)
	assert_eq(gs.world_atlas.get("2", {}).get("places", {}).get("maple_heights_entrance"), [12.0, 10.0], "through JSON the places seen come back")
	assert_eq((gs.world_atlas["2"]["chunks"] as Array).size(), 2, "and the walked ground")
	var old: Dictionary = (back as Dictionary).duplicate(true)
	old.erase("world_atlas")
	gs.from_dict(old)
	assert_eq(gs.world_atlas, {}, "a save from before the map loads with nothing walked, not the last run's map")


func _view(m: Node) -> WorldAtlasView:
	for c in m.get_children():
		if c is WorldAtlasView and not c.is_queued_for_deletion():
			return c
	return null


func _menu() -> WorldMapMenu:
	var m := WorldMapMenu.new()
	add_child_autofree(m)
	return m


func test_confirm_on_a_walked_world_opens_its_map_and_cancel_returns_to_the_list() -> void:
	GameState.current_world = W
	var m := _menu()
	assert_false(m.open_map(W), "CONTROL: a world with nothing walked does not open")
	WorldAtlas.reveal(W, Vector2i(10, 10), {}, 32)
	m._selected = W - 1
	var ok := InputEventAction.new()
	ok.action = "ui_accept"
	ok.pressed = true
	m._input(ok)
	var view := _view(m)
	assert_not_null(view, "Confirm on the walked world's card shows its map over the list")
	if view == null:
		return
	var terrain := view.get_node("Frame/Terrain") as TextureRect
	assert_not_null(terrain.texture, "the terrain is drawn")
	assert_eq(view.party_tile(), Vector2i(10, 10), "YOU ARE HERE is where the party last stood")
	var you := view.get_node("Frame/Markers/YouAreHere") as Control
	assert_true(you.visible, "and it is drawn")
	var ev := InputEventAction.new()
	ev.action = "ui_cancel"
	ev.pressed = true
	view._input(ev)
	await get_tree().process_frame
	assert_false(is_instance_valid(view), "Cancel closes the map")
	assert_true(is_instance_valid(m) and m.visible, "and the list is still there")


func test_zooming_in_centres_on_the_party_and_panning_moves_the_view() -> void:
	GameState.current_world = W
	WorldAtlas.reveal(W, Vector2i(40, 30), {}, 32)
	var m := _menu()
	m.open_map(W)
	var view := _view(m)
	var fit := view.scale_px()
	view.set_zoom(2)
	assert_almost_eq(view.scale_px(), fit * 4.0, 0.01, "the top zoom is four times the fit")
	var you := view.get_node("Frame/Markers/YouAreHere") as Control
	var frame := view.get_node("Frame") as Control
	assert_true(Rect2(Vector2.ZERO, frame.size).has_point(you.position + you.size / 2.0), "zoomed in, the party stays in view")
	var before := view.center_tile()
	view.pan(Vector2.RIGHT)
	assert_gt(view.center_tile().x, before.x, "panning right moves the view right")


func test_the_map_screen_follows_text_size() -> void:
	GameState.current_world = W
	WorldAtlas.reveal(W, Vector2i(12, 10), {"maple_heights_entrance": Vector2(12 * 32 + 16, 10 * 32 + 16)}, 32)
	var presets: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(presets.size(), 1, "FLOOR: more than one Text Size step")
	var sizes: Array = []
	for s in presets:
		GameState.set_text_size_scale(s)
		var m := _menu()
		m.open_map(W)
		var view := _view(m)
		var vp := view.get_viewport_rect().size
		var footer := view.get_node("Footer") as Label
		var frame := view.get_node("Frame") as Control
		var title := view.get_node("Title") as Label
		var name_lbl := view.get_node("Frame/Markers/Name_maple_heights_entrance") as Label
		sizes.append(name_lbl.get_theme_font_size("font_size"))
		assert_true(footer.position.y + footer.get_combined_minimum_size().y <= vp.y + 0.5, "@%s the footer's text stays on screen" % s)
		assert_true(footer.get_combined_minimum_size().x <= footer.size.x + 0.5, "@%s the footer fits its width" % s)
		assert_true(frame.position.y >= title.position.y + title.get_combined_minimum_size().y, "@%s the map sits below the title" % s)
		assert_true(frame.position.y + frame.size.y <= footer.position.y + 0.5, "@%s and above the footer" % s)
	for i in range(1, sizes.size()):
		assert_gt(sizes[i], sizes[i - 1], "a place name grows at every Text Size step: %s" % [sizes])


## cowir-adhoc 29706: at fit zoom a world is a few px per tile, so names of nearby places printed over each other.
func test_place_names_never_print_over_each_other_or_off_the_map() -> void:
	GameState.current_world = W
	var keys := ["maple_heights_entrance", "brasston_entrance", "station", "rail_yard", "rivet_row_entrance", "from_industrial"]
	var tr := {}
	for i in keys.size():
		tr[keys[i]] = Vector2((10 + i % 3) * 32 + 16, (10 + i / 3) * 32 + 16)  ## six places inside three tiles
	tr["vertex_entrance"] = Vector2(1 * 32 + 16, 1 * 32 + 16)  ## and one in the corner, against the frame edge
	WorldAtlas.reveal(W, Vector2i(10, 10), tr, 32)
	WorldAtlas.reveal(W, Vector2i(2, 2), tr, 32)
	for s in [1.0, 2.0]:
		GameState.set_text_size_scale(s)
		for z in [0, 2]:
			var m := _menu()
			m.open_map(W)
			var view := _view(m)
			view.set_zoom(z)
			var frame := view.get_node("Frame") as Control
			var shown: Array = []
			for c in view.get_node("Frame/Markers").get_children():
				if c is Label and c.visible:
					shown.append([c.name, Rect2(c.position, c.get_combined_minimum_size())])
			assert_gt(shown.size(), 0, "CONTROL @%s zoom %d: some names are shown" % [s, z])
			for i in shown.size():
				assert_true(Rect2(Vector2.ZERO, frame.size).encloses(shown[i][1]), "@%s zoom %d %s is inside the map" % [s, z, shown[i][0]])
				for j in range(i + 1, shown.size()):
					assert_false((shown[i][1] as Rect2).intersects(shown[j][1]), "@%s zoom %d %s and %s do not overlap" % [s, z, shown[i][0], shown[j][0]])


## cowir-adhoc 40795: the pixel face snaps, so the footer (13) and place names (12) drew at its small step at the default size.
func test_the_footer_and_place_names_draw_at_the_reading_step() -> void:
	assert_eq(UiFont.scale_for(UiFont.body_px() - 1), 1, "CONTROL: a size under the reading step really draws small (nominal %d)" % UiFont.nominal())
	assert_eq(UiFont.scale_for(UiFont.body_px()), 2, "CONTROL: and the reading step draws at 2x")
	GameState.current_world = W
	GameState.set_text_size_scale(1.0)
	WorldAtlas.reveal(W, Vector2i(12, 10), {"maple_heights_entrance": Vector2(12 * 32 + 16, 10 * 32 + 16), "brasston_entrance": Vector2(14 * 32 + 16, 10 * 32 + 16)}, 32)
	var m := _menu()
	m.open_map(W)
	var view := _view(m)
	assert_not_null(view, "CONTROL: the map opened")
	if view == null:
		return
	var read: Array[Label] = [view.get_node("Footer") as Label]
	for n in view.get_node("Frame/Markers").get_children():
		if n is Label and str(n.name).begins_with("Name_"):
			read.append(n as Label)
	assert_gt(read.size(), 2, "CONTROL: the footer and both place names were found")
	for l in read:
		assert_gte(UiFont.scale_for(l.get_theme_font_size("font_size")), 2, "%s draws at the reading step at 100%%" % l.name)
