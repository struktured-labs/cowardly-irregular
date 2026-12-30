extends Node
class_name Mode7Overlay

var enabled: bool = true
var player_display_size: float = 120.0  # Scaled down from 160 — less oversized on Mode 7
var player_screen_pos: Vector2 = Vector2(640, 540)

var horizon: float = 0.0
## Playtest tuning (2026-07-01, per cowir-overworld msg 2008): the
## visual/collision mismatch on mountain edges is a fundamental
## Mode 7 property — log() depth compression means no fixed collision
## margin matches at all distances. Option-1 fix: raise near_scale +
## lower default curvature so foreshortening is less aggressive and
## visual/physics parity is closer. Reversible if playtest wants the
## old feel back.
var near_scale: float = 0.55  # was 0.45 — less horizontal compression
var ground_y: float = 0.52
var curvature: float = 0.003  # 2026-07-14 — less warp at player
var fog_color: Color = Color(0.50, 0.60, 0.78, 1.0)
# was hardcoded at shader's 0.7 max; 0.45 default per playtest — per-world preset can override
var fog_strength: float = 0.45
## Sky-side horizon-band height (0.02–0.6), decoupled from near_scale. The band
## used to be near_scale tall (~55% of screen) = an opaque blue slab; 0.18 is a
## slim atmospheric strip. Playtest 2026-07-05 (struktured). Per-world overridable.
var horizon_band: float = 0.18
var sky_top: Color = Color(0.25, 0.35, 0.65, 1.0)
var sky_bottom: Color = Color(0.55, 0.65, 0.85, 1.0)
var scanline_intensity: float = 0.0
var dissolve_progress: float = 0.0
var cloud_density: float = 0.0
var cloud_color: Color = Color(1.0, 1.0, 1.0, 1.0)
## Android TV GPUs (Mali-G52) pay for the sky noise on every frame, so clouds are off there; Mode 7 itself stays on.
var low_end_device: bool = OS.has_feature("android")
var _cloud_time: float = 0.0

## Day/night tint for the Mode 7 view. Cycling worlds read GameState.day_phase (the dial,
## the village lamps, and the battle backdrop). A private 5-minute phase used to restart
## at noon every time the map was built, so night did not survive a battle, an inn, or a load.
## day_night_enabled = false keeps a preset fixed_tint (W3 amber, W5 terminal blue).
var day_night_enabled: bool = true
var _fixed_tint: Color = Color.WHITE  # For worlds with fixed time (empty = cycle)

## Per-world Mode 7 visual presets — the shader evolution IS the narrative.
## W1 classic SNES → W5 wireframe/data → W6 shader dissolves entirely.
const WORLD_PRESETS: Dictionary = {
	"medieval": {
		"curvature": 0.003,  # 2026-07-14 — mountain-edge parity tuning
		"fog_color": Color(0.50, 0.60, 0.78),
		"fog_strength": 0.35,  # clear open sky
		"sky_top": Color(0.25, 0.35, 0.65),
		"sky_bottom": Color(0.55, 0.65, 0.85),
		"cloud_density": 0.7,  # Fluffy cumulus clouds
		"cloud_color": Color(1.0, 1.0, 1.0),
	},
	"suburban": {
		"curvature": 0.005,
		"fog_color": Color(0.72, 0.75, 0.80),
		"fog_strength": 0.45,  # muggy sprawl
		"sky_top": Color(0.45, 0.55, 0.75),
		"sky_bottom": Color(0.70, 0.78, 0.90),
		"cloud_density": 0.4,  # Light suburban haze clouds
		"cloud_color": Color(0.95, 0.95, 0.98),
	},
	"steampunk": {
		"curvature": 0.02,
		"fog_color": Color(0.60, 0.45, 0.25),
		"fog_strength": 0.55,  # amber smog rolls in
		"sky_top": Color(0.35, 0.25, 0.15),
		"sky_bottom": Color(0.55, 0.45, 0.30),
		"cloud_density": 0.6,
		"cloud_color": Color(0.75, 0.65, 0.50),
		"fixed_tint": Color(1.0, 0.85, 0.65),  # Always dusk — amber lamplight
	},
	"industrial": {
		"curvature": 0.0,
		"fog_color": Color(0.42, 0.40, 0.38),
		"fog_strength": 0.6,  # choking factory smog
		"sky_top": Color(0.28, 0.27, 0.26),
		"sky_bottom": Color(0.38, 0.37, 0.36),
		"cloud_density": 0.8,  # Thick industrial smog
		"cloud_color": Color(0.50, 0.48, 0.45),
	},
	"digital": {
		"curvature": 0.005,
		"fog_color": Color(0.02, 0.40, 0.70),
		"fog_strength": 0.25,  # crisp code — no atmosphere to speak of
		"sky_top": Color(0.0, 0.05, 0.12),
		"sky_bottom": Color(0.0, 0.15, 0.30),
		"scanline_intensity": 0.3,
		"day_night_enabled": false,  # Always night — terminal glow
		"fixed_tint": Color(0.7, 0.8, 1.0),
	},
	# "abstract" intentionally omitted — W6 disables Mode 7 entirely
}

