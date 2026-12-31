extends CanvasLayer
class_name CutsceneDirector

## CutsceneDirector - Orchestrates cutscene sequences using await/signal patterns.
## Manages dialogue, camera, character movement, screen effects, and input blocking.
## Cutscenes are driven by JSON data files in data/cutscenes/.

signal cutscene_started(cutscene_id: String)
signal cutscene_finished(cutscene_id: String)
signal cutscene_skipped(cutscene_id: String)

## Current state
var _active: bool = false
# abort ≠ skip: finished still emits (awaiters unblock) but the completion flag is withheld so the cutscene replays
var _aborted: bool = false
var _last_finished_aborted: bool = false
var _cutscene_id: String = ""
## The key-item reveal in flight, so a hold-B skip can dismiss it — a held B raises no new press event, and the popup only listens for presses.
var _key_item_popup: Node = null
var _skipping: bool = false
## True while THIS director holds the canonical "cutscene" lock, so a teardown releases only its own.
var _holds_input_lock: bool = false
var _fast_forward: bool = false
var _skip_hold_time: float = 0.0
## True while a `battle` step owns the screen: the Director is hidden, so a held B in the duel menu must not count toward a skip it cannot show.
var _battle_in_flight: bool = false
const TIPS_BACK_SEC := 0.6
## Seconds of courtesy skip hint still to show at scene start (0 once the player holds B, or once it has faded).
var _skip_hint_left: float = 0.0
## Seconds left in which a second remote Back skips the scene; 0 = no first tap yet.
var _back_again_left: float = 0.0

## Letterbox bars
var _letterbox_top: ColorRect
var _letterbox_bottom: ColorRect
var _letterbox_visible: bool = false

## Skip indicator
var _skip_indicator: Control
var _skip_label: Label
var _skip_bar: ColorRect
var _skip_bar_bg: ColorRect
var _skip_pill_bg: ColorRect

## Dialogue reference (created on demand)
var _dialogue: Node = null
## The choice menu in flight, so a hold-B skip can dismiss it — a story choice swallows B itself, so the skip is the only way out without a pick.
var _choice_menu: Node = null

## Background layer (captured screenshot or solid color behind dialogue)
var _background_texture: TextureRect
var _background_dim: ColorRect
## A painted still is dimmed by half; a live map keeps more of its light, since night and caves already took some.
const STILL_DIM := 0.5
const PLACE_DIM := 0.3
## Small sprites shown over the backdrop by `show_prop`, by prop id; freed with the backdrop.
var _props: Dictionary = {}

## Screen effects overlay
var _effects_rect: ColorRect

## Camera state (for restoring after cutscene)
var _original_camera_zoom: Vector2 = Vector2.ONE
var _original_camera_position: Vector2 = Vector2.ZERO

## A gallery replay: the scene plays, the world does not change — no items, flags, choices, duels; staged scenes fall back to overlay.
var _replay: bool = false
var _handed_over: Array[String] = []  # names of what this scene slipped into the bag without a reveal
## True once THIS scene authored a stop_music: a later cue that is absent from the build then stays silent (authored intent), instead of bringing the world's bed back.
var _music_stopped_by_step: bool = false

## The track a cutscene step started. A CHAINED scene opens with this still playing, and capturing it
## as the "pre-cutscene bed" makes that scene's end-restore put a cutscene theme back over the map.
var _own_music_track: String = ""

## Configuration
const LETTERBOX_HEIGHT: int = 40
const LETTERBOX_ANIM_DURATION: float = 0.4
const SKIP_THRESHOLD: float = 1.5
## A TV remote's Back cannot be held, so two taps this close together stand in for the hold.
const BACK_AGAIN_SEC: float = 1.0
## Courtesy skip hint at scene start: shown faintly for SKIP_HINT_SEC, fading over its last SKIP_HINT_FADE_SEC; a real hold takes over at full alpha.
const SKIP_HINT_SEC: float = 3.0
const SKIP_HINT_FADE_SEC: float = 0.6
const SKIP_HINT_ALPHA: float = 0.65
const SKIP_BAR_WIDTH: float = 220.0
const SKIP_BAR_HEIGHT: float = 10.0
## game_constants key prefix for the seen ledger (persists with the save): SEEN_KEY_PREFIX + cutscene_id = true.
const SEEN_KEY_PREFIX := "cutscene_seen_"
const SKIP_PILL_PAD: float = 12.0
const SKIP_PILL_HEIGHT: float = 48.0


## The prompt names the PHYSICAL cancel cap, resolved per device by InputProfileManager — a frozen "Hold B" is true on one pad family and names another button on the rest.
static func skip_prompt_text(device_name: String = "") -> String:
	if KeyLabel.tv_remote:
		var pad := _cancel_pad_segment(device_name).trim_suffix(" / ")
		return "Hold %s to skip..." % pad if pad != "" else "%s twice to skip" % KeyLabel.escape_name()
	return "Hold %sEsc to skip..." % _cancel_pad_segment(device_name)


## The pad's share of the prompt, empty with no pad — Esc already names the keyboard hold.
static func _cancel_pad_segment(device_name: String) -> String:
	if device_name == "" and RealPads.none():
		return ""
	var glyph := "B"
	if InputProfileManager:
		glyph = InputProfileManager.glyph_for_action("ui_cancel", device_name)
	return "%s / " % glyph

## Per-world backdrop colors (top, bottom gradient) for cutscenes without game scene behind them
const WORLD_BACKDROP_COLORS = {
	1: [Color(0.08, 0.12, 0.22), Color(0.15, 0.20, 0.10)],  # Medieval: dark blue sky → dark green
	2: [Color(0.10, 0.15, 0.25), Color(0.18, 0.15, 0.12)],  # Suburban: dusk blue → warm brown
	3: [Color(0.15, 0.10, 0.05), Color(0.20, 0.12, 0.08)],  # Steampunk: dark amber → copper
	4: [Color(0.10, 0.10, 0.10), Color(0.15, 0.15, 0.15)],  # Industrial: dark gray → gray
	5: [Color(0.02, 0.08, 0.05), Color(0.05, 0.15, 0.08)],  # Digital: near-black → dark green
	6: [Color(0.15, 0.15, 0.18), Color(0.20, 0.20, 0.22)],  # Abstract: soft dark gray → lighter
}

## Current cutscene world (for backdrop color fallback)
var _current_world: int = 0
## `people_of_world` on a scene: whose names and faces the party speaks with, where that is not the world underfoot (the crossing plays after the map has changed).
var _people_of_world: int = -1

## Pre-cutscene music state (restored after the cutscene). Captured via
## SoundManager.capture_music_state() rather than reading _current_music
## directly: maps set their bed with play_area_music, which CLEARS
## _current_music, so the old track-only snapshot read "" in every map and the
## restore below silently no-opped — leaving the cutscene's own music playing
## over gameplay. Verified at runtime 2026-07-26; same family as bug 2801.
var _pre_cutscene_music: Dictionary = {}
## `music_carries_on`: this scene's song runs into the scene chained after it, which then owes the map its bed. With none chained, the bed comes back at once.
var _music_carries_on: bool = false
var _bed_owed_by_the_next: Dictionary = {}
## #764: `music_after` names an AREA bed to crossfade into when a keep_music scene that owns its track ends (Harmonia prologue → town theme).
var _music_after_area: String = ""

## HUD countdown timer — driven by cutscene start_timer / stop_timer steps.
## Spec from cowir-story: atmospheric only, never a fail state. Small
## corner monospace label that ticks down in real time during cutscene
## dialogue. The actual underlying duration is intentionally longer than
## the dialogue's run-length so the countdown stays in the high numbers
## throughout (W4 orrery: 300s countdown, ~10 lines of dialogue between
## start_timer/stop_timer = ~30 seconds of player time).
var _timer_label: Label = null
var _timer_remaining: float = 0.0
var _timer_flag: String = ""

## Staged-mode state (presentation:"staged" — CT-style live-world scene direction).
var _staged: bool = false
## presentation:"pop" — the lightweight in-place party pop (see PartyPop). Implies _staged for the puppet steps, but hides nothing but the player, and only while the pop is open.
var _pop: bool = false
## What the last pop did, in order ("expand", "step_out:rogue", "dialogue", "step_back:rogue", "collapse", "restored"). The tests read it; nothing else does.
var pop_trace: Array[String] = []
var _actors: Dictionary = {}
var _last_speaker: String = ""
var _pop_listeners: Array = []  # who stands in the row while others talk
var _stage_hidden: Array = []
var _stage_cam_base_offset: Vector2 = Vector2.INF
## Ids of actors conscripted from nearby live NPCs, nearest-first (struktured msg 2392: "they can move the npcs around as puppets too which are likely to be close by the scene").
var _conscripted: Array = []
## Root-field spec from the cutscene JSON; empty dict = feature off (hide-only, pre-2026-07-25 behavior).
var _conscript_spec: Dictionary = {}
const CONSCRIPT_RADIUS_DEFAULT: float = 256.0
const CONSCRIPT_MAX_DEFAULT: int = 6

## Playstyle thresholds — struktured's to tune; named so tuning is a one-line
## change rather than a hunt through the arms. What must NOT change without a
## test failing is that all five values stay reachable (world6_chapter3 branches
## on four of them, so a dead arm is a dead ending).
const PLAYSTYLE_MIN_SAMPLE: int = 20
const PLAYSTYLE_AUTOMATOR_RATIO: float = 0.7
const PLAYSTYLE_MANUAL_RATIO: float = 0.3
const PLAYSTYLE_GRINDER_BATTLES: int = 100


func _ready() -> void:
	layer = 95  # Above game (50), below battle transitions (100)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false
	if InputProfileManager:
		InputProfileManager.remote_back.connect(_on_remote_back)


func _build_ui() -> void:
	# Background layer — captures viewport screenshot as backdrop behind dialogue
	_background_texture = TextureRect.new()
	_background_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_background_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background_texture.visible = false
	add_child(_background_texture)

	_background_dim = ColorRect.new()
	_background_dim.color = Color(0, 0, 0, STILL_DIM)
	_background_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background_dim.visible = false
	add_child(_background_dim)

	# Letterbox bars
	_letterbox_top = ColorRect.new()
	_letterbox_top.color = Color.BLACK
	_letterbox_top.position = Vector2(0, -LETTERBOX_HEIGHT)
	_letterbox_top.size = Vector2(1280, LETTERBOX_HEIGHT)
	_letterbox_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_letterbox_top)

	_letterbox_bottom = ColorRect.new()
	_letterbox_bottom.color = Color.BLACK
	_letterbox_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_letterbox_bottom)

	# Skip indicator (bottom-center, pill-style)
	_skip_indicator = Control.new()
	_skip_indicator.visible = false
	add_child(_skip_indicator)

	_skip_pill_bg = ColorRect.new()
	_skip_pill_bg.color = Color(0.05, 0.05, 0.08, 0.82)
	_skip_pill_bg.size = Vector2(SKIP_BAR_WIDTH + SKIP_PILL_PAD * 2, SKIP_PILL_HEIGHT)
	_skip_indicator.add_child(_skip_pill_bg)

	_skip_label = Label.new()
	_skip_label.text = skip_prompt_text()
	_skip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_skip_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.75, 0.95))
	_skip_indicator.add_child(_skip_label)

	_skip_bar_bg = ColorRect.new()
	_skip_bar_bg.color = Color(0.15, 0.15, 0.20, 0.95)
	_skip_bar_bg.size = Vector2(SKIP_BAR_WIDTH, SKIP_BAR_HEIGHT)
	_skip_indicator.add_child(_skip_bar_bg)

	_skip_bar = ColorRect.new()
	_skip_bar.color = Color(1.0, 0.75, 0.25, 1.0)
	_skip_bar.size = Vector2(0, SKIP_BAR_HEIGHT)
	_skip_indicator.add_child(_skip_bar)

	# Effects overlay (for flashes, fades, etc.)
	_effects_rect = ColorRect.new()
	_effects_rect.color = Color(1, 1, 1, 0)
	_effects_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_effects_rect.visible = false
	add_child(_effects_rect)

	_update_layout()


func _update_layout() -> void:
	var screen_size = get_viewport().get_visible_rect().size

	_background_texture.position = Vector2.ZERO
	_background_texture.size = screen_size
	_background_dim.position = Vector2.ZERO
	_background_dim.size = screen_size

	_letterbox_top.size.x = screen_size.x
	_letterbox_bottom.size = Vector2(screen_size.x, LETTERBOX_HEIGHT)
	_letterbox_bottom.position = Vector2(0, screen_size.y)

	# Bottom-center pill
	var spm: Dictionary = skip_pill_metrics(TextScale.scaled(14), 14, _skip_label.text,
		6.0, 18.0, 30.0, SKIP_PILL_HEIGHT, SKIP_BAR_WIDTH + SKIP_PILL_PAD * 2.0)
	var pill_w: float = float(spm["pill_w"])
	var pill_h: float = float(spm["pill_h"])
	_skip_indicator.position = Vector2((screen_size.x - pill_w) / 2.0, screen_size.y - pill_h - 18)
	_skip_pill_bg.position = Vector2(0, 0)
	_skip_pill_bg.size = Vector2(pill_w, pill_h)
	_skip_label.position = Vector2(0, float(spm["label_y"]))
	_skip_label.size = Vector2(pill_w, float(spm["label_h"]))
	_skip_bar_bg.position = Vector2(SKIP_PILL_PAD, float(spm["bar_y"]))
	_skip_bar.position = Vector2(SKIP_PILL_PAD, float(spm["bar_y"]))

	_effects_rect.position = Vector2.ZERO
	_effects_rect.size = screen_size


## A director freed mid-scene left the lock held: _process heartbeats `push_lock("cutscene")` every
## frame while _active, and ONLY _end_cutscene pops it — so a scene change under a cutscene, or any
## teardown that does not run the ending, left input dead until the 10s stale reaper. Release what
## this director is holding, and only what it is holding.
func _exit_tree() -> void:
	if not _holds_input_lock:
		return
	var tree := get_tree()
	var ilm = tree.root.get_node_or_null("InputLockManager") if tree else null
	if ilm:
		ilm.pop_lock("cutscene")
	_holds_input_lock = false


func _process(delta: float) -> void:
	if not _active:
		return

	# Heartbeat the input lock: cutscenes routinely run >10s, and the stale-lock expiry would otherwise re-open the mid-cutscene interact leak fixed at v3.33.108 (web-smoke budget find #2 class).
	var ilm_hb = get_tree().root.get_node_or_null("InputLockManager")
	if ilm_hb:
		ilm_hb.push_lock("cutscene")
		_holds_input_lock = true

	# A pop is a one-line aside, not a story beat: a single tap of cancel passes it (the hold-to-skip bar is for scenes you can lose).
	if _pop and not _skipping and not _battle_in_flight and Input.is_action_just_pressed("ui_cancel"):
		_trigger_skip()

	# Handle skip input (hold B/X/Escape) — inert while a duel owns the screen, and the hold resets at that boundary
	var skip_pressed = Input.is_action_pressed("ui_cancel") and not _battle_in_flight
	if _battle_in_flight:
		_back_again_left = 0.0  # a tap from before the duel must not count after it
	if skip_pressed and not _skipping:
		_skip_hint_left = 0.0  # the player found it; the courtesy hint is done
		_skip_hold_time += delta
		_skip_indicator.visible = true
		_skip_indicator.modulate.a = 1.0
		_skip_bar.size.x = minf((_skip_hold_time / SKIP_THRESHOLD) * SKIP_BAR_WIDTH, SKIP_BAR_WIDTH)
		if _skip_hold_time >= SKIP_THRESHOLD:
			_trigger_skip()
	elif _back_again_left > 0.0 and not _skipping and not _battle_in_flight:
		_back_again_left -= delta
		_skip_indicator.visible = _back_again_left > 0.0
		_skip_indicator.modulate.a = 1.0
		_skip_bar.size.x = SKIP_BAR_WIDTH * 0.5
	elif _skip_hint_left > 0.0 and not _skipping:
		# Courtesy hint: the prompt used to appear only while B was ALREADY held, so a new player never learned it existed. Show it faintly for the first seconds, fading out.
		_skip_hint_left -= delta
		_skip_hold_time = 0.0
		_skip_bar.size.x = 0
		_skip_indicator.visible = _skip_hint_left > 0.0
		_skip_indicator.modulate.a = clampf(_skip_hint_left / SKIP_HINT_FADE_SEC, 0.0, 1.0) * SKIP_HINT_ALPHA
	else:
		if not skip_pressed:
			_skip_hold_time = 0.0
			_skip_indicator.visible = false
			_skip_indicator.modulate.a = 1.0
			_skip_bar.size.x = 0

	# Tick the cutscene HUD timer (atmospheric only — never a fail state).
	# Floor at 0 so the display freezes at 0:00 if the cutscene never hits
	# a stop_timer step (defensive). Real countdown is W4 orrery's 300→0
	# but the dialogue between start/stop is ~10 lines so the player should
	# see only the top few seconds of the countdown before stop_timer fires.
	if _timer_label and is_instance_valid(_timer_label):
		_timer_remaining = maxf(0.0, _timer_remaining - delta)
		_timer_label.text = _format_timer_text(_timer_remaining)


## =====================
## PUBLIC API
## =====================

## Tutorial tips wait while a scene has the stage. A duel inside it is a real fight, with its own tips.
func holds_tips() -> bool:
	return _active and not _battle_in_flight


func is_active() -> bool:
	return _active


## play_cutscene's two refusals, asked BEFORE a caller commits state to a play that will not happen.
## GameLoop's story path set current_state, the cooldown and a one-shot completion handler above the call.
func can_play(cutscene_id: String) -> bool:
	return not _active and not _load_cutscene_data(cutscene_id).is_empty()


func play_cutscene(cutscene_id: String, replay: bool = false) -> void:
	"""Load and play a cutscene from data/cutscenes/<cutscene_id>.json"""
	# Re-entry guard: a second play mid-scene stacked a second step-runner over the first — hidden dialogue typing (phantom blips), repeats, desync (struktured 2026-07-11).
	if _active:
		push_warning("CutsceneDirector: refused '%s' — '%s' is already playing" % [cutscene_id, _cutscene_id])
		return
	var data = _load_cutscene_data(cutscene_id)
	if data.is_empty():
		push_error("CutsceneDirector: Failed to load cutscene '%s'" % cutscene_id)
		return

	_replay = replay
	_music_stopped_by_step = false
	_skip_hint_left = SKIP_HINT_SEC
	_back_again_left = 0.0
	_cutscene_id = cutscene_id
	_music_after_area = str(data.get("music_after", ""))
	_active = true
	_skipping = false
	_fast_forward = false
	_skip_hold_time = 0.0
	if _skip_label:
		_skip_label.text = skip_prompt_text()  # re-resolved per scene: a pad plugged in after boot changes the answer
	_current_world = data.get("world", 0)
	_people_of_world = _whose_names(data)
	visible = true
	TutorialHints.hold_for(self)

	# Staged mode: live world stays visible — no backdrop, no dim, puppets act in-scene.
	_pop = str(data.get("presentation", "")) == PartyPop.PRESENTATION and not _replay  # a replay has no live map under it — plain dialogue over a backdrop
	_staged = (str(data.get("presentation", "")) == "staged" or _pop) and not _replay  # a replay has no authored stage under it — overlay
	if _pop:
		_begin_pop_staging()
	elif _staged:
		var cn = data.get("conscript_nearby", null)
		_conscript_spec = cn if cn is Dictionary else ({} if cn == null else {"radius": CONSCRIPT_RADIUS_DEFAULT})
		_flat_view = bool(data.get("flat_view", false))
		_begin_staging(_scene_spawns_party_puppet(data))
	elif _wants_live_backdrop(data) and _show_the_place():
		pass
	elif not _try_load_backdrop_image(data):
		await _capture_background()

	# Fade out current music before cutscene begins (smooth transition).
	# fade_out_music tweens volume_db → -40 over the supplied duration so the
	# cutscene's first dialogue / cue isn't preceded by a hard cut. The
	# matching await lets the fade complete before the cutscene starts
	# emitting its own audio.
	# `keep_music` opts a scene OUT of the fade entirely — for ambient staged
	# beats that declare no music of their own, where fading the map track to
	# dead air announces the scene louder than a letterbox would. Defaults
	# false so every scene struktured has already heard is unchanged.
	# When it IS true we skip the snapshot too, so the restore below correctly
	# no-ops: nothing was faded, so nothing needs putting back.
	if _should_fade_music_for(data):
		_pre_cutscene_music = _world_bed_snapshot()
		SoundManager.fade_out_music(0.3)
		await get_tree().create_timer(0.3).timeout
	elif _keeps_the_place(data):
		_pre_cutscene_music = _world_bed_snapshot()
	_take_the_owed_bed(data)

	cutscene_started.emit(cutscene_id)

	# Block player input
	_freeze_player()

	# Execute steps
	var steps = data.get("steps", [])
	var step_index := 0
	for step in steps:
		if _skipping or _aborted:
			break
		await _execute_step(step)
		step_index += 1

	# When skipped, still apply remaining side effects (flags, items, the branch that would have run) so the scene cannot replay without its rewards.
	if _skipping and not _aborted:
		_apply_remaining_set_flag_steps(steps, step_index)

	# Cleanup
	await _end_cutscene()


