extends CanvasLayer

## The way into a battle: each kind of monster has its own look, and one without takes the place's: field, dungeon or boss. Built for a weak TV, so each is a few flat shapes or one cheap pass.

signal transition_started(effect_name: String)
signal transition_midpoint()  # When screen is fully covered
signal transition_finished()
## The frozen picture and the ink behind it now hide the field completely, so nothing under them needs drawing.
signal field_covered()

enum Style {
	IRIS,       # no entry was played (a retry, a chained battle): the plain iris opens
	CUT,        # field: the picture is sliced once per foe and the pieces slide apart
	LIGHTS_OUT, # dungeon: the dark closes in cell by cell, and a pair of eyes opens for each foe
	SHATTER,    # boss: the screen cracks from one point, holds, and falls
	DRIP,       # slimes and fungi: the picture melts down in columns
	SPIRAL,     # bats and imps: the picture spins away down a hole
	POUNCE,     # wolves: three claws tear it and it bursts at you
	SLAM,       # goblins, trolls, ogres: three blows and it falls off the wall
	CURTAIN,    # witches and showmen: a curtain closes on it, and opens on the fight
	BLOCKS,     # ghosts and glitches: it loses its detail until nothing is left
	SLITHER,    # snakes: it slides off in bands, one way and the other
	WEB,        # spiders: a web is spun over it and filled in
	SHOCKWAVE,  # elementals and sentinels: a ring bursts from the middle and leaves the dark behind it
}

## The look each kind of monster brings. A kind that isn't here takes the place's look, and a boss that isn't here shatters the screen.
const FOE_LOOK: Dictionary = {
	"slime": Style.DRIP, "adaptive_slime": Style.DRIP, "mushroom": Style.DRIP, "fungoid": Style.DRIP, "elder_mushroom": Style.DRIP,
	"toxic_sludge": Style.DRIP, "memory_leak": Style.DRIP,
	"bat": Style.SPIRAL, "giant_bat": Style.SPIRAL, "imp": Style.SPIRAL, "spiteful_crow": Style.SPIRAL, "cog_swarm": Style.SPIRAL,
	"conveyor_gremlin": Style.SPIRAL, "recursive_loop": Style.SPIRAL,
	"wolf": Style.POUNCE, "dire_wolf": Style.POUNCE, "ice_wolf": Style.POUNCE, "blood_wolf_alpha": Style.POUNCE, "unassuming_dog": Style.POUNCE,
	"goblin": Style.SLAM, "troll": Style.SLAM, "cave_troll": Style.SLAM, "ogre": Style.SLAM, "barbarian": Style.SLAM,
	"skate_punk": Style.SLAM, "brass_golem": Style.SLAM, "crystal_golem": Style.SLAM, "assembly_line_automaton": Style.SLAM,
	"witch": Style.CURTAIN, "new_age_retro_hippie": Style.CURTAIN, "cranky_lady": Style.CURTAIN, "shift_supervisor": Style.CURTAIN,
	"bard_hostile_courtier": Style.CURTAIN, "shadow_dragon": Style.CURTAIN,
	"ghost": Style.BLOCKS, "specter": Style.BLOCKS, "cartographer_wraith": Style.BLOCKS, "data_wraith": Style.BLOCKS, "pipe_phantom": Style.BLOCKS,
	"time_phantom": Style.BLOCKS, "corrupted_sprite": Style.BLOCKS, "glitch_entity": Style.BLOCKS, "script_error": Style.BLOCKS,
	"rogue_process": Style.BLOCKS, "null_entity": Style.BLOCKS, "forgotten_variable": Style.BLOCKS, "empty_set": Style.BLOCKS,
	"the_absence": Style.BLOCKS, "ice_dragon": Style.BLOCKS,
	"snake": Style.SLITHER, "viper": Style.SLITHER,
	"spider": Style.WEB,
	"elemental": Style.SHOCKWAVE, "rust_elemental": Style.SHOCKWAVE, "clockwork_sentinel": Style.SHOCKWAVE, "firewall_sentinel": Style.SHOCKWAVE,
	"ember_warden": Style.SHOCKWAVE, "lightning_dragon": Style.SHOCKWAVE,
	"skeleton": Style.SHATTER, "skeleton_soldier": Style.SHATTER, "bone_warden": Style.SHATTER, "fire_dragon": Style.SHATTER,
}

const CELLS_SHADER := preload("res://src/shaders/transition_cells.gdshader")
const IRIS_SHADER := preload("res://src/shaders/transition_iris.gdshader")
const BLOCKS_SHADER := preload("res://src/shaders/transition_blocks.gdshader")

const INK := Color(0.03, 0.02, 0.06)
## What each family's cut, eyes and cracks are lit with. Anything not named is lit like a blade.
const FOE_LIGHT: Dictionary = {
	"slime": Color(0.45, 0.95, 0.55), "adaptive_slime": Color(0.45, 0.95, 0.55), "toxic_sludge": Color(0.7, 0.95, 0.3), "fungoid": Color(0.75, 0.9, 0.4), "mushroom": Color(0.75, 0.9, 0.4),
	"bat": Color(0.8, 0.55, 1.0), "imp": Color(1.0, 0.5, 0.3), "witch": Color(0.85, 0.45, 0.95),
	"ghost": Color(0.6, 0.85, 1.0), "specter": Color(0.6, 0.85, 1.0), "elemental": Color(0.75, 0.6, 1.0), "giant_bat": Color(0.8, 0.55, 1.0), "skeleton": Color(0.95, 0.92, 0.75),
	"spider": Color(1.0, 0.35, 0.4), "snake": Color(0.7, 0.95, 0.35), "viper": Color(0.7, 0.95, 0.35),
	"wolf": Color(1.0, 0.8, 0.35), "dire_wolf": Color(1.0, 0.8, 0.35), "ice_wolf": Color(0.6, 0.9, 1.0), "goblin": Color(0.95, 0.85, 0.3),
	"fire_dragon": Color(1.0, 0.45, 0.2), "ice_dragon": Color(0.55, 0.9, 1.0),
	"lightning_dragon": Color(1.0, 0.95, 0.4), "shadow_dragon": Color(0.7, 0.4, 1.0),
}
const BLADE_LIGHT := Color(1.0, 0.97, 0.88)
## A wide fight still reads at a glance: never more cuts or pairs of eyes than this.
const MAX_MARKS := 4

var _overlay: ColorRect
var _ink: ColorRect
var _cells: TextureRect
var _effect_container: Control
var _fragments: Array[CanvasItem] = []
var _is_transitioning: bool = false
var _style: Style = Style.IRIS
var _light: Color = BLADE_LIGHT
## The angle of the last cut, so the battle opens along the line the field closed on.
var _cut_angle: float = 0.0
var _viewport_size: Vector2
var _iris: ShaderMaterial
var _cells_material: ShaderMaterial
var _blocks_material: ShaderMaterial
var _eye_tweens: Array[Tween] = []

## The frozen field: a viewport that copies the screen once, GPU to GPU. Reading it back to the CPU stalled the TV.
var _freezer: SubViewport
var _freezer_rect: TextureRect


func _ready() -> void:
	layer = 100  # Above everything
	_setup_overlay()
	_setup_freezer()
	_warm_shaders()


