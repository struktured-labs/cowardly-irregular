extends GutTest

## #525 Auto-Heal (struktured 2026-12-05, voice): one tap has the party's healers top everyone off,
## spending the least MP — only what each member is missing, cheapest spell that covers it, a group
## heal only when it beats the single casts, lowest HP% first when MP is short, never below 0 MP,
## KO'd members skipped. plan() is pure, so most of this file is plain numbers.

## Shaped like today's Cure (6 MP) / Cura (12 MP); the amounts are illustrative, the costs are the point.
func _cure(n: int, amt: int = 80) -> Dictionary:
	return {"id": "cure", "cost": 6, "mode": "one", "amounts": _fill(n, amt)}

func _cura(n: int, amt: int = 180) -> Dictionary:
	return {"id": "cura", "cost": 12, "mode": "one", "amounts": _fill(n, amt)}

func _curaga(n: int, amt: int = 100) -> Dictionary:
	return {"id": "curaga", "cost": 20, "mode": "all", "amounts": _fill(n, amt)}

func _fill(n: int, v: int) -> Array:
	var a: Array = []
	for i in n:
		a.append(v)
	return a

func _m(hp: int, mx: int = 1000, alive: bool = true) -> Dictionary:
	return {"hp": hp, "max_hp": mx, "alive": alive}

func _spells_used(p: Dictionary) -> Array:
	var out: Array = []
	for c in p["casts"]:
		out.append(str(c["spell"]))
	return out


func test_a_full_party_spends_nothing() -> void:
	var p := AutoHeal.plan([_m(1000), _m(1000)], [{"member": 0, "mp": 50, "spells": [_cure(2)]}])
	assert_eq((p["casts"] as Array).size(), 0)
	assert_eq(int(p["mp_spent"]), 0)
	assert_true(p["full"])


func test_a_small_gap_takes_one_cheap_cast() -> void:
	var p := AutoHeal.plan([_m(1000), _m(950)], [{"member": 0, "mp": 50, "spells": [_cure(2), _cura(2)]}])
	assert_eq(_spells_used(p), ["cure"])
	assert_eq(int(p["mp_spent"]), 6)
	assert_eq(p["casts"][0]["targets"], [1])
	assert_eq(int(p["hp_after"][1]), 1000, "healed to full, never past max")


func test_the_bigger_spell_wins_when_it_is_cheaper_than_stacking_small_ones() -> void:
	## 170 missing: Cura (12) beats Cure x3 (18).
	var p := AutoHeal.plan([_m(830)], [{"member": 0, "mp": 50, "spells": [_cure(1), _cura(1)]}])
	assert_eq(_spells_used(p), ["cura"])
	assert_eq(int(p["mp_spent"]), 12)


func test_an_mp_tie_breaks_on_less_overheal() -> void:
	## 150 missing: Cura (12, 180 → 30 wasted) and Cure x2 (12, 160 → 10 wasted) cost the same.
	var p := AutoHeal.plan([_m(850)], [{"member": 0, "mp": 50, "spells": [_cure(1), _cura(1)]}])
	assert_eq(int(p["mp_spent"]), 12)
	assert_eq(_spells_used(p), ["cure", "cure"])


func test_mp_exactly_at_the_minimum_still_gets_the_exact_plan() -> void:
	## The exact search is skipped only when a lower bound already exceeds MP. At exactly 12 MP the tie
	## must still break to Cure x2; the greedy fallback would answer Cura.
	var p := AutoHeal.plan([_m(850)], [{"member": 0, "mp": 12, "spells": [_cure(1), _cura(1)]}])
	assert_true(p["full"])
	assert_eq(_spells_used(p), ["cure", "cure"])
	assert_eq(int(p["mp_after"][0]), 0)


func test_a_group_heal_is_cast_when_it_beats_the_single_casts() -> void:
	## Four members 90 down each: 4 x Cure-x2 = 48, or Cure x4 can't cover 90... one Curaga (20, +100 each) covers all.
	var p := AutoHeal.plan([_m(910), _m(910), _m(910), _m(910)], [{"member": 0, "mp": 99, "spells": [_cure(4), _curaga(4)]}])
	assert_eq(_spells_used(p), ["curaga"])
	assert_eq(int(p["mp_spent"]), 20)
	assert_eq(p["casts"][0]["targets"], [0, 1, 2, 3])
	assert_true(p["full"])


func test_a_group_heal_is_skipped_when_one_member_is_hurt() -> void:
	var p := AutoHeal.plan([_m(1000), _m(950), _m(1000)], [{"member": 0, "mp": 99, "spells": [_cure(3), _curaga(3)]}])
	assert_eq(_spells_used(p), ["cure"])
	assert_eq(int(p["mp_spent"]), 6)


