extends SceneTree

## Frames of the World 1 ending's scenes, played by the real director on the map each belongs to. Run through tools/farewell_shots.sh [scene ids...].

const MAPS := {
	"world1_warden_defeat": "maps/villages/SandriftVillage", "world1_tempo_defeat": "maps/villages/EldertreeVillage",
	"world1_arbiter_defeat": "maps/villages/GrimhollowVillage", "world1_curator_defeat": "maps/villages/IronhavenVillage",
	"world1_fragment_warden": "maps/villages/SandriftVillage", "world1_chapter9": "maps/dungeons/CastleHarmonia",
	"world1_rat_king_defeat": "maps/dungeons/WhisperingCave", "world1_pyrroth_intro": "maps/dungeons/FireDragonCave",
	"world1_glacius_intro": "maps/dungeons/IceDragonCave", "world1_frosthold_npcs": "maps/villages/FrostholdVillage",
	"world1_sandrift_npcs": "maps/villages/SandriftVillage", "world1_curator_encounter": "maps/villages/IronhavenVillage",
	"world1_companion_join": "maps/dungeons/FireDragonCave", "world1_chat_companion_loyal": "maps/villages/HarmoniaVillage", "world1_chat_companion_stitches": "maps/villages/HarmoniaVillage",
	"world1_warden_encounter": "maps/villages/SandriftVillage", "world1_tempo_encounter": "maps/villages/EldertreeVillage",
	"world1_throne_room_approach": "maps/dungeons/CastleHarmonia", "world1_mordaine_defeat": "maps/dungeons/CastleHarmonia",
	"world1_spotlight_fighter_ch2": "maps/dungeons/WhisperingCave", "world1_spotlight_mage_ch3": "maps/dungeons/WhisperingCave",
	"world1_transition": "exploration/SuburbanOverworld",
	"world1_umbraxis_intro": "maps/dungeons/ShadowDragonCave", "world1_rat_king_intro": "maps/dungeons/WhisperingCave",
	"world1_harmonia_after_cave": "maps/villages/HarmoniaVillage",
	"world1_voltharion_intro": "maps/dungeons/LightningDragonCave", "world1_cartographer_wraith_intro": "maps/dungeons/ContrarianDepths",
	"world1_chapter7": "maps/villages/HarmoniaVillage",
	"world1_mordaine_watch_road": "exploration/OverworldScene",
	"event_chat_cave_stair_trope": "maps/dungeons/WhisperingCave", "event_chat_first_dungeon_loot": "maps/dungeons/WhisperingCave",
	"world2_prologue": "exploration/SuburbanOverworld", "demo_end": "exploration/SuburbanOverworld"}
## Where the hero stands when an in-place scene starts: [cave floor, cell].
const HERO := {"event_chat_cave_stair_trope": [4, Vector2i(6, 9)], "event_chat_first_dungeon_loot": [1, Vector2i(15, 14)]}
const SHOTS := 90


func _init() -> void:
	var out := ProjectSettings.globalize_path("res://tmp/farewell_shots")
	DirAccess.make_dir_recursive_absolute(out)
	var asked := OS.get_cmdline_user_args()
	create_timer(900.0).timeout.connect(func(): print("[shot] out of time"); quit(1))
	await process_frame
	await process_frame
	for id in asked:
		if not MAPS.has(id):
			print("[shot] ERROR: no map is named for %s, add it to MAPS" % id)
			quit(1)
			return
	var gs := root.get_node("GameState")
	if OS.get_environment("SHOT_TEXT_SIZE") != "":
		gs.text_size_scale = float(OS.get_environment("SHOT_TEXT_SIZE"))
	for id in MAPS:
		if not asked.is_empty() and not id in asked:
			continue
		gs.current_world = 2 if str(MAPS[id]).contains("Suburban") else 1
		if HERO.has(id):
			gs.game_constants["whispering_cave_floor"] = HERO[id][0]
		var v: Node = load("res://src/%s.gd" % MAPS[id]).new()
		root.add_child(v)
		current_scene = v
		if HERO.has(id):
			v._transitioning = true  # or the stair they are put on takes them to the next floor
			v.player.teleport((Vector2(HERO[id][1]) + Vector2(0.5, 0.5)) * v.TILE_SIZE)
		for _i in 30:
			await process_frame
		var d = load("res://src/cutscene/CutsceneDirector.gd").new()
		root.add_child(d)
		await process_frame
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/%s.json" % id))
		data["steps"] = data["steps"].filter(func(s): return not s.get("type") in ["set_flag", "battle"])
		var over := [false]
		d.cutscene_finished.connect(func(_id): over[0] = true)
		d.play_cutscene_from_data("shot_%s" % id, data)
		for shot in SHOTS:
			await _wait_and_watch_a_zoom(d, "%s/%s" % [out, id])
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out, id, shot])
			if over[0]:
				break
			await process_frame
			await process_frame  # the save's long frame must be over: a held confirm runs it at four times the speed, and a whole fall went by unseen
			for down in [true, false]:
				var e := InputEventAction.new()
				e.action = "ui_accept"
				e.pressed = down
				Input.parse_input_event(e)
				await process_frame
		print("[shot] SCREEN %s: over=%s" % [id, over[0]])
		d.queue_free()
		v.queue_free()
		await process_frame
	print("[shot] done")
	quit(0)


## The 1.5 s between two shots; while the painting comes nearer, a figure is on the move or a speaker bobs, a frame every 0.03 s or so as well (<id>_zoom_<scale>.png, <id>_move_<ms>.png), so a shimmer or a fall can be seen.
func _wait_and_watch_a_zoom(d: Node, stem: String) -> void:
	var began := Time.get_ticks_msec()
	var zoom := 1.0
	var stood := {}
	var caught := {}  # written after the wait: a save takes long enough to miss half a fall
	while Time.get_ticks_msec() - began < 1500:
		await create_timer(0.03).timeout
		var zoom_now: float = d._background_texture.scale.x
		if zoom_now > 1.0 and zoom_now != zoom:
			caught["%s_zoom_%04d.png" % [stem, int(zoom_now * 1000.0)]] = _picture()
		zoom = zoom_now
		var moved := false
		for id in d._props:
			if not is_instance_valid(d._props[id]):
				continue
			var at: Vector2 = d._props[id].position
			moved = moved or (stood.has(id) and stood[id] != at)
			stood[id] = at
		for who in d._actors.values():
			moved = moved or (is_instance_valid(who) and who._bob_tween != null and who._bob_tween.is_valid())
		if moved:
			caught["%s_move_%08d.png" % [stem, Time.get_ticks_msec()]] = _picture()
	for path in caught:
		caught[path].save_png(path)


func _picture() -> Image:
	return root.get_viewport().get_texture().get_image()
