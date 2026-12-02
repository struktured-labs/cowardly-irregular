extends SceneTree

const ShotGuard = preload("res://tools/shot_guard.gd")
const MAPS := {
	"village": "res://src/maps/villages/HarmoniaVillage.tscn",
	"cave": "res://src/maps/dungeons/WhisperingCave.gd",
	"overworld": "res://src/exploration/OverworldScene.tscn",
}

## In-game frames of Prince Snary following the leader, walked in all four directions.
## Joins him in a private GameState (never saved), loads the live map, walks the leader down/left/right/up
## and saves the full frame for each, plus the follower's on-screen position for cropping.
## Wrapper: tools/snary_walk_shots.sh (xvfb, Dummy audio, sandboxed XDG).
## Args: --map=village|cave|overworld  --out=res://tmp/snary_walk/<tag>


func _init() -> void:
	var map := "village"
	var out_dir := "res://tmp/snary_walk"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			map = a.get_slice("=", 1)
		elif a.begins_with("--out="):
			out_dir = a.get_slice("=", 1)
	out_dir = ProjectSettings.globalize_path(out_dir)
	DirAccess.make_dir_recursive_absolute(out_dir)
	await process_frame
	await process_frame
	root.get_node("/root/GameState").join_companion()
	var src: String = MAPS[map]
	var scene: Node = (load(src) as PackedScene).instantiate() if src.ends_with(".tscn") else load(src).new()
	root.add_child(scene)
	for i in 12:
		await process_frame
	if scene.get("controller") != null:
		scene.controller.encounter_enabled = false
	var player: Node2D = scene.get("player")
	if player == null:
		print("[shot] REFUSED: no player in %s" % map)
		quit(2)
		return
	# Loaded at runtime: a bare CompanionFollower reference compiles it before the autoloads exist.
	var follower_script: GDScript = load("res://src/exploration/CompanionFollower.gd")
	follower_script.attach_if_joined(scene)
	var follower: Node = null
	for c in player.get_parent().get_children():
		if c.get_script() == follower_script:
			follower = c
	if follower == null:
		print("[shot] REFUSED: follower did not attach")
		quit(2)
		return
	var start: Vector2 = player.global_position
	var dirs := {"down": Vector2.DOWN, "left": Vector2.LEFT, "right": Vector2.RIGHT, "up": Vector2.UP}
	for name in ["down", "left", "right", "up"]:
		var d: Vector2 = dirs[name]
		player.teleport(start - d * 120.0)
		follower.snap_to(player.global_position)
		for i in 6:
			await process_frame
		# Walk 3px per frame for 40 frames, then freeze mid-stride for the shot.
		for i in 40:
			player.global_position += d * 3.0
			await process_frame
		for step in 4:
			player.global_position += d * 3.0
			await process_frame
			var pos: Vector2 = follower.get_global_transform_with_canvas().origin
			_save("%s/%s_%d.png" % [out_dir, name, step])
			print("[shot] POS %s_%d %d,%d" % [name, step, pos.x, pos.y])
	quit(3 if ShotGuard.refused > 0 else 0)


func _save(path: String) -> void:
	var img := root.get_texture().get_image()
	ShotGuard.save_or_refuse(img, path)
	print("[SCREEN] wrote %s (%dx%d)" % [path, img.get_width(), img.get_height()])
