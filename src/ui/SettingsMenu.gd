extends Control
class_name SettingsMenu

## Settings Menu - Game settings including encounter rate selector

signal closed()
signal settings_changed(setting: String, value: Variant)
signal quit_to_title()
signal start_boss_battle(boss_id: String)
signal teleport_requested(map_id: String, spawn_point: String)

## The companion tips row; the %s is his display name.
const COMPANION_TIPS_LABEL := "%s menu tips"
## Encounter rate presets (default 100%)
const ENCOUNTER_PRESETS = [0.0, 0.25, 0.50, 0.75, 1.0, 1.5, 2.0]
const ENCOUNTER_LABELS = ["0", "25", "50", "75", "100", "150", "200"]  # % shown in title

## Volume presets (0-100%)
const VOLUME_PRESETS = [0, 25, 50, 75, 100]
const VOLUME_LABELS = ["0", "25", "50", "75", "100"]

## Same ladder as the in-battle button (preload, not load() — a failed load used to drop the index write).
const BATTLE_SPEED_PRESETS: Array[float] = BattleSpeed.BATTLE_SPEEDS
const BATTLE_SPEED_LABELS: Array[String] = BattleSpeed.BATTLE_SPEED_LABELS

## Text speed presets
const TEXT_SPEED_PRESETS = ["slow", "normal", "fast", "instant"]
const TEXT_SPEED_LABELS = ["Slow", "Normal", "Fast", "Instant"]

## Tick 222: text size scale presets — accessibility. Consumers multiply base font sizes by the float.
const TEXT_SIZE_PRESETS: Array = [0.8, 1.0, 1.25, 1.5, 2.0]
const TEXT_SIZE_LABELS: Array = ["80%", "100%", "125%", "150%", "200%"]
const SOUND_DELAY_PRESETS: Array = [0, 50, 100, 150, 200, 250]
const SOUND_DELAY_LABELS: Array = ["0 ms", "50 ms", "100 ms", "150 ms", "200 ms", "250 ms"]

## Current settings
var encounter_rate: float = 1.0  # Default 100%
var encounter_preset_index: int = 4  # Index into ENCOUNTER_PRESETS (100%)
var debug_log_enabled: bool = false  # Default off
var show_controller_overlay: bool = true  # Default on
var music_volume: int = 100  # 0-100
var music_volume_index: int = 4
var sfx_volume: int = 100  # 0-100
var sfx_volume_index: int = 4
var voice_volume: int = 100  # 0-100
var voice_volume_index: int = 4
var battle_speed: float = BattleSpeed.DEFAULT_BATTLE_SPEED
var battle_speed_index: int = BattleSpeed.DEFAULT_BATTLE_SPEED_INDEX
var text_speed: String = "normal"
var text_speed_index: int = 1
# Tick 222: text size scale (accessibility). Defaults to 100% (index 1).
var text_size_scale: float = 1.0
var text_size_index: int = 1
# Tick 226: color-blind friendly palette for damage popups.
var color_blind_mode: bool = false
var reduce_flashes: bool = false
var sound_delay_index: int = 0
var screen_shake_enabled: bool = true
var advance_commits_at_limit: bool = false
var left_right_confirm: bool = false
var voiced_dialogue_enabled: bool = false
var companion_menu_tips: bool = true

## The 'ridiculous menu of toggles' (struktured 2026-08-14) — [flag_key, label, description]; audio lanes append theirs here
const BATTLE_FX_FLAGS := [
	["camera_zoom", "Camera Punch", "The camera leans into every hit"],
	["hit_sparks", "Hit Sparks", "Tiny victories, rendered as particles"],
	["afterimages", "Afterimages", "Lunges leave ghosts of your commitment"],
	["squash_stretch", "Squash & Stretch", "The laws of cartoon physics apply"],
	["hit_stop", "Hit-Stop", "Time flinches on contact"],
	["anticipation", "Anticipation", "A little step back before every strike"],
	["death_dissolve", "Death Dissolve", "Enemies exit pixel by pixel"],
	["chip_hp_bars", "Chip HP Bars", "HP bars remember what you just did to them"],
	["targeting_dim", "Targeting Dim", "Menus step aside while you aim"],
	["steal_sauce", "Steal Sauce", "Thieves travel with style"],
	["env_pulse", "Arena Thump", "Heavy hits rattle the scenery"],
	["rumble", "Pad Rumble", "The controller flinches with you"],
	["arena_unrest", "Arena Unrest", "Phase-2 bosses unsettle the ground itself"],
	["victory_flourish", "Victory Flourish", "The win gets a slam, cards, and confetti-adjacent behavior"],
	["menu_motion", "Menu Motion", "Command menus arrive instead of appearing"],
	["ctb_motion", "Turn Order Motion", "The timeline breathes when your turn comes up"],
	["target_pulse", "Target Pulse", "The cursor insists on the thing you picked"],
	["audio_crit_thud", "Crit Thud", "Critical hits get a low body under the cue"],
	["audio_kill_duck", "Death Duck", "The music steps back when something dies"],
	["full_render_on_autobattle", "Autobattle Spectacle", "Automated turns get the full cinematic too"],
	["advance_aura", "Advance Aura", "Your ambition glows brighter with every queued action"],
	["class_attack_fx", "Class Attack Style", "Every class hits in its own handwriting"],
]
var dash_always_on: bool = false  # Item 9: dash without holding the button
var llm_enabled: bool = LLMContext.dynamic_dialogue_default()  # off by default on web and Android
## The master switch: LLMService.is_available() is false without it; test_dynamic_dialogue_says_it_is_the_master_switch.
const DYNAMIC_DIALOGUE_DESCRIPTION := "Master switch for every AI feature: NPC talk, boss lines, and each AI option below need it ON"
var boss_llm_strategy_enabled: bool = false  # Phase 1 boss-AI strategic-intent toggle (opt-in)
## Names exactly BattleManager's strategy allowlist; test_the_boss_strategy_setting_names_its_bosses derives it.
const BOSS_STRATEGY_DESCRIPTION := "Mordaine and the four W1 dragons choose their plans with AI (needs Dynamic Dialogue ON)"
var party_llm_dialogue_enabled: bool = false  # Party LLM combat-line toggle (opt-in)
var llm_custom_backend_enabled: bool = false  # tick 40: BYOK master switch (opt-in; web build hides entirely)
## Names every rebalance trigger GameLoop fires; test_a_rebalance_says_when_it_runs derives that set.
## Off still plays scripted lines (BattleManager's fallback); test_party_dialogue_says_scripted_lines_play_without_it.
const PARTY_DIALOGUE_DESCRIPTION := "Party battle lines are written live by the AI instead of scripted (needs Dynamic Dialogue ON)"
const REBALANCE_DESCRIPTION := "Retunes difficulty itself: after wipes and boss wins, small confident nudges apply at once; bigger ones, and any from level-ups or new areas, wait for your review (needs Dynamic Dialogue ON)"
## Every provider it names is a BYOKConfigPanel preset; test_the_byok_setting_says_what_it_is.
const BYOK_DESCRIPTION := "Use your own AI server or API key: OpenAI, OpenRouter, Groq, local Ollama and more. Set it up in 'Set Up Your AI Server' below."
var llm_rebalance_enabled: bool = false  # tick 42: LLM-guided rebalance daemon (opt-in)
var debug_all_pcs_unlocked: bool = false  # Bypass spotlight gates; only visible when debug_log_enabled
var dev_full_kits: bool = false  # Item 18: grant all level-gated abilities to the party (testing)
var dev_voice_every_line: bool = false  # Every party-line trigger speaks, no cooldown (testing the voice pack)


## Persist + apply the dev kit grant/strip to the live party.
func _apply_dev_full_kits() -> void:
	if GameState and "game_constants" in GameState:
		GameState.game_constants["dev_full_kits"] = dev_full_kits
	var game_loop = get_tree().root.get_node_or_null("GameLoop")
	if game_loop and "party" in game_loop and JobSystem and JobSystem.has_method("set_dev_full_kits"):
		JobSystem.set_dev_full_kits(dev_full_kits, game_loop.party)

## UI State
var selected_index: int = 0
var _settings_items: Array = []
## ScrollContainer holding the setting rows; navigation auto-scrolls it so the
## selected row stays visible (mirrors TeleportMenu.gd scroll-follow). Without
## this, the bottom action rows are unreachable and the cursor goes off-screen.
var _scroll: ScrollContainer = null
var _footer: Label = null
var _controls_submenu_open: bool = false
var _nav_repeat := MenuRepeat.new()
var _jukebox_submenu_open: bool = false
var _boss_submenu_open: bool = false
var _teleport_submenu_open: bool = false
var _rebalance_review_open: bool = false  ## tick 49
var _byok_config_open: bool = false  ## tick 50
var _live_voice_config_open: bool = false
var can_reach_servers: bool = LLMContext.can_reach_a_server()  ## False hides the server rows; a test sets it before _ready
var show_debug_rows: bool = not Version.is_demo()  ## False hides every Debug and Dev row and what they open; a test sets it before _ready
var show_llm_rows: bool = LLMContext.llm_possible()  ## False hides the four LLM switches; a test sets it before _ready
var _rebalance_history_open: bool = false  ## tick 54
## When true, hides the "Quit to Title" action (we're already on the title screen)
var from_title: bool = false

## Style
const BG_COLOR = Color(0.05, 0.05, 0.1, 0.95)
const PANEL_COLOR = Color(0.1, 0.1, 0.15)
const BORDER_LIGHT = RetroPanel.BORDER_LIGHT
const BORDER_SHADOW = RetroPanel.BORDER_SHADOW
const SELECTED_COLOR = Color(0.2, 0.3, 0.5)
const TEXT_COLOR = Color(1.0, 1.0, 1.0)
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)
## In-row information on a row that can be highlighted: readable on SELECTED_COLOR, where the disabled grey is ~1.5:1.
const SUBTITLE_COLOR = Color(0.72, 0.75, 0.85)
const OPTION_BG = Color(0.15, 0.15, 0.2)
const OPTION_SELECTED = Color(0.3, 0.5, 0.8)


func _ready() -> void:
	# Load current settings from GameState
	if GameState:
		if "encounter_rate_multiplier" in GameState:
			encounter_rate = GameState.encounter_rate_multiplier
			encounter_preset_index = _find_closest_preset(encounter_rate)
		if "debug_log_enabled" in GameState:
			debug_log_enabled = GameState.debug_log_enabled
		if "show_controller_overlay" in GameState:
			show_controller_overlay = GameState.show_controller_overlay
		if "music_volume" in GameState:
			music_volume = GameState.music_volume
			music_volume_index = _find_volume_preset(music_volume)
		if "sfx_volume" in GameState:
			sfx_volume = GameState.sfx_volume
			sfx_volume_index = _find_volume_preset(sfx_volume)
		if "voice_volume" in GameState:
			voice_volume = GameState.voice_volume
			voice_volume_index = _find_volume_preset(voice_volume)
		if "default_battle_speed" in GameState:
			battle_speed = GameState.default_battle_speed
			battle_speed_index = _find_battle_speed_preset(battle_speed)
		if "text_speed" in GameState:
			text_speed = GameState.text_speed
			text_speed_index = TEXT_SPEED_PRESETS.find(text_speed)
			if text_speed_index < 0:
				text_speed_index = 1
		if "voiced_dialogue_enabled" in GameState:
			voiced_dialogue_enabled = GameState.voiced_dialogue_enabled
		# Tick 222: text size scale (accessibility).
		if "text_size_scale" in GameState:
			text_size_scale = float(GameState.text_size_scale)
			text_size_index = TEXT_SIZE_PRESETS.find(text_size_scale)
			if text_size_index < 0:
				text_size_index = 1
		# Tick 226: color-blind friendly damage colors (accessibility).
		if "color_blind_mode" in GameState:
			color_blind_mode = bool(GameState.color_blind_mode)
		if "reduce_flashes" in GameState:
			reduce_flashes = bool(GameState.reduce_flashes)
		sound_delay_index = maxi(0, SOUND_DELAY_PRESETS.find(GameState.sound_delay_ms))
		if "screen_shake_enabled" in GameState:
			screen_shake_enabled = GameState.screen_shake_enabled
		if "advance_commits_at_limit" in GameState:
			advance_commits_at_limit = bool(GameState.advance_commits_at_limit)
		if "left_right_confirm" in GameState:
			left_right_confirm = bool(GameState.left_right_confirm)
		if "companion_menu_tips" in GameState:
			companion_menu_tips = bool(GameState.companion_menu_tips)
		if "dash_always_on" in GameState:
			dash_always_on = GameState.runs_without_holding()
		if "llm_enabled" in GameState:
			llm_enabled = GameState.llm_enabled
		if "boss_llm_strategy_enabled" in GameState:
			boss_llm_strategy_enabled = GameState.boss_llm_strategy_enabled
		if "party_llm_dialogue_enabled" in GameState:
			party_llm_dialogue_enabled = GameState.party_llm_dialogue_enabled
		if "llm_custom_backend_enabled" in GameState:
			llm_custom_backend_enabled = GameState.llm_custom_backend_enabled
		if "llm_rebalance_enabled" in GameState:
			llm_rebalance_enabled = GameState.llm_rebalance_enabled
		if "debug_all_pcs_unlocked" in GameState:
			debug_all_pcs_unlocked = GameState.debug_all_pcs_unlocked
		if "game_constants" in GameState:
			dev_full_kits = bool(GameState.game_constants.get("dev_full_kits", false))
			dev_voice_every_line = bool(GameState.game_constants.get("dev_voice_every_line", false))
	_build_ui()
	_play_open_animation()


func _find_closest_preset(value: float) -> int:
	"""Find the closest preset index to the given value"""
	var best_index = 4  # Default to 100%
	var best_diff = 999.0
	for i in range(ENCOUNTER_PRESETS.size()):
		var diff = abs(ENCOUNTER_PRESETS[i] - value)
		if diff < best_diff:
			best_diff = diff
			best_index = i
	return best_index


func _find_volume_preset(value: int) -> int:
	"""Find the closest volume preset index"""
	var best_index = 4  # Default to 100
	var best_diff = 999
	for i in range(VOLUME_PRESETS.size()):
		var diff = abs(VOLUME_PRESETS[i] - value)
		if diff < best_diff:
			best_diff = diff
			best_index = i
	return best_index


func _find_battle_speed_preset(value: float) -> int:
	"""Find the closest battle speed preset index"""
	var best_index = BattleSpeed.DEFAULT_BATTLE_SPEED_INDEX
	var best_diff = 999.0
	for i in range(BATTLE_SPEED_PRESETS.size()):
		var diff = abs(BATTLE_SPEED_PRESETS[i] - value)
		if diff < best_diff:
			best_diff = diff
			best_index = i
	return best_index


