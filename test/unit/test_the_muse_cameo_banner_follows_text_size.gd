extends GutTest

## The .875 Muse cameo banner set only a font colour, so it drew at the engine default at every Text Size.

const SCREEN := Vector2(1280, 720)
const EDGE := 16.0

var _saved_scale: float = 1.0
var _scene: Control = null


func before_each() -> void:
	_saved_scale = float(GameState.text_size_scale)
	_scene = load("res://src/battle/BattleScene.gd").new()
	add_child_autofree(_scene)
	await get_tree().process_frame
	_scene.size = SCREEN


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _presets() -> Array:
	var p: Array = load("res://src/ui/SettingsMenu.gd").get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 2, "CONTROL: SettingsMenu.TEXT_SIZE_PRESETS has its steps")
	return p


## Shows one Muse's banner at one Text Size; returns {px, rect, text} and frees the banner.
func _banner(muse_id: String, scale: float) -> Dictionary:
	GameState.text_size_scale = scale
	_scene._on_muse_answered(muse_id, [])
	var panel: Control = null
	for c in _scene.get_children():
		if c is PanelContainer and str(c.name).begins_with("MusicCameoBanner") and not c.is_queued_for_deletion():
			panel = c
	if panel == null:
		return {}
	var label: Label = panel.get_child(0) as Label
	var px: int = label.get_theme_font_size("font_size")
	var out := {"px": px, "rect": Rect2(panel.position, panel.size),
		"text_w": label.get_combined_minimum_size().x, "text": label.text, "lines": label.get_line_count(),
		"one_line_w": label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x}
	_scene.remove_child(panel)
	panel.free()
	return out


func test_the_banner_font_grows_at_every_text_size_step() -> void:
	var presets := _presets()
	var last := 0
	for s in presets:
		var b := _banner("tutti", float(s))
		assert_false(b.is_empty(), "CONTROL: a banner was built at %.2f" % s)
		if b.is_empty():
			return
		assert_gt(int(b["px"]), last, "at %.2f the cameo banner font grew past the step below (%d px)" % [s, last])
		last = int(b["px"])


func test_every_muse_banner_fits_the_screen_at_every_text_size() -> void:
	var ids: Array = MuseSystem.roster().keys()
	assert_gt(ids.size(), 0, "CONTROL: the Muse roster is not empty")
	for s in _presets():
		for id in ids:
			var b := _banner(str(id), float(s))
			assert_false(b.is_empty(), "CONTROL: %s built a banner at %.2f" % [id, s])
			if b.is_empty():
				continue
			var r: Rect2 = b["rect"]
			assert_gte(r.position.x, EDGE, "at %.2f %s's banner starts on screen: '%s'" % [s, id, b["text"]])
			assert_lte(r.end.x, SCREEN.x - EDGE, "at %.2f %s's banner ends on screen: '%s'" % [s, id, b["text"]])
			assert_lte(float(b["text_w"]), r.size.x, "at %.2f %s's text fits inside its banner" % [s, id])
			assert_almost_eq(r.get_center().x, SCREEN.x * 0.5, 1.0, "at %.2f %s's banner stays centred" % [s, id])


## At 200% the round line wraps to two, and a caption at a fixed height covered the second one.
func test_the_caption_stays_clear_of_a_wrapped_round_line() -> void:
	var ui := Control.new()
	ui.name = "UI"
	_scene.add_child(ui)
	var strip := Control.new()
	strip.name = "TurnInfoPanel"
	ui.add_child(strip)
	for h in [40.0, 112.0, 160.0]:
		strip.position = Vector2(300, 8)
		strip.size = Vector2(680, h)
		for s in _presets():
			var r: Rect2 = _banner("dolce", float(s))["rect"]
			assert_gte(r.position.y, strip.get_global_rect().end.y, "at %.2f the caption starts below a round line %d px tall" % [s, h])
			assert_lt(r.position.y, SCREEN.y * 0.3, "at %.2f it stays at the top of the field" % s)
	strip.visible = false
	assert_lt((_banner("dolce", 1.0)["rect"] as Rect2).position.y, 100.0, "with no round line showing it takes the usual top spot")


## At 200% "Sforza the shaggy goat plays the guitar!" ended under the PARTY panel (cowir-cutscenes 38737).
func test_the_caption_keeps_off_both_side_panels() -> void:
	var ui := Control.new()
	ui.name = "UI"
	_scene.add_child(ui)
	var foes := Panel.new()
	foes.name = "EnemyStatusPanel"
	ui.add_child(foes)
	var party := Panel.new()
	party.name = "PartyStatusPanel"
	ui.add_child(party)
	foes.position = Vector2(5, 60)
	foes.size = Vector2(200, 300)
	var moved := 0
	var wrapped := 0
	## A room narrower than the widest caption at the largest step, from the face: at nominal 10 no caption outgrew 700.
	party.position = Vector2(SCREEN.x, 30)
	var widest := 0.0
	for id in MuseSystem.roster():
		widest = maxf(widest, float(_banner(str(id), float(_presets().max())).get("one_line_w", 0.0)))
	assert_gt(widest, 0.0, "CONTROL: the widest caption was measured")
	var tight: float = foes.get_rect().end.x + 2.0 * EDGE + ceilf(widest * 0.6)
	for party_x in [1080.0, 993.0, 700.0, tight]:
		party.position = Vector2(party_x, 30)
		party.size = Vector2(SCREEN.x - party_x, 600)
		for s in _presets():
			for id in MuseSystem.roster():
				var b := _banner(str(id), float(s))
				assert_false(b.is_empty(), "CONTROL: %s built a banner at %.2f" % [id, s])
				if b.is_empty():
					continue
				var r: Rect2 = b["rect"]
				assert_gte(r.position.x, foes.get_rect().end.x, "at %.2f %s's caption starts right of the enemy panel" % [s, id])
				assert_lte(r.end.x, party_x, "at %.2f %s's caption ends left of the party panel at %d" % [s, id, int(party_x)])
				if absf(r.get_center().x - SCREEN.x * 0.5) > 1.0:
					moved += 1
				if int(b["lines"]) > 1:
					wrapped += 1
	assert_gt(moved, 0, "CONTROL: some caption had to move")
	assert_gt(wrapped, 0, "CONTROL: some caption had to wrap")


