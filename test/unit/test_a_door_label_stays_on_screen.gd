extends GutTest

## Rivet Row Tunnels F1 at 200% (.961 pictures): standing at the exit, "Enter Village" ran off the right edge of the screen, the camera stopped by the side wall.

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


func _screen_rect(l: Control) -> Rect2:
	var xf := l.get_global_transform_with_canvas()
	return Rect2(xf.origin, l.size * xf.get_scale())


func test_every_door_label_shows_both_ends_while_the_player_stands_at_it() -> void:
	var judged := 0
	var slid := 0
	var off: Array = []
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
				for door in cave.transitions.get_children():
					if not door is AreaTransition or door.is_queued_for_deletion():
						continue
					var l: Label = door._indicator_label
					if l == null or not l.visible or l.text == "":
						continue
					cave.player.teleport(door.global_position)
					cave.camera.reset_smoothing()
					for i in 3:
						await get_tree().process_frame
					if l.self_modulate.a <= 0.0:
						continue
					judged += 1
					if absf(l.position.x + l.size.x * 0.5) > 0.5:
						slid += 1
					var r := _screen_rect(l)
					if r.position.x < 0.0 or r.end.x > vp.size.x:
						off.append("%s floor %d, text %d%%: '%s' at %s draws %d..%d on a %d px screen" % [f, floor_num, int(size * 100), l.text, Vector2i(door.global_position / 32.0), int(r.position.x), int(r.end.x), vp.size.x])
				vp.queue_free()
				await get_tree().process_frame
	assert_gt(judged, 10, "CONTROL: the caves built door labels to judge (%d)" % judged)
	assert_gt(slid, 0, "CONTROL: at least one door label sits by a side wall and had to slide in, or the edge is never tested")
	assert_eq(off, [], "a door label runs off the screen while the player stands at it:\n" + "\n".join(off))