func _build_ui() -> void:
	"""Build the settings UI.

	Layout overview (overflow-safe):
	  panel
	  +-- panel_bg       (ColorRect, full-rect)
	  +-- border         (RetroPanel beveled edge)
	  +-- title          (Label, pinned at y=8, outside scroll)
	  +-- scroll         (ScrollContainer, fills panel between title and footer)
	  |   `-- vbox       (VBoxContainer — all rows grow downward freely)
	  |       +-- encounter_item
	  |       +-- debug_item
	  |       +-- … (all setting rows)
	  |       `-- actions_box (VBoxContainer for action buttons)
	  `-- footer         (Label, pinned at bottom, outside scroll)

	The ScrollContainer clips and scrolls only the inner VBox, so no
	matter how many debug action buttons are added the panel never overflows.
	"""
	for child in get_children():
		child.queue_free()
	_settings_items.clear()

	# Full screen background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Main panel — fixed frame; content scrolls inside it.
	var panel = Control.new()
	panel.position = Vector2(size.x * 0.2, size.y * 0.04)
	panel.size = Vector2(size.x * 0.6, size.y * 0.92)
	add_child(panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(panel_bg)

	# Beveled retro border
	RetroPanel.add_border(panel, panel.size, BORDER_LIGHT, BORDER_SHADOW)

	# Title — pinned above the scroll area. Height follows the font, not a 40px constant.
	var title = Label.new()
	title.name = "ScreenTitle"
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", TextScale.scaled(18))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	panel.add_child(title)
	var title_bottom := MenuChrome.place_header(title, null, panel.size.x, 8.0, false, 16.0)

	# ── ScrollContainer ──────────────────────────────────────────────────
	# Occupies the space between title and footer; vertical scroll only.
	# Cached on _scroll so _update_selection can auto-scroll to the selected row.
	# Height is corrected after the footer is measured.
	var scroll = ScrollContainer.new()
	## Inset by the bevel: at x 0 the cursor's highlight painted over the panel's left border strip.
	scroll.position = Vector2(RetroPanel.TILE_SIZE, title_bottom + 4.0)
	scroll.size = Vector2(panel.size.x - 2.0 * RetroPanel.TILE_SIZE, maxf(40.0, panel.size.y - scroll.position.y - 48.0))
	# 8 px right margin (the label already sits at x=8) plus the scrollbar reserve.
	# The extra 16 was enough unused air that the Debug Log line wrapped at 100% in Cowir Pixel.
	_desc_w = maxf(120.0, scroll.size.x - DESC_SCROLLBAR_RESERVE - 8.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	panel.add_child(scroll)
	_scroll = scroll

	# Inner VBoxContainer — rows stack top-to-bottom, no manual y positions.
	var vbox = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 0)
	scroll.add_child(vbox)

	# ── Setting rows — added in display order to vbox ────────────────────

	# Encounter Rate setting
	var encounter_item = _create_option_setting(
		"Encounter Rate (%)",
		"Controls random battle frequency",
		ENCOUNTER_LABELS,
		encounter_preset_index,
		0
	)
	vbox.add_child(encounter_item)
	_settings_items.append({"control": encounter_item, "type": "option", "id": "encounter_rate"})
	MenuMouseHelper.make_clickable(encounter_item, 0, 400, 80,
		_on_setting_click.bind(0), _on_setting_hover.bind(0))

	# Debug Log toggle
	if show_debug_rows:
		var debug_idx: int = _settings_items.size()
		var debug_item = _create_toggle_setting(
			"Debug Log",
			"Show debug messages on screen — also unlocks Advanced/Meta jobs and the debug actions below",
			debug_log_enabled,
			debug_idx
		)
		vbox.add_child(debug_item)
		_settings_items.append({"control": debug_item, "type": "toggle", "id": "debug_log"})
		MenuMouseHelper.make_clickable(debug_item, debug_idx, 400, 60,
			_on_setting_click.bind(debug_idx), _on_setting_hover.bind(debug_idx))

	# Controller Overlay toggle
	var overlay_idx: int = _settings_items.size()
	var overlay_item = _create_toggle_setting(
		"Controller Overlay",
		"Show button hints during autogrind/battle",
		show_controller_overlay,
		overlay_idx
	)
	vbox.add_child(overlay_item)
	_settings_items.append({"control": overlay_item, "type": "toggle", "id": "controller_overlay"})
	MenuMouseHelper.make_clickable(overlay_item, overlay_idx, 400, 60,
		_on_setting_click.bind(overlay_idx), _on_setting_hover.bind(overlay_idx))

	# Music Volume
	var music_idx: int = _settings_items.size()
	var music_item = _create_volume_setting(
		"Music Volume",
		"Background music volume",
		VOLUME_LABELS,
		music_volume_index,
		music_idx
	)
	vbox.add_child(music_item)
	_settings_items.append({"control": music_item, "type": "volume", "id": "music_volume"})
	MenuMouseHelper.make_clickable(music_item, music_idx, 400, 60,
		_on_setting_click.bind(music_idx), _on_setting_hover.bind(music_idx))

	# SFX Volume
	var sfx_idx: int = _settings_items.size()
	var sfx_item = _create_volume_setting(
		"SFX Volume",
		"Sound effects volume",
		VOLUME_LABELS,
		sfx_volume_index,
		sfx_idx
	)
	vbox.add_child(sfx_item)
	_settings_items.append({"control": sfx_item, "type": "volume", "id": "sfx_volume"})
	MenuMouseHelper.make_clickable(sfx_item, sfx_idx, 400, 60,
		_on_setting_click.bind(sfx_idx), _on_setting_hover.bind(sfx_idx))

	# Battle Speed Default
	var speed_idx: int = _settings_items.size()
	var speed_item = _create_option_setting_small(
		"Battle Speed Default",
		"Default battle animation speed",
		BATTLE_SPEED_LABELS,
		battle_speed_index,
		speed_idx,
		_battle_speed_chip_width()
	)
	vbox.add_child(speed_item)
	_settings_items.append({"control": speed_item, "type": "battle_speed", "id": "battle_speed"})
	MenuMouseHelper.make_clickable(speed_item, speed_idx, 400, 60,
		_on_setting_click.bind(speed_idx), _on_setting_hover.bind(speed_idx))

	# Text Speed
	var text_idx: int = _settings_items.size()
	var text_item = _create_option_setting_small(
		"Text Speed",
		"Dialogue text display speed",
		TEXT_SPEED_LABELS,
		text_speed_index,
		text_idx
	)
	vbox.add_child(text_item)
	_settings_items.append({"control": text_item, "type": "text_speed", "id": "text_speed"})
	MenuMouseHelper.make_clickable(text_item, text_idx, 400, 60,
		_on_setting_click.bind(text_idx), _on_setting_hover.bind(text_idx))

	# Screen Shake toggle
	var shake_idx: int = _settings_items.size()
	var shake_item = _create_toggle_setting(
		"Screen Shake",
		"Enable camera shake on hits and effects",
		screen_shake_enabled,
		shake_idx
	)
	vbox.add_child(shake_item)
	_settings_items.append({"control": shake_item, "type": "toggle", "id": "screen_shake"})
	MenuMouseHelper.make_clickable(shake_item, shake_idx, 400, 60,
		_on_setting_click.bind(shake_idx), _on_setting_hover.bind(shake_idx))

	# Voice Volume (cowir-music, 2026-11-30): the Voice bus. Dynamic idx, so nothing below renumbers.
	var voice_vol_idx: int = _settings_items.size()
	var voice_vol_item = _create_volume_setting(
		"Voice Volume",
		"Spoken lines: battle quips and voiced dialogue",
		VOLUME_LABELS,
		voice_volume_index,
		voice_vol_idx
	)
	vbox.add_child(voice_vol_item)
	_settings_items.append({"control": voice_vol_item, "type": "volume", "id": "voice_volume"})
	MenuMouseHelper.make_clickable(voice_vol_item, voice_vol_idx, 400, 60,
		_on_setting_click.bind(voice_vol_idx), _on_setting_hover.bind(voice_vol_idx))

	# Voiced Dialogue (Carmelo via obs, 2026-11-29). Off until the player turns it on.
	var voiced_idx: int = _settings_items.size()
	var voiced_item = _create_toggle_setting(
		"Voiced Dialogue",
		"Play recorded voices for the party's dialogue lines, when a clip exists",
		voiced_dialogue_enabled,
		voiced_idx
	)
	vbox.add_child(voiced_item)
	_settings_items.append({"control": voiced_item, "type": "toggle", "id": "voiced_dialogue"})
	MenuMouseHelper.make_clickable(voiced_item, voiced_idx, 400, 60,
		_on_setting_click.bind(voiced_idx), _on_setting_hover.bind(voiced_idx))

	# Advance/Confirm split (work order 2026-09-14). Dynamic idx like every row below, so nothing renumbers.
	var adv_idx: int = _settings_items.size()
	var adv_item = _create_toggle_setting(
		"Advance Also Commits",
		"Off: Advance only queues, Confirm ends the turn. On: filling the queue ends it",
		advance_commits_at_limit,
		adv_idx
	)
	vbox.add_child(adv_item)
	_settings_items.append({"control": adv_item, "type": "toggle", "id": "advance_commits_at_limit"})
	MenuMouseHelper.make_clickable(adv_item, adv_idx, 400, 60,
		_on_setting_click.bind(adv_idx), _on_setting_hover.bind(adv_idx))

	# Carmelo 2026-11-06: Left/Right confirm and back, off unless the player turns it on.
	var lr_idx: int = _settings_items.size()
	var lr_item = _create_toggle_setting(
		"Left/Right Confirm",
		"Off: Left and Right never confirm or go back. On: Left confirms, Right goes back",
		left_right_confirm,
		lr_idx
	)
	vbox.add_child(lr_item)
	_settings_items.append({"control": lr_item, "type": "toggle", "id": "left_right_confirm"})
	MenuMouseHelper.make_clickable(lr_item, lr_idx, 400, 60,
		_on_setting_click.bind(lr_idx), _on_setting_hover.bind(lr_idx))

	# struktured t366u: the companion's field-menu tip. The row exists only once he walks with the party.
	if CompanionAsk.is_available():
		var tips_idx: int = _settings_items.size()
		var tips_item = _create_toggle_setting(
			COMPANION_TIPS_LABEL % CompanionData.DISPLAY_NAME,
			"On: %s pops up with a suggestion when the field menu opens" % CompanionData.DISPLAY_NAME,
			companion_menu_tips,
			tips_idx
		)
		vbox.add_child(tips_item)
		_settings_items.append({"control": tips_item, "type": "toggle", "id": "companion_menu_tips"})
		MenuMouseHelper.make_clickable(tips_item, tips_idx, 400, 60,
			_on_setting_click.bind(tips_idx), _on_setting_hover.bind(tips_idx))

	# Item 9: dash always-on (testing/accessibility) — hold-to-dash works regardless.
	var dash_idx: int = _settings_items.size()
	var dash_item = _create_toggle_setting(
		"Dash: Always On",
		"Run all the time: a remote has no button to hold. Off: walk." if KeyLabel.remote_only() else "Move at dash speed without holding the dash button (Shift or A; the left face button on a pad)",
		dash_always_on,
		dash_idx
	)
	vbox.add_child(dash_item)
	_settings_items.append({"control": dash_item, "type": "toggle", "id": "dash_always_on"})
	MenuMouseHelper.make_clickable(dash_item, dash_idx, 400, 60,
		_on_setting_click.bind(dash_idx), _on_setting_hover.bind(dash_idx))

	# Tick 222: text size scale (accessibility). Append with dynamic idx so the LLM section below stays a clean append. Consumers (CutsceneDialogue etc.) multiply base font sizes by GameState.text_size_scale.
	var text_size_idx: int = _settings_items.size()
	var text_size_item = _create_option_setting_small(
		"Text Size",
		"Scale dialogue text size (accessibility)",
		TEXT_SIZE_LABELS,
		text_size_index,
		text_size_idx
	)
	vbox.add_child(text_size_item)
	_settings_items.append({"control": text_size_item, "type": "text_size", "id": "text_size"})
	MenuMouseHelper.make_clickable(text_size_item, text_size_idx, 400, 60,
		_on_setting_click.bind(text_size_idx), _on_setting_hover.bind(text_size_idx))

	var delay_idx: int = _settings_items.size()
	var delay_item = _create_option_setting_small(
		"Sound Delay",
		"For a TV or wireless speakers that play sound late: raise it until attacks you time to the music say \"On beat!\"",
		SOUND_DELAY_LABELS,
		sound_delay_index,
		delay_idx
	)
	vbox.add_child(delay_item)
	_settings_items.append({"control": delay_item, "type": "option", "id": "sound_delay"})
	MenuMouseHelper.make_clickable(delay_item, delay_idx, 400, 60,
		_on_setting_click.bind(delay_idx), _on_setting_hover.bind(delay_idx))

	# Tick 226: color-blind friendly palette toggle (accessibility). Swaps damage popup colors to deuteranopia-safe alternatives (cyan heal, yellow crit).
	var cb_idx: int = _settings_items.size()
	var cb_item = _create_toggle_setting(
		"Color-blind Friendly",
		"Cyan/yellow damage popups (vs green/orange)",
		color_blind_mode,
		cb_idx
	)
	vbox.add_child(cb_item)
	_settings_items.append({"control": cb_item, "type": "toggle", "id": "color_blind_mode"})
	MenuMouseHelper.make_clickable(cb_item, cb_idx, 400, 60,
		_on_setting_click.bind(cb_idx), _on_setting_hover.bind(cb_idx))

	# Reduce screen flashes (accessibility / photosensitivity). Suppresses the
	# battle-layer full-screen flashes: crits, group-attack combos, the corruption
	# visual_glitch stutter, level-up. Default off (flashes on).
	var flash_idx: int = _settings_items.size()
	var flash_item = _create_toggle_setting(
		"Reduce Flashes",
		"Suppress full-screen flash effects in battle",
		reduce_flashes,
		flash_idx
	)
	vbox.add_child(flash_item)
	_settings_items.append({"control": flash_item, "type": "toggle", "id": "reduce_flashes"})
	MenuMouseHelper.make_clickable(flash_item, flash_idx, 400, 60,
		_on_setting_click.bind(flash_idx), _on_setting_hover.bind(flash_idx))

	# Wave C: Dynamic Dialogue (experimental) — gates the LLMService master
	# enable flag. Default ON on desktop, OFF on web (no HTTP backend reachable
	# inside the WASM sandbox). Even when ON, the HTTPBackend probe must
	# succeed before any actual LLM call goes out — so toggling this with no
	# server reachable is harmless (every dialogue silently falls back).
	if show_llm_rows:
		var llm_idx: int = _settings_items.size()
		var llm_item = _create_toggle_setting(
			"Dynamic Dialogue (experimental)",
			DYNAMIC_DIALOGUE_DESCRIPTION,
			llm_enabled,
			llm_idx
		)
		vbox.add_child(llm_item)
		_settings_items.append({"control": llm_item, "type": "toggle", "id": "llm_enabled"})
		MenuMouseHelper.make_clickable(llm_item, llm_idx, 400, 60,
			_on_setting_click.bind(llm_idx), _on_setting_hover.bind(llm_idx))

		# Phase 1: LLM-strategic-boss toggle. Defaults OFF — opt-in for first
		# plays so vanilla Mordaine stays deterministic. When ON AND
		# Dynamic Dialogue is also on AND a backend is reachable, the boss's
		# strategic posture per phase is LLM-picked (intent only — abilities
		# still come from the existing weighted ladders).
		var boss_llm_idx: int = _settings_items.size()
		var boss_llm_item = _create_toggle_setting(
			"AI Boss Strategy (experimental)",
			BOSS_STRATEGY_DESCRIPTION,
			boss_llm_strategy_enabled,
			boss_llm_idx
		)
		vbox.add_child(boss_llm_item)
		_settings_items.append({"control": boss_llm_item, "type": "toggle", "id": "boss_llm_strategy_enabled"})
		MenuMouseHelper.make_clickable(boss_llm_item, boss_llm_idx, 400, 60,
			_on_setting_click.bind(boss_llm_idx), _on_setting_hover.bind(boss_llm_idx))

		var party_llm_idx: int = _settings_items.size()
		var party_llm_item = _create_toggle_setting(
			"AI Party Dialogue (experimental)",
			PARTY_DIALOGUE_DESCRIPTION,
			party_llm_dialogue_enabled,
			party_llm_idx
		)
		vbox.add_child(party_llm_item)
		_settings_items.append({"control": party_llm_item, "type": "toggle", "id": "party_llm_dialogue_enabled"})
		MenuMouseHelper.make_clickable(party_llm_item, party_llm_idx, 400, 60,
			_on_setting_click.bind(party_llm_idx), _on_setting_hover.bind(party_llm_idx))

	# tick 40: BYOK toggle — hidden entirely on web build (browser
	# sandbox can't safely hold the key). Subtitle directs power users
	# to settings.json until the field-input UI lands in a follow-up.
	if can_reach_servers:
		var byok_idx: int = _settings_items.size()
		var byok_item = _create_toggle_setting(
			"Use Your Own AI Server (experimental)",
			BYOK_DESCRIPTION,
			llm_custom_backend_enabled,
			byok_idx
		)
		vbox.add_child(byok_item)
		_settings_items.append({"control": byok_item, "type": "toggle", "id": "llm_custom_backend_enabled"})
		MenuMouseHelper.make_clickable(byok_item, byok_idx, 400, 60,
			_on_setting_click.bind(byok_idx), _on_setting_hover.bind(byok_idx))

	# Rebalance Daemon master switch; held proposals surface as "Review Rebalance Proposals" below.
	if show_llm_rows:
		var reb_idx: int = _settings_items.size()
		var reb_item = _create_toggle_setting(
			"AI Auto-Rebalance (experimental)",
			REBALANCE_DESCRIPTION,
			llm_rebalance_enabled,
			reb_idx
		)
		vbox.add_child(reb_item)
		_settings_items.append({"control": reb_item, "type": "toggle", "id": "llm_rebalance_enabled"})
		MenuMouseHelper.make_clickable(reb_item, reb_idx, 400, 60,
			_on_setting_click.bind(reb_idx), _on_setting_hover.bind(reb_idx))

	# Debug: Unlock All Party toggle — bypasses every PC's autobattle_locked
	# spotlight gate. Honored at BattleManager / BattleCommandMenu / UI gates,
	# not by mutating Combatant state, so flips here take effect immediately.
	# Always visible (was gated behind debug_log_enabled but users couldn't
	# find it; user feedback 2026-06-04 "couldn't find settings/debug menu
	# where to unlock entire party"). The Jukebox / Fight Boss / Debug Teleport
	# actions below remain debug-gated.
	if show_debug_rows:
		var debug_unlock_idx: int = _settings_items.size()
		var debug_unlock_item = _create_toggle_setting(
			"Debug: Unlock All Party",
			"Bypass spotlight gates — every PC is player-controlled",
			debug_all_pcs_unlocked,
			debug_unlock_idx
		)
		vbox.add_child(debug_unlock_item)
		_settings_items.append({"control": debug_unlock_item, "type": "toggle", "id": "debug_all_pcs_unlocked"})
		MenuMouseHelper.make_clickable(debug_unlock_item, debug_unlock_idx, 400, 60,
			_on_setting_click.bind(debug_unlock_idx), _on_setting_hover.bind(debug_unlock_idx))

	# Queue #4 (2026-07-03): per-PC Party Trust rows. Answers "how do I
	# untrust a PC without debug mode?" — settings-side surface for the
	# player_trust field split from autobattle_locked. Rows always shown
	# so untrust doesn't require reaching for the debug flag. When the
	# party is empty (main-menu / no save loaded) the section skips.
	_build_party_trust_rows(vbox)

	# Item 18 (user ask): "we can toggle that in settings though as
	# 'developer mode' for me to test things easier." ON grants every
	# level-gated ability to the party; OFF strips only above-level
	# unlocks (earned spells stay). Persists via game_constants.
	if show_debug_rows:
		var dev_kits_idx: int = _settings_items.size()
		var dev_kits_item = _create_toggle_setting(
			"Dev: Full Job Kits",
			"Grant all level-gated abilities to the party for testing",
			dev_full_kits,
			dev_kits_idx
		)
		vbox.add_child(dev_kits_item)
		_settings_items.append({"control": dev_kits_item, "type": "toggle", "id": "dev_full_kits"})
		MenuMouseHelper.make_clickable(dev_kits_item, dev_kits_idx, 400, 60,
			_on_setting_click.bind(dev_kits_idx), _on_setting_hover.bind(dev_kits_idx))

	if show_debug_rows:
		var dev_voice_idx: int = _settings_items.size()
		var dev_voice_item = _create_toggle_setting(
			"Dev: Voice Every Line",
			"Every party voice trigger speaks, no cooldown (testing the voice pack)",
			dev_voice_every_line,
			dev_voice_idx
		)
		vbox.add_child(dev_voice_item)
		_settings_items.append({"control": dev_voice_item, "type": "toggle", "id": "dev_voice_every_line"})
		MenuMouseHelper.make_clickable(dev_voice_item, dev_voice_idx, 400, 60,
			_on_setting_click.bind(dev_voice_idx), _on_setting_hover.bind(dev_voice_idx))

	# ── Action buttons ───────────────────────────────────────────────────
	# Stacked in their own VBoxContainer inside the scroll area so any
	# future debug actions automatically extend the scrollable content
	# without needing panel-height or y-offset tuning.
	# BATTLE FX — one toggle per juice feature, appended data-driven so lanes can grow the list
	for fx in BATTLE_FX_FLAGS:
		var fx_idx: int = _settings_items.size()
		var fx_on: bool = true
		if GameState and "battle_fx_flags" in GameState:
			fx_on = bool(GameState.battle_fx_flags.get(fx[0], true))
		var fx_item = _create_toggle_setting("FX: %s" % fx[1], fx[2], fx_on, fx_idx)
		vbox.add_child(fx_item)
		_settings_items.append({"control": fx_item, "type": "toggle", "id": "fx_" + fx[0]})
		MenuMouseHelper.make_clickable(fx_item, fx_idx, 400, 60,
			_on_setting_click.bind(fx_idx), _on_setting_hover.bind(fx_idx))


	var actions_box = VBoxContainer.new()
	actions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions_box.add_theme_constant_override("separation", 0)
	vbox.add_child(actions_box)

	# Helper local lambda — append one action button into the VBox and
	# wire mouse on the index it gets in _settings_items.
	var add_action := func(label: String, desc: String, id: String, primary: bool = false) -> void:
		var idx = _settings_items.size()
		var item = (_create_action_button(label, desc, idx)
			if primary else _create_action_button_neutral(label, desc, idx))
		item.custom_minimum_size = Vector2(400, 56.0 * _row_k())  # Action row with breathing room
		actions_box.add_child(item)
		_settings_items.append({"control": item, "type": "action", "id": id})
		MenuMouseHelper.make_clickable(item, idx, 400, 56,
			_on_setting_click.bind(idx), _on_setting_hover.bind(idx))

	# Controls (always shown)
	# Tick 234: dynamic subtitle shows current ui_accept / ui_cancel / ui_menu key binds at a glance — players don't have to open the submenu just to remember which key opens the menu.
	add_action.call("Controls", _get_controls_subtitle(), "controls")
	# tick 49: Review Pending Rebalances — shown only when there's
	# something waiting. Subtitle includes the live count so the
	# player can see at a glance how many proposals need attention.
	var rebalance_count: int = _get_rebalance_needs_review_count()
	if rebalance_count > 0:
		add_action.call(
			"Review Rebalance Proposals",
			"%d proposal(s) waiting for your review" % rebalance_count,
			"rebalance_review")
	# LLM Connection — the readout struktured lacked when he hit "dynamic quips
	# disabled" against a perfectly healthy Ollama (2026-07-25). Subtitle is the
	# live state; activating it forces an immediate re-probe. Hidden on web,
	# which has no reachable HTTP backend to report on.
	if can_reach_servers:
		add_action.call(
			"AI Connection",
			_get_llm_status_subtitle(),
			"llm_connection")
	# tick 50: Set Up Your AI Server — always available on desktop, hidden
	# on web (browser sandbox can't safely hold keys).
	if can_reach_servers:
		add_action.call(
			"Set Up Your AI Server",
			"Address, model and API key of your own AI server",
			"byok_config")
	if can_reach_servers:
		add_action.call(
			"Configure Live Voice",
			"A local speech server voices lines the game writes (desktop)",
			"live_voice_config")
	# tick 54: Rebalance History — shown only when there's something
	# in the applied[] log. Read-only diegetic surface.
	var history_count: int = _get_rebalance_applied_count()
	if history_count > 0:
		add_action.call(
			"Rebalance History",
			"View what the daemon has done (%d entries)" % history_count,
			"rebalance_history")
	# Debug-only batch
	if show_debug_rows:
		if debug_log_enabled:
			# Tick 235: live subtitles. Jukebox shows the currently-playing track; Debug Teleport shows the current map. Both surface useful at-a-glance state without entering the submenu.
			add_action.call("Jukebox", _get_jukebox_subtitle(), "jukebox")
			add_action.call("Fight Boss", "[DEBUG] Battle a Masterite boss", "fight_boss")
			if not from_title:
				# Title-screen has no map context, teleport would be a no-op there.
				add_action.call("Debug Teleport", _get_debug_teleport_subtitle(), "debug_teleport")
	# Quit to Title (hidden when opened from title screen)
	if not from_title:
		add_action.call("Quit to Title", "Return to the title screen", "quit_to_title", true)

	# Right-click cancel
	MenuMouseHelper.add_right_click_cancel(bg, _close_settings)

	# Footer — pinned at the very bottom of the panel, outside the scroll area
	# so it is always visible regardless of scroll position.
	var footer = Label.new()
	_footer = footer
	footer.text = _footer_text()
	# Built once; ControlsMenu opens as a CHILD of this screen, so a change underneath it left this frozen.
	if not InputProfileManager.bindings_changed.is_connected(_refresh_footer):
		InputProfileManager.bindings_changed.connect(_refresh_footer)
	# …and a pad LEAVING changes the caption without changing a binding, so both signals refresh it.
	if not InputProfileManager.input_device_changed.is_connected(_refresh_footer.unbind(1)):
		InputProfileManager.input_device_changed.connect(_refresh_footer.unbind(1))
	footer.name = "ScreenFooter"
	footer.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	footer.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(footer)
	var footer_rect := MenuChrome.place_footer(footer, panel.size, 12.0)
	scroll.size = Vector2(scroll.size.x, maxf(40.0, footer_rect.position.y - 6.0 - scroll.position.y))

	_fit_rows_to_their_subtitles()
	_stretch_click_targets_to_their_rows()
	_update_selection()
	## A rebuild in place (Test connection, the rebalance review closing) makes a fresh scroll at the top whose rows have
	## no size yet, so the follow above is a no-op and the cursor sat off screen. Follow it again once they are laid out.
	if is_inside_tree() and not get_tree().process_frame.is_connected(_follow_selection_after_layout):
		get_tree().process_frame.connect(_follow_selection_after_layout, CONNECT_ONE_SHOT)


## The build-time height is an estimate in another font (out of the tree a subtitle shapes 1 line where the tree gives 2),
## so once the rows are in the tree each subtitle's REAL height moves what sits below it down, and never up.
func _fit_rows_to_their_subtitles() -> void:
	for it in _settings_items:
		var row: Control = it.get("control")
		if row == null or not row.is_inside_tree():
			continue
		var desc := row.get_node_or_null("Description") as Label
		if desc == null:
			continue
		var h: float = desc.get_minimum_size().y
		desc.size = Vector2(desc.size.x, h)
		var bottom: float = desc.position.y + h
		var grow := 0.0
		var below := false
		for c in row.get_children():
			if c is Container:
				below = true
				var gap: float = DESC_TO_OPTIONS_GAP if str(c.name) == "OptionsContainer" else 2.0
				grow = maxf(grow, bottom + gap - (c as Control).position.y)
		if not below:
			grow = maxf(0.0, bottom + 4.0 - row.custom_minimum_size.y)
		if grow <= 0.0:
			continue
		for c in row.get_children():
			if c is Container:
				(c as Control).position.y += grow
		row.custom_minimum_size.y += grow


## make_clickable sizes its Button from literals (400 x 56-80) while a row is 752 wide and grows with Text Size, so a
## click on a row's right half, or on a grown row's lower part, did nothing. Anchored, the target IS the drawn row.
func _stretch_click_targets_to_their_rows() -> void:
	for it in _settings_items:
		var row: Control = it.get("control")
		if row == null:
			continue
		for c in row.get_children():
			if c is Button:
				(c as Button).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _follow_selection_after_layout() -> void:
	if is_inside_tree():
		_update_selection()


## Padding inside an option chip, around the widest option string.
const CHIP_PAD_X := 14.0
const CHIP_PAD_Y := 6.0
## Gap between the description's last line and the option row.
const DESC_TO_OPTIONS_GAP := 6.0
## Room the list's scrollbar takes from a row, so a wrapped description never runs under it.
const DESC_SCROLLBAR_RESERVE := 8.0
## The width a row's description wraps at, set by _build_ui from the list's width.
var _desc_w: float = 744.0


## How many lines `description` takes at the row's wrap width (a 968 px line ran out of a 760 px row at 150%).
func _desc_lines(description: String) -> int:
	var f: Font = _row_font()
	var px: int = TextScale.scaled(row_px())
	if f == null or description == "":
		return 1
	var flags := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	var h: float = f.get_multiline_string_size(description, HORIZONTAL_ALIGNMENT_LEFT, _desc_w, px, -1, flags).y
	return maxi(1, roundi(h / maxf(1.0, f.get_height(px))))


## Where the description's last line ends, so what sits below it follows the wrap.
func _desc_bottom(description: String) -> float:
	var n: int = _desc_lines(description)
	var spacing: float = float(ThemeDB.get_default_theme().get_constant("line_spacing", "Label")) if ThemeDB.get_default_theme() else 3.0
	return 22.0 * _row_k() + n * _line_h(TextScale.scaled(row_px())) + (n - 1) * spacing


## The row's subtitle, wrapping at the row's width instead of running past its edge.
func _make_desc(description: String, wrap_w: float = -1.0) -> Label:
	var w: float = _desc_w if wrap_w <= 0.0 else wrap_w
	## ORDER IS LOAD-BEARING: a Label's size only clamps UP, so font and wrap come before the text and the width, or the
	## no-wrap minimum (the whole line, 968 px at 150%) is what the width gets clamped to (adhoc 28658).
	var desc := Label.new()
	desc.name = "Description"
	var desc_font: Font = _row_font()
	if desc_font:
		desc.add_theme_font_override("font", desc_font)
	desc.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	desc.add_theme_color_override("font_color", SUBTITLE_COLOR)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.text = description
	desc.position = Vector2(8, 22.0 * _row_k())
	desc.custom_minimum_size = Vector2(w, 0)
	desc.size = Vector2(w, _desc_bottom(description) - desc.position.y)
	return desc


## The font these rows actually draw with. Measured equal to a Label's own `get_theme_font("font")`
## (both resolve to Open Sans SemiBold here), and available without a node in the tree.
func _row_font() -> Font:
	# Measure with the face the rows draw (Cowir Pixel by default), not the
	# fallback smooth face the literals were authored against.
	if UiFont:
		return UiFont.body()
	return ThemeDB.fallback_font


## The line height the rows' literal offsets were authored around: a 14 px title in the shipped face.
const DESIGN_TITLE_LINE := 20.0


## Row geometry factor, upward only, from the title's MEASURED line height (so a larger Text Size and a taller face both make room), in 5% steps.
## The Settings text's 100% size: the pixel face's body step, so a developer face never draws it 1x (41708); 14 at the shipped nominal.
static func row_px() -> int:
	return maxi(14, UiFont.body_px())


func _row_k() -> float:
	return maxf(1.0, snappedf(_line_h(TextScale.scaled(row_px())) / DESIGN_TITLE_LINE, 0.05))


func _line_h(font_size: int) -> float:
	var f: Font = _row_font()
	return float(font_size) * 1.4 if f == null else f.get_height(font_size)


## A chip big enough for the longest option AT THE CURRENT TEXT SIZE.
##
## The literals this replaces (40x24, and chip_w x20 in the small variant) were sized for 100%
## while the option label's font is `TextScale.scaled(14)`, so the text drew outside its own box as
## soon as the player raised Text Size. Measured against the real rows: option text over its box by
## +8px at 125%, +15px at 150%, +33px at 200% — a box 40 wide holding 73px of text.
func _chip_size(options: Array, base_w: float, base_h: float, font_size: int) -> Vector2:
	var f: Font = _row_font()
	if f == null:
		return Vector2(base_w, base_h)
	var widest := 0.0
	for o in options:
		widest = maxf(widest, f.get_string_size(str(o), HORIZONTAL_ALIGNMENT_CENTER, -1, font_size).x)
	return Vector2(maxf(base_w, widest + CHIP_PAD_X), maxf(base_h, f.get_height(font_size) + CHIP_PAD_Y))



func _apply_row_font(label: Label) -> void:
	var f: Font = _row_font()
	if f:
		label.add_theme_font_override("font", f)


## How tall a wrapped option strip is, at the row's wrap width.
func _option_flow_h(n: int, chip: Vector2) -> float:
	var inner_w: float = maxf(40.0, _desc_w - 8.0)
	var gap := 2.0
	var per: int = maxi(1, int((inner_w + gap) / (chip.x + gap)))
	var rows: int = int(ceili(float(maxi(n, 1)) / float(per)))
	return float(rows) * chip.y + float(maxi(rows - 1, 0)) * gap


func _create_option_setting(label_text: String, description: String, options: Array, current_index: int, index: int) -> Control:
	"""Create an option selector setting control"""
	## Geometry up front: the row's height depends on the chips, which depend on the text size, and
	## the container has to be created with its final minimum size.
	var opt_fs: int = TextScale.scaled(row_px())
	var chip: Vector2 = _chip_size(options, 40.0, 24.0, opt_fs)
	var options_y: float = _desc_bottom(description) + DESC_TO_OPTIONS_GAP
	var row_h: float = maxf(80.0, options_y + _option_flow_h(options.size(), chip) + 8.0)

	var container = Control.new()
	container.custom_minimum_size = Vector2(400, row_h)

	# Selection highlight
	## ⛔ WAS A HARDCODED `size = Vector2(400, row_h)` AT ALL SIX ROW BUILDERS. These rows live
	## in a VBoxContainer with SIZE_EXPAND_FILL, which stretches each row to the panel width, so
	## the highlight on the row you are standing on stopped at 400 of 760 — measured on all 50
	## rows — and `battle_speed`'s chips reached 439, drawing the options you are choosing
	## between OUTSIDE the selection. Every sibling menu already anchors (JobMenu and
	## AbilitiesMenu, four sites), which follows the row at any width and any text scale;
	## SettingsMenu was the one screen that did not.
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if index == selected_index else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	container.add_child(highlight)

	# Label
	var label = Label.new()
	label.text = label_text
	label.position = Vector2(8, 4)
	_apply_row_font(label)
	label.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	label.add_theme_color_override("font_color", TEXT_COLOR)
	container.add_child(label)

	# Description (wraps at the row's width)
	container.add_child(_make_desc(description))

	# Options row
	var options_container = HFlowContainer.new()
	## Derived, not 44: the description above uses a SCALED font, so a literal y put the options
	## row through the description's last line at 125% and above (+2px at 125%, +12px at 200%).
	## Chips wrap at the row width so a 9-wide battle-speed strip at 200% stays inside Highlight.
	options_container.position = Vector2(8, options_y)
	options_container.size = Vector2(maxf(40.0, _desc_w - 8.0), _option_flow_h(options.size(), chip))
	options_container.custom_minimum_size = options_container.size
	options_container.add_theme_constant_override("h_separation", 2)
	options_container.add_theme_constant_override("v_separation", 2)
	options_container.name = "OptionsContainer"
	container.add_child(options_container)

	for i in range(options.size()):
		var option_bg = ColorRect.new()
		option_bg.custom_minimum_size = chip  # was a flat 40x24, which the scaled text outgrew
		option_bg.color = OPTION_SELECTED if i == current_index else OPTION_BG
		option_bg.name = "OptionBG_%d" % i
		options_container.add_child(option_bg)

		var option_label = Label.new()
		option_label.text = options[i]
		option_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		option_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		## The chip is sized to fit, and this makes it impossible for the label to draw outside it
		## anyway: an assigned size is otherwise clamped up to the text's own content width.
		option_label.clip_text = true
		option_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		option_label.size = chip
		option_label.position = Vector2(0, 0)
		var chip_font: Font = _row_font()
		if chip_font:
			option_label.add_theme_font_override("font", chip_font)
		option_label.add_theme_font_size_override("font_size", opt_fs)
		option_label.add_theme_color_override("font_color", Color.YELLOW if i == current_index else TEXT_COLOR)
		option_label.name = "OptionLabel_%d" % i
		option_bg.add_child(option_label)

		# Add spacing between options

	return container


func _create_volume_setting(label_text: String, description: String, options: Array, current_index: int, index: int) -> Control:
	"""Create a volume slider setting control"""
	## The chips show `options[i] + "%"`, so they are measured against what is DRAWN, not the raw
	## option — a chip sized for "80" is too narrow for "80%".
	var opt_fs: int = TextScale.scaled(row_px())
	var shown: Array = []
	for o in options:
		shown.append(str(o) + "%")
	var chip: Vector2 = _chip_size(shown, 50.0, 20.0, opt_fs)
	var options_y: float = _desc_bottom(description) + DESC_TO_OPTIONS_GAP
	var row_h: float = maxf(60.0, options_y + _option_flow_h(shown.size(), chip) + 8.0)

	var container = Control.new()
	container.custom_minimum_size = Vector2(400, row_h)

	# Selection highlight
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if index == selected_index else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	container.add_child(highlight)

	# Label
	var label = Label.new()
	label.text = label_text
	label.position = Vector2(8, 4)
	_apply_row_font(label)
	label.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	label.add_theme_color_override("font_color", TEXT_COLOR)
	container.add_child(label)

	# Description (wraps at the row's width)
	container.add_child(_make_desc(description))

	# Options row
	var options_container = HFlowContainer.new()
	## Derived for the same reason as the other option rows.
	options_container.position = Vector2(8, options_y)
	options_container.size = Vector2(maxf(40.0, _desc_w - 8.0), _option_flow_h(shown.size(), chip))
	options_container.custom_minimum_size = options_container.size
	options_container.add_theme_constant_override("h_separation", 2)
	options_container.add_theme_constant_override("v_separation", 2)
	options_container.name = "OptionsContainer"
	container.add_child(options_container)

	for i in range(options.size()):
		var option_bg = ColorRect.new()
		option_bg.custom_minimum_size = chip  # was a flat 50x20
		option_bg.color = OPTION_SELECTED if i == current_index else OPTION_BG
		option_bg.name = "OptionBG_%d" % i
		options_container.add_child(option_bg)

		var option_label = Label.new()
		option_label.text = options[i] + "%"
		option_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		option_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		## The chip is sized to fit, and this makes it impossible for the label to draw outside it
		## anyway: an assigned size is otherwise clamped up to the text's own content width.
		option_label.clip_text = true
		option_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		option_label.size = chip
		var chip_font: Font = _row_font()
		if chip_font:
			option_label.add_theme_font_override("font", chip_font)
		option_label.add_theme_font_size_override("font_size", opt_fs)
		option_label.add_theme_color_override("font_color", Color.YELLOW if i == current_index else TEXT_COLOR)
		option_label.name = "OptionLabel_%d" % i
		option_bg.add_child(option_label)


	return container


## Spread the battle-speed chips across the live row width (`_desc_w`), not the
## old 384 px / 400 px click-target the row used to be. `_chip_size` still grows
## a chip if the label is wider than this floor; `_option_flow_h` wraps only
## when they no longer fit one row (a 9-wide strip at 200% Text Size).
func _battle_speed_chip_width() -> int:
	var n: int = maxi(BATTLE_SPEED_LABELS.size(), 1)
	var inner_w: float = maxf(40.0, _desc_w - 8.0)
	var gaps: float = float(maxi(n - 1, 0) * 2)
	return maxi(1, int((inner_w - gaps) / float(n)))


func _create_option_setting_small(label_text: String, description: String, options: Array, current_index: int, index: int, chip_w: int = 60) -> Control:
	"""Create a smaller option selector setting control"""
	var opt_fs: int = TextScale.scaled(row_px())
	var chip: Vector2 = _chip_size(options, float(chip_w), 20.0, opt_fs)
	var options_y: float = _desc_bottom(description) + DESC_TO_OPTIONS_GAP
	var row_h: float = maxf(60.0, options_y + _option_flow_h(options.size(), chip) + 8.0)

	var container = Control.new()
	container.custom_minimum_size = Vector2(400, row_h)

	# Selection highlight
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if index == selected_index else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	container.add_child(highlight)

	# Label
	var label = Label.new()
	label.text = label_text
	label.position = Vector2(8, 4)
	_apply_row_font(label)
	label.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	label.add_theme_color_override("font_color", TEXT_COLOR)
	container.add_child(label)

	# Description (wraps at the row's width)
	container.add_child(_make_desc(description))

	# Options row
	var options_container = HFlowContainer.new()
	## Derived for the same reason as the full-size row above.
	options_container.position = Vector2(8, options_y)
	options_container.size = Vector2(maxf(40.0, _desc_w - 8.0), _option_flow_h(options.size(), chip))
	options_container.custom_minimum_size = options_container.size
	options_container.add_theme_constant_override("h_separation", 2)
	options_container.add_theme_constant_override("v_separation", 2)
	options_container.name = "OptionsContainer"
	container.add_child(options_container)

	for i in range(options.size()):
		var option_bg = ColorRect.new()
		option_bg.custom_minimum_size = chip  # chip_w is the FLOOR now, not the width
		option_bg.color = OPTION_SELECTED if i == current_index else OPTION_BG
		option_bg.name = "OptionBG_%d" % i
		options_container.add_child(option_bg)

		var option_label = Label.new()
		option_label.text = options[i]
		option_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		option_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		## The chip is sized to fit, and this makes it impossible for the label to draw outside it
		## anyway: an assigned size is otherwise clamped up to the text's own content width.
		option_label.clip_text = true
		option_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		option_label.size = chip
		var chip_font: Font = _row_font()
		if chip_font:
			option_label.add_theme_font_override("font", chip_font)
		option_label.add_theme_font_size_override("font_size", opt_fs)
		option_label.add_theme_color_override("font_color", Color.YELLOW if i == current_index else TEXT_COLOR)
		option_label.name = "OptionLabel_%d" % i
		option_bg.add_child(option_label)


	return container


func _create_toggle_setting(label_text: String, description: String, is_on: bool, index: int) -> Control:
	"""Create a toggle (on/off) setting control"""
	var container = Control.new()
	var k: float = _row_k()
	## The switches sit below the description's LAST line, and the row grows with them.
	var toggle_y: float = maxf(40.0 * k, _desc_bottom(description) + 2.0)
	container.custom_minimum_size = Vector2(400, maxf(60.0 * k, toggle_y + 20.0 * k))

	# Selection highlight
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if index == selected_index else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	container.add_child(highlight)

	# Label
	var label = Label.new()
	label.text = label_text
	label.position = Vector2(8, 4)
	_apply_row_font(label)
	label.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	label.add_theme_color_override("font_color", TEXT_COLOR)
	container.add_child(label)

	# Description (wraps at the row's width)
	container.add_child(_make_desc(description))

	# Toggle display
	var toggle_container = HBoxContainer.new()
	toggle_container.position = Vector2(8, toggle_y)
	toggle_container.name = "ToggleContainer"
	container.add_child(toggle_container)

	# OFF option
	var off_bg = ColorRect.new()
	off_bg.custom_minimum_size = Vector2(50.0 * k, 20.0 * k)
	off_bg.color = OPTION_BG if is_on else OPTION_SELECTED
	off_bg.name = "OffBG"
	toggle_container.add_child(off_bg)

	var off_label = Label.new()
	off_label.text = "OFF"
	off_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	off_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	off_label.size = Vector2(50.0 * k, 20.0 * k)
	_apply_row_font(off_label)
	off_label.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	off_label.add_theme_color_override("font_color", TEXT_COLOR if is_on else Color.YELLOW)
	off_label.name = "OffLabel"
	off_bg.add_child(off_label)

	# Spacer
	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(4, 1)
	toggle_container.add_child(spacer)

	# ON option
	var on_bg = ColorRect.new()
	on_bg.custom_minimum_size = Vector2(50.0 * k, 20.0 * k)
	on_bg.color = OPTION_SELECTED if is_on else OPTION_BG
	on_bg.name = "OnBG"
	toggle_container.add_child(on_bg)

	var on_label = Label.new()
	on_label.text = "ON"
	on_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	on_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	on_label.size = Vector2(50.0 * k, 20.0 * k)
	_apply_row_font(on_label)
	on_label.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	on_label.add_theme_color_override("font_color", Color.YELLOW if is_on else TEXT_COLOR)
	on_label.name = "OnLabel"
	on_bg.add_child(on_label)

	return container


## The "[Confirm]" hint sits right of the row's own text: 310 as shipped, further when a grown title or subtitle reaches it.
func _action_hint_x(label_text: String, description: String) -> float:
	var f: Font = _row_font()
	if f == null:
		return 310.0
	var title_w: float = f.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(row_px())).x
	var desc_w: float = f.get_string_size(description, HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(row_px())).x
	return maxf(310.0, 8.0 + maxf(title_w, desc_w) + 12.0)


