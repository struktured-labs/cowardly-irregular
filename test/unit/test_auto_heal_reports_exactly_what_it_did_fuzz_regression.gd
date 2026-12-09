extends GutTest

## #525: Auto-Heal's report is all the player sees of what it did. 400 seeded random parties (wounds, the fallen,
## ailments, MP, spells, a bag) and every one is checked against the party itself: HP gained, who stood up, what
## came off, what left the bag and the MP spent must all be exactly what the readout says, and nobody ends worse.
## Mutation-checked: hiding item cures reds 107 of 400 cases, miscounting items reds 253.

const JOBS := ["cleric", "mage", "fighter", "rogue", "bard"]
const SPELLS := ["cure", "cura", "raise", "esuna", "regen", "garbage_collect", "crystal_heal"]
const AILS := ["poison", "blind", "silence", "curse", "sleep"]
const ITEMS := ["potion", "hi_potion", "mega_potion", "antidote", "echo_herbs", "remedy", "phoenix_down", "eye_drops", "x_potion"]


func _pc(rng: RandomNumberGenerator, i: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": "P%d" % i, "max_hp": 200 + rng.randi_range(0, 4) * 200, "max_mp": 60, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": JOBS[rng.randi_range(0, JOBS.size() - 1)]}
	add_child_autofree(c)
	c.current_mp = rng.randi_range(0, 60)
	for s in SPELLS:
		if rng.randf() < 0.3:
			c.learned_abilities.append(s)
	var roll := rng.randf()
	if roll < 0.2:
		c.current_hp = 0
		c.is_alive = false
	else:
		c.current_hp = rng.randi_range(1, c.max_hp)
		for a in AILS:
			if rng.randf() < 0.15:
				c.add_status(a, 3)
	for it in ITEMS:
		if rng.randf() < 0.15:
			c.inventory[it] = rng.randi_range(1, 2)
	return c


func test_the_report_matches_what_happened_to_the_party() -> void:
	var rng := RandomNumberGenerator.new()
	var bad: Array[String] = []
	var st := {"ok": 0, "rev": 0, "heal": 0, "cure": 0, "items": 0, "mp": 0}
	for case in range(400):
		rng.seed = 5250 + case
		var party: Array = []
		for i in range(rng.randi_range(2, 5)):
			party.append(_pc(rng, i))
		var hp0 := {}
		var mp0 := {}
		var alive0 := {}
		var ail0 := {}
		for m in party:
			hp0[m] = m.current_hp
			mp0[m] = m.current_mp
			alive0[m] = m.is_alive
			ail0[m] = FieldCast._ailments(m)
		var bag0: Dictionary = ItemSystem.party_inventory(party)
		var r := AutoHeal.run(party)
		var bag1: Dictionary = ItemSystem.party_inventory(party)
		var why: Array[String] = []
		var changed := false
		var spent := 0
		for m in party:
			var nm := str(m.combatant_name)
			spent += int(mp0[m]) - int(m.current_mp)
			if m.current_hp < int(hp0[m]) and m.is_alive:
				why.append("%s HP fell" % nm)
			if not m.is_alive and alive0[m]:
				why.append("%s died" % nm)
			if m.is_alive and not alive0[m]:
				changed = true
				if not (r["revived"] as Array).has(nm):
					why.append("%s revived, not listed" % nm)
			if m.is_alive and alive0[m] and m.current_hp > int(hp0[m]):
				changed = true
				if int((r["healed"] as Dictionary).get(nm, -1)) != m.current_hp - int(hp0[m]):
					why.append("%s healed %d, reported %s" % [nm, m.current_hp - int(hp0[m]), str(r["healed"].get(nm))])
			elif (r["healed"] as Dictionary).has(nm):
				why.append("%s reported healed, wasn't" % nm)
			var now: Array = Array(FieldCast._ailments(m)) if m.is_alive else []
			for s in now:
				if not (ail0[m] as Array).has(s) and alive0[m]:
					why.append("%s gained %s" % [nm, s])
			var lifted: Array = (ail0[m] as Array).filter(func(s): return not now.has(s)) if alive0[m] else []
			var listed: Array = []
			for e in r["cured"]:
				if str(e).begins_with(nm + " ("):
					listed = Array(str(e).substr(nm.length() + 2, str(e).length() - nm.length() - 3).split(", "))
			if not lifted.is_empty():
				changed = true
			lifted.sort()
			listed.sort()
			if lifted != listed:
				why.append("%s lifted %s, listed %s" % [nm, str(lifted), str(listed)])
		var used := {}
		for id in bag0:
			var d := int(bag0[id]) - int(bag1.get(id, 0))
			if d != 0:
				changed = true
				used[str(ItemSystem.get_item(str(id)).get("name", id))] = d
		if used != r["items"]:
			why.append("bag used %s, reported %s" % [str(used), str(r["items"])])
		if spent != int(r["mp_spent"]):
			why.append("MP spent %d, reported %d" % [spent, int(r["mp_spent"])])
		if bool(r["ok"]) != changed:
			why.append("ok=%s changed=%s" % [str(r["ok"]), str(changed)])
		st["ok"] += int(bool(r["ok"])); st["rev"] += int(not (r["revived"] as Array).is_empty()); st["heal"] += int(not (r["healed"] as Dictionary).is_empty()); st["cure"] += int(not (r["cured"] as Array).is_empty()); st["items"] += int(not (r["items"] as Dictionary).is_empty()); st["mp"] += int(int(r["mp_spent"]) > 0)
		if not why.is_empty():
			bad.append("case %d: %s || %s" % [case, "; ".join(why), str(r["text"])])
	assert_eq(bad.size(), 0, "Auto-Heal's report disagrees with the party in %d of 400 cases, e.g.:\n%s" % [bad.size(), "\n".join(bad.slice(0, 5))])
	## The corpus must reach every stage, or a green says nothing about it.
	for k in st:
		assert_gt(int(st[k]), 50, "PRECONDITION: the random parties exercise '%s' (%d of 400)" % [k, int(st[k])])
