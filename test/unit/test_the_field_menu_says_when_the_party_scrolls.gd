extends GutTest

## struktured: "can't see all 5 any more", then asked for all five visible without scrolling.
## At 100–150% the five cards now pack into the 720p panel (gap, title slack, empty ailment band).
## At 200% they still overflow, and the panel still gives up one line under the cards to say how
## many members are out of sight and which way ("▼ 1 more", "▲ 1 more").
## Judged by the test's own geometry (card rects against the scroll window), never by the menu's own count.

const FIELD := "res://src/ui/OverworldMenu.gd"
const SETTINGS := "res://src/ui/SettingsMenu.gd"
const CombatantScript := preload("res://src/battle/Combatant.gd")

var _saved_scale := 1.0


func before_each() -> void:
	_saved_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _presets() -> Array:
	var p: Array = (load(SETTINGS) as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step")
	return p


func _menu(s: float, members: int = 5) -> Control:
	GameState.text_size_scale = s
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var layer := CanvasLayer.new()
	vp.add_child(layer)
	var party: Array = []
	for i in members:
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


## Out of sight above / below, from the cards' own rects against the scroll window (no menu arithmetic).
func _hidden(m: Control) -> Vector2i:
	var scroll := _scroll(m)
	if scroll == null:
		return Vector2i.ZERO
	var win := scroll.get_global_rect()
	var out := Vector2i.ZERO
	for card in m._party_panels:
		var r := (card as Control).get_global_rect()
		if r.position.y < win.position.y - 0.5:
			out.x += 1
		elif r.end.y > win.end.y + 0.5:
			out.y += 1
	return out


## The party window, through the menu's own reference: an unnamed scroll keeps the overlap audit's declared ids stable.
func _scroll(m: Control) -> ScrollContainer:
	var sc = m.get("_party_scroll")
	return sc as ScrollContainer if sc != null and is_instance_valid(sc) else null


func _cue(m: Control) -> Label:
	return m.find_child("PartyMore", true, false) as Label


## What the cue must say for that geometry: "" when everyone is in sight.
func _want(h: Vector2i) -> String:
	var parts: Array = []
	if h.x > 0:
		parts.append("▲ %d" % h.x)
	if h.y > 0:
		parts.append("▼ %d" % h.y)
	return "" if parts.is_empty() else " ".join(parts) + " more"


func _select(m: Control, i: int) -> void:
	m.selected_character = i
	m._update_selection()
	for f in 3:
		await get_tree().process_frame


func test_the_floor_names_every_member_this_file_drives() -> void:
	var m: Control = await _menu(1.0)
	assert_true("_party_scroll" in m and "_party_panels" in m and "selected_character" in m and m.has_method("_update_selection") and m.has_method("setup"), "OverworldMenu._party_scroll / _party_panels / selected_character / _update_selection / setup must exist")
	assert_eq(m._party_panels.size(), 5, "PRECONDITION: one card per member")


## CONTROL, his setting: at 100% all five cards sit fully in the panel, so no one is out of sight.
func test_control_five_members_fit_the_panel_at_100_percent() -> void:
	var m: Control = await _menu(1.0)
	var h: Vector2i = _hidden(m)
	gut.p("100%%: card %.1f tall, hidden above %d below %d" % [(m._party_panels[0] as Control).size.y, h.x, h.y])
	assert_eq(h, Vector2i.ZERO, "CONTROL: at 100% every card is fully inside the visible list")
	var cue: Label = _cue(m)
	assert_true(cue == null or cue.text == "", "no overflow cue when all five fit")


## Every Text Size: opened on the first member, the cue says how many are below; moved to the last, how many are above.
func test_the_cue_names_who_is_out_of_sight_at_every_size() -> void:
	var bad: Array = []
	var judged: int = 0
	for s in _presets():
		var m: Control = await _menu(float(s))
		for i in [0, 4, 0]:
			await _select(m, i)
			var h: Vector2i = _hidden(m)
			var cue: Label = _cue(m)
			var said: String = cue.text if cue != null and cue.visible else ""
			if said != _want(h):
				bad.append("%.2fx on member %d: hidden %s, cue says %s" % [float(s), i, h, JSON.stringify(said)])
			if h != Vector2i.ZERO:
				judged += 1
	assert_gt(judged, 0, "PRECONDITION: some step left a member out of sight, so the cue was judged saying something")
	assert_eq(bad, [], "the cue says exactly who is out of sight: %s" % [bad])


## Every Text Size: the cue sits inside the panel, under the window (never over a card), and its words fit its line.
func test_the_cue_fits_under_the_cards_at_every_size() -> void:
	var bad: Array = []
	for s in _presets():
		var m: Control = await _menu(float(s))
		var cue: Label = _cue(m)
		if cue == null:
			continue
		var scroll := _scroll(m)
		var panel := scroll.get_parent() as Control
		var c := cue.get_global_rect()
		var p := panel.get_global_rect()
		if c.position.y < scroll.get_global_rect().end.y - 0.5:
			bad.append("%.2fx the cue's top %.1f is inside the card window (ends %.1f)" % [float(s), c.position.y, scroll.get_global_rect().end.y])
		if c.end.y > p.end.y + 0.5 or c.position.x < p.position.x - 0.5 or c.end.x > p.end.x + 0.5:
			bad.append("%.2fx the cue %s leaves the panel %s" % [float(s), c, p])
		var f: Font = cue.get_theme_font("font")
		var px: int = cue.get_theme_font_size("font_size")
		var widest: float = f.get_string_size("▲ 4 ▼ 4 more", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		if widest > c.size.x + 0.5 or f.get_height(px) > c.size.y + 0.5:
			bad.append("%.2fx the cue's line %.1fx%.1f does not hold %.1fx%.1f" % [float(s), c.size.x, c.size.y, widest, f.get_height(px)])
	assert_eq(bad, [], "the cue keeps to its own line: %s" % [bad])


## CONTROL for the other side: four members that fit get no cue line and no lost window.
func test_a_party_that_fits_gets_no_cue() -> void:
	var m: Control = await _menu(0.8, 4)
	assert_eq(_hidden(m), Vector2i.ZERO, "PRECONDITION: four members fit at 80%")
	var cue: Label = _cue(m)
	assert_true(cue == null or cue.text == "", "no cue when everyone is in sight")
