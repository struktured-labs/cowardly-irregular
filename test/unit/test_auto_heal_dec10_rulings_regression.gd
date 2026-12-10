extends GutTest

## #525, struktured 2026-12-10 ruling: (1) Pray/Channel are free out of battle and Auto-Heal uses them first; (2) Regen
## only when nothing more urgent is pending and the target is below 70% HP; (3) Esuna goes to the doomed first, then a
## silenced healer; (4) no automatic Ether; (5) Raise before heal when a member is down.


func _pc(cname: String, job_id: String = "cleric", free_move: String = "") -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": job_id}
	if free_move != "":
		c.job["free_move"] = {"type": "ability", "ability_id": free_move}
	add_child_autofree(c)
	c.current_hp = 1000
	c.current_mp = 0
	return c


## Behind a helper so a broken AutoHeal returns {} and the asserts judge that, instead of aborting mid-arm.
func _run(p: Array) -> Dictionary:
	return AutoHeal.run(p)


## A Cleric with Cure and 0 MP beside a hurt Fighter; `pray` gives the Cleric the Pray free move.
func _dry_cleric(pray: bool) -> Array:
	var cleric := _pc("Cleric", "cleric", "pray" if pray else "")
	cleric.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter")
	fighter.current_hp = 400
	return [fighter, cleric]


func test_pray_refills_the_cleric_and_the_cure_lands() -> void:
	var p := _dry_cleric(true)
	var r := _run(p)
	assert_true(bool(r.get("ok", false)), "Auto-Heal helped: " + str(r.get("text", "")))
	assert_gt(int(p[0].current_hp), 400, "the Fighter was healed: " + str(r.get("text", "")))
	assert_string_contains(str(r.get("text", "")), "Pray", "the readout names the free Pray")


## Control: the same party with no free move is out of MP, so Pray is what made the difference above.
func test_without_pray_the_dry_cleric_cannot_heal() -> void:
	var p := _dry_cleric(false)
	var r := _run(p)
	assert_false(bool(r.get("ok", true)), "nothing to cast with: " + str(r.get("text", "")))
	assert_eq(int(p[0].current_hp), 400, "the Fighter is still hurt")


func test_channel_refills_its_own_caster() -> void:
	var mage := _pc("Mage", "mage", "channel")
	mage.learned_abilities.append("cure")
	var fighter := _pc("Fighter", "fighter")
	fighter.current_hp = 400
	var r := _run([fighter, mage])
	assert_gt(int(fighter.current_hp), 400, "Channel paid for the Cure: " + str(r.get("text", "")))
	assert_string_contains(str(r.get("text", "")), "Channel", "the readout names the free Channel")


## MP spent on spells is still reported, with what Pray gave added back rather than netted out.
func test_mp_spent_counts_the_cure_not_the_net() -> void:
	var p := _dry_cleric(true)
	var r := _run(p)
	assert_gt(int(r.get("mp_spent", 0)), 0, "the Cure's MP is reported: " + str(r.get("text", "")))


## A member with no paid spell gets no Pray: their MP is worth nothing to Auto-Heal.
func test_pray_skips_a_member_with_no_spell() -> void:
	var p := _dry_cleric(true)
	_run(p)
	assert_eq(int(p[0].current_mp), 0, "the Fighter's MP was left alone")


## A Cleric who knows only Regen, MP for it, beside the Fighter at `hp` of 1000.
func _regen_party(hp: int) -> Array:
	var cleric := _pc("Cleric")
	cleric.learned_abilities.append("regen")
	cleric.current_mp = 100
	var fighter := _pc("Fighter", "fighter")
	fighter.current_hp = hp
	return [fighter, cleric]


func test_regen_lands_below_seventy_percent() -> void:
	var p := _regen_party(500)
	var r := _run(p)
	assert_gt(int(p[0].current_hp), 500, "Regen healed the Fighter at 50%: " + str(r.get("text", "")))


