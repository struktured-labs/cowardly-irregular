extends Node2D
class_name CompanionFollower
## The companion on the field: trails the player by one tile along the path the player actually walked.
## No collision, no input. A new one is made per exploration scene, so a map change starts him beside the player.

## Fallback / goblin cell size. His own sheet may be 32 or 48: load_sheet
## and _show_frame use cell_of(texture) so both grids work.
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

var follow_distance: float = OverworldPlayer.STEP_DISTANCE
var facing_row: int = ROW_DOWN
## True when the companion's own art was missing and the stand-in sheet is showing.
var using_fallback_sheet: bool = false
## Pixel size of one walk cell, taken from the loaded sheet (width / 4).
var _cell: int = CELL

var _scene: Node = null
var _player: Node2D = null
var _sprite: Sprite2D = null
## Player positions, oldest first; the last entry is where the player is now.
var _trail: Array[Vector2] = []
var _anim_time: float = 0.0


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
		tex = load_sheet(CompanionData.SPRITE_OVERWORLD_FALLBACK)
		using_fallback_sheet = tex != null
	_sprite.texture = tex
	_cell = cell_of(tex) if tex != null else CELL
	_show_frame(0)
	visible = false


## A square 4x4 walk sheet (cell = width / 4, so 32px and 48px both work), or null.
## A sheet that is not that grid is refused rather than mis-sliced.
static func cell_of(tex: Texture2D) -> int:
	if tex == null:
		return 0
	var w: int = tex.get_width()
	var h: int = tex.get_height()
	if w <= 0 or w != h or w % COLUMNS != 0:
		return 0
	return w / COLUMNS


static func load_sheet(path: String) -> Texture2D:
	if not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	if tex == null:
		return null
	var cell: int = cell_of(tex)
	if cell < 16:
		push_warning("[COMPANION] '%s' is %dx%d, not a 4x4 grid; refusing it" % [path, tex.get_width(), tex.get_height()])
		return null
	return tex


func _process(delta: float) -> void:
	if not _find_player():
		visible = false
		return
	visible = _player.visible and not _cutscene_is_playing()
	follow(_player.global_position, delta)


## Advances the trail to `player_pos` and moves him to the point one tile back along it.
func follow(player_pos: Vector2, delta: float) -> void:
	if _trail.is_empty() or _trail[-1].distance_to(player_pos) > SNAP_DISTANCE:
		snap_to(player_pos)
		return
	if _trail[-1].distance_to(player_pos) >= TRAIL_SPACING:
		_trail.append(player_pos)
	var target: Vector2 = _point_behind(player_pos)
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
	_sprite.region_rect = Rect2(column * _cell, facing_row * _cell, _cell, _cell)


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
	snap_to(_player.global_position)
	return true


func _cutscene_is_playing() -> bool:
	return InputLockManager != null and InputLockManager.has_lock(CUTSCENE_LOCK)
