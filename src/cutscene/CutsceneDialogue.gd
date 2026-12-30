extends CanvasLayer
class_name CutsceneDialogue

## CutsceneDialogue - General-purpose dialogue box for cutscenes.
## Adapted from BattleDialogue but works in any context.
## Supports NPC themes, narrator mode, party member portraits, and await-based sequencing.

signal dialogue_finished()
signal dialogue_advanced()
## A new line is up, spoken by `speaker` (the authored name, "" for narration).
signal line_shown(speaker: String)
## Emitted when the LLM "thinking" indicator activates / deactivates. Lets
## consumers observe the bridge that DynamicConversation drives during awaited
## LLM calls (Wave C).
signal thinking_started()
signal thinking_ended()
## The player asked out while the box was thinking; the conversation owner must abort.
signal thinking_cancelled()

## Dialogue queue
var _dialogue_queue: Array = []
var _current_index: int = 0
var _is_typing: bool = false
## Hold confirm to fast-forward: after HOLD_SEC the typewriter finishes and lines advance every LINE_SEC while held. A tap still advances exactly one line.
const FAST_FORWARD_HOLD_SEC: float = 0.5
const FAST_FORWARD_LINE_SEC: float = 0.25
var _accept_hold: float = 0.0
var _ff_line_timer: float = 0.0
## When true, advancing the last line leaves the box on screen so a choice
## menu can sit above the NPC's last words (FF6-style). Call dismiss_held_line()
## when those choices resolve. skip_all() always hides.
var keep_visible_on_finish: bool = false
var _holding_last_line: bool = false
## True while set_thinking(true) is in effect, including when the last line is
## held and the dots live on the hint rather than covering the body.
var _thinking: bool = false
## Seconds of the current line's recording, 0.0 when it has none; a recorded line plays no blips.
var _line_voice_sec: float = 0.0


## The cap printed on the pad's confirm button, resolved per device by InputProfileManager — a frozen "A" is true on one pad family and names another button on the rest.
static func confirm_glyph(device_name: String = "") -> String:
	if InputProfileManager:
		return InputProfileManager.glyph_for_action("ui_accept", device_name)
	return "Confirm"  # no autoload, so no pad family to name a cap for: the meaning, not a Nintendo letter


## The pad's share of a hint, empty with no pad so a keyboard player is not shown a cap they do not have.
static func confirm_pad_segment(device_name: String = "") -> String:
	if device_name == "" and RealPads.none():
		return ""
	return "%s / " % confirm_glyph(device_name)


## The Confirm KEY, from the binding — it was a literal "Z" until Confirm moved to X (emulator layout).
static func confirm_key() -> String:
	return KeyLabel.first_key("ui_accept", "Confirm")


static func advance_hint_text(device_name: String = "") -> String:
	return advance_words(device_name, "▶")


## How to go on, per device: a TV has no mouse, and a remote names its OK (it has no X key and no pad cap). The desktop form is unchanged.
static func advance_words(device_name: String, tail: String) -> String:
	if KeyLabel.remote_only():
		return "%s %s" % [KeyLabel.REMOTE_NAMES[KEY_ENTER], tail]
	if KeyLabel.tv_remote:
		return "%s %s" % [confirm_glyph(device_name), tail]
	return "%s / %sClick %s" % [confirm_key(), confirm_pad_segment(device_name), tail]
var _typing_speed: float = 0.03
var _current_text: String = ""
var _displayed_chars: int = 0
## A line taller than the box had no gamepad way to be read: nothing here scrolls the body (only the wheel, and this is a pad-first game) and clip_contents hides the rest. Long lines page.
var _pages: PackedStringArray = PackedStringArray()
var _page_index: int = 0
## Lines already shown, newest LAST. A player who mashed confirm through a line had no way back to
## it: the box keeps one line, pagination keeps one line's pages, and nothing kept the conversation.
const BACKLOG_MAX: int = 12
const BACKLOG_PANEL_W: int = 860
const BACKLOG_PANEL_H: int = 460
var _backlog: Array = []
var _backlog_layer: Control = null
var _backlog_rows: VBoxContainer = null
var _backlog_scroll: ScrollContainer = null
var _typing_timer: Timer
## Does THIS panel own the music duck? Freeing mid-line must unduck, but only its own.
var _ducked_music: bool = false
## Field menus key off InputLockManager, and this box used to freeze movement only — Enter opened Settings over the line.
var _field_lock_id: String = ""
var _holds_field_lock: bool = false

## Typewriter speed per GameState.text_speed setting. "instant" returns 0.0
## which the dialogue start path interprets as "skip the typewriter entirely
## and reveal the full line at once". Values picked for JRPG dialogue feel:
## slow ≈ 16 cps, normal ≈ 33 cps, fast ≈ 67 cps.
const TYPING_SPEED_PRESETS := {
	"slow": 0.06,
	"normal": 0.03,
	"fast": 0.015,
	"instant": 0.0,
}

## Voice blip playback (Undertale-style per-character typing sound)
var _voice_blip_player: AudioStreamPlayer = null
var _voice_blip_stream: AudioStream = null
var _voice_blip_speaker_key: String = ""
var _voice_blip_pitch_base: float = 1.0  # Per-speaker deterministic offset
var _voice_blip_next_char: int = 0        # Index at which next blip fires
const VOICE_BLIP_DIR := "res://assets/audio/sfx/"
const VOICE_BLIP_STEP_MIN := 2
const VOICE_BLIP_STEP_MAX := 4
## The KEY, not the filename — _load_voice_blip_stream prefixes it ("voice_blip_" + key + ".ogg").
## Was "voice_blip_default", which double-prefixed to voice_blip_voice_blip_default.ogg and has
## never existed: every speaker without a dedicated blip got null and typed with play_ui("menu_move").
const VOICE_BLIP_FALLBACK := "default"
static var _voice_blip_stream_cache: Dictionary = {}
static var _voice_blip_missing: Dictionary = {}

## Alias map: cutscene theme/portrait keys that don't map 1:1 to a file.
## Left side is the value parsed from entry.theme/entry.portrait, right is the
## <id> part of voice_blip_<id>.ogg. Anything unmapped uses its raw key.
const VOICE_BLIP_ALIASES := {
	"narrator": "narrator",
	"elder": "theron",
	"scholar": "scholar",
	"shopkeeper": "generic_npc",
	"villager": "generic_npc",
	"merchant": "generic_npc",
	"guard": "generic_npc",
}

## UI Elements
var _background: ColorRect
var _dialogue_box: Control
var _portrait_frame: Control
var _portrait_image: TextureRect
var _portrait_bg: ColorRect = null
var _portrait_theme_bg: Color = Color(0.05, 0.05, 0.08)
var _speaker_label: Label
## The world whose names and faces the party wears in this scene; -1 is the one the player stands in.
var people_of_world: int = -1
var _text_label: RichTextLabel
var _advance_hint: Label
var _hint_base_y: float = 0.0

## Wave C: thinking indicator. Renders animated dots ("·", "··", "···") in
## place of the dialogue body while the LLM is fetching a line. The advance
## hint is hidden and input is swallowed so the player can't blow past an
## empty box. Toggled by set_thinking(active: bool).
## Past this, a thinking box stops blocking the field — see _conversation_blocks_field.
const THINKING_BLOCK_MAX_MS: int = 15000
## The live bound. Separate from the const ONLY so a test can drive the elapsed case without
## sleeping 15s; nothing in production writes it. Back-dating the stamp instead goes NEGATIVE in a
## fresh process (ticks start near zero), which the started-yet guard below correctly rejects.
var thinking_block_max_ms: int = THINKING_BLOCK_MAX_MS
var _thinking_since_ms: int = 0
var _thinking_label: Label
var _thinking_timer: Timer
var _thinking_dots_step: int = 0
const THINKING_FRAMES: Array[String] = ["·", "··", "···"]
const THINKING_TICK_SEC: float = 0.25

## Styling
const TILE_SIZE = 4
const BOX_HEIGHT = 150
## The name's box starts where the frame's top border ends: at 0 the pixel face's caps stood on the border (his real frame, 2026-11-20).
const SPEAKER_Y := TILE_SIZE
const PORTRAIT_SIZE = 80
const MARGIN = 16

## Expression tints — applied to portrait modulate for emotional coloring
## Usage in cutscene JSON: "portrait": "fighter_angry" or "cleric_sad"
const EXPRESSION_TINTS = {
	"angry": Color(1.3, 0.8, 0.8),       # Red-warm tint
	"sad": Color(0.8, 0.85, 1.2),         # Blue-cool tint
	"happy": Color(1.2, 1.15, 0.9),       # Warm gold tint
	"surprised": Color(1.3, 1.3, 1.1),    # Bright flash
	"worried": Color(0.9, 0.9, 1.1),      # Slight cool desaturation
	"determined": Color(1.1, 1.0, 0.85),  # Warm focused
	"mysterious": Color(0.85, 0.8, 1.15), # Purple-ish mystery
}

## Character color themes - extended for cutscene NPCs
const CHARACTER_THEMES = {
	"hero": {
		"bg": Color(0.1, 0.1, 0.25),
		"border": Color(0.7, 0.7, 1.0),
		"text": Color(1.0, 1.0, 1.0),
		"name": Color(0.5, 0.7, 1.0),
		"portrait_bg": Color(0.15, 0.15, 0.35)
	},
	"fighter": {
		"bg": Color(0.1, 0.1, 0.25),
		"border": Color(0.7, 0.7, 1.0),
		"text": Color(1.0, 1.0, 1.0),
		"name": Color(0.5, 0.7, 1.0),
		"portrait_bg": Color(0.15, 0.15, 0.35)
	},
	"cleric": {
		"bg": Color(0.15, 0.1, 0.2),
		"border": Color(1.0, 0.8, 0.9),
		"text": Color(1.0, 0.95, 1.0),
		"name": Color(1.0, 0.7, 0.85),
		"portrait_bg": Color(0.2, 0.1, 0.25)
	},
	"healer": {
		"bg": Color(0.15, 0.1, 0.2),
		"border": Color(1.0, 0.8, 0.9),
		"text": Color(1.0, 0.95, 1.0),
		"name": Color(1.0, 0.7, 0.85),
		"portrait_bg": Color(0.2, 0.1, 0.25)
	},
	"rogue": {
		"bg": Color(0.08, 0.08, 0.12),
		"border": Color(0.6, 0.5, 0.7),
		"text": Color(0.9, 0.85, 1.0),
		"name": Color(0.7, 0.9, 0.5),
		"portrait_bg": Color(0.1, 0.1, 0.15)
	},
	"mage": {
		"bg": Color(0.05, 0.0, 0.12),
		"border": Color(0.6, 0.3, 0.8),
		"text": Color(0.85, 0.75, 1.0),
		"name": Color(0.9, 0.5, 0.9),
		"portrait_bg": Color(0.08, 0.02, 0.15)
	},
	"bard": {
		"bg": Color(0.12, 0.08, 0.02),
		"border": Color(0.9, 0.75, 0.4),
		"text": Color(1.0, 0.95, 0.85),
		"name": Color(1.0, 0.85, 0.4),
		"portrait_bg": Color(0.15, 0.1, 0.05)
	},
	"narrator": {
		"bg": Color(0.02, 0.02, 0.05),
		"border": Color(0.4, 0.4, 0.5),
		"text": Color(0.8, 0.8, 0.85),
		"name": Color(0.6, 0.6, 0.7),
		"portrait_bg": Color(0.05, 0.05, 0.08)
	},
	"elder": {
		"bg": Color(0.1, 0.08, 0.05),
		"border": Color(0.7, 0.6, 0.4),
		"text": Color(1.0, 0.95, 0.85),
		"name": Color(0.85, 0.75, 0.5),
		"portrait_bg": Color(0.12, 0.1, 0.06)
	},
	"scholar": {
		"bg": Color(0.05, 0.08, 0.1),
		"border": Color(0.4, 0.7, 0.8),
		"text": Color(0.9, 0.95, 1.0),
		"name": Color(0.5, 0.85, 0.95),
		"portrait_bg": Color(0.06, 0.1, 0.12)
	},
	"merchant": {
		"bg": Color(0.08, 0.1, 0.05),
		"border": Color(0.6, 0.8, 0.4),
		"text": Color(0.95, 1.0, 0.9),
		"name": Color(0.7, 0.9, 0.4),
		"portrait_bg": Color(0.1, 0.12, 0.06)
	},
	# Added 2026-08-01 so NPCs can be typed by their actual role. These three
	# archetypes had sheets and portraits but NO theme, so retyping an NPC to
	# them would have fixed the sprite and dropped the box to narrator grey.
	"child": {
		"bg": Color(0.11, 0.09, 0.04),
		"border": Color(0.95, 0.8, 0.45),
		"text": Color(1.0, 0.97, 0.88),
		"name": Color(1.0, 0.85, 0.5),
		"portrait_bg": Color(0.13, 0.11, 0.05)
	},
	"blacksmith": {
		"bg": Color(0.12, 0.06, 0.04),
		"border": Color(0.85, 0.45, 0.2),
		"text": Color(1.0, 0.92, 0.85),
		"name": Color(0.95, 0.55, 0.25),
		"portrait_bg": Color(0.14, 0.07, 0.04)
	},
	"monk": {
		"bg": Color(0.1, 0.08, 0.04),
		"border": Color(0.8, 0.62, 0.3),
		"text": Color(0.98, 0.94, 0.86),
		"name": Color(0.9, 0.72, 0.38),
		"portrait_bg": Color(0.12, 0.09, 0.05)
	},
	"shopkeeper": {
		"bg": Color(0.1, 0.08, 0.04),
		"border": Color(0.8, 0.65, 0.3),
		"text": Color(1.0, 0.95, 0.85),
		"name": Color(0.9, 0.75, 0.35),
		"portrait_bg": Color(0.12, 0.1, 0.05)
	},
	"guard": {
		"bg": Color(0.06, 0.08, 0.10),
		"border": Color(0.55, 0.62, 0.72),
		"text": Color(0.92, 0.95, 1.0),
		"name": Color(0.75, 0.85, 0.95),
		"portrait_bg": Color(0.08, 0.10, 0.13)
	},
	"villager": {
		"bg": Color(0.06, 0.06, 0.05),
		"border": Color(0.5, 0.5, 0.4),
		"text": Color(0.9, 0.88, 0.82),
		"name": Color(0.7, 0.68, 0.55),
		"portrait_bg": Color(0.08, 0.08, 0.06)
	},
	"mysterious": {
		"bg": Color(0.03, 0.02, 0.06),
		"border": Color(0.5, 0.3, 0.6),
		"text": Color(0.85, 0.8, 0.95),
		"name": Color(0.7, 0.5, 0.9),
		"portrait_bg": Color(0.05, 0.03, 0.08)
	},
	"enemy": {
		"bg": Color(0.15, 0.05, 0.05),
		"border": Color(0.8, 0.3, 0.3),
		"text": Color(1.0, 0.9, 0.9),
		"name": Color(1.0, 0.5, 0.4),
		"portrait_bg": Color(0.2, 0.08, 0.08)
	},
	"goblin": {
		"bg": Color(0.08, 0.1, 0.04),
		"border": Color(0.5, 0.7, 0.3),
		"text": Color(0.9, 1.0, 0.85),
		"name": Color(0.6, 0.85, 0.3),
		"portrait_bg": Color(0.1, 0.12, 0.05)
	},
	"system": {
		"bg": Color(0.0, 0.02, 0.05),
		"border": Color(0.0, 0.6, 0.4),
		"text": Color(0.0, 1.0, 0.7),
		"name": Color(0.0, 0.8, 0.5),
		"portrait_bg": Color(0.0, 0.03, 0.06)
	},
	# Tick 294: per-job dialogue themes for the advanced + meta jobs.
	# Pre-fix any cutscene line tagged with one of these jobs as
	# `theme` fell through to "narrator"'s flat gray (line 585
	## fallback), losing the per-job voice carrying through ticks
	## 124 (JOB_QUIP_COLORS) and 293 (Win98Menu CHARACTER_STYLES).
	## Each scheme anchors on JOB_QUIP_COLORS base color.
	# ---- Advanced jobs ----
	"guardian": {
		"bg": Color(0.10, 0.09, 0.06),
		"border": Color(0.85, 0.78, 0.55),
		"text": Color(1.0, 0.95, 0.85),
		"name": Color(0.95, 0.85, 0.55),
		"portrait_bg": Color(0.12, 0.10, 0.07)
	},
	"ninja": {
		"bg": Color(0.05, 0.05, 0.08),
		"border": Color(0.65, 0.65, 0.75),
		"text": Color(0.92, 0.92, 0.98),
		"name": Color(0.85, 0.85, 0.95),
		"portrait_bg": Color(0.06, 0.06, 0.10)
	},
	"summoner": {
		"bg": Color(0.05, 0.12, 0.12),
		"border": Color(0.4, 0.9, 0.8),
		"text": Color(0.85, 1.0, 0.95),
		"name": Color(0.55, 0.95, 0.85),
		"portrait_bg": Color(0.06, 0.13, 0.13)
	},
	"speculator": {
		"bg": Color(0.06, 0.12, 0.06),
		"border": Color(0.4, 0.85, 0.4),
		"text": Color(0.92, 1.0, 0.92),
		"name": Color(0.55, 0.9, 0.50),
		"portrait_bg": Color(0.07, 0.13, 0.07)
	},
	# ---- Meta jobs ----
	"scriptweaver": {
		"bg": Color(0.0, 0.08, 0.04),
		"border": Color(0.0, 0.95, 0.55),
		"text": Color(0.7, 1.0, 0.75),
		"name": Color(0.4, 1.0, 0.65),
		"portrait_bg": Color(0.0, 0.09, 0.05)
	},
	"time_mage": {
		"bg": Color(0.06, 0.08, 0.14),
		"border": Color(0.75, 0.88, 1.0),
		"text": Color(0.9, 0.95, 1.0),
		"name": Color(0.85, 0.92, 1.0),
		"portrait_bg": Color(0.07, 0.09, 0.15)
	},
	"necromancer": {
		"bg": Color(0.06, 0.02, 0.08),
		"border": Color(0.65, 0.35, 0.75),
		"text": Color(0.92, 0.85, 1.0),
		"name": Color(0.80, 0.55, 0.95),
		"portrait_bg": Color(0.07, 0.03, 0.09)
	},
	"bossbinder": {
		"bg": Color(0.10, 0.02, 0.04),
		"border": Color(0.95, 0.25, 0.35),
		"text": Color(1.0, 0.92, 0.92),
		"name": Color(1.0, 0.45, 0.50),
		"portrait_bg": Color(0.11, 0.03, 0.05)
	},
	"skiptrotter": {
		"bg": Color(0.10, 0.10, 0.02),
		"border": Color(0.95, 0.85, 0.35),
		"text": Color(1.0, 1.0, 0.85),
		"name": Color(1.0, 0.95, 0.55),
		"portrait_bg": Color(0.11, 0.11, 0.03)
	},
}

