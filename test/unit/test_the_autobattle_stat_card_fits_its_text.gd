extends GutTest

## The autobattle editor's stat card was a fixed 105x180 with labels at hand-set x: "Fighter" ran over the name, ATK sat on DEF
## and DEF/SPD left the card at 100%, and at 200% HP/MP crossed into the rule grid (cowir-adhoc's Text Size sweep, main 30060).
## Arms: the card text grows at every preset step · every label fits the card on the built node, none overlap, the grid starts right of it · a card shrunk back to 105x180 is caught.

const EDITOR := preload("res://src/ui/autobattle/AutobattleGridEditor.gd")

var _scale_was: float = 1.0


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_scale_was = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _scale_was


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must resolve, got %s" % [p])
	return p


## The widest text the card can be asked to hold: the name cap's widest glyphs, the longest job name, four-digit HP.
func _worst_case() -> Array:
	var cap: int = int((load("res://src/ui/CharacterCreationScreen.gd") as GDScript).get_script_constant_map().get("MAX_NAME_LENGTH", 0))
	assert_gt(cap, 0, "FLOOR: the name-entry cap resolves")
	var job_id := "fighter"
	for id in JobSystem.jobs.keys():
		if Combatant.job_display_name_for_id(str(id)).length() > Combatant.job_display_name_for_id(job_id).length():
			job_id = str(id)
	var c := Combatant.new()
	c.initialize({"name": "W".repeat(cap), "max_hp": 9999, "max_mp": 999, "attack": 999, "defense": 999, "magic": 999, "speed": 999})
	c.magic_defense = 999
	c.job = {"id": job_id}
	add_child_autofree(c)
	return [c, "W".repeat(cap)]


func _editor_at(scale: float) -> Control:
	GameState.text_size_scale = scale
	var w: Array = _worst_case()
	var e: Control = EDITOR.new()
	e.size = Vector2(1280, 720)
	add_child_autofree(e)
	e.setup("hero", str(w[1]), w[0], [])
	await wait_frames(2)
	return e


func _card_labels(e: Control) -> Array:
	var out: Array = []
	for n in e._stats_panel.get_children():
		if n is Label and (n as Label).text.length() > 1:
			out.append(n)
	return out


## Every card label's built rect (its content minimum at its position), inside the card and clear of each other.
func _misfits(e: Control) -> Array:
	var card := Rect2(Vector2.ZERO, e._stats_panel.size)
	var rects: Array = []
	var bad: Array = []
	for l in _card_labels(e):
		var r := Rect2((l as Label).position, (l as Label).get_minimum_size())
		if not card.encloses(r):
			bad.append("'%s' %s leaves the card %s" % [l.text, r, card])
		for o in rects:
			if r.intersects(o[1]):
				bad.append("'%s' overlaps '%s'" % [l.text, o[0]])
		rects.append([l.text, r])
	if e._stats_panel.position.x + e._stats_panel.size.x > e._grid_container.position.x:
		bad.append("the card ends at %.0f, past the grid at %.0f" % [e._stats_panel.position.x + e._stats_panel.size.x, e._grid_container.position.x])
	return bad


func test_the_card_text_grows_at_every_text_size() -> void:
	var sizes: Array = []
	for s in _presets():
		var e: Control = await _editor_at(float(s))
		var labels: Array = _card_labels(e)
		assert_gt(labels.size(), 7, "FLOOR: %sx: job, name and the stat rows were built (%d)" % [s, labels.size()])
		sizes.append((labels[0] as Label).get_theme_font_size("font_size"))
	for i in range(1, sizes.size()):
		assert_gt(int(sizes[i]), int(sizes[i - 1]), "the card text must grow at each Text Size step: %s" % [sizes])


func test_every_card_label_fits_at_every_text_size() -> void:
	var bad: Array = []
	var judged := 0
	for s in _presets():
		var e: Control = await _editor_at(float(s))
		judged += _card_labels(e).size()
		for m in _misfits(e):
			bad.append("%sx: %s" % [s, m])
	assert_gt(judged, 30, "FLOOR: %d card labels judged across the presets" % judged)
	assert_eq(bad, [], "the stat card does not hold its own text")


## CONTROL: put the card back to its old fixed size and leave the text scaled; the oracle above must say no.
func test_a_card_shrunk_to_its_old_size_is_caught() -> void:
	var e: Control = await _editor_at(2.0)
	assert_eq(_misfits(e), [], "CONTROL: it fits before the mutation")
	e._stats_panel.size = Vector2(105, 180)
	assert_false(_misfits(e).is_empty(), "a 105x180 card cannot hold 200% text, and the oracle must report it")
