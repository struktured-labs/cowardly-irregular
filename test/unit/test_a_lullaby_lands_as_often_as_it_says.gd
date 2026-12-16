extends GutTest
## Lullaby says "a 60% chance to put a single enemy to sleep" and authors effect_chance 0.6, but the
## support executor rolled only `success_rate` (default 1.0), so it slept the target every time. Same
## for bark (0.4), peace_sign (0.4) and puppy_eyes (0.5). Both engines now fall back to effect_chance.

const ResolverScript = preload("res://src/autogrind/HeadlessBattleResolver.gd")
const TRIES := 400
## Six standard deviations either side of p over TRIES casts, so a correct engine reds ~never.
const SIX_SD := 6.0

var _res
var _abilities: Dictionary


func before_each() -> void:
	_res = ResolverScript.new()
	_abilities = JSON.parse_string(FileAccess.get_file_as_string("res://data/abilities.json"))


func _unit(n: String) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": n, "max_hp": 99999, "max_mp": 9999,
		"attack": 40, "defense": 40, "magic": 40, "speed": 40})
	add_child_autofree(c)
	c.current_hp = c.max_hp
	c.current_mp = c.max_mp
	return c


func _band(p: float) -> Vector2:
	var sd: float = sqrt(p * (1.0 - p) / float(TRIES))
	return Vector2(p - SIX_SD * sd, p + SIX_SD * sd)


## Live: how often one cast of `ability` leaves `status` on a fresh target.
func _live_rate(ability: Dictionary, status: String) -> float:
	var caster := _unit("Singer")
	var landed := 0
	for i in TRIES:
		var target := _unit("Slime")
		BattleManager._execute_support_ability(caster, ability, [target])
		if target.has_status(status):
			landed += 1
	return float(landed) / float(TRIES)


## The grind: how often one cast of `ability_id` leaves `status` on a fresh target.
func _grind_rate(ability_id: String, status: String) -> float:
	var caster := _unit("Singer")
	var landed := 0
	for i in TRIES:
		var target := _unit("Slime")
		_res._player_party = [caster]
		_res._enemy_party = [target]
		caster.current_mp = caster.max_mp
		_res._resolve_ability(caster, ability_id, [target])
		if target.has_status(status):
			landed += 1
	return float(landed) / float(TRIES)


func test_lullaby_still_promises_sixty_percent() -> void:
	var l: Dictionary = _abilities.get("lullaby", {})
	assert_almost_eq(float(l.get("effect_chance", -1.0)), 0.6, 0.0001, "CONTROL: Lullaby authors effect_chance 0.6")
	assert_false(l.has("success_rate"), "CONTROL: and no success_rate, or the fallback is not what decides it")
	assert_true(str(l.get("description", "")).contains("60%"), "CONTROL: its text promises 60%")


func test_live_sleeps_about_sixty_percent_of_the_time() -> void:
	var rate: float = _live_rate(JobSystem.get_ability("lullaby"), "sleep")
	var band := _band(0.6)
	gut.p("    live lullaby: %.3f over %d casts (band %.3f-%.3f)" % [rate, TRIES, band.x, band.y])
	assert_between(rate, band.x, band.y, "live Lullaby must land at its authored 60%, not every time")


func test_the_grind_sleeps_about_sixty_percent_of_the_time() -> void:
	var rate: float = _grind_rate("lullaby", "sleep")
	var band := _band(0.6)
	gut.p("    grind lullaby: %.3f over %d casts (band %.3f-%.3f)" % [rate, TRIES, band.x, band.y])
	assert_between(rate, band.x, band.y, "the grind's Lullaby must land at the same 60% live does")


func test_a_song_with_no_chance_still_always_lands() -> void:
	## CONTROL: the fallback's own default. An ability that authors neither key keeps landing every time.
	var plain := {"id": "plain_song", "type": "song", "effect": "sleep", "duration": 2}
	assert_eq(_live_rate(plain, "sleep"), 1.0, "a song with no chance authored is certain")


func test_bark_weakens_about_forty_percent_of_the_time_in_the_grind() -> void:
	## The stat-debuff arm, a different roll from the ailment arm above.
	var caster := _unit("Hound")
	var landed := 0
	for i in TRIES:
		var target := _unit("Hero")
		_res._player_party = [target]
		_res._enemy_party = [caster]
		caster.current_mp = caster.max_mp
		_res._resolve_ability(caster, "bark", [target])
		for entry in target.active_debuffs:
			if str(entry["effect"]) == "bark":
				landed += 1
				break
	var rate: float = float(landed) / float(TRIES)
	var band := _band(0.4)
	gut.p("    grind bark: %.3f over %d casts (band %.3f-%.3f)" % [rate, TRIES, band.x, band.y])
	assert_between(rate, band.x, band.y, "bark must land at its authored 40% in the grind")
