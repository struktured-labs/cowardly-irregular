extends Node
class_name BattleAnimator

## BattleAnimator - Handles sprite animations for combatants in battle
## 12-bit style battle animations (SNES/Genesis era aesthetic)
##
## Sprite generation has been extracted to:
## - SpriteUtils (src/battle/sprites/_SpriteUtils.gd) - shared helpers, cache, equipment
## - PartySprites (src/battle/sprites/_PartySprites.gd) - hero, mage, thief sprites
## - MonsterSprites (src/battle/sprites/_MonsterSprites.gd) - all monster/enemy sprites
##
## This file retains: AnimState enum, animation playback, instance methods,
## and backward-compatible static proxy methods for external callers.

## Preloaded references to extracted sprite modules
const _SpriteUtils = preload("res://src/battle/sprites/SpriteUtils.gd")
## The drawn (pre-art) sprites: 313 KB that every job and monster has a sheet instead of. Loaded when something asks, never with the battle.
const DRAWN_PARTY := "res://src/battle/sprites/PartySprites.gd"
const DRAWN_MONSTERS := "res://src/battle/sprites/MonsterSprites.gd"
const DRAWN_MONSTERS_EXTRA := "res://src/battle/sprites/MonsterSpritesExtra.gd"

## Animation states for combatants
enum AnimState {
	IDLE,
	ATTACK,
	DEFEND,
	HIT,
	CAST,
	ITEM,
	VICTORY,
	DEFEAT,
	DEAD,
	ADVANCE,
	DEFER,
	LUNGE,
	POWER_STRIKE,
	CLEAVE,
	PROVOKE,
	CAST_FIRE,
	CAST_ICE,
	CAST_LIGHTNING,
	CAST_FIRA,
	HEAL,
	RAISE,
	BUFF,
	STEAL,
	BACKSTAB,
	MUG,
	FLEE,
	BATTLE_HYMN,
	LULLABY,
	DISCORD,
	INSPIRING_MELODY
}

## Animation speeds (frames per animation frame) - slower for visibility
## Reserved for future per-animation speed control
const ANIM_SPEED: Dictionary = {
	"idle": 0.4,
	"attack": 0.25,
	"defend": 0.35,
	"hit": 0.2,
	"cast": 0.3,
	"item": 0.25,
	"victory": 0.35,
	"defeat": 0.3
}

# spell anims degrade to a base pose; EXCLUDES windup/transition anims (lunge/advance/defer) which keep their synchronous-skip contract (cowir-main 2026-07-04)
const ANIM_FALLBACKS: Dictionary = {
	"defeat": "dead", "dead": "defeat",
	"cast": "attack",
	"cast_fire": "cast", "cast_ice": "cast", "cast_lightning": "cast", "cast_fira": "cast",
	"heal": "cast", "raise": "cast", "buff": "cast",
	"battle_hymn": "cast", "lullaby": "cast", "discord": "cast", "inspiring_melody": "cast",
}

## Sprite size configuration - delegates to SpriteUtils for shared constants
const SPRITE_SIZE: int = _SpriteUtils.SPRITE_SIZE
const BASE_SIZE: int = _SpriteUtils.BASE_SIZE
const SPRITE_SCALE: float = _SpriteUtils.SPRITE_SCALE

## Clear the sprite cache (call when equipment changes or on memory pressure)
static func clear_sprite_cache() -> void:
	_SpriteUtils.clear_sprite_cache()

