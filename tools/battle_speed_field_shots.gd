extends SceneTree

## Stills of the field menu's Battle Speed row and the field shortcut toast, in the Cowir Pixel face.
## xvfb + opengl3, not --headless: run through tools/battle_speed_field_shots.sh (sandboxed).
## Optional --out=res://tmp/<dir>. Writes field_menu_battle_speed.png and field_speed_toast.png.

func _init() -> void:
	var out_dir := "res://tmp/battle_speed_field_shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs != null:
		gs.text_size_scale = 1.0
	var js = root.get_node_or_null("JobSystem")
	var pc = load("res://src/battle/Combatant.gd").new()
	pc.combatant_name = "Bram"
	root.add_child(pc)
	if js != null and js.has_method("assign_job"):
		js.call("assign_job", pc, "fighter")
	var party: Array = [pc]
	var BS = load("res://src/battle/BattleScene.gd")
	BS.set_battle_speed_index(2, false)  # 2x, so both stills read the same rung
	var m = load("res://src/ui/OverworldMenu.gd").new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(m)
	m.setup(party)
	for i in 4:
		await process_frame
	for i in m._menu_options.size():
		if str(m._menu_options[i].get("id", "")) == "battle_speed":
			m.selected_index = i
			break
	m._update_selection()
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var menu_path := "%s/field_menu_battle_speed.png" % out_dir
	print("SCREEN saved %s err=%d label=%s" % [menu_path, img.save_png(menu_path), m._battle_speed_row_label()])

	# Toast still: hide the menu so the banner is the subject, Cowir Pixel face.
	m.visible = false
	await process_frame
	var face: Font = UiFont.display()
	Toast.show(root, BS.field_speed_toast_text(), Toast.DEFAULT_COLOR, 8.0, face)
	for i in 24:
		await process_frame
	img = root.get_viewport().get_texture().get_image()
	var toast_path := "%s/field_speed_toast.png" % out_dir
	print("SCREEN saved %s err=%d text=%s" % [toast_path, img.save_png(toast_path), BS.field_speed_toast_text()])
	quit(0)
