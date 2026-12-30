extends CharacterBody2D
class_name OverworldPlayer

## OverworldPlayer - 32x32 animated player character for exploration
## Shows the party leader with 4-directional movement and walk animation

signal moved(steps: int)
signal interaction_requested()
## ⛔ A CLICK CARRIES A TARGET; A KEY PRESS DOES NOT. `interaction_requested` is parameterless, so
## the click path used to choose a target, verify the player was close enough to it, and then throw
## it away — the controller re-picked the NEAREST to the player, and clicking the farther of two
## interactables talked to the nearer one. Set ONLY by the click path, consumed ONCE by
## OverworldController, and cleared by every key-press path so the gamepad's nearest-wins
## arbitration (the 2026-07-18 audit) is unchanged for the case that genuinely has no target.
var pending_click_target: Node = null
signal menu_requested()

## Movement configuration
@export var move_speed: float = 240.0  # Overworld Mode 7 speed
@export var interior_speed: float = 120.0  # Villages/interiors (no Mode 7)
var _is_interior: bool = false  # Set by scene setup
const DASH_MULTIPLIER: float = 1.7  # Item 9; single hook point for future rogue-passive boosts

## Direction enum
enum Direction { DOWN, UP, LEFT, RIGHT }

## Current state
var current_direction: Direction = Direction.DOWN
var is_moving: bool = false
var _walk_bonus: float = 1.0  ## the party's speed bonus, read when a walk starts
var _terrain_gen: Variant = null  ## the generator the three below were read from
var _terrain_speeds: Dictionary = {}
var _terrain_order: Array = []
var _terrain_cols: int = 1
var can_move: bool = true
var step_count: int = 0
var distance_walked: float = 0.0
const STEP_DISTANCE: float = 32.0  # One tile = one step

## Movement physics
const ACCELERATION: float = 1600.0
const DECELERATION: float = 1200.0

## Animation
var _sprite: Sprite2D
var _anim_frame: int = 0
var _anim_timer: float = 0.0
const ANIM_SPEED: float = 0.08  # Seconds per frame (slightly faster for 4-frame cycle)
const SPRITE_SIZE: int = 32
const WALK_FRAMES: int = 4  # 4-frame walk cycle for smoother animation

## Sprite cache (direction -> frame -> texture) - instance level
var _sprite_cache: Dictionary = {}

## Static sprite cache shared across all OverworldPlayer instances (survives scene changes)
## Key: "<job>_<use_custom>_<hair_hex>_<skin_hex>" -> Dictionary of frame caches
static var _static_sprite_cache: Dictionary = {}

## Click-to-move
var _click_target: Vector2 = Vector2.ZERO
var _moving_to_click: bool = false
var _interact_on_arrival: bool = false
## The NODE a click-walk is heading to. `_click_target` is only its POSITION, which is why arrival
## had no target to honour. Cleared when consumed, and when manual input cancels the walk.
var _click_walk_target: Node = null
const CLICK_ARRIVE_DIST: float = 8.0
const INTERACT_ARRIVE_DIST: float = 40.0  # Centre-to-centre; tile bodies then have an 8px edge gap, inside INTERACT_EDGE_REACH

## SNES-quality job color palettes — 3-tone shading (shadow/base/highlight) per region
## Keys: hair_s/hair/hair_h, skin_s/skin/skin_h, body_s/body/body_h,
##       leg_s/leg/leg_h, boot_s/boot/boot_h, accent (weapon/badge color), outline
const JOB_PALETTES: Dictionary = {
	"fighter": {
		# Steel-blue plate armor, brown leather, warm skin
		"outline": Color(0.08, 0.07, 0.06),
		"skin_s": Color(0.68, 0.54, 0.40), "skin": Color(0.84, 0.69, 0.54), "skin_h": Color(0.94, 0.80, 0.65),
		"hair_s": Color(0.22, 0.14, 0.08), "hair": Color(0.36, 0.24, 0.15), "hair_h": Color(0.50, 0.35, 0.22),
		"body_s": Color(0.18, 0.28, 0.50), "body": Color(0.28, 0.40, 0.65), "body_h": Color(0.45, 0.57, 0.82),
		"leg_s": Color(0.22, 0.18, 0.13), "leg": Color(0.36, 0.30, 0.22), "leg_h": Color(0.48, 0.40, 0.30),
		"boot_s": Color(0.16, 0.12, 0.09), "boot": Color(0.26, 0.20, 0.14), "boot_h": Color(0.38, 0.30, 0.20),
		"accent": Color(0.80, 0.72, 0.35),  # Gold trim
	},
	"cleric": {
		# White/cream robes with gold cross trim, warm blonde hair
		"outline": Color(0.10, 0.09, 0.07),
		"skin_s": Color(0.74, 0.62, 0.52), "skin": Color(0.90, 0.78, 0.66), "skin_h": Color(0.98, 0.90, 0.78),
		"hair_s": Color(0.30, 0.24, 0.16), "hair": Color(0.50, 0.40, 0.28), "hair_h": Color(0.66, 0.54, 0.38),
		"body_s": Color(0.72, 0.70, 0.62), "body": Color(0.90, 0.88, 0.80), "body_h": Color(0.98, 0.97, 0.92),
		"leg_s": Color(0.65, 0.62, 0.56), "leg": Color(0.82, 0.80, 0.72), "leg_h": Color(0.94, 0.92, 0.86),
		"boot_s": Color(0.40, 0.36, 0.28), "boot": Color(0.56, 0.50, 0.38), "boot_h": Color(0.68, 0.62, 0.48),
		"accent": Color(0.90, 0.78, 0.20),  # Gold holy symbol
	},
	"mage": {
		# Deep purple robes, silver staff accent, pale skin
		"outline": Color(0.08, 0.05, 0.12),
		"skin_s": Color(0.72, 0.62, 0.54), "skin": Color(0.88, 0.76, 0.66), "skin_h": Color(0.96, 0.86, 0.76),
		"hair_s": Color(0.28, 0.18, 0.38), "hair": Color(0.45, 0.30, 0.58), "hair_h": Color(0.62, 0.46, 0.75),
		"body_s": Color(0.22, 0.10, 0.34), "body": Color(0.36, 0.18, 0.52), "body_h": Color(0.54, 0.34, 0.72),
		"leg_s": Color(0.20, 0.08, 0.30), "leg": Color(0.32, 0.14, 0.46), "leg_h": Color(0.48, 0.28, 0.62),
		"boot_s": Color(0.14, 0.06, 0.20), "boot": Color(0.22, 0.10, 0.30), "boot_h": Color(0.34, 0.18, 0.42),
		"accent": Color(0.72, 0.88, 0.96),  # Ice-blue staff crystal
	},
	"rogue": {
		# Dark forest green/grey leather, hidden blades accent
		"outline": Color(0.05, 0.06, 0.05),
		"skin_s": Color(0.62, 0.50, 0.36), "skin": Color(0.78, 0.64, 0.48), "skin_h": Color(0.90, 0.76, 0.58),
		"hair_s": Color(0.08, 0.08, 0.06), "hair": Color(0.16, 0.16, 0.12), "hair_h": Color(0.28, 0.28, 0.22),
		"body_s": Color(0.12, 0.18, 0.12), "body": Color(0.22, 0.30, 0.22), "body_h": Color(0.36, 0.46, 0.36),
		"leg_s": Color(0.10, 0.14, 0.10), "leg": Color(0.18, 0.24, 0.18), "leg_h": Color(0.30, 0.38, 0.30),
		"boot_s": Color(0.10, 0.10, 0.08), "boot": Color(0.18, 0.18, 0.14), "boot_h": Color(0.28, 0.28, 0.22),
		"accent": Color(0.78, 0.74, 0.62),  # Steel dagger blade
	},
	"bard": {
		# Gold/amber doublet with red feather cap, warm tones
		"outline": Color(0.09, 0.07, 0.03),
		"skin_s": Color(0.68, 0.54, 0.40), "skin": Color(0.84, 0.70, 0.55), "skin_h": Color(0.94, 0.82, 0.66),
		"hair_s": Color(0.24, 0.16, 0.08), "hair": Color(0.40, 0.28, 0.14), "hair_h": Color(0.56, 0.42, 0.24),
		"body_s": Color(0.58, 0.48, 0.10), "body": Color(0.80, 0.66, 0.18), "body_h": Color(0.96, 0.84, 0.38),
		"leg_s": Color(0.34, 0.26, 0.08), "leg": Color(0.52, 0.42, 0.14), "leg_h": Color(0.68, 0.56, 0.24),
		"boot_s": Color(0.28, 0.22, 0.08), "boot": Color(0.44, 0.34, 0.14), "boot_h": Color(0.58, 0.46, 0.22),
		"accent": Color(0.85, 0.20, 0.18),  # Red feather
	},
	"guardian": {
		# Heavy bronze/gold plate, very sturdy build
		"outline": Color(0.08, 0.07, 0.05),
		"skin_s": Color(0.68, 0.54, 0.40), "skin": Color(0.84, 0.70, 0.55), "skin_h": Color(0.94, 0.82, 0.66),
		"hair_s": Color(0.18, 0.14, 0.10), "hair": Color(0.30, 0.24, 0.18), "hair_h": Color(0.44, 0.36, 0.26),
		"body_s": Color(0.42, 0.32, 0.10), "body": Color(0.62, 0.50, 0.18), "body_h": Color(0.80, 0.66, 0.30),
		"leg_s": Color(0.36, 0.28, 0.08), "leg": Color(0.54, 0.44, 0.16), "leg_h": Color(0.70, 0.58, 0.26),
		"boot_s": Color(0.28, 0.22, 0.08), "boot": Color(0.46, 0.36, 0.14), "boot_h": Color(0.60, 0.48, 0.22),
		"accent": Color(0.85, 0.80, 0.40),  # Bright gold shield trim
	},
	"ninja": {
		# All-black with dark navy, white sash, fast silhouette
		"outline": Color(0.04, 0.04, 0.06),
		"skin_s": Color(0.62, 0.50, 0.36), "skin": Color(0.78, 0.64, 0.48), "skin_h": Color(0.90, 0.76, 0.58),
		"hair_s": Color(0.05, 0.05, 0.08), "hair": Color(0.10, 0.10, 0.15), "hair_h": Color(0.18, 0.18, 0.26),
		"body_s": Color(0.06, 0.06, 0.10), "body": Color(0.12, 0.12, 0.18), "body_h": Color(0.22, 0.22, 0.32),
		"leg_s": Color(0.05, 0.05, 0.08), "leg": Color(0.10, 0.10, 0.15), "leg_h": Color(0.18, 0.18, 0.26),
		"boot_s": Color(0.05, 0.05, 0.08), "boot": Color(0.10, 0.10, 0.15), "boot_h": Color(0.18, 0.18, 0.26),
		"accent": Color(0.92, 0.92, 0.92),  # White sash/wrappings
	},
	"summoner": {
		# Emerald green ceremonial robes, circlet
		"outline": Color(0.06, 0.09, 0.06),
		"skin_s": Color(0.72, 0.60, 0.48), "skin": Color(0.88, 0.74, 0.60), "skin_h": Color(0.96, 0.84, 0.70),
		"hair_s": Color(0.16, 0.24, 0.16), "hair": Color(0.26, 0.38, 0.26), "hair_h": Color(0.38, 0.54, 0.38),
		"body_s": Color(0.12, 0.32, 0.20), "body": Color(0.20, 0.50, 0.34), "body_h": Color(0.34, 0.68, 0.50),
		"leg_s": Color(0.10, 0.28, 0.18), "leg": Color(0.18, 0.44, 0.30), "leg_h": Color(0.30, 0.60, 0.44),
		"boot_s": Color(0.12, 0.20, 0.14), "boot": Color(0.20, 0.32, 0.22), "boot_h": Color(0.32, 0.44, 0.34),
		"accent": Color(0.90, 0.76, 0.20),  # Gold summoning circle glow
	},
	"speculator": {
		# Sharp grey/charcoal suit, gold coin accent
		"outline": Color(0.07, 0.07, 0.07),
		"skin_s": Color(0.68, 0.54, 0.40), "skin": Color(0.84, 0.70, 0.55), "skin_h": Color(0.94, 0.82, 0.66),
		"hair_s": Color(0.16, 0.16, 0.16), "hair": Color(0.28, 0.28, 0.28), "hair_h": Color(0.42, 0.42, 0.42),
		"body_s": Color(0.18, 0.18, 0.20), "body": Color(0.30, 0.30, 0.34), "body_h": Color(0.46, 0.46, 0.50),
		"leg_s": Color(0.16, 0.16, 0.18), "leg": Color(0.26, 0.26, 0.30), "leg_h": Color(0.40, 0.40, 0.46),
		"boot_s": Color(0.12, 0.10, 0.08), "boot": Color(0.22, 0.18, 0.14), "boot_h": Color(0.34, 0.28, 0.22),
		"accent": Color(0.88, 0.76, 0.20),  # Gold coin
	},
	"scriptweaver": {
		# Teal tech outfit with glowing accents
		"outline": Color(0.06, 0.08, 0.08),
		"skin_s": Color(0.68, 0.56, 0.44), "skin": Color(0.84, 0.72, 0.58), "skin_h": Color(0.94, 0.82, 0.68),
		"hair_s": Color(0.08, 0.22, 0.20), "hair": Color(0.16, 0.36, 0.34), "hair_h": Color(0.26, 0.52, 0.50),
		"body_s": Color(0.10, 0.28, 0.28), "body": Color(0.18, 0.44, 0.44), "body_h": Color(0.30, 0.62, 0.60),
		"leg_s": Color(0.08, 0.22, 0.22), "leg": Color(0.16, 0.36, 0.36), "leg_h": Color(0.28, 0.52, 0.50),
		"boot_s": Color(0.08, 0.16, 0.16), "boot": Color(0.14, 0.26, 0.26), "boot_h": Color(0.22, 0.38, 0.38),
		"accent": Color(0.40, 0.96, 0.80),  # Neon code glow
	},
	"time_mage": {
		# Deep indigo with silver constellation patterns
		"outline": Color(0.06, 0.06, 0.10),
		"skin_s": Color(0.70, 0.60, 0.52), "skin": Color(0.86, 0.76, 0.66), "skin_h": Color(0.96, 0.88, 0.78),
		"hair_s": Color(0.12, 0.10, 0.28), "hair": Color(0.22, 0.18, 0.46), "hair_h": Color(0.36, 0.30, 0.64),
		"body_s": Color(0.14, 0.12, 0.36), "body": Color(0.24, 0.20, 0.56), "body_h": Color(0.38, 0.32, 0.76),
		"leg_s": Color(0.12, 0.10, 0.30), "leg": Color(0.20, 0.18, 0.48), "leg_h": Color(0.32, 0.28, 0.66),
		"boot_s": Color(0.10, 0.08, 0.22), "boot": Color(0.18, 0.14, 0.34), "boot_h": Color(0.28, 0.22, 0.48),
		"accent": Color(0.80, 0.88, 1.00),  # Silver starlight
	},
	"necromancer": {
		# Black robes with bone-white trim, sickly purple glow
		"outline": Color(0.04, 0.03, 0.06),
		"skin_s": Color(0.50, 0.46, 0.48), "skin": Color(0.66, 0.62, 0.64), "skin_h": Color(0.80, 0.76, 0.78),
		"hair_s": Color(0.06, 0.04, 0.08), "hair": Color(0.12, 0.08, 0.16), "hair_h": Color(0.22, 0.16, 0.28),
		"body_s": Color(0.08, 0.06, 0.10), "body": Color(0.14, 0.10, 0.18), "body_h": Color(0.24, 0.18, 0.30),
		"leg_s": Color(0.06, 0.04, 0.08), "leg": Color(0.12, 0.08, 0.14), "leg_h": Color(0.20, 0.14, 0.24),
		"boot_s": Color(0.06, 0.04, 0.08), "boot": Color(0.10, 0.08, 0.12), "boot_h": Color(0.18, 0.14, 0.22),
		"accent": Color(0.56, 0.86, 0.36),  # Sickly bone green
	},
	"bossbinder": {
		# Blood red tech armor with dark metal
		"outline": Color(0.08, 0.04, 0.04),
		"skin_s": Color(0.64, 0.50, 0.38), "skin": Color(0.80, 0.66, 0.52), "skin_h": Color(0.92, 0.78, 0.62),
		"hair_s": Color(0.20, 0.06, 0.06), "hair": Color(0.34, 0.12, 0.12), "hair_h": Color(0.50, 0.20, 0.20),
		"body_s": Color(0.30, 0.08, 0.08), "body": Color(0.50, 0.14, 0.14), "body_h": Color(0.70, 0.24, 0.24),
		"leg_s": Color(0.24, 0.06, 0.06), "leg": Color(0.40, 0.12, 0.12), "leg_h": Color(0.58, 0.20, 0.20),
		"boot_s": Color(0.14, 0.10, 0.10), "boot": Color(0.24, 0.16, 0.16), "boot_h": Color(0.36, 0.24, 0.24),
		"accent": Color(0.96, 0.82, 0.12),  # Gold circuit lines
	},
	"skiptrotter": {
		# Khaki/tan adventurer outfit, very casual
		"outline": Color(0.08, 0.07, 0.05),
		"skin_s": Color(0.68, 0.54, 0.38), "skin": Color(0.84, 0.70, 0.52), "skin_h": Color(0.94, 0.82, 0.64),
		"hair_s": Color(0.28, 0.22, 0.12), "hair": Color(0.46, 0.36, 0.20), "hair_h": Color(0.62, 0.50, 0.30),
		"body_s": Color(0.40, 0.32, 0.18), "body": Color(0.60, 0.50, 0.28), "body_h": Color(0.78, 0.66, 0.42),
		"leg_s": Color(0.32, 0.26, 0.16), "leg": Color(0.50, 0.42, 0.24), "leg_h": Color(0.66, 0.56, 0.36),
		"boot_s": Color(0.22, 0.18, 0.10), "boot": Color(0.36, 0.30, 0.16), "boot_h": Color(0.52, 0.44, 0.26),
		"accent": Color(0.60, 0.80, 0.96),  # Sky blue compass
	},
}

