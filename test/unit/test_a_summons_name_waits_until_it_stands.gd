extends GutTest

## cowir-main 39748, .941 picture at 200%: while the rat wall popped in, a half-grown "CAVE RAT B" lay across "CAVE RAT A". Names now wait until each rat is full size, and then none lies on another.

const SCENE := preload("res://src/battle/BattleScene.tscn")
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
## Two plates may share this much of their height: at 200% the log strip lifts the lowest rat until its plate's edge meets the next, clear of the letters.
const EDGE := 0.2
var _guard
var _orig_scale := 1.0


func before_each() -> void:
	AutobattleSystem._test_disable_persistence = true
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_orig_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _orig_scale
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS resolves")
	return p


## The rats' name plates: [name, rect on screen, how visible, is the rat still growing].
func _rat_plates(scene: Node) -> Array:
	var out: Array = []
	for i in scene.enemy_sprite_nodes.size():
		var s = scene.enemy_sprite_nodes[i]
		var plate := s.get_node_or_null("NamePlate") as Control if is_instance_valid(s) else null
		if plate == null or not bool(scene.test_enemies[i].get_meta("cheese_wall", false)):
			continue
		var tw = s.get_meta("pop_in_tween") if s.has_meta("pop_in_tween") else null
		out.append([scene.test_enemies[i].combatant_name, plate.get_global_transform() * Rect2(Vector2.ZERO, plate.size),
			plate.self_modulate.a * plate.modulate.a, tw is Tween and tw.is_valid()])
	return out


func test_no_rats_name_lies_on_another() -> void:
	var bad: Array = []
	for size in _presets():
		GameState.text_size_scale = float(size)
		var scene = SCENE.instantiate()
		scene.encounter_enemies = ["cave_rat_king"]
		add_child_autofree(scene)
		await wait_frames(6)
		var king: Combatant = scene.test_enemies[0]
		king.current_mp = king.max_mp
		BattleManager._execute_ally_summon(king, JobSystem.get_ability("cheese_it"))
		var growing := 0
		var settled := false
		var frames := 0
		while not settled and frames < 600:
			await get_tree().process_frame
			frames += 1
			scene._hide_name_plates_under_menus()
			var plates: Array = _rat_plates(scene)
			settled = plates.size() == 4 and plates.all(func(p): return not p[3])
			for i in plates.size():
				if plates[i][3]:
					growing += 1
					if plates[i][2] > 0.01:
						bad.append("@%s %s shows its name while still growing" % [size, plates[i][0]])
				for j in range(i + 1, plates.size()):
					var over: Rect2 = (plates[i][1] as Rect2).intersection(plates[j][1])
					if plates[i][2] > 0.01 and plates[j][2] > 0.01 and over.size.x > 4.0 and over.size.y > (plates[i][1] as Rect2).size.y * EDGE:
						bad.append("@%s %s lies on %s by %s" % [size, plates[j][0], plates[i][0], over.size])
		assert_true(settled, "CONTROL @%s: four rats came and stood still" % size)
		assert_gt(growing, 0, "CONTROL @%s: they were seen growing" % size)
		var shown: Array = _rat_plates(scene).filter(func(p): return p[2] > 0.01)
		if scene.active_win98_menu == null or not is_instance_valid(scene.active_win98_menu):
			assert_gt(shown.size(), 0, "@%s: once they stand, names show again" % size)
		scene.queue_free()
		await get_tree().process_frame
	assert_eq(bad.size(), 0, "\n".join(PackedStringArray(bad.slice(0, 12))))