## npc_type -> an EXISTING theme, for roles with no palette of their own. Every target
## must be a CHARACTER_THEMES key; aliasing to another missing name re-enters the same
## silent narrator fallback and looks fixed. A real palette added later wins on its own.
const THEME_ALIASES := {
	"soldier": "guard", "knight": "guard",
	"hooded_mage": "mage", "apprentice": "mage",
	"herbalist": "cleric", "pilgrim": "cleric",
	"scholarly": "scholar",
	"bartender": "shopkeeper", "innkeeper": "shopkeeper", "traveler": "merchant",
	"fairy": "mage", "ghost": "mysterious",
	"adventurer": "hero", "dancer": "bard",
	"farmer": "villager", "maid": "villager", "nervous": "villager",
}
## `child` and `blacksmith` removed 2026-08-05 — they now carry their OWN palettes above,
## so the aliases were dead weight that reads as intent. test_an_alias_never_shadows_a_real_palette
## went red and handed over this exact deletion: the self-expiring exemption doing its job,
## with the second lane to land paying the one-line cost.


## Direct hit wins, then the alias, then narrator. Order-independent by construction:
## if a real palette for an aliased role lands later, this returns it without an edit.
func resolve_theme(theme_name: String) -> Dictionary:
	if CHARACTER_THEMES.has(theme_name):
		return CHARACTER_THEMES[theme_name]
	var aliased: String = str(THEME_ALIASES.get(theme_name, ""))
	if aliased != "" and CHARACTER_THEMES.has(aliased):
		return CHARACTER_THEMES[aliased]
	return CHARACTER_THEMES["narrator"]


func _ready() -> void:
	layer = 96  # Above CutsceneDirector (95), below transitions (100)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_typing_timer()
	_build_ui()
	visible = false
	PadCaptionRefresh.watch(self, _refresh_hint_for_pad)


func _exit_tree() -> void:
	_drop_field_lock()
	if SoundManager:
		SoundManager.stop_voiced_line(self)
	if _typing_timer and is_instance_valid(_typing_timer):
		_typing_timer.stop()
	# The duck lives on the SoundManager AUTOLOAD, which outlives this node — freeing mid-line otherwise strands music at DUCK_TARGET_DB for the rest of the session.
	if _ducked_music:
		_duck_music_for_dialogue(false)


func _field_lock_id_for() -> String:
	if _field_lock_id == "":
		_field_lock_id = "dialogue_box_%d" % get_instance_id()
	return _field_lock_id


func _field_lock_node() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().root.get_node_or_null("InputLockManager")


## True while this box is actually on screen. An empty hidden panel must not keep the field frozen.
## ⛔ A THINKING BOX STOPS BLOCKING AFTER THINKING_BLOCK_MAX_MS, and that bound is load-bearing.
## _process heartbeats the field lock while this is true, and a heartbeated lock can never be
## reaped — so an owner stranded mid-await (DynamicConversation's documented entry-latch) used to
## hold the lock forever: player frozen, overworld menu refused because its gate reads is_locked(),
## and the only recovery (abort_all_conversations) needs a scene change the frozen player cannot
## cause. Measured before this bound: is_locked() stayed true past the reaper's timeout indefinitely.
func _conversation_blocks_field() -> bool:
	if not visible:
		return false
	if is_backlog_open():
		return true
	if is_thinking():
		return not _thinking_outlived_its_welcome()
	if _holding_last_line:
		return true
	return not _dialogue_queue.is_empty()


## True once a thinking state has run longer than any real reply should take. LLMService's own
## CLIENT_TIMEOUT_SEC is 6s, so this sits well above it: a slow backend is not a strand.
func _thinking_outlived_its_welcome() -> bool:
	return _thinking_since_ms > 0 and Time.get_ticks_msec() - _thinking_since_ms > thinking_block_max_ms


func _hold_field_lock() -> void:
	var ilm := _field_lock_node()
	if ilm == null or not ilm.has_method("push_lock"):
		return
	ilm.push_lock(_field_lock_id_for())
	_holds_field_lock = true


## Pop is deferred to _process so the press that closes the box cannot also open a field menu.
func _drop_field_lock() -> void:
	if not _holds_field_lock:
		return
	_holds_field_lock = false
	var ilm := _field_lock_node()
	if ilm and ilm.has_method("pop_lock"):
		ilm.pop_lock(_field_lock_id_for())


func _setup_typing_timer() -> void:
	_typing_timer = Timer.new()
	_typing_timer.one_shot = false
	_typing_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_typing_timer.timeout.connect(_on_typing_tick)
	add_child(_typing_timer)

	# Wave C: thinking-indicator tick. Driven only while set_thinking(true)
	# is active so it doesn't waste frames during normal dialogue. PROCESS_MODE_ALWAYS
	# so it ticks through pause / input-locked states.
	_thinking_timer = Timer.new()
	_thinking_timer.one_shot = false
	_thinking_timer.wait_time = THINKING_TICK_SEC
	_thinking_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_thinking_timer.timeout.connect(_on_thinking_tick)
	add_child(_thinking_timer)

	# Dedicated stream player for voice blips — bypasses SoundManager
	# cooldown so rapid per-character beeps play cleanly.
	_voice_blip_player = AudioStreamPlayer.new()
	_voice_blip_player.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_voice_blip_player.volume_db = -6.0
	_voice_blip_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_voice_blip_player)


func _resolve_voice_blip_key(portrait_type: String, theme_name: String) -> String:
	"""Pick the voice blip id for the given speaker. Priority:
	  1. VOICE_BLIP_ALIASES lookup on portrait_type then theme_name
	  2. raw portrait_type
	  3. raw theme_name
	  4. VOICE_BLIP_FALLBACK"""
	if VOICE_BLIP_ALIASES.has(portrait_type):
		return VOICE_BLIP_ALIASES[portrait_type]
	if VOICE_BLIP_ALIASES.has(theme_name):
		return VOICE_BLIP_ALIASES[theme_name]
	if portrait_type != "":
		return portrait_type
	if theme_name != "":
		return theme_name
	return VOICE_BLIP_FALLBACK


func _load_voice_blip(speaker_key: String, speaker_name: String = "") -> void:
	"""Load and cache the voice blip stream for a speaker. Falls back to
	VOICE_BLIP_FALLBACK if the speaker-specific file is missing. Pitch
	always derives from the speaker name (when provided) so two NPCs
	sharing a blip family — eight scholars, two guards — still sound
	individually distinct. speaker_name="" reverts to the legacy
	speaker_key hash for back-compat with callers that don't plumb the
	name through."""
	var pitch_source: String = speaker_name if speaker_name != "" else speaker_key
	_voice_blip_pitch_base = _hash_pitch(pitch_source)
	if speaker_key == _voice_blip_speaker_key and _voice_blip_stream != null:
		return
	_voice_blip_speaker_key = speaker_key
	_voice_blip_stream = _load_voice_blip_stream(speaker_key)
	if _voice_blip_stream == null and speaker_key != VOICE_BLIP_FALLBACK:
		_voice_blip_stream = _load_voice_blip_stream(VOICE_BLIP_FALLBACK)


static func _hash_pitch(key: String) -> float:
	"""Deterministic pitch multiplier in [0.82, 1.22] from a speaker name."""
	if key.is_empty():
		return 1.0
	var h: int = hash(key)
	# Map low bits into a ±20% window around 1.0
	var frac: float = float(h & 0xFFFF) / 65535.0
	return 0.82 + frac * 0.40


static func _load_voice_blip_stream(key: String) -> AudioStream:
	if _voice_blip_stream_cache.has(key):
		return _voice_blip_stream_cache[key]
	if _voice_blip_missing.get(key, false):
		return null
	var path := VOICE_BLIP_DIR + "voice_blip_" + key + ".ogg"
	if not ResourceLoader.exists(path):
		_voice_blip_missing[key] = true
		return null
	var stream := load(path) as AudioStream
	_voice_blip_stream_cache[key] = stream
	return stream


func _play_voice_blip() -> void:
	if _voice_blip_stream == null or _voice_blip_player == null:
		# Graceful fallback when no clips are installed yet — matches
		# the prior menu_move tick so typing still has audible feedback.
		if SoundManager:
			SoundManager.play_ui("menu_move")
		return
	_voice_blip_player.stream = _voice_blip_stream
	_voice_blip_player.pitch_scale = _voice_blip_pitch_base * randf_range(0.9, 1.1)
	_voice_blip_player.play()


## The dialogue body at 100% Text Size; Signpost reads at least this large (struktured 2026-11-30).
const BODY_FONT: int = 16


# Tick 222/223: scale a base font size via the shared TextScale util.
func _scaled_font_size(base: int) -> int:
	return TextScale.scaled(base)


