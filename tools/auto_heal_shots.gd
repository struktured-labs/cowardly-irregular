extends SceneTree

## Stills for #525 Auto-Heal in the FIELD menu. The result is read in the menu's own info block (no toast).
## Scenarios (xvfb + opengl3, never a real display: run through tools/auto_heal_shots.sh):
##   --scenario=spells  a mid-game cleric with MP: Raise the fallen, Cure the hurt, Esuna the poisoned
##   --scenario=items   the cleric is OUT of MP: Resurgo Plume revives, Potions heal, an Antidote cures;
##                      Elixirs sit in the bag and are NEVER touched
## Writes auto_heal_<scenario>_before.png / _after.png under --out=res://tmp/<dir>.

func _init() -> void:
	var out_dir := "res://tmp/auto_heal_shots"
	var scenario := "spells"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.get_slice("=", 1)
		elif a.begins_with("--scenario="):
			scenario = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	await process_frame
	var js = root.get_node_or_null("JobSystem")
	var party: Array = []
	for spec in [["Bram", "fighter"], ["Sister Ilse", "cleric"], ["Nettle", "rogue"]]:
		var pc = load("res://src/battle/Combatant.gd").new()
		pc.combatant_name = spec[0]
		root.add_child(pc)
		if js != null and js.has_method("assign_job"):
			js.call("assign_job", pc, spec[1])
		party.append(pc)
	await process_frame
	var bram = party[0]
	var cleric = party[1]
	var nettle = party[2]
	cleric.magic = 60
	for id in ["cure", "raise", "esuna"]:
		if not cleric.knows_ability(id):
			cleric.learned_abilities.append(id)
	bram.current_hp = max(1, int(bram.max_hp * 0.35))
	bram.add_status("poison", 3)
	nettle.current_hp = 0
	nettle.is_alive = false
	if scenario == "items":
		cleric.current_mp = 0
		for pair in [["phoenix_down", 1], ["potion", 4], ["hi_potion", 1], ["antidote", 2], ["remedy", 1], ["elixir", 2], ["megalixir", 1]]:
			bram.inventory[pair[0]] = pair[1]
	else:
		cleric.current_mp = cleric.max_mp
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
	print("BEFORE ", _state(party), " bag=", bram.inventory)
	_shot("%s/auto_heal_%s_before.png" % [out_dir, scenario])
	menu._handle_menu_action("auto_heal")
	await create_timer(0.4).timeout
	print("AFTER  ", _state(party), " bag=", bram.inventory)
	print("READOUT ", menu._readout_lines)
	_shot("%s/auto_heal_%s_after.png" % [out_dir, scenario])
	quit(0)


func _state(party: Array) -> String:
	var s := ""
	for m in party:
		s += "%s %s%d/%d MP%d [%s]  " % [m.combatant_name, "" if m.is_alive else "KO ", m.current_hp, m.max_hp, m.current_mp, ",".join(m.status_effects)]
	return s


func _shot(path: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	print("SCREEN saved %s err=%d" % [path, img.save_png(path)])
