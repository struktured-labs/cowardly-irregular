extends CanvasLayer

## BattleTransition - Dramatic encounter transitions with per-monster effects
## Inspired by classic JRPG encounter animations

signal transition_started(effect_name: String)
signal transition_midpoint()  # When screen is fully covered
signal transition_finished()

## Transition types
enum TransitionType {
	SHATTER,      # Screen breaks into pieces
	SPIRAL,       # Spinning vortex into battle
	ZOOM_BURST,   # Rapid zoom with flash
	SHAKE_FLASH,  # Violent shaking with strobe
	DRIP,         # Screen melts/drips away
	CURTAIN,      # Theater curtain opening
	PIXELATE,     # Pixel dissolve
	SLICE,        # Horizontal slices separate
	RADIAL_WIPE,  # Clock-like wipe
	SHOCKWAVE     # Expanding ring distortion
}

## Monster type to transition mapping
const MONSTER_TRANSITIONS: Dictionary = {
	"slime": TransitionType.DRIP,
	"bat": TransitionType.SPIRAL,
	"goblin": TransitionType.SHAKE_FLASH,
	"skeleton": TransitionType.SHATTER,
	"ghost": TransitionType.PIXELATE,
	"specter": TransitionType.PIXELATE,
	"spider": TransitionType.RADIAL_WIPE,
	"wolf": TransitionType.ZOOM_BURST,
	"dire_wolf": TransitionType.ZOOM_BURST,
	"snake": TransitionType.SLICE,
	"viper": TransitionType.SLICE,
	"troll": TransitionType.SHAKE_FLASH,
	"cave_troll": TransitionType.SHAKE_FLASH,
	"fungoid": TransitionType.DRIP,
	"imp": TransitionType.SPIRAL,
	"witch": TransitionType.CURTAIN,
	"elemental": TransitionType.SHOCKWAVE,
	"boss": TransitionType.SHATTER,
	"miniboss": TransitionType.ZOOM_BURST,
	"fire_dragon": TransitionType.SHATTER,
	"ice_dragon": TransitionType.PIXELATE,
	"lightning_dragon": TransitionType.SHOCKWAVE,
	"shadow_dragon": TransitionType.CURTAIN,
}

## Transition duration - classic JRPG transitions take 0.8-1.5s
@export var transition_duration: float = 1.0

## Visual elements
var _overlay: ColorRect
var _effect_container: Control
# CanvasItem, not Control: RADIAL_WIPE segments and SHOCKWAVE rings are Polygon2D.
var _fragments: Array[CanvasItem] = []
var _is_transitioning: bool = false

## Screen capture for effects
var _screen_texture: ImageTexture
var _screen_rect: TextureRect
var _viewport_size: Vector2

## Iris-open shader material for battle reveal
var _iris_shader: ShaderMaterial


func _ready() -> void:
	layer = 100  # Above everything
	_setup_overlay()


func _setup_overlay() -> void:
	_effect_container = Control.new()
	_effect_container.name = "EffectContainer"
	_effect_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_effect_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_effect_container)

	_overlay = ColorRect.new()
	_overlay.name = "Overlay"
	_overlay.color = Color.BLACK
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.modulate.a = 0.0
	add_child(_overlay)


## Capture the current screen into _screen_texture and optionally create a TextureRect
func _capture_screen() -> void:
	await RenderingServer.frame_post_draw
	var img = VirtualGamepadClass.crop_to_picture(get_viewport().get_texture().get_image())
	_screen_texture = ImageTexture.create_from_image(img)


func _create_screen_rect() -> TextureRect:
	var rect = TextureRect.new()
	rect.texture = _screen_texture
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	## FULL_RECT anchors already cover the screen; a size write on a fully anchored node is refused with a warning every battle start.
	return rect


## Quick white flash to sell the "encounter!" moment, like classic FF games
func _play_encounter_flash() -> void:
	_overlay.color = Color.WHITE
	_overlay.modulate.a = 1.0
	await get_tree().create_timer(0.05, true, false, true).timeout
	_overlay.modulate.a = 0.0
	_overlay.color = Color.BLACK


