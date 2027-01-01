extends Control

## BattleScene - FF-style battle UI with sprites
## Enemies on left, party on right, classic JRPG layout

# Preload class dependencies to ensure they're registered before use
const BattleAnimatorClass = preload("res://src/battle/BattleAnimator.gd")
const RetroFontClass = preload("res://src/ui/RetroFont.gd")
const Win98MenuClass = preload("res://src/ui/Win98Menu.gd")
const AutobattleToggleUIClass = preload("res://src/ui/autobattle/AutobattleToggleUI.gd")
const BattleDialogueClass = preload("res://src/ui/BattleDialogue.gd")
const BattleBackgroundClass = preload("res://src/battle/BattleBackground.gd")
const HybridSpriteLoaderClass = preload("res://src/battle/sprites/HybridSpriteLoader.gd")
const BattleEnemySpawnerClass = preload("res://src/battle/BattleEnemySpawner.gd")
const BattleUIManagerClass = preload("res://src/battle/BattleUIManager.gd")
const BattleCommandMenuClass = preload("res://src/battle/BattleCommandMenu.gd")
const BattleCameraRigClass = preload("res://src/battle/BattleCameraRig.gd")
const BattleResultsDisplayClass = preload("res://src/battle/BattleResultsDisplay.gd")
const AdvanceAuraClass = preload("res://src/battle/AdvanceAura.gd")
const StatusAuraClass = preload("res://src/battle/StatusAura.gd")

## Base display height for party sprites. Aseprite frames are ground truth —
## we don't compensate for non-uniform character fill within the artist's
## 256x256 frames. If a job's character occupies less of its frame than
## another (e.g., fighter at 37%, cleric at 71%), that's the artist's choice
## and the battle scene reflects it 1:1 in scale.
## Per BDFFHD-layout design lock (2026-06-03): reduced from 280→210 to
## accommodate the strict-5 party without crowding the screen. User may
## revisit later if they ship larger artist sprites. Effective on-screen
## height with SPRITE_SCALE_BUMP=1.5 is ~315px.
const PARTY_SPRITE_HEIGHT: float = 210.0
## Constant factor applied to ALL party sprite scales (artist and procedural
## paths alike). Bumps everyone uniformly without altering intra-roster ratios.
## 1.5 picked as the visible-but-not-too-big sweet spot after fighter override
## was removed.
const SPRITE_SCALE_BUMP: float = 1.5
## ⛔ EVERY JOB'S FEET STAND ON ONE LINE BELOW ITS SLOT. Sprites are centred on the slot, so a sheet whose
## figure stops short of the frame bottom floats: measured live, four starters' feet sat 78.8 px below
## their slot and the Fighter's 58.6 — its figure ends at y=162 of 256 where the others reach 192, and the
## 1.4 size override multiplies that 30 px gap (cowir-sprites). One number cannot fix size AND position.
## The line is the one those four already stood on, derived rather than tuned: the 64 px frame-bottom
## margin at the base scale is PARTY_SPRITE_HEIGHT * SPRITE_SCALE_BUMP / 4 = 78.75 px.
const PARTY_FEET_BELOW_SLOT: float = PARTY_SPRITE_HEIGHT * SPRITE_SCALE_BUMP / 4.0
const JOB_SCALE_OVERRIDES: Dictionary = {
	"fighter": 1.4,
}

## Bump applied ONLY to artist-style small-frame enemies (<=128px) so they
## don't read as half the size of the proc-gen 256x256 monsters they sit
## next to. Proc-gen monsters at 256 keep depth_scale only (no bump) since
## their native frame already fills the intended battle footprint. The
## threshold is the same one party-side uses to discriminate artist vs
## proc-gen sprite paths.
const ENEMY_SCALE_BUMP: float = 2.5
## Air between a figure's feet and its name label, and the label's own box width (centred on the body).
const NAME_LABEL_GAP: float = 6.0
const NAME_LABEL_WIDTH: float = 200.0
const NAME_LABEL_PX := 16  # on-screen size for every monster, whatever its sprite scale
const ENEMY_HP_BAR_SIZE := Vector2(60, 5)  # on-screen, whatever the sprite scale
const SIGNATURE_CARD_EDGE := 16.0  # the title card keeps this far from each side of the screen
const SIGNATURE_CARD_TOP := 84.0
const CHEESE_POPUP_NAME := "CheeseItPopup"
const CHEESE_POPUP_SECS := 1.0
const CHEESE_POPUP_SCALE := 2.0  # 3.0 was wider than the Rat King and hid his head and chest (playtest 2026-12-26)
const CHEESE_WEDGE_FOOT := 25.0  # texture px from the wedge's centre down to its lowest drawn row
const CHEESE_HEAD_GAP := 14.0  # room for the squash and stretch between the wedge and his crown
const SUMMON_RISE := 0.9  # battle seconds for a summon to rise out of its circle before it acts
const SIGNATURE_WINDUP := 0.55  # battle seconds of title card and camera push before a boss's signature sequence
const SIGNATURE_PUSH := 0.12  # camera push-in for a signature (a crit's is 0.04)
const SIGNATURE_HITSTOP := 0.14  # seconds of hit-stop on a signature's impact
const SIGNATURE_TINT_ALPHA := 0.32  # how strongly the backdrop takes the boss's colour during its signature
var _signatures_shown: Dictionary = {}  # monster_id -> true once its signature has played at 1x this battle
## The enemies stand this much nearer their edge (struktured 2026-11-01); -24 left 9 px at 200% and the pixel face's wider column took 14.
const ENEMY_EDGE_SHIFT := -12.0
const PARTY_PANEL_GAP := 14.0  # the party's rightmost body, in its rightmost formation, to the PARTY panel
const PARTY_RANK_GAP := 8.0  # between neighbouring members' bodies across the two ranks
const ENEMY_HP_BAR_FADE := 0.4  # under the 0.5s dissolve it leaves with
const STATUS_ROW_WIDTH := 120.0  # badges centre in it over the figure (row units, x STATUS_ROW_ZOOM on screen)
const STATUS_ROW_ZOOM := 1.6  # the badges' ~9px text, read at ~14px on every monster
const STATUS_ROW_LIFT := 16.0  # row units from the figure's top to the badge row's top
const STATUS_ROW_CLEAR := 3.0  # row units of air between the badge row's top and a motif floating over the head
const NAME_LABEL_Z := 5  # over every monster (0), under the damage popups (DamageNumber.POPUP_Z)
const NAME_PLATE_COLOR := Color(0.04, 0.03, 0.08, 0.72)  # reads over sky, floor grid and a neighbour's body alike
const NAME_PLATE_PAD_X := 5.0
const NAME_PLATE_PAD_Y := 1.0
const ENEMY_SMALL_FRAME_THRESHOLD: int = 128

## UI References
@onready var battle_log: RichTextLabel = $UI/BattleLogPanel/MarginContainer/VBoxContainer/BattleLog
@onready var turn_info: Label = $UI/TurnInfoPanel/TurnInfo

## Full scrollback behind the condensed log strip; condensed view shows only the newest few, fading older ones.
var _log_strip: BattleLogStrip = null
var _hud_retired := false
const LOG_HISTORY_CAP := 400
var _log_history: Array[String] = []
var _log_overlay: Control = null
const FullLogView := preload("res://src/battle/FullLogView.gd")

## Action buttons (legacy - hidden when using Win98 menu)
@onready var action_menu_panel: PanelContainer = $UI/ActionMenuPanel
@onready var btn_attack: Button = $UI/ActionMenuPanel/MarginContainer/VBoxContainer/AttackButton
@onready var btn_ability: Button = $UI/ActionMenuPanel/MarginContainer/VBoxContainer/AbilityButton
@onready var btn_item: Button = $UI/ActionMenuPanel/MarginContainer/VBoxContainer/ItemButton
@onready var btn_default: Button = $UI/ActionMenuPanel/MarginContainer/VBoxContainer/DefaultButton
@onready var btn_bide: Button = $UI/ActionMenuPanel/MarginContainer/VBoxContainer/BideButton

## Win98 style menu
var active_win98_menu: Win98MenuClass = null
var use_win98_menus: bool = true  # Toggle for Win98 style menus

## Watchdog for the "menu never spawned" soft-lock class (msg 2372).
const MENU_WATCHDOG_MS: int = 2500
const MENU_WATCHDOG_MAX_RETRIES: int = 3
## How long a boss line may hold the watchdog off; far past any read, short of a dialogue that never hides.
const BOSS_LINE_GRACE_MS: int = 30000
var _menu_wd_started_ms: int = 0
var _boss_line_seen_ms: int = 0
var _menu_wd_retries: int = 0

## Acting combatant cached from action_executing signal (msg 2749 cycle 12). BattleManager.current_combatant is stale/null during execution — cowir-main's showcase gate fix (57269663) proved it for one reader; this field is the same escape valve for _on_damage_dealt and _play_ability_animation. Set on action_executing, cleared on action_executed so a signal firing outside an action (status tick from round-end, reactive counter) never gets a stale attribution.
var _last_acting_combatant: Combatant = null


## msg 2754 cycle 14: weapon_type resolver — used by PHYSICAL EffectSystem.spawn_effect callers to pass caller-provided attribution instead of EffectSystem reading the stale BattleManager.current_combatant. Empty on null attacker or missing EquipmentSystem — SoundManager.play_attack_hit degrades to generic attack_hit, matching the pre-fix fallback shape when BM.current_combatant was also null.
func _weapon_type_for(pc: Combatant) -> String:
	if pc == null:
		return ""
	if EquipmentSystem == null or not EquipmentSystem.has_method("get_weapon_type"):
		return ""
	return EquipmentSystem.get_weapon_type(pc)


## msg 2796 cycle 20: derive the equipped weapon's element for cowir-sfx's play_strike_element. Element isn't a top-level field — it's implied by a `<element>_damage_bonus` key in the weapon's special_effects (flame_sword/ice_blade/thunder_rod/holy_staff/bone_staff today, one per element). WEAPON ONLY, deliberately: _sum_equipment_special_effect sums weapon+armor+accessory for damage math, but a fire-bonus RING must not make your sword sound like fire — the cue is a strike voice, so only the thing doing the striking counts. Returns the element name unconstrained rather than checking against a known list: play_strike_element is manifest-guarded, so an element cowir-sfx hasn't authored yet is a clean no-op, and a future strike_<x>.ogg starts working with zero code change here.
func _weapon_element_for(pc: Combatant) -> String:
	if pc == null:
		return ""
	if EquipmentSystem == null or not EquipmentSystem.has_method("get_weapon"):
		return ""
	if not "equipped_weapon" in pc or str(pc.equipped_weapon) == "":
		return ""
	var weapon: Dictionary = EquipmentSystem.get_weapon(str(pc.equipped_weapon))
	var se: Variant = weapon.get("special_effects", {})
	if not (se is Dictionary):
		return ""
	# Sorted so a hypothetical dual-element weapon picks deterministically rather than by dict order — no such weapon exists today, but a silent coin-flip would be a miserable thing to debug later.
	var keys: Array = (se as Dictionary).keys()
	keys.sort()
	for k in keys:
		var key: String = str(k)
		if key.ends_with("_damage_bonus") and float((se as Dictionary).get(key, 0.0)) > 0.0:
			return key.trim_suffix("_damage_bonus")
	return ""

## EXP-boost banners: negative X clears the party (old +200 sat on victory poses), Y lifts above the figures, alpha lets leftover overlap read through.
const VICTORY_BANNER_X_SHIFT: int = -120
const VICTORY_BANNER_Y_SHIFT: int = -160
const VICTORY_BANNER_ALPHA := 0.72
## A victory banner's whole tween: scale-in 0.3, two 0.2 fades, a 1.5 hold, a 0.5 fade-out.
const VICTORY_BANNER_SEC := 2.7
const VICTORY_BANNER_NODES := ["AutobattleFlash", "OneShotFlash"]

## Party status UI
@onready var char1_name: Label = $UI/PartyStatusPanel/VBoxContainer/Character1/Name
@onready var char1_hp: ProgressBar = $UI/PartyStatusPanel/VBoxContainer/Character1/HP
@onready var char1_hp_label: Label = $UI/PartyStatusPanel/VBoxContainer/Character1/HP/HPLabel
@onready var char1_mp: ProgressBar = $UI/PartyStatusPanel/VBoxContainer/Character1/MP
@onready var char1_mp_label: Label = $UI/PartyStatusPanel/VBoxContainer/Character1/MP/MPLabel
@onready var char1_ap: Label = $UI/PartyStatusPanel/VBoxContainer/Character1/AP

## Sprite containers
@onready var enemy_sprites: Node2D = $BattleField/EnemySprites
@onready var party_sprites: Node2D = $BattleField/PartySprites

## Sprite positions
@onready var enemy_positions: Array[Marker2D] = [
	$BattleField/EnemyArea/Enemy1Pos,
	$BattleField/EnemyArea/Enemy2Pos,
	$BattleField/EnemyArea/Enemy3Pos
]

@onready var party_positions: Array[Marker2D] = [
	$BattleField/PartyArea/Player1Pos,
	$BattleField/PartyArea/Player2Pos,
	$BattleField/PartyArea/Player3Pos,
	$BattleField/PartyArea/Player4Pos,
	$BattleField/PartyArea/Player5Pos,
]

## Test combatants
var party_members: Array[Combatant] = []
var test_enemies: Array[Combatant] = []

## Sprite nodes
var party_sprite_nodes: Array[AnimatedSprite2D] = []
var enemy_sprite_nodes: Array[AnimatedSprite2D] = []

## Animators
var party_animators: Array[BattleAnimatorClass] = []
var enemy_animators: Array[BattleAnimatorClass] = []

## Legacy single-player references (point to first party member)
var test_player: Combatant:
	get: return party_members[0] if party_members.size() > 0 else null
var player_sprite: AnimatedSprite2D:
	get: return party_sprite_nodes[0] if party_sprite_nodes.size() > 0 else null
var player_animator: BattleAnimatorClass:
	get: return party_animators[0] if party_animators.size() > 0 else null

## Target selection state
var pending_action: Dictionary = {}
var is_selecting_target: bool = false
var _current_popup: PopupMenu = null  # Store popup reference for cleanup

## External party flag
var _has_external_party: bool = false

## Battle end state
var _battle_ended: bool = false
var _battle_victory: bool = false
var managed_by_game_loop: bool = false  # When true, don't handle restart internally
var command_memory_enabled: bool = true  # Remember last command per character
var force_miniboss: bool = false  # When true, spawn a miniboss instead of regular enemies
var forced_enemies: Array = []  # When set, spawn these specific enemies (e.g., ["cave_rat_king"])
var encounter_enemies: Array = []  # When set, spawn these encounter enemies from exploration (e.g., ["clockwork_sentinel", "steam_rat"])
var autogrind_enemy_data: Array = []  # When set, spawn pre-configured enemies from autogrind system

## The speed ladder lives in BattleSpeed, so Settings, saves and the title can read it without loading this scene.
const BATTLE_SPEEDS: Array[float] = BattleSpeed.BATTLE_SPEEDS
const BATTLE_SPEED_LABELS: Array[String] = BattleSpeed.BATTLE_SPEED_LABELS
const DEFAULT_BATTLE_SPEED_INDEX: int = BattleSpeed.DEFAULT_BATTLE_SPEED_INDEX
const DEFAULT_BATTLE_SPEED: float = BattleSpeed.DEFAULT_BATTLE_SPEED
const LEGACY_V3_BATTLE_SPEEDS: Array[float] = BattleSpeed.LEGACY_V3_BATTLE_SPEEDS
const LEGACY_V4_BATTLE_SPEEDS: Array[float] = BattleSpeed.LEGACY_V4_BATTLE_SPEEDS
static var _battle_speed_index: int:
	get:
		return BattleSpeed.index
	set(value):
		BattleSpeed.index = value
## Tap the speed button = one rung UP (wrapping, as always); hold it this long = one rung DOWN, clamped at
## the slowest (struktured 2026-11-01). Wall clock, like Win98Menu's Auto hold: battle time is scaled.
const SPEED_HOLD_MS: int = 400
var _speed_hold_start_ms: int = -1
var _speed_hold_fired: bool = false
## The trusted-turn window's offer on screen; freed when the window closes or the scene goes.
var _trust_pill: Control = null
# Crit hitlag nests — two crits in the 80ms window and the second captured 0.1 as "normal"; depth-counted so only the outermost restores
## ⛔ THE COMMENT PROMISED THIS AND THE CODE NEVER DID IT. `_on_group_attack_executing`'s
## limit_break arm carried "# Stagger lunges slightly for visual impact" while every
## `_animate_melee_attack` in the loop fired in the SAME FRAME — and four lines above, the outer
## comment says "simultaneously". The file asserted both (cowir-sfx 11864, who asked rather than
## assumed and was right).
##
## ⚠️ ITS OWN CONSTANT, deliberately NOT derived from the animator's 0.08 phase interval. That paces
## phases WITHIN one lunge; this spaces lunges BETWEEN members. They are different quantities that
## would look related and drift independently — the coincidental-coupling shape (cowir-cutscenes).
##
## LOWER BOUND IS MEASURED, NOT CHOSEN: SoundManager.SFX_MIN_INTERVAL_MS is 80, and its test is
## `now - last < 80` on wall-clock ticks. 0.08 passes by one millisecond of strictness and a frame
## landing 79 ms apart silently eats the second strike — a threshold that reads as a flake. 0.12
## clears it at every battle speed, since create_timer already applies Engine.time_scale and the
## fastest setting is the tightest case.
##
## ⚠️ THE FEEL IS struktured's CALL, not mine: five members span 0.48 s at 4x and 1.92 s at 1x.
## This value is the smallest that makes the audio collision impossible; whether the cascade should
## be that long is a different question and the constant is here to be turned.
const LIMIT_BREAK_LUNGE_STAGGER_SEC: float = 0.12

const HITLAG_SCALE: float = 0.1
var _hitlag_depth: int = 0
var _hitlag_base_scale: float = 1.0
var _speed_indicator: RichTextLabel = null
var _battle_counter_label: RichTextLabel = null

## Turbo mode - skip animations and delays for fastest possible battles
var turbo_mode: bool = false

## Track current ability being executed so damage callback plays the right sound
var _current_ability_id: String = ""

## Autogrind console mode — replaces battle log with grind stats feed
var autogrind_console_mode: bool = false
var _autogrind_console: RichTextLabel = null

## Autobattle toggle UI
var _autobattle_toggle_ui: AutobattleToggleUIClass = null
var _active_inline_editor: Control = null  # 2026-07-14 (cowir-music msg 2539): tracked so battle hotkeys don't leak into open autobattle grid editor

## The low-HP speed-up is fed only from this battle's music start to its end, so a win or a wipe with members down is not pitched.
var _music_follows_hp: bool = false

## Idle animation state (sway/breathing)
var _idle_time: float = 0.0
var _enemy_base_positions: Array[Vector2] = []
var _party_base_positions: Array[Vector2] = []
var _party_rank_x: Array[float] = []  # each member's body-centre x, laid out from the measured figures

## Party formation system
enum PartyFormation { V_FORMATION, FRONT_LINE, BACK_ROW, DIAMOND, SPREAD }
const FORMATION_NAMES = BattleFormation.NAMES
const FORMATION_DESCRIPTIONS = BattleFormation.DESCRIPTIONS
## Persists across battles in BattleFormation; start_battle reapplies the row's stats after the buff wipe.
static var current_formation: int:
	get:
		return BattleFormation.current
	set(value):
		BattleFormation.current = value

## Dialogue system
var _battle_dialogue: BattleDialogueClass = null
var _boss_dialogue_data: Dictionary = {}  # Stores dialogue for current boss
var _waiting_for_dialogue: bool = false  # Pauses battle during dialogue
var _base_music_track: String = "battle"  # battle/boss/per-monster/per-face id; "" = authored silence (unmasking)
var _masterite_phase2_swapped: bool = false  # One-shot: latch when phase2 music kicks in
const DANGER_HP_THRESHOLD: float = 0.25  # The low-HP beat: player quip, boss wounded line (the music speeds up by party HP instead, struktured 2026-11-11). 0-1; BattleManager.LOW_HP_PCT_THRESHOLD is the 0-100 twin.

## Tick 428: per-battle latches so the boss `low_hp` and `defeat`
## dialogue lines fire ONCE per battle. Pre-fix monsters.json
## authored intro/low_hp/defeat triples on cave_rat_king, the 4
## dragons, optimization_itself, etc. but only `intro` was wired —
## the other two never spoke regardless of the fight state.
var _boss_low_hp_spoken: bool = false
var _boss_defeat_spoken: bool = false
## Voiced mid-battle barks (data/boss_barks.json); one instance per battle carries the cooldown (cowir-main 21086).
var _boss_barks: BossBarks = BossBarks.new()
## The boss's last words, buffered: on the scripted path the gloat lands BEFORE battle_ended, on the model path after it.
var _gloat_line: Dictionary = {}
## The live voice for the last words, started once at the first emit: {"text", "stream", "done"}.
var _gloat_voice: Dictionary = {}
var _holding_for_boss_beat: bool = false
var _victory_results_waiting: bool = false
## The authored monsters.json defeat scene, held until the boss's last words have been said (struktured 2026-10-31: last words first).
var _deferred_defeat_scene: Dictionary = {}
## Slack past BattleManager.GLOAT_WAIT_SEC, whose own timer always emits the scripted line by then.
const BOSS_BEAT_ARRIVAL_SLACK_SEC: float = 0.3
## Automation never stalls on a beat; a person gets a long but finite read.
const BOSS_BEAT_AUTO_DISMISS_SEC: float = 3.0
const BOSS_BEAT_READ_CAP_SEC: float = 30.0
## A recorded line under automation holds until its voice has finished, plus this.
const BOSS_BEAT_VOICE_SLACK_SEC: float = 0.3
## A live voice may join the line on screen within this window (a 140-char line needs ~4.5s at 0.5x realtime), then is dropped.
const BOSS_BEAT_LIVE_VOICE_JOIN_SEC: float = 6.0
const GLOAT_VOICE_TIMEOUT_SEC: float = BOSS_BEAT_LIVE_VOICE_JOIN_SEC + 0.5

## Autobattle state
var _all_autobattle_enabled: bool = false  # True when all players are on autobattle
# Note: cancel flag is stored in AutobattleSystem.cancel_all_next_turn for persistence across scenes

## Terrain/background
var _current_terrain: String = "plains"
var _backdrop_source: String = ""  # map id, or boss id, for a backdrop drawn for one place
var _battle_background: BattleBackgroundClass = null

## Mode 7 perspective floor overlay. Disabled by default per BDFFHD-layout
## design lock (2026-06-03) — user found it spatially confusing in regular
## battles. File kept in tree for future revisit on boss arenas + phase-2
## emphasis stack.
const Mode7FloorClass = preload("res://src/battle/BattleMode7Floor.gd")
var _mode7_floor: Mode7FloorClass = null
var _mode7_floor_enabled: bool = false

## Composed subsystems (extracted from BattleScene)
var _enemy_spawner: BattleEnemySpawnerClass = null
var _ui_manager: BattleUIManagerClass = null
var _camera_rig: BattleCameraRigClass = null
var _command_menu: BattleCommandMenuClass = null
var _results_display: BattleResultsDisplayClass = null

## Tutorial hints (persists across battles via static-like save)
## A log tip read once is remembered in the save, as the tutorial popups are; it came back with every launch of the game.
const LOG_TIP_KEY := "tutorial_log_"
## A save from before tips were remembered counts them all as read from here on, so a veteran is not taught the game again (cowir-main 2026-12-24).
const LOG_TIPS_KNOWN_AFTER_WINS := 20

## Status effect icon containers (combatant -> HBoxContainer of icons)
var _status_icon_containers: Dictionary = {}  # {Combatant: HBoxContainer}
var _status_auras: Dictionary = {}  # {Combatant: StatusAura}: every status ANIMATED on the battler, beside the badge row

## Buff/debuff visual overlay nodes (combatant -> {glow: ColorRect, particles: Array, sigil: Sprite2D})
var _buff_visual_nodes: Dictionary = {}  # {Combatant: Dictionary}

## Buff class_tag values that promote the visual to threat-class read: amber-red glow overrides cyan-green + sigil badge shows above sprite + particles hide. Extend as story lane authors more reprisal-family abilities. cowir-sprites msg 2462: string not bool so future abilities (Reflect, Truth Refuses You, etc.) coalesce under one tag without redecoration.
const THREAT_CLASS_BUFFS: Dictionary = {"reprisal": true}
const THREAT_GLOW_COLOR: Color = Color(1.0, 0.5, 0.15, 1.0)
const THREAT_SIGIL_OFFSET: Vector2 = Vector2(0, -40)

## Enemy floating HP bars (enemy Combatant -> {bar_bg: ColorRect, bar_fill: ColorRect})
var _enemy_hp_bars: Dictionary = {}  # {Combatant: Dictionary}


## The player side handed to BattleManager: the party, plus the companion as a guest when he has joined.
## party_members itself never holds him, so sprites, HP rows and menus stay indexed by the five.
func _players_for_battle() -> Array[Combatant]:
	return CompanionBattle.with_guest(party_members, self)


func set_player(player: Combatant) -> void:
	"""Set external player from GameLoop (legacy single player)"""
	party_members = [player]
	_has_external_party = true


func set_party(party: Array[Combatant]) -> void:
	"""Set external party from GameLoop"""
	party_members = party
	_has_external_party = true


func set_backdrop_source(source: String) -> void:
	_backdrop_source = source
	if _battle_background and is_instance_valid(_battle_background):
		_battle_background.backdrop_source = source
		_battle_background.set_terrain_from_string(_current_terrain)


func set_terrain(terrain: String) -> void:
	"""Set the terrain type for battle background and elemental modifiers"""
	_current_terrain = terrain
	if _battle_background and is_instance_valid(_battle_background):
		_battle_background.set_terrain_from_string(terrain)
	# Pass terrain to BattleManager for damage modifiers
	BattleManager.set_terrain(terrain)


## The most real time one frame may move the battle: 3 physics steps, 50 ms. Every tween, pose and wait steps by the frame's delta, so
## the TV's 90-140 ms frames threw a lunge from its start to its contact in one jump. Capped, a late frame slows the fight evenly.
const FRAME_STEPS_MAX := 3
static var _frame_cap_holders: int = 0
static var _frame_steps_before: int = 8


func _enter_tree() -> void:
	if _frame_cap_holders == 0:
		_frame_steps_before = Engine.max_physics_steps_per_frame
	_frame_cap_holders += 1
	tree_exited.connect(_release_frame_cap, CONNECT_ONE_SHOT)
	Engine.max_physics_steps_per_frame = FRAME_STEPS_MAX


func _release_frame_cap() -> void:
	_frame_cap_holders = maxi(0, _frame_cap_holders - 1)
	if _frame_cap_holders == 0:
		Engine.max_physics_steps_per_frame = _frame_steps_before


func _ready() -> void:
	_shift_area(get_node_or_null("BattleField/EnemyArea"), ENEMY_EDGE_SHIFT)
	var party_panel_for_column := get_node_or_null("UI/PartyStatusPanel") as Control
	if party_panel_for_column:
		party_panel_for_column.item_rect_changed.connect(_queue_party_relayout)
	# Initialize composed subsystems
	_enemy_spawner = BattleEnemySpawnerClass.new(self)
	_ui_manager = BattleUIManagerClass.new(self)
	_command_menu = BattleCommandMenuClass.new(self)
	_results_display = BattleResultsDisplayClass.new(self)

	# own camera or the viewport keeps exploration's (player-world position)
	var _battle_cam := Camera2D.new()
	_battle_cam.name = "BattleCamera"
	_battle_cam.position = Vector2.ZERO
	# FIXED_TOP_LEFT at (0,0) = identity transform; DRAG_CENTER shifts everything by half the viewport
	_battle_cam.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	_battle_cam.zoom = Vector2(1.0, 1.0)
	add_child(_battle_cam)
	_battle_cam.make_current()
	# Register the juice rig as the camera's single writer for this battle (unregistered in _exit_tree)
	_camera_rig = BattleCameraRigClass.new()
	add_child(_camera_rig)
	_camera_rig.setup(_battle_cam)
	BattleJuice.camera_rig = _camera_rig
	BattleJuice.burst_host = self
	var viewport = get_viewport()
	if viewport:
		var current_camera = viewport.get_camera_2d()
		if current_camera:
			current_camera.zoom = Vector2(1.0, 1.0)

	# Create dynamic battle background (behind everything)
	_create_battle_background()

	# Apply retro font styling
	if battle_log:
		RetroFontClass.configure_battle_log(battle_log)
	# 2026-07-15 playtest: log viewport was ~4.8 lines tall so the top visible line was permanently half-clipped — snap the panel to a whole line count once layout settles.
	var log_expand_btn: Button = get_node_or_null("UI/BattleLogPanel/MarginContainer/VBoxContainer/LogHeader/LogExpandButton")
	if log_expand_btn:
		log_expand_btn.pressed.connect(_toggle_log_overlay)
	## The log header is the panel CHROME, so these two only became safe to scale once the reserve was
	## derived rather than the 64 literal — scaling them against the literal hides the whole panel.
	_scale_themed_font(get_node_or_null("UI/BattleLogPanel/MarginContainer/VBoxContainer/LogHeader/LogTitle"), &"font_size")
	_scale_themed_font(log_expand_btn, &"font_size")
	## TurnInfo is its own panel and feeds no other surface's budget — probed: scaling it leaves
	## enemy_bottom and the log panel untouched, unlike EnemyStatusPanel's title, which moves the
	## log's 68px budget by 7px and is held with the enemy-panel trade.
	_scale_themed_font(turn_info, &"font_size")
	GameState.text_size_scale_changed.connect(_on_text_size_changed)
	# The "Battle Controls" tutorial sat on "Round 1 — EXECUTE" (demo 2026-11-30). The header joins the reserved HUD so the hint seats below it.
	add_to_group(OverworldMinimap.HUD_GROUP)
	# EnemyStatusPanel's height varies with the roster (more enemies = taller box) — the
	# log panel's fixed .tscn offsets are only a FALLBACK until the real enemy panel settles.
	var enemy_panel_for_log := get_node_or_null("UI/EnemyStatusPanel")
	if enemy_panel_for_log:
		enemy_panel_for_log.resized.connect(_reposition_battle_log_panel)
	## The turn strip's room is what the two side panels leave, so it refits whenever either one settles at its grown size.
	for side in ["UI/EnemyStatusPanel", "UI/PartyStatusPanel"]:
		var side_panel := get_node_or_null(side) as Control
		if side_panel != null and _ui_manager != null:
			side_panel.resized.connect(_ui_manager._fit_turn_info)
	call_deferred("_reposition_battle_log_panel")

	# Add padding to PartyStatusPanel so labels don't hug the panel
	# borders. PanelContainer uses its stylebox content_margin_* for
	# inner padding; the default theme has no left/top margin which
	# made character names touch the edges.
	var party_panel = $UI/PartyStatusPanel
	if party_panel:
		var party_style = StyleBoxFlat.new()
		party_style.bg_color = Color(0.08, 0.08, 0.12, 0.95)
		party_style.border_color = Color(0.35, 0.35, 0.5, 0.7)
		party_style.border_width_left = 1
		party_style.border_width_top = 1
		party_style.border_width_right = 1
		party_style.border_width_bottom = 1
		party_style.corner_radius_top_left = 4
		party_style.corner_radius_bottom_left = 4
		party_style.content_margin_left = 10
		party_style.content_margin_right = 8
		party_style.content_margin_top = 8
		party_style.content_margin_bottom = 8
		party_panel.add_theme_stylebox_override("panel", party_style)

	# Permanent input-hint bar at the bottom of the battle UI. Tutorial
	# hints fire once and disappear, leaving players who missed them
	# without any reference for the shoulder shortcuts.
	# (User feedback 2026-05-20: "I dont know what button defers
	# (besides the menu option)".)
	_build_input_hint_bar()
	# The speed readout: built nowhere since 32f42379f (2026-03-24) removed its only call, so speed showed only in the log.
	_create_speed_indicator()
	_build_weather_layer()

	# Connect to BattleManager signals (CTB system)
	BattleManager.battle_started.connect(_on_battle_started)
	BattleManager.battle_ended.connect(_on_battle_ended)
	BattleManager.selection_phase_started.connect(_on_selection_phase_started)
	BattleManager.selection_turn_started.connect(_on_selection_turn_started)
	BattleManager.selection_turn_ended.connect(_on_selection_turn_ended)
	BattleManager.execution_phase_started.connect(_on_execution_phase_started)
	BattleManager.action_executing.connect(_on_action_executing)
	BattleManager.action_executed.connect(_on_action_executed)
	BattleManager.boss_face_changed.connect(_on_boss_face_changed)
	BattleManager.boss_charge_changed.connect(_on_boss_charge_changed)
	# Item 19: user report "bard was briefly stuck for a turn next to
	# the monsters on the left he presumably recently attacked" —
	# stray displaced sprite from an interrupted return-home tween.
	# `_snap_party_sprites_home` existed but only fired after group
	# attacks. Wire it to round_started too as a universal safety net
	# so any interrupted tween gets caught at the top of every round.
	BattleManager.round_started.connect(_on_round_started_snap_home)
	BattleManager.round_started.connect(_refresh_all_status_icons)  # tick duration/doom counters down visibly
	BattleManager.round_started.connect(_on_round_started_corruption_glitch)  # save-corruption visual_glitch stutter
	BattleManager.round_ended.connect(_on_round_ended)
	BattleManager.damage_dealt.connect(_on_damage_dealt)
	BattleManager.damage_dealt.connect(_note_hit_weight)
	BattleManager.attack_missed.connect(_on_attack_missed)
	BattleManager.strike_starting.connect(_on_strike_starting)
	BattleManager.hit_negated.connect(_on_hit_negated)
	BattleManager.cast_fizzled.connect(_on_cast_fizzled)
	BattleManager.status_resisted.connect(_on_status_resisted)
	BattleManager.steal_resolved.connect(_on_steal_resolved)
	BattleManager.item_stolen.connect(_on_item_stolen)
	BattleManager.healing_done.connect(_on_healing_done)
	BattleManager.mp_restored.connect(_on_mp_restored)
	BattleManager.mp_drained.connect(_on_mp_drained)
	BattleManager.ap_granted.connect(_on_ap_granted)
	if BattleManager.has_signal("full_bank_unleashed"):
		BattleManager.full_bank_unleashed.connect(_on_full_bank_unleashed)
	if BattleManager.has_signal("trust_interrupt_window_opened"):
		BattleManager.trust_interrupt_window_opened.connect(_on_trust_interrupt_window_opened)
	if BattleManager.has_signal("trust_interrupt_window_closed"):
		BattleManager.trust_interrupt_window_closed.connect(_on_trust_interrupt_window_closed)
	BattleManager.battle_log_message.connect(_on_battle_log_message)
	if BattleManager.has_signal("muse_answered"):
		BattleManager.muse_answered.connect(_on_muse_answered)  # #502 Muse banner (petition or cameo)
	_muse_cue = MuseCue.new()
	_muse_cue.name = "MuseCue"
	add_child(_muse_cue)
	_muse_cue.due.connect(_on_muse_due)
	_muse_cue.lands.connect(_on_muse_lands)
	_muse_cue.solo_chosen.connect(SoundManager.lift_solo)
	_muse_cue.solo_dropped.connect(SoundManager.drop_solo)
	BattleManager.muse_booked.connect(_on_muse_booked)
	if BattleManager.has_signal("beat_hit"):
		BattleManager.beat_hit.connect(_on_beat_hit)  # beat-timed crit popup
	BattleManager.speakers_seem_late.connect(_on_speakers_seem_late)
	BattleManager.monster_summoned.connect(_on_monster_summoned)
	BattleManager.boss_charge_changed.connect(_on_boss_charge_sound)
	BattleManager.boss_charge_broken.connect(_on_boss_charge_broken)
	## Tick 409: Scriptweaver's create_autobattle_script meta-ability
	## surfaces the autobattle editor for the caster. Wired via
	## has_signal guard for partial-autoload boot scenarios.
	if BattleManager.has_signal("meta_autobattle_editor_requested"):
		BattleManager.meta_autobattle_editor_requested.connect(_on_meta_autobattle_editor_requested)
	BattleManager.one_shot_achieved.connect(_on_one_shot_achieved)
	BattleManager.autobattle_victory.connect(_on_autobattle_victory)
	BattleManager.group_attack_executing.connect(_on_group_attack_executing)
	BattleManager.advance_trash_talk.connect(_on_advance_trash_talk)
	# Tick 122: party combat dialogue (turn_start/low_hp/big_hit_taken/
	# used_signature_ability/victory) — surface as speech bubbles too,
	# not just as battle-log text. Uses has_signal guard for safety
	# during partial autoload boot scenarios.
	if BattleManager.has_signal("party_combat_line"):
		BattleManager.party_combat_line.connect(_on_party_combat_line)
	# Wave E — Boss dialogue / jailbreak signals.
	if BattleManager.has_signal("boss_taunt"):
		BattleManager.boss_taunt.connect(_on_boss_taunt)
	if BattleManager.has_signal("monster_counter_started"):
		BattleManager.monster_counter_started.connect(_on_monster_counter_started)
		BattleManager.monster_counter_finished.connect(_on_monster_counter_finished)
	if BattleManager.has_signal("boss_cadence_bark"):
		BattleManager.boss_cadence_bark.connect(_on_boss_cadence_bark)
	if BattleManager.has_signal("boss_jailbreak_landed"):
		BattleManager.boss_jailbreak_landed.connect(_on_boss_jailbreak_landed)
	# Wave G — end-of-fight boss gloat line (victory / defeat).
	if BattleManager.has_signal("boss_gloat_line"):
		BattleManager.boss_gloat_line.connect(_on_boss_gloat_line)

	# Only BattleScene.tscn has these nodes; the bare script (unit tests) stops here, so it never starts a battle.
	if btn_attack == null:
		return

	# Connect button signals (for legacy mode)
	btn_attack.pressed.connect(_on_attack_pressed)
	btn_ability.pressed.connect(_on_ability_pressed)
	btn_item.pressed.connect(_on_item_pressed)
	btn_default.pressed.connect(_on_default_pressed)
	btn_bide.pressed.connect(_on_bide_pressed)

	# Hide legacy action panel if using Win98 menus
	if use_win98_menus:
		action_menu_panel.visible = false
		action_menu_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Disable focus on all buttons to prevent accidental activation
		btn_attack.focus_mode = Control.FOCUS_NONE
		btn_ability.focus_mode = Control.FOCUS_NONE
		btn_item.focus_mode = Control.FOCUS_NONE
		btn_default.focus_mode = Control.FOCUS_NONE
		btn_bide.focus_mode = Control.FOCUS_NONE

	# Speed indicator and autobattle toggle removed — functionality handled by BattleUIManager

	# Dialogue system must be ready before _start_test_battle (boss intros need it)
	_create_dialogue_system()

	# Load default autobattle script
	BattleManager.set_autobattle_script("Aggressive")

	# Start a test battle
	_start_test_battle()


## The party's Combatants outlive every battle scene. A retried duel frees the old scene in the same stack that builds the new one, so
## the old (out-of-tree) scene was still wired to the duelist when the new battle's first AP gain fired: its handler ran on a scene with
## no viewport (the "!is_inside_tree()" Rect2() error on every retry). Cut every connection that targets this scene.
func _disconnect_party_signals() -> void:
	for member in party_members:
		if member == null or not is_instance_valid(member):
			continue
		for sig_name in ["hp_changed", "ap_changed", "status_added", "status_removed", "status_tick_damage", "status_tick_heal"]:
			if not member.has_signal(sig_name):
				continue
			for conn in member.get_signal_connection_list(sig_name):
				var cb: Callable = conn["callable"]
				if cb.get_object() == self:
					member.disconnect(sig_name, cb)


func _exit_tree() -> void:
	"""Cleanup signal connections when scene is freed"""
	_clear_advance_aura()
	BattleJuice.clear_battle_context()
	# Our gate leaves with us (adhoc 21681); a newer battle's gate is not ours to clear.
	if EffectSystem.phase_sfx_gate == Callable(self, "signature_sound_allowed"):
		EffectSystem.phase_sfx_gate = Callable()
	# Our backdrop leaves with us too: the autoload kept pointing at a freed node (found by a test that saved and restored it).
	if EffectSystem.battle_background == _battle_background:
		EffectSystem.battle_background = null
	if SoundManager:
		SoundManager.stop_voiced_line(self)
	_disconnect_party_signals()
	# Disconnect from BattleManager signals to prevent memory leaks
	if BattleManager.battle_started.is_connected(_on_battle_started):
		BattleManager.battle_started.disconnect(_on_battle_started)
	if BattleManager.battle_ended.is_connected(_on_battle_ended):
		BattleManager.battle_ended.disconnect(_on_battle_ended)
	if BattleManager.selection_phase_started.is_connected(_on_selection_phase_started):
		BattleManager.selection_phase_started.disconnect(_on_selection_phase_started)
	if BattleManager.selection_turn_started.is_connected(_on_selection_turn_started):
		BattleManager.selection_turn_started.disconnect(_on_selection_turn_started)
	if BattleManager.selection_turn_ended.is_connected(_on_selection_turn_ended):
		BattleManager.selection_turn_ended.disconnect(_on_selection_turn_ended)
	if BattleManager.execution_phase_started.is_connected(_on_execution_phase_started):
		BattleManager.execution_phase_started.disconnect(_on_execution_phase_started)
	if BattleManager.action_executing.is_connected(_on_action_executing):
		BattleManager.action_executing.disconnect(_on_action_executing)
	if BattleManager.action_executed.is_connected(_on_action_executed):
		BattleManager.action_executed.disconnect(_on_action_executed)
	if BattleManager.boss_face_changed.is_connected(_on_boss_face_changed):
		BattleManager.boss_face_changed.disconnect(_on_boss_face_changed)
	if BattleManager.boss_charge_changed.is_connected(_on_boss_charge_changed):
		BattleManager.boss_charge_changed.disconnect(_on_boss_charge_changed)
	if SoundManager:
		SoundManager.clear_charge_duck()  # a scene freed mid-charge must not leave the field music leaning back
	if BattleManager.round_ended.is_connected(_on_round_ended):
		BattleManager.round_ended.disconnect(_on_round_ended)
	if BattleManager.round_started.is_connected(_on_round_started_snap_home):
		BattleManager.round_started.disconnect(_on_round_started_snap_home)
	if BattleManager.round_started.is_connected(_refresh_all_status_icons):
		BattleManager.round_started.disconnect(_refresh_all_status_icons)
	if BattleManager.round_started.is_connected(_on_round_started_corruption_glitch):
		BattleManager.round_started.disconnect(_on_round_started_corruption_glitch)
	if BattleManager.damage_dealt.is_connected(_on_damage_dealt):
		BattleManager.damage_dealt.disconnect(_on_damage_dealt)
	if BattleManager.damage_dealt.is_connected(_note_hit_weight):
		BattleManager.damage_dealt.disconnect(_note_hit_weight)
	if BattleManager.attack_missed.is_connected(_on_attack_missed):
		BattleManager.attack_missed.disconnect(_on_attack_missed)
	if BattleManager.strike_starting.is_connected(_on_strike_starting):
		BattleManager.strike_starting.disconnect(_on_strike_starting)
	if BattleManager.status_resisted.is_connected(_on_status_resisted):
		BattleManager.status_resisted.disconnect(_on_status_resisted)
	if BattleManager.steal_resolved.is_connected(_on_steal_resolved):
		BattleManager.steal_resolved.disconnect(_on_steal_resolved)
	if BattleManager.item_stolen.is_connected(_on_item_stolen):
		BattleManager.item_stolen.disconnect(_on_item_stolen)
	if BattleManager.hit_negated.is_connected(_on_hit_negated):
		BattleManager.hit_negated.disconnect(_on_hit_negated)
	if BattleManager.cast_fizzled.is_connected(_on_cast_fizzled):
		BattleManager.cast_fizzled.disconnect(_on_cast_fizzled)
	if BattleManager.healing_done.is_connected(_on_healing_done):
		BattleManager.healing_done.disconnect(_on_healing_done)
	if BattleManager.mp_restored.is_connected(_on_mp_restored):
		BattleManager.mp_restored.disconnect(_on_mp_restored)
	if BattleManager.mp_drained.is_connected(_on_mp_drained):
		BattleManager.mp_drained.disconnect(_on_mp_drained)
	if BattleManager.ap_granted.is_connected(_on_ap_granted):
		BattleManager.ap_granted.disconnect(_on_ap_granted)
	if BattleManager.has_signal("full_bank_unleashed") and BattleManager.full_bank_unleashed.is_connected(_on_full_bank_unleashed):
		BattleManager.full_bank_unleashed.disconnect(_on_full_bank_unleashed)
	if BattleManager.battle_log_message.is_connected(_on_battle_log_message):
		BattleManager.battle_log_message.disconnect(_on_battle_log_message)
	if BattleManager.has_signal("muse_answered") and BattleManager.muse_answered.is_connected(_on_muse_answered):
		BattleManager.muse_answered.disconnect(_on_muse_answered)
	if BattleManager.muse_booked.is_connected(_on_muse_booked):
		BattleManager.muse_booked.disconnect(_on_muse_booked)
	if BattleManager.has_signal("beat_hit") and BattleManager.beat_hit.is_connected(_on_beat_hit):
		BattleManager.beat_hit.disconnect(_on_beat_hit)
	if BattleManager.speakers_seem_late.is_connected(_on_speakers_seem_late):
		BattleManager.speakers_seem_late.disconnect(_on_speakers_seem_late)
	if BattleManager.monster_summoned.is_connected(_on_monster_summoned):
		BattleManager.monster_summoned.disconnect(_on_monster_summoned)
	if BattleManager.boss_charge_changed.is_connected(_on_boss_charge_sound):
		BattleManager.boss_charge_changed.disconnect(_on_boss_charge_sound)
	if BattleManager.boss_charge_broken.is_connected(_on_boss_charge_broken):
		BattleManager.boss_charge_broken.disconnect(_on_boss_charge_broken)
	if BattleManager.one_shot_achieved.is_connected(_on_one_shot_achieved):
		BattleManager.one_shot_achieved.disconnect(_on_one_shot_achieved)
	if BattleManager.autobattle_victory.is_connected(_on_autobattle_victory):
		BattleManager.autobattle_victory.disconnect(_on_autobattle_victory)
	if BattleManager.group_attack_executing.is_connected(_on_group_attack_executing):
		BattleManager.group_attack_executing.disconnect(_on_group_attack_executing)
	if BattleManager.advance_trash_talk.is_connected(_on_advance_trash_talk):
		BattleManager.advance_trash_talk.disconnect(_on_advance_trash_talk)
	if BattleManager.has_signal("party_combat_line") and BattleManager.party_combat_line.is_connected(_on_party_combat_line):
		BattleManager.party_combat_line.disconnect(_on_party_combat_line)
	if BattleManager.has_signal("boss_gloat_line") and BattleManager.boss_gloat_line.is_connected(_on_boss_gloat_line):
		BattleManager.boss_gloat_line.disconnect(_on_boss_gloat_line)
	# Later-added signal wires had connect() sites gated on has_signal() (BS:339-364) but their disconnects were never mirrored here — auto-disconnect on Node free covers them in practice, but explicit disconnects match the discipline of the block above so a future refactor can't accidentally rely on the wrong invariant.
	if BattleManager.has_signal("trust_interrupt_window_opened") and BattleManager.trust_interrupt_window_opened.is_connected(_on_trust_interrupt_window_opened):
		BattleManager.trust_interrupt_window_opened.disconnect(_on_trust_interrupt_window_opened)
	if BattleManager.has_signal("trust_interrupt_window_closed") and BattleManager.trust_interrupt_window_closed.is_connected(_on_trust_interrupt_window_closed):
		BattleManager.trust_interrupt_window_closed.disconnect(_on_trust_interrupt_window_closed)
	if BattleManager.has_signal("meta_autobattle_editor_requested") and BattleManager.meta_autobattle_editor_requested.is_connected(_on_meta_autobattle_editor_requested):
		BattleManager.meta_autobattle_editor_requested.disconnect(_on_meta_autobattle_editor_requested)
	if BattleManager.has_signal("boss_taunt") and BattleManager.boss_taunt.is_connected(_on_boss_taunt):
		BattleManager.boss_taunt.disconnect(_on_boss_taunt)
	if BattleManager.has_signal("monster_counter_started") and BattleManager.monster_counter_started.is_connected(_on_monster_counter_started):
		BattleManager.monster_counter_started.disconnect(_on_monster_counter_started)
		BattleManager.monster_counter_finished.disconnect(_on_monster_counter_finished)
	if BattleManager.has_signal("boss_cadence_bark") and BattleManager.boss_cadence_bark.is_connected(_on_boss_cadence_bark):
		BattleManager.boss_cadence_bark.disconnect(_on_boss_cadence_bark)
	if BattleManager.has_signal("boss_jailbreak_landed") and BattleManager.boss_jailbreak_landed.is_connected(_on_boss_jailbreak_landed):
		BattleManager.boss_jailbreak_landed.disconnect(_on_boss_jailbreak_landed)

	# Reset engine time scale in case battle speed was altered
	Engine.time_scale = 1.0
	## The voice player is an autoload, so a victory bark would otherwise follow the player onto the map.
	SoundManager.stop_voice()

	# Explicitly free victory results overlay to prevent persistence across scenes
	var victory_overlay = get_node_or_null("VictoryResults")
	if victory_overlay and is_instance_valid(victory_overlay):
		victory_overlay.free()

	# Cleanup popup menu if open
	_cleanup_popup()


func _create_battle_background() -> void:
	"""Create the dynamic battle background based on terrain"""
	_battle_background = BattleBackgroundClass.new()
	_battle_background.name = "BattleBackground"
	# Insert at index 0 to be behind everything
	add_child(_battle_background)
	move_child(_battle_background, 0)
	# Apply current terrain
	_battle_background.backdrop_source = _backdrop_source
	_battle_background.set_terrain_from_string(_current_terrain)
	# Give EffectSystem a reference so it can tint the background during spells
	EffectSystem.battle_background = _battle_background
	EffectSystem.phase_sfx_gate = signature_sound_allowed
	BattleJuice.env_background = _battle_background

	# Mode 7 perspective floor overlay — sits BEHIND sprites but on top of the
	# painted background so the characters appear to be standing on a tilted
	# plane. This is a spike; gate via _mode7_floor_enabled to disable.
	if _mode7_floor_enabled:
		_mode7_floor = Mode7FloorClass.new()
		_mode7_floor.name = "Mode7Floor"
		add_child(_mode7_floor)
		# Place right after the background (index 1) so sprites added later
		# render on top of it. BattleField/EnemySprites/PartySprites containers
		# get added/moved later in setup, which keeps them above the floor.
		move_child(_mode7_floor, 1)


func set_command_menu_visible(visible: bool) -> void:
	"""Public method to show/hide the command menu (called by GameLoop for autobattle editor)"""
	## The watchdog reads a hidden menu as a WEDGED one. Record who it was hidden for, so a menu the
	## owner put away on purpose (the rule editor opened mid-turn) is not "recovered" under the editor.
	_menu_hidden_for = null if visible else (BattleManager.current_combatant if BattleManager else null)
	if visible:
		if active_win98_menu and is_instance_valid(active_win98_menu):
			BattleCommandMenu.trace_menu("[MENU-HIDE] t=%dms visible=%s (called from set_command_menu_visible)" % [Time.get_ticks_msec(), visible])
			active_win98_menu.set_chain_visible(true)
			active_win98_menu.grab_focus()
		return
	# Submenus are SIBLINGS of the root; hiding only the root left a live-battle ability list taking confirm.
	if active_win98_menu and is_instance_valid(active_win98_menu):
		BattleCommandMenu.trace_menu("[MENU-HIDE] t=%dms visible=%s (called from set_command_menu_visible)" % [Time.get_ticks_msec(), visible])
		var sub = active_win98_menu.submenu
		if sub and is_instance_valid(sub):
			sub.force_close()
			active_win98_menu.submenu = null
		## The tooltip and the target highlight are siblings too, and hiding the root never reached them.
		active_win98_menu.set_chain_visible(false)


func _create_speed_indicator() -> void:
	"""Create battle speed indicator — under the AUTO badge, top-right. Bottom-left (2026-07-17) now sits behind the TURN ORDER box (rendered frame, 2026-10-06)."""
	# A BattleScene built from its script has no UI node: 67 errors per gate and an orphaned panel each (.605).
	var ui := get_node_or_null("UI")
	if ui == null:
		return
	# Background panel for readability
	var panel = PanelContainer.new()
	panel.name = "SpeedPanel"
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = BattleUIManagerClass.AUTO_BADGE_LEFT
	panel.offset_right = BattleUIManagerClass.AUTO_BADGE_RIGHT
	panel.offset_top = BattleUIManagerClass.AUTO_BADGE_BOTTOM + 4.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN  # wider labels (16x-64x) grow left, never into the PARTY panel
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.5)
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	panel.add_theme_stylebox_override("panel", style)
	var row: HFlowContainer = _ui_manager.party_header_row() if _ui_manager else null
	if row:
		panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		row.add_child(panel)
	else:
		ui.add_child(panel)

	_speed_indicator = RichTextLabel.new()
	_speed_indicator.name = "SpeedIndicator"
	_speed_indicator.bbcode_enabled = true
	_speed_indicator.fit_content = true
	_speed_indicator.scroll_active = false
	_speed_indicator.custom_minimum_size = Vector2(80, 24)
	_speed_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# In the PARTY header's wrapping row a wrapping label is squeezed to one glyph a line at large Text Sizes.
	_speed_indicator.autowrap_mode = TextServer.AUTOWRAP_OFF

	# Style it
	_speed_indicator.add_theme_font_size_override("normal_font_size", TextScale.scaled(16))

	panel.add_child(_speed_indicator)

	# Battle counter (shown during autogrind)
	_battle_counter_label = RichTextLabel.new()
	_battle_counter_label.name = "BattleCounter"
	_battle_counter_label.bbcode_enabled = true
	_battle_counter_label.fit_content = true
	_battle_counter_label.scroll_active = false
	_battle_counter_label.custom_minimum_size = Vector2(120, 24)
	_battle_counter_label.add_theme_font_size_override("normal_font_size", TextScale.scaled(14))
	_battle_counter_label.position = Vector2(8, 34)
	_battle_counter_label.visible = false
	ui.add_child(_battle_counter_label)

	_update_speed_indicator()


func _update_speed_indicator() -> void:
	"""Update the speed indicator display with stylish BBCode"""
	if not _speed_indicator:
		return

	var speed_label = BATTLE_SPEED_LABELS[_battle_speed_index]
	var text = ""

	## Keyed by the rung's LABEL, not its index: the 2.5x rung (.808) shifted every index from 4x up, so each wore the next-slower look and 64x had none.
	match speed_label:
		"1x":  # slow (pale grey-cyan)
			text = "[color=#7a9a9a]▸[/color] [color=#cfdede]%s[/color] [color=#5a7a7a]◂[/color]" % speed_label
		"1.5x":  # normal (white/cyan) — the default
			text = "[color=#88cccc]▸[/color] [color=#ffffff]%s[/color] [color=#66aaaa]◂[/color]" % speed_label
		"2x":  # brisk (green)
			text = "[color=#66cc88]▸▸[/color] [color=#88ffaa]%s[/color] [color=#44aa66]◂◂[/color]" % speed_label
		"2.5x":  # quick (yellow-green), between brisk and fast
			text = "[color=#99bb55]▸▸[/color] [color=#ccee66]%s[/color] [color=#779933]◂◂[/color]" % speed_label
		"4x":  # fast (yellow)
			text = "[color=#ccaa44]▸▸[/color] [color=#ffcc00]%s[/color] [color=#aa8822]◂◂[/color]" % speed_label
		"8x":  # turbo (orange)
			text = "[color=#cc6622]▸▸▸[/color] [color=#ff6600]%s[/color] [color=#aa4400]◂◂◂[/color]" % speed_label
		"16x":  # extreme (red)
			text = "[color=#cc2222]▸▸▸▸[/color] [color=#ff3300]%s[/color] [color=#aa1100]◂◂◂◂[/color]" % speed_label
		"32x":  # very extreme (magenta)
			text = "[color=#cc22cc]▸▸▸▸▸[/color] [color=#ff00ff]%s[/color] [color=#aa00aa]◂◂◂◂◂[/color]" % speed_label
		"64x":  # maximum (bright magenta). Five arrows like 32x: a sixth pair wrapped the PARTY header at 100% and pushed the panel down (struktured 2026-11-07)
			text = "[color=#ff22ff]▸▸▸▸▸[/color] [color=#ff44ff]%s[/color] [color=#cc00cc]◂◂◂◂◂[/color]" % speed_label
		_:
			## An eighth tier would render BLANK here, not wrong: no arm sets `text`, so the readout
			## empties while the battle genuinely runs faster. Degrade to the plain label instead --
			## losing the colour ramp is survivable, losing the number is the bug struktured reported.
			push_warning("[BATTLE] speed %s (index %d) has no readout arm; falling back to the bare label" % [speed_label, _battle_speed_index])
			text = "[color=#ffffff]%s[/color]" % speed_label

	if turbo_mode:
		text += " [color=#ff4444]TURBO[/color]"

	_speed_indicator.text = text

	if turbo_mode:
		if _speed_indicator:
			_speed_indicator.add_theme_font_size_override("normal_font_size", TextScale.scaled(22))
			_speed_indicator.custom_minimum_size = Vector2(160, 32)
	else:
		if _speed_indicator:
			_speed_indicator.add_theme_font_size_override("normal_font_size", TextScale.scaled(16))
			_speed_indicator.custom_minimum_size = Vector2(maxf(80.0, speed_readout_width()), 24)


## The widest rung's readout at the current Text Size: every rung reserves it, so changing speed can never re-flow the PARTY header.
func speed_readout_width() -> float:
	if _speed_indicator == null:
		return 0.0
	var font: Font = _speed_indicator.get_theme_font("normal_font")
	var px: int = TextScale.scaled(16)
	var widest := 0.0
	for i in BATTLE_SPEED_LABELS.size():
		var plain := "%s %s %s" % [_speed_arrows(i, "▸"), BATTLE_SPEED_LABELS[i], _speed_arrows(i, "◂")]
		widest = maxf(widest, font.get_string_size(plain, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	return ceilf(widest) + 4.0


## Arrows each rung draws either side of its label, keyed by LABEL like _update_speed_indicator's arms; a rung with no row draws none.
const SPEED_ARROW_COUNTS := {"1x": 1, "1.5x": 1, "2x": 2, "2.5x": 2, "4x": 2, "8x": 3, "16x": 4, "32x": 5, "64x": 5}


static func _speed_arrows(index: int, glyph: String) -> String:
	if index < 0 or index >= BATTLE_SPEED_LABELS.size():
		return ""
	return glyph.repeat(int(SPEED_ARROW_COUNTS.get(BATTLE_SPEED_LABELS[index], 0)))


func _create_dialogue_system() -> void:
	"""Create battle dialogue overlay"""
	_battle_dialogue = BattleDialogueClass.new()
	_battle_dialogue.dialogue_finished.connect(_on_dialogue_finished)
	add_child(_battle_dialogue)


func _on_dialogue_finished() -> void:
	"""Handle dialogue completion - resume battle"""
	# Only the pre-battle intro sets this. low_hp and defeat share the signal and must not call start_battle.
	var start_fight: bool = _waiting_for_dialogue
	_waiting_for_dialogue = false
	_boss_line_seen_ms = 0
	# Re-show the command menu the dialogue hid — only mid-selection (never resurrect it over a victory screen).
	if BattleManager and BattleManager.is_selecting():
		set_command_menu_visible(true)
	if start_fight:
		_start_battle_after_dialogue()


## Boss speech owns the screen: hide the command menu so A unambiguously advances the dialogue (struktured 2026-08-15, mage duel vs Prismatic Construct).
func _show_boss_dialogue(speaker: String, lines: Array) -> void:
	set_command_menu_visible(false)
	_battle_dialogue.set_party(party_members)
	_battle_dialogue.show_boss_intro(speaker, lines, _boss_monster_id())


func _show_boss_intro_dialogue() -> void:
	"""Show boss intro dialogue if available"""
	if _boss_dialogue_data.has("intro") and _boss_dialogue_data["intro"].size() > 0:
		_waiting_for_dialogue = true
		_battle_dialogue.set_party(party_members)
		_battle_dialogue.show_boss_intro(_get_boss_intro_speaker(), _boss_dialogue_data["intro"], _boss_monster_id())
		_mark_pool_intro_shown()


## A non-boss enemy that speaks this fight's lines: a field elite, or a pool monster at first sighting.
func _is_dialogue_speaker(enemy: Node) -> bool:
	return enemy.has_meta("field_elite_speaker") or enemy.has_meta("pool_intro_speaker")


## The heard-flag is written when the panel shows, so a sighting in autogrind or a scan never spends the line.
func _mark_pool_intro_shown() -> void:
	var speaker: Node = _boss_combatant()
	if speaker and speaker.has_meta("pool_intro_speaker") and not autogrind_console_mode:
		GameState.mark_pool_intro_heard(str(speaker.get_meta("monster_type", "")))


func _get_boss_intro_speaker() -> String:
	# Prefer the actual boss combatant name over the generic "Boss" placeholder.
	var boss: Node = _boss_combatant()
	return boss.combatant_name if boss else "Boss"


## The monster id the boss's speech is drawn from — the same enemy _get_boss_intro_speaker names.
func _boss_monster_id() -> String:
	var boss: Node = _boss_combatant()
	return str(boss.get_meta("monster_type", "")) if boss else ""


func _boss_combatant() -> Node:
	var lead: Node = _lead_boss()
	if lead:
		return lead
	for enemy in test_enemies:
		if enemy and is_instance_valid(enemy) and enemy.has_meta("is_boss"):
			return enemy
	for enemy in test_enemies:
		if enemy and is_instance_valid(enemy) and _is_dialogue_speaker(enemy):
			return enemy
	if test_enemies.size() > 0 and is_instance_valid(test_enemies[0]):
		return test_enemies[0]
	return null


func _start_battle_after_dialogue() -> void:
	"""Start the battle after dialogue is finished"""
	## The confirm that dismisses an intro can arrive AFTER the battle it was introducing has
	## already ended, and this is the only path left that starts a battle from the scene's own
	## arrays — so it restarted a finished one against freed enemies. _waiting_for_dialogue is a
	## one-way latch, so clearing it at battle end is not enough on its own: anything that ends a
	## battle before its intro is dismissed arms this again.
	if _battle_ended:
		push_warning("[BATTLE] intro confirm arrived after the battle ended — not restarting it")
		return
	for enemy in test_enemies:
		if not is_instance_valid(enemy):
			push_warning("[BATTLE] intro confirm arrived with a freed enemy — not starting a battle")
			return
	for member in party_members:
		if not is_instance_valid(member):
			push_warning("[BATTLE] intro confirm arrived with a freed party member — not starting a battle")
			return
	BattleManager.start_battle(_players_for_battle(), test_enemies)


func _toggle_battle_speed() -> void:
	"""One rung up the speed ladder, wrapping from the fastest to the slowest."""
	_apply_battle_speed_index((_battle_speed_index + 1) % BATTLE_SPEEDS.size())


## One rung DOWN, clamped: at the slowest a hold changes nothing and says so.
func _slow_battle_speed() -> void:
	if _battle_speed_index <= 0:
		SoundManager.play_ui("menu_error")
		log_aside("[color=gray]Battle speed: %s is the slowest[/color]" % BATTLE_SPEED_LABELS[_battle_speed_index])
		return
	_apply_battle_speed_index(_battle_speed_index - 1)


## The speed button's press and release. A tap steps up on RELEASE; a hold steps down ONCE when it reaches
## SPEED_HOLD_MS (in _process), and its release then does nothing, so one press is never both.
func _speed_button(pressed: bool) -> void:
	if pressed:
		if _speed_hold_start_ms < 0:
			_speed_hold_start_ms = Time.get_ticks_msec()
			_speed_hold_fired = false
		return
	if _speed_hold_start_ms < 0:
		return
	var held: int = Time.get_ticks_msec() - _speed_hold_start_ms
	var fired: bool = _speed_hold_fired
	_speed_hold_start_ms = -1
	_speed_hold_fired = false
	if fired:
		return
	if held >= SPEED_HOLD_MS:
		_slow_battle_speed()
	else:
		_toggle_battle_speed()


## On a phone the hint bar has nothing to add, so it goes and the log strip takes its room; a queue readout brings it back.
var _hint_bar_yields := false

func _let_the_touch_buttons_speak() -> void:
	if not RealPads.touch_pad and not _hint_bar_yields:
		return
	var bar := get_node_or_null("UI/InputHintBar") as CanvasItem
	var label := bar.get_node_or_null("HintLabel") as Label if bar else null
	if label == null or _hud_retired:
		return
	var yields := RealPads.touch_only() and label.text == ""
	if yields != _hint_bar_yields:
		_hint_bar_yields = yields
		bar.visible = not yields


func _tick_speed_hold() -> void:
	if _speed_hold_start_ms < 0 or _speed_hold_fired:
		return
	if Time.get_ticks_msec() - _speed_hold_start_ms >= SPEED_HOLD_MS:
		_speed_hold_fired = true
		_slow_battle_speed()


## Focus out clears key state but sends NO release, so an armed hold would slow the battle and eat the next tap: drop it.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_speed_hold_start_ms = -1
		_speed_hold_fired = false


## The ONE writer of the persisted speed: the tap, the hold and any later caller all land here.
func _apply_battle_speed_index(index: int) -> void:
	_battle_speed_index = index
	var speed = BATTLE_SPEEDS[_battle_speed_index]
	# Options reads default_battle_speed; battle start applies this index. Same speed.
	if GameState and "default_battle_speed" in GameState:
		GameState.default_battle_speed = speed
	_set_battle_time_scale(speed)
	_update_speed_indicator()
	_animate_speed_change()
	SoundManager.play_ui("speed_change")
	log_aside("[color=gray]Battle speed: %s[/color]" % BATTLE_SPEED_LABELS[_battle_speed_index])
	## ASK Win98Menu, do not restate: speed is raw JOY_BUTTON_Y with no InputMap action, and that file
	## is where the pad/keyboard decision already lives — "X" is Nintendo-only and ✕ is Cancel on a DualSense.
	if Win98Menu.remote_only():
		return  # its row in the battle menu says how
	_show_hint("speed_toggle", "Tap %s for a faster battle, hold it for a slower one. Higher speeds skip animations for faster grinding." % Win98MenuClass.speed_hint(),
		"Tap %s: faster. Hold: slower." % Win98MenuClass.speed_hint())


func _animate_speed_change() -> void:
	"""Pop animation on the speed indicator when toggled"""
	var panel = $UI.find_child("SpeedPanel", true, false)
	if not panel:
		return
	# Scale pop: 1.0 -> 1.25 -> 1.0, around the TOP-RIGHT corner: the default top-left pivot swelled it into the PARTY panel.
	panel.pivot_offset = Vector2(panel.size.x, 0.0)
	var tween = create_tween()
	tween.tween_property(panel, "scale", Vector2(1.25, 1.25), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(panel, "scale", Vector2(1.0, 1.0), 0.12)
	# struktured 2026-07-17: "battle speed should forever be visible" — the old 1x auto-fade to 0.3 alpha read as the indicator disappearing. Full opacity, always.
	panel.modulate.a = 1.0


# Duplicate _input function removed - merged with the one at line 2250


func _repeat_previous_actions() -> void:
	"""Repeat all players' previous turn actions (Y button)"""
	var is_in_selection = BattleManager.current_state == BattleManager.BattleState.SELECTION_PHASE or \
						  BattleManager.current_state == BattleManager.BattleState.PLAYER_SELECTING
	## The bar advertises Repeat at all times, so every refusal must reach the LOG, not just stdout.
	if not is_in_selection:
		log_message("[color=gray]Repeat only works while you are choosing actions.[/color]")
		_repeat_cue(false)
		return
	if BattleManager.repeat_previous_actions():
		_close_win98_menu()
		log_aside("[color=yellow]>>> Repeating previous actions![/color]")
		_repeat_cue(true)
	else:
		var why: String = str(BattleManager.last_repeat_refusal)
		log_message("[color=gray]%s[/color]" % (why if why != "" else "Repeat is not available right now."))
		_repeat_cue(false)


## Repeat answered only in the log; a press is now heard too: the replay figure when it queues, "can't do that" when it declines.
const REPEAT_SFX := "repeat_turn"


func _repeat_cue(accepted: bool) -> void:
	SoundManager.play_ui(REPEAT_SFX if accepted else "menu_error")


## Two ranks spaced by the members' measured widths, so a wide sheet pushes its neighbours apart ("rogue/bard stacked", 2026-11-01).
func _layout_party_ranks() -> void:
	_party_rank_x.clear()
	_party_lift.clear()
	var n := party_sprite_nodes.size()
	var panel := get_node_or_null("UI/PartyStatusPanel") as Control
	if n == 0 or panel == null or not panel.is_visible_in_tree():
		return
	var w: Array[float] = []
	for sprite in party_sprite_nodes:
		var fig := AdvanceAuraClass.figure_rect_in_sprite(sprite, &"idle") if is_instance_valid(sprite) else Rect2()
		w.append(fig.size.x if fig.size.x > 0.0 else 120.0)
	# One front column, set back by its widest neighbouring pair: per-member offsets put the Rogue nearer the back rank.
	var d := 0.0
	for i in range(0, n, 2):
		for j in [i - 1, i + 1]:
			if j >= 0 and j < n:
				d = maxf(d, (w[i] + w[j]) * 0.5 + PARTY_RANK_GAP)
	var centre: Array[float] = []
	for i in n:
		centre.append(-d if i % 2 == 0 else 0.0)
	var max_dx := 0.0
	for f in PartyFormation.size():
		for i in n:
			max_dx = maxf(max_dx, _get_formation_offset(i, n, f).x)
	var reach := -INF
	for i in n:
		reach = maxf(reach, centre[i] + w[i] * 0.5)
	var shift := panel.get_global_rect().position.x - PARTY_PANEL_GAP - max_dx - reach
	for i in n:
		_party_rank_x.append(centre[i] + shift)
	_seat_above_the_log(n)


## struktured 2026-12-23, on the log strip: "concerned the bard might lose real estate". When the lowest feet would stand behind it, the
## formation closes up from its top member down, by what it needs and no more: a share fit for Spread piled the V's Cleric onto its Mage.
const LOG_STRIP_FEET_GAP := 4.0
## Two members of one rank (every second one) never stand closer than this, even if some boot stays behind the strip.
const SAME_RANK_MIN_Y := 178.0
const FORMATION_MIN_KEEP := 0.4
var _party_lift: Array[float] = []

func _seat_above_the_log(n: int) -> void:
	_party_lift.clear()
	if _log_strip != null and is_instance_valid(_log_strip) and not _log_strip.keeps_its_place_under_a_menu():
		return  # large text: a party moved either way left two heroes' menus a single row, so it keeps its slots
	var ys := _formation_ys(n, -1)
	if n == 0 or ys.max() <= ys.min():
		return
	var top: float = maxf(ys.min(), _highest_seat())
	var low: float = maxf(ys.max(), top)
	if _log_strip != null and is_instance_valid(_log_strip) and _log_strip_is_wanted():
		low = minf(ys.max(), _log_strip.highest_top() - LOG_STRIP_FEET_GAP - PARTY_FEET_BELOW_SLOT)
	if is_equal_approx(top, ys.min()) and low >= ys.max():
		return
	## Never folded flat or turned over: a pair has no one of its own rank to hold it apart (cowir-battle).
	var keep: float = clampf((low - top) / (ys.max() - ys.min()), FORMATION_MIN_KEEP, 1.0)
	for i in range(2, n):
		var apart: float = absf(ys[i] - ys[i - 2])
		if apart > 0.0:
			keep = maxf(keep, minf(1.0, SAME_RANK_MIN_Y / apart))
	## Room is short at both ends: the head gives way before the feet.
	top = minf(top, low - keep * (ys.max() - ys.min())) if low < ys.max() else top
	top = maxf(top, ys.min())
	for y in ys:
		_party_lift.append(y - (top + (y - ys.min()) * keep))


## The highest slot whose member still shows a face under the round line (Spread seated the Fighter with his head behind it, cowir-music).
const HEAD_ROOM := 4.0

func _highest_seat() -> float:
	var banner: Rect2 = reserved_rect()
	if not banner.has_area() or party_sprite_nodes.is_empty() or not is_instance_valid(party_sprite_nodes[0]):
		return -INF
	var figure: Rect2 = AdvanceAuraClass.figure_rect_in_sprite(party_sprite_nodes[0], &"idle")
	return banner.end.y + HEAD_ROOM + figure.size.y - PARTY_FEET_BELOW_SLOT


func _formation_ys(n: int, formation: int) -> Array:
	var out: Array = []
	for i in n:
		var y: float = party_positions[i].global_position.y if i < party_positions.size() else 100.0 + i * 100
		out.append(y + _get_formation_offset(i, party_members.size(), formation).y)
	return out


## Where member i rests: its slot, raised when the log strip needs the ground.
func _party_home(i: int) -> Vector2:
	return _party_slot(i) - Vector2(0.0, _party_lift[i] if i < _party_lift.size() else 0.0)


## Its rank's x (body-centred), the marker's y, the formation's offset, feet on the slot line.
func _party_slot(i: int) -> Vector2:
	var sprite = party_sprite_nodes[i]
	var base: Vector2 = party_positions[i].global_position if i < party_positions.size() else Vector2(600, 100 + i * 100)
	if i < _party_rank_x.size():
		var fig := AdvanceAuraClass.figure_rect_in_sprite(sprite, &"idle")
		base.x = _party_rank_x[i] - (fig.position.x + fig.size.x * 0.5)
	base += _get_formation_offset(i, party_members.size())
	base.y += party_feet_correction(sprite)
	return base


var _party_relayout_queued := false


## The PARTY panel grows LEFT, so its new position can land after `resized`; re-seat once, next frame, from final values.
func _queue_party_relayout() -> void:
	if _party_relayout_queued:
		return
	_party_relayout_queued = true
	call_deferred("_run_party_relayout")


func _run_party_relayout() -> void:
	_party_relayout_queued = false
	if is_inside_tree():
		_place_party(true)
		_seat_enemies_above_the_log()
		_compact_party_panel()


## The PARTY panel's floor: just above the hint bar when it shows, else the screen's bottom edge.
func party_panel_floor_y() -> float:
	var hint := get_node_or_null("UI/InputHintBar") as Control
	if hint and hint.is_visible_in_tree():
		return hint.get_global_rect().position.y - 4.0
	return get_viewport().get_visible_rect().size.y - 4.0


var _party_compacting := false
## Frames a compaction step waits before the panel is measured: a Container resizes on the frame after its rows change.
const PARTY_COMPACT_SETTLE_FRAMES := 2


## Drops one compaction tier per SETTLED layout while the panel overruns its floor; measuring the frame a row changed read the old height.
func _compact_party_panel() -> void:
	if _party_compacting or _ui_manager == null or not is_inside_tree():
		return
	_party_compacting = true
	_party_compact_wait = PARTY_COMPACT_SETTLE_FRAMES
	_party_compact_tree = get_tree()
	_party_compact_tree.process_frame.connect(_compact_party_panel_tick)


var _party_compact_wait := 0
var _party_compact_tree: SceneTree = null


## One settled frame of compaction; Godot drops this connection when the scene is freed, so nothing resumes on a dead scene.
func _compact_party_panel_tick() -> void:
	if not is_inside_tree():
		_stop_party_compaction()
		return
	_party_compact_wait -= 1
	if _party_compact_wait > 0:
		return
	var panel := get_node_or_null("UI/PartyStatusPanel") as Control
	if panel == null or _ui_manager == null or not _ui_manager.compact_party_panel_step(panel.get_global_rect().end.y, party_panel_floor_y()):
		_stop_party_compaction()
		return
	_party_compact_wait = PARTY_COMPACT_SETTLE_FRAMES


func _stop_party_compaction() -> void:
	if _party_compact_tree != null and _party_compact_tree.process_frame.is_connected(_compact_party_panel_tick):
		_party_compact_tree.process_frame.disconnect(_compact_party_panel_tick)
	_party_compact_tree = null
	_party_compacting = false


## Lays the party out and seats every member at its home: battle start, a formation change, the PARTY panel resizing.
func _place_party(animate: bool) -> void:
	_layout_party_ranks()
	for i in party_sprite_nodes.size():
		var sprite = party_sprite_nodes[i]
		if not is_instance_valid(sprite):
			continue
		var home := _party_home(i)
		var rest := home + (_stepped_out_shift if i == _stepped_out_idx else Vector2.ZERO)
		sprite.set_meta("home_position", home)
		if i < _party_base_positions.size():
			_party_base_positions[i] = home
		else:
			_party_base_positions.append(home)
		# Animated re-seats outlast ACTIVE_PC_STEP_TWEEN_TIME: a step tween aimed at the old layout must not finish last.
		if animate:
			create_tween().tween_property(sprite, "position", rest, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			sprite.position = rest


## An enemy whose name and HP bar would sit behind the log strip stands a little higher. Both are children of its sprite.
## Runs again whenever the layout settles, so it works from the rest it lifted, never from where a lunge or the idle sway has the sprite.
const ENEMY_BAR_BELOW_NAME := 10.0
const ENEMY_MAX_LIFT := 40.0

func _seat_enemies_above_the_log() -> void:
	if _log_strip == null or not is_instance_valid(_log_strip) or not _log_strip_is_wanted():
		return
	var ground: float = _log_strip.highest_top() - 2.0
	for sprite in enemy_sprite_nodes:
		var plate := sprite.get_node_or_null("NamePlate") as Control if is_instance_valid(sprite) else null
		if plate == null or not sprite.has_meta("home_position"):
			continue
		var rest: Vector2 = sprite.get_meta("home_position")
		## Its own ground: the rest before our lift, unless something else has moved it since.
		var lifted: Vector2 = sprite.get_meta("log_lifted_to", Vector2.INF)
		var from: Vector2 = sprite.get_meta("log_lifted_from") if rest == lifted else rest
		var below: float = (plate.position.y + plate.size.y * plate.scale.y) * sprite.scale.y + float(plate.get_meta(&"strip_lift", 0.0)) + float(plate.get_meta(&"stack_lift", 0.0)) + ENEMY_BAR_BELOW_NAME
		var parent_y: float = (sprite.get_parent() as Node2D).global_position.y if sprite.get_parent() is Node2D else 0.0
		var to: Vector2 = from - Vector2(0.0, clampf(parent_y + from.y + below - ground, 0.0, ENEMY_MAX_LIFT))
		if to == rest:
			continue
		sprite.set_meta("log_lifted_from", from)
		sprite.set_meta("log_lifted_to", to)
		if absf(sprite.position.x - rest.x) < 1.0 and absf(sprite.position.y - rest.y) < ENEMY_AT_REST_SWAY:
			sprite.position += to - rest
		_set_enemy_rest(sprite, to)


## More than this from its rest and an enemy is lunging, not swaying; its own tween takes it home.
const ENEMY_AT_REST_SWAY := 8.0


func _shift_area(area: Control, dx: float) -> void:
	# A scene built from its script alone has no areas; _ready must go on past this line as it did before.
	if area == null:
		return
	area.offset_left += dx
	area.offset_right += dx

func _start_test_battle() -> void:
	"""Start a test battle with sprite display"""
	log_aside("[color=cyan]=== COWARDLY IRREGULAR ===[/color]")
	log_aside("[color=yellow]Battle Start![/color]")

	# Use external party if provided, otherwise create default party
	if not _has_external_party:
		_create_default_party()

	# Create test enemies (1-3 random enemies)
	_spawn_enemies()

	# Connect party member signals
	for i in range(party_members.size()):
		var member = party_members[i]
		if not member.hp_changed.is_connected(_on_party_hp_changed):
			member.hp_changed.connect(_on_party_hp_changed.bind(i))
		if not member.ap_changed.is_connected(_on_party_ap_changed):
			member.ap_changed.connect(_on_party_ap_changed.bind(i))
		if not member.status_added.is_connected(_on_status_added):
			member.status_added.connect(_on_status_added.bind(member))
		if not member.status_removed.is_connected(_on_status_removed):
			member.status_removed.connect(_on_status_removed.bind(member))
		## Tick 143: spawn damage/heal popups on status-effect ticks
		## (poison/burn/regen). Without this the HP bar dropped but no
		## floating number appeared, so status ticks felt invisible.
		if not member.status_tick_damage.is_connected(_on_status_tick_damage):
			member.status_tick_damage.connect(_on_status_tick_damage.bind(member))
		if not member.status_tick_heal.is_connected(_on_status_tick_heal):
			member.status_tick_heal.connect(_on_status_tick_heal.bind(member))

	# Create sprites
	_create_battle_sprites()

	# Check for boss dialogue - if present, show it before starting battle
	if _boss_dialogue_data.has("intro") and _boss_dialogue_data["intro"].size() > 0:
		_show_boss_intro_dialogue()
	else:
		# Start battle immediately
		BattleManager.start_battle(_players_for_battle(), test_enemies)


func _create_default_party() -> void:
	"""Create default party for standalone mode"""
	party_members.clear()

	# Create Hero (Fighter)
	var hero = Combatant.new()
	hero.initialize({
		"name": "Hero",
		"max_hp": 150,
		"max_mp": 50,
		"attack": 25,
		"defense": 15,
		"magic": 12,
		"speed": 12
	})
	add_child(hero)
	JobSystem.assign_job(hero, "fighter")
	EquipmentSystem.equip_weapon(hero, "iron_sword")
	EquipmentSystem.equip_armor(hero, "leather_armor")
	EquipmentSystem.equip_accessory(hero, "power_ring")
	hero.learn_passive("weapon_mastery")
	hero.learn_passive("hp_boost")
	PassiveSystem.ensure_equipped(hero, "weapon_mastery")
	PassiveSystem.ensure_equipped(hero, "hp_boost")
	hero.add_item("potion", 5)
	hero.add_item("hi_potion", 2)
	hero.add_item("ether", 3)
	hero.add_item("phoenix_down", 1)
	party_members.append(hero)

	# Create Mira (Cleric)
	var mira = Combatant.new()
	mira.initialize({
		"name": "Mira",
		"max_hp": 100,
		"max_mp": 120,
		"attack": 10,
		"defense": 12,
		"magic": 28,
		"speed": 14
	})
	add_child(mira)
	JobSystem.assign_job(mira, "cleric")
	EquipmentSystem.equip_weapon(mira, "oak_staff")
	EquipmentSystem.equip_armor(mira, "cloth_robe")
	EquipmentSystem.equip_accessory(mira, "magic_ring")
	mira.learn_passive("magic_boost")
	mira.learn_passive("mp_boost")
	PassiveSystem.ensure_equipped(mira, "magic_boost")
	PassiveSystem.ensure_equipped(mira, "mp_boost")
	mira.autobattle_locked = true
	party_members.append(mira)

	# Create Zack (Rogue)
	var zack = Combatant.new()
	zack.initialize({
		"name": "Zack",
		"max_hp": 90,
		"max_mp": 40,
		"attack": 18,
		"defense": 10,
		"magic": 8,
		"speed": 22
	})
	add_child(zack)
	JobSystem.assign_job(zack, "rogue")
	EquipmentSystem.equip_weapon(zack, "iron_dagger")
	EquipmentSystem.equip_armor(zack, "thief_garb")
	EquipmentSystem.equip_accessory(zack, "speed_boots")
	zack.learn_passive("critical_strike")
	zack.learn_passive("speed_boost")
	PassiveSystem.ensure_equipped(zack, "critical_strike")
	PassiveSystem.ensure_equipped(zack, "speed_boost")
	zack.autobattle_locked = true
	party_members.append(zack)

	# Create Vex (Mage)
	var vex = Combatant.new()
	vex.initialize({
		"name": "Vex",
		"max_hp": 80,
		"max_mp": 300,
		"attack": 8,
		"defense": 8,
		"magic": 35,
		"speed": 12
	})
	add_child(vex)
	JobSystem.assign_job(vex, "mage")
	EquipmentSystem.equip_weapon(vex, "shadow_rod")
	EquipmentSystem.equip_armor(vex, "dark_robe")
	EquipmentSystem.equip_accessory(vex, "mp_amulet")
	vex.learn_passive("magic_boost")
	vex.learn_passive("mp_efficiency")
	PassiveSystem.ensure_equipped(vex, "magic_boost")
	PassiveSystem.ensure_equipped(vex, "mp_efficiency")
	vex.autobattle_locked = true
	party_members.append(vex)

	var bard = Combatant.new()
	bard.initialize({
		"name": "Bard",
		"max_hp": 95,
		"max_mp": 90,
		"attack": 12,
		"defense": 9,
		"magic": 22,
		"speed": 16
	})
	add_child(bard)
	JobSystem.assign_job(bard, "bard")
	EquipmentSystem.equip_weapon(bard, "piano_scythe")
	EquipmentSystem.equip_armor(bard, "cloth_robe")
	EquipmentSystem.equip_accessory(bard, "magic_ring")
	bard.learn_passive("magic_boost")
	bard.learn_passive("mp_boost")
	PassiveSystem.ensure_equipped(bard, "magic_boost")
	PassiveSystem.ensure_equipped(bard, "mp_boost")
	bard.autobattle_locked = true
	party_members.append(bard)


## Monster type constants (delegated to BattleEnemySpawner)
var MONSTER_TYPES: Array:
	get: return BattleEnemySpawnerClass.MONSTER_TYPES


## Spawn methods (delegated to BattleEnemySpawner)
func _spawn_enemies() -> void:
	_enemy_spawner.spawn_enemies()

func _spawn_from_data(enemy_data_array: Array) -> void:
	_enemy_spawner.spawn_from_data(enemy_data_array)

func _spawn_forced_enemies() -> void:
	_enemy_spawner.spawn_forced_enemies()

func _spawn_encounter_enemies() -> void:
	_enemy_spawner.spawn_encounter_enemies()

func _load_monsters_data() -> Dictionary:
	return _enemy_spawner.load_monsters_data()

func _spawn_miniboss() -> void:
	_enemy_spawner.spawn_miniboss()


func _create_battle_sprites() -> void:
	"""Create animated battle sprites (12-bit style)"""

	# Clear existing party sprites
	for sprite in party_sprite_nodes:
		if is_instance_valid(sprite):
			sprite.queue_free()
	party_sprite_nodes.clear()

	for animator in party_animators:
		if is_instance_valid(animator):
			animator.queue_free()
	party_animators.clear()

	# Clear existing enemy sprites
	for sprite in enemy_sprite_nodes:
		if is_instance_valid(sprite):
			sprite.queue_free()
	enemy_sprite_nodes.clear()

	## All three registries are keyed by the COMBATANT and hold nodes parented to a sprite that is now
	## freed — so they are emptied here and refilled by the two loops below (buff visuals by the
	## per-frame _update_buff_debuff_visuals). This is also the restart path's only cleanup:
	## _restart_battle frees the enemy Combatants themselves and ends by calling this function, so a
	## second clear there was measurably unobservable.
	## _buff_visual_nodes is the one with no other way out: _remove_buff_visual is only ever reached
	## for a combatant still in BattleManager's parties, so a replaced enemy is never visited again.
	_status_icon_containers.clear()
	_status_auras.clear()
	_enemy_hp_bars.clear()
	_buff_visual_nodes.clear()

	for animator in enemy_animators:
		if is_instance_valid(animator):
			animator.queue_free()
	enemy_animators.clear()

	# Clear idle position caches when rebuilding sprites
	_enemy_base_positions.clear()
	_party_base_positions.clear()
	_idle_time = 0.0

	# Create party member sprites
	for i in range(party_members.size()):
		var member = party_members[i]
		var sprite = AnimatedSprite2D.new()

		# Choose sprite based on job - SNES-style 32x48 sprites for all jobs
		var job_id = member.job.get("id", "fighter") if member.job else "fighter"
		var sec_job_id = member.secondary_job_id if member.secondary_job_id else ""
		var weapon_id = member.equipped_weapon if member.equipped_weapon else ""
		var armor_id = member.equipped_armor if member.equipped_armor else ""
		var accessory_id = member.equipped_accessory if member.equipped_accessory else ""
		var custom = member.get("customization") if "customization" in member else null
		var flash_mat: ShaderMaterial = BattleJuice.ensure_flash_material(sprite)
		sprite.sprite_frames = HybridSpriteLoaderClass.load_sprite_frames(
			custom, job_id, sec_job_id, weapon_id, armor_id, accessory_id)
		# The secondary shows on an artist sheet as a runtime lean of his named accent entries; his PNGs are never touched
		HybridSpriteLoaderClass.apply_secondary_accent(flash_mat, job_id, sec_job_id, JOB_QUIP_COLORS.get(sec_job_id, Color(0.8, 0.8, 0.8)))
		# Per-job display height targets (in pixels) for battle sprites.
		# PARTY_SPRITE_HEIGHT is the strict-5 base (210px, lowered from 280
		# per BDFFHD layout design). No further density scaling — the base
		# was tuned for the strict-5 layout directly.
		var _sprite_scale: float = party_sprite_scale(sprite.sprite_frames, job_id)
		sprite.scale = Vector2(_sprite_scale, _sprite_scale)
		sprite.set_meta("base_scale", sprite.scale)
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

		# Position based on current formation
		var base_pos = party_positions[i].global_position if i < party_positions.size() else Vector2(600, 100 + i * 100)
		var offset = _get_formation_offset(i, party_members.size())
		base_pos += offset
		base_pos.y += party_feet_correction(sprite)
		sprite.position = base_pos
		sprite.set_meta("home_position", base_pos)  # 2026-07-14: attack tweens target this so a party-attack against a monster still in its lunge-return tween lands where the monster WILL be (not chases its transient position, playtest bug)
		_party_base_positions.append(base_pos)

		# Procedural sprites are drawn facing right and need flip_h to face the
		# enemy line; artist sheets are already authored facing left and the
		# flip rotates them BACK to wrong-way. Detect via the same large-frame
		# heuristic used for scale (>128 px frame height = artist sheet).
		var _is_artist_sheet := false
		if sprite.sprite_frames and sprite.sprite_frames.has_animation(&"idle"):
			if sprite.sprite_frames.get_frame_count(&"idle") > 0:
				var _ft = sprite.sprite_frames.get_frame_texture(&"idle", 0)
				_is_artist_sheet = _ft != null and _ft.get_height() > 128
		# FACING decision — manifest "flip_h" wins; frame size is only the fallback convention.
		# Same seam as monster_faces_party: a re-export must not be able to reverse a job's facing.
		sprite.flip_h = HybridSpriteLoaderClass.job_faces_enemy(job_id, not _is_artist_sheet)
		sprite.play("idle")
		party_sprites.add_child(sprite)
		party_sprite_nodes.append(sprite)

		var animator = BattleAnimatorClass.new()
		animator.setup(sprite)
		animator.swing_budget_provider = swing_budget
		# Rest state follows the combatant: dead when down, weak below the danger line (strict <,
		# same beat as the low-HP quip), else idle. Leo's weak/dead sheets shipped for five jobs with
		# no player (struktured 2026-09-02: neither visible in the live build).
		var _rest_member = member
		animator.rest_state_provider = func() -> String:
			if _rest_member == null or not is_instance_valid(_rest_member):
				return "idle"
			if not _rest_member.is_alive:
				return "dead"
			if _rest_member.get_hp_percentage() < DANGER_HP_THRESHOLD * 100.0:
				return "weak"
			return "idle"
		add_child(animator)
		party_animators.append(animator)

		# No floating name label for party members — the PARTY panel already names them, and the label drifted off-sprite in the stacked formation (struktured cap 2026-08-15). Enemies keep theirs (targeting aid).

		# Setup status icons for this party member (the party stands right, facing left: evasion trails right)
		_setup_status_icons(member, sprite, 1.0)
	_place_party(false)

	# Create enemy sprites
	for i in range(test_enemies.size()):
		var enemy = test_enemies[i]

		var sprite = AnimatedSprite2D.new()
		# Choose sprite based on monster type ID stored in enemy
		var monster_id = enemy.get_meta("monster_type", "slime")
		BattleJuice.ensure_flash_material(sprite)
		sprite.sprite_frames = _get_monster_sprite_frames(monster_id)

		# Depth stagger: index 0 is closer (lower/larger), higher indices are farther
		# Y stagger: 0->+0px, 1->-15px, 2->-30px
		var enemy_y_stagger = float(i) * -15.0
		# Scale stagger: 0->1.0x, 1->0.95x, 2->0.9x
		var depth_scale = 1.0 - float(i) * 0.05
		# Per-frame-size bump: artist drops at <=128px get ENEMY_SCALE_BUMP so
		# they don't read as tiny next to proc-gen 256-frame monsters.
		var size_bump = 1.0
		var _small_frame := false
		if sprite.sprite_frames and sprite.sprite_frames.has_animation(&"idle"):
			if sprite.sprite_frames.get_frame_count(&"idle") > 0:
				var _enemy_ftex = sprite.sprite_frames.get_frame_texture(&"idle", 0)
				if _enemy_ftex:
					_small_frame = HybridSpriteLoader.monster_needs_scale_bump(
						_enemy_ftex.get_height(), ENEMY_SMALL_FRAME_THRESHOLD)
		# SIZING decision.
		if _small_frame:
			size_bump = ENEMY_SCALE_BUMP
		# FACING decision — separate on purpose. The manifest's "drawn_facing" (what the sheet's pixels show) decides, read
		# for the SHEET WORN (a world costume such as slime_suburban is its own row); frame size is only the fallback.
		sprite.flip_h = HybridSpriteLoader.monster_faces_party(HybridSpriteLoader.worn_sheet_id(sprite.sprite_frames, monster_id), _small_frame)
		var slot: int = formation_slot(i, test_enemies.size())
		var base_enemy_pos = enemy_positions[slot].global_position if slot < enemy_positions.size() else Vector2(200 + i * 100, 300)
		base_enemy_pos.y += enemy_y_stagger
		sprite.position = base_enemy_pos
		sprite.set_meta("home_position", base_enemy_pos)  # 2026-07-14: attack tweens read this so a hit landing while target is mid-return still aims for the settled home
		sprite.scale = Vector2(depth_scale * size_bump, depth_scale * size_bump)
		sprite.set_meta("base_scale", sprite.scale)
		_enemy_base_positions.append(base_enemy_pos)

		sprite.play("idle")
		$BattleField/EnemySprites.add_child(sprite)
		enemy_sprite_nodes.append(sprite)

		var animator = BattleAnimatorClass.new()
		animator.setup(sprite)
		animator.swing_budget_provider = swing_budget
		add_child(animator)
		enemy_animators.append(animator)

		# Add label with enemy name
		_add_sprite_label(sprite, enemy.combatant_name.to_upper(), 40.0)

		# Setup status icons for this enemy
		_setup_status_icons(enemy, sprite)

		# Add floating HP bar below enemy name
		_create_enemy_hp_bar(enemy, sprite)

		# Mouse click-to-target accessibility (added 2026-05-03 per a11y audit).
		# Wraps the sprite in an Area2D + RectangleShape2D so the user can click
		# directly on the enemy in addition to the popup menu. Only fires during
		# target selection (`is_selecting_target`); ignored otherwise. Uses
		# input_pickable for cleanest event routing.
		_add_enemy_click_target(sprite, i)
	_seat_enemies_above_the_log()


func _add_enemy_click_target(sprite: AnimatedSprite2D, enemy_idx: int) -> void:
	"""Wrap an enemy sprite in an Area2D so mouse clicks can pick it as a
	target during the target-selection phase. Click is ignored outside
	target selection (so wandering clicks during animations don't fire
	stale target selections).

	Sizing: clip to ~70% of the actual sprite frame (so adjacent staggered
	enemies don't have overlapping click areas) and let the parent sprite's
	scale transform apply. Pre-2026-05-04 the box was a fixed 100x110 which
	worked OK for the 144px proc-gen sprites (~70% fill) but felt cramped
	on 256px sprites (~40% fill of the visible silhouette).
	(Per accessibility audit: 'mouse + keyboard fully accessible'.)"""
	var area = Area2D.new()
	area.name = "ClickTarget"
	area.input_pickable = true
	# Layer 16 = a fresh, non-conflicting bit. We only care about input
	# pickability; Area2D collision_layer/mask aren't used here.
	area.collision_layer = 0
	area.collision_mask = 0
	sprite.add_child(area)

	var shape = CollisionShape2D.new()
	var rect = RectangleShape2D.new()
	# Read the frame size from the sprite's idle texture if available;
	# fall back to 100x110 if we can't introspect.
	var frame_w := 100.0
	var frame_h := 110.0
	if sprite.sprite_frames and sprite.sprite_frames.has_animation("idle"):
		var tex = sprite.sprite_frames.get_frame_texture("idle", 0)
		if tex:
			frame_w = float(tex.get_width()) * 0.70
			frame_h = float(tex.get_height()) * 0.78
	rect.size = Vector2(frame_w, frame_h)
	shape.shape = rect
	# Centered on the sprite (Sprite2D/AnimatedSprite2D are centered by default)
	shape.position = Vector2(0, 0)
	area.add_child(shape)

	# Click handler — fires only during target selection
	area.input_event.connect(func(_viewport, event: InputEvent, _shape_idx: int) -> void:
		if not is_selecting_target:
			return
		if not (event is InputEventMouseButton):
			return
		var mb := event as InputEventMouseButton
		if not (mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT):
			return
		# Build the same alive-enemies array the popup uses, then resolve
		# enemy_idx through it. (PopupMenu items are keyed by index in the
		# alive subset, not the full test_enemies array.)
		var alive_enemies := _get_alive_enemies()
		if enemy_idx >= test_enemies.size():
			return
		var clicked_enemy: Combatant = test_enemies[enemy_idx]
		if not clicked_enemy or not clicked_enemy.is_alive:
			return
		var alive_idx := alive_enemies.find(clicked_enemy)
		if alive_idx < 0:
			return
		# Close any popup menu we opened, then route through the same handler
		_cleanup_popup()
		is_selecting_target = false
		_on_target_selected(alive_idx, alive_enemies)
		get_viewport().set_input_as_handled()
	)

	# Hover feedback — highlight the enemy with a yellow tint when the
	# user hovers during target selection, so they can see which enemy
	# they'd hit before clicking. Restored on mouse_exited.
	# (Mild a11y polish 2026-05-04: helps users who can't easily see
	# the popup-menu's text-based highlight while their cursor is over
	# a sprite.)
	area.mouse_entered.connect(func() -> void:
		if not is_selecting_target:
			return
		if not is_instance_valid(sprite):
			return
		# Save original modulate once, then apply yellow tint
		if not sprite.has_meta("orig_modulate"):
			sprite.set_meta("orig_modulate", sprite.modulate)
		sprite.modulate = Color(1.4, 1.4, 0.7)
	)
	area.mouse_exited.connect(func() -> void:
		if not is_instance_valid(sprite):
			return
		if sprite.has_meta("orig_modulate"):
			sprite.modulate = sprite.get_meta("orig_modulate")
			sprite.remove_meta("orig_modulate")
	)


func _create_enemy_hp_bar(enemy: Combatant, sprite: AnimatedSprite2D) -> void:
	"""Create a small HP bar below the enemy sprite name label"""
	# Like the name above it, the bar undoes the sprite's scale: it read ~100px under Mordaine and a sliver under Pyrroth.
	var s := sprite.scale
	var unscale := Vector2(1.0 / maxf(absf(s.x), 0.01), 1.0 / maxf(absf(s.y), 0.01))
	var span := ENEMY_HP_BAR_SIZE * unscale
	# Placed FROM the name, which sits on the figure: a fixed (-20, 52) floated on any body whose feet were elsewhere.
	var at := Vector2(-span.x * 0.5, 52)
	var name_label := sprite.get_node_or_null("NameLabel") as Label
	if name_label:
		at = Vector2(name_label.position.x + name_label.size.x * name_label.scale.x * 0.5 - span.x * 0.5, name_label.position.y + name_label.get_minimum_size().y * name_label.scale.y + 2.0 * unscale.y)
	var bar_bg = ColorRect.new()
	bar_bg.color = Color(0.2, 0.1, 0.1, 0.7)
	bar_bg.size = ENEMY_HP_BAR_SIZE
	bar_bg.position = at
	bar_bg.scale = unscale
	bar_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite.add_child(bar_bg)

	# Chip-damage trail: pale bar that lags the fill so the lost chunk stays visible for a beat
	var bar_trail = ColorRect.new()
	bar_trail.color = Color(1.0, 0.72, 0.5, 0.65)
	bar_trail.size = ENEMY_HP_BAR_SIZE
	bar_trail.position = at
	bar_trail.scale = unscale
	bar_trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite.add_child(bar_trail)

	var bar_fill = ColorRect.new()
	bar_fill.color = _hp_ratio_color(float(enemy.current_hp) / float(maxi(1, enemy.max_hp)))  # the first update comes after a boss has finished talking
	bar_fill.size = ENEMY_HP_BAR_SIZE
	bar_fill.position = at
	bar_fill.scale = unscale
	bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite.add_child(bar_fill)

	_enemy_hp_bars[enemy] = {"bar_bg": bar_bg, "bar_trail": bar_trail, "bar_fill": bar_fill}


func _update_enemy_hp_bars() -> void:
	"""Update all enemy floating HP bars"""
	for enemy in _enemy_hp_bars:
		if not is_instance_valid(enemy):
			continue
		var bars = _enemy_hp_bars[enemy]
		var bar_fill: ColorRect = bars.get("bar_fill")
		if not bar_fill or not is_instance_valid(bar_fill):
			continue
		var ratio = float(enemy.current_hp) / float(max(1, enemy.max_hp))
		var target_w: float = ENEMY_HP_BAR_SIZE.x * ratio
		var bar_trail: ColorRect = bars.get("bar_trail")
		if _tier() == BattleJuice.Tier.OFF or not BattleJuice.flag("chip_hp_bars") or absf(bar_fill.size.x - target_w) < 0.5:
			bar_fill.size.x = target_w
			if bar_trail and is_instance_valid(bar_trail):
				bar_trail.size.x = target_w
		else:
			var ft = bars.get("fill_tween")
			if ft is Tween and ft.is_valid():
				ft.kill()
			var t1 = create_tween()
			t1.tween_property(bar_fill, "size:x", target_w, 0.15)
			bars["fill_tween"] = t1
			if bar_trail and is_instance_valid(bar_trail):
				var tt = bars.get("trail_tween")
				if tt is Tween and tt.is_valid():
					tt.kill()
				var t2 = create_tween()
				t2.tween_interval(0.30)
				t2.tween_property(bar_trail, "size:x", target_w, 0.35)
				bars["trail_tween"] = t2
		# Tick 230: floating enemy HP bar via AccessibilityPalette — color-blind mode swaps green/red to cyan/magenta, matching the SaveScreen + StatusMenu HP bar palette.
		bar_fill.color = _hp_ratio_color(ratio)


static func _hp_ratio_color(ratio: float) -> Color:
	if ratio > 0.5:
		return AccessibilityPalette.hp_high()
	return AccessibilityPalette.hp_mid() if ratio > 0.25 else AccessibilityPalette.hp_low()


## A defeated enemy's bar fades out and goes. The modulate fallback path hides the rects for free
## (children inherit modulate) but still leaks the registry entry _update_enemy_hp_bars walks.
func _retire_enemy_hp_bar(enemy: Combatant) -> void:
	if not _enemy_hp_bars.has(enemy):
		return
	var bars: Dictionary = _enemy_hp_bars[enemy]
	_enemy_hp_bars.erase(enemy)
	for key in ["fill_tween", "trail_tween"]:
		var running = bars.get(key)
		if running is Tween and running.is_valid():
			running.kill()
	for key in ["bar_bg", "bar_trail", "bar_fill"]:
		var piece = bars.get(key)
		if not is_instance_valid(piece) or not (piece is CanvasItem):
			continue
		var fade: Tween = piece.create_tween()  # dies with the rect a grind restart frees
		fade.tween_property(piece, "modulate:a", 0.0, ENEMY_HP_BAR_FADE)
		fade.tween_callback(piece.queue_free)


func _get_monster_sprite_frames(monster_id: String) -> SpriteFrames:
	"""Get the appropriate sprite frames for a monster type.

	Looks for a per-world variant first (e.g. slime_suburban when world
	suffix == "suburban"), falls back to the bare monster id, then to the
	procedural _MonsterSprites factory functions. Generic — any monster
	with <id>_<world> registered in sprite_manifest.json gets the variant
	automatically. Currently used by the 5 slime palette variants
	(suburban/steampunk/industrial/digital/abstract); base medieval skips
	the suffix branch since "slime_medieval" isn't registered.
	(2026-05-07: wire-up for cowir-sprites' feature/slime-world-variants.)"""
	## The sprite owner, not the audio autoload: during a battle play_music clears _current_area,
	## so audio's resolver falls through to a cache whose only writer is play_area_music.
	var world_suffix = HybridSpriteLoaderClass.current_world_suffix()
	## "medieval" is audio's word for world 1; the sheet vocabulary says "". Kept as a belt.
	if world_suffix != "" and world_suffix != "medieval":
		var variant_id = "%s_%s" % [monster_id, world_suffix]
		var variant_frames = HybridSpriteLoaderClass.load_monster_sprite_frames(variant_id, monster_id)
		if variant_frames:
			return variant_frames

	var external_frames = HybridSpriteLoaderClass.load_monster_sprite_frames(monster_id)
	if external_frames:
		return external_frames

	match monster_id:
		"slime":
			return BattleAnimatorClass.create_slime_sprite_frames()
		"skeleton":
			return BattleAnimatorClass.create_skeleton_sprite_frames()
		"ghost":
			return BattleAnimatorClass.create_specter_sprite_frames()
		"imp":
			return BattleAnimatorClass.create_imp_sprite_frames()
		"wolf":
			return BattleAnimatorClass.create_wolf_sprite_frames()
		"snake":
			return BattleAnimatorClass.create_viper_sprite_frames()
		"bat":
			return BattleAnimatorClass.create_bat_sprite_frames()
		"mushroom":
			return BattleAnimatorClass.create_fungoid_sprite_frames()
		"goblin":
			return BattleAnimatorClass.create_goblin_sprite_frames()
		"shadow_knight":
			return BattleAnimatorClass.create_shadow_knight_sprite_frames()
		"chancellor_mordaine":
			# Placeholder: reuse shadow_knight humanoid silhouette until
			# an artist sheet lands. Mordaine is a sorceress-usurper —
			# shadow_knight is the closest humanoid in MonsterSprites
			# (dark robes, vaguely armored). Falling back to slime via
			# the default branch would be visually nonsensical for the
			# W1 final boss. Re-tag for artist replacement: tier T1.
			return BattleAnimatorClass.create_shadow_knight_sprite_frames()
		"cave_troll":
			return BattleAnimatorClass.create_cave_troll_sprite_frames()
		"cave_rat_king":
			return BattleAnimatorClass.create_cave_rat_king_sprite_frames()
		"cave_rat":
			return BattleAnimatorClass.create_cave_rat_sprite_frames()
		"rat_guard":
			return BattleAnimatorClass.create_rat_guard_sprite_frames()
		"fire_dragon":
			return BattleAnimatorClass.create_fire_dragon_sprite_frames()
		"ice_dragon":
			return BattleAnimatorClass.create_ice_dragon_sprite_frames()
		"lightning_dragon":
			return BattleAnimatorClass.create_lightning_dragon_sprite_frames()
		"shadow_dragon":
			return BattleAnimatorClass.create_shadow_dragon_sprite_frames()
		"clockwork_sentinel":
			return BattleAnimatorClass.create_clockwork_sentinel_sprite_frames()
		"steam_rat":
			return BattleAnimatorClass.create_steam_rat_sprite_frames()
		"brass_golem":
			return BattleAnimatorClass.create_brass_golem_sprite_frames()
		"cog_swarm":
			return BattleAnimatorClass.create_cog_swarm_sprite_frames()
		"pipe_phantom":
			return BattleAnimatorClass.create_pipe_phantom_sprite_frames()
		"assembly_line_automaton":
			return BattleAnimatorClass.create_assembly_line_automaton_sprite_frames()
		"shift_supervisor":
			return BattleAnimatorClass.create_shift_supervisor_sprite_frames()
		"rust_elemental":
			return BattleAnimatorClass.create_rust_elemental_sprite_frames()
		"toxic_sludge":
			return BattleAnimatorClass.create_toxic_sludge_sprite_frames()
		"conveyor_gremlin":
			return BattleAnimatorClass.create_conveyor_gremlin_sprite_frames()
		# Suburban monsters (MonsterSpritesExtra)
		"new_age_retro_hippie":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_new_age_retro_hippie_sprite_frames()
		"spiteful_crow":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_spiteful_crow_sprite_frames()
		"skate_punk":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_skate_punk_sprite_frames()
		"unassuming_dog":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_unassuming_dog_sprite_frames()
		"cranky_lady":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_cranky_lady_sprite_frames()
		"abstract_art":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_abstract_art_sprite_frames()
		"runaway_dog":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_runaway_dog_sprite_frames()
		"couch_potato":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_couch_potato_sprite_frames()
		"mall_cop":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_mall_cop_sprite_frames()
		"prank_caller":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_prank_caller_sprite_frames()
		# Meta/Glitch monsters (MonsterSpritesExtra)
		"corrupted_sprite":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_corrupted_sprite_sprite_frames()
		"glitch_entity":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_glitch_entity_sprite_frames()
		"script_error":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_script_error_sprite_frames()
		"null_entity":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_null_entity_sprite_frames()
		"rogue_process":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_rogue_process_sprite_frames()
		"memory_leak":
			return load(BattleAnimatorClass.DRAWN_MONSTERS_EXTRA).create_memory_leak_sprite_frames()
		_:
			# Default to slime for unknown types
			return BattleAnimatorClass.create_slime_sprite_frames()


func _add_sprite_label(sprite: AnimatedSprite2D, text: String, fallback_drop: float) -> void:
	"""Add a name label under a sprite's figure, centred on its body"""
	var label = Label.new()
	label.name = "NameLabel"
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	# Seat on the FIGURE, not the frame. Its 114 monster sheets pad differently (feet 6-77px above the frame bottom, body up to 51px off centre) and ENEMY_SCALE_BUMP multiplies that 2.5x on every 128px sheet, so a frame-derived drop left the name nearer the monster BELOW it — and telling same-species monsters apart is the whole job.
	var drop: float = fallback_drop
	var centre_x: float = 0.0
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(&"idle") \
			and sprite.sprite_frames.get_frame_count(&"idle") > 0:
		var idle_tex = sprite.sprite_frames.get_frame_texture(&"idle", 0)
		if idle_tex:
			var fig: Rect2 = AdvanceAuraClass.figure_rect_of(idle_tex)
			drop = fig.end.y - float(idle_tex.get_height()) * 0.5 + NAME_LABEL_GAP
			centre_x = fig.get_center().x - float(idle_tex.get_width()) * 0.5
			# flip_h mirrors the drawn frame but not its children, so the body centre mirrors with it.
			if sprite.flip_h:
				centre_x = -centre_x
	label.add_theme_font_size_override("font_size", TextScale.scaled(NAME_LABEL_PX))
	# Tick 219: 1px outline + shadow — name labels sit below sprites on the Mode 7 floor and need edge protection vs grid lines (matches tick 218 contrast scheme, scaled down for 10pt).
	label.add_theme_constant_override("outline_size", 1)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	# Over every monster (z 0), under the damage popups (100+): a later-drawn neighbour hid "GOBLIN A" down to "GOBLI".
	label.z_index = NAME_LABEL_Z
	# Undo the sprite's scale: a child label grew with it, so Mordaine's name read ~25px into the log panel and Pyrroth's ~7px.
	var s := sprite.scale
	label.scale = Vector2(1.0 / maxf(absf(s.x), 0.01), 1.0 / maxf(absf(s.y), 0.01))
	sprite.add_child(label)
	# Sized and placed AFTER the add so the width is the clamped real one — an auto-width label at a fixed x put its own centre at x + width/2, which drifted right as the name got longer (BAT -10px, PYRROTH +50px).
	label.size = Vector2(NAME_LABEL_WIDTH, 0.0)
	label.position = Vector2(centre_x - label.size.x * label.scale.x * 0.5, drop)
	_add_name_plate(sprite, label)


## A plate behind the name, sized to the TEXT. The outline and shadow were sized against grid lines; a
## neighbour's body is a different problem — ENEMY_SCALE_BUMP draws a 256px bat 608px tall, so SLIME's
## name landed on the bat's wing and read as the bat's (struktured's slime/bat/goblin frame). The plate
## is what makes a name read as a TAG rather than as text lying on whatever is behind it.
func _add_name_plate(sprite: AnimatedSprite2D, label: Label) -> void:
	var font := label.get_theme_font(&"font")
	if font == null:
		return
	var px := label.get_theme_font_size(&"font_size")
	var text_w: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, -1, px).x
	var text_h: float = label.get_minimum_size().y
	if text_w <= 0.0 or text_h <= 0.0:
		return
	var plate := Panel.new()
	plate.name = "NamePlate"
	plate.add_to_group(Toast.NAMEPLATE_GROUP)
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = NAME_PLATE_COLOR
	style.set_corner_radius_all(3)
	plate.add_theme_stylebox_override("panel", style)
	plate.z_index = NAME_LABEL_Z  # same rung as the name; added first, so it draws beneath it
	plate.scale = label.scale
	plate.size = Vector2(text_w + NAME_PLATE_PAD_X * 2.0, text_h + NAME_PLATE_PAD_Y * 2.0)
	sprite.add_child(plate)
	sprite.move_child(plate, label.get_index())
	var centre_x: float = label.position.x + label.size.x * label.scale.x * 0.5
	plate.position = Vector2(centre_x - plate.size.x * plate.scale.x * 0.5,
		label.position.y - NAME_PLATE_PAD_Y * plate.scale.y)


## Status effect icon display system
## A badge is bright text on a dark pill: every colour here keeps one channel at or above STATUS_BADGE_MIN_BRIGHT.
## blind, curse, silence and permakilled were dark text on the dark pill (sprites' render, 2026-11-12).
const STATUS_BADGE_MIN_BRIGHT := 0.75
const STATUS_ICON_CONFIG = {
	# Crowd control / debuffs
	"exposed": {"label": "EXP", "color": Color(1.0, 0.3, 0.3)},
	"cannot_defer": {"label": "LOCK", "color": Color(0.8, 0.2, 0.2)},
	"stun": {"label": "STUN", "color": Color(1.0, 1.0, 0.2)},
	"taunted": {"label": "TAUN", "color": Color(1.0, 0.55, 0.2)},
	"sleep": {"label": "ZZZ", "color": Color(0.5, 0.5, 1.0)},
	"confuse": {"label": "CONF", "color": Color(0.9, 0.5, 0.9)},
	"fear": {"label": "FEAR", "color": Color(0.6, 0.3, 0.8)},
	"charm": {"label": "CHRM", "color": Color(1.0, 0.5, 0.7)},
	"blind": {"label": "BLND", "color": Color(0.78, 0.8, 0.88)},
	"curse": {"label": "CURS", "color": Color(0.85, 0.4, 0.95)},
	"regen": {"label": "REGN", "color": Color(0.3, 1.0, 0.3)},
	"permakilled": {"label": "DEAD", "color": Color(0.9, 0.3, 0.3)},
	# Tick 129: common stat buffs/debuffs from abilities.json. Pre-fix,
	# 25+ distinct statuses fell through to the `status.substr(0, 3).to_upper()`
	# fallback, giving the player vague "ATT" both for attack_up AND
	# attack_down — same icon for opposite effects. Buffs get green
	# (+suffix), debuffs get red (-suffix).
	"attack_up": {"label": "ATK+", "color": Color(0.3, 1.0, 0.3)},
	"attack_down": {"label": "ATK-", "color": Color(1.0, 0.3, 0.3)},
	"defense_up": {"label": "DEF+", "color": Color(0.3, 1.0, 0.3)},
	"defense_down": {"label": "DEF-", "color": Color(1.0, 0.3, 0.3)},
	"magic_up": {"label": "MAG+", "color": Color(0.3, 1.0, 0.3)},
	"magic_down": {"label": "MAG-", "color": Color(1.0, 0.3, 0.3)},
	"speed_up": {"label": "SPD+", "color": Color(0.3, 1.0, 0.3)},
	"speed_down": {"label": "SPD-", "color": Color(1.0, 0.3, 0.3)},
	# Standalone damage-over-time + utility effects
	"burn": {"label": "BURN", "color": Color(1.0, 0.5, 0.1)},
	"poison": {"label": "PSN", "color": Color(0.6, 0.9, 0.3)},
	"silence": {"label": "SLNC", "color": Color(0.8, 0.8, 0.84)},
	"barrier": {"label": "BARR", "color": Color(0.4, 0.8, 1.0)},
	"haste": {"label": "HAST", "color": Color(0.3, 1.0, 0.5)},
	"slow": {"label": "SLOW", "color": Color(0.7, 0.3, 0.8)},
	# "burning" is what the engine actually applies — BattleManager aliases the authored effect "burn" at both application sites, and Combatant ticks the DoT on "burning". Without this key the fix that made burn deal damage (2026-07-31) also turned its orange badge into the grey "BUR" fallback.
	"burning": {"label": "BURN", "color": Color(1.0, 0.5, 0.1)},
	# Tick 129's gap, reopened: these 9 are applied by add_status() but had no entry, so each rendered as a grey 3-letter truncation — "CAN" for cannot_act reads as its own opposite. Colours follow the convention above (buff green, debuff red, utility tinted); labels are 4 chars like their neighbours.
	"cannot_act": {"label": "HELD", "color": Color(0.8, 0.2, 0.2)},
	"festered": {"label": "FSTR", "color": Color(0.7, 0.8, 0.2)},
	"memory_leak": {"label": "LEAK", "color": Color(0.9, 0.4, 0.6)},
	"controlled": {"label": "CTRL", "color": Color(0.9, 0.4, 0.2)},
	"mind_swap": {"label": "SWAP", "color": Color(0.7, 0.4, 0.9)},
	"damage_absorb": {"label": "ABSB", "color": Color(0.3, 1.0, 0.3)},
	"evasion": {"label": "EVDE", "color": Color(0.3, 1.0, 0.3)},
	"reflect": {"label": "RFLC", "color": Color(0.4, 0.8, 1.0)},
	"shadow_step": {"label": "SHDW", "color": Color(0.5, 0.4, 0.8)},
	"armor_thorns": {"label": "THRN", "color": Color(0.4, 0.8, 1.0)},
	"fire_ward": {"label": "FWRD", "color": Color(1.0, 0.6, 0.3)},
	"ice_ward": {"label": "IWRD", "color": Color(0.6, 0.9, 1.0)},
	"lightning_ward": {"label": "LWRD", "color": Color(1.0, 0.95, 0.4)},
}


func _setup_status_icons(combatant: Combatant, sprite: AnimatedSprite2D, trail: float = -1.0) -> void:
	"""Create status icon container above a combatant's sprite and connect signals"""
	var container = HBoxContainer.new()
	container.add_theme_constant_override("separation", 2)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# A fixed (-30, -55) at the sprite's scale put x2.5 monsters' badges huge and far off the figure, Pyrroth's tiny on his head.
	var sc := sprite.scale
	var unscale := Vector2(1.0 / maxf(absf(sc.x), 0.01), 1.0 / maxf(absf(sc.y), 0.01)) * STATUS_ROW_ZOOM
	container.scale = unscale
	container.alignment = BoxContainer.ALIGNMENT_CENTER
	container.size = Vector2(STATUS_ROW_WIDTH, 0.0)
	var top := -55.0
	var centre_x := 0.0
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(&"idle") and sprite.sprite_frames.get_frame_count(&"idle") > 0:
		var idle_tex = sprite.sprite_frames.get_frame_texture(&"idle", 0)
		if idle_tex:
			var fig: Rect2 = AdvanceAuraClass.figure_rect_of(idle_tex)
			top = fig.position.y - float(idle_tex.get_height()) * 0.5
			centre_x = fig.get_center().x - float(idle_tex.get_width()) * 0.5
			if sprite.flip_h:
				centre_x = -centre_x
	container.position = Vector2(centre_x - STATUS_ROW_WIDTH * unscale.x * 0.5, top - STATUS_ROW_LIFT * unscale.y)
	sprite.add_child(container)
	_status_icon_containers[combatant] = container
	_status_auras[combatant] = _make_status_aura(sprite, trail)

	# Connect signals for reactive updates
	if not combatant.status_added.is_connected(_on_combatant_status_changed):
		combatant.status_added.connect(_on_combatant_status_changed.bind(combatant))
	if not combatant.status_removed.is_connected(_on_combatant_status_changed):
		combatant.status_removed.connect(_on_combatant_status_changed.bind(combatant))
	if not combatant.status_added.is_connected(_on_status_landed):
		combatant.status_added.connect(_on_status_landed.bind(combatant))
	if not combatant.status_removed.is_connected(_on_status_lapsed):
		combatant.status_removed.connect(_on_status_lapsed.bind(combatant))
	if not combatant.buff_changed.is_connected(_on_buff_changed):
		combatant.buff_changed.connect(_on_buff_changed.bind(combatant))

	# Show any existing statuses
	_refresh_status_icons(combatant)


## The animated overlay, counter-scaled to screen pixels and fitted to the idle frame's FIGURE, so a motif stands on
## the body, not on the frame's empty margin; StatusAura sizes it from that figure's height (scale_for).
func _make_status_aura(sprite: AnimatedSprite2D, trail: float = -1.0) -> Node2D:
	var aura = StatusAuraClass.new()
	aura.name = "StatusAura"
	aura.trail = trail
	var sc := sprite.scale
	aura.scale = Vector2(1.0 / maxf(absf(sc.x), 0.01), 1.0 / maxf(absf(sc.y), 0.01))
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(&"idle") and sprite.sprite_frames.get_frame_count(&"idle") > 0:
		var idle_tex = sprite.sprite_frames.get_frame_texture(&"idle", 0)
		if idle_tex:
			var fig: Rect2 = AdvanceAuraClass.figure_rect_of(idle_tex)
			var origin := fig.position - Vector2(idle_tex.get_size()) * 0.5
			if sprite.flip_h:
				origin.x = -(origin.x + fig.size.x)
			aura.body = Rect2(origin * Vector2(absf(sc.x), absf(sc.y)), fig.size * Vector2(absf(sc.x), absf(sc.y)))
	aura.head_clear = (STATUS_ROW_LIFT + STATUS_ROW_CLEAR) * STATUS_ROW_ZOOM
	sprite.add_child(aura)
	return aura


func _on_combatant_status_changed(_status: String, combatant: Combatant) -> void:
	"""Refresh status icons when a status is added or removed"""
	_refresh_status_icons(combatant)


func _refresh_status_icons(combatant: Combatant, animate: bool = true) -> void:
	"""Rebuild the status icon row for a combatant"""
	if combatant not in _status_icon_containers:
		return
	var container: HBoxContainer = _status_icon_containers[combatant]
	if not is_instance_valid(container):
		return

	# Build the WANTED set first. Icons are keyed by status so a persisting one keeps its NODE — the old clear-and-rebuild restarted every idle animation on any status change AND on every round tick, which would make an animated icon stutter forever.
	var wanted: Array = []
	for raw_status in combatant.status_effects:
		var status: String = raw_status
		# A taunt carries its taunter's name ("taunted_<name>"), so every one shows as one TAUN badge.
		if status.begins_with("taunted_"):
			status = "taunted"
			if wanted.any(func(w): return w["status"] == "taunted"):
				continue

		var config = STATUS_ICON_CONFIG.get(status, {"label": status.substr(0, 3).to_upper(), "color": Color(0.7, 0.7, 0.7)})
		var turns_left: int = combatant.status_durations.get(raw_status, -1)
		var display_text: String = config["label"]
		if turns_left > 0:
			display_text += " %d" % turns_left  # e.g. "STUN 2"
		wanted.append({"key": _status_icon_key(status), "status": status, "text": display_text, "color": config["color"]})

	# doom_counter is a Combatant int field, not a status_effect — surface the lethal countdown so it's trackable after the initial log scrolls away
	if "doom_counter" in combatant and combatant.doom_counter > 0:
		wanted.append({"key": "doom_counter", "status": "doom_counter", "text": "☠ %d" % combatant.doom_counter, "color": Color(0.6, 0.1, 0.7)})

	_refresh_aura(combatant)

	var live_keys: Dictionary = {}
	for w in wanted:
		live_keys[w["key"]] = true
	for child in container.get_children():
		if not live_keys.has(String(child.name)):
			child.queue_free()

	var slot: int = 0
	for w in wanted:
		var existing: Node = container.get_node_or_null(NodePath(w["key"]))
		if existing != null and is_instance_valid(existing) and not existing.is_queued_for_deletion():
			# Same status, still running — only the turn counter moves. Keeps the idle animation's phase.
			_set_status_icon_text(existing, w["text"])
		else:
			var icon = _create_status_icon_label(w["text"], w["color"])
			icon.name = w["key"]
			container.add_child(icon)
			_start_status_icon_idle(icon, w["status"])
			if animate:
				_animate_status_icon_pop_in(icon)
			existing = icon
		if existing.get_parent() == container:
			container.move_child(existing, slot)
		slot += 1


## Statuses and stat arrows together. The badge row stays statuses only: the panels carry a buff's size and turns.
func _refresh_aura(combatant: Combatant) -> void:
	var aura = _status_auras.get(combatant)
	if aura == null or not is_instance_valid(aura):
		return
	var ids: Array = []
	for raw in combatant.status_effects:
		var id: String = "taunted" if str(raw).begins_with("taunted_") else str(raw)
		if not ids.has(id):
			ids.append(id)
	if combatant.doom_counter > 0:
		ids.append("doom_counter")
	if combatant.is_alive:
		for id in StatusAuraClass.stat_arrows(combatant.active_buffs, combatant.active_debuffs):
			if not ids.has(id):
				ids.append(id)
	aura.set_statuses(ids)


## A buff stripped, stolen or purged says nothing when it goes, so the arrows are read again with the panels.
func _refresh_auras() -> void:
	for combatant in _status_auras.keys():
		if is_instance_valid(combatant):
			_refresh_aura(combatant)


func _refresh_all_status_icons(_round_num: int = 0) -> void:
	"""Per-round refresh (no pop animation) so duration counters + doom visibly tick down."""
	for combatant in _status_icon_containers.keys():
		if is_instance_valid(combatant):
			_refresh_status_icons(combatant, false)


func _animate_status_icon_pop_in(icon: Control) -> void:
	# Defer one frame so the PanelContainer has a real size for pivot_offset
	# (mirrors the deferred-pivot pattern noted in CLAUDE.md polish item #24).
	# Off stage there is no frame to wait for: get_tree() is null and the await was a SCRIPT ERROR in every derived run.
	if not is_inside_tree():
		return
	await get_tree().process_frame
	if not is_instance_valid(icon):
		return
	icon.pivot_offset = icon.size / 2.0
	icon.scale = Vector2(0.55, 0.55)
	var tween := create_tween()
	tween.tween_property(icon, "scale", Vector2.ONE, 0.12) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)


## Node name for a status icon — the row is keyed so a persisting status keeps its node and its animation phase.
func _status_icon_key(status: String) -> String:
	var k := status.strip_edges().to_lower()
	var safe := ""
	for i in k.length():
		var c := k[i]
		safe += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_" else "_"
	return "st_" + safe


## Updates only the counter on an icon that is still running, so the idle tween is not restarted.
func _set_status_icon_text(icon: Node, text: String) -> void:
	if icon == null or not is_instance_valid(icon):
		return
	for child in icon.get_children():
		if child is Label:
			if child.text != text:
				child.text = text
			return


## Which idle motion a status gets. Families, not per-status, so a new status inherits sane motion instead of standing still.
func _status_icon_family(status: String) -> String:
	var s := status.to_lower()
	if s == "sleep":
		return "sleep"
	if s in ["stun", "confuse", "fear", "charm", "cannot_act", "cannot_defer", "mind_swap", "controlled"]:
		return "jitter"
	if s in ["burn", "burning", "poison", "curse", "festered", "memory_leak", "doom_counter"]:
		return "throb"
	if s.ends_with("_up") or s in ["regen", "haste", "barrier", "damage_absorb", "evasion", "reflect", "shadow_step", "armor_thorns"]:
		return "rise"
	if s.ends_with("_down") or s in ["slow", "blind", "silence", "exposed"]:
		return "sag"
	return "breathe"


## struktured 2026-08-22: "the 'ZZZ 1' status indicator is ghetto. we need an animation to indicte they are sleeping, same with all animations." Procedural idle per family — no art needed, and art can supersede it later. Animates scale/rotation/modulate only: HBoxContainer owns child POSITION and would fight a positional tween.
func _start_status_icon_idle(icon: Control, status: String) -> void:
	if icon == null or not is_instance_valid(icon) or not icon.is_inside_tree():
		return
	await icon.get_tree().process_frame
	if not is_instance_valid(icon):
		return
	icon.pivot_offset = icon.size / 2.0
	var tw := icon.create_tween().set_loops()
	match _status_icon_family(status):
		"sleep":
			tw.tween_property(icon, "modulate:a", 0.45, 1.1).set_trans(Tween.TRANS_SINE)
			tw.parallel().tween_property(icon, "scale", Vector2(1.06, 0.94), 1.1).set_trans(Tween.TRANS_SINE)
			tw.tween_property(icon, "modulate:a", 1.0, 1.1).set_trans(Tween.TRANS_SINE)
			tw.parallel().tween_property(icon, "scale", Vector2.ONE, 1.1).set_trans(Tween.TRANS_SINE)
		"jitter":
			tw.tween_property(icon, "rotation", 0.09, 0.07)
			tw.tween_property(icon, "rotation", -0.09, 0.07)
			tw.tween_property(icon, "rotation", 0.0, 0.07)
			tw.tween_interval(0.55)
		"throb":
			tw.tween_property(icon, "scale", Vector2(1.14, 1.14), 0.34).set_trans(Tween.TRANS_SINE)
			tw.tween_property(icon, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_SINE)
			tw.tween_interval(0.2)
		"rise":
			tw.tween_property(icon, "scale", Vector2(1.0, 1.12), 0.5).set_trans(Tween.TRANS_SINE)
			tw.tween_property(icon, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_SINE)
			tw.tween_interval(0.5)
		"sag":
			tw.tween_property(icon, "scale", Vector2(1.0, 0.88), 0.6).set_trans(Tween.TRANS_SINE)
			tw.tween_property(icon, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)
			tw.tween_interval(0.5)
		_:
			tw.tween_property(icon, "scale", Vector2(1.05, 1.05), 0.8).set_trans(Tween.TRANS_SINE)
			tw.tween_property(icon, "scale", Vector2.ONE, 0.8).set_trans(Tween.TRANS_SINE)


func _create_status_icon_label(text: String, color: Color) -> PanelContainer:
	"""Create a small colored status badge"""
	var panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.0, 0.0, 0.0, 0.6)
	style.border_color = color
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.border_width_left = 1
	style.border_width_right = 1
	style.corner_radius_top_left = 2
	style.corner_radius_top_right = 2
	style.corner_radius_bottom_left = 2
	style.corner_radius_bottom_right = 2
	style.content_margin_left = 2
	style.content_margin_right = 2
	style.content_margin_top = 0
	style.content_margin_bottom = 0
	panel.add_theme_stylebox_override("panel", style)

	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)

	return panel


## A phone turned, or a pad plugged in, mid-fight. A held queue is the player's work, so that menu waits for the next one.
func _on_text_size_changed(_scale: float) -> void:
	if _hud_retired or _battle_ended or not is_inside_tree() or _ui_manager == null:
		return
	var log_header := "UI/BattleLogPanel/MarginContainer/VBoxContainer/LogHeader/"
	for node in [get_node_or_null(log_header + "LogTitle"), get_node_or_null(log_header + "LogExpandButton"), turn_info]:
		_scale_themed_font(node, &"font_size")
	if _speed_indicator:
		_update_speed_indicator()
	_ui_manager.rebuild_for_text_size()
	var chooser = BattleManager.current_combatant
	if active_win98_menu and is_instance_valid(active_win98_menu) and is_instance_valid(chooser) and active_win98_menu.get_queue_count() == 0:
		_show_win98_command_menu(chooser)


func _update_ui() -> void:
	_ui_manager.update_ui()
	_update_enemy_hp_bars()
	_refresh_auras()


func _update_danger_music() -> void:
	"""The ONE low-HP music signal: the playing bed speeds up with party danger (struktured 2026-11-11); no bed swap."""
	if not _music_follows_hp:
		return
	var members = BattleManager.live_party_or(party_members)
	if members.size() == 0:
		return

	# Calculate party danger level
	var total_hp_percent = 0.0
	var alive_count = 0
	var dead_count = 0

	for member in members:
		if not is_instance_valid(member):
			continue
		if member.is_alive:
			total_hp_percent += member.get_hp_percentage()
			alive_count += 1
		else:
			dead_count += 1

	# Calculate danger intensity:
	# - 0.0 = party above 75% average HP, no deaths
	# - 0.5 = party around 40% average HP or 1 death
	# - 1.0 = party critical (below 20% average HP or 2+ deaths)
	var avg_hp_percent = total_hp_percent / max(1, alive_count)
	var death_penalty = dead_count * 25.0  # Each death adds 25% to danger

	# Convert HP to danger (inverse relationship)
	# 100% HP = 0 danger, 0% HP = 100 danger
	var hp_danger = (100.0 - avg_hp_percent) + death_penalty

	# Scale to 0.0 - 1.0 range (danger starts above 25% damage)
	var intensity = clamp((hp_danger - 25.0) / 75.0, 0.0, 1.0)

	# Apply to music system (SoundManager is a guaranteed autoload).
	SoundManager.set_danger_intensity(intensity)



func reveal_enemy_stats(enemy: Combatant) -> void:
	_ui_manager.reveal_enemy_stats(enemy)


## The round header is the only battle chrome in the hint's top band; other HUD sits lower or in the side columns.
func reserved_rect() -> Rect2:
	if turn_info == null or not is_instance_valid(turn_info):
		return Rect2()
	var banner: Control = turn_info.get_parent() as Control
	if banner == null or not banner.is_visible_in_tree():
		return Rect2()
	var r: Rect2 = banner.get_global_rect()
	return r if r.has_area() else Rect2()


func _update_turn_info() -> void:
	_ui_manager.update_turn_info()
	# Rides the same cadence as the CTB/enemy panels it must stay clear of — a resize signal
	# alone can miss a frame where the enemy panel's size settles to the same value twice in a
	# row (Control.resized only fires on an actual CHANGE), which left the log panel stranded at
	# a stale position for some rosters.
	_reposition_battle_log_panel()


const LOG_PANEL_HEIGHT := 192.0
const LOG_PANEL_GAP := 8.0
## LogHeader row + MarginContainer insets — everything in the panel except the RichTextLabel
## itself. A PanelContainer can never be sized below its children's combined minimum, so to
## GUARANTEE no overlap on a tall roster we must shrink the child (battle_log's min height)
## BEFORE the layout pass, not just request a smaller offset range and hope it's honored.
const LOG_PANEL_NON_TEXT_OVERHEAD := 64.0
const LOG_PANEL_MIN_TEXT_HEIGHT := 16.0

## EnemyStatusPanel's real height varies with the roster (a 3-enemy pull is taller than a solo
## snake) — the .tscn's offset_bottom=280.0 is only a fallback for the first frame. The log panel
## must always sit strictly between the enemy panel's real bottom edge and the CTB panel's top
## (BattleUIManager.CTB_REST_TOP above the bottom edge), or the two
## can overlap on a roster that grows the enemy box past its nominal slot.
## Deferred: EnemyStatusPanel's Container minimum-size recompute can land one idle-frame after
## whatever triggered this call (a resize signal fired mid-sort, or _update_turn_info() ran
## before the SAME frame's box-content changes finished propagating up through the Container
## chain) — reading enemy_panel.size synchronously here could measure a STALE, smaller height
## and under-clear the gap. Deferring one tick lets that settle first.
## Scale a THEMED node's font from its OWN current size, captured once in meta. Self-calibrating,
## so 100% is identical to before the change and no base has to be guessed from the engine default.
## Idempotent: re-reading get_theme_font_size() after an override would compound, so the base is
## read once and every later call scales that, which lets a settings change re-apply safely.
func _scale_themed_font(c: Control, key: StringName) -> void:
	if c == null or not is_instance_valid(c):
		return
	if not c.has_meta(&"base_font_px"):
		c.set_meta(&"base_font_px", c.get_theme_font_size(key))
	var base: int = int(c.get_meta(&"base_font_px"))
	if base > 0:
		c.add_theme_font_size_override(key, TextScale.scaled(base))


func _reposition_battle_log_panel() -> void:
	call_deferred("_reposition_battle_log_panel_now")


## The chrome is DERIVED, never the 64 literal: LogTitle and LogExpandButton live in LogHeader and
## are themed nodes, so their own Text Size fix would silently make any hand-measured constant wrong
## and push the panel into the hide branch below. Zero the text min, pull the panel minimum, restore.
func _log_panel_chrome(log_panel: Control) -> float:
	if not battle_log or not is_instance_valid(battle_log):
		return LOG_PANEL_NON_TEXT_OVERHEAD
	var saved: float = battle_log.custom_minimum_size.y
	battle_log.custom_minimum_size.y = 0.0
	var chrome: float = log_panel.get_combined_minimum_size().y
	battle_log.custom_minimum_size.y = saved
	return maxf(0.0, chrome)


## The turn-order card sits right under the enemy list.
func _seat_turn_order(enemy_bottom: float) -> void:
	var ctb: Control = _ui_manager._ctb_panel if _ui_manager and "_ctb_panel" in _ui_manager else null
	if ctb == null or not is_instance_valid(ctb):
		return
	var vp_h: float = get_viewport_rect().size.y
	var card_h: float = ctb.get_combined_minimum_size().y
	var top: float = minf(enemy_bottom + LOG_PANEL_GAP, vp_h - card_h)
	ctb.offset_top = top - vp_h
	ctb.offset_bottom = top + card_h - vp_h


func _reposition_battle_log_panel_now() -> void:
	var log_panel := get_node_or_null("UI/BattleLogPanel")
	var enemy_panel := get_node_or_null("UI/EnemyStatusPanel")
	if not log_panel or not enemy_panel or not is_instance_valid(enemy_panel):
		return
	## The enemy list's cap reserves this log's chrome: refit it first so a grown header takes its room back from the list.
	if _ui_manager and _ui_manager.has_method("_fit_enemy_scroll"):
		_ui_manager._fit_enemy_scroll()
	var enemy_bottom: float = enemy_panel.position.y + enemy_panel.size.y
	if enemy_bottom <= 0.0:
		return  # layout not settled yet
	## The log runs along the bottom (BattleLogStrip); this panel is only the grind console's frame now.
	if not autogrind_console_mode:
		log_panel.visible = false
		_seat_turn_order(enemy_bottom)
		return
	## A tall roster grows the enemy panel past the turn-order card's default top: slide the
	## whole card down (top and bottom offsets together). Leave the authored -230/-10
	## offsets alone when the roster does not cross that rest top — rewriting them from an
	## un-clamped size (often the first-layout 0, or a grow-to-parent height) exploded the
	## card to y=-421 / 1141 px and overlapped everything.
	var ctb: Control = _ui_manager._ctb_panel if _ui_manager and "_ctb_panel" in _ui_manager else null
	if ctb and is_instance_valid(ctb):
		var vp_h: float = get_viewport_rect().size.y
		var rest_top: float = vp_h - BattleUIManager.CTB_REST_TOP
		if enemy_bottom + LOG_PANEL_GAP > rest_top:
			# Use the CONTENT height, not size.y: the authored offsets make size.y=220
			# even when the card only paints 198 px, and a 220 px card cannot sit
			# below a 515 px roster without running off the bottom.
			var card_h: float = ctb.get_combined_minimum_size().y
			if card_h < 80.0 or card_h > BattleUIManager.CTB_REST_TOP:
				card_h = ctb.size.y
			if card_h < 80.0 or card_h > BattleUIManager.CTB_REST_TOP:
				card_h = BattleUIManager.CTB_REST_TOP - 10.0
			var desired_top: float = enemy_bottom + LOG_PANEL_GAP
			# Give up the 10 px bottom margin rather than overlap the roster or run off-stage.
			desired_top = minf(desired_top, vp_h - card_h)
			ctb.offset_top = desired_top - vp_h
			ctb.offset_bottom = desired_top + card_h - vp_h
	var top: float = enemy_bottom + LOG_PANEL_GAP
	var ctb_top_at_current_height: float = get_viewport_rect().size.y - (_ui_manager.ctb_rest_top() if _ui_manager else BattleUIManager.CTB_REST_TOP)
	var hard_bottom_cap: float = ctb_top_at_current_height - LOG_PANEL_GAP
	var available: float = hard_bottom_cap - top
	var chrome: float = _log_panel_chrome(log_panel)
	## DELIBERATELY the literal, not a scaled line: see the regression guard. Raising this floor to a
	## whole scaled line makes the panel HIDE in a squeeze where it could still show a clipped row, and
	## a clipped newest line beats no log at all.
	var min_text: float = LOG_PANEL_MIN_TEXT_HEIGHT
	if available < chrome + min_text:
		# An extreme roster left no safe room at all — hide the condensed strip rather than
		# overlap the CTB panel. Full history is still one L / expand-button press away.
		log_panel.visible = false
		return
	var desired: float = minf(LOG_PANEL_HEIGHT, available)
	if battle_log and is_instance_valid(battle_log):
		battle_log.custom_minimum_size.y = maxf(min_text, desired - chrome)
	# get_combined_minimum_size() is a PULL computation — it reflects the shrink above
	# immediately, unlike .size, which only updates on the next SORT_CHILDREN layout pass (that
	# lag, read through .size instead of this, is what let a taller-than-requested panel slip
	# past a deferred "verify after the fact" check and still overlap the CTB panel below).
	var true_min: float = log_panel.get_combined_minimum_size().y
	var final_height: float = maxf(desired, true_min)
	if top + final_height > hard_bottom_cap:
		# Even the TRUE minimum does not fit this gap — hide outright rather than overlap.
		log_panel.visible = false
		return
	log_panel.visible = true
	log_panel.offset_top = top
	log_panel.offset_bottom = top + final_height


## An event of the fight: into the full history and the strip. A line that is no event (what is being selected, phase and round markers,
## speed, formation, speech with a bubble) goes through log_aside and stays in the history.
func log_message(message: String) -> void:
	print(message)
	_record_log(message, true)


func log_aside(message: String) -> void:
	print(message)
	_record_log(message, false)


static func _log_tip_was_read(hint_id: String) -> bool:
	if GameState.game_constants.get(LOG_TIP_KEY + hint_id, false):
		return true
	return GameState.battles_won >= LOG_TIPS_KNOWN_AFTER_WINS and not GameState.game_constants.keys().any(func(k): return str(k).begins_with(LOG_TIP_KEY))


func _show_hint(hint_id: String, text: String, short: String = "") -> void:
	"""Show a one-time tutorial hint in the battle log. A New Game teaches again. `short` is what the strip says when `text` does not fit; the full log keeps `text`."""
	if _log_tip_was_read(hint_id):
		return
	GameState.game_constants[LOG_TIP_KEY + hint_id] = true
	var line := "[color=gray][i]Tip: %s[/i][/color]"
	if short != "" and _log_strip != null and is_instance_valid(_log_strip):
		_log_strip.short_lines[line % text] = line % short
	log_message(line % text)


## Re-render the static hint bar for whatever the player is holding NOW.
func _refresh_input_hint_bar(_connected: bool = true) -> void:
	if not is_instance_valid(self):
		return
	var lbl := find_child("HintLabel", true, false)
	if lbl and lbl is Label:
		(lbl as Label).text = Win98Menu.hint_text() if active_win98_menu and is_instance_valid(active_win98_menu) else Win98Menu.idle_hint_text()
		_fit_input_hint_bar()


func _build_input_hint_bar() -> void:
	"""Permanent input-hint bar at the bottom-center of the battle UI.
	   Shows L1/R1 shoulder shortcuts so players who missed the
	   transient tutorial hint still know how to Defer/Advance."""
	var ui_root := get_node_or_null("UI")
	if not ui_root:
		return

	var hint_panel := PanelContainer.new()
	hint_panel.name = "InputHintBar"
	hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Anchor bottom-center
	hint_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM, true)
	## ⛔ GROW BOTH WAYS OR THE BAR IS NOT CENTRED. A PanelContainer EXPANDS past these offsets when
	## its label needs more, and the default grow direction is END — rightward only. Measured on a
	## rendered frame: the derived bar is 599px centred at 640, the FALLBACK const is 726px centred
	## at 704, i.e. 64px right of a bar whose whole anchor preset is CENTER_BOTTOM. Only players
	## whose pad family is unrecognised ever see the fallback, so this went unnoticed.
	hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	## ⛔ AND THE SAME QUESTION VERTICALLY, WHICH THE LINE ABOVE DID NOT ASK. grow_vertical
	## defaults to END — DOWNWARD — on a panel anchored CENTER_BOTTOM at offset -6, and a
	## PanelContainer GROWS to fit its label rather than clipping it. So the bar does not lose
	## its text at large Text Size, it leaves the screen: measured on the real node at 1280x720,
	## bottom 728 against a 720-tall parent at 2.0x. Growing BEGIN sends the extra height up into
	## the battle view, which is an overlay and has the room.
	hint_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	## 520px held SIX tokens edge to edge; Repeat (2026-10-12) makes seven, so the bar is 600 wide.
	## At a large Text Size _fit_input_hint_bar slides it off the left column and wraps it; it grows upward.
	hint_panel.offset_left = -300
	hint_panel.offset_right = 300
	hint_panel.offset_top = -34
	hint_panel.offset_bottom = -6

	# Subtle dark style — present but not dominating.
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.06, 0.10, 0.70)
	style.border_color = Color(0.35, 0.35, 0.50, 0.55)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	hint_panel.add_theme_stylebox_override("panel", style)

	var label := Label.new()
	label.name = "HintLabel"
	# Keep the hint text concise; pipe-separated reads quickly.
	# Each key is derived per device (pad shoulders, keyboard keys per InputMap).
	# One source for the bar; a second literal here drifted from Win98Menu's once already.
	label.text = Win98Menu.idle_hint_text()
	# ...and re-derived when the pad arrives or leaves, not only when the bar is first built.
	if InputProfileManager and not InputProfileManager.input_device_changed.is_connected(_refresh_input_hint_bar):
		InputProfileManager.input_device_changed.connect(_refresh_input_hint_bar)
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", Color(0.85, 0.85, 0.95, 0.95))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_panel.add_child(label)

	ui_root.add_child(hint_panel)
	_fit_input_hint_bar()
	_build_log_strip(ui_root, hint_panel)


func _build_log_strip(ui_root: Node, hint_panel: Control) -> void:
	_log_strip = BattleLogStrip.new()
	_log_strip.hint_bar = hint_panel
	_log_strip.party_panel = get_node_or_null("UI/PartyStatusPanel") as Control
	_log_strip.is_choosing = _command_menu_is_open
	_log_strip.is_wanted = _log_strip_is_wanted
	_log_strip.opened.connect(_toggle_log_overlay)
	hint_panel.item_rect_changed.connect(_queue_party_relayout)  # a bar that wraps to two lines raises the strip
	ui_root.add_child(_log_strip)


## At the largest Text Size the log strip reaches the lowest enemy's name; the name moves up onto its owner's feet instead of being covered.
func _lift_name_above_strip(sprite: Node2D, label: Control, plate: Control, probe: Control) -> void:
	var was: float = float(probe.get_meta(&"strip_lift", 0.0))
	var at: Rect2 = probe.get_global_transform() * Rect2(Vector2.ZERO, probe.size)
	at.position.y += was + float(probe.get_meta(&"stack_lift", 0.0))
	at.position.x -= float(probe.get_meta(&"stack_shift", 0.0))
	var want := 0.0
	if _log_strip != null and is_instance_valid(_log_strip) and _log_strip.visible:
		var strip: Rect2 = _log_strip.get_global_rect()
		if at.intersects(strip):
			want = at.end.y - strip.position.y + 2.0
	var scale_y: float = absf(sprite.global_scale.y)
	if is_equal_approx(want, was) or scale_y <= 0.0:
		return
	for c in [label, plate]:
		if c != null:
			c.position.y += (was - want) / scale_y
	probe.set_meta(&"strip_lift", want)


func _command_menu_is_open() -> bool:
	return active_win98_menu != null and is_instance_valid(active_win98_menu) and active_win98_menu.visible


## Turbo and the grind console show no strip, nor does the results screen.
func _log_strip_is_wanted() -> bool:
	return not (turbo_mode or autogrind_console_mode or _hud_retired)


## Gap kept between the hint bar and the left column (enemy list, log, turn order) or the screen edge.
const HINT_BAR_EDGE_GAP := 6.0
const HINT_BAR_MIN_WIDTH := 600.0

## Centred when it fits; else slid right of the left column, and wrapped when even that is too narrow (cowir-adhoc 200%).
func _fit_input_hint_bar() -> void:
	var bar := get_node_or_null("UI/InputHintBar") as PanelContainer
	var label := bar.get_node_or_null("HintLabel") as Label if bar else null
	if label == null:
		return
	var vp_w: float = bar.get_parent_area_size().x
	var left: float = BattleUIManager.LEFT_COLUMN_RIGHT + HINT_BAR_EDGE_GAP
	var right: float = vp_w - HINT_BAR_EDGE_GAP
	var chrome: float = bar.get_theme_stylebox("panel").get_minimum_size().x
	var px: int = label.get_theme_font_size("font_size")
	var text_w: float = label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var w: float = maxf(HINT_BAR_MIN_WIDTH, ceilf(text_w + chrome) + 2.0)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.custom_minimum_size.x = 0.0
	if w > right - left:
		w = right - left
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size.x = w - chrome
	var centre: float = clampf(vp_w * 0.5, left + w * 0.5, right - w * 0.5)
	bar.offset_left = centre - vp_w * 0.5 - w * 0.5
	bar.offset_right = centre - vp_w * 0.5 + w * 0.5
	## Height set now, not on the next sort: the menu and party panel read this bar's top the same frame.
	var box := bar.get_theme_stylebox("panel")
	var text_h: float = label.get_theme_font("font").get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, w - chrome, px).y
	bar.offset_top = bar.offset_bottom - maxf(28.0, ceilf(text_h + box.get_minimum_size().y))


## Weather v2 (2026-09-04): battle reflects the live overworld weather. Overlay tint +
## light rain + storm lightning, plus an always-visible tag so the damage/miss modifiers
## (BattleManager.WEATHER_DAMAGE_MODIFIERS / WEATHER_MISS_BONUS) are never invisible.
var _weather_overlay: ColorRect = null
var _weather_rain: CPUParticles2D = null
var _weather_tag: Label = null
var _weather_rendered: String = ""
var _weather_lightning_timer: float = 0.0

const BATTLE_WEATHER_TINTS: Dictionary = {
	"drizzle": Color(0.3, 0.34, 0.4, 0.06),
	"rain": Color(0.12, 0.14, 0.2, 0.12),
	"storm": Color(0.08, 0.09, 0.15, 0.2),
	"fog": Color(0.55, 0.5, 0.4, 0.14),
	"smog": Color(0.22, 0.22, 0.2, 0.16),
	"glitchstorm": Color(0.0, 0.1, 0.2, 0.08),
}
const WEATHER_TAG_TEXT: Dictionary = {
	"drizzle": "~ DRIZZLE ~", "rain": "~ RAIN ~", "storm": "~ STORM ~",
	"fog": "~ FOG ~", "smog": "~ SMOG ~", "glitchstorm": "~ GLITCHSTORM ~",
}


func _build_weather_layer() -> void:
	var ui_root := get_node_or_null("UI")
	_weather_overlay = ColorRect.new()
	_weather_overlay.name = "WeatherOverlay"
	_weather_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_weather_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_weather_overlay.color = Color(0, 0, 0, 0)
	_weather_overlay.visible = false  # Godot still blends a full-screen ColorRect whose own colour is at alpha 0
	add_child(_weather_overlay)
	if ui_root:
		# Above the battlefield, below every menu/panel.
		move_child(_weather_overlay, ui_root.get_index())

	_weather_rain = CPUParticles2D.new()
	_weather_rain.name = "WeatherRain"
	_weather_rain.emitting = false
	_weather_rain.amount = 80
	_weather_rain.lifetime = 0.5
	_weather_rain.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_weather_rain.emission_rect_extents = Vector2(700, 30)
	_weather_rain.gravity = Vector2(30.0, 500.0)
	_weather_rain.initial_velocity_min = 220.0
	_weather_rain.initial_velocity_max = 360.0
	_weather_rain.direction = Vector2(0.08, 1.0)
	_weather_rain.spread = 4.0
	_weather_rain.color = Color(0.75, 0.8, 0.9, 0.2)
	_weather_rain.position = Vector2(640, -20)
	_weather_overlay.add_child(_weather_rain)

	if ui_root:
		_weather_tag = Label.new()
		_weather_tag.name = "WeatherTag"
		_weather_tag.set_anchors_preset(Control.PRESET_TOP_RIGHT, true)
		_weather_tag.offset_left = -170
		_weather_tag.offset_right = -10
		_weather_tag.offset_top = 8
		_weather_tag.offset_bottom = 30
		_weather_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_weather_tag.add_theme_font_size_override("font_size", TextScale.scaled(14))
		_weather_tag.add_theme_color_override("font_color", Color(0.8, 0.85, 1.0, 0.9))
		_weather_tag.visible = false
		ui_root.add_child(_weather_tag)


func _process_weather_layer(delta: float) -> void:
	if _weather_overlay == null:
		return
	var condition := "clear"
	## Visual autogrind still scales spells by live weather; blanking this layer showed a dry field over a wet spell.
	if GameState.has_method("get_weather"):
		condition = str(GameState.get_weather())
	if condition != _weather_rendered:
		_weather_rendered = condition
		var tint: Color = BATTLE_WEATHER_TINTS.get(condition, Color(0, 0, 0, 0))
		_weather_overlay.color = tint
		_weather_overlay.visible = tint.a > 0.0
		_weather_rain.emitting = condition in ["drizzle", "rain", "storm"]
		var drops := 200 if condition == "storm" else 80
		_weather_rain.amount = drops / 2 if OS.has_feature("android") else drops
		if _weather_tag:
			_weather_tag.text = str(WEATHER_TAG_TEXT.get(condition, ""))
			_weather_tag.visible = _weather_tag.text != ""
		_weather_lightning_timer = randf_range(3.0, 8.0)
	if _weather_rendered == "storm" and not _flashes_suppressed():
		_weather_lightning_timer -= delta
		if _weather_lightning_timer <= 0.0:
			_weather_lightning_timer = randf_range(4.0, 12.0)
			var flash := create_tween()
			_weather_overlay.color = Color(0.9, 0.9, 1.0, 0.3)
			flash.tween_property(_weather_overlay, "color", BATTLE_WEATHER_TINTS["storm"], 0.25)
			## The overworld thunders on this same event; this surface drew the bolt and played
			## nothing, so one storm was audible while walking and silent the moment a fight began.
			var sm_w := get_node_or_null("/root/SoundManager")
			if sm_w and sm_w.has_method("play_weather_oneshot"):
				sm_w.play_weather_oneshot("weather_thunder_distant")
			## A storm with no bolt reads as heavy rain plus a tint pulse. Reuses the ability
			## storm's builder, deliberately weaker: one thin dim bolt, no trauma or punch_zoom —
			## ambient weather must never punch the screen the way a cast does.
			if _tier() == BattleJuice.Tier.FULL:
				var vp: Vector2 = get_viewport_rect().size
				var strike := Vector2(randf_range(vp.x * 0.12, vp.x * 0.88), vp.y * randf_range(0.42, 0.66))
				_storm_bolt(Color(0.72, 0.82, 1.0), strike, 3.0, vp)


func enable_autogrind_console() -> void:
	autogrind_console_mode = true

	if battle_log:
		battle_log.visible = false

	if turn_info and is_instance_valid(turn_info.get_parent()):
		turn_info.get_parent().visible = false

	# Hide the input hint bar — it advertises shortcuts that don't
	# apply during the autogrind autopilot (player isn't selecting).
	var hint = get_node_or_null("UI/InputHintBar")
	if hint and is_instance_valid(hint):
		hint.visible = false

	var log_panel = get_node_or_null("UI/BattleLogPanel")
	if not log_panel:
		return

	_autogrind_console = RichTextLabel.new()
	_autogrind_console.name = "AutogrindConsole"
	_autogrind_console.bbcode_enabled = true
	_autogrind_console.scroll_active = true
	_autogrind_console.scroll_following = true
	_autogrind_console.set_anchors_preset(Control.PRESET_FULL_RECT)
	_autogrind_console.add_theme_font_size_override("normal_font_size", TextScale.scaled(14))
	_autogrind_console.add_theme_font_size_override("bold_font_size", TextScale.scaled(14))
	_autogrind_console.add_theme_color_override("default_color", Color(0.8, 0.8, 0.9))

	var margin = log_panel.get_node_or_null("MarginContainer")
	if margin:
		var vbox = margin.get_node_or_null("VBoxContainer")
		if vbox:
			vbox.visible = false
		margin.add_child(_autogrind_console)
	else:
		log_panel.add_child(_autogrind_console)
	_reposition_battle_log_panel()  # hidden in a played fight; the console needs its frame back


func autogrind_console_log(text: String) -> void:
	if _autogrind_console and is_instance_valid(_autogrind_console):
		_autogrind_console.append_text(text + "\n")


## The post-battle prompt named "A", which is the EAST face only on a Nintendo pad — `ui_accept` is
## button index 1, so an Xbox player was told to press Ⓐ when the button that continues is Ⓑ. It
## also offered "Click", and _process_post_battle gates on ui_accept alone: the mouse did nothing.
func _accept_token() -> String:
	var ipm = Engine.get_main_loop().root.get_node_or_null("InputProfileManager")
	if ipm == null:
		return KeyLabel.first_key("ui_accept", "Confirm")
	var tok: String = ipm.hint_for_action("ui_accept")
	return tok if tok != "" else KeyLabel.first_key("ui_accept", "Confirm")


## The grind console's own control line. Every token was frozen in Nintendo spelling and two named
## the wrong button outright: turbo is raw JOY_BUTTON_Y (north — Ⓧ on a Switch pad, not Ⓨ), exit is
## ui_cancel (south — Ⓐ on Xbox, ✕ on PlayStation, and Z/Esc on a keyboard, never B), and tier is
## L+R together on a pad, which the line never mentioned. Pause exists (P) and was omitted entirely.
func _grind_console_controls() -> String:
	var ipm = Engine.get_main_loop().root.get_node_or_null("InputProfileManager")
	if ipm == null:
		return "Y:Turbo T:Tier Z/Esc:Exit P:Pause"
	if KeyLabel.remote_only():
		return AutogrindInputHelper.grind_hud_strip()
	if RealPads.none():
		## Keyboard-only: name the keys the AUTOGRIND arms actually test.
		return "Y:Turbo T:Tier %s/Esc:Exit P:Pause" % ipm.first_key_label("ui_cancel", "Z")
	var turbo: String = ipm.button_name_for_index(JOY_BUTTON_Y)
	var lb: String = ipm.button_name_for_index(JOY_BUTTON_LEFT_SHOULDER)
	var rb: String = ipm.button_name_for_index(JOY_BUTTON_RIGHT_SHOULDER)
	var quit_tok: String = ipm.hint_for_action("ui_cancel")
	var out: String = ""
	out += ("%s:Turbo " % turbo) if turbo != "" else "Y:Turbo "
	out += ("%s+%s:Tier " % [lb, rb]) if lb != "" and rb != "" else "T:Tier "
	out += ("%s:Exit" % quit_tok) if quit_tok != "" else "Z/Esc:Exit"
	## Pause USED to be KEY_P only, so this token was dropped for pad players on purpose — "a pad
	## player cannot press it, so do not advertise it". .328 bound it to battle_toggle_auto in
	## GameLoop's AUTOGRIND branch, and that comment silently became false: the control existed and
	## this line hid it. Derived from the action so a Controls rebind moves the caption with it.
	var pause_tok: String = ipm.hint_for_action("battle_toggle_auto")
	out += ("  %s:Pause" % pause_tok) if pause_tok != "" else "  P:Pause"
	return out


func update_autogrind_console_stats(stats: Dictionary) -> void:
	if not _autogrind_console or not is_instance_valid(_autogrind_console):
		return

	var battles = stats.get("battles_won", 0)
	var exp = stats.get("total_exp", 0)
	var streak = stats.get("consecutive_wins", 0)
	var eff = stats.get("efficiency", 1.0)
	var corruption = stats.get("corruption", 0.0)
	var time_mult = stats.get("time_multiplier", 1.0)
	var turbo = " [color=#ff4444]TURBO[/color]" if turbo_mode else ""

	_autogrind_console.append_text("[color=#666677]─────────────────────────────[/color]\n")
	_autogrind_console.append_text("[color=#ffff66]Battle #%d[/color] | EXP: %d | Streak: %d | Eff: %.1fx | Time: %.1fx%s\n" % [battles, exp, streak, eff, time_mult, turbo])
	_autogrind_console.append_text("[color=#6666aa]Corruption: %.2f | %s[/color]\n" % [corruption, _grind_console_controls()])


## Button handlers
func _on_attack_pressed() -> void:
	"""Handle Attack button"""
	var alive_enemies = _get_alive_enemies()

	if alive_enemies.size() == 0:
		log_message("No enemies to attack!")
		return

	if alive_enemies.size() == 1:
		# Single target - attack immediately
		_execute_attack(alive_enemies[0])
	else:
		# Multiple targets - show target selection
		pending_action = {"type": "attack"}
		_show_target_selection(alive_enemies)


func _get_alive_enemies() -> Array[Combatant]:
	return _command_menu.get_alive_enemies()


func _show_target_selection(targets: Array[Combatant]) -> void:
	"""Show popup menu for target selection"""
	_cleanup_popup()
	is_selecting_target = true

	_current_popup = PopupMenu.new()
	_current_popup.name = "TargetMenu"
	add_child(_current_popup)

	for i in range(targets.size()):
		var target = targets[i]
		var label = "%s (HP: %d/%d)" % [target.combatant_name, target.current_hp, target.max_hp]
		_current_popup.add_item(label, i)

	_current_popup.id_pressed.connect(_on_target_selected.bind(targets))
	_current_popup.id_focused.connect(_preview_popup_target.bind(targets))
	_current_popup.close_requested.connect(_cleanup_popup)
	_current_popup.popup_hide.connect(_on_target_popup_hidden.bind(_current_popup))
	_current_popup.popup_centered()


## Popup ids index the living subset, which may start after a defeated enemy.
func _preview_popup_target(idx: int, targets: Array[Combatant]) -> void:
	if not is_selecting_target or _ui_manager == null:
		return
	_ui_manager.mark_targets([targets[idx]] if idx >= 0 and idx < targets.size() else [])


func _on_target_popup_hidden(popup: PopupMenu) -> void:
	if popup == _current_popup:
		_cleanup_popup()


func _cleanup_popup() -> void:
	"""Free the current popup menu if it exists"""
	if _current_popup and is_instance_valid(_current_popup):
		is_selecting_target = false
		if _ui_manager and is_inside_tree():
			_ui_manager.mark_targets([])
		_current_popup.queue_free()
		_current_popup = null


func _on_target_selected(idx: int, targets: Array[Combatant]) -> void:
	"""Handle target selection"""
	is_selecting_target = false
	_cleanup_popup()

	if idx < 0 or idx >= targets.size():
		return

	var target = targets[idx]

	match pending_action.get("type", ""):
		"attack":
			_execute_attack(target)
		"ability":
			_execute_ability(pending_action.get("ability_id", ""), target)

	pending_action = {}


func _get_current_combatant_animator() -> BattleAnimatorClass:
	"""Get the animator for the current combatant. msg 2749 cycle 12: prefer _last_acting_combatant (cached from action_executing) over BattleManager.current_combatant, which is stale/null during execution — same fix cowir-main made to the showcase gate (57269663)."""
	var current = _last_acting_combatant
	if current == null:
		current = BattleManager.current_combatant  # Selection-phase fallback — the field IS the current selector when no action is executing.
	if not current:
		return null
	var idx = party_members.find(current)
	if idx >= 0 and idx < party_animators.size():
		return party_animators[idx]
	return null


func _execute_attack(target: Combatant) -> void:
	"""Queue attack on target (animation plays during execution phase)"""
	BattleManager.player_attack(target)


func _on_ability_pressed() -> void:
	"""Handle Ability button"""
	var current = BattleManager.current_combatant
	if not current or not current.job:
		log_message("No job assigned!")
		return

	var abilities = current.job.get("abilities", [])
	if abilities.size() == 0:
		log_message("No abilities available!")
		return

	# Show ability selection menu
	_show_ability_menu(abilities)


func _show_ability_menu(ability_ids: Array) -> void:
	"""Show popup menu for ability selection"""
	var current = BattleManager.current_combatant
	if not current:
		return

	var popup = PopupMenu.new()
	popup.name = "AbilityMenu"
	add_child(popup)

	for i in range(ability_ids.size()):
		var ability_id = ability_ids[i]
		var ability = JobSystem.get_ability(ability_id)
		if ability.is_empty():
			continue

		var mp_cost = ability.get("mp_cost", 0)
		var can_afford = current.current_mp >= mp_cost
		var label = "%s (MP: %d)" % [ability["name"], mp_cost]

		popup.add_item(label, i)
		if not can_afford:
			popup.set_item_disabled(i, true)

	popup.id_pressed.connect(_on_ability_selected.bind(ability_ids))
	popup.close_requested.connect(popup.queue_free)
	popup.popup_centered()


func _on_ability_selected(idx: int, ability_ids: Array) -> void:
	"""Handle ability selection from menu"""
	var popup = get_node_or_null("AbilityMenu")
	if popup and is_instance_valid(popup):
		popup.queue_free()

	if idx < 0 or idx >= ability_ids.size():
		return

	var ability_id = ability_ids[idx]
	var ability = JobSystem.get_ability(ability_id)
	var target_type = ability.get("target_type", "single_enemy")
	var alive_enemies = _get_alive_enemies()

	var current = BattleManager.current_combatant

	match target_type:
		"single_enemy":
			if alive_enemies.size() == 1:
				_execute_ability(ability_id, alive_enemies[0])
			elif alive_enemies.size() > 1:
				pending_action = {"type": "ability", "ability_id": ability_id}
				_show_target_selection(alive_enemies)
			else:
				log_message("No valid targets!")
		"all_enemies":
			if alive_enemies.size() > 0:
				_execute_ability(ability_id, alive_enemies[0], true)
			else:
				log_message("No valid targets!")
		"single_ally", "all_allies", "self":
			var ally_target = current if current else (party_members[0] if party_members.size() > 0 else null)
			if ally_target:
				_execute_ability(ability_id, ally_target)


func _execute_ability(ability_id: String, target: Combatant, target_all: bool = false, forced: bool = false) -> void:
	"""Queue ability (animation plays during execution phase)"""
	var targets: Array = _targets_for_queued_ability(ability_id, target, target_all)
	BattleManager.player_use_ability(ability_id, targets, forced)


## `hit_all` is the whole side the ability aims at: an all_enemies row, or a one-or-all spell cast on everyone.
func _targets_for_queued_ability(ability_id: String, focus: Combatant, hit_all: bool) -> Array:
	var ability: Dictionary = JobSystem.get_ability(ability_id) if JobSystem else {}
	var aim := str(ability.get("target_type", ""))
	if hit_all and aim != "single_ally":
		return _get_alive_enemies()
	if aim == "all_allies" or (hit_all and aim == "single_ally"):
		var allies: Array = []
		for m in party_members:
			if is_instance_valid(m) and m.is_alive:
				allies.append(m)
		if not allies.is_empty():
			return allies
	return [focus]


## Accepts the ability DICT (preferred) or a bare id — the dict is what carries element/vfx into
## AbilityVFX, and passing only the id was why 270 of 289 abilities rendered a generic swing.
func _spawn_ability_effects(ability: Variant, targets: Array) -> void:
	"""Spawn visual effects for an ability on all targets"""
	var canvas_transform = get_viewport().get_canvas_transform()

	for target in targets:
		if not is_instance_valid(target):
			continue

		# Find target sprite position
		var target_pos = Vector2.ZERO

		# Check if target is an enemy
		var enemy_idx = test_enemies.find(target)
		if enemy_idx >= 0 and enemy_idx < enemy_sprite_nodes.size():
			var sprite = enemy_sprite_nodes[enemy_idx]
			if is_instance_valid(sprite):
				target_pos = sprite.global_position

		# Check if target is a party member
		var party_idx = party_members.find(target)
		if party_idx >= 0 and party_idx < party_sprite_nodes.size():
			var sprite = party_sprite_nodes[party_idx]
			if is_instance_valid(sprite):
				target_pos = sprite.global_position

		if target_pos != Vector2.ZERO:
			EffectSystem.spawn_ability_effect(ability, target_pos)


## Cast tell: a converge-ring under the caster plus a brief element-tinted flash, fired the frame
## the ability starts. Fire-and-forget by design — an await here would enter the action pipeline
## and shift the execution watchdog's cadence.
func _spawn_cast_anticipation(caster_sprite: Variant, ability: Variant) -> void:
	if not is_instance_valid(caster_sprite):
		return
	## Delegates to _tier() rather than re-deriving the three-flag triple — a second copy is
	## how the five existing gate sites drift apart.
	var tier: int = _tier()
	if tier != BattleJuice.Tier.FULL and tier != BattleJuice.Tier.REDUCED:
		return
	var data: Dictionary = ability if ability is Dictionary else {"id": str(ability)}
	var vfx: Dictionary = AbilityVFX.resolve(data)
	var color: Color = vfx["color"] if vfx["color"] is Color else Color(1.6, 1.6, 1.8)
	BattleJuice.spawn_burst(caster_sprite.global_position, Vector2.ZERO, 8, color, -140.0)
	BattleJuice.flash_sprite(caster_sprite, color * 0.5, 0.0, 0.15)


## "" unless the sheet carries art named for this ability id — the one question a melee contact frame can ask, since the `animation` field names a shared bucket and never the art.
func _ability_sheet_anim(ability: Dictionary, animator: BattleAnimatorClass) -> String:
	var id: String = str(ability.get("id", ""))
	if id != "" and animator and animator.has_named_animation(id):
		return id
	return ""


## Bespoke per-ability art was unreachable: the engine asked for the ability's `animation` FIELD,
## which is a shared bucket ("buff", "skill", "cast_meta"), so a sheet carrying `battle_hymn` or
## `cleave` was never requested by that name. Prefer the ability ID when the sheet actually has it;
## otherwise nothing changes. Strictly additive — an unregistered id falls back exactly as before.
func _ability_anim_name(ability: Dictionary, animator: BattleAnimatorClass) -> String:
	var bespoke: String = _ability_sheet_anim(ability, animator)
	if bespoke != "":
		return bespoke
	return str(ability.get("animation", "cast"))


func _play_ability_animation(anim_type: String, animator: BattleAnimatorClass = null) -> void:
	"""Play animation based on ability animation type"""
	if not animator:
		animator = _get_current_combatant_animator()
	if not animator:
		return
	animator.play_named_animation(anim_type)


## ============================================================
## Ability Full Render (struktured 2026-07-16: "imagine I want to spotlight
## each attack and ability and exaggerate what it would look like and how
## long it would take... autobattle is kind of the other mode we have now")
## Manual play at Full Render speed performs every non-physical ability as a
## staged beat: battlefield dims, the caster steps out glowing their
## element, the spell travels, and damage lands AT the impact frame.
## Autobattle turns / turbo / 2x+ speeds keep the existing quick path.
## ============================================================

var _full_render_dmg_buffer = null  # null = pass-through; Array = buffering until impact
var _deaths_after_impact: Array = []  # enemy indices killed by a held hit, dissolved when it lands
var _full_render_dmg_attacker: Combatant = null  # caster captured at buffer-arm; flush restores it for attribution
var _full_render_depth: int = 0
var _full_render_dim_rect: ColorRect = null


## ⚠️ This is a SECOND style source: AbilityVFX.resolve feeds the cast anticipation and
## EffectSystem, while this feeds the release visual. For a Bard song the two used to disagree
## outright — resolve said DARK, this said BUFF — so the same ability read as a shadow bolt on
## the wind-up and a pale bloom on release. Musical abilities now defer to the resolver, which is
## the authored source; the element arms below keep their hand-tuned Full Render colours.
## test_bard_cast_vfx pins the agreement so the two cannot drift apart again.
func _full_render_element_style(ability: Dictionary) -> Dictionary:
	var resolved: Dictionary = AbilityVFX.resolve(ability)
	if str(resolved.get("shape", "")) == "chord":
		var mc: Color = resolved["color"] if resolved["color"] is Color else AbilityVFX.MUSIC_COLOR
		return {"color": mc, "effect": resolved["type"], "shape": "chord"}
	var is_heal: bool = str(ability.get("type", "")) == "healing" or int(ability.get("power", 0)) < 0
	match str(ability.get("element", "")):
		"fire":
			return {"color": Color(1.0, 0.45, 0.15), "effect": EffectSystem.EffectType.FIRE, "shape": "bolt"}
		"ice":
			return {"color": Color(0.55, 0.8, 1.0), "effect": EffectSystem.EffectType.ICE, "shape": "shards"}
		"lightning":
			## `power` rides along so the storm can scale with the -a / -aga tier; every other arm
			## ignores it. Taken from the resolver rather than re-derived — one ladder, one answer.
			return {"color": Color(1.0, 0.95, 0.4), "effect": EffectSystem.EffectType.LIGHTNING, "shape": "storm", "power": float(resolved.get("power", 1.0))}
		"holy":
			return {"color": Color(1.0, 0.95, 0.75), "effect": EffectSystem.EffectType.HOLY, "shape": "bloom"}
		"dark":
			return {"color": Color(0.6, 0.3, 0.9), "effect": EffectSystem.EffectType.DARK, "shape": "bloom"}
		_:
			if is_heal:
				return {"color": Color(0.5, 1.0, 0.6), "effect": EffectSystem.EffectType.HEAL, "shape": "bloom"}
			return {"color": Color(0.85, 0.9, 1.0), "effect": EffectSystem.EffectType.BUFF, "shape": "bloom"}


## Full Render gate: manual party turns at Full Render speed only — autobattle IS the fast mode.
## Takes the ACTING combatant from the action_executing signal — BattleManager.current_combatant is stale/null during the execution phase (v1 read it and Full Render never fired; struktured 2026-07-17).
func _full_render_active(caster: Combatant) -> bool:
	if turbo_mode or autogrind_console_mode or _chosen_scale() > 0.55:  # spotlight speeds = 1x AND 2x (struktured 2026-07-17); 0.55 splits 2x (0.5) from 4x (1.0)
		return false
	if caster == null or not (caster in BattleManager.player_party):
		return false
	## struktured asked for lightning "flashier and more absurd ... the whole screen is like a storm"
	## AND told us the autobattle system is "incredible to watch when u pop it off". This gate used
	## to require a MANUAL turn, so the player who asked for the spectacle was configured never to
	## see it. SPEED is the intent signal he already controls: at 1x/2x he is watching, at 4x+ he is
	## grinding, and the speed test above already draws that line. Automated turns now get the
	## cinematic at watching speeds; `full_render_on_autobattle` turns it off for anyone who
	## disagrees. (cowir-deploy could not photograph the storm for six attempts because of this.)
	var char_id: String = caster.combatant_name.to_lower().replace(" ", "_")
	var manual: bool = not AutobattleSystem.is_autobattle_enabled(char_id)
	var allowed: bool = manual or BattleJuice.flag("full_render_on_autobattle")
	print("[SHOWCASE] gate for %s: speed=%.2f manual=%s -> %s" % [caster.combatant_name, Engine.time_scale, str(manual), str(allowed)])
	return allowed


func _play_ability_full_render(caster: Combatant, caster_sprite: Node2D, animator: BattleAnimatorClass, ability: Dictionary, targets: Array) -> void:
	var style: Dictionary = _full_render_element_style(ability)
	var color: Color = style["color"]
	_flush_full_render_damage()  # a still-buffering previous beat (advance chains) flushes before we re-arm
	_full_render_dmg_buffer = []
	# By flush time _on_action_executed has cleared _last_acting_combatant (cycle-12 cache) — capture the caster now so replayed crit quips/attribution keep their speaker.
	_full_render_dmg_attacker = caster
	_full_render_depth += 1
	_full_render_set_dim(true)

	# Focus: caster steps out and glows their element while gather-motes converge.
	var caster_home: Vector2 = Vector2.ZERO
	var caster_valid: bool = caster_sprite != null and is_instance_valid(caster_sprite)
	if caster_valid:
		if not caster_sprite.has_meta("home_position"):
			caster_sprite.set_meta("home_position", caster_sprite.position)
		caster_home = caster_sprite.get_meta("home_position")
		var facing: float = -1.0 if party_sprite_nodes.has(caster_sprite) else 1.0
		var t := create_tween()
		caster_sprite.set_meta("attack_tween", t)
		t.tween_property(caster_sprite, "position", caster_home + Vector2(26 * facing, 0), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(caster_sprite, "modulate", Color(1.0 + color.r * 0.8, 1.0 + color.g * 0.8, 1.0 + color.b * 0.8), 0.16)
		_spawn_gather_motes(caster_sprite, color)
	if animator:
		animator.play_named_animation(_ability_anim_name(ability, animator))
	await get_tree().create_timer(0.24).timeout

	# Release: element visual travels/forms per target.
	if not is_instance_valid(self):
		return
	for target in targets:
		var ts = _get_combatant_sprite(target)
		if ts and is_instance_valid(ts):
			_full_render_release_visual(style, caster_sprite if caster_valid and is_instance_valid(caster_sprite) else null, ts)
	await get_tree().create_timer(0.12).timeout
	if not is_instance_valid(self):
		return

	# Impact: flash + shake + element effect + hit reaction, and the buffered damage lands NOW.
	_spawn_screen_flash(Color(color.r, color.g, color.b, 0.30), 0.3)
	EffectSystem._trigger_screen_shake(6.0, 0.22)
	var is_hostile: bool = style["effect"] != EffectSystem.EffectType.HEAL and style["effect"] != EffectSystem.EffectType.BUFF
	for target in targets:
		var ts2 = _get_combatant_sprite(target)
		if ts2 == null or not is_instance_valid(ts2):
			continue
		EffectSystem.spawn_effect(style["effect"], _stable_sprite_anchor(ts2), Callable(), 1.4)
		if is_hostile:
			var ta = _get_combatant_animator(target)
			if ta and is_instance_valid(ta):
				ta.play_hit()
			_apply_hit_flash(ts2)
	_flush_full_render_damage()
	await get_tree().create_timer(0.20).timeout
	if not is_instance_valid(self):
		return

	# Settle: caster returns, glow fades, battlefield undims.
	if caster_valid and is_instance_valid(caster_sprite):
		var settle := create_tween()
		caster_sprite.set_meta("attack_tween", settle)
		settle.tween_property(caster_sprite, "position", caster_home, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		settle.parallel().tween_property(caster_sprite, "modulate", rest_modulate(caster_sprite), 0.18)
	_full_render_depth = maxi(0, _full_render_depth - 1)
	if _full_render_depth == 0:
		_full_render_set_dim(false)


## Where a battler's BODY is. Its stable anchor is the centre of its FRAME, and a figure can stand well off that, so an
## effect aimed at the anchor lands beside the hero it hits (cowir-cutscenes 24028; the name is cowir-sprites', 24038).
## The anchor plus the idle figure's centre; the plain anchor when the frame cannot be read. Numbers and bars keep the frame.
func _figure_anchor(sprite: Node2D) -> Vector2:
	var anchor := _stable_sprite_anchor(sprite)
	if not is_instance_valid(sprite) or not (sprite is AnimatedSprite2D):
		return anchor
	var figure: Rect2 = AdvanceAuraClass.figure_rect_in_sprite(sprite as AnimatedSprite2D, &"idle")
	return anchor + figure.get_center() if figure.size.x > 0.0 else anchor


## Where a caster's HAND is, for what leaves it (a bolt, a staff's glow): the figure's leading edge, a little above its middle.
func _hand_anchor(sprite: Node2D, facing: float) -> Vector2:
	if not is_instance_valid(sprite) or not (sprite is AnimatedSprite2D):
		return _stable_sprite_anchor(sprite) + Vector2(40.0 * facing, -20.0)
	var figure: Rect2 = AdvanceAuraClass.figure_rect_in_sprite(sprite as AnimatedSprite2D, &"idle")
	if figure.size.x <= 0.0:
		return _stable_sprite_anchor(sprite) + Vector2(40.0 * facing, -20.0)
	return _figure_anchor(sprite) + Vector2(figure.size.x * 0.5 * facing, -figure.size.y * 0.15)


## A data/vfx_sequences.json id the ability names (AbilityVFX), or "" for the ordinary effects.
## A boss's fx_signature, cast BY that boss, plays sig_<monster_id> ("all the bosses need their own animated attacks").
func signature_sequence(caster: Combatant, ability_id: String) -> String:
	if caster == null or not is_instance_valid(caster) or ability_id == "":
		return ""
	var monster_id := str(caster.get_meta("monster_type", ""))
	if monster_id == "":
		return ""
	var entry = _load_monsters_data().get(monster_id, {})
	if not (entry is Dictionary):
		return ""
	## A boss may own more than one signature (the Rat King's Royal Flush, t337u): fx_signatures {ability_id: {sequence, card}}.
	var extra := _extra_signature(entry, ability_id)
	if not extra.is_empty():
		var extra_seq := str(extra.get("sequence", ""))
		return extra_seq if extra_seq != "" and not FractalFX.load_sequence(extra_seq).is_empty() else ""
	if str(entry.get("fx_signature", "")) != ability_id:
		return ""
	var seq_id := str(entry.get("fx_signature_sequence", "sig_" + monster_id))
	return seq_id if not FractalFX.load_sequence(seq_id).is_empty() else ""


## The monster row's fx_signatures entry for this ability, or {}.
static func _extra_signature(entry: Dictionary, ability_id: String) -> Dictionary:
	var all = entry.get("fx_signatures", {})
	if not (all is Dictionary) or not (all as Dictionary).has(ability_id) or not ((all as Dictionary)[ability_id] is Dictionary):
		return {}
	return (all as Dictionary)[ability_id]


## A tier-3 spell a PARTY member casts takes the screen like a boss signature (struktured batch 2): its vfx "glory" sequence.
func glory_sequence(caster: Combatant, ability: Dictionary) -> String:
	if caster == null or not is_instance_valid(caster) or not BattleManager.player_party.has(caster):
		return ""
	var vfx = ability.get("vfx", {})
	var seq_id := str(vfx.get("glory", "")) if vfx is Dictionary else ""
	return seq_id if seq_id != "" and not FractalFX.load_sequence(seq_id).is_empty() else ""


## The title card is not dead air (main 23890): a sequence's optional `windup` phase plays at the caster's hand for the
## card's whole length, so a Firaga is already gathering heat while its name is on screen. Not at turbo or in the console.
func _play_signature_windup(seq_id: String, caster_sprite: Node2D, windup: float, quiet: bool) -> bool:
	var phase = FractalFX.load_sequence(seq_id).get("windup", {})
	if quiet or not (phase is Dictionary) or (phase as Dictionary).is_empty() or caster_sprite == null or not is_instance_valid(caster_sprite):
		return false
	var facing: float = -1.0 if party_sprite_nodes.has(caster_sprite) else 1.0
	var hand: Vector2 = _hand_anchor(caster_sprite, facing)
	EffectSystem.run_element_phase(str(phase.get("kind", "gather")), hand, hand, 1.0, (phase as Dictionary).merged({"dur": windup}, true))
	return true


## Royal Flush's wind-up (t337u): a boss whose ultimate authors vfx.charge_glow throbs that colour for its whole charge
## turn while motes of its palette are drawn into it and bubble up at its feet. Off at release, break or battle end.
const CHARGE_GLOW_PULSE := 0.32
## The sheet animation a charging boss wears through its charge turn, when its sheet has one (cowir-sprites 29805).
const CHARGE_POSE: String = "charge"


func _boss_charge_glow(boss: Combatant, charging: bool) -> void:
	var sprite = _get_combatant_sprite(boss)
	if sprite == null or not is_instance_valid(sprite) or not (sprite is CanvasItem):
		return
	var old = sprite.get_meta("_charge_glow_tween") if sprite.has_meta("_charge_glow_tween") else null
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	if sprite.has_meta("_charge_glow_tween"):
		sprite.remove_meta("_charge_glow_tween")
	_lean_back(sprite, float((BattleManager._cadence_config(boss).get("look", {}) as Dictionary).get("lean", 0.0)) if charging else 0.0)
	if not charging:
		(sprite as CanvasItem).self_modulate = Color.WHITE
		return
	var ult: Dictionary = BattleManager._ultimate_ability_of(boss)
	var vfx = ult.get("vfx", {}) if not ult.is_empty() else BattleManager._cadence_config(boss).get("look", {})
	var raw = (vfx as Dictionary).get("charge_glow", null) if vfx is Dictionary else null
	if not (raw is Array) or (raw as Array).size() < 3:
		return
	var glow := Color(float(raw[0]), float(raw[1]), float(raw[2]))
	var palette := str((vfx as Dictionary).get("charge_palette", "rot"))
	var facing: float = -1.0 if party_sprite_nodes.has(sprite) else 1.0
	var tw := create_tween().set_loops()
	tw.tween_property(sprite, "self_modulate", glow, CHARGE_GLOW_PULSE).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_callback(func():
		if is_instance_valid(sprite):
			var hand: Vector2 = _hand_anchor(sprite, facing)
			var feet: Vector2 = _stable_sprite_anchor(sprite) + Vector2(0, 26)
			EffectSystem.run_element_phase("gather", hand, hand, 1.0, {"dur": CHARGE_GLOW_PULSE * 2.0, "count": 12, "palette": palette})
			EffectSystem.run_element_phase("rise", feet, feet, 0.8, {"dur": CHARGE_GLOW_PULSE * 2.0, "count": 6, "palette": palette, "ground_glow": true}))
	tw.tween_property(sprite, "self_modulate", Color.WHITE, CHARGE_GLOW_PULSE).set_trans(Tween.TRANS_SINE)
	sprite.set_meta("_charge_glow_tween", tw)


## A foe with no wind-up drawing leans back from the party while it charges: `px` of its own sheet, 0 stands it up again.
func _lean_back(sprite: Node2D, px: float) -> void:
	if not (sprite is AnimatedSprite2D) or (px == 0.0 and not sprite.has_meta("_lean_home")):
		return
	if not sprite.has_meta("_lean_home"):
		sprite.set_meta("_lean_home", (sprite as AnimatedSprite2D).offset.x)
	var away: float = 1.0 if party_sprite_nodes.has(sprite) else -1.0
	var tw := sprite.create_tween()
	tw.tween_property(sprite, "offset:x", float(sprite.get_meta("_lean_home")) + px * away, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The card, the bark and the push, then the sequence. Damage numbers wait for its impact like Fire's.
func _play_signature(caster: Combatant, caster_sprite: Node2D, animator: BattleAnimatorClass, ability: Dictionary, targets: Array, seq_id: String) -> void:
	_flush_full_render_damage()
	_full_render_dmg_buffer = []
	_full_render_dmg_attacker = caster
	var card: Dictionary = {}
	var entry = _load_monsters_data().get(str(caster.get_meta("monster_type", "")), {})
	var extra_sig: Dictionary = _extra_signature(entry, str(ability.get("id", ""))) if entry is Dictionary else {}
	if not extra_sig.is_empty() and extra_sig.get("card") is Dictionary:
		card = extra_sig["card"]
	elif entry is Dictionary and entry.get("fx_signature_card") is Dictionary:
		card = entry["fx_signature_card"]
	var monster_id := str(caster.get_meta("monster_type", ""))
	var is_boss := monster_id != ""
	# A party glory spell is shown once per SPELL per battle at 1x; a boss's once per boss (each extra signature its own).
	var shown_key := monster_id if is_boss else "glory:" + str(ability.get("id", seq_id))
	if is_boss and not extra_sig.is_empty():
		shown_key = monster_id + ":" + str(ability.get("id", ""))
	var quiet: bool = not signature_sound_allowed()
	# He plays at 4x (cowir-main 2026-11-01): a boss's FIRST signature each battle is shown at 1x pacing, later ones compress.
	var slowed := false
	var restore_to := _hitlag_base_scale
	var picked_at_slow := _battle_speed_index
	if not quiet and not _signatures_shown.has(shown_key) and restore_to > BATTLE_SPEEDS[0]:
		_set_battle_time_scale(BATTLE_SPEEDS[0])
		slowed = true
	_signatures_shown[shown_key] = true
	var windup := SIGNATURE_WINDUP
	var bark := str(card.get("bark", ""))
	if bark != "" and not quiet:
		var sec: float = SoundManager.play_voiced_line(caster.combatant_name, bark, self)
		windup = maxf(windup, sec * Engine.time_scale)
	var summon_art := summon_art_for(str(ability.get("id", "")))
	if not summon_art.is_empty():
		windup = maxf(windup, SUMMON_RISE)
	var seq_total := sequence_total(seq_id)
	BattleManager.presentation_hold = maxf(BattleManager.presentation_hold, windup + seq_total + 0.2)
	if not quiet and is_boss:
		SoundManager.play_flourish("boss_signature_card")
	BattleManager.presentation_hold += SIGNATURE_HITSTOP
	_show_signature_card(card, ability, windup)
	if not summon_art.is_empty():
		_show_summon_splash(summon_art, windup)
	# The stage is the boss's for the whole beat: dimmed, the backdrop tinted to its palette (cowir-main 2026-11-04).
	_signature_stage(true, signature_tint(seq_id))
	if caster_sprite != null and is_instance_valid(caster_sprite) and BattleJuice.camera_rig != null:
		BattleJuice.camera_rig.punch_zoom(_stable_sprite_anchor(caster_sprite), SIGNATURE_PUSH, windup)
	_play_signature_windup(seq_id, caster_sprite, windup, quiet)
	await get_tree().create_timer(windup).timeout
	if not is_instance_valid(self):
		return
	SoundManager.stop_voiced_line(self)
	var began := Time.get_ticks_msec()
	var cue := signature_cue(caster)
	if cue != "" and not quiet:
		SoundManager.play_flourish(cue)
	_spawn_signature_wave(caster, caster_sprite, ability, targets, seq_id)
	await _play_ability_sequence(caster, caster_sprite, animator, ability, targets, seq_id, true)
	if not is_instance_valid(self):
		return
	# Hit-stop AFTER the impact frame, so cowir-sfx's one-sample cue still booms on the hit (21569, option a).
	if not quiet:
		_begin_hitlag(SIGNATURE_HITSTOP * HITLAG_SCALE)
	var left := seq_total - float(Time.get_ticks_msec() - began) / 1000.0 * Engine.time_scale
	if left > 0.0:
		await get_tree().create_timer(left).timeout
	if not is_instance_valid(self):
		return
	_signature_stage(false, Color.TRANSPARENT)
	_hide_summon_splash()
	# A speed the player picked during the beat stands (1x included); only an untouched beat is put back.
	if slowed and _battle_speed_index == picked_at_slow:
		_set_battle_time_scale(restore_to)


## A summon ability's art (SummonArt reads sprite_manifest.json's summon_art), {} for anything else.
static func summon_art_for(ability_id: String) -> Dictionary:
	return SummonArt.for_ability(ability_id)


## struktured 2026-11-01 "ridiculous summons": the circle opens centre stage and the figure rises out of it over `rise`.
func _show_summon_splash(art: Dictionary, rise: float) -> void:
	var old := get_node_or_null("SummonSplash")
	if old:
		# Detached first, as the signature card: a queued node keeps its name, so the new splash would be renamed and never dismissed.
		remove_child(old)
		old.queue_free()
	var root := Node2D.new()
	root.name = "SummonSplash"
	root.z_index = 2
	add_child(root)
	var vp := get_viewport_rect().size
	var base := Vector2(vp.x * 0.5, vp.y * 0.76)
	var circle_tex = load(str(art.get("circle", ""))) if str(art.get("circle", "")) != "" else null
	if circle_tex is Texture2D:
		var c := Sprite2D.new()
		c.name = "Circle"
		c.texture = circle_tex
		c.position = base
		c.scale = Vector2.ZERO
		root.add_child(c)
		var cs := vp.x * 0.42 / float((circle_tex as Texture2D).get_width())
		create_tween().tween_property(c, "scale", Vector2(cs, cs), rise * 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var fig_tex = load(str(art.get("figure", "")))
	if not (fig_tex is Texture2D):
		return
	var tex := fig_tex as Texture2D
	var f := Sprite2D.new()
	f.name = "Figure"
	f.texture = tex
	f.offset = Vector2(0, -tex.get_height() * 0.5)
	var fs := minf(vp.y * 0.6 / float(tex.get_height()), vp.x * 0.6 / float(tex.get_width()))
	f.scale = Vector2(fs, fs)
	f.position = base + Vector2(0, vp.y * 0.3)
	f.modulate.a = 0.0
	root.add_child(f)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(f, "position", base, rise * 0.85).set_delay(rise * 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(f, "modulate:a", 0.95, rise * 0.5).set_delay(rise * 0.15)


func _hide_summon_splash() -> void:
	var root := get_node_or_null("SummonSplash")
	if root == null:
		return
	root.name = "SummonSplashLeaving"
	var tw := create_tween()
	tw.tween_property(root, "modulate:a", 0.0, 0.3)
	tw.tween_callback(root.queue_free)


## A self-aimed signature (a buff, a summon) still has to land on the PARTY: sig_<id>_wave rolls from the boss to each of them.
func _spawn_signature_wave(caster: Combatant, caster_sprite: Node2D, ability: Dictionary, targets: Array, seq_id: String) -> void:
	if not (targets.size() == 1 and targets[0] == caster) or caster_sprite == null or not is_instance_valid(caster_sprite):
		return
	var wave_id := seq_id + "_wave"
	if FractalFX.load_sequence(wave_id).is_empty():
		return
	var intensity := cast_intensity(caster, ability)
	for member in BattleManager.player_party:
		var ms = _get_combatant_sprite(member)
		if member == null or not is_instance_valid(member) or not member.is_alive or ms == null:
			continue
		EffectSystem.spawn_sequence(wave_id, _stable_sprite_anchor(caster_sprite), _stable_sprite_anchor(ms),
			float(intensity["k"]), {}, int(intensity["tier"]))


## The sequence's own "tint" ([r, g, b]) or a neutral dusk, for the backdrop under a signature.
static func signature_tint(seq_id: String) -> Color:
	var t = FractalFX.load_sequence(seq_id).get("tint", null)
	if t is Array and (t as Array).size() >= 3:
		return Color(float(t[0]), float(t[1]), float(t[2]), SIGNATURE_TINT_ALPHA)
	return Color(0.25, 0.1, 0.35, SIGNATURE_TINT_ALPHA)


func _signature_stage(on: bool, tint: Color) -> void:
	_full_render_set_dim(on)
	var rect := get_node_or_null("SignatureTint") as ColorRect
	if rect == null:
		if not on:
			return
		rect = ColorRect.new()
		rect.name = "SignatureTint"
		rect.anchors_preset = Control.PRESET_FULL_RECT
		rect.size = get_viewport_rect().size
		rect.z_index = -6
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rect.color = Color(tint.r, tint.g, tint.b, 0.0)
		add_child(rect)
	if on:
		rect.color = Color(tint.r, tint.g, tint.b, rect.color.a)
	var tw := create_tween()
	tw.tween_property(rect, "color:a", tint.a if on else 0.0, 0.2)
	if not on:
		rect.name = "SignatureTintLeaving"  # a cast during the fade builds its own tint instead of reusing this dying one
		tw.tween_callback(rect.queue_free)


## Secret of Mana-style (struktured 2026-11-01): how grand a cast LOOKS follows its caster's level and stat. Presentation only.
const INTENSITY_TIERS := [0.0, 0.35, 0.7]  # score at which tiers 1, 2 and 3 begin
const INTENSITY_LEVEL_CAP := 58.0  # the Calibrant's level, the top of the ladder
const INTENSITY_STAT_GLORY := 1000.0  # a stat this high reads as full glory (Mordaine's magic is 941)


## {k: size/shake multiplier 0.8-1.5, tier: 1-3, score: 0-1}; 60% level, 40% the cast's stat on a log scale.
func cast_intensity(caster: Combatant, ability: Dictionary) -> Dictionary:
	var level := 1.0
	var stat := 0.0
	if caster != null and is_instance_valid(caster):
		level = float(caster.job_level)
		var entry = _load_monsters_data().get(str(caster.get_meta("monster_type", "")), {})
		if entry is Dictionary and entry.has("level"):
			level = float(entry["level"])
		var physical := str(ability.get("type", "")) == "physical"
		stat = float(caster.get_buffed_stat("attack" if physical else "magic", caster.attack if physical else caster.magic))
	return intensity_for(level, stat)


static func intensity_for(level: float, stat: float) -> Dictionary:
	var lv := clampf((level - 1.0) / (INTENSITY_LEVEL_CAP - 1.0), 0.0, 1.0)
	var st := clampf(log(1.0 + maxf(stat, 0.0)) / log(1.0 + INTENSITY_STAT_GLORY), 0.0, 1.0)
	var score := 0.6 * lv + 0.4 * st
	var tier := 1
	for i in INTENSITY_TIERS.size():
		if score >= float(INTENSITY_TIERS[i]):
			tier = i + 1
	return {"k": lerpf(0.8, 1.5, score), "tier": tier, "score": score}


## A sequence's whole length in battle seconds, recursion included (FractalFX.play's own sum).
static func sequence_total(seq_id: String) -> float:
	var seq: Dictionary = FractalFX.load_sequence(seq_id)
	var start := float(seq.get("start", 0.0))
	var total := 0.0
	for phase in seq.get("phases", []):
		if phase is Dictionary:
			total = maxf(total, start + float(phase.get("at", 0.0)) + FractalFX.phase_duration(phase))
	return total


## Signature sounds play at every speed the player picks, 4x included; only autogrind/turbo is silent (cowir-main 21194).
## Seconds between one target's cut and the next as a line-wide melee move passes along the enemies.
const MELEE_EACH_STAGGER := 0.05
## A line-wide sequence names the `span` (px) it was authored for; it is scaled to (the targets' extent + PAD) / span,
## within these bounds, so it covers the foes it hits and no more.
const LINE_SPAN_PAD := 160.0
const LINE_SPAN_MIN := 0.45
const LINE_SPAN_MAX := 1.3
## The key INSIDE an ability's `vfx` that names a monster's physical family. Not the row's own `family`: that one is the
## spell line a shop sells by (ShopScene, AbilityFacts), and one key with two meanings bites the first hybrid row (battle 24017).
const FAMILY_KEY := "family"
## A family sequence authored at 1.0 fits a figure this tall on screen; a bigger or smaller attacker scales it, within bounds.
const FAMILY_REFERENCE_PX := 150.0
const FAMILY_SCALE_MIN := 0.7
const FAMILY_SCALE_MAX := 2.0
const FAMILY_ELEMENT_TINTS := {"dark": "void", "ice": "frost", "fire": "flame", "holy": "holy", "poison": "rot"}
const FAMILY_EFFECT_TINTS := {"poison": "rot", "curse": "void"}
## A status that LANDS plays its own beat at the target; anything not listed lands with its aura alone.
const LANDED_BEATS := {"stun": "landed_stun", "blind": "landed_blind", "sleep": "landed_sleep",
	## Every status the game TINTS lands with a beat (adhoc, main 24001): afflictions rise off the body, the
	## mind-benders close in on the head, a boon lifts. Derived guard: test_a_buff_lands_where_you_can_see_it.
	"poison": "landed_poison", "burning": "landed_burning", "curse": "landed_curse",
	"confuse": "landed_confuse", "fear": "landed_fear", "charm": "landed_charm", "regen": "landed_regen"}
const FIZZLE_BEAT := "fizzle"
## A melee move resolves its damage and statuses at the action's START and arrives `_last_contact_in` later
## (0.17 s at the FULL tier, 0.12 below it: _animate_melee_attack). Outcome beats wait out what is left of this, so
## Shield Bash's stars never pop before the shield lands (battle 23786).
var _melee_contact_timer: SceneTreeTimer = null


## Provoke's status carries the taunter's name ("taunted_<name>"), so it is matched by its prefix.
static func landed_beat(status: String) -> String:
	if status.begins_with("taunted_"):
		return "landed_taunt"
	return str(LANDED_BEATS.get(status, ""))


func signature_sound_allowed() -> bool:
	return not turbo_mode and not autogrind_console_mode


## The leader's limit-break stinger, or "" at turbo / in the console, where swapping the bed every limit break was a dropout.
func limit_break_stinger_key(participants: Array) -> String:
	if not signature_sound_allowed() or participants.is_empty() or not participants[0] is Combatant:
		return ""
	var leader: Combatant = participants[0]
	var job_id: String = str(leader.job.get("id", "fighter")) if leader.job else "fighter"
	var stinger_key := "job_%s_special" % job_id
	return stinger_key if SoundManager.music_is_available(stinger_key) else ""


## The sound paired to a boss's signature sequence, timed to its beats; "" when none is recorded.
func signature_cue(caster: Combatant) -> String:
	if caster == null or not is_instance_valid(caster):
		return ""
	var key := "boss_signature_" + str(caster.get_meta("monster_type", ""))
	return key if SoundManager._sfx_manifest.has(key) else ""


func _show_signature_card(card: Dictionary, ability: Dictionary, hold: float) -> void:
	var title := str(card.get("title", ability.get("name", "")))
	if title == "":
		return
	var old := get_node_or_null("UI/SignatureCard")
	if old:
		# Detached first: a queued node keeps the name until frame end, so the new card would be renamed and lost.
		old.get_parent().remove_child(old)
		old.queue_free()
	var panel := PanelContainer.new()
	panel.name = "SignatureCard"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.03, 0.08, 0.88)
	style.border_color = Color(1.0, 0.82, 0.35, 0.9)
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var head := Label.new()
	head.text = title
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", TextScale.scaled(30))
	head.add_theme_color_override("font_color", Color(1.0, 0.9, 0.55))
	box.add_child(head)
	var sub := str(card.get("subtitle", ""))
	if sub != "":
		var line := Label.new()
		line.text = sub
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size = Vector2(520, 0)
		line.add_theme_font_size_override("font_size", TextScale.scaled(15))
		box.add_child(line)
	var ui := get_node_or_null("UI")
	if ui == null:
		return
	ui.add_child(panel)
	panel.z_index = 90
	panel.reset_size()
	# A long title at a large Text Size ran off both edges: past the screen, it wraps to fit instead (2026-11-05).
	var vp := get_viewport_rect().size
	var max_w := vp.x - 2.0 * SIGNATURE_CARD_EDGE
	if panel.size.x > max_w:
		var inner := max_w - style.content_margin_left - style.content_margin_right
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		head.custom_minimum_size.x = inner
		for c in box.get_children():
			if c is Label and c != head:
				(c as Label).custom_minimum_size.x = minf((c as Label).custom_minimum_size.x, inner)
		panel.size = Vector2.ZERO
		panel.reset_size()
	panel.position = Vector2(maxf((vp.x - panel.size.x) * 0.5, SIGNATURE_CARD_EDGE), SIGNATURE_CARD_TOP)
	panel.modulate.a = 0.0
	var tw := panel.create_tween()
	tw.tween_property(panel, "modulate:a", 1.0, 0.12)
	tw.tween_interval(maxf(hold, 0.3))
	tw.tween_property(panel, "modulate:a", 0.0, 0.25)
	tw.tween_callback(panel.queue_free)


## A chunky cheese wedge pops when Cheese It! actually fires (struktured 2026-11-30:
## "maybe we need a cheese animation to pop up on the screen"). A refused recast still
## gets the title card, but not the wedge. The tween is fire-and-forget — it never
## extends presentation_hold or the signature-card hold — and turbo / autogrind skip
## it so a grind is not waiting on a 1s splash.
func _show_cheese_it_popup(combatant: Combatant) -> void:
	if turbo_mode or autogrind_console_mode:
		return
	var ui := get_node_or_null("UI")
	if ui == null:
		return
	var old := ui.get_node_or_null(CHEESE_POPUP_NAME)
	if old:
		# Detached first: a queued node keeps the name until frame end, so the new splash would be renamed and lost.
		old.get_parent().remove_child(old)
		old.queue_free()
	var tex: Texture2D = HybridSpriteLoaderClass.load_battle_effect_texture("cheese_wedge")
	if tex == null:
		return
	var root := Node2D.new()
	root.name = CHEESE_POPUP_NAME
	root.z_index = 89  # under the title card (90): at a large Text Size the card reaches down to it
	root.position = _cheese_it_popup_anchor(combatant, ui)
	ui.add_child(root)

	var wedge := Sprite2D.new()
	wedge.name = "Wedge"
	wedge.texture = tex
	wedge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	wedge.centered = true
	var s: float = CHEESE_POPUP_SCALE
	wedge.scale = Vector2(s * 0.15, s * 0.05)
	root.add_child(wedge)

	root.process_mode = Node.PROCESS_MODE_ALWAYS
	_spawn_cheese_crumbs(root)
	_spawn_cheese_sparkles(root)
	_drive_cheese_popup(root, wedge, s)


## Above the Rat King's crown, over the spot he steps back to, so it hides nobody; with no sprite, just below the signature card, mid-screen.
func _cheese_it_popup_anchor(combatant: Combatant, ui: Node) -> Vector2:
	var sprite: Node2D = _get_combatant_sprite(combatant)
	if sprite != null and is_instance_valid(sprite) and ui is CanvasItem:
		var figure := AdvanceAuraClass.figure_rect_in_sprite(sprite as AnimatedSprite2D, &"idle") if sprite is AnimatedSprite2D else Rect2()
		var top := Vector2(figure.get_center().x, figure.position.y) if figure.size.y > 0.0 else Vector2(0, -48)
		var rest: Vector2 = _stable_sprite_anchor(sprite) - sprite.global_position
		var at: Vector2 = sprite.get_global_transform_with_canvas().origin + rest + top - Vector2(0, CHEESE_WEDGE_FOOT * CHEESE_POPUP_SCALE + CHEESE_HEAD_GAP)
		return (ui as CanvasItem).get_global_transform_with_canvas().affine_inverse() * at
	var vp := get_viewport_rect().size
	return Vector2(vp.x * 0.5, maxf(SIGNATURE_CARD_TOP + 140.0, vp.y * 0.42))


## Wall-clock driver so a slowed or hastened battle speed cannot stall or rush the 1s splash.
## Not awaited by the caller — this is fire-and-forget and never holds the action queue.
func _drive_cheese_popup(root: Node2D, wedge: Sprite2D, s: float) -> void:
	var t0: int = Time.get_ticks_msec()
	while is_instance_valid(root) and is_instance_valid(wedge):
		var t: float = clampf(float(Time.get_ticks_msec() - t0) / 1000.0 / CHEESE_POPUP_SECS, 0.0, 1.0)
		_cheese_wedge_pose(wedge, s, t)
		if t >= 1.0:
			break
		# process_always + ignore_time_scale: keep ticking during a card hold or a 4x grind skip.
		await get_tree().create_timer(0.016, true, true).timeout
	if is_instance_valid(root):
		root.queue_free()


## t is 0..1 over CHEESE_POPUP_SECS: pop and squash, stretch, wobble, then shrink and fly off.
func _cheese_wedge_pose(wedge: Sprite2D, s: float, t: float) -> void:
	if wedge == null or not is_instance_valid(wedge):
		return
	var scale_m := Vector2(s, s)
	var pos := Vector2.ZERO
	var rot := 0.0
	var alpha := 1.0
	if t < 0.12:
		var u: float = t / 0.12
		var e: float = 1.0 - pow(1.0 - u, 3.0)
		scale_m = Vector2(s, s) * Vector2(lerpf(0.15, 1.22, e), lerpf(0.05, 0.72, e))
		pos.y = lerpf(16.0, -10.0, e)
	elif t < 0.22:
		var u: float = (t - 0.12) / 0.10
		scale_m = Vector2(s, s) * Vector2(lerpf(1.22, 0.88, u), lerpf(0.72, 1.20, u))
		pos.y = lerpf(-10.0, 0.0, u)
		rot = lerpf(0.0, -10.0, u)
	elif t < 0.32:
		var u: float = (t - 0.22) / 0.10
		scale_m = Vector2(s, s) * Vector2(lerpf(0.88, 1.0, u), lerpf(1.20, 1.0, u))
		rot = lerpf(-10.0, 8.0, u)
	elif t < 0.74:
		var u: float = (t - 0.32) / 0.42
		rot = 8.0 * cos(u * PI * 2.2) * (1.0 - u)
		pos.y = -6.0 * sin(u * PI * 2.0) * (1.0 - u)
	else:
		var u: float = (t - 0.74) / 0.26
		var e: float = u * u
		scale_m = Vector2(s, s) * (1.0 - e)
		pos = Vector2(36.0, -80.0) * e
		rot = lerpf(0.0, 28.0, e)
		alpha = 1.0 - clampf((u - 0.15) / 0.85, 0.0, 1.0)
	wedge.scale = scale_m
	wedge.position = pos
	wedge.rotation_degrees = rot
	wedge.modulate.a = alpha


func _spawn_cheese_crumbs(root: Node2D) -> void:
	var crumb_tex := _cheese_blob_texture(Color(0.93, 0.70, 0.16, 1.0), Color(0.55, 0.30, 0.05, 1.0))
	var bursts: Array[Vector2] = [
		Vector2(-22, -10), Vector2(24, -14), Vector2(-10, 18),
		Vector2(18, 16), Vector2(-26, 8), Vector2(10, -22),
	]
	for i in bursts.size():
		var crumb := Sprite2D.new()
		crumb.texture = crumb_tex
		crumb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		crumb.scale = Vector2(1.4, 1.4)
		crumb.modulate.a = 0.0
		root.add_child(crumb)
		var dest: Vector2 = bursts[i]
		var ctw := crumb.create_tween()
		ctw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		ctw.set_ignore_time_scale(true)
		ctw.tween_property(crumb, "modulate:a", 1.0, 0.06)
		ctw.parallel().tween_property(crumb, "position", dest, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ctw.chain().tween_property(crumb, "position", dest + Vector2(0, 18), 0.32).set_trans(Tween.TRANS_SINE)
		ctw.parallel().tween_property(crumb, "modulate:a", 0.0, 0.32)
		ctw.parallel().tween_property(crumb, "scale", Vector2(0.4, 0.4), 0.32)


func _spawn_cheese_sparkles(root: Node2D) -> void:
	var spark_tex := _cheese_sparkle_texture()
	var spots: Array[Vector2] = [
		Vector2(-36, -28), Vector2(34, -22), Vector2(22, 26), Vector2(-20, 24),
	]
	for i in spots.size():
		var spark := Sprite2D.new()
		spark.texture = spark_tex
		spark.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spark.position = spots[i]
		spark.scale = Vector2.ZERO
		spark.modulate = Color(1.0, 0.95, 0.65, 0.0)
		root.add_child(spark)
		var stw := spark.create_tween()
		stw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		stw.set_ignore_time_scale(true)
		stw.tween_interval(0.08 + 0.06 * i)
		stw.tween_property(spark, "scale", Vector2(1.6, 1.6), 0.10)
		stw.parallel().tween_property(spark, "modulate:a", 1.0, 0.08)
		stw.chain().tween_property(spark, "scale", Vector2(0.4, 0.4), 0.18)
		stw.parallel().tween_property(spark, "modulate:a", 0.0, 0.18)
		stw.chain().tween_property(spark, "scale", Vector2(1.2, 1.2), 0.10)
		stw.parallel().tween_property(spark, "modulate:a", 0.85, 0.08)
		stw.chain().tween_property(spark, "scale", Vector2.ZERO, 0.16)
		stw.parallel().tween_property(spark, "modulate:a", 0.0, 0.16)


func _cheese_blob_texture(fill: Color, outline: Color) -> Texture2D:
	var img := Image.create(5, 5, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for p in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0),
			Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1),
			Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2),
			Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3),
			Vector2i(2, 4)]:
		img.set_pixelv(p, fill)
	for p in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(0, 1), Vector2i(4, 1),
			Vector2i(0, 2), Vector2i(4, 2), Vector2i(1, 3), Vector2i(3, 3), Vector2i(2, 4)]:
		img.set_pixelv(p, outline)
	return ImageTexture.create_from_image(img)


func _cheese_sparkle_texture() -> Texture2D:
	var img := Image.create(7, 7, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var gold := Color(1.0, 0.95, 0.55, 1.0)
	var white := Color(1.0, 1.0, 0.9, 1.0)
	for i in 7:
		img.set_pixel(3, i, gold)
		img.set_pixel(i, 3, gold)
	img.set_pixel(3, 3, white)
	img.set_pixel(2, 2, gold)
	img.set_pixel(4, 2, gold)
	img.set_pixel(2, 4, gold)
	img.set_pixel(4, 4, gold)
	return ImageTexture.create_from_image(img)


func _ability_sequence(ability: Dictionary) -> String:
	return str(AbilityVFX.resolve(ability).get("sequence", ""))


## A physical ability's `vfx.<key>` sequence ("melee", "melee_each", "melee_crit"), or "" when it names none that exists.
static func melee_overlay(ability: Dictionary, key: String) -> String:
	var vfx = ability.get("vfx", {})
	var id := str(vfx.get(key, "")) if vfx is Dictionary else ""
	## A monster's physical move names a FAMILY in its vfx instead (bite, claw, slam, spit …): `family_<name>` draws the move, and
	## `family_<name>_hit` each target of a line-wide one. An authored `vfx.melee` always wins.
	var family := str(vfx.get(FAMILY_KEY, "")) if vfx is Dictionary else ""
	if id == "" and family != "":
		match key:
			"melee":
				id = "family_" + family
			"melee_each":
				id = "family_" + family + "_hit"
	return id if id != "" and not FractalFX.load_sequence(id).is_empty() else ""


## The accent a family sequence is drawn in for this ability: its own `vfx.palette`, else its element, else its rider.
static func family_tint(ability: Dictionary) -> String:
	var vfx = ability.get("vfx", {})
	if vfx is Dictionary and str(vfx.get("palette", "")) != "":
		return str(vfx["palette"])
	var by_element: String = str(FAMILY_ELEMENT_TINTS.get(str(ability.get("element", "")), ""))
	return by_element if by_element != "" else str(FAMILY_EFFECT_TINTS.get(str(ability.get("effect", "")), ""))


## How much bigger than a hero-sized attacker this one is drawn: a rat's bite and a dragon's are not the same size
## (main 23999). The idle frame's FIGURE on screen against FAMILY_REFERENCE_PX, floored and capped.
func _attacker_scale(sprite: Node2D) -> float:
	if not (sprite is AnimatedSprite2D):
		return 1.0
	var spr := sprite as AnimatedSprite2D
	if spr.sprite_frames == null or not spr.sprite_frames.has_animation(&"idle") or spr.sprite_frames.get_frame_count(&"idle") == 0:
		return 1.0
	var tex := spr.sprite_frames.get_frame_texture(&"idle", 0)
	if tex == null:
		return 1.0
	var tall: float = AdvanceAuraClass.figure_rect_of(tex).size.y * absf(spr.scale.y)
	return clampf(tall / FAMILY_REFERENCE_PX, FAMILY_SCALE_MIN, FAMILY_SCALE_MAX)


## Fighter and Rogue physical abilities (sprites 23767): the lunge, the hit and the damage stay _animate_melee_attack's;
## this draws the move AROUND them. A sequence's phases are authored from CONTACT; its `start` is replaced by the
## lunge's own contact time, so the move lands on the hit at every tier and nothing here waits. `melee` plays once (at its target, or at the centre of the line for an all-enemies
## move); `melee_each` plays on every target, staggered along the line as the edge passes. Turbo/console: impact only.
func _play_melee_overlay(caster: Combatant, caster_sprite: Node2D, ability: Dictionary, targets: Array) -> void:
	var seq_id := melee_overlay(ability, "melee")
	if seq_id == "" or caster_sprite == null or not is_instance_valid(caster_sprite):
		return
	var anchors: Array[Vector2] = []
	for target in targets:
		var ts = _get_combatant_sprite(target)
		if ts != null and is_instance_valid(ts):
			anchors.append(_figure_anchor(ts))
	if anchors.is_empty():
		return
	var span := line_span(anchors)
	var centre: Vector2 = span.get_center()
	var intensity := cast_intensity(caster, ability)
	var power := float(AbilityVFX.resolve(ability)["power"]) * float(intensity["k"])
	## A line-wide move is drawn ACROSS the targets it hits, not at their average: authored for a `span` px line, it
	## is scaled to the line it actually has, so two foes side by side get a crescent their size and two far apart
	## get one that reaches both (struktured via main 24179/24186: "aims center").
	var authored_span := float(FractalFX.load_sequence(seq_id).get("span", 0.0))
	if authored_span > 0.0:
		power *= clampf((maxf(span.size.x, span.size.y) + LINE_SPAN_PAD) / authored_span, LINE_SPAN_MIN, LINE_SPAN_MAX)
	var tint := ""
	## A family sequence is sized to the creature that throws it and tinted by the move; an authored one is neither.
	if seq_id.begins_with("family_"):
		power *= _attacker_scale(caster_sprite)
		tint = family_tint(ability)
	var tier := int(intensity["tier"])
	var compact := not signature_sound_allowed()
	var from := _figure_anchor(caster_sprite)
	## The lunge's own contact, not the sequence's authored 0.17: below the FULL tier the approach is 0.05 s shorter,
	## and an effect that lands after its hit is the jank this exists to remove (main 23818).
	var contact := _last_contact_in
	EffectSystem.spawn_sequence(seq_id, from, centre, power, {}, tier, compact, contact, Vector2.INF, tint)
	var each := melee_overlay(ability, "melee_each")
	if each == "":
		return
	## Nearest the attacker first: the edge reaches the party's side of the line before the far side.
	anchors.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(from) < b.distance_squared_to(from))
	for i in anchors.size():
		var delay := 0.0 if compact else contact + MELEE_EACH_STAGGER * float(i)
		if delay <= 0.0:
			EffectSystem.spawn_sequence(each, from, anchors[i], power, {}, tier, compact)
		else:
			get_tree().create_timer(delay).timeout.connect(_spawn_outcome_sequence.bind(each, from, anchors[i], power, tier))


## The sequence a `vfx.ranged` physical move delivers with ("" when it is not one, or names none): each target's
## own splat for a line-wide move, the single projectile otherwise.
static func _ranged_sequence(ability: Dictionary, targets: Array) -> String:
	var vfx = ability.get("vfx", {})
	if not (vfx is Dictionary) or not bool(vfx.get("ranged", false)) or targets.is_empty():
		return ""
	return melee_overlay(ability, "melee_each" if targets.size() > 1 else "melee")


## The `start_at` that plays a sequence `lead` seconds later than it is authored (a thrower's wind-up); -1 = as authored.
static func sequence_start_after(seq_id: String, lead: float) -> float:
	if lead <= 0.0:
		return -1.0
	return float(FractalFX.load_sequence(seq_id).get("start", 0.0)) + lead


## The box around a set of target points (a zero-size rect at the point for one target).
static func line_span(points: Array) -> Rect2:
	if points.is_empty():
		return Rect2()
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	return box


## A ranged line-wide move's one cloud over the whole target line; each target's own splat is the cast path's.
func _play_melee_cloud(caster: Combatant, caster_sprite: Node2D, ability: Dictionary, targets: Array, lead: float = 0.0) -> void:
	var seq_id := melee_overlay(ability, "melee")
	if seq_id == "" or caster_sprite == null or not is_instance_valid(caster_sprite):
		return
	var points: Array = []
	for target in targets:
		var ts = _get_combatant_sprite(target)
		if ts != null and is_instance_valid(ts):
			points.append(_figure_anchor(ts))
	if points.is_empty():
		return
	var span := line_span(points)
	var k := _attacker_scale(caster_sprite)
	var authored_span := float(FractalFX.load_sequence(seq_id).get("span", 0.0))
	if authored_span > 0.0:
		k *= clampf((maxf(span.size.x, span.size.y) + LINE_SPAN_PAD) / authored_span, LINE_SPAN_MIN, LINE_SPAN_MAX)
	EffectSystem.spawn_sequence(seq_id, _figure_anchor(caster_sprite), span.get_center(),
		k, {}, 1, not signature_sound_allowed(), sequence_start_after(seq_id, lead), Vector2.INF, family_tint(ability))


func _spawn_outcome_sequence(seq_id: String, from: Vector2, to: Vector2, power: float = 1.0, tier: int = 1) -> void:
	if is_instance_valid(self) and is_inside_tree():
		EffectSystem.spawn_sequence(seq_id, from, to, power, {}, tier)


## A landed effect gets its own beat and a failed one a visibly different fizzle (main 23768), at the combatant it
## happened to. Not at turbo or in the grind console: an outcome beat is never the impact.
func _play_outcome_beat(seq_id: String, combatant: Combatant, from_combatant: Combatant = null) -> void:
	if seq_id == "" or not signature_sound_allowed() or combatant == null or not is_instance_valid(combatant):
		return
	var sprite = _get_combatant_sprite(combatant)
	if sprite == null or not is_instance_valid(sprite):
		return
	var to := _figure_anchor(sprite)
	var from := to
	var from_sprite = _get_combatant_sprite(from_combatant) if from_combatant != null and is_instance_valid(from_combatant) else null
	if from_sprite != null and is_instance_valid(from_sprite):
		from = _figure_anchor(from_sprite)
	var wait := _melee_contact_timer.time_left if _melee_contact_timer != null else 0.0
	if wait > 0.0:
		get_tree().create_timer(wait).timeout.connect(_spawn_outcome_sequence.bind(seq_id, from, to))
	else:
		EffectSystem.spawn_sequence(seq_id, from, to)


## The acting ability's `vfx.melee_crit` sequence (Backstab's delayed bloom), or "" for a plain attack or a move without one.
func _crit_bloom() -> String:
	if str(_current_ability_id) == "":
		return ""
	return melee_overlay(JobSystem.get_ability(_current_ability_id), "melee_crit")


func _on_status_landed(status: String, combatant: Combatant) -> void:
	_play_outcome_beat(landed_beat(status), combatant)


## ---- A CHANGE YOU CAN SEE: a stat going up or down, and anything wearing off (adhoc, main 23993/24001). ----
## One beat per change, at the combatant it happened to, through the same gates as an outcome beat (nothing
## at turbo or in the console; it waits out a melee contact). Changes that arrive in ONE frame (a Battle Hymn
## on five, a howl on the pack) are played as one gesture: staggered, and each drawn smaller, so five beats
## are never five times one.
const WORE_OFF_BEAT := "wore_off"
const CHANGE_STAGGER := 0.06
const CHANGE_BEATS_PER_COMBATANT := 2
var _change_beats: Array = []       # [{seq, combatant}] asked for this frame
var _last_change_plan: Array = []   # [{seq, delay, power}] as last played, for the guard


## The beat for a stat moving: its own colour when the stat has one, else the plain up / down.
static func stat_beat(stat: String, direction: int) -> String:
	var base: String = "stat_up" if direction > 0 else "stat_down"
	var own: String = "%s_%s" % [base, stat]
	return own if not FractalFX.load_sequence(own).is_empty() else base


## A formation stance (Front Line / Back Row) arrives as a buff AND a debuff; it is a posture, not a spell landing.
func _on_buff_changed(stat: String, direction: int, added: bool, combatant: Combatant) -> void:
	if combatant == null or not is_instance_valid(combatant):
		return
	_refresh_aura(combatant)
	if not combatant.is_alive:
		return
	if added and _is_stance_change(combatant, stat, direction):
		return
	_queue_change_beat(stat_beat(stat, direction) if added else WORE_OFF_BEAT, combatant)


func _is_stance_change(combatant: Combatant, stat: String, direction: int) -> bool:
	var entries: Array = combatant.active_buffs if direction > 0 else combatant.active_debuffs
	if entries.is_empty():
		return false
	var newest: Dictionary = entries[entries.size() - 1]
	return str(newest.get("stat", "")) == stat and Combatant.is_formation_stance(newest)


## A status that ends by itself (its turns ran out) gets the quiet wore-off beat. One removed INSIDE an action
## was cured or dispelled, and that action's own effect is the read; a death takes its statuses silently.
func _on_status_lapsed(status: String, combatant: Combatant) -> void:
	if combatant == null or not is_instance_valid(combatant) or not combatant.is_alive:
		return
	## A boss's ward has no landed beat, but its end is the news: the weakness it hid is open again.
	if _last_acting_combatant != null or (landed_beat(status) == "" and not status.ends_with(Combatant.ELEMENT_WARD_SUFFIX)):
		return
	_queue_change_beat(WORE_OFF_BEAT, combatant)


func _queue_change_beat(seq_id: String, combatant: Combatant) -> void:
	if seq_id == "" or not signature_sound_allowed():
		return
	var mine := 0
	for asked in _change_beats:
		if asked["combatant"] == combatant:
			mine += 1
			## Two stats falling off one member at once is ONE wore-off, not two puffs.
			if asked["seq"] == seq_id:
				return
	if mine >= CHANGE_BEATS_PER_COMBATANT:
		return
	_change_beats.append({"seq": seq_id, "combatant": combatant})
	if _change_beats.size() == 1:
		_play_change_beats.call_deferred()


## Scale for N beats in one gesture: 1/sqrt(N), or 1/N under Reduce Flashes (the whole gesture no brighter than one).
static func change_beat_power(count: int, reduced: bool) -> float:
	var n: float = maxf(1.0, float(count))
	return 1.0 / n if reduced else 1.0 / sqrt(n)


func _play_change_beats() -> void:
	var asked: Array = _change_beats
	_change_beats = []
	_last_change_plan = []
	if not is_inside_tree():
		return
	var power: float = change_beat_power(asked.size(), _flashes_suppressed())
	var wait: float = _melee_contact_timer.time_left if _melee_contact_timer != null else 0.0
	for i in asked.size():
		var who: Combatant = asked[i]["combatant"]
		if who == null or not is_instance_valid(who):
			continue
		var sprite = _get_combatant_sprite(who)
		if sprite == null or not is_instance_valid(sprite):
			continue
		var at := _figure_anchor(sprite)
		var delay: float = wait + CHANGE_STAGGER * float(i)
		_last_change_plan.append({"seq": asked[i]["seq"], "delay": delay, "power": power})
		if delay > 0.0:
			get_tree().create_timer(delay).timeout.connect(_spawn_outcome_sequence.bind(asked[i]["seq"], at, at, power))
		else:
			_spawn_outcome_sequence(asked[i]["seq"], at, at, power)


func _on_item_stolen(_caster: Combatant, target: Combatant, item_id: String) -> void:
	if is_instance_valid(_results_display):
		_results_display.on_hit_negated(target, "Stole %s" % ItemNameResolver.resolve(item_id))


func _on_steal_resolved(caster: Combatant, target: Combatant, success: bool) -> void:
	_play_outcome_beat("steal_take" if success else FIZZLE_BEAT, target, caster)


## #399 (struktured via cowir-main, 2026-10-31: "wire it into Fire first, playable"). The cast plays, the
## sequence flies from the caster to each target, and the damage numbers wait for the burst rather than
## landing on the first frame of the cast. The battle holds until just after the burst; the closing fling
## overlaps whatever acts next, so a Fire turn costs about what a spotlight turn did.
func _play_ability_sequence(caster: Combatant, caster_sprite: Node2D, animator: BattleAnimatorClass, ability: Dictionary, targets: Array, seq_override: String = "", buffering: bool = false, lead: float = 0.0) -> void:
	var seq_id := seq_override if seq_override != "" else _ability_sequence(ability)
	var start_at := sequence_start_after(seq_id, lead)
	if animator:
		_play_ability_animation(_ability_anim_name(ability, animator), animator)
	var from := Vector2.ZERO
	var caster_centre := Vector2.INF
	if caster_sprite != null and is_instance_valid(caster_sprite):
		var facing: float = -1.0 if party_sprite_nodes.has(caster_sprite) else 1.0
		from = _hand_anchor(caster_sprite, facing)
		caster_centre = _figure_anchor(caster_sprite)
	var impact := 0.0
	var first := true
	var intensity := cast_intensity(caster, ability)
	for target in targets:
		var ts = _get_combatant_sprite(target)
		if ts == null or not is_instance_valid(ts):
			continue
		# Sprite-moving phases (lunge, hitstop, impact frames) act once, on the first target, not once per target.
		var actors: Dictionary = {"caster": caster_sprite, "target": ts} if first else {}
		first = false
		var played: Dictionary = EffectSystem.spawn_sequence(seq_id, from, _figure_anchor(ts),
			float(AbilityVFX.resolve(ability)["power"]) * float(intensity["k"]), actors, int(intensity["tier"]), not signature_sound_allowed(), start_at, caster_centre, family_tint(ability) if seq_override != "" else "")
		impact = maxf(impact, float(played.get("impact", 0.0)))
	if impact <= 0.0:
		_spawn_ability_effects(ability, targets)
		if buffering:
			_flush_full_render_damage()
		return
	BattleManager.presentation_hold = maxf(BattleManager.presentation_hold, impact + 0.35)
	## #763: hold the whole RESOLUTION (HP drop, death, despawn), not just the numbers. BattleManager
	## awaits impact_hold before applying the ability, so damage_dealt itself arrives at the impact and
	## needs no buffering. Turbo/console skip the wait there, so they keep the old number buffer.
	if not buffering and not BattleManager.turbo_mode:
		_flush_full_render_damage()
		BattleManager.impact_hold = maxf(BattleManager.impact_hold, impact)
		return
	if not buffering:
		_flush_full_render_damage()
		_full_render_dmg_buffer = []
		_full_render_dmg_attacker = caster
	await get_tree().create_timer(impact).timeout
	if not is_instance_valid(self):
		return
	_flush_full_render_damage()


## The last dim asked for, so a fade-out that ends under a newer dim does not hide it.
var _full_render_dimmed := false


## Dim sits between the parallax background (z -100..-10) and combatant sprites (z 0).
func _full_render_set_dim(on: bool) -> void:
	_full_render_dimmed = on
	if _full_render_dim_rect == null or not is_instance_valid(_full_render_dim_rect):
		_full_render_dim_rect = ColorRect.new()
		_full_render_dim_rect.name = "FullRenderDim"
		_full_render_dim_rect.color = Color(0, 0, 0, 0)
		_full_render_dim_rect.anchors_preset = Control.PRESET_FULL_RECT
		_full_render_dim_rect.z_index = -5
		_full_render_dim_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_full_render_dim_rect)
	var t := create_tween()
	t.tween_property(_full_render_dim_rect, "color:a", 0.38 if on else 0.0, 0.15)
	if on:
		_full_render_dim_rect.visible = true
	else:
		t.tween_callback(_rest_full_render_dim)


## The dim outlives every cast; at rest it was a full screen of alpha-0 blending for the rest of the battle.
func _rest_full_render_dim() -> void:
	if not _full_render_dimmed and _full_render_dim_rect != null and is_instance_valid(_full_render_dim_rect):
		_full_render_dim_rect.visible = false


## Six element-colored motes converge on the caster during the gather beat.
func _spawn_gather_motes(caster_sprite: Node2D, color: Color) -> void:
	for i in range(6):
		var mote := ColorRect.new()
		mote.color = Color(color.r, color.g, color.b, 0.0)
		mote.size = Vector2(7, 7)
		mote.z_index = 5
		mote.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mote)
		var angle: float = TAU * i / 6.0 + 0.4
		var center: Vector2 = _stable_sprite_anchor(caster_sprite)
		mote.position = center + Vector2(cos(angle), sin(angle)) * 58.0
		var t := create_tween()
		t.tween_property(mote, "color:a", 0.9, 0.05)
		t.parallel().tween_property(mote, "position", center, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_callback(mote.queue_free)


## struktured 2026-09-07: "flashier and more absurd. Fat and the whole screen is like a storm with
## bolts etc." Sky drops, 2-5 fat forked bolts fall staggered, each with a screen flash and a
## ground burst. Power tier (-a / -aga) buys MORE bolts and WIDER cores, so Fulgur reads as weather
## and Fulguraga reads as an event. Fire-and-forget: every element is its own tween and nothing is
## awaited, so the execution watchdog's cadence is untouched.
func _full_render_storm(color: Color, to: Vector2, power: float) -> void:
	var strikes: int = clampi(2 + int(round((power - 1.0) * 3.0)), 2, 5)
	var core_w: float = 7.0 * clampf(power, 1.0, 1.8)
	var vp: Vector2 = get_viewport_rect().size

	## Dark sky so the bolts read. It is a full-screen pulse, so Reduce Flashes skips it; bolts still strike.
	if not _flashes_suppressed():
		var sky := ColorRect.new()
		sky.color = Color(0.05, 0.06, 0.14, 0.0)
		sky.anchors_preset = Control.PRESET_FULL_RECT
		sky.size = vp
		sky.z_index = 3
		sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(sky)
		var skt := create_tween()
		skt.tween_property(sky, "color:a", 0.55, 0.10)
		skt.tween_interval(0.10 + 0.09 * strikes)
		skt.tween_property(sky, "color:a", 0.0, 0.22)
		skt.tween_callback(sky.queue_free)

	for s in range(strikes):
		var delay: float = 0.06 + s * 0.09
		var hit: Vector2 = to + Vector2(randf_range(-70.0, 70.0), 0.0) if s > 0 else to
		var t := create_tween()
		t.tween_interval(delay)
		t.tween_callback(func() -> void:
			_storm_bolt(color, hit, core_w * randf_range(0.8, 1.25), vp)
			_spawn_screen_flash(Color(0.92, 0.95, 1.0, 0.55), 0.13)
			if BattleJuice:
				BattleJuice.add_trauma(0.35 + 0.1 * power, Vector2(randf_range(-1.0, 1.0), -1.0))
				BattleJuice.punch_zoom(hit, 0.035 * power, 0.13)
				BattleJuice.spawn_burst(hit, Vector2(0, -1), 10, color, 210.0))


## One fat forked bolt from above the viewport down to `hit`, with a soft glow pass behind the
## core and 1-3 branches peeling off. Two Line2Ds rather than a shader so it survives every tier.
func _storm_bolt(color: Color, hit: Vector2, width: float, vp: Vector2) -> void:
	var pts := PackedVector2Array()
	var x: float = hit.x + randf_range(-90.0, 90.0)
	var y: float = -40.0
	var step: float = max(34.0, (hit.y + 40.0) / 9.0)
	while y < hit.y:
		pts.append(Vector2(x, y))
		x += randf_range(-30.0, 30.0)
		x = clampf(x, 8.0, max(9.0, vp.x - 8.0))
		y += step
	pts.append(hit)

	var glow := Line2D.new()
	glow.points = pts
	glow.width = width * 3.2
	glow.default_color = Color(color.r, color.g, color.b, 0.30)
	glow.z_index = 6
	glow.joint_mode = Line2D.LINE_JOINT_ROUND
	add_child(glow)

	var core := Line2D.new()
	core.points = pts
	core.width = width
	core.default_color = Color(1.0, 1.0, 1.0, 0.95)
	core.z_index = 7
	core.joint_mode = Line2D.LINE_JOINT_ROUND
	add_child(core)

	for b in range(randi_range(1, 3)):
		if pts.size() < 3:
			break
		var idx: int = randi_range(1, pts.size() - 2)
		var branch := Line2D.new()
		var bp := PackedVector2Array()
		bp.append(pts[idx])
		bp.append(pts[idx] + Vector2(randf_range(-55.0, 55.0), randf_range(20.0, 60.0)))
		bp.append(bp[1] + Vector2(randf_range(-30.0, 30.0), randf_range(15.0, 40.0)))
		branch.points = bp
		branch.width = width * 0.5
		branch.default_color = Color(color.r, color.g, color.b, 0.8)
		branch.z_index = 7
		add_child(branch)
		var bt := create_tween()
		bt.tween_interval(0.05)
		bt.tween_property(branch, "modulate:a", 0.0, 0.14)
		bt.tween_callback(branch.queue_free)

	var t := create_tween()
	t.tween_interval(0.05)
	t.tween_property(core, "modulate:a", 0.0, 0.14)
	t.parallel().tween_property(glow, "modulate:a", 0.0, 0.18)
	t.tween_callback(core.queue_free)
	t.tween_callback(glow.queue_free)


## Element release: fire bolt travels, ice shards form and converge, lightning storms the screen, bloom rises in place.
func _full_render_release_visual(style: Dictionary, caster_sprite: Node2D, target_sprite: Node2D) -> void:
	var color: Color = style["color"]
	var to: Vector2 = _stable_sprite_anchor(target_sprite)
	match str(style["shape"]):
		"bolt":
			var from: Vector2 = _stable_sprite_anchor(caster_sprite) if caster_sprite else to + Vector2(-200, -40)
			var bolt := ColorRect.new()
			bolt.color = color
			bolt.size = Vector2(14, 14)
			bolt.rotation = (to - from).angle()
			bolt.position = from
			bolt.z_index = 6
			bolt.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(bolt)
			var t := create_tween()
			t.tween_property(bolt, "position", to, 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			t.tween_callback(bolt.queue_free)
		"shards":
			for i in range(5):
				var shard := ColorRect.new()
				shard.color = Color(color.r, color.g, color.b, 0.85)
				shard.size = Vector2(5, 16)
				shard.z_index = 6
				shard.mouse_filter = Control.MOUSE_FILTER_IGNORE
				add_child(shard)
				var angle: float = TAU * i / 5.0
				shard.position = to + Vector2(cos(angle), sin(angle)) * 48.0 + Vector2(0, -20)
				shard.rotation = angle + PI / 2.0
				var t := create_tween()
				t.tween_property(shard, "position", to, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
				t.tween_callback(shard.queue_free)
		"strike":
			var line := Line2D.new()
			line.width = 4.0
			line.default_color = color
			line.z_index = 6
			var pts := PackedVector2Array()
			var y: float = to.y - 380.0
			var x: float = to.x
			while y < to.y:
				pts.append(Vector2(x + randf_range(-14.0, 14.0), y))
				y += 48.0
			pts.append(to)
			line.points = pts
			add_child(line)
			var t := create_tween()
			t.tween_interval(0.1)
			t.tween_property(line, "modulate:a", 0.0, 0.12)
			t.tween_callback(line.queue_free)
		"storm":
			_full_render_storm(color, to, float(style.get("power", 1.0)))
		"chord":
			## Bard performance: a bar of staff lines wipes in, note glyphs rise off it, and a
			## sound-wave ring pushes outward. Built from the same primitives as the other shapes
			## -- no sprite dependency, so it works for every job that ever plays something.
			for i in range(3):
				var staff := ColorRect.new()
				staff.color = Color(color.r, color.g, color.b, 0.0)
				staff.size = Vector2(0, 2)
				staff.position = to + Vector2(-46, -34 + i * 11)
				staff.z_index = 6
				staff.mouse_filter = Control.MOUSE_FILTER_IGNORE
				add_child(staff)
				var st := create_tween()
				st.tween_interval(i * 0.03)
				st.tween_property(staff, "color:a", 0.55, 0.06)
				st.parallel().tween_property(staff, "size:x", 92.0, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				st.tween_property(staff, "color:a", 0.0, 0.18)
				st.tween_callback(staff.queue_free)
			for i in range(4):
				var head := ColorRect.new()
				head.color = Color(color.r, color.g, color.b, 0.95)
				head.size = Vector2(9, 7)
				head.z_index = 7
				head.mouse_filter = Control.MOUSE_FILTER_IGNORE
				add_child(head)
				var stem := ColorRect.new()
				stem.color = head.color
				stem.size = Vector2(2, 16)
				stem.z_index = 7
				stem.mouse_filter = Control.MOUSE_FILTER_IGNORE
				add_child(stem)
				var sx: float = -36.0 + i * 24.0 + randf_range(-4.0, 4.0)
				var start := to + Vector2(sx, -18.0)
				head.position = start
				stem.position = start + Vector2(7, -15)
				var rise: float = 46.0 + randf_range(-8.0, 12.0)
				var drift: float = randf_range(-14.0, 14.0)
				var nt := create_tween()
				nt.tween_interval(0.04 * i)
				nt.tween_property(head, "position", start + Vector2(drift, -rise), 0.34).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
				nt.parallel().tween_property(stem, "position", start + Vector2(drift + 7, -rise - 15), 0.34).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
				nt.parallel().tween_property(head, "color:a", 0.0, 0.34)
				nt.parallel().tween_property(stem, "color:a", 0.0, 0.34)
				nt.tween_callback(head.queue_free)
				nt.tween_callback(stem.queue_free)
			var wave := ColorRect.new()
			wave.color = Color(color.r, color.g, color.b, 0.5)
			wave.size = Vector2(18, 18)
			wave.position = to + Vector2(-9, -9)
			wave.z_index = 5
			wave.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(wave)
			var wt := create_tween()
			wt.tween_property(wave, "size", Vector2(120, 120), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			wt.parallel().tween_property(wave, "position", to + Vector2(-60, -60), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			wt.parallel().tween_property(wave, "color:a", 0.0, 0.26)
			wt.tween_callback(wave.queue_free)
		_:
			var ring := ColorRect.new()
			ring.color = Color(color.r, color.g, color.b, 0.6)
			ring.size = Vector2(30, 30)
			ring.position = to + Vector2(-15, 10)
			ring.z_index = 6
			ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
			add_child(ring)
			var t := create_tween()
			t.tween_property(ring, "position:y", ring.position.y - 34.0, 0.16)
			t.parallel().tween_property(ring, "color:a", 0.0, 0.18)
			t.tween_callback(ring.queue_free)


## Buffered damage presentation: numbers/indicators land at the impact frame, not at execution time.
func _flush_full_render_damage() -> void:
	if _full_render_dmg_buffer == null:
		return
	var buffered: Array = _full_render_dmg_buffer
	_full_render_dmg_buffer = null
	# Restore the captured caster around the replay so attribution reads (crit quips, weapon SFX) see the true attacker, then put the cycle-12 cache back exactly as found.
	var prev_acting: Combatant = _last_acting_combatant
	if _full_render_dmg_attacker != null and is_instance_valid(_full_render_dmg_attacker):
		_last_acting_combatant = _full_render_dmg_attacker
	for args in buffered:
		_on_damage_dealt(args[0], args[1], args[2], args[3], args[4])
	_last_acting_combatant = prev_acting
	_full_render_dmg_attacker = null
	var deaths: Array = _deaths_after_impact
	_deaths_after_impact = []
	for idx in deaths:
		_on_enemy_died(idx)


func _on_item_pressed() -> void:
	"""Handle Item button"""
	var current = BattleManager.current_combatant
	if not current:
		return

	if _item_bag(current).is_empty():
		log_message("No items in inventory!")
		return

	# Show item selection menu
	_show_item_menu()


## The party's one bag, the same stock BattleCommandMenu lists and _execute_item spends.
func _item_bag(current) -> Dictionary:
	return ItemSystem.party_inventory(BattleManager.consumable_bag(current))


func _show_item_menu() -> void:
	"""Show popup menu for item selection"""
	var current = BattleManager.current_combatant
	if not current:
		return

	var popup = PopupMenu.new()
	popup.name = "ItemMenu"
	add_child(popup)

	var item_ids = []
	var idx = 0

	var bag: Dictionary = _item_bag(current)
	for item_id in bag.keys():
		var item = ItemSystem.get_item(item_id)
		if item.is_empty():
			continue

		var quantity = bag[item_id]
		var label = "%s x%d" % [item["name"], quantity]

		popup.add_icon_item(ItemIcons.tinted(item_id), label, idx)
		item_ids.append(item_id)
		idx += 1

	if item_ids.size() == 0:
		popup.queue_free()
		log_message("No valid items!")
		return

	popup.id_pressed.connect(_on_item_selected.bind(item_ids))
	popup.close_requested.connect(popup.queue_free)
	popup.popup_centered()


func _on_item_selected(idx: int, item_ids: Array) -> void:
	"""Handle item selection from menu"""
	if idx < 0 or idx >= item_ids.size():
		return

	var item_id = item_ids[idx]
	var item = ItemSystem.get_item(item_id)
	var current = BattleManager.current_combatant

	# Check if this is a revival item (e.g. Phoenix Down)
	var item_effects = item.get("effects", {})
	var is_revival_item = item_effects.get("revive", false)

	# Determine targets
	var targets = []
	var target_type = item.get("target_type", ItemSystem.TargetType.SINGLE_ALLY)
	var alive_enemies = _get_alive_enemies()

	match target_type:
		ItemSystem.TargetType.SINGLE_ENEMY:
			if alive_enemies.size() > 0:
				targets = [alive_enemies[0]]
		ItemSystem.TargetType.ALL_ENEMIES:
			targets = alive_enemies
		ItemSystem.TargetType.SINGLE_ALLY, ItemSystem.TargetType.ALL_ALLIES, ItemSystem.TargetType.SELF:
			if is_revival_item:
				# Revival items target fallen allies
				var dead_allies = party_members.filter(func(m): return m is Combatant and not m.is_alive)
				if dead_allies.size() > 0:
					targets = [dead_allies[0]]
				else:
					log_message("No fallen allies to revive!")
					return
			else:
				var item_target = current if current else (party_members[0] if party_members.size() > 0 else null)
				if item_target:
					targets = [item_target]

	if targets.size() > 0:
		BattleManager.player_item(item_id, targets)
	else:
		log_message("No valid targets!")


func _on_default_pressed() -> void:
	"""Handle Default button (Defer)"""
	BattleManager.player_defer()
	_update_ui()


func _on_bide_pressed() -> void:
	"""Handle Bide/Advance button - queues multiple attacks"""
	var alive_enemies = _get_alive_enemies()

	if alive_enemies.size() == 0:
		log_message("No enemies to attack!")
		return

	log_aside("[color=yellow]Advancing![/color]")

	# Target first alive enemy for now (could add multi-target selection later)
	var target = alive_enemies[0]
	var actions: Array[Dictionary] = [
		{"type": "attack", "target": target},
		{"type": "attack", "target": target}
	]

	BattleManager.player_advance(actions)
	_update_ui()


## ⛔ ORPHANED, AND IT LOOKS EXACTLY LIKE THE RECEIVER IT IS NOT. Nothing connects this: the only
## `autobattle_toggled` in the project is AutobattleToggleUI's, which is never instantiated — and
## that signal carries (character_id, enabled), so this one-arg handler could never have bound to
## it. Its `BattleManager.toggle_autobattle` call is the sole writer of the LEGACY GLOBAL
## `is_autobattle_enabled`, which is therefore permanently false (GameLoop:1742 resets it). That is
## harmless only because all four reads are vacuous under false, in three shapes, ALL IN
## BattleManager.gd: a plain OR term, a NEGATED AND (`and not is_autobattle_enabled`), and a negated
## OR (`not (is_autobattle_enabled or`) — the De Morgan duals are equally vacuous but are not
## literally ORs (@cowir-battle, whose file that is; their own first pass named one of the two).
## ⚠️ Grep those two shapes and you get TWO files — BattleManager.gd and THIS ONE, because this
## comment quotes them. The file qualifier above is what disambiguates; a quoted shape cannot be
## globally unique, since the citation is itself an instance of it.
## ⚠️ CITED BY SYMBOL, NOT BY LINE, DELIBERATELY. This note first cited :1749/:1752/:8040/:8280 and
## the commit that wrote it added lines ABOVE those reads, so they were stale on arrival. Correcting
## the numbers is the same defect with a later expiry (@cowir-music); grep the shapes instead. Kept, not deleted: see
## project_decisions_awaiting_struktured.md — wiring the panel needs an input binding.
func _on_autobattle_toggled(enabled: bool) -> void:
	"""Handle autobattle toggle"""
	BattleManager.toggle_autobattle(enabled)
	if enabled:
		# Tick 239: bonus BBCode (autobattle-enabled feedback).
		log_aside("[color=%s]Autobattle enabled - AI will control your turns[/color]" % AccessibilityPalette.bonus_bbcode())
	else:
		log_aside("[color=gray]Autobattle disabled - manual control[/color]")


## Autobattle system functions
func _enable_all_autobattle() -> void:
	"""Enable autobattle for ALL players and immediately execute all remaining turns"""
	_all_autobattle_enabled = true
	AutobattleSystem.cancel_all_next_turn = false
	TutorialHints.show(self, "autobattle_toggle")

	# Enable autobattle for every party member
	for member in party_members:
		var char_id = member.combatant_name.to_lower().replace(" ", "_")
		AutobattleSystem.set_autobattle_enabled(char_id, true)

	# Play enable sound
	SoundManager.play_ui("autobattle_on")
	# Tick 239: bonus BBCode (all-players autobattle announcement).
	log_aside("[color=%s]>>> AUTOBATTLE: ALL PLAYERS ENABLED[/color]" % AccessibilityPalette.bonus_bbcode())

	# Close any open menu
	_close_win98_menu()

	# If we're currently on a player's turn, execute their autobattle and let BattleManager continue
	if BattleManager.current_state == BattleManager.BattleState.PLAYER_SELECTING:
		BattleManager.execute_autobattle_for_current()

	_update_ui()


func _toggle_cancel_all_autobattle() -> void:
	"""Disable autobattle IMMEDIATELY when Select is pressed during execution.

	Pre-2026-05-03 behavior was 'queue cancel for next turn' which felt
	unresponsive — autobattle would keep running through already-queued
	actions for the rest of the round before disabling. User feedback:
	'why cant I disable autobattle anymore — the usual ones dont work'.

	Now: instantly clears autobattle_enabled[char_id] for every party
	member. Any action currently animating still finishes (we don't
	interrupt mid-tween), and any actions ALREADY queued for this round
	still execute (they're committed in BattleManager's action queue).
	But no new autobattle decisions fire after this point — next
	selection phase the player is fully back in manual control."""
	_cancel_all_autobattle()  # Immediate, sets per-character disabled
	SoundManager.play_ui("autobattle_off")


func _cancel_autobattle_during_execution() -> void:
	"""Cancel autobattle IMMEDIATELY when B is pressed during execution.
	Same instant-disable semantics as _toggle_cancel_all_autobattle —
	mirrored here so both Select and B do the same thing during execution
	(matches user expectation 'press cancel = stop the auto fight')."""
	_cancel_all_autobattle()
	SoundManager.play_ui("autobattle_off")


func _cancel_all_autobattle() -> void:
	"""Immediately cancel autobattle for all players AND clear any queued
	auto-actions, so the disable feels snappy regardless of whether the
	user was mid-execution or in selection phase.
	(Audit-fix 2026-05-04: previously this only flipped state, leaving
	queued auto-actions in BattleManager.execution_order to play out the
	rest of the round. Felt unresponsive vs. the GameLoop._toggle_all_
	autobattle path — consistency fix.)"""
	_all_autobattle_enabled = false
	AutobattleSystem.cancel_all_next_turn = false

	# Disable autobattle for every party member
	for member in party_members:
		var char_id = member.combatant_name.to_lower().replace(" ", "_")
		AutobattleSystem.set_autobattle_enabled(char_id, false)

	# Strip remaining player auto-actions — same behavior as the
	# GameLoop._toggle_all_autobattle path, so all disable surfaces feel
	# identical to the user.
	if BattleManager and BattleManager.has_method("clear_pending_player_actions"):
		BattleManager.clear_pending_player_actions()

	log_aside("[color=gray]>>> AUTOBATTLE: Disabled for all players[/color]")
	_update_ui()


func _cancel_single_player_autobattle(combatant: Combatant) -> void:
	"""Cancel autobattle for a single player (when they press B after selecting Auto)"""
	var char_id = combatant.combatant_name.to_lower().replace(" ", "_")
	AutobattleSystem.set_autobattle_enabled(char_id, false)

	# Check if any player still has autobattle - if none, clear the global flag
	var any_autobattle = false
	for member in party_members:
		var member_id = member.combatant_name.to_lower().replace(" ", "_")
		if AutobattleSystem.is_autobattle_enabled(member_id):
			any_autobattle = true
			break

	if not any_autobattle:
		_all_autobattle_enabled = false

	SoundManager.play_ui("autobattle_off")
	log_aside("[color=gray]%s: Autobattle disabled[/color]" % combatant.combatant_name)


func _flash_sprite(sprite: Sprite2D, flash_color: Color) -> void:
	"""Flash sprite with color effect"""
	if not sprite:
		return

	var original_modulate = sprite.modulate
	sprite.modulate = flash_color

	# Reset after delay
	await get_tree().create_timer(0.2).timeout
	if not is_instance_valid(self):
		return
	if is_instance_valid(sprite):
		sprite.modulate = original_modulate


## Battle event handlers
func _on_battle_started() -> void:
	"""Handle battle start"""
	log_aside("[color=yellow]>>> Battle commenced![/color]")
	# MimicChest's loud tell, queued because the chest node is gone by battle start.
	if GameState and "game_constants" in GameState and GameState.game_constants.has("pending_battle_flavor_line"):
		log_message("[color=orange]%s[/color]" % str(GameState.game_constants["pending_battle_flavor_line"]))
		GameState.game_constants.erase("pending_battle_flavor_line")
	# Derived: "Select" / "L" / "R" are Nintendo names for buttons Xbox and PlayStation call
	# Back/LB/RB and Share/L1/R1. Same defect as the hint bar these two sit beneath.
	if Win98Menu.remote_only():
		_show_hint("autobattle", "Choose Auto in the menu and that character's rules play the turn.",
			"Auto in the menu plays by your rules.")
		_show_hint("controls", "Defer (skip, half damage) and Advance (several actions) are in the menu | %s also queues" % Win98Menu.REMOTE_ADVANCE,
			"Defer and Advance are in the menu.")
	else:
		_show_hint("autobattle", "Press %s or F6 to enable Autobattle for all characters!"
			% InputProfileManager.hint_for_action("battle_toggle_auto"),
			"%s or F6: Autobattle for all." % InputProfileManager.hint_for_action("battle_toggle_auto"))
		_show_hint("controls", "%s = Defer (skip, half damage, keeps AP) | %s = Advance (queue extra actions)"
			% [InputProfileManager.hint_for_action("battle_defer"),
				InputProfileManager.hint_for_action("battle_advance")],
			"%s = Defer, %s = Advance." % [InputProfileManager.hint_for_action("battle_defer"), InputProfileManager.hint_for_action("battle_advance")])

	_show_chain_intro(BattleManager.chain_link, BattleManager.chain_total)

	# Tutorial popups (fire once per save)
	TutorialHints.show(self, "first_battle")
	if _check_for_boss():
		TutorialHints.show(self, "first_boss")

	# Restore persisted battle speed
	_set_battle_time_scale(BATTLE_SPEEDS[_battle_speed_index])
	_update_speed_indicator()

	# Apply any pending autobattle cancellation from previous battle
	if AutobattleSystem.cancel_all_next_turn:
		_cancel_all_autobattle()

	_panels_soon()
	# Battle start quips — party members react to encounters
	_show_battle_quip()
	# Start battle music - use boss music if fighting a miniboss
	var is_boss_fight = _check_for_boss()
	var boss_type = _get_boss_type()
	var masterite_type = _get_masterite_type()
	if is_boss_fight:
		var declared_boss: String = _declared_music_track(boss_type)
		if declared_boss != "":
			_base_music_track = declared_boss
			SoundManager.play_music(declared_boss)
			print("[MUSIC] Playing declared boss theme %s for %s" % [declared_boss, boss_type])
		elif masterite_type != "":
			# Masterite bosses have per-role, per-world music tracks
			var world_suffix = SoundManager._get_current_world_suffix()
			var music_track = "boss_%s_%s" % [masterite_type, world_suffix]
			_base_music_track = music_track
			SoundManager.play_music(music_track)
			print("[MUSIC] Playing Masterite %s theme (%s)" % [masterite_type, world_suffix])
		elif boss_type == "cave_rat_king":
			_base_music_track = "boss_rat_king"
			SoundManager.play_music("boss_rat_king")
			print("[MUSIC] Playing sneaky Rat King theme")
		elif boss_type == "chancellor_mordaine":
			# Her own track ("A Sound Like a Verdict"), authored 2026-07-26.
			# She previously borrowed boss_medieval — but that key is ALSO the
			# generic W1 boss fallback, and its prompt is generic ("towering
			# enemy, high stakes") while every Masterite got a character piece.
			# Her canon is administrative, not demonic: ledgers, columns, the
			# plain chair beside the overturned throne, a defeat that closes a
			# book rather than screams. The new track is built on that, and
			# boss_medieval returns to being the generic theme it was written as.
			_base_music_track = "boss_mordaine"
			SoundManager.play_music("boss_mordaine")
			print("[MUSIC] Playing Mordaine theme — 'A Sound Like a Verdict'")
		else:
			_base_music_track = "boss"
			SoundManager.play_music("boss")
	else:
		# Play monster-specific music based on dominant enemy type
		var dominant_monster = _get_dominant_monster_type()
		if dominant_monster != "":
			## A variant with no bed of its own can name a shipped one here.
			var declared: String = _declared_music_track(dominant_monster)
			var mon_track: String = declared if declared != "" else "battle_" + dominant_monster
			_base_music_track = mon_track
			SoundManager.play_music(mon_track)
			## Name what RESOLVED, not what was asked for: 27 pool-reachable monsters have no bed.
			var heard: String = SoundManager.playing_track_stem()
			if heard != "" and heard != mon_track:
				print("[MUSIC] Playing %s battle theme (%s requested, %s playing)"
					% [dominant_monster, mon_track, heard])
			else:
				print("[MUSIC] Playing %s battle theme (%s)" % [dominant_monster, mon_track])
		else:
			# Use terrain-specific battle music for areas that have one,
			# otherwise fall back to generic battle music
			var terrain_track = _get_terrain_battle_track()
			_base_music_track = terrain_track
			SoundManager.play_music(terrain_track)
			if terrain_track != "battle":
				print("[MUSIC] Playing %s terrain battle theme" % _current_terrain)
	_music_follows_hp = true
	SoundManager.declare_fight_bed()
	_masterite_phase2_swapped = false
	if _battle_background and is_instance_valid(_battle_background):
		_battle_background.set_unrest(0.0)
	## Tick 428: reset per-battle boss-dialogue latches.
	_boss_low_hp_spoken = false
	_boss_defeat_spoken = false
	_boss_barks = BossBarks.new()
	_gloat_line = {}
	_drop_gloat_voice()
	_holding_for_boss_beat = false
	_deferred_defeat_scene = {}


func _get_dominant_monster_type() -> String:
	"""Get the most common monster type in the current battle"""
	var type_counts: Dictionary = {}

	for enemy in test_enemies:
		if enemy and is_instance_valid(enemy):
			var monster_id = enemy.get_meta("monster_type", "")
			if monster_id != "":
				type_counts[monster_id] = type_counts.get(monster_id, 0) + 1

	if type_counts.is_empty():
		return ""

	# Find the type with the highest count
	var max_count = 0
	var dominant_type = ""
	for monster_type in type_counts:
		if type_counts[monster_type] > max_count:
			max_count = type_counts[monster_type]
			dominant_type = monster_type

	return dominant_type


## The victory bed starts BEFORE the boss stinger, so the stinger resumes to it, not to the fight it interrupted.
static func play_victory_music(is_boss: bool) -> void:
	SoundManager.play_music("victory")
	if is_boss:
		SoundManager.play_music("stinger_boss_defeated")


func _check_for_boss() -> bool:
	"""Check if any enemy is a boss/miniboss"""
	for enemy in test_enemies:
		if enemy and is_instance_valid(enemy):
			if enemy.has_meta("is_miniboss") and enemy.get_meta("is_miniboss"):
				return true
	return force_miniboss


func _get_boss_type() -> String:
	"""Get the monster_type of the boss enemy if any"""
	var lead: Node = _lead_boss()
	return str(lead.get_meta("monster_type", "")) if lead else ""


## The boss that leads this fight (BattleEnemySpawner.lead_boss_index): its song, its last words, its name. null when no enemy is a boss or miniboss.
func _lead_boss() -> Node:
	var live: Array = []
	var ids: Array = []
	var flagged: Array = []
	for enemy in test_enemies:
		if enemy and is_instance_valid(enemy):
			live.append(enemy)
			ids.append(str(enemy.get_meta("monster_type", "")))
			flagged.append((enemy.has_meta("is_boss") and bool(enemy.get_meta("is_boss"))) \
					or (enemy.has_meta("is_miniboss") and bool(enemy.get_meta("is_miniboss"))))
	var catalog: Dictionary = _enemy_spawner.load_monsters_data() if _enemy_spawner else (EncounterSystem.monster_database if EncounterSystem else {})
	var i := BattleEnemySpawnerClass.lead_boss_index(ids, flagged, catalog)
	return live[i] if i >= 0 else null


func _get_masterite_type() -> String:
	"""Get the Masterite role (warden/arbiter/tempo/curator) if fighting a Masterite boss"""
	for enemy in test_enemies:
		if enemy and is_instance_valid(enemy):
			if enemy.has_meta("masterite") and enemy.get_meta("masterite"):
				return enemy.get_meta("masterite_type", "")
	return ""


func _declared_music_track(monster_id: String) -> String:
	## Data-driven theme: a monsters.json `music_track` outranks every derived key.
	if monster_id == "" or not _enemy_spawner:
		return ""
	var rec: Variant = _enemy_spawner.load_monsters_data().get(monster_id, {})
	if not (rec is Dictionary):
		return ""
	var track: String = str((rec as Dictionary).get("music_track", ""))
	## A theme kept off this build (desktop_only on web) yields to the derivation it replaced, not the procedural arm.
	if track != "" and SoundManager and SoundManager.has_method("music_file_in_build") and not SoundManager.music_file_in_build(track):
		return ""
	return track


func _get_terrain_battle_track() -> String:
	"""Get terrain-specific battle music track, or 'battle' for generic.
	   Areas with unique battle themes return 'battle_<terrain>'.
	   Tick 91: added 'steampunk' arm — W3 SteampunkOverworld emits
	   'steampunk' as the terrain string, which previously fell
	   through to generic 'battle' music despite SoundManager having
	   a dedicated _start_urban_battle_music helper that DID play the
	   manifest's battle_steampunk.ogg."""
	match _current_terrain:
		"suburban":
			return "battle_suburban"
		"steampunk":
			return "battle_steampunk"
		"industrial":
			return "battle_industrial"
		"digital":
			return "battle_digital"
		## `urban` and `void` had arms here naming `battle_urban` / `battle_void`. Neither is a
		## manifest key, and `urban` is emitted by nothing — so one was unreachable and the other
		## reached the right bed by FALLTHROUGH, not by the arm: play_music rewrites an unknown
		## `battle_*` to `battle_<world suffix>`. An arm exists to name a DEDICATED bed; with no bed
		## to name, the generic path below is both correct and the single definer. `abstract` has no
		## arm for the same reason and lands on battle_abstract the same way (cowir-music, msg 10472).
		## ⛔ DO NOT DELETE SoundManager's `"battle_steampunk", "battle_urban":` and `"battle_void":`
		## arms by analogy to this one. They look identical and are the opposite case: those name
		## procedural GENERATORS that exist and run, and are the floor if a bed is ever missing from
		## a web preset. These named manifest keys that do not exist, so they could only mislead.
		## Unreachable-while-every-key-has-a-bed is not the same statement as dead (cowir-music,
		## msg 10610, who raised it before anyone acted on the analogy).
		_:
			return "battle"


## Hides what only a live turn uses; the results screen and tools/victory_card_shots.gd both call this, so a shot is a real win.
func retire_battle_hud() -> void:
	_hud_retired = true
	## The header is only rewritten during selection/execution, so "Round 1 - SELECT: Fighter (AP: +1)" sat over VICTORY.
	var turn_panel := get_node_or_null("UI/TurnInfoPanel") as CanvasItem
	if turn_panel:
		turn_panel.visible = false
	## Defer/Advance/Speed/Auto mean nothing on the results screen, whose own prompt names the one key that does.
	var hint_bar := get_node_or_null("UI/InputHintBar") as CanvasItem
	if hint_bar:
		hint_bar.visible = false
	var speed_panel := find_child("SpeedPanel", true, false) as CanvasItem
	if speed_panel:
		speed_panel.visible = false
	if _log_overlay and is_instance_valid(_log_overlay):
		_toggle_log_overlay()  # the results own the screen now


func _on_battle_ended(victory: bool) -> void:
	"""Handle battle end"""
	_end_advance_run()
	_clear_advance_aura()
	if _muse_cue != null:
		_muse_cue.cancel()  # her solo never came: nothing is said
	for m in _muse_cameos.values():
		if is_instance_valid(m):
			m.queue_free()  # the results own the screen now
	_music_follows_hp = false
	SoundManager.clear_fight_bed()
	SoundManager.reset_danger()  # a turbo win or an escape starts no new bed, so nothing else would end the speed-up
	SoundManager.clear_charge_duck()  # BattleManager settles its charging bosses too; this holds even if a path skips that
	## A hit still held for its impact frame lands NOW (number, then its death), before the defeat scene or the
	## victory flow: an escape or a wipe mid-swing must not lean on the safety timer (cowir-battle 23687).
	_land_held_hit()
	## Tick 428: boss defeat dialogue line. Pre-fix only `intro` was
	## wired — cave_rat_king, the dragons, etc. never spoke their
	## "you've bested me" beat. Fires on player victory ONLY if the
	## dialogue["defeat"] array is present. Find the boss combatant
	## (first enemy with is_boss meta) for the speaker name.
	_stage_defeat_scene(victory)
	if not victory:
		_wipe_bark()

	# Clean up any open menus
	if active_win98_menu and is_instance_valid(active_win98_menu):
		BattleCommandMenu.trace_menu("[MENU-NULL] t=%dms path=battle_ended_cleanup" % Time.get_ticks_msec())
		active_win98_menu.queue_free()
		active_win98_menu = null
	retire_battle_hud()

	# Clear any pending autobattle cancel — if the user queued a "cancel
	# next turn" via Select during execution but the battle ended before
	# the next turn fired, the queue would otherwise persist into the
	# next battle and surprise-disable autobattle on the first turn.
	# (User feedback 2026-05-03: "make sure autobattle state is sticky
	# between battles". Per-character `autobattle_enabled[char_id]` is
	# already sticky via the global AutobattleSystem dict; this clear
	# fixes the cancel-queue leak that was undermining stickiness.)
	AutobattleSystem.cancel_all_next_turn = false

	# Clear formation stat buffs (duration 999 shouldn't persist across battles)
	for member in party_members:
		if not is_instance_valid(member):
			continue
		for buff_idx in range(member.active_buffs.size() - 1, -1, -1):
			if member.active_buffs[buff_idx].get("effect", "").begins_with("formation_"):
				member.active_buffs.remove_at(buff_idx)
		for debuff_idx in range(member.active_debuffs.size() - 1, -1, -1):
			if member.active_debuffs[debuff_idx].get("effect", "").begins_with("formation_"):
				member.active_debuffs.remove_at(debuff_idx)

	if victory:
		# Tick 239: bonus BBCode (victory header).
		log_message("\n[color=%s]=== VICTORY ===[/color]" % AccessibilityPalette.bonus_bbcode())
		_battle_victory = true
		if not turbo_mode:
			log_aside("[color=gray]%s to continue...[/color]" % _accept_token())
			## A spotlight duel authors its own victory cue; every ordinary fight falls back.
			SoundManager.play_battle(BattleManager.victory_cue_for(test_enemies))
			_play_staggered_victory_animations()
			play_victory_music(_check_for_boss())
			## The boss's last words get their own beat BEFORE the rewards (struktured: "I barely saw it").
			_finish_victory_after_boss_beat()
	elif _lost_battle_is_escape():
		log_message("\n[color=%s]=== ESCAPED ===[/color]" % AccessibilityPalette.bonus_bbcode())
	else:
		# Tick 239: penalty BBCode (defeat header).
		log_message("\n[color=%s]=== DEFEAT ===[/color]" % AccessibilityPalette.penalty_bbcode())
		# Spotlight losses open a real Retry / Return-to-last-save screen. "press to restart" would tell them they have no exit.
		var _gl_for_prompt: Node = get_node_or_null("/root/GameLoop")
		var _in_spotlight_prompt: bool = _gl_for_prompt != null and "_spotlight_duel_active" in _gl_for_prompt and bool(_gl_for_prompt._spotlight_duel_active)
		if not _in_spotlight_prompt:
			log_aside("[color=gray]%s to restart...[/color]" % _accept_token())
		_play_boss_beat(false)
		# Play defeat animation for all party members
		for animator in party_animators:
			if animator:
				animator.play_defeat()
		# Spotlight duels have their own retry loop and the game_over ditty
		# stacks over every cycle, so skip it — retry-entry battle music
		# transitions cleanly. Non-spotlight defeats keep the ditty.
		var gl: Node = get_node_or_null("/root/GameLoop")
		var in_spotlight: bool = gl != null and "_spotlight_duel_active" in gl and bool(gl._spotlight_duel_active)
		if not in_spotlight:
			SoundManager.play_music("game_over")

	_update_ui()
	_battle_ended = true
	_battle_victory = victory
	## The intro latch outlived the battle it was set for: nothing else clears it, so a confirm
	## press long after a victory still read as "now start the fight".
	_waiting_for_dialogue = false


## Flee and Smoke Bomb end through end_battle(false) like a wipe; any PC still standing makes it an escape, the same rule GameLoop routes by.
func _lost_battle_is_escape() -> bool:
	return party_members.any(func(m): return is_instance_valid(m) and m.is_alive)


## The escape beat (struktured 2026-11-07: "still a bit rough/abrupt … slowing it down slightly and adding more
## flair"). On a SUCCESSFUL escape only, every standing member gives a startled hop, turns away and sprints off
## the right edge, one after another with dust and speed lines, while the monsters lean in. Wall clock, so it
## reads the same at every speed; GameLoop awaits it before its exit transition, capped so it can never stall.
const ESCAPE_STAGGER := 0.12
const ESCAPE_HOP := 0.12
const ESCAPE_SPRINT := 0.45
const ESCAPE_CAP := 1.5
var _escape_beat_played := false


## Seconds the beat lasts for `runners` members: the last one's hop + sprint, never past the cap.
static func escape_beat_length(runners: int) -> float:
	if runners <= 0:
		return 0.0
	return minf(ESCAPE_STAGGER * float(runners - 1) + ESCAPE_HOP + ESCAPE_SPRINT, ESCAPE_CAP)


func play_escape_beat() -> void:
	if _escape_beat_played or turbo_mode or autogrind_console_mode or not _lost_battle_is_escape():
		return
	_escape_beat_played = true
	SoundManager.play_battle("escape_run")
	var edge := get_viewport_rect().size.x + 160.0
	var runners := 0
	for i in party_sprite_nodes.size():
		var s: AnimatedSprite2D = party_sprite_nodes[i]
		if not is_instance_valid(s) or not s.visible:
			continue
		if i < party_members.size() and (not is_instance_valid(party_members[i]) or not party_members[i].is_alive):
			continue
		_run_off(s, ESCAPE_STAGGER * float(runners), edge)
		runners += 1
	for e in enemy_sprite_nodes:
		if is_instance_valid(e) and e.visible and not e.has_meta("dying"):
			var lean := EnemyDeathFx.real_time(e.create_tween())
			var x0: float = e.position.x
			lean.tween_property(e, "position:x", x0 + 10.0, 0.08).set_ease(Tween.EASE_OUT)
			lean.tween_property(e, "position:x", x0, 0.07).set_ease(Tween.EASE_IN)
	if runners > 0:
		await get_tree().create_timer(escape_beat_length(runners) * Engine.time_scale).timeout


func _run_off(s: AnimatedSprite2D, delay: float, edge: float) -> void:
	var p0 := s.position
	var dx := edge - s.global_position.x
	var t := EnemyDeathFx.real_time(s.create_tween())
	s.set_meta("motion_tween", t)  # the hop is the runner's own; see motion_owns
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_property(s, "position:y", p0.y - 16.0, ESCAPE_HOP * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_callback(func() -> void:
		if is_instance_valid(s):
			s.flip_h = not s.flip_h
	)
	t.tween_property(s, "position:y", p0.y, ESCAPE_HOP * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func() -> void:
		if is_instance_valid(s):
			BattleJuice.spawn_burst(s.global_position + Vector2(0, 18), Vector2(-1, -0.2), 8, Color(0.78, 0.72, 0.6, 0.85), 140.0)
			_spawn_speed_lines(s)
	)
	t.tween_property(s, "position:x", p0.x + dx, ESCAPE_SPRINT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _spawn_speed_lines(s: Node2D) -> void:
	for j in range(3):
		var line := ColorRect.new()
		line.name = "EscapeSpeedLine"
		line.color = Color(1, 1, 1, 0.7)
		line.size = Vector2(28, 2)
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.position = s.global_position - global_position + Vector2(-34, -14 + 12 * j)
		add_child(line)
		var lt := EnemyDeathFx.real_time(line.create_tween())
		lt.tween_property(line, "position:x", line.position.x - 40.0, 0.25)
		lt.parallel().tween_property(line, "modulate:a", 0.0, 0.25)
		lt.tween_callback(line.queue_free)


func _process(delta: float) -> void:
	"""Handle post-battle input"""
	# Idle sway/breathing animations
	_process_idle_animations(delta)

	_tick_menu_watchdog()

	_hide_name_plates_under_menus()

	_tick_speed_hold()

	_let_the_touch_buttons_speak()

	_process_weather_layer(delta)

	if _battle_ended and not managed_by_game_loop:
		if Input.is_action_just_pressed("ui_accept"):
			_battle_ended = false
			if _battle_victory:
				# Victory - could transition to next scene, for now restart
				log_aside("[color=cyan]Starting new battle...[/color]")
				_restart_battle()
			else:
				# Defeat - restart
				log_aside("[color=cyan]Retrying battle...[/color]")
				_restart_battle()


## Who the command menu was deliberately hidden for (set_command_menu_visible(false)), or null.
## struktured's play log 2026-11-29 22:29: opening the rule editor on the Rogue's turn hid the menu;
## 2.5s later the watchdog called it wedged and force-spawned a menu UNDER the editor, and three
## retries in (~10s of editing) its terminal fallback would have auto-resolved the turn he was
## editing rules for. Keyed to the combatant so a stale flag can never mute the next member's turn.
var _menu_hidden_for: Variant = null


## Menu-never-spawned self-heal (msg 2372/2379): force-spawn after MENU_WATCHDOG_MS, terminal-fallback to autobattle after MAX_RETRIES.
func _tick_menu_watchdog() -> void:
	var bm = BattleManager
	if bm == null:
		_reset_menu_watchdog()
		return
	if bm.current_state != bm.BattleState.PLAYER_SELECTING:
		_reset_menu_watchdog()
		return
	if bm.has_method("is_trust_interrupt_window_open") and bm.is_trust_interrupt_window_open():
		_reset_menu_watchdog()
		return
	var pc = bm.current_combatant
	if pc == null or not is_instance_valid(pc) or not pc.is_alive:
		_reset_menu_watchdog()
		return
	if not (pc in bm.player_party):
		_reset_menu_watchdog()
		return
	if _a_boss_line_owns_the_screen() or (is_instance_valid(active_win98_menu) and active_win98_menu.visible):
		_reset_menu_watchdog()
		return
	if _menu_hidden_for != null and is_instance_valid(_menu_hidden_for) and _menu_hidden_for == pc:
		_reset_menu_watchdog()
		return
	var now: int = Time.get_ticks_msec()
	if _menu_wd_started_ms == 0:
		_menu_wd_started_ms = now
		return
	if now - _menu_wd_started_ms < MENU_WATCHDOG_MS:
		return
	# A spotlight-locked PC can't hold a manual menu — skip the 3x force-spawn ladder (~10s) and autobattle-resolve now. EXCEPT its own solo duel: the duelist plays manually there, so keep retrying rather than stealing the turn.
	var own_solo_duel: bool = bm.player_party.size() == 1 and pc in bm.player_party and not pc.is_guest
	if "autobattle_locked" in pc and pc.autobattle_locked and not own_solo_duel:
		log_aside("[color=orange]⚠ %s auto-resolving turn (spotlight-locked, no manual menu)[/color]" % pc.combatant_name)
		_reset_menu_watchdog()
		if bm.has_method("execute_autobattle_for_current"):
			bm.execute_autobattle_for_current()
		return
	var elapsed: int = now - _menu_wd_started_ms
	if _menu_wd_retries >= MENU_WATCHDOG_MAX_RETRIES:
		# Terminal fallback (msg 2379): the menu is genuinely wedged; route via autobattle so the battle continues.
		push_error("[MENU-WATCHDOG] %s force-spawn failed %dx — routing via autobattle terminal fallback%s" % [pc.combatant_name, _menu_wd_retries, _menu_wd_diag(pc)])
		log_aside("[color=red]⚠ Menu wedged after %d retries — routing via autobattle[/color]" % _menu_wd_retries)
		_reset_menu_watchdog()
		if bm.has_method("execute_autobattle_for_current"):
			bm.execute_autobattle_for_current()
		return
	push_warning("[MENU-WATCHDOG] %s PLAYER_SELECTING sat %dms without menu — force-spawn attempt %d/%d%s" % [pc.combatant_name, elapsed, _menu_wd_retries + 1, MENU_WATCHDOG_MAX_RETRIES, _menu_wd_diag(pc)])
	log_aside("[color=orange]⚠ Menu recovery — spawning command menu for %s (attempt %d/%d)[/color]" % [pc.combatant_name, _menu_wd_retries + 1, MENU_WATCHDOG_MAX_RETRIES])
	_menu_wd_started_ms = now
	_menu_wd_retries += 1
	_show_win98_command_menu(pc)


## Diagnostic string dumped on watchdog trip (msg 2400 root-hunt): why the menu didn't spawn on the last _show_win98_command_menu call, plus known contributing state.
func _menu_wd_diag(pc: Combatant) -> String:
	var reason: String = "unknown"
	if _command_menu and "last_silent_return_reason" in _command_menu:
		reason = _command_menu.last_silent_return_reason
		if reason == "":
			reason = "spawn_ok_then_closed"
	var char_id: String = pc.combatant_name.to_lower().replace(" ", "_") if pc else "?"
	var ab_locked: bool = "autobattle_locked" in pc and pc.autobattle_locked
	var ab_enabled: bool = AutobattleSystem.is_autobattle_enabled(char_id) if AutobattleSystem else false
	var dbg_unlocked: bool = GameState.debug_all_pcs_unlocked if (GameState and "debug_all_pcs_unlocked" in GameState) else false
	var in_party: bool = pc in BattleManager.player_party if BattleManager else false
	var sprite_ct: int = party_sprite_nodes.size()
	# msg 2472 bonus: dump the per-job loss counter so tuning caps see the current tier at trip time. Reads pc.job.id; empty if the combatant has no job dict.
	var pc_job_id: String = ""
	if pc and pc.job is Dictionary:
		pc_job_id = str((pc.job as Dictionary).get("id", ""))
	var spotlight_losses: int = 0
	if pc_job_id != "" and GameState and "game_constants" in GameState:
		spotlight_losses = int(GameState.game_constants.get("spotlight_losses_" + pc_job_id, 0))
	# msg 2503 diagnostic — distinguish "menu freed" (invalid) from "menu valid but hidden" (someone called set_command_menu_visible(false) or set .visible=false directly). "valid-but-invisible" fingerprints the autobattle-editor-still-open / hidden-menu class specifically.
	var menu_status: String
	if not is_instance_valid(active_win98_menu):
		menu_status = "invalid"
	elif not active_win98_menu.visible:
		menu_status = "valid_but_invisible"
	else:
		menu_status = "valid_visible"  # should be unreachable — watchdog would have reset
	return " [reason=%s menu=%s ab_locked=%s ab_enabled=%s dbg_unlocked=%s in_party=%s sprite_ct=%d spotlight_losses=%d]" % [reason, menu_status, ab_locked, ab_enabled, dbg_unlocked, in_party, sprite_ct, spotlight_losses]


func _reset_menu_watchdog() -> void:
	_menu_wd_started_ms = 0
	_menu_wd_retries = 0


## A boss line mid-selection hides the menu ON PURPOSE (BattleCommandMenu spawns it hidden,
## _on_dialogue_finished re-shows it). Counting that as a wedge cost a slow reader their turn:
## 2.5s per retry, three retries, then the terminal fallback autobattles the turn away.
## BOUNDED: a line that never hides must not disarm the one net that keeps a battle un-wedgeable.
func _a_boss_line_owns_the_screen() -> bool:
	if not (_battle_dialogue != null and is_instance_valid(_battle_dialogue) and _battle_dialogue.visible):
		_boss_line_seen_ms = 0
		return false
	var now: int = Time.get_ticks_msec()
	if _boss_line_seen_ms == 0:
		_boss_line_seen_ms = now
	return now - _boss_line_seen_ms < BOSS_LINE_GRACE_MS


## Removed (struktured 2026-10-03): confirm on the Auto row now runs auto immediately and
## closes the menu on the SAME press, so a hold could never be observed — this was dead the
## moment Auto stopped having a submenu. Auto Rules opens only via the Start/F5 button now.


## The draw scale for a party sheet: frame-height target, per-job override, uniform bump. Extracted so a
## guard can ask for the SHIPPED scale of a real sheet — feet alignment is meaningless at a test's own scale.
static func party_sprite_scale(frames: SpriteFrames, job_id: String) -> float:
	var proc_target_height := 108.0  # was 144 — proportional shrink with PARTY_SPRITE_HEIGHT
	var out := 3.0
	if frames and frames.has_animation(&"idle") and frames.get_frame_count(&"idle") > 0:
		var ftex: Texture2D = frames.get_frame_texture(&"idle", 0)
		if ftex and ftex.get_height() > 128:
			out = PARTY_SPRITE_HEIGHT / float(ftex.get_height())
		elif ftex and ftex.get_height() > 48:
			out = proc_target_height / float(ftex.get_height())
	# Per-job override. NOT empty — fighter carries 1.4 (const above); the artist sheet fills only 0.38 of
	# its 256px frame, so frame-height scaling renders it smallest. It sizes the figure; PARTY_FEET_BELOW_SLOT
	# places it, because one number could not do both.
	out *= float(JOB_SCALE_OVERRIDES.get(job_id, 1.0))
	# Constant uniform bump — applies to artist + procedural paths alike.
	return out * SPRITE_SCALE_BUMP


## How far to drop this sprite so its FIGURE's feet land on PARTY_FEET_BELOW_SLOT, whatever the sheet.
## The opaque-bounds scan is AdvanceAura's — battle already owns one for a Texture2D and cutscenes' bubble
## anchor consumes it too; a third copy of "where is the figure in the frame" is what we are avoiding.
## 0.0 when the frame is unreadable or already lands on the line.
static func party_feet_correction(sprite: AnimatedSprite2D) -> float:
	## Idle frame 0: a slot placement must not shift when the sprite plays an attack.
	var figure: Rect2 = AdvanceAuraClass.figure_rect_in_sprite(sprite, &"idle")
	if figure.size.y <= 0.0:
		return 0.0
	return PARTY_FEET_BELOW_SLOT - figure.end.y


func _get_formation_offset(member_idx: int, party_size: int, formation: int = -1) -> Vector2:
	"""Calculate position offset for a party member based on current formation.

	Offset arrays are sized for the strict-5 party (Fighter/Cleric/Rogue/Mage/Bard).
	Member-index out-of-range cases fall through to Vector2.ZERO so a future
	temporarily-smaller party (debug scenario) doesn't crash, but for >5 the
	5th-slot offset is reused — adjust the constants here if the design ever
	grows past 5."""
	match (current_formation if formation < 0 else formation):
		PartyFormation.V_FORMATION:
			# Classic JRPG V-shape: front members lower, back higher.
			# Offsets scaled to 110px Y-gap so the stagger reads cleanly
			# at the wider party spacing (previously ±12 at 75px gap).
			var y_offsets = [18.0, 9.0, 0.0, -9.0, -18.0]
			return Vector2(0, y_offsets[member_idx] if member_idx < y_offsets.size() else 0.0)

		PartyFormation.FRONT_LINE:
			# All in a row, pushed forward (left toward enemies).
			# y-spread widened from ±20 to ±30 to match 110px base gap.
			var y_spread = [-30.0, -15.0, 0.0, 15.0, 30.0]
			var y = y_spread[member_idx] if member_idx < y_spread.size() else 0.0
			return Vector2(-30, y)

		PartyFormation.BACK_ROW:
			# All pushed back (right away from enemies).
			# y-spread widened from ±20 to ±30 to match 110px base gap.
			var y_spread = [-30.0, -15.0, 0.0, 15.0, 30.0]
			var y = y_spread[member_idx] if member_idx < y_spread.size() else 0.0
			return Vector2(30, y)

		PartyFormation.DIAMOND:
			# 1 front, 2 mid, 2 back — tank formation expanded for strict-5.
			# y offsets scaled to 110px gap (±20→±30, ±12→±18).
			match member_idx:
				0: return Vector2(-25, 0)    # Front (tank)
				1: return Vector2(0, -30)    # Mid-top
				2: return Vector2(0, 30)     # Mid-bottom
				3: return Vector2(25, -18)   # Back-top
				4: return Vector2(25, 18)    # Back-bottom
				_: return Vector2.ZERO

		PartyFormation.SPREAD:
			# Wide spacing to resist AoE — 5-member staggered pattern.
			# y-spread widened from ±40 to ±55 to match 110px base gap.
			var y_offsets = [-55.0, -27.0, 0.0, 27.0, 55.0]
			var x_offsets = [-15.0, 0.0, -15.0, 0.0, -15.0]
			var y = y_offsets[member_idx] if member_idx < y_offsets.size() else 0.0
			var x = x_offsets[member_idx] if member_idx < x_offsets.size() else 0.0
			return Vector2(x, y)

	return Vector2.ZERO


func cycle_formation() -> void:
	"""Cycle to the next party formation and reposition sprites"""
	current_formation = (current_formation + 1) % PartyFormation.size()
	var fname = FORMATION_NAMES[current_formation]
	var desc = FORMATION_DESCRIPTIONS[current_formation]
	log_aside("[color=cyan]Formation: %s — %s[/color]" % [fname, desc])
	SoundManager.play_ui("menu_move")
	TutorialHints.show(self, "first_formation")

	# Smoothly reposition party sprites, feet and attack home included (both were skipped here before)
	_place_party(true)

	# Apply formation stat modifiers via BattleManager
	_apply_formation_stats()


func _apply_formation_stats() -> void:
	apply_persisted_formation(party_members)


## Shared by cycle_formation and the next battle's start. The row index already survived; this is the attack and defense the buff wipe used to drop.
static func apply_persisted_formation(members: Array) -> void:
	for member in members:
		if not is_instance_valid(member):
			continue
		for buff_idx in range(member.active_buffs.size() - 1, -1, -1):
			if str(member.active_buffs[buff_idx].get("effect", "")).begins_with("formation_"):
				member.active_buffs.remove_at(buff_idx)
		for debuff_idx in range(member.active_debuffs.size() - 1, -1, -1):
			if str(member.active_debuffs[debuff_idx].get("effect", "")).begins_with("formation_"):
				member.active_debuffs.remove_at(debuff_idx)
	match current_formation:
		PartyFormation.FRONT_LINE:
			for member in members:
				if is_instance_valid(member) and member.is_alive:
					member.add_buff("formation_atk", "attack", 1.1, 999)
					member.add_debuff("formation_def", "defense", 0.9, 999)
		PartyFormation.BACK_ROW:
			for member in members:
				if is_instance_valid(member) and member.is_alive:
					member.add_buff("formation_def", "defense", 1.1, 999)
					member.add_debuff("formation_atk", "attack", 0.9, 999)


## Tweens that move a sprite keep themselves on it under one of these metas; while any is alive, the sprite's position is theirs.
const MOTION_METAS: Array[StringName] = [&"attack_tween", &"knockback_tween", &"motion_tween"]


## True while something is moving this sprite: a lunge or a group rush (attack_tween), a knock-back pop (knockback_tween),
## an escape hop (motion_tween). The idle sway below wrote position.y on EVERY sprite EVERY frame, so a lunge only ever
## moved in x and a pop's lift was taken back the same frame (struktured 2026-11-12, "attacking someone but aims center").
## Valid, not "running": hit-stop PAUSES a lunge at the impact, and the sway took y back for exactly that frame.
static func motion_owns(sprite: Node2D) -> bool:
	if sprite == null or not is_instance_valid(sprite):
		return false
	for key in MOTION_METAS:
		if sprite.has_meta(key):
			var tween = sprite.get_meta(key)
			if tween is Tween and (tween as Tween).is_valid():
				return true
	return false


## Kept for .793's callers and pins: the lunge's own question.
static func lunge_owns(sprite: Node2D) -> bool:
	if sprite == null or not is_instance_valid(sprite) or not sprite.has_meta("attack_tween"):
		return false
	var tween = sprite.get_meta("attack_tween")
	return tween is Tween and (tween as Tween).is_valid()


## The idle motion in px at time t: enemies sway ±3 (0.8, 0.95, 1.1 Hz…), the party breathes ±2 (0.4-0.55 Hz),
## each out of step with its neighbours. ONE function, because a knock-back leaves from and lands on this y.
static func idle_offset(is_enemy: bool, index: int, t: float) -> float:
	if is_enemy:
		return sin(t * (0.8 + float(index) * 0.15) * TAU + float(index) * 1.1) * 3.0
	return sin(t * (0.4 + float(index) * 0.05) * TAU + float(index) * 0.9) * 2.0


## Where the idle motion has this sprite's y right now; `fallback` for a sprite the idle writer does not move.
func idle_y(sprite: Node2D, fallback: float) -> float:
	var ei: int = enemy_sprite_nodes.find(sprite)
	if ei >= 0 and ei < _enemy_base_positions.size():
		return _enemy_base_positions[ei].y + idle_offset(true, ei, _idle_time)
	var pi: int = party_sprite_nodes.find(sprite)
	if pi >= 0 and pi < _party_base_positions.size():
		return _party_base_positions[pi].y + idle_offset(false, pi, _idle_time)
	return fallback


func _process_idle_animations(delta: float) -> void:
	"""Apply subtle idle sway to enemies and breathing to party sprites"""
	if _battle_ended:
		return
	_idle_time += delta

	# Enemy idle sway: ±3px Y oscillation at different frequencies per sprite
	for i in range(enemy_sprite_nodes.size()):
		var sprite = enemy_sprite_nodes[i]
		if not is_instance_valid(sprite):
			continue
		if i >= _enemy_base_positions.size():
			continue
		# Each enemy has a slightly different frequency (0.8, 0.95, 1.1 Hz)
		if not motion_owns(sprite):
			sprite.position.y = _enemy_base_positions[i].y + idle_offset(true, i, _idle_time)

	# Party idle breathing: ±2px Y oscillation at different rates per character
	for i in range(party_sprite_nodes.size()):
		var sprite = party_sprite_nodes[i]
		if not is_instance_valid(sprite):
			continue
		if i >= _party_base_positions.size():
			continue
		# Party members breathe at slightly different rates (0.4-0.55 Hz, slower = calmer)
		if not motion_owns(sprite):
			sprite.position.y = _party_base_positions[i].y + idle_offset(false, i, _idle_time)

	# Update buff/debuff visual overlays for all combatants
	_update_buff_debuff_visuals(delta)


func _open_autobattle_editor_for(combatant: Combatant) -> void:
	"""Open autobattle editor for a specific combatant"""
	if not combatant:
		return

	var char_id = combatant.combatant_name.to_lower().replace(" ", "_")
	var char_name = combatant.combatant_name

	# Hide the battle menu
	set_command_menu_visible(false)

	# Load and create editor
	var AutobattleGridEditorClass = load("res://src/ui/autobattle/AutobattleGridEditor.gd")
	var editor = AutobattleGridEditorClass.new()
	editor.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(editor)
	editor.setup(char_id, char_name, combatant)
	editor.closed.connect(_on_inline_autobattle_editor_closed.bind(editor))
	_active_inline_editor = editor
	print("Autobattle editor opened for %s (hold-A)" % char_name)


## Tick 409: Scriptweaver's create_autobattle_script meta-ability fires
## this. Opens the editor for the caster (target_type=self per ability
## data) and clears the meta_autobattle_editor_requested flag so a
## subsequent in-battle save doesn't re-trigger the editor.
func _on_meta_autobattle_editor_requested(caster: Combatant) -> void:
	if caster == null or not is_instance_valid(caster):
		return
	_open_autobattle_editor_for(caster)
	if GameState and "game_constants" in GameState:
		GameState.game_constants["meta_autobattle_editor_requested"] = false


func _on_inline_autobattle_editor_closed(editor: Control) -> void:
	"""Handle inline autobattle editor closing"""
	if editor and is_instance_valid(editor):
		editor.queue_free()
	if _active_inline_editor == editor:
		_active_inline_editor = null
	# Show menu again
	set_command_menu_visible(true)


func _restart_battle() -> void:
	"""Restart the battle"""
	_hud_retired = false
	_battle_ended = false
	_battle_victory = false

	# Remove victory overlay if it persisted from the last battle
	var victory_overlay = get_node_or_null("VictoryResults")
	if victory_overlay:
		victory_overlay.queue_free()

	# Stop any playing music (will restart when battle starts)
	SoundManager.stop_music()

	# Clean up any stray menus
	if active_win98_menu and is_instance_valid(active_win98_menu):
		BattleCommandMenu.trace_menu("[MENU-NULL] t=%dms path=restart_battle_cleanup" % Time.get_ticks_msec())
		active_win98_menu.queue_free()
		active_win98_menu = null

	# Clear old enemies
	for enemy in test_enemies:
		if is_instance_valid(enemy):
			enemy.queue_free()
	test_enemies.clear()

	# Clear enemy sprites
	for sprite in enemy_sprite_nodes:
		if is_instance_valid(sprite):
			sprite.queue_free()
	enemy_sprite_nodes.clear()

	for animator in enemy_animators:
		if is_instance_valid(animator):
			animator.queue_free()
	enemy_animators.clear()

	# Clear enemy status UI (managed by _ui_manager)
	if _ui_manager:
		for box in _ui_manager._enemy_status_boxes:
			if is_instance_valid(box):
				box.queue_free()
		_ui_manager._enemy_status_boxes.clear()
		_ui_manager._revealed_enemies.clear()

	# Reset party HP/MP. A permadeath marker stays, and that ally stays down — a full heal here used to erase the marker and stand them up.
	for member in party_members:
		var erased := member.has_method("has_status") and member.has_status("permakilled")
		member.current_mp = member.max_mp
		member.current_ap = 0
		member.is_defending = false
		if not erased:
			member.current_hp = member.max_hp
			member.is_alive = true
		if member.has_method("clear_transient_statuses"):
			member.clear_transient_statuses()
		else:
			member.status_effects.clear()

	# Reset party sprite visibility
	for sprite in party_sprite_nodes:
		if is_instance_valid(sprite):
			sprite.modulate.a = 1.0

	# Spawn new enemies and start battle
	_spawn_enemies()
	_create_battle_sprites()
	BattleManager.start_battle(_players_for_battle(), test_enemies)


## CTB Phase Handlers
func _on_selection_phase_started() -> void:
	"""Handle selection phase start"""
	log_aside("\n[color=yellow]>>> Selection Phase[/color]")
	if _log_strip != null:
		_log_strip.selection_started()
	# Subtle tick to signal the start of the player input window
	SoundManager.play_ui("phase_select")

	# Check if autobattle cancellation was queued during last execution phase
	if AutobattleSystem.cancel_all_next_turn:
		_cancel_all_autobattle()

	_repaint_soon()


## BDFFHD signature: the active PC sprite slides slightly toward the
## enemies (left, since the party is anchored on the right) at the start
## of their selection turn, then slides back into formation when the
## turn ends. Clear who's-up signal without needing a portrait highlight
## or arrow indicator. Per cowir-battle's design lock 2026-06-04.
const ACTIVE_PC_STEP_OUT_OFFSET: float = -80.0
const ACTIVE_PC_STEP_TWEEN_TIME: float = 0.18
const ACTIVE_PC_DIM_COLOR: Color = Color(0.55, 0.55, 0.65, 1.0)


## Which party slot is standing stepped-out for its selection turn (-1 = nobody).
var _stepped_out_idx: int = -1
## How far that slot stands from home; BattleCommandMenu adds it to the target box.
var _stepped_out_shift: Vector2 = Vector2(ACTIVE_PC_STEP_OUT_OFFSET, 0.0)


func _mark_stepped_out(idx: int, step_out: bool) -> void:
	if step_out:
		_stepped_out_idx = idx
	elif _stepped_out_idx == idx:
		_stepped_out_idx = -1


func _step_active_pc(combatant: Combatant, step_out: bool) -> void:
	if combatant == null or not (combatant in BattleManager.player_party):
		return
	var idx: int = BattleManager.player_party.find(combatant)
	if idx < 0 or idx >= party_sprite_nodes.size() or idx >= _party_base_positions.size():
		return
	var sprite = party_sprite_nodes[idx]
	if not is_instance_valid(sprite):
		return
	var base: Vector2 = _party_base_positions[idx]
	var target: Vector2 = base + Vector2(ACTIVE_PC_STEP_OUT_OFFSET, 0.0) if step_out else base
	_mark_stepped_out(idx, step_out)
	var tween = create_tween()
	tween.tween_property(sprite, "position", target, ACTIVE_PC_STEP_TWEEN_TIME) \
		.set_trans(Tween.TRANS_QUAD) \
		.set_ease(Tween.EASE_OUT if step_out else Tween.EASE_IN)
	_dim_inactive_party(idx, step_out)


func _dim_inactive_party(active_idx: int, dim_others: bool) -> void:
	for i in party_sprite_nodes.size():
		var s = party_sprite_nodes[i]
		if not is_instance_valid(s):
			continue
		var target_mod: Color = Color.WHITE
		if dim_others and i != active_idx:
			target_mod = ACTIVE_PC_DIM_COLOR
		## The dim is a FACTOR on the rest colour, so a poisoned or fallen member keeps its tint under it.
		s.set_meta("dim_modulate", target_mod)
		var t = _flash_tween(s)
		t.tween_property(s, "modulate", rest_modulate(s), ACTIVE_PC_STEP_TWEEN_TIME)


func _on_selection_turn_started(combatant: Combatant) -> void:
	"""Handle selection turn start - show menu for player"""
	_command_menu.invalidate_alive_cache()
	log_aside("[color=aqua]%s selecting...[/color]" % combatant.combatant_name)
	if BattleManager.opening_auto_turn or not (combatant in BattleManager.player_party) or _command_menu.plays_itself(combatant):
		_repaint_soon()
	else:
		_repaint_asked = false
		_strip_asked = false
		_update_turn_info()
		_update_ui()

	# Show Win98 menu for player selection (use BattleManager.player_party for correct object identity)
	var is_player = combatant in BattleManager.player_party
	if is_player:
		# Play da-ding sound for player turn
		SoundManager.play_ui("player_turn")
		if combatant.current_ap > 0:
			var more: String = Win98Menu.REMOTE_ADVANCE if Win98Menu.remote_only() else ("Advance" if RealPads.touch_only() else InputProfileManager.hint_for_action("battle_advance"))
			_show_hint("advance", ("%d AP banked. %s queues more." if Win98Menu.remote_only() else "You have %d AP! Press %s to queue extra actions.") % [combatant.current_ap, more], "%d AP banked. %s queues more." % [combatant.current_ap, more])
			TutorialHints.show(self, "advance_defer")
		# BDFFHD signature step-out toward the enemies — clear who's-up cue.
		_step_active_pc(combatant, true)
	# Autobattle ends this turn before the frame draws: 722 menus were built and thrown away in one of his sessions.
	if use_win98_menus and is_player and not BattleManager.opening_auto_turn:
		_show_win98_command_menu(combatant)


func _on_selection_turn_ended(combatant: Combatant) -> void:
	"""Handle selection turn end"""
	_close_win98_menu()
	# Return the active PC to formation (no-op for enemies).
	_step_active_pc(combatant, false)
	_tell_enemy_advance(combatant)
	_repaint_soon()


var _repaint_asked := false
var _strip_asked := false


## Turn order and side panels, once, at the end of this frame. A round's automatic turns are all chosen inside one frame, and each one
## rebuilt the whole strip twice over for a picture nobody saw: ~600 nodes, one slow frame a round in a grind (closing probe, .930).
func _repaint_soon() -> void:
	_strip_asked = true
	_panels_soon()


## The side panels alone: an HP or AP change moves nobody in the turn order. Every fighter's +1 AP used to redraw both panels, five times a round.
func _panels_soon() -> void:
	if _repaint_asked:
		return
	_repaint_asked = true
	_repaint_now.call_deferred()


## Does nothing when a player's turn already painted this frame.
func _repaint_now() -> void:
	if not _repaint_asked:
		return
	var strip := _strip_asked
	_repaint_asked = false
	_strip_asked = false
	if not is_inside_tree():
		return
	if strip:
		_update_turn_info()
	_update_ui()


func _on_execution_phase_started() -> void:
	"""Handle execution phase start - all actions now execute"""
	log_aside("\n[color=yellow]>>> Execution Phase[/color]")
	if _log_strip != null:
		_log_strip.execution_started()
	# Brief low pulse to signal the action window opening
	SoundManager.play_ui("phase_execute")
	_repaint_soon()


## A turn lost to a status had NO audio at all. BattleManager's six skip paths (stun,
## cannot_act, sleep, confuse-with-no-target, fear, charm) each emit a "<status>_skip" type,
## so keying on the SUFFIX covers a seventh for free instead of pinning today's list.
## Returns whether the cue actually fired, so a test can assert BEHAVIOUR rather than grep
## for the call — a source pin cannot tell live code from dead code.
func _cue_if_turn_skipped(action: Dictionary) -> bool:
	if not str(action.get("type", "")).ends_with("_skip"):
		return false
	return SoundManager.play_status_if_authored("status_cannot_act")

## An Advance RUNNING, as the same cards: lit step, peeled done steps with who they really hit, "held"
## for a step that never fired. Party only; a menu Advance and an autobattle plan arrive identically.
var _run_cards: AdvanceQueueCards = null
var _run_actor: Combatant = null


func _track_advance_run_begin(combatant: Combatant, action: Dictionary) -> void:
	var is_advance: bool = str(action.get("type", "")) == "advance"
	if _run_actor != null and (combatant != _run_actor or is_advance):
		_end_advance_run()
	if not is_advance or not (combatant in party_members):
		return
	var sprite: Node2D = _get_combatant_sprite(combatant)
	if sprite == null or not is_instance_valid(sprite):
		return
	if _run_cards == null or not is_instance_valid(_run_cards):
		_run_cards = AdvanceQueueCards.new()
		_run_cards.name = "AdvanceRunCards"
		add_child(_run_cards)
	var at: Vector2 = _stable_sprite_anchor(sprite)
	_run_actor = combatant
	_run_cards.run_begin(action.get("actions", []), Rect2(at - Vector2(40, 90), Vector2(80, 120)), _queue_cards_animate())


func _track_advance_run_step(combatant: Combatant, action: Dictionary, targets: Array) -> void:
	if _run_actor == null or combatant != _run_actor or str(action.get("type", "")) == "advance":
		return
	if _run_cards == null or not is_instance_valid(_run_cards) or not _run_cards.is_running():
		return
	_run_cards.run_step(targets, _queue_cards_animate(), action)
	if not _run_cards.is_running():
		_end_advance_run()


func _end_advance_run() -> void:
	if _run_cards and is_instance_valid(_run_cards):
		_run_cards.run_end(_queue_cards_animate())
	_run_actor = null


func _queue_cards_animate() -> bool:
	return Engine.time_scale < 4.0 and not turbo_mode


func _on_action_executing(combatant: Combatant, action: Dictionary) -> void:
	"""Handle action executing - play animations here"""
	# msg 2749 cycle 12: cache the signal-arg combatant so _on_damage_dealt / _play_ability_animation don't have to read the stale BattleManager.current_combatant. Cleared in _on_action_executed so a status-tick damage_dealt emit outside an action (poison at round-end, reactive counter) never carries a stale attribution.
	_last_acting_combatant = combatant
	_action_serial += 1  # a hit's weight belongs to ONE action (see _note_hit_weight)
	if combatant in BattleManager.enemy_party and str(action.get("type", "")) in ["attack", "ability"] \
			and randf() < float(BossBarks.data().get("windup_chance", 0.5)):
		_boss_bark(combatant, "windup")
	_repaint_soon()
	_track_advance_run_begin(combatant, action)

	# Placed above the animator lookup deliberately — that guard returns early for any
	# combatant without one, and losing a turn is exactly as audible either way.
	_cue_if_turn_skipped(action)

	# Cheese It! announces like a signature card so the funny name is on screen, not only in the log.
	# The spoken bark ("Cheese it!") is voiced the same way a signature card bark is: prerendered
	# play_voiced_line, only when the wall can actually appear. The card title/subtitle stay flavour.
	if str(action.get("type", "")) == "ability":
		var cheese_ability: Dictionary = JobSystem.get_ability(str(action.get("ability_id", ""))) if JobSystem else {}
		if bool(cheese_ability.get("covers_caster", false)):
			var cheese_hold: float = 0.7
			# Yield the front as the card lands, but only when a wall can actually appear
			# (a recast refused by a standing wall, the cap, or the cooldown must not walk him back).
			if BattleManager and BattleManager._cheese_it_allowed(combatant):
				var bark: String = str(cheese_ability.get("bark", "Cheese it!"))
				if bark != "" and SoundManager != null:
					var cheese_sec: float = SoundManager.play_voiced_line(combatant.combatant_name, bark, self)
					cheese_hold = maxf(cheese_hold, cheese_sec * Engine.time_scale)
				_begin_cheese_king_step_back(combatant)
				_show_cheese_it_popup(combatant)
			_show_signature_card({
				"title": str(cheese_ability.get("name", "Cheese It!")),
				"subtitle": "A wall of rats scrambles into place!",
			}, cheese_ability, cheese_hold)

	# Get combatant's animator and sprite
	var animator = _get_combatant_animator(combatant)
	var attacker_sprite = _get_combatant_sprite(combatant)
	if not animator:
		return

	var action_type = action.get("type", "")
	# Cinematic pacing (struktured 2026-07-17: "everyone swarms the monsters in 2-3 seconds"): at Full Render speed each action HOLDS the stage until its performance finishes — the queue serializes into one-actor-at-a-time spotlights. 2x+/turbo/console keep the fast pacing.
	var full_render_this: bool = action_type == "ability" and _full_render_active(combatant)
	if _brisk_pace() and action_type in ["attack", "ability", "item"]:
		BattleManager.presentation_hold = BRISK_ACTION_HOLD
	if _spotlight_pace():
		match action_type:
			"attack":
				BattleManager.presentation_hold = 0.62
			"ability":
				BattleManager.presentation_hold = 0.95 if full_render_this else 0.62
			"item":
				BattleManager.presentation_hold = 0.45
			"advance":
				## The first sub-action's lunge started the same frame as this flourish and masked it.
				## BattleManager._execute_advance awaits this hold before its first sub-action.
				BattleManager.presentation_hold = advance_presentation_hold((action.get("actions", []) as Array).size())
	match action_type:
		"attack":
			_current_ability_id = ""  # Clear — this is a basic attack
			var target = action.get("target") as Combatant
			var target_sprite = _get_combatant_sprite(target)
			var target_animator = _get_combatant_animator(target)

			# Move attacker toward target, attack, then return
			if attacker_sprite and target_sprite:
				_animate_melee_attack(attacker_sprite, target_sprite, animator, target_animator, 0.0, "", true)
				## The stage is held for the whole lunge at spotlight pace, so the next actor doesn't start under a long swing;
				## at 4x only until this one has landed. Turbo, console and 8x+ keep .790's per-action wait.
				if _spotlight_pace():
					BattleManager.presentation_hold = maxf(BattleManager.presentation_hold, _last_lunge_length + 0.05)
				elif _brisk_pace():
					BattleManager.presentation_hold = brisk_hold(_last_contact_in)
			else:
				# Fallback if no sprites
				animator.play_attack(func():
					if target_animator:
						target_animator.play_hit()
				)
		"ability":
			var ability_id = action.get("ability_id", "")
			var targets = action.get("targets", [])
			var ability = JobSystem.get_ability(ability_id)
			var ability_type = ability.get("type", "magic")
			## Was ability.get("animation") — the bucket. _ability_anim_name prefers the sheet's own art, and ONLY this call makes it reachable outside Full Render.
			var anim_type: String = _ability_anim_name(ability, animator)

			# Track ability so damage callback plays element sound instead of generic hit
			_current_ability_id = ability_id

			# Play the ability-specific sound (fire, ice, lightning, etc.)
			SoundManager.play_ability(ability_id)

			var sig_seq := signature_sequence(combatant, ability_id)
			if sig_seq == "":
				sig_seq = glory_sequence(combatant, ability)
			if sig_seq != "":
				_play_signature(combatant, attacker_sprite, animator, ability, targets, sig_seq)
			## A thrown or spat physical move does not walk up to its target (sprites 23997, adhoc 24012): its family
			## sequence is the delivery, played like a cast, so the hit waits for the projectile to land.
			elif ability_type == "physical" and _ranged_sequence(ability, targets) != "":
				## Not a lunge: a landed or fizzled beat must not wait out the PREVIOUS melee's contact clock (adhoc 24015).
				_melee_contact_timer = null
				## The thing leaves the hand on the throwing pose's own impact frame, not on the pose's first one.
				var release: float = animator.impact_time(animator.shown_animation_for(_ability_anim_name(ability, animator))) if animator else 0.0
				if targets.size() > 1:
					_play_melee_cloud(combatant, attacker_sprite, ability, targets, release)
				_play_ability_sequence(combatant, attacker_sprite, animator, ability, targets, _ranged_sequence(ability, targets), false, release)
			# Physical abilities move to target
			elif ability_type == "physical" and targets.size() > 0:
				var target_sprite = _get_combatant_sprite(targets[0])
				var target_animator = _get_combatant_animator(targets[0])
				if attacker_sprite and target_sprite:
					_animate_melee_attack(attacker_sprite, target_sprite, animator, target_animator, 0.0, _ability_sheet_anim(ability, animator))
					if _spotlight_pace():
						BattleManager.presentation_hold = maxf(BattleManager.presentation_hold, _last_lunge_length + 0.05)
					elif _brisk_pace():
						BattleManager.presentation_hold = brisk_hold(_last_contact_in)
					_melee_contact_timer = get_tree().create_timer(_last_contact_in)
					_play_melee_overlay(combatant, attacker_sprite, ability, targets)
				else:
					_play_ability_animation(anim_type, animator)
					_spawn_ability_effects(ability, targets)
			elif _ability_sequence(ability) != "":
				_play_ability_sequence(combatant, attacker_sprite, animator, ability, targets)
			elif full_render_this:
				_play_ability_full_render(combatant, attacker_sprite, animator, ability, targets)
			else:
				_spawn_cast_anticipation(attacker_sprite, ability)
				_play_ability_animation(anim_type, animator)
				_spawn_ability_effects(ability, targets)
		"advance":
			## Sub-actions still play their own animations; the QUEUEING beat had none at all, so
			## a job shipping bespoke `advance` art had it sit unreachable. Gated on the sheet
			## actually carrying it, so jobs without the art are unchanged.
			if animator and animator.has_named_animation("advance"):
				animator.play_named_animation("advance")
			_spawn_advance_flourish(combatant, attacker_sprite, (action.get("actions", []) as Array).size(), bool(action.get("full_bank", false)))
		"item":
			SoundManager.play_item(str(action.get("item_id", "")))
			animator.play_item()
		"retreat":
			## A grind's safety retreat is a flee attempt and had no cue at all; gated like the other
			## grind-noisy cues so a turbo/console retreat doesn't stack (cowir-sfx 23484, battle 23486).
			## The cue KEY, not the ability id: the orphan audit reads every play_* literal as a sound key,
			## and "flee" is none (cowir-sfx 23570). Trimmed -6 dB onto the -12 a cast Flee plays at, so a
			## grind retreat is never louder than the ability it is (cowir-main 23577, autogrind 23578).
			if signature_sound_allowed():
				SoundManager.play_battle_scaled("ability_flee", -6.0)
		"defer":
			animator.play_named_animation("defer")
			if not (combatant in party_members):
				_spawn_enemy_brace(attacker_sprite)


func _on_group_attack_executing(participants: Array, group_type: String, targets: Array, formation_id: String = "") -> void:
	"""Play simultaneous attack animations on all party members for group actions"""
	_update_turn_info()
	TutorialHints.show(self, "group_attacks")

	# Group attack SFX — per-formation sounds when available
	if group_type == "formation" and formation_id != "":
		var formation_key = "formation_" + formation_id
		if not _try_play_formation_sfx(formation_key):
			SoundManager.play_flourish("group_formation")
	else:
		match group_type:
			"limit_break":
				SoundManager.play_flourish("group_limit_break")
				# Job stinger for the party leader; the helper owns the turbo/console gate.
				var stinger_key := limit_break_stinger_key(participants)
				if stinger_key != "":
					SoundManager.play_music(stinger_key)
			"combo_magic":
				SoundManager.play_flourish("group_combo_magic")
			_:
				SoundManager.play_flourish("group_all_out")

	# Screen shake — intensity scales with group type
	var shake_intensity: float
	var shake_duration: float
	match group_type:
		"limit_break":
			shake_intensity = 18.0
			shake_duration = 0.6
		"combo_magic":
			shake_intensity = 14.0
			shake_duration = 0.5
		"formation":
			shake_intensity = 12.0
			shake_duration = 0.45
		_:
			shake_intensity = 10.0
			shake_duration = 0.35
	EffectSystem._trigger_screen_shake(shake_intensity, shake_duration)

	# Flash the whole battlefield — distinct color per group type
	var flash_color: Color
	match group_type:
		"limit_break":
			flash_color = Color(1.0, 0.85, 0.0, 0.55)  # Gold
		"combo_magic":
			flash_color = Color(0.7, 0.2, 1.0, 0.5)     # Purple
		"formation":
			flash_color = Color(0.2, 0.9, 1.0, 0.45)     # Cyan
		_:
			flash_color = Color(1.0, 0.5, 0.0, 0.4)      # Orange
	_spawn_screen_flash(flash_color, 0.55 if group_type == "combo_magic" else 0.45)

	# Limit Break: second brighter gold flash for drama
	if group_type == "limit_break":
		_spawn_screen_flash(Color(1.0, 1.0, 0.7, 0.4), 0.3, 0.1)

	# Combo Magic: second pulsing cyan flash
	if group_type == "combo_magic":
		_spawn_screen_flash(Color(0.2, 0.8, 1.0, 0.35), 0.4, 0.15)

	## `lunges_started` counts only the members who ACTUALLY lunge, so a skipped or dead participant
	## does not leave a hole in the cascade.
	var lunges_started: int = 0
	# Play attack animation on every participating party member — staggered for limit_break (see
	# LIMIT_BREAK_LUNGE_STAGGER_SEC), simultaneous for the rest.
	for participant in participants:
		if not (participant is Combatant) or not participant.is_alive:
			continue
		var idx = BattleManager.player_party.find(participant)
		if idx < 0 or idx >= party_animators.size():
			continue
		var anim = party_animators[idx]
		if not anim:
			continue
		var sprite = party_sprite_nodes[idx] if idx < party_sprite_nodes.size() else null

		# Limit Break: each party member lunges at a different enemy (or wraps around)
		if group_type == "limit_break" and targets.size() > 0 and sprite:
			var target_idx = BattleManager.player_party.find(participant) % targets.size()
			var target_combatant = targets[target_idx] as Combatant
			var target_sprite = _get_combatant_sprite(target_combatant)
			if target_sprite:
				## The stagger the old comment here PROMISED AND NEVER DID. Every lunge started in the
				## same frame; see LIMIT_BREAK_LUNGE_STAGGER_SEC for why the interval is its own
				## constant and why it must clear 80 ms.
				var lead_in: float = float(lunges_started) * LIMIT_BREAK_LUNGE_STAGGER_SEC
				lunges_started += 1
				var target_anim: BattleAnimatorClass = null
				var enemy_idx = BattleManager.enemy_party.find(target_combatant)
				if enemy_idx >= 0 and enemy_idx < enemy_animators.size():
					target_anim = enemy_animators[enemy_idx]
				_animate_melee_attack(sprite, target_sprite, anim, target_anim, lead_in)
				# Spawn physical hit effect on impact (msg 2569 #1: stable anchor so mid-tween targets don't drag the effect off). weapon_type from participant so each limit-break lunge plays its own weapon SFX (msg 2754 cycle 14).
				## Shifted by the same lead-in so the impact still lands with ITS lunge rather than
				## with the first one. Connected, never awaited — an await here would serialise the
				## cascade into five sequential full lunges.
				_spawn_impact_after(lead_in, target_sprite, _weapon_type_for(participant))
				continue
		# Combo Magic: casters step forward, cast animation, converging spell effects
		if group_type == "combo_magic":
			if sprite:
				# Store home and step forward
				if not sprite.has_meta("home_position"):
					sprite.set_meta("home_position", sprite.position)
				var home = sprite.get_meta("home_position")
				var step_pos = home + Vector2(-30, 0)  # Step toward enemies

				var cast_tween = sprite.create_tween()  # dies with the caster; see _animate_melee_attack
				sprite.set_meta("attack_tween", cast_tween)

				# Staggered step forward
				cast_tween.tween_interval(idx * 0.08)
				cast_tween.tween_property(sprite, "position", step_pos, 0.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

				# Cast animation
				cast_tween.tween_callback(func():
					if anim and is_instance_valid(anim):
						anim.play_named_animation("cast")
				)

				# Spawn spell effects on targets — each caster contributes one element type
				var combo_effects = [EffectSystem.EffectType.FIRE, EffectSystem.EffectType.ICE, EffectSystem.EffectType.LIGHTNING]
				var my_effect = combo_effects[idx % combo_effects.size()]
				cast_tween.tween_interval(0.15)
				cast_tween.tween_callback(func():
					for target in targets:
						var t_sprite2 = _get_combatant_sprite(target as Combatant)
						if t_sprite2 and is_instance_valid(t_sprite2):
							# Spawn from caster's position toward target for "converging" feel — stable anchor + scatter offset (msg 2569 #1)
							var offset = Vector2(randf_range(-15, 15), randf_range(-15, 15))
							EffectSystem.spawn_effect(my_effect, _stable_sprite_anchor(t_sprite2) + offset, Callable(), 1.5)
				)

				# Hold then return
				cast_tween.tween_interval(0.3)
				cast_tween.tween_property(sprite, "position", home, 0.2).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			else:
				anim.play_named_animation("cast")
			continue
		# All-Out Attack: party rushes in together toward enemies
		if group_type == "all_out_attack" and sprite and targets.size() > 0:
			# Calculate center of enemy formation as rush target
			var enemy_center = Vector2.ZERO
			var enemy_count = 0
			for t in targets:
				var ts = _get_combatant_sprite(t as Combatant)
				if ts:
					enemy_center += ts.position
					enemy_count += 1
			if enemy_count > 0:
				enemy_center /= enemy_count

			# Store home position
			if not sprite.has_meta("home_position"):
				sprite.set_meta("home_position", sprite.position)
			var home = sprite.get_meta("home_position")

			# Each member lunges to a slightly offset position near enemy center
			var direction = (enemy_center - home).normalized()
			var rush_pos = enemy_center - direction * (50 + idx * 15)  # Stagger depth

			var rush_tween = sprite.create_tween()  # dies with the attacker; see _animate_melee_attack
			sprite.set_meta("attack_tween", rush_tween)

			# Staggered start (0-0.1s per member)
			var stagger = idx * 0.05
			rush_tween.tween_interval(stagger)

			# Rush forward
			rush_tween.tween_property(sprite, "position", rush_pos, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

			# Attack animation + hit effects on all enemies
			rush_tween.tween_callback(func():
				if not is_instance_valid(self): return
				if anim and is_instance_valid(anim):
					anim.play_attack()
				for t in targets:
					var ts2 = _get_combatant_sprite(t as Combatant)
					if ts2 and is_instance_valid(ts2):
						# Scattered impact bursts on all enemies at rush moment — anchor to stable rest so mid-hit knockback doesn't drag them (msg 2569 #1). weapon_type from participant (msg 2754 cycle 14).
						EffectSystem.spawn_effect(EffectSystem.EffectType.PHYSICAL, _stable_sprite_anchor(ts2) + Vector2(randf_range(-8, 8), randf_range(-8, 8)), Callable(), 1.0, _weapon_type_for(participant))
						var eidx = BattleManager.enemy_party.find(t)
						if eidx >= 0 and eidx < enemy_animators.size():
							enemy_animators[eidx].play_hit()
			)

			# Hold briefly at impact
			rush_tween.tween_interval(0.2)

			# Return home
			rush_tween.tween_property(sprite, "position", home, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			continue

		# Formation/fallback: play attack animation in place + physical effects (stable anchor per msg 2569 #1). weapon_type from participant (msg 2754 cycle 14).
		anim.play_attack()
		for target in targets:
			var t_sprite = _get_combatant_sprite(target as Combatant)
			if t_sprite:
				EffectSystem.spawn_effect(EffectSystem.EffectType.PHYSICAL, _stable_sprite_anchor(t_sprite), Callable(), 1.0, _weapon_type_for(participant))

	# Safety net: force-reset all party sprites to home positions after rush animations
	# This catches any case where a return-home tween gets interrupted or killed
	if group_type in ["all_out_attack", "combo_magic", "limit_break", "formation"]:
		# Bound method (not lambda): auto-disconnects when self frees — lambda captures logged "capture was freed" engine errors at battle teardown.
		get_tree().create_timer(1.5).timeout.connect(_snap_party_sprites_home)


## Safety-net reset for a single attacker after their action resolves.
## Restores the sprite to home_position and returns the animator to
## idle so monsters (or players) can't get stuck frozen at the attack
## frame/position when the return tween was interrupted.
func _reset_attacker_home(combatant: Combatant) -> void:
	if _battle_victory:
		return
	if not combatant or not is_instance_valid(combatant):
		return
	var sprite = _get_combatant_sprite(combatant)
	var animator = _get_combatant_animator(combatant)
	# Give the existing return-home tween a bit of time to complete before
	# we forcibly snap — otherwise we fight it and look jittery.
	get_tree().create_timer(0.7).timeout.connect(_delayed_snap_and_idle.bind(sprite, animator))


## Timer-safe helpers: bound methods auto-disconnect when self frees, so battle teardown can't fire them with freed captures (smoke-log engine-error class, 2026-07-11).
func _delayed_snap_and_idle(sprite, animator, waited: float = 0.0) -> void:
	# F12 2026-09-20: this snap fired after play_victory and froze the rogue on idle.
	if _battle_victory:
		return
	## A flat 0.7 s cut every swing longer than 0.53 s at frame 4 (a 10-frame staff, a 13-frame boss). The snap
	## is a safety net for a STUCK pose, so it waits while the pose is still drawing or the lunge still moving.
	if waited < SNAP_WAIT_MAX and _swing_in_flight(sprite, animator):
		get_tree().create_timer(0.1).timeout.connect(_delayed_snap_and_idle.bind(sprite, animator, waited + 0.1))
		return
	if sprite and is_instance_valid(sprite) and sprite.has_meta("home_position"):
		var home = sprite.get_meta("home_position")
		if sprite.position.distance_to(home) > 2.0:
			sprite.position = home
	if animator and is_instance_valid(animator):
		animator.set_idle()


func _swing_in_flight(sprite, animator) -> bool:
	if animator and is_instance_valid(animator) and animator.one_shot_running():
		return true
	if sprite and is_instance_valid(sprite) and sprite.has_meta("attack_tween"):
		var lunge = sprite.get_meta("attack_tween")
		if lunge is Tween and lunge.is_valid() and lunge.is_running():
			return true
	return false


## Impact effect for a staggered lunge. Timer-and-connect, the idiom this file already uses at
## _delayed_snap_and_idle — NOT an await, which in the caller's loop would serialise the cascade.
func _spawn_impact_after(delay: float, target_sprite: Node2D, weapon_type: String) -> void:
	if delay <= 0.0:
		if is_instance_valid(target_sprite):
			EffectSystem.spawn_effect(EffectSystem.EffectType.PHYSICAL, _stable_sprite_anchor(target_sprite), Callable(), 1.0, weapon_type)
		return
	get_tree().create_timer(delay).timeout.connect(_spawn_impact_now.bind(target_sprite, weapon_type))


func _spawn_impact_now(target_sprite: Node2D, weapon_type: String) -> void:
	if not is_instance_valid(target_sprite):
		return
	EffectSystem.spawn_effect(EffectSystem.EffectType.PHYSICAL, _stable_sprite_anchor(target_sprite), Callable(), 1.0, weapon_type)


func _delayed_play_hit_fx(target_anim, target_sprite) -> void:
	if target_anim and is_instance_valid(target_anim) and is_instance_valid(target_sprite):
		var hit: Dictionary = target_sprite.get_meta("hit_landing", {"w": 0.0, "kill": false})
		target_sprite.remove_meta("hit_landing")
		var w: float = float(hit["w"])
		var by: Combatant = hit_attacker(hit, _last_acting_combatant)
		var crit: bool = bool(hit.get("crit", false))
		target_anim.play_hit()
		# Stable anchor: multi-hit chains can arrive while target is still tweening back from the previous hit (msg 2569 #1). weapon_type from the cycle-12 signal cache — solo melee = _last_acting_combatant is the attacker (msg 2754 cycle 14).
		var kb_dir = -1.0 if enemy_sprite_nodes.has(target_sprite) else 1.0
		var jt := _tier()
		## The OFF tier (16x+, turbo, the console) keeps .790's effect; below it the hit draws its WEAPON's spark,
		## sized by the weight, and the weight (not the effect) owns the shake.
		if jt == BattleJuice.Tier.OFF:
			EffectSystem.spawn_effect(EffectSystem.EffectType.PHYSICAL, _stable_sprite_anchor(target_sprite), Callable(), 1.0, _weapon_type_for(by))
		else:
			## Reduce Flashes: the spark stays (it says which weapon hit) but never grows past a light hit's size.
			var spark_w: float = minf(w, HIT_SPARK_REDUCED_MAX) if _flashes_suppressed() else w
			## Drawn on the FIGURE (cutscenes' _figure_anchor): a hero stands ~95 px off its frame's centre.
			var struck: Vector2 = _figure_anchor(target_sprite)
			var spark: String = hit_spark_for(by)
			match hit_mark(str(_current_ability_id), spark):
				"overlay":
					## The ability's own melee overlay owns the CUT (sprites 24010); the weight still lands below.
					## The weapon's hit cue still sounds: an overlay's own cue is authored to sit on top of it (sfx 23790).
					EffectSystem.play_hit_cue(_weapon_type_for(by), crit)
				"family":
					EffectSystem.play_hit_cue(_weapon_type_for(by), crit)
					EffectSystem.spawn_sequence(HIT_FAMILY_PREFIX + spark, struck, struck, 1.0 + spark_w, {}, 1, not signature_sound_allowed())
				_:
					EffectSystem.spawn_hit_spark(struck, spark, spark_w, kb_dir, _hit_spark_tint(by), jt == BattleJuice.Tier.MINIMAL, crit)
		_apply_hit_knockback(target_sprite, kb_dir, lerpf(HIT_KNOCKBACK.x, HIT_KNOCKBACK.y, w))
		_apply_hit_flash(target_sprite, _class_flash_hold(by, jt))
		if jt <= BattleJuice.Tier.REDUCED:
			BattleJuice.squash(target_sprite, 1.12 + HIT_SQUASH * w, 0.88 - HIT_SQUASH * 0.75 * w)
			if BattleJuice.flag("hit_sparks"):
				var sparks: int = int(lerpf(HIT_SPARKS.x, HIT_SPARKS.y, w)) if jt == BattleJuice.Tier.FULL else 6
				if _flashes_suppressed():
					sparks = mini(sparks, 12)
				BattleJuice.spawn_burst(_figure_anchor(target_sprite), Vector2(kb_dir, -0.35), sparks, Color(1.0, 0.9, 0.55), lerpf(250.0, 420.0, w))
			BattleJuice.punch_zoom(_stable_sprite_anchor(target_sprite), lerpf(HIT_ZOOM.x, HIT_ZOOM.y, w) if jt == BattleJuice.Tier.FULL else HIT_ZOOM.x, 0.12 + 0.10 * w)
		## The shake (and the pad's rumble) belong to hits that MATTER: nothing under HIT_TRAUMA_FROM, so a
		## chip hit is as quiet as it was. The camera rig honours the Screen Shake setting, BattleJuice the rumble one.
		if jt == BattleJuice.Tier.FULL and w >= HIT_TRAUMA_FROM:
			BattleJuice.add_trauma(hit_trauma(w), Vector2(kb_dir, -0.3))
		_play_class_attack_fx(by, target_sprite, w, kb_dir, jt)


## ---- A CLASS'S OWN ATTACK STYLE (data/attack_fx_profiles.json, AttackFxProfiles): a hero's PLAIN attack draws its
## class signature on top of the weapon spark — the Fighter's held heavy arc, the Rogue's crossing streaks, the Mage's
## glyph at the staff's point, the Cleric's radiant ring, the Bard's ripple and notes — with the class's burst, shake
## and afterimages. OVERLAY ONLY: it adds nodes under the effects layer, flashes through the shader parameter, and
## never touches an actor's texture or frames. It holds no timer the turn waits on and changes no damage: hit-stop,
## the stage hold and the lunge stay exactly the hit's own (BattleScene's HIT_* ranges). Off with FX: Class Attack Style,
## and at the OFF tier (4x+, turbo, the console). Abilities keep their own pictures (_current_ability_id) for now.
func _class_attack_profile(by: Combatant, jt: int) -> Dictionary:
	if jt == BattleJuice.Tier.OFF or str(_current_ability_id) != "" or not BattleJuice.flag("class_attack_fx"):
		return {}
	var job_id: String = AttackFxProfiles.job_id_of(by)
	if job_id == "":
		return {}
	return AttackFxProfiles.profile_for(job_id)


func _class_flash_hold(by: Combatant, jt: int) -> float:
	var profile: Dictionary = _class_attack_profile(by, jt)
	if profile.is_empty() or jt > BattleJuice.Tier.REDUCED:
		return 0.0
	return AttackFxProfiles.flash_hold(profile, _flashes_suppressed())


func _play_class_attack_fx(by: Combatant, target_sprite: Node2D, w: float, kb_dir: float, jt: int) -> Node2D:
	var profile: Dictionary = _class_attack_profile(by, jt)
	if profile.is_empty() or not is_instance_valid(target_sprite):
		return null
	var reduced: bool = _flashes_suppressed()
	## Offset toward the ATTACKER (against the knock): the Mage's glyph sits at the staff's point, between the two.
	var at: Vector2 = _figure_anchor(target_sprite) + Vector2(-kb_dir * float(profile.get("offset_x", 0.0)), 0.0)
	var host: Node = self
	if EffectSystem and "_effects_container" in EffectSystem and is_instance_valid(EffectSystem._effects_container):
		host = EffectSystem._effects_container
	var node: Node2D = AttackSignatureFx.play(host, profile, at, kb_dir, w, reduced, jt == BattleJuice.Tier.MINIMAL)
	var color: Color = AttackFxProfiles.color_of(profile, "color")
	var burst: int = AttackFxProfiles.burst_count(profile, jt, reduced)
	if burst > 0 and BattleJuice.flag("hit_sparks"):
		BattleJuice.spawn_burst(at, Vector2(kb_dir, -0.6), burst, color, float(profile.get("burst_speed", 220.0)))
	var shake: float = AttackFxProfiles.shake_amount(profile, w, jt, AttackFxProfiles.shake_allowed(), HIT_TRAUMA_FROM)
	if shake > 0.0:
		BattleJuice.add_trauma(shake, Vector2(kb_dir, -0.3))
	var tint: float = AttackFxProfiles.screen_tint(profile, jt, reduced)
	if tint > 0.0:
		_spawn_screen_flash(Color(color.r, color.g, color.b, tint), 0.18)
	var ghosts: int = int(profile.get("afterimages", 0))
	if ghosts > 0 and jt <= BattleJuice.Tier.REDUCED and BattleJuice.flag("afterimages"):
		var attacker_sprite: Node2D = _get_combatant_sprite(by)
		if attacker_sprite is AnimatedSprite2D:
			for gi in ghosts:
				get_tree().create_timer(0.03 * float(gi)).timeout.connect(_spawn_lunge_ghost.bind(attacker_sprite))
	return node


func _delayed_play_victory(animator) -> void:
	if is_instance_valid(animator):
		animator.play_victory()


func _snap_party_sprites_home() -> void:
	"""Force all party sprites to their stored home positions — safety net after group attacks"""
	for i in range(party_sprite_nodes.size()):
		var sprite = party_sprite_nodes[i]
		if not is_instance_valid(sprite):
			continue
		if sprite.has_meta("home_position"):
			var home = sprite.get_meta("home_position")
			# Only snap if significantly displaced (>20px from home)
			if sprite.position.distance_to(home) > 20:
				var tween = create_tween()
				tween.tween_property(sprite, "position", home, 0.15).set_trans(Tween.TRANS_CUBIC)


## Item 19: round-start universal sprite snap. Extends the existing
## group-attack safety net to run on EVERY round_started so a stray
## displaced sprite from an interrupted single-attacker return-home
## tween (user report: Bard "stuck for a turn next to the monsters
## on the left") gets caught at the top of the next round instead of
## rendering wrong for a full turn. Covers party AND enemies since
## monsters can also step out and get interrupted.
func _on_round_started_snap_home(_round_num: int) -> void:
	SoundManager.audio_liveness_check()
	_snap_party_sprites_home()
	for i in range(party_sprite_nodes.size()):
		_reset_presentation_state(party_sprite_nodes[i])
		# Re-resolve the REST anim each round — covers deaths/revives with no hit animation
		# (poison ticks, item revives), where nothing else would move the sprite off idle.
		if i < party_animators.size() and is_instance_valid(party_animators[i]) \
				and not party_animators[i].is_playing:
			party_animators[i].set_idle()
	for i in range(enemy_sprite_nodes.size()):
		var sprite = enemy_sprite_nodes[i]
		if not is_instance_valid(sprite) or sprite.get_meta("dying", false):
			continue
		_reset_presentation_state(sprite)
		if sprite.has_meta("home_position"):
			var home = sprite.get_meta("home_position")
			if sprite.position.distance_to(home) > 20:
				var tween = create_tween()
				tween.tween_property(sprite, "position", home, 0.15).set_trans(Tween.TRANS_CUBIC)


## Fade a dying enemy's name label out with its figure. Its own tween when the caller has none, so a
## test (and any later caller) gets the same fade the death path runs.
func _fade_dying_name(sprite: Node2D, tween: Tween = null) -> void:
	## The PLATE goes with the name: it is a sibling node, so a dark box would otherwise hang over the
	## empty floor (and over the victory cards) exactly as the bare name did.
	var dying: Array[Node] = []
	for child_name in ["NameLabel", "NamePlate"]:
		var n := sprite.get_node_or_null(child_name)
		if n != null:
			dying.append(n)
	if dying.is_empty():
		return
	var t: Tween = tween if tween != null else sprite.create_tween()
	for n in dying:
		if tween != null or n != dying[0]:
			t.parallel()
		t.tween_property(n, "modulate:a", 0.0, 0.4)


## Round-boundary presentation reset — every juice tween (squash/hitstop/flash/dissolve) is interruptible, so restore the canonical state each round
func _reset_presentation_state(sprite: Node2D) -> void:
	if not is_instance_valid(sprite):
		return
	if sprite.has_meta("base_scale"):
		sprite.scale = sprite.get_meta("base_scale")
	if sprite is AnimatedSprite2D:
		sprite.speed_scale = 1.0
	if sprite.material is ShaderMaterial:
		sprite.material.set_shader_parameter("flash_amount", 0.0)
		sprite.material.set_shader_parameter("dissolve_amount", 0.0)
	## Symmetric with the dissolve above: a death faded the name label itself (the shader cannot), so the
	## canonical restore puts it back. Dying sprites never reach here — the caller skips them.
	for child_name in ["NameLabel", "NamePlate"]:
		var n := sprite.get_node_or_null(child_name)
		if n != null:
			n.modulate.a = 1.0


func _try_play_formation_sfx(formation_key: String) -> bool:
	"""Try to play a formation-specific SFX. Returns true if found in manifest."""
	if SoundManager._sfx_manifest.has(formation_key):
		SoundManager.play_battle(formation_key)
		return true
	return false


## Accessibility (photosensitivity): the "Reduce Flashes" setting suppresses the
## full-screen battle flashes. Static so the gate is unit-testable without a scene.
static func _flashes_suppressed() -> bool:
	return GameState.reduce_flashes if ("reduce_flashes" in GameState) else false


func _spawn_screen_flash(color: Color, fade_duration: float, delay: float = 0.0) -> void:
	"""Spawn a full-screen color flash that fades out"""
	if _flashes_suppressed():
		return
	var flash = ColorRect.new()
	flash.color = color
	flash.anchors_preset = Control.PRESET_FULL_RECT
	flash.z_index = 50
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	var t = create_tween()
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_property(flash, "modulate:a", 0.0, fade_duration)
	t.tween_callback(flash.queue_free)


func _animate_melee_attack(attacker_sprite: Node2D, target_sprite: Node2D, attacker_anim: BattleAnimatorClass, target_anim: BattleAnimatorClass, lead_in: float = 0.0, ability_anim: String = "", land_on_impact: bool = false) -> void:
	"""Animate attacker moving to target, attacking, then returning"""
	# Store home position as metadata to ensure we can always return
	if not attacker_sprite.has_meta("home_position"):
		attacker_sprite.set_meta("home_position", attacker_sprite.position)
	var home_pos = attacker_sprite.get_meta("home_position")
	## The target's HOME, never its transient tween position (2026-07-14 playtest): melee_stand_point reads it.

	# Kill any existing tween on this sprite to prevent conflicts
	if attacker_sprite.has_meta("attack_tween"):
		var old_tween = attacker_sprite.get_meta("attack_tween")
		if old_tween and old_tween.is_valid():
			old_tween.kill()

	# Calculate attack position (close to target but not overlapping). msg 2634 Fable-pass: the 40-pixel hardcode overshoots into wide artist monsters (e.g. 256-frame goblin @ scale 1.0 → half-width 128px → attacker stops 88px INSIDE the goblin) and undershoots against thin procedurals — the contact-frame reads misaligned. Compute the gap from both sprites' visible half-widths + a small mercy margin. (Composite resolution: cowir-battle's tested gap math won over cowir-main's parallel 0.35-overlap draft; hitstop/nonlinear timing below is cowir-main's.)
	## Beside the target, on the target's own row: the stop used to lie on the frame-to-frame diagonal, short of a target in another row.
	var attack_pos: Vector2 = melee_stand_point(attacker_sprite, target_sprite)
	var direction = (attack_pos - home_pos).normalized()

	# Create movement tween — Fable pass (struktured: "timing and emphasis... should be nonlinear — the attack slows down slightly during impact"). Shape: ACCELERATING approach → HITSTOP at contact → eased settle home.
	## On the attacker, not the scene: the scene outlives a grind restart that frees this sprite, and a
	## scene-owned tween then ran its contact callback with freed captures ("Lambda capture ... was freed").
	var tween = attacker_sprite.create_tween()
	attacker_sprite.set_meta("attack_tween", tween)
	## The swing as it will be played: paced into swing_budget() by the animator, so every frame is drawn.
	## At spotlight speeds the attacker HOLDS at the target for the swing's length, and a sheet with an authored
	## impact frame lands its hit (fx, number, sound, death) on that frame. Turbo, console and 4x+ keep .790's
	## timeline exactly: a 0.22 s hold and the hit at contact.
	var spotlight: bool = _spotlight_pace()
	var attacker: Combatant = _combatant_of_sprite(attacker_sprite)
	var action: int = _action_serial  # this lunge's own action, captured for its contact
	var swing_len: float = 0.0
	var impact_at: float = 0.0
	if attacker_anim and is_instance_valid(attacker_anim):
		var swing_name: String = attacker_anim.swing_anim_name(ability_anim)
		swing_len = attacker_anim.played_length(swing_name)
		## Only a plain single attack holds its hit for the impact frame: a cascade or a multi-target ability
		## resolves several hits at once on the one damage buffer.
		if spotlight and land_on_impact:
			impact_at = attacker_anim.impact_time(swing_name)
	var hold: float = strike_hold(swing_len, spotlight)
	impact_at = minf(impact_at, hold)
	var approach: float = 0.12 + (0.05 if _tier() == BattleJuice.Tier.FULL and BattleJuice.flag("anticipation") else 0.0)
	_last_lunge_length = lead_in + approach + hold + 0.18
	_last_contact_in = lead_in + approach  # seconds until this lunge makes contact: an overlay times itself from it
	## A plain single attack at spotlight pace holds its number, sound and death until the hit LANDS (contact,
	## or the impact frame). Unheld, a kill's death fx began at the action's start and had finished before the
	## attacker arrived.
	var held_hit: int = 0
	if spotlight and land_on_impact:
		held_hit = _hold_melee_damage(lead_in + approach + impact_at)
		if attacker_anim and is_instance_valid(attacker_anim):
			_melee_second_beat = minf(attacker_anim.second_impact_time(attacker_anim.swing_anim_name(ability_anim)), hold) - impact_at
	## The stagger, as an interval on the tween rather than an await in the caller's loop —
	## CLAUDE.md: "`await` in a loop SERIALIZES what should be simultaneous", and the same trap
	## inverted would turn a 5-member cascade into 5 sequential full lunges.
	if lead_in > 0.0:
		tween.tween_interval(lead_in)

	# Play lunge/dash windup animation in parallel with the position tween below.
	# Falls back gracefully: if no 'lunge' animation exists in SpriteFrames,
	# play_animation invokes on_complete synchronously (commit 0a02aed) and the
	# attack chain continues unchanged. We probe directly for the animation to
	# avoid even firing the warning push when sprites lack lunge frames.
	if attacker_anim and is_instance_valid(attacker_anim):
		var attacker_animated_sprite: AnimatedSprite2D = attacker_anim.sprite
		if attacker_animated_sprite \
				and attacker_animated_sprite.sprite_frames \
				and attacker_animated_sprite.sprite_frames.has_animation("lunge"):
			attacker_anim.play_lunge()

	# Approach: accelerate INTO contact (EASE_IN) — committed weight, not a drift.
	# PROTOTYPE (cowir-main msg 2929, cowir-sfx e33cb0d3): windup fills this 0.12s approach, which plays silent today. Asset is built to exactly 0.12s so it resolves AT contact rather than bleeding past it. play_battle is manifest-guarded — clean no-op until their branch folds. THROWAWAY: exists so struktured judges the anticipation in motion instead of judging an .ogg; delete this line and the asset if he rules no.
	# Anticipation (FULL tier): brief pull-back so the lunge has a windup, ghost trail during the dash
	if _tier() == BattleJuice.Tier.FULL:
		if BattleJuice.flag("anticipation"):
			tween.tween_property(attacker_sprite, "position", home_pos - direction * 6.0, 0.05)
		if BattleJuice.flag("afterimages"):
			for gi in range(3):
				get_tree().create_timer(0.07 + 0.03 * gi).timeout.connect(_spawn_lunge_ghost.bind(attacker_sprite))
	tween.tween_callback(func() -> void: SoundManager.play_battle("windup_swing_med"))
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_IN)
	tween.tween_property(attacker_sprite, "position", attack_pos, 0.12)

	# Contact: attack anim + HITSTOP — hit fx + damage land AT this moment (was a fixed 0.1s later timer).
	tween.tween_callback(func():
		if not is_instance_valid(self):
			return
		if attacker_anim and is_instance_valid(attacker_anim):
			## A bespoke physical ability swings its OWN art here; everything else keeps the generic attack.
			if ability_anim != "" and attacker_anim.has_named_animation(ability_anim):
				attacker_anim.play_named_animation(ability_anim)
			else:
				attacker_anim.play_attack()
		if impact_at > 0.0:
			return
		_hitstop_seconds = hitstop_for(_land_hit_weight(target_sprite, attacker, action))
		_apply_hitstop(attacker_sprite, target_sprite)
		_delayed_play_hit_fx(target_anim, target_sprite)
		_land_melee_damage(held_hit)
	)
	## An authored impact frame: the swing winds up first, and the hit lands when the art does.
	if impact_at > 0.0:
		tween.tween_interval(impact_at)
		tween.tween_callback(func():
			if not is_instance_valid(self):
				return
			_hitstop_seconds = hitstop_for(_land_hit_weight(target_sprite, attacker, action))
			_apply_hitstop(attacker_sprite, target_sprite)
			_delayed_play_hit_fx(target_anim, target_sprite)
			_land_melee_damage(held_hit)
		)

	# Hold at strike (0.3→0.22 — the hitstop supplies the emphasis the dead air used to fake), or the swing's
	# own length at spotlight speeds.
	tween.tween_interval(hold - impact_at)

	# Settle home: decelerating ease-out (use stored home, not where we started this attack).
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(attacker_sprite, "position", home_pos, 0.18)


## ---- THE HIT'S WEIGHT: one number per hit, and the ranges everything scales from. Tune by feel HERE. ----
## w = damage ÷ the target's max HP, plus a crit and a weakness bonus, capped at 1; a KILL is always 1.
## Each range is [a chip hit (w 0, exactly .790's hit), the heaviest hit (w 1)].
const HIT_CRIT_BONUS := 0.25
const HIT_WEAKNESS_BONUS := 0.30         # per +1.0 of elemental modifier (a x1.5 weakness adds 0.15)
const HIT_HITSTOP := Vector2(0.07, 0.18)  # seconds both sprites freeze
const HIT_KILL_HITSTOP := 0.28           # the killing blow's own beat, before the death takes the sprite
const HIT_KNOCKBACK := Vector2(6.0, 24.0) # px
const HIT_SQUASH := 0.22                 # added to the target's squash at w 1
const HIT_SPARKS := Vector2(12.0, 44.0)   # particles in the burst (FULL tier)
const HIT_SPARK_REDUCED_MAX := 0.25   # the weapon spark's weight cap under Reduce Flashes
const HIT_ZOOM := Vector2(0.02, 0.04)     # camera punch; BattleCameraRig.ZOOM_CEILING caps it at 0.04 while the UI shares the canvas
const HIT_TRAUMA_FROM := 0.10            # no shake or rumble below this weight
const HIT_TRAUMA := Vector2(0.10, 0.65)   # camera trauma from HIT_TRAUMA_FROM up to w 1
const HIT_WEIGHT_TTL_MSEC := 1500


static func hit_weight(amount: int, max_hp: int, is_crit: bool = false, elemental_mod: float = 1.0, kill: bool = false) -> float:
	if kill:
		return 1.0
	var w: float = clampf(float(amount) / maxf(1.0, float(max_hp)), 0.0, 1.0)
	if is_crit:
		w += HIT_CRIT_BONUS
	if elemental_mod > 1.0:
		w += HIT_WEAKNESS_BONUS * (elemental_mod - 1.0)
	return clampf(w, 0.0, 1.0)


## The spark an attacker's hit draws: its weapon type, or a monster row's optional `hit_spark`; EffectSystem
## falls back to the claw for bare hands and anything unnamed.
func hit_spark_for(attacker: Combatant) -> String:
	if attacker == null or not is_instance_valid(attacker):
		return ""
	if attacker.has_meta("monster_type") and _enemy_spawner != null:  # _load_monsters_data reads through the spawner
		var row = _load_monsters_data().get(str(attacker.get_meta("monster_type", "")), {})
		return str(row.get("hit_spark", "")) if row is Dictionary else ""
	return _weapon_type_for(attacker)


## What a hit DRAWS at contact: "overlay" when the acting ability has its own melee overlay (it owns the cut, so
## no weapon spark is drawn under it), "family" when a plain attack's `hit_spark` names a family sequence that
## exists (a wolf bites, a golem slams), else "spark": the code-drawn weapon shape, the claw for anything unnamed.
const HIT_FAMILY_PREFIX := "family_"
static func hit_mark(ability_id: String, spark: String) -> String:
	if ability_id != "":
		var ability: Dictionary = JobSystem.get_ability(ability_id)
		if melee_overlay(ability, "melee") != "" or melee_overlay(ability, "melee_each") != "":
			return "overlay"
		return "spark"
	if spark != "" and not FractalFX.load_sequence(HIT_FAMILY_PREFIX + spark).is_empty():
		return "family"
	return "spark"


## A weapon that carries an element tints its spark with that element's weakness colour, toned toward white.
func _hit_spark_tint(attacker: Combatant) -> Color:
	var element: String = _weapon_element_for(attacker) if attacker != null and is_instance_valid(attacker) and not attacker.has_meta("monster_type") else ""
	if element == "" or not WEAKNESS_ELEMENT_COLORS.has(element):
		return Color.WHITE
	var c: Color = WEAKNESS_ELEMENT_COLORS[element]
	var peak: float = maxf(c.r, maxf(c.g, c.b))
	return Color(c.r / peak, c.g / peak, c.b / peak).lerp(Color.WHITE, 0.25)


static func hit_trauma(w: float) -> float:
	if w < HIT_TRAUMA_FROM:
		return 0.0
	return lerpf(HIT_TRAUMA.x, HIT_TRAUMA.y, inverse_lerp(HIT_TRAUMA_FROM, 1.0, w))


static func hitstop_for(hit: Dictionary) -> float:
	if bool(hit.get("kill", false)):
		return HIT_KILL_HITSTOP
	return lerpf(HIT_HITSTOP.x, HIT_HITSTOP.y, clampf(float(hit.get("w", 0.0)), 0.0, 1.0))


## damage_dealt fires when the hit RESOLVES (the action's start); the swing lands later. The weight waits on
## the target's sprite, signed by the ATTACKER whose action dealt it, and only that attacker's contact spends
## it: a cast's 60% or a poison tick must never land on the next rogue's chip (cowir-battle 23777). The
## heaviest hit of one action wins; another attacker's note replaces it; it goes stale as a backstop.
func _note_hit_weight(target: Combatant, amount: int, is_crit: bool, _element: String = "", elemental_mod: float = 1.0) -> void:
	if target == null or not is_instance_valid(target) or amount <= 0:
		return
	var by: Combatant = _last_acting_combatant
	if by == null or not is_instance_valid(by):
		return
	var sprite: Node2D = _get_combatant_sprite(target)
	if sprite == null or not is_instance_valid(sprite):
		return
	var kill: bool = not target.is_alive or target.current_hp <= 0
	var w: float = hit_weight(amount, target.max_hp, is_crit, elemental_mod, kill)
	var waiting: Dictionary = _peek_hit_weight(sprite, by, _action_serial)
	var hit := {"w": maxf(w, float(waiting["w"])), "kill": kill or bool(waiting["kill"]), "crit": is_crit or bool(waiting.get("crit", false)), "at": Time.get_ticks_msec(), "by": by.get_instance_id(), "act": _action_serial}
	sprite.set_meta("hit_weight", hit)
	## A heavy stop pauses the lunge, so the stage is held that much longer for a held single attack: the next
	## actor must not start while this one is frozen at its target. Only where a hold was set (spotlight pace).
	var extra: float = hitstop_for(hit) - HIT_HITSTOP.x
	if _melee_hold_live and BattleManager.presentation_hold > 0.0 and extra > _melee_hold_extra:
		BattleManager.presentation_hold += extra - _melee_hold_extra
		_melee_hold_extra = extra


## `action` = the serial of the action whose lunge is landing: the same attacker's EARLIER action (a Fira
## before a swing in one Advance) must not lend this swing its weight.
func _peek_hit_weight(sprite: Node2D, attacker: Combatant, action: int) -> Dictionary:
	if sprite != null and is_instance_valid(sprite) and sprite.has_meta("hit_weight") and attacker != null and is_instance_valid(attacker):
		var noted: Dictionary = sprite.get_meta("hit_weight")
		var fresh: bool = Time.get_ticks_msec() - int(noted.get("at", 0)) <= HIT_WEIGHT_TTL_MSEC * maxf(1.0, 1.0 / maxf(Engine.time_scale, 0.01))
		if fresh and int(noted.get("by", 0)) == attacker.get_instance_id() and int(noted.get("act", -1)) == action:
			return noted
	return {"w": 0.0, "kill": false}


## Who a landing hit belongs to: the attacker its lunge named, else the fallback (a counter sets the cache itself).
static func hit_attacker(hit: Dictionary, fallback: Combatant) -> Combatant:
	var named: Object = instance_from_id(int(hit.get("by", 0))) if int(hit.get("by", 0)) != 0 else null
	return named as Combatant if named != null and is_instance_valid(named) and named is Combatant else fallback


## The contact: spend the weight this attacker's action left on the target, and leave it where
## _delayed_play_hit_fx reads it. No weight (a miss, another attacker's note) = a chip hit, .790's recipe.
func _land_hit_weight(target_sprite: Node2D, attacker: Combatant, action: int) -> Dictionary:
	var hit: Dictionary = _peek_hit_weight(target_sprite, attacker, action).duplicate()
	## The lunge knows who swung; the acting-combatant cache is cleared before contact (action_executed fires at the action's start).
	if attacker != null and is_instance_valid(attacker):
		hit["by"] = attacker.get_instance_id()
	if target_sprite != null and is_instance_valid(target_sprite):
		if float(hit["w"]) > 0.0:
			target_sprite.remove_meta("hit_weight")
		target_sprite.set_meta("hit_landing", hit)
	return hit


## ---- A MONSTER COUNTER'S OWN BEAT (Royal Spite): its numbers are lifted out of the attacker's swing and land on a pose -> impact after it. ----
const COUNTER_GAP := 0.2      # game s between the attacker's contact and the counter's pose
const COUNTER_WINDUP := 0.3   # game s from the counter's pose to its impact, when its art authors no impact frame
const COUNTER_WINDUP_MAX := 0.5  # an authored impact frame later than this is cut to it
const COUNTER_SETTLE := 0.35  # game s the stage stays held after the impact's freeze
var _counter_mark: int = -1
var _counter_opened: bool = false


## Game seconds from the counter's resolve to its pose: after the attacker's own swing lands, if one is still in flight.
static func counter_lead(swing_in_flight: bool, contact_in: float) -> float:
	return (maxf(contact_in, 0.0) if swing_in_flight else 0.0) + COUNTER_GAP


## The pose's length: the art's authored impact frame when it has one, else COUNTER_WINDUP; never past COUNTER_WINDUP_MAX.
static func counter_windup(authored_impact: float) -> float:
	return minf(authored_impact, COUNTER_WINDUP_MAX) if authored_impact > 0.0 else COUNTER_WINDUP


## Battle seconds a counter holds the stage. It was 1.33 for every counter at every speed: a stance with no hit stopped a 4x fight
## for 1.4 s between actions 70 ms apart (struktured on the TV). Only a counter that strikes holds for a killing freeze.
static func counter_hold(lead: float, strikes: bool, brisk: bool) -> float:
	var windup: float = COUNTER_WINDUP if brisk else COUNTER_WINDUP_MAX
	if not strikes:
		return lead + windup + 0.1
	return lead + windup + HIT_KILL_HITSTOP + (0.1 if brisk else COUNTER_SETTLE)


## The counter's impact: its numbers' own weight, floored by the ability's authored `impact_weight`.
static func counter_impact(ability: Dictionary, entries: Array, target: Combatant) -> Dictionary:
	var w: float = 0.0
	for args in entries:
		if args is Array and (args as Array).size() >= 3 and target != null and is_instance_valid(target) and args[0] == target:
			w = maxf(w, hit_weight(int(args[1]), target.max_hp, bool(args[2])))
	if not entries.is_empty():
		w = maxf(w, clampf(float(ability.get("impact_weight", 0.0)), 0.0, 1.0))
	var kill: bool = target != null and is_instance_valid(target) and not target.is_alive
	return {"w": w, "kill": kill}


func _on_monster_counter_started(_monster: Combatant, _target: Combatant, _ability_id: String) -> void:
	_counter_mark = -1
	_counter_opened = false
	if _tier() == BattleJuice.Tier.OFF:
		return
	if _full_render_dmg_buffer == null:
		_full_render_dmg_buffer = []
		_counter_opened = true
	_counter_mark = (_full_render_dmg_buffer as Array).size()


func _on_monster_counter_finished(monster: Combatant, target: Combatant, ability_id: String) -> void:
	if _counter_mark < 0:
		return
	var entries: Array = _lift_counter_entries()
	var lead: float = counter_lead(_melee_hold_live, _last_contact_in)
	var brisk: bool = not _spotlight_pace()
	BattleManager.presentation_hold = maxf(BattleManager.presentation_hold, counter_hold(lead, not entries.is_empty(), brisk))
	_play_counter_beat(monster, target, ability_id, entries, lead)


## The counter's numbers, taken out of the buffer; whatever the attacker's swing holds stays held for its own contact.
func _lift_counter_entries() -> Array:
	var buf: Array = _full_render_dmg_buffer if _full_render_dmg_buffer is Array else []
	var entries: Array = buf.slice(maxi(_counter_mark, 0))
	_full_render_dmg_buffer = null if _counter_opened else buf.slice(0, maxi(_counter_mark, 0))
	_counter_mark = -1
	_counter_opened = false
	return entries


func _play_counter_beat(monster: Combatant, target: Combatant, ability_id: String, entries: Array, lead: float) -> void:
	await get_tree().create_timer(lead).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var ability: Dictionary = JobSystem.get_ability(ability_id) if JobSystem else {}
	var m_sprite: Node2D = _get_combatant_sprite(monster) if is_instance_valid(monster) else null
	var m_anim: BattleAnimatorClass = _get_combatant_animator(monster) if is_instance_valid(monster) else null
	var windup: float = COUNTER_WINDUP
	if m_anim != null:
		var named: String = _ability_sheet_anim(ability, m_anim)
		if named != "":
			m_anim.play_named_animation(named)
			windup = counter_windup(m_anim.impact_time(named))
			if not _spotlight_pace():
				windup = minf(windup, COUNTER_WINDUP)
		else:
			m_anim.play_attack()
	if m_sprite != null and is_instance_valid(m_sprite):
		BattleJuice.flash_sprite(m_sprite, Color(1.6, 0.35, 0.3), 0.0, windup)
	await get_tree().create_timer(windup).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var t_sprite: Node2D = _get_combatant_sprite(target) if is_instance_valid(target) else null
	var t_anim: BattleAnimatorClass = _get_combatant_animator(target) if is_instance_valid(target) else null
	var hit: Dictionary = counter_impact(ability, entries, target)
	if not entries.is_empty():
		SoundManager.play_ability(ability_id)
		if t_sprite != null and is_instance_valid(t_sprite):
			t_sprite.set_meta("hit_landing", hit)
		_hitstop_seconds = hitstop_for(hit)
		_apply_hitstop(m_sprite, t_sprite)
	var prev_acting: Combatant = _last_acting_combatant
	_last_acting_combatant = monster if is_instance_valid(monster) else null
	if not entries.is_empty():
		_delayed_play_hit_fx(t_anim, t_sprite)
	for args in entries:
		_on_damage_dealt(args[0], args[1], args[2], args[3], args[4])
	_last_acting_combatant = prev_acting


## What a one-shot pose (a swing, a cast) may take before the next beat, in game seconds. Sheets longer than
## this play FASTER, so all their frames are drawn: at spotlight speeds a 13-frame boss swing takes 0.75 s, not
## 1.62, and at 4x+/turbo/console every swing fits the 0.5 s it had in .790 before the idle snap cut it.
const SWING_CAP := 0.75
const SWING_WINDOW := 0.5
const STRIKE_HOLD := 0.22
## The idle snap waits for a swing in flight, but never longer than this past its 0.7 s.
const SNAP_WAIT_MAX := 2.0
var _last_lunge_length: float = 0.0
var _last_contact_in: float = 0.17
var _melee_hold_token: int = 0
var _melee_hold_live: bool = false
var _melee_hold_extra: float = 0.0
## A two-strike attack (the Rogue): where the held buffer splits, how long after the first beat the rest lands, and its hit sound.
var _melee_cut: int = -1
var _melee_cut_weapon: String = ""
var _melee_second_beat: float = 0.0
var _melee_weapon_override: String = ""
var _hit_weapon_override: String = ""
## Game seconds between two strikes' numbers when the swing has no authored second beat (turbo, console, 4x+, procedural sheets).
const STRIKE_STAGGER := 0.12
var _action_serial: int = 0
var _hitstop_seconds: float = 0.07


## Spotlight speeds (1x-2x, not turbo, not the console): the same gate the per-action stage hold uses.
func _spotlight_pace() -> bool:
	return not turbo_mode and not autogrind_console_mode and _chosen_scale() <= 0.55


## 4x: too quick for a spotlight, still watched. Faster rungs, turbo and the console keep the short base wait.
func _brisk_pace() -> bool:
	return not turbo_mode and not autogrind_console_mode and _chosen_scale() > 0.55 and _chosen_scale() <= 1.0


## The speed the player picked. Engine.time_scale reads 0.1 for the 80 ms after any crit, which made 4x look like a spotlight speed.
func _chosen_scale() -> float:
	return _hitlag_base_scale if _hitlag_depth > 0 else Engine.time_scale


## Battle seconds one 4x action owns: long enough for a lunge to land (~0.17) and its number to show before the next one starts.
## It was 0.075: each lunge killed the last one mid-approach, so an Advance read as four hits at once (struktured on the TV, 2026-12-22).
const BRISK_ACTION_HOLD := 0.3
const BRISK_AFTER_CONTACT := 0.14


static func brisk_hold(contact_in: float) -> float:
	return maxf(BRISK_ACTION_HOLD, contact_in + BRISK_AFTER_CONTACT)


func swing_budget() -> float:
	return SWING_CAP if _spotlight_pace() else SWING_WINDOW


## Seconds the attacker stays at the target: the swing's played length at spotlight speeds, .790's 0.22 otherwise
## (and for a 1-2 frame sheet, whose "swing" is shorter than that).
static func strike_hold(played: float, spotlight: bool) -> float:
	return maxf(STRIKE_HOLD, played) if spotlight else STRIKE_HOLD


## Hold this swing's damage presentation (number, HP bar, hit sound, death) until its impact frame, on the
## buffer Full Render casts already use. Returns a token; a safety timer lands it if the lunge tween dies.
func _hold_melee_damage(lands_in: float, safety: float = 0.25) -> int:
	_flush_full_render_damage()
	_full_render_dmg_buffer = []
	_full_render_dmg_attacker = _last_acting_combatant
	_melee_hold_token += 1
	_melee_hold_live = true
	_melee_hold_extra = 0.0
	_melee_cut = -1
	_melee_cut_weapon = ""
	_melee_second_beat = 0.0
	_melee_weapon_override = ""
	get_tree().create_timer(lands_in + safety).timeout.connect(_land_melee_damage.bind(_melee_hold_token))
	return _melee_hold_token


## A later strike of a basic attack: its number waits for its own beat, split off the held swing or staggered after the first.
func _on_strike_starting(_attacker: Combatant, index: int, _count: int, weapon: String) -> void:
	if index <= 0:
		return
	if _melee_hold_live and _full_render_dmg_buffer != null:
		_melee_cut = (_full_render_dmg_buffer as Array).size()
		_melee_cut_weapon = weapon
		return
	_hold_melee_damage(STRIKE_STAGGER, 0.0)
	_melee_weapon_override = weapon


func _land_melee_damage(token: int) -> void:
	if token != _melee_hold_token or token == 0:
		return
	_melee_hold_token += 1  # spent: the safety timer (or the tween) finds a different token and does nothing
	_melee_hold_live = false
	if _melee_cut >= 0 and _full_render_dmg_buffer is Array and _melee_cut < (_full_render_dmg_buffer as Array).size():
		_land_first_strike_then_hold_rest()
		return
	_hit_weapon_override = _melee_weapon_override
	_flush_full_render_damage()
	_hit_weapon_override = ""
	_melee_weapon_override = ""


## Land the first strike's entries now; the rest (and any death they caused) waits _melee_second_beat for its own beat.
func _land_first_strike_then_hold_rest() -> void:
	var buffered: Array = _full_render_dmg_buffer
	var attacker: Combatant = _full_render_dmg_attacker
	var rest: Array = buffered.slice(_melee_cut)
	var rest_weapon: String = _melee_cut_weapon
	var deaths: Array = _deaths_after_impact
	_deaths_after_impact = []
	_full_render_dmg_buffer = buffered.slice(0, _melee_cut)
	_flush_full_render_damage()
	_full_render_dmg_buffer = rest
	_full_render_dmg_attacker = attacker
	_deaths_after_impact = deaths
	_melee_cut = -1
	_melee_cut_weapon = ""
	_melee_weapon_override = rest_weapon
	_melee_hold_token += 1
	_melee_hold_live = true
	get_tree().create_timer(maxf(_melee_second_beat, STRIKE_STAGGER)).timeout.connect(_land_melee_damage.bind(_melee_hold_token))


## Land a swing's held hit at once, if one is waiting on its impact frame.
func _land_held_hit() -> void:
	if _melee_hold_live:
		_land_melee_damage(_melee_hold_token)


## Fable-pass hitstop: freeze both combatants' anim playback ~70ms at contact. Visual-only (no Engine.time_scale touch — timers/music unaffected); restore is validity-guarded so mid-stop frees are safe.


func _apply_hitstop(attacker_sprite: Node2D, target_sprite: Node2D) -> void:
	## The stop's length is the hit's (see hitstop_for): the caller leaves it in _hitstop_seconds, spent here.
	var duration: float = _hitstop_seconds
	_hitstop_seconds = HIT_HITSTOP.x
	if not BattleJuice.flag("hit_stop"):
		return
	var frozen: Array = []
	for s in [attacker_sprite, target_sprite]:
		if is_instance_valid(s) and s is AnimatedSprite2D:
			(s as AnimatedSprite2D).speed_scale = 0.05
			frozen.append(s)
	if frozen.is_empty():
		return
	## A heavy hit's longer stop holds the attacker's LUNGE too, so the swing and the walk home stay in step.
	var lunge = null
	if is_instance_valid(attacker_sprite) and attacker_sprite.has_meta("attack_tween"):
		lunge = attacker_sprite.get_meta("attack_tween")
	var held_lunge: bool = duration > 0.07 and lunge is Tween and lunge.is_valid() and lunge.is_running()
	if held_lunge:
		lunge.pause()
	## The timer outlives a sprite freed mid-stop, and a freed Object captured by a lambda logs an engine error on call.
	var attacker_ref: WeakRef = weakref(attacker_sprite) if is_instance_valid(attacker_sprite) else null
	get_tree().create_timer(duration).timeout.connect(func():
		for s in frozen:
			if is_instance_valid(s):
				(s as AnimatedSprite2D).speed_scale = 1.0
		## Resume only the sprite's CURRENT lunge: a replaced one may be killed this frame (valid, dead) and play() errors on it.
		if held_lunge and lunge.is_valid():
			var atk: Object = attacker_ref.get_ref() if attacker_ref != null else null
			if atk != null and atk.has_meta("attack_tween") and atk.get_meta("attack_tween") == lunge:
				lunge.play()
			else:
				lunge.kill()
	, CONNECT_ONE_SHOT)


func _spawn_lunge_ghost(src: AnimatedSprite2D) -> void:
	BattleJuice.spawn_ghost(src)


func _apply_hit_knockback(sprite: Node2D, direction: float = 1.0, magnitude: float = 6.0) -> void:
	if not is_instance_valid(sprite):
		return
	var rest: Vector2 = _knockback_rest(sprite)
	var original_x = rest.x
	var original_y = rest.y
	var knockback_x = original_x + (magnitude * direction)
	# Vertical pop reads as weight; x-only knockback reads as a slide
	var pop: float = 4.0 if _tier() <= BattleJuice.Tier.REDUCED else 0.0
	var tween = _knockback_tween(sprite)
	tween.tween_property(sprite, "position:x", knockback_x, 0.05)
	_knock_y_leg(tween, sprite, original_y, pop, 0.0, 1.0, 0.05)
	tween.tween_property(sprite, "position:x", original_x, 0.15).set_ease(Tween.EASE_OUT)
	_knock_y_leg(tween, sprite, original_y, pop, 1.0, 0.0, 0.15)


## Where a knocked sprite comes to rest: its HOME, not wherever the hit found it. A second hit inside the
## first's 0.2 s captured a displaced origin and parked the monster 6-16 px off until it next acted (the
## round-start reset only corrects enemies over 20 px out). A sprite mid-lunge keeps its own position: its
## lunge tween owns the way home.
func _knockback_rest(sprite: Node2D) -> Vector2:
	if sprite.has_meta("attack_tween"):
		var lunge = sprite.get_meta("attack_tween")
		if lunge is Tween and lunge.is_valid():  # valid, not running: a hit-stop pauses the lunge, and a hit landing then sent the attacker home
			return sprite.position
	var home: Vector2 = sprite.get_meta("home_position", sprite.position)
	return home


## The knock-back's y, in step with its x leg. While the knock-back owns the sprite (motion_owns) the idle writer
## leaves y alone, so the pop carries the sway itself: y = where the idle motion is NOW, minus the lift. It leaves
## from the swayed y the hit found and lands on the y the sway resumes at; a fixed home y jumped by up to 3 px at
## both ends, most of a 4 px pop. Runs with no lift too (a tier with no pop): the sway must not freeze for 0.2 s.
## A sprite mid-lunge is the lunge's: its y is lifted from where the hit found it, as before.
func _knock_y_leg(tween: Tween, sprite: Node2D, found_y: float, pop: float, from: float, to: float, seconds: float) -> void:
	if lunge_owns(sprite):
		if pop > 0.0:
			tween.parallel().tween_property(sprite, "position:y", found_y - pop * to, seconds).set_ease(Tween.EASE_OUT)
		return
	tween.parallel().tween_method(_knock_y.bind(sprite, found_y, pop), from, to, seconds).set_ease(Tween.EASE_OUT)


func _knock_y(lift: float, sprite: Node2D, found_y: float, pop: float) -> void:
	if is_instance_valid(sprite):
		sprite.position.y = idle_y(sprite, found_y) - pop * lift


## One knockback per sprite, on the sprite: a new hit replaces the old tween (two wrote position at once), and
## the tween dies with a sprite a grind restart frees.
func _knockback_tween(sprite: Node2D) -> Tween:
	if sprite.has_meta("knockback_tween"):
		var old = sprite.get_meta("knockback_tween")
		if old is Tween and old.is_valid():
			old.kill()
	var tween := sprite.create_tween()
	sprite.set_meta("knockback_tween", tween)
	return tween


## Delegate kept for the existing callers and their pins; new consumers call BattleJuice.battle_tier() directly (cowir-main ruling, msg 6501).
func _tier() -> BattleJuice.Tier:
	return BattleJuice.battle_tier()


func _apply_hit_flash(sprite: Node2D, hold: float = 0.0) -> void:
	# Delegates to the shared shader flash (true white; modulate fallback for material-less sprites). `hold` = a class's
	# white-out (AttackFxProfiles.flash_hold): the shader parameter stays up that long, no timer the turn waits on.
	BattleJuice.flash_sprite(sprite, Color.WHITE, hold)


## msg 2787 cycle 16 — weakness-hit visuals. Struktured: "if you hit monsters with weaknesses, they should have very specific palette swaps or reactions or special frames to indicate it hurt more than usual." Cut 1 (engine, no per-sheet art): on elemental_mod > 1.0, over-flash the target in the ELEMENT color (deeper hue + longer settle than white hit flash), and bigger knockback so the hit LANDS. Cut 2 (per-sheet special frames) is a cowir-sprites follow-up if this isn't enough.
const WEAKNESS_ELEMENT_COLORS: Dictionary = {
	"fire": Color(2.5, 0.6, 0.15),
	"ice": Color(0.4, 1.8, 2.6),
	"lightning": Color(2.6, 2.6, 0.5),
	"dark": Color(1.4, 0.4, 2.0),
	"holy": Color(2.6, 2.4, 1.6),
	"physical": Color(1.9, 1.5, 1.0),
	"wind": Color(1.2, 2.2, 1.2),
	"earth": Color(1.7, 1.3, 0.7),
	"water": Color(0.6, 1.2, 2.4),
	"poison": Color(1.2, 2.0, 0.7),
	"arcane": Color(2.2, 1.4, 2.4),
}


func _apply_weakness_hit_visuals(sprite: Node2D, element: String, elemental_mod: float) -> void:
	# Precondition: caller checked elemental_mod > 1.0 and element != "".
	if not is_instance_valid(sprite):
		return
	# Deeper color intensity scales with modifier: 1.5x weakness → base color, 2.0x → +30% intensity. Capped so a runaway multiplier doesn't oversaturate. Alpha=1.0 kept — modulate values >1.0 already produce the HDR-like flash pop.
	var base_color: Color = WEAKNESS_ELEMENT_COLORS.get(element, Color(2.6, 2.6, 2.6))
	var boost: float = clampf((elemental_mod - 1.0) * 0.6, 0.0, 0.4)
	var flash_color: Color = Color(base_color.r * (1.0 + boost), base_color.g * (1.0 + boost), base_color.b * (1.0 + boost), 1.0)
	sprite.modulate = flash_color
	var tween = _flash_tween(sprite)  # on the sprite: it dies with a monster a grind restart frees
	# Longer settle than the 0.12s white hit flash — reads as "it HURT". Two-phase: hold the color briefly, then ease back so the settle isn't a hard cut.
	tween.tween_interval(0.08)
	tween.tween_property(sprite, "modulate", rest_modulate(sprite), 0.28).set_ease(Tween.EASE_OUT)


func _apply_weakness_hit_knockback(sprite: Node2D, direction: float = 1.0, elemental_mod: float = 1.0) -> void:
	# Precondition: caller checked elemental_mod > 1.0.
	if not is_instance_valid(sprite):
		return
	# Regular knockback is 6.0 px. Weakness escalates to 12-16 depending on the mod (1.5x → 12, 2.0x → 16). Capped so an omega-weakness (uncommon but authored elsewhere) doesn't rocket the sprite off-screen.
	var kb_magnitude: float = clampf(6.0 + 12.0 * (elemental_mod - 1.0), 6.0, 16.0)
	var rest: Vector2 = _knockback_rest(sprite)
	var original_x = rest.x
	var original_y = rest.y
	var knockback_x = original_x + (kb_magnitude * direction)
	var pop: float = 7.0 if _tier() <= BattleJuice.Tier.REDUCED else 0.0
	var tween = _knockback_tween(sprite)
	tween.tween_property(sprite, "position:x", knockback_x, 0.08).set_ease(Tween.EASE_OUT)
	_knock_y_leg(tween, sprite, original_y, pop, 0.0, 1.0, 0.08)
	tween.tween_property(sprite, "position:x", original_x, 0.22).set_ease(Tween.EASE_OUT)
	_knock_y_leg(tween, sprite, original_y, pop, 1.0, 0.0, 0.22)


func _get_combatant_sprite(combatant: Combatant) -> Node2D:
	"""Get sprite node for any combatant"""
	if not combatant:
		return null
	# Check party (use BattleManager's array for consistency)
	var party_idx = BattleManager.player_party.find(combatant)
	if party_idx >= 0 and party_idx < party_sprite_nodes.size():
		return party_sprite_nodes[party_idx]
	# Check enemies
	var enemy_idx = BattleManager.enemy_party.find(combatant)
	if enemy_idx >= 0 and enemy_idx < enemy_sprite_nodes.size():
		return enemy_sprite_nodes[enemy_idx]
	return null


## Stable rest anchor for effect/popup spawn positions — same class of fix as v3.33.158/167/170 (msg 2569 #1). Prefers _party_base_positions / _enemy_base_positions (idle rest, stamped at sprite spawn) when the sprite is in one of the tracked arrays; falls back to live global_position for orphan sprites or pre-append states. Fixes the "hit effect drags with target during mid-tween" class the same way BattleResultsDisplay._get_combatant_sprite_position was fixed in v3.33.178.
func _stable_sprite_anchor(sprite: Node2D) -> Vector2:
	if not is_instance_valid(sprite):
		return Vector2.ZERO
	var party_idx: int = party_sprite_nodes.find(sprite)
	if party_idx >= 0 and party_idx < _party_base_positions.size():
		return _party_base_positions[party_idx]
	var enemy_idx: int = enemy_sprite_nodes.find(sprite)
	if enemy_idx >= 0 and enemy_idx < _enemy_base_positions.size():
		return _enemy_base_positions[enemy_idx]
	return sprite.global_position


## Melee contact-gap: the lunge stops where the attacker's FIGURE reaches the target's FIGURE, plus a small
## mercy margin. Falls back to the pre-fix 40 constant when a frame is unreadable, so procedural sprites
## without idle frames don't regress.
##
## ⛔ It summed FRAME half-widths, which is padding, not the character — and its own docstring said "visible
## edge". Measured live against the shipped goblin (256 frame at 2.5x: 160 px half-width, figure edge 32 px
## from its origin) every attacker halted 209-221 px short of contact; the Fighter covered 179 px of the
## 392 it was told to (cowir-adhoc 11472). The 2026-07 fix cured the opposite error, stopping 88 px INSIDE
## the goblin, by swapping a 40 px constant for frame halves — the right direction, off by the padding.
const MELEE_CONTACT_MERCY_PX: float = 12.0
const MELEE_CONTACT_FALLBACK_PX: float = 40.0

static func _melee_contact_gap(attacker_sprite: Node2D, target_sprite: Node2D) -> float:
	## Each sprite is measured on the side that FACES the other: a figure sits off-centre in its frame
	## (the Fighter's sword reaches left), so one symmetric half-width is wrong on one of the two edges.
	var toward: float = signf(_sprite_home(target_sprite).x - _sprite_home(attacker_sprite).x)
	if toward == 0.0:
		toward = 1.0
	var attacker_lead: float = sprite_figure_lead(attacker_sprite, toward)
	var target_lead: float = sprite_figure_lead(target_sprite, -toward)
	if attacker_lead <= 0.0 or target_lead <= 0.0:
		return MELEE_CONTACT_FALLBACK_PX
	return attacker_lead + target_lead + MELEE_CONTACT_MERCY_PX


## Where a melee attacker STANDS to hit its target: its figure's leading edge a mercy short of the target figure's facing
## edge, its feet level with the target's feet. The old stop was `target_home - direction * gap` along the line between
## the two FRAME homes, so an attacker aimed at another row halted up to a figure's width short AND off the target's row,
## toward the middle of the field; since .791 it holds there for the whole swing (struktured 2026-11-12: "attacking
## someone but aims center"). Unreadable frames keep the old point.
static func melee_stand_point(attacker_sprite: Node2D, target_sprite: Node2D) -> Vector2:
	var a_home: Vector2 = _sprite_home(attacker_sprite)
	var t_home: Vector2 = _sprite_home(target_sprite)
	var a_fig := Rect2()
	var t_fig := Rect2()
	if attacker_sprite is AnimatedSprite2D and target_sprite is AnimatedSprite2D:
		a_fig = AdvanceAuraClass.figure_rect_in_sprite(attacker_sprite as AnimatedSprite2D, &"idle")
		t_fig = AdvanceAuraClass.figure_rect_in_sprite(target_sprite as AnimatedSprite2D, &"idle")
	if a_fig.size.x <= 0.0 or t_fig.size.x <= 0.0:
		return t_home - (t_home - a_home).normalized() * _melee_contact_gap(attacker_sprite, target_sprite)
	var toward: float = signf(t_home.x - a_home.x)
	if toward == 0.0:
		toward = 1.0
	var target_edge: float = t_home.x + (t_fig.position.x if toward > 0.0 else t_fig.end.x)
	var own_lead: float = a_fig.end.x if toward > 0.0 else a_fig.position.x
	return Vector2(target_edge - toward * MELEE_CONTACT_MERCY_PX - own_lead, t_home.y + t_fig.end.y - a_fig.end.y)


## Where a sprite comes to rest — the same home_position the lunge itself aims at, so the facing this gap
## is computed for is the facing the tween will travel.
static func _sprite_home(sprite: Node2D) -> Vector2:
	if not is_instance_valid(sprite):
		return Vector2.ZERO
	return sprite.get_meta("home_position", sprite.position)


## Distance from a sprite's origin to its FIGURE's edge on the given side (+1 right, -1 left), in screen px.
## 0.0 when the frame can't be measured — the caller then falls back to the pre-fix constant. The opaque
## bounds come from AdvanceAura, battle's owner for a live frame; there is no second scan.
static func sprite_figure_lead(sprite: Node2D, toward: float) -> float:
	if not is_instance_valid(sprite) or not (sprite is AnimatedSprite2D):
		return 0.0
	## Idle frame 0, the resting silhouette — an attack frame is wider (weapon swing) and the lunge's
	## destination must not shift mid-tween.
	var figure: Rect2 = AdvanceAuraClass.figure_rect_in_sprite(sprite as AnimatedSprite2D, &"idle")
	if figure.size.x <= 0.0:
		return 0.0
	return absf(figure.end.x if toward > 0.0 else figure.position.x)


func _get_combatant_animator(combatant: Combatant) -> BattleAnimatorClass:
	"""Get animator for any combatant (party or enemy)"""
	# Check party
	var party_idx = BattleManager.player_party.find(combatant)
	if party_idx >= 0 and party_idx < party_animators.size():
		return party_animators[party_idx]
	# Check enemies (use BattleManager's array for consistency)
	var enemy_idx = BattleManager.enemy_party.find(combatant)
	if enemy_idx >= 0 and enemy_idx < enemy_animators.size():
		return enemy_animators[enemy_idx]
	return null


func _on_round_ended(round_num: int) -> void:
	"""Handle round end"""
	log_aside("[color=gray]--- Round %d complete ---[/color]" % round_num)
	_panels_soon()
	# Refresh status icons to update turn counters after duration ticks
	for combatant in _status_icon_containers.keys():
		if is_instance_valid(combatant) and combatant.is_alive:
			_refresh_status_icons(combatant)
	# struktured 2026-07-16: "should be more obvious when a round ends and AP +1 is granted, bravely default makes that quite obv" — banner + gold AP flash.
	_show_round_banner(round_num)


## Bravely Default-style round boundary: brief centered banner + AP-label gold flash on the party panel. Banner suppressed at 4x+ (same convention as speech bubbles); the CUE is not — struktured 2026-08-22 "still no sound to indicate next round", and the banner threshold was swallowing it whole.
## Clear sky above the ENEMIES panel (which starts at y 60): no bubble, title or panel ever draws there.
const CHAIN_TAG_POS := Vector2(14, 32)


## The chain says so up front (struktured: "not even obvious it's a chain battle"): a banner, and a tag for the whole fight.
static func chain_banner_text(link: int, total: int) -> String:
	return "CHAIN ×%d: more are closing in!" % total if link <= 1 else "CHAIN %d/%d" % [link, total]


func _show_chain_intro(link: int, total: int) -> void:
	if total <= 1:
		return
	log_message("[color=orange]%s[/color]" % chain_banner_text(link, total))
	var ui = get_node_or_null("UI")
	var tag := Label.new()
	tag.name = "ChainTag"
	tag.text = "Chain %d/%d" % [link, total]
	tag.add_theme_font_size_override("font_size", TextScale.scaled(16))
	tag.add_theme_color_override("font_color", Color(1.0, 0.78, 0.3))
	tag.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.02))
	tag.add_theme_constant_override("outline_size", 4)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(ui if ui else self).add_child(tag)
	## Top-left, above the ENEMIES panel: centre-top is where the round title and the opening party bubbles sit (tools/chain_shots).
	tag.z_index = 90
	tag.position = Vector2(CHAIN_TAG_POS)
	if turbo_mode or autogrind_console_mode:
		return
	var banner := Label.new()
	banner.name = "ChainBanner"
	banner.text = chain_banner_text(link, total)
	banner.add_theme_font_size_override("font_size", TextScale.scaled(28))
	banner.add_theme_color_override("font_color", Color(1.0, 0.78, 0.3))
	banner.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.02))
	banner.add_theme_constant_override("outline_size", 6)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.z_index = 90
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := get_viewport_rect().size
	(ui if ui else self).add_child(banner)
	banner.position = Vector2((vp.x - banner.get_combined_minimum_size().x) / 2.0, vp.y * 0.22)
	var t := create_tween().set_ignore_time_scale(true)
	t.tween_interval(1.6)
	t.tween_property(banner, "modulate:a", 0.0, 0.3)
	t.tween_callback(banner.queue_free)


func _show_round_banner(round_num: int) -> void:
	if turbo_mode or autogrind_console_mode:
		return
	# BATTLE channel, not UI: a round marker has to cut through combat and music, and SFX_UI_BASE_DB sat it 10 dB under both. Sound survives to 8x; past that rounds are too short to mark.
	if Engine.time_scale < 4.0:
		SoundManager.play_battle("round_ap_gain")
	if Engine.time_scale >= 1.0:
		return
	var banner := Label.new()
	banner.text = "— ROUND %d —   +1 AP" % (round_num + 1)
	banner.add_theme_font_size_override("font_size", TextScale.scaled(26))
	banner.add_theme_color_override("font_color", Color(1.0, 0.9, 0.35))
	banner.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.02))
	banner.add_theme_constant_override("outline_size", 6)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.z_index = 90
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := get_viewport_rect().size
	banner.position = Vector2(vp.x / 2 - 220, vp.y * 0.30)
	banner.custom_minimum_size = Vector2(440, 40)
	banner.modulate.a = 0.0
	var ui = get_node_or_null("UI")
	(ui if ui else self).add_child(banner)
	var t := create_tween()
	t.tween_property(banner, "modulate:a", 1.0, 0.12)
	t.parallel().tween_property(banner, "position:y", banner.position.y - 14, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_interval(0.45)
	t.tween_property(banner, "modulate:a", 0.0, 0.25)
	t.tween_callback(banner.queue_free)
	if _ui_manager and _ui_manager.has_method("flash_ap_labels"):
		_ui_manager.flash_ap_labels()


func _on_action_executed(combatant: Combatant, action: Dictionary, targets: Array) -> void:
	"""Handle action execution — play buff/debuff/status sounds based on ability effect"""
	_track_advance_run_step(combatant, action, targets)
	_spend_enemy_tell(combatant, action)
	_repaint_soon()
	_check_masterite_phase2_music_swap()
	# msg 2749 cycle 12: clear the acting-combatant cache once the action fully resolves. Damage_dealt emits from status ticks / reactive counters that fire OUTSIDE an action window now attribute to null, matching the "no acting combatant" fact rather than the last completed action.
	_last_acting_combatant = null
	# Chain resets at the action boundary, so a multi-hit ability ramps but the next action starts flat. Reset here rather than at action start: this is the canonical resolve point the acting-combatant cache already uses.
	SoundManager.reset_hit_chain()
	# Safety net: if the attacker's melee-attack tween was interrupted
	# (target died mid-animation, scene refresh, battle-speed change,
	# etc.), force the sprite back to its stored home position and
	# reset the animator to idle. Previously monsters could get stuck
	# at the attack_pos + attack frame when the return-home tween died.
	_reset_attacker_home(combatant)
	var action_type = action.get("type", "")
	if action_type == "ability":
		var ability_id = BattleManager.resolved_cast(str(action.get("ability_id", "")))
		var ability = JobSystem.get_ability(ability_id)
		if not ability.is_empty():
			var effect = ability.get("effect", "")
			## A cast whose effect took hold on nobody must not sound as if it had (a resisted one already played its tink).
			if BattleManager.effect_landed_on_nobody(ability_id):
				effect = ""
			match effect:
				# magic_defense_up/regen/barrier/cleanse reached the catch-all and drew the DESCENDING blip — a buff sounding negative; magic_defense_down was listed and its own opposite was not
				# "buff" is 4 Masterites' literal effect string; the lookup asks for status_buff, which does not exist, so the authored buff cue was never reached
				"defense_up", "attack_up", "volatility_up_self", "volatility_down", "magic_defense_up", "regen", "barrier", "buff":
					SoundManager.play_battle("buff")
				# stat reductions share the generic debuff cue (cowir-sfx rec) — bespoke cues reserved for the scary/unique statuses
				# ⛔ SO AN EFFECT WITH A BESPOKE AUTHORED CUE DOES NOT BELONG IN THIS ARM, and two were sitting here:
				# pacify (status_pacify.ogg) and amplify_poison (status_festered.ogg, via Combatant.STATUS_ALIASES).
				# Neither is a stat reduction, both had a cue on disk, and this arm swallowed both — the authored
				# file never played. Removed; they fall to the catch-all, which does the status_<name> lookup.
				# test_a_bespoke_status_cue_is_not_a_stat_reduction derives this from the manifest, so a future
				# addition with its own cue reds instead of going quiet.
				# dispel_and_self_buff is target_type single_ally and HOSTILE to that ally (BattleManager strips their buffs, logged in penalty_bbcode) — it sits here with its base effect `dispel` because the target_type rule below would send it to the buff cue
				# dispel_one (remove_element) and volatility_up_enemy (overexpose) were in NO arm: enemy-targeted, so the catch-all took the `else` branch to play_status(effect), no status_<effect> on disk, generic DESCENDING blip — while each one's own siblings sat in this list
				# ability_weaken (deprecate) adds TWO stat debuffs and is declared in BattleManager's own SUPPORT_DEBUFFS, and still drew the generic blip — this arm hand-lists what that const already names
				# taunt (Lure/Provoke/Taunt) · scan · press_the_edge · erase (Null Touch) were in NO arm: all single_enemy, so the catch-all's else branch drew the DESCENDING blip over their own cast cue — struktured heard it 22x on 2026-10-12. Membership here is enemy-DIRECTED, not SUPPORT_DEBUFFS (volatility_up is in neither const and has always sat here)
				"defense_down", "volatility_up", "volatility_up_enemy", "attack_down", "magic_down", "magic_defense_down", "speed_down", "all_stats_down", "random_debuff", "dispel", "dispel_one", "dispel_and_self_buff", "ability_weaken", "debuff", "taunt", "scan", "press_the_edge", "erase":
					SoundManager.play_battle("debuff")
				## cleanse and steal are cued by their BattleManager executors, which are the only places
				## that know the OUTCOME — whether an ailment came off, whether the steal landed. Cueing
				## here too would double it, and cueing here INSTEAD is what made a failed steal and a
				## successful one sound identical (and negative: the catch-all's descending blip).
				"cleanse", "steal":
					pass
				"ability_silence", "silence":
					SoundManager.play_status("silence")
				"":
					pass
				# every other status (poison/sleep/doom/curse/stun/burn/freeze/...) — play_status does status_<name> manifest lookup with a generic fallback, so F1-activated effects can't land silently again
				_:
					# DERIVED, not a third hand-list: the buff arm was hand-extended once and more ally-targeted effects kept arriving behind it, each drawing the DESCENDING blip over its own cast cue — test_buff_effect_cue_polarity_regression derives the live count rather than pinning one here
					# ⚠️ target_type answers WHO IS AIMED AT, not WHO IS HELPED. They diverge in one shipped row — dispel_and_self_buff, listed in the debuff arm above. A second divergence belongs there too, with its reason
					if str(ability.get("target_type", "")) in ["self", "ally", "single_ally", "all_allies", "party"]:
						# an authored status_<effect> still wins — this only replaces the wrong-polarity procedural fallback
						if not SoundManager.play_status_if_authored("status_" + effect.to_lower()):
							SoundManager.play_battle("buff")
					else:
						SoundManager.play_status(effect)


## A charging boss leans the music back (main 23917): only a FULL-tier battle dips, and a release always passes.
func _on_boss_charge_changed(boss: Combatant, charging: bool) -> void:
	_boss_charge_glow(boss, charging)
	var charge_animator := _get_combatant_animator(boss)
	if charge_animator != null:
		charge_animator.hold_pose(CHARGE_POSE if charging else "")
	if charging and not (_intent_tier() == BattleJuice.Tier.FULL):
		return
	SoundManager.duck_for_charge(charging, boss)


## A phase_faces boss (the Calibrant) swaps its visible body when a face lands. The spawn path
## latches _small_frame/size_bump/flip_h from the sheet worn at spawn — recompute ALL THREE from
## the NEW sheet or a 128px base wearing 256px faces renders 2.5x too big and facing backwards
## (cowir-sprites' latch spec, found before this consumer existed).
func _on_boss_face_changed(combatant: Combatant, _face_name: String, face: Dictionary) -> void:
	# MUSIC FIRST, above the sheet guard — face 4 ("no face at all") has no sheet_id and
	# carries the "silence" sentinel; below the guard its beat could never fire and would
	# read as the sentinel being wrong rather than unreachable (cowir-music, msg 4178/4181).
	# "silence" is also a status-effect id — different namespace, no code collision; kept
	# because it names the AESTHETIC at the authoring site (consumer owner's call).
	var face_music := str(face.get("music", ""))
	if face_music == "silence":
		# The unmasking is scored by silence — deliberate fade, never play_music("silence"),
		# which would produce silence by ACCIDENT (failed lookup + poisoned _current_music).
		# Clear the base id too: it is what later readers take for "the bed this fight plays".
		_base_music_track = ""
		if SoundManager:
			SoundManager.fade_out_music(1.2)
	elif face_music != "":
		_base_music_track = face_music
		if SoundManager:
			SoundManager.play_music(face_music)
			SoundManager.declare_fight_bed()
	var sheet_id := str(face.get("sheet_id", ""))
	if sheet_id == "":
		# A sheetless face KEEPS the worn body — for the unmasking that is the honest
		# placeholder until the true-form sheet ships (an unspent tier call), not a bail.
		return
	var idx: int = BattleManager.enemy_party.find(combatant)
	if idx < 0 or idx >= enemy_sprite_nodes.size():
		return
	var sprite := enemy_sprite_nodes[idx]
	if not is_instance_valid(sprite):
		return
	var frames := HybridSpriteLoaderClass.load_monster_sprite_frames(sheet_id)
	# A missing sheet keeps the current face — mid-fight procedural fallback would be worse.
	if frames == null:
		push_warning("[FACE-SWAP] sheet '%s' failed to load — %s keeps its current face" % [sheet_id, combatant.combatant_name])
		return
	sprite.sprite_frames = frames
	var small := false
	if frames.has_animation(&"idle") and frames.get_frame_count(&"idle") > 0:
		var ftex := frames.get_frame_texture(&"idle", 0)
		if ftex:
			small = HybridSpriteLoaderClass.monster_needs_scale_bump(
				ftex.get_height(), ENEMY_SMALL_FRAME_THRESHOLD)
	var depth_scale: float = 1.0 - float(idx) * 0.05
	var bump: float = ENEMY_SCALE_BUMP if small else 1.0
	sprite.scale = Vector2(depth_scale * bump, depth_scale * bump)
	# Facing keys on the NEW sheet's manifest entry, falling back to the frame-size convention.
	sprite.flip_h = HybridSpriteLoaderClass.monster_faces_party(sheet_id, small)
	sprite.play("idle")


func _check_masterite_phase2_music_swap() -> void:
	# Latch once per battle when a Masterite boss escalates to phase 2.
	if _masterite_phase2_swapped:
		return
	for enemy in test_enemies:
		if enemy == null or not is_instance_valid(enemy):
			continue
		var phase: int = int(enemy.get_meta("masterite_battle_phase", 1))
		var mtype: String = str(enemy.get_meta("masterite_type", ""))
		if phase >= 2 and mtype != "":
			var track: String = "boss_phase2_%s" % mtype
			_base_music_track = track
			SoundManager.play_music(track)
			SoundManager.declare_fight_bed()
			_masterite_phase2_swapped = true
			# Phase 2: the arena itself stops being trustworthy (struktured "try it" 2026-08-14)
			if _battle_background and is_instance_valid(_battle_background) and BattleJuice.flag("arena_unrest"):
				_battle_background.set_unrest(3.0)
			return


## Combatant event handlers
func _on_party_hp_changed(old_value: int, new_value: int, member_idx: int) -> void:
	"""Handle party member HP change"""
	_panels_soon()
	if new_value < old_value and member_idx < party_animators.size():
		# Play hit animation when taking damage
		party_animators[member_idx].play_hit()
	elif new_value > old_value:
		_rest_after_recovery(member_idx)
	# Ally KO quip — when a party member drops to 0 HP, a living ally reacts
	if new_value <= 0 and old_value > 0:
		# Tick 176 closed this moment's LOG parity with _on_enemy_died and left its AUDIO open: the enemy plays enemy_death, the ally played nothing. Fires before the index guard so a bad idx still sounds.
		SoundManager.play_death("party_ko")
		## Tick 176: announce the KO in the battle log. Pre-fix party
		## member deaths were silent in the log — the HP bar dropped to
		## 0, an optional ally quip fired ("Hero, no!"), but no clear
		## line said "X has fallen!" Enemy deaths emit
		## "X has been defeated!" via _on_enemy_died at line 3296;
		## this closes the parity gap so the player gets the same
		## scannable feedback when one of THEIR members goes down.
		if member_idx < party_members.size():
			var member = party_members[member_idx]
			if member is Combatant:
				# Tick 239: penalty BBCode (party member fallen).
				log_message("[color=%s]✖ %s has fallen![/color]" % [AccessibilityPalette.penalty_bbcode(), member.combatant_name])
		var alive_allies = party_members.filter(func(m): return m is Combatant and m.is_alive and party_members.find(m) != member_idx)
		if alive_allies.size() > 0:
			var reactor = alive_allies[randi() % alive_allies.size()]
			_try_combat_quip(ALLY_KO_QUIPS, reactor)


## A Raise, a Phoenix Down or a heal over the danger line changes what "at rest" means (dead → weak or idle,
## weak → idle), and only a FALL in HP re-posed a member, so a revived one lay there, alive, until the next
## round began. Re-resolve now, unless the pose is already right, a swing or cast is drawing, or the party
## is celebrating (set_idle would end the win).
func _rest_after_recovery(member_idx: int) -> void:
	if _battle_victory or member_idx < 0 or member_idx >= party_animators.size():
		return
	var animator: BattleAnimatorClass = party_animators[member_idx]
	if animator == null or not is_instance_valid(animator) or animator.sprite == null or not is_instance_valid(animator.sprite):
		return
	if animator.current_state == BattleAnimatorClass.AnimState.VICTORY:
		return
	var now: StringName = animator.sprite.animation
	if now == StringName(animator.rest_anim_name()):
		return
	if animator.one_shot_running() and now != &"dead":
		return
	animator.set_idle()


func _on_party_ap_changed(old_value: int, new_value: int, member_idx: int) -> void:
	"""Handle party member AP change"""
	_panels_soon()


func _on_status_added(status: String, combatant: Combatant) -> void:
	"""Apply visual indicator for status effect"""
	var sprite = _get_combatant_sprite(combatant)
	if not sprite:
		return
	_apply_status_visual(sprite, combatant)


func _on_status_removed(status: String, combatant: Combatant) -> void:
	"""Remove visual indicator for status effect"""
	var sprite = _get_combatant_sprite(combatant)
	if not sprite:
		return
	_apply_status_visual(sprite, combatant)


func _apply_status_visual(sprite: Node2D, combatant: Combatant) -> void:
	"""Apply or reset sprite modulate based on current active status effects.
	KO state takes priority and is handled by BattleUIManager; this only runs
	for living combatants so we check is_alive before touching modulate."""
	if not combatant.is_alive:
		return
	sprite.modulate = rest_modulate(sprite)


## A fallen party member is greyed where it lies.
const KO_MODULATE := Color(0.3, 0.3, 0.3, 0.7)


const STATUS_TINTS := {
	"poison": Color(0.7, 1.0, 0.7),     # Green tint
	"burning": Color(1.0, 0.6, 0.4),    # Orange-red
	"curse": Color(0.7, 0.4, 0.8),      # Purple
	"stun": Color(1.0, 1.0, 0.5),       # Yellow
	"sleep": Color(0.8, 0.8, 1.0),      # Pale blue
	"blind": Color(0.6, 0.6, 0.7),      # Dark blue-gray
	"confuse": Color(0.9, 0.6, 1.0),    # Light purple
	"fear": Color(0.6, 0.6, 0.6),       # Desaturated gray
	"charm": Color(1.0, 0.7, 0.8),      # Pink
	"regen": Color(0.8, 1.0, 0.9),      # Soft green-white glow
}


## The tint a living combatant's statuses give its sprite; the first matching status wins. The ONE table:
## BattleUIManager kept a second with six of these ten, so confuse, fear, charm and regen tints on a party
## member were wiped to white by the next UI refresh.
static func status_tint(effects: Array) -> Color:
	for effect in effects:
		if STATUS_TINTS.has(effect):
			return STATUS_TINTS[effect]
	return Color.WHITE


## The inverse of _get_combatant_sprite, so it reads the SAME arrays: BattleManager's parties are the objects
## the engine acts on (and signs a hit with); the scene's own lists are the fallback for a scene built by hand.
func _combatant_of_sprite(sprite: Node2D) -> Combatant:
	var pi: int = party_sprite_nodes.find(sprite)
	if pi != -1:
		if pi < BattleManager.player_party.size():
			return BattleManager.player_party[pi]
		return party_members[pi] if pi < party_members.size() else null
	var ei: int = enemy_sprite_nodes.find(sprite)
	if ei != -1:
		if ei < BattleManager.enemy_party.size():
			return BattleManager.enemy_party[ei]
		return test_enemies[ei] if ei < test_enemies.size() else null
	return null


## The colour a sprite RESTS at: its status tint times the inactive-party dim (KO grey for a fallen member).
## Every flash, dim step and cast settle returns HERE. Each used to return to white (or to whatever colour it
## found mid-flash), so a poison tint died with the next weakness flash or turn step and nothing brought it
## back, and a second crit inside the first's flash left its target over-bright for the rest of the fight.
func rest_modulate(sprite: Node2D) -> Color:
	if not is_instance_valid(sprite):
		return Color.WHITE
	var who: Combatant = _combatant_of_sprite(sprite)
	var tint := Color.WHITE
	if who != null and is_instance_valid(who):
		if not who.is_alive and party_sprite_nodes.has(sprite):
			return KO_MODULATE
		if who.is_alive:
			tint = status_tint(who.status_effects)
	var dim: Color = sprite.get_meta("dim_modulate", Color.WHITE)
	return tint * dim


## One colour flash per sprite, on the sprite: a new flash replaces the old tween (two wrote modulate at once),
## and the tween dies with a sprite a grind restart frees.
func _flash_tween(sprite: Node2D) -> Tween:
	if sprite.has_meta("flash_tween"):
		var old = sprite.get_meta("flash_tween")
		if old is Tween and old.is_valid():
			old.kill()
	var tween := sprite.create_tween()
	sprite.set_meta("flash_tween", tween)
	return tween


## Buff/debuff visual overlay system
func _update_buff_debuff_visuals(_delta: float) -> void:
	"""Check all combatants for active buffs/debuffs and show/hide visual overlays"""
	var all_combatants: Array = []
	all_combatants.append_array(BattleManager.player_party)
	all_combatants.append_array(BattleManager.enemy_party)

	for combatant in all_combatants:
		# Validity first: BattleManager can still hold the LAST battle's freed enemies while this scene waits on a boss intro.
		if not is_instance_valid(combatant):
			continue
		if not (combatant is Combatant) or not combatant.is_alive:
			_remove_buff_visual(combatant)
			continue

		var has_buffs = "active_buffs" in combatant and combatant.active_buffs.size() > 0
		var has_debuffs = "active_debuffs" in combatant and combatant.active_debuffs.size() > 0

		if not has_buffs and not has_debuffs:
			_remove_buff_visual(combatant)
			continue

		var sprite = _get_combatant_sprite(combatant)
		if not sprite or not is_instance_valid(sprite):
			continue

		# Create or update visual overlay
		if combatant not in _buff_visual_nodes:
			_create_buff_visual(combatant, sprite)

		var visuals = _buff_visual_nodes.get(combatant, {})
		if visuals.is_empty():
			continue

		# Threat-class check: any buff carrying a class_tag we recognize promotes the read to "reprisal incoming — defer" — amber glow overrides the cyan-green + sigil badge above the head + particles suppressed (they'd fight the sigil's silhouette read). (msg 2455/2462)
		var has_threat: bool = _combatant_has_threat_buff(combatant)
		var pulse = (sin(_idle_time * 3.0) + 1.0) * 0.5  # 0-1 pulse

		# Update glow color based on buff/debuff state (threat wins over all).
		var glow: Sprite2D = visuals.get("glow")
		if glow and is_instance_valid(glow):
			if has_threat:
				glow.modulate = Color(THREAT_GLOW_COLOR.r, THREAT_GLOW_COLOR.g, THREAT_GLOW_COLOR.b, 0.15 + pulse * 0.15)
			elif has_buffs and has_debuffs:
				# Mixed: yellow pulse
				glow.modulate = Color(0.8, 0.8, 0.0, 0.12 + pulse * 0.1)
			elif has_buffs:
				# Buff: cyan-green pulse
				glow.modulate = Color(0.2, 0.9, 0.7, 0.1 + pulse * 0.08)
			else:
				# Debuff: red pulse
				glow.modulate = Color(0.9, 0.2, 0.2, 0.1 + pulse * 0.08)

		# Sigil badge — show above sprite when threat-class buff is active. Pulse-fade modulate alpha 0.6→1.0 on the existing sin drive. Hidden entirely otherwise.
		var sigil: Sprite2D = visuals.get("sigil")
		if sigil and is_instance_valid(sigil):
			sigil.visible = has_threat
			if has_threat:
				sigil.modulate.a = 0.6 + pulse * 0.4

		# Animate particles — suppressed under a threat buff so the sigil owns the "watch this enemy" read.
		var particles: Array = visuals.get("particles", [])
		for p_node in particles:
			if not is_instance_valid(p_node):
				continue
			p_node.visible = not has_threat
			if has_threat:
				continue
			# Drift upward for buffs, downward for debuffs
			var drift_dir = -1.0 if has_buffs else 1.0
			p_node.position.y += drift_dir * 20.0 * _delta
			p_node.modulate.a -= 0.8 * _delta  # Fade out
			# Reset when faded
			if p_node.modulate.a <= 0.0:
				p_node.position.y = 0.0 if has_buffs else -40.0
				p_node.position.x = randf_range(-15.0, 15.0)
				p_node.modulate.a = 0.6 + randf() * 0.4


## The glow's extent, and the body centre it sits on — the old ColorRect spanned x[-20,20]
## y[-40,10], so this keeps its centre and widens the footprint, because a radial falloff needs
## room to reach zero before its own edge. Pixels, deliberately larger than a 32x48 party sprite.
const BUFF_GLOW_SIZE := Vector2i(64, 80)
const BUFF_GLOW_CENTER := Vector2(0, -15)

## Built once and shared: modulate carries the per-combatant colour, so one white-to-transparent
## radial serves every party member and every state.
static var _buff_glow_tex: GradientTexture2D = null


static func buff_glow_texture() -> GradientTexture2D:
	if _buff_glow_tex != null:
		return _buff_glow_tex
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	grad.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = BUFF_GLOW_SIZE.x
	tex.height = BUFF_GLOW_SIZE.y
	_buff_glow_tex = tex
	return _buff_glow_tex


func _create_buff_visual(combatant: Combatant, sprite: Node2D) -> void:
	"""Create glow + particle overlay for a buffed/debuffed combatant"""
	var has_buffs = "active_buffs" in combatant and combatant.active_buffs.size() > 0

	## ⛔ A GLOW, NOT A RECTANGLE. This was a hard-edged 40x50 ColorRect at z_index -1 behind a
	## 32x48 sprite, so it stuck out on every side with a visible boundary — struktured, playing
	## .745: "there is like a rectangular frame that sometimes appears behind the fighter sprite".
	## "Sometimes" was whenever that character held a buff or a debuff. A radial falloff reaches
	## zero before its own edge, so there is no boundary left to read as a frame.
	var glow := Sprite2D.new()
	glow.name = "BuffGlow"
	glow.texture = buff_glow_texture()
	glow.position = BUFF_GLOW_CENTER
	glow.modulate = Color(0.2, 0.9, 0.7, 0.1)
	glow.z_index = -1
	sprite.add_child(glow)

	# Small floating particles (4 total)
	var particles: Array = []
	var p_color = Color(0.3, 1.0, 0.7, 0.7) if has_buffs else Color(1.0, 0.3, 0.3, 0.7)
	for i in range(4):
		var p = ColorRect.new()
		p.size = Vector2(3, 3)
		p.position = Vector2(randf_range(-15, 15), randf_range(-40, 0) if has_buffs else randf_range(-40, 0))
		p.color = p_color
		p.modulate.a = randf_range(0.3, 1.0)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sprite.add_child(p)
		particles.append(p)

	# Threat-class sigil — always created, hidden until _update_buff_debuff_visuals detects a matching class_tag. Loaded once via HybridSpriteLoader.load_battle_effect_texture ("threat_buff_sigil" — cowir-sprites 4ec21a07). Missing texture leaves the sigil node as a no-op so the buff visual still shows the amber glow.
	var sigil: Sprite2D = Sprite2D.new()
	sigil.name = "ThreatSigil"
	sigil.texture = HybridSpriteLoaderClass.load_battle_effect_texture("threat_buff_sigil")
	sigil.position = THREAT_SIGIL_OFFSET
	sigil.z_index = 2
	sigil.visible = false
	sprite.add_child(sigil)

	_buff_visual_nodes[combatant] = {"glow": glow, "particles": particles, "sigil": sigil}


## True when any active_buff on the combatant carries a class_tag in THREAT_CLASS_BUFFS. Non-Combatants and combatants without active_buffs return false.
func _combatant_has_threat_buff(combatant) -> bool:
	if not "active_buffs" in combatant:
		return false
	for buff in combatant.active_buffs:
		if THREAT_CLASS_BUFFS.get(buff.get("class", ""), false):
			return true
	return false


func _remove_buff_visual(combatant) -> void:
	"""Remove buff/debuff visual overlay for a combatant"""
	if combatant not in _buff_visual_nodes:
		return
	var visuals = _buff_visual_nodes[combatant]
	var glow = visuals.get("glow")
	if glow and is_instance_valid(glow):
		glow.queue_free()
	for p in visuals.get("particles", []):
		if is_instance_valid(p):
			p.queue_free()
	var sigil = visuals.get("sigil")
	if sigil and is_instance_valid(sigil):
		sigil.queue_free()
	_buff_visual_nodes.erase(combatant)


func _on_summon_hp_changed(enemy: Combatant, old_value: int, new_value: int) -> void:
	var idx = test_enemies.find(enemy)
	if idx >= 0:
		_on_enemy_hp_changed(old_value, new_value, idx)


func _on_summon_died(enemy: Combatant) -> void:
	# Swarm / guard rats also die through this hook and do not carry cheese_wall_for.
	# Godot 4 errors on get_meta(key, null) when the key is missing.
	var wall_owner = DamageRules.cheese_wall_owner(enemy)
	var idx = test_enemies.find(enemy)
	if idx >= 0:
		_on_enemy_died(idx)
	if wall_owner is Combatant:
		if BattleManager and BattleManager.has_method("_note_cheese_it_wall_cleared"):
			BattleManager._note_cheese_it_wall_cleared(wall_owner)
		_restore_cheese_king_if_wall_down(wall_owner)
	_update_ui()


func _on_enemy_hp_changed(old_value: int, new_value: int, enemy_idx: int) -> void:
	"""Handle enemy HP change"""
	if new_value < old_value and enemy_idx < enemy_animators.size():
		# Play hit animation when taking damage
		enemy_animators[enemy_idx].play_hit()


func _on_enemy_died(enemy_idx: int) -> void:
	"""Handle enemy death"""
	_command_menu.invalidate_alive_cache()
	# A held hit has not landed yet: dissolving now left Fractal Fire's bolt flying at an empty spot (struktured, .760 preview).
	if _full_render_dmg_buffer != null:
		if not enemy_idx in _deaths_after_impact:
			_deaths_after_impact.append(enemy_idx)
		return
	# enemy_death moved INTO the death tween (after the flash): fired here it started first and the killing blow's hit sound stomped it on the shared _battle_player — the scorch was never audible (struktured 2026-08-15).
	# The duck stays HERE rather than moving with the cue: it writes a bus effect, not a player, so the stomping that motivated that move cannot reach it, and punctuation should land on the death event rather than on the flash.
	if _intent_tier() == BattleJuice.Tier.FULL and BattleJuice.flag("audio_kill_duck"):
		SoundManager.duck_music_for_kill()
	if enemy_idx < test_enemies.size():
		var enemy = test_enemies[enemy_idx]
		# deferred: died fires inside take_damage, before the killing blow's damage line prints
		call_deferred("log_message", "[color=yellow]%s has been defeated![/color]" % enemy.combatant_name)

		# Clean up status icons and buff visuals for dead enemy
		if enemy in _status_icon_containers:
			var container = _status_icon_containers[enemy]
			if is_instance_valid(container):
				container.queue_free()
			_status_icon_containers.erase(enemy)
		_remove_buff_visual(enemy)
		## The floating HP bar is three ColorRects parented to the SPRITE, and the death visual is a
		## shader that draws the sprite's own texture only — the red fill hung at its last width.
		_retire_enemy_hp_bar(enemy)

		if enemy_idx < enemy_animators.size() and enemy_idx < enemy_sprite_nodes.size():
			var animator = enemy_animators[enemy_idx]
			var sprite = enemy_sprite_nodes[enemy_idx]
			# Play defeat animation
			animator.play_defeat()
			# Death moment: shader pixel-dissolve + burst + hold; FF-flicker kept as the material-less/OFF fallback
			if not is_instance_valid(sprite):
				SoundManager.play_death("enemy_death")
			if is_instance_valid(sprite):
				sprite.set_meta("dying", true)
				var death_tier := _tier()
				var has_dissolve: bool = sprite.material is ShaderMaterial and death_tier != BattleJuice.Tier.OFF and BattleJuice.flag("death_dissolve")
				if has_dissolve and death_tier <= BattleJuice.Tier.REDUCED:
					BattleJuice.spawn_burst(_stable_sprite_anchor(sprite), Vector2(0, -0.5), 14, Color(1.0, 0.82, 0.45))
					BattleJuice.hitstop([sprite], 0.12)
					BattleJuice.punch_zoom(_stable_sprite_anchor(sprite), 0.03, 0.2)
				## An ordinary monster leaves in its world's death style (data/enemy_death_styles.json, on the
				## wall clock, struktured 2026-11-07); a boss keeps the death below, and so does the OFF tier.
				if EnemyDeathFx.applies_to(enemy) and death_tier != BattleJuice.Tier.OFF:
					EnemyDeathFx.play(sprite, EnemyDeathFx.current_style(), func() -> void: SoundManager.play_death("enemy_death"))
					_fade_dying_name(sprite)
					return
				EnemyDeathFx.own(sprite)  # a boss killed mid-flash: the death ends the flash and the knockback too
				var tween = sprite.create_tween()  # dies with the sprite a grind restart frees
				tween.tween_property(sprite, "modulate", Color(3.0, 3.0, 3.0, 1.0), 0.1)
				tween.tween_property(sprite, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.1)
				# The death cue starts WITH the fade — after the killing blow's hit sound, not under it. Its file length is not a hold.
				tween.tween_callback(func() -> void: SoundManager.play_death("enemy_death"))
				if has_dissolve:
					tween.tween_method(func(v: float) -> void:
						if is_instance_valid(sprite) and sprite.material is ShaderMaterial:
							sprite.material.set_shader_parameter("dissolve_amount", v), 0.0, 1.0, 0.5)
					## The shader dissolves the sprite's own texture and nothing else: a child Label draws
					## itself, so the name hung over empty floor for the whole 0.5s — and at NAME_LABEL_Z (5)
					## it drew THROUGH the victory cards (z 0) whenever the kill ended the battle. The
					## modulate fallback below needs none of this; children inherit modulate.
					_fade_dying_name(sprite, tween)
				else:
					for i in range(6):
						tween.tween_property(sprite, "modulate:a", 0.1, 0.06)
						tween.tween_property(sprite, "modulate:a", 0.7 - i * 0.1, 0.06)
					tween.tween_property(sprite, "modulate:a", 0.0, 0.15)
				tween.tween_callback(func():
					if is_instance_valid(sprite):
						sprite.visible = false
				)


## Win98 Menu Functions

func _input(event: InputEvent) -> void:
	"""Handle high-priority inputs: Select button, battle speed toggle, and repeat actions"""
	# Tutorial hint capturing input — its dismiss press must not also toggle autobattle/speed/formation.
	if TutorialHint.is_any_active():
		return
	# 2026-07-14 (cowir-music msg 2539): editor owns its input; battle hotkeys (Y-repeat, X-speed, F-formation) leak through otherwise and fire mid-edit.
	if _active_inline_editor and is_instance_valid(_active_inline_editor) and _active_inline_editor.visible:
		return
	# Full log overlay owns input while it's up — cancel closes it, nothing else should leak through.
	if _log_overlay and is_instance_valid(_log_overlay):
		if (event.is_action_pressed("ui_cancel") and not event.is_echo()) \
				or (event.is_action_pressed("battle_open_log") and not event.is_echo()):
			_toggle_log_overlay()
			get_viewport().set_input_as_handled()
		return
	# Trust interrupt: cancel during a trust-window claims the turn back.
	# High priority so nothing else swallows the input while the window
	# is armed. BM tracks the window and no-ops when nothing is armed.
	if event.is_action_pressed("ui_cancel") and not event.is_echo() \
			and BattleManager.is_trust_interrupt_window_open():
		if BattleManager.request_trust_interrupt():
			get_viewport().set_input_as_handled()
			return

	# Handle autobattle toggle with highest priority (Select button)
	var is_select_pressed = event.is_action_pressed("battle_toggle_auto") and not event.is_echo()

	if is_select_pressed:
		var is_player_selecting = BattleManager.current_state == BattleManager.BattleState.PLAYER_SELECTING
		var is_in_selection_phase = BattleManager.current_state == BattleManager.BattleState.SELECTION_PHASE or \
									BattleManager.current_state == BattleManager.BattleState.PLAYER_SELECTING or \
									BattleManager.current_state == BattleManager.BattleState.ENEMY_SELECTING
		var is_executing = BattleManager.current_state == BattleManager.BattleState.EXECUTION_PHASE or \
						   BattleManager.current_state == BattleManager.BattleState.PROCESSING_ACTION

		if is_player_selecting or is_in_selection_phase:
			# During selection: TOGGLE autobattle for ALL players.
			# Pre-2026-05-03 this branch only ENABLED — pressing Select
			# again did nothing during the same selection phase, so users
			# couldn't turn off autobattle without waiting for execution.
			# Now: if any party member already has autobattle enabled
			# (the global indicator), disable everybody. Otherwise enable.
			var any_on := false
			for member in party_members:
				var char_id := member.combatant_name.to_lower().replace(" ", "_")
				if AutobattleSystem.is_autobattle_enabled(char_id):
					any_on = true
					break
			if any_on:
				_cancel_all_autobattle()
			else:
				_enable_all_autobattle()
			get_viewport().set_input_as_handled()
			return
		elif BattleManager.current_state == BattleManager.BattleState.VICTORY \
				or get_node_or_null("VictoryResults") != null \
				or (_battle_dialogue != null and is_instance_valid(_battle_dialogue) and _battle_dialogue.visible):
			# Victory screen OR pre-battle boss chat: toggle applies to the NEXT turn/battle. The VICTORY state check alone went dead when _cleanup_battle started resetting to INACTIVE post-emit (struktured 2026-07-18: victory toggle didn't work); the overlay/dialogue presence is the honest signal.
			var any_on_v := false
			for member in party_members:
				var char_id_v := member.combatant_name.to_lower().replace(" ", "_")
				if AutobattleSystem.is_autobattle_enabled(char_id_v):
					any_on_v = true
					break
			if any_on_v:
				_cancel_all_autobattle()
			else:
				_enable_all_autobattle()
			get_viewport().set_input_as_handled()
			return
		elif is_executing:
			# During execution: queue/revoke a cancel for next turn.
			# (Mid-execution flip would race with already-running actions.)
			_toggle_cancel_all_autobattle()
			get_viewport().set_input_as_handled()
			return

	# Full battle log: battle_open_log (L / L3; struktured 2026-10-04 "reuse L3"), a remappable action rather than raw keys.
	if event.is_action_pressed("battle_open_log") and not event.is_echo():
		_toggle_log_overlay()
		get_viewport().set_input_as_handled()
		return

	# Battle speed — ` key only. (Was documented as "Tab or `"; Tab is battle_toggle_auto.) Tap up, hold down.
	# Also by POSITION, the key left of 1: QWERTZ/AZERTY print ^ or ² there and reach ` only as a dead key.
	if event is InputEventKey and not event.echo and (event.keycode == KEY_QUOTELEFT or event.physical_keycode == KEY_QUOTELEFT):
		_speed_button(event.pressed)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		# Y key to repeat previous actions
		if event.keycode == KEY_Y:
			_repeat_previous_actions()
			get_viewport().set_input_as_handled()
			return
		# F key to cycle party formation
		elif event.keycode == KEY_F:
			cycle_formation()
			get_viewport().set_input_as_handled()
			return

	# The speed button's RELEASE: a tap steps up here, and a hold has already stepped down.
	if event is InputEventJoypadButton and not event.pressed and event.button_index == JOY_BUTTON_Y:
		_speed_button(false)
		get_viewport().set_input_as_handled()
		return

	# Gamepad buttons (Nintendo layout: Y=left, X=top)
	if event is InputEventJoypadButton and event.pressed:
		# Y button - battle speed (its release is routed above)
		if event.button_index == JOY_BUTTON_Y:
			_speed_button(true)
			get_viewport().set_input_as_handled()
			return
		# X button - repeat previous actions, except on the ability list, where west is AbilityZoom's (design 23190)
		elif event.button_index == JOY_BUTTON_X:
			if ability_list_open():
				print("[ZOOM] west left to the open ability list, not Repeat")
				return
			_repeat_previous_actions()
			get_viewport().set_input_as_handled()
			return
	## Below the raw speed/repeat arms, so Confirm advancing the banners shadows neither (SHADOWING_ACTIONS).
	if _victory_results_waiting and (event.is_action_pressed("ui_accept") or
			(event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT)):
		_advance_victory_banners()
		get_viewport().set_input_as_handled()
		return


## An open battle ability list anywhere down the command menu's submenu chain: west belongs to its zoom there, not to Repeat.
func ability_list_open() -> bool:
	var m = active_win98_menu
	while m != null and is_instance_valid(m):
		if m.has_method("is_ability_list") and m.is_ability_list():
			return true
		m = m.get("submenu")
	return false


func _unhandled_input(event: InputEvent) -> void:
	"""Handle input for menu and Advance/Defer controls"""
	var current = BattleManager.current_combatant
	var is_player_selecting = BattleManager.current_state == BattleManager.BattleState.PLAYER_SELECTING
	var is_executing = BattleManager.current_state == BattleManager.BattleState.EXECUTION_PHASE or \
					   BattleManager.current_state == BattleManager.BattleState.PROCESSING_ACTION
	var is_in_selection_phase = BattleManager.current_state == BattleManager.BattleState.SELECTION_PHASE or \
								BattleManager.current_state == BattleManager.BattleState.PLAYER_SELECTING or \
								BattleManager.current_state == BattleManager.BattleState.ENEMY_SELECTING

	# Handle B/Cancel button during execution to cancel autobattle
	# Use ui_cancel action which maps correctly across controller types
	var is_cancel_pressed = event.is_action_pressed("ui_cancel") and not event.is_echo()

	if is_cancel_pressed and is_executing:
		# During execution: B ONLY cancels autobattle (one-way, no toggle)
		_cancel_autobattle_during_execution()
		get_viewport().set_input_as_handled()
		return

	# struktured 2026-09-10, reporting the queue-commit ask: "which is R… or should be R… one should
	# be L one should be R". He could not remember because THESE TWO WERE INVERTED: raw KEY_R called
	# player_defer() and raw KEY_L logged "Use R to queue actions", against project.godot
	# (battle_defer / battle_advance) and against the hint bar's Defer · Advance, whose keys it derives.
	#
	# Reachable, not dead: Win98Menu._input consumes both actions, but ONLY while a menu exists —
	# and the branch below this one reopens the menu precisely because "closed while selecting" is a
	# real state. With no menu, this ran, and the keyboard did the opposite of the bar.
	#
	# Now on the ACTIONS, so a pad's L/R and L2/R2 reach them too and a Controls rebind follows.
	# The tail of an L2/R2 pull reaches here once defer has closed the menu; sharing Win98Menu's static latch makes one pull one press.
	if event.is_action_released("battle_defer"):
		Win98Menu._defer_axis_held = false
	if event.is_action_released("battle_advance"):
		Win98Menu._advance_axis_held = false
	if is_player_selecting and current and event.is_action_pressed("battle_defer") and not event.is_echo():
		if not _claim_shoulder("battle_defer"):
			get_viewport().set_input_as_handled()
			return
		_close_win98_menu()
		## Tick 174: defer log emit moved into BattleManager.player_defer so every caller path gets
		## it once. Don't re-emit here.
		BattleManager.player_defer()
		get_viewport().set_input_as_handled()
		return

	# Advance queues through the menu, so reopen it rather than printing an instruction. Pressing
	# the Advance control and being told to press the Advance control is the shape he reported.
	if is_player_selecting and current and event.is_action_pressed("battle_advance") and not event.is_echo():
		if not _claim_shoulder("battle_advance"):
			get_viewport().set_input_as_handled()
			return
		if use_win98_menus and (not active_win98_menu or not is_instance_valid(active_win98_menu)):
			_show_win98_command_menu(current)
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo:

		# Reopen menu on a Confirm key if menu is closed (the action, so it follows the X-confirm layout)
		if use_win98_menus and is_player_selecting and current:
			if event.is_action_pressed("ui_accept"):
				if not active_win98_menu or not is_instance_valid(active_win98_menu):
					_show_win98_command_menu(current)
					get_viewport().set_input_as_handled()


func _show_win98_command_menu(combatant: Combatant) -> void:
	_command_menu.show_win98_command_menu(combatant)


## One L2/R2 pull is one press across every battle handler: Win98Menu's static latch is the only latch. False = this event is the tail of a pull already acted on.
static func _claim_shoulder(action: String) -> bool:
	var held: bool = Win98Menu._defer_axis_held if action == "battle_defer" else Win98Menu._advance_axis_held
	if held and Input.is_action_pressed(action):
		return false
	if action == "battle_defer":
		Win98Menu._defer_axis_held = true
	else:
		Win98Menu._advance_axis_held = true
	return true


func _close_win98_menu() -> void:
	_command_menu.close_win98_menu()



## Damage Numbers

func _on_damage_dealt(target: Combatant, amount: int, is_crit: bool, element: String = "", elemental_mod: float = 1.0) -> void:
	# Full Render beat in flight: hold the number so it lands at the impact frame, not at execution time
	if _full_render_dmg_buffer != null:
		_full_render_dmg_buffer.append([target, amount, is_crit, element, elemental_mod])
		return
	_results_display.on_damage_dealt(target, amount, is_crit)
	# deplete the floating enemy HP bar in sync with the damage number — it lagged to the next _update_ui (action boundary)
	_update_enemy_hp_bars()
	if is_crit:
		_play_outcome_beat(_crit_bloom(), target)
		_crit_visual_burst(target, amount)
		_show_hint("first_crit", "CRITICAL HIT! Fast characters and Rogues crit more often. Equip gear with crit bonuses to increase your chances.", "CRITICAL HIT! Rogues crit more.")
		# Crit quip from the attacker (msg 2749 cycle 12: read the cached action-executing arg, not the stale current_combatant field).
		var attacker = _last_acting_combatant
		if attacker and attacker in BattleManager.player_party:
			_try_combat_quip(CRIT_QUIPS, attacker)
			# Overkill check (damage > 2x remaining HP)
			if amount > target.max_hp * 0.5:
				_try_combat_quip(OVERKILL_QUIPS, attacker)
	if elemental_mod != 1.0 and element != "":
		_spawn_elemental_indicator(target, element, elemental_mod)
		# msg 2787 cycle 16: weakness-hit visuals — element-colored deep flash + bigger knockback on the target sprite so a weakness hit READS as different from a normal hit even before the WEAK! indicator finishes spawning. Enemies-only guard: player-side weakness hits (e.g. bosses hitting a party member's weakness) would over-flash the party sprite the player is trying to read a status/HP bar on. Struktured's brief was "if you hit MONSTERS with weaknesses".
		if elemental_mod > 1.0 and target in BattleManager.enemy_party:
			# msg 2893 cycle 19: cowir-sfx's weakness_flash stinger lands on the SAME frame as the visual flash — sound + palette punch as one compound beat (struktured's standing "needs more flash" note). Fires before the sprite lookup so a missing sprite still gets the audio half.
			SoundManager.play_weakness_flash()
			var wsprite: Node2D = _get_combatant_sprite(target)
			if wsprite:
				_apply_weakness_hit_visuals(wsprite, element, elemental_mod)
				var kb_dir: float = -1.0 if enemy_sprite_nodes.has(wsprite) else 1.0
				_apply_weakness_hit_knockback(wsprite, kb_dir, elemental_mod)
		# Tutorial hints for elemental interactions
		if elemental_mod > 1.0:
			_show_hint("weakness_exploit", "That enemy is WEAK to %s! Elemental weaknesses deal bonus damage. Use Combo Magic to stack multiple elements!" % element.capitalize(), "WEAK to %s: bonus damage!" % element.capitalize())
		elif elemental_mod < 1.0 and elemental_mod > 0.0:
			_show_hint("elemental_resist", "That enemy RESISTS %s. Try a different element or use physical attacks." % element.capitalize(), "It RESISTS %s. Try another." % element.capitalize())
		elif elemental_mod == 0.0:
			_show_hint("elemental_immune", "That enemy is IMMUNE to %s! Switch to a different element or physical attacks." % element.capitalize(), "It is IMMUNE to %s!" % element.capitalize())
	# Party member taking big damage (>30% max HP) — reaction quip
	if target in BattleManager.player_party and amount > target.max_hp * 0.3:
		_try_combat_quip(TAKE_BIG_DAMAGE_QUIPS, target)
	# Low HP warning (dropped below 25%)
	if target in BattleManager.player_party and target.is_alive and target.get_hp_percentage() < DANGER_HP_THRESHOLD * 100.0:
		_try_combat_quip(LOW_HP_QUIPS, target)

	## Tick 428: boss low_hp dialogue line. Authored on cave_rat_king,
	## the 4 dragons, optimization_itself, etc. but pre-fix only
	## `intro` was wired — bosses never spoke their "I'm wounded"
	## line. Fires once per battle when an enemy boss drops below
	## 25%. Same threshold as the player LOW_HP_QUIPS so the moment
	## feels symmetric.
	if not _boss_low_hp_spoken and target in BattleManager.enemy_party and target.is_alive:
		if _boss_dialogue_data.has("low_hp") and _boss_dialogue_data["low_hp"].size() > 0:
			if target.get_hp_percentage() < DANGER_HP_THRESHOLD * 100.0 and (target.has_meta("is_boss") or _is_dialogue_speaker(target)):
				_boss_low_hp_spoken = true
				if _battle_dialogue and _battle_dialogue.has_method("show_boss_intro"):
					_show_boss_dialogue(target.combatant_name, _boss_dialogue_data["low_hp"])
	if target in BattleManager.enemy_party and target.is_alive and target.has_meta("is_boss"):
		if target.get_hp_percentage() < DANGER_HP_THRESHOLD * 100.0:
			_boss_bark(target, "low_hp")
		elif amount >= target.max_hp * 0.15:
			_boss_bark(target, "big_hit")

	## A crit is a property of the hit that HAPPENED, not a second hit, so it is signalled above the
	## return below. That return stops an ability stacking a weapon layer on its own cue — it was
	## discarding the crit too, so a Shadow-Step Backstab (crit_chance forced to 1.0, 2.0x damage)
	## sounded identical to a normal one. play_crit_thud uses its own _sub_player and is built to
	## stack under the cue that is already playing.
	# Sub-layer UNDER the crit cue, which already carries its own pitch/echo identity — this adds body, it does not re-hit the transient.
	if is_crit and _intent_tier() == BattleJuice.Tier.FULL and BattleJuice.flag("audio_crit_thud"):
		SoundManager.play_crit_thud()

	## The weapon's element belongs to the THING STRIKING, and on a PHYSICAL ability the weapon
	## strikes exactly as it does on a swing — _weapon_element_for's own note is "the cue is a strike
	## voice, so only the thing doing the striking counts". The return below excluded it for a reason
	## stated about SPELLS ("a Fire spell won't also fire strike_fire"), which stays true: gated on
	## type == physical, so a Fire spell is untouched while a Flame Sword's Cleave is no longer mute.
	if _current_ability_id != "" and _last_acting_combatant != null:
		var phys_ability: Dictionary = JobSystem.get_ability(_current_ability_id) if JobSystem else {}
		if str(phys_ability.get("type", "")) == "physical":
			var phys_element: String = _weapon_element_for(_last_acting_combatant)
			if phys_element != "":
				SoundManager.play_strike_element(phys_element)

	# Skip hit sounds for abilities — ability sound already played at cast time
	if _current_ability_id != "":
		return
	# msg 2749 cycle 12: same fix as the crit-quip attribution — read the cached signal-arg combatant, not the stale current_combatant. Status-tick damage_dealt emits arrive with _last_acting_combatant=null which correctly no-ops the weapon SFX (there's no attacker for a poison tick).
	var attacker = _last_acting_combatant
	if attacker == null:
		return
	## The Rogue's second strike is the crossbow bolt, on its own voice so it layers over the blade's cue.
	if _hit_weapon_override == "bolt":
		if is_crit:
			SoundManager.play_second_hit("attack_hit_bolt_crit")
		else:
			SoundManager.play_second_hit("attack_hit_bolt")
		return
	var weapon_type = _hit_weapon_override if _hit_weapon_override != "" else EquipmentSystem.get_weapon_type(attacker)
	SoundManager.play_attack_hit(weapon_type, is_crit)
	# msg 2796 cycle 20: layer the elemental strike voice ON TOP of the weapon hit, per cowir-sfx's shape — the sword still sounds like a sword, the element rides over it. THIS site is basic attacks only; a PHYSICAL ability reaches the same cue from the block above the early-return, because the weapon strikes there too. A MAGIC ability still never does — it already played its own cast sound, so a Fire spell won't also fire strike_fire, which is the part of this note that is load-bearing.
	var weapon_element: String = _weapon_element_for(attacker)
	if weapon_element != "":
		SoundManager.play_strike_element(weapon_element)


func _spawn_elemental_indicator(target: Combatant, element: String, modifier: float) -> void:
	"""Spawn a floating WEAK!/RESIST!/IMMUNE! indicator above the damage number"""
	var text: String
	var color: Color
	if modifier == 0.0:
		text = "IMMUNE!"
		color = Color(0.7, 0.7, 0.7)  # Gray (colorblind-safe)
	elif modifier > 1.0:
		text = "WEAK!"
		# Tick 227: WEAK uses a color-blind aware palette. Default red sits in the red-green spectrum that deuteranopia/protanopia (~5% of males) struggles with; accessibility mode swaps to magenta which is distinguishable from blue RESIST, yellow crits, and cyan heals.
		color = _elem_weak_color()
	elif modifier < 1.0:
		text = "RESIST"
		color = Color(0.3, 0.5, 1.0)  # Blue (colorblind-safe)
	else:
		return

	var pos = _results_display._get_combatant_sprite_position(target)
	pos.y -= 30  # Offset above damage number
	# Tick 209: stagger so multi-element hits (formation combos, weakness chains) don't pile labels on top of each other.
	pos.y -= _count_recent_elem_indicators_near(pos) * ELEM_STAGGER_STEP

	# Pixel pass 2026-11-02: the same PixelText face as the damage numbers, so floating battle text is one family. Its
	# outline and drop shadow are baked into every glyph (the tick 218 contrast fix, now in pixels).
	var label := PixelText.new(text, DamageNumber.pixel_scale_for(2))
	label.modulate = color
	var half: Vector2 = Vector2(label.base_size() * label.pixel_scale) / 2.0
	pos = (pos + half).round()
	label.position = pos
	label.z_index = 100
	# Tick 209: tag for the stagger counter — bare Labels at BattleScene root would otherwise match generic Label checks.
	label.set_meta("elem_indicator", true)
	add_child(label)

	var tween = create_tween()
	tween.tween_method(func(y: float) -> void: _rise_on_whole_pixels(label, y), pos.y, pos.y - 30, 0.8)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tween.tween_callback(label.queue_free)


func _rise_on_whole_pixels(label: Node2D, y: float) -> void:
	if is_instance_valid(label):
		label.position.y = roundf(y)


# Tick 209: stagger constants for elemental indicator labels. Same insight as tick 205 (Toast) + tick 208 (damage popups), different node type.
const ELEM_STAGGER_STEP := 18.0
const ELEM_STAGGER_RADIUS_SQUARED := 40.0 * 40.0


# Tick 227/228: color-blind-aware WEAK indicator color via shared AccessibilityPalette util.
func _elem_weak_color() -> Color:
	return AccessibilityPalette.elem_weak()


# Tick 209: count live elemental-indicator labels near pos. Tagged via has_meta("elem_indicator") so we don't match unrelated Labels at BattleScene root.
func _count_recent_elem_indicators_near(pos: Vector2) -> int:
	var count: int = 0
	for child in get_children():
		if is_instance_valid(child) and child is PixelText and child.has_meta("elem_indicator"):
			if child.position.distance_squared_to(pos) < ELEM_STAGGER_RADIUS_SQUARED:
				count += 1
	return count


func _on_attack_missed(target: Combatant) -> void:
	_results_display.on_attack_missed(target)
	SoundManager.play_battle("attack_miss")
	# Dodge quip from the target (if party member dodged an enemy attack)
	if target in BattleManager.player_party:
		_try_combat_quip(DODGE_QUIPS, target)


func _on_hit_negated(target: Combatant, banner: String) -> void:
	if not is_instance_valid(_results_display):
		return
	_results_display.on_hit_negated(target, banner)
	SoundManager.play_battle("attack_miss")


## A boss drawing its breath is heard once, on the rising edge; the release keeps the signature's own cue.
func _on_boss_charge_sound(boss: Combatant, charging: bool) -> void:
	var own_cue := str(BattleManager._cadence_config(boss).get("charge_sfx", ""))
	if charging and own_cue != "":
		SoundManager.play_sequence_beat(own_cue)
	elif charging:
		SoundManager.play_battle(charge_cue_of(BattleManager._ultimate_ability_of(boss)))


## The gather cue an ultimate names for itself (boss_ultimate.charge_sfx), else the shared draw-in.
static func charge_cue_of(ability: Dictionary) -> String:
	var ult: Variant = ability.get("boss_ultimate", null)
	var key := str((ult as Dictionary).get("charge_sfx", "")) if ult is Dictionary else ""
	return key if key != "" else "boss_charge_gather"


## A stun or silence that breaks the charge: the gathered power snaps and spills.
func _on_boss_charge_broken(_boss: Combatant, _status: String) -> void:
	SoundManager.play_battle("boss_charge_broken")


## A cast that could not pay: the banner and cast_fizzle, never attack_miss (a fizzle is not a miss; sfx 23446).
func _on_cast_fizzled(caster: Combatant, banner: String) -> void:
	if is_instance_valid(_results_display):
		_results_display.on_hit_negated(caster, banner)
	SoundManager.play_battle("cast_fizzle")


## A status that failed to land: a soft glancing tink and a RESIST banner, never silence (struktured 2026-11-01).
func _on_status_resisted(target: Combatant, _effect: String) -> void:
	if is_instance_valid(_results_display):
		_results_display.on_hit_negated(target, "RESIST")
	SoundManager.play_battle("resist_deflect")
	_play_outcome_beat(FIZZLE_BEAT, target)


func _on_healing_done(target: Combatant, amount: int) -> void:
	_results_display.on_healing_done(target, amount)


func _on_mp_restored(target: Combatant, amount: int) -> void:
	_results_display.on_mp_restored(target, amount)


func _on_mp_drained(target: Combatant, amount: int) -> void:
	_results_display.on_mp_drained(target, amount)


## An AP grant pops RED and sounded like an HP heal. Its sibling _on_mp_restored plays nothing, so
## the green cue under a red popup was an oversight in 062e36e2, not a choice (cowir-sfx, verified).
func _on_ap_granted(target: Combatant, amount: int) -> void:
	## AP is not healing. 062e36e2 separated the POPUPS on struktured's ruling — "MP gains and
	## ability AP grants get their own popups (purple / red) — never healing_done's green" — and
	## gave the AP grant the HP heal CUE in the same commit. round_ap_gain is the cue the round's
	## own AP gain already uses; different moment, so no double-fire.
	_results_display.on_ap_granted(target, amount)
	SoundManager.play_battle("round_ap_gain")


## Tick 143: spawn floating damage/healing popups when poison /
## burn / regen ticks fire on a Combatant. Pre-fix only hp_changed
## emitted on these ticks, so the HP bar dropped but no number
## floated up — players couldn't see status effects ticking unless
## they watched the HP bar carefully. The `source` arg distinguishes
## the cause (could drive icon color/text in the future).
func _on_status_tick_damage(amount: int, _source: String, target: Combatant) -> void:
	if not is_instance_valid(target) or not is_instance_valid(_results_display):
		return
	_results_display.on_damage_dealt(target, amount, false)


func _on_status_tick_heal(amount: int, _source: String, target: Combatant) -> void:
	if not is_instance_valid(target) or not is_instance_valid(_results_display):
		return
	_results_display.on_healing_done(target, amount)


## Tier from the player's CHOSEN speed. Engine.time_scale has TWO writers with different meanings — the speed ladder (intent) and hitlag (an 80ms presentation effect writing 0.1) — so a live read during a crit reports FULL at every ladder speed. _hitlag_base_scale is the pre-hitlag value, which is the one a "how much presentation does the player want" question actually means.
func _intent_tier() -> BattleJuice.Tier:
	return BattleJuice.presentation_tier(_chosen_scale(), turbo_mode, autogrind_console_mode)


## Depth arithmetic only — split from _begin_hitlag so the nesting can be tested without a live tree.
func _hitlag_enter() -> void:
	if _hitlag_depth == 0:
		_hitlag_base_scale = Engine.time_scale
	_hitlag_depth += 1
	Engine.time_scale = HITLAG_SCALE


## Only the OUTERMOST hitlag restores; the inner one captured 0.1 as "normal" and pinned the fight there.
func _end_hitlag() -> void:
	if _hitlag_depth == 0:
		return
	_hitlag_depth -= 1
	if _hitlag_depth == 0:
		## ⛔ A PRESENTATION EFFECT MUST NOT OUTRANK AN INTENT EXPRESSED WHILE IT WAS RUNNING.
		## _set_battle_time_scale retargets this for the speed key ("else pressing X mid-crit reverts
		## to the old speed 80ms later") — but every EXTERNAL writer goes straight to Engine, and the
		## grind has five: GameLoop._stop_autogrind and the controller's start/stop/pause/resume.
		## Stop a grind inside the ~80ms wall-clock window after a crit and this put the battle speed
		## back on an engine the player had just returned to normal. If the scale is no longer ours,
		## somebody said something newer and it wins.
		if is_equal_approx(Engine.time_scale, HITLAG_SCALE):
			Engine.time_scale = _hitlag_base_scale


func _begin_hitlag(scaled_duration: float) -> void:
	_hitlag_enter()
	if not is_inside_tree():
		_end_hitlag()
		return
	var hitlag_tween := create_tween()
	hitlag_tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	hitlag_tween.tween_callback(_end_hitlag).set_delay(scaled_duration)


## Retarget the pending restore, else pressing X mid-crit reverts to the old speed 80ms later.
func _set_battle_time_scale(speed: float) -> void:
	_hitlag_base_scale = speed
	if _hitlag_depth == 0:
		Engine.time_scale = speed


func _crit_visual_burst(target: Combatant, _amount: int) -> void:
	"""Full critical hit visual package — screen flash, hitlag, sprite flash, banner"""
	# 1. Bright white-gold screen flash (more dramatic than normal hit)
	_flash_screen(Color(1.0, 0.95, 0.6, 0.5), 0.2)

	# 2. Hitlag — brief time freeze for impact (80ms at 10% speed)
	_begin_hitlag(0.008)
	var crit_sprite := _get_combatant_sprite(target)
	if crit_sprite:
		BattleJuice.punch_zoom(_stable_sprite_anchor(crit_sprite), 0.04, 0.18)

	# 3. Target sprite white flash
	var sprite = _get_combatant_sprite(target)
	if sprite and is_instance_valid(sprite):
		_crit_flash(sprite)

	# 4. "CRITICAL!" banner above target
	var pos = _results_display._get_combatant_sprite_position(target)
	if pos != Vector2.ZERO:
		_spawn_crit_banner(pos)


## The crit's white flash settles to the sprite's REST colour. It used to settle to whatever colour it found,
## so a second crit inside the first's 0.2 s captured the flash itself and stayed there.
func _crit_flash(sprite: Node2D) -> void:
	sprite.modulate = Color(3.0, 3.0, 3.0, 1.0)  # Bright white flash (HDR)
	var flash_tween = _flash_tween(sprite)
	flash_tween.tween_property(sprite, "modulate", rest_modulate(sprite), 0.15).set_delay(0.05)


var _crit_banner_frame: int = -1
var _crit_banner_spots: Dictionary = {}


const CRIT_BANNER_RISE := 30.0


## Over the target's own numbers at every text size: 70 px up was fitted to small text, and a phone drew the word on the number.
## x: where the word's top starts. y: where it drifts to. Under the number when there is no room above it (the back row at 200%).
func _crit_banner_path(pos: Vector2, height: float) -> Vector2:
	var ceiling: float = pos.y - 42.0
	var floor_y: float = pos.y
	for child in get_children():
		if child is DamageNumber and child.position.distance_to(pos) < 160.0 and absf(child.position.x - pos.x) <= 12.0:
			ceiling = minf(ceiling, child.highest_y())
			floor_y = maxf(floor_y, child.lowest_y())
	if ceiling - height >= 4.0:
		return Vector2(ceiling - height, ceiling - height - CRIT_BANNER_RISE)
	return Vector2(floor_y, floor_y + CRIT_BANNER_RISE)


func _spawn_crit_banner(pos: Vector2) -> void:
	"""Spawn a large 'CRITICAL!' text that scales up and fades"""
	# Two crits on one target in one frame drew the same word twice at the same spot.
	var spot := pos.round()
	if _crit_banner_frame != Engine.get_process_frames():
		_crit_banner_frame = Engine.get_process_frames()
		_crit_banner_spots.clear()
	if _crit_banner_spots.has(spot):
		return
	_crit_banner_spots[spot] = true
	var label = Label.new()
	label.text = "CRITICAL!"
	label.add_theme_font_size_override("font_size", TextScale.scaled(22))
	label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.1))
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_outline_color", Color(0.6, 0.2, 0.0))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.z_index = 110
	label.scale = Vector2(0.3, 0.3)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	var face: Font = label.get_theme_font("font")
	label.size = face.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(22)).ceil()
	label.pivot_offset = label.size / 2.0
	var path: Vector2 = _crit_banner_path(pos, label.size.y)
	label.position = Vector2(clampf(pos.x - label.size.x / 2.0, 4.0, maxf(4.0, get_viewport_rect().size.x - label.size.x - 4.0)), path.x)

	var tween = create_tween()
	# Pop in: scale 0.3 -> 1.2 -> 1.0
	tween.tween_property(label, "scale", Vector2(1.2, 1.2), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2(1.0, 1.0), 0.06)
	# Hold, then float up and fade
	tween.tween_property(label, "position:y", path.y, 0.6).set_delay(0.2)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.4).set_delay(0.4)
	tween.tween_callback(label.queue_free)


## True when the save-corruption "visual_glitch" effect is active. Static so the
## decision is unit-testable without standing up a whole BattleScene.
static func _corruption_glitch_active() -> bool:
	return "visual_glitch" in GameState.corruption_effects


## Save-corruption reality-stutter: a cosmetic chromatic magenta/cyan flash at
## the top of each round when visual_glitch is active. Purely visual — corruption
## you SEE, never a balance change. (GameState._apply_random_corruption_effect
## adds the effect; this is finally its runtime handler.)
func _on_round_started_corruption_glitch(_round_num: int) -> void:
	if not _corruption_glitch_active():
		return
	_flash_screen(Color(1.0, 0.15, 0.9, 0.16), 0.10)   # magenta
	_flash_screen(Color(0.15, 1.0, 0.95, 0.12), 0.14)  # cyan trail


func _flash_screen(color: Color, duration: float) -> void:
	"""Brief screen flash effect for impactful moments"""
	if _flashes_suppressed():
		return
	var key := color.to_html()
	var flash = _shared_flashes.get(key)
	if flash == null or not is_instance_valid(flash):
		flash = ColorRect.new()
		flash.set_anchors_preset(Control.PRESET_FULL_RECT)
		flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(flash)
		_shared_flashes[key] = flash
	flash.color = color
	flash.visible = true
	move_child(flash, -1)  # over whatever arrived since the last one, as a new rect was
	var running = flash.get_meta("fade") if flash.has_meta("fade") else null
	if running is Tween and (running as Tween).is_valid():
		(running as Tween).kill()
	var tween = create_tween()
	flash.set_meta("fade", tween)
	tween.tween_property(flash, "color:a", 0.0, duration)
	tween.tween_callback(flash.hide)


## One full-screen rect per flash colour, relit by the next flash. Each crit used to add its own, and a fast round stacked 14 of them (tools/battle_frame_cost.sh --grind).
var _shared_flashes: Dictionary = {}


func _on_battle_log_message(message: String) -> void:
	"""Display battle log message from BattleManager."""
	_record_log(message, not BattleManager.log_line_is_speech)


func _record_log(message: String, in_strip: bool) -> void:
	_log_history.append(message)
	if _log_history.size() > LOG_HISTORY_CAP:
		_log_history.pop_front()
	if in_strip and _log_strip != null and is_instance_valid(_log_strip):
		_log_strip.push(message)
	var full_log: RichTextLabel = _log_overlay.find_child("FullLogText", true, false) if _log_overlay and is_instance_valid(_log_overlay) else null
	if full_log:
		full_log.append_text(message + "\n")


## The full history: L, a pad's left stick click (battle_open_log), or a click on the strip.
func _toggle_log_overlay() -> void:
	if _log_overlay and is_instance_valid(_log_overlay):
		_log_overlay.queue_free()
		_log_overlay = null
		return
	_build_log_overlay()


func _build_log_overlay() -> void:
	var ui_root := get_node_or_null("UI")
	if not ui_root:
		return
	var overlay := FullLogView.new()
	overlay.name = "FullLogOverlay"
	overlay.close_requested.connect(_toggle_log_overlay)
	overlay.z_index = FullLogView.OVER_BATTLE_Z
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.0, 0.0, 0.0, 0.55)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(backdrop)

	var panel := PanelContainer.new()
	panel.name = "FullLogPanel"
	panel.custom_minimum_size = Vector2(760, 560)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.07, 0.06, 0.14, 0.97)
	panel_style.border_color = Color(0.5, 0.45, 0.75, 0.9)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(4)
	panel_style.content_margin_left = 14
	panel_style.content_margin_right = 14
	panel_style.content_margin_top = 10
	panel_style.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", panel_style)
	overlay.add_child(panel)

	var vbox := VBoxContainer.new()
	panel.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)
	var title := Label.new()
	title.name = "FullLogTitle"
	title.text = "BATTLE LOG"
	title.add_theme_font_size_override("font_size", TextScale.scaled(16))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_btn := Button.new()
	close_btn.name = "CloseButton"
	overlay.close_btn = close_btn  # it writes the caption, per device
	close_btn.add_theme_font_size_override("font_size", TextScale.scaled(16))
	close_btn.pressed.connect(_toggle_log_overlay)
	header.add_child(close_btn)

	var scroller := ScrollContainer.new()
	scroller.name = "FullLogScroll"
	scroller.custom_minimum_size = Vector2(0, 480)
	vbox.add_child(scroller)
	overlay.scroller = scroller
	var full_log := RichTextLabel.new()
	full_log.name = "FullLogText"
	full_log.bbcode_enabled = true
	full_log.fit_content = true
	full_log.custom_minimum_size = Vector2(720, 0)
	full_log.add_theme_font_size_override("normal_font_size", TextScale.scaled(16))
	full_log.add_theme_font_size_override("bold_font_size", TextScale.scaled(16))
	full_log.text = "\n".join(_log_history)
	scroller.add_child(full_log)

	ui_root.add_child(overlay)
	panel.reset_size()
	panel.position = ((get_viewport_rect().size - panel.size) / 2.0).max(Vector2.ZERO)  # centred on its grown size, not the 760x560 floor
	_log_overlay = overlay
	await get_tree().process_frame
	if is_instance_valid(scroller) and is_instance_valid(full_log):
		scroller.scroll_vertical = int(full_log.get_content_height())


## Trust option (a): BM opens a short window before AI takes over on a
## player-trusted PC. The visible cue is BM's log line AND the TrustTurnPill over the member (2026-11-05);
## input capture lives in _input's ui_cancel guard so cancel during the window claims the turn.
func _on_trust_interrupt_window_opened(pc: Combatant, seconds: float) -> void:
	_clear_trust_pill()
	SoundManager.play_ui("trust_window_open")  # the cue sounds even when the member has no sprite to hang the pill on
	var sprite: Node2D = _get_combatant_sprite(pc)
	if sprite == null or not is_instance_valid(sprite):
		return
	var head: Vector2 = _stable_sprite_anchor(sprite)
	if sprite is AnimatedSprite2D:
		head.y -= BattleSpeechBubble.head_lift(sprite)
		head.x += BattleSpeechBubble.head_dx(sprite)
	_trust_pill = TrustTurnPill.show_over(self, head, BattleManager._trust_interrupt_token(), seconds, _trust_pill_keep_out(), BattleManager.trust_window_time_left)


func _on_trust_interrupt_window_closed(_pc: Combatant, _interrupted: bool) -> void:
	_clear_trust_pill()


## What the pill must not cover: the open command menu and its tooltip (the bubbles' own list) and the live bubbles.
func _trust_pill_keep_out() -> Array:
	var out: Array = _bubble_keep_out_rects()
	for e in BattleSpeechBubble._live:
		var b = e.get("bubble")
		if is_instance_valid(b) and b is Control and (b as Control).is_visible_in_tree():
			out.append((b as Control).get_global_rect())
	return out


func _clear_trust_pill() -> void:
	if _trust_pill != null and is_instance_valid(_trust_pill):
		_trust_pill.queue_free()
	_trust_pill = null


func _on_advance_trash_talk(combatant: Combatant, line: String) -> void:
	"""Show a brief cocky one-liner before a big Advance combo, and voice it when a clip exists."""
	if turbo_mode:
		return
	var sprite = _get_combatant_sprite(combatant)
	if sprite and is_instance_valid(sprite):
		_spawn_quip_bubble(sprite, combatant.combatant_name, line, _get_job_quip_color(combatant))
	log_aside('[color=yellow]%s: "%s"[/color]' % [combatant.combatant_name, line])
	_voice_advance_trash_talk(combatant, line)


## Prerendered play_voiced_line only: live TTS is already skipped on web by VoiceService,
## and a second bark must not cut a line or a boss that's already speaking.
func _voice_advance_trash_talk(combatant: Combatant, line: String) -> void:
	if autogrind_console_mode or SoundManager == null or line.strip_edges() == "":
		return
	if SoundManager.is_voiced_line_playing() or (SoundManager._voice_player != null and SoundManager._voice_player.playing):
		return
	var speaker: String = BattleManager.advance_trash_talk_speaker(combatant)
	if speaker == "":
		return
	var sec: float = SoundManager.play_voiced_line(speaker, line, self)
	if sec > 0.0 and BattleManager != null:
		BattleManager.presentation_hold = maxf(BattleManager.presentation_hold, sec * Engine.time_scale)


## Tick 122: party combat dialogue lines (turn_start/low_hp/big_hit_taken/
## used_signature_ability/victory). BattleManager._emit_party_line emits
## both this signal AND a battle_log_message, so the log retains the line
## as text scrollback while the bubble plays over the sprite. The
## quip-bubble code auto-suppresses at turbo / 4x+ / autogrind console.
func _on_party_combat_line(combatant: Combatant, line: String, voice_trigger: String = "") -> void:
	if turbo_mode:
		return
	var sprite = _get_combatant_sprite(combatant)
	if sprite and is_instance_valid(sprite):
		# msg 2105: voice key derived as voice_<job>_<trigger>; manifest-gated
		# in SoundManager (silent skip when the voice pack isn't authored).
		var audio_key: String = ""
		var voice_stream: AudioStream = null
		if voice_trigger.begins_with("pool:"):
			voice_stream = VoicePool.claim_stream(voice_trigger)
		elif voice_trigger != "" and combatant.job is Dictionary:
			var job_id: String = str(combatant.job.get("id", ""))
			if job_id != "":
				audio_key = "voice_%s_%s" % [job_id, voice_trigger]
		_spawn_quip_bubble(sprite, combatant.combatant_name, line, _get_job_quip_color(combatant), 2.0, audio_key, voice_stream)


## A wipe barks only when no last words will follow on the same line player (cowir-ai 21120: a boss never speaks twice).
func _wipe_bark() -> void:
	if _boss_beat_expected():
		return
	_boss_bark(_boss_combatant(), "party_wipe")


## A boss's short voiced bark; silent at 4x/turbo, over a scripted line or a bubble, or inside the cooldown.
func _boss_bark(boss: Node, trigger: String) -> void:
	if boss == null or not is_instance_valid(boss) or not boss.has_meta("is_boss"):
		return
	if not _boss_bark_allowed():
		return
	var line: String = _boss_barks.pick(str(boss.get_meta("monster_type", "")), trigger, Time.get_ticks_msec())
	if line != "":
		SoundManager.play_voiced_line(boss.combatant_name, line, self)


## Whether a boss may bark aloud now: never in turbo or the grind console, over a scripted line, a bubble or another voice.
func _boss_bark_allowed() -> bool:
	var bubble_up := false
	for b in BattleSpeechBubble._live:
		if is_instance_valid(b):
			bubble_up = true
			break
	var blocked: bool = (_battle_dialogue != null and is_instance_valid(_battle_dialogue) and _battle_dialogue.visible) \
			or bubble_up or SoundManager.is_voiced_line_playing() or SoundManager._voice_player.playing
	return BossBarks.allowed(Engine.time_scale, turbo_mode or autogrind_console_mode, blocked)


## A cadence boss's authored charge/break bark is voiced when a recording exists; the bubble follows on boss_taunt.
func _on_boss_cadence_bark(boss: Combatant, line: String) -> void:
	if boss == null or not is_instance_valid(boss):
		return
	_speak_boss_line(boss, line)


## Speaks a boss line aloud when it has a recording and nothing else holds the voice; the bubble follows a taunt either way.
func _speak_boss_line(boss: Combatant, line: String) -> void:
	if not _boss_bark_allowed():
		return
	# A signature line is authored as Name: '...' and recorded as its words; the bubble strips the same wrapper.
	SoundManager.play_voiced_line(boss.combatant_name, DialoguePrompts.spoken_line(line), self)


# ── Wave E — Boss dialogue surface ───────────────────────────────────────────

func _on_boss_taunt(boss: Combatant, line: String) -> void:
	"""Show a non-blocking taunt bubble above the boss sprite. Reuses the
	existing _spawn_quip_bubble infrastructure (Option A — non-blocking
	autodismiss; preferred over CutsceneDialogue for mid-battle interrupts
	per Wave E plan)."""
	if turbo_mode:
		return
	if not is_instance_valid(boss):
		return
	# Look up the enemy sprite (enemy_party indexing matches enemy_sprite_nodes).
	var sprite: Node2D = null
	var idx = test_enemies.find(boss)
	if idx >= 0 and idx < enemy_sprite_nodes.size():
		sprite = enemy_sprite_nodes[idx]
	if sprite == null or not is_instance_valid(sprite):
		return
	# Before the bubble: a live bubble blocks the voice, and a charge bark already speaking this line keeps it.
	_speak_boss_line(boss, line)
	# Crimson border distinguishes boss taunts from party quips.
	_spawn_quip_bubble(sprite, boss.combatant_name, DialoguePrompts.spoken_line(line), Color(0.95, 0.25, 0.25), 2.5)


func _on_boss_jailbreak_landed(_boss: Combatant, _vulnerability_id: String, _consequence: Dictionary) -> void:
	"""Diegetic '⚠ DIRECTIVE OVERRIDE ACCEPTED' banner. Non-blocking
	autodismiss via tween. Triggered after BattleManager has already
	applied the consequence — this is purely visual feedback."""
	_show_address_banner("⚠ DIRECTIVE OVERRIDE ACCEPTED")


func _on_boss_gloat_line(text: String, is_victory: bool) -> void:
	"""Wave G — surface the end-of-fight boss gloat in the battle log. The boss
	(victory) or the party (defeat) may already be dead, so the sprite-bubble
	path is unreliable here — the log is the dependable display surface, sitting
	right alongside the VICTORY/DEFEAT banner. LLM-narrated when available,
	scripted-pool fallback otherwise; this handler treats both identically."""
	if text.strip_edges() == "":
		return
	# Crimson for a triumphant boss gloat (party wiped); muted gold for a boss
	# conceding in defeat (party won). Both are tagged so the line reads as the
	# boss speaking, not narration.
	var color: String = "#cc4444" if not is_victory else "#d8b860"
	log_aside('[color=%s]%s: "%s"[/color]' % [color, _gloat_speaker_name(is_victory), DialoguePrompts.spoken_line(text)])
	_gloat_line = {"text": text, "is_victory": is_victory}
	_start_gloat_voice(text, is_victory)


## GameLoop holds its confirm and retry flows on this, so the boss's line is never skipped by the rewards or the game over.
func is_holding_for_boss_beat() -> bool:
	return _holding_for_boss_beat


## The SELECTED speed, not Engine.time_scale: hitlag around the killing blow would read as slow and show a beat at 4x.
func _boss_beat_suppressed() -> bool:
	return turbo_mode or autogrind_console_mode or BATTLE_SPEEDS[_battle_speed_index] >= 1.0


## A beat will run: not suppressed, and a line is either here already or on its way.
func _boss_beat_expected() -> bool:
	if _boss_beat_suppressed():
		return false
	return not _gloat_line.is_empty() or BattleManager.boss_gloat_pending


func _boss_beat_automated() -> bool:
	if autogrind_console_mode:
		return true
	for member in party_members:
		if is_instance_valid(member) and AutobattleSystem.is_autobattle_enabled(member.combatant_name.to_lower().replace(" ", "_")):
			return true
	return false


## Every wait in here is wall-clock (ticks), bounded, and checks the scene is still in the tree.
func _play_boss_beat(is_victory: bool) -> void:
	if not _boss_beat_expected():
		return
	## Set BEFORE the first await, so GameLoop's first poll sees it whichever battle_ended handler ran first.
	_holding_for_boss_beat = true
	var arrive_ms: int = int((BattleManager.GLOAT_WAIT_SEC + BOSS_BEAT_ARRIVAL_SLACK_SEC) * 1000.0)
	var t0: int = Time.get_ticks_msec()
	while _gloat_line.is_empty() and Time.get_ticks_msec() - t0 < arrive_ms:
		if not is_inside_tree():
			_holding_for_boss_beat = false
			return
		await get_tree().process_frame
	if _gloat_line.is_empty() or bool(_gloat_line.get("is_victory", not is_victory)) != is_victory \
			or _battle_dialogue == null or not is_instance_valid(_battle_dialogue) or not is_inside_tree():
		_holding_for_boss_beat = false
		return
	var cap_ms: int = int((BOSS_BEAT_AUTO_DISMISS_SEC if _boss_beat_automated() else BOSS_BEAT_READ_CAP_SEC) * 1000.0)
	## An authored defeat dialogue may still be up; the last words wait their turn rather than replacing it.
	var q0: int = Time.get_ticks_msec()
	while _battle_dialogue.visible and Time.get_ticks_msec() - q0 < cap_ms and is_inside_tree():
		await get_tree().process_frame
	if not is_inside_tree():
		_holding_for_boss_beat = false
		return
	var spoken: String = DialoguePrompts.spoken_line(str(_gloat_line.get("text", "")))
	var live_voice: AudioStream = null
	if bool(_gloat_voice.get("done", false)):
		live_voice = _gloat_voice.get("stream")
		_gloat_voice = {}
	_battle_dialogue.show_boss_last_words(_gloat_speaker_name(is_victory), spoken, _boss_monster_id(), live_voice)
	await _hold_beat_dialogue()
	## Whatever is still synthesizing is abandoned with the line, so it can never speak over what comes next.
	_drop_gloat_voice()
	_holding_for_boss_beat = false


func _finish_victory_after_boss_beat() -> void:
	await _play_boss_beat(true)
	if not is_inside_tree():
		return
	await _play_deferred_defeat_scene()
	if not is_inside_tree():
		return
	if _victory_banner_up():
		_results_after_victory_banners()
		return
	_show_victory_quip()
	_show_victory_results()


## struktured 2026-11-28: AUTO-BATTLE!/ONE-SHOT! play full size first and the results arrive after they fade (they overlapped the cards).
## Signal-driven, not a frame poll: a scene freed mid-banner drops these connections, so nothing resumes on a gone instance (.855 GONE).
func _results_after_victory_banners() -> void:
	## The same hold GameLoop's confirm waits on, so a press cannot skip past the rewards before they are drawn.
	_holding_for_boss_beat = true
	_victory_results_waiting = true
	for n in VICTORY_BANNER_NODES:
		var f := get_node_or_null(n)
		if f != null and is_instance_valid(f):
			f.tree_exited.connect(_release_victory_results.bind(false), CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	var cap_s: float = VICTORY_BANNER_SEC / _victory_banner_speed() + 1.0
	get_tree().create_timer(cap_s, true, false, true).timeout.connect(_release_victory_results.bind(true))


func _release_victory_results(forced: bool) -> void:
	if not _victory_results_waiting or not is_inside_tree() or is_queued_for_deletion():
		return
	if _victory_banner_up() and not forced:
		return
	_victory_results_waiting = false
	_holding_for_boss_beat = false
	_show_victory_quip()
	_show_victory_results()


## Slow combat should not stretch a bonus announcement to almost eleven seconds.
## Keep faster settings and use the same clock for the flash, text and safety timeout.
func _victory_banner_speed() -> float:
	return maxf(1.0, Engine.time_scale)


func _banner_tween(banner: Control) -> Tween:
	return banner.create_tween().set_ignore_time_scale(true).set_speed_scale(_victory_banner_speed())


## A stacked pair advances together, after both bonuses have appeared. The normal
## tree_exited callbacks open the cards, which still require their own confirmation.
func _advance_victory_banners() -> void:
	var banners: Array[Node] = []
	for banner_name in VICTORY_BANNER_NODES:
		var banner := get_node_or_null(banner_name)
		if banner == null:
			continue
		if not banner.has_meta("bonus_visible"):
			return
		banners.append(banner)
	for banner in banners:
		banner.queue_free()


func _victory_banner_up() -> bool:
	for n in VICTORY_BANNER_NODES:
		var f := get_node_or_null(n)
		if f != null and is_instance_valid(f) and f.is_inside_tree() and not f.is_queued_for_deletion():
			return true
	return false


## Tick 428's authored defeat scene. It used to show at once and the last words queued behind it, so a boss that had just
## "shattered into dust" then spoke. When a beat will play, the scene waits for it; otherwise it shows now, as it always did.
func _stage_defeat_scene(victory: bool) -> void:
	if not (victory and not _boss_defeat_spoken and _boss_dialogue_data.has("defeat") and _boss_dialogue_data["defeat"].size() > 0):
		return
	_boss_defeat_spoken = true
	var speaker: Node = _boss_combatant()
	var boss_name: String = speaker.combatant_name if speaker else "Boss"
	if _boss_beat_expected():
		_deferred_defeat_scene = {"speaker": boss_name, "lines": _boss_dialogue_data["defeat"]}
		return
	if _battle_dialogue and _battle_dialogue.has_method("show_boss_intro"):
		_show_boss_dialogue(boss_name, _boss_dialogue_data["defeat"])


## Plays the held scene with the same bounds as the beat, and keeps GameLoop held across it so the rewards wait too.
func _play_deferred_defeat_scene() -> void:
	if _deferred_defeat_scene.is_empty():
		return
	var scene_data: Dictionary = _deferred_defeat_scene
	_deferred_defeat_scene = {}
	if _battle_dialogue == null or not is_instance_valid(_battle_dialogue):
		return
	## Set before the first await, in the same frame the beat released, so GameLoop never sees a gap.
	_holding_for_boss_beat = true
	_show_boss_dialogue(str(scene_data["speaker"]), scene_data["lines"])
	await _hold_beat_dialogue()
	_holding_for_boss_beat = false


## A cast boss's LLM last words are spoken by its live voice; a recorded clip for the same text outranks it.
func _gloat_voice_wanted(boss_id: String, speaker: String, spoken: String) -> bool:
	if boss_id == "" or spoken.strip_edges() == "" or VoiceService == null or VoiceService.is_web:
		return false
	if not bool(GameState.get("tts_live_enabled")) or VoiceService.voice_for(boss_id).is_empty():
		return false
	return VoiceService.is_live_ready() and SoundManager.voiced_line_clip(speaker, spoken) == ""


## Chosen once, at the first emit: a later line for the same fight never starts a second voice.
func _start_gloat_voice(text: String, is_victory: bool) -> void:
	if not _gloat_voice.is_empty() or not _boss_beat_expected():
		return
	var spoken: String = DialoguePrompts.spoken_line(text)
	var boss_id: String = _boss_monster_id()
	if not _gloat_voice_wanted(boss_id, _gloat_speaker_name(is_victory), spoken):
		return
	_gloat_voice = {"text": spoken, "stream": null, "done": false}
	_synthesize_into(_gloat_voice, boss_id, spoken)


## Static, so a battle freed mid-synthesis has no instance for the await to resume into.
static func _synthesize_into(job: Dictionary, speaker_id: String, text: String) -> void:
	job["stream"] = await VoiceService.synthesize(speaker_id, text, GLOAT_VOICE_TIMEOUT_SEC, job)
	job["done"] = true


## Manual: the player reads, up to READ_CAP. Automated: each line holds until its voice is done, then moves on.
func _hold_beat_dialogue() -> void:
	var automated: bool = _boss_beat_automated()
	var s0: int = Time.get_ticks_msec()
	var line: int = -1
	var line_t0: int = s0
	while _battle_dialogue.visible and Time.get_ticks_msec() - s0 < int(BOSS_BEAT_READ_CAP_SEC * 1000.0) and is_inside_tree():
		_join_or_drop_gloat_voice(s0)
		if automated:
			var now: int = Time.get_ticks_msec()
			if _battle_dialogue.line_index() != line:
				line = _battle_dialogue.line_index()
				line_t0 = now
			if _gloat_voice.is_empty() and now >= beat_line_deadline_ms(line_t0, _battle_dialogue.line_voice_end_msec()):
				_battle_dialogue.next_line()
		await get_tree().process_frame
	if is_instance_valid(_battle_dialogue) and _battle_dialogue.visible:
		_battle_dialogue.dismiss()


## A voice that finishes inside the window joins the last words on screen; past it, or once the line moved on, it is dropped.
func _join_or_drop_gloat_voice(shown_at: int) -> void:
	if _gloat_voice.is_empty():
		return
	var in_window: bool = Time.get_ticks_msec() - shown_at < int(BOSS_BEAT_LIVE_VOICE_JOIN_SEC * 1000.0)
	if not bool(_gloat_voice["done"]) and in_window:
		return
	if bool(_gloat_voice["done"]) and in_window and _battle_dialogue.line_index() == 0:
		_battle_dialogue.join_live_voice(_gloat_voice.get("stream"))
	_drop_gloat_voice()


## Forgets the live voice, and cancels a running synthesis so the party's voice pool is no longer held behind it.
func _drop_gloat_voice() -> void:
	if not _gloat_voice.is_empty() and not bool(_gloat_voice.get("done", false)):
		_gloat_voice["cancel"] = true
	_gloat_voice = {}


## When an automated line may move on: the read floor after it appeared, or its voice's end plus slack when later.
static func beat_line_deadline_ms(line_t0: int, voice_end_ms: int) -> int:
	var deadline: int = line_t0 + int(BOSS_BEAT_AUTO_DISMISS_SEC * 1000.0)
	if voice_end_ms > 0:
		deadline = maxi(deadline, voice_end_ms + int(BOSS_BEAT_VOICE_SLACK_SEC * 1000.0))
	return deadline


func _gloat_speaker_name(_is_victory: bool) -> String:
	"""Best-effort boss display name for the gloat log line. Reads from the live
	boss combatant if one is still around; falls back to a neutral label."""
	var lead: Node = _lead_boss()
	if lead and str(lead.combatant_name) != "":
		return lead.combatant_name
	return "The Boss"


## The banner's top: 60 px, or 6 px under the turn strip when a wrapped turn line has grown it past that.
func banner_top() -> float:
	var top := 60.0
	var strip := get_node_or_null("UI/TurnInfoPanel") as Control
	if strip != null and strip.is_visible_in_tree():
		top = maxf(top, strip.get_global_rect().end.y + 6.0)
	return top


## Centred on the screen while that is clear, else moved off the enemy and party panels, else wrapped to the room between them:
## at 200% "…plays the guitar!" ended under the PARTY panel (cowir-cutscenes 38737).
const SIDE_PANEL_GAP := 8.0

func _fit_between_the_side_panels(panel: PanelContainer, label: Label) -> void:
	var left := 16.0
	var right: float = size.x - 16.0
	var foes := get_node_or_null("UI/EnemyStatusPanel") as Control
	if foes != null and foes.is_visible_in_tree():
		left = maxf(left, foes.get_global_rect().end.x + SIDE_PANEL_GAP)
	var party := get_node_or_null("UI/PartyStatusPanel") as Control
	if party != null and party.is_visible_in_tree():
		right = minf(right, party.get_global_rect().position.x - SIDE_PANEL_GAP)
	panel.reset_size()
	if panel.size.x > right - left:
		var room: float = right - left - panel.get_theme_stylebox("panel").get_minimum_size().x
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size = Vector2(room, label.get_theme_font("font").get_multiline_string_size(label.text,
			HORIZONTAL_ALIGNMENT_CENTER, room, label.get_theme_font_size("font_size")).y)
		panel.reset_size()
	panel.position.x = clampf((size.x - panel.size.x) * 0.5, left, maxf(left, right - panel.size.x))


func _show_address_banner(text: String) -> void:
	"""Spawns a transient banner Label centered at the top of the viewport,
	fades in/holds/fades out via create_tween. Suppressed during turbo /
	autogrind console (no-op for headless tests)."""
	if turbo_mode or autogrind_console_mode:
		return
	if not is_inside_tree():
		return
	var panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.08, 0.92)
	style.border_color = Color(1.0, 0.85, 0.2)
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_width_left = 2
	style.border_width_right = 2
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	var label = Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	label.add_theme_font_size_override("font_size", TextScale.scaled(18))
	panel.add_child(label)
	# Anchor at top-center.
	panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	## Grow BOTH before any size is set: the label measures off-tree, so a wider face clamped the box END-ward at `size =`.
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var banner_w: float = maxf(300.0, panel.get_combined_minimum_size().x)
	panel.offset_left = -banner_w * 0.5
	panel.offset_right = banner_w * 0.5
	panel.offset_top = banner_top()
	panel.modulate = Color(1, 1, 1, 0)
	panel.z_index = 200
	add_child(panel)
	var tween = create_tween()
	tween.set_parallel(false)
	tween.tween_property(panel, "modulate:a", 1.0, 0.18)
	tween.tween_interval(1.6)
	tween.tween_property(panel, "modulate:a", 0.0, 0.35)
	tween.tween_callback(panel.queue_free)


## The lowest y a bubble may rise to: the round banner's bottom as it is NOW (it wraps to two lines at large Text Sizes).
func bubble_ceiling_y() -> float:
	var banner: Control = turn_info.get_parent() as Control if turn_info else null
	return banner.get_global_rect().end.y + 6.0 if banner and banner.is_visible_in_tree() else BattleSpeechBubble.TOP_MARGIN


func _spawn_quip_bubble(sprite: Node2D, speaker_name: String, line: String, border_color: Color = Color(1.0, 0.85, 0.2), hold_time: float = 1.5, audio_key: String = "", voice_stream: AudioStream = null) -> void:
	"""Speech bubble above a sprite — party lines, boss taunts, quips, trash talk.
	Delegates to BattleSpeechBubble (playtest brief msg 2101): viewport-clamped
	out of the top-right party-panel column, suppressed only at 4x+ (pre-fix
	2x+ silently hid ALL bubbles for anyone playing at 2x battle speed — the
	"I can't see the text" playtest complaint), hold scaled by time_scale,
	optional audio_key voice hook for phase-2 voice acting."""
	if turbo_mode or autogrind_console_mode:
		return
	if sprite == null or not is_instance_valid(sprite):
		return
	# 2026-07-16 smoke: victory quips ("Too easy.") rendered OVER the results panel's EXP rows — suppress bubbles while VictoryResults is up; the line still lands in the battle log.
	if get_node_or_null("VictoryResults") != null:
		return
	# 2026-07-15 playtest: bubbles anchored at sprite CENTER — mid-body on a 300px monster, covering its head and drifting into the command menu. Anchor above the head instead, biased left for enemies (left half of screen) so wide bubbles stay clear of the center menu.
	var anchor: Vector2 = sprite.global_position
	# struktured playtest 2026-08-29 "not quite aligned to who says them": a speaker mid-lunge has MOVED, so global_position is its transient spot, not where the character sits.
	if sprite.has_meta("home_position"):
		var home = sprite.get_meta("home_position")
		if home is Vector2:
			anchor += (home - sprite.position)
	var half_w: float = 0.0
	if sprite is AnimatedSprite2D:
		var anim_sprite: AnimatedSprite2D = sprite
		if anim_sprite.sprite_frames and anim_sprite.sprite_frames.has_animation(anim_sprite.animation):
			var tex: Texture2D = anim_sprite.sprite_frames.get_frame_texture(anim_sprite.animation, anim_sprite.frame)
			if tex:
				# To the HEAD, not the frame's centre or the figure's top: a staff or instrument raised beside it put the Cleric's bubble over her staff (struktured 2026-10-31).
				anchor.y -= BattleSpeechBubble.head_lift(sprite)
				anchor.x += BattleSpeechBubble.head_dx(sprite)
				half_w = tex.get_width() * absf(anim_sprite.scale.x) * 0.5
	var vp_w: float = get_viewport_rect().size.x
	# struktured playtest 2026-08-22 "style the bubble away from them": the old always-left nudge still CENTRED the bubble on the anchor, so it sat on the speaker. Offset to a side instead — right for left-half speakers, left for right-half ones so it stays off the party panel; BattleSpeechBubble flips if the clamp would re-cover them.
	var prefer_right: bool = anchor.x < vp_w * 0.5
	# The top party slot's head is above the old 48px clamp, and clamped bubbles covered the SELECT banner (store capture v3.33.345) — ceiling is the banner's real bottom.
	var ceiling: float = bubble_ceiling_y()
	var bubble := BattleSpeechBubble.spawn(self, anchor, speaker_name, line, border_color, hold_time, audio_key, prefer_right, half_w, ceiling, _bubble_keep_out_with_tips, voice_stream)
	if bubble != null:
		bubble.watch_ceiling(bubble_ceiling_y)


func _bubble_and_log_rects() -> Array:
	var covers: Array = []
	## Plates draw above the UI, so an open full log had SLIME and BAT written across its lines.
	if _log_overlay != null and is_instance_valid(_log_overlay) and not _log_overlay.is_queued_for_deletion():
		covers.append(_log_overlay.get_global_rect())
	for child in get_children():
		if child is BattleSpeechBubble and not child.is_queued_for_deletion():
			var drawn: Rect2 = (child as BattleSpeechBubble).drawn_rect()
			if drawn.has_area():
				covers.append(drawn)
	return covers


## Screen rects a bubble must slide past: the open command menu, its submenus and tooltip (siblings under this scene, not children).
## The lowest y a battle menu may reach: just above the hint bar when it shows, else the screen's bottom margin.
func menu_floor_y() -> float:
	var hint := get_node_or_null("UI/InputHintBar") as Control
	if hint and hint.is_visible_in_tree():
		if _log_strip != null and is_instance_valid(_log_strip) and _log_strip.visible and _log_strip.keeps_its_place_under_a_menu():
			return _log_strip.rect_for(true).position.y - 4.0
		return hint.get_global_rect().position.y - 4.0
	return get_viewport_rect().size.y - 10.0


## A name tag under an open menu reads through its translucent face as a stray word on a row (200% frame, cowir-main 26666).
## A drawn speech bubble hides one the same way: a plate sits where the next speaker down puts its bubble (cowir-adhoc 200%).
func _hide_name_plates_under_menus() -> void:
	var covers := _bubble_and_log_rects()
	var menus: Array = _bubble_keep_out_rects()
	## A tip's face is 92% opaque, so "Rogue uses Steal!" read through its sentences (cowir-music late_tip_200.png).
	menus.append_array(_open_hint_rects())
	if _log_strip != null and is_instance_valid(_log_strip):
		_log_strip.yield_to(menus + covers)
	_fade_round_banner_under(menus)
	menus.append_array(covers)
	_settle_enemy_names(menus)
	for group in [enemy_sprite_nodes, party_sprite_nodes]:
		for sprite in group:
			if not is_instance_valid(sprite):
				continue
			# The label is a wide centred box, the plate is text-sized: cover-test the plate and fade both, or the text hides and an empty plate stays.
			var label := sprite.get_node_or_null("NameLabel") as Control
			var plate := sprite.get_node_or_null("NamePlate") as Control
			if label == null and plate == null:
				continue
			var probe: Control = plate if plate != null else label
			if group != enemy_sprite_nodes:
				_lift_name_above_strip(sprite, label, plate, probe)
			var rect: Rect2 = probe.get_global_transform() * Rect2(Vector2.ZERO, probe.size)
			var pop_in = sprite.get_meta("pop_in_tween") if sprite.has_meta("pop_in_tween") else null
			## A summon's name grows with it and lay across a neighbour's on the way: "CAVE RAT B" over "CAVE RAT A".
			var covered: bool = pop_in is Tween and (pop_in as Tween).is_valid()
			for m in menus:
				if m is Rect2 and (m as Rect2).intersects(rect):
					covered = true
					break
			var a := 0.0 if covered else 1.0
			if label != null:
				label.self_modulate.a = a
			if plate != null:
				plate.self_modulate.a = a



## Enemy names lifted off the log strip could land on the name above (200% slime/bat/goblin: SLIME over BAT and its HP bar).
## Settled lowest first: a tag that overlaps one already placed moves the least way that is clear (up, left, right or down), with its
## HP bar, and never under an open menu: players read names while choosing (cowir-main 41646). No clear spot: it stays.
func _settle_enemy_names(covers: Array = []) -> void:
	var rows: Array = []
	for sprite in enemy_sprite_nodes:
		if not is_instance_valid(sprite):
			continue
		var label := sprite.get_node_or_null("NameLabel") as Control
		var plate := sprite.get_node_or_null("NamePlate") as Control
		if label == null and plate == null:
			continue
		var probe: Control = plate if plate != null else label
		_lift_name_above_strip(sprite, label, plate, probe)
		var movers: Array = [label, plate]
		for bars in _enemy_hp_bars.values():  # by the bar's own sprite: the combatant lookup can name another foe
			for key in ["bar_bg", "bar_trail", "bar_fill"]:
				var b = bars.get(key) if bars is Dictionary else null
				if b is Control and is_instance_valid(b) and (b as Control).get_parent() == sprite:
					movers.append(b)
		var was := Vector2(float(probe.get_meta(&"stack_shift", 0.0)), -float(probe.get_meta(&"stack_lift", 0.0)))
		var foot: Rect2 = probe.get_global_transform() * Rect2(Vector2.ZERO, probe.size)
		for m in movers:
			if m != null and m != probe and m != label:
				foot = foot.merge((m as Control).get_global_transform() * Rect2(Vector2.ZERO, (m as Control).size))
		foot.position -= was
		rows.append([sprite, probe, movers, foot, was])
	rows.sort_custom(func(a, b) -> bool: return (a[3] as Rect2).end.y > (b[3] as Rect2).end.y)
	var screen := get_viewport_rect() if is_inside_tree() else Rect2(0, 0, 1280, 720)
	if _log_strip != null and is_instance_valid(_log_strip) and _log_strip.visible:
		screen.size.y = minf(screen.size.y, _log_strip.highest_top() - screen.position.y)  # a name is never moved behind the strip
	var placed: Array = []
	for row in rows:
		var foot: Rect2 = row[3]
		var want := _clear_offset_for_name(foot, placed, covers, screen)
		var sprite: Node2D = row[0]
		var sc: Vector2 = sprite.global_scale.abs()
		var was: Vector2 = row[4]
		if sc.x > 0.0 and sc.y > 0.0 and not want.is_equal_approx(was):
			for m in row[2]:
				if m != null:
					(m as Control).position += (want - was) / sc
			(row[1] as Control).set_meta(&"stack_shift", want.x)
			(row[1] as Control).set_meta(&"stack_lift", -want.y)
		foot.position += want
		placed.append(foot)


## The smallest move that takes `foot` off every placed tag without landing under a cover or off screen; ZERO if it is clear or none is.
func _clear_offset_for_name(foot: Rect2, placed: Array, covers: Array, screen: Rect2) -> Vector2:
	var hit: Rect2 = Rect2()
	var hits := false
	for p in placed:
		if (p as Rect2).intersects(foot):
			hit = p
			hits = true
			break
	if not hits:
		return Vector2.ZERO
	var g := ENEMY_NAME_STACK_GAP
	var tries: Array = [Vector2(0, hit.position.y - foot.end.y - g), Vector2(hit.position.x - foot.end.x - g, 0),
		Vector2(hit.end.x - foot.position.x + g, 0), Vector2(0, hit.end.y - foot.position.y + g)]
	tries.sort_custom(func(a, b) -> bool: return (a as Vector2).length() < (b as Vector2).length())
	for d in tries:
		var at := foot
		at.position += d
		if not screen.encloses(at):
			continue
		var ok := true
		for r in placed + covers:
			if r is Rect2 and (r as Rect2).intersects(at):
				ok = false
				break
		if ok:
			return d
	return Vector2.ZERO


const ENEMY_NAME_STACK_GAP := 2.0


## The panels of the tutorial hints open on this screen now.
func _open_hint_rects() -> Array:
	var out: Array = []
	if not is_inside_tree():
		return out
	for h in get_tree().get_nodes_in_group(Toast.HINT_GROUP):
		if h is CanvasLayer and (h as CanvasLayer).visible and h.has_method("panel_rect") and h.get_viewport() == get_viewport():
			var r: Rect2 = h.panel_rect()
			if r.has_area():
				out.append(r)
	return out

## At 150/200% text the menu lies over "Round 1 - SELECT: Rogue (AP: +1)" and both texts mixed; the menu and turn order say the same.
## Faded, not hidden: the menus, bubbles and captions place themselves by this banner's box, which must not come and go.
const BANNER_TOUCH_PX := 6.0  # a submenu slides in from 10 px above its place, 4 px under the banner; that brush must not blink it

func _fade_round_banner_under(menus: Array) -> void:
	if turn_info == null or not is_instance_valid(turn_info):
		return
	var banner := turn_info.get_parent() as Control
	if banner == null:
		return
	var rect: Rect2 = banner.get_global_rect()
	var covered := false
	for m in menus:
		var shared: Rect2 = rect.intersection(m) if m is Rect2 else Rect2()
		if shared.size.x > BANNER_TOUCH_PX and shared.size.y > BANNER_TOUCH_PX:
			covered = true
			break
	banner.modulate.a = 0.0 if covered else 1.0


## A bubble also steps clear of an open tutorial tip, or waits for it: the Boss Fight tip hid the Rat King's round-1 bark (playtest 2026-12-29).
func _bubble_keep_out_with_tips() -> Array:
	var out: Array = _bubble_keep_out_rects()
	out.append_array(_open_hint_rects())
	return out


func _bubble_keep_out_rects() -> Array:
	var out: Array = []
	var m = active_win98_menu
	var depth: int = 0
	while m != null and is_instance_valid(m) and depth < 8:
		# A menu that went away for aiming is at alpha 0, still "visible": it must not hide a plate or push a bubble.
		if m.is_visible_in_tree() and m.get("_stepped_aside") != true:
			out.append(m.get_global_rect())
		var tip = m.get("_tooltip_label")
		if is_instance_valid(tip) and tip is Control and tip.is_visible_in_tree():
			out.append(tip.get_global_rect())
		m = m.get("submenu")
		depth += 1
	return out

func _on_one_shot_achieved(rank: String, setup_turns: int) -> void:
	"""Display one-shot visual feedback when all enemies are defeated in a single execution phase"""
	var exp_mult = BattleManager.get_one_shot_exp_multiplier()
	print("[ONE-SHOT UI] Displaying one-shot flash! Rank: %s, Setup: %d, EXP x%.1f" % [rank, setup_turns, exp_mult])

	# Create the one-shot flash overlay
	var flash_container = Control.new()
	flash_container.name = "OneShotFlash"
	flash_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_container.modulate.a = VICTORY_BANNER_ALPHA
	add_child(flash_container)

	# Pale-yellow full-screen flash. Reduce Flashes skips the overlay; the banner still plays.
	if not _flashes_suppressed():
		var flash_bg = ColorRect.new()
		flash_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		flash_bg.color = Color(1.0, 1.0, 0.8, 0.6)
		flash_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flash_container.add_child(flash_bg)
		var flash_tween = _banner_tween(flash_container)
		flash_tween.tween_property(flash_bg, "color:a", 0.0, 0.4)
		flash_tween.tween_callback(func(): flash_bg.queue_free())

	# "ONE-SHOT!" text label
	var one_shot_label = Label.new()
	one_shot_label.text = "ONE-SHOT!"
	one_shot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	one_shot_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	one_shot_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	one_shot_label.offset_top = -60 + VICTORY_BANNER_Y_SHIFT
	one_shot_label.offset_bottom = 0 + VICTORY_BANNER_Y_SHIFT
	one_shot_label.offset_left = -200 + VICTORY_BANNER_X_SHIFT
	one_shot_label.offset_right = 200 + VICTORY_BANNER_X_SHIFT
	one_shot_label.add_theme_font_size_override("font_size", TextScale.scaled(48))
	one_shot_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.0))
	# Tick 219: 2px outline matches the floating-text contrast scheme; flash_bg fades quickly so the label spends most of its life over the Mode 7 floor.
	one_shot_label.add_theme_constant_override("outline_size", 2)
	one_shot_label.add_theme_color_override("font_outline_color", Color.BLACK)
	one_shot_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	one_shot_label.add_theme_constant_override("shadow_offset_x", 3)
	one_shot_label.add_theme_constant_override("shadow_offset_y", 3)
	one_shot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_container.add_child(one_shot_label)

	# Rank text below
	var rank_label = Label.new()
	rank_label.text = "Rank: %s" % rank
	rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rank_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	rank_label.offset_top = 0 + VICTORY_BANNER_Y_SHIFT
	rank_label.offset_bottom = 40 + VICTORY_BANNER_Y_SHIFT
	rank_label.offset_left = -200 + VICTORY_BANNER_X_SHIFT
	rank_label.offset_right = 200 + VICTORY_BANNER_X_SHIFT
	rank_label.add_theme_font_size_override("font_size", TextScale.scaled(28))
	var rank_color = Color(1.0, 0.9, 0.0) if rank == "S" else Color(0.6, 1.0, 0.6) if rank == "A" else Color(0.6, 0.8, 1.0)
	rank_label.add_theme_color_override("font_color", rank_color)
	# Tick 219: floating-text contrast — outline + shadow.
	rank_label.add_theme_constant_override("outline_size", 2)
	rank_label.add_theme_color_override("font_outline_color", Color.BLACK)
	rank_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	rank_label.add_theme_constant_override("shadow_offset_x", 2)
	rank_label.add_theme_constant_override("shadow_offset_y", 2)
	rank_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_container.add_child(rank_label)

	# EXP bonus text
	var bonus_label = Label.new()
	bonus_label.text = "EXP x%.1f!" % exp_mult
	bonus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bonus_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bonus_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	bonus_label.offset_top = 40 + VICTORY_BANNER_Y_SHIFT
	bonus_label.offset_bottom = 75 + VICTORY_BANNER_Y_SHIFT
	bonus_label.offset_left = -200 + VICTORY_BANNER_X_SHIFT
	bonus_label.offset_right = 200 + VICTORY_BANNER_X_SHIFT
	bonus_label.add_theme_font_size_override("font_size", TextScale.scaled(22))
	bonus_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.4))
	# Tick 219: floating-text contrast — outline + shadow.
	bonus_label.add_theme_constant_override("outline_size", 2)
	bonus_label.add_theme_color_override("font_outline_color", Color.BLACK)
	bonus_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	bonus_label.add_theme_constant_override("shadow_offset_x", 2)
	bonus_label.add_theme_constant_override("shadow_offset_y", 2)
	bonus_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_container.add_child(bonus_label)

	# Animate: scale up from 0, hold, then fade out
	one_shot_label.scale = Vector2(0.1, 0.1)
	await get_tree().process_frame
	_place_victory_banner([one_shot_label, rank_label, bonus_label], get_node_or_null("AutobattleFlash"))
	one_shot_label.pivot_offset = one_shot_label.size / 2
	rank_label.modulate.a = 0.0
	bonus_label.modulate.a = 0.0

	var text_tween = _banner_tween(flash_container)
	# Scale up one-shot text
	text_tween.tween_property(one_shot_label, "scale", Vector2(1.0, 1.0), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Fade in rank
	text_tween.tween_property(rank_label, "modulate:a", 1.0, 0.2)
	# Fade in bonus
	text_tween.tween_property(bonus_label, "modulate:a", 1.0, 0.2)
	text_tween.tween_callback(flash_container.set_meta.bind("bonus_visible", true))
	# Hold for a moment
	text_tween.tween_interval(1.5)
	# Fade everything out
	text_tween.tween_property(flash_container, "modulate:a", 0.0, 0.5)
	# Clean up
	text_tween.tween_callback(func(): flash_container.queue_free())


func _on_autobattle_victory(multiplier: float, total_turns: int) -> void:
	"""Display autobattle victory visual feedback when entire battle was won on autobattle"""
	var has_one_shot = BattleManager.get_one_shot_achieved()
	print("[AUTOBATTLE UI] Displaying autobattle flash! Turns: %d, EXP x%.1f (stacked: %s)" % [total_turns, multiplier, has_one_shot])

	# Offset down when stacking with one-shot overlay (both show simultaneously)
	# One-shot extends to y=75 from center, add gap so they don't overlap
	var y_offset = 155 if has_one_shot else 0

	# Create the autobattle flash overlay
	var flash_container = Control.new()
	flash_container.name = "AutobattleFlash"
	flash_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_container.modulate.a = VICTORY_BANNER_ALPHA
	add_child(flash_container)

	# Cyan full-screen flash. Skip when one-shot is already flashing, or Reduce Flashes is on.
	if not has_one_shot and not _flashes_suppressed():
		var flash_bg = ColorRect.new()
		flash_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		flash_bg.color = Color(0.4, 0.8, 1.0, 0.5)
		flash_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flash_container.add_child(flash_bg)
		var flash_tween = _banner_tween(flash_container)
		flash_tween.tween_property(flash_bg, "color:a", 0.0, 0.4)
		flash_tween.tween_callback(func(): flash_bg.queue_free())

	# "AUTO-BATTLE!" text label
	var auto_label = Label.new()
	auto_label.text = "AUTO-BATTLE!"
	auto_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	auto_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	auto_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	auto_label.offset_top = -60 + y_offset + VICTORY_BANNER_Y_SHIFT
	auto_label.offset_bottom = 0 + y_offset + VICTORY_BANNER_Y_SHIFT
	auto_label.offset_left = -200 + VICTORY_BANNER_X_SHIFT
	auto_label.offset_right = 200 + VICTORY_BANNER_X_SHIFT
	auto_label.add_theme_font_size_override("font_size", TextScale.scaled(42))
	auto_label.add_theme_color_override("font_color", Color(0.3, 0.9, 1.0))
	# Tick 219: floating-text contrast — outline + shadow.
	auto_label.add_theme_constant_override("outline_size", 2)
	auto_label.add_theme_color_override("font_outline_color", Color.BLACK)
	auto_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	auto_label.add_theme_constant_override("shadow_offset_x", 3)
	auto_label.add_theme_constant_override("shadow_offset_y", 3)
	auto_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_container.add_child(auto_label)

	# Turns label
	var turns_label = Label.new()
	turns_label.text = "%d turns automated" % total_turns
	turns_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	turns_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	turns_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	turns_label.offset_top = 0 + y_offset + VICTORY_BANNER_Y_SHIFT
	turns_label.offset_bottom = 35 + y_offset + VICTORY_BANNER_Y_SHIFT
	turns_label.offset_left = -200 + VICTORY_BANNER_X_SHIFT
	turns_label.offset_right = 200 + VICTORY_BANNER_X_SHIFT
	turns_label.add_theme_font_size_override("font_size", TextScale.scaled(22))
	turns_label.add_theme_color_override("font_color", Color(0.9, 0.9, 1.0))
	# Tick 219: floating-text contrast — outline + shadow.
	turns_label.add_theme_constant_override("outline_size", 2)
	turns_label.add_theme_color_override("font_outline_color", Color.BLACK)
	turns_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	turns_label.add_theme_constant_override("shadow_offset_x", 2)
	turns_label.add_theme_constant_override("shadow_offset_y", 2)
	turns_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_container.add_child(turns_label)

	# EXP bonus label
	var bonus_label = Label.new()
	bonus_label.text = "EXP x%.1f!" % multiplier
	bonus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bonus_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bonus_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	bonus_label.offset_top = 35 + y_offset + VICTORY_BANNER_Y_SHIFT
	bonus_label.offset_bottom = 70 + y_offset + VICTORY_BANNER_Y_SHIFT
	bonus_label.offset_left = -200 + VICTORY_BANNER_X_SHIFT
	bonus_label.offset_right = 200 + VICTORY_BANNER_X_SHIFT
	bonus_label.add_theme_font_size_override("font_size", TextScale.scaled(22))
	bonus_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.4))
	# Tick 219: floating-text contrast — outline + shadow.
	bonus_label.add_theme_constant_override("outline_size", 2)
	bonus_label.add_theme_color_override("font_outline_color", Color.BLACK)
	bonus_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	bonus_label.add_theme_constant_override("shadow_offset_x", 2)
	bonus_label.add_theme_constant_override("shadow_offset_y", 2)
	bonus_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_container.add_child(bonus_label)

	# Animate: scale-in, hold, fade out (no delay — shows simultaneously with one-shot)
	auto_label.scale = Vector2(0.1, 0.1)
	await get_tree().process_frame
	_place_victory_banner([auto_label, turns_label, bonus_label], get_node_or_null("OneShotFlash"))
	auto_label.pivot_offset = auto_label.size / 2
	turns_label.modulate.a = 0.0
	bonus_label.modulate.a = 0.0

	var tween = _banner_tween(flash_container)
	# Scale up autobattle text
	tween.tween_property(auto_label, "scale", Vector2(1.0, 1.0), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Fade in turns
	tween.tween_property(turns_label, "modulate:a", 1.0, 0.2)
	# Fade in bonus
	tween.tween_property(bonus_label, "modulate:a", 1.0, 0.2)
	tween.tween_callback(flash_container.set_meta.bind("bonus_visible", true))
	# Hold
	tween.tween_interval(1.5)
	# Fade out
	tween.tween_property(flash_container, "modulate:a", 0.0, 0.5)
	# Clean up
	tween.tween_callback(func(): flash_container.queue_free())


## The EXP-boost banners go on the emptied enemy side: below the enemy panel, above the battle log, left of everything the
## victory overlay occupies, shrunk only if that column is too tight. 7fc9431d8's fixed shift cleared the poses and
## landed on the cards the 08-18 revamp hangs left of them. `other` is the banner already up, which this one stacks under.
func _place_victory_banner(labels: Array, other: Node = null) -> void:
	var vp := get_viewport_rect().size
	var left := 16.0
	var top := vp.y * 0.42
	var bottom := vp.y - 130.0
	## Since .558 the log and turn order share the LEFT column with the enemy panel: a column panel is a left wall, not a ceiling or floor.
	for pname in ["EnemyStatusPanel", "BattleLogPanel", "CTBTimeline"]:
		var p := find_child(pname, true, false) as Control
		if p == null or not p.is_visible_in_tree():
			continue
		var pr := p.get_global_rect()
		if pr.end.x <= vp.x * 0.3:
			left = maxf(left, pr.end.x + 12.0)
		elif pr.end.y <= vp.y * 0.5:
			top = maxf(top, pr.end.y + 16.0)
		else:
			bottom = minf(bottom, pr.position.y - 12.0)
	if other and is_instance_valid(other):
		for c in other.get_children():
			if c is Label:
				top = maxf(top, _banner_rect(c as Label, vp).end.y + 12.0)
	var right := vp.x * 0.5
	var results := get_node_or_null("VictoryResults")
	var band := Rect2(left, top, right - left, bottom - top)
	## A band with no area made intersects() log "Rect2 size is negative" 112x in one play session.
	if results and results.has_method("occupied_rects") and band.has_area():
		for r in results.occupied_rects():
			if r is Rect2 and (r as Rect2).has_area() and r.intersects(band):
				right = minf(right, r.position.x - 12.0)
	var block := Rect2()
	var need_w := 0.0
	for i in labels.size():
		var l := labels[i] as Label
		block = _banner_rect(l, vp) if i == 0 else block.merge(_banner_rect(l, vp))
		need_w = maxf(need_w, l.get_minimum_size().x)
	if need_w <= 0.0 or block.size.y <= 0.0:
		return
	var s := clampf(minf((right - left) / need_w, (bottom - top) / block.size.y), 0.55, 1.0)
	var cx := (left + right) / 2.0
	for l in labels:
		var r: Rect2 = _banner_rect(l as Label, vp)
		if s < 1.0:
			l.add_theme_font_size_override("font_size", maxi(8, int(l.get_theme_font_size("font_size") * s)))
		var y := top + (r.position.y - block.position.y) * s
		## Width scales with the font: placing the unscaled width put a shrunk banner 4px onto the log column.
		## Never wider than the band: a 400px box whose text fit kept s=1.0 and still spilled 16px onto the log column.
		var w: float = minf(r.size.x * s, maxf(right - left, 0.0))
		l.offset_left = cx - w / 2.0 - vp.x / 2.0
		l.offset_right = cx + w / 2.0 - vp.x / 2.0
		l.offset_top = y - vp.y / 2.0
		l.offset_bottom = y + r.size.y * s - vp.y / 2.0


## A banner label's box from its centre-anchored offsets: get_global_rect folds in the 0.1 scale-in the label is mid-way through.
func _banner_rect(l: Label, vp: Vector2) -> Rect2:
	return Rect2(vp.x / 2.0 + l.offset_left, vp.y / 2.0 + l.offset_top, l.offset_right - l.offset_left, l.offset_bottom - l.offset_top)


func _play_staggered_victory_animations() -> void:
	"""Stagger party victory animations and briefly brighten the background"""
	# Stagger delays: 0.0s, 0.15s, 0.3s, 0.45s per party member
	var victory_delays: Array[float] = [0.0, 0.15, 0.3, 0.45]
	for i in range(party_animators.size()):
		var animator = party_animators[i]
		if not animator:
			continue
		# struktured 2026-09-06: the fallen do not celebrate — they stay down through the fanfare.
		if i < BattleManager.player_party.size() and not BattleManager.player_party[i].is_alive:
			continue
		var delay = victory_delays[i] if i < victory_delays.size() else float(i) * 0.15
		if delay <= 0.0:
			animator.play_victory()
		else:
			get_tree().create_timer(delay).timeout.connect(_delayed_play_victory.bind(animator))

	# Background brightening on victory (brief warm flash)
	if _battle_background and is_instance_valid(_battle_background):
		var bg_tween = create_tween()
		bg_tween.tween_property(_battle_background, "modulate",
			Color(1.3, 1.25, 1.0, 1.0), 0.35).set_trans(Tween.TRANS_SINE)
		bg_tween.tween_property(_battle_background, "modulate",
			Color(1.0, 1.0, 1.0, 1.0), 0.6).set_trans(Tween.TRANS_SINE)


func _show_victory_quip() -> void:
	"""Show a random party member's victory quip as a speech bubble"""
	var alive = party_members.filter(func(m): return m is Combatant and m.is_alive)
	if alive.is_empty():
		return
	var speaker = alive[randi() % alive.size()]
	var job_id = speaker.job.get("id", "fighter") if speaker.job else "fighter"
	var pool = VICTORY_QUIPS.get(job_id, VICTORY_QUIPS.get("_default", []))
	if pool.is_empty():
		return
	var line = pool[randi() % pool.size()]
	# Tick 239: bonus BBCode (PC dialogue speaker — positive valence by convention).
	log_aside("[color=%s]%s:[/color] \"%s\"" % [AccessibilityPalette.bonus_bbcode(), speaker.combatant_name, line])
	var sprite = _get_combatant_sprite(speaker)
	if sprite and is_instance_valid(sprite):
		_spawn_quip_bubble(sprite, speaker.combatant_name, line, _get_job_quip_color(speaker), 2.5)


func _show_victory_results() -> void:
	_results_display.show_victory_results()


## Names that still occupy a side-panel slot. Mid-battle summons leave the panel when they
## die (struktured 2026-11-29), so their letters free up; original encounter KOs still listed
## as DEFEATED keep their letter so a new summon cannot mint a duplicate row.
static func summon_names_taken(enemies: Array) -> Array:
	return BattleEnemySpawnerClass.summon_names_taken(enemies)


static func pick_summon_name(base_name: String, taken: Array) -> String:
	return BattleEnemySpawnerClass.pick_summon_name(base_name, taken)


func _on_monster_summoned(monster_type: String, summoner: Combatant) -> void:
	"""Handle monster summon - spawn new enemy mid-battle"""
	## Built by the spawner, which the grind's Clone Self uses too, so a summon is one creature on both engines.
	var enemy: Combatant = BattleEnemySpawnerClass.build_summon(monster_type, summon_names_taken(test_enemies))
	if enemy == null:
		push_warning("Unknown monster type for summon: %s" % monster_type)
		return
	add_child(enemy)
	var summon_flags: Dictionary = BattleManager.take_pending_summon_flags()
	if bool(summon_flags.get("cheese_wall", false)):
		enemy.set_meta("cheese_wall", true)
		var wall_for = summon_flags.get("cheese_wall_for", summoner)
		if wall_for != null:
			enemy.set_meta("cheese_wall_for", wall_for)
		enemy.set_meta("cheese_wall_index", int(summon_flags.get("cheese_wall_index", 0)))

	# Bind signals using enemy reference — find index at call time to avoid stale index
	enemy.hp_changed.connect(func(old_val, new_val): _on_summon_hp_changed(enemy, old_val, new_val))
	enemy.died.connect(func(): _on_summon_died(enemy))
	enemy.status_added.connect(_on_status_added.bind(enemy))
	enemy.status_removed.connect(_on_status_removed.bind(enemy))
	var new_idx = test_enemies.size()

	test_enemies.append(enemy)

	# Add to BattleManager's enemy party
	BattleManager.enemy_party.append(enemy)
	BattleManager.all_combatants.append(enemy)

	_present_summoned_enemy(enemy, monster_type, new_idx, enemy.combatant_name)


func _present_summoned_enemy(enemy: Combatant, monster_type: String, new_idx: int, display_name: String) -> void:
	# Create sprite for the new enemy
	var sprite = AnimatedSprite2D.new()
	BattleJuice.ensure_flash_material(sprite)
	sprite.sprite_frames = _get_monster_sprite_frames(monster_type)

	# summons must mirror battle-start sizing or artist drops (<=128px) pop in 2.5x small, facing away
	var size_bump: float = 1.0
	var small_frame := false
	if sprite.sprite_frames and sprite.sprite_frames.has_animation(&"idle"):
		if sprite.sprite_frames.get_frame_count(&"idle") > 0:
			var ftex = sprite.sprite_frames.get_frame_texture(&"idle", 0)
			if ftex:
				small_frame = HybridSpriteLoader.monster_needs_scale_bump(
					ftex.get_height(), ENEMY_SMALL_FRAME_THRESHOLD)
	if small_frame:
		size_bump = ENEMY_SCALE_BUMP
	sprite.flip_h = HybridSpriteLoader.monster_faces_party(HybridSpriteLoader.worn_sheet_id(sprite.sprite_frames, monster_type), small_frame)
	var summon_depth_scale: float = 1.0 - float(new_idx) * 0.05
	var final_scale: float = summon_depth_scale * size_bump

	# Position near the summoner or in an available slot.
	# Cheese It! wall rats stand between the party and the Rat King, not in leftover 3-slot gaps.
	var base_pos = Vector2(200, 300)
	if DamageRules.is_cheese_wall_minion(enemy):
		var wall_owner = DamageRules.cheese_wall_owner(enemy)
		if wall_owner is Combatant:
			_begin_cheese_king_step_back(wall_owner)
		sprite.position = _cheese_wall_slot_position(enemy)
	else:
		var free_slot: int = _freest_enemy_slot()
		if free_slot >= 0:
			sprite.position = enemy_positions[free_slot].global_position
		else:
			# Calculate position based on existing enemies
			sprite.position = base_pos + Vector2(new_idx * 80, (new_idx % 2) * 50)

	sprite.play("idle")
	## Built at its FINAL scale: the name, HP bar and status icons below each undo the sprite's scale AT
	## CREATION, so building them at the pop-in's 0.01 made them 100x too big. The HP bar's dark backing
	## then covered half the screen for the rest of the fight (struktured's 2026-10-31 "the whole screen
	## darkened" after a summon). The pop-in drops to 0.01 below, once everything hanging off it exists.
	sprite.scale = Vector2(final_scale, final_scale)

	$BattleField/EnemySprites.add_child(sprite)
	enemy_sprite_nodes.append(sprite)
	# Keep sway bookkeeping aligned — summons were skipped by the idle-sway index guard
	_enemy_base_positions.append(sprite.position)
	sprite.set_meta("home_position", sprite.position)  # a summon had none, so its first lunge stamped wherever a hit had pushed it

	# Create animator
	var animator = BattleAnimatorClass.new()
	animator.setup(sprite)
	animator.swing_budget_provider = swing_budget
	add_child(animator)
	enemy_animators.append(animator)

	# Add label
	_add_sprite_label(sprite, enemy.combatant_name.to_upper(), 40.0)

	# Setup status icons for summoned enemy
	_setup_status_icons(enemy, sprite)
	# Same bar as every other enemy, under its name: without it a summon's health was invisible.
	_create_enemy_hp_bar(enemy, sprite)

	# Spawn animation - pop in with flash (overshoot and settle at the computed size, not 1.0)
	sprite.scale = Vector2(0.01, 0.01)  # Start nearly invisible (not ZERO to avoid tween issues)
	var tween = create_tween()
	sprite.set_meta("pop_in_tween", tween)
	if bool(enemy.get_meta("cheese_wall", false)):
		# Stagger the four rats so they scramble into a wall, not a single pop.
		tween.tween_interval(0.08 * float(int(enemy.get_meta("cheese_wall_index", 0))))
	tween.tween_property(sprite, "scale", Vector2(final_scale * 1.3, final_scale * 1.3), 0.15)
	tween.tween_property(sprite, "scale", Vector2(final_scale, final_scale), 0.1)
	# Guarantee final scale in case tween is interrupted
	tween.finished.connect(func():
		if is_instance_valid(sprite):
			sprite.scale = Vector2(final_scale, final_scale)
	)

	# Flash effect at spawn position (stable anchor per msg 2569 #1 — base was appended above so the helper prefers it over the concurrent scale-tween's live pos)
	EffectSystem.spawn_effect(EffectSystem.EffectType.BUFF, _stable_sprite_anchor(sprite))

	# Log message
	log_message("[color=%s]%s appears![/color]" % [AccessibilityPalette.penalty_bbcode(), display_name])

	_update_ui()


func _spawn_damage_number(pos: Vector2, amount: int, is_heal: bool, is_crit: bool) -> void:
	_results_display.spawn_damage_number(pos, amount, is_heal, is_crit)


## ======================== BATTLE QUIPS ========================
## Party members react to encounters and brave actions with short one-liners.

const BATTLE_START_QUIPS: Dictionary = {
	"fighter": ["Let's do this!", "Steel meets steel!", "I'll take point!", "Another fight? Good."],
	"cleric": ["Stay close, everyone.", "I'll keep us standing.", "Light guide our strikes.", "Be careful..."],
	"mage": ["Fascinating specimens...", "Time for field research!", "Let's see what they're made of.", "Hmm, elemental analysis..."],
	"rogue": ["Easy pickings.", "Watch and learn.", "I call dibs on loot.", "In and out, no sweat."],
	"bard": ["This'll make a great verse!", "Music to fight by!", "♪ Here we go again~ ♪", "I feel a ballad coming on!"],
	"guardian": ["Formation! Now!", "Behind me, all of you.", "Hold the line.", "I won't let them through."],
	"ninja": ["Already behind them.", "Too slow.", "This ends quickly.", "..."],
	"summoner": ["I sense their weakness.", "Spirits, attend me!", "The ether stirs...", "Let's call for backup."],
	"speculator": ["I'm betting on us.", "The odds look good.", "Risk assessment: favorable.", "All in."],
	# Tick 290: meta-job lines (mirrors tick 289's VICTORY_QUIPS extension).
	"scriptweaver": ["Pushing combat-v2 to prod.", "Forking this encounter.", "Stack trace ready.", "git battle origin/main"],
	"time_mage": ["I've seen this fight before.", "Loading the right branch.", "Cue intro music.", "Time's already on our side."],
	"necromancer": ["Their grave is open.", "Add them to the ledger.", "I hear the bones humming.", "Endings rehearse here."],
	"bossbinder": ["Mask up, everyone.", "We answer their script.", "Their pattern is mine to wear.", "Boss music? In my head."],
	"skiptrotter": ["Speedrun start.", "I've got the route.", "Cutscene → skip.", "Next checkpoint, now."],
	# `_default` fallback for unknown jobs (debug, modded, etc.).
	"_default": ["Battle begins!", "Here we go.", "Stay sharp.", "Engage!"],
}

const NEW_MONSTER_QUIPS: Dictionary = {
	"fighter": ["What IS that thing?!", "Never seen one of those before.", "Huh. Ugly."],
	"cleric": ["What manner of creature...?", "I don't recognize this one.", "Be on guard — unknown threat!"],
	"mage": ["Undocumented species! Taking notes.", "Ooh, a new specimen!", "No data on this one... exciting!"],
	"rogue": ["That's new. I don't like new.", "No intel on this thing.", "Great, surprises."],
	"bard": ["Ooh, inspiration!", "I've never written a verse about THAT.", "This'll make a great story!"],
	"guardian": ["Unknown hostile — shields up!", "Unidentified. Stay behind me.", "New threat. Proceed with caution."],
	"ninja": ["Hmm. Unfamiliar.", "No entry in the bestiary.", "...interesting."],
	"summoner": ["The spirits don't recognize it either.", "A new entity... fascinating.", "What plane did YOU come from?"],
	"speculator": ["No market data on this one.", "Unpriced asset. Could be valuable.", "Unknown risk profile."],
	# Tick 290: meta-job lines for first-encounter bestiary triggers.
	"scriptweaver": ["No schema for that.", "404 — monster type unknown.", "Patching bestiary on the fly."],
	"time_mage": ["I haven't seen this one yet.", "Future-me will recognize it.", "A new variable in the timeline."],
	"necromancer": ["A fresh page in the ledger.", "I don't know its name. Yet.", "Its bones will tell me later."],
	"bossbinder": ["A new mask to study.", "Their pattern is unread.", "Catalog it before I wear it."],
	"skiptrotter": ["Wasn't in the route notes.", "Hold up — undocumented spawn.", "Recompiling the speedrun."],
	"_default": ["What's that?", "I don't recognize it.", "Unknown threat!"],
}

## Monster-specific encounter flavor text (shown alongside quips)
const MONSTER_ENCOUNTER_TEXT: Dictionary = {
	"slime": "A gelatinous blob jiggles menacingly.",
	"bat": "Wings flutter in the darkness!",
	"goblin": "The goblin snarls and brandishes a rusty blade.",
	"wolf": "Piercing eyes gleam from the shadows.",
	"spider": "Webs glisten as something skitters closer...",
	"skeleton": "Bones rattle as the undead rises.",
	"ghost": "The air turns cold. Something watches.",
	"snake": "A sinuous shape coils to strike.",
	"mushroom": "Spores drift lazily in the air...",
	"imp": "Cackling laughter echoes from a tiny fireball.",
	"troll": "The ground shakes with heavy footsteps.",
	"cave_rat": "Beady eyes reflect what little light remains.",
	"cave_rat_king": "A crown of refuse sits atop this massive rodent.",
}

const BRAVE_QUIPS: Dictionary = {
	"fighter": ["All out attack!", "No holding back!", "CHARGE!", "Full power!"],
	"cleric": ["Channeling everything!", "By the light — SURGE!", "Maximum output!"],
	"mage": ["Overclocking mana!", "Chain casting!", "UNLIMITED POWER!", "Spell barrage!"],
	"rogue": ["Combo time!", "Rapid strikes!", "They won't see this coming!", "Flurry!"],
	"bard": ["Encore! Encore!", "♪ Grand finale~ ♪", "The crescendo!"],
	"guardian": ["Breaking through!", "FULL ASSAULT!", "No mercy!"],
	"ninja": ["Shadow rush.", "Multi-strike.", "Vanishing barrage."],
	"summoner": ["Spirits, converge!", "All together now!", "Full summoning circle!"],
	"speculator": ["Going all in!", "Double or nothing!", "Maximum leverage!"],
	# Tick 290: meta-job brave lines (advance/pool AP burst).
	"scriptweaver": ["Buffer overflow incoming.", "Unrolled the loop.", "Inlined."],
	"time_mage": ["All my futures, at once.", "Stacked turns.", "Fast-forward."],
	"necromancer": ["Chorus, sing.", "All the dead in one note.", "Open the ledger wide."],
	"bossbinder": ["Boss-phase, NOW.", "Their finisher is mine.", "Mask glows."],
	"skiptrotter": ["Skipping every cooldown.", "Glitch jump.", "OOB combo."],
	"_default": ["Going all out!", "Full force!", "Now!"],
}

## Combat reaction quips — triggered by battle events (30% chance each)
const CRIT_QUIPS: Dictionary = {
	"fighter": ["That's gonna leave a mark!", "DIRECT HIT!", "Right in the weak spot!"],
	"cleric": ["The light strikes true!", "Guided by divine aim!", "Precision!"],
	"mage": ["Critical resonance!", "The formula was perfect!", "Maximum efficiency!"],
	"rogue": ["Bullseye!", "Right where it hurts!", "Too easy."],
	"bard": ["♪ And the crowd goes wild! ♪", "Standing ovation!", "Hit the high note!"],
	# Tick 291: meta-job CRIT lines (continues the 289/290 sweep).
	"scriptweaver": ["Asserted maximum.", "Force-pushed.", "RNG seed: optimal."],
	"time_mage": ["Yes — this branch.", "Saw it. Took it.", "Caught the moment."],
	"necromancer": ["Bones split clean.", "Their record closes loudly.", "The ledger snapped shut."],
	"bossbinder": ["Boss-grade strike.", "Their finisher, returned.", "Through the mask."],
	"skiptrotter": ["Frame-perfect.", "Crit chain — no skip.", "Optimal RNG."],
	"_default": ["Critical hit!", "Nice shot!", "That's a big one!"],
}

const OVERKILL_QUIPS: Dictionary = {
	"fighter": ["Overkill? No such thing.", "Rest in pieces.", "Didn't even need that much."],
	"rogue": ["That was excessive. I love it.", "Wasted resources, but style points.", "Oops. Too hard."],
	"mage": ["Miscalculated... in our favor.", "Excessive force noted.", "The math says: very dead."],
	# Tick 291: meta-job OVERKILL lines.
	"scriptweaver": ["Memory leak — theirs.", "Catastrophic stack overflow.", "Buffer is theirs now."],
	"time_mage": ["Erased from three timelines.", "Won't exist in the next one either.", "Past tense, future tense."],
	"necromancer": ["Their afterlife flinched.", "Ledger marked TWICE.", "Even the bones are gone."],
	"bossbinder": ["Boss-killed twice.", "Their mask shattered in my hand.", "Whatever script they had — gone."],
	"skiptrotter": ["Skipped past dead.", "Out of bounds.", "Cleared. Next."],
	"_default": ["Overkill!", "That was more than enough!", "Obliterated!"],
}

const TAKE_BIG_DAMAGE_QUIPS: Dictionary = {
	"fighter": ["Ugh! That stung!", "I can take it!", "Hit me harder!"],
	"cleric": ["Ouch! I need a moment!", "That really hurt...", "Someone cover me!"],
	"mage": ["My barrier failed!", "Ow! Physical pain! My weakness!", "I need distance!"],
	"rogue": ["Should've dodged that!", "Okay, THAT hurt.", "Lucky shot..."],
	# Tick 291: meta-job TAKE_BIG_DAMAGE lines.
	"scriptweaver": ["Segfault!", "Stack trace incoming.", "Unhandled exception!"],
	"time_mage": ["Roll back, roll back!", "That timeline hurt.", "Wrong branch!"],
	"necromancer": ["Adding myself to the ledger?", "The chorus heard that.", "Not yet, not yet."],
	"bossbinder": ["Boss-level damage.", "Mask cracked.", "Whose pattern WAS that?"],
	"skiptrotter": ["Hitbox bigger than the wiki said.", "Frame skip didn't save me.", "Hold up — that's a phase change."],
	"_default": ["Ow!", "That hurt!", "I'm in trouble!"],
}

const DODGE_QUIPS: Dictionary = {
	"fighter": ["Ha! Missed!", "Too slow!", "I saw that coming!"],
	"rogue": ["Not even close.", "Like I'd stand still.", "You'll have to be faster than THAT."],
	"ninja": ["Already moved.", "Predictable.", "..."],
	# Tick 291: meta-job DODGE lines.
	"scriptweaver": ["Conditional: false.", "Early-return.", "Branch not taken."],
	"time_mage": ["Wasn't there. Already moved.", "Read your past.", "I left the timeline."],
	"necromancer": ["The dead don't predict me.", "Their swing was already over.", "Their ghost mourns the miss."],
	"bossbinder": ["Read your pattern.", "Boss tells, all of them.", "Their script is mine."],
	"skiptrotter": ["i-frames.", "OOB.", "Pixel-perfect skip."],
	"_default": ["Missed me!", "Nice try!", "Dodged!"],
}

const LOW_HP_QUIPS: Dictionary = {
	"fighter": ["I'm not done yet...", "Just a scratch!", "Still standing!"],
	"cleric": ["I need healing... ironic.", "My faith is being tested!", "This isn't good..."],
	"mage": ["Running low on everything...", "My concentration is slipping!", "Need to retreat!"],
	"rogue": ["Things are looking grim.", "Time to get creative...", "Escape plan forming..."],
	# Tick 291: meta-job LOW_HP lines.
	"scriptweaver": ["Memory critical.", "GC me later — finish this.", "OOM warning."],
	"time_mage": ["Time to rewind.", "Need a save point...", "Bad branch — pivoting."],
	"necromancer": ["My own ledger is open.", "I can hear my chorus.", "Soon — but not yet."],
	"bossbinder": ["Mask cracking.", "Phase change coming.", "One more strike — theirs or mine."],
	"skiptrotter": ["One frame from death.", "Need a glitch jump.", "Skip skip skip!"],
	"_default": ["I'm in trouble...", "Someone help!", "Not looking good..."],
}

const ALLY_KO_QUIPS: Dictionary = {
	"fighter": ["No! Get up!", "I'll avenge you!", "You'll pay for that!"],
	"cleric": ["I failed them...", "Hold on! I'll revive you!", "No... not again!"],
	"mage": ["We lost one! Recalculating...", "This changes the equation.", "Focus! We must continue!"],
	"rogue": ["They got one of ours!", "That's gonna cost them.", "Now I'm angry."],
	# Tick 291: meta-job ALLY_KO lines.
	"scriptweaver": ["Process terminated.", "Their thread crashed.", "Reverting their last commit later."],
	"time_mage": ["I can rewind.", "Give me one turn.", "This isn't final."],
	"necromancer": ["I'll keep their voice.", "Their chorus gains a member.", "The ledger grows."],
	"bossbinder": ["They wore the mask too long.", "Their script ran out.", "Boss-phase reversed."],
	"skiptrotter": ["Need a respawn here!", "Save state, load!", "Not in the route notes..."],
	"_default": ["We lost someone!", "No!", "Avenge them!"],
}

const COMBAT_QUIP_CHANCE: float = 0.30  # 30% chance per trigger


const VICTORY_QUIPS: Dictionary = {
	"fighter": ["Another victory!", "They didn't stand a chance.", "Who's next?", "Not even a scratch!"],
	"cleric": ["Everyone's safe... thank goodness.", "The light prevails.", "We made it through!", "Healing always wins."],
	"mage": ["Fascinating data collected.", "As my calculations predicted.", "Hypothesis confirmed.", "The arcane triumphs!"],
	"rogue": ["Easy loot.", "They never saw it coming.", "Dibs on the spoils.", "Too easy."],
	"bard": ["♪ And another one bites the dust~ ♪", "That's going in the ballad!", "Standing ovation!", "Encore? No? Okay."],
	"guardian": ["The line held.", "No casualties on my watch.", "Solid defense.", "Mission accomplished."],
	"ninja": ["Clean.", "Already done.", "Efficient.", "...moving on."],
	"summoner": ["The spirits are pleased.", "A worthy offering.", "The pact grows stronger.", "Well fought, all of us."],
	"speculator": ["Profit margins looking good.", "Return on investment: excellent.", "The market rewards the bold.", "Portfolio up."],
	# Tick 289: meta jobs now have diegetic quips matching their
	# schtick. Pre-fix all 5 fell through to "_default" / "Victory!"
	# which broke the per-job voice for debug-unlocked playthroughs.
	# Mirrors the tick-124 JOB_QUIP_COLORS extension (colors were
	# fixed; lines weren't).
	"scriptweaver": ["return WIN;", "Commit. Push. Merge.", "Patch deployed.", "// TODO: feel something"],
	"time_mage": ["Rewinding for the highlight reel.", "Knew this round before it began.", "Threading the timeline.", "Some battles end before they start."],
	"necromancer": ["The dead are louder than ever.", "Another for the choir.", "Even endings have endings.", "I'll lend their bones a new song."],
	"bossbinder": ["I felt them lose.", "We were them, briefly.", "Mask off. Next.", "Their script is now mine."],
	"skiptrotter": ["Skipped the cutscene, kept the EXP.", "Speed-pace cleared.", "Filing this under: handled.", "Already on the next map."],
	"_default": ["Victory!", "We did it!", "Well fought!"],
}


## Per-job bubble colors for quip identity
const JOB_QUIP_COLORS: Dictionary = {
	# Starter jobs
	"fighter": Color(0.9, 0.5, 0.2),    # Orange — aggressive
	"cleric": Color(1.0, 0.95, 0.6),    # Warm gold — holy
	"mage": Color(0.5, 0.4, 1.0),       # Purple — arcane
	"rogue": Color(0.4, 0.9, 0.4),      # Green — sneaky
	"bard": Color(1.0, 0.6, 0.8),       # Pink — performer
	# Advanced jobs
	"guardian": Color(0.6, 0.55, 0.4),   # Bronze — armored
	"ninja": Color(0.5, 0.5, 0.6),      # Dark gray — shadow
	"summoner": Color(0.3, 0.8, 0.7),   # Teal — ethereal
	"speculator": Color(0.3, 0.7, 0.3), # Money green — market
	# Tick 124: meta jobs — each colored to its diegetic schtick.
	# Pre-fix, all 5 fell through to the default gray Color(0.8, 0.8, 0.8)
	# in _get_job_quip_color, breaking the per-job visual story for
	# anyone unlocking them via debug mode.
	"scriptweaver": Color(0.0, 0.95, 0.55), # Neon green — terminal/code
	"time_mage": Color(0.7, 0.85, 1.0),     # Pale blue — chronal shimmer
	"necromancer": Color(0.45, 0.2, 0.55),  # Deep violet — undeath
	"bossbinder": Color(0.95, 0.25, 0.35),  # Boss-red — they BECOME the boss
	"skiptrotter": Color(0.95, 0.85, 0.35), # Glitchy yellow — frame-skip
}


## Per-job flourish shapes. The AURA is the identity; intensity is carried by the action COUNT, so
## a Mage at 2 and a Mage at 5 are the same idea at different volumes — struktured 2026-09-10,
## "the more you advance the crazier it gets, and it's stylized per char class".
const ADVANCE_FLOURISH_SHAPES: Dictionary = {
	"fighter": "sparks", "guardian": "sparks",
	"mage": "runes", "scriptweaver": "runes", "necromancer": "runes",
	"cleric": "motes", "summoner": "motes", "time_mage": "motes",
	"rogue": "slashes", "ninja": "slashes",
	"bard": "notes", "speculator": "notes", "bossbinder": "notes", "skiptrotter": "notes",
}

## Ring escalation by action count: 2 is a flicker, 5 is a storm. Index 0 is unused (a 1-action
## queue is not an Advance), so the table is read at [count] and clamped.
const ADVANCE_FLOURISH_RINGS: Array[int] = [0, 0, 6, 10, 16, 26]


## Escalating per-class aura around the acting character while an Advance resolves.
func _spawn_advance_flourish(combatant: Combatant, sprite: Node2D, count: int, full_bank: bool) -> void:
	if combatant == null or sprite == null or not is_instance_valid(sprite):
		return
	if _tier() == BattleJuice.Tier.MINIMAL:
		return
	var n: int = clampi(count, 2, ADVANCE_FLOURISH_RINGS.size() - 1)
	var color: Color = advance_flourish_color(combatant, _get_job_quip_color(combatant))
	var job_id: String = str(combatant.job.get("id", "")) if combatant.job else ""
	var shape: String = str(ADVANCE_FLOURISH_SHAPES.get(job_id, "sparks"))
	var origin: Vector2 = sprite.global_position
	var particles: int = ADVANCE_FLOURISH_RINGS[n]

	## Intensity rides the count on every channel at once — that is what "crazier" means here.
	BattleJuice.add_trauma(0.04 * float(n), Vector2.ZERO, 0.05 * float(n))
	BattleJuice.spawn_burst(origin, Vector2.UP, particles, color, 90.0 + 45.0 * float(n))
	if n >= 4 and sprite is AnimatedSprite2D:
		BattleJuice.spawn_ghost(sprite as AnimatedSprite2D, 0.35, 0.22)
	if n >= 3:
		BattleJuice.squash(sprite, 1.0 + 0.03 * float(n), 1.0 - 0.02 * float(n), 0.04, 0.12)
	_spawn_advance_shape(shape, origin, color, n)
	## cowir-sfx: five escalating cues, advance_flourish_2..5. The full-bank beat has its own
	## (full_bank_unleash) rather than a louder fifth — it is a different moment, not a bigger one.
	if combatant in party_members:
		SoundManager.play_battle("advance_flourish_%d" % n)
		_last_advance_cue = "advance_flourish_%d" % n
	else:
		_last_advance_cue = _play_enemy_advance_cue(n)
	## The full-bank beat rides BattleManager.full_bank_unleashed, NOT a call from here — the signal
	## already reaches _on_full_bank_unleashed and calling it too would double the flash and the cue.


## The per-class glyph ring. Deliberately geometric rather than sprite art so every job — including
## the meta jobs with no bespoke sheets — gets an identity without blocking on the art lane.
func _spawn_advance_shape(shape: String, origin: Vector2, color: Color, n: int) -> void:
	var arms: int = 3 + n
	for i in arms:
		var line := Line2D.new()
		line.width = 2.0 + float(n) * 0.5
		line.default_color = Color(color.r, color.g, color.b, 0.85)
		line.z_index = 60
		var ang: float = TAU * float(i) / float(arms) - PI * 0.5
		var reach: float = 26.0 + 9.0 * float(n)
		match shape:
			"runes":
				for k in 4:
					var a2: float = ang + float(k) * TAU / 4.0
					line.add_point(Vector2(cos(a2), sin(a2)) * reach * (0.45 + 0.18 * float(k)))
			"slashes":
				line.add_point(Vector2(cos(ang), sin(ang)) * reach * 0.35)
				line.add_point(Vector2(cos(ang + 0.5), sin(ang + 0.5)) * reach)
			"motes":
				for k in 6:
					var t: float = float(k) / 5.0
					line.add_point(Vector2(cos(ang + t * 1.2), sin(ang + t * 1.2)) * reach * t)
			"notes":
				line.add_point(Vector2(cos(ang), sin(ang)) * reach * 0.3)
				line.add_point(Vector2(cos(ang), sin(ang)) * reach)
				line.add_point(Vector2(cos(ang) * reach + 7.0, sin(ang) * reach))
			_:
				line.add_point(Vector2(cos(ang), sin(ang)) * reach * 0.4)
				line.add_point(Vector2(cos(ang), sin(ang)) * reach)
		line.position = origin
		add_child(line)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(line, "scale", Vector2.ONE * (1.25 + 0.12 * float(n)), 0.26 + 0.03 * float(n))
		tw.tween_property(line, "rotation", (0.5 + 0.22 * float(n)) * (1.0 if n % 2 == 0 else -1.0), 0.3)
		tw.tween_property(line, "modulate:a", 0.0, 0.3 + 0.04 * float(n))
		tw.chain().tween_callback(func():
			if is_instance_valid(line):
				line.queue_free())


## The full-bank beat: the fifth action is the one the whole AP economy builds toward, so it gets a
## flash and its own cue rather than a louder version of the fourth.
func _on_full_bank_unleashed(combatant: Combatant, action_count: int) -> void:
	if _tier() == BattleJuice.Tier.MINIMAL:
		return
	var color: Color = advance_flourish_color(combatant, _get_job_quip_color(combatant))
	_spawn_screen_flash(Color(color.r, color.g, color.b, 0.42), 0.30)
	BattleJuice.add_trauma(0.30, Vector2.ZERO, 0.28)
	var sprite: Node2D = _get_combatant_sprite(combatant)
	if sprite and is_instance_valid(sprite):
		BattleJuice.punch_zoom(sprite.global_position, 0.05, 0.18)
	SoundManager.play_advance_state("full_bank_unleash")
	log_message("[color=gold]★ FULL BANK — %d actions ★[/color]" % action_count)


## The flourish is the first caller of the quip palette that a MONSTER can reach — every combat-quip
## site is guarded by `in player_party`, and `_get_job_quip_color` defaults a jobless combatant to
## "fighter", so an enemy Advance came out in the Fighter's red. Enemies get a neutral threat tint.
## Bone/ash, deliberately near-grey: a monster has no class, so it gets no class colour. Chosen by
## maximising distance from every job under a desaturation constraint — 0.525 from its nearest
## (cleric/bard/ninja), where the palette's own closest two jobs sit 0.350 apart. The first tint I
## picked here was 0.280 from the Fighter's orange, CLOSER than any two jobs are to each other.
const ADVANCE_FLOURISH_ENEMY_COLOR: Color = Color(0.75, 0.725, 0.65)


static func advance_flourish_color(combatant: Combatant, party_color: Color) -> Color:
	if combatant == null or not combatant.job:
		return ADVANCE_FLOURISH_ENEMY_COLOR
	return party_color


## ─── A monster's Advance and Defer, readable at a glance (struktured via main 23349) ───

## Wall-clock gap between the rising steps of an enemy's selection-time ladder, so a ×4 is heard climbing at any speed.
const ENEMY_LADDER_STEP_S: float = 0.12
const ENEMY_BRACE_COLOR: Color = Color(0.55, 0.68, 0.85)


## The cue the last Advance flourish played, so a test can tell a monster's from a PC's without hearing it.
var _last_advance_cue: String = ""
## Rungs the last selection-time ladder scheduled; 0 when sound was gated off.
var _enemy_ladder_played: int = 0


## The size of the Advance `combatant` has queued this round (its latest pending action), 0 when it queued anything else.
static func enemy_advance_count(combatant: Combatant, pending: Array) -> int:
	for i in range(pending.size() - 1, -1, -1):
		var a = pending[i]
		if a is Dictionary and a.get("combatant") == combatant:
			return (a.get("actions", []) as Array).size() if str(a.get("type", "")) == "advance" else 0
	return 0


static func enemy_advance_cue(n: int) -> String:
	return "enemy_advance_%d" % clampi(n, 2, 4)


## cowir-sfx's monster ladder (lower, minor, darker than the party's); literal keys so test_sfx_key_orphan_audit sees each.
func _play_enemy_advance_cue(n: int) -> String:
	var key: String = enemy_advance_cue(n)
	match key:
		"enemy_advance_2":
			SoundManager.play_battle("enemy_advance_2")
		"enemy_advance_3":
			SoundManager.play_battle("enemy_advance_3")
		_:
			SoundManager.play_battle("enemy_advance_4")
	return key


## At selection: the monster powers up for the Advance it just chose, and its ladder climbs to N.
func _tell_enemy_advance(combatant: Combatant) -> void:
	if combatant == null or combatant in party_members:
		return
	var n: int = enemy_advance_count(combatant, BattleManager.pending_actions)
	if n < EnemyAdvanceTell.MIN_SHOWN:
		return
	var sprite: Node2D = _get_combatant_sprite(combatant)
	if sprite == null or not is_instance_valid(sprite):
		return
	EnemyAdvanceTell.on(sprite).show_queue(n, combatant, ADVANCE_FLOURISH_ENEMY_COLOR,
		AdvanceAuraClass.should_show(_tier(), BattleJuice.flag("advance_aura")))
	_enemy_ladder_played = 0
	if not signature_sound_allowed():
		return  # a turbo/console grind would stack every monster's ladder into a drone (autogrind 23371); the tell still shows
	for k in range(2, mini(n, 4) + 1):
		_enemy_ladder_played += 1
		if k == 2:
			_play_enemy_advance_cue(k)
		else:
			get_tree().create_timer(ENEMY_LADDER_STEP_S * float(k - 2), true, false, true).timeout.connect(_play_enemy_advance_cue.bind(k))


## Each resolved sub-action spends one; the Advance's own resolution clears what is left.
func _spend_enemy_tell(combatant: Combatant, action: Dictionary) -> void:
	if combatant == null or combatant in party_members:
		return
	var sprite: Node2D = _get_combatant_sprite(combatant)
	var t: EnemyAdvanceTell = sprite.get_node_or_null(EnemyAdvanceTell.NODE_NAME) as EnemyAdvanceTell if sprite and is_instance_valid(sprite) else null
	if t == null:
		return
	if str(action.get("type", "")) == "advance":
		t.clear()
	else:
		t.spend()


## A monster's Defer: it hunkers behind a brief grey-blue shimmer, with its own cue (enemies have no menu to play one).
func _spawn_enemy_brace(sprite: Node2D) -> void:
	SoundManager.play_battle("enemy_defer")
	if sprite == null or not is_instance_valid(sprite) or _tier() == BattleJuice.Tier.MINIMAL:
		return
	BattleJuice.squash(sprite, 1.06, 0.92, 0.05, 0.18)
	var ring := Line2D.new()
	ring.name = "EnemyBrace"
	ring.width = 4.0
	ring.default_color = ENEMY_BRACE_COLOR
	ring.z_index = 60
	for i in 25:
		var ang: float = PI * (0.15 + 0.7 * float(i) / 24.0) + PI
		ring.add_point(Vector2(cos(ang), sin(ang) * 0.6) * 64.0)
	ring.position = sprite.global_position
	add_child(ring)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector2.ONE * 1.15, 0.45)
	tw.tween_property(ring, "modulate:a", 0.0, 0.5)
	tw.chain().tween_callback(func():
		if is_instance_valid(ring):
			ring.queue_free())


func _get_job_quip_color(combatant: Combatant) -> Color:
	var job_id = combatant.job.get("id", "fighter") if combatant.job else "fighter"
	return JOB_QUIP_COLORS.get(job_id, Color(0.8, 0.8, 0.8))


## Game-seconds the advance beat holds the stage before its first sub-action. Sized to the
## flourish's own tweens (0.26-0.50s across counts 2-5) so the burst finishes reading first.
static func advance_presentation_hold(count: int) -> float:
	return 0.30 + 0.04 * float(clampi(count, 2, ADVANCE_FLOURISH_RINGS.size() - 1))


## ─── Advance aura: escalates while the player QUEUES, not only when the queue resolves ───

var _advance_aura: Node2D = null
## The acting PC drawn in front of its formation while it queues, and the sibling slot it came from.
var _advance_raised_sprite: Node2D = null
var _advance_raised_index: int = -1


## Driven by the root Win98Menu's queue_changed(count, max_size), emitted after every queue
## mutation. Connected behind has_signal in BattleCommandMenu, so this lands in either fold order.
## Cards for what this turn has queued (struktured 2026-10-03). Information, so shown at every tier;
## only the motion is gated, at the same 4x line the other battle flourishes use.
var _queue_cards: AdvanceQueueCards = null


## The ONE read of what the choosing PC has queued, for any HUD (the turn-order card's icons):
## [{name, target, icon}] in queue order. Empty when no menu is open.
func queued_action_display() -> Array:
	var menu = active_win98_menu
	if menu == null or not is_instance_valid(menu):
		return []
	var out: Array = []
	for e in menu.get_queued_actions():
		out.append(AdvanceQueueCards.describe(e.get("data", {}), self, str(e.get("label", ""))))
	return out


func _update_advance_queue_cards() -> void:
	var menu = active_win98_menu
	if menu == null or not is_instance_valid(menu):
		if _queue_cards and is_instance_valid(_queue_cards):
			_queue_cards.clear()
		return
	if _queue_cards == null or not is_instance_valid(_queue_cards):
		_queue_cards = AdvanceQueueCards.new()
		_queue_cards.name = "AdvanceQueueCards"
		add_child(_queue_cards)
	var animate: bool = Engine.time_scale < 4.0 and not turbo_mode
	## The menu's description line hangs under it; count it as the menu so a downward cascade starts below it.
	var anchor: Rect2 = menu.get_global_rect()
	var tip = menu.get("_tooltip_label")
	if is_instance_valid(tip) and tip is Control and tip.is_visible_in_tree():
		anchor = anchor.merge(tip.get_global_rect())
	_queue_cards.show_queue(menu.get_queued_actions(), anchor, self, animate)


func _on_advance_queue_changed(count: int, max_size: int) -> void:
	_update_advance_queue_cards()
	var combatant: Combatant = BattleManager.current_combatant
	if combatant == null or not (combatant in party_members) or count <= 0:
		_clear_advance_aura()
		return
	if not AdvanceAuraClass.should_show(_tier(), BattleJuice.flag("advance_aura")):
		_clear_advance_aura()
		return
	var sprite: Node2D = _get_combatant_sprite(combatant)
	if sprite == null or not is_instance_valid(sprite):
		_clear_advance_aura()
		return
	_attach_advance_aura(sprite)
	_raise_advance_actor(sprite)
	var job_id: String = str(combatant.job.get("id", "")) if combatant.job else ""
	## Full bank is a property of the QUEUE the menu opened, not of a constant: max_size is 5 only at
	## +4 AP, so 5/5 there is the full bank and a 4/4 below it is not (cowir-controller's contract).
	var full_bank: bool = max_size >= BattleManager.FULL_BANK_ACTIONS and count >= max_size
	var shape: String = str(ADVANCE_FLOURISH_SHAPES.get(job_id, "sparks"))
	var rose: bool = _advance_aura.set_state(count, full_bank,
		advance_flourish_color(combatant, _get_job_quip_color(combatant)), shape)
	if not rose:
		return
	_spawn_advance_queue_pop(combatant, sprite, count, shape)
	if full_bank:
		## Direct form, never through a helper taking the key as a variable: this cue is manifest-guarded
		## and fails SILENT, so a typo would play nothing — and test_sfx_key_orphan_audit only sees a key
		## written literally at a play_advance_state call (cowir-sfx). The wrapper hid it.
		## The has_method shim here waited for this API to land (fd76239b1, 2026-09-14). It landed;
		## SoundManager has one definition and no test doubles, so the guard could never be false.
		SoundManager.play_advance_state("full_bank_charged")


## One aura per battle, re-parented to whichever PC is queueing. A child of the sprite so it follows
## the body; counter-scaled so the sheet's draw scale does not shrink it.
func _attach_advance_aura(sprite: Node2D) -> void:
	if _advance_aura == null or not is_instance_valid(_advance_aura):
		_advance_aura = AdvanceAuraClass.new()
		_advance_aura.name = "AdvanceAura"
	if _advance_aura.get_parent() != sprite:
		if _advance_aura.get_parent():
			_advance_aura.get_parent().remove_child(_advance_aura)
		sprite.add_child(_advance_aura)
	## The silhouette outline mirrors this body's own frame, so it reads beside a quip bubble that
	## covers the upper half — cowir-cutscenes measured the lead PC's bubble clamped onto its body.
	if sprite is AnimatedSprite2D:
		_advance_aura.bind_body(sprite as AnimatedSprite2D)
	var sx: float = absf(sprite.scale.x)
	var sy: float = absf(sprite.scale.y)
	_advance_aura.scale = Vector2(1.0 / sx if sx > 0.001 else 1.0, 1.0 / sy if sy > 0.001 else 1.0)


## A pop on each press that raises the count — the resolution flourish in miniature, so the queue
## feels like charging the same move rather than a different effect. The job's own glyph ring bursts
## outward (capped at the size-3 ring so a press never outgrows the payoff), with particles and a
## squash under it. The first pass had only the particles, which cowir-main could not see in frames.
func _spawn_advance_queue_pop(combatant: Combatant, sprite: Node2D, count: int, shape: String) -> void:
	var color: Color = advance_flourish_color(combatant, _get_job_quip_color(combatant))
	_spawn_advance_shape(shape, sprite.global_position, color, mini(count, 3))
	BattleJuice.spawn_burst(sprite.global_position, Vector2.UP, 3 + count * 2, color, 60.0 + 20.0 * float(count))
	if count >= 3:
		BattleJuice.squash(sprite, 1.0 + 0.015 * float(count), 1.0 - 0.01 * float(count), 0.03, 0.08)


func _clear_advance_aura() -> void:
	if _advance_aura != null and is_instance_valid(_advance_aura):
		_advance_aura.clear()
	_lower_advance_actor()


## ⛔ The disc under the feet sits on the next PC's head in the V stack, and that PC draws in front: in the
## round-1 frames the count-2 disc was behind the Cleric. The actor has stepped out, so it draws in front.
func _raise_advance_actor(sprite: Node2D) -> void:
	if sprite == _advance_raised_sprite:
		return
	_lower_advance_actor()
	var parent: Node = sprite.get_parent()
	if parent == null:
		return
	_advance_raised_sprite = sprite
	_advance_raised_index = sprite.get_index()
	parent.move_child(sprite, parent.get_child_count() - 1)


func _lower_advance_actor() -> void:
	## Untyped on purpose: a party rebuild can free the sprite, and a freed object cannot enter a typed var.
	var sprite = _advance_raised_sprite
	_advance_raised_sprite = null
	if sprite == null or not is_instance_valid(sprite) or sprite.get_parent() == null:
		return
	var parent: Node = sprite.get_parent()
	parent.move_child(sprite, clampi(_advance_raised_index, 0, parent.get_child_count() - 1))


func _try_combat_quip(quip_dict: Dictionary, combatant: Combatant) -> void:
	"""Try to show a combat quip — 30% chance, picks from job-specific or default pool"""
	if turbo_mode or randf() >= COMBAT_QUIP_CHANCE:
		return
	var job_id = combatant.job.get("id", "fighter") if combatant.job else "fighter"
	var pool = quip_dict.get(job_id, quip_dict.get("_default", []))
	if pool.is_empty():
		pool = quip_dict.get("_default", [])
	if pool.is_empty():
		return
	var line = pool[randi() % pool.size()]
	var sprite = _get_combatant_sprite(combatant)
	if sprite and is_instance_valid(sprite):
		_spawn_quip_bubble(sprite, combatant.combatant_name, line, _get_job_quip_color(combatant), 1.0)


## Track which monster types the player has encountered (persists in GameState).
## Delegates to BestiarySystem so the discovery dict has a single owner.
## Pre-fix this inlined the same `GameState.game_constants["seen_monsters"]…`
## lines that BestiarySystem.is_seen / mark_seen already implemented byte-for-
## byte; the BestiarySystem versions sat as dead code (zero callers) and would
## have drifted from these inlined copies on any future refactor.
func _is_new_monster(monster_type: String) -> bool:
	return not BestiarySystem.is_seen(monster_type)

func _mark_monster_seen(monster_type: String) -> void:
	# Tick 260: pass current map id so BestiaryMenu can show
	# "Last seen: <location>" — autobattle-planning hint.
	var loc: String = ""
	if MapSystem and "current_map_id" in MapSystem:
		loc = str(MapSystem.current_map_id)
	BestiarySystem.mark_seen(monster_type, loc)

func _show_battle_quip() -> void:
	"""Show a party member quip at battle start."""
	# Pick a random alive party member
	var alive = party_members.filter(func(m): return m is Combatant and m.is_alive)
	if alive.is_empty():
		return
	var speaker = alive[randi() % alive.size()]
	var job_id = speaker.job.get("id", "fighter") if speaker.job else "fighter"

	# Check for new monster encounter
	var has_new = false
	for enemy in test_enemies:
		if enemy and is_instance_valid(enemy):
			var mtype = enemy.get_meta("monster_type", "")
			if mtype != "" and BestiarySystem.records(enemy) and _is_new_monster(mtype):
				has_new = true
				_mark_monster_seen(mtype)

	var quip_pool: Array
	if has_new and NEW_MONSTER_QUIPS.has(job_id):
		quip_pool = NEW_MONSTER_QUIPS[job_id]
	elif BATTLE_START_QUIPS.has(job_id):
		quip_pool = BATTLE_START_QUIPS[job_id]
	else:
		return

	var quip = quip_pool[randi() % quip_pool.size()]

	# Show monster-specific encounter flavor text first
	if has_new:
		var dominant = _get_dominant_monster_type()
		if dominant in MONSTER_ENCOUNTER_TEXT:
			log_message("[color=gray][i]%s[/i][/color]" % MONSTER_ENCOUNTER_TEXT[dominant])

	log_aside("[color=#88ccff]%s:[/color] \"%s\"" % [speaker.combatant_name, quip])

	# Show as visible speech bubble above the speaker's sprite
	if not turbo_mode:
		var sprite = _get_combatant_sprite(speaker)
		if sprite and is_instance_valid(sprite):
			var border = Color(0.5, 0.8, 1.0) if has_new else _get_job_quip_color(speaker)
			_spawn_quip_bubble(sprite, speaker.combatant_name, quip, border, 2.0 if has_new else 1.5)

func show_brave_quip(combatant: Combatant, action_count: int) -> void:
	"""Show a quip when a character queues 3+ brave actions."""
	if action_count < 3:
		return
	var job_id = combatant.job.get("id", "fighter") if combatant.job else "fighter"
	if BRAVE_QUIPS.has(job_id):
		var pool = BRAVE_QUIPS[job_id]
		var quip = pool[randi() % pool.size()]
		log_aside("[color=#ffcc44]%s:[/color] \"%s\"" % [combatant.combatant_name, quip])


## Which marker enemy i of `count` stands on: one enemy takes the middle of the field, two take the ends, three take all.
## (Slot = index put a lone boss in the top slot, up in the sky, and stacked three ~200px sprites 85px apart.)
static func formation_slot(i: int, count: int) -> int:
	if count == 1:
		return 1
	if count == 2:
		return 0 if i == 0 else 2
	return i


## Cheese It! layout (256px idle figures, measured opaque bounds). The king steps
## back from the party (negative X) and the four rats stand in the grass he left,
## so they no longer sit on his cape or on "CAVE RAT KING".
const CHEESE_KING_BACK_WANTED := 80.0
const CHEESE_FIELD_LEFT_MIN := 255.0  # staff tip must stay off the left enemy panel
const CHEESE_KING_FIGURE_LEFT := 103.0
const CHEESE_KING_FIGURE_RIGHT := 102.0
const CHEESE_RAT_FIGURE_LEFT := 86.0
const CHEESE_WALL_X := 165.0  # from his ORIGINAL home; slid 50px toward the king so the wall leaves the Rogue/Bard (struktured 2026-11-29)
const CHEESE_WALL_Y := [-120.0, -40.0, 40.0, 120.0]
const CHEESE_WALL_X_STAGGER := [10.0, 24.0, 24.0, 10.0]  # middle pair slightly forward: a wall, not one blob
const CHEESE_STEP_SECS := 0.32


static func cheese_king_back_step(origin: Vector2) -> float:
	var max_step: float = origin.x - CHEESE_KING_FIGURE_LEFT - CHEESE_FIELD_LEFT_MIN
	return clampf(CHEESE_KING_BACK_WANTED, 0.0, maxf(0.0, max_step))


static func cheese_king_backed_home(origin: Vector2) -> Vector2:
	return Vector2(origin.x - cheese_king_back_step(origin), origin.y)


static func cheese_wall_slot_from_origin(origin: Vector2, idx: int) -> Vector2:
	idx = clampi(idx, 0, 3)
	return Vector2(
		origin.x + CHEESE_WALL_X + float(CHEESE_WALL_X_STAGGER[idx]),
		origin.y + float(CHEESE_WALL_Y[idx])
	)


## A Cheese It! rat stands in a vertical wall in the grass between the (stepped-back) king and the party.
func _cheese_wall_slot_position(enemy: Combatant) -> Vector2:
	var idx: int = clampi(int(enemy.get_meta("cheese_wall_index", 0)), 0, 3)
	var owner = DamageRules.cheese_wall_owner(enemy)
	var origin := Vector2(360, 360)
	if owner is Combatant:
		var owner_sprite: Node2D = _get_combatant_sprite(owner)
		if owner_sprite != null and is_instance_valid(owner_sprite):
			# Use the pre-step home if he has already yielded the front, so the wall stays put.
			if owner_sprite.has_meta("cheese_wall_origin_home"):
				origin = owner_sprite.get_meta("cheese_wall_origin_home")
			else:
				origin = owner_sprite.get_meta("home_position", owner_sprite.position)
	return cheese_wall_slot_from_origin(origin, idx)


## Click, sway, lunge and HP bars all read this rest. Keep the two books in agreement.
func _set_enemy_rest(sprite: Node2D, pos: Vector2) -> void:
	if sprite == null or not is_instance_valid(sprite):
		return
	sprite.set_meta("home_position", pos)
	var i: int = enemy_sprite_nodes.find(sprite)
	if i >= 0 and i < _enemy_base_positions.size():
		_enemy_base_positions[i] = pos


## The king yields the front as the wall scrambles in. Idempotent while a wall is already up.
func _begin_cheese_king_step_back(owner: Combatant) -> void:
	if owner == null or not is_instance_valid(owner):
		return
	var sprite: Node2D = _get_combatant_sprite(owner)
	if sprite == null or not is_instance_valid(sprite):
		return
	if sprite.has_meta("cheese_wall_origin_home"):
		return
	var origin: Vector2 = sprite.get_meta("home_position", sprite.position)
	var backed: Vector2 = cheese_king_backed_home(origin)
	if backed.x >= origin.x - 0.5:
		return  # no room to step back; leave him where he is
	sprite.set_meta("cheese_wall_origin_home", origin)
	_set_enemy_rest(sprite, backed)
	var tw := create_tween()
	tw.tween_property(sprite, "position", backed, CHEESE_STEP_SECS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Once every wall rat is down, he walks back to the home a later Cheese It! can yield again.
func _restore_cheese_king_if_wall_down(owner: Combatant) -> void:
	if owner == null or not is_instance_valid(owner):
		return
	for e in test_enemies:
		if e == null or not is_instance_valid(e) or not e.is_alive:
			continue
		if DamageRules.is_cheese_wall_minion(e) and DamageRules.cheese_wall_owner(e) == owner:
			return
	var sprite: Node2D = _get_combatant_sprite(owner)
	if sprite == null or not is_instance_valid(sprite) or not sprite.has_meta("cheese_wall_origin_home"):
		return
	var origin: Vector2 = sprite.get_meta("cheese_wall_origin_home")
	sprite.remove_meta("cheese_wall_origin_home")
	_set_enemy_rest(sprite, origin)
	var tw := create_tween()
	tw.tween_property(sprite, "position", origin, CHEESE_STEP_SECS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## The marker farthest from every enemy already standing, for a mid-battle summon; -1 when all are crowded.
func _freest_enemy_slot() -> int:
	var best := -1
	var best_d := 80.0
	for s in enemy_positions.size():
		var p: Vector2 = enemy_positions[s].global_position
		var nearest := INF
		for node in enemy_sprite_nodes:
			if is_instance_valid(node) and node.visible:
				nearest = minf(nearest, node.position.distance_to(p))
		if nearest > best_d:
			best_d = nearest
			best = s
	return best


## Beat-timed crit: a short "On beat!" / "Downbeat!" over the attacker, wall-clock so speed cannot rush it.
const BEAT_POPUP_SEC := 0.7
## The tip that says what the popup means waits for the third one: a first turn already brings its own tips, and one hit can be luck.
const BEATS_BEFORE_THE_TIP := 3
static var _beats_hit := 0


static func _explain_the_beat(parent: Node) -> void:
	_beats_hit += 1
	if _beats_hit >= BEATS_BEFORE_THE_TIP:
		TutorialHints.show(parent, "on_the_beat")


func _on_speakers_seem_late() -> void:
	if not turbo_mode and not autogrind_console_mode:
		TutorialHints.show(self, "late_speakers")


func _on_beat_hit(combatant: Combatant, kind: String) -> void:
	if turbo_mode or autogrind_console_mode:
		return
	var label := Label.new()
	label.name = "BeatPopup"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = "Downbeat!" if kind == "downbeat" else "On beat!"
	label.add_theme_font_size_override("font_size", TextScale.scaled(16))
	label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.05, 0.15))
	label.add_theme_constant_override("outline_size", 4)
	label.z_index = 60
	add_child(label)
	label.reset_size()
	label.position = _beat_popup_position(combatant, label.size)
	var tw := label.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(label, "position:y", label.position.y - 18.0, BEAT_POPUP_SEC)
	tw.tween_property(label, "modulate:a", 0.0, BEAT_POPUP_SEC).set_delay(BEAT_POPUP_SEC * 0.4)
	tw.chain().tween_callback(label.queue_free)
	_explain_the_beat(self)


## Above the attacker's sprite when it is on the field, else top-centre; clamped so the text stays on screen.
func _beat_popup_position(combatant: Combatant, box: Vector2) -> Vector2:
	var at := Vector2(size.x * 0.5, size.y * 0.2)
	var sprite: Node2D = _get_combatant_sprite(combatant)
	if sprite != null and is_instance_valid(sprite):
		at = get_global_transform_with_canvas().affine_inverse() * (sprite.get_global_transform_with_canvas().origin + Vector2(0, -64))
	var pos := at - Vector2(box.x * 0.5, box.y)
	return Vector2(clampf(pos.x, 0.0, maxf(0.0, size.x - box.x)), clampf(pos.y, 0.0, maxf(0.0, size.y - box.y)))


## #502 Muse cameo: a small banner, top-centre, naming the musician and its instrument. Wall-clock
## tween (ignores battle speed) so it is readable at any speed. Placeholder look until real cameo art.
const MUSIC_CAMEO_SHOW_SEC := 2.4
const MUSIC_CAMEO_FONT_PX := 16  # the engine default it drew at before it followed Text Size, so 100% is unchanged

func _on_muse_answered(muse_id: String, targets: Array) -> void:
	var muse: Dictionary = MuseSystem.muse(muse_id)
	if muse.is_empty():
		return
	_panels_soon()  # she lands on the beat, often while a move is being chosen, when nothing else repaints the panels
	var panel := PanelContainer.new()
	panel.name = "MusicCameoBanner"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.08, 0.2, 0.88)
	sb.border_color = Color(1.0, 0.84, 0.42)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	var label := Label.new()
	var instrument: String = str(muse.get("instrument", "music")).replace("_", " ")
	var whole: String = "%s the %s plays the %s!" % [str(muse.get("name", "?")), str(muse.get("creature", "musician")), instrument]
	label.text = whole
	label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.6))
	label.add_theme_font_size_override("font_size", TextScale.scaled(MUSIC_CAMEO_FONT_PX))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(label)
	panel.z_index = 50
	add_child(panel, true)  # a hand-over has two up: both keep a name that can be found
	_fit_between_the_side_panels(panel, label)
	panel.position.y = banner_top()  # under the round line, which wraps to two at the largest Text Size
	if not _slide_caption_off_the_fighters(panel):
		var whole_tall: float = panel.size.y
		_refit_caption(panel, label, "%s plays the %s!" % [str(muse.get("name", "?")), instrument])
		## No clear spot at all: the whole line, unless it wraps and so covers twice as much of them (200%).
		if not _slide_caption_off_the_fighters(panel) and whole_tall <= panel.size.y:
			_refit_caption(panel, label, whole)
	panel.modulate.a = 0.0
	var tw := panel.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(panel, "modulate:a", 1.0, 0.25)
	tw.tween_interval(MUSIC_CAMEO_SHOW_SEC)
	tw.tween_property(panel, "modulate:a", 0.0, 0.4)
	tw.tween_callback(panel.queue_free)
	if _muse_landing:
		var on: Variant = _muse_cameos.get(muse_id)
		if is_instance_valid(on):
			on.meet(_muse_audience(targets))
		return
	var cameo := _stage_muse(muse, targets)
	if cameo != null:
		cameo.landed.connect(_play_muse_cue.bind(muse_id))  # on the beat she lands on


func _refit_caption(panel: PanelContainer, label: Label, text: String) -> void:
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.custom_minimum_size = Vector2.ZERO
	_fit_between_the_side_panels(panel, label)


## Moves the caption sideways to the nearest spot that covers no fighter; false, with nothing moved, when the field has none (it cut the top hero's hair).
func _slide_caption_off_the_fighters(panel: Control) -> bool:
	var here := Rect2(panel.position, panel.size)
	var field := _muse_field()
	var fighters: Array[Rect2] = []
	for s in party_sprite_nodes + enemy_sprite_nodes:
		if is_instance_valid(s) and s.visible:
			var fig: Rect2 = AdvanceAuraClass.figure_rect_in_sprite(s, &"idle")
			if fig.has_area():
				fighters.append(Rect2(s.get_meta("home_position", s.position) + fig.position, fig.size))
	var spots: Array[float] = [here.position.x]
	for f in fighters:
		spots.append(f.position.x - SIDE_PANEL_GAP - here.size.x)
		spots.append(f.end.x + SIDE_PANEL_GAP)
	spots.sort_custom(func(a: float, b: float) -> bool: return absf(a - here.position.x) < absf(b - here.position.x))
	for x in spots:
		var spot := Rect2(Vector2(x, here.position.y), here.size)
		if x != here.position.x and (x < field.x or spot.end.x > field.y):
			continue
		if not fighters.any(func(f: Rect2) -> bool: return f.intersects(spot)):
			panel.position.x = x
			return true
	return false


## A booked Muse waits for her solo here; BattleManager.muse_lands applies her effect on its first beat and answers with muse_answered.
var _muse_cue: MuseCue = null
var _muse_landing: bool = false

## struktured 2026-12-23: missing the Muses at speed is "a classic vs automated gaming tension". In turbo and the grind console nobody comes: no figure, no effect, no caption.
func _nobody_is_listening() -> bool:
	return turbo_mode or autogrind_console_mode


func _on_muse_booked() -> void:
	if not _nobody_is_listening():
		_muse_cue.book()


func _on_muse_due(act: Dictionary) -> void:
	if _nobody_is_listening():
		_muse_cue.cancel()
		return
	var muse: Dictionary = MusicMechanics.muse_for_instrument(str(act["instrument"]))
	var cameo := _stage_muse(muse, [], act)
	if cameo != null:
		cameo.landed.connect(_play_muse_cue.bind(str(muse["id"])))


func _on_muse_lands(act: Dictionary) -> void:
	if _nobody_is_listening():
		_muse_cue.cancel()
		return
	_muse_landing = true
	BattleManager.muse_lands(MusicMechanics.muse_for_instrument(str(act["instrument"])))
	_muse_landing = false


## Her playing: `beats` of `beat_sec` on this song, 0 when there is none to follow. No arrival chime (struktured 2026-12-23: "distracting"); without a tune of her own she is silent.
func _play_muse_cue(_beats: int, _beat_sec: float, _muse_id: String) -> void:
	pass


## The Muse in her side's front corner. A second call has whoever is on finish on the next beat first. No sheet, turbo, the grind console or a boss mid-speech leaves the banner alone. Nothing here waits or holds the fight.
var _muse_cameos: Dictionary = {}

func _stage_muse(muse: Dictionary, targets: Array, act: Dictionary = {}) -> MuseCameo:
	var for_party: bool = str(muse.get("target", "party")) != "enemies"
	if turbo_mode or autogrind_console_mode:
		return null
	if _battle_dialogue != null and is_instance_valid(_battle_dialogue) and _battle_dialogue.visible:
		return null  # the boss is speaking, over the corners she would use
	var sheet: SpriteFrames = MuseCameo.frames_for(str(muse.get("id", "")))
	if sheet == null:
		return null
	var field := _muse_field()
	if not MuseCameo.fits(sheet, field.x, field.y):
		return null
	var after := 0.0
	for key in _muse_cameos:
		if act.is_empty() and is_instance_valid(_muse_cameos[key]):  # in a hand-over each leaves on her own last note
			after = maxf(after, _muse_cameos[key].bow_out())
	var cameo := MuseCameo.new()
	cameo.name = "MuseCameo"
	cameo.act = act
	cameo.avoid = _muse_blocks.bind(cameo)
	cameo.menu_rect = _open_menu_rect
	_muse_cameos[for_party if act.is_empty() else str(muse["id"])] = cameo
	add_child(cameo)
	cameo.setup(str(muse.get("id", "")), sheet, for_party, _chosen_scale() > 0.625, field.x, field.y, _muse_floor_y(), _muse_audience(targets), after)
	return cameo


## The open command menu with every submenu beside it, or an empty rect.
func _open_menu_rect() -> Rect2:
	var out := Rect2()
	var m: Variant = active_win98_menu
	while is_instance_valid(m) and m.visible:
		var r := Rect2(m.position, m.size)
		out = out.merge(r) if out.has_area() else r
		m = m.submenu
	return out


func _muse_audience(targets: Array) -> Array:
	var audience: Array = []
	for c in targets:
		if not is_instance_valid(c):
			continue
		var s: Node2D = _get_combatant_sprite(c)
		if s is AnimatedSprite2D:
			audience.append({"sprite": s, "animator": _get_combatant_animator(c), "fighter": c})
	return audience


## The field between the side panels, as (left, right): the widest left-column panel on screen, and the PARTY panel, which grows with Text Size.
func _muse_field() -> Vector2:
	var out := Vector2(0.0, size.x)
	for pname in ["EnemyStatusPanel", "BattleLogPanel", "CTBTimeline"]:
		var c := get_node_or_null("UI/" + pname) as Control
		if c and c.is_visible_in_tree():
			out.x = maxf(out.x, c.get_global_rect().end.x)
	var party := get_node_or_null("UI/PartyStatusPanel") as Control
	if party and party.is_visible_in_tree():
		out.y = party.get_global_rect().position.x
	return out + Vector2(8.0, -8.0)


## On the grass, and above the input hint bar however many lines it wraps to.
func _muse_floor_y() -> float:
	var floor_y := minf(size.y * 0.872, menu_floor_y())
	var strip := get_node_or_null("UI/BattleLogStrip") as Control
	if strip == null or not strip.is_visible_in_tree():
		return floor_y
	# The log strip grows with Text Size, and between choosing and attacking: she stands clear of the tallest it gets while she is on.
	return minf(floor_y, float(strip.call("highest_top")) if strip.has_method("highest_top") else strip.get_global_rect().position.y)


## What a Muse slides along to be clear of: fighters, their name plates, and most of all the open menu.
func _muse_blocks(newcomer: MuseCameo = null) -> Array:
	var out: Array = []
	for m in _muse_cameos.values():
		if is_instance_valid(m) and m != newcomer and not m.act.is_empty():
			out.append({"rect": m.body_rect(), "weight": 2.0})
	for s in party_sprite_nodes + enemy_sprite_nodes:
		if not is_instance_valid(s) or not s.visible:
			continue
		var fig: Rect2 = AdvanceAuraClass.figure_rect_in_sprite(s, &"idle")
		out.append({"rect": Rect2(s.get_meta("home_position", s.position) + fig.position, fig.size), "weight": 1.0})
		for c in s.get_children():
			if c is Control and c.is_visible_in_tree():
				var at: Transform2D = c.get_global_transform()
				out.append({"rect": Rect2(at.origin, c.size * at.get_scale().abs()), "weight": 3.0})
	var menu := _open_menu_rect()
	if menu.has_area():
		out.append({"rect": menu, "weight": 6.0})
	return out
