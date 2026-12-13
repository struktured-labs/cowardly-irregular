extends Node2D
class_name CompanionFollower
## The companion on the field: trails the player by one tile along the path the player actually walked.
## No collision, no input. A new one is made per exploration scene, so a map change starts him beside the player.

const CELL := 32
const COLUMNS := 4
const ROWS := 4
## Sheet rows, as OverworldPlayer and the overworld monster sheets order them.
const ROW_DOWN := 0
const ROW_LEFT := 1
const ROW_RIGHT := 2
const ROW_UP := 3
const WALK_FPS := 6.0
## A sample is dropped onto the trail once the player has moved this far from the last one.
const TRAIL_SPACING := 2.0
## One frame of movement longer than this is a warp (floor change, door), not a walk.
const SNAP_DISTANCE := OverworldPlayer.STEP_DISTANCE * 3.0
const CUTSCENE_LOCK := "cutscene"
## He counts as standing in front of the player once he is this far past him along the way the player is heading.
const AHEAD_MARGIN := 4.0
## How fast he walks back to the rear after a reversal, on top of the player's own speed so a dash cannot outrun him.
const RESLOT_SPEED := 300.0

var follow_distance: float = OverworldPlayer.STEP_DISTANCE
var facing_row: int = ROW_DOWN
## True when the companion's own art was missing and the stand-in sheet is showing.
var using_fallback_sheet: bool = false

var _scene: Node = null
var _player: Node2D = null
var _sprite: Sprite2D = null
## Player positions, oldest first; the last entry is where the player is now.
var _trail: Array[Vector2] = []
var _anim_time: float = 0.0
## The way the player last walked (unit vector, zero before any step); a standstill keeps it.
var _heading: Vector2 = Vector2.ZERO
var _player_last: Vector2 = Vector2.ZERO
## True while he is walking back to the rear after the player reversed over the path he was trailing.
var _reslotting: bool = false
## His copy on the Mode 7 player-overlay layer; the world sprite there is warped to a speck at his true spot, in front of the drawn player.
var _mode7_sprite: Sprite2D = null


## Puts a follower into `scene` when he is with the party; returns it, or null when he is not.
static func attach_if_joined(scene: Node) -> CompanionFollower:
	if scene == null or not is_instance_valid(scene) or GameState == null or not GameState.companion_joined():
		return null
	var existing: Node = scene.get_node_or_null("CompanionFollower")
	if existing is CompanionFollower:
		return existing
	var follower := CompanionFollower.new()
	follower.name = "CompanionFollower"
	follower._scene = scene
	scene.add_child(follower)
	return follower


func _ready() -> void:
	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.region_enabled = true
	add_child(_sprite)
	var tex: Texture2D = load_sheet(CompanionData.SPRITE_OVERWORLD)
	if tex == null:
		tex = load_sheet(CompanionData.overworld_fallback_sheet())
		using_fallback_sheet = tex != null
	_sprite.texture = tex
	_show_frame(0)
	visible = false