## Play battle transition based on enemy type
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


func play_battle_transition(enemy_types: Array) -> void:
	if _is_transitioning:
		push_warning("[TRANSITION] Previous transition still active — force-resetting")
		_cleanup_effects()
		_is_transitioning = false

	_is_transitioning = true
	_viewport_size = get_viewport().get_visible_rect().size
	_current_enemy_types = enemy_types  # Store for sound generation

	# Resolve transition type up-front so the sound can fire in sync with the flash.
	var transition_type = _get_transition_for_enemies(enemy_types)
	var type_name = TransitionType.keys()[transition_type]

	# Fire encounter sound before screen capture so audio lands at the flash, not after.
	_play_encounter_sound(transition_type)

	# Capture screen before any effects are drawn
	await _capture_screen()

	# Brief white flash at moment of encounter, classic FF style
	await _play_encounter_flash()

	if not is_instance_valid(self):
		return

	# Keep overlay visible for effects
	_overlay.modulate.a = 0.0

	print("[TRANSITION] Playing %s transition for enemies: %s" % [type_name, enemy_types])
	transition_started.emit(type_name)

	# Execute the transition — fragments/slices sit on top of the battle scene
	# and animate away, revealing it naturally underneath
	match transition_type:
		TransitionType.SHATTER:
			await _play_shatter()
		TransitionType.SPIRAL:
			await _play_spiral()
		TransitionType.ZOOM_BURST:
			await _play_zoom_burst()
		TransitionType.SHAKE_FLASH:
			await _play_shake_flash()
		TransitionType.DRIP:
			await _play_drip()
		TransitionType.CURTAIN:
			await _play_curtain()
		TransitionType.PIXELATE:
			await _play_pixelate()
		TransitionType.SLICE:
			await _play_slice()
		TransitionType.RADIAL_WIPE:
			await _play_radial_wipe()
		TransitionType.SHOCKWAVE:
			await _play_shockwave()

	if not is_instance_valid(self):
		return

	# Ensure overlay is opaque black after effects complete
	# so battle loads behind a black screen
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 1.0

	# Signal that screen is fully covered — safe to load battle
	if not is_instance_valid(self):
		return
	transition_midpoint.emit()


