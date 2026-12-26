extends GutTest

## struktured, 2026-12-23: "no muse art? lol thats like half the point". A Muse was a banner of text. With a sheet she now comes on, plays for her side and leaves,
## and she must never become part of the fight: not a sprite the battle counts, not a hold, not something a grind collects.

const PARTY_MUSE := "dolce"
const FOE_MUSE := "glissy"
const ROW := {"frame_width": 128, "frame_height": 128, "fps": 6, "animations": {"idle": {"start": 0, "end": 1}, "play": {"start": 2, "end": 3}}}

var _scene: Control
var _speed: float


class Busy:
	extends Node
	var running := true
	func one_shot_running() -> bool:
		return running


func _sheet_texture(cells: int = 4) -> Texture2D:
	var img := Image.create(128 * cells, 128, false, Image.FORMAT_RGBA8)
	for i in cells:
		img.fill_rect(Rect2i(i * 128 + 30, 28, 80, 100), Color.WHITE)
	return ImageTexture.create_from_image(img)


func before_each() -> void:
	_speed = Engine.time_scale
	Engine.time_scale = BattleSpeed.DEFAULT_BATTLE_SPEED
	MuseCameo._frames = {}
	for id in MuseSystem.roster():
		MuseCameo._frames[id] = MuseCameo.cut(_sheet_texture(), ROW)
	_scene = load("res://src/battle/BattleScene.gd").new()
	add_child_autofree(_scene)
	await get_tree().process_frame
	_scene.size = Vector2(1280, 720)


func after_each() -> void:
	Engine.time_scale = _speed
	MuseCameo._frames = {}


func _cameos() -> Array:
	return _scene.get_children().filter(func(c): return c is MuseCameo and not c.is_queued_for_deletion())


func _alone(id: String, quick: bool = false, audience: Array = []) -> MuseCameo:
	var m := MuseCameo.new()
	add_child_autofree(m)
	m.set_process(false)
	m.setup(id, MuseCameo._frames[id], str(MuseSystem.muse(id).get("target", "party")) != "enemies", quick, 213.0, 1072.0, 628.0, audience)
	return m


func test_every_muse_comes_on_plays_and_is_gone() -> void:
	assert_eq(MuseSystem.roster().size(), 9, "CONTROL: the whole roster")
	for id in MuseSystem.roster():
		var m := _alone(id)
		m.advance(MuseCameo.ARRIVE + 0.01)
		var seen := 0
		for i in 14:
			assert_eq(m.beat(m.t)[0], "play", "CONTROL: %s is playing at %.2f s" % [id, m.t])
			assert_eq(m.figure.animation, &"play", "%s plays her instrument" % id)
			seen += 1 if m.figure.modulate.a >= 1.0 and m.figure.position == Vector2.ZERO else 0
			m.advance(0.1)
		assert_eq(seen, 14, "%s stands in plain sight for the whole play beat" % id)
		m.advance(2.0)
		assert_true(m.is_queued_for_deletion(), "%s leaves by herself, so a grind collects none" % id)


func test_a_muse_in_battle_is_no_fighter() -> void:
	var hold: float = BattleManager.presentation_hold
	_scene._on_muse_answered(PARTY_MUSE, [])
	assert_eq(_cameos().size(), 1, "she is on the field")
	assert_eq(_scene.party_sprite_nodes.size() + _scene.enemy_sprite_nodes.size(), 0, "and in neither list the battle indexes its fighters by")
	assert_eq(BattleManager.presentation_hold, hold, "nothing waits for her")
	assert_true(_scene.get_children().any(func(c): return c is PanelContainer and str(c.name).begins_with("MusicCameoBanner")), "her banner is still the caption")


func test_no_sheet_leaves_the_banner_alone() -> void:
	MuseCameo._frames[PARTY_MUSE] = null
	_scene._on_muse_answered(PARTY_MUSE, [])
	assert_eq(_cameos().size(), 0, "no art, no figure")
	assert_true(_scene.get_children().any(func(c): return c is PanelContainer and str(c.name).begins_with("MusicCameoBanner")), "the banner shows as it always has")