func _build_ui() -> void:
	# Semi-transparent overlay (dimmer than battle - cutscenes are more immersive)
	_background = ColorRect.new()
	_background.color = Color(0, 0, 0, 0.3)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)

	# Calculate positions
	var screen_size = get_viewport().get_visible_rect().size
	var box_width = screen_size.x - MARGIN * 2
	var box_y = screen_size.y - BOX_HEIGHT - MARGIN

	# Main dialogue container
	_dialogue_box = Control.new()
	_dialogue_box.position = Vector2(MARGIN, box_y)
	_dialogue_box.size = Vector2(box_width, BOX_HEIGHT)
	_dialogue_box.clip_contents = true
	add_child(_dialogue_box)

	# Create initial empty state
	_create_dialogue_visuals(CHARACTER_THEMES["narrator"])


## ⛔ THE PANEL DID NOT GROW WITH ITS OWN FONTS, AND AT 200% TEXT SIZE 344 OF 535 AUTHORED
## DIALOGUE STEPS WERE CLIPPED. The three fonts here have scaled through TextScale since tick 222,
## but `BOX_HEIGHT` is a const and `_text_label` is `clip_contents = true`, so the box held 150px at
## every setting while the line height doubled. Measured on the real panel at 1248px wide:
##
##   scale  font  line_h  box holds  authored steps clipped (of 535)
##   1.00    16    23.0    4 lines           0        <- why nobody saw it
##   1.25    20    28.0    3 lines          19
##   1.50    24    34.0    3 lines          52
##   2.00    32    45.0    2 lines         344        <- 64% of the game's dialogue
##
## 🔑 `BattleDialogue._dialogue_metrics` ALREADY CARRIES THIS FIX, and its own comment cites THIS
## file as the model: "Text Size uses the same TextScale helper as cutscene dialogue. The panel
## grows with it so the line stays inside the box." The sibling was repaired and the surface it was
## copied from was not — so this mirrors that shape rather than inventing one.
##
## At 100% and 80% every slot is the authored number exactly, so the default panel does not move.
func _box_metrics() -> Dictionary:
	var speaker_px := _scaled_font_size(18)
	var body_px := _scaled_font_size(BODY_FONT)
	var hint_px := _scaled_font_size(14)
	var font: Font = UiFont.display()  # the speaker and hint are Labels
	var body_font: Font = UiFont.body()  # the body is a RichTextLabel, which draws the reading face
	var speaker_h := 26.0
	var line_h := 23.0
	var line_base := 23.0
	var hint_h := 16.0
	if font:
		speaker_h = float(font.get_height(speaker_px))
		hint_h = float(font.get_height(hint_px))
	if body_font:
		line_h = maxf(1.0, float(body_font.get_height(body_px)))
		line_base = maxf(1.0, float(body_font.get_height(16)))
	var text_y := float(TILE_SIZE * 2 + 22)
	var text_h := float(BOX_HEIGHT - TILE_SIZE * 4 - 30)
	var box_h := float(BOX_HEIGHT)
	var hint_y := box_h - 20.0
	if speaker_px > 18 or body_px > 16 or hint_px > 14:
		var hint_block: float = hint_h + 6.0
		text_y = float(TILE_SIZE * 2 - 8) + speaker_h + 4.0
		## ⛔ THE RATIO IS SQUARED, AND PROPORTIONAL GROWTH WAS NOT ENOUGH. Measured: growing the
		## rect by line_h/line_base alone kept the box at four lines and still clipped 55 of 535
		## steps at 200%. A larger font is also WIDER, so characters-per-line falls by the same
		## ratio and the REQUIRED line count rises by it — the needed height scales with the
		## square. One factor buys taller lines, the other buys more of them.
		var growth: float = line_h / line_base
		text_h = ceil(float(BOX_HEIGHT - TILE_SIZE * 4 - 30) * growth * growth)
		var least: float = maxf(_tallest_line(body_font, body_px) + line_h * 0.5, float(BOX_HEIGHT) - text_y - hint_block)
		text_h = minf(text_h, least)  # room for the longest line in the pack hid two thirds of the scene behind a "No."
		box_h = text_y + text_h + hint_block
		hint_y = box_h - hint_block
		## The panel can never exceed the viewport: a 200% setting on a short window would
		## otherwise push the box off the top rather than clip inside it.
		var cap: float = get_viewport().get_visible_rect().size.y - float(MARGIN * 2)
		if cap >= float(BOX_HEIGHT) and box_h > cap:
			text_h = maxf(line_h, text_h - (box_h - cap))
			box_h = cap
			hint_y = box_h - hint_block
	return {"box_h": box_h, "text_y": text_y, "text_h": text_h, "hint_y": hint_y, "speaker_h": speaker_h}


## The height the longest line of this conversation needs, beside a portrait; one box for all of it, so it does not jump from line to line. Nothing queued asks for all the room there is.
func _tallest_line(font: Font, px: int) -> float:
	if font == null or _dialogue_queue.is_empty() or _dialogue_box == null:
		return INF
	var width: float = _dialogue_box.size.x - float(PORTRAIT_SIZE + TILE_SIZE * 7)
	var tallest := 0.0
	for entry in _dialogue_queue:
		tallest = maxf(tallest, font.get_multiline_string_size(str(entry.get("text", "")), HORIZONTAL_ALIGNMENT_LEFT, width, px).y)
	return tallest


func _create_dialogue_visuals(theme: Dictionary) -> void:
	for child in _dialogue_box.get_children():
		child.queue_free()

	## The panel is re-sized here rather than only in _build_ui because this runs on every theme
	## change and TextScale is read live — a Text Size change applies on the next cutscene.
	var m: Dictionary = _box_metrics()
	var screen_h: float = get_viewport().get_visible_rect().size.y
	_dialogue_box.size.y = float(m["box_h"])
	_dialogue_box.position.y = screen_h - float(m["box_h"]) - float(MARGIN)
	var box_width = _dialogue_box.size.x
	var box_height = _dialogue_box.size.y

	# Box background
	var box_bg = ColorRect.new()
	box_bg.color = theme["bg"]
	box_bg.size = Vector2(box_width, box_height)
	_dialogue_box.add_child(box_bg)

	# Border (pixel-tile style)
	_draw_retro_border(_dialogue_box, box_width, box_height, theme["border"])

	# Portrait frame (left side)
	_portrait_frame = Control.new()
	_portrait_frame.position = Vector2(TILE_SIZE * 2, TILE_SIZE * 2)
	_portrait_frame.size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	_dialogue_box.add_child(_portrait_frame)

	_portrait_bg = ColorRect.new()
	_portrait_bg.color = theme["portrait_bg"]
	_portrait_bg.size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	_portrait_frame.add_child(_portrait_bg)
	_portrait_theme_bg = theme["portrait_bg"]

	_draw_retro_border(_portrait_frame, PORTRAIT_SIZE, PORTRAIT_SIZE, theme["border"].darkened(0.2))

	# Enable clipping so large artist portraits don't overflow the frame
	_portrait_frame.clip_contents = true

	# Portrait image
	_portrait_image = TextureRect.new()
	_portrait_image.position = Vector2(4, 4)
	_portrait_image.size = Vector2(PORTRAIT_SIZE - 8, PORTRAIT_SIZE - 8)
	_portrait_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_frame.add_child(_portrait_image)

	# Text area (right of portrait)
	var text_x = PORTRAIT_SIZE + TILE_SIZE * 4
	var text_width = box_width - text_x - TILE_SIZE * 3

	# Speaker name
	_speaker_label = Label.new()
	# 2026-07-16 struktured: post-font-bump (+25%) the 18pt speaker name clipped into the body text — raised 8px + taller box, body pushed down to match.
	_speaker_label.position = Vector2(text_x, SPEAKER_Y)
	_speaker_label.size = Vector2(text_width, 26)
	_speaker_label.clip_text = false
	_speaker_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	# Tick 222: scale via GameState.text_size_scale (accessibility). Reads live so a SettingsMenu change applies on next cutscene.
	_speaker_label.add_theme_font_size_override("font_size", _scaled_font_size(18))
	_speaker_label.add_theme_color_override("font_color", theme["name"])
	_dialogue_box.add_child(_speaker_label)

	# Dialogue text — scroll stays off during typing (character-by-character
	# reveal would fight scrollbar) but enables in _finish_typing so the
	# player can scroll any overflow before advancing.
	_text_label = RichTextLabel.new()
	_text_label.position = Vector2(text_x, float(m["text_y"]))
	_text_label.size = Vector2(text_width, float(m["text_h"]))
	_text_label.bbcode_enabled = true
	_text_label.scroll_active = false
	_text_label.clip_contents = true
	# Tick 222: scale.
	_text_label.add_theme_font_size_override("normal_font_size", _scaled_font_size(BODY_FONT))
	_text_label.add_theme_color_override("default_color", theme["text"])
	_dialogue_box.add_child(_text_label)

	# Advance hint — list all three input methods so kb/mouse users know
	# what works. (Pre-2026-05-03 only mentioned gamepad/keyboard.)
	_advance_hint = Label.new()
	_advance_hint.text = advance_hint_text()
	## Right-aligned to the body's right margin: a fixed 140px ran past the border at 200%, or with a pad, page counter or Log key.
	_advance_hint.position = Vector2(TILE_SIZE * 4, float(m["hint_y"]))
	_advance_hint.size = Vector2(box_width - TILE_SIZE * 7, 0)
	_advance_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# Tick 222: scale.
	_advance_hint.add_theme_font_size_override("font_size", _scaled_font_size(14))
	_advance_hint.add_theme_color_override("font_color", theme["text"].darkened(0.4))
	_advance_hint.visible = false
	_dialogue_box.add_child(_advance_hint)
	_hint_base_y = float(m["hint_y"])
	_place_advance_hint()

	# Wave C: thinking indicator. Same anchor + size as _text_label so the
	# animated dots replace the body content without re-flowing the panel.
	# Hidden by default; surfaced by set_thinking(true) during awaited LLM
	# calls so the player can see "the NPC is composing a reply" instead of
	# a blank box (or a stuck player) for the full HTTPRequest timeout.
	_thinking_label = Label.new()
	_thinking_label.position = _text_label.position
	_thinking_label.size = _text_label.size
	_thinking_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_thinking_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# Tick 222: scale.
	_thinking_label.add_theme_font_size_override("font_size", _scaled_font_size(18))
	_thinking_label.add_theme_color_override("font_color", theme["text"].darkened(0.2))
	_thinking_label.visible = false
	_thinking_label.text = THINKING_FRAMES[0]
	_dialogue_box.add_child(_thinking_label)


## =====================
## BACKLOG (re-read what just went past)
## =====================

func _record_in_backlog(speaker: String, text: String) -> void:
	if text.strip_edges() == "":
		return
	_backlog.append({"speaker": speaker, "text": text})
	while _backlog.size() > BACKLOG_MAX:
		_backlog.pop_front()


func backlog_size() -> int:
	return _backlog.size()


func is_backlog_open() -> bool:
	return _backlog_layer != null and is_instance_valid(_backlog_layer)


## The backlog affordance is only advertised once there is something behind the current line.
## The fixed 20px at 80-100% was shorter than the label (taller still with a pad glyph), whose last rows drew on the bottom border.
func _place_advance_hint() -> void:
	if _advance_hint == null or not is_instance_valid(_advance_hint) or _dialogue_box == null:
		return
	_advance_hint.position.y = minf(_hint_base_y, _dialogue_box.size.y - TILE_SIZE - _advance_hint.get_minimum_size().y)


func _backlog_hint_fragment() -> String:
	if _backlog.size() < 2:
		return ""
	return "   [%s] Log" % InputProfileManager.hint_for_action("ui_up")


func toggle_backlog() -> void:
	if is_backlog_open():
		close_backlog()
	else:
		open_backlog()


func open_backlog() -> void:
	if is_backlog_open() or _backlog.is_empty():
		return
	# A typewriter mid-line must not keep typing under a panel the player is reading.
	if _typing_timer and is_instance_valid(_typing_timer):
		_typing_timer.stop()

	_backlog_layer = Control.new()
	_backlog_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backlog_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backlog_layer)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backlog_layer.add_child(dim)

	var vp: Vector2 = get_viewport().get_visible_rect().size
	var panel: Control = RetroPanel.create_panel(
		BACKLOG_PANEL_W, BACKLOG_PANEL_H,
		Color(0.05, 0.05, 0.08, 0.97), Color(0.85, 0.8, 0.55), Color(0.2, 0.18, 0.1))
	panel.position = Vector2((vp.x - BACKLOG_PANEL_W) * 0.5, (vp.y - BACKLOG_PANEL_H) * 0.5)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backlog_layer.add_child(panel)

	var title := Label.new()
	## ⛔ THE HEADER HAD A FIXED 28px BOX AND A SCALED FONT, so at Text Size 150% and 200% it drew
	## DOWN into the scroll container that starts at y=48 and overlapped the first backlog row.
	## Measured: font height 23 / 28 / 34 / 45 at 100 / 125 / 150 / 200%. A Label does not clip by
	## default, so nothing was hidden — the title simply printed through the newest line.
	##
	## 🔑 The pairing is why it is worth fixing rather than noting: the backlog exists to re-read a
	## line you missed, and a player on 200% text is the one most likely to have missed it. Same
	## defect family as the dialogue panel itself (`_box_metrics`), one surface over.
	var title_h: float = 28.0
	var title_font: Font = UiFont.display()
	if title_font != null:
		title_h = maxf(28.0, float(title_font.get_height(_scaled_font_size(18))))
	title.text = "Already said"
	title.position = Vector2(20, 12)
	title.size = Vector2(BACKLOG_PANEL_W - 40, title_h)
	title.add_theme_font_size_override("font_size", _scaled_font_size(18))
	title.add_theme_color_override("font_color", Color(0.9, 0.85, 0.6))
	panel.add_child(title)

	_backlog_scroll = ScrollContainer.new()
	## The rows start BELOW whatever the header actually needs, not below a hardcoded 48.
	var scroll_y: float = maxf(48.0, 12.0 + title_h + 8.0)
	_backlog_scroll.position = Vector2(16, scroll_y)
	_backlog_scroll.size = Vector2(BACKLOG_PANEL_W - 32, float(BACKLOG_PANEL_H) - scroll_y - 44.0)
	_backlog_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(_backlog_scroll)

	_backlog_rows = VBoxContainer.new()
	_backlog_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_backlog_rows.add_theme_constant_override("separation", 10)
	_backlog_scroll.add_child(_backlog_rows)

	for entry in _backlog:
		var row := Label.new()
		var who: String = str(entry.get("speaker", ""))
		row.text = ("%s: %s" % [who, entry["text"]]) if who != "" else str(entry["text"])
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.custom_minimum_size = Vector2(BACKLOG_PANEL_W - 60, 0)
		row.add_theme_font_size_override("font_size", _scaled_font_size(15))
		row.add_theme_color_override("font_color", Color(0.9, 0.9, 0.95) if who == "" else Color(1.0, 0.97, 0.85))
		_backlog_rows.add_child(row)

	var hint := Label.new()
	hint.text = "[%s] Scroll    [%s] Close" % [
		InputProfileManager.hint_for_action("ui_down"),
		InputProfileManager.hint_for_action("ui_cancel"),
	]
	## And the close prompt sits on its own measured height rather than a fixed 24 at a fixed
	## offset — at 200% the old numbers put its bottom edge exactly on the panel edge, with no
	## margin left for a font whose metrics differ by a pixel.
	var hint_h: float = 24.0
	if title_font != null:
		hint_h = maxf(24.0, float(title_font.get_height(_scaled_font_size(14))))
	hint.position = Vector2(20, float(BACKLOG_PANEL_H) - hint_h - 10.0)
	hint.size = Vector2(BACKLOG_PANEL_W - 40, hint_h)
	hint.add_theme_font_size_override("font_size", _scaled_font_size(14))
	hint.add_theme_color_override("font_color", Color(0.65, 0.65, 0.75))
	panel.add_child(hint)

	# Open at the BOTTOM: the line you just missed is the newest one.
	call_deferred("_scroll_backlog_to_end")