func play_cutscene_from_data(cutscene_id: String, data: Dictionary, replay: bool = false) -> void:
	"""Play a cutscene from an in-memory dictionary (no file load)."""
	if _active:
		push_warning("CutsceneDirector: refused '%s' — '%s' is already playing" % [cutscene_id, _cutscene_id])
		return
	_replay = replay
	_music_stopped_by_step = false
	_skip_hint_left = SKIP_HINT_SEC
	_back_again_left = 0.0
	_cutscene_id = cutscene_id
	_music_after_area = str(data.get("music_after", ""))
	_active = true
	_skipping = false
	_fast_forward = false
	_skip_hold_time = 0.0
	if _skip_label:
		_skip_label.text = skip_prompt_text()  # re-resolved per scene: a pad plugged in after boot changes the answer
	_current_world = data.get("world", 0)
	_people_of_world = _whose_names(data)
	visible = true
	TutorialHints.hold_for(self)

	# Same staged-mode gate as play_cutscene — keep the two entry points in sync.
	_pop = str(data.get("presentation", "")) == PartyPop.PRESENTATION and not _replay  # a replay has no live map under it — plain dialogue over a backdrop
	_staged = (str(data.get("presentation", "")) == "staged" or _pop) and not _replay  # a replay has no authored stage under it — overlay
	if _pop:
		_begin_pop_staging()
	elif _staged:
		var cn = data.get("conscript_nearby", null)
		_conscript_spec = cn if cn is Dictionary else ({} if cn == null else {"radius": CONSCRIPT_RADIUS_DEFAULT})
		_flat_view = bool(data.get("flat_view", false))
		_begin_staging(_scene_spawns_party_puppet(data))
	elif _wants_live_backdrop(data) and _show_the_place():
		pass
	elif not _try_load_backdrop_image(data):
		await _capture_background()

	# Same entry fade as play_cutscene — keep the two entry points in sync.
	if _should_fade_music_for(data):
		_pre_cutscene_music = _world_bed_snapshot()
		SoundManager.fade_out_music(0.3)
		await get_tree().create_timer(0.3).timeout
	elif _keeps_the_place(data):
		_pre_cutscene_music = _world_bed_snapshot()
	_take_the_owed_bed(data)

	cutscene_started.emit(cutscene_id)
	_freeze_player()

	var steps = data.get("steps", [])
	var step_index := 0
	for step in steps:
		if _skipping or _aborted:
			break
		await _execute_step(step)
		step_index += 1

	# When skipped, still apply remaining side effects (flags, items, the branch that would have run) so the scene cannot replay without its rewards.
	# Delegate to the shared helper so this path matches play_cutscene's
	# behaviour byte-for-byte (the inline loop drifted from the helper).
	if _skipping and not _aborted:
		_apply_remaining_set_flag_steps(steps, step_index)

	await _end_cutscene()


## =====================
## STEP EXECUTION
## =====================

## The step before the running one and the running one, so a boss card knows whether its scene already scored it.
var _step_before: String = ""
var _step_now: String = ""
const BOSS_CARD_CUE := "boss_intro_stinger"


func _execute_step(step: Dictionary) -> void:
	var step_type = step.get("type", "")
	_step_before = _step_now
	_step_now = str(step_type)
	if _black_held_for_chain and not STEPS_THAT_SHOW_NOTHING.has(_step_now):
		_black_held_for_chain = false
		if _step_now != "fade_from_black" and _step_now != "fade_to_black":
			_effects_rect.visible = false
			_effects_rect.color = Color(0, 0, 0, 0)
	match step_type:
		"dialogue":
			await _step_dialogue(step)
		"narration":
			await _step_narration(step)
		"fade_to_black":
			await _step_fade_to_black(step)
		"fade_from_black":
			await _step_fade_from_black(step)
		"wait":
			await _step_wait(step)
		"letterbox_in":
			await _step_letterbox_in(step)
		"letterbox_out":
			await _step_letterbox_out(step)
		"screen_shake":
			await _step_screen_shake(step)
		"screen_flash":
			await _step_screen_flash(step)
		"play_music":
			_step_play_music(step)
		"resume_music":
			_step_resume_music(step)
		"stop_music":
			_step_stop_music(step)
		"play_sfx":
			_step_play_sfx(step)
		"set_flag":
			_step_set_flag(step)
		"grant_item":
			await _step_grant_item(step)
		"give_item":
			_step_give_item(step)
		"update_item":
			_step_update_item(step)
		"start_timer":
			_step_start_timer(step)
		"stop_timer":
			_step_stop_timer(step)
		"set_background":
			_step_set_background(step)
		"show_prop":
			_step_show_prop(step)
		"zoom_background":
			await _step_zoom_background(step)
		"show_figure":
			_step_show_figure(step)
			await _step_appear_prop(step)
		"move_figure":
			await _step_move_figure(step)
		"hide_prop":
			await _step_fade_prop(step)
			_step_hide_prop(step)
		"glimpse":
			await _step_glimpse(step)
		"branch":
			await _step_branch(step)
		"chapter_title":
			await _step_chapter_title(step)
		"boss_intro":
			await _step_boss_intro(step)
		"roll_credits":
			await _step_roll_credits(step)
		"choice":
			await _step_choice(step)
		"battle":
			await _step_battle(step)
		"spawn_actor":
			_step_spawn_actor(step)
			await _step_appear(step)
		"despawn_actor":
			await _step_fade_actor(step)
			_step_despawn_actor(step)
		"kneel":
			await _step_kneel(step)
		"change_clothes":
			await _step_change_clothes(step)
		"move_actor":
			await _step_move_actor(step)
		"face_actor":
			_step_face_actor(step)
		"emote":
			await _step_emote(step)
		"hop":
			await _step_hop(step)
		"say":
			await _step_say(step)
		"party_pop":
			await _step_party_pop(step)
		"nearby_face":
			_step_nearby_face(step)
		"nearby_scatter":
			await _step_nearby_scatter(step)
		"camera_focus":
			await _step_camera_focus(step)
		"camera_restore":
			await _step_camera_restore(step)
		"shake":
			await _step_shake(step)
		_:
			push_warning("CutsceneDirector: Unknown step type '%s'" % step_type)


## =====================
## STEP IMPLEMENTATIONS
## =====================

func _step_dialogue(step: Dictionary) -> void:
	"""Show dialogue lines with speakers and themes."""
	var lines = step.get("lines", [])
	if lines.is_empty():
		return

	var dialogue = _get_or_create_dialogue()
	dialogue.show_dialogue(lines)
	await dialogue.dialogue_finished


func _step_narration(step: Dictionary) -> void:
	"""Show narration text (no portrait, narrator theme)."""
	var text = step.get("text", "")
	var lines_array: Array = []

	if step.has("lines"):
		# Multiple narration lines
		for line_text in step.get("lines", []):
			lines_array.append({
				"speaker": "",
				"text": line_text,
				"theme": "narrator",
				"portrait": "narrator"
			})
	else:
		# Single narration
		lines_array.append({
			"speaker": "",
			"text": text,
			"theme": "narrator",
			"portrait": "narrator"
		})

	var dialogue = _get_or_create_dialogue()
	dialogue.show_dialogue(lines_array)
	await dialogue.dialogue_finished


## Tick 331: handle "choice" step type. Pre-fix the type was used by
## world6_orrery.json but had no handler — every play hit the unknown-
## step-type push_warning and silently skipped the prompt, never setting
## any response flag. Implementation:
##   1. Show the prompt as a single narration line so the player has
##      context (mirrors how dialogue → choice flows in classic JRPGs).
##   2. Hand the option strings to DialogueChoiceMenu and await.
##   3. Find the matched option by text and set its declared flag in
##      GameState.game_constants.
## When _skipping is true (player held the skip button) we still set
## the FIRST option's flag so the cutscene state machine doesn't get
## stuck waiting for a response that never arrives, matching the
## skip-resilient pattern used elsewhere in the director.
## A gallery replay shows the prompt and stops there: the answer would be
## discarded, so demanding one is a modal the scene cannot use.
func _step_choice(step: Dictionary) -> void:
	var prompt: String = str(step.get("prompt", ""))
	var options: Array = step.get("options", [])
	if options.is_empty():
		push_warning("CutsceneDirector._step_choice: 'options' array empty — choice has nothing to present, skipping")
		return

	# Show the prompt as narration first (skipped if empty). Leave it on
	# screen under the menu so the player can still read the last words.
	var dialogue = null
	if prompt != "":
		var narration_line: Dictionary = {
			"speaker": "",
			"text": prompt,
			"theme": "narrator",
			"portrait": "narrator",
		}
		dialogue = _get_or_create_dialogue()
		var hold_line: bool = not _replay and not _skipping
		dialogue.show_dialogue([narration_line], hold_line)
		await dialogue.dialogue_finished

	# A replay keeps the prompt and drops the menu — _set_choice_flag discards the pick, and the menu refuses B.
	if _replay:
		if dialogue and is_instance_valid(dialogue) and dialogue.has_method("dismiss_held_line"):
			dialogue.dismiss_held_line()
		return

	# Build the choice text list alongside the options that own those texts — an option with no text cannot be the answer.
	var presented := _presented_options(options)
	var choice_texts: Array[String] = []
	for opt in presented:
		choice_texts.append(str(opt.get("text", "")))
	if choice_texts.is_empty():
		push_warning("CutsceneDirector._step_choice: no valid option texts after filtering — skipping")
		if dialogue and is_instance_valid(dialogue) and dialogue.has_method("dismiss_held_line"):
			dialogue.dismiss_held_line()
		return

	# Skip path: answer among the options the player WOULD have been shown, never one filtered out.
	if _skipping:
		_set_choice_flag(skip_answer(presented))
		if dialogue and is_instance_valid(dialogue) and dialogue.has_method("dismiss_held_line"):
			dialogue.dismiss_held_line()
		return

	# Present the menu and await selection.
	var DialogueChoiceMenuScript = load("res://src/llm/DialogueChoiceMenu.gd")
	if DialogueChoiceMenuScript == null:
		push_warning("CutsceneDirector._step_choice: DialogueChoiceMenu script unloadable — answering as a skip would and continuing")
		_set_choice_flag(skip_answer(presented))
		return
	var menu: Node = DialogueChoiceMenuScript.new()
	# Anchor to a CanvasLayer so it renders above the cutscene UI.
	var layer := CanvasLayer.new()
	layer.layer = 96  # Above CutsceneDirector layer (95).
	get_tree().root.add_child(layer)
	layer.add_child(menu)

	# A story choice cannot be backed out of: B used to cancel the menu and this fell through to option 1 with a cancel sound, silently answering for the player.
	if "cancellable" in menu:
		menu.cancellable = false
	_choice_menu = menu
	place_choice_menu.call_deferred(menu, dialogue)
	var result: String = await menu.present(choice_texts)
	_choice_menu = null
	layer.queue_free()
	if dialogue and is_instance_valid(dialogue) and dialogue.has_method("dismiss_held_line"):
		dialogue.dismiss_held_line()

	# Find the matched option. Empty (cancel) falls back to the first one shown.
	var matched: Dictionary = presented[0]
	if result != "":
		for opt in presented:
			if str(opt.get("text", "")) == result:
				matched = opt
				break
	_set_choice_flag(matched)


## Gap between a held prompt's last line and a choice menu moved below it.
const CHOICE_MENU_GAP := 8.0


## Where a choice menu's top goes so it does not cover the held prompt: its default unless that overlaps, then just under the text, kept on screen.
static func choice_menu_top(default_top: float, menu_h: float, prompt: Rect2, viewport_h: float) -> float:
	if prompt.size.y <= 0.0 or default_top + menu_h <= prompt.position.y or default_top >= prompt.end.y:
		return default_top
	return maxf(default_top, minf(prompt.end.y + CHOICE_MENU_GAP, viewport_h - CHOICE_MENU_GAP - menu_h))


## At 200% Text Size the held prompt's box reaches the menu's default top, and the menu was drawn over the line it answers.
static func place_choice_menu(menu: Node, dialogue: Node) -> void:
	if menu == null or not is_instance_valid(menu) or dialogue == null or not is_instance_valid(dialogue):
		return
	var panel = menu.get("_panel")
	if not (panel is Control) or not dialogue.has_method("held_text_rect"):
		return
	var p := panel as Control
	var vp_h: float = p.get_viewport_rect().size.y
	var text: Rect2 = dialogue.held_text_rect()
	var top: float = choice_menu_top(p.position.y, p.size.y, text, vp_h)
	if text.size.y > 0.0 and top < text.end.y and top + p.size.y > text.position.y and dialogue.has_method("lift_held_box"):
		dialogue.lift_held_box()  # no room under the text: the prompt goes to the top and the menu under it
		text = dialogue.held_text_rect()
		top = choice_menu_top(p.position.y, p.size.y, text, vp_h)
		if top < text.end.y and top + p.size.y > text.position.y and dialogue.has_method("step_aside"):
			dialogue.step_aside()  # both cannot be whole: the line was read whole before this menu came, so it goes rather than lose its last words
			top = p.position.y
	p.position.y = top


## Apply a choice option's flag to GameState.game_constants. Safe-noop
## when the option has no flag (the player picks a "do nothing" option)
## or when GameState isn't reachable (test environments).
##
## Tick 332: prefix flag name with "cutscene_flag_" to match
## _step_set_flag's convention (line ~627). Pre-fix tick 331 wrote
## the bare name — so a branch step reading `cutscene_flag_<flag>`
## (the format _step_branch uses at line ~1004) never saw the choice
## response. The whole "choice → set flag → branch on flag" loop
## was broken by a one-prefix naming gap.
func _set_choice_flag(option: Variant) -> void:
	if not (option is Dictionary):
		return
	var flag_name: String = str((option as Dictionary).get("flag", ""))
	if flag_name == "" or _replay:  # a replayed choice must not overwrite the answer the player actually gave
		return
	var gs: Node = get_tree().root.get_node_or_null("GameState") if is_inside_tree() else null
	if gs == null or not ("game_constants" in gs):
		push_warning("CutsceneDirector._set_choice_flag: GameState unreachable — flag '%s' not persisted" % flag_name)
		return
	gs.game_constants["cutscene_flag_" + flag_name] = true
	# Tick 333: mirror to story_flags too (see _step_set_flag for
	# rationale — QuestLog and other bare-flag consumers don't fall
	# back to game_constants).
	if gs.has_method("set_story_flag"):
		gs.set_story_flag(flag_name, true)


func _step_fade_to_black(step: Dictionary) -> void:
	var duration = step.get("duration", 0.5)
	if _skipping:
		_effects_rect.visible = true
		_effects_rect.color = Color(0, 0, 0, 1)
		return

	if not (_effects_rect.visible and _effects_rect.color.a >= 0.99):  # already black (a held curtain): fading from clear would flash the map
		_effects_rect.color = Color(0, 0, 0, 0)
	_effects_rect.visible = true
	var tween = create_tween()
	tween.tween_property(_effects_rect, "color", Color(0, 0, 0, 1), duration)
	await _await_tween_hold(tween)
	_effects_rect.color = Color(0, 0, 0, 1)


func _step_fade_from_black(step: Dictionary) -> void:
	var duration = step.get("duration", 0.5)
	if _skipping:
		_effects_rect.color = Color(0, 0, 0, 0)
		_effects_rect.visible = false
		return

	_effects_rect.visible = true
	_effects_rect.color = Color(0, 0, 0, 1)
	var tween = create_tween()
	tween.tween_property(_effects_rect, "color", Color(0, 0, 0, 0), duration)
	await _await_tween_hold(tween)
	_effects_rect.color = Color(0, 0, 0, 0)
	_effects_rect.visible = false


## Held confirm runs the scene's holds this many times faster — the same hold that fast-forwards the dialogue box, so "hold A" means one thing across a scene.
const FAST_FORWARD_RATE: float = 4.0
## A beat counts at most this much of one frame, so a load hitch cannot end a pause or a speech bubble on its first tick.
const MAX_BEAT_STEP_SEC: float = 0.25
const STRIDE_HOP: float = 14.0  # pixels of the figure's own art


static func beat_step(delta: float) -> float:
	return minf(delta, MAX_BEAT_STEP_SEC)



## A tween-driven hold with the same contract as _sleep: a skip cuts it the same frame (caller snaps the end state), a held confirm runs it FAST_FORWARD_RATE faster. The fades, flash and shakes were the last holds that ignored both.
func _await_tween_hold(tween: Tween) -> void:
	while not _skipping and is_instance_valid(tween) and tween.is_valid() and tween.is_running():
		tween.set_speed_scale(FAST_FORWARD_RATE if Input.is_action_pressed("ui_accept") else 1.0)
		await get_tree().process_frame
	if is_instance_valid(tween) and tween.is_valid():
		tween.kill()


## A hold that a skip cuts short: holding B for 1.5s and then sitting through the rest of a wait read as an ignored press.
## `on_tick` receives the rate this frame, for holds whose SUBJECT also has to hurry — a scatter's
## walkers, say. It rides the same rate the hold advances at, so the two cannot come apart.
func _sleep(duration: float, on_tick: Callable = Callable()) -> void:
	if duration <= 0.0 or _skipping:
		return
	var elapsed := 0.0
	while not _skipping and elapsed < duration:
		await get_tree().process_frame
		var rate: float = FAST_FORWARD_RATE if Input.is_action_pressed("ui_accept") else 1.0
		if on_tick.is_valid():
			on_tick.call(rate)
		elapsed += beat_step(get_process_delta_time()) * rate


func _step_wait(step: Dictionary) -> void:
	var duration = step.get("duration", 1.0)
	if _skipping:
		return
	await _sleep(duration)


func _step_letterbox_in(step: Dictionary) -> void:
	var duration = step.get("duration", LETTERBOX_ANIM_DURATION)
	if _skipping:
		_apply_letterbox(true)
		return

	var screen_size = get_viewport().get_visible_rect().size
	var tween = create_tween().set_parallel(true)
	_apply_letterbox_ease(tween, step)
	tween.tween_property(_letterbox_top, "position:y", 0.0, duration)
	tween.tween_property(_letterbox_bottom, "position:y", screen_size.y - LETTERBOX_HEIGHT, duration)
	await _await_tween_hold(tween)
	_apply_letterbox(true)