func test_a_second_muse_waits_for_the_first_to_go() -> void:
	_scene._on_muse_answered(PARTY_MUSE, [])
	var first: MuseCameo = _cameos()[0]
	first.advance(MuseCameo.ARRIVE + 0.2)
	var over := [0]
	first.tune_over.connect(func(): over[0] += 1)
	_scene._on_muse_answered("brava", [])
	assert_eq(_cameos().size(), 2, "CONTROL: she was called")
	var second: MuseCameo = _cameos()[1]
	first.advance(0.15)  # with no song she rounds off at 0.3 s
	assert_eq(first.beat(first.t)[0], "leave", "the first finishes up")
	assert_eq(over[0], 1, "and her sound is told to stop, once")
	assert_eq(second.beat(second.t)[0], "wait", "the corner is still hers")
	assert_eq(second.figure.modulate.a, 0.0, "so the next one is not on yet")
	assert_gte(second._wait, first.total() - first.t, "and waits until it is empty")


func test_one_called_off_before_she_shows_never_comes() -> void:
	_scene._on_muse_answered(PARTY_MUSE, [])
	_scene._on_muse_answered("brava", [])
	_scene._on_muse_answered("rubato", [])
	var ids: Array = _cameos().map(func(m): return m.muse_id)
	assert_eq(ids, [PARTY_MUSE, "rubato"], "three calls at once are not three Muses in a row")


func test_speed_picks_the_version() -> void:
	_scene._on_muse_answered(PARTY_MUSE, [])
	assert_false(_cameos()[0].short, "CONTROL: the full turn at the default speed")
	Engine.time_scale = 1.0
	_scene._on_muse_answered(FOE_MUSE, [])
	assert_eq(_cameos().size(), 2, "CONTROL: the foes' Muse came too")
	assert_true(_cameos()[1].short, "at 4x she keeps the arrival and the tune and drops the rest")
	_scene.turbo_mode = true
	_scene._on_muse_answered(PARTY_MUSE, [])
	assert_eq(_cameos().size(), 2, "turbo gets the banner only")
	_scene.turbo_mode = false
	_scene.autogrind_console_mode = true
	_scene._on_muse_answered(PARTY_MUSE, [])
	assert_eq(_cameos().size(), 2, "so does the grind console")


func test_a_crits_hitlag_does_not_pass_for_a_slow_speed() -> void:
	_scene._hitlag_base_scale = 1.0
	_scene._hitlag_depth = 1
	Engine.time_scale = 0.1
	_scene._on_muse_answered(PARTY_MUSE, [])
	assert_true(_cameos()[0].short, "he chose 4x; the 80 ms after a crit must not give the long version")
	_scene._hitlag_depth = 0


func test_battle_speed_does_not_rush_her() -> void:
	var m := _alone(PARTY_MUSE)
	Engine.time_scale = 4.0
	m._process(0.4)
	assert_almost_eq(m.t, 0.1, 0.001, "0.4 battle seconds at 16x is 0.1 on the wall, the clock her caption runs on")


## struktured: "I was thinking more like the corners".
func test_each_side_has_its_own_corner_facing_in() -> void:
	for id in MuseSystem.roster():
		var m := _alone(id)
		var r := m.body_rect()
		assert_almost_eq(r.end.y, 628.0, 0.01, "%s's feet are on the grass" % id)
		if m.for_party:
			assert_almost_eq(r.end.x, 1072.0, 0.01, "%s stands in the party's corner, up against the panel" % id)
			assert_true(m.figure.flip_h, "and faces left, into the field")
		else:
			assert_almost_eq(r.position.x, 213.0, 0.01, "%s stands in the foes' corner" % id)
			assert_false(m.figure.flip_h, "and faces right, into the field")


