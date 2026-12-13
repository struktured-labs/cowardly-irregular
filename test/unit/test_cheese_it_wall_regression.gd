extends GutTest

## Cheese It! (struktured 2026-11-29): the Rat King summons a wall of four cave rats.
## While any of those wall rats live, the king cannot be targeted or hit. The wall is
## recast only after every wall minion is down — never stacked, never topped up.

const BattleManagerScript = preload("res://src/battle/BattleManager.gd")

var _bm = null
var _spawned: Array = []
var _log: Array = []


func before_each() -> void:
	_bm = BattleManagerScript.new()
	add_child_autofree(_bm)
	_spawned = []
	_log = []
	_bm.monster_summoned.connect(func(mtype, _summoner): _spawned.append(str(mtype)))
	_bm.battle_log_message.connect(func(msg): _log.append(str(msg)))


func after_each() -> void:
	if _bm != null and is_instance_valid(_bm):
		_bm.player_party.clear()
		_bm.enemy_party.clear()


func _abilities() -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/abilities.json"))
	assert_not_null(parsed, "CONTROL: abilities.json parses")
	return (parsed as Dictionary).get("abilities", parsed)


func _monsters() -> Dictionary:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	assert_not_null(parsed, "CONTROL: monsters.json parses")
	return (parsed as Dictionary).get("monsters", parsed)


func _king() -> Combatant:
	var data: Dictionary = _monsters().get("cave_rat_king", {})
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Cave Rat King"
	c.max_mp = 999
	c.current_mp = 999
	c.max_hp = 1250
	c.current_hp = 1250
	c.attack = 149
	c.defense = 100
	c.job = {"id": "cave_rat_king", "abilities": (data.get("abilities", []) as Array).duplicate()}
	c.set_meta("monster_type", "cave_rat_king")
	return c


func _hero() -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Hero"
	c.max_hp = 9999
	c.current_hp = 9999
	c.attack = 40
	c.defense = 20
	return c


func _wall_rat(owner: Combatant, idx: int) -> Combatant:
	var c := Combatant.new()
	autofree(c)
	c.combatant_name = "Cave Rat %s" % ["A", "B", "C", "D"][idx]
	c.max_hp = 69
	c.current_hp = 69
	c.set_meta("monster_type", "cave_rat")
	c.set_meta("cheese_wall", true)
	c.set_meta("cheese_wall_for", owner)
	c.set_meta("cheese_wall_index", idx)
	return c


func _stand_the_wall(king: Combatant, count: int = 4) -> Array:
	var rats: Array = []
	for i in count:
		var rat := _wall_rat(king, i)
		_bm.enemy_party.append(rat)
		rats.append(rat)
	return rats


func _kill(c: Combatant) -> void:
	c.current_hp = 0
	c.is_alive = false


func test_the_authored_move_is_named_cheese_it() -> void:
	var ab: Dictionary = _abilities().get("cheese_it", {})
	assert_eq(str(ab.get("name", "")), "Cheese It!")
	assert_eq(str(ab.get("type", "")), "summon")
	assert_eq(str(ab.get("summon_id", "")), "cave_rat")
	assert_eq(int(ab.get("summon_count", 0)), 4)
	assert_true(bool(ab.get("covers_caster", false)), "covers_caster is the wall flag the runtime reads")
	assert_eq(int(ab.get("max_uses_per_battle", 0)), 2, "Cheese It! is capped at 2 uses a battle")
	assert_eq(int(ab.get("cooldown_rounds_after_clear", 0)), 1, "a full round must pass after a clear")
	var kit: Array = _monsters().get("cave_rat_king", {}).get("abilities", [])
	assert_true(kit.has("cheese_it"), "the Rat King must have the move in his kit")


