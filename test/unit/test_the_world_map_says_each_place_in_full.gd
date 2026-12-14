extends GutTest

## The World Map prints each place's full name, and at its closest zoom no name is crowded off by another name or marker.
## 2026-12-14 cowir-story: the map reused the minimap's cut-short labels ("Grim", "Node", "Ice"); W6's Vertex and Question share a cell.

const W1_SCENE := "res://src/exploration/OverworldScene.gd"
const SCENES := {2: "res://src/exploration/SuburbanOverworld.gd", 3: "res://src/exploration/SteampunkOverworld.gd", 4: "res://src/exploration/IndustrialOverworld.gd", 5: "res://src/exploration/FuturisticOverworld.gd", 6: "res://src/exploration/AbstractOverworld.gd"}
## The fewest named places each world's source places; reading fewer means the parse broke, not the world.
const FLOOR := {1: 13, 2: 2, 3: 3, 4: 2, 5: 3, 6: 2}
const TILE := 32
const CLOSEST := 2  ## WorldAtlasView.ZOOMS index; the fit zoom hides crowded names by design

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
	GameState.current_world = 0  ## so the view finds the party where the atlas last saw it, not in a live scene


func after_each() -> void:
	GameState.world_atlas = _saved_atlas
	GameState.current_world = _saved_world
	GameState.game_constants = _saved_consts
	GameState.set_text_size_scale(_saved_scale)


## {key: tile} for every SHORT_NAMES key a world's own overworld places: W2-W6 from its spawn_points source, W1 from its map image's landmarks.
func _source_places(world: int) -> Dictionary:
	var out := {}
	if world == 1:
		var keyof := {}
		for m in RegEx.create_from_string("\"(\\w)\":\\s*spawn_points\\[\"(\\w+)\"\\]").search_all(FileAccess.get_file_as_string(W1_SCENE)):
			if not keyof.has(m.get_string(1)):
				keyof[m.get_string(1)] = m.get_string(2)
		var landmark: Array = MapImageLoader.landmark_chars("medieval")
		var rows: Array = WorldAtlas.rows(1)
		for y in rows.size():
			var row: String = rows[y]
			for x in row.length():
				var k: String = keyof.get(row[x], "")
				if k != "" and landmark.has(row[x]) and OverworldMinimap.SHORT_NAMES.has(k) and not out.has(k):
					out[k] = Vector2i(x, y)
		return out
	var src := FileAccess.get_file_as_string(SCENES[world])
	var sm := RegEx.create_from_string("const MAP_SCALE[^=]*=\\s*(\\d+)").search(src)
	var s := 0 if sm == null else int(sm.get_string(1))
	for k in OverworldMinimap.SHORT_NAMES:
		var m := RegEx.create_from_string("spawn_points\\[\"" + k + "\"\\] = Vector2\\((\\d+) \\* MAP_SCALE \\* TILE_SIZE[^,]*, (\\d+) \\* MAP_SCALE").search(src)
		if m != null:
			out[k] = Vector2i(int(m.get_string(1)) * s, int(m.get_string(2)) * s)
	return out


## The real WorldAtlasView for `world` with `places` seen and the party standing at `at`. The caller frees it.
func _open(world: int, at: Vector2i, places: Dictionary) -> WorldAtlasView:
	var tr := {}
	for k in places:
		tr[k] = Vector2(places[k] * TILE) + Vector2(TILE / 2.0, TILE / 2.0)
	WorldAtlas.reveal(world, at, tr, TILE)
	var v := WorldAtlasView.new()
	v.setup(world)
	add_child(v)
	return v


func _names(v: WorldAtlasView) -> Array:
	var out: Array = []
	for c in v.get_node("Frame/Markers").get_children():
		if c is Label:
			out.append(c)
	return out


