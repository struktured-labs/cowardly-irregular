extends GutTest

## The Scan popup's name stayed 16 px and its fixed (440,250) spot let a grown popup run off screen; every part must grow and stay visible.

const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _bm: RefCounted = null
var _scene: Node = null
var _saved_scale: float = 1.0
var _enemies: Array = []


func before_each() -> void:
	_saved_scale = GameState.text_size_scale
	_bm = BattleStateHelper.new()
	_bm.snapshot()


func after_each() -> void:
	for e in _enemies:
		if is_instance_valid(e):
			e.free()
	_enemies.clear()
	if _scene and is_instance_valid(_scene):
		_scene.queue_free()
	_scene = null
	GameState.text_size_scale = _saved_scale
	if _bm != null:
		_bm.restore()


func after_all() -> void:
	SoundState.restore()


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	var sorted := p.duplicate()
	sorted.sort()
	return sorted


## The monster whose drops line is longest, and the longest monster name, both read from the live database.
func _worst_case() -> Dictionary:
	var db: Dictionary = EncounterSystem.monster_database
	assert_gt(db.size(), 10, "FLOOR: the monster database loaded")
	var drop_id := ""
	var drop_len := -1
	var long_name := ""
	for id in db:
		var m: Dictionary = db[id]
		var n := 0
		for d in m.get("drop_table", []):
			n += ItemNameResolver.resolve(d.get("item", "")).length() + 8
		if n > drop_len:
			drop_len = n
			drop_id = id
		var nm: String = str(m.get("name", ""))
		if nm.length() > long_name.length():
			long_name = nm
	return {"drop_id": drop_id, "name": long_name}


func _enemy(name: String, monster_type: String, weak: Array, resist: Array) -> Combatant:
	var e := Combatant.new()
	e.combatant_name = name
	e.max_hp = 9999
	e.current_hp = 9999
	for w in weak:
		e.elemental_weaknesses.append(str(w))
	for r in resist:
		e.elemental_resistances.append(str(r))
	if monster_type != "":
		e.set_meta("monster_type", monster_type)
	_enemies.append(e)
	return e


## Shows the Scan popup for `enemy` at `scale` and returns it.
func _popup_at(scale: float, enemy: Combatant) -> PanelContainer:
	GameState.text_size_scale = scale
	if _scene == null or not is_instance_valid(_scene):
		_scene = load("res://src/battle/BattleScene.tscn").instantiate()
		add_child(_scene)
		await get_tree().process_frame
	var old := _scene.get_node_or_null("ScanPopup")
	if old:
		_scene.remove_child(old)
		old.free()
	_scene._command_menu._show_scan_popup(enemy)
	await get_tree().process_frame
	await get_tree().process_frame
	var popup: PanelContainer = _scene.get_node_or_null("ScanPopup")
	assert_not_null(popup, "FLOOR: the Scan popup opens at %.2f" % scale)
	return popup


func _labels(popup: Node) -> Array:
	var out: Array = []
	for n in popup.find_children("*", "Label", true, false):
		out.append(n)
	return out


func test_100_percent_is_unchanged() -> void:
	var popup: PanelContainer = await _popup_at(1.0, _enemy("Goblin", "", ["fire"], []))
	if popup == null:
		return
	assert_eq((_labels(popup)[0] as Label).get_theme_font_size("font_size"), 16, "at 100% the name keeps 16 px")
	assert_eq(popup.position, Vector2(440, 250), "at 100% a small popup keeps its usual spot")


func test_every_label_grows_across_every_text_size_step() -> void:
	var worst := _worst_case()
	var enemy := _enemy(worst["name"], worst["drop_id"], ["fire", "ice", "lightning", "dark"], ["holy", "wind", "earth"])
	var prev: Array = []
	var prev_scale := 0.0
	for scale in _presets():
		var popup: PanelContainer = await _popup_at(scale, enemy)
		if popup == null:
			return
		var now: Array = []
		var texts: Array = []
		for l in _labels(popup):
			now.append((l as Label).get_theme_font_size("font_size"))
			texts.append((l as Label).text.left(12))
		assert_gt(now.size(), 5, "FLOOR: name, stats, WEAK, RESIST, badges and drops are all built")
		if not prev.is_empty():
			assert_eq(now.size(), prev.size(), "the same labels are built at every size")
			for k in range(mini(now.size(), prev.size())):
				assert_gt(now[k], prev[k], "'%s' must grow from %.2f to %.2f (%d -> %d)" % [texts[k], prev_scale, scale, prev[k], now[k]])
		prev = now
		prev_scale = scale


func test_the_worst_case_popup_stays_on_screen_with_every_line_inside() -> void:
	var worst := _worst_case()
	var enemy := _enemy(worst["name"], worst["drop_id"], ["fire", "ice", "lightning", "dark"], ["holy", "wind", "earth"])
	for scale in _presets():
		var popup: PanelContainer = await _popup_at(scale, enemy)
		if popup == null:
			return
		var screen: Rect2 = _scene.get_viewport_rect()
		var box: Rect2 = popup.get_global_rect()
		assert_true(screen.encloses(box), "%.2f: popup %s must sit inside the screen %s" % [scale, box, screen])
		for l in _labels(popup):
			var label: Label = l
			var r: Rect2 = label.get_global_rect()
			assert_true(box.grow(0.5).encloses(r), "%.2f: '%s' %s must sit inside the popup %s" % [scale, label.text.left(24), r, box])
			if label.autowrap_mode == TextServer.AUTOWRAP_OFF:
				var px: int = label.get_theme_font_size("font_size")
				var w: float = label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
				var widest := 0.0
				for line in label.text.split("\n"):
					widest = maxf(widest, label.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
				assert_lte(widest, label.size.x + 0.5, "%.2f: '%s' (%.0f px, %.0f unsplit) must fit its label (%.0f px)" % [scale, label.text.left(24), widest, w, label.size.x])