## The hint where it always sat, unless that pushes it past the row; then at the row's end, and the subtitle wraps short of it.
func _action_hint_x_in_row(label_text: String, description: String) -> float:
	var f: Font = _row_font()
	var hint_w: float = 40.0
	if f != null:
		hint_w = f.get_string_size("[%s]" % InputProfileManager.hint_for_action("ui_accept"), HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(row_px())).x
	return minf(_action_hint_x(label_text, description), 8.0 + _desc_w - hint_w)


func _create_action_button_neutral(label_text: String, description: String, index: int) -> Control:
	"""Create a neutral action button (non-destructive, like Controls)"""
	var container = Control.new()
	container.custom_minimum_size = Vector2(400, 56.0 * _row_k())

	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if index == selected_index else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	container.add_child(highlight)

	var label = Label.new()
	label.text = label_text
	label.position = Vector2(8, 4)
	label.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	label.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	container.add_child(label)

	var hint_x: float = _action_hint_x_in_row(label_text, description)
	container.add_child(_make_desc(description, hint_x - 8.0 - 12.0))

	var hint = Label.new()
	hint.text = "[%s]" % InputProfileManager.hint_for_action("ui_accept")
	hint.position = Vector2(hint_x, 16.0 * _row_k())
	hint.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	hint.add_theme_color_override("font_color", Color.YELLOW)
	hint.name = "ActionHint"
	container.add_child(hint)

	return container