func test_a_taken_corner_slides_her_along_the_edge() -> void:
	var box := Vector2(80, 100)
	var free: Vector2 = MuseCameo.choose_spot(253, 640, 628, box, [])
	assert_eq(free, Vector2(253, 628), "CONTROL: an empty corner is hers")
	var foe := Rect2(200, 480, 180, 140)
	var at: Vector2 = MuseCameo.choose_spot(253, 640, 628, box, [{"rect": foe, "weight": 1.0}])
	assert_eq(at.y, 628.0, "never up into the fight")
	assert_gt(at.x, 253.0, "towards the middle")
	assert_lt(at.x, 460.0, "and no further than she has to")
	var cape := Rect2(200, 520, 60, 10)
	assert_eq(MuseCameo.choose_spot(253, 640, 628, box, [{"rect": cape, "weight": 1.0}]), Vector2(253, 628), "a cape or a staff tip does not move her")
	var full: Vector2 = MuseCameo.choose_spot(253, 640, 628, box, [{"rect": Rect2(0, 0, 1280, 720), "weight": 1.0}])
	assert_eq(full, Vector2(253, 628), "nowhere is clear: she keeps her corner")


func _placed(id: String, blocks: Array) -> MuseCameo:
	var m := MuseCameo.new()
	add_child_autofree(m)
	m.set_process(false)
	m.avoid = func() -> Array: return blocks
	m.setup(id, MuseCameo._frames[id], str(MuseSystem.muse(id).get("target", "party")) != "enemies", false, 213.0, 1072.0, 628.0, [])
	return m


## Beside the Goblin, at the Goblin's size, Basso read as a fourth enemy.
func test_a_taken_foe_corner_sends_her_to_the_other_one() -> void:
	var goblin := {"rect": Rect2(200, 460, 200, 150), "weight": 1.0}
	var m := _placed(FOE_MUSE, [goblin])
	assert_almost_eq(m.body_rect().end.x, 1072.0, 0.01, "she plays from the party's corner")
	assert_true(m.figure.flip_h, "still facing in, at the foes")
	var scythe := {"rect": Rect2(900, 460, 200, 150), "weight": 1.0}
	var both := _placed(FOE_MUSE, [goblin, scythe]).body_rect()
	assert_almost_eq(both.end.y, 628.0, 0.01, "both taken: she stays on the bottom edge")
	assert_gt(both.get_center().x, 642.5, "on the party's half: never closer to the middle than the foes' name plates")
	assert_almost_eq(_placed(PARTY_MUSE, [scythe]).body_rect().get_center().y, 578.0, 0.01, "CONTROL: a party Muse slides too")
	assert_gt(_placed(PARTY_MUSE, [scythe]).body_rect().get_center().x, 642.5, "and never crosses over to stand among the foes")


## cowir-battle: with the corner already at the middle the search had no way to go and never ended, which would freeze a fight.
func test_a_field_just_her_width_ends_the_search() -> void:
	var wall := [{"rect": Rect2(0, 0, 1280, 720), "weight": 1.0}]
	assert_eq(MuseCameo.choose_spot(640, 640, 628, Vector2(80, 100), wall), Vector2(640, 628), "no way to go, so she stays")
	var sheet: SpriteFrames = MuseCameo._frames[PARTY_MUSE]
	assert_true(MuseCameo.fits(sheet, 600.0, 680.0), "CONTROL: 80 px of field holds her 80 px body")
	assert_false(MuseCameo.fits(sheet, 600.0, 679.0), "one less does not, so she stays off rather than under a panel")


func test_a_row_may_state_her_body() -> void:
	var row: Dictionary = ROW.duplicate()
	row["body"] = [40, 20, 50, 108]
	assert_eq(MuseCameo.cut(_sheet_texture(), row).get_meta("body"), Rect2(40, 20, 50, 108), "stated, so the sheet need not be read back mid-fight")
	assert_eq(MuseCameo.cut(_sheet_texture(), ROW).get_meta("body"), Rect2(30, 28, 80, 100), "CONTROL: unstated, it is measured")


