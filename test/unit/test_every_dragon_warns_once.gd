extends GutTest

## All four dragons gather for a turn before their worst blow and Defer halves it; only Pyrroth's introduction said so (2026-12-27).

const DRAGONS := {"pyrroth": "fire_dragon", "glacius": "ice_dragon", "voltharion": "lightning_dragon", "umbraxis": "shadow_dragon"}
const HOW := ["brace", "duck", "guard yourselves"]


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## What each does a turn ahead, from the data the fight reads: a clock, a boss_ultimate, or a stored next hit.
func _turns_of_warning(monster: Dictionary, abilities: Dictionary) -> int:
	if monster.has("cadence"):
		return int(monster["cadence"].get("charge_turns", 0))
	for id in monster["abilities"]:
		if abilities[id].has("boss_ultimate") or float(abilities[id].get("next_attack_multiplier", 1.0)) > 1.0:
			return 1
	return 0


func test_each_really_gives_a_turn_of_warning() -> void:
	var monsters := _read("res://data/monsters.json")
	var abilities := _read("res://data/abilities.json")
	for who in DRAGONS:
		assert_eq(_turns_of_warning(monsters[DRAGONS[who]], abilities), 1, "%s gathers for one turn, as the introduction says" % who)


func test_defer_is_what_softens_it() -> void:
	var hero := Combatant.new()
	add_child_autofree(hero)
	hero.execute_defer()
	assert_true(hero.is_defending, "Defer is the brace the dragons speak of")


func test_each_shows_its_sign_then_says_what_to_do() -> void:
	for who in DRAGONS:
		var warned := 0
		var told := false
		for step in _read("res://data/cutscenes/world1_%s_intro.json" % who)["steps"]:
			if step["type"] == "narration":
				told = str(step["lines"][0] if step.has("lines") else step["text"]).ends_with("...")
			elif step["type"] == "dialogue":
				for line in step["lines"]:
					for word in HOW:
						if str(line["text"]).to_lower().contains(word):
							warned += 1
							assert_true(told, "%s: the sign is shown before it is explained" % who)
		assert_eq(warned, 1, "%s warns, once" % who)
