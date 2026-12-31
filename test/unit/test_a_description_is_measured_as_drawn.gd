extends GutTest

## cowir-main 40822 / controller 40824: a list's description room was MEASURED at scaled(13) while the box DRAWS at scaled(14).
## Both sizes are max(14, UiFont.body_px()), so they rise with the face (15 at nominal 10) instead of falling to 1x.
## The pixel face snaps (round(size / 9)), so at 100% that measured the 1x step for 2x text and kept about half the height.
## Also the Party Status leader star, built at 10 (the 1x speck) where the overworld card's star is 14.

const STATUS_PATH := "res://src/ui/PartyStatusScreen.gd"
const TIP := "A powerful physical attack dealing 1.5x damage to one enemy, with a chance to stagger it for a turn."

var _saved_scale = null


func before_each() -> void:
	_saved_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step (%s)" % [p])
	return p


## Derived from the face (cowir-main 40950): body_px() is 12/14/15 at nominal 8/9/10, so no literal 13/14 pair holds at all three.
func test_control_one_under_the_body_size_draws_a_step_smaller() -> void:
	var body: int = UiFont.body_px()
	assert_eq(UiFont.scale_for(body - 1), 1, "CONTROL: %d (one under the body size) draws the 1x step" % (body - 1))
	assert_eq(UiFont.scale_for(body), 2, "CONTROL: %d (the body size) draws the 2x step, so a one-size split is a real difference at 100%%" % body)
	assert_gte(Win98Menu.description_px(), body, "the description size is a body size (%d vs %d at nominal %d)" % [Win98Menu.description_px(), body, UiFont.nominal()])


func _list(floor_y: float) -> Win98Menu:
	var m := Win98Menu.new()
	m._width_cap = 300
	m.screen_floor_y = floor_y
	add_child_autofree(m)
	m.setup("Ability", [{"label": "Power Strike", "id": "a", "tooltip": TIP}, {"label": "Guard", "id": "b", "tooltip": "Raise defense."}], Vector2(300, 100), "fighter")
	await get_tree().process_frame
	await get_tree().process_frame
	return m


## The room kept under the list holds the box as it really draws: its gap (4) and its height, at every Text Size.
func test_the_description_room_holds_the_drawn_box_at_every_size() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var judged := 0
	for s in _presets():
		GameState.text_size_scale = float(s)
		var m: Win98Menu = await _list(vp.y - 10.0)
		assert_gt(m._description_room, 0, "CONTROL at %s: a list with descriptions under a floor keeps room" % [s])
		m._update_tooltip()
		for i in 4:
			await get_tree().process_frame
		var tip: Label = m._tooltip_label
		assert_not_null(tip, "CONTROL at %s: the description box was built" % [s])
		if tip == null:
			continue
		assert_true(tip.visible, "CONTROL at %s: and shows (rows did not take its room)" % [s])
		assert_eq(tip.get_theme_font_size("font_size"), TextScale.scaled(Win98Menu.description_px()), "at %s the box draws at the one description size" % [s])
		var need: float = 4.0 + tip.size.y
		assert_gte(float(m._description_room), need - 0.5, "at %s the room kept (%d px) holds the drawn box (4 + %d px)" % [s, m._description_room, int(tip.size.y)])
		judged += 1
		if is_instance_valid(tip):
			tip.queue_free()
		m.queue_free()
		await get_tree().process_frame
	assert_eq(judged, _presets().size(), "every preset was judged")


func _member(name_str: String):
	var c = load("res://src/battle/Combatant.gd").new()
	c.initialize({"name": name_str, "max_hp": 100, "max_mp": 100, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	c.job = {"id": "fighter", "name": "Fighter"}
	return c


## The leader star reads at 100%: the 2x step, like the overworld card's.
func test_the_party_status_leader_star_draws_the_body_step_at_100() -> void:
	GameState.text_size_scale = 1.0
	var a = _member("Lead")
	var b = _member("Second")
	var s = load(STATUS_PATH).new()
	add_child_autofree(s)
	s.party = [a, b]
	s.leader_index = 0
	s.focused_index = 0
	s._build_ui()
	var stars: Array = s.find_children("LeaderStar", "Label", true, false)
	assert_eq(stars.size(), 2, "CONTROL: each card builds a LeaderStar label")
	var shown := 0
	for l in stars:
		if (l as Label).text == "★":
			shown += 1
			var px: int = (l as Label).get_theme_font_size("font_size")
			assert_gte(UiFont.scale_for(px), UiFont.scale_for(UiFont.body_px()), "the leader star draws the body step at 100%% (asks %d px, body %d)" % [px, UiFont.body_px()])
	assert_eq(shown, 1, "CONTROL: only the leader's card shows the star")
	a.free()
	b.free()