## Pre-warm the cache for common sprite types (call during loading screens)
static func prewarm_cache(monster_ids: Array = [], party_jobs: Array = []) -> void:
	"""Pre-generate and cache sprites for anticipated encounters."""
	# Pre-warm common monsters and minibosses
	for id in monster_ids:
		match id:
			"slime": load(DRAWN_MONSTERS).create_slime_sprite_frames()
			"skeleton": load(DRAWN_MONSTERS).create_skeleton_sprite_frames()
			"ghost": load(DRAWN_MONSTERS).create_specter_sprite_frames()
			"imp": load(DRAWN_MONSTERS).create_imp_sprite_frames()
			"wolf": load(DRAWN_MONSTERS).create_wolf_sprite_frames()
			"snake": load(DRAWN_MONSTERS).create_viper_sprite_frames()
			"bat": load(DRAWN_MONSTERS).create_bat_sprite_frames()
			"mushroom": load(DRAWN_MONSTERS).create_fungoid_sprite_frames()
			"goblin": load(DRAWN_MONSTERS).create_goblin_sprite_frames()
			"cave_rat": load(DRAWN_MONSTERS).create_cave_rat_sprite_frames()
			"rat_guard": load(DRAWN_MONSTERS).create_rat_guard_sprite_frames()
			"shadow_knight": load(DRAWN_MONSTERS).create_shadow_knight_sprite_frames()
			"cave_troll": load(DRAWN_MONSTERS).create_cave_troll_sprite_frames()
			"cave_rat_king": load(DRAWN_MONSTERS).create_cave_rat_king_sprite_frames()
			"fire_dragon": load(DRAWN_MONSTERS).create_fire_dragon_sprite_frames()
			"ice_dragon": load(DRAWN_MONSTERS).create_ice_dragon_sprite_frames()
			"lightning_dragon": load(DRAWN_MONSTERS).create_lightning_dragon_sprite_frames()
			"shadow_dragon": load(DRAWN_MONSTERS).create_shadow_dragon_sprite_frames()
			"clockwork_sentinel": load(DRAWN_MONSTERS).create_clockwork_sentinel_sprite_frames()
			"steam_rat": load(DRAWN_MONSTERS).create_steam_rat_sprite_frames()
			"brass_golem": load(DRAWN_MONSTERS).create_brass_golem_sprite_frames()
			"cog_swarm": load(DRAWN_MONSTERS).create_cog_swarm_sprite_frames()
			"pipe_phantom": load(DRAWN_MONSTERS).create_pipe_phantom_sprite_frames()
			"assembly_line_automaton": load(DRAWN_MONSTERS).create_assembly_line_automaton_sprite_frames()
			"shift_supervisor": load(DRAWN_MONSTERS).create_shift_supervisor_sprite_frames()
			"rust_elemental": load(DRAWN_MONSTERS).create_rust_elemental_sprite_frames()
			"toxic_sludge": load(DRAWN_MONSTERS).create_toxic_sludge_sprite_frames()
			"conveyor_gremlin": load(DRAWN_MONSTERS).create_conveyor_gremlin_sprite_frames()
	# Pre-warm party jobs
	for job_data in party_jobs:
		var job_id = job_data.get("job_id", "fighter")
		var weapon_id = job_data.get("weapon_id", "")
		match job_id:
			"fighter": load(DRAWN_PARTY).create_hero_sprite_frames(weapon_id)
			"cleric": load(DRAWN_PARTY).create_mage_sprite_frames(Color(0.9, 0.9, 1.0), weapon_id)
			"mage": load(DRAWN_PARTY).create_mage_sprite_frames(Color(0.15, 0.1, 0.25), weapon_id)
			"rogue": load(DRAWN_PARTY).create_thief_sprite_frames(weapon_id)
			"bard": load(DRAWN_PARTY).create_hero_sprite_frames(weapon_id)
			"speculator": load(DRAWN_PARTY).create_hero_sprite_frames(weapon_id)

## Helper aliases delegating to SpriteUtils (backward compatibility)
static func _s(value: float) -> int: return _SpriteUtils._s(value)
static func _sf(value: float) -> float: return _SpriteUtils._sf(value)
static func _safe_pixel(img: Image, x: int, y: int, color: Color) -> void: _SpriteUtils._safe_pixel(img, x, y, color)
static func get_weapon_visual(weapon_id: String) -> Dictionary: return _SpriteUtils.get_weapon_visual(weapon_id)

## Current animation state
var current_state: AnimState = AnimState.IDLE
var current_frame: int = 0
var frame_timer: float = 0.0
var is_playing: bool = false
var loop_animation: bool = true
var _real_time_victory: bool = false
## A bespoke one-shot (an ability's own art) is in flight: it returns to rest when it ends, like the base poses do.
var _named_one_shot: bool = false
var on_animation_complete: Callable

## Reference to the sprite node
var sprite: AnimatedSprite2D

## Current animation tween (stored for cleanup/cancellation)
var _current_tween: Tween = null

## Animation callbacks
signal animation_started(state: AnimState)
signal animation_finished(state: AnimState)


func _init() -> void:
	"""Initialize the animator"""
	pass


func setup(animated_sprite: AnimatedSprite2D) -> void:
	"""Setup the animator with a sprite"""
	sprite = animated_sprite
	if sprite:
		sprite.animation_finished.connect(_on_sprite_animation_finished)


func _exit_tree() -> void:
	"""Cleanup when animator is freed"""
	# Kill any running tween
	if _current_tween and _current_tween.is_valid():
		_current_tween.kill()
	_current_tween = null

	# Disconnect signal if sprite still valid
	if sprite and is_instance_valid(sprite):
		if sprite.animation_finished.is_connected(_on_sprite_animation_finished):
			sprite.animation_finished.disconnect(_on_sprite_animation_finished)


