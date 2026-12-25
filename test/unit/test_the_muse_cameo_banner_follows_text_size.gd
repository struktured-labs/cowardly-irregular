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
	var out := {"px": label.get_theme_font_size("font_size"), "rect": Rect2(panel.position, panel.size),
		"text_w": label.get_combined_minimum_size().x, "text": label.text}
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
	for party_x in [1080.0, 993.0, 700.0]:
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
				if r.size.y > float(b["px"]) * 2.5 + 20.0:
					wrapped += 1
	assert_gt(moved, 0, "CONTROL: some caption had to move")
	assert_gt(wrapped, 0, "CONTROL: some caption had to wrap")