## Fade out after battle transition to fully reveal battle scene.
## If the overlay is already transparent (most effects), just clean up fragments.
## If the overlay is opaque (CURTAIN/RADIAL_WIPE), use iris-open to reveal battle.
func fade_out() -> void:
	print("[TRANSITION] fade_out() called - overlay alpha: %s, color: %s" % [_overlay.modulate.a, _overlay.color])

	if _overlay.modulate.a > 0.05:
		# Overlay is covering the screen — iris-open to reveal battle beneath
		var shader_code = """
shader_type canvas_item;
uniform float radius : hint_range(0.0, 1.5) = 0.0;
uniform vec2 center = vec2(0.5, 0.5);

void fragment() {
    vec2 uv = UV - center;
    uv.x *= SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y;
    float dist = length(uv);
    float edge = smoothstep(radius - 0.02, radius + 0.02, dist);
    COLOR = vec4(0.0, 0.0, 0.0, edge);
}
"""

		var shader = Shader.new()
		shader.code = shader_code

		_iris_shader = ShaderMaterial.new()
		_iris_shader.shader = shader
		_iris_shader.set_shader_parameter("radius", 0.0)
		_iris_shader.set_shader_parameter("center", Vector2(0.5, 0.5))

		_overlay.material = _iris_shader
		_overlay.color = Color.BLACK
		_overlay.modulate.a = 1.0

		# Expand iris from 0 to 1.2 (past corners) over 0.35s
		var tween = _wall_tween()
		tween.tween_method(
			func(r: float) -> void:
				if is_instance_valid(_iris_shader):
					_iris_shader.set_shader_parameter("radius", r),
			0.0, 1.2, 0.35
		).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		await _await_tween_safe(tween)

		if not is_instance_valid(self):
			return

		_overlay.material = null
		_overlay.modulate.a = 0.0
	else:
		# Battle is already visible through the transparent overlay — just clean up
		# any lingering fragment particles with a quick fade if needed
		if _fragments.size() > 0:
			var tween = _wall_tween()
			tween.set_parallel(true)
			for frag in _fragments:
				if is_instance_valid(frag):
					tween.tween_property(frag, "modulate:a", 0.0, 0.08)
			await _await_tween_safe(tween)

	if not is_instance_valid(self):
		return

	print("[TRANSITION] fade_out() finished - overlay alpha: %s" % _overlay.modulate.a)
	_cleanup_effects()
	_is_transitioning = false
	print("[TRANSITION] Overlay visible: %s, layer: %s" % [_overlay.visible, layer])
	transition_finished.emit()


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

	# Iris-close: black circle shrinks from full to zero
	var shader_code = """
shader_type canvas_item;
uniform float radius : hint_range(0.0, 1.5) = 1.2;
uniform vec2 center = vec2(0.65, 0.5);

void fragment() {
    vec2 uv = UV - center;
    uv.x *= SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y;
    float dist = length(uv);
    float edge = smoothstep(radius - 0.02, radius + 0.02, dist);
    COLOR = vec4(0.0, 0.0, 0.0, edge);
}
"""
	var shader = Shader.new()
	shader.code = shader_code
	_iris_shader = ShaderMaterial.new()
	_iris_shader.shader = shader
	_iris_shader.set_shader_parameter("radius", 1.3)
	_iris_shader.set_shader_parameter("center", Vector2(0.65, 0.5))  # Party side

	_overlay.material = _iris_shader
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 1.0

	# Shrink iris from 1.3 to 0 over 0.5s
	var tween = _wall_tween()
	tween.tween_method(
		func(r: float) -> void:
			if is_instance_valid(_iris_shader):
				_iris_shader.set_shader_parameter("radius", r),
		1.3, 0.0, 0.5
	).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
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


func _get_transition_for_enemies(enemy_types: Array) -> TransitionType:
	if enemy_types.is_empty():
		return TransitionType.SHAKE_FLASH

	# Check for boss/miniboss first
	for enemy_type in enemy_types:
		var type_lower = str(enemy_type).to_lower()
		if "boss" in type_lower:
			return MONSTER_TRANSITIONS.get("boss", TransitionType.SHATTER)

	# Use first enemy's transition
	var first_type = str(enemy_types[0]).to_lower()
	# Remove suffixes like "_a", "_b", numbers
	first_type = first_type.rstrip("_abcdefghij0123456789 ")

	return MONSTER_TRANSITIONS.get(first_type, TransitionType.SHAKE_FLASH)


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

var _current_enemy_types: Array = []

## Sound cache - avoid regenerating identical synth sounds
static var _sound_cache: Dictionary = {}

func _play_encounter_sound(transition_type: TransitionType) -> void:
	# Generate monster-specific encounter sound
	var sound_profile = _get_sound_profile_for_enemies(_current_enemy_types)
	var sound = _generate_monster_sound(sound_profile, transition_type)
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

	var first_type = str(enemy_types[0]).to_lower()
	first_type = first_type.rstrip("_abcdefghij0123456789 ")

	# Check for boss
	for enemy_type in enemy_types:
		var type_lower = str(enemy_type).to_lower()
		if "boss" in type_lower:
			return MONSTER_SOUNDS.get("boss", MONSTER_SOUNDS["boss"])

	return MONSTER_SOUNDS.get(first_type, {"base_freq": 400, "mod": "growl", "pitch": 1.0})


func _generate_monster_sound(profile: Dictionary, transition_type: TransitionType) -> AudioStream:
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


