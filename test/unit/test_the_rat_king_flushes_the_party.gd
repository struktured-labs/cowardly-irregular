extends GutTest

## struktured 2026-11-30 (t337u): "one real magic attack which is rare and only when he is below 50% hp. it should hit
## every party member though, AOE type of thing, something gross but powerful and animated better than it should be
## for first boss". Royal Flush: a boss_ultimate on cave_rat_king. Charge turn (telegraphed, breakable), then release.
## Tuned for the party he beat the Rat King with (about level 8): big, but a full-HP level-8 party survives one.

const RAT_KING := "cave_rat_king"
const FLUSH := "royal_flush"

var _bm: Node = null


func before_each() -> void:
	seed(20261130)
	_bm = get_node("/root/BattleManager")


func _king(hp_ratio: float) -> Combatant:
	var row: Dictionary = EncounterSystem.monster_database.get(RAT_KING, {})
	var st: Dictionary = row.get("stats", {})
	var c := Combatant.new()
	c.initialize({"name": "Cave Rat King", "max_hp": int(st.get("max_hp", 1250)), "max_mp": int(st.get("max_mp", 80)),
		"attack": int(st.get("attack", 149)), "defense": int(st.get("defense", 100)), "magic": int(st.get("magic", 79)),
		"magic_defense": int(st.get("magic_defense", 50)), "speed": int(st.get("speed", 20))})
	add_child_autofree(c)
	c.job = {"abilities": row.get("abilities", [])}
	c.set_meta("monster_type", RAT_KING)
	c.current_hp = int(c.max_hp * hp_ratio)
	c.current_mp = 0
	return c


func _hero(name_str: String, hp: int, mdef: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": name_str, "max_hp": hp, "max_mp": 0, "attack": 30, "defense": 25, "magic": 10,
		"magic_defense": mdef, "speed": 10})
	add_child_autofree(c)
	c.current_hp = hp
	return c


func _party() -> Array:
	## The live level-8 party (tools/balance_harness.gd BAL_LEVEL=8, starting kit): hp / mdef.
	return [_hero("Fighter", 406, 15), _hero("Cleric", 244, 11), _hero("Rogue", 230, 11), _hero("Mage", 219, 9), _hero("Bard", 192, 9)]


func test_the_row_is_one_rare_party_wide_magic_attack() -> void:
	var a: Dictionary = JobSystem.get_ability(FLUSH)
	assert_eq(str(a.get("type", "")), "magic", "Royal Flush is a real magic attack (MAG vs MDEF)")
	assert_eq(str(a.get("target_type", "")), "all_enemies", "it hits every party member")
	var u: Dictionary = a.get("boss_ultimate", {})
	assert_almost_eq(float(u.get("hp_below", 0)), 0.5, 0.0001, "only below 50% HP")
	assert_lt(float(u.get("chance", 1.0)), 0.5, "rare: well under a coin flip per eligible turn")
	assert_eq(int(u.get("max_uses_per_battle", 0)), 2, "at most twice a fight")
	assert_gt(int(u.get("cooldown_turns", 0)), 0, "never back to back")
	var row: Dictionary = EncounterSystem.monster_database.get(RAT_KING, {})
	assert_true(FLUSH in row.get("abilities", []), "the Rat King carries it")
	assert_true("royal_spite" in row.get("counter_abilities", []), "Royal Spite is untouched")
	assert_almost_eq(float(row.get("counter_decay", 0)), 0.5, 0.0001, "Royal Spite keeps 40% x 0.5^n")
	assert_lte(int(a.get("mp_cost", 999)), int(row.get("stats", {}).get("max_mp", 0)), "his MP pool can pay for it")


func test_never_above_half_hp() -> void:
	var king := _king(0.6)
	var foes := _party()
	for i in 200:
		var pick: Dictionary = _bm._ultimate_action(king, foes, true)
		assert_true(pick.is_empty(), "no charge, no release above 50% HP")
		if not pick.is_empty():
			return
	assert_false(_bm._ultimate_is_charging(king))


func test_the_ladder_never_casts_it_unannounced() -> void:
	var king := _king(0.3)
	king.current_mp = king.max_mp
	var foes := _party()
	var unannounced := 0
	var charges := 0
	for i in 300:
		king.set_meta("_ult", {"phase": "build", "uses": 2, "turns": 0, "ready_turn": 0})  # spent: only the ladder plays
		var pick: Dictionary = _bm.enemy_choice(king, [king], foes)
		if str(pick.get("ability_id", "")) == FLUSH:
			if str(pick.get("type", "")) == "charge":
				charges += 1
			else:
				unannounced += 1
	assert_eq(unannounced, 0, "the ladder never rolls Royal Flush")
	assert_eq(charges, 0, "a spent Royal Flush never charges again")


