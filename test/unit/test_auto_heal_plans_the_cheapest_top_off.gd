extends GutTest

## #525 Auto-Heal (struktured 2026-12-05, voice): one tap has the party's healers top everyone off,
## spending the least MP — only what each member is missing, cheapest spell that covers it, a group
## heal only when it beats the single casts, lowest HP% first when MP is short, never below 0 MP,
## KO'd members skipped. plan() is pure, so most of this file is plain numbers.

## Cues have world versions (w2_ability_heal), and SoundManager remembers the world of the last area music: pinned, so the arms hear World 1
## whatever ran before (two of them failed behind a later world's file, cowir-overworld .932).
var _area: String
var _world: String


func before_each() -> void:
	_area = SoundManager._current_area
	_world = SoundManager._current_world_suffix
	SoundManager._current_area = ""
	SoundManager._current_world_suffix = "medieval"


func after_each() -> void:
	SoundManager._current_area = _area
	SoundManager._current_world_suffix = _world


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


# ------------------------------------------------------------ healer choice (struktured 2026-12-05)

func _cand(cost: int, mp: int, max_mp: int = 100) -> Dictionary:
	return {"cost": cost, "mp": mp, "max_mp": max_mp}


func test_the_cheapest_healer_casts_when_the_costs_are_not_close() -> void:
	## 100 vs 120: well outside the 10% band, so the lower MP fraction does not matter.
	assert_eq(AutoHeal.choose_healer([_cand(120, 90), _cand(100, 10)]), 1)


func test_costs_within_ten_percent_go_to_the_higher_mp_fraction() -> void:
	## 100 vs 110 is inside the band (exactly 10%): the healer at 90% beats the cheaper one at 10%.
	assert_eq(AutoHeal.choose_healer([_cand(100, 10), _cand(110, 90)]), 1)
	## 100 vs 111 is outside it.
	assert_eq(AutoHeal.choose_healer([_cand(100, 10), _cand(111, 90)]), 0)


func test_the_fraction_is_of_each_healers_own_max_mp() -> void:
	## 60 of 200 (30%) loses to 50 of 100 (50%) even though it holds more raw MP.
	assert_eq(AutoHeal.choose_healer([_cand(10, 60, 200), _cand(10, 50, 100)]), 1)


func test_a_choice_is_deterministic_and_breaks_a_full_tie_on_list_order() -> void:
	var c := [_cand(10, 50), _cand(10, 50), _cand(10, 50)]
	for i in 5:
		assert_eq(AutoHeal.choose_healer(c), 0)
	assert_eq(AutoHeal.choose_healer([]), -1)


func test_plan_lets_the_healthier_of_two_equal_healers_cast() -> void:
	var a := {"member": 0, "mp": 30, "max_mp": 100, "spells": [_cure(3)]}
	var b := {"member": 1, "mp": 90, "max_mp": 100, "spells": [_cure(3)]}
	var p := AutoHeal.plan([_m(1000), _m(1000), _m(950)], [a, b])
	assert_eq(_spells_used(p), ["cure"])
	assert_eq(int(p["casts"][0]["healer"]), 1, "the 90% healer pays, the 30% one is spared")
	var q := AutoHeal.plan([_m(1000), _m(1000), _m(950)], [b, a])
	assert_eq(int(q["casts"][0]["healer"]), 0, "same answer with the list reversed: it is the healer, not the slot")


func test_plan_prefers_the_clearly_cheaper_healer_even_at_low_mp() -> void:
	var dear := {"member": 0, "mp": 90, "max_mp": 100, "spells": [{"id": "cure", "cost": 12, "mode": "one", "amounts": _fill(3, 80)}]}
	var cheap := {"member": 1, "mp": 20, "max_mp": 100, "spells": [{"id": "cure", "cost": 6, "mode": "one", "amounts": _fill(3, 80)}]}
	var p := AutoHeal.plan([_m(1000), _m(1000), _m(950)], [dear, cheap])
	assert_eq(int(p["casts"][0]["healer"]), 1)
	assert_eq(int(p["mp_spent"]), 6)