func _setup_overlay() -> void:
	_ink = _full_rect(ColorRect.new(), "Ink")
	_ink.color = INK
	_ink.visible = false
	_effect_container = _full_rect(Control.new(), "EffectContainer")
	_cells_material = ShaderMaterial.new()
	_cells_material.shader = CELLS_SHADER
	_cells = _full_rect(TextureRect.new(), "Cells")
	_cells.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_cells.stretch_mode = TextureRect.STRETCH_SCALE
	_cells.material = _cells_material
	_cells.visible = false
	move_child(_cells, _effect_container.get_index())  # the eyes are drawn over the dark
	_blocks_material = ShaderMaterial.new()
	_blocks_material.shader = BLOCKS_SHADER
	_iris = ShaderMaterial.new()
	_iris.shader = IRIS_SHADER
	_overlay = _full_rect(ColorRect.new(), "Overlay")
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 0.0


func _full_rect(node: Control, node_name: String) -> Control:
	node.name = node_name
	node.set_anchors_preset(Control.PRESET_FULL_RECT)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(node)
	return node


func _setup_freezer() -> void:
	_freezer = SubViewport.new()
	_freezer.name = "Freezer"
	_freezer.disable_3d = true
	_freezer.gui_disable_input = true
	_freezer.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_freezer_rect = TextureRect.new()
	_freezer_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_freezer_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_freezer.add_child(_freezer_rect)
	add_child(_freezer)


## Draws each shader once, a pixel wide, behind the boot screen: a TV compiles them there and not in the first fight.
func _warm_shaders() -> void:
	var flash := ShaderMaterial.new()
	flash.shader = load("res://src/shaders/battle_sprite_flash.gdshader")
	var dots: Array[ColorRect] = []
	for mat in [_cells_material, _blocks_material, _iris, flash]:
		var dot := ColorRect.new()
		dot.size = Vector2.ONE
		dot.material = mat
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dot)
		dots.append(dot)
	for _frame in 3:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	for dot in dots:
		if is_instance_valid(dot):
			dot.queue_free()


## Freezes what the screen shows into the freezer's texture. The virtual pad's bars are left out, as they are not the field.
func _capture_screen() -> void:
	var uv: Vector4 = VirtualGamepadClass.picture_uv
	var screen := get_viewport().get_texture()
	var full := Vector2(screen.get_size())
	_freezer.size = Vector2i((full * Vector2(uv.z, uv.w)).round()).max(Vector2i(2, 2))
	_freezer_rect.texture = screen
	_freezer_rect.size = full
	_freezer_rect.position = -full * Vector2(uv.x, uv.y)
	_freezer.render_target_update_mode = SubViewport.UPDATE_ONCE
	# Two frame starts always have a draw between them; frame_post_draw never comes from a window that is not drawing, and would hang here.
	await get_tree().process_frame
	await get_tree().process_frame
	_freezer_rect.texture = null


## Quick flash to sell the "encounter!" moment, like classic FF games. One flash only: the old strobe did five in half a second.
func _play_encounter_flash() -> void:
	_overlay.color = Color.WHITE
	_overlay.modulate.a = 0.7
	var tween := _wall_tween()
	tween.tween_property(_overlay, "modulate:a", 0.0, 0.09)
	await _await_tween_safe(tween)
	_overlay.color = Color.BLACK


## 2026-09-06 spider wedge: a tween whose targets get freed mid-flight (a concurrent
## _cleanup_effects from a second transition / fade_out) NEVER emits finished — the awaiting
## coroutine hung forever and leaked GameLoop._battle_transition_starting, so every later
## encounter printed BLOCKED while the touched monster still faded (19 blocks in the live log).
## Await liveness with a wall-clock ceiling instead — no state can strand this layer.
##
## ⛔ `is_running()` IS BLIND TO THE VERY DEATH THIS HELPER EXISTS FOR. Measured 2026-09-18 on a
## real engine (cowir-music found it; probe re-run independently here):
##
##     bound node FREED mid-flight   is_instance_valid TRUE · is_running TRUE  · is_valid FALSE
##     tween KILLED                  is_instance_valid TRUE · is_running FALSE · is_valid FALSE
##     live, mid-tween               is_instance_valid TRUE · is_running TRUE  · is_valid TRUE
##     finished naturally            is_instance_valid TRUE · is_running FALSE · is_valid TRUE
##
## So a freed-target tween — the 2026-09-06 spider wedge described above — keeps reporting
## `is_running() == true` forever, and the loop exited only on the 6 s deadline. The ceiling meant
## it always terminated, so this was never a wedge; it was SIX SECONDS OF FROZEN TRANSITION on
## exactly the path the comment was written for. `is_valid()` is the only tell, and the last two
## rows are the control: adding it cannot shorten a healthy wait.
func _await_tween_safe(tween: Tween, max_wall_ms: int = 6000) -> void:
	var deadline := Time.get_ticks_msec() + max_wall_ms
	while is_instance_valid(tween) and tween.is_valid() and tween.is_running() \
			and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame


## A transition is presentation on the WALL clock: battle speed and hitlag scale Engine.time_scale, which slowed a chained reveal to seconds.
func _wall_tween() -> Tween:
	return create_tween().set_ignore_time_scale(true)


## `place` is "dungeon" or "field". The lead foe's own look outranks `is_boss`, and that outranks the place.
func play_battle_transition(enemy_types: Array, place: String = "field", is_boss: bool = false) -> void:
	if _is_transitioning:
		push_warning("[TRANSITION] Previous transition still active — force-resetting")
		_cleanup_effects()

	_is_transitioning = true
	_viewport_size = get_viewport().get_visible_rect().size
	_style = style_for(enemy_types, place, is_boss)
	_light = light_for(enemy_types)
	var style_name: String = Style.keys()[_style]

	# Fire encounter sound before screen capture so audio lands at the flash, not after.
	_play_encounter_sound(enemy_types)
	await _capture_screen()
	if not is_instance_valid(self):
		return

	# From here the frozen picture is the field, so the real one can stop drawing: on a TV that is most of a frame.
	_ink.visible = true
	_build_picture(enemy_types.size())
	field_covered.emit()
	await _play_encounter_flash()
	if not is_instance_valid(self):
		return

	print("[TRANSITION] Playing %s transition for enemies: %s" % [style_name, enemy_types])
	transition_started.emit(style_name)
	match _style:
		Style.CUT:
			await _play_cut()
		Style.LIGHTS_OUT:
			await _play_lights_out(enemy_types.size())
		Style.SHATTER:
			await _play_shatter(is_boss)
		Style.DRIP:
			await _play_drip()
		Style.SPIRAL:
			await _play_spiral()
		Style.POUNCE:
			await _play_pounce()
		Style.SLAM:
			await _play_slam()
		Style.CURTAIN:
			await _play_curtain()
		Style.BLOCKS:
			await _play_blocks()
		Style.SLITHER:
			await _play_slither()
		Style.WEB:
			await _play_web()
		Style.SHOCKWAVE:
			await _play_shockwave()

	if not is_instance_valid(self):
		return
	transition_midpoint.emit()


static func style_for(enemy_types: Array, place: String, is_boss: bool) -> Style:
	var lead := family_of(str(enemy_types[0])) if not enemy_types.is_empty() else ""
	if FOE_LOOK.has(lead):
		return FOE_LOOK[lead]
	if is_boss:
		return Style.SHATTER
	return Style.LIGHTS_OUT if place == "dungeon" else Style.CUT


