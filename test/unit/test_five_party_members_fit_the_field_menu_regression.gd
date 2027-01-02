extends GutTest

## The field menu's left-side PARTY list cut off members 4 and 5 at the default 1280x720
## canvas (mage and bard on a typical five-person party; Nettle and Fen in the shot).
## Cards had grown with the pixel face (148.8 px at 100%) and a hard "5 members => scroll"
## wrap hid the last two behind a "▼ 2 more" cue. All five must be fully visible without
## scrolling at 100% (and at the other default-to-150% sizes) on the game canvas.

const FIELD := "res://src/ui/OverworldMenu.gd"
const SETTINGS := "res://src/ui/SettingsMenu.gd"
const CombatantScript := preload("res://src/battle/Combatant.gd")
const SLACK := 0.5
const CANVAS := Vector2i(1280, 720)

var _saved_scale := 1.0


func before_each() -> void:
	_saved_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _menu(s: float, canvas: Vector2i = CANVAS) -> Control:
	GameState.text_size_scale = s
	var vp := SubViewport.new()
	vp.size = canvas
	add_child_autofree(vp)
	var layer := CanvasLayer.new()
	vp.add_child(layer)
	var party: Array = []
	for i in 5:
		var pc = CombatantScript.new()
		pc.combatant_name = ["Bram", "Sister Ilse", "Quill", "Nettle", "Fen"][i]
		pc.max_hp = 120
		pc.current_hp = 77
		pc.max_mp = 40
		pc.current_mp = 12
		add_child_autofree(pc)
		party.append(pc)
	var m: Control = load(FIELD).new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(m)
	m.setup(party)
	await get_tree().process_frame
	await get_tree().process_frame
	return m


func _list_rect(m: Control) -> Rect2:
	var sc = m.get("_party_scroll")
	if sc != null and is_instance_valid(sc) and sc is ScrollContainer:
		return (sc as ScrollContainer).get_global_rect()
	var card: Control = m._party_panels[0]
	return (card.get_parent() as Control).get_global_rect()


func _assert_five_visible(m: Control, label: String) -> void:
	assert_eq(m._party_panels.size(), 5, "%s: one card per member" % label)
	var win: Rect2 = _list_rect(m)
	var bad: Array = []
	for i in m._party_panels.size():
		var r: Rect2 = (m._party_panels[i] as Control).get_global_rect()
		if r.position.y < win.position.y - SLACK or r.end.y > win.end.y + SLACK:
			bad.append("card %d %s leaves the visible list %s" % [i, r, win])
	assert_eq(bad, [], "%s: every card is fully inside the visible list: %s" % [label, bad])
	var sc = m.get("_party_scroll")
	if sc != null and is_instance_valid(sc) and sc is ScrollContainer:
		assert_almost_eq(float((sc as ScrollContainer).scroll_vertical), 0.0, SLACK, "%s: no scrolling needed" % label)
	var name_l: Label = (m._party_panels[0] as Control).get_node("NameLabel")
	assert_eq(name_l.get_theme_font_size("font_size"), TextScale.scaled(load("res://src/ui/OverworldMenu.gd").read_px()), "%s: the card font was not shrunk" % label)


func test_the_floor_names_what_this_file_drives() -> void:
	var m: Control = await _menu(1.0)
	assert_true(m.has_method("_pack_party_cards") and m.has_method("_card_body_height") and m.has_method("setup"), "FLOOR: OverworldMenu._pack_party_cards / _card_body_height / setup")
	assert_true("_party_panels" in m, "FLOOR: OverworldMenu._party_panels")
	assert_eq(m._party_panels.size(), 5, "PRECONDITION: five cards")


func test_all_five_are_visible_without_scrolling_at_default_sizes() -> void:
	var presets: Array = (load(SETTINGS) as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	var judged := 0
	for s in presets:
		if float(s) > 1.5:
			continue
		var m: Control = await _menu(float(s))
		_assert_five_visible(m, "1280x720 @%.2f" % float(s))
		judged += 1
	assert_eq(judged, 4, "CONTROL: 80/100/125/150 percent were judged")


func test_all_five_are_visible_on_taller_common_windows() -> void:
	for canvas in [Vector2i(1920, 1080), Vector2i(2560, 1440)]:
		var m: Control = await _menu(1.0, canvas)
		_assert_five_visible(m, "%dx%d @100%%" % [canvas.x, canvas.y])