func _scroll_backlog_to_end() -> void:
	if _backlog_scroll == null or not is_instance_valid(_backlog_scroll):
		return
	var bar := _backlog_scroll.get_v_scroll_bar()
	if bar:
		_backlog_scroll.scroll_vertical = int(bar.max_value)


func close_backlog() -> void:
	if not is_backlog_open():
		return
	_backlog_layer.queue_free()
	_backlog_layer = null
	_backlog_rows = null
	_backlog_scroll = null
	# Resume a line that was still typing when the panel went up.
	if _is_typing and _typing_timer and is_instance_valid(_typing_timer):
		_typing_timer.start(_typing_speed)


func _scroll_backlog(delta: int) -> void:
	if _backlog_scroll == null or not is_instance_valid(_backlog_scroll):
		return
	_backlog_scroll.scroll_vertical += delta


func _draw_retro_border(parent: Control, width: float, height: float, color: Color) -> void:
	var shadow_color = color.darkened(0.5)

	var top = ColorRect.new()
	top.color = color
	top.position = Vector2(0, 0)
	top.size = Vector2(width, TILE_SIZE)
	parent.add_child(top)

	var bottom = ColorRect.new()
	bottom.color = shadow_color
	bottom.position = Vector2(0, height - TILE_SIZE)
	bottom.size = Vector2(width, TILE_SIZE)
	parent.add_child(bottom)

	var left = ColorRect.new()
	left.color = color
	left.position = Vector2(0, 0)
	left.size = Vector2(TILE_SIZE, height)
	parent.add_child(left)

	var right = ColorRect.new()
	right.color = shadow_color
	right.position = Vector2(width - TILE_SIZE, 0)
	right.size = Vector2(TILE_SIZE, height)
	parent.add_child(right)

	var inner_top = ColorRect.new()
	inner_top.color = color.lightened(0.3)
	inner_top.position = Vector2(TILE_SIZE, TILE_SIZE)
	inner_top.size = Vector2(width - TILE_SIZE * 2, 1)
	parent.add_child(inner_top)

	var inner_left = ColorRect.new()
	inner_left.color = color.lightened(0.3)
	inner_left.position = Vector2(TILE_SIZE, TILE_SIZE)
	inner_left.size = Vector2(1, height - TILE_SIZE * 2)
	parent.add_child(inner_left)


## =====================
## PUBLIC API
## =====================

func show_dialogue(dialogue_lines: Array, keep_visible: bool = false) -> void:
	keep_visible_on_finish = keep_visible
	_holding_last_line = false
	_dialogue_queue = without_own_names(dialogue_lines)
	_current_index = 0
	_accept_hold = 0.0  # a button still held from closing the last box must not blow through this one
	_ff_line_timer = 0.0
	visible = true
	_seat_box()
	# Music duck for modal dialogue — thinking indicator lives inside this panel so it composes safely (idempotent same-state). Forward-compat: no-op until cowir-music's SoundManager fold lands (feature/cowardly-irregular-music, msg 2707).
	_duck_music_for_dialogue(true)
	_show_current_line()
	if _conversation_blocks_field():
		_hold_field_lock()


func skip_all() -> void:
	"""Immediately finish all dialogue (for cutscene skip)."""
	keep_visible_on_finish = false
	_holding_last_line = false
	_finish_dialogue()


## Where the shown line's text sits on screen (its drawn height, not the box's): what a menu over a held line must not cover.
func held_text_rect() -> Rect2:
	if not visible or _text_label == null or not is_instance_valid(_text_label) or not _text_label.is_visible_in_tree():
		return Rect2()
	var r: Rect2 = _text_label.get_global_rect()
	r.size.y = minf(r.size.y, float(_text_label.get_content_height()))
	return r


## Move the held box to the top of the screen, for a choice menu too tall to fit under it; the next show_dialogue seats it again.
func lift_held_box() -> void:
	if _dialogue_box != null and is_instance_valid(_dialogue_box):
		_dialogue_box.position.y = float(MARGIN)


## Out of sight while a menu needs the whole screen; the line is still held, and seating the box brings it back.
func step_aside() -> void:
	if _dialogue_box != null and is_instance_valid(_dialogue_box):
		_dialogue_box.visible = false


## The words the player just chose, held in the box while a reply is awaited; the old answer standing there again read as if it had been said twice.
func hold_said_line(entry: Dictionary) -> void:
	_dialogue_queue = [entry]
	_current_index = 0
	visible = true
	_seat_box()
	_show_current_line()
	_finish_typing()
	_dialogue_queue = []
	_holding_last_line = true
	_advance_hint.visible = false


## Put a lifted held box back where a dialogue line sits, once the menu that needed the room is gone.
func seat_held_box() -> void:
	_seat_box()


func _seat_box() -> void:
	if _dialogue_box != null and is_instance_valid(_dialogue_box):
		_dialogue_box.visible = true
		_dialogue_box.position.y = get_viewport().get_visible_rect().size.y - _dialogue_box.size.y - float(MARGIN)


## Hide a line that was left up for a choice menu. No-op if the box is already down.
func dismiss_held_line() -> void:
	keep_visible_on_finish = false
	_holding_last_line = false
	if visible:
		_finish_dialogue()


## Wave C: toggle the LLM "thinking" indicator.
##
## When active=true:
##   - the dialogue text + advance hint are hidden
##   - the typing timer is paused so any in-flight typewriter doesn't race
##   - an animated "·" / "··" / "···" cycle renders in the body area
##   - _input() ignores ui_accept / mouse-advance so the player can't blow past
##
## When active=false:
##   - the indicator disappears and the panel returns to its prior state
##     (the next line is shown by _show_current_line or by the caller)
##
## Safe to call before the UI is built; toggles a flag and exits.
## Idempotent — successive true→true / false→false calls are no-ops.
func set_thinking(active: bool) -> void:
	if _thinking_label == null:
		# UI not built yet (e.g. called before show_dialogue). Defer; the next
		# show_current_line rebuild will reflect the desired state through the
		# stored typing-state machinery if needed.
		return
	if active == _thinking:
		return  # Idempotent.

	_thinking = active
	if active:
		# Pause the typewriter so the line under construction doesn't keep
		# rendering behind the indicator.
		if _typing_timer and is_instance_valid(_typing_timer):
			_typing_timer.stop()
		_thinking_dots_step = 0
		if _holding_last_line:
			# Keep the NPC's last words visible; pulse the hint instead of
			# covering the body with the thinking label.
			if _thinking_label and is_instance_valid(_thinking_label):
				_thinking_label.visible = false
			if _advance_hint and is_instance_valid(_advance_hint):
				_advance_hint.text = THINKING_FRAMES[0]
				_place_advance_hint()
				_advance_hint.visible = true
		else:
			# Blank the body and hide the advance hint.
			if _text_label and is_instance_valid(_text_label):
				_text_label.text = ""
			if _advance_hint and is_instance_valid(_advance_hint):
				_advance_hint.visible = false
			_thinking_label.text = THINKING_FRAMES[0]
			_thinking_label.visible = true
		_thinking_since_ms = Time.get_ticks_msec()
		if _thinking_timer and is_instance_valid(_thinking_timer):
			_thinking_timer.start()
		visible = true  # Make sure the dialogue panel is on-screen.
		_hold_field_lock()
		thinking_started.emit()
	else:
		_thinking_label.visible = false
		if _thinking_timer and is_instance_valid(_thinking_timer):
			_thinking_timer.stop()
		if _holding_last_line and _advance_hint and is_instance_valid(_advance_hint):
			_advance_hint.visible = false
		thinking_ended.emit()


func is_thinking() -> bool:
	return _thinking


func _on_thinking_tick() -> void:
	if not _thinking:
		return
	_thinking_dots_step = (_thinking_dots_step + 1) % THINKING_FRAMES.size()
	var frame: String = THINKING_FRAMES[_thinking_dots_step]
	if _holding_last_line and _advance_hint and is_instance_valid(_advance_hint):
		_advance_hint.text = frame
		_place_advance_hint()
	elif _thinking_label and is_instance_valid(_thinking_label):
		_thinking_label.text = frame


## A speaker tag that names a party job reads that job's name in the CURRENT world (cowir-story canon 21964: in W2-W6 the
## Fighter "simply *is*" a Security Guard). The authored line text is never touched, W1 is byte-identical (its world name is the
## base name), and any other speaker, Theron, a monster, "???", passes through as written.
## The box already heads each line with its speaker, so a line written "Mira: Welcome" drops its own name; a line naming anyone else keeps it.
static func without_own_names(lines: Array) -> Array:
	var out: Array = []
	for entry in lines:
		if entry is Dictionary and entry.has("text"):
			var e: Dictionary = (entry as Dictionary).duplicate()
			e["text"] = without_own_name(str(e.get("speaker", "")), str(e["text"]))
			out.append(e)
		else:
			out.append(entry)
	return out


static func without_own_name(speaker: String, text: String) -> String:
	var who := speaker.strip_edges()
	if who == "":
		return text
	var lead := text.strip_edges(true, false)
	## A two-word name's lines often call them by the first word alone (Borin Ashhand's "Borin: ..."); a last word is not taken ("Function:" is the Arbiter's joke).
	for name in [who, who.split(" ", false)[0]]:
		if lead.length() > name.length() + 1 and lead.substr(0, name.length() + 1).to_lower() == (name + ":").to_lower():
			return lead.substr(name.length() + 1).strip_edges(true, false)
	return text


func speaker_label(speaker: String) -> String:
	var job_id := job_id_named_by(speaker)
	return _job_display_name(job_id) if job_id != "" else speaker


## The job id a speaker tag names (its id or base name, any case), or "" for everyone else.
static func job_id_named_by(speaker: String) -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var js: Node = tree.root.get_node_or_null("JobSystem") if tree else null
	if js == null or speaker.strip_edges() == "":
		return ""
	var key: String = js.resolve_job_id(speaker.strip_edges().to_lower().replace(" ", "_"))
	return key if js.jobs.has(key) else ""


func _job_display_name(job_id: String) -> String:
	return Combatant.job_display_name_for_id(job_id, people_of_world)


## =====================
## DIALOGUE FLOW
## =====================

func _show_current_line() -> void:
	if _current_index >= _dialogue_queue.size():
		_finish_dialogue()
		return

	var entry = _dialogue_queue[_current_index]
	var theme_name = entry.get("theme", "narrator")
	var theme = resolve_theme(str(theme_name))

	_create_dialogue_visuals(theme)

	_speaker_label.text = speaker_label(str(entry.get("speaker", "")))
	line_shown.emit(str(entry.get("speaker", "")))

	# Set portrait (supports expression suffix: "fighter_angry", "cleric_sad")
	# Snary's speaker tag wins over an authored "goblin" portrait key.
	var portrait_raw = resolve_portrait_type(str(entry.get("speaker", "")), str(entry.get("portrait", "")), str(theme_name))
	var portrait_type = portrait_raw
	var expression = ""
	# Parse expression suffix
	for expr in EXPRESSION_TINTS.keys():
		if portrait_raw.ends_with("_" + expr):
			portrait_type = portrait_raw.substr(0, portrait_raw.length() - expr.length() - 1)
			expression = expr
			break
	_portrait_image.texture = HybridSpriteLoader.fitted_portrait(_create_portrait(portrait_type), _portrait_image.size)
	# The ground is chosen AFTER the art is known — _create_dialogue_visuals runs before it.
	if _portrait_bg and is_instance_valid(_portrait_bg):
		_portrait_bg.color = portrait_ground(_portrait_image.texture, _portrait_theme_bg)
	# Apply expression tint to portrait
	_portrait_image.modulate = EXPRESSION_TINTS.get(expression, Color.WHITE)

	# Load voice blip for this speaker — pitch derived from the speaker
	# NAME so NPCs sharing a blip family (8 scholars / 2 guards) still
	# sound individually distinct.
	_load_voice_blip(_resolve_voice_blip_key(portrait_type, theme_name), entry.get("speaker", ""))
	# A recorded line speaks instead of blipping; the previous line's recording stops either way.
	_line_voice_sec = 0.0
	if SoundManager:
		_line_voice_sec = SoundManager.play_dialogue_box_line(str(entry.get("speaker", "")), str(entry.get("text", "")), self)

	# Hide portrait frame for narrator (no-portrait mode)
	var hide_portrait = entry.get("hide_portrait", false)
	if portrait_type == "narrator" and entry.get("speaker", "") == "":
		hide_portrait = true

	if hide_portrait:
		_portrait_frame.visible = false
		# Expand text area to use full width
		var text_x = TILE_SIZE * 4
		var box_width = _dialogue_box.size.x
		_speaker_label.position.x = text_x
		_text_label.position.x = text_x
		_text_label.size.x = box_width - text_x - TILE_SIZE * 3
	else:
		_portrait_frame.visible = true

	# Start typing effect — pull the resolved speed FROM SETTINGS each line
	# so a toggle through the in-cutscene settings menu takes effect at the
	# next box, not the next cutscene.
	# One entry per LINE, recorded where the line is resolved rather than where a page is typed — a
	# paged line is one thing the player read, not three.
	# The backlog keeps what the player READ, so a W2 row says the world's name like the box did.
	_record_in_backlog(speaker_label(str(entry.get("speaker", ""))), str(entry.get("text", "")))
	# Paginate AFTER the hide_portrait block above — a narrator line owns the portrait's width too.
	_pages = _paginate(str(entry.get("text", "")))
	_page_index = 0
	_begin_page(_pages[0] if _pages.size() > 0 else "")


