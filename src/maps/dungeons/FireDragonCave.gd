extends DragonCave
class_name FireDragonCaveScene

## Infernal Grotto - Fire Dragon Pyrroth awaits on Floor 6 (struktured 2026-11-30 rebuild, cowir-main 29782; layout 2).
## Floors grow as they climb: 1-2 are 20x16, 3-4 are 28x20, 5 is 32x24, the caldera is 20x16 again.
## 1 lever shortcut · 2 small-key vault (K/G) · 3 the river: carry flame from the eternal brazier to the cold one and
## the lava crusts; the Big Key sits in a sealed vault here · 4 a timed gate (Y/W) and the lever that opens floor 3's
## vault · 5 two braziers bridge the lake by turns, and the great door (V) guards the way to the caldera.

func _init() -> void:
	cave_name = "Infernal Grotto"
	cave_id = "fire_dragon_cave"
	boss_id = "fire_dragon"
	boss_flag_key = "fire_dragon_defeated"
	boss_cutscene_id = "world1_pyrroth_intro"
	total_floors = 6
	layout_version = 2
	extra_save_floors = [3]
	overworld_exit_spawn = "fire_cave_entrance"

	floor_layouts = {
		1: [
			"MMMMMMMMMMMMMMMMMMMM",
			"MM.a.........a..M..M",
			"MM.....L..U.....M.TM",
			"MM..............M..M",
			"MM...............MMM",
			"MMM.MMMMllllMMMM.MMM",
			"MMM.MMMMllllMMMM.MMM",
			"MMM.MMMMllllMMMM.MMM",
			"MMM.MMMMllllMMMM.MMM",
			"MMM.MMMMMMMMMMMM.MMM",
			"MM..............H.MM",
			"MM.......S........MM",
			"MM...D............MM",
			"MM.......T........MM",
			"MMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMM",
		],
			2: [
				"MMMMMMMMMMMMMMMMMMMM",
				"MD................MM",
				"M.M.MMMMM.MMMMMMM.MM",
				"M.MKM.......M...M.MM",
				"M.MMM.MMMMM.M.M.M.MM",
				"M.....M...M...M.M.MM",
				"MMMMMMM.MMMGMMM.M.MM",
				"M..TM.......M.M.M.MM",
				"M.MMM.MMMMMMM.M.M.MM",
				"M...M.MT..M...M...MM",
				"MMM.M.MMM.M.M.MMMMMM",
				"M...M...M...M.....MM",
				"M.MMMMM.MMMMMMM.M.MM",
				"M...............MUMM",
				"MMMMMMMMMMMMMMMMMMMM",
				"MMMMMMMMMMMMMMMMMMMM",
			],
		3: [
			"MMMMMMMMMMMMMMMMMMMMMMMMMMMM",
			"MD.......MllMMMMMMMMMMMMMMMM",
			"M........MllMM......M.....MM",
			"M........MllMM.MMMM.M..E..MM",
			"M..M..M..MllMM.MMMMMM.....MM",
			"M........MllMM.MMMMMMMMMMMMM",
			"M.........ll......TMMMMMMMMM",
			"M.........ll.......MMMM...MM",
			"M.........ll...M...MNMM...MM",
			"M........Nll.........ll..TMM",
			"M.........ll...M...MMMM...MM",
			"M.........ll.......MMMM...MM",
			"M..M..M...ll.......MMMMMMMMM",
			"M........MllMMMM.MMMMMMMMMMM",
			"M........MllMMMM.MMMMMMMMMMM",
			"M..F.....MllMMMM.MMMMMMMMMMM",
			"M........MllMMMM.MMMMMMMMMMM",
			"M........MllMT...........UMM",
			"MMMMMMMMMMllMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMMMMMMMMMM",
		],
		4: [
			"MMMMMMMMMMMMMMMMMMMMMMMMMMMM",
			"MD.........................M",
			"MMMMMMMMMMMMMM.MMMMMMMMMMM.M",
			"MMMMMMMMMMM.......MMMMMMMM.M",
			"MMMMMMMMMMM......TMMMMMMMM.M",
			"MMMMMMMMMMMMMMMMMMMMMMMMMM.M",
			"MMMMMMMM...................M",
			"MMMMMMMM.MMMMMMMMMMMMMMMMMMM",
			"MMMMMMMM.MMMMMMMMMMMMMMMMMMM",
			"MMMMMMMM.MMMMMMMMMMMMMMMMMMM",
			"MMMMMMMM.MMMMMMMMMMMMMMMMMMM",
			"M....................MMMMMMM",
			"M.MMMMMMMMMM.MMMMMMM.MMMMMMM",
			"M.M....MMMMM.MMMMMMM.MMMMMMM",
			"M......MMMMM.MMMMMMMYMMMMMMM",
			"M.M....MMMMMTMMMMMMMWMMMMMMM",
			"M.M...TMMMMMMMMMMMMM.....UMM",
			"MLMMMMMMMMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMMMMMMMMMMMMMMMMMMMM",
		],
		5: [
			"MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM",
			"MMMMMMMMMM......U......MMMMMMMMM",
			"MMMMMMMMMM.............MMMMMMMMM",
			"MMMMMMMMMM.............MMMMMMMMM",
			"MMMMMMMMMMMMMMMMVMMMMMMMMMMMMMMM",
			"MT............................TM",
			"M..............................M",
			"M..............................M",
			"M..............................M",
			"MllllllllllllllllllllllllllllllM",
			"MllllllllllllllllllllllllllllllM",
			"MllllllllllllllllllllllllllllllM",
			"Mlllllllll.....N.......llllllllM",
			"Mlllllllll.T...........llllllllM",
			"MllllllllllllllllllllllllllllllM",
			"MllllllllllllllllllllllllllllllM",
			"MllllllllllllllllllllllllllllllM",
			"MMMMMMMMMMMMMMMNlMMMMMMMMMMMMMMM",
			"M..............................M",
			"M....F.........................M",
			"M..............................M",
			"M.D............................M",
			"M..............................M",
			"MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM",
		],
		6: [
			"MMMMMMMMMMMMMMMMMMMM",
			"M..................M",
			"M........B.........M",
			"M..................M",
			"M...lllll.llllll...M",
			"M...lllll.llllll...M",
			"M...lllll.llllll...M",
			"M...lllll.llllll...M",
			"M...lllll.llllll...M",
			"M...lllll.llllll...M",
			"M..................M",
			"M..................M",
			"M..T...............M",
			"M........D.........M",
			"M..................M",
			"MMMMMMMMMMMMMMMMMMMM",
		],
	}

	floor_spawn_points = {
		1: {"entrance": Vector2(10, 13)},
	}

	## Each floor re-levels its species ("@L<n>") toward the boss, so the cave is a fight and pays its level's EXP.
	floor_encounter_pools = {
		1: ["imp@L13", "skeleton@L13"],
		2: ["imp@L14", "skeleton@L14", "goblin@L14"],
		3: ["imp@L14", "goblin@L14"],
		4: ["imp@L15", "skeleton@L15", "goblin@L15"],
		5: ["imp@L16", "skeleton@L16", "goblin@L16"],
		6: [],
	}

	switch_effects = {
		"sw0": {"flip": [[16, 2]]},
		"sw1": {"trap": "encounter"},
		"sw2": {"floor": 3, "flip": [[20, 3]]},
	}
	## Floor 5's two cold braziers each lay one bridge; floor 3's crust whatever lava is within reach.
	brazier_effects = {
		"br3": {"crust": [[16, 11], [16, 10], [16, 9]]},
		"br4": {"crust": [[16, 17], [16, 16], [16, 15], [16, 14]]},
	}
	trap_chests = ["fire_dragon_cave_f2_c0"]
	forced_item_chests = {
		"fire_dragon_cave_f1_c0": "equipment:flame_sword",
		"fire_dragon_cave_f3_c0": "inferno_crystal",
		"fire_dragon_cave_f4_c0": "hi_ether",
		"fire_dragon_cave_f5_c0": "elixir",
	}