func test_no_regen_at_or_above_seventy_percent() -> void:
	var p := _regen_party(800)
	var r := _run(p)
	assert_eq(int(p[0].current_hp), 800, "no Regen at 80%: " + str(r.get("text", "")))
	assert_eq(int(p[1].current_mp), 100, "the Cleric's MP is untouched")


## Something more urgent is pending (a doom no one can cleanse): no Regen, even at 50%.
func test_no_regen_while_a_doom_is_pending() -> void:
	var p := _regen_party(500)
	var mage := _pc("Mage", "mage")
	mage.doom_counter = 3
	p.append(mage)
	var r := _run(p)
	assert_eq(int(p[0].current_hp), 500, "no Regen while the doom is left: " + str(r.get("text", "")))


## MP for one Esuna; the Fighter is doomed, the Mage is silenced and could heal the hurt Fighter: the doom wins.
func test_one_esuna_goes_to_the_doom_before_a_silenced_healer() -> void:
	var cleric := _pc("Cleric")
	cleric.learned_abilities.append("esuna")
	var esuna := int(JobSystem.get_ability_mp_cost(cleric, "esuna"))
	assert_gt(esuna, 0, "PRECONDITION: Esuna costs MP")
	cleric.current_mp = esuna
	var mage := _pc("Mage", "mage")
	mage.learned_abilities.append("cure")
	mage.current_mp = 100
	mage.add_status("silence")
	assert_true(mage.has_status("silence"), "PRECONDITION: the Mage is silenced")
	var fighter := _pc("Fighter", "fighter")
	fighter.doom_counter = 3
	fighter.current_hp = 500
	var r := _run([mage, fighter, cleric])
	assert_eq(int(fighter.doom_counter), 0, "the doom is lifted first: " + str(r.get("text", "")))
	assert_true(mage.has_status("silence"), "the one Esuna did not go to the silence: " + str(r.get("text", "")))


## No automatic Ether: a dry Cleric with an Ether in the bag leaves it there.
func test_an_ether_is_never_spent() -> void:
	var p := _dry_cleric(false)
	p[1].inventory["ether"] = 1
	assert_false(ItemSystem.get_item("ether").is_empty(), "PRECONDITION: the Ether exists")
	_run(p)
	assert_eq(int(p[1].inventory.get("ether", 0)), 1, "the Ether is still in the bag")
	assert_eq(int(p[1].current_mp), 0, "the Cleric's MP is untouched")


## MP for exactly one Raise, a fallen Mage and a hurt Fighter: the Raise is cast.
func test_raise_goes_before_heal() -> void:
	var cleric := _pc("Cleric")
	cleric.learned_abilities.append("cure")
	cleric.learned_abilities.append("raise")
	var raise_cost := int(JobSystem.get_ability_mp_cost(cleric, "raise"))
	assert_gt(raise_cost, 0, "PRECONDITION: Raise costs MP")
	cleric.current_mp = raise_cost
	var fighter := _pc("Fighter", "fighter")
	fighter.current_hp = 300
	var mage := _pc("Mage", "mage")
	mage.current_hp = 0
	mage.is_alive = false
	assert_false(mage.is_alive, "PRECONDITION: the Mage is down")
	var r := _run([fighter, mage, cleric])
	assert_true(mage.is_alive, "the Raise went first: " + str(r.get("text", "")))


## The field row and H ask can_act first: a dry Cleric with Pray can still help, so the row stays live.
func test_can_act_counts_a_free_pray() -> void:
	assert_true(AutoHeal.can_act(_dry_cleric(true)), "Pray refills the Cleric, so Auto-Heal can act")


## Control: without Pray the same dry Cleric cannot act.
func test_can_act_without_pray_is_false() -> void:
	assert_false(AutoHeal.can_act(_dry_cleric(false)), "no MP, no free refill, no items: nothing can act")
