extends GutTest

## The scene played an ability's status cue on every cast, landed or not: Fire Breath burns 40% of the time and sounded like
## a burn every time, and a debuff the whole party resisted played its tink and then the debuff sound over it, on one player.

const SCENE := "res://src/battle/BattleScene.tscn"
const BattleState := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const SPELL := "fire_breath"
const SHOUT := "bark"

var _guard: RefCounted = null
var _scene: Node = null


func before_each() -> void:
	_guard = BattleState.new()
	_guard.snapshot()
	_scene = load(SCENE).instantiate()
	add_child_autofree(_scene)
	await get_tree().process_frame
	SoundManager._sfx_cooldowns.clear()


func after_each() -> void:
	if _guard != null:
		_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _fighter(named: String) -> Combatant:
	var c := Combatant.new()
	c.combatant_name = named
	c.max_hp = 100000
	c.current_hp = 100000
	c.is_alive = true
	add_child_autofree(c)
	return c


## Resolves the shipped row at `chance`, then tells the scene, as BattleManager does in one frame. Returns the cues asked for.
func _cast(id: String, chance: float) -> Array:
	var row: Dictionary = JobSystem.get_ability(id).duplicate(true)
	row["effect_chance"] = chance
	var caster := _fighter("Caster")
	var target := _fighter("Target")
	BattleManager._execute_ability_resolve(caster, id, row, str(row["type"]), [target])
	_scene._on_action_executed(caster, {"type": "ability", "ability_id": id}, [target])
	return SoundManager._sfx_cooldowns.keys()


func test_the_rows_this_file_casts_still_roll_an_effect() -> void:
	for pair in [[SPELL, "magic", "burn"], [SHOUT, "support", "attack_down"]]:
		var row: Dictionary = JobSystem.get_ability(pair[0])
		assert_eq([str(row.get("type", "")), str(row.get("effect", ""))], [pair[1], pair[2]], "%s changed; pick another row" % pair[0])
		assert_between(float(row.get("effect_chance", 0.0)), 0.01, 0.99, "%s must be able to miss, or this file guards nothing" % pair[0])


func test_a_spell_that_burns_nobody_does_not_sound_like_a_burn() -> void:
	assert_does_not_have(_cast(SPELL, 0.0), "status_burn", "nobody burned, and the burn was heard")


func test_a_spell_that_burns_is_heard() -> void:
	assert_has(_cast(SPELL, 1.0), "status_burn", "CONTROL: a burn that takes hold must keep its cue")


func test_a_resisted_debuff_is_only_the_tink() -> void:
	var heard := _cast(SHOUT, 0.0)
	assert_has(heard, "resist_deflect", "CONTROL: the resist must be heard")
	assert_does_not_have(heard, "debuff", "the debuff sound played over the resist, on the same player")
	EffectSystem._play_effect_sound(EffectSystem.EffectType.DEBUFF, 1.0, "")
	assert_false(SoundManager._sfx_cooldowns.has("debuff"), "the effect's own sting said the debuff had landed")


func test_a_debuff_that_lands_is_heard() -> void:
	assert_has(_cast(SHOUT, 1.0), "debuff", "CONTROL: a debuff that lands must keep its cue")


func test_one_resist_in_a_group_does_not_silence_the_rest() -> void:
	_cast(SHOUT, 0.0)
	assert_true(BattleManager.effect_landed_on_nobody(SHOUT), "PREMISE: nobody was touched yet")
	assert_true(BattleManager._support_roll_lands(_fighter("Second"), "attack_down", 1.0), "PREMISE: the second target is touched")
	assert_false(BattleManager.effect_landed_on_nobody(SHOUT), "one target took it, so the cast must sound like it")


func test_an_action_nothing_resolved_keeps_its_cue() -> void:
	_cast(SPELL, 0.0)
	assert_false(BattleManager.effect_landed_on_nobody(SHOUT), "another ability's miss must not silence this one")
	await get_tree().process_frame
	assert_false(BattleManager.effect_landed_on_nobody(SPELL), "last frame's miss must not silence a later cast")


## Every blow and spell with an effect, forced to succeed (main 39725): one whose effect is applied by some other path would fall silent while it works.
func test_every_blow_and_spell_that_works_is_heard() -> void:
	var walked := 0
	var silenced: Array[String] = []
	for id in JobSystem.abilities:
		var shipped: Dictionary = JobSystem.get_ability(id)
		if not str(shipped.get("type", "")) in ["physical", "magic"] or str(shipped.get("effect", "")) == "":
			continue
		walked += 1
		var row: Dictionary = shipped.duplicate(true)
		## Death Sentence ships with no chance at all ("Currently no effect"), so forcing it would hide that it never lands.
		if id != "death_sentence":
			row["effect_chance"] = 1.0
		BattleManager._execute_ability_resolve(_fighter("Caster"), id, row, str(row["type"]), [_fighter("Target")])
		if BattleManager.effect_landed_on_nobody(id):
			silenced.append(id)
	assert_gt(walked, 60, "FLOOR: the walk must cover the shipped rows")
	assert_eq(silenced, ["death_sentence"] as Array[String], "these work and would lose their sound: count them where they are applied")


func test_a_second_effect_that_lands_keeps_the_cue() -> void:
	assert_has(_cast("subset_drain", 0.0), "debuff", "its magic-down still lands when its attack-down misses")
