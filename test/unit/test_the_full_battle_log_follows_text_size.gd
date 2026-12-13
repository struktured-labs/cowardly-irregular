extends GutTest

## The L-key full Battle Log overlay stayed at 16 px at every Text Size; every part must grow and the panel must stay on screen.

const BattleStateHelper := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")

var _bm: RefCounted = null
var _scene: Node = null
var _saved_scale: float = 1.0


func before_each() -> void:
	_saved_scale = GameState.text_size_scale
	_bm = BattleStateHelper.new()
	_bm.snapshot()


func after_each() -> void:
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


## Opens the overlay at `scale` and returns {overlay, panel, title, close, scroll, log}.
func _open_at(scale: float) -> Dictionary:
	GameState.text_size_scale = scale
	if _scene == null or not is_instance_valid(_scene):
		_scene = load("res://src/battle/BattleScene.tscn").instantiate()
		add_child(_scene)
		await get_tree().process_frame
		for i in range(30):
			_scene._on_battle_log_message("Fighter attacks Goblin for %d damage, and the goblin is not amused by it at all." % (i + 7))
	if _scene._log_overlay and is_instance_valid(_scene._log_overlay):
		_scene._toggle_log_overlay()
		await get_tree().process_frame
	_scene._toggle_log_overlay()
	await get_tree().process_frame
	await get_tree().process_frame
	var overlay: Control = _scene.get_node_or_null("UI/FullLogOverlay")
	assert_not_null(overlay, "FLOOR: the overlay opens at %.2f" % scale)
	if overlay == null:
		return {}
	return {
		"overlay": overlay,
		"panel": overlay.find_child("FullLogPanel", true, false),
		"title": overlay.find_child("FullLogTitle", true, false),
		"close": overlay.find_child("CloseButton", true, false),
		"scroll": overlay.find_child("FullLogScroll", true, false),
		"log": overlay.find_child("FullLogText", true, false),
	}


func _sizes(parts: Dictionary) -> Array:
	return [
		(parts["title"] as Label).get_theme_font_size("font_size"),
		(parts["close"] as Button).get_theme_font_size("font_size"),
		(parts["log"] as RichTextLabel).get_theme_font_size("normal_font_size"),
	]


func test_100_percent_is_unchanged() -> void:
	var parts: Dictionary = await _open_at(1.0)
	if parts.is_empty():
		return
	assert_eq(_sizes(parts), [16, 16, 16], "at 100% title, Close and scrollback keep the default 16 px")


func test_every_part_grows_across_every_text_size_step() -> void:
	var prev: Array = []
	var prev_scale := 0.0
	for scale in _presets():
		var parts: Dictionary = await _open_at(scale)
		if parts.is_empty():
			return
		var now := _sizes(parts)
		if not prev.is_empty():
			for k in range(now.size()):
				assert_gt(now[k], prev[k], "%s must grow from %.2f to %.2f (%d -> %d)" % [["title", "Close", "scrollback"][k], prev_scale, scale, prev[k], now[k]])
		prev = now
		prev_scale = scale


func test_the_grown_panel_stays_on_screen_with_its_header_inside() -> void:
	for scale in _presets():
		var parts: Dictionary = await _open_at(scale)
		if parts.is_empty():
			return
		var screen: Rect2 = (parts["overlay"] as Control).get_viewport_rect()
		var panel: Rect2 = (parts["panel"] as Control).get_global_rect()
		assert_true(screen.encloses(panel), "%.2f: panel %s must sit inside the screen %s" % [scale, panel, screen])
		for key in ["title", "close", "scroll"]:  # the scroller is the visible log; its child is the whole scrolled text
			var r: Rect2 = (parts[key] as Control).get_global_rect()
			assert_true(panel.grow(0.5).encloses(r), "%.2f: %s %s must sit inside the panel %s" % [scale, key, r, panel])
		var close: Button = parts["close"]
		var px: int = close.get_theme_font_size("font_size")
		var text_w: float = close.get_theme_font("font").get_string_size(close.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		assert_lte(text_w, close.size.x, "%.2f: the Close label (%.0f px) must fit its button (%.0f px)" % [scale, text_w, close.size.x])
		var centre_dx: float = absf(panel.get_center().x - screen.get_center().x)
		assert_lte(centre_dx, 1.0, "%.2f: the panel is centred on its own grown size (off by %.1f px)" % [scale, centre_dx])
