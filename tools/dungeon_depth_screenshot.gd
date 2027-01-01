extends SceneTree

const ShotGuard = preload("res://tools/shot_guard.gd")
## Loads a W1 depth-pass dungeon and renders every requested floor to tmp/screens/<id>_f<N>.png.
## Usage: --dungeon=res://src/maps/dungeons/FireDragonCave.gd --floors=1,2,3,4,5 [--vantage=10,7|10,12|...]
## [--text-size=2.0] [--near-sign=<text prefix>|...] (each floor stands beside the first sign matching any prefix). Needs xvfb-run.

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var dungeon_path := "res://src/maps/dungeons/FireDragonCave.gd"
	var floors: Array = [1]
	var vantages: Array = []
	var text_size := 1.0
	var near_signs: Array = []
	for a in args:
		if a.begins_with("--dungeon="):
			dungeon_path = a.get_slice("=", 1)
		elif a.begins_with("--floors="):
			floors.clear()
			for f in a.get_slice("=", 1).split(","):
				floors.append(int(f))
		elif a.begins_with("--text-size="):
			text_size = float(a.get_slice("=", 1))
		elif a.begins_with("--near-sign="):
			near_signs = Array(a.get_slice("=", 1).split("|"))
		elif a.begins_with("--vantage="):
			for v in a.get_slice("=", 1).split("|"):
				var parts := v.split(",")
				vantages.append(Vector2(float(parts[0]), float(parts[1])))
	# Autoloads are added AFTER the -s script's _init runs.
	await process_frame
	await process_frame
	root.get_node("GameState").set("text_size_scale", text_size)
	# The first-time Save Crystal tip covered the top of every shot, captions included.
	root.get_node("GameState").game_constants["tutorial_save_crystal"] = true
	var scene = load(dungeon_path).new()
	root.add_child(scene)
	for i in range(4):
		await process_frame
	# Keep a random encounter from stealing the shot (the Whispering Cave hangs here if a
	# battle fires mid-transition, since nothing in this script drives the battle UI).
	if scene.get("controller") != null:
		scene.controller.encounter_enabled = false
	DirAccess.make_dir_recursive_absolute("res://tmp/screens")
	var has_real_transition: bool = scene.has_method("_transition_to_floor")
	for idx in range(floors.size()):
		var target_floor: int = floors[idx]
		var vantage: Vector2 = vantages[idx] if idx < vantages.size() else Vector2(10, 7)
		if target_floor != scene.current_floor:
			if has_real_transition:
				# The real path -- rebuilds spawn_points, re-runs the puzzle/mechanics layers,
				# and repositions the player/camera the same way a live stair walk does. The
				# old hand-rolled regenerate skipped all of that, which is how a stale camera
				# (still smoothing toward the PREVIOUS floor's last position) read as a stale
				# floor even though the tilemap underneath was already correct.
				await scene._transition_to_floor(target_floor, "")
			else:
				scene.current_floor = target_floor
				scene.tile_map.clear()
				scene._generate_map_for_floor(target_floor)
				scene._update_floor_encounters(target_floor)
			if scene.get("controller") != null:
				scene.controller.encounter_enabled = false
		var stand: Vector2 = vantage * 32 + Vector2(16, 16)
		# Every floor tries each prefix: pairing them to floors by position made a one-floor shot look for the wrong sign, silently.
		var found := false
		for want in near_signs:
			for n in scene.transitions.get_children():
				if not found and str(want) != "" and n is Signpost and not n.is_queued_for_deletion() and (n as Signpost).sign_text.begins_with(str(want)):
					found = true
					stand = (n as Node2D).position + Vector2(32, 0)
					print("[SCREEN] standing beside '%s' at %s" % [want, str(Vector2i((n as Node2D).position / 32))])
		if not near_signs.is_empty() and not found:
			print("[SCREEN] floor %d has no sign starting with any of %s; shooting from the vantage" % [target_floor, str(near_signs)])
		for n in scene.transitions.get_children():
			if n is SavePoint:
				print("[SCREEN] floor %d crystal at %s" % [target_floor, str(Vector2i((n as Node2D).position / 32))])
		scene.player.teleport(stand)
		# Camera is a child of the player and smooths toward it (DragonCave/WhisperingCave both
		# set position_smoothing_enabled); without a snap here, a short frame wait can render
		# mid-pan, which is the other half of "sometimes renders a stale floor."
		if scene.get("camera") != null:
			scene.camera.reset_smoothing()
		for i in range(15):
			await process_frame
		var img := root.get_texture().get_image()
		var out := "res://tmp/screens/%s_f%d_ts%d.png" % [scene.cave_id, target_floor, int(round(text_size * 100))]
		ShotGuard.save_or_refuse(img, out)
		print("[SCREEN] wrote %s (%dx%d)" % [out, img.get_width(), img.get_height()])
	quit(3 if ShotGuard.refused > 0 else 0)
