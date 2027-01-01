extends GutTest
## The battle command menu's AP readout sits in the panel's top padding; at no Text Size may its drawn text cross a row's label or cost.

const Win98MenuClass := preload("res://src/ui/Win98Menu.gd")
var _saved_scale: float = 1.0


func before_each() -> void:
	_saved_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _saved_scale


func _presets() -> Array:
	var p: Array = load("res://src/ui/SettingsMenu.gd").get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "CONTROL: TEXT_SIZE_PRESETS has several steps")
	return p


## The drawn box of a label's text, not its node: right-aligned text sits at the right of a wide node.
func _text_rect(l: Label) -> Rect2:
	var font: Font = l.get_theme_font("font")
	var px: int = l.get_theme_font_size("font_size")
	var w: float = font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var r: Rect2 = l.get_global_rect()
	var x: float = r.end.x - w if l.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT else r.position.x
	return Rect2(x, r.position.y, w, font.get_height(px))


func test_the_ap_readout_crosses_no_row_text() -> void:
	var judged := 0
	for scale in _presets():
		GameState.text_size_scale = float(scale)
		var holder := Control.new()
		add_child_autofree(holder)
		holder.size = Vector2(1280, 720)
		var root = Win98MenuClass.new()
		root.battle_mode = true
		root.is_root_menu = true
		holder.add_child(root)
		## The real command menu's order (BattleCommandMenu): Auto, Trust, then the costed quick slots, then Attack.
		root.setup("Mage", [{"id": "autobattle", "label": "Auto: this turn"}, {"id": "trust_toggle", "label": "Trust (every turn): OFF"},
			{"id": "ability_menu_thundaga", "label": "Thundaga", "cost": 12, "submenu": [{"id": "t", "label": "Goblin"}]},
			{"id": "attack_menu", "label": "Attack"}, {"id": "defer", "label": "Defer"}], Vector2(400, 420), "mage")
		for i in 3:
			await get_tree().process_frame
		var ap: Label = root._ap_label
		assert_not_null(ap, "CONTROL: a battle root menu builds its AP readout")
		if ap == null:
			root.force_close()
			continue
		assert_ne(ap.text, "", "CONTROL: the AP readout has text")
		assert_gte(UiFont.scale_for(ap.get_theme_font_size("font_size")), UiFont.scale_for(TextScale.scaled(UiFont.body_px())),
			"%.0f%%: the AP readout draws below the body's step" % (float(scale) * 100.0))
		var ap_rect := _text_rect(ap)
		for n in root.find_children("*", "Label", true, false):
			var l := n as Label
			if l == ap or not l.is_visible_in_tree() or l.text == "" or not (l.name in ["Label", "Cost"]):
				continue
			assert_false(ap_rect.intersects(_text_rect(l)),
				"%.0f%%: the AP readout '%s' %s crosses row text '%s' %s" % [float(scale) * 100.0, ap.text, ap_rect, l.text, _text_rect(l)])
			judged += 1
		root.force_close()
	assert_gt(judged, 0, "CONTROL: some row text was judged")