func _step_letterbox_out(step: Dictionary) -> void:
	var duration = step.get("duration", LETTERBOX_ANIM_DURATION)
	if _skipping:
		_apply_letterbox(false)
		return

	var screen_size = get_viewport().get_visible_rect().size
	var tween = create_tween().set_parallel(true)
	_apply_letterbox_ease(tween, step)
	tween.tween_property(_letterbox_top, "position:y", float(-LETTERBOX_HEIGHT), duration)
	tween.tween_property(_letterbox_bottom, "position:y", screen_size.y, duration)
	await _await_tween_hold(tween)
	_apply_letterbox(false)


## Cinematic letterbox slide — SINE ease-in-out default matches PR #158 camera easing so pan + bars feel like one unified move. Optional `ease`/`trans` fields per the same schema as camera_focus.
func _apply_letterbox_ease(tween: Tween, step: Dictionary) -> void:
	var trans_name: String = str(step.get("trans", "sine")).to_lower()
	var ease_name: String = str(step.get("ease", "in_out")).to_lower()
	var trans_type: int = Tween.TRANS_SINE
	match trans_name:
		"linear": trans_type = Tween.TRANS_LINEAR
		"quad": trans_type = Tween.TRANS_QUAD
		"cubic": trans_type = Tween.TRANS_CUBIC
		_: trans_type = Tween.TRANS_SINE
	var ease_type: int = Tween.EASE_IN_OUT
	match ease_name:
		"in": ease_type = Tween.EASE_IN
		"out": ease_type = Tween.EASE_OUT
		"linear": ease_type = Tween.EASE_IN_OUT  # trans=linear renders as flat regardless
		_: ease_type = Tween.EASE_IN_OUT
	tween.set_trans(trans_type).set_ease(ease_type)


func _step_screen_shake(step: Dictionary) -> void:
	var duration = step.get("duration", 0.3)
	var intensity = step.get("intensity", 4.0)
	if _skipping:
		return
	# Settings gate - skip entirely if user disabled screen shake
	if GameState and "screen_shake_enabled" in GameState and not GameState.screen_shake_enabled:
		return

	var camera = get_viewport().get_camera_2d()
	# Overlay scenes paint an opaque backdrop INSIDE this layer, which ignores the camera — shaking the camera there moves something the player cannot see (49 of 50 authored shakes). Shake the layer itself.
	if not _staged or camera == null:
		await _shake_layer(duration, intensity)
		return

	# st = [jitter-free base, current jitter]: another writer's move folds into the base; base + jitter is exact, so no drift.
	var st := [camera.offset, Vector2.ZERO]
	var apply := func(j: Vector2) -> void:
		if is_instance_valid(camera):
			st[0] += camera.offset - (st[0] + st[1])
			camera.offset = st[0] + j
		st[1] = j
	var shake_tween = create_tween()
	var steps_count = int(duration / 0.05)
	var last := Vector2.ZERO
	for i in range(steps_count):
		var j := Vector2(randf_range(-intensity, intensity), randf_range(-intensity, intensity))
		shake_tween.tween_method(apply, last, j, 0.05)
		last = j
	shake_tween.tween_method(apply, last, Vector2.ZERO, 0.05)
	await _await_tween_hold(shake_tween)
	if is_instance_valid(camera):
		camera.offset = st[0] + (camera.offset - (st[0] + st[1]))
	st[1] = Vector2.ZERO


## Jitters this CanvasLayer's offset — backdrop, vignette and letterbox all ride it; the dialogue layer (96) stays readable.
func _shake_layer(duration: float, intensity: float) -> void:
	var shake_tween = create_tween()
	var steps_count = maxi(1, int(duration / 0.05))
	for i in range(steps_count):
		var jitter = Vector2(randf_range(-intensity, intensity), randf_range(-intensity, intensity))
		shake_tween.tween_property(self, "offset", jitter, 0.05)
	shake_tween.tween_property(self, "offset", Vector2.ZERO, 0.05)
	await _await_tween_hold(shake_tween)
	offset = Vector2.ZERO


## The player's Reduce Flashes setting, read the way battle's EffectSystem reads it.
static func flashes_reduced() -> bool:
	return GameState != null and ("reduce_flashes" in GameState) and bool(GameState.reduce_flashes)


func _step_screen_flash(step: Dictionary) -> void:
	var duration = step.get("duration", 0.15)
	var color = Color.WHITE
	if step.has("color"):
		color = Color(step["color"])
	if _skipping or flashes_reduced():
		return  # Reduce Flashes: a full-screen colour flash is exactly what the setting promises to remove

	_effects_rect.visible = true
	_effects_rect.color = color
	var tween = create_tween()
	tween.tween_property(_effects_rect, "color:a", 0.0, duration)
	await _await_tween_hold(tween)
	_effects_rect.color.a = 0.0
	_effects_rect.visible = false


## Should this scene fade the map's music out before it starts?
##
## Extracted from play_cutscene so it can be DRIVEN by a test. The guard that
## covered `keep_music` pinned the source string `data.get("keep_music"` —
## which survives a refactor that reads the field and ignores it, leaving the
## ambient beat back in dead air with every test green (verified by mutation,
## 2026-07-29). @cowir-ai's class: a pin on the code's spelling where the
## claim is about its behaviour.
## The bed to put back when this scene ends — the WORLD's, never another cutscene's. A chained scene
## opens with the previous scene's theme still playing; restoring that drops a cutscene cue onto the
## map the player walks out into (measured on the W1 ending: Mordaine's dissolution theme over Castle
## Harmonia). Empty means "this scene owes the world nothing", which leaves its authored ending intact.
## Fade the scene's own track out, then start the area bed — unless something else took the music meanwhile (the player left, a battle began).
func _crossfade_to_area_after(area: String, fade_sec: float = 1.5) -> void:
	if not SoundManager or not SoundManager.has_method("play_area_music"):
		return
	if not SoundManager._music_playing:
		SoundManager.play_area_music(area)
		return
	var fading_track: String = str(SoundManager._current_music)
	SoundManager.fade_out_music(fade_sec)
	await get_tree().create_timer(fade_sec + 0.05).timeout
	if _active:
		return  # another scene started; it owns the music now
	if SoundManager._current_area != "" or (SoundManager._music_playing and str(SoundManager._current_music) != fading_track):
		return
	SoundManager.play_area_music(area)


func _world_bed_snapshot() -> Dictionary:
	if not SoundManager or not SoundManager.has_method("capture_music_state"):
		return {}
	var snapshot: Dictionary = SoundManager.capture_music_state()
	if not bool(snapshot.get("playing", false)) and not _armed_bed().is_empty():
		snapshot = _armed_bed()
	if _own_music_track != "" and str(snapshot.get("track", "")) == _own_music_track:
		return {}
	return snapshot


## A map that just loaded has asked for its bed and not started it yet. A scene GameLoop starts in that frame (every Warden farewell) must still owe it back.
func _armed_bed() -> Dictionary:
	if SoundManager and SoundManager.has_method("armed_area_state"):
		return SoundManager.armed_area_state()
	return {}


## A scene that plays as it happens speaks as the world underfoot, unless it says otherwise. The Theater plays one long after, from any world, so there the scene's own world decides.
func _whose_names(data: Dictionary) -> int:
	return int(data.get("people_of_world", data.get("world", -1) if _replay else -1))


func _take_the_owed_bed(data: Dictionary) -> void:
	_music_carries_on = bool(data.get("music_carries_on", false)) and not _replay
	if not _bed_owed_by_the_next.is_empty():
		_pre_cutscene_music = _bed_owed_by_the_next
		_bed_owed_by_the_next = {}


## `place_music`: people standing in a real place keep its song under them. Unlike keep_music the bed is remembered, so a scene that stops it, or fights a duel, can give it back.
func _keeps_the_place(data: Dictionary) -> bool:
	return bool(data.get("place_music", false)) and not _replay and SoundManager != null


func _should_fade_music_for(data: Dictionary) -> bool:
	if _keeps_the_place(data):
		return false
	# A pop is an aside on the live map: the bed keeps playing unless the scene opts in with keep_music:false.
	if str(data.get("presentation", "")) == PartyPop.PRESENTATION and not data.has("keep_music"):
		return false
	if not SoundManager or (not SoundManager._music_playing and _armed_bed().is_empty()):
		return false
	if _scene_only_names_the_playing_bed(data):
		return false
	## The gallery never puts its bed back, so a replay that names its own track keeps the snapshot even when the scene keeps the world's.
	if _replay and _names_a_track(data):
		return true
	return not bool(data.get("keep_music", false))


func _names_a_track(data: Dictionary) -> bool:
	var steps: Array = []
	_collect_steps(data.get("steps", []), steps)
	for step in steps:
		if str(step.get("type", "")) == "play_music":
			return true
	return false


## world1_chapter3 asks for dungeon_medieval on cave entry while the cave bed already plays it: fading, replaying and restoring started it three times.
func _scene_only_names_the_playing_bed(data: Dictionary) -> bool:
	if not SoundManager or not SoundManager.has_method("is_playing_track"):
		return false
	var named: int = 0
	var steps: Array = []
	_collect_steps(data.get("steps", []), steps)
	for step in steps:
		var t: String = str(step.get("type", ""))
		if t == "stop_music" or t == "battle":
			return false
		if t == "play_music":
			if not SoundManager.is_playing_track(str(step.get("track", ""))):
				return false
			named += 1
	return named > 0


## Every step dictionary at any depth, so a battle or stop_music nested in a branch or choice still counts.
func _collect_steps(node: Variant, out: Array) -> void:
	if node is Array:
		for v in node:
			_collect_steps(v, out)
	elif node is Dictionary:
		if node.has("type"):
			out.append(node)
		for v in node.values():
			_collect_steps(v, out)


func _step_play_music(step: Dictionary) -> void:
	var track = str(step.get("track", ""))
	if track == "" or not SoundManager:
		return
	# The bed is already this file and nothing faded it, so replaying would only restart it from the top.
	if _pre_cutscene_music.is_empty() and not _music_stopped_by_step and SoundManager.has_method("is_playing_track") and SoundManager.is_playing_track(track):
		return
	# An unresolvable id is NOT a no-op: play_music crossfades the current
	# track out, then warns and plays nothing, leaving the scene in silence.
	# Keeping the map's music is the better failure — pinned by regression.
	if SoundManager.has_method("has_music_track") and not SoundManager.has_music_track(track):
		# The entry fade already took the world's bed, so "keeping current music" means handing it back (as the not-in-build arm below does), not leaving the scene in dead air. A cue wired ahead of its asset (theme_snary before the manifest fold) lands here.
		if not _music_stopped_by_step and not _pre_cutscene_music.is_empty() and SoundManager.has_method("restore_music_state"):
			push_warning("[cutscene] unknown music track '%s' — restoring the world's bed the entry fade took" % track)
			SoundManager.restore_music_state(_pre_cutscene_music)
		else:
			push_warning("[cutscene] unknown music track '%s' — keeping current music" % track)
		return
	# Web: the manifest lists the id but the preset dropped the OGG (21 authored cues, 2026-09-11). play_music would crossfade the bed out and then play nothing.
	if not _cue_is_available(track):
		if not _music_stopped_by_step and not _pre_cutscene_music.is_empty() and SoundManager.has_method("restore_music_state"):
			push_warning("[cutscene] music '%s' is not in this build — restoring the world's bed the entry fade took" % track)
			SoundManager.restore_music_state(_pre_cutscene_music)
		else:
			push_warning("[cutscene] music '%s' is not in this build — the scene stays as it is" % track)
		return
	SoundManager.play_music(track)
	_own_music_track = track


## Seam: will play_music(track) make sound in THIS build? Overridable so a test can stand in for a web export.
func _cue_is_available(track: String) -> bool:
	if SoundManager and SoundManager.has_method("music_is_available"):
		return SoundManager.music_is_available(track)
	return true


func _step_stop_music(_step: Dictionary) -> void:
	_music_stopped_by_step = true
	_own_music_track = ""
	if SoundManager:
		if SoundManager.has_method("drop_armed_area_bed"):
			SoundManager.drop_armed_area_bed()  # a duel hands back a rebuilt map whose bed is armed
		# Same length as the entry fade: a mid-scene stop_music was a click.
		SoundManager.fade_out_music(0.3)


## {"type":"resume_music","fade":2.5}: the place's own song, as it was when the scene began, comes back slowly after a silence.
func _step_resume_music(step: Dictionary) -> void:
	if _pre_cutscene_music.is_empty() or not SoundManager or _replay:
		return
	SoundManager.enter_slowly(float(step.get("fade", 2.0)))
	SoundManager.restore_music_state(_pre_cutscene_music)
	_music_stopped_by_step = false


func _step_play_sfx(step: Dictionary) -> void:
	## Its OWN voice, not play_ui: _advance_dialogue plays menu_select on the UI player on EVERY press,
	## so a cue authored here died on the player's next line turn. 18 of our 44 cues exceed 1s.
	var sfx = step.get("sfx", "")
	if sfx != "" and SoundManager:
		SoundManager.play_cutscene_sfx(sfx)


func _step_set_flag(step: Dictionary) -> void:
	var flag = step.get("flag", "")
	var value = step.get("value", true)
	if _replay:
		return
	if flag != "":
		# Store cutscene flags in game_constants for now
		if GameState:
			GameState.game_constants["cutscene_flag_" + flag] = value
			# Tick 333: also mirror to story_flags so QuestLog (reads
			# get_story_flag, no game_constants fallback) and other
			# bare-flag consumers see the value. Pre-fix a cutscene
			# set_flag step that flipped a quest objective flag (e.g.
			# "talked_to_theron") never updated story_flags — QuestLog
			# kept showing the objective as incomplete even after the
			# Theron dialogue played. Mirrors the helper at GameLoop
			# ._set_cutscene_flag_and_mirror that's used for the
			# completion-flag write at cutscene_finished.
			if GameState.has_method("set_story_flag"):
				GameState.set_story_flag(flag, bool(value))
			# Party reacts when the card is more than half full (event chat)
			if flag == "fool_card_marks" and int(value) >= 3 and PartyChatSystem:
				PartyChatSystem.fire_event_flag("event_flag_fool_marks_three")
			# Orrery finale gate: marks are int-valued (story_flags mirror is bool-coerced) so the five-marks boolean must be emitted where the value lands
			if flag == "fool_card_marks" and int(value) >= 5:
				GameState.set_story_flag("quest_wiring_fool_card_five_marks")
				var qs = get_node_or_null("/root/QuestSystem")
				if qs and qs.has_method("notify_flag"):
					qs.notify_flag("quest_wiring_fool_card_five_marks")


## Inventory half of grant_item. The reveal is a pause, and a skip exists to leave that pause behind — the item still has to land.
func _commit_skipped_grant(step: Dictionary) -> void:
	var item_id: String = str(step.get("item", ""))
	if item_id == "":
		push_warning("CutsceneDirector grant_item: missing 'item' field")
		return
	if _replay:
		return
	var quantity: int = int(step.get("quantity", 1))
	if _add_item_to_party_leader(item_id, quantity):
		_remember_given(item_id, quantity, str(step.get("name", "")))


func _step_grant_item(step: Dictionary) -> void:
	## Key/META item grant. Adds to inventory AND shows the gold-bordered
	## KeyItemPopup with name + description, then awaits dismiss so the
	## cutscene pauses on the reveal. Skipping the cutscene still adds
	## the item but skips the popup (player explicitly asked to skip).
	## Pre-fix this step was silently dropped — 9+ cutscene JSONs award
	## items via grant_item but the dispatch lacked the case, so the
	## player saw the "Take this fragment" dialogue and ended up with
	## nothing in their inventory.
	var item_id: String = str(step.get("item", ""))
	if item_id == "":
		push_warning("CutsceneDirector grant_item: missing 'item' field")
		return
	var quantity: int = int(step.get("quantity", 1))
	if not _replay:  # a replay shows the reveal, it does not grant the item again
		if _add_item_to_party_leader(item_id, quantity) and _skipping:
			_remember_given(item_id, quantity, str(step.get("name", "")))
	if _skipping:
		return
	var popup_data = {
		"item_id": item_id,  # the emblem fallback keys on the item's category
		"name": str(step.get("name", item_id)),
		"description": str(step.get("description", "")),
		"sprite_path": str(step.get("sprite_path", "")),
	}
	var popup = KeyItemPopup.show_item(self, popup_data)
	if popup:
		_key_item_popup = popup
		await _await_popup_dismissed(popup)
		_key_item_popup = null


## Polled, not `await popup.dismissed`: a skip dismisses the reveal (see _trigger_skip) and a freed popup must release the step, never hang it.
func _await_popup_dismissed(popup: Node) -> void:
	var done := [false]
	popup.dismissed.connect(func() -> void: done[0] = true, CONNECT_ONE_SHOT)
	while not done[0] and is_instance_valid(popup):
		await get_tree().process_frame


func _step_give_item(step: Dictionary) -> void:
	## Silent item grant — used for ordinary consumables/items within a
	## cutscene. The cutscene script provides surrounding narrative context
	## so nothing pops up in the scene; _say_what_was_given names it once it is over.
	## Pre-fix, like grant_item, this step was silently dropped — items
	## from cutscenes (e.g. world1_orrery's fool_card + luck_charm_minor)
	## never reached the player's inventory.
	var item_id: String = str(step.get("item", ""))
	if item_id == "":
		push_warning("CutsceneDirector give_item: missing 'item' field")
		return
	var quantity: int = int(step.get("quantity", 1))
	if _replay:
		return
	if _add_item_to_party_leader(item_id, quantity):
		_remember_given(item_id, quantity)


## A key item's own reveal says its name; one whose scene was skipped never had a reveal, so it is kept here too.
func _remember_given(item_id: String, quantity: int, reveal_name: String = "") -> void:
	# Skipping also skips the popup's "In your bag" line. Use the name the player can look up.
	var called := str(ItemSystem.get_item(item_id).get("name", "")) if ItemSystem else ""
	if called == "":
		called = reveal_name
	if called != "":
		_handed_over.append(called if quantity == 1 else "%s x%d" % [called, quantity])


## Once the scene is over and nothing chained: what came into the bag on the way. In the scene it would talk over the story; unsaid, nobody knew they had it.
func _say_what_was_given() -> void:
	if _active or _handed_over.is_empty() or not is_inside_tree():
		return
	Toast.show(get_parent(), "Received: %s" % ", ".join(_handed_over), Toast.SUCCESS_COLOR, 3.5)
	if SoundManager:
		SoundManager.play_pickup("item_obtain")
	_handed_over.clear()


func _step_start_timer(step: Dictionary) -> void:
	## Show a HUD countdown timer in the upper-right corner. cowir-story
	## spec: atmospheric only — never a fail state. Display ticks down in
	## real-time during the surrounding dialogue but the cutscene's
	## stop_timer step always lands well before the countdown reaches 0.
	## If somehow the timer DOES reach 0 (cutscene authoring error) the
	## display freezes at 0:00; no game-over fires.
	var duration: float = float(step.get("duration", 60))
	var flag: String = str(step.get("flag", ""))
	if duration <= 0:
		push_warning("CutsceneDirector start_timer: non-positive duration %s" % duration)
		return
	_timer_remaining = duration
	_timer_flag = flag
	_build_timer_hud()
	# Record `active` state in game_constants so other systems can probe
	# whether a cutscene timer is currently running. Only meaningful when
	# flag is non-empty (W4 orrery uses `world4_orrery_timer`).
	if flag != "" and GameState:
		GameState.game_constants["timer_active_" + flag] = true


func _step_stop_timer(step: Dictionary) -> void:
	## Clear the HUD timer. Idempotent — safe to call when no timer is
	## active. Pairs with start_timer's flag bookkeeping if the step
	## supplies one (matches the flag from the matching start_timer).
	var flag: String = str(step.get("flag", ""))
	_clear_timer_hud()
	if flag != "" and GameState:
		GameState.game_constants["timer_active_" + flag] = false


