extends GutTest

## struktured 2026-11-29: use the Cowir Pixel 5x7 face almost everywhere, and bump the
## undersized spots (gray item descriptions, the item list) that were still drawing at 1x.

const PRESETS := [0.8, 1.0, 1.25, 1.5, 2.0]


func after_each() -> void:
	_set_scale(1.0)
	UiFont.read_tier = UiFont.READ_TIER_PIXEL
	UiFont.install(UiFont.READ_TIER_PIXEL)


func _set_scale(s: float) -> void:
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs and "text_size_scale" in gs:
		gs.text_size_scale = s


func _assert_face_and_body(c: Control, slot: StringName, what: String) -> void:
	assert_not_null(c, "CONTROL: %s must exist" % what)
	if c == null:
		return
	var font: Font = c.get_theme_font(slot)
	assert_eq(font, UiFont.display(), "%s must draw the Cowir Pixel 5x7 face" % what)
	var px: int = c.get_theme_font_size(slot)
	assert_gte(px, UiFont.body_px() if is_equal_approx(_scale(), 1.0) else 1,
		"%s size %d should be at least body_px (%d) at 100%% text size" % [what, px, UiFont.body_px()])
	if is_equal_approx(_scale(), 1.0):
		assert_gte(UiFont.scale_for(px), 2, "%s at 100%% must draw at 2x, not the tiny 1x face (size %d)" % [what, px])


func _scale() -> float:
	var gs = get_tree().root.get_node_or_null("GameState")
	if gs and "text_size_scale" in gs:
		return float(gs.text_size_scale)
	return 1.0


func test_body_px_is_the_first_2x_step() -> void:
	## From the face, so it holds under COWIR_UIFONT_NOMINAL; the shipped face is still pinned to 14 below.
	assert_eq(UiFont.scale_for(UiFont.body_px() - 1), 1, "CONTROL: one size under body_px (%d) is still 1x at nominal %d" % [UiFont.body_px() - 1, UiFont.nominal()])
	assert_eq(UiFont.scale_for(UiFont.body_px()), 2, "body_px (%d) draws at 2x at nominal %d" % [UiFont.body_px(), UiFont.nominal()])
	if UiFont.nominal() == UiFont.NOMINAL_SIZE:
		assert_eq(UiFont.body_px(), 14, "with the shipped nominal %d, 14 is the first size that snaps to 2x" % UiFont.NOMINAL_SIZE)
	else:
		pending("nominal %d set by COWIR_UIFONT_NOMINAL; the shipped 14 is judged at nominal %d" % [UiFont.nominal(), UiFont.NOMINAL_SIZE])


func test_the_production_reading_tier_is_the_pixel_face() -> void:
	assert_eq(UiFont.read_tier, UiFont.READ_TIER_PIXEL, "default read_tier is pixel")
	var rt := RichTextLabel.new()
	add_child_autofree(rt)
	var le := LineEdit.new()
	add_child_autofree(le)
	var tip := Label.new()
	add_child_autofree(tip)
	assert_eq(rt.get_theme_font("normal_font"), UiFont.display(), "dialogue / RTL uses the pixel face")
	assert_eq(le.get_theme_font("font"), UiFont.display(), "typed text uses the pixel face")
	assert_eq(tip.get_theme_font("font"), UiFont.display(), "a Label uses the pixel face")
	assert_eq(UiFont.body(), UiFont.display())
	assert_eq(UiFont.display().font_name, UiFont.FACE_NAME)


func test_the_item_list_and_gray_details_use_the_body_size() -> void:
	_set_scale(1.0)
	var menu = load("res://src/ui/ItemsMenu.gd").new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(menu)
	menu.setup([], {"potion": 2, "elixir": 1, "hi_potion": 1})
	await get_tree().process_frame
	await get_tree().process_frame
	var names := _labels_named(menu, "Name")
	assert_gt(names.size(), 0, "CONTROL: the bag must list item names")
	for l in names:
		_assert_face_and_body(l, &"font", "item list row '%s'" % l.text)
	var desc: Label = menu.find_child("Description", true, false)
	_assert_face_and_body(desc, &"font", "item description")
	var flavor: Label = menu.find_child("Flavor", true, false)
	assert_not_null(flavor, "CONTROL: potion/elixir authors flavor text")
	if flavor:
		_assert_face_and_body(flavor, &"font", "gray item flavor")
		assert_eq(flavor.get_theme_color("font_color"), menu.DISABLED_COLOR,
			"flavor stays the dim gray, just not tiny")


