extends GutTest

## #525: "Nobody knows a revival spell, and there's nothing in the bag to revive Mage, Cleric" while the fallen Cleric
## knows Raise. Every "nobody knows" counted only the living, so the readout told the player something they could see
## was false (92 of 600 random parties). It now says "no one standing knows" when a fallen member knows the spell.
## The last arm checks every claim a refusal or a "still left" tail makes against 600 random parties.

const JOBS := ["cleric", "mage", "fighter", "rogue", "bard"]
const SPELLS := ["cure", "cura", "raise", "esuna", "garbage_collect", "crystal_heal"]
const AILS := ["poison", "blind", "silence", "curse"]
const ITEMS := ["potion", "antidote", "echo_herbs", "remedy", "phoenix_down", "eye_drops"]
const KINDS := {"healing": "heal", "revival": "revive", "cleansing": "cleanse"}




func _one(cname: String, mp: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": cname, "max_hp": 1000, "max_mp": 100, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": "fighter"}
	add_child_autofree(c)
	c.current_mp = mp
	return c


func _down(c: Combatant) -> void:
	c.current_hp = 0
	c.is_alive = false


func test_a_fallen_cleric_who_knows_raise_is_not_called_nobody() -> void:
	var mage := _one("Mage", 50)
	var cleric := _one("Cleric", 60)
	cleric.learned_abilities.append("raise")
	var fighter := _one("Fighter", 0)
	_down(cleric)
	_down(fighter)
	var r := AutoHeal.run([mage, cleric, fighter])
	assert_false(r["ok"], "PRECONDITION: nothing in the bag, nobody standing can raise: a refusal")
	assert_false(str(r["text"]).to_lower().contains("nobody knows"), str(r["text"]))
	assert_string_contains(str(r["text"]), "No one standing knows a revival spell")


func test_a_partial_heal_tail_says_no_one_standing() -> void:
	var mage := _one("Mage", 0)
	mage.current_hp = 900
	mage.inventory["potion"] = 1
	var cleric := _one("Cleric", 60)
	cleric.learned_abilities.append("raise")
	_down(cleric)
	var r := AutoHeal.run([mage, cleric])
	assert_true(r["ok"], "PRECONDITION: the Potion heals the Mage: " + str(r["text"]))
	assert_false(str(r["text"]).to_lower().contains("nobody knows"), str(r["text"]))
	assert_string_contains(str(r["text"]), "No one standing knows a")
	assert_string_contains(str(r["lines"].back()), "No one standing knows a", "the readout's last line says it too")


## CONTROL: when truly nobody, fallen or standing, knows a revival spell, the old words stay.
func test_nobody_at_all_still_reads_nobody() -> void:
	var mage := _one("Mage", 50)
	var cleric := _one("Cleric", 60)
	var fighter := _one("Fighter", 0)
	_down(cleric)
	_down(fighter)
	var r := AutoHeal.run([mage, cleric, fighter])
	assert_string_contains(str(r["text"]), "Nobody knows a revival spell")


func _pc(rng: RandomNumberGenerator, i: int) -> Combatant:
	var c := Combatant.new()
	c.initialize({"name": "P%d" % i, "max_hp": 200 + rng.randi_range(0, 4) * 200, "max_mp": 60, "attack": 10, "defense": 10, "magic": 20, "speed": 10})
	c.job = {"id": JOBS[rng.randi_range(0, JOBS.size() - 1)]}
	add_child_autofree(c)
	c.current_mp = rng.randi_range(0, 25)
	for s in SPELLS:
		if rng.randf() < 0.3:
			c.learned_abilities.append(s)
	var roll := rng.randf()
	if roll < 0.25:
		c.current_hp = 0
		c.is_alive = false
		if rng.randf() < 0.15:
			c.status_effects.append("permakilled")
	else:
		c.current_hp = rng.randi_range(1, c.max_hp) if rng.randf() < 0.7 else c.max_hp
		for a in AILS:
			if rng.randf() < 0.15:
				c.add_status(a, 3)
	for it in ITEMS:
		if rng.randf() < 0.04:
			c.inventory[it] = 1
	return c


func _knows(c: Combatant, kind: String) -> bool:
	for id in c.get_known_abilities():
		var ab: Dictionary = JobSystem.get_ability(str(id))
		if not ab.is_empty() and FieldCast.kind(ab) == kind:
			return true
	return false