# ------------------------------------------------------------ consumables: which, and never an elixir

func _item(id: String) -> Dictionary:
	return ItemSystem.get_item(id)


func test_item_kinds_are_derived_from_what_the_item_does() -> void:
	assert_eq(AutoHeal.item_kind("potion", _item("potion")), "heal")
	assert_eq(AutoHeal.item_kind("hi_potion", _item("hi_potion")), "heal")
	assert_eq(AutoHeal.item_kind("mega_potion", _item("mega_potion")), "heal")
	assert_eq(AutoHeal.item_kind("phoenix_down", _item("phoenix_down")), "revive")
	assert_eq(AutoHeal.item_kind("antidote", _item("antidote")), "cure")
	assert_eq(AutoHeal.item_kind("remedy", _item("remedy")), "cure")


func test_an_elixir_or_any_mp_item_is_never_a_fallback() -> void:
	for id in ["elixir", "megalixir", "ether", "hi_ether", "mega_ether", "tent"]:
		assert_ne(_item(id).size(), 0, "CONTROL: %s exists in the item table" % id)
		assert_eq(AutoHeal.item_kind(id, _item(id)), "", "%s must never be spent by auto-heal" % id)


func test_no_item_that_touches_mp_or_is_named_elixir_ever_qualifies() -> void:
	## DERIVED over the whole table: a future elixir, or any new MP restorer, is excluded without anyone listing it.
	var checked := 0
	for id in ItemSystem.items.keys():
		var item: Dictionary = ItemSystem.items[id]
		var fx: Dictionary = item.get("effects", {}) if item.get("effects", {}) is Dictionary else {}
		var mp_item: bool = fx.has("heal_mp") or fx.has("heal_mp_percent")
		if mp_item or str(id).to_lower().contains("elixir"):
			checked += 1
			assert_eq(AutoHeal.item_kind(str(id), item), "", "%s restores MP or is an elixir" % id)
	assert_gt(checked, 3, "CONTROL: the table really holds several MP items / elixirs")


func _heal_item(id: String, price: int, amt: int, stock: int = 9, n: int = 1) -> Dictionary:
	return {"id": id, "kind": "heal", "price": price, "stock": stock, "mode": "one", "amounts": _fill(n, amt), "cures": [], "cure_all": false}


func test_the_cheapest_potion_that_covers_the_gap_is_used_first() -> void:
	var items := [_heal_item("hi_potion", 120, 400), _heal_item("potion", 50, 100)]
	var p := AutoHeal.plan_items([_m(950)], items, ["heal"])
	assert_eq((p["uses"] as Array).size(), 1)
	assert_eq(p["uses"][0]["item"], "potion", "50 missing: the 50-gold potion covers it")
	var q := AutoHeal.plan_items([_m(700)], items, ["heal"])
	assert_eq(q["uses"][0]["item"], "hi_potion", "300 missing: one 120-gold big one beats three 50-gold small ones (150)")
	assert_eq((q["uses"] as Array).size(), 1)


func test_two_cheap_potions_beat_one_dear_one_when_they_cost_less() -> void:
	var items := [_heal_item("hi_potion", 200, 400), _heal_item("potion", 50, 100)]
	var p := AutoHeal.plan_items([_m(700)], items, ["heal"])
	assert_eq((p["uses"] as Array).size(), 3, "300 missing: three potions (150 gold) beat one 200-gold hi-potion")
	for u in p["uses"]:
		assert_eq(u["item"], "potion")


func test_potions_stop_when_the_bag_runs_out() -> void:
	var p := AutoHeal.plan_items([_m(500)], [_heal_item("potion", 50, 100, 2)], ["heal"])
	assert_eq((p["uses"] as Array).size(), 2)
	assert_eq(int(p["hp_after"][0]), 700)


func test_potions_go_to_the_lowest_hp_percent_first() -> void:
	var p := AutoHeal.plan_items([_m(600), _m(100)], [_heal_item("potion", 50, 100, 1, 2)], ["heal"])
	assert_eq(p["uses"][0]["targets"], [1])


