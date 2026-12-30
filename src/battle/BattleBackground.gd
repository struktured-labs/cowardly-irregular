extends Control
class_name BattleBackground

## BattleBackground - Procedural battle backgrounds based on terrain type
## Renders stylized retro backgrounds with environmental elements

enum TerrainType {
	PLAINS,   # Default - Blue-gray background
	CAVE,     # Dark purple-brown with stalactites
	FOREST,   # Dark green with tree silhouettes
	VILLAGE,  # Warm brown with building shapes
	BOSS,     # Red-tinted dramatic lighting
	ICE,      # Frozen tundra - white/blue
	DESERT,   # Sandy dunes - warm yellows
	SWAMP,    # Murky wetlands - dark greens/browns
	COAST,    # Beach/shoreline - sand and blue
	VOLCANIC, # Lava/fire terrain - reds/oranges
	SUBURBAN, # Urban neighborhood
	STEAMPUNK,# Gears and metal
	INDUSTRIAL,# Factory/warehouse
	DIGITAL,  # Cyberspace/neon
	ABSTRACT  # Void/ethereal
}

enum TimeOfDay {
	DAWN,
	DAY,
	DUSK,
	NIGHT
}

## 4x4 Bayer dithering matrix for SNES-authentic color transitions
const BAYER_4X4 = [
	[ 0.0 / 16.0,  8.0 / 16.0,  2.0 / 16.0, 10.0 / 16.0],
	[12.0 / 16.0,  4.0 / 16.0, 14.0 / 16.0,  6.0 / 16.0],
	[ 3.0 / 16.0, 11.0 / 16.0,  1.0 / 16.0,  9.0 / 16.0],
	[15.0 / 16.0,  7.0 / 16.0, 13.0 / 16.0,  5.0 / 16.0],
]

## Time-of-day color tint offsets (applied to palette)
const TIME_TINTS = {
	TimeOfDay.DAWN: {"r": 0.12, "g": 0.04, "b": -0.06, "brightness": 0.05},
	TimeOfDay.DAY: {"r": 0.0, "g": 0.0, "b": 0.0, "brightness": 0.0},
	TimeOfDay.DUSK: {"r": 0.08, "g": -0.04, "b": 0.06, "brightness": -0.04},
	TimeOfDay.NIGHT: {"r": -0.10, "g": -0.06, "b": 0.10, "brightness": -0.15},
}

## Gradient texture cache: keyed on (terrain, time_of_day, viewport_w, viewport_h)
## Max 20 entries (5 terrains x 4 times), avoids ~1.8M set_pixel() calls per draw
static var _gradient_cache: Dictionary = {}
const _GRADIENT_CACHE_MAX: int = 20

## Element texture cache: keyed on "element_WxH_Color" string
## Caches expensive pixel-art element ImageTextures (hill, tree, building, pillar)
static var _element_texture_cache: Dictionary = {}
const _ELEMENT_CACHE_MAX: int = 64

## Parallax constants
const PARALLAX_RANGE = 30.0
const PARALLAX_SPEED_FAR = 3.0
const PARALLAX_SPEED_MID = 8.0
const PARALLAX_SPEED_NEAR = 15.0

## SNES-quality terrain color palettes (richer, more saturated)
const TERRAIN_PALETTES = {
	TerrainType.PLAINS: {
		"sky_top": Color(0.08, 0.12, 0.32),
		"sky_mid": Color(0.15, 0.22, 0.48),
		"sky_bottom": Color(0.28, 0.38, 0.58),
		"ground": Color(0.22, 0.35, 0.18),
		"ground_dark": Color(0.15, 0.25, 0.12),
		"ground_light": Color(0.32, 0.45, 0.25),
		"accent": Color(0.38, 0.50, 0.32),
		"horizon": Color(0.45, 0.55, 0.65)
	},
	TerrainType.CAVE: {
		"sky_top": Color(0.06, 0.04, 0.10),
		"sky_mid": Color(0.10, 0.07, 0.16),
		"sky_bottom": Color(0.15, 0.10, 0.22),
		"ground": Color(0.12, 0.10, 0.16),
		"ground_dark": Color(0.08, 0.06, 0.10),
		"ground_light": Color(0.18, 0.15, 0.24),
		"accent": Color(0.28, 0.20, 0.35),
		"horizon": Color(0.20, 0.15, 0.28),
		"crystal": Color(0.40, 0.30, 0.65)
	},
	TerrainType.FOREST: {
		"sky_top": Color(0.02, 0.08, 0.04),
		"sky_mid": Color(0.04, 0.14, 0.06),
		"sky_bottom": Color(0.08, 0.22, 0.10),
		"ground": Color(0.10, 0.18, 0.08),
		"ground_dark": Color(0.06, 0.12, 0.04),
		"ground_light": Color(0.15, 0.25, 0.12),
		"accent": Color(0.18, 0.30, 0.15),
		"horizon": Color(0.12, 0.28, 0.14),
		"trunk": Color(0.28, 0.18, 0.10)
	},
	TerrainType.VILLAGE: {
		"sky_top": Color(0.18, 0.10, 0.06),
		"sky_mid": Color(0.28, 0.18, 0.10),
		"sky_bottom": Color(0.38, 0.28, 0.18),
		"ground": Color(0.32, 0.25, 0.18),
		"ground_dark": Color(0.22, 0.18, 0.12),
		"ground_light": Color(0.42, 0.35, 0.25),
		"accent": Color(0.42, 0.32, 0.22),
		"horizon": Color(0.50, 0.38, 0.28)
	},
	TerrainType.BOSS: {
		"sky_top": Color(0.18, 0.02, 0.04),
		"sky_mid": Color(0.30, 0.06, 0.08),
		"sky_bottom": Color(0.42, 0.10, 0.14),
		"ground": Color(0.22, 0.06, 0.08),
		"ground_dark": Color(0.14, 0.02, 0.04),
		"ground_light": Color(0.30, 0.10, 0.12),
		"accent": Color(0.48, 0.14, 0.18),
		"horizon": Color(0.55, 0.15, 0.20),
		"glow": Color(0.80, 0.25, 0.15)
	},
	TerrainType.ICE: {
		"sky_top": Color(0.15, 0.20, 0.35),
		"sky_mid": Color(0.30, 0.40, 0.55),
		"sky_bottom": Color(0.55, 0.65, 0.75),
		"ground": Color(0.75, 0.82, 0.90),
		"ground_dark": Color(0.55, 0.65, 0.78),
		"ground_light": Color(0.88, 0.92, 0.96),
		"accent": Color(0.40, 0.60, 0.80),
		"horizon": Color(0.70, 0.78, 0.88)
	},
	TerrainType.DESERT: {
		"sky_top": Color(0.25, 0.15, 0.05),
		"sky_mid": Color(0.55, 0.35, 0.15),
		"sky_bottom": Color(0.75, 0.55, 0.25),
		"ground": Color(0.72, 0.58, 0.35),
		"ground_dark": Color(0.55, 0.42, 0.25),
		"ground_light": Color(0.85, 0.72, 0.48),
		"accent": Color(0.80, 0.60, 0.30),
		"horizon": Color(0.85, 0.65, 0.35)
	},
	TerrainType.SWAMP: {
		"sky_top": Color(0.08, 0.12, 0.06),
		"sky_mid": Color(0.15, 0.22, 0.12),
		"sky_bottom": Color(0.22, 0.30, 0.18),
		"ground": Color(0.18, 0.25, 0.12),
		"ground_dark": Color(0.12, 0.18, 0.08),
		"ground_light": Color(0.28, 0.35, 0.18),
		"accent": Color(0.30, 0.38, 0.15),
		"horizon": Color(0.25, 0.32, 0.15)
	},
	TerrainType.COAST: {
		"sky_top": Color(0.12, 0.18, 0.35),
		"sky_mid": Color(0.25, 0.40, 0.60),
		"sky_bottom": Color(0.45, 0.60, 0.75),
		"ground": Color(0.72, 0.65, 0.48),
		"ground_dark": Color(0.55, 0.48, 0.35),
		"ground_light": Color(0.85, 0.78, 0.58),
		"accent": Color(0.30, 0.50, 0.70),
		"horizon": Color(0.40, 0.55, 0.72)
	},
	## Tick 89: W2-W6 procedural-fallback palettes.
	## Artist backdrops at BACKDROP_PATHS are loaded preferentially —
	## these palettes only show if the .png ever fails to load. Without
	## them, the fallback used PLAINS colors (green) for every world.
	TerrainType.SUBURBAN: {
		# Cul-de-sac daylight — soft lawn green sky-down, pastel pavement
		"sky_top": Color(0.45, 0.62, 0.85),
		"sky_mid": Color(0.62, 0.78, 0.92),
		"sky_bottom": Color(0.78, 0.88, 0.95),
		"ground": Color(0.52, 0.55, 0.50),
		"ground_dark": Color(0.38, 0.42, 0.38),
		"ground_light": Color(0.70, 0.72, 0.65),
		"accent": Color(0.55, 0.68, 0.42),
		"horizon": Color(0.75, 0.78, 0.72)
	},
	TerrainType.STEAMPUNK: {
		# Brass + copper + sepia, smokey grey sky
		"sky_top": Color(0.18, 0.14, 0.10),
		"sky_mid": Color(0.32, 0.24, 0.16),
		"sky_bottom": Color(0.52, 0.38, 0.22),
		"ground": Color(0.40, 0.28, 0.16),
		"ground_dark": Color(0.25, 0.18, 0.10),
		"ground_light": Color(0.62, 0.45, 0.22),
		"accent": Color(0.78, 0.55, 0.20),
		"horizon": Color(0.55, 0.40, 0.22)
	},
	TerrainType.INDUSTRIAL: {
		# Rusty steel, smog-grey sky, oxidised metal ground
		"sky_top": Color(0.22, 0.20, 0.18),
		"sky_mid": Color(0.35, 0.32, 0.28),
		"sky_bottom": Color(0.48, 0.42, 0.36),
		"ground": Color(0.30, 0.28, 0.25),
		"ground_dark": Color(0.18, 0.16, 0.14),
		"ground_light": Color(0.45, 0.40, 0.35),
		"accent": Color(0.55, 0.32, 0.18),
		"horizon": Color(0.40, 0.35, 0.30)
	},
	TerrainType.DIGITAL: {
		# Cyan/magenta neon on near-black grid
		"sky_top": Color(0.03, 0.02, 0.10),
		"sky_mid": Color(0.06, 0.04, 0.18),
		"sky_bottom": Color(0.12, 0.06, 0.28),
		"ground": Color(0.04, 0.08, 0.14),
		"ground_dark": Color(0.02, 0.04, 0.08),
		"ground_light": Color(0.08, 0.18, 0.28),
		"accent": Color(0.20, 0.85, 0.95),
		"horizon": Color(0.45, 0.20, 0.65)
	},
	TerrainType.ABSTRACT: {
		# Minimalist near-white with faint pastel grid
		"sky_top": Color(0.88, 0.88, 0.92),
		"sky_mid": Color(0.92, 0.92, 0.94),
		"sky_bottom": Color(0.95, 0.95, 0.96),
		"ground": Color(0.85, 0.85, 0.88),
		"ground_dark": Color(0.72, 0.72, 0.78),
		"ground_light": Color(0.94, 0.94, 0.96),
		"accent": Color(0.60, 0.65, 0.72),
		"horizon": Color(0.78, 0.78, 0.82)
	},
	TerrainType.VOLCANIC: {
		"sky_top": Color(0.15, 0.04, 0.02),
		"sky_mid": Color(0.35, 0.10, 0.05),
		"sky_bottom": Color(0.55, 0.18, 0.08),
		"ground": Color(0.25, 0.12, 0.08),
		"ground_dark": Color(0.15, 0.06, 0.04),
		"ground_light": Color(0.40, 0.18, 0.10),
		"accent": Color(0.85, 0.35, 0.10),
		"horizon": Color(0.70, 0.25, 0.10),
		"glow": Color(0.95, 0.45, 0.10)
	},
}

var current_terrain: TerrainType = TerrainType.PLAINS
var current_time_of_day: TimeOfDay = TimeOfDay.DAY
var _background_elements: Array[Node] = []

## Artist backdrop — when present, replaces procedural generation
var _using_artist_backdrop: bool = false
var _artist_backdrop_rect: TextureRect = null
var _artist_scale := 1  # the whole-number scale the painted backdrop is drawn at

## Terrain name → backdrop image path mapping
const BACKDROP_PATHS = {
	TerrainType.PLAINS: "res://assets/battle_backdrops/battle_plains.png",
	TerrainType.CAVE: "res://assets/battle_backdrops/battle_cave.png",
	TerrainType.FOREST: "res://assets/battle_backdrops/battle_forest.png",
	TerrainType.VILLAGE: "res://assets/battle_backdrops/battle_village.png",
	TerrainType.BOSS: "res://assets/battle_backdrops/battle_boss.png",
	# msg 2724 cowir-sprites finding: 5 finished PNGs had been sitting in assets/sprites/backgrounds/ without dict entries — battles on these terrains rendered procedural despite the finished art. Wired now. Ratchet in test_orphan_battle_backdrops_regression prevents the class from recurring.
	TerrainType.COAST: "res://assets/sprites/backgrounds/coast_battle.png",
	TerrainType.DESERT: "res://assets/sprites/backgrounds/desert_battle.png",
	TerrainType.ICE: "res://assets/sprites/backgrounds/ice_battle.png",
	TerrainType.SWAMP: "res://assets/sprites/backgrounds/swamp_battle.png",
	TerrainType.VOLCANIC: "res://assets/sprites/backgrounds/volcanic_battle.png",
	TerrainType.SUBURBAN: "res://assets/sprites/backgrounds/battle_world2_suburban.png",
	TerrainType.STEAMPUNK: "res://assets/sprites/backgrounds/battle_world3_steampunk.png",
	TerrainType.INDUSTRIAL: "res://assets/sprites/backgrounds/battle_world4_industrial.png",
	TerrainType.DIGITAL: "res://assets/sprites/backgrounds/battle_world5_digital.png",
	TerrainType.ABSTRACT: "res://assets/sprites/backgrounds/battle_world6_abstract.png",
}