## SHATTER - Screen image breaks into grid fragments that fall/rotate away
func _play_shatter() -> void:
	_clear_fragments()

	var cols = 6
	var rows = 5
	var frag_w = _viewport_size.x / cols
	var frag_h = _viewport_size.y / rows

	# Create grid fragments, each showing a piece of the captured screen
	for row in range(rows):
		for col in range(cols):
			var region_rect = Rect2(col * frag_w, row * frag_h, frag_w, frag_h)

			var atlas = AtlasTexture.new()
			atlas.atlas = _screen_texture
			atlas.region = region_rect

			var frag = TextureRect.new()
			frag.texture = atlas
			frag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			frag.stretch_mode = TextureRect.STRETCH_SCALE
			frag.size = Vector2(frag_w, frag_h)
			frag.position = Vector2(col * frag_w, row * frag_h)
			frag.pivot_offset = Vector2(frag_w / 2.0, frag_h / 2.0)
			frag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_effect_container.add_child(frag)
			_fragments.append(frag)

	# Screen shake: 3 rapid camera jolts for impact feel before fragments fly
	var original_offset = _effect_container.position
	for _jolt in range(3):
		_effect_container.position = original_offset + Vector2(
			randf_range(-5.0, 5.0),
			randf_range(-5.0, 5.0)
		)
		await get_tree().create_timer(0.1, true, false, true).timeout
	_effect_container.position = original_offset

	# Phase 1: fragments explode outward with rotation and gravity (0.75s)
	# EASE_IN + TRANS_QUAD gives strong gravity acceleration feel
	var phase_duration = transition_duration * 0.75
	var tween = _wall_tween()
	tween.set_parallel(true)

	for i in range(_fragments.size()):
		var frag = _fragments[i]
		var col = i % cols
		var row = i / cols
		# Each fragment flies off in a direction biased away from center
		var cx = (col + 0.5) / cols - 0.5
		var cy = (row + 0.5) / rows - 0.5
		var fly_dir = Vector2(cx, cy).normalized()
		var fly_dist = randf_range(300, 600)
		var target_pos = frag.position + fly_dir * fly_dist + Vector2(0, randf_range(200, 500))
		var rot_amount = randf_range(-TAU * 0.6, TAU * 0.6)
		var delay = randf_range(0.0, 0.12)

		tween.tween_property(frag, "position", target_pos, phase_duration).set_delay(delay).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(frag, "rotation", rot_amount, phase_duration).set_delay(delay).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(frag, "modulate:a", 0.0, phase_duration * 0.6).set_delay(delay + phase_duration * 0.4)

	await _await_tween_safe(tween)

	# Brief white impact flash — overlay returns to transparent so battle shows through
	_overlay.color = Color.WHITE
	_overlay.modulate.a = 0.6
	await get_tree().create_timer(0.04, true, false, true).timeout
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 0.0


