extends SceneTree

const ShotGuard = preload("res://tools/shot_guard.gd")

## Every enemy AS THE BATTLE RENDERS IT: a real battle through GameLoop._start_battle_async, then a crop of each enemy's
## sprite with the flip the battle applied. This is the eyes-on half of the facing guard (struktured 2026-12-01: "specter
## facing wrong way in battle ... WHY DOES THIS KEEP HAPPENING") -- the GUT test pins the declaration, this shows the pixels.
##   tools/monster_facing_shots.sh [id ...]      (default: every monsters.json id, 3 to a battle)
## Args: --ids=a,b,c (one battle). A sheet that is not a spawnable monster (a phase face, a costume variant) is put on a
## goblin through the SAME code a boss face swap runs (_on_boss_face_changed), so its flip is the shipped decision.
## Writes tmp/facing_shots/<id>.png (crop, party side to the right) and prints "[FACING] id flip_h=<bool> frame_h=<n>".

const OUT := "res://tmp/facing_shots"
const CROP := Vector2i(300, 300)


func _init() -> void:
	var ids: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--ids="):
			ids = Array(a.get_slice("=", 1).split(",", false))
	await process_frame
	await process_frame
	var gs = root.get_node_or_null("GameState")
	if gs == null:
		print("[FACING] FAIL: no GameState")
		quit(1)
		return
	if "debug_log_enabled" in gs:
		gs.debug_log_enabled = false
	var hints = load("res://src/ui/TutorialHints.gd")
	for id in (hints.HINTS.keys() if hints and ("HINTS" in hints) else []):
		gs.game_constants["tutorial_" + str(id)] = true
	DirAccess.make_dir_recursive_absolute(OUT)
	var monsters: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
	var spawn: Array = []
	var swap: Array = []
	for id in ids:
		(spawn if monsters.has(id) else swap).append(id)
	var gl: Node = (load("res://src/GameLoop.tscn") as PackedScene).instantiate()
	root.add_child(gl)
	for i in 4:
		await process_frame
	if gl.has_method("_close_title_screen"):
		gl._close_title_screen()
	await process_frame
	gl._create_party()
	var roster: Array = spawn if spawn.size() > 0 else ["goblin"]
	await gl._start_battle_async(roster, true)
	var scene: Node = _find(root)
	if scene == null:
		print("[FACING] FAIL: no BattleScene")
		quit(1)
		return
	var bm = root.get_node("BattleManager")
	var deadline := Time.get_ticks_msec() + 30000
	while bm.enemy_party.size() < roster.size() and Time.get_ticks_msec() < deadline:
		await process_frame
	await create_timer(1.5, true, false, true).timeout
	_hide_overlays(root)
	var fails := 0
	var shots := 0
	for i in (roster.size() if spawn.size() > 0 else 0):
		if i >= scene.enemy_sprite_nodes.size():
			print("[FACING] FAIL: %s has no sprite node" % roster[i])
			fails += 1
			continue
		var r := await _shoot(scene, i, str(roster[i]))
		if r:
			shots += 1
		else:
			fails += 1
	# Sheets that are not monsters: wear each on enemy 0 exactly as a boss face swap does.
	for id in swap:
		var c = bm.enemy_party[0]
		scene._on_boss_face_changed(c, "facing_probe", {"sheet_id": id})
		await create_timer(0.6, true, false, true).timeout
		if await _shoot(scene, 0, str(id)):
			shots += 1
		else:
			fails += 1
	print("[FACING] done shots=%d failed=%d" % [shots, fails])
	quit(0 if fails == 0 and shots > 0 else 1)


func _shoot(scene: Node, idx: int, id: String) -> bool:
	var sprite := scene.enemy_sprite_nodes[idx] as AnimatedSprite2D
	if sprite == null or not is_instance_valid(sprite):
		return false
	sprite.play("idle")
	sprite.frame = 0
	sprite.pause()
	await create_timer(0.25, true, false, true).timeout
	var img := root.get_texture().get_image()
	var centre := sprite.get_global_transform_with_canvas().origin
	var c0 := Vector2i(int(centre.x) - CROP.x / 2, int(centre.y) - CROP.y / 2)
	c0.x = clampi(c0.x, 0, img.get_width() - CROP.x)
	c0.y = clampi(c0.y, 0, img.get_height() - CROP.y)
	var crop := img.get_region(Rect2i(c0, CROP))
	var h := 0
	var tex := sprite.sprite_frames.get_frame_texture(&"idle", 0)
	if tex:
		h = tex.get_height()
	print("[FACING] %s flip_h=%s frame_h=%d" % [id, str(sprite.flip_h), h])
	sprite.play("idle")
	return ShotGuard.save_or_refuse(crop, "%s/%s.png" % [OUT, id])


## The boss card, name tags and menus draw over the sprite; the crop is of the body.
func _hide_overlays(n: Node) -> void:
	for c in n.get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false
		_hide_overlays(c)


func _find(n: Node) -> Node:
	if n.get_script() and str(n.get_script().resource_path).ends_with("BattleScene.gd"):
		return n
	for c in n.get_children():
		var f := _find(c)
		if f:
			return f
	return null
