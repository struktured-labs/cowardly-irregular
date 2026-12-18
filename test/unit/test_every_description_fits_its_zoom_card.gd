extends GutTest

## Every real ability description, zoomed at the smallest and largest Text Size, draws inside its box and above list size.

var _saved_scale: float = 1.0


func before_all() -> void:
	_saved_scale = GameState.text_size_scale


func after_all() -> void:
	GameState.text_size_scale = _saved_scale


func _descriptions() -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/abilities.json"))
	var all: Dictionary = (parsed as Dictionary).get("abilities", parsed)
	var out := {}
	for id in all:
		if all[id] is Dictionary and str(all[id].get("description", "")) != "":
			out[str(id)] = str(all[id]["description"])
	return out


## Each description's card at `scale`: [id, drawn line height, box height, px, floor px].
func _measure(scale: float, descs: Dictionary) -> Array:
	GameState.text_size_scale = scale
	var holder := Control.new()
	add_child_autofree(holder)
	holder.size = Vector2(1280, 720)
	var out: Array = []
	for id in descs:
		var card := AbilityZoomCard.new()
		holder.add_child(card)
		card.show_for(str(id), descs[id], null)
		await get_tree().process_frame
		await get_tree().process_frame
		var d: Label = card.description_label()
		var px: int = d.get_theme_font_size("font_size")
		var drawn: float = float(d.get_line_count()) * d.get_theme_font("font").get_height(px)
		out.append([str(id), drawn, card.description_box().y, px, AbilityZoomCard.unzoomed_px()])
		holder.remove_child(card)
		card.free()
	return out


func test_every_description_fits_its_card_at_both_ends_of_text_size() -> void:
	var descs := _descriptions()
	assert_gt(descs.size(), 250, "CONTROL: the whole kit's descriptions are read (%d)" % descs.size())
	var presets: Array = SettingsMenu.TEXT_SIZE_PRESETS
	var bad: Array = []
	var checked := 0
	var longest := ["", 0.0, 0.0]
	for scale in [presets.min(), presets.max()]:
		for m in await _measure(float(scale), descs):
			checked += 1
			if m[1] / maxf(m[2], 1.0) > longest[1] / maxf(longest[2], 1.0):
				longest = ["@%s %s" % [str(scale), m[0]], m[1], m[2]]
			if m[1] > m[2] + 0.5:
				bad.append("@%s %s: draws %d px in a %d px box at %d px" % [str(scale), m[0], int(m[1]), int(m[2]), m[3]])
			if m[3] < m[4]:
				bad.append("@%s %s: %d px, under the list's own %d px" % [str(scale), m[0], m[3], m[4]])
	gut.p("    fullest box: %s, %d of %d px" % [longest[0], int(longest[1]), int(longest[2])])
	assert_eq(checked, descs.size() * 2, "CONTROL: every description was measured at both ends")
	assert_eq(bad, [], "a zoomed description draws inside its box and never below list size")


func test_the_zoom_grows_with_text_size() -> void:
	var presets: Array = SettingsMenu.TEXT_SIZE_PRESETS
	var descs := {"fire": str(_descriptions().get("fire", "Fire"))}
	var small: Array = await _measure(float(presets.min()), descs)
	var large: Array = await _measure(float(presets.max()), descs)
	assert_gt(int(large[0][4]), int(small[0][4]), "CONTROL: the list floor itself grows with Text Size")
	assert_gte(int(large[0][3]), int(large[0][4]), "the largest Text Size's zoom is at least its list size")