func test_a_revive_item_comes_before_the_potions_and_the_revived_member_is_then_topped_off() -> void:
	var down := {"hp": 0, "max_hp": 1000, "alive": false, "revivable": true}
	var phoenix := {"id": "phoenix_down", "kind": "revive", "price": 500, "stock": 1, "mode": "one", "amounts": [250], "cures": [], "cure_all": false}
	var p := AutoHeal.plan_items([down], [phoenix, _heal_item("potion", 50, 400)])
	assert_eq(p["uses"][0]["item"], "phoenix_down")
	assert_eq(p["uses"][1]["item"], "potion", "the revived member's missing HP is next")
	assert_true(p["alive_after"][0])


func test_a_member_who_cannot_be_revived_is_left_alone() -> void:
	var down := {"hp": 0, "max_hp": 1000, "alive": false, "revivable": false}
	var phoenix := {"id": "phoenix_down", "kind": "revive", "price": 500, "stock": 5, "mode": "one", "amounts": [0], "cures": [], "cure_all": false}
	assert_eq((AutoHeal.plan_items([down], [phoenix])["uses"] as Array).size(), 0)


func _cure_item(id: String, price: int, cures: Array, all: bool = false) -> Dictionary:
	return {"id": id, "kind": "cure", "price": price, "stock": 5, "mode": "one", "amounts": [1], "cures": cures, "cure_all": all}


func test_the_cheapest_cure_that_lifts_the_ailment_is_used() -> void:
	var items := [_cure_item("remedy", 300, [], true), _cure_item("antidote", 80, ["poison"])]
	var m := {"hp": 1000, "max_hp": 1000, "alive": true, "ailments": ["poison"]}
	var p := AutoHeal.plan_items([m], items, ["cure"])
	assert_eq(p["uses"][0]["item"], "antidote")
	assert_eq((p["uses"] as Array).size(), 1)


func test_a_cure_all_beats_several_singles_when_it_costs_less() -> void:
	var items := [_cure_item("remedy", 150, [], true), _cure_item("antidote", 80, ["poison"]), _cure_item("echo_herbs", 100, ["silence"])]
	var m := {"hp": 1000, "max_hp": 1000, "alive": true, "ailments": ["poison", "silence"]}
	var p := AutoHeal.plan_items([m], items, ["cure"])
	assert_eq(p["uses"][0]["item"], "remedy", "150 < 80 + 100")
	var pricey := [_cure_item("remedy", 300, [], true), _cure_item("antidote", 80, ["poison"]), _cure_item("echo_herbs", 100, ["silence"])]
	var q := AutoHeal.plan_items([m], pricey, ["cure"])
	assert_eq((q["uses"] as Array).size(), 2, "300 > 180: the two singles")


# ------------------------------------------------------------ the real party: revive, cure, potions

func _give(c: Combatant, id: String, n: int) -> void:
	c.inventory[id] = int(c.inventory.get(id, 0)) + n


func _down(c: Combatant) -> void:
	c.current_hp = 0
	c.is_alive = false


func test_run_revives_a_fallen_member_with_the_cheapest_revival_spell() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 100)
	cleric.learned_abilities.append("raise")
	cleric.learned_abilities.append("cure")
	var rogue := _pc("Rogue", "rogue", 1000, 0)
	_down(rogue)
	var raise_cost := int(JobSystem.get_ability_mp_cost(cleric, "raise"))
	assert_gt(raise_cost, 0, "PRECONDITION: Raise costs MP")
	var r := AutoHeal.run([cleric, rogue])
	assert_true(r["ok"], str(r["text"]))
	assert_true(rogue.is_alive, "Rogue stands up")
	assert_has(r["revived"], "Rogue")
	assert_gte(int(r["mp_spent"]), raise_cost)
	assert_string_contains(str(r["text"]), "revived Rogue")