## Names hidden although one of their four spots lies inside the frame, so another name or a marker took every spot.
func _crowded_out(v: WorldAtlasView) -> Array:
	var out: Array = []
	var frame := Rect2(Vector2.ZERO, (v.get_node("Frame") as Control).size)
	var dot_px := float(WorldAtlasView.ICON_CELL * 2)
	var gap := dot_px / 2.0 + 1.0
	for lbl in _names(v):
		if lbl.visible:
			continue
		var ms: Vector2 = lbl.get_combined_minimum_size()
		var o := v.tile_to_frame(Vector2(lbl.get_meta("tile")) + Vector2(0.5, 0.5))
		for spot in [Vector2(o.x - ms.x / 2.0, o.y + gap), Vector2(o.x - ms.x / 2.0, o.y - gap - ms.y), Vector2(o.x + gap, o.y - ms.y / 2.0), Vector2(o.x - gap - ms.x, o.y - ms.y / 2.0)]:
			if frame.encloses(Rect2(spot, ms)):
				out.append("%s '%s'" % [lbl.name, lbl.text])
				break
	return out


func test_no_place_name_is_crowded_off_the_map_at_the_closest_zoom() -> void:
	var presets: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(presets.size(), 1, "FLOOR: the Text Size steps are read")
	var judged := 0
	var long_names := 0
	var own_judged := 0
	for world in FLOOR:
		var places := _source_places(world)
		assert_gte(places.size(), FLOOR[world], "FLOOR: W%d's places are read from its source: %s" % [world, places.keys()])
		for f in WorldMapMenu.PROGRESS_FLAGS.get(world, []):
			GameState.game_constants[f] = true
		for s in presets:
			GameState.set_text_size_scale(s)
			for key in places:
				var v := _open(world, places[key], places)
				v.set_zoom(CLOSEST)
				var names := _names(v)
				assert_eq(names.size(), WorldAtlasView.shown_places(world).size(), "CONTROL W%d: one name per place shown" % world)
				for lbl in names:
					var k: String = str(lbl.name).trim_prefix("Name_")
					assert_eq(lbl.text, WorldAtlasView.place_label(k), "CONTROL: %s prints its full name" % k)
					if WorldAtlasView.FULL_NAMES.has(k) and lbl.text != str(OverworldMinimap.SHORT_NAMES.get(k, "")):
						long_names += 1
				assert_eq(_crowded_out(v), [], "W%d @%s, party at %s: no name is crowded off" % [world, s, key])
				var own := v.get_node_or_null("Frame/Markers/Name_" + key) as Label
				if own != null:
					assert_true(own.visible, "W%d @%s: %s '%s', where the party stands, is named" % [world, s, key, own.text])
					own_judged += 1
				judged += 1
				remove_child(v)
				v.free()
	assert_gt(judged, 100, "FLOOR: views judged (%d)" % judged)
	assert_gt(own_judged, judged / 2, "FLOOR: the party's own place is judged in most views (%d of %d)" % [own_judged, judged])
	assert_gt(long_names, 0, "CONTROL: the names judged include full names longer than the minimap's (%d)" % long_names)


func test_the_crowding_check_sees_a_name_crowded_off() -> void:
	var keys := ["maple_heights_entrance", "brasston_entrance", "station", "rail_yard", "rivet_row_entrance", "from_industrial"]
	var packed := {}
	for i in keys.size():
		packed[keys[i]] = Vector2i(10 + i % 3, 10 + i / 3)  ## six places inside three tiles
	var v := _open(2, Vector2i(10, 10), packed)
	v.set_zoom(CLOSEST)
	assert_eq(_names(v).size(), keys.size(), "CONTROL: every packed place has a name")
	for lbl in _names(v):
		lbl.text = "A Place Whose Name Runs On And On"
	v.set_zoom(CLOSEST)
	assert_gt(_crowded_out(v).size(), 0, "a name hidden by its neighbours although it would fit the frame is reported")
	remove_child(v)
	v.free()