## Layered SNES backdrops: a folder of native-size layers + layers.json, drawn at an integer scale with nearest filtering
const LAYERED_BACKDROPS = {
	TerrainType.PLAINS: "res://assets/battle_backdrops/layered/w1_plains/",
}
## Layered backdrops drawn for particular places, keyed by terrain then by the battle's source (map id, or boss id)
const LAYERED_BY_SOURCE = {
	TerrainType.FOREST: {"overworld": "res://assets/battle_backdrops/layered/w1_forest/", "eldertree_village": "res://assets/battle_backdrops/layered/w1_forest/", "eldertree_hollow": "res://assets/battle_backdrops/layered/w1_forest/", "eldertree_grafting_house": "res://assets/battle_backdrops/layered/w1_forest/"},
	TerrainType.VILLAGE: {"harmonia_village": "res://assets/battle_backdrops/layered/w1_harmonia/", "tavern_interior": "res://assets/battle_backdrops/layered/w1_harmonia/", "harmonia_chapel": "res://assets/battle_backdrops/layered/w1_harmonia/", "harmonia_library": "res://assets/battle_backdrops/layered/w1_harmonia/", "harmonia_cartographer": "res://assets/battle_backdrops/layered/w1_harmonia/"},
	TerrainType.CAVE: {"whispering_cave": "res://assets/battle_backdrops/layered/w1_cave/", "backwards_warren": "res://assets/battle_backdrops/layered/w1_cave/", "cave_rat_king": "res://assets/battle_backdrops/layered/w1_cave/"},
}
var backdrop_source: String = ""  # the map or boss this battle comes from; set before the terrain
var _layered_root: Control = null
var _layered_anim: Array = []  # [{sprite, drift, frames, fps}]
var _layered_scale: int = 1

## Seed-based RNG for reproducible but varied backgrounds
var background_seed: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

## 3-layer depth system
var _layer_far: Control = null    # z=-100 (distant elements)
var _layer_mid: Control = null    # z=-50 (mid-distance elements)
var _layer_near: Control = null   # z=-10 (close/foreground elements)

## Parallax state
var _parallax_time: float = 0.0

## Sky color cycling state
var _sky_rect: TextureRect = null
var _sky_base_modulate: Color = Color.WHITE

## Transition state
var _transition_tween: Tween = null
var _has_drawn: bool = false
var _frames_in_tree: int = 0  # Safety counter for background draw retry


var _pulse_tween: Tween = null
var _unrest_amplitude: float = 0.0


## Bass-thump: the arena flinches under heavy hits (brightness dip + 2px drop, fast recovery)
func pulse(strength: float = 0.5) -> void:
	var s := clampf(strength, 0.0, 1.0)
	if _pulse_tween and _pulse_tween.is_valid():
		_pulse_tween.kill()
	var dip := 1.0 - 0.06 * s
	modulate = Color(dip, dip, dip)
	position.y = 2.0 * s
	_pulse_tween = create_tween()
	_pulse_tween.tween_property(self, "modulate", Color.WHITE, 0.22).set_ease(Tween.EASE_OUT)
	_pulse_tween.parallel().tween_property(self, "position:y", 0.0, 0.22).set_ease(Tween.EASE_OUT)


## Arena unrest: slow vertical sway of the parallax layers (masterite phase 2 — the ground stops being trustworthy)
func set_unrest(amplitude: float) -> void:
	_unrest_amplitude = amplitude
	if amplitude <= 0.0 and _layer_far and _layer_mid and _layer_near:
		_layer_far.position.y = 0.0
		_layer_mid.position.y = 0.0
		_layer_near.position.y = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = -100  # Render behind everything
	_setup_layers()
	_sync_to_game_state_clock()


func _exit_tree() -> void:
	_disconnect_game_state_clock()


## Read the current time-of-day band from GameState (v3.33.197 day/night clock) and subscribe to time_of_day_changed so mid-battle band transitions retint the background. Defensive: no-op if GameState missing, if get_time_of_day_name is missing, or if the signal isn't there — same discipline the night_monster_multiplier seam uses in BattleEnemySpawner.
func _sync_to_game_state_clock() -> void:
	var gs: Node = _resolve_game_state()
	if gs == null:
		return
	if gs.has_method("get_time_of_day_name"):
		var band: String = str(gs.get_time_of_day_name())
		set_time_of_day(_time_of_day_from_name(band))
	if gs.has_signal("time_of_day_changed") and not gs.time_of_day_changed.is_connected(_on_time_of_day_changed):
		gs.time_of_day_changed.connect(_on_time_of_day_changed)


func _disconnect_game_state_clock() -> void:
	var gs: Node = _resolve_game_state()
	if gs == null:
		return
	if gs.has_signal("time_of_day_changed") and gs.time_of_day_changed.is_connected(_on_time_of_day_changed):
		gs.time_of_day_changed.disconnect(_on_time_of_day_changed)


func _on_time_of_day_changed(band: String) -> void:
	set_time_of_day(_time_of_day_from_name(band))


## Map GameState's lower-case band name to BattleBackground's TimeOfDay enum. Unknown or empty band falls back to DAY so a data drift on the GameState side doesn't blank the background. Static — pure mapping, no instance state needed.
static func _time_of_day_from_name(band: String) -> int:
	match band.to_lower():
		"dawn": return TimeOfDay.DAWN
		"dusk": return TimeOfDay.DUSK
		"night": return TimeOfDay.NIGHT
		_: return TimeOfDay.DAY


static func _resolve_game_state() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if not (ml is SceneTree):
		return null
	return (ml as SceneTree).root.get_node_or_null("GameState")


func _setup_layers() -> void:
	"""Create the 3-layer depth system"""
	_layer_far = Control.new()
	_layer_far.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer_far.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer_far.z_index = -100
	add_child(_layer_far)

	_layer_mid = Control.new()
	_layer_mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer_mid.z_index = -50
	add_child(_layer_mid)

	_layer_near = Control.new()
	_layer_near.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer_near.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer_near.z_index = -10
	add_child(_layer_near)


func _process(delta: float) -> void:
	# Safety: if background never drew after 3 frames, force a draw attempt
	if not _has_drawn:
		_frames_in_tree += 1
		if _frames_in_tree >= 3:
			var vp = get_viewport_rect().size
			if vp.x > 0 and vp.y > 0:
				print("[BG] Safety redraw triggered after %d frames (viewport: %s)" % [_frames_in_tree, vp])
				_draw_background_immediate()
				_has_drawn = true

	_parallax_time += delta
	if _layer_far and _layer_mid and _layer_near:
		_layer_far.position.x = sin(_parallax_time * PARALLAX_SPEED_FAR * 0.1) * PARALLAX_RANGE * 0.3
		_layer_mid.position.x = sin(_parallax_time * PARALLAX_SPEED_MID * 0.1) * PARALLAX_RANGE * 0.6
		_layer_near.position.x = sin(_parallax_time * PARALLAX_SPEED_NEAR * 0.1) * PARALLAX_RANGE
		if _unrest_amplitude > 0.0:
			_layer_far.position.y = sin(_parallax_time * 0.9) * _unrest_amplitude * 0.3
			_layer_mid.position.y = sin(_parallax_time * 0.9 + 0.7) * _unrest_amplitude * 0.6
			_layer_near.position.y = sin(_parallax_time * 0.9 + 1.4) * _unrest_amplitude

	if not _layered_anim.is_empty():
		_animate_layers()

	if _sky_rect and is_instance_valid(_sky_rect):
		var pulse = sin(_parallax_time * 0.4) * 0.025
		var brightness = 1.0 + pulse
		_sky_rect.modulate = Color(
			_sky_base_modulate.r * brightness,
			_sky_base_modulate.g * brightness,
			_sky_base_modulate.b * brightness,
			_sky_base_modulate.a
		)


## Dithering utility
static func _dither_blend(c1: Color, c2: Color, t: float, px: int, py: int) -> Color:
	"""Bayer-dithered blend between two colors — SNES-authentic transition"""
	var threshold = BAYER_4X4[py % 4][px % 4]
	return c1 if t < threshold else c2


## Time-of-day palette tinting
func _apply_time_tint(palette: Dictionary) -> Dictionary:
	"""Apply time-of-day color shift to a palette copy"""
	if current_time_of_day == TimeOfDay.DAY:
		return palette
	var tint = TIME_TINTS[current_time_of_day]
	var tinted = {}
	for key in palette:
		var val = palette[key]
		if val is Color:
			var c = Color(
				clamp(val.r + tint["r"], 0.0, 1.0),
				clamp(val.g + tint["g"], 0.0, 1.0),
				clamp(val.b + tint["b"], 0.0, 1.0),
				val.a
			)
			if tint["brightness"] > 0:
				c = c.lightened(tint["brightness"])
			elif tint["brightness"] < 0:
				c = c.darkened(-tint["brightness"])
			tinted[key] = c
		else:
			tinted[key] = val
	return tinted


func set_time_of_day(time: TimeOfDay) -> void:
	"""Set the time of day and redraw background"""
	current_time_of_day = time
	if background_seed != 0:
		_rng.seed = background_seed
		_draw_background()


func set_terrain(terrain: TerrainType) -> void:
	"""Set the terrain type and redraw background with random seed"""
	current_terrain = terrain
	if background_seed == 0:
		background_seed = randi()
	_rng.seed = background_seed
	# Defer draw to next frame so viewport size is resolved
	if not is_inside_tree():
		await ready
	call_deferred("_draw_background")


func set_terrain_from_string(terrain_name: String) -> void:
	"""Set terrain from string name (for easy integration)"""
	set_terrain(terrain_named(terrain_name))


static func terrain_named(terrain_name: String) -> TerrainType:
	match terrain_name.to_lower():
		"plains", "overworld":
			return TerrainType.PLAINS
		"cave", "dungeon", "ice_cave", "dark_cave", "storm_cave", "lava_cave":
			return TerrainType.CAVE
		"forest", "woods":
			return TerrainType.FOREST
		"village", "town":
			return TerrainType.VILLAGE
		"boss":
			return TerrainType.BOSS
		"ice", "snow", "frozen":
			return TerrainType.ICE
		"desert", "sand":
			return TerrainType.DESERT
		"swamp", "marsh", "bog":
			return TerrainType.SWAMP
		"coast", "beach", "shore":
			return TerrainType.COAST
		"volcanic", "lava", "fire":
			return TerrainType.VOLCANIC
		"suburban", "urban":
			return TerrainType.SUBURBAN
		"steampunk", "clockwork":
			return TerrainType.STEAMPUNK
		"industrial", "factory":
			return TerrainType.INDUSTRIAL
		"digital", "cyber", "neon":
			return TerrainType.DIGITAL
		"void", "abstract", "ethereal":
			return TerrainType.ABSTRACT
	return TerrainType.PLAINS


func _draw_background() -> void:
	"""Draw the background based on current terrain"""
	if _has_drawn:
		_crossfade_to_new_background()
		return
	_has_drawn = true
	_draw_background_immediate()


func _crossfade_to_new_background() -> void:
	"""Fade out existing background, redraw, then fade back in"""
	if _transition_tween and _transition_tween.is_valid():
		_transition_tween.kill()
	_transition_tween = create_tween()
	_transition_tween.tween_property(self, "modulate:a", 0.0, 0.18)
	_transition_tween.tween_callback(_draw_background_immediate)
	_transition_tween.tween_property(self, "modulate:a", 1.0, 0.22)


func _draw_background_immediate() -> void:
	"""Immediately clear and redraw the background without any transition"""
	_sky_rect = null
	_sky_base_modulate = Color.WHITE
	_using_artist_backdrop = false
	_layered_anim.clear()
	if _layered_root and is_instance_valid(_layered_root):
		_layered_root.queue_free()
	_layered_root = null

	# Clear artist backdrop if present
	if _artist_backdrop_rect and is_instance_valid(_artist_backdrop_rect):
		_artist_backdrop_rect.queue_free()
		_artist_backdrop_rect = null

	# Clear existing elements
	for element in _background_elements:
		if is_instance_valid(element):
			element.queue_free()
	_background_elements.clear()

	# Clear direct children (gradient rects, horizon, stars) but keep layers
	for child in get_children():
		if child != _layer_far and child != _layer_mid and child != _layer_near:
			child.queue_free()

	# Clear layer children (but not the layers themselves)
	if _layer_far:
		for child in _layer_far.get_children():
			child.queue_free()
	if _layer_mid:
		for child in _layer_mid.get_children():
			child.queue_free()
	if _layer_near:
		for child in _layer_near.get_children():
			child.queue_free()

	# Ensure layers exist
	if not _layer_far:
		_setup_layers()

	# Ensure this control fills its parent (belt-and-suspenders for code-created Controls)
	var vp = get_viewport_rect().size
	if vp.x > 0 and vp.y > 0:
		size = vp

	if _try_load_layered_backdrop():
		print("[BG] Layered backdrop loaded for terrain %d, scale=%d" % [current_terrain, _layered_scale])
		return

	# Try artist backdrop first — if available, skip procedural generation
	if _try_load_artist_backdrop():
		print("[BG] Artist backdrop loaded for terrain %d, size=%s" % [current_terrain, size])
		return

	var viewport_size = get_viewport_rect().size
	print("[BG] Drawing procedural background — terrain=%d, viewport=%s, bg_size=%s" % [current_terrain, viewport_size, size])
	if viewport_size.x == 0 or viewport_size.y == 0:
		# Viewport not ready yet — retry next frame
		print("[BG] Viewport size is zero, deferring draw")
		_has_drawn = false
		call_deferred("_draw_background")
		return
	var base_palette = TERRAIN_PALETTES.get(current_terrain, TERRAIN_PALETTES[TerrainType.PLAINS])
	var palette = _apply_time_tint(base_palette)

	# Draw gradient background (directly on this control, behind layers)
	_draw_gradient(viewport_size, palette)

	# Night stars
	if current_time_of_day == TimeOfDay.NIGHT:
		_draw_stars(viewport_size, palette)

	# Draw terrain-specific elements into layers
	match current_terrain:
		TerrainType.PLAINS:
			_draw_plains_elements(viewport_size, palette)
		TerrainType.CAVE:
			_draw_cave_elements(viewport_size, palette)
		TerrainType.FOREST:
			_draw_forest_elements(viewport_size, palette)
		TerrainType.VILLAGE:
			_draw_village_elements(viewport_size, palette)
		TerrainType.BOSS:
			_draw_boss_elements(viewport_size, palette)

	# Ambient particles for all terrains
	_spawn_ambient_particles(viewport_size, palette)