func test_cheese_it_spawns_four_cave_rats_and_names_the_move() -> void:
	var king := _king()
	_bm.enemy_party.append(king)
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned, ["cave_rat", "cave_rat", "cave_rat", "cave_rat"],
		"Cheese It! must put four cave rats on the field")
	var joined := "".join(_log)
	assert_string_contains(joined, "uses [color=aqua]Cheese It![/color]",
		"the move name must reach the battle log the way other enemy skills do")
	assert_string_contains(joined, "A wall of four rats scrambles into place",
		"the authored flavour line must also reach the player")


func test_the_rat_king_is_not_a_legal_target_while_any_wall_rat_lives() -> void:
	var king := _king()
	var hero := _hero()
	_bm.player_party.append(hero)
	_bm.enemy_party.append(king)
	var rats: Array = _stand_the_wall(king, 4)
	assert_true(DamageRules.covered_by_cheese_wall(king, _bm.enemy_party))
	var legal: Array = DamageRules.legal_hostile_targets(_bm.enemy_party, _bm.enemy_party)
	assert_eq(legal.size(), 4, "only the four wall rats are legal")
	assert_false(legal.has(king), "the king must not be a legal target while the wall stands")
	assert_eq(_bm._retarget_enemy(hero, king), rats[0],
		"a hit queued on the king must retarget to a wall rat")
	# All-enemy hits land on the minions, never the covered king.
	var fireball := {"target_type": "all_enemies"}
	var landed: Array = DamageRules.landing_targets(fireball, [king], _bm.enemy_party)
	assert_false(landed.has(king), "an all-enemy hit must not include the covered king")
	assert_eq(landed.size(), 4, "it must still hit every wall rat")
	# One minion left is still a wall.
	for i in 3:
		_kill(rats[i])
	assert_true(DamageRules.covered_by_cheese_wall(king, _bm.enemy_party),
		"a single remaining wall rat still hides the king")
	assert_false(DamageRules.legal_hostile_targets(_bm.enemy_party, _bm.enemy_party).has(king))


func test_the_rat_king_becomes_legal_when_the_wall_is_down() -> void:
	var king := _king()
	var hero := _hero()
	_bm.player_party.append(hero)
	_bm.enemy_party.append(king)
	var rats: Array = _stand_the_wall(king, 4)
	for rat in rats:
		_kill(rat)
	assert_false(DamageRules.covered_by_cheese_wall(king, _bm.enemy_party))
	var legal: Array = DamageRules.legal_hostile_targets(_bm.enemy_party, _bm.enemy_party)
	assert_eq(legal, [king], "once every wall rat is down, the king is the only living legal target")
	assert_eq(_bm._retarget_enemy(hero, king), king)


func test_cheese_it_does_not_stack_or_refresh_a_standing_wall() -> void:
	var king := _king()
	_bm.enemy_party.append(king)
	_stand_the_wall(king, 4)
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned.size(), 0, "a standing wall must not grow past four or be topped up")
	assert_string_contains("".join(_log), "the wall already stands")
	# A partial wall is also not refreshed — clearing it is the only way it comes back.
	_spawned.clear()
	_log.clear()
	_kill(_bm.enemy_party[1])
	_kill(_bm.enemy_party[2])
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned.size(), 0, "two rats still standing means the wall is not gone")


func test_cheese_it_can_be_used_again_once_the_wall_is_gone() -> void:
	var king := _king()
	_bm.enemy_party.append(king)
	_bm.current_round = 1
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned.size(), 4, "first Cheese It! summons the wall")
	# BattleScene is what appends the combatants; this BM-only test stands them by hand.
	var rats: Array = _stand_the_wall(king, 4)
	for rat in rats:
		rat.set_meta("summoned", true)
		_kill(rat)
	_bm._note_cheese_it_wall_cleared(king)
	_spawned.clear()
	_log.clear()
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned.size(), 0, "the same round the wall falls is not a full round later")
	assert_string_contains("".join(_log), "need a round to regroup")
	_bm.current_round = int(king.get_meta("cheese_it_ready_round"))
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned, ["cave_rat", "cave_rat", "cave_rat", "cave_rat"],
		"after a full round has passed, a fresh wall of four may be summoned")


