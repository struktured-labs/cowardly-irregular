extends GutTest

## struktured 2026-12-24: "maybe more traps where u take damage from spikes or timed traps etc ... poison traps".
## The rules: every trap warns first, can be crossed unhurt from either side at walking speed, and never takes the last HP.

const DIR := "res://src/maps/dungeons/"
const CAVE := DIR + "FireDragonCave.gd"
## OverworldPlayer.interior_speed, the slower of its two, so a crossing fair at this pace is fair at the other.
const WALK_PX_PER_S := 120.0


# Restored in after_each, so an aborted sign sweep cannot leave every later file at the largest Text Size.
var _was_scale: float = 1.0


func before_each() -> void:
	_was_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _was_scale


func _specs() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(DIR):
		if not f.ends_with(".gd"):
			continue
		var cave = load(DIR + f).new()
		autofree(cave)
		if not "floor_traps" in cave:
			continue
		for n in cave.floor_traps:
			for spec in cave.floor_traps[n]:
				out.append([f, int(n), spec, cave.floor_layouts[n]])
	return out


func _cells(spec: Dictionary) -> Array:
	var out: Array = []
	for c in spec["cells"]:
		out.append(Vector2i(int(c[0]), int(c[1])))
	return out


func test_every_trap_lies_on_bare_floor_clear_of_stairs_and_puzzles() -> void:
	var specs := _specs()
	assert_gt(specs.size(), 5, "CONTROL: the caves carry traps")
	for row in specs:
		var where := "%s floor %d %s" % [row[0], row[1], row[2]["kind"]]
		assert_true(str(row[2]["kind"]) in DungeonTraps.KINDS, "%s: a kind the layer knows" % where)
		var cells := _cells(row[2])
		for i in cells.size():
			var c: Vector2i = cells[i]
			assert_eq(str(row[3][c.y])[c.x], ".", "%s: %s must be bare floor" % [where, c])
			if i > 0:
				assert_eq(absi(c.x - cells[i - 1].x) + absi(c.y - cells[i - 1].y), 1, "%s: its cells must touch in order" % where)
			for y in (row[3] as Array).size():
				for x in str(row[3][y]).length():
					if not str(row[3][y])[x] in ["M", ".", "l"]:
						assert_gt(absi(c.x - x) + absi(c.y - y), 1, "%s: %s is right beside '%s'" % [where, c, str(row[3][y])[x]])


## A walk at WALK_PX_PER_S through the run, sampled every 20 ms: the share of start times that end unhurt.
func _safe_share(spec: Dictionary, cells: Array) -> float:
	var per_cell := 32.0 / WALK_PX_PER_S * 1000.0
	var good := 0
	var tried := 0
	for start in range(0, DungeonTraps.cycle_ms(spec), 20):
		tried += 1
		var unhurt := true
		var t := 0.0
		while t < per_cell * cells.size() and unhurt:
			unhurt = not DungeonTraps.bites(spec, cells[int(t / per_cell)], float(start) + t)
			t += 20.0
		if unhurt:
			good += 1
	return float(good) / float(tried)


func test_every_trap_can_be_crossed_unhurt_from_both_sides() -> void:
	for row in _specs():
		var cells := _cells(row[2])
		for way in 2:
			var share := _safe_share(row[2], cells)
			assert_gt(share, 0.12, "%s floor %d %s: only %d%% of starts get through" % [row[0], row[1], row[2]["kind"], int(share * 100)])
			assert_lt(share, 1.0, "%s floor %d %s: CONTROL: walking in blind must sometimes hurt" % [row[0], row[1], row[2]["kind"]])
			cells.reverse()


func test_a_trap_warns_before_it_hurts() -> void:
	for kind in DungeonTraps.KINDS:
		var spec := {"kind": kind, "cells": [[1, 1], [2, 1]]}
		var before := "down"
		for t in range(0, DungeonTraps.cycle_ms(spec), 10):
			var now := str(DungeonTraps.state_at(spec, 0, t)[0])
			if now == "up":
				assert_ne(before, "down", "%s must warn between resting and hurting" % kind)
			if now != "up":
				assert_false(DungeonTraps.bites(spec, Vector2i(1, 1), t), "%s must not hurt while %s" % [kind, now])
			before = now
		assert_gte(int(DungeonTraps.CYCLE[kind][1]), 400, "%s: a warning a person can act on" % kind)