func _create_action_button(label_text: String, description: String, index: int) -> Control:
	"""Create an action button setting (press A to activate)"""
	var container = Control.new()
	container.custom_minimum_size = Vector2(400, 56.0 * _row_k())

	# Selection highlight
	var highlight = ColorRect.new()
	highlight.color = SELECTED_COLOR if index == selected_index else Color.TRANSPARENT
	highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	highlight.name = "Highlight"
	container.add_child(highlight)

	# Label
	var label = Label.new()
	label.text = label_text
	label.position = Vector2(8, 4)
	label.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.6))  # Reddish for quit action
	container.add_child(label)

	# Description (wraps short of the hint)
	var hint_x: float = _action_hint_x_in_row(label_text, description)
	container.add_child(_make_desc(description, hint_x - 8.0 - 12.0))

	# Action hint — right-aligned with the title row, no vertical overlap
	var hint = Label.new()
	hint.text = "[%s]" % InputProfileManager.hint_for_action("ui_accept")
	hint.position = Vector2(hint_x, 16.0 * _row_k())
	hint.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	hint.add_theme_color_override("font_color", Color.YELLOW)
	hint.name = "ActionHint"
	container.add_child(hint)

	return container


func _update_toggle_display(index: int, is_on: bool) -> void:
	"""Update toggle visual"""
	if index >= _settings_items.size():
		return
	var item = _settings_items[index]
	var control = item["control"]

	var off_bg = control.get_node_or_null("ToggleContainer/OffBG")
	var on_bg = control.get_node_or_null("ToggleContainer/OnBG")
	var off_label = control.get_node_or_null("ToggleContainer/OffBG/OffLabel")
	var on_label = control.get_node_or_null("ToggleContainer/OnBG/OnLabel")

	if off_bg:
		off_bg.color = OPTION_BG if is_on else OPTION_SELECTED
	if on_bg:
		on_bg.color = OPTION_SELECTED if is_on else OPTION_BG
	if off_label:
		off_label.add_theme_color_override("font_color", TEXT_COLOR if is_on else Color.YELLOW)
	if on_label:
		on_label.add_theme_color_override("font_color", Color.YELLOW if is_on else TEXT_COLOR)