func _build_timer_hud() -> void:
	## Renders the timer in the upper-right at large monospace font with
	## the same warm amber as the gold/EXP UI for visual consistency
	## (timer = "resource ticking down" feels in the same family).
	if _timer_label and is_instance_valid(_timer_label):
		_timer_label.queue_free()
	_timer_label = Label.new()
	_timer_label.name = "CutsceneTimerHUD"
	_timer_label.text = _format_timer_text(_timer_remaining)
	_timer_label.add_theme_font_size_override("font_size", TextScale.scaled(22))
	_timer_label.add_theme_color_override("font_color", Color(0.95, 0.85, 0.45))
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var vp_size := Vector2(1280, 720)
	var vp := get_viewport()
	if vp:
		vp_size = vp.get_visible_rect().size
		if vp_size.x <= 0:
			vp_size = Vector2(1280, 720)
	var tr: Rect2 = timer_rect(TextScale.scaled(22), 22, _timer_label.text, vp_size.x, 100.0, 28.0, 20.0)
	_timer_label.position = tr.position
	_timer_label.size = tr.size
	add_child(_timer_label)


func _clear_timer_hud() -> void:
	if _timer_label and is_instance_valid(_timer_label):
		_timer_label.queue_free()
	_timer_label = null
	_timer_remaining = 0.0
	# The flag start_timer wrote is SAVED state — game_constants round-trips through the save file —
	# so the teardown has to clear it, not just the HUD. A skipped or aborted scene reached here via
	# _end_cutscene and left `timer_active_<flag>` true with nothing but a future stop_timer step able
	# to put it back, and the W4 orrery is the only scene that has one.
	if _timer_flag != "" and GameState:
		GameState.game_constants["timer_active_" + _timer_flag] = false
	_timer_flag = ""


func _format_timer_text(secs: float) -> String:
	## "M:SS" — leading zero on the seconds, no leading zero on minutes.
	## Matches the corner-clock convention from classic JRPG timer
	## moments (FFVII's bomb timer in Mako Reactor, etc.).
	var s: int = int(maxf(0.0, secs))
	var minutes: int = s / 60
	var seconds: int = s % 60
	return "%d:%02d" % [minutes, seconds]


func _step_update_item(step: Dictionary) -> void:
	## Transforms an item ID in the player's inventory — used by world1_
	## orrery to convert "fool_card" → "wild_card" mid-cutscene as the
	## narrative reveals what the card was actually for. Walks all party
	## members so the swap finds the item even if it ended up on a non-
	## leader (TreasureChest puts items on leader, but ItemsMenu can move
	## them around). Removes old item, adds same quantity of new item.
	## Pre-fix, like grant_item/give_item, this step was silently dropped.
	var old_id: String = str(step.get("item", ""))
	var new_id: String = str(step.get("new_id", ""))
	if _replay:
		return
	if old_id == "" or new_id == "":
		push_warning("CutsceneDirector update_item: missing 'item' or 'new_id' field")
		return
	var game_loop = get_tree().root.get_node_or_null("GameLoop")
	if game_loop == null or not "party" in game_loop:
		return
	for member in game_loop.party:
		if member == null or not member.has_method("get_item_count"):
			continue
		var qty: int = member.get_item_count(old_id)
		if qty <= 0:
			continue
		# Tick 191: guard add_item on remove_item success — pre-fix a failed remove still ran add, producing duplication (player keeps old AND gets new).
		if not member.has_method("remove_item") or not member.has_method("add_item"):
			push_warning("CutsceneDirector update_item: party member '%s' missing remove_item/add_item — swap skipped" % member.combatant_name)
			return
		if not member.remove_item(old_id, qty):
			push_warning("CutsceneDirector update_item: remove_item('%s', %d) failed on %s — swap aborted, no duplication" % [old_id, qty, member.combatant_name])
			return
		member.add_item(new_id, qty)
		return  # First match wins — don't double-swap if item exists in multiple members
	# Not found anywhere — log so a malformed cutscene script doesn't
	# silently fail to transform.
	push_warning("CutsceneDirector update_item: no party member has item '%s' to swap" % old_id)


## True when it went into a bag.
func _add_item_to_party_leader(item_id: String, quantity: int) -> bool:
	## Mirrors TreasureChest's convention of routing item adds through the
	## party leader's inventory. ItemsMenu aggregates inventory across
	## all members for display, so leader-only storage is fine. Guards
	## absent GameLoop / empty party so test contexts that boot without
	## the full graph don't crash.
	##
	## Also surfaces a runtime push_warning when ItemSystem doesn't know
	## about the item ID — pre-fix the item ID would silently land in
	## inventory as a ghost entry (no name, no description, can't be
	## used), which is the same silent-failure class as the dispatch
	## drop the grant_item/give_item handlers were meant to fix. With
	## the warning, devs see the orphan loud at runtime; the regression
	## test (test_cutscene_grant_give_item_orphans) catches new orphans
	## at test time before they reach the player.
	var data: Dictionary = {}
	if ItemSystem and ItemSystem.has_method("get_item"):
		data = ItemSystem.get_item(item_id)
		if data.is_empty():
			push_warning("CutsceneDirector: item '%s' not defined in items.json — will be a ghost inventory entry" % item_id)
	var game_loop = get_tree().root.get_node_or_null("GameLoop")
	if game_loop and "party" in game_loop and game_loop.party.size() > 0:
		# Both Oak Street scenes give this sweater. A second copy must not enter the bag. Other key items still stack.
		if item_id == "enchanted_sweater" and not data.is_empty() and int(data.get("category", -1)) == ItemSystem.ItemCategory.META and ItemSystem.has_method("party_item_count") and ItemSystem.party_item_count(game_loop.party, item_id) > 0:
			return false
		var leader = game_loop.party[0]
		if leader and leader.has_method("add_item"):
			leader.add_item(item_id, quantity)
			return true
	return false


## =====================
## STAGED SCENE DIRECTION (presentation:"staged")
## =====================

## The live Node2D the puppets act in. Null in headless/no-scene contexts —
## every staged step treats null as "resolve instantly" (spine-walker safety).
func _get_live_stage() -> Node2D:
	if MapSystem and MapSystem.current_map and is_instance_valid(MapSystem.current_map):
		return MapSystem.current_map
	var gl = get_tree().root.get_node_or_null("GameLoop")
	# is_instance_valid FIRST: `and` short-circuits left-to-right and `is` on a freed instance ABORTS the function, so a validity check to its right can never run. GameLoop.current_scene is queue_free'd then awaited (GameLoop:3479/3995/5407) and reassigned much later, so it holds a freed node for a real window.
	if gl and "current_scene" in gl and is_instance_valid(gl.current_scene) and gl.current_scene is Node2D:
		return gl.current_scene
	var cs = get_tree().current_scene
	if cs is Node2D:
		return cs
	return null


## is_instance_valid FIRST at both rungs: `and` short-circuits left-to-right and `is` on a freed instance ABORTS, and MapSystem.player is a stored ref never cleared when the exploration scene holding the player is freed.
func _get_live_player() -> Node2D:
	var p = get_tree().get_first_node_in_group("player")
	if is_instance_valid(p) and p is Node2D:
		return p
	if MapSystem and MapSystem.has_method("get_player"):
		var mp = MapSystem.get_player()
		if is_instance_valid(mp) and mp is Node2D:
			return mp
	return null


## True when the scene spawns a `kind: "party"` puppet, i.e. something takes the real player's place on stage.
func _scene_spawns_party_puppet(data: Dictionary) -> bool:
	return _steps_spawn_party(data.get("steps", []))


## Recurses branch sub-steps — a party spawn inside a branch case still represents the party.
func _steps_spawn_party(steps) -> bool:
	if not (steps is Array):
		return false
	for step in steps:
		if not (step is Dictionary):
			continue
		if str(step.get("type", "")) == "spawn_actor" and str(step.get("kind", "")) == "party":
			return true
		for case_steps in (step.get("cases", {}) as Dictionary).values():
			if _steps_spawn_party(case_steps):
				return true
		for key in ["if_true", "if_false"]:
			if _steps_spawn_party(step.get(key)):
				return true
	return false


## Staged entry: hide the real player + best-effort HUD so puppets own the frame.
## `hide_player` false keeps the live player on stage — see the call sites.
func _begin_staging(hide_player: bool = true) -> void:
	_actors.clear()
	_stage_hidden.clear()
	_stage_cam_base_offset = Vector2.INF
	var player := _get_live_player()
	if hide_player and player and player.visible:
		player.visible = false
		_stage_hidden.append(player)
	var stage := _get_live_stage()
	if stage == null:
		return
	_see_it_from_above(stage, true)
	_hide_field_hud(stage)
	# Live-playtest 2026-07-11 (msg 2388): ambient villagers/wanderers loitered inside the puppet blocking — puppets play EVERYONE, so hide live character NPCs (npc_name-bearing PROPS like BulletinBoard/TallyWall stay on stage).
	var live_npcs: Array = []
	for n in stage.find_children("*", "Area2D", true, false):
		if (n is OverworldNPC or n is WanderingNPC) and n.visible:
			n.visible = false
			_stage_hidden.append(n)
			live_npcs.append(n)
	_conscript_nearby_npcs(stage, live_npcs)


var _flat_view: bool = false
var _flat_stage: Node = null


## `flat_view`: a staged scene on a tilted overworld is seen from above, or its people are smeared across the ground.
func _see_it_from_above(stage: Node, on: bool) -> void:
	if on and not _flat_view:
		return
	if not is_instance_valid(stage) or not ("_mode7" in stage) or stage._mode7 == null:
		return
	stage._mode7.set_flat(on)
	_flat_stage = stage if on else null


func _hide_field_hud(stage: Node2D) -> void:
	for n in stage.find_children("*", "Area2D", true, false):
		if n is AreaTransition and n._indicator_label != null and is_instance_valid(n._indicator_label) and n._indicator_label.visible:
			n._indicator_label.visible = false  # "Exit" over somebody's farewell
			_stage_hidden.append(n._indicator_label)
	# Field-HUD widgets are Nodes wrapping a _canvas CanvasLayer (not CanvasItems) — resolve like GameLoop._set_field_hud_hidden or the hide silently no-ops.
	for prop in ["_minimap", "_threat_meter", "_quest_tracker", "_objective_arrow", "_border_indicator", "_danger_zone"]:
		if not (prop in stage):
			continue
		var w = stage.get(prop)
		if w == null or (w is Object and not is_instance_valid(w)):
			continue
		var target = null
		if w is CanvasItem or w is CanvasLayer:
			target = w
		elif w is Node and "_canvas" in w and w._canvas is CanvasLayer:
			target = w._canvas
		if target and is_instance_valid(target) and target.visible:
			target.visible = false
			_stage_hidden.append(target)


## Turn the in-radius hidden NPCs into background puppets instead of leaving the frame empty (struktured msg 2392). Each keeps its own look and position; authors drive them with nearby_face / nearby_scatter without knowing who is there.
func _conscript_nearby_npcs(stage: Node2D, live_npcs: Array) -> void:
	_conscripted.clear()
	if _conscript_spec.is_empty() or live_npcs.is_empty():
		return
	var origin := _conscript_origin()
	if origin == Vector2.INF:
		return
	var radius: float = float(_conscript_spec.get("radius", CONSCRIPT_RADIUS_DEFAULT))
	var limit: int = int(_conscript_spec.get("max", CONSCRIPT_MAX_DEFAULT))
	var in_range: Array = []
	for n in live_npcs:
		var d: float = n.global_position.distance_to(origin)
		if d <= radius:
			in_range.append({"npc": n, "dist": d})
	# Nearest-first so ids are deterministic across runs and saves.
	in_range.sort_custom(func(a, b): return a["dist"] < b["dist"])
	var idx := 0
	for entry in in_range:
		if idx >= limit:
			break
		idx += 1
		var npc = entry["npc"]
		var actor_id := "nearby_%d" % idx
		var spec := {"kind": "npc", "archetype": _conscript_archetype(npc), "facing": "down"}
		var actor := CutsceneActor.build(actor_id, spec)
		stage.add_child(actor)
		actor.global_position = npc.global_position
		_actors[actor_id] = actor
		_conscripted.append(actor_id)


## Where "nearby" is measured from: explicit `at`, else the live player (both shipped staged scenes materialize the party on the player).
func _conscript_origin() -> Vector2:
	var at = _conscript_spec.get("at", null)
	if at is Array and at.size() >= 2:
		return Vector2(float(at[0]), float(at[1]))
	var player := _get_live_player()
	return player.global_position if player else Vector2.INF


## Reuse the NPC's own archetype so the puppet looks like who it replaces; OverworldNPC resolves gendered/hash variants internally.
func _conscript_archetype(npc: Node) -> String:
	if npc.has_method("_resolve_archetype"):
		var a: String = str(npc._resolve_archetype())
		if a != "":
			return a
	if "sprite_archetype" in npc and str(npc.sprite_archetype) != "":
		return str(npc.sprite_archetype)
	return "young_man"


## Staged teardown: despawn puppets, restore hidden nodes + camera. Idempotent —
## _end_cutscene calls it unconditionally so skip/abort paths clean up too.
func _end_staging() -> void:
	for id in _actors:
		var a = _actors[id]
		if a and is_instance_valid(a):
			a.queue_free()
	_actors.clear()
	_last_speaker = ""
	for n in _stage_hidden:
		if n and is_instance_valid(n):
			n.visible = true
	_stage_hidden.clear()
	if _stage_cam_base_offset != Vector2.INF:
		var cam := get_viewport().get_camera_2d() if get_viewport() else null
		if cam:
			cam.offset = _stage_cam_base_offset
	_stage_cam_base_offset = Vector2.INF
	_see_it_from_above(_flat_stage, false)
	_conscripted.clear()
	_conscript_spec = {}
	_staged = false
	_pop = false


func _get_actor(id: String) -> CutsceneActor:
	var a = _actors.get(id)
	if a and is_instance_valid(a):
		return a
	return null


## The figure on the stage that a line's speaker belongs to: "Elder Theron" is the actor `elder`, "Villager at the Well" is `well_villager`. The id with the most words in the name wins, so a child's mother is not the child.
func _actor_who_says(speaker: String) -> CutsceneActor:
	var said: PackedStringArray = speaker.to_lower().replace("'s", "").split(" ", false)
	var best: CutsceneActor = null
	var most := 0
	for id in _actors:
		var words: PackedStringArray = str(id).trim_prefix("pop_").split("_", false)
		var all_in := words.size() > most
		for w in words:
			all_in = all_in and said.has(w)
		if all_in and _get_actor(str(id)) != null:
			best = _get_actor(str(id))
			most = words.size()
	return best


## Whoever starts to talk bobs once, and in a party pop the listeners turn to them. A boss keeps still.
func _on_line_shown(speaker: String) -> void:
	if speaker == _last_speaker or _skipping:
		return
	_last_speaker = speaker
	var who := _actor_who_says(speaker)
	if who == null:
		return
	if not who.keeps_still:
		who.bob()
	for job in _pop_listeners:
		var listener := _get_actor("pop_%s" % str(job))
		if listener != null:
			listener.face_toward(who.global_position)


## {"type":"spawn_actor","id":"elder","kind":"npc","archetype":"old_man",
##  "at":[x,y],"facing":"down","replace_npc":"Elder Theron"}
## replace_npc hides the live OverworldNPC of that name and inherits its
## position (restored at teardown) so scenes don't show doubled NPCs.
func _step_spawn_actor(step: Dictionary) -> void:
	var id: String = str(step.get("id", ""))
	if id == "":
		push_warning("CutsceneDirector spawn_actor: missing 'id'")
		return
	var stage := _get_live_stage()
	if stage == null:
		return
	_step_despawn_actor({"id": id})
	var spawn_pos := Vector2.INF
	var replace_name: String = str(step.get("replace_npc", ""))
	if replace_name != "":
		var live_npc := _find_live_npc(stage, replace_name)
		if live_npc:
			spawn_pos = live_npc.global_position
			if live_npc.visible:
				live_npc.visible = false
				_stage_hidden.append(live_npc)
	var at = step.get("at", null)
	if at is Array and at.size() >= 2:
		spawn_pos = Vector2(float(at[0]), float(at[1]))
	# Player-relative placement for ambient beats: a fixed map coord puts the
	# actor wherever the AUTHOR was standing, which on a 3200x2240 overworld
	# can be screens away from the player and off-camera entirely.
	var off = step.get("at_offset", null)
	if off is Array and off.size() >= 2:
		var rel_player := _get_live_player()
		if rel_player:
			spawn_pos = rel_player.global_position + Vector2(float(off[0]), float(off[1]))
	if spawn_pos == Vector2.INF:
		var player := _get_live_player()
		spawn_pos = player.global_position if player else Vector2.ZERO
	var actor := CutsceneActor.build(id, step)
	stage.add_child(actor)
	actor.global_position = spawn_pos
	_actors[id] = actor


func _find_live_npc(stage: Node2D, npc_name: String) -> Node2D:
	for n in stage.find_children("*", "Area2D", true, false):
		if "npc_name" in n and str(n.npc_name) == npc_name:
			return n
	return null


func _step_despawn_actor(step: Dictionary) -> void:
	var id: String = str(step.get("id", ""))
	var a := _get_actor(id)
	if a:
		a.queue_free()
	_actors.erase(id)


## `fade` seconds on despawn_actor: the figure goes out slowly instead of blinking away. A skip ends it.
func _step_fade_actor(step: Dictionary) -> void:
	var a := _get_actor(str(step.get("id", "")))
	var duration: float = float(step.get("fade", 0.0))
	if a == null or duration <= 0.0 or _skipping or not a.is_inside_tree():
		return
	var tween := a.create_tween()
	tween.tween_property(a, "modulate:a", 0.0, duration)
	await _await_tween_hold(tween)


## `appear` seconds on spawn_actor: the figure comes out of nothing instead of being there. A skip has them there.
func _step_appear(step: Dictionary) -> void:
	var a := _get_actor(str(step.get("id", "")))
	var duration: float = float(step.get("appear", 0.0))
	if a == null or duration <= 0.0 or _skipping or not a.is_inside_tree():
		return
	a.modulate.a = 0.0
	var tween := a.create_tween()
	tween.tween_property(a, "modulate:a", 1.0, duration)
	await _await_tween_hold(tween)
	if is_instance_valid(a):
		a.modulate.a = 1.0


## {"type":"change_clothes","id":"fighter","world":2,"duration":0.7}: whitens, changes at the brightest, comes back. No `world`: the one they stand in. A skip has them changed.
func _step_change_clothes(step: Dictionary) -> void:
	var a := _get_actor(str(step.get("id", "")))
	if a == null:
		return
	var half: float = float(step.get("duration", 0.7)) * 0.5
	var show: bool = half > 0.0 and not _skipping and a.is_inside_tree()
	if show:
		var up := a.create_tween()
		up.tween_method(a.set_glare, 0.0, 1.0, half)
		await _await_tween_hold(up)
	if not is_instance_valid(a):
		return
	if not a.wear(int(step.get("world", -1))):
		push_warning("CutsceneDirector change_clothes: '%s' has nothing to change into" % str(step.get("id", "")))
	if show and not _skipping:
		var down := a.create_tween()
		down.tween_method(a.set_glare, 1.0, 0.0, half)
		await _await_tween_hold(down)
	if is_instance_valid(a):
		a.set_glare(0.0)


## {"type":"kneel","id":"warden","down":true,"duration":0.5}; `down:false` rises. A skip lands on the pose.
func _step_kneel(step: Dictionary) -> void:
	var a := _get_actor(str(step.get("id", "")))
	if a == null:
		return
	var to: float = 1.0 if bool(step.get("down", true)) else 0.0
	var duration: float = float(step.get("duration", 0.5))
	if duration > 0.0 and not _skipping and a.is_inside_tree():
		var tween := a.create_tween()
		tween.tween_method(a.set_kneel, a._kneel, to, duration)
		await _await_tween_hold(tween)
	if is_instance_valid(a):
		a.set_kneel(to)