## cowir-story 2026-12-25: metal Sforza's box counted his guitar's tip and flying hair, so he lost the foes' corner and stood against the Bard.
func test_a_muses_box_is_her_body_not_her_tips() -> void:
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json")).get("muse_sheets", {})
	assert_true(rows.has("sforza"), "CONTROL: the rows were read")
	for id in rows:
		if not (rows[id] is Dictionary and rows[id].has("body")):
			continue
		var b: Array = rows[id]["body"]
		var box := Rect2i(int(b[0]), int(b[1]), int(b[2]), int(b[3]))
		var img := Image.new()
		img.load_png_from_buffer(FileAccess.get_file_as_bytes(str(rows[id]["path"])))
		for i in range(int(img.get_width() / 128.0)):
			var all := 0
			var held := 0
			for y in 128:
				for x in 128:
					if img.get_pixel(i * 128 + x, y).a > 0.15:
						all += 1
						held += int(box.has_point(Vector2i(x, y)))
			assert_true(all > 0 and held >= all * 0.95, "%s frame %d: the box holds her body (%d of %d px)" % [id, i, held, all])
	var s: Array = rows["sforza"]["body"]
	assert_true(int(s[2]) <= 76 and int(s[3]) <= 117, "Sforza's box is no bigger than the one that fitted the foes' corner (76x117): %s" % str(s))


func test_she_steps_clear_when_the_menu_opens() -> void:
	var m := MuseCameo.new()
	add_child_autofree(m)
	m.set_process(false)
	var open := [Rect2()]
	m.menu_rect = func() -> Rect2: return open[0]
	m.avoid = func() -> Array: return [{"rect": open[0], "weight": 6.0}] if open[0].has_area() else []
	m.setup(FOE_MUSE, MuseCameo._frames[FOE_MUSE], false, false, 213.0, 1072.0, 628.0, [])
	open[0] = Rect2(200, 400, 210, 260)
	for i in 10:
		m.advance(0.1)
	assert_false(m.body_rect().intersects(open[0]), "a cameo can roll just before the command menu opens; she moved off it: %s vs %s" % [m.body_rect(), open[0]])
	assert_lt(m.position.distance_to(m._spot), 2.0, "and has walked there, not jumped only on paper")
	assert_true(m.figure.flip_h, "to the party's corner, still facing in")


func test_a_boss_mid_speech_keeps_the_corners() -> void:
	var box := BattleDialogue.new()
	add_child_autofree(box)
	box.visible = true
	_scene._battle_dialogue = box
	_scene._on_muse_answered(PARTY_MUSE, [])
	assert_eq(_cameos().size(), 0, "his box covers the bottom of the screen; the banner is enough")
	_scene._battle_dialogue = null


func _sprite() -> AnimatedSprite2D:
	var s := AnimatedSprite2D.new()
	s.offset = Vector2(3, -7)
	add_child_autofree(s)
	return s


func test_her_audience_sags_and_is_put_back() -> void:
	var s := _sprite()
	var busy := _sprite()
	var swing := Busy.new()
	add_child_autofree(swing)
	var gone := AnimatedSprite2D.new()
	var m := _alone(FOE_MUSE, false, [{"sprite": s, "animator": null}, {"sprite": busy, "animator": swing}, {"sprite": gone, "animator": null}])
	gone.free()
	m.advance(MuseCameo.ARRIVE + MuseCameo.PLAY * 0.5)
	assert_gt(s.offset.y, -7.0, "the foe she plays at sags")
	assert_eq(busy.offset, Vector2(3, -7), "one in the middle of a swing is left alone")
	assert_eq([s.position, s.scale, s.skew, s.rotation], [Vector2.ZERO, Vector2.ONE, 0.0, 0.0], "only the picture moves; the name and HP bar are the sprite's children")
	m.advance(5.0)
	assert_eq(s.offset, Vector2(3, -7), "and is back where they stood when she has gone")


func test_a_death_that_starts_mid_tune_keeps_its_own_offset() -> void:
	var s := _sprite()
	var m := _alone(FOE_MUSE, false, [{"sprite": s, "animator": null}])
	m.advance(MuseCameo.ARRIVE + MuseCameo.PLAY * 0.5)
	s.offset = Vector2(40, 40)
	m.advance(0.1)
	m.advance(5.0)
	assert_eq(s.offset, Vector2(40, 40), "whoever wrote the offset after her owns it")


func test_a_muse_freed_early_lets_her_audience_go() -> void:
	var s := _sprite()
	var m := _alone(FOE_MUSE, false, [{"sprite": s, "animator": null}])
	m.advance(MuseCameo.ARRIVE + MuseCameo.PLAY * 0.5)
	assert_ne(s.offset, Vector2(3, -7), "CONTROL: the foe is sagging")
	var over := [0]
	m.tune_over.connect(func(): over[0] += 1)
	m.free()
	assert_eq(over[0], 1, "her sound is told to stop, or it would play over the victory music")
	assert_eq(s.offset, Vector2(3, -7), "a battle that ends mid-tune leaves nobody sunk")