## Off-map fill reaches past the widest half-view so nothing beyond the ColorRect is ever sampled.
const VOID_MARGIN: int = 1600


## Colour outside the map rect: the horizon band's own lower edge, so the world dissolves into its sky instead of ending at a slab.
static func void_color(world_id: String) -> Color:
	var sky := Color(0.55, 0.65, 0.85)
	var fog := Color(0.50, 0.60, 0.78)
	var strength := 0.45
	if not WORLD_PRESETS.has(world_id):
		# Silent here meant a typo'd or new world got medieval blue and looked deliberate; apply_preset already warns.
		push_warning("[MODE7] No preset for world '%s'; off-map fill falls back to medieval" % world_id)
		return sky.lerp(fog, strength)
	if WORLD_PRESETS.has(world_id):
		var preset: Dictionary = WORLD_PRESETS[world_id]
		if preset.has("void_color"):
			return preset["void_color"]
		sky = preset.get("sky_bottom", sky)
		fog = preset.get("fog_color", fog)
		strength = float(preset.get("fog_strength", strength))
	return sky.lerp(fog, clampf(strength, 0.0, 1.0))

var _mode7_layer: CanvasLayer
var _player_overlay_layer: CanvasLayer
var _player_overlay_sprite: Sprite2D
var _player_ref: Node2D
var _shader_mat: ShaderMaterial

## Billboard system — render nearby world objects upright on the overlay layer
## instead of letting them get warped by the Mode 7 shader.
var _billboard_sprites: Dictionary = {}  # instance_id -> Sprite2D on overlay
## Members draw upright where the shader puts their ground; the warp alone hid every sign and chest on the map.
const BILLBOARD_GROUP := &"mode7_billboard"
## A member with this mark is a person, drawn on the player's scale: at ground scale, one beside him is a doll.
const BILLBOARD_PERSON := &"mode7_person"
const GROUND_EDGE := 0.06  ## the shader's own edge_margin
## Height of a hero's frame on the map; the drawn hero's own picture wins once there is one.
const HERO_ART_PX := 48.0
## Members that live on the PAINTED ground (roamers): drawn where the warp puts it, with no shift to the displaced player.
const PAINTED_BILLBOARD_GROUP := &"mode7_painted_billboard"
var _billboard_marks: Dictionary = {}  # instance_id -> Label over a roamer's head

## Compass HUD
var _compass_container: Control
var _compass_needle: Label
var _compass_ring: Array[Label] = []
const COMPASS_RADIUS: float = 28.0
const COMPASS_DIRS: Array = ["N", "E", "S", "W"]

var _current_rotation: float = 0.0
const ROTATION_SPEED: float = 4.0  # ~1.6s for full 360°
const ROTATION_SPEED_FAST: float = 5.5  # ~1.1s for full 360° (debug)
const SWAY_PIXELS: float = 16.0
const BOB_AMPLITUDE: float = 2.5
const BOB_SPEED: float = 10.0
var _bob_timer: float = 0.0
var _bob_y: float = 0.0  ## the hero's step, taken out of the ground's reckoning or every sign and chest hops along
var _last_player_pos: Vector2 = Vector2.ZERO
# Six pixels at 60 Hz gave the original full lean.
const FULL_SWAY_SPEED := 360.0
const SWAY_RESPONSE := 6.0

static var camera_angle: float = 0.0
static var _pending_dissolve_in: bool = false
## Tick 348: static flag mirroring the most-recently-applied `mode7` param
## from apply_camera. OverworldPlayer reads this to gate its Mode 7
## horizontal compensation — pre-fix the 2x X boost (input_dir.x *= 2.0)
## fired unconditionally, so non-Mode-7 contexts (villages, interiors,
## dungeons rendered with the flat camera) saw their diagonal movement
## biased toward horizontal. Diagonal up-right would visibly walk more
## right than up. Defaults to false so the boost stays OFF until an
## overworld explicitly turns Mode 7 on.
static var is_active: bool = false
## The running overworld's cell in world px (MAP_SCALE * TILE_SIZE: 64 in W1/W6, 96 in W2-W5).
static var cell_px: float = 64.0
## Screen spot just over each upright prop's drawn head, by instance id, so a prompt can hang over the thing it names.
static var drawn_tops: Dictionary = {}


