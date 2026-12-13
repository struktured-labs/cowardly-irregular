extends SceneTree

const ShotGuard = preload("res://tools/shot_guard.gd")
const CAVE := "res://src/maps/dungeons/WhisperingCave.gd"
const OUT_DIR := "res://tmp/screens/first_dungeon_loot"

## Offscreen shots of the first Whispering Cave gear chest and the once-only complaint beat.
## Wrapper: tools/first_dungeon_loot_shots.sh (xvfb, Dummy audio, sandboxed XDG).


func _init() -> void:
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(OUT_DIR)

	var scene = load(CAVE).new()
	root.add_child(scene)
	for i in range(8):
		await process_frame
	if scene.get("controller") != null:
		scene.controller.encounter_enabled = false

	var chest: Node = _find_chest(scene, "cave_f1")
	if chest == null:
		push_error("[SCREEN] cave_f1 chest was not placed")
		quit(2)
		return

	var cell := Vector2i(16, 14)
	if scene.get("player") != null:
		# Stand one tile west of the chest so the sprite and popup stay in frame.
		scene.player.teleport(Vector2(15, 14) * 32 + Vector2(16, 16))
	if scene.get("camera") != null:
		scene.camera.reset_smoothing()
	for i in range(15):
		await process_frame

	_save("01_closed_chest.png")

	if chest.has_method("interact") and scene.get("player") != null:
		chest.interact(scene.player)
	# Headless/xvfb can run far faster than 60 fps, so wait on timers, not frame counts.
	await create_timer(0.8).timeout
	_save("02_chest_open_loot.png")

	# Remaining 2.2s loot hold + letterbox + typewriter for the first ruled line.
	await create_timer(5.5).timeout
	_save("03_complaint_dialogue.png")

	quit(3 if ShotGuard.refused > 0 else 0)


func _find_chest(scene: Node, chest_id: String) -> Node:
	var transitions = scene.get("transitions")
	if transitions == null:
		return null
	for child in transitions.get_children():
		if "chest_id" in child and str(child.chest_id) == chest_id:
			return child
	return null


func _save(name: String) -> void:
	var img := root.get_texture().get_image()
	var out := "%s/%s" % [OUT_DIR, name]
	ShotGuard.save_or_refuse(img, out)
	print("[SCREEN] wrote %s (%dx%d)" % [out, img.get_width(), img.get_height()])