## Awaited walk; skip/headless snaps to the target instantly (skip contract).
func _step_move_actor(step: Dictionary) -> void:
	var a := _get_actor(str(step.get("id", "")))
	if a == null:
		return
	var to = step.get("to", null)
	var by = step.get("by", null)  # from where they stand, for a stage placed on the player
	if not (to is Array and to.size() >= 2) and not (by is Array and by.size() >= 2):
		push_warning("CutsceneDirector move_actor: missing 'to' [x,y] or 'by' [dx,dy]")
		return
	var target := Vector2(float(to[0]), float(to[1])) if to is Array else a.global_position + Vector2(float(by[0]), float(by[1]))
	if _skipping:
		a.global_position = target
		a.stand()
		return
	var speed: float = float(step.get("speed", CutsceneActor.DEFAULT_WALK_SPEED))
	a.walk_to(target, speed)  # unawaited: a skip mid-walk must land the actor now, not after the walk
	while not _skipping and is_instance_valid(a) and a._walking:
		# Same contract as _await_tween_hold and _sleep: a held confirm hurries this too. A staged walk
		# was the last hold that ignored it — everything around it sped up 4x and the walk did not.
		a.set_walk_rate(FAST_FORWARD_RATE if Input.is_action_pressed("ui_accept") else 1.0)
		await get_tree().process_frame
	if _skipping and is_instance_valid(a):
		a.snap_walk()


func _step_face_actor(step: Dictionary) -> void:
	var a := _get_actor(str(step.get("id", "")))
	if a == null:
		return
	# `toward` is an actor id OR an [x,y] mark — the same shapes camera_focus takes; an unresolvable target warns instead of silently facing nowhere.
	var toward = step.get("toward", null)
	if toward != null and str(toward) != "":
		var pos := _resolve_point_or_actor(toward)
		if pos == Vector2.INF:
			push_warning("CutsceneDirector face_actor: '%s' cannot face toward %s — not an actor in this scene nor an [x,y]" % [step.get("id", ""), str(toward)])
			return
		a.face_toward(pos)
		return
	a.set_facing_name(str(step.get("dir", "down")))


## Pop entry: the live world stays exactly as it is. No NPC/HUD hiding, no conscription, no camera move.
func _begin_pop_staging() -> void:
	_actors.clear()
	_stage_hidden.clear()
	_stage_cam_base_offset = Vector2.INF
	_conscript_spec = {}
	_conscripted.clear()
	pop_trace.clear()


## The jobs in the live party, in party order; [] when no GameLoop party is reachable (tests, headless walkers).
func _pop_party_jobs() -> Array:
	var out: Array = []
	var gl = get_tree().root.get_node_or_null("GameLoop") if is_inside_tree() else null
	if gl and "party" in gl and gl.party is Array:
		for member in gl.party:
			if member != null and is_instance_valid(member) and member.has_method("job_id_key"):
				var jid: String = str(member.job_id_key())
				if jid != "" and not out.has(jid):
					out.append(jid)
	return out


## {"type":"party_pop","speaker":"rogue","lines":[{speaker,text,theme,portrait,story_key}],
##  optional: party[], fallback "box"|"skip", expand_sec, collapse_sec, step_out_px, spacing_px}
## The party expands into puppets where the player stands, the speaker(s) step out, `lines` play in the
## normal dialogue panel, everyone steps back and collapses into the player. Skip/headless resolve to the end state.
func _step_party_pop(step: Dictionary) -> void:
	var lines: Array = step.get("lines", []) if step.get("lines", []) is Array else []
	if lines.is_empty():
		push_warning("CutsceneDirector party_pop: no lines")
		return
	var problems := PartyPop.validate_step(step)
	if not problems.is_empty():
		push_warning("CutsceneDirector party_pop: %s" % "; ".join(problems))
	var puppets: Array = PartyPop.puppet_jobs(step, _pop_party_jobs() if _pop else [])  # a replay has no stage: everyone is 'present' and it plays as plain dialogue
	var plan: Dictionary = PartyPop.resolve(step, puppets)
	lines = plan["lines"]
	var stage := _get_live_stage()
	var player := _get_live_player()
	# An absent opener (no speaker_fallback), no stage, no player, a replay, or a skip already underway: nothing is staged.
	# The lines still reach the player in the plain panel when the step says fallback "box"; otherwise the pop is dropped.
	if _skipping:
		return
	if plan["mode"] == "skip":
		pop_trace.append("fallback_skip")
		return
	if plan["mode"] == "box" or not (_pop and stage != null and player != null):
		pop_trace.append("box")
		await _step_dialogue({"lines": lines})
		return
	var spacing: float = float(step.get("spacing_px", PartyPop.DEFAULT_SPACING_PX))
	var out_px: float = float(step.get("step_out_px", PartyPop.DEFAULT_STEP_OUT_PX))
	var expand_sec: float = float(step.get("expand_sec", PartyPop.DEFAULT_EXPAND_SEC))
	var collapse_sec: float = float(step.get("collapse_sec", PartyPop.DEFAULT_COLLAPSE_SEC))
	var speakers: Array = plan["speakers"]
	var center: Vector2 = player.global_position
	var player_was_visible: bool = player.visible
	var places: Dictionary = PartyPopGround.new(stage, player).place(puppets, speakers, spacing, out_px)  # a corridor has no room for the row
	var ids: Array = []
	if player_was_visible:
		player.visible = false
		_stage_hidden.append(player)  # teardown restores it even if this step never gets to
	for i in puppets.size():
		var id := "pop_%s" % str(puppets[i])
		ids.append(id)
		_step_spawn_actor({"id": id, "kind": "party", "job": str(puppets[i]), "at": [center.x, center.y], "facing": "down"})
	pop_trace.append("expand")
	var row := {}
	for i in puppets.size():
		row["pop_%s" % str(puppets[i])] = places["row"][puppets[i]]
	await _pop_walk(row, expand_sec)
	var forward := {}
	for job in speakers:
		var id := "pop_%s" % str(job)
		forward[id] = places["out"][job]
		var a := _get_actor(id)
		if a:
			a.set_facing_name("down")
		pop_trace.append("step_out:%s" % str(job))
	await _pop_walk(forward, expand_sec * 0.5)
	var opener := _get_actor("pop_%s" % str(speakers[0])) if not speakers.is_empty() else null
	for job in puppets:
		var listener := _get_actor("pop_%s" % str(job))
		if opener != null and listener != null and not speakers.has(job):
			listener.face_toward(opener.global_position)  # they walked outward, so the ends of the row had their backs to the talk
	if not _skipping:
		pop_trace.append("dialogue")
		_pop_listeners = puppets.filter(func(j): return not speakers.has(j))
		await _step_dialogue({"lines": lines})
		_pop_listeners = []
	if not _skipping:
		var back := {}
		for job in speakers:
			var id := "pop_%s" % str(job)
			back[id] = row[id]
			pop_trace.append("step_back:%s" % str(job))
		await _pop_walk(back, expand_sec * 0.5)
		var gather := {}
		for id in ids:
			gather[id] = center
		pop_trace.append("collapse")
		await _pop_walk(gather, collapse_sec)
	# Always: puppets gone, player back — a skip lands here too, before the scene's own teardown.
	for id in ids:
		_step_despawn_actor({"id": id})
	if player_was_visible and is_instance_valid(player):
		player.visible = true
		_stage_hidden.erase(player)
	pop_trace.append("restored")


## Walk several puppets at once to {actor_id: global target}. Skip, a freed puppet or the phase timeout snaps everyone to their target — never leaves one mid-stride.
func _pop_walk(targets: Dictionary, seconds: float) -> void:
	var walking: Array = []
	for id in targets:
		var a := _get_actor(str(id))
		if a == null:
			continue
		var target: Vector2 = targets[id]
		if _skipping or a.global_position.distance_to(target) < 1.0:
			a.global_position = target
			a.stand()
			continue
		var speed: float = maxf(1.0, a.global_position.distance_to(target) / maxf(0.05, seconds))
		a.walk_to(target, speed)  # unawaited, like move_actor: a skip must land it now
		walking.append(a)
	var waited: float = 0.0
	while not _skipping and waited < PartyPop.PHASE_TIMEOUT_SEC:
		var any := false
		for a in walking:
			if is_instance_valid(a) and a._walking:
				any = true
				a.set_walk_rate(FAST_FORWARD_RATE if Input.is_action_pressed("ui_accept") else 1.0)
		if not any:
			break
		waited += get_process_delta_time()
		await get_tree().process_frame
	for a in walking:
		if is_instance_valid(a):
			a.snap_walk()


func _step_emote(step: Dictionary) -> void:
	var a := _get_actor(str(step.get("id", "")))
	if a == null or _skipping:
		return
	var duration: float = float(step.get("duration", 1.0))
	a.show_emote(str(step.get("emote", "exclaim")), duration)
	if duration > 0.0:
		await _sleep(duration)


func _step_hop(step: Dictionary) -> void:
	var a := _get_actor(str(step.get("id", "")))
	if a == null or _skipping:
		return
	await a.hop(int(step.get("times", 1)), float(step.get("duration", 0.2)))


## `wait: false` lets the scene keep moving under the bubble; skip drops it like every other staged beat.
func _step_say(step: Dictionary) -> void:
	var a := _get_actor(str(step.get("id", "")))
	if a == null or _skipping:
		return
	var duration: float = float(step.get("duration", 1.5))
	a.say(str(step.get("text", "")), duration)
	if bool(step.get("wait", true)) and duration > 0.0:
		await _sleep(duration)


## {"type":"shake","id":"milo","duration":0.4,"intensity":2,"wait":true} — a shudder; `wait:false` lets the scene move under it, a skip ends it the same frame.
func _step_shake(step: Dictionary) -> void:
	var a := _get_actor(str(step.get("id", "")))
	if a == null or _skipping:
		return
	var duration: float = float(step.get("duration", 0.4))
	a.shake(duration, float(step.get("intensity", 2.0)))
	if bool(step.get("wait", true)) and duration > 0.0:
		await _sleep(duration)
		if is_instance_valid(a):
			a.stop_shake()  # a cut or a fast-forward ends early — put the sprite back now, not at the tween's own time


## Pan the live camera to frame an actor or point; offset-tween holds because
## nothing re-snaps camera position per frame (only rotation is forced).
func _step_camera_focus(step: Dictionary) -> void:
	if _skipping:
		return
	if _the_player_is_fixed_to_the_screen():
		return
	var vp := get_viewport()
	var cam := vp.get_camera_2d() if vp else null
	if cam == null:
		return
	var target := Vector2.INF
	var target_id: String = str(step.get("target", ""))
	var a := _get_actor(target_id)
	if a:
		target = a.global_position
	else:
		var at = step.get("target", null)
		if at is Array and at.size() >= 2:
			target = Vector2(float(at[0]), float(at[1]))
	if target == Vector2.INF:
		return
	if _stage_cam_base_offset == Vector2.INF:
		_stage_cam_base_offset = cam.offset
	var new_offset: Vector2 = cam.offset + (target - cam.get_screen_center_position())
	## A pan moves the view by camera.offset, which the camera's own limits do not hold back: on a
	## Castle Harmonia floor (640 px wide, exactly the 1280 px screen at zoom 2) world1_mordaine_speaks'
	## camera_focus [512, 240] slid the floor left and left a ~370 px band of nothing down the right.
	# A vista authored past the map's edge says so (Harmonia's castle reveal looks above the top row); every other pan stays on the map.
	if not bool(step.get("past_the_edge", false)):
		new_offset = _offset_that_keeps_the_map_in_view(cam, new_offset)
	_run_camera_tween(cam, new_offset, step)
	await _await_pan(cam, new_offset)


## Pulls a pan's destination offset back so the view stays inside the camera's limits, the same edges
## the follow camera stops at. An axis whose map is no wider than the view is centred on the map.
## A camera with default (unlimited) limits is left alone.
func _offset_that_keeps_the_map_in_view(cam: Camera2D, dest: Vector2) -> Vector2:
	if cam == null:
		return dest
	var vp := cam.get_viewport()
	if vp == null or cam.zoom.x == 0.0 or cam.zoom.y == 0.0:
		return dest
	const UNBOUNDED := 9000000
	var view: Vector2 = vp.get_visible_rect().size / cam.zoom
	var centre: Vector2 = cam.get_screen_center_position() + (dest - cam.offset)
	var fixed: Vector2 = centre
	if cam.limit_left > -UNBOUNDED and cam.limit_right < UNBOUNDED and cam.limit_right > cam.limit_left:
		var lo: float = float(cam.limit_left) + view.x * 0.5
		var hi: float = float(cam.limit_right) - view.x * 0.5
		fixed.x = (lo + hi) * 0.5 if lo > hi else clampf(centre.x, lo, hi)
	if cam.limit_top > -UNBOUNDED and cam.limit_bottom < UNBOUNDED and cam.limit_bottom > cam.limit_top:
		var lo_y: float = float(cam.limit_top) + view.y * 0.5
		var hi_y: float = float(cam.limit_bottom) - view.y * 0.5
		fixed.y = (lo_y + hi_y) * 0.5 if lo_y > hi_y else clampf(centre.y, lo_y, hi_y)
	return dest + (fixed - centre)


func _step_camera_restore(step: Dictionary) -> void:
	var vp := get_viewport()
	var cam := vp.get_camera_2d() if vp else null
	if cam == null or _stage_cam_base_offset == Vector2.INF:
		return
	if _skipping:
		cam.offset = _stage_cam_base_offset
		return
	_run_camera_tween(cam, _stage_cam_base_offset, step)
	await _await_pan(cam, _stage_cam_base_offset)


## The tilted view draws the player at one spot of the screen, so a pan slides the ground under them and whoever it looks at ends up at their back.
func _the_player_is_fixed_to_the_screen() -> bool:
	var stage := _get_live_stage()
	return stage != null and "_mode7" in stage and stage._mode7 != null and stage._mode7.enabled and stage._mode7._player_overlay_sprite != null


## Awaits the running pan unless a skip lands first — then the camera snaps to `dest`.
func _await_pan(cam: Camera2D, dest: Vector2) -> void:
	var t := _last_camera_tween
	while not _skipping and is_instance_valid(t) and t.is_valid() and t.is_running():
		await get_tree().process_frame
	if _skipping and is_instance_valid(cam):
		if is_instance_valid(t) and t.is_valid():
			t.kill()
		cam.offset = dest


## Cinematic camera pan — SINE ease-in-out by default (film-camera feel: smooth start, accelerate through middle, settle at target). Optional `ease` step field: "linear" | "in" | "out" | "in_out". `trans` field selects transition ("sine" | "quad" | "cubic" | "linear"), default sine.
var _last_camera_tween: Tween

func _run_camera_tween(cam: Camera2D, dest: Vector2, step: Dictionary) -> void:
	var tween := create_tween()
	var trans_name: String = str(step.get("trans", "sine")).to_lower()
	var ease_name: String = str(step.get("ease", "in_out")).to_lower()
	var trans_type: int = Tween.TRANS_SINE
	match trans_name:
		"linear": trans_type = Tween.TRANS_LINEAR
		"quad": trans_type = Tween.TRANS_QUAD
		"cubic": trans_type = Tween.TRANS_CUBIC
		_: trans_type = Tween.TRANS_SINE
	var ease_type: int = Tween.EASE_IN_OUT
	match ease_name:
		"linear": ease_type = Tween.EASE_IN_OUT  # trans=linear renders as flat regardless
		"in": ease_type = Tween.EASE_IN
		"out": ease_type = Tween.EASE_OUT
		_: ease_type = Tween.EASE_IN_OUT
	tween.set_trans(trans_type).set_ease(ease_type)
	tween.tween_property(cam, "offset", dest, float(step.get("duration", 0.8)))
	_last_camera_tween = tween


## Crowd reaction — every conscripted local turns toward a point or actor. No-op when nothing was conscripted, so scenes stay headless-safe and work unchanged with the feature off.
func _step_nearby_face(step: Dictionary) -> void:
	var target := _resolve_point_or_actor(step.get("toward", null))
	if target == Vector2.INF:
		return
	for id in _conscripted:
		var a := _get_actor(id)
		if a:
			a.face_toward(a.to_local(target) + a.position)


## Locals make room — each conscripted actor walks directly away from a point. Distances are small by design; this is blocking, not choreography.
func _step_nearby_scatter(step: Dictionary) -> void:
	if _conscripted.is_empty():
		return
	var origin := _resolve_point_or_actor(step.get("from", null))
	if origin == Vector2.INF:
		origin = _conscript_origin()
	if origin == Vector2.INF:
		return
	var distance: float = float(step.get("distance", 48.0))
	var speed: float = float(step.get("speed", 70.0))
	# Start every walk unawaited so the crowd parts at once, then wait out the longest — awaiting each in turn would make them shuffle single-file.
	var longest: float = 0.0
	var scattered: Array = []
	for id in _conscripted:
		var a := _get_actor(id)
		if a == null:
			continue
		var away := a.global_position - origin
		if away.length() < 1.0:
			away = Vector2.RIGHT
		var dest: Vector2 = a.global_position + away.normalized() * distance
		if _skipping:
			a.global_position = dest
			a.stand()
			continue
		a.walk_to(dest, speed)
		scattered.append(a)
		longest = maxf(longest, a.global_position.distance_to(dest) / maxf(1.0, speed))
	if not _skipping and longest > 0.0:
		# STILL _sleep — it owns the hold contract (a skip cuts it, a held confirm hurries it) and an
		# existing guard pins that. The hook is how the WALKERS hurry with it: without it the wait
		# ended 4x sooner than the crowd arrived and the scene moved on over puppets still walking.
		await _sleep(longest, func(rate: float) -> void:
			for w in scattered:
				if is_instance_valid(w) and w._walking:
					w.set_walk_rate(rate))


## Accept either an actor id or an [x,y] pair; Vector2.INF means unresolvable.
func _resolve_point_or_actor(value) -> Vector2:
	if value is String:
		var a := _get_actor(str(value))
		return a.global_position if a else Vector2.INF
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.INF


## A scene the meta-skip will not play still has to hand over its items and flags. Hold-to-skip already walks these steps; this is that walk with nothing in flight.
func commit_unplayed_side_effects(cutscene_id: String) -> void:
	var data: Dictionary = _load_cutscene_data(cutscene_id)
	if data.is_empty():
		return
	var was_skipping := _skipping
	var was_replay := _replay
	var was_aborted := _aborted
	_skipping = true
	_replay = false
	_aborted = false
	_apply_remaining_set_flag_steps(data.get("steps", []), 0)
	_skipping = was_skipping
	_replay = was_replay
	_aborted = was_aborted
	_say_what_was_given()


func _apply_remaining_set_flag_steps(steps: Array, from_index: int) -> void:
	## Walk steps from `from_index` and commit every side effect a full play would have:
	## set_flag, give_item, grant_item, update_item, a choice's first option, and the
	## branch arm that would have run (nested the same way). Presentation steps stay skipped.
	## The completion flag still lands on this path, so a reward left behind here never replays.
	for i in range(from_index, steps.size()):
		var step = steps[i]
		if step is Dictionary:
			_apply_skipped_step_side_effects(step)


func _apply_skipped_step_side_effects(step: Dictionary) -> void:
	match str(step.get("type", "")):
		"set_flag":
			_step_set_flag(step)
		"give_item":
			_step_give_item(step)
		"grant_item":
			_commit_skipped_grant(step)
		"update_item":
			_step_update_item(step)
		"choice":
			_apply_skipped_choice(step)
		"branch":
			# _skipping is already set, so _step_branch commits the arm's side effects and does not play it.
			_step_branch(step)


## Same answer _step_choice gives a skip that lands on the menu.
func _apply_skipped_choice(step: Dictionary) -> void:
	var presented := _presented_options(step.get("options", []))
	if not presented.is_empty():
		_set_choice_flag(skip_answer(presented))


