extends RefCounted
class_name BattleFormation

## The party's formation, kept across battles. Every save and load reads it, so it lives outside BattleScene, which would bring the whole battle with it.

const NAMES := ["V-Formation", "Front Line", "Back Row", "Diamond", "Spread"]
const DIAMOND := 3
const SPREAD := 4
## Diamond: this share of the single blows meant for another hero goes to the tank (cowir-main 40098).
const TANK_STEPS_IN := 1.0 / 3.0
## Who the tank is, first match on the party's roster; if that hero is down, nobody steps in.
const TANK_JOBS := ["guardian", "fighter"]
## Spread: a blow that reaches the whole party, and one aimed at a single hero.
const SPREAD_WIDE := 0.85
const SPREAD_SINGLE := 1.10
const DESCRIPTIONS := [
	"Balanced positioning",
	"+10% ATK, -10% DEF",
	"+10% DEF, -10% ATK",
	"The tank takes 1 in 3 blows meant for others",
	"Party-wide blows -15%, single blows +10%",
]
## An index into NAMES, and into BattleScene.PartyFormation.
static var current: int = 0


## What the formation leaves of a foe's blow, after defense.
static func blow_share(party_wide: bool) -> float:
	if current != SPREAD:
		return 1.0
	return SPREAD_WIDE if party_wide else SPREAD_SINGLE


## The party's tank: the first TANK_JOBS match, standing or not; null when the roster has none.
static func tank_of(party: Array):
	for job_id in TANK_JOBS:
		for hero in party:
			if hero != null and is_instance_valid(hero) and hero.job is Dictionary and str(hero.job.get("id", "")) == job_id:
				return hero
	return null


## The Formations page's stance line. Diamond names its tank, or says nobody can step in.
static func stance_line(party: Array) -> String:
	var line := "Your party stands in %s: %s." % [NAMES[current], DESCRIPTIONS[current]]
	if current != DIAMOND:
		return line
	var tank = tank_of(party)
	if tank == null:
		return "Your party stands in Diamond, but nobody here can step in: Diamond needs a Guardian or a Fighter."
	return "Your party stands in Diamond: %s takes 1 in 3 blows meant for the others." % tank.combatant_name


## The hero who takes a single blow meant for `target`, or `target`. `roll` is 0..1. A hero alone has nobody to step in.
static func who_takes(target, party: Array, roll: float):
	if current != DIAMOND or party.size() < 2 or roll >= TANK_STEPS_IN:
		return target
	var tank = tank_of(party)
	return tank if tank != null and tank.is_alive else target