func test_an_ordinary_swarm_rat_does_not_hide_the_king() -> void:
	var king := _king()
	var hero := _hero()
	_bm.player_party.append(hero)
	_bm.enemy_party.append(king)
	var swarm := Combatant.new()
	autofree(swarm)
	swarm.combatant_name = "Cave Rat"
	swarm.max_hp = 69
	swarm.current_hp = 69
	swarm.set_meta("monster_type", "cave_rat")
	_bm.enemy_party.append(swarm)
	assert_false(DamageRules.covered_by_cheese_wall(king, _bm.enemy_party),
		"rat_swarm allies are not a Cheese It! wall")
	assert_true(DamageRules.legal_hostile_targets(_bm.enemy_party, _bm.enemy_party).has(king))


func test_the_ai_picks_cheese_it_when_the_wall_is_down_and_not_when_it_stands() -> void:
	var king := _king()
	var hero := _hero()
	_bm.player_party.append(hero)
	_bm.enemy_party.append(king)
	var open: Dictionary = _bm._make_ai_decision(king, [king], [hero], true)
	assert_eq(str(open.get("ability_id", "")), "cheese_it",
		"with no wall and room on the field, the Rat King must open with Cheese It!")
	_stand_the_wall(king, 4)
	var while_up: Dictionary = _bm._maybe_cheese_it_action(king)
	assert_true(while_up.is_empty(), "the AI must not recast while any wall rat lives")
	for i in 200:
		var action: Dictionary = _bm._make_ai_decision(king, [king], [hero], true)
		assert_ne(str(action.get("ability_id", "")), "cheese_it",
			"a tank utility roll must not waste a turn recasting a standing wall")


func test_royal_spite_is_unchanged_and_still_answers_a_hit() -> void:
	var monsters := _monsters()
	var king_row: Dictionary = monsters.get("cave_rat_king", {})
	assert_eq(king_row.get("counter_abilities", []), ["royal_spite"],
		"Royal Spite stays the Rat King's only counter")
	assert_eq(int(king_row.get("stats", {}).get("max_hp", 0)), 1650, "Rat King HP is the play-copy 1250 + 400 = 1650 (23ce94222)")
	assert_eq(int(king_row.get("stats", {}).get("attack", 0)), 149, "Rat King attack was not retuned")
	assert_eq(float(king_row.get("counter_decay", 0.0)), 0.5, "Royal Spite still decays at 0.5^n")
	var spite: Dictionary = _abilities().get("royal_spite", {})
	var counter: Dictionary = _abilities().get("counter", {})
	for key in ["type", "damage_multiplier", "target_type", "mp_cost", "trigger"]:
		assert_eq(spite.get(key), counter.get(key), "Royal Spite still matches Counter's %s" % key)
	var king := _king()
	var hero := _hero()
	_bm.enemy_party.append(king)
	_bm.player_party.append(hero)
	var started: Array = []
	_bm.monster_counter_started.connect(func(_m, _t, ability_id): started.append(str(ability_id)))
	for _i in range(200):
		_bm._trigger_monster_counter(king, hero)
		if started.size() >= 1:
			break
	assert_gte(started.size(), 1, "Royal Spite must still fire when the king is hit with no wall")
	assert_eq(started[0], "royal_spite")


