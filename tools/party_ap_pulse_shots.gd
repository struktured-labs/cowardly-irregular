extends SceneTree

const ShotGuard = preload("res://tools/shot_guard.gd")
const UIM := preload("res://src/battle/BattleUIManager.gd")
const Fixture := preload("res://test/unit/helpers/battle_scene_fixture.gd")

const OUT := "res://tmp/ap-pulse"

var _fail: int = 0


func _init() -> void:
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs and "debug_log_enabled" in gs:
		gs.debug_log_enabled = false
	if gs and "reduce_flashes" in gs:
		gs.reduce_flashes = false
	var dbg = root.get_node_or_null("DebugLogOverlay")
	if dbg and dbg.has_method("set_enabled"):
		dbg.set_enabled(false)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))

	var names := ["Hero", "Mira", "Zack", "Vex"]
	var aps := [1, 2, 3, 4]
	var party: Array[Combatant] = []
	for i in names.size():
		var c := Combatant.new()
		c.initialize({
			"name": names[i],
			"max_hp": 150,
			"max_mp": 50,
			"attack": 20,
			"defense": 10,
			"magic": 10,
			"speed": 10,
		})
		c.current_hp = 150
		c.current_mp = 50
		c.current_ap = aps[i]
		root.add_child(c)
		party.append(c)

	var bm = root.get_node_or_null("BattleManager")
	if bm:
		bm.player_party.assign(party)

	var scene: Node = Fixture.build()
	scene.set_party(party)
	root.add_child(scene)
	for i in 8:
		await process_frame
	scene._ui_manager.update_character_status()
	for i in 6:
		await process_frame

	# Let the +4 pulse travel to a bright and a dim phase (3.6 Hz → half-cycle ~0.14s).
	await _shot("ramp_plus1_to_plus4_a")
	await create_timer(0.14, true, false, true).timeout
	await _shot("ramp_plus1_to_plus4_b")
	await create_timer(0.14, true, false, true).timeout
	await _shot("ramp_plus1_to_plus4_c")

	# Drop Vex off the cap so the pulse stops; others stay on the ramp.
	party[3].current_ap = 1
	scene._ui_manager.update_character_status()
	await process_frame
	await process_frame
	await _shot("vex_dropped_to_plus1_pulse_stopped")

	# Put Vex back at +4 and KO Mira (who is at +2) to show KO does not pulse / Vex still does.
	party[3].current_ap = 4
	party[1].is_alive = false
	party[1].current_hp = 0
	scene._ui_manager.update_character_status()
	await process_frame
	await process_frame
	await _shot("mira_ko_vex_still_maxed")

	print("[SHOT] done, %d failed; boxes=%d" % [_fail, scene._ui_manager._party_status_boxes.size()])
	for i in scene._ui_manager._party_status_boxes.size():
		var lab = UIM.party_ap_label(scene._ui_manager._party_status_boxes[i])
		print("[SHOT] member=%d ap_text=%s pulsing=%s" % [
			i, str(lab.text) if lab else "?", str(UIM.party_ap_pulse_active(lab))])
	quit(0 if _fail == 0 else 1)


func _shot(name: String) -> void:
	await process_frame
	var tex: ViewportTexture = root.get_viewport().get_texture()
	if tex == null:
		push_error("[SHOT] FAIL: no viewport texture for %s" % name)
		_fail += 1
		return
	var img: Image = tex.get_image()
	var full: String = "%s/%s.png" % [OUT, name]
	if not ShotGuard.save_or_refuse(img, full):
		_fail += 1
		return
	print("[SCREEN] wrote %s %dx%d" % [full, img.get_width(), img.get_height()])
	var crop := _crop_party_panel(img)
	if crop:
		var cpath := "%s/%s_panel.png" % [OUT, name]
		if ShotGuard.save_or_refuse(crop, cpath):
			print("[SCREEN] wrote %s %dx%d" % [cpath, crop.get_width(), crop.get_height()])
		else:
			_fail += 1


func _crop_party_panel(img: Image) -> Image:
	var panel := root.find_child("PartyStatusPanel", true, false) as Control
	if panel == null:
		push_error("[SHOT] FAIL: PartyStatusPanel not found")
		_fail += 1
		return null
	var r: Rect2 = panel.get_global_rect()
	var x := clampi(int(r.position.x) - 8, 0, img.get_width() - 1)
	var y := clampi(int(r.position.y) - 8, 0, img.get_height() - 1)
	var w := clampi(int(r.size.x) + 16, 1, img.get_width() - x)
	var h := clampi(int(r.size.y) + 16, 1, img.get_height() - y)
	return img.get_region(Rect2i(x, y, w, h))