## The options the menu shows: dictionaries with text, minus any whose "unless_flag" is set.
func _presented_options(options: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for opt in options:
		if not (opt is Dictionary) or _choice_option_hidden(opt as Dictionary):
			continue
		if str((opt as Dictionary).get("text", "")).strip_edges() != "":
			out.append(opt as Dictionary)
	return out


## A skip answers with the option marked "skip_answer" (a refusal, so a skipped offer cannot commit what the player never chose), else the first one shown.
static func skip_answer(presented: Array[Dictionary]) -> Dictionary:
	for opt in presented:
		if bool(opt.get("skip_answer", false)):
			return opt
	return presented[0]


## An option's "unless_flag" names (one name or a list), blanks dropped.
static func unless_flag_names(option: Dictionary) -> Array[String]:
	var names: Variant = option.get("unless_flag", [])
	if names is String:
		names = [names]
	var out: Array[String] = []
	for f in (names as Array if names is Array else []):
		if str(f) != "":
			out.append(str(f))
	return out


## An option with "unless_flag" is left off the menu once any of those cutscene flags is set in `flags`: a trial already won is not offered again.
static func choice_option_hidden_by(option: Dictionary, flags: Dictionary) -> bool:
	for f in unless_flag_names(option):
		if bool(flags.get("cutscene_flag_" + f, false)):
			return true
	return false


## The live menu reads every flag namespace, as a flag branch does, so a quest's answer can hide an option.
func _choice_option_hidden(option: Dictionary) -> bool:
	for f in unless_flag_names(option):
		if branch_flag_is_set(f):
			return true
	return false


## ⛔ THE LARGEST TEXT IN THE GAME DID NOT SCALE, AND ITS SUBTITLE OFFSET WAS A HARDCODED GUESS AT
## THE TITLE'S HEIGHT. Both cards set their fonts raw — boss name 36 / subtitle 16, chapter title
## 28 / subtitle 18 — and then placed the subtitle at a fixed `+48` / `+44`, a number that is only
## right at the base size. `clip_text` is false on all four, so at 200% the title's glyphs overrun
## their 50px/40px boxes and print through the subtitle beneath them.
##
## 🔑 A player on 200% was reading SCALED dialogue under an UNSCALED boss name on the same screen —
## CutsceneDialogue has scaled since tick 222 and these cards never did.
##
## ⚠️ AND SCALING THE FONTS ALONE IS THE DEFECT, NOT THE FIX: that is what `_box_metrics` and the
## backlog header were both about earlier today. The gap below is derived from the title's MEASURED
## glyph height, so the subtitle sits under the title at every size instead of under an assumption.
##
## At 100% and 80% every number is the authored one, so the default cards do not move.
## STATIC so a guard can ask for the metrics at each Text Size without building a cutscene.
static func card_metrics(title_px: int, sub_px: int, base_title_px: int, base_sub_px: int,
		base_title_h: float, base_gap: float, base_sub_h: float) -> Dictionary:
	var title_h: float = base_title_h
	var gap: float = base_gap
	var sub_h: float = base_sub_h
	## ⛔ ONLY DERIVE ABOVE THE BASE SIZE. The authored 48px gap is SMALLER than the 36pt glyph box
	## it sits under, so deriving unconditionally returned 50 at 100% and moved the default card by
	## 2px. My own "the default must not move" arm caught that on the first run — the same
	## above-base guard `_box_metrics` carries, which I left out here.
	if title_px <= base_title_px and sub_px <= base_sub_px:
		return {"title_h": title_h, "gap": gap, "sub_h": sub_h}
	var font: Font = UiFont.display()
	if font != null:
		var th: float = float(font.get_height(title_px))
		var sh: float = float(font.get_height(sub_px))
		var base_th: float = maxf(float(font.get_height(base_title_px)), 1.0)
		## ⛔ PROPORTIONAL, NOT `th + 2`. An additive gap clears the glyphs but SHRINKS the authored
		## breathing room as the font grows: the chapter card ships 44px under a 39px glyph box — five
		## px of air — and `th + 2` turned that into two px at 125% and stayed at two for every size
		## above it. The card stopped looking like itself well before it collided.
		##
		## 🔑 A 200% card should read as the 100% card SCALED, so each number carries its authored
		## ratio to the measured glyph height, floored at the authored value (the default never
		## shrinks) and at `th + 2` (a card whose authored gap is TIGHTER than its glyphs, like the
		## boss name's 48-under-50, still clears them once it starts growing).
		var ratio: float = th / base_th
		title_h = maxf(base_title_h, maxf(th, base_title_h * ratio))
		gap = maxf(base_gap, maxf(th + 2.0, base_gap * ratio))
		sub_h = maxf(base_sub_h, maxf(sh, base_sub_h * ratio))
	return {"title_h": title_h, "gap": gap, "sub_h": sub_h}


## ⛔ THE SKIP PILL'S TEXT DREW THROUGH ITS OWN PROGRESS BAR. The label was font 14 raw in a box at
## y=6 with the hold-bar pinned at y=30; a Label clamps its height UP to its content, so at 200% the
## 39px of glyph ran from y=6 to y=45 and straight across the bar at 30 — inside a pill still 48 tall.
##
## 🔑 Same derivation as `card_metrics`: every number carries its authored ratio to the measured glyph
## height, floored at the authored value so the default pill does not move. The pill also takes the
## WIDER of its bar and its own text, because the prompt is resolved per device — the pad spelling of
## this prompt is materially longer than the keyboard one.
static func skip_pill_metrics(label_px: int, base_label_px: int, text: String,
		base_label_y: float, base_label_h: float, base_bar_y: float,
		base_pill_h: float, base_pill_w: float) -> Dictionary:
	var out: Dictionary = {
		"label_y": base_label_y, "label_h": base_label_h, "bar_y": base_bar_y,
		"pill_h": base_pill_h, "pill_w": base_pill_w,
	}
	if label_px <= base_label_px:
		return out
	var font: Font = UiFont.display()
	if font == null:
		return out
	var h: float = float(font.get_height(label_px))
	var ratio: float = h / maxf(float(font.get_height(base_label_px)), 1.0)
	out["label_y"] = maxf(base_label_y, base_label_y * ratio)
	out["label_h"] = maxf(base_label_h, maxf(h, base_label_h * ratio))
	out["bar_y"] = maxf(base_bar_y, float(out["label_y"]) + float(out["label_h"]) + 6.0 * ratio)
	out["pill_h"] = maxf(base_pill_h, float(out["bar_y"]) + SKIP_BAR_HEIGHT + 8.0 * ratio)
	var tw: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, label_px).x
	out["pill_w"] = maxf(base_pill_w, tw + SKIP_PILL_PAD * 2.0)
	return out


## ⛔ THE STEP TIMER DID NOT SCALE AT ALL — font 22 raw, so a player on 200% Text Size read the
## countdown at the same size as a player on 80%. That is the defect this fixes.
##
## ⚠️ AND THE WIDTH BRANCH BELOW IS CURRENTLY INERT, WHICH I AM WRITING DOWN RATHER THAN DRESSING UP.
## I first justified it as "a Label clamps its width up to its content, so a scaled font pushes the
## box past the viewport from its fixed left edge" — true as a rule, and FALSE for this node. The
## format is `%d:%02d` and the game contains exactly ONE authored timer step (`world4_orrery.json`,
## 300s -> "5:00"), four glyphs, which measures under the authored 100px box even at 200%. So no
## authored countdown has ever overflowed and the `maxf` never fires.
##
## 🔑 It stays because the RIGHT EDGE is the thing worth pinning: `x = viewport.x - 120` with a
## 100-wide box lands the right inset at 20 only by coincidence of two numbers that are not derived
## from each other. Measured, at 200%: a four-digit "10:00" needs 113px, so the first ten-minute
## timer anyone authors separates them and the old arithmetic puts its right edge 7px from the
## viewport instead of 20. Inert against today's content, exact about when it stops being inert.
static func timer_rect(px: int, base_px: int, text: String, viewport_w: float,
		base_w: float, base_h: float, right_inset: float) -> Rect2:
	var w: float = base_w
	var h: float = base_h
	var font: Font = UiFont.display()
	if font != null and px > base_px:
		var m: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_RIGHT, -1, px)
		w = maxf(base_w, m.x + 8.0)
		h = maxf(base_h, float(font.get_height(px)))
	return Rect2(Vector2(viewport_w - right_inset - w, 20.0), Vector2(w, h))


func _step_chapter_title(step: Dictionary) -> void:
	"""Show a cinematic chapter title card that fades in, holds, then fades out.
	Usage: {"type": "chapter_title", "title": "Chapter 3", "subtitle": "The Whispering Cave"}; "high": true puts it in the upper third, clear of people on stage."""
	var title_text = step.get("title", "")
	var subtitle_text = step.get("subtitle", "")
	var hold_duration = step.get("duration", 2.5)

	if _skipping:
		return

	var screen_size = get_viewport().get_visible_rect().size

	# Container for the title card
	var container = Control.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.modulate.a = 0.0
	add_child(container)
	if bool(step.get("high", false)):
		container.position.y = -screen_size.y * 0.28

	# Semi-transparent backdrop bar
	var bar = ColorRect.new()
	bar.color = Color(0, 0, 0, 0.6)
	bar.position = Vector2(0, screen_size.y * 0.35)
	bar.size = Vector2(screen_size.x, screen_size.y * 0.3)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.add_child(bar)

	# Chapter title label
	var title_label = Label.new()
	title_label.text = title_text
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var ch_title_px: int = TextScale.scaled(28)
	var ch_sub_px: int = TextScale.scaled(18)
	var chm: Dictionary = card_metrics(ch_title_px, ch_sub_px, 28, 18, 40.0, 44.0, 30.0)
	title_label.position = Vector2(0, screen_size.y * 0.36)
	title_label.size = Vector2(screen_size.x, float(chm["title_h"]))
	title_label.clip_text = false
	title_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	title_label.add_theme_font_size_override("font_size", ch_title_px)
	title_label.add_theme_color_override("font_color", Color(0.95, 0.90, 0.70))
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.add_child(title_label)

	# Subtitle label
	if subtitle_text != "":
		var sub_label = Label.new()
		sub_label.text = subtitle_text
		sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sub_label.position = Vector2(0, screen_size.y * 0.36 + float(chm["gap"]))
		sub_label.size = Vector2(screen_size.x, float(chm["sub_h"]))
		sub_label.clip_text = false
		sub_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		sub_label.add_theme_font_size_override("font_size", ch_sub_px)
		sub_label.add_theme_color_override("font_color", Color(0.75, 0.72, 0.60))
		sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		container.add_child(sub_label)

	# Fade in
	var tween = create_tween()
	tween.tween_property(container, "modulate:a", 1.0, 0.6)
	await _await_tween_hold(tween)
	container.modulate.a = 1.0

	# Hold
	await _sleep(hold_duration)

	# Fade out
	var fade_out = create_tween()
	fade_out.tween_property(container, "modulate:a", 0.0, 0.5)
	await _await_tween_hold(fade_out)

	container.queue_free()


func _step_boss_intro(step: Dictionary) -> void:
	"""Show a dramatic boss introduction card with name, title, and screen effects.
	Usage: {"type": "boss_intro", "name": "Warden of the Old Guard", "title": "Masterite — World 1"}"""
	var boss_name = step.get("name", "???")
	var boss_title = step.get("title", "")

	if _skipping:
		return
	if _step_before != "play_sfx" and SoundManager:  # a scene that scores its own card keeps its cue; a silent one gets the stinger
		SoundManager.play_cutscene_sfx(BOSS_CARD_CUE)

	var screen_size = get_viewport().get_visible_rect().size

	# Dark vignette overlay
	var vignette = ColorRect.new()
	vignette.color = Color(0, 0, 0, 0.0)
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vignette)

	# Screen shake + flash
	if not _skipping:
		var shake_tween = create_tween()
		shake_tween.tween_property(vignette, "color:a", 0.7, 0.3)
	await _sleep(0.3)

	# Boss name label — large, dramatic
	var name_label = Label.new()
	name_label.text = boss_name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bi_name_px: int = TextScale.scaled(36)
	var bi_title_px: int = TextScale.scaled(16)
	var bim: Dictionary = card_metrics(bi_name_px, bi_title_px, 36, 16, 50.0, 48.0, 30.0)
	name_label.position = Vector2(0, screen_size.y * 0.4)
	name_label.size = Vector2(screen_size.x, float(bim["title_h"]))
	name_label.clip_text = false
	name_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	name_label.add_theme_font_size_override("font_size", bi_name_px)
	name_label.add_theme_color_override("font_color", Color(0.95, 0.3, 0.2))
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.modulate.a = 0.0
	add_child(name_label)

	# Title subtitle
	var title_label: Label = null
	if boss_title != "":
		title_label = Label.new()
		title_label.text = boss_title
		title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var sub_y: float = screen_size.y * 0.4 + float(bim["gap"])
		if bi_name_px > 36:  # the pixel face steps in whole multiples, so seat the subtitle below the title's built box
			sub_y = maxf(sub_y, screen_size.y * 0.4 + maxf(name_label.size.y, name_label.get_combined_minimum_size().y) + 2.0)
		title_label.position = Vector2(0, sub_y)
		title_label.size = Vector2(screen_size.x, float(bim["sub_h"]))
		title_label.clip_text = false
		title_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		title_label.add_theme_font_size_override("font_size", bi_title_px)
		title_label.add_theme_color_override("font_color", Color(0.7, 0.6, 0.5))
		title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_label.modulate.a = 0.0
		add_child(title_label)

	# Slam in — name scales up with a punch
	var name_tween = create_tween()
	name_label.scale = Vector2(1.5, 1.5)
	name_label.pivot_offset = Vector2(screen_size.x / 2.0, 25)
	name_tween.set_parallel(true)
	name_tween.tween_property(name_label, "modulate:a", 1.0, 0.2)
	name_tween.tween_property(name_label, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK)
	await _await_tween_hold(name_tween)
	name_label.modulate.a = 1.0
	name_label.scale = Vector2.ONE

	# Title fades in after name
	if title_label:
		var title_tween = create_tween()
		title_tween.tween_property(title_label, "modulate:a", 1.0, 0.4)
		await _await_tween_hold(title_tween)
		title_label.modulate.a = 1.0

	# Hold
	await _sleep(1.5)

	# Fade everything out
	var fade = create_tween()
	fade.set_parallel(true)
	fade.tween_property(vignette, "color:a", 0.0, 0.4)
	fade.tween_property(name_label, "modulate:a", 0.0, 0.4)
	if title_label:
		fade.tween_property(title_label, "modulate:a", 0.0, 0.4)
	await _await_tween_hold(fade)

	vignette.queue_free()
	name_label.queue_free()
	if title_label:
		title_label.queue_free()


func _step_roll_credits(step: Dictionary) -> void:
	"""Play the full scrolling credits sequence.
	Usage: {"type": "roll_credits", "world": 1, "music": "credits_medieval"}
	The caller is expected to fade out any existing music / letterbox state
	before issuing this step. Credits manage their own music if `music` is set."""
	if _skipping:
		return
	var world: int = step.get("world", 0)
	var music: String = step.get("music", "")
	var CreditsScript = load("res://src/ui/CreditsSequence.gd")
	var credits = CreditsScript.new()
	add_child(credits)
	await credits.play(world, music)
	credits.queue_free()


## A flag branch reads every flag namespace (cutscene_flag_*, story_flags, quest mirrors), so a scene can branch on a quest's answer.
static func branch_flag_is_set(flag: String) -> bool:
	return GameState != null and GameState.is_story_flag_set(flag)


func _step_branch(step: Dictionary) -> void:
	"""Execute different sub-steps based on a condition.
	Usage: {"type": "branch", "condition": "playstyle", "cases": {
	  "automator": [steps...], "grinder": [steps...], "default": [steps...]
	}}
	Or flag-based: {"type": "branch", "flag": "some_flag", "if_true": [steps...], "if_false": [steps...]}"""
	var branch_steps = []
	if step.has("flag"):
		# Flag-based branching
		var flag = step.get("flag", "")
		var flag_value: bool = branch_flag_is_set(str(flag))
		branch_steps = step.get("if_true", []) if flag_value else step.get("if_false", [])
	elif step.get("condition", "") == "playstyle":
		## ⚠️ STEP-level `condition` is the only one read. Five dialogue LINE objects in
		## world1/world2_transition carry `"_condition": "playstyle_*"` and NOTHING reads it, so
		## they play for every player — a hand-playing one is told "the automation translated".
		## Not mechanical: _detect_playstyle returns automator/manual/grinder/exploiter/balanced,
		## so "autobattle" is a near-miss and "completionist" has no detector; wiring it literally
		## would hide 4 of the 5 forever. struktured's + cowir-story's call (measured 2026-09-16).
		var playstyle = _detect_playstyle()
		var cases = step.get("cases", {})
		branch_steps = cases.get(playstyle, cases.get("default", []))
	elif step.get("condition", "") == "lead_job":
		# Live job. get_party_leader() is the menu/save snapshot, so a job change that has not been saved still reads as the old lead — the Orrery then grants the charm instead of the chord.
		var lead_job := _lead_job_id()
		var cases = step.get("cases", {})
		branch_steps = cases.get(lead_job, cases.get("default", []))
	else:
		# _execute_step warns on an unknown step type; this chain silently ran nothing.
		push_warning("CutsceneDirector: branch condition '%s' has no handler — no sub-step ran" % str(step.get("condition", "")))
		return
	var i := 0
	for sub_step in branch_steps:
		if _skipping:
			break
		await _execute_step(sub_step)
		i += 1
	# The outer skip walker starts AFTER this step, so a skip that lands inside the arm has to finish the arm here.
	if _skipping and not _aborted:
		_apply_remaining_set_flag_steps(branch_steps, i)


## The job the player is leading with now. party_for_queries prefers GameLoop.party and falls back to the snapshot when no live roster is in the tree.
func _lead_job_id() -> String:
	if GameState == null or not GameState.has_method("party_for_queries"):
		return ""
	var rows: Array = GameState.party_for_queries()
	if rows.is_empty():
		return ""
	var idx: int = clampi(int(GameState.party_leader_index), 0, rows.size() - 1)
	var row: Variant = rows[idx]
	if row is Dictionary:
		return str(row.get("job_id", ""))
	return ""


## PUBLIC READ OF THE PRIVATE DETECTOR. TrialRouting needs the same answer world6_chapter3's branch
## step uses, and a second implementation would drift — `_detect_playstyle` stays the only body.
func detect_playstyle() -> String:
	return _detect_playstyle()


func _detect_playstyle() -> String:
	"""Detect the dominant playstyle based on game stats.
	Returns: 'automator', 'manual', 'grinder', 'exploiter', or 'balanced'."""
	var autobattle_ratio: float = 0.0
	var total_battles: int = 0

	if SaveSystem and SaveSystem.autobattle_records:
		var auto_count: int = 0
		for key in SaveSystem.autobattle_records:
			auto_count += SaveSystem.autobattle_records[key].get("count", 0)
		## Tick 418: read GameState.battles_won (the canonical
		## persistent counter) instead of the dead BattleManager
		## reference that never existed — the old read always took
		## the false branch, leaving total_battles = 0 forever. The
		## autobattle-ratio playstyle gating below (>= 20 battles
		## for "automator", > 100 for veteran) silently never fired
		## pre-fix.
		if GameState and GameState.has_method("organic_battles_won"):
			# struktured ruling 2026-07-29: the five party-unlock duels are removed FROM THE RATIO.
			# They stay in battles_won (they are fights the player won, and Records must say so),
			# but they are forced-manual tutorials and say nothing about automation habits. Using
			# the raw total here would put five hand-fought battles in the denominator of a
			# question they do not answer.
			total_battles = GameState.organic_battles_won()
		elif GameState and "battles_won" in GameState:
			total_battles = GameState.battles_won
		if total_battles > 0:
			autobattle_ratio = float(auto_count) / float(total_battles)

	# 2026-07-28: two of the game's FOUR endings could never play. world6_
	# chapter3 branches on all four canon keys, but the old arm order tested
	# VOLUME before RATIO — so above 100 battles only "automator" and
	# "grinder" were reachable, and above 40 only those plus "manual". A
	# player who hand-played the entire game got the grinder ending; a
	# level-3 party twenty minutes in got the exploiter ending.
	#
	# Canon (cowir-story) is explicit that three of the four branches are
	# about PROPORTION and only "ground relentlessly" is a total, so ratio
	# is tested first and volume only separates the mixed-style players.

	# Exploitation is categorical, not proportional — it outranks the ratio
	# arms because it's a fact about HOW they played, at any battle count.
	if _has_exploited_systems():
		return "exploiter"

	# Below the sample floor no proportion is meaningful yet.
	if total_battles < PLAYSTYLE_MIN_SAMPLE:
		return "balanced"

	if autobattle_ratio > PLAYSTYLE_AUTOMATOR_RATIO:
		return "automator"

	if autobattle_ratio < PLAYSTYLE_MANUAL_RATIO:
		return "manual"

	# Mixed style — volume is the only thing left that distinguishes them.
	if total_battles > PLAYSTYLE_GRINDER_BATTLES:
		return "grinder"

	return "balanced"