func test_the_last_point_is_never_taken() -> void:
	assert_eq(DungeonTraps.hurt(100, 100, 0.08), 92, "a share of max HP")
	assert_eq(DungeonTraps.hurt(5, 100, 0.08), 1, "never below one")
	assert_eq(DungeonTraps.hurt(1, 100, 0.08), 1, "one stays one")
	assert_eq(DungeonTraps.hurt(0, 100, 0.08), 0, "and it does not raise the fallen")
	assert_eq(DungeonTraps.hurt(10, 10, 0.01), 9, "a small share still stings")


func _member(hp: int, up: bool = true) -> Combatant:
	var m := Combatant.new()
	add_child_autofree(m)
	m.max_hp = 100
	m.current_hp = hp
	m.is_alive = up
	return m


class Rig extends DungeonTraps:
	var members: Array = []
	func _party() -> Array:
		return members


func _rig() -> Array:
	var vp := SubViewport.new()
	vp.size = Vector2i(64, 64)
	add_child_autofree(vp)
	var cave: DragonCave = load(CAVE).new()
	cave.current_floor = 2
	cave.set_meta("restoring_floor", true)
	vp.add_child(cave)
	cave._trap_layer.set_process(false)
	var rig := Rig.new()
	cave.add_child(rig)
	rig.attach(cave)
	rig.rebuild_floor(2)
	rig.set_process(false)
	rig.members = [_member(100), _member(3), _member(0, false)]
	return [cave, rig]


func test_standing_on_raised_spikes_hurts_the_party_once() -> void:
	var r := _rig()
	var cave: DragonCave = r[0]
	var rig: Rig = r[1]
	cave.player.teleport(Vector2(4, 1) * 32.0 + Vector2(16, 16))
	rig._clock_ms = 100.0
	rig._process(0.0)
	assert_eq(rig.members[0].current_hp, 100, "CONTROL: lowered spikes are floor")
	rig._clock_ms = 1300.0 + 450.0 + 50.0
	cave._transitioning = true
	rig._process(0.0)
	assert_eq(rig.members[0].current_hp, 100, "nothing hurts during a stair")
	cave._transitioning = false
	cave.player.set_can_move(false)
	rig._process(0.0)
	assert_eq(rig.members[0].current_hp, 100, "nothing hurts a player who cannot move away")
	cave.player.set_can_move(true)
	rig._process(0.0)
	assert_eq(rig.members[0].current_hp, 92, "raised spikes hurt")
	assert_eq(rig.members[1].current_hp, 1, "and stop at one")
	assert_eq(rig.members[2].current_hp, 0, "the fallen are left alone")
	rig._process(0.016)
	assert_eq(rig.members[0].current_hp, 92, "the same spikes do not hurt again at once")


func test_poison_ticks_as_you_walk_and_wears_off() -> void:
	var rig: Rig = _rig()[1]
	rig.spring("vent")
	assert_eq(rig.members[0].current_hp, 100, "CONTROL: the gas itself takes nothing")
	for i in DungeonTraps.POISON_STEPS:
		rig._on_step(i)
	var left: int = rig.members[0].current_hp
	assert_eq(left, 100 - 2 * DungeonTraps.POISON_STEPS / DungeonTraps.POISON_EVERY, "a little every few steps")
	for i in 30:
		rig._on_step(i)
	assert_eq(rig.members[0].current_hp, left, "and then it is over")


## Signs, chests, crystals and stairs are placed while the floor builds, so they are read off the built floor, not the map rows.
func test_no_trap_lies_under_anything_the_floor_places() -> void:
	var judged := 0
	for row in _specs():
		var vp := SubViewport.new()
		vp.size = Vector2i(64, 64)
		add_child_autofree(vp)
		var cave: DragonCave = load(DIR + str(row[0])).new()
		cave.current_floor = row[1]
		cave.set_meta("restoring_floor", true)
		vp.add_child(cave)
		for prop in cave.transitions.get_children():
			if prop.is_queued_for_deletion() or not prop is Node2D:
				continue
			judged += 1
			var at := Vector2i((prop as Node2D).position / 32.0)
			assert_false(at in _cells(row[2]), "%s floor %d: %s stands on the %s" % [row[0], row[1], prop.name, row[2]["kind"]])
		assert_false(Vector2i(cave.spawn_points["default"] / 32.0) in _cells(row[2]), "%s floor %d: nobody arrives on a trap" % [row[0], row[1]])
	assert_gt(judged, 20, "CONTROL: the built floors had signs, stairs and chests to judge")


func test_an_open_menu_or_dialogue_holds_every_trap() -> void:
	var r := _rig()
	var cave: DragonCave = r[0]
	var rig: Rig = r[1]
	cave.player.teleport(Vector2(4, 1) * 32.0 + Vector2(16, 16))
	rig._clock_ms = 1800.0
	InputLockManager.push_lock("trap_test")
	rig._process(0.0)
	var held: int = rig.members[0].current_hp
	InputLockManager.pop_lock("trap_test")
	rig._process(0.0)
	assert_eq(held, 100, "a locked player is never hurt")
	assert_eq(rig.members[0].current_hp, 92, "CONTROL: the same spot hurts once the lock is gone")