func test_run_revives_with_an_item_when_no_one_has_the_mp() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 0)
	cleric.learned_abilities.append("raise")
	var rogue := _pc("Rogue", "rogue", 1000, 0)
	_down(rogue)
	_give(cleric, "phoenix_down", 2)
	var r := AutoHeal.run([cleric, rogue])
	assert_true(r["ok"], str(r["text"]))
	assert_true(rogue.is_alive)
	assert_eq(int(cleric.inventory.get("phoenix_down", 0)), 1, "exactly one feather spent")
	assert_eq(cleric.current_mp, 0, "no MP was available to spend")
	assert_string_contains(str(r["text"]), "Resurgo Plume")


func test_run_never_revives_someone_permanently_dead() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 100)
	cleric.learned_abilities.append("raise")
	var rogue := _pc("Rogue", "rogue", 1000, 0)
	_down(rogue)
	rogue.status_effects.append("permakilled")
	_give(cleric, "phoenix_down", 1)
	var r := AutoHeal.run([cleric, rogue])
	assert_false(rogue.is_alive)
	assert_eq(cleric.current_mp, 100)
	assert_eq(int(cleric.inventory.get("phoenix_down", 0)), 1)


func test_run_cures_a_lingering_poison_with_the_cheapest_cleanse() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("esuna")
	var fighter := _pc("Fighter", "fighter", 1000, 0)
	fighter.add_status("poison", 3)
	assert_true(fighter.has_status("poison"), "PRECONDITION: poisoned")
	var cost := int(JobSystem.get_ability_mp_cost(cleric, "esuna"))
	var r := AutoHeal.run([cleric, fighter])
	assert_true(r["ok"], str(r["text"]))
	assert_false(fighter.has_status("poison"))
	assert_eq(cleric.current_mp, 60 - cost)
	assert_string_contains(str(r["text"]), "cured Fighter (poison)")


func test_run_cures_with_an_antidote_when_there_is_no_mp() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 0)
	cleric.learned_abilities.append("esuna")
	var fighter := _pc("Fighter", "fighter", 1000, 0)
	fighter.add_status("poison", 3)
	_give(cleric, "antidote", 2)
	_give(cleric, "remedy", 1)
	var r := AutoHeal.run([cleric, fighter])
	assert_true(r["ok"], str(r["text"]))
	assert_false(fighter.has_status("poison"))
	assert_eq(int(cleric.inventory.get("antidote", 0)), 1, "the cheaper antidote, not the remedy")
	assert_eq(int(cleric.inventory.get("remedy", 0)), 1)


func test_run_falls_back_to_potions_when_mp_is_out() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 0)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter", 500, 0)
	_give(cleric, "potion", 5)
	var r := AutoHeal.run([cleric, fighter])
	assert_true(r["ok"], str(r["text"]))
	assert_gt(fighter.current_hp, 500, "a potion landed")
	assert_lt(int(cleric.inventory.get("potion", 0)), 5, "and was taken from the bag")
	assert_string_contains(str(r["text"]), "Potion")


func test_run_prefers_spells_over_potions_when_the_mp_is_there() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter", 1000, 0)
	var one := int(fighter.heal_preview(BattleManager.heal_cast_amount(cleric, JobSystem.get_ability("cure"))))
	fighter.current_hp = fighter.max_hp - one
	_give(cleric, "potion", 3)
	var r := AutoHeal.run([cleric, fighter])
	assert_true(r["ok"], str(r["text"]))
	assert_eq(int(cleric.inventory.get("potion", 0)), 3, "no potion is spent while MP covers it")


func test_run_never_drinks_an_elixir_even_with_nothing_else() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 0)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter", 300, 0)
	for id in ["elixir", "megalixir", "ether", "tent"]:
		_give(cleric, id, 3)
	var r := AutoHeal.run([cleric, fighter])
	assert_false(r["ok"], str(r["text"]))
	assert_eq(fighter.current_hp, 300)
	for id in ["elixir", "megalixir", "ether", "tent"]:
		assert_eq(int(cleric.inventory.get(id, 0)), 3, "%s untouched" % id)
	assert_eq(cleric.current_mp, 0)