## Apply a per-world visual preset. Call BEFORE setup().
func apply_preset(world_id: String) -> void:
	if not WORLD_PRESETS.has(world_id):
		push_warning("[MODE7] No preset for world '%s', using defaults" % world_id)
		return
	var preset: Dictionary = WORLD_PRESETS[world_id]
	if preset.has("curvature"):
		curvature = preset["curvature"]
	if preset.has("fog_color"):
		fog_color = preset["fog_color"]
	if preset.has("fog_strength"):
		fog_strength = float(preset["fog_strength"])
	if preset.has("horizon_band"):
		horizon_band = float(preset["horizon_band"])
	if preset.has("sky_top"):
		sky_top = preset["sky_top"]
	if preset.has("sky_bottom"):
		sky_bottom = preset["sky_bottom"]
	if preset.has("horizon"):
		horizon = preset["horizon"]
	if preset.has("near_scale"):
		near_scale = preset["near_scale"]
	if preset.has("ground_y"):
		ground_y = preset["ground_y"]
	if preset.has("scanline_intensity"):
		scanline_intensity = preset["scanline_intensity"]
	if preset.has("dissolve_progress"):
		dissolve_progress = preset["dissolve_progress"]
	if preset.has("cloud_density"):
		cloud_density = preset["cloud_density"]
	if preset.has("cloud_color"):
		cloud_color = preset["cloud_color"]
	if preset.has("day_night_enabled"):
		day_night_enabled = preset["day_night_enabled"]
	if preset.has("fixed_tint"):
		_fixed_tint = preset["fixed_tint"]
		day_night_enabled = false
	print("[MODE7] Applied '%s' world preset" % world_id)


func setup(scene: Node2D, player: Node2D) -> void:
	_player_ref = player
	var ms = scene.get("MAP_SCALE")
	var ts = scene.get("TILE_SIZE")
	if ms != null and ts != null:
		cell_px = float(int(ms) * int(ts))
	camera_angle = 0.0
	var vp_rect = scene.get_viewport().get_visible_rect()
	var viewport_width = vp_rect.size.x if vp_rect.size.x > 0 else 1280.0
	var viewport_height = vp_rect.size.y if vp_rect.size.y > 0 else 1080.0
	player_screen_pos = Vector2(viewport_width / 2.0, viewport_height * 0.75)
	if not enabled:
		return

	var mode7_shader = load("res://src/shaders/mode7.gdshader")
	if not mode7_shader:
		push_warning("[MODE7] Failed to load mode7.gdshader")
		return

	_mode7_layer = CanvasLayer.new()
	_mode7_layer.name = "Mode7Overlay"
	_mode7_layer.layer = 1
	scene.add_child(_mode7_layer)

	var overlay = ColorRect.new()
	overlay.name = "Mode7Screen"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = mode7_shader
	_shader_mat.set_shader_parameter("horizon", horizon)
	_shader_mat.set_shader_parameter("near_scale", near_scale)
	_shader_mat.set_shader_parameter("ground_y", ground_y)
	_shader_mat.set_shader_parameter("curvature", curvature)
	_shader_mat.set_shader_parameter("fog_color", fog_color)
	_shader_mat.set_shader_parameter("fog_strength", fog_strength)
	_shader_mat.set_shader_parameter("horizon_band", horizon_band)
	_shader_mat.set_shader_parameter("sky_top", sky_top)
	_shader_mat.set_shader_parameter("sky_bottom", sky_bottom)
	_shader_mat.set_shader_parameter("scanline_intensity", scanline_intensity)
	_shader_mat.set_shader_parameter("dissolve_progress", dissolve_progress)
	cloud_density = cloud_density_for_device(cloud_density, low_end_device)
	_shader_mat.set_shader_parameter("cloud_density", cloud_density)
	_shader_mat.set_shader_parameter("cloud_color", cloud_color)
	_shader_mat.set_shader_parameter("cloud_scroll", 0.0)
	_sync_picture_and_tint()
	_shader_mat.set_shader_parameter("world_rotation", 0.0)
	overlay.material = _shader_mat

	_mode7_layer.add_child(overlay)

	_player_overlay_layer = CanvasLayer.new()
	_player_overlay_layer.name = "PlayerOverlay"
	_player_overlay_layer.layer = 2
	scene.add_child(_player_overlay_layer)

	_player_overlay_sprite = Sprite2D.new()
	_player_overlay_sprite.name = "PlayerSprite"
	_player_overlay_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_player_overlay_sprite.position = player_screen_pos
	_player_overlay_sprite.z_index = 100  # Player always on top of billboards
	_player_overlay_layer.add_child(_player_overlay_sprite)

	_last_player_pos = player.position
	print("[MODE7] Screen-texture Mode 7 overlay active (360° camera)")

	# Auto dissolve-in if previous scene dissolved out (world portal transition)
	if _pending_dissolve_in:
		_pending_dissolve_in = false
		call_deferred("_auto_dissolve_in")

	# Compass disabled — only useful with camera rotation (future)
	# _setup_compass()


