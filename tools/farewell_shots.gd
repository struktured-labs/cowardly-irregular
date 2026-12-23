extends SceneTree

## Frames of the four Masterite farewells, played by the real director on the real village. Run through tools/farewell_shots.sh.

const VILLAGES := {"warden": "Sandrift", "tempo": "Eldertree", "arbiter": "Grimhollow", "curator": "Ironhaven"}


func _init() -> void:
	var out := ProjectSettings.globalize_path("res://tmp/farewell_shots")
	DirAccess.make_dir_recursive_absolute(out)
	create_timer(150.0).timeout.connect(func(): print("[shot] out of time"); quit(1))
	await process_frame
	await process_frame
	for arch in VILLAGES:
		var v: Node = load("res://src/maps/villages/%sVillage.gd" % VILLAGES[arch]).new()
		root.add_child(v)
		current_scene = v
		for _i in 20:
			await process_frame
		var d = load("res://src/cutscene/CutsceneDirector.gd").new()
		root.add_child(d)
		await process_frame
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cutscenes/world1_%s_defeat.json" % arch))
		data["steps"] = data["steps"].filter(func(s): return s.get("type") != "set_flag")
		d.play_cutscene_from_data("shot_%s" % arch, data)
		for shot in 14:
			await create_timer(1.6).timeout
			root.get_viewport().get_texture().get_image().save_png("%s/%s_%02d.png" % [out, arch, shot])
			for down in [true, false]:
				var e := InputEventAction.new()
				e.action = "ui_accept"
				e.pressed = down
				Input.parse_input_event(e)
				await process_frame
		d.queue_free()
		v.queue_free()
		await process_frame
	print("[shot] done")
	quit(0)
