extends GutTest

## #1256: the minimap legend was bare words, unreadable over a bright sky or in the Abstract world, and it listed Castle and Dragon on maps with neither.

const PRESETS_FROM := "res://src/ui/SettingsMenu.gd"


func after_each() -> void:
	GameState.text_size_scale = 1.0


func _minimap(places: Dictionary) -> OverworldMinimap:
	var host := Node2D.new()
	add_child_autofree(host)
	var player := Node2D.new()
	host.add_child(player)
	var mm := OverworldMinimap.new()
	host.add_child(mm)
	mm.setup(host, player, 100, 80, 32, places)
	return mm


func _words(mm: OverworldMinimap) -> Array:
	var out: Array = []
	for row in mm._legend_rows:
		out.append((row[1] as Label).text)
	return out


func test_the_legend_names_only_what_the_map_draws() -> void:
	var suburb := _minimap({"maple_heights_entrance": Vector2(600, 600), "steampunk_portal": Vector2(1200, 900)})
	assert_eq(_words(suburb), ["You", "Village", "Portal"], "a suburb with a village and a portal names those two")
	var w1 := _minimap({"village_entrance": Vector2(600, 1800), "cave_entrance": Vector2(1600, 1200), "fire_dragon_cave": Vector2(400, 400)})
	assert_eq(_words(w1), ["You", "Village", "Cave", "Dragon"], "CONTROL: World 1's caves and dragon are named where they are drawn")


func test_a_hidden_castle_is_not_in_the_legend() -> void:
	var places := {"village_entrance": Vector2(600, 1800), "castle_entrance": Vector2(900, 700)}
	var shown: bool = GameState.castle_harmonia_revealed()
	assert_eq(_words(_minimap(places)).has("Castle"), shown, "Castle is listed exactly when its marker is drawn")


func test_every_row_sits_on_the_dark_backing_at_every_text_size() -> void:
	var presets: Array = load(PRESETS_FROM).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(presets.size(), 2, "FLOOR: the Text Size presets were found")
	for s in presets:
		GameState.text_size_scale = float(s)
		var mm := _minimap({"village_entrance": Vector2(600, 1800), "cave_entrance": Vector2(1600, 1200), "fire_dragon_cave": Vector2(400, 400), "steampunk_portal": Vector2(1800, 300)})
		var bg: ColorRect = mm._legend_bg
		assert_not_null(bg, "@%s the legend has a backing" % s)
		if bg == null:
			return
		assert_gt(bg.color.a, 0.5, "@%s the backing is dark enough to read against a bright sky" % s)
		assert_lt(bg.get_index(), (mm._legend_rows[0][1] as Label).get_index(), "@%s the backing is drawn behind the words" % s)
		var back := Rect2(bg.position, bg.size)
		for row in mm._legend_rows:
			var l: Label = row[1]
			var r := Rect2(l.position, l.get_combined_minimum_size())
			assert_true(back.encloses(r.grow(-1.0)), "@%s '%s' %s sits on the backing %s" % [s, l.text, r, back])
		assert_true(back.end.x <= 1280.0, "@%s the backing stays on screen" % s)
		assert_eq(Rect2(mm._legend_rect.position, mm._legend_rect.size), back, "@%s the HUD keep-out matches the backing" % s)


func test_a_marker_named_portal_is_drawn_as_one() -> void:
	assert_eq(OverworldMinimap._get_dot_type("from_industrial"), "portal", "World 2's way on is named Portal, so it is drawn purple")
	assert_eq(OverworldMinimap._get_dot_type("steampunk_portal"), "portal", "CONTROL: the keyed portal still is")
	assert_eq(OverworldMinimap._get_dot_type("maple_heights_entrance"), "village", "CONTROL: a village still is")
	for key in OverworldMinimap.SHORT_NAMES:
		if OverworldMinimap.SHORT_NAMES[key] == "Portal":
			assert_eq(OverworldMinimap._get_dot_type(key), "portal", "every marker named Portal: %s" % key)