func _setup_compass() -> void:
	if not _player_overlay_layer:
		return
	_compass_container = Control.new()
	_compass_container.name = "Compass"
	_compass_container.size = Vector2(70, 70)
	_compass_container.position = Vector2(20, 20)
	_player_overlay_layer.add_child(_compass_container)

	# Semi-transparent background circle
	var bg = ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 0.35)
	bg.size = Vector2(64, 64)
	bg.position = Vector2(3, 3)
	_compass_container.add_child(bg)

	# Cardinal direction labels
	for i in range(4):
		var lbl = Label.new()
		lbl.text = COMPASS_DIRS[i]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.size = Vector2(20, 20)
		lbl.add_theme_font_size_override("font_size", 12)
		if i == 0:  # N is highlighted
			lbl.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
		else:
			lbl.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
		_compass_container.add_child(lbl)
		_compass_ring.append(lbl)


func _update_compass() -> void:
	if _compass_ring.is_empty():
		return
	var center = Vector2(35, 35)
	for i in range(4):
		# Each direction is 90° apart: N=up, E=right, S=down, W=left
		var base_angle = i * PI / 2.0 - PI / 2.0  # N=-90°, E=0°, S=90°, W=180°
		var angle = base_angle - _current_rotation
		var pos = center + Vector2(cos(angle), sin(angle)) * COMPASS_RADIUS
		_compass_ring[i].position = pos - Vector2(10, 10)


## White when the fullscreen day/night overlay is already tinting this view. Otherwise the
## same curve VillageLighting and the dial use, so a rebuilt field matches the clock.
func _field_time_tint() -> Color:
	if _clock_overlay_already_tints():
		return Color.WHITE
	var tree := get_tree()
	var gs: Node = tree.root.get_node_or_null("GameState") if tree != null else null
	if gs == null or not ("day_phase" in gs):
		return Color.WHITE
	return DayNightOverlay.tint_for_phase(fposmod(float(gs.day_phase), 1.0))


func _clock_overlay_already_tints() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	var gl := tree.root.get_node_or_null("GameLoop")
	if gl == null or not ("_day_night_overlay" in gl):
		return false
	var overlay: Variant = gl._day_night_overlay
	if overlay == null or not ("_outdoor" in overlay):
		return false
	return bool(overlay._outdoor)


func _auto_dissolve_in() -> void:
	await play_dissolve_in()


## The horizon is already visible while the hero texture loads. Use the phone
## picture and clock from the first frame, including when returning from battle.
func _sync_picture_and_tint() -> void:
	if _shader_mat == null:
		return
	_shader_mat.set_shader_parameter("picture", VirtualGamepadClass.picture_uv)
	var tint := _fixed_tint
	if day_night_enabled:
		tint = _field_time_tint() if is_inside_tree() else Color.WHITE
	_shader_mat.set_shader_parameter("time_tint", tint)


func process_frame() -> void:
	if not enabled or not _player_overlay_sprite or not _player_ref:
		return

	_sync_picture_and_tint()
	var delta = _player_ref.get_process_delta_time()

	var src = _player_ref.get_node_or_null("Sprite")
	if not src or not src.texture:
		return
	_player_overlay_sprite.texture = src.texture
	var tex_h = src.texture.get_height()
	var s = player_display_size / max(float(tex_h), 1.0)
	_player_overlay_sprite.flip_h = src.flip_h
	src.visible = false

	var speed := _travel_velocity(delta)
	_last_player_pos = _player_ref.position

	# Camera rotation DISABLED — deferred to future release.
	# The infrastructure works (camera-driven rotation, input correction)
	# but needs more polish before shipping. Keeping code for later.
	_current_rotation = 0.0
	camera_angle = 0.0

	var cam = _player_ref.get_node_or_null("Camera") as Camera2D
	if cam:
		cam.ignore_rotation = true
		cam.rotation = 0.0

	# Scroll clouds
	if cloud_density > 0.0 and _shader_mat:
		_cloud_time += delta * 0.5
		_shader_mat.set_shader_parameter("cloud_scroll", _cloud_time)

	# _update_compass()  # Disabled — no rotation

	var previous := _player_overlay_sprite.position.x - player_screen_pos.x
	_player_overlay_sprite.position = player_screen_pos + _step_offset(speed, previous, delta)
	_player_overlay_sprite.scale = Vector2(s, s)

	_update_billboards()