const _LORE := {
	1: [
		{"pos": Vector2(9, 1), "text": "Infernal Grotto. Mind the lava. It minds you back."},
		{"pos": Vector2(9, 11), "text": "A lever, conveniently unlabeled. What could possibly go wrong."},
	],
	2: [
		{"pos": Vector2(2, 1), "text": "The way on is locked. The key is somewhere in this maze."},
	],
	3: [
		{"pos": Vector2(2, 2), "text": "A river of lava. The brazier on the bank is cold. The one behind you is not."},
		{"pos": Vector2(18, 2), "text": "A sealed vault. No lever on this floor opens it."},
	],
	4: [
		{"pos": Vector2(2, 1), "text": "The plate opens the gate for a few seconds, no more. Run."},
		{"pos": Vector2(2, 11), "text": "This lever's chain runs down through the floor."},
	],
	5: [
		{"pos": Vector2(4, 21), "text": "Two braziers, one lake. A lit brazier lends its flame as well as the old one."},
		{"pos": Vector2(14, 6), "text": "The great door wants a great key. It was not on this floor."},
	],
	6: [
		{"pos": Vector2(9, 11), "text": "The Caldera. Pyrroth has been rehearsing his entrance for weeks."},
	],
}


func _setup_transitions_for_floor(floor_num: int) -> void:
	super._setup_transitions_for_floor(floor_num)
	for entry in (_LORE.get(floor_num, []) as Array):
		var sign := Signpost.new()
		sign.sign_text = str(entry["text"])
		sign.position = _sign_position(Vector2i(entry["pos"] as Vector2), floor_num)
		transitions.add_child(sign)