func test_short_mp_heals_the_lowest_hp_percent_first_and_never_goes_negative() -> void:
	## 12 MP: the 10% member gets it all, the 50% one waits.
	var p := AutoHeal.plan([_m(500), _m(100)], [{"member": 0, "mp": 12, "spells": [_cure(2), _cura(2)]}])
	assert_false(p["full"])
	assert_true(int(p["mp_spent"]) <= 12, "never more than the 12 MP on hand")
	assert_eq(int(p["mp_after"][0]), 0)
	for c in p["casts"]:
		assert_eq(c["targets"], [1], "every cast goes to the 10%% member first")
	assert_eq(int(p["hp_after"][0]), 500)


func test_short_mp_spreads_once_the_worst_is_no_longer_worst() -> void:
	## 18 MP, Cure only: A 40%, B 45%. After one Cure A is 48%, so the next goes to B.
	var p := AutoHeal.plan([_m(400), _m(450)], [{"member": 0, "mp": 18, "spells": [_cure(2)]}])
	assert_eq(int(p["mp_spent"]), 18)
	var to: Array = []
	for c in p["casts"]:
		to.append(c["targets"][0])
	assert_eq(to, [0, 1, 0])


func test_too_little_mp_for_any_spell_casts_nothing() -> void:
	var p := AutoHeal.plan([_m(500)], [{"member": 0, "mp": 5, "spells": [_cure(1)]}])
	assert_eq((p["casts"] as Array).size(), 0)
	assert_eq(int(p["mp_after"][0]), 5)


func test_a_knocked_out_member_is_skipped() -> void:
	var p := AutoHeal.plan([_m(1000), _m(0, 1000, false)], [{"member": 0, "mp": 50, "spells": [_cure(2)]}])
	assert_eq((p["casts"] as Array).size(), 0)
	assert_true(p["full"], "nothing living is missing HP")


func test_a_downed_healer_casts_nothing() -> void:
	var p := AutoHeal.plan([_m(0, 1000, false), _m(500)], [{"member": 0, "mp": 50, "spells": [_cure(2)]}])
	assert_eq((p["casts"] as Array).size(), 0)


func test_a_self_only_heal_never_reaches_someone_else() -> void:
	var self_heal := {"id": "crystal_heal", "cost": 8, "mode": "self", "amounts": [600, 600]}
	var p := AutoHeal.plan([_m(1000), _m(500)], [{"member": 0, "mp": 50, "spells": [self_heal]}])
	assert_eq((p["casts"] as Array).size(), 0)
	var q := AutoHeal.plan([_m(500), _m(1000)], [{"member": 0, "mp": 50, "spells": [self_heal]}])
	assert_eq(_spells_used(q), ["crystal_heal"])
	assert_eq(q["casts"][0]["targets"], [0])


func test_a_second_healer_finishes_what_the_first_could_not_afford() -> void:
	## Most MP casts first; when it runs dry the next healer picks up the rest.
	var healers := [
		{"member": 0, "mp": 6, "spells": [_cure(3)]},
		{"member": 1, "mp": 12, "spells": [_cure(3)]},
	]
	var p := AutoHeal.plan([_m(1000), _m(1000), _m(800)], healers)
	assert_true(p["full"])
	assert_eq(int(p["mp_spent"]), 18)
	assert_eq(int(p["mp_after"][0]), 0)
	assert_eq(int(p["mp_after"][1]), 0)
	assert_eq(int(p["casts"][0]["healer"]), 1, "the healer with more MP goes first")


func test_per_target_amounts_are_respected() -> void:
	## A cursed target takes half: Cure adds 40 to them, so 70 missing needs two casts.
	var cure := {"id": "cure", "cost": 6, "mode": "one", "amounts": [80, 40]}
	var p := AutoHeal.plan([_m(1000), _m(930)], [{"member": 0, "mp": 50, "spells": [cure]}])
	assert_eq(_spells_used(p), ["cure", "cure"])


func test_an_unreachable_member_does_not_make_the_reachable_heal_cost_more() -> void:
	## Review of #525: the healer's self-only spells can't reach member 1, which made the exact plan
	## "impossible" and dropped to the greedy, which took the 12 MP cover spell where 5+5 does it.
	var small := {"id": "small", "cost": 5, "mode": "self", "amounts": [60, 60]}
	var big := {"id": "big", "cost": 12, "mode": "self", "amounts": [120, 120]}
	var p := AutoHeal.plan([_m(890), _m(500)], [{"member": 0, "mp": 50, "spells": [small, big]}])
	assert_eq(int(p["mp_spent"]), 10, "the healer's own 110 gap costs 5+5, not 12")
	assert_eq(_spells_used(p), ["small", "small"])
	assert_eq(int(p["hp_after"][1]), 500, "the member no spell reaches is untouched")
	assert_false(p["full"])


