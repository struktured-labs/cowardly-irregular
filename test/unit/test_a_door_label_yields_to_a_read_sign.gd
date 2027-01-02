extends GutTest

## Rivet Row Tunnels F1 at 200% (.961 pictures): beside the exit sign, "Enter Village" drew straight across "▼ Exit to Rivet Row" and neither read.

const DIR := "res://src/maps/dungeons/"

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


func _words(sign: Signpost) -> Rect2:
	var box := sign._label.get_global_rect()
	var w: float = minf(sign._words_w, box.size.x) if sign._words_w > 0.0 else box.size.x
	return Rect2(box.position + Vector2((box.size.x - w) * 0.5, 0), Vector2(w, box.size.y))


func _doors(cave: Node) -> Array:
	return cave.transitions.get_children().filter(func(n): return n is AreaTransition and not n.is_queued_for_deletion() and n._indicator_label != null and n._indicator_label.visible and n._indicator_label.text != "")


func _cave_floor(f: String, floor_num: int) -> Node:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var cave: Node = load(DIR + f).new()
	cave.current_floor = floor_num
	cave.set_meta("restoring_floor", true)
	vp.add_child(cave)
	return cave


func _stand(cave: Node, at: Vector2) -> void:
	cave.player.teleport(at)
	cave.camera.reset_smoothing()
	for i in 3:
		await get_tree().process_frame


func test_no_door_label_draws_across_the_sign_the_player_reads() -> void:
	var read := 0
	var yielded := 0
	var crossed: Array = []
	for size in [1.0, SettingsMenu.TEXT_SIZE_PRESETS.max()]:
		GameState.text_size_scale = size
		for f in _caves():
			var probe: Node = load(DIR + f).new()
			var floors: int = probe.total_floors
			probe.free()
			for floor_num in range(1, floors + 1):
				var cave := _cave_floor(f, floor_num)
				var doors := _doors(cave)
				for sign in cave.transitions.get_children():
					if not sign is Signpost or sign.is_queued_for_deletion():
						continue
					await _stand(cave, sign.global_position)
					if not sign._label.is_visible_in_tree():
						continue
					read += 1
					for door in doors:
						var l: Label = door._indicator_label
						if not l.get_global_rect().intersects(_words(sign)):
							continue
						if l.self_modulate.a <= 0.0:
							yielded += 1
						else:
							crossed.append("%s floor %d, text %d%%: '%s' draws across '%s' at %s" % [f, floor_num, int(size * 100), l.text, sign.sign_text.left(40), Vector2i(sign.position / 32.0)])
				cave.get_parent().queue_free()
				await get_tree().process_frame
	assert_gt(read, 20, "CONTROL: the caves' signs were read (%d)" % read)
	assert_gt(yielded, 0, "CONTROL: some door label met a read sign and gave way, or the crossing is never tested")
	assert_eq(crossed, [], "a door label draws across the sign the player is reading:\n" + "\n".join(crossed))


func test_the_door_label_speaks_again_at_its_door() -> void:
	GameState.text_size_scale = SettingsMenu.TEXT_SIZE_PRESETS.max()
	var cave := _cave_floor("RivetRowTunnels.gd", 1)
	var door: AreaTransition = null
	for d in _doors(cave):
		if d._indicator_label.text == "Enter Village":
			door = d
	assert_not_null(door, "CONTROL: Rivet Row Tunnels F1 has its 'Enter Village' door")
	if door == null:
		return
	await _stand(cave, door.global_position)
	assert_eq(door._indicator_label.self_modulate.a, 1.0, "standing in the doorway, its label shows")
