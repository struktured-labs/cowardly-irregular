extends GutTest
## Tests that left freed fighters in BattleManager made the rules preview log 135 script errors in one run (cowir-controller, .931).
## A player cannot get there: every battle ends through end_battle, which empties both sides. Both halves are pinned here.

const EDITOR := "res://src/ui/autobattle/AutobattleGridEditor.gd"
const BattleStateGuard := preload("res://test/unit/helpers/battle_state.gd")
const SoundState := preload("res://test/unit/helpers/sound_state.gd")
const RULES := [
	{"enabled": true, "conditions": [{"type": "hp_percent", "op": "<", "value": 30}], "actions": [{"type": "defer"}]},
	{"enabled": true, "conditions": [{"type": "always"}], "actions": [{"type": "attack", "target": "lowest_hp_enemy"}]},
]

var _guard = null
var _persist: bool


func before_each() -> void:
	_guard = BattleStateGuard.new()
	_guard.snapshot()
	_persist = AutobattleSystem._test_disable_persistence
	AutobattleSystem._test_disable_persistence = true


func after_each() -> void:
	AutobattleSystem._test_disable_persistence = _persist
	_guard.restore()


func after_all() -> void:
	SoundState.restore()


func _fighter(who: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": who, "max_hp": 100, "max_mp": 40, "attack": 10, "defense": 10, "magic": 10, "speed": 10})
	add_child(c)
	return c


func test_a_freed_fighter_is_on_neither_side() -> void:
	var hero := _fighter("Fighter")
	var slime := _fighter("Slime")
	var lost_friend := _fighter("Cleric")
	var lost_foe := _fighter("Bat")
	BattleManager.player_party.assign([lost_friend, hero])
	BattleManager.enemy_party.assign([lost_foe, slime])
	lost_friend.free()
	lost_foe.free()
	assert_eq(AutobattleSystem._get_enemies_for(hero), [slime], "only the enemy still standing")
	assert_eq(AutobattleSystem._get_allies_for(hero), [hero], "only the ally still standing")
	BattleManager.player_party.clear()
	BattleManager.enemy_party.clear()
	hero.free()
	slime.free()


## The lambda's abort is swallowed by filter(), so the result above is right even without the check; only the log fills up. Hence the source.
func test_every_living_filter_checks_the_fighter_still_exists() -> void:
	var found := 0
	var bare: Array = []
	for line in FileAccess.get_file_as_string("res://src/autobattle/AutobattleSystem.gd").split("\n"):
		if line.contains(".filter(func(") and line.contains(".is_alive") and line.contains("_party.filter"):
			found += 1
			if not line.contains("is_instance_valid("):
				bare.append(line.strip_edges())
	assert_gt(found, 1, "CONTROL: the enemy and ally filters were found")
	assert_eq(bare, [], "a freed fighter would log a script error for each rule read")


func test_after_a_fight_the_preview_reads_an_empty_field() -> void:
	var hero := _fighter("Fighter")
	var slime := _fighter("Slime")
	BattleManager.player_party.assign([hero])
	BattleManager.enemy_party.assign([slime])
	BattleManager.all_combatants.assign([hero, slime])
	BattleManager.end_battle(false)
	assert_true(BattleManager.enemy_party.is_empty(), "the finished battle keeps no enemies")
	assert_true(BattleManager.player_party.is_empty(), "nor the party")
	slime.free()
	var editor: Node = load(EDITOR).new()
	editor.character_id = "preview_probe"
	editor.character_name = "Fighter"
	add_child_autofree(editor)
	editor.combatant = hero
	var out: Array = editor._simulate_report(RULES)
	assert_gt(out.size(), 1, "CONTROL: the preview sampled some states")
	assert_true(out.any(func(l): return str(l).contains("rule 1 fires")), "low HP picks rule 1")
	assert_true(out.any(func(l): return str(l).contains("rule 2 fires: attack")), "and full HP picks rule 2")
	hero.free()