## Render frames can fall between physics steps. A stationary frame there must
## not restart the walk cycle. A stopped body can retain its last slide speed.
func _travel_velocity(delta: float) -> Vector2:
	if _player_ref is CharacterBody2D:
		var body := _player_ref as CharacterBody2D
		return Vector2.ZERO if body.velocity.is_zero_approx() else body.get_real_velocity()
	return (_player_ref.position - _last_player_pos) / delta if delta > 0.0 else Vector2.ZERO


func _step_offset(speed: Vector2, previous: float, delta: float) -> Vector2:
	var across := speed.rotated(-_current_rotation).x
	var target := -clampf(across / FULL_SWAY_SPEED, -1.0, 1.0) * SWAY_PIXELS
	var lean := lerpf(previous, target, 1.0 - exp(-SWAY_RESPONSE * delta))
	if speed.length_squared() > 1.0:
		_bob_timer += delta * BOB_SPEED
		_bob_y = sin(_bob_timer) * BOB_AMPLITUDE
	else:
		_bob_timer = 0.0
		_bob_y = move_toward(_bob_y, 0.0, BOB_SPEED * BOB_AMPLITUDE * delta)
	return Vector2(lean, _bob_y)


func set_dissolve(progress: float) -> void:
	dissolve_progress = clampf(progress, 0.0, 1.0)
	if _shader_mat:
		_shader_mat.set_shader_parameter("dissolve_progress", dissolve_progress)


## Liveness with a wall-clock ceiling, NOT `await tween.finished`. These tweens are bound to
## `_player_ref` and Godot KILLS a tween whose bound node is freed — a killed tween never emits
## `finished`, so the awaiting coroutine sleeps forever.
##
## ⛔ THAT IS NOT HYPOTHETICAL HERE. `InputLockManager.gd:24` records it: the
## `has_lock("world_transition")` guard in `_start_battle_async` "was added for the mid-dissolve
## tween death that skips the pop — i.e. the one leak it could not recover from on its own."
## Every caller holds that lock across this await and emits `area_transition` after it, so a
## hang strands the lock AND leaves the player in a fully dissolved world.
##
## The ceiling is a stranding net, not a timing mechanism: it is derived from the caller's own
## duration with 4x headroom, so it cannot fire on a slow frame or a scaled Engine.time_scale.
func _await_dissolve(tween: Tween, duration: float) -> void:
	var tree := get_tree()
	if tree == null:
		return
	## ⛔ `is_valid()` IS THE LOAD-BEARING TERM, NOT `is_running()`. Measured: after the bound node
	## is freed, is_instance_valid(tween)=TRUE and tween.is_running()=TRUE — only is_valid() flips.
	## A liveness poll on is_running() alone therefore exits via the DEADLINE, not on the spot,
	## which is a 6s freeze rather than a strand. (kill() is the opposite: is_running() drops
	## immediately and the tween stays valid one more frame. Two deaths, opposite tells.)
	var deadline: int = Time.get_ticks_msec() + int(duration * 4000.0) + 2000
	while is_instance_valid(tween) and tween.is_valid() and tween.is_running() \
			and Time.get_ticks_msec() < deadline:
		await tree.process_frame


## Animate dissolve out (world breaking apart). Await this before transitioning.
func play_dissolve_out(duration: float = 1.2) -> void:
	if not _shader_mat or not _player_ref:
		return
	var tween = _player_ref.create_tween()
	tween.tween_method(set_dissolve, 0.0, 1.0, duration)
	await _await_dissolve(tween, duration)
	_pending_dissolve_in = true


## Animate dissolve in (world reassembling). Call after new scene is loaded.
func play_dissolve_in(duration: float = 0.8) -> void:
	if not _shader_mat or not _player_ref:
		return
	set_dissolve(1.0)
	var tween = _player_ref.create_tween()
	tween.tween_method(set_dissolve, 1.0, 0.0, duration)
	await _await_dissolve(tween, duration)


## How much ground the shader shows at a flat row: none at the render's top edge, where the sky takes over (its edge_y). A body on no ground floats.
static func ground_seen(flat_y: float) -> float:
	return smoothstep(0.0, GROUND_EDGE, flat_y)


## Where the shader draws a point of the flat render (screen UV 0..1): x, y in screen UV and z its horizontal magnification.
## The cloud density a device draws: none on a low-end device, the preset's own everywhere else.
static func cloud_density_for_device(density: float, low_end: bool) -> float:
	return 0.0 if low_end else density


