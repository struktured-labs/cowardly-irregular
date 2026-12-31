extends GutTest

## .948: pushed off a crystal, a Castle floor 2 sign stood in the stairs' trigger halo, so walking up to read it carried the party upstairs.
## Its only detector was a segfault in another guard; this one names the sign and the stair, at 100% and the largest Text Size.

const DIR := "res://src/maps/dungeons/"
var _was_scale: float = 1.0


func before_each() -> void:
	_was_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _was_scale


func _caves() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(DIR):
		if not f.ends_with(".gd") or f == "DragonCave.gd":
			continue
		var s: Script = load(DIR + f)
		if s == null or not s.can_instantiate():
			continue
		var probe: Object = s.new()
		# Whispering Cave is not a DragonCave but places its own signs, so it is judged too.
		var is_cave: bool = probe is DragonCave or f == "WhisperingCave.gd"
		if probe is Node:
			(probe as Node).free()
		if is_cave:
			out.append(f)
	return out


func test_no_sign_stands_where_a_stair_would_carry_its_reader_off() -> void:
	var signs := 0
	var whispering := 0
	var halos := 0
	var bad: Array = []
	for size in [1.0, SettingsMenu.TEXT_SIZE_PRESETS.max()]:
		GameState.text_size_scale = size
		for f in _caves():
			var probe: Node = load(DIR + f).new()
			var floors: int = probe.total_floors
			probe.free()
			for floor_num in range(1, floors + 1):
				var vp := SubViewport.new()
				add_child_autofree(vp)
				var cave: Node = load(DIR + f).new()
				cave.current_floor = floor_num
				cave.set_meta("restoring_floor", true)
				vp.add_child(cave)
				var halo: Dictionary = Signpost.trigger_halo(cave.spawn_points, int(cave.TILE_SIZE), Signpost.TOUCH_SPAWNS)
				halos += int(not halo.is_empty())
				for n in cave.transitions.get_children():
					if not n is Signpost or n.is_queued_for_deletion():
						continue
					signs += 1
					whispering += int(f == "WhisperingCave.gd")
					var cell := Vector2i((n as Node2D).position / float(cave.TILE_SIZE))
					if halo.has(cell):
						bad.append("%s floor %d, text %d%%: '%s' at %s is inside a stair or exit halo" % [f, floor_num, int(size * 100), (n as Signpost).sign_text, cell])
				vp.queue_free()
	assert_true(whispering > 0, "CONTROL: Whispering Cave, which places its own signs, was judged (%d signs)" % whispering)
	assert_gt(signs, 100, "CONTROL: the caves built signs to judge (%d)" % signs)
	assert_gt(halos, 40, "CONTROL: the floors have stair halos to stand in (%d)" % halos)
	assert_eq(bad, [], "a sign is read from where you stand, so it never stands where a stair moves you:\n" + "\n".join(bad))
