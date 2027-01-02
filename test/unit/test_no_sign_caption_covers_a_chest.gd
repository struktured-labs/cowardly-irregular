extends GutTest

## Castle F1 (.949 pictures): the foyer lore caption was drawn across a chest, the one on its right at 100% and the one on its left at 200%; moved off them (.950), at 200% it lay over the lever.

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
		var is_cave: bool = (probe is DragonCave and f != "DragonCave.gd") or f == "WhisperingCave.gd"
		if probe is Node:
			(probe as Node).free()
		if is_cave:
			out.append(f)
	return out


func _chest_rect(chest: TreasureChest) -> Rect2:
	var s: Sprite2D = chest.sprite
	var r: Rect2 = s.get_rect()
	return Rect2(chest.position + s.position + r.position * s.scale, r.size * s.scale)


# A lever draws one cell, the size of its 28 px press box.
func _lever_rect(lever: Node2D) -> Rect2:
	return Rect2(lever.global_position - Vector2(14, 14), Vector2(28, 28))


func _levers(cave: Node) -> Array:
	return cave.find_children("Lever_*", "Area2D", true, false).filter(func(n): return not n.is_queued_for_deletion())


func _plates(cave: Node) -> Array:
	return cave.find_children("Plate_*", "Area2D", true, false).filter(func(n): return not n.is_queued_for_deletion())


const _PLATE_REACH := 14.0 + InteractGeometry.PLAYER_COLLISION_RADIUS


func _face_rect(npc: OverworldNPC) -> Rect2:
	var s: Sprite2D = npc.sprite
	var r: Rect2 = s.get_rect()
	return Rect2(npc.global_position + s.position + r.position * s.scale, r.size * s.scale)


func _faces(cave: Node) -> Array:
	return cave.find_children("*", "OverworldNPC", true, false).filter(func(n): return not n.is_queued_for_deletion() and n.sprite and n.sprite.texture)


func _words_rect(sign: Signpost) -> Rect2:
	var l: Label = sign._label
	var wide := WorldToast.words_width(l.text, l.size.x, l.get_theme_font_size("font_size"))
	return Rect2(sign.position + l.position + Vector2((l.size.x - wide) * 0.5, 0), Vector2(wide, l.size.y))


# The cave itself found no cell clear of traps, halos, the crystal and every chest and lever for this text: there covering is the trade, not a miss.
func _no_room(cave: Node, floor_num: int, sign: Signpost) -> bool:
	if not cave is DragonCave:
		return false
	var cell := Vector2i(sign.position / 32.0)
	return not cave._has_clean_cell(floor_num, cell, sign.sign_text, cell)


# A traded covering is harmless only if the player cannot stand where the caption shows and still reach the prop: the sign's show zone and the prop's reach never meet.
func _in_reach_while_shown(sign: Signpost, prop_at: Vector2, reach: float) -> bool:
	return sign.global_position.distance_to(prop_at) <= InteractGeometry.SIGNPOST_RADIUS_FLAT + reach


const _LEVER_REACH := 14.0 + InteractGeometry.INTERACT_EDGE_REACH + InteractGeometry.PLAYER_COLLISION_RADIUS