## Current job for sprite generation
var current_job: String = "fighter"
## Reserved key inside a frame cache holding {Direction: float} draw offsets. Not a frame key —
## the others are "%d_%d" — so it rides the static cache without a parallel structure to keep in
## step, and a procedural cache simply has none.
const OFFSETS_KEY := "_registration_offsets"
## The cut frame's height, so a frame taller than SPRITE_SIZE keeps its feet where a 32px figure's are.
const FRAME_H_KEY := "_frame_h"

## Character customization for appearance
var _custom_hair_color: Color = Color(0.35, 0.25, 0.18)
var _custom_skin_color: Color = Color(0.85, 0.70, 0.55)
var _use_custom_colors: bool = false


## Tick 449: periodic autosave timer (autosave.auto_save_interval).
var _autosave_timer: Timer = null

## Tick 450: speedrun playtime HUD (speedrun_mode.show_timer +
## speedrun_timer.show_splits both author this flag — gated below).
var _speedrun_hud_layer: CanvasLayer = null
var _speedrun_hud_label: Label = null
var _speedrun_hud_check_timer: Timer = null

## Tick 455: content_radar HUD label — sits right below the timer
## label, shows nearby unopened treasure when content_radar is on.
var _content_radar_label: Label = null


func _ready() -> void:
	# Register to the "player" group so WanderingNPC, SaveSystem, and other
	# systems can locate us via get_nodes_in_group("player") regardless of
	# which scene we're spawned into.
	add_to_group("player")
	# FLOATING mode for top-down — enables wall sliding in all directions
	# (default GROUNDED mode is for platformers and causes stuck-on-edges)
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0  # Always allow wall sliding, even head-on
	# 2px (Godot default is 0.08): enough to not snag, not enough to let the feet wade.
	# Was 4.0 on a 4px centre-circle — the sprite's feet sat 16px below the body and walked into water.
	safe_margin = 2.0
	_setup_sprite()
	_generate_all_sprites()
	_update_sprite()
	## Tick 464: defer the tick 449/450/455 HUD + timer setup to the
	## next idle frame. Allocating Timer / CanvasLayer / Label nodes
	## inside _ready blocked the player scene's first-frame paint on
	## slow browsers (Brave on Android), which was a contributing
	## suspect for the post-battle "black screen freezes" report.
	## Deferring lets the scene become visible immediately while the
	## passive-driven hooks finish wiring on the next process_frame.
	## Timers and labels are still owned by the OverworldPlayer so
	## they die with the scene cleanly.
	call_deferred("_init_passive_hooks")


func _init() -> void:
	# Built here, not in _ready: every scene's _setup_player calls set_job before add_child.
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	add_child(_sprite)


func _setup_sprite() -> void:
	# Feet-based collision: the 32px sprite is centered, so visual feet sit at local y=+16.
	# A 4px circle at the origin let those feet wade ~12px into water (struktured 2026-12-01).
	# Offset + radius put the collider bottom at y=14 (~2px shy of the feet); a 1-tile corridor stays open.
	var collision = CollisionShape2D.new()
	collision.name = "Collision"
	var shape = CircleShape2D.new()
	shape.radius = InteractGeometry.PLAYER_COLLISION_RADIUS
	collision.shape = shape
	collision.position = InteractGeometry.PLAYER_COLLISION_OFFSET
	add_child(collision)

	# Set collision layers: layer 1 = walls, layer 2 = player (for NPC detection)
	collision_layer = 2  # Player is on layer 2 so NPCs can detect us
	collision_mask = 1   # Player collides with walls (layer 1)


## Tick 357: map GameLoop._current_terrain (battle-terrain vocabulary)
## to the 6 footstep-audio variants the SFX manifest provides
## (grass, stone, sand, snow, metal, wood). Falls back to "grass"
## when GameLoop is unavailable (test runs) or the terrain string
## is unknown, matching the historical default.
const _FOOTSTEP_TERRAIN_MAP := {
	"plains": "grass",
	"forest": "grass",
	"swamp": "grass",
	"village": "stone",   # village paths are stone-paved
	"suburban": "stone",  # sidewalks
	"cave": "stone",
	"lava_cave": "stone",
	"dark_cave": "stone",
	"storm_cave": "stone",
	"volcanic": "stone",
	"void": "stone",
	"abstract": "stone",
	"desert": "sand",
	"ice": "snow",
	"ice_cave": "snow",
	"steampunk": "metal",
	"industrial": "metal",
	"digital": "metal",
}


## Map ids whose FLOOR differs from their battle terrain. Keyed by map, not terrain,
## because _current_terrain also drives battle backgrounds, battle music and autogrind —
## re-pointing tavern_interior from "village" would silently change all three.
const _FOOTSTEP_MAP_OVERRIDE := {
	"tavern_interior": "wood",
}


func _resolve_footstep_terrain() -> String:
	var gl = get_node_or_null("/root/GameLoop")
	if gl == null or not ("_current_terrain" in gl):
		return "grass"
	if "_current_map_id" in gl:
		var override: String = str(_FOOTSTEP_MAP_OVERRIDE.get(str(gl._current_map_id), ""))
		if override != "":
			return override
	var battle_terrain: String = str(gl._current_terrain)
	return _FOOTSTEP_TERRAIN_MAP.get(battle_terrain, "grass")


func _resolve_interior() -> void:
	# Villages, taverns, AND dungeons use the slower interior speed.
	# Dungeons benefit from the slower pace because Mode 7 isn't
	# active (no horizontal compression) and the corridors are
	# tight — overworld speed felt twitchy. We match on both the
	# parent node name (works for .tscn-rooted scenes) and on
	# MapSystem.current_map_id (works for .gd-only dungeon scripts
	# whose root node name may not encode the dungeon type).
	# (User feedback 2026-05-01: "dungeon movement is too quick".)
	if not _is_interior:
		const INTERIOR_KEYWORDS = ["village", "tavern", "cave", "dungeon",
			"chamber", "underground", "mechanism", "process", "core",
			"sanctum", "vault", "tomb", "ruins"]
		var pname := ""
		var parent = get_parent()
		if parent:
			pname = parent.name.to_lower()
		var map_id := ""
		var map_system = get_node_or_null("/root/MapSystem")
		if map_system and "current_map_id" in map_system:
			map_id = str(map_system.current_map_id).to_lower()
		for kw in INTERIOR_KEYWORDS:
			if kw in pname or kw in map_id:
				_is_interior = true
				break


func _get_terrain_speed_modifier() -> float:
	"""Speed penalty for the rough terrain the player is actually standing on."""
	var parent = get_parent()
	# Villages own their slope speed (stairs/ramps); the overworld keeps the collision-frame sampler below
	if parent != null and parent.has_method("get_terrain_speed_at"):
		return parent.get_terrain_speed_at(global_position)
	if parent == null or not ("tile_generator" in parent):
		return 1.0
	var gen = parent.tile_generator
	if gen == null:
		return 1.0
	# Sample the layer that OWNS collision. Under Mode 7 the authored TileMap is
	# pixels-only and a hidden clone 140.6px south does the blocking, so reading
	# the node keeps "what slows you" and "what stops you" the SAME TILE by
	# construction — not by two constants that happen to agree.
	var layer = parent.get_node_or_null("TileMapCollision")
	if layer == null:
		layer = parent.get_node_or_null("TileMap")
	if layer == null:
		return 1.0
	if not is_same(gen, _terrain_gen):
		_terrain_gen = gen
		_terrain_speeds = gen._get_rough_terrain_speeds()
		_terrain_order = gen._get_tile_order()
		_terrain_cols = int(gen._get_atlas_dimensions().x)
	if _terrain_speeds.is_empty():
		return 1.0
	var cell: Vector2i = layer.local_to_map(layer.to_local(global_position))
	if layer.get_cell_tile_data(cell) == null:
		return 1.0
	# Atlas index is derived from THIS generator's column count; the old literal 5
	# was W1's, applied to five other worlds whose atlases are 4 wide.
	var atlas: Vector2i = layer.get_cell_atlas_coords(cell)
	var index: int = atlas.y * _terrain_cols + atlas.x
	if index < 0 or index >= _terrain_order.size():
		return 1.0
	return float(_terrain_speeds.get(_terrain_order[index], 1.0))


