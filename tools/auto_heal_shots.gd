extends SceneTree

## Stills for #525 Auto-Heal: the field menu with the cursor on the Auto-Heal row and the party hurt (before),
## then the same menu after the row fires — refreshed HP bars and the toast naming who was healed and the MP spent.
## xvfb + opengl3, never on a real display: run through tools/auto_heal_shots.sh (sandboxed). --out=res://tmp/<dir>.

func _init() -> void:
	var out_dir := "res://tmp/auto_heal_shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	await process_frame
	var js = root.get_node_or_null("JobSystem")
	var party: Array = []
	var cast := [["Bram", "fighter"], ["Sister Ilse", "cleric"], ["Quill", "mage"], ["Nettle", "rogue"]]
	for spec in cast:
		var pc = load("res://src/battle/Combatant.gd").new()
		pc.combatant_name = spec[0]
		root.add_child(pc)
		if js != null and js.has_method("assign_job"):
			js.call("assign_job", pc, spec[1])
		party.append(pc)
	await process_frame
	var cleric = party[1]
	for id in ["cure", "cura"]:
		if not cleric.knows_ability(id):
			cleric.learned_abilities.append(id)
	cleric.current_mp = cleric.max_mp
	## --mid: a mid-game cleric (MAG 60) so the after-shot shows a full top-off, not level-1 trickles.
	if "--mid" in OS.get_cmdline_user_args():
		cleric.magic = 60
	## Hurt: Bram to 35%, Quill to 70%, Nettle to 90%; the cleric stays full.
	for pair in [[0, 0.35], [2, 0.70], [3, 0.90]]:
		var m = party[pair[0]]
		m.current_hp = max(1, int(m.max_hp * pair[1]))
	var menu = load("res://src/ui/OverworldMenu.gd").new()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(menu)
	menu.setup(party)
	for i in 4:
		await process_frame
	var row := 0
	for i in menu._menu_options.size():
		if str(menu._menu_options[i]["id"]) == "auto_heal":
			row = i
	menu.selected_index = row
	menu._update_selection()
	await process_frame
	await process_frame
	var before := "HP before: "
	for m in party:
		before += "%s %d/%d  " % [m.combatant_name, m.current_hp, m.max_hp]
	print(before, "| cleric MP %d/%d" % [cleric.current_mp, cleric.max_mp])
	_shot("%s/auto_heal_before%s.png" % [out_dir, _tag()])
	menu._handle_menu_action("auto_heal")
	## Let the toast finish fading in before the still.
	await create_timer(0.6).timeout
	var after := "HP after: "
	for m in party:
		after += "%s %d/%d  " % [m.combatant_name, m.current_hp, m.max_hp]
	print(after, "| cleric MP %d/%d" % [cleric.current_mp, cleric.max_mp])
	_shot("%s/auto_heal_after%s.png" % [out_dir, _tag()])
	quit(0)


func _shot(path: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	print("SCREEN saved %s err=%d" % [path, img.save_png(path)])


func _tag() -> String:
	return "_mid" if "--mid" in OS.get_cmdline_user_args() else "_lv1"
