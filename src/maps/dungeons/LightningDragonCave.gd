extends DragonCave
class_name LightningDragonCaveScene

## Stormspire Cavern — Lightning Dragon Voltharion awaits on Floor 5 (struktured 2026-09-06 depth pass; 2026-10-06
## maze pass; 2026-10-07 required-gate pass). Wide, short storm-lattice floors; one lever shortcut on floor 1,
## one wind-funnel portal. Floors 2-4 each gate the stairs down: floor 2 a conductor pylon powered by pushing a
## block onto it, floor 3 a small-key vault (K/G), floor 4 a lever (flip).

func _init() -> void:
	cave_name = "Stormspire Cavern"
	cave_id = "lightning_dragon_cave"
	boss_id = "lightning_dragon"
	boss_sign_name = "Voltharion"
	boss_flag_key = "lightning_dragon_defeated"
	boss_cutscene_id = "world1_voltharion_intro"
	total_floors = 5
	overworld_exit_spawn = "lightning_cave_entrance"

	floor_layouts = {
		1: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MM.c.........c..M..M",
			"MM.....L..U.....M.TM",
			"MM..............M..M",
			"MM..............MMMM",
			"MMM.MMMMMMMMMMMM.MMM",
			"MMM.MMMMMMMMMMMM.MMM",
			"MMM.MMMMMMMMMMMM.MMM",
			"MMM.MMMMMMMMMMMM.MMM",
			"MM.......S........MM",
			"MM................MM",
			"MM...D............MM",
			"MM.......T........MM",
			"MM................MM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
		2: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MD........M.......MM",
			"M.MMMMMMM.M.MMMMMMMM",
			"M.....M...M.......MM",
			"MXMMM.M.MMMMMMM.M.MM",
			"MJM...M.M.....M.M.MM",
			"MMM.MMM.M.MMM.M.M.MM",
			"M...M...M.M...M.M.MM",
			"M.MMM.MMM.M.MMMMM.MM",
			"M.M...MT..M...M...MM",
			"M.M.MMMMM.MMM.M.M.MM",
			"M.M.M.....M...M.M.MM",
			"M.M.M.MMMMM.M.M.M.MM",
			"M...O.MT........MUMM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
		3: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MD..............MTMM",
			"M.MMMMMMMMMMMMM.M.MM",
			"M...........MTM.M.MM",
			"MMMMMMMMM.M.M.M.M.MM",
			"M.........M.M...M.MM",
			"M.MMMMMMMMM.M.M.M.MM",
			"M.MK....M.....M...MM",
			"M.MMMMM.M.MMMMMMM.MM",
			"M.M.....M.M.....M.MM",
			"M.M.MMMMM.M.MMM.M.MM",
			"M.M.......M.M.M...MM",
			"M.MMMMMMMMM.M.MMMMMM",
			"M...........G....UMM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
		4: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MD..M.M...........MM",
			"M.M.M.M.MMMMMMMMM.MM",
			"M.M.M...M.....M...MM",
			"M.M.MMMMM.MMM.M.MMMM",
			"M.M.......MTM.M...MM",
			"M.MMMMM.MMM.M.M.M.MM",
			"M....LM.....M.M.M.MM",
			"MMM.MMM.M.MMM.MMM.MM",
			"M.M.....M.....M...MM",
			"M.MMMMMMMMMMMMM.M.MM",
			"M...M...M.....M.M.MM",
			"MMM.M.M.MMM.M.M.M.MM",
			"MT....M.....M...MUMM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
		5: [
			"MMMMMMMMMMMMMMMMMMMM",
			"M..................M",
			"M........B.........M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M..................M",
			"M...T..............M",
			"M........D.........M",
			"M..................M",
			"MMMMMMMMMMMMMMMMMMMM",
		],
	}

	floor_traps = {
		3: [{"kind": "dart", "cells": [[4, 1], [5, 1], [6, 1], [7, 1], [8, 1]]}, {"kind": "spikes", "cells": [[17, 8], [17, 9]]}],
	}

	floor_spawn_points = {
		1: {"entrance": Vector2(10, 11)},
	}

	## Each floor re-levels its species ("@L<n>") toward the boss, so the cave is a fight and pays its level's EXP.
	floor_encounter_pools = {
		1: ["goblin@L16", "bat@L16", "skeleton@L16"],
		2: ["goblin@L17", "bat@L17", "skeleton@L17"],
		3: ["goblin@L17", "bat@L17"],
		4: ["goblin@L18", "bat@L18", "skeleton@L18"],
		5: [],
	}

	switch_effects = {
		"sw0": {"flip": [[16, 2]]},
		"sw1": {"trap": "encounter"},
		"sw2": {"flip": [[1, 8]]},
	}
	forced_item_chests = {
		"lightning_dragon_cave_f1_c0": "equipment:thunder_rod",
		"lightning_dragon_cave_f2_c0": "energy_drink",
		"lightning_dragon_cave_f4_c0": "equipment:power_ring",
	}


const _LORE := {
	1: [
		{"pos": Vector2(9, 1), "text": "Stormspire Cavern. The lever hums. So does everything else, unfortunately."},
	],
	2: [
		{"pos": Vector2(2, 1), "text": "The pylon needs weight on it. There's a block for that."},
	],
	3: [
		{"pos": Vector2(2, 1), "text": "The way on is locked. The key is somewhere on this floor, probably holding a charge."},
	],
	4: [
		{"pos": Vector2(2, 1), "text": "A lever. It sparks when you look at it. It sparks when you don't, too."},
	],
	5: [
		{"pos": Vector2(9, 11), "text": "Spire Summit. Voltharion has been counting the milliseconds until you arrived."},
	],
}


func _setup_transitions_for_floor(floor_num: int) -> void:
	super._setup_transitions_for_floor(floor_num)
	for entry in (_LORE.get(floor_num, []) as Array):
		var sign := Signpost.new()
		sign.sign_text = str(entry["text"])
		sign.position = _signpost_position(Vector2i(entry["pos"] as Vector2), floor_num, sign.sign_text)
		transitions.add_child(sign)


## Each W1 dragon cave has its own SoundManager routing arm; without
## this override they inherited "cave" and all four played the generic
## medieval dungeon bed.
func _get_music_area_id() -> String:
	return "lightning_dragon_cave"


func _get_boss_intro_dialogue() -> Array:
	return [
		"Static fills the air. Your hair stands on end.",
		"Lightning arcs between stalactites like a tesla coil.",
		"",
		"Voltharion: 'FINALLYFINALLYFINALLYFINALLY!!!'",
		"Voltharion: 'Do you KNOW how BORING it is waiting?!'",
		"Voltharion: 'I've been counting milliseconds!'",
		"Voltharion: '847,293,461 of them! Give or take!'",
		"",
		"Hero: 'Slow down, I can barely--'",
		"",
		"Voltharion: 'SLOW?! SLOW IS FOR CPUS WITH THERMAL THROTTLING!'",
		"Voltharion: 'I run at CLOCK SPEED baby!'",
		"Voltharion: 'Speaking of which--'",
		"Voltharion: 'Your turn timer starts NOW!'",
		"Voltharion: 'Actually it started 3 lines ago!'",
		"Voltharion: 'YOU'RE ALREADY BEHIND!'",
		"Voltharion: *crackles with barely contained energy*",
	]


## storm-violet
func _get_dungeon_ambient() -> Color:
	return Color(0.32, 0.30, 0.46)


func _get_ambient_fx_theme() -> String:
	return "storm"