## SPIRAL - Captured screen spins and shrinks into nothingness with magic dust sparkles
func _play_spiral() -> void:
	_clear_fragments()

	# Show the full captured screen as a single TextureRect
	_screen_rect = _create_screen_rect()
	_screen_rect.pivot_offset = _viewport_size / 2.0
	_effect_container.add_child(_screen_rect)

	var phase_duration = transition_duration * 0.75
	var center = _viewport_size / 2.0

	# Spawn sparkle particles that trail inward toward the vortex
	var sparkle_count = 28
	var sparkles: Array[Control] = []
	for s in range(sparkle_count):
		var sparkle = ColorRect.new()
		sparkle.size = Vector2(randf_range(2.0, 5.0), randf_range(2.0, 5.0))
		# Distribute around a ring outside the center
		var angle = float(s) / sparkle_count * TAU
		var dist = randf_range(_viewport_size.x * 0.2, _viewport_size.x * 0.45)
		sparkle.position = center + Vector2(cos(angle), sin(angle)) * dist
		# Bright magic colors: white, cyan, pale yellow, lavender
		var hue = fmod(float(s) / sparkle_count * 2.0, 1.0)
		sparkle.color = Color.from_hsv(hue, 0.3, 1.0)
		sparkle.modulate.a = 0.0
		sparkle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_effect_container.add_child(sparkle)
		_fragments.append(sparkle)
		sparkles.append(sparkle)

	# Tween: rotate 720 degrees, shrink to zero, tint purple
	# EASE_IN_OUT + TRANS_SINE gives smooth spin-up and spin-down
	var tween = _wall_tween()
	tween.set_parallel(true)
	tween.tween_property(_screen_rect, "rotation", TAU * 2.0, phase_duration).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tween.tween_property(_screen_rect, "scale", Vector2(0.02, 0.02), phase_duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)
	tween.tween_property(_screen_rect, "modulate", Color(0.6, 0.4, 0.9, 0.0), phase_duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

	# Sparkles: fade in early, then spiral inward to center and fade out
	for s in range(sparkles.size()):
		var sparkle = sparkles[s]
		var delay = float(s) / sparkles.size() * phase_duration * 0.4
		var inward_duration = phase_duration * 0.65
		# Drift toward center with slight spiral offset
		var drift_angle = float(s) / sparkles.size() * TAU + TAU * 0.5
		var end_pos = center + Vector2(cos(drift_angle), sin(drift_angle)) * 8.0 - sparkle.size / 2.0
		tween.tween_property(sparkle, "modulate:a", 1.0, 0.12).set_delay(delay)
		tween.tween_property(sparkle, "position", end_pos, inward_duration).set_delay(delay).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)
		tween.tween_property(sparkle, "modulate:a", 0.0, inward_duration * 0.4).set_delay(delay + inward_duration * 0.6)

	await _await_tween_safe(tween)

	# Implosion flash — overlay returns to transparent so battle shows through
	_overlay.color = Color(0.6, 0.4, 0.9)
	_overlay.modulate.a = 0.7
	await get_tree().create_timer(0.04, true, false, true).timeout
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 0.0


## ZOOM_BURST - Screen zooms toward viewer while flashing white
func _play_zoom_burst() -> void:
	_clear_fragments()

	# Show the full captured screen
	_screen_rect = _create_screen_rect()
	_screen_rect.pivot_offset = _viewport_size / 2.0
	_effect_container.add_child(_screen_rect)

	var phase_duration = transition_duration * 0.65

	# Zoom in hard and fade to white
	# EASE_IN + TRANS_EXPO gives dramatic exponential acceleration
	var tween = _wall_tween()
	tween.set_parallel(true)
	tween.tween_property(_screen_rect, "scale", Vector2(3.0, 3.0), phase_duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)
	tween.tween_property(_screen_rect, "modulate", Color(2.0, 2.0, 2.0, 0.0), phase_duration).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_EXPO)

	await _await_tween_safe(tween)

	# Bright white flash, then back to transparent so battle shows through
	_overlay.color = Color.WHITE
	_overlay.modulate.a = 1.0
	await get_tree().create_timer(0.05, true, false, true).timeout
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 0.0


## SHAKE_FLASH - Violent shaking with strobe - intense goblin/troll aggression
func _play_shake_flash() -> void:
	var original_offset = _effect_container.position
	var shake_intensity = 18.0
	var flash_count = 5

	# Rapid shake and flash - escalating intensity over ~0.8s total
	for i in range(flash_count):
		_effect_container.position = original_offset + Vector2(
			randf_range(-shake_intensity, shake_intensity),
			randf_range(-shake_intensity, shake_intensity)
		)

		match i % 3:
			0:
				_overlay.color = Color.WHITE
				_overlay.modulate.a = 0.9
			1:
				_overlay.color = Color(1.0, 0.3, 0.2)
				_overlay.modulate.a = 0.7
			2:
				_overlay.color = Color(1.0, 0.5, 0.1)
				_overlay.modulate.a = 0.8

		await get_tree().create_timer(0.1, true, false, true).timeout
		shake_intensity *= 1.4

	# Final slam flash — back to transparent so battle shows through
	_effect_container.position = original_offset
	_overlay.color = Color.WHITE
	_overlay.modulate.a = 1.0
	await get_tree().create_timer(0.04, true, false, true).timeout
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 0.0