## Splits a line into box-sized pages at word boundaries. One page is the overwhelming case (1 of
## 3276 authored strings overflows at 1280), so a short line takes the first return and is untouched.
func _paginate(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	if text.is_empty() or _text_label == null or not is_instance_valid(_text_label):
		out.append(text)
		return out
	var font: Font = _text_label.get_theme_font("normal_font")
	var w: float = _text_label.size.x
	var h: float = _text_label.size.y
	if font == null or w <= 0.0 or h <= 0.0:
		out.append(text)
		return out
	# Measured on the raw string. No authored line uses bbcode today; a future tag would only break a page EARLY, never hide text.
	var fsz: int = _scaled_font_size(16)
	if font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, fsz).y <= h:
		out.append(text)
		return out
	var cur: String = ""
	for word in text.split(" "):
		var probe: String = word if cur.is_empty() else cur + " " + word
		if not cur.is_empty() and font.get_multiline_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, w, fsz).y > h:
			out.append(cur)
			cur = word
		else:
			cur = probe
	if not cur.is_empty():
		out.append(cur)
	return out


## Types one page. The portrait, theme and voice blip belong to the LINE and are not rebuilt here.
func _begin_page(text: String) -> void:
	_current_text = text
	_displayed_chars = 0
	_voice_blip_next_char = randi_range(VOICE_BLIP_STEP_MIN, VOICE_BLIP_STEP_MAX)
	_text_label.text = ""
	_text_label.scroll_active = false  # Disable scroll during typing
	_advance_hint.visible = false
	_typing_speed = _resolve_typing_speed()
	if _typing_speed <= 0.0:
		# "Instant" — bypass the typewriter, reveal the full line, fall
		# straight into _finish_typing so scroll/advance hint come up
		# without waiting on a single timer tick.
		_displayed_chars = _current_text.length()
		_text_label.text = _current_text
		_is_typing = true
		_finish_typing()
		return
	_is_typing = true
	_typing_timer.start(_typing_speed)


static func _resolve_typing_speed() -> float:
	# Read GameState.text_speed live so changes through SettingsMenu apply on
	# the very next dialogue line. Falls back to normal cadence when GameState
	# or the field is missing (which matters in unit-test contexts that don't
	# spin up the full autoload graph).
	var key: String = "normal"
	if GameState and "text_speed" in GameState:
		key = str(GameState.text_speed)
	if TYPING_SPEED_PRESETS.has(key):
		return TYPING_SPEED_PRESETS[key]
	return TYPING_SPEED_PRESETS["normal"]


func _on_typing_tick() -> void:
	if not is_instance_valid(self) or not is_instance_valid(_text_label):
		return

	if _displayed_chars < _current_text.length():
		_displayed_chars += 1
		_text_label.text = _current_text.substr(0, _displayed_chars)

		# Voice blip at jittered cadence (every 2-4 voiced characters) so it
		# doesn't feel metronomic. Punctuation and whitespace don't advance
		# the step counter so natural pauses stay silent.
		var ch := _current_text.substr(_displayed_chars - 1, 1)
		if _line_voice_sec <= 0.0 and _is_voiced_char(ch):
			if _displayed_chars >= _voice_blip_next_char:
				_play_voice_blip()
				_voice_blip_next_char = _displayed_chars + randi_range(VOICE_BLIP_STEP_MIN, VOICE_BLIP_STEP_MAX)
	else:
		_finish_typing()


static func _is_voiced_char(ch: String) -> bool:
	if ch.is_empty():
		return false
	# Alphanumeric (including accented) = voiced; whitespace/punctuation = silent
	var c := ch.unicode_at(0)
	if c >= 0x30 and c <= 0x39: return true   # 0-9
	if c >= 0x41 and c <= 0x5A: return true   # A-Z
	if c >= 0x61 and c <= 0x7A: return true   # a-z
	if c > 0x7F: return true                  # non-ASCII letters (é, ñ, etc.)
	return false


func _finish_typing() -> void:
	if _typing_timer and is_instance_valid(_typing_timer):
		_typing_timer.stop()
	_is_typing = false
	if _text_label and is_instance_valid(_text_label):
		_text_label.text = _current_text
		# Enable scroll after typing so the player can read overflow
		_text_label.scroll_active = true
	if _advance_hint and is_instance_valid(_advance_hint):
		_compose_advance_hint()
		_advance_hint.visible = true


func _compose_advance_hint() -> void:
	_advance_hint.text = advance_hint_text()  # re-resolved per line: a pad plugged in mid-scene changes the cap
	# A paged line must say so, or the player cannot tell a full box from a continued one.
	if _pages.size() > 1:
		_advance_hint.text = "%s  (%d/%d)" % [_advance_hint.text, _page_index + 1, _pages.size()]
	_advance_hint.text += _backlog_hint_fragment()
	_place_advance_hint()


## A line can wait on a press for as long as the player likes: a pad plugged in, pulled or rebound meanwhile re-derives the shown hint.
func _refresh_hint_for_pad() -> void:
	if _advance_hint == null or not is_instance_valid(_advance_hint) or not _advance_hint.visible or _is_typing or _thinking:
		return
	_compose_advance_hint()


func _advance_dialogue() -> void:
	if _is_typing:
		_finish_typing()
	elif _page_index + 1 < _pages.size():
		# A page turn is not a new line: no dialogue_advanced, no portrait rebuild, no re-read of the queue.
		_page_index += 1
		_begin_page(_pages[_page_index])
	else:
		_current_index += 1
		dialogue_advanced.emit()
		_show_current_line()

	if SoundManager:
		SoundManager.play_ui("menu_select")


func _finish_dialogue() -> void:
	_line_voice_sec = 0.0
	if SoundManager:
		SoundManager.stop_voiced_line(self)
	close_backlog()
	_dialogue_queue.clear()
	_current_index = 0
	# The backlog belongs to the conversation that is ending; the next one starts empty.
	_backlog.clear()
	if keep_visible_on_finish:
		# Leave the last line on screen for a choice menu sitting above it.
		keep_visible_on_finish = false
		_holding_last_line = true
		_thinking = false
		if _advance_hint and is_instance_valid(_advance_hint):
			_advance_hint.visible = false
		if _thinking_label and is_instance_valid(_thinking_label):
			_thinking_label.visible = false
		dialogue_finished.emit()
		return
	_holding_last_line = false
	_thinking = false
	visible = false
	# Pair with the duck-on from show_dialogue. Idempotent per cowir-music's API — safe to call even if we never ducked (autoload was absent, etc.).
	_duck_music_for_dialogue(false)
	dialogue_finished.emit()


## Forward-compat wrapper: guards on SoundManager autoload presence + method availability so test contexts without the autoload (and pre-fold builds without the API) are clean no-ops. cowir-music branch feature/cowardly-irregular-music @ 6833cc4a folds into v3.33.198.
func _duck_music_for_dialogue(active: bool) -> void:
	if SoundManager and SoundManager.has_method("duck_music_for_dialogue"):
		## `self` identifies this instance as the holder: OverworldNPC makes one per NPC and
		## CutsceneDirector makes another, and without it whichever finished first ended the other's duck.
		SoundManager.duck_music_for_dialogue(active, self)
		_ducked_music = active


func _process(delta: float) -> void:
	# Heartbeat while the box is up: the stale reaper drops a lock after 10s, and reading a line takes longer than that.
	if _conversation_blocks_field():
		_hold_field_lock()
	else:
		_drop_field_lock()
	if not visible or _dialogue_queue.is_empty() or is_thinking():
		_accept_hold = 0.0
		return
	if not Input.is_action_pressed("ui_accept"):
		_accept_hold = 0.0
		_ff_line_timer = 0.0
		return
	_accept_hold += delta
	if _accept_hold < FAST_FORWARD_HOLD_SEC:
		return
	if _is_typing:
		_finish_typing()
		_ff_line_timer = 0.0
		return
	_ff_line_timer += delta
	if _ff_line_timer >= FAST_FORWARD_LINE_SEC:
		_ff_line_timer = 0.0
		_advance_dialogue()


func _input(event: InputEvent) -> void:
	if not visible:
		return

	# The last line is being held for a choice menu: confirm and click belong
	# to that menu. Swallowing them here would make the choices un-selectable.
	if _holding_last_line and not is_thinking():
		return

	# One step per stick push: ui_up/ui_down share the left stick's Y axis and carry no echo flag, so
	# `not is_echo()` does not stop a ramp — one nudge opened the backlog and scrolled it five rows.
	var nav: String = MenuNav.step(event)

	# Wave C: while the LLM "thinking" indicator is active, swallow advance
	# input so the player can't blow past the empty box. This is the chokepoint
	# that pairs with set_thinking(true) elsewhere — DynamicConversation toggles
	# the flag, this guard enforces it. We still apply `not event.is_echo()` to
	# the ui_accept branch so OS key-repeat doesn't fire menu_select / sfx via
	# a chained handler — matches the post-2026-04-30 regression bar.
	if is_thinking():
		if event.is_action_pressed("ui_accept") and not event.is_echo():
			get_viewport().set_input_as_handled()
			return
		# Also swallow ui_cancel (B / Esc) so the player can't skip the queue
		# out from under an in-flight LLM response — the thinking guard must
		# block fast-exit just as it blocks advance.
		## Cancel is the player's way OUT while the box thinks, not a way to skip the reply: it
		## asks the owner to abort (which unfreezes and drops this lock) rather than advancing.
		if event.is_action_pressed("ui_cancel") and not event.is_echo():
			set_thinking(false)
			thinking_cancelled.emit()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			return
		# The backlog is readable while the LLM thinks — it shows only lines already delivered — but
		# nothing inside it may advance the queue, which the modal branch below already enforces.
		if nav == "ui_up":
			toggle_backlog()
			get_viewport().set_input_as_handled()
			return

	# The backlog is MODAL: while it is up, a press that would advance or skip the scene closes it
	# instead. Anything else would let a player advance a line they cannot see.
	if is_backlog_open():
		if nav == "ui_down":
			_scroll_backlog(40)
			get_viewport().set_input_as_handled()
			return
		if nav == "ui_up":
			_scroll_backlog(-40)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") \
				or (event is InputEventMouseButton and event.pressed):
			close_backlog()
			get_viewport().set_input_as_handled()
			return
		return

	# Re-read what already went past. ui_up is free in this box and derived in the hint, never a letter.
	if nav == "ui_up" and _backlog.size() >= 2:
		open_backlog()
		get_viewport().set_input_as_handled()
		return

	# Bug fix (2026-04-30): added `not event.is_echo()` so holding Enter
	# doesn't rapid-fire _advance_dialogue at echo rate (was burning past
	# multiple lines per held key, also spamming the menu_select cue).
	if event.is_action_pressed("ui_accept") and not event.is_echo():
		_advance_dialogue()
		get_viewport().set_input_as_handled()
		return

	# ui_cancel (B / Esc): skip the rest of the dialogue queue. For story
	# cutscenes CutsceneDirector renders a hold-B-to-skip pill — for plain
	# NPC dialogue (no Director) this is the only way to fast-exit.
	# Bug user-reported 2026-06-04: "can't skip Elder Theron dialogue."
	# (Guarded above while the LLM "thinking" indicator is active.)
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		_finish_dialogue()
		get_viewport().set_input_as_handled()
		return

	# Left-click to advance dialogue
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance_dialogue()
		get_viewport().set_input_as_handled()


## =====================
## PORTRAIT LOADING / GENERATION
## =====================