## Could c cast a spell of `kind` that lands on someone right now (alive, unsilenced, MP, reach)?
func _could(c: Combatant, kind: String, party: Array) -> bool:
	if not c.is_alive or c.has_status("silence"):
		return false
	for id in c.get_known_abilities():
		var ab: Dictionary = JobSystem.get_ability(str(id))
		if ab.is_empty() or FieldCast.kind(ab) != kind or int(JobSystem.get_ability_mp_cost(c, str(id))) > c.current_mp:
			continue
		for t in party:
			if (FieldCast.target_mode(ab) != "self" or t == c) and FieldCast.refusal(ab, t) == "":
				return true
	return false


func test_every_claim_in_a_refusal_or_tail_is_true_of_the_party() -> void:
	var rng := RandomNumberGenerator.new()
	var bad: Array[String] = []
	var dead_knower := 0
	var refusals := 0
	var claims := {}
	for case in range(600):
		rng.seed = 9100 + case
		var party: Array = []
		for i in range(rng.randi_range(2, 5)):
			party.append(_pc(rng, i))
		var r := AutoHeal.run(party)
		var text := str(r["text"])
		if not bool(r["ok"]):
			refusals += 1
		var low := text.to_lower()
		var why: Array[String] = []
		for sentence in low.replace(";", ".").split("."):
			var at := sentence.find("nobody knows a")
			var standing := false
			if at < 0:
				at = sentence.find("no one standing knows a")
				standing = true
			if at < 0:
				continue
			var clause := sentence.substr(at)
			for word in KINDS:
				if clause.contains(word):
					claims["nobody knows " + word] = int(claims.get("nobody knows " + word, 0)) + 1
					for c in party:
						if c.is_alive and _knows(c, KINDS[word]):
							why.append("says nobody knows %s, %s does" % [word, c.combatant_name])
						if not c.is_alive and _knows(c, KINDS[word]) and not standing:
							dead_knower += 1
							why.append("DEADKNOWER says nobody knows %s; fallen %s knows one" % [word, c.combatant_name])
		for pair in [["not enough mp to heal", "heal"], ["not enough mp to revive", "revive"], ["not enough mp to cure", "cleanse"]]:
			if low.contains(pair[0]):
				claims[pair[0]] = int(claims.get(pair[0], 0)) + 1
				var anyone := false
				for c in party:
					anyone = anyone or (c.is_alive and _knows(c, pair[1]))
					if _could(c, pair[1], party):
						why.append("'%s' but %s could cast" % [pair[0], c.combatant_name])
				if not anyone:
					why.append("'%s' but no living member knows one" % pair[0])
		if text.contains(" silenced"):
			claims["silenced"] = int(claims.get("silenced", 0)) + 1
		for word in ["still hurt", "still down", "still ailing"]:
			var i := text.find(word)
			if i < 0:
				continue
			var st := text.rfind(" ", i - 2) + 1
			var n := int(text.substr(st, i - 1 - st))
			var real := 0
			for c in party:
				if word == "still hurt" and c.is_alive and c.current_hp < c.max_hp:
					real += 1
				if word == "still down" and not c.is_alive and c.can_be_revived():
					real += 1
				if word == "still ailing" and c.is_alive and not FieldCast._ailments(c).is_empty():
					real += 1
			if n != real:
				why.append("says %d %s, really %d" % [n, word, real])
		if not why.is_empty():
			bad.append("case %d: %s || %s" % [case, "; ".join(why), text])
	assert_eq(bad.size(), 0, "Auto-Heal claims something untrue about the party in %d of 600 cases, e.g.:\n%s" % [bad.size(), "\n".join(bad.slice(0, 5))])
	## The corpus must make every claim, or a green says nothing about it.
	for k in ["not enough mp to heal", "not enough mp to revive", "not enough mp to cure", "silenced", "nobody knows revival", "nobody knows healing", "nobody knows cleansing"]:
		assert_gt(int(claims.get(k, 0)), 4, "PRECONDITION: the random parties make the claim '%s' (%d of 600)" % [k, int(claims.get(k, 0))])
	assert_gt(refusals, 50, "PRECONDITION: the random parties reach the refusal path (%d of 600)" % refusals)