## DRIP - Screen image melts into vertical strips sliding down at staggered speeds
func _play_drip() -> void:
	_clear_fragments()

	var column_count = 24
	var column_width = _viewport_size.x / column_count

	# Each column is a TextureRect showing its vertical slice of the captured screen
	for i in range(column_count):
		var region_rect = Rect2(i * column_width, 0, column_width, _viewport_size.y)

		var atlas = AtlasTexture.new()
		atlas.atlas = _screen_texture
		atlas.region = region_rect

		var col_rect = TextureRect.new()
		col_rect.texture = atlas
		col_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		col_rect.stretch_mode = TextureRect.STRETCH_SCALE
		col_rect.size = Vector2(column_width + 1, _viewport_size.y)
		col_rect.position = Vector2(i * column_width, 0)
		col_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_effect_container.add_child(col_rect)
		_fragments.append(col_rect)

	# Animate strips sliding down at different speeds - wave pattern
	# EASE_IN + TRANS_CUBIC gives natural gravity drip acceleration
	var tween = _wall_tween()
	tween.set_parallel(true)

	var phase_duration = transition_duration * 0.75

	for i in range(_fragments.size()):
		var col_rect = _fragments[i]
		# Wave delay: columns at edges drip first, center last (or vice versa)
		var wave_offset = sin(float(i) / column_count * PI) * 0.15
		var speed_variation = randf_range(0.7, 1.0)
		var slide_duration = phase_duration * speed_variation
		var delay = wave_offset + randf_range(0.0, 0.08)
		# Slight random horizontal wobble (+-2px) for organic melt feel
		var wobble_x = col_rect.position.x + randf_range(-2.0, 2.0)

		tween.tween_property(col_rect, "position:x", wobble_x, slide_duration * 0.3).set_delay(delay).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		tween.tween_property(col_rect, "position:y", _viewport_size.y, slide_duration).set_delay(delay).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)

	await _await_tween_safe(tween)
	# Columns have dripped off screen — battle is fully visible underneath
	_overlay.modulate.a = 0.0


## CURTAIN - Theater curtain closing - dramatic witch/theatrical enemy
func _play_curtain() -> void:
	_clear_fragments()

	# Left curtain with richer color
	var left_curtain = ColorRect.new()
	left_curtain.size = Vector2(_viewport_size.x / 2 + 30, _viewport_size.y)
	left_curtain.position = Vector2(-_viewport_size.x / 2 - 30, 0)
	left_curtain.color = Color(0.5, 0.08, 0.15)
	_effect_container.add_child(left_curtain)
	_fragments.append(left_curtain)

	# Right curtain
	var right_curtain = ColorRect.new()
	right_curtain.size = Vector2(_viewport_size.x / 2 + 30, _viewport_size.y)
	right_curtain.position = Vector2(_viewport_size.x, 0)
	right_curtain.color = Color(0.55, 0.1, 0.18)
	_effect_container.add_child(right_curtain)
	_fragments.append(right_curtain)

	# Add curtain folds (vertical lines) with gradient
	for curtain_idx in [0, 1]:
		var base_curtain = _fragments[curtain_idx]
		for fold in range(10):
			var fold_line = ColorRect.new()
			fold_line.size = Vector2(3, _viewport_size.y)
			fold_line.position = Vector2(fold * 28 + 8, 0)
			var shade = 0.2 + sin(fold * 0.7) * 0.08
			fold_line.color = Color(shade, 0.04, 0.06)
			base_curtain.add_child(fold_line)

	# Curtains slam shut with bounce over ~0.75s
	var curtain_duration = transition_duration * 0.75
	var tween = _wall_tween()
	tween.set_parallel(true)
	tween.tween_property(left_curtain, "position:x", 0, curtain_duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tween.tween_property(right_curtain, "position:x", _viewport_size.x / 2, curtain_duration).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)

	await _await_tween_safe(tween)
	# Curtains now cover the screen — use overlay black so fade_out iris-opens to reveal battle
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 1.0