## A win is the fight's last pose: a swing, cast or steal queued before it but landing after (a melee lunge's contact
## callback) must not replace it, or that member "just sat there" through the fanfare (struktured 2026-11-07). Only death,
## defeat or another victory may follow. The caller's on_complete still runs, so action chains don't stall.
func _celebrating(on_complete: Callable) -> bool:
	if current_state != AnimState.VICTORY:
		return false
	if on_complete.is_valid():
		on_complete.call()
	return true


func play_animation(state: AnimState, loop: bool = false, on_complete: Callable = Callable()) -> void:
	"""Play an animation state"""
	if state != AnimState.VICTORY and state != AnimState.DEFEAT and state != AnimState.DEAD and _celebrating(on_complete):
		return
	if not sprite:
		push_warning("BattleAnimator: No sprite assigned!")
		# Invoke callback so queued action chains don't stall on a missing sprite.
		if on_complete.is_valid():
			on_complete.call()
		return

	current_state = state
	loop_animation = loop
	on_animation_complete = on_complete
	is_playing = true
	current_frame = 0

	# Map state to animation name, degrading through the fallback chain if the sheet lacks it
	var anim_name = _resolve_animation(_get_animation_name(state))
	if state == AnimState.IDLE and held_pose != "" and has_named_animation(held_pose):
		anim_name = held_pose

	_sync_victory_rate()
	_named_one_shot = false
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(anim_name):
		sprite.play(anim_name, rate_for(anim_name))
		animation_started.emit(state)
	else:
		push_warning("BattleAnimator: Animation '%s' not found!" % anim_name)
		is_playing = false
		# Invoke callback synchronously so battle action chains that depend on
		# on_complete (e.g. "play attack → trigger damage on finish") don't
		# silently stall when an animation is missing.
		if on_complete.is_valid():
			on_complete.call()


## Poses that keep their own clock: rest loops, the death fall, and victory (real time, _sync_victory_rate).
const UNPACED: Array[String] = ["idle", "weak", "walk", "dead", "defeat", "victory"]

## Seconds of game time the owner gives a one-shot (a swing, a cast) before the next beat. Unset = no pacing.
## A sheet longer than the budget plays FASTER so every frame is drawn, instead of being cut by the idle snap.
var swing_budget_provider: Callable = Callable()


## Game seconds `anim_name` takes at its authored rate; 0 when the sheet lacks it.
func animation_length(anim_name: String) -> float:
	if sprite == null or sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(anim_name):
		return 0.0
	var frames: SpriteFrames = sprite.sprite_frames
	var fps: float = frames.get_animation_speed(anim_name)
	if fps <= 0.0:
		return 0.0
	var total := 0.0
	for i in frames.get_frame_count(anim_name):
		total += frames.get_frame_duration(anim_name, i)
	return total / fps


## The playback rate that fits `anim_name` into the owner's budget; never slower than authored.
func rate_for(anim_name: String) -> float:
	if anim_name in UNPACED or not swing_budget_provider.is_valid():
		return 1.0
	var budget: float = float(swing_budget_provider.call())
	if budget <= 0.0:
		return 1.0
	return maxf(1.0, animation_length(anim_name) / budget)


## Game seconds `anim_name` takes as it will be PLAYED (paced into the budget).
func played_length(anim_name: String) -> float:
	return animation_length(anim_name) / rate_for(anim_name)


## Game seconds from a swing's first frame to its IMPACT frame as played; 0 = it lands at once (the default,
## and every sheet without an authored `impact_frames` entry in sprite_manifest.json).
func impact_time(anim_name: String) -> float:
	return _authored_frame_time(anim_name, "impact_frames")


## When a two-hit swing's SECOND hit lands (the sheet's `second_impact_frames`), paced like impact_time; 0 = none authored.
func second_impact_time(anim_name: String) -> float:
	return _authored_frame_time(anim_name, "second_impact_frames")


func _authored_frame_time(anim_name: String, meta_key: String) -> float:
	if sprite == null or sprite.sprite_frames == null or not sprite.sprite_frames.has_animation(anim_name):
		return 0.0
	var frames: SpriteFrames = sprite.sprite_frames
	var authored: Dictionary = frames.get_meta(meta_key, {})
	var at: int = clampi(int(authored.get(anim_name, 0)), 0, frames.get_frame_count(anim_name) - 1)
	var fps: float = frames.get_animation_speed(anim_name)
	if at <= 0 or fps <= 0.0:
		return 0.0
	var total := 0.0
	for i in at:
		total += frames.get_frame_duration(anim_name, i)
	return total / fps / rate_for(anim_name)


## The animation a melee swing will actually play: the ability's own art when the sheet has it, else the attack.
func swing_anim_name(ability_anim: String = "") -> String:
	if ability_anim != "" and has_named_animation(ability_anim):
		return ability_anim
	return _resolve_animation("attack")