func test_every_drawn_frame_exists_in_its_strip() -> void:
	for kind in DungeonTraps.ART_KINDS:
		var e: Dictionary = VillageProp.prop_art_entry(kind, "dungeon")
		assert_false(e.is_empty(), "%s has a drawn strip" % kind)
		var seen := {}
		for state in ["down", "warn", "up"]:
			for into in range(0, 1200, 60):
				var f := DungeonTraps.art_frame(kind, state, into)
				seen[f] = true
				assert_lt(f, int(e.get("frames", 1)), "%s: frame %d while %s is past the strip" % [kind, f, state])
		assert_eq(seen.size(), int(e.get("frames", 1)), "%s: every drawn frame gets shown" % kind)


## The cave's dark dimmed the dart's glint until three people missed it on film.
func test_a_warning_shines_through_the_dark() -> void:
	var r := _rig()
	var look: Node2D = null
	for n in r[1]._container.get_children():
		if not n.is_queued_for_deletion():
			look = n
	assert_not_null(look, "CONTROL: a trap is drawn")
	if look == null:
		return
	var bright: Node2D = look.get_node("Tells")
	assert_eq((bright.material as CanvasItemMaterial).light_mode, CanvasItemMaterial.LIGHT_MODE_UNSHADED, "the warning is not dimmed with the floor")
	for strip in ["trap_spikes", "trap_dart_mouth", "trap_vent"]:
		var img: Image = (look._tells[strip] as Texture2D).get_image()
		var wide: int = img.get_width() / int(look._art[strip][1])
		assert_eq(img.get_region(Rect2i(0, 0, wide, img.get_height())).get_used_rect().size, Vector2i.ZERO, "%s: at rest nothing shines" % strip)
		var warned := 0
		for into in range(0, 500, 60):
			var f := DungeonTraps.art_frame(strip, "warn", into)
			var lit := img.get_region(Rect2i(f * wide, 0, wide, img.get_height())).get_used_rect().size
			warned += int(lit != Vector2i.ZERO)
			assert_lt(lit.x * lit.y, wide * img.get_height(), "%s: the tell alone shines, not the whole plate" % strip)
		assert_gt(warned, 2, "%s: the warning has something that shines" % strip)


## cowir-ai, on the film of Fire floor 4: the lever's sign was read right across the spikes.
func test_no_sign_is_read_across_a_trap() -> void:
	var judged := 0
	var hidden: Array = []
	for size in [1.0, SettingsMenu.TEXT_SIZE_PRESETS.max()]:
		GameState.text_size_scale = size
		var seen := {}
		for row in _specs():
			var key := "%s %d" % [row[0], row[1]]
			if seen.has(key):
				continue
			seen[key] = true
			var vp := SubViewport.new()
			vp.size = Vector2i(1280, 720)
			add_child_autofree(vp)
			var cave: DragonCave = load(DIR + str(row[0])).new()
			cave.current_floor = row[1]
			cave.set_meta("restoring_floor", true)
			vp.add_child(cave)
			for sign in cave.transitions.get_children():
				if not sign is Signpost or sign.is_queued_for_deletion():
					continue
				cave.player.teleport(sign.position)
				cave.camera.reset_smoothing()
				await get_tree().process_frame
				await get_tree().process_frame
				sign._keep_flat_label_on_screen()
				var l: Label = sign._label
				## The box is as wide as the longest line may be; a short sign's words fill only its middle.
				var wide := WorldToast.words_width(l.text, l.size.x, l.get_theme_font_size("font_size"))
				var words := Rect2(sign.position + l.position + Vector2((l.size.x - wide) * 0.5, 0), Vector2(wide, l.size.y))
				assert_gt(words.get_area(), 100.0, "CONTROL: %s: the sign has words" % key)
				for spec in cave.floor_traps[row[1]]:
					for c in _cells(spec):
						judged += 1
						if words.intersects(Rect2(Vector2(c) * 32.0, Vector2(32, 32))):
							hidden.append("%s, text %d%%: '%s' at %s covers the %s at %s" % [key, int(size * 100), sign.sign_text, Vector2i(sign.position / 32.0), spec["kind"], c])
			vp.queue_free()
	assert_gt(judged, 30, "CONTROL: signs were held against traps")
	assert_eq(hidden.size(), 0, "a player reading a sign still sees the trap:\n" + "\n".join(hidden))