## The colour the lead foe lights the transition with.
static func light_for(enemy_types: Array) -> Color:
	return FOE_LIGHT.get(family_of(str(enemy_types[0])) if not enemy_types.is_empty() else "", BLADE_LIGHT)


## The family key of an enemy id or name: "Goblin B" -> goblin, "cave_rat_2" -> cave_rat. An rstrip of letters here once ate the ends of slime, snake and wolf.
static func family_of(enemy_type: String) -> String:
	var id := enemy_type.to_lower().strip_edges().replace(" ", "_")
	var at := id.rfind("_")
	if at > 0 and (id.length() - at == 2 or id.substr(at + 1).is_valid_int()):
		id = id.substr(0, at)
	return id


## Uncovers the battle, in the way the field was covered.
func fade_out() -> void:
	print("[TRANSITION] fade_out() called - style: %s, overlay alpha: %s" % [Style.keys()[_style], _overlay.modulate.a])
	await _first_frames_are_drawn()
	if not is_instance_valid(self):
		return
	match _style:
		Style.CUT:
			await _open_halves(_cut_angle, 0.28)
		Style.LIGHTS_OUT:
			await _lights_on()
		Style.SHATTER:
			await _open_halves(0.0, 0.42)
		Style.POUNCE:
			await _open_halves(CLAW_ANGLE, 0.28)
		Style.DRIP:
			await _open_drip()
		Style.SLAM:
			await _open_slam()
		Style.CURTAIN:
			await _open_curtain()
		Style.BLOCKS:
			await _lights_on()
		Style.SLITHER:
			await _open_slither()
		Style.WEB:
			await _open_web()
		Style.SPIRAL, Style.SHOCKWAVE:
			await _open_iris()
		_:
			if _overlay.modulate.a > 0.05:
				await _open_iris()

	if not is_instance_valid(self):
		return
	_cleanup_effects()
	print("[TRANSITION] fade_out() finished - overlay alpha: %s" % _overlay.modulate.a)
	transition_finished.emit()


## A battle's first frame is its slowest, and a wall-clock tween started before it is over by the time it is drawn. Wait it out covered.
func _first_frames_are_drawn() -> void:
	for _frame in 4:
		var from := Time.get_ticks_msec()
		await get_tree().process_frame
		if not is_inside_tree() or (_frame > 0 and Time.get_ticks_msec() - from < 60):
			return