## cowir-main 34014: a save can hold a key whose name was later removed; it must draw nothing, not its raw spawn key.
func test_a_place_with_no_name_draws_nothing() -> void:
	WorldAtlas.reveal(2, Vector2i(10, 10), {"maple_heights_entrance": Vector2(10 * TILE + 16, 10 * TILE + 16)}, TILE)
	GameState.world_atlas["2"]["places"]["zz_a_key_with_no_name"] = [11, 10]
	assert_true(WorldAtlas.places(2).has("zz_a_key_with_no_name"), "CONTROL: the planted key is among the places seen")
	var v := _open(2, Vector2i(10, 10), {})
	assert_not_null(v.get_node_or_null("Frame/Markers/Name_maple_heights_entrance"), "CONTROL: a named place still draws its name")
	assert_null(v.get_node_or_null("Frame/Markers/Name_zz_a_key_with_no_name"), "a key with no name draws no label")
	assert_null(v.get_node_or_null("Frame/Markers/Place_zz_a_key_with_no_name"), "nor a dot")
	for lbl in _names(v):
		assert_false(str(lbl.text).contains("_"), "no label prints a raw spawn key: '%s'" % lbl.text)
	remove_child(v)
	v.free()


## cowir-main 34014: New Game forgets the map walked in the last run.
func test_new_game_forgets_the_map() -> void:
	var gs: Node = load("res://src/meta/GameState.gd").new()
	add_child_autofree(gs)
	gs.world_atlas = {"2": {"chunks": [0], "places": {"maple_heights_entrance": [12, 10]}, "at": [10, 10]}}
	assert_true(gs.has_method("reset_game_state"), "CONTROL: GameState can start a new game")
	gs.reset_game_state()
	assert_eq(gs.world_atlas, {}, "New Game starts with nothing walked and no places seen")


func test_w6s_one_cell_reads_by_where_the_story_sends_the_player() -> void:
	var places := _source_places(6)
	assert_true(places.has("vertex_entrance") and places.has("the_question"), "CONTROL: W6 places both keys: %s" % places.keys())
	assert_eq(places.get("vertex_entrance"), places.get("the_question"), "CONTROL: the Vertex door and The Question share a cell")
	for after in [false, true]:
		GameState.game_constants[WorldAtlasView.QUESTION_FLAG] = after
		var v := _open(6, places["vertex_entrance"], places)
		var shown := "the_question" if after else "vertex_entrance"
		var gone := "vertex_entrance" if after else "the_question"
		var lbl := v.get_node_or_null("Frame/Markers/Name_" + shown) as Label
		assert_not_null(lbl, "Calibrant fallen=%s: %s is named" % [after, shown])
		if lbl != null:
			assert_eq(lbl.text, "The Question" if after else "The Vertex", "Calibrant fallen=%s: the cell reads its one name" % after)
		assert_null(v.get_node_or_null("Frame/Markers/Name_" + gone), "Calibrant fallen=%s: %s draws no second name" % [after, gone])
		assert_null(v.get_node_or_null("Frame/Markers/Place_" + gone), "Calibrant fallen=%s: nor a second dot" % after)
		remove_child(v)
		v.free()


func test_every_full_name_is_a_name_the_game_already_uses() -> void:
	var corpus := ""
	var files: Array = []
	_gd_files("res://src", files)
	for f in files:
		if not str(f).ends_with("WorldAtlasView.gd") and not str(f).ends_with("OverworldMinimap.gd"):
			corpus += FileAccess.get_file_as_string(f)
	assert_gt(files.size(), 100, "FLOOR: the source is read (%d files)" % files.size())
	for key in WorldAtlasView.FULL_NAMES:
		assert_true(OverworldMinimap.SHORT_NAMES.has(key), "%s is a key the map records" % key)
		assert_true(corpus.contains(WorldAtlasView.FULL_NAMES[key]), "'%s' (%s) is a name the game already shows" % [WorldAtlasView.FULL_NAMES[key], key])


func _gd_files(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_gd_files(dir.path_join(d), out)