func test_item_details_do_not_overlap_or_leave_the_panel_at_any_text_size() -> void:
	var overflowing: Array = []
	for s in PRESETS:
		_set_scale(s)
		var menu = load("res://src/ui/ItemsMenu.gd").new()
		menu.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child_autofree(menu)
		# elixir authors a long flavor plus two effect lines
		menu.setup([], {"elixir": 1})
		await get_tree().process_frame
		await get_tree().process_frame
		var panel = menu.get_node_or_null("DetailsPanel")
		assert_not_null(panel, "CONTROL: details panel @%sx" % s)
		if panel == null:
			continue
		var labels: Array = []
		for c in panel.get_children():
			if c is Label:
				labels.append(c)
		for i in labels.size():
			var a: Label = labels[i]
			var ar := Rect2(a.position, a.size)
			if a.position.x + a.size.x > panel.size.x + 1.0:
				overflowing.append("@%sx '%s' runs past the panel (right=%.0f panel=%.0f)"
					% [s, a.text.substr(0, 24), a.position.x + a.size.x, panel.size.x])
			for j in range(i + 1, labels.size()):
				var b: Label = labels[j]
				var br := Rect2(b.position, b.size)
				# Titles and names can share a row with an icon; only flag vertical text collisions
				# when both are wrapped/body lines with actual overlap of their rects, not a touch.
				if ar.grow(-0.5).intersects(br.grow(-0.5)):
					overflowing.append("@%sx '%s' overlaps '%s'"
						% [s, a.text.substr(0, 20), b.text.substr(0, 20)])
	assert_eq(overflowing, [], "item details must stay in the panel and off each other: %s" % [overflowing])


func test_shop_and_equipment_descriptions_use_the_body_size() -> void:
	_set_scale(1.0)
	var shop = load("res://src/exploration/ShopScene.gd").new()
	add_child_autofree(shop)
	var shelf: Array = load("res://src/exploration/VillageShop.gd").ITEM_INVENTORY.duplicate()
	shop.setup(0, "General Store", shelf)
	shop._open_buy_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	var shop_desc: Label = shop.description_label
	_assert_face_and_body(shop_desc, &"font", "shop description")

	var pc = load("res://src/battle/Combatant.gd").new()
	pc.combatant_name = "Bram"
	pc.equipped_weapon = "bronze_sword"
	add_child_autofree(pc)
	var equip = load("res://src/ui/EquipmentMenu.gd").new()
	equip.set_anchors_preset(Control.PRESET_FULL_RECT)
	equip.mode = 1
	equip.selected_slot = 0
	add_child_autofree(equip)
	equip.setup(pc, ["bronze_sword", "iron_sword"], ["leather_armor"], [])
	await get_tree().process_frame
	await get_tree().process_frame
	var eq_desc: Label = equip.find_child("Description", true, false)
	_assert_face_and_body(eq_desc, &"font", "equipment gray description")
	var eq_name: Label = equip.find_child("Name", true, false)
	if eq_name:
		_assert_face_and_body(eq_name, &"font", "equipment item list name")


func test_battle_log_and_battle_dialogue_use_the_body_size() -> void:
	_set_scale(1.0)
	var log := RichTextLabel.new()
	add_child_autofree(log)
	RetroFont.configure_battle_log(log)
	_assert_face_and_body(log, &"normal_font", "battle log")
	assert_eq(log.get_theme_font_size("normal_font_size"), TextScale.scaled(14))

	var box = load("res://src/ui/BattleDialogue.gd").new()
	add_child_autofree(box)
	if box.has_method("_build_ui"):
		box._build_ui()
	await get_tree().process_frame
	if box.get("_text_label") != null:
		_assert_face_and_body(box._text_label, &"normal_font", "battle dialogue body")
	if box.get("_advance_hint") != null:
		_assert_face_and_body(box._advance_hint, &"font", "battle dialogue hint")


func _labels_named(root: Node, name: String) -> Array:
	var out: Array = []
	for c in root.find_children(name, "Label", true, false):
		out.append(c)
	return out