## PIXELATE - Simulated pixelation with 12-step smoother progression and darkening
func _play_pixelate() -> void:
	_clear_fragments()

	# Show the full captured screen in a TextureRect
	_screen_rect = _create_screen_rect()
	_effect_container.add_child(_screen_rect)

	# 12-step smoother block size progression with gradual dark tint
	var block_sizes = [2, 4, 6, 8, 12, 16, 24, 32, 48, 64, 96, 128]
	var steps = block_sizes.size()
	var phase_duration = transition_duration * 0.7
	var step_time = phase_duration / steps

	var src_img = _screen_texture.get_image()
	var w = int(_viewport_size.x)
	var h = int(_viewport_size.y)

	for step in range(steps):
		var block_size = block_sizes[step]

		# Downsample
		var small_w = max(1, w / block_size)
		var small_h = max(1, h / block_size)
		var small_img = src_img.duplicate()
		small_img.resize(small_w, small_h, Image.INTERPOLATE_NEAREST)

		# Upsample back to screen size with nearest-neighbor
		small_img.resize(w, h, Image.INTERPOLATE_NEAREST)

		var pixelated_tex = ImageTexture.create_from_image(small_img)
		_screen_rect.texture = pixelated_tex

		# Gradually darken the image as blocks get larger (0 = no tint, 1 = full dark)
		var dark_factor = float(step) / (steps - 1)
		_screen_rect.modulate = Color(1.0 - dark_factor * 0.7, 1.0 - dark_factor * 0.7, 1.0 - dark_factor * 0.7, 1.0)

		await get_tree().create_timer(step_time, true, false, true).timeout

		if not is_instance_valid(self):
			return

	# Ethereal flash — overlay returns to transparent so battle shows through
	_overlay.color = Color(0.7, 0.8, 1.0)
	_overlay.modulate.a = 0.8
	await get_tree().create_timer(0.04, true, false, true).timeout
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 0.0


## SLICE - Horizontal strips of captured screen slide left/right off screen
func _play_slice() -> void:
	_clear_fragments()

	var slice_count = 10
	var slice_height = _viewport_size.y / slice_count

	# Each slice is a TextureRect showing its horizontal band of the screen
	for i in range(slice_count):
		var region_rect = Rect2(0, i * slice_height, _viewport_size.x, slice_height)

		var atlas = AtlasTexture.new()
		atlas.atlas = _screen_texture
		atlas.region = region_rect

		var slice_rect = TextureRect.new()
		slice_rect.texture = atlas
		slice_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slice_rect.stretch_mode = TextureRect.STRETCH_SCALE
		slice_rect.size = Vector2(_viewport_size.x, slice_height + 1)
		slice_rect.position = Vector2(0, i * slice_height)
		slice_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_effect_container.add_child(slice_rect)
		_fragments.append(slice_rect)

	# Alternate slices slide left/right off screen
	# EASE_IN_OUT + TRANS_BACK gives overshoot-and-settle feel
	var tween = _wall_tween()
	tween.set_parallel(true)
	var phase_duration = transition_duration * 0.75

	for i in range(_fragments.size()):
		var slice_rect = _fragments[i]
		var direction = 1 if i % 2 == 0 else -1
		var target_x = direction * (_viewport_size.x * 1.2)
		var delay = i * 0.04

		tween.tween_property(slice_rect, "position:x", target_x, phase_duration).set_delay(delay).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_BACK)

	await _await_tween_safe(tween)
	# All slices have left the screen — battle is fully visible underneath
	_overlay.modulate.a = 0.0


