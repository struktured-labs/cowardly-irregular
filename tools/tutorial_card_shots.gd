extends SceneTree

## Headless before/after shots of the two demo tutorial-card bugs.
## Writes tmp/demo_polish/<tag>_battle_controls.png and <tag>_game_over.png.
## Pass "before" or "after" as the first user arg (default: after).
## before = visual Round 1 header is drawn but NOT reserved (play-copy behaviour).
## after  = header is reserved and Game Over raises the hint, matching this lane.

const OUT := "res://tmp/demo_polish"


func _init() -> void:
	await process_frame
	await process_frame
	var args := OS.get_cmdline_user_args()
	var tag: String = args[0] if args.size() > 0 else "after"
	var gs = root.get_node_or_null("GameState")
	if gs and "debug_log_enabled" in gs:
		gs.debug_log_enabled = false
	var dbg = root.get_node_or_null("DebugLogOverlay")
	if dbg and dbg.has_method("set_enabled"):
		dbg.set_enabled(false)
	DirAccess.make_dir_recursive_absolute(OUT)
	if gs:
		gs.game_constants.erase("tutorial_first_battle")
		gs.game_constants.erase("tutorial_autobattle_toggle")
	TutorialHint._shown_hints.erase("first_battle")
	TutorialHint._shown_hints.erase("autobattle_toggle")

	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	host.size = Vector2(1280, 720)
	root.add_child(host)

	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.12, 1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.size = Vector2(1280, 720)
	host.add_child(bg)

	var header := PanelContainer.new()
	header.position = Vector2(440, 10)
	header.size = Vector2(400, 40)
	var hs := StyleBoxFlat.new()
	hs.bg_color = Color(0.08, 0.08, 0.14, 0.95)
	hs.border_color = Color(0.45, 0.4, 0.6, 0.9)
	hs.set_border_width_all(1)
	header.add_theme_stylebox_override("panel", hs)
	var hl := Label.new()
	hl.text = "Round 1 - EXECUTE"
	hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hl.add_theme_font_size_override("font_size", 16)
	header.add_child(hl)
	host.add_child(header)
	if tag != "before":
		var reserve := _HeaderReserve.new()
		reserve.target = header
		host.add_child(reserve)
		reserve.add_to_group(OverworldMinimap.HUD_GROUP)

	var hint := TutorialHint.new()
	host.add_child(hint)
	hint.show_hint("first_battle", "Battle Controls", TutorialHints.resolve_tokens(TutorialHints.HINTS["first_battle"]["body"]))
	for i in 6:
		await process_frame
	await _save("%s/%s_battle_controls.png" % [OUT, tag])
	print("[SHOT] battle_controls layer=%d panel=%s header=%s overlap=%s" % [
		hint.layer, str(hint.panel_rect()), str(Rect2(header.position, header.size)),
		str(hint.panel_rect().intersects(Rect2(header.position, header.size)))])
	hint.queue_free()
	await process_frame

	if gs:
		gs.game_constants.erase("tutorial_autobattle_toggle")
	TutorialHint._shown_hints.erase("autobattle_toggle")
	var go := GameOverScreen.new()
	host.add_child(go)
	go.show_game_over(false)
	await process_frame
	var hint2 := TutorialHint.new()
	host.add_child(hint2)
	hint2.show_hint("autobattle_toggle", "Toggle Autobattle", TutorialHints.resolve_tokens(TutorialHints.HINTS["autobattle_toggle"]["body"]))
	for i in 6:
		await process_frame
	var reserved := go.reserved_rect() if go.has_method("reserved_rect") else Rect2()
	await _save("%s/%s_game_over.png" % [OUT, tag])
	print("[SHOT] game_over hint_layer=%d go_layer=%d panel=%s reserved=%s overlap=%s" % [
		hint2.layer, go.layer, str(hint2.panel_rect()), str(reserved),
		str(hint2.panel_rect().intersects(reserved) if reserved.has_area() else "n/a")])
	print("[SHOT] done tag=%s" % tag)
	quit(0)


func _save(path: String) -> void:
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)
	print("[SHOT] SCREEN %s %dx%d" % [path, img.get_width(), img.get_height()])


class _HeaderReserve extends Node:
	var target: Control
	func reserved_rect() -> Rect2:
		if target == null or not is_instance_valid(target) or not target.is_visible_in_tree():
			return Rect2()
		return target.get_global_rect()
