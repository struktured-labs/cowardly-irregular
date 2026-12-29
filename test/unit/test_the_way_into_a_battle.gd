extends GutTest

## The ways into a battle, one for each kind of monster and one for each place: each covers the whole screen, opens on the battle, and leaves nothing behind.

const BTScript := preload("res://src/transitions/BattleTransition.gd")
const SCREEN := Vector2(1280, 720)


func _make(style: int) -> CanvasLayer:
	var bt: CanvasLayer = BTScript.new()
	add_child_autofree(bt)
	bt._viewport_size = SCREEN
	bt._freezer.size = Vector2i(SCREEN)
	bt._style = style
	return bt


func _area(points: PackedVector2Array) -> float:
	var twice := 0.0
	for i in points.size():
		twice += points[i].cross(points[(i + 1) % points.size()])
	return absf(twice) * 0.5


func _picture_area(bt: CanvasLayer) -> float:
	var total := 0.0
	for piece in bt._fragments:
		total += _area((piece as Polygon2D).polygon)
	return total


func test_the_place_and_the_foe_choose_the_look() -> void:
	assert_eq(BTScript.style_for(["cave_rat"], "field", false), BTScript.Style.CUT)
	assert_eq(BTScript.style_for(["cave_rat"], "dungeon", false), BTScript.Style.LIGHTS_OUT)
	assert_eq(BTScript.style_for(["cave_rat_king"], "dungeon", true), BTScript.Style.SHATTER)


## Every kind the old table gave its own effect still brings one, wherever it is met. A place's look never takes it over.
func test_each_kind_of_monster_brings_its_own_look() -> void:
	var kinds := {"slime": "DRIP", "fungoid": "DRIP", "bat": "SPIRAL", "imp": "SPIRAL", "goblin": "SLAM", "troll": "SLAM", "cave_troll": "SLAM",
		"skeleton": "SHATTER", "ghost": "BLOCKS", "specter": "BLOCKS", "spider": "WEB", "wolf": "POUNCE", "dire_wolf": "POUNCE", "snake": "SLITHER",
		"viper": "SLITHER", "witch": "CURTAIN", "elemental": "SHOCKWAVE", "fire_dragon": "SHATTER", "ice_dragon": "BLOCKS",
		"lightning_dragon": "SHOCKWAVE", "shadow_dragon": "CURTAIN"}
	for kind in kinds:
		for place in ["field", "dungeon"]:
			assert_eq(BTScript.Style.keys()[BTScript.style_for([kind.capitalize() + " B", "cave_rat"], place, false)], kinds[kind], "%s in the %s" % [kind, place])


func test_every_kind_with_a_look_is_a_monster() -> void:
	var known: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	assert_gt(known.size(), 50, "CONTROL")
	for kind in BTScript.FOE_LOOK:
		assert_true(known.has(kind) or kind in ["dire_wolf", "witch"], "%s is in no monster list, so its look is never seen" % kind)


## The old lookup stripped any trailing a-j, so "slime" was looked up as "slim" and fell through to the strobe and the stock growl.
func test_a_foe_is_found_by_its_own_name() -> void:
	for id in ["slime", "snake", "wolf", "dire_wolf", "goblin", "cave_troll", "fungoid", "bat", "fire_dragon"]:
		assert_eq(BTScript.family_of(id), id)
	assert_eq(BTScript.family_of("Goblin B"), "goblin")
	assert_eq(BTScript.family_of("cave_troll_2"), "cave_troll")
	assert_eq(BTScript.light_for(["slime"]), BTScript.FOE_LIGHT["slime"])
	assert_eq(BTScript.light_for([]), BTScript.BLADE_LIGHT)


func test_every_foe_adds_a_cut_up_to_the_limit() -> void:
	for foes in [1, 2, 3, 9]:
		var bt := _make(BTScript.Style.CUT)
		bt._build_picture(foes)
		assert_eq(bt._fragments.size(), mini(foes, BTScript.MAX_MARKS) + 1, "%d foes" % foes)


func test_the_pieces_together_are_the_whole_screen() -> void:
	for round in 12:
		for style in [BTScript.Style.CUT, BTScript.Style.SHATTER, BTScript.Style.DRIP, BTScript.Style.SLITHER, BTScript.Style.POUNCE]:
			var bt := _make(style)
			bt._build_picture(1 + round % 4)
			assert_almost_eq(_picture_area(bt), SCREEN.x * SCREEN.y, 2.0,
				"%s leaves a hole in the frozen field, or draws part of it twice" % BTScript.Style.keys()[style])