## Mapping from portrait type to sprite asset paths
const PORTRAIT_SPRITES = {
	"fighter": "res://assets/sprites/portraits/fighter.png",
	"hero": "res://assets/sprites/portraits/fighter.png",
	"mage": "res://assets/sprites/portraits/mage.png",
	"bard": "res://assets/sprites/portraits/bard.png",
	"cleric": "res://assets/sprites/portraits/cleric.png",
	"healer": "res://assets/sprites/portraits/cleric.png",
	"rogue": "res://assets/sprites/portraits/rogue.png",
	# NPC portraits cropped from sprite sheets (first frame, upper body)
	"elder": "res://assets/sprites/portraits/npcs/elder.png",
	"scholar": "res://assets/sprites/portraits/npcs/scholarly.png",  # the bust; npcs/scholar.png is a 192x166 standing figure
	"shopkeeper": "res://assets/sprites/portraits/npcs/shopkeeper.png",
	"brigadier": "res://assets/sprites/portraits/npcs/brigadier.png",
	"guard": "res://assets/sprites/portraits/npcs/guard.png",
	# Masterite portraits — 4 roles × 5 world variants (matches monsters.json ids). Paths point at cowir-sprites' artist-anchored PNGs; missing files fall through to the procedural mysterious draw via the masterite match arm.
	"masterite_warden_medieval": "res://assets/sprites/portraits/masterite_warden_medieval.png",
	"masterite_warden_steampunk": "res://assets/sprites/portraits/masterite_warden_steampunk.png",
	"masterite_warden_suburban": "res://assets/sprites/portraits/masterite_warden_suburban.png",
	"masterite_warden_industrial": "res://assets/sprites/portraits/masterite_warden_industrial.png",
	"masterite_warden_futuristic": "res://assets/sprites/portraits/masterite_warden_futuristic.png",
	"masterite_warden_abstract": "res://assets/sprites/portraits/masterite_warden_abstract.png",
	"masterite_tempo_medieval": "res://assets/sprites/portraits/masterite_tempo_medieval.png",
	"masterite_tempo_steampunk": "res://assets/sprites/portraits/masterite_tempo_steampunk.png",
	"masterite_tempo_suburban": "res://assets/sprites/portraits/masterite_tempo_suburban.png",
	"masterite_tempo_industrial": "res://assets/sprites/portraits/masterite_tempo_industrial.png",
	"masterite_tempo_futuristic": "res://assets/sprites/portraits/masterite_tempo_futuristic.png",
	"masterite_tempo_abstract": "res://assets/sprites/portraits/masterite_tempo_abstract.png",
	"masterite_arbiter_medieval": "res://assets/sprites/portraits/masterite_arbiter_medieval.png",
	"masterite_arbiter_steampunk": "res://assets/sprites/portraits/masterite_arbiter_steampunk.png",
	"masterite_arbiter_suburban": "res://assets/sprites/portraits/masterite_arbiter_suburban.png",
	"masterite_arbiter_industrial": "res://assets/sprites/portraits/masterite_arbiter_industrial.png",
	"masterite_arbiter_futuristic": "res://assets/sprites/portraits/masterite_arbiter_futuristic.png",
	"masterite_arbiter_abstract": "res://assets/sprites/portraits/masterite_arbiter_abstract.png",
	"masterite_curator_medieval": "res://assets/sprites/portraits/masterite_curator_medieval.png",
	"masterite_curator_steampunk": "res://assets/sprites/portraits/masterite_curator_steampunk.png",
	"masterite_curator_suburban": "res://assets/sprites/portraits/masterite_curator_suburban.png",
	"masterite_curator_industrial": "res://assets/sprites/portraits/masterite_curator_industrial.png",
	"masterite_curator_futuristic": "res://assets/sprites/portraits/masterite_curator_futuristic.png",
	"masterite_curator_abstract": "res://assets/sprites/portraits/masterite_curator_abstract.png",
	# Story-tier figures — major recurring speakers with >30 dialogue lines each. Root path per Masterite convention (PR #154). Interim: fall through to mysterious procedural via named-principal prefix arm.
	"calibrant": "res://assets/sprites/portraits/calibrant.png",
	"the_calibrant": "res://assets/sprites/portraits/calibrant.png",  # the monster id her boss intro asks by: one character, one face
	# Companion. His authored join/chat lines used portrait "goblin" (the regular
	# monster face). Every speaker alias points at the #505 dragon-goblin bust.
	"prince_snary": CompanionData.PORTRAIT,
	"snary": CompanionData.PORTRAIT,
	"cinderhorn": CompanionData.PORTRAIT,
	"orrery": "res://assets/sprites/portraits/orrery.png",
	"mordaine": "res://assets/sprites/portraits/npcs/chancellor_mordaine.png",  # was the Batch-A knight placeholder; her real face lived under the chancellor_ key only
	# Named W1 principals (currently appear in cutscenes) — cowir-sprites Batch B target.
	"theron": "res://assets/sprites/portraits/npcs/theron.png",
	"milo": "res://assets/sprites/portraits/npcs/milo.png",
	"bram": "res://assets/sprites/portraits/npcs/bram.png",
	"marta": "res://assets/sprites/portraits/npcs/marta.png",
	"phil": "res://assets/sprites/portraits/npcs/phil.png",
	"sprocket": "res://assets/sprites/portraits/npcs/sprocket.png",
	"herta": "res://assets/sprites/portraits/npcs/herta.png",
	"anya": "res://assets/sprites/portraits/npcs/anya.png",
	# Named W1 (pre-registered for cowir-story's imminent post-cave lines — Boris/Pip/Flora already promoted with dialogue on main).
	"boris": "res://assets/sprites/portraits/npcs/boris.png",
	"pip": "res://assets/sprites/portraits/npcs/pip.png",
	"flora": "res://assets/sprites/portraits/npcs/flora.png",
	"greta": "res://assets/sprites/portraits/npcs/greta.png",
	"aldwick": "res://assets/sprites/portraits/npcs/aldwick.png",
	"rowan": "res://assets/sprites/portraits/npcs/rowan.png",
	"cluck": "res://assets/sprites/portraits/npcs/cluck.png",
	# Bard spotlight-duel opponent. His lines carried portrait "villager", so the aristocrat who interrogates you rendered as a generic townsperson.
	"courtier": "res://assets/sprites/portraits/npcs/courtier.png",
	# W1 bosses.
	"boss_rat_king": "res://assets/sprites/portraits/npcs/boss_rat_king.png",
	# The MONSTER ids their boss intros ask by: each speaks in a cutscene straight before the fight, with this same face.
	"cave_rat_king": "res://assets/sprites/portraits/npcs/boss_rat_king.png",
	"bard_hostile_courtier": "res://assets/sprites/portraits/npcs/courtier.png",
	# Pre-registered pending art (same pattern as the masterite variants). NOT on disk — assets/sprites/npcs/dr_temporal/ is his OVERWORLD sheet dir, not a portrait; PR #155 registered this claiming otherwise. Renders the mysterious procedural until a real bust lands here.
	"dr_temporal": "res://assets/sprites/portraits/npcs/dr_temporal.png",
	# Generic archetype pool — the ARCHETYPE values OverworldNPC._portrait_key() resolves, NOT npc_type (struktured 2026-07-31: npc_type meant phil.png never rendered). Aliased to closest existing procedural via the archetype prefix arm; cowir-sprites replaces individually as art lands.
	"farmer": "res://assets/sprites/portraits/npcs/farmer.png",
	"traveler": "res://assets/sprites/portraits/npcs/traveler.png",
	"child": "res://assets/sprites/portraits/npcs/child.png",
	"blacksmith": "res://assets/sprites/portraits/npcs/blacksmith.png",
	"bartender": "res://assets/sprites/portraits/npcs/bartender.png",
	"maid": "res://assets/sprites/portraits/npcs/maid.png",
	"dancer": "res://assets/sprites/portraits/npcs/dancer.png",
	"adventurer": "res://assets/sprites/portraits/npcs/adventurer.png",
	"apprentice": "res://assets/sprites/portraits/npcs/apprentice.png",
	"herbalist": "res://assets/sprites/portraits/npcs/herbalist.png",
	"hooded_mage": "res://assets/sprites/portraits/npcs/hooded_mage.png",
	"knight": "res://assets/sprites/portraits/npcs/knight.png",
	"nervous": "res://assets/sprites/portraits/npcs/nervous.png",
	"pilgrim": "res://assets/sprites/portraits/npcs/pilgrim.png",
	"scholarly": "res://assets/sprites/portraits/npcs/scholarly.png",
	"soldier": "res://assets/sprites/portraits/npcs/soldier.png",
	# Gendered generics from cowir-sprites' Batch C. Shipped 256x256 and sat with ZERO consumers — the generic `villager`/`elder` keys keep their current look so scenes struktured has played don't change; these are addressable when an author wants a specific one.
	"villager_m": "res://assets/sprites/portraits/npcs/villager_m.png",
	"villager_f": "res://assets/sprites/portraits/npcs/villager_f.png",
	"elder_f": "res://assets/sprites/portraits/npcs/elder_f.png",
	# struktured 2026-07-31 ("phil the lost: no portrait … MAKE PORTRAITS FOR ALL SPRITES").
	# `villager` is the npc_type of 55 placed NPCs and had no art — Phil, Young Pip, Milo,
	# Flora, Sprocket and 50 more all rendered the generic shopkeeper procedural.
	"villager": "res://assets/sprites/portraits/npcs/villager.png",
	# Harmonia's four pictured keepers, so the NPC behind the counter speaks with the face the wares screen shows (ShopScene.PICTURED_KEEPERS).
	"keeper_willow": "res://assets/sprites/portraits/keepers/willow.png",
	"keeper_mortimer": "res://assets/sprites/portraits/keepers/mortimer.png",
	"keeper_lenora": "res://assets/sprites/portraits/keepers/lenora.png",
	"keeper_brutus": "res://assets/sprites/portraits/keepers/brutus.png",
	# The artist's own villagers: busts cut from HIS walk frames (tools/derive_walker_portrait.py), not the generic generated face.
	"rotha": "res://assets/sprites/portraits/npcs/rotha.png",
	"roy": "res://assets/sprites/portraits/npcs/roy.png",
	"kid_acrees": "res://assets/sprites/portraits/npcs/kid_acrees.png",
	"granny_kaya": "res://assets/sprites/portraits/npcs/granny_kaya.png",
	"bill": "res://assets/sprites/portraits/npcs/bill.png",
	"village_knight": "res://assets/sprites/portraits/npcs/village_knight.png",
	"mysterious": "res://assets/sprites/portraits/npcs/mysterious.png",
	# Name-hash pair targets — OverworldNPC picks these for villager/elder npc_types.
	"young_man": "res://assets/sprites/portraits/npcs/young_man.png",
	# The Race Condition walks as two young men (one sheet drawn twice); either one speaks with this face.
	"race_condition": "res://assets/sprites/portraits/npcs/young_man.png",
	"young_woman": "res://assets/sprites/portraits/npcs/young_woman.png",
	"old_man": "res://assets/sprites/portraits/npcs/old_man.png",
	"old_woman": "res://assets/sprites/portraits/npcs/old_woman.png",
	# Archetype sheets that existed with no matching portrait.
	"merchant": "res://assets/sprites/portraits/npcs/merchant.png",
	"innkeeper": "res://assets/sprites/portraits/npcs/innkeeper.png",
	"fisherman": "res://assets/sprites/portraits/npcs/fisherman.png",
	"monk": "res://assets/sprites/portraits/npcs/monk.png",
	"priestess": "res://assets/sprites/portraits/npcs/priestess.png",
	"noble": "res://assets/sprites/portraits/npcs/noble.png",
	"noblewoman": "res://assets/sprites/portraits/npcs/noblewoman.png",
	"king": "res://assets/sprites/portraits/npcs/king.png",
	"queen": "res://assets/sprites/portraits/npcs/queen.png",
	# Named W1 principals reached via OverworldNPC.sprite_archetype.
	"elder_theron": "res://assets/sprites/portraits/npcs/theron.png",  # one face per NPC: Batch B was built for Theron by name, the archetype face was generic
	"scholar_milo": "res://assets/sprites/portraits/npcs/milo.png",  # one face per NPC: Batch B was built for Milo by name, the archetype face was generic
	"chancellor_mordaine": "res://assets/sprites/portraits/npcs/chancellor_mordaine.png",
	# Advanced + meta jobs. The 5 meta jobs have no idle.png, so the job-sheet
	# bust rung cannot fire for them and this is their only portrait source.
	"guardian": "res://assets/sprites/portraits/guardian.png",
	"ninja": "res://assets/sprites/portraits/ninja.png",
	"summoner": "res://assets/sprites/portraits/summoner.png",
	"speculator": "res://assets/sprites/portraits/speculator.png",
	"scriptweaver": "res://assets/sprites/portraits/scriptweaver.png",
	"time_mage": "res://assets/sprites/portraits/time_mage.png",
	"necromancer": "res://assets/sprites/portraits/necromancer.png",
	"bossbinder": "res://assets/sprites/portraits/bossbinder.png",
	"skiptrotter": "res://assets/sprites/portraits/skiptrotter.png",
	## Non-human named NPCs. Both were _create_npc(..., "villager") with no archetype, so
	## a fairy and a ghost both resolved to the young_man/young_woman name-hash pair.
	"fairy": "res://assets/sprites/portraits/npcs/fairy.png",
	"ghost": "res://assets/sprites/portraits/npcs/ghost.png",
	## W4 tunnels quest giver: a relay box with wind-up rats, so no drawn human face (cut from its own sheet).
	"rat_patrol_junction": "res://assets/sprites/portraits/npcs/rat_patrol_junction.png",
}

## Named-principal + archetype → existing procedural fallback. Any key here without a PNG on disk renders via the mapped procedural until cowir-sprites' art lands (matches the pre-fix visual so nothing regresses on interim frames).
const PORTRAIT_PROCEDURAL_FALLBACK := {
	# Story tier
	"calibrant": "mysterious", "orrery": "mysterious", "mordaine": "mysterious",
	# Named W1 (shared identity anchor with their overworld archetype)
	"theron": "elder", "milo": "scholar", "bram": "shopkeeper", "marta": "shopkeeper",
	"phil": "mysterious", "sprocket": "scholar", "herta": "elder", "anya": "elder",
	"boris": "guard", "pip": "villager", "flora": "villager", "greta": "elder",
	"aldwick": "shopkeeper", "rowan": "mysterious", "cluck": "villager",
	"dr_temporal": "mysterious",
	# Bosses
	"boss_rat_king": "goblin",
	# Generic archetype pool — closest procedural per role tone
	"farmer": "shopkeeper", "traveler": "mysterious", "child": "villager",
	"blacksmith": "shopkeeper", "bartender": "shopkeeper", "maid": "villager",
	"dancer": "villager", "adventurer": "guard", "apprentice": "scholar",
	"herbalist": "scholar", "hooded_mage": "mysterious", "knight": "guard",
	"nervous": "villager", "pilgrim": "elder", "scholarly": "scholar", "soldier": "guard",
	"villager_m": "villager", "villager_f": "villager", "elder_f": "elder",
}

## Cache loaded portrait textures to avoid repeated disk reads
var _portrait_cache: Dictionary = {}


## True when this speaker is Prince Snary, including retired working names.
static func is_snary_speaker(speaker: String) -> bool:
	var k := speaker.strip_edges().to_lower().replace(" ", "_")
	return (
		k == CompanionData.ID
		or k == CompanionData.DISPLAY_NAME.to_lower()
		or k == CompanionData.SELF_NAME.to_lower().replace(" ", "_")
		or k == "cinderhorn"
	)


