extends SceneTree
## Single live BattleManager fight. Run through formation_replay.py for a fresh user directory.
## Level changes stats only. Keep the starter gear, abilities and bag of the original Glacius probe.
var ended := false
var won := false
var rounds := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var home := OS.get_environment("XDG_DATA_HOME")
	if args.size() != 5 or home.is_empty() or OS.get_environment("FORMATION_TRIAL_HOME") != home:
		printerr("Use tools/formation_replay.py")
		quit(2)
		return
	await process_frame
	await process_frame
	var gs := root.get_node("GameState")
	gs.llm_enabled = false
	root.get_node("LLMService").llm_enabled = false
	var bm := root.get_node("BattleManager")
	bm.turbo_mode = true
	var ab := root.get_node("AutobattleSystem")
	ab._test_disable_persistence = true
	var game = load("res://src/GameLoop.gd").new()
	root.add_child(game)
	await process_frame

	var trial_seed := int(args[0])
	var formation := int(args[1])
	var weather := args[2]
	var monster := args[3]
	var level := int(args[4])
	var db: Dictionary = root.get_node("EncounterSystem").monster_database
	if not db.has(monster):
		printerr("Unknown monster ", monster)
		quit(2)
		return

	# The first idle frames already rolled weather before the fight seed. Freeze the
	# world clock too, so a long fight cannot re-roll it or change day phase.
	gs.playtime_paused = true
	gs.set_day_phase(gs.DAY_PHASE_NEW_GAME)
	gs.set_weather(weather)
	seed(trial_seed)
	game._create_party()
	# Duplicate the typed party at runtime. A Combatant annotation in a -s script
	# compiles its JobSystem references before the autoloads exist.
	var heroes = game.party.duplicate()
	for hero in heroes:
		hero.reparent(root)
		hero.job_level = level
		hero.recalculate_stats()
		hero.current_hp = hero.max_hp
		hero.current_mp = hero.max_mp
		hero.current_ap = 0
		ab.set_autobattle_enabled(hero.rules_id(), true)
	var foe = game._combatant_for_headless(db[monster])
	foe.set_meta("monster_type", monster)
	if not foe.get_parent():
		root.add_child(foe)
	var foes = heroes.duplicate()
	foes.clear()
	foes.append(foe)
	BattleFormation.current = formation
	bm.battle_ended.connect(_finish)
	bm.round_ended.connect(func(_round): rounds += 1)
	seed(trial_seed)
	bm.start_battle(heroes, foes)
	while not ended:
		await process_frame
	if gs.get_weather() != weather or BattleFormation.current != formation:
		printerr("Trial conditions changed")
		quit(1)
		return
	var hp := []
	for hero in heroes:
		hp.append(hero.current_hp)
	print("[FORMATION] ", JSON.stringify({"won": won, "rounds": rounds, "hp": hp}))
	quit(0)


func _finish(victory: bool) -> void:
	won = victory
	ended = true