func test_nothing_is_left_on_the_screen_after_the_battle_opens() -> void:
	var led_by := {"CUT": "cave_rat", "DRIP": "slime", "SPIRAL": "bat", "POUNCE": "wolf", "SLAM": "goblin", "CURTAIN": "witch", "BLOCKS": "ghost",
		"SLITHER": "snake", "WEB": "spider", "SHOCKWAVE": "elemental", "SHATTER": "skeleton", "LIGHTS_OUT": "cave_rat"}
	assert_eq(led_by.size(), BTScript.Style.size() - 1, "CONTROL: every look but the plain iris is played here")
	for name_of in led_by:
		var bt := _make(BTScript.Style.IRIS)
		await bt.play_battle_transition([led_by[name_of], "cave_rat"], "dungeon" if name_of == "LIGHTS_OUT" else "field", false)
		assert_eq(BTScript.Style.keys()[bt._style], name_of)
		assert_true(bt._ink.visible or (bt._cells.visible and float(bt._cells_material.get_shader_parameter("dark")) >= 1.0),
			"%s: the screen is open while the battle is built" % name_of)
		await bt.fade_out()
		await get_tree().process_frame
		assert_false(bt._ink.visible or bt._cells.visible, "%s still covers the battle" % name_of)
		assert_lt(bt._overlay.modulate.a, 0.05, "%s left the overlay up" % name_of)
		assert_eq(bt._effect_container.get_child_count(), 0, "%s left pieces in the autoload" % name_of)
		assert_eq(bt._effect_container.scale, Vector2.ONE, "%s left the next one magnified" % name_of)
		assert_false(bt._is_transitioning)


## A look may not make a slow TV wait longer than the plain cut does.
func test_no_look_holds_the_battle_up() -> void:
	for lead in ["slime", "bat", "wolf", "goblin", "witch", "ghost", "snake", "spider", "elemental", "skeleton"]:
		var bt := _make(BTScript.Style.IRIS)
		var from := Time.get_ticks_msec()
		await bt.play_battle_transition([lead], "field", false)
		assert_lt(Time.get_ticks_msec() - from, 950, "%s takes too long to cover the field" % lead)
		await bt.fade_out()


## The first version moved each half across the other, so the line swept by and the battle stayed dark until the very end.
func test_the_halves_part_and_do_not_cross() -> void:
	for angle in [0.0, 0.5, -0.5]:
		var bt := _make(BTScript.Style.CUT)
		var covered := func(at: Vector2) -> bool:
			return bt._fragments.any(func(h): return Geometry2D.is_point_in_polygon((h as Polygon2D).transform.affine_inverse() * at, h.polygon))
		bt._open_halves(angle, 0.3)
		assert_true(covered.call(SCREEN * 0.5 + Vector2(3, 40)) and covered.call(SCREEN * 0.5 - Vector2(3, 40)), "CONTROL: closed at first")
		await get_tree().create_timer(0.2, true, false, true).timeout
		assert_false(covered.call(SCREEN * 0.5 + Vector2(3, 40)) or covered.call(SCREEN * 0.5 - Vector2(3, 40)),
			"the middle of the screen is still dark two thirds of the way through")


func test_a_pair_of_eyes_opens_for_each_foe() -> void:
	var bt := _make(BTScript.Style.LIGHTS_OUT)
	bt._build_picture(3)
	await bt._play_lights_out(3)
	assert_eq(bt._fragments.size(), 3)


func test_the_field_is_told_to_rest_once_it_is_covered() -> void:
	var bt := _make(BTScript.Style.CUT)
	watch_signals(bt)
	await bt.play_battle_transition(["slime"], "field", false)
	assert_signal_emit_count(bt, "field_covered", 1)
	assert_signal_emit_count(bt, "transition_midpoint", 1)
	await bt.fade_out()


## Five full-screen flashes in half a second, white and red, is past the three-a-second photosensitivity limit.
func test_an_encounter_flashes_once() -> void:
	var src: String = preload("res://test/unit/helpers/gd_source.gd").code_of("res://src/transitions/BattleTransition.gd")
	assert_eq(src.count("await _play_encounter_flash()"), 1)
	assert_eq(src.count("Color.WHITE"), 1, "a second full-screen white in one encounter")


## The screen used to be read back to the CPU and sent up again on every encounter.
func test_the_screen_is_frozen_without_a_readback() -> void:
	var src: String = preload("res://test/unit/helpers/gd_source.gd").code_of("res://src/transitions/BattleTransition.gd")
	assert_gt(src.length(), 5000, "CONTROL")
	assert_false(src.contains("get_image()"))
	assert_false(src.contains("Shader.new()"), "a shader built per fight is compiled per fight")