func test_the_wall_stands_in_front_of_the_stepped_back_king_with_a_grass_gap() -> void:
	## The king steps back; the rats are placed from his ORIGINAL home so they occupy the grass he left.
	var scene_script: GDScript = load("res://src/battle/BattleScene.gd")
	var origin := Vector2(450, 365)
	var step: float = scene_script.cheese_king_back_step(origin)
	assert_gt(step, 0.0, "a mid-field king must have room to step back")
	assert_lte(step, scene_script.CHEESE_KING_BACK_WANTED)
	var backed: Vector2 = scene_script.cheese_king_backed_home(origin)
	assert_eq(backed.y, origin.y, "the step is only away from the party, not up or down")
	assert_eq(backed.x, origin.x - step)
	# His staff stays on the field, not under the left enemy panel.
	assert_gte(backed.x - scene_script.CHEESE_KING_FIGURE_LEFT, scene_script.CHEESE_FIELD_LEFT_MIN)
	var king_right: float = backed.x + scene_script.CHEESE_KING_FIGURE_RIGHT
	for i in 4:
		var slot: Vector2 = scene_script.cheese_wall_slot_from_origin(origin, i)
		assert_gt(slot.x, backed.x, "wall rat %d must stand in front of the stepped-back king" % i)
		var rat_left: float = slot.x - scene_script.CHEESE_RAT_FIGURE_LEFT
		var gap: float = rat_left - king_right
		assert_gt(gap, 40.0, "wall rat %d needs a visible grass gap (got %.1fpx)" % [i, gap])
	# A later Cheese It! uses the same origin: stepping back from the backed home would shrink the gap.
	# Restore puts him at origin, so a second wall can be measured from the same place.
	assert_eq(scene_script.cheese_king_backed_home(origin), backed)


func test_the_king_returns_home_when_the_wall_is_gone() -> void:
	var scene: Node = preload("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(scene)
	var king := _king()
	var sprite := AnimatedSprite2D.new()
	sprite.position = Vector2(450, 365)
	sprite.set_meta("home_position", sprite.position)
	autofree(sprite)
	scene.add_child(sprite)
	# _get_combatant_sprite looks up BattleManager.enemy_party, not test_enemies.
	var saved: Array = BattleManager.enemy_party.duplicate()
	BattleManager.enemy_party.clear()
	BattleManager.enemy_party.append(king)
	scene.test_enemies.clear()
	scene.test_enemies.append(king)
	scene.enemy_sprite_nodes.clear()
	scene.enemy_sprite_nodes.append(sprite)
	scene._enemy_base_positions.clear()
	scene._enemy_base_positions.append(sprite.position)
	scene._begin_cheese_king_step_back(king)
	assert_true(sprite.has_meta("cheese_wall_origin_home"), "the original home is kept so he can return")
	assert_eq(sprite.get_meta("cheese_wall_origin_home"), Vector2(450, 365))
	assert_lt(sprite.get_meta("home_position").x, 450.0, "home_position must move back with him so lunges and sway follow")
	assert_eq(scene._enemy_base_positions[0], sprite.get_meta("home_position"))
	# Wall still up: a living tagged rat must keep him back.
	var rat := _wall_rat(king, 0)
	scene.test_enemies.append(rat)
	scene._restore_cheese_king_if_wall_down(king)
	assert_true(sprite.has_meta("cheese_wall_origin_home"), "a living wall rat must not send him home yet")
	_kill(rat)
	scene._restore_cheese_king_if_wall_down(king)
	assert_false(sprite.has_meta("cheese_wall_origin_home"), "once the wall is gone, the origin stamp is cleared")
	assert_eq(sprite.get_meta("home_position"), Vector2(450, 365), "and home_position is his original spot again")
	assert_eq(scene._enemy_base_positions[0], Vector2(450, 365))
	BattleManager.enemy_party.clear()
	for e in saved:
		BattleManager.enemy_party.append(e)


func _clear_wall(king: Combatant, count: int = 4) -> void:
	var rats: Array = _stand_the_wall(king, count)
	for rat in rats:
		rat.set_meta("summoned", true)
		_kill(rat)
	_bm._note_cheese_it_wall_cleared(king)


func test_cheese_it_is_capped_at_two_uses_and_the_third_does_not_summon() -> void:
	var king := _king()
	var hero := _hero()
	_bm.player_party.append(hero)
	_bm.enemy_party.append(king)
	_bm.current_round = 1
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned.size(), 4, "first Cheese It! summons the wall")
	_clear_wall(king)
	_spawned.clear()
	_bm.current_round = int(king.get_meta("cheese_it_ready_round"))
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned.size(), 4, "second Cheese It! is the last allowed wall")
	_clear_wall(king)
	_spawned.clear()
	_log.clear()
	_bm.current_round = int(king.get_meta("cheese_it_ready_round"))
	_bm._execute_ability(king, "cheese_it", [king])
	assert_eq(_spawned.size(), 0, "a third Cheese It! must not summon")
	assert_string_contains("".join(_log), "Cheese It! is spent")
	assert_true(_bm._maybe_cheese_it_action(king).is_empty(), "the AI must not pick a spent Cheese It!")
	for _i in 40:
		var action: Dictionary = _bm._make_ai_decision(king, [king], [hero], true)
		assert_ne(str(action.get("ability_id", "")), "cheese_it",
			"once the cap is hit, the king uses the rest of his kit")