static func ground_to_screen(f: Vector2, p_near: float, p_ground: float, p_horizon: float, p_curve: float) -> Vector3:
	var h: float = exp((f.y - p_ground) / maxf(p_near, 0.001))
	var x_width: float = p_near / maxf(h, 0.001)
	var planet: float = 1.0 - p_curve * (1.0 - h) * (1.0 - h)
	var mag: float = 1.0 / maxf(x_width * planet, 0.001)
	return Vector3((f.x - 0.5) * mag + 0.5, h + p_horizon, mag)


## The flat-render row the shader draws at screen row `uv_y`; the inverse of ground_to_screen's y.
static func flat_row_for(uv_y: float, p_near: float, p_ground: float, p_horizon: float) -> float:
	return p_ground + p_near * log(maxf(uv_y - p_horizon, 0.001))


func _update_billboards() -> void:
	if not _player_ref or not _player_overlay_layer or not _player_ref.is_inside_tree():
		return
	var vp: Vector2 = _player_ref.get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	## The drawn player stands MODE7_GROUND_DISPLACEMENT_PX north of his true spot; props shift with him so they agree.
	var feet_uv_y: float = (_player_overlay_sprite.position.y - _bob_y + player_display_size * 0.5) / vp.y if _player_overlay_sprite else 0.75
	## Where the player sits once the camera settles, so a lagging (smoothed) camera cannot slide props off their ground.
	var settled_y: float = 0.5
	var cam: Camera2D = _player_ref.get_viewport().get_camera_2d()
	if cam:
		settled_y = 0.5 - (cam.offset.y * cam.zoom.y) / vp.y
	var shift_y: float = settled_y - flat_row_for(feet_uv_y, near_scale, ground_y, horizon)
	var feet_mag: float = ground_to_screen(Vector2(0.5, flat_row_for(feet_uv_y, near_scale, ground_y, horizon)), near_scale, ground_y, horizon, curvature).z
	var hero_tex: Texture2D = _player_overlay_sprite.texture if _player_overlay_sprite else null
	var hero_px: float = player_display_size / (float(hero_tex.get_height()) if hero_tex else HERO_ART_PX)
	var active_ids: Dictionary = {}
	var entries: Array = []
	var members: Array = _player_ref.get_tree().get_nodes_in_group(BILLBOARD_GROUP)
	members.append_array(_player_ref.get_tree().get_nodes_in_group(PAINTED_BILLBOARD_GROUP))
	for obj in members:
		if not (obj is Node2D) or not is_instance_valid(obj) or not obj.is_visible_in_tree():
			continue
		var src: Sprite2D = obj.get_node_or_null("Sprite") as Sprite2D
		if src == null or src.texture == null:
			continue
		var painted: bool = obj.is_in_group(PAINTED_BILLBOARD_GROUP)
		if painted and not src.visible:
			continue
		## Hidden before any test of place: the lying copy is drawn at another spot, so showing it far off made a chest jump.
		if not painted:
			src.visible = false
		var tex_h: float = src.region_rect.size.y if src.region_enabled else float(src.texture.get_height())
		var base_world: Vector2 = src.global_position + Vector2(0.0, (src.offset.y + tex_h * 0.5) * src.global_scale.y)
		var canvas: Transform2D = obj.get_global_transform_with_canvas()
		var base_flat: Vector2 = (canvas * obj.to_local(base_world)) / vp - Vector2(0.0, 0.0 if painted else shift_y)
		var g: Vector3 = ground_to_screen(base_flat, near_scale, ground_y, horizon, curvature)
		if base_flat.y <= 0.0 or g.y < horizon_band or g.y > 1.3 or g.x < -0.3 or g.x > 1.3:
			continue
		entries.append({"obj": obj, "src": src, "g": g, "zoom": absf(canvas.get_scale().y), "painted": painted, "seen": ground_seen(base_flat.y) * ground_seen(base_flat.x) * ground_seen(1.0 - base_flat.x)})
	entries.sort_custom(func(a, b): return a["g"].y < b["g"].y)
	for i in range(entries.size()):
		var e: Dictionary = entries[i]
		var obj: Node2D = e["obj"]
		var src: Sprite2D = e["src"]
		var g: Vector3 = e["g"]
		var obj_id: int = obj.get_instance_id()
		active_ids[obj_id] = true
		var bb: Sprite2D = _billboard_sprites.get(obj_id) as Sprite2D
		if bb == null or not is_instance_valid(bb):
			bb = Sprite2D.new()
			bb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			_player_overlay_layer.add_child(bb)
			_billboard_sprites[obj_id] = bb
		bb.texture = src.texture
		bb.region_enabled = src.region_enabled
		bb.region_rect = src.region_rect
		bb.flip_h = src.flip_h
		var tex_h: float = src.region_rect.size.y if src.region_enabled else float(src.texture.get_height())
		bb.centered = true
		bb.offset = Vector2(0.0, -tex_h * 0.5)
		bb.position = Vector2(g.x * vp.x, g.y * vp.y)
		var s: float = e["zoom"] * g.z
		if obj.has_meta(BILLBOARD_PERSON):  # as tall as the drawn player beside him, smaller with distance
			s = player_display_size / tex_h * g.z / maxf(ground_to_screen(Vector2(0.5, flat_row_for(feet_uv_y, near_scale, ground_y, horizon)), near_scale, ground_y, horizon, curvature).z, 0.001)
		bb.modulate = obj.modulate
		bb.modulate.a *= float(e["seen"])
		bb.scale = Vector2(s, s)
		if e["painted"]:
			## The roamer owns `visible` (fades, respawns), so its warped copy is hidden through self_modulate instead.
			src.self_modulate.a = 0.0
			## The hero's pixel size, less with distance: at the ground's own scale a slime was a speck beside them.
			bb.scale = src.scale * hero_px * (g.z / feet_mag)
			## A person is as tall as the player would be on that spot; their field size was made to read lying flat.
			if obj is WanderingNPC:
				bb.scale = Vector2.ONE * (player_display_size / maxf(tex_h, 1.0)) * (g.z / feet_mag)
			bb.offset.x = src.offset.x
			bb.modulate = src.modulate
			bb.modulate.a *= float(e["seen"])
			_mirror_mark(obj_id, obj.get_node_or_null("MoodTell") as Label, bb, tex_h, 101 + entries.size() + i)
		## Far first; a prop nearer the camera than the drawn player's feet draws over him.
		bb.z_index = i if g.y < feet_uv_y else 101 + i
		bb.visible = true
		drawn_tops[obj_id] = bb.position + Vector2(0.0, -tex_h * absf(bb.scale.y))
	for obj_id in _billboard_sprites.keys():
		if active_ids.has(obj_id):
			continue
		drawn_tops.erase(obj_id)
		## Roamers despawn all day: a copy whose owner is gone is freed, or the overlay would collect one per monster.
		var gone: bool = not is_instance_id_valid(obj_id)
		for held in [_billboard_sprites, _billboard_marks]:
			var copy: Variant = held.get(obj_id)
			if is_instance_valid(copy):
				copy.visible = false
				if gone:
					copy.queue_free()
			if gone:
				held.erase(obj_id)


