extends GutTest

## #1252: a New Game could meet three wolves beside its first chest and lose. The chest now stands in Harmonia's
## safe box, and until the party has a few wins a touched roamer fights alone and nobody joins it.

const OverworldSceneScript := preload("res://src/exploration/OverworldScene.gd")
const RoamingMonsterScript := preload("res://src/exploration/RoamingMonster.gd")

const T := 32

var _saved_wins: int = 0


class Wins extends RefCounted:
	var battles_won: int = 0

	func is_story_flag_set(_f: String) -> bool:
		return false


func before_each() -> void:
	_saved_wins = GameState.battles_won


func after_each() -> void:
	GameState.battles_won = _saved_wins


func _wins(n: int) -> Wins:
	var w := Wins.new()
	w.battles_won = n
	return w


func _roamer(id: String, pos: Vector2) -> Node2D:
	var m = RoamingMonsterScript.new()
	m.monster_id = id
	m.monster_types = [id]
	add_child_autofree(m)
	m.global_position = pos
	m._mood = RoamingMonsterScript.Mood.ANGRY
	return m


func test_the_first_chest_stands_where_no_monster_spawns() -> void:
	var spawner := MonsterSpawner.new()
	autofree(spawner)
	var chests: Dictionary = _chest_tiles()
	assert_true(chests.has("w1_village_gold"), "CONTROL: the first chest is in the list")
	var chest: Vector2 = chests["w1_village_gold"]
	assert_true(spawner._in_safe_zone(chest), "a roamer may spawn on the first chest at %s" % str(chest / T))
	assert_false(spawner._in_safe_zone(chest + Vector2(0, 4 * T)), "CONTROL: the box still ends just past it")


## id -> world position, read from the authored rows and scaled the way the scene scales them.
func _chest_tiles() -> Dictionary:
	var src := FileAccess.get_file_as_string("res://src/exploration/OverworldScene.gd")
	var re := RegEx.create_from_string("\"id\": \"(w1_\\w+)\", \"pos\": Vector2\\((\\d+), (\\d+)\\)")
	var out := {}
	for m in re.search_all(src):
		out[m.get_string(1)] = Vector2(int(m.get_string(2)), int(m.get_string(3))) * float(OverworldSceneScript.MAP_SCALE * T) + Vector2(T, T) / 2.0
	return out


func test_a_new_party_meets_one_wolf() -> void:
	var map = OverworldSceneScript.new()
	autofree(map)
	map._current_zone = "forest"
	for wins in MonsterSpawner.FIRST_FIGHTS_ALONE:
		assert_eq(map._touch_group(["wolf", "wolf", "wolf"], _wins(wins)), ["wolf"], "%d wins in, the pack came whole" % wins)
	assert_eq(map._touch_group(["wolf", "wolf", "wolf"], _wins(MonsterSpawner.FIRST_FIGHTS_ALONE)).size(), 3,
		"CONTROL: a party with a few wins meets the pack")


func test_nobody_joins_a_new_partys_fight() -> void:
	var sp := MonsterSpawner.new()
	add_child_autofree(sp)
	sp.set_physics_process(false)
	var toucher := _roamer("wolf", Vector2.ZERO)
	sp._monsters = [toucher, _roamer("spider", Vector2(50, 0))]
	GameState.battles_won = 0
	sp._on_monster_touched("wolf", ["wolf"], false, toucher)
	assert_eq(sp.take_chain_joiners(), [], "a second roamer joined a new party's first fight")
	GameState.battles_won = MonsterSpawner.FIRST_FIGHTS_ALONE
	sp._on_monster_touched("wolf", ["wolf"], false, toucher)
	assert_eq(sp.take_chain_joiners().size(), 1, "CONTROL: a party with a few wins is joined")
	sp._monsters = []
