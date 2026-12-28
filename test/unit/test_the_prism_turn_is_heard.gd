extends GutTest

## The Prismatic Construct's one weakness turns every round and the Mage's duel is won by noticing. It turned in silence.

const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const CONSTRUCT := "mage_prismatic_construct"

var _guard: RefCounted = null


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()


func after_each() -> void:
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _heard() -> Array:
	return SoundManager._sfx_cooldowns.keys().filter(func(k): return str(k).begins_with("beat_prism_"))


func _turn_to(round_no: int) -> Array:
	SoundManager._sfx_cooldowns.clear()
	SoundManager._beat_frame_keys.clear()
	BattleManager.current_round = round_no
	BattleManager._apply_weakness_cycles()
	return _heard()


func test_every_color_a_boss_can_turn_to_has_its_own_sound() -> void:
	var seen := 0
	for id in EncounterSystem.monster_database:
		for element in EncounterSystem.monster_database[id].get("weakness_cycle", []):
			seen += 1
			assert_true(SoundManager._sfx_manifest.has(str(BattleManager.PRISM_CUES.get(element, ""))), "%s turns to %s in silence" % [id, element])
	assert_gt(seen, 3, "CONTROL: the Construct and The Examiner both turn")
	var files := {}
	for cue in BattleManager.PRISM_CUES.values():
		files[SoundManager._sfx_manifest[cue]["file"]] = true
	assert_eq(files.size(), BattleManager.PRISM_CUES.size(), "two colors that sound alike teach nothing")


func test_each_turn_sounds_like_the_color_it_stops_on() -> void:
	var c := Combatant.new()
	c.initialize({"name": "Construct", "max_hp": 500, "max_mp": 50, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	c.set_meta("monster_type", CONSTRUCT)
	add_child_autofree(c)
	BattleManager.enemy_party.assign([c])
	var cycle: Array = EncounterSystem.monster_database[CONSTRUCT]["weakness_cycle"]
	for i in cycle.size():
		assert_eq(_turn_to(i + 1), ["beat_prism_" + str(cycle[i])], "round %d" % (i + 1))
		assert_true(c.is_weak_to(str(cycle[i])), "CONTROL: that is the color that hurts it")
	assert_eq(_turn_to(cycle.size()), [], "a core that did not turn makes no sound")