func test_no_sign_caption_covers_a_chest() -> void:
	var chests := 0
	var held := 0
	var crossed: Array = []
	var no_room: Array = []
	var plates := 0
	var hidden: Array = []
	var levers := 0
	var people := 0
	var faced: Array = []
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
				var boxes: Array = cave.transitions.get_children().filter(func(n): return n is TreasureChest and not n.is_queued_for_deletion() and n.sprite and n.sprite.texture)
				var pulls: Array = _levers(cave)
				var steps: Array = _plates(cave)
				plates += steps.size()
				var folk: Array = _faces(cave)
				people += folk.size()
				if boxes.is_empty() and pulls.is_empty() and folk.is_empty():
					vp.queue_free()
					continue
				chests += boxes.size()
				levers += pulls.size()
				for sign in cave.transitions.get_children():
					if not sign is Signpost or sign.is_queued_for_deletion():
						continue
					cave.player.teleport(sign.position)
					cave.camera.reset_smoothing()
					await get_tree().process_frame
					await get_tree().process_frame
					sign._keep_flat_label_on_screen()
					var words := _words_rect(sign)
					for chest in boxes:
						held += 1
						if words.intersects(_chest_rect(chest)):
							(no_room if _no_room(cave, floor_num, sign) and not _in_reach_while_shown(sign, chest.global_position, InteractGeometry.CHEST_GRAB_RADIUS_FLAT) else crossed).append("%s floor %d, text %d%%: '%s' at %s covers the chest at %s" % [f, floor_num, int(size * 100), sign.sign_text.left(40), Vector2i(sign.position / 32.0), Vector2i(chest.position / 32.0)])
					for lever in pulls:
						held += 1
						if words.intersects(_lever_rect(lever)):
							(no_room if _no_room(cave, floor_num, sign) and not _in_reach_while_shown(sign, lever.global_position, _LEVER_REACH) else crossed).append("%s floor %d, text %d%%: '%s' at %s covers the lever at %s" % [f, floor_num, int(size * 100), sign.sign_text.left(40), Vector2i(sign.position / 32.0), Vector2i(lever.global_position / 32.0)])
					for plate in steps:
						if words.intersects(_lever_rect(plate)) and _in_reach_while_shown(sign, plate.global_position, _PLATE_REACH):
							hidden.append("%s floor %d, text %d%%: '%s' at %s hides the plate at %s" % [f, floor_num, int(size * 100), sign.sign_text.left(40), Vector2i(sign.position / 32.0), Vector2i(plate.global_position / 32.0)])
					for npc in folk:
						if words.intersects(_face_rect(npc)):
							faced.append("%s floor %d, text %d%%: '%s' at %s covers %s at %s" % [f, floor_num, int(size * 100), sign.sign_text.left(40), Vector2i(sign.position / 32.0), npc.npc_name, Vector2i(npc.global_position / 32.0)])
				vp.queue_free()
	assert_gt(plates, 2, "CONTROL: the caves built pressure plates to judge (%d)" % plates)
	assert_eq(hidden, [], "a caption never hides a plate the player can step on while it shows:\n" + "\n".join(hidden))
	assert_gt(people, 4, "CONTROL: the caves placed people to judge (%d)" % people)
	assert_eq(faced, [], "a person is never placed under a sign's words (Castle F1 foyer at 200%, .950 pictures):\n" + "\n".join(faced))
	assert_gt(levers, 10, "CONTROL: the caves built levers to judge (%d)" % levers)
	assert_gt(chests, 40, "CONTROL: the caves built chests to judge")
	assert_gt(held, chests, "CONTROL: signs were held against the chests")
	assert_eq(crossed, [], "a sign's caption never covers a chest or a lever the player can reach while it shows:\n" + "\n".join(crossed))
	# Known trade: at 200% a long caption on a crowded floor (Castle F2's council room beat spans 11 cells) has no cell clear of every chest and lever; it keeps clear of the crystal instead.
	for line in no_room:
		assert_true((line as String).contains("text 200%"), "only the largest Text Size may run out of room: " + str(line))
	gut.p("no clean cell, so the authored spot stands (each prop out of reach while its caption shows):\n" + "\n".join(no_room))


## The overlap test reports a real covering: a caption laid over a chest is caught, one laid beside it is not.
func test_a_caption_over_a_chest_is_reported() -> void:
	var chest := TreasureChest.new()
	chest.position = Vector2(320, 320)
	add_child_autofree(chest)
	var r := _chest_rect(chest)
	assert_true(r.size.x > 0.0, "CONTROL: the chest has a drawn rect")
	assert_true(Rect2(r.get_center() - Vector2(40, 4), Vector2(80, 8)).intersects(r), "a caption across the chest is reported")
	assert_false(Rect2(r.position - Vector2(0, 40), Vector2(80, 8)).intersects(r), "a caption above the chest is not")


## The keep-out really covers a chest from above and, near the map top, from below (a caption with no room upward drops under the post).
func test_a_chest_keeps_captions_off_it() -> void:
	var cave := DragonCave.new()
	autofree(cave)
	cave._chest_cells = [Vector2i(8, 2), Vector2i(8, 12)]
	var keep: Dictionary = cave._prop_keep_out("A short line.")
	assert_true(keep.has(Vector2i(8, 13)), "a sign just below a chest reads its words across it")
	assert_true(keep.has(Vector2i(8, 1)), "a sign above a chest by the map top drops its words onto it")
	assert_false(keep.has(Vector2i(8, 11)), "a sign above a chest mid-map keeps its words above, clear of it")