## Canon "exploited everything" — someone who abused the systems. The meta
## jobs ARE the game's sanctioned exploits, and both markers are save-
## persisted: Necromancer extermination, and corruption (which Scriptweaver's
## modify_constant accrues on every constant edit). The old arm tested
## `total_battles < 40`, which is not exploitation — it is being early.
func _has_exploited_systems() -> bool:
	if not GameState:
		return false
	if "permakilled_monster_types" in GameState and not GameState.permakilled_monster_types.is_empty():
		return true
	if "corruption_effects" in GameState and not GameState.corruption_effects.is_empty():
		return true
	return false


## =====================
## BACKGROUND MANAGEMENT
## =====================

## `live_backdrop`: the map the player stands on stays in view, dimmed and moving, its HUD put away. A Theater replay stands in no such place, so it shows the authored still.
## `speaks_of_daylight`: the words name the sun, so after dark the still is shown instead of a night map.
func _wants_live_backdrop(data: Dictionary) -> bool:
	if _replay or not bool(data.get("live_backdrop", false)):
		return false
	return not (bool(data.get("speaks_of_daylight", false)) and GameState != null and GameState.is_night())


const BACKDROP := "res://assets/cutscene_backdrops/%s.png"
## Paintings that show Castle Harmonia, and the twin without it: nobody sees the castle before Theron's scene (world1_harmonia_after_cave).
const BEFORE_THE_CASTLE := {"harmonia_square": "harmonia_square_early"}


func _still_for_now(bg: String) -> String:
	var early: String = str(BEFORE_THE_CASTLE.get(bg, ""))
	if early == "" or _castle_revealed() or not ResourceLoader.exists(BACKDROP % early):
		return bg
	return early


func _castle_revealed() -> bool:
	if GameState == null:
		return true
	if GameState.has_method("castle_harmonia_revealed"):
		return bool(GameState.call("castle_harmonia_revealed"))
	return GameState.is_story_flag_set("world1_harmonia_after_cave_complete") or GameState.is_world_unlocked(2)


var _in_the_place: bool = false


func _show_the_place() -> bool:
	var stage := _get_live_stage()
	if stage == null:
		return false
	_in_the_place = true
	_stage_hidden.clear()
	_hide_field_hud(stage)
	_background_texture.visible = false
	_background_dim.color.a = PLACE_DIM
	_background_dim.visible = true
	return true


func _try_load_backdrop_image(data: Dictionary) -> bool:
	"""Load the cutscene's backdrop still, assets/cutscene_backdrops/<background>.png.
	Returns true if a backdrop was loaded, false to fall through to capture/gradient.
	The .ogv video backdrops were retired 2026-11-01 (git keeps them); each key is its still."""
	var bg = data.get("background", "")
	if bg == "":
		return false

	var path = BACKDROP % _still_for_now(str(bg))
	if not ResourceLoader.exists(path):
		push_warning("CutsceneDirector: Backdrop not found: %s" % bg)
		return false

	var tex = load(path) as Texture2D
	if tex:
		_background_texture.texture = tex
		_background_texture.visible = true
		_background_dim.color.a = clampf(float(data.get("dim", STILL_DIM)), 0.0, 1.0)  # a painting that is dark already asks for less
		_background_dim.visible = true
		return true

	return false


func _capture_background() -> void:
	"""Capture current viewport as a dimmed backdrop behind cutscene dialogue.
	Falls back to a world-themed gradient if viewport is blank (e.g., prologue before overworld)."""
	var viewport = get_viewport()
	if not viewport:
		_apply_world_gradient()
		return

	# Wait one frame for the viewport to be fully rendered
	await get_tree().process_frame

	var img = VirtualGamepadClass.crop_to_picture(viewport.get_texture().get_image())
	if img:
		# Check if the captured image is mostly black/blank (pre-overworld)
		var sample_colors: Array[Color] = []
		var w = img.get_width()
		var h = img.get_height()
		if w > 0 and h > 0:
			# Sample 9 points across the image
			for sx in [w / 4, w / 2, w * 3 / 4]:
				for sy in [h / 4, h / 2, h * 3 / 4]:
					sample_colors.append(img.get_pixel(sx, sy))

		var total_brightness: float = 0.0
		for c in sample_colors:
			total_brightness += c.r + c.g + c.b
		var avg_brightness = total_brightness / max(sample_colors.size() * 3.0, 1.0)

		if avg_brightness < 0.05:
			# Image is effectively black — use world gradient instead
			_apply_world_gradient()
		else:
			var tex = ImageTexture.create_from_image(img)
			_background_texture.texture = tex
			_background_texture.visible = true
			_background_dim.visible = true
	else:
		_apply_world_gradient()


func _apply_world_gradient() -> void:
	"""Apply a procedural gradient backdrop based on the current cutscene's world."""
	var colors = WORLD_BACKDROP_COLORS.get(_current_world, [Color(0.08, 0.08, 0.12), Color(0.12, 0.12, 0.15)])
	var top_color: Color = colors[0]
	var bottom_color: Color = colors[1]

	# Create a small gradient image and scale it up
	var gradient_height: int = 256
	var gradient_width: int = 2
	var img = Image.create(gradient_width, gradient_height, false, Image.FORMAT_RGBA8)
	for y in range(gradient_height):
		var t = float(y) / float(gradient_height - 1)
		var c = top_color.lerp(bottom_color, t)
		for x in range(gradient_width):
			img.set_pixel(x, y, c)

	var tex = ImageTexture.create_from_image(img)
	_background_texture.texture = tex
	_background_texture.visible = true
	# Don't show dim overlay on procedural gradients — they're already dark
	_background_dim.visible = false


func _step_set_background(step: Dictionary) -> void:
	"""Set a custom backdrop color/gradient mid-cutscene.
	Usage: {"type": "set_background", "color": "#1a2030"}
	   or: {"type": "set_background", "top": "#1a2030", "bottom": "#2a3040"}
	   or: {"type": "set_background", "still": "kings_small_room"}, a cutscene_backdrops picture; the colours beside it are its fallback."""
	_unzoom_painting()
	if step.has("still") and _try_load_backdrop_image({"background": step["still"], "dim": step.get("dim", STILL_DIM)}):
		return
	if step.has("color"):
		var c = Color(step["color"])
		var img = Image.create(2, 2, false, Image.FORMAT_RGBA8)
		img.fill(c)
		_background_texture.texture = ImageTexture.create_from_image(img)
		_background_texture.visible = true
		_background_dim.visible = false
	elif step.has("top") and step.has("bottom"):
		var top_c = Color(step["top"])
		var bottom_c = Color(step["bottom"])
		var img = Image.create(2, 256, false, Image.FORMAT_RGBA8)
		for y in range(256):
			var t = float(y) / 255.0
			var c = top_c.lerp(bottom_c, t)
			img.set_pixel(0, y, c)
			img.set_pixel(1, y, c)
		_background_texture.texture = ImageTexture.create_from_image(img)
		_background_texture.visible = true
		_background_dim.visible = false


## A small animated sprite over a panel scene's backdrop (the Rat King's tiny crown, struktured's easter egg): `prop` names
## a sprite_manifest `prop_art` row (one horizontal strip: frames, fps), `at` is its bottom-centre as a share of the screen
## and `scale` whole pixels. It plays its strip once and holds the last frame until hide_prop or the scene's end. `sfx` is
## played when the strip reaches `sfx_at_frame` (cowir-sfx 24248: a cue on the frame the crown lands, not the one it falls on).
func _step_show_prop(step: Dictionary) -> void:
	var id := str(step.get("prop", ""))
	var row: Dictionary = prop_art(id)
	var path := str(row.get("path", ""))
	if path == "" or not ResourceLoader.exists(path):
		push_warning("[CutsceneDirector] show_prop: no prop_art '%s'" % id)
		return
	_step_hide_prop(step)
	var tex: Texture2D = load(path)
	var count: int = maxi(1, int(row.get("frames", 1)))
	var cell := Vector2(float(tex.get_width()) / float(count), float(tex.get_height()))
	var frames := SpriteFrames.new()
	frames.add_animation(&"once")
	frames.set_animation_loop(&"once", false)
	frames.set_animation_speed(&"once", float(row.get("fps", 8)))
	for i in count:
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(cell.x * float(i), 0.0, cell.x, cell.y)
		frames.add_frame(&"once", atlas)
	var spr := AnimatedSprite2D.new()
	spr.name = "Prop_" + id
	spr.sprite_frames = frames
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.centered = false
	spr.offset = Vector2(-cell.x / 2.0, -cell.y)
	var px: int = maxi(1, int(step.get("scale", 3)))
	spr.scale = Vector2(px, px)
	var at = step.get("at", [0.5, 0.5])
	var share := Vector2(float(at[0]), float(at[1])) if at is Array and at.size() >= 2 else Vector2(0.5, 0.5)
	spr.position = (get_viewport().get_visible_rect().size * share).round()
	add_child(spr)
	move_child(spr, _background_dim.get_index() + 1)
	var cue := str(step.get("sfx", ""))
	if cue != "":
		spr.frame_changed.connect(_prop_frame_cue.bind(spr, cue, int(step.get("sfx_at_frame", 0))))
		if int(step.get("sfx_at_frame", 0)) <= 0:
			_step_play_sfx({"sfx": cue})
	spr.play(&"once")
	_props[id] = spr


func _prop_frame_cue(spr: AnimatedSprite2D, cue: String, at_frame: int) -> void:
	if is_instance_valid(spr) and at_frame > 0 and spr.frame == at_frame:
		_step_play_sfx({"sfx": cue})


func _step_hide_prop(step: Dictionary) -> void:
	var id := str(step.get("prop", ""))
	var old = _props.get(id, null)
	if old != null and is_instance_valid(old):
		old.queue_free()
	_props.erase(id)


## {"type":"show_figure","monster":"chancellor_mordaine","at":[0.5,0.7],"scale":4}: a monster's battle sheet, idling over a panel scene's painting. `at` is its cell's bottom-centre; `pose` plays another of its animations once and holds the end (a beaten boss: "dead"); hide_prop takes it away by the same id.
func _step_show_figure(step: Dictionary) -> void:
	var id := str(step.get("monster", ""))
	var manifest = SpriteList.at("res://data/sprite_manifest.json")
	var row: Dictionary = manifest.get("monster_sheets", {}).get(id, {}) if manifest is Dictionary else {}
	var path := str(row.get("path", ""))
	if path == "" or not ResourceLoader.exists(path):
		push_warning("[CutsceneDirector] show_figure: no monster sheet '%s'" % id)
		return
	_step_hide_prop({"prop": id})
	if _in_the_place and _get_live_stage() != null:  # not a big one and the small one that waits on its tile
		for shape in ["BossMarker*", "MasteriteSilhouette"]:
			for small in _get_live_stage().find_children(shape, "Node2D", true, false):
				if small.visible:
					small.visible = false
					_stage_hidden.append(small)
	var tex: Texture2D = load(path)
	var cell := Vector2(float(row.get("frame_width", 256)), float(row.get("frame_height", 256)))
	var pose := str(step.get("pose", "idle"))
	var idle: Dictionary = row.get("animations", {}).get(pose, row.get("animations", {}).get("idle", {}))
	var frames := SpriteFrames.new()
	frames.add_animation(&"idle")
	frames.set_animation_speed(&"idle", float(row.get("fps", 8)) * 0.5)
	frames.set_animation_loop(&"idle", pose == "idle")
	for i in range(int(idle.get("start", 0)), int(idle.get("end", 0)) + 1):
		var atlas := AtlasTexture.new()
		atlas.atlas = tex
		atlas.region = Rect2(Vector2(cell.x * float(i), 0.0), cell)
		frames.add_frame(&"idle", atlas)
	var spr := AnimatedSprite2D.new()
	spr.name = "Figure_" + id
	spr.sprite_frames = frames
	spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	spr.centered = false
	spr.offset = Vector2(-cell.x / 2.0, -cell.y)
	spr.scale = Vector2.ONE * float(maxi(1, int(step.get("scale", 4))))
	var at = step.get("at", [0.5, 0.7])
	var share := Vector2(float(at[0]), float(at[1])) if at is Array and at.size() >= 2 else Vector2(0.5, 0.7)
	spr.position = (get_viewport().get_visible_rect().size * share).round()
	add_child(spr)
	move_child(spr, _background_dim.get_index() + 1)
	spr.play(&"idle")
	_props[id] = spr


## `appear` seconds on show_figure: it comes out of nothing instead of being there. A skip has it there.
func _step_appear_prop(step: Dictionary) -> void:
	var spr = _props.get(str(step.get("monster", "")), null)
	var duration: float = float(step.get("appear", 0.0))
	if spr == null or not is_instance_valid(spr) or duration <= 0.0 or _skipping:
		return
	spr.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(spr, "modulate:a", 1.0, duration)
	await _await_tween_hold(tween)
	if is_instance_valid(spr):
		spr.modulate.a = 1.0