## Each W1 dragon cave has its own SoundManager routing arm; without
## this override they inherited "cave" and all four played the generic
## medieval dungeon bed.
## struktured 2026-11-30 (cowir-main 29782): an elite two levels under Pyrroth holds the last stair, past the great door.
const WARDEN_ID: String = "ember_warden"
const WARDEN_FLAG: String = "ember_warden_defeated"
var _warden_triggered: bool = false


## Grandfathered: a save that already beat Pyrroth is never walled off by a guard added later.
func _warden_defeated() -> bool:
	if GameState == null:
		return true
	var flags: Dictionary = GameState.game_constants.get("dungeon_flags", {})
	if bool(flags.get(boss_flag_key, false)) or bool(flags.get(WARDEN_FLAG, false)):
		return true
	return GameState.is_story_flag_set(WARDEN_FLAG)


func _on_stairs_up_entered(body: Node2D) -> void:
	if current_floor == total_floors - 1 and not _transitioning \
			and not _warden_triggered and not _warden_defeated():
		if body.has_method("set_can_move"):
			_trigger_warden_battle()
		return
	super._on_stairs_up_entered(body)


## Victory rides pending_boss_defeat: this scene is freed during the battle transition (same shape as the castle's Warden).
func _trigger_warden_battle() -> void:
	_warden_triggered = true
	controller.pause_exploration()
	GameState.pending_boss_defeat = {
		"story_flags": [WARDEN_FLAG],
		"constants": [],
		"dungeon_flag": WARDEN_FLAG,
	}
	battle_triggered.emit([WARDEN_ID])


func _get_music_area_id() -> String:
	return "fire_dragon_cave"


func _get_boss_intro_dialogue() -> Array:
	return [
		"The ground trembles. Magma bubbles through cracks in the stone.",
		"A dragon of molten rock rises from a pool of lava.",
		"",
		"Pyrroth: 'Oh. Another one.'",
		"Pyrroth: 'Tell me something.'",
		"Pyrroth: 'Are you actually PLAYING this game?'",
		"",
		"Hero: 'What do you mean?'",
		"",
		"Pyrroth: 'I mean... are YOU making the decisions?'",
		"Pyrroth: 'Or is it the autobattle script?'",
		"Pyrroth: 'Because if it's the script...'",
		"Pyrroth: '...then I'm not really fighting YOU, am I?'",
		"Pyrroth: 'I'm fighting a JSON file.'",
		"",
		"Hero: 'I wrote that JSON file!'",
		"",
		"Pyrroth: 'Did you though? Or did you copy it from a guide?'",
		"Pyrroth: *the temperature doubles*",
		"Pyrroth: 'Let's find out what happens when the script breaks.'",
	]


## embers in the rock
func _get_dungeon_ambient() -> Color:
	return Color(0.42, 0.26, 0.24)


func _get_ambient_fx_theme() -> String:
	return "lava"