func _try_load_artist_backdrop() -> bool:
	"""Try to load an artist-made backdrop image for the current terrain.
	Returns true if loaded, false to fall through to procedural generation."""
	var path = BACKDROP_PATHS.get(current_terrain, "")
	if path == "" or not ResourceLoader.exists(path):
		print("[BG] No artist backdrop for terrain %d (path=%s, exists=%s)" % [current_terrain, path, ResourceLoader.exists(path) if path != "" else false])
		return false

	var tex = load(path) as Texture2D
	if not tex:
		print("[BG] Failed to load artist backdrop texture: %s" % path)
		return false

	_artist_backdrop_rect = TextureRect.new()
	_artist_backdrop_rect.texture = tex
	_artist_backdrop_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_artist_backdrop_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_artist_backdrop_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_artist_backdrop_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	## Cover the screen at a WHOLE-number scale, so every source pixel is the same size on screen (2.8125x made them 2 or 3 px)
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1280, 720)
	var native := tex.get_size()
	_artist_scale = integer_cover_scale(native, vp)
	_artist_backdrop_rect.size = native * _artist_scale
	_artist_backdrop_rect.position = ((vp - native * _artist_scale) * 0.5).floor()
	add_child(_artist_backdrop_rect)
	move_child(_artist_backdrop_rect, 0)

	# Apply time-of-day tinting to artist backdrops
	var tint_data = TIME_TINTS.get(current_time_of_day, TIME_TINTS[TimeOfDay.DAY])
	var tint = Color(
		1.0 + tint_data["r"],
		1.0 + tint_data["g"],
		1.0 + tint_data["b"],
		1.0
	) * (1.0 + tint_data["brightness"])
	_artist_backdrop_rect.modulate = tint
	if current_terrain == TerrainType.BOSS and native == Vector2(320, 180):
		_add_arena_haze()
	if not _low_memory() and AMBIENT_DRIFT.has(current_terrain):
		var motes := PaintedMotes.new()
		motes.name = "PaintedMotes"
		motes.scale = Vector2.ONE * _artist_scale
		motes.extent = native
		motes.velocity = AMBIENT_DRIFT[current_terrain]
		motes.palette = AMBIENT_PALETTES[current_terrain]
		_artist_backdrop_rect.add_child(motes)

	_sky_rect = _artist_backdrop_rect
	_sky_base_modulate = tint
	_using_artist_backdrop = true
	return true


## The shared duel painting has two dark pillars against a red sky. Soften their
## straight joins with low, dithered haze, stopping at the checkerboard floor.
const HAZE_TOP := 44
const ARENA_FLOOR := 130
const HAZE_WIDTH := 64
static var _arena_haze: ImageTexture