func _update_selection() -> void:
	"""Update visual selection state and keep the selected row scrolled into view.

	The ScrollContainer clips content but does NOT follow keyboard/gamepad
	selection on its own — so without the scroll-follow below the bottom rows
	(Debug Unlock / Controls / Jukebox / Fight Boss / Debug Teleport / Quit)
	scroll out of view and the cursor disappears. We mirror TeleportMenu's
	scroll-follow, using ensure_control_visible() since the VBox rows have
	variable heights (no fixed ROW_HEIGHT to do scroll math against)."""
	var selected_control: Control = null
	for i in range(_settings_items.size()):
		var item = _settings_items[i]
		var control: Control = item["control"]
		var highlight = control.get_node_or_null("Highlight")
		if highlight:
			highlight.color = SELECTED_COLOR if i == selected_index else Color.TRANSPARENT
		if i == selected_index:
			selected_control = control
	# Auto-scroll so the selected row stays inside the viewport.
	if _scroll and is_instance_valid(_scroll) and selected_control:
		_scroll.ensure_control_visible(selected_control)


func _update_option_display(index: int, option_index: int) -> void:
	"""Update option selector visual"""
	if index >= _settings_items.size():
		return
	var item = _settings_items[index]
	var control = item["control"]

	var options_container = control.get_node_or_null("OptionsContainer")
	if not options_container:
		return

	# Update all option backgrounds and labels
	for i in range(ENCOUNTER_PRESETS.size()):
		var bg = control.get_node_or_null("OptionsContainer/OptionBG_%d" % i)
		if bg:
			bg.color = OPTION_SELECTED if i == option_index else OPTION_BG
			var label = bg.get_node_or_null("OptionLabel_%d" % i)
			if label:
				label.add_theme_color_override("font_color", Color.YELLOW if i == option_index else TEXT_COLOR)


## One navigation step, shared by a keypress and a held repeat. up/down CLAMP rather than
## wrap here, so a repeat that reaches an end simply stops — no wrap-around surprise.
func _nav_step(action: String) -> void:
	match action:
		"ui_up":
			selected_index = max(0, selected_index - 1)
		"ui_down":
			selected_index = min(_settings_items.size() - 1, selected_index + 1)
		"ui_left":
			_adjust_setting(-1)
			return
		"ui_right":
			_adjust_setting(1)
			return
		_:
			return
	_update_selection()
	if SoundManager:
		SoundManager.play_ui("menu_move")


## Hold-to-repeat. Deliberately MORE conservative than _input's gate: _input carries a
## stale-flag failsafe that RESETS the submenu flags as a side effect, and a poll must not
## trigger that. Refusing to repeat in an edge case is safe; repeating under a live submenu
## is not, so this errs toward silence.
func _process(delta: float) -> void:
	# is_queued_for_deletion too: none of these hide before queue_free(), so a menu closed
	# mid-hold stays visible one more frame and the ramped repeat steps a dying node.
	if not visible or is_queued_for_deletion() \
			or get_node_or_null("QuitConfirmDialog") != null \
			or _controls_submenu_open or _jukebox_submenu_open or _boss_submenu_open \
			or _teleport_submenu_open or _rebalance_review_open or _byok_config_open or _live_voice_config_open \
			or _rebalance_history_open:
		_nav_repeat.reset()
		return
	var action := _nav_repeat.tick(delta)
	if action != "":
		_nav_step(action)


func _input(event: InputEvent) -> void:
	"""Handle settings input"""
	if not visible:
		return
	var confirm_dialog = get_node_or_null("QuitConfirmDialog")
	if confirm_dialog and confirm_dialog.has_meta("_input_func"):
		confirm_dialog.get_meta("_input_func").call(event)
		return
	if _controls_submenu_open or _jukebox_submenu_open or _boss_submenu_open or _teleport_submenu_open or _rebalance_review_open or _byok_config_open or _live_voice_config_open or _rebalance_history_open:
		# Failsafe: if any submenu flag is set but NO actual submenu child
		# exists in the tree, the flag is stale (script load failed, signal
		# never fired, dialog freed by a different path). Reset all flags
		# and continue processing input — otherwise ui_cancel gets swallowed
		# forever and the player is stuck (playtest bug 2026-06-30).
		if not _has_live_submenu_child():
			_reset_submenu_flags()
		else:
			return

	# Navigation - check echo to prevent rapid-fire when holding keys
	# MenuNav, not a raw read: ui_up/ui_down bind the left stick's Y axis as well as the d-pad, and
	# an axis carries no echo flag — so one stick push used to step the cursor five rows.
	var nav := MenuNav.step(event)
	# page_delta CONSUMES the trigger axis, so a second read in the branch paged nothing on L2/R2.
	var page := MenuPaging.page_delta(event)
	## The wheel is an Up/Down step (clamped, silent at an end), as in the other long lists; it did nothing here.
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		nav = "ui_up" if event.button_index == MOUSE_BUTTON_WHEEL_UP else "ui_down"
	if nav == "ui_up" or nav == "ui_down":
		_nav_step(nav)
		get_viewport().set_input_as_handled()

	# Page jump — this list is long enough that one-row-at-a-time is a slog (struktured 2026-07-25).
	elif page != 0:
		var page_from: int = selected_index
		selected_index = clampi(selected_index + page * MenuPaging.PAGE_ROWS, 0, _settings_items.size() - 1)
		_update_selection()
		if SoundManager:
			MenuPaging.play_step_cue(page_from, selected_index)
		get_viewport().set_input_as_handled()

	# Adjust value - allow echo for left/right to make adjusting sliders easier
	elif nav == "ui_left":
		_adjust_setting(-1)
		get_viewport().set_input_as_handled()

	elif nav == "ui_right":
		_adjust_setting(1)
		get_viewport().set_input_as_handled()

	# Confirm/Activate
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_activate_setting()
		get_viewport().set_input_as_handled()

	# Close
	elif event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close_settings()
		get_viewport().set_input_as_handled()