func test_swarm_and_royal_summon_still_work_when_cheese_it_is_spent() -> void:
	var king := _king()
	_bm.enemy_party.append(king)
	king.set_meta("cheese_it_uses", 2)
	_bm._execute_ability(king, "rat_swarm", [king])
	assert_eq(_spawned, ["cave_rat", "cave_rat"], "Rat Swarm is only MP-capped, not Cheese It!-capped")
	_spawned.clear()
	_bm._execute_ability(king, "royal_summon", [king])
	assert_eq(_spawned, ["rat_guard"], "Royal Summon still works after Cheese It! is spent")


func test_a_refused_cheese_it_does_not_step_the_king_back_again() -> void:
	var scene: Node = preload("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(scene)
	var king := _king()
	var sprite := AnimatedSprite2D.new()
	sprite.position = Vector2(450, 365)
	sprite.set_meta("home_position", sprite.position)
	autofree(sprite)
	scene.add_child(sprite)
	var saved: Array = BattleManager.enemy_party.duplicate()
	BattleManager.enemy_party.clear()
	BattleManager.enemy_party.append(king)
	scene.test_enemies.clear()
	scene.test_enemies.append(king)
	scene.enemy_sprite_nodes.clear()
	scene.enemy_sprite_nodes.append(sprite)
	scene._enemy_base_positions.clear()
	scene._enemy_base_positions.append(sprite.position)
	scene._begin_cheese_king_step_back(king)
	var backed: Vector2 = sprite.get_meta("home_position")
	var rat := _wall_rat(king, 0)
	scene.test_enemies.append(rat)
	BattleManager.enemy_party.append(rat)
	# A refused recast (wall still up) must not walk him further or reset origin.
	assert_false(BattleManager._cheese_it_allowed(king), "a standing wall must refuse Cheese It!")
	# Simulate the scene hook: only begin when allowed.
	if BattleManager and BattleManager._cheese_it_allowed(king):
		scene._begin_cheese_king_step_back(king)
	assert_eq(sprite.get_meta("home_position"), backed)
	assert_true(sprite.has_meta("cheese_wall_origin_home"))
	_kill(rat)
	scene._restore_cheese_king_if_wall_down(king)
	assert_eq(sprite.get_meta("home_position"), Vector2(450, 365), "return-home still works after a refused recast")
	BattleManager.enemy_party.clear()
	for e in saved:
		BattleManager.enemy_party.append(e)


func test_dead_wall_rats_leave_the_panel_and_names_stay_unique_across_recasts() -> void:
	var king := _king()
	king.is_alive = true
	var first: Array = []
	for letter in ["A", "B", "C", "D"]:
		var rat := _wall_rat(king, 0)
		rat.combatant_name = "Cave Rat %s" % letter
		rat.set_meta("summoned", true)
		first.append(rat)
	var SceneScript: GDScript = load("res://src/battle/BattleScene.gd")
	var living_taken: Array = SceneScript.summon_names_taken([king] + first)
	assert_eq(SceneScript.pick_summon_name("Cave Rat", living_taken), "Cave Rat E")
	for rat in first:
		_kill(rat)
	var after_clear: Array = SceneScript.summon_names_taken([king] + first)
	assert_eq(after_clear, ["Cave Rat King"], "dead wall rats must not hold letters or panel slots")
	var second: Array = []
	var roster: Array = [king]
	for _i in 4:
		var name: String = SceneScript.pick_summon_name("Cave Rat", SceneScript.summon_names_taken(roster + second))
		var rat := _wall_rat(king, _i)
		rat.combatant_name = name
		rat.set_meta("summoned", true)
		second.append(rat)
	var names: Array = []
	for rat in second:
		names.append(rat.combatant_name)
	assert_eq(names, ["Cave Rat A", "Cave Rat B", "Cave Rat C", "Cave Rat D"],
		"a second wall reuses A-D; it must not mint four Cave Rat F")
	for rat in first:
		assert_false(BattleUIManager.lists_enemy_in_status_panel(rat))
	for rat in second:
		assert_true(BattleUIManager.lists_enemy_in_status_panel(rat))


func test_dead_rats_do_not_keep_covering_the_king_and_missing_meta_is_safe() -> void:
	var king := _king()
	var rat := _wall_rat(king, 0)
	_bm.enemy_party.append(king)
	_bm.enemy_party.append(rat)
	assert_true(DamageRules.covered_by_cheese_wall(king, _bm.enemy_party))
	_kill(rat)
	assert_false(DamageRules.covered_by_cheese_wall(king, _bm.enemy_party),
		"a dead wall rat must not keep covering the king")
	var swarm := Combatant.new()
	autofree(swarm)
	swarm.combatant_name = "Cave Rat"
	swarm.is_alive = true
	swarm.set_meta("summoned", true)
	# No cheese_wall_for: get_meta(..., null) used to error here.
	_bm.enemy_party.append(swarm)
	assert_eq(DamageRules.cheese_wall_owner(swarm), null)
	assert_false(DamageRules.is_cheese_wall_minion(swarm))
	assert_false(DamageRules.covered_by_cheese_wall(king, _bm.enemy_party))


func test_royal_spite_chance_is_still_forty_percent_times_half_to_the_n() -> void:
	var king := _king()
	_bm.current_round = 3
	assert_almost_eq(HeadlessBattleResolver.counter_chance(0.5, king, 3), 0.4, 0.0001)
	HeadlessBattleResolver.note_counter(king, 3)
	assert_almost_eq(HeadlessBattleResolver.counter_chance(0.5, king, 3), 0.4 * 0.5, 0.0001)
	HeadlessBattleResolver.note_counter(king, 3)
	assert_almost_eq(HeadlessBattleResolver.counter_chance(0.5, king, 3), 0.4 * 0.5 * 0.5, 0.0001)


func _cheese_it_bark() -> String:
	return str((_abilities().get("cheese_it", {}) as Dictionary).get("bark", ""))


func _cheese_scene() -> Node:
	var scene: Node = preload("res://test/unit/helpers/battle_scene_fixture.gd").build()
	add_child_autofree(scene)
	return scene


func _with_king_on_the_field(scene: Node, king: Combatant) -> Array:
	var saved: Array = BattleManager.enemy_party.duplicate()
	BattleManager.enemy_party.clear()
	BattleManager.enemy_party.append(king)
	scene.test_enemies.clear()
	scene.test_enemies.append(king)
	return saved


func _restore_field(saved: Array) -> void:
	BattleManager.enemy_party.clear()
	for e in saved:
		BattleManager.enemy_party.append(e)


## Cheese It! speaks through the existing voiced-line engine (speaker + exact text), only when the
## cast is actually allowed. A refused recast is silent, and another kit move does not steal the line.
func test_cheese_it_execution_voices_cheese_it() -> void:
	var bark := _cheese_it_bark()
	assert_eq(bark, "Cheese it!", "the authored spoken line must be exactly Cheese it!")
	var key := SoundManager.voiced_line_clip("Cave Rat King", bark)
	assert_ne(key, "", "Cheese it! must have a prerendered Cave Rat King recording")
	assert_true(FileAccess.file_exists(str(SoundManager._sfx_manifest[key]["file"])),
		"the Cheese it! recording must be on disk")
	var saved_wedged: bool = SoundManager._audio_mixer_wedged
	SoundManager._audio_mixer_wedged = false
	SoundManager.stop_voiced_line()
	var scene := _cheese_scene()
	scene.turbo_mode = true  # suppress a random windup bark so this arm only hears Cheese it!
	var king := _king()
	var saved := _with_king_on_the_field(scene, king)
	assert_true(BattleManager._cheese_it_allowed(king), "PREMISE: a fresh king may Cheese It!")
	scene._on_action_executing(king, {"type": "ability", "ability_id": "cheese_it", "targets": [king]})
	assert_true(SoundManager.is_voiced_line_playing(), "an allowed Cheese It! must speak")
	var playing = SoundManager._line_player.stream if SoundManager._line_player else null
	var expected = load(str(SoundManager._sfx_manifest[key]["file"]))
	assert_not_null(playing, "the line player must hold the Cheese it! clip")
	assert_not_null(expected, "CONTROL: the Cheese it! clip must load")
	assert_eq(playing.resource_path, expected.resource_path, "the playing clip must be Cheese it!, not another Rat King line")
	SoundManager.stop_voiced_line(scene)
	_restore_field(saved)
	SoundManager._audio_mixer_wedged = saved_wedged


func test_a_refused_cheese_it_does_not_voice_cheese_it() -> void:
	var bark := _cheese_it_bark()
	assert_eq(bark, "Cheese it!", "PREMISE: the authored line is Cheese it!")
	var saved_wedged: bool = SoundManager._audio_mixer_wedged
	SoundManager._audio_mixer_wedged = false
	SoundManager.stop_voiced_line()
	var scene := _cheese_scene()
	scene.turbo_mode = true
	var king := _king()
	var saved := _with_king_on_the_field(scene, king)
	var rat := _wall_rat(king, 0)
	BattleManager.enemy_party.append(rat)
	assert_false(BattleManager._cheese_it_allowed(king), "PREMISE: a standing wall refuses Cheese It!")
	scene._on_action_executing(king, {"type": "ability", "ability_id": "cheese_it", "targets": [king]})
	assert_false(SoundManager.is_voiced_line_playing(), "a refused Cheese It! must not speak")
	SoundManager.stop_voiced_line(scene)
	_restore_field(saved)
	SoundManager._audio_mixer_wedged = saved_wedged


func test_another_ability_does_not_voice_cheese_it() -> void:
	var bark := _cheese_it_bark()
	var key := SoundManager.voiced_line_clip("Cave Rat King", bark)
	assert_ne(key, "", "PREMISE: Cheese it! is recorded")
	var cheese_path := str(SoundManager._sfx_manifest[key]["file"])
	var saved_wedged: bool = SoundManager._audio_mixer_wedged
	SoundManager._audio_mixer_wedged = false
	SoundManager.stop_voiced_line()
	var scene := _cheese_scene()
	scene.turbo_mode = true
	var king := _king()
	var saved := _with_king_on_the_field(scene, king)
	scene._on_action_executing(king, {"type": "ability", "ability_id": "rat_swarm", "targets": [king]})
	if SoundManager.is_voiced_line_playing() and SoundManager._line_player and SoundManager._line_player.stream:
		assert_ne(str(SoundManager._line_player.stream.resource_path), "res://" + cheese_path,
			"Rat Swarm must not play the Cheese it! clip")
	else:
		assert_false(SoundManager.is_voiced_line_playing(), "Rat Swarm is silent here, which is fine")
	SoundManager.stop_voiced_line(scene)
	_restore_field(saved)
	SoundManager._audio_mixer_wedged = saved_wedged
