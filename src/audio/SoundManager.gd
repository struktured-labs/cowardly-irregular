extends Node
class_name SoundManagerClass

## SoundManager - Central audio system for battle and UI sounds
## Generates procedural 8-bit style sounds and manages audio playback

# Audio players for different channels
var _ui_player: AudioStreamPlayer
var _exp_tick_player: AudioStreamPlayer  # dedicated voice: the EXP-bar metronome must not be cut by a menu blip, and a big bump's mid+hi layer must not replace itself on _ui_player
var _exp_tick_layer_player: AudioStreamPlayer  # the richer layer for a drastic bump; one shared pair, never one player per card
var _battle_player: AudioStreamPlayer
var _death_player: AudioStreamPlayer  # dedicated voice: death cries survive the next action's sounds (2026-08-18)
var _footstep_player: AudioStreamPlayer  # dedicated voice: a step cut every UI cue longer than a step (2026-09-11)
var _flourish_player: AudioStreamPlayer  # dedicated voice: a group attack's own hits were cutting its cue (2026-09-11)
## A signature/glory sequence's per-phase beats, round-robin so one beat's tail is not cut by the next (cowir-main 21676).
const SEQUENCE_BEAT_VOICES := 3
var _beat_players: Array[AudioStreamPlayer] = []
var _beat_next: int = 0
var _beat_frame_keys: Dictionary = {}
var _voice_player: AudioStreamPlayer  # dedicated voice: party lines are SECONDS long and every menu blip on _ui_player cut them (2026-09-11)
var _line_player: AudioStreamPlayer  # dedicated voice: a recorded dialogue line (boss/NPC); never the party voice player, which the victory slam shares
var last_vocal_sfx_key: String = ""  ## test hook: last nonverbal SFX routed beside/instead of a voiced line
var last_vocal_sfx_at: String = ""
var _trailing_vocal_sfx: String = ""
var _line_owner_id: int = 0
var _line_ducked: bool = false
var _alert_player: AudioStreamPlayer  # dedicated voice: the autogrind stop sting replaced the stop-REASON cue on _ui_player in the same frame, so an automatic stop never said why (2026-11-13)
var _jingle_player: AudioStreamPlayer  # dedicated voice: the quest-accept ditty died on the next line's menu_select on _ui_player and sat at -16 dB under the bed (2026-11-02, struktured: "didn't hear an accept quest ditty")
var _pickup_player: AudioStreamPlayer  # dedicated voice: a reward cue always follows the action that earned it, and replaced it on _ui_player (2026-09-12)
var _bank_player: AudioStreamPlayer  # dedicated voice: full_bank_unleash replaced advance_flourish_5 in the same frame, every full bank (2026-09-14)
var _refuse_player: AudioStreamPlayer  # dedicated voice: a refused Advance press lands while the job's 3s fifth rung is still ringing (2026-09-14)
var _weather_player: AudioStreamPlayer  # dedicated voice: a 4s thunder clap shared the channel every attack hit lands on (2026-09-18)
var _ability_player: AudioStreamPlayer
var _cutscene_player: AudioStreamPlayer  # dedicated voice: _advance_dialogue plays menu_select on _ui_player every press, so a cutscene's own cue died on the next line turn (2026-10-14)
var _cutscene_tail_player: AudioStreamPlayer  # the cue BEFORE the newest keeps sounding here, so a card's stinger outlives the sword draw three steps later
var _victory_player: AudioStreamPlayer  # dedicated voice: victory_slam replaced the 0.99s victory_stinger on _battle_player in the SAME frame — 100% of it lost in W1/W2, whose beds have no agreed downbeat (2026-10-14)
## Per-cue tracing. FULL tracing is off by default: it was 27-41% of struktured's play logs (4,175-5,998
## lines a session, measured 2026-10-05), burying the errors those logs exist to surface.
## `COWIR_SFX_LOG_CUES=1` or setting this true restores every line.
var log_cues: bool = false
## ...but each cue still logs its FIRST few plays, because a cue line is a LOCATOR, not just noise:
## @cowir-overworld found a lever/physics crash from a single `surprised_chime` line (one emitter, so
## the line was the stack frame) after the error alone was not enough. Measured over his three logs:
## a cap of 3 keeps 1,336 of 12,899 cue lines (10%) and EVERY cue still appears — 218-264 distinct
## cues per session. A derived "single-emitter cues always log" list was the other candidate and is
## worse twice over: the busiest single-emitter cues are per-turn UI (player_turn 381, defer 113),
## useless as locators, and a list drifts from what it enumerates with nothing to notice.
## ⚠️ This buys a CENSUS of what fired, not a timeline: a cue past its cap is silent, so for a
## sequence near a specific failure set COWIR_SFX_LOG_CUES=1 and get every line.
const CUE_LOG_FIRST_N: int = 3
## Bounded by the distinct cue keys the session touches (218-264 measured), never cleared on purpose:
## "first N per session" is the contract, and clearing it mid-session would re-open the flood.
var _cue_log_counts: Dictionary = {}


## True while this cue is still inside its per-session quota, or when full tracing is on.
func _should_log_cue(cue_key: String) -> bool:
	if log_cues:
		return true
	var n: int = int(_cue_log_counts.get(cue_key, 0)) + 1
	_cue_log_counts[cue_key] = n
	return n <= CUE_LOG_FIRST_N
var _music_player: AudioStreamPlayer
var _music_player_b: AudioStreamPlayer  # Second player for crossfade
var _ambient_player: AudioStreamPlayer  # Looping weather/environment ambience
var _sub_player: AudioStreamPlayer  # Crit sub-layer only; separate so the thud LAYERS under the hit instead of replacing it on _battle_player
var _second_hit_player: AudioStreamPlayer  # dedicated voice: the Rogue's bolt lands within 0.22 s of the dagger outside spotlight pace and replaced it on _battle_player, so two hits sounded as one (2026-11-13)
var _strike_player: AudioStreamPlayer  # dedicated voice: the elemental strike voice is authored to ride OVER the weapon hit, and replaced it on _battle_player (2026-09-16)
var _flash_player: AudioStreamPlayer  # dedicated voice: the weakness stinger fires same-frame with the hit by design, so the hit always replaced it (2026-09-16)
var _current_ambient_key: String = ""
var _ambient_trim_db: float = 0.0  # the playing bed's trim on top of AMBIENT_OFFSET_DB; 0 for weather and every non-soundscape bed
var _soundscape: AmbientSoundscape  # bed + scheduled one-shots for places with a recipe in data/ambient_recipes.json
var _crossfade_tween: Tween = null
var _solo_lift: SoloLift = null
var _solo_pairs: Dictionary = {}
## The SAME tween when a fade-OUT owns it, so "is the bed on its way to silence" is derived from a live object rather than latched in a bool every kill() site would have to clear.
var _fade_out_tween: Tween = null

# Music state
var _music_playing: bool = false
var _current_music: String = ""
var _stinger_resume_state: Dictionary = {}  # Full state to restore after a stinger — a bare track id cannot describe AREA music
const CROSSFADE_DURATION: float = 0.5  # Seconds for crossfade
var _music_base_db: float = -12.0  # Base volume for music (overwritten by set_music_volume)
const AMBIENT_OFFSET_DB: float = -16.0  # ambient (weather/room tone) sits this far below music, tracking the slider — was -8; struktured 2026-09-07 "some water or rain sound… too loud"
# Music ceiling: at slider=100%, music plays at MUSIC_VOLUME_CEILING_DB.
# -10 dB sits music well below the SFX peak so battle hits and footstep
# clips stay audible. User feedback (2026-05-02): -6 dB still felt too
# loud relative to SFX, dropped to -10 dB. Slider scales below this.
const MUSIC_VOLUME_CEILING_DB: float = -10.0

# Per-channel SFX base offsets — restored when set_sfx_volume(1.0) is called.
# These shape the mix: menu blips quiet, battle hits prominent, abilities mid.
const SFX_UI_BASE_DB: float = -16.0      # Menu blips: present but below music
const SFX_BATTLE_BASE_DB: float = -6.0   # Battle SFX: punchy alongside music
const SFX_ABILITY_BASE_DB: float = -12.0 # Ability SFX: same level as music
# NOTE: ambient has NO base const here on purpose — it is not an SFX channel.
# _ambient_player tracks the MUSIC slider at _music_base_db + AMBIENT_OFFSET_DB
# (set_music_volume, not set_sfx_volume). To retune ambience, change that offset.

# Night-music bus: music players route through this so the day/night system
# can toggle a low-pass + reverb "nocturnal" filter on all playing music
# without touching individual tracks. Effects default DISABLED; a GameState
# is_night listener flips set_night_music_effects(true) at dusk-→-night.
# Values chosen for "distant/hushed" without being murky — LPF cutoff still
# lets bass and low-mids through, reverb tail is short so battle music stays
# tight if a caller elects to nightify it.
const MUSIC_NIGHT_BUS: String = "MusicNight"
## struktured reported this as "muffled … did u lower the music volume?" —
## it was 1500 Hz, which removes everything above it: cymbals, string
## harmonics, the top of a harpsichord. That is a behind-a-door effect, not a
## nocturnal one. Measured: 1500 Hz costs 3.05 dB of total level, 7000 Hz costs
## 2.79 dB — so the muffled character bought 0.26 dB and nothing else.
## Keep this well above the ~4 kHz region where presence lives.
const NIGHT_LPF_CUTOFF_HZ: float = 7000.0
const NIGHT_REVERB_WET: float = 0.15
const NIGHT_REVERB_ROOM_SIZE: float = 0.55
const NIGHT_AMBIENCE_KEY: String = "night_crickets_wind"

# Duck-music bus: sits downstream of MusicNight (MusicPlayers → MusicNight →
# MusicDuck → Master). Modal dialogue pulls music -6dB during CutsceneDialogue
# / NPCDialogue show/hide (cowir-cutscenes wires the API into their panels).
# Battle speech bubbles do NOT duck (per cowir-main msg 2700 — they're
# seasoning, not conversation). Composes with night filter + slider volume
# because it's a downstream bus, not a write to _music_player.volume_db.
const MUSIC_DUCK_BUS: String = "MusicDuck"
const DUCK_TARGET_DB: float = -6.0
const DUCK_TAPER_TIME: float = 0.25
## Kill duck: cowir-main's envelope (-4dB / 50ms attack / 400ms release) — a beat, not a dropout. Slot 1 keeps it off dialogue's slot 0 so the two compose instead of overwriting.
const KILL_DUCK_EFFECT_SLOT: int = 1
const KILL_DUCK_TARGET_DB: float = -4.0
const KILL_DUCK_ATTACK_TIME: float = 0.05
const KILL_DUCK_RELEASE_TIME: float = 0.4
## Jingle duck: its own Amplify (slot 2) so it composes with the dialogue duck (slot 0, held during the
## giver's accept lines) and the kill duck (slot 1) instead of killing their tweens.
const JINGLE_DUCK_EFFECT_SLOT: int = 2
const JINGLE_DUCK_TARGET_DB: float = -8.0
const JINGLE_DUCK_ATTACK_TIME: float = 0.08
const JINGLE_DUCK_RELEASE_TIME: float = 0.6
## Charge duck (main 23917), slot 3 beside dialogue 0 / kill 1 / jingle 2: ONE depth constant, his ear decides it.
const CHARGE_DUCK_EFFECT_SLOT: int = 3
const CHARGE_DUCK_TARGET_DB: float = -4.0
const CHARGE_DUCK_ATTACK_TIME: float = 0.6
const CHARGE_DUCK_RELEASE_TIME: float = 0.35
const JINGLE_PLAYER_BASE_DB: float = -8.0
## Crit sub-layer: sits UNDER the existing crit cue (which already carries pitch/echo identity in its OGG) so crits land in the chest without doubling the transient.
const CRIT_THUD_FREQ: float = 62.0
const CRIT_THUD_DURATION: float = 0.18
const CRIT_THUD_TRIM_DB: float = -4.0
## Death punctuation (struktured 2026-08-20: "cant hear the sfx when a monster dies"). The +6 dB boost and the thud were measured on the retired gentle scorch ("no bass no tones", mean -22.8 dB, level with a plain hit at -21.8). That boost stays on every play_death cue. The selected whoosh is hotter, so enemy_death alone takes _DEATH_FILE_HEADROOM_DB on the file path.
const DEATH_PLAYER_BASE_DB: float = SFX_BATTLE_BASE_DB + 2.0
## Battle quips do not duck music, so voice sits ~2.4 dB over the bed (voice -18.3 LUFS vs music -14.7 at -10 dB); at -16 it was 9.6 dB under (struktured 2026-09-24).
const VOICE_PLAYER_BASE_DB: float = -4.0
## Speech has its own bus (cowir-music, 2026-11-30): the battle pack (_voice_player) and recorded or live dialogue lines
## (_line_player) ride it, so Voice Volume reaches every spoken line and nothing else. It sends straight to Master, so
## speech never passes through MusicNight/MusicDuck: the dialogue duck still lowers the MUSIC under a line (slot 0),
## it just never touches the voice itself. SFX and Voice are two separate sliders.
const VOICE_BUS := "Voice"
const PICKUP_PLAYER_BASE_DB: float = SFX_UI_BASE_DB
const DEATH_CUE_BOOST_DB: float = 6.0
## File-path headroom, keyed by the cue that actually plays. Empty for every other death cry.
## Measured 2026-11-07 on Godot 4.4.1, Dummy driver, AudioEffectCapture on Master and on SFX
## (both buses 0 dB, zero effects, so nothing limits). play_death's file level is
## DEATH_PLAYER_BASE_DB + DEATH_CUE_BOOST_DB = -4 + 6 = +2 dB. The whoosh plus the death thud:
##   pitch 1.00  peak 1.129  +1.06 dBFS
##   pitch 1.05  peak 1.143  +1.16 dBFS  (SFX_PITCH_JITTER ceiling)
## -2.2 dB on enemy_death only puts that worst sample at about -1.0 dBFS. The asset bytes
## are untouched. party_ko and w4_enemy_death are absent here, so they keep +2 dB.
## The procedural fallback does not use this table: it has no file peak to correct.
const _DEATH_FILE_HEADROOM_DB: Dictionary = {
	"enemy_death": -2.2,
}
## The procedural crit's boost, RELATIVE like DEATH_CUE_BOOST_DB. It was a bare `volume_db = 2.0`
## from when _play_sound defaulted to 0 dB; as an absolute it sat 8 dB over the battle channel.
const CRIT_SYNTH_BOOST_DB: float = 2.0
const DEATH_THUD_FREQ: float = 48.0
const DEATH_THUD_DURATION: float = 0.28
## Anti-fatigue detune, authored for short repeated IMPACTS so an identical sample never lands
## twice the same. Named because it is not universal: play_voice opts out (see there).
const SFX_PITCH_JITTER: float = 0.05
## Combo ramp: a BIAS multiplied onto pitch_scale, so SFX_PITCH_JITTER survives underneath it.
const COMBO_PITCH_STEP: float = 0.03
const COMBO_PITCH_CAP: float = 0.12

# Music cache - stores pre-generated AudioStreamWAV for each monster type
var _music_cache: Dictionary = {}

# Area music WAV cache - stores fully built AudioStreamWAV per area so re-entering
# an area replays instantly without regenerating thousands of samples.
static var _area_wav_cache: Dictionary = {}

# Music manifest - file-based tracks take priority over procedural generation
static var _music_manifest: Dictionary = {}
static var _manifest_loaded: bool = false

# SFX manifest - file-based SFX take priority over procedural generation
## ⛔ STATIC AND A DICTIONARY OF DICTIONARIES: `_sfx_manifest[key]` hands out the LIVE entry, so a
## caller that holds one and writes to it corrupts process-wide state with no assignment anywhere
## to grep for. Six test files break an entry deliberately to force a cue's procedural branch and
## every one takes `.duplicate(true)` first — the protection is entirely in those callers and this
## declaration is where the seventh will look. Duplicate before you hold it.
static var _sfx_manifest: Dictionary = {}
static var _sfx_manifest_loaded: bool = false
# Reuse streams across plays. Bound retention on memory-constrained TVs.
static var _sfx_stream_cache: Dictionary = {}
const ANDROID_SFX_CACHE_LIMIT := 96
## Streams kept at once; 0 = all of them (desktop, web).
static var _sfx_cache_limit: int = ANDROID_SFX_CACHE_LIMIT if OS.has_feature("android") else 0

# Per-key cooldown timestamps to prevent SFX pileup at high battle speeds
var _sfx_cooldowns: Dictionary = {}
## One AudioStreamGenerator per player, kept for the process: 4.4's generator playback holds a RAW pointer to its stream, so a fading playback outlived a freed generator and the mix thread spun on garbage.
var _procedural_generators: Dictionary = {}
const SFX_MIN_INTERVAL_MS: int = 80  # Minimum ms between same sound plays

# Sound definitions - procedural parameters.
# HEADS UP: sfx_manifest.json OUTRANKS this table (play_* tries the manifest
# first), so 40 of these 46 keys are shadowed by an OGG and editing them here
# changes nothing you can hear on a normal run. To retune those, edit the OGG.
# DORMANT, NOT DEAD — do not delete them. _try_play_sfx_from_manifest returns
# false when a file is missing, export-excluded, or fails import, and then
# THESE play. They are the safety net on exactly the platforms (web/PCK) where
# a missing asset is hardest to notice.
# Unshadowed, so audible on every run: grind_stop_{hp,death,corruption,manual,
# generic} and adaptation_warning — the last purely procedural audio in-game.
const SOUNDS = {
	# UI Sounds
	"menu_move": {"freq": 800, "duration": 0.03, "type": "blip"},
	"menu_select": {"freq": 1200, "duration": 0.06, "type": "rising"},
	"menu_cancel": {"freq": 400, "duration": 0.08, "type": "falling"},
	"menu_expand": {"freq": 600, "duration": 0.05, "type": "chord"},
	"menu_open": {"freq": 500, "duration": 0.1, "type": "ascending"},  # Shop/Inn open
	"advance_queue": {"freq": 50, "duration": 0.4, "type": "explosion"},  # Lower, boomier
	"advance_undo": {"freq": 500, "duration": 0.06, "type": "falling"},
	"defer": {"freq": 300, "duration": 0.1, "type": "low_pulse"},
	"player_turn": {"freq": 880, "duration": 0.2, "type": "da_ding"},
	"autobattle_on": {"freq": 600, "duration": 0.15, "type": "ascending"},
	"autobattle_off": {"freq": 500, "duration": 0.15, "type": "descending"},
	"autobattle_open": {"freq": 440, "duration": 0.2, "type": "chord"},
	"autobattle_close": {"freq": 350, "duration": 0.15, "type": "falling"},
	"chest_open": {"freq": 700, "duration": 0.25, "type": "sparkle"},  # Treasure chest
	# Autogrind tier transition sounds
	"tier_zoom_out": {"freq": 320, "duration": 0.22, "type": "tier_zoom_out"},   # Tier 1 -> Dashboard
	"tier_zoom_in": {"freq": 520, "duration": 0.18, "type": "tier_zoom_in"},    # Dashboard -> Tier 1
	"speed_change": {"freq": 700, "duration": 0.08, "type": "blip"},  # Battle speed toggle
	# Autogrind interrupt sounds
	"grind_stop_hp": {"freq": 280, "duration": 0.5, "type": "alarm_low"},       # HP threshold
	"grind_stop_death": {"freq": 180, "duration": 0.8, "type": "sad"},          # Party death
	"grind_stop_corruption": {"freq": 150, "duration": 0.6, "type": "glitch"},  # Corruption event
	"grind_stop_manual": {"freq": 600, "duration": 0.15, "type": "descending"}, # Manual stop
	"grind_stop_generic": {"freq": 350, "duration": 0.3, "type": "falling"},    # Generic stop
	"adaptation_warning": {"freq": 500, "duration": 0.35, "type": "woozy"},     # Enemies adapting

	# Battle Sounds
	"attack_hit": {"freq": 200, "duration": 0.12, "type": "noise_hit"},
	"attack_miss": {"freq": 150, "duration": 0.15, "type": "swoosh"},
	"critical_hit": {"freq": 250, "duration": 0.2, "type": "impact"},
	"damage_taken": {"freq": 180, "duration": 0.1, "type": "thud"},
	"enemy_death": {"freq": 1200, "duration": 0.5, "type": "vanish_shimmer"},
	"heal": {"freq": 800, "duration": 0.3, "type": "sparkle"},
	"buff": {"freq": 600, "duration": 0.25, "type": "ascending"},
	"debuff": {"freq": 400, "duration": 0.25, "type": "descending"},
	"victory": {"freq": 523, "duration": 0.8, "type": "fanfare"},
	"defeat": {"freq": 200, "duration": 1.0, "type": "sad"},
	# Status effect sounds
	"status_poison": {"freq": 220, "duration": 0.3, "type": "woozy"},
	"status_sleep": {"freq": 300, "duration": 0.4, "type": "woozy"},
	"status_confuse": {"freq": 500, "duration": 0.3, "type": "woozy"},
	"status_paralyze": {"freq": 800, "duration": 0.25, "type": "crackle_lock"},
	# Round transition sounds
	"phase_select": {"freq": 660, "duration": 0.07, "type": "blip"},
	"phase_execute": {"freq": 440, "duration": 0.12, "type": "low_pulse"},

	# Ability Types (base sounds, can be modified per ability)
	"ability_fire": {"freq": 300, "duration": 0.4, "type": "fire"},
	"ability_ice": {"freq": 600, "duration": 0.35, "type": "ice"},
	"ability_lightning": {"freq": 1200, "duration": 0.3, "type": "electric"},
	"ability_holy": {"freq": 880, "duration": 0.5, "type": "holy"},
	"ability_dark": {"freq": 150, "duration": 0.5, "type": "dark"},
	"ability_physical": {"freq": 250, "duration": 0.15, "type": "slash"},
	"ability_heal": {"freq": 700, "duration": 0.4, "type": "heal"},
}

# Ability sound mappings (ability_id -> sound_key)
var _ability_sounds: Dictionary = {}
## Support abilities with an effect and no cue of their own: their cast is silent, because _on_action_executed cues the landing (buff/debuff/status).
var _silent_cast_abilities: Dictionary = {}


func _ready() -> void:
	if OS.get_environment("COWIR_SFX_LOG_CUES") == "1":
		log_cues = true
	_load_sfx_manifest()
	_setup_audio_players()
	_setup_default_ability_sounds()
	_derive_ability_sounds_from_data()
	_derive_item_sounds_from_data()
	_setup_night_ambience_listener()
	# Headless runs (--headless, i.e. GUT test suites + CI) MUST NOT emit audio —
	# multiple background agents can be running suites simultaneously and the
	# user hears every one of them. Mute the master bus at boot so play_ui /
	# play_battle / play_music become no-ops without needing per-caller guards.
	if DisplayServer.get_name() == "headless" or OS.has_feature("headless"):
		AudioServer.set_bus_mute(0, true)
		print("[SoundManager] headless run detected — master bus muted")
	## Deferred: autoload order is not guaranteed and a missed connection is silent — no error, just a save that never sounds corrupted.
	call_deferred("_connect_corruption_source")


## 2026-08-14 silent-death class (struktured: music+SFX stopped mid-battle, zero errors, YT fine): frozen playback position while playing == game mixer dead; advancing position while silent == stream corked below the game
var _liveness_last_pos: float = -1.0
## The playback the baseline came from. A new play() is a new baseline: its entry is play()'s seek on the caller, not the mixer.
var _liveness_playback_id: int = 0
var _liveness_last_msec: int = 0
## Test hook. Negative reads the live player.
var _liveness_pos_override: float = -1.0
## Well past one mix on any driver (Dummy mixes every ~93ms). Two samples closer than this prove nothing about the mixer.
const _LIVENESS_MIN_MSEC: int = 500
## Latched while a playing bed sits still longer than a slow start. Cleared when a later sample moves.
## A thread stuck inside an unbounded mix never moves, so that latch stays set.
var _audio_mixer_wedged: bool = false
var _mixer_watch_pos: float = -1.0
var _mixer_watch_msec: int = 0
## The bed the baseline belongs to. A different player or stream is a new baseline, never motion.
var _mixer_watch_player_id: int = 0
var _mixer_watch_stream_id: int = 0
## When the previous sample was taken. A step larger than any mix could make since then is a seek.
var _mixer_watch_last_msec: int = 0
## Pitch headroom plus one Dummy mix (4096 frames ~ 0.093 s) and scheduling slack. play(4.0) jumps 4 s in one call.
const _MIXER_MAX_RATE: float = 4.0
const _MIXER_MOTION_SLACK_S: float = 0.25
## -1 follows the runtime, 0 never arms, 1 always arms. Tests pin both sides.
var _mixer_stall_watch_force: int = -1
## Whether this runtime is headless or Dummy: fixed at boot, so it is decided once, not scanned every frame. -1 = not yet decided.
var _mixer_stall_watch_runtime: int = -1
## Test hook. Negative reads the live player so a test can freeze the sample.
var _mixer_pos_override: float = -1.0
## Dummy mixes 4096 frames then sleeps ~93ms (Godot 4.4.1). A 44.1 kHz line sat at the 128-sample preroll (0.00290s) for 312ms and then played; 300ms latched that slow start (issue #224 follow-up).
## Many quiet callbacks of the same position are still a slow start. Past this window the playhead is stuck, not late.
const _MIXER_STALL_MSEC: int = 2000
## load_from_buffer waits on the driver mutex. On the main thread a dead mix never returns, so _process cannot arm the latch (the first-decode hole).
## Headless decodes on a worker and gives up here. A healthy set_data waits out one mix callback, not seconds.
const _VOICE_DECODE_BOUND_MSEC: int = 2500
const _VOICE_DECODE_GRACE_MSEC: int = 200
## 0 = production bound. Tests shorten it so a simulated stall does not wait out the real window.
var _voice_decode_bound_override_msec: int = 0
## 0 = call load_from_buffer. Above 0 the worker sleeps instead, standing in for a decode that does not return.
var _voice_decode_test_block_msec: int = 0
## Test hook: the stand-in ignores abandonment the way a real stuck load_from_buffer does, so it stays an orphan.
var _voice_decode_test_ignore_abandon: bool = false
var _voice_decode_mutex: Mutex = Mutex.new()
var _voice_decode_sem: Semaphore = Semaphore.new()
var _voice_decode_gen: int = 0
var _voice_decode_done_gen: int = -1
var _voice_decode_abandoned: bool = false
var _voice_decode_stream: AudioStreamWAV
var _orphaned_voice_decodes: Array[Thread] = []

## True when it judged the mixer dead: the SAME playback sat still across two samples at least _LIVENESS_MIN_MSEC apart.
func audio_liveness_check() -> bool:
	var frozen := false
	var p: AudioStreamPlayer = _music_player_b if (_music_player_b and _music_player_b.playing and not _music_player.playing) else _music_player
	if p and p.playing and not p.stream_paused and p.has_stream_playback():
		var pos := p.get_playback_position()
		if _liveness_pos_override >= 0.0:
			pos = _liveness_pos_override
		var pb_id: int = p.get_stream_playback().get_instance_id()
		var now: int = Time.get_ticks_msec()
		# 2026-09-28: a one-round battle's bed sampled at its 4.0 entry, then the next battle's bed at the same entry, read as dead.
		if pb_id != _liveness_playback_id or _liveness_last_pos < 0.0:
			_liveness_playback_id = pb_id
			_liveness_last_pos = pos
			_liveness_last_msec = now
		elif now - _liveness_last_msec >= _LIVENESS_MIN_MSEC:
			frozen = absf(pos - _liveness_last_pos) < 0.001
			if frozen:
				push_warning("[AUDIO] playback position frozen at %.2fs while playing — game audio mixer is dead (2026-08-14 class); restart recovers" % pos)
			_liveness_last_pos = pos
			_liveness_last_msec = now
	else:
		_liveness_last_pos = -1.0
		_liveness_playback_id = 0
	note_mixer_progress()
	return frozen


func _process(_delta: float) -> void:
	note_mixer_progress()
	## The envelope's wobble (a sine of WALL CLOCK) and flicker (randf) only advance when the renderer RUNS, and it ran only while a meter tweened — so both froze at an arbitrary phase for as long as corruption sat at one level; skipped while a crossfade owns volume_db, which this would otherwise fight
	if _corruption_intensity > 0.0 and not (_crossfade_tween != null and _crossfade_tween.is_valid()):
		_render_music_envelope()


## Public so a test waiting on playback can sample between frames. _process does the same.
func note_mixer_progress() -> void:
	if not _orphaned_voice_decodes.is_empty():
		_reap_voice_decode_threads()
	# Real devices freeze position while paused, unfocused, or on a 4s fold entry. Only headless/Dummy arms.
	if not _mixer_stall_watch_active():
		return
	var p: AudioStreamPlayer = _live_bed()
	if p == null:
		_mixer_watch_pos = -1.0
		return
	var pos: float = p.get_playback_position()
	if _mixer_pos_override >= 0.0:
		pos = _mixer_pos_override
	var now: int = Time.get_ticks_msec()
	var pid: int = p.get_instance_id()
	var sid: int = p.stream.get_instance_id() if p.stream else 0
	var since_last: float = maxf(0.0, (now - _mixer_watch_last_msec) / 1000.0)
	_mixer_watch_last_msec = now
	var step: float = pos - _mixer_watch_pos
	var new_bed: bool = pid != _mixer_watch_player_id or sid != _mixer_watch_stream_id
	var seek: bool = absf(step) >= 0.01 and (step < 0.0 or step > since_last * _MIXER_MAX_RATE + _MIXER_MOTION_SLACK_S)
	# First sample after silence, a new bed, or a seek (play(4.0) on the caller) is a baseline: it never clears the latch.
	if _mixer_watch_pos < 0.0 or new_bed or seek:
		_mixer_watch_pos = pos
		_mixer_watch_msec = now
		_mixer_watch_player_id = pid
		_mixer_watch_stream_id = sid
		return
	if step >= 0.01:
		_mixer_watch_pos = pos
		_mixer_watch_msec = now
		if _audio_mixer_wedged:
			_audio_mixer_wedged = false
			push_warning("[AUDIO] playback resumed at %.5fs — mixer is accepting PCM commits again" % pos)
		return
	if not _audio_mixer_wedged and now - _mixer_watch_msec >= _MIXER_STALL_MSEC:
		_audio_mixer_wedged = true
		push_warning("[AUDIO] playback position frozen at %.5fs for %dms — mix thread is not advancing; refusing PCM commits so AudioServer.lock cannot wedge the process" % [pos, now - _mixer_watch_msec])


## Headless or the Dummy driver only. A windowed Pulse/WASAPI/CoreAudio/Web run never arms.
func _mixer_stall_watch_active() -> bool:
	if _mixer_stall_watch_force == 0:
		return false
	if _mixer_stall_watch_force == 1:
		return true
	if _mixer_stall_watch_runtime < 0:
		var headless: bool = DisplayServer.get_name() == "headless" or OS.has_feature("headless")
		_mixer_stall_watch_runtime = 1 if (headless or _cmdline_audio_driver_is_dummy()) else 0
	return _mixer_stall_watch_runtime == 1


func _cmdline_audio_driver_is_dummy() -> bool:
	var args: PackedStringArray = OS.get_cmdline_args()
	for i in args.size():
		var arg := str(args[i])
		if arg == "--audio-driver" and i + 1 < args.size() and str(args[i + 1]).to_lower() == "dummy":
			return true
		if arg.to_lower().begins_with("--audio-driver="):
			return arg.get_slice("=", 1).to_lower() == "dummy"
	return str(ProjectSettings.get_setting("audio/driver/driver", "")).to_lower() == "dummy"


func _pcm_commit_blocked() -> bool:
	return _audio_mixer_wedged and _mixer_stall_watch_active()


## Headless/Dummy only. The next WAV set_data, play, or stop would wait forever on the mix thread (issue #224).
func wav_commit_refused() -> bool:
	note_mixer_progress()
	return _pcm_commit_blocked()


func mixer_is_wedged() -> bool:
	return _audio_mixer_wedged


func _live_bed() -> AudioStreamPlayer:
	if _music_player and _music_player.playing and not _music_player.stream_paused:
		return _music_player
	if _music_player_b and _music_player_b.playing and not _music_player_b.stream_paused:
		return _music_player_b
	if _ambient_player and _ambient_player.playing and not _ambient_player.stream_paused:
		return _ambient_player
	# Voice is the bed the live-voice tests play; a frozen line is the same preroll stall.
	if _voice_player and _voice_player.playing and not _voice_player.stream_paused:
		return _voice_player
	return null


## AudioStreamWAV.set_data takes the driver mutex and waits until the current mix callback
## returns. A wedged mix never returns, so this is the call that hangs the suite (tavern piano).
func _commit_wav_pcm(wav: AudioStreamWAV, data: PackedByteArray) -> bool:
	note_mixer_progress()
	if _pcm_commit_blocked():
		push_warning("[AUDIO] skipped WAV commit (%d bytes) — mixer is wedged" % data.size())
		return false
	wav.data = data
	return true


## Headless/Dummy only once the watch is on. A windowed, web, or mobile run decodes on the caller and cannot arm the latch.
func decode_voice_wav(bytes: PackedByteArray) -> AudioStreamWAV:
	if wav_commit_refused():
		push_warning("[AUDIO] skipped voice WAV decode (%d bytes) — mixer is wedged" % bytes.size())
		return null
	if not _mixer_stall_watch_active():
		return AudioStreamWAV.load_from_buffer(bytes)
	return _decode_voice_wav_bounded(bytes)


func _decode_voice_wav_bounded(bytes: PackedByteArray) -> AudioStreamWAV:
	_reap_voice_decode_threads()
	## A self-cleared latch must not start a second worker beside a live orphan: orphans reap only when they finish.
	if _voice_decode_still_running():
		push_warning("[AUDIO] %d voice decode thread(s) still inside load_from_buffer — refusing to start another" % _orphaned_voice_decodes.size())
		return null
	while _voice_decode_sem.try_wait():
		pass
	_voice_decode_mutex.lock()
	_voice_decode_gen += 1
	var gen := _voice_decode_gen
	_voice_decode_abandoned = false
	_voice_decode_done_gen = -1
	_voice_decode_stream = null
	var block_msec := _voice_decode_test_block_msec
	_voice_decode_mutex.unlock()
	var thread := Thread.new()
	var err := thread.start(_voice_decode_worker.bind(bytes, gen, block_msec))
	if err != OK:
		push_warning("[AUDIO] voice decode thread did not start (%s) — refusing the lock" % error_string(err))
		_audio_mixer_wedged = true
		return null
	var bound := _VOICE_DECODE_BOUND_MSEC if _voice_decode_bound_override_msec <= 0 else _voice_decode_bound_override_msec
	if _wait_for_voice_decode(gen, bound) or _wait_for_voice_decode(gen, _VOICE_DECODE_GRACE_MSEC):
		thread.wait_to_finish()
		return _voice_decode_stream
	# The worker is still inside load_from_buffer (or the test stand-in). Arm the latch here, on the main thread, which is not the one holding the driver lock.
	_voice_decode_mutex.lock()
	_voice_decode_abandoned = true
	_voice_decode_mutex.unlock()
	var reap_until := Time.get_ticks_msec() + 400
	while thread.is_alive() and Time.get_ticks_msec() < reap_until:
		OS.delay_msec(10)
	if thread.is_alive():
		_orphaned_voice_decodes.append(thread)
	else:
		while _voice_decode_sem.try_wait():
			pass
		thread.wait_to_finish()
	_audio_mixer_wedged = true
	push_warning("[AUDIO] voice decode held the driver lock for %dms — refusing further PCM commits so the suite can continue" % bound)
	return null


func _voice_decode_worker(bytes: PackedByteArray, gen: int, block_msec: int) -> void:
	var stream: AudioStreamWAV = null
	var finished := false
	if block_msec > 0:
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < block_msec:
			_voice_decode_mutex.lock()
			var stop := not _voice_decode_test_ignore_abandon and (_voice_decode_abandoned or _voice_decode_gen != gen)
			_voice_decode_mutex.unlock()
			if stop:
				break
			OS.delay_msec(10)
	else:
		stream = AudioStreamWAV.load_from_buffer(bytes)
		finished = true
	_voice_decode_mutex.lock()
	if finished and gen == _voice_decode_gen and not _voice_decode_abandoned:
		_voice_decode_stream = stream
		_voice_decode_done_gen = gen
	_voice_decode_mutex.unlock()
	_voice_decode_sem.post()


func _wait_for_voice_decode(gen: int, budget_msec: int) -> bool:
	var t0 := Time.get_ticks_msec()
	while true:
		if _voice_decode_sem.try_wait():
			_voice_decode_mutex.lock()
			var done := _voice_decode_done_gen == gen
			_voice_decode_mutex.unlock()
			if done:
				return true
			continue
		if Time.get_ticks_msec() - t0 >= budget_msec:
			return false
		OS.delay_msec(10)
	return false


func _reap_voice_decode_threads() -> void:
	var i := _orphaned_voice_decodes.size() - 1
	while i >= 0:
		var t: Thread = _orphaned_voice_decodes[i]
		if t != null and t.is_started() and not t.is_alive():
			t.wait_to_finish()
			_orphaned_voice_decodes.remove_at(i)
		i -= 1


func _voice_decode_still_running() -> bool:
	for t in _orphaned_voice_decodes:
		if t != null and t.is_started() and t.is_alive():
			return true
	return false


func _exit_tree() -> void:
	# A wedged mix thread never returns, and AudioServer.finish joins it. Headless runs (the suite)
	# would sit there after the totals are already printed. Leave before that join.
	# An orphaned decode worker is the same hang: it is stuck in load_from_buffer and must not be joined.
	var headless := DisplayServer.get_name() == "headless" or OS.has_feature("headless")
	if headless and (_audio_mixer_wedged or _voice_decode_still_running()):
		print("[AUDIO] mixer still wedged at shutdown — leaving immediately so a stuck mix thread cannot keep the process open")
		OS.kill(OS.get_process_id())
	# Cleanup tweens to prevent callbacks on freed nodes
	if _crossfade_tween and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
	_crossfade_tween = null
	if _danger_tween and _danger_tween.is_valid():
		_danger_tween.kill()
	_danger_tween = null
	if _corruption_tween and _corruption_tween.is_valid():
		_corruption_tween.kill()
	_corruption_tween = null


## The SFX bus every sound-effect player routes through, so the volume slider attenuates ONE
## thing instead of an enumerated list of players.
##
## Bug 2026-07-28 (cowir-sfx): set_sfx_volume wrote volume_db on exactly the three players
## SoundManager owns and made no AudioServer call at all. Two players are constructed in OTHER
## files with hardcoded volumes — BattleTransition's monster-transition sting and
## CutsceneDialogue's per-character voice blip — so setting SFX to 0 still played a sound on
## every battle transition and every dialogue character. Enumerating "SoundManager's players"
## was complete for its original direction and blind to players any other file creates.
##
## CutsceneDialogue already wrote `bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0` — the
## author anticipated this bus. It simply never existed, so that line always fell to Master.
##
## A bus makes the class structurally impossible rather than currently-fixed: anything that sets
## bus = SFX_BUS is attenuated forever, with no list to maintain and nothing to rot.
const SFX_BUS := "SFX"


func _ensure_sfx_bus() -> void:
	if AudioServer.get_bus_index(SFX_BUS) != -1:
		return  # already added (autoload re-init safety)
	var idx: int = AudioServer.bus_count
	AudioServer.bus_count = idx + 1
	AudioServer.set_bus_name(idx, SFX_BUS)
	AudioServer.set_bus_send(idx, "Master")


func _ensure_voice_bus() -> void:
	if AudioServer.get_bus_index(VOICE_BUS) != -1:
		return  # already added (autoload re-init safety)
	var idx: int = AudioServer.bus_count
	AudioServer.bus_count = idx + 1
	AudioServer.set_bus_name(idx, VOICE_BUS)
	AudioServer.set_bus_send(idx, "Master")


func _setup_audio_players() -> void:
	"""Create audio players for different channels"""
	_ensure_sfx_bus()
	_ensure_voice_bus()

	# Players sit permanently at their DESIGN-INTENT base level; the slider attenuates the BUS.
	# That keeps the per-channel mix (UI quietest, battle loudest) exactly as authored while
	# making the slider a single control point.
	_ui_player = AudioStreamPlayer.new()
	_ui_player.name = "UIPlayer"
	_ui_player.volume_db = SFX_UI_BASE_DB  # Menu blips: present but below music
	_ui_player.bus = SFX_BUS
	add_child(_ui_player)

	# The EXP-bar metronome used to share _ui_player, so a menu_select (or the mid layer of a
	# rich tick, which sets stream then play()) cut the tick it was supposed to voice.
	_exp_tick_player = AudioStreamPlayer.new()
	_exp_tick_player.name = "ExpTickPlayer"
	_exp_tick_player.volume_db = SFX_UI_BASE_DB
	_exp_tick_player.bus = SFX_BUS
	add_child(_exp_tick_player)
	_exp_tick_layer_player = AudioStreamPlayer.new()
	_exp_tick_layer_player.name = "ExpTickLayerPlayer"
	_exp_tick_layer_player.volume_db = SFX_UI_BASE_DB
	_exp_tick_layer_player.bus = SFX_BUS
	add_child(_exp_tick_layer_player)

	_battle_player = AudioStreamPlayer.new()
	_battle_player.name = "BattlePlayer"
	_battle_player.volume_db = SFX_BATTLE_BASE_DB  # Battle SFX: punchy alongside music
	_battle_player.bus = SFX_BUS
	add_child(_battle_player)

	_cutscene_player = AudioStreamPlayer.new()
	_cutscene_player.name = "CutscenePlayer"
	_cutscene_player.volume_db = SFX_UI_BASE_DB
	_cutscene_player.bus = SFX_BUS
	add_child(_cutscene_player)
	_cutscene_tail_player = AudioStreamPlayer.new()
	_cutscene_tail_player.name = "CutsceneTailPlayer"
	_cutscene_tail_player.volume_db = SFX_UI_BASE_DB
	_cutscene_tail_player.bus = SFX_BUS
	add_child(_cutscene_tail_player)

	_footstep_player = AudioStreamPlayer.new()
	_footstep_player.name = "FootstepPlayer"
	_footstep_player.volume_db = SFX_UI_BASE_DB
	_footstep_player.bus = SFX_BUS
	add_child(_footstep_player)

	_flourish_player = AudioStreamPlayer.new()
	_flourish_player.name = "FlourishPlayer"
	_flourish_player.volume_db = SFX_BATTLE_BASE_DB
	_flourish_player.bus = SFX_BUS
	add_child(_flourish_player)

	for i in SEQUENCE_BEAT_VOICES:
		var bp := AudioStreamPlayer.new()
		bp.name = "BeatPlayer%d" % i
		bp.volume_db = SFX_BATTLE_BASE_DB
		bp.bus = SFX_BUS
		add_child(bp)
		_beat_players.append(bp)

	_voice_player = AudioStreamPlayer.new()
	_voice_player.name = "VoicePlayer"
	_voice_player.volume_db = VOICE_PLAYER_BASE_DB
	_voice_player.bus = VOICE_BUS
	add_child(_voice_player)

	_line_player = AudioStreamPlayer.new()
	_line_player.name = "LinePlayer"
	_line_player.volume_db = VOICE_PLAYER_BASE_DB
	_line_player.bus = VOICE_BUS
	_line_player.finished.connect(_on_voiced_line_finished)
	add_child(_line_player)

	_jingle_player = AudioStreamPlayer.new()
	_jingle_player.name = "JinglePlayer"
	_jingle_player.volume_db = JINGLE_PLAYER_BASE_DB
	_jingle_player.bus = SFX_BUS
	add_child(_jingle_player)

	_alert_player = AudioStreamPlayer.new()
	_alert_player.name = "AlertPlayer"
	_alert_player.volume_db = SFX_UI_BASE_DB
	_alert_player.bus = SFX_BUS
	add_child(_alert_player)

	_pickup_player = AudioStreamPlayer.new()
	_pickup_player.name = "PickupPlayer"
	_pickup_player.volume_db = PICKUP_PLAYER_BASE_DB
	_pickup_player.bus = SFX_BUS
	add_child(_pickup_player)

	_bank_player = AudioStreamPlayer.new()
	_bank_player.name = "BankPlayer"
	_bank_player.volume_db = SFX_BATTLE_BASE_DB
	_bank_player.bus = SFX_BUS
	add_child(_bank_player)

	_refuse_player = AudioStreamPlayer.new()
	_refuse_player.name = "RefusePlayer"
	_refuse_player.volume_db = SFX_BATTLE_BASE_DB
	_refuse_player.bus = SFX_BUS
	add_child(_refuse_player)

	_death_player = AudioStreamPlayer.new()
	_death_player.name = "DeathPlayer"
	_death_player.volume_db = DEATH_PLAYER_BASE_DB
	_death_player.bus = SFX_BUS
	add_child(_death_player)

	_sub_player = AudioStreamPlayer.new()
	_sub_player.name = "SubPlayer"
	_sub_player.volume_db = SFX_BATTLE_BASE_DB + CRIT_THUD_TRIM_DB
	_sub_player.bus = SFX_BUS
	add_child(_sub_player)

	_strike_player = AudioStreamPlayer.new()
	_strike_player.name = "StrikePlayer"
	_strike_player.volume_db = SFX_BATTLE_BASE_DB
	_strike_player.bus = SFX_BUS
	add_child(_strike_player)

	_second_hit_player = AudioStreamPlayer.new()
	_second_hit_player.name = "SecondHitPlayer"
	_second_hit_player.volume_db = SFX_BATTLE_BASE_DB
	_second_hit_player.bus = SFX_BUS
	add_child(_second_hit_player)

	_flash_player = AudioStreamPlayer.new()
	_flash_player.name = "FlashPlayer"
	_flash_player.volume_db = SFX_BATTLE_BASE_DB
	_flash_player.bus = SFX_BUS
	add_child(_flash_player)

	_weather_player = AudioStreamPlayer.new()
	_weather_player.name = "WeatherPlayer"
	## The battle base, not a new number: weather_thunder_distant is mixed 18 dB down (-17.9 dBFS
	## against the storm bed's +0.3) SO THAT a -6 channel lands it 3.8 dB over the rain. The level
	## is a property of the asset; only the VOICE was wrong. Defensive rather than load-bearing —
	## play_weather_oneshot goes through _play_battle_on, which passes an explicit level every call.
	_weather_player.volume_db = SFX_BATTLE_BASE_DB
	_weather_player.bus = SFX_BUS
	add_child(_weather_player)

	_victory_player = AudioStreamPlayer.new()
	_victory_player.name = "VictoryPlayer"
	## The battle base, like every other voice carved off _battle_player: the slam IS a battle cue, it just needed to stop replacing the fanfare it lands on.
	_victory_player.volume_db = SFX_BATTLE_BASE_DB
	_victory_player.bus = SFX_BUS
	add_child(_victory_player)

	_ability_player = AudioStreamPlayer.new()
	_ability_player.name = "AbilityPlayer"
	_ability_player.volume_db = SFX_ABILITY_BASE_DB  # Ability SFX: same level as music — spells should be felt
	_ability_player.bus = SFX_BUS
	add_child(_ability_player)

	# Duck bus BEFORE night bus so night can send into it (signal chain:
	# player → MusicNight → MusicDuck → Master).
	_ensure_music_duck_bus()
	_ensure_music_night_bus()

	_soundscape = AmbientSoundscape.new()
	_soundscape.name = "AmbientSoundscape"
	add_child(_soundscape)

	_music_player = AudioStreamPlayer.new()
	_music_player.name = "MusicPlayer"
	_music_player.volume_db = _music_base_db
	_music_player.bus = MUSIC_NIGHT_BUS
	add_child(_music_player)

	_music_player_b = AudioStreamPlayer.new()
	_music_player_b.name = "MusicPlayerB"
	_music_player_b.volume_db = -80.0  # Start silent
	_music_player_b.bus = MUSIC_NIGHT_BUS
	add_child(_music_player_b)

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.name = "AmbientPlayer"
	# tracks the music slider a fixed amount below it — hardcoded -20.0 ignored the slider and could exceed music at low volume (cowir-sfx audit msg 2218)
	_ambient_player.volume_db = _music_base_db + AMBIENT_OFFSET_DB
	## Master, NOT MusicNight->MusicDuck: skips the night filter (it IS the night), the dialogue duck and the kill duck. REVIEWED 2026-09-11 (cowir-sfx): ambient tracks the MUSIC slider live, so the bypass only ever narrows a gap — 16 dB under music at rest, 6 dB worst case (kill landing mid-dialogue), never dominant. No change; re-open if voice acting ships.
	_ambient_player.bus = "Master"
	add_child(_ambient_player)
	_ambient_player.finished.connect(_on_ambient_finished)
	## Web plays SAMPLES by default: each track is decoded whole into tab memory (~35 MB for 3 min); beds stream instead (Tesla OOM, 2026-12-06).
	apply_bed_playback(OS.has_feature("web"))


func apply_bed_playback(is_web: bool) -> void:
	for p in [_music_player, _music_player_b, _ambient_player]:
		p.playback_type = bed_playback_type(is_web)


## Music and ambient beds: streamed on web, where SAMPLE would hold every played track decoded in the tab.
static func bed_playback_type(is_web: bool) -> AudioServer.PlaybackType:
	return AudioServer.PLAYBACK_TYPE_STREAM if is_web else AudioServer.PLAYBACK_TYPE_DEFAULT


func _setup_default_ability_sounds() -> void:
	"""Map abilities to their default sounds based on element/type"""
	# Fire abilities
	## riff is type=physical so derivation cannot reach it, and ability_physical is a sword
	## unsheathing — its own description says "a sour, clashing chord struck like a weapon".
	_ability_sounds["riff"] = "ability_riff"
	## The Rat King's counter (struktured 25439/25451): his own bite, not the shared counter's thump.
	_ability_sounds["royal_spite"] = "ability_royal_spite"
	_ability_sounds["fire"] = "ability_fire"
	_ability_sounds["fira"] = "ability_fire"
	_ability_sounds["firaga"] = "ability_fire"

	# Ice abilities
	_ability_sounds["blizzard"] = "ability_ice"
	_ability_sounds["blizzara"] = "ability_ice"
	_ability_sounds["blizzaga"] = "ability_ice"

	# Lightning abilities
	_ability_sounds["thunder"] = "ability_lightning"
	_ability_sounds["thundara"] = "ability_lightning"
	_ability_sounds["thundaga"] = "ability_lightning"

	# Holy abilities
	_ability_sounds["cure"] = "ability_heal"
	_ability_sounds["cura"] = "ability_heal"
	_ability_sounds["curaga"] = "ability_heal"
	_ability_sounds["holy"] = "ability_holy"

	# Dark abilities
	_ability_sounds["dark"] = "ability_dark"
	_ability_sounds["drain"] = "ability_dark"

	# Cleric support kit — id-keyed, which is what _TYPE_SFX's comment says support cues must be
	# ("buff cues are keyed on the ability id, not the type"). Unmapped support abilities are SKIPPED
	# by the derived pass and fall back to ability_physical, a sword unsheathing: Protect, Shell,
	# Regen and Esuna all cast with a weapon thump. 84 support abilities do, 8 reachable in play.
	_ability_sounds["protect"] = "ability_protect"
	_ability_sounds["shell"] = "ability_shell"
	_ability_sounds["regen"] = "ability_regen"
	_ability_sounds["esuna"] = "ability_esuna"

	# Rogue utility + the Fighter's taunt — the rest of the NINE support abilities reachable in
	# normal play. Same id-keyed route; the unmapped rest (monster-only, debug-gated) cast silently: _silent_cast_abilities.
	_ability_sounds["scan"] = "ability_scan"
	_ability_sounds["shadow_step"] = "ability_shadow_step"
	_ability_sounds["smoke_bomb"] = "ability_smoke_bomb"
	_ability_sounds["provoke"] = "ability_provoke"
	# Steal was hand-mapped to the sword in Jan; the gold/miss outcome is cued in BattleManager.
	_ability_sounds["steal"] = "ability_steal"

	# Physical abilities
	_ability_sounds["slash"] = "ability_physical"
	_ability_sounds["mug"] = "ability_physical"
	# Meta-job signature cues (cowir-sfx 2026-07-11) — reality edits must not sound like sword hits.
	# ⚠️ MOST meta-typed abilities are NOT mapped here and fall through
	# to ability_physical, a sword unsheathing. NO COUNT HERE ON PURPOSE — test_an_ability_cue_key_names_a_real_ability
	# DERIVES and prints the current figure; a number copied up here is how the web-exclusion header went stale for
	# eight days (@cowir-music). rewind · time_stop · quicksave · undo_death ·
	# temporal_shield · warp_to_boss · sequence_break and the rest are cast by the player ON THEMSELVES,
	# so they need no enemy and no autobattle rule to be heard. Open with struktured: author cues, or map
	# onto the three that exist (ability_permakill · ability_mind_swap · ability_dark).
	# ⛔ DO NOT "fix" this by adding a meta arm to _TYPE_SFX — its own comment records that
	# physical/support/meta are deliberately absent because meta cues are keyed BY ID, which is this
	# map. I was one step from making that change before reading the table four lines below it.
	# The ability is modify_constant; this key read constant_modification from 2026-07-11, matched nothing, and left the authored cue unreachable while the Scriptweaver's signature act played a sword.
	_ability_sounds["modify_constant"] = "ability_constant_modification"
	_ability_sounds["analyze_code"] = "ability_analyze_code"
	_ability_sounds["permakill"] = "ability_permakill"
	_ability_sounds["permakill_strike"] = "ability_permakill"
	_ability_sounds["mind_swap"] = "ability_mind_swap"
	_ability_sounds["bypass_puzzle"] = "ability_bypass_puzzle"


## Element -> cue for the derived pass. Every element abilities.json declares is covered.
const _ELEMENT_SFX: Dictionary = {
	"fire": "ability_fire",
	"ice": "ability_ice",
	"lightning": "ability_lightning",
	"dark": "ability_dark",
	"holy": "ability_holy",
	"poison": "ability_poison",
	"earth": "ability_earth",
	"wind": "ability_wind",
}

## Type -> cue when the element yields nothing. song/summon/revival had NO cue at all and fell
## through to ability_physical: the bard's four songs, all seven summons and `raise` played a
## sword thump. physical/support/meta are deliberately absent — the thump is right for physical,
## and buff cues are keyed on the ability id, not the type.
const _TYPE_SFX: Dictionary = {
	## magic is the LAST resort for a spell whose element has no cue -- 28 spells declare no
	## element at all (call_stack, fork_bomb, null_reference, phantom_wail) and thumped.
	"magic": "ability_arcane",
	"healing": "ability_heal",
	"song": "ability_song",
	"summon": "ability_summon",
	"revival": "ability_revive",
	## The last two types with no arm. mp_restore is pray/channel, the Cleric and Mage FREE MOVES --
	## the moves those two jobs use most, and they played a sword unsheathing.
	"mp_restore": "ability_mp_restore",
	"escape": "ability_flee",
}


## Item EFFECT -> cue, in priority order. Using an item in BATTLE played NO sound at all: the "item"
## arm calls animator.play_item() and nothing else.
##
## ⛔ heal_hp WAS excluded here on 2026-09-09 with the reasoning "healing_done already plays `heal`".
## THAT WAS FALSE and I measured it wrong: _on_healing_done is FOUR lines and plays nothing. My probe
## used a fixed 12-line window from the func header, which ran past the end of a 4-line function into
## _on_ap_granted and read ITS cue as this one's. So potions were silent in battle and the exclusion
## enshrined it. cowir-battle caught it by counting callers of play_battle("heal") -- exactly one,
## and it was the AP grant.
## The overworld menu is a separate surface and already sounds: ItemsMenu plays play_ui("heal").
const _ITEM_EFFECT_SFX: Array[Array] = [
	["revive", "ability_revive"],
	["escape_battle", "ability_flee"],
	## Repel is BATTLE-USABLE (ineffective_use_reason:640 — "Damage and repel do something the moment
	## they are used"), so it is consumed and played nothing. A repel field is a ward, which is why it
	## takes the WARD cue rather than the generic `buff` — @cowir-music left the character call to this
	## lane and `buff` reads wrong for a field effect. Reuse of an ability cue by an item is the
	## established pattern here (revive, escape_battle, heal_mp all do it).
	["repel_steps", "ability_shell"],
	["cure_all_status", "status_cured"],
	["cure_status", "status_cured"],
	## A buff item was SILENT: power_drink/speed_tonic/defense_tonic/magic_tonic are shop stock (VillageShop:43) and two are BRAVE/QUICK starting kit, their only effect key is add_buff, play_item returns early on an unmapped id, and they deal no damage so nothing else sounds — while the authored `buff` cue the ABILITY path already uses for the same effect sat unreached
	["add_buff", "buff"],
	["heal_mp", "ability_mp_restore"],
	["heal_mp_percent", "ability_mp_restore"],
	## LAST, so a hybrid item (elixir restores HP and MP) takes the MP cue above rather than this.
	["heal_hp", "heal"],
	["heal_hp_percent", "heal"],
]
var _item_sounds: Dictionary = {}


func play_item(item_id: String) -> void:
	"""Cue for USING an item, derived from its own effects. Silent only for an item _item_sounds
	never mapped — 17 of 172 map, the rest are gear and key items with no use-cue.

	⚠️ This said "silent for plain HP potions by design — healing_done already plays `heal`".
	BOTH halves were false (measured 2026-09-17): `heal_hp` maps to `heal` in _ITEM_EFFECT_SFX, so
	4 items DO cue here, and `healing_done` plays nothing at all — BattleScene._on_healing_done
	only calls BattleResultsDisplay, which has zero SoundManager references. There is no doubling
	to avoid, so do not "restore" a silence that was never the design."""
	var cue: String = str(_item_sounds.get(item_id, ""))
	if cue == "":
		return
	play_battle(cue)


func _derive_item_sounds_from_data() -> void:
	"""Map each item to a cue from its OWN effects, so a new consumable is covered on the day it is
	authored rather than when someone notices it is silent."""
	var text: String = FileAccess.get_file_as_string("res://data/items.json")
	if text == "":
		push_warning("[SFX] items.json unreadable — item use stays silent")
		return
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("[SFX] items.json did not parse as a Dictionary — item cues skipped")
		return
	var items: Variant = parsed.get("items", parsed)
	if not (items is Dictionary):
		return
	var derived: int = 0
	for iid in (items as Dictionary).keys():
		var entry: Variant = (items as Dictionary)[iid]
		if not (entry is Dictionary):
			continue
		var effects: Variant = (entry as Dictionary).get("effects", {})
		if not (effects is Dictionary):
			continue
		for pair in _ITEM_EFFECT_SFX:
			if not (effects as Dictionary).has(pair[0]):
				continue
			## CONTINUE, NOT BREAK. A cue missing from the manifest abandoned the whole priority
			## list, so an elixir lost its HP cue because the MP cue ABOVE it was gone — the same
			## give-up-instead-of-fall-through the ability derivation carried one function down.
			if not _sfx_manifest.has(pair[1]):
				continue
			_item_sounds[str(iid)] = str(pair[1])
			derived += 1
			break
	if derived > 0:
		print("[SFX] Derived %d item cues from items.json" % derived)


func _derive_ability_sounds_from_data() -> void:
	"""Fill gaps in the hand map from abilities.json so a spell never plays the melee thump.

	play_ability defaults unmapped ids to "ability_physical". The hand map above covers 24
	ids, so 49 magic/healing abilities -- fire_breath, ice_breath, chain_lightning,
	magma_eruption, every Necromancer dark spell -- played a punch while their correct cue
	sat unused in the manifest. Derived from `type`, NOT element alone: the 4 physical
	abilities that carry an element (dark_slash, cursed_strike, glitch_strike,
	lightning_dash) are weapon strikes and keep the thump deliberately.

	The hand map WINS -- it holds the meta-job signature cues, so permakill_strike stays
	ability_permakill rather than being overwritten with ability_dark.
	"""
	var text: String = FileAccess.get_file_as_string("res://data/abilities.json")
	if text == "":
		push_warning("[SFX] abilities.json unreadable — elemental spells fall back to ability_physical")
		return
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		push_warning("[SFX] abilities.json did not parse as a Dictionary — derived ability cues skipped")
		return
	var abilities: Variant = parsed.get("abilities", parsed)
	if not (abilities is Dictionary):
		return
	var derived: int = 0
	for aid in abilities.keys():
		var ability_id: String = str(aid)
		if _ability_sounds.has(ability_id):
			continue
		var entry: Variant = abilities[aid]
		if not (entry is Dictionary):
			continue
		var ability_type: String = str(entry.get("type", ""))
		if ability_type == "support" and str(entry.get("effect", "")) != "":
			_silent_cast_abilities[ability_id] = true
			continue
		if ability_type != "magic" and not _TYPE_SFX.has(ability_type):
			continue
		## ⛔ THE LOSER OF THE PRECEDENCE IS STILL A CANDIDATE. Element outranks type — a DELIBERATE
		## ruling, pinned by name in test_song_summon_revive_cues_regression: summon_ifrit should
		## read as fire, not as a generic summon. That order is unchanged here. What was wrong is
		## what happened when the WINNER had no manifest entry: the id was abandoned outright, so a
		## spell went silent with its other cue sitting right there. Try each in order instead.
		var element_cue: String = str(_ELEMENT_SFX.get(str(entry.get("element", "")).to_lower(), ""))
		var type_cue: String = str(_TYPE_SFX.get(ability_type, ""))
		var cue: String = ""
		for c in [element_cue, type_cue]:
			if c != "" and _sfx_manifest.has(c):
				cue = str(c)
				break
		if cue == "":
			continue
		_ability_sounds[ability_id] = cue
		derived += 1
	if derived > 0:
		print("[SFX] Derived %d ability cues from abilities.json (hand map: %d)" % [derived, _ability_sounds.size() - derived])


## SFX Manifest (file-based SFX take priority over procedural)

static func _load_sfx_manifest() -> void:
	if _sfx_manifest_loaded:
		return
	## Tick 166: surface each failure mode. Pre-fix every gap was
	## silent — open fail, parse fail, missing "sfx" key all
	## degraded to procedural-only audio with zero console hint.
	## Players (and devs) had no way to tell whether the manifest
	## was loading or being silently rejected.
	var file_path: String = "res://data/sfx_manifest.json"
	if not FileAccess.file_exists(file_path):
		push_warning("[SFX] sfx_manifest.json not found at %s — falling back to procedural audio only" % file_path)
		return
	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file:
		push_warning("[SFX] sfx_manifest.json exists but FileAccess.open failed — falling back to procedural audio only")
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed == null:
		push_warning("[SFX] sfx_manifest.json parse error — falling back to procedural audio only")
		return
	if not (parsed is Dictionary):
		push_warning("[SFX] sfx_manifest.json parsed but root is not a Dictionary — falling back to procedural audio only")
		return
	if not parsed.has("sfx"):
		push_warning("[SFX] sfx_manifest.json parsed but missing 'sfx' key — manifest empty")
		return
	_sfx_manifest = parsed["sfx"]
	_sfx_manifest_loaded = true
	if _sfx_manifest.size() > 0:
		print("[SFX] Loaded sfx manifest: %d sounds" % _sfx_manifest.size())


static func _cache_sfx(key: String, stream: AudioStream) -> void:
	# Dictionary order is insertion order, so the first key is the one unused longest. Active players retain their own streams when it goes.
	if _sfx_cache_limit > 0 and _sfx_stream_cache.size() >= _sfx_cache_limit:
		_sfx_stream_cache.erase(_sfx_stream_cache.keys()[0])
	_sfx_stream_cache[key] = stream


## A played cue moves to the back of the queue: voiced lines, each heard once, used to push out the menu and footstep cues heard all the time.
static func _sfx_used(key: String) -> void:
	if _sfx_cache_limit > 0:
		var stream = _sfx_stream_cache[key]
		_sfx_stream_cache.erase(key)
		_sfx_stream_cache[key] = stream


func _try_play_sfx_from_manifest(player: AudioStreamPlayer, sound_key: String, volume_db_override: float = NAN, pitch_scale: float = 1.0, pitch_jitter: bool = true) -> bool:
	"""Try to play a file-based SFX from the manifest. Returns true if successful.
	volume_db_override: if NAN, leaves volume_db UNTOUCHED — the channel base only on a player nothing re-levels.
	If set, overrides volume (used by play_battle_scaled).
	pitch_jitter: false plays at exactly pitch_scale — for cues whose pitch is CONTENT
	(recorded speech) rather than an impact to be varied. Defaults true: everything that
	had this behaviour before the flag existed keeps it."""
	if not _sfx_manifest.has(sound_key):
		return false
	## Cleared here, set at the cooldown gate below: `true` from this function means HANDLED, not
	## HEARD, and the combo ramp needs the difference. See _combo_step.
	_sfx_suppressed_by_cooldown = false

	# Cooldown: skip if same sound played too recently (prevents pileup at high battle speeds)
	# LOAD-BEARING BEYOND ITS NAME: this stamp is also the only thing bounding the fallback_to
	# recursion below. The `fallback_key != sound_key` checks catch self-loops ONLY, so an a->b->a
	# cycle would recurse forever (the cached-null branch recurses too) — except the second visit
	# to any key hits its own fresh stamp and returns here. Do NOT move the stamp after the load.
	var now_ms = Time.get_ticks_msec()
	var last_played = _sfx_cooldowns.get(sound_key, 0)
	if now_ms - last_played < SFX_MIN_INTERVAL_MS:
		_sfx_suppressed_by_cooldown = true
		## A suppressed cue returns 30 lines ABOVE the trace, so the log showed "1" whether the code
		## fired once or once per participant — @cowir-deploy found that the trace INHERITS the
		## cooldown's blindness while trying to answer "once or N?" about a group attack's two status
		## cues. Gated on log_cues ALONE, deliberately, not on the per-cue cap: a suppression is a
		## repeat by definition, so the cap's job (every cue appears at least once) is already done by
		## the play line, and capping these would re-create the ambiguity. Off in play, on in the
		## render smoke — which is the archived artifact the question gets asked of.
		if log_cues:
			print("[SFX] %s SUPPRESSED (cooldown, %d ms since last)" % [sound_key, now_ms - last_played])
		return true  # Return true to suppress procedural fallback too
	_sfx_cooldowns[sound_key] = now_ms

	# Variant randomization: if entry has "variants", randomly pick original or a variant
	var resolved_key = sound_key
	var base_entry = _sfx_manifest[sound_key]
	if base_entry.has("variants") and base_entry["variants"].size() > 0:
		var all_keys = [sound_key] + Array(base_entry["variants"])
		resolved_key = all_keys[randi() % all_keys.size()]

	var entry = _sfx_manifest[resolved_key] if _sfx_manifest.has(resolved_key) else base_entry
	var path = entry.get("file", "")
	if path == "":
		return false
	if not path.begins_with("res://"):
		path = "res://" + path

	# Subtle pitch randomization across SFX_PITCH_JITTER prevents ear fatigue on repeated sounds
	var pitch_variation: float = randf_range(1.0 - SFX_PITCH_JITTER, 1.0 + SFX_PITCH_JITTER) if pitch_jitter else 1.0
	var final_pitch = pitch_scale * pitch_variation

	# Check stream cache first
	if _sfx_stream_cache.has(resolved_key):
		_sfx_used(resolved_key)
		var cached_stream = _sfx_stream_cache[resolved_key]
		if cached_stream:
			player.stream = cached_stream
			if not is_nan(volume_db_override):
				player.volume_db = volume_db_override
			player.pitch_scale = final_pitch
			player.play()
			if _should_log_cue(sound_key):
				print("[SFX] %s -> %s pitch=%.2f (%s)" % [sound_key, resolved_key, final_pitch, player.name])
			return true
		var cached_fallback: String = str(entry.get("fallback_to", ""))
		if cached_fallback != "" and cached_fallback != sound_key and _sfx_manifest.has(cached_fallback):
			return _try_play_sfx_from_manifest(player, cached_fallback, volume_db_override, pitch_scale, pitch_jitter)
		return false

	# Try loading directly — skip existence checks that can fail in web/PCK exports
	var stream = load(path) as AudioStream
	if not stream:
		_cache_sfx(resolved_key, null)
		var fallback_key: String = str(entry.get("fallback_to", ""))
		if fallback_key != "" and fallback_key != sound_key and _sfx_manifest.has(fallback_key):
			return _try_play_sfx_from_manifest(player, fallback_key, volume_db_override, pitch_scale, pitch_jitter)
		push_warning("[SFX] Failed to load: %s (key: %s)" % [path, resolved_key])
		return false
	_cache_sfx(resolved_key, stream)
	player.stream = stream
	if not is_nan(volume_db_override):
		player.volume_db = volume_db_override
	player.pitch_scale = final_pitch
	player.play()
	if _should_log_cue(sound_key):
		print("[SFX] %s -> %s pitch=%.2f (%s)" % [sound_key, resolved_key, final_pitch, player.name])
	return true


## Public API

## 2026-07-14 playtest: menu_select was ~25% too loud vs the rest of the UI bank. Per-key offset in dB — 20*log10(0.75) ≈ -2.5.
const _UI_VOLUME_TRIM_DB: Dictionary = {
	"menu_select": -2.5,
	## menu_error carries its own gain since 2026-11-07 (struktured: "kinda quiet... just louder"): its -12 dB render attenuation was removed in the asset, so its old +6.6 trim is gone too. Keeping both would double-boost it.
	## chest_open CONTRADICTS ITS OWN PROMPT, which asks for a "satisfying metal latch... physical mechanical feeling". Measured on the loudest 250ms window (mean rms is the wrong instrument for a 1.48s cue whose prompt authors a deliberate pause: it reads 11.5 dB low where the window reads 7.0): -22.2 against a world-event median of -15.1 across 12 cues, the QUIETEST of them, 7.0 dB under and 1.6 under the next quietest (chalk_tap, which is a chalk tap). A chest is a reward beat and the five dungeon cues authored this week all sit at that median. +7.0 lands it there; asset peak is -1.7 dBFS so base -16 + 7 = -9 puts the peak at -10.7, no clipping. Same shape and magnitude as advance_undo and status_cannot_act: a pre-attenuated asset restored to its family, asset untouched so its provenance note stays true.
	"chest_open": 7.0,
}

## 2026-08-31 struktured: the round cue reads "a bit loud, not subtle". Moving it off the UI channel was a +10 dB step (-16 -> -6) and it overshot; this walks back half of it without returning it to the channel that buried it.
const _BATTLE_VOLUME_TRIM_DB: Dictionary = {
	"round_ap_gain": -5.0,
	## Corruption stings land during ordinary play, not just combat — audible and unsettling, not startling.
	"corruption_gain_visual_glitch": -3.0,
	"corruption_gain_stat_drain": -3.0,
	"corruption_gain_encounter_surge": -3.0,
	"corruption_gain_bp_instability": -3.0,
	"corruption_gain_ability_corruption": -3.0,
	"corruption_ap_flicker": -6.0,
	## Pre-attenuated asset (-22.9 dB rms), like menu_error's +6.6: without this the undo sits ~20 dB under the press it undoes.
	"advance_undo": 6.0,
	## The asset CONTRADICTS ITS OWN PROMPT, which asks for "present and forceful, not distant".
	## Measured mono-summed rms over all 23 status_* cues: this is the SECOND QUIETEST at -27.2,
	## against a family median of -21.7 and 13.5 dB under the three that carry an explicit ~-14 LUFS
	## target (doom/curse/silence, all three hitting it). It marks LOSING A TURN -- the cue whose
	## reachability BattleScene._cue_if_turn_skipped was deliberately hoisted above the animator
	## guard to protect, "losing a turn is exactly as audible either way". Same magnitude as
	## advance_undo above: base -6.0 + 6.0 = 0.0 dB on the player.
	## ⛔ THE NO-CLIPPING CLAUSE THAT USED TO END THIS NOTE CITED A PEAK THE ASSET DOES NOT HAVE.
	## It read "the asset's own peak is -6.4 dBFS, so there is no clipping". Measured 2026-10-14 by
	## three instruments in agreement -- numpy whole-file mono rms, ffmpeg volumedetect, ffmpeg
	## astats -- the peak is -0.4 dBFS and the rms -21.2. At 0.0 dB player gain that leaves 0.4 dB
	## of headroom, not 6.4. PEAK IS THE LOAD-BEARING FIGURE because it is instrument-independent;
	## the rms half is not adjudicable (this note says "mono-summed rms" with no extent, and the
	## family median measures -16.4 here against its -21.7, with the RANK differing too -- 5th
	## quietest of 24, not "second" -- so a constant offset is ruled out).
	## RULED OUT, so the asset is not the explanation: it has ONE commit (2678ea61c, 2026-07-31),
	## this trim landed 2026-10-12 (a8afb0096), it is LFS-tracked so content cannot change without
	## a commit, and there is one key, one file, no variants. The figures never described it.
	## ⚠️ THE 6.0 IS LEFT AS IT IS ON PURPOSE -- a cue's LEVEL is struktured's ruling, and this is
	## only the false citation removed. Re-derive from a stated instrument when he rules; the
	## standard is tools/sfx_band_share.py's own docstring: "a number nobody else can re-derive is
	## an assertion rather than a measurement". This note was an assertion.
	"status_cannot_act": 6.0,
}


func play_ui(sound_key: String, player: AudioStreamPlayer = null) -> void:
	"""Play a UI sound effect — world variant first, then default, else procedural"""
	## An explicit player keeps ONE implementation of the variant lookup, the trim and the cooldown.
	var target: AudioStreamPlayer = player if player != null else _ui_player
	# Always pass an explicit volume — otherwise a prior trimmed play sticks (volume_db persists on the AudioStreamPlayer).
	## The TRIM is read off the BASE key, matching play_battle's _battle_level: a trim corrects a
	## cue's ROLE on this channel, and a world variant of the same role inherits it rather than
	## needing its own entry. A variant that wants a different level declares its own trim.
	var trim: float = float(_UI_VOLUME_TRIM_DB.get(sound_key, 0.0))
	## ⛔ VARIANT FIRST, EXACTLY AS play_battle DOES IT, AND THIS CHANNEL HAD NO WORLD LOOKUP AT ALL.
	## play_battle's own comment records the twin: "Cycle #13: play_ability was the ONLY prefix-aware
	## path, so an authored w4_enemy_death could never be reached from the battle side." The same held
	## here — an authored w5_door_open was unreachable, so the 12 interior doors outside World 1 all
	## opened with `door_open`, whose prompt is "medieval dungeon door, old iron hinges".
	##
	## A PROVABLE NO-OP WHEN IT LANDED: measured over the 49 cue keys a literal play_ui reaches,
	## ZERO had a w2_-w6_ variant in the manifest, so this changed the sound of nothing. It is the
	## reachability that was missing, not the assets — which is why it ships before any of them.
	var world_key: String = _get_world_sfx_prefix() + sound_key
	if world_key != sound_key and _try_play_sfx_from_manifest(target, world_key, SFX_UI_BASE_DB + trim):
		return
	if _try_play_sfx_from_manifest(target, sound_key, SFX_UI_BASE_DB + trim):
		return
	if not SOUNDS.has(sound_key):
		return
	## The trim reaches BOTH paths, matching play_battle_scaled. Passing it only to the manifest call
	## dropped it wherever the synth path runs — a cue whose file fails to load, or a trim authored
	## for a procedural-only cue, played at the bare base with nothing to show the level was lost.
	var params: Dictionary = (SOUNDS[sound_key] as Dictionary).duplicate()
	params["volume_db"] = SFX_UI_BASE_DB + trim
	_play_sound(target, params)


## Same lookup/level as play_ui, on the pickup voice, so a following menu_close cannot eat the chime.
func play_ui_payoff(sound_key: String) -> void:
	if _pickup_player == null:
		play_ui(sound_key)
		return
	play_ui(sound_key, _pickup_player)


## One VICTORY! letter landing (cowir-cutscenes 23487): its own key, pitched to the music under it, never deduped.
func play_victory_letter(n: int, under_key: String) -> void:
	var key: String = "victory_letter_%d" % n
	if not _sfx_manifest.has(key):
		return
	_sfx_cooldowns.erase(key)
	_try_play_sfx_from_manifest(_ui_player, key, SFX_UI_BASE_DB, pow(2.0, victory_letter_semitones(under_key) / 12.0), false)


## The victory EXP gauge's voice (struktured 2026-11-29: "it should make a noise as the exp bar goes up
## from the xperience u gained"; 2026-12-01: intensity follows the bump, not how full the bar is).
## VictoryOverlay's one metronome calls this while a bar fills, so the per-key cooldown would eat most
## ticks: it is erased, as for the VICTORY! letters. Pitch is CONTENT (the climb), so no jitter.
## Levels: a tick can repeat ~25 times a second on a drastic bump, so the ramp sits 3 dB under a
## one-shot UI cue, and _hi a further 6.4 dB because it measured that much hotter (mean -10.9 dB vs
## -17.3 / -17.4 for _lo / _mid, ffmpeg volumedetect 2026-11-29). Under the victory bed at -6 they
## were hard to pick out in the capture, hence -3. gain_db is the bump-intensity offset from
## VictoryOverlay; the final level is capped at SFX_UI_BASE_DB so a maxed bump (or mid+hi layered)
## never sits above a UI blip and cannot clip.
const EXP_TICK_TRIM_DB := {
	"exp_bar_tick_ramp_lo": -3.0,
	"exp_bar_tick_ramp_mid": -3.0,
	"exp_bar_tick_ramp_hi": -9.4,
	"exp_tick": 0.0,
}
const EXP_TICK_LEVEL_CEILING_DB := SFX_UI_BASE_DB


func play_exp_tick(sound_key: String, pitch: float = 1.0, gain_db: float = 0.0) -> void:
	if not _sfx_manifest.has(sound_key):
		return
	_sfx_cooldowns.erase(sound_key)
	var level: float = SFX_UI_BASE_DB + float(EXP_TICK_TRIM_DB.get(sound_key, 0.0)) + gain_db
	level = minf(level, EXP_TICK_LEVEL_CEILING_DB)
	# Prefer the dedicated tick voice; a big bump's second layer uses the layer player so setting
	# stream on the first does not cut it. Fall back to _ui_player if setup has not run (tests).
	var player: AudioStreamPlayer = _exp_tick_player if _exp_tick_player else _ui_player
	if player == null:
		return
	if _exp_tick_player and _exp_tick_layer_player and _exp_tick_player.playing:
		player = _exp_tick_layer_player
	_try_play_sfx_from_manifest(player, sound_key, level, pitch, false)


## Semitones the letter ticks shift under `under_key`, from data/victory_letter_transpose.json; unlisted is 0.
func victory_letter_semitones(under_key: String) -> float:
	if not _victory_letter_transpose_read:
		_victory_letter_transpose_read = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/victory_letter_transpose.json"))
		if parsed is Dictionary:
			_victory_letter_transpose = (parsed as Dictionary).get("transpose", {})
	return float(_victory_letter_transpose.get(under_key, 0.0))


## The battle channel's level for a cue: its base plus any authored trim. ONE owner, because
## volume_db PERSISTS on the shared player — a caller passing NAN inherits whatever the previous
## cue left. Measured 2026-09-17: SEVEN of the eight authored trims reach THIS player and all seven
## are NEGATIVE (corruption_gain_* -3, round_ap_gain -5, corruption_ap_flicker -6), so a trimmed cue
## left every following hit up to 6 dB QUIET until some other cue set an explicit level. The one
## POSITIVE trim (advance_undo +6) routes to _refuse_player and never arrives here — the advance-bank
## comment above play_advance_state says so — so the loud direction is guarded, not observed.
func _battle_level(sound_key: String) -> float:
	return SFX_BATTLE_BASE_DB + float(_BATTLE_VOLUME_TRIM_DB.get(sound_key, 0.0))


## SOUNDS[key] with an explicit level folded in. _play_sound defaults to the PLAYER'S level, which
## is right only when the computed level equals the player's resting base — so a trim or a boost was
## dropped wherever the synth path ran. One owner, so the next caller cannot forget it.
func _synth_params(sound_key: String, level: float) -> Dictionary:
	var params: Dictionary = (SOUNDS[sound_key] as Dictionary).duplicate()
	params["volume_db"] = level
	return params


func play_battle(sound_key: String) -> void:
	"""Play a battle sound effect — world variant first, then default, else procedural"""
	# Cycle #13: play_ability was the ONLY prefix-aware path, so an authored
	# w4_enemy_death could never be reached from the battle side.
	var world_key: String = _get_world_sfx_prefix() + sound_key
	# Explicit level on EVERY call, matching play_ui: volume_db persists on the shared player, so one trimmed cue would otherwise quiet every battle sound after it.
	var level: float = _battle_level(sound_key)
	if world_key != sound_key and _try_play_sfx_from_manifest(_battle_player, world_key, level):
		return
	if _try_play_sfx_from_manifest(_battle_player, sound_key, level):
		return
	if not SOUNDS.has(sound_key):
		return
	_play_sound(_battle_player, _synth_params(sound_key, level))


## Death cries on their OWN voice — on the shared _battle_player the death cry was stomped by the killing blow's hit sound, then (post-fix) by the NEXT action's sounds at 2x+ speed. Never audible either way (struktured 2026-08-15 + 2026-08-18). The cue's file length is not a delay: playback starts at the fade and the tween does not wait it out.
func play_death(sound_key: String) -> void:
	var world_key: String = _get_world_sfx_prefix() + sound_key
	# A group kill drops 2-3 enemies inside SFX_MIN_INTERVAL_MS; the per-key cooldown would swallow every death but the first (and its `return true` suppresses the fallback too). Deaths are the one cue that must never dedupe.
	_sfx_cooldowns.erase(world_key)
	_sfx_cooldowns.erase(sound_key)
	# Low body under the cue, on the sub channel — NOT the battle player, whose hit tail is exactly why the cry got its own voice
	if _sub_player != null:
		_play_sound(_sub_player, {"freq": DEATH_THUD_FREQ, "duration": DEATH_THUD_DURATION, "type": "thud"})
	# ABSOLUTE from the base const, never from the live player: the override persists on the player, so `volume_db + boost` would ratchet +6 dB per death.
	# The headroom is per FILE, looked up on the key about to play, so a world variant and party_ko stay at the shared boost.
	var boosted_db: float = DEATH_PLAYER_BASE_DB + DEATH_CUE_BOOST_DB
	if world_key != sound_key and _try_play_sfx_from_manifest(_death_player, world_key, boosted_db + float(_DEATH_FILE_HEADROOM_DB.get(world_key, 0.0))):
		return
	if _try_play_sfx_from_manifest(_death_player, sound_key, boosted_db + float(_DEATH_FILE_HEADROOM_DB.get(sound_key, 0.0))):
		return
	if SOUNDS.has(sound_key):
		_play_sound(_death_player, _synth_params(sound_key, boosted_db))


## The group-attack flourish on its OWN player — a group attack's own hits were cutting it.
## MEASURED 2026-09-11: the group cue followed by a sword hit through play_attack_hit leaves the
## shared battle channel holding attack_hit_sword.ogg. The cue is 2.48s (all_out 1.48s, combo_magic
## 2.00s); the lunges and their damage_dealt signals land a few tenths in, and every one of the
## 3-5 targets fires a hit sound on the same player. The biggest move in the game was audible
## for about as long as it took to start.
##
## Third instance of one defect class — death cries (2026-08-15), party voice lines and this.
## A long cue sharing a player with a frequent short one is always the short one's to lose.
## Same volume as the battle channel: the cue was being CUT, not being quiet.
## One beat of a signature/glory sequence, fired by the sequence player when its phase fires (battle time, so in sync at any speed).
func play_sequence_beat(sound_key: String) -> void:
	if _beat_players.is_empty():
		play_flourish(sound_key)
		return
	# A spell on N targets runs N sequences in one frame; one beat per key per frame, or N copies stack ~+9 dB and eat the pool.
	var frame := Engine.get_process_frames()
	if _beat_frame_keys.get(sound_key, -1) == frame:
		return
	_beat_frame_keys[sound_key] = frame
	var p: AudioStreamPlayer = _beat_players[_beat_next % _beat_players.size()]
	_beat_next += 1
	_sfx_cooldowns.erase(sound_key)
	_try_play_sfx_from_manifest(p, sound_key, SFX_BATTLE_BASE_DB)


const TRAP_NEAR_TILES := 2.0
const TRAP_DB_PER_TILE := 3.0
const TRAP_FAR_TILES := 8.0


## How loud a floor trap is from `tiles` away; -INF is out of hearing. A trap repeats every 2-3 s, so only the ones you are walking up to may speak.
static func trap_cue_db(tiles: float) -> float:
	return -INF if tiles > TRAP_FAR_TILES else SFX_ABILITY_BASE_DB - TRAP_DB_PER_TILE * maxf(0.0, tiles - TRAP_NEAR_TILES)


## A dungeon floor trap (spike_warn, spike_up, dart_fire, vent_hiss, trap_hurt) on the beat pool, so it never cuts a menu sound, a step or another trap. True when it was in hearing.
func play_trap_cue(sound_key: String, tiles_away: float = 0.0) -> bool:
	var db := trap_cue_db(tiles_away)
	if db == -INF or _beat_players.is_empty():
		return false
	var p: AudioStreamPlayer = _beat_players[_beat_next % _beat_players.size()]
	_beat_next += 1
	return _try_play_sfx_from_manifest(p, sound_key, db)


func play_flourish(sound_key: String) -> void:
	if _flourish_player == null:
		play_battle(sound_key)
		return
	## Group attacks are rare and never overlap each other; the per-key cooldown exists to stop
	## rapid-fire duplicates on the shared channel and would only suppress a legitimate second
	## group attack here.
	_sfx_cooldowns.erase(sound_key)
	if _try_play_sfx_from_manifest(_flourish_player, sound_key, SFX_BATTLE_BASE_DB):
		return
	if SOUNDS.has(sound_key):
		## Same level the manifest sibling above gets, so a future trim cannot reach one branch only.
		_play_sound(_flourish_player, _synth_params(sound_key, SFX_BATTLE_BASE_DB))


## Party voice lines on their OWN player, and the caller is told how long the clip is.
## Measured 2026-09-11: 25 of 31 voice_* clips run longer than 2.0s (median 4.30s, max 10.90s)
## while they played through _ui_player, which every menu blip and cursor move reuses — so a line
## was cut mid-word by the player's next input. Same defect as the death cry (2026-08-18), same
## fix, different shared player.
##
## Returns the clip length in seconds, 0.0 if the key did not resolve. The bubble needs it: a
## 2.0s bubble over a 6.5s line is the other half of the same mismatch, and the length lives here
## rather than in a table the bubble would have to keep in step with the manifest.
func play_voice(sound_key: String) -> float:
	if _voice_player == null:
		return 0.0
	## Lines are not interchangeable with each other — a second one interrupting the first is the
	## behaviour we are fixing, so never dedupe them against the shared cooldown table.
	_sfx_cooldowns.erase(sound_key)
	## ⛔ NO JITTER, AND IT IS NOT A TASTE CALL EITHER WAY. The ±5% is authored for short repeated
	## impacts; on recorded speech it is up to 84 cents, redrawn per line, so one character's voice
	## wanders pitch line to line — measured 81.7 cents over 40 plays, 2026-09-18. And the RETURN
	## below is a contract: a stream of natural length L at pitch p is audible for L/p seconds, so
	## a detuned line handed BattleSpeechBubble a length it does not have (10.90s reported against
	## 11.29s heard at p=0.965). Unity pitch settles both — there is no length to correct.
	## PER-LINE LEVEL, from the manifest entry's own `gain_db`. The free-engine packs are not
	## loudness-normalised and the ElevenLabs one is: measured EBU R128 over 654 clips, the Fighter
	## (ElevenLabs) sits in a 0.4 LU band while the four free packs span 3.5-4.6 LU each, and their
	## MEDIANS differ by 2.1 LU — so the Cleric is systematically quieter than the Rogue in a party
	## where both speak. A gain here rather than a re-render because struktured approved these files
	## by ear: this changes their LEVEL, is one JSON field per clip, and reverts by deleting it.
	var gain: float = float((_sfx_manifest.get(sound_key, {}) as Dictionary).get("gain_db", 0.0))
	if not _try_play_sfx_from_manifest(_voice_player, sound_key, VOICE_PLAYER_BASE_DB + gain, 1.0, false):
		return 0.0
	## The erase above only clears the OUTER key; a fallback_to target can still be cooled, and a
	## suppressed return leaves the PREVIOUS line's stream on the player for get_length() to time.
	if _sfx_suppressed_by_cooldown:
		return 0.0
	if _voice_player.stream == null:
		return 0.0
	return _voice_player.stream.get_length()


## A synthesized line on play_voice's player, level and unity pitch; returns its length so the bubble's hold holds.
func play_voice_stream(stream: AudioStream) -> float:
	if _voice_player == null or stream == null:
		return 0.0
	# Assigning the stream and play() take the driver mutex. A wedged mix never returns it (issue #224).
	if wav_commit_refused():
		push_warning("[AUDIO] skipped voice stream — mixer is wedged")
		return 0.0
	## One player, so a second line REPLACED the one still speaking. Victory bypasses the
	## per-character party-line cooldown, so four of five lines were fragments. Refuse: the later
	## line keeps its bubble and text and loses only audio, which is every unvoiced line's normal
	## state. Its own player would let two PCs talk over each other, which is worse.
	if _voice_player.playing and not _voice_player.stream_paused:
		return 0.0
	_voice_player.stream = stream
	_voice_player.volume_db = VOICE_PLAYER_BASE_DB
	_voice_player.pitch_scale = 1.0
	_voice_player.play()
	return stream.get_length()


## A recorded dialogue line is found by WHO says it and WHAT the panel shows, so the authored text is the key and no id table drifts from it.
static func voiced_line_key(speaker: String, text: String) -> String:
	var t: String = " ".join(text.strip_edges().split(" ", false))
	if t.length() >= 2 and t[0] == t[t.length() - 1] and (t[0] == "'" or t[0] == "\""):
		t = t.substr(1, t.length() - 2).strip_edges()
	return speaker.strip_edges().to_lower() + "|" + t


## The manifest key recorded for this line, or "" when it has none (then the typing blips carry it, as before).
static func voiced_line_clip(speaker: String, text: String) -> String:
	_load_sfx_manifest()
	if speaker.strip_edges() == "" or text.strip_edges() == "":
		return ""
	_ensure_voiced_line_index()
	for key in _voiced_line_index.get(voiced_line_key("", text), []):
		if speaks_as(str((_sfx_manifest.get(key, {}) as Dictionary).get("speaker", "")), speaker):
			return str(key)
	return ""


## Normalised line -> manifest keys, in manifest order. The old walk normalised ~2,470 lines on every spoken or unvoiced line.
static var _voiced_line_index: Dictionary = {}
static var _voiced_line_index_size: int = -1


## Rebuilt when entries come or go (tests stub and erase them); the game never changes the manifest after loading it.
static func _ensure_voiced_line_index() -> void:
	if _voiced_line_index_size == _sfx_manifest.size():
		return
	_voiced_line_index = {}
	for key in _sfx_manifest:
		var e: Variant = _sfx_manifest[key]
		if e is Dictionary and (e as Dictionary).has("line"):
			var k: String = voiced_line_key("", str(e["line"]))
			if not _voiced_line_index.has(k):
				_voiced_line_index[k] = []
			_voiced_line_index[k].append(key)
	_voiced_line_index_size = _sfx_manifest.size()


## A panel may name a boss by a titled form ("Pyrroth, the Ember Wyrm", "Chancellor Mordaine") where a cutscene says "Pyrroth".
static func speaks_as(recorded: String, shown: String) -> bool:
	var r: String = recorded.strip_edges().to_lower()
	var s: String = shown.strip_edges().to_lower()
	return r != "" and (s == r or s.begins_with(r + ",") or s.ends_with(" " + r))


## The five party jobs plus every per-world name in data/job_world_names.json.
## "Fighter" and "Steamknight" are different tags (speaks_as does not alias them).
const PARTY_JOB_IDS: Array[String] = ["fighter", "cleric", "mage", "rogue", "bard"]
static var _party_speaker_names: Dictionary = {}  ## lowercased label -> job id


static func _ensure_party_speaker_names() -> void:
	if not _party_speaker_names.is_empty():
		return
	for job in PARTY_JOB_IDS:
		_party_speaker_names[job] = job
		_party_speaker_names[job.replace("_", " ")] = job
	_ingest_job_labels("res://data/jobs.json", true)
	_ingest_job_labels("res://data/job_world_names.json", false)


static func _ingest_job_labels(path: String, jobs_root: bool) -> void:
	if not FileAccess.file_exists(path):
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	if jobs_root:
		for job in PARTY_JOB_IDS:
			var meta: Variant = data.get(job, {})
			if meta is Dictionary and str(meta.get("name", "")).strip_edges() != "":
				_party_speaker_names[str(meta["name"]).strip_edges().to_lower()] = job
		return
	var jobs: Variant = data.get("jobs", {})
	if not (jobs is Dictionary):
		return
	for job in PARTY_JOB_IDS:
		var per: Variant = jobs.get(job, {})
		if not (per is Dictionary):
			continue
		for theme in per:
			var label := str(per[theme]).strip_edges()
			if label != "":
				_party_speaker_names[label.to_lower()] = job


static func party_job_id(speaker: String) -> String:
	_ensure_party_speaker_names()
	var s := speaker.strip_edges().to_lower()
	if s == "":
		return ""
	if _party_speaker_names.has(s):
		return str(_party_speaker_names[s])
	var head := s.split(",", false, 1)[0].strip_edges() if s.find(",") >= 0 else s
	return str(_party_speaker_names.get(head, ""))


static func is_party_speaker(speaker: String) -> bool:
	return party_job_id(speaker) != ""


static func is_ellipsis_only_line(text: String) -> bool:
	var t := text.strip_edges()
	if t == "":
		return false
	for i in t.length():
		var ch := t.substr(i, 1)
		if ch != "." and ch != "…" and ch != " " and ch != "\t":
			return false
	return true


## Plays the line's recording and returns its length, or 0.0 when the line has none. Music ducks while it speaks.
## `owner` is the panel showing the line: only it can stop the clip, so one panel closing never silences another's.
func play_voiced_line(speaker: String, text: String, owner: Object = null) -> float:
	var plan: Dictionary = DialoguePrompts.vocal_sfx_plan(text)
	var vocal_sfx: String = str(plan.get("sfx", ""))
	var sfx_at: String = str(plan.get("sfx_at", "none"))
	# Lookup stays on the authored (displayed) line so orphan audits still reach the baked key.
	var key: String = voiced_line_clip(speaker, text)
	# A pure vocalization must not play the TTS clip that literally says the word.
	if sfx_at == "only" and vocal_sfx != "":
		key = vocal_sfx
	if key == "" and vocal_sfx == "":
		return 0.0
	if _line_player == null:
		return 0.0
	if wav_commit_refused():
		push_warning("[AUDIO] skipped voiced line — mixer is wedged")
		return 0.0
	_trailing_vocal_sfx = ""
	last_vocal_sfx_key = ""
	last_vocal_sfx_at = ""
	var spoken_len: float = 0.0
	if sfx_at != "only" and key != "":
		_sfx_cooldowns.erase(key)
		var gain: float = float((_sfx_manifest.get(key, {}) as Dictionary).get("gain_db", 0.0))
		if _try_play_sfx_from_manifest(_line_player, key, VOICE_PLAYER_BASE_DB + gain, 1.0, false) and _line_player.stream != null:
			spoken_len = _line_player.stream.get_length()
			_line_owner_id = owner.get_instance_id() if owner != null else 0
			_line_ducked = true
			duck_music_for_dialogue(true, _line_player)
	if vocal_sfx != "":
		last_vocal_sfx_key = vocal_sfx
		last_vocal_sfx_at = sfx_at if sfx_at != "none" else "start"
		if sfx_at == "only" or spoken_len <= 0.0:
			_sfx_cooldowns.erase(vocal_sfx)
			var sgain: float = float((_sfx_manifest.get(vocal_sfx, {}) as Dictionary).get("gain_db", 0.0))
			if not _try_play_sfx_from_manifest(_line_player, vocal_sfx, VOICE_PLAYER_BASE_DB + sgain, 1.0, false):
				return spoken_len
			if _line_player.stream == null:
				return spoken_len
			_line_owner_id = owner.get_instance_id() if owner != null else 0
			_line_ducked = true
			duck_music_for_dialogue(true, _line_player)
			return _line_player.stream.get_length()
		if sfx_at == "end" or sfx_at == "both":
			_trailing_vocal_sfx = vocal_sfx
			spoken_len += _vocal_sfx_length(vocal_sfx)
		if sfx_at == "start" or sfx_at == "both":
			_play_vocal_sfx_now(vocal_sfx)
	return spoken_len


## Dialogue-box entry point. Hero lines speak only when Voiced Dialogue is On and a
## prerendered clip exists; a miss is silent text. Boss/NPC clips keep current always-on
## behaviour. A battle bark already on this player is left alone (no overlap).
func play_dialogue_box_line(speaker: String, text: String, owner: Object = null) -> float:
	stop_voiced_line(owner)
	if is_ellipsis_only_line(text):
		return 0.0
	if is_party_speaker(speaker):
		if not _voiced_dialogue_on():
			return 0.0
		if is_voiced_line_playing():
			# A bark we do not own is still speaking.
			return 0.0
	return play_voiced_line(speaker, text, owner)


func _voiced_dialogue_on() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	var gs := tree.root.get_node_or_null("GameState")
	return gs != null and "voiced_dialogue_enabled" in gs and bool(gs.voiced_dialogue_enabled)


## A synthesized line through the same player, duck and owner rules as a recording. Returns its length, or 0.0.
func play_line_stream(stream: AudioStream, owner: Object = null, text: String = "") -> float:
	if stream == null or _line_player == null:
		return 0.0
	## A generator swapped off a shared player is the .542 use-after-free; this player takes decoded clips only.
	if stream is AudioStreamGenerator:
		push_warning("[AUDIO] refused a generator on the line player")
		return 0.0
	if wav_commit_refused():
		push_warning("[AUDIO] skipped live line — mixer is wedged")
		return 0.0
	_trailing_vocal_sfx = ""
	last_vocal_sfx_key = ""
	last_vocal_sfx_at = ""
	_line_player.stop()
	_line_player.stream = stream
	_line_player.volume_db = VOICE_PLAYER_BASE_DB
	_line_player.pitch_scale = 1.0
	_line_player.play()
	_line_owner_id = owner.get_instance_id() if owner != null else 0
	_line_ducked = true
	duck_music_for_dialogue(true, _line_player)
	var spoken_len: float = stream.get_length()
	if text != "":
		var plan: Dictionary = DialoguePrompts.vocal_sfx_plan(text)
		var vocal_sfx: String = str(plan.get("sfx", ""))
		var sfx_at: String = str(plan.get("sfx_at", "none"))
		if vocal_sfx != "":
			last_vocal_sfx_key = vocal_sfx
			last_vocal_sfx_at = sfx_at
			if sfx_at == "end" or sfx_at == "both":
				_trailing_vocal_sfx = vocal_sfx
				spoken_len += _vocal_sfx_length(vocal_sfx)
			if sfx_at == "start" or sfx_at == "both" or sfx_at == "only":
				_play_vocal_sfx_now(vocal_sfx)
	return spoken_len


## Stops the recording if `owner` started it (null stops any). Advancing, skipping or closing a panel calls this.
func stop_voiced_line(owner: Object = null) -> void:
	if _line_player == null:
		return
	if owner != null and _line_owner_id != 0 and owner.get_instance_id() != _line_owner_id:
		return
	_trailing_vocal_sfx = ""
	if _line_player.playing and not wav_commit_refused():
		_line_player.stop()
	_on_voiced_line_finished()


func is_voiced_line_playing() -> bool:
	return _line_player != null and _line_player.playing


func _on_voiced_line_finished() -> void:
	if _trailing_vocal_sfx != "":
		var key: String = _trailing_vocal_sfx
		_trailing_vocal_sfx = ""
		_play_vocal_sfx_now(key)
		# Keep the duck until the trailing squeak has also finished; the next
		# finished signal (if the SFX used this player) or a stop will release it.
		if _line_player != null and _line_player.playing:
			return
	_line_owner_id = 0
	## Release only a duck this player took, or a panel freed before any line would cancel another dialogue's duck.
	if _line_ducked:
		_line_ducked = false
		duck_music_for_dialogue(false, _line_player)


## A leading vocalization plays on the cutscene player so it never replaces the line still speaking.
func _play_vocal_sfx_now(sound_key: String) -> void:
	if sound_key == "" or wav_commit_refused():
		return
	_sfx_cooldowns.erase(sound_key)
	var player: AudioStreamPlayer = _cutscene_player if _cutscene_player != null else _battle_player
	if player == null:
		return
	var gain: float = float((_sfx_manifest.get(sound_key, {}) as Dictionary).get("gain_db", 0.0))
	_try_play_sfx_from_manifest(player, sound_key, VOICE_PLAYER_BASE_DB + gain, 1.0, false)


func _vocal_sfx_length(sound_key: String) -> float:
	var entry: Variant = _sfx_manifest.get(sound_key, {})
	if not (entry is Dictionary):
		return 0.0
	var path := str((entry as Dictionary).get("file", ""))
	if path == "" or not ResourceLoader.exists(path):
		return 0.0
	var stream: AudioStream = load(path) as AudioStream
	return stream.get_length() if stream != null else 0.0


## The voice player lives on this autoload, so freeing the battle scene does not stop a line.
func stop_voice() -> void:
	if _voice_player == null or not _voice_player.playing:
		return
	# stop() takes the same driver mutex as set_data. The live-voice teardown used to wait there forever.
	if wav_commit_refused():
		push_warning("[AUDIO] skipped stop_voice — mixer is wedged")
		return
	_voice_player.stop()


## Reward cues (coins, key items) on their OWN player. They are always a CONSEQUENCE of the
## action that earned them, so on the shared UI player they landed on a cue still playing: a gold
## chest's lid (1.48s) was replaced by its coins (1.00s) in the same frame, on all 15 of them.
func play_pickup(sound_key: String) -> void:
	if _pickup_player == null:
		play_ui(sound_key)
		return
	if not _try_play_sfx_from_manifest(_pickup_player, sound_key, PICKUP_PLAYER_BASE_DB):
		if SOUNDS.has(sound_key):
			## Same level the manifest attempt above gets.
			_play_sound(_pickup_player, _synth_params(sound_key, PICKUP_PLAYER_BASE_DB))


## Advance-bank cues. Each routes to its OWN voice (_bank_player / _refuse_player) and NOT to _battle_player —
## the job's fifth rung and advance_flourish_5 play in the same frames, which is why they were moved off it (2026-09-14).
func play_advance_state(sound_key: String) -> void:
	match sound_key:
		# Charge and discharge share one voice on purpose: one bank's lifecycle, a turn apart.
		"full_bank_charged", "full_bank_unleash":
			_play_battle_on(_bank_player, sound_key)
		# The queue CORRECTION voice: a refusal or an undo lands while the press it answers is still ringing.
		"advance_queue_full", "advance_undo":
			_play_battle_on(_refuse_player, sound_key)
		_:
			push_warning("play_advance_state: '%s' is not an advance-bank cue; routed to play_battle" % sound_key)
			play_battle(sound_key)


## play_battle's world-variant lookup and level, onto a dedicated voice; silent if the key is absent.
func _play_battle_on(player: AudioStreamPlayer, sound_key: String) -> void:
	if player == null:
		play_battle(sound_key)
		return
	var level: float = _battle_level(sound_key)
	var world_key: String = _get_world_sfx_prefix() + sound_key
	if world_key != sound_key and _try_play_sfx_from_manifest(player, world_key, level):
		return
	if not _try_play_sfx_from_manifest(player, sound_key, level) and SOUNDS.has(sound_key):
		_play_sound(player, _synth_params(sound_key, level))


## Ambient WEATHER one-shots — thunder over a storm bed. Its own voice for the usual reason and
## an unusually stark one: the clap is 4.00s on a channel that sounds every strike, and the two
## surfaces that fire it (WeatherSystem while walking, BattleScene mid-fight) are exactly the two
## places _battle_player is busiest. NOT play_ambient — that would stop the 9.50s bed it lands over.
func play_weather_oneshot(sound_key: String) -> void:
	_play_battle_on(_weather_player, sound_key)


## The VICTORY banner's impact slam on its own voice. It is scheduled on the victory bed's
## downbeat (BattleResultsDisplay), and EVERY agreed downbeat is shorter than the fanfare it
## landed on: 34/57/116/188/243 ms against a 0.99s stinger whose energy is 50% spent by 50ms.
## victory_medieval and victory_suburban have no agreed downbeat at all, so there the wait is
## skipped and the two played in ONE frame — the W1 and W2 fanfare was never audible.
func play_victory_sfx(sound_key: String) -> void:
	_play_battle_on(_victory_player, sound_key)


func play_battle_scaled(sound_key: String, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	"""Play a battle sound with volume and pitch scaling for power-based effects"""
	## volume_db is a TRIM on the channel, never the level: its one caller passes lerp(-3,+3) "scale volume based on power", and forwarding it raw made it ABSOLUTE — every elemental impact landed 3-9 dB over the -6 dB battle base and persisted there. 0.0 now means "no trim".
	var level: float = _battle_level(sound_key) + volume_db
	if _try_play_sfx_from_manifest(_battle_player, sound_key, level, pitch_scale):
		return
	if not SOUNDS.has(sound_key):
		return
	# Validate pitch scale to prevent invalid frequencies
	pitch_scale = clamp(pitch_scale, 0.1, 10.0)
	var params = SOUNDS[sound_key].duplicate()
	# Apply volume scaling
	params["volume_db"] = level
	# Apply pitch scaling to frequency
	if params.has("freq"):
		params["freq"] = params["freq"] * pitch_scale
	_play_sound(_battle_player, params)


func play_attack_hit(weapon_type: String = "", is_crit: bool = false) -> void:
	# Per-weapon OGGs from cowir-sfx have the crit identity (pitch shift,
	# echo) baked in, so we don't pile additional volume/pitch on top.
	# The procedural fallback still gets the old crit boost.
	var suffix = "_crit" if is_crit else ""
	var generic_key = "critical_hit" if is_crit else "attack_hit"
	# Step 0 yields exactly 1.0, so a non-chained hit is bit-identical to the pre-ramp path.
	var bias: float = _combo_pitch_bias()
	if not weapon_type.is_empty():
		var per_weapon_key = "attack_hit_%s%s" % [weapon_type, suffix]
		if _try_play_sfx_from_manifest(_battle_player, per_weapon_key, _battle_level(per_weapon_key), bias):
			_advance_hit_chain()
			return
	if _try_play_sfx_from_manifest(_battle_player, generic_key, _battle_level(generic_key), bias):
		_advance_hit_chain()
		return
	if not SOUNDS.has(generic_key):
		return
	_combo_step += 1  # procedural path has no cooldown: it always sounds
	var level: float = _battle_level(generic_key)
	if is_crit:
		## Its manifest sibling above plays at _battle_level; this branch answered with an absolute.
		var params = _synth_params(generic_key, level + CRIT_SYNTH_BOOST_DB)
		if params.has("freq"):
			params["freq"] = params["freq"] * 1.3 * bias
		_play_sound(_battle_player, params)
	else:
		## Carried no level at all, so a plain hit after the crit above inherited the crit's.
		var plain = _synth_params(generic_key, level)
		if plain.has("freq"):
			plain["freq"] = plain["freq"] * bias
		_play_sound(_battle_player, plain)


## Consecutive-hit pitch bias. Reset per ACTION by the caller — an unreset counter would ramp across a whole battle.
var _combo_step: int = 0

## Set by _try_play_sfx_from_manifest: its `true` means HANDLED, and the cooldown branch returns
## true without sounding anything. Only the combo ramp needs the distinction.
var _sfx_suppressed_by_cooldown: bool = false
var _victory_letter_transpose: Dictionary = {}
var _victory_letter_transpose_read: bool = false


## The ramp counts hits the player HEARD, not play_attack_hit CALLS.
## A participant striking N targets fires N same-key hits in ONE frame
## (BattleScene._on_group_attack_executing); the
## per-key cooldown sounds the first and suppresses the rest, which is correct — identical
## same-frame samples comb-filter. Counting the silent ones drove the bias straight to its cap
## with nothing audible causing it: measured 5 calls -> 1 play, _combo_step 5, bias 1.12 = CAP.
## The second hit of ONE action (the Rogue's bolt after the dagger, struktured 2026-11-13): its own voice, so it layers over
## the first hit's cue instead of replacing it, and it counts on the same hit chain so the pair ramps like a combo.
func play_second_hit(sound_key: String) -> void:
	if _try_play_sfx_from_manifest(_second_hit_player, sound_key, _battle_level(sound_key), _combo_pitch_bias()):
		_advance_hit_chain()


func _advance_hit_chain() -> void:
	if not _sfx_suppressed_by_cooldown:
		_combo_step += 1


func _combo_pitch_bias() -> float:
	return 1.0 + minf(float(_combo_step) * COMBO_PITCH_STEP, COMBO_PITCH_CAP)


## Public: call at the start of each action so multi-hit chains ramp but separate actions do not.
func reset_hit_chain() -> void:
	_combo_step = 0


## Public: test/inspection seam for the current ramp multiplier.
func get_combo_pitch_bias() -> float:
	return _combo_pitch_bias()


## Public: low sub-layer UNDER a crit. Its own player so it stacks with the crit cue rather than replacing it; the caller owns tier/flag gating.
func play_crit_thud() -> void:
	if _sub_player == null:
		return
	_play_sound(_sub_player, {"freq": CRIT_THUD_FREQ, "duration": CRIT_THUD_DURATION, "type": "thud"})


func play_ability(ability_id: String) -> void:
	"""Play sound for an ability — tries world-variant first, then default"""
	## A monster's support cast was a sword unsheathing (65 of them, every Masterite buff); its landing cue already speaks for it.
	if not _ability_sounds.has(ability_id) and _silent_cast_abilities.has(ability_id):
		return
	var sound_key = _ability_sounds.get(ability_id, "ability_physical")
	# Try world-specific variant (e.g., "w2_ability_fire" for suburban world)
	var world_key = _get_world_sfx_prefix() + sound_key
	## Guarded like the other three prefix callers: in W1 the prefix is "" so world_key IS sound_key, and an unguarded first attempt that STAMPS the cooldown then fails leaves the second one answering `true` (HANDLED) off that fresh stamp — skipping the procedural fallback entirely.
	if world_key != sound_key and _try_play_sfx_from_manifest(_ability_player, world_key, SFX_ABILITY_BASE_DB):
		return
	# Fall back to default (medieval/W1) sound
	if _try_play_sfx_from_manifest(_ability_player, sound_key, SFX_ABILITY_BASE_DB):
		return
	if SOUNDS.has(sound_key):
		## Was the only caller leaving BOTH branches implicit; explicit re-establishes rather than inherits.
		_play_sound(_ability_player, _synth_params(sound_key, SFX_ABILITY_BASE_DB))


func _get_world_sfx_prefix() -> String:
	"""Return SFX key prefix for current world. Empty string = W1 medieval (default)."""
	var suffix = _get_current_world_suffix()
	match suffix:
		"suburban": return "w2_"
		"steampunk": return "w3_"
		"industrial": return "w4_"
		"digital": return "w5_"
		"abstract": return "w6_"
		_: return ""  # W1 medieval uses unprefixed keys


## The settlement ambience for the CURRENT world. WORLD 1 ONLY: `ambient_village` is authored
## medieval ("Distant market chatter, cart wheels"), so outside W1 it is a wrong-world bed and
## silence is the better interim. LITERAL id, never built — the orphan census in
## test_every_authored_bed_has_a_consumer locates a consumer by finding a literal ambient id in
## src/, so a constructed key makes it blind to its own subject.
##
## ⛔ DELIBERATELY DOES NOT REACH ambient_steampunk / ambient_industrial / ambient_digital. Those
## three are authored, on disk, and pinned UNREACHABLE in test_unreachable_music_is_pinned, whose
## arm reds when a pinned bed becomes reachable — that pin is an open question for struktured
## ("delete, or give W4-W6 an ambient zone"), and wiring them is his call, not this change's.
## Not in W1 either since 2026-10-30: "Market Morning" was a Suno song, a 2nd melody under the bed (struktured).
func village_ambient_key() -> String:
	return ""


func play_ambient(sound_key: String, trim_db: float = 0.0) -> void:
	"""Start a looping ambient sound (weather, environment). Stops previous ambient."""
	## SILENT BY DESIGN: the bed asked for is the bed already sounding. Restarting it would seam.
	if sound_key == _current_ambient_key and _ambient_player.playing:
		return  # Already playing this ambient
	stop_ambient()
	## ⛔ THE KEY IS SET WHERE IT BECOMES TRUE — AT THE PLAY, NOT HERE. It used to be assigned
	## on this line, above FOUR returns: key in neither manifest · empty `file` field · stream
	## failed to load · the music player already holds this path. Each left the field naming a bed
	## that is NOT playing, and readers treat it as the record of what is live
	## (test_sound_manager_night_ambience_regression does exactly that).
	##
	## I fixed the FOURTH of those returns on 2026-09-17 with a clear-on-exit and left the other
	## three — the same "was the first instance the only one" that found play_music after
	## play_area_music, on a fix of my own, twice in one day. Setting it once on success retires
	## the patch and all four leaks together.
	## MUSIC MANIFEST FIRST. No ambient_ key is in both stores since 2026-10-30 (the three Suno beds were songs).
	_load_music_manifest()
	var entry: Dictionary = {}
	if _music_manifest.has(sound_key):
		entry = _music_manifest[sound_key]
	elif _sfx_manifest.has(sound_key):
		entry = _sfx_manifest[sound_key]
	else:
		## ⛔ THE THREE FAILURE RETURNS BELOW USED TO BE SILENT, and _load_sfx_manifest twenty lines
		## up surfaces every one of ITS failure modes (tick 166) precisely so a gap cannot degrade
		## to procedural-only audio with nothing on the console. The LOADER was hardened and its
		## consumer was not: a zone, village or interior naming a typo'd or retired key was
		## indistinguishable from one deliberately left quiet, which is the hazard
		## test_overworld_ambient_keys_resolve's header states and could not fix from a test.
		push_warning("[AMBIENT] '%s' is in neither the music nor the sfx manifest — this area plays no ambient bed" % sound_key)
		return
	var path = entry.get("file", "")
	if path == "":
		push_warning("[AMBIENT] '%s' resolved to a manifest entry with no `file` field — no bed" % sound_key)
		return
	if not path.begins_with("res://"):
		path = "res://" + path
	var stream = load(path) as AudioStream
	if not stream:
		push_warning("[AMBIENT] '%s' names %s, which failed to load — no bed" % [sound_key, path])
		return
	## ⛔ THE SAME RULE IN THE OTHER DIRECTION. The check in _try_play_from_manifest only fires
	## when MUSIC starts second; this one covers ambient starting second on a bed the music player
	## already holds. Music is the foreground layer, so it wins both ways and the ambient simply
	## does not start — stop_ambient() above has already cleared the slot.
	## SILENT BY DESIGN: music is the foreground layer and already holds this exact bed, so the
	## ambient copy simply does not start. Not a failure — stop_ambient() above cleared the slot.
	if _music_player and _music_player.playing and _music_player.stream \
			and bed_of(_music_player.stream).resource_path == path:
		return
	## SILENT BY DESIGN: a latched headless mix never returns the driver mutex this takes (#224); the latch already warned.
	if wav_commit_refused():
		return
	_ambient_player.stream = stream
	## trim_db is a soundscape bed's loudness match (data/ambient_recipes.json); a bed's own manifest `bed_gain_db` levels a hot file (the storm).
	_ambient_trim_db = trim_db + float(entry.get("bed_gain_db", 0.0))
	_ambient_player.volume_db = _music_base_db + AMBIENT_OFFSET_DB + _ambient_trim_db
	_ambient_player.play()
	_current_ambient_key = sound_key


func stop_ambient() -> void:
	"""Stop the current ambient loop."""
	## A latched headless mix never returns the driver mutex stop() takes (issue #224); the key still clears.
	if not wav_commit_refused():
		_ambient_player.stop()
	_current_ambient_key = ""


func _on_ambient_finished() -> void:
	"""Re-loop the ambient sound when it finishes."""
	if _current_ambient_key != "":
		_ambient_player.play()


func has_soundscape(place_id: String) -> bool:
	return AmbientSoundscape.has_place(place_id)


## Starts a place's living soundscape at the current time of day; false when the place has no recipe.
func start_soundscape(place_id: String) -> bool:
	if _soundscape == null:
		return false
	var band := "day"
	var gs = get_node_or_null("/root/GameState")
	if gs != null:
		band = gs.get_time_of_day_name()
		if not gs.time_of_day_changed.is_connected(_on_time_of_day_changed):
			gs.time_of_day_changed.connect(_on_time_of_day_changed)
	var started := _soundscape.start(place_id, band)
	## A soundscape bed DUCKS for dialogue (cowir-music 2026-10-31: the 09-11 "re-open if voice acting ships" condition is met). MusicDuck, not MusicNight: the night filter still must not touch it.
	_ambient_player.bus = MUSIC_DUCK_BUS if started else "Master"
	return started


## Keyed to the place so a scene exiting late cannot stop the soundscape the NEXT scene already started.
func stop_soundscape(place_id: String) -> void:
	if _soundscape == null or _soundscape.place() != place_id:
		return
	_soundscape.stop()
	stop_ambient()
	_ambient_player.bus = "Master"  # back to the boot routing: weather and every non-soundscape bed skip the duck as before


func soundscape_place() -> String:
	return _soundscape.place() if _soundscape != null else ""


func restore_soundscape_bed() -> void:
	if _soundscape != null and _soundscape.place() != "":
		_soundscape.restore_bed()


func _on_time_of_day_changed(band: String) -> void:
	if _soundscape != null:
		_soundscape.set_band(band)


## Night-music bus setup + toggle (2026-07-16, cowir-main directive msg 2643/2659).
## Music players are routed to a dedicated bus so day/night can toggle a
## low-pass + reverb filter over all playing music without re-routing tracks.
## Effects default DISABLED (bus is transparent) so no gameplay change until
## someone calls set_night_music_effects(true).
func _ensure_music_night_bus() -> void:
	if AudioServer.get_bus_index(MUSIC_NIGHT_BUS) != -1:
		return  # already added (autoload re-init safety)
	# Sends to MUSIC_DUCK_BUS if it exists (compose: night filter → duck →
	# Master); otherwise straight to Master for backwards compat.
	var duck_idx: int = AudioServer.get_bus_index(MUSIC_DUCK_BUS)
	var send_target: String = MUSIC_DUCK_BUS if duck_idx != -1 else "Master"
	var idx: int = AudioServer.bus_count
	AudioServer.bus_count = idx + 1
	AudioServer.set_bus_name(idx, MUSIC_NIGHT_BUS)
	AudioServer.set_bus_send(idx, send_target)
	var lpf := AudioEffectLowPassFilter.new()
	lpf.cutoff_hz = NIGHT_LPF_CUTOFF_HZ
	var reverb := AudioEffectReverb.new()
	reverb.wet = NIGHT_REVERB_WET
	reverb.room_size = NIGHT_REVERB_ROOM_SIZE
	AudioServer.add_bus_effect(idx, lpf)
	AudioServer.add_bus_effect(idx, reverb)
	# Both start disabled — flip on for night via set_night_music_effects(true).
	AudioServer.set_bus_effect_enabled(idx, 0, false)
	AudioServer.set_bus_effect_enabled(idx, 1, false)


## Public: enable or disable the nocturnal filter on all playing music.
## Caller is expected to be a GameState is_night / day_phase listener
## (cowir-main's clock PR wires this). Idempotent, cheap, works mid-playback.
func set_night_music_effects(enabled: bool) -> void:
	var idx: int = AudioServer.get_bus_index(MUSIC_NIGHT_BUS)
	if idx == -1:
		_ensure_music_night_bus()
		idx = AudioServer.get_bus_index(MUSIC_NIGHT_BUS)
	AudioServer.set_bus_effect_enabled(idx, 0, enabled)
	AudioServer.set_bus_effect_enabled(idx, 1, enabled)


## Public: report current toggle state (both effects should agree).
func are_night_music_effects_enabled() -> bool:
	var idx: int = AudioServer.get_bus_index(MUSIC_NIGHT_BUS)
	if idx == -1:
		return false
	return AudioServer.is_bus_effect_enabled(idx, 0)


## Public: play weapon-strike voice for the equipped element (msg 2789 axis A).
func play_strike_element(element: String) -> void:
	if element == "":
		return
	# Own voice: this is a layer over the weapon hit, not a replacement for it.
	## Explicit level: the _battle_player fallback would otherwise inherit the last cue's trim.
	_try_play_sfx_from_manifest(_strike_player if _strike_player != null else _battle_player, "strike_" + element.to_lower(), SFX_BATTLE_BASE_DB)


## Public: play weakness-hit stinger (msg 2789 axis D + cowir-battle msg 2787 visual).
func play_weakness_flash() -> void:
	# Own voice: BattleScene fires this in the same frame as the hit it accents.
	## Explicit level: the _battle_player fallback would otherwise inherit the last cue's trim.
	_try_play_sfx_from_manifest(_flash_player if _flash_player != null else _battle_player, "weakness_flash", SFX_BATTLE_BASE_DB)


## What night displaced, so dawn can hand it back. A SNAPSHOT rather than a re-derivation: only this
## records whether the WEATHER bed or the PLACE bed owned the layer, and a host asked to re-derive can
## be wrong about that where a snapshot cannot. Empty means night took silence.
var _pre_night_ambient_key: String = ""


## Public: start/stop the night ambience loop; mirror of set_night_music_effects.
##
## ⛔ NIGHT USED TO TAKE THIS LAYER AND NEVER GIVE IT BACK. Enabling reaches play_ambient, which stops
## whatever was there; disabling called stop_ambient() and stopped. Measured 2026-09-18: village bed →
## night → dawn left `_current_ambient_key` empty with the player NOT playing, and rain → night → day
## lost the storm. The layer then stayed silent until a zone crossing, a weather change or a scene
## rebuild happened to write it, and a 24-minute cycle crosses dawn while the player stands still.
##
## ⛔ AND IT MAY ONLY GIVE BACK WHAT IT STILL HOLDS. If the weather starts DURING the night it stomps
## the crickets itself — night no longer owns the layer, so the key check below is what stops dawn
## restoring a stale snapshot over live rain.
##
## This is NOT the ownership question (whether night should outrank rain while it IS night, which is
## struktured's and stays registered). "Night ends and nothing hands the layer back" is wrong under
## every answer to that one.
func set_night_ambience(enabled: bool) -> void:
	## A place with a living soundscape owns its own night bed; two owners of one player would race at dawn.
	if soundscape_place() != "":
		_pre_night_ambient_key = ""
		return
	if enabled:
		if _current_ambient_key != NIGHT_AMBIENCE_KEY:
			_pre_night_ambient_key = _current_ambient_key
		if _sfx_manifest.has(NIGHT_AMBIENCE_KEY):
			play_ambient(NIGHT_AMBIENCE_KEY)
			## play_ambient stops the old bed BEFORE any of its four failure returns, so a night that cannot start leaves the layer silent with nothing armed to hand it back -- the dawn branch below keys on night being current and never fires. Restore here instead of waiting for it.
			if _current_ambient_key != NIGHT_AMBIENCE_KEY and _pre_night_ambient_key != "":
				play_ambient(_pre_night_ambient_key)
				_pre_night_ambient_key = ""
	else:
		if _current_ambient_key == NIGHT_AMBIENCE_KEY:
			if _pre_night_ambient_key != "":
				play_ambient(_pre_night_ambient_key)
			else:
				stop_ambient()
		_pre_night_ambient_key = ""


func _setup_night_ambience_listener() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not gs.has_signal("time_of_day_changed"):
		return
	if not gs.time_of_day_changed.is_connected(_on_time_of_day_changed_for_ambience):
		gs.time_of_day_changed.connect(_on_time_of_day_changed_for_ambience)
	if gs.has_method("is_night") and bool(gs.is_night()):
		set_night_ambience(true)


func _on_time_of_day_changed_for_ambience(band: String) -> void:
	set_night_ambience(band == "night")
## Duck-music bus setup + toggle (2026-07-16, cowir-main directive msg 2700).
## Downstream of MusicNight, so signal chain is: player → MusicNight (LPF+reverb)
## → MusicDuck (amplify) → Master. Ducking is a taper on the Amplify effect's
## volume_db (0→-6 over 250ms) rather than an enable/disable toggle — a hard
## step would be audibly obvious.
var _duck_tween: Tween = null
var _duck_active: bool = false
## Every object currently holding the dialogue duck. A BOOL could not serve more than one holder:
## OverworldNPC._start_dialogue creates its own NPCDialogue per NPC (each with its own CutsceneDialogue) and
## CutsceneDirector creates another, so the second one's release ended the first one's duck.
## ⛔ A SET, NOT A COUNT. A refcount fails toward "ducked forever" when a holder leaks; a set is
## idempotent per holder, so a double release cannot over-decrement, and the prune below drops a
## holder freed without releasing. Correct in BOTH orders -- my first sketch tracked a single OWNER
## and still released early when the owner finished first.
var _duck_holders: Array = []


func _ensure_music_duck_bus() -> void:
	if AudioServer.get_bus_index(MUSIC_DUCK_BUS) != -1:
		return  # already added (autoload re-init safety)
	var idx: int = AudioServer.bus_count
	AudioServer.bus_count = idx + 1
	AudioServer.set_bus_name(idx, MUSIC_DUCK_BUS)
	AudioServer.set_bus_send(idx, "Master")
	var amp := AudioEffectAmplify.new()
	amp.volume_db = 0.0  # transparent at rest; taper to DUCK_TARGET_DB when active
	AudioServer.add_bus_effect(idx, amp)
	# Stay enabled so the taper tween can smoothly move volume_db; leaving it
	# disabled would require an enable-flip at taper-start, which we chose to
	# avoid (see class doc — hard steps are audible).
	AudioServer.set_bus_effect_enabled(idx, 0, true)
	# Slot 1 (kill duck) is built here too, so the bus has one slot per source from boot.
	# Creating it lazily made the bus's SHAPE depend on whether a kill had happened yet.
	var kill_amp := AudioEffectAmplify.new()
	kill_amp.volume_db = 0.0
	AudioServer.add_bus_effect(idx, kill_amp)
	AudioServer.set_bus_effect_enabled(idx, KILL_DUCK_EFFECT_SLOT, true)


## Public: modal-dialogue enter/exit hook. Idempotent, tapered.
## Scope per cowir-main msg 2700: CutsceneDialogue + NPCDialogue only.
## Battle speech bubbles must NOT call this (they're seasoning, not
## conversation — ducking on every quip would exhaust the player).
## `holder` identifies the caller so two simultaneous conversations cannot end each other's duck.
## Omitting it keeps the old contract -- an unidentified release lifts the duck unconditionally --
## so a caller that does not know who it is behaves exactly as before.
func duck_music_for_dialogue(active: bool, holder: Object = null) -> void:
	## ⛔ RESOLVE THE BUS BEFORE CHANGING ANY STATE. This used to append the holder and set
	## `_duck_active` first and meet the `amp == null` return afterwards — leaving the latch claiming a
	## duck nobody applied. And because this function is deliberately idempotent, the NEXT real request
	## then matches the lying latch and returns: that conversation plays at full volume while the
	## system reports it as ducked. `duck_music_for_kill` already resolves `idx` and `amp` and returns
	## before touching anything; this is the sibling that had not travelled.
	var idx: int = AudioServer.get_bus_index(MUSIC_DUCK_BUS)
	if idx == -1:
		_ensure_music_duck_bus()
		idx = AudioServer.get_bus_index(MUSIC_DUCK_BUS)
	## COUNT-GUARDED like get_kill_duck_db: get_bus_effect errors on an empty bus BEFORE returning null.
	var amp = AudioServer.get_bus_effect(idx, 0) if idx != -1 and AudioServer.get_bus_effect_count(idx) > 0 else null
	if amp == null:
		return
	## A holder freed without releasing must not strand the duck; drop it before deciding.
	var live: Array = []
	for h in _duck_holders:
		if h != null and is_instance_valid(h):
			live.append(h)
	_duck_holders = live
	if holder != null:
		if active:
			if not _duck_holders.has(holder):
				_duck_holders.append(holder)
		else:
			_duck_holders.erase(holder)
	## Ducked while ANYONE still holds it. An unidentified caller still decides outright.
	var want: bool = active if holder == null else not _duck_holders.is_empty()
	if want == _duck_active:
		return  # idempotent, no thrash
	active = want
	_duck_active = want
	if _duck_tween and _duck_tween.is_valid():
		_duck_tween.kill()
	_duck_tween = create_tween()
	var target_db: float = DUCK_TARGET_DB if active else 0.0
	_duck_tween.tween_property(amp, "volume_db", target_db, DUCK_TAPER_TIME)


## Public: report whether music is currently ducked for dialogue.
func is_music_ducked_for_dialogue() -> bool:
	return _duck_active


## Kill-duck lives on its OWN Amplify (slot 1) instead of sharing the dialogue one: duck_music_for_dialogue() hardcodes slot 0 and KILLS any running tween, so one shared property would let a kill silently release an active dialogue duck mid-conversation. Serial Amplifies sum in dB, so the two sources compose (-6 dialogue + -4 kill = -10) with no shared state to coordinate.
var _kill_duck_tween: Tween = null


## Slot 0 is dialogue's (msg 2700); never write it from here.
func _ensure_kill_duck_effect() -> int:
	var idx: int = AudioServer.get_bus_index(MUSIC_DUCK_BUS)
	if idx == -1:
		_ensure_music_duck_bus()
		idx = AudioServer.get_bus_index(MUSIC_DUCK_BUS)
	if idx == -1:
		return -1
	# Not folded into _ensure_music_duck_bus(): that early-returns when the bus already
	# exists, so a bus built before this slot existed would never gain it.
	while AudioServer.get_bus_effect_count(idx) <= KILL_DUCK_EFFECT_SLOT:
		var amp := AudioEffectAmplify.new()
		amp.volume_db = 0.0
		AudioServer.add_bus_effect(idx, amp)
		AudioServer.set_bus_effect_enabled(idx, AudioServer.get_bus_effect_count(idx) - 1, true)
	return idx


## One-shot punctuation duck for a kill. Tier-gated by the CALLER (BattleScene owns turbo/autogrind); this only owns the bus math.
func duck_music_for_kill() -> void:
	var idx: int = _ensure_kill_duck_effect()
	## COUNT-GUARDED like get_kill_duck_db: get_bus_effect errors on a short bus BEFORE returning null.
	if idx == -1 or AudioServer.get_bus_effect_count(idx) <= KILL_DUCK_EFFECT_SLOT:
		return
	var amp = AudioServer.get_bus_effect(idx, KILL_DUCK_EFFECT_SLOT)
	if amp == null:
		return
	# Retrigger restarts the envelope from wherever it is rather than stacking a second
	# tween on the same property — two live tweens would fight and land anywhere.
	if _kill_duck_tween and _kill_duck_tween.is_valid():
		_kill_duck_tween.kill()
	_kill_duck_tween = create_tween()
	# Tween durations are ENGINE time, but the music this ducks runs on the mixer clock and
	# does not slow with battle speed. Bare, the 0.4s release costs 1.6s of wall clock at the
	# default 1x rung (engine 0.25) — a dropout, not the beat that was asked for. Ignoring the
	# time scale is the right primitive here rather than a `* time_scale` compensation, which
	# samples the scale ONCE at creation and so latches a hitlag's 0.1 if a kill lands inside
	# a crit window (cowir-battle measured that fragility, 2026-08-15).
	_kill_duck_tween.set_ignore_time_scale(true)
	_kill_duck_tween.tween_property(amp, "volume_db", KILL_DUCK_TARGET_DB, KILL_DUCK_ATTACK_TIME)
	_kill_duck_tween.tween_property(amp, "volume_db", 0.0, KILL_DUCK_RELEASE_TIME)


var _jingle_duck_tween: Tween = null


## A UI-channel cue that must LAYER over whatever play_ui just started, not replace it: the autogrind stop sting
## lands in the same frame as the stop-reason cue. Same trim, variant lookup and cooldown as play_ui, on its own voice.
func play_alert(sound_key: String) -> void:
	play_ui(sound_key, _alert_player)


## A short musical ditty over the bed (quest accepted): its own player so no menu blip cuts it, and a
## brief duck of the music bus on slot 2 — attack, hold for the cue's length, smooth release. The bed is
## never stopped or swapped, so nothing fights over the track and the area music carries on underneath.
func play_jingle(sound_key: String) -> bool:
	var ok := _try_play_sfx_from_manifest(_jingle_player, sound_key, JINGLE_PLAYER_BASE_DB, 1.0, false)
	if not ok:
		play_ui(sound_key)
		return false
	var length: float = 1.0
	if _jingle_player.stream:
		length = _jingle_player.stream.get_length()
	print("[MUSIC] jingle %s (%.2fs) ducking bed to %.1f dB" % [sound_key, length, JINGLE_DUCK_TARGET_DB])
	_duck_music_for_jingle(length)
	return true


func _duck_music_for_jingle(length: float) -> void:
	var idx: int = _ensure_kill_duck_effect()
	if idx == -1:
		return
	while AudioServer.get_bus_effect_count(idx) <= JINGLE_DUCK_EFFECT_SLOT:
		var a := AudioEffectAmplify.new()
		a.volume_db = 0.0
		AudioServer.add_bus_effect(idx, a)
		AudioServer.set_bus_effect_enabled(idx, AudioServer.get_bus_effect_count(idx) - 1, true)
	var amp = AudioServer.get_bus_effect(idx, JINGLE_DUCK_EFFECT_SLOT)
	if amp == null:
		return
	if _jingle_duck_tween and _jingle_duck_tween.is_valid():
		_jingle_duck_tween.kill()
	_jingle_duck_tween = create_tween()
	_jingle_duck_tween.set_ignore_time_scale(true)
	_jingle_duck_tween.tween_property(amp, "volume_db", JINGLE_DUCK_TARGET_DB, JINGLE_DUCK_ATTACK_TIME)
	_jingle_duck_tween.tween_interval(maxf(length - JINGLE_DUCK_ATTACK_TIME - 0.2, 0.1))
	_jingle_duck_tween.tween_property(amp, "volume_db", 0.0, JINGLE_DUCK_RELEASE_TIME)


var _charge_duck_tween: Tween = null
## Every boss currently charging. A set, like _duck_holders: one boss's release must not lift another's charge.
var _charge_holders: Array = []


func _ensure_charge_duck_effect() -> int:
	var idx: int = _ensure_kill_duck_effect()
	if idx == -1:
		return -1
	while AudioServer.get_bus_effect_count(idx) <= CHARGE_DUCK_EFFECT_SLOT:
		var a := AudioEffectAmplify.new()
		a.volume_db = 0.0
		AudioServer.add_bus_effect(idx, a)
		AudioServer.set_bus_effect_enabled(idx, AudioServer.get_bus_effect_count(idx) - 1, true)
	return idx


## The bed dips while ANY boss charges; the caller tier-gates the dip only, so a release always lands.
func duck_for_charge(charging: bool, boss: Object = null) -> void:
	var idx: int = _ensure_charge_duck_effect()
	if idx == -1 or AudioServer.get_bus_effect_count(idx) <= CHARGE_DUCK_EFFECT_SLOT:
		return
	var amp = AudioServer.get_bus_effect(idx, CHARGE_DUCK_EFFECT_SLOT)
	if amp == null:
		return
	var live: Array = []
	for h in _charge_holders:
		if h != null and is_instance_valid(h):
			live.append(h)
	_charge_holders = live
	if charging:
		if not _charge_holders.has(boss):
			_charge_holders.append(boss)
	else:
		_charge_holders.erase(boss)
	var target: float = CHARGE_DUCK_TARGET_DB if not _charge_holders.is_empty() else 0.0
	if _charge_duck_tween and _charge_duck_tween.is_valid():
		_charge_duck_tween.kill()
	if is_equal_approx(amp.volume_db, target):
		return
	_charge_duck_tween = create_tween()
	_charge_duck_tween.set_ignore_time_scale(true)  # the bed runs on the mixer clock; see duck_music_for_kill
	var t: float = CHARGE_DUCK_ATTACK_TIME if target < 0.0 else CHARGE_DUCK_RELEASE_TIME
	_charge_duck_tween.tween_property(amp, "volume_db", target, t).set_trans(Tween.TRANS_SINE)


## Battle over or left: no boss is charging any more, whoever forgot to say so.
func clear_charge_duck() -> void:
	_charge_holders.clear()
	duck_for_charge(false)


## True while any boss holds the charge duck. Test seam.
func is_music_ducked_for_charge() -> bool:
	return not _charge_holders.is_empty()


## Public: current charge-duck attenuation in dB (0.0 at rest). Test seam.
func get_charge_duck_db() -> float:
	var idx: int = AudioServer.get_bus_index(MUSIC_DUCK_BUS)
	if idx == -1 or AudioServer.get_bus_effect_count(idx) <= CHARGE_DUCK_EFFECT_SLOT:
		return 0.0
	var amp = AudioServer.get_bus_effect(idx, CHARGE_DUCK_EFFECT_SLOT)
	return amp.volume_db if amp else 0.0


## Public: current jingle-duck attenuation in dB (0.0 at rest). Test seam.
func get_jingle_duck_db() -> float:
	var idx: int = AudioServer.get_bus_index(MUSIC_DUCK_BUS)
	if idx == -1 or AudioServer.get_bus_effect_count(idx) <= JINGLE_DUCK_EFFECT_SLOT:
		return 0.0
	var amp = AudioServer.get_bus_effect(idx, JINGLE_DUCK_EFFECT_SLOT)
	return amp.volume_db if amp else 0.0


## Public: current kill-duck attenuation in dB (0.0 at rest). Test seam — reading the bus is the only way to observe this without ears.
func get_kill_duck_db() -> float:
	var idx: int = AudioServer.get_bus_index(MUSIC_DUCK_BUS)
	if idx == -1 or AudioServer.get_bus_effect_count(idx) <= KILL_DUCK_EFFECT_SLOT:
		return 0.0
	var amp = AudioServer.get_bus_effect(idx, KILL_DUCK_EFFECT_SLOT)
	return amp.volume_db if amp else 0.0


## Footsteps on their OWN player, and this one moves the CUTTER rather than the cue.
## MEASURED 2026-09-11: play_ui("quest_complete") then play_footstep("grass") left the UI player
## holding footstep_grass_v2.ogg. quest_complete is 1.53s and portal_activate 2.00s, against a
## step that fires every few hundred ms while walking — so the quest jingle survived until the
## player's next step, which is immediately.
##
## Fourth instance of one class today (death cries, voice lines, the group flourish, this), and
## the first where the fix goes the other way: the UI player carries 41 cues and enumerating the
## long ones would need extending for every future cue. Footsteps are the one FREQUENT member, so
## moving them covers the whole channel and nothing to maintain. A step replacing a step is still
## correct — that is what walking sounds like.
## Cutscene cues on their own voice. The VICTIMS are enumerable here where they were not on
## 2026-09-11: _step_play_sfx is a single call site, so this needs no list of long cues.
func play_cutscene_sfx(sound_key: String) -> void:
	"""A cutscene's own SFX — same resolution as play_ui, on a voice no menu blip touches."""
	## Two voices, newest always on _cutscene_player: a cue still sounding moves to the tail role instead of being cut.
	var handed_over: bool = _cutscene_player != null and _cutscene_tail_player != null and _cutscene_player.playing
	if handed_over:
		_swap_cutscene_voices()
	play_ui(sound_key, _cutscene_player)
	## A play the cooldown swallowed started nothing: hand the role back so _cutscene_player still names the cue that sounds.
	if handed_over and not _cutscene_player.playing:
		_swap_cutscene_voices()
	if _cutscene_player:
		_cutscene_player.pitch_scale = 1.0  # a scene's cue is played once and may be music: no repeat-fatigue jitter (his log: stinger at 1.04, fanfares 0.95-1.04)


func _swap_cutscene_voices() -> void:
	var newest: AudioStreamPlayer = _cutscene_player
	_cutscene_player = _cutscene_tail_player
	_cutscene_tail_player = newest


## A skipped scene takes its sound with it: both voices, so one stop cuts the newest cue and the tail under it.
func stop_cutscene_sfx() -> void:
	for voice in [_cutscene_player, _cutscene_tail_player]:
		if voice and voice.playing:
			voice.stop()

func play_footstep(terrain: String = "grass") -> void:
	"""Play a footstep sound for the given terrain type (grass, stone, sand)."""
	var key = "footstep_" + terrain
	_try_play_sfx_from_manifest(_footstep_player, key)


func play_status(status_name: String) -> void:
	## Examples from abilities.json, not from an add_status("literal") grep (0 for poison/sleep/confuse/burn, all reachable); paralyze is 0 in both and read as an unreachable cue.
	"""Play sound for a status effect application (poison, sleep, confuse, burn, stun, etc.)"""
	var key = "status_" + status_name.to_lower()
	var level: float = _battle_level(key)
	if _try_play_sfx_from_manifest(_battle_player, key, level):
		return
	if SOUNDS.has(key):
		_play_sound(_battle_player, _synth_params(key, level))
		return
	## Two vocabularies arrive here — BattleScene passes the ability's EFFECT (memory_leak_status) and BattleManager the status the engine STORES — so resolve through the applier's own map, as every autobattle/autogrind rule path already does. Exact key first is load-bearing: status_burn is authored, status_burning is not.
	var canonical: String = Combatant.resolve_status_alias(status_name.to_lower())
	if canonical != status_name.to_lower():
		var alias_key: String = "status_" + canonical
		var alias_level: float = _battle_level(alias_key)
		if _try_play_sfx_from_manifest(_battle_player, alias_key, alias_level):
			return
		if SOUNDS.has(alias_key):
			_play_sound(_battle_player, _synth_params(alias_key, alias_level))
			return
	# Fallback: generic descending blip for unknown statuses
	## The generic blip is the DESIGNED fallback for an unauthored status, so it is the most
	## reachable of these — measured 2026-09-18: after corruption_ap_flicker (-6) it played at
	## -12.00 instead of -6.00, inheriting whatever the previous battle cue left.
	_play_sound(_battle_player, {"freq": 350, "duration": 0.2, "type": "descending", "volume_db": level})


## Manifest-gated status cue for callers that must stay SILENT when unauthored — the blip above is struktured's ruling-15 "not even close to good", and buffs fire far too often to spend it on them.
## True when a SPECIFIC status_* cue was served within the window. EffectSystem's generic BUFF/DEBUFF
## sting asks this so it cannot double an authored cue that BattleScene already played for the same action.
func status_cue_just_played(window_ms: int = 120) -> bool:
	var now: int = Time.get_ticks_msec()
	for key in _sfx_cooldowns:
		## A resist is an outcome too: the generic debuff sting over its tink said the ailment had landed.
		if (str(key).begins_with("status_") or key == "resist_deflect") and now - int(_sfx_cooldowns[key]) <= window_ms:
			return true
	return false


func play_status_if_authored(sound_key: String) -> bool:
	## HEARD, not HANDLED. _try_play_sfx_from_manifest returns true for a cooldown suppression too,
	## and this return is documented by its caller (BattleScene._cue_if_turn_skipped) as "whether the
	## cue actually fired, so a test can assert BEHAVIOUR" — a claim the raw return cannot support.
	## Measured: two skips in one frame both returned true, the second having played nothing.
	if not _try_play_sfx_from_manifest(_battle_player, sound_key, _battle_level(sound_key)):
		return false
	return not _sfx_suppressed_by_cooldown


## Sound Generation

## The player's own generator, created once and never released while the process lives. Each play() still gets a fresh playback and ring buffer.
func _procedural_generator_for(player: AudioStreamPlayer, sample_rate: int) -> AudioStreamGenerator:
	var key: int = player.get_instance_id()
	var generator: AudioStreamGenerator = _procedural_generators.get(key, null)
	if generator == null:
		generator = AudioStreamGenerator.new()
		_procedural_generators[key] = generator
	generator.mix_rate = sample_rate
	return generator


func _play_sound(player: AudioStreamPlayer, params: Dictionary) -> void:
	"""Generate and play a procedural sound"""
	var sample_rate = 22050
	var duration = params.get("duration", 0.1)
	var freq = params.get("freq", 440.0)
	var sound_type = params.get("type", "blip")
	## Default to the PLAYER'S level, not 0.0. volume_db is CHANNEL state — every player is built
	## at a design-intent base (SFX_UI_BASE_DB -16, SFX_BATTLE_BASE_DB -6, …) and set_sfx_volume
	## re-asserts those "in case a caller mutated them". _play_sound was that caller: a 0.0 default
	## overwrote the base, so the six procedural-only UI cues played 16 dB above every menu blip,
	## and a later file cue passing NAN ("preserve the channel base") inherited 0.0 instead.
	var volume_db = params.get("volume_db", player.volume_db)

	var generator: AudioStreamGenerator = _procedural_generator_for(player, sample_rate)

	player.stream = generator
	player.volume_db = volume_db
	## Players are SHARED and _try_play_sfx_from_manifest writes pitch_scale on every file cue —
	## the combo bias plus a ±5% jitter. Without this reset a synth cue inherits the last file
	## cue's pitch: measured 1.1013 after one biased hit, ~2 semitones sharp and ~10% shorter.
	## The procedural path biases by FREQUENCY (play_battle_scaled multiplies params.freq), so
	## an inherited pitch_scale applies the same bias a second time.
	player.pitch_scale = 1.0
	player.play()
	if _should_log_cue("procedural_" + sound_type):
		print("[SFX] procedural %s freq=%s dur=%s (%s)" % [sound_type, str(freq), str(duration), player.name])

	var playback = player.get_stream_playback()
	if not playback:
		return

	var samples = int(sample_rate * duration)

	match sound_type:
		"blip":
			_generate_blip(playback, samples, freq, sample_rate, duration)
		"rising":
			_generate_rising(playback, samples, freq, sample_rate, duration)
		"falling":
			_generate_falling(playback, samples, freq, sample_rate, duration)
		"chord":
			_generate_chord(playback, samples, freq, sample_rate, duration)
		"double_blip":
			_generate_double_blip(playback, samples, freq, sample_rate, duration)
		"boom":
			_generate_boom(playback, samples, freq, sample_rate, duration)
		"explosion":
			_generate_explosion(playback, samples, freq, sample_rate, duration)
		"da_ding":
			_generate_da_ding(playback, samples, freq, sample_rate, duration)
		"low_pulse":
			_generate_low_pulse(playback, samples, freq, sample_rate, duration)
		"noise_hit":
			_generate_noise_hit(playback, samples, freq, sample_rate, duration)
		"swoosh":
			_generate_swoosh(playback, samples, sample_rate, duration)
		"impact":
			_generate_impact(playback, samples, freq, sample_rate, duration)
		"thud":
			_generate_thud(playback, samples, freq, sample_rate, duration)
		"sparkle":
			_generate_sparkle(playback, samples, freq, sample_rate, duration)
		"ascending":
			_generate_ascending(playback, samples, freq, sample_rate, duration)
		"descending":
			_generate_descending(playback, samples, freq, sample_rate, duration)
		"fanfare":
			_generate_fanfare(playback, samples, sample_rate, duration)
		"sad":
			_generate_sad(playback, samples, sample_rate, duration)
		"fire":
			_generate_fire(playback, samples, sample_rate, duration)
		"ice":
			_generate_ice(playback, samples, freq, sample_rate, duration)
		"electric":
			_generate_electric(playback, samples, freq, sample_rate, duration)
		"holy":
			_generate_holy(playback, samples, freq, sample_rate, duration)
		"dark":
			_generate_dark(playback, samples, freq, sample_rate, duration)
		"slash":
			_generate_slash(playback, samples, sample_rate, duration)
		"heal":
			_generate_heal(playback, samples, freq, sample_rate, duration)
		"dying_fall":
			_generate_dying_fall(playback, samples, freq, sample_rate, duration)
		"vanish_shimmer":
			_generate_vanish_shimmer(playback, samples, freq, sample_rate, duration)
		"woozy":
			_generate_woozy(playback, samples, freq, sample_rate, duration)
		"crackle_lock":
			_generate_crackle_lock(playback, samples, freq, sample_rate, duration)
		"tier_zoom_out":
			_generate_tier_zoom_out(playback, samples, freq, sample_rate, duration)
		"tier_zoom_in":
			_generate_tier_zoom_in(playback, samples, freq, sample_rate, duration)
		"alarm_low":
			_generate_alarm_low(playback, samples, freq, sample_rate, duration)
		"glitch":
			_generate_glitch(playback, samples, freq, sample_rate, duration)
		_:
			_generate_blip(playback, samples, freq, sample_rate, duration)


## Sound Generators

func _generate_blip(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = 1.0 - (t / dur)
		var sample = sin(t * freq * TAU) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_rising(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var f = freq + (t * 400.0)
		var envelope = 1.0 - (t / dur)
		var sample = sin(t * f * TAU) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_falling(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var f = freq - (t * 200.0)
		var envelope = 1.0 - (t / dur)
		var sample = sin(t * max(f, 100) * TAU) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_chord(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = 1.0 - (t / dur)
		var sample = sin(t * freq * TAU) * 0.5 + sin(t * freq * 1.5 * TAU) * 0.3
		playback.push_frame(Vector2(sample * envelope, sample * envelope) * 0.25)


func _generate_double_blip(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	var half = samples / 2
	for i in range(samples):
		var t = float(i) / rate
		var local_t = float(i % half) / float(half)
		var envelope = 1.0 - local_t
		var sample = sin(t * freq * TAU) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_boom(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	"""Generate a powerful boom sound for Advance action"""
	for i in range(samples):
		var t = float(i) / rate
		# Fast attack, slow decay
		var envelope = pow(1.0 - (t / dur), 1.5) if t < dur * 0.1 else pow(1.0 - (t / dur), 0.8)
		# Low frequency boom with harmonics
		var boom = sin(t * freq * TAU) * 0.5
		boom += sin(t * freq * 0.5 * TAU) * 0.3  # Sub bass
		boom += sin(t * freq * 2 * TAU) * 0.15  # Harmonic
		# Add impact noise at the start
		var impact = randf_range(-0.5, 0.5) * max(0, 1.0 - t * 20) if t < 0.05 else 0.0
		var sample = (boom + impact) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.5)


func _generate_explosion(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	"""Generate an aggressive explosion/bomb sound"""
	for i in range(samples):
		var t = float(i) / rate
		# Sharp attack, rumbling decay
		var attack = 1.0 if t < 0.02 else pow(1.0 - ((t - 0.02) / (dur - 0.02)), 0.6)

		# Very low rumble
		var rumble = sin(t * freq * TAU) * 0.4
		rumble += sin(t * freq * 0.5 * TAU) * 0.5  # Deep sub bass
		rumble += sin(t * freq * 0.25 * TAU) * 0.3  # Even deeper

		# Chaotic noise burst at start
		var noise_intensity = max(0, 1.0 - t * 8)
		var noise = randf_range(-1.0, 1.0) * noise_intensity * 0.7

		# Distortion/crunch
		var crunch = sin(t * freq * 3 * TAU) * 0.2 * max(0, 1.0 - t * 4)

		var sample = (rumble + noise + crunch) * attack
		# Soft clip for extra punch
		sample = clamp(sample * 1.5, -1.0, 1.0)
		playback.push_frame(Vector2(sample, sample) * 0.6)


func _generate_da_ding(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	"""Generate a pleasant da-ding notification sound for player turn"""
	var note1_dur = dur * 0.4
	var note2_start = dur * 0.35
	var note1_freq = freq * 0.75  # Lower note first (G)
	var note2_freq = freq  # Higher note second (A)

	for i in range(samples):
		var t = float(i) / rate
		var sample = 0.0

		# First note (da)
		if t < note1_dur:
			var env1 = sin((t / note1_dur) * PI)
			sample += sin(t * note1_freq * TAU) * env1 * 0.4
			sample += sin(t * note1_freq * 2 * TAU) * env1 * 0.15  # Harmonic

		# Second note (ding) - slightly overlapping
		if t > note2_start:
			var t2 = t - note2_start
			var remaining = dur - note2_start
			var env2 = pow(1.0 - (t2 / remaining), 0.5)
			sample += sin(t2 * note2_freq * TAU) * env2 * 0.5
			sample += sin(t2 * note2_freq * 2 * TAU) * env2 * 0.2  # Harmonic
			sample += sin(t2 * note2_freq * 3 * TAU) * env2 * 0.1  # Bell-like

		playback.push_frame(Vector2(sample, sample) * 0.4)


func _generate_low_pulse(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = sin(t / dur * PI)
		var sample = sin(t * freq * TAU) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.4)


func _generate_noise_hit(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = pow(1.0 - (t / dur), 2)
		var noise = randf_range(-1.0, 1.0)
		var tone = sin(t * freq * TAU)
		var sample = (noise * 0.6 + tone * 0.4) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.35)


func _generate_swoosh(playback: AudioStreamGeneratorPlayback, samples: int, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = sin(t / dur * PI)
		var noise = randf_range(-1.0, 1.0)
		playback.push_frame(Vector2(noise * envelope, noise * envelope) * 0.2)


func _generate_impact(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = pow(1.0 - (t / dur), 3)
		var noise = randf_range(-1.0, 1.0) * 0.5
		var tone = sin(t * freq * TAU) * 0.5
		var sample = (noise + tone) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.4)


func _generate_thud(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	var frames := _thud_frames(samples, freq, rate, dur)
	# push_buffer takes all or nothing; a short buffer still gets as much as fits, as before.
	if not playback.push_buffer(frames):
		for frame in frames:
			playback.push_frame(frame)


## Every crit (3,969 samples) and every kill (6,174) recomputed the same thud on the main thread; a fast grind lands several in one frame.
static var _thud_cache: Dictionary = {}
const THUD_CACHE_LIMIT := 8


static func _thud_frames(samples: int, freq: float, rate: int, dur: float) -> PackedVector2Array:
	var key := "%d|%s|%d|%s" % [samples, freq, rate, dur]
	if _thud_cache.has(key):
		return _thud_cache[key]
	var frames := PackedVector2Array()
	frames.resize(samples)
	for i in range(samples):
		var t = float(i) / rate
		var f = freq * pow(0.5, t * 10)
		var envelope = pow(1.0 - (t / dur), 2)
		var sample = sin(t * f * TAU) * envelope
		frames[i] = Vector2(sample, sample) * 0.4
	# damage_taken's synth fallback bends its freq per hit, so an unbounded cache would grow; crit and kill come first and stay.
	if _thud_cache.size() < THUD_CACHE_LIMIT:
		_thud_cache[key] = frames
	return frames


func _generate_sparkle(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = sin(t / dur * PI)
		var sparkle = sin(t * freq * TAU) * 0.3 + sin(t * freq * 2 * TAU) * 0.2 + sin(t * freq * 3 * TAU) * 0.1
		var shimmer = sin(t * 20 * TAU) * 0.3 + 0.7
		playback.push_frame(Vector2(sparkle * envelope * shimmer, sparkle * envelope * shimmer) * 0.3)


func _generate_ascending(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var f = freq * pow(2.0, t / dur)
		var envelope = sin(t / dur * PI)
		var sample = sin(t * f * TAU) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_descending(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var f = freq * pow(0.5, t / dur)
		var envelope = sin(t / dur * PI)
		var sample = sin(t * f * TAU) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_fanfare(playback: AudioStreamGeneratorPlayback, samples: int, rate: int, dur: float) -> void:
	# Simple victory jingle: C-E-G-C (octave)
	var notes = [523.25, 659.25, 783.99, 1046.50]  # C5, E5, G5, C6
	var note_dur = dur / 4.0

	for i in range(samples):
		var t = float(i) / rate
		var note_idx = int(t / note_dur) % 4
		var note_t = fmod(t, note_dur)
		var freq = notes[note_idx]
		var envelope = 1.0 - (note_t / note_dur) * 0.5
		var sample = sin(note_t * freq * TAU) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.25)


func _generate_sad(playback: AudioStreamGeneratorPlayback, samples: int, rate: int, dur: float) -> void:
	# Descending minor progression
	var freq = 300.0
	for i in range(samples):
		var t = float(i) / rate
		var f = freq * pow(0.7, t / dur)
		var envelope = 1.0 - (t / dur)
		var sample = sin(t * f * TAU) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_fire(playback: AudioStreamGeneratorPlayback, samples: int, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = sin(t / dur * PI)
		var crackle = randf_range(-1.0, 1.0) * 0.4
		var roar = sin(t * 150 * TAU) * 0.3 + sin(t * 200 * TAU) * 0.2
		var sample = (crackle + roar) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.35)


func _generate_ice(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = sin(t / dur * PI)
		var shimmer = sin(t * freq * TAU) * 0.4 + sin(t * freq * 1.5 * TAU) * 0.3
		var crystal = sin(t * 2000 * TAU) * 0.1 * sin(t * 10 * TAU)
		var sample = (shimmer + crystal) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_electric(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = pow(1.0 - (t / dur), 0.5)
		var buzz = sin(t * freq * TAU) * 0.3
		var crackle = randf_range(-1.0, 1.0) * 0.4 if randf() > 0.7 else 0.0
		var sample = (buzz + crackle) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.35)


func _generate_holy(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = sin(t / dur * PI)
		var chord = sin(t * freq * TAU) * 0.3 + sin(t * freq * 1.25 * TAU) * 0.25 + sin(t * freq * 1.5 * TAU) * 0.2
		var shimmer = sin(t * 30 * TAU) * 0.2 + 0.8
		var sample = chord * envelope * shimmer
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_dark(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = sin(t / dur * PI)
		var growl = sin(t * freq * TAU) * 0.4 + sin(t * freq * 0.5 * TAU) * 0.3
		var rumble = randf_range(-0.2, 0.2)
		var sample = (growl + rumble) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.35)


func _generate_slash(playback: AudioStreamGeneratorPlayback, samples: int, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = pow(1.0 - (t / dur), 2)
		var swoosh = randf_range(-1.0, 1.0) * 0.6
		var impact = sin(t * 200 * TAU) * 0.3 if t < 0.05 else 0.0
		var sample = (swoosh + impact) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_heal(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	for i in range(samples):
		var t = float(i) / rate
		var envelope = sin(t / dur * PI)
		var f = freq + sin(t * 5 * TAU) * 50
		var tone = sin(t * f * TAU) * 0.4
		var sparkle = sin(t * f * 2 * TAU) * 0.2 + sin(t * f * 3 * TAU) * 0.1
		var sample = (tone + sparkle) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_dying_fall(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	"""Enemy death: pitch rapidly falls and fades — classic SNES monster defeat chirp"""
	for i in range(samples):
		var t = float(i) / rate
		# Pitch drops fast at the start, then levels off at a low rumble
		var f = freq * pow(0.15, t / dur)
		f = max(f, 40.0)
		# Sharp attack, then decays into silence
		var envelope = pow(1.0 - (t / dur), 1.5)
		# Square-ish wave for retro crunch
		var square = sign(sin(t * f * TAU)) * 0.5
		# Add some noise at the moment of impact
		var noise = randf_range(-0.3, 0.3) * max(0.0, 1.0 - t * 6.0)
		var sample = (square + noise) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.35)


func _generate_vanish_shimmer(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	"""FF-style monster vanish: soft high-pitched shimmer that fades to silence"""
	for i in range(samples):
		var t = float(i) / rate
		var progress = t / dur
		# Gentle pitch rise then fade
		var f = freq * (1.0 + progress * 0.3)
		# Soft sine with slight detuned harmonic for shimmer
		var sine1 = sin(t * f * TAU) * 0.3
		var sine2 = sin(t * f * 1.5 * TAU) * 0.15
		var sine3 = sin(t * f * 2.01 * TAU) * 0.08
		# Quick fade envelope — sharp start, smooth decay
		var envelope = pow(1.0 - progress, 2.5) * min(1.0, t * 40.0)
		var sample = (sine1 + sine2 + sine3) * envelope
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_woozy(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	"""Status ailment (poison/sleep/confuse): warbling pitch wobble, murky tone"""
	for i in range(samples):
		var t = float(i) / rate
		# Slow wobble — detune effect
		var wobble = sin(t * 4.0 * TAU) * 40.0
		var f = freq + wobble
		# Bell-curve envelope — swell and fade
		var envelope = sin(t / dur * PI)
		# Slightly detuned second harmonic for queasy feel
		var tone = sin(t * f * TAU) * 0.45 + sin(t * f * 1.04 * TAU) * 0.25
		var sample = tone * envelope
		playback.push_frame(Vector2(sample, sample) * 0.28)


func _generate_crackle_lock(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	"""Paralyze: electric crackle that stutters and locks — high-frequency snap"""
	for i in range(samples):
		var t = float(i) / rate
		var envelope = pow(1.0 - (t / dur), 0.8)
		# Stutter pattern: brief silence windows simulate the "lock" of paralysis
		var stutter = 1.0 if fmod(t * 18.0, 1.0) > 0.35 else 0.0
		# High buzz with random crackle
		var buzz = sin(t * freq * TAU) * 0.35
		var crackle = randf_range(-1.0, 1.0) * 0.5 if randf() > 0.55 else 0.0
		var sample = (buzz + crackle) * envelope * stutter
		playback.push_frame(Vector2(sample, sample) * 0.3)


func _generate_tier_zoom_out(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	"""Tier 1 -> Dashboard: whoosh sweep downward, wide stereo spread.
	   Frequency slides from high to low (zooming out perspective)."""
	for i in range(samples):
		var t = float(i) / rate
		var progress = t / dur
		# Pitch sweeps from 2x to 0.4x — steep downward swoop
		var sweep_freq = freq * (2.0 - progress * 1.6)
		var envelope = sin(progress * PI)
		# Noise whoosh underneath — the "air rush" of pulling back
		var noise = randf_range(-1.0, 1.0) * 0.3 * envelope
		var tone = _triangle_wave(t * sweep_freq) * 0.5 * envelope
		var s = (tone + noise) * 0.35
		# Stereo spread: left leads, right slightly delayed for width
		var l = s * (1.0 - progress * 0.3)
		var r = s * (0.7 + progress * 0.3)
		playback.push_frame(Vector2(l, r))


func _generate_tier_zoom_in(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	"""Dashboard -> Tier 1: sharp rising snap, focused center.
	   Quick ascending blip with a percussive attack — snapping back in."""
	for i in range(samples):
		var t = float(i) / rate
		var progress = t / dur
		# Fast rise then hold — "snap into focus"
		var sweep_freq = freq * (0.5 + progress * 1.2)
		# Sharp attack, quick decay
		var envelope = pow(1.0 - progress, 1.8) if progress > 0.1 else progress * 10.0
		var tone = _pulse_wave(t * sweep_freq, 0.3) * 0.55 * envelope
		# Tight transient click at start
		var click = randf_range(-0.4, 0.4) * max(0.0, 1.0 - progress * 12.0)
		var s = (tone + click) * 0.38
		playback.push_frame(Vector2(s, s))


func _generate_alarm_low(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	"""Low repeating alarm — two-tone warble for HP/danger interrupts."""
	for i in range(samples):
		var t = float(i) / rate
		var progress = t / dur
		# Alternate between two tones every 0.1s
		var alt_freq = freq if fmod(t, 0.2) < 0.1 else freq * 1.4
		var envelope = (1.0 - progress) * (0.7 + 0.3 * sin(t * 12.0))
		var tone = sin(t * alt_freq * TAU) * 0.6 * envelope
		var s = tone * 0.4
		playback.push_frame(Vector2(s, s))


func _generate_glitch(playback: AudioStreamGeneratorPlayback, samples: int, freq: float, rate: int, dur: float) -> void:
	"""Glitchy corruption sound — bitcrushed noise with intermittent tone."""
	for i in range(samples):
		var t = float(i) / rate
		var progress = t / dur
		var envelope = 1.0 - progress * progress
		# Crushed noise
		var noise = randf_range(-1.0, 1.0) * 0.4
		# Quantize to simulate bitcrushing
		noise = round(noise * 4.0) / 4.0
		# Intermittent square wave
		var gate = 1.0 if fmod(t, 0.08) < 0.04 else 0.3
		var tone = _pulse_wave(t * freq, 0.15) * 0.3 * gate
		var s = (noise * 0.5 + tone) * envelope * 0.35
		playback.push_frame(Vector2(s, s))


## ============================================================================
## MUSIC SYSTEM
## ============================================================================
## Stub implementation - generates procedural 16-bit style battle music
## Replace _generate_battle_music() internals with file loading when real
## music assets are available (e.g., load("res://assets/audio/battle.ogg"))

## Whether an id can sound IN THIS BUILD: unlike has_music_track below, this `load()`s the
## file, so an id the manifest lists but the export dropped answers FALSE here and TRUE there.
## The Web preset drops 54 music files while the manifest that lists them ships intact.
func music_is_available(track_id: String) -> bool:
	_load_music_manifest()
	var entry: Variant = _music_manifest.get(track_id, {})
	if not (entry is Dictionary):
		return true
	var path: String = str((entry as Dictionary).get("file", ""))
	## No file at all means a procedural path owns this id, and those always play.
	if path == "":
		return true
	if not path.begins_with("res://"):
		path = "res://" + path
	## ⛔ THE OLD REASON HERE WAS MEASURED FALSE ON 2026-09-17 AND IS KEPT ONLY AS A WARNING.
	## It said "ResourceLoader.exists() reports FALSE for resources that ARE present in a web PCK".
	## cowir-main built a real .pck on godot 4.4.1 and ran the probe INSIDE it:
	##     res://tex.png  res://snd.ogg     exists() TRUE   file_exists() FALSE   load() TRUE
	##     res://plain.json                 exists() TRUE   file_exists() TRUE    load() TRUE
	## exists() RESOLVES THROUGH THE PACKED .import SIDECAR and is correct for imported resources.
	## `FileAccess.file_exists()` is the one that is genuinely wrong for them. The 2026-03-30
	## comment below named BOTH and was right about one; six months of citations, including two of
	## mine today, inherited the wrong half.
	##
	## load() stays, because this function wants the authoritative answer and Godot caches by path,
	## so the check is a hit the caller was going to take anyway -- NOT because exists() is broken.
	if load(path) != null:
		return true
	## Absent from this build. Only ids with a procedural arm still make sound.
	return track_id.begins_with("battle_") or track_id.begins_with("boss")


## Whether the manifest's own FILE for this id is in this build — no procedural-arm rescue, unlike music_is_available. A desktop_only theme on web answers false.
func music_file_in_build(track_id: String) -> bool:
	_load_music_manifest()
	var entry: Variant = _music_manifest.get(track_id, {})
	if not (entry is Dictionary) or str((entry as Dictionary).get("file", "")) == "":
		return false
	var path: String = str((entry as Dictionary).get("file", ""))
	if not path.begins_with("res://"):
		path = "res://" + path
	return load(path) != null


## True when play_music(track) will actually produce audio — a manifest entry
## or a procedural arm. play_music crossfades the CURRENT track out before it
## resolves, so an unknown id leaves the scene silent rather than unchanged;
## callers that would rather keep the existing music check this first.
static func has_music_track(track: String) -> bool:
	if track == "":
		return false
	_load_music_manifest()
	if _music_manifest.has(track):
		return true
	# Mirrors play_music's own resolution order: generic names take the world
	# suffix, battle_*/boss* fall back to the generic procedural themes.
	if track in ["battle", "boss", "danger", "victory", "title", "autogrind", "game_over"]:
		return true
	return track.begins_with("battle_") or track.begins_with("boss")


static func _load_music_manifest() -> void:
	if _manifest_loaded:
		return
	# Do NOT set _manifest_loaded until successful — allows retry if PCK isn't ready yet
	# Tick 276: added the file_exists pre-check (was missing — pre-fix
	# a deleted/moved music_manifest.json conflated with a permission
	# issue under the single "Cannot open" warning, no path printed).
	# Aligns with _load_sfx_manifest's 5-stage shape from tick 166.
	var file_path: String = "res://data/music_manifest.json"
	if not FileAccess.file_exists(file_path):
		push_warning("[MUSIC] music_manifest.json not found at %s — procedural fallbacks only, will retry next call" % file_path)
		return
	var file = FileAccess.open(file_path, FileAccess.READ)
	if not file:
		push_warning("[MUSIC] music_manifest.json exists but FileAccess.open failed at %s — will retry next call" % file_path)
		return
	var parsed = JSON.parse_string(file.get_as_text())
	## Tick 166: split the conflated failure modes. Pre-fix the
	## fallback warning ("Failed to parse") fired for parse failure
	## AND root-type mismatch AND missing "tracks" key — devs
	## couldn't tell which was the real cause. Now each surfaces
	## distinctly.
	if parsed == null:
		push_warning("[MUSIC] music_manifest.json parse error — will retry")
		return
	if not (parsed is Dictionary):
		push_warning("[MUSIC] music_manifest.json parsed but root is not a Dictionary — will retry")
		return
	if not parsed.has("tracks"):
		push_warning("[MUSIC] music_manifest.json parsed but missing 'tracks' key — manifest empty, will retry")
		return
	_music_manifest = parsed["tracks"]
	_manifest_loaded = true  # Only set after successful load
	if _music_manifest.size() > 0:
		print("[MUSIC] Loaded music manifest: %d tracks" % _music_manifest.size())


func _try_play_from_manifest(track_id: String) -> bool:
	_load_music_manifest()
	if not _music_manifest.has(track_id):
		return false
	var entry = _music_manifest[track_id]
	var path = entry.get("file", "")
	if path == "":
		return false
	if not path.begins_with("res://"):
		path = "res://" + path
	## Load directly. `FileAccess.file_exists()` is WRONG for an imported resource in a pack --
	## measured FALSE for a present, loadable .ogg inside a real .pck (2026-09-17) -- and this
	## function needs the stream anyway, so there is nothing a pre-check could save.
	## ⛔ This comment used to say ResourceLoader.exists() fails the same way. It does not:
	## it reads the packed .import sidecar and answers correctly. That half was never measured and
	## was cited as fact for six months.
	var stream = load(path) as AudioStream
	if not stream:
		push_warning("[MUSIC] Failed to load audio: %s (track_id: %s)" % [path, track_id])
		return false
	## ⛔ A BED MUST NOT PLAY AGAINST ITSELF. Since play_ambient started preferring the music
	## manifest, ambient_cave/forest/village can be live on the AMBIENT player while the Jukebox
	## asks the MUSIC player for the same id — one file, two players, arbitrary offset, 16 dB
	## apart. That is comb filtering, not layering. Compared by resolved PATH rather than key so
	## an alias naming the same file is caught too.
	if _ambient_player and _ambient_player.playing and _ambient_player.stream \
			and _ambient_player.stream.resource_path == path:
		stop_ambient()
	# Stingers never loop and resume previous music when done.
	# Bug fix (2026-05-02): stinger_level_up + 4 other stingers had
	# loop=true in the manifest, which made them loop forever and never
	# fire the `finished` signal — so the previous music never resumed
	# (user: "level up music repeats itself"). Force-override here so a
	# stinger can never loop regardless of what the manifest says.
	var is_stinger: bool = _is_stinger_track(track_id)
	var should_loop: bool
	if is_stinger:
		should_loop = false
	else:
		should_loop = entry.get("loop", true)
	if stream is AudioStreamOggVorbis:
		stream.loop = should_loop
	if should_loop:
		stream = SoloLift.wrap(stream, path.get_file().get_basename(), _solo_pairs)
	_music_player.stream = stream
	_music_player.volume_db = _music_base_db
	## Incoming beds ramp in; a stinger hits on its downbeat.
	if is_stinger:
		_kill_fade_in()
	else:
		_fade_in_music(_music_base_db)
	## A crossfade-looped bed's opening is the ending mixed over the head. Enter after that blend; the wrap still seeks to 0.
	var blend: float = float(entry.get("loop_blend_seconds", 0.0))
	if blend > 0.0 and _pending_resume_position < blend:
		_pending_resume_position = blend
	_play_parked_position()
	_music_playing = true
	## at= is where the bed really started: without it every line read as a restart from 0, so a log could not tell a resume from one.
	print("[MUSIC] Playing from manifest: %s (%s) loop=%s stinger=%s at=%.2f resume=%s" % [track_id, path, should_loop, is_stinger, _last_start_position, _stinger_resume_state if is_stinger else ""])
	# Resume whatever was playing once the stinger ends. Restores through the
	# captured STATE, not a track id: area beds live in _current_area and leave
	# _current_music empty, so a track-only resume silently did nothing there.
	if is_stinger and not _stinger_resume_state.is_empty() and str(_stinger_resume_state.get("track", "")) != track_id:
		## Only one resume may be armed: every stale one-shot fires on the SAME
		## finished signal and the last to run wins.
		for c in _music_player.finished.get_connections():
			_music_player.finished.disconnect(c["callable"])
		var resume: Dictionary = _stinger_resume_state.duplicate()
		_music_player.finished.connect(func():
			restore_music_state(_victory_safe_resume(resume))
		, CONNECT_ONE_SHOT)
	return true


## Public entry point for this file's world vocabulary — it exists to stop a FOURTH re-derivation of the area→suffix map (three were built in one day), NOT because visual lanes should call it: sprites and cutscenes deliberately resolve costume identity from GameState.current_world instead, which after the interior fix has no known hole while this serves a CACHE, not a live read, whenever play_music has cleared _current_area — menu, battle AND victory, not battle alone: play_area_music is the cache's ONLY writer, so the fallthrough reports the last AREA's world, which is correct-by-design for battle music but diverges from GameState.current_world until area music plays for a newly-entered world; restore_music_state re-calls play_area_music, which rewrites the cache; it no longer clears _current_area itself (2026-09-11 — the clear defeated play_area_music's own early-out and restarted a bed nothing had taken over). Correct for audio-adjacent callers wanting the suffix STRING; returns "medieval" where sheets want "" — translate at your consumer. See test_world_suffix_vocabulary_regression.gd.
## The song itself. One with solos plays as an AudioStreamSynchronized: stream 0 is the bed, stream 1 the copy with its solos
## lifted, on one clock. The wrapper has no file of its own, so everything that asks what is playing must look inside.
static func bed_of(stream: AudioStream) -> AudioStream:
	var pair := stream as AudioStreamSynchronized
	if pair == null or pair.stream_count < 1 or pair.get_sync_stream(0) == null:
		return stream
	return pair.get_sync_stream(0)


## The stem actually PLAYING, which differs from _current_music: that keeps the REQUESTED id, so a
## battle_<monster> with no bed of its own reports the monster while the world bed is what is heard.
func playing_track_stem() -> String:
	if _music_player == null or _music_player.stream == null or not _music_player.playing:
		return ""
	return bed_of(_music_player.stream).resource_path.get_file().get_basename()


## Stream-time position of the audible bed, or -1.0 when nothing plays. Stream time, so pitch_scale does not change it.
func playing_track_position() -> float:
	if _music_player == null or _music_player.stream == null or not _music_player.playing:
		return -1.0
	return _music_player.get_playback_position()


## Is there a bed the player can hear? Playing, not paused, and neither turned right down nor on a muted bus.
func music_can_be_heard() -> bool:
	if _music_player == null or not _music_player.playing or _music_player.stream_paused or _music_player.volume_db <= -60.0:
		return false
	var bus: StringName = _music_player.bus
	while bus != &"":
		var i := AudioServer.get_bus_index(bus)
		if i < 0:
			return true
		if AudioServer.is_bus_mute(i) or AudioServer.get_bus_volume_db(i) <= -60.0:
			return false
		bus = AudioServer.get_bus_send(i) if i > 0 else &""
	return true


## A Muse is about to play solo `index` of `stem`: the song's own recording of it steps forward (#502).
func lift_solo(stem: String, index: int) -> void:
	if _solo_lift == null:
		_solo_lift = SoloLift.new()
		_solo_lift.name = "SoloLift"
		add_child(_solo_lift)
	if _music_player != null and playing_track_stem() == stem:
		_solo_lift.choose(stem, index, _music_player.stream)


func drop_solo() -> void:
	if _solo_lift != null:
		_solo_lift.drop()


## {stem, position_s, pitch_scale, length_s} for the audible bed (the beat-window clock), or {} when silent.
func playing_track_clock() -> Dictionary:
	var pos := playing_track_position()
	if pos < 0.0:
		return {}
	return {"stem": playing_track_stem(), "position_s": pos, "pitch_scale": _music_player.pitch_scale, "length_s": bed_of(_music_player.stream).get_length()}


## File stem -> stream seconds where the last fight left a battle song that has solos. This session only.
## A typical fight ends before a song's first solo, and every fight used to start the song at the same place.
var _solo_song_left_at: Dictionary = {}


func _remember_solo_song() -> void:
	if not _music_playing or not _current_music.begins_with("battle") or _fight_is_automated():
		return
	var stem := playing_track_stem()
	var at := playing_track_position()
	if at > 0.0 and (MusicRhythm.tracks().get(stem, {}) as Dictionary).has("solos"):
		_solo_song_left_at[stem] = at


## Turbo and the grind. struktured 2026-12-23: Muses are for playing the classic way, so an automated fight neither moves a
## song's place nor is given it.
func _fight_is_automated() -> bool:
	var battle: Node = get_node_or_null("/root/BattleManager")
	var grind: Node = get_node_or_null("/root/AutogrindSystem")
	return (battle != null and bool(battle.get("turbo_mode"))) or (grind != null and bool(grind.get("is_grinding")))


## Boss songs always start from the top. Off switch: balance.solo_songs_carry_on in music_mechanics.json.
func _solo_song_entry(track_id: String) -> float:
	if not track_id.begins_with("battle_") or _fight_is_automated() or not bool(MusicMechanics.balance("solo_songs_carry_on", true)):
		return 0.0
	var stem: String = str((_music_manifest.get(track_id, {}) as Dictionary).get("file", "")).get_file().get_basename()
	if not _solo_song_left_at.has(stem):
		return 0.0
	var row: Dictionary = MusicRhythm.tracks().get(stem, {})
	return MusicRhythm.resume_point(row, float(_solo_song_left_at[stem]), float(row.get("length_s", 0.0)),
			float(MusicMechanics.balance("solo_song_lead_in_s", 4.0)), float(MusicMechanics.balance("solo_song_reach_s", 30.0)))


## True when manifest id `track` names the file audibly playing now, whichever API started it (an area bed leaves _current_music empty).
func is_playing_track(track: String) -> bool:
	_load_music_manifest()
	var entry: Variant = _music_manifest.get(track, {})
	if not (entry is Dictionary):
		return false
	var stem: String = str((entry as Dictionary).get("file", "")).get_file().get_basename()
	return stem != "" and stem == playing_track_stem()


func get_current_world_suffix() -> String:
	return _get_current_world_suffix()


## An interior's world comes from the MAP, never from whatever bed is playing: a
## teleport arrives with the origin world's music still going (2026-09-12).
## Returns "" when the world is not knowable, which preserves the older
## inherit-whatever-is-playing behaviour rather than guessing.
func _interior_world_suffix() -> String:
	## get_node_or_null, matching _setup_night_ambience_listener and _connect_corruption_source — a bare autoload identifier is a
	## COMPILE error when absent, not null, so the null branch below would be dead
	## and this file would hard-fail instead of declining (@cowir-adhoc, msg 10533).
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null:
		return ""
	var w: int = int(gs.get("current_world"))
	## WeatherSystem.WORLD_IDS is this vocabulary already — reused rather than
	## re-derived, and range-checked because its own default answers "abstract".
	if w < 1 or w > 6:
		return ""
	return WeatherSystem.world_id_for(w)


func _get_current_world_suffix() -> String:
	"""Map current area to world suffix for manifest track lookup.
	When _current_area is empty (cleared by play_music for battle/victory),
	returns the last known world suffix so battle music stays world-aware.

	Tick 359: added the canonical `<world>_overworld` map_id forms
	(suburban_overworld, steampunk_overworld, etc.) alongside the
	legacy `overworld_<world>` strings. GameLoop._on_area_transition
	calls play_area_music(_current_map_id), passing the canonical
	`<world>_overworld` form. Pre-fix the match arms only listed the
	legacy reversed form, so the canonical-form call fell through to
	the `_:` arm and returned the cached `_current_world_suffix`
	(initialized to "medieval"). Result: every battle in
	suburban/steampunk/industrial/futuristic/abstract overworlds used
	MEDIEVAL battle music regardless of where the player actually was.
	"""
	if _current_area.begins_with("interior_"):
		var room: String = _interior_world_suffix()
		if room != "":
			return room
	match _current_area:
		"overworld", "village", "harmonia_village", "scriptura_village", "cave", "whispering_cave":
			return "medieval"
		"ice_dragon_cave", "shadow_dragon_cave", "lightning_dragon_cave", "fire_dragon_cave":
			return "medieval"
		"castle_harmonia":
			return "medieval"
		"overworld_suburban", "suburban_overworld", "maple_heights_village", "suburban_dungeon", "suburban_underground":
			return "suburban"
		"overworld_steampunk", "steampunk_overworld", "brasston_village", "steampunk_dungeon", "steampunk_mechanism":
			return "steampunk"
		"overworld_industrial", "industrial_overworld", "rivet_row_village", "industrial_dungeon", "assembly_core", "rivet_row_tunnels":
			return "industrial"
		"overworld_futuristic", "futuristic_overworld", "node_prime_village", "digital_dungeon", "root_process":
			return "digital"
		"overworld_abstract", "abstract_overworld", "vertex_village", "abstract_dungeon", "null_chamber":
			return "abstract"
		_:
			# During battles, _current_area is cleared — use persisted suffix
			return _current_world_suffix


## Battle tracks with their own procedural generator in play_music's `match`. A composed
## manifest entry still wins over these; what they must NOT lose to is the generic world-battle
## rewrite, which would make their own arm unreachable. Pinned against the source by test.
const PROCEDURAL_BATTLE_TRACKS := [
	"battle_slime", "battle_bat", "battle_mushroom", "battle_imp", "battle_goblin",
	"battle_brute", "battle_troll", "battle_cave_troll", "battle_ogre", "battle_barbarian",
	"battle_skeleton", "battle_wolf", "battle_ghost", "battle_snake",
]


## 2026-09-09: the name check missed all 14 job_*_special, so a Limit Break looped a 5s fragment.
## struktured 2026-10-31: "it should never go back to the battle music after a victory ditty". Once
## BattleManager is in VICTORY a stinger resuming to a battle/boss/danger bed takes the victory bed instead;
## decided when the stinger ENDS, so a mid-battle Limit Break still returns to the fight it interrupted.
func _victory_safe_resume(resume: Dictionary) -> Dictionary:
	if str(resume.get("area", "")) != "" or not _is_battle_bed(str(resume.get("track", ""))):
		return resume
	var bm: Node = get_node_or_null("/root/BattleManager")
	if bm == null or not ("current_state" in bm) or int(bm.current_state) != int(bm.BattleState.VICTORY):
		return resume
	return {"track": "victory", "area": "", "playing": true, "position": 0.0}


static func _is_battle_bed(track_id: String) -> bool:
	return track_id.begins_with("battle") or track_id.begins_with("boss") or track_id.begins_with("danger")


func _is_stinger_track(track_id: String) -> bool:
	if track_id == "":
		return false
	_load_music_manifest()
	var e: Dictionary = _music_manifest.get(track_id, {})
	return bool(e.get("stinger", track_id.begins_with("stinger_")))


## The ONE place a parked resume position is applied. Both the manifest branch and the cache branch
## start a stream, and duplicating the clamp would be two sources for one rule.
##
## ⛔ CONSUMED ONCE, AND CLAMPED. A parked position outlives its own start otherwise, and seeking
## past the end of a shorter bed plays nothing at all — silence that reads as a missing file.
## Anything within 1 s of the end restarts instead: resuming there is a wrap the player hears as a
## stutter.
func _play_parked_position() -> void:
	if _music_player == null:
		return
	var resume_at: float = _pending_resume_position
	_pending_resume_position = 0.0
	## A latched headless mix never returns the driver mutex play() takes (issue #224); the parked position is still consumed.
	if wav_commit_refused():
		_last_start_position = -1.0
		return
	var length: float = _music_player.stream.get_length() if _music_player.stream else 0.0
	if resume_at > 0.0 and length > 0.0 and resume_at < length - 1.0:
		_music_player.play(resume_at)
		_last_start_position = resume_at
	else:
		_music_player.play()
		_last_start_position = 0.0


func play_music(track: String, exact: bool = false, resume_at: float = 0.0) -> void:
	"""Play a music track with crossfade transition.
	`exact` plays the named manifest id verbatim: the two rewrites below map a
	GENERIC request onto the current world, which is wrong for a caller that
	already holds a manifest key (the Jukebox lists ids, so "danger" there means
	the bed called danger, not danger_<wherever the player happens to stand>)."""
	if _current_music == track and _music_playing:
		## ⛔ SAME EXPOSURE AS play_area_music's, and this one is sharper: the tween kill below
		## sits AFTER this return, so "already playing" skips the very cleanup this function owns.
		## Measured 2026-09-17 on the shipped code — play battle_medieval, fade 0.3 s, ask for the
		## SAME track: playing=true at the call, playing=false 0.6 s on.
		_cancel_pending_fade()
		## No invalidation here: play_area_music's own stop_music() clears _current_music
		## and _music_playing, so this return is unreachable while an area start is armed.
		return  # Already playing

	## An id that resolves to nothing must not tear down the bed it cannot replace.
	if not _music_cache.has(track) and (not has_music_track(track) or not music_is_available(track)):
		push_warning("[MUSIC] Unknown music track: %s - keeping current music" % track)
		return

	# Capture here, ABOVE the clear below — not at the old site further down,
	# which ran after _current_area was already emptied and so could only ever
	# describe a play_music() bed.
	## A stinger must never become the resume TARGET. Two Limit Breaks in one
	## fight made the second stinger resume to the FIRST, so a 5s fragment
	## played as the bed and the battle music never came back.
	if not _is_stinger_track(_current_music):
		_stinger_resume_state = capture_music_state()

	# The rebuilt map calls play_area_music with no position, so a battle then a victory bed used to restart the field theme at its loop entry.
	if _current_area != "" and _music_playing and _music_player and _music_player.playing:
		_interrupted_area_bed = {"area": _current_area, "position": _music_player.get_playback_position()}
	# The title screen is a different visit. The next new game must not seek to where the last one was interrupted.
	if track == "title":
		discard_interrupted_area_bed()

	# Clear area tracking so play_area_music() doesn't skip after battle/victory
	_current_area = ""
	## NOT covered by clearing _current_area: play_area_music parks the area in
	## _pending_music_area and defers the real start, and that call's only guard is
	## against a NEWER AREA — so one armed before this request fired a frame later and
	## replaced it. Measured 5x in struktured's 2026-10-05 logs, every one a boss fight.
	_invalidate_pending_area_start()

	_remember_solo_song()

	# Kill any existing crossfade
	if _crossfade_tween and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
	_music_player_b.stop()

	# If music is playing, crossfade: move old stream to B player and fade out
	_hand_off_to_b()

	_current_music = track

	# Clean slate for the new track: the danger-intensity system elevates
	# _music_player pitch + volume during a tense battle; the cache branch
	# reset neither and the manifest branch reset only volume, so a new
	# track could inherit a stale higher pitch / boost. Reset both here
	# (after the crossfade copied the old track's volume to B).
	# struktured 2026-09-06 "victory music speeds up when the party is mostly dead": the danger
	# tween (0.5s, ignores time_scale) outlived the track switch and wrote its 1.15x pitch onto the
	# NEW track. A track change ends the danger envelope; battle re-arms it on the next HP change.
	reset_danger()

	# Try manifest first — file-based music always takes priority
	_load_music_manifest()
	var manifest_track_id = track
	# Map generic/monster track names to world-specific manifest keys
	## An exact caller matches nothing here, so every arm below is skipped.
	var generic_id: String = "" if exact else track
	match generic_id:
		"battle":
			manifest_track_id = "battle_" + _current_world_suffix
		"boss":
			manifest_track_id = "boss_" + _current_world_suffix
		"danger":
			manifest_track_id = "danger_" + _current_world_suffix
		"victory":
			manifest_track_id = "victory_" + _current_world_suffix
	# Monster-specific battle tracks (battle_snake, battle_slime, etc.) fall back to the world
	# battle track when no monster-specific manifest entry exists — EXCEPT where the monster has
	# its own procedural theme below. struktured 2026-08-29: "The goblin music is gone and
	# defaults to something else. I wanted it replaced not removed entirely." battle_goblin.ogg
	# was recast as battle_brute.ogg (7e6c50d2) and no manifest key replaced it, so this rewrite
	# sent the goblin to battle_medieval and the `match` arm below became unreachable.
	if not exact and not _music_manifest.has(manifest_track_id) and track.begins_with("battle_") \
			and not PROCEDURAL_BATTLE_TRACKS.has(track):
		manifest_track_id = "battle_" + _current_world_suffix
	if _music_manifest.has(manifest_track_id):
		## ⛔ PARK THE RESUME ONLY AROUND THE ATTEMPT THAT CONSUMES IT. _try_play_from_manifest
		## clears it at its PLAY, which is below two early `return false`s -- so a failed attempt
		## would leave the position parked for whatever plays next, which is the leak its own
		## comment warns about ("a parked position outlives its own start").
		_pending_resume_position = resume_at if exact or resume_at > 0.0 else _solo_song_entry(manifest_track_id)
		if _try_play_from_manifest(manifest_track_id):
			return
		_pending_resume_position = 0.0

	# Universal music cache — skip expensive generation if this track was already built
	if _music_cache.has(track):
		_music_player.stream = _music_cache[track]
		_music_playing = true
		## ⛔ THIRD SITE OF THE SAME FIX. "A restore without a position RESTARTS THE BED" was repaired
		## for the manifest branch and then for restore_music_state's track branch; this one kept the
		## bare play(). Measured: asked to resume at 40.0 s, played from 0.003 s, where the manifest
		## branch gives 40.003. Latent on the shipped build -- every manifest key has a file on disk,
		## so nothing reaches here with a position -- and live under WEB_STAGE=0, where the W4-W6
		## exclusions make _try_play_from_manifest fail and a procedural bed gets cached instead.
		##
		## ⛔ AND IT MUST PARK THE POSITION ITSELF. `resume_at` is parked only INSIDE the manifest
		## block above (deliberately -- "park the resume only around the attempt that consumes it"),
		## so calling the owner without this line reads a zero. My first version of this fix did
		## exactly that and the guard caught it: still 0.093 s instead of 40.0.
		_pending_resume_position = resume_at
		_play_parked_position()
		return

	match track:
		"title":
			_start_title_music()
		"autogrind":
			_start_autogrind_music()
		"battle":
			_start_battle_music()
		"boss":
			_start_boss_music()
		"boss_rat_king":
			_start_rat_king_music()
		"danger":
			_start_danger_music()
		"victory":
			_start_victory_music()
		"game_over":
			_start_game_over_music()
		# Monster-specific battle themes
		"battle_slime":
			_start_monster_music("slime")
		"battle_bat":
			_start_monster_music("bat")
		"battle_mushroom":
			_start_monster_music("mushroom")
		"battle_imp":
			_start_monster_music("imp")
		"battle_goblin":
			_start_monster_music("goblin")
		# Brute-family floor: the LIVE routing is the manifest aliases — this arm is reached only if the manifest misses entirely (measured 2026-08-22).
		"battle_brute", "battle_troll", "battle_cave_troll", "battle_ogre", "battle_barbarian":
			_start_monster_music("brute")
		"battle_skeleton":
			_start_monster_music("skeleton")
		"battle_wolf":
			_start_monster_music("wolf")
		"battle_ghost":
			_start_monster_music("ghost")
		"battle_snake":
			_start_monster_music("snake")
		# Terrain-specific battle themes
		"battle_suburban":
			_start_suburban_battle_music()
		# Tick 91: W3 Steampunk battles emit 'battle_steampunk' but
		# pre-fix the match arm only knew 'battle_urban'. The
		# _start_urban_battle_music helper actually plays the
		# battle_steampunk.ogg manifest track (confusingly named) —
		# so both keys route to it.
		"battle_steampunk", "battle_urban":
			_start_urban_battle_music()
		"battle_industrial":
			_start_industrial_battle_music()
		"battle_digital":
			_start_digital_battle_music()
		"battle_void":
			_start_void_battle_music()
		_:
			# Fallback: unknown battle tracks use generic battle music
			if track.begins_with("battle_"):
				var monster = track.substr(7)
				# Try stripping prefixes (cave_bat → bat, forest_spider → spider)
				var parts = monster.split("_")
				var known := ["battle_slime", "battle_bat", "battle_mushroom", "battle_imp", "battle_goblin", "battle_skeleton", "battle_wolf", "battle_ghost", "battle_snake", "battle_troll", "battle_ogre", "battle_barbarian"]
				# Try suffix (cave_bat → bat) AND prefix (skeleton_soldier → skeleton): a monster FAMILY shares one theme (struktured 2026-08-17).
				for base_name in [parts[-1], parts[0]]:
					var base_track = "battle_" + base_name
					if parts.size() > 1 and base_track != track and base_track in known:
						print("[MUSIC] Mapping %s → %s" % [track, base_track])
						play_music(base_track)
						return
				print("[MUSIC] No specific theme for %s, using default battle music" % track)
				_start_battle_music()
			elif track.begins_with("boss"):
				print("[MUSIC] Unknown boss track %s, using generic boss music" % track)
				_start_boss_music()
			else:
				push_warning("Unknown music track: %s" % track)

	# Cache the generated stream for instant replay on future calls
	if _music_player.stream and not _music_cache.has(track):
		_music_cache[track] = _music_player.stream


## Capture whatever music is currently playing, from EITHER API, so a caller
## that temporarily takes over the music (a cutscene, the pause menu) can put
## it back. This exists because the two paths keep separate state:
##
##     play_music("victory")   -> sets _current_music, leaves _current_area
##     play_area_music("cave") -> sets _current_area, CLEARS _current_music
##
## So a caller snapshotting only `_current_music` reads "" in any map — every
## map sets its bed via play_area_music — and its restore silently no-ops,
## leaving the caller's own music playing over gameplay. That was bug 2801
## (menu music bleeding) and, verified at runtime 2026-07-26, the same defect
## in CutsceneDirector affecting all 93 authored play_music steps.
##
## Restore prefers the AREA when one is active, because that is what a map is:
## play_area_music re-derives world-suffixed and interior-variant keys, which
## a raw track name cannot.
func capture_music_state() -> Dictionary:
	## ⛔ THE POSITION, because a restore without one RESTARTS THE BED. Measured 2026-09-16:
	## overworld at 1.21 s, one battle, back at 0.09 s. overworld_medieval is 198 s and a W1
	## encounter lands every ~30 s, so a player heard the first half-minute of a three-minute
	## track for the whole game and never once reached the rest of it.
	## ⛔ A STINGER IS NEVER A RESUME TARGET, AND play_music GUARDED ONLY ITS OWN CAPTURE. The
	## jukebox, the pause menu and CutsceneDirector all call this directly: open a chest, press
	## Start, close -- the 5 s one-shot came back AS THE BED and ended in silence. Hand back what
	## the stinger itself will resume to, which is empty when nothing was playing before it.
	if _is_stinger_track(_current_music):
		return _stinger_resume_state.duplicate()
	var pos: float = _music_player.get_playback_position() if _music_player and _music_player.playing else 0.0
	## ⛔ _music_playing IS TRUE THROUGHOUT A FADE-OUT -- it only drops in the callback, `duration`
	## seconds on. Reporting it raw hands every caller a bed one tween from silence, and the restore
	## kills the tween, so the quiet never arrives. Same lying field the two "already playing" early
	## returns were repaired for; this was the third reader and the one nobody had patched.
	## is_running(), not is_valid() alone: measured, kill() leaves a tween VALID for one more frame
	## and only is_running() drops on the spot — which is what makes this derived rather than latched.
	var fading_out: bool = _fade_out_tween != null and _fade_out_tween.is_valid() and _fade_out_tween.is_running()
	return {"track": _current_music, "area": _current_area, "playing": _music_playing and not fading_out, "position": pos}


## Seconds into `track` as it is HEARD, or -1.0 while it is not the stream sounding (not started, missing, replaced, ended): the clock for a scene timed to its own cue.
func music_position_of(track: String) -> float:
	if track == "" or str(_current_music) != track:
		return -1.0
	if _music_player == null or _music_player.stream == null or not _music_player.playing:
		return -1.0
	return _music_player.get_playback_position()


## A state to RESTORE, shaped like capture_music_state: the bed play_area_music armed and has not started. "playing" means owed, never audible.
func armed_area_state() -> Dictionary:
	if not _area_start_armed or _pending_music_area == "":
		return {}
	return {"track": "", "area": _pending_music_area, "playing": true, "position": _pending_resume_position}


## Put back a state captured by capture_music_state(). Safe to call with an
## empty/garbage dict; does nothing if nothing was playing.
func restore_music_state(state: Dictionary) -> void:
	if state == null or state.is_empty():
		return
	if not bool(state.get("playing", false)):
		return
	var area: String = str(state.get("area", ""))
	if area != "":
		## Deliberately does NOT clear _current_area: the early-out it would defeat
		## is the correct answer when nothing took the music (measured 2026-09-11).
		play_area_music(area, float(state.get("position", 0.0)))
		return
	var track: String = str(state.get("track", ""))
	if track != "":
		## ⛔ THE POSITION TRAVELS ON THIS PATH TOO. capture_music_state has recorded it since
		## 2026-09-16 -- "a restore without one RESTARTS THE BED" -- and the fix reached the AREA
		## branch above and not this one. Measured 2026-09-17: captured 0.28 s, restored 0.00 s,
		## against the area branch's 0.37 -> 0.38. Reachable by pausing during a battle: play_music
		## clears _current_area, so a battle/boss/victory bed restores through HERE.
		play_music(track, false, float(state.get("position", 0.0)))


## Jukebox previews call this. A stinger's finished hook would resume the bed while the menu is still open.
func disarm_stinger_resume() -> void:
	if _music_player:
		for c in _music_player.finished.get_connections():
			_music_player.finished.disconnect(c["callable"])
	_stinger_resume_state = {}
	if _music_player and _is_stinger_track(_current_music):
		var preview := _current_music
		_music_player.finished.connect(func() -> void:
			if _current_music == preview:
				_music_playing = false
		, CONNECT_ONE_SHOT)


## Move the audible bed onto player B and fade it out over CROSSFADE_DURATION, leaving
## _music_player free (stopped) for the incoming track. Shared by play_music and
## play_area_music so an area change is a crossfade, not stop_music's hard cut.
## Returns true when something was handed off. Kills any previous crossfade and stops B first.
func _hand_off_to_b() -> bool:
	if _crossfade_tween and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
	_kill_fade_in()
	if _music_player_b:
		_music_player_b.stop()
	if not (_music_playing and _music_player and _music_player.playing and _music_player_b):
		return false
	_music_player_b.stream = _music_player.stream
	_music_player_b.volume_db = _music_player.volume_db
	_music_player_b.pitch_scale = _music_player.pitch_scale
	_music_player_b.play(_music_player.get_playback_position())
	_music_player.stop()
	_crossfade_tween = create_tween()
	# Mixer-clock subject: a bare envelope stretches by 1/time_scale while the audio it drives does not (9a883dcf).
	_crossfade_tween.set_ignore_time_scale(true)
	## NEVER FADE UP. -40 is "silent enough" only above it: the slider maps to -80 at mute and
	## anything under ~3.2% sits below -40, so the outgoing bed RAMPED OUT OF SILENCE for 0.5 s at
	## every track change (measured muted 2026-09-16). minf leaves a quiet player where it was.
	var fade_to: float = minf(-40.0, _music_player_b.volume_db)
	_crossfade_tween.tween_property(_music_player_b, "volume_db", fade_to, CROSSFADE_DURATION)
	_crossfade_tween.tween_callback(func(): _music_player_b.stop())
	return true


## Incoming-bed fade-in. Separate from _crossfade_tween (which owns the OUTGOING player B) so
## killing one never strands the other.
var _fade_in_tween: Tween = null
var _slow_entry_sec: float = 0.0
var _slow_entry_until_msec: int = 0


## The next bed to start comes up over `sec` instead of FADE_IN_DURATION. Lapses in a second, so a restore that finds its bed already playing leaves nothing behind.
func enter_slowly(sec: float) -> void:
	_slow_entry_sec = maxf(sec, 0.0)
	_slow_entry_until_msec = Time.get_ticks_msec() + 1000


## A map just loaded has armed its bed and not started it. Silence asked for now must not have it walk in a frame later.
func drop_armed_area_bed() -> void:
	_invalidate_pending_area_start()
const FADE_IN_DURATION: float = 0.5
const FADE_IN_FLOOR_DB: float = -40.0


func _kill_fade_in() -> void:
	if _fade_in_tween and _fade_in_tween.is_valid():
		_fade_in_tween.kill()
	_fade_in_tween = null


## Ramp _music_player from FADE_IN_FLOOR_DB up to `target_db`. NEVER FADE UP FROM MUTE: a target
## at or below the floor (slider under ~3%, or muted at -80) is set directly with no ramp, so a
## quiet player never swells. The target is _music_base_db, which already carries the -10 dB
## ceiling and the user's slider.
func _fade_in_music(target_db: float) -> void:
	var over: float = _slow_entry_sec if Time.get_ticks_msec() < _slow_entry_until_msec else FADE_IN_DURATION
	_slow_entry_until_msec = 0
	_kill_fade_in()
	if _music_player == null:
		return
	if target_db <= FADE_IN_FLOOR_DB:
		_music_player.volume_db = target_db
		return
	_music_player.volume_db = FADE_IN_FLOOR_DB
	_fade_in_tween = create_tween()
	# Mixer-clock subject: a bare envelope stretches by 1/time_scale while the audio it drives does not (9a883dcf).
	_fade_in_tween.set_ignore_time_scale(true)
	_fade_in_tween.tween_property(_music_player, "volume_db", target_db, over)


## Stop this bed if it is the one playing. A retried fight starts its own theme
## only after the intro, so leaving "game_over" up scores the whole restart with
## the you-lost track (struktured 2026-11-29, Cave Rat King Retry).
func stop_if_current(track: String) -> void:
	if track != "" and _current_music == track:
		stop_music()


func stop_music(keep_outgoing: bool = false) -> void:
	"""Stop currently playing music. `keep_outgoing` leaves player B's crossfade running
	(play_area_music's hand-off); every other caller wants the hard stop."""
	_remember_solo_song()
	_kill_fade_in()
	_music_playing = false
	_current_music = ""
	if not keep_outgoing and _crossfade_tween and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
	## stop means "and do not come back": a pending stinger resume would otherwise fire on the NEXT track's finish, and a parked field position would seek a later visit.
	if _music_player:
		for c in _music_player.finished.get_connections():
			_music_player.finished.disconnect(c["callable"])
	_stinger_resume_state = {}
	discard_interrupted_area_bed()
	## THIRD member of the same set, and the one this function missed: play_area_music defers its
	## real start, so a stop with one armed went silent and the bed returned two frames later.
	_invalidate_pending_area_start()
	## A latched headless mix never returns the driver mutex stop() takes (issue #224); the bookkeeping above still ran.
	if wav_commit_refused():
		return
	if _music_player:
		_music_player.stop()
	if _music_player_b and not keep_outgoing:
		_music_player_b.stop()


## Cancel a fade-out that is still running, and put back what it had already taken.
##
## ⛔ BOTH "ALREADY PLAYING" EARLY RETURNS NEED THIS. fade_out_music leaves _music_playing
## TRUE until its callback fires, so during a fade that condition is true of a bed one tween from
## silence — and both returns skip the stop/kill path that would have cancelled it. A caller
## asking for a track that is "already playing" wants it to KEEP playing.
##
## Restoring the level is not optional: the fade has already pulled volume_db down, so killing the
## tween alone leaves the bed sounding quietly forever, which reads as a mix bug. B is always the
## OUTGOING bed, so it is stopped rather than resurrected.
func _cancel_pending_fade() -> void:
	if not (_crossfade_tween and _crossfade_tween.is_valid()):
		return
	## A running CROSSFADE (B out, A in) is not a fade to silence: leave it, or an "already
	## playing" re-request mid-crossfade cuts B and snaps A to full.
	if _crossfade_tween != _fade_out_tween:
		return
	_crossfade_tween.kill()
	_crossfade_tween = null
	if _music_player:
		_music_player.volume_db = _music_base_db
	if _music_player_b:
		_music_player_b.stop()


func fade_out_music(duration: float = CROSSFADE_DURATION) -> void:
	"""Smoothly fade out currently-playing music over `duration` seconds, then
	stop. No-op when no music is playing. Used by CutsceneDirector to avoid
	the abrupt hard-cut at cutscene start; the eventual play_music() for any
	cutscene-specific track will crossfade on top of the fading stream
	cleanly via the existing tween-kill path in play_music().
	"""
	if not _music_playing or not _music_player:
		return
	## ⛔ A FADE IS A STOP WITH A RAMP, AND THE RAMP IS THE WINDOW. stop_music disarms the pending
	## stinger resume ("and do not come back") and this path did not — yet it leaves the player
	## RUNNING for `duration`, so a stinger with less than that left reaches its own end mid-fade,
	## replays the bed, and kills this very tween so the quiet callback never fires. Measured:
	## chest stinger + fade(0.45) -> overworld_medieval back at full volume over the silence.
	for c in _music_player.finished.get_connections():
		_music_player.finished.disconnect(c["callable"])
	## Same parity, the other disarm: a deferred area start fires mid-ramp and enters at FULL level,
	## which is louder than whatever the caller was fading away from.
	_invalidate_pending_area_start()
	_kill_fade_in()
	if _crossfade_tween and _crossfade_tween.is_valid():
		_crossfade_tween.kill()
	_crossfade_tween = create_tween()
	_fade_out_tween = _crossfade_tween
	# Mixer-clock subject: a bare envelope stretches by 1/time_scale while the audio it drives does not (9a883dcf).
	_crossfade_tween.set_ignore_time_scale(true)
	_crossfade_tween.set_parallel(true)
	## ⛔ NEVER FADE UP — the crossfade's inversion (a90ae379) a second time, and this site runs
	## 1.2s in battle. Measured muted 2026-09-16: -79.8 -> -40.0 across the fade, a 40 dB swell out
	## of silence at Mordaine's unmasking. minf leaves a quiet player exactly where they are.
	_crossfade_tween.tween_property(_music_player, "volume_db", minf(-40.0, _music_player.volume_db), duration)
	## ⛔ AND THE B PLAYER IS PART OF THE MUSIC. The kill above cancels the crossfade callback that
	## stops the outgoing bed, so a fade within CROSSFADE_DURATION of a track change left B playing
	## FOREVER — measured: B at -10.8 dB with _music_playing already false. Close the jukebox right
	## after picking a track and the previous one followed you out.
	if _music_player_b and _music_player_b.playing:
		_crossfade_tween.tween_property(_music_player_b, "volume_db", minf(-40.0, _music_player_b.volume_db), duration)
	_crossfade_tween.chain().tween_callback(func() -> void:
		if _music_player:
			_music_player.stop()
		if _music_player_b:
			_music_player_b.stop()
		_music_playing = false
		_current_music = "")


## Where the next AREA bed should pick up. Set by play_area_music, consumed by the first
## _try_play_from_manifest after it, zero otherwise — a battle bed always starts at its head,
## except one that declares loop_blend_seconds, which enters after that mix.
var _pending_resume_position: float = 0.0
## Where the bed last ACTUALLY started (s), read by the [MUSIC] log line; -1.0 when the mix refused the play.
var _last_start_position: float = 0.0

## The village an interior belongs to, supplied by BaseInterior. Only a cold start reads it: every
## other arrival has a bed to inherit, and the inherit path is already correct.
var _pending_home_area: String = ""

## Danger intensity system - modulates music when party is hurt
## Lost as collateral in c9b57d6f6, which deleted the neighbouring dead getter
## get_danger_intensity; the same commit deleted get_corruption_intensity and that
## var kept its block, which is what shows the removal was incidental.
var _danger_intensity: float = 0.0  # 0.0 = safe, 1.0 = critical
var _danger_tween: Tween = null

## Corruption audio degradation - as autogrind corruption rises, audio degrades
var _corruption_intensity: float = 0.0  # 0.0 = clean, 1.0 = fully corrupted
var _corruption_tween: Tween = null

## The low-HP speed-up belongs to the bed the LIVE battle declared as its own, whatever its id (a grind fights on "autogrind").
var _fight_bed: String = ""


## Called by the battle right after it starts (or swaps) its music: what plays NOW is this fight's bed.
func declare_fight_bed() -> void:
	_fight_bed = str(_current_music)


func clear_fight_bed() -> void:
	_fight_bed = ""


func takes_danger() -> bool:
	return _fight_bed != "" and str(_current_music) == _fight_bed


func set_danger_intensity(intensity: float) -> void:
	"""Set danger intensity (0.0 = safe, 1.0 = critical). The game's ONE low-HP music signal:
	   the playing bed speeds up to 1.15x and +3 dB (struktured 2026-11-11); no bed is swapped in."""
	var new_intensity = clamp(intensity, 0.0, 1.0)
	## Whoever calls: victory, a stinger, game over and the field are never sped up (his "victory music should not change pace").
	if not takes_danger():
		new_intensity = 0.0

	# Skip if no change
	if abs(new_intensity - _danger_intensity) < 0.05:
		## Safe lands EXACTLY: the deadband used to park a recovered party at up to 0.049 (pitch 1.007) for the rest of the fight.
		if new_intensity == 0.0 and _danger_intensity > 0.0:
			if _danger_tween and _danger_tween.is_valid():
				_danger_tween.kill()
			_danger_tween = null
			_apply_danger_intensity(0.0)
		return

	# Smooth transition
	if _danger_tween and _danger_tween.is_valid():
		_danger_tween.kill()

	_danger_tween = create_tween()
	# Mixer-clock subject: a bare envelope stretches by 1/time_scale while the audio it drives does not (9a883dcf).
	_danger_tween.set_ignore_time_scale(true)
	_danger_tween.tween_method(_apply_danger_intensity, _danger_intensity, new_intensity, 0.5)


## ⛔ TWO METERS, ONE PAIR OF PROPERTIES, AND THEY USED TO WRITE ABSOLUTE VALUES OVER EACH OTHER.
## Danger and corruption each drive their own tween calling their own applier, and each applier set
## `pitch_scale` and `volume_db` outright — so the surviving value was whichever wrote last, which
## depends on call order and on the two tweens' different lifetimes (0.5 s against 1.5 s). Measured
## 2026-09-18, both meters live, two sequences: one left pitch 0.9855 with `_danger_intensity` at
## 1.00 (the critical-HP cue absent, not diluted); the other left 1.1500 with corruption at 0.800
## (the decay cue absent). Whichever the player heard was incidental.
##
## The appliers now only move their own METER and hand off to one renderer, so the result is the
## same whatever order they run in. Each meter alone renders bit-identically to before.
func _apply_danger_intensity(intensity: float) -> void:
	_danger_intensity = intensity
	_render_music_envelope()


## Pitch composes MULTIPLICATIVELY -- two independent detunes, not two opinions about one number --
## and the volume offsets add, both relative to the user's slider.
func _render_music_envelope() -> void:
	if not _music_player:
		return
	## Danger: normal (1.0) to slightly higher (1.15). Higher pitch = more urgent.
	var pitch: float = 1.0 + _danger_intensity * 0.15
	## Volume boost at high danger, up to +3 dB. Relative to the user's setting -- a hardcoded -12.0
	## clobbered the slider whenever danger rose.
	var db: float = _music_base_db + _danger_intensity * 3.0
	if _corruption_intensity > 0.0:
		## Corruption: drifts flat with a slow wobble at high levels. ~half a semitone at full.
		var flat: float = -_corruption_intensity * 0.03
		var wobble_depth: float = _corruption_intensity * _corruption_intensity * 0.018  # quadratic -- subtle until high
		var wobble: float = sin((Time.get_ticks_msec() / 1000.0) * TAU * 0.8) * wobble_depth
		pitch *= 1.0 + flat + wobble
		## Volume flicker only above 0.6 (reality destabilizing).
		if _corruption_intensity > 0.6:
			db -= randf_range(0.0, (_corruption_intensity - 0.6) * 4.0)
	_music_player.pitch_scale = pitch
	_music_player.volume_db = db


## End the danger envelope NOW. Kill-and-zero rather than set_danger_intensity(0.0), which
## starts a 0.5s tween that would keep writing pitch onto whatever plays next — the very
## thing this exists to stop. play_music has carried this block inline since struktured's
## 2026-09-06 "victory music speeds up when the party is mostly dead"; it is the single
## definition now, and play_area_music calls it too.
func reset_danger() -> void:
	if _danger_tween and _danger_tween.is_valid():
		_danger_tween.kill()
	_danger_tween = null
	_danger_intensity = 0.0
	if _music_player:
		_music_player.pitch_scale = 1.0
		_music_player.volume_db = _music_base_db  # restore to the user's volume, not the -12.0 default
	## ⛔ CLEAN IS NOT THE BASELINE WHEN THE GRIND IS CORRUPTED. Corruption pitch is written ONLY by
	## its own tween, which fires on a >= 0.04 CHANGE — so the clean slate above erased a settled
	## detune and nothing put it back until corruption moved again. Measured 2026-09-12: pitch
	## 0.9767 at corruption 0.8, then 1.0000 after the next track or area change.
	if _corruption_intensity > 0.0:
		_apply_corruption_intensity(_corruption_intensity)


## Corruption audio degradation - ties into autogrind meta-awareness theme.
## As corruption rises in the grind system, the music subtly degrades:
##   Low corruption  (0.0-0.3): clean, no change
##   Mid corruption  (0.3-0.6): slight detune, hint of pitch drift
##   High corruption (0.6-1.0): heavy detune, pitch wobble, volume flicker

## Two meters share this one surface. Storing each and rendering max() means the grind-loop callers keep passing their own value verbatim (autogrind's visible-risk signal is a closed ruling) while a rotting save is audible outside the grind loop. Setting both through one setter would make it last-writer-wins: after a grind battle the audio would drop back to grind-only until the next save event.
var _grind_corruption: float = 0.0
var _save_corruption: float = 0.0


## Deferred: GameState may not be ready when SoundManager._ready runs, and a missed connection is silent.
func _connect_corruption_source() -> void:
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not gs.has_signal("corruption_changed"):
		return
	if not gs.corruption_changed.is_connected(set_save_corruption):
		gs.corruption_changed.connect(set_save_corruption)
	if "corruption_level" in gs:
		set_save_corruption(float(gs.corruption_level))


## Save-side meter (GameState.corruption_level, already 0-1). Wired to GameState.corruption_changed.
func set_save_corruption(level: float) -> void:
	_save_corruption = clamp(level, 0.0, 1.0)
	_apply_corruption_max()


func set_corruption_intensity(intensity: float) -> void:
	"""Set the AUTOGRIND corruption meter (0.0 = clean, 1.0 = fully corrupted).
	   Maps to autogrind meta_corruption_level / corruption_threshold.
	   Call this each time the autogrind battle ends to update audio degradation.
	   The rendered level is max(this, save corruption) — see set_save_corruption."""
	_grind_corruption = clamp(intensity, 0.0, 1.0)
	_apply_corruption_max()


## The level the tween is driving toward. Stored so a test can assert what the code COMPUTED rather than recomputing max() itself — a test that derives its own expectation cannot fail when the production formula changes.
var _corruption_target: float = 0.0


func _apply_corruption_max() -> void:
	var new_intensity = max(_grind_corruption, _save_corruption)
	_corruption_target = new_intensity

	if abs(new_intensity - _corruption_intensity) < 0.04:
		return

	if _corruption_tween and _corruption_tween.is_valid():
		_corruption_tween.kill()

	_corruption_tween = create_tween()
	# Mixer-clock subject: a bare envelope stretches by 1/time_scale while the audio it drives does not (9a883dcf).
	_corruption_tween.set_ignore_time_scale(true)
	_corruption_tween.tween_method(_apply_corruption_intensity, _corruption_intensity, new_intensity, 1.5)


## Moves only the corruption METER; the shape of the degradation lives in _render_music_envelope so
## it cannot disagree with the danger envelope about who owns pitch_scale.
func _apply_corruption_intensity(intensity: float) -> void:
	_corruption_intensity = intensity
	_render_music_envelope()


## Drop the GRIND meter and re-derive. Not "go clean": the save meter is a different fact.
##
## ⛔ CLEARING `_corruption_intensity` ALONE LEFT `_grind_corruption` AS A LATCH WITH NOTHING HOLDING
## IT, and `_apply_corruption_max` renders max() of the two — so the next corruption event ANYWHERE
## re-raised the old value. NEW GAME is the trigger: reset_game_state emits corruption_changed(0.0),
## and the emit that means "this save is clean" ran max(stale_grind, 0.0) and tweened back UP.
## Measured: grind to 0.8, reset, New Game -> target 0.800.
##
## ⛔ AND ZEROING BOTH METERS IS THE OTHER BUG, the one reset_danger already carries a comment about
## ("nothing put it back until corruption moved again"). A rotting save stays audible outside the
## grind loop by design, so this re-derives from _save_corruption rather than forcing silence.
func reset_corruption() -> void:
	if _corruption_tween and _corruption_tween.is_valid():
		_corruption_tween.kill()
	_corruption_tween = null
	_grind_corruption = 0.0
	_corruption_intensity = _save_corruption
	_corruption_target = _save_corruption
	## Through the renderer, because the two absolute writes here erased a live danger cue exactly as
	## the two absolute writers did before the single renderer landed — same family, third site.
	_render_music_envelope()


## Battle Music - Procedural 16-bit Style Loop
## This is a STUB - replace with actual music file when available

var _music_timer: float = 0.0
var _music_buffer: PackedVector2Array = PackedVector2Array()

func _start_battle_music() -> void:
	"""Generate and start looping battle music (cached after first generation)"""
	_music_playing = true
	var suffix = _get_current_world_suffix()
	if _try_play_from_manifest("battle_" + suffix):
		return
	## NOT because W4-W6 are excluded — the default publish ships every track (WEB_STAGE=1 stages a transcoded tier and strips the music exclusions). The reason is COST: generating is 8.5s on the main thread.
	if suffix != "medieval" and _try_play_from_manifest("battle_medieval"):
		return

	if _music_cache.has("battle_generic"):
		_music_player.stream = _music_cache["battle_generic"]
		_music_player.play()
		return

	# Generate 4 passes (48 bars) for a full loop with dynamic arc:
	#   Pass 0 (bars  1-12): intense opening, clean drums
	#   Pass 1 (bars 13-24): enhanced — harmony voice, extra 16th hats, heavier toms
	#   Pass 2 (bars 25-36): groove half — relaxed classic backbeat, mellow melody octave-down, warm pad
	#   Pass 3 (bars 37-48): groove half repeat — same groove, harmony pad added
	# On loop, returning to pass 0 feels fresh due to the contrast with pass 3.
	var sample_rate = 22050
	var bpm = 140.0
	var beats_per_bar = 4
	var bars = 48  # 4 passes of 12 bars each
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * beats_per_bar * bars

	_music_buffer = _generate_battle_music_buffer(sample_rate, total_duration, bpm)

	# Create looping audio stream
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = _music_buffer.size()

	# Convert to 16-bit PCM
	var data = PackedByteArray()
	for frame in _music_buffer:
		var left = int(clamp(frame.x, -1.0, 1.0) * 32767)
		var right = int(clamp(frame.y, -1.0, 1.0) * 32767)
		data.append(left & 0xFF)
		data.append((left >> 8) & 0xFF)
		data.append(right & 0xFF)
		data.append((right >> 8) & 0xFF)

	if not _commit_wav_pcm(wav, data):
		_music_playing = false
		return
	_music_cache["battle_generic"] = wav
	_music_player.stream = wav
	_music_player.play()


func _generate_battle_music_buffer(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate a catchy 16-bit battle theme - 48 bars (4 x 12-bar passes).
	Passes 0-1: intense opening with aggressive drums and full-register melody.
	Passes 2-3: groovy second half with classic backbeat, octave-down melody, warm pad."""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# Musical notes (frequencies in Hz)
	# Using A minor scale for dramatic battle feel
	const NOTE_A3 = 220.0
	const NOTE_B3 = 246.94
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_E4 = 329.63
	const NOTE_F4 = 349.23
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_B4 = 493.88
	const NOTE_C5 = 523.25
	const NOTE_D5 = 587.33
	const NOTE_E5 = 659.25

	# Section A - Main aggressive riff (bars 1-4)
	var melody_a = [
		NOTE_A4, 0, NOTE_A4, NOTE_C5, NOTE_A4, 0, NOTE_G4, 0,  # Bar 1
		NOTE_F4, 0, NOTE_E4, 0, NOTE_F4, NOTE_G4, NOTE_A4, 0,
		NOTE_A4, 0, NOTE_A4, NOTE_C5, NOTE_E5, 0, NOTE_C5, 0,  # Bar 2
		NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, NOTE_E4, NOTE_D4, 0,
		NOTE_E4, 0, NOTE_E4, NOTE_G4, NOTE_A4, 0, NOTE_G4, 0,  # Bar 3
		NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, NOTE_E4, NOTE_F4, 0,
		NOTE_A4, 0, NOTE_C5, 0, NOTE_A4, 0, NOTE_G4, NOTE_F4,  # Bar 4
		NOTE_E4, 0, NOTE_D4, 0, NOTE_E4, 0, NOTE_A3, 0,
	]

	# Section B - Tension build (bars 5-8)
	var melody_b = [
		NOTE_E4, 0, NOTE_E4, 0, NOTE_E4, NOTE_F4, NOTE_G4, 0,  # Bar 5
		NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0,
		NOTE_D4, 0, NOTE_D4, 0, NOTE_D4, NOTE_E4, NOTE_F4, 0,  # Bar 6
		NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0,
		NOTE_C5, 0, NOTE_B4, 0, NOTE_A4, 0, NOTE_G4, 0,  # Bar 7
		NOTE_F4, NOTE_G4, NOTE_A4, 0, NOTE_B4, NOTE_C5, NOTE_D5, 0,
		NOTE_E5, 0, NOTE_D5, 0, NOTE_C5, 0, NOTE_B4, NOTE_A4,  # Bar 8
		NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0,
	]

	# Section C - Triumphant variation (bars 9-12)
	var melody_c = [
		NOTE_A4, NOTE_A4, NOTE_C5, NOTE_C5, NOTE_E5, NOTE_E5, NOTE_C5, 0,  # Bar 9
		NOTE_A4, 0, NOTE_G4, 0, NOTE_A4, NOTE_C5, NOTE_E5, 0,
		NOTE_D5, 0, NOTE_C5, 0, NOTE_A4, 0, NOTE_G4, 0,  # Bar 10
		NOTE_F4, NOTE_G4, NOTE_A4, NOTE_C5, NOTE_A4, 0, NOTE_G4, 0,
		NOTE_E4, NOTE_E4, NOTE_G4, NOTE_G4, NOTE_A4, NOTE_A4, NOTE_C5, 0,  # Bar 11
		NOTE_E5, 0, NOTE_D5, 0, NOTE_C5, NOTE_B4, NOTE_A4, 0,
		NOTE_A4, 0, NOTE_C5, NOTE_E5, NOTE_A4, 0, NOTE_C5, NOTE_E5,  # Bar 12
		NOTE_A4, NOTE_G4, NOTE_F4, NOTE_E4, NOTE_D4, NOTE_C4, NOTE_D4, NOTE_E4,
	]

	# Full melody (192 16th notes for 12 bars)
	var melody_pattern = melody_a + melody_b + melody_c

	# Lead guitar (bars 9-12 only) — finger tapping arpeggios, high register
	const NOTE_A5 = 880.0
	const NOTE_G5 = 783.99
	const NOTE_F5 = 698.46
	const NOTE_B5 = 987.77
	var lead_pattern = [
		NOTE_A4, NOTE_E5, NOTE_A5, NOTE_E5,  NOTE_A4, NOTE_E5, NOTE_A5, NOTE_E5,  # Bar 9: Am tap
		NOTE_A4, NOTE_C5, NOTE_A5, NOTE_C5,  NOTE_E5, NOTE_A5, NOTE_E5, NOTE_C5,
		NOTE_C5, NOTE_G5, NOTE_E5, NOTE_G5,  NOTE_C5, NOTE_E5, NOTE_G5, NOTE_E5,  # Bar 10: C→Dm tap
		NOTE_D5, NOTE_A5, NOTE_F5, NOTE_A5,  NOTE_D5, NOTE_F5, NOTE_A5, NOTE_F5,
		NOTE_E5, NOTE_B5, NOTE_G5, NOTE_B5,  NOTE_E5, NOTE_G5, NOTE_B5, NOTE_G5,  # Bar 11: Em→Am tap
		NOTE_A4, NOTE_E5, NOTE_A5, NOTE_E5,  NOTE_A4, NOTE_A5, NOTE_E5, NOTE_A5,
		NOTE_A4, NOTE_E5, NOTE_A5, NOTE_G5,  NOTE_A4, NOTE_C5, NOTE_A5, NOTE_E5,  # Bar 12: sweep resolve
		NOTE_A5, NOTE_E5, NOTE_A5, NOTE_G5,  NOTE_A5, 0, NOTE_A5, 0,
	]

	# Bass patterns for each section (48 quarter notes total)
	var bass_a = [
		NOTE_A3, NOTE_A3, NOTE_C4, NOTE_C4,  # Bar 1-2
		NOTE_D4, NOTE_D4, NOTE_E4, NOTE_E4,
		NOTE_F4, NOTE_F4, NOTE_E4, NOTE_E4,  # Bar 3-4
		NOTE_D4, NOTE_C4, NOTE_D4, NOTE_E4,
	]
	var bass_b = [
		NOTE_E4, NOTE_E4, NOTE_D4, NOTE_D4,  # Bar 5-6
		NOTE_C4, NOTE_C4, NOTE_D4, NOTE_D4,
		NOTE_A3, NOTE_A3, NOTE_B3, NOTE_B3,  # Bar 7-8
		NOTE_C4, NOTE_D4, NOTE_E4, NOTE_D4,
	]
	var bass_c = [
		NOTE_A3, NOTE_C4, NOTE_E4, NOTE_C4,  # Bar 9-10
		NOTE_D4, NOTE_D4, NOTE_C4, NOTE_C4,
		NOTE_E4, NOTE_E4, NOTE_A3, NOTE_A3,  # Bar 11-12
		NOTE_C4, NOTE_D4, NOTE_E4, NOTE_A3,
	]
	var bass_pattern = bass_a + bass_b + bass_c

	var sixteenth_duration = beat_duration / 4.0
	var quarter_duration = beat_duration

	for i in range(samples):
		var t = float(i) / rate  # Time in seconds

		# Which 12-bar pass are we in?
		# Pass 0 = bars  1-12 (intense, clean)
		# Pass 1 = bars 13-24 (enhanced — harmony, 16th hats, heavier toms)
		# Pass 2 = bars 25-36 (groove half — relaxed backbeat, mellow octave-down melody, warm pad)
		# Pass 3 = bars 37-48 (groove half + pad harmony)
		var pass_num = int(t / (beat_duration * 4 * 12))  # 12 bars per pass
		var bar_in_pass = int(t / (beat_duration * 4)) % 12  # bar within current 12-bar pass
		var is_groove_half = pass_num >= 2  # Second 24 bars: relaxed groove

		# Which note are we on? (wrap around full 12-bar pattern)
		var sixteenth_idx = int(t / sixteenth_duration) % 192  # 12 bars * 16 sixteenths
		var quarter_idx = int(t / quarter_duration) % 48  # 12 bars * 4 quarters

		# Time within current note (for envelope)
		var t_in_sixteenth = fmod(t, sixteenth_duration) / sixteenth_duration
		var t_in_quarter = fmod(t, quarter_duration) / quarter_duration

		var sample_l = 0.0
		var sample_r = 0.0

		# --- MELODY ---
		var melody_freq = melody_pattern[sixteenth_idx]
		if melody_freq > 0:
			var note_t = t_in_sixteenth * sixteenth_duration
			var melody_env = _adsr(note_t, 0.005, 0.04, 0.6, sixteenth_duration * 0.7, sixteenth_duration)

			if is_groove_half:
				# Groove half: melody drops an octave for a mellow, warm feel.
				# Use a softer triangle-dominant tone instead of bright pulse.
				var gmel_freq = melody_freq * 0.5  # One octave down
				var gvfreq = _vibrato_freq(gmel_freq, t, 4.5, 0.0008, 0.40)
				var gmel_wave = _triangle_wave(t * gvfreq) * 0.60
				gmel_wave += _pulse_wave(t * gvfreq, 0.30) * 0.28  # Softer pulse duty
				gmel_wave += _triangle_wave(t * gvfreq * 2.0) * 0.10  # Octave shimmer
				var gmel_vol = 0.17 if sixteenth_idx >= 128 else 0.20  # No lead-duck needed
				var gmv = gmel_wave * melody_env * gmel_vol
				sample_l += gmv * 0.80
				sample_r += gmv * 0.68
			else:
				# Intense half: original bright SNES lead with vibrato + detuned chorus.
				var melody_vol = 0.10 if sixteenth_idx >= 128 else 0.22  # Duck for lead
				var vfreq = _vibrato_freq(melody_freq, t, 5.5, 0.001, 0.35)
				var lead_wave = _pulse_wave(t * vfreq, 0.25) * 0.55
				lead_wave += _pulse_wave(t * vfreq * pow(2.0, 6.0 / 1200.0), 0.25) * 0.28  # +6 cents
				lead_wave += _triangle_wave(t * vfreq * 2.0) * 0.12  # Octave shimmer
				var mv = lead_wave * melody_env * melody_vol
				sample_l += mv * 0.85
				sample_r += mv * 0.72

		# --- PASS 1 HARMONY: Extra voice a 3rd above melody on pass 1 (enhanced repeat) ---
		if pass_num == 1 and melody_freq > 0:
			var harm_freq = melody_freq * 1.2599  # Minor 3rd up
			var harm_vfreq = _vibrato_freq(harm_freq, t, 5.5, 0.001, 0.40)
			var harm_wave = _triangle_wave(t * harm_vfreq) * 0.45
			harm_wave += sin(t * harm_vfreq * TAU) * 0.25
			var harm_note_t = t_in_sixteenth * sixteenth_duration
			var harm_env = _adsr(harm_note_t, 0.005, 0.04, 0.6, sixteenth_duration * 0.7, sixteenth_duration)
			harm_wave *= harm_env * 0.11
			sample_l += harm_wave * 0.45
			sample_r += harm_wave * 0.90

		# --- GROOVE HALF WARM PAD: Sustained chord texture under the mellow melody ---
		# A minor chord: A + C + E, triangle sine blend, slow attack, long sustain.
		# Adds warmth and body so the groove half doesn't feel thin.
		if is_groove_half:
			var pad_root = 220.0  # A3
			var pad_third = 261.63  # C4 (minor 3rd)
			var pad_fifth = 329.63  # E4
			# Slow vibrato for that SNES string pad feel
			var pad_vibrato = 1.0 + sin(t * TAU * 4.8) * 0.0006
			var pad_r = _triangle_wave(t * pad_root * pad_vibrato) * 0.30
			pad_r += sin(t * pad_root * pad_vibrato * TAU) * 0.20
			var pad_t3 = _triangle_wave(t * pad_third * pad_vibrato) * 0.22
			pad_t3 += sin(t * pad_third * pad_vibrato * TAU) * 0.15
			var pad_t5 = _triangle_wave(t * pad_fifth * pad_vibrato) * 0.18
			pad_t5 += sin(t * pad_fifth * pad_vibrato * TAU) * 0.12
			# Slightly detuned upper voice for width (pass 3 only, adds pad harmony)
			var pad_upper: float = 0.0
			if pass_num == 3:
				pad_upper = _triangle_wave(t * pad_root * 2.0 * (1.0 + sin(t * TAU * 4.2) * 0.0005)) * 0.12
			var pad_mix = (pad_r + pad_t3 + pad_t5 + pad_upper) * 0.055
			# Gentle fade-in at start of groove half (first 0.5 beat)
			var groove_t_in_pass = fmod(t, beat_duration * 4.0 * 12.0)
			var pad_fade_in = min(groove_t_in_pass / (beat_duration * 0.5), 1.0)
			pad_mix *= pad_fade_in
			# Spread wide: pad is spacious
			sample_l += pad_mix * 0.80
			sample_r += pad_mix * 1.0

		# --- BASS: Triangle overdrive + sub octave, center ---
		var bass_freq = bass_pattern[quarter_idx] * 0.5  # Octave down
		var bass_note_t = t_in_quarter * quarter_duration
		var bass_env = _adsr(bass_note_t, 0.003, 0.08, 0.75, quarter_duration * 0.8, quarter_duration)
		if is_groove_half:
			# Groove half: gentler bass — use lower drive level for a rounder, less aggressive tone.
			# The _snes_bass function uses tanh(tri * 2.2) internally; we compensate by scaling
			# the output down and relying more on the sub component for warmth over punch.
			var bass_raw = _snes_bass(t, bass_freq)
			var bass_val = bass_raw * 0.17 * bass_env  # 0.22 → 0.17 (less driven feel)
			sample_l += bass_val
			sample_r += bass_val
		else:
			var bass_val = _snes_bass(t, bass_freq) * 0.22 * bass_env
			sample_l += bass_val
			sample_r += bass_val

		# --- DRUMS ---
		var beat_pos = fmod(t, beat_duration)
		var beat_in_bar = int(t / beat_duration) % 4

		if is_groove_half:
			# -------------------------------------------------------
			# GROOVE DRUMS: Classic SNES RPG backbeat — clean and steady.
			# No tom fills, no double kicks, no extra 16ths, no crashes.
			# Kick: beats 1 and 3.
			# Snare: beats 2 and 4 (standard backbeat).
			# Hi-hat: every 8th note (closed), open hi-hat on "and" of beat 4.
			# -------------------------------------------------------

			# Kick: beats 1 and 3 only — clean, moderate volume
			if beat_in_bar in [0, 2] and beat_pos < 0.10:
				var kick = _snes_kick(beat_pos, 0.090)
				sample_l += kick * 0.48
				sample_r += kick * 0.48

			# Snare: classic backbeat on 2 and 4 — slightly softer than intense half
			if beat_in_bar in [1, 3] and beat_pos < 0.10:
				var snare = _snes_snare(beat_pos, 0.090)
				sample_l += snare * 0.72
				sample_r += snare * 0.78

			# Hi-hat: closed on every 8th note
			var eighth_pos_g = fmod(t, beat_duration / 2.0)
			var eighth_count_g = int(t / (beat_duration / 2.0)) % 2
			# Open hi-hat on the "and" of beat 4 (beat_in_bar == 3, off-beat 8th)
			var is_and_of_beat4 = (beat_in_bar == 3) and (eighth_count_g == 1)
			if eighth_pos_g < 0.045:
				var hat_g = _snes_hihat(eighth_pos_g, 0.018, is_and_of_beat4)
				# Pan slightly right for that classic stereo feel
				sample_l += hat_g * 0.58
				sample_r += hat_g * 0.88

		else:
			# -------------------------------------------------------
			# INTENSE DRUMS: Original aggressive patterns for passes 0-1.
			# -------------------------------------------------------

			# Crash cymbal on bar 1 of pass 1 (the enhanced repeat)
			if pass_num == 1 and bar_in_pass == 0 and beat_pos < 0.22:
				var crash = _snes_crash(beat_pos, 0.20) * 0.55
				sample_l += crash * 0.80
				sample_r += crash

			# Kick on beats 1 and 3
			if beat_pos < 0.10:
				var kick = _snes_kick(beat_pos, 0.095)
				# Slightly heavier in pass 1 bars 5-8
				if pass_num == 1 and bar_in_pass >= 4 and bar_in_pass < 8:
					kick *= 1.15
				sample_l += kick * 0.55
				sample_r += kick * 0.55

			# Double kick on "and" of beat 4 in pass 1 (every even bar)
			if pass_num == 1 and bar_in_pass % 2 == 0:
				var double_kick_pos = fmod(t - beat_duration * 3.5, beat_duration)
				if double_kick_pos >= 0.0 and double_kick_pos < 0.08:
					var dk = _snes_kick(double_kick_pos, 0.075) * 0.50
					sample_l += dk
					sample_r += dk

			# Snare on 2 and 4
			if beat_in_bar in [1, 3] and beat_pos < 0.10:
				var snare = _snes_snare(beat_pos, 0.095)
				sample_l += snare * 0.85
				sample_r += snare * 0.92

			# Hi-hat on every 8th note, open on off-beats
			var eighth_pos = fmod(t, beat_duration / 2.0)
			var is_on_beat = fmod(t / (beat_duration / 2.0), 2.0) < 1.0
			if eighth_pos < 0.045:
				var hat = _snes_hihat(eighth_pos, 0.018, not is_on_beat)
				sample_l += hat * 0.65
				sample_r += hat * 1.0

			# Extra 16th-note hi-hats in pass 1 (between the 8th notes)
			if pass_num == 1:
				var sixteenth_pos_hat = fmod(t, beat_duration / 4.0)
				var sixteenth_count = int(t / (beat_duration / 4.0)) % 4
				if sixteenth_count % 2 == 1 and sixteenth_pos_hat < 0.015:
					var extra_hat = _snes_hihat(sixteenth_pos_hat, 0.012, false) * 0.35
					sample_l += extra_hat * 0.60
					sample_r += extra_hat * 0.95

			# Tom fills on last beat of bar 4 and bar 8 (in every intense pass)
			if beat_in_bar == 3 and bar_in_pass % 4 == 3:
				var sub_beat = fmod(beat_pos * 4.0, 1.0)
				var sub_idx = int(beat_pos * 4.0) % 4
				var tom_pitches = [200.0, 150.0, 110.0, 80.0]
				if sub_beat < 0.12:
					var tom_vol = 0.50 if pass_num == 0 else 0.70
					var tom = _snes_tom(sub_beat * (beat_duration / 4.0), tom_pitches[sub_idx], 0.10) * tom_vol
					sample_l += tom * 0.85
					sample_r += tom * 0.95

		# --- LEAD GUITAR: Tapping arpeggios bars 9-12, panned right (intense half only) ---
		if not is_groove_half and sixteenth_idx >= 128:
			var lead_idx = sixteenth_idx - 128
			var lead_freq = lead_pattern[lead_idx]
			if lead_freq > 0:
				var lead_env = sqrt(max(1.0 - t_in_sixteenth, 0.0))
				var lead_raw = _pulse_wave(t * lead_freq, 0.25) * 0.50
				lead_raw += _square_wave(t * lead_freq * 2.0) * 0.30
				lead_raw += _square_wave(t * lead_freq * 1.004) * 0.18  # Slight detune
				lead_raw += _sine_wave(t * lead_freq * 3.0) * 0.08  # 12th shimmer
				var lead_dist = clamp(lead_raw * 2.5, -1.0, 1.0)
				var lead_vol = lead_dist * lead_env * 0.32
				sample_l += lead_vol * 0.65
				sample_r += lead_vol * 1.0

		# --- COUNTER-MELODY: Triangle, panned right, enters section B (intense half only) ---
		if not is_groove_half and sixteenth_idx >= 64 and sixteenth_idx < 128:
			var cm_idx = sixteenth_idx - 64
			var cm_freq = melody_pattern[cm_idx]
			if cm_freq > 0:
				cm_freq *= 1.25  # Approximate major third up
				var cm_env = pow(1.0 - t_in_sixteenth, 0.5)
				var cm = _triangle_wave(t * cm_freq) * 0.10 * cm_env
				sample_l += cm * 0.5
				sample_r += cm * 0.9

		# Soft clip for warmth.
		# Groove half: lighter drive + lower ceiling for dynamic contrast (~1.5 dB quieter).
		if is_groove_half:
			sample_l = tanh(sample_l * 0.95) * 0.78
			sample_r = tanh(sample_r * 0.95) * 0.78
		else:
			sample_l = tanh(sample_l * 1.15) * 0.88
			sample_r = tanh(sample_r * 1.15) * 0.88
		buffer.append(Vector2(sample_l, sample_r))

	# Post-process: reverb for SNES room depth
	return _apply_reverb(buffer, 0.25, 0.14)


var _victory_downbeat_rows: Dictionary = {}
var _victory_downbeats_read: bool = false


## data/victory_downbeats.json, read once. Measured by tools/measure_victory_downbeats.py.
func _victory_downbeats() -> Dictionary:
	if not _victory_downbeats_read:
		_victory_downbeats_read = true
		var text: String = FileAccess.get_file_as_string("res://data/victory_downbeats.json")
		var parsed = JSON.parse_string(text) if text != "" else null
		if parsed is Dictionary:
			_victory_downbeat_rows = parsed
	return _victory_downbeat_rows


## Seconds until the PLAYING victory bed's measured first downbeat, or -1.0 for "do not wait".
## Keyed off the live stream's filename, never off _current_music: that holds the unexpanded
## request ("victory") while the bed playing in W1 is victory_medieval, so a key lookup reads the
## wrong row. -1.0 covers every honest unknown — no bed, a procedural bed, no measurement, a
## measurement whose estimators disagreed (spread_ms 665/784 on medieval/suburban), or a downbeat
## already past. Callers must treat -1.0 as "keep today's timing", not as zero.
func seconds_until_victory_downbeat() -> float:
	if _music_player == null or not _music_player.playing or _music_player.stream == null:
		return -1.0
	## A procedural bed carries no resource_path; "" basenames to "", which no row is keyed by, so
	## the lookup below already answers -1.0 for it. An explicit empty-path guard here was REDUNDANT
	## — removing it left the arm that drives a generator stream green (measured), so it protected
	## nothing and only read as protection.
	var path: String = bed_of(_music_player.stream).resource_path
	var entry = _victory_downbeats().get(path.get_file().get_basename(), null)
	if not (entry is Dictionary) or not bool((entry as Dictionary).get("agree", false)):
		return -1.0
	var ms = (entry as Dictionary).get("downbeat_ms", null)
	if ms == null:
		return -1.0
	var remain: float = float(ms) / 1000.0 - _music_player.get_playback_position()
	return remain if remain > 0.0 else -1.0


func _start_victory_music() -> void:
	"""Play victory fanfare intro then loop into 80s rock victory theme"""
	_music_playing = true
	if _try_play_from_manifest("victory"):
		return

	var sample_rate = 22050
	var bpm = 140.0
	var beat_duration = 60.0 / bpm

	# Fanfare intro: 2 seconds (non-looping)
	var intro_duration = 2.0
	var intro_buffer = _generate_victory_fanfare(sample_rate, intro_duration)

	# Metal loop: 16 bars at 160 BPM — rhythm builds, then tapping lead shreds
	bpm = 160.0
	beat_duration = 60.0 / bpm
	var bars = 16
	var loop_duration = beat_duration * 4 * bars
	var loop_buffer = _generate_victory_rock_loop(sample_rate, loop_duration, bpm)

	# Combine intro + loop
	var full_buffer = PackedVector2Array()
	full_buffer.append_array(intro_buffer)
	full_buffer.append_array(loop_buffer)

	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = intro_buffer.size()  # Loop starts after fanfare
	wav.loop_end = full_buffer.size()

	var data = PackedByteArray()
	for frame in full_buffer:
		var left = int(clamp(frame.x, -1.0, 1.0) * 32767)
		var right = int(clamp(frame.y, -1.0, 1.0) * 32767)
		data.append(left & 0xFF)
		data.append((left >> 8) & 0xFF)
		data.append(right & 0xFF)
		data.append((right >> 8) & 0xFF)

	if not _commit_wav_pcm(wav, data):
		_music_playing = false
		return
	_music_player.stream = wav
	_music_player.play()


func _generate_victory_fanfare(rate: int, duration: float) -> PackedVector2Array:
	"""Generate classic JRPG victory fanfare (intro)"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)

	# Classic victory: C-E-G-C (rising arpeggio) then chord
	const NOTE_C4 = 261.63
	const NOTE_E4 = 329.63
	const NOTE_G4 = 392.0
	const NOTE_C5 = 523.25

	var note_times = [0.0, 0.15, 0.30, 0.45]  # Arpeggio timing
	var chord_start = 0.6
	var notes = [NOTE_C4, NOTE_E4, NOTE_G4, NOTE_C5]

	for i in range(samples):
		var t = float(i) / rate
		var sample_l = 0.0
		var sample_r = 0.0

		# Arpeggio phase — SNES brass-style pulse notes
		if t < chord_start:
			for j in range(4):
				if t >= note_times[j]:
					var note_t = t - note_times[j]
					var env = pow(max(0, 1.0 - note_t / 0.5), 0.4)
					# Brass fanfare: pulse + detuned copy
					var freq = notes[j]
					var voice = _pulse_wave(note_t * freq, 0.25) * 0.50
					voice += _pulse_wave(note_t * freq * pow(2.0, 7.0 / 1200.0), 0.25) * 0.25
					voice += _triangle_wave(note_t * freq * 2.0) * 0.12  # Octave shimmer
					var v = voice * env * 0.22
					# Stereo spread: low notes left, high notes right
					var pan = float(j) / 3.0  # 0..1
					sample_l += v * (1.0 - pan * 0.3)
					sample_r += v * (0.7 + pan * 0.3)

		# Sustained chord phase — lush SNES string-pad sustain
		else:
			var chord_t = t - chord_start
			var env = pow(max(0, 1.0 - chord_t / (duration - chord_start)), 0.25)
			for ni in range(notes.size()):
				var note = notes[ni]
				# Layered triangle + detuned + sine for string-pad warmth
				var vib = 1.0 + sin(chord_t * 5.2 * TAU) * 0.007
				var v = _triangle_wave(chord_t * note * vib) * 0.40
				v += _triangle_wave(chord_t * note * pow(2.0, 5.0 / 1200.0)) * 0.22
				v += sin(chord_t * note * TAU) * 0.18
				v *= env * 0.16
				# Stereo spread for chorus width
				var pan = float(ni) / float(notes.size() - 1)
				sample_l += v * (1.0 - pan * 0.25)
				sample_r += v * (0.75 + pan * 0.25)

		sample_l = tanh(sample_l * 1.1) * 0.88
		sample_r = tanh(sample_r * 1.1) * 0.88
		buffer.append(Vector2(sample_l, sample_r))

	# Fanfare gets generous reverb for that triumphant hall sound
	return _apply_reverb(buffer, 0.40, 0.20)


func _generate_victory_rock_loop(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate epic metal victory loop — heavy riffs, double kick, shred lead"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm
	var bar_duration = beat_duration * 4

	# E minor / E power chord key — classic metal
	const E2 = 82.41
	const G2 = 98.0
	const A2 = 110.0
	const B2 = 123.47
	const C3 = 130.81
	const D3 = 146.83
	const E3 = 164.81
	const G3 = 196.0
	const A3 = 220.0
	const B3 = 246.94
	const D4 = 293.66
	const E4 = 329.63
	const G4 = 392.0
	const A4 = 440.0
	const B4 = 493.88
	const D5 = 587.33
	const E5 = 659.25
	const G5 = 783.99

	# Galloping power chord progression: E - G - A - B | E - G - A - E (triumphant metal)
	var chord_roots = [E2, G2, A2, B2, E2, G2, A2, E2]
	var chord_fifths = [B2, D3, E3, G2 * 1.5, B2, D3, E3, B2]

	# Melodic lead (bars 1-8): 1 note per beat (32 positions, repeats for bars 9-16 rhythm)
	var lead_notes = [
		E5, D5, B4, A4,   G4, A4, B4, D5,   # Bar 1-2: descend then climb
		E5, G5, E5, D5,   B4, D5, E5, G5,   # Bar 3-4: high register
		A4, B4, D5, E5,   D5, B4, A4, G4,   # Bar 5-6: run up and down
		E4, G4, A4, B4,   D5, E5, G5, E5,   # Bar 7-8: build to climax
	]

	# Tapping arpeggios (bars 9-16): 64 sixteenth notes, wide intervals, E minor
	# Classic Van Halen-style: low-mid-HIGH-mid groups
	const A5 = 880.0
	const B5 = 987.77
	var tapping = [
		E4, B4, E5, B4,   E4, B4, E5, B4,   # Bar 9: Em arp tap
		E4, G4, E5, G4,   E4, G5, E5, G5,
		G4, D5, G5, D5,   G4, D5, G5, D5,   # Bar 10: G arp tap
		G4, B4, G5, B4,   G4, B4, G5, B4,
		A4, E5, A5, E5,   A4, E5, A5, E5,   # Bar 11: Am arp tap
		A4, D5, A5, D5,   A4, E5, A5, E5,
		B4, E5, B5, E5,   B4, G5, B5, G5,   # Bar 12: Bm arp tap
		E4, B4, E5, B4,   E5, G5, A5, B5,
		E4, B4, E5, B4,   E4, G5, E5, G5,   # Bar 13: Em repeat with variation
		E4, G4, E5, G4,   G5, E5, G5, E5,
		A4, E5, A5, E5,   A4, G5, A5, G5,   # Bar 14: Am variation
		A4, D5, A5, D5,   A4, E5, A5, E5,
		B4, E5, B5, E5,   B4, G5, B5, G5,   # Bar 15: Bm climax
		G4, D5, G5, D5,   A4, E5, A5, E5,
		E4, B4, E5, G5,   E4, G4, E5, B4,   # Bar 16: resolve back to Em
		E4, B4, E5, B4,   E5, G5, E5, B4,
	]

	for i in range(samples):
		var t = float(i) / rate
		var beat = t / beat_duration
		var bar = int(t / bar_duration) % 16
		var beat_in_bar = fmod(t, bar_duration) / beat_duration
		var sample_l = 0.0
		var sample_r = 0.0

		# === DRUMS (double kick metal) ===
		var beat_pos = fmod(t, beat_duration)
		var eighth_pos = fmod(t, beat_duration / 2.0)

		# Double kick: every eighth note (metal gallop)
		if eighth_pos < 0.06:
			var kick_env = pow(1.0 - eighth_pos / 0.06, 1.5)
			var kick_freq = 60.0 * (1.0 + kick_env * 3.0)
			var kick = sin(eighth_pos * kick_freq * TAU) * kick_env * 0.30
			# Add low-end punch
			kick += _triangle_wave(eighth_pos * 40.0) * kick_env * 0.15
			sample_l += kick
			sample_r += kick

		# Snare on 2 and 4 — tight, metallic
		if (int(beat) % 4 == 1 or int(beat) % 4 == 3) and beat_pos < 0.08:
			var snare_env = pow(1.0 - beat_pos / 0.08, 0.6)
			var noise = (randf() * 2.0 - 1.0)
			var snare_body = sin(beat_pos * 250.0 * TAU) * 0.25
			var snare_ring = sin(beat_pos * 400.0 * TAU) * 0.1 * snare_env
			var snare = (noise * 0.35 + snare_body + snare_ring) * snare_env * 0.25
			sample_l += snare
			sample_r += snare

		# Crash cymbal on bar 1 and 5 (beat 0)
		var total_beat = int(beat) % 32
		if (total_beat == 0 or total_beat == 16) and beat_pos < 0.5:
			var crash_env = pow(max(0.0, 1.0 - beat_pos / 0.5), 2.0)
			var crash = (randf() * 2.0 - 1.0) * crash_env * 0.12
			sample_l += crash
			sample_r += crash

		# Sixteenth note hi-hat (fast metal hat)
		var sixteenth_pos = fmod(t, beat_duration / 4.0)
		if sixteenth_pos < 0.012:
			var hat_env = 1.0 - sixteenth_pos / 0.012
			var hat = (randf() * 2.0 - 1.0) * hat_env * 0.07
			sample_l += hat
			sample_r += hat

		# === BASS (aggressive, distorted) ===
		var root = chord_roots[bar % 8]
		var bass_phase = t * root
		# Heavy distorted bass: square + clipped triangle
		var bass_raw = _square_wave(bass_phase) * 0.5 + _triangle_wave(bass_phase) * 0.3
		var bass = clamp(bass_raw * 2.0, -1.0, 1.0) * 0.14  # Overdrive clipping
		bass += _triangle_wave(bass_phase * 0.5) * 0.06  # Sub octave rumble
		# Gallop rhythm: emphasis on 1-and-a pattern
		var gallop_pos = fmod(t, beat_duration)
		var gallop_env = 0.7
		if gallop_pos < beat_duration * 0.15:
			gallop_env = 1.0  # Downbeat accent
		elif gallop_pos > beat_duration * 0.5 and gallop_pos < beat_duration * 0.65:
			gallop_env = 0.9  # "And" accent
		elif gallop_pos > beat_duration * 0.75 and gallop_pos < beat_duration * 0.9:
			gallop_env = 0.85  # "A" accent
		bass *= gallop_env
		sample_l += bass
		sample_r += bass

		# === RHYTHM GUITAR (heavy distorted power chords, panned hard L/R) ===
		var fifth = chord_fifths[bar % 8]
		# Galloping palm-mute pattern
		var chord_env = 0.3
		var gallop_t = fmod(t, beat_duration)
		if gallop_t < beat_duration * 0.12:
			chord_env = 1.0  # Down
		elif gallop_t > beat_duration * 0.5 and gallop_t < beat_duration * 0.62:
			chord_env = 0.9  # And
		elif gallop_t > beat_duration * 0.75 and gallop_t < beat_duration * 0.87:
			chord_env = 0.85  # A

		# Distorted guitar: stack harmonics and clip
		var gtr_raw_l = _square_wave(t * root * 2) * 0.4
		gtr_raw_l += _square_wave(t * fifth * 2) * 0.35
		gtr_raw_l += _pulse_wave(t * root * 4, 0.3) * 0.15  # Octave harmonic
		gtr_raw_l = clamp(gtr_raw_l * 2.5, -1.0, 1.0)  # Hard clip distortion

		var gtr_raw_r = _square_wave(t * root * 2 + 0.005) * 0.4
		gtr_raw_r += _square_wave(t * fifth * 2 + 0.005) * 0.35
		gtr_raw_r += _pulse_wave(t * root * 4 + 0.005, 0.35) * 0.15
		gtr_raw_r = clamp(gtr_raw_r * 2.5, -1.0, 1.0)

		var gtr_vol = 0.06 if bar >= 8 else 0.10  # Duck rhythm for tapping lead
		sample_l += gtr_raw_l * chord_env * gtr_vol
		sample_r += gtr_raw_r * chord_env * gtr_vol

		# === LEAD GUITAR ===
		if bar < 8:
			# Bars 1-8: melodic lead (1 note per beat, moderate volume)
			var lead_beat_idx = int(beat) % 32
			var lead_note = lead_notes[lead_beat_idx]
			var lead_t = fmod(t, beat_duration)
			var lead_env = min(1.0, lead_t * 30.0)
			lead_env *= max(0.0, 1.0 - max(0.0, lead_t - beat_duration * 0.85) / (beat_duration * 0.15))
			var lead_phase = t * lead_note
			var lead_raw = _square_wave(lead_phase) * 0.5 + _pulse_wave(lead_phase, 0.35) * 0.3
			lead_raw += _square_wave(lead_phase * 2.0) * 0.1
			var lead = clamp(lead_raw * 2.0, -1.0, 1.0) * lead_env * 0.15
			sample_l += lead * 0.6
			sample_r += lead * 1.0
		else:
			# Bars 9-16: TAPPING ARPEGGIOS — screaming, fast, loud
			var sixteenth_duration = beat_duration / 4.0
			var tap_sixteenth = int(fmod(t, bar_duration * 8) / sixteenth_duration)
			var tap_idx = tap_sixteenth % tapping.size()
			var tap_freq = tapping[tap_idx]
			if tap_freq > 0:
				var tap_t = fmod(t, sixteenth_duration) / sixteenth_duration
				# Tapping: percussive attack, sqrt decay
				var tap_env = sqrt(max(1.0 - tap_t, 0.0))
				# Bright screaming tone: pulse + octave harmonic + hard clip
				var tap_raw = _pulse_wave(t * tap_freq, 0.25) * 0.45
				tap_raw += _square_wave(t * tap_freq * 2.0) * 0.30  # Octave up harmonic
				tap_raw += _square_wave(t * tap_freq * 1.003) * 0.15  # Slight detune
				tap_raw += _sine_wave(t * tap_freq * 3.0) * 0.10  # 12th harmonic shimmer
				var tap = clamp(tap_raw * 3.0, -1.0, 1.0) * tap_env * 0.22
				sample_l += tap * 0.7
				sample_r += tap * 1.0

		# === MIX ===
		sample_l = tanh(sample_l * 1.1) * 0.92
		sample_r = tanh(sample_r * 1.1) * 0.92
		buffer.append(Vector2(sample_l, sample_r))

	# Victory rock: short arena reverb
	return _apply_reverb(buffer, 0.28, 0.12)


## Boss Battle Music - Intense, menacing theme

func _start_boss_music() -> void:
	"""Generate and start looping boss battle music"""
	_music_playing = true
	var suffix = _get_current_world_suffix()
	if _try_play_from_manifest("boss_" + suffix):
		return
	## NOT the exclusion — the default publish ships these. The reason is COST: generating is 2.1s on the main thread.
	if suffix != "medieval" and _try_play_from_manifest("boss_medieval"):
		return

	# Generate music buffer (16 bars at 150 BPM - faster, more intense)
	var sample_rate = 22050
	var bpm = 150.0
	var beats_per_bar = 4
	var bars = 16  # Longer boss theme
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * beats_per_bar * bars

	_music_buffer = _generate_boss_music_buffer(sample_rate, total_duration, bpm)

	# Create looping audio stream
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = _music_buffer.size()

	# Convert to 16-bit PCM
	var data = PackedByteArray()
	for frame in _music_buffer:
		var left = int(clamp(frame.x, -1.0, 1.0) * 32767)
		var right = int(clamp(frame.y, -1.0, 1.0) * 32767)
		data.append(left & 0xFF)
		data.append((left >> 8) & 0xFF)
		data.append(right & 0xFF)
		data.append((right >> 8) & 0xFF)

	if not _commit_wav_pcm(wav, data):
		_music_playing = false
		return
	_music_player.stream = wav
	_music_player.play()


func _generate_boss_music_buffer(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate intense boss battle theme - D minor, aggressive"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# Notes in D minor (darker, more menacing)
	const NOTE_D3 = 146.83
	const NOTE_E3 = 164.81
	const NOTE_F3 = 174.61
	const NOTE_G3 = 196.0
	const NOTE_A3 = 220.0
	const NOTE_Bb3 = 233.08
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_E4 = 329.63
	const NOTE_F4 = 349.23
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_Bb4 = 466.16
	const NOTE_C5 = 523.25
	const NOTE_D5 = 587.33

	# Section A - Ominous intro (bars 1-4)
	var melody_a = [
		NOTE_D4, 0, 0, 0, NOTE_D4, 0, NOTE_E4, NOTE_F4,  # Bar 1
		NOTE_E4, 0, NOTE_D4, 0, 0, 0, 0, 0,
		NOTE_A4, 0, 0, 0, NOTE_A4, 0, NOTE_Bb4, NOTE_A4,  # Bar 2
		NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0,
		NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0, NOTE_C4, 0,  # Bar 3
		NOTE_D4, 0, NOTE_E4, NOTE_F4, NOTE_G4, 0, NOTE_A4, 0,
		NOTE_Bb4, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, NOTE_E4,  # Bar 4
		NOTE_D4, 0, 0, 0, NOTE_D4, NOTE_E4, NOTE_F4, NOTE_G4,
	]

	# Section B - Aggressive attack (bars 5-8)
	var melody_b = [
		NOTE_A4, NOTE_A4, NOTE_A4, 0, NOTE_Bb4, NOTE_A4, NOTE_G4, 0,  # Bar 5
		NOTE_F4, NOTE_F4, NOTE_E4, NOTE_D4, NOTE_E4, NOTE_F4, NOTE_G4, NOTE_A4,
		NOTE_D5, 0, NOTE_C5, 0, NOTE_Bb4, 0, NOTE_A4, 0,  # Bar 6
		NOTE_G4, NOTE_F4, NOTE_E4, NOTE_D4, NOTE_E4, 0, NOTE_F4, 0,
		NOTE_G4, NOTE_G4, NOTE_A4, NOTE_Bb4, NOTE_A4, 0, NOTE_G4, 0,  # Bar 7
		NOTE_F4, NOTE_E4, NOTE_D4, 0, NOTE_E4, NOTE_F4, NOTE_G4, 0,
		NOTE_A4, 0, NOTE_D5, 0, NOTE_A4, 0, NOTE_G4, NOTE_F4,  # Bar 8
		NOTE_E4, NOTE_D4, NOTE_C4, NOTE_D4, NOTE_E4, NOTE_F4, NOTE_G4, NOTE_A4,
	]

	# Section C - Dark descent (bars 9-12)
	var melody_c = [
		NOTE_D5, 0, NOTE_D5, 0, NOTE_C5, 0, NOTE_Bb4, 0,  # Bar 9
		NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0,
		NOTE_D4, 0, NOTE_E4, 0, NOTE_F4, 0, NOTE_G4, 0,  # Bar 10
		NOTE_A4, 0, NOTE_Bb4, 0, NOTE_A4, NOTE_G4, NOTE_F4, NOTE_E4,
		NOTE_D4, NOTE_D4, NOTE_F4, NOTE_F4, NOTE_A4, NOTE_A4, NOTE_D5, 0,  # Bar 11
		NOTE_C5, NOTE_Bb4, NOTE_A4, NOTE_G4, NOTE_F4, NOTE_E4, NOTE_D4, 0,
		NOTE_A4, 0, NOTE_A4, 0, NOTE_Bb4, NOTE_A4, NOTE_G4, NOTE_F4,  # Bar 12
		NOTE_E4, NOTE_F4, NOTE_G4, NOTE_A4, NOTE_Bb4, NOTE_A4, NOTE_G4, NOTE_F4,
	]

	# Section D - Climax (bars 13-16)
	var melody_d = [
		NOTE_D5, NOTE_D5, NOTE_D5, 0, NOTE_C5, NOTE_C5, NOTE_C5, 0,  # Bar 13
		NOTE_Bb4, NOTE_Bb4, NOTE_A4, NOTE_G4, NOTE_F4, NOTE_E4, NOTE_D4, 0,
		NOTE_A4, NOTE_Bb4, NOTE_A4, NOTE_G4, NOTE_F4, NOTE_E4, NOTE_F4, NOTE_G4,  # Bar 14
		NOTE_A4, 0, NOTE_D5, 0, NOTE_A4, 0, NOTE_F4, 0,
		NOTE_D4, NOTE_F4, NOTE_A4, NOTE_D5, NOTE_A4, NOTE_F4, NOTE_D4, 0,  # Bar 15
		NOTE_E4, NOTE_G4, NOTE_Bb4, NOTE_D5, NOTE_Bb4, NOTE_G4, NOTE_E4, 0,
		NOTE_D5, 0, NOTE_C5, 0, NOTE_Bb4, 0, NOTE_A4, 0,  # Bar 16
		NOTE_G4, NOTE_F4, NOTE_E4, NOTE_D4, NOTE_D4, 0, 0, 0,
	]

	var melody_pattern = melody_a + melody_b + melody_c + melody_d

	# Bass - heavy, pounding (64 quarter notes)
	var bass_pattern = [
		# Section A
		NOTE_D3, NOTE_D3, NOTE_D3, NOTE_D3,
		NOTE_A3, NOTE_A3, NOTE_G3, NOTE_F3,
		NOTE_D3, NOTE_D3, NOTE_F3, NOTE_G3,
		NOTE_Bb3, NOTE_A3, NOTE_G3, NOTE_D3,
		# Section B
		NOTE_D3, NOTE_D3, NOTE_F3, NOTE_F3,
		NOTE_G3, NOTE_G3, NOTE_A3, NOTE_A3,
		NOTE_Bb3, NOTE_Bb3, NOTE_A3, NOTE_G3,
		NOTE_F3, NOTE_E3, NOTE_D3, NOTE_D3,
		# Section C
		NOTE_D3, NOTE_D3, NOTE_C4, NOTE_Bb3,
		NOTE_A3, NOTE_G3, NOTE_F3, NOTE_E3,
		NOTE_D3, NOTE_F3, NOTE_A3, NOTE_D3,
		NOTE_G3, NOTE_A3, NOTE_Bb3, NOTE_A3,
		# Section D
		NOTE_D3, NOTE_D3, NOTE_D3, NOTE_D3,
		NOTE_F3, NOTE_F3, NOTE_A3, NOTE_A3,
		NOTE_D3, NOTE_E3, NOTE_F3, NOTE_G3,
		NOTE_A3, NOTE_Bb3, NOTE_A3, NOTE_D3,
	]

	var sixteenth_duration = beat_duration / 4.0
	var quarter_duration = beat_duration

	for i in range(samples):
		var t = float(i) / rate

		# 256 sixteenths for 16 bars, 64 quarters
		var sixteenth_idx = int(t / sixteenth_duration) % 256
		var quarter_idx = int(t / quarter_duration) % 64

		var t_in_sixteenth = fmod(t, sixteenth_duration) / sixteenth_duration
		var t_in_quarter = fmod(t, quarter_duration) / quarter_duration

		var sample_l = 0.0
		var sample_r = 0.0

		# --- MELODY: Aggressive SNES lead with vibrato + detuned layer ---
		var melody_freq = melody_pattern[sixteenth_idx]
		if melody_freq > 0:
			var note_t = t_in_sixteenth * sixteenth_duration
			var melody_env = _adsr(note_t, 0.004, 0.035, 0.65, sixteenth_duration * 0.75, sixteenth_duration)
			# Boss lead: harsh pulse + detuned square for menace (depth halved, delay increased)
			var vfreq = _vibrato_freq(melody_freq, t, 5.0, 0.001, 0.35)
			var mel = _pulse_wave(t * vfreq, 0.25) * 0.50
			mel += _square_wave(t * vfreq * 1.004) * 0.28   # Thick detune
			mel += _square_wave(t * vfreq * 0.997) * 0.15   # Lower detune for width
			mel += _triangle_wave(t * vfreq * 2.0) * 0.08   # Octave shimmer
			mel = tanh(mel * 1.6) * 0.7  # Light saturation for bite
			mel *= melody_env * 0.24
			sample_l += mel * 0.80
			sample_r += mel * 0.95

		# --- BASS: Heavy overdrive bass, center ---
		var bass_freq = bass_pattern[quarter_idx] * 0.5
		var bass_note_t = t_in_quarter * quarter_duration
		var bass_env = _adsr(bass_note_t, 0.003, 0.06, 0.80, quarter_duration * 0.85, quarter_duration)
		var bass_val = _snes_bass(t, bass_freq) * 0.28 * bass_env
		sample_l += bass_val
		sample_r += bass_val

		# --- DRUMS: Double-kick boss pattern with proper SNES drums ---
		var beat_pos = fmod(t, beat_duration)

		# Double kick: downbeat + half-beat
		if beat_pos < 0.10:
			var kick = _snes_kick(beat_pos, 0.095)
			sample_l += kick * 0.65
			sample_r += kick * 0.65

		var half_beat_pos = beat_pos - beat_duration * 0.5
		if half_beat_pos >= 0.0 and half_beat_pos < 0.09:
			var kick2 = _snes_kick(half_beat_pos, 0.085) * 0.80  # Slightly softer second kick
			sample_l += kick2 * 0.65
			sample_r += kick2 * 0.65

		# Snare on 2 and 4 with extra punch
		var beat_in_bar = int(t / beat_duration) % 4
		if beat_in_bar in [1, 3] and beat_pos < 0.11:
			var snare = _snes_snare(beat_pos, 0.105)
			# Boss snare: boost volume + add extra crack layer
			var crack = randf_range(-0.2, 0.2) * pow(max(0.0, 1.0 - beat_pos * 20.0), 2)
			sample_l += (snare + crack) * 0.90
			sample_r += (snare + crack) * 0.92

		# 16th note hi-hats for driving urgency
		var sixteenth_pos = fmod(t, beat_duration / 4.0)
		if sixteenth_pos < 0.025:
			var hat = _snes_hihat(sixteenth_pos, 0.022, false)
			sample_l += hat * 0.70
			sample_r += hat * 1.0

		# Crash accent on bar 1 of each 4-bar phrase
		var phrase_beat = int(t / beat_duration) % 16
		if phrase_beat == 0 and beat_pos < 0.35:
			var crash_env = pow(max(0.0, 1.0 - beat_pos / 0.35), 2.5)
			var crash_noise = randf_range(-0.15, 0.15) * crash_env
			sample_l += crash_noise
			sample_r += crash_noise

		# Tom fills on last beat of bars 4 and 8 (every 4-bar phrase end)
		var bar_in_loop = int(t / (beat_duration * 4)) % 16
		if beat_in_bar == 3 and bar_in_loop % 4 == 3:
			var sub_beat_pos = fmod(beat_pos * 4.0, 1.0)
			var sub_idx = int(beat_pos * 4.0) % 4
			var tom_pitches_b = [220.0, 160.0, 120.0, 85.0]
			if sub_beat_pos < 0.12:
				var tom_b = _snes_tom(sub_beat_pos * (beat_duration / 4.0), tom_pitches_b[sub_idx], 0.10) * 0.65
				sample_l += tom_b * 0.80
				sample_r += tom_b * 0.95

		# Soft clip + tanh warmth
		sample_l = tanh(sample_l * 1.3) * 0.88
		sample_r = tanh(sample_r * 1.3) * 0.88
		buffer.append(Vector2(sample_l, sample_r))

	# Post-process: light reverb for boss arena depth
	return _apply_reverb(buffer, 0.30, 0.15)


## Rat King Music - Sneaky, dodgy theme for the rat boss

func _start_rat_king_music() -> void:
	"""Generate and start looping sneaky rat king boss music"""
	_music_playing = true

	# Generate music buffer (16 bars at 140 BPM - sneaky, slightly faster than normal)
	var sample_rate = 22050
	var bpm = 140.0
	var beats_per_bar = 4
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * beats_per_bar * bars

	_music_buffer = _generate_rat_king_music_buffer(sample_rate, total_duration, bpm)

	# Create looping audio stream
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = _music_buffer.size()

	# Convert to 16-bit PCM
	var data = PackedByteArray()
	for frame in _music_buffer:
		var left = int(clamp(frame.x, -1.0, 1.0) * 32767)
		var right = int(clamp(frame.y, -1.0, 1.0) * 32767)
		data.append(left & 0xFF)
		data.append((left >> 8) & 0xFF)
		data.append(right & 0xFF)
		data.append((right >> 8) & 0xFF)

	if not _commit_wav_pcm(wav, data):
		_music_playing = false
		return
	_music_player.stream = wav
	_music_player.play()


func _generate_rat_king_music_buffer(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate sneaky rat king theme - E minor, staccato, dodgy feel"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# Notes in E minor (sneaky, mysterious)
	const NOTE_E2 = 82.41   # Bass
	const NOTE_B2 = 123.47
	const NOTE_E3 = 164.81
	const NOTE_G3 = 196.0
	const NOTE_A3 = 220.0
	const NOTE_B3 = 246.94
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_E4 = 329.63
	const NOTE_Fs4 = 369.99  # F#
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_B4 = 493.88
	const NOTE_C5 = 523.25
	const NOTE_D5 = 587.33
	const NOTE_E5 = 659.25

	# Section A - Sneaky intro with staccato notes (bars 1-4)
	var melody_a = [
		NOTE_E4, 0, 0, NOTE_E4, 0, 0, NOTE_G4, 0,        # Bar 1 - tiptoeing
		NOTE_Fs4, 0, 0, 0, NOTE_E4, 0, 0, 0,
		NOTE_B3, 0, 0, NOTE_B3, 0, 0, NOTE_D4, 0,        # Bar 2
		NOTE_C4, 0, 0, 0, NOTE_B3, 0, 0, 0,
		NOTE_E4, 0, NOTE_G4, 0, NOTE_Fs4, 0, NOTE_E4, 0, # Bar 3 - quick scurry
		NOTE_D4, 0, NOTE_E4, 0, NOTE_Fs4, 0, NOTE_G4, 0,
		NOTE_A4, 0, 0, NOTE_G4, 0, NOTE_Fs4, 0, NOTE_E4, # Bar 4
		0, 0, 0, 0, NOTE_E4, 0, NOTE_D4, 0,
	]

	# Section B - More aggressive, the rat reveals himself (bars 5-8)
	var melody_b = [
		NOTE_E4, NOTE_E4, 0, NOTE_E4, NOTE_E4, 0, NOTE_G4, 0, # Bar 5 - chittering
		NOTE_A4, 0, NOTE_G4, 0, NOTE_Fs4, 0, NOTE_E4, 0,
		NOTE_B4, 0, 0, NOTE_A4, 0, 0, NOTE_G4, 0,        # Bar 6
		NOTE_Fs4, 0, NOTE_G4, 0, NOTE_A4, 0, NOTE_B4, 0,
		NOTE_E5, 0, NOTE_D5, 0, NOTE_C5, 0, NOTE_B4, 0,  # Bar 7 - angry squeak
		NOTE_A4, 0, NOTE_G4, 0, NOTE_Fs4, 0, NOTE_E4, 0,
		NOTE_E4, NOTE_Fs4, NOTE_G4, NOTE_A4, NOTE_B4, 0, 0, 0, # Bar 8
		NOTE_A4, NOTE_G4, NOTE_Fs4, NOTE_E4, NOTE_D4, 0, 0, 0,
	]

	# Section C - Royal pomposity (the crown) (bars 9-12)
	var melody_c = [
		NOTE_B4, 0, NOTE_B4, 0, NOTE_B4, NOTE_A4, NOTE_G4, 0, # Bar 9 - majestic attempt
		NOTE_Fs4, 0, NOTE_G4, 0, NOTE_A4, 0, NOTE_B4, 0,
		NOTE_E5, 0, 0, 0, NOTE_D5, 0, 0, 0,             # Bar 10 - holding note
		NOTE_C5, 0, NOTE_B4, 0, NOTE_A4, 0, NOTE_G4, 0,
		NOTE_Fs4, NOTE_G4, NOTE_A4, NOTE_B4, NOTE_C5, NOTE_B4, NOTE_A4, NOTE_G4, # Bar 11
		NOTE_Fs4, NOTE_E4, NOTE_D4, NOTE_C4, NOTE_B3, 0, 0, 0,
		NOTE_E4, 0, 0, 0, NOTE_E4, 0, NOTE_Fs4, NOTE_G4, # Bar 12
		NOTE_A4, NOTE_B4, NOTE_A4, NOTE_G4, NOTE_Fs4, 0, NOTE_E4, 0,
	]

	# Section D - Dodging and weaving (bars 13-16)
	var melody_d = [
		NOTE_E4, 0, NOTE_G4, 0, NOTE_E4, 0, NOTE_B3, 0,  # Bar 13 - erratic
		NOTE_E4, 0, NOTE_A4, 0, NOTE_E4, 0, NOTE_D4, 0,
		NOTE_C4, NOTE_D4, NOTE_E4, NOTE_Fs4, NOTE_G4, NOTE_A4, NOTE_B4, NOTE_C5, # Bar 14
		NOTE_B4, NOTE_A4, NOTE_G4, NOTE_Fs4, NOTE_E4, NOTE_D4, NOTE_C4, NOTE_B3,
		NOTE_E4, 0, 0, NOTE_E4, 0, 0, NOTE_E4, NOTE_E4,  # Bar 15 - building
		NOTE_Fs4, NOTE_Fs4, NOTE_G4, NOTE_G4, NOTE_A4, NOTE_A4, NOTE_B4, 0,
		NOTE_E5, 0, 0, 0, 0, 0, NOTE_E4, NOTE_E4,        # Bar 16 - resolve
		NOTE_E4, 0, 0, 0, 0, 0, 0, 0,
	]

	# Bass line - stalking, predatory feel
	var bass_pattern = [
		NOTE_E2, 0, NOTE_E2, 0, NOTE_E3, 0, NOTE_E2, 0,
		NOTE_B2, 0, NOTE_B2, 0, NOTE_E3, 0, NOTE_B2, 0,
	]

	for i in range(samples):
		var t = float(i) / rate
		var sample = 0.0

		# Position within the beat for drums
		var beat_pos = fmod(t, beat_duration)
		var current_beat = int(t / beat_duration)
		var bar = current_beat / 8  # 8 melody notes per bar (16th notes effectively)

		# Determine which section we're in
		var melody_note = 0.0
		var section_beat = current_beat % 64  # 64 beats per section (4 bars of 16)

		if bar < 4:
			if section_beat < melody_a.size():
				melody_note = melody_a[section_beat]
		elif bar < 8:
			if section_beat < melody_b.size():
				melody_note = melody_b[section_beat]
		elif bar < 12:
			if section_beat < melody_c.size():
				melody_note = melody_c[section_beat]
		else:
			if section_beat < melody_d.size():
				melody_note = melody_d[section_beat]

		# Staccato melody - short, punchy notes
		if melody_note > 0:
			var note_t = beat_pos
			# Very short envelope for staccato effect
			var staccato_length = beat_duration * 0.4
			if note_t < staccato_length:
				var env = pow(1.0 - note_t / staccato_length, 2.5)
				# Square wave with slight detuning for sneaky feel
				var sq = sign(sin(t * melody_note * TAU)) * 0.15 * env
				# Second voice slightly detuned for thickness (not vibrato)
				sq += sign(sin(t * (melody_note * 1.005) * TAU)) * 0.06 * env
				sample += sq

		# Sneaky bass - pizzicato style
		var bass_beat = current_beat % 16
		if bass_beat < bass_pattern.size():
			var bass_freq = bass_pattern[bass_beat]
			if bass_freq > 0:
				var bass_t = beat_pos
				var bass_env = pow(1.0 - bass_t / (beat_duration * 0.5), 2) if bass_t < beat_duration * 0.5 else 0.0
				# Triangle wave for plucky bass
				var bass = (2.0 * abs(2.0 * fmod(t * bass_freq, 1.0) - 1.0) - 1.0) * 0.2 * bass_env
				sample += bass

		# Light, shuffling drums - more hi-hat focused
		# Kick on 1 and 3, but lighter
		if current_beat % 4 in [0, 2] and beat_pos < 0.03:
			var kick_env = pow(1.0 - beat_pos / 0.03, 2)
			var kick = sin(beat_pos * 55 * TAU) * kick_env * 0.25
			sample += kick

		# Snare rim click on 2 and 4 (quiet, sneaky)
		if current_beat % 4 in [1, 3] and beat_pos < 0.02:
			var rim_env = pow(1.0 - beat_pos / 0.02, 3)
			var rim = sin(beat_pos * 800 * TAU) * rim_env * 0.15
			sample += rim

		# Rapid hi-hats (16th notes, very quiet for tiptoeing feel)
		var sixteenth_pos = fmod(t, beat_duration / 4.0)
		if sixteenth_pos < 0.008:
			var hat_env = pow(1.0 - sixteenth_pos / 0.008, 4)
			var hat = randf_range(-0.08, 0.08) * hat_env
			sample += hat

		# Occasional shaker/scratch sound (rat scurrying) - panned randomly
		if current_beat % 8 == 3 and beat_pos > beat_duration * 0.5 and beat_pos < beat_duration * 0.7:
			var scratch_t = (beat_pos - beat_duration * 0.5) / (beat_duration * 0.2)
			var scratch = randf_range(-0.1, 0.1) * (1.0 - scratch_t)
			sample += scratch

		# Slight stereo: melody slightly left, bass center
		var s = tanh(sample * 1.18) * 0.84
		buffer.append(Vector2(s * 0.92, s))

	return _apply_reverb(buffer, 0.22, 0.12)


## Danger Music - Dark, urgent theme when player is about to die

func _start_danger_music() -> void:
	"""Generate and start looping danger/critical HP music — world-specific"""
	_music_playing = true
	var suffix = _get_current_world_suffix()
	if _try_play_from_manifest("danger_" + suffix):
		return
	if _try_play_from_manifest("danger"):
		return

	# Generate music buffer (8 bars at 160 BPM - urgent, dark)
	var sample_rate = 22050
	var bpm = 160.0
	var beats_per_bar = 4
	var bars = 8
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * beats_per_bar * bars

	_music_buffer = _generate_danger_music_buffer(sample_rate, total_duration, bpm)

	# Create looping audio stream
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = _music_buffer.size()

	var data = PackedByteArray()
	for frame in _music_buffer:
		var left = int(clamp(frame.x, -1.0, 1.0) * 32767)
		var right = int(clamp(frame.y, -1.0, 1.0) * 32767)
		data.append(left & 0xFF)
		data.append((left >> 8) & 0xFF)
		data.append(right & 0xFF)
		data.append((right >> 8) & 0xFF)

	if not _commit_wav_pcm(wav, data):
		_music_playing = false
		return
	_music_player.stream = wav
	_music_player.play()


func _generate_danger_music_buffer(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate dark, urgent danger theme - chromatic, dissonant, pulsing"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# Dark chromatic notes (E minor with chromatic tension)
	const NOTE_E2 = 82.41
	const NOTE_F2 = 87.31
	const NOTE_G2 = 98.0
	const NOTE_A2 = 110.0
	const NOTE_Bb2 = 116.54
	const NOTE_B2 = 123.47
	const NOTE_C3 = 130.81
	const NOTE_D3 = 146.83
	const NOTE_Eb3 = 155.56
	const NOTE_E3 = 164.81
	const NOTE_F3 = 174.61
	const NOTE_G3 = 196.0
	const NOTE_A3 = 220.0
	const NOTE_Bb3 = 233.08
	const NOTE_B3 = 246.94
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_Eb4 = 311.13
	const NOTE_E4 = 329.63
	const NOTE_F4 = 349.23
	const NOTE_G4 = 392.0

	# Melody - urgent, chromatic, anxious (128 sixteenths for 8 bars)
	var melody = [
		# Bar 1-2: Pulsing urgency
		NOTE_E4, 0, NOTE_E4, 0, NOTE_Eb4, 0, NOTE_E4, 0,
		NOTE_F4, 0, NOTE_E4, 0, NOTE_Eb4, 0, NOTE_D4, 0,
		NOTE_E4, 0, NOTE_E4, 0, NOTE_F4, 0, NOTE_E4, 0,
		NOTE_Eb4, NOTE_D4, NOTE_Eb4, NOTE_E4, NOTE_F4, NOTE_E4, NOTE_Eb4, NOTE_D4,
		# Bar 3-4: Rising tension
		NOTE_B3, 0, NOTE_C4, 0, NOTE_D4, 0, NOTE_Eb4, 0,
		NOTE_E4, 0, NOTE_F4, 0, NOTE_E4, NOTE_Eb4, NOTE_D4, 0,
		NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_Eb4, 0,
		NOTE_D4, NOTE_Eb4, NOTE_E4, NOTE_F4, NOTE_E4, NOTE_Eb4, NOTE_D4, NOTE_C4,
		# Bar 5-6: Dark descent
		NOTE_E4, NOTE_E4, NOTE_Eb4, NOTE_Eb4, NOTE_D4, NOTE_D4, NOTE_C4, 0,
		NOTE_B3, 0, NOTE_C4, 0, NOTE_D4, 0, NOTE_Eb4, 0,
		NOTE_E4, 0, NOTE_E4, 0, NOTE_E4, NOTE_F4, NOTE_E4, NOTE_Eb4,
		NOTE_D4, 0, NOTE_C4, 0, NOTE_B3, 0, NOTE_C4, NOTE_D4,
		# Bar 7-8: Climax pulse
		NOTE_E4, NOTE_E4, NOTE_E4, 0, NOTE_F4, NOTE_E4, NOTE_Eb4, 0,
		NOTE_E4, NOTE_E4, NOTE_E4, 0, NOTE_G4, NOTE_F4, NOTE_E4, 0,
		NOTE_E4, NOTE_Eb4, NOTE_D4, NOTE_Eb4, NOTE_E4, NOTE_F4, NOTE_E4, NOTE_Eb4,
		NOTE_D4, NOTE_C4, NOTE_B3, NOTE_C4, NOTE_D4, NOTE_Eb4, NOTE_E4, 0,
	]

	# Bass - ominous pedal tone with chromatic movement (32 quarters)
	var bass = [
		NOTE_E2, NOTE_E2, NOTE_E2, NOTE_F2,
		NOTE_E2, NOTE_E2, NOTE_Eb3, NOTE_D3,
		NOTE_E2, NOTE_E2, NOTE_G2, NOTE_A2,
		NOTE_Bb2, NOTE_A2, NOTE_G2, NOTE_E2,
		NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2,
		NOTE_F2, NOTE_E2, NOTE_D3, NOTE_C3,
		NOTE_E2, NOTE_E2, NOTE_E2, NOTE_F2,
		NOTE_G2, NOTE_A2, NOTE_B2, NOTE_E2,
	]

	var sixteenth_duration = beat_duration / 4.0
	var quarter_duration = beat_duration

	for i in range(samples):
		var t = float(i) / rate

		var sixteenth_idx = int(t / sixteenth_duration) % 128
		var quarter_idx = int(t / quarter_duration) % 32

		var t_in_sixteenth = fmod(t, sixteenth_duration) / sixteenth_duration
		var t_in_quarter = fmod(t, quarter_duration) / quarter_duration

		var sample_l = 0.0
		var sample_r = 0.0

		# --- MELODY: Harsh chromatic lead - panic and urgency ---
		var melody_freq = melody[sixteenth_idx]
		if melody_freq > 0:
			var note_t = t_in_sixteenth * sixteenth_duration
			var melody_env = _adsr(note_t, 0.003, 0.030, 0.70, sixteenth_duration * 0.80, sixteenth_duration)
			# Danger lead: detuned squares for dissonant urgency
			var mel = _square_wave(t * melody_freq) * 0.50
			mel += _square_wave(t * melody_freq * 1.008) * 0.28  # Chromatic beating
			mel += _pulse_wave(t * melody_freq, 0.30) * 0.20    # Narrow pulse for tension
			mel = tanh(mel * 1.4) * 0.8  # Light clip for edge
			mel *= melody_env * 0.22
			sample_l += mel * 0.88
			sample_r += mel * 0.88

		# --- BASS: Deep rumbling pedal, very heavy ---
		var bass_freq = bass[quarter_idx]
		var bass_env = 0.85 + 0.15 * sin(t_in_quarter * PI)
		var bass_val = _snes_bass(t, bass_freq * 0.5) * 0.32 * bass_env
		sample_l += bass_val
		sample_r += bass_val

		# --- DRUMS: Heartbeat kick on every beat, urgent hats + variation ---
		var beat_pos = fmod(t, beat_duration)
		var beat_in_bar_d = int(t / beat_duration) % 4
		var bar_in_loop_d = int(t / (beat_duration * 4)) % 8

		# Heavy heartbeat kick on every single beat
		if beat_pos < 0.10:
			var kick = _snes_kick(beat_pos, 0.095) * 0.75
			sample_l += kick
			sample_r += kick

		# Anxious 8th-note hi-hats (closed)
		var eighth_pos = fmod(t, beat_duration / 2.0)
		if eighth_pos < 0.020:
			var hat = _snes_hihat(eighth_pos, 0.018, false) * 0.65
			sample_l += hat * 0.80
			sample_r += hat * 1.0

		# 16th-note hi-hat accents between 8th notes (off-16ths) — adds urgency
		var sixteenth_pos_d = fmod(t, beat_duration / 4.0)
		var sixteenth_count_d = int(t / (beat_duration / 4.0)) % 4
		if sixteenth_count_d % 2 == 1 and sixteenth_pos_d < 0.015:
			var extra_hat_d = _snes_hihat(sixteenth_pos_d, 0.012, false) * 0.40
			sample_l += extra_hat_d * 0.72
			sample_r += extra_hat_d * 0.95

		# Tom fill on last beat of bar 4 and bar 8
		# beat_pos is time in seconds (0..beat_duration), sixteenth_pos_d is within a 16th
		if beat_in_bar_d == 3 and bar_in_loop_d % 4 == 3:
			var sub_idx_d = int(beat_pos / (beat_duration / 4.0)) % 4  # which 16th (0-3)
			var tom_pitches_d = [210.0, 155.0, 115.0, 80.0]
			if sixteenth_pos_d < 0.12:
				var tom_d = _snes_tom(sixteenth_pos_d, tom_pitches_d[sub_idx_d], 0.11) * 0.60
				sample_l += tom_d * 0.85
				sample_r += tom_d

		# Tension noise bed (swelling)
		var noise_level = 0.025 + 0.018 * sin(t * 1.8 * TAU)
		var noise = randf_range(-noise_level, noise_level)
		sample_l += noise
		sample_r += noise * 0.85

		# Hard clip for urgency
		sample_l = clamp(tanh(sample_l * 1.4) * 0.92, -0.96, 0.96)
		sample_r = clamp(tanh(sample_r * 1.4) * 0.92, -0.96, 0.96)
		buffer.append(Vector2(sample_l, sample_r))

	# Short reverb only - danger should feel dry and close
	return _apply_reverb(buffer, 0.15, 0.10)


## Wave generators for music

func _square_wave(phase: float) -> float:
	"""Generate square wave (classic 8-bit sound)"""
	return 1.0 if fmod(phase, 1.0) < 0.5 else -1.0


func _triangle_wave(phase: float) -> float:
	"""Generate triangle wave (softer 8-bit sound)"""
	var p = fmod(phase, 1.0)
	return 4.0 * abs(p - 0.5) - 1.0


func _pulse_wave(phase: float, duty: float = 0.25) -> float:
	"""Generate pulse wave with variable duty cycle (softer than square)"""
	return 1.0 if fmod(phase, 1.0) < duty else -1.0


func _soft_square(phase: float) -> float:
	"""Square wave with rounded edges (less harsh)"""
	var p = fmod(phase, 1.0)
	# Use tanh to round the edges
	return tanh(sin(p * TAU) * 3.0)


func _sine_wave(phase: float) -> float:
	"""Pure sine wave (smoothest, least harsh)"""
	return sin(fmod(phase, 1.0) * TAU)


## ============================================================================
## SNES-QUALITY SYNTHESIS HELPERS
## These upgrade the sound from "Atari potato" to "Super Nintendo warmth"
## ============================================================================

func _adsr(t: float, attack: float, decay: float, sustain: float, release_start: float, release_end: float) -> float:
	"""Full ADSR envelope.
	   attack: time in seconds to reach peak
	   decay: time in seconds from peak to sustain level
	   sustain: level (0-1) held during sustain phase
	   release_start: time in seconds when release begins
	   release_end: time in seconds when sound fully fades"""
	if t < 0.0:
		return 0.0
	elif t < attack:
		return t / attack
	elif t < attack + decay:
		var d = (t - attack) / decay
		return 1.0 - d * (1.0 - sustain)
	elif t < release_start:
		return sustain
	elif t < release_end:
		var r = (t - release_start) / (release_end - release_start)
		return sustain * (1.0 - r)
	else:
		return 0.0


func _vibrato_freq(base_freq: float, t: float, rate: float = 5.5, depth: float = 0.001, delay: float = 0.30) -> float:
	"""Vibrato disabled. Returns base_freq unchanged."""
	return base_freq


func _chorus_voice(t: float, freq: float, detune_cents: float, wave_type: String = "triangle") -> float:
	"""Single detuned oscillator voice for chorus layering.
	   detune_cents: cents of pitch offset (100 cents = 1 semitone)
	   Layer multiple calls with opposite detune signs for warmth."""
	var detuned_freq = freq * pow(2.0, detune_cents / 1200.0)
	match wave_type:
		"square":
			return _square_wave(t * detuned_freq)
		"pulse25":
			return _pulse_wave(t * detuned_freq, 0.25)
		"soft_square":
			return _soft_square(t * detuned_freq)
		"sine":
			return sin(t * detuned_freq * TAU)
		_:  # triangle
			return _triangle_wave(t * detuned_freq)


func _snes_lead(t: float, freq: float, vibrato_delay: float = 0.40) -> float:
	"""Classic SNES lead tone: pulse wave + detuned copy. Vibrato removed."""
	# Primary: 25% pulse wave (SNES-like nasal lead)
	var voice1 = _pulse_wave(t * freq, 0.25) * 0.5
	# Secondary: slightly detuned pulse for chorus warmth (3 cents)
	var voice2 = _pulse_wave(t * freq * pow(2.0, 3.0 / 1200.0), 0.25) * 0.25
	# Tertiary: triangle octave up for shimmer
	var voice3 = _triangle_wave(t * freq * 2.0) * 0.15
	return voice1 + voice2 + voice3


func _snes_bass(t: float, freq: float) -> float:
	"""SNES-style punchy bass: triangle overdrive + sub doubling.
	   Triangle clipped softly = warm overdrive without harshness."""
	var tri = _triangle_wave(t * freq)
	# Soft overdrive: tanh for warm saturation
	var driven = tanh(tri * 2.2) * 0.6
	# Sub octave reinforcement
	var sub = sin(t * freq * 0.5 * TAU) * 0.35
	return driven + sub


func _snes_kick(beat_pos: float, duration: float = 0.08) -> float:
	"""Proper SNES-style kick: pitch-sweeping sine (200Hz→40Hz) + noise burst.
	   This is the 'thwump' sound, not a buzzy low sine."""
	if beat_pos >= duration:
		return 0.0
	var t = beat_pos / duration
	var env = pow(1.0 - t, 1.5)
	# Pitch exponentially sweeps from high to low
	var pitch = 180.0 * pow(0.15, t) + 35.0
	var tone = sin(beat_pos * pitch * TAU) * env * 0.7
	# Short noise burst at attack for punch
	var noise_env = max(0.0, 1.0 - beat_pos * 25.0)
	var noise = randf_range(-0.3, 0.3) * noise_env
	return tone + noise


func _snes_snare(beat_pos: float, duration: float = 0.09) -> float:
	"""SNES-style snare: bandpass-ish noise + mid-frequency tone body.
	   Mix of white noise + 180-220Hz sine for body."""
	if beat_pos >= duration:
		return 0.0
	var t = beat_pos / duration
	var env = pow(1.0 - t, 1.2)
	# Noise component (the 'crack')
	var noise = randf_range(-0.6, 0.6) * env * 0.55
	# Tonal body (the 'snare wire ring')
	var body = sin(beat_pos * 195.0 * TAU) * env * 0.25
	var ring = sin(beat_pos * 380.0 * TAU) * env * 0.12
	return noise + body + ring


func _snes_hihat(hat_pos: float, duration: float = 0.018, is_open: bool = false) -> float:
	"""Very short high-frequency noise burst for hi-hat."""
	var dur = 0.045 if is_open else duration
	if hat_pos >= dur:
		return 0.0
	var env = pow(1.0 - hat_pos / dur, 3.0)
	return randf_range(-0.18, 0.18) * env


func _snes_tom(beat_pos: float, pitch_hz: float = 150.0, duration: float = 0.10) -> float:
	"""SNES-style tom: pitch-sweeping sine (like kick but higher pitched, shorter).
	   pitch_hz: starting pitch (150=hi-tom, 100=mid-tom, 70=lo-tom)"""
	if beat_pos >= duration:
		return 0.0
	var t = beat_pos / duration
	var env = pow(1.0 - t, 1.2)
	# Pitch sweeps from pitch_hz down by about 60%
	var pitch = pitch_hz * pow(0.40, t)
	var tone = sin(beat_pos * pitch * TAU) * env * 0.65
	# Light noise attack for initial transient
	var noise_env = max(0.0, 1.0 - beat_pos * 30.0)
	var noise = randf_range(-0.2, 0.2) * noise_env
	return tone + noise


func _snes_crash(crash_pos: float, duration: float = 0.20) -> float:
	"""SNES-style crash cymbal: white noise burst with longer decay."""
	if crash_pos >= duration:
		return 0.0
	var env = pow(1.0 - crash_pos / duration, 1.8)
	# High-frequency noise with slight metallic shimmer
	var noise = randf_range(-0.25, 0.25) * env
	var shimmer = sin(crash_pos * 3800.0 * TAU) * env * 0.06
	var shimmer2 = sin(crash_pos * 5700.0 * TAU) * env * 0.03
	return noise + shimmer + shimmer2


func _apply_reverb(buffer: PackedVector2Array, room_size: float = 0.3, wet: float = 0.18, sample_rate: int = 22050) -> PackedVector2Array:
	"""Simple Schroeder-style reverb simulation via multiple delay taps.
	   Runs as a post-process on a completed buffer.
	   room_size: 0-1 (0=tight, 1=huge hall)
	   wet: 0-1 mix of reverb signal (0.12-0.25 is natural)
	   sample_rate: the rate the buffer was generated at (default 22050)"""
	var size = buffer.size()
	if size == 0:
		return buffer

	# Delay tap times in samples - prime-ish multiples for good diffusion
	# Uses actual sample_rate so delays stay correct at 16000 or 22050 Hz
	var base_rate = sample_rate
	var delays = [
		int(base_rate * 0.029 * (0.5 + room_size * 0.5)),  # ~29ms early reflection
		int(base_rate * 0.043 * (0.5 + room_size * 0.5)),  # ~43ms
		int(base_rate * 0.067 * (0.5 + room_size * 0.5)),  # ~67ms
		int(base_rate * 0.101 * (0.5 + room_size * 0.5)),  # ~101ms
	]
	var gains = [0.5, 0.35, 0.25, 0.15]

	# Allpass comb filters (feedback delays) for diffusion
	var comb_delays = [
		int(base_rate * 0.0297 * (0.6 + room_size * 0.4)),
		int(base_rate * 0.0371 * (0.6 + room_size * 0.4)),
	]
	var comb_gain = 0.55 + room_size * 0.15

	# Build reverb tail into a separate buffer
	var rev = PackedVector2Array()
	rev.resize(size)

	# Early reflections (delay taps)
	for tap_i in range(delays.size()):
		var d = delays[tap_i]
		var g = gains[tap_i] * wet
		for s in range(size):
			var src = s - d
			if src >= 0:
				var v = buffer[src]
				var cur = rev[s]
				# Swap channels slightly for stereo diffusion
				rev[s] = Vector2(cur.x + v.x * g, cur.y + v.y * g * 0.92)

	# Simple feedback comb for tail decay
	for ci in range(comb_delays.size()):
		var d = comb_delays[ci]
		var g = comb_gain * wet * 0.4
		var prev_l = 0.0
		var prev_r = 0.0
		for s in range(size):
			var src = s - d
			if src >= 0:
				prev_l = rev[src].x
				prev_r = rev[src].y
			var cur = rev[s]
			rev[s] = Vector2(cur.x + prev_l * g, cur.y + prev_r * g)

	# Mix dry + reverb, apply final limiting
	var out = PackedVector2Array()
	out.resize(size)
	for s in range(size):
		var dry = buffer[s]
		var r = rev[s]
		var l_out = clamp(dry.x + r.x, -0.98, 0.98)
		var r_out = clamp(dry.y + r.y, -0.98, 0.98)
		out[s] = Vector2(l_out, r_out)

	return out


func _stereo_spread(sample_l: float, sample_r: float, pan: float) -> Vector2:
	"""Pan a stereo signal. pan: -1.0 (full left) to +1.0 (full right).
	   Uses constant-power panning law."""
	var angle = (pan + 1.0) * 0.25 * PI  # 0 to PI/2
	return Vector2(sample_l * cos(angle), sample_r * sin(angle))


## Volume control

func set_music_volume(normalized: float) -> void:
	"""Set music volume (0.0 to 1.0).

	Slider applies attenuation BELOW MUSIC_VOLUME_CEILING_DB (-10.0 dB):
	  - slider 1.00 → -10 dB (ceiling — battle SFX still punches through)
	  - slider 0.50 → -16 dB (-6 dB attenuation from ceiling)
	  - slider 0.10 → -30 dB (-20 dB attenuation)

	These were -6/-12/-26 until 2026-08-05: correct for a -6 dB ceiling, and
	the ceiling had since moved to -10 with the prose left behind. Derive them
	from MUSIC_VOLUME_CEILING_DB if you change it — they are that constant plus
	linear_to_db(slider), not independent facts.

	The ceiling is also why a track's file true-peak is NOT its output peak:
	at +2.9 dBTP, title.ogg plays at -7.1 dBFS. Reading a file's dBTP as the
	playback level says the library clips when it has ~7 dB of headroom.

	Safe to call before _ready() — the base db is latched into
	_music_base_db and applied when _setup_audio_players creates
	the AudioStreamPlayer nodes."""
	var attenuation = linear_to_db(clamp(normalized, 0.0, 1.0)) if normalized > 0.01 else -80.0
	var db = MUSIC_VOLUME_CEILING_DB + attenuation if normalized > 0.01 else -80.0
	_music_base_db = db
	_kill_fade_in()  # the slider wins; a ramp in flight would land on the OLD level
	if _music_player:
		_music_player.volume_db = db
	## ⛔ AND PUT BACK THE ENVELOPE THE LINE ABOVE JUST FLATTENED. The danger cue sits +3 dB over the
	## base; writing the base straight onto the player erased that while leaving the PITCH at 1.15,
	## and set_danger_intensity's 0.05 deadband means a party that STAYS critical never rewrites it.
	## The trigger is the cue itself — danger is audibly louder, so reaching for the slider is exactly
	## what removes the loudness being reacted to. Same clean slate reset_danger already documents for
	## corruption; corruption last, matching that function's precedence rather than inventing one.
	if _danger_intensity > 0.0:
		_apply_danger_intensity(_danger_intensity)
	if _corruption_intensity > 0.0:
		_apply_corruption_intensity(_corruption_intensity)
	# ambient (weather / room tone) sits a fixed offset below music — keep it tracking the slider (cowir-sfx msg 2218)
	if _ambient_player:
		_ambient_player.volume_db = db + AMBIENT_OFFSET_DB + _ambient_trim_db
	if _soundscape:
		_soundscape.refresh_levels()


## Voice Volume (0.0 to 1.0): attenuates the Voice bus, so the battle pack, recorded dialogue and live lines move
## together and keep their per-line gain_db mix. Zero mutes it. Same shape as set_sfx_volume's bus write; no tween.
func set_voice_volume(normalized: float) -> void:
	_ensure_voice_bus()
	var idx := AudioServer.get_bus_index(VOICE_BUS)
	if idx == -1:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(clamp(normalized, 0.0, 1.0)) if normalized > 0.01 else -80.0)
	AudioServer.set_bus_mute(idx, normalized <= 0.01)


func set_sfx_volume(normalized: float) -> void:
	"""Set SFX volume (0.0 to 1.0) — applies to UI, battle, and ability players.

	Each channel's slider value scales attenuation FROM its design-intent
	base level (defined by SFX_*_BASE_DB constants). At slider=1.0 each
	channel sits at its base; below 1.0 the slider attenuates uniformly.
	This preserves the per-channel mix (UI quietest, battle loudest)
	instead of unifying everything to a single db value.

	Bug fix (2026-05-02): pre-fix, slider=1.0 forced all three channels
	to 0 dB, which drowned music (because music ceiling is -10 dB) and
	flattened the intended channel hierarchy. Now slider=1.0 reproduces
	the design-time mix exactly.

	Safe to call before _ready(): writes to nil players are a no-op."""
	var atten_db = linear_to_db(clamp(normalized, 0.0, 1.0)) if normalized > 0.01 else -80.0
	# 2026-07-28: attenuate the BUS, not an enumerated list of players. Players keep their
	# design-intent base level so the per-channel mix is preserved exactly as before, but the
	# slider now also reaches every player any OTHER file creates on this bus — which is what
	# BattleTransition's sting and CutsceneDialogue's voice blip were escaping.
	_ensure_sfx_bus()
	var sfx_idx := AudioServer.get_bus_index(SFX_BUS)
	if sfx_idx != -1:
		AudioServer.set_bus_volume_db(sfx_idx, atten_db)
		AudioServer.set_bus_mute(sfx_idx, normalized <= 0.01)
	# Base levels are set once at construction; re-assert defensively in case a caller
	# mutated them, but do NOT fold the slider in again or it attenuates twice.
	## ⛔ AND NEVER OVER A CUE THAT IS STILL SOUNDING — the write lands on a live stream. Measured
	## 2026-09-18: corruption_ap_flicker playing at -12.00 jumped to -6.00 mid-cue the moment the
	## slider moved, a 6 dB step on the sound the player is listening to. set_music_volume documents
	## the same hazard one function up and repairs it by putting the envelope back; the SFX side has
	## no envelope to restore, so it declines to flatten instead. A resting player still gets the
	## defensive re-assert, which is the only state it was ever for.
	if _ui_player and not _ui_player.playing:
		_ui_player.volume_db = SFX_UI_BASE_DB
	if _battle_player and not _battle_player.playing:
		_battle_player.volume_db = SFX_BATTLE_BASE_DB
	if _ability_player and not _ability_player.playing:
		_ability_player.volume_db = SFX_ABILITY_BASE_DB


func _warm_wave(phase: float) -> float:
	"""Warm analog-style wave (sine + slight harmonics)"""
	var p = fmod(phase, 1.0)
	return sin(p * TAU) * 0.7 + sin(p * TAU * 2) * 0.2 + sin(p * TAU * 3) * 0.1


## Monster-Specific Battle Music

# Monster music parameters - each monster has unique feel
# 24 bars = 3 sections of 8 bars each (A-B-C structure, fast generation)
const MONSTER_MUSIC_PARAMS = {
	"slime": {
		"bpm": 128, "bars": 24, "key": "C_major",
		"style": "bouncy", "bass_style": "bounce"
	},
	"bat": {
		"bpm": 170, "bars": 24, "key": "D_minor",
		"style": "frantic", "bass_style": "fast"
	},
	"mushroom": {
		"bpm": 90, "bars": 24, "key": "E_minor",
		"style": "creepy", "bass_style": "drone"
	},
	"imp": {
		"bpm": 160, "bars": 24, "key": "F_minor",
		"style": "chaotic", "bass_style": "chromatic"
	},
	"goblin": {
		"bpm": 158, "bars": 24, "key": "A_minor",
		"style": "frantic", "bass_style": "staccato"
	},
	"skeleton": {
		"bpm": 120, "bars": 24, "key": "B_minor",
		"style": "spooky", "bass_style": "staccato"
	},
	"wolf": {
		"bpm": 150, "bars": 24, "key": "E_minor",
		"style": "tense", "bass_style": "prowl"
	},
	"ghost": {
		"bpm": 100, "bars": 24, "key": "G_minor",
		"style": "ethereal", "bass_style": "floating"
	},
	"snake": {
		"bpm": 135, "bars": 24, "key": "C_minor",
		"style": "slither", "bass_style": "serpent"
	}
}

func _start_monster_music(monster_type: String) -> void:
	"""Procedurally generate a monster-specific battle theme.
	The authored OGG, when there is one, is played by _try_play_from_manifest BEFORE this
	function is reached — so arriving here means the manifest had no usable bed for the key."""
	_music_playing = true

	## The blind OGG probe that used to sit here is gone. Every route into this function is a
	## play_music match arm, so _try_play_from_manifest("battle_<type>") has ALREADY run for the
	## same key -- reaching here means that load failed, and re-probing the same path cannot help.
	## ⛔ IT WAS NOT DELETED BECAUSE ResourceLoader.exists() IS BROKEN -- that claim was measured
	## FALSE hours after I wrote this line (see music_is_available). The probe is dead on its own
	## terms: the manifest already answered for the same key.
	## test_every_monster_theme_is_named_by_the_manifest pins that the types reaching here are
	## manifest-covered, so nothing is lost by deleting it.

	# Check proc-gen cache
	if _music_cache.has(monster_type):
		_music_player.stream = _music_cache[monster_type]
		_music_player.play()
		return

	# Generate and cache if no OGG and not cached
	var wav = _generate_and_cache_music(monster_type)
	if wav == null:
		_music_playing = false
		return
	_music_player.stream = wav
	_music_player.play()


func _generate_and_cache_music(monster_type: String) -> AudioStreamWAV:
	"""Generate music for a monster type and cache it"""
	var params = MONSTER_MUSIC_PARAMS.get(monster_type, MONSTER_MUSIC_PARAMS["slime"])
	var sample_rate = 16000  # Lower rate = faster generation, fine for 8-bit style
	var bpm = float(params["bpm"])
	var bars = params["bars"]
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	var buffer = _generate_monster_music_buffer(sample_rate, total_duration, bpm, monster_type)

	# Create looping audio stream
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = buffer.size()

	var data = PackedByteArray()
	for frame in buffer:
		var left = int(clamp(frame.x, -1.0, 1.0) * 32767)
		var right = int(clamp(frame.y, -1.0, 1.0) * 32767)
		data.append(left & 0xFF)
		data.append((left >> 8) & 0xFF)
		data.append(right & 0xFF)
		data.append((right >> 8) & 0xFF)

	if not _commit_wav_pcm(wav, data):
		return null
	_music_cache[monster_type] = wav
	return wav


func _generate_monster_music_buffer(rate: int, duration: float, bpm: float, monster_type: String) -> PackedVector2Array:
	"""Generate battle music with monster-specific character - now with counter-melody and dynamics"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm
	var params = MONSTER_MUSIC_PARAMS.get(monster_type, MONSTER_MUSIC_PARAMS["slime"])

	# Get melody, counter-melody, and bass based on monster type
	var melody = _get_monster_melody(monster_type)
	var counter = _get_monster_counter_melody(monster_type)
	var bass_notes = _get_monster_bass(monster_type)
	var total_bars = params["bars"]

	for i in range(samples):
		var t = float(i) / rate
		var beat_pos = fmod(t / beat_duration, 4.0)
		var bar = int(t / (beat_duration * 4)) % total_bars
		var section = bar / 8  # Which 8-bar section (0-5)
		var sample_l = 0.0
		var sample_r = 0.0

		# Dynamic volume based on section (build and release)
		var section_dynamics = [0.85, 0.9, 1.0, 0.95, 1.0, 0.9]
		var dyn = section_dynamics[section % 6] if section < 6 else 0.9

		# --- MELODY: SNES-quality lead with vibrato + detuned chorus ---
		var melody_idx = (bar * 16 + int(beat_pos * 4)) % melody.size()
		var melody_note = melody[melody_idx]
		if melody_note > 0:
			var note_phase = fmod(t * melody_note, 1.0)
			var base_wave = _get_monster_wave(note_phase, params["style"])
			# Add detuned second voice for chorus warmth
			var detune_phase = fmod(t * melody_note * pow(2.0, 6.0 / 1200.0), 1.0)
			var detune_wave = _get_monster_wave(detune_phase, params["style"])
			# Add subtle vibrato on lead voice
			var vib_freq = melody_note * (1.0 + sin(t * 5.2 * TAU) * 0.002 * clamp((t - 0.30) * 10.0, 0.0, 1.0))
			var vib_wave = sin(t * vib_freq * TAU) * 0.12  # Sine shimmer
			var env = _get_monster_envelope(beat_pos, params["style"])
			var mel_vol = (base_wave * 0.65 + detune_wave * 0.25 + vib_wave) * 0.26 * env * dyn
			# Pan melody left
			sample_l += mel_vol * 0.92
			sample_r += mel_vol * 0.72

		# --- COUNTER-MELODY: Harmonizing voice, panned right ---
		if section >= 1 and counter.size() > 0:
			var counter_idx = (bar * 8 + int(beat_pos * 2)) % counter.size()
			var counter_note = counter[counter_idx]
			if counter_note > 0:
				var counter_phase = fmod(t * counter_note, 1.0)
				var counter_wave = _triangle_wave(counter_phase)
				# Slight vibrato on counter-melody too
				counter_wave += sin(t * counter_note * (1.0 + sin(t * 5.0 * TAU) * 0.002 * clamp((t - 0.30) * 10.0, 0.0, 1.0)) * TAU) * 0.15
				var counter_env = 0.7 + 0.3 * (1.0 - fmod(beat_pos * 2, 1.0))
				var counter_vol = counter_wave * 0.14 * counter_env * (dyn * 0.8)
				# Pan counter-melody right
				sample_l += counter_vol * 0.55
				sample_r += counter_vol * 1.0

		# --- BASS: SNES-quality overdrive bass ---
		var bass_idx = (bar * 4 + int(beat_pos)) % bass_notes.size()
		var bass_note = bass_notes[bass_idx]
		if bass_note > 0:
			var bass_freq = bass_note
			if section >= 3 and int(beat_pos) == 0 and bar % 4 == 0:
				bass_freq *= 2.0  # Octave up on downbeat every 4 bars
			var bass_env = _get_bass_envelope(beat_pos, params["bass_style"])
			var bass_val = _snes_bass(t, bass_freq) * 0.20 * bass_env * dyn
			sample_l += bass_val
			sample_r += bass_val

		# --- DRUMS: SNES kick/snare with crash and tom fills ---
		var drum_raw = _get_monster_drums(beat_pos, t, params["style"])
		var drum_vol = 0.90 * dyn  # Scale applied inside _get_monster_drums already
		if bar % 8 == 7 and beat_pos >= 3.0:
			drum_vol *= 1.25  # Louder fill
		# Drums center with slight right bias for snare crack
		sample_l += drum_raw * drum_vol * 0.88
		sample_r += drum_raw * drum_vol * 0.95

		# Crash cymbal on bar 1 of each 8-bar section
		if bar % 8 == 0 and beat_pos < 0.18:
			# Convert fractional beat to time: crash_pos = fraction within first beat * beat_duration
			var crash_t_m = beat_pos * beat_duration
			var crash_m = _snes_crash(crash_t_m, 0.18) * 0.45 * dyn
			sample_l += crash_m * 0.80
			sample_r += crash_m

		# Tom fill descending on the last beat of every 4th bar
		var beat_in_bar_m = int(beat_pos)
		if bar % 4 == 3 and beat_in_bar_m == 3:
			# sub_beat_m: fraction within beat 4 (0.0 to 1.0)
			var sub_beat_m = beat_pos - 3.0  # 0.0 to 1.0
			var sub_idx_m = int(sub_beat_m * 4.0) % 4  # which 16th note (0-3)
			var sub_16th_pos = fmod(sub_beat_m * 4.0, 1.0)  # position within 16th note
			var tom_pitches_m = [160.0, 120.0, 90.0, 65.0]
			# Hit at the start of each 16th note within the tom fill
			if sub_16th_pos < 0.15:
				var tom_time = sub_16th_pos * beat_duration * 0.25  # time within 16th note
				var tom_m = _snes_tom(tom_time, tom_pitches_m[sub_idx_m], 0.09) * 0.50 * dyn
				sample_l += tom_m * 0.85
				sample_r += tom_m * 0.95

		# Warm tanh soft clip
		sample_l = tanh(sample_l * 1.12) * 0.88
		sample_r = tanh(sample_r * 1.12) * 0.88
		buffer.append(Vector2(sample_l, sample_r))

	# Reverb scaled by style - sparse styles get more, frantic less
	var reverb_amount = 0.13
	match params["style"]:
		"ethereal": reverb_amount = 0.22
		"creepy": reverb_amount = 0.20
		"spooky": reverb_amount = 0.18
		"tribal": reverb_amount = 0.10
		"frantic": reverb_amount = 0.08
	return _apply_reverb(buffer, 0.25, reverb_amount, rate)


func _get_monster_wave(phase: float, style: String) -> float:
	"""Get waveform based on monster style - using softer tones"""
	match style:
		"bouncy":
			# Warm, rounded sound for slimes
			return _warm_wave(phase) * 0.7 + _triangle_wave(phase) * 0.3
		"frantic":
			# Fast but not harsh - pulse wave with harmonics
			return _soft_square(phase) * 0.6 + _sine_wave(phase * 2) * 0.3 + _triangle_wave(phase) * 0.1
		"chaotic":
			# Unpredictable but still musical
			return _pulse_wave(phase, 0.35) * 0.5 + _warm_wave(phase) * 0.4 + _triangle_wave(phase * 1.5) * 0.1
		"creepy":
			# Unsettling but smooth
			return _sine_wave(phase) * 0.6 + _triangle_wave(phase * 1.5) * 0.3 + _pulse_wave(phase * 0.5, 0.2) * 0.1
		"spooky":
			# Hollow, ghostly tone
			return _triangle_wave(phase) * 0.5 + _sine_wave(phase) * 0.4 + _pulse_wave(phase * 2, 0.15) * 0.1
		"ethereal":
			# Pure, floating - mostly sine
			return _sine_wave(phase) * 0.7 + _sine_wave(phase * 1.5) * 0.2 + _triangle_wave(phase * 0.5) * 0.1
		"tribal":
			# Punchy but warm
			return _warm_wave(phase) * 0.5 + _soft_square(phase) * 0.3 + _triangle_wave(phase) * 0.2
		"tense":
			# Driving but not piercing
			return _soft_square(phase) * 0.5 + _triangle_wave(phase) * 0.3 + _sine_wave(phase * 2) * 0.2
		"slither":
			# Wavering, serpentine
			var bend = sin(phase * TAU * 0.5) * 0.15
			return _warm_wave(phase + bend) * 0.6 + _sine_wave(phase * 1.5 + bend) * 0.4
		_:
			return _warm_wave(phase)


func _get_monster_envelope(beat_pos: float, style: String) -> float:
	"""Get amplitude envelope based on monster style"""
	var sub_beat = fmod(beat_pos * 4, 1.0)
	match style:
		"bouncy":
			return 1.0 - sub_beat * 0.5  # Quick decay, bouncy feel
		"frantic", "chaotic":
			return 0.7 + randf() * 0.3  # Erratic
		"creepy":
			return 0.5 + sin(beat_pos * TAU) * 0.3  # Wavering
		"spooky":
			return 1.0 - sub_beat * 0.7  # Staccato
		"ethereal":
			return 0.6 + sin(beat_pos * TAU * 0.5) * 0.3  # Floating
		"tribal":
			return 1.0 if sub_beat < 0.3 else 0.4  # Punchy
		"tense":
			return 0.8 - sub_beat * 0.3
		"slither":
			return 0.7 + sin(beat_pos * TAU * 2) * 0.2  # Undulating
		_:
			return 1.0 - sub_beat * 0.5


func _get_bass_envelope(beat_pos: float, bass_style: String) -> float:
	"""Get bass envelope based on style"""
	var sub_beat = fmod(beat_pos, 1.0)
	match bass_style:
		"bounce":
			return 1.0 if sub_beat < 0.25 else 0.3  # Short punchy
		"fast":
			return 0.8 - sub_beat * 0.4
		"drone":
			return 0.6 + sin(beat_pos * TAU * 0.25) * 0.2  # Sustained
		"chromatic":
			return 0.7 + randf() * 0.2
		"drums":
			return 1.0 if sub_beat < 0.15 else 0.2  # Very punchy
		"staccato":
			return 1.0 if sub_beat < 0.1 else 0.0  # Bone rattles
		"prowl":
			return 0.5 + (1.0 - sub_beat) * 0.4  # Stalking
		"floating":
			return 0.4 + sin(beat_pos * TAU) * 0.2  # Ethereal bass
		"serpent":
			return 0.6 - sub_beat * 0.2 + sin(sub_beat * TAU * 3) * 0.1
		_:
			return 1.0 - sub_beat * 0.5


func _get_monster_drums(beat_pos: float, t: float, style: String) -> float:
	"""Get drum pattern based on monster style - rich, varied patterns"""
	var sub_beat = fmod(beat_pos, 1.0)
	var beat_num = int(beat_pos)
	var bar_beat = beat_num % 4  # Which beat in the 4-beat bar
	var sample = 0.0

	# Helper for kick drum with pitch sweep
	var kick_time = sub_beat
	var kick_pitch = 150.0 * pow(0.3, kick_time * 20)  # Pitch drops quickly
	var kick_env = pow(max(0, 1.0 - kick_time * 15), 2)

	# Helper for snare
	var snare_time = sub_beat
	var snare_env = pow(max(0, 1.0 - snare_time * 12), 1.5)

	# Helper for hi-hat (16th note position)
	var sixteenth = fmod(beat_pos * 4, 1.0)
	var hat_env = pow(max(0, 1.0 - sixteenth * 25), 3)

	match style:
		"bouncy":
			# Funky slime groove - kick on 1 and the "and" of 2, snare on 2 and 4
			var kick_hits = [0, 1.5]  # Beat 1 and "and" of 2
			for hit in kick_hits:
				if abs(beat_pos - int(beat_pos / 4) * 4 - hit) < 0.08:
					sample += sin(kick_time * kick_pitch * TAU) * kick_env * 0.7
					sample += sin(kick_time * kick_pitch * 0.5 * TAU) * kick_env * 0.4  # Sub
			# Snare on 2 and 4
			if bar_beat in [1, 3] and sub_beat < 0.1:
				sample += randf_range(-0.5, 0.5) * snare_env
				sample += sin(snare_time * 200 * TAU) * snare_env * 0.3
			# Bouncy hi-hats - accented on off-beats
			if sixteenth < 0.08:
				var hat_accent = 0.3 if int(beat_pos * 4) % 2 == 1 else 0.15
				sample += randf_range(-hat_accent, hat_accent) * hat_env

		"frantic":
			# Breakbeat-style for bats - fast, syncopated
			# Kick on 1, ghost kick on "e" of 2, kick on 3
			var kick_pattern = [0.0, 1.25, 2.0, 3.5]
			for hit in kick_pattern:
				if abs(fmod(beat_pos, 4.0) - hit) < 0.06:
					sample += sin(kick_time * kick_pitch * TAU) * kick_env * 0.8
					sample += sin(kick_time * kick_pitch * 0.5 * TAU) * kick_env * 0.3
			# Snare on 2 and 4 with ghost notes
			if bar_beat in [1, 3] and sub_beat < 0.08:
				sample += randf_range(-0.6, 0.6) * snare_env
				sample += sin(snare_time * 180 * TAU) * snare_env * 0.25
			# Ghost snare on "a" of 1 and 3
			if bar_beat in [0, 2] and sub_beat > 0.7 and sub_beat < 0.85:
				sample += randf_range(-0.2, 0.2) * pow(1.0 - (sub_beat - 0.7) * 7, 2)
			# 16th note hi-hats with accents
			if sixteenth < 0.05:
				var accent = 0.4 if int(beat_pos * 4) % 4 == 0 else 0.2
				sample += randf_range(-accent, accent) * hat_env

		"creepy":
			# Sparse, unsettling mushroom beat - irregular timing
			# Deep kick only on beat 1
			if bar_beat == 0 and sub_beat < 0.12:
				sample += sin(kick_time * kick_pitch * 0.8 * TAU) * kick_env * 0.6
				sample += sin(kick_time * 40 * TAU) * kick_env * 0.5  # Very low sub
			# Weird off-beat hit on the "and" of 3
			if abs(fmod(beat_pos, 4.0) - 2.5) < 0.08:
				sample += randf_range(-0.3, 0.3) * snare_env * 0.7
			# Ambient crackle
			sample += randf_range(-0.03, 0.03) * (0.5 + sin(t * 0.3) * 0.5)
			# Occasional shaker on 8ths
			if fmod(beat_pos * 2, 1.0) < 0.04 and randf() < 0.6:
				sample += randf_range(-0.12, 0.12) * pow(1.0 - fmod(beat_pos * 2, 1.0) * 25, 2)

		"chaotic":
			# Imp chaos - semi-random but groovy
			# Base kick on 1 and 3
			if bar_beat in [0, 2] and sub_beat < 0.07:
				sample += sin(kick_time * kick_pitch * TAU) * kick_env * 0.75
				sample += sin(kick_time * kick_pitch * 0.5 * TAU) * kick_env * 0.35
			# Random extra kicks
			if randf() < 0.08 and sub_beat < 0.05:
				sample += sin(kick_time * kick_pitch * TAU) * kick_env * 0.4
			# Snare on 2 and 4 with random flams
			if bar_beat in [1, 3] and sub_beat < 0.09:
				sample += randf_range(-0.55, 0.55) * snare_env
			# Random percussion hits
			if randf() < 0.12:
				sample += randf_range(-0.25, 0.25) * hat_env
			# Chaotic hi-hats
			if sixteenth < 0.06:
				sample += randf_range(-0.25, 0.25) * hat_env * (0.5 + randf() * 0.5)

		"tribal":
			# Heavy goblin war drums - four-on-floor with toms
			# Kick every beat with extra punch
			if sub_beat < 0.08:
				sample += sin(kick_time * kick_pitch * TAU) * kick_env * 0.9
				sample += sin(kick_time * kick_pitch * 0.5 * TAU) * kick_env * 0.5
				sample += sin(kick_time * 60 * TAU) * kick_env * 0.4  # Sub boom
			# Heavy snare on 2 and 4
			if bar_beat in [1, 3] and sub_beat < 0.1:
				sample += randf_range(-0.7, 0.7) * snare_env
				sample += sin(snare_time * 170 * TAU) * snare_env * 0.35
			# Tom fills - descending on beat 4
			if bar_beat == 3:
				var tom_freqs = [200.0, 150.0, 120.0, 90.0]
				var tom_idx = int(sub_beat * 4) % 4
				if fmod(sub_beat * 4, 1.0) < 0.15:
					var tom_t = fmod(sub_beat * 4, 1.0)
					var tom_env = pow(1.0 - tom_t * 7, 2)
					sample += sin(tom_t * tom_freqs[tom_idx] * TAU) * tom_env * 0.5
			# 8th note shaker
			if fmod(beat_pos * 2, 1.0) < 0.04:
				sample += randf_range(-0.2, 0.2) * pow(1.0 - fmod(beat_pos * 2, 1.0) * 25, 2)

		"spooky":
			# Skeleton bone rattles - sparse with rattling fills
			# Hollow kick on 1 and 3
			if bar_beat in [0, 2] and sub_beat < 0.06:
				sample += sin(kick_time * 100 * TAU) * kick_env * 0.5
				sample += sin(kick_time * 50 * TAU) * kick_env * 0.3
			# Rim shot on 2 and 4
			if bar_beat in [1, 3] and sub_beat < 0.04:
				sample += sin(snare_time * 400 * TAU) * snare_env * 0.4
			# Bone rattles - 16th note fills
			if sixteenth < 0.06:
				var rattle_vol = 0.2 if int(beat_pos * 4) % 2 == 0 else 0.35
				sample += randf_range(-rattle_vol, rattle_vol) * hat_env
			# Occasional longer rattle on beat 4
			if bar_beat == 3 and sub_beat > 0.5:
				sample += randf_range(-0.15, 0.15) * (1.0 - (sub_beat - 0.5) * 2)

		"tense":
			# Wolf hunting groove - driving and relentless
			# Kick on every beat, extra hit on "and" of 4
			if sub_beat < 0.06:
				sample += sin(kick_time * kick_pitch * TAU) * kick_env * 0.8
				sample += sin(kick_time * kick_pitch * 0.5 * TAU) * kick_env * 0.4
			if abs(fmod(beat_pos, 4.0) - 3.5) < 0.06:
				sample += sin(kick_time * kick_pitch * TAU) * kick_env * 0.6
			# Snare on 2 and 4 with buildup
			if bar_beat in [1, 3] and sub_beat < 0.08:
				sample += randf_range(-0.6, 0.6) * snare_env
				sample += sin(snare_time * 190 * TAU) * snare_env * 0.3
			# Driving 8th note hats
			if fmod(beat_pos * 2, 1.0) < 0.05:
				var eighth_env = pow(1.0 - fmod(beat_pos * 2, 1.0) * 20, 2.5)
				sample += randf_range(-0.3, 0.3) * eighth_env
			# Ride bell accent on beat 1
			if bar_beat == 0 and sub_beat < 0.1:
				sample += sin(sub_beat * 800 * TAU) * pow(1.0 - sub_beat * 10, 2) * 0.25

		"ethereal":
			# Ghost floating - minimal, reverb-tail sounds
			# Soft thud only on beat 1
			if bar_beat == 0 and sub_beat < 0.15:
				sample += sin(kick_time * 60 * TAU) * pow(max(0, 1.0 - kick_time * 8), 1.5) * 0.4
			# Shimmering cymbal swell
			var swell = sin(beat_pos * TAU * 0.25) * 0.5 + 0.5
			sample += randf_range(-0.06, 0.06) * swell
			# Soft brush on 3
			if bar_beat == 2 and sub_beat < 0.2:
				sample += randf_range(-0.15, 0.15) * pow(1.0 - sub_beat * 5, 2)
			# Wind-like texture
			sample += sin(t * 0.7) * randf_range(-0.02, 0.02)

		"slither":
			# Snake sinuous groove - triplet feel, hissing
			# Kick with slither - beat 1 and "ah" of 2
			if bar_beat == 0 and sub_beat < 0.07:
				sample += sin(kick_time * kick_pitch * TAU) * kick_env * 0.7
				sample += sin(kick_time * kick_pitch * 0.5 * TAU) * kick_env * 0.35
			if abs(fmod(beat_pos, 4.0) - 1.67) < 0.08:  # Triplet timing
				sample += sin(kick_time * kick_pitch * TAU) * kick_env * 0.5
			# Hissing hi-hat - triplet feel
			var triplet_pos = fmod(beat_pos * 3, 1.0)
			if triplet_pos < 0.08:
				var hiss_env = pow(1.0 - triplet_pos * 12, 3)
				sample += randf_range(-0.25, 0.25) * hiss_env
			# Shaker/rattle on off-triplets
			if triplet_pos > 0.3 and triplet_pos < 0.4:
				sample += randf_range(-0.12, 0.12)
			# Occasional snap on 3
			if bar_beat == 2 and sub_beat < 0.03:
				sample += sin(snare_time * 300 * TAU) * snare_env * 0.35
		_:
			# Default groove
			if sub_beat < 0.06:
				sample += sin(kick_time * kick_pitch * TAU) * kick_env * 0.6
			if bar_beat in [1, 3] and sub_beat < 0.08:
				sample += randf_range(-0.4, 0.4) * snare_env

	return sample


func _get_monster_melody(monster_type: String) -> Array:
	"""Get melody pattern for monster type - 6 sections of 32 notes each (192 total)
	   Each melody uses JRPG-style hooks with memorable motifs and proper phrase structure"""
	# Base frequencies - full chromatic set
	const C4 = 261.63; const Cs4 = 277.18; const D4 = 293.66; const Ds4 = 311.13
	const E4 = 329.63; const F4 = 349.23; const Fs4 = 369.99; const G4 = 392.0
	const Gs4 = 415.30; const A4 = 440.0; const As4 = 466.16; const B4 = 493.88
	const C5 = 523.25; const Cs5 = 554.37; const D5 = 587.33; const Ds5 = 622.25
	const E5 = 659.25; const F5 = 698.46; const G5 = 783.99; const A5 = 880.0
	# Flats as aliases
	const Eb4 = Ds4; const Bb4 = As4; const Ab4 = Gs4; const Db4 = Cs4; const Gb4 = Fs4
	const Eb5 = Ds5; const Bb3 = 233.08

	match monster_type:
		"slime":
			# BOUNCY C MAJOR - Dragon Quest style, super catchy!
			# Hook: C-E-G-E-C  (the "boing" motif)
			return [
				# Section A (bars 1-2) - THE HOOK - this is the earworm
				C4, 0, E4, G4, E4, 0, C4, 0,  G4, E4, C4, E4, G4, 0, 0, 0,
				C4, 0, E4, G4, E4, 0, C4, 0,  G4, 0, C5, G4, E4, C4, 0, 0,
				# Section A repeat (bars 3-4) - hook with variation
				C4, 0, E4, G4, E4, 0, C4, 0,  G4, E4, C4, E4, G4, 0, 0, 0,
				E4, G4, C5, 0, G4, E4, G4, 0,  E4, 0, C4, 0, 0, 0, 0, 0,
				# Section B (bars 5-6) - ascending energy, builds tension
				E4, 0, E4, 0, G4, 0, G4, 0,  A4, 0, A4, 0, C5, 0, 0, 0,
				C5, 0, B4, 0, A4, 0, G4, 0,  A4, G4, E4, 0, C4, 0, 0, 0,
				# Section B variation (bars 7-8) - higher climax
				G4, 0, G4, 0, C5, 0, C5, 0,  D5, 0, E5, 0, D5, C5, 0, 0,
				C5, 0, G4, 0, E4, 0, G4, 0,  C4, E4, G4, C5, G4, 0, 0, 0,
				# Section C (bars 9-10) - playful call and response
				C5, E5, C5, 0, G4, 0, 0, 0,  E4, G4, E4, 0, C4, 0, 0, 0,
				C5, E5, C5, 0, G4, E4, G4, 0,  C4, E4, G4, E4, C4, 0, 0, 0,
				# Section C variation (bars 11-12) - bounce finale
				E4, 0, G4, 0, C5, 0, E5, 0,  C5, G4, E4, G4, C5, 0, 0, 0,
				E5, D5, C5, 0, G4, 0, E4, 0,  C4, 0, E4, G4, C4, 0, 0, 0]
		"bat":
			# FRANTIC D MINOR - Castlevania/Mega Man style, urgent and driving
			# Hook: D-F-A-D (rising) then rapid D-Eb-D (flutter)
			return [
				# Section A - THE FLUTTER HOOK
				D4, 0, F4, A4, D5, A4, F4, 0,  D4, Eb4, D4, 0, D4, Eb4, D4, 0,
				D4, 0, F4, A4, D5, 0, A4, F4,  D4, Eb4, D4, Eb4, D4, 0, 0, 0,
				# Section A repeat with higher tension
				D4, 0, F4, A4, D5, A4, F4, 0,  D4, Eb4, D4, 0, F4, Eb4, D4, 0,
				A4, 0, D5, 0, A4, F4, D4, Eb4,  D4, 0, F4, 0, D4, 0, 0, 0,
				# Section B - frantic ascending panic
				D4, F4, A4, 0, D5, 0, F5, D5,  A4, 0, F4, D4, Eb4, D4, 0, 0,
				A4, A4, D5, D5, A4, A4, F4, 0,  D4, Eb4, F4, Eb4, D4, 0, 0, 0,
				# Section B intensified - breakneck speed feel
				D5, A4, D5, A4, F4, D4, F4, D4,  Eb4, D4, Eb4, D4, F4, 0, 0, 0,
				D5, 0, A4, 0, F4, D4, Eb4, D4,  F4, A4, D5, A4, D4, 0, 0, 0,
				# Section C - swooping dive-bomb runs
				D5, A4, F4, D4, 0, D4, F4, A4,  D5, 0, A4, F4, D4, 0, 0, 0,
				A4, D5, A4, F4, D4, Eb4, F4, A4,  D4, 0, F4, A4, D5, 0, 0, 0,
				# Section C finale - return to hook
				D4, 0, F4, A4, D5, A4, F4, D4,  Eb4, D4, 0, Eb4, D4, 0, 0, 0,
				D5, A4, F4, D4, Eb4, D4, F4, A4,  D4, Eb4, D4, 0, D4, 0, 0, 0]
		"mushroom":
			# CREEPY E MINOR - sparse, unsettling, Silent Hill vibes
			# Hook: E...G...B... (slow, haunting intervals)
			return [
				# Section A - THE DREAD MOTIF - lots of silence
				E4, 0, 0, 0, 0, 0, G4, 0,  0, 0, 0, 0, B4, 0, 0, 0,
				0, 0, E4, 0, 0, 0, 0, 0,  Fs4, 0, 0, E4, 0, 0, 0, 0,
				# Section A with dissonance
				E4, 0, 0, 0, 0, 0, G4, 0,  0, 0, Fs4, 0, 0, 0, E4, 0,
				0, 0, 0, 0, G4, 0, 0, 0,  0, E4, 0, 0, 0, 0, 0, 0,
				# Section B - rising unease
				B4, 0, 0, 0, 0, 0, G4, 0,  0, 0, E4, 0, 0, 0, 0, 0,
				Fs4, 0, 0, G4, 0, 0, 0, 0,  E4, 0, 0, 0, 0, 0, 0, 0,
				# Section B - chromatic creep
				E4, 0, 0, F4, 0, 0, Fs4, 0,  0, G4, 0, 0, 0, 0, 0, 0,
				B4, 0, 0, 0, 0, Fs4, 0, 0,  E4, 0, 0, 0, 0, 0, 0, 0,
				# Section C - brief climax then decay
				E5, 0, 0, 0, B4, 0, 0, 0,  G4, 0, 0, E4, 0, 0, 0, 0,
				0, 0, G4, 0, 0, 0, E4, 0,  0, 0, 0, 0, 0, 0, 0, 0,
				# Section C - return to stillness
				E4, 0, 0, 0, 0, 0, 0, 0,  G4, 0, 0, 0, 0, 0, E4, 0,
				0, 0, 0, 0, 0, 0, 0, 0,  E4, 0, 0, 0, 0, 0, 0, 0]
		"imp":
			# CHAOTIC F MINOR - mischievous, chromatic, Kefka vibes
			# Hook: F-Gb-Ab-Bb-Ab-Gb-F (chromatic laugh)
			return [
				# Section A - THE LAUGH MOTIF
				F4, 0, Gb4, 0, Ab4, 0, Bb4, Ab4,  Gb4, F4, 0, 0, F4, 0, 0, 0,
				F4, 0, Gb4, 0, Ab4, Bb4, Ab4, Gb4,  F4, 0, Ab4, 0, F4, 0, 0, 0,
				# Section A with tricks
				Ab4, Bb4, Ab4, Gb4, F4, Gb4, Ab4, 0,  F4, 0, Gb4, F4, 0, 0, 0, 0,
				F4, Gb4, Ab4, Bb4, 0, Ab4, Gb4, F4,  Gb4, 0, F4, 0, 0, 0, 0, 0,
				# Section B - chaotic dance
				Bb4, 0, Ab4, Gb4, F4, 0, Gb4, Ab4,  Bb4, Ab4, Gb4, F4, 0, 0, 0, 0,
				F4, Ab4, F4, Gb4, F4, Ab4, Bb4, 0,  Ab4, Gb4, F4, 0, 0, 0, 0, 0,
				# Section B - wild leaps
				F4, 0, Bb4, 0, F4, 0, Gb4, Ab4,  Bb4, 0, Ab4, 0, Gb4, F4, 0, 0,
				Ab4, Bb4, Ab4, 0, Gb4, F4, Gb4, 0,  F4, 0, Ab4, 0, F4, 0, 0, 0,
				# Section C - frenzied finale
				F4, Gb4, Ab4, Bb4, Ab4, Gb4, F4, 0,  Gb4, Ab4, Bb4, Ab4, Gb4, F4, 0, 0,
				Bb4, Ab4, Gb4, F4, Gb4, Ab4, F4, 0,  Ab4, Gb4, F4, 0, 0, 0, 0, 0,
				# Section C - return to laugh
				F4, 0, Gb4, 0, Ab4, 0, Bb4, Ab4,  Gb4, F4, 0, Gb4, F4, 0, 0, 0,
				Ab4, Bb4, Ab4, Gb4, F4, 0, Ab4, F4,  Gb4, F4, 0, 0, F4, 0, 0, 0]
		"goblin":
			# SCRAPPY A MINOR - chromatic wriggle, scurry-and-stop; vermin with knives, NOT a war chant (struktured 2026-08-22)
			# Hook: A-Bb-A-Gs (a snicker), stabbed with the Eb tritone
			return [
				# Section A - THE SKITTER
				A4, Bb4, A4, Gs4, A4, 0, 0, 0,  Bb4, A4, Gs4, A4, 0, 0, 0, 0,
				A4, Bb4, A4, Gs4, A4, Bb4, B4, 0,  Eb5, 0, 0, 0, 0, 0, 0, 0,
				# Section A' - the snicker answers
				Gs4, A4, Bb4, A4, 0, Gs4, 0, A4,  Bb4, B4, Bb4, A4, 0, 0, 0, 0,
				A4, 0, Eb5, 0, D5, Cs5, C5, B4,  Bb4, A4, 0, 0, 0, 0, 0, 0,
				# Section B - the ambush
				A4, Bb4, B4, C5, Cs5, D5, Ds5, E5,  0, 0, Eb5, 0, A4, 0, 0, 0,
				E5, Ds5, D5, Cs5, C5, B4, Bb4, A4,  0, A4, 0, Gs4, A4, 0, 0, 0,
				# Section B' - stab, then scatter
				A4, 0, 0, Eb5, 0, 0, A4, 0,  Bb4, A4, Gs4, 0, A4, 0, 0, 0,
				Eb5, 0, D5, 0, Bb4, 0, A4, 0,  Gs4, A4, 0, 0, 0, 0, 0, 0,
				# Section C - the swarm
				A4, Bb4, A4, Bb4, A4, Bb4, B4, C5,  Bb4, A4, Gs4, A4, 0, 0, 0, 0,
				C5, B4, Bb4, A4, Gs4, A4, Bb4, 0,  A4, 0, 0, 0, A4, 0, 0, 0,
				# Section C' - back to the skitter, then gone
				A4, Bb4, A4, Gs4, A4, 0, 0, 0,  Bb4, A4, Gs4, A4, 0, 0, 0, 0,
				A4, 0, Eb5, 0, A4, 0, Gs4, 0,  A4, 0, 0, 0, 0, 0, 0, 0]
			# SPOOKY B MINOR - Castlevania bone-rattling, staccato
			# Hook: B-D-B..Fs-B (bone clatter)
			return [
				# Section A - THE BONE RATTLE
				B4, 0, 0, D5, 0, B4, 0, 0,  Fs4, 0, 0, B4, 0, 0, 0, 0,
				B4, 0, 0, D5, 0, B4, 0, 0,  Fs4, B4, 0, 0, 0, 0, 0, 0,
				# Section A with echo
				B4, 0, 0, D5, 0, B4, 0, 0,  Fs4, 0, 0, 0, B4, 0, 0, 0,
				D5, 0, B4, 0, 0, Fs4, 0, 0,  B4, 0, 0, 0, 0, 0, 0, 0,
				# Section B - creaking joints
				Fs4, 0, 0, 0, B4, 0, 0, 0,  D5, 0, 0, 0, B4, 0, 0, 0,
				Fs4, 0, B4, 0, D5, 0, B4, 0,  Fs4, 0, 0, 0, 0, 0, 0, 0,
				# Section B - shambling march
				B4, D5, B4, 0, 0, Fs4, 0, 0,  B4, 0, D5, 0, B4, 0, 0, 0,
				Fs4, B4, D5, B4, Fs4, 0, B4, 0,  0, 0, 0, 0, 0, 0, 0, 0,
				# Section C - death approaches
				D5, 0, 0, B4, 0, 0, Fs4, 0,  0, B4, 0, 0, D5, 0, 0, 0,
				B4, Fs4, B4, D5, B4, 0, 0, 0,  Fs4, 0, B4, 0, 0, 0, 0, 0,
				# Section C - return to rattle
				B4, 0, 0, D5, 0, B4, 0, 0,  Fs4, 0, 0, B4, 0, 0, 0, 0,
				D5, B4, Fs4, 0, B4, 0, D5, 0,  B4, 0, 0, 0, B4, 0, 0, 0]
		"wolf":
			# TENSE E MINOR - stalking, building, predatory
			# Hook: E-G-B-E (pack hunting motif)
			return [
				# Section A - THE PROWL
				E4, 0, E4, 0, G4, 0, E4, 0,  B4, 0, G4, E4, 0, 0, 0, 0,
				E4, 0, E4, 0, G4, 0, B4, G4,  E4, 0, 0, 0, 0, 0, 0, 0,
				# Section A - circling
				E4, G4, E4, 0, B4, G4, E4, 0,  G4, E4, 0, 0, E4, 0, 0, 0,
				E4, 0, G4, 0, B4, 0, G4, E4,  B4, G4, E4, 0, 0, 0, 0, 0,
				# Section B - tension builds
				B4, 0, E5, 0, B4, 0, G4, 0,  E4, 0, G4, 0, B4, 0, 0, 0,
				E5, B4, G4, E4, G4, B4, E5, 0,  B4, G4, E4, 0, 0, 0, 0, 0,
				# Section B - the chase
				E4, G4, B4, E5, B4, G4, E4, G4,  B4, E5, B4, G4, E4, 0, 0, 0,
				E5, 0, B4, 0, G4, 0, E4, G4,  B4, 0, E4, 0, 0, 0, 0, 0,
				# Section C - the strike
				E5, E5, B4, B4, G4, G4, E4, 0,  G4, B4, E5, 0, B4, G4, 0, 0,
				E4, 0, G4, B4, E5, B4, G4, E4,  G4, 0, E4, 0, 0, 0, 0, 0,
				# Section C - return to prowl
				E4, 0, E4, 0, G4, 0, E4, 0,  B4, 0, G4, E4, G4, 0, 0, 0,
				B4, G4, E4, 0, G4, E4, B4, 0,  E4, 0, 0, 0, E4, 0, 0, 0]
		"ghost":
			# ETHEREAL G MINOR - floating, otherworldly, melancholic
			# Hook: G...Bb...D (rising wail)
			return [
				# Section A - THE WAIL
				G4, 0, 0, 0, 0, 0, Bb4, 0,  0, 0, 0, 0, D5, 0, 0, 0,
				0, 0, Bb4, 0, 0, 0, G4, 0,  0, 0, 0, 0, 0, 0, 0, 0,
				# Section A - drifting
				D5, 0, 0, 0, 0, 0, Bb4, 0,  0, 0, G4, 0, 0, 0, 0, 0,
				0, 0, 0, 0, G4, 0, 0, Bb4,  0, 0, 0, 0, 0, 0, 0, 0,
				# Section B - spectral dance
				G4, 0, Bb4, 0, D5, 0, Bb4, 0,  G4, 0, 0, 0, 0, 0, 0, 0,
				D5, 0, 0, Bb4, 0, 0, G4, 0,  0, 0, Bb4, 0, 0, 0, 0, 0,
				# Section B - ascending spirit
				G4, 0, 0, Bb4, 0, 0, D5, 0,  0, F5, 0, 0, D5, 0, 0, 0,
				0, 0, Bb4, 0, 0, 0, G4, 0,  0, 0, 0, 0, 0, 0, 0, 0,
				# Section C - full manifestation
				D5, 0, Bb4, 0, G4, 0, Bb4, D5,  0, 0, Bb4, 0, G4, 0, 0, 0,
				G4, Bb4, D5, 0, Bb4, G4, 0, 0,  D5, 0, 0, 0, 0, 0, 0, 0,
				# Section C - fade to nothing
				G4, 0, 0, 0, 0, 0, 0, 0,  Bb4, 0, 0, 0, 0, 0, 0, 0,
				0, 0, 0, 0, G4, 0, 0, 0,  0, 0, 0, 0, G4, 0, 0, 0]
		"snake":
			# SLITHERING C MINOR - serpentine, winding, hypnotic
			# Hook: C-Eb-G-Eb-C (coiling motif)
			return [
				# Section A - THE COIL
				C4, 0, Eb4, 0, G4, 0, Eb4, C4,  0, G4, Eb4, C4, 0, 0, 0, 0,
				C4, 0, Eb4, G4, Eb4, C4, 0, Eb4,  G4, Eb4, C4, 0, 0, 0, 0, 0,
				# Section A - winding
				G4, Eb4, C4, Eb4, G4, Eb4, C4, 0,  Eb4, 0, G4, 0, Eb4, C4, 0, 0,
				C4, Eb4, G4, 0, Eb4, C4, Eb4, G4,  C4, 0, 0, 0, 0, 0, 0, 0,
				# Section B - rising threat
				Eb4, G4, Eb5, G4, Eb4, C4, Eb4, 0,  G4, 0, Eb4, C4, 0, 0, 0, 0,
				C4, 0, Eb4, 0, G4, Eb4, C4, Eb4,  G4, Eb4, C4, 0, 0, 0, 0, 0,
				# Section B - strike preparation
				G4, 0, G4, 0, Eb5, 0, G4, 0,  Eb4, 0, C4, 0, Eb4, G4, 0, 0,
				Eb5, G4, Eb4, C4, Eb4, G4, Eb5, 0,  G4, Eb4, C4, 0, 0, 0, 0, 0,
				# Section C - the strike!
				Eb5, 0, 0, 0, G4, 0, 0, 0,  Eb4, 0, 0, 0, C4, 0, 0, 0,
				C4, Eb4, G4, Eb5, G4, Eb4, C4, 0,  Eb4, G4, C4, 0, 0, 0, 0, 0,
				# Section C - retreat and coil
				C4, 0, Eb4, 0, G4, 0, Eb4, C4,  0, Eb4, G4, Eb4, C4, 0, 0, 0,
				G4, Eb4, C4, 0, Eb4, 0, C4, 0,  Eb4, G4, C4, 0, C4, 0, 0, 0]
		_:
			# Default C major
			return [C4, 0, E4, G4, E4, 0, C4, 0, G4, E4, C4, E4, G4, 0, 0, 0,
					C4, 0, E4, G4, E4, 0, C4, 0, G4, 0, C5, G4, E4, C4, 0, 0,
					C4, 0, E4, G4, E4, 0, C4, 0, G4, E4, C4, E4, G4, 0, 0, 0,
					E4, G4, C5, 0, G4, E4, G4, 0, E4, 0, C4, 0, 0, 0, 0, 0,
					E4, 0, E4, 0, G4, 0, G4, 0, A4, 0, A4, 0, C5, 0, 0, 0,
					C5, 0, B4, 0, A4, 0, G4, 0, A4, G4, E4, 0, C4, 0, 0, 0]


func _get_monster_counter_melody(monster_type: String) -> Array:
	"""Get counter-melody pattern (eighth notes) - adds harmonic depth
	   Plays harmonizing notes that complement the main melody"""
	const C4 = 261.63; const D4 = 293.66; const E4 = 329.63; const F4 = 349.23
	const G4 = 392.0; const A4 = 440.0; const B4 = 493.88; const C5 = 523.25
	const Eb4 = 311.13; const Bb4 = 466.16; const Ab4 = 415.30; const Fs4 = 369.99
	const Gb4 = 369.99; const D5 = 587.33

	match monster_type:
		"slime":
			# Harmonizing thirds and fifths - bouncy feel
			return [
				E4, 0, G4, 0, C5, 0, G4, 0,  E4, 0, C5, 0, G4, 0, E4, 0,
				G4, 0, E4, 0, G4, 0, C5, 0,  G4, 0, E4, 0, C5, G4, E4, 0,
				C5, 0, G4, 0, E4, 0, G4, C5,  G4, E4, G4, 0, E4, 0, C5, 0,
				E4, G4, C5, G4, E4, 0, G4, 0,  C5, 0, G4, 0, E4, 0, 0, 0]
		"bat":
			# Urgent, syncopated counter-melody
			return [
				F4, 0, A4, 0, F4, 0, D4, 0,  A4, F4, D4, 0, F4, 0, A4, 0,
				D4, A4, F4, 0, A4, 0, D4, F4,  A4, 0, F4, 0, D4, 0, A4, 0,
				A4, D5, A4, F4, D4, 0, F4, A4,  D4, 0, F4, 0, A4, 0, D4, 0,
				F4, 0, D4, F4, A4, D5, A4, F4,  D4, F4, A4, 0, D4, 0, 0, 0]
		"mushroom":
			# Sparse, unsettling harmonies
			return [
				0, 0, G4, 0, 0, 0, B4, 0,  0, 0, 0, 0, E4, 0, 0, 0,
				0, 0, 0, 0, Fs4, 0, 0, 0,  0, 0, G4, 0, 0, 0, 0, 0,
				B4, 0, 0, 0, 0, 0, G4, 0,  0, 0, E4, 0, 0, 0, 0, 0,
				0, 0, Fs4, 0, 0, 0, E4, 0,  0, 0, 0, 0, 0, 0, 0, 0]
		"imp":
			# Chromatic chaos companion
			return [
				Ab4, 0, F4, 0, Gb4, 0, Ab4, Bb4,  Ab4, Gb4, F4, 0, Ab4, 0, F4, 0,
				Bb4, Ab4, Gb4, 0, F4, Gb4, Ab4, 0,  F4, 0, Ab4, 0, Gb4, 0, F4, 0,
				F4, 0, Ab4, Bb4, Ab4, 0, Gb4, F4,  Ab4, 0, Gb4, F4, Ab4, 0, 0, 0,
				Gb4, Ab4, F4, 0, Ab4, Bb4, Ab4, Gb4,  F4, 0, Ab4, 0, F4, 0, 0, 0]
		"goblin":
			# Chromatic stabs, sparse - needling rather than chanting
			return [
				C5, 0, Bb4, 0, A4, 0, Ab4, 0,  A4, 0, Bb4, 0, B4, 0, Bb4, 0,
				A4, 0, 0, Eb4, 0, 0, A4, 0,  Ab4, 0, A4, 0, Bb4, 0, 0, 0,
				Bb4, 0, A4, 0, Ab4, 0, A4, 0,  0, Eb4, 0, D5, 0, Bb4, 0, 0,
				A4, 0, Bb4, B4, Bb4, A4, Ab4, 0,  A4, 0, 0, 0, A4, 0, 0, 0]
			# Sparse bone harmonics
			return [
				D5, 0, 0, B4, 0, 0, Fs4, 0,  0, B4, 0, 0, 0, 0, 0, 0,
				Fs4, 0, 0, 0, B4, 0, 0, D5,  0, 0, B4, 0, 0, 0, 0, 0,
				B4, 0, 0, Fs4, 0, 0, D5, 0,  B4, 0, 0, 0, Fs4, 0, 0, 0,
				0, 0, B4, 0, D5, 0, 0, B4,  Fs4, 0, 0, 0, B4, 0, 0, 0]
		"wolf":
			# Hunting pack harmonies
			return [
				G4, 0, B4, 0, E4, 0, G4, 0,  B4, 0, E4, 0, G4, 0, B4, 0,
				E4, 0, G4, B4, E4, 0, G4, 0,  B4, G4, E4, 0, G4, 0, 0, 0,
				B4, 0, G4, 0, E4, G4, B4, 0,  G4, 0, E4, 0, B4, 0, G4, 0,
				E4, G4, B4, G4, E4, 0, G4, B4,  E4, 0, G4, 0, E4, 0, 0, 0]
		"ghost":
			# Ethereal floating harmonies
			return [
				0, 0, Bb4, 0, 0, 0, D5, 0,  0, 0, G4, 0, 0, 0, 0, 0,
				D5, 0, 0, 0, Bb4, 0, 0, 0,  G4, 0, 0, 0, 0, 0, 0, 0,
				0, 0, G4, 0, 0, Bb4, 0, 0,  D5, 0, 0, 0, Bb4, 0, 0, 0,
				G4, 0, 0, Bb4, 0, 0, 0, 0,  0, 0, G4, 0, 0, 0, 0, 0]
		"snake":
			# Slithering thirds
			return [
				Eb4, 0, G4, 0, C5, 0, G4, Eb4,  0, C5, G4, 0, Eb4, 0, 0, 0,
				G4, 0, Eb4, 0, C5, G4, Eb4, 0,  C5, 0, G4, 0, Eb4, 0, 0, 0,
				C5, G4, Eb4, 0, G4, 0, Eb4, C5,  G4, 0, Eb4, 0, C5, 0, 0, 0,
				Eb4, 0, G4, C5, G4, Eb4, 0, G4,  C5, 0, G4, 0, Eb4, 0, 0, 0]
		_:
			return []


func _get_monster_bass(monster_type: String) -> Array:
	"""Get bass pattern for monster type - 6 sections of 8 notes each (48 total)"""
	const C2 = 65.41; const D2 = 73.42; const E2 = 82.41; const F2 = 87.31
	const G2 = 98.0; const A2 = 110.0; const B2 = 123.47; const C3 = 130.81
	const Eb2 = 77.78; const Bb2 = 116.54; const Fs2 = 92.50; const Ab2 = 103.83
	const Gb2 = 92.50

	match monster_type:
		"slime":
			# Bouncy bass - 6 sections for full 48 bars
			return [C2, G2, C2, G2, C2, E2, G2, C2,  # Section A
					C2, G2, C2, G2, E2, G2, C2, G2,  # Section A'
					C2, E2, G2, C3, G2, E2, C2, G2,  # Section B - higher
					E2, G2, C3, G2, E2, C2, G2, E2,  # Section B'
					E2, G2, C2, G2, E2, C2, G2, E2,  # Section C - variation
					C2, G2, E2, G2, C2, E2, G2, C2]  # Section C' - return
		"bat":
			# Frantic bass - 6 sections
			return [D2, D2, A2, D2, D2, F2, A2, D2,  # Section A
					D2, A2, D2, F2, D2, A2, F2, D2,  # Section A'
					D2, F2, D2, A2, F2, D2, A2, D2,  # Section B - ascending
					A2, F2, D2, F2, A2, D2, F2, A2,  # Section B'
					A2, D2, F2, D2, A2, F2, D2, F2,  # Section C - swooping
					D2, A2, D2, F2, D2, A2, F2, D2]  # Section C' - chaotic
		"mushroom":
			# Droning bass - 6 sections
			return [E2, E2, E2, E2, B2, E2, E2, E2,  # Section A - drone
					E2, E2, E2, E2, E2, E2, B2, E2,  # Section A'
					E2, Fs2, E2, E2, E2, G2, E2, E2,  # Section B - subtle
					E2, E2, G2, E2, Fs2, E2, E2, E2,  # Section B'
					B2, E2, G2, E2, Fs2, E2, E2, E2,  # Section C - movement
					E2, E2, E2, E2, E2, E2, E2, E2]  # Section C' - decay
		"imp":
			# Chromatic bass - 6 sections
			return [F2, Eb2, F2, G2, F2, Eb2, F2, Bb2,  # Section A
					F2, Gb2, F2, Eb2, F2, G2, F2, Bb2,  # Section A'
					Ab2, Gb2, F2, Gb2, Ab2, Bb2, Ab2, F2,  # Section B - trickster
					Bb2, Ab2, Gb2, F2, Gb2, Ab2, Bb2, Ab2,  # Section B'
					Bb2, Ab2, Gb2, F2, Gb2, Ab2, F2, Gb2,  # Section C - dance
					F2, Gb2, Ab2, Bb2, Ab2, Gb2, F2, F2]  # Section C' - wild
		"goblin":
			# Nervous bass - 6 sections, off-beat chromatic neighbours instead of a stomp
			return [A2, 0, A2, Bb2, 0, A2, 0, Gb2,  # Section A - skitter
					A2, 0, Bb2, 0, A2, 0, Ab2, A2,  # Section A'
					A2, Bb2, A2, Ab2, A2, 0, Eb2, 0,  # Section B - ambush
					A2, 0, Eb2, 0, A2, Ab2, A2, 0,  # Section B'
					A2, A2, Bb2, 0, A2, 0, Ab2, 0,  # Section C - swarm
					A2, 0, Ab2, A2, Bb2, 0, A2, 0]  # Section C' - gone
			# Staccato bass - 6 sections
			return [B2, 0, B2, 0, Fs2, 0, B2, 0,  # Section A - rattle
					B2, 0, Fs2, 0, B2, 0, D2, 0,  # Section A'
					Fs2, 0, B2, 0, D2, 0, B2, 0,  # Section B - creak
					D2, 0, B2, 0, Fs2, 0, D2, 0,  # Section B'
					B2, D2, 0, B2, Fs2, 0, B2, 0,  # Section C - shamble
					B2, 0, D2, 0, Fs2, 0, B2, 0]  # Section C' - march
		"wolf":
			# Prowling bass - 6 sections
			return [E2, E2, G2, E2, B2, E2, G2, E2,  # Section A - prowl
					G2, E2, B2, G2, E2, G2, B2, E2,  # Section A' - stalk
					E2, G2, B2, E2, G2, B2, E2, G2,  # Section B - chase
					B2, G2, E2, G2, B2, E2, G2, E2,  # Section B' - howl
					B2, E2, B2, E2, G2, E2, B2, E2,  # Section C - pack
					E2, G2, E2, B2, E2, G2, E2, E2]  # Section C' - hunt
		"ghost":
			# Sparse floating bass - 6 sections
			return [G2, 0, G2, 0, D2, 0, G2, 0,  # Section A - haunt
					D2, 0, G2, 0, Bb2, 0, G2, 0,  # Section A' - drift
					G2, 0, D2, 0, G2, 0, Bb2, 0,  # Section B - wail
					Bb2, 0, G2, 0, D2, 0, G2, 0,  # Section B' - moan
					D2, 0, Bb2, 0, G2, 0, D2, 0,  # Section C - apparition
					G2, 0, 0, 0, D2, 0, 0, G2]  # Section C' - fade
		"snake":
			# Serpentine bass - 6 sections
			return [C2, Eb2, G2, Eb2, C2, G2, Eb2, C2,  # Section A - slither
					G2, Eb2, C2, Eb2, G2, C2, Eb2, G2,  # Section A' - coil
					C2, G2, Eb2, C2, Eb2, G2, C2, Eb2,  # Section B - strike
					Eb2, G2, Eb2, C2, Eb2, C2, G2, C2,  # Section B' - retreat
					G2, C2, Eb2, G2, C2, Eb2, G2, Eb2,  # Section C - hypnotic
					C2, Eb2, C2, G2, Eb2, C2, Eb2, C2]  # Section C' - constrict
		_:
			return [C2, G2, C2, G2, C2, E2, G2, C2,
					C2, E2, G2, C3, G2, E2, C2, G2,
					E2, G2, C2, G2, E2, C2, G2, E2,
					C2, G2, E2, G2, C2, E2, G2, C2]


## Game Over Music - Short sad ditty (does not loop)

func _start_game_over_music() -> void:
	"""Generate and play a short game over ditty (no loop)"""
	_music_playing = true
	if _try_play_from_manifest("game_over"):
		return

	# Short death ditty - about 3 seconds
	var sample_rate = 22050
	var bpm = 60.0  # Slow, mournful
	var duration = 3.0

	var buffer = _generate_game_over_buffer(sample_rate, duration, bpm)

	# Create non-looping audio stream
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED  # No loop - plays once

	var data = PackedByteArray()
	for frame in buffer:
		var left = int(clamp(frame.x, -1.0, 1.0) * 32767)
		var right = int(clamp(frame.y, -1.0, 1.0) * 32767)
		data.append(left & 0xFF)
		data.append((left >> 8) & 0xFF)
		data.append(right & 0xFF)
		data.append((right >> 8) & 0xFF)

	if not _commit_wav_pcm(wav, data):
		_music_playing = false
		return
	_music_player.stream = wav
	_music_player.play()


func _generate_game_over_buffer(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate a short, sad game over ditty - descending, mournful"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)

	# Notes for sad descending melody (D minor)
	const NOTE_D3 = 146.83
	const NOTE_C3 = 130.81
	const NOTE_Bb2 = 116.54
	const NOTE_A2 = 110.0
	const NOTE_G2 = 98.0
	const NOTE_F2 = 87.31
	const NOTE_D2 = 73.42

	const NOTE_D4 = 293.66
	const NOTE_C4 = 261.63
	const NOTE_Bb3 = 233.08
	const NOTE_A3 = 220.0
	const NOTE_G3 = 196.0
	const NOTE_F3 = 174.61
	const NOTE_D3_HIGH = 146.83

	# Melody notes with timing (note, duration in beats)
	# Classic "dun dun dun duuun" descending pattern
	var melody_events = [
		{"note": NOTE_D4, "start": 0.0, "dur": 0.4},
		{"note": NOTE_C4, "start": 0.5, "dur": 0.4},
		{"note": NOTE_Bb3, "start": 1.0, "dur": 0.4},
		{"note": NOTE_A3, "start": 1.5, "dur": 1.2},  # Hold
		{"note": NOTE_G3, "start": 2.0, "dur": 0.3},
		{"note": NOTE_F3, "start": 2.4, "dur": 0.5},
		{"note": NOTE_D3_HIGH, "start": 2.9, "dur": 0.8},  # Final low note, fade
	]

	# Bass notes
	var bass_events = [
		{"note": NOTE_D3, "start": 0.0, "dur": 1.0},
		{"note": NOTE_Bb2, "start": 1.0, "dur": 1.0},
		{"note": NOTE_D2, "start": 2.0, "dur": 1.5},
	]

	var beat_duration = 60.0 / bpm

	for i in range(samples):
		var t = float(i) / rate
		var beat_pos = t / beat_duration
		var sample = 0.0

		# Global fade out envelope
		var global_env = 1.0 - (t / duration) * 0.5

		# Melody
		for event in melody_events:
			var note_start = event["start"] * beat_duration
			var note_dur = event["dur"] * beat_duration
			if t >= note_start and t < note_start + note_dur:
				var note_t = t - note_start
				var note_env = 1.0 - (note_t / note_dur)  # Linear decay
				note_env = note_env * note_env  # Squared for faster decay
				var freq = event["note"]
				var phase = note_t * freq
				# Triangle wave for mournful sound
				var wave = _triangle_wave(phase)
				sample += wave * 0.35 * note_env

		# Bass
		for event in bass_events:
			var note_start = event["start"] * beat_duration
			var note_dur = event["dur"] * beat_duration
			if t >= note_start and t < note_start + note_dur:
				var note_t = t - note_start
				var note_env = 1.0 - (note_t / note_dur) * 0.7
				var freq = event["note"]
				var phase = note_t * freq
				# Square wave for bass
				var wave = _square_wave(phase)
				sample += wave * 0.2 * note_env

		# Apply global envelope
		sample *= global_env

		# Soft clip
		sample = clamp(sample, -0.9, 0.9)

		buffer.append(Vector2(sample, sample))

	return buffer


## ============================================================
## AREA MUSIC - Exploration themes for different areas
## ============================================================

var _current_area: String = ""
var _current_world_suffix: String = "medieval"
var _pending_music_area: String = ""
## True from play_area_music's deferral until that start runs. _pending_music_area is NOT cleared by the start, so it cannot say this.
var _area_start_armed: bool = false
## Where the field bed was when play_music took it over. Victory and game-over leave it; stop, the title, and a loaded save drop it.
var _interrupted_area_bed: Dictionary = {}

## One call site, in play_music's main body. NOT the unknown-track return (that path
## changes nothing, so the armed start is still the caller's live intent) and not the
## already-playing return (unreachable — see test_an_armed_area_start_cannot_meet_it).
func _invalidate_pending_area_start() -> void:
	## ALL THREE, because play_area_music arms all three and the deferred start consumes all three.
	## Clearing only the area left the resume position parked for whatever played next: measured, an
	## abandoned overworld start at 12.0 s made the NEXT battle bed open at 12.00 s. The position has
	## 37 consumers through _try_play_from_manifest and exactly one of them parks a value first, so a
	## survivor is read by the other 36 as if it were theirs.
	_pending_music_area = ""
	_pending_resume_position = 0.0
	_pending_home_area = ""
	_area_start_armed = false


func discard_interrupted_area_bed() -> void:
	_interrupted_area_bed = {}

func play_area_music(area_type: String, resume_at: float = 0.0, home_area: String = "") -> void:
	"""Play appropriate music for an exploration area.
	Generation is deferred to the next frame so it does not block scene setup."""
	if _current_area == area_type and _music_playing:
		## ⛔ A PENDING FADE-OUT OUTLIVES THIS RETURN. fade_out_music's callback stops BOTH
		## players and clears _current_music, and it leaves _music_playing true until it fires —
		## so "already playing" is true of a bed that is one tween away from silence. A cutscene
		## that faded the field bed and then restored the SAME area returned early into that tween
		## and the bed died a second later, silent until the player changed area.
		## Measured 2026-09-17: playing=true at the call, playing=false 0.6 s on.
		## The caller is asking for this area to PLAY, so cancel the fade rather than return into
		## it — and restore the level the fade had already pulled down.
		_cancel_pending_fade()
		if str(_interrupted_area_bed.get("area", "")) == area_type:
			_interrupted_area_bed = {}
		return  # Already playing

	# Interior sub-area keys inherit the current (village) bed when their track
	# is absent — checked BEFORE stop_music so an unauthored room never goes silent.
	# _current_area != "" is load-bearing: play_music() clears it for menu/battle/
	# victory, so an empty one means there is no AREA bed to inherit. Without that
	# term the pause-menu restore path inherited the MENU track into unauthored
	# rooms and bled it into the overworld (bug 2801 round 3, 2026-07-26).
	## Inherit only from the SAME world. A teleport straight into a room leaves the
	## origin world's bed playing, and inheriting it put W4 overworld music inside
	## the W1 Scriptweaver's Guild.
	##
	## ⛔ Compares against _get_current_world_suffix(), NOT the raw _current_world_suffix
	## cache. The cache has one writer and can lag _current_area — the resolver reads the
	## area we are actually leaving and only falls back to the cache when that area has no
	## arm. Using the cache made inheriting depend on ambient state: an unauthored room
	## stopped inheriting, cut the village bed and restarted it, whenever the cache
	## happened to name another world (2026-09-12).
	var room_world: String = _interior_world_suffix() if area_type.begins_with("interior_") else ""
	var inheritable: bool = room_world == "" or room_world == _get_current_world_suffix()
	if area_type.begins_with("interior_") and inheritable and _music_playing and _current_area != "":
		_load_music_manifest()
		if _resolve_interior_track(area_type) == "":
			## ⛔ THIRD SITE. _cancel_pending_fade's own comment says "BOTH 'already playing' early
			## returns need this" and there are three: this one leans on _music_playing too, and that
			## field stays TRUE for the whole of a fade-out. Inheriting a bed that is already ramping
			## to silence gives a room that goes quiet just after the door closes and STAYS quiet —
			## _current_area still names the village, so nothing re-derives until the player leaves.
			_cancel_pending_fade()
			return

	## ⛔ THE AREA PATH NEVER ENDED THE ENVELOPE. play_music resets it; play_area_music reaches
	## _try_play_from_manifest through _start_*_music and skipped the reset entirely, so an area
	## bed inherited the last fight's pitch and volume — and the tween stayed alive, still writing.
	## Measured 2026-09-12: danger at full, then play_area_music("cave") -> pitch 1.034, vol -11.3
	## on a fresh bed, against 1.000 / -12.0 via play_music.
	reset_danger()
	_current_area = area_type
	_current_world_suffix = _get_current_world_suffix()
	## Parked for the deferred start one frame from now; _try_play_from_manifest clears it as it uses it.
	## Not clamped here: the `> 0.0` at the use site is the single guard, and two would mean a
	## mutation to either one survives. `play(-12)` is not harmless — measured, it reports a
	## playback position of 89,466 s.
	## An explicit resume wins. A bare call (every scene _ready) picks up the bed play_music interrupted, and only when the area matches — a town must not open mid-phrase.
	var resume_from: float = resume_at
	if resume_from <= 0.0 and str(_interrupted_area_bed.get("area", "")) == area_type:
		resume_from = float(_interrupted_area_bed.get("position", 0.0))
	_interrupted_area_bed = {}
	## Crossfade, not a hard cut: the outgoing bed moves to player B and fades over
	## CROSSFADE_DURATION while the deferred start fades the new one in. stop_music(true) still
	## does every disarm (stinger resume, interrupted bed, armed start) but spares B.
	_hand_off_to_b()
	stop_music(true)
	## ALL THREE armed AFTER the stop, for the reason the area line already gave: arming before it
	## would cancel our own. The resume READ above must stay before the stop (it discards the
	## interrupted bed), but the assignment belongs here — parking it earlier is what let an
	## abandoned start leave it behind for an unrelated bed to consume.
	_pending_resume_position = resume_from
	## ⛔ WHICH VILLAGE THE ROOM BELONGS TO, WHICH IS THE ONE FACT THIS FILE CANNOT DERIVE. Parked
	## beside the resume position and consumed by _start_interior_music's COLD START only — see there.
	_pending_home_area = home_area
	_pending_music_area = area_type
	_area_start_armed = true

	call_deferred("_start_area_music_deferred", area_type)


func _start_area_music_deferred(area_type: String) -> void:
	"""Actually generate and start music - called deferred so scene renders first."""
	if _pending_music_area != area_type:
		return  # A newer area was requested before this ran; skip stale call
	_area_start_armed = false

	if area_type.begins_with("interior_"):
		_start_interior_music(area_type)
		return

	match area_type:
		## No arm meant DangerZone fell to `_:` and got hardcoded overworld_medieval.
		"danger":
			_start_danger_music()
		"overworld":
			_start_overworld_music()
		"overworld_suburban":
			_start_suburban_music()
		"overworld_steampunk":
			_start_steampunk_music()
		"overworld_industrial":
			_start_industrial_music()
		"overworld_futuristic":
			_start_futuristic_music()
		"overworld_abstract":
			_start_abstract_music()
		"harmonia_village":
			_start_village_location_music("harmonia", "medieval")
		## BaseVillage's default id. It resolved to harmonia's signature bed, so five W1 villages wore the capital's theme.
		"village":
			_start_village_world_music(_get_current_world_suffix())
		"scriptura_village":
			_start_village_location_music("scriptura", "medieval")
		"maple_heights_village":
			_start_village_location_music("maple_heights", "suburban")
		"brasston_village":
			_start_village_location_music("brasston", "steampunk")
		"rivet_row_village":
			_start_village_location_music("rivet_row", "industrial")
		"node_prime_village":
			_start_village_location_music("node_prime", "digital")
		"vertex_village":
			_start_village_location_music("vertex", "abstract")
		"cave", "whispering_cave":
			_start_dungeon_music("medieval")
		"fire_dragon_cave":
			_start_dungeon_music("dragon_fire")
		"ice_dragon_cave":
			_start_dungeon_music("dragon_ice")
		"lightning_dragon_cave":
			_start_dungeon_music("dragon_lightning")
		"shadow_dragon_cave":
			_start_dungeon_music("dragon_shadow")
		"suburban_dungeon":
			_start_dungeon_music("suburban")
		"steampunk_dungeon":
			_start_dungeon_music("steampunk")
		"industrial_dungeon":
			_start_dungeon_music("industrial")
		"digital_dungeon":
			_start_dungeon_music("digital")
		"abstract_dungeon":
			_start_dungeon_music("abstract")
		_:
			## _current_area is already this key, so the resolver answers from its
			## cache — the last world we positively identified.
			_start_overworld_world_music(_get_current_world_suffix())


func _start_overworld_music() -> void:
	"""Generate peaceful overworld exploration theme"""
	_music_playing = true
	if _try_play_from_manifest("overworld_medieval"):
		return
	print("[MUSIC] Playing overworld theme")
	if _play_area_wav_cached("overworld"):
		return

	var sample_rate = 22050
	var bpm = 100.0
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_overworld_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate, "overworld")


func _start_village_music() -> void:
	"""Generate peaceful village theme"""
	_music_playing = true
	if _try_play_from_manifest("village_medieval"):
		return
	print("[MUSIC] Playing village theme")
	if _play_area_wav_cached("village"):
		return

	var sample_rate = 22050
	var bpm = 80.0
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_village_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate, "village")


func _start_village_location_music(location_id: String, world_suffix: String) -> void:
	"""Play village music: try per-location OGG, then per-world, then generic medieval."""
	_music_playing = true
	# Try per-location track (village_harmonia, village_brasston, etc.)
	if _try_play_from_manifest("village_" + location_id):
		return
	# Fall back to per-world track (village_suburban, village_steampunk, etc.)
	if _try_play_from_manifest("village_" + world_suffix):
		return
	# Fall back to generic village
	_start_village_music()


func _start_village_world_music(world_suffix: String) -> void:
	"""Play world-specific village music from manifest, fall back to generic village"""
	_music_playing = true
	if _try_play_from_manifest("village_" + world_suffix):
		return
	_start_village_music()


## Mirror of _start_village_world_music for the overworld. An unrecognised area key
## used to reach _start_overworld_music, which hardcodes overworld_medieval — so a
## miss played World 1's bed in every world. Both tick 359 and the 8-of-13 dungeon-id
## bug were that shape; this makes the default degrade by WORLD instead.
func _start_overworld_world_music(world_suffix: String) -> void:
	_music_playing = true
	if world_suffix != "medieval" and _try_play_from_manifest("overworld_" + world_suffix):
		return
	_start_overworld_music()


func _resolve_interior_track(key: String) -> String:
	"""Manifest key for an interior_ sub-area: per-world variant first, then base."""
	var variant := key + "_" + _get_current_world_suffix()
	if _music_manifest.has(variant):
		return variant
	## A bed may name the worlds it was written for; outside them the room inherits, as an unauthored one does.
	if _music_manifest.has(key) and _bed_serves_this_world(key):
		return key
	return ""


func _bed_serves_this_world(key: String) -> bool:
	"""A bed that names no worlds serves every world — the field is opt-in."""
	var entry: Variant = _music_manifest.get(key, {})
	if not (entry is Dictionary):
		return true
	var worlds: Variant = (entry as Dictionary).get("worlds", [])
	if not (worlds is Array) or (worlds as Array).is_empty():
		return true
	return (worlds as Array).has(_get_current_world_suffix())


func _start_interior_music(key: String) -> void:
	"""Play a sub-area room track; unauthored keys fall back to this world's village bed."""
	_load_music_manifest()
	_music_playing = true
	var resolved := _resolve_interior_track(key)
	var home: String = _pending_home_area
	_pending_home_area = ""
	if resolved != "" and _try_play_from_manifest(resolved):
		return
	## ⛔ COLD START ONLY, AND IT USED TO DEGRADE BY WORLD — so the SAME ROOM had TWO BEDS. Walked into
	## from the village, an unauthored room INHERITS and you hear village_harmonia; loaded into from a
	## save there is nothing to inherit and this line played village_medieval. Measured 2026-09-18
	## across nine rooms; reachable with F2, which quick-saves anywhere but the title and a cutscene.
	## The room's own village is the answer, and BaseInterior is the only caller that knows it.
	if home != "":
		play_area_music(home)
		return
	_start_village_world_music(_get_current_world_suffix())


func _start_dungeon_music(world_id: String) -> void:
	"""Play dungeon music for the given world. Tries OGG first, falls back to proc-gen cave."""
	_music_playing = true
	if _try_play_from_manifest("dungeon_" + world_id):
		return
	# Fall back to generic medieval dungeon if world-specific not found
	if world_id != "medieval" and _try_play_from_manifest("dungeon_medieval"):
		return
	_start_cave_music()


func _start_cave_music() -> void:
	"""Generate mysterious dungeon/cave theme (proc-gen fallback)"""
	_music_playing = true
	print("[MUSIC] Playing cave/dungeon theme")
	if _play_area_wav_cached("cave"):
		return

	var sample_rate = 22050
	var bpm = 90.0
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_cave_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate, "cave")


func _start_title_music() -> void:
	"""Generate majestic EarthBound-style trippy title theme"""
	_music_playing = true
	if _try_play_from_manifest("title"):
		return
	print("[MUSIC] Playing title theme")
	if _play_area_wav_cached("title"):
		return

	var sample_rate = 22050
	var bpm = 72.0  # Slow and majestic
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_title_music_buffer(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate, "title")


func _generate_title_music_buffer(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate majestic yet trippy EarthBound-style title music
	   Features: detuned pads, wobbly bass, unexpected chord changes, phasing"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# Majestic chord progression with unexpected changes (EarthBound-style)
	# Cmaj7 -> Em7 -> Fmaj7 -> G7 -> Am7 -> Dm7 -> Emaj(!) -> G7sus4
	var chords = [
		[261.63, 329.63, 392.00, 493.88],  # Cmaj7
		[329.63, 392.00, 493.88, 587.33],  # Em7
		[349.23, 440.00, 523.25, 659.25],  # Fmaj7
		[392.00, 493.88, 587.33, 698.46],  # G7
		[440.00, 523.25, 659.25, 783.99],  # Am7
		[293.66, 349.23, 440.00, 523.25],  # Dm7
		[329.63, 415.30, 493.88, 622.25],  # Emaj (unexpected!)
		[392.00, 523.25, 587.33, 698.46],  # G7sus4
	]

	# Trippy melody - pentatonic with chromatic passing tones
	var melody_notes = [
		523.25, 587.33, 659.25, 783.99, 880.00,  # Bar 1-2: ascending
		830.61, 783.99, 698.46, 659.25, 587.33,  # Bar 3-4: chromatic descent
		523.25, 0, 659.25, 0, 783.99, 0, 880.00, 0,  # Bar 5-6: staccato
		987.77, 880.00, 783.99, 739.99, 698.46, 659.25, 622.25, 587.33,  # Bar 7-8: cascade
		523.25, 587.33, 659.25, 523.25, 493.88, 440.00, 392.00, 349.23,  # Bar 9-10
		329.63, 392.00, 440.00, 493.88, 523.25, 587.33, 659.25, 783.99,  # Bar 11-12
		880.00, 0, 783.99, 0, 698.46, 0, 659.25, 0,  # Bar 13-14: breathing space
		587.33, 523.25, 493.88, 440.00, 392.00, 349.23, 329.63, 293.66,  # Bar 15-16: resolve
	]

	# Sub-bass with wobble (very EarthBound)
	var bass_notes = [
		65.41, 65.41, 82.41, 82.41,  # C, C, E, E
		87.31, 87.31, 98.00, 98.00,  # F, F, G, G
		110.00, 110.00, 73.42, 73.42,  # A, A, D, D
		82.41, 82.41, 98.00, 98.00,   # E, E, G, G
	]

	var quarter_dur = beat_duration
	var eighth_dur = beat_duration / 2.0

	for i in range(samples):
		var t = float(i) / rate
		var beat_idx = int(t / quarter_dur) % 64
		var eighth_idx = int(t / eighth_dur) % 128
		var bar_idx = int(t / (quarter_dur * 4)) % 16
		var chord_idx = int(t / (quarter_dur * 8)) % 8
		var t_in_beat = fmod(t, quarter_dur) / quarter_dur

		var sample = 0.0

		# === Pad layer (detuned for trippy feel) ===
		var chord = chords[chord_idx]
		var pad_env = 0.6  # Sustained
		# Main pad voices with slight detuning
		for note_idx in range(chord.size()):
			var freq = chord[note_idx] * 0.5  # One octave down
			var detune = sin(t * 0.3 + note_idx * 1.5) * 0.008  # Slow wobble
			var phase_offset = sin(t * 0.7 + note_idx) * 0.1  # Phasing

			# Saw-ish pad with filtering
			var pad_wave = _triangle_wave(t * freq * (1.0 + detune) + phase_offset)
			pad_wave += _triangle_wave(t * freq * (1.0 - detune * 0.5) + phase_offset) * 0.5
			sample += pad_wave * 0.08 * pad_env

		# === Melody layer ===
		var melody_idx = eighth_idx % melody_notes.size()
		var melody_freq = melody_notes[melody_idx]
		if melody_freq > 0:
			# Envelope with gentle attack
			var mel_attack = min(t_in_beat * 4.0, 1.0)
			var mel_decay = pow(1.0 - t_in_beat, 0.3)
			var mel_env = mel_attack * mel_decay

			# Sine with slight vibrato (trippy)
			var vibrato = sin(t * 5.5) * 0.006
			sample += sin(t * melody_freq * (1.0 + vibrato) * TAU) * 0.15 * mel_env
			# Add harmonics for richer sound
			sample += sin(t * melody_freq * 2.0 * TAU) * 0.04 * mel_env
			sample += _triangle_wave(t * melody_freq * 1.5) * 0.03 * mel_env

		# === Sub-bass with wobble ===
		var bass_idx = beat_idx % bass_notes.size()
		var bass_freq = bass_notes[bass_idx]
		# Wobble effect (very EarthBound)
		var wobble_rate = 3.0 + sin(t * 0.1) * 1.5  # Varying wobble speed
		var wobble = sin(t * wobble_rate * TAU) * 0.3 + 0.7
		sample += sin(t * bass_freq * TAU) * 0.25 * wobble
		# Add subtle distortion harmonics
		sample += sin(t * bass_freq * 2.0 * TAU) * 0.05 * wobble

		# === Ethereal high layer (sparkles) ===
		if bar_idx % 2 == 0:
			var sparkle_time = fmod(t * 3.7, 1.0)
			if sparkle_time < 0.1:
				var sparkle_freq = 1760.0 + sin(t * 11) * 200  # Random-ish pitch
				var sparkle_env = pow(1.0 - sparkle_time / 0.1, 2)
				sample += sin(sparkle_time * sparkle_freq * TAU) * 0.03 * sparkle_env

		# === Phaser sweep (trippy texture) ===
		var sweep_freq = 0.15 + sin(t * 0.05) * 0.1  # Very slow sweep
		var sweep = sin(t * sweep_freq * TAU + sin(t * 2.3) * 0.5)
		sample *= 0.85 + sweep * 0.15  # Subtle phase modulation

		# === Soft noise bed for atmosphere ===
		sample += randf_range(-0.015, 0.015)

		# Soft clip for warmth
		sample = tanh(sample * 1.2) * 0.85
		sample = clamp(sample, -0.9, 0.9)
		buffer.append(Vector2(sample, sample))

	return buffer


func _create_and_play_looping_wav(buffer: PackedVector2Array, sample_rate: int, area_cache_key: String = "") -> void:
	"""Helper to create looping WAV from buffer. Caches the result by area_cache_key if provided."""
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = buffer.size()

	var data = PackedByteArray()
	for frame in buffer:
		var left = int(clamp(frame.x, -1.0, 1.0) * 32767)
		var right = int(clamp(frame.y, -1.0, 1.0) * 32767)
		data.append(left & 0xFF)
		data.append((left >> 8) & 0xFF)
		data.append(right & 0xFF)
		data.append((right >> 8) & 0xFF)

	if not _commit_wav_pcm(wav, data):
		_music_playing = false
		return

	if area_cache_key != "":
		_area_wav_cache[area_cache_key] = wav

	_music_player.stream = wav
	_music_player.play()


func _play_area_wav_cached(area_key: String) -> bool:
	"""Play a cached area WAV if available. Returns true on cache hit."""
	if _area_wav_cache.has(area_key):
		print("[MUSIC] Cache hit for area: %s" % area_key)
		_music_player.stream = _area_wav_cache[area_key]
		_music_player.play()
		_music_playing = true
		return true
	return false


func _generate_overworld_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate adventurous overworld theme - C major, uplifting"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	const NOTE_C3 = 130.81
	const NOTE_E3 = 164.81
	const NOTE_F3 = 174.61
	const NOTE_G3 = 196.0
	const NOTE_A3 = 220.0
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_E4 = 329.63
	const NOTE_F4 = 349.23
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_B4 = 493.88
	const NOTE_C5 = 523.25

	var melody = [
		NOTE_C4, 0, NOTE_E4, 0, NOTE_G4, 0, NOTE_E4, 0, NOTE_C4, 0, NOTE_D4, 0, NOTE_E4, 0, 0, 0,
		NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0, NOTE_C4, 0, NOTE_D4, 0, NOTE_E4, 0, NOTE_C4, 0, 0, 0,
		NOTE_G4, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0, NOTE_E4, 0, 0, 0,
		NOTE_C4, 0, NOTE_E4, 0, NOTE_G4, 0, NOTE_C5, 0, NOTE_G4, 0, NOTE_E4, 0, NOTE_C4, 0, 0, 0,
		NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0, NOTE_E4, 0, NOTE_F4, 0, 0, 0,
		NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0, NOTE_C4, 0, NOTE_D4, 0, NOTE_E4, 0, 0, 0,
		NOTE_E4, 0, NOTE_F4, 0, NOTE_G4, 0, NOTE_A4, 0, NOTE_B4, 0, NOTE_A4, 0, NOTE_G4, 0, 0, 0,
		NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0, NOTE_C4, 0, NOTE_D4, NOTE_E4, 0, 0,
	]

	var bass = [
		NOTE_C3, NOTE_C3, NOTE_G3, NOTE_G3, NOTE_C3, NOTE_C3, NOTE_G3, NOTE_G3,
		NOTE_F3, NOTE_F3, NOTE_C3, NOTE_C3, NOTE_G3, NOTE_G3, NOTE_C3, NOTE_C3,
		NOTE_A3, NOTE_A3, NOTE_F3, NOTE_F3, NOTE_G3, NOTE_G3, NOTE_C3, NOTE_C3,
		NOTE_E3, NOTE_E3, NOTE_G3, NOTE_G3, NOTE_A3, NOTE_A3, NOTE_G3, NOTE_G3,
	]

	var sixteenth_dur = beat_duration / 4.0
	var quarter_dur = beat_duration

	for i in range(samples):
		var t = float(i) / rate
		var sixteenth_idx = int(t / sixteenth_dur) % 128
		var quarter_idx = int(t / quarter_dur) % 32
		var t_in_sixteenth = fmod(t, sixteenth_dur) / sixteenth_dur
		var t_in_quarter = fmod(t, quarter_dur) / quarter_dur

		var sample_l = 0.0
		var sample_r = 0.0

		# --- MELODY: SNES triangle lead with vibrato, panned slightly left ---
		var melody_freq = melody[sixteenth_idx]
		if melody_freq > 0:
			var note_t = t_in_sixteenth * sixteenth_dur
			var melody_env = _adsr(note_t, 0.008, 0.055, 0.70, sixteenth_dur * 0.75, sixteenth_dur)
			# Warm overworld lead: vibrato triangle + detuned copy for chorus (depth halved)
			var vfreq = _vibrato_freq(melody_freq, t, 4.8, 0.001, 0.35)
			var mel = _triangle_wave(t * vfreq) * 0.55
			mel += _triangle_wave(t * vfreq * pow(2.0, 5.0 / 1200.0)) * 0.28  # +5 cents
			mel += _triangle_wave(t * vfreq * pow(2.0, -4.0 / 1200.0)) * 0.18  # -4 cents
			mel += sin(t * vfreq * TAU) * 0.12  # Sine for roundness
			mel *= melody_env * 0.20
			# Counter-harmony a 6th above (SNES layered voices)
			var harm_freq = melody_freq * 1.667  # Major 6th
			var harm = _triangle_wave(t * _vibrato_freq(harm_freq, t, 4.8, 0.001, 0.35)) * 0.12 * melody_env
			sample_l += mel * 0.90 + harm * 0.45
			sample_r += mel * 0.75 + harm * 0.90

		# --- BASS: Warm triangle overdrive + sub, center ---
		var bass_freq = bass[quarter_idx] * 0.5
		var bass_note_t = t_in_quarter * quarter_dur
		var bass_env = _adsr(bass_note_t, 0.004, 0.10, 0.72, quarter_dur * 0.82, quarter_dur)
		var bass_val = _snes_bass(t, bass_freq) * 0.19 * bass_env
		sample_l += bass_val
		sample_r += bass_val

		# --- DRUMS: Light walking rhythm ---
		var beat_pos = fmod(t, beat_duration)
		var beat_in_bar = int(t / beat_duration) % 4

		# Gentle kick on beats 1 and 3 only
		if beat_in_bar in [0, 2] and beat_pos < 0.09:
			var kick = _snes_kick(beat_pos, 0.085) * 0.60
			sample_l += kick
			sample_r += kick

		# Soft snare on 2 and 4
		if beat_in_bar in [1, 3] and beat_pos < 0.09:
			var snare = _snes_snare(beat_pos, 0.085) * 0.55
			sample_l += snare * 0.85
			sample_r += snare

		# Light hi-hat on off-beats (8ths)
		var eighth_pos = fmod(t, beat_duration / 2.0)
		if eighth_pos < 0.020:
			var hat = _snes_hihat(eighth_pos, 0.018, false) * 0.50
			sample_l += hat * 0.70
			sample_r += hat

		# tanh soft limiting
		sample_l = tanh(sample_l * 1.10) * 0.85
		sample_r = tanh(sample_r * 1.10) * 0.85
		buffer.append(Vector2(sample_l, sample_r))

	# Reverb: medium hall for open-air overworld feel
	return _apply_reverb(buffer, 0.35, 0.16)


func _generate_village_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate warm village theme - F major, pastoral"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	const NOTE_F3 = 174.61
	const NOTE_A3 = 220.0
	const NOTE_Bb3 = 233.08
	const NOTE_C4 = 261.63
	const NOTE_E4 = 329.63
	const NOTE_F4 = 349.23
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_Bb4 = 466.16
	const NOTE_C5 = 523.25

	var melody = [
		NOTE_F4, NOTE_A4, NOTE_C5, NOTE_A4, NOTE_F4, 0, NOTE_G4, NOTE_A4,
		NOTE_Bb4, NOTE_A4, NOTE_G4, NOTE_F4, NOTE_E4, 0, NOTE_F4, 0,
		NOTE_C4, 0, NOTE_E4, NOTE_F4, NOTE_G4, NOTE_A4, NOTE_Bb4, 0,
		NOTE_A4, NOTE_G4, NOTE_F4, 0, NOTE_F4, 0, 0, 0,
		NOTE_A4, NOTE_G4, NOTE_F4, NOTE_E4, NOTE_F4, NOTE_G4, NOTE_A4, 0,
		NOTE_Bb4, NOTE_A4, NOTE_G4, 0, NOTE_F4, 0, NOTE_G4, 0,
		NOTE_C5, NOTE_Bb4, NOTE_A4, NOTE_G4, NOTE_F4, NOTE_E4, NOTE_F4, 0,
		NOTE_F4, 0, 0, 0, 0, 0, 0, 0,
	]

	var bass = [
		NOTE_F3, NOTE_F3, NOTE_C4, NOTE_C4, NOTE_F3, NOTE_F3, NOTE_C4, NOTE_C4,
		NOTE_Bb3, NOTE_Bb3, NOTE_F3, NOTE_F3, NOTE_C4, NOTE_C4, NOTE_F3, NOTE_F3,
		NOTE_A3, NOTE_A3, NOTE_F3, NOTE_F3, NOTE_Bb3, NOTE_Bb3, NOTE_C4, NOTE_C4,
		NOTE_F3, NOTE_F3, NOTE_C4, NOTE_C4, NOTE_F3, NOTE_F3, NOTE_F3, NOTE_F3,
	]

	var eighth_dur = beat_duration / 2.0
	var quarter_dur = beat_duration

	for i in range(samples):
		var t = float(i) / rate
		var eighth_idx = int(t / eighth_dur) % 64
		var quarter_idx = int(t / quarter_dur) % 32
		var t_in_eighth = fmod(t, eighth_dur) / eighth_dur
		var t_in_quarter = fmod(t, quarter_dur) / quarter_dur

		var sample_l = 0.0
		var sample_r = 0.0

		# --- MELODY: Warm flute-like lead with vibrato ---
		var melody_freq = melody[eighth_idx]
		if melody_freq > 0:
			var note_t = t_in_eighth * eighth_dur
			var melody_env = _adsr(note_t, 0.012, 0.06, 0.78, eighth_dur * 0.80, eighth_dur)
			# Flute-like: sine + triangle with warm vibrato (depth halved)
			var vfreq = _vibrato_freq(melody_freq, t, 4.5, 0.001, 0.35)
			var mel = sin(t * vfreq * TAU) * 0.55         # Sine fundamental (flute)
			mel += _triangle_wave(t * vfreq) * 0.32       # Triangle for body
			mel += sin(t * vfreq * 2.0 * TAU) * 0.10     # Octave harmonic
			mel *= melody_env * 0.20
			# Harmony a third above for warmth (pastoral feel)
			var h_freq = _vibrato_freq(melody_freq * 1.25, t, 4.5, 0.001, 0.35)
			var harm = (sin(t * h_freq * TAU) * 0.6 + _triangle_wave(t * h_freq) * 0.3) * melody_env * 0.10
			# Lead slightly left, harmony slightly right
			sample_l += mel * 0.95 + harm * 0.40
			sample_r += mel * 0.75 + harm * 1.0

		# --- BASS: Pizzicato-style (short decay pluck) ---
		var bass_freq = bass[quarter_idx] * 0.5
		var bass_note_t = t_in_quarter * quarter_dur
		# Short pluck envelope: fast attack, fast decay (pizzicato)
		var pluck_env = exp(-bass_note_t * 8.0)
		var bass_val = sin(t * bass_freq * TAU) * 0.55 + _triangle_wave(t * bass_freq) * 0.30
		bass_val *= 0.16 * pluck_env
		sample_l += bass_val
		sample_r += bass_val

		# --- PERCUSSION: Very light (triangle/woodblock only) ---
		var beat_pos = fmod(t, beat_duration)
		var beat_in_bar = int(t / beat_duration) % 4

		# Soft kick on beat 1 only
		if beat_in_bar == 0 and beat_pos < 0.07:
			var kick = _snes_kick(beat_pos, 0.065) * 0.38
			sample_l += kick
			sample_r += kick

		# Woodblock-like rim on 2 and 4
		if beat_in_bar in [1, 3] and beat_pos < 0.015:
			var rim_env = pow(1.0 - beat_pos / 0.015, 3.0)
			var rim = sin(beat_pos * 900.0 * TAU) * rim_env * 0.09
			sample_l += rim * 0.80
			sample_r += rim

		# Shaker / triangle bell on 8th notes (very quiet)
		var eighth_pos = fmod(t, beat_duration / 2.0)
		if eighth_pos < 0.012:
			var shaker = randf_range(-0.06, 0.06) * pow(1.0 - eighth_pos / 0.012, 3.0)
			sample_l += shaker * 0.75
			sample_r += shaker

		# Soft limit
		sample_l = tanh(sample_l * 1.05) * 0.82
		sample_r = tanh(sample_r * 1.05) * 0.82
		buffer.append(Vector2(sample_l, sample_r))

	# Warm hall reverb for cozy village feel
	return _apply_reverb(buffer, 0.28, 0.18)


func _generate_cave_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate tense cave theme - E minor, mysterious"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	const NOTE_E2 = 82.41
	const NOTE_B2 = 123.47
	const NOTE_A3 = 220.0
	const NOTE_G3 = 196.0
	const NOTE_B3 = 246.94
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_E4 = 329.63
	const NOTE_F4 = 349.23
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_B4 = 493.88

	var melody = [
		NOTE_E4, 0, 0, 0, 0, 0, NOTE_D4, 0, 0, 0, 0, 0, NOTE_E4, 0, 0, 0,
		0, 0, NOTE_G4, 0, 0, 0, NOTE_F4, 0, NOTE_E4, 0, 0, 0, 0, 0, 0, 0,
		NOTE_B4, 0, 0, 0, NOTE_A4, 0, 0, 0, NOTE_G4, 0, 0, 0, NOTE_F4, 0, NOTE_E4, 0,
		0, 0, 0, 0, NOTE_D4, 0, NOTE_E4, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		NOTE_E4, 0, NOTE_F4, 0, NOTE_E4, 0, 0, 0, NOTE_D4, 0, NOTE_E4, 0, 0, 0, 0, 0,
		NOTE_A4, 0, 0, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, 0, 0, 0, 0, 0, 0,
		NOTE_B3, 0, NOTE_C4, 0, NOTE_D4, 0, NOTE_E4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0, 0, 0,
		NOTE_E4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	]

	var bass = [
		NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2, NOTE_B2,
		NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2, NOTE_B2, NOTE_B2, NOTE_E2, NOTE_E2,
		NOTE_E2, NOTE_E2, NOTE_A3, NOTE_A3, NOTE_G3, NOTE_G3, NOTE_E2, NOTE_E2,
		NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2,
	]

	var sixteenth_dur = beat_duration / 4.0
	var quarter_dur = beat_duration

	for i in range(samples):
		var t = float(i) / rate
		var sixteenth_idx = int(t / sixteenth_dur) % 128
		var quarter_idx = int(t / quarter_dur) % 32
		var t_in_sixteenth = fmod(t, sixteenth_dur) / sixteenth_dur
		var t_in_quarter = fmod(t, quarter_dur) / quarter_dur

		var sample_l = 0.0
		var sample_r = 0.0

		# --- MELODY: Eerie hollow lead (triangle + slow vibrato) ---
		var melody_freq = melody[sixteenth_idx]
		if melody_freq > 0:
			var note_t = t_in_sixteenth * sixteenth_dur
			var melody_env = _adsr(note_t, 0.015, 0.08, 0.60, sixteenth_dur * 0.70, sixteenth_dur)
			# Hollow cave lead: triangle with slight vibrato + detuned copy (depth halved)
			var vfreq = _vibrato_freq(melody_freq, t, 3.8, 0.001, 0.35)
			var mel = _triangle_wave(t * vfreq) * 0.55
			mel += _triangle_wave(t * vfreq * 1.008) * 0.30  # Detuned for eerie beating
			mel += sin(t * vfreq * TAU) * 0.15               # Sine for hollow quality
			mel *= melody_env * 0.18
			# Pan slightly to alternate ears for cave echo effect
			sample_l += mel * 0.92
			sample_r += mel * 0.72

		# --- BASS: Deep drone pedal tone ---
		var bass_freq = bass[quarter_idx] * 0.5
		var bass_note_t = t_in_quarter * quarter_dur
		var bass_env = _adsr(bass_note_t, 0.008, 0.12, 0.85, quarter_dur * 0.88, quarter_dur)
		# Pure deep sine for cave resonance
		var bass_tone = sin(t * bass_freq * TAU) * 0.65 + sin(t * bass_freq * 0.5 * TAU) * 0.25
		var bass_val = bass_tone * 0.20 * bass_env
		sample_l += bass_val
		sample_r += bass_val

		# --- PERCUSSION: Very sparse ---
		var beat_pos = fmod(t, beat_duration)
		var beat_in_bar = int(t / beat_duration) % 4

		# Deep cave thud on beat 1 only
		if beat_in_bar == 0 and beat_pos < 0.10:
			var kick = _snes_kick(beat_pos, 0.095) * 0.40
			sample_l += kick
			sample_r += kick

		# --- DRIP EFFECT: Stereo panned cave drips ---
		var drip_time_l = fmod(t * 1.7, 2.5)
		if drip_time_l < 0.035:
			var drip_env = pow(1.0 - drip_time_l / 0.035, 2.5)
			var drip_l = sin(drip_time_l * 1800.0 * TAU) * drip_env * 0.08
			sample_l += drip_l

		var drip_time_r = fmod(t * 1.3 + 0.8, 2.1)
		if drip_time_r < 0.035:
			var drip_env = pow(1.0 - drip_time_r / 0.035, 2.5)
			var drip_r = sin(drip_time_r * 2200.0 * TAU) * drip_env * 0.07
			sample_r += drip_r

		# Subtle cave ambience noise
		sample_l += randf_range(-0.012, 0.012)
		sample_r += randf_range(-0.012, 0.012)

		sample_l = tanh(sample_l * 1.05) * 0.84
		sample_r = tanh(sample_r * 1.05) * 0.84
		buffer.append(Vector2(sample_l, sample_r))

	# Large reverb for cave/dungeon echo
	return _apply_reverb(buffer, 0.50, 0.22)


## ============================================================
## SUBURBAN MUSIC - EarthBound-inspired 90s suburban themes
## ============================================================

func _start_suburban_music() -> void:
	"""Generate EarthBound-inspired suburban overworld theme - cheerful with eerie undercurrent"""
	_music_playing = true
	if _try_play_from_manifest("overworld_suburban"):
		return
	print("[MUSIC] Playing suburban overworld theme")
	if _play_area_wav_cached("suburban"):
		return

	var sample_rate = 22050
	var bpm = 120.0  # Upbeat walking-around-town pace
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_suburban_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate, "suburban")


func _generate_suburban_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate EarthBound-style suburban overworld theme - G major, bright and bouncy.
	   Features: bouncy bass, mellow triangle lead, light percussion, slightly 'off' undercurrent.
	   Think Onett theme - happy on the surface, subtly eerie underneath."""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# G major with occasional blue notes for that EarthBound "off" feeling
	const NOTE_G2 = 98.0
	const NOTE_A2 = 110.0
	const NOTE_B2 = 123.47
	const NOTE_C3 = 130.81
	const NOTE_D3 = 146.83
	const NOTE_E3 = 164.81
	const NOTE_Fs3 = 185.0
	const NOTE_G3 = 196.0
	const NOTE_A3 = 220.0
	const NOTE_B3 = 246.94
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_E4 = 329.63
	const NOTE_Fs4 = 369.99
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_B4 = 493.88
	const NOTE_Bb3 = 233.08  # Blue note - slightly eerie
	const NOTE_Eb4 = 311.13  # Blue note

	# Melody - bouncy, cheerful, with occasional unexpected notes
	# 128 sixteenth notes = 8 bars of 4/4
	var melody = [
		# Bar 1 - Bright opening phrase
		NOTE_G4, 0, NOTE_B4, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_E4, 0, NOTE_D4, 0, NOTE_E4, 0, 0, 0,
		# Bar 2 - Playful bounce
		NOTE_D4, 0, NOTE_E4, 0, NOTE_G4, 0, NOTE_A4, 0, NOTE_B4, 0, 0, 0, NOTE_A4, 0, 0, 0,
		# Bar 3 - Slightly off (blue note snuck in)
		NOTE_G4, 0, NOTE_Fs4, 0, NOTE_E4, 0, NOTE_Eb4, 0, NOTE_D4, 0, 0, 0, NOTE_E4, 0, NOTE_G4, 0,
		# Bar 4 - Resolution
		NOTE_A4, 0, 0, 0, NOTE_G4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		# Bar 5 - Second phrase, higher energy
		NOTE_B4, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_E4, 0, NOTE_G4, 0, NOTE_A4, 0, NOTE_B4, 0, 0, 0,
		# Bar 6 - Syncopated bounce
		0, 0, NOTE_A4, 0, 0, 0, NOTE_G4, 0, NOTE_E4, 0, NOTE_D4, 0, NOTE_E4, 0, NOTE_G4, 0,
		# Bar 7 - Eerie detour (more blue notes)
		NOTE_Bb3, 0, NOTE_C4, 0, NOTE_D4, 0, NOTE_Eb4, 0, NOTE_D4, 0, NOTE_C4, 0, NOTE_B3, 0, 0, 0,
		# Bar 8 - Return to bright
		NOTE_D4, 0, NOTE_G4, 0, NOTE_Fs4, 0, NOTE_G4, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	]

	# Bass - bouncy, walking bassline (EarthBound style)
	# 32 quarter notes = 8 bars
	var bass = [
		NOTE_G2, NOTE_B2, NOTE_D3, NOTE_B2, NOTE_G2, NOTE_A2, NOTE_B2, NOTE_D3,
		NOTE_C3, NOTE_E3, NOTE_G3, NOTE_E3, NOTE_C3, NOTE_D3, NOTE_E3, NOTE_G3,
		NOTE_G2, NOTE_B2, NOTE_D3, NOTE_G3, NOTE_Fs3, NOTE_E3, NOTE_D3, NOTE_B2,
		NOTE_C3, NOTE_D3, NOTE_G2, NOTE_A2, NOTE_B2, NOTE_D3, NOTE_G2, NOTE_G2,
	]

	var sixteenth_dur = beat_duration / 4.0
	var quarter_dur = beat_duration

	for i in range(samples):
		var t = float(i) / rate
		var sixteenth_idx = int(t / sixteenth_dur) % 128
		var quarter_idx = int(t / quarter_dur) % 32
		var t_in_sixteenth = fmod(t, sixteenth_dur) / sixteenth_dur
		var t_in_quarter = fmod(t, quarter_dur) / quarter_dur

		var sample_l = 0.0
		var sample_r = 0.0

		# --- MELODY: Mellow EarthBound triangle lead with chorus + vibrato ---
		var melody_freq = melody[sixteenth_idx]
		if melody_freq > 0:
			var note_t = t_in_sixteenth * sixteenth_dur
			var melody_env = _adsr(note_t, 0.010, 0.06, 0.72, sixteenth_dur * 0.78, sixteenth_dur)
			var vfreq = _vibrato_freq(melody_freq, t, 4.5, 0.001, 0.35)
			# EarthBound-style: triangle lead with detuned warmth
			var mel = _triangle_wave(t * vfreq) * 0.55
			mel += _triangle_wave(t * vfreq * pow(2.0, 5.0 / 1200.0)) * 0.28  # +5 cents chorus
			mel += _pulse_wave(t * vfreq * 0.5, 0.4) * 0.08  # Sub-octave character
			mel += sin(t * vfreq * TAU) * 0.10  # Sine for smoothness
			mel *= melody_env * 0.18
			sample_l += mel * 0.88
			sample_r += mel * 0.78

		# --- BASS: Bouncy EarthBound funk bass (quick pluck decay) ---
		var bass_freq = bass[quarter_idx]
		# Faster decay for EarthBound funk bounce
		var pluck_env = exp(-t_in_quarter * quarter_dur * 5.5)
		var bass_val = (_square_wave(t * bass_freq * 0.5) * 0.55 + sin(t * bass_freq * 0.5 * TAU) * 0.35) * 0.16 * pluck_env
		sample_l += bass_val
		sample_r += bass_val

		# --- PERCUSSION: Snappy EarthBound drum machine ---
		var beat_pos = fmod(t, quarter_dur)
		var beat_in_bar = int(t / quarter_dur) % 4

		# Lighter kick on 1 and 3
		if beat_in_bar in [0, 2] and beat_pos < 0.075:
			var kick = _snes_kick(beat_pos, 0.070) * 0.48
			sample_l += kick
			sample_r += kick

		# Snappy rim-style snare on 2 and 4
		if beat_in_bar in [1, 3] and beat_pos < 0.065:
			var snare = _snes_snare(beat_pos, 0.060) * 0.55
			sample_l += snare * 0.82
			sample_r += snare

		# Tight 8th note hi-hat with off-beat accent
		var eighth_pos = fmod(t, quarter_dur * 0.5)
		var is_offbeat = fmod(t / (quarter_dur * 0.5), 2.0) >= 1.0
		if eighth_pos < 0.018:
			var hat = _snes_hihat(eighth_pos, 0.016, false) * (0.65 if is_offbeat else 0.40)
			sample_l += hat * 0.72
			sample_r += hat

		# --- EERIE UNDERCURRENT: Wandering low tone (EarthBound signature) ---
		var eerie_freq = 82.0 + sin(t * 0.3) * 5.0
		var eerie = sin(t * eerie_freq * TAU) * 0.012 * (0.5 + 0.5 * sin(t * 0.7))
		sample_l += eerie * 0.85
		sample_r += eerie * 1.15  # Slightly more on right for unsettling feel

		sample_l = tanh(sample_l * 1.08) * 0.85
		sample_r = tanh(sample_r * 1.08) * 0.85
		buffer.append(Vector2(sample_l, sample_r))

	# Light suburban reverb - not too big, just a small room
	return _apply_reverb(buffer, 0.22, 0.13)


func _start_suburban_battle_music() -> void:
	"""Generate EarthBound-style funky/psychedelic suburban battle theme"""
	_music_playing = true
	if _try_play_from_manifest("battle_suburban"):
		return
	print("[MUSIC] Playing suburban battle theme")

	var sample_rate = 22050
	var bpm = 140.0  # Urgent, energetic
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_suburban_battle_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate)


func _generate_suburban_battle_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate EarthBound-style suburban battle theme - E minor, funky and psychedelic.
	   Features: syncopated bassline, quirky lead, driving drums, chromatic runs.
	   Think fighting a Cranky Lady or Skate Punk - quirky and intense."""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# E minor with chromatic/blues accents for funky psychedelic feel
	const NOTE_E2 = 82.41
	const NOTE_G2 = 98.0
	const NOTE_A2 = 110.0
	const NOTE_B2 = 123.47
	const NOTE_D3 = 146.83
	const NOTE_E3 = 164.81
	const NOTE_G3 = 196.0
	const NOTE_A3 = 220.0
	const NOTE_Bb3 = 233.08
	const NOTE_B3 = 246.94
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_Ds4 = 311.13  # Blue note
	const NOTE_E4 = 329.63
	const NOTE_Fs4 = 369.99
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_B4 = 493.88
	const NOTE_C5 = 523.25
	const NOTE_D5 = 587.33
	const NOTE_E5 = 659.26

	# Melody - quirky, syncopated, chromatic runs
	# 128 sixteenth notes = 8 bars of 4/4
	var melody = [
		# Bar 1 - Punchy opening riff
		NOTE_E4, 0, NOTE_E4, NOTE_G4, 0, NOTE_A4, 0, NOTE_B4, NOTE_A4, 0, NOTE_G4, 0, NOTE_E4, 0, 0, 0,
		# Bar 2 - Funky syncopation
		0, NOTE_D4, 0, NOTE_E4, 0, 0, NOTE_G4, 0, NOTE_Fs4, 0, NOTE_E4, 0, NOTE_Ds4, 0, NOTE_E4, 0,
		# Bar 3 - Chromatic ascending run
		NOTE_E4, NOTE_Fs4, NOTE_G4, NOTE_A4, NOTE_B4, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_E4, 0, NOTE_D4, 0, 0, 0,
		# Bar 4 - Call and response
		NOTE_B4, 0, NOTE_C5, 0, NOTE_B4, 0, NOTE_A4, 0, 0, 0, NOTE_G4, 0, NOTE_E4, 0, 0, 0,
		# Bar 5 - Higher energy second phrase
		NOTE_E5, 0, NOTE_D5, 0, NOTE_B4, 0, 0, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_A4, 0, NOTE_B4, 0,
		# Bar 6 - Psychedelic bend feel (chromatic descent)
		NOTE_D5, 0, NOTE_C5, 0, NOTE_B4, 0, NOTE_Bb3, 0, NOTE_A3, 0, NOTE_B3, 0, NOTE_E4, 0, 0, 0,
		# Bar 7 - Driving repeated notes
		NOTE_E4, NOTE_E4, 0, NOTE_G4, NOTE_G4, 0, NOTE_A4, NOTE_A4, 0, NOTE_B4, 0, NOTE_A4, NOTE_G4, 0, NOTE_E4, 0,
		# Bar 8 - Resolution with attitude
		NOTE_B4, 0, NOTE_A4, NOTE_G4, NOTE_E4, 0, NOTE_D4, 0, NOTE_E4, 0, 0, 0, 0, 0, 0, 0,
	]

	# Bass - funky, syncopated, EarthBound-style walking/slapping
	# 32 quarter notes = 8 bars
	var bass = [
		NOTE_E2, NOTE_E2, NOTE_G2, NOTE_A2, NOTE_E2, NOTE_B2, NOTE_A2, NOTE_G2,
		NOTE_E2, NOTE_E2, NOTE_D3, NOTE_E3, NOTE_D3, NOTE_B2, NOTE_A2, NOTE_G2,
		NOTE_A2, NOTE_A2, NOTE_B2, NOTE_D3, NOTE_E3, NOTE_E3, NOTE_D3, NOTE_B2,
		NOTE_E2, NOTE_G2, NOTE_A2, NOTE_B2, NOTE_E2, NOTE_E2, NOTE_E2, NOTE_E2,
	]

	var sixteenth_dur = beat_duration / 4.0
	var quarter_dur = beat_duration

	for i in range(samples):
		var t = float(i) / rate
		var sixteenth_idx = int(t / sixteenth_dur) % 128
		var quarter_idx = int(t / quarter_dur) % 32
		var t_in_sixteenth = fmod(t, sixteenth_dur) / sixteenth_dur
		var t_in_quarter = fmod(t, quarter_dur) / quarter_dur

		var sample_l = 0.0
		var sample_r = 0.0

		# --- MELODY: Nasal EarthBound battle lead with chorus ---
		var melody_freq = melody[sixteenth_idx]
		if melody_freq > 0:
			var note_t = t_in_sixteenth * sixteenth_dur
			var melody_env = _adsr(note_t, 0.004, 0.032, 0.68, sixteenth_dur * 0.78, sixteenth_dur)
			# EarthBound battle: narrow pulse (nasal) + detuned copy
			var mel = _pulse_wave(t * melody_freq, 0.28) * 0.55
			mel += _pulse_wave(t * melody_freq * 1.008, 0.30) * 0.28  # Detuned
			mel += _square_wave(t * melody_freq * 0.998) * 0.15        # Slight wide detune
			mel = tanh(mel * 1.3) * 0.78  # Light saturation
			mel *= melody_env * 0.20
			sample_l += mel * 0.85
			sample_r += mel * 0.80

		# --- BASS: Punchy EarthBound slap bass ---
		var bass_freq = bass[quarter_idx] * 0.5
		var pluck_env = exp(-t_in_quarter * quarter_dur * 4.0)  # Tight pluck
		var bass_val = _snes_bass(t, bass_freq) * 0.18 * pluck_env
		sample_l += bass_val
		sample_r += bass_val

		# --- DRUMS: Driving EarthBound funky drums ---
		var beat_pos = fmod(t, quarter_dur)
		var beat_in_bar = int(t / quarter_dur) % 4

		# Kick on 1 and 3
		if beat_in_bar in [0, 2] and beat_pos < 0.080:
			var kick = _snes_kick(beat_pos, 0.075) * 0.55
			sample_l += kick
			sample_r += kick

		# Crisp snare on 2 and 4
		if beat_in_bar in [1, 3] and beat_pos < 0.075:
			var snare = _snes_snare(beat_pos, 0.070) * 0.70
			sample_l += snare * 0.80
			sample_r += snare

		# Funky 16th note hi-hat (accented off-beats)
		var sixteenth_pos = fmod(t, sixteenth_dur)
		var local_sixteenth = int(t / sixteenth_dur) % 4
		if sixteenth_pos < 0.020:
			var is_offbeat = local_sixteenth % 2 != 0
			var hat = _snes_hihat(sixteenth_pos, 0.018, false) * (0.80 if is_offbeat else 0.45)
			sample_l += hat * 0.72
			sample_r += hat

		# Tom fill on last beat of every 4th bar
		var bar_sb = int(t / (quarter_dur * 4)) % 8
		if beat_in_bar == 3 and bar_sb % 4 == 3:
			# sixteenth_pos is already computed: fmod(t, sixteenth_dur)
			var sub_idx_sb = int(beat_pos / sixteenth_dur) % 4  # which 16th within beat
			var tom_pitches_sb = [190.0, 145.0, 105.0, 75.0]
			if sixteenth_pos < 0.13:
				var tom_sb = _snes_tom(sixteenth_pos, tom_pitches_sb[sub_idx_sb], 0.10) * 0.55
				sample_l += tom_sb * 0.80
				sample_r += tom_sb * 0.90

		# Crash on bar 1 of loop
		var abs_bar_sb = int(t / (quarter_dur * 4)) % 16
		if abs_bar_sb == 0 and beat_in_bar == 0 and beat_pos < 0.20:
			var crash_sb = _snes_crash(beat_pos, 0.18) * 0.45
			sample_l += crash_sb * 0.80
			sample_r += crash_sb

		# Psychedelic warble (EarthBound signature texture)
		var warble_freq = 330.0 + sin(t * 3.0) * 30.0
		var warble = sin(t * warble_freq * TAU) * 0.016 * (0.5 + 0.5 * sin(t * 1.5))
		sample_l += warble * 0.80
		sample_r += warble * 1.20  # More right for EarthBound psychedelic width

		sample_l = tanh(sample_l * 1.12) * 0.87
		sample_r = tanh(sample_r * 1.12) * 0.87
		buffer.append(Vector2(sample_l, sample_r))

	return _apply_reverb(buffer, 0.20, 0.11)


## ============================================================
## STEAMPUNK MUSIC - Victorian clockwork adventure themes
## ============================================================

func _start_steampunk_music() -> void:
	"""Generate Victorian steampunk overworld theme - brass-like, march-like, clockwork"""
	_music_playing = true
	if _try_play_from_manifest("overworld_steampunk"):
		return
	print("[MUSIC] Playing steampunk overworld theme")
	if _play_area_wav_cached("steampunk"):
		return

	var sample_rate = 22050
	var bpm = 105.0  # March-like, dignified pace
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_steampunk_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate, "steampunk")


func _generate_steampunk_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate Victorian steampunk overworld theme - Bb major, brass and clockwork.
	   Features: brass-like square waves, ticking clock percussion, pipe organ undertones,
	   march rhythm. Like exploring a clockwork city full of gears and steam."""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# Bb major / F mixolydian - adventurous, brass-band feel
	const NOTE_Bb1 = 58.27
	const NOTE_F2 = 87.31
	const NOTE_Bb2 = 116.54
	const NOTE_C3 = 130.81
	const NOTE_D3 = 146.83
	const NOTE_Eb3 = 155.56
	const NOTE_F3 = 174.61
	const NOTE_G3 = 196.0
	const NOTE_A3 = 220.0
	const NOTE_Bb3 = 233.08
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_Eb4 = 311.13
	const NOTE_F4 = 349.23
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_Bb4 = 466.16
	const NOTE_C5 = 523.25
	const NOTE_D5 = 587.33

	# Melody - stately brass fanfare, march-like
	# 128 sixteenth notes = 8 bars of 4/4
	var melody = [
		# Bar 1 - Brass fanfare opening
		NOTE_Bb4, 0, 0, 0, NOTE_D5, 0, 0, 0, NOTE_C5, 0, NOTE_Bb4, 0, NOTE_A4, 0, 0, 0,
		# Bar 2 - March-like dotted rhythm
		NOTE_Bb4, 0, 0, NOTE_A4, 0, 0, NOTE_G4, 0, 0, 0, NOTE_F4, 0, 0, 0, 0, 0,
		# Bar 3 - Ascending brass line
		NOTE_F4, 0, NOTE_G4, 0, NOTE_A4, 0, NOTE_Bb4, 0, NOTE_C5, 0, 0, 0, NOTE_D5, 0, 0, 0,
		# Bar 4 - Resolution with trill feel
		NOTE_C5, 0, NOTE_Bb4, 0, NOTE_C5, 0, NOTE_Bb4, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		# Bar 5 - Second phrase, more adventurous
		NOTE_D5, 0, 0, 0, NOTE_C5, 0, NOTE_Bb4, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, 0, 0,
		# Bar 6 - Clockwork-like mechanical repetition
		NOTE_G4, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_A4, 0, NOTE_Bb4, 0, NOTE_C5, 0, NOTE_Bb4, 0, 0, 0,
		# Bar 7 - Low brass countermelody
		NOTE_D4, 0, NOTE_F4, 0, NOTE_Bb4, 0, 0, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_Eb4, 0,
		# Bar 8 - Grand cadence
		NOTE_F4, 0, 0, 0, NOTE_Bb4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	]

	# Bass - steady march bass, oom-pah style
	# 32 quarter notes = 8 bars
	var bass = [
		NOTE_Bb2, NOTE_F2, NOTE_Bb2, NOTE_F2, NOTE_Bb2, NOTE_F2, NOTE_C3, NOTE_F2,
		NOTE_Eb3, NOTE_Bb1, NOTE_Eb3, NOTE_Bb1, NOTE_F3, NOTE_C3, NOTE_F3, NOTE_C3,
		NOTE_Bb2, NOTE_F2, NOTE_Bb2, NOTE_F2, NOTE_G3, NOTE_D3, NOTE_Eb3, NOTE_Bb1,
		NOTE_F3, NOTE_C3, NOTE_Bb2, NOTE_F2, NOTE_Bb2, NOTE_Bb2, NOTE_Bb1, NOTE_Bb1,
	]

	var sixteenth_dur = beat_duration / 4.0
	var quarter_dur = beat_duration

	for i in range(samples):
		var t = float(i) / rate
		var sixteenth_idx = int(t / sixteenth_dur) % 128
		var quarter_idx = int(t / quarter_dur) % 32
		var t_in_sixteenth = fmod(t, sixteenth_dur) / sixteenth_dur
		var t_in_quarter = fmod(t, quarter_dur) / quarter_dur

		var sample = 0.0

		# Melody - brass-like: square + pulse layered for rich harmonic content
		var melody_freq = melody[sixteenth_idx]
		if melody_freq > 0:
			var melody_env = pow(1.0 - t_in_sixteenth, 0.5)
			# Bright square for brass attack
			sample += _square_wave(t * melody_freq) * 0.12 * melody_env
			# Pulse wave for nasal brass body
			sample += _pulse_wave(t * melody_freq, 0.35) * 0.08 * melody_env
			# Octave-below for fullness (organ-like)
			sample += _triangle_wave(t * melody_freq * 0.5) * 0.04 * melody_env

		# Bass - deep, stately, oom-pah march feel
		var bass_freq = bass[quarter_idx] * 0.5
		var bass_env = pow(1.0 - t_in_quarter * 0.5, 0.8)
		sample += _square_wave(t * bass_freq) * 0.14 * bass_env
		# Pipe organ sub-bass
		sample += sin(t * bass_freq * TAU) * 0.1

		# Clock tick percussion - the signature steampunk element
		var beat_pos = fmod(t, quarter_dur)
		var beat_in_bar = int(t / quarter_dur) % 4

		# Clock tick on every beat (high metallic click)
		if beat_pos < 0.005:
			var tick_env = pow(1.0 - beat_pos / 0.005, 4.0)
			sample += sin(beat_pos * 4000 * TAU) * tick_env * 0.06
			sample += sin(beat_pos * 6000 * TAU) * tick_env * 0.03

		# Tock (lower) on offbeats
		var half_beat = fmod(t + quarter_dur * 0.5, quarter_dur)
		if half_beat < 0.005:
			var tock_env = pow(1.0 - half_beat / 0.005, 4.0)
			sample += sin(half_beat * 2000 * TAU) * tock_env * 0.04

		# March snare on 2 and 4
		if beat_in_bar in [1, 3] and beat_pos < 0.025:
			var snare_env = pow(1.0 - beat_pos / 0.025, 2.0)
			sample += randf_range(-0.1, 0.1) * snare_env
			sample += sin(beat_pos * 500 * TAU) * snare_env * 0.04

		# Bass drum on 1 and 3
		if beat_in_bar in [0, 2] and beat_pos < 0.03:
			var kick_env = pow(1.0 - beat_pos / 0.03, 2.0)
			sample += sin(beat_pos * 50 * TAU) * kick_env * 0.12

		# Subtle gear/mechanism ambience - very quiet ticking pattern
		var gear_rate = 8.0  # Ticks per second
		var gear_pos = fmod(t * gear_rate, 1.0)
		if gear_pos < 0.01:
			var gear_env = pow(1.0 - gear_pos / 0.01, 3.0)
			sample += sin(gear_pos * 3000 * TAU) * gear_env * 0.015

		# Gentle steam whistle every 4 bars (atmospheric)
		var four_bar = fmod(t, quarter_dur * 16)
		var whistle_start = quarter_dur * 15.5
		if four_bar >= whistle_start and four_bar < whistle_start + 0.15:
			var whistle_t = four_bar - whistle_start
			var whistle_env = sin(whistle_t / 0.15 * PI) * 0.03
			sample += sin(whistle_t * 1200 * TAU) * whistle_env

		# Stereo spread: main melody left, whistle/ticks slightly right
		var s = tanh(sample * 1.08) * 0.86
		buffer.append(Vector2(s * 0.92, s))

	# Medium reverb for Victorian hall feel
	return _apply_reverb(buffer, 0.32, 0.16)


func _start_urban_battle_music() -> void:
	"""Generate aggressive steampunk/urban battle theme - steam-powered urgency"""
	_music_playing = true
	if _try_play_from_manifest("battle_steampunk"):
		return
	print("[MUSIC] Playing urban battle theme")

	var sample_rate = 22050
	var bpm = 135.0  # Driving, steam-powered urgency
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_urban_battle_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate)


func _generate_urban_battle_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate aggressive steampunk battle theme - D minor, brass fanfares and clanking metal.
	   Features: driving brass riffs, pounding machinery drums, steam hiss accents,
	   metallic percussion. Steam-powered urgency, like a fight in a clockwork arena."""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# D minor - dark, aggressive, with brass-like harmonics
	const NOTE_D2 = 73.42
	const NOTE_A2 = 110.0
	const NOTE_D3 = 146.83
	const NOTE_E3 = 164.81
	const NOTE_F3 = 174.61
	const NOTE_G3 = 196.0
	const NOTE_A3 = 220.0
	const NOTE_Bb3 = 233.08
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_E4 = 329.63
	const NOTE_F4 = 349.23
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_Bb4 = 466.16
	const NOTE_C5 = 523.25
	const NOTE_D5 = 587.33

	# Melody - aggressive brass riffs, fanfare-like battle calls
	# 128 sixteenth notes = 8 bars of 4/4
	var melody = [
		# Bar 1 - Battle fanfare opening
		NOTE_D4, 0, NOTE_D4, 0, NOTE_F4, 0, NOTE_A4, 0, NOTE_D5, 0, 0, 0, NOTE_C5, 0, NOTE_Bb4, 0,
		# Bar 2 - Descending brass run
		NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0, 0, 0, 0, 0, NOTE_F4, 0,
		# Bar 3 - Syncopated brass stabs
		NOTE_A4, 0, 0, NOTE_A4, 0, 0, NOTE_Bb4, 0, 0, NOTE_A4, 0, 0, NOTE_G4, 0, NOTE_F4, 0,
		# Bar 4 - Clanking rhythm
		NOTE_D4, NOTE_D4, 0, NOTE_F4, NOTE_F4, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_D4, 0, 0, 0,
		# Bar 5 - Rising tension
		NOTE_Bb4, 0, NOTE_A4, 0, NOTE_Bb4, 0, NOTE_C5, 0, NOTE_D5, 0, 0, 0, NOTE_C5, 0, 0, 0,
		# Bar 6 - Machine-gun brass
		NOTE_A4, NOTE_A4, NOTE_A4, 0, NOTE_G4, NOTE_G4, NOTE_G4, 0, NOTE_F4, NOTE_F4, NOTE_F4, 0, NOTE_E4, 0, 0, 0,
		# Bar 7 - Climactic phrase
		NOTE_D5, 0, NOTE_C5, 0, NOTE_Bb4, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0,
		# Bar 8 - Resolving power chords
		NOTE_D4, 0, NOTE_F4, 0, NOTE_A4, 0, NOTE_D4, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	]

	# Bass - heavy, piston-like pumping
	# 32 quarter notes = 8 bars
	var bass = [
		NOTE_D2, NOTE_D2, NOTE_D2, NOTE_A2, NOTE_D2, NOTE_D2, NOTE_F3, NOTE_A2,
		NOTE_D3, NOTE_D3, NOTE_G3, NOTE_G3, NOTE_A3, NOTE_A3, NOTE_A2, NOTE_A2,
		NOTE_Bb3, NOTE_Bb3, NOTE_A3, NOTE_A3, NOTE_G3, NOTE_G3, NOTE_F3, NOTE_F3,
		NOTE_D2, NOTE_A2, NOTE_D3, NOTE_A2, NOTE_D2, NOTE_D2, NOTE_D2, NOTE_D2,
	]

	var sixteenth_dur = beat_duration / 4.0
	var quarter_dur = beat_duration

	for i in range(samples):
		var t = float(i) / rate
		var sixteenth_idx = int(t / sixteenth_dur) % 128
		var quarter_idx = int(t / quarter_dur) % 32
		var t_in_sixteenth = fmod(t, sixteenth_dur) / sixteenth_dur
		var t_in_quarter = fmod(t, quarter_dur) / quarter_dur

		var sample = 0.0

		# Melody - layered square waves for aggressive brass tone
		var melody_freq = melody[sixteenth_idx]
		if melody_freq > 0:
			var melody_env = pow(1.0 - t_in_sixteenth, 0.3)
			# Primary brass voice: bright square
			sample += _square_wave(t * melody_freq) * 0.14 * melody_env
			# Secondary: pulse for nasal brass edge
			sample += _pulse_wave(t * melody_freq, 0.3) * 0.08 * melody_env
			# Octave doubling for power
			sample += _square_wave(t * melody_freq * 0.5) * 0.05 * melody_env

		# Bass - heavy, grinding, piston-like
		var bass_freq = bass[quarter_idx] * 0.5
		var bass_env = pow(1.0 - t_in_quarter * 0.4, 0.8)
		sample += _square_wave(t * bass_freq) * 0.16 * bass_env
		# Deep sub for rumble
		sample += sin(t * bass_freq * 0.5 * TAU) * 0.12

		# Percussion - heavy machinery battle drums
		var beat_pos = fmod(t, quarter_dur)
		var beat_in_bar = int(t / quarter_dur) % 4

		# Pounding kick on every beat (relentless piston)
		if beat_pos < 0.05:
			var kick_env = pow(1.0 - beat_pos / 0.05, 2.5)
			sample += sin(beat_pos * 55 * TAU) * kick_env * 0.25
			sample += sin(beat_pos * 28 * TAU) * kick_env * 0.15  # Sub thump

		# Metal clang snare on 2 and 4
		if beat_in_bar in [1, 3] and beat_pos < 0.04:
			var snare_env = pow(1.0 - beat_pos / 0.04, 1.8)
			sample += randf_range(-0.25, 0.25) * snare_env
			sample += sin(beat_pos * 900 * TAU) * snare_env * 0.1  # Metallic ring
			sample += sin(beat_pos * 1300 * TAU) * snare_env * 0.05

		# Clanking 16th-note hi-hats (gear teeth)
		var sixteenth_pos = fmod(t, sixteenth_dur)
		if sixteenth_pos < 0.012:
			var clank_env = pow(1.0 - sixteenth_pos / 0.012, 3.5)
			sample += randf_range(-0.06, 0.06) * clank_env
			sample += sin(sixteenth_pos * 3500 * TAU) * clank_env * 0.04

		# Steam hiss accent every 2 beats (pressure release)
		var two_beat = fmod(t, quarter_dur * 2)
		var hiss_start = quarter_dur * 1.75
		if two_beat >= hiss_start and two_beat < hiss_start + 0.06:
			var hiss_t = two_beat - hiss_start
			var hiss_env = pow(1.0 - hiss_t / 0.06, 1.2)
			sample += randf_range(-0.08, 0.08) * hiss_env

		# Tom fill on last beat of every 4th bar (hammering metal descent)
		var bar_ub = int(t / (quarter_dur * 4)) % 8
		if beat_in_bar == 3 and bar_ub % 4 == 3:
			var sub_idx_ub = int(beat_pos / sixteenth_dur) % 4  # which 16th within beat
			var tom_pitches_ub = [180.0, 140.0, 100.0, 70.0]
			if sixteenth_pos < 0.12:
				var tom_ub = _snes_tom(sixteenth_pos, tom_pitches_ub[sub_idx_ub], 0.10) * 0.60
				sample += tom_ub

		# Crash on bar 1 of loop
		var abs_bar_ub = int(t / (quarter_dur * 4)) % 16
		if abs_bar_ub == 0 and beat_in_bar == 0 and beat_pos < 0.18:
			var crash_ub = _snes_crash(beat_pos, 0.16) * 0.50
			sample += crash_ub * 0.85

		# Grinding industrial noise floor (slight stereo spread)
		sample += randf_range(-0.012, 0.012)

		var s = tanh(sample * 1.12) * 0.88
		buffer.append(Vector2(s * 0.90, s))

	return _apply_reverb(buffer, 0.28, 0.14)


func _start_industrial_music() -> void:
	"""Generate heavy industrial factory theme - D minor, rhythmic machinery"""
	_music_playing = true
	if _try_play_from_manifest("overworld_industrial"):
		return
	print("[MUSIC] Playing industrial theme")
	if _play_area_wav_cached("industrial"):
		return
	## NOT the exclusion — the default publish ships overworld_industrial. The reason is COST: generating is 1.9s of main-thread GDScript.
	if _try_play_from_manifest("overworld_medieval"):
		return

	var sample_rate = 22050
	var bpm = 110.0  # Steady, relentless machine tempo
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_industrial_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate, "industrial")


func _generate_industrial_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate heavy industrial theme - D minor, mechanical rhythm, oppressive
	   Features: pounding bass, metallic percussion, minor key melody, machine-like repetition"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# D minor / Dm pentatonic - dark, oppressive
	const NOTE_D2 = 73.42
	const NOTE_A2 = 110.0
	const NOTE_D3 = 146.83
	const NOTE_F3 = 174.61
	const NOTE_G3 = 196.0
	const NOTE_A3 = 220.0
	const NOTE_Bb3 = 233.08
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_E4 = 329.63
	const NOTE_F4 = 349.23
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_Bb4 = 466.16

	# Melody - sparse, mechanical, repetitive (like an alarm or machine signal)
	# 128 sixteenth notes = 8 bars of 4/4
	var melody = [
		NOTE_D4, 0, 0, 0, NOTE_F4, 0, 0, 0, NOTE_D4, 0, NOTE_E4, 0, NOTE_D4, 0, 0, 0,
		NOTE_A3, 0, 0, 0, NOTE_Bb3, 0, NOTE_A3, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		NOTE_D4, 0, 0, 0, NOTE_F4, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0, 0, 0,
		NOTE_A3, 0, 0, 0, NOTE_C4, 0, NOTE_Bb3, 0, NOTE_A3, 0, 0, 0, 0, 0, 0, 0,
		NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, 0, 0, NOTE_E4, 0, NOTE_D4, 0, 0, 0, 0, 0,
		NOTE_Bb4, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0, NOTE_E4, 0, NOTE_D4, 0, 0, 0, 0, 0,
		NOTE_D4, 0, NOTE_D4, 0, NOTE_F4, 0, NOTE_D4, 0, NOTE_A3, 0, 0, 0, NOTE_D4, 0, 0, 0,
		0, 0, 0, 0, NOTE_A3, 0, NOTE_D4, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	]

	# Bass - heavy, pounding, machine-like repetition
	# 32 quarter notes = 8 bars
	var bass = [
		NOTE_D2, NOTE_D2, NOTE_D2, NOTE_A2, NOTE_D2, NOTE_D2, NOTE_D3, NOTE_A2,
		NOTE_D2, NOTE_D2, NOTE_D2, NOTE_A2, NOTE_D2, NOTE_D2, NOTE_D3, NOTE_A2,
		NOTE_F3, NOTE_F3, NOTE_D2, NOTE_D2, NOTE_G3, NOTE_G3, NOTE_A2, NOTE_A2,
		NOTE_D2, NOTE_D2, NOTE_D2, NOTE_A2, NOTE_D2, NOTE_D2, NOTE_D2, NOTE_D2,
	]

	var sixteenth_dur = beat_duration / 4.0
	var quarter_dur = beat_duration

	for i in range(samples):
		var t = float(i) / rate
		var sixteenth_idx = int(t / sixteenth_dur) % 128
		var quarter_idx = int(t / quarter_dur) % 32
		var t_in_sixteenth = fmod(t, sixteenth_dur) / sixteenth_dur
		var t_in_quarter = fmod(t, quarter_dur) / quarter_dur

		var sample = 0.0

		# Melody - harsh pulse wave for industrial/metallic tone
		var melody_freq = melody[sixteenth_idx]
		if melody_freq > 0:
			var melody_env = pow(1.0 - t_in_sixteenth, 0.35)
			# Pulse wave with narrow duty cycle for harsh, nasal sound
			sample += _pulse_wave(t * melody_freq, 0.3) * 0.15 * melody_env
			# Slight detune for gritty texture
			sample += _pulse_wave(t * melody_freq * 1.005, 0.25) * 0.07 * melody_env

		# Bass - heavy square wave, almost subsonic rumble
		var bass_freq = bass[quarter_idx] * 0.5
		var bass_env = pow(1.0 - t_in_quarter * 0.6, 0.8)
		sample += _square_wave(t * bass_freq) * 0.18 * bass_env
		# Sub bass rumble
		sample += sin(t * bass_freq * 0.5 * TAU) * 0.12

		# Machine percussion - pounding kick on every beat
		var beat_pos = fmod(t, quarter_dur)
		if beat_pos < 0.04:
			var kick_env = pow(1.0 - beat_pos / 0.04, 2.5)
			sample += sin(beat_pos * 45 * TAU) * kick_env * 0.22

		# Anvil/clang on offbeats (metallic percussion)
		var half_beat = fmod(t + quarter_dur * 0.5, quarter_dur)
		if half_beat < 0.02:
			var clang_env = pow(1.0 - half_beat / 0.02, 3.0)
			sample += sin(half_beat * 3200 * TAU) * clang_env * 0.08
			sample += sin(half_beat * 4700 * TAU) * clang_env * 0.04

		# Hissing steam noise on beat 3 of each bar
		var bar_pos = fmod(t, quarter_dur * 4)
		var beat3_start = quarter_dur * 2
		var steam_pos = bar_pos - beat3_start
		if steam_pos > 0 and steam_pos < 0.08:
			var steam_env = pow(1.0 - steam_pos / 0.08, 1.5)
			sample += randf_range(-0.06, 0.06) * steam_env

		# Subtle grinding noise floor (factory ambience)
		sample += randf_range(-0.015, 0.015)

		var s = tanh(sample * 1.05) * 0.84
		buffer.append(Vector2(s, s * 0.95))

	# Large reverb for big factory space
	return _apply_reverb(buffer, 0.40, 0.18)


func _start_futuristic_music() -> void:
	"""Generate cold digital ambient theme - B minor/diminished, synth pads, arpeggiated sequences"""
	_music_playing = true
	if _try_play_from_manifest("overworld_digital"):
		return
	print("[MUSIC] Playing futuristic digital theme")
	if _play_area_wav_cached("futuristic"):
		return
	## NOT the exclusion — the default publish ships overworld_digital. The reason is COST: generating is 3.8s of main-thread GDScript.
	if _try_play_from_manifest("overworld_medieval"):
		return

	var sample_rate = 22050
	var bpm = 85.0  # Measured, clinical tempo
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_futuristic_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate, "futuristic")


func _generate_futuristic_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate cold digital ambient theme - B minor/diminished, clinical
	   Features: detuned synth pads, arpeggiated sequences, cold tonality, digital artifacts"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# B minor / B diminished - cold, clinical, digital
	const NOTE_B1 = 61.74
	const NOTE_Fs2 = 92.50
	const NOTE_B2 = 123.47
	const NOTE_D3 = 146.83
	const NOTE_E3 = 164.81
	const NOTE_Fs3 = 185.0
	const NOTE_A3 = 220.0
	const NOTE_B3 = 246.94
	const NOTE_Cs4 = 277.18
	const NOTE_D4 = 293.66
	const NOTE_E4 = 329.63
	const NOTE_Fs4 = 369.99
	const NOTE_A4 = 440.0
	const NOTE_B4 = 493.88
	const NOTE_Cs5 = 554.37
	const NOTE_D5 = 587.33

	# Arpeggio pattern - cold, precise, sequencer-like
	# 64 sixteenth notes = 4 bars, repeated twice = 8 bars
	var arpeggio = [
		NOTE_B3, NOTE_D4, NOTE_Fs4, NOTE_B4, NOTE_Fs4, NOTE_D4, NOTE_B3, 0,
		NOTE_E4, NOTE_A4, NOTE_Cs5, NOTE_A4, NOTE_E4, 0, NOTE_D4, 0,
		NOTE_B3, NOTE_D4, NOTE_Fs4, NOTE_B4, NOTE_D5, NOTE_B4, NOTE_Fs4, 0,
		NOTE_Cs4, NOTE_E4, NOTE_A4, NOTE_E4, NOTE_Cs4, 0, NOTE_B3, 0,
		NOTE_B3, NOTE_Fs4, NOTE_D4, NOTE_B4, NOTE_Fs4, NOTE_D4, NOTE_B3, 0,
		NOTE_E4, NOTE_Cs5, NOTE_A4, NOTE_E4, 0, NOTE_D4, NOTE_E4, 0,
		NOTE_Fs4, NOTE_B4, NOTE_D5, NOTE_B4, NOTE_Fs4, NOTE_D4, NOTE_B3, 0,
		NOTE_A4, NOTE_E4, NOTE_Cs4, NOTE_E4, 0, 0, 0, 0,
	]

	# Pad chords - long, sustained, detuned for digital shimmer
	var pad_chords = [
		[NOTE_B2, NOTE_D3, NOTE_Fs3],      # Bm
		[NOTE_E3, NOTE_A3, NOTE_Cs4],       # A/E
		[NOTE_D3, NOTE_Fs3, NOTE_A3],       # D
		[NOTE_Fs3, NOTE_B3, NOTE_D4],       # Bm/F#
	]

	# Bass drone - sub-bass pulse
	var bass = [
		NOTE_B1, NOTE_B1, NOTE_B1, NOTE_B1, NOTE_B1, NOTE_B1, NOTE_Fs2, NOTE_Fs2,
		NOTE_E3, NOTE_E3, NOTE_E3, NOTE_E3, NOTE_B1, NOTE_B1, NOTE_B1, NOTE_B1,
		NOTE_D3, NOTE_D3, NOTE_D3, NOTE_D3, NOTE_Fs2, NOTE_Fs2, NOTE_Fs2, NOTE_Fs2,
		NOTE_B1, NOTE_B1, NOTE_B1, NOTE_B1, NOTE_B1, NOTE_B1, NOTE_B1, NOTE_B1,
	]

	var sixteenth_dur = beat_duration / 4.0
	var quarter_dur = beat_duration
	var half_bar_dur = quarter_dur * 2

	for i in range(samples):
		var t = float(i) / rate
		var sixteenth_idx = int(t / sixteenth_dur) % 64
		var quarter_idx = int(t / quarter_dur) % 32
		var t_in_sixteenth = fmod(t, sixteenth_dur) / sixteenth_dur
		var chord_idx = int(t / (half_bar_dur * 4)) % 4

		var sample = 0.0

		# Arpeggiated sequence (triangle wave - cold, precise)
		var arp_freq = arpeggio[sixteenth_idx]
		if arp_freq > 0:
			var arp_env = pow(1.0 - t_in_sixteenth, 0.5)
			sample += _triangle_wave(t * arp_freq) * 0.14 * arp_env
			sample += sin(t * arp_freq * 2.0 * TAU) * 0.04 * arp_env * arp_env

		# Synth pad (detuned oscillators for shimmer)
		var chord = pad_chords[chord_idx]
		for note_freq in chord:
			var detune_amount = 0.003
			var pad_freq1 = note_freq * (1.0 + detune_amount)
			var pad_freq2 = note_freq * (1.0 - detune_amount)
			sample += _triangle_wave(t * pad_freq1) * 0.04
			sample += _triangle_wave(t * pad_freq2) * 0.04
			sample += sin(t * note_freq * TAU) * 0.03

		# Sub-bass drone (sine wave)
		var bass_freq = bass[quarter_idx] * 0.5
		var bass_env = 0.8 + sin(t * 0.3) * 0.2
		sample += sin(t * bass_freq * TAU) * 0.10 * bass_env

		# Digital percussion (minimal cold clicks)
		var beat_pos = fmod(t, quarter_dur)
		if beat_pos < 0.008:
			var click_env = pow(1.0 - beat_pos / 0.008, 4.0)
			sample += sin(beat_pos * 6000 * TAU) * click_env * 0.06

		# Hi-hat style digital noise on offbeats
		var half_beat = fmod(t + quarter_dur * 0.5, quarter_dur)
		if half_beat < 0.012:
			var hat_env = pow(1.0 - half_beat / 0.012, 3.0)
			var noise_phase = sin(t * 12345.6789) * cos(t * 9876.5432)
			sample += noise_phase * hat_env * 0.04

		# Digital artifacts (occasional glitch blips every 4th bar)
		var bar_time = fmod(t, quarter_dur * 16)
		if bar_time > quarter_dur * 12 and bar_time < quarter_dur * 12 + 0.03:
			var glitch_t = bar_time - quarter_dur * 12
			var glitch_env = pow(1.0 - glitch_t / 0.03, 2.0)
			sample += sin(glitch_t * 8000 * TAU) * glitch_env * 0.05

		# Ambient hum (subtle high-frequency carrier for "digital air")
		sample += sin(t * 4000 * TAU) * 0.005 * (0.5 + sin(t * 0.7) * 0.5)

		# Slight stereo - arpeggios lean left, pads lean right
		var s = tanh(sample * 1.05) * 0.85
		buffer.append(Vector2(s * 0.95, s))

	# Spacious reverb for cold digital void
	return _apply_reverb(buffer, 0.38, 0.20)


## ============================================================================
## AUTOGRIND AMBIENT MUSIC
## ============================================================================
## Plays when autogrind is active: lo-fi, analytical, calm but with urgency.
## "System monitoring music" — the player is watching automation, not fighting.
## Style: slow ambient electronic pulse, sparse arpeggios, subtle noise floor.
## Key: D Dorian (modal — analytical but not bleak). BPM: 72 (slow, measured).

func _start_autogrind_music() -> void:
	"""Generate and play the autogrind ambient monitoring loop."""
	_music_playing = true
	if _try_play_from_manifest("autogrind"):
		return
	print("[MUSIC] Playing autogrind ambient theme")
	if _play_area_wav_cached("autogrind"):
		return

	var sample_rate = 22050
	var bpm = 72.0
	var bars = 16
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_autogrind_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate, "autogrind")


func _generate_autogrind_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Autogrind ambient loop — D Dorian, 72 BPM, 16 bars.
	   Layers: slow pad chord, sparse arpeggio, soft kick pulse, subtle noise floor.
	   Analytical and calm, with enough motion to feel like a system is running."""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_dur = 60.0 / bpm
	var sixteenth_dur = beat_dur / 4.0
	var bar_dur = beat_dur * 4.0

	# D Dorian frequencies — analytical, not gloomy
	const NOTE_D2 = 73.42
	const NOTE_A2 = 110.0
	const NOTE_D3 = 146.83
	const NOTE_E3 = 164.81
	const NOTE_F3 = 174.61
	const NOTE_A3 = 220.0
	const NOTE_B3 = 246.94
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_E4 = 329.63
	const NOTE_F4 = 349.23
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_B4 = 493.88

	# Sparse arpeggio — 8 bars of 32 sixteenth notes, mostly rests
	# Pattern plays notes only every 2-4 steps — analytical breathing room
	var arp_pattern = [
		NOTE_D3, 0, 0, NOTE_A3,   0, NOTE_F3, 0, 0,   NOTE_E3, 0, 0, NOTE_B3,  0, 0, NOTE_A3, 0,
		NOTE_D3, 0, NOTE_F3, 0,   NOTE_A3, 0, 0, NOTE_C4,  0, NOTE_D4, 0, 0,  NOTE_A3, 0, NOTE_E3, 0,
		NOTE_D3, 0, 0, NOTE_G4,   0, NOTE_F4, 0, 0,   NOTE_E4, 0, NOTE_B3, 0,  0, 0, NOTE_A3, 0,
		NOTE_D3, 0, NOTE_A3, 0,   0, NOTE_E4, 0, NOTE_D4,  NOTE_A3, 0, 0, NOTE_F3,  0, NOTE_E3, 0, 0,
	]
	var arp_len = arp_pattern.size()  # 64 steps = 4 bars, repeats

	# Pad chords — slow harmonic movement, 4 bars each
	var pad_chords = [
		[NOTE_D3, NOTE_F3, NOTE_A3],     # Dm
		[NOTE_A2, NOTE_E3, NOTE_A3],     # Am
		[NOTE_F3, NOTE_A3, NOTE_C4],     # F
		[NOTE_E3, NOTE_G4 * 0.5, NOTE_B3],  # Em (G dropped octave)
	]

	# Slow bass drone — quarter notes, D pedal with occasional movement
	var bass_pattern = [
		NOTE_D2, NOTE_D2, NOTE_D2, NOTE_D2,  # Bar 1
		NOTE_A2, NOTE_A2, NOTE_D2, NOTE_D2,  # Bar 2
		NOTE_D2, NOTE_F3 * 0.5, NOTE_D2, NOTE_D2,  # Bar 3
		NOTE_E3 * 0.5, NOTE_E3 * 0.5, NOTE_D2, NOTE_D2,  # Bar 4
	]

	for i in range(samples):
		var t = float(i) / rate
		var sample_l = 0.0
		var sample_r = 0.0

		# --- SLOW SYNTH PAD ---
		# Four-bar chord cycle, very slow attack (0.5 beat) for ambient float
		var chord_idx = int(t / (bar_dur * 4)) % 4
		var chord = pad_chords[chord_idx]
		var bar_t = fmod(t, bar_dur * 4)
		var pad_env = min(bar_t / (beat_dur * 2.0), 1.0)  # 2-beat fade-in per cycle
		for note_freq in chord:
			# Three detuned oscillators for shimmer
			var d = 0.0025
			var v1 = _triangle_wave(t * note_freq * (1.0 + d)) * 0.30
			var v2 = _triangle_wave(t * note_freq * (1.0 - d)) * 0.28
			var v3 = sin(t * note_freq * TAU) * 0.18
			var pad_mix = (v1 + v2 + v3) * pad_env * 0.045
			sample_l += pad_mix * 0.85
			sample_r += pad_mix * 1.0

		# --- SPARSE ARPEGGIO ---
		# Triangle wave — analytical, cold, precise
		var arp_idx = int(t / sixteenth_dur) % arp_len
		var t_in_sixteenth = fmod(t, sixteenth_dur) / sixteenth_dur
		var arp_freq = arp_pattern[arp_idx]
		if arp_freq > 0:
			var arp_env = pow(1.0 - t_in_sixteenth, 0.6)
			var arp_tone = _triangle_wave(t * arp_freq) * 0.55
			# Detuned echo voice for width
			arp_tone += _triangle_wave(t * arp_freq * 1.004) * 0.20
			var av = arp_tone * arp_env * 0.12
			# Arpeggios lean slightly left
			sample_l += av * 1.0
			sample_r += av * 0.70

		# --- BASS DRONE ---
		# Quarter-note pulse, triangle + sub sine, soft envelope
		var bass_quarter_idx = int(t / beat_dur) % bass_pattern.size()
		var t_in_quarter = fmod(t, beat_dur) / beat_dur
		var bass_freq = bass_pattern[bass_quarter_idx]
		var bass_env = _adsr(t_in_quarter * beat_dur, 0.02, 0.1, 0.65, beat_dur * 0.7, beat_dur)
		var bass_tri = _triangle_wave(t * bass_freq) * 0.55
		var bass_sub = sin(t * bass_freq * TAU) * 0.35
		var bv = (bass_tri + bass_sub) * bass_env * 0.14
		sample_l += bv
		sample_r += bv

		# --- SOFT KICK PULSE ---
		# Every full beat — just a gentle thump, not a battle drum
		var beat_pos = fmod(t, beat_dur)
		if beat_pos < 0.06:
			var kick_env = pow(1.0 - beat_pos / 0.06, 2.5)
			var kick_freq = 60.0 * pow(0.3, beat_pos * 15)
			var kick = sin(beat_pos * kick_freq * TAU) * kick_env * 0.28
			sample_l += kick
			sample_r += kick

		# --- SUBTLE HI-HAT TICK (every 2 beats) ---
		# Gives a sense of measured time passing — data center clock ticks
		var two_beat_pos = fmod(t, beat_dur * 2.0)
		if two_beat_pos < 0.008:
			var tick_env = pow(1.0 - two_beat_pos / 0.008, 4.0)
			var tick = randf_range(-0.3, 0.3) * tick_env * 0.10
			sample_l += tick * 0.6
			sample_r += tick * 1.0

		# --- AMBIENT NOISE FLOOR ---
		# Very quiet hiss — "system is running" texture
		var noise_floor = randf_range(-0.012, 0.012)
		sample_l += noise_floor
		sample_r += noise_floor

		# Soft tanh limiter
		var out_l = tanh(sample_l * 1.1) * 0.80
		var out_r = tanh(sample_r * 1.1) * 0.80
		buffer.append(Vector2(out_l, out_r))

	# Light reverb — ambient space without washing out the analytical clarity
	return _apply_reverb(buffer, 0.28, 0.12)


## Piano melody for tavern interaction
func play_piano_melody() -> void:
	"""Play a procedural piano melody for the tavern piano"""
	## The PCM commit takes AudioServer's lock. If the mix thread is already wedged, that call never returns.
	note_mixer_progress()
	if _pcm_commit_blocked():
		push_warning("[AUDIO] skipped tavern piano — mixer is wedged")
		return
	var sample_rate = 22050
	var duration = 3.0
	var buffer = _generate_piano_melody(sample_rate, duration)

	# Create non-looping audio
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = true
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED

	var data = PackedByteArray()
	for frame in buffer:
		var left = int(clamp(frame.x, -1.0, 1.0) * 32767)
		var right = int(clamp(frame.y, -1.0, 1.0) * 32767)
		data.append(left & 0xFF)
		data.append((left >> 8) & 0xFF)
		data.append(right & 0xFF)
		data.append((right >> 8) & 0xFF)

	if not _commit_wav_pcm(wav, data):
		return

	# Use ability player for one-shot sounds
	## Pitch is CONTENT here, and this is the third writer of a SHARED player: every ability file cue leaves pitch_scale jittered (_try_play_sfx_from_manifest), and only _play_sound resets it.
	_ability_player.pitch_scale = 1.0
	_ability_player.stream = wav
	_ability_player.play()


func _generate_piano_melody(rate: int, duration: float) -> PackedVector2Array:
	"""Generate a simple piano melody - Chopin-esque"""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)

	# Piano frequencies - C major broken chords with melody
	# Note frequencies (Hz)
	var C4 = 261.63
	var D4 = 293.66
	var E4 = 329.63
	var F4 = 349.23
	var G4 = 392.00
	var A4 = 440.00
	var B4 = 493.88
	var C5 = 523.25
	var D5 = 587.33
	var E5 = 659.25
	var G5 = 783.99

	# Melody pattern (notes with timing)
	var melody = [
		{"note": E5, "start": 0.0, "dur": 0.4},
		{"note": D5, "start": 0.4, "dur": 0.4},
		{"note": C5, "start": 0.8, "dur": 0.6},
		{"note": G4, "start": 1.4, "dur": 0.3},
		{"note": A4, "start": 1.7, "dur": 0.3},
		{"note": B4, "start": 2.0, "dur": 0.3},
		{"note": C5, "start": 2.3, "dur": 0.7},
	]

	# Bass/accompaniment (arpeggiated chords)
	var bass = [
		{"note": C4, "start": 0.0, "dur": 0.2},
		{"note": E4, "start": 0.15, "dur": 0.2},
		{"note": G4, "start": 0.3, "dur": 0.2},
		{"note": C4, "start": 0.8, "dur": 0.2},
		{"note": E4, "start": 0.95, "dur": 0.2},
		{"note": G4, "start": 1.1, "dur": 0.2},
		{"note": F4, "start": 1.4, "dur": 0.2},
		{"note": A4, "start": 1.55, "dur": 0.2},
		{"note": G4, "start": 2.0, "dur": 0.2},
		{"note": B4, "start": 2.15, "dur": 0.2},
		{"note": D5, "start": 2.3, "dur": 0.4},
	]

	for i in range(samples):
		var t = float(i) / rate
		var sample = 0.0

		# Process melody notes
		for note in melody:
			var note_t = t - note["start"]
			if note_t >= 0 and note_t < note["dur"] * 1.5:  # Sustain + decay
				# Piano-like envelope (sharp attack, gradual decay)
				var attack = min(note_t * 50.0, 1.0)  # Fast attack
				var decay = pow(0.4, note_t * 2.0)    # Gradual decay
				var env = attack * decay

				# Piano tone (fundamental + harmonics)
				var freq = note["note"]
				var tone = sin(t * freq * TAU) * 0.6
				tone += sin(t * freq * 2.0 * TAU) * 0.25  # 2nd harmonic
				tone += sin(t * freq * 3.0 * TAU) * 0.1   # 3rd harmonic
				tone += sin(t * freq * 4.0 * TAU) * 0.05  # 4th harmonic

				sample += tone * env * 0.25

		# Process bass notes
		for note in bass:
			var note_t = t - note["start"]
			if note_t >= 0 and note_t < note["dur"] * 1.5:
				var attack = min(note_t * 50.0, 1.0)
				var decay = pow(0.5, note_t * 3.0)
				var env = attack * decay

				var freq = note["note"]
				var tone = sin(t * freq * TAU) * 0.5
				tone += sin(t * freq * 2.0 * TAU) * 0.2

				sample += tone * env * 0.15

		# Soft reverb simulation (simple delay mix)
		# Note: For a real implementation, you'd use a proper reverb

		sample = clamp(sample, -0.95, 0.95)
		buffer.append(Vector2(sample, sample))

	return buffer


## ============================================================================
## TERRAIN-SPECIFIC BATTLE MUSIC
## ============================================================================
## Each terrain area has its own battle theme with unique instrumentation
## and mood to match the world's aesthetic.

func _start_industrial_battle_music() -> void:
	"""Generate heavy mechanical industrial battle music.
	   Clanking metal, steam hisses, driving machinery tempo."""
	_music_playing = true
	if _try_play_from_manifest("battle_industrial"):
		return
	## NOT the exclusion — the default publish ships this. The reason is COST: generating is 1.6s on the main thread.
	if _try_play_from_manifest("battle_medieval"):
		return
	print("[MUSIC] Playing industrial battle theme")

	var sample_rate = 22050
	var bpm = 150.0  # Driving, relentless machine tempo
	var bars = 12
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_industrial_battle_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate)


func _generate_industrial_battle_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate heavy industrial battle theme - clanking metal, driving rhythm.
	   Key: D minor (dark, oppressive). Distorted bass, metallic percussion,
	   steam hiss accents. Think factory floor during a fight."""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# D minor / Phrygian scale for dark industrial feel
	const NOTE_D3 = 146.83
	const NOTE_Eb3 = 155.56
	const NOTE_F3 = 174.61
	const NOTE_G3 = 196.0
	const NOTE_A3 = 220.0
	const NOTE_Bb3 = 233.08
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_Eb4 = 311.13
	const NOTE_F4 = 349.23
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_Bb4 = 466.16
	const NOTE_D5 = 587.33

	# Aggressive riff pattern - 16th notes, lots of repetition like hammering
	# Section A: Pounding riff (bars 1-4)
	var melody_a = [
		NOTE_D4, NOTE_D4, 0, NOTE_D4, NOTE_F4, 0, NOTE_D4, 0,  # Bar 1 - hammering D
		NOTE_Eb4, 0, NOTE_D4, 0, NOTE_D4, NOTE_D4, 0, 0,
		NOTE_D4, NOTE_D4, 0, NOTE_D4, NOTE_G4, 0, NOTE_F4, 0,  # Bar 2
		NOTE_Eb4, NOTE_D4, 0, 0, NOTE_D4, 0, NOTE_A3, 0,
		NOTE_D4, NOTE_D4, 0, NOTE_F4, NOTE_D4, 0, NOTE_D4, NOTE_D4,  # Bar 3
		0, NOTE_Eb4, NOTE_D4, 0, NOTE_Bb3, 0, NOTE_A3, 0,
		NOTE_D4, 0, NOTE_F4, NOTE_G4, NOTE_F4, NOTE_Eb4, NOTE_D4, 0,  # Bar 4
		NOTE_D4, NOTE_D4, NOTE_D4, 0, NOTE_A3, 0, NOTE_D4, 0,
	]

	# Section B: Rising tension, piston-like (bars 5-8)
	var melody_b = [
		NOTE_A3, 0, NOTE_A3, NOTE_D4, 0, NOTE_A3, NOTE_D4, 0,  # Bar 5 - pistons
		NOTE_F4, 0, NOTE_Eb4, 0, NOTE_D4, 0, NOTE_A3, 0,
		NOTE_Bb3, 0, NOTE_Bb3, NOTE_Eb4, 0, NOTE_Bb3, NOTE_Eb4, 0,  # Bar 6
		NOTE_F4, 0, NOTE_Eb4, 0, NOTE_D4, 0, NOTE_Bb3, 0,
		NOTE_G4, 0, NOTE_F4, 0, NOTE_Eb4, 0, NOTE_D4, 0,  # Bar 7 - descending
		NOTE_G4, NOTE_F4, NOTE_Eb4, NOTE_D4, NOTE_Eb4, NOTE_F4, NOTE_G4, 0,
		NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, NOTE_Eb4, NOTE_D4, 0,  # Bar 8
		NOTE_D4, NOTE_D4, NOTE_D4, NOTE_D4, 0, 0, 0, 0,
	]

	# Section C: Mechanical climax (bars 9-12)
	var melody_c = [
		NOTE_D5, 0, NOTE_D4, 0, NOTE_D5, 0, NOTE_D4, 0,  # Bar 9 - octave jumps
		NOTE_Bb4, 0, NOTE_A4, 0, NOTE_G4, 0, NOTE_F4, 0,
		NOTE_D5, NOTE_D5, 0, NOTE_Bb4, NOTE_A4, 0, NOTE_G4, 0,  # Bar 10
		NOTE_F4, NOTE_Eb4, NOTE_D4, 0, NOTE_D4, NOTE_F4, NOTE_A4, 0,
		NOTE_D4, NOTE_F4, NOTE_D4, NOTE_F4, NOTE_G4, NOTE_F4, NOTE_G4, NOTE_A4,  # Bar 11
		NOTE_Bb4, NOTE_A4, NOTE_G4, NOTE_F4, NOTE_Eb4, NOTE_D4, NOTE_Eb4, NOTE_F4,
		NOTE_D4, 0, NOTE_D4, 0, NOTE_F4, NOTE_D4, 0, NOTE_D4,  # Bar 12
		0, NOTE_D4, 0, NOTE_D4, NOTE_D4, NOTE_D4, NOTE_D4, 0,
	]

	var melody_pattern = melody_a + melody_b + melody_c

	# Heavy distorted bass - power chord roots
	var bass_pattern = [
		NOTE_D3, NOTE_D3, NOTE_D3, NOTE_D3,  # Bars 1-4
		NOTE_F3, NOTE_F3, NOTE_Eb3, NOTE_Eb3,
		NOTE_D3, NOTE_D3, NOTE_D3, NOTE_D3,
		NOTE_D3, NOTE_F3, NOTE_G3, NOTE_D3,
		NOTE_A3, NOTE_A3, NOTE_Bb3, NOTE_Bb3,  # Bars 5-8
		NOTE_G3, NOTE_G3, NOTE_F3, NOTE_F3,
		NOTE_D3, NOTE_D3, NOTE_Eb3, NOTE_Eb3,
		NOTE_D3, NOTE_D3, NOTE_D3, NOTE_D3,
		NOTE_D3, NOTE_D3, NOTE_F3, NOTE_F3,  # Bars 9-12
		NOTE_G3, NOTE_G3, NOTE_Bb3, NOTE_A3,
		NOTE_D3, NOTE_D3, NOTE_Eb3, NOTE_Eb3,
		NOTE_D3, NOTE_D3, NOTE_D3, NOTE_D3,
	]

	var sixteenth_duration = beat_duration / 4.0
	var quarter_duration = beat_duration

	for i in range(samples):
		var t = float(i) / rate
		var sixteenth_idx = int(t / sixteenth_duration) % 192
		var quarter_idx = int(t / quarter_duration) % 48
		var t_in_sixteenth = fmod(t, sixteenth_duration) / sixteenth_duration
		var t_in_quarter = fmod(t, quarter_duration) / quarter_duration

		var sample_l = 0.0
		var sample_r = 0.0

		# --- MELODY: Harsh distorted industrial lead, panned left ---
		var melody_freq = melody_pattern[sixteenth_idx]
		if melody_freq > 0:
			var note_t = t_in_sixteenth * sixteenth_duration
			var melody_env = _adsr(note_t, 0.002, 0.025, 0.75, sixteenth_duration * 0.85, sixteenth_duration)
			# Hard distortion: clipped square + detuned for thickness
			var raw = _square_wave(t * melody_freq) * 0.55
			raw += _square_wave(t * melody_freq * 1.010) * 0.35
			raw += _pulse_wave(t * melody_freq, 0.30) * 0.20
			var distorted = clamp(raw * 2.2, -1.0, 1.0)
			distorted *= melody_env * 0.18
			sample_l += distorted * 0.90
			sample_r += distorted * 0.70

		# --- BASS: Heavily ground bass, center-right ---
		var bass_freq = bass_pattern[quarter_idx] * 0.5
		var bass_raw = _triangle_wave(t * bass_freq) * 0.6 + _square_wave(t * bass_freq * 0.998) * 0.4
		var bass_distorted = clamp(bass_raw * 1.9, -1.0, 1.0)
		var bass_env = _adsr(t_in_quarter * quarter_duration, 0.002, 0.05, 0.82, quarter_duration * 0.88, quarter_duration)
		var bv = bass_distorted * 0.22 * bass_env
		sample_l += bv
		sample_r += bv * 1.05

		# --- DRUMS: Industrial relentless machine drums ---
		var beat_pos = fmod(t, beat_duration)
		var beat_in_bar = int(t / beat_duration) % 4

		# Heavy kick every beat (piston)
		if beat_pos < 0.10:
			var kick = _snes_kick(beat_pos, 0.095) * 0.75
			# Extra sub thump for industrial weight
			kick += sin(beat_pos * 35.0 * TAU) * pow(max(0.0, 1.0 - beat_pos * 12.0), 2) * 0.30
			sample_l += kick
			sample_r += kick

		# Metallic snare on 2 and 4 (noisy + ring)
		if beat_in_bar in [1, 3] and beat_pos < 0.11:
			var snare = _snes_snare(beat_pos, 0.105) * 0.85
			# Metal ring overlay
			var ring = sin(beat_pos * 820.0 * TAU) * pow(max(0.0, 1.0 - beat_pos * 10.0), 1.8) * 0.12
			sample_l += (snare + ring) * 0.88
			sample_r += (snare + ring) * 0.95

		# Clanking 16th-note metallic hi-hats
		var sixteenth_pos = fmod(t, sixteenth_duration)
		if sixteenth_pos < 0.022:
			var clank_env = pow(1.0 - sixteenth_pos / 0.022, 4)
			var clank = randf_range(-0.12, 0.12) * clank_env
			clank += sin(sixteenth_pos * 2500.0 * TAU) * clank_env * 0.06
			sample_l += clank * 0.75
			sample_r += clank

		# Steam hiss accent every 2 bars
		var bar_num = int(t / (beat_duration * 4)) % 12
		var bar_pos = fmod(t, beat_duration * 4)
		var hiss_start = beat_duration * 3.5
		if bar_num % 2 == 1 and bar_pos >= hiss_start and bar_pos < hiss_start + 0.12:
			var hiss_t = bar_pos - hiss_start
			var hiss_env = pow(1.0 - hiss_t / 0.12, 0.8)
			var hiss = randf_range(-0.15, 0.15) * hiss_env
			# Steam panned left (like a release valve)
			sample_l += hiss * 1.2
			sample_r += hiss * 0.5

		# Tom fill on last beat of every 4th bar (industrial hammering)
		if beat_in_bar == 3 and bar_num % 4 == 3:
			var sub_idx_ib = int(beat_pos / sixteenth_duration) % 4  # which 16th within beat
			var tom_pitches_ib = [175.0, 130.0, 95.0, 65.0]
			if sixteenth_pos < 0.14:
				var tom_ib = _snes_tom(sixteenth_pos, tom_pitches_ib[sub_idx_ib], 0.11) * 0.65
				sample_l += tom_ib * 0.85
				sample_r += tom_ib * 0.95

		# Crash on bar 1 of loop
		if bar_num == 0 and beat_in_bar == 0 and beat_pos < 0.22:
			var crash_ib = _snes_crash(beat_pos, 0.20) * 0.55
			sample_l += crash_ib * 0.80
			sample_r += crash_ib

		# Hard industrial clip
		sample_l = clamp(tanh(sample_l * 1.25) * 0.88, -0.92, 0.92)
		sample_r = clamp(tanh(sample_r * 1.25) * 0.88, -0.92, 0.92)
		buffer.append(Vector2(sample_l, sample_r))

	# Small reverb - industrial spaces have short metallic echo
	return _apply_reverb(buffer, 0.20, 0.10)


func _start_digital_battle_music() -> void:
	"""Generate electronic/glitchy digital battle music.
	   Fast arpeggios, digital distortion, Tron/Matrix vibes."""
	_music_playing = true
	if _try_play_from_manifest("battle_digital"):
		return
	## NOT the exclusion — the default publish ships this. The reason is COST: generating is 1.4s on the main thread.
	if _try_play_from_manifest("battle_medieval"):
		return
	print("[MUSIC] Playing digital battle theme")

	var sample_rate = 22050
	var bpm = 160.0  # Fast electronic tempo
	var bars = 12
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_digital_battle_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate)


func _generate_digital_battle_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate electronic/digital battle theme - fast arpeggios, glitchy textures.
	   Key: E minor with chromatic accents. Pulse wave arpeggios, bitcrushed bass,
	   chip-tune leads. Fighting inside a computer - Tron/Matrix vibes."""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# E minor / chromatic for digital, cyber feel
	const NOTE_E3 = 164.81
	const NOTE_F3 = 174.61
	const NOTE_G3 = 196.0
	const NOTE_A3 = 220.0
	const NOTE_B3 = 246.94
	const NOTE_C4 = 261.63
	const NOTE_D4 = 293.66
	const NOTE_E4 = 329.63
	const NOTE_Fs4 = 369.99  # F#4 - digital sharpness
	const NOTE_G4 = 392.0
	const NOTE_A4 = 440.0
	const NOTE_B4 = 493.88
	const NOTE_C5 = 523.25
	const NOTE_D5 = 587.33
	const NOTE_E5 = 659.25
	const NOTE_G5 = 783.99
	const NOTE_B5 = 987.77

	# Section A: Rapid arpeggios (bars 1-4) - quintessential digital
	var melody_a = [
		NOTE_E4, NOTE_G4, NOTE_B4, NOTE_E5, NOTE_B4, NOTE_G4, NOTE_E4, NOTE_G4,  # Bar 1 - Em arp
		NOTE_B4, NOTE_E5, NOTE_G5, NOTE_E5, NOTE_B4, NOTE_G4, NOTE_E4, 0,
		NOTE_C4, NOTE_E4, NOTE_G4, NOTE_C5, NOTE_G4, NOTE_E4, NOTE_C4, NOTE_E4,  # Bar 2 - C arp
		NOTE_G4, NOTE_C5, NOTE_E5, NOTE_C5, NOTE_G4, NOTE_E4, NOTE_C4, 0,
		NOTE_D4, NOTE_Fs4, NOTE_A4, NOTE_D5, NOTE_A4, NOTE_Fs4, NOTE_D4, NOTE_Fs4,  # Bar 3 - D arp
		NOTE_A4, NOTE_D5, NOTE_Fs4, NOTE_D5, NOTE_A4, NOTE_Fs4, NOTE_D4, 0,
		NOTE_E4, NOTE_B4, NOTE_E5, NOTE_B5, NOTE_E5, NOTE_B4, NOTE_E4, 0,  # Bar 4 - Em octave sweep
		NOTE_E5, NOTE_B4, NOTE_E4, NOTE_B3, NOTE_E4, NOTE_B4, NOTE_E5, 0,
	]

	# Section B: Glitch stutter (bars 5-8) - broken signal effect
	var melody_b = [
		NOTE_E5, NOTE_E5, 0, 0, NOTE_E5, 0, NOTE_D5, 0,  # Bar 5 - stutter
		0, NOTE_E5, 0, NOTE_D5, 0, 0, NOTE_B4, 0,
		NOTE_G4, NOTE_G4, 0, 0, NOTE_A4, 0, NOTE_B4, 0,  # Bar 6
		0, NOTE_C5, 0, 0, NOTE_B4, NOTE_A4, 0, 0,
		NOTE_E4, 0, NOTE_E4, 0, NOTE_G4, 0, NOTE_G4, 0,  # Bar 7 - bit pattern
		NOTE_B4, 0, NOTE_B4, 0, NOTE_E5, 0, NOTE_E5, 0,
		NOTE_D5, 0, NOTE_C5, 0, NOTE_B4, 0, NOTE_A4, 0,  # Bar 8 - descending
		NOTE_G4, 0, NOTE_Fs4, 0, NOTE_E4, 0, 0, 0,
	]

	# Section C: Full digital assault (bars 9-12)
	var melody_c = [
		NOTE_E5, NOTE_G5, NOTE_E5, NOTE_B4, NOTE_E5, NOTE_G5, NOTE_E5, NOTE_B4,  # Bar 9
		NOTE_E5, NOTE_D5, NOTE_B4, NOTE_G4, NOTE_E4, NOTE_G4, NOTE_B4, NOTE_D5,
		NOTE_C5, NOTE_E5, NOTE_C5, NOTE_G4, NOTE_C5, NOTE_E5, NOTE_C5, NOTE_G4,  # Bar 10
		NOTE_B4, NOTE_D5, NOTE_B4, NOTE_G4, NOTE_A4, NOTE_B4, NOTE_D5, NOTE_E5,
		NOTE_E5, NOTE_B5, NOTE_E5, NOTE_B5, NOTE_G5, NOTE_E5, NOTE_G5, NOTE_B5,  # Bar 11
		NOTE_E5, NOTE_B4, NOTE_E5, NOTE_B4, NOTE_G4, NOTE_E4, NOTE_G4, NOTE_B4,
		NOTE_E5, 0, NOTE_E5, 0, NOTE_E5, NOTE_E5, NOTE_E5, NOTE_E5,  # Bar 12 - data burst
		NOTE_G5, NOTE_E5, NOTE_B4, NOTE_E5, NOTE_G5, 0, NOTE_E5, 0,
	]

	var melody_pattern = melody_a + melody_b + melody_c

	# Bass - heavy bitcrushed low synth
	var bass_pattern = [
		NOTE_E3, NOTE_E3, NOTE_C4, NOTE_C4,  # Bars 1-4
		NOTE_D4, NOTE_D4, NOTE_E3, NOTE_E3,
		NOTE_E3, NOTE_E3, NOTE_C4, NOTE_C4,
		NOTE_B3, NOTE_B3, NOTE_E3, NOTE_E3,
		NOTE_E3, NOTE_E3, NOTE_G3, NOTE_G3,  # Bars 5-8
		NOTE_A3, NOTE_A3, NOTE_B3, NOTE_B3,
		NOTE_E3, NOTE_E3, NOTE_E3, NOTE_E3,
		NOTE_G3, NOTE_A3, NOTE_B3, NOTE_E3,
		NOTE_E3, NOTE_E3, NOTE_C4, NOTE_C4,  # Bars 9-12
		NOTE_D4, NOTE_D4, NOTE_B3, NOTE_B3,
		NOTE_E3, NOTE_E3, NOTE_G3, NOTE_G3,
		NOTE_E3, NOTE_E3, NOTE_E3, NOTE_E3,
	]

	var sixteenth_duration = beat_duration / 4.0
	var quarter_duration = beat_duration

	for i in range(samples):
		var t = float(i) / rate
		var sixteenth_idx = int(t / sixteenth_duration) % 192
		var quarter_idx = int(t / quarter_duration) % 48
		var t_in_sixteenth = fmod(t, sixteenth_duration) / sixteenth_duration
		var t_in_quarter = fmod(t, quarter_duration) / quarter_duration

		var sample_l = 0.0
		var sample_r = 0.0

		# --- MELODY: PWM arpeggio lead with stereo width ---
		var melody_freq = melody_pattern[sixteenth_idx]
		if melody_freq > 0:
			var note_t = t_in_sixteenth * sixteenth_duration
			var melody_env = _adsr(note_t, 0.003, 0.030, 0.65, sixteenth_duration * 0.80, sixteenth_duration)
			# Pulse wave with slowly shifting duty cycle (digital shimmer)
			var duty = 0.25 + sin(t * 2.7) * 0.10
			var mel = _pulse_wave(t * melody_freq, duty) * 0.52
			# Opposite phase detune for stereo shimmer
			mel += _pulse_wave(t * melody_freq * 1.005, 0.5 - duty) * 0.28
			mel += _triangle_wave(t * melody_freq * 2.0) * 0.12  # Octave shimmer
			mel *= melody_env * 0.20
			# Hard left/right spread for digital arpeggios
			sample_l += mel * 0.95
			sample_r += mel * 0.70

		# --- BASS: Bitcrushed digital bass ---
		var bass_freq = bass_pattern[quarter_idx] * 0.5
		var bass_raw = _square_wave(t * bass_freq) * 0.25
		# Bitcrush quantization for digital grit
		bass_raw = round(bass_raw * 8.0) / 8.0
		var bass_env = _adsr(t_in_quarter * quarter_duration, 0.002, 0.04, 0.78, quarter_duration * 0.85, quarter_duration)
		var bv = bass_raw * bass_env * 0.92
		# Sub doubling for body
		bv += sin(t * bass_freq * 0.5 * TAU) * bass_env * 0.18
		sample_l += bv
		sample_r += bv

		# --- DRUMS: Electronic SNES-style ---
		var beat_pos = fmod(t, beat_duration)
		var beat_in_bar = int(t / beat_duration) % 4

		# Punchy electronic kick (proper pitch sweep)
		if beat_pos < 0.085:
			var kick = _snes_kick(beat_pos, 0.080) * 0.65
			sample_l += kick
			sample_r += kick

		# Electronic clap/snare on 2 and 4
		if beat_in_bar in [1, 3] and beat_pos < 0.070:
			var snare = _snes_snare(beat_pos, 0.065) * 0.65
			# Add electronic ping for digital flavor
			var ping = sin(beat_pos * 1200.0 * TAU) * pow(max(0.0, 1.0 - beat_pos * 18.0), 2.0) * 0.08
			sample_l += (snare + ping) * 0.80
			sample_r += (snare + ping) * 1.0

		# Fast 16th hi-hats
		var sixteenth_pos = fmod(t, sixteenth_duration)
		if sixteenth_pos < 0.015:
			var hat = _snes_hihat(sixteenth_pos, 0.012, false) * 0.55
			sample_l += hat * 0.65
			sample_r += hat

		# Digital glitch accents at section transitions
		var bar_num = int(t / (beat_duration * 4)) % 12
		if bar_num in [3, 7, 11]:
			var bar_pos = fmod(t, beat_duration * 4)
			var glitch_beat = beat_duration * 3.0
			if bar_pos >= glitch_beat and bar_pos < glitch_beat + beat_duration:
				var glitch_t = bar_pos - glitch_beat
				var glitch_freq = 800.0 + sin(glitch_t * 50.0) * 400.0
				var glitch_env = pow(1.0 - glitch_t / beat_duration, 0.5)
				var glitch = _square_wave(t * glitch_freq) * glitch_env * 0.07
				# Glitch hard panned alternating
				sample_l += glitch * (1.5 if bar_num == 3 else 0.4)
				sample_r += glitch * (0.4 if bar_num == 3 else 1.5)

		# Tom fill (digital pitch sweep) on last beat of every 4th bar
		var beat_in_bar_db = int(t / beat_duration) % 4
		if beat_in_bar_db == 3 and bar_num % 4 == 3:
			var sub_idx_db = int(beat_pos / sixteenth_duration) % 4  # which 16th within beat
			var tom_pitches_db = [200.0, 155.0, 115.0, 80.0]
			if sixteenth_pos < 0.12:
				var tom_db = _snes_tom(sixteenth_pos, tom_pitches_db[sub_idx_db], 0.09) * 0.55
				sample_l += tom_db * 0.75
				sample_r += tom_db * 0.95

		# Crash on bar 1 of loop
		if bar_num == 0 and beat_in_bar_db == 0 and beat_pos < 0.20:
			var crash_db = _snes_crash(beat_pos, 0.18) * 0.50
			sample_l += crash_db * 0.75
			sample_r += crash_db

		sample_l = tanh(sample_l * 1.15) * 0.86
		sample_r = tanh(sample_r * 1.15) * 0.86
		buffer.append(Vector2(sample_l, sample_r))

	# Digital space: short reverb with metallic character
	return _apply_reverb(buffer, 0.18, 0.12)


func _start_void_battle_music() -> void:
	"""Generate minimal, unsettling void battle music.
	   Sparse hits, deep reverb, silence between notes.
	   The quietest, most uncomfortable battle music."""
	_music_playing = true
	if _try_play_from_manifest("battle_abstract"):
		return
	## battle_void is not in the manifest, so the tier above can miss; generating is 1.3s of main-thread GDScript. (battle_abstract itself SHIPS on the default publish — the old 'web-excluded' half of this note is obsolete.)
	if _try_play_from_manifest("battle_medieval"):
		return
	print("[MUSIC] Playing void battle theme")

	var sample_rate = 22050
	var bpm = 80.0  # Slow, deliberate, uncomfortable
	var bars = 16  # Longer loop for more variation in sparse arrangement
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_void_battle_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate)


func _generate_void_battle_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate minimal void battle theme - sparse, unsettling, uncomfortable.
	   Key: Atonal / chromatic clusters. Mostly silence with isolated hits,
	   dissonant intervals, deep sub-bass drones. Like fighting in a vacuum.
	   The quietest battle music - the absence of sound IS the music."""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm

	# Sparse, dissonant note choices - tritones and minor 2nds
	const NOTE_E2 = 82.41   # Sub bass drone
	const NOTE_F2 = 87.31
	const NOTE_B2 = 123.47  # Tritone from F
	const NOTE_C3 = 130.81
	const NOTE_E3 = 164.81
	const NOTE_F3 = 174.61
	const NOTE_B3 = 246.94  # Tritone
	const NOTE_C4 = 261.63
	const NOTE_E4 = 329.63
	const NOTE_F4 = 349.23
	const NOTE_Gb4 = 369.99  # Minor 2nd above F
	const NOTE_B4 = 493.88
	const NOTE_C5 = 523.25
	const NOTE_E5 = 659.25
	const NOTE_F5 = 698.46

	# Melody is EXTREMELY sparse - mostly silence (0), occasional isolated notes
	# Each beat gets a 16th note slot; 0 = silence
	# 16 bars * 16 sixteenths = 256 slots
	var melody_pattern = [
		# Bar 1: silence... then a single note
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, NOTE_B4, 0, 0, 0, 0, 0,
		# Bar 2: silence
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		# Bar 3: two dissonant notes far apart
		0, 0, 0, 0, NOTE_F4, 0, 0, 0, 0, 0, 0, 0, 0, NOTE_E4, 0, 0,
		# Bar 4: silence
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		# Bar 5: high isolated ping
		0, 0, 0, 0, 0, 0, 0, 0, NOTE_E5, 0, 0, 0, 0, 0, 0, 0,
		# Bar 6: chromatic cluster (unsettling)
		0, 0, 0, NOTE_F4, 0, NOTE_Gb4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		# Bar 7: silence with low thud
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, NOTE_C4, 0, 0, 0,
		# Bar 8: tritone
		0, 0, 0, 0, 0, NOTE_F4, 0, 0, 0, 0, 0, NOTE_B4, 0, 0, 0, 0,
		# Bar 9: single high note, very exposed
		0, 0, 0, 0, 0, 0, NOTE_C5, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		# Bar 10: silence
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		# Bar 11: descending tritones
		0, 0, NOTE_B4, 0, 0, 0, NOTE_F4, 0, 0, 0, NOTE_B3, 0, 0, 0, NOTE_F3, 0,
		# Bar 12: silence
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		# Bar 13: sudden cluster
		0, 0, 0, 0, 0, 0, 0, 0, 0, NOTE_E4, NOTE_F4, 0, 0, 0, 0, 0,
		# Bar 14: isolated high
		0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, NOTE_F5, 0, 0, 0,
		# Bar 15: building tension
		0, 0, 0, NOTE_E4, 0, 0, 0, NOTE_F4, 0, 0, 0, NOTE_B4, 0, 0, NOTE_C5, 0,
		# Bar 16: fade to nothing
		NOTE_E5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
	]

	# Sub-bass drone pattern (per bar, very quiet background)
	# Some bars have drone, some don't - the absence is part of the composition
	var drone_bars = [
		NOTE_E2,  # Bar 1
		0,        # Bar 2 - no drone (pure silence)
		NOTE_F2,  # Bar 3
		0,        # Bar 4
		NOTE_E2,  # Bar 5
		NOTE_F2,  # Bar 6
		0,        # Bar 7
		NOTE_B2,  # Bar 8 - tritone bass
		0,        # Bar 9
		0,        # Bar 10 - extended silence
		NOTE_E2,  # Bar 11
		0,        # Bar 12
		NOTE_F2,  # Bar 13
		0,        # Bar 14
		NOTE_E2,  # Bar 15
		0,        # Bar 16 - ends in void
	]

	var sixteenth_duration = beat_duration / 4.0
	var bar_duration = beat_duration * 4.0

	for i in range(samples):
		var t = float(i) / rate
		var sixteenth_idx = int(t / sixteenth_duration) % 256  # 16 bars * 16
		var bar_idx = int(t / bar_duration) % 16
		var t_in_sixteenth = fmod(t, sixteenth_duration) / sixteenth_duration

		var sample = 0.0

		# Melody notes - sine wave with long reverb tail (exposed, pure)
		var melody_freq = melody_pattern[sixteenth_idx]
		if melody_freq > 0:
			# Sharp attack, very long natural decay (like striking glass in silence)
			var note_time = fmod(t, sixteenth_duration)
			var attack = min(note_time * 200.0, 1.0)  # Instant attack
			var decay = pow(0.3, note_time * 2.0)  # Long resonant decay
			var env = attack * decay
			# Pure sine with slight detuned 2nd for ghostly quality
			var tone = sin(t * melody_freq * TAU) * 0.7
			tone += sin(t * melody_freq * 1.002 * TAU) * 0.3  # Slight beating
			sample += tone * env * 0.18

		# Sub-bass drone (barely audible, felt more than heard)
		var drone_freq = drone_bars[bar_idx]
		if drone_freq > 0:
			# Slow amplitude modulation for unease
			var mod = 0.5 + sin(t * 0.3 * TAU) * 0.3  # Very slow wobble
			var drone = sin(t * drone_freq * TAU) * mod * 0.08
			sample += drone

		# Sparse percussion - irregular, unsettling
		var beat_pos = fmod(t, beat_duration)
		var beat_in_bar = int(t / beat_duration) % 4
		var absolute_beat = int(t / beat_duration) % 64

		# Occasional deep thud (not on every beat - random-feeling pattern)
		# Only on specific beats for rhythmic unease
		if absolute_beat in [2, 11, 19, 28, 37, 45, 53, 61]:
			if beat_pos < 0.08:
				var thud_env = pow(1.0 - beat_pos / 0.08, 3)
				# Very low frequency thud
				var thud = sin(beat_pos * 40 * TAU) * thud_env * 0.3
				sample += thud

		# Occasional metallic ping (wind chime in the void)
		if absolute_beat in [7, 23, 41, 55]:
			if beat_pos < 0.15:
				var ping_env = pow(1.0 - beat_pos / 0.15, 1.0)
				var ping = sin(beat_pos * 3200 * TAU) * ping_env * 0.04
				ping += sin(beat_pos * 4100 * TAU) * ping_env * 0.02  # Inharmonic
				sample += ping

		# Breath-like noise swell (every 8 bars)
		if bar_idx in [3, 11]:
			var bar_pos = fmod(t, bar_duration) / bar_duration
			if bar_pos > 0.5:
				var breath_vol = sin((bar_pos - 0.5) * 2.0 * PI) * 0.03
				sample += randf_range(-breath_vol, breath_vol)

		# Very subtle - do NOT hard clip, let it be quiet
		sample = clamp(sample, -0.5, 0.5)
		buffer.append(Vector2(sample, sample))

	return buffer


func _start_abstract_music() -> void:
	"""Generate minimal abstract void theme - the most sparse music in the game.
	   Long sustained tones, occasional single piano notes, vast silence between.
	   Almost like the music itself has been optimized down to nearly nothing.
	   Haunting and beautiful."""
	_music_playing = true
	if _try_play_from_manifest("overworld_abstract"):
		return
	print("[MUSIC] Playing abstract void theme")
	if _play_area_wav_cached("abstract"):
		return
	## ⛔ DO NOT DELETE THIS FALLBACK. Not the exclusion — the default publish ships overworld_abstract. The reason is COST: generating is 19.9s of main-thread GDScript, and this is the freeze 2f847cf02 fixed ("entering the World 6 overworld froze the web build for ~20 seconds").
	if _try_play_from_manifest("overworld_medieval"):
		return

	var sample_rate = 22050
	var bpm = 40.0  # Extremely slow - glacial, contemplative
	var bars = 32  # Longer loop for more variation in the silence
	var beat_duration = 60.0 / bpm
	var total_duration = beat_duration * 4 * bars

	_music_buffer = _generate_abstract_music(sample_rate, total_duration, bpm)
	_create_and_play_looping_wav(_music_buffer, sample_rate, "abstract")


func _generate_abstract_music(rate: int, duration: float, bpm: float) -> PackedVector2Array:
	"""Generate minimal abstract void music - the sound of optimized nothing.
	   Features: long sustained sine tones, single piano-like notes with vast gaps,
	   subharmonic drones, the occasional high harmonic like a glass singing bowl.
	   Most of the music is silence. The silence IS the music."""
	var buffer = PackedVector2Array()
	var samples = int(rate * duration)
	var beat_duration = 60.0 / bpm
	var bar_duration = beat_duration * 4

	# Notes chosen for their overtone purity and emotional weight
	# Mostly perfect fifths, octaves, and the occasional suspended note
	const NOTE_C2 = 65.41    # Deep foundation
	const NOTE_G2 = 98.00    # Perfect fifth
	const NOTE_C3 = 130.81   # Octave
	const NOTE_G3 = 196.0    # Perfect fifth
	const NOTE_C4 = 261.63   # Middle C - the "piano" note
	const NOTE_E4 = 329.63   # Sweetness
	const NOTE_G4 = 392.0    # Clarity
	const NOTE_C5 = 523.25   # High octave
	const NOTE_E5 = 659.25   # High sweetness

	# Sparse piano melody - most beats are silence (0)
	# Only ~12 notes across 32 bars. Each one precious.
	var piano_events: Array = [
		# [bar, beat_in_bar, note_freq, velocity(0-1)]
		[1, 0.0, NOTE_C4, 0.35],      # First note after long silence
		[3, 2.5, NOTE_E4, 0.25],      # Gentle answer
		[6, 1.0, NOTE_G4, 0.30],      # Rising
		[8, 0.0, NOTE_C5, 0.20],      # Peak - barely there
		[10, 3.0, NOTE_E4, 0.28],     # Falling back
		[13, 1.5, NOTE_C4, 0.32],     # Return
		[16, 0.0, NOTE_G3, 0.22],     # Deeper
		[19, 2.0, NOTE_E5, 0.15],     # Highest - like a star
		[22, 1.0, NOTE_C4, 0.30],     # Home again
		[25, 3.5, NOTE_E4, 0.20],     # Low warmth
		[28, 0.0, NOTE_G4, 0.25],     # Gentle rise
		[30, 2.0, NOTE_C4, 0.18],     # Final whisper before loop
	]

	# Drone events - long sustained tones that swell and fade
	# [start_bar, end_bar, frequency, max_volume]
	var drone_events: Array = [
		[0, 8, NOTE_C2, 0.12],        # Opening drone
		[4, 14, NOTE_G2, 0.08],       # Fifth enters
		[12, 22, NOTE_C3, 0.10],      # Octave up
		[18, 28, NOTE_G2, 0.07],      # Fifth returns
		[24, 32, NOTE_C2, 0.11],      # Closing drone
	]

	# Harmonic events - glass singing bowl tones, very high, very quiet
	# [bar, beat, frequency, duration_beats]
	var harmonic_events: Array = [
		[2, 0.0, NOTE_C5 * 2.0, 4.0],   # 2 octaves above middle C
		[9, 2.0, NOTE_G4 * 2.0, 3.0],
		[17, 1.0, NOTE_E5 * 2.0, 5.0],
		[26, 3.0, NOTE_C5 * 2.0, 4.0],
	]

	for i in range(samples):
		var t = float(i) / rate
		var bar_float = t / bar_duration
		var bar_idx = int(bar_float) % 32
		var beat_in_bar = fmod(t, bar_duration) / beat_duration

		var sample = 0.0

		# === Drone layer - long, sustained, pure sine tones ===
		# These are the breath of the void. Slow swells.
		for drone in drone_events:
			var d_start: float = float(drone[0])
			var d_end: float = float(drone[1])
			var d_freq: float = float(drone[2])
			var d_vol: float = float(drone[3])

			if bar_float >= d_start and bar_float < d_end:
				var drone_progress = (bar_float - d_start) / (d_end - d_start)
				# Slow swell: fade in over first quarter, sustain, fade out over last quarter
				var drone_env: float
				if drone_progress < 0.25:
					drone_env = drone_progress / 0.25
				elif drone_progress > 0.75:
					drone_env = (1.0 - drone_progress) / 0.25
				else:
					drone_env = 1.0
				drone_env = drone_env * drone_env  # Smooth curve

				# Pure sine with very slight vibrato (like a bowed string)
				var vibrato = sin(t * 0.3) * 0.002
				var drone_wave = sin(t * d_freq * (1.0 + vibrato) * TAU)
				# Add a very quiet octave harmonic
				drone_wave += sin(t * d_freq * 2.0 * TAU) * 0.15
				sample += drone_wave * d_vol * drone_env

		# === Piano layer - single notes with natural decay ===
		for event in piano_events:
			var e_bar: float = float(event[0])
			var e_beat: float = float(event[1])
			var e_freq: float = float(event[2])
			var e_vel: float = float(event[3])

			var note_time = e_bar * bar_duration + e_beat * beat_duration
			var time_since_note = t - note_time

			# Piano notes ring for about 4 seconds with natural decay
			if time_since_note >= 0 and time_since_note < 4.0:
				# Piano envelope: sharp attack, exponential decay
				var attack = min(time_since_note * 80.0, 1.0)
				var decay = pow(0.35, time_since_note)  # Slower decay = longer ring
				var env = attack * decay

				# Piano timbre: fundamental + harmonics with different decay rates
				var piano = sin(t * e_freq * TAU) * 1.0
				piano += sin(t * e_freq * 2.0 * TAU) * 0.5 * pow(0.5, time_since_note)
				piano += sin(t * e_freq * 3.0 * TAU) * 0.25 * pow(0.7, time_since_note)
				piano += sin(t * e_freq * 4.0 * TAU) * 0.12 * pow(0.9, time_since_note)
				# Slight detuning for warmth
				piano += sin(t * e_freq * 1.002 * TAU) * 0.3 * decay

				sample += piano * e_vel * env

		# === Harmonic layer - glass singing bowls ===
		for harm in harmonic_events:
			var h_bar: float = float(harm[0])
			var h_beat: float = float(harm[1])
			var h_freq: float = float(harm[2])
			var h_dur_beats: float = float(harm[3])

			var harm_time = h_bar * bar_duration + h_beat * beat_duration
			var harm_duration = h_dur_beats * beat_duration
			var time_since_harm = t - harm_time

			if time_since_harm >= 0 and time_since_harm < harm_duration:
				var h_progress = time_since_harm / harm_duration
				# Very gentle swell and fade
				var h_env = sin(h_progress * PI)
				h_env = h_env * h_env  # Smoother
				# Pure high sine - like striking a crystal
				var harm_wave = sin(t * h_freq * TAU)
				harm_wave += sin(t * h_freq * 1.5 * TAU) * 0.3  # Inharmonic partial
				sample += harm_wave * 0.025 * h_env

		# === Silence texture - the faintest possible noise floor ===
		# Even in silence, the void has a sound - like blood in your ears
		sample += randf_range(-0.003, 0.003)

		# === Very occasional sub-bass pulse - felt more than heard ===
		# Like a heartbeat in the void, very rare
		var absolute_beat = int(t / beat_duration)
		if absolute_beat in [0, 32, 64, 96]:
			var beat_pos = fmod(t, beat_duration * 8) / (beat_duration * 8)
			if beat_pos < 0.02:
				var pulse = sin(beat_pos * 30 * TAU) * pow(1.0 - beat_pos / 0.02, 3)
				sample += pulse * 0.08

		# Gentle limiting - this music should be QUIET
		sample = clamp(sample, -0.6, 0.6)
		buffer.append(Vector2(sample, sample))

	return buffer