## The portrait key a dialogue line should load. Prince Snary's speaker tag
## always wins, including when an authored line still asks for "goblin"
## (the regular monster face, not his dragon-goblin bust). An authored expression suffix is kept.
static func resolve_portrait_type(speaker: String, portrait_type: String, theme_name: String = "") -> String:
	var raw := portrait_type.strip_edges()
	if is_snary_speaker(speaker):
		for expr in EXPRESSION_TINTS.keys():
			if raw.ends_with("_" + expr):
				return CompanionData.ID + "_" + expr  # his face, the line's authored mood
		return CompanionData.ID
	if raw != "":
		return raw
	return theme_name


## The face this dialogue would show for `portrait_type`, for other screens that must show the same one.
func portrait_texture(portrait_type: String) -> Texture2D:
	return _create_portrait(portrait_type)


## A monster's face: its registered portrait, else the bust from its own battle sheet. Never the job or mood rungs —
## `bard_hostile_courtier` is a monster, and the mood rung would read it as the Bard.
func monster_art(monster_id: String) -> Texture2D:
	var path := str(PORTRAIT_SPRITES.get(monster_id, ""))
	if path != "" and ResourceLoader.exists(path):
		return load(path)
	return _create_bust_from_monster_sheet(monster_id)


## Art only: null where the resolver would fall back to a drawn face — for a speaker who must never wear a generic one.
func portrait_art(portrait_type: String) -> Texture2D:
	var tex := _create_portrait(portrait_type)
	return null if tex == null or tex is ImageTexture else tex


## The world the speakers' faces come from: the loader's own answer, unless the scene says its people belong to another.
func current_world_suffix() -> String:
	return HybridSpriteLoader.current_world_suffix() if people_of_world < 1 else HybridSpriteLoader.world_suffix(people_of_world)


func _create_portrait(portrait_type: String) -> Texture2D:
	# Try loading artist sprite portrait first (hand-crafted bust art)
	var sprite_path = PORTRAIT_SPRITES.get(portrait_type, "")
	if sprite_path != "":
		# Must stay ABOVE the base load below, or that rung returns first and this never runs
		var _pw := current_world_suffix()
		if _pw != "" and _pw != "medieval":
			var variant: String = sprite_path.get_basename() + "_" + _pw + ".png"
			if _portrait_cache.has(variant):
				return _portrait_cache[variant]
			if ResourceLoader.exists(variant):
				var vtex = load(variant)
				if vtex:
					_portrait_cache[variant] = vtex
					return vtex
		if _portrait_cache.has(sprite_path):
			return _portrait_cache[sprite_path]
		if ResourceLoader.exists(sprite_path):
			var tex = load(sprite_path)
			if tex:
				_portrait_cache[sprite_path] = tex
				return tex

	# Second: auto-cropped bust from the job's idle sprite sheet.
	# Covers advanced + meta jobs (guardian, ninja, summoner, speculator,
	# scriptweaver, time_mage, necromancer, bossbinder, skiptrotter) and
	# any named speaker that matches a job id, without requiring hand-drawn
	# portrait art first.
	var bust = _create_bust_from_job_sheet(portrait_type)
	if bust != null:
		return bust

	# EXPRESSION SUFFIX. 2026-09-12: seven lines across five scenes name a party member
	# with a mood — "bard_happy", "cleric_sad", "fighter_determined" — and none of those
	# ids is in PORTRAIT_SPRITES or a job folder, so both rungs above miss and the speaker
	# got a PROCEDURAL face. The Bard's first line of the game ("What a tale this shall
	# be!", world1_prologue) and her last (world6_ending) were both drawn that way.
	# A mood is a variant of a character, not a different character, so fall back to the
	# id before the first underscore and let rung 1 answer for it — which also picks up
	# the world-suffix variant, so an expression line keeps its world costume.
	# Recursion is bounded: the base of a base is itself, so this fires at most once.
	# Deliberately NOT a hand-list of moods; a new expression costs nothing.
	var base_id: String = portrait_type.get_slice("_", 0)
	if base_id != "" and base_id != portrait_type and PORTRAIT_SPRITES.has(base_id):
		var base_tex := _create_portrait(base_id)
		if base_tex != null:
			return base_tex

	# LAST rung before a drawn face: a bust from the speaker's MONSTER sheet. Measured 2026-09-16:
	# 13 speaking ids (the goblin and 12 masterite world-variants) have art on disk that no rung
	# above looked at — the job rung reads assets/sprites/jobs only — so 396 authored lines drew a
	# PROCEDURAL face for characters the game already has art for, while the SAME masterite in
	# another world showed its portrait.
	var monster_bust = _create_bust_from_monster_sheet(portrait_type)
	if monster_bust != null:
		return monster_bust

	# Fallback to procedural portrait generation
	var size = int(PORTRAIT_SIZE - 8)
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	# Named-principal + archetype pool alias: any key in PORTRAIT_PROCEDURAL_FALLBACK renders via the mapped existing procedural until cowir-sprites' art lands. Keeps 200+ named-speaker dialogue lines rendering intentionally instead of grey narrator blur.
	var draw_type: String = str(PORTRAIT_PROCEDURAL_FALLBACK.get(portrait_type, portrait_type))

	match draw_type:
		"hero", "fighter":
			_draw_fighter_portrait(img, size)
		"cleric", "healer":
			_draw_cleric_portrait(img, size)
		"rogue":
			_draw_rogue_portrait(img, size)
		"mage":
			_draw_mage_portrait(img, size)
		"bard":
			_draw_bard_portrait(img, size)
		"elder":
			_draw_elder_portrait(img, size)
		"scholar":
			_draw_scholar_portrait(img, size)
		"shopkeeper", "merchant", "villager":
			# Villager reuses the shopkeeper procedural (generic townsfolk face); the villager THEME registered in PR #146 already differentiates it visually via the tan border/box — the portrait fallback was still a grey narrator blur before this arm.
			_draw_shopkeeper_portrait(img, size)
		"guard", "brigadier":
			_draw_elder_portrait(img, size)
		"goblin":
			_draw_goblin_portrait(img, size)
		"mysterious":
			_draw_mysterious_portrait(img, size)
		"system":
			_draw_system_portrait(img, size)
		"narrator":
			_draw_narrator_portrait(img, size)
		_:
			# Masterite portraits: 12 of 24 keys have art — every masterite a dungeon actually spawns, plus medieval x4. The other 12 land here as the mysterious bust and belong to cutscenes with no dispatcher; listed in test_portrait_identity_class_regression.KNOWN_MISSING_PORTRAITS.
			if portrait_type.begins_with("masterite_"):
				_draw_mysterious_portrait(img, size)
			else:
				_draw_narrator_portrait(img, size)

	return ImageTexture.create_from_image(img)


## Bust-crop helper: loads <job>/idle.png and crops the top ~55% of the
## first frame so we get a head-and-shoulders shot sized for the
## TextureRect's STRETCH_KEEP_ASPECT_CENTERED stretch mode. Returns null
## when the job has no idle sheet (caller then falls back to procedural).
const BUST_CROP_RATIO: float = 0.55

## A theme's `portrait_bg` is a MOOD choice, and dark art on it has nothing to read against.
## Measured 2026-09-16 at the rendered 72px cell — mean luminance of the opaque pixels, and mean
## |ΔL| against the narrator ground (0.05,0.05,0.08), which is the one most lines use:
##   warden bust 0.159 / 0.108   ·   mage PNG 0.203 / 0.154   ·   rogue PNG 0.199 / 0.147
##   cleric PNG  0.728 / 0.676   ·   elder PNG 0.533 / 0.481
## The darkest three are one sheet bust and TWO HAND-DRAWN portraits, so this is not a bust problem
## and not a crop problem (cowir-sprites measured three tighter crops, all worse on the sheet that
## prompted it).
##
## ⛔ NOT A THRESHOLD. A "lift anything below 0.35" rule moved 29 of the authored portraits and made
## `phil` WORSE — his art sits at 0.33, so the lifted ground is the colour he already is. The ground
## is CHOSEN instead: whichever of the two reads better for this art, so the theme keeps every frame
## it already served and can never lose one.
const PORTRAIT_LIFTED_BG: Color = Color(0.32, 0.33, 0.38)
## Mean luminance per portrait texture, so the 72px scan runs once per speaker rather than per line.
static var _portrait_lum_cache: Dictionary = {}

func _create_bust_from_job_sheet(job_id: String) -> Texture2D:
	if job_id.is_empty():
		return null
	# Suffix in the cache key, or a world transition serves the previous world's face forever.
	var _bust_w := current_world_suffix()
	var cache_key := "bust:%s:%s" % [job_id, _bust_w]
	if _portrait_cache.has(cache_key):
		return _portrait_cache[cache_key]

	var sheet_path := HybridSpriteLoader.job_asset_path(job_id, "idle", _bust_w)
	if not ResourceLoader.exists(sheet_path):
		_portrait_cache[cache_key] = null
		return null

	var sheet := load(sheet_path) as Texture2D
	if sheet == null:
		_portrait_cache[cache_key] = null
		return null

	# Frames are square in the canonical layout; use the sheet height as
	# the frame dimension. First frame lives at x=0, y=0.
	var size: Vector2 = sheet.get_size()
	var frame: int = int(size.y)
	if frame <= 0:
		return null

	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(HybridSpriteLoader.bust_region(sheet_path, frame, BUST_CROP_RATIO))
	_portrait_cache[cache_key] = atlas
	return atlas


## Bust cropped from a monster sheet's idle frame. Same crop rule as the job rung — one owner,
## `HybridSpriteLoader.bust_region` (cowir-sprites' path-side helper), no second scan.
func _create_bust_from_monster_sheet(monster_id: String) -> Texture2D:
	if monster_id.is_empty():
		return null
	var suffix := current_world_suffix()
	var cache_key := "mbust:%s:%s" % [monster_id, suffix]
	if _portrait_cache.has(cache_key):
		return _portrait_cache[cache_key]
	# Per-world variant first, same convention as the battle sheet lookup (`slime_suburban`).
	var frame_tex: AtlasTexture = null
	if suffix != "" and suffix != "medieval":
		frame_tex = HybridSpriteLoader.monster_frame_texture("%s_%s" % [monster_id, suffix], "idle")
	if frame_tex == null:
		frame_tex = HybridSpriteLoader.monster_frame_texture(monster_id, "idle")
	if frame_tex == null or frame_tex.atlas == null:
		_portrait_cache[cache_key] = null
		return null
	var sheet_path: String = frame_tex.atlas.resource_path
	var frame: int = int(frame_tex.region.size.y)
	if sheet_path.is_empty() or frame <= 0:
		_portrait_cache[cache_key] = null
		return null
	var box := HybridSpriteLoader.bust_region(sheet_path, frame, BUST_CROP_RATIO)
	var atlas := AtlasTexture.new()
	atlas.atlas = frame_tex.atlas
	# bust_region measures the frame the idle starts on (figure_rect reads it); offset into that same frame.
	atlas.region = Rect2(frame_tex.region.position + Vector2(box.position), Vector2(box.size))
	_portrait_cache[cache_key] = atlas
	return atlas


## Mean luminance of a portrait's opaque pixels at the size it is RENDERED, not at source size — a
## 256px crop and a 72px cell resample differently, which is why "sparse at source" did not predict
## what the box looks like.
static func portrait_mean_luminance(tex: Texture2D) -> float:
	if tex == null:
		return 1.0
	var key: int = tex.get_instance_id()
	if _portrait_lum_cache.has(key):
		return _portrait_lum_cache[key]
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		_portrait_lum_cache[key] = 1.0
		return 1.0
	var cell := img.duplicate()
	cell.convert(Image.FORMAT_RGBA8)
	cell.resize(PORTRAIT_SIZE - 8, PORTRAIT_SIZE - 8, Image.INTERPOLATE_NEAREST)
	var opaque: int = 0
	var total: float = 0.0
	for y in cell.get_height():
		for x in cell.get_width():
			var c: Color = cell.get_pixel(x, y)
			if c.a < 0.5:
				continue
			opaque += 1
			total += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	# No opaque pixels at all: nothing to read either way, so keep the theme's mood.
	var mean: float = (total / float(opaque)) if opaque > 0 else 1.0
	_portrait_lum_cache[key] = mean
	return mean


## The better of two grounds for THIS art, by mean |ΔL|. Monotone by construction: the theme's colour
## is only replaced when the replacement reads better, so no frame this already served gets worse.
static func portrait_ground(tex: Texture2D, theme_bg: Color) -> Color:
	if tex == null:
		return theme_bg
	var art: float = portrait_mean_luminance(tex)
	var themed: float = absf(art - _luminance_of(theme_bg))
	var lifted: float = absf(art - _luminance_of(PORTRAIT_LIFTED_BG))
	return PORTRAIT_LIFTED_BG if lifted > themed else theme_bg