func _open_iris() -> void:
	_clear_fragments()
	_ink.visible = false
	_iris.set_shader_parameter("center", Vector2(0.5, 0.5))
	_iris.set_shader_parameter("radius", 0.0)
	_overlay.material = _iris
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 1.0
	var tween := _wall_tween()
	tween.tween_property(_iris, "shader_parameter/radius", 1.2, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	await _await_tween_safe(tween)


func play_exit_transition(victory: bool = true) -> void:
	"""Play transition when leaving battle — iris-close for victory, fade for defeat"""
	if _is_transitioning:
		_cleanup_effects()
	_is_transitioning = true
	_viewport_size = get_viewport().get_visible_rect().size

	if victory:
		await _play_victory_exit()
	else:
		await _play_defeat_exit()

	if not is_instance_valid(self):
		return
	_is_transitioning = false


func _play_victory_exit() -> void:
	"""Iris-close centered on party side of screen, with gold flash"""
	# Brief gold flash for victory feel
	_overlay.color = Color(1.0, 0.9, 0.3, 0.0)
	_overlay.modulate.a = 1.0
	var flash_tween = _wall_tween()
	flash_tween.tween_property(_overlay, "color:a", 0.4, 0.1)
	flash_tween.tween_property(_overlay, "color:a", 0.0, 0.2)
	await _await_tween_safe(flash_tween)

	if not is_instance_valid(self):
		return

	# Iris-close: black circle shrinks from full to zero, centred on the party's side
	_iris.set_shader_parameter("center", Vector2(0.65, 0.5))
	_iris.set_shader_parameter("radius", 1.3)
	_overlay.material = _iris
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 1.0
	var tween = _wall_tween()
	tween.tween_property(_iris, "shader_parameter/radius", 0.0, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	await _await_tween_safe(tween)

	if not is_instance_valid(self):
		return

	# Screen is now fully black — hold briefly
	_overlay.material = null
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 1.0
	await get_tree().create_timer(0.2, true, false, true).timeout


func _play_defeat_exit() -> void:
	"""Simple fade to black for defeat"""
	_overlay.color = Color(0.0, 0.0, 0.0, 0.0)
	_overlay.modulate.a = 1.0
	var tween = _wall_tween()
	tween.tween_property(_overlay, "color:a", 1.0, 0.5)
	await _await_tween_safe(tween)

	if not is_instance_valid(self):
		return
	await get_tree().create_timer(0.3, true, false, true).timeout


func reveal_exploration() -> void:
	"""Fade from black to reveal the exploration scene after battle exit"""
	if not _overlay:
		return
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 1.0
	var tween = _wall_tween()
	tween.tween_property(_overlay, "modulate:a", 0.0, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await _await_tween_safe(tween)
	if is_instance_valid(self):
		_cleanup_effects()


## Monster-specific sound profiles
const MONSTER_SOUNDS: Dictionary = {
	"slime": {"base_freq": 200, "mod": "gloop", "pitch": 0.8},
	"bat": {"base_freq": 1200, "mod": "screech", "pitch": 1.2},
	"goblin": {"base_freq": 400, "mod": "growl", "pitch": 1.0},
	"skeleton": {"base_freq": 800, "mod": "rattle", "pitch": 1.1},
	"ghost": {"base_freq": 600, "mod": "wail", "pitch": 0.9},
	"specter": {"base_freq": 500, "mod": "wail", "pitch": 0.85},
	"spider": {"base_freq": 900, "mod": "skitter", "pitch": 1.3},
	"wolf": {"base_freq": 300, "mod": "howl", "pitch": 0.7},
	"dire_wolf": {"base_freq": 250, "mod": "howl", "pitch": 0.6},
	"snake": {"base_freq": 1000, "mod": "hiss", "pitch": 1.4},
	"viper": {"base_freq": 1100, "mod": "hiss", "pitch": 1.5},
	"troll": {"base_freq": 150, "mod": "roar", "pitch": 0.5},
	"cave_troll": {"base_freq": 120, "mod": "roar", "pitch": 0.45},
	"fungoid": {"base_freq": 350, "mod": "squelch", "pitch": 0.9},
	"imp": {"base_freq": 700, "mod": "cackle", "pitch": 1.3},
	"witch": {"base_freq": 550, "mod": "cackle", "pitch": 1.1},
	"elemental": {"base_freq": 400, "mod": "rumble", "pitch": 0.8},
	"boss": {"base_freq": 100, "mod": "doom", "pitch": 0.4},
	"miniboss": {"base_freq": 180, "mod": "doom", "pitch": 0.55},
	"fire_dragon": {"base_freq": 80, "mod": "doom", "pitch": 0.35},
	"ice_dragon": {"base_freq": 90, "mod": "doom", "pitch": 0.3},
	"lightning_dragon": {"base_freq": 120, "mod": "doom", "pitch": 0.5},
	"shadow_dragon": {"base_freq": 60, "mod": "doom", "pitch": 0.25},
}

## Sound cache - avoid regenerating identical synth sounds
static var _sound_cache: Dictionary = {}

func _play_encounter_sound(enemy_types: Array) -> void:
	# Generate monster-specific encounter sound
	var sound_profile = _get_sound_profile_for_enemies(enemy_types)
	var sound = _generate_monster_sound(sound_profile)
	if sound:
		var player = AudioStreamPlayer.new()
		player.stream = sound
		# SFX bus, or the volume slider cannot reach this — it played at a hardcoded level
		# even with SFX set to 0 (cowir-sfx, 2026-07-28).
		player.bus = "SFX" if AudioServer.get_bus_index("SFX") != -1 else "Master"
		player.volume_db = -15.0  # Reduced from -6.0 to be less jarring
		add_child(player)
		player.play()
		# Check validity before freeing to prevent crash if parent was freed
		player.finished.connect(func():
			if is_instance_valid(player):
				player.queue_free()
		)


func _get_sound_profile_for_enemies(enemy_types: Array) -> Dictionary:
	if enemy_types.is_empty():
		return {"base_freq": 400, "mod": "growl", "pitch": 1.0}

	var first_type := family_of(str(enemy_types[0]))

	# Check for boss
	for enemy_type in enemy_types:
		var type_lower = str(enemy_type).to_lower()
		if "boss" in type_lower:
			return MONSTER_SOUNDS.get("boss", MONSTER_SOUNDS["boss"])

	return MONSTER_SOUNDS.get(first_type, {"base_freq": 400, "mod": "growl", "pitch": 1.0})


func _generate_monster_sound(profile: Dictionary) -> AudioStream:
	# Check sound cache first
	var cache_key = profile.get("mod", "growl") + "_" + str(profile.get("base_freq", 400))
	if _sound_cache.has(cache_key):
		return _sound_cache[cache_key]

	var sample_rate = 11025  # Halved for speed (was 22050)
	var duration = 0.15  # Halved for speed (was 0.3)
	var samples = int(sample_rate * duration)

	var audio = AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_8_BITS
	audio.mix_rate = sample_rate
	audio.stereo = false

	var data = PackedByteArray()
	data.resize(samples)

	var base_freq = profile.get("base_freq", 400)
	var mod_type = profile.get("mod", "growl")
	var pitch = profile.get("pitch", 1.0)

	# Tick 305: validate mod_type ONCE before the sample loop. The
	# match below has 11 arms but no `_:` default — an unknown
	# mod_type left `sample = 0.0` for every iteration, producing
	# silent audio that played back inaudibly. Symptom looked like
	# the SFX channel was muted. Now: warn + fall back to "growl"
	# (the same default the .get() above uses).
	const _KNOWN_MOD_TYPES := ["gloop", "screech", "growl", "rattle",
		"wail", "skitter", "howl", "hiss", "roar", "squelch",
		"cackle", "rumble", "doom"]
	if not (mod_type in _KNOWN_MOD_TYPES):
		push_warning("[BattleTransition] _generate_monster_sound: unknown mod_type '%s' — falling back to 'growl' (typo? new mod_type added to monster profile without match arm?)" % mod_type)
		mod_type = "growl"

	for i in range(samples):
		var t = float(i) / sample_rate
		var env = 1.0 - t / duration  # Basic envelope
		var sample = 0.0

		match mod_type:
			"gloop":
				# Bubbly, gloopy slime sound
				var freq = base_freq * (1.0 + sin(t * 15) * 0.3)
				sample = sin(t * freq * TAU * pitch) * env
				sample += sin(t * freq * 0.5 * TAU * pitch) * 0.3 * env
				sample *= sin(t * 8) * 0.5 + 0.5  # Bubbling

			"screech":
				# High-pitched bat screech
				var freq = base_freq * (1.0 + t * 2)
				sample = sin(t * freq * TAU * pitch) * env
				sample += sin(t * freq * 1.5 * TAU * pitch) * 0.4 * env
				if fmod(t * 40, 1.0) < 0.3:
					sample *= 1.5

			"growl":
				# Low rumbling growl
				var freq = base_freq * (1.0 - t * 0.3)
				sample = sin(t * freq * TAU * pitch) * env
				sample += randf_range(-0.2, 0.2) * env  # Noise
				sample += sin(t * freq * 2 * TAU * pitch) * 0.2 * env

			"rattle":
				# Bone rattling sound
				var freq = base_freq
				sample = sin(t * freq * TAU * pitch) * env
				if fmod(t * 30, 1.0) < 0.2:
					sample += randf_range(-0.6, 0.6)
				sample *= 0.5 + sin(t * 25) * 0.5

			"wail":
				# Ghostly wail with vibrato
				var freq = base_freq * (1.0 + sin(t * 6) * 0.15)
				sample = sin(t * freq * TAU * pitch) * env
				sample += sin(t * freq * 1.5 * TAU * pitch) * 0.3 * env
				sample *= 0.7 + sin(t * 3) * 0.3  # Tremolo

			"skitter":
				# Rapid clicking/skittering
				var freq = base_freq
				sample = sin(t * freq * TAU * pitch) * env * 0.5
				if fmod(t * 50, 1.0) < 0.15:
					sample += randf_range(-0.8, 0.8)

			"howl":
				# Wolf howl - rising then falling
				var howl_env = sin(t / duration * PI)
				var freq = base_freq * (1.0 + howl_env * 0.5)
				sample = sin(t * freq * TAU * pitch) * howl_env
				sample += sin(t * freq * 1.5 * TAU * pitch) * 0.2 * howl_env

			"hiss":
				# Snake hissing
				var freq = base_freq
				sample = sin(t * freq * TAU * pitch) * env * 0.3
				sample += randf_range(-0.5, 0.5) * env  # White noise hiss
				sample *= 0.6 + sin(t * 20) * 0.4

			"roar":
				# Deep troll roar
				var freq = base_freq * (1.0 + sin(t * 4) * 0.1)
				sample = sin(t * freq * TAU * pitch) * env
				sample += sin(t * freq * 2 * TAU * pitch) * 0.5 * env
				sample += sin(t * freq * 0.5 * TAU * pitch) * 0.7 * env
				sample += randf_range(-0.15, 0.15) * env

			"squelch":
				# Fungoid squelching
				var freq = base_freq * (1.0 - sin(t * 12) * 0.2)
				sample = sin(t * freq * TAU * pitch) * env
				sample *= sin(t * 10) * 0.5 + 0.5
				sample += sin(t * freq * 0.3 * TAU) * 0.3 * env

			"cackle":
				# Imp/witch cackling
				var freq = base_freq * (1.0 + fmod(t * 8, 0.125) * 4)
				sample = sin(t * freq * TAU * pitch) * env
				if fmod(t * 12, 1.0) < 0.3:
					sample *= 1.5
					freq *= 1.2

			"rumble":
				# Elemental deep rumble
				var freq = base_freq
				sample = sin(t * freq * TAU * pitch) * env
				sample += sin(t * freq * 0.5 * TAU * pitch) * 0.8 * env
				sample += sin(t * freq * 0.25 * TAU * pitch) * 0.5 * env
				sample += randf_range(-0.1, 0.1) * env

			"doom":
				# Boss doom sound - ominous
				var freq = base_freq * (1.0 + t * 0.5)
				sample = sin(t * freq * TAU * pitch) * env
				sample += sin(t * freq * 2 * TAU * pitch) * 0.4 * env
				sample += sin(t * freq * 0.5 * TAU * pitch) * 0.6 * env
				sample += sin(t * freq * 4 * TAU * pitch) * 0.2 * env
				# Add sub-bass
				sample += sin(t * base_freq * 0.25 * TAU) * 0.5 * env

		# Convert to 8-bit unsigned
		data[i] = int(clamp((sample * 0.4 + 0.5) * 255, 0, 255))

	# set_data takes the driver mutex. A wedged mix never returns it (issue #224).
	if SoundManager != null:
		if not SoundManager._commit_wav_pcm(audio, data):
			return null
	else:
		audio.data = data
	if _sound_cache.size() >= 50:
		_sound_cache.clear()
	_sound_cache[cache_key] = audio
	return audio


## The frozen field as convex pieces that together look exactly like it: split by the cuts, by the cracks, or left whole.
func _build_picture(foes: int) -> void:
	_clear_fragments()
	match _style:
		Style.CUT:
			_build_cut(clampi(foes, 1, MAX_MARKS))
		Style.SHATTER:
			_build_shards()
		Style.DRIP:
			_build_strips(DRIP_COLUMNS, true)
		Style.SLITHER:
			_build_strips(SLITHER_BANDS, false)
		Style.POUNCE:
			_build_torn()
		Style.SPIRAL, Style.SLAM, Style.CURTAIN, Style.WEB, Style.SHOCKWAVE:
			_add_piece(_screen_quad())
		Style.BLOCKS:
			_cells.texture = _freezer.get_texture()
			_cells.material = _blocks_material
			_blocks_material.set_shader_parameter("tint", _light)
			_blocks_material.set_shader_parameter("gone", 0.0)
			_cells.visible = true
		_:
			_cells.texture = _freezer.get_texture()
			_cells_material.set_shader_parameter("rim", _light)
			_cells_material.set_shader_parameter("keep_picture", 1.0)
			_cells_material.set_shader_parameter("dark", 0.0)
			_cells.visible = true


func _screen_quad() -> PackedVector2Array:
	var s := _viewport_size
	return PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)])