func _adjust_setting(delta: int) -> void:
	"""Adjust the currently selected setting"""
	if selected_index >= _settings_items.size():
		return

	var item = _settings_items[selected_index]
	if item["id"] == "encounter_rate":
		var encounter_preset_index_was: int = encounter_preset_index
		encounter_preset_index = clampi(encounter_preset_index + delta, 0, ENCOUNTER_PRESETS.size() - 1)
		encounter_rate = ENCOUNTER_PRESETS[encounter_preset_index]
		_update_option_display(selected_index, encounter_preset_index)
		_save_encounter_rate()
		if SoundManager:
			MenuPaging.play_step_cue(encounter_preset_index_was, encounter_preset_index)
	elif item["id"] == "debug_log":
		debug_log_enabled = not debug_log_enabled
		_update_toggle_display(selected_index, debug_log_enabled)
		_save_debug_log_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "controller_overlay":
		show_controller_overlay = not show_controller_overlay
		_update_toggle_display(selected_index, show_controller_overlay)
		_save_controller_overlay_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "screen_shake":
		screen_shake_enabled = not screen_shake_enabled
		_update_toggle_display(selected_index, screen_shake_enabled)
		_save_screen_shake_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "voiced_dialogue":
		voiced_dialogue_enabled = not voiced_dialogue_enabled
		_update_toggle_display(selected_index, voiced_dialogue_enabled)
		_save_voiced_dialogue_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "advance_commits_at_limit":
		advance_commits_at_limit = not advance_commits_at_limit
		_update_toggle_display(selected_index, advance_commits_at_limit)
		_save_advance_commits_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "left_right_confirm":
		left_right_confirm = not left_right_confirm
		_update_toggle_display(selected_index, left_right_confirm)
		_save_left_right_confirm_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "companion_menu_tips":
		companion_menu_tips = not companion_menu_tips
		_update_toggle_display(selected_index, companion_menu_tips)
		_save_companion_menu_tips_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif str(item["id"]).begins_with("fx_"):
		# Battle FX flags: sparse overrides on GameState, persisted with the other settings
		var fx_key: String = str(item["id"]).substr(3)
		if GameState and "battle_fx_flags" in GameState:
			var fx_now: bool = not bool(GameState.battle_fx_flags.get(fx_key, true))
			GameState.battle_fx_flags[fx_key] = fx_now
			_update_toggle_display(selected_index, fx_now)
			var fx_ss = get_node_or_null("/root/SaveSystem")
			if fx_ss and fx_ss.has_method("save_settings"):
				fx_ss.save_settings()
			# Turning rumble ON buzzes once through the REAL path — the only way a player can tell
			# "my pad has no force feedback" from "the feature is broken" without asking us.
			if fx_key == "rumble" and fx_now and BattleJuice:
				BattleJuice.rumble(0.7)
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "dash_always_on":
		dash_always_on = not dash_always_on
		_update_toggle_display(selected_index, dash_always_on)
		_save_dash_always_on_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "color_blind_mode":
		# Tick 226: accessibility palette toggle.
		color_blind_mode = not color_blind_mode
		_update_toggle_display(selected_index, color_blind_mode)
		_save_color_blind_mode_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "reduce_flashes":
		reduce_flashes = not reduce_flashes
		_update_toggle_display(selected_index, reduce_flashes)
		_save_reduce_flashes_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "llm_enabled":
		llm_enabled = not llm_enabled
		_update_toggle_display(selected_index, llm_enabled)
		_save_llm_enabled_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "boss_llm_strategy_enabled":
		boss_llm_strategy_enabled = not boss_llm_strategy_enabled
		_update_toggle_display(selected_index, boss_llm_strategy_enabled)
		_save_boss_llm_strategy_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "party_llm_dialogue_enabled":
		party_llm_dialogue_enabled = not party_llm_dialogue_enabled
		_update_toggle_display(selected_index, party_llm_dialogue_enabled)
		_save_party_llm_dialogue_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "llm_custom_backend_enabled":
		if llm_custom_backend_enabled or _byok_configured():
			llm_custom_backend_enabled = not llm_custom_backend_enabled
			_update_toggle_display(selected_index, llm_custom_backend_enabled)
			_save_llm_custom_backend_setting()
			if SoundManager:
				SoundManager.play_ui("menu_move")
		else:
			_refuse_unconfigured_byok()
	elif item["id"] == "llm_rebalance_enabled":
		llm_rebalance_enabled = not llm_rebalance_enabled
		_update_toggle_display(selected_index, llm_rebalance_enabled)
		_save_llm_rebalance_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "debug_all_pcs_unlocked":
		debug_all_pcs_unlocked = not debug_all_pcs_unlocked
		_update_toggle_display(selected_index, debug_all_pcs_unlocked)
		_save_debug_all_pcs_unlocked_setting()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "dev_voice_every_line":
		dev_voice_every_line = not dev_voice_every_line
		_update_toggle_display(selected_index, dev_voice_every_line)
		if GameState and "game_constants" in GameState:
			GameState.game_constants["dev_voice_every_line"] = dev_voice_every_line
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif item["id"] == "dev_full_kits":
		dev_full_kits = not dev_full_kits
		_update_toggle_display(selected_index, dev_full_kits)
		_apply_dev_full_kits()
		if SoundManager:
			SoundManager.play_ui("menu_move")
	elif str(item["id"]).begins_with("party_trust:"):
		_toggle_party_trust(str(item["id"]).substr("party_trust:".length()), selected_index)
	elif item["id"] == "music_volume":
		var music_volume_index_was: int = music_volume_index
		music_volume_index = clampi(music_volume_index + delta, 0, VOLUME_PRESETS.size() - 1)
		music_volume = VOLUME_PRESETS[music_volume_index]
		_update_volume_display(selected_index, music_volume_index)
		_save_music_volume()
		if SoundManager:
			MenuPaging.play_step_cue(music_volume_index_was, music_volume_index)
	elif item["id"] == "sfx_volume":
		var sfx_volume_index_was: int = sfx_volume_index
		sfx_volume_index = clampi(sfx_volume_index + delta, 0, VOLUME_PRESETS.size() - 1)
		sfx_volume = VOLUME_PRESETS[sfx_volume_index]
		_update_volume_display(selected_index, sfx_volume_index)
		_save_sfx_volume()
		if SoundManager:
			MenuPaging.play_step_cue(sfx_volume_index_was, sfx_volume_index)
	elif item["id"] == "voice_volume":
		var voice_volume_index_was: int = voice_volume_index
		voice_volume_index = clampi(voice_volume_index + delta, 0, VOLUME_PRESETS.size() - 1)
		voice_volume = VOLUME_PRESETS[voice_volume_index]
		_update_volume_display(selected_index, voice_volume_index)
		_save_voice_volume()
		if SoundManager:
			MenuPaging.play_step_cue(voice_volume_index_was, voice_volume_index)
	elif item["id"] == "battle_speed":
		var battle_speed_index_was: int = battle_speed_index
		battle_speed_index = clampi(battle_speed_index + delta, 0, BATTLE_SPEED_PRESETS.size() - 1)
		battle_speed = BATTLE_SPEED_PRESETS[battle_speed_index]
		_update_small_option_display(selected_index, battle_speed_index, BATTLE_SPEED_PRESETS.size())
		_save_battle_speed()
		if SoundManager:
			MenuPaging.play_step_cue(battle_speed_index_was, battle_speed_index)
	elif item["id"] == "text_speed":
		var text_speed_index_was: int = text_speed_index
		text_speed_index = clampi(text_speed_index + delta, 0, TEXT_SPEED_PRESETS.size() - 1)
		text_speed = TEXT_SPEED_PRESETS[text_speed_index]
		_update_small_option_display(selected_index, text_speed_index, TEXT_SPEED_PRESETS.size())
		_save_text_speed()
		if SoundManager:
			MenuPaging.play_step_cue(text_speed_index_was, text_speed_index)
	elif item["id"] == "sound_delay":
		var sound_delay_index_was: int = sound_delay_index
		sound_delay_index = clampi(sound_delay_index + delta, 0, SOUND_DELAY_PRESETS.size() - 1)
		_update_small_option_display(selected_index, sound_delay_index, SOUND_DELAY_PRESETS.size())
		_save_sound_delay()
		if SoundManager:
			MenuPaging.play_step_cue(sound_delay_index_was, sound_delay_index)
	elif item["id"] == "text_size":
		# Tick 222: accessibility text scale.
		var text_size_index_was: int = text_size_index
		text_size_index = clampi(text_size_index + delta, 0, TEXT_SIZE_PRESETS.size() - 1)
		text_size_scale = TEXT_SIZE_PRESETS[text_size_index]
		_update_small_option_display(selected_index, text_size_index, TEXT_SIZE_PRESETS.size())
		_save_text_size_scale()
		if SoundManager:
			MenuPaging.play_step_cue(text_size_index_was, text_size_index)
		## Re-lay the screen at the new size now, not on the next open. A step refused at an end changed nothing.
		if text_size_index != text_size_index_was:
			_build_ui()


func _persist_settings() -> void:
	"""Write all settings to user://settings.json via SaveSystem."""
	# Engine.has_singleton("SaveSystem") is ALWAYS FALSE for autoloads in Godot 4
	# — the autoload lives on the scene tree root.
	var ss: Node = get_node_or_null("/root/SaveSystem")
	if ss and ss.has_method("save_settings"):
		ss.save_settings()


func _save_encounter_rate() -> void:
	"""Save encounter rate to GameState"""
	if GameState:
		GameState.encounter_rate_multiplier = encounter_rate
	settings_changed.emit("encounter_rate", encounter_rate)
	DebugLogOverlay.log("[SETTINGS] Encounter rate set to %d%%" % int(encounter_rate * 100))
	_persist_settings()


func _save_debug_log_setting() -> void:
	"""Save debug log setting to GameState and update overlay"""
	if GameState:
		GameState.debug_log_enabled = debug_log_enabled
	# Update the overlay visibility
	if DebugLogOverlay:
		DebugLogOverlay.set_enabled(debug_log_enabled)
	settings_changed.emit("debug_log", debug_log_enabled)
	print("[SETTINGS] Debug log %s" % ("enabled" if debug_log_enabled else "disabled"))
	_persist_settings()


func _save_controller_overlay_setting() -> void:
	if GameState:
		GameState.show_controller_overlay = show_controller_overlay
	settings_changed.emit("controller_overlay", show_controller_overlay)
	print("[SETTINGS] Controller overlay %s" % ("enabled" if show_controller_overlay else "disabled"))
	_persist_settings()


func _save_voiced_dialogue_setting() -> void:
	if GameState:
		GameState.voiced_dialogue_enabled = voiced_dialogue_enabled
	settings_changed.emit("voiced_dialogue", voiced_dialogue_enabled)
	print("[SETTINGS] Voiced dialogue %s" % ("enabled" if voiced_dialogue_enabled else "disabled"))
	_persist_settings()


func _save_screen_shake_setting() -> void:
	if GameState:
		GameState.screen_shake_enabled = screen_shake_enabled
	settings_changed.emit("screen_shake", screen_shake_enabled)
	print("[SETTINGS] Screen shake %s" % ("enabled" if screen_shake_enabled else "disabled"))
	_persist_settings()


func _save_advance_commits_setting() -> void:
	if GameState:
		GameState.advance_commits_at_limit = advance_commits_at_limit
	settings_changed.emit("advance_commits_at_limit", advance_commits_at_limit)
	print("[SETTINGS] Advance commits at limit %s" % ("enabled" if advance_commits_at_limit else "disabled"))
	_persist_settings()


func _save_companion_menu_tips_setting() -> void:
	if GameState:
		GameState.companion_menu_tips = companion_menu_tips
	settings_changed.emit("companion_menu_tips", companion_menu_tips)
	print("[SETTINGS] Companion menu tips %s" % ("enabled" if companion_menu_tips else "disabled"))
	_persist_settings()


func _save_left_right_confirm_setting() -> void:
	if GameState:
		GameState.left_right_confirm = left_right_confirm
	settings_changed.emit("left_right_confirm", left_right_confirm)
	print("[SETTINGS] Left/Right confirm %s" % ("enabled" if left_right_confirm else "disabled"))
	_persist_settings()


## Item 9: flip the always-dash flag; OverworldPlayer reads it per-frame.
func _save_dash_always_on_setting() -> void:
	if GameState:
		GameState.set_runs_without_holding(dash_always_on)
	settings_changed.emit("dash_always_on", dash_always_on)
	print("[SETTINGS] Dash always-on %s" % ("enabled" if dash_always_on else "disabled"))
	_persist_settings()


## Wave C: flip the LLMService master enable flag and persist it on GameState.
## Engine.has_singleton(...) is ALWAYS FALSE for autoloads in Godot 4 — we look
## up /root/LLMService directly instead. When the autoload is missing (unit
## tests, fresh worktree pre-import) we still persist the choice so it sticks
## the next launch.
func _save_llm_enabled_setting() -> void:
	if GameState:
		GameState.llm_enabled = llm_enabled
	var svc: Node = get_node_or_null("/root/LLMService")
	if svc and "llm_enabled" in svc:
		svc.llm_enabled = llm_enabled
	settings_changed.emit("llm_enabled", llm_enabled)
	print("[SETTINGS] Dynamic dialogue %s" % ("enabled" if llm_enabled else "disabled"))
	_persist_settings()


## Flip the LLM-picks-boss-intent flag; gated also by llm_enabled at runtime.
func _save_boss_llm_strategy_setting() -> void:
	if GameState:
		GameState.boss_llm_strategy_enabled = boss_llm_strategy_enabled
	settings_changed.emit("boss_llm_strategy_enabled", boss_llm_strategy_enabled)
	print("[SETTINGS] LLM boss strategy %s" % ("enabled" if boss_llm_strategy_enabled else "disabled"))
	_persist_settings()


## Flip the party LLM-dialogue flag; gated also by llm_enabled at runtime.
func _save_party_llm_dialogue_setting() -> void:
	if GameState:
		GameState.party_llm_dialogue_enabled = party_llm_dialogue_enabled
	settings_changed.emit("party_llm_dialogue_enabled", party_llm_dialogue_enabled)
	print("[SETTINGS] LLM party dialogue %s" % ("enabled" if party_llm_dialogue_enabled else "disabled"))
	_persist_settings()


## tick 42: rebalance daemon master-switch save handler. Just mirrors
## the bit + persists; no immediate-apply call needed because the
## daemon's consider() is gated on the flag at the GameLoop call sites
## (every call checks GameState.llm_rebalance_enabled before firing).
func _save_llm_rebalance_setting() -> void:
	if GameState:
		GameState.llm_rebalance_enabled = llm_rebalance_enabled
	settings_changed.emit("llm_rebalance_enabled", llm_rebalance_enabled)
	print("[SETTINGS] LLM auto-rebalance %s" % ("enabled" if llm_rebalance_enabled else "disabled"))
	_persist_settings()


## tick 40: BYOK master-switch save handler. Mirrors the persisted bit
## to GameState, persists, then calls LLMService.apply_byok_config so
## the HTTPBackend swap takes effect immediately — without that call,
## the toggle's effect would wait until the next game restart. Logs
## with the masked-key value via GameState's helper so a settings dump
## doesn't leak the raw key.
func _save_llm_custom_backend_setting() -> void:
	if GameState:
		GameState.llm_custom_backend_enabled = llm_custom_backend_enabled
	settings_changed.emit("llm_custom_backend_enabled", llm_custom_backend_enabled)
	var svc: Node = get_node_or_null("/root/LLMService")
	if svc and svc.has_method("apply_byok_config"):
		svc.apply_byok_config()
	var masked_key := "<empty>"
	if GameState and GameState.has_method("get_llm_custom_api_key_masked"):
		var m: String = GameState.get_llm_custom_api_key_masked()
		masked_key = m if m != "" else "<empty>"
	print("[SETTINGS] BYOK %s (key=%s)" % [
		"enabled" if llm_custom_backend_enabled else "disabled",
		masked_key])
	_persist_settings()


func _save_debug_all_pcs_unlocked_setting() -> void:
	if GameState:
		GameState.debug_all_pcs_unlocked = debug_all_pcs_unlocked
	settings_changed.emit("debug_all_pcs_unlocked", debug_all_pcs_unlocked)
	print("[SETTINGS] Debug unlock all party %s" % ("enabled" if debug_all_pcs_unlocked else "disabled"))
	_persist_settings()


func _update_volume_display(index: int, option_index: int) -> void:
	"""Update volume selector visual"""
	if index >= _settings_items.size():
		return
	var item = _settings_items[index]
	var control = item["control"]

	for i in range(VOLUME_PRESETS.size()):
		var bg = control.get_node_or_null("OptionsContainer/OptionBG_%d" % i)
		if bg:
			bg.color = OPTION_SELECTED if i == option_index else OPTION_BG
			var label = bg.get_node_or_null("OptionLabel_%d" % i)
			if label:
				label.add_theme_color_override("font_color", Color.YELLOW if i == option_index else TEXT_COLOR)


func _update_small_option_display(index: int, option_index: int, count: int) -> void:
	"""Update small option selector visual"""
	if index >= _settings_items.size():
		return
	var item = _settings_items[index]
	var control = item["control"]

	for i in range(count):
		var bg = control.get_node_or_null("OptionsContainer/OptionBG_%d" % i)
		if bg:
			bg.color = OPTION_SELECTED if i == option_index else OPTION_BG
			var label = bg.get_node_or_null("OptionLabel_%d" % i)
			if label:
				label.add_theme_color_override("font_color", Color.YELLOW if i == option_index else TEXT_COLOR)


func _save_music_volume() -> void:
	"""Save music volume setting"""
	if GameState:
		GameState.music_volume = music_volume
	if SoundManager:
		SoundManager.set_music_volume(music_volume / 100.0)
	settings_changed.emit("music_volume", music_volume)
	print("[SETTINGS] Music volume set to %d%%" % music_volume)
	_persist_settings()


func _save_sfx_volume() -> void:
	"""Save SFX volume setting"""
	if GameState:
		GameState.sfx_volume = sfx_volume
	if SoundManager:
		SoundManager.set_sfx_volume(sfx_volume / 100.0)
	settings_changed.emit("sfx_volume", sfx_volume)
	print("[SETTINGS] SFX volume set to %d%%" % sfx_volume)
	_persist_settings()


func _save_voice_volume() -> void:
	if GameState:
		GameState.voice_volume = voice_volume
	if SoundManager:
		SoundManager.set_voice_volume(voice_volume / 100.0)
	settings_changed.emit("voice_volume", voice_volume)
	_persist_settings()


