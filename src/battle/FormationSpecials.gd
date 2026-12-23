extends RefCounted
class_name FormationSpecials

## Formation Specials by party job composition. BattleManager bills them, so they live outside BattleCommandMenu, which would bring the battle UI into boot.
const FORMATIONS = [
	{
		"id": "four_heroes",
		"name": "Four Heroes",
		"tooltip": "Classic party — balanced strike + party heal 25% (2 AP each)",
		"required_jobs": ["fighter", "cleric", "mage", "rogue"],
		"min_members": 4,
		"ap_cost": 2,
	},
	{
		"id": "arcane_tempest",
		"name": "Arcane Tempest",
		"tooltip": "Triple casters — massive AoE magic ignoring resistances (3 AP each)",
		"required_jobs": ["mage", "cleric", "bard"],
		"min_members": 3,
		"ap_cost": 3,
	},
	{
		"id": "blade_storm",
		"name": "Blade Storm",
		"tooltip": "Speed blitz — multi-hit physical, each hit can crit (2 AP each)",
		"required_jobs": ["fighter", "rogue", "ninja"],
		"min_members": 3,
		"ap_cost": 2,
	},
	{
		"id": "iron_wall",
		"name": "Iron Wall",
		"tooltip": "Fortress — party-wide DEF+50% buff (3 turns) + crushing AoE (2 AP each)",
		"required_jobs": ["fighter", "guardian", "cleric"],
		"min_members": 3,
		"ap_cost": 2,
	},
	{
		"id": "shadow_strike",
		"name": "Shadow Strike",
		"tooltip": "Ambush — 2x damage vs full-HP targets (2 AP each)",
		"required_jobs": ["rogue", "ninja"],
		"min_members": 2,
		"ap_cost": 2,
	},
	{
		"id": "chaos_theory",
		"name": "Chaos Theory",
		"tooltip": "Wild card — random massive effect, could backfire! (3 AP each)",
		"required_jobs": ["speculator", "bard"],
		"min_members": 2,
		"ap_cost": 3,
	},
]