func test_an_open_submenu_counts_as_the_menu() -> void:
	var root := Win98Menu.new()
	add_child_autofree(root)
	var sub := Win98Menu.new()
	add_child_autofree(sub)
	root.position = Vector2(500, 200)
	root.size = Vector2(200, 200)
	sub.position = Vector2(300, 150)
	sub.size = Vector2(200, 200)
	_scene.active_win98_menu = root
	assert_eq(_scene._open_menu_rect(), Rect2(500, 200, 200, 200), "CONTROL: the root alone")
	root.submenu = sub
	assert_eq(_scene._open_menu_rect(), Rect2(300, 150, 400, 250), "Magic or Items opens beside it, over the field")
	root.submenu = null
	_scene.active_win98_menu = null


func test_she_dresses_for_the_world() -> void:
	var w2: SpriteFrames = MuseCameo.cut(_sheet_texture(), ROW)
	MuseCameo._frames["dolce_suburban"] = w2
	assert_eq(MuseCameo.frames_for("dolce", 2), w2, "her World 2 costume, once it is drawn")
	assert_eq(MuseCameo.frames_for("dolce", 1), MuseCameo._frames["dolce"], "her own look at home")
	assert_eq(MuseCameo.frames_for("dolce", 3), MuseCameo._frames["dolce"], "and in a world whose costume is not drawn yet")


func test_a_bad_row_is_refused_not_drawn_wrong() -> void:
	assert_not_null(MuseCameo.cut(_sheet_texture(), ROW), "CONTROL: a good row cuts")
	assert_null(MuseCameo.cut(_sheet_texture(3), ROW), "a row past the sheet's edge")
	assert_null(MuseCameo.cut(_sheet_texture(), {"animations": {"idle": {"start": 0, "end": 1}}}), "no play animation")
	assert_null(MuseCameo.cut(null, ROW), "no picture")


## The day the art lands this judges it: every row in the manifest must cut, or that Muse silently stays a banner.
func test_every_muse_sheet_in_the_manifest_can_be_used() -> void:
	MuseCameo._frames = {}
	var rows: Dictionary = SpriteList.at(MuseCameo.MANIFEST).get(MuseCameo.SECTION, {})
	if rows.is_empty():
		pending("no muse_sheets yet; this arm judges the first one")
		return
	for id in rows:
		var whose: Array = MuseSystem.roster().keys().filter(func(m): return id == m or HybridSpriteLoader.WORLD_SUFFIXES.slice(1).any(func(w): return id == "%s_%s" % [m, w]))
		assert_eq(whose.size(), 1, "%s is a Muse on the roster, or her <id>_<world suffix> costume; anything else is never drawn" % id)
		assert_not_null(MuseCameo._sheet(id), "%s's sheet cuts into idle and play" % id)


## The battle log runs along the bottom, between the corners the Muses stand in (struktured 2026-12-23).
func test_she_stands_on_the_log_strip_not_in_it() -> void:
	var usual: float = _scene._muse_floor_y()
	var ui: Node = _scene.get_node_or_null("UI")
	if ui == null:
		ui = Control.new()
		ui.name = "UI"
		_scene.add_child(ui)
	var strip: Control = ui.get_node_or_null("BattleLogStrip")
	if strip == null:
		strip = Control.new()
		strip.name = "BattleLogStrip"
		ui.add_child(strip)
	strip.visible = true
	strip.global_position = Vector2(222, usual + 20.0)
	assert_almost_eq(_scene._muse_floor_y(), usual, 0.5, "a short strip leaves her where she was")
	strip.global_position = Vector2(222, usual - 60.0)
	assert_almost_eq(_scene._muse_floor_y(), usual - 60.0, 0.5, "a tall one lifts her")
	strip.visible = false
	assert_almost_eq(_scene._muse_floor_y(), usual, 0.5, "and a hidden one is nothing")