func _save_battle_speed() -> void:
	"""Save battle speed default setting + push to BattleScene static."""
	if GameState:
		GameState.default_battle_speed = battle_speed
	# Use the BattleSpeed class — a parse error there surfaces
	# at compile time, so no defensive `if BattleSceneScript:` skip is
	# possible. SaveSystem reads the same class.
	BattleSpeed.index = battle_speed_index
	settings_changed.emit("battle_speed", battle_speed)
	print("[SETTINGS] Default battle speed set to %.2fx" % battle_speed)
	_persist_settings()


func _save_text_speed() -> void:
	"""Save text speed setting"""
	if GameState:
		GameState.text_speed = text_speed
	settings_changed.emit("text_speed", text_speed)
	print("[SETTINGS] Text speed set to %s" % text_speed)
	_persist_settings()


# Tick 222: text size scale (accessibility). Consumers read GameState.text_size_scale live.
func _save_text_size_scale() -> void:
	"""Save text size scale setting"""
	if GameState:
		## Through the setter so a kept HUD is told. A bare assignment is silent and was the defect.
		GameState.set_text_size_scale(text_size_scale)
	settings_changed.emit("text_size_scale", text_size_scale)
	print("[SETTINGS] Text size scale set to %s%%" % int(text_size_scale * 100))
	_persist_settings()


# Tick 234: build a live "A:Z  B:X  Menu:Esc" subtitle for the Controls action button. Falls back to the static text when InputProfileManager isn't reachable (test bootstrap, very early init).
func _get_controls_subtitle() -> String:
	var ipm: Node = get_node_or_null("/root/InputProfileManager")
	if not ipm or not ipm.has_method("get_action_key_label"):
		return "Remap gamepad buttons"
	# ACTION names, not pad letters: "A"/"B" were Nintendo's, so on an Xbox pad this labelled
	# Confirm as A when that pad's Confirm is Ⓑ. An action name is true on every device.
	# First binding only — a subtitle is a reminder, and the full list wrapped the slot.
	var a: String = str(ipm.get_action_key_label("ui_accept")).split(" / ")[0]
	var b: String = str(ipm.get_action_key_label("ui_cancel")).split(" / ")[0]
	var m: String = str(ipm.get_action_key_label("ui_menu")).split(" / ")[0]
	return "Confirm:%s  Cancel:%s  Menu:%s" % [a, b, m]


## Live LLM reachability, as the "AI Connection" row's subtitle. Answers
## "is dynamic dialogue actually working right now" at a glance — the question
## that was unanswerable in-game when struktured hit a cached-dead backend.
func _get_llm_status_subtitle() -> String:
	var svc: Node = get_node_or_null("/root/LLMService")
	if svc == null or not svc.has_method("get_backend_status"):
		return "AI service unavailable"
	var info: Dictionary = svc.get_backend_status()
	if info.is_empty():
		return "No AI server configured"
	if not bool(info.get("llm_enabled", false)):
		return "Dynamic Dialogue is OFF — turn it on above"
	if not bool(info.get("probed", false)):
		return "Checking connection..."
	var model: String = str(info.get("model", "?"))
	if bool(info.get("available", false)):
		# A reachable server says nothing about the MODEL: the probe GETs the listing endpoint,
		# which carries no model, so a bogus one read as "Connected" while every line fell back.
		if not bool(info.get("model_present", true)):
			return "SERVER IS UP but it has no model called %s (it listed %d) — pick one in Set Up Your AI Server." % [model, int(info.get("server_model_count", 0))]
		if bool(info.get("local_model", false)):
			return "Connected — the local model this game started (%s). Select to re-check." % str(info.get("local_model_file", model))
		return "Connected — %s. Select to re-check." % model
	# A model that answered and then stopped for good must not borrow UNREACHABLE's retry promise.
	if bool(info.get("local_model_gave_up", false)):
		return "LOCAL MODEL STOPPED (%s) for this session (%d of %d restarts used) — restart the game; see journalctl --user -u %s." % [str(info.get("local_model_file", model)), int(info.get("local_model_restarts", 0)), int(info.get("local_model_max_restarts", 0)), LocalModelServer.UNIT]
	if bool(info.get("local_model_exited", false)):
		return "LOCAL MODEL STOPPED (%s) before it answered — see journalctl --user -u %s." % [str(info.get("local_model_file", model)), LocalModelServer.UNIT]
	# A model the game just started answers only once it has loaded; that wait is not an outage.
	if bool(info.get("local_model_loading", false)):
		return "LOCAL MODEL LOADING (%s) — checking every %ds." % [str(info.get("local_model_file", model)), int(info.get("local_poll_sec", 4))]
	# Naming the retry is the point: the player must know this self-heals — EXCEPT
	# where it cannot. A rejected key retried forever is the one case where the old
	# single "UNREACHABLE" line sent the player to wait instead of to the key field.
	var every: int = int(info.get("probe_interval_sec", 30))
	var code: int = int(info.get("probe_code", 0))
	# Default "" on purpose: an absent key is UNKNOWN, not a diagnosis.
	match str(info.get("kind", "")):
		"key_rejected":
			return "KEY REJECTED (HTTP %d) — server is up. Fix it in Set Up Your AI Server; retrying will not." % code
		"not_found":
			return "NO MODELS AT THAT URL (404) — check the Base URL in Set Up Your AI Server."
		"rate_limited":
			return "RATE LIMITED (429) — clears on its own; retrying every %ds." % every
		"http_error":
			return "SERVER ERROR (HTTP %d) on %s — retrying every %ds." % [code, model, every]
		"unreachable":
			return "UNREACHABLE (%s) — retrying every %ds. Select to re-check now." % [model, every]
		_:
			# Says so rather than borrowing UNREACHABLE's retry promise, and names the token so whoever added it knows where to add a message.
			return "UNAVAILABLE (%s) — reason '%s' is one this screen does not know; HTTP %d. Select to re-check." % [model, str(info.get("kind", "")), code]


## "Test connection" — force an immediate probe, then refresh the row.
## Not awaited by the caller; the probe is async so the subtitle updates after.
func _test_llm_connection() -> void:
	if SoundManager:
		SoundManager.play_ui("menu_select")
	var svc: Node = get_node_or_null("/root/LLMService")
	if svc == null or not svc.has_method("refresh_backend_availability"):
		return
	svc.refresh_backend_availability()
	# Slightly longer than HTTPBackend.PROBE_TIMEOUT_SEC so a refused connection has resolved.
	await get_tree().create_timer(1.8).timeout
	if is_instance_valid(self) and is_inside_tree():
		_build_ui()


# Tick 235: live "Now: <track>" subtitle for the Jukebox debug button — players see which track is playing without entering the submenu.
func _get_jukebox_subtitle() -> String:
	var sm: Node = get_node_or_null("/root/SoundManager")
	if not sm or not ("_current_music" in sm):
		return "[DEBUG] Play any music track"
	var track: String = str(sm._current_music)
	if track == "":
		return "[DEBUG] Now: (silence)"
	return "[DEBUG] Now: %s" % track.replace("_", " ").capitalize()


# Tick 235: live "Current: <map>" subtitle for the Debug Teleport button — surfaces the active map id so warping is easier to reason about.
func _get_debug_teleport_subtitle() -> String:
	var gl: Node = get_node_or_null("/root/GameLoop")
	if not gl or not gl.has_method("get_current_map_id"):
		return "[DEBUG] Warp to any map"
	var map_id: String = str(gl.get_current_map_id())
	if map_id == "":
		return "[DEBUG] Warp to any map"
	return "[DEBUG] At: %s" % map_id.replace("_", " ").capitalize()


# Tick 226: color-blind friendly palette toggle. DamageNumber reads GameState.color_blind_mode live each spawn.
func _save_color_blind_mode_setting() -> void:
	"""Save color blind mode setting"""
	if GameState:
		GameState.color_blind_mode = color_blind_mode
	settings_changed.emit("color_blind_mode", color_blind_mode)
	print("[SETTINGS] Color-blind friendly mode: %s" % ("ON" if color_blind_mode else "OFF"))
	_persist_settings()


func _save_sound_delay() -> void:
	"""Save the sound delay setting"""
	GameState.sound_delay_ms = int(SOUND_DELAY_PRESETS[sound_delay_index])
	settings_changed.emit("sound_delay_ms", GameState.sound_delay_ms)
	print("[SETTINGS] Sound delay set to %d ms" % GameState.sound_delay_ms)
	_persist_settings()


func _save_reduce_flashes_setting() -> void:
	"""Save reduce-flashes accessibility setting"""
	if GameState:
		GameState.reduce_flashes = reduce_flashes
	settings_changed.emit("reduce_flashes", reduce_flashes)
	print("[SETTINGS] Reduce flashes: %s" % ("ON" if reduce_flashes else "OFF"))
	_persist_settings()


func _activate_setting() -> void:
	"""Activate the currently selected setting (for action buttons)"""
	if selected_index >= _settings_items.size():
		return

	var item = _settings_items[selected_index]
	if item["type"] == "action":
		if item["id"] == "controls":
			_open_controls_menu()
		elif item["id"] == "jukebox":
			_open_jukebox_menu()
		elif item["id"] == "fight_boss":
			_open_boss_selector()
		elif item["id"] == "debug_teleport":
			_open_teleport_menu()
		elif item["id"] == "rebalance_review":
			_open_rebalance_review()
		elif item["id"] == "llm_connection":
			_test_llm_connection()
		elif item["id"] == "byok_config":
			_open_byok_config()
		elif item["id"] == "live_voice_config":
			_open_live_voice_config()
		elif item["id"] == "rebalance_history":
			_open_rebalance_history()
		elif item["id"] == "quit_to_title":
			if SoundManager:
				SoundManager.play_ui("menu_select")
			_show_quit_confirmation()
	elif item["type"] == "toggle":
		# A button also toggles for convenience
		_adjust_setting(1)


func _on_setting_click(index: int) -> void:
	"""Handle mouse click on a setting"""
	selected_index = index
	_update_selection()
	_activate_setting()


func _on_setting_hover(index: int) -> void:
	"""Handle mouse hover on a setting"""
	if index != selected_index:
		selected_index = index
		_update_selection()
		if SoundManager:
			SoundManager.play_ui("menu_move")


## tick 54: open the rebalance history panel. Read-only diegetic
## surface for the daemon's applied[] log — what the AI has been
## doing since the player started.
func _open_rebalance_history() -> void:
	_rebalance_history_open = true
	var PanelScript = load("res://src/ui/RebalanceHistoryPanel.gd")
	if not PanelScript:
		_rebalance_history_open = false
		return
	var panel = PanelScript.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.closed.connect(_on_rebalance_history_closed)
	add_child(panel)
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _on_rebalance_history_closed() -> void:
	_rebalance_history_open = false


## Convenience: get the daemon's applied[] count. Returns 0 if the
## autoload or field is missing — defensive for boot-edge calls.
func _get_rebalance_applied_count() -> int:
	if not GameState:
		return 0
	if not ("rebalance_daemon" in GameState) or GameState.rebalance_daemon == null:
		return 0
	var d = GameState.rebalance_daemon
	if "applied" in d:
		return d.applied.size()
	return 0


## tick 50: open the BYOK config panel. Hidden on web build —
## SettingsMenu's action-row registration guards there too, but
## belt-and-suspenders here in case some other path calls this.
func _open_byok_config() -> void:
	if OS.has_feature("web"):
		return
	_byok_config_open = true
	var PanelScript = load("res://src/ui/BYOKConfigPanel.gd")
	if not PanelScript:
		_byok_config_open = false
		return
	var panel = PanelScript.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.closed.connect(_on_byok_config_closed)
	add_child(panel)
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _on_byok_config_closed() -> void:
	_byok_config_open = false
	_resync_byok_toggle()


## ON with no endpoint read as working while every call went to local Ollama, so switching it on waits for a configured endpoint.
func _byok_configured() -> bool:
	return GameState != null and GameState.has_method("byok_config_complete") and GameState.byok_config_complete()


func _refuse_unconfigured_byok() -> void:
	if SoundManager:
		SoundManager.play_ui("menu_error")
	Toast.show_warning(self, "No AI server set yet — open Set Up Your AI Server, pick a provider and model, then Save")


## The panel's Save can turn BYOK OFF (fields cleared), and this row must not keep reading ON behind it.
func _resync_byok_toggle() -> void:
	if GameState == null or not ("llm_custom_backend_enabled" in GameState):
		return
	llm_custom_backend_enabled = bool(GameState.llm_custom_backend_enabled)
	for i in range(_settings_items.size()):
		if str(_settings_items[i].get("id", "")) == "llm_custom_backend_enabled":
			_update_toggle_display(i, llm_custom_backend_enabled)


func _open_live_voice_config() -> void:
	if OS.has_feature("web"):
		return
	_live_voice_config_open = true
	var PanelScript = load("res://src/ui/LiveVoicePanel.gd")
	if not PanelScript:
		_live_voice_config_open = false
		return
	var panel = PanelScript.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.closed.connect(_on_live_voice_config_closed)
	add_child(panel)
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _on_live_voice_config_closed() -> void:
	_live_voice_config_open = false


## tick 49: open the rebalance review panel. Reads pending NEEDS_REVIEW
## proposals from the daemon and lets the player Apply or Dismiss.
func _open_rebalance_review() -> void:
	_rebalance_review_open = true
	var PanelScript = load("res://src/ui/RebalanceReviewPanel.gd")
	if not PanelScript:
		_rebalance_review_open = false
		return
	var panel = PanelScript.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.closed.connect(_on_rebalance_review_closed)
	add_child(panel)
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _on_rebalance_review_closed() -> void:
	_rebalance_review_open = false
	# Refresh the action button's subtitle so the count reflects any
	# applies/dismisses the player did inside the panel.
	_build_ui()


## Convenience: get the daemon's pending-review count. Returns 0 if
## the autoload or field is missing — defensive for boot-edge calls.
func _get_rebalance_needs_review_count() -> int:
	if not GameState:
		return 0
	if not ("rebalance_daemon" in GameState) or GameState.rebalance_daemon == null:
		return 0
	var d = GameState.rebalance_daemon
	if d.has_method("needs_review_count"):
		return d.needs_review_count()
	return 0


func _open_controls_menu() -> void:
	"""Open the controls remapping submenu"""
	_controls_submenu_open = true
	var ControlsMenuScript = load("res://src/ui/ControlsMenu.gd")
	if not ControlsMenuScript:
		# Failed to load — don't leave the flag stuck true (would swallow
		# ui_cancel forever). Same defensive shape as _open_rebalance_history.
		_controls_submenu_open = false
		return
	var controls = ControlsMenuScript.new()
	controls.set_anchors_preset(Control.PRESET_FULL_RECT)
	controls.closed.connect(_on_controls_closed)
	add_child(controls)
	if SoundManager:
		SoundManager.play_ui("menu_select")