static func _luminance_of(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


func _draw_fighter_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var skin = Color(0.95, 0.8, 0.7)
	var hair = Color(0.4, 0.3, 0.2)
	var eyes = Color(0.2, 0.4, 0.7)

	# Hair
	for y in range(size / 5, size / 2):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 3
			var dx = x - cx
			if dx * dx / 200.0 + dy * dy / 100.0 < 1.0:
				img.set_pixel(x, y, hair)

	# Face
	for y in range(size / 3, size * 4 / 5):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 2 - 5
			var dx = x - cx
			if dx * dx / 180.0 + dy * dy / 200.0 < 1.0:
				img.set_pixel(x, y, skin)

	# Eyes
	img.set_pixel(cx - 8, cy, eyes)
	img.set_pixel(cx - 7, cy, eyes)
	img.set_pixel(cx + 7, cy, eyes)
	img.set_pixel(cx + 8, cy, eyes)

	# Mouth
	for x in range(-5, 6):
		img.set_pixel(cx + x, cy + 12, Color(0.7, 0.4, 0.4))


func _draw_cleric_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var skin = Color(0.95, 0.85, 0.8)
	var hair = Color(0.9, 0.85, 0.7)
	var eyes = Color(0.4, 0.7, 0.5)
	var hood = Color(1.0, 0.95, 0.95)

	for y in range(size / 6, size * 2 / 3):
		for x in range(size / 5, size * 4 / 5):
			var dy = y - size / 3
			var dx = x - cx
			if dx * dx / 250.0 + dy * dy / 180.0 < 1.0:
				img.set_pixel(x, y, hood)

	for y in range(size / 3, size * 3 / 4):
		for x in range(size / 3, size * 2 / 3):
			var dy = y - size / 2
			var dx = x - cx
			if dx * dx / 120.0 + dy * dy / 150.0 < 1.0:
				img.set_pixel(x, y, skin)

	img.set_pixel(cx - 6, cy - 2, eyes)
	img.set_pixel(cx + 6, cy - 2, eyes)

	for x in range(-4, 5):
		img.set_pixel(cx + x, cy + 8, Color(0.8, 0.5, 0.5))


func _draw_rogue_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var skin = Color(0.85, 0.75, 0.65)
	var hair = Color(0.15, 0.1, 0.1)
	var eyes = Color(0.3, 0.25, 0.2)
	var bandana = Color(0.4, 0.3, 0.5)

	for y in range(size / 5, size / 3):
		for x in range(size / 5, size * 4 / 5):
			img.set_pixel(x, y, bandana)

	for y in range(size / 4, size / 2):
		for x in range(size / 5, size / 3):
			img.set_pixel(x, y, hair)

	for y in range(size / 3, size * 3 / 4):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 2
			var dx = x - cx
			if dx * dx / 180.0 + dy * dy / 180.0 < 1.0:
				img.set_pixel(x, y, skin)

	for x in range(-3, 0):
		img.set_pixel(cx - 7 + x, cy, eyes)
		img.set_pixel(cx + 7 + x, cy, eyes)

	for x in range(0, 6):
		img.set_pixel(cx + x, cy + 10 - x / 3, Color(0.6, 0.4, 0.4))


func _draw_mage_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var hat = Color(0.1, 0.05, 0.2)
	var eyes = Color(1.0, 0.9, 0.3)

	for y in range(0, size * 2 / 3):
		var hat_width = (size * 2 / 3 - y) / 3 + 5
		for x in range(cx - hat_width, cx + hat_width):
			if x >= 0 and x < size:
				img.set_pixel(x, y, hat)

	for x in range(size / 5, size * 4 / 5):
		for y in range(size / 2 - 5, size / 2):
			img.set_pixel(x, y, hat)

	for y in range(size / 2, size * 4 / 5):
		for x in range(size / 3, size * 2 / 3):
			img.set_pixel(x, y, Color(0.05, 0.02, 0.08))

	for dx in range(-2, 3):
		img.set_pixel(cx - 8 + dx, cy + 5, eyes)
		img.set_pixel(cx + 8 + dx, cy + 5, eyes)


func _draw_bard_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var skin = Color(0.9, 0.78, 0.68)
	var hair = Color(0.6, 0.35, 0.15)
	var eyes = Color(0.35, 0.55, 0.3)
	var hat = Color(0.5, 0.2, 0.2)
	var feather = Color(0.9, 0.3, 0.2)

	# Feathered cap (tilted beret)
	for y in range(size / 6, size / 2 - 5):
		for x in range(size / 5, size * 3 / 4):
			var dy = y - size / 3
			var dx = x - cx + 5
			if dx * dx / 200.0 + dy * dy / 80.0 < 1.0:
				img.set_pixel(x, y, hat)

	# Feather
	for i in range(15):
		var fx = cx + 10 + i
		var fy = size / 5 - i / 2
		if fx >= 0 and fx < size and fy >= 0 and fy < size:
			img.set_pixel(fx, fy, feather)
			if fy + 1 < size:
				img.set_pixel(fx, fy + 1, feather)

	# Hair
	for y in range(size / 3, size * 2 / 3):
		for x in range(size / 4, size / 3):
			img.set_pixel(x, y, hair)
		for x in range(size * 2 / 3, size * 3 / 4):
			img.set_pixel(x, y, hair)

	# Face
	for y in range(size / 3, size * 3 / 4):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 2
			var dx = x - cx
			if dx * dx / 170.0 + dy * dy / 180.0 < 1.0:
				img.set_pixel(x, y, skin)

	# Bright eyes
	img.set_pixel(cx - 7, cy - 2, eyes)
	img.set_pixel(cx - 6, cy - 2, eyes)
	img.set_pixel(cx + 6, cy - 2, eyes)
	img.set_pixel(cx + 7, cy - 2, eyes)

	# Cheerful smile
	for x in range(-6, 7):
		var smile_y = cy + 8 + abs(x) / 3
		if smile_y < size:
			img.set_pixel(cx + x, smile_y, Color(0.75, 0.45, 0.45))


func _draw_elder_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var skin = Color(0.85, 0.72, 0.62)
	var hair = Color(0.75, 0.73, 0.7)
	var eyes = Color(0.4, 0.35, 0.3)
	var robe = Color(0.35, 0.25, 0.15)

	# White/gray hair
	for y in range(size / 5, size / 2):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 3
			var dx = x - cx
			if dx * dx / 200.0 + dy * dy / 120.0 < 1.0:
				img.set_pixel(x, y, hair)

	# Face (wrinkled)
	for y in range(size / 3, size * 4 / 5):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 2 - 5
			var dx = x - cx
			if dx * dx / 180.0 + dy * dy / 200.0 < 1.0:
				img.set_pixel(x, y, skin)

	# Wrinkle lines
	for x in range(-3, 4):
		img.set_pixel(cx + x - 8, cy - 5, skin.darkened(0.15))
		img.set_pixel(cx + x + 8, cy - 5, skin.darkened(0.15))

	# Tired but wise eyes
	img.set_pixel(cx - 8, cy, eyes)
	img.set_pixel(cx - 7, cy, eyes)
	img.set_pixel(cx + 7, cy, eyes)
	img.set_pixel(cx + 8, cy, eyes)

	# Slight frown
	for x in range(-4, 5):
		img.set_pixel(cx + x, cy + 12, Color(0.6, 0.4, 0.4))

	# Robe collar hint
	for y in range(size * 3 / 4, size * 4 / 5):
		for x in range(size / 3, size * 2 / 3):
			img.set_pixel(x, y, robe)


func _draw_scholar_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var skin = Color(0.88, 0.78, 0.68)
	var hair = Color(0.3, 0.25, 0.2)
	var eyes = Color(0.3, 0.5, 0.6)
	var glasses = Color(0.6, 0.65, 0.7)

	# Messy hair
	for y in range(size / 5, size / 2):
		for x in range(size / 4 - 3, size * 3 / 4 + 3):
			var dy = y - size / 3
			var dx = x - cx
			if dx * dx / 220.0 + dy * dy / 110.0 < 1.0:
				img.set_pixel(x, y, hair)

	# Face
	for y in range(size / 3, size * 4 / 5):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 2 - 5
			var dx = x - cx
			if dx * dx / 170.0 + dy * dy / 200.0 < 1.0:
				img.set_pixel(x, y, skin)

	# Glasses frames
	for dx in range(-3, 4):
		img.set_pixel(cx - 8 + dx, cy - 4, glasses)
		img.set_pixel(cx - 8 + dx, cy + 2, glasses)
		img.set_pixel(cx + 8 + dx, cy - 4, glasses)
		img.set_pixel(cx + 8 + dx, cy + 2, glasses)
	# Bridge
	for x in range(cx - 4, cx + 5):
		img.set_pixel(x, cy - 2, glasses)

	# Eyes behind glasses
	img.set_pixel(cx - 8, cy - 1, eyes)
	img.set_pixel(cx + 8, cy - 1, eyes)

	# Excited open mouth
	for x in range(-3, 4):
		img.set_pixel(cx + x, cy + 10, Color(0.6, 0.35, 0.35))
		img.set_pixel(cx + x, cy + 12, Color(0.6, 0.35, 0.35))


func _draw_shopkeeper_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var skin = Color(0.9, 0.75, 0.65)
	var hair = Color(0.35, 0.25, 0.15)
	var eyes = Color(0.35, 0.3, 0.25)
	var apron = Color(0.6, 0.5, 0.35)

	# Hair
	for y in range(size / 5, size / 2):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 3
			var dx = x - cx
			if dx * dx / 200.0 + dy * dy / 100.0 < 1.0:
				img.set_pixel(x, y, hair)

	# Face
	for y in range(size / 3, size * 4 / 5):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 2 - 5
			var dx = x - cx
			if dx * dx / 190.0 + dy * dy / 200.0 < 1.0:
				img.set_pixel(x, y, skin)

	# Eyes (skeptical)
	img.set_pixel(cx - 8, cy, eyes)
	img.set_pixel(cx - 7, cy, eyes)
	img.set_pixel(cx + 7, cy, eyes)
	img.set_pixel(cx + 8, cy, eyes)
	# Raised eyebrow
	for x in range(-3, 4):
		img.set_pixel(cx + 6 + x, cy - 5, hair)

	# Smirk
	for x in range(-2, 5):
		img.set_pixel(cx + x, cy + 11 - x / 4, Color(0.6, 0.4, 0.4))

	# Apron hint
	for y in range(size * 3 / 4, size * 4 / 5):
		for x in range(size / 3, size * 2 / 3):
			img.set_pixel(x, y, apron)


func _draw_goblin_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var skin = Color(0.4, 0.55, 0.3)
	var eyes = Color(0.9, 0.8, 0.2)
	var ears = Color(0.35, 0.48, 0.25)

	# Pointy ears
	for i in range(12):
		var lx = size / 5 - i
		var rx = size * 4 / 5 + i
		var ey = size / 3 + i / 2
		if lx >= 0 and lx < size and ey >= 0 and ey < size:
			img.set_pixel(lx, ey, ears)
			img.set_pixel(lx, ey + 1, ears)
		if rx >= 0 and rx < size and ey >= 0 and ey < size:
			img.set_pixel(rx, ey, ears)
			img.set_pixel(rx, ey + 1, ears)

	# Round face
	for y in range(size / 4, size * 3 / 4):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - cy
			var dx = x - cx
			if dx * dx / 180.0 + dy * dy / 180.0 < 1.0:
				img.set_pixel(x, y, skin)

	# Big yellow eyes
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if dx * dx + dy * dy <= 4:
				img.set_pixel(cx - 10 + dx, cy - 3 + dy, eyes)
				img.set_pixel(cx + 10 + dx, cy - 3 + dy, eyes)
	# Pupils
	img.set_pixel(cx - 10, cy - 3, Color(0.1, 0.1, 0.1))
	img.set_pixel(cx + 10, cy - 3, Color(0.1, 0.1, 0.1))

	# Big grin
	for x in range(-8, 9):
		var gy = cy + 8 + abs(x) / 2
		if gy < size:
			img.set_pixel(cx + x, gy, Color(0.3, 0.1, 0.1))


func _draw_mysterious_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var cloak = Color(0.15, 0.1, 0.2)
	var eyes = Color(0.7, 0.5, 0.9)

	# Hood/cloak
	for y in range(size / 6, size * 5 / 6):
		for x in range(size / 5, size * 4 / 5):
			var dy = y - size / 3
			var dx = x - cx
			if dx * dx / 250.0 + dy * dy / 300.0 < 1.0:
				img.set_pixel(x, y, cloak)

	# Shadowed face
	for y in range(size / 3, size * 2 / 3):
		for x in range(size / 3, size * 2 / 3):
			var dy = y - cy
			var dx = x - cx
			if dx * dx / 120.0 + dy * dy / 120.0 < 1.0:
				img.set_pixel(x, y, cloak.lightened(0.05))

	# Glowing eyes
	for dx in range(-2, 3):
		img.set_pixel(cx - 8 + dx, cy - 2, eyes)
		img.set_pixel(cx + 8 + dx, cy - 2, eyes)


func _draw_system_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var green = Color(0.0, 0.8, 0.4)
	var dark_green = Color(0.0, 0.4, 0.2)

	# Terminal cursor block
	for y in range(cy - 10, cy + 10):
		for x in range(cx - 6, cx + 7):
			img.set_pixel(x, y, green)

	# Blinking underscore
	for x in range(cx - 8, cx + 9):
		img.set_pixel(x, cy + 12, green)
		img.set_pixel(x, cy + 13, green)

	# Bracket frame
	for y in range(cy - 15, cy + 16):
		img.set_pixel(cx - 15, y, dark_green)
		img.set_pixel(cx - 14, y, dark_green)
		img.set_pixel(cx + 14, y, dark_green)
		img.set_pixel(cx + 15, y, dark_green)
	for x in range(cx - 15, cx - 10):
		img.set_pixel(x, cy - 15, dark_green)
		img.set_pixel(x, cy + 15, dark_green)
	for x in range(cx + 10, cx + 16):
		img.set_pixel(x, cy - 15, dark_green)
		img.set_pixel(x, cy + 15, dark_green)


func _draw_narrator_portrait(img: Image, size: int) -> void:
	var cx = size / 2
	var cy = size / 2
	var color = Color(0.5, 0.5, 0.6)
	var glow = Color(0.7, 0.7, 0.8)

	# Eye symbol
	for angle in range(360):
		var rad = deg_to_rad(angle)
		var r = 20 + sin(rad * 2) * 8
		var x = int(cx + cos(rad) * r)
		var y = int(cy + sin(rad) * r * 0.6)
		if x >= 0 and x < size and y >= 0 and y < size:
			img.set_pixel(x, y, color)

	for dy in range(-8, 9):
		for dx in range(-8, 9):
			if dx * dx + dy * dy < 64:
				var c = glow if dx * dx + dy * dy < 16 else color
				img.set_pixel(cx + dx, cy + dy, c)

	img.set_pixel(cx - 3, cy - 3, Color.WHITE)
	img.set_pixel(cx - 2, cy - 3, Color.WHITE)