## A one-shot pose is still drawing its frames (a swing, a cast, a hit), so an idle snap now would cut it.
func one_shot_running() -> bool:
	if sprite == null or not is_instance_valid(sprite) or sprite.sprite_frames == null:
		return false
	if not sprite.is_playing() or not sprite.sprite_frames.has_animation(sprite.animation):
		return false
	return not sprite.sprite_frames.get_animation_loop(sprite.animation)


## Asks the owner what "at rest" means for this combatant: "idle", "weak" or "dead".
## Unset = always idle, so enemies and old callers are byte-identical. The gate on
## has_animation is load-bearing — procedural sheets have no weak/dead and must idle.
var rest_state_provider: Callable = Callable()


func rest_anim_name() -> String:
	var want := "idle"
	if rest_state_provider.is_valid():
		want = str(rest_state_provider.call())
	if want != "idle" and sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation(want):
		return want
	return "idle"


func set_idle() -> void:
	"""Return the sprite to its REST state — idle, or weak/dead when the provider says so."""
	var want := rest_anim_name()
	if current_state == AnimState.VICTORY:
		current_state = AnimState.IDLE  # an explicit rest leaves the win; only late swings are refused
	if want == "idle":
		play_animation(AnimState.IDLE, true)
		return
	current_state = AnimState.DEAD if want == "dead" else AnimState.IDLE
	_sync_victory_rate()
	loop_animation = want != "dead"
	is_playing = false
	if sprite:
		# struktured 2026-09-06 "bard/mage in up/down cycle": the fall is one-shot — replaying it every rest re-resolve made the corpse stand up and drop again. Already fallen = hold the last frame.
		if want == "dead" and sprite.animation == "dead":
			return
		sprite.play(want)


func play_attack(on_complete: Callable = Callable()) -> void:
	"""Play attack animation"""
	play_animation(AnimState.ATTACK, false, on_complete)


func play_defend(on_complete: Callable = Callable()) -> void:
	"""Play defend animation"""
	play_animation(AnimState.DEFEND, false, on_complete)


func play_hit(on_complete: Callable = Callable()) -> void:
	"""Play hit/damage animation"""
	play_animation(AnimState.HIT, false, on_complete)


func play_cast(on_complete: Callable = Callable()) -> void:
	"""Play spell cast animation"""
	play_animation(AnimState.CAST, false, on_complete)


func play_item(on_complete: Callable = Callable()) -> void:
	"""Play item use animation"""
	play_animation(AnimState.ITEM, false, on_complete)


func play_victory(on_complete: Callable = Callable()) -> void:
	"""Play victory animation"""
	play_animation(AnimState.VICTORY, true, on_complete)


## The level-up celebration (struktured 2026-11-29: "they should celebrate somehow when they level up").
## A sheet that carries a "level_up" pose (an artist drop, or a stand-in declared outside his folder)
## plays it once and settles into the victory hold; a sheet without one replays victory. Either way the
## character HOPS (a squash-and-stretch on the sprite's offset, never its position, so the home anchor
## the victory cards read stays put) and flashes gold. Still a win pose: current_state stays VICTORY, so
## _celebrating keeps a late swing from replacing it.
const LEVEL_UP_ANIM := "level_up"
const LEVEL_UP_HOP_PX := 22.0


func play_level_up() -> void:
	if not sprite or not is_instance_valid(sprite):
		return
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(LEVEL_UP_ANIM):
		current_state = AnimState.VICTORY
		loop_animation = true  # the finish handler leaves a VICTORY-state one-shot alone; the callback settles it
		is_playing = true
		_named_one_shot = false
		on_animation_complete = func() -> void:
			play_victory()
		sprite.play(LEVEL_UP_ANIM)
	else:
		play_victory()
	_level_up_hop()