func test_charge_then_release_on_the_whole_party() -> void:
	var king := _king(0.45)
	var foes := _party()
	var pick: Dictionary = {}
	var turns := 0
	while pick.is_empty() and turns < 200:
		pick = _bm._ultimate_action(king, foes, true)
		turns += 1
	assert_eq(str(pick.get("type", "")), "charge", "the first thing it does is charge, a turn the party can see")
	assert_true(_bm._ultimate_is_charging(king))
	var release: Dictionary = _bm._ultimate_action(king, foes, true)
	assert_eq(str(release.get("type", "")), "ability")
	assert_eq(str(release.get("ability_id", "")), FLUSH)
	assert_eq((release.get("targets", []) as Array).size(), foes.size(), "released on every party member")
	assert_gte(king.current_mp, JobSystem.get_ability_mp_cost(king, FLUSH), "the release never fizzles for MP")
	assert_false(_bm._ultimate_is_charging(king))


func test_cooldown_and_two_uses_a_fight() -> void:
	var king := _king(0.3)
	var foes := _party()
	var releases := 0
	var last_release_turn := -100
	var min_gap := 1000
	for t in 400:
		var pick: Dictionary = _bm._ultimate_action(king, foes, true)
		if str(pick.get("type", "")) == "ability":
			releases += 1
			if last_release_turn > -100:
				min_gap = mini(min_gap, t - last_release_turn)
			last_release_turn = t
	assert_eq(releases, 2, "at most twice a fight, however long it runs")
	var cd: int = int(JobSystem.get_ability(FLUSH)["boss_ultimate"]["cooldown_turns"])
	assert_gt(min_gap, cd + 1, "the second waits out the cooldown and its own charge turn")


func test_stun_or_silence_breaks_the_charge() -> void:
	for status in ["stun", "silence", "sleep"]:
		var king := _king(0.3)
		var foes := _party()
		king.set_meta("_ult", {"phase": "charging", "uses": 0, "turns": 3, "ready_turn": 0})
		_bm._on_ultimate_status(status, king)
		assert_false(_bm._ultimate_is_charging(king), "%s breaks the gathered muck" % status)
		assert_eq(int(king.get_meta("_ult")["uses"]), 0, "a broken Royal Flush does not spend a use")
		var next: Dictionary = _bm._ultimate_action(king, foes, true)
		assert_ne(str(next.get("type", "")), "ability", "no release after a break")


func test_poison_does_not_break_it() -> void:
	var king := _king(0.3)
	king.set_meta("_ult", {"phase": "charging", "uses": 0, "turns": 3, "ready_turn": 0})
	_bm._on_ultimate_status("poison", king)
	assert_true(_bm._ultimate_is_charging(king))


## Big but survivable at level 8: the engine's own preview of the worst roll (variance 1.1) on each member.
func test_a_full_hp_level_8_party_survives_one_and_feels_it() -> void:
	var king := _king(0.3)
	var a: Dictionary = JobSystem.get_ability(FLUSH)
	var foes := _party()
	var raw: float = float(king.magic) * float(a["damage_multiplier"]) * DamageRules.spread_factor(foes.size(), true)
	for h in foes:
		var worst: int = h.damage_preview(int(raw * 1.1), true)
		var typical: int = h.damage_preview(int(raw), true)
		assert_lt(worst, h.max_hp, "%s at full HP survives the worst roll (%d of %d)" % [h.combatant_name, worst, h.max_hp])
		assert_gt(typical, int(h.max_hp * 0.2), "%s feels it (%d of %d)" % [h.combatant_name, typical, h.max_hp])
	var bard: Combatant = foes[4]
	assert_gt(bard.damage_preview(int(raw), true), int(bard.max_hp * 0.4), "a backliner loses ~half: heal up when he gathers")


func test_it_has_its_own_signature_and_art() -> void:
	var row: Dictionary = EncounterSystem.monster_database.get(RAT_KING, {})
	var sig: Dictionary = row.get("fx_signatures", {}).get(FLUSH, {})
	assert_eq(str(sig.get("sequence", "")), "sig_cave_rat_king_flush")
	assert_eq(str(sig.get("card", {}).get("title", "")), "Royal Flush")
	var seq: Dictionary = FractalFX.load_sequence("sig_cave_rat_king_flush")
	assert_false(seq.is_empty(), "the sequence exists")
	var kinds: Array = []
	for p in seq.get("phases", []):
		kinds.append(str(p.get("kind", "")))
		if str(p.get("kind", "")) == "frames":
			assert_true(ResourceLoader.exists(str(p.get("texture", ""))), "frame art %s is imported" % str(p.get("texture", "")))
	for k in ["frames", "shake", "flash", "emit", "fall"]:
		assert_true(k in kinds, "multi-stage: has a %s beat" % k)
	assert_true(seq.has("windup") and seq.has("tint"), "a wind-up under the card and a sickly stage tint")
	assert_true(JobSystem.get_ability(FLUSH).get("vfx", {}).has("charge_glow"), "the charge turn glows")