## {"type":"move_figure","monster":"masterite_tempo_medieval","to":[-0.25,0.76],"duration":0.5}: a figure that is up goes from where it stands to `to`, gathering speed; a share outside 0..1 is off the screen. A skip has it there. `strides` is for somebody who runs on foot: that many hops on the way, with dust at the feet.
func _step_move_figure(step: Dictionary) -> void:
	var spr = _props.get(str(step.get("monster", "")), null)
	var to = step.get("to", null)
	if spr == null or not is_instance_valid(spr) or not to is Array or to.size() < 2:
		return
	var goal: Vector2 = (get_viewport().get_visible_rect().size * Vector2(float(to[0]), float(to[1]))).round()
	var duration: float = float(step.get("duration", 0.5))
	if duration > 0.0 and not _skipping:
		var tween := create_tween()
		tween.tween_property(spr, "position", goal, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		var strides: int = maxi(0, int(step.get("strides", 0)))
		var ground: float = spr.offset.y
		var feet: Vector2 = _feet_of(spr) if strides > 0 else Vector2.ZERO
		var dust: CPUParticles2D = _kick_up_dust(spr, feet) if strides > 0 else null
		if strides > 0:
			tween.bind_node(spr)  # a scene cut off in the middle of a run takes the hops with it
			tween.parallel().tween_method(func(gone: float):
				if is_instance_valid(spr):
					spr.offset.y = ground - STRIDE_HOP * absf(sin(gone * PI * strides))
				if is_instance_valid(dust) and is_instance_valid(spr):
					dust.position = spr.position + feet
			, 0.0, 1.0, duration)
		await _await_tween_hold(tween)
		if is_instance_valid(spr):
			spr.offset.y = ground
		if is_instance_valid(dust):  # a cut-off scene has freed it, and Godot refuses a freed argument at the call
			_let_dust_settle(dust)
	if is_instance_valid(spr):
		spr.position = goal


## From a figure's place (its cell's bottom-centre) to its feet: a battle sheet leaves empty rows under them.
func _feet_of(spr: AnimatedSprite2D) -> Vector2:
	var tex: Texture2D = spr.sprite_frames.get_frame_texture(&"idle", 0)
	var img: Image = tex.get_image() if tex != null else null
	if img == null:
		return Vector2.ZERO
	return Vector2(0, float(img.get_used_rect().end.y - img.get_height()) * spr.scale.y)


## The dust a running figure leaves: it stays where it was kicked up, so the figure outruns it.
func _kick_up_dust(spr: Node2D, feet: Vector2) -> CPUParticles2D:
	var dust := CPUParticles2D.new()
	dust.name = "Dust"
	dust.local_coords = false
	dust.amount = 22
	dust.lifetime = 0.6
	dust.explosiveness = 0.35
	dust.randomness = 0.8
	dust.lifetime_randomness = 0.5
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.emission_rect_extents = Vector2(64, 9)
	dust.direction = Vector2.UP
	dust.spread = 60.0
	dust.gravity = Vector2(0, 40)
	dust.initial_velocity_min = 12.0
	dust.initial_velocity_max = 90.0
	dust.scale_amount_min = 6.0
	dust.scale_amount_max = 24.0
	dust.color = Color(0.8, 0.69, 0.52, 0.75)
	var thins := Gradient.new()
	thins.set_color(0, Color.WHITE)
	thins.set_color(1, Color(1, 1, 1, 0))
	dust.color_ramp = thins
	dust.position = spr.position + feet
	add_child(dust)
	move_child(dust, spr.get_index())
	_props["dust"] = dust
	return dust


func _let_dust_settle(dust: CPUParticles2D) -> void:
	dust.emitting = false
	if _skipping:
		dust.queue_free()
		return
	var settle := dust.create_tween()
	settle.tween_interval(dust.lifetime)
	settle.tween_callback(dust.queue_free)


## `fade` seconds on hide_prop: it goes out slowly instead of blinking away. A skip ends it.
func _step_fade_prop(step: Dictionary) -> void:
	var spr = _props.get(str(step.get("prop", "")), null)
	var duration: float = float(step.get("fade", 0.0))
	if spr == null or not is_instance_valid(spr) or duration <= 0.0 or _skipping:
		return
	var tween := create_tween()
	tween.tween_property(spr, "modulate:a", 0.0, duration)
	await _await_tween_hold(tween)


## {"type":"zoom_background","to":[0.67,0.28],"scale":4.0,"duration":2.2}: the painting comes nearer until the point `to` (a share of the screen) is at its middle. The next set_background or the scene's end undoes it.
func _step_zoom_background(step: Dictionary) -> void:
	var at = step.get("to", [0.5, 0.5])
	var share := Vector2(float(at[0]), float(at[1])) if at is Array and at.size() >= 2 else Vector2(0.5, 0.5)
	var scale_to: float = clampf(float(step.get("scale", 2.0)), 1.0, 8.0)
	var duration: float = float(step.get("duration", 1.0))
	_background_texture.pivot_offset = _background_texture.size * share
	if _skipping or duration <= 0.0:
		_zoom_painting(1.0, share, scale_to)
		return
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_method(_zoom_painting.bind(share, scale_to), 0.0, 1.0, duration)
	await _await_tween_hold(tween)
	if _skipping:
		_zoom_painting(1.0, share, scale_to)


func _zoom_painting(k: float, share: Vector2, scale_to: float) -> void:
	_background_texture.scale = Vector2.ONE * lerpf(1.0, scale_to, k)
	_background_texture.position = _background_texture.size * (Vector2(0.5, 0.5) - share) * k


func _unzoom_painting() -> void:
	_background_texture.scale = Vector2.ONE
	_background_texture.position = Vector2.ZERO


const GLIMPSE_SEC := 0.14
const GLIMPSE_GAP_SEC := 0.45


## {"type":"glimpse","still":"maple_heights_street","times":2}: another place shows through the walls for an instant, then the scene is as it was. Reduce Flashes gets one long look instead of a flicker.
func _step_glimpse(step: Dictionary) -> void:
	var path: String = BACKDROP % str(step.get("still", ""))
	if _skipping or not ResourceLoader.exists(path):
		return
	var was := [_background_texture.texture, _background_texture.visible, _background_dim.visible]
	var calm: bool = flashes_reduced()
	for i in (1 if calm else clampi(int(step.get("times", 2)), 1, 3)):
		if i > 0:
			await _sleep(GLIMPSE_GAP_SEC)
		_background_texture.texture = load(path)
		_background_texture.visible = true
		_background_dim.visible = false
		await _sleep(1.0 if calm else GLIMPSE_SEC)
		_background_texture.texture = was[0]
		_background_texture.visible = was[1]
		_background_dim.visible = was[2]


static func prop_art(id: String) -> Dictionary:
	var manifest = SpriteList.at("res://data/sprite_manifest.json")
	var rows = (manifest as Dictionary).get("prop_art", {}) if manifest is Dictionary else {}
	var row = (rows as Dictionary).get(id, {}) if rows is Dictionary else {}
	return row if row is Dictionary else {}


func _clear_background() -> void:
	"""Hide the background capture."""
	for id in _props.keys():
		if is_instance_valid(_props[id]):
			_props[id].queue_free()
	_props.clear()
	_unzoom_painting()
	_background_texture.visible = false
	_background_dim.visible = false
	_background_dim.color.a = STILL_DIM
	_background_texture.texture = null


## =====================
## DIALOGUE MANAGEMENT
## =====================

func _get_or_create_dialogue() -> Node:
	if _dialogue and is_instance_valid(_dialogue):
		return _dialogue

	var CutsceneDialogueClass = load("res://src/cutscene/CutsceneDialogue.gd")
	_dialogue = CutsceneDialogueClass.new()
	_dialogue.people_of_world = _people_of_world
	_dialogue.line_shown.connect(_on_line_shown)
	add_child(_dialogue)
	return _dialogue


## =====================
## SKIP SYSTEM
## =====================

func _on_remote_back() -> void:
	# A pop is left to the Escape that follows: skipping it here frees input first, and that Escape then opens the field menu.
	if not _active or _skipping or _battle_in_flight or _pop:
		return
	# This Back only closes the backlog or calls off a thinking wait, so it says nothing about the scene.
	if _dialogue and is_instance_valid(_dialogue) and (_dialogue.is_backlog_open() or _dialogue.is_thinking()):
		_back_again_left = 0.0
		return
	if _back_again_left > 0.0:
		_back_again_left = 0.0
		_trigger_skip()
		return
	_skip_hint_left = 0.0
	_back_again_left = BACK_AGAIN_SEC


func _trigger_skip() -> void:
	_skipping = true
	_skip_indicator.visible = false
	# A key-item reveal in flight fades out now — the player asked to skip, and the item is already granted.
	if _key_item_popup and is_instance_valid(_key_item_popup) and _key_item_popup.has_method("dismiss"):
		_key_item_popup.dismiss()

	# Dismiss any active dialogue
	if _dialogue and is_instance_valid(_dialogue) and _dialogue.visible:
		_dialogue.skip_all()
	# A choice in flight resolves as cancelled, which _step_choice maps to option 1 — the same answer the skip path gives.
	if _choice_menu and is_instance_valid(_choice_menu) and _choice_menu.has_method("dismiss"):
		_choice_menu.dismiss()

	cutscene_skipped.emit(_cutscene_id)


## =====================
## PLAYER INPUT BLOCKING
## =====================

func _freeze_player() -> void:
	# Canonical gate FIRST: set_can_move relies on MapSystem.get_player(), which is null on overworld scenes — A-presses leaked to save points + NPC dialogue mid-cutscene (struktured playtest 2026-07-11).
	var ilm = get_tree().root.get_node_or_null("InputLockManager")
	if ilm:
		ilm.push_lock("cutscene")
		_holds_input_lock = true
	var player = MapSystem.get_player() if MapSystem else null
	if player and player.has_method("set_can_move"):
		player.set_can_move(false)


func _unfreeze_player() -> void:
	var ilm = get_tree().root.get_node_or_null("InputLockManager")
	if ilm:
		ilm.pop_lock("cutscene")
	_holds_input_lock = false
	var player = MapSystem.get_player() if MapSystem else null
	if player and player.has_method("set_can_move"):
		player.set_can_move(true)


## =====================
## LETTERBOX HELPERS
## =====================

func _apply_letterbox(show: bool) -> void:
	var screen_size = get_viewport().get_visible_rect().size
	if show:
		_letterbox_top.position.y = 0
		_letterbox_bottom.position.y = screen_size.y - LETTERBOX_HEIGHT
	else:
		_letterbox_top.position.y = -LETTERBOX_HEIGHT
		_letterbox_bottom.position.y = screen_size.y
	_letterbox_visible = show


## =====================
## CUTSCENE LIFECYCLE
## =====================

## For unrunnable states (missing duel PC), not player skips — see _aborted var note
func abort_current(reason: String) -> void:
	if not _active:
		return
	_aborted = true
	push_error("CutsceneDirector: '%s' aborted — %s (completion flag NOT set; will replay when runnable)" % [_cutscene_id, reason])


func last_finished_was_aborted() -> bool:
	return _last_finished_aborted


## The PC job of every battle step in the scene, however nested — what GameLoop must field before starting it.
func battle_duelists(cutscene_id: String) -> Array:
	var out: Array = []
	_collect_duelists(_load_cutscene_data(cutscene_id), out)
	return out


func _collect_duelists(node: Variant, out: Array) -> void:
	if node is Dictionary:
		if str(node.get("type", "")) == "battle" and node.get("combatants", []) is Array and not (node["combatants"] as Array).is_empty():
			out.append(str(node["combatants"][0]))
		for v in (node as Dictionary).values():
			_collect_duelists(v, out)
	elif node is Array:
		for v in node:
			_collect_duelists(v, out)


## A player skip tears the scene down in one frame — backdrop, puppets and dialogue vanish at once. Dip through black across the cut so the snap reads as intentional.
const SKIP_DIP_OUT_SEC: float = 0.12
const SKIP_DIP_IN_SEC: float = 0.25


## Set while a finished scene's black waits for the scene chained after it: its first visible step either fades (keeps it) or clears it.
var _black_held_for_chain: bool = false
## Steps that put nothing on screen, so a held black stays up through them.
const STEPS_THAT_SHOW_NOTHING := ["stop_music", "resume_music", "play_music", "play_sfx", "set_flag"]
## A scene that ends on black lifts it at this pace once nothing chains, instead of snapping to the map.
const END_ON_BLACK_FADE_IN_SEC: float = 0.5


func _fade_effects_rect(to_alpha: float, sec: float) -> void:
	_effects_rect.visible = true
	var t := create_tween()
	t.tween_property(_effects_rect, "color", Color(0, 0, 0, to_alpha), sec)
	while is_instance_valid(t) and t.is_valid() and t.is_running():
		await get_tree().process_frame
	_effects_rect.color = Color(0, 0, 0, to_alpha)


func _end_cutscene() -> void:
	_black_held_for_chain = false  # a chained scene that showed nothing leaves the black to the ended_black check below
	var dip: bool = _skipping and not _aborted and is_inside_tree() and not _pop  # a pop never cut away, so its skip has no cut to hide
	var ended_black: bool = _effects_rect != null and _effects_rect.visible and _effects_rect.color.a >= 0.99
	var hold_black: bool = ended_black and not dip and not _aborted and is_inside_tree() and not _pop  # an authored fade_to_black nothing lifted
	if dip:
		await _fade_effects_rect(1.0, SKIP_DIP_OUT_SEC)

	# Hide letterbox if still showing
	if _letterbox_visible:
		await _step_letterbox_out({"duration": 0.3 if not _skipping else 0.0})

	# Clear effects and background (under black when dipping — the rect is the curtain until the fade-in below)
	if not dip and not hold_black:
		_effects_rect.visible = false
		_effects_rect.color = Color(0, 0, 0, 0)
	_clear_background()
	_in_the_place = false

	# Destroy dialogue
	if _dialogue and is_instance_valid(_dialogue):
		_dialogue.queue_free()
		_dialogue = null

	# Restore player control
	_unfreeze_player()

	# Restore pre-cutscene music if it was playing and the cutscene stopped it.
	# Goes through restore_music_state so an AREA bed comes back via
	# play_area_music (which re-derives world/interior variants) rather than a
	# raw track name, and so a map-set bed restores at all.
	if _music_carries_on and not _aborted:
		_bed_owed_by_the_next = _pre_cutscene_music
	elif not _pre_cutscene_music.is_empty() and SoundManager:
		SoundManager.restore_music_state(_pre_cutscene_music)
	elif _music_after_area != "" and not _music_stopped_by_step and not _replay:
		_crossfade_to_area_after(_music_after_area)
	_pre_cutscene_music = {}
	_music_after_area = ""

	# Defensive: tear down the HUD timer if a cutscene ended without firing
	# a matching stop_timer (skip path or malformed cutscene script). Without
	# this, a lingering _timer_label would float over post-cutscene gameplay.
	_clear_timer_hud()

	# Staged-mode teardown: puppets, hidden nodes, camera. Idempotent no-op for overlay scenes.
	_end_staging()

	# Seen ledger: a real, unaborted play (skipped counts — the player chose to pass it) marks the scene replayable in the gallery, which no flag heuristic could do for the 21 scenes that set none.
	if not _aborted and not _replay and _cutscene_id != "" and GameState and "game_constants" in GameState:
		GameState.game_constants[SEEN_KEY_PREFIX + _cutscene_id] = true

	# Snapshot then clear BEFORE the emit. Otherwise: a listener that
	# synchronously chains into the next cutscene (e.g. prologue → chapter1
	# via GameLoop._on_prologue_finished) sets _cutscene_id to the new id
	# inside the emit's stack, but as soon as the listener yields on an
	# await, control returns here and `_cutscene_id = ""` below would
	# clobber the chained id. Snapshot + clear-first fixes that — when the
	# listener runs, our member vars are already in the "between
	# cutscenes" state and any new play_cutscene gets to fully own them.
	var finished_id: String = _cutscene_id
	_last_finished_aborted = _aborted
	_replay = false
	_active = false
	if not dip and not hold_black:
		visible = false
	_cutscene_id = ""
	_skipping = false
	_battle_in_flight = false
	_aborted = false
	_black_held_for_chain = hold_black  # set BEFORE the emit, so a chained scene's first step sees it
	cutscene_finished.emit(finished_id)
	if is_inside_tree():
		get_tree().create_timer(TIPS_BACK_SEC).timeout.connect(_say_what_was_given)
		get_tree().create_timer(TIPS_BACK_SEC).timeout.connect(TutorialHints.give_back)  # late enough for a chained scene to take the stage first
	if not _active and not _bed_owed_by_the_next.is_empty():  # nothing was chained to carry the song into
		SoundManager.restore_music_state(_bed_owed_by_the_next)
		_bed_owed_by_the_next = {}
	if hold_black:
		if not _active:
			_black_held_for_chain = false
			await _fade_effects_rect(0.0, END_ON_BLACK_FADE_IN_SEC)
			if not _active:
				_effects_rect.visible = false
				visible = false
		return
	# The fade-in runs AFTER the emit, and only if no listener chained a new scene into this layer.
	if dip and not _active:
		await _fade_effects_rect(0.0, SKIP_DIP_IN_SEC)
		if not _active:
			_effects_rect.visible = false
			visible = false


## =====================
## DATA LOADING
## =====================

func _load_cutscene_data(cutscene_id: String) -> Dictionary:
	var path = "res://data/cutscenes/%s.json" % cutscene_id
	if not FileAccess.file_exists(path):
		push_error("CutsceneDirector: Cutscene file not found: %s" % path)
		return {}

	var file = FileAccess.open(path, FileAccess.READ)
	if not file:
		push_error("CutsceneDirector: Failed to open: %s" % path)
		return {}

	var json = JSON.new()
	var error = json.parse(file.get_as_text())
	file.close()

	if error != OK:
		push_error("CutsceneDirector: JSON parse error in %s: %s" % [path, json.get_error_message()])
		return {}

	# Out-of-family loud-fail gap: pre-fix this silently swallowed a
	# non-Dict root (e.g. someone wraps the cutscene in an Array by
	# mistake, or a corrupted file parses as a string). play_cutscene
	# would then receive {} and silently no-op the whole cutscene,
	# leaving the story flag uncompleted forever — the same loop class
	# tick 12 had to back-fill for the rat king flag.
	if not (json.data is Dictionary):
		push_error("CutsceneDirector: %s parsed but root is not a Dictionary (type=%s) — cutscene will not play" % [path, typeof(json.data)])
		return {}

	return json.data


## Tick 471: cutscene→battle→resume step type for the Spotlight Duels
## directive. Runs a solo-duel battle inline in the cutscene, retrying
## on defeat by default. Step schema:
##   {"type":"battle","combatants":["<pc_job_id>"],"enemies":["<mob_id>"],
##    "on_defeat":"retry"|"fail_forward"|"skip",
##    "music":"<track>", "background":"<terrain>"}
## Delegates to GameLoop.start_solo_battle which benches all but the
## spotlight PC, awaits BattleManager.battle_ended, and returns
## "victory" | "defeat". The retry loop lives HERE (not in GameLoop) so
## the cutscene stays paused across attempts and the intro cutscene
## never replays (matches cowir-story's UX requirement, msg 1931 #4).
func _step_battle(step: Dictionary) -> void:
	if _replay:  # a duel is not replayable from the gallery — the scene continues as it did after the win
		return
	var combatants: Array = step.get("combatants", [])
	var enemies: Array = step.get("enemies", [])
	var on_defeat: String = str(step.get("on_defeat", "retry"))
	var opts: Dictionary = {
		"music": str(step.get("music", "")),
		"background": str(step.get("background", "")),
	}
	## Tick 472: thread the step's custom win_condition (if any)
	## through GameLoop.start_solo_battle → BattleManager. Shape:
	## {"type": "survive_turns"|"status_threshold", "value": int,
	## "status": String}. Cutscene author drops it inline on the
	## battle step; empty {} = default HP-zero (backwards compat).
	if step.has("win_condition") and step["win_condition"] is Dictionary:
		opts["win_condition"] = (step["win_condition"] as Dictionary).duplicate()
	if combatants.is_empty() or enemies.is_empty():
		push_warning("CutsceneDirector: battle step missing combatants or enemies — skipping")
		return
	var game_loop: Node = get_node_or_null("/root/GameLoop")
	if game_loop == null or not game_loop.has_method("start_solo_battle"):
		push_warning("CutsceneDirector: GameLoop.start_solo_battle unavailable — cutscene battle step skipped")
		return
	var attempts := 0
	while true:
		# CutsceneDirector (layer 95) + CutsceneDialogue (96) render OVER the BattleScene (layer 0) —
		# without hiding, the spotlight battle plays under the cutscene UI and the player can't see it.
		var dialogue_was_visible: bool = _dialogue != null and is_instance_valid(_dialogue) and _dialogue.visible
		visible = false
		if _dialogue != null and is_instance_valid(_dialogue):
			_dialogue.visible = false
		_battle_in_flight = true
		## Spec 2026-06-30: the intro plays on the first attempt only; a retry drops straight to battle.
		if attempts > 0 and GameState:
			GameState.boss_intro_cutscene_for = str(enemies[0])
		attempts += 1
		var result: String = await game_loop.start_solo_battle(str(combatants[0]), str(enemies[0]), opts)
		_battle_in_flight = false
		TutorialHints.hold_for(self)
		_forget_retry_intro_note(str(enemies[0]))
		visible = true
		# Restore what was found: all five duel scenes narrate before they fight, so a hardcoded true re-opened the closed box over the win and over the retry sting.
		if _dialogue != null and is_instance_valid(_dialogue):
			_dialogue.visible = dialogue_was_visible
		if result == "victory":
			if _in_the_place and _get_live_stage() != null:
				_hide_field_hud(_get_live_stage())  # the duel handed back a rebuilt map
			return
		if result != "defeat":
			# not retryable and must not complete-flag, or the duel gate never re-fires
			abort_current("battle step cannot run (result '%s')" % result)
			return
		match on_defeat:
			"retry":
				# struktured 2026-12-02: "instead of forcing player to keep doing the fight".
				# A loss used to sting and loop straight back in; there was no way out, which is the soft lock.
				# Offer Retry or Return to last save (Title if no save) and only relaunch on an explicit Retry.
				var choice: String = ""
				if game_loop.has_method("offer_spotlight_loss_choice"):
					choice = str(await game_loop.offer_spotlight_loss_choice())
				if choice != "retry":
					# Missing method or any non-retry answer must leave the duel — never default to another attempt.
					var why: String = "spotlight loss with no exit choice"
					if choice == "continue":
						why = "player returned to last save from the spotlight"
					elif choice == "title":
						why = "player left the spotlight for the title"
					abort_current(why)
					if game_loop.has_method("take_spotlight_loss_exit"):
						game_loop.take_spotlight_loss_exit(choice)
					return
				# Silent 0.9s read as a glitch (struktured playtest 2026-07-12); sting: SFX + shake + red flash → black on the director's effects rect.
				await _play_spotlight_retry_sting()
				continue
			"fail_forward", "skip":
				return
			_:
				# A typo here used to retry forever. Same rule as "retry": the player has to choose to go again, or they leave.
				push_warning("CutsceneDirector: unknown on_defeat '%s' — offering the same exit as retry, not looping" % on_defeat)
				var typo_choice: String = ""
				if game_loop.has_method("offer_spotlight_loss_choice"):
					typo_choice = str(await game_loop.offer_spotlight_loss_choice())
				if typo_choice == "retry":
					await _play_spotlight_retry_sting()
					continue
				abort_current("unknown on_defeat '%s'" % on_defeat)
				if game_loop.has_method("take_spotlight_loss_exit"):
					game_loop.take_spotlight_loss_exit(typo_choice)
				return


## A refused retry never spawned, so nothing consumed its note; it must not silence a later fight's intro.
func _forget_retry_intro_note(enemy_id: String) -> void:
	if GameState and GameState.boss_intro_cutscene_for == enemy_id:
		GameState.boss_intro_cutscene_for = ""


## Spotlight-duel defeat sting: replace the silent 0.9s wait so the retry doesn't feel like a bug. Red flash → black on the director's own _effects_rect (auto-hides when the director hides at loop top), plus defeat SFX + screen shake. Reset after the tween so the aftermath (visible=true after next battle) isn't covered by leftover opaque.
func _play_spotlight_retry_sting() -> void:
	if SoundManager:
		## MEASURED 2026-09-11: on the battle player, round_ap_gain replaced this 3.0s sting — the
		## retry battle starts ~0.7s in, so the cue meant to stop a retry feeling like a bug was
		## itself cut a third of the way through. Same class as the group flourish and the voice
		## lines; play_flourish owns a player the battle channel cannot reach.
		SoundManager.play_flourish("defeat")
	if EffectSystem:
		EffectSystem._trigger_screen_shake(8.0, 0.35)
	if _effects_rect == null or not is_instance_valid(_effects_rect):
		await get_tree().create_timer(0.7).timeout
		return
	_effects_rect.visible = true
	var peak := Color(0.0, 0.0, 0.0, 0.0) if flashes_reduced() else Color(0.75, 0.05, 0.05, 0.0)  # Reduce Flashes: no red peak, same fade to black
	_effects_rect.color = peak
	var tw := create_tween()
	tw.tween_property(_effects_rect, "color:a", 0.0 if flashes_reduced() else 0.55, 0.15)
	tw.tween_interval(0.25)
	tw.tween_property(_effects_rect, "color", Color(0.0, 0.0, 0.0, 1.0), 0.30)
	await tw.finished
	_effects_rect.color = Color(1, 1, 1, 0)
	_effects_rect.visible = false