func _level_up_hop() -> void:
	var base_offset: Vector2 = sprite.offset
	var base_scale: Vector2 = sprite.scale
	var base_mod: Color = sprite.self_modulate
	var hop := sprite.create_tween().set_ignore_time_scale(true)  # real time, like the victory pose
	hop.tween_property(sprite, "scale", Vector2(base_scale.x * 1.08, base_scale.y * 0.9), 0.07)
	hop.tween_property(sprite, "scale", Vector2(base_scale.x * 0.94, base_scale.y * 1.08), 0.08)
	hop.parallel().tween_property(sprite, "offset:y", base_offset.y - LEVEL_UP_HOP_PX / maxf(0.01, absf(base_scale.y)), 0.16) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	hop.parallel().tween_property(sprite, "self_modulate", Color(1.6, 1.4, 0.7, base_mod.a), 0.08)
	hop.tween_property(sprite, "offset:y", base_offset.y, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	hop.parallel().tween_property(sprite, "self_modulate", base_mod, 0.3)
	hop.tween_property(sprite, "scale", Vector2(base_scale.x * 1.06, base_scale.y * 0.92), 0.05)
	hop.tween_property(sprite, "scale", base_scale, 0.1)


func play_defeat(on_complete: Callable = Callable()) -> void:
	"""Play defeat animation"""
	play_animation(AnimState.DEFEAT, false, on_complete)


func play_backstab(on_complete: Callable = Callable()) -> void:
	"""Quick diagonal lunge attack animation"""
	if _celebrating(on_complete):
		return
	if not sprite:
		if on_complete.is_valid():
			on_complete.call()
		return

	# Kill any existing animation tween
	if _current_tween and _current_tween.is_valid():
		_current_tween.kill()

	# Store original position
	var original_pos = sprite.position

	# Quick diagonal dash forward-left
	_current_tween = create_tween()
	var tween = _current_tween
	tween.set_trans(Tween.TRANS_EXPO)
	tween.tween_property(sprite, "position", original_pos + Vector2(-30, -15), 0.1)

	# Play attack animation during the lunge
	tween.tween_callback(func():
		if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation("attack"):
			sprite.play("attack")
	)

	# Hold at strike position briefly
	tween.tween_interval(0.15)

	# Return to original position
	tween.tween_property(sprite, "position", original_pos, 0.15)

	# Return to idle
	tween.tween_callback(func():
		if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation("idle"):
			sprite.play(rest_anim_name())
		if on_complete.is_valid():
			on_complete.call()
	)


func play_steal(on_complete: Callable = Callable()) -> void:
	"""Stealth-travel steal (struktured 2026-08-14: 'something stealthy to travel to the monster and back')"""
	if _celebrating(on_complete):
		return
	if not sprite:
		if on_complete.is_valid():
			on_complete.call()
		return
	if not BattleJuice.flag("steal_sauce") or BattleJuice.battle_tier() == BattleJuice.Tier.OFF:
		_play_steal_basic(on_complete)
		return
	_play_stealth_travel(on_complete, false)


func play_mug(on_complete: Callable = Callable()) -> void:
	"""Mug = the loud cousin: same stealth travel plus spin and a gold grab-flash"""
	if _celebrating(on_complete):
		return
	if not sprite:
		if on_complete.is_valid():
			on_complete.call()
		return
	if not BattleJuice.flag("steal_sauce") or BattleJuice.battle_tier() == BattleJuice.Tier.OFF:
		_play_mug_basic(on_complete)
		return
	_play_stealth_travel(on_complete, true)


## Travel target: the nearest enemy's column via the battle scene (BattleJuice.burst_host); fixed hop when unavailable
func _stealth_apex() -> Vector2:
	var scene = BattleJuice.burst_host
	if scene and is_instance_valid(scene) and "enemy_sprite_nodes" in scene:
		var best: Node2D = null
		var best_d := INF
		for e in scene.enemy_sprite_nodes:
			if e and is_instance_valid(e) and e.visible:
				var d: float = absf(e.global_position.x - sprite.global_position.x)
				if d > 1.0 and d < best_d:
					best_d = d
					best = e
		if best:
			return sprite.position + Vector2(best.global_position.x - sprite.global_position.x + 40.0, 0)
	return sprite.position + Vector2(-90, 0)


func _play_stealth_travel(on_complete: Callable, aggressive: bool) -> void:
	if _current_tween and _current_tween.is_valid():
		_current_tween.kill()
	var original_pos = sprite.position
	var original_mod = sprite.modulate
	var apex := _stealth_apex()
	if sprite.sprite_frames and sprite.sprite_frames.has_animation("attack"):
		sprite.play("attack")
	_current_tween = create_tween()
	var tween = _current_tween
	# Stealth engage: go translucent, ghosts trail the dash
	tween.tween_property(sprite, "modulate:a", 0.4, 0.05)
	tween.tween_callback(func() -> void:
		for gi in range(3):
			if sprite and is_instance_valid(sprite):
				sprite.get_tree().create_timer(0.03 + 0.035 * gi).timeout.connect(BattleJuice.spawn_ghost.bind(sprite)))
	tween.set_trans(Tween.TRANS_EXPO)
	tween.set_ease(Tween.EASE_IN)
	tween.tween_property(sprite, "position", apex, 0.14)
	if aggressive:
		tween.parallel().tween_property(sprite, "rotation", 0.3, 0.14)
	# The grab: vanish-blink + swipe burst at the mark
	tween.tween_callback(func() -> void:
		if sprite and is_instance_valid(sprite):
			BattleJuice.spawn_burst(sprite.global_position + Vector2(-24, -8), Vector2(-0.6, -0.4), 8, Color(0.75, 0.95, 1.0), 300.0))
	tween.tween_property(sprite, "modulate:a", 0.12, 0.04)
	tween.tween_property(sprite, "modulate:a", 0.4, 0.05)
	if aggressive:
		tween.tween_property(sprite, "modulate", Color(1.25, 1.05, 0.7, 0.4), 0.05)
	# Expo dash home, re-materialize, loot glint
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(sprite, "position", original_pos, 0.16)
	if aggressive:
		tween.parallel().tween_property(sprite, "rotation", 0.0, 0.16)
	tween.tween_property(sprite, "modulate", original_mod, 0.06)
	tween.tween_callback(func() -> void:
		if sprite and is_instance_valid(sprite):
			BattleJuice.spawn_burst(sprite.global_position + Vector2(0, -20), Vector2(0, -1), 6, Color(1.0, 0.85, 0.3), 160.0)
		if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation("idle"):
			sprite.play(rest_anim_name())
		if on_complete.is_valid():
			on_complete.call())


func _play_steal_basic(on_complete: Callable = Callable()) -> void:
	"""Legacy quick dash — the OFF-tier / flag-off fallback"""
	if not sprite:
		if on_complete.is_valid():
			on_complete.call()
		return

	# Kill any existing animation tween
	if _current_tween and _current_tween.is_valid():
		_current_tween.kill()

	var original_pos = sprite.position

	# Play attack animation
	if sprite.sprite_frames and sprite.sprite_frames.has_animation("attack"):
		sprite.play("attack")

	# Quick dash forward
	_current_tween = create_tween()
	var tween = _current_tween
	tween.set_trans(Tween.TRANS_BACK)
	tween.tween_property(sprite, "position", original_pos + Vector2(-50, 0), 0.12)

	# Flash (invisible briefly = "grab")
	tween.tween_property(sprite, "modulate:a", 0.5, 0.05)
	tween.tween_property(sprite, "modulate:a", 1.0, 0.05)

	# Quick dash back
	tween.set_trans(Tween.TRANS_EXPO)
	tween.tween_property(sprite, "position", original_pos, 0.15)

	# Return to idle
	tween.tween_callback(func():
		if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation("idle"):
			sprite.play(rest_anim_name())
		if on_complete.is_valid():
			on_complete.call()
	)


func _play_mug_basic(on_complete: Callable = Callable()) -> void:
	"""Legacy dash+spin — the OFF-tier / flag-off fallback"""
	if not sprite:
		if on_complete.is_valid():
			on_complete.call()
		return

	# Kill any existing animation tween
	if _current_tween and _current_tween.is_valid():
		_current_tween.kill()

	var original_pos = sprite.position

	# Play attack animation
	if sprite.sprite_frames and sprite.sprite_frames.has_animation("attack"):
		sprite.play("attack")

	# Aggressive dash forward with spin effect
	_current_tween = create_tween()
	var tween = _current_tween
	tween.set_trans(Tween.TRANS_EXPO)
	tween.tween_property(sprite, "position", original_pos + Vector2(-45, 0), 0.1)
	tween.parallel().tween_property(sprite, "rotation", 0.3, 0.1)

	# Strike and grab
	tween.tween_interval(0.08)
	tween.tween_property(sprite, "modulate", Color(1.2, 1.0, 0.8), 0.05)  # Flash gold
	tween.tween_property(sprite, "modulate", Color.WHITE, 0.05)

	# Return with spin
	tween.tween_property(sprite, "position", original_pos, 0.15)
	tween.parallel().tween_property(sprite, "rotation", 0.0, 0.15)

	# Back to idle
	tween.tween_callback(func():
		if sprite and sprite.sprite_frames and sprite.sprite_frames.has_animation("idle"):
			sprite.play(rest_anim_name())
		if on_complete.is_valid():
			on_complete.call()
	)


func play_lunge(on_complete: Callable = Callable()) -> void:
	"""Play windup/lunge animation before an attack lands.
	   Falls back gracefully when SpriteFrames has no 'lunge' animation —
	   play_animation invokes on_complete synchronously (commit 0a02aed)."""
	play_animation(AnimState.LUNGE, false, on_complete)


## A pose worn in place of idle while it is set (a boss holding its charge); "" for the ordinary idle.
var held_pose: String = ""


## Wear `pose` wherever idle would show, or drop it with ""; a sheet without the pose keeps its idle. An action mid-play is not cut.
func hold_pose(pose: String) -> void:
	var was: String = held_pose
	held_pose = pose
	if sprite == null or sprite.sprite_frames == null or _celebrating(Callable()):
		return
	if was != pose and current_state == AnimState.IDLE and not _named_one_shot:
		play_animation(AnimState.IDLE, true)


## Does this combatant's sheet actually carry `anim_name`? Callers use it to prefer bespoke
## per-ability art over the generic `animation` field without changing behaviour when it is absent.
func has_named_animation(anim_name: String) -> bool:
	return sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(anim_name)


## The sheet animation `play_named_animation(anim_name)` ends up SHOWING, for a caller that times something to the pose:
## the name itself when the sheet has it, else the swing for the names that fall back to an attack, else the cast
## (which a sheet with no cast draws as its attack). The few bespoke fallbacks (steal, backstab, mug, flee, defer) read as cast.
func shown_animation_for(anim_name: String) -> String:
	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation(anim_name):
		return anim_name
	if anim_name in ["power_strike", "cleave", "provoke", "strike", "riff", "advance", "lunge", "dash"]:
		return _resolve_animation("attack")
	return _resolve_animation("cast")


func play_named_animation(anim_name: String, on_complete: Callable = Callable()) -> void:
	if _celebrating(on_complete):
		return
	if not sprite:
		if on_complete.is_valid():
			on_complete.call()
		return
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(anim_name):
		current_state = AnimState.IDLE
		loop_animation = false
		on_animation_complete = on_complete
		is_playing = true
		_named_one_shot = not sprite.sprite_frames.get_animation_loop(anim_name) and not (anim_name in UNPACED)
		sprite.play(anim_name, rate_for(anim_name))
	else:
		match anim_name:
			"power_strike", "cleave", "provoke":
				play_attack(on_complete)
			"strike":
				# Rogue free-move — physical attack fallback (not cast)
				play_attack(on_complete)
			"cast_fire", "cast_ice", "cast_lightning", "cast_fira":
				play_cast(on_complete)
			"heal", "raise", "buff":
				play_cast(on_complete)
			"steal":
				play_steal(on_complete)
			"backstab":
				play_backstab(on_complete)
			"mug":
				play_mug(on_complete)
			"flee":
				play_item(on_complete)
			"riff":
				# Bard free-move — physical 1.0x and replaces_attack, so it swings like Strike (not cast)
				play_attack(on_complete)
			"battle_hymn", "lullaby", "discord", "inspiring_melody":
				play_cast(on_complete)
			"pray", "channel":
				play_cast(on_complete)
			"advance":
				play_attack(on_complete)
			"defer":
				play_defend(on_complete)
			"lunge", "dash":
				# No dedicated lunge anim — fall back to attack so combat flow
				# continues without stalling. The on_complete still fires.
				play_attack(on_complete)
			_:
				play_cast(on_complete)


func _get_animation_name(state: AnimState) -> String:
	"""Convert animation state to string name"""
	match state:
		AnimState.IDLE: return "idle"
		AnimState.ATTACK: return "attack"
		AnimState.DEFEND: return "defend"
		AnimState.HIT: return "hit"
		AnimState.CAST: return "cast"
		AnimState.ITEM: return "item"
		AnimState.VICTORY: return "victory"
		AnimState.DEFEAT: return "defeat"
		AnimState.DEAD: return "dead"
		AnimState.ADVANCE: return "advance"
		AnimState.DEFER: return "defer"
		AnimState.LUNGE: return "lunge"
		AnimState.POWER_STRIKE: return "power_strike"
		AnimState.CLEAVE: return "cleave"
		AnimState.PROVOKE: return "provoke"
		AnimState.CAST_FIRE: return "cast_fire"
		AnimState.CAST_ICE: return "cast_ice"
		AnimState.CAST_LIGHTNING: return "cast_lightning"
		AnimState.CAST_FIRA: return "cast_fira"
		AnimState.HEAL: return "heal"
		AnimState.RAISE: return "raise"
		AnimState.BUFF: return "buff"
		AnimState.STEAL: return "steal"
		AnimState.BACKSTAB: return "backstab"
		AnimState.MUG: return "mug"
		AnimState.FLEE: return "flee"
		AnimState.BATTLE_HYMN: return "battle_hymn"
		AnimState.LULLABY: return "lullaby"
		AnimState.DISCORD: return "discord"
		AnimState.INSPIRING_MELODY: return "inspiring_melody"
	return "idle"


## Walk the explicit ANIM_FALLBACKS chain (cycle-guarded); unmapped anims return unchanged so the caller's sync-skip path still runs
func _resolve_animation(anim_name: String) -> String:
	if sprite == null or sprite.sprite_frames == null:
		return anim_name
	if sprite.sprite_frames.has_animation(anim_name):
		return anim_name
	var seen: Dictionary = {}
	var name: String = anim_name
	while ANIM_FALLBACKS.has(name) and not seen.has(name):
		seen[name] = true
		name = ANIM_FALLBACKS[name]
		if sprite.sprite_frames.has_animation(name):
			return name
	return anim_name  # no chain entry resolved — caller warns + fires on_complete


func _process(_delta: float) -> void:
	_sync_victory_rate()


## Victory plays in REAL time; battle speed is Engine.time_scale and the pose must not follow it (struktured 2026-09-26).
func _sync_victory_rate() -> void:
	if not sprite or not is_instance_valid(sprite):
		return
	if current_state == AnimState.VICTORY:
		if Engine.time_scale > 0.0:
			sprite.speed_scale = 1.0 / Engine.time_scale
		_real_time_victory = true
	elif _real_time_victory:
		sprite.speed_scale = 1.0
		_real_time_victory = false


func _on_sprite_animation_finished() -> void:
	"""Handle animation completion"""
	animation_finished.emit(current_state)
	var ended: StringName = sprite.animation if sprite and is_instance_valid(sprite) else &""
	var named: bool = _named_one_shot
	_named_one_shot = false

	# Call completion callback if set
	if on_animation_complete.is_valid():
		on_animation_complete.call()
		on_animation_complete = Callable()

	# Return to idle unless it's a looping animation — the finished DEAD fall is the rest state itself; re-entering set_idle here replayed it forever.
	if not loop_animation and current_state != AnimState.IDLE and current_state != AnimState.DEAD:
		set_idle()
	## A bespoke one-shot carries current_state IDLE, so the rule above skipped it and it held its last frame
	## until the scene's idle snap. It rests like the base poses, unless its callback already started another.
	elif named and current_state == AnimState.IDLE and sprite and is_instance_valid(sprite) \
			and sprite.animation == ended and not sprite.is_playing():
		set_idle()

	is_playing = false


## =================
## BACKWARD-COMPATIBLE PROXY METHODS
## =================
## These static methods delegate to PartySprites / MonsterSprites
## so that external code calling BattleAnimator.create_*_sprite_frames()
## continues to work without modification.

## Party sprite proxies
static func create_hero_sprite_frames(weapon_id: String = "") -> SpriteFrames:
	return load(DRAWN_PARTY).create_hero_sprite_frames(weapon_id)

static func create_mage_sprite_frames(robe_color: Color = Color(0.15, 0.1, 0.25), weapon_id: String = "") -> SpriteFrames:
	return load(DRAWN_PARTY).create_mage_sprite_frames(robe_color, weapon_id)

static func create_thief_sprite_frames(weapon_id: String = "") -> SpriteFrames:
	return load(DRAWN_PARTY).create_thief_sprite_frames(weapon_id)

## Monster sprite proxies
static func create_slime_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_slime_sprite_frames()

static func create_skeleton_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_skeleton_sprite_frames()

static func create_specter_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_specter_sprite_frames()

static func create_imp_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_imp_sprite_frames()

static func create_wolf_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_wolf_sprite_frames()

static func create_viper_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_viper_sprite_frames()

static func create_bat_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_bat_sprite_frames()

static func create_fungoid_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_fungoid_sprite_frames()

static func create_goblin_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_goblin_sprite_frames()

static func create_shadow_knight_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_shadow_knight_sprite_frames()

static func create_cave_troll_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_cave_troll_sprite_frames()

static func create_cave_rat_king_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_cave_rat_king_sprite_frames()

static func create_cave_rat_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_cave_rat_sprite_frames()

static func create_rat_guard_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_rat_guard_sprite_frames()

static func create_fire_dragon_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_fire_dragon_sprite_frames()

static func create_ice_dragon_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_ice_dragon_sprite_frames()

static func create_lightning_dragon_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_lightning_dragon_sprite_frames()

static func create_shadow_dragon_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_shadow_dragon_sprite_frames()

static func create_clockwork_sentinel_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_clockwork_sentinel_sprite_frames()

static func create_steam_rat_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_steam_rat_sprite_frames()

static func create_brass_golem_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_brass_golem_sprite_frames()

static func create_cog_swarm_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_cog_swarm_sprite_frames()

static func create_pipe_phantom_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_pipe_phantom_sprite_frames()

static func create_assembly_line_automaton_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_assembly_line_automaton_sprite_frames()

static func create_shift_supervisor_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_shift_supervisor_sprite_frames()

static func create_rust_elemental_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_rust_elemental_sprite_frames()

static func create_toxic_sludge_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_toxic_sludge_sprite_frames()

static func create_conveyor_gremlin_sprite_frames() -> SpriteFrames:
	return load(DRAWN_MONSTERS).create_conveyor_gremlin_sprite_frames()