## A roamer's "!" stands over its upright copy; the original would lie on the ground with the old sprite.
func _mirror_mark(obj_id: int, mark: Label, bb: Sprite2D, tex_h: float, z: int) -> void:
	if mark == null:
		return
	mark.self_modulate.a = 0.0
	var copy: Label = _billboard_marks.get(obj_id) as Label
	if not is_instance_valid(copy):
		copy = Label.new()
		copy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		copy.add_theme_constant_override("outline_size", 4)
		copy.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		_player_overlay_layer.add_child(copy)
		_billboard_marks[obj_id] = copy
	copy.visible = mark.visible
	if not mark.visible:
		return
	copy.text = mark.text
	copy.add_theme_color_override("font_color", mark.get_theme_color("font_color"))
	copy.add_theme_font_size_override("font_size", maxi(mark.get_theme_font_size("font_size"), 22))
	copy.reset_size()
	copy.z_index = z
	copy.modulate.a = bb.modulate.a
	copy.position = bb.position - Vector2(copy.size.x * 0.5, tex_h * bb.scale.y + copy.size.y)


## A staged scene's actors are flat sprites this view cannot stand up. While `on`, the map is seen from above, as in a village; the tilt comes back after.
func set_flat(on: bool) -> void:
	if on != enabled or _mode7_layer == null or not is_instance_valid(_player_ref):
		return
	enabled = not on
	_mode7_layer.visible = not on
	_player_overlay_layer.visible = not on
	var cam := _player_ref.get_node_or_null("Camera") as Camera2D
	if cam:
		cam.zoom = Vector2(2.0, 2.0) if on else Vector2(0.85, 0.85)
		cam.offset = Vector2.ZERO if on else Vector2(0, -20)
	for obj in _player_ref.get_tree().get_nodes_in_group(BILLBOARD_GROUP) + [_player_ref]:
		var src = obj.get_node_or_null("Sprite")
		if on and src is CanvasItem:
			src.visible = true  # process_frame hides them again
	# The painted ones were hidden through self_modulate, their own `visible` being theirs. Monsters stay out of a scene: nobody can fight there.
	for obj in _player_ref.get_tree().get_nodes_in_group(PAINTED_BILLBOARD_GROUP):
		for part in ["Sprite", "MoodTell"]:
			var flat = obj.get_node_or_null(part)
			if on and flat is CanvasItem:
				flat.self_modulate.a = 0.0 if obj is RoamingMonster else 1.0