func _can_move() -> bool:
	# Layer 1: GameLoop state — only move during EXPLORATION
	var game_loop = get_node_or_null("/root/GameLoop")
	if game_loop and game_loop.current_state != game_loop.LoopState.EXPLORATION:
		return false
	# Layer 2: Named lock stack — NPC dialogue, shops, etc.
	# Runtime lookup: InputLockManager as a global identifier doesn't
	# resolve in preload() parse contexts (tests that preload this file).
	var ilm = get_tree().root.get_node_or_null("InputLockManager") if is_inside_tree() else null
	if ilm and ilm.is_locked():
		return false
	# Layer 3: Legacy flag — kept for compatibility during migration
	return can_move


func _physics_process(delta: float) -> void:
	if not _can_move():
		velocity = Vector2.ZERO
		is_moving = false
		# Snap to idle frame so encounter halt shows a still pose, not mid-stride.
		if _anim_frame != 0:
			_anim_frame = 0
			_anim_timer = 0.0
			_update_sprite()
		return

	# Analog stick threshold. The ui_* actions carry Godot's DEFAULT 0.5 deadzone, so on a pad the
	# stick did nothing until pushed past halfway — measured, not guessed. get_vector takes its own
	# deadzone and does NOT mutate the action, so MENUS KEEP 0.5 and only walking responds sooner.
	# Speed is unchanged: the magnitude is discarded by the normalize() below, and keyboard/d-pad
	# report full deflection either way. One number to revert if the feel is wrong.
	const MOVE_DEADZONE := 0.25
	var input_dir = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down", MOVE_DEADZONE)

	# Click-to-move: when no keyboard/gamepad direction is held AND the
	# input layer (_unhandled_input) flagged a click target, derive an
	# input_dir that walks toward it. Pre-fix this consumer didn't exist
	# — _click_target / _moving_to_click / _interact_on_arrival were SET
	# by the mouse handler but never READ anywhere, so the click-to-move
	# UX promised by the input branch was silently dead.
	if input_dir == Vector2.ZERO and _moving_to_click:
		var to_target := _click_target - global_position
		var arrive_dist := INTERACT_ARRIVE_DIST if _interact_on_arrival else CLICK_ARRIVE_DIST
		if to_target.length() <= arrive_dist:
			# Arrived. Fire the interact if we were heading to an NPC,
			# then clear the click-walk state.
			_moving_to_click = false
			if _interact_on_arrival:
				_interact_on_arrival = false
				pending_click_target = _click_walk_target
				_click_walk_target = null
				interaction_requested.emit()
		else:
			input_dir = to_target.normalized()
	elif input_dir != Vector2.ZERO and _moving_to_click:
		# Player took the wheel — cancel the click-walk so manual input
		# wins (matches the JRPG / RTS convention where any explicit move
		# overrides queued click-to-move).
		_moving_to_click = false
		_interact_on_arrival = false
		_click_walk_target = null

	# Rotate input to match camera direction so "up" moves forward visually
	if input_dir != Vector2.ZERO and Mode7Overlay.camera_angle != 0.0:
		input_dir = input_dir.rotated(Mode7Overlay.camera_angle)

	if input_dir != Vector2.ZERO:
		# Compensate for Mode 7 horizontal compression before normalizing.
		# Shader compresses horizontal visually — boost X to feel equal to vertical.
		# Tick 348: gate the boost on Mode7Overlay.is_active. Pre-fix the 2x
		# multiplier applied UNCONDITIONALLY — non-Mode-7 contexts (villages,
		# interiors, flat-camera dungeons) saw diagonal movement biased
		# toward horizontal. Diagonal up-right visibly walked more right
		# than up because input_dir.x was 2x boosted before normalize. With
		# Mode 7 off there's no horizontal compression to compensate for.
		if Mode7Overlay.is_active:
			input_dir.x *= 2.0
		input_dir = input_dir.normalized()
		# Terrain speed modifier — rough terrain slows you down instead of blocking
		var terrain_speed = _get_terrain_speed_modifier()
		# Neither can change mid-stride: gear changes in a menu and a new map is a new scene, and both stop the walk first.
		if not is_moving:
			_resolve_interior()
			_walk_bonus = _party_movement_speed_bonus()
		var base_speed = interior_speed if _is_interior else move_speed
		## Tick 448: speedrun_mode passive — passives.json authors
		## meta_effects.movement_speed_bonus = 1.5 with description
		## "+50% movement speed on overworld", but pre-fix the
		## field was decoration — equipping speedrun_mode did
		## nothing to player velocity. Max-wins across the party
		## so duplicate equips don't compound into teleport speed.
		## Applies on top of terrain_speed (rough terrain still
		## slows you, just less catastrophically).
		if _walk_bonus > 1.0:
			base_speed *= _walk_bonus
		velocity = input_dir * base_speed * terrain_speed * _dash_multiplier()
		is_moving = true

		if abs(input_dir.x) > abs(input_dir.y):
			current_direction = Direction.LEFT if input_dir.x < 0 else Direction.RIGHT
		else:
			current_direction = Direction.UP if input_dir.y < 0 else Direction.DOWN
	else:
		# Instant stop — no momentum, classic JRPG feel
		velocity = Vector2.ZERO
		is_moving = false

	# Track distance for step counting
	var old_pos = position
	move_and_slide()
	var moved_dist = position.distance_to(old_pos)
	distance_walked += moved_dist

	# Emit step signal every STEP_DISTANCE pixels
	while distance_walked >= STEP_DISTANCE:
		distance_walked -= STEP_DISTANCE
		step_count += 1
		moved.emit(step_count)
		# Runtime lookup keeps this file preload-safe for the test suite.
		var sm = get_tree().root.get_node_or_null("SoundManager") if is_inside_tree() else null
		if sm:
			# Tick 357: pass a terrain-derived footstep tag so caves don't
			# sound like grass and metal industrial floors don't sound
			# like grass either. Pre-fix every call was bare and defaulted
			# to "grass" in SoundManager.play_footstep regardless of where
			# the player actually was — 5 worlds' worth of distinctive
			# footstep audio (sand / stone / snow / metal / wood) sat in
			# the manifest unused.
			sm.play_footstep(_resolve_footstep_terrain())

	# Update animation
	_update_animation(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not _can_move():
		return

	if event.is_action_pressed("ui_accept"):
		pending_click_target = null
		interaction_requested.emit()

	if event.is_action_pressed("ui_cancel"):
		menu_requested.emit()
		get_viewport().set_input_as_handled()

	# Left-click: interact with NPC if clicked near one, otherwise click-to-move
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var click_pos = get_global_mouse_position()
		var target_npc = _find_clicked_interactable(click_pos)
		if target_npc:
			## InteractGeometry.anchor, not global_position: an offset CollisionShape2D means the
			## node's origin is not its interaction point, which is why the press path uses the
			## anchor. Measuring differently here made the two paths disagree about what is near.
			var dist_to_npc = global_position.distance_to(InteractGeometry.anchor(target_npc))
			if dist_to_npc < INTERACT_ARRIVE_DIST:
				# Already close enough — interact immediately, with the clicked node as the target
				pending_click_target = target_npc
				interaction_requested.emit()
			else:
				# Walk to the NPC, then interact on arrival — remembering WHICH node, not just
				# where it stood. `_click_target` is a POSITION, so on arrival the controller had
				# nothing to honour and re-picked the nearest: walking to a distant NPC could
				# talk to whatever you ended up standing beside.
				_click_walk_target = target_npc
				_click_target = InteractGeometry.anchor(target_npc)
				_moving_to_click = true
				_interact_on_arrival = true
		else:
			_click_target = click_pos
			_moving_to_click = true
			_interact_on_arrival = false
	# Right-click menu is handled by GameLoop — don't consume the event here


func _update_animation(delta: float) -> void:
	var speed = velocity.length()
	if speed > 10.0:
		var speed_factor = speed / move_speed
		var effective_frame_time = ANIM_SPEED / max(speed_factor, 0.3)
		_anim_timer += delta
		if _anim_timer >= effective_frame_time:
			var steps := floori(_anim_timer / effective_frame_time)
			_anim_timer -= steps * effective_frame_time
			_anim_frame = (_anim_frame + steps) % WALK_FRAMES
			_update_sprite()
	else:
		if _anim_frame != 0:
			_anim_frame = 0
			_anim_timer = 0.0
			_update_sprite()


func _update_sprite() -> void:
	var cache_key = "%d_%d" % [current_direction, _anim_frame]
	if _sprite_cache.has(cache_key):
		_sprite.texture = _sprite_cache[cache_key]
	# Procedural frames carry no offsets key and reset to 0, which is correct: they are generated
	# centred, so a correction derived from artist art must not leak onto them.
	var offsets: Dictionary = _sprite_cache.get(OFFSETS_KEY, {})
	_sprite.offset.x = float(offsets.get(current_direction, 0.0))
	## Foot-align exactly as OverworldNPC does for its 48px sheets: lift by half the extra height.
	_sprite.offset.y = -(int(_sprite_cache.get(FRAME_H_KEY, SPRITE_SIZE)) - SPRITE_SIZE) / 2.0


func _get_static_cache_key() -> String:
	# The world suffix is part of identity now — without it a cached medieval form
	# survives a world transition and the transform silently never renders.
	var w := HybridSpriteLoader.current_world_suffix()
	if _use_custom_colors:
		return "%s_%s_1_%s_%s" % [current_job, w, _custom_hair_color.to_html(false), _custom_skin_color.to_html(false)]
	return "%s_%s_0" % [current_job, w]


func _generate_all_sprites() -> void:
	var static_key = _get_static_cache_key()
	if _static_sprite_cache.has(static_key):
		_sprite_cache = _static_sprite_cache[static_key]
		return

	var new_cache: Dictionary = {}

	# Try dedicated overworld sprite sheet first (32x32 frames, 4x4 grid)
	var ow_cache = _try_load_overworld_sheet()
	if not ow_cache.is_empty():
		_static_sprite_cache[static_key] = ow_cache
		_sprite_cache = ow_cache
		if _static_sprite_cache.size() > 30:
			_static_sprite_cache.erase(_static_sprite_cache.keys()[0])
		return

	# Fallback: procedural chibi sprites
	for dir in [Direction.DOWN, Direction.UP, Direction.LEFT, Direction.RIGHT]:
		for frame in range(WALK_FRAMES):
			var img = _generate_character_sprite(dir, frame)
			var tex = ImageTexture.create_from_image(img)
			var cache_key = "%d_%d" % [dir, frame]
			new_cache[cache_key] = tex

	_static_sprite_cache[static_key] = new_cache
	_sprite_cache = new_cache

	if _static_sprite_cache.size() > 30:
		var keys = _static_sprite_cache.keys()
		_static_sprite_cache.erase(keys[0])


## Load dedicated overworld sprite sheet (128x128 PNG, 4x4 grid of 32x32 frames).
## Row order: down, left, right, up. 4 walk frames per row.
func _try_load_overworld_sheet() -> Dictionary:
	# Per-world form: overworld_<suffix>.png if it exists, base overworld.png otherwise.
	var path = HybridSpriteLoader.job_asset_path(
		current_job, "overworld", HybridSpriteLoader.current_world_suffix())
	if not ResourceLoader.exists(path):
		return {}

	var tex = load(path) as Texture2D
	if not tex:
		return {}

	var img = tex.get_image()
	if not img:
		return {}

	# Frame size is DECLARED per job, not assumed. "big enough" let a sheet of any other frame
	# size through to be cut into 32px squares — a quarter of a figure, and nothing errors.
	var frame: Vector2i = HybridSpriteLoader.overworld_frame_size(current_job)
	var frame_w: int = frame.x
	var frame_h: int = frame.y
	if frame_w <= 0 or frame_h <= 0:
		return {}
	# REFUSE a sheet that is not an exact grid rather than mis-slice it.
	if img.get_width() % frame_w != 0 or img.get_height() % frame_h != 0 \
			or img.get_width() / frame_w < WALK_FRAMES or img.get_height() / frame_h < 4:
		push_warning("[OVERWORLD] '%s' sheet is %dx%d, not an exact grid of %d columns x 4 rows at %dx%d — refusing rather than mis-slicing" % [current_job, img.get_width(), img.get_height(), WALK_FRAMES, frame_w, frame_h])
		return {}

	var cache: Dictionary = {}
	# Row mapping comes from the DECLARATION, not from a constant. RoamingMonster already read
	# its rows from the manifest; this one hardcoded the convention, so a sheet ordering its rows
	# differently would walk the player backwards while the monsters faced correctly.
	var declared: Dictionary = HybridSpriteLoader.overworld_player_rows(current_job)
	var row_to_dir := {
		int(declared["walk_down"]): Direction.DOWN,
		int(declared["walk_left"]): Direction.LEFT,
		int(declared["walk_right"]): Direction.RIGHT,
		int(declared["walk_up"]): Direction.UP,
	}
	var row_centre: Dictionary = {}

	for row in range(4):
		if not row_to_dir.has(row):
			continue
		var dir = row_to_dir[row]
		for col in range(WALK_FRAMES):
			var region = Rect2i(col * frame_w, row * frame_h, frame_w, frame_h)
			var frame_img = img.get_region(region)
			## A frame renders at its DECLARED size. This used to squeeze every frame into SPRITE_SIZE,
			## which was right while "the party is 32px" was the target -- and is exactly what made
			## them 1.5x shorter than the 48px villagers (struktured, 2026-10-30: "our own characters
			## are too small relative to npcs"). The art now sets the size; SPRITE_SIZE is only the
			## procedural fallback's drawing grid, so the two can no longer disagree.
			var frame_tex = ImageTexture.create_from_image(frame_img)
			cache["%d_%d" % [dir, col]] = frame_tex
			var centre := _bbox_centre_x(frame_img)
			if centre >= 0.0:
				row_centre[dir] = float(row_centre.get(dir, 0.0)) + centre / float(WALK_FRAMES)

	cache[OFFSETS_KEY] = _registration_offsets(row_centre)
	cache[FRAME_H_KEY] = frame_h
	print("[OVERWORLD] Loaded overworld sheet for '%s'" % current_job)
	return cache


## Horizontal centre of a frame's alpha bounding box, or -1 for an empty frame.
static func _bbox_centre_x(img: Image) -> float:
	var lo: int = img.get_width()
	var hi: int = -1
	for x in img.get_width():
		for y in img.get_height():
			if img.get_pixel(x, y).a > 0.0:
				lo = mini(lo, x)
				hi = maxi(hi, x)
				break
	return float(lo + hi) * 0.5 if hi >= 0 else -1.0


## Per-direction draw offset so TURNING does not MOVE the avatar.
##
## A sprite drawn off-centre in its cell and mirrored IN PLACE lands at the mirrored offset, so
## the left and right rows sit at different x. `_sprite` is centred on the node, which makes that
## displacement literal on-screen motion at a position that never changed. Measured 2026-09-16:
## 9 of 14 job sheets drift, worst 1.75px — smaller than the roaming monsters' 4.0px, on the one
## sprite that is on screen for the whole run (cowir-adhoc).
##
## ⚠️ MEASURED ON THE BUILT FRAMES, NOT THE SHEET CELLS: a frame is drawn at its declared size and
## foot-aligned by an offset, so an offset derived in sheet coordinates would be wrong for exactly the
## sheets that are not 32px. These are the pixels that get drawn.
##
## ⛔ NOT ROUNDED, and the first version was. Rounding to whole pixels looks right for pixel art
## but INVERTS a half-pixel drift instead of removing it: ninja sits at left 15.0 / right 16.0
## about a 15.5 anchor, so the offsets are +0.5 and -0.5, round to +1 and -1, and the rows swap
## places 1.0px apart — the same spread, mirrored. Caught by the guard reddening on correct code.
## Fractional is also free here: the avatar already occupies fractional world positions every
## frame it walks, so this adds no sub-pixel placement that was not happening already.
static func _registration_offsets(row_centre: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if not row_centre.has(Direction.DOWN):
		return out
	var anchor: float = float(row_centre[Direction.DOWN])
	for dir in row_centre:
		out[dir] = anchor - float(row_centre[dir])
	return out


## Extract and downscale a single frame from a SpriteFrames animation into a 32x32 Image.
## Returns null if the frame cannot be extracted.
func _extract_artist_frame(sf: SpriteFrames, anim: String, frame_idx: int, flip_h: bool) -> ImageTexture:
	if not sf.has_animation(anim):
		return null
	var count = sf.get_frame_count(anim)
	if count == 0:
		return null
	var idx = frame_idx % count
	var frame_tex = sf.get_frame_texture(anim, idx)
	if not frame_tex:
		return null

	var src_img: Image = null
	if frame_tex is AtlasTexture:
		var atlas_tex = frame_tex as AtlasTexture
		if not atlas_tex.atlas:
			return null
		var atlas_img = atlas_tex.atlas.get_image()
		if not atlas_img:
			return null
		var region = atlas_tex.region
		src_img = atlas_img.get_region(Rect2i(int(region.position.x), int(region.position.y), int(region.size.x), int(region.size.y)))
	else:
		src_img = frame_tex.get_image()

	if not src_img:
		return null

	# Crop to opaque bounding box before downscaling — battle sprites are
	# 256x256 with the character occupying ~40% of the frame. Without cropping,
	# the 32x32 result is a tiny blob.
	var used_rect = src_img.get_used_rect()
	if used_rect.size.x > 0 and used_rect.size.y > 0:
		src_img = src_img.get_region(used_rect)

	if flip_h:
		src_img.flip_x()

	# Scale proportionally to fit within SPRITE_SIZE, then center on
	# transparent canvas. Direct resize(32,32) squashes the aspect ratio.
	var sw = src_img.get_width()
	var sh = src_img.get_height()
	var scale_factor = min(float(SPRITE_SIZE) / max(sw, 1), float(SPRITE_SIZE) / max(sh, 1))
	var new_w = max(1, int(sw * scale_factor))
	var new_h = max(1, int(sh * scale_factor))
	src_img.resize(new_w, new_h, Image.INTERPOLATE_NEAREST)

	var canvas = Image.create(SPRITE_SIZE, SPRITE_SIZE, true, Image.FORMAT_RGBA8)
	var x_off = (SPRITE_SIZE - new_w) / 2
	var y_off = SPRITE_SIZE - new_h  # foot-align to bottom
	canvas.blit_rect(src_img, Rect2i(0, 0, new_w, new_h), Vector2i(x_off, y_off))
	return ImageTexture.create_from_image(canvas)


## Try to build a full direction×frame sprite cache from artist sheets.
## Returns an empty Dictionary if the job has no usable artist sheet.
func _try_build_artist_sprites() -> Dictionary:
	# Only use artist sheets — check manifest to avoid proc-gen fallback
	if not HybridSpriteLoader.has_artist_sheet(current_job):
		print("[OVERWORLD] No artist sheet for '%s', using procedural" % current_job)
		return {}

	var sf = HybridSpriteLoader.load_sprite_frames(null, current_job)
	if not sf:
		return {}
	if not sf.has_animation("idle") or not sf.has_animation("walk"):
		print("[OVERWORLD] Artist sheet for '%s' missing idle/walk animations" % current_job)
		return {}

	# Verify at least one frame exists in each required animation
	if sf.get_frame_count("idle") == 0 or sf.get_frame_count("walk") == 0:
		return {}

	var cache: Dictionary = {}

	# walk animation: cycle through WALK_FRAMES walk frames
	# idle animation: use frame 0 for all non-walk (standing) frames
	for frame in range(WALK_FRAMES):
		var walk_tex_r = _extract_artist_frame(sf, "walk", frame, false)
		var walk_tex_l = _extract_artist_frame(sf, "walk", frame, true)
		var idle_tex   = _extract_artist_frame(sf, "idle", 0, false)

		if not walk_tex_r or not walk_tex_l or not idle_tex:
			return {}

		# right: artist frames facing right (artist side-profile default)
		cache["%d_%d" % [Direction.RIGHT, frame]] = walk_tex_r if frame > 0 else _extract_artist_frame(sf, "idle", 0, false)
		# left: horizontally flipped
		cache["%d_%d" % [Direction.LEFT, frame]]  = walk_tex_l if frame > 0 else _extract_artist_frame(sf, "idle", 0, true)
		# down/up: use first idle frame as front/back approximation
		cache["%d_%d" % [Direction.DOWN, frame]] = idle_tex
		cache["%d_%d" % [Direction.UP, frame]]   = idle_tex

	print("[OVERWORLD] Using artist sheet for '%s' overworld sprite" % current_job)
	return cache


func _generate_character_sprite(direction: Direction, frame: int) -> Image:
	var img = Image.create(SPRITE_SIZE, SPRITE_SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	var palette = JOB_PALETTES.get(current_job, JOB_PALETTES["fighter"]).duplicate()

	# Override skin/hair with custom colors from party leader
	if _use_custom_colors:
		# Derive 3-tone palette from single color for custom skin/hair
		var sh = _custom_skin_color
		palette["skin_s"] = sh.darkened(0.18)
		palette["skin"] = sh
		palette["skin_h"] = sh.lightened(0.12)
		var hh = _custom_hair_color
		palette["hair_s"] = hh.darkened(0.22)
		palette["hair"] = hh
		palette["hair_h"] = hh.lightened(0.18)

	# 4-frame walk cycle:
	# 0 = neutral/stand, 1 = right stride, 2 = neutral/stand, 3 = left stride
	var phase = _get_walk_phase(frame)

	match direction:
		Direction.DOWN:
			_draw_chibi_front(img, palette, phase)
		Direction.UP:
			_draw_chibi_back(img, palette, phase)
		Direction.LEFT:
			_draw_chibi_side(img, palette, phase, true)
		Direction.RIGHT:
			_draw_chibi_side(img, palette, phase, false)

	return img


func _get_walk_phase(frame: int) -> Dictionary:
	# 4-frame walk cycle producing natural leg/arm swing
	# leg values: 0=neutral, positive=forward stride, negative=backward
	# arm values: mirror of opposite leg for natural cross-swing
	# bob: 0=ground contact, 1=up-stroke mid-swing
	match frame:
		0:  # Neutral stand / ground contact
			return {"bob": 0, "ll": 0, "rl": 0, "la": 0, "ra": 0}
		1:  # Right foot forward, left arm forward — exaggerated for visibility
			return {"bob": 2, "ll": -3, "rl": 3, "la": 2, "ra": -2}
		2:  # Neutral stand / ground contact (opposite side)
			return {"bob": 0, "ll": 0, "rl": 0, "la": 0, "ra": 0}
		3:  # Left foot forward, right arm forward
			return {"bob": 2, "ll": 3, "rl": -3, "la": -2, "ra": 2}
		_:
			return {"bob": 0, "ll": 0, "rl": 0, "la": 0, "ra": 0}


## =========================================================
## CHIBI SPRITE DRAWING — SNES-style overworld characters
## Canvas: 32x32  Centre X: 16  Feet baseline: 31
##
## Chibi proportions (all relative to feet at y=31):
##   Head top:    y=2   (12px tall head = 38% of height)
##   Neck:        y=13
##   Torso top:   y=14  Torso bottom: y=21  (8px)
##   Legs:        y=22–27  (6px)
##   Boots:       y=28–30  (3px, toe extends +1 forward)
##
## For each job the _draw_chibi_* functions:
##  1. Ground shadow (semi-transparent ellipse)
##  2. Headgear (drawn FIRST so head overlaps it)
##  3. Chibi head (10px wide × 12px tall ellipse)
##  4. Hair cap on top of head
##  5. Face: eyes, brows, nose, mouth
##  6. Neck
##  7. Torso (job-coloured body)
##  8. Arms (swing with phase)
##  9. Legs (stride with phase)
## 10. Boots
## 11. Job accessories (weapon on back, badge, etc.)
## =========================================================

# ---- shared helpers ----

func _px(img: Image, x: int, y: int, c: Color) -> void:
	# Inline safe pixel — clips to sprite bounds
	if x >= 0 and x < SPRITE_SIZE and y >= 0 and y < SPRITE_SIZE:
		img.set_pixel(x, y, c)


func _hline(img: Image, x0: int, x1: int, y: int, c: Color) -> void:
	for x in range(x0, x1 + 1):
		_px(img, x, y, c)


func _vline(img: Image, x: int, y0: int, y1: int, c: Color) -> void:
	for y in range(y0, y1 + 1):
		_px(img, x, y, c)


func _draw_shadow(img: Image, cx: int, ground_y: int) -> void:
	# Soft elliptical ground shadow
	for dx in range(-6, 7):
		var t = float(dx) / 6.0
		var alpha = 0.22 * (1.0 - t * t)
		_px(img, cx + dx, ground_y,     Color(0, 0, 0, alpha))
		_px(img, cx + dx, ground_y - 1, Color(0, 0, 0, alpha * 0.5))


func _draw_chibi_head(img: Image, p: Dictionary, hx: int, hy: int) -> void:
	# hy = top-left y of head region (head is 10 wide, 12 tall)
	# hx = centre x
	# Draws: hair cap, head ellipse, eyes, brows, nose, mouth, neck
	var ol = p["outline"]
	var sk  = p["skin"];   var sks = p["skin_s"]; var skh = p["skin_h"]
	var hr  = p["hair"];   var hrs = p["hair_s"]; var hrh = p["hair_h"]

	# Hair cap (rows hy to hy+3 — sits on top of head)
	# Width tapers: row0=10, row1=10, row2=8, row3=6
	var hair_widths = [5, 5, 4, 3]  # half-widths from centre
	for row in range(4):
		var hw = hair_widths[row]
		for dx in range(-hw, hw + 1):
			var c = hrh if row == 0 and abs(dx) < 3 else (hrs if abs(dx) >= hw - 1 else hr)
			_px(img, hx + dx, hy + row, c)
		# Outline edges
		_px(img, hx - hw - 1, hy + row, ol)
		_px(img, hx + hw + 1, hy + row, ol)
	# Top hair outline
	_hline(img, hx - 5, hx + 5, hy - 1, ol)

	# Head ellipse: centre at hx, hy+7; rx=5, ry=5
	var head_cy = hy + 7
	var hrx = 5; var hry = 5
	for dy in range(-hry, hry + 1):
		for dx in range(-hrx, hrx + 1):
			var d2 = (float(dx)/hrx) * (float(dx)/hrx) + (float(dy)/hry) * (float(dy)/hry)
			if d2 <= 1.02:
				var c = sk
				if dy < -2: c = skh   # forehead
				elif dy > 2: c = sks   # chin
				elif abs(dx) >= 4: c = sks  # cheek shadow
				_px(img, hx + dx, head_cy + dy, c)

	# Head outline ring
	for dy in range(-hry - 1, hry + 2):
		for dx in range(-hrx - 1, hrx + 2):
			var d2 = (float(dx)/(hrx+0.5)) * (float(dx)/(hrx+0.5)) + (float(dy)/(hry+0.5)) * (float(dy)/(hry+0.5))
			if d2 >= 0.85 and d2 < 1.0:
				_px(img, hx + dx, head_cy + dy, ol)

	# Eyes — y = head_cy + 1 (chibi: big eyes, simple)
	var ey = head_cy + 1
	# Left eye cluster (dx -3, -2)
	_px(img, hx - 3, ey - 1, ol)
	_px(img, hx - 2, ey - 1, ol)
	_px(img, hx - 3, ey, Color(0.95, 0.95, 0.98))   # white
	_px(img, hx - 2, ey, Color(0.15, 0.20, 0.42))   # iris
	_px(img, hx - 2, ey + 1, Color(0.05, 0.05, 0.05)) # pupil
	_px(img, hx - 3, ey, Color(1, 1, 1))              # catchlight overwrite
	# Right eye cluster (dx +2, +3)
	_px(img, hx + 2, ey - 1, ol)
	_px(img, hx + 3, ey - 1, ol)
	_px(img, hx + 2, ey, Color(0.15, 0.20, 0.42))
	_px(img, hx + 3, ey, Color(0.95, 0.95, 0.98))
	_px(img, hx + 2, ey + 1, Color(0.05, 0.05, 0.05))
	_px(img, hx + 2, ey, Color(1, 1, 1))              # catchlight

	# Eyebrows
	_px(img, hx - 3, ey - 2, hrs)
	_px(img, hx - 2, ey - 2, hrs)
	_px(img, hx + 2, ey - 2, hrs)
	_px(img, hx + 3, ey - 2, hrs)

	# Nose (1px shadow dot at centre)
	_px(img, hx, head_cy + 3, sks)

	# Mouth
	_px(img, hx - 1, head_cy + 4, Color(0.70, 0.44, 0.42))
	_px(img, hx,     head_cy + 4, Color(0.62, 0.38, 0.36))
	_px(img, hx + 1, head_cy + 4, Color(0.70, 0.44, 0.42))

	# Neck (2px wide, 2 rows)
	var neck_y = head_cy + hry + 1
	_px(img, hx - 1, neck_y,     sks)
	_px(img, hx,     neck_y,     sk)
	_px(img, hx + 1, neck_y,     sks)
	_px(img, hx - 1, neck_y + 1, sks)
	_px(img, hx,     neck_y + 1, sk)
	_px(img, hx + 1, neck_y + 1, sks)
	# Neck outline
	_px(img, hx - 2, neck_y, ol);     _px(img, hx + 2, neck_y, ol)
	_px(img, hx - 2, neck_y + 1, ol); _px(img, hx + 2, neck_y + 1, ol)


func _draw_chibi_head_back(img: Image, p: Dictionary, hx: int, hy: int) -> void:
	# Back-facing head — all hair, no face features, neck nub
	var ol = p["outline"]
	var hr = p["hair"]; var hrs = p["hair_s"]; var hrh = p["hair_h"]
	var sk = p["skin"]; var sks = p["skin_s"]

	# Full hair dome (larger than front hair cap)
	var head_cy = hy + 7
	var hrx = 5; var hry = 5
	for dy in range(-hry - 2, hry + 1):
		for dx in range(-hrx, hrx + 1):
			var d2 = (float(dx)/hrx) * (float(dx)/hrx) + (float(dy)/(hry+1.0)) * (float(dy)/(hry+1.0))
			if d2 <= 1.02:
				var c = hr
				if dy < -3: c = hrh
				elif dy > 2: c = hrs
				elif abs(dx) >= 4: c = hrs
				_px(img, hx + dx, head_cy + dy, c)
	# Hair highlight streak (left of centre)
	for dy in range(-hry - 1, 0):
		_px(img, hx - 1, head_cy + dy, hrh)

	# Outline
	for dy in range(-hry - 3, hry + 2):
		for dx in range(-hrx - 1, hrx + 2):
			var d2 = (float(dx)/(hrx+0.5)) * (float(dx)/(hrx+0.5)) + (float(dy)/(hry+1.5)) * (float(dy)/(hry+1.5))
			if d2 >= 0.85 and d2 < 1.0:
				_px(img, hx + dx, head_cy + dy, ol)

	# Neck peek
	var neck_y = head_cy + hry + 1
	_px(img, hx - 1, neck_y,     sks); _px(img, hx, neck_y, sk); _px(img, hx + 1, neck_y, sks)
	_px(img, hx - 1, neck_y + 1, sks); _px(img, hx, neck_y + 1, sk); _px(img, hx + 1, neck_y + 1, sks)
	_px(img, hx - 2, neck_y, ol); _px(img, hx + 2, neck_y, ol)
	_px(img, hx - 2, neck_y + 1, ol); _px(img, hx + 2, neck_y + 1, ol)


func _draw_chibi_head_side(img: Image, p: Dictionary, hx: int, hy: int, face_right: bool) -> void:
	# Side-profile head: ellipse with face features on one side, hair behind
	var ol = p["outline"]
	var sk = p["skin"]; var sks = p["skin_s"]; var skh = p["skin_h"]
	var hr = p["hair"]; var hrs = p["hair_s"]; var hrh = p["hair_h"]
	var face_dir = 1 if face_right else -1  # +1 = face looks right

	var head_cy = hy + 7
	var hrx = 4; var hry = 5

	# Hair behind head (opposite side from face)
	var hair_start = -hrx * face_dir
	for dy in range(-hry - 2, hry + 1):
		for step in range(0, 4):
			var hbx = hx + hair_start - face_dir * step
			var c = hrh if dy < -2 else (hrs if step >= 2 else hr)
			_px(img, hbx, head_cy + dy, c)
	# Top hair over whole head
	for dx in range(-hrx - 1, hrx + 2):
		var c = hrh if abs(dx) < 2 else hr
		_px(img, hx + dx, head_cy - hry - 1, c)
		_px(img, hx + dx, head_cy - hry,     c)
	_hline(img, hx - hrx - 1, hx + hrx + 1, head_cy - hry - 2, ol)

	# Head ellipse (slightly narrower on side for profile feel)
	for dy in range(-hry, hry + 1):
		for dx in range(-hrx, hrx + 1):
			var d2 = (float(dx)/hrx) * (float(dx)/hrx) + (float(dy)/hry) * (float(dy)/hry)
			if d2 <= 1.02:
				var c = sk
				if dy < -2: c = skh
				elif dy > 2: c = sks
				elif dx * face_dir < -2: c = sks  # back of head shadow
				_px(img, hx + dx, head_cy + dy, c)

	# Outline
	for dy in range(-hry - 1, hry + 2):
		for dx in range(-hrx - 1, hrx + 2):
			var d2 = (float(dx)/(hrx+0.5)) * (float(dx)/(hrx+0.5)) + (float(dy)/(hry+0.5)) * (float(dy)/(hry+0.5))
			if d2 >= 0.85 and d2 < 1.0:
				_px(img, hx + dx, head_cy + dy, ol)

	# Nose bump on face side
	var nx = hx + face_dir * (hrx + 1)
	_px(img, nx, head_cy + 1, sk)
	_px(img, nx, head_cy + 2, sks)
	_px(img, nx + face_dir, head_cy + 1, ol)

	# One visible eye
	var ex = hx + face_dir * 2
	var ey = head_cy + 1
	_px(img, ex - face_dir, ey - 1, ol)
	_px(img, ex, ey - 1, ol)
	_px(img, ex - face_dir, ey, Color(0.95, 0.95, 0.98))
	_px(img, ex, ey, Color(0.15, 0.20, 0.42))
	_px(img, ex, ey + 1, Color(0.05, 0.05, 0.05))
	_px(img, ex - face_dir, ey, Color(1, 1, 1))  # catchlight

	# Eyebrow
	_px(img, ex - face_dir, ey - 2, p["hair_s"])
	_px(img, ex, ey - 2, p["hair_s"])

	# Mouth
	_px(img, hx + face_dir, head_cy + 4, Color(0.68, 0.42, 0.40))
	_px(img, hx + face_dir * 2, head_cy + 4, Color(0.62, 0.38, 0.36))

	# Neck
	var neck_y = head_cy + hry + 1
	_px(img, hx - 1, neck_y, sks); _px(img, hx, neck_y, sk); _px(img, hx + 1, neck_y, sks)
	_px(img, hx - 1, neck_y + 1, sks); _px(img, hx, neck_y + 1, sk); _px(img, hx + 1, neck_y + 1, sks)
	_px(img, hx - 2, neck_y, ol); _px(img, hx + 2, neck_y, ol)
	_px(img, hx - 2, neck_y + 1, ol); _px(img, hx + 2, neck_y + 1, ol)


func _draw_chibi_torso_front(img: Image, p: Dictionary, cx: int, ty: int) -> void:
	# Torso: 10px wide at shoulders, 8px at waist, 8 rows tall
	# ty = top of torso row
	var ol = p["outline"]
	var bs = p["body_s"]; var b = p["body"]; var bh = p["body_h"]
	var widths = [5, 5, 5, 4, 4, 4, 4, 4]  # half-widths per row
	for row in range(8):
		var w = widths[row]
		# Outline
		_px(img, cx - w - 1, ty + row, ol)
		_px(img, cx + w + 1, ty + row, ol)
		for dx in range(-w, w + 1):
			var c = b
			if dx <= -w + 1: c = bs   # left shadow
			elif dx >= w - 1: c = bs  # right shadow
			elif dx < 0: c = bh       # left-centre highlight
			# Shoulder shine on top 2 rows
			if row < 2 and abs(dx) < 3: c = bh
			_px(img, cx + dx, ty + row, c)
	# Top outline of torso
	_hline(img, cx - 5, cx + 5, ty - 1, ol)
	# Belt line at bottom
	_hline(img, cx - 4, cx + 4, ty + 7, p["leg_s"])
	_px(img, cx, ty + 7, p["accent"])  # belt buckle / badge


func _draw_chibi_torso_back(img: Image, p: Dictionary, cx: int, ty: int) -> void:
	# Same silhouette as front but with spine line detail
	var ol = p["outline"]
	var bs = p["body_s"]; var b = p["body"]; var bh = p["body_h"]
	var widths = [5, 5, 5, 4, 4, 4, 4, 4]
	for row in range(8):
		var w = widths[row]
		_px(img, cx - w - 1, ty + row, ol)
		_px(img, cx + w + 1, ty + row, ol)
		for dx in range(-w, w + 1):
			var c = b
			if dx <= -w + 1: c = bs
			elif dx >= w - 1: c = bs
			elif abs(dx) < 2: c = bs  # Spine crease
			if row < 2 and abs(dx) > 2: c = bh
			_px(img, cx + dx, ty + row, c)
	_hline(img, cx - 5, cx + 5, ty - 1, ol)
	_hline(img, cx - 4, cx + 4, ty + 7, p["leg_s"])


func _draw_chibi_torso_side(img: Image, p: Dictionary, cx: int, ty: int, face_right: bool) -> void:
	# Thinner torso from side: 6px wide (3 each side of centre)
	var ol = p["outline"]
	var bs = p["body_s"]; var b = p["body"]; var bh = p["body_h"]
	var fd = 1 if face_right else -1  # face direction
	for row in range(8):
		_px(img, cx - 3 - 1, ty + row, ol)
		_px(img, cx + 3 + 1, ty + row, ol)
		for dx in range(-3, 4):
			var c = b
			if dx * fd > 1: c = bh   # face side brighter
			elif dx * fd < -1: c = bs # back side darker
			if row < 2 and dx * fd > 0: c = bh
			_px(img, cx + dx, ty + row, c)
	_hline(img, cx - 3, cx + 3, ty - 1, ol)
	_hline(img, cx - 3, cx + 3, ty + 7, p["leg_s"])


func _draw_chibi_arms_front(img: Image, p: Dictionary, cx: int, ty: int, la: int, ra: int) -> void:
	# Arms with slight outward angle and elbow taper for natural silhouette
	var ol = p["outline"]
	var bs = p["body_s"]; var b = p["body"]; var bh = p["body_h"]
	var sk = p["skin"]; var sks = p["skin_s"]
	# Left arm — angled slightly outward, tapers at wrist
	var lay_start = ty + la
	for i in range(6):
		var spread = -i / 3  # Gradual outward angle
		var ax = cx - 6 + spread
		var w = 3 if i < 3 else 2  # Wider at shoulder, narrower at wrist
		_px(img, ax - 1, lay_start + i, ol)
		for j in range(w):
			_px(img, ax + j, lay_start + i, bs if j == 0 else b)
		_px(img, ax + w, lay_start + i, ol)
	# Left hand
	var lhx = cx - 6 - 2
	_px(img, lhx, lay_start + 6, ol)
	_px(img, lhx + 1, lay_start + 6, sks)
	_px(img, lhx + 2, lay_start + 6, sk)
	_px(img, lhx + 3, lay_start + 6, ol)
	# Right arm — mirror angle
	var ray_start = ty + ra
	for i in range(6):
		var spread = i / 3
		var ax = cx + 5 + spread
		var w = 3 if i < 3 else 2
		_px(img, ax - 1, ray_start + i, ol)
		for j in range(w):
			_px(img, ax + j, ray_start + i, b if j == 0 else bh)
		_px(img, ax + w, ray_start + i, ol)
	# Right hand
	var rhx = cx + 5 + 2
	_px(img, rhx - 1, ray_start + 6, ol)
	_px(img, rhx, ray_start + 6, sk)
	_px(img, rhx + 1, ray_start + 6, sk)
	_px(img, rhx + 2, ray_start + 6, ol)


func _draw_chibi_arms_back(img: Image, p: Dictionary, cx: int, ty: int, la: int, ra: int) -> void:
	# Mirror of front arms for back view
	_draw_chibi_arms_front(img, p, cx, ty, la, ra)


func _draw_chibi_arms_side(img: Image, p: Dictionary, cx: int, ty: int,
		front_arm: int, back_arm: int, face_right: bool) -> void:
	# Side view: arms with natural bend, back arm darker/thinner
	var ol = p["outline"]
	var bs = p["body_s"]; var b = p["body"]; var bh = p["body_h"]
	var sk = p["skin"]; var sks = p["skin_s"]
	var fd = 1 if face_right else -1

	# Back arm (darker, thinner — partially occluded by body)
	var bax = cx - fd * 3
	for i in range(6):
		var ay = ty + 1 - back_arm + i
		var bend = fd * (1 if i >= 3 else 0)  # Slight elbow bend
		_px(img, bax - 1 + bend, ay, ol)
		_px(img, bax + bend,     ay, bs)
		_px(img, bax + 1 + bend, ay, ol)
	_px(img, bax + fd, ty + 7 - back_arm, sks)  # back hand

	# Front arm (wider, lighter, with elbow angle)
	var fax = cx + fd * 4
	for i in range(6):
		var ay = ty + 1 - front_arm + i
		var bend = -fd * (1 if i >= 3 else 0)  # Opposite elbow bend
		var w = 3 if i < 3 else 2  # Taper at forearm
		_px(img, fax - 1 + bend, ay, ol)
		for j in range(w):
			_px(img, fax + j + bend, ay, b if j == 0 else bh)
		_px(img, fax + w + bend, ay, ol)
	# Front hand
	var hbend = -fd
	_px(img, fax + hbend,     ty + 7 - front_arm, sk)
	_px(img, fax + hbend + 1, ty + 7 - front_arm, sk)


func _draw_chibi_legs_front(img: Image, p: Dictionary, cx: int, leg_top: int, ll: int, rl: int) -> void:
	# Legs: each 2px wide, 6 rows. ll/rl = stride offset (positive = forward = more to left/right)
	var ol = p["outline"]
	var ls = p["leg_s"]; var lg = p["leg"]; var lh = p["leg_h"]
	var bs = p["boot_s"]; var bt = p["boot"]; var bth = p["boot_h"]
	# Left leg: centred at cx-3, shifted left by ll
	var llx = cx - 3 - ll
	for i in range(6):
		_px(img, llx - 1, leg_top + i, ol)
		_px(img, llx,     leg_top + i, ls)
		_px(img, llx + 1, leg_top + i, lg)
		_px(img, llx + 2, leg_top + i, ol)
	# Left boot (row 6–7 below leg)
	_px(img, llx - 1, leg_top + 6, ol)
	_px(img, llx,     leg_top + 6, bs)
	_px(img, llx + 1, leg_top + 6, bt)
	_px(img, llx + 2, leg_top + 6, bth)
	_px(img, llx + 3, leg_top + 6, ol)
	_hline(img, llx - 1, llx + 3, leg_top + 7, ol)  # boot sole

	# Right leg: centred at cx+2, shifted right by rl
	var rlx = cx + 2 + rl
	for i in range(6):
		_px(img, rlx - 1, leg_top + i, ol)
		_px(img, rlx,     leg_top + i, lg)
		_px(img, rlx + 1, leg_top + i, lh)
		_px(img, rlx + 2, leg_top + i, ol)
	# Right boot
	_px(img, rlx - 1, leg_top + 6, ol)
	_px(img, rlx,     leg_top + 6, bt)
	_px(img, rlx + 1, leg_top + 6, bth)
	_px(img, rlx + 2, leg_top + 6, bt)
	_px(img, rlx + 3, leg_top + 6, ol)
	_hline(img, rlx - 1, rlx + 3, leg_top + 7, ol)


func _draw_chibi_legs_back(img: Image, p: Dictionary, cx: int, leg_top: int, ll: int, rl: int) -> void:
	# Back legs same as front — reverse shading only
	var ol = p["outline"]
	var ls = p["leg_s"]; var lg = p["leg"]; var lh = p["leg_h"]
	var bs = p["boot_s"]; var bt = p["boot"]; var bth = p["boot_h"]
	var llx = cx - 3 - ll
	for i in range(6):
		_px(img, llx - 1, leg_top + i, ol)
		_px(img, llx,     leg_top + i, lg)
		_px(img, llx + 1, leg_top + i, ls)
		_px(img, llx + 2, leg_top + i, ol)
	_px(img, llx - 1, leg_top + 6, ol); _px(img, llx, leg_top + 6, bt)
	_px(img, llx + 1, leg_top + 6, bs); _px(img, llx + 2, leg_top + 6, bs)
	_px(img, llx + 3, leg_top + 6, ol)
	_hline(img, llx - 1, llx + 3, leg_top + 7, ol)

	var rlx = cx + 2 + rl
	for i in range(6):
		_px(img, rlx - 1, leg_top + i, ol)
		_px(img, rlx,     leg_top + i, ls)
		_px(img, rlx + 1, leg_top + i, lg)
		_px(img, rlx + 2, leg_top + i, ol)
	_px(img, rlx - 1, leg_top + 6, ol); _px(img, rlx, leg_top + 6, bs)
	_px(img, rlx + 1, leg_top + 6, bt); _px(img, rlx + 2, leg_top + 6, bth)
	_px(img, rlx + 3, leg_top + 6, ol)
	_hline(img, rlx - 1, rlx + 3, leg_top + 7, ol)


func _draw_chibi_legs_side(img: Image, p: Dictionary, cx: int, leg_top: int,
		front_leg: int, back_leg: int, face_right: bool) -> void:
	# Side legs: front leg brighter (face side), back leg darker, offset for stride
	var ol = p["outline"]
	var ls = p["leg_s"]; var lg = p["leg"]; var lh = p["leg_h"]
	var bs = p["boot_s"]; var bt = p["boot"]; var bth = p["boot_h"]
	var fd = 1 if face_right else -1

	# Back leg (darker, slight offset behind)
	var blx = cx - fd * 1
	var bloff = back_leg * fd
	for i in range(6):
		var lx = blx + bloff
		_px(img, lx - 1, leg_top + i, ol)
		_px(img, lx,     leg_top + i, ls)
		_px(img, lx + 1, leg_top + i, lg.darkened(0.1))
		_px(img, lx + 2, leg_top + i, ol)
	var blboot = blx + bloff
	_px(img, blboot - 1, leg_top + 6, ol); _px(img, blboot, leg_top + 6, bs)
	_px(img, blboot + 1, leg_top + 6, bt); _px(img, blboot + 2 + fd, leg_top + 6, ol)
	_hline(img, blboot - 1, blboot + 2, leg_top + 7, ol)

	# Front leg (brighter, further forward in stride)
	var flx = cx + fd * 1
	var floff = front_leg * fd
	for i in range(6):
		var lx = flx + floff
		_px(img, lx - 1, leg_top + i, ol)
		_px(img, lx,     leg_top + i, lg)
		_px(img, lx + 1, leg_top + i, lh)
		_px(img, lx + 2, leg_top + i, ol)
	var flboot = flx + floff
	_px(img, flboot - 1, leg_top + 6, ol); _px(img, flboot, leg_top + 6, bt)
	_px(img, flboot + 1, leg_top + 6, bth); _px(img, flboot + 2 + fd, leg_top + 6, ol)
	_hline(img, flboot - 1, flboot + 2, leg_top + 7, ol)


# ---- Job-specific headgear helpers ----

func _draw_headgear_helmet(img: Image, p: Dictionary, cx: int, hy: int) -> void:
	# Open-face steel helmet: visor ridge + cheek guards
	var ol = p["outline"]
	var bh = p["body_h"]; var b = p["body"]
	# Brow plate (2 rows above hair cap)
	_hline(img, cx - 5, cx + 5, hy - 2, b)
	_hline(img, cx - 5, cx + 5, hy - 3, bh)
	_hline(img, cx - 5, cx + 5, hy - 4, ol)
	# Side cheek guards (3 rows below hair start, framing face)
	for dy in range(3):
		_px(img, cx - 6, hy + 4 + dy, b)
		_px(img, cx - 7, hy + 4 + dy, ol)
		_px(img, cx + 6, hy + 4 + dy, b)
		_px(img, cx + 7, hy + 4 + dy, ol)
	# Helmet shine
	_px(img, cx - 2, hy - 3, bh.lightened(0.2))
	_px(img, cx - 1, hy - 3, bh.lightened(0.2))

func _draw_headgear_pointed_hat(img: Image, p: Dictionary, cx: int, hy: int) -> void:
	# Tall conical mage hat: 8 rows of taper + brim
	var ol = p["outline"]
	var b = p["body"]; var bh = p["body_h"]; var bs = p["body_s"]
	# Hat cone (rows hy-9 to hy-1)
	for row in range(9):
		var hw = row  # widens toward brim
		var y = hy - 9 + row
		_hline(img, cx - hw, cx + hw, y, b if row > 0 else bh)
		_px(img, cx - hw - 1, y, ol)
		_px(img, cx + hw + 1, y, ol)
	# Brim (1 row, extends beyond cone — shadow tone on underside)
	_hline(img, cx - 6, cx + 6, hy,     b)
	_hline(img, cx - 7, cx + 7, hy - 1, bs)
	_hline(img, cx - 7, cx + 7, hy + 1, ol)
	_hline(img, cx - 6, cx + 6, hy - 1, b)
	# Outline top tip
	_px(img, cx, hy - 10, ol)

func _draw_headgear_hood(img: Image, p: Dictionary, cx: int, hy: int) -> void:
	# Cleric hood: rounded cowl that frames the face
	var ol = p["outline"]
	var b = p["body"]; var bh = p["body_h"]; var bs = p["body_s"]
	# Hood dome (3 rows above hair)
	_hline(img, cx - 5, cx + 5, hy - 1, b)
	_hline(img, cx - 6, cx + 6, hy - 2, bh)
	_hline(img, cx - 5, cx + 5, hy - 3, bh)
	_hline(img, cx - 4, cx + 4, hy - 4, ol)
	# Hood sides (drape beside head, covers ears — shadow on lower portion)
	for dy in range(0, 8):
		_px(img, cx - 6, hy + dy, b if dy < 4 else bs)
		_px(img, cx - 7, hy + dy, ol)
		_px(img, cx + 6, hy + dy, b if dy < 4 else bs)
		_px(img, cx + 7, hy + dy, ol)
	# Gold trim accent line
	_hline(img, cx - 5, cx + 5, hy - 2, p["accent"])

func _draw_headgear_feathered_cap(img: Image, p: Dictionary, cx: int, hy: int) -> void:
	# Bard's tilted beret with red feather (accent color)
	var ol = p["outline"]
	var b = p["body"]; var bh = p["body_h"]
	var ac = p["accent"]  # red feather
	# Beret body (left-tilted, 2 rows — bh for top sheen)
	_hline(img, cx - 4, cx + 5, hy - 1, b)
	_hline(img, cx - 5, cx + 6, hy - 2, bh)
	_hline(img, cx - 5, cx + 6, hy - 3, ol)
	_px(img, cx - 4, hy - 1, ol); _px(img, cx + 5, hy - 1, ol)
	# Feather (top-right, pointing up-right)
	_px(img, cx + 5, hy - 4, ac)
	_px(img, cx + 6, hy - 5, ac)
	_px(img, cx + 7, hy - 6, ac)
	_px(img, cx + 6, hy - 6, ac.lightened(0.2))
	_px(img, cx + 8, hy - 7, ol)
	_px(img, cx + 7, hy - 7, ac)

func _draw_headgear_bandana(img: Image, p: Dictionary, cx: int, hy: int) -> void:
	# Rogue bandana: low brow wrap with a tail on one side
	var ol = p["outline"]
	var b = p["body"]; var bs = p["body_s"]
	# Brow band (2 rows: highlight row + shadow row below)
	_hline(img, cx - 5, cx + 5, hy + 2, b)
	_px(img, cx - 6, hy + 2, ol); _px(img, cx + 6, hy + 2, ol)
	_hline(img, cx - 5, cx + 5, hy + 1, bs)
	_px(img, cx - 6, hy + 1, ol); _px(img, cx + 6, hy + 1, ol)
	# Bandana tail on right (flap hangs down)
	_px(img, cx + 5, hy + 3, b)
	_px(img, cx + 6, hy + 4, b)
	_px(img, cx + 6, hy + 3, ol)
	_px(img, cx + 7, hy + 4, ol)


# ---- Job weapon/accessory overlays ----

func _draw_job_accessory_front(img: Image, p: Dictionary, _cx: int, _ty: int) -> void:
	# Per-job front accessory (badge, lute strings, etc.)
	match current_job:
		"fighter":
			# Tiny sword pommel peeking at hip-right (already covered by arms at sides)
			pass
		"cleric":
			# Holy cross emblem on chest
			_px(img, _cx, _ty + 2, p["accent"])
			_px(img, _cx - 1, _ty + 3, p["accent"])
			_px(img, _cx, _ty + 3, p["accent"])
			_px(img, _cx + 1, _ty + 3, p["accent"])
			_px(img, _cx, _ty + 4, p["accent"])
		"mage":
			# Staff crystal tip poking above shoulder (right side)
			_px(img, _cx + 7, _ty - 3, p["accent"])
			_px(img, _cx + 7, _ty - 4, p["accent"].lightened(0.3))
			_px(img, _cx + 8, _ty - 3, p["outline"])
		"rogue":
			# Two dagger hilts at belt (left and right)
			_px(img, _cx - 3, _ty + 7, p["accent"])
			_px(img, _cx - 4, _ty + 7, p["outline"])
			_px(img, _cx + 3, _ty + 7, p["accent"])
			_px(img, _cx + 4, _ty + 7, p["outline"])
		"bard":
			# Lute body outline on left arm area
			_px(img, _cx - 7, _ty + 3, p["accent"].darkened(0.1))
			_px(img, _cx - 7, _ty + 4, p["accent"].darkened(0.1))
			_px(img, _cx - 8, _ty + 4, p["outline"])


func _draw_job_accessory_back(img: Image, p: Dictionary, cx: int, ty: int) -> void:
	match current_job:
		"fighter":
			# Sword on back: blade running vertically
			var sx = cx + 3
			_px(img, sx, ty - 3, p["accent"])         # pommel
			_px(img, sx, ty - 2, p["outline"])         # crossguard shadow
			_px(img, sx - 1, ty - 2, p["outline"])
			_px(img, sx + 1, ty - 2, p["outline"])
			_vline(img, sx, ty - 1, ty + 5, Color(0.78, 0.80, 0.88))  # blade
			_px(img, sx, ty + 5, p["outline"])         # tip
		"cleric":
			# Staff on back (right of centre)
			var stx = cx + 4
			_vline(img, stx, ty - 3, ty + 5, Color(0.65, 0.55, 0.30))
			_px(img, stx - 1, ty - 3, p["accent"])
			_px(img, stx, ty - 4, p["accent"].lightened(0.2))
			_px(img, stx + 1, ty - 3, p["accent"])
		"mage":
			# Tall staff (left of centre)
			var stx = cx - 4
			_vline(img, stx, ty - 4, ty + 5, Color(0.40, 0.28, 0.50))
			# Crystal orb at top
			_px(img, stx - 1, ty - 4, p["accent"])
			_px(img, stx, ty - 5, p["accent"].lightened(0.3))
			_px(img, stx + 1, ty - 4, p["accent"])
			_px(img, stx, ty - 4, p["accent"].lightened(0.1))
		"rogue":
			# Crossed daggers on back
			for i in range(4):
				_px(img, cx - 2 + i, ty + i, Color(0.78, 0.78, 0.82))
				_px(img, cx + 2 - i, ty + i, Color(0.78, 0.78, 0.82))
			_px(img, cx - 2, ty - 1, p["accent"])
			_px(img, cx + 2, ty - 1, p["accent"])
		"bard":
			# Lute on back
			_px(img, cx, ty + 1, Color(0.65, 0.45, 0.20))
			_px(img, cx, ty + 2, Color(0.65, 0.45, 0.20))
			_px(img, cx - 1, ty + 2, Color(0.65, 0.45, 0.20))
			_px(img, cx + 1, ty + 2, Color(0.65, 0.45, 0.20))
			_px(img, cx, ty + 3, Color(0.72, 0.52, 0.25))
			_px(img, cx, ty, p["accent"].darkened(0.1))


func _draw_job_accessory_side(img: Image, p: Dictionary, cx: int, ty: int, face_right: bool) -> void:
	var fd = 1 if face_right else -1
	match current_job:
		"fighter":
			# Sword hilt visible at hip (face side)
			_px(img, cx + fd * 4, ty + 6, p["accent"])
			_px(img, cx + fd * 4, ty + 7, Color(0.78, 0.80, 0.88))
			_px(img, cx + fd * 5, ty + 6, p["outline"])
		"cleric":
			# Staff (behind character, back side)
			var stx = cx - fd * 5
			_vline(img, stx, ty - 2, ty + 5, Color(0.65, 0.55, 0.30))
			_px(img, stx, ty - 3, p["accent"].lightened(0.2))
		"mage":
			# Staff in front arm position
			var stx = cx + fd * 5
			_vline(img, stx, ty - 3, ty + 4, Color(0.40, 0.28, 0.50))
			_px(img, stx, ty - 4, p["accent"])
			_px(img, stx - fd, ty - 4, p["accent"].lightened(0.2))
		"rogue":
			# Single dagger at belt
			_px(img, cx + fd * 4, ty + 6, p["accent"])
			_px(img, cx + fd * 4, ty + 7, Color(0.78, 0.80, 0.84))
		"bard":
			# Lute neck visible behind
			var lx = cx - fd * 4
			_vline(img, lx, ty + 1, ty + 3, Color(0.65, 0.45, 0.20))


# ---- Top-level directional draw functions ----

func _draw_chibi_front(img: Image, p: Dictionary, phase: Dictionary) -> void:
	var bob = phase["bob"]         # 0 or 1 (body rises 1px mid-stride)
	var ll  = phase["ll"]          # left leg offset  (+= forward)
	var rl  = phase["rl"]          # right leg offset (+= forward)
	var la  = phase["la"]          # left arm swing   (+= forward/down)
	var ra  = phase["ra"]          # right arm swing

	var cx   = 16
	var feet = 30                  # feet row
	var oy   = bob                 # upward bob shifts entire character up

	# Ground shadow
	_draw_shadow(img, cx, feet + 1)

	# Layout rows (shifted up by bob)
	var head_top  = 2 - oy   # top of hair cap
	var torso_top = 15 - oy  # top of torso
	var leg_top   = 23 - oy  # top of legs

	# Headgear drawn BEFORE head (head will cover it where it overlaps)
	match current_job:
		"fighter":   _draw_headgear_helmet(img, p, cx, head_top)
		"cleric":    _draw_headgear_hood(img, p, cx, head_top)
		"mage":      _draw_headgear_pointed_hat(img, p, cx, head_top)
		"rogue":     _draw_headgear_bandana(img, p, cx, head_top)
		"bard":      _draw_headgear_feathered_cap(img, p, cx, head_top)
		"guardian":  _draw_headgear_helmet(img, p, cx, head_top)
		"ninja":     _draw_headgear_bandana(img, p, cx, head_top)
		_: pass  # Other jobs use default (no headgear on overworld)

	# Chibi head
	_draw_chibi_head(img, p, cx, head_top)

	# Torso
	_draw_chibi_torso_front(img, p, cx, torso_top)

	# Arms
	_draw_chibi_arms_front(img, p, cx, torso_top, la, ra)

	# Legs
	_draw_chibi_legs_front(img, p, cx, leg_top, ll, rl)

	# Job accessories
	_draw_job_accessory_front(img, p, cx, torso_top)


func _draw_chibi_back(img: Image, p: Dictionary, phase: Dictionary) -> void:
	var bob = phase["bob"]
	var ll  = phase["ll"]
	var rl  = phase["rl"]
	var la  = phase["la"]
	var ra  = phase["ra"]

	var cx   = 16
	var feet = 30
	var oy   = bob

	_draw_shadow(img, cx, feet + 1)

	var head_top  = 2 - oy
	var torso_top = 15 - oy
	var leg_top   = 23 - oy

	# Back view: job accessories drawn FIRST (behind body)
	_draw_job_accessory_back(img, p, cx, torso_top)

	# Back torso
	_draw_chibi_torso_back(img, p, cx, torso_top)

	# Back arms
	_draw_chibi_arms_back(img, p, cx, torso_top, la, ra)

	# Back legs
	_draw_chibi_legs_back(img, p, cx, leg_top, ll, rl)

	# Back head (hair dome, no face)
	_draw_chibi_head_back(img, p, cx, head_top)


func _draw_chibi_side(img: Image, p: Dictionary, phase: Dictionary, facing_left: bool) -> void:
	var bob = phase["bob"]
	# For side view, front_leg is the leg on the facing side (steps forward)
	var front_leg = phase["ll"] if facing_left else phase["rl"]
	var back_leg  = phase["rl"] if facing_left else phase["ll"]
	var front_arm = phase["la"] if facing_left else phase["ra"]
	var back_arm  = phase["ra"] if facing_left else phase["la"]
	var face_right = not facing_left  # sprite faces right when NOT facing_left

	var cx   = 16
	var feet = 30
	var oy   = bob

	_draw_shadow(img, cx, feet + 1)

	var head_top  = 2 - oy
	var torso_top = 15 - oy
	var leg_top   = 23 - oy

	# Side accessories drawn first (behind body)
	_draw_job_accessory_side(img, p, cx, torso_top, face_right)

	# Torso side
	_draw_chibi_torso_side(img, p, cx, torso_top, face_right)

	# Side arms
	_draw_chibi_arms_side(img, p, cx, torso_top, front_arm, back_arm, face_right)

	# Side legs
	_draw_chibi_legs_side(img, p, cx, leg_top, front_leg, back_leg, face_right)

	# Side head (profile with one visible eye)
	_draw_chibi_head_side(img, p, cx, head_top, face_right)

	# Side headgear (drawn on top of head)
	match current_job:
		"fighter":   _draw_headgear_helmet(img, p, cx, head_top)
		"cleric":    _draw_headgear_hood(img, p, cx, head_top)
		"mage":      _draw_headgear_pointed_hat(img, p, cx, head_top)
		"rogue":     _draw_headgear_bandana(img, p, cx, head_top)
		"bard":      _draw_headgear_feathered_cap(img, p, cx, head_top)
		"guardian":  _draw_headgear_helmet(img, p, cx, head_top)
		"ninja":     _draw_headgear_bandana(img, p, cx, head_top)
		_: pass


func _safe_pixel(img: Image, x: int, y: int, color: Color) -> void:
	if x >= 0 and x < SPRITE_SIZE and y >= 0 and y < SPRITE_SIZE:
		img.set_pixel(x, y, color)


## Set the job type for sprite generation
func set_job(job_name: String) -> void:
	if current_job != job_name:
		current_job = job_name
		_generate_all_sprites()
		_update_sprite()


## Set appearance from party leader's customization
func set_appearance_from_leader(leader: Combatant) -> void:
	"""Update avatar to match the lead party member"""
	if not leader:
		return

	# Get job from leader
	var job_id = "fighter"
	if leader.job:
		job_id = leader.job.get("id", "fighter")

	# Get colors from customization
	if leader.customization:
		_custom_hair_color = leader.customization.hair_color
		_custom_skin_color = leader.customization.skin_tone
		_use_custom_colors = true
	else:
		_use_custom_colors = false

	# Update job and regenerate sprites
	current_job = job_id
	_generate_all_sprites()
	_update_sprite()
	print("[OVERWORLD] Avatar updated: %s (%s)" % [leader.combatant_name, job_id])


## Enable/disable player movement
func set_can_move(enabled: bool) -> void:
	can_move = enabled
	if not enabled:
		velocity = Vector2.ZERO
		is_moving = false


## Teleport player to position
func teleport(new_position: Vector2) -> void:
	position = new_position
	distance_walked = 0.0


## Reset step counter
func reset_step_count() -> void:
	step_count = 0
	distance_walked = 0.0


## Tick 448: read the strongest movement_speed_bonus across the
## party's equipped passives. Returns 1.0 when GameState or
## PassiveSystem aren't available (tests / preload context) or
## no member has a speed passive equipped. Max-wins so a triple-
## speedrun stack doesn't compound to 3.375× — it stays at 1.5.
func _party_movement_speed_bonus() -> float:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not ("player_party" in gs):
		return 1.0
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return 1.0
	var best: float = 1.0
	for member in gs.party_for_queries():
		if not (member is Dictionary):
			continue
		var ep: Variant = member.get("equipped_passives", [])
		if not (ep is Array):
			continue
		for passive_id in ep:
			var passive: Dictionary = ps.get_passive(str(passive_id))
			if passive.is_empty():
				continue
			var me: Variant = passive.get("meta_effects", {})
			if not (me is Dictionary):
				continue
			var b: float = float(me.get("movement_speed_bonus", 1.0))
			if b > best:
				best = b
	## Tick 468: also consult job overworld_abilities.movement_
	## speed_bonus. jobs.json authors Ninja with
	## overworld_abilities = {movement_speed_bonus: 1.5,
	## reduced_encounter_rate: 0.5, can_skip_cutscenes: true} but
	## pre-tick no code path read overworld_abilities at all. A
	## Ninja primary/secondary now nudges the speed via the same
	## max-wins lane as the speedrun_mode passive.
	var js: Node = get_node_or_null("/root/JobSystem")
	if js != null and js.has_method("get_job"):
		for member in gs.party_for_queries():
			if not (member is Dictionary):
				continue
			for slot_key in ["job_id", "secondary_job_id"]:
				var jid_v: Variant = member.get(slot_key, "")
				if not (jid_v is String) or (jid_v as String) == "":
					continue
				var job_data: Dictionary = js.get_job(str(jid_v))
				if job_data.is_empty():
					continue
				var oa: Variant = job_data.get("overworld_abilities", {})
				if not (oa is Dictionary):
					continue
				var jb: float = float(oa.get("movement_speed_bonus", 1.0))
				if jb > best:
					best = jb
	return best


## Item 9: 1.7× while `dash` held (or Settings "Dash: always on"); composes with terrain + party bonus.
func _dash_multiplier() -> float:
	if InputMap.has_action("dash") and Input.is_action_pressed("dash"):
		return DASH_MULTIPLIER
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and gs.has_method("runs_without_holding") and gs.runs_without_holding():
		return DASH_MULTIPLIER
	return 1.0


## Tick 464: combined deferred setup for the tick 449/450/455 passive
## hooks. _ready stays lightweight (sprite + group registration); this
## runs on the next process_frame so first-frame paint isn't blocked
## by Timer / CanvasLayer / Label allocations. Guarded so a scene
## torn down between _ready and the deferred call is a clean no-op.
func _init_passive_hooks() -> void:
	if not is_inside_tree():
		return
	_init_autosave_timer()
	_init_speedrun_hud()


## Tick 449: build a Timer child that fires the periodic autosave.
## Walks the party at start to set the interval from the strongest
## auto_save_interval meta_effect; defaults to disabled when no
## party member has the passive equipped.
func _init_autosave_timer() -> void:
	_autosave_timer = Timer.new()
	_autosave_timer.name = "AutosaveTimer"
	_autosave_timer.one_shot = false
	_autosave_timer.timeout.connect(_on_autosave_timer_timeout)
	add_child(_autosave_timer)
	var interval: float = _party_auto_save_interval()
	if interval > 0.0:
		_autosave_timer.wait_time = interval
		_autosave_timer.start()


## Tick 449: read the smallest non-zero auto_save_interval across
## the party (most-frequent saves win — Speedrunner intent). Returns
## 0.0 when no passive is equipped so the timer stays idle.
func _party_auto_save_interval() -> float:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not ("player_party" in gs):
		return 0.0
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return 0.0
	var best: float = 0.0
	for member in gs.party_for_queries():
		if not (member is Dictionary):
			continue
		var ep: Variant = member.get("equipped_passives", [])
		if not (ep is Array):
			continue
		for passive_id in ep:
			var passive: Dictionary = ps.get_passive(str(passive_id))
			if passive.is_empty():
				continue
			var me: Variant = passive.get("meta_effects", {})
			if not (me is Dictionary):
				continue
			var v: float = float(me.get("auto_save_interval", 0.0))
			if v > 0.0 and (best == 0.0 or v < best):
				best = v
	return best


## Tick 449: timer tick. Skip when the game isn't in a safe save
## state (battle, cutscene) — force_quick_save's _meta_save_bypass
## would override the gate, but a battle save mid-encounter would
## clobber the rewind point cover_ally / bp_recovery were just
## promised. The safer rule: defer the autosave to the next overworld
## tick by leaving the timer alone — it'll re-fire next interval.
func _on_autosave_timer_timeout() -> void:
	var bm: Node = get_node_or_null("/root/BattleManager")
	if bm != null and "current_state" in bm:
		var st: int = int(bm.current_state)
		if st != 0:  # not INACTIVE (BattleState.INACTIVE = 0)
			return
	var ss: Node = get_node_or_null("/root/SaveSystem")
	if ss != null and ss.has_method("_game_over_is_showing") and ss._game_over_is_showing():
		return  # a lost duel's Game Over: the bypass save would keep the dead duelist (#1253)
	if ss != null and ss.has_method("force_quick_save"):
		if ss._game_over_is_showing():  # force_quick_save skips every other gate
			return
		ss.force_quick_save()
		print("[AUTOSAVE] Periodic quicksave fired (autosave passive)")


## Tick 450: spawn a CanvasLayer + Label and a 1s polling Timer
## that drives both visibility (re-checks the passive each second
## so a passive un/equipped mid-run reflects immediately) and the
## live elapsed time. Layer 90 keeps the HUD above gameplay but
## below menus (layer 50+ menus already exist; the existing
## title/overworld_menu sit at layer 50 — 90 stacks above without
## colliding with menu input).
func _init_speedrun_hud() -> void:
	_speedrun_hud_layer = CanvasLayer.new()
	_speedrun_hud_layer.name = "SpeedrunHUD"
	_speedrun_hud_layer.layer = 90
	add_child(_speedrun_hud_layer)
	_speedrun_hud_label = Label.new()
	_speedrun_hud_label.name = "PlaytimeLabel"
	_speedrun_hud_label.anchor_left = 1.0
	_speedrun_hud_label.anchor_top = 0.0
	_speedrun_hud_label.anchor_right = 1.0
	_speedrun_hud_label.anchor_bottom = 0.0
	_speedrun_hud_label.offset_left = -160.0
	_speedrun_hud_label.offset_top = 12.0
	_speedrun_hud_label.offset_right = -12.0
	_speedrun_hud_label.offset_bottom = 36.0
	_speedrun_hud_label.add_theme_color_override("font_color", Color(1.0, 1.0, 0.4))
	_speedrun_hud_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_speedrun_hud_label.add_theme_constant_override("outline_size", 4)
	_speedrun_hud_label.text = ""
	_speedrun_hud_layer.add_child(_speedrun_hud_label)
	## Tick 455: content_radar label — same anchor as the timer
	## label but offset 18px down so they stack cleanly. Lighter
	## green tint distinguishes it from the timer's yellow.
	_content_radar_label = Label.new()
	_content_radar_label.name = "RadarLabel"
	_content_radar_label.anchor_left = 1.0
	_content_radar_label.anchor_top = 0.0
	_content_radar_label.anchor_right = 1.0
	_content_radar_label.anchor_bottom = 0.0
	_content_radar_label.offset_left = -200.0
	_content_radar_label.offset_top = 36.0
	_content_radar_label.offset_right = -12.0
	_content_radar_label.offset_bottom = 60.0
	_content_radar_label.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
	_content_radar_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_content_radar_label.add_theme_constant_override("outline_size", 4)
	_content_radar_label.text = ""
	_speedrun_hud_layer.add_child(_content_radar_label)
	_speedrun_hud_check_timer = Timer.new()
	_speedrun_hud_check_timer.name = "SpeedrunHUDTimer"
	_speedrun_hud_check_timer.one_shot = false
	_speedrun_hud_check_timer.wait_time = 1.0
	_speedrun_hud_check_timer.timeout.connect(_on_speedrun_hud_tick)
	add_child(_speedrun_hud_check_timer)
	_speedrun_hud_check_timer.start()
	_on_speedrun_hud_tick()  # initial paint


## Tick 450: 1Hz HUD refresh. Reads the visibility gate and
## current elapsed playtime each tick.
## Tick 455: also refreshes the content_radar treasure label.
func _on_speedrun_hud_tick() -> void:
	if _speedrun_hud_label == null:
		return
	var visible_now: bool = _party_wants_show_timer()
	_speedrun_hud_label.visible = visible_now
	if visible_now:
		var gs_t: Node = get_node_or_null("/root/GameState")
		if gs_t == null:
			_speedrun_hud_label.text = ""
		elif gs_t.has_method("get_playtime_formatted"):
			_speedrun_hud_label.text = str(gs_t.get_playtime_formatted())
		elif "playtime_seconds" in gs_t:
			_speedrun_hud_label.text = "%.1fs" % float(gs_t.playtime_seconds)
	## Tick 455: content_radar refresh. Independent gate from the
	## timer so a party can run with one without the other.
	## show_secrets wire (2026-07-01): either radar flag lights the
	## label; _build_radar_text gates each segment internally.
	if _content_radar_label != null:
		var radar_on: bool = _party_wants_show_treasure() or _party_wants_show_secrets()
		_content_radar_label.visible = radar_on
		if radar_on:
			_content_radar_label.text = _build_radar_text()


## Tick 450: gate. Mirrors the autosave_before_boss / movement_
## speed_bonus party-walk pattern. Any-wins — one party member
## with show_timer = true is enough to turn the HUD on.
func _party_wants_show_timer() -> bool:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not ("player_party" in gs):
		return false
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return false
	for member in gs.party_for_queries():
		if not (member is Dictionary):
			continue
		var ep: Variant = member.get("equipped_passives", [])
		if not (ep is Array):
			continue
		for passive_id in ep:
			var passive: Dictionary = ps.get_passive(str(passive_id))
			if passive.is_empty():
				continue
			var me: Variant = passive.get("meta_effects", {})
			if not (me is Dictionary):
				continue
			if bool(me.get("show_timer", false)):
				return true
	return false


## Tick 455: gate — content_radar's show_treasure flag. Any-wins
## across the dict-shaped player_party (mirrors show_timer's
## helper). Returns false cleanly when autoloads are absent.
func _party_wants_show_treasure() -> bool:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not ("player_party" in gs):
		return false
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return false
	for member in gs.party_for_queries():
		if not (member is Dictionary):
			continue
		var ep: Variant = member.get("equipped_passives", [])
		if not (ep is Array):
			continue
		for passive_id in ep:
			var passive: Dictionary = ps.get_passive(str(passive_id))
			if passive.is_empty():
				continue
			var me: Variant = passive.get("meta_effects", {})
			if not (me is Dictionary):
				continue
			if bool(me.get("show_treasure", false)):
				return true
	return false


## show_secrets gate (2026-07-01): clone of _party_wants_show_treasure
## for content_radar's OTHER meta_effect — unwired since tick 455 for
## lack of secret entities; cowir-overworld's HiddenPassage (3a5ac00f)
## made them first-class, mirroring the treasure-group contract.
func _party_wants_show_secrets() -> bool:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not ("player_party" in gs):
		return false
	var ps: Node = get_node_or_null("/root/PassiveSystem")
	if ps == null or not ps.has_method("get_passive"):
		return false
	for member in gs.party_for_queries():
		if not (member is Dictionary):
			continue
		var ep: Variant = member.get("equipped_passives", [])
		if not (ep is Array):
			continue
		for passive_id in ep:
			var passive: Dictionary = ps.get_passive(str(passive_id))
			if passive.is_empty():
				continue
			var me: Variant = passive.get("meta_effects", {})
			if not (me is Dictionary):
				continue
			if bool(me.get("show_secrets", false)):
				return true
	return false


## Tick 455: count unopened chests in the "treasure" group. Each
## TreasureChest._ready adds itself to that group; opened chests
## set _is_opened so we skip them. Returns a short labelled string
## or "" when nothing is around (no point showing 0).
## show_secrets wire (2026-07-01): second segment counts undiscovered
## HiddenPassages in the "secrets" group (same contract: group
## registration in _ready, public _is_discovered, story-flag persist).
## Each segment is gated on ITS passive flag so a future passive that
## authors only one of the two lights only its own segment.
func _build_radar_text() -> String:
	var parts: Array[String] = []
	if _party_wants_show_treasure():
		var chests: Array = get_tree().get_nodes_in_group("treasure")
		var unopened: int = 0
		for c in chests:
			if not is_instance_valid(c):
				continue
			if "_is_opened" in c and not c._is_opened:
				unopened += 1
		if unopened > 0:
			parts.append("♦ %d treasure" % unopened)
	if _party_wants_show_secrets():
		var secrets: Array = get_tree().get_nodes_in_group("secrets")
		var undiscovered: int = 0
		for s in secrets:
			if not is_instance_valid(s):
				continue
			if "_is_discovered" in s and not s._is_discovered:
				undiscovered += 1
		if undiscovered > 0:
			parts.append("◈ %d secrets" % undiscovered)
	return " · ".join(parts)


## Find an interactable (NPC, sign, chest, etc.) near the click position
func _find_clicked_interactable(click_pos: Vector2) -> Node2D:
	var interactables = get_tree().get_nodes_in_group("interactables")
	var closest: Node2D = null
	var closest_dist: float = 32.0  # Max click distance to count as clicking on an interactable
	for interactable in interactables:
		if interactable is Node2D and interactable.has_method("interact"):
			var dist = click_pos.distance_to(interactable.global_position)
			if dist < closest_dist:
				closest = interactable
				closest_dist = dist
	return closest
