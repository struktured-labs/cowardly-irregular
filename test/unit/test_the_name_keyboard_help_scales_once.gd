extends GutTest

## The name keyboard takes Text Size by scaling its whole panel. Its help line ALSO took TextScale.scaled(14),
## so it grew twice: help/key drawn ratio ran 0.688 -> 1.75 across the presets instead of a steady 0.875.
## Text is judged at its DRAWN size (px x scale). The keys arm is a control that the fix costs no key growth.

const KBD = preload("res://src/ui/VirtualKeyboard.gd")

var _saved: float = 1.0


func before_each() -> void:
	_saved = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.set_text_size_scale(_saved)


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step, or the preset loop proves nothing")
	return p


func _kbd(s: float) -> Control:
	GameState.set_text_size_scale(s)
	var k: Control = KBD.new()
	k.size = get_viewport().get_visible_rect().size
	add_child_autofree(k)
	return k


func _scale(k: Control) -> float:
	return (k._title_label.get_parent() as Control).scale.x


## The drawn px of the first letter key's label.
func _key_px(k: Control) -> float:
	for child in k._key_grid.get_children():
		if child is Label and (child as Label).text.length() == 1:
			return float((child as Label).get_theme_font_size("font_size")) * _scale(k)
	return 0.0


func test_the_keys_grow_at_every_text_size_step() -> void:
	var seen: Array = []
	for s in _presets():
		var k := _kbd(s)
		var px := _key_px(k)
		assert_gt(px, 0.0, "CONTROL: a letter key label was found at %s" % s)
		seen.append(snappedf(px, 0.01))
	for i in range(1, seen.size()):
		assert_gt(seen[i], seen[i - 1], "the keys' drawn text must grow at every Text Size step: %s" % [seen])


func test_the_help_line_keeps_its_size_against_the_keys() -> void:
	var ratios: Array = []
	for s in _presets():
		var k := _kbd(s)
		var key := _key_px(k)
		var help := float(k._help_label.get_theme_font_size("font_size")) * _scale(k)
		assert_gt(key, 0.0, "CONTROL: a letter key label was found at %s" % s)
		ratios.append(snappedf(help / maxf(key, 0.001), 0.001))
	for i in range(1, ratios.size()):
		assert_almost_eq(float(ratios[i]), float(ratios[0]), 0.001, "the help line grows with the panel, not on top of it: help/key drawn ratio per preset %s" % [ratios])