static func arena_haze_image() -> Image:
	var img := Image.create(HAZE_WIDTH, ARENA_FLOOR - HAZE_TOP, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for y in img.get_height():
		var height := float(y) / (img.get_height() - 1)
		for x in HAZE_WIDTH:
			var inward := 1.0 - smoothstep(28.0, 63.0, x)
			var density := smoothstep(0.0, 22.0, x) * inward * smoothstep(0.0, 0.72, height)
			## Four opacity steps, staggered on the painting's pixel grid.
			var steps := floorf(density * 4.0 + BAYER_4X4[y % 4][x % 4])
			img.set_pixel(x, y, Color(0.125 + 0.063 * height, 0.063, 0.063, steps * 0.1875))
	return img


func _add_arena_haze() -> void:
	if _arena_haze == null:
		_arena_haze = ImageTexture.create_from_image(arena_haze_image())
	for right in [false, true]:
		var mist := Sprite2D.new()
		mist.centered = false
		mist.texture = _arena_haze
		mist.flip_h = right
		mist.scale = Vector2.ONE * _artist_scale
		mist.position = Vector2(320 - HAZE_WIDTH if right else 0, HAZE_TOP) * _artist_scale
		_artist_backdrop_rect.add_child(mist)


## Pixels per second on the source painting. The other depth moves at half speed.
const AMBIENT_DRIFT = {
	TerrainType.ICE: Vector2(-3, 8),
	TerrainType.VOLCANIC: Vector2(2, -9),
	TerrainType.SWAMP: Vector2(1, -2),
	TerrainType.FOREST: Vector2(-2, -2),
	TerrainType.DESERT: Vector2(-12, 1),
	TerrainType.DIGITAL: Vector2(0, 12),
}
const AMBIENT_PALETTES = {
	TerrainType.ICE: [Color8(176, 208, 232), Color8(248, 248, 248)],
	TerrainType.VOLCANIC: [Color8(200, 64, 32), Color8(248, 176, 64)],
	TerrainType.SWAMP: [Color8(96, 144, 80), Color8(208, 240, 112)],
	TerrainType.FOREST: [Color8(128, 168, 80), Color8(240, 232, 120)],
	TerrainType.DESERT: [Color8(192, 136, 72), Color8(248, 216, 144)],
	TerrainType.DIGITAL: [Color8(40, 120, 160), Color8(88, 232, 240)],
}


## One draw list, inheriting the painting's tint, crop and lifetime. No battle RNG.
class PaintedMotes extends Node2D:
	var extent: Vector2
	var velocity: Vector2
	var palette: Array
	var elapsed := 0.0
	var tick := 0

	func _process(delta: float) -> void:
		elapsed += delta
		var next := floori(elapsed * 8.0)
		if next != tick:
			tick = next
			queue_redraw()

	func pixel_at(i: int) -> Vector2:
		var t := tick / 8.0 * (0.5 if i % 2 == 0 else 1.0)
		var pos := Vector2(i * 137, i * 71) + velocity * t
		if velocity.x != 0:
			pos.x += 3.0 * sin(t + i)
		return pos.posmodv(extent).floor()

	func _draw() -> void:
		for i in 24:
			var phase := (tick + i * 13) % 48
			var bright := phase >= 20 and phase < 28
			var pos := pixel_at(i)
			draw_rect(Rect2(pos, Vector2.ONE), palette[1 if bright else 0])
			if bright and i % 2 == 1:
				var tail := Vector2.RIGHT if absf(velocity.x) > absf(velocity.y) else Vector2.DOWN
				draw_rect(Rect2(pos - tail * velocity.sign(), Vector2.ONE), palette[0])


## The web build at ?lowmem=1 keeps the layered look but stops animating it.
static func _low_memory() -> bool:
	if not OS.has_feature("web"):
		return false
	var hit: Variant = JavaScriptBridge.eval("(new URLSearchParams(window.location.search)).get('lowmem') === '1'", true)
	return hit == true


static func load_layer_spec(folder: String) -> Dictionary:
	var f := FileAccess.open(folder + "layers.json", FileAccess.READ)
	if f == null:
		return {}
	var spec: Variant = JSON.parse_string(f.get_as_text())
	return spec if spec is Dictionary else {}


## A layer with `after` is drawn only once that story flag is set: Castle Harmonia is not seen from the village before Theron's reveal.
static func layer_is_revealed(layer: Dictionary) -> bool:
	var flag := str(layer.get("after", ""))
	if flag == "":
		return true
	var gs: Node = (Engine.get_main_loop() as SceneTree).root.get_node_or_null("GameState")
	return gs != null and bool(gs.game_constants.get(flag, false))


## Smallest whole-number scale at which the native art covers the viewport.
static func integer_cover_scale(native: Vector2, viewport: Vector2) -> int:
	if native.x <= 0.0 or native.y <= 0.0:
		return 1
	return maxi(1, int(ceil(maxf(viewport.x / native.x, viewport.y / native.y))))


static func layered_folder_for(terrain: int, source: String) -> String:
	var by_place: Dictionary = LAYERED_BY_SOURCE.get(terrain, {})
	return str(by_place.get(source, LAYERED_BACKDROPS.get(terrain, "")))


static func all_layered_folders() -> Array:
	var out: Array = LAYERED_BACKDROPS.values()
	for by_place in LAYERED_BY_SOURCE.values():
		for f in by_place.values():
			if not out.has(f):
				out.append(f)
	return out


## Every picture a battle at this terrain and place draws behind it, so BattlePreloader can read them ahead.
static func backdrop_files(terrain_name: String, source: String) -> PackedStringArray:
	var out := PackedStringArray()
	var terrain := terrain_named(terrain_name)
	var folder := layered_folder_for(terrain, source)
	if folder != "":
		for layer in load_layer_spec(folder).get("layers", []):
			if layer_is_revealed(layer):
				out.append(folder + str(layer.get("texture", "")))
	else:
		out.append(str(BACKDROP_PATHS.get(terrain, "")))
	return PackedStringArray(Array(out).filter(func(p): return p != "" and ResourceLoader.exists(p)))


func _try_load_layered_backdrop() -> bool:
	var folder := layered_folder_for(current_terrain, backdrop_source)
	if folder == "":
		return false
	var spec := load_layer_spec(folder)
	var native_arr: Array = spec.get("size", [])
	var layers: Array = spec.get("layers", [])
	if native_arr.size() != 2 or layers.is_empty():
		push_warning("[BG] layered backdrop %s has no usable layers.json" % folder)
		return false
	var native := Vector2(float(native_arr[0]), float(native_arr[1]))
	var vp := get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = Vector2(1280, 720)
	_layered_scale = integer_cover_scale(native, vp)
	var animate := not _low_memory()
	var root := Control.new()
	root.name = "LayeredBackdrop"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.clip_contents = true
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var origin := ((vp - native * _layered_scale) * 0.5).floor()
	for layer in layers:
		if not layer_is_revealed(layer):
			continue
		var tex := load(folder + str(layer.get("texture", ""))) as Texture2D
		if tex == null:
			push_warning("[BG] layered backdrop %s: missing %s" % [folder, layer.get("texture", "")])
			root.free()
			return false
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.centered = false
		sp.scale = Vector2(_layered_scale, _layered_scale)
		var frames := int(layer.get("frames", 1))
		var drift := float(layer.get("drift", 0.0))
		var drawn := drawn_region(tex, native, frames, drift)
		sp.region_enabled = true
		sp.region_rect = drawn
		sp.position = origin + Vector2(0.0 if drift != 0.0 or frames > 1 else drawn.position.x, drawn.position.y) * _layered_scale
		if drift != 0.0:
			sp.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		elif frames > 1:
			sp.hframes = frames
		root.add_child(sp)
		if animate and (drift != 0.0 or frames > 1):
			_layered_anim.append({"sprite": sp, "drift": drift, "frames": frames, "fps": float(layer.get("fps", 1.0)), "w": native.x})
	add_child(root)
	move_child(root, 0)
	_layered_root = root
	var tint_data = TIME_TINTS.get(current_time_of_day, TIME_TINTS[TimeOfDay.DAY])
	var tint = Color(1.0 + tint_data["r"], 1.0 + tint_data["g"], 1.0 + tint_data["b"], 1.0) * (1.0 + tint_data["brightness"])
	root.modulate = tint
	_sky_rect = null
	_sky_base_modulate = tint
	_using_artist_backdrop = true
	return true


## The part of a layer that has pixels: a mostly-clear layer drawn whole costs a full screen of fill per frame (Android TV, cowir-main 37305).
## Finding it reads the picture back from the GPU, which stalls a TV, so each layer is measured once and remembered.
static var _used_rects: Dictionary = {}


static func drawn_region(tex: Texture2D, native: Vector2, frames: int, drift: float) -> Rect2:
	var full := Rect2(Vector2.ZERO, Vector2(native.x * maxi(frames, 1), native.y) if drift == 0.0 else native)
	var used := _used_rect_of(tex)
	if not used.has_area():
		return full
	if drift != 0.0 or frames > 1:
		return Rect2(0.0, used.position.y, full.size.x, used.size.y)
	return used


static func _used_rect_of(tex: Texture2D) -> Rect2:
	var key := tex.resource_path if tex else ""
	if key != "" and _used_rects.has(key):
		return _used_rects[key]
	var img: Image = tex.get_image() if tex else null
	if img == null or img.is_empty():
		return Rect2()
	if img.is_compressed():
		img.decompress()
	var used := Rect2(img.get_used_rect())
	if key != "":
		_used_rects[key] = used
	return used


## Drift moves whole native pixels and frame strips step at their fps, so nothing shimmers between pixels.
func _animate_layers() -> void:
	for a in _layered_anim:
		var sp: Sprite2D = a["sprite"]
		if not is_instance_valid(sp):
			continue
		if a["drift"] != 0.0:
			sp.region_rect.position.x = fposmod(floorf(_parallax_time * a["drift"]), a["w"])
		elif a["frames"] > 1:
			sp.frame = int(_parallax_time * a["fps"]) % int(a["frames"])


func _add_to_layer(element: Node, layer: Control) -> void:
	"""Add an element to a specific depth layer"""
	layer.add_child(element)
	_background_elements.append(element)


func _draw_gradient(viewport_size: Vector2, palette: Dictionary) -> void:
	"""Draw SNES-quality dithered gradient background (cached)"""
	var cache_key = "%d_%d_%d_%d" % [current_terrain, current_time_of_day, int(viewport_size.x), int(viewport_size.y)]

	var sky_height = int(viewport_size.y * 0.65)
	var w = int(viewport_size.x)

	# Check cache for pre-rendered sky+ground textures
	if _gradient_cache.has(cache_key):
		var cached = _gradient_cache[cache_key]
		var sky_rect = TextureRect.new()
		sky_rect.texture = cached["sky_tex"]
		sky_rect.position = Vector2.ZERO
		sky_rect.size = Vector2(w, sky_height)
		sky_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sky_rect.stretch_mode = TextureRect.STRETCH_SCALE
		sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(sky_rect)
		_sky_rect = sky_rect
		_sky_base_modulate = Color.WHITE

		var ground_rect = TextureRect.new()
		ground_rect.texture = cached["ground_tex"]
		ground_rect.position = Vector2(0, sky_height)
		ground_rect.size = Vector2(w, int(viewport_size.y) - sky_height)
		ground_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ground_rect.stretch_mode = TextureRect.STRETCH_SCALE
		ground_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(ground_rect)
	else:
		var ground_height = int(viewport_size.y) - sky_height
		var sky_mid = palette.get("sky_mid", palette["sky_top"].lerp(palette["sky_bottom"], 0.5))

		# Render sky as a dithered image texture (authentic SNES banding)
		# Optimization: Bayer dither repeats every 4px in X, so generate a 4px-wide
		# strip per row and tile it across with blit_rect (reduces inner loop from w*h to 4*h)
		var sky_img = Image.create(w, sky_height, false, Image.FORMAT_RGBA8)
		var tile_strip = Image.create(4, 1, false, Image.FORMAT_RGBA8)
		for y in range(sky_height):
			var t = float(y) / max(sky_height - 1, 1)
			var c1: Color
			var c2: Color
			var local_t: float
			if t < 0.5:
				c1 = palette["sky_top"]
				c2 = sky_mid
				local_t = t * 2.0
			else:
				c1 = sky_mid
				c2 = palette["sky_bottom"]
				local_t = (t - 0.5) * 2.0
			# Generate the 4-pixel repeating strip for this row
			for x in range(4):
				tile_strip.set_pixel(x, 0, _dither_blend(c1, c2, local_t, x, y))
			# Tile across the full width
			for bx in range(0, w, 4):
				var copy_w = mini(4, w - bx)
				sky_img.blit_rect(tile_strip, Rect2i(0, 0, copy_w, 1), Vector2i(bx, y))

		var sky_tex = ImageTexture.create_from_image(sky_img)
		var sky_rect = TextureRect.new()
		sky_rect.texture = sky_tex
		sky_rect.position = Vector2.ZERO
		sky_rect.size = Vector2(w, sky_height)
		sky_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sky_rect.stretch_mode = TextureRect.STRETCH_SCALE
		sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(sky_rect)
		_sky_rect = sky_rect
		_sky_base_modulate = Color.WHITE

		# Ground as dithered image texture (same 4px tiling optimization)
		var ground_dark = palette.get("ground_dark", palette["ground"].darkened(0.2))
		var ground_light = palette.get("ground_light", palette["ground"].lightened(0.15))
		var ground_img = Image.create(w, ground_height, false, Image.FORMAT_RGBA8)
		for y in range(ground_height):
			var t = float(y) / max(ground_height - 1, 1)
			for x in range(4):
				tile_strip.set_pixel(x, 0, _dither_blend(ground_light, ground_dark, t, x, y))
			for bx in range(0, w, 4):
				var copy_w = mini(4, w - bx)
				ground_img.blit_rect(tile_strip, Rect2i(0, 0, copy_w, 1), Vector2i(bx, y))

		var ground_tex = ImageTexture.create_from_image(ground_img)
		var ground_rect = TextureRect.new()
		ground_rect.texture = ground_tex
		ground_rect.position = Vector2(0, sky_height)
		ground_rect.size = Vector2(w, ground_height)
		ground_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ground_rect.stretch_mode = TextureRect.STRETCH_SCALE
		ground_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(ground_rect)

		# Store in cache (evict oldest if full)
		if _gradient_cache.size() >= _GRADIENT_CACHE_MAX:
			_gradient_cache.erase(_gradient_cache.keys()[0])
		_gradient_cache[cache_key] = {"sky_tex": sky_tex, "ground_tex": ground_tex}

	# Horizon glow line (wider for dawn/dusk)
	var horizon_color = palette.get("horizon", palette["sky_bottom"].lightened(0.2))
	var horizon_h = 6
	var horizon_dim_h = 3
	if current_time_of_day == TimeOfDay.DAWN or current_time_of_day == TimeOfDay.DUSK:
		horizon_color = horizon_color.lightened(0.12)
		horizon_h = 10
		horizon_dim_h = 5
	var horizon = ColorRect.new()
	horizon.color = horizon_color
	horizon.position = Vector2(0, sky_height - horizon_h / 2)
	horizon.size = Vector2(viewport_size.x, horizon_h)
	horizon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(horizon)
	var horizon_dim = ColorRect.new()
	horizon_dim.color = horizon_color.darkened(0.15)
	horizon_dim.position = Vector2(0, sky_height + horizon_h / 2)
	horizon_dim.size = Vector2(viewport_size.x, horizon_dim_h)
	horizon_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(horizon_dim)


func _draw_plains_elements(viewport_size: Vector2, palette: Dictionary) -> void:
	"""Draw plains background elements - rolling hills, grass, flowers, clouds"""
	# Far layer: distant hills with seed-based variation (extra width for parallax)
	for i in range(3):
		var x_offset = _rng.randf_range(-0.05, 0.05)
		var hill = _create_hill(
			Vector2(viewport_size.x * (0.2 + i * 0.3 + x_offset), viewport_size.y * 0.6),
			Vector2(_rng.randf_range(180, 260), _rng.randf_range(60, 100)),
			palette["accent"].darkened(0.2 + i * 0.1)
		)
		_add_to_layer(hill, _layer_far)

	# Far layer: wispy clouds with drift
	for i in range(_rng.randi_range(2, 4)):
		var cloud_pos = Vector2(_rng.randf_range(-30, viewport_size.x + 30), viewport_size.y * _rng.randf_range(0.08, 0.25))
		var cloud = _create_cloud(cloud_pos, palette["sky_bottom"].lightened(0.15))
		_add_to_layer(cloud, _layer_far)
		_add_cloud_drift(cloud, cloud_pos, viewport_size)

	# Mid layer: scattered grass tufts
	for i in range(8):
		var grass = _create_grass_tuft(
			Vector2(_rng.randf_range(50, viewport_size.x - 50), viewport_size.y * _rng.randf_range(0.75, 0.9)),
			palette["accent"]
		)
		_add_to_layer(grass, _layer_mid)

	# Near layer: wildflowers scattered in foreground
	for i in range(_rng.randi_range(4, 8)):
		var flower = _create_flower(
			Vector2(_rng.randf_range(30, viewport_size.x - 30), viewport_size.y * _rng.randf_range(0.82, 0.95)),
			palette["accent"]
		)
		_add_to_layer(flower, _layer_near)

	# Near layer: wind-swept grass blades (larger, foreground)
	for i in range(_rng.randi_range(3, 5)):
		var tall_grass = _create_grass_tuft(
			Vector2(_rng.randf_range(20, viewport_size.x - 20), viewport_size.y * _rng.randf_range(0.88, 0.96)),
			palette["accent"].lightened(0.1)
		)
		_add_to_layer(tall_grass, _layer_near)


func _draw_cave_elements(viewport_size: Vector2, palette: Dictionary) -> void:
	"""Draw cave background elements - stalactites, crystals, light rays"""
	# Far layer: stalactites from ceiling
	for i in range(6):
		var x_jitter = _rng.randf_range(-0.03, 0.03)
		var stalactite = _create_stalactite(
			Vector2(viewport_size.x * (0.1 + i * 0.15 + x_jitter), 0),
			_rng.randf_range(60, 120),
			palette["accent"]
		)
		_add_to_layer(stalactite, _layer_far)

	# Far layer: glowing crystals on walls
	var crystal_color = palette.get("crystal", palette["accent"].lightened(0.3))
	for i in range(_rng.randi_range(2, 5)):
		var crystal = _create_crystal(
			Vector2(_rng.randf_range(30, viewport_size.x - 30), viewport_size.y * _rng.randf_range(0.4, 0.7)),
			crystal_color
		)
		_add_to_layer(crystal, _layer_far)

	# Mid layer: stalagmites from ground
	for i in range(5):
		var x_jitter = _rng.randf_range(-0.02, 0.02)
		var stalagmite = _create_stalagmite(
			Vector2(viewport_size.x * (0.05 + i * 0.2 + x_jitter), viewport_size.y),
			_rng.randf_range(40, 80),
			palette["accent"]
		)
		_add_to_layer(stalagmite, _layer_mid)

	# Mid layer: dim light rays from above (atmospheric)
	for i in range(_rng.randi_range(1, 3)):
		var ray = _create_light_ray(
			Vector2(_rng.randf_range(80, viewport_size.x - 80), 0),
			viewport_size.y * _rng.randf_range(0.4, 0.7),
			palette["accent"].lightened(0.2)
		)
		_add_to_layer(ray, _layer_mid)

	# Near layer: rock formations
	for i in range(3):
		var rock = _create_rock(
			Vector2(_rng.randf_range(50, viewport_size.x - 50), viewport_size.y * 0.85),
			Vector2(_rng.randf_range(30, 50), _rng.randf_range(20, 40)),
			palette["ground"].lightened(0.1)
		)
		_add_to_layer(rock, _layer_near)


func _draw_forest_elements(viewport_size: Vector2, palette: Dictionary) -> void:
	"""Draw forest background elements - tree silhouettes, fireflies, fallen logs, mushrooms"""
	# Far layer: background trees (darker, smaller, dense canopy)
	for i in range(8):
		var x_jitter = _rng.randf_range(-0.02, 0.02)
		var tree = _create_tree_silhouette(
			Vector2(viewport_size.x * (i * 0.12 + x_jitter), viewport_size.y * 0.5),
			_rng.randf_range(80, 120),
			palette["sky_bottom"].darkened(0.3)
		)
		_add_to_layer(tree, _layer_far)

	# Far layer: fireflies drifting among the trees
	for i in range(_rng.randi_range(4, 8)):
		var firefly = _create_firefly(
			Vector2(_rng.randf_range(40, viewport_size.x - 40), viewport_size.y * _rng.randf_range(0.25, 0.55)),
			palette["accent"].lightened(0.5)
		)
		_add_to_layer(firefly, _layer_far)

	# Mid layer: foreground trees (larger, slightly lighter)
	for i in range(5):
		var x_jitter = _rng.randf_range(-0.05, 0.05)
		var tree = _create_tree_silhouette(
			Vector2(viewport_size.x * (i * 0.22 + x_jitter), viewport_size.y * 0.6),
			_rng.randf_range(120, 160),
			palette["accent"].darkened(0.2)
		)
		_add_to_layer(tree, _layer_mid)

	# Mid layer: fallen logs on ground
	for i in range(_rng.randi_range(1, 3)):
		var log = _create_fallen_log(
			Vector2(_rng.randf_range(60, viewport_size.x - 60), viewport_size.y * _rng.randf_range(0.78, 0.88)),
			palette.get("trunk", palette["accent"].darkened(0.3))
		)
		_add_to_layer(log, _layer_mid)

	# Near layer: mushrooms growing on forest floor
	for i in range(_rng.randi_range(3, 6)):
		var mushroom = _create_mushroom(
			Vector2(_rng.randf_range(30, viewport_size.x - 30), viewport_size.y * _rng.randf_range(0.85, 0.95)),
			palette["accent"]
		)
		_add_to_layer(mushroom, _layer_near)

	# Near layer: grass tufts on forest floor
	for i in range(_rng.randi_range(4, 7)):
		var grass = _create_grass_tuft(
			Vector2(_rng.randf_range(20, viewport_size.x - 20), viewport_size.y * _rng.randf_range(0.88, 0.96)),
			palette["accent"].darkened(0.1)
		)
		_add_to_layer(grass, _layer_near)


func _draw_village_elements(viewport_size: Vector2, palette: Dictionary) -> void:
	"""Draw village background elements - buildings, lamp posts, smoke, cobblestones, flower boxes"""
	# Far layer: building silhouettes
	var building_positions = [0.1, 0.3, 0.5, 0.7, 0.85]
	for i in range(building_positions.size()):
		var pos_x = viewport_size.x * building_positions[i]
		var building = _create_building(
			Vector2(pos_x, viewport_size.y * 0.55),
			Vector2(_rng.randf_range(60, 100), _rng.randf_range(80, 140)),
			palette["accent"].darkened(0.1 + _rng.randf_range(0.0, 0.1))
		)
		_add_to_layer(building, _layer_far)

	# Far layer: chimney smoke wisps rising from buildings
	for i in range(_rng.randi_range(2, 4)):
		var smoke = _create_smoke_wisp(
			Vector2(viewport_size.x * building_positions[_rng.randi_range(0, building_positions.size() - 1)],
				viewport_size.y * _rng.randf_range(0.12, 0.30)),
			palette["sky_bottom"].lightened(0.08)
		)
		_add_to_layer(smoke, _layer_far)

	# Mid layer: lamp posts
	for i in range(2):
		var lamp = _create_lamp_post(
			Vector2(viewport_size.x * (0.25 + i * 0.5), viewport_size.y * 0.75),
			palette["accent"]
		)
		_add_to_layer(lamp, _layer_mid)

	# Near layer: cobblestone patches on ground
	for i in range(_rng.randi_range(2, 4)):
		var cobble = _create_cobblestones(
			Vector2(_rng.randf_range(40, viewport_size.x - 40), viewport_size.y * _rng.randf_range(0.82, 0.94)),
			palette["ground"].lightened(0.08)
		)
		_add_to_layer(cobble, _layer_near)

	# Near layer: flower boxes at building bases
	for i in range(_rng.randi_range(2, 4)):
		var idx = _rng.randi_range(0, building_positions.size() - 1)
		var fbox = _create_flower_box(
			Vector2(viewport_size.x * building_positions[idx] + _rng.randf_range(-10, 10),
				viewport_size.y * _rng.randf_range(0.78, 0.84)),
			palette["accent"]
		)
		_add_to_layer(fbox, _layer_near)


func _draw_boss_elements(viewport_size: Vector2, palette: Dictionary) -> void:
	"""Draw boss arena background - dramatic lighting, debris, arcane circles, lightning"""
	# Far layer: ominous pillars
	for i in range(4):
		var x_jitter = _rng.randf_range(-0.02, 0.02)
		var pillar = _create_pillar(
			Vector2(viewport_size.x * (0.1 + i * 0.28 + x_jitter), viewport_size.y * 0.3),
			Vector2(30, _rng.randf_range(180, 220)),
			palette["accent"]
		)
		_add_to_layer(pillar, _layer_far)

	# Far layer: arcane circle on the ground (ritual glyph)
	var glow_color = palette.get("glow", palette["accent"].lightened(0.3))
	var arcane = _create_arcane_circle(
		Vector2(viewport_size.x * 0.5, viewport_size.y * 0.78),
		glow_color
	)
	_add_to_layer(arcane, _layer_far)

	# Mid layer: lightning cracks in the sky
	for i in range(_rng.randi_range(1, 3)):
		var bolt = _create_lightning_crack(
			Vector2(_rng.randf_range(60, viewport_size.x - 60), _rng.randf_range(10, viewport_size.y * 0.3)),
			_rng.randf_range(60, 140),
			glow_color
		)
		_add_to_layer(bolt, _layer_mid)

	# Mid layer: energy particles/effects
	for i in range(10):
		var particle = _create_energy_particle(
			Vector2(_rng.randf_range(50, viewport_size.x - 50), _rng.randf_range(100, viewport_size.y - 100)),
			palette["sky_bottom"].lightened(0.3)
		)
		_add_to_layer(particle, _layer_mid)

	# Near layer: debris/rubble scattered on ground
	for i in range(_rng.randi_range(3, 6)):
		var debris = _create_debris(
			Vector2(_rng.randf_range(30, viewport_size.x - 30), viewport_size.y * _rng.randf_range(0.84, 0.96)),
			palette["ground"].lightened(0.05)
		)
		_add_to_layer(debris, _layer_near)


## Element creation helpers - SNES-quality pixel-art rendered elements


func _create_hill(pos: Vector2, hill_size: Vector2, color: Color) -> TextureRect:
	"""Create a rounded hill with gradient shading (pixel-art rendered)"""
	var w = int(hill_size.x)
	var h = int(hill_size.y)
	var cache_key = "hill_%dx%d_%s" % [w, h, color.to_html()]

	var tex: ImageTexture
	if _element_texture_cache.has(cache_key):
		tex = _element_texture_cache[cache_key]
	else:
		var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))

		var cx = w / 2.0
		var light = color.lightened(0.15)
		var dark = color.darkened(0.2)
		var mid = color.darkened(0.08)

		# Draw elliptical hill with dithered shading zones
		for y in range(h):
			var t = float(y) / h  # 0 at top, 1 at bottom
			# Width at this scanline (parabolic arch)
			var half_width = cx * (1.0 - pow(1.0 - t, 2.0)) if t > 0.1 else cx * t * 5.0
			for x in range(w):
				var dx = abs(x - cx)
				if dx < half_width:
					var rel_x = dx / max(half_width, 1.0)
					# Dithered vertical shading zones
					var c: Color
					if t < 0.3:
						c = _dither_blend(light, color, t / 0.3, x, y)
					elif t < 0.6:
						c = _dither_blend(color, mid, (t - 0.3) / 0.3, x, y)
					else:
						c = mid
					# Dithered lateral shading
					if rel_x > 0.6:
						c = _dither_blend(c, dark, (rel_x - 0.6) / 0.4, x, y)
					elif rel_x < 0.35 and t < 0.5:
						c = _dither_blend(c, light, (0.35 - rel_x) / 0.35, x, y)
					img.set_pixel(x, y, c)
				# Soft edge fade
				elif dx < half_width + 2:
					img.set_pixel(x, y, Color(dark.r, dark.g, dark.b, 0.3))

		tex = ImageTexture.create_from_image(img)
		if _element_texture_cache.size() >= _ELEMENT_CACHE_MAX:
			_element_texture_cache.erase(_element_texture_cache.keys()[0])
		_element_texture_cache[cache_key] = tex

	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(hill_size.x / 2, 0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_grass_tuft(pos: Vector2, color: Color) -> TextureRect:
	"""Create a pixel-art grass tuft with multiple blades"""
	var w = 12
	var h = 16
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var light = color.lightened(0.25)
	var dark = color.darkened(0.15)

	# Draw 3-5 grass blades fanning out
	var blade_data = [
		[3, 15, -1],   # Left-leaning blade
		[5, 14, 0],    # Center blade
		[7, 15, 1],    # Right-leaning blade
		[4, 13, 0],    # Short center
		[8, 14, 1],    # Far right
	]
	for blade in blade_data:
		var bx = blade[0]
		var by = blade[1]
		var lean = blade[2]
		var blade_height = _rng.randi_range(5, 9)
		for i in range(blade_height):
			var px = bx + int(lean * i * 0.3)
			var py = by - i
			if px >= 0 and px < w and py >= 0 and py < h:
				var c = dark if i < 2 else (color if i < blade_height - 1 else light)
				img.set_pixel(px, py, c)

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_stalactite(pos: Vector2, height: float, color: Color) -> TextureRect:
	"""Create a pixel-art stalactite with shading and drip detail"""
	var w = int(height * 0.4)
	var h = int(height)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx = w / 2.0
	var light = color.lightened(0.15)
	var dark = color.darkened(0.25)
	var outline = color.darkened(0.4)

	for y in range(h):
		var t = float(y) / h  # 0=top (wide), 1=bottom (tip)
		var half_width = (w / 2.0) * (1.0 - t * 0.92)
		for x in range(w):
			var dx = abs(x - cx)
			if dx <= half_width:
				var rel_x = dx / max(half_width, 1.0)
				var c = color
				# Left highlight, right shadow
				if x < cx - half_width * 0.3:
					c = light
				elif x > cx + half_width * 0.3:
					c = dark
				# Tip gets darker
				if t > 0.85:
					c = c.darkened(0.1)
				# Texture noise
				if sin(x * 2.0 + y * 1.5) > 0.5:
					c = c.lightened(0.05)
				img.set_pixel(x, y, c)
			elif dx <= half_width + 1:
				img.set_pixel(x, y, outline)

	# Water drip at tip
	if h > 4:
		var tip_x = int(cx)
		img.set_pixel(tip_x, h - 1, light)
		img.set_pixel(tip_x, h - 2, color.lightened(0.2))

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, 0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_stalagmite(pos: Vector2, height: float, color: Color) -> TextureRect:
	"""Create a pixel-art stalagmite with mineral deposits"""
	var w = int(height * 0.4)
	var h = int(height)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx = w / 2.0
	var light = color.lightened(0.15)
	var dark = color.darkened(0.25)
	var outline = color.darkened(0.4)

	for y in range(h):
		var t = float(y) / h  # 0=top (tip), 1=bottom (wide)
		var half_width = (w / 2.0) * t
		for x in range(w):
			var dx = abs(x - cx)
			if dx <= half_width:
				var rel_x = dx / max(half_width, 1.0)
				var c = color
				# Left highlight, right shadow (light from upper-left)
				if x < cx - half_width * 0.3:
					c = light
				elif x > cx + half_width * 0.3:
					c = dark
				# Top tip is lighter (mineral deposits)
				if t < 0.15:
					c = light
				# Texture noise
				if sin(x * 1.8 + y * 2.2) > 0.4:
					c = c.darkened(0.05)
				img.set_pixel(x, y, c)
			elif dx <= half_width + 1 and half_width > 1:
				img.set_pixel(x, y, outline)

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, height)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_rock(pos: Vector2, rock_size: Vector2, color: Color) -> TextureRect:
	"""Create a pixel-art rock with shading and texture"""
	var w = int(rock_size.x)
	var h = int(rock_size.y)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx = w / 2.0
	var light = color.lightened(0.18)
	var dark = color.darkened(0.22)
	var outline = color.darkened(0.4)

	# Irregular rock shape (bumpy ellipse)
	for y in range(h):
		var t = float(y) / h
		# Base ellipse width with perturbation for irregular edges
		var bump = sin(y * 0.8) * 2.0 + sin(y * 1.5) * 1.5
		var half_width = (w / 2.0) * (1.0 - pow(t * 2.0 - 1.0, 2.0)) * 0.95 + bump
		for x in range(w):
			var dx = abs(x - cx)
			if dx <= half_width:
				var c = color
				# Multi-zone rock shading (light from upper-left)
				var norm_y = (t - 0.5) * 2.0
				var norm_x = (x - cx) / max(half_width, 1.0)
				if norm_y < -0.3 and norm_x < 0.2:
					c = light
				elif norm_y > 0.3 or norm_x > 0.5:
					c = dark
				# Rock texture noise
				var noise = sin(x * 2.5 + y * 1.8) * cos(x * 1.2 - y * 0.9) * 0.5
				if noise > 0.25:
					c = c.lightened(0.06)
				elif noise < -0.25:
					c = c.darkened(0.06)
				img.set_pixel(x, y, c)
			elif dx <= half_width + 1 and half_width > 2:
				img.set_pixel(x, y, outline)

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(rock_size.x / 2, rock_size.y)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_tree_silhouette(pos: Vector2, height: float, color: Color) -> TextureRect:
	"""Create a pixel-art tree silhouette with layered canopy and trunk"""
	var w = int(height * 0.7)
	var h = int(height)
	var cache_key = "tree_%dx%d_%s" % [w, h, color.to_html()]

	var tex: ImageTexture
	if _element_texture_cache.has(cache_key):
		tex = _element_texture_cache[cache_key]
	else:
		var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))

		var cx = w / 2.0
		var trunk_color = color.darkened(0.25)
		var trunk_light = color.darkened(0.15)
		var canopy_light = color.lightened(0.08)
		var canopy_dark = color.darkened(0.15)
		var outline = color.darkened(0.35)

		# Trunk (centered, tapers upward)
		var trunk_bottom = h - 1
		var trunk_top = int(h * 0.55)
		var trunk_half_w = int(height * 0.04) + 1
		for y in range(trunk_top, trunk_bottom + 1):
			var taper = float(y - trunk_top) / float(trunk_bottom - trunk_top)
			var tw = int(trunk_half_w * (0.7 + taper * 0.3))
			for dx in range(-tw - 1, tw + 2):
				var x = int(cx) + dx
				if x >= 0 and x < w:
					if abs(dx) == tw + 1:
						img.set_pixel(x, y, outline)
					elif dx < 0:
						img.set_pixel(x, y, trunk_light)
					else:
						img.set_pixel(x, y, trunk_color)

		# Canopy - 3 overlapping ellipses for layered look
		var canopy_layers = [
			[cx, h * 0.25, w * 0.45, h * 0.28],  # Top (smallest)
			[cx - 2, h * 0.38, w * 0.42, h * 0.25],  # Middle-left
			[cx + 2, h * 0.42, w * 0.40, h * 0.22],  # Middle-right
		]
		for layer in canopy_layers:
			var lcx = layer[0]
			var lcy = layer[1]
			var lrx = layer[2]
			var lry = layer[3]
			for y in range(int(lcy - lry), int(lcy + lry)):
				for x in range(int(lcx - lrx), int(lcx + lrx)):
					if x < 0 or x >= w or y < 0 or y >= h:
						continue
					var dx = (x - lcx) / max(lrx, 1.0)
					var dy = (y - lcy) / max(lry, 1.0)
					var dist = sqrt(dx * dx + dy * dy)
					if dist < 0.85:
						# Dithered canopy shading: smooth top-to-bottom
						var shade_t = (dy + 1.0) / 2.0  # 0=top, 1=bottom
						var c: Color
						if shade_t < 0.4:
							c = _dither_blend(canopy_light, color, shade_t / 0.4, x, y)
						else:
							c = _dither_blend(color, canopy_dark, (shade_t - 0.4) / 0.6, x, y)
						# Leaf cluster texture
						var leaf = sin(x * 1.8 + y * 2.2) * 0.5
						if leaf > 0.3:
							c = c.lightened(0.04)
						elif leaf < -0.3:
							c = c.darkened(0.04)
						img.set_pixel(x, y, c)
					elif dist < 1.0:
						img.set_pixel(x, y, outline)

		tex = ImageTexture.create_from_image(img)
		if _element_texture_cache.size() >= _ELEMENT_CACHE_MAX:
			_element_texture_cache.erase(_element_texture_cache.keys()[0])
		_element_texture_cache[cache_key] = tex

	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_building(pos: Vector2, bld_size: Vector2, color: Color) -> TextureRect:
	"""Create a pixel-art building silhouette with roof, windows, and door"""
	var w = int(bld_size.x * 1.3)  # Extra for roof overhang
	var h = int(bld_size.y + bld_size.y * 0.3)  # Extra for roof
	var cache_key = "bld_%dx%d_%s" % [w, h, color.to_html()]

	var tex: ImageTexture
	if _element_texture_cache.has(cache_key):
		tex = _element_texture_cache[cache_key]
	else:
		var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))

		var light = color.lightened(0.12)
		var dark = color.darkened(0.2)
		var outline = color.darkened(0.4)
		var roof_color = color.darkened(0.25)
		var roof_light = color.darkened(0.1)
		var window_color = Color(0.9, 0.8, 0.4, 0.8)
		var window_bright = Color(1.0, 0.95, 0.7, 0.9)
		var door_color = color.darkened(0.35)

		var body_x = int((w - bld_size.x) / 2)
		var roof_h = int(bld_size.y * 0.3)
		var body_top = roof_h
		var body_bottom = h - 1

		# Roof (triangular / pitched)
		var roof_cx = w / 2.0
		for y in range(roof_h):
			var t = float(y) / roof_h
			var half_width = (w / 2.0) * t
			for x in range(w):
				var dx = abs(x - roof_cx)
				if dx <= half_width:
					var c = roof_color
					if x < roof_cx:
						c = roof_light  # Left side lit
					if y == 0 or abs(dx - half_width) < 1:
						c = outline
					img.set_pixel(x, y, c)

		# Building body with shading
		for y in range(body_top, body_bottom + 1):
			for x in range(body_x, body_x + int(bld_size.x)):
				if x >= 0 and x < w:
					var rel_x = float(x - body_x) / bld_size.x
					# Dithered wall shading: smooth left-to-right
					var c: Color
					if rel_x < 0.3:
						c = _dither_blend(light, color, rel_x / 0.3, x, y)
					elif rel_x > 0.7:
						c = _dither_blend(color, dark, (rel_x - 0.7) / 0.3, x, y)
					else:
						c = color
					# Wall texture (subtle brick lines)
					if (y - body_top) % 8 == 0:
						c = c.darkened(0.05)
					# Outline
					if x == body_x or x == body_x + int(bld_size.x) - 1:
						c = outline
					if y == body_bottom:
						c = outline
					img.set_pixel(x, y, c)

		# Windows (2x2 grid with frame and glow)
		var win_w = 8
		var win_h = 10
		for row in range(2):
			for col in range(2):
				var wx = body_x + int(bld_size.x * 0.2) + col * int(bld_size.x * 0.45)
				var wy = body_top + int(bld_size.y * 0.15) + row * int(bld_size.y * 0.35)
				for dy in range(win_h):
					for dx in range(win_w):
						var px = wx + dx
						var py = wy + dy
						if px >= 0 and px < w and py >= 0 and py < h:
							if dx == 0 or dx == win_w - 1 or dy == 0 or dy == win_h - 1:
								img.set_pixel(px, py, outline)  # Frame
							elif dx == win_w / 2 or dy == win_h / 2:
								img.set_pixel(px, py, outline)  # Cross-bar
							else:
								# Window glow (brighter near center)
								var wdist = abs(dx - win_w / 2.0) + abs(dy - win_h / 2.0)
								var c = window_color if wdist > 3 else window_bright
								img.set_pixel(px, py, c)

		# Door at bottom center
		var door_w = int(bld_size.x * 0.2)
		var door_h = int(bld_size.y * 0.25)
		var door_x = body_x + int(bld_size.x / 2) - door_w / 2
		var door_y = body_bottom - door_h
		for dy in range(door_h):
			for dx in range(door_w):
				var px = door_x + dx
				var py = door_y + dy
				if px >= 0 and px < w and py >= 0 and py < h:
					if dx == 0 or dx == door_w - 1 or dy == 0:
						img.set_pixel(px, py, outline)
					else:
						img.set_pixel(px, py, door_color)
		# Door knob
		var knob_x = door_x + door_w - 3
		var knob_y = door_y + door_h / 2
		if knob_x >= 0 and knob_x < w and knob_y >= 0 and knob_y < h:
			img.set_pixel(knob_x, knob_y, Color(0.7, 0.65, 0.4))

		tex = ImageTexture.create_from_image(img)
		if _element_texture_cache.size() >= _ELEMENT_CACHE_MAX:
			_element_texture_cache.erase(_element_texture_cache.keys()[0])
		_element_texture_cache[cache_key] = tex

	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_lamp_post(pos: Vector2, color: Color) -> TextureRect:
	"""Create a pixel-art lamp post with warm glow"""
	var w = 20
	var h = 56
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx = w / 2
	var post_color = color.darkened(0.3)
	var post_light = color.darkened(0.15)
	var outline = color.darkened(0.5)
	var lamp_warm = Color(1.0, 0.9, 0.55, 0.95)
	var lamp_glow = Color(1.0, 0.85, 0.4, 0.5)

	# Post shaft (thin, tapered)
	for y in range(12, h):
		var half_w = 2 if y < h - 6 else 3  # Wider base
		for dx in range(-half_w, half_w + 1):
			var x = cx + dx
			if x >= 0 and x < w:
				if abs(dx) == half_w:
					img.set_pixel(x, y, outline)
				elif dx < 0:
					img.set_pixel(x, y, post_light)
				else:
					img.set_pixel(x, y, post_color)

	# Lamp housing (hexagonal shape at top)
	for y in range(4, 14):
		var t = abs(y - 9.0) / 5.0
		var half_w = int(5 * (1.0 - t * 0.6))
		for dx in range(-half_w, half_w + 1):
			var x = cx + dx
			if x >= 0 and x < w:
				if abs(dx) == half_w or y == 4 or y == 13:
					img.set_pixel(x, y, outline)
				else:
					# Warm lamp light gradient
					var dist = abs(dx) / max(half_w, 1.0)
					var c = lamp_warm if dist < 0.5 else Color(0.9, 0.8, 0.5, 0.8)
					img.set_pixel(x, y, c)

	# Glow effect around lamp (semi-transparent)
	for y in range(0, 18):
		for x in range(0, w):
			var dx = abs(x - cx)
			var dy = abs(y - 9)
			var dist = sqrt(dx * dx + dy * dy)
			if dist > 5 and dist < 10:
				var alpha = (1.0 - (dist - 5) / 5.0) * 0.15
				if img.get_pixel(x, y).a < 0.01:  # Only on transparent pixels
					img.set_pixel(x, y, Color(lamp_glow.r, lamp_glow.g, lamp_glow.b, alpha))

	# Base plate
	for dx in range(-4, 5):
		var x = cx + dx
		if x >= 0 and x < w:
			img.set_pixel(x, h - 1, outline)
			img.set_pixel(x, h - 2, post_color)

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_pillar(pos: Vector2, pillar_size: Vector2, color: Color) -> TextureRect:
	"""Create a pixel-art dramatic pillar with shading and runes"""
	var w = int(pillar_size.x) + 10  # Extra for capital/base
	var h = int(pillar_size.y)
	var cache_key = "pillar_%dx%d_%s" % [w, h, color.to_html()]

	var tex: ImageTexture
	if _element_texture_cache.has(cache_key):
		tex = _element_texture_cache[cache_key]
	else:
		var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))

		var cx = w / 2.0
		var light = color.lightened(0.15)
		var dark = color.darkened(0.25)
		var outline = color.darkened(0.4)
		var rune_color = color.lightened(0.35)

		# Pillar shaft with cylindrical shading
		var shaft_half_w = int(pillar_size.x / 2)
		for y in range(int(h * 0.08), int(h * 0.92)):
			for dx in range(-shaft_half_w, shaft_half_w + 1):
				var x = int(cx) + dx
				if x >= 0 and x < w:
					var rel = float(dx + shaft_half_w) / float(shaft_half_w * 2)
					var c = color
					# Cylindrical shading (highlight left-center, shadow right)
					if rel < 0.2:
						c = dark
					elif rel < 0.4:
						c = color
					elif rel < 0.6:
						c = light  # Center highlight
					elif rel < 0.8:
						c = color
					else:
						c = dark
					# Fluting texture (vertical grooves)
					if int(dx) % 4 == 0 and abs(dx) > 2:
						c = c.darkened(0.08)
					img.set_pixel(x, y, c)
			# Outline
			if int(cx) - shaft_half_w - 1 >= 0:
				img.set_pixel(int(cx) - shaft_half_w - 1, y, outline)
			if int(cx) + shaft_half_w + 1 < w:
				img.set_pixel(int(cx) + shaft_half_w + 1, y, outline)

		# Capital (wider top)
		var cap_half_w = shaft_half_w + 3
		for y in range(0, int(h * 0.08)):
			for dx in range(-cap_half_w, cap_half_w + 1):
				var x = int(cx) + dx
				if x >= 0 and x < w:
					if abs(dx) == cap_half_w or y == 0:
						img.set_pixel(x, y, outline)
					elif dx < 0:
						img.set_pixel(x, y, light)
					else:
						img.set_pixel(x, y, color)

		# Base (wider bottom)
		for y in range(int(h * 0.92), h):
			for dx in range(-cap_half_w, cap_half_w + 1):
				var x = int(cx) + dx
				if x >= 0 and x < w:
					if abs(dx) == cap_half_w or y == h - 1:
						img.set_pixel(x, y, outline)
					else:
						img.set_pixel(x, y, dark)

		# Rune markings (glowing symbols scattered along shaft)
		for i in range(3):
			var ry = int(h * 0.2 + i * h * 0.25)
			for dx in range(-2, 3):
				var x = int(cx) + dx
				if x >= 0 and x < w and ry >= 0 and ry < h:
					if abs(dx) < 2:
						img.set_pixel(x, ry, rune_color)
					img.set_pixel(x, ry + 1, rune_color.darkened(0.15))

		tex = ImageTexture.create_from_image(img)
		if _element_texture_cache.size() >= _ELEMENT_CACHE_MAX:
			_element_texture_cache.erase(_element_texture_cache.keys()[0])
		_element_texture_cache[cache_key] = tex

	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, 0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_energy_particle(pos: Vector2, color: Color) -> TextureRect:
	"""Create a pixel-art energy particle with glow"""
	var particle_size = _rng.randi_range(6, 12)
	var img = Image.create(particle_size, particle_size, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx = particle_size / 2.0
	var cy = particle_size / 2.0
	var bright = color.lightened(0.4)

	# Radial gradient glow
	for y in range(particle_size):
		for x in range(particle_size):
			var dist = sqrt(pow(x - cx, 2) + pow(y - cy, 2))
			var max_r = particle_size / 2.0
			if dist < max_r:
				var t = dist / max_r
				var alpha = (1.0 - t * t) * 0.8
				var c = bright.lerp(color, t)
				img.set_pixel(x, y, Color(c.r, c.g, c.b, alpha))

	# Bright core
	img.set_pixel(int(cx), int(cy), Color(bright.r, bright.g, bright.b, 0.95))

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Animate particle floating
	var float_up = _rng.randf_range(1.5, 2.5)
	var float_down = _rng.randf_range(1.5, 2.5)
	var tween = create_tween()
	tween.set_loops()
	tween.tween_property(rect, "position:y", pos.y - 10, float_up)
	tween.tween_property(rect, "position:y", pos.y + 10, float_down)

	return rect


## New element helpers for seed-based terrain variety


func _create_cloud(pos: Vector2, color: Color) -> TextureRect:
	"""Create a wispy cloud with soft edges (SNES-style layered puffs)"""
	var w = _rng.randi_range(60, 110)
	var h = _rng.randi_range(18, 30)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx = w / 2.0
	var cy = h / 2.0
	var light = color.lightened(0.15)

	# Draw 3 overlapping ellipses for puffy cloud shape
	var puffs = [
		[cx - w * 0.2, cy, w * 0.30, h * 0.40],
		[cx, cy - h * 0.1, w * 0.38, h * 0.45],
		[cx + w * 0.2, cy + h * 0.05, w * 0.28, h * 0.38],
	]

	for puff in puffs:
		var pcx = puff[0]
		var pcy = puff[1]
		var prx = puff[2]
		var pry = puff[3]
		for y in range(h):
			for x in range(w):
				var dx = (x - pcx) / max(prx, 1.0)
				var dy = (y - pcy) / max(pry, 1.0)
				var dist = sqrt(dx * dx + dy * dy)
				if dist < 1.0:
					# Soft fade at edges
					var alpha = (1.0 - dist) * 0.5
					var c = light if dy < -0.2 else color
					var existing = img.get_pixel(x, y)
					if existing.a < alpha:
						img.set_pixel(x, y, Color(c.r, c.g, c.b, alpha))

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h / 2.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_flower(pos: Vector2, color: Color) -> TextureRect:
	"""Create a small pixel-art wildflower with stem and petals"""
	var w = 10
	var h = 14
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var stem_color = color.darkened(0.1)
	var stem_dark = color.darkened(0.3)
	# Random petal color (warm variations)
	var petal_hue = _rng.randf_range(0.0, 1.0)
	var petal_color: Color
	if petal_hue < 0.3:
		petal_color = Color(0.9, 0.3, 0.3)  # Red
	elif petal_hue < 0.6:
		petal_color = Color(0.9, 0.8, 0.2)  # Yellow
	else:
		petal_color = Color(0.7, 0.4, 0.9)  # Purple
	var petal_light = petal_color.lightened(0.3)
	var center_color = Color(0.95, 0.9, 0.3)

	var cx = w / 2

	# Stem (2px wide, slight lean)
	var lean = _rng.randi_range(-1, 1)
	for i in range(6):
		var sy = h - 1 - i
		var sx = cx + int(lean * i * 0.15)
		if sx >= 0 and sx < w and sy >= 0 and sy < h:
			img.set_pixel(sx, sy, stem_color if i > 1 else stem_dark)

	# Petals (4 directional + center)
	var flower_y = h - 7
	var flower_x = cx + int(lean * 5 * 0.15)
	var petal_offsets = [[-2, 0], [2, 0], [0, -2], [0, 2]]
	for offset in petal_offsets:
		var px = flower_x + offset[0]
		var py = flower_y + offset[1]
		if px >= 0 and px < w and py >= 0 and py < h:
			img.set_pixel(px, py, petal_color)
		# Inner petal (closer to center)
		var ipx = flower_x + int(offset[0] * 0.5)
		var ipy = flower_y + int(offset[1] * 0.5)
		if ipx >= 0 and ipx < w and ipy >= 0 and ipy < h:
			img.set_pixel(ipx, ipy, petal_light)
	# Center
	if flower_x >= 0 and flower_x < w and flower_y >= 0 and flower_y < h:
		img.set_pixel(flower_x, flower_y, center_color)

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_crystal(pos: Vector2, color: Color) -> TextureRect:
	"""Create a glowing crystal cluster on cave walls"""
	var w = _rng.randi_range(14, 22)
	var h = _rng.randi_range(20, 32)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var light = color.lightened(0.35)
	var mid = color.lightened(0.15)
	var dark = color.darkened(0.25)
	var outline = color.darkened(0.4)
	var glow = color.lightened(0.5)

	# Draw 2-3 crystal shards with faceted shading
	var shard_count = _rng.randi_range(2, 3)
	for s in range(shard_count):
		var sx = int(w * (0.2 + s * 0.3) + _rng.randf_range(-2, 2))
		var shard_h = int(h * _rng.randf_range(0.5, 0.9))
		var shard_w = _rng.randi_range(3, 6)
		var shard_top = h - shard_h

		for y in range(shard_top, h):
			var t = float(y - shard_top) / max(shard_h, 1)
			# Tapers toward top
			var half_w = int(shard_w * 0.5 * t)
			for dx in range(-half_w, half_w + 1):
				var px = sx + dx
				if px >= 0 and px < w and y >= 0 and y < h:
					if abs(dx) == half_w:
						img.set_pixel(px, y, outline)
					elif dx < 0:
						img.set_pixel(px, y, light)  # Left facet (lit)
					else:
						img.set_pixel(px, y, mid)    # Right facet
			# Tip highlight
			if y == shard_top and sx >= 0 and sx < w:
				img.set_pixel(sx, y, glow)

	# Soft glow aura around crystal base
	var base_cx = w / 2.0
	var base_cy = float(h) - 3.0
	for y in range(h):
		for x in range(w):
			var dist = sqrt(pow(x - base_cx, 2) + pow(y - base_cy, 2))
			if dist < 8 and dist > 3:
				var alpha = (1.0 - (dist - 3) / 5.0) * 0.15
				if img.get_pixel(x, y).a < 0.01:
					img.set_pixel(x, y, Color(glow.r, glow.g, glow.b, alpha))

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_light_ray(pos: Vector2, ray_length: float, color: Color) -> TextureRect:
	"""Create a diagonal light ray for cave atmosphere"""
	var w = int(ray_length * 0.4)
	var h = int(ray_length)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var lean = _rng.randf_range(-0.3, 0.3)

	# Draw a soft diagonal beam of light
	for y in range(h):
		var t = float(y) / max(h, 1)
		# Ray width narrows toward bottom, offset by lean
		var ray_w = int((1.0 - t * 0.6) * 6)
		var offset_x = int(lean * y)
		var cx = w / 2 + offset_x

		for dx in range(-ray_w, ray_w + 1):
			var px = cx + dx
			if px >= 0 and px < w:
				# Soft falloff from center
				var dist = abs(dx) / max(float(ray_w), 1.0)
				var alpha = (1.0 - dist) * (1.0 - t * 0.7) * 0.12
				if alpha > 0.01:
					img.set_pixel(px, y, Color(color.r, color.g, color.b, alpha))

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, 0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_firefly(pos: Vector2, color: Color) -> TextureRect:
	"""Create an animated firefly with pulsing glow"""
	var s = 8
	var img = Image.create(s, s, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx = s / 2.0
	var cy = s / 2.0
	var bright = Color(0.9, 1.0, 0.5, 0.9)

	# Tiny glow dot with soft aura
	for y in range(s):
		for x in range(s):
			var dist = sqrt(pow(x - cx, 2) + pow(y - cy, 2))
			if dist < 1.2:
				img.set_pixel(x, y, bright)
			elif dist < 3.5:
				var alpha = (1.0 - (dist - 1.2) / 2.3) * 0.35
				img.set_pixel(x, y, Color(color.r, color.g, color.b, alpha))

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(s / 2.0, s / 2.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Animate: gentle float + pulse
	var drift_x = _rng.randf_range(-15, 15)
	var drift_y = _rng.randf_range(-10, 10)
	var duration = _rng.randf_range(2.0, 4.0)
	var tween = create_tween()
	tween.set_loops()
	tween.tween_property(rect, "position", pos + Vector2(drift_x, drift_y), duration)
	tween.parallel().tween_property(rect, "modulate:a", 0.3, duration * 0.5)
	tween.tween_property(rect, "position", pos, duration)
	tween.parallel().tween_property(rect, "modulate:a", 1.0, duration * 0.5)

	return rect


func _create_fallen_log(pos: Vector2, color: Color) -> TextureRect:
	"""Create a horizontal fallen log on the forest floor"""
	var w = _rng.randi_range(50, 80)
	var h = _rng.randi_range(12, 18)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var light = color.lightened(0.15)
	var dark = color.darkened(0.2)
	var outline = color.darkened(0.4)
	var moss = Color(0.2, 0.4, 0.15)

	var cy = h / 2.0

	# Rounded cylindrical log with bark texture
	for y in range(h):
		var dy = abs(y - cy) / (h / 2.0)
		if dy > 1.0:
			continue
		var edge_squeeze = sqrt(1.0 - dy * dy)
		var x_start = int(w * 0.02 / edge_squeeze) if edge_squeeze > 0.1 else w / 2
		var x_end = w - x_start

		for x in range(x_start, x_end):
			var c = color
			# Cylindrical shading: top lighter, bottom darker
			if y < cy - h * 0.15:
				c = light
			elif y > cy + h * 0.15:
				c = dark
			# Bark texture
			if (x + y * 3) % 7 == 0:
				c = c.darkened(0.06)
			# Outline
			if y == int(cy - h / 2.0 * edge_squeeze) or y == int(cy + h / 2.0 * edge_squeeze) - 1:
				c = outline
			img.set_pixel(x, y, c)

	# Moss patches on top
	for i in range(_rng.randi_range(2, 5)):
		var mx = _rng.randi_range(5, w - 5)
		var my = int(cy - h * 0.3)
		for dx in range(-2, 3):
			for dy in range(-1, 2):
				var px = mx + dx
				var py = my + dy
				if px >= 0 and px < w and py >= 0 and py < h:
					if img.get_pixel(px, py).a > 0.1:
						img.set_pixel(px, py, moss.lightened(0.05 * abs(dx)))

	# Cross-section circles at ends
	for end_x in [2, w - 3]:
		for dy in range(-int(h * 0.3), int(h * 0.3)):
			var px = end_x
			var py = int(cy) + dy
			if px >= 0 and px < w and py >= 0 and py < h:
				img.set_pixel(px, py, dark)

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h / 2.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_mushroom(pos: Vector2, color: Color) -> TextureRect:
	"""Create a small pixel-art forest mushroom"""
	var w = _rng.randi_range(8, 14)
	var h = _rng.randi_range(10, 16)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Random mushroom cap color
	var cap_hue = _rng.randf_range(0.0, 1.0)
	var cap_color: Color
	if cap_hue < 0.4:
		cap_color = Color(0.7, 0.2, 0.15)  # Red/brown
	elif cap_hue < 0.7:
		cap_color = Color(0.85, 0.65, 0.2)  # Golden
	else:
		cap_color = Color(0.5, 0.3, 0.6)    # Purple
	var cap_light = cap_color.lightened(0.25)
	var cap_dark = cap_color.darkened(0.2)
	var stem_color = Color(0.85, 0.8, 0.7)
	var stem_dark = stem_color.darkened(0.15)
	var outline = cap_color.darkened(0.4)
	var spot_color = Color(0.95, 0.92, 0.85)

	var cx = w / 2.0
	var cap_h = int(h * 0.45)
	var stem_top = cap_h - 2

	# Stem (tapered)
	for y in range(stem_top, h):
		var t = float(y - stem_top) / max(h - stem_top, 1)
		var half_w = int(w * 0.12 + w * 0.06 * t)
		for dx in range(-half_w, half_w + 1):
			var px = int(cx) + dx
			if px >= 0 and px < w:
				if abs(dx) == half_w:
					img.set_pixel(px, y, outline)
				elif dx < 0:
					img.set_pixel(px, y, stem_color)
				else:
					img.set_pixel(px, y, stem_dark)

	# Cap (dome shape)
	var cap_cy = cap_h * 0.6
	var cap_rx = w * 0.45
	var cap_ry = float(cap_h) * 0.55
	for y in range(cap_h + 2):
		for x in range(w):
			var dx = (x - cx) / max(cap_rx, 1.0)
			var dy = (y - cap_cy) / max(cap_ry, 1.0)
			var dist = sqrt(dx * dx + dy * dy)
			if dist < 0.9:
				var c = cap_color
				if dy < -0.3:
					c = cap_light
				elif dy > 0.4:
					c = cap_dark
				img.set_pixel(x, y, c)
			elif dist < 1.0:
				img.set_pixel(x, y, outline)

	# Spots on cap
	for i in range(_rng.randi_range(1, 3)):
		var sx = int(cx + _rng.randf_range(-cap_rx * 0.5, cap_rx * 0.5))
		var sy = int(cap_cy + _rng.randf_range(-cap_ry * 0.3, cap_ry * 0.1))
		if sx >= 0 and sx < w and sy >= 0 and sy < h:
			img.set_pixel(sx, sy, spot_color)

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_smoke_wisp(pos: Vector2, color: Color) -> TextureRect:
	"""Create a gentle smoke wisp rising from a chimney"""
	var w = _rng.randi_range(20, 35)
	var h = _rng.randi_range(30, 50)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var cx = w / 2.0

	# Draw wispy smoke rising with S-curve
	for y in range(h):
		var t = float(y) / max(h, 1)
		# S-curve wobble
		var wobble = sin(t * 3.14 * 2.0 + _rng.randf_range(0, 3.14)) * (4.0 + t * 6.0)
		var radius = 2.0 + t * 5.0  # Expands as it rises (bottom=source, top=dissipated)
		var alpha = (1.0 - t) * 0.2  # Fades as it rises

		# Draw from bottom up (y=h-1 is source, y=0 is top)
		var draw_y = h - 1 - y
		for dx in range(int(-radius), int(radius) + 1):
			var px = int(cx + wobble) + dx
			if px >= 0 and px < w and draw_y >= 0 and draw_y < h:
				var dist = abs(dx) / max(radius, 1.0)
				var pixel_alpha = alpha * (1.0 - dist)
				if pixel_alpha > 0.01:
					img.set_pixel(px, draw_y, Color(color.r, color.g, color.b, pixel_alpha))

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Gentle upward drift animation
	var drift = _rng.randf_range(1.5, 3.0)
	var tween = create_tween()
	tween.set_loops()
	tween.tween_property(rect, "position:y", pos.y - h - 20, drift)
	tween.tween_property(rect, "modulate:a", 0.0, drift * 0.3)
	tween.tween_callback(func():
		rect.position.y = pos.y - h
		rect.modulate.a = 1.0
	)

	return rect


func _create_cobblestones(pos: Vector2, color: Color) -> TextureRect:
	"""Create a small patch of cobblestone ground detail"""
	var w = _rng.randi_range(24, 40)
	var h = _rng.randi_range(10, 16)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var light = color.lightened(0.12)
	var dark = color.darkened(0.15)
	var gap_color = color.darkened(0.35)

	# Draw irregular cobblestone grid
	var stone_w = _rng.randi_range(5, 8)
	var stone_h = _rng.randi_range(4, 6)

	for row in range(0, h, stone_h + 1):
		var x_offset = (row / (stone_h + 1)) % 2 * int(stone_w * 0.5)  # Brick-like offset
		for col in range(-1, w / stone_w + 1):
			var sx = col * (stone_w + 1) + x_offset
			for dy in range(stone_h):
				for dx in range(stone_w):
					var px = sx + dx
					var py = row + dy
					if px >= 0 and px < w and py >= 0 and py < h:
						if dx == 0 or dx == stone_w - 1 or dy == 0 or dy == stone_h - 1:
							img.set_pixel(px, py, gap_color)
						else:
							var c = color
							# Per-stone shading variation
							var stone_shade = sin(float(col * 17 + row * 7)) * 0.5
							if stone_shade > 0.2:
								c = light
							elif stone_shade < -0.2:
								c = dark
							img.set_pixel(px, py, c)

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h / 2.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_flower_box(pos: Vector2, color: Color) -> TextureRect:
	"""Create a window flower box with colorful flowers"""
	var w = _rng.randi_range(24, 36)
	var h = _rng.randi_range(14, 20)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var box_color = color.darkened(0.3)
	var box_light = color.darkened(0.15)
	var outline = color.darkened(0.5)
	var soil_color = Color(0.3, 0.22, 0.12)
	var leaf_color = Color(0.25, 0.45, 0.2)
	var leaf_light = leaf_color.lightened(0.2)

	# Box body (lower half)
	var box_top = int(h * 0.45)
	for y in range(box_top, h):
		for x in range(w):
			if x == 0 or x == w - 1 or y == box_top or y == h - 1:
				img.set_pixel(x, y, outline)
			elif x < w / 2:
				img.set_pixel(x, y, box_light)
			else:
				img.set_pixel(x, y, box_color)

	# Soil visible at top of box
	for x in range(2, w - 2):
		if box_top + 1 < h:
			img.set_pixel(x, box_top + 1, soil_color)

	# Flowers and leaves poking up
	var flower_count = _rng.randi_range(3, 5)
	for i in range(flower_count):
		var fx = int(w * 0.15 + i * (w * 0.7 / max(flower_count - 1, 1)))
		if fx >= w:
			fx = w - 2

		# Stem
		for sy in range(box_top - 3, box_top):
			if fx >= 0 and fx < w and sy >= 0 and sy < h:
				img.set_pixel(fx, sy, leaf_color)

		# Leaves
		if fx - 1 >= 0 and box_top - 1 >= 0 and box_top - 1 < h:
			img.set_pixel(fx - 1, box_top - 1, leaf_light)
		if fx + 1 < w and box_top - 2 >= 0 and box_top - 2 < h:
			img.set_pixel(fx + 1, box_top - 2, leaf_light)

		# Flower head
		var fy = box_top - 4
		var flower_hue = _rng.randf_range(0.0, 1.0)
		var fc: Color
		if flower_hue < 0.3:
			fc = Color(0.9, 0.3, 0.35)
		elif flower_hue < 0.6:
			fc = Color(0.95, 0.85, 0.3)
		else:
			fc = Color(0.8, 0.5, 0.9)

		for pdx in [-1, 0, 1]:
			for pdy in [-1, 0, 1]:
				var px = fx + pdx
				var py = fy + pdy
				if px >= 0 and px < w and py >= 0 and py < h:
					if pdx == 0 and pdy == 0:
						img.set_pixel(px, py, Color(0.95, 0.9, 0.3))  # Center
					elif abs(pdx) + abs(pdy) == 1:
						img.set_pixel(px, py, fc)  # Petals

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _create_arcane_circle(pos: Vector2, color: Color) -> TextureRect:
	"""Create a glowing arcane ritual circle on the ground"""
	var s = 120
	var img = Image.create(s, int(s * 0.4), true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var w = s
	var h = int(s * 0.4)
	var cx = w / 2.0
	var cy = h / 2.0
	var rx = w * 0.45
	var ry = h * 0.42  # Perspective-compressed ellipse
	var bright = color.lightened(0.3)

	# Outer ring
	for y in range(h):
		for x in range(w):
			var dx = (x - cx) / max(rx, 1.0)
			var dy = (y - cy) / max(ry, 1.0)
			var dist = sqrt(dx * dx + dy * dy)
			# Outer ring band
			if dist > 0.85 and dist < 1.0:
				var alpha = (1.0 - abs(dist - 0.925) / 0.075) * 0.4
				img.set_pixel(x, y, Color(color.r, color.g, color.b, alpha))
			# Inner ring band
			elif dist > 0.55 and dist < 0.65:
				var alpha = (1.0 - abs(dist - 0.6) / 0.05) * 0.25
				img.set_pixel(x, y, Color(color.r, color.g, color.b, alpha))

	# Glyphs at cardinal points (small bright dots)
	var glyph_angles = [0, 1.57, 3.14, 4.71]  # N, E, S, W
	for angle in glyph_angles:
		var gx = int(cx + cos(angle) * rx * 0.92)
		var gy = int(cy + sin(angle) * ry * 0.92)
		for gdx in range(-2, 3):
			for gdy in range(-1, 2):
				var px = gx + gdx
				var py = gy + gdy
				if px >= 0 and px < w and py >= 0 and py < h:
					img.set_pixel(px, py, Color(bright.r, bright.g, bright.b, 0.6))

	# Central pentagram hint (5-point star lines)
	var star_r = rx * 0.4
	var star_ry_scaled = ry * 0.4
	for i in range(5):
		var a1 = i * 1.2566 - 1.5708  # 72 degrees apart, start at top
		var a2 = ((i + 2) % 5) * 1.2566 - 1.5708  # Skip one point
		var x1 = int(cx + cos(a1) * star_r)
		var y1 = int(cy + sin(a1) * star_ry_scaled)
		var x2 = int(cx + cos(a2) * star_r)
		var y2 = int(cy + sin(a2) * star_ry_scaled)
		# Bresenham-style line
		var steps = max(abs(x2 - x1), abs(y2 - y1))
		if steps == 0:
			steps = 1
		for step in range(steps + 1):
			var t = float(step) / steps
			var lx = int(x1 + (x2 - x1) * t)
			var ly = int(y1 + (y2 - y1) * t)
			if lx >= 0 and lx < w and ly >= 0 and ly < h:
				img.set_pixel(lx, ly, Color(color.r, color.g, color.b, 0.3))

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h / 2.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Slow pulsing glow
	var pulse_dur = _rng.randf_range(2.0, 3.5)
	var tween = create_tween()
	tween.set_loops()
	tween.tween_property(rect, "modulate:a", 0.5, pulse_dur)
	tween.tween_property(rect, "modulate:a", 1.0, pulse_dur)

	return rect


func _create_lightning_crack(pos: Vector2, bolt_length: float, color: Color) -> TextureRect:
	"""Create a jagged lightning bolt crack in the sky"""
	var w = int(bolt_length * 0.6)
	var h = int(bolt_length)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var bright = color.lightened(0.5)
	var glow = color.lightened(0.3)

	# Generate jagged bolt path
	var bx = w / 2.0
	var by = 0.0
	var segments = _rng.randi_range(5, 9)
	var seg_h = float(h) / segments

	for seg in range(segments):
		var next_bx = bx + _rng.randf_range(-w * 0.25, w * 0.25)
		next_bx = clamp(next_bx, 3, w - 3)
		var next_by = by + seg_h

		# Draw segment with glow
		var dx = next_bx - bx
		var dy = next_by - by
		var steps = max(abs(int(dx)), abs(int(dy)))
		if steps == 0:
			steps = 1
		for i in range(steps + 1):
			var t = float(i) / steps
			var px = int(bx + dx * t)
			var py = int(by + dy * t)
			# Core bolt (bright white-ish)
			if px >= 0 and px < w and py >= 0 and py < h:
				img.set_pixel(px, py, Color(bright.r, bright.g, bright.b, 0.9))
			# Glow around bolt
			for gdx in [-1, 0, 1]:
				for gdy in [-1, 0, 1]:
					if gdx == 0 and gdy == 0:
						continue
					var gpx = px + gdx
					var gpy = py + gdy
					if gpx >= 0 and gpx < w and gpy >= 0 and gpy < h:
						if img.get_pixel(gpx, gpy).a < 0.3:
							img.set_pixel(gpx, gpy, Color(glow.r, glow.g, glow.b, 0.3))

		# Branch chance at each segment
		if _rng.randf() < 0.35 and seg > 0:
			var branch_len = _rng.randi_range(4, 12)
			var branch_dir = 1 if _rng.randf() > 0.5 else -1
			var bbx = bx
			var bby = by + seg_h * 0.5
			for bi in range(branch_len):
				bbx += branch_dir * _rng.randf_range(0.8, 2.0)
				bby += _rng.randf_range(0.5, 1.5)
				var bpx = int(bbx)
				var bpy = int(bby)
				if bpx >= 0 and bpx < w and bpy >= 0 and bpy < h:
					img.set_pixel(bpx, bpy, Color(glow.r, glow.g, glow.b, 0.6))

		bx = next_bx
		by = next_by

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, 0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Flash animation (appears then fades)
	var flash_dur = _rng.randf_range(3.0, 6.0)
	var tween = create_tween()
	tween.set_loops()
	rect.modulate.a = 0.0
	tween.tween_interval(flash_dur)
	tween.tween_property(rect, "modulate:a", 0.9, 0.05)
	tween.tween_property(rect, "modulate:a", 0.3, 0.1)
	tween.tween_property(rect, "modulate:a", 0.8, 0.05)
	tween.tween_property(rect, "modulate:a", 0.0, 0.4)

	return rect


func _create_debris(pos: Vector2, color: Color) -> TextureRect:
	"""Create scattered rubble/debris chunks on the ground"""
	var w = _rng.randi_range(14, 24)
	var h = _rng.randi_range(10, 16)
	var img = Image.create(w, h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var light = color.lightened(0.15)
	var dark = color.darkened(0.2)
	var outline = color.darkened(0.4)

	# Draw 2-4 irregular rock chunks
	var chunk_count = _rng.randi_range(2, 4)
	for c in range(chunk_count):
		var chunk_x = int(w * (0.15 + c * (0.7 / max(chunk_count - 1, 1))))
		var chunk_y = int(h * _rng.randf_range(0.3, 0.6))
		var chunk_w = _rng.randi_range(3, 7)
		var chunk_h = _rng.randi_range(3, 6)

		for dy in range(chunk_h):
			for dx in range(chunk_w):
				var px = chunk_x + dx
				var py = chunk_y + dy
				if px >= 0 and px < w and py >= 0 and py < h:
					if dx == 0 or dx == chunk_w - 1 or dy == 0 or dy == chunk_h - 1:
						img.set_pixel(px, py, outline)
					else:
						# Simple shading: top-left light, bottom-right dark
						var cc = color
						if dx < chunk_w / 2 and dy < chunk_h / 2:
							cc = light
						elif dx >= chunk_w / 2 and dy >= chunk_h / 2:
							cc = dark
						img.set_pixel(px, py, cc)

	# Dust/small particles around debris
	for i in range(_rng.randi_range(3, 8)):
		var dx = _rng.randi_range(0, w - 1)
		var dy = _rng.randi_range(int(h * 0.5), h - 1)
		if img.get_pixel(dx, dy).a < 0.01:
			img.set_pixel(dx, dy, Color(color.r, color.g, color.b, 0.2))

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = pos - Vector2(w / 2.0, h)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## Night stars
func _draw_stars(viewport_size: Vector2, _palette: Dictionary) -> void:
	"""Scatter tiny stars in the upper sky for night time"""
	var star_count = _rng.randi_range(25, 45)
	var star_area_h = int(viewport_size.y * 0.45)
	var w = int(viewport_size.x)
	var img = Image.create(w, star_area_h, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	for i in range(star_count):
		var sx = _rng.randi_range(2, w - 3)
		var sy = _rng.randi_range(2, star_area_h - 3)
		var brightness = _rng.randf_range(0.5, 1.0)
		var star_color = Color(0.85, 0.88, 1.0, brightness)
		img.set_pixel(sx, sy, star_color)
		# Some stars get a 3px cross for sparkle
		if brightness > 0.8:
			var dim = Color(0.7, 0.75, 0.95, brightness * 0.4)
			for d in [-1, 1]:
				if sx + d >= 0 and sx + d < w:
					img.set_pixel(sx + d, sy, dim)
				if sy + d >= 0 and sy + d < star_area_h:
					img.set_pixel(sx, sy + d, dim)

	var tex = ImageTexture.create_from_image(img)
	var rect = TextureRect.new()
	rect.texture = tex
	rect.position = Vector2.ZERO
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)

	# Gentle twinkle animation
	var tween = create_tween()
	tween.set_loops()
	tween.tween_property(rect, "modulate:a", 0.7, 2.5)
	tween.tween_property(rect, "modulate:a", 1.0, 2.5)


## Cloud drift animation
func _add_cloud_drift(cloud: TextureRect, start_pos: Vector2, viewport_size: Vector2) -> void:
	"""Add slow lateral drift to a cloud element"""
	var speed = _rng.randf_range(8.0, 20.0)
	var travel = viewport_size.x + 120.0
	var duration = travel / speed
	var tween = create_tween()
	tween.set_loops()
	tween.tween_property(cloud, "position:x", viewport_size.x + 60, duration)
	tween.tween_callback(func():
		cloud.position.x = -60 - cloud.size.x
	)
	tween.tween_property(cloud, "position:x", start_pos.x, duration * (start_pos.x + 60 + cloud.size.x) / travel)


## Ambient particles
func _spawn_ambient_particles(viewport_size: Vector2, palette: Dictionary) -> void:
	"""Spawn terrain-appropriate ambient floating particles"""
	var count = _rng.randi_range(8, 14)

	match current_terrain:
		TerrainType.PLAINS:
			_spawn_particle_type(viewport_size, count, Color(0.95, 0.95, 0.9, 0.6), "drift_up")
		TerrainType.CAVE:
			var dust_color = palette.get("crystal", palette["accent"]).lightened(0.2)
			_spawn_particle_type(viewport_size, count, Color(dust_color.r, dust_color.g, dust_color.b, 0.3), "drift_random")
		TerrainType.FOREST:
			_spawn_particle_type(viewport_size, count, Color(0.45, 0.55, 0.2, 0.5), "fall")
		TerrainType.VILLAGE:
			_spawn_particle_type(viewport_size, int(count * 0.7), Color(1.0, 0.6, 0.2, 0.5), "rise_fade")
		TerrainType.BOSS:
			var spark_color = palette.get("glow", palette["accent"]).lightened(0.2)
			_spawn_particle_type(viewport_size, count, Color(spark_color.r, spark_color.g, spark_color.b, 0.5), "erratic")
		# Tick 90: W1 sub-zones — pre-fix these match arms didn't exist
		# and battles in ice/desert/swamp/coast/volcanic zones got zero
		# ambient particles. PLAINS gets pollen, FOREST gets falling
		# leaves, etc — these terrains had nothing.
		TerrainType.ICE:
			_spawn_particle_type(viewport_size, count, Color(0.95, 0.97, 1.0, 0.6), "fall")
		TerrainType.DESERT:
			_spawn_particle_type(viewport_size, count, Color(0.85, 0.72, 0.45, 0.5), "drift_random")
		TerrainType.SWAMP:
			_spawn_particle_type(viewport_size, int(count * 0.6), Color(0.35, 0.45, 0.20, 0.45), "drift_random")
		TerrainType.COAST:
			_spawn_particle_type(viewport_size, count, Color(0.92, 0.95, 0.98, 0.55), "drift_random")
		TerrainType.VOLCANIC:
			var ember_color = palette.get("glow", palette["accent"]).lightened(0.1)
			_spawn_particle_type(viewport_size, count, Color(ember_color.r, ember_color.g, ember_color.b, 0.6), "rise_fade")
		# Tick 90: W2-W6 defensive — artist backdrop normally loads,
		# but if it fails the procedural fallback gets world-themed
		# atmosphere instead of a static gradient.
		TerrainType.SUBURBAN:
			_spawn_particle_type(viewport_size, int(count * 0.5), Color(0.95, 0.95, 0.70, 0.4), "drift_up")
		TerrainType.STEAMPUNK:
			_spawn_particle_type(viewport_size, count, Color(0.78, 0.72, 0.62, 0.45), "rise_fade")
		TerrainType.INDUSTRIAL:
			_spawn_particle_type(viewport_size, count, Color(0.42, 0.40, 0.38, 0.45), "rise_fade")
		TerrainType.DIGITAL:
			_spawn_particle_type(viewport_size, count, Color(0.30, 0.85, 0.95, 0.6), "drift_random")
		TerrainType.ABSTRACT:
			_spawn_particle_type(viewport_size, int(count * 0.5), Color(0.78, 0.80, 0.85, 0.35), "drift_random")


func _spawn_particle_type(viewport_size: Vector2, count: int, color: Color, motion: String) -> void:
	"""Create individual ambient particles with specific motion type"""
	for i in range(count):
		var s = _rng.randi_range(2, 5)
		var img = Image.create(s, s, true, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))

		# Soft round particle
		var cx = s / 2.0
		for y in range(s):
			for x in range(s):
				var dist = sqrt(pow(x - cx, 2) + pow(y - cx, 2))
				if dist < cx:
					var alpha = color.a * (1.0 - dist / cx)
					img.set_pixel(x, y, Color(color.r, color.g, color.b, alpha))

		var tex = ImageTexture.create_from_image(img)
		var rect = TextureRect.new()
		rect.texture = tex
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var start_x = _rng.randf_range(20, viewport_size.x - 20)
		var start_y = _rng.randf_range(viewport_size.y * 0.15, viewport_size.y * 0.9)
		rect.position = Vector2(start_x, start_y)

		_add_to_layer(rect, _layer_near)

		var dur = _rng.randf_range(2.5, 5.0)
		var tween = create_tween()
		tween.set_loops()

		match motion:
			"drift_up":
				var dx = _rng.randf_range(-20, 20)
				tween.tween_property(rect, "position", Vector2(start_x + dx, start_y - 40), dur)
				tween.parallel().tween_property(rect, "modulate:a", 0.2, dur)
				tween.tween_callback(func():
					rect.position = Vector2(
						_rng.randf_range(20, viewport_size.x - 20),
						_rng.randf_range(viewport_size.y * 0.6, viewport_size.y * 0.9))
					rect.modulate.a = 1.0
				)
			"drift_random":
				var dx = _rng.randf_range(-25, 25)
				var dy = _rng.randf_range(-15, 15)
				tween.tween_property(rect, "position", Vector2(start_x + dx, start_y + dy), dur)
				tween.parallel().tween_property(rect, "modulate:a", 0.15, dur * 0.7)
				tween.tween_property(rect, "position", Vector2(start_x, start_y), dur)
				tween.parallel().tween_property(rect, "modulate:a", 0.8, dur * 0.3)
			"fall":
				var sway = _rng.randf_range(-30, 30)
				tween.tween_property(rect, "position", Vector2(start_x + sway, viewport_size.y + 10), dur)
				tween.parallel().tween_property(rect, "modulate:a", 0.3, dur * 0.8)
				tween.tween_callback(func():
					rect.position = Vector2(
						_rng.randf_range(20, viewport_size.x - 20),
						_rng.randf_range(viewport_size.y * 0.1, viewport_size.y * 0.3))
					rect.modulate.a = 1.0
				)
			"rise_fade":
				tween.tween_property(rect, "position:y", start_y - 50, dur)
				tween.parallel().tween_property(rect, "modulate:a", 0.0, dur)
				tween.tween_callback(func():
					rect.position = Vector2(
						_rng.randf_range(20, viewport_size.x - 20),
						_rng.randf_range(viewport_size.y * 0.6, viewport_size.y * 0.85))
					rect.modulate.a = 1.0
				)
			"erratic":
				var dx1 = _rng.randf_range(-30, 30)
				var dy1 = _rng.randf_range(-30, 30)
				var dx2 = _rng.randf_range(-30, 30)
				var dy2 = _rng.randf_range(-30, 30)
				tween.tween_property(rect, "position", Vector2(start_x + dx1, start_y + dy1), dur * 0.4)
				tween.parallel().tween_property(rect, "modulate:a", 0.3, dur * 0.4)
				tween.tween_property(rect, "position", Vector2(start_x + dx2, start_y + dy2), dur * 0.3)
				tween.parallel().tween_property(rect, "modulate:a", 0.9, dur * 0.3)
				tween.tween_property(rect, "position", Vector2(start_x, start_y), dur * 0.3)