func test_a_second_healer_reaches_who_the_first_could_not() -> void:
	## The richer healer heals only themself; the other healer's Cure finishes the party.
	var self_heal := {"id": "crystal_heal", "cost": 8, "mode": "self", "amounts": [600, 600]}
	var healers := [
		{"member": 0, "mp": 90, "spells": [self_heal]},
		{"member": 1, "mp": 30, "spells": [_cure(2)]},
	]
	var p := AutoHeal.plan([_m(500), _m(950)], healers)
	assert_true(p["full"])
	assert_eq(int(p["mp_spent"]), 14)
	assert_eq(_spells_used(p), ["crystal_heal", "cure"])


# ------------------------------------------------------------ the real party

func _pc(cname: String, job: String, hp: int, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job}
	add_child_autofree(c)
	c.current_hp = hp
	c.current_mp = mp
	return c


func test_run_heals_the_real_party_and_reports_the_mp() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter", 1000, 0)
	## Exactly one Cure's worth missing, read from the live formula so this never pins a balance number.
	var one_cure := int(fighter.heal_preview(BattleManager.heal_cast_amount(cleric, JobSystem.get_ability("cure"))))
	assert_gt(one_cure, 0, "CONTROL: Cure must heal something")
	fighter.current_hp = 1000 - one_cure
	var r := AutoHeal.run([cleric, fighter])
	assert_true(r["ok"], str(r["text"]))
	assert_eq(fighter.current_hp, 1000)
	var cost := int(JobSystem.get_ability_mp_cost(cleric, "cure"))
	assert_eq(int(r["mp_spent"]), cost)
	assert_eq(cleric.current_mp, 60 - cost)
	assert_string_contains(str(r["text"]), "Fighter +%d" % one_cure)
	assert_string_contains(str(r["text"]), "(%d MP)" % cost)


func test_run_on_a_full_party_says_so_and_spends_nothing() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	var r := AutoHeal.run([cleric, _pc("Fighter", "fighter", 1000, 0)])
	assert_false(r["ok"])
	assert_string_contains(str(r["text"]), "full HP")
	assert_eq(cleric.current_mp, 60)


func test_run_without_a_healer_says_so() -> void:
	var r := AutoHeal.run([_pc("Fighter", "fighter", 500, 50)])
	assert_false(r["ok"])
	assert_string_contains(str(r["text"]), "healing spell")


func test_a_silenced_healer_does_not_auto_heal() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	cleric.add_status("silence", 3)
	var fighter := _pc("Fighter", "fighter", 500, 0)
	var r := AutoHeal.run([cleric, fighter])
	assert_false(r["ok"])
	assert_eq(fighter.current_hp, 500)
	assert_eq(cleric.current_mp, 60)


func test_run_never_revives() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	cleric.learned_abilities.append("raise")
	var down := _pc("Rogue", "rogue", 1000, 0)
	down.current_hp = 0
	down.is_alive = false
	var r := AutoHeal.run([cleric, down])
	assert_false(down.is_alive)
	assert_eq(cleric.current_mp, 60)


func test_the_field_menu_has_an_auto_heal_row_with_a_dispatch_arm() -> void:
	var rows: Array = OverworldMenu.BASE_MENU_OPTIONS
	var ids: Array = rows.map(func(r): return str(r["id"]))
	assert_has(ids, "auto_heal")
	var src: String = (load("res://src/ui/OverworldMenu.gd") as GDScript).source_code
	assert_string_contains(src, "\"auto_heal\":", "the row needs a dispatch arm, or it is a dead row")


func test_the_overworld_hotkey_is_an_input_action() -> void:
	assert_true(InputMap.has_action("field_auto_heal"))
	var keys: Array = []
	for ev in InputMap.action_get_events("field_auto_heal"):
		if ev is InputEventKey:
			keys.append((ev as InputEventKey).keycode)
	assert_has(keys, KEY_H)


func test_a_spell_that_cannot_reach_is_not_reported_as_out_of_mp() -> void:
	## Review of #525: a healer whose only heal is self-only, at full HP, with someone else hurt,
	## used to be told "Not enough MP" with 60 MP on hand.
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("crystal_heal")
	assert_eq(FieldCast.target_mode(JobSystem.get_ability("crystal_heal")), "self", "PRECONDITION: crystal_heal is self-only")
	var fighter := _pc("Fighter", "fighter", 500, 0)
	var r := AutoHeal.run([cleric, fighter])
	assert_false(r["ok"])
	assert_string_contains(str(r["text"]), "reaches")
	assert_eq(cleric.current_mp, 60)
	assert_eq(fighter.current_hp, 500)