func cleanup() -> void:
	# Static leak: stale true gave VILLAGES the 2x horizontal boost after visiting the overworld — movement overshoot made doors near-impossible to hit (struktured playtest 2026-07-11).
	is_active = false
	camera_angle = 0.0
	_current_rotation = 0.0
	# Only retire this overlay's anchors. Its replacement may already be live.
	for obj_id in _billboard_sprites:
		drawn_tops.erase(obj_id)
		if is_instance_valid(_billboard_sprites[obj_id]):
			_billboard_sprites[obj_id].queue_free()
	_billboard_sprites.clear()
	for obj_id in _billboard_marks:
		if is_instance_valid(_billboard_marks[obj_id]):
			_billboard_marks[obj_id].queue_free()
	_billboard_marks.clear()
	if _mode7_layer:
		var overlay = _mode7_layer.get_node_or_null("Mode7Screen")
		if overlay:
			overlay.material = null
			overlay.visible = false
	if _player_ref:
		var cam = _player_ref.get_node_or_null("Camera") as Camera2D
		if cam:
			cam.rotation = 0.0
			cam.ignore_rotation = true


## Align terrain COLLISION with what the warped render actually shows
## (struktured msg 2830: standing ~4 tiles inside rendered water, unblocked).
##
## The shader warps terrain as a post-process; TileMap physics is unwarped;
## the player is drawn screen-locked on the overlay. Net effect measured in
## PR #171: the terrain pixels under the player's feet belong to tiles
## InteractGeometry.MODE7_GROUND_DISPLACEMENT_PX (140.6 world px, 4.39
## tiles) NORTH of where the player physically stands.
##
## Moving the TileMapLayer itself cannot fix this — the collider and the
## visual are the same node, so they travel together and the relationship
## is unchanged. Instead we SPLIT them: the authored layer keeps the pixels
## and drops its physics, and an invisible duplicate carries the physics
## shifted SOUTH by the displacement, so the collider for the tile you can
## SEE under your feet is the collider you actually hit.
##
## Shifts south (+Y) because the visible terrain is north of the player: a
## water collider moved south reaches the player earlier as they walk north,
## blocking them at the visual shoreline instead of 4 tiles past it.
##
## No-op outside Mode 7 — flat villages/interiors render 1:1, so their
## colliders are already where their pixels are.
static func apply_terrain_collision_alignment(tile_map: TileMapLayer, mode7: bool) -> TileMapLayer:
	if tile_map == null or not mode7:
		return null
	var parent := tile_map.get_parent()
	if parent == null:
		return null
	# duplicate() carries the cell data, so the clone's colliders match the
	# authored terrain without re-walking every cell.
	var collider_layer := tile_map.duplicate() as TileMapLayer
	if collider_layer == null:
		return null
	collider_layer.name = "TileMapCollision"
	collider_layer.visible = false
	collider_layer.collision_enabled = true
	collider_layer.position.y += InteractGeometry.MODE7_GROUND_DISPLACEMENT_PX
	# The authored layer becomes pixels-only. Both halves must change or the
	# player collides with two offset copies of the world.
	tile_map.collision_enabled = false
	parent.add_child(collider_layer)
	return collider_layer


static func apply_camera(cam: Camera2D, mode7: bool) -> void:
	# Tick 348: surface mode7 state via the static is_active flag so
	# OverworldPlayer can gate its 2x horizontal-compensation boost.
	is_active = mode7
	if mode7:
		cam.zoom = Vector2(0.85, 0.85)  # Closer zoom = tiles near player match collision size
		cam.offset = Vector2(0, -20)
	else:
		cam.zoom = Vector2(2.0, 2.0)
		cam.offset = Vector2.ZERO


static func apply_camera_limits(cam: Camera2D, map_w: int, map_h: int, tile_size: int) -> void:
	# DISABLED for Mode 7: camera limits cause the player to APPEAR stuck
	# when near map edges. The Mode 7 overlay renders the player at a fixed
	# screen position, so when the camera hits a limit and stops scrolling,
	# the world freezes but the player keeps moving invisibly.
	# Boundary StaticBody2D walls prevent the player from leaving the map.
	cam.limit_left = -100000
	cam.limit_top = -100000
	cam.limit_right = 100000
	cam.limit_bottom = 100000
