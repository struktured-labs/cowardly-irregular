extends GutTest

## Castle F1 (.947, cowir-main 41162): "▾ Exit to Overworld" was drawn across the save crystal's base; a read caption must cross no crystal at 100% or the largest size.

const DIR := "res://src/maps/dungeons/"


# Restored in after_each, so an aborted sweep cannot leave every later file at the largest Text Size.
var _was_scale: float = 1.0


func before_each() -> void:
	_was_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _was_scale


func _caves() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(DIR):
		if not f.ends_with(".gd"):
			continue
		var s: Script = load(DIR + f)
		if s == null or not s.can_instantiate():
			continue
		var probe: Object = s.new()
		# Whispering Cave is not a DragonCave but places its own signs and crystal, so it is judged too.
		var is_cave: bool = (probe is DragonCave and f != "DragonCave.gd") or f == "WhisperingCave.gd"
		if probe is Node:
			(probe as Node).free()
		if is_cave:
			out.append(f)
	return out


# The crystal is always drawn; its prompt only while the party stands in its circle, so it counts only where a reader could see both.
func _both_can_show(sign: Signpost, sp: SavePoint) -> bool:
	var reach := InteractGeometry.SIGNPOST_RADIUS_FLAT + InteractGeometry.SAVE_RADIUS + 2.0 * InteractGeometry.PLAYER_COLLISION_RADIUS
	return sign.position.distance_to(sp.position) <= reach


func _crystal_rects(sp: SavePoint, with_prompt: bool = true) -> Array:
	var out: Array = []
	if sp._sprite and sp._sprite.texture:
		var r: Rect2 = sp._sprite.get_rect()
		out.append(Rect2(sp.position + sp._sprite.position + r.position * sp._sprite.scale, r.size * sp._sprite.scale))
	if sp._indicator and with_prompt:
		out.append(Rect2(sp.position + sp._indicator.position, sp._indicator.size))
	return out


func test_no_sign_caption_crosses_a_save_crystal() -> void:
	var crystals := 0
	var whispering := 0
	var held := 0
	var crossed: Array = []
	for size in [1.0, SettingsMenu.TEXT_SIZE_PRESETS.max()]:
		GameState.text_size_scale = size
		for f in _caves():
			var probe: Node = load(DIR + f).new()
			var floors: int = probe.total_floors
			probe.free()
			for floor_num in range(1, floors + 1):
				var vp := SubViewport.new()
				vp.size = Vector2i(1280, 720)
				add_child_autofree(vp)
				var cave: Node = load(DIR + f).new()
				cave.current_floor = floor_num
				cave.set_meta("restoring_floor", true)
				vp.add_child(cave)
				var points: Array = cave.transitions.get_children().filter(func(n): return n is SavePoint and not n.is_queued_for_deletion())
				if points.is_empty():
					vp.queue_free()
					continue
				for sp in points:
					crystals += 1
					whispering += int(f == "WhisperingCave.gd")
					sp._indicator.visible = true
				for sign in cave.transitions.get_children():
					if not sign is Signpost or sign.is_queued_for_deletion():
						continue
					cave.player.teleport(sign.position)
					cave.camera.reset_smoothing()
					await get_tree().process_frame
					await get_tree().process_frame
					sign._keep_flat_label_on_screen()
					var l: Label = sign._label
					var wide := WorldToast.words_width(l.text, l.size.x, l.get_theme_font_size("font_size"))
					var words := Rect2(sign.position + l.position + Vector2((l.size.x - wide) * 0.5, 0), Vector2(wide, l.size.y))
					for sp in points:
						for r in _crystal_rects(sp, _both_can_show(sign, sp)):
							held += 1
							if words.intersects(r):
								crossed.append("%s floor %d, text %d%%: '%s' at %s crosses the crystal at %s" % [f, floor_num, int(size * 100), sign.sign_text, Vector2i(sign.position / 32.0), Vector2i(sp.position / 32.0)])
				vp.queue_free()
	assert_true(whispering > 0, "CONTROL: Whispering Cave, which places its own crystal and signs, was judged (%d crystals)" % whispering)
	assert_gt(crystals, 20, "CONTROL: the caves built save crystals to judge")
	assert_gt(held, crystals * 2, "CONTROL: signs were held against each crystal's sprite and prompt")
	assert_eq(crossed, [], "a sign's caption never crosses a save crystal:\n" + "\n".join(crossed))


## The overlap test reports a real crossing: a caption laid over a crystal's own prompt is caught.
func test_a_caption_over_a_crystal_is_reported() -> void:
	var sp := SavePoint.new()
	sp.position = Vector2(320, 320)
	add_child_autofree(sp)
	await get_tree().process_frame
	var rects := _crystal_rects(sp)
	assert_gt(rects.size(), 0, "CONTROL: a crystal has a sprite or prompt to judge")
	var caption := Rect2(sp.position - Vector2(40, 10), Vector2(80, 20))
	assert_true(rects.any(func(r): return caption.intersects(r)), "a caption over the crystal intersects its rects")


## The prompt counts where a reader can see it with the caption, and only there (Whispering F3's lever hint is 160 px from its crystal).
func test_the_prompt_counts_only_where_both_can_show() -> void:
	var sp := SavePoint.new()
	sp.position = Vector2(336, 304)
	add_child_autofree(sp)
	var near := Signpost.new()
	near.position = sp.position + Vector2(-64, 0)
	autofree(near)
	var far := Signpost.new()
	far.position = sp.position + Vector2(-160, 0)
	autofree(far)
	await get_tree().process_frame
	assert_true(_both_can_show(near, sp), "a sign two cells from the crystal shares a reader with its prompt")
	assert_false(_both_can_show(far, sp), "a sign five cells off cannot show its caption while the prompt is up")
	assert_gt(_crystal_rects(sp, true).size(), _crystal_rects(sp, false).size(), "CONTROL: the prompt adds a rect when it counts")