## A fighter whose drawn figure is exactly `at`, added to the party or the foes.
func _stand(at: Rect2, party: bool) -> void:
	var img := Image.create(int(at.size.x), int(at.size.y), false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var frames := SpriteFrames.new()
	frames.add_animation(&"idle")
	frames.add_frame(&"idle", ImageTexture.create_from_image(img))
	var s := AnimatedSprite2D.new()
	s.sprite_frames = frames
	s.animation = &"idle"
	s.position = at.get_center()
	_scene.add_child(s)
	if party:
		_scene.party_sprite_nodes.append(s)
	else:
		_scene.enemy_sprite_nodes.append(s)


## struktured's .939 pictures: "Sforza the shaggy goat plays the guitar!" lay over the top hero's hair.
func test_the_caption_leaves_the_top_heros_head_alone() -> void:
	var usual: Rect2 = _banner("sforza", 1.0)["rect"]
	var whole: String = _banner("sforza", 1.0)["text"]
	var hero := Rect2(usual.get_center().x - 30.0, usual.end.y - 12.0, 170.0, 160.0)
	assert_true(hero.intersects(usual), "CONTROL: the hero's head is under the usual spot")
	_stand(hero, true)
	var b := _banner("sforza", 1.0)
	var r: Rect2 = b["rect"]
	assert_false(r.intersects(hero), "the caption at %s covers no part of the hero at %s" % [r, hero])
	assert_gte(r.position.x, 0.0, "it is still on screen")
	assert_lte(r.end.x, SCREEN.x, "it is still on screen")
	assert_eq(str(b["text"]), whole, "with room beside him the caption keeps every word")


func test_a_tight_gap_gets_the_short_caption_and_no_gap_the_usual_one() -> void:
	var usual := _banner("sforza", 1.0)
	var w: float = (usual["rect"] as Rect2).size.x
	var y: float = (usual["rect"] as Rect2).position.y
	_stand(Rect2(w * 0.8, y, SCREEN.x - w * 0.8, 200.0), true)
	var tight := _banner("sforza", 1.0)
	assert_true(str(tight["text"]).begins_with("Sforza plays the "), "a gap too small for the whole line gets the short one: '%s'" % tight["text"])
	assert_lt((tight["rect"] as Rect2).end.x, w * 0.8, "and it stands in that gap")
	_stand(Rect2(0.0, y, w * 0.8, 200.0), false)
	var full := _banner("sforza", 1.0)
	assert_eq(str(full["text"]), str(usual["text"]), "with no gap at all it says the whole line")
	assert_eq(full["rect"], usual["rect"], "in the usual spot")


## slot pictures 2026-12-27: at 200% the whole line wrapped to two and hid the Fighter from hat to belt.
func test_with_no_gap_a_line_that_wraps_gives_way_to_the_short_one() -> void:
	var ui := Control.new()
	ui.name = "UI"
	_scene.add_child(ui)
	var party := Panel.new()
	party.name = "PartyStatusPanel"
	ui.add_child(party)
	var foes := Panel.new()
	foes.name = "EnemyStatusPanel"
	ui.add_child(foes)
	foes.position = Vector2(5, 60)
	foes.size = Vector2(200, 300)
	## The party edge from the face: three quarters of the one-line caption, so the whole line wraps at any nominal (at 10 it fit 993 on one line).
	party.position = Vector2(SCREEN.x, 30)
	var edge: float = foes.get_rect().end.x + 2.0 * EDGE + ceilf(float(_banner("sforza", 2.0)["one_line_w"]) * 0.75)
	party.position = Vector2(edge, 30)
	party.size = Vector2(SCREEN.x - edge, 600)
	var whole := _banner("sforza", 2.0)
	assert_gt(int(whole["lines"]), 1, "CONTROL: with the party at %d the whole line wraps: '%s'" % [int(edge), whole["text"]])
	_stand(Rect2(210.0, (whole["rect"] as Rect2).position.y, 780.0, 200.0), true)
	var short := _banner("sforza", 2.0)
	assert_true(str(short["text"]).begins_with("Sforza plays the "), "the short line shows: '%s'" % short["text"])
	assert_lt((short["rect"] as Rect2).size.y, (whole["rect"] as Rect2).size.y, "and it covers less of them than two lines did")