func test_run_balances_the_drain_between_two_equal_healers() -> void:
	var a := _pc("Ana", "cleric", 1000, 30)
	var b := _pc("Bea", "cleric", 1000, 90)
	for h in [a, b]:
		h.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter", 1000, 0)
	var one := int(fighter.heal_preview(BattleManager.heal_cast_amount(a, JobSystem.get_ability("cure"))))
	fighter.current_hp = fighter.max_hp - one
	var cost := int(JobSystem.get_ability_mp_cost(b, "cure"))
	var r := AutoHeal.run([a, b, fighter])
	assert_true(r["ok"], str(r["text"]))
	assert_eq(a.current_mp, 30, "the 30% healer is spared")
	assert_eq(b.current_mp, 90 - cost, "the 90% healer pays")


func test_the_readout_lines_name_the_revive_the_heal_and_the_cost() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 100)
	cleric.max_mp = 2000
	cleric.current_mp = 2000
	for id in ["raise", "cure", "esuna"]:
		cleric.learned_abilities.append(id)
	var rogue := _pc("Rogue", "rogue", 1000, 0)
	_down(rogue)
	var fighter := _pc("Fighter", "fighter", 800, 0)
	fighter.add_status("poison", 3)
	var r := AutoHeal.run([cleric, rogue, fighter])
	assert_true(r["ok"], str(r["text"]))
	var lines: Array = r["lines"]
	assert_gt(lines.size(), 2)
	assert_string_contains(str(lines[0]), "MP spent")
	var joined := " ".join(lines.map(func(l): return str(l)))
	assert_string_contains(joined, "Revived Rogue")
	assert_string_contains(joined, "Fighter")
	assert_string_contains(joined, "poison")


func test_short_mp_cures_before_it_heals() -> void:
	## struktured 2026-12-05: when MP is short, spells go revive, then CURE, then heal.
	## Esuna costs more than Cure; with only enough MP for Esuna, poison lifts and HP stays put.
	## If heal still ran first, Cure would spend the MP and the poison would remain.
	var cleric := _pc("Cleric", "cleric", 1000, 100)
	cleric.learned_abilities.append("cure")
	cleric.learned_abilities.append("esuna")
	var esuna_cost := int(JobSystem.get_ability_mp_cost(cleric, "esuna"))
	var cure_cost := int(JobSystem.get_ability_mp_cost(cleric, "cure"))
	assert_gt(esuna_cost, 0, "PRECONDITION: Esuna costs MP")
	assert_gt(cure_cost, 0, "PRECONDITION: Cure costs MP")
	assert_true(esuna_cost + cure_cost > esuna_cost, "PRECONDITION: both together cost more than Esuna alone")
	cleric.current_mp = esuna_cost
	assert_true(cleric.current_mp < esuna_cost + cure_cost, "PRECONDITION: not enough MP for both")
	assert_true(cleric.current_mp >= cure_cost, "PRECONDITION: Cure would be affordable if it ran first")
	var fighter := _pc("Fighter", "fighter", 500, 0)
	fighter.add_status("poison", 3)
	var hp_before := fighter.current_hp
	var r := AutoHeal.run([cleric, fighter])
	assert_true(r["ok"], str(r["text"]))
	assert_false(fighter.has_status("poison"), "the poison is cured first")
	assert_eq(fighter.current_hp, hp_before, "no HP was healed: the MP went to Esuna")
	assert_eq(cleric.current_mp, 0)
	assert_string_contains(str(r["text"]), "poison")


func test_can_act_is_false_when_everyone_is_fine() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	assert_false(AutoHeal.needed([cleric, _pc("Fighter", "fighter", 1000, 0)]))
	assert_false(AutoHeal.can_act([cleric, _pc("Fighter", "fighter", 1000, 0)]))


func test_can_act_is_true_when_a_healer_can_cover_a_hurt_member() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter", 500, 0)
	assert_true(AutoHeal.needed([cleric, fighter]))
	assert_true(AutoHeal.can_act([cleric, fighter]))