## RADIAL_WIPE - Clock-like wipe - spider web/trap feel
func _play_radial_wipe() -> void:
	_clear_fragments()

	var center = _viewport_size / 2
	var segment_count = 32
	var radius = _viewport_size.length()

	# Create pie segments with web-like coloring
	for i in range(segment_count):
		var angle_start = (float(i) / segment_count) * TAU - PI / 2
		var angle_end = (float(i + 1) / segment_count) * TAU - PI / 2

		var segment = Polygon2D.new()
		var points = PackedVector2Array()
		points.append(center)

		var arc_steps = 4
		for j in range(arc_steps + 1):
			var angle = lerp(angle_start, angle_end, float(j) / arc_steps)
			points.append(center + Vector2(cos(angle), sin(angle)) * radius)

		segment.polygon = points
		# Dark with subtle purple-gray web colors
		segment.color = Color(0.18, 0.12, 0.22) if i % 2 == 0 else Color(0.12, 0.1, 0.16)
		segment.modulate.a = 0.0
		_effect_container.add_child(segment)
		_fragments.append(segment)

	# Clockwise reveal over ~0.75s
	var wipe_duration = transition_duration * 0.75
	var tween = _wall_tween()
	for i in range(_fragments.size()):
		var fragment = _fragments[i]
		var delay = float(i) / _fragments.size() * wipe_duration
		tween.parallel().tween_property(fragment, "modulate:a", 1.0, 0.05).set_delay(delay)

	await _await_tween_safe(tween)
	# All segments cover the screen — set black overlay so fade_out iris-opens to reveal battle
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 1.0


## SHOCKWAVE - Expanding ring distortion - elemental/magical energy burst
func _play_shockwave() -> void:
	_clear_fragments()

	var center = _viewport_size / 2
	var ring_count = 10

	# Create expanding rings with energy colors
	for i in range(ring_count):
		var ring = _create_ring(center, 40 + i * 15, 15 + i * 3)
		ring.modulate.a = 0.0
		ring.scale = Vector2(0.05, 0.05)
		# Gradient from purple core to blue outer
		var hue = 0.75 - i * 0.03
		ring.color = Color.from_hsv(hue, 0.7, 0.8)
		_effect_container.add_child(ring)
		_fragments.append(ring)

	# Rings explode outward rapidly over ~0.75s
	var ring_duration = transition_duration * 0.75
	var tween = _wall_tween()
	tween.set_parallel(true)

	for i in range(_fragments.size()):
		var ring = _fragments[i]
		var delay = i * 0.04
		var target_scale = 5.0 + i * 0.6

		tween.tween_property(ring, "modulate:a", 1.0, 0.025).set_delay(delay)
		tween.tween_property(ring, "scale", Vector2(target_scale, target_scale), ring_duration * 0.6).set_delay(delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
		tween.tween_property(ring, "modulate:a", 0.3, ring_duration * 0.4).set_delay(delay + ring_duration * 0.3)

	await get_tree().create_timer(ring_duration * 0.6, true, false, true).timeout

	# Bright energy flash — overlay returns to transparent so battle shows through
	_overlay.color = Color(0.9, 0.7, 1.0)
	_overlay.modulate.a = 1.0
	await get_tree().create_timer(0.04, true, false, true).timeout
	_overlay.color = Color.BLACK
	_overlay.modulate.a = 0.0


func _create_ring(center: Vector2, radius: float, thickness: float) -> Polygon2D:
	var ring = Polygon2D.new()
	var points = PackedVector2Array()
	var segments = 32

	# Outer circle
	for i in range(segments + 1):
		var angle = float(i) / segments * TAU
		points.append(center + Vector2(cos(angle), sin(angle)) * radius)

	# Inner circle (reverse order for hole)
	for i in range(segments, -1, -1):
		var angle = float(i) / segments * TAU
		points.append(center + Vector2(cos(angle), sin(angle)) * (radius - thickness))

	ring.polygon = points
	ring.color = Color(0.6, 0.4, 0.8, 0.8)
	return ring


func _clear_fragments() -> void:
	for fragment in _fragments:
		if is_instance_valid(fragment):
			fragment.queue_free()
	_fragments.clear()


func _cleanup_effects() -> void:
	_clear_fragments()
	if is_instance_valid(_screen_rect):
		_screen_rect.queue_free()
		_screen_rect = null
	_screen_texture = null
	_iris_shader = null
	_effect_container.modulate = Color.WHITE
	_is_transitioning = false  # Safety reset — prevent stuck transitions