## A piece of the frozen picture. Its polygon is drawn around its own centre, so it can turn and grow in place.
func _add_piece(points: PackedVector2Array) -> Polygon2D:
	var centre := Vector2.ZERO
	for p in points:
		centre += p
	centre /= float(points.size())
	var piece := Polygon2D.new()
	var local := PackedVector2Array()
	var uv := PackedVector2Array()
	var texel := Vector2(_freezer.size) / _viewport_size
	for p in points:
		local.append(p - centre)
		uv.append(p * texel)
	piece.polygon = local
	piece.uv = uv
	piece.texture = _freezer.get_texture()
	piece.position = centre
	_effect_container.add_child(piece)
	_fragments.append(piece)
	return piece


## The half of a convex polygon on the side of the line that `normal` points to.
static func half_of(points: PackedVector2Array, on_line: Vector2, normal: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var da := (a - on_line).dot(normal)
		var db := (b - on_line).dot(normal)
		if da >= 0.0:
			out.append(a)
		if (da > 0.0 and db < 0.0) or (da < 0.0 and db > 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out


## A bright sliver along a line, thickest in the middle, lying ready to sweep across.
func _add_streak(on_line: Vector2, angle: float, length: float, width: float) -> Polygon2D:
	var streak := Polygon2D.new()
	streak.polygon = PackedVector2Array([Vector2(-length, 0), Vector2(0, -width), Vector2(length, 0), Vector2(0, width)])
	streak.color = _light
	streak.position = on_line
	streak.rotation = angle
	streak.scale = Vector2(0.0, 1.0)
	_effect_container.add_child(streak)
	_fragments.append(streak)
	return streak


## CUT - one cut per foe. Every cut is parallel, so the pieces are bands and slide off along the blade.
func _build_cut(cuts: int) -> void:
	_cut_angle = deg_to_rad(randf_range(18.0, 34.0)) * (1.0 if randf() < 0.5 else -1.0)
	var normal := Vector2.from_angle(_cut_angle).orthogonal()
	var gap := _viewport_size.y / float(cuts + 1)
	var rest := _screen_quad()
	for i in cuts:
		var on_line := _viewport_size * 0.5 + normal * gap * (float(i) - float(cuts - 1) * 0.5)
		var band := half_of(rest, on_line, -normal)
		rest = half_of(rest, on_line, normal)
		if band.size() >= 3:
			_add_piece(band)
	if rest.size() >= 3:
		_add_piece(rest)


func _play_cut() -> void:
	var bands: Array[CanvasItem] = _fragments.duplicate()
	var along := Vector2.from_angle(_cut_angle)
	var normal := along.orthogonal()
	var reach := _viewport_size.length()
	var cuts := bands.size() - 1
	var gap := _viewport_size.y / float(cuts + 1)
	var tween := _wall_tween()
	tween.set_parallel(true)
	for i in cuts:
		var on_line := _viewport_size * 0.5 + normal * gap * (float(i) - float(cuts - 1) * 0.5)
		var streak := _add_streak(on_line, _cut_angle, reach, 7.0)
		var at := float(i) * 0.05
		tween.tween_property(streak, "scale:x", 1.0, 0.09).set_delay(at).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(streak, "scale:y", 0.0, 0.12).set_delay(at + 0.09)
	var slide_at := float(cuts - 1) * 0.05 + 0.14
	for i in bands.size():
		var way := 1.0 if i % 2 == 0 else -1.0
		var spread := (float(i) - float(bands.size() - 1) * 0.5) * 60.0
		var to: Vector2 = bands[i].position + along * way * reach * 1.15 + normal * spread
		tween.tween_property(bands[i], "position", to, 0.34).set_delay(slide_at).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	await _await_tween_safe(tween)
	_clear_fragments()


## Two halves of ink part along a line of light, and the battle is between them.
func _open_halves(angle: float, seconds: float) -> void:
	_clear_fragments()
	_overlay.modulate.a = 0.0
	var normal := Vector2.from_angle(angle + PI * 0.5)  # the way each half lies from the line, down for side +1
	var centre := _viewport_size * 0.5
	var reach := _viewport_size.length()
	var tween := _wall_tween()
	tween.set_parallel(true)
	for side in [-1.0, 1.0]:
		var half := Polygon2D.new()
		var far: Vector2 = Vector2(0, side * reach)
		half.polygon = PackedVector2Array([Vector2(-reach, 0), Vector2(reach, 0), Vector2(reach, 0) + far, Vector2(-reach, 0) + far])
		half.color = INK
		var edge := Polygon2D.new()
		edge.polygon = PackedVector2Array([Vector2(-reach, -side), Vector2(reach, -side), Vector2(reach, side * 5.0), Vector2(-reach, side * 5.0)])
		edge.color = _light
		half.add_child(edge)
		half.position = centre
		half.rotation = angle
		_effect_container.add_child(half)
		_fragments.append(half)
		tween.tween_property(half, "position", centre + normal * side * reach * 0.62, seconds).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	_ink.visible = false
	await _await_tween_safe(tween)


## LIGHTS_OUT - the dark closes in from the walls in square cells, then the foes open their eyes in it.
func _play_lights_out(foes: int) -> void:
	var tween := _wall_tween()
	tween.tween_property(_cells_material, "shader_parameter/dark", 1.0, 0.42).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	await _await_tween_safe(tween)
	if not is_instance_valid(self):
		return
	_ink.visible = false
	_cells_material.set_shader_parameter("dark", 1.0)
	_open_eyes(clampi(foes, 1, MAX_MARKS))


## Eyes stay open for as long as the battle takes to load, and blink, so a slow machine shows something alive.
func _open_eyes(pairs: int) -> void:
	for i in pairs:
		var side := float(i) - float(pairs - 1) * 0.5
		var pair := Node2D.new()
		pair.position = (_viewport_size * Vector2(0.5, 0.46) + Vector2(side * 230.0, absf(side) * -46.0 + float(i % 2) * 64.0)).round()
		pair.scale = Vector2(1.0, 0.0)
		for x in [-50.0, 20.0]:
			var eye := Polygon2D.new()
			var lean := 7.0 if x < 0.0 else -7.0
			eye.polygon = PackedVector2Array([Vector2(x, -12 - lean), Vector2(x + 30, -12 + lean), Vector2(x + 30, 12), Vector2(x, 12)])
			eye.color = _light
			pair.add_child(eye)
		_effect_container.add_child(pair)
		_fragments.append(pair)
		var open := pair.create_tween().set_ignore_time_scale(true)
		open.tween_interval(float(i) * 0.03)
		open.tween_property(pair, "scale:y", 1.0, 0.08)
		var blink := pair.create_tween().set_ignore_time_scale(true).set_loops()
		blink.tween_interval(0.6 + float(i) * 0.17)
		blink.tween_property(pair, "scale:y", 0.0, 0.05)
		blink.tween_property(pair, "scale:y", 1.0, 0.07)
		_eye_tweens.append_array([open, blink])


## The eyes rush forward and shut, and the cells open from the middle on the battle.
func _lights_on() -> void:
	_ink.visible = false
	_overlay.modulate.a = 0.0
	for blinking in _eye_tweens:
		blinking.kill()  # a blink still running would open an eye again over the battle
	_eye_tweens.clear()
	_cells.material = _cells_material  # the ghosts' look comes here from its own shader
	_cells_material.set_shader_parameter("rim", _light)
	_cells_material.set_shader_parameter("dark", 1.0)
	_cells_material.set_shader_parameter("keep_picture", 0.0)  # the texture stays set: a TextureRect without one draws nothing at all
	var tween := _wall_tween()
	tween.set_parallel(true)
	for eyes in _fragments:
		eyes.scale = Vector2.ONE  # a quick load can beat the last pair: every foe is seen before it rushes
		tween.tween_property(eyes, "scale", Vector2(2.6, 0.0), 0.14).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(_cells_material, "shader_parameter/dark", 0.0, 0.34).set_delay(0.06)
	await _await_tween_safe(tween)


## SHATTER - rays from one point cross a ring, so the shards are small at the blow and large at the edges.
const SHARD_RAYS := 9
var _shard_angles: Array[float] = []


func _build_shards() -> void:
	var blow := _viewport_size * Vector2(randf_range(0.36, 0.5), randf_range(0.4, 0.58))
	_effect_container.pivot_offset = blow
	var turn := randf() * TAU
	for i in SHARD_RAYS:
		var from := turn + TAU * (float(i) + randf_range(-0.22, 0.22)) / float(SHARD_RAYS)
		_shard_angles.append(from)
	for i in SHARD_RAYS:
		var a := _shard_angles[i]
		var b := _shard_angles[(i + 1) % SHARD_RAYS]
		var wedge := half_of(half_of(_screen_quad(), blow, Vector2.from_angle(a).orthogonal() * -1.0), blow, Vector2.from_angle(b).orthogonal())
		var middle := Vector2.from_angle(a + wrapf(b - a, 0.0, TAU) * 0.5)
		var ring := blow + middle * randf_range(0.2, 0.3) * _viewport_size.x
		for part in [half_of(wedge, ring, -middle), half_of(wedge, ring, middle)]:
			if part.size() >= 3:
				_add_piece(part)


func _play_shatter(is_boss: bool = true) -> void:
	var shards: Array[CanvasItem] = _fragments.duplicate()
	var blow := _effect_container.pivot_offset
	var tween := _wall_tween()
	tween.set_parallel(true)
	# The blow: cracks run out of it and the picture jumps towards you.
	for angle in _shard_angles:
		var crack := _add_streak(blow, angle, _viewport_size.length(), 3.0)
		crack.polygon = PackedVector2Array([Vector2.ZERO, Vector2(_viewport_size.length(), -2.0), Vector2(_viewport_size.length(), 2.0)])
		tween.tween_property(crack, "scale:x", 1.0, 0.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(_effect_container, "scale", Vector2(1.05, 1.05), 0.1).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	await _await_tween_safe(tween)
	if not is_instance_valid(self):
		return
	# The held breath a boss gets and nothing else does.
	if is_boss:
		await get_tree().create_timer(0.16, true, false, true).timeout
		if not is_instance_valid(self):
			return
	for i in range(shards.size(), _fragments.size()):
		_fragments[i].visible = false
	tween = _wall_tween()
	tween.set_parallel(true)
	for shard in shards:
		if not is_instance_valid(shard):
			continue
		var out: Vector2 = (shard.position - blow) * 0.55
		var fall: Vector2 = shard.position + out + Vector2(0.0, _viewport_size.y * randf_range(1.2, 1.6))
		var wait := clampf(1.0 - shard.position.distance_to(blow) / _viewport_size.x, 0.0, 1.0) * -0.08 + 0.08
		tween.tween_property(shard, "position:x", fall.x, 0.5).set_delay(wait)
		tween.tween_property(shard, "position:y", fall.y, 0.5).set_delay(wait).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
		tween.tween_property(shard, "rotation", randf_range(-1.1, 1.1), 0.5).set_delay(wait).set_ease(Tween.EASE_IN)
	await _await_tween_safe(tween)
	_clear_fragments()


## DRIP - the picture runs down in columns, the middle ones last, and the ink over the battle runs down after it.
const DRIP_COLUMNS := 20


## The picture in equal strips, side by side or one above the other.
func _build_strips(count: int, upright: bool) -> void:
	for i in count:
		var strip := _strip(i, count, upright)
		_add_piece(PackedVector2Array([strip.position, Vector2(strip.end.x, strip.position.y), strip.end, Vector2(strip.position.x, strip.end.y)]))


func _strip(i: int, count: int, upright: bool) -> Rect2:
	var across := _viewport_size.x if upright else _viewport_size.y
	var from := roundf(across * float(i) / float(count))
	var to := roundf(across * float(i + 1) / float(count))
	return Rect2(from, 0.0, to - from, _viewport_size.y) if upright else Rect2(0.0, from, _viewport_size.x, to - from)


func _play_drip() -> void:
	await _run_down(_fragments.duplicate(), 0.36)
	_clear_fragments()


func _open_drip() -> void:
	_clear_fragments()
	var columns: Array[CanvasItem] = []
	for i in DRIP_COLUMNS:
		var strip := _strip(i, DRIP_COLUMNS, true)
		var column := _add_flat(PackedVector2Array([strip.position, Vector2(strip.end.x, 0.0), strip.end, Vector2(strip.position.x, strip.end.y)]), INK)
		# A wet top edge in the foe's colour: this is what is seen running down the battle.
		column.add_child(_flat(PackedVector2Array([strip.position, Vector2(strip.end.x, 0.0), Vector2(strip.end.x, 12.0), Vector2(strip.position.x, 12.0)]), _light))
		columns.append(column)
	_ink.visible = false
	await _run_down(columns, 0.26)


func _run_down(columns: Array[CanvasItem], seconds: float) -> void:
	var tween := _wall_tween()
	tween.set_parallel(true)
	for i in columns.size():
		var late := sin(float(i) / float(columns.size() - 1) * PI) * 0.045 + randf_range(0.0, 0.045)
		tween.tween_property(columns[i], "position:y", columns[i].position.y + _viewport_size.y + 14.0, seconds).set_delay(late).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	await _await_tween_safe(tween)


func _flat(points: PackedVector2Array, color: Color) -> Polygon2D:
	var shape := Polygon2D.new()
	shape.polygon = points
	shape.color = color
	return shape


func _add_flat(points: PackedVector2Array, color: Color) -> Polygon2D:
	var shape := _flat(points, color)
	_effect_container.add_child(shape)
	_fragments.append(shape)
	return shape


## SPIRAL - the picture spins away down a hole, with a flock of small wings after it.
func _play_spiral() -> void:
	var picture: CanvasItem = _fragments[0]
	var centre := _viewport_size * 0.5
	var tween := _wall_tween()
	tween.set_parallel(true)
	tween.tween_property(picture, "rotation", TAU * 1.25, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(picture, "scale", Vector2.ZERO, 0.5).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	for i in 14:
		var arm := Node2D.new()
		arm.position = centre
		arm.rotation = TAU * float(i) / 14.0 + randf_range(-0.2, 0.2)
		var wings := _flat(PackedVector2Array([Vector2(0, 6), Vector2(-26, -10), Vector2(-9, -3), Vector2(0, -8), Vector2(9, -3), Vector2(26, -10)]), _light)
		wings.position = Vector2(_viewport_size.x * randf_range(0.5, 0.62), 0.0)
		arm.add_child(wings)
		_effect_container.add_child(arm)
		_fragments.append(arm)
		var late := randf_range(0.0, 0.1)
		tween.tween_property(arm, "rotation", arm.rotation + TAU * 0.6, 0.4).set_delay(late).set_ease(Tween.EASE_IN)
		tween.tween_property(wings, "position:x", 0.0, 0.4).set_delay(late).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(wings, "scale", Vector2.ZERO, 0.12).set_delay(late + 0.28)
	await _await_tween_safe(tween)
	_clear_fragments()


## POUNCE - three claws tear the picture, and what is left bursts at you.
const CLAW_ANGLE := -1.05
const CLAW_GAP := 150.0


func _build_torn() -> void:
	var normal := Vector2.from_angle(CLAW_ANGLE + PI * 0.5)
	var rest := _screen_quad()
	for claw: float in [-1.0, 0.0, 1.0]:
		var on_line := _viewport_size * 0.5 + normal * CLAW_GAP * claw
		_add_piece(half_of(rest, on_line, -normal))
		rest = half_of(rest, on_line, normal)
	_add_piece(rest)


func _play_pounce() -> void:
	var torn: Array[CanvasItem] = _fragments.duplicate()
	var normal := Vector2.from_angle(CLAW_ANGLE + PI * 0.5)
	var centre := _viewport_size * 0.5
	_effect_container.pivot_offset = centre
	var tween := _wall_tween()
	tween.set_parallel(true)
	for i in 3:
		var claw := _add_streak(centre + normal * CLAW_GAP * float(i - 1), CLAW_ANGLE, _viewport_size.y * 0.72, 15.0)
		tween.tween_property(claw, "scale:x", 1.0, 0.1).set_delay(float(i) * 0.025).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(claw, "scale:y", 0.0, 0.14).set_delay(0.14 + float(i) * 0.025)
	for i in torn.size():
		var way := normal * (float(i) - 1.5)
		tween.tween_property(torn[i], "position", torn[i].position + way * _viewport_size.x * 0.75, 0.32).set_delay(0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(_effect_container, "scale", Vector2(2.4, 2.4), 0.32).set_delay(0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	await _await_tween_safe(tween)
	_clear_fragments()
	_effect_container.scale = Vector2.ONE


## SLAM - three blows, each harder, and the picture comes off the wall. The ink over the battle falls the same way.
func _play_slam() -> void:
	var picture: CanvasItem = _fragments[0]
	var home: Vector2 = picture.position
	var tween := _wall_tween()
	for blow in 3:
		var hard := 18.0 + 16.0 * float(blow)
		var way := Vector2(hard if blow % 2 == 0 else -hard, hard * 0.7)
		tween.tween_property(picture, "position", home + way, 0.03).set_ease(Tween.EASE_OUT)
		tween.parallel().tween_property(picture, "rotation", 0.016 * float(blow + 1) * signf(way.x), 0.03)
		tween.tween_property(picture, "position", home, 0.055).set_ease(Tween.EASE_IN)
	tween.tween_property(picture, "position", home + Vector2(-60.0, _viewport_size.y * 1.35), 0.3).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.parallel().tween_property(picture, "rotation", -0.3, 0.3).set_ease(Tween.EASE_IN)
	await _await_tween_safe(tween)
	_clear_fragments()


func _open_slam() -> void:
	_clear_fragments()
	var reach := _viewport_size.length()
	var slab := _add_flat(PackedVector2Array([Vector2(-reach, -_viewport_size.y * 0.5), Vector2(reach, -_viewport_size.y * 0.5), Vector2(reach, reach), Vector2(-reach, reach)]), INK)
	slab.add_child(_flat(PackedVector2Array([Vector2(-reach, -_viewport_size.y * 0.5), Vector2(reach, -_viewport_size.y * 0.5), Vector2(reach, 10.0 - _viewport_size.y * 0.5), Vector2(-reach, 10.0 - _viewport_size.y * 0.5)]), _light))
	slab.position = _viewport_size * 0.5
	_ink.visible = false
	var tween := _wall_tween()
	tween.set_parallel(true)
	tween.tween_property(slab, "position:y", _viewport_size.y * 1.9, 0.34).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(slab, "rotation", 0.16, 0.34).set_ease(Tween.EASE_IN)
	await _await_tween_safe(tween)


## CURTAIN - it swings shut, stays shut while the battle is set, and opens on the fight.
const CURTAIN_FOLDS := 9


func _play_curtain() -> void:
	var half := _viewport_size.x * 0.5
	var fold := half / float(CURTAIN_FOLDS)
	var tween := _wall_tween()
	tween.set_parallel(true)
	for side: float in [-1.0, 1.0]:
		var cloth := _add_flat(PackedVector2Array([Vector2.ZERO, Vector2(half * side, 0), Vector2(half * side, _viewport_size.y), Vector2(0, _viewport_size.y)]), Color(0.44, 0.07, 0.15))
		for i in CURTAIN_FOLDS:
			var at := fold * (float(i) + 0.45) * side
			cloth.add_child(_flat(PackedVector2Array([Vector2(at, 0), Vector2(at + fold * 0.4 * side, 0), Vector2(at + fold * 0.55 * side, _viewport_size.y), Vector2(at + fold * 0.1 * side, _viewport_size.y)]), Color(0.27, 0.03, 0.1)))
		cloth.add_child(_flat(PackedVector2Array([Vector2.ZERO, Vector2(9.0 * side, 0), Vector2(9.0 * side, _viewport_size.y), Vector2(0, _viewport_size.y)]), Color(0.95, 0.78, 0.35)))
		cloth.position.x = half + half * side
		tween.tween_property(cloth, "position:x", half, 0.44).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BOUNCE)
	await _await_tween_safe(tween)


func _open_curtain() -> void:
	_ink.visible = false
	var half := _viewport_size.x * 0.5
	var tween := _wall_tween()
	tween.set_parallel(true)
	if not _fragments.is_empty() and is_instance_valid(_fragments[0]):
		_fragments[0].visible = false  # the picture behind the cloth
	for i in range(1, _fragments.size()):
		var side := -1.0 if i == 1 else 1.0
		tween.tween_property(_fragments[i], "position:x", half + (half + 12.0) * side, 0.36).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	await _await_tween_safe(tween)


## BLOCKS - the picture loses its detail and goes. The battle comes back in the dungeon's cells.
func _play_blocks() -> void:
	var tween := _wall_tween()
	tween.tween_property(_blocks_material, "shader_parameter/gone", 1.0, 0.46)
	await _await_tween_safe(tween)
	_blocks_material.set_shader_parameter("gone", 1.0)


## SLITHER - bands of the picture slide off, one way and the other, in a wave from the top.
const SLITHER_BANDS := 10


func _play_slither() -> void:
	await _slide_off(_fragments.duplicate(), 0.36)
	_clear_fragments()


func _open_slither() -> void:
	_clear_fragments()
	var bands: Array[CanvasItem] = []
	for i in SLITHER_BANDS:
		var strip := _strip(i, SLITHER_BANDS, false)
		bands.append(_add_flat(PackedVector2Array([strip.position, Vector2(strip.end.x, strip.position.y), strip.end, Vector2(0.0, strip.end.y)]), INK))
	_ink.visible = false
	await _slide_off(bands, 0.26)


func _slide_off(bands: Array[CanvasItem], seconds: float) -> void:
	var tween := _wall_tween()
	tween.set_parallel(true)
	for i in bands.size():
		var way := 1.0 if i % 2 == 0 else -1.0
		tween.tween_property(bands[i], "position:x", bands[i].position.x + way * _viewport_size.x * 1.02, seconds).set_delay(float(i) * 0.014).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	await _await_tween_safe(tween)


## WEB - threads run out from the middle, and the gaps fill in round the clock. They come away the same way round.
const WEB_SPOKES := 12


func _play_web() -> void:
	var centre := _viewport_size * 0.5
	var reach := _viewport_size.length() * 0.55
	var gaps: Array[CanvasItem] = []
	for i in WEB_SPOKES:
		var a := centre + Vector2.from_angle(TAU * float(i) / float(WEB_SPOKES) - PI * 0.5) * reach
		var b := centre + Vector2.from_angle(TAU * float(i + 1) / float(WEB_SPOKES) - PI * 0.5) * reach
		var gap := _add_flat(PackedVector2Array([centre, a, b]), INK if i % 2 == 0 else INK.lightened(0.05))
		gap.visible = false
		gaps.append(gap)
	var web := Node2D.new()
	web.position = centre
	web.scale = Vector2.ZERO
	for i in WEB_SPOKES:
		web.add_child(_thread([Vector2.ZERO, Vector2.from_angle(TAU * float(i) / float(WEB_SPOKES) - PI * 0.5) * reach]))
	for ring in 5:
		var out := PackedVector2Array()
		for i in WEB_SPOKES * 2 + 1:
			# Each thread sags between its spokes.
			out.append(Vector2.from_angle(PI * float(i) / float(WEB_SPOKES) - PI * 0.5) * reach * (0.14 + 0.17 * float(ring)) * (1.0 if i % 2 == 0 else 0.9))
		web.add_child(_thread(out))
	_effect_container.add_child(web)
	_fragments.append(web)
	var tween := _wall_tween()
	tween.set_parallel(true)
	tween.tween_property(web, "scale", Vector2.ONE, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	for i in gaps.size():
		tween.tween_callback(gaps[i].show).set_delay(0.18 + 0.024 * float(i))
	await _await_tween_safe(tween)


func _thread(points: PackedVector2Array) -> Line2D:
	var line := Line2D.new()
	line.points = points
	line.width = 3.0
	line.default_color = _light.lerp(Color(0.92, 0.92, 1.0), 0.6)
	return line


func _open_web() -> void:
	_ink.visible = false
	if _fragments.size() < WEB_SPOKES + 2:
		return
	_fragments[0].visible = false  # the picture under the web
	var web: CanvasItem = _fragments[-1]
	var tween := _wall_tween()
	tween.set_parallel(true)
	for i in WEB_SPOKES:
		tween.tween_callback(_fragments[1 + i].hide).set_delay(0.02 * float(i + 1))
	tween.tween_property(web, "scale", Vector2(3.0, 3.0), 0.3).set_delay(0.06).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(web, "modulate:a", 0.0, 0.2).set_delay(0.16)
	await _await_tween_safe(tween)


## SHOCKWAVE - rings burst out of the middle, and behind the last one there is nothing.
func _play_shockwave() -> void:
	var picture: CanvasItem = _fragments[0]
	var centre := _viewport_size * 0.5
	var reach := _viewport_size.length() * 0.53
	var tween := _wall_tween()
	tween.set_parallel(true)
	tween.tween_property(picture, "scale", Vector2(1.08, 1.08), 0.4).set_ease(Tween.EASE_OUT)
	for i in 3:
		var ring := _thread(_circle(1.0))
		ring.closed = true
		ring.default_color = _light
		ring.width = 0.05
		_effect_container.add_child(ring)
		_fragments.append(ring)
		_burst(tween, ring, centre, reach * 1.1, float(i) * 0.06)
	var rim := _add_flat(_circle(1.0), _light)
	_burst(tween, rim, centre, reach * 1.05, 0.2)
	var hole := _add_flat(_circle(1.0), INK)
	_burst(tween, hole, centre, reach * 1.02, 0.225)
	await _await_tween_safe(tween)
	_clear_fragments()


func _burst(tween: Tween, shape: Node2D, centre: Vector2, reach: float, late: float) -> void:
	shape.position = centre
	shape.scale = Vector2.ZERO
	tween.tween_property(shape, "scale", Vector2(reach, reach), 0.28).set_delay(late).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)


static func _circle(radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 48:
		out.append(Vector2.from_angle(TAU * float(i) / 48.0) * radius)
	return out


func _clear_fragments() -> void:
	for fragment in _fragments:
		if is_instance_valid(fragment):
			fragment.queue_free()
	_fragments.clear()


func _cleanup_effects() -> void:
	_clear_fragments()
	_shard_angles.clear()
	_eye_tweens.clear()
	_style = Style.IRIS
	_ink.visible = false
	_cells.visible = false
	_cells.texture = null
	_cells.material = _cells_material
	_overlay.material = null
	_overlay.modulate.a = 0.0
	_effect_container.scale = Vector2.ONE
	_effect_container.position = Vector2.ZERO
	_is_transitioning = false  # Safety reset — prevent stuck transitions