## A 4x4 sheet of 32px cells, or null. A sheet that is not that exact grid is refused rather than mis-sliced.
static func load_sheet(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	if tex == null:
		return null
	if tex.get_width() != CELL * COLUMNS or tex.get_height() != CELL * ROWS:
		push_warning("[COMPANION] '%s' is %dx%d, not a %dx%d grid of %dpx cells; refusing it" % [path, tex.get_width(), tex.get_height(), COLUMNS, ROWS, CELL])
		return null
	return tex


func _process(delta: float) -> void:
	if not _find_player():
		visible = false
		if _mode7_sprite != null and is_instance_valid(_mode7_sprite):
			_mode7_sprite.visible = false
		return
	visible = _player.visible and not _cutscene_is_playing()
	_stay_under_player()
	follow(_player.global_position, delta)
	_sync_mode7()


func _exit_tree() -> void:
	if _mode7_sprite != null and is_instance_valid(_mode7_sprite):
		_mode7_sprite.queue_free()
	_mode7_sprite = null


func _mode7_overlay() -> Mode7Overlay:
	if _scene == null or not is_instance_valid(_scene) or not ("_mode7" in _scene) or not Mode7Overlay.is_active:
		return null
	var overlay := _scene.get("_mode7") as Mode7Overlay
	if overlay == null or not is_instance_valid(overlay) or not overlay.enabled:
		return null
	return overlay


## Mode 7 draws the player as a screen overlay 140.6 px north of his true spot; he stands beside that, his world gap at the sprites' scale.
func _sync_mode7() -> void:
	var overlay := _mode7_overlay()
	var drawn: Sprite2D = overlay.get("_player_overlay_sprite") if overlay != null else null
	var layer: Node = overlay.get("_player_overlay_layer") if overlay != null else null
	if drawn == null or layer == null or not is_instance_valid(drawn) or drawn.texture == null:
		_sprite.visible = true
		if _mode7_sprite != null and is_instance_valid(_mode7_sprite):
			_mode7_sprite.visible = false
		return
	if _mode7_sprite == null or not is_instance_valid(_mode7_sprite):
		_mode7_sprite = Sprite2D.new()
		_mode7_sprite.name = "CompanionMode7"
		_mode7_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_mode7_sprite.region_enabled = true
		layer.add_child(_mode7_sprite)
	_sprite.visible = false
	_mode7_sprite.visible = visible
	_mode7_sprite.texture = _sprite.texture
	_mode7_sprite.region_rect = _sprite.region_rect
	_mode7_sprite.scale = drawn.scale
	var gap: Vector2 = (global_position - _player.global_position) * drawn.scale
	var feet: float = (drawn.texture.get_height() - CELL) * drawn.scale.y / 2.0
	_mode7_sprite.position = drawn.position + gap + Vector2(0.0, feet)
	## Below the player on screen is nearer the camera, so he draws over the player there and under him above.
	_mode7_sprite.z_index = drawn.z_index + (1 if gap.y > 0.0 else -1)


## Advances the trail to `player_pos` and moves him to the point one tile back along it. When the player has
## doubled back, that point is in front of the player, so he walks round to the rear instead (see _reslot).
func follow(player_pos: Vector2, delta: float) -> void:
	if _trail.is_empty() or _trail[-1].distance_to(player_pos) > SNAP_DISTANCE:
		snap_to(player_pos)
		return
	var player_speed: float = _player_last.distance_to(player_pos) / maxf(delta, 0.0001)
	_player_last = player_pos
	if _trail[-1].distance_to(player_pos) >= TRAIL_SPACING:
		_heading = (player_pos - _trail[-1]).normalized()
		_trail.append(player_pos)
	var target: Vector2
	if _reslotting:
		target = _reslot(player_pos, delta, player_speed)
	else:
		target = _point_behind(player_pos)
		if _is_ahead_of_player(target, player_pos):
			# A quick 180: the walked path now runs back through him to a point ahead of the player, and when the
			# player stops there he would stay parked in front. Leave the path and re-slot behind.
			_reslotting = true
			target = _reslot(player_pos, delta, player_speed)
	_move_to(target, delta)


## Walks him toward the rear slot (one tile behind the player's heading); once there he rejoins the trail.
func _reslot(player_pos: Vector2, delta: float, player_speed: float) -> Vector2:
	var rear: Vector2 = player_pos - _heading * follow_distance
	var reach: float = (RESLOT_SPEED + player_speed) * delta
	if global_position.distance_to(rear) <= reach:
		_reslotting = false
		_trail.clear()
		_trail.append(rear)
		_trail.append(player_pos)
		return rear
	return global_position.move_toward(_reslot_aim(player_pos, rear), reach)


## While he is in front, he heads for the player's side first; a straight line to the rear ran him through the player.
func _reslot_aim(player_pos: Vector2, rear: Vector2) -> Vector2:
	var from_player: Vector2 = global_position - player_pos
	if from_player.dot(_heading) <= AHEAD_MARGIN:
		return rear
	var side := Vector2(-_heading.y, _heading.x)
	if from_player.dot(side) < 0.0:
		side = -side
	return player_pos + side * follow_distance


func _is_ahead_of_player(point: Vector2, player_pos: Vector2) -> bool:
	return _heading != Vector2.ZERO and (point - player_pos).dot(_heading) > AHEAD_MARGIN


func _move_to(target: Vector2, delta: float) -> void:
	var step: Vector2 = target - global_position
	global_position = target
	if step.length() > 0.01:
		facing_row = row_for_step(step, facing_row)
		_anim_time += delta
		_show_frame(int(_anim_time * WALK_FPS) % COLUMNS)
	else:
		_anim_time = 0.0
		_show_frame(0)


## Drops the trail and stands him on the player: a new map, a floor change, a warp.
func snap_to(player_pos: Vector2) -> void:
	_trail.clear()
	_trail.append(player_pos)
	_player_last = player_pos
	_heading = Vector2.ZERO
	_reslotting = false
	global_position = player_pos
	_anim_time = 0.0
	_show_frame(0)


## The sheet row for a step, by its larger axis; a zero step keeps the row he already faces.
static func row_for_step(step: Vector2, current: int) -> int:
	if step.length() <= 0.01:
		return current
	if absf(step.x) > absf(step.y):
		return ROW_LEFT if step.x < 0.0 else ROW_RIGHT
	return ROW_UP if step.y < 0.0 else ROW_DOWN


## The point `follow_distance` back along the walked path. Until the path is that long he waits at its start.
func _point_behind(player_pos: Vector2) -> Vector2:
	var remaining: float = follow_distance
	var from: Vector2 = player_pos
	for i in range(_trail.size() - 1, -1, -1):
		var to: Vector2 = _trail[i]
		var seg: float = from.distance_to(to)
		if seg >= remaining and seg > 0.0:
			# Everything older than this segment is behind him now.
			if i > 0:
				_trail.assign(_trail.slice(i))
			return from.lerp(to, remaining / seg)
		remaining -= seg
		from = to
	return _trail[0]


func _show_frame(column: int) -> void:
	if _sprite == null:
		return
	_sprite.region_rect = Rect2(column * CELL, facing_row * CELL, CELL, CELL)


## The scene's live player; he re-parents beside it so the map's Y-sort treats them alike.
func _find_player() -> bool:
	if _player != null and is_instance_valid(_player):
		return true
	_player = null
	if _scene == null or not is_instance_valid(_scene) or not ("player" in _scene):
		return false
	var candidate: Variant = _scene.get("player")
	if not (candidate is Node2D) or not is_instance_valid(candidate):
		return false
	_player = candidate
	var beside: Node = _player.get_parent()
	if beside != null and beside != get_parent():
		reparent(beside, false)
	z_index = _player.z_index
	_stay_under_player()
	snap_to(_player.global_position)
	return true


## A Y-sort tie (a snap stands him on the player) is broken by tree order; just before the player, the player draws over him.
func _stay_under_player() -> void:
	var parent: Node = get_parent()
	if _player == null or parent == null or _player.get_parent() != parent:
		return
	var at: int = _player.get_index()
	if get_index() > at:
		parent.move_child(self, at)


func _cutscene_is_playing() -> bool:
	return InputLockManager != null and InputLockManager.has_lock(CUTSCENE_LOCK)