## ⛔ DERIVED ONCE IS HALF THE JOB. ControlsMenu is opened as a child of this screen (:1808) and
## this footer names ui_accept/ui_cancel — the exact two actions the Nintendo toggle SWAPS. Left
## frozen, it named the button that now does the opposite thing.
func _footer_text() -> String:
	return KeyLabel.on_tv("←→: Adjust  %s/Click: Select  %s/RClick: Back" % [
		InputProfileManager.hint_for_action("ui_accept"),
		InputProfileManager.hint_for_action("ui_cancel")])


func _refresh_footer() -> void:
	if _footer and is_instance_valid(_footer):
		_footer.text = _footer_text()
		MenuChrome.fit_footer_text(_footer, Rect2(_footer.position, _footer.size))


func _on_controls_closed() -> void:
	"""Controls menu closed"""
	_controls_submenu_open = false


func _open_jukebox_menu() -> void:
	"""Open the jukebox debug submenu"""
	_jukebox_submenu_open = true
	var JukeboxMenuScript = load("res://src/ui/JukeboxMenu.gd")
	if not JukeboxMenuScript:
		_jukebox_submenu_open = false
		return
	var jukebox = JukeboxMenuScript.new()
	jukebox.set_anchors_preset(Control.PRESET_FULL_RECT)
	jukebox.closed.connect(_on_jukebox_closed)
	add_child(jukebox)
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _on_jukebox_closed() -> void:
	"""Jukebox menu closed"""
	_jukebox_submenu_open = false


func _open_boss_selector() -> void:
	"""Open the boss selector debug submenu"""
	_boss_submenu_open = true
	var BossSelectorScript = load("res://src/ui/BossSelectorMenu.gd")
	if not BossSelectorScript:
		_boss_submenu_open = false
		return
	var selector = BossSelectorScript.new()
	selector.set_anchors_preset(Control.PRESET_FULL_RECT)
	selector.boss_selected.connect(_on_boss_selected)
	selector.closed.connect(_on_boss_selector_closed)
	add_child(selector)
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _on_boss_selector_closed() -> void:
	"""Boss selector menu closed without selection"""
	_boss_submenu_open = false


func _on_boss_selected(boss_id: String) -> void:
	"""Boss selected - close settings and start battle.
	Bug fix (2026-04-30): emit `closed` BEFORE `start_boss_battle`. The
	upstream listener (OverworldMenu._on_settings_boss_battle) calls
	queue_free on OverworldMenu in response. Emitting closed second meant
	OverworldMenu was already queued-for-free when SettingsMenu fired
	closed → _on_settings_closed ran on a dying node, triggering tweens
	and warnings on a freed instance."""
	_boss_submenu_open = false
	closed.emit()
	start_boss_battle.emit(boss_id)
	queue_free()


func _open_teleport_menu() -> void:
	"""Open the debug teleport submenu (debug-only)."""
	_teleport_submenu_open = true
	var TeleportMenuScript = load("res://src/ui/TeleportMenu.gd")
	if not TeleportMenuScript:
		_teleport_submenu_open = false
		return
	var tp = TeleportMenuScript.new()
	tp.set_anchors_preset(Control.PRESET_FULL_RECT)
	tp.teleport_requested.connect(_on_teleport_chosen)
	tp.closed.connect(_on_teleport_closed)
	add_child(tp)
	if SoundManager:
		SoundManager.play_ui("menu_select")


func _on_teleport_closed() -> void:
	"""Teleport submenu closed without choice — return to settings."""
	_teleport_submenu_open = false


func _on_teleport_chosen(map_id: String, spawn_point: String) -> void:
	"""Teleport destination chosen — close settings and forward signal.
	Same emit-order pattern as _on_boss_selected: close BEFORE re-emit so
	the listener queue_freeing settings doesn't race with the teleport
	transition starting on a half-freed node."""
	_teleport_submenu_open = false
	closed.emit()
	teleport_requested.emit(map_id, spawn_point)
	queue_free()


func _play_open_animation() -> void:
	"""Fade in the settings menu"""
	modulate.a = 0.0
	var tween = create_tween()
	tween.tween_property(self, "modulate:a", 1.0, 0.15).set_ease(Tween.EASE_OUT)


func _close_settings() -> void:
	"""Close settings menu"""
	if SoundManager:
		SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()


## Return true if a real submenu child is currently in the tree. Used by the
## _input failsafe so a stale `*_open` flag can't block ui_cancel forever.
## Submenus attach as children of SettingsMenu itself (see _open_controls_menu
## + siblings — `add_child(<script>.new())`), so a live-child check reliably
## disambiguates "submenu genuinely modal" from "flag stuck true after a
## failed load or missed signal".
func _has_live_submenu_child() -> bool:
	for child in get_children():
		if not is_instance_valid(child):
			continue
		var script: Script = child.get_script() as Script
		if script == null:
			continue
		var path: String = str(script.resource_path)
		if path == "":
			continue
		# Match the submenu script paths that _open_* funcs instantiate. The
		# QuitConfirmDialog reuses _controls_submenu_open as its flag so we
		# check the node name too — it's a Control without a script but
		# with a distinctive name.
		if path.ends_with("ControlsMenu.gd") \
				or path.ends_with("JukeboxMenu.gd") \
				or path.ends_with("BossSelectorMenu.gd") \
				or path.ends_with("TeleportMenu.gd") \
				or path.ends_with("RebalanceHistoryPanel.gd") \
				or path.ends_with("BYOKConfigPanel.gd") \
				or path.ends_with("LiveVoicePanel.gd") \
				or path.ends_with("RebalanceReviewPanel.gd"):
			return true
	if get_node_or_null("QuitConfirmDialog") != null:
		return true
	return false


func _reset_submenu_flags() -> void:
	## Auto-recovery for stuck-flag states. Called by _input when the flag
	## set says "a submenu is open" but no submenu is actually alive in the
	## tree. Restores the ability to cancel out of the settings menu.
	push_warning("SettingsMenu: submenu flag(s) set but no live submenu found — resetting flags (playtest failsafe)")
	_controls_submenu_open = false
	_jukebox_submenu_open = false
	_boss_submenu_open = false
	_teleport_submenu_open = false
	_rebalance_review_open = false
	_byok_config_open = false
	_live_voice_config_open = false
	_rebalance_history_open = false


func _show_quit_confirmation() -> void:
	"""Show a confirmation dialog before quitting to title"""
	_controls_submenu_open = true
	var confirm = Control.new()
	confirm.name = "QuitConfirmDialog"
	confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(confirm)

	var dim = ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	confirm.add_child(dim)

	var dialog_w = 280
	var dialog_h = 120
	var vp = get_viewport().get_visible_rect().size
	var dialog = Control.new()
	dialog.size = Vector2(dialog_w, dialog_h)
	dialog.position = Vector2((vp.x - dialog_w) / 2.0, (vp.y - dialog_h) / 2.0)
	confirm.add_child(dialog)

	var dialog_bg = ColorRect.new()
	dialog_bg.color = PANEL_COLOR
	dialog_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	dialog.add_child(dialog_bg)
	RetroPanel.add_border(dialog, dialog.size, Color(1.0, 0.5, 0.5), Color(0.4, 0.1, 0.1))

	var msg = Label.new()
	msg.text = "Quit to Title Screen?"
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.position = Vector2(0, 16)
	msg.size = Vector2(dialog_w, 20)
	msg.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	msg.add_theme_color_override("font_color", TEXT_COLOR)
	dialog.add_child(msg)

	var sub = Label.new()
	sub.text = "Unsaved progress will be lost."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(0, 36)
	sub.size = Vector2(dialog_w, 16)
	sub.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	sub.add_theme_color_override("font_color", DISABLED_COLOR)
	dialog.add_child(sub)

	var yes_btn = _create_confirm_button("Yes, Quit", Color(1.0, 0.5, 0.5))
	yes_btn.position = Vector2(32, 72)
	yes_btn.size = Vector2(96, 28)
	dialog.add_child(yes_btn)

	var no_btn = _create_confirm_button("No, Stay", Color(0.6, 0.85, 1.0))
	no_btn.position = Vector2(152, 72)
	no_btn.size = Vector2(96, 28)
	dialog.add_child(no_btn)

	var confirm_selected: int = 1

	var yes_hl = yes_btn.get_node_or_null("Highlight")
	var no_hl = no_btn.get_node_or_null("Highlight")
	if no_hl:
		no_hl.visible = true
	if yes_hl:
		yes_hl.visible = false

	var close_dialog = func():
		_controls_submenu_open = false
		confirm.queue_free()

	var do_quit = func():
		if SoundManager:
			SoundManager.play_ui("menu_select")
		quit_to_title.emit()
		queue_free()

	MenuMouseHelper.make_clickable(yes_btn, 0, 96, 28,
		func(_i): do_quit.call(), func(_i): pass)
	MenuMouseHelper.make_clickable(no_btn, 1, 96, 28,
		func(_i): close_dialog.call(), func(_i): pass)

	confirm.set_meta("confirm_selected", confirm_selected)
	confirm.set_meta("do_quit", do_quit)
	confirm.set_meta("close_dialog", close_dialog)
	confirm.set_meta("yes_hl", yes_hl)
	confirm.set_meta("no_hl", no_hl)

	confirm.set_process_input(true)

	var slide_from = dialog.position + Vector2(0, 20)
	dialog.position = slide_from
	dialog.modulate.a = 0.0
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(dialog, "position", dialog.position - Vector2(0, 20), 0.15).set_ease(Tween.EASE_OUT)
	tween.tween_property(dialog, "modulate:a", 1.0, 0.12)

	confirm.set_script(null)
	confirm.tree_exiting.connect(func(): _controls_submenu_open = false)

	confirm.set_meta("_input_func", func(event: InputEvent):
		if not confirm.is_inside_tree():
			return
		var sel: int = confirm.get_meta("confirm_selected", 1)
		var dq = confirm.get_meta("do_quit")
		var cd = confirm.get_meta("close_dialog")
		var yh = confirm.get_meta("yes_hl")
		var nh = confirm.get_meta("no_hl")
		var changed = false
		# Bug fix (2026-04-30): echo guards on the Quit confirmation. Holding
		# Left/Right toggled selection per echo; holding Enter could call
		# do_quit/close repeatedly, double-emitting quit_to_title and
		# double-queue_free'ing the confirm dialog.
		# ⛔ THE 2026-04-30 ECHO FIX WAS HALF: ui_left/ui_right also bind the left stick's X axis,
		# and an axis carries no echo flag — a nudge toggled Yes/No ~5 times on the QUIT dialog.
		var confirm_nav := MenuNav.step(event)
		if confirm_nav == "ui_left" or confirm_nav == "ui_right":
			sel = 1 - sel
			changed = true
		elif event.is_action_pressed("ui_accept") and not event.is_echo():
			if sel == 0:
				dq.call()
			else:
				cd.call()
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("ui_cancel") and not event.is_echo():
			cd.call()
			get_viewport().set_input_as_handled()
			return
		if changed:
			confirm.set_meta("confirm_selected", sel)
			if yh:
				yh.visible = (sel == 0)
			if nh:
				nh.visible = (sel == 1)
			if SoundManager:
				SoundManager.play_ui("menu_move")
			get_viewport().set_input_as_handled()
	)


func _create_confirm_button(label_text: String, text_color: Color) -> Control:
	"""Create a styled button for the confirmation dialog"""
	var btn = Control.new()
	btn.size = Vector2(96, 28)

	var hl = ColorRect.new()
	hl.name = "Highlight"
	hl.color = SELECTED_COLOR
	hl.set_anchors_preset(Control.PRESET_FULL_RECT)
	hl.visible = false
	btn.add_child(hl)

	var lbl = Label.new()
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.position = Vector2(0, 6)
	lbl.size = Vector2(96, 20)
	lbl.add_theme_font_size_override("font_size", TextScale.scaled(row_px()))
	lbl.add_theme_color_override("font_color", text_color)
	btn.add_child(lbl)

	return btn


## Queue #4: per-PC Party Trust rows. Reads from GameLoop.party (live)
## when available, falls back to GameState.player_party (dict mirror) so
## the section still renders from a save-loaded menu-only state.
func _build_party_trust_rows(vbox: Container) -> void:
	var party: Array = _get_party_snapshot()
	if party.is_empty():
		return
	for entry in party:
		var pc_id: String = str(entry.get("id", entry.get("combatant_name", "")))
		if pc_id == "":
			continue
		var display: String = str(entry.get("name", entry.get("combatant_name", pc_id)))
		var trusted: bool = bool(entry.get("player_trust", false))
		var idx: int = _settings_items.size()
		var item = _create_toggle_setting(
			"%s: Trust" % display,
			"Player-delegates %s's turn to their autoscript (untrust here without debug mode)" % display,
			trusted, idx)
		vbox.add_child(item)
		_settings_items.append({"control": item, "type": "toggle", "id": "party_trust:%s" % pc_id})
		MenuMouseHelper.make_clickable(item, idx, 400, 60,
			_on_setting_click.bind(idx), _on_setting_hover.bind(idx))


func _get_party_snapshot() -> Array:
	# One shape for the row-builder + toggle handler: id + name + player_trust.
	var out: Array = []
	var game_loop = get_tree().root.get_node_or_null("GameLoop") if is_inside_tree() else null
	if game_loop and "party" in game_loop and game_loop.party is Array and not game_loop.party.is_empty():
		for member in game_loop.party:
			if member == null or not "player_trust" in member:
				continue
			out.append({
				"id": str(member.combatant_name).to_lower().replace(" ", "_"),
				"name": str(member.combatant_name),
				"player_trust": bool(member.player_trust),
			})
		return out
	if GameState and not GameState.player_party.is_empty():
		for entry in GameState.player_party:
			if not (entry is Dictionary):
				continue
			out.append({
				"id": str(entry.get("combatant_name", "")).to_lower().replace(" ", "_"),
				"name": str(entry.get("combatant_name", "")),
				"player_trust": bool(entry.get("player_trust", false)),
			})
	return out


func _toggle_party_trust(pc_id: String, selected_index: int) -> void:
	var flipped_to: bool = false
	var game_loop = get_tree().root.get_node_or_null("GameLoop") if is_inside_tree() else null
	if game_loop and "party" in game_loop and game_loop.party is Array:
		for member in game_loop.party:
			if member == null or not "player_trust" in member:
				continue
			var member_id: String = str(member.combatant_name).to_lower().replace(" ", "_")
			if member_id == pc_id:
				member.player_trust = not member.player_trust
				flipped_to = member.player_trust
				break
	if GameState and not GameState.player_party.is_empty():
		for entry in GameState.player_party:
			if not (entry is Dictionary):
				continue
			var entry_id: String = str(entry.get("combatant_name", "")).to_lower().replace(" ", "_")
			if entry_id == pc_id:
				entry["player_trust"] = flipped_to if game_loop else not bool(entry.get("player_trust", false))
				flipped_to = bool(entry["player_trust"])
				break
	_update_toggle_display(selected_index, flipped_to)
	if SoundManager:
		SoundManager.play_ui("menu_move")