func test_can_act_is_false_when_hurt_but_no_mp_and_only_elixirs() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 0)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter", 500, 0)
	_give(cleric, "elixir", 2)
	_give(cleric, "megalixir", 1)
	assert_true(AutoHeal.needed([cleric, fighter]))
	assert_false(AutoHeal.can_act([cleric, fighter]), "elixirs must not make the row live")


func test_can_act_is_true_when_a_potion_can_cover_a_hurt_member() -> void:
	var cleric := _pc("Cleric", "cleric", 1000, 0)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter", 500, 0)
	_give(cleric, "potion", 1)
	assert_true(AutoHeal.can_act([cleric, fighter]))


func _stamp(key: String) -> bool:
	return SoundManager._sfx_cooldowns.has(key)


func test_a_successful_heal_requests_the_battle_cure_sound() -> void:
	SoundManager._sfx_cooldowns.clear()
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter", 1000, 0)
	var one := int(fighter.heal_preview(BattleManager.heal_cast_amount(cleric, JobSystem.get_ability("cure"))))
	fighter.current_hp = fighter.max_hp - one
	var r := AutoHeal.run([cleric, fighter])
	assert_true(r["ok"], str(r["text"]))
	AutoHeal.play_feedback(r)
	assert_true(_stamp("ability_heal"), "auto-heal must request the same cue battle Cure uses")
	assert_false(_stamp("soft_chime"), "one member healed: no chime layer")
	assert_false(_stamp("menu_error"))
	assert_false(_stamp("menu_cancel"))
	assert_false(_stamp("cast_fizzle"))


func test_a_later_world_heals_with_its_own_cue() -> void:
	SoundManager._sfx_cooldowns.clear()
	SoundManager._current_world_suffix = "suburban"
	AutoHeal.play_feedback({"ok": true, "healed": {"a": 1}})
	assert_true(_stamp("w2_ability_heal"), "World 2 has its own heal cue")
	assert_false(_stamp("ability_heal"), "which is why the arms around this one pin World 1")


func test_healing_two_members_adds_the_soft_chime() -> void:
	SoundManager._sfx_cooldowns.clear()
	var cleric := _pc("Cleric", "cleric", 1000, 100)
	cleric.learned_abilities.append("cure")
	var a := _pc("Fighter", "fighter", 500, 0)
	var b := _pc("Rogue", "rogue", 500, 0)
	var r := AutoHeal.run([cleric, a, b])
	assert_true(r["ok"], str(r["text"]))
	assert_gte((r["healed"] as Dictionary).size(), 2, "PRECONDITION: two members were healed")
	AutoHeal.play_feedback(r)
	assert_true(_stamp("ability_heal"))
	assert_true(_stamp("soft_chime"), "a bigger top-off layers the soft chime")


func test_nothing_to_do_requests_the_soft_idle_sound() -> void:
	SoundManager._sfx_cooldowns.clear()
	var cleric := _pc("Cleric", "cleric", 1000, 60)
	cleric.learned_abilities.append("cure")
	var r := AutoHeal.run([cleric, _pc("Fighter", "fighter", 1000, 0)])
	assert_false(r["ok"])
	assert_eq(str(r["reason"]), "idle")
	AutoHeal.play_feedback(r)
	assert_true(_stamp("menu_cancel"), "already topped off uses the soft nothing-to-do cue")
	assert_false(_stamp("ability_heal"))
	assert_false(_stamp("menu_error"))
	assert_false(_stamp("cast_fizzle"))


func test_out_of_mp_requests_the_fizzle() -> void:
	SoundManager._sfx_cooldowns.clear()
	var cleric := _pc("Cleric", "cleric", 1000, 0)
	cleric.learned_abilities.append("cure")
	var r := AutoHeal.run([cleric, _pc("Fighter", "fighter", 500, 0)])
	assert_false(r["ok"])
	assert_eq(str(r["reason"]), "short")
	AutoHeal.play_feedback(r)
	assert_true(_stamp("cast_fizzle"), "no MP and no items uses the existing Not-enough-MP cue")
	assert_false(_stamp("ability_heal"))
	assert_false(_stamp("menu_error"))
