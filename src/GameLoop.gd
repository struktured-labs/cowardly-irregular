extends Node

## GameLoop - Controls the exploration → battle → menu game loop
## Manages scene transitions and player persistence

const BATTLE_SCENE_PATH := "res://src/battle/BattleScene.tscn"
const CUTSCENE_DIRECTOR_PATH := "res://src/cutscene/CutsceneDirector.gd"
const HEADLESS_RESOLVER_PATH := "res://src/autogrind/HeadlessBattleResolver.gd"
const OVERWORLD_MENU_PATH := "res://src/ui/OverworldMenu.gd"
const CharacterCreationScreenClass = preload("res://src/ui/CharacterCreationScreen.gd")
const CustomizationScript = preload("res://src/character/CharacterCustomization.gd")
const TitleScreenClass = preload("res://src/ui/TitleScreen.gd")

const RebalanceDaemonScript = preload("res://src/llm/RebalanceDaemon.gd")

# Keep desktop/web eager loading. Android only needs the maps visited in
# this session. Retain each after first use to avoid recompiling on return.
const MAP_PATHS := {
	"OverworldSceneRes": "res://src/exploration/OverworldScene.tscn",
	"HarmoniaVillageRes": "res://src/maps/villages/HarmoniaVillage.tscn",
	"WhisperingCaveRes": "res://src/maps/dungeons/WhisperingCave.tscn",
	"TavernInteriorScript": "res://src/maps/interiors/TavernInterior.gd",
	"InnInteriorScript": "res://src/maps/interiors/InnInterior.gd",
	"ScripturaPlazaScript": "res://src/maps/villages/ScripturaPlaza.gd",
	"ScripturaGuildInteriorScript": "res://src/maps/interiors/ScripturaGuildInterior.gd",
	"ScripturaBookshopInteriorScript": "res://src/maps/interiors/ScripturaBookshopInterior.gd",
	"ShopInteriorScript": "res://src/maps/interiors/ShopInterior.gd",
	"BlacksmithInteriorScript": "res://src/maps/interiors/BlacksmithInterior.gd",
	"HarmoniaChapelInteriorScript": "res://src/maps/interiors/HarmoniaChapelInterior.gd",
	"HarmoniaCartographerInteriorScript": "res://src/maps/interiors/HarmoniaCartographerInterior.gd",
	"EldertreeGraftingHouseInteriorScript": "res://src/maps/interiors/EldertreeGraftingHouseInterior.gd",
	"IronhavenStrikeRegistryInteriorScript": "res://src/maps/interiors/IronhavenStrikeRegistryInterior.gd",
	"FrostholdMeltwaterClockInteriorScript": "res://src/maps/interiors/FrostholdMeltwaterClockInterior.gd",
	"SandriftRainLedgerInteriorScript": "res://src/maps/interiors/SandriftRainLedgerInterior.gd",
	"MapleGarageSaleInteriorScript": "res://src/maps/interiors/MapleGarageSaleInterior.gd",
	"BrasstonRedundancyArchiveInteriorScript": "res://src/maps/interiors/BrasstonRedundancyArchiveInterior.gd",
	"RivetRowIncidentBoardInteriorScript": "res://src/maps/interiors/RivetRowIncidentBoardInterior.gd",
	"NodePrimeCacheInteriorScript": "res://src/maps/interiors/NodePrimeCacheInterior.gd",
	"GrimhollowLanternDebtInteriorScript": "res://src/maps/interiors/GrimhollowLanternDebtInterior.gd",
	"HarmoniaLibraryInteriorScript": "res://src/maps/interiors/HarmoniaLibraryInterior.gd",
	"EldertreeHollowTreeInteriorScript": "res://src/maps/interiors/EldertreeHollowTreeInterior.gd",
	"FrostholdWardenHutInteriorScript": "res://src/maps/interiors/FrostholdWardenHutInterior.gd",
	"SandriftGlassmakerInteriorScript": "res://src/maps/interiors/SandriftGlassmakerInterior.gd",
	"GrimhollowWitchHutInteriorScript": "res://src/maps/interiors/GrimhollowWitchHutInterior.gd",
	"IronhavenWatchtowerInteriorScript": "res://src/maps/interiors/IronhavenWatchtowerInterior.gd",
	"MapleHeightsArcadeInteriorScript": "res://src/maps/interiors/MapleHeightsArcadeInterior.gd",
	"BrasstonClockworkLoftInteriorScript": "res://src/maps/interiors/BrasstonClockworkLoftInterior.gd",
	"RivetRowUnionHallInteriorScript": "res://src/maps/interiors/RivetRowUnionHallInterior.gd",
	"NodePrimeDaemonLoungeInteriorScript": "res://src/maps/interiors/NodePrimeDaemonLoungeInterior.gd",
	"VertexThresholdInteriorScript": "res://src/maps/interiors/VertexThresholdInterior.gd",
	"FrostholdVillageScript": "res://src/maps/villages/FrostholdVillage.gd",
	"EldertreeVillageScript": "res://src/maps/villages/EldertreeVillage.gd",
	"GrimhollowVillageScript": "res://src/maps/villages/GrimhollowVillage.gd",
	"SandriftVillageScript": "res://src/maps/villages/SandriftVillage.gd",
	"IronhavenVillageScript": "res://src/maps/villages/IronhavenVillage.gd",
	"MapleHeightsVillageScript": "res://src/maps/villages/MapleHeightsVillage.gd",
	"MapleStripMallScript": "res://src/maps/villages/MapleStripMall.gd",
	"MapleCommunityCenterInteriorScript": "res://src/maps/interiors/MapleCommunityCenterInterior.gd",
	"EnrichmentAnnexInteriorScript": "res://src/maps/interiors/EnrichmentAnnexInterior.gd",
	"BrasstonVillageScript": "res://src/maps/villages/BrasstonVillage.gd",
	"RivetRowVillageScript": "res://src/maps/villages/RivetRowVillage.gd",
	"NodePrimeVillageScript": "res://src/maps/villages/NodePrimeVillage.gd",
	"VertexVillageScript": "res://src/maps/villages/VertexVillage.gd",
	"IceDragonCaveScript": "res://src/maps/dungeons/IceDragonCave.gd",
	"ShadowDragonCaveScript": "res://src/maps/dungeons/ShadowDragonCave.gd",
	"LightningDragonCaveScript": "res://src/maps/dungeons/LightningDragonCave.gd",
	"FireDragonCaveScript": "res://src/maps/dungeons/FireDragonCave.gd",
	"AssemblyCoreScript": "res://src/maps/dungeons/AssemblyCore.gd",
	"RivetRowTunnelsScript": "res://src/maps/dungeons/RivetRowTunnels.gd",
	"RootProcessScript": "res://src/maps/dungeons/RootProcess.gd",
	"NullChamberScript": "res://src/maps/dungeons/NullChamber.gd",
	"SuburbanUndergroundScript": "res://src/maps/dungeons/SuburbanUnderground.gd",
	"CastleHarmoniaScript": "res://src/maps/dungeons/CastleHarmonia.gd",
	"SteampunkMechanismScript": "res://src/maps/dungeons/SteampunkMechanism.gd",
	"VertexApexScript": "res://src/maps/dungeons/VertexApex.gd",
	"VertexAntechamberScript": "res://src/maps/dungeons/VertexAntechamber.gd",
	"ContrarianDepthsScript": "res://src/maps/dungeons/ContrarianDepths.gd",
	"SteampunkOverworldScript": "res://src/exploration/SteampunkOverworld.gd",
	"SuburbanOverworldScript": "res://src/exploration/SuburbanOverworld.gd",
	"IndustrialOverworldScript": "res://src/exploration/IndustrialOverworld.gd",
	"FuturisticOverworldScript": "res://src/exploration/FuturisticOverworld.gd",
	"AbstractOverworldScript": "res://src/exploration/AbstractOverworld.gd",
}
static var _maps: Dictionary = {}


static func _static_init() -> void:
	var on_demand := OS.has_feature("android")
	_fill_maps(on_demand)
	if not on_demand:
		for path in LATE_PATHS:
			late(path)


## Loads every map up front, or none when they load on first request (Android).
static func _fill_maps(on_demand: bool) -> void:
	if on_demand:
		return
	for key in MAP_PATHS:
		_map_resource(key)


## What a TV loads behind its title instead of before it, in the order a player can reach it. Everywhere else it is all loaded up front.
const LATE_PATHS := [MAP_PATHS.OverworldSceneRes, CUTSCENE_DIRECTOR_PATH, OVERWORLD_MENU_PATH, BATTLE_SCENE_PATH, HEADLESS_RESOLVER_PATH]
static var _late: Dictionary = {}


## A LATE_PATHS resource, loaded now if it is not in yet. One that is part-way in the background is waited for, never started twice.
static func late(path: String) -> Resource:
	if not _late.has(path):
		var res: Resource = null
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS or status == ResourceLoader.THREAD_LOAD_LOADED:
			res = ResourceLoader.load_threaded_get(path)
		if res == null:
			res = load(path)
		if res == null:
			return null
		_late[path] = res
	return _late[path]


## True for the medieval overworld and every village. Asked by script path: naming the two classes would load both at boot.
static func is_outdoor_scene(scene: Node) -> bool:
	var script: Script = scene.get_script() if scene != null else null
	while script != null:
		if script.resource_path in ["res://src/exploration/OverworldScene.gd", "res://src/maps/villages/BaseVillage.gd"]:
			return true
		script = script.get_base_script()
	return false


static func battle_scene_res() -> PackedScene:
	return late(BATTLE_SCENE_PATH) as PackedScene


## Loads LATE_PATHS in the background, one at a time, so two threads never compile scripts that need each other.
func _warm_late_paths() -> void:
	for path in LATE_PATHS:
		if _late.has(path):
			continue
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_request(path)
		while not _late.has(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await get_tree().process_frame
		late(path)


static func _map_resource(key: String):
	if not _maps.has(key):
		_maps[key] = late(MAP_PATHS[key])
	return _maps[key]


enum LoopState {
	TITLE,
	BATTLE,
	EXPLORATION,
	AUTOGRIND,
	CUTSCENE
}

var current_state: LoopState = LoopState.EXPLORATION
var current_scene: Node = null

## Persistent party data
var party: Array[Combatant] = []
## A learned toast names at most this many abilities; the rest are counted.
const LEARNED_TOAST_NAMES := 3
## Learned abilities waiting for this frame's one toast per member: Combatant -> Array of names.
var _learned_burst: Dictionary = {}
var battles_won: int = 0

## Shared equipment pool (unequipped items available to all party members)
var equipment_pool: Dictionary = {
	"weapons": [],
	"armors": [],
	"accessories": []
}


## Autobattle editor overlay
var _autobattle_editor: Control = null
var _autobattle_layer: CanvasLayer = null  # Separate layer to avoid camera zoom
## The member whose battle turn was open when the editor opened, and whether their autobattle was already on.
var _editor_turn_owner: Combatant = null
var _editor_turn_was_auto: bool = false

## F1 controls reference — global, any state, drawn above every other overlay
var _help_overlay: Control = null
var _help_layer: CanvasLayer = null


## Exploration state
var _current_map_id: String = "overworld"

## When entering an interior scene (tavern/inn/shop), the source village id is
## saved here so the interior's exit door can target "village_return" and we
## resolve back to where the player came from. The existing INTERIOR_MAP_IDS
## const (declared near _get_transition_type) is the authoritative interior set.
var _village_origin_id: String = ""


## Public read of the current map_id — exposed so SaveSystem.can_quick_save()
## and others can interrogate location without needing to grep the scene tree.
func get_current_map_id() -> String:
	return _current_map_id


## Public read of the village an interior was entered from -- shop/inn dialogue keys on it.
func get_village_origin_id() -> String:
	return _village_origin_id


## The shop walked up to, handed over the door; consumed and cleared by _create_shop_interior.
var _pending_shop_name: String = ""
var _pending_shop_keeper: String = ""


## Called by VillageShop.interact() immediately before it asks for the interior.
func set_pending_shop_identity(shop: String, keeper: String) -> void:
	_pending_shop_name = shop
	_pending_shop_keeper = keeper


## Tick 307: setter that keeps MapSystem.current_map_id in sync with our
## _current_map_id. Pre-fix MapSystem.current_map_id was only updated by
## MapSystem.load_map, which is bypassed by GameLoop's direct scene routing
## for villages/dungeons/interiors. Result: bestiary mark_seen/mark_defeated
## (BattleScene/BattleManager/HeadlessBattleResolver), WorldMapMenu location
## label, autogrind dashboard location, and the save serialization all read
## a stale value (empty string or last MapSystem.load_map target — usually
## "overworld") regardless of where the player actually was. A monster
## defeated in fire_dragon_cave was logged as defeated in "overworld" in
## the bestiary; save records of a player at a dungeon save crystal stored
## the wrong map_id. Keeping MapSystem.current_map_id in sync via this
## setter fixes every read site at once without touching the load path.
func _set_current_map_id(id: String) -> void:
	_current_map_id = id
	if MapSystem and "current_map_id" in MapSystem:
		MapSystem.current_map_id = id
	# Tick 310: also sync GameState.current_world from the map_id so
	# GameOverScreen + LLMContext + any other reader sees the correct
	# world. Pre-fix current_world was set ONLY by autogrind's region-
	# advance signal, so a player dying in suburban_overworld with a
	# fresh save (never touched autogrind) saw the W1 game-over title.
	# Skip when GameState is unreachable (test envs).
	if GameState and "current_world" in GameState:
		var w: int = _get_world_for_map(id)
		# Shared interiors (inn/shop/quest rooms) carry no world in their id, so prefix matching zeroes them to W1 — the village we entered from is the truth.
		# 2026-09-12: only for rooms that name no world. `_village_origin_id` is set to
		# whatever map you came FROM, which is right for exit routing and wrong for
		# identity — teleport from industrial_overworld into the Scriptura guild (W1) and
		# it reported World 4, dressing the party in industrial costume and playing W4's
		# battle bed inside a World 1 room. A named room's own id outranks the origin.
		if id in INTERIOR_MAP_IDS and _village_origin_id != "" and not _map_id_declares_its_world(id):
			w = _get_world_for_map(_village_origin_id)
		if w != GameState.current_world:
			GameState.current_world = w
	# Tick 311: derive _current_terrain from the map_id at the same point
	# so save-load and autogrind hand-off see fresh terrain. Pre-fix the
	# terrain was only re-derived on battle-trigger and area-transition;
	# loading a save inside fire_dragon_cave and immediately starting
	# autogrind passed "plains" (the default) into start_grind, which
	# rendered the wrong battle background until the first ENEMY scripted
	# event ticked. Closes the same drift class as the world sync above.
	_current_terrain = _get_terrain_for_map(id)


## Tick 310: derive world number (1-6) from a map_id. Used by
## _set_current_map_id to keep GameState.current_world in sync with
## exploration. Heuristic-based prefix matching: W2 (suburban), W3
## (steampunk), W4 (industrial), W5 (futuristic), W6 (abstract) keys
## are distinctive; everything else falls back to W1 (medieval —
## covers harmonia / dragon caves / 5 side villages / Castle Harmonia
## / Whispering Cave). Adding a new W2-W6 region without updating
## this needs a push_warning at the call site so the gap is loud.
## map-id prefix -> world, ONE table read by both the resolver and the predicate below.
## Two parallel lists would drift, and a drift between two lists that must agree is the
## defect class this whole block exists to fix.
##
## W1 IS LISTED EXPLICITLY, which it was not before. Its ids carry no shared prefix — the
## medieval overworld is literally `overworld` — so "no match" and "World 1" were the same
## answer, and `_get_world_for_map("scriptura_guild") -> 1` carried no information: it was
## the default firing, not a match. Naming them is what lets `_map_id_declares_its_world`
## tell those two apart.
const WORLD_PREFIXES: Array = [
	["suburban_", 2], ["maple_", 2], ["enrichment_", 2],
	["steampunk_", 3], ["brasston", 3],
	["industrial_", 4], ["rivet_row", 4], ["assembly_", 4],
	["futuristic_", 5], ["node_prime", 5], ["root_process", 5],
	["abstract_", 6], ["vertex", 6], ["null_chamber", 6],
	# W1 — Medieval. `overworld` is the whole id, not a prefix of another world's:
	# "suburban_overworld".begins_with("overworld") is false.
	["overworld", 1], ["harmonia_", 1], ["castle_harmonia", 1], ["whispering_cave", 1],
	["scriptura_", 1], ["eldertree_", 1], ["frosthold_", 1], ["grimhollow_", 1],
	["ironhaven_", 1], ["sandrift_", 1], ["tavern_", 1],
]


## True when the id NAMES a world, rather than merely failing to name another one.
## The distinction the caller needs: a room that declares W1 is in W1 wherever you
## arrived from; a room that declares nothing (`inn_interior`, `shop_interior_item` —
## one id, eleven villages) has no world of its own and must borrow the origin's.
func _map_id_declares_its_world(id: String) -> bool:
	for entry in WORLD_PREFIXES:
		if id.begins_with(str(entry[0])):
			return true
	return false


func _get_world_for_map(id: String) -> int:
	for entry in WORLD_PREFIXES:
		if id.begins_with(str(entry[0])):
			return int(entry[1])
	# Unrecognised ids still answer W1, unchanged: callers that only want a world
	# number keep the old contract. Ask _map_id_declares_its_world when the
	# difference between "W1" and "no idea" matters.
	return 1


## True when the player is inside one of the small village-side interior
## rooms. SaveSystem skips auto-save in this state because MapSystem
## doesn't track interiors (they're loaded by GameLoop's scene-routing,
## not MapSystem.load_map), so MapSystem.current_map_id would be stale —
## the resume path would either spawn the player in the wrong location
## or fail to load any map at all.
func is_inside_interior() -> bool:
	return _current_map_id in INTERIOR_MAP_IDS

var _spawn_point: String = "default"
var _exploration_scene: Node = null
var _player_position: Vector2 = Vector2.ZERO  # Save position for battle return
var _position_floor: int = 0  # Floor that tile was saved on; 0 means apply it on whatever opens (load, overworld)
var _position_layout: int = 0  # Cave layout version that tile was saved against; 0 means unknown
## Tile and facing captured on the way INTO a shared interior. village_return lands there; -1 facing means leave the new sprite's default.
var _pending_facing: int = -1
var _has_interior_return: bool = false
var _interior_return_position: Vector2 = Vector2.ZERO
var _interior_return_facing: int = -1
var _current_cave_floor: int = 1  # Track current floor in multi-floor dungeons
var _current_terrain: String = "plains"  # Current terrain type for battle backgrounds

## Last battle config for retry
var _last_battle_enemies: Array = []  # Enemy IDs from last battle
var _last_battle_is_encounter: bool = false  # Was it a random encounter?
## The species of the grind's current battle, so a grind wipe's Retry re-fights THAT fight (struktured 2026-11-01: it fought his last manual one).
var _last_grind_enemies: Array = []
## Shown on the game-over screen's Retry row; set by whoever knows what Retry will fight, cleared when the screen closes.
var _game_over_retry_against: String = ""

## Tick 471: Spotlight Duel state. `start_solo_battle` sets these
## before firing `_start_battle_async`; `_on_battle_ended` reads them
## to short-circuit its normal exploration-return flow (the cutscene
## is still driving; we don't fade/scene-swap). Cleared by
## `start_solo_battle` after `spotlight_battle_ended` is emitted.
var _spotlight_duel_active: bool = false
var _pending_spotlight_unlock: String = ""  # PC job id ("fighter", etc.); "" when no unlock target
var _pending_spotlight_unlock_toast: String = ""  # deferred to _resume_exploration_after_cutscene — an immediate toast rendered under the aftermath dialogue
var _spotlight_loss_exit: String = ""  # "continue" | "title" — taken after the cutscene tears down so a load is not fighting a still-live director
var _spotlight_saved_autobattle: bool = false  # duelist's pre-duel autobattle toggle, restored after (duels force manual)
var _stashed_boss_defeat: Dictionary = {}  # boss spec parked across a game-over retry (defeat clears the live spec)
var _spotlight_saved_party: Array[Combatant] = []
signal spotlight_battle_ended(victory: bool)

## Loss thresholds that promote a duelist to the next hint tier (msg 2472). Fires TutorialHints spotlight_hint_<job>_<tier> at start_solo_battle. Struktured's morale-friendly cadence: player gets 2 losses to figure it out themselves before tier-1 fires; extend the array to add tier 4+ later. Explicit thresholds over a formula so per-boss tuning is one edit.
const SPOTLIGHT_HINT_THRESHOLDS: Array = [2, 4, 6]

## Area transition fade overlay (reused across all area transitions)
var _area_fade_layer: CanvasLayer = null
var _day_night_overlay: DayNightOverlay = null
var _day_clock: DayClockWidget = null
var _area_fade_rect: ColorRect = null

## Overworld menu
var _overworld_menu: Control = null
var _overworld_menu_layer: CanvasLayer = null
var _teleport_transition_pending: bool = false  # set before the teardown on a teleport: the destination sets music, so restoring the pre-menu bed would play the world being LEFT
var _pre_menu_music_state: Dictionary = {}  # capture_music_state() snapshot while pause menu is open — a raw _current_music string cannot carry AREA beds, so W2+ overworlds restored wrong (struktured in-play report 2026-08-08)
var _menu_hidden_hud: Array = []
## The last autogrind console that signalled; it can outlive GameLoop's own handle (his .758 screenshot).
var _signalled_console = null

## Party Chat (opt-in flavor cutscenes)
var _party_chat_menu: Control = null
## Settings opened from the field (Start). Tracked so the overworld-menu opener can refuse while it is up.
var _field_settings_menu: Control = null
var _party_chat_menu_layer: CanvasLayer = null
var _party_chat_indicator: Control = null
var _party_chat_indicator_layer: CanvasLayer = null

## Autogrind
var _autogrind_controller: Node = null
var _autogrind_ui: Control = null
var _autogrind_ui_layer: CanvasLayer = null
var _is_autogrinding: bool = false
var _autogrind_dashboard: Control = null
var _autogrind_overlay: Control = null
var _autogrind_overlay_layer: CanvasLayer = null
var _autogrind_paused_layer: CanvasLayer = null
var _autogrind_battle_summaries: Array = []
var _autogrind_summary: Control = null
## The stop banner's layer while it is up, so the summary can take the screen from it (_after_the_stop_banner).
var _grind_stop_banner: CanvasLayer = null
var _controller_overlay: ControllerOverlay = null
var _controller_overlay_layer: CanvasLayer = null

## Character creation
var _character_creation_screen: Control = null
var _first_launch: bool = true  # True if no save exists

## Title screen
var _title_screen: Control = null
var _title_layer: CanvasLayer = null

## R9 (inference_failed breadcrumb, principle #7): one-time latch so the FIRST
## LLM fallback in a session surfaces a brief, in-voice notice instead of being
## truly silent. Subsequent failures stay quiet (no toast spam).
var _llm_notice_shown: bool = false

## Companion latch — first successful non-fallback LLM response in a session
## surfaces a "Dynamic dialogue active" toast so desktop+Ollama players know
## the LLM is wired up. Subsequent successes stay quiet.
var _llm_success_notice_shown: bool = false

## First-open latch for the autobattle editor — fires the autobattle_intro
## tutorial hint once per save (TutorialHints itself enforces the once-per-save).
var _autobattle_editor_ever_opened: bool = false

func _ready() -> void:
	Input.joy_connection_changed.connect(_on_pad_came_or_went)
	## Boot canary (2026-07-01 gray-void post-mortem): if load-bearing
	## scene scripts failed to compile (stale class cache after new
	## class_name merges), the game used to boot into an empty
	## default-clear viewport with live input and 37 SCRIPT ERRORs
	## buried in the log. Detect it and put an actionable message on
	## screen instead.
	_check_boot_canaries()

	# Initialize equipment pool with extra items
	_init_equipment_pool()

	## Tick 178: surface save corruption events to the player.
	## Pre-fix save_corrupted and the new corruption_effect_added
	## signals fired but had NO listeners — player corrupted their
	## save via Scriptweaver/etc. and got zero visible feedback
	## that the corruption increased or that a NEW effect landed.
	## Toast banner is the right surface (matches the existing
	## save-toast / autosave-toast pattern at _on_any_save_completed).
	if GameState:
		if GameState.has_signal("save_corrupted") and not GameState.save_corrupted.is_connected(_on_save_corruption_increased):
			GameState.save_corrupted.connect(_on_save_corruption_increased)
		if GameState.has_signal("corruption_effect_added") and not GameState.corruption_effect_added.is_connected(_on_corruption_effect_added):
			GameState.corruption_effect_added.connect(_on_corruption_effect_added)
		## Tick 179: surface Scriptweaver edits to game constants.
		## game_constant_modified fires from modify_constant (the
		## Scriptweaver's main verb) but had ZERO listeners — same
		## silent failure class as tick 178's save_corrupted gap.
		if GameState.has_signal("game_constant_modified") and not GameState.game_constant_modified.is_connected(_on_game_constant_modified):
			GameState.game_constant_modified.connect(_on_game_constant_modified)
		# Tick 264: bestiary kill-milestone toast — fires once per
		# (monster, threshold) pair across the save.
		if GameState.has_signal("bestiary_kill_milestone") and not GameState.bestiary_kill_milestone.is_connected(_on_bestiary_kill_milestone):
			GameState.bestiary_kill_milestone.connect(_on_bestiary_kill_milestone)

	## Tick 254: surface party-chat event unlocks. Pre-fix the player
	## triggered an event flag (boss kill, level 10, magic shop, etc.)
	## and the chat silently appeared in PartyChatMenu — they wouldn't
	## notice until next menu visit. Toast banner ("New chat: <title>")
	## gives the immediate feedback signal.
	if PartyChatSystem and PartyChatSystem.has_signal("event_chat_unlocked") \
			and not PartyChatSystem.event_chat_unlocked.is_connected(_on_event_chat_unlocked):
		PartyChatSystem.event_chat_unlocked.connect(_on_event_chat_unlocked)

	# Day/night tint (layer 40, world-only) + band-change consumers (music bus etc.)
	_day_night_overlay = DayNightOverlay.new()
	add_child(_day_night_overlay)
	_day_clock = DayClockWidget.new()
	add_child(_day_clock)
	if GameState and GameState.has_signal("time_of_day_changed") \
			and not GameState.time_of_day_changed.is_connected(_on_time_of_day_changed):
		GameState.time_of_day_changed.connect(_on_time_of_day_changed)

	# Create the persistent area-transition fade overlay (layer=90, below BattleTransition=100)
	_area_fade_layer = CanvasLayer.new()
	_area_fade_layer.layer = 90
	add_child(_area_fade_layer)
	_area_fade_rect = ColorRect.new()
	_area_fade_rect.color = Color.BLACK
	_area_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_area_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_area_fade_rect.modulate.a = 0.0
	_area_fade_layer.add_child(_area_fade_rect)

	# Gamepad diagnostic overlay (F11)
	var diag_layer = CanvasLayer.new()
	diag_layer.layer = 99
	add_child(diag_layer)
	var diag = GamepadDiagnostic.new()
	diag_layer.add_child(diag)

	# Check for existing save to determine if this is first launch
	_first_launch = not _save_exists()

	_watch_slot_loads(SaveSystem)

	# Toast on any save (manual or auto)
	if SaveSystem and SaveSystem.has_signal("save_completed"):
		if not SaveSystem.save_completed.is_connected(_on_any_save_completed):
			SaveSystem.save_completed.connect(_on_any_save_completed)

	# Toast on any save failure — pre-fix, save_failed had ZERO listeners
	# so a player who pressed Save in the chapel got silent rejection
	# with no feedback. Surface the specific reason from _save_block_reason.
	if SaveSystem and SaveSystem.has_signal("save_failed"):
		if not SaveSystem.save_failed.is_connected(_on_any_save_failed):
			SaveSystem.save_failed.connect(_on_any_save_failed)

	# Flush runtime party → GameState BEFORE every save reads it.
	# Pre-fix this only ran when the overworld menu opened, so battle
	# gains since the last menu open vanished from auto-saves.
	if SaveSystem and SaveSystem.has_signal("pre_save_sync"):
		if not SaveSystem.pre_save_sync.is_connected(_sync_party_to_game_state):
			SaveSystem.pre_save_sync.connect(_sync_party_to_game_state)

	# Always show title screen first
	_show_title_screen()

	# R9 (inference_failed breadcrumb): connect deferred — LLMService autoloads
	# late, so /root/LLMService may not exist yet at our _ready. Deferring runs
	# the hookup after the current frame's autoload init settles.
	_connect_llm_breadcrumb.call_deferred()

	# Log startup
	if DebugLogOverlay:
		DebugLogOverlay.log("[GAME] Started")
	# Every worktree shares one user://logs, so a log has to say which build wrote it (semver + commit in a source run).
	print("[GAME] Build %s" % Version.display())

	# Arg-gated render smoke — see _maybe_run_battle_smoke.
	_maybe_run_battle_smoke()
	_maybe_run_dev_fight()
	_maybe_run_hud_shots()


## `godot -- --fight=skeleton,skeleton` — boot straight into an interactive battle (dev art/feel testing, struktured 2026-08-17).
func _maybe_run_dev_fight() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fight="):
			var ids := a.trim_prefix("--fight=").split(",", false)
			if ids.is_empty():
				return
			await get_tree().create_timer(1.0).timeout
			_close_title_screen()
			await get_tree().process_frame
			_create_party()
			var enemies: Array = []
			for id in ids:
				enemies.append(str(id).strip_edges())
			print("[DEV] --fight boot: %s" % [enemies])
			_start_battle_async(enemies, false)
			return


## `xvfb-run godot -- --hud-shots` — room-to-breathe HUD pass (struktured 2026-10-03) visual
## proof: condensed log in the left column, the expand overlay, an enriched turn-order card,
## and a mid-sweep frame of the new victory banner. Saves to user://smoke/hud_*.png.
func _maybe_run_hud_shots() -> void:
	if not ("--hud-shots" in OS.get_cmdline_user_args()):
		return
	AudioServer.set_bus_mute(0, true)
	await get_tree().create_timer(1.0).timeout
	print("[HUD-SHOTS] starting")
	_close_title_screen()
	await get_tree().process_frame
	await get_tree().process_frame
	_create_party()
	DirAccess.make_dir_recursive_absolute("user://smoke")
	# Two enemies — a tall-ish EnemyStatusPanel is the interesting case for the log's clearance.
	await _start_battle_async(["goblin", "goblin"], true)
	await get_tree().create_timer(2.5).timeout
	await _smoke_shot("hud_battle_default")

	# Dismiss the one-time "Battle Controls" tutorial hint — it floats above every battle panel
	# and would otherwise sit on top of the log overlay in the next shot.
	_smoke_tap("ui_accept")
	await get_tree().create_timer(0.3).timeout

	var battle_scene: Node = current_scene
	if battle_scene and is_instance_valid(battle_scene) and battle_scene.has_method("_toggle_log_overlay"):
		battle_scene._toggle_log_overlay()
		await get_tree().create_timer(0.4).timeout
		await _smoke_shot("hud_log_expanded")
		battle_scene._toggle_log_overlay()
		await get_tree().create_timer(0.3).timeout

	# Force a kill so the victory banner plays, and grab it mid-sweep. A direct take_damage()
	# during PLAYER_SELECTING doesn't by itself re-evaluate the win condition (that normally
	# happens post-action-resolution) — nudge BattleManager to check right away.
	if battle_scene and is_instance_valid(battle_scene) and "test_enemies" in battle_scene:
		for e in battle_scene.test_enemies:
			if is_instance_valid(e):
				e.take_damage(99999)
	if BattleManager and BattleManager.has_method("_check_victory_conditions"):
		BattleManager._check_victory_conditions()
	var waited := 0.0
	while battle_scene and is_instance_valid(battle_scene) and battle_scene.get_node_or_null("VictoryResults") == null and waited < 8.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	await get_tree().create_timer(0.12).timeout  # catch the sweep band mid-flight, before it settles
	await _smoke_shot("hud_victory_mid_banner", 0.985)
	await get_tree().create_timer(1.0).timeout
	await _smoke_shot("hud_victory_settled")
	print("[HUD-SHOTS] done")
	get_tree().quit()


## `xvfb-run godot -- --battle-smoke` (battle only) or `-- --render-smoke` (overworld walk frames + battle) — pixels catch what source pins can't
func _maybe_run_battle_smoke() -> void:
	var full: bool = "--render-smoke" in OS.get_cmdline_user_args()
	if not full and not ("--battle-smoke" in OS.get_cmdline_user_args()):
		return
	# Smoke runs are headed (xvfb) so the headless auto-mute never engages — mute here or music hits real speakers.
	AudioServer.set_bus_mute(0, true)
	await get_tree().create_timer(1.0).timeout
	print("[SMOKE] render smoke starting (full=%s)" % str(full))
	# Deterministic smoke: neutralize this box's dev flags — debug_all_pcs_unlocked force-clears is_player_trusted (BattleManager) and breaks the game-over leg's auto-play.
	if GameState and "debug_all_pcs_unlocked" in GameState:
		GameState.debug_all_pcs_unlocked = false
	# ...and random encounters: one firing during the walk legs made EVERY later map leg bail
	if EncounterSystem:
		EncounterSystem.encounters_enabled = false
	_close_title_screen()
	await get_tree().process_frame
	await get_tree().process_frame
	_create_party()
	DirAccess.make_dir_recursive_absolute("user://smoke")
	if full:
		await _smoke_enter_map("overworld")
		await get_tree().create_timer(1.5).timeout
		# mid-stride captures — the garbled-walk sprite class is only visible while moving
		for dir_action in ["ui_right", "ui_left"]:
			Input.action_press(dir_action)
			await get_tree().create_timer(0.7).timeout
			await _smoke_shot("overworld_walk_%s" % dir_action.trim_prefix("ui_"))
			Input.action_release(dir_action)
		# village: NPC sheets + quest markers in one frame
		await _smoke_enter_map("harmonia_village")
		await get_tree().create_timer(1.5).timeout
		await _smoke_shot("village")
		# the 5 villages holding W1 quest givers + QuestExaminePoints — no smoke on any platform had ever entered one
		for _vid in ["sandrift_village", "frosthold_village", "grimhollow_village", "ironhaven_village", "eldertree_village"]:
			await _smoke_enter_map(_vid)
			await get_tree().create_timer(1.0).timeout
			await _smoke_shot(_vid)
		# interiors: NOTHING on any platform had ever loaded one in a built game (inn charges gold, the rest carry quest content)
		for _iid in ["inn_interior", "tavern_interior", "sandrift_glassmaker", "frosthold_meltwater_clock", "ironhaven_watchtower"]:
			await _smoke_enter_map(_iid)
			await get_tree().create_timer(0.8).timeout
			await _smoke_shot(_iid)
		# W2 and W3: five worlds ship and the smoke had only ever entered W1 and one W6 room, so
		# every suburban/steampunk regression was invisible to pixels. Two walks in W2 because the
		# garbled-walk sprite class only shows while moving; one still frame each elsewhere.
		await _smoke_enter_map("suburban_overworld")
		await get_tree().create_timer(1.5).timeout
		for w2_dir in ["ui_right", "ui_down"]:
			Input.action_press(w2_dir)
			await get_tree().create_timer(0.7).timeout
			await _smoke_shot("w2_walk_%s" % w2_dir.trim_prefix("ui_"))
			Input.action_release(w2_dir)
		await _smoke_player_path_battle()
		await _smoke_enter_map("maple_heights_village")
		await get_tree().create_timer(1.2).timeout
		await _smoke_shot("w2_village")
		await _smoke_enter_map("steampunk_overworld")
		await get_tree().create_timer(1.5).timeout
		await _smoke_shot("w3_overworld")
		await _smoke_enter_map("brasston_village")
		await get_tree().create_timer(1.2).timeout
		await _smoke_shot("w3_village")
		# The Vertex Apex — the LAST ROOM IN THE GAME had never had a screenshot taken of it
		# by anything, human or automated, until this leg (struktured's go, wishlist item).
		await _smoke_enter_map("vertex_apex")
		await get_tree().create_timer(1.2).timeout
		await _smoke_shot("vertex_apex")
		await _smoke_enter_map("harmonia_village")
		await get_tree().create_timer(1.0).timeout
		# settings (Start) then the overworld/party menu (X) — the week's UI churn surfaces
		_smoke_tap("ui_menu")
		await get_tree().create_timer(1.0).timeout
		await _smoke_shot("settings")
		_smoke_tap("ui_cancel")
		await get_tree().create_timer(0.5).timeout
		_smoke_key(FieldMenuKey.TOGGLE_KEY)
		await get_tree().create_timer(1.0).timeout
		await _smoke_shot("overworld_menu")
		# cursor rests on Quest Log — one confirm renders the QuestSystem UI
		_smoke_tap("ui_accept")
		await get_tree().create_timer(1.0).timeout
		await _smoke_shot("quest_log")
		_smoke_tap("ui_cancel")
		await get_tree().create_timer(0.4).timeout
		_smoke_tap("ui_cancel")
		await get_tree().create_timer(0.5).timeout
		# autobattle grid editor (F5) — the design-pillar surface, never before in automation
		_smoke_key(KEY_F5)
		await get_tree().create_timer(1.2).timeout
		await _smoke_shot("autobattle_editor")
		# verified close: the tutorial hint consumes one keypress, so a blind F5 left the editor ghosting under later screens
		for close_try in range(3):
			_smoke_key(KEY_F5)
			await get_tree().create_timer(0.6).timeout
			if _autobattle_editor == null or not is_instance_valid(_autobattle_editor):
				break
		# Formations + Records reference pages (v3.33.66/.72) — direct-instanced so
		# render coverage doesn't depend on brittle menu-cursor driving.
		# 2026-07-16: parent them in a CanvasLayer like real play (OverworldMenu lives in layer 50) — bare add_child put them in WORLD space under the scrolled village camera, so the smoke shot a screen no player can see (rows at world coords, no backdrop).
		var smoke_ui_layer := CanvasLayer.new()
		smoke_ui_layer.layer = 50
		add_child(smoke_ui_layer)
		var FormationsScript = load("res://src/ui/FormationsMenu.gd")
		if FormationsScript:
			var fm = FormationsScript.new()
			fm.party = party
			smoke_ui_layer.add_child(fm)
			await get_tree().create_timer(0.6).timeout
			await _smoke_shot("formations_page")
			fm.queue_free()
			await get_tree().process_frame
		var RecordsScript = load("res://src/ui/RecordsMenu.gd")
		if RecordsScript:
			var rm = RecordsScript.new()
			smoke_ui_layer.add_child(rm)
			await get_tree().create_timer(0.6).timeout
			await _smoke_shot("records_page")
			rm.queue_free()
			await get_tree().process_frame
		smoke_ui_layer.queue_free()
		await get_tree().process_frame
		# shop UI via the real VillageShop path — the progression item's purchase surface
		var smoke_shop = load("res://src/exploration/VillageShop.gd").new()
		smoke_shop.shop_type = VillageShop.ShopType.BLACK_MAGIC
		smoke_shop.shop_name = "The Arcanum"
		add_child(smoke_shop)
		smoke_shop._show_shop_menu(null)
		await get_tree().create_timer(1.2).timeout
		await _smoke_shot("shop")
		if smoke_shop._shop_layer and is_instance_valid(smoke_shop._shop_layer):
			smoke_shop._shop_layer.queue_free()
		smoke_shop.queue_free()
		await get_tree().create_timer(0.5).timeout
		# cave, then battle FROM it — the scene that leaked under battle 2026-07-02
		await _smoke_enter_map("whispering_cave")
		await get_tree().create_timer(1.5).timeout
		await _smoke_shot("cave")
	await _start_battle_async(["goblin"], true)
	await get_tree().create_timer(2.5).timeout
	var xform := get_viewport().get_canvas_transform()
	print("[SMOKE] canvas transform origin=%s scale=%s" % [str(xform.origin), str(xform.get_scale())])
	if xform.origin != Vector2.ZERO:
		_smoke_failed = true
	await _smoke_shot("battle_smoke")
	# A GROUP ACTION, before autobattle takes the wheel — the party is in PLAYER_SELECTING here and
	# nowhere else in this smoke, so this is the only window the leg can run in.
	await _smoke_group_action()
	# auto-play only AFTER battle_smoke: with no input the party waits in PLAYER_SELECTING forever
	for m in party:
		if m and is_instance_valid(m) and "player_trust" in m:
			m.player_trust = true
	# the Select-key path — enabling autobattle alone leaves the already-open menu waiting on input
	if current_scene and is_instance_valid(current_scene) and current_scene.has_method("_enable_all_autobattle"):
		current_scene._enable_all_autobattle()
	# the duel must wait for the live battle to end — a fixed sleep raced RNG-length battles
	var _bwait := 0.0
	while BattleManager.current_state != BattleManager.BattleState.INACTIVE and _bwait < 90.0:
		await get_tree().create_timer(0.5).timeout
		_bwait += 0.5
	# a SILENT timeout here shot a live battle into both legs below and still printed PASS
	if BattleManager.current_state != BattleManager.BattleState.INACTIVE:
		print("[SMOKE] FAIL: battle still active after %.1fs — post_battle_return/duel_smoke show a live battle" % _bwait)
		_smoke_failed = true
	# dismiss victory and walk the battle→exploration seam — the gray-screen regression class
	# repeat: a tutorial hint eats the first tap, so one tap left the victory panel up
	var _battle_ref := current_scene
	var _rwait := 0.0
	while current_scene == _battle_ref and _rwait < 25.0:
		_smoke_tap("ui_accept")
		await get_tree().create_timer(1.0).timeout
		_rwait += 1.0
	if current_scene == _battle_ref:
		print("[SMOKE] FAIL: still in the battle scene after %.0fs of dismiss taps — no exploration return" % _rwait)
		_smoke_failed = true
	await get_tree().create_timer(1.5).timeout
	await _smoke_shot("post_battle_return")
	if full:
		# start_solo_battle REFUSES while a battle is live, and only push_warning'd about it
		if BattleManager.current_state != BattleManager.BattleState.INACTIVE:
			print("[SMOKE] FAIL: battle still live — solo duel will be refused, duel_smoke shows no duel")
			_smoke_failed = true
		# spotlight duel leg: trust the fighter so turns auto-play, capture mid-duel
		for m in party:
			if m and is_instance_valid(m) and "player_trust" in m:
				m.player_trust = true
		start_solo_battle("fighter", "fighter_skeleton_knight")
		await get_tree().create_timer(4.0).timeout
		await _smoke_shot("duel_smoke")
		# game-over leg: force-resolve the duel, cripple the party, lose to a dragon
		BattleManager.end_battle(true)
		var _gwait := 0.0
		# A duel victory now runs the confirm-gated victory sequence, so the smoke has to press
		# through it exactly like the post-battle leg above — without this the smoke waits on a
		# button no one is holding and the game-over leg never gets its turn.
		while BattleManager.current_state != BattleManager.BattleState.INACTIVE and _gwait < 20.0:
			_smoke_tap("ui_accept")
			await get_tree().create_timer(0.5).timeout
			_gwait += 0.5
		# start_solo_battle is STILL SUSPENDED on `await spotlight_battle_ended` at this point, and
		# resuming it tears the duel scene down and returns to exploration. Starting the next battle
		# before that unwinds ran both at once: exploration came back mid-execution and the resolver
		# kept iterating freed combatants ("previously freed" x3, cowir-deploy's .239 web smoke).
		# INACTIVE means the BATTLE ended, not that the DUEL finished unwinding — wait for the flag.
		# The tap belongs to the CONFIRM WAIT, not to the battle-state wait, and the two stopped
		# coinciding the moment this flag loop was added: end_battle(true) makes the state INACTIVE
		# immediately, so the loop above exits before pressing anything, while the duel is still
		# suspended on a press that now never comes. Deadlock by construction — keep tapping here.
		var _dwait := 0.0
		while _spotlight_duel_active and _dwait < 15.0:
			_smoke_tap("ui_accept")
			await get_tree().create_timer(0.25).timeout
			_dwait += 0.25
		if _spotlight_duel_active:
			print("[SMOKE] FAIL: spotlight duel never unwound after %.1fs — next battle would race its teardown" % _dwait)
			_smoke_failed = true
		await get_tree().create_timer(0.5).timeout
		for m in party:
			if m and is_instance_valid(m):
				m.current_hp = 1
		# Top of the speed ladder for this leg only: Engine.time_scale multiplies delta, so a
		# saturated box advances more game time per rendered frame instead of fewer rounds.
		var _speed_was: int = BattleSpeed.index
		BattleSpeed.index = BattleSpeed.BATTLE_SPEEDS.size() - 1
		## Umbraxis arrives here without his cave, so leave the note his cutscene leaves: this leg measures the wipe, not an intro panel.
		GameState.boss_intro_cutscene_for = "shadow_dragon"
		await _start_battle_async(["shadow_dragon"], true)
		var game_over_node: Node = await _smoke_await_wipe()
		BattleSpeed.index = _speed_was
		if game_over_node != null:
			await get_tree().create_timer(1.0).timeout
			await _smoke_shot("game_over", 0.97)
	await get_tree().create_timer(0.2).timeout
	print("[SMOKE] VERDICT: %s" % ("FAIL" if _smoke_failed else "PASS"))
	get_tree().quit(1 if _smoke_failed else 0)


## ⛔ THE WIPE LEG WAS BOUNDED BY ABSOLUTE PROCESS AGE AND IT CONFLATED TWO OUTCOMES.
## Measured 2026-10-12 at load 23.84/24: the leg got 192.7s of its 280s budget, advanced rounds the
## whole time, produced no game over, and printed "game_over screen never appeared" — which reads as
## a game-over REGRESSION and was a slow box. Same wedge-read-as-a-red substitution as exit 124.
##
## Two independent bounds now, because they mean opposite things, and the ORDER is the semantics:
##   ended_without_game_over  the battle finished and no screen came up. A real bug.
##   stalled   no round advanced in SMOKE_WIPE_STALL_MS -> the battle stopped progressing. A real bug.
##   budget    rounds still advancing but the leg outran SMOKE_WIPE_BUDGET_MS -> a slow box, not a bug.
## Stall is checked BEFORE budget so a frozen battle is never reported as a slow box. Both are
## measured on Time.get_ticks_msec() (unscaled by Engine.time_scale) and RELATIVE to the leg's own
## start, so legs added upstream can no longer eat this one's window — the old absolute form
## silently shrank it by every second anything before it spent.
const SMOKE_WIPE_BUDGET_MS := 90000
const SMOKE_WIPE_STALL_MS := 25000
## How long after the battle goes INACTIVE the screen may still take to appear. The defeat sequence
## runs between the two, so this is not slack — it is the width of a real gap.
const SMOKE_WIPE_GRACE_MS := 15000
## The verdict must print before deploy_web.sh's outer `timeout 300` SIGTERMs us: a kill at 300s
## leaves no VERDICT line, which is indistinguishable from a crash.
const SMOKE_VERDICT_FLOOR_MS := 285000
## Which bound tripped, for the smoke's own report and for the guard — the distinction this fix
## exists to make is state, not only a print.
var _smoke_wipe_reason: String = ""
var _smoke_failed: bool = false


## raw key event — the overworld menu binds to physical keys, not an action
func _smoke_key(keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventKey.new()
	up.keycode = keycode
	up.pressed = false
	Input.parse_input_event(up)


## real InputEventAction pair — Input.action_press only sets poll-state and never reaches event handlers
## Every map leg enters through here. _start_exploration BAILS while a battle owns the screen,
## leaving the previous frame up — and the shot still saved "OK", so 13 legs went vacuous silently.
func _smoke_enter_map(map_id: String) -> void:
	_cutscene_cooldown = true
	# A successful entry frees the old scene and instantiates a new one, so an
	# UNCHANGED instance means _start_exploration returned early. Battle state is
	# only one of its early returns; this catches the rest, and a map that fails
	# to build at all. Without it the shot is silently of the previous map.
	var before_id: int = current_scene.get_instance_id() if is_instance_valid(current_scene) else 0
	_set_current_map_id(map_id)
	await _start_exploration()
	# ⛔ QUIET THE FRESH SPAWNER HERE, NOT AT THE NEXT SHOT. _smoke_quiet_the_roamers() had exactly one
	# call site — the top of _smoke_shot() — and its own comment already said why that is wrong:
	# "every map leg builds a fresh scene with a fresh spawner". Entering a map builds that spawner
	# ENABLED, and nothing disabled it until the next picture was taken. The walk legs hold that
	# window open longest because the player is deliberately moved through it:
	#   _smoke_enter_map("overworld") -> 1.5s -> action_press(dir) -> 0.7s -> _smoke_shot()
	# i.e. ~2.2s of live roamers with the player walking into them. Measured on .443's web RED:
	# encounters_enabled was FALSE throughout (the random path was shut), yet a battle started
	# between the walk shots and the village shot and every later leg bailed — the roamer path,
	# which consults no flag. Same signature this file's :717 comment recorded at .265.
	_smoke_quiet_the_roamers()
	var screen_owner: String = _smoke_screen_owner()
	if screen_owner != "":
		print("[SMOKE] FAIL: '%s' leg bailed — %s, this shot is the previous frame" % [map_id, screen_owner])
		_smoke_failed = true
	elif not is_instance_valid(current_scene) or current_scene.get_instance_id() == before_id:
		print("[SMOKE] FAIL: '%s' leg built no new scene — _start_exploration returned early, this shot is the previous map" % map_id)
		_smoke_failed = true


func _smoke_tap(action: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = true
	Input.parse_input_event(ev)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	Input.parse_input_event(up)


## Roaming monsters are the SECOND battle-start path and the smoke only ever gated the first.
## EncounterSystem.encounters_enabled stops random encounters; a roamer walking into the player is
## MonsterSpawner -> monster_touched -> _on_roaming_monster_touched, which nothing suppressed. It
## surfaced as an intermittent "a live battle owns the screen" on a DIFFERENT map leg each attempt
## (cowir-deploy, .265 web) — and it got worse today because several dead-lookup repairs turned
## monster moods and elite spawning on for the first time. Re-applied per shot: every map leg
## builds a fresh scene with a fresh spawner.
## Which bound (if any) has tripped. STATIC and pure so the guard can drive every branch without a
## GameLoop: no test can instantiate one, and a loop that only reports by `print` is not assertable.
## `since_inactive_ms` is -1 while the battle is live. A GRACE window after it ends is load-bearing:
## the GameOverScreen is added SEVERAL FRAMES AFTER the battle goes INACTIVE, so concluding at the
## first inactive poll reports a wiped party as a missing screen. Measured — this function's first
## version did exactly that and the smoke printed "ended at round 5 with no game over screen" one
## line after the engine logged "=== DEFEAT ===". The unit arms passed, because they encoded the
## same wrong model as the code; only the real run disagreed.
static func smoke_wipe_verdict(elapsed_ms: int, since_progress_ms: int, since_inactive_ms: int,
		budget_ms: int, stall_ms: int, grace_ms: int) -> String:
	if since_inactive_ms >= 0:
		return "ended_without_game_over" if since_inactive_ms >= grace_ms else ""
	if since_progress_ms >= stall_ms:
		return "stalled"
	if elapsed_ms >= budget_ms:
		return "budget"
	return ""


## Which of the two owns the screen, or "" for neither; a live battle outranks a starting transition.
static func smoke_screen_owner(state_inactive: bool, transition_pending: bool) -> String:
	if not state_inactive:
		return "a live battle owns the screen"
	if transition_pending:
		return "a battle transition is starting"
	return ""


## Both facts off the live engine: current_state flips to BATTLE frames AFTER the trigger (.705).
func _smoke_screen_owner() -> String:
	var inactive: bool = BattleManager == null or BattleManager.current_state == BattleManager.BattleState.INACTIVE
	return smoke_screen_owner(inactive, _battle_transition_starting)


## Wait out a starting transition, end whatever battle it produced, and tap until it is gone.
func _smoke_end_any_battle() -> void:
	var settling: float = 0.0
	while _battle_transition_starting and settling < 12.0:
		await get_tree().create_timer(0.25).timeout
		settling += 0.25
	if BattleManager.current_state != BattleManager.BattleState.INACTIVE:
		BattleManager.end_battle(true)
	var back: float = 0.0
	while BattleManager.current_state != BattleManager.BattleState.INACTIVE and back < 15.0:
		_smoke_tap("ui_accept")
		await get_tree().create_timer(0.5).timeout
		back += 0.5


## Wait for the party wipe to produce a GameOverScreen, bounded by PROGRESS rather than by the clock.
## Returns the screen, or null having already said which bound tripped and what it means.
func _smoke_await_wipe() -> Node:
	var leg_start: int = Time.get_ticks_msec()
	var last_round: int = -1
	var last_progress: int = leg_start
	var inactive_since: int = -1
	## Constant for the leg: its own budget, clamped so the VERDICT still prints before the outer
	## `timeout 300`. maxi keeps it positive if an upstream leg has already spent the floor.
	var budget: int = mini(SMOKE_WIPE_BUDGET_MS, maxi(1000, SMOKE_VERDICT_FLOOR_MS - leg_start))
	_smoke_wipe_reason = ""
	while true:
		for c in get_children():
			if c is GameOverScreen:
				_smoke_wipe_reason = "game_over"
				print("[SMOKE] wipe: game over after %.1fs at round %d" % [
					(Time.get_ticks_msec() - leg_start) / 1000.0, BattleManager.current_round])
				return c
		await get_tree().create_timer(0.25).timeout
		var now: int = Time.get_ticks_msec()
		if BattleManager.current_round != last_round:
			last_round = BattleManager.current_round
			last_progress = now
		var fighting: bool = BattleManager.current_state != BattleManager.BattleState.INACTIVE
		if fighting:
			inactive_since = -1
		elif inactive_since < 0:
			inactive_since = now
		_smoke_wipe_reason = smoke_wipe_verdict(now - leg_start, now - last_progress,
			-1 if fighting else now - inactive_since, budget, SMOKE_WIPE_STALL_MS, SMOKE_WIPE_GRACE_MS)
		match _smoke_wipe_reason:
			"":
				continue
			"ended_without_game_over":
				print("[SMOKE] FAIL: wipe battle ended at round %d and no game over screen came up within %.0fs" % [
					last_round, SMOKE_WIPE_GRACE_MS / 1000.0])
			"stalled":
				print("[SMOKE] FAIL: wipe STALLED — no round advanced in %.0fs (stuck at round %d, %.1fs into the leg)" % [
					(now - last_progress) / 1000.0, last_round, (now - leg_start) / 1000.0])
			"budget":
				print("[SMOKE] FAIL: wipe leg OUTRAN ITS BUDGET after %.1fs while still advancing (round %d) — a slow box, not a missing game over" % [
					(now - leg_start) / 1000.0, last_round])
			_:
				## ⛔ A BRANCH SET WITH NO ELSE DOES NOT HANDLE THE NEXT KIND SAFELY — it fails
				## SILENTLY. Without this arm a fifth reason from `smoke_wipe_verdict` printed
				## nothing at all and the two lines below still failed the smoke, so the gate would
				## have reported a bare VERDICT: FAIL with the explanation missing — which is the
				## exact defect this leg was built to remove, reintroduced by the leg's own dispatch.
				## @cowir-deploy's generalisation of @cowir-sfx's three-kinds-of-print lesson.
				print("[SMOKE] FAIL: wipe leg stopped for an UNRECOGNISED reason '%s' at round %d, %.1fs in — add a branch for it" % [
					_smoke_wipe_reason, last_round, (now - leg_start) / 1000.0])
		_smoke_failed = true
		return null
	return null


## A battle entered the way a PLAYER enters one. EVERY other battle in this smoke is started by
## `_start_battle_async`, which bypasses `_on_exploration_battle_triggered` and the battle
## transition entirely — so the whole roamer -> touch -> trigger -> transition chain shipped with no
## pixel or integration coverage, and .654's rollback lived in exactly that region.
##
## ⚠️ `_smoke_enter_map` calls `_smoke_quiet_the_roamers`, and `MonsterSpawner.set_enabled(false)`
## DESPAWNS as well as stopping spawns — so this leg re-arms the spawner and waits for one to
## appear rather than expecting to find one. Without the re-arm there is nothing to touch and the
## leg would pass by measuring an empty map.
##
## The touch is a real physics overlap, not a handler call: the player is moved onto the roamer and
## `body_entered` fires on its own. Walking there with `Input.action_press` would be the same chain
## with aiming added, and aiming at a wandering target is what makes a smoke leg flaky.
func _smoke_player_path_battle() -> void:
	var scene: Node = current_scene
	if scene == null or not is_instance_valid(scene) or not scene.has_signal("battle_triggered"):
		print("[SMOKE] FAIL: player-path battle leg has no exploration scene to drive")
		_smoke_failed = true
		return
	var spawner: Node = scene.get("monster_spawner") if "monster_spawner" in scene else null
	if spawner == null or not is_instance_valid(spawner) or not spawner.has_method("set_enabled"):
		print("[SMOKE] FAIL: player-path battle leg found no monster spawner")
		_smoke_failed = true
		return
	spawner.set_enabled(true)

	var roamer: Node2D = null
	var waited: float = 0.0
	while roamer == null and waited < 6.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
		for m in (spawner.get("_monsters") if "_monsters" in spawner else []):
			if m is Node2D and is_instance_valid(m):
				roamer = m
				break
	if roamer == null:
		print("[SMOKE] FAIL: no roamer spawned in %.1fs — the player-path battle leg measured an empty map" % waited)
		_smoke_failed = true
		return

	## Observational proof the SCENE emitted it: a battle that appeared without this signal came
	## from somewhere other than the path a player takes, which is the thing being covered.
	var fired: Array = [false]
	scene.battle_triggered.connect(func(_e, _t): fired[0] = true, CONNECT_ONE_SHOT)

	var p: Node2D = scene.get("player") if "player" in scene else null
	if p == null or not is_instance_valid(p):
		print("[SMOKE] FAIL: player-path battle leg has no player to move")
		_smoke_failed = true
		return
	## Stand where the roamer's TOUCH is, not on its origin: in Mode 7 the touch circle sits where the player is drawn (.792).
	var touch_at: Vector2 = roamer.global_position
	var touch_shape = roamer.get("_collision")
	if touch_shape is Node2D and is_instance_valid(touch_shape):
		touch_at = (touch_shape as Node2D).global_position
	p.global_position = touch_at
	var settle: float = 0.0
	while not fired[0] and settle < 4.0:
		await get_tree().physics_frame
		await get_tree().create_timer(0.1).timeout
		settle += 0.1
	if not fired[0]:
		print("[SMOKE] FAIL: touched a roamer and the scene never emitted battle_triggered — the player path is broken")
		_smoke_failed = true
		return

	var armed: float = 0.0
	while BattleManager.current_state == BattleManager.BattleState.INACTIVE and armed < 12.0:
		await get_tree().create_timer(0.25).timeout
		armed += 0.25
	if BattleManager.current_state == BattleManager.BattleState.INACTIVE:
		print("[SMOKE] FAIL: battle_triggered fired but no battle began within %.1fs — the transition dropped it" % armed)
		_smoke_failed = true
		return
	await get_tree().create_timer(1.2).timeout
	await _smoke_shot("w2_roamer_battle")
	print("[SMOKE] player-path battle: trigger -> transition -> battle in %.1fs" % (settle + armed))

	## Hand the fight back immediately. The leg covers the ENTRY, and a real fight here would cost
	## the wipe leg's budget for coverage the goblin leg already has.
	## And no CHAIN after it: alerted roamers near the touch join as further links, and this victory would
	## start the next one, a real fight the hand-back plays by tapping accept and can LOSE (.772 try1, 761, 766:
	## every recent smoke FAIL had chain=1). The chain forming is still covered by its [CHAIN] line above.
	var dropped: int = _smoke_drop_chain()
	if dropped > 0:
		print("[SMOKE] player-path battle: dropped %d chained battle(s); the leg covers the entry" % dropped)
	BattleManager.end_battle(true)
	var back: float = 0.0
	while BattleManager.current_state != BattleManager.BattleState.INACTIVE and back < 15.0:
		_smoke_tap("ui_accept")
		await get_tree().create_timer(0.5).timeout
		back += 0.5
	## Back on a map, not just out of the battle: `_smoke_enter_map` early-returns while a battle
	## scene is up, so a leg that stopped at INACTIVE would leave every later leg shooting this one.
	## An exploration scene is the thing that owns a monster_spawner.
	var leaked: int = 0
	var waited_back: float = 0.0
	## .669 narrowed this window and .705 fell into it anyway: absorb the leak instead of bailing five later legs.
	for _attempt in range(3):
		var rewind: float = 0.0
		var polls: int = 0
		while rewind < 15.0 and not (current_scene != null and is_instance_valid(current_scene) and "monster_spawner" in current_scene):
			if polls % 5 == 0:
				_smoke_tap("ui_accept")
			polls += 1
			await get_tree().create_timer(0.1).timeout
			rewind += 0.1
		waited_back += rewind
		## The map that comes back has a fresh ENABLED spawner, and the player stands where the last roamer was.
		_smoke_quiet_the_roamers()
		var leak: String = _smoke_screen_owner()
		if leak == "":
			break
		leaked += 1
		print("[SMOKE] a battle still owns the screen after the hand-back (%s), absorbing it, attempt %d" % [leak, leaked])
		await _smoke_end_any_battle()
	var screen_owner: String = _smoke_screen_owner()
	if screen_owner != "":
		print("[SMOKE] FAIL: the player-path battle never ended — %s after %d absorb attempt(s), every later leg would bail" % [screen_owner, leaked])
		_smoke_failed = true
	elif not (current_scene != null and is_instance_valid(current_scene) and "monster_spawner" in current_scene):
		print("[SMOKE] FAIL: the player-path battle ended but exploration never came back in %.1fs" % waited_back)
		_smoke_failed = true


## Ends any chain the player-path touch started and returns how many links it dropped. The victory path continues
## a chain only while _chain_links is non-empty, so an empty one returns to the map.
func _smoke_drop_chain() -> int:
	var dropped: int = _chain_links.size()
	_end_chain()
	return dropped


## Pool the party's AP into one strike — the design pillar nothing in automation had ever executed.
##
## ⛔ WHAT THIS COVERS AND WHAT IT DOES NOT, because the distinction is the whole design. It drives
## `player_group_attack` -> `_execute_group_action` -> `_apply_vulnerability_window`, which had no
## runtime coverage at all: @cowir-deploy measured **0 occurrences of "group"** in the archived .660
## smoke log, and two authored status cues reachable only from that window have never played.
## It does NOT drive the command menu's group row. That is deliberate: @cowir-controller measured
## `Win98Menu:937` deaf for 80ms after every spawn, with `ignore_time_scale = true` — so the window
## is 80ms of WALL CLOCK at any speed, it re-arms per character (~203 spawns in one session), and a
## press that lands in it reads as "no group row" rather than as a mistimed press. The menu has its
## own guards on their surface; adding a flake here to re-cover it would be a bad trade.
##
## 🔑 EVERY FAILURE BELOW SAYS WHETHER THE SETUP OR THE FEATURE BROKE. A leg whose arrangement can
## fail silently reports a working feature as broken — my own wipe leg called a correctly-wiped party
## a missing game-over screen, and @cowir-deploy's probe arm passed 17 runs while measuring the wrong
## branch. `all_out_attack` is chosen for the same reason: limit_break needs 4 AP from every
## participant and combo_magic needs 2 AP plus two distinct elements, so either would make the leg's
## setup a precondition the smoke has to ARRANGE, and an unmet arrangement is indistinguishable from
## a broken gate unless something asserts it first.
func _smoke_group_action() -> void:
	if BattleManager.current_state == BattleManager.BattleState.INACTIVE:
		print("[SMOKE] FAIL: group-action leg has no live battle — SETUP, not the feature")
		_smoke_failed = true
		return

	var waited: float = 0.0
	while BattleManager.current_state != BattleManager.BattleState.PLAYER_SELECTING and waited < 20.0:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	if BattleManager.current_state != BattleManager.BattleState.PLAYER_SELECTING:
		print("[SMOKE] FAIL: never reached PLAYER_SELECTING in %.1fs (state=%s) — SETUP, not the feature: the leg could not get a turn to spend" % [
			waited, str(BattleManager.current_state)])
		_smoke_failed = true
		return

	## #763: turn order is NOT fixed — the starting party lost its secondary jobs and with them the
	## speed that put the fighter early, so the leg can land on the LAST selector, who has nobody after
	## them to pool with. Step BACK (go_back_to_previous_player, bounded) to an earlier selector who has at
	## least one later-acting ally. Not defer: deferring runs the round, and the party kills the lone goblin.
	var participants: Array = BattleManager.group_participants()
	var deferred: int = 0
	while participants.size() < 2 and deferred < 8:
		var was = BattleManager.current_combatant
		BattleManager.go_back_to_previous_player()
		if BattleManager.current_combatant == was:
			break
		deferred += 1
		var w2: float = 0.0
		while BattleManager.current_state != BattleManager.BattleState.PLAYER_SELECTING and w2 < 20.0:
			await get_tree().create_timer(0.25).timeout
			w2 += 0.25
		if BattleManager.current_state != BattleManager.BattleState.PLAYER_SELECTING:
			break
		participants = BattleManager.group_participants()
	if deferred > 0:
		print("[SMOKE] group action: stepped back %d selector(s) to reach one with later-acting allies (%d participants)" % [deferred, participants.size()])
	if participants.size() < 2:
		print("[SMOKE] FAIL: only %d group participant(s) available — SETUP, not the feature: a group action needs the party to pool, and this smoke's party should supply several" % participants.size())
		_smoke_failed = true
		return

	## Observational, like the roamer leg's `battle_triggered`: the signal is the proof the execution
	## path ran, rather than the absence of an error.
	var fired: Array = [false, 0]
	BattleManager.group_attack_executing.connect(
		func(parts, _gt, _tg, _fid): fired[0] = true; fired[1] = (parts as Array).size(),
		CONNECT_ONE_SHOT)

	BattleManager.player_group_attack("all_out_attack")
	var settle: float = 0.0
	while not fired[0] and settle < 20.0:
		await get_tree().create_timer(0.25).timeout
		settle += 0.25
	if not fired[0]:
		print("[SMOKE] FAIL: player_group_attack(all_out_attack) with %d participants ready never reached _execute_group_action in %.1fs — THE FEATURE, not the setup" % [
			participants.size(), settle])
		_smoke_failed = true
		return

	print("[SMOKE] group action: %d of %d participants struck together in %.1fs" % [
		int(fired[1]), participants.size(), settle])
	await get_tree().create_timer(0.8).timeout
	await _smoke_shot("group_attack")


func _smoke_quiet_the_roamers() -> void:
	if current_scene == null or not is_instance_valid(current_scene):
		return
	var spawner: Node = current_scene.get("monster_spawner") if "monster_spawner" in current_scene else null
	if spawner != null and is_instance_valid(spawner) and spawner.has_method("set_enabled"):
		spawner.set_enabled(false)


func _smoke_shot(shot_name: String, max_dominant: float = 0.92) -> void:
	_smoke_quiet_the_roamers()
	var img: Image = null
	var dominant: float = 1.0
	# a solid frame is usually a capture racing a scene fade — ride it out before calling it a void
	for attempt in range(4):
		img = get_viewport().get_texture().get_image()
		if img == null or img.is_empty():
			# headless has no viewport texture — smoke there is for log mining, not pixels
			print("[SMOKE] %s skipped (no viewport texture — headless run)" % shot_name)
			return
		dominant = _dominant_color_ratio(img)
		if dominant < max_dominant:
			break
		await get_tree().create_timer(0.7).timeout
	var err := img.save_png("user://smoke/%s.png" % shot_name)
	# past the cap = a void/black screen wearing a UI — the boot-canary class, but caught pre-deploy
	var ok: bool = err == OK and dominant < max_dominant
	if not ok:
		_smoke_failed = true
	print("[SMOKE] %s saved err=%d size=%s dominant=%.2f %s" % [shot_name, err, str(img.get_size()), dominant, "OK" if ok else "FAIL"])


func _dominant_color_ratio(img: Image) -> float:
	var counts: Dictionary = {}
	var total: int = 0
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			var c: Color = img.get_pixel(x, y)
			var key: int = (int(c.r * 15) << 8) | (int(c.g * 15) << 4) | int(c.b * 15)
			counts[key] = int(counts.get(key, 0)) + 1
			total += 1
	var best: int = 0
	for k in counts:
		best = maxi(best, int(counts[k]))
	return float(best) / float(maxi(1, total))


func _connect_llm_breadcrumb() -> void:
	"""R9: safe-connect to LLMService.inference_failed. Guards the singleton
	(autoload may not exist if the subsystem is stripped) AND the signal (so a
	future LLMService refactor that renames/drops it degrades to a no-op rather
	than a crash). Idempotent — won't double-connect on a re-entrant call."""
	var llm := get_node_or_null("/root/LLMService")
	if not llm:
		return
	if not llm.has_signal("inference_failed"):
		return
	if not llm.inference_failed.is_connected(_on_llm_inference_failed):
		llm.inference_failed.connect(_on_llm_inference_failed)
	# Companion-success breadcrumb — symmetric to inference_failed.
	if llm.has_signal("inference_succeeded") and not llm.inference_succeeded.is_connected(_on_llm_inference_succeeded):
		llm.inference_succeeded.connect(_on_llm_inference_succeeded)


func _on_llm_inference_failed(_mode: String, reason: String) -> void:
	"""R9 (principle #7 — silent failures are worse than crashes): the FIRST
	time dynamic dialogue falls back in a session, surface a brief, unobtrusive,
	in-voice notice so the player knows scripted lines are a fallback, not a bug.
	Latched to one-shot via _llm_notice_shown so repeated failures never spam.
	Toast auto-dismisses (~2s hold + fade); no input is stolen.

	Reason-aware gating: inference_failed is a BROAD telemetry signal emitted on
	EVERY fallback — including per-response guard rejections (one refusal-pattern
	line or one schema-invalid JSON) from a perfectly HEALTHY backend. Those are
	NOT an outage: dynamic dialogue is available, one turn just fell back. Only
	surface the "unavailable" breadcrumb for genuine backend-availability
	failures; quiet otherwise (whitelist, so a future outage reason simply won't
	toast rather than mis-toast as available)."""
	## "backend cannot produce JSON" belongs here: only NullBackend declares supports_json() false
	## (HTTPBackend returns true unconditionally), and NullBackend being ACTIVE means no real backend
	## is ready — so it cannot mis-toast a healthy one. Without it a player whose only LLM feature is
	## JSON-mode (Boss Strategy alone) heard nothing, because text and choose never ran to fail.
	const _AVAILABILITY_REASONS := ["no ready backend", "request failed or cancelled", "client_timeout",
		"backend cannot produce JSON"]
	if reason not in _AVAILABILITY_REASONS:
		return  # quiet: guard rejection from a working backend, not an outage
	if _llm_notice_shown:
		return
	_llm_notice_shown = true
	if current_state == LoopState.TITLE:
		return  # Nothing dialogue-facing on the title screen — stay quiet there.
	if Toast:
		Toast.show(self, "Dynamic dialogue unavailable — falling back to scripted lines.", Toast.WARNING_COLOR)


func _on_llm_inference_succeeded(_mode: String) -> void:
	"""Companion to _on_llm_inference_failed: one-shot confirmation that the
	LLM is alive in this session. Closes the telemetry loop for desktop+Ollama
	players who otherwise can't tell scripted from dynamic dialogue."""
	if _llm_success_notice_shown:
		return
	if current_state == LoopState.TITLE:
		return
	# defer (not consume) during battle presentation — first inference is often the boss's own dialogue, and the toast landed center-screen mid-duel
	if BattleManager and BattleManager.current_state != BattleManager.BattleState.INACTIVE:
		return
	# boss INTRO dialogue runs before BattleManager arms — gate on the loop state too or the toast slips in pre-battle
	if current_state == LoopState.BATTLE:
		return
	_llm_success_notice_shown = true
	if Toast:
		Toast.show(self, "Dynamic dialogue active.", Toast.SUCCESS_COLOR)


## Helper for the EXPLORATION→BATTLE transition race that ticks 15/16
## first caught. An encounter pushes 'encounter_transition' onto
## InputLockManager and awaits ~0.5s of BattleTransition. During that
## window current_state is still EXPLORATION, but opening any menu
## puts it under the loading battle scene. Returns true ONLY for the
## EXPLORATION + locked combination, so BATTLE-state dialogue locks
## (which legitimately want to allow some hotkeys) aren't affected.
##
## Tick 79 extension: also true during area-transition fade-IN.
## _transition_in_progress is set true at the start of
## _on_area_transition and stays true until the match block clears
## the fade-out. The 'area_transition_fade' InputLockManager lock
## only covers fade-OUT (tick 77 — pushed after _start_exploration's
## pop_all), so fade-IN previously slipped past callers that only
## checked InputLockManager. F5/F6/Select and Start → settings use it,
## so those inputs are blocked across the whole fade, not just fade-out.
func _in_exploration_transition() -> bool:
	if current_state != LoopState.EXPLORATION:
		return false
	if _transition_in_progress:
		return true
	return InputLockManager != null and InputLockManager.is_locked()


## L, R and both together on the field; it sees every shoulder event so a release during a grind or a fight is never missed.
var _field_shoulders := FieldShoulders.new()


func _field_takes_a_shoulder() -> bool:
	return current_state == LoopState.EXPLORATION and not _a_screen_owns_the_field() and not _in_exploration_transition()


func _on_pad_came_or_went(_device: int, _connected: bool) -> void:
	_field_shoulders.forget()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _field_shoulders != null:
		_field_shoulders.forget()


func _input(event: InputEvent) -> void:
	var shoulder: String = _field_shoulders.read(event, _field_takes_a_shoulder()) if event is InputEventJoypadButton else ""

	# F12 screenshot — always available, any state
	if event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == KEY_F12:
		_take_screenshot()
		get_viewport().set_input_as_handled()
		return

	# F8 feedback bundle — screenshot + log + save + state, one file a tester can send back
	if event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == KEY_F8:
		_write_feedback_bundle()
		get_viewport().set_input_as_handled()
		return

	# Controls reference — always available, any state, toggles. F1 on keyboard, R3 on a pad:
	# R3 is the only button free in the whole InputMap, and a controller-only player otherwise
	# has NO route to the one screen that tells them what the buttons do.
	if event is InputEventKey and event.pressed and not event.is_echo() and event.keycode == KEY_F1:
		_toggle_help_overlay()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_RIGHT_STICK:
		_toggle_help_overlay()
		get_viewport().set_input_as_handled()
		return

	# F2 quick-save / F3 quick-load — global hotkeys, any in-game state.
	# Skipped during title screen, character creation, and active battles
	# (SaveSystem.can_quick_save also enforces no-battle, but we early-exit
	# here too so the toast doesn't try to flash mid-cutscene).
	# Added 2026-05-03 per QOL audit.
	if event is InputEventKey and event.pressed and not event.is_echo():
		# F2 quick-save is blocked during CUTSCENE state (Spotlight Duels
		# spec, cowir-main msg 1964): mid-cutscene captures an ambiguous
		# state because the cutscene now embeds a battle step. SaveSystem.
		# can_quick_save() also gates on cutscene state (belt + suspenders
		# so a stray call from anywhere else in the tree hits the same
		# defense).
		if event.keycode == KEY_F2 and current_state != LoopState.TITLE and current_state != LoopState.CUTSCENE and not _character_creation_screen:
			_quick_save_with_toast()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F3 and current_state != LoopState.TITLE and current_state != LoopState.CUTSCENE and not _character_creation_screen:
			_quick_load_with_toast()
			get_viewport().set_input_as_handled()
			return

	# Block input handling during title screen or character creation
	if current_state == LoopState.TITLE or _character_creation_screen:
		return

	# A paused grind has handed back the field, so the branch below never saw the press its badge asks for.
	if _is_grind_resume_press(event):
		_resume_paused_grind()
		get_viewport().set_input_as_handled()
		return

	# During autogrind, block editor/menu but allow B to stop
	if current_state == LoopState.AUTOGRIND:
		if _autogrind_ui_open():
			return  # UI handles its own input
		if event.is_action_pressed("ui_cancel"):
			_stop_autogrind("Manual stop")
			get_viewport().set_input_as_handled()
			return
		# A TV remote's Right and Up: it has none of the keys below.
		var remote := AutogrindInputHelper.remote_action(event)
		if remote != "":
			match remote:
				"tier_cycle":
					if _autogrind_controller and is_instance_valid(_autogrind_controller):
						_autogrind_controller.cycle_tier()
				"turbo":
					if current_scene and "turbo_mode" in current_scene:
						current_scene.turbo_mode = not current_scene.turbo_mode
						BattleManager.turbo_mode = current_scene.turbo_mode
			get_viewport().set_input_as_handled()
			return
		# Y button toggles turbo mode
		if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y:
			if current_scene and current_scene.has_method("set") and "turbo_mode" in current_scene:
				current_scene.turbo_mode = not current_scene.turbo_mode
				BattleManager.turbo_mode = current_scene.turbo_mode
				print("[AUTOGRIND] Turbo mode: %s" % ("ON" if current_scene.turbo_mode else "OFF"))
			get_viewport().set_input_as_handled()
			return
		# Y key (keyboard) toggles turbo mode
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_Y:
			if current_scene and "turbo_mode" in current_scene:
				current_scene.turbo_mode = not current_scene.turbo_mode
				BattleManager.turbo_mode = current_scene.turbo_mode
				print("[AUTOGRIND] Turbo mode: %s" % ("ON" if current_scene.turbo_mode else "OFF"))
			get_viewport().set_input_as_handled()
			return
		# R key opens the rules editor mid-grind. The dashboard surface binds this through
		# AutogrindInputHelper; without it here the control works on one tier and not the next.
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
			_on_dashboard_adjust_rules()
			get_viewport().set_input_as_handled()
			return
		# Start does it on a pad. Every other control in this branch has both devices; this one was
		# keyboard-only, so a pad player could not adjust rules mid-grind at all.
		# As the ACTION, like the pause binding below. I wrote the raw index first to match
		# classify_event's dashboard mapping, and test_remap_reaches_every_handler_regression was
		# right to red it: ui_menu is remappable and bound to START, so a raw handler keeps firing
		# on the old button after a rebind while the new one does nothing. The dashboard's raw site
		# is declared in that guard's ledger because it is MODAL and owns the button while open —
		# this branch is the live grind state and owns nothing.
		if event is InputEventJoypadButton and event.is_action_pressed("ui_menu"):
			_on_dashboard_adjust_rules()
			get_viewport().set_input_as_handled()
			return
		# T key (keyboard) cycles tier
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_T:
			if _autogrind_controller and is_instance_valid(_autogrind_controller):
				_autogrind_controller.cycle_tier()
			get_viewport().set_input_as_handled()
			return
		# P key toggles pause/resume
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P:
			_toggle_autogrind_pause()
			get_viewport().set_input_as_handled()
			return
		# The autobattle-toggle button pauses the grind. As the ACTION, not raw index 4: a Controls
		# rebind moves it and this must follow (test_remap_reaches_every_handler caught the raw form).
		if event is InputEventJoypadButton and event.is_action_pressed("battle_toggle_auto"):
			_toggle_autogrind_pause()
			get_viewport().set_input_as_handled()
			return
		# L+R shoulder together cycles tier
		if event is InputEventJoypadButton and event.pressed:
			if event.button_index == JOY_BUTTON_LEFT_SHOULDER or event.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				# event.device, not 0 — see AutogrindInputHelper.classify_event for why.
				if Input.is_joy_button_pressed(event.device, JOY_BUTTON_LEFT_SHOULDER) and Input.is_joy_button_pressed(event.device, JOY_BUTTON_RIGHT_SHOULDER):
					if _autogrind_controller and is_instance_valid(_autogrind_controller):
						_autogrind_controller.cycle_tier()
					get_viewport().set_input_as_handled()
					return
		return

	# F5 = Open autobattle editor for current/first player
	if event is InputEventKey and event.pressed and event.keycode == KEY_F5:
		if _in_exploration_transition():
			get_viewport().set_input_as_handled()
			return
		_toggle_autobattle_editor()
		get_viewport().set_input_as_handled()

	# F6 or Select button = Toggle autobattle for ALL players
	if event is InputEventKey and event.pressed and event.keycode == KEY_F6:
		if _in_exploration_transition():
			get_viewport().set_input_as_handled()
			return
		_toggle_all_autobattle()
		get_viewport().set_input_as_handled()

	# Gamepad Select button (button 4 on most controllers)
	# IMPORTANT: skip in BATTLE state — BattleScene._input has its own
	# battle_toggle_auto handler that fires on the same Minus press, and
	# BOTH firing means GameLoop toggles ON→OFF then BattleScene sees OFF
	# and toggles back to ON. Net effect: nothing. (Audit-fix 2026-05-04
	# for the persistent "I press Minus, autobattle stays on" bug.)
	# Block when autogrind UI is open — don't toggle autobattle behind it.
	# Action, not raw BACK: a Controls rebind moves battle_toggle_auto and this must follow it.
	if event is InputEventJoypadButton and event.is_action_pressed("battle_toggle_auto"):
		if _autogrind_ui_open():
			get_viewport().set_input_as_handled()
		elif current_state == LoopState.BATTLE:
			# Pass through — BattleScene._input handles it
			pass
		elif _in_exploration_transition():
			get_viewport().set_input_as_handled()
		else:
			_toggle_all_autobattle()
			get_viewport().set_input_as_handled()

	# Start button = context-dependent:
	# - Autogrind UI open: consumed here so AutogrindUI handles it (toggle grinding)
	# - In battle: SMART — if autobattle is currently ON for any character,
	#   disable it (matches user expectation that pressing the obvious button
	#   stops the auto-fighting). If autobattle is OFF, open the editor (the
	#   pre-2026-05-03 behavior, preserved so existing tutorial hints and
	#   NPC dialogue references stay accurate).
	#   User feedback: "I pressed start/select etc. and I didn't auto battle
	#   disable" — pressing Plus expecting toggle, but it opened the editor
	#   instead with no obvious way to disable from there.
	# - In exploration/village/cave: open settings menu
	if event.is_action_pressed("ui_menu"):
		if _autogrind_ui_open():
			# Let AutogrindUI._input handle Start → toggle grinding
			# Do NOT consume input here — AutogrindUI needs to see it
			pass
		elif current_state == LoopState.BATTLE:
			# Escape is BACK, never OPEN (struktured 2026-08-30). It binds ui_menu as well as
			# ui_cancel, so it was opening the autobattle editor mid-fight — which his artist
			# read as a pause menu he could not escape. Start still opens it.
			# ENTER is the same defect: it is the ONLY key bound to BOTH ui_accept and ui_menu.
			if event is InputEventKey and event.keycode in [KEY_ESCAPE, KEY_ENTER]:
				return
			if not _autobattle_editor or not is_instance_valid(_autobattle_editor):
				# Decide: toggle off if any party has autobattle on, else open editor
				var any_auto_on := false
				for member in party:
					var char_id: String = member.combatant_name.to_lower().replace(" ", "_")
					if AutobattleSystem.is_autobattle_enabled(char_id):
						any_auto_on = true
						break
				if any_auto_on:
					_toggle_all_autobattle()  # disables (since any was on)
				else:
					_toggle_autobattle_editor()
				get_viewport().set_input_as_handled()
		elif current_state == LoopState.EXPLORATION:
			# Escape belongs to the overworld menu (x_pressed block below).
			# ui_menu ALSO binds it, so one press opened Settings stacked
			# OVER the overworld menu (web-smoke stage-3 find 2026-07-11).
			if event is InputEventKey and event.keycode == KEY_ESCAPE:
				pass
			## The editor's ability/item ring reads Start and Enter in _unhandled_input: left unconsumed, never Settings over it.
			elif _field_editor_open():
				pass
			else:
				# Block during battle transition (encounter fired but state
				# hasn't flipped to BATTLE yet — that flip happens after the
				# transition await in _on_exploration_battle_triggered, so
				# raw state-check leaves a ~0.5s window where Start would
				# open settings UNDER the loading battle scene).
				# Fade-in holds no lock yet; the helper also reads _transition_in_progress.
				if _in_exploration_transition():
					get_viewport().set_input_as_handled()
					return
				_open_settings_menu()
				get_viewport().set_input_as_handled()

	# Open the overworld menu (exploration only); the buttons live in OverworldMenu.is_toggle_event
	var x_pressed := FieldMenuKey.is_toggle_event(event)

	if x_pressed:
		## The console leaves Y unhandled when there is nothing to resume, and the menu opened on top of it; its siblings above already gate.
		if _autogrind_ui_open():
			# Escape (a remote's Back) is also Back for the console's ring, which reads it in _unhandled_input.
			if not (event is InputEventKey and event.keycode == KEY_ESCAPE):
				get_viewport().set_input_as_handled()
			return
		# A field screen that leaves the toggle unhandled must not get the menu opened on top of it (measured: Settings, Party Chat).
		if _field_modal_open():
			get_viewport().set_input_as_handled()
			return
		## The editor's ring backs out on Esc in _unhandled_input; leave the press to it, never the menu behind the editor.
		if current_state == LoopState.EXPLORATION and not _overworld_menu and not _field_editor_open():
			# Same race as the Start→settings guard above: an
			# encounter-transition holds the lock but current_state is
			# still EXPLORATION until _start_battle_async flips it.
			# Opening the overworld menu in that window puts it under
			# the loading battle scene.
			if InputLockManager and InputLockManager.is_locked():
				get_viewport().set_input_as_handled()
				return
			# Tick 78: also block menu open during area-transition fade-IN.
			# _transition_in_progress is true from the moment a transition
			# starts until the fade-out finishes. Without this gate, the
			# player can press Esc mid-fade-in — pausing the OLD scene
			# that's about to be freed by _start_exploration, while the
			# NEW scene runs unpaused behind the menu overlay.
			if _transition_in_progress:
				get_viewport().set_input_as_handled()
				return
			_open_overworld_menu()
			get_viewport().set_input_as_handled()

	# L shoulder / L key = open Party Chat menu (exploration only, opt-in flavor cutscenes)
	# A pad's shoulder counts when it is let go (FieldShoulders); a key at once.
	var from_pad := event is InputEventJoypadButton
	if shoulder == FieldShoulders.LEFT or (event.is_action_pressed("party_chat") and not from_pad):
		## The field editor (and its ring, which reads keys in _unhandled_input) is up: never Party Chat over it.
		if current_state == LoopState.EXPLORATION and not _party_chat_menu and not _overworld_menu and not _field_editor_open():
			if InputLockManager and InputLockManager.is_locked():
				get_viewport().set_input_as_handled()
				return
			if _transition_in_progress:
				get_viewport().set_input_as_handled()
				return
			if PartyChatSystem and PartyChatSystem.has_available_chats():
				_open_party_chat_menu()
				get_viewport().set_input_as_handled()

	# H = Auto-Heal (#525): the healers top the party off for the least MP. Field only, never in battle,
	# never over a menu or mid-transition. On a pad it is L + R together (struktured 2026-12-24).
	if shoulder == FieldShoulders.SPENT:
		get_viewport().set_input_as_handled()
	if shoulder == FieldShoulders.BOTH or (InputMap.has_action("field_auto_heal") and event.is_action_pressed("field_auto_heal") and not event.is_echo()):
		if current_state == LoopState.EXPLORATION and not _overworld_menu and not _party_chat_menu and not _field_editor_open() and not _field_modal_open():
			if (InputLockManager and InputLockManager.is_locked()) or _transition_in_progress:
				return
			var heal_result: Dictionary = AutoHeal.run(party)
			AutoHeal.play_feedback(heal_result)
			AutoHeal.announce(self, heal_result)
			get_viewport().set_input_as_handled()

	# R shoulder / C = Ask the companion (exploration only, once he is with the party). A save crystal's warp consumes R first.
	if shoulder == FieldShoulders.RIGHT:
		for crystal in get_tree().get_nodes_in_group("save_points"):
			if crystal is SavePoint and crystal.warp_from_here():
				get_viewport().set_input_as_handled()
				return
	if shoulder == FieldShoulders.RIGHT or (InputMap.has_action(CompanionAskMenu.ACTION) and event.is_action_pressed(CompanionAskMenu.ACTION) and not from_pad):
		if current_state == LoopState.EXPLORATION and not _overworld_menu and not _field_editor_open() and not _field_modal_open():
			if (InputLockManager and InputLockManager.is_locked()) or _transition_in_progress:
				return
			if CompanionAsk.is_available():
				_open_companion_ask()
				get_viewport().set_input_as_handled()


## struktured 2026-08-25: "what about 'panicky mouse' buttons auto popping it up too".
## _unhandled_input receives ONLY events nothing consumed — so a click arriving here IS, by
## definition, a click the game did not answer. That needs no intent heuristic: clicking fast
## through dialogue or the grid editor is HANDLED and never counts, so it cannot false-positive.
const PANIC_CLICK_COUNT: int = 4
const PANIC_CLICK_WINDOW_S: float = 2.0
var _panic_clicks: Array = []


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed:
		return
	if _help_overlay and is_instance_valid(_help_overlay):
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	_panic_clicks.append(now)
	while _panic_clicks.size() > 0 and now - float(_panic_clicks[0]) > PANIC_CLICK_WINDOW_S:
		_panic_clicks.remove_at(0)
	if _panic_clicks.size() >= PANIC_CLICK_COUNT:
		_panic_clicks.clear()
		_toggle_help_overlay()


## F1 from anywhere. Layer 130 is deliberately above every other overlay in this file
## (max was 128) so the reference is readable even when something else has wedged on top.
func _toggle_help_overlay() -> void:
	if _help_overlay and is_instance_valid(_help_overlay):
		_close_help_overlay()
		return
	_help_layer = CanvasLayer.new()
	_help_layer.layer = 130
	add_child(_help_layer)
	# load() not the class_name, matching every other overlay in this file
	var HowToPlayOverlayClass = load("res://src/ui/HowToPlayOverlay.gd")
	_help_overlay = HowToPlayOverlayClass.new()
	_help_layer.add_child(_help_overlay)
	if _help_overlay.has_signal("closed"):
		_help_overlay.closed.connect(_close_help_overlay)


func _close_help_overlay() -> void:
	if _help_overlay and is_instance_valid(_help_overlay):
		_help_overlay.queue_free()
	_help_overlay = null
	if _help_layer and is_instance_valid(_help_layer):
		_help_layer.queue_free()
	_help_layer = null


## True while a finished battle is still showing its results. struktured 2026-08-24 wedged himself
## by opening the autobattle editor over the victory screen: the editor's close path restores the
## COMMAND MENU, which an ended battle no longer has, so there was nothing left to escape to.
func _battle_results_are_showing() -> bool:
	if current_state != LoopState.BATTLE:
		return false
	if current_scene == null or not is_instance_valid(current_scene):
		return false
	if current_scene.get_node_or_null("VictoryResults") != null:
		return true
	return bool(current_scene.get("_battle_ended"))


func _toggle_autobattle_editor() -> void:
	"""Toggle the autobattle grid editor overlay"""
	if _autobattle_editor and is_instance_valid(_autobattle_editor):
		# Save before closing!
		if _autobattle_editor.has_method("save_and_close"):
			_autobattle_editor.save_and_close()
		else:
			_autobattle_editor.queue_free()
		_autobattle_editor = null
		if _autobattle_layer:
			_autobattle_layer.queue_free()
			_autobattle_layer = null
		# Show battle menu again if it was hidden
		_set_battle_menu_visible(true)
		# Resume exploration if we were in exploration mode
		if current_state == LoopState.EXPLORATION and _exploration_scene and _exploration_scene.has_method("resume"):
			_exploration_scene.resume()
		SoundManager.play_ui("autobattle_close")
		print("Autobattle editor closed (saved)")
		return

	## OPEN only — the close branch above returns before this, so an already-open editor can
	## always be dismissed. Gating close as well would replace one trap with another.
	if _battle_results_are_showing():
		if SoundManager:
			SoundManager.play_ui("menu_error")
		return

	# Pause exploration while editor is open (no encounters)
	if current_state == LoopState.EXPLORATION and _exploration_scene and _exploration_scene.has_method("pause"):
		_exploration_scene.pause()

	# Hide the battle menu while editor is open
	_set_battle_menu_visible(false)

	# During battle, open for currently selecting player
	var combatant: Combatant = null
	var char_id = "hero"
	var char_name = "Hero"

	if BattleManager and BattleManager.is_selecting() and BattleManager.current_combatant:
		var current = BattleManager.current_combatant
		if current in BattleManager.player_party:
			combatant = current
			char_id = current.combatant_name.to_lower().replace(" ", "_")
			char_name = current.combatant_name
			_editor_turn_owner = current
			_editor_turn_was_auto = AutobattleSystem.is_autobattle_enabled(char_id)
	elif party.size() > 0:
		combatant = party[0]
		char_id = party[0].combatant_name.to_lower().replace(" ", "_")
		char_name = party[0].combatant_name

	# Create CanvasLayer to isolate from camera zoom
	_autobattle_layer = CanvasLayer.new()
	_autobattle_layer.layer = 50  # Above game, below BattleTransition
	add_child(_autobattle_layer)

	var AutobattleGridEditorClass = load("res://src/ui/autobattle/AutobattleGridEditor.gd")
	_autobattle_editor = AutobattleGridEditorClass.new()
	_autobattle_editor.set_anchors_preset(Control.PRESET_FULL_RECT)
	_autobattle_layer.add_child(_autobattle_editor)
	_autobattle_editor.setup(char_id, char_name, combatant, party)  # Pass party for R to cycle
	_autobattle_editor.closed.connect(_on_autobattle_editor_closed)
	SoundManager.play_ui("autobattle_open")
	# Fire the catalog's authored autobattle intro hint on first open per save.
	if not _autobattle_editor_ever_opened:
		_autobattle_editor_ever_opened = true
		TutorialHints.show(self, "autobattle_intro")
	print("Autobattle editor opened for %s (R to switch character, Start to save & exit)" % char_name)


func _set_battle_menu_visible(visible: bool) -> void:
	"""Show or hide the battle menu in the current scene"""
	# Try the proper method first
	if current_scene and current_scene.has_method("set_command_menu_visible"):
		current_scene.set_command_menu_visible(visible)
	# Fallback to direct property access
	elif current_scene and current_scene.has_method("get"):
		var menu = current_scene.get("active_win98_menu")
		if menu and is_instance_valid(menu):
			menu.visible = visible


func _toggle_all_autobattle() -> void:
	"""Toggle the GLOBAL/STICKY autobattle state for all party members.
	Persists across turns AND across battles AND in the overworld.
	(Per user feedback 2026-05-03: 'Minus button = enable for all players,
	continues for future turns including future battles. Pressing - in
	the overworld should also disable autobattle.')

	Distinct from the per-character menu 'Auto' pick which is one-shot."""
	if party.size() == 0:
		return

	# Check if any are enabled - if so, disable all; otherwise enable all
	var any_enabled = false
	for member in party:
		var char_id = member.combatant_name.to_lower().replace(" ", "_")
		if AutobattleSystem.is_autobattle_enabled(char_id):
			any_enabled = true
			break

	# Toggle all to opposite state
	var new_state = not any_enabled
	for member in party:
		var char_id = member.combatant_name.to_lower().replace(" ", "_")
		AutobattleSystem.set_autobattle_enabled(char_id, new_state)

	# Also clear the queue side-effects so the toggle is INSTANT.
	# Without this, when toggling OFF mid-execution the already-queued
	# autobattle actions kept playing through the current round before
	# the user could regain manual control.
	if not new_state:
		AutobattleSystem.cancel_all_next_turn = false
		# Strip player actions from the queue. Keep enemy actions —
		# clearing them would stall the round.
		if BattleManager and BattleManager.has_method("clear_pending_player_actions"):
			BattleManager.clear_pending_player_actions()
	else:
		# Enabling: if a player is currently in PLAYER_SELECTING, kick off
		# their autobattle decision immediately so they don't sit waiting
		# for manual input. Mirrors the BattleScene._enable_all_autobattle
		# behavior so the AUTO button click feels identical to pressing
		# Minus on the gamepad. (Audit 2026-05-04 consistency fix.)
		if BattleManager and BattleManager.current_state == BattleManager.BattleState.PLAYER_SELECTING:
			if BattleManager.has_method("execute_autobattle_for_current"):
				BattleManager.execute_autobattle_for_current()

	var status = "ON" if new_state else "OFF"
	if new_state:
		SoundManager.play_ui("autobattle_on")
	else:
		SoundManager.play_ui("autobattle_off")
	print("[AUTOBATTLE] All party members: %s (F6/Select to toggle)" % status)
	# Visual feedback Toast — works in overworld AND battle (battle scene
	# also has its own log_message but the Toast is more discoverable).
	# Only show in non-battle states; in battle the existing log_message
	# from _enable_all_autobattle / _cancel_all_autobattle is enough.
	if current_state != LoopState.BATTLE:
		var msg = "Autobattle: %s" % status
		if Toast:
			if new_state:
				Toast.show_success(self, msg)
			else:
				Toast.show_warning(self, msg)
	# Live-refresh the OverworldMenu label if it's open. Without this, the
	# user could open the menu, hit Minus to toggle, and the menu label
	# would stay stale until reopened. Audit-fix 2026-05-04.
	if _overworld_menu and is_instance_valid(_overworld_menu) \
			and _overworld_menu.has_method("refresh_autobattle_label"):
		_overworld_menu.refresh_autobattle_label()


func _on_autobattle_editor_closed() -> void:
	"""Handle editor close"""
	if _autobattle_editor and is_instance_valid(_autobattle_editor):
		_autobattle_editor.queue_free()
		_autobattle_editor = null
	if _autobattle_layer and is_instance_valid(_autobattle_layer):
		_autobattle_layer.queue_free()
		_autobattle_layer = null
	_set_field_hud_hidden(false)
	# Show battle menu again
	_set_battle_menu_visible(true)
	_run_the_open_turn_the_editor_turned_on()
	# Resume exploration if we were in exploration mode
	if current_state == LoopState.EXPLORATION and _exploration_scene and _exploration_scene.has_method("resume"):
		_exploration_scene.resume()


## Select in the editor can turn the open turn's member to autobattle; F6 runs such a turn at once, so closing does too.
func _run_the_open_turn_the_editor_turned_on() -> void:
	var who: Combatant = _editor_turn_owner
	var was_auto: bool = _editor_turn_was_auto
	_editor_turn_owner = null
	if who == null or not is_instance_valid(who) or was_auto or current_state != LoopState.BATTLE:
		return
	if BattleManager.current_state != BattleManager.BattleState.PLAYER_SELECTING or BattleManager.current_combatant != who:
		return
	if AutobattleSystem.is_autobattle_enabled(who.combatant_name.to_lower().replace(" ", "_")):
		BattleManager.execute_autobattle_for_current()


func _sync_party_to_game_state() -> void:
	"""Sync runtime Combatant party into GameState.player_party for menus + saving.

	Bug fix (2026-04-30): previously this synthesized a 5-field dict
	(name + job_id + equipment IDs only). When SaveSystem serialized
	GameState.player_party, all level/HP/MP/EXP/abilities were lost.
	On load, _create_party() then constructed fresh defaults from scratch,
	silently resetting every saved character to level 1 / starter gear.

	Now uses Combatant.to_dict() (which was also expanded today) so the
	full character state survives save → load cycles. Companion change:
	GameLoop.gd added _restore_party_from_save_data() which reconstructs
	live Combatants from this dict array and is wired into the load paths.
	"""
	# 2026-07-15 playtest: during a spotlight duel `party` is the transient [duelist] — a save fired in that window wrote a 1-member roster (autosave slot poisoned, later crash when the Mage duel found no Mage). Sync from the saved full roster instead; the duelist Combatant is the SAME instance in both arrays (shallow duplicate), so its live HP/EXP still serialize.
	var roster: Array = party
	if _spotlight_duel_active and not _spotlight_saved_party.is_empty():
		roster = _spotlight_saved_party
	GameState.player_party.clear()
	for member in roster:
		if not is_instance_valid(member) or not (member is Combatant):
			continue
		GameState.player_party.append(member.to_dict())
	# Clamp leader index in case party size changed
	if not GameState.player_party.is_empty():
		GameState.party_leader_index = clampi(GameState.party_leader_index, 0, GameState.player_party.size() - 1)
	# Shared equipment pool: shop/chest/battle drops all land in the live
	# GameLoop store, which was never serialized — every earned drop was
	# lost on reload. One-way push; the load path is the only reader.
	GameState.equipment_pool = equipment_pool.duplicate(true)


func _open_overworld_menu() -> void:
	"""Open the overworld/pause menu"""
	if _overworld_menu and is_instance_valid(_overworld_menu):
		return  # Already open
	print("[MENU] Overworld menu opened")  # web-smoke sync point — stage 3 retries Escape until this line lands

	# Sync party data into GameState so leader cycling has job info
	_sync_party_to_game_state()

	# Pause exploration
	if _exploration_scene and _exploration_scene.has_method("pause"):
		_exploration_scene.pause()
	_set_field_hud_hidden(true)
	if _day_clock:
		_day_clock.set_menu_open(true)

	# Create menu in CanvasLayer
	_overworld_menu_layer = CanvasLayer.new()
	_overworld_menu_layer.layer = 50
	add_child(_overworld_menu_layer)

	var OverworldMenuClass = late(OVERWORLD_MENU_PATH)
	_overworld_menu = OverworldMenuClass.new()
	_overworld_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overworld_menu_layer.add_child(_overworld_menu)
	_overworld_menu.setup(party)
	_overworld_menu.closed.connect(_on_overworld_menu_closed)
	_overworld_menu.menu_action.connect(_on_overworld_menu_action)
	_overworld_menu.quit_to_title.connect(_on_quit_to_title)
	if _overworld_menu.has_signal("start_boss_battle"):
		_overworld_menu.start_boss_battle.connect(_on_settings_boss_battle)
	if _overworld_menu.has_signal("teleport_requested"):
		_overworld_menu.teleport_requested.connect(_on_teleport_requested)
	if _overworld_menu.has_signal("party_leader_changed"):
		_overworld_menu.party_leader_changed.connect(_on_party_leader_changed)
	SoundManager.play_ui("menu_open")
	# Snapshot underlying music, swap to the pause-menu theme ("Paused, Somewhere Else").
	# Restore in _on_overworld_menu_closed, guarded against underlying swaps.
	if SoundManager:
		_pre_menu_music_state = SoundManager.capture_music_state()
		SoundManager.play_music("menu")
	print("Overworld menu opened")


func _teardown_overworld_menu_widget() -> void:
	"""Free the OverworldMenu widget + its CanvasLayer WITHOUT resuming exploration. Use this from menu-action handlers that will immediately open a submenu (autobattle editor, autogrind UI, etc.) — else the brief resume-then-repause lets the player move for one frame ("artist saw overworld went live" 2026-07-13). Music restore ALSO happens here (bug 2801: multiple exit paths — teleport / boss battle / quit-to-title / menu action → submenu — all reach teardown but bypassed the closed-signal, so menu music persisted forever)."""
	if _overworld_menu and is_instance_valid(_overworld_menu):
		_overworld_menu.queue_free()
		_overworld_menu = null
	if _overworld_menu_layer and is_instance_valid(_overworld_menu_layer):
		_overworld_menu_layer.queue_free()
		_overworld_menu_layer = null

	# Music restore from EVERY exit path (bug 2801). Two-stage design after
	# cowir-main msg 2829: if menu music is still playing at teardown, get
	# OFF menu no matter what. Snapshot preferred (msg 2687 guard against
	# underneath swaps), scene-derived key as fallback so "menu" can't
	# persist even when the snapshot was lost. Clear runs unconditionally.
	## A teleport replaces the scene immediately, and _pre_menu_music_state is the bed from where the
	## player WAS — restoring it played the departed world for a beat (his 10-13 log, 3 warps of 3).
	if SoundManager and SoundManager._current_music == "menu" and not _teleport_transition_pending:
		SoundManager.restore_music_state(_pre_menu_music_state)
		if SoundManager._current_music == "menu":
			# Restore no-oped (empty/not-playing snapshot) — bug 2801's second stage still applies.
			var fallback: String = _derive_current_scene_music_key()
			if fallback != "":
				# AREA key, not a track name — play_music("village") has no case and warns "Unknown music track", leaving the menu bed to bleed into the overworld (struktured 2026-07-25). play_area_music resolves village/interior_*/overworld properly.
				SoundManager.play_area_music(fallback)
	_pre_menu_music_state = {}
	_teleport_transition_pending = false


func _derive_current_scene_music_key() -> String:
	"""Ask the current exploration scene what music key it wants — the
	fallback for bug 2801 when the pause-menu snapshot was lost. Tries the
	BaseVillage convention first (_get_music_area_id), then the BaseInterior
	convention (_get_music_track), then the OverworldScene hardcoded default.
	Returns "" only if _exploration_scene is null/freed. The menu-close caller
	then leaves the menu bed playing; the two autogrind-stop callers do NOT —
	they fall back to _current_map_id, which play_area_music may not have an
	arm for (it then starts the world's overworld bed)."""
	if _exploration_scene == null or not is_instance_valid(_exploration_scene):
		return ""
	if _exploration_scene.has_method("_get_music_area_id"):
		var key: String = str(_exploration_scene._get_music_area_id())
		if key != "":
			return key
	if _exploration_scene.has_method("_get_music_track"):
		var key: String = str(_exploration_scene._get_music_track())
		if key != "":
			return key
	return "overworld"


func _on_overworld_menu_closed() -> void:
	"""Handle overworld menu close — teardown + resume exploration. Called when user backs out to the field (no submenu follows). Music restore lives inside _teardown_overworld_menu_widget so every exit path catches it, not just this one."""
	_teardown_overworld_menu_widget()
	if _day_clock:
		_day_clock.set_menu_open(false)
	# The menu emits its action THEN closed: an editor it just opened owns the pause, and resuming here let the player walk (and monsters roam) under it.
	if _field_editor_open():
		return

	# Resume exploration
	if _exploration_scene and _exploration_scene.has_method("resume"):
		_exploration_scene.resume()
	_set_field_hud_hidden(false)
	_flush_chat_toasts()


func _field_editor_open() -> bool:
	return (_autobattle_editor != null and is_instance_valid(_autobattle_editor)) or _autogrind_ui_open()


## Field-HUD props on exploration scenes; each is either a CanvasItem or a Node wrapping a _canvas CanvasLayer (minimap/tracker/arrows all sit on layers ABOVE the menu's 50).
const _FIELD_HUD_PROPS := ["_minimap", "_quest_tracker", "_objective_arrow", "_border_indicator", "_threat_meter", "_danger_zone"]


func _set_field_hud_hidden(hidden: bool) -> void:
	# JRPG convention: field HUD must not paint over the pause menu — the quest tracker covered the PARTY header and the objective arrow crossed the Mage row (web-smoke stage-3 find 2026-07-11).
	if not hidden:
		for n in _menu_hidden_hud:
			if n and is_instance_valid(n):
				n.visible = true
		_menu_hidden_hud.clear()
		return
	# Never cleared on a second hide: the menu hides, then an editor it opens hides again, and the first list is the one to restore.
	if _exploration_scene == null or not is_instance_valid(_exploration_scene):
		return
	for prop in _FIELD_HUD_PROPS:
		if not (prop in _exploration_scene):
			continue
		var w = _exploration_scene.get(prop)
		if w == null or (w is Object and not is_instance_valid(w)):
			continue
		var target = null
		if w is CanvasItem or w is CanvasLayer:
			target = w
		elif w is Node and "_canvas" in w and w._canvas is CanvasLayer:
			target = w._canvas
		if target and is_instance_valid(target) and target.visible:
			target.visible = false
			_menu_hidden_hud.append(target)


## Party Chat helpers

func _ensure_party_chat_indicator() -> void:
	"""Show the [L] Party Chat indicator in exploration if any chats are available."""
	if current_state != LoopState.EXPLORATION:
		_remove_party_chat_indicator()
		return
	if not PartyChatSystem:
		return
	# Only mount when needed; the indicator hides itself when empty
	if _party_chat_indicator and is_instance_valid(_party_chat_indicator):
		return
	_party_chat_indicator_layer = CanvasLayer.new()
	_party_chat_indicator_layer.layer = 45
	add_child(_party_chat_indicator_layer)
	var IndicatorScript = load("res://src/ui/PartyChatIndicator.gd")
	_party_chat_indicator = IndicatorScript.new()
	_party_chat_indicator_layer.add_child(_party_chat_indicator)
	## Tick 470: mouse-click opens the menu. Same gates as the L-key path — a transition still reports EXPLORATION and the chip stays up, so an unguarded click opened the menu over the fade and swallowed input.
	if _party_chat_indicator.has_signal("clicked"):
		_party_chat_indicator.clicked.connect(func():
			if current_state == LoopState.EXPLORATION and not _party_chat_menu and not _overworld_menu \
					and not (InputLockManager and InputLockManager.is_locked()) \
					and not _transition_in_progress \
					and PartyChatSystem and PartyChatSystem.has_available_chats():
				_open_party_chat_menu())


func _remove_party_chat_indicator() -> void:
	if _party_chat_indicator and is_instance_valid(_party_chat_indicator):
		_party_chat_indicator.queue_free()
	_party_chat_indicator = null
	if _party_chat_indicator_layer and is_instance_valid(_party_chat_indicator_layer):
		_party_chat_indicator_layer.queue_free()
	_party_chat_indicator_layer = null


func _open_party_chat_menu() -> void:
	if _party_chat_menu and is_instance_valid(_party_chat_menu):
		return
	if _exploration_scene and _exploration_scene.has_method("pause"):
		_exploration_scene.pause()
	_party_chat_menu_layer = CanvasLayer.new()
	_party_chat_menu_layer.layer = 60
	add_child(_party_chat_menu_layer)
	var MenuScript = load("res://src/ui/PartyChatMenu.gd")
	_party_chat_menu = MenuScript.new()
	_party_chat_menu_layer.add_child(_party_chat_menu)
	_party_chat_menu.closed.connect(_on_party_chat_closed)
	SoundManager.play_ui("menu_open")


func _on_party_chat_closed(_played_id: String) -> void:
	if _party_chat_menu and is_instance_valid(_party_chat_menu):
		_party_chat_menu.queue_free()
	_party_chat_menu = null
	if _party_chat_menu_layer and is_instance_valid(_party_chat_menu_layer):
		_party_chat_menu_layer.queue_free()
	_party_chat_menu_layer = null
	if _exploration_scene and _exploration_scene.has_method("resume"):
		_exploration_scene.resume()


var _companion_ask_menu: Control = null
var _companion_ask_layer: CanvasLayer = null
var _companion_barks: CompanionBarks = null


func _open_companion_ask() -> void:
	if _companion_ask_menu and is_instance_valid(_companion_ask_menu):
		return
	if _exploration_scene and _exploration_scene.has_method("pause"):
		_exploration_scene.pause()
	_companion_ask_layer = CanvasLayer.new()
	_companion_ask_layer.layer = 60
	add_child(_companion_ask_layer)
	_companion_ask_menu = CompanionAskMenu.new()
	_companion_ask_menu.context = {"party_jobs": CompanionAsk.jobs_of(party)}
	_companion_ask_layer.add_child(_companion_ask_menu)
	_companion_ask_menu.closed.connect(_on_companion_ask_closed)
	SoundManager.play_ui("menu_open")


func _on_companion_ask_closed() -> void:
	_companion_ask_menu = null
	if _companion_ask_layer and is_instance_valid(_companion_ask_layer):
		_companion_ask_layer.queue_free()
	_companion_ask_layer = null
	if _exploration_scene and _exploration_scene.has_method("resume"):
		_exploration_scene.resume()


## A scout report or idle bark on entering an area, as a toast; silent unless the companion is with the party.
func _companion_bark_on_area(map_id: String) -> void:
	if _companion_barks == null:
		_companion_barks = CompanionBarks.new()
	var line: String = _companion_barks.on_area_entered(map_id)
	if line != "":
		Toast.show(self, line, CompanionBarks.TOAST_COLOR, CompanionBarks.TOAST_HOLD_SEC)


func _on_party_leader_changed(new_index: int) -> void:
	"""Update the overworld player sprite when the party leader changes"""
	if party.is_empty() or new_index >= party.size():
		return
	var leader = party[new_index]
	print("[LEADER] Party leader changed to index %d: %s" % [new_index, leader.combatant_name])
	if _exploration_scene:
		if _exploration_scene.has_method("set_player_appearance"):
			_exploration_scene.set_player_appearance(leader)
		elif _exploration_scene.has_method("set_player_job"):
			var job_id = "fighter"
			if leader.job and leader.job is Dictionary:
				job_id = leader.job.get("id", "fighter")
			_exploration_scene.set_player_job(job_id)


func _on_quit_to_title() -> void:
	"""Handle quit to title from overworld menu settings"""
	print("[GAME] Returning to title screen")
	# Doorstep latch is session-only. Quit must drop it or the next load exits through a door from the run you left.
	_clear_interior_doorstep()
	# Continue from the title begins a new visit. Returning to a save immediately after a loss stays in this visit.
	_held_cave_duel = ""

	# Clean up overworld menu
	if _overworld_menu and is_instance_valid(_overworld_menu):
		_overworld_menu.queue_free()
		_overworld_menu = null
	if _overworld_menu_layer and is_instance_valid(_overworld_menu_layer):
		_overworld_menu_layer.queue_free()
		_overworld_menu_layer = null

	# Clean up exploration scene
	if _exploration_scene and is_instance_valid(_exploration_scene):
		_exploration_scene.queue_free()
		_exploration_scene = null

	# Clear party
	party.clear()

	# Show title screen
	_show_title_screen()


## After the END OF THE ALPHA card: go to the title instead of resuming the cave.
## Does not reset_game_state or touch a slot the player saved in. It writes the auto-save, on the World 2 sidewalk: the arrival's own auto-save is refused while its scene plays, so Continue used to lead back before the portal and through the ending again.
func _return_to_title_after_demo_end() -> void:
	print("[GAME] Demo end card finished — returning to title (auto-saved where the party stands)")
	current_state = LoopState.EXPLORATION  # the scene is over; mid-cutscene the save is refused
	InputLockManager.push_lock("demo_end")  # a browser takes a moment to store it; _show_the_title_after_the_demo's pop_all releases it
	var left := [false]
	var leave := func(_said = null) -> void:
		if not left[0]:
			left[0] = true
			_show_the_title_after_the_demo()
	_sync_party_to_game_state()  # its gate reads GameState.player_party, which a new game that never opened the menu has not filled yet
	if SaveSystem == null or not SaveSystem.auto_save():
		leave.call()
		return
	SaveSystem.save_failed.connect(leave, CONNECT_ONE_SHOT)  # refused or no answer: the title still comes
	SaveSystem.after_saved(SaveSystem.AUTO_SAVE_SLOT, leave)


func _show_the_title_after_the_demo() -> void:
	_story_chain_depth = 0
	_cutscene_cooldown = false
	# Do not flush the deferred Spotlight Unlocked tip into the cave we are leaving.
	_pending_spotlight_unlock_toast = ""
	if _overworld_menu and is_instance_valid(_overworld_menu):
		_overworld_menu.queue_free()
		_overworld_menu = null
	if _overworld_menu_layer and is_instance_valid(_overworld_menu_layer):
		_overworld_menu_layer.queue_free()
		_overworld_menu_layer = null
	if _exploration_scene and is_instance_valid(_exploration_scene):
		_exploration_scene.queue_free()
		_exploration_scene = null
	party.clear()
	InputLockManager.pop_all()
	Engine.time_scale = 1.0
	_show_title_screen()


func _on_settings_boss_battle(boss_id: String) -> void:
	"""Handle boss battle request from settings debug menu"""
	print("[GAME] Debug fight boss: %s" % boss_id)
	if _overworld_menu and is_instance_valid(_overworld_menu):
		_overworld_menu.queue_free()
		_overworld_menu = null
	if _overworld_menu_layer and is_instance_valid(_overworld_menu_layer):
		_overworld_menu_layer.queue_free()
		_overworld_menu_layer = null
	current_state = LoopState.EXPLORATION
	_start_battle_async([boss_id], false)


func _on_overworld_menu_action(action: String, target: Combatant) -> void:
	"""Handle menu action from overworld menu"""
	match action:
		"autobattle":
			# Teardown widget only — do NOT resume exploration. Autobattle editor pauses again immediately; the old close-plus-resume path let the player move for one frame between resume and re-pause.
			if target:
				_teardown_overworld_menu_widget()
				var char_id = target.combatant_name.to_lower().replace(" ", "_")
				_open_autobattle_for_character(char_id, target.combatant_name, target)
			else:
				# No target = no editor will follow — degrade to a plain close, else the player is stranded paused with no UI (menu gone, lock heartbeating forever).
				_on_overworld_menu_closed()
		"autobattle_toggle":
			# Sticky global toggle from overworld menu (mouse path,
			# matches Minus button behavior). Toast feedback comes from
			# _toggle_all_autobattle itself when not in BATTLE state.
			_toggle_all_autobattle()
		"autogrind":
			# Teardown widget only — do NOT resume exploration; autogrind UI pauses again.
			_teardown_overworld_menu_widget()
			_open_autogrind_ui()
		"party_chat":
			# Deferred past the menu's `closed`, which resumes the field; opening pauses it again, as the L key does.
			_open_party_chat_menu.call_deferred()
		"crystal_warp":
			_warp_from_the_menu()


## The menu's lock and pause go with it at the end of the frame; the crystal refuses while either is held.
func _warp_from_the_menu() -> void:
	for i in 2:
		await get_tree().process_frame
	if not is_inside_tree():
		return
	for crystal in get_tree().get_nodes_in_group("save_points"):
		if crystal is SavePoint and crystal.warp_from_here():
			return


func _open_autobattle_for_character(char_id: String, char_name: String, combatant: Combatant) -> void:
	"""Open autobattle editor for a specific character"""
	if _autobattle_editor and is_instance_valid(_autobattle_editor):
		return  # Already open

	# Pause exploration
	if _exploration_scene and _exploration_scene.has_method("pause"):
		_exploration_scene.pause()

	# The minimap, quest tracker and objective arrow sit on layers above 50 and drew over the editor's title and profile row.
	_set_field_hud_hidden(true)
	_autobattle_layer = CanvasLayer.new()
	_autobattle_layer.layer = 50
	add_child(_autobattle_layer)

	var AutobattleGridEditorClass = load("res://src/ui/autobattle/AutobattleGridEditor.gd")
	_autobattle_editor = AutobattleGridEditorClass.new()
	_autobattle_editor.set_anchors_preset(Control.PRESET_FULL_RECT)
	_autobattle_layer.add_child(_autobattle_editor)
	_autobattle_editor.setup(char_id, char_name, combatant, party)
	_autobattle_editor.closed.connect(_on_autobattle_editor_closed)
	SoundManager.play_ui("autobattle_open")
	print("Autobattle editor opened for %s" % char_name)


## Character Creation

func _save_exists() -> bool:
	"""Check if a save file exists (new or legacy format)"""
	# Check for new customization save
	if FileAccess.file_exists(CUSTOMIZATIONS_PATH):
		return true
	# Check for legacy save format
	if FileAccess.file_exists("user://saves/save_00.json"):
		return true
	return false


## Title Screen

func _show_title_screen() -> void:
	"""Show the title screen"""
	current_state = LoopState.TITLE

	# Create title screen in its own layer
	_title_layer = CanvasLayer.new()
	_title_layer.layer = 100
	add_child(_title_layer)

	_title_screen = TitleScreenClass.new()
	_title_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_layer.add_child(_title_screen)

	# Connect signals
	_title_screen.new_game_selected.connect(_on_title_new_game)
	_title_screen.continue_selected.connect(_on_title_continue)
	_title_screen.load_selected.connect(_on_title_load)
	_title_screen.settings_selected.connect(_on_title_settings)

	print("[GAME] Showing title screen")
	_warm_late_paths()


func _close_title_screen() -> void:
	"""Close the title screen"""
	if _title_screen and is_instance_valid(_title_screen):
		_title_screen.queue_free()
		_title_screen = null
	if _title_layer and is_instance_valid(_title_layer):
		_title_layer.queue_free()
		_title_layer = null


## Cutscene system
var _cutscene_director: Node = null

func _on_title_new_game() -> void:
	"""Handle new game selected from title screen"""
	print("[GAME] New Game selected")
	_close_title_screen()
	# Wait for title screen to actually be removed before starting
	await get_tree().process_frame
	await get_tree().process_frame
	# Clear autobattle state for new game — default to manual combat
	AutobattleSystem.autobattle_enabled.clear()
	AutobattleSystem.cancel_all_next_turn = false
	BattleManager.is_autobattle_enabled = false
	# Per-RUN gameplay settings reset (struktured 2026-07-11: "started a new
	# game, battle speed was 16x, encounter rate 50%... prob not the right
	# choice"). System settings (volumes, text, accessibility) persist;
	# run-pacing choices start fresh.
	if GameState:
		GameState.default_battle_speed = BattleSpeed.DEFAULT_BATTLE_SPEED
		GameState.encounter_rate_multiplier = 1.0
	BattleSpeed.index = BattleSpeed.DEFAULT_BATTLE_SPEED_INDEX
	if SaveSystem and SaveSystem.has_method("save_settings"):
		SaveSystem.save_settings()
	## A latched grind meter survives the clean emit: the renderer takes max(stale_grind, 0) and tweens the new game back up.
	if SoundManager and SoundManager.has_method("reset_corruption"):
		SoundManager.reset_corruption()
	# Wipe persistent GameState so a fresh playthrough doesn't inherit
	# story flags / unlocked worlds / meta features from the prior session.
	# Bug fix (2026-04-30): pre-fix, New Game on a save where you'd beaten
	# the game would still show all 6 worlds unlocked and skip the prologue
	# (since cutscene_flag_prologue_complete persisted in story_flags).
	if GameState and GameState.has_method("reset_game_state"):
		GameState.reset_game_state()
	## The Equipment menu reads this live pool. reset_game_state only empties the save bucket, and the next menu sync copies last run's gear back.
	_init_equipment_pool()
	# Skip character creation — use default party (fighter/cleric/rogue/mage)
	_create_party()
	# Quit to Title keeps the last door, the battle-return tile, and the cave floor; exploration would place the new party there.
	_spawn_point = "new_game"
	_player_position = Vector2.ZERO
	_position_floor = 0
	_position_layout = 0
	_pending_facing = -1
	_clear_interior_doorstep()
	_current_cave_floor = 1
	# Repel, the step gap, and a sprung ambush plate live on the EncounterSystem autoload — Quit to Title does not clear them.
	if EncounterSystem and EncounterSystem.has_method("reset_for_new_game"):
		EncounterSystem.reset_for_new_game()
	# Go straight to exploration — prologue triggers on first Theron interaction
	_set_current_map_id("overworld")
	_start_exploration()


## Lazy accessor — CutsceneDirector is GameLoop-owned, NOT an autoload (QuestSystem's cutscene_on_complete flush + both internal lazy-create sites route here).
func get_cutscene_director() -> Node:
	if not _cutscene_director:
		_cutscene_director = late(CUTSCENE_DIRECTOR_PATH).new()
		add_child(_cutscene_director)
	return _cutscene_director


func _play_new_game_cutscenes() -> void:
	"""Play prologue cutscene on new game, then start exploration."""
	get_cutscene_director()
	## A refused prologue stranded a NEW GAME in LoopState.CUTSCENE with nothing left to emit — no scene, no input, no way out.
	if not _cutscene_director.can_play("world1_prologue"):
		push_warning("[GameLoop] world1_prologue was refused — starting exploration rather than waiting for a scene that never began")
		_start_exploration()
		return
	current_state = LoopState.CUTSCENE
	_cutscene_director.cutscene_finished.connect(_on_prologue_finished, CONNECT_ONE_SHOT)
	_cutscene_director.play_cutscene("world1_prologue")


func _on_prologue_finished(_cutscene_id: String) -> void:
	"""After prologue, hand control back in Harmonia; chapter1 waits for the player to walk up to Elder Theron."""
	# This path plays cutscenes DIRECTLY, so it must set the completion flags itself — _play_story_cutscene is the only other place that does, and it isn't involved here (2026-07-25: prologue replayed on every harmonia_village entry forever).
	_mark_story_cutscene_complete("world1_prologue")
	## struktured 2026-11-02: talking to the elder "is done by players consciously". The prologue ends on the notice sending
	## the party to Theron, so chapter1 fires from his talk (the talked_to_theron gate), not chained here.
	current_state = LoopState.EXPLORATION
	_start_exploration()


## Sets a cutscene's completion flag from _CUTSCENE_COMPLETION_FLAGS. Shared by the new-game chain and _play_story_cutscene so a cutscene can never complete without its gate closing.
func _mark_story_cutscene_complete(cutscene_id: String) -> void:
	var completion_flag: String = _CUTSCENE_COMPLETION_FLAGS.get(cutscene_id, "")
	if completion_flag == "":
		push_warning("[GameLoop] '%s' missing from _CUTSCENE_COMPLETION_FLAGS — flag NOT set, it will replay on the next gate check (loop bug)" % cutscene_id)
		return
	_set_cutscene_flag_and_mirror(completion_flag)
	print("[CUTSCENE] %s complete → set flag %s" % [cutscene_id, completion_flag])
	# The prologue lands here, not in _play_story_cutscene, and its lead_job arm writes a lock key — so the PC you led with is controllable when the scene ends rather than at the next load.
	_reconcile_spotlight_locks()


func check_pending_cutscene() -> void:
	# One at a time: pending checks fired while a scene was ALREADY playing double-played it (the completion flag only lands at the end).
	if _cutscene_director and is_instance_valid(_cutscene_director) and "_active" in _cutscene_director and _cutscene_director._active:
		return
	"""Public: called by NPCs after setting story flags to trigger pending cutscenes."""
	var pending = _get_pending_story_cutscene()
	if pending != "":
		# Skiptrotter skip_cutscene: close the gate, but commit items and flags first — the scene will not play again.
		if GameState and "game_constants" in GameState:
			if bool(GameState.game_constants.get("meta_skip_next_cutscene", false)):
				GameState.game_constants["meta_skip_next_cutscene"] = false
				var director := get_cutscene_director()
				if director != null:
					director.commit_unplayed_side_effects(pending)
				var completion_flag: String = _CUTSCENE_COMPLETION_FLAGS.get(pending, "")
				if completion_flag != "":
					_set_cutscene_flag_and_mirror(completion_flag)
					print("[CUTSCENE] %s skipped via Skiptrotter meta-ability — flag %s set" % [pending, completion_flag])
				if pending == "demo_end" and _demo_mode():
					_return_to_title_after_demo_end()
				return
		_play_story_cutscene(pending)


## Demo builds stop at the first moment of World 2. OFF unless --demo is passed or the constant is set, so
## the full game is unaffected — a demo boundary that leaked into normal play would be worse
## than not having one.
func _demo_mode() -> bool:
	if Version.is_demo():
		return true
	if GameState and "game_constants" in GameState:
		return bool(GameState.game_constants.get("demo_mode", false))
	return false


## A demo player back on the World 2 street may return to World 1; any other way on is the end card again.
func _demo_stops_before(target_map: String) -> bool:
	return _demo_mode() and _get_world_for_map(_current_map_id) == 2 and _get_world_for_map(target_map) != 1 \
			and bool(GameState.game_constants.get("cutscene_flag_demo_end_world2_complete", false))


## In World 1, with a beaten Masterite whose fragment has not been found: that player went back to finish, and the demo lets them.
func _w1_aftermath_waits(flags: Dictionary) -> bool:
	if _get_world_for_map(_current_map_id) != 1:
		return false
	for fid in _FRAGMENT_GATES:
		if str(fid).begins_with("world1_") and _defeat_flag_set(str(_FRAGMENT_GATES[fid]["flag"]), flags) \
				and not flags.get("cutscene_flag_%s_complete" % fid, false):
			return true
	return false


## A between-worlds transition waits for its world's epilogue only once that epilogue is WIRED (in the completion map) — nothing writes an unwired scene's flag, and waiting on it would hold the transition forever.
## A defeat flag in whichever namespace its writer used: cutscene_flag_* names live in game_constants; bare names (w1_<arch>_defeated, a MasteriteEncounter story flag) go through GameState's four-namespace reader.
func _defeat_flag_set(flag: String, flags: Dictionary) -> bool:
	if flag.begins_with("cutscene_flag_"):
		return bool(flags.get(flag, false))
	return GameState != null and GameState.is_story_flag_set(flag)


func _epilogue_done_or_unwired(epilogue_id: String, flags: Dictionary) -> bool:
	if not _CUTSCENE_COMPLETION_FLAGS.has(epilogue_id):
		return true
	return bool(flags.get(_CUTSCENE_COMPLETION_FLAGS[epilogue_id], false))


## Village -> the introduction scene written about it. The map id is the trigger: each scene's own
## `trigger` field names a village entry event, and nothing else in the tree dispatches these.
## ⛔ NO OVERWORLD MAY APPEAR HERE, and world2_oak_street_npcs is the scene that proves it. Oak
## Street is a LOCATION inside suburban_overworld with no map of its own, so the overworld was the
## only home to infer — and an overworld is where the world-TRANSITION scenes queue.
## test_world_transition_scenes_wired_regression requires nothing pending on suburban_overworld both
## before and after W2 completes; an intro keyed there reds it twice. Oak Street stays unwired until
## it gets a trigger of its own (an interaction, as the prologue has), which is a separate change.
## Village intro -> completion flag that must be SET before it may play (see the intro loop in _get_pending_story_cutscene).
const _VILLAGE_INTRO_PREREQS := {
	"world1_harmonia_npcs": "cutscene_flag_chapter1_complete",
}

const _VILLAGE_INTROS := {
	"harmonia_village": "world1_harmonia_npcs",
	"eldertree_village": "world1_eldertree_npcs",
	"frosthold_village": "world1_frosthold_npcs",
	"sandrift_village": "world1_sandrift_npcs",
	"grimhollow_village": "world1_grimhollow_npcs",
	"ironhaven_village": "world1_ironhaven_npcs",
	"maple_heights_village": "world2_maple_heights_npcs",
	"brasston_village": "world3_brasston_npcs",
	"rivet_row_village": "world4_rivet_row_npcs",
	"node_prime_village": "world5_node_prime_npcs",
	"vertex_village": "world6_vertex_npcs",
}


## A village intro skips every exchange whose locals (non-party speakers) all already spoke in a finished scene, and retires only once ALL its locals have.
## struktured 2026-10-31 ("trim to strangers"): chapter1 always plays straight after the prologue and meets Theron, Milo and Phil, so Harmonia's intro introduces Marta and the Merchant.
var _scene_speakers_cache: Dictionary = {}
var _party_speaker_names_cache: Array = []


func _intro_has_lost_its_moment(met_count: int, locals_count: int) -> bool:
	return locals_count > 0 and met_count >= locals_count


func _intro_locals(intro: String) -> Array:
	var party: Array = _party_speaker_names()
	var locals: Array = []
	for sp in _scene_speakers(intro):
		if not party.has(sp):
			locals.append(sp)
	return locals


## The intro's locals that already speak in a scene whose completion flag is set.
func _intro_met_locals(intro: String, flags: Dictionary) -> Array:
	var locals: Array = _intro_locals(intro)
	var met: Array = []
	for cid in _CUTSCENE_COMPLETION_FLAGS:
		if str(cid) == intro or not bool(flags.get(_CUTSCENE_COMPLETION_FLAGS[cid], false)):
			continue
		for sp in _scene_speakers(str(cid)):
			if locals.has(sp) and not met.has(sp):
				met.append(sp)
	return met


## Drops each dialogue step whose locals are all in met, with the wait leading into it; party lines ride with their local's exchange.
func _trim_intro_steps(steps: Array, met: Array, party: Array) -> Array:
	var out: Array = []
	for step in steps:
		if step is Dictionary and str((step as Dictionary).get("type", "")) == "dialogue" and _exchange_already_met(step, met, party):
			if not out.is_empty() and out.back() is Dictionary and str((out.back() as Dictionary).get("type", "")) == "wait":
				out.pop_back()
			continue
		out.append(step)
	return out


func _exchange_already_met(step: Dictionary, met: Array, party: Array) -> bool:
	var locals := 0
	for line in step.get("lines", []):
		var sp := str((line as Dictionary).get("speaker", "")) if line is Dictionary else ""
		if sp == "" or party.has(sp):
			continue
		locals += 1
		if not met.has(sp):
			return false
	return locals > 0


## The village intro's data with its already-met exchanges removed, or {} when this is not a village intro or nothing is cut.
func _trimmed_intro_data(cutscene_id: String) -> Dictionary:
	if not _VILLAGE_INTROS.values().has(cutscene_id) or not GameState:
		return {}
	var met: Array = _intro_met_locals(cutscene_id, GameState.game_constants)
	if met.is_empty():
		return {}
	var path := "res://data/cutscenes/%s.json" % cutscene_id
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if not (parsed is Dictionary):
		return {}
	var data: Dictionary = parsed
	var steps: Array = data.get("steps", [])
	var trimmed: Array = _trim_intro_steps(steps, met, _party_speaker_names())
	if trimmed.size() == steps.size():
		return {}
	data["steps"] = trimmed
	print("[CUTSCENE] %s trimmed to strangers: skipping %s (already met)" % [cutscene_id, ", ".join(PackedStringArray(met))])
	return data


func _scene_speakers(cid: String) -> Array:
	if _scene_speakers_cache.has(cid):
		return _scene_speakers_cache[cid]
	var out: Array = []
	var path := "res://data/cutscenes/%s.json" % cid
	if FileAccess.file_exists(path):
		_collect_speakers(JSON.parse_string(FileAccess.get_file_as_string(path)), out)
	_scene_speakers_cache[cid] = out
	return out


func _collect_speakers(node: Variant, out: Array) -> void:
	if node is Dictionary:
		var sp := str((node as Dictionary).get("speaker", ""))
		if sp != "" and not out.has(sp):
			out.append(sp)
		for v in (node as Dictionary).values():
			_collect_speakers(v, out)
	elif node is Array:
		for v in node:
			_collect_speakers(v, out)


## Party members speak in every scene, so they would count as "met" everywhere; jobs.json's display names are theirs.
func _party_speaker_names() -> Array:
	if _party_speaker_names_cache.is_empty():
		var rows: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/jobs.json"))
		if rows is Dictionary:
			for id in (rows as Dictionary):
				var row: Variant = rows[id]
				if row is Dictionary:
					_party_speaker_names_cache.append(str((row as Dictionary).get("name", id)))
	return _party_speaker_names_cache


## The job the party is led by right now, from the live roster: the same read the player's appearance uses.
func _lead_job_now() -> String:
	if party.is_empty():
		return ""
	var leader = party[clampi(int(GameState.party_leader_index), 0, party.size() - 1)]
	if leader == null or not is_instance_valid(leader) or not ("job" in leader):
		return ""
	if leader.job is Dictionary:
		return str(leader.job.get("id", ""))
	return str(leader.job) if leader.job is String else ""


func _get_pending_story_cutscene() -> String:
	"""Check if a story cutscene should play based on flags.
	Returns cutscene ID or empty string."""
	var flags = GameState.game_constants
	# Prologue: first time entering Harmonia Village (triggered by Theron interaction)
	if not flags.get("cutscene_flag_prologue_complete", false):
		if _current_map_id == "harmonia_village":
			return "world1_prologue"
	# The Rat King before the Elder (struktured 2026-11-11): the briefing nobody heard replaces chapter1 on the first return.
	if flags.get("cutscene_flag_rat_king_defeated", false) and not flags.get("cutscene_flag_chapter1_complete", false) \
			and not flags.get("cutscene_flag_world1_briefing_skipped_complete", false):
		if _current_map_id == "harmonia_village":
			return "world1_briefing_skipped"
	# Chapter 1: triggers when player talks to Elder Theron (flag set by NPC interaction)
	if flags.get("talked_to_theron", false) and not flags.get("cutscene_flag_chapter1_complete", false):
		if _current_map_id == "harmonia_village":
			return "world1_chapter1"
	# Bram's shield gift (struktured 2026-07-11): first smith talk, gated
	# after chapter1 so the opening beat always wins the race.
	if flags.get("talked_to_bram_smith", false) and flags.get("cutscene_flag_chapter1_complete", false) \
			and not flags.get("cutscene_flag_world1_bram_shield_complete", false):
		if _current_map_id == "harmonia_village":
			return "world1_bram_shield"
	# Chapter 2: SKIPPED — party road commentary now opt-in
	# Auto-set the flag so chapter 3 can trigger
	# Tick 97: cleric spotlight unlock — fires in Harmonia village after
	# chapter1 cutscene (Mira/Cleric joins the player's controllable
	# roster at the village well). Pre-fix, spotlight cutscenes were
	# referenced by _CUTSCENE_COMPLETION_FLAGS + _reconcile_spotlight_locks
	# but NEVER triggered by any code path — so non-Fighter PCs were
	# permanently locked into autobattle. Gating on chapter1_complete +
	# being in harmonia_village makes the cleric unlock at the natural
	# story moment, matching the design comment at line ~1607.
	# 2026-07-12: previously guarded on `not _chaining_story_cutscene` which blocked chapter1→cleric chain, leaving the player wondering "wait, what now?" after Theron's briefing. Drop the guard so the spotlight fires as chapter1's payoff.
	if flags.get("cutscene_flag_chapter1_complete", false) and not flags.get("cutscene_flag_spotlight_unlocked_cleric", false):
		if _current_map_id == "harmonia_village":
			return "world1_spotlight_cleric_ch1"
	if flags.get("cutscene_flag_chapter1_complete", false) and not flags.get("cutscene_flag_chapter2_complete", false):
		# Tick 220: auto-advance via helper so QuestLog's chapter2 objective also flips.
		_set_cutscene_flag_and_mirror("cutscene_flag_chapter2_complete")
	# Chapter 3: plays when first entering the cave (key story beat)
	if flags.get("cutscene_flag_chapter2_complete", false) and not flags.get("cutscene_flag_chapter3_complete", false):
		if _current_map_id == "whispering_cave":
			return "world1_chapter3"
	# Tick 98: rogue + mage spotlight unlocks — fire IN the Whispering
	# Cave after chapter3 (the party discovers Rogue and Mage need
	# manual control to navigate the dungeon). Rogue first (chapter3
	# discovery beat), Mage next visit (gated on rogue already
	# unlocked so they sequence cleanly across map re-entries instead
	# of stacking on a single trigger). _cutscene_cooldown prevents
	# back-to-back firing on the same entry.
	# 2026-07-15 pacing fix (v3.33.167 playtest, task #23): stacked all
	# three at the entrance regardless of exploration — struktured
	# "I would imagine going up floors of the dungeon first, not just
	# all at the dungeon entrance." Floor gates now spread duels 1→3→5
	# so 2 floors of exploration/battles separate each one. Floor comes
	# from _get_current_cave_floor() (live from the scene when possible;
	# falls back to the battle-synced _current_cave_floor). Fires on
	# floor descent via floor_changed → check_pending_cutscene() wired
	# in _create_cave_scene().
	var _cave_floor: int = _get_current_cave_floor()
	if flags.get("cutscene_flag_chapter3_complete", false) and not flags.get("cutscene_flag_spotlight_unlocked_rogue", false):
		if _current_map_id == "whispering_cave" and _cave_floor >= 1 and _held_cave_duel != "world1_spotlight_rogue_ch3":
			return "world1_spotlight_rogue_ch3"
	if flags.get("cutscene_flag_spotlight_unlocked_rogue", false) and not flags.get("cutscene_flag_spotlight_unlocked_mage", false) and not _chaining_story_cutscene:
		if _current_map_id == "whispering_cave" and _cave_floor >= 3 and _held_cave_duel != "world1_spotlight_mage_ch3":
			return "world1_spotlight_mage_ch3"
	# Fighter spotlight — the antechamber skeleton duel (Spotlight Duels
	# spec msg 1950: skeleton duel is Fighter's; chapter3's prose beat was
	# stripped to a breadcrumb pointing here). Sequenced after mage so the
	# three cave duels space across separate cave entries per cowir-story's
	# pacing directive (rogue → mage → fighter). Fighter is never
	# autobattle_locked (he's the lead), so the _unlocked_ flag here is
	# purely the duel-completion gate, not a control unlock. Pre-fix this
	# cutscene was authored + mapped but NO gate fired it — the exact
	# authored-but-never-wired class the tick-97/98/99 comments describe.
	if flags.get("cutscene_flag_spotlight_unlocked_mage", false) and not flags.get("cutscene_flag_spotlight_unlocked_fighter", false) and not _chaining_story_cutscene:
		if _current_map_id == "whispering_cave" and _cave_floor >= 5 and _held_cave_duel != "world1_spotlight_fighter_ch2":
			return "world1_spotlight_fighter_ch2"
	# Rat king defeat cutscene: plays IN the cave right after victory, before chapter4.
	if flags.get("cutscene_flag_rat_king_defeated", false) and not flags.get("cutscene_flag_world1_rat_king_defeat_complete", false):
		if _current_map_id == "whispering_cave":
			return "world1_rat_king_defeat"
	## #763: Mordaine (unnamed yet) announces the secondary-job unlock right after the Rat King scene,
	## in place of a system popup. Once only (completion flag). Saves already past chapter4 have used the
	## slot for a whole act: _retire_secondary_unlock_beat_for_old_saves closes the flag at load, so the
	## beat is not replayed late on a return to the cave (not a gate on chapter4: that would let another
	## scene cancel this one — test_no_scene_cancels_another_scenes_gate_regression).
	if flags.get("cutscene_flag_world1_rat_king_defeat_complete", false) and not flags.get("cutscene_flag_world1_mordaine_secondary_unlock_complete", false) and not flags.get("cutscene_flag_demo_end_complete", false):
		if _current_map_id == "whispering_cave":
			return "world1_mordaine_secondary_unlock"
	# Chapter 4: plays after rat king boss defeat (key story beat)
	if flags.get("cutscene_flag_rat_king_defeated", false) and not flags.get("cutscene_flag_chapter4_complete", false):
		if _current_map_id == "overworld":
			return "world1_chapter4"
	# Companion join (companion-engine-needs section 2): first dragon cave after the Rat King, or castle floor 1 once all four dragons are down.
	# Below the demo boundary on purpose. Skipped while the authored scene is absent, and for saves the migration ruled out.
	if flags.get("cutscene_flag_world1_rat_king_defeat_complete", false) and not flags.get("cutscene_flag_world1_companion_join_complete", false) \
			and not _chaining_story_cutscene and _companion_join_is_open():
		if _current_map_id in _COMPANION_JOIN_CAVES:
			return "world1_companion_join"
		if _current_map_id == "castle_harmonia" and _cave_floor <= 1 and _all_w1_dragons_defeated():
			return "world1_companion_join"
	# Tick 99: bard spotlight unlock — completes the spotlight series.
	# Original design point was "capital gate" (Scriptura) but
	# village_capital is registered in locations.json without an
	# actual scene route, so the capital isn't reachable in W1. Bard
	# instead unlocks on return to harmonia_village after the rat
	# king is defeated (matching the cleric spotlight cadence at the
	# same village). chapter4_complete is the natural trigger — it's
	# set by world1_chapter4 (post-rat-king cutscene in overworld),
	# so the player heading back to town for re-supply gets Bard's
	# join cutscene next.
	# 2026-07-15 (task #27, struktured ask): staged village-reaction scene on FIRST Harmonia entry post-Rat-King. Above the Bard gate so the reaction beat wins entry 1; Bard follows on the next visit (option B per cowir-story msg 2567 — chapter4's overworld auto-cascade runs in parallel, different map, no race).
	if flags.get("cutscene_flag_rat_king_defeated", false) and not flags.get("cutscene_flag_world1_harmonia_after_cave_complete", false) and not _chaining_story_cutscene:
		if _current_map_id == "harmonia_village":
			return "world1_harmonia_after_cave"
	if flags.get("cutscene_flag_chapter4_complete", false) and not flags.get("cutscene_flag_spotlight_unlocked_bard", false) and not _chaining_story_cutscene:
		if _current_map_id == "harmonia_village":
			return "world1_spotlight_bard_ch7"

	# Mordaine escalation (cowir-story, 2026-07-26 — struktured asked why this arc wasn't in the
	# game). She is SUPERVISING, not stalking: the distance never changes, what escalates is how
	# much the game stops for her — no letterbox/music/dialogue on the road, through to full
	# staging on castle F3. Each beat gates on the PREVIOUS one, so the four cannot play out of
	# order relative to each other — but that alone does NOT bound the floor, and a Skiptrotter
	# dungeon_skip lands on F4 with beats still pending (cowir-cutscenes, 2026-08-26). The
	# `<= 3` is what actually keeps F4 clear for world1_mordaine_intro.
	if flags.get("cutscene_flag_chapter4_complete", false) and not flags.get("cutscene_flag_world1_mordaine_watch_road_complete", false):
		if _current_map_id == "overworld":
			return "world1_mordaine_watch_road"
	if flags.get("cutscene_flag_world1_mordaine_watch_road_complete", false) and not flags.get("cutscene_flag_world1_mordaine_watch_castle_complete", false):
		if _current_map_id == "castle_harmonia" and _cave_floor >= 1 and _cave_floor <= 3:
			return "world1_mordaine_watch_castle"
	if flags.get("cutscene_flag_world1_mordaine_watch_castle_complete", false) and not flags.get("cutscene_flag_world1_mordaine_speaks_complete", false):
		if _current_map_id == "castle_harmonia" and _cave_floor >= 2 and _cave_floor <= 3:
			return "world1_mordaine_speaks"
	# The king speaks before her procedure, which then chains; the Rogue quotes him when she falls. A save past her is past him.
	if flags.get("cutscene_flag_world1_mordaine_speaks_complete", false) and not GameState.is_story_flag_set("king_aldric_met") \
			and not flags.get("cutscene_flag_world1_mordaine_defeated", false):
		if _current_map_id == "castle_harmonia" and _cave_floor == 3:
			return "world1_chapter9"
	if flags.get("cutscene_flag_world1_mordaine_speaks_complete", false) and not flags.get("cutscene_flag_world1_mordaine_procedure_complete", false):
		if _current_map_id == "castle_harmonia" and _cave_floor >= 3 and _cave_floor <= 3:
			return "world1_mordaine_procedure"

	# Chapters 5-9: auto-set flags — party commentary now opt-in via NPCs
	# These cutscenes are still available but won't auto-trigger on map entry
	if flags.get("cutscene_flag_chapter4_complete", false) and not flags.get("cutscene_flag_chapter9_complete", false):
		for skip_flag in ["chapter5_complete", "chapter5_forest_entered", "chapter7_complete", "chapter8_complete", "chapter9_complete"]:
			if not flags.get("cutscene_flag_" + skip_flag, false):
				# Tick 220: route auto-skipped chapter flags through the helper so QuestLog stays consistent.
				_set_cutscene_flag_and_mirror("cutscene_flag_" + skip_flag)

	# Tick 104: W1 Mordaine post-defeat dialogue — plays IN Castle
	# Harmonia on return from final-boss victory. Mirrors the W2-W5
	# defeat-cutscene gates added in ticks 102-103. Pre-fix, the
	# world1_mordaine_defeat cutscene was never played (DragonCave._on_boss_defeated
	# code path is dead). The post-Mordaine moment — the W1 narrative
	# closer — was silently skipped, sending the player straight to
	# W2 prologue with no Mordaine resolution.
	if flags.get("cutscene_flag_world1_mordaine_defeated", false) and not flags.get("cutscene_flag_world1_mordaine_defeat_complete", false):
		if _current_map_id == "castle_harmonia":
			return "world1_mordaine_defeat"

	# W1 Epilogue: the party argues whether a designed victory counts. Authored since launch, never reachable — nothing reads a cutscene's own `trigger` field.
	if flags.get("cutscene_flag_world1_mordaine_defeat_complete", false) and not flags.get("cutscene_flag_world1_epilogue_complete", false):
		if _current_map_id == "castle_harmonia":
			return "world1_epilogue"

	# W1 transition: the party reads the diagram and counts five more worlds. Gated on the epilogue this lane wired in .296, which is what its authored trigger names.
	# It is the step through the portal, so it plays on arrival in World 2, just ahead of the prologue, and never to a save already there.
	if flags.get("cutscene_flag_world1_epilogue_complete", false) and not flags.get("cutscene_flag_world1_transition_complete", false) \
			and not flags.get("cutscene_flag_world2_prologue_complete", false):
		if _current_map_id == "suburban_overworld":
			return "world1_transition"

	# ===== WORLD 2: THE MUNDANE SPRAWL (Suburban) =====
	# W2 Prologue: portal arrival, gear transformation
	if flags.get("cutscene_flag_world1_mordaine_defeated", false) and not flags.get("cutscene_flag_world2_prologue_complete", false):
		if _current_map_id == "suburban_overworld":
			return "world2_prologue"
	## DEMO BOUNDARY (struktured 2026-12-23: "the first moment of World 2"). The arrival plays, then the card, then no later gate:
	## "" short-circuits them all, so a beat added below cannot escape. Only a World 1 Masterite's own aftermath still gets through.
	if _demo_mode() and flags.get("cutscene_flag_world2_prologue_complete", false):
		if not flags.get("cutscene_flag_demo_end_world2_complete", false):  # its own flag: a save that saw the old Rat King card still gets this one
			return "demo_end"
		if not _w1_aftermath_waits(flags):
			return ""
	# W2 Chapter 1: first look at suburb, HOA foreshadow
	if flags.get("cutscene_flag_world2_prologue_complete", false) and not flags.get("cutscene_flag_world2_chapter1_complete", false):
		if _current_map_id == "maple_heights_village":
			return "world2_chapter1"
	# W2 Chapter 2: first suburban combat, mail carrier hints
	if flags.get("cutscene_flag_world2_chapter1_complete", false) and not flags.get("cutscene_flag_world2_chapter2_complete", false):
		if _current_map_id == "suburban_overworld":
			return "world2_chapter2"
	# Tick 102: W2 Warden of Routine defeat cutscene — plays IN the
	# dungeon on return from boss victory. Pre-fix, the world2_warden_defeat
	# cutscene was unreachable because the DragonCave._on_boss_defeated
	# code path is dead (no caller), so tick 95's defeat_cutscene field
	# was a no-op. This gate mirrors the W1 rat_king_defeat pattern:
	# play the defeat cutscene in-place once on return from victory.
	if flags.get("cutscene_flag_warden_suburban_defeated", false) and not flags.get("cutscene_flag_world2_warden_defeat_complete", false):
		if _current_map_id == "suburban_underground":
			return "world2_warden_defeat"
	# W2 Chapter 3: Warden of Routine aftermath
	if flags.get("cutscene_flag_warden_suburban_defeated", false) and not flags.get("cutscene_flag_world2_chapter3_complete", false):
		return "world2_chapter3"
	# W2 Chapter 4 Garage: garage sale encounter, Cleric keeps sweater
	if flags.get("cutscene_flag_world2_chapter3_complete", false) and not flags.get("cutscene_flag_chapter4_garage_complete", false):
		if _current_map_id == "maple_heights_village":
			return "world2_chapter4_garage"
	# W2 Chapter 4: school entry, Arbiter introduction
	if flags.get("cutscene_flag_chapter4_garage_complete", false) and not flags.get("cutscene_flag_arbiter_suburban_intro_complete", false):
		if _current_map_id == "maple_heights_village":
			return "world2_chapter4"
	# The Arbiter is FOUGHT now: MapleHeightsVillage._place_masterites puts a MasteriteEncounter
	# beside the Enrichment Annex, and its victory writes this flag. The tick-101 auto-set that
	# stood here granted the defeat the moment the intro ended, which is why its battle, its
	# intro scene and world2_arbiter_defeat.json were all unreachable.
	# W2 Chapter 5: community center, Coordinator reveal
	if flags.get("cutscene_flag_arbiter_suburban_defeated", false) and not flags.get("cutscene_flag_world2_chapter5_complete", false):
		return "world2_chapter5"
	# The Curator is FOUGHT now, out in the neighbourhood its scenes are set in — same reason.
	# W2 Chapter 7: feral shopping cart (after curator defeat)
	if flags.get("cutscene_flag_curator_suburban_defeated", false) and not flags.get("cutscene_flag_chapter7_infrastructure_complete", false):
		return "world2_chapter7_infrastructure"
	# W2 Chapter 8: Coordinator's memos found
	if flags.get("cutscene_flag_chapter7_infrastructure_complete", false) and not flags.get("cutscene_flag_chapter8_memos_found", false):
		return "world2_chapter8_memos"
	# W2 Chapter 11: incomplete memo + suburb→steampunk transition
	# Gates on all W2 Masterites being defeated (memos found = last Masterite chain)
	if flags.get("cutscene_flag_chapter8_memos_found", false) and not flags.get("cutscene_flag_chapter11_complete", false):
		return "world2_chapter11"
	# Tick 100: auto-set world2_complete when chapter11 finishes — pre-fix,
	# nothing set this flag, so the W3 prologue gate at line ~1092 (which
	# reads cutscene_flag_world2_complete) was never satisfied. Players
	# couldn't progress past W2 even after finishing chapter11.
	if flags.get("cutscene_flag_chapter11_complete", false) and not flags.get("cutscene_flag_world2_complete", false):
		_set_cutscene_flag_and_mirror("cutscene_flag_world2_complete")
	# W2→W3 transition (the party's reflection between worlds; authored trigger world2_epilogue_complete). Orphaned with 0 callers until 2026-09-11.
	if flags.get("cutscene_flag_world2_complete", false) and _epilogue_done_or_unwired("world2_epilogue", flags) and not flags.get("cutscene_flag_world2_transition_complete", false):
		return "world2_transition"

	# ===== WORLD 3: STEAMPUNK =====
	if flags.get("cutscene_flag_world2_complete", false) and not flags.get("cutscene_flag_world3_prologue_complete", false):
		if _current_map_id == "steampunk_overworld":
			return "world3_prologue"
	if flags.get("cutscene_flag_world3_prologue_complete", false) and not flags.get("cutscene_flag_world3_chapter1_complete", false):
		if _current_map_id == "brasston_village":
			return "world3_chapter1"
	# The Standing Order's aftermath: Brasston's street Warden plays its defeat beat IN Brasston on return from the
	# victory, the same in-place pattern as the W2 warden gate. Ahead of chapter3, whose gate names no map.
	if flags.get("cutscene_flag_warden_steampunk_defeated", false) and not flags.get("cutscene_flag_world3_standing_order_defeat_complete", false):
		if _current_map_id == "brasston_village":
			return "world3_standing_order_defeat"
	# The Tolerance Limit's aftermath: its fight unlocks after chapter 2, exactly when chapter 3's map-less gate below
	# would otherwise win, so it must sit above it. In Brasston, on return from the victory, once.
	if flags.get("cutscene_flag_arbiter_steampunk_defeated", false) and not flags.get("cutscene_flag_world3_tolerance_limit_defeat_complete", false):
		if _current_map_id == "brasston_village":
			return "world3_tolerance_limit_defeat"
	# The Requisition's aftermath, the same in-place pattern: its crates are released IN Brasston, ahead of chapter3.
	if flags.get("cutscene_flag_curator_steampunk_defeated", false) and not flags.get("cutscene_flag_world3_requisition_defeat_complete", false):
		if _current_map_id == "brasston_village":
			return "world3_requisition_defeat"
	if flags.get("cutscene_flag_world3_chapter1_complete", false) and not flags.get("cutscene_flag_world3_chapter2_complete", false):
		if _current_map_id == "steampunk_overworld":
			return "world3_chapter2"
	if flags.get("cutscene_flag_world3_chapter2_complete", false) and not flags.get("cutscene_flag_world3_chapter3_complete", false):
		return "world3_chapter3"
	# Tick 102: W3 Tempo of the Shift defeat cutscene — plays IN the
	# Mechanism on return from boss victory. Same pattern as the W2
	# warden defeat gate above.
	if flags.get("cutscene_flag_tempo_steampunk_defeated", false) and not flags.get("cutscene_flag_world3_grand_schedule_defeat_complete", false):
		if _current_map_id == "steampunk_mechanism":
			return "world3_grand_schedule_defeat"
	if flags.get("cutscene_flag_world3_chapter3_complete", false) and not flags.get("cutscene_flag_world3_chapter4_complete", false):
		# Tick 96: was gated on `cutscene_flag_warden_industrial_defeated`
		# (a W4 flag set by AssemblyCore), so W3 chapter4 — the
		# Regulator post-defeat dialogue — only triggered after the
		# player beat W4's dungeon. Now correctly gated on the W3
		# Mechanism's own boss-defeat flag set by SteampunkMechanism.
		if flags.get("cutscene_flag_tempo_steampunk_defeated", false):
			return "world3_chapter4"
	if flags.get("cutscene_flag_world3_chapter4_complete", false) and not flags.get("cutscene_flag_world3_chapter5_complete", false):
		return "world3_chapter5"
	# Tick 100: auto-set world3_complete after chapter5 — same fix pattern
	# as W2. Unblocks the W4 prologue gate which reads world3_complete.
	if flags.get("cutscene_flag_world3_chapter5_complete", false) and not flags.get("cutscene_flag_world3_complete", false):
		_set_cutscene_flag_and_mirror("cutscene_flag_world3_complete")
	# W3→W4 transition (authored trigger world3_to_world4_transition; the Calibrant-revealed beat). Orphaned with 0 callers until 2026-09-11.
	if flags.get("cutscene_flag_world3_complete", false) and _epilogue_done_or_unwired("world3_epilogue", flags) and not flags.get("cutscene_flag_world3_transition_complete", false):
		return "world3_transition"

	# ===== WORLD 4: INDUSTRIAL / DIGITAL =====
	# W4 Warden of the Assembly Line defeat cutscene — plays IN Assembly Core
	# on return from boss victory.
	#
	# 2026-09-11: was `world4_warden_defeat`, which is the FUTURISTIC Warden's
	# aftermath — "ACCESS: GRANTED", green scrolling text, a firewall opening.
	# AssemblyCore's boss is masterite_warden_industrial (Warden of the Assembly
	# Line), so beating it played the aftermath of a boss from the next world.
	# The masterite aftermath scenes are filed one world BELOW the boss they
	# belong to; each one names its true owner in its own `trigger` field and in
	# its closing set_flag, and nothing read either. world3_warden_defeat says
	# `boss_warden_industrial_defeated` twice and is titled "Warden of the
	# Assembly Line — Aftermath" — it is this gate's scene and had no caller.
	if flags.get("cutscene_flag_warden_industrial_defeated", false) and not flags.get("cutscene_flag_world4_warden_defeat_complete", false):
		if _current_map_id == "assembly_core":
			return "world3_warden_defeat"
	if flags.get("cutscene_flag_world3_complete", false) and not flags.get("cutscene_flag_world4_prologue_complete", false):
		if _current_map_id == "industrial_overworld":
			return "world4_prologue"
	if flags.get("cutscene_flag_world4_prologue_complete", false) and not flags.get("cutscene_flag_world4_chapter1_complete", false):
		if _current_map_id == "rivet_row_village":
			return "world4_chapter1"
	if flags.get("cutscene_flag_world4_chapter1_complete", false) and not flags.get("cutscene_flag_world4_chapter2_complete", false):
		if _current_map_id == "industrial_overworld":
			return "world4_chapter2"
	if flags.get("cutscene_flag_world4_chapter2_complete", false) and not flags.get("cutscene_flag_world4_chapter3_complete", false):
		return "world4_chapter3"
	if flags.get("cutscene_flag_world4_chapter3_complete", false) and not flags.get("cutscene_flag_world4_chapter4_complete", false):
		return "world4_chapter4"
	if flags.get("cutscene_flag_world4_chapter4_complete", false) and not flags.get("cutscene_flag_world4_chapter5_complete", false):
		return "world4_chapter5"
	# Tick 100: auto-set world4_complete after chapter5.
	if flags.get("cutscene_flag_world4_chapter5_complete", false) and not flags.get("cutscene_flag_world4_complete", false):
		_set_cutscene_flag_and_mirror("cutscene_flag_world4_complete")

	# W4→W5 transition (authored trigger world4_to_world5_transition). Same shape as W2/W3: the epilogue hatch passes because world4_epilogue is unwired by design.
	if flags.get("cutscene_flag_world4_complete", false) and _epilogue_done_or_unwired("world4_epilogue", flags) and not flags.get("cutscene_flag_world4_transition_complete", false):
		return "world4_transition"

	# ===== WORLD 5: ABSTRACT / NETWORK =====
	# Tick 103: W5 Arbiter of Futuristic defeat cutscene — plays IN
	# Root Process on return from boss victory. Same pattern as W2-W4
	# defeat gates (tick 102).
	# 2026-09-11, same class as the W4 gate above: `world5_arbiter_defeat` is the
	# ABSTRACT Arbiter's aftermath (Arbiter of Function, W6). RootProcess's boss is
	# masterite_arbiter_futuristic. world4_arbiter_defeat is titled "Arbiter of the
	# Benchmark — Aftermath", triggers on boss_arbiter_futuristic_defeated, sets that
	# same flag on its way out, and had no caller.
	if flags.get("cutscene_flag_arbiter_futuristic_defeated", false) and not flags.get("cutscene_flag_world5_arbiter_defeat_complete", false):
		if _current_map_id == "root_process":
			return "world4_arbiter_defeat"
	# Same shape as its three sibling masterite dungeons; NullChamber declared no defeat flag, so this scene could never play.
	if flags.get("cutscene_flag_curator_abstract_defeated", false) and not flags.get("cutscene_flag_world5_curator_defeat_complete", false):
		if _current_map_id == "null_chamber":
			return "world5_curator_defeat"
	# 2026-09-11: both W5 map guards named `abstract_overworld`, which is WORLD 6's
	# overworld (TeleportMenu's "World 6: Abstract", AutogrindSystem.WORLD_REGIONS,
	# and FuturisticOverworld's forward portal all agree). World 5's own overworld is
	# `futuristic_overworld` — the map this same file instantiates as
	# FuturisticOverworldScript and gives its own encounter table.
	# Every sibling gates on its OWN overworld (W2 suburban_, W3 steampunk_,
	# W4 industrial_), and the scenes are authored `world5_portal_entry` /
	# `world5_network_border_entry` on background node_prime — not The Remainder.
	# Effect: a player entering World 5 got no prologue, so chapter1 (gated on
	# prologue_complete) never fired in Node Prime either, and the whole W5 act —
	# plus all of World 6 behind it — waited until they beat the Root Process Arbiter
	# and walked OUT into World 6's domain. Not a deadlock (that portal opens on
	# `cutscene_flag_arbiter_futuristic_defeated`), but the act played inside out.
	# test_story_spine_walk_regression stayed green because its walker assigns every
	# map in MAPS at every step: it proves the chain CONNECTS, not that a beat is
	# gated where the player actually stands.
	if flags.get("cutscene_flag_world4_complete", false) and not flags.get("cutscene_flag_world5_prologue_complete", false):
		if _current_map_id == "futuristic_overworld":
			return "world5_prologue"
	if flags.get("cutscene_flag_world5_prologue_complete", false) and not flags.get("cutscene_flag_world5_chapter1_complete", false):
		if _current_map_id == "node_prime_village":
			return "world5_chapter1"
	if flags.get("cutscene_flag_world5_chapter1_complete", false) and not flags.get("cutscene_flag_world5_chapter2_complete", false):
		if _current_map_id == "futuristic_overworld":
			return "world5_chapter2"
	if flags.get("cutscene_flag_world5_chapter2_complete", false) and not flags.get("cutscene_flag_world5_chapter3_complete", false):
		return "world5_chapter3"
	if flags.get("cutscene_flag_world5_chapter3_complete", false) and not flags.get("cutscene_flag_world5_chapter4_complete", false):
		return "world5_chapter4"
	if flags.get("cutscene_flag_world5_chapter4_complete", false) and not flags.get("cutscene_flag_world5_chapter5_complete", false):
		return "world5_chapter5"
	# Tick 100: auto-set world5_complete after chapter5 — unblocks W6
	# prologue gate.
	if flags.get("cutscene_flag_world5_chapter5_complete", false) and not flags.get("cutscene_flag_world5_complete", false):
		_set_cutscene_flag_and_mirror("cutscene_flag_world5_complete")

	# W5→W6 transition (authored trigger world5_to_world6_transition). Same shape as W2/W3: the epilogue hatch passes because world5_epilogue is unwired by design.
	if flags.get("cutscene_flag_world5_complete", false) and _epilogue_done_or_unwired("world5_epilogue", flags) and not flags.get("cutscene_flag_world5_transition_complete", false):
		return "world5_transition"

	# ===== WORLD 6: THE VERTEX (Final) =====
	if flags.get("cutscene_flag_world5_complete", false) and not flags.get("cutscene_flag_world6_prologue_complete", false):
		if _current_map_id == "vertex_village":
			return "world6_prologue"
	if flags.get("cutscene_flag_world6_prologue_complete", false) and not flags.get("cutscene_flag_world6_chapter1_complete", false):
		if _current_map_id == "vertex_village":
			return "world6_chapter1"
	if flags.get("cutscene_flag_world6_chapter1_complete", false) and not flags.get("cutscene_flag_world6_chapter2_complete", false):
		return "world6_chapter2"
	if flags.get("cutscene_flag_world6_chapter2_complete", false) and not flags.get("cutscene_flag_world6_chapter3_complete", false):
		return "world6_chapter3"
	# W6 endgame closer — chapter3 (The Question) → the Vertex Apex → calibrant defeat (the
	# answer + class offer) → ending (worlds reform). The Calibrant battle used to be ELIDED as
	# narrative because no arena existed, so the game's antagonist was never fought and
	# world6_calibrant_intro (86 authored steps) never played. VertexApex is that arena; the
	# closer now waits on the real defeat flag the boss sets.
	if flags.get("cutscene_flag_world6_chapter3_complete", false) \
			and flags.get("cutscene_flag_world6_calibrant_defeated", false) \
			and not flags.get("cutscene_flag_world6_calibrant_defeat_complete", false):
		if _current_map_id == "vertex_village":
			return "world6_calibrant_defeat"
	if flags.get("cutscene_flag_world6_calibrant_defeat_complete", false) and not flags.get("cutscene_flag_world6_ending_complete", false):
		if _current_map_id == "vertex_village":
			return "world6_ending"

	# ===== MASTERITE FRAGMENT REVEALS — one per masterite (24), 0 callers until 2026-09-11 =====
	# Each keys on the flag its masterite's defeat writes — a DragonCave subclass writes cutscene_flag_<arch>_<theme>_defeated
	# into game_constants, a W1 MasteriteEncounter writes w1_<arch>_defeated into story_flags — and, once that world's
	# aftermath scene is wired, chains behind it. 12 of the 20 wait on dungeons that do not exist yet.
	# The four village Masterites say goodbye before their fragment is found. A save that already holds the fragment is past it.
	if _current_map_id == "sandrift_village" and _defeat_flag_set("w1_warden_defeated", flags) and not flags.get("cutscene_flag_world1_warden_defeat_complete", false) \
			and not flags.get("cutscene_flag_world1_fragment_warden_complete", false):
		return "world1_warden_defeat"
	if _current_map_id == "eldertree_village" and _defeat_flag_set("w1_tempo_defeated", flags) and not flags.get("cutscene_flag_world1_tempo_defeat_complete", false) \
			and not flags.get("cutscene_flag_world1_fragment_tempo_complete", false):
		return "world1_tempo_defeat"
	if _current_map_id == "grimhollow_village" and _defeat_flag_set("w1_arbiter_defeated", flags) and not flags.get("cutscene_flag_world1_arbiter_defeat_complete", false) \
			and not flags.get("cutscene_flag_world1_fragment_arbiter_complete", false):
		return "world1_arbiter_defeat"
	if _current_map_id == "ironhaven_village" and _defeat_flag_set("w1_curator_defeated", flags) and not flags.get("cutscene_flag_world1_curator_defeat_complete", false) \
			and not flags.get("cutscene_flag_world1_fragment_curator_complete", false):
		return "world1_curator_defeat"
	for fid in _FRAGMENT_GATES:
		var g: Dictionary = _FRAGMENT_GATES[fid]
		if _defeat_flag_set(str(g["flag"]), flags) and _epilogue_done_or_unwired(str(g["after"]), flags) \
				and not flags.get("cutscene_flag_%s_complete" % fid, false):
			return fid

	# Scriptura's bookshop, seen by a Rogue lead: she says it herself, once, on the first plaza entry she leads.
	# It replaced a coin-flip stranger who stood on the plaza floor speaking her first-person line (struktured 2026-10-31).
	if not _chaining_story_cutscene and _current_map_id == "scriptura_plaza" \
			and not flags.get("cutscene_flag_world1_scriptura_rogue_door_complete", false) and _lead_job_now() == "rogue":
		return "world1_scriptura_rogue_door"

	# ===== VILLAGE INTRODUCTIONS — last, so a story beat always wins the entry =====
	# Six authored scenes reached no player: nothing dispatched them, so ~90 lines were
	# unreachable (struktured 2026-10-12, "wire all six"). Each fires ONCE, on first entry to the
	# village it is written about, which is what its `trigger` field names. Placed at the end of
	# this function on purpose: every story gate above returns first, so an intro can never
	# pre-empt a chapter beat on the same entry.
	# ...and never as a CHAIN target: a story beat finishing in a village must not hand the entry
	# straight to flavour, which is the same cross-entry pacing rule the spotlight gates use.
	if not _chaining_story_cutscene:
		for vid in _VILLAGE_INTROS:
			var intro: String = str(_VILLAGE_INTROS[vid])
			if _current_map_id == vid and not flags.get("cutscene_flag_%s_complete" % intro, false):
				## A PREREQUISITE (the flag must be SET), not a blocking flag: e.g. Harmonia's intro trims to the strangers
				## chapter1 has not met, so it waits for the elder scene the player starts. Kept in a table so the
				## gate scan does not read a prerequisite as a scene that cancels another scene's gate.
				var prereq: String = str(_VILLAGE_INTRO_PREREQS.get(intro, ""))
				if prereq != "" and not bool(flags.get(prereq, false)):
					continue
				var met: Array = _intro_met_locals(intro, flags)
				var locals_count: int = _intro_locals(intro).size()
				if _intro_has_lost_its_moment(met.size(), locals_count):
					_set_cutscene_flag_and_mirror("cutscene_flag_%s_complete" % intro)
					print("[CUTSCENE] %s retired, not played: all %d of its locals were already met in finished scenes" % [intro, locals_count])
					continue
				return intro

	# ===== GUIDANCE HINTS — disabled (now opt-in via party chat) =====
	# These were auto-triggering too aggressively. Guidance hints are now
	# available via NPC dialogue hints instead of forced cutscenes.
	return ""


## Prevents back-to-back story cutscenes on same map entry
var _cutscene_cooldown: bool = false

## Live-playtest fix 2026-07-11 (intercom 2359): completing a story cutscene can satisfy the NEXT gate on the same entry (chapter3 → rogue spotlight), but the completion path's _start_exploration consumed _cutscene_cooldown and skipped the recheck — the player had to exit/re-enter the cave.
const _STORY_CHAIN_CAP: int = 3
var _story_chain_depth: int = 0
## True only while the post-completion recheck runs; gates authored for cross-entry pacing (cleric/mage/fighter/bard spotlights) refuse to fire as chain targets.
var _chaining_story_cutscene: bool = false


## The Whispering Cave's duel scenes. Each stays pending until the duel is WON, unlike every other gate.
const _CAVE_DUEL_SCENES := ["world1_spotlight_rogue_ch3", "world1_spotlight_mage_ch3", "world1_spotlight_fighter_ch2"]
## The cave duel that waits for the next floor or map (#1250), or "". A pending scene stops the encounter roll and
## replays after every battle, so a lost or skipped duel left a cave with no fights to level up in. Not saved.
var _held_cave_duel: String = ""


## Call when play resumes. Whatever cave duel is still pending then was lost, skipped, refused, or is the next one in line; none of them is about to play.
func _hold_unplayed_cave_duel() -> void:
	var pending: String = _get_pending_story_cutscene()
	if pending in _CAVE_DUEL_SCENES:
		_held_cave_duel = pending
		print("[SPOTLIGHT] '%s' waits for the next floor or cave entry" % pending)


## Pure decision: the cutscene to chain after finished_id, or "" (capped, same-id, or nothing pending).
func _next_chained_story_cutscene(finished_id: String) -> String:
	if _story_chain_depth >= _STORY_CHAIN_CAP:
		return ""
	_chaining_story_cutscene = true
	var next: String = _get_pending_story_cutscene()
	_chaining_story_cutscene = false
	if next == finished_id:
		return ""
	return next

## Maps cutscene_id → GameState flag that marks it complete.
## Without this, _get_pending_story_cutscene returns the same id every
## map-enter forever (talked-to-theron + !chapter1_complete loops).
## (Bug fix 2026-05-20: cutscene completion flags were never being set
## by _play_story_cutscene — only chapter2 auto-set itself inline.)
# Tick 214: defeat flags that _get_pending_story_cutscene actually reads. When a subclass declares defeat_cutscene_flags = ["cutscene_flag_X"] and X isn't here, the flag gets set but no gate fires — silent narrative drop. Update both this set AND the gate when adding a new boss defeat cutscene.
const _KNOWN_DEFEAT_CUTSCENE_FLAGS := {
	"cutscene_flag_arbiter_futuristic_defeated": true,
	"cutscene_flag_curator_abstract_defeated": true,
	"cutscene_flag_world6_calibrant_defeated": true,
	"cutscene_flag_arbiter_suburban_defeated": true,
	"cutscene_flag_curator_suburban_defeated": true,
	"cutscene_flag_rat_king_defeated": true,
	"cutscene_flag_tempo_steampunk_defeated": true,
	"cutscene_flag_warden_industrial_defeated": true,
	"cutscene_flag_warden_suburban_defeated": true,
	"cutscene_flag_world1_mordaine_defeated": true,
}


# Tick 214: is this defeat flag consumed? A scene's own COMPLETION flag counts: the Rat King back-fills chapter3_complete, and the gate chain reads it.
func _is_known_defeat_flag(flag: String) -> bool:
	return _KNOWN_DEFEAT_CUTSCENE_FLAGS.has(flag) or _CUTSCENE_COMPLETION_FLAGS.values().has(flag)


# Tick 220: set a cutscene_flag_X game_constant AND mirror to story_flags as bare 'X'. QuestLog reads story_flags — without the mirror, objective lines stay stale even after the cutscene fires and the game_constants flag is set. Pre-fix this mirror lived only in _play_story_cutscene; direct game_constants writes elsewhere (boss defeats via _apply_pending_boss_defeat, chapter auto-advance gates) silently skipped it. Same bug class as 2026-06-04 Elder Theron.
## What the alternate briefing concedes (cowir-main 24221): everything chapter1, the cave's first entry and the five duels
## would have set, so nothing downstream waits on a scene or a trial that save will never be made to play.
const BRIEFING_SKIPPED_CONCEDES: Array[String] = [
	"cutscene_flag_chapter1_complete", "cutscene_flag_chapter2_complete", "cutscene_flag_chapter3_complete",
	"cutscene_flag_spotlight_unlocked_cleric", "cutscene_flag_spotlight_unlocked_rogue", "cutscene_flag_spotlight_unlocked_mage",
	"cutscene_flag_spotlight_unlocked_fighter", "cutscene_flag_spotlight_unlocked_bard",
]


func _concede_the_briefing() -> void:
	if not GameState:
		return
	GameState.game_constants["talked_to_theron"] = true
	GameState.set_story_flag("talked_to_theron")
	for flag in BRIEFING_SKIPPED_CONCEDES:
		_set_cutscene_flag_and_mirror(flag)


## Theron's optional sparring (main 24221) for a save that skipped the briefing: the trials it conceded, offered from his talk until each is won.
const THERON_SPARRING_OFFER_ID := "world1_theron_sparring_offer"
const THERON_SPARRING_DONE_ID := "world1_theron_sparring_done"
const THERON_TRIAL_JOBS: Array[String] = ["cleric", "rogue", "mage", "fighter", "bard"]


## Which scene Theron's talk plays: the offer while an unwon trial has a living duelist, the farewell once all are won, else none (his ordinary talk).
static func theron_sparring_scene(flags: Dictionary, runnable_jobs: Array) -> String:
	if not bool(flags.get("cutscene_flag_rat_king_fell_before_the_briefing", false)):
		return ""
	var unwon: Array = THERON_TRIAL_JOBS.filter(func(j): return not bool(flags.get("cutscene_flag_theron_trial_won_" + j, false)))
	if unwon.is_empty():
		return "" if bool(flags.get("cutscene_flag_theron_sparring_done", false)) else THERON_SPARRING_DONE_ID
	return THERON_SPARRING_OFFER_ID if unwon.any(func(j): return runnable_jobs.has(j)) else ""


func theron_sparring_scene_now() -> String:
	if not GameState:
		return ""
	return theron_sparring_scene(GameState.game_constants, THERON_TRIAL_JOBS.filter(func(j): return _party_member_with_job(j) != null))


## Plays one of the two sparring scenes. Not _play_story_cutscene: neither is one-shot, and that path refuses a scene when ANY of its five duelists is absent, where only that trial should leave the menu.
func play_theron_sparring(scene_id: String) -> bool:
	get_cutscene_director()
	if scene_id == "" or not _cutscene_director.can_play(scene_id):
		return false
	if GameState:
		for j in THERON_TRIAL_JOBS:
			var key: String = "cutscene_flag_theron_trial_unrunnable_" + j
			if _party_member_with_job(j) == null:
				GameState.game_constants[key] = true
			else:
				GameState.game_constants.erase(key)
	current_state = LoopState.CUTSCENE
	_cutscene_cooldown = true
	_remove_party_chat_indicator()
	_cutscene_director.cutscene_finished.connect(func(_id: String):
		_reconcile_spotlight_locks()
		_resume_exploration_after_cutscene()
		_flush_chat_toasts()
	, CONNECT_ONE_SHOT)
	_cutscene_director.play_cutscene(scene_id)
	return true


func _set_cutscene_flag_and_mirror(flag: String) -> void:
	if not GameState or flag == "":
		return
	GameState.game_constants[flag] = true
	if flag.begins_with("cutscene_flag_"):
		var bare = flag.substr("cutscene_flag_".length())
		GameState.set_story_flag(bare)
	# Every path that closes the join gate (played, chained, Skiptrotter-skipped) lands here, so he joins on all of them.
	if flag == CompanionData.FLAG_JOIN_COMPLETE:
		GameState.join_companion()
		_refresh_companion_follower()


const _COMPANION_JOIN_CAVES: Array[String] = ["fire_dragon_cave", "ice_dragon_cave", "lightning_dragon_cave", "shadow_dragon_cave"]
var _companion_join_scene_ready: int = -1  # -1 unread, 0 absent or placeholder, 1 authored


## False when the migration closed the arc or owes a late join, or when there is no authored scene to play.
func _companion_join_is_open() -> bool:
	if GameState.is_story_flag_set(CompanionData.FLAG_ARC_SKIPPED) or GameState.is_story_flag_set(CompanionData.FLAG_LATE_JOIN_PENDING):
		return false
	if _companion_join_scene_ready < 0:
		_companion_join_scene_ready = 1 if companion_join_scene_is_authored(CompanionData.JOIN_CUTSCENE_PATH) else 0
	return _companion_join_scene_ready == 1


## The join file exists, parses, and is not the engine's placeholder stub.
static func companion_join_scene_is_authored(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed is Dictionary and not (parsed as Dictionary).has(CompanionData.PLACEHOLDER_KEY)


func _all_w1_dragons_defeated() -> bool:
	for cave in _COMPANION_JOIN_CAVES:
		if not GameState.is_story_flag_set(cave.trim_suffix("_cave") + "_defeated"):
			return false
	return true


## Fragment reveal → the masterite defeat flag its dungeon writes, and the aftermath scene it chains behind (required only once that scene is in the completion map). Derived from each scene's authored trigger resolved against monsters.json (tmp/gen_fragment_table.py); the trigger is the authority, not the filename.
const _FRAGMENT_GATES := {
	"world1_fragment_arbiter": {"flag": "w1_arbiter_defeated", "after": "world1_arbiter_defeat"},
	"world1_fragment_curator": {"flag": "w1_curator_defeated", "after": "world1_curator_defeat"},
	"world1_fragment_tempo": {"flag": "w1_tempo_defeated", "after": "world1_tempo_defeat"},
	"world1_fragment_warden": {"flag": "w1_warden_defeated", "after": "world1_warden_defeat"},
	"world2_fragment_arbiter": {"flag": "cutscene_flag_arbiter_suburban_defeated", "after": "world2_arbiter_defeat"},
	"world2_fragment_curator": {"flag": "cutscene_flag_curator_suburban_defeated", "after": "world2_curator_defeat"},
	"world2_fragment_tempo": {"flag": "cutscene_flag_tempo_suburban_defeated", "after": "world2_tempo_defeat"},
	"world2_fragment_warden": {"flag": "cutscene_flag_warden_suburban_defeated", "after": "world2_warden_defeat"},
	# `after` is the aftermath scene whose TRIGGER names the same masterite — the file numbering runs one world behind the theme from industrial up (world3_* = industrial, world4_* = futuristic, world5_* = abstract).
	"world3_fragment_arbiter": {"flag": "cutscene_flag_arbiter_industrial_defeated", "after": "world3_arbiter_defeat"},
	"world3_fragment_curator": {"flag": "cutscene_flag_curator_industrial_defeated", "after": "world3_curator_defeat"},
	# world3_tempo_defeat is in the completion map but no gate returns it (the world3 tempo gate now dispatches the Grand Schedule scenes) — waiting on it would block this reveal forever, so it waits on nothing until that aftermath is dispatched.
	"world3_fragment_tempo": {"flag": "cutscene_flag_tempo_industrial_defeated", "after": ""},
	"world3_fragment_warden": {"flag": "cutscene_flag_warden_industrial_defeated", "after": "world3_warden_defeat"},
	# The W3 steampunk four are named for the boss, like their intros and aftermaths (world3_fragment_<arch> is the industrial set).
	"world3_fragment_standing_order": {"flag": "cutscene_flag_warden_steampunk_defeated", "after": "world3_standing_order_defeat"},
	"world3_fragment_tolerance_limit": {"flag": "cutscene_flag_arbiter_steampunk_defeated", "after": "world3_tolerance_limit_defeat"},
	"world3_fragment_requisition": {"flag": "cutscene_flag_curator_steampunk_defeated", "after": "world3_requisition_defeat"},
	"world3_fragment_grand_schedule": {"flag": "cutscene_flag_tempo_steampunk_defeated", "after": "world3_grand_schedule_defeat"},
	"world5_fragment_arbiter": {"flag": "cutscene_flag_arbiter_futuristic_defeated", "after": "world4_arbiter_defeat"},
	"world5_fragment_curator": {"flag": "cutscene_flag_curator_futuristic_defeated", "after": "world4_curator_defeat"},
	"world5_fragment_tempo": {"flag": "cutscene_flag_tempo_futuristic_defeated", "after": "world4_tempo_defeat"},
	"world5_fragment_warden": {"flag": "cutscene_flag_warden_futuristic_defeated", "after": "world4_warden_defeat"},
	"world6_fragment_arbiter": {"flag": "cutscene_flag_arbiter_abstract_defeated", "after": "world5_arbiter_defeat"},
	"world6_fragment_curator": {"flag": "cutscene_flag_curator_abstract_defeated", "after": "world5_curator_defeat"},
	"world6_fragment_tempo": {"flag": "cutscene_flag_tempo_abstract_defeated", "after": "world5_tempo_defeat"},
	"world6_fragment_warden": {"flag": "cutscene_flag_warden_abstract_defeated", "after": "world5_warden_defeat"},
}

const _CUTSCENE_COMPLETION_FLAGS := {
	## Demo-build end card. Without this entry it re-fires on every gate check (the Elder Theron loop).
	"demo_end":                         "cutscene_flag_demo_end_world2_complete",
	# World 1 (medieval) — flags drop the "world1_" prefix
	"world1_prologue":                  "cutscene_flag_prologue_complete",
	"world1_chapter1":                  "cutscene_flag_chapter1_complete",
	"world1_briefing_skipped":          "cutscene_flag_world1_briefing_skipped_complete",
	"world1_bram_shield":               "cutscene_flag_world1_bram_shield_complete",
	"world1_companion_join":            "cutscene_flag_world1_companion_join_complete",
	"world1_scriptura_rogue_door":      "cutscene_flag_world1_scriptura_rogue_door_complete",
	## Village introductions — without these the gate that fires them never sees a completion flag and loops.
	"world1_harmonia_npcs":             "cutscene_flag_world1_harmonia_npcs_complete",
	"world1_eldertree_npcs":            "cutscene_flag_world1_eldertree_npcs_complete",
	"world1_sandrift_npcs":             "cutscene_flag_world1_sandrift_npcs_complete",
	"world1_frosthold_npcs":            "cutscene_flag_world1_frosthold_npcs_complete",
	"world1_grimhollow_npcs":           "cutscene_flag_world1_grimhollow_npcs_complete",
	"world1_ironhaven_npcs":            "cutscene_flag_world1_ironhaven_npcs_complete",
	"world2_maple_heights_npcs":        "cutscene_flag_world2_maple_heights_npcs_complete",
	"world3_brasston_npcs":             "cutscene_flag_world3_brasston_npcs_complete",
	"world4_rivet_row_npcs":            "cutscene_flag_world4_rivet_row_npcs_complete",
	"world5_node_prime_npcs":           "cutscene_flag_world5_node_prime_npcs_complete",
	"world6_vertex_npcs":               "cutscene_flag_world6_vertex_npcs_complete",
	# Mordaine escalation — a missing entry here does NOT fail loudly, it re-fires the beat on
	# every qualifying entry (the original Elder Theron loop). Four beats, four entries.
	"world1_mordaine_watch_road":       "cutscene_flag_world1_mordaine_watch_road_complete",
	"world1_mordaine_watch_castle":     "cutscene_flag_world1_mordaine_watch_castle_complete",
	"world1_mordaine_speaks":           "cutscene_flag_world1_mordaine_speaks_complete",
	"world1_chapter9":                  "cutscene_flag_king_aldric_met",
	"world1_mordaine_procedure":        "cutscene_flag_world1_mordaine_procedure_complete",
	"world1_chapter3":                  "cutscene_flag_chapter3_complete",
	"world1_chapter4":                  "cutscene_flag_chapter4_complete",
	"world1_rat_king_defeat":           "cutscene_flag_world1_rat_king_defeat_complete",
	"world1_mordaine_secondary_unlock": "cutscene_flag_world1_mordaine_secondary_unlock_complete",
	# 2026-07-15 (task #27): staged village-reaction scene after the Rat King falls
	"world1_harmonia_after_cave":       "cutscene_flag_world1_harmonia_after_cave_complete",
	# Tick 104: W1 Mordaine final post-defeat dialogue
	"world1_mordaine_defeat":           "cutscene_flag_world1_mordaine_defeat_complete",
	"world1_epilogue":                  "cutscene_flag_world1_epilogue_complete",
	# W1 spotlight cutscenes — dual-signal per Spotlight Duels spec (cowir-
	# main msg 1950, 2026-06-30). Cutscene finish now writes the _watched_
	# flag ("player saw the intro/aftermath narration"). The _unlocked_
	# flag ("PC manual control granted") is written separately by
	# _on_battle_ended's spotlight-duel short-circuit (GameLoop:2224) on
	# battle_won — that path also calls _reconcile_spotlight_locks(). The
	# _get_pending_story_cutscene gates below still key off _unlocked_
	# because story-progression should require the duel win, not just
	# watching the beat. Filenames stay as-is (fighter_ch2, bard_ch7
	# vestigial per option B).
	"world1_spotlight_cleric_ch1":      "cutscene_flag_spotlight_watched_cleric",
	"world1_spotlight_fighter_ch2":     "cutscene_flag_spotlight_watched_fighter",
	"world1_spotlight_rogue_ch3":       "cutscene_flag_spotlight_watched_rogue",
	"world1_spotlight_mage_ch3":        "cutscene_flag_spotlight_watched_mage",
	"world1_spotlight_bard_ch7":        "cutscene_flag_spotlight_watched_bard",
	# World 2 (suburban) — irregular naming mirrored from _get_pending
	"world2_prologue":                  "cutscene_flag_world2_prologue_complete",
	"world2_chapter1":                  "cutscene_flag_world2_chapter1_complete",
	"world2_chapter2":                  "cutscene_flag_world2_chapter2_complete",
	"world2_chapter3":                  "cutscene_flag_world2_chapter3_complete",
	"world2_chapter4_garage":           "cutscene_flag_chapter4_garage_complete",
	"world2_chapter4":                  "cutscene_flag_arbiter_suburban_intro_complete",
	"world2_chapter5":                  "cutscene_flag_world2_chapter5_complete",
	"world2_chapter7_infrastructure":   "cutscene_flag_chapter7_infrastructure_complete",
	"world2_chapter8_memos":            "cutscene_flag_chapter8_memos_found",
	"world2_chapter11":                 "cutscene_flag_chapter11_complete",
	"world1_transition":     "cutscene_flag_world1_transition_complete",
	"world4_transition":     "cutscene_flag_world4_transition_complete",
	"world5_transition":     "cutscene_flag_world5_transition_complete",
	"world2_transition":                "cutscene_flag_world2_transition_complete",
	# Tick 102: W2 Warden of Routine post-defeat dialogue
	"world2_warden_defeat":             "cutscene_flag_world2_warden_defeat_complete",
	# World 3 (steampunk)
	"world3_prologue":                  "cutscene_flag_world3_prologue_complete",
	"world3_chapter1":                  "cutscene_flag_world3_chapter1_complete",
	"world3_chapter2":                  "cutscene_flag_world3_chapter2_complete",
	"world3_chapter3":                  "cutscene_flag_world3_chapter3_complete",
	"world3_chapter4":                  "cutscene_flag_world3_chapter4_complete",
	"world3_chapter5":                  "cutscene_flag_world3_chapter5_complete",
	# Tick 102: W3 Tempo of the Shift post-defeat dialogue
	"world3_tempo_defeat":              "cutscene_flag_world3_tempo_defeat_complete",
	"world3_grand_schedule_defeat":     "cutscene_flag_world3_grand_schedule_defeat_complete",
	"world3_standing_order_defeat":     "cutscene_flag_world3_standing_order_defeat_complete",
	"world3_tolerance_limit_defeat":    "cutscene_flag_world3_tolerance_limit_defeat_complete",
	"world3_requisition_defeat":        "cutscene_flag_world3_requisition_defeat_complete",
	"world3_transition":                "cutscene_flag_world3_transition_complete",
	# Masterite fragment reveals (gated by _FRAGMENT_GATES; the loop returns the id, so the static audit does not see these)
	"world1_warden_defeat":            "cutscene_flag_world1_warden_defeat_complete",
	"world1_tempo_defeat":             "cutscene_flag_world1_tempo_defeat_complete",
	"world1_arbiter_defeat":           "cutscene_flag_world1_arbiter_defeat_complete",
	"world1_curator_defeat":           "cutscene_flag_world1_curator_defeat_complete",
	"world1_fragment_arbiter":         "cutscene_flag_world1_fragment_arbiter_complete",
	"world1_fragment_curator":         "cutscene_flag_world1_fragment_curator_complete",
	"world1_fragment_tempo":           "cutscene_flag_world1_fragment_tempo_complete",
	"world1_fragment_warden":          "cutscene_flag_world1_fragment_warden_complete",
	"world2_fragment_arbiter":         "cutscene_flag_world2_fragment_arbiter_complete",
	"world2_fragment_curator":         "cutscene_flag_world2_fragment_curator_complete",
	"world2_fragment_tempo":           "cutscene_flag_world2_fragment_tempo_complete",
	"world2_fragment_warden":          "cutscene_flag_world2_fragment_warden_complete",
	"world3_fragment_arbiter":         "cutscene_flag_world3_fragment_arbiter_complete",
	"world3_fragment_curator":         "cutscene_flag_world3_fragment_curator_complete",
	"world3_fragment_tempo":           "cutscene_flag_world3_fragment_tempo_complete",
	"world3_fragment_warden":          "cutscene_flag_world3_fragment_warden_complete",
	"world3_fragment_standing_order":          "cutscene_flag_world3_fragment_standing_order_complete",
	"world3_fragment_tolerance_limit":         "cutscene_flag_world3_fragment_tolerance_limit_complete",
	"world3_fragment_requisition":             "cutscene_flag_world3_fragment_requisition_complete",
	"world3_fragment_grand_schedule":          "cutscene_flag_world3_fragment_grand_schedule_complete",
	"world5_fragment_arbiter":         "cutscene_flag_world5_fragment_arbiter_complete",
	"world5_fragment_curator":         "cutscene_flag_world5_fragment_curator_complete",
	"world5_fragment_tempo":           "cutscene_flag_world5_fragment_tempo_complete",
	"world5_fragment_warden":          "cutscene_flag_world5_fragment_warden_complete",
	"world6_fragment_arbiter":         "cutscene_flag_world6_fragment_arbiter_complete",
	"world6_fragment_curator":         "cutscene_flag_world6_fragment_curator_complete",
	"world6_fragment_tempo":           "cutscene_flag_world6_fragment_tempo_complete",
	"world6_fragment_warden":          "cutscene_flag_world6_fragment_warden_complete",
	# World 4 (industrial)
	"world4_prologue":                  "cutscene_flag_world4_prologue_complete",
	"world4_chapter1":                  "cutscene_flag_world4_chapter1_complete",
	"world4_chapter2":                  "cutscene_flag_world4_chapter2_complete",
	"world4_chapter3":                  "cutscene_flag_world4_chapter3_complete",
	"world4_chapter4":                  "cutscene_flag_world4_chapter4_complete",
	"world4_chapter5":                  "cutscene_flag_world4_chapter5_complete",
	# W4 Warden of the Assembly Line post-defeat dialogue. Key follows the scene the
	# gate returns (world3_warden_defeat); the FLAG name is deliberately unchanged so
	# a save that already saw the old scene does not replay this one.
	"world3_warden_defeat":             "cutscene_flag_world4_warden_defeat_complete",
	# World 5 (digital/abstract)
	"world5_prologue":                  "cutscene_flag_world5_prologue_complete",
	"world5_chapter1":                  "cutscene_flag_world5_chapter1_complete",
	"world5_chapter2":                  "cutscene_flag_world5_chapter2_complete",
	"world5_chapter3":                  "cutscene_flag_world5_chapter3_complete",
	"world5_chapter4":                  "cutscene_flag_world5_chapter4_complete",
	"world5_chapter5":                  "cutscene_flag_world5_chapter5_complete",
	# W5 Arbiter of the Benchmark post-defeat dialogue — key follows the scene the gate
	# returns (world4_arbiter_defeat); flag name unchanged for the same reason as W4.
	"world4_arbiter_defeat":            "cutscene_flag_world5_arbiter_defeat_complete",
	"world5_curator_defeat":            "cutscene_flag_world5_curator_defeat_complete",
	# World 6 (vertex/final)
	"world6_prologue":                  "cutscene_flag_world6_prologue_complete",
	"world6_chapter1":                  "cutscene_flag_world6_chapter1_complete",
	"world6_chapter2":                  "cutscene_flag_world6_chapter2_complete",
	"world6_chapter3":                  "cutscene_flag_world6_chapter3_complete",
	# Tick 107: W6 endgame closer
	"world6_calibrant_defeat":          "cutscene_flag_world6_calibrant_defeat_complete",
	"world6_ending":                    "cutscene_flag_world6_ending_complete",
}


## Returns false when the director REFUSED — nothing was committed and the gate is still open.
## How long the save after a story scene waits for the party to walk again before it gives up.
const SCENE_END_SAVE_FRAMES := 180


func _play_story_cutscene(cutscene_id: String) -> bool:
	"""Play a story cutscene, then resume exploration."""
	get_cutscene_director()
	## play_cutscene refuses with a bare return, so every line below it used to be committed to a scene that never began: state stuck in CUTSCENE with nothing left to emit, and the one-shot handler surviving to fire on the NEXT scene's finish — marking THIS cutscene complete without it ever playing.
	if not _cutscene_director.can_play(cutscene_id):
		push_warning("[GameLoop] '%s' NOT started — the director refused it; nothing committed, gate left open so it replays on the next check" % cutscene_id)
		return false
	## A duel whose PC left the party (the Jobs menu swaps any starter), or whose only holder is permakilled, narrated up to its battle step and aborted — on every floor change once the abort resumed play. The unlock flag stays unset: it means the duel was won.
	if _cutscene_director.has_method("battle_duelists"):
		for job_id in _cutscene_director.battle_duelists(cutscene_id):
			if _party_member_with_job(str(job_id)) == null:
				push_warning("[GameLoop] '%s' NOT started — no living party member is a %s, so its duel cannot run; gate left open until one is" % [cutscene_id, job_id])
				_hold_unplayed_cave_duel()
				return false
	current_state = LoopState.CUTSCENE
	_cutscene_cooldown = true  # Suppress next check on same map entry
	_remove_party_chat_indicator()
	_cutscene_director.cutscene_finished.connect(func(_id: String):
		# completing an aborted run would lock the spotlight PC forever (flag blocks the replay)
		if _cutscene_director.has_method("last_finished_was_aborted") and _cutscene_director.last_finished_was_aborted():
			push_warning("[GameLoop] '%s' was ABORTED — completion flag skipped; it will replay when runnable" % cutscene_id)
			_story_chain_depth = 0
			_hold_unplayed_cave_duel()  # before the resume: "Return to last save" loads from there
			## The flag stays unset so the gate can replay, but current_state was already CUTSCENE. Returning here left the map up with no button that resumes play.
			_resume_exploration_after_cutscene()
			return
		# Mark this story cutscene complete so it won't replay.
		# (Bug 2026-05-20: chapter1_complete was never set, so Elder
		# Theron's cutscene looped forever and quest log stayed stale.)
		var completion_flag: String = _CUTSCENE_COMPLETION_FLAGS.get(cutscene_id, "")
		# Tick 212: surface missing map entries loudly. Pre-fix a new cutscene id added to _get_pending without a matching map entry silently played → loop forever, no signal in the editor logs. Same class of silent failure as the 2026-05-20 Elder Theron bug.
		if completion_flag == "":
			push_warning("[GameLoop] _play_story_cutscene: '%s' missing from _CUTSCENE_COMPLETION_FLAGS — flag NOT set, cutscene will replay on next gate check (loop bug)" % cutscene_id)
		if completion_flag != "" and GameState:
			# Tick 220: route through the shared helper so the constant + story_flags mirror always travel together (this site WAS the only mirror pre-fix; the other 8 game_constants writes silently skipped it — see ticks 212/214 audit + the 2026-06-04 Elder Theron user report that prompted the original mirror here).
			_set_cutscene_flag_and_mirror(completion_flag)
			print("[CUTSCENE] %s complete → set flag %s" % [cutscene_id, completion_flag])
			if cutscene_id == "world1_briefing_skipped":
				_concede_the_briefing()
			# W1 spotlight completion also unlocks the matching PC's
			# manual control. Reconcile is idempotent so a no-op for
			# non-spotlight cutscenes.
			# The old guard tested for cutscene_flag_spotlight_unlocked_, which no entry in the map carries — they all write _watched_ — so this call had not fired since that rename. Unconditional: any scene can set_flag a lock key mid-scene.
			_reconcile_spotlight_locks()
			# Tick 108: world6_ending is the game's narrative closer.
			# Mark the run as complete + surface a celebratory toast so
			# the player has acknowledgment that they finished, rather
			# than just dropping back into vertex_village wandering.
			# The flag is durable + per-save so NG+ flows / replay UI
			# can branch on it without re-deriving from cutscene state.
			if cutscene_id == "world6_ending":
				GameState.game_constants["game_complete"] = true
				GameState.set_story_flag("game_complete")
				if Toast:
					Toast.show_success(self,
						"Calibration complete — thank you for playing Cowardly Irregular.")
		# Wave D: record cutscene completion in the EventLog so LLM-driven
		# NPC dialogue can reference recently-witnessed story beats. The
		# completion_flag is already in game_constants so LLMContext picks
		# it up — but the EventLog gives the LLM a chronological "what just
		# happened" rather than a sparse boolean flag soup.
		if GameState and "event_log" in GameState and GameState.event_log != null:
			GameState.event_log.record(
				EventLog.TYPE_STORY_FLAG,
				"Cutscene complete: %s" % cutscene_id,
				{"cutscene_id": cutscene_id, "flag": completion_flag}
			)
		# Demo builds: the END OF THE ALPHA card is the last beat. Resume would drop the player
		# back into the cave and fire the deferred Spotlight Unlocked tip (demo 2026-11-30).
		# Return to the title instead; saves and GameState flags stay intact.
		if cutscene_id == "demo_end" and _demo_mode():
			_return_to_title_after_demo_end()
			return
		# Chain a newly-satisfied gate NOW — _start_exploration's own recheck is eaten by the cooldown this play just set (intercom 2359: chapter3 → rogue needed an exit/re-enter).
		var chained: String = _next_chained_story_cutscene(cutscene_id)
		if chained != "":
			_story_chain_depth += 1
			print("[CUTSCENE] chaining '%s' after '%s' (depth %d/%d)" % [chained, cutscene_id, _story_chain_depth, _STORY_CHAIN_CAP])
			if _play_story_cutscene(chained):
				return
			## A refused chain is the END of the chain — this return used to skip the resume below, leaving the player frozen in CUTSCENE with no scene playing.
			push_warning("[GameLoop] chained '%s' was refused — resuming exploration instead of waiting for a scene that never started" % chained)
		_story_chain_depth = 0
		_hold_unplayed_cave_duel()
		_resume_exploration_after_cutscene()
		_flush_chat_toasts()
		_save_once_the_scene_is_over()
	, CONNECT_ONE_SHOT)
	var trimmed: Dictionary = _trimmed_intro_data(cutscene_id)
	if trimmed.is_empty():
		_cutscene_director.play_cutscene(cutscene_id)
	else:
		_cutscene_director.play_cutscene_from_data(cutscene_id, trimmed)
	return true


func _on_title_continue() -> void:
	"""Handle continue selected from title screen"""
	print("[GAME] Continue selected")
	var slot := -1
	if SaveSystem and SaveSystem.has_method("get_most_recent_slot"):
		slot = SaveSystem.get_most_recent_slot()
	await _title_load_slot(slot)


## The picker's path and Continue's path are ONE function on purpose — a chosen slot gets
## the identical load-then-restore-then-toast hardening, never a second copy that drifts.
func _on_title_load(slot: int) -> void:
	print("[GAME] Load Game selected: slot %d" % slot)
	await _title_load_slot(slot)


func _title_load_slot(slot: int) -> void:
	_close_title_screen()
	# Load the save FIRST (writes into GameState), THEN restore the
	# live party from the loaded GameState. Bug fix (2026-04-30): previously
	# we went straight to _create_party() (defaults) and ignored the save.
	var loaded = false
	if SaveSystem and SaveSystem.has_method("load_game"):
		if slot >= 0:
			loaded = SaveSystem.load_game(slot)
	if loaded and _restore_party_from_save_data():
		print("[GAME] Continue: restored party from save")
	else:
		# Silent fallback to default party was a UX trap — the player clicks
		# Continue expecting to resume, gets a brand-new party with no
		# explanation, and assumes their progress is gone. Toast the failure
		# so they at least know what happened before the fresh game begins.
		## "save load failed (slot N)" was all this said while SaveSystem had already diagnosed
		## WHICH failure — could not open, not valid JSON with a line number, or a file whose
		## root is not an object. Same sentence, with the part the player can act on.
		var why: String = "no save found" if slot < 0 \
			else _load_failure_reason(slot) if not loaded \
			else ("save restored but party data was empty (slot %d)" % slot)
		print("[GAME] Continue: %s — creating default party" % why)
		Toast.show_warning(self, "Continue: %s. Starting fresh." % why)
		_create_party()
	if _area_fade_rect:
		_area_fade_rect.modulate.a = 1.0
	await _start_exploration()
	await _area_fade_from_black()


func _open_settings_menu() -> void:
	"""Open settings menu during exploration (Start button)"""
	print("[GAME] Settings menu opened from exploration")
	var SettingsMenuClass = load("res://src/ui/SettingsMenu.gd")
	if SettingsMenuClass:
		var settings_layer = CanvasLayer.new()
		settings_layer.layer = 110
		add_child(settings_layer)
		var settings_menu = SettingsMenuClass.new()
		settings_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
		settings_layer.add_child(settings_menu)
		_field_settings_menu = settings_menu
		if _exploration_scene and _exploration_scene.has_method("pause"):
			_exploration_scene.pause()
		settings_menu.closed.connect(func():
			_field_settings_menu = null
			settings_layer.queue_free()
			if _exploration_scene and _exploration_scene.has_method("resume"):
				_exploration_scene.resume()
		)
		settings_menu.start_boss_battle.connect(_on_settings_boss_battle)
		# Debug teleport from settings menu — same handler as the OverworldMenu
		# teleport, which closes the menu first then transitions.
		if settings_menu.has_signal("teleport_requested"):
			settings_menu.teleport_requested.connect(_on_settings_teleport_requested)


func _on_title_settings() -> void:
	"""Handle settings selected from title screen"""
	print("[GAME] Settings selected from title")
	# Create settings menu overlay
	var SettingsMenuClass = load("res://src/ui/SettingsMenu.gd")
	if SettingsMenuClass:
		var settings_layer = CanvasLayer.new()
		settings_layer.layer = 110  # Above title screen
		add_child(settings_layer)

		var settings_menu = SettingsMenuClass.new()
		settings_menu.from_title = true
		settings_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
		settings_layer.add_child(settings_menu)

		# Connect close signal
		settings_menu.closed.connect(func():
			settings_layer.queue_free()
			# Rebuild title menu in case settings changed (e.g., save deleted)
			if _title_screen and is_instance_valid(_title_screen):
				if _title_screen.has_method("_build_menu"):
					_title_screen._build_menu()
		)
		settings_menu.start_boss_battle.connect(_on_settings_boss_battle)


func _show_character_creation() -> void:
	"""Show the character creation screen"""
	var layer = CanvasLayer.new()
	layer.layer = 100
	add_child(layer)

	_character_creation_screen = CharacterCreationScreenClass.new()
	_character_creation_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_character_creation_screen)

	_character_creation_screen.creation_complete.connect(_on_character_creation_complete.bind(layer))
	_character_creation_screen.creation_skipped.connect(_on_character_creation_skipped.bind(layer))

	print("[GAME] Showing character creation screen")


func _on_character_creation_complete(customizations: Array, layer: CanvasLayer) -> void:
	"""Handle character creation completion"""
	print("[GAME] Character creation complete with %d characters" % customizations.size())

	# Create party from customizations
	_create_party_from_customizations(customizations)

	# Clean up creation screen
	if layer:
		layer.queue_free()
	_character_creation_screen = null

	# Save customizations
	_save_customizations(customizations)

	# Start exploration
	_start_exploration()


func _on_character_creation_skipped(layer: CanvasLayer) -> void:
	"""Handle character creation skip - use defaults"""
	print("[GAME] Character creation skipped, using defaults")

	# Clean up creation screen
	if layer:
		layer.queue_free()
	_character_creation_screen = null

	# Create default party
	_create_party()

	# Start exploration
	_start_exploration()


func _create_party_from_customizations(customizations: Array) -> void:
	"""Create party members based on customizations"""
	party.clear()

	# Base stats for party members
	# Overwritten by JobSystem.assign_job for any customization with a job (all of them today —
	# starting_jobs defaults to two). Kept as the no-job floor, in the same denomination as jobs.json
	# (÷10 again since the 2026-10-31 spectrum curve) so it matches everything it would sit beside.
	var base_stats_list = [
		{"max_hp": 150, "max_mp": 50, "attack": 25, "defense": 15, "magic": 12, "speed": 12},
		{"max_hp": 100, "max_mp": 120, "attack": 10, "defense": 12, "magic": 28, "speed": 14},
		{"max_hp": 90, "max_mp": 40, "attack": 18, "defense": 10, "magic": 8, "speed": 22},
		{"max_hp": 80, "max_mp": 150, "attack": 8, "defense": 8, "magic": 35, "speed": 12}
	]

	for i in range(min(customizations.size(), 4)):
		var custom = customizations[i]
		var base_stats = base_stats_list[i] if i < base_stats_list.size() else base_stats_list[0]

		var member = Combatant.new()
		member.initialize({
			"name": custom.name,
			"max_hp": base_stats["max_hp"],
			"max_mp": base_stats["max_mp"],
			"attack": base_stats["attack"],
			"defense": base_stats["defense"],
			"magic": base_stats["magic"],
			"speed": base_stats["speed"]
		})
		add_child(member)

		# Store customization reference for portraits
		member.customization = custom

		# Apply personality stat bonus
		custom.apply_stat_bonus(member)

		# Assign first job
		if custom.starting_jobs.size() > 0:
			JobSystem.assign_job(member, custom.starting_jobs[0])

		# #763: NO secondary job at new game. The slot stays empty and LOCKED
		# until JobSystem.is_secondary_job_unlocked() (first boss, Rat King).
		# custom.starting_jobs[1] is deliberately ignored here.

		# Add starting items from personality
		var starting_items = custom.get_starting_items()
		for item_id in starting_items:
			member.add_item(item_id, starting_items[item_id])

		# Add phoenix down for all
		member.add_item("phoenix_down", 1)

		party.append(member)
		print("[PARTY] Created %s (%s) - %s personality" % [
			custom.name,
			custom.starting_jobs[0] if custom.starting_jobs.size() > 0 else "none",
			CustomizationScript.get_personality_name(custom.personality)
		])

	# Fresh party starts at FULL — same init-order gap as the default path (personality bonuses + jobs raise max after initialize).
	for m in party:
		m.current_hp = m.max_hp
		m.current_mp = m.max_mp

	# Tick 82: wire leveled_up + ability_learned signals so the new
	# party fires Toast on every level-up and ability unlock. Without
	# this, character-creation players got silent level-ups —
	# discord/inspiring_melody (Bard), shield_bash/slash (Fighter),
	# regenerate/crystal_heal (Cleric), etc. all popped without
	# feedback. _create_party() (the default-party path) already calls
	# this; the character-creation path was the only one missing it.
	_wire_party_level_up_listeners()
	_sync_party_to_game_state()  # same as _create_party: the saves' gate and the shops read the copy, not the live party


## The path lived as five separate string literals across GameLoop and TitleScreen; a staged write
## needs the writer and the reader to agree on it, and a literal cannot be kept in step.
const CUSTOMIZATIONS_PATH := "user://save_data.json"


func _save_customizations(customizations: Array) -> void:
	"""Save character customizations to file"""
	var data = []
	for custom in customizations:
		data.append(custom.to_dict())

	## ⛔ SERIALIZE, STAGE, RENAME — the fleet idiom, not a variant. open(WRITE) TRUNCATES on open
	## (measured: 34 bytes before, 0 after, before store_string), and the stringify ran inside that
	## window. This file is BOTH the global customization store AND the legacy single-save whose
	## existence gates the title screen's Continue button (TitleScreen:446) — a truncated file still
	## passes file_exists, so Continue appears for a file that parses to nothing.
	##
	## The other four instances of this family had a hardened READER and a silent writer. This one
	## had neither, which is the state the other four started from: a reader goes loud after
	## somebody is burned on it, and nobody had been burned here.
	var payload := JSON.stringify({"party_customizations": data})
	if payload == "":
		push_warning("[SAVE] party customizations serialized to nothing — the existing file is left intact.")
		return
	var staged := CUSTOMIZATIONS_PATH + ".new"
	var file = FileAccess.open(staged, FileAccess.WRITE)
	if not file:
		push_warning("[SAVE] could not open '%s' for write (error %d) — customizations NOT saved; the existing file is intact." % [staged, FileAccess.get_open_error()])
		return
	file.store_string(payload)
	## store_string returns NOTHING, so a short write — full disk, quota — is invisible and a
	## rename would carry the partial file into place just as happily as a whole one
	## (cowir-controller/cowir-music). Ask before closing; refuse the rename on non-OK.
	var werr := file.get_error()
	file.close()
	if werr != OK:
		push_warning("[SAVE] '%s' was not fully written (error %d) — refusing to replace the existing customizations." % [staged, werr])
		DirAccess.remove_absolute(staged)
		return
	var err := DirAccess.rename_absolute(staged, CUSTOMIZATIONS_PATH)
	if err != OK:
		push_warning("[SAVE] could not move '%s' into place (error %d) — the previous customizations are intact and this save did NOT land." % [staged, err])
		DirAccess.remove_absolute(staged)
		return
	WebSaveStore.keep(CUSTOMIZATIONS_PATH)
	print("[SAVE] Saved party customizations")


func _load_customizations() -> Array:
	"""Load character customizations from file"""
	## FILE MISSING STAYS SILENT — a first-run player legitimately has no save_data.json, the same
	## call load_settings made at tick 347. Every OTHER path now says so: this reader returned []
	## on all four failures without a word, which is why the truncating writer above went unseen.
	if not FileAccess.file_exists(CUSTOMIZATIONS_PATH):
		return []

	var file = FileAccess.open(CUSTOMIZATIONS_PATH, FileAccess.READ)
	if not file:
		push_warning("[SAVE] '%s' exists but could not be opened (error %d) — party customizations not loaded; characters will come back as defaults." % [CUSTOMIZATIONS_PATH, FileAccess.get_open_error()])
		return []

	var json_string = file.get_as_text()
	file.close()

	var json = JSON.new()
	if json.parse(json_string) != OK:
		## The symptom a truncated write produces. Loud, because "characters silently reverted to
		## defaults" is indistinguishable from a game that never saved them.
		push_warning("[SAVE] '%s' is not valid JSON (%d bytes) — party customizations not loaded. A file truncated by a crash mid-write looks exactly like this." % [CUSTOMIZATIONS_PATH, json_string.length()])
		return []

	var data = json.data
	if not data.has("party_customizations"):
		return []

	var customizations = []
	for custom_data in data["party_customizations"]:
		customizations.append(CustomizationScript.from_dict_with_script(custom_data, CustomizationScript))

	print("[LOAD] Loaded %d character customizations" % customizations.size())
	return customizations


## Rehydrate the live shared equipment pool from the save. Missing/legacy
## saves leave the current pool alone rather than blanking it.
func _restore_equipment_pool_from_game_state() -> void:
	if not GameState or not ("equipment_pool" in GameState):
		return
	var saved: Dictionary = GameState.equipment_pool
	if saved.is_empty():
		return
	for slot_key in equipment_pool.keys():
		var entries: Variant = saved.get(slot_key, null)
		if not (entries is Array):
			continue
		var restored: Array = []
		for entry in entries:
			restored.append(str(entry))
		equipment_pool[slot_key] = restored


## #763: a save made before the Mordaine unlock beat existed, and already past chapter4, has had the
## secondary slot for a whole act; announcing it now would be news to nobody. Close its flag instead.
func _retire_secondary_unlock_beat_for_old_saves() -> void:
	var gc: Dictionary = GameState.game_constants
	if gc.get("cutscene_flag_chapter4_complete", false) and not gc.get("cutscene_flag_world1_mordaine_secondary_unlock_complete", false):
		gc["cutscene_flag_world1_mordaine_secondary_unlock_complete"] = true


func _watch_slot_loads(saves: Node) -> void:
	if saves and not saves.load_completed.is_connected(_on_slot_loaded):
		saves.load_completed.connect(_on_slot_loaded)


## A file load replaces the map. A battle return or Temporal Shield rewind keeps the fight's floor and tile.
func _on_slot_loaded(_slot: int) -> void:
	_current_cave_floor = 1
	_player_position = Vector2.ZERO
	_position_floor = 0
	_position_layout = 0
	_spawn_point = "default"
	_pending_facing = -1
	# current_scene still owns teardown. The story check before it must read the incoming cave's saved floor.
	_exploration_scene = null


func _restore_party_from_save_data() -> bool:
	"""Reconstruct runtime party from GameState.player_party (post-load).

	Returns true if a party was restored, false if no save data available
	(in which case caller should fall back to _create_party() defaults).

	Bug fix (2026-04-30): SaveSystem.load_game wrote into GameState but
	GameLoop.party was never rehydrated — every Continue / Game Over →
	Continue from save effectively reset the party to defaults. This
	function closes the gap. Pairs with the expanded Combatant.to_dict /
	from_dict and the full-state _sync_party_to_game_state.
	"""
	_retire_secondary_unlock_beat_for_old_saves()
	GameState.migrate_companion_for_old_saves()
	# Doorstep latch is not in the save. Drop it on every restore, including a party-less one, so the loaded room exits at the village gate.
	_clear_interior_doorstep()
	## A save with no position keeps its old fallback, even when loaded right after a New Game.
	if _spawn_point == "new_game":
		_spawn_point = "default"
	if not GameState or GameState.player_party.is_empty():
		return false

	_restore_equipment_pool_from_game_state()

	# Tear down any existing live party — we're replacing it.
	for old in party:
		if is_instance_valid(old):
			old.queue_free()
	party.clear()

	for entry in GameState.player_party:
		if not (entry is Dictionary):
			continue
		var c = Combatant.new()
		add_child(c)
		c.from_dict(entry)
		# Reapply job dict + abilities via JobSystem (the dict is data-driven
		# and not safe to serialize verbatim — we keep job_id and rebuild).
		var job_id = entry.get("job_id", "fighter")
		# Legacy saves may have stored the synthetic "job" string instead of "job_id"
		if job_id == "" and entry.has("job") and entry["job"] is String:
			job_id = entry["job"]
		if job_id == "":
			job_id = "fighter"
		# Tick 188: assign_job failure fell silently before — fall back to fighter so character has a valid job.
		if not JobSystem.assign_job(c, job_id):
			push_warning("[GameLoop] _restore_party_from_save_data: assign_job('%s') failed for %s — falling back to 'fighter'" % [job_id, c.combatant_name])
			JobSystem.assign_job(c, "fighter")
		# pre-pare saves (no purchased_abilities key) owned the full kit innately — never repossess
		if not entry.has("purchased_abilities"):
			JobSystem.learn_abilities_for_level(c, 99)
		var sec_id = entry.get("secondary_job_id", "")
		if sec_id != "":
			# Secondary is optional — failure leaves it unset, no fallback.
			if not JobSystem.assign_secondary_job(c, sec_id):
				push_warning("[GameLoop] _restore_party_from_save_data: assign_secondary_job('%s') failed for %s — leaving secondary unset" % [sec_id, c.combatant_name])
		# Re-apply equipment so stat mods attach; tick 189 warns on equip failure (unknown id, removed item). Empty is valid — no fallback.
		var w = entry.get("equipped_weapon", "")
		# assign_job gifts a Bard a piano_scythe into an empty hand. That gift is a join; on load the save already said the hand was empty, and leaving the gift on mints a second scythe beside the one in the bag.
		if w == "":
			c.equipped_weapon = ""
		if w != "" and not EquipmentSystem.equip_weapon(c, w):
			push_warning("[GameLoop] _restore_party_from_save_data: equip_weapon('%s') failed for %s — slot left empty" % [w, c.combatant_name])
		var a = entry.get("equipped_armor", "")
		if a != "" and not EquipmentSystem.equip_armor(c, a):
			push_warning("[GameLoop] _restore_party_from_save_data: equip_armor('%s') failed for %s — slot left empty" % [a, c.combatant_name])
		var acc = entry.get("equipped_accessory", "")
		if acc != "" and not EquipmentSystem.equip_accessory(c, acc):
			push_warning("[GameLoop] _restore_party_from_save_data: equip_accessory('%s') failed for %s — slot left empty" % [acc, c.combatant_name])
		# from_dict already filled equipped_passives; re-equipping tripped idempotency (never applied mods) — validate ids + recalc once (cowir-main live-log 2026-07-04)
		for pid in c.equipped_passives.duplicate():
			if PassiveSystem.get_passive(pid).is_empty():
				c.equipped_passives.erase(pid)
				push_warning("[GameLoop] _restore_party_from_save_data: passive '%s' no longer in passives table — dropped from %s" % [pid, c.combatant_name])
		c.recalculate_stats()
		party.append(c)

	# After equip/passive reapply, restore HP/MP/AP from the saved data
	# (EquipmentSystem may have bumped max_hp via equipment, which clamps
	# current_hp upward in some equip paths). We re-clamp to saved values.
	for i in party.size():
		if i >= GameState.player_party.size():
			break
		var saved = GameState.player_party[i]
		if not (saved is Dictionary):
			continue
		var c: Combatant = party[i]
		if saved.has("current_hp"):
			c.current_hp = clampi(saved["current_hp"], 0, c.max_hp)
			## A save from another stat scale gets its max re-derived by the curve, so keep its HP as a share of max.
			if (saved.has("migrated_from_stat_scale") or saved.has("migrated_from_level")) and int(saved.get("max_hp", 0)) > 0:
				c.current_hp = clampi(roundi(float(saved["current_hp"]) / float(saved["max_hp"]) * c.max_hp), 0, c.max_hp)
		if saved.has("current_mp"):
			c.current_mp = clampi(saved["current_mp"], 0, c.max_mp)
		if saved.has("current_ap"):
			c.current_ap = clampi(saved["current_ap"], Combatant.AP_FLOOR, Combatant.AP_CEILING)
		if saved.has("is_alive"):
			c.is_alive = saved["is_alive"]
		# The lines above write the saved bar back over from_dict. A permakilled corpse stays down even when that bar was full.
		if c.has_status("permakilled"):
			c.is_alive = false
			c.current_hp = 0
	# Spotlight reconcile after load — flags persist in game_constants
	# so a save mid-W1 may carry already-unlocked PCs even though the
	# Combatant.autobattle_locked field is freshly set by from_dict.
	_reconcile_spotlight_locks()
	# tick 55: rewire level-up listeners after a load — the freshly-
	# constructed Combatants don't carry connections from the previous
	# session.
	_wire_party_level_up_listeners()
	# Tick 308: pull the saved map_id out of MapSystem.current_map_id (which
	# SaveSystem._apply_save_data wrote unconditionally) and sync our private
	# _current_map_id so _start_exploration routes to the right scene. Pre-
	# fix Continue/quick_load always landed the player on whatever GameLoop
	# was already showing (typically "overworld") regardless of where the
	# save was taken — symptom looked like "the save didn't remember my
	# location". Skip empty/unknown ids so a corrupt save doesn't strand the
	# player on a no-match scene.
	if MapSystem and "current_map_id" in MapSystem:
		var saved_map_id: String = str(MapSystem.current_map_id)
		if saved_map_id != "" and saved_map_id != _current_map_id:
			_set_current_map_id(saved_map_id)
	# Tick 309: pull the pending player position from SaveSystem (set by
	# _apply_save_data) into _player_position so the post-_start_exploration
	# restore step in Continue / quick_load snaps the player to the saved
	# coords. Pre-fix the saved position was teleported to a stale scene's
	# player that got queue_free()'d during scene swap, and the new scene's
	# player spawned at its default marker — saved position silently lost
	# every Continue from anywhere except the in-overworld autosave path.
	if SaveSystem and "pending_player_position" in SaveSystem:
		var pending: Vector2 = SaveSystem.pending_player_position
		if pending != Vector2.INF:
			_player_position = pending
			_tag_loaded_tile(_current_map_id, GameState.game_constants if GameState else {})
			SaveSystem.pending_player_position = Vector2.INF
	return true


func _create_party() -> void:
	"""Create the persistent party"""
	party.clear()

	# Get default customizations
	var default_customs = CustomizationScript.create_default_party_with_script(CustomizationScript)

	# Create Fighter (primary: Fighter / secondary: Rogue)
	var hero = Combatant.new()
	hero.initialize({
		"name": "Fighter",
		"max_hp": 150,
		"max_mp": 50,
		"attack": 25,
		"defense": 15,
		"magic": 12,
		"speed": 12
	})
	add_child(hero)
	hero.customization = default_customs[0] if default_customs.size() > 0 else null
	JobSystem.assign_job(hero, "fighter")
	# #763: no starting secondary (was "rogue"); slot unlocks after the first boss.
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
	party.append(hero)

	# Spotlight pattern: party_leader_index=0 (hero/Fighter) is the default
	# lead PC and is freely controllable. The other 4 PCs join the party
	# from the prologue (canon-respecting 5-PC roster) but their turns are
	# routed through autobattle until their spotlight cutscene fires (see
	# _CUTSCENE_COMPLETION_FLAGS spotlight_unlocked_<job> entries). The
	# debug flag GameState.debug_all_pcs_unlocked overrides all locks.
	hero.autobattle_locked = false

	# Create Cleric (primary: Cleric / secondary: Bard)
	var mira = Combatant.new()
	mira.initialize({
		"name": "Cleric",
		"max_hp": 100,
		"max_mp": 120,
		"attack": 10,
		"defense": 12,
		"magic": 28,
		"speed": 14
	})
	add_child(mira)
	mira.customization = default_customs[1] if default_customs.size() > 1 else null
	JobSystem.assign_job(mira, "cleric")
	# #763: no starting secondary (was "bard"); slot unlocks after the first boss.
	EquipmentSystem.equip_weapon(mira, "oak_staff")
	EquipmentSystem.equip_armor(mira, "cloth_robe")
	EquipmentSystem.equip_accessory(mira, "magic_ring")
	mira.learn_passive("magic_boost")
	mira.learn_passive("mp_boost")
	PassiveSystem.ensure_equipped(mira, "magic_boost")
	PassiveSystem.ensure_equipped(mira, "mp_boost")
	mira.autobattle_locked = true  # spotlight unlock via world1_spotlight_cleric_ch1
	party.append(mira)

	# Create Rogue (primary: Rogue / secondary: Fighter)
	var rogue = Combatant.new()
	rogue.initialize({
		"name": "Rogue",
		"max_hp": 90,
		"max_mp": 40,
		"attack": 18,
		"defense": 10,
		"magic": 8,
		"speed": 22
	})
	add_child(rogue)
	rogue.customization = default_customs[2] if default_customs.size() > 2 else null
	JobSystem.assign_job(rogue, "rogue")
	# #763: no starting secondary (was "fighter"); slot unlocks after the first boss.
	EquipmentSystem.equip_weapon(rogue, "iron_dagger")
	EquipmentSystem.equip_armor(rogue, "thief_garb")
	EquipmentSystem.equip_accessory(rogue, "speed_boots")
	rogue.learn_passive("critical_strike")
	rogue.learn_passive("speed_boost")
	PassiveSystem.ensure_equipped(rogue, "critical_strike")
	PassiveSystem.ensure_equipped(rogue, "speed_boost")
	rogue.autobattle_locked = true  # spotlight unlock via world1_spotlight_rogue_ch3
	party.append(rogue)

	# Create Mage (primary: Mage / secondary: Cleric)
	var vex = Combatant.new()
	vex.initialize({
		"name": "Mage",
		"max_hp": 80,
		"max_mp": 150,
		"attack": 8,
		"defense": 8,
		"magic": 35,
		"speed": 12
	})
	add_child(vex)
	vex.customization = default_customs[3] if default_customs.size() > 3 else null
	JobSystem.assign_job(vex, "mage")
	# #763: no starting secondary (was "cleric"); slot unlocks after the first boss.
	EquipmentSystem.equip_weapon(vex, "shadow_rod")
	EquipmentSystem.equip_armor(vex, "dark_robe")
	EquipmentSystem.equip_accessory(vex, "mp_amulet")
	vex.learn_passive("magic_boost")
	vex.learn_passive("mp_efficiency")
	PassiveSystem.ensure_equipped(vex, "magic_boost")
	PassiveSystem.ensure_equipped(vex, "mp_efficiency")
	vex.autobattle_locked = true  # spotlight unlock via world1_spotlight_mage_ch3
	party.append(vex)

	# Create Bard (primary: Bard / secondary: Rogue)
	# Internal ID "bard" matches the job_id — story chose class-title as
	# placeholder rather than a fantasy codename, may be revisited later.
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
	bard.customization = default_customs[4] if default_customs.size() > 4 else null
	JobSystem.assign_job(bard, "bard")
	# #763: no starting secondary (was "rogue"); slot unlocks after the first boss.
	EquipmentSystem.equip_weapon(bard, "piano_scythe")
	EquipmentSystem.equip_armor(bard, "cloth_robe")
	EquipmentSystem.equip_accessory(bard, "magic_ring")
	bard.learn_passive("magic_boost")
	bard.learn_passive("mp_boost")
	PassiveSystem.ensure_equipped(bard, "magic_boost")
	PassiveSystem.ensure_equipped(bard, "mp_boost")
	bard.autobattle_locked = true  # spotlight unlock via world1_spotlight_bard_ch7
	party.append(bard)
	# Fresh party starts at FULL: passives/equipment raise max_hp AFTER initialize set current=max, so Fighter spawned visibly damaged at 132/181 (web-smoke shot, 2026-07-11).
	for m in party:
		m.current_hp = m.max_hp
		m.current_mp = m.max_mp
	# Apply any spotlight unlocks already in flags (relevant for NG+ or
	# debug fast-travel — usually a no-op on a fresh game).
	_reconcile_spotlight_locks()
	# tick 55: wire the level-up listener so the rebalance daemon sees
	# the passive progression signal in addition to wipes / boss defeats.
	_wire_party_level_up_listeners()
	_sync_party_to_game_state()  # every save's gate reads GameState.player_party; a new game that never opened the menu was refused as having no party


## tick 55: connect each Combatant's leveled_up signal to the daemon
## bridge. Idempotent — checking is_connected before connecting so
## save/load reuse paths don't double-connect.
## tick 58: also connects ability_learned so level-up unlocks Toast
## the player.
func _wire_party_level_up_listeners() -> void:
	for member in party:
		if not (member is Combatant):
			continue
		if member.has_signal("leveled_up"):
			if not member.leveled_up.is_connected(_on_party_leveled_up):
				member.leveled_up.connect(_on_party_leveled_up.bind(member))
		if member.has_signal("ability_learned"):
			if not member.ability_learned.is_connected(_on_party_ability_learned):
				member.ability_learned.connect(_on_party_ability_learned.bind(member))


## Handler for any party Combatant's leveled_up signal. Records the
## event in EventLog AND (if rebalance is enabled) fires a consider
## trigger so the daemon can react to passive progression — not just
## the high-stakes wipe/defeat signals.
##
## Throttling: the daemon's own min_consideration_interval guards
## against firing on every level when the player chain-levels in a
## grinding session. Recording is unconditional so the audit log has
## the level changes regardless of rebalance opt-in.
## tick 58: Toast on ability unlock so the player sees the reward.
func _on_party_ability_learned(ability_id: String, member: Combatant) -> void:
	if member == null:
		return
	# Tick 128: prefer the JobSystem's canonical display name; fall
	# back to the prettified ability_id (snake_case → Title Case)
	# rather than the raw key. Pre-fix, a Combatant.learn_ability
	# call for an id JobSystem couldn't resolve (debug paths,
	# Scriptweaver custom abilities, save-format drift) surfaced
	# "Mira learned shield_bash!" with the underscore — ugly and
	# clearly an engineer-facing string.
	var ability_name: String = ability_id.replace("_", " ").capitalize()
	if JobSystem and JobSystem.has_method("get_ability"):
		var a: Dictionary = JobSystem.get_ability(ability_id)
		if not a.is_empty() and a.has("name"):
			ability_name = str(a["name"])
	if Toast:
		_queue_learned_toast(member, ability_name)


## One member's learns from the same moment share ONE toast; five rows held the battle's speech band (cowir-main 35861).
func _queue_learned_toast(member: Combatant, ability_name: String) -> void:
	if _learned_burst.is_empty():
		_flush_learned_toasts.call_deferred()
	if not _learned_burst.has(member):
		_learned_burst[member] = []
	(_learned_burst[member] as Array).append(ability_name)


func _flush_learned_toasts() -> void:
	var burst: Dictionary = _learned_burst
	_learned_burst = {}
	for member in burst:
		if is_instance_valid(member):
			Toast.show(self, learned_toast_text(member.combatant_name, burst[member]), Toast.SUCCESS_COLOR)


## "Mage learned A!", "Mage learned A, B and C!", and past three "Mage learned A, B and 5 more!" so a toast stays one line.
static func learned_toast_text(who: String, names: Array) -> String:
	if names.size() <= 1:
		return "%s learned %s!" % [who, str(names[0]) if names.size() == 1 else "something"]
	var shown: int = names.size() - 1 if names.size() <= LEARNED_TOAST_NAMES else LEARNED_TOAST_NAMES - 1
	var head := PackedStringArray()
	for n in names.slice(0, shown):
		head.append(str(n))
	var tail: String = str(names[-1]) if shown == names.size() - 1 else "%d more" % (names.size() - shown)
	return "%s learned %s and %s!" % [who, ", ".join(head), tail]


func _on_party_leveled_up(new_level: int, member: Combatant) -> void:
	if GameState == null:
		return
	# Tick 313: world key now uses current_world (where THIS event happened)
	# instead of worlds_unlocked (progression marker). Pre-fix `world` meant
	# "highest unlocked" not "current location" — the rebalance LLM seeing
	# a level-up event with world=4 thought the level-up happened in W4
	# even when the player was in W2. Both fields surface so the LLM has
	# the full picture; "world" is renamed via the comment, the dict key
	# stays "world" for backward compatibility with existing EventLog rows
	# and tests pinning the key name.
	var ctx: Dictionary = {
		"member": member.combatant_name if member else "?",
		"new_level": new_level,
		"map_id": _current_map_id,
		"world": GameState.current_world,
		"worlds_unlocked": GameState.worlds_unlocked,
	}
	if "event_log" in GameState and GameState.event_log != null:
		GameState.event_log.record(
			EventLog.TYPE_LEVEL_UP,
			"%s reached level %d" % [str(ctx["member"]), new_level],
			ctx)
	# tick 60: Toast the level-up unless we're in battle (the battle's
	# own victory screen already surfaces per-character level info, so
	# a parallel Toast would just be noise — but out-of-battle leveling
	# from debug paths / future event-driven exp sources still wants
	# a visible cue).
	# VICTORY/DEFEAT count as in-battle here — the results screen shows its own level rows, so toasts must stay suppressed through presentation
	var in_battle: bool = BattleManager != null and BattleManager.current_state != BattleManager.BattleState.INACTIVE
	if Toast and not in_battle and member != null:
		Toast.show(self,
			"%s reached job level %d!" % [member.combatant_name, new_level],
			Toast.SUCCESS_COLOR)
	if GameState.llm_rebalance_enabled and GameState.rebalance_daemon != null:
		var fired: bool = GameState.rebalance_daemon.consider(
			RebalanceDaemonScript.TRIGGER_LEVEL_UP, ctx)
		if fired:
			_kick_off_rebalance_fetch.call_deferred(
				GameState.rebalance_daemon.pending.size() - 1)
	# Tick 247 / 254: ratchet "Double Digits" event flag via the
	# centralized helper so a toast fires on first unlock.
	if new_level >= 10 and PartyChatSystem:
		PartyChatSystem.fire_event_flag("event_flag_level_10_reached")


func _reconcile_spotlight_locks() -> void:
	# Walk the party and unlock any PC whose spotlight cutscene flag is
	# set. Idempotent — safe to call on init, post-load, or after any
	# cutscene completes. Debug flag is handled at the lock-check sites
	# (BattleManager turn routing, UI gates) rather than mutating state
	# here so toggling the debug flag at runtime takes effect immediately.
	if not GameState:
		return
	var flags = GameState.game_constants
	var any_flipped: bool = false
	for member in party:
		if member == null or not "autobattle_locked" in member:
			continue
		if not member.job is Dictionary:
			continue
		var job_id: String = member.job.get("id", "")
		if job_id.is_empty():
			continue
		var flag = "cutscene_flag_spotlight_unlocked_" + job_id
		# The prologue's lead_job arm writes spotlight_lead_<job>: the PC you led with is controllable without a duel. It used to write the _unlocked_ key, which the story gates read as "the duel was won" — so the lead's own spotlight duel never fired.
		var lead_flag = "cutscene_flag_spotlight_lead_" + job_id
		if (flags.get(flag, false) or flags.get(lead_flag, false)) and member.autobattle_locked:
			member.autobattle_locked = false
			any_flipped = true
	# Mid-battle locked → unlocked transition fires the spotlight_unlock
	# tutorial hint exactly once per session (TutorialHints handles the
	# session dedupe). Out-of-battle flips are silent — the affordance
	# only matters while a battle is on screen.
	# Duels skip the immediate toast — it rendered under the aftermath cutscene; the deferred per-job toast in _resume_exploration_after_cutscene owns it.
	if any_flipped and not _spotlight_duel_active and BattleManager and BattleManager.current_state != BattleManager.BattleState.INACTIVE:
		var scene = get_tree().current_scene if is_inside_tree() else null
		if scene:
			TutorialHints.show(scene, "spotlight_unlock")


## Boot canary (2026-07-01): try-load a handful of load-bearing scene
## scripts. load() returns null when a script failed to parse — the
## signature of a stale global class cache (new class_name merged
## without --import). On any failure: push_error per script + a
## fullscreen red overlay telling the player exactly how to fix it.
## Canaries chosen as the cascade roots from the real incident
## (OverworldScene + SavePoint) plus the battle scene.
const _BOOT_CANARY_SCRIPTS: Array = [
	"res://src/exploration/OverworldScene.gd",
	"res://src/exploration/SavePoint.gd",
	"res://src/battle/BattleScene.gd",
]


## An exported TV build cannot have a stale class cache, and loading these there would put the battle back in front of the title.
static func boot_canaries(on_demand: bool) -> Array:
	return [] if on_demand else _BOOT_CANARY_SCRIPTS


func _check_boot_canaries() -> void:
	var failed: Array[String] = []
	for path in boot_canaries(OS.has_feature("android")):
		var script: Variant = load(path)
		if script == null:
			failed.append(str(path))
			push_error("[BOOT-CANARY] failed to load %s — stale class cache? Run: ./launch.sh, or XDG_DATA_HOME=$PWD/tmp/xdg godot --headless --import" % path)
	if failed.is_empty():
		return
	var layer := CanvasLayer.new()
	layer.name = "BootCanaryOverlay"
	layer.layer = 128
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.0, 0.0, 0.96)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var label := Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.85))
	label.add_theme_font_size_override("font_size", TextScale.scaled(22))
	## ⛔ THE SECOND LINE IS AN INSTRUCTION A PANICKING DEVELOPER TYPES, so it carries the sandbox.
	## A bare `godot --headless --import` is editor-class: it writes user://, rotating the crash
	## trace it was run to investigate — that is how a real log history was lost on 2026-09-18. The
	## remedy is unaffected, because --import's product lands in the PROJECT's .godot/ cache, not in
	## user://; only the incidental writes move. ./launch.sh stays first and stays bare on purpose —
	## it launches the real game, where the real profile IS the destination.
	label.text = "ASSETS OUT OF DATE\n\n%d core script(s) failed to compile:\n%s\n\nThis usually means new scripts were merged without reimporting.\nFix: close the game and run  ./launch.sh  (it reimports automatically)\nor:  XDG_DATA_HOME=$PWD/tmp/xdg godot --headless --import" % [failed.size(), "\n".join(failed)]
	layer.add_child(label)


## The duelist lookup, shared by start_solo_battle and the story gate so "can this duel run" and "run it" cannot disagree. A permakilled holder is skipped — revive() will not raise them, and fielding the corpse retries a loss forever — so a later living holder of the job still fights.
func _party_member_with_job(job_id: String) -> Combatant:
	for m in party:
		if m == null or not is_instance_valid(m):
			continue
		if not (m.job is Dictionary) or str((m.job as Dictionary).get("id", "")) != job_id:
			continue
		if m.has_method("has_status") and m.has_status("permakilled"):
			continue
		return m
	return null


## Tick 471: enter a solo-duel battle for the Spotlight Duels step
## type. Benches all but the spotlight PC (looked up by job id), fires
## the standard _start_battle_async pipeline, awaits our own
## spotlight_battle_ended signal (emitted from _on_battle_ended's
## short-circuit path), restores the party, and returns "victory" |
## "defeat" so CutsceneDirector._step_battle can drive its retry loop.
## Cutscene stays paused across attempts — _on_battle_ended skips its
## normal exploration-return flow while _spotlight_duel_active is on.
func start_solo_battle(job_id: String, enemy_id: String, _opts: Dictionary = {}) -> String:
	# entering mid-battle frees the live battle's combatants under BattleManager — freed-instance errors every frame
	if BattleManager.current_state != BattleManager.BattleState.INACTIVE:
		push_warning("GameLoop.start_solo_battle: refused — a battle is already active (state %d)" % BattleManager.current_state)
		return "unavailable"
	var spotlight_pc: Combatant = _party_member_with_job(job_id)
	if spotlight_pc == null:
		# "defeat" would retry forever — "unavailable" tells the cutscene to abort
		push_warning("GameLoop.start_solo_battle: no party member with job '%s' who can fight (missing or permakilled) — cutscene battle skipped" % job_id)
		return "unavailable"
	# the spotlight short-circuit skips post-battle healing, so a retry would re-enter at 0 HP. A holder revive() will not raise must not be fielded — "defeat" retries forever.
	_restore_duelist(spotlight_pc)
	if not spotlight_pc.is_alive:
		push_warning("GameLoop.start_solo_battle: '%s' is still down after restore — duel not started" % job_id)
		return "unavailable"
	_spotlight_saved_party = party.duplicate()
	# struktured 2026-12-02: "you shouldn't lose items when spotlight resets". Every retry of a duel re-enters here, so this is the state the failed attempt must hand back.
	var bag_snapshot: Array = snapshot_party_inventories(_spotlight_saved_party)
	var gold_snapshot: int = int(GameState.party_gold) if GameState and "party_gold" in GameState else -1
	party = [spotlight_pc]
	# struktured 2026-07-18: "auto battle should be forced off in spotlight by default" — the duel showcases MANUAL play of that kit; restore the player's setting afterward.
	var duel_char_id: String = spotlight_pc.combatant_name.to_lower().replace(" ", "_")
	_spotlight_saved_autobattle = AutobattleSystem.is_autobattle_enabled(duel_char_id)
	AutobattleSystem.set_autobattle_enabled(duel_char_id, false)
	_pending_spotlight_unlock = job_id
	_spotlight_duel_active = true
	# Progressive death-tiered hint (msg 2472): if prior attempts against this job's duel have accrued past a threshold, fire the matching spotlight_hint_<job>_<tier> before combat starts. Missing content in the TutorialHints catalog logs a push_warning that CI catches — cowir-story owns the copy.
	_maybe_fire_spotlight_hint(job_id)
	# step win_condition overrides; monsters.json is the data fallback (agreement ratchet-tested)
	if BattleManager:
		var wc: Variant = _opts.get("win_condition", {})
		if wc is Dictionary and not (wc as Dictionary).is_empty():
			BattleManager.set_duel_terms((wc as Dictionary).duplicate())
		elif EncounterSystem and EncounterSystem.monster_database.has(enemy_id):
			var mdata: Dictionary = EncounterSystem.monster_database[enemy_id]
			var monster_wc: Variant = mdata.get("win_condition", {})
			if monster_wc is Dictionary and not (monster_wc as Dictionary).is_empty():
				BattleManager.set_duel_terms((monster_wc as Dictionary).duplicate())
				print("[SPOTLIGHT] win_condition from monsters.json fallback: %s" % str(monster_wc))
	## ⛔ DO NOT AWAIT A SIGNAL THAT HAS NO EMITTER. spotlight_battle_ended is emitted at exactly
	## one site, inside _on_battle_ended, which cannot run if no battle began — so a suppressed
	## entry left this coroutine suspended forever: the duel cutscene never advanced, the party
	## stayed the lone duelist, and _win_condition kept the duel's terms with end_battle (its only
	## clearer) unreachable. Undo what this function committed, in reverse, and report unavailable
	## — a result _step_battle already handles by aborting the scene rather than retrying.
	# Random battles save this before teardown; a duel freed the map and rebuilt it at the entrance marker.
	var remember_return: bool = _capture_duel_return_position()
	if not await _start_battle_async([enemy_id], false):
		if remember_return:
			_player_position = Vector2.ZERO
			_position_floor = 0
			_position_layout = 0
		if BattleManager:
			BattleManager._win_condition = {}
		party = _spotlight_saved_party.duplicate()
		_spotlight_saved_party.clear()
		AutobattleSystem.set_autobattle_enabled(duel_char_id, _spotlight_saved_autobattle)
		_pending_spotlight_unlock = ""
		_spotlight_duel_active = false
		push_warning("[SPOTLIGHT] battle entry was suppressed — duel not started, party and win_condition restored")
		return "unavailable"
	var result: bool = await spotlight_battle_ended
	if not result:
		# A lost attempt costs nothing: consumables spent (or drops picked up) during it return to the bag, and gold with them.
		restore_party_inventories(bag_snapshot)
		if gold_snapshot >= 0 and GameState and "party_gold" in GameState:
			GameState.party_gold = gold_snapshot
		print("[SPOTLIGHT] battle lost → bag and gold restored to the duel's start")
	party = _spotlight_saved_party.duplicate()
	_spotlight_saved_party.clear()
	AutobattleSystem.set_autobattle_enabled(duel_char_id, _spotlight_saved_autobattle)
	_spotlight_duel_active = false
	_pending_spotlight_unlock = ""
	# Tear the stale BattleScene down under the cutscene's opaque layer so aftermath narration doesn't overlay a live battle: boss music kept playing + survive_turns re-fired end_battle every tick (the "background restart"), and _unfreeze_player at cutscene end had no player behind the layer (Rogue "frozen" after "everyone back"). Skip on defeat: the retry loop owns the next _start_battle_async which frees the scene itself.
	if result:
		_cutscene_cooldown = true  # skip pending-story re-fire from _start_exploration
		await _return_to_exploration(true)  # force: BattleManager is still VICTORY inside this emit stack
	return "victory" if result else "defeat"


## One entry per member: the Combatant and a deep copy of its bag. Static so tests need no GameLoop.
static func snapshot_party_inventories(members: Array) -> Array:
	var out: Array = []
	for m in members:
		if m != null and is_instance_valid(m) and "inventory" in m:
			out.append({"member": m, "inventory": (m.inventory as Dictionary).duplicate(true)})
	return out


## Puts every snapshotted bag back exactly as it was. A member freed since is skipped.
static func restore_party_inventories(snapshot: Array) -> void:
	for e in snapshot:
		var m: Variant = e.get("member")
		if m != null and is_instance_valid(m):
			m.inventory = (e.get("inventory") as Dictionary).duplicate(true)


## Both loss menus must offer the same slots Continue can actually pick (#1374).
static func can_continue_after_loss(saves: Node) -> bool:
	return saves != null and saves.get_most_recent_slot() >= 0


## After a spotlight loss: Retry the duel, or leave. Never auto-retries.
## Returns "retry" | "continue" | "title". Continue is "Return to last save" on the screen.
func offer_spotlight_loss_choice() -> String:
	var game_over := GameOverScreen.new()
	if _last_battle_enemies.size() > 0 and has_method("_encounter_label"):
		game_over.retry_against = _encounter_label(_last_battle_enemies)
	game_over.second_row_when_save = "Return to last save"
	add_child(game_over)
	var has_save: bool = can_continue_after_loss(SaveSystem)
	var choice_made: Array[bool] = [false]
	var choice: Array[String] = [""]
	game_over.retry_selected.connect(func():
		choice_made[0] = true
		choice[0] = "retry"
	)
	game_over.continue_selected.connect(func():
		choice_made[0] = true
		choice[0] = "continue"
	)
	game_over.title_selected.connect(func():
		choice_made[0] = true
		choice[0] = "title"
	)
	await game_over.show_game_over(has_save)
	## Same unbounded wait as _show_game_over_screen: this is a human choice. A deadline would pick for them.
	while not choice_made[0]:
		await get_tree().process_frame
	game_over.queue_free()
	print("[SPOTLIGHT] loss choice → %s (save=%s)" % [choice[0], has_save])
	return choice[0]


## Stash the leave so _end_cutscene can finish first. The load runs from _resume_exploration_after_cutscene.
func take_spotlight_loss_exit(choice: String) -> void:
	if choice == "continue" or choice == "title":
		_spotlight_loss_exit = choice


## Live tile and cave floor for the victory rebuild. No-op when the map is already gone, so a retry keeps the first attempt's tile.
func _capture_duel_return_position() -> bool:
	if _exploration_scene == null or not is_instance_valid(_exploration_scene):
		return false
	var body: Variant = _exploration_scene.get("player")
	if body == null or not is_instance_valid(body):
		return false
	_player_position = body.position
	_stamp_return_floor(_exploration_scene)
	if "current_floor" in _exploration_scene:
		_current_cave_floor = int(_exploration_scene.current_floor)
	return true


## statuses cleared via remove_status (not .clear()) so buff bookkeeping stays consistent
static func _restore_duelist(pc: Combatant) -> void:
	if pc == null or not is_instance_valid(pc):
		return
	if not pc.is_alive and pc.has_method("revive"):
		pc.revive(pc.max_hp)
	# revive() refuses a permakilled ally, so topping HP off afterwards fills a corpse's bar.
	if pc.is_alive:
		pc.current_hp = pc.max_hp
	else:
		pc.current_hp = 0
	pc.current_mp = pc.max_mp
	if "status_effects" in pc:
		for s in (pc.status_effects as Array).duplicate():
			# the permadeath marker must survive every restore or a later Raise undoes it
			if str(s) == "permakilled":
				continue
			if pc.has_method("remove_status"):
				pc.remove_status(str(s))


## Loss count → hint tier (msg 2472). Returns 0 for "no hint" (first attempts), 1..N when the count crosses successive thresholds. Static so tests can exercise it without spinning up the whole GameLoop.
static func _spotlight_hint_tier(losses: int) -> int:
	var tier: int = 0
	for t in SPOTLIGHT_HINT_THRESHOLDS:
		if losses >= int(t):
			tier += 1
	return tier


## Fire every threshold-met spotlight_hint_<job>_<tier> that hasn't been shown yet. cowir-story's gate (msg 2478): tier N fires iff `losses >= threshold_N AND not tutorial_<hint_id>`. TutorialHints.show dedupes internally via game_constants.tutorial_<id> — so if a player's counter jumps past threshold_1 without seeing tier 1 (save-load edge, bug, etc.), tier 1 still catches up on the next duel start. Monotone non-decreasing per tier; no "== threshold" comparison anywhere.
func _maybe_fire_spotlight_hint(job_id: String) -> void:
	if not GameState or not "game_constants" in GameState:
		return
	var loss_key: String = "spotlight_losses_" + job_id
	var losses: int = int(GameState.game_constants.get(loss_key, 0))
	for i in range(SPOTLIGHT_HINT_THRESHOLDS.size()):
		var threshold: int = int(SPOTLIGHT_HINT_THRESHOLDS[i])
		if losses >= threshold:
			var tier: int = i + 1
			var hint_id: String = "spotlight_hint_%s_%d" % [job_id, tier]
			TutorialHints.show(self, hint_id)


func _on_battle_ended(victory: bool) -> void:
	"""Handle battle end"""
	# struktured 2026-08-23 wedge: nothing tore the editor down at battle end, so one opened
	# on the victory screen survived into exploration as an orphan with no way out. Before the
	# spotlight short-circuit below, which returns early. save_and_close keeps their rule edits.
	if _autobattle_editor and is_instance_valid(_autobattle_editor):
		if _autobattle_editor.has_method("save_and_close"):
			_autobattle_editor.save_and_close()
		else:
			_on_autobattle_editor_closed()
	## Tick 471: spotlight-duel short-circuit. When a cutscene owns the
	## flow, we do the minimal spotlight bookkeeping (unlock flag on
	## win) and emit spotlight_battle_ended for start_solo_battle to
	## resume. Skip healing, exploration return, transitions — the
	## cutscene is still on screen and will drive the next step (retry
	## or aftermath). Retry loop's next _start_battle_async will
	## queue_free the stale battle scene.
	if _spotlight_duel_active:
		if victory and _pending_spotlight_unlock != "" and GameState and "game_constants" in GameState:
			var flag: String = "cutscene_flag_spotlight_unlocked_" + _pending_spotlight_unlock
			GameState.game_constants[flag] = true
			# Clear the loss counter so a hypothetical replay starts fresh (msg 2472). Erase over set-to-0 keeps game_constants tidy — future consumers reading via .get(key, 0) get the same answer.
			var loss_key: String = "spotlight_losses_" + _pending_spotlight_unlock
			GameState.game_constants.erase(loss_key)
			print("[SPOTLIGHT] battle won → set %s + cleared %s" % [flag, loss_key])
			_pending_spotlight_unlock_toast = _pending_spotlight_unlock
			_reconcile_spotlight_locks()
		elif not victory and _pending_spotlight_unlock != "" and GameState and "game_constants" in GameState:
			# Death-tier hint counter (msg 2472). Persisted via game_constants so a save+quit between attempts preserves the tier. start_solo_battle reads it on the next attempt and fires the appropriate spotlight_hint_<job>_<tier> via TutorialHints.
			var loss_key: String = "spotlight_losses_" + _pending_spotlight_unlock
			var current: int = int(GameState.game_constants.get(loss_key, 0))
			GameState.game_constants[loss_key] = current + 1
			print("[SPOTLIGHT] battle lost → %s = %d" % [loss_key, current + 1])
		if victory and GameState:
			# struktured ruling 2026-07-29: a duel IS a battle won — it belongs in battles_won and
			# in Records. It is excluded from the AUTOMATION RATIO instead, via spotlight_duels_won,
			# because a forced-manual tutorial fight is not evidence about automation habits.
			# Previously this early return skipped battles_won entirely, under-counting by five.
			GameState.battles_won += 1
			GameState.spotlight_duels_won += 1
			battles_won += 1
		# struktured 2026-09-07 "spotlight should have a victory sequence just like reg battles": BattleScene already built the overlay on this same signal; let the duelist see it before the cutscene tears the scene down.
		if victory:
			await _wait_for_confirm_victory()
		else:
			await _await_boss_beat()
		spotlight_battle_ended.emit(victory)
		return
	if victory:
		battles_won += 1
		PartyPop.note_battle_won(_last_battle_enemies)  # a post_battle party pop fires once exploration is rebuilt
		## Tick 418: sync to GameState's persistent counter so SaveSystem
		## and CutsceneDirector can read across save+quit. GameLoop's
		## battles_won stays as a session-local mirror — convenient for
		## the same-frame consumers below (miniboss every 3, dashboard
		## summary, etc.) that don't need to round-trip through GameState.
		if GameState:
			GameState.battles_won += 1

		# Apply pending boss-defeat flags (set by dungeon._trigger_boss_battle).
		# Must happen BEFORE _return_to_exploration so the new dungeon instance
		# can pick up cave_rat_king_defeated / boss_flag_key from dungeon_flags.
		_apply_pending_boss_defeat()

		# Rest between battles: BattleManager owns the amounts, and the results card shows what landed.
		var restored: Dictionary = BattleManager.apply_post_battle_restore(party)
		for member in party:
			member.current_ap = 0
		var results_node = current_scene.get_node_or_null("VictoryResults") if current_scene and is_instance_valid(current_scene) else null
		if results_node and results_node.has_method("show_restores"):
			results_node.show_restores(restored)

		# Wait for player to confirm before leaving victory screen
		# (first press completes the overlay's choreography, the next one leaves — victory revamp 2026-08-18)
		await _wait_for_confirm_victory()
		## "Recipe Learned!" for every card a hand-picked choice earned, AFTER the victory screen and before the chain or exit.
		await _reveal_learned_recipes()

		if not _chain_links.is_empty():
			await _continue_chain()
			return

		# Play exit transition (iris-close) before returning to overworld
		if BattleTransition:
			await BattleTransition.play_exit_transition(true)

		# Must `await` — _return_to_exploration is async (it awaits the
		# scene-swap _start_exploration). On desktop the scene load is
		# ~1 frame so the bug was invisible; on Android web the scene
		# instantiation takes seconds, the reveal_exploration tween below
		# fired immediately, faded the iris from black to transparent
		# while NO scene was rendered, and the player saw a black screen
		# until the new scene finally appeared.
		await _return_to_exploration()

		# Reveal the overworld with a smooth fade — runs ONLY after the
		# new scene is in the tree.
		if BattleTransition:
			await BattleTransition.reveal_exploration()
	else:
		# Escape vs wipe: type="escape" abilities (Flee) call end_battle(false) —
		# the SAME path as a party wipe — so a successful flee was hitting the
		# game-over screen. A flee leaves LIVING party members; a true wipe leaves
		# none. Gate the whole defeat/game-over flow on the party actually being
		# down: any survivor means we escaped, so just return to the overworld.
		_end_chain()
		var _escape_survivors := 0
		for _m in party:
			if _m is Combatant and _m.is_alive:
				_escape_survivors += 1
		## An escape: the party's run-off beat plays BEFORE the exit transition, not under it (capped in the scene).
		if _escape_survivors > 0:
			if is_instance_valid(current_scene) and current_scene.has_method("play_escape_beat"):
				await current_scene.play_escape_beat()
			if BattleTransition:
				await BattleTransition.play_exit_transition(true)
			await _return_to_exploration()
			if BattleTransition:
				await BattleTransition.reveal_exploration()
			return
		## Tick 411: consume meta_auto_rewind_pending (set by the Time
		## Mage temporal_shield meta-ability in tick 404). If the
		## player armed the shield and the wipe just hit, fire the
		## rewind BEFORE the game-over flow so the wipe never reaches
		## the screen. Single-shot — clear the flag whether the rewind
		## succeeded or not, so a stuck shield can't infinitely re-arm
		## on every wipe in the same battle. Falls through to the
		## normal game-over path if rewind_to_previous_save returns
		## false (rewind locked, no history, etc.).
		if GameState and "game_constants" in GameState and bool(GameState.game_constants.get("meta_auto_rewind_pending", false)):
			GameState.game_constants["meta_auto_rewind_pending"] = false
			if GameState.rewind_to_previous_save():
				print("[META] temporal_shield auto-rewind consumed — wipe averted")
				# Rewind writes GameState only. Rebuild the wiped party and leave the battle.
				if "game_constants" in GameState:
					GameState.game_constants["meta_auto_rewind_pending"] = false
				if _restore_party_from_save_data():
					GameState.pending_boss_defeat = {}
					await _return_to_exploration(true)
					return
				push_warning("[META] temporal shield rewound the save but the party could not be rebuilt")
			else:
				print("[META] temporal_shield auto-rewind failed — rewind not enabled or no history; falling through to game over")

		# Game over — show dramatic screen with retry/continue options
		# Defeat STASHES the boss spec (struktured 2026-07-18: beat Umbraxis on a RETRY, stayed 'unbeaten' forever — the old unconditional clear meant retry victories fired no flags). Retry re-arms it; continue/quit discards.
		_stashed_boss_defeat = GameState.pending_boss_defeat.duplicate(true)
		GameState.pending_boss_defeat = {}
		# ── EventLog: record party wipe fact ─────────────────────────────────
		if GameState and "event_log" in GameState and GameState.event_log != null:
			var survivors: int = 0
			for m in party:
				if m is Combatant and m.is_alive:
					survivors += 1
			var enemy_names: Array = []
			for e in BattleManager.enemy_party:
				if e is Combatant:
					var etype: String = e.get_meta("monster_type", e.combatant_name)
					if etype not in enemy_names:
						enemy_names.append(etype)
			var wipe_ctx: Dictionary = {
				"map_id":      _current_map_id,
				"survivors":   survivors,
				"party_size":  party.size(),
				"enemy_types": enemy_names,
				# Tick 313: world = current_world (where the wipe happened),
				# worlds_unlocked carries the progression marker. See the
				# matching comment in _on_party_leveled_up.
				"world":       GameState.current_world,
				"worlds_unlocked": GameState.worlds_unlocked,
				"boss_fight":  wipe_was_a_boss_fight(BattleManager.enemy_party, _stashed_boss_defeat),
			}
			GameState.event_log.record(
				EventLog.TYPE_PARTY_WIPE,
				"Party wiped in %s" % _current_map_id.replace("_", " ").capitalize(),
				wipe_ctx
			)
			# Rebalance trigger: a wipe is the strongest 'this is too hard'
			# signal we have. Daemon's own throttle keeps a streak from
			# spending the LLM budget; opt-in flag keeps this off by default.
			if GameState.llm_rebalance_enabled and GameState.rebalance_daemon != null:
				var fired: bool = GameState.rebalance_daemon.consider(RebalanceDaemonScript.TRIGGER_PARTY_WIPE, wipe_ctx)
				if fired:
					_kick_off_rebalance_fetch.call_deferred(GameState.rebalance_daemon.pending.size() - 1)
		# Diegetic retry (Fable's design): a boss authored with diegetic_retry files the
		# player's death as ITS OWN calibration error and refuses the game over — full
		# restore, same fight, its player_wiped line as the retried battle's opener.
		await _await_boss_beat()
		if await _maybe_diegetic_retry():
			return
		await _show_game_over_screen()


## tick 44: deferred coroutine that fires the LLM call for a freshly
## queued rebalance proposal. call_deferred from the trigger sites so
## the sync wipe/defeat handlers don't block on the await — the LLM
## call happens on the next idle frame and lands in the proposal
## record by the time the player checks the (forthcoming) review UI.
##
## Recent EventLog entries are passed in for trend context — the
## daemon uses them so the LLM can tell "first wipe of the session"
## from "tenth wipe in 20 minutes".
func _kick_off_rebalance_fetch(proposal_idx: int) -> void:
	if GameState == null or GameState.rebalance_daemon == null:
		return
	var recent: Array = []
	if "event_log" in GameState and GameState.event_log != null:
		recent = GameState.event_log.recent(10)
	if GameState.rebalance_daemon.skip_if_nothing_to_judge(proposal_idx, recent):
		return
	var ok: bool = await GameState.rebalance_daemon.request_llm_proposal(proposal_idx, recent)
	if not ok:
		return
	# LLM returned a proposal — try to auto-apply it. Safe deltas at
	# high confidence land instantly; out-of-band or low-confidence
	# proposals stay in pending[] for the review UI to surface.
	# Surface the result diegetically via Toast — matches the "what
	# did the AI change for me" directive (not hidden).
	#
	# pending is ordered by append; the proposal we just filled may
	# have moved if older entries were ring-dropped during the await,
	# so re-find it by status rather than trust the idx blindly.
	var fresh_idx: int = -1
	for i in range(GameState.rebalance_daemon.pending.size()):
		var p: Dictionary = GameState.rebalance_daemon.pending[i]
		if str(p.get("status", "")) == "proposed":
			fresh_idx = i
			break
	if fresh_idx < 0:
		return
	var proposal_copy: Dictionary = GameState.rebalance_daemon.pending[fresh_idx].duplicate(true)
	var result: String = GameState.rebalance_daemon.try_auto_apply(fresh_idx)
	if result == GameState.rebalance_daemon.APPLY_APPLIED or result == GameState.rebalance_daemon.APPLY_NO_CHANGE:
		# Look up the moved-to-applied proposal (it has the
		# applied_changes annotation now).
		var summary_target: Dictionary = proposal_copy
		if GameState.rebalance_daemon.applied.size() > 0:
			summary_target = GameState.rebalance_daemon.applied[-1]
		var msg: String = GameState.rebalance_daemon.summarize_applied(summary_target)
		if Toast:
			Toast.show(self, msg, Toast.SUCCESS_COLOR if result == GameState.rebalance_daemon.APPLY_APPLIED else Toast.WARNING_COLOR)
	elif result == GameState.rebalance_daemon.APPLY_NEEDS_REVIEW:
		if Toast:
			Toast.show(self, "Auto-rebalance proposal needs your review (Settings → review queue)", Toast.WARNING_COLOR)


## The boss defeat as an EventLog fact for NPC prompts (+ the rebalance trigger); split out so a test can drive it without the auto-save.
func _record_boss_defeat_event(spec: Dictionary) -> void:
	# ── EventLog: record boss defeat fact ────────────────────────────────────
	if GameState and "event_log" in GameState and GameState.event_log != null:
		var boss_id: String = spec.get("dungeon_flag", "")
		if boss_id.is_empty():
			var flags: Array = spec.get("story_flags", [])
			boss_id = flags[0] if flags.size() > 0 else "unknown_boss"
		var boss_name: String = defeated_boss_name(BattleManager.enemy_party, boss_id)
		var defeat_data: Dictionary = {
			"boss_id":    boss_id,
			"boss_name":  boss_name,
			"map_id":     _current_map_id,
			# Tick 313: world = current_world (where THIS boss was beaten),
			# worlds_unlocked carries progression. See matching comment
			# in _on_party_leveled_up.
			"world":      GameState.current_world,
			"worlds_unlocked": GameState.worlds_unlocked,
		}
		# Tactics snapshot — HOW the player won, not just THAT they won. NPC
		# dialogue prompts pull this from EventLog so future chats can react
		# ("you autobattled your way past the Rat King?"). BattleManager's
		# tracking flags are still live at this point — they reset on the next
		# start_battle, not on end_battle.
		if BattleManager and BattleManager.has_method("get_battle_tactics_snapshot"):
			defeat_data["tactics"] = BattleManager.get_battle_tactics_snapshot()
		GameState.event_log.record(
			EventLog.TYPE_BOSS_DEFEAT,
			"Defeated %s" % boss_name,
			defeat_data
		)
		# Rebalance trigger: a boss victory is a 'curve looks right' signal
		# (or 'too easy' if the player one-shot it). Daemon decides whether
		# to nudge based on the tactics snapshot — opt-in flag gates the
		# whole call so vanilla play isn't affected.
		if GameState.llm_rebalance_enabled and GameState.rebalance_daemon != null:
			var fired: bool = GameState.rebalance_daemon.consider(RebalanceDaemonScript.TRIGGER_BOSS_DEFEAT, defeat_data)
			if fired:
				_kick_off_rebalance_fetch.call_deferred(GameState.rebalance_daemon.pending.size() - 1)


## The boss the battle itself marked (is_miniboss, as BattleScene._check_for_boss reads), by the name it was shown under; else the flag, humanized.
## A dungeon boss arms pending_boss_defeat; a duel miniboss carries is_miniboss. Either makes the wipe a boss wall.
static func wipe_was_a_boss_fight(enemies: Array, boss_spec: Dictionary) -> bool:
	if not boss_spec.is_empty():
		return true
	for e in enemies:
		if e is Combatant and is_instance_valid(e) and bool(e.get_meta("is_miniboss", false)):
			return true
	return false


static func defeated_boss_name(enemies: Array, flag: String) -> String:
	for e in enemies:
		if e is Combatant and is_instance_valid(e) and bool(e.get_meta("is_miniboss", false)) and str(e.combatant_name) != "":
			return str(e.combatant_name)
	return flag.replace("_defeated", "").replace("_", " ").capitalize()


func _apply_pending_boss_defeat() -> void:
	"""Apply GameState.pending_boss_defeat on battle victory.
	Set by dungeon._trigger_boss_battle() before emitting battle_triggered.
	Without this central handler the cave/dungeon instance gets freed during
	_return_to_exploration before any local defeat handler could run, so the
	story flags silently never get set (regression: Rat King quest log)."""
	var spec: Dictionary = GameState.pending_boss_defeat
	if spec.is_empty():
		return
	# Story flags
	for flag in spec.get("story_flags", []):
		GameState.set_story_flag(flag)
	# Quest notifies. A custom objective advances ONLY via notify_flag — setting
	# the flag above is invisible to QuestSystem, so a kill-gated step strands.
	var qs = get_node_or_null("/root/QuestSystem")
	for qf in spec.get("quest_flags", []):
		if qs and str(qf) != "":
			qs.notify_flag(str(qf))
	# Game constants (typically cutscene_flag_*)
	# Tick 214: warn on cutscene_flag_* names that don't appear anywhere in this file's body. A subclass typo (e.g. "cutscene_flag_wardin_industrial_defeated") sets the wrong flag silently — defeat applies but no post-defeat cutscene gate ever fires.
	# Tick 220: route through the helper so each flag also mirrors to story_flags. Pre-fix the direct write here meant QuestLog never saw boss defeat objectives flip to "complete".
	for c in spec.get("constants", []):
		_set_cutscene_flag_and_mirror(str(c))
		if c is String and c.begins_with("cutscene_flag_") and not _is_known_defeat_flag(c):
			push_warning("[GameLoop] _apply_pending_boss_defeat: '%s' set but not referenced by any _get_pending_story_cutscene gate — post-defeat cutscene will NOT fire (subclass typo?)" % c)
	## Tick 154: dungeon flag now lives on game_constants
	## (party-leader-independent). Pre-fix it was stored on
	## player_party[0]["dungeon_flags"]; if the player changed
	## leader via GameState.cycle_party_leader, the old leader's
	## flags became invisible to is_alive checks at dungeon
	## re-entry — a defeated boss would silently respawn.
	var df: String = spec.get("dungeon_flag", "")
	if df != "":
		if not GameState.game_constants.has("dungeon_flags"):
			GameState.game_constants["dungeon_flags"] = {}
		GameState.game_constants["dungeon_flags"][df] = true
	# World unlock — either advance once, or to a specific world
	if spec.get("unlock_world", false):
		var target: int = spec.get("unlock_world_target", 0)
		if target > 0:
			while GameState.worlds_unlocked < target:
				GameState.unlock_next_world()
		else:
			GameState.unlock_next_world()
	# Defeat cutscene — left for the dungeon to play after re-instantiation
	# (we don't play it here because the battle scene is still up)
	print("[BOSS] Applied pending defeat: %s" % spec)
	_record_boss_defeat_event(spec)
	# One-shot: clear after applying
	GameState.pending_boss_defeat = {}
	# Auto-save immediately after boss flags land. Without this, a crash or
	# quit between victory and the next area transition / 5-min auto-tick
	# loses the boss-defeat flag entirely — and boss fights are the longest,
	# highest-stakes encounters in the game.
	if SaveSystem and SaveSystem.has_method("auto_save"):
		SaveSystem.auto_save()


## Victory variant of _wait_for_confirm: the FIRST accept snaps the overlay's
## animations to their end state; only a press on a COMPLETED overlay leaves.
## Derived from BattleScene's own worst case (line arrives, waits behind an authored line, is read), so the two cannot drift apart.
func boss_beat_hold_cap_sec() -> float:
	var battle: GDScript = load("res://src/battle/BattleScene.gd")
	return BattleManager.GLOAT_WAIT_SEC + battle.BOSS_BEAT_ARRIVAL_SLACK_SEC + 2.0 * battle.BOSS_BEAT_READ_CAP_SEC + 1.0


## Holds while the battle scene shows the boss's last words. BOUNDED: a flag that never clears still returns at the cap.
func _await_boss_beat(cap_sec: float = -1.0) -> void:
	if cap_sec < 0.0:
		cap_sec = boss_beat_hold_cap_sec()
	## One frame first, so BattleScene's battle_ended handler has set the flag whichever handler ran first.
	await get_tree().process_frame
	var t0: int = Time.get_ticks_msec()
	while current_scene != null and is_instance_valid(current_scene) \
			and current_scene.has_method("is_holding_for_boss_beat") and current_scene.is_holding_for_boss_beat():
		if Time.get_ticks_msec() - t0 >= int(cap_sec * 1000.0):
			push_warning("[GAMELOOP] boss last-words beat still held after %.1fs — continuing without it" % cap_sec)
			return
		await get_tree().process_frame


func _wait_for_confirm_victory() -> void:
	## The beat comes first and the 0.5s below is then the debounce, so the press that dismissed it cannot also confirm the rewards.
	await _await_boss_beat()
	## Nothing to confirm means nothing to wait for. BattleScene only builds the overlay when
	## `not turbo_mode`, so at turbo a spotlight win used to block up to 120s on a press for a
	## prompt that was never drawn — a two-minute freeze with the cutscene still on screen
	## (found via cowir-deploy's .236 web render smoke, 2026-09-09).
	## Real seconds: the battle scene is still up, so its battle speed (0.25-0.375) would stretch a 0.5 s debounce to 1.3-2 s of ignored presses.
	await get_tree().create_timer(0.5, true, false, true).timeout
	if current_scene == null or not is_instance_valid(current_scene) \
			or current_scene.get_node_or_null("VictoryResults") == null:
		return
	# Holding the click that advanced a banner or snapped the cards must not dismiss rewards.
	var mouse_was_down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var confirm_t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - confirm_t0 < 120000:
		await get_tree().process_frame
		var mouse_down := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		var clicked := mouse_down and not mouse_was_down
		mouse_was_down = mouse_down
		if Input.is_action_just_pressed("ui_accept") or clicked:
			var overlay = current_scene.get_node_or_null("VictoryResults") if current_scene and is_instance_valid(current_scene) else null
			if overlay and overlay.has_method("is_complete") and not overlay.is_complete():
				overlay.complete_now()
				await get_tree().create_timer(0.25, true, false, true).timeout  # debounce so one press can't both snap and dismiss
				continue
			if overlay and overlay.has_method("has_next_page") and overlay.has_next_page():
				overlay.next_page()  # a stack too tall for one screen pages; the last page's press continues
				await get_tree().create_timer(0.25, true, false, true).timeout
				continue
			break
	if Time.get_ticks_msec() - confirm_t0 >= 120000:
		push_warning("[GAMELOOP] _wait_for_confirm_victory timed out after 120s — advancing without a press")


## One RecipeReveal per earned card, one after another, each waiting for its own dismiss (the reveal's ui_accept/ui_cancel).
## Only over a won battle's victory screen: no VictoryResults (turbo, a grind) or a grind running leaves the cards queued
## in GameState for the next won battle rather than dropping them or blocking automation. Silent until sfx registers
## recipe_learned / recipe_pip_NN — RecipeReveal checks the manifest itself.
func _reveal_learned_recipes() -> void:
	if GameState == null or GameState.pending_recipe_reveal_count() == 0:
		return
	if AutogrindSystem and AutogrindSystem.is_grinding:
		return
	if current_scene == null or not is_instance_valid(current_scene) \
			or current_scene.get_node_or_null("VictoryResults") == null:
		return
	for e in GameState.take_recipe_reveals():
		if current_scene == null or not is_instance_valid(current_scene):
			return
		var d: Dictionary = GameState.recipe_ledger.reveal_dict(str(e["actor_id"]), str(e["recipe_id"]))
		if d.is_empty():
			continue
		var reveal := RecipeReveal.show_recipe(current_scene, d)
		## Bounded like _wait_for_confirm: a reveal nobody dismisses must not hold the battle forever.
		var t0: int = Time.get_ticks_msec()
		while is_instance_valid(reveal) and not reveal.is_queued_for_deletion():
			if Time.get_ticks_msec() - t0 >= 120000:
				push_warning("[GAMELOOP] recipe reveal not dismissed after 120s — continuing")
				reveal.queue_free()
				break
			await get_tree().process_frame


func _wait_for_confirm() -> void:
	"""Wait for the player to press confirm (A/Z/Enter/mouse click) before continuing"""
	# Small delay so the press that ended the battle doesn't immediately confirm
	await get_tree().create_timer(0.5, true, false, true).timeout
	# Bounded per the house pattern (its four teardown siblings all are; this was the file's sole unbounded wait). 120s is generous for a human reading a victory screen; the else is LOUD because silently advancing past an unseen screen would be worse than the hang.
	var confirm_t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - confirm_t0 < 120000:
		await get_tree().process_frame
		if Input.is_action_just_pressed("ui_accept"):
			break
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			break
	if Time.get_ticks_msec() - confirm_t0 >= 120000:
		push_warning("[GAMELOOP] _wait_for_confirm timed out after 120s — advancing without a press (report if you were present)")


## The diegetic-retry boss in the LAST battle, or {} — data-driven via monsters.json
## `diegetic_retry`, so any future boss can refuse a game over by authoring one flag.
func _diegetic_retry_boss() -> Dictionary:
	if EncounterSystem == null or EncounterSystem.monster_database.is_empty():
		return {}
	for id in _last_battle_enemies:
		var md: Dictionary = EncounterSystem.monster_database.get(str(id), {})
		if bool(md.get("diegetic_retry", false)):
			return {"id": str(id), "name": str(md.get("name", str(id))),
				"lines": md.get("dialogue", {}).get("player_wiped", [])}
	return {}


## Fable's design: the Calibrant files the player's death as ITS OWN calibration error.
## No GameOverScreen — dark beat, its line, full restore, same fight. Returns false when
## the last battle held no diegetic_retry boss, and the normal game over proceeds.
func _maybe_diegetic_retry() -> bool:
	var boss := _diegetic_retry_boss()
	if boss.is_empty():
		return false
	var count_key: String = "diegetic_retries_" + str(boss["id"])
	var n: int = int(GameState.game_constants.get(count_key, 0))
	GameState.game_constants[count_key] = n + 1

	var overlay := CanvasLayer.new()
	overlay.layer = 96
	var bg := ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.02)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(bg)
	var lbl := Label.new()
	var lines: Array = boss["lines"]
	var line: String = str(lines[n % lines.size()]) if not lines.is_empty() else "Recalibrating."
	lbl.text = "%s\n\n\"%s\"" % [str(boss["name"]).to_upper(), line]
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.add_theme_font_size_override("font_size", TextScale.scaled(18))
	lbl.add_theme_color_override("font_color", Color(0.85, 0.6, 0.95))
	overlay.add_child(lbl)
	add_child(overlay)
	await get_tree().create_timer(3.0).timeout
	overlay.queue_free()

	# The same restore the GameOverScreen retry arm performs — statuses stripped, AP zeroed.
	for member in party:
		if is_instance_valid(member):
			_restore_duelist(member)
			member.current_ap = 0
	_autobattle_off_for_retry()
	await _start_battle_async(_last_battle_enemies, _last_battle_is_encounter)
	if BattleTransition:
		await BattleTransition.fade_out()
	return true


## A lost fight is retried by hand (struktured 2026-11-14, any monster): every PC's autobattle goes off, scripts kept.
func _autobattle_off_for_retry() -> Array[String]:
	var switched: Array[String] = []
	for member in party:
		if member == null or not is_instance_valid(member):
			continue
		var char_id: String = member.combatant_name.to_lower().replace(" ", "_")
		if AutobattleSystem.is_autobattle_enabled(char_id):
			AutobattleSystem.set_autobattle_enabled(char_id, false)
			switched.append(char_id)
	AutobattleSystem.cancel_all_next_turn = false
	if BattleManager:
		BattleManager.is_autobattle_enabled = false
	if not switched.is_empty():
		print("[AUTOBATTLE] Retry: autobattle off for %s" % ", ".join(switched))
		if is_inside_tree() and Toast:
			Toast.show_warning(self, "Autobattle off for the retry")
		if _overworld_menu and is_instance_valid(_overworld_menu) and _overworld_menu.has_method("refresh_autobattle_label"):
			_overworld_menu.refresh_autobattle_label()
	return switched


func _show_game_over_screen() -> void:
	"""Show the game over screen and handle retry/continue."""
	var game_over = GameOverScreen.new()
	game_over.retry_against = _game_over_retry_against
	_game_over_retry_against = ""
	add_child(game_over)

	var has_save := can_continue_after_loss(SaveSystem)

	# Array-wrapped flags because GDScript lambdas capture primitives by VALUE.
	var choice_made: Array[bool] = [false]
	var retry: Array[bool] = [true]
	var to_title: Array[bool] = [false]

	game_over.retry_selected.connect(func():
		choice_made[0] = true
		retry[0] = true
	)
	game_over.continue_selected.connect(func():
		choice_made[0] = true
		retry[0] = false
	)
	# #406: the no-save exit. Without it a fresh file's only row was Retry.
	game_over.title_selected.connect(func():
		choice_made[0] = true
		retry[0] = false
		to_title[0] = true
	)

	await game_over.show_game_over(has_save)

	## ⛔ UNBOUNDED IS CORRECT HERE. DO NOT ADD A DEADLINE — triaged 2026-09-18, recorded because
	## the obvious improvement is the wrong one and nothing in the code said so.
	## This waits for a HUMAN to pick Retry or Continue. A 25s or 120s ceiling fires on a player
	## who went to make tea and then picks an outcome on their behalf.
	## Liveness cannot bound it either: `game_over` is function-local with a single owner — new,
	## add_child, queue_free, all in this function — so is_instance_valid() can never go false
	## while the poll runs. A guard that cannot fire is not a guard.
	## The termination argument lives in GameOverScreen._confirm_selection: its tween targets
	## _container, a CHILD of game_over, which is freed only after choice_made[0] is true — i.e.
	## after the emit. process_mode = PROCESS_MODE_ALWAYS (:75) covers a paused tree. So the
	## emitter cannot be destroyed before it emits.
	# Wait for player choice
	while not choice_made[0]:
		await get_tree().process_frame

	game_over.queue_free()

	if not retry[0]:
		_stashed_boss_defeat = {}  # walking away forfeits the boss spec
	if to_title[0]:
		await _game_over_to_title()
		return
	if retry[0]:
		# Retry the same battle with the same enemy formation
		if _last_battle_enemies.size() > 0:
			# Same fight, same stakes — the boss spec rides the retry
			if not _stashed_boss_defeat.is_empty():
				GameState.pending_boss_defeat = _stashed_boss_defeat.duplicate(true)
				_stashed_boss_defeat = {}
			# canonical restore: raw is_alive=true carried statuses into the retry AND resurrected permakilled PCs
			for member in party:
				if is_instance_valid(member):
					_restore_duelist(member)
					member.current_ap = 0
			_autobattle_off_for_retry()
			await _start_battle_async(_last_battle_enemies, _last_battle_is_encounter)
			if BattleTransition:
				await BattleTransition.fade_out()
		else:
			# No battle to retry — restart from overworld
			_create_party()
			battles_won = 0
			## Tick 418: also reset the canonical persistent counter
			## on the new-game-after-defeat path.
			if GameState:
				GameState.battles_won = 0
			_set_current_map_id("overworld")
			_spawn_point = "new_game"
			await _start_exploration()
	else:
		await _continue_from_most_recent_save()


## Continue from game over (and from a spotlight "Return to last save"): load the most recent slot and rebuild exploration.
func _continue_from_most_recent_save() -> void:
	var loaded = false
	var slot: int = -1
	if SaveSystem and SaveSystem.has_method("load_game"):
		slot = SaveSystem.get_most_recent_slot() if SaveSystem.has_method("get_most_recent_slot") else -1
		if slot >= 0:
			loaded = SaveSystem.load_game(slot)
	if not (loaded and _restore_party_from_save_data()):
		## ⛔ THE SILENT FALLBACK _title_load_slot ALREADY CALLS A UX TRAP, IN WORDS: "the
		## player clicks Continue expecting to resume, gets a brand-new party with no
		## explanation, and assumes their progress is gone." That repair reached the TITLE
		## screen's Continue and not this one — and this one is worse. The game-over screen
		## only OFFERS Continue when a slot was resumable, so the player picked it knowing a
		## save exists, having just been wiped, and landed in a fresh game with no sentence
		## anywhere saying the save is still on disk.
		var why: String = "no save to continue from" if slot < 0 \
			else _load_failure_reason(slot) if not loaded \
			else ("the save loaded but its party data was empty (slot %d)" % slot)
		print("[GAME] Game over Continue: %s — creating default party" % why)
		Toast.show_warning(self, "Continue: %s. Starting fresh." % why)
		_create_party()
	await _start_exploration()


## #406: Game Over's no-save exit. Tears the lost battle down, then takes the same road as
## the menu's Quit to Title (drops the party, the exploration scene, the doorstep latch).
## The autobattle switch-off belongs to Retry only, so nothing here touches it.
func _game_over_to_title() -> void:
	print("[GAME] Game over: no save to continue from — returning to title")
	Engine.time_scale = 1.0
	if current_scene and is_instance_valid(current_scene):
		var victory_overlay = current_scene.get_node_or_null("VictoryResults")
		if victory_overlay and is_instance_valid(victory_overlay):
			victory_overlay.free()
		current_scene.queue_free()
		await current_scene.tree_exited
	current_scene = null
	_on_quit_to_title()


## Exploration Management

func _start_exploration(force_battle_teardown: bool = false) -> void:
	"""Start exploration mode (overworld or interior)"""
	# 2026-07-16 smoke find: a stale _return_to_exploration racing a NEW battle spawned its scene VISIBLE under the live battle (village Exit gate bled into the game-over screen) and stomped current_state. If a battle owns the screen, this return is stale — bail; the live battle's own teardown drives the next return.
	# force_battle_teardown: spotlight victory resumes INSIDE the battle_ended emit (before _cleanup_battle sets INACTIVE) — that legit teardown read as stale here and the swayed-alive duel kept ticking behind the aftermath dialogue (struktured cap 2026-07-16).
	if not force_battle_teardown and current_state == LoopState.BATTLE and BattleManager \
			and BattleManager.current_state != BattleManager.BattleState.INACTIVE:
		print("[GAMELOOP] _start_exploration bailed — a live battle owns the screen (stale return)")
		return
	# Check for pending story cutscenes — 2026-07-16 struktured cap: the check used to EARLY-RETURN before the scene was built, so a village-gated STAGED cutscene played over the OLD map (after_cave narrated on the Mode 7 overworld). Now the destination scene builds first; the cutscene fires at the tail, on the map it's gated to.
	var pending_story_cutscene: String = ""
	if _cutscene_cooldown:
		_cutscene_cooldown = false
	else:
		pending_story_cutscene = _get_pending_story_cutscene()

	current_state = LoopState.EXPLORATION
	_battle_transition_starting = false  # safety pop — never leak the mutex if a battle bailed mid-transition
	InputLockManager.pop_all()  # Clear any leaked locks from previous state

	# Ensure normal speed in exploration (battle speed is separate)
	Engine.time_scale = 1.0

	# Clean up victory overlay before freeing battle scene (prevents persistence)
	if current_scene and is_instance_valid(current_scene):
		var victory_overlay = current_scene.get_node_or_null("VictoryResults")
		if victory_overlay and is_instance_valid(victory_overlay):
			victory_overlay.free()  # Immediate free, not queue_free

	# Remove old scene
	if current_scene and is_instance_valid(current_scene):
		current_scene.queue_free()
		await current_scene.tree_exited

	# Create exploration scene based on current map
	var exploration_scene: Node = null

	match _current_map_id:
		"overworld":
			exploration_scene = _map_resource("OverworldSceneRes").instantiate()
		"harmonia_village":
			exploration_scene = _create_village_scene()
		"whispering_cave":
			exploration_scene = _create_cave_scene()
		"tavern_interior":
			exploration_scene = _create_tavern_scene()
		"inn_interior":
			exploration_scene = _map_resource("InnInteriorScript").new()
		"shop_interior_item":
			exploration_scene = _create_shop_interior(0)
		"shop_interior_black_magic":
			exploration_scene = _create_shop_interior(1)
		"shop_interior_white_magic":
			exploration_scene = _create_shop_interior(2)
		"shop_interior_blacksmith":
			exploration_scene = _create_shop_interior(3)
		"blacksmith_interior":
			exploration_scene = _map_resource("BlacksmithInteriorScript").new()
		"scriptura_plaza":
			exploration_scene = _map_resource("ScripturaPlazaScript").new()
		"scriptura_guild":
			exploration_scene = _map_resource("ScripturaGuildInteriorScript").new()
		"scriptura_bookshop":
			exploration_scene = _map_resource("ScripturaBookshopInteriorScript").new()
		"harmonia_chapel":
			exploration_scene = _map_resource("HarmoniaChapelInteriorScript").new()
		"harmonia_library":
			exploration_scene = _map_resource("HarmoniaLibraryInteriorScript").new()
		"harmonia_cartographer":
			exploration_scene = _map_resource("HarmoniaCartographerInteriorScript").new()
		"eldertree_hollow":
			exploration_scene = _map_resource("EldertreeHollowTreeInteriorScript").new()
		"eldertree_grafting_house":
			exploration_scene = _map_resource("EldertreeGraftingHouseInteriorScript").new()
		"frosthold_warden_hut":
			exploration_scene = _map_resource("FrostholdWardenHutInteriorScript").new()
		"frosthold_meltwater_clock":
			exploration_scene = _map_resource("FrostholdMeltwaterClockInteriorScript").new()
		"sandrift_glassmaker":
			exploration_scene = _map_resource("SandriftGlassmakerInteriorScript").new()
		"sandrift_rain_ledger":
			exploration_scene = _map_resource("SandriftRainLedgerInteriorScript").new()
		"grimhollow_witch_hut":
			exploration_scene = _map_resource("GrimhollowWitchHutInteriorScript").new()
		"grimhollow_lantern_debt":
			exploration_scene = _map_resource("GrimhollowLanternDebtInteriorScript").new()
		"ironhaven_watchtower":
			exploration_scene = _map_resource("IronhavenWatchtowerInteriorScript").new()
		"ironhaven_strike_registry":
			exploration_scene = _map_resource("IronhavenStrikeRegistryInteriorScript").new()
		"maple_heights_arcade":
			exploration_scene = _map_resource("MapleHeightsArcadeInteriorScript").new()
		"maple_garage_sale":
			exploration_scene = _map_resource("MapleGarageSaleInteriorScript").new()
		"maple_heights_strip_mall":
			exploration_scene = _map_resource("MapleStripMallScript").new()
		"maple_community_center":
			exploration_scene = _map_resource("MapleCommunityCenterInteriorScript").new()
		"enrichment_annex":
			exploration_scene = _map_resource("EnrichmentAnnexInteriorScript").new()
		"brasston_clockwork_loft":
			exploration_scene = _map_resource("BrasstonClockworkLoftInteriorScript").new()
		"brasston_redundancy_archive":
			exploration_scene = _map_resource("BrasstonRedundancyArchiveInteriorScript").new()
		"rivet_row_union_hall":
			exploration_scene = _map_resource("RivetRowUnionHallInteriorScript").new()
		"rivet_row_incident_board":
			exploration_scene = _map_resource("RivetRowIncidentBoardInteriorScript").new()
		"node_prime_daemon_lounge":
			exploration_scene = _map_resource("NodePrimeDaemonLoungeInteriorScript").new()
		"node_prime_cache":
			exploration_scene = _map_resource("NodePrimeCacheInteriorScript").new()
		"vertex_threshold":
			exploration_scene = _map_resource("VertexThresholdInteriorScript").new()
		"frosthold_village":
			exploration_scene = _map_resource("FrostholdVillageScript").new()
		"eldertree_village":
			exploration_scene = _map_resource("EldertreeVillageScript").new()
		"grimhollow_village":
			exploration_scene = _map_resource("GrimhollowVillageScript").new()
		"sandrift_village":
			exploration_scene = _map_resource("SandriftVillageScript").new()
		"ironhaven_village":
			exploration_scene = _map_resource("IronhavenVillageScript").new()
		"ice_dragon_cave":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("IceDragonCaveScript"))
		"shadow_dragon_cave":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("ShadowDragonCaveScript"))
		"lightning_dragon_cave":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("LightningDragonCaveScript"))
		"fire_dragon_cave":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("FireDragonCaveScript"))
		"backwards_warren":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("ContrarianDepthsScript"))
		"assembly_core":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("AssemblyCoreScript"))
		"rivet_row_tunnels":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("RivetRowTunnelsScript"))
		"root_process":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("RootProcessScript"))
		"null_chamber":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("NullChamberScript"))
		"suburban_underground":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("SuburbanUndergroundScript"))
		"castle_harmonia":
			exploration_scene = _create_castle_scene()
		"steampunk_mechanism":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("SteampunkMechanismScript"))
		"vertex_apex":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("VertexApexScript"))
		"vertex_antechamber":
			exploration_scene = _create_dragon_cave_from_script(_map_resource("VertexAntechamberScript"))
		"steampunk_overworld":
			exploration_scene = _map_resource("SteampunkOverworldScript").new()
		"suburban_overworld":
			exploration_scene = _map_resource("SuburbanOverworldScript").new()
		"industrial_overworld":
			exploration_scene = _map_resource("IndustrialOverworldScript").new()
		"futuristic_overworld":
			exploration_scene = _map_resource("FuturisticOverworldScript").new()
		"abstract_overworld":
			exploration_scene = _map_resource("AbstractOverworldScript").new()
		"maple_heights_village":
			exploration_scene = _map_resource("MapleHeightsVillageScript").new()
		"brasston_village":
			exploration_scene = _map_resource("BrasstonVillageScript").new()
		"rivet_row_village":
			exploration_scene = _map_resource("RivetRowVillageScript").new()
		"node_prime_village":
			exploration_scene = _map_resource("NodePrimeVillageScript").new()
		"vertex_village":
			exploration_scene = _map_resource("VertexVillageScript").new()
		_:
			exploration_scene = _map_resource("OverworldSceneRes").instantiate()

	add_child(exploration_scene)
	current_scene = exploration_scene
	_exploration_scene = exploration_scene

	# A battle can end while the autobattle editor is still open (autobattle finished it) —
	# the rebuilt world must come up PAUSED under the editor, not live (2026-08-17 wedge).
	if _autobattle_editor and is_instance_valid(_autobattle_editor) and exploration_scene.has_method("pause"):
		exploration_scene.pause()

	# Mount the [L] Party Chat indicator for exploration
	_ensure_party_chat_indicator()

	# Spawn player at correct position
	if exploration_scene.has_method("spawn_player_at"):
		exploration_scene.spawn_player_at(_spawn_point)
	_refresh_companion_follower()

	# Tick 309: override the default spawn marker with _player_position
	# when one is pending. Sources: battle-return path (saved live coords
	# pre-battle) and load-from-save path (_restore_party_from_save_data
	# pulls from SaveSystem.pending_player_position). Consumed-and-cleared
	# semantics so subsequent _start_exploration calls without a pending
	# value (e.g. fresh area transitions) use spawn_player_at's marker.
	# Was previously only applied by _return_to_exploration, missing the
	# load-from-save case entirely — saves outside the in-overworld
	# autosave window respawned the player at the dungeon entrance.
	if _player_position != Vector2.ZERO:
		var scene_player = exploration_scene.get("player") if "player" in exploration_scene else null
		var restored_tile: Vector2 = _consume_return_tile(exploration_scene)
		_player_position = Vector2.ZERO
		if scene_player and restored_tile != Vector2.ZERO:
			scene_player.position = restored_tile
			_apply_pending_facing(scene_player)
			# The stair, the village gate, and a puzzle portal fire on the first overlap. Swallow that one; a later step-on still works.
			await _swallow_return_tile_triggers(exploration_scene, scene_player)
		else:
			_pending_facing = -1
	else:
		_pending_facing = -1

	# Set player appearance based on party leader (respects party_leader_index)
	if party.size() > 0:
		var leader_idx = clampi(GameState.party_leader_index, 0, party.size() - 1)
		var leader = party[leader_idx]
		var leader_job = "fighter"
		if leader.job and leader.job is Dictionary:
			leader_job = leader.job.get("id", "fighter")
		elif leader.job is String:
			leader_job = leader.job

		# Try the new appearance method first, fall back to job-only
		if exploration_scene.has_method("set_player_appearance"):
			exploration_scene.set_player_appearance(leader)
		elif exploration_scene.has_method("set_player_job"):
			exploration_scene.set_player_job(leader_job)

	# Connect signals
	if exploration_scene.has_signal("battle_triggered"):
		exploration_scene.battle_triggered.connect(_on_exploration_battle_triggered)
	if exploration_scene.has_signal("area_transition"):
		exploration_scene.area_transition.connect(_on_area_transition)

	# Day/night tint follows the map class: outdoors only (interiors have PR-153's modulate, caves are lightless)
	var outdoor_scene: bool = is_outdoor_scene(exploration_scene)
	# A scene that lights itself (VillageLighting CanvasModulate) must not ALSO be multiplied by the overlay
	var scene_lit: bool = exploration_scene.has_method("has_scene_lighting") and bool(exploration_scene.has_scene_lighting())
	if _day_night_overlay:
		_day_night_overlay.set_outdoor(outdoor_scene and not scene_lit)
	if _day_clock:
		_day_clock.set_outdoor(outdoor_scene)
		_day_clock.set_world(GameState.current_world if GameState else 1)
	# Re-sync the night audio mood the battle exemption stripped (band may also have changed mid-fight)
	var night_now: bool = GameState and GameState.has_method("is_night") and bool(GameState.is_night())
	if SoundManager and SoundManager.has_method("set_night_music_effects"):
		if night_now:
			# Deferred past the victory jingle — hushing the fanfare mid-note read as a defeat sting (struktured 2026-07-18, mechanism: cowir-music msg 2784); conditions re-checked at fire time.
			get_tree().create_timer(3.5).timeout.connect(func():
				if current_state == LoopState.EXPLORATION and GameState and GameState.has_method("is_night") \
						and bool(GameState.is_night()) and SoundManager and SoundManager.has_method("set_night_music_effects"):
					SoundManager.set_night_music_effects(true)
			, CONNECT_ONE_SHOT)
		else:
			SoundManager.set_night_music_effects(false)
	if SoundManager and SoundManager.has_method("set_night_ambience"):
		SoundManager.set_night_ambience(night_now and outdoor_scene)

	# Fire the gated story cutscene ON the freshly-built map (see top-of-function note) — director owns state/locks from here; finish path light-resumes via _resume_exploration_after_cutscene.
	_get_battle_preloader().keep_party(_party_job_ids())
	if pending_story_cutscene != "":
		_play_story_cutscene(pending_story_cutscene)
	else:
		PartyPop.on_map_ready(_current_map_id, exploration_scene)  # in-place party pops: post_battle / map_enter rows, and the region/tile watcher


## Day/night band-change fan-out — every consumer guarded so fold order can't break boot.
func _on_time_of_day_changed(band: String) -> void:
	var night: bool = band == "night"
	# Battle music stays full-energy — night falling mid-fight read as a random volume drop (struktured 2026-07-17); _start_exploration re-syncs on return.
	if SoundManager and SoundManager.has_method("set_night_music_effects") and current_state != LoopState.BATTLE:
		SoundManager.set_night_music_effects(night)


## Post-cutscene resume: the scene is already live under the cutscene (built pre-play since 2026-07-16) — just unlock. Full rebuild only when the cutscene tore scenes down (battle-step duels) or a battle owns the screen.
## Puts the companion behind the player on the live map once he has joined. Safe to call again: one per scene.
func _refresh_companion_follower() -> void:
	if _exploration_scene != null and is_instance_valid(_exploration_scene):
		CompanionFollower.attach_if_joined(_exploration_scene)


func _take_pending_spotlight_loss_exit() -> bool:
	var choice: String = _spotlight_loss_exit
	_spotlight_loss_exit = ""
	if choice == "continue":
		await _continue_from_most_recent_save()
		return true
	if choice == "title":
		await _game_over_to_title()
		return true
	return false


## A map's own save is refused while its arrival scene plays (Harmonia's conscription), so the first save came only from the timer; take it when the party walks again.
func _save_once_the_scene_is_over() -> void:
	for i in SCENE_END_SAVE_FRAMES:
		if current_state == LoopState.EXPLORATION:
			break
		await get_tree().process_frame
	if current_state == LoopState.EXPLORATION and SaveSystem and SaveSystem.has_method("auto_save"):
		SaveSystem.auto_save()


func _resume_exploration_after_cutscene() -> void:
	# A spotlight "Return to last save" / Title waits until the director has finished tearing down.
	if await _take_pending_spotlight_loss_exit():
		return
	_cutscene_cooldown = false  # consume — the old rebuild path consumed it at _start_exploration's top
	# Deferred spotlight-unlock toast: per-job dedupe key so bard/mage/etc each get their moment (the shared key only ever fired once per save)
	if _pending_spotlight_unlock_toast != "":
		TutorialHints.show(self, "spotlight_unlock", "spotlight_unlock_" + _pending_spotlight_unlock_toast)
		_pending_spotlight_unlock_toast = ""
	if _exploration_scene and is_instance_valid(_exploration_scene) \
			and current_state != LoopState.BATTLE:
		current_state = LoopState.EXPLORATION
		InputLockManager.pop_all()
		Engine.time_scale = 1.0
		_ensure_party_chat_indicator()
		return
	_start_exploration()


## The restored tile can be the stair, the gate, or a puzzle portal the fight started on. Those sensors fire with no input, so arm the latches a floor-change already uses and let that one overlap pass.
func _swallow_return_tile_triggers(scene: Node, body: Node2D) -> void:
	if scene == null or not is_instance_valid(scene) or body == null or not is_instance_valid(body):
		return
	var hold_stairs := false
	var areas: Array[Area2D] = []
	_collect_areas(scene, areas)
	var point: Vector2 = body.global_position
	for area in areas:
		if not is_instance_valid(area) or area.is_queued_for_deletion():
			continue
		if not _return_point_in_area(area, point):
			continue
		if area is AreaTransition and not (area as AreaTransition).require_interaction:
			(area as AreaTransition)._triggered = true
		elif str(area.name) == "StairsUp" or str(area.name) == "StairsDown" or str(area.name).begins_with("Portal_"):
			hold_stairs = true
	if not hold_stairs or not ("_transitioning" in scene):
		return
	scene._transitioning = true
	var tree := scene.get_tree()
	if tree == null:
		scene._transitioning = false
		return
	# The enter signal is deferred to idle, after physics_frame. Stay latched through that idle.
	for _i in 4:
		await tree.physics_frame
	await tree.process_frame
	if is_instance_valid(scene):
		scene._transitioning = false


func _collect_areas(node: Node, into: Array[Area2D]) -> void:
	for child in node.get_children():
		if child is Area2D:
			into.append(child)
		_collect_areas(child, into)


func _return_point_in_area(area: Area2D, point: Vector2) -> bool:
	for child in area.get_children():
		if child is CollisionShape2D and child.shape is RectangleShape2D:
			var half: Vector2 = (child.shape as RectangleShape2D).size * 0.5
			var centre: Vector2 = area.global_position + (child as Node2D).position
			var d: Vector2 = point - centre
			return absf(d.x) < half.x and absf(d.y) < half.y
	return false


## A deep-floor fight's tile is only valid on that floor. Boss-clear rebuilds open floor 1 and must keep the entrance.
func _saved_tile_is_on_opened_floor(scene: Node) -> bool:
	# A save from before a cave was rebuilt holds a tile on a map that no longer exists (#1379).
	if _position_layout > 0 and scene != null and "layout_version" in scene and int(scene.layout_version) != _position_layout:
		return false
	if _position_floor <= 1:
		return true
	if scene == null or not ("current_floor" in scene):
		return true
	return int(scene.current_floor) == _position_floor


## A loaded tile carries the floor and cave layout it was saved on, so a cave that opens elsewhere drops it (#1379).
func _tag_loaded_tile(map_id: String, constants: Dictionary) -> void:
	var floor_key := map_id + "_floor"
	_position_floor = int(constants.get(floor_key, 0)) if map_id != "" else 0
	_position_layout = int(constants.get(map_id + "_layout_version", 1)) if constants.has(floor_key) else 0


func _stamp_return_floor(scene: Node) -> void:
	_position_layout = 0
	if scene != null and ("current_floor" in scene):
		_position_floor = int(scene.current_floor)
	else:
		_position_floor = 0


## Returns the tile to apply, or ZERO when it belongs to a floor this rebuild did not open. Either way the latch is spent.
func _consume_return_tile(scene: Node) -> Vector2:
	var restored: Vector2 = _player_position
	var on_floor: bool = _saved_tile_is_on_opened_floor(scene)
	_player_position = Vector2.ZERO
	_position_floor = 0
	_position_layout = 0
	if restored == Vector2.ZERO or not on_floor:
		if not on_floor:
			print("[POSITION] Dropped return tile %s — the cave opened on a different floor" % restored)
		return Vector2.ZERO
	return restored


func _return_to_exploration(force_battle_teardown: bool = false) -> void:
	"""Return to exploration after battle"""
	_end_chain()
	# Reset engine time scale to normal (battle speed shouldn't affect overworld)
	Engine.time_scale = 1.0

	# Keep same map, restore player to saved position
	await _start_exploration(force_battle_teardown)

	# Restore player position after scene is fully set up. _start_exploration already consumed the latch; this covers a return that still holds one.
	if _player_position != Vector2.ZERO and _exploration_scene:
		var player = _exploration_scene.get("player")
		var restored_tile: Vector2 = _consume_return_tile(_exploration_scene)
		_player_position = Vector2.ZERO
		if player == null:
			push_warning("[POSITION] Could not get player from scene")
		elif restored_tile != Vector2.ZERO:
			player.position = restored_tile
			print("[POSITION] Restored player to: %s" % restored_tile)
			await _swallow_return_tile_triggers(_exploration_scene, player)
	else:
		_player_position = Vector2.ZERO
		_position_floor = 0
		_position_layout = 0


## Reads a fight's files on worker threads while its transition plays; on the TV it also keeps the party's strips between fights.
var _battle_preloader: Node = null


func _get_battle_preloader() -> Node:
	if _battle_preloader == null or not is_instance_valid(_battle_preloader):
		_battle_preloader = load("res://src/battle/BattlePreloader.gd").new()
		_battle_preloader.name = "BattlePreloader"
		add_child(_battle_preloader)
	return _battle_preloader


## The catalog species of each enemy in an encounter, elites and re-levelled spawns included.
static func enemy_base_ids(enemies: Array) -> Array:
	var out: Array = []
	for enemy in enemies:
		var id: String = str(enemy.get("type", enemy.get("id", ""))) if enemy is Dictionary else str(enemy)
		if EncounterSystem != null:
			id = EncounterSystem.spawn_base_id(id).trim_suffix(str(EncounterSystem.ELITE_SUFFIX))
		if id != "":
			out.append(id)
	return out


## The jobs whose sheets the next battle will draw, one entry each.
func _party_job_ids() -> Array:
	var out: Array = []
	for member in party:
		if is_instance_valid(member):
			var job_id: String = str(member.job.get("id", "fighter")) if member.job else "fighter"
			if not out.has(job_id):
				out.append(job_id)
	return out


## Mirrors the early returns below, plus the world_transition suppress inside _start_battle_async. MimicChest will not spend itself when this is true.
func battle_trigger_would_be_dropped() -> bool:
	if current_state != LoopState.EXPLORATION:
		return true
	if _overworld_menu and is_instance_valid(_overworld_menu):
		return true
	if _autogrind_ui_open():
		return true
	if _autobattle_editor and is_instance_valid(_autobattle_editor):
		return true
	if _battle_transition_starting:
		return true
	if _transition_in_progress:
		return true
	if InputLockManager and InputLockManager.has_lock("world_transition"):
		return true
	return false


func _on_exploration_battle_triggered(enemies: Array, terrain: String = "") -> void:
	"""Handle battle triggered from exploration"""
	print("[GAMELOOP] _on_exploration_battle_triggered called! state=%s enemies=%s" % [current_state, enemies])
	# Guard against battle triggers during non-exploration states
	if current_state != LoopState.EXPLORATION:
		print("[GAMELOOP] BLOCKED — state is %s, not EXPLORATION" % current_state)
		return
	# Guard against battles while menus/UIs are open
	if _overworld_menu and is_instance_valid(_overworld_menu):
		print("[GAMELOOP] BLOCKED — overworld menu is open")
		return
	if _autogrind_ui_open():
		print("[GAMELOOP] BLOCKED — autogrind UI is open")
		return
	if _autogrind_ui and is_instance_valid(_autogrind_ui) and not _is_autogrinding:
		# struktured 2026-09-06 (Suburbia): a HIDDEN console outlived its grind and this guard read
		# "exists" as "open" — 33 BLOCKED lines, no encounter could start. Heal it instead of blocking.
		push_warning("[GAMELOOP] autogrind console lingered hidden with no grind — freeing it")
		_on_autogrind_ui_closed()
	# 2026-08-17 wedge: battle ended under an OPEN autobattle editor, exploration rebuilt live,
	# roamers re-triggered battles beneath it — twice, racing transitions. Third sibling of the
	# menu/autogrind guards above.
	if _autobattle_editor and is_instance_valid(_autobattle_editor):
		print("[GAMELOOP] BLOCKED — autobattle editor is open")
		return
	if _battle_transition_starting:
		print("[GAMELOOP] BLOCKED — a battle transition is already starting (double-commence guard)")
		return
	# struktured 2026-11-01: a grind that ended in a wipe left him on the field all-KO, and the next touch started a chain he lost instantly.
	if not _party_can_fight():
		print("[GAMELOOP] BLOCKED — no party member is standing; an encounter now would be an instant defeat")
		return
	# 2026-07-14: reciprocal mutex against _on_area_transition. If the player is mid-scene-load (walked into a village) and an encounter fires the same frame, drop the encounter — the transition owns the scene state.
	if _transition_in_progress:
		print("[GAMELOOP] BLOCKED — area transition in flight, dropping encounter")
		return

	# Dead-stop player during transition; _enter_battle_state releases it once BATTLE owns movement.
	if InputLockManager:
		InputLockManager.push_lock("encounter_transition")
	_battle_transition_starting = true
	_arm_battle_commence_watchdog()
	enemies = _begin_chain(enemies)

	# LoopState.BATTLE blocks player movement — set in _start_battle_async after transition.
	# Do NOT set it here — transition needs EXPLORATION state to render the screenshot.

	# NOTE: Do NOT hide the exploration scene here — BattleTransition needs one rendered
	# frame to capture the overworld screenshot. We hide it at transition_midpoint instead,
	# right before instantiating the battle scene behind the overlay.

	# Save terrain for battle background
	if terrain != "":
		_current_terrain = terrain
	else:
		# Infer terrain from map if not provided
		_current_terrain = _get_terrain_for_map(_current_map_id)
	print("[TERRAIN] Battle terrain: %s" % _current_terrain)

	# Save player position and cave floor before battle
	if _exploration_scene:
		var player = _exploration_scene.get("player")
		if player:
			_player_position = player.position
			_stamp_return_floor(_exploration_scene)
			print("[POSITION] Saved player at: %s" % _player_position)
			# Movement blocked by LoopState.BATTLE — no manual freeze needed

		# Save current floor if in cave (any multi-floor dungeon)
		if "current_floor" in _exploration_scene:
			_current_cave_floor = _exploration_scene.current_floor
			print("[CAVE] Saved floor: %d" % _current_cave_floor)

	# Extract enemy types for transition visual
	var enemy_types: Array = []
	for enemy in enemies:
		if enemy is Dictionary:
			var enemy_type = enemy.get("name", enemy.get("type", enemy.get("id", "unknown")))
			enemy_types.append(enemy_type)
		elif enemy is String:
			# Boss/specific enemy is passed as string ID
			enemy_types.append(enemy)

	print("[GAMELOOP] Battle triggered with enemies: %s" % [enemies])

	if BattleTransition:
		print("[GAMELOOP] Starting battle transition")

		# Every file the battle reads starts loading now, on worker threads, so the animation is not spent waiting to begin.
		var preloader := _get_battle_preloader()
		preloader.ready_fight(_party_job_ids(), enemy_base_ids(enemies), _current_terrain, _current_map_id,
			SoundManager._get_current_world_suffix() if SoundManager else "medieval")

		# Run the transition effect (captures screen, plays animation, ends on black)
		BattleTransition.field_covered.connect(_rest_covered_field, CONNECT_ONE_SHOT)
		await BattleTransition.play_battle_transition(enemy_types, _encounter_place(), _has_boss(enemies))
		if BattleTransition.field_covered.is_connected(_rest_covered_field):
			BattleTransition.field_covered.disconnect(_rest_covered_field)
		print("[GAMELOOP] Battle transition effect complete")

		# hide AFTER the transition captured its screenshot of the scene
		_hide_exploration_scenes()

		# Load battle scene (uses preloaded resource, always available)
		await preloader.settled()
		if not await _start_battle_async(enemies, true):
			_wake_covered_field()
		_let_go_of_covered_field()
		preloader.release_fight()
		print("[GAMELOOP] Battle started")

		# Reveal the battle scene
		await BattleTransition.fade_out()
		print("[GAMELOOP] Fade out complete - battle should be visible")
	else:
		# No transition — load battle directly
		await _start_battle_async(enemies, true)



## What the transition took off the field's hands, so a dropped encounter can give it back: its CanvasLayers, and its ground with where it lay.
var _covered_layers: Array[CanvasLayer] = []
var _covered_ground: Array[Array] = []


## The frozen picture hides the field, so it stops drawing (Mode 7 is a CanvasLayer, which hiding the scene never reached) and its ground leaves the tree under the flash.
func _rest_covered_field() -> void:
	_covered_layers.clear()
	_covered_ground.clear()
	if _exploration_scene == null or not is_instance_valid(_exploration_scene):
		return
	for node in _exploration_scene.find_children("*", "CanvasLayer", true, false):
		if (node as CanvasLayer).visible:
			(node as CanvasLayer).visible = false
			_covered_layers.append(node)
	_exploration_scene.visible = false
	_exploration_scene.process_mode = Node.PROCESS_MODE_DISABLED
	for ground in _exploration_scene.find_children("*", "TileMapLayer", true, false):
		if ground.get_script() == null and ground.get_child_count() == 0:
			_covered_ground.append([ground, ground.get_parent(), ground.get_index()])
			ground.get_parent().remove_child(ground)


func _wake_covered_field() -> void:
	for layer in _covered_layers:
		if is_instance_valid(layer):
			layer.visible = true
	_covered_ground.reverse()
	for entry in _covered_ground:
		if is_instance_valid(entry[1]):
			entry[1].add_child(entry[0])
			entry[1].move_child(entry[0], entry[2])
	_covered_ground.clear()
	if _exploration_scene != null and is_instance_valid(_exploration_scene):
		_exploration_scene.visible = true
		_exploration_scene.process_mode = Node.PROCESS_MODE_INHERIT


## The battle is on, so the ground is not coming back. Out of the tree it is plain memory, and letting go of 14,000 cells is a worker's job.
func _let_go_of_covered_field() -> void:
	_covered_layers.clear()
	for entry in _covered_ground:
		var ground: Node = entry[0]
		if not is_instance_valid(ground):
			continue
		if OS.has_feature("web"):
			ground.free()
		else:
			WorkerThreadPool.add_task(ground.free, false, "free the field's ground")
	_covered_ground.clear()


## Which look the way into a battle takes: a map with floors is a dungeon, whatever its ground is called.
func _encounter_place() -> String:
	var floors: bool = _exploration_scene != null and is_instance_valid(_exploration_scene) and "current_floor" in _exploration_scene
	return "dungeon" if floors or _current_terrain.contains("cave") or _current_terrain == "dungeon" else "field"


## A monsters.json boss or miniboss. A field elite is neither: it keeps the field's look.
static func _has_boss(enemies: Array) -> bool:
	for id in enemy_base_ids(enemies):
		var record: Variant = EncounterSystem.monster_database.get(id, {}) if EncounterSystem else {}
		if record is Dictionary and (bool(record.get("boss", false)) or bool(record.get("miniboss", false))):
			return true
	return false


## True when at least one party member can fight. An encounter (or a chain) never starts against an all-KO party.
func _party_can_fight() -> bool:
	for m in party:
		if m is Combatant and is_instance_valid(m) and m.is_alive and m.current_hp > 0:
			return true
	return party.is_empty()


## struktured 2026-10-31: alerted roamers near a touch join it -- one battle if they fit, else back-to-back. Returns battle one.
func _begin_chain(leader: Array) -> Array:
	_end_chain()
	var spawner: Node = _exploration_scene.get("monster_spawner") if _exploration_scene and is_instance_valid(_exploration_scene) else null
	var joiners: Array = spawner.take_chain_joiners() if spawner and is_instance_valid(spawner) and spawner.has_method("take_chain_joiners") else []
	if joiners.is_empty() or not leader.all(func(e): return e is String):
		return leader
	_chain_links = MonsterSpawner.pack_chain([leader] + joiners)
	if _chain_links.is_empty():
		return leader
	_chain_total = _chain_links.size()
	print("[CHAIN] %d group(s) in %d battle(s): %s" % [1 + joiners.size(), _chain_links.size(), str(_chain_links)])
	return _next_chain_link()


## Pops the next battle off the chain and counts its groups as engaged; the enemies are its groups flattened.
func _next_chain_link() -> Array:
	var link: Array = _chain_links.pop_front()
	_chain_engaged += link.size()
	_chain_index += 1
	var enemies: Array = []
	for g in link:
		enemies.append_array(g)
	return enemies


## What the next battle needs to know about its chain: groups engaged for the rewards, link N of M for the banner and tag.
func _publish_chain_to_battle() -> void:
	BattleManager.chain_groups = maxi(_chain_engaged, 1)
	BattleManager.chain_link = _chain_index if _chain_total > 1 else 0
	BattleManager.chain_total = _chain_total if _chain_total > 1 else 0


func _end_chain() -> void:
	_chain_links = []
	_chain_engaged = 0
	_chain_total = 0
	_chain_index = 0


## The next link starts from the victory screen: iris-close, swap the battle, iris-open. One victory screen per link.
func _continue_chain() -> void:
	var enemies: Array = _next_chain_link()
	print("[CHAIN] next battle: %s (%d group(s) engaged)" % [str(enemies), _chain_engaged])
	await _show_chain_card(BattleManager.apply_chain_breather(party) if BattleManager else {})
	if BattleTransition:
		await BattleTransition.play_exit_transition(true)
	if not await _start_battle_async(enemies, true):
		_end_chain()
		await _return_to_exploration()
		if BattleTransition:
			await BattleTransition.reveal_exploration()
		return
	if BattleTransition:
		await BattleTransition.fade_out()


## The beat between links (struktured: "no warning, no preamble"): who is coming, which link, what the breather gave.
func _show_chain_card(restored: Dictionary) -> void:
	if not is_inside_tree():
		return  ## a card outside the tree never ticks, and waiting on it would hang the chain
	var card := ChainCard.new()
	card.name = "ChainCard"
	card.hold_sec = chain_card_seconds
	card.title_text = ChainCard.title_for(_chain_index, _chain_total)
	card.detail_text = ChainCard.detail_for(restored)
	add_child(card)
	if SoundManager and SoundManager._sfx_manifest.has("chain_next"):
		SoundManager.play_ui("chain_next")
	await card.finished
	card.queue_free()


## Scenes hide via three routes because they parent three ways: tracked ref, MapSystem (/root), or directly under GameLoop
func _hide_exploration_scenes() -> void:
	var hidden_names: Array = []
	if _exploration_scene and is_instance_valid(_exploration_scene):
		_exploration_scene.visible = false
		hidden_names.append(_exploration_scene.name)
	if MapSystem and "current_map" in MapSystem and MapSystem.current_map \
			and is_instance_valid(MapSystem.current_map):
		MapSystem.current_map.visible = false
		hidden_names.append("map:" + str(MapSystem.current_map.name))
	for child in get_children():
		if child is Node2D and not child.name.begins_with("BattleScene"):
			child.visible = false
			hidden_names.append(str(child.name))
	print("[GAMELOOP] Exploration hidden — %d scene(s): %s" % [hidden_names.size(), str(hidden_names)])


## Adopt a monsters.json win_condition for any battle whose enemies are
## known by id. Never overwrites an already-set condition, so the
## step-beats-data precedence start_solo_battle established is preserved
## rather than re-litigated here. First authored condition wins — a
## multi-enemy fight with two of them is an authoring error, not a
## runtime decision, and the source-agreement ratchet is where that lives.
func _adopt_monster_win_condition(enemy_ids: Array) -> void:
	if BattleManager == null or not BattleManager._win_condition.is_empty():
		return
	if EncounterSystem == null:
		return
	for eid in enemy_ids:
		var key: String = str(eid)
		if not EncounterSystem.monster_database.has(key):
			continue
		var wc: Variant = (EncounterSystem.monster_database[key] as Dictionary).get("win_condition", {})
		if wc is Dictionary and not (wc as Dictionary).is_empty():
			BattleManager.set_duel_terms((wc as Dictionary).duplicate())
			print("[BATTLE] win_condition adopted from monsters.json (%s): %s" % [key, str(wc)])
			return


## BATTLE takes over from the encounter's dead-stop: state now blocks movement and owns the mutex vs area transitions,
## so 'encounter_transition' goes here. A chain never passes _start_exploration's pop_all, and the lock was reaped stale.
func _enter_battle_state() -> void:
	current_state = LoopState.BATTLE
	_battle_transition_starting = false
	if InputLockManager:
		InputLockManager.pop_lock("encounter_transition")


## Returns false when battle entry was SUPPRESSED — no battle started, so nothing downstream
## should wait on a battle signal. start_solo_battle awaited one that has a single emitter inside
## _on_battle_ended, which cannot run if no battle began.
func _start_battle_async(specific_enemies: Array = [], is_encounter: bool = false) -> bool:
	"""Start battle using async-loaded scene"""
	# Mid-dissolve battle kills the transition tween -> emit never runs (2026-08-08 stuck class): drop the unearned encounter, clear the mutex.
	if InputLockManager and InputLockManager.has_lock("world_transition"):
		_battle_transition_starting = false
		push_warning("[BATTLE] entry suppressed — world transition mid-dissolve; encounter dropped")
		return false
	## A retried fight used to keep the game-over bed through the intro, until
	## BattleScene started the battle theme after "Battle commenced!". Measured
	## 2026-11-29 on a Cave Rat King wipe then Retry: game_over was still
	## looping at "Cave Rat King appeared!" (manifest loop=true, 97s). Every
	## battle entry funnels through here, so a diegetic retry and a normal
	## GameOverScreen Retry are both covered. Spotlight duels never start
	## game_over, so this is a no-op there. Area / boss beds are left alone
	## so a first fight can still carry the field theme through its intro.
	if SoundManager and SoundManager.has_method("stop_if_current"):
		SoundManager.stop_if_current("game_over")
	_enter_battle_state()
	if _day_night_overlay:
		_day_night_overlay.set_outdoor(false)  # battle owns the canvas; _start_exploration recomputes on return
	# Battle audio is mood-exempt: strip the night hush + crickets for the fight
	if SoundManager and SoundManager.has_method("set_night_music_effects"):
		SoundManager.set_night_music_effects(false)
	if SoundManager and SoundManager.has_method("set_night_ambience"):
		SoundManager.set_night_ambience(false)
	_remove_party_chat_indicator()
	# every battle-entry path funnels through here — sweep once, not per call site
	_hide_exploration_scenes()

	if BattleManager:
		_publish_chain_to_battle()
	# Save battle config for retry
	_last_battle_enemies = specific_enemies.duplicate()
	_last_battle_is_encounter = is_encounter

	# W6 (msg 3225): let a monsters.json-authored win_condition reach NORMAL
	# battles, not just Spotlight Duels. Before this, _win_condition was set
	# only inside start_solo_battle — so a win_condition on a monster fought
	# as a regular encounter was data with no reader. Fills only an EMPTY
	# condition, so start_solo_battle's step override (set just before it
	# calls us) still outranks the data exactly as before.
	_adopt_monster_win_condition(specific_enemies)

	# Remove old scene
	if current_scene and is_instance_valid(current_scene):
		current_scene.queue_free()
		await current_scene.tree_exited

	# Clear stale exploration reference (scene is freed)
	_exploration_scene = null

	# Reset viewport camera to prevent exploration zoom from contaminating battle
	var viewport = get_viewport()
	if viewport:
		var cam = viewport.get_camera_2d()
		if cam and is_instance_valid(cam):
			cam.zoom = Vector2(1.0, 1.0)

	# Extract enemy IDs from mixed formats (String or Dict)
	var enemy_ids: Array = []
	for entry in specific_enemies:
		if entry is String:
			enemy_ids.append(entry)
		elif entry is Dictionary:
			enemy_ids.append(entry.get("type", entry.get("id", "slime")))

	var has_enemies = enemy_ids.size() > 0

	# Check if this is a miniboss battle (every 3rd battle), but not if forced enemies
	var is_miniboss_battle = not has_enemies and (battles_won + 1) % 3 == 0 and battles_won > 0

	# Use preloaded battle scene (always available, no race conditions)
	var battle_scene = battle_scene_res().instantiate()

	# Set flags and party BEFORE adding to tree (since _ready() uses these)
	battle_scene.managed_by_game_loop = true
	battle_scene.set_party(party)

	## The rare Hero Mimics carry their stats INLINE (copied from the party) and have no monsters.json id, so routed as ids they were
	## dropped ("Unknown encounter enemy ID: hero_mimic") and the fight fell back to default monsters. Hand the data itself over.
	if is_encounter and has_enemies and specific_enemies.all(func(e): return e is Dictionary and bool(e.get("is_mimic", false))):
		battle_scene.autogrind_enemy_data = specific_enemies.duplicate(true)
		for k in battle_scene.autogrind_enemy_data.size():
			battle_scene.autogrind_enemy_data[k]["id"] = "hero_mimic_%d" % k  # each is its own copy: no lettered duplicate suffix

	# The place this fight comes from: a boss fight by its boss, anything else by the map
	battle_scene.set_backdrop_source(str(enemy_ids[0]) if has_enemies and not is_encounter else _current_map_id)
	# Route enemies to the correct BattleScene property
	if has_enemies and is_encounter:
		# Random encounter from exploration — use encounter_enemies path
		battle_scene.encounter_enemies = enemy_ids
		print("[ENCOUNTER] Spawning encounter enemies: %s" % [enemy_ids])
		battle_scene.set_terrain(_current_terrain)
	elif has_enemies:
		# Boss/scripted battle — use forced_enemies path
		battle_scene.forced_enemies = enemy_ids
		print("[BOSS] Forcing specific enemies: %s" % [enemy_ids])
		battle_scene.set_terrain(boss_terrain_for(enemy_ids))
	elif is_miniboss_battle:
		battle_scene.force_miniboss = true
		print("[MINIBOSS] Battle %d - A miniboss approaches!" % (battles_won + 1))
		battle_scene.set_terrain(_current_terrain)
	else:
		# Regular battle - use current terrain
		battle_scene.set_terrain(_current_terrain)

	add_child(battle_scene)
	current_scene = battle_scene

	# Wait for battle scene to be fully ready before proceeding
	await get_tree().process_frame
	print("[GAMELOOP] BattleScene added - visible: %s, in tree: %s, parent: %s" % [battle_scene.visible, battle_scene.is_inside_tree(), battle_scene.get_parent().name])

	# Connect to battle end
	BattleManager.battle_ended.connect(_on_battle_ended, CONNECT_ONE_SHOT)
	return true


## The live exploration scene, or null when none is loaded. Used by field item gates
## that need the current dungeon's exit and floor without reaching into a private var.
func get_exploration_scene() -> Node:
	return _exploration_scene


## True while a story cutscene holds the input lock — dungeon-escape items refuse then.
func is_story_sequence_locked() -> bool:
	return InputLockManager != null and InputLockManager.has_lock("cutscene")


## Consume already happened at the field menu. Clear the saved floor the same way
## walking out the entrance stairs does, close the field menu, and fade to that
## dungeon's overworld door with the existing area-transition path.
func escape_current_dungeon() -> bool:
	var dest: Dictionary = ItemSystem.dungeon_escape_destination(_exploration_scene) if ItemSystem else {}
	if dest.is_empty():
		return false
	ItemSystem.clear_dungeon_floor_on_exit(_exploration_scene)
	_teleport_transition_pending = true
	_teardown_overworld_menu_widget()
	_on_area_transition(str(dest.get("map", "")), str(dest.get("spawn", "")))
	if SoundManager and SoundManager._current_music == "menu":
		var after: String = _derive_current_scene_music_key()
		if after != "":
			SoundManager.play_area_music(after)
	return true


func _on_teleport_requested(target_map: String, spawn_point: String) -> void:
	"""Handle debug teleport from overworld menu"""
	_teleport_transition_pending = true
	# Teardown widget only — the scene is about to be replaced by the transition, so resuming the OLD exploration briefly would just let the player move for one frame before it's freed. Same class as the autobattle/autogrind menu-action paths.
	_teardown_overworld_menu_widget()
	# Then transition
	_on_area_transition(target_map, spawn_point)
	## bug 2801's invariant still holds: suppressing the restore above must not let the MENU bed bleed if
	## the transition refused (re-entry) and therefore set no music of its own.
	if SoundManager and SoundManager._current_music == "menu":
		var after: String = _derive_current_scene_music_key()
		if after != "":
			SoundManager.play_area_music(after)


func _on_settings_teleport_requested(target_map: String, spawn_point: String) -> void:
	"""Handle debug teleport from settings menu.
	The settings_menu emits `closed` BEFORE `teleport_requested` (see
	SettingsMenu._on_teleport_chosen) so its CanvasLayer is already
	queue-freed by the time we arrive here. We just need to fire the
	transition. Mirrors _on_teleport_requested but skips the overworld-
	menu close path."""
	if _exploration_scene and _exploration_scene.has_method("resume"):
		_exploration_scene.resume()
	_on_area_transition(target_map, spawn_point)


## ⛔ THE 14 RAW `await <tween>.finished` CALLS BELOW ARE DELIBERATE. Do NOT swap them for
## BattleTransition._await_tween_safe — triaged 2026-09-18, all 14, and the helper buys nothing
## here while adding a 6s ceiling to paths that cannot hang.
## The 2026-09-06 spider wedge is real and the helper is the right fix FOR ITS FILE: those tweens
## target battle and monster nodes, which are shared, transient, and freeable by a concurrent
## _cleanup_effects from a second transition.
## These target either _area_fade_rect — created once at :381 and freed nowhere — or nodes created
## INSIDE the transition function, which are freed by the cleanup at the end of
## _on_area_transition, after every await has returned. And a second transition cannot exist to
## free them early: _on_area_transition refuses re-entry on _transition_in_progress and arms
## _arm_transition_watchdog on the next line.
## The question is what the tween TARGETS, not whether the call looks the same.


func _area_fade_to_black() -> void:
	"""Fade the area-transition overlay to opaque black (0.3s). Generic fallback."""
	if not _area_fade_rect:
		return
	var tween = create_tween()
	tween.tween_property(_area_fade_rect, "modulate:a", 1.0, 0.3)
	await tween.finished


func _area_fade_from_black() -> void:
	"""Fade the area-transition overlay back to transparent (0.3s). Generic fallback."""
	if not _area_fade_rect:
		return
	var tween = create_tween()
	tween.tween_property(_area_fade_rect, "modulate:a", 0.0, 0.3)
	await tween.finished


## Interior map_ids — stepping into one of these should use the
## quick interior transition, not the dramatic "Arriving at..." wipe
## meant for entering a new village from the overworld.
const INTERIOR_MAP_IDS: PackedStringArray = [
	"harmonia_chapel", "harmonia_library", "tavern_interior",
	"eldertree_hollow", "frosthold_warden_hut", "sandrift_glassmaker",
	"grimhollow_witch_hut", "ironhaven_watchtower",
	"maple_heights_arcade", "brasston_clockwork_loft",
	"rivet_row_union_hall", "node_prime_daemon_lounge",
	"vertex_threshold",
	# W2 quest interiors (forms_in_triplicate / relocated / fine_print).
	"maple_community_center", "enrichment_annex",
	# Generic village-scene interiors reused across all 11 villages —
	# routed by VillageInn / VillageShop's transition_triggered emission.
	"inn_interior",
	"shop_interior_item", "shop_interior_black_magic",
	"shop_interior_white_magic", "shop_interior_blacksmith",
	# Dedicated forge-experience scene (atmospheric, not the shop UI).
	"blacksmith_interior",
	# Scriptura capital-district interiors (Guild + bookshop).
	"scriptura_guild", "scriptura_bookshop",
	# Village-interior expansion: Cartographer's Attic (Harmonia PPP building)
	# + the Grafting House (Eldertree GGG garden) + the Strike Registry
	# (Ironhaven MMM building).
	"harmonia_cartographer", "eldertree_grafting_house", "ironhaven_strike_registry",
	"frosthold_meltwater_clock", "sandrift_rain_ledger", "grimhollow_lantern_debt",
	"maple_garage_sale", "brasston_redundancy_archive", "rivet_row_incident_board",
	"node_prime_cache",
]


func _get_transition_type(map_id: String) -> String:
	"""Classify destination into interior, cave, village, overworld, or generic."""
	if map_id in INTERIOR_MAP_IDS:
		return "interior"
	var t = map_id.to_lower()
	if "cave" in t or "dungeon" in t:
		return "cave"
	if "village" in t or "town" in t or "heights" in t or "row" in t \
			or "prime" in t or "vertex" in t or "brasston" in t \
			or "harmonia" in t or "tavern" in t or "frosthold" in t \
			or "eldertree" in t or "grimhollow" in t or "sandrift" in t \
			or "ironhaven" in t or "scriptura_plaza" in t:
		return "village"
	if "overworld" in t or t == "overworld":
		return "overworld"
	return "generic"


## Same lookup the save slot uses, so the banner and the slot cannot disagree.
func _get_location_display_name(map_id: String) -> String:
	return SaveSystem.location_display_name(map_id)


func _make_location_label(text: String, layer: CanvasLayer) -> Label:
	"""Create a centred location-name label styled to the game aesthetic."""
	var lbl = Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.add_theme_font_size_override("font_size", TextScale.scaled(22))
	lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.78))
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	lbl.add_theme_constant_override("shadow_offset_x", 2)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	lbl.modulate.a = 0.0
	layer.add_child(lbl)
	return lbl


func _area_cave_transition_in(location_name: String) -> void:
	"""Stone-door slam effect: dim then two rects close from top and bottom."""
	if not _area_fade_rect or not _area_fade_layer:
		await _area_fade_to_black()
		return

	# door_close SFX layers under the stone-door slam animation (cowir-sfx msg 2165)
	if SoundManager:
		SoundManager.play_ui("door_close")

	var screen_size = get_viewport().get_visible_rect().size

	# Dim phase (0.25s)
	var dim_tween = create_tween()
	dim_tween.tween_property(_area_fade_rect, "modulate:a", 0.55, 0.25)
	await dim_tween.finished

	# Create top and bottom stone door rects
	var top_door = ColorRect.new()
	top_door.color = Color(0.08, 0.07, 0.09)
	top_door.size = Vector2(screen_size.x, screen_size.y * 0.5 + 4)
	top_door.position = Vector2(0, -screen_size.y * 0.5 - 4)
	_area_fade_layer.add_child(top_door)

	var bottom_door = ColorRect.new()
	bottom_door.color = Color(0.08, 0.07, 0.09)
	bottom_door.size = Vector2(screen_size.x, screen_size.y * 0.5 + 4)
	bottom_door.position = Vector2(0, screen_size.y)
	_area_fade_layer.add_child(bottom_door)

	# Door slam (0.35s) — ease in for weight
	var slam_tween = create_tween()
	slam_tween.set_parallel(true)
	slam_tween.tween_property(top_door, "position:y", 0.0, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	slam_tween.tween_property(bottom_door, "position:y", screen_size.y * 0.5, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	await slam_tween.finished

	# Snap base rect to full black so it covers when doors are removed later
	_area_fade_rect.modulate.a = 1.0

	# Location label fade in
	var lbl = _make_location_label("Entering " + location_name + "...", _area_fade_layer)
	var lbl_tween = create_tween()
	lbl_tween.tween_property(lbl, "modulate:a", 1.0, 0.2)
	await lbl_tween.finished
	await get_tree().create_timer(0.35).timeout

	# Clean up doors and label (base rect stays black)
	top_door.queue_free()
	bottom_door.queue_free()
	lbl.queue_free()


func _area_cave_transition_out() -> void:
	"""Stone doors open vertically to reveal the cave."""
	if not _area_fade_rect or not _area_fade_layer:
		await _area_fade_from_black()
		return

	var screen_size = get_viewport().get_visible_rect().size

	# Create doors starting in closed position
	var top_door = ColorRect.new()
	top_door.color = Color(0.08, 0.07, 0.09)
	top_door.size = Vector2(screen_size.x, screen_size.y * 0.5 + 4)
	top_door.position = Vector2(0, 0)
	_area_fade_layer.add_child(top_door)

	var bottom_door = ColorRect.new()
	bottom_door.color = Color(0.08, 0.07, 0.09)
	bottom_door.size = Vector2(screen_size.x, screen_size.y * 0.5 + 4)
	bottom_door.position = Vector2(0, screen_size.y * 0.5)
	_area_fade_layer.add_child(bottom_door)

	_area_fade_rect.modulate.a = 0.0  # Let doors carry the black

	# Open doors (0.45s) — ease out for smooth reveal
	var open_tween = create_tween()
	open_tween.set_parallel(true)
	open_tween.tween_property(top_door, "position:y", -screen_size.y * 0.5 - 4, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	open_tween.tween_property(bottom_door, "position:y", screen_size.y, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	await open_tween.finished

	top_door.queue_free()
	bottom_door.queue_free()


func _area_village_transition_in(location_name: String) -> void:
	"""Warm amber horizontal wipe left-to-right."""
	if not _area_fade_rect or not _area_fade_layer:
		await _area_fade_to_black()
		return

	var screen_size = get_viewport().get_visible_rect().size

	# Amber wipe bar — starts off-screen left
	var wipe = ColorRect.new()
	wipe.color = Color(0.72, 0.48, 0.12)
	wipe.size = Vector2(screen_size.x * 1.1, screen_size.y)
	wipe.position = Vector2(-screen_size.x * 1.1, 0)
	_area_fade_layer.add_child(wipe)

	# Trailing black fill that follows the wipe
	var fill = ColorRect.new()
	fill.color = Color(0.04, 0.03, 0.02)
	fill.size = Vector2(screen_size.x * 1.1, screen_size.y)
	fill.position = Vector2(-screen_size.x * 2.1, 0)
	_area_fade_layer.add_child(fill)

	_area_fade_rect.modulate.a = 0.0

	var wipe_tween = create_tween()
	wipe_tween.set_parallel(true)
	wipe_tween.tween_property(wipe, "position:x", screen_size.x, 0.5).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	wipe_tween.tween_property(fill, "position:x", 0.0, 0.5).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	await wipe_tween.finished

	# Snap base rect to full black, remove wipe bar
	_area_fade_rect.modulate.a = 1.0
	wipe.queue_free()
	fill.queue_free()

	# Show location label with animated dots
	var lbl = _make_location_label("Arriving at " + location_name + "...", _area_fade_layer)
	var lbl_tween = create_tween()
	lbl_tween.tween_property(lbl, "modulate:a", 1.0, 0.18)
	await lbl_tween.finished
	await get_tree().create_timer(0.38).timeout
	lbl.queue_free()


func _area_village_transition_out() -> void:
	"""Reverse amber wipe: right-to-left to reveal village."""
	if not _area_fade_rect or not _area_fade_layer:
		await _area_fade_from_black()
		return

	var screen_size = get_viewport().get_visible_rect().size

	var wipe = ColorRect.new()
	wipe.color = Color(0.72, 0.48, 0.12)
	wipe.size = Vector2(screen_size.x * 1.1, screen_size.y)
	wipe.position = Vector2(-screen_size.x * 0.05, 0)
	_area_fade_layer.add_child(wipe)

	_area_fade_rect.modulate.a = 0.0

	var wipe_tween = create_tween()
	wipe_tween.tween_property(wipe, "position:x", screen_size.x * 1.1, 0.5).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	await wipe_tween.finished

	wipe.queue_free()


func _area_interior_transition_in(location_name: String) -> void:
	"""Quick black fade with a subtle bottom-left room label. Distinct
	from the dramatic village wipe — the player is stepping into a
	small room within the village they already know, not arriving at
	a new town."""
	if not _area_fade_rect or not _area_fade_layer:
		await _area_fade_to_black()
		return

	# door_open SFX cues the interior threshold (cowir-sfx msg 2165); a village door that just animated already played its own cue
	var village_door: bool = _exploration_scene != null and is_instance_valid(_exploration_scene) and _exploration_scene.get("door_cue_played") == true
	if SoundManager and not village_door:
		SoundManager.play_ui("door_open")

	var fade_tween = create_tween()
	fade_tween.tween_property(_area_fade_rect, "modulate:a", 1.0, 0.20).set_ease(Tween.EASE_IN)
	await fade_tween.finished

	# Subtle small label in the lower-left — just the room name, no prefix.
	var lbl = Label.new()
	lbl.text = location_name
	var loc_px := TextScale.scaled(16)
	lbl.add_theme_font_size_override("font_size", loc_px)
	lbl.add_theme_color_override("font_color", Color(0.85, 0.80, 0.70))
	lbl.add_theme_color_override("font_shadow_color", Color.BLACK)
	lbl.add_theme_constant_override("shadow_offset_x", 1)
	lbl.add_theme_constant_override("shadow_offset_y", 1)
	lbl.position = Vector2(32, get_viewport().get_visible_rect().size.y - 56 - (_text_line_h(loc_px) - _text_line_h(16)))
	lbl.modulate.a = 0.0
	_area_fade_layer.add_child(lbl)
	var lbl_tween = create_tween()
	lbl_tween.tween_property(lbl, "modulate:a", 1.0, 0.12)
	await lbl_tween.finished
	await get_tree().create_timer(0.22).timeout
	lbl.queue_free()


func _area_interior_transition_out() -> void:
	"""Quick black fade-out to reveal the interior. ~half the duration
	of village fade — the room should feel close at hand."""
	if not _area_fade_rect or not _area_fade_layer:
		await _area_fade_from_black()
		return
	var fade_tween = create_tween()
	fade_tween.tween_property(_area_fade_rect, "modulate:a", 0.0, 0.18).set_ease(Tween.EASE_OUT)
	await fade_tween.finished


func _area_overworld_transition_in() -> void:
	"""Circular iris-out: screen shrinks to a point at center, hold black."""
	if not _area_fade_rect or not _area_fade_layer:
		await _area_fade_to_black()
		return

	# Use a shader-based approach via a SubViewport is complex; instead we approximate
	# an iris with radial segments drawn via a Control's _draw, using a tween on a
	# custom property. As a clean fallback we use a fast vignette fade instead.
	# True circle masking in Godot without shaders needs a CanvasItem shader or
	# a SubViewport which is too heavy for a transition. We use concentric rects
	# growing inward to approximate the iris closing.
	var screen_size = get_viewport().get_visible_rect().size
	var cx = screen_size.x * 0.5
	var cy = screen_size.y * 0.5

	# Four black rects collapsing toward center from all four sides
	# (no anchor preset on left_r — explicit size/position is correct,
	# and PRESET_FULL_RECT would fight the tween that animates size:x).
	var left_r = ColorRect.new()
	left_r.color = Color.BLACK
	left_r.size = Vector2(cx, screen_size.y)
	left_r.position = Vector2(0, 0)
	left_r.pivot_offset = Vector2(0, 0)

	var right_r = ColorRect.new()
	right_r.color = Color.BLACK
	right_r.size = Vector2(cx, screen_size.y)
	right_r.position = Vector2(screen_size.x, 0)

	var top_r = ColorRect.new()
	top_r.color = Color.BLACK
	top_r.size = Vector2(screen_size.x, cy)
	top_r.position = Vector2(0, 0)

	var bottom_r = ColorRect.new()
	bottom_r.color = Color.BLACK
	bottom_r.size = Vector2(screen_size.x, cy)
	bottom_r.position = Vector2(0, screen_size.y)

	for r in [left_r, right_r, top_r, bottom_r]:
		r.modulate.a = 0.0
		_area_fade_layer.add_child(r)

	_area_fade_rect.modulate.a = 0.0

	var dur = 0.5
	var iris_tween = create_tween()
	iris_tween.set_parallel(true)
	# Fade in all four and slide them inward simultaneously
	iris_tween.tween_property(left_r, "modulate:a", 1.0, dur * 0.3)
	iris_tween.tween_property(right_r, "modulate:a", 1.0, dur * 0.3)
	iris_tween.tween_property(top_r, "modulate:a", 1.0, dur * 0.3)
	iris_tween.tween_property(bottom_r, "modulate:a", 1.0, dur * 0.3)
	iris_tween.tween_property(left_r, "size:x", cx, dur).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	iris_tween.tween_property(right_r, "position:x", cx, dur).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	iris_tween.tween_property(top_r, "size:y", cy, dur).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	iris_tween.tween_property(bottom_r, "position:y", cy, dur).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	await iris_tween.finished

	# Snap full black, clean up rects
	_area_fade_rect.modulate.a = 1.0
	left_r.queue_free()
	right_r.queue_free()
	top_r.queue_free()
	bottom_r.queue_free()

	# Hold black briefly
	await get_tree().create_timer(0.2).timeout


func _area_overworld_transition_out() -> void:
	"""Iris opens from center revealing the overworld (0.5s)."""
	if not _area_fade_rect or not _area_fade_layer:
		await _area_fade_from_black()
		return

	var screen_size = get_viewport().get_visible_rect().size
	var cx = screen_size.x * 0.5
	var cy = screen_size.y * 0.5

	var left_r = ColorRect.new()
	left_r.color = Color.BLACK
	left_r.size = Vector2(cx, screen_size.y)
	left_r.position = Vector2(0, 0)

	var right_r = ColorRect.new()
	right_r.color = Color.BLACK
	right_r.size = Vector2(cx, screen_size.y)
	right_r.position = Vector2(cx, 0)

	var top_r = ColorRect.new()
	top_r.color = Color.BLACK
	top_r.size = Vector2(screen_size.x, cy)
	top_r.position = Vector2(0, 0)

	var bottom_r = ColorRect.new()
	bottom_r.color = Color.BLACK
	bottom_r.size = Vector2(screen_size.x, cy)
	bottom_r.position = Vector2(0, cy)

	for r in [left_r, right_r, top_r, bottom_r]:
		_area_fade_layer.add_child(r)

	_area_fade_rect.modulate.a = 0.0

	var dur = 0.5
	var iris_tween = create_tween()
	iris_tween.set_parallel(true)
	iris_tween.tween_property(left_r, "position:x", -cx, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	iris_tween.tween_property(right_r, "position:x", screen_size.x, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	iris_tween.tween_property(top_r, "position:y", -cy, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	iris_tween.tween_property(bottom_r, "position:y", screen_size.y, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	await iris_tween.finished

	left_r.queue_free()
	right_r.queue_free()
	top_r.queue_free()
	bottom_r.queue_free()


var _transition_in_progress: bool = false
var _battle_transition_starting: bool = false  # set by _on_exploration_battle_triggered — mutex against area transitions
## Chained encounters: the battles still to fight after this one (each an Array of groups), and the groups engaged so far.
var _chain_links: Array = []
var _chain_engaged: int = 0
## Battles in this chain and which one is on (1-based); 0/0 when no chain is running.
var _chain_total: int = 0
var _chain_index: int = 0
## Seconds the between-links card holds; tests shorten it.
var chain_card_seconds: float = ChainCard.HOLD_SEC
var _transition_wd_gen: int = 0  # generation token so a watchdog never fires on a LATER transition

## Wall-clock floor under the two no-expiry latches that can strand a session (2026-08-08: InputLockManager's 10s net covered the only gate that never needed one — nets grow where failure is FELT, not where it is severe). Mirrors the battle stall watchdog: gut hard-off, generation token, fires only if THIS transition is still latched, LOUD.
func _arm_transition_watchdog() -> void:
	for a in OS.get_cmdline_args():
		if "gut_cmdln" in a:
			return
	_transition_wd_gen += 1
	var gen: int = _transition_wd_gen
	get_tree().create_timer(20.0).timeout.connect(func() -> void:
		if _transition_in_progress and _transition_wd_gen == gen:
			push_error("[GAMELOOP] transition watchdog: latch held >20s — force-clearing (stranded-session class, 2026-08-08)")
			_transition_in_progress = false
			# The fade lock is NOT popped here: InputLockManager's own 10s stale expiry covers
			# locks, and a signal-lambda pop trips the heartbeat guard. This watchdog exists for
			# the two latches that have NO expiry.
			if current_state != LoopState.EXPLORATION and _exploration_scene != null and is_instance_valid(_exploration_scene):
				current_state = LoopState.EXPLORATION)


## 2026-09-06 spider wedge: _battle_transition_starting is set BEFORE the awaited transition
## and cleared only after it — a hung await leaked it with NO expiry, and it blocks both every
## later encounter AND the area transitions whose _start_exploration is its only other clear
## site. The 2026-08-08 comment claimed this watchdog family covered "the latches that can
## strand a session"; this one sat outside it. Same shape: gut-off, generation token, LOUD.
var _battle_commence_wd_gen: int = 0
func _arm_battle_commence_watchdog() -> void:
	for a in OS.get_cmdline_args():
		if "gut_cmdln" in a:
			return
	_battle_commence_wd_gen += 1
	var gen: int = _battle_commence_wd_gen
	get_tree().create_timer(20.0).timeout.connect(func() -> void:
		if _battle_transition_starting and _battle_commence_wd_gen == gen and current_state != LoopState.BATTLE:
			push_error("[GAMELOOP] battle-commence watchdog: _battle_transition_starting held >20s with no battle — force-clearing (spider-wedge class, 2026-09-06)")
			_battle_transition_starting = false)


## Shared inn/shop/forge doors (village_return) put you back on the tile you walked in from. "default" is only the fallback when that tile was never captured.
func _route_area_transition(target_map: String, spawn_point: String) -> Dictionary:
	var position := Vector2.ZERO
	var facing := -1
	var returning := false
	if target_map == "village_return":
		returning = true
		if _village_origin_id != "":
			target_map = _village_origin_id
			# inn_exit / shop_exit / blacksmith_exit are not registered per building, so the named spawn cannot place you. The doorstep captured on the way in can.
			spawn_point = "default"
			if _has_interior_return:
				position = _interior_return_position
				facing = _interior_return_facing
		else:
			target_map = "overworld"
			spawn_point = "default"
		_clear_interior_doorstep()
	# Capture origin if entering an interior so its exit can route back.
	if target_map in INTERIOR_MAP_IDS:
		# Don't overwrite if we're already inside an interior (interior→interior isn't a thing today, but if it ever happens, keep the original village).
		if not (_current_map_id in INTERIOR_MAP_IDS):
			_village_origin_id = _current_map_id
			_remember_interior_doorstep()
	elif not returning:
		_clear_interior_doorstep()
	return {"map": target_map, "spawn": spawn_point, "position": position, "facing": facing}


func _remember_interior_doorstep() -> void:
	_has_interior_return = false
	_interior_return_position = Vector2.ZERO
	_interior_return_facing = -1
	if _exploration_scene == null or not is_instance_valid(_exploration_scene):
		return
	var body: Variant = _exploration_scene.get("player") if "player" in _exploration_scene else null
	if body == null or not is_instance_valid(body):
		return
	_interior_return_position = body.position
	_has_interior_return = true
	if "current_direction" in body:
		_interior_return_facing = int(body.current_direction)


func _clear_interior_doorstep() -> void:
	_has_interior_return = false
	_interior_return_position = Vector2.ZERO
	_interior_return_facing = -1


func _apply_pending_facing(body: Node) -> void:
	var face := _pending_facing
	_pending_facing = -1
	if face < 0 or body == null or not is_instance_valid(body):
		return
	if "current_direction" not in body:
		return
	body.current_direction = face
	if body.get("_sprite") != null and body.has_method("_update_sprite"):
		body._update_sprite()


## Every way INTO a dungeon comes through here; a battle return and a reload do not, so only a new visit brings the full fights back. The suffix is DragonCave.WALKED_SUFFIX.
func _forget_walked_floors(map_id: String) -> void:
	if GameState:
		GameState.game_constants.erase(map_id + "_walked")


func _on_area_transition(target_map: String, spawn_point: String) -> void:
	"""Handle contextual area transition based on destination type."""
	# 2026-07-14: struktured playtest — a random encounter can fire the same physics frame the player crosses into an auto-enter AreaTransition; both scene changes race, screen freezes. Bail here if the battle transition already committed.
	if _battle_transition_starting:
		push_warning("[GAMELOOP] Area transition to '%s' suppressed — battle transition already in flight" % target_map)
		return
	if _transition_in_progress:
		return
	if _demo_stops_before(target_map):
		_play_story_cutscene("demo_end")
		return
	_transition_in_progress = true
	_arm_transition_watchdog()

	# The lifecycle seam: overlays do not survive a scene swap, so nothing has to notice they did
	_free_overlays_for_scene_change()

	# R2 (scene-change abort): kill any in-flight NPC dialogue LLM requests so a
	# slow inference from the OLD map can't resolve into the NEW scene (stale
	# bubble / wrong-NPC line). LLMService is an autoload that lands late in the
	# boot order, so guard the lookup. GameLoop does not hold a reference to the
	# active DynamicConversation — cancel_all is sufficient: the conversation's
	# _safe await path takes its null fallback and its own teardown clears UI.
	var _llm: Node = get_node_or_null("/root/LLMService") if is_inside_tree() else null
	if _llm and _llm.has_method("cancel_all"):
		_llm.cancel_all("scene_change")
	# Idempotent UI/movement reset for any active conversation (cancel_all only
	# unblocks awaits — the choice menu + frozen player needed an explicit abort).
	if _llm and _llm.has_method("abort_all_conversations"):
		_llm.abort_all_conversations()

	# village_return keeps the origin map and, when we watched the player walk in, the tile they left.
	var routed := _route_area_transition(target_map, spawn_point)
	target_map = str(routed["map"])
	spawn_point = str(routed["spawn"])

	_set_current_map_id(target_map)
	_forget_walked_floors(target_map)
	_spawn_point = spawn_point
	_player_position = routed["position"] as Vector2
	_pending_facing = int(routed["facing"])
	_position_floor = 0
	_position_layout = 0
	# Battle return reads this latch; leaving the map must drop it or the next dungeon (any world) opens on the floor you walked out of.
	_current_cave_floor = 1
	_held_cave_duel = ""
	_current_terrain = _get_terrain_for_map(target_map)

	var transition_type = _get_transition_type(target_map)
	var display_name = _get_location_display_name(target_map)

	# Hold a movement lock through the fade-out: _start_exploration sets
	# state=EXPLORATION and pops all locks, so without this the player
	# can press D-pad and start walking before the fade-out reveals the
	# new scene. Push AFTER _start_exploration in each arm so pop_all
	# doesn't clobber it. The pop in the safety cleanup block below
	# also covers exception paths.
	match transition_type:
		"cave":
			await _area_cave_transition_in(display_name)
			await _start_exploration()
			InputLockManager.push_lock("area_transition_fade")
			await _area_cave_transition_out()
		"village":
			await _area_village_transition_in(display_name)
			await _start_exploration()
			InputLockManager.push_lock("area_transition_fade")
			await _area_village_transition_out()
		"interior":
			await _area_interior_transition_in(display_name)
			await _start_exploration()
			InputLockManager.push_lock("area_transition_fade")
			await _area_interior_transition_out()
		"overworld":
			await _area_overworld_transition_in()
			await _start_exploration()
			InputLockManager.push_lock("area_transition_fade")
			await _area_overworld_transition_out()
		_:
			await _area_fade_to_black()
			await _start_exploration()
			InputLockManager.push_lock("area_transition_fade")
			await _area_fade_from_black()
	# Release the fade lock — the new scene is now fully visible.
	InputLockManager.pop_lock("area_transition_fade")

	# Safety cleanup: ensure fade overlay is transparent and no stale children remain
	if _area_fade_rect:
		_area_fade_rect.modulate.a = 0.0
	if _area_fade_layer:
		for child in _area_fade_layer.get_children():
			if child != _area_fade_rect:
				child.queue_free()
	_transition_in_progress = false

	# ── EventLog: record area transition fact ────────────────────────────────
	var area_ctx: Dictionary = {}
	if GameState and "event_log" in GameState and GameState.event_log != null:
		var area_display_name: String = _get_location_display_name(target_map)
		area_ctx = {
			"map_id":      target_map,
			"spawn_point": spawn_point,
			# Tick 313: world = current_world (the new area's world),
			# worlds_unlocked carries progression. See matching comment
			# in _on_party_leveled_up.
			"world":       GameState.current_world,
			"worlds_unlocked": GameState.worlds_unlocked,
		}
		GameState.event_log.record(
			EventLog.TYPE_AREA_ENTERED,
			"Entered %s" % area_display_name,
			area_ctx,
		)
	_companion_bark_on_area(target_map)
	# Tick 252: fire the matching RebalanceDaemon trigger so daemon gets
	# the area-transition signal it was designed to react to (not just
	# the wipe/defeat/level_up triggers). TRIGGER_AREA_ENTERED was
	# defined but unfired before this — the daemon's min_consideration
	# _interval_sec throttle prevents flooding when the player chains
	# transitions.
	if GameState and GameState.llm_rebalance_enabled and GameState.rebalance_daemon != null:
		var fired: bool = GameState.rebalance_daemon.consider(
			RebalanceDaemonScript.TRIGGER_AREA_ENTERED, area_ctx)
		if fired:
			_kick_off_rebalance_fetch.call_deferred(
				GameState.rebalance_daemon.pending.size() - 1)

	# Auto-save on zone transition (villages/overworld only; dungeons use save points;
	# interiors skipped — MapSystem.current_map_id is stale for them).
	# SaveSystem.save_completed signal drives the Toast via _on_any_save_completed.
	if transition_type != "interior" and SaveSystem and SaveSystem.has_method("auto_save"):
		SaveSystem.auto_save()


## F8. Best-effort by design: a bundle missing a piece still helps, so nothing here may abort
## the write. The toast prints the ABSOLUTE path because a tester cannot act on "user://".
func _write_feedback_bundle(out_dir: String = FeedbackBundle.DEFAULT_DIR) -> void:
	var shot: Image = null
	var vp := get_viewport()
	if vp and vp.get_texture():
		shot = vp.get_texture().get_image()
	var path: String = FeedbackBundle.write_bundle(FeedbackBundle.collect_state(), shot, out_dir)
	if path == "":
		push_warning("[FEEDBACK] bundle FAILED to write")
		if Toast:
			Toast.show(self, "Bug report FAILED — see the log", Toast.WARNING_COLOR)
		_screenshot_cue(false)
		return
	print("[FEEDBACK] wrote %s" % path)
	if Toast:
		Toast.show(self, "Bug report saved to %s" % path)
	_screenshot_cue(true)


const SCREENSHOT_DIR := "user://screenshots"


## F12's write half, separated from the capture so that a FAILURE CAN BE OBSERVED. `_take_screenshot`
## cannot be driven in a test: a headless run has no viewport texture, so `get_image()` returns null
## and the function returns before it ever writes. Taking the Image as an argument is the same shape
## as `FeedbackBundle.write_bundle`, which is tested exactly this way.
##
## Returns {"path": <absolute path, or "" if nothing was written>, "reason": <"" on success>}.
## Every refusal fills `reason`; see the sibling F8 bundle, which already told the player when it
## failed while F12 flashed the success cue either way.
static func write_screenshot(img: Image, out_dir: String = SCREENSHOT_DIR) -> Dictionary:
	if img == null or img.is_empty():
		return {"path": "", "reason": "there was nothing on screen to capture"}
	## Deliberately NOT branching on make_dir's error. A folder that cannot be created makes the
	## save below fail too, so a separate message for it would be a nicer sentence on a branch no
	## test can reach — and `save_png`'s return is the one whose absence WAS the defect, so it is
	## the one that has to be exercised. Both exits here are reachable and both are covered.
	DirAccess.make_dir_recursive_absolute(out_dir)
	var timestamp: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var path: String = "%s/screenshot_%s.png" % [out_dir, timestamp]
	var err: int = img.save_png(path)
	if err != OK:
		return {"path": "", "reason": "the file could not be written (%s)" % error_string(err)}
	return {"path": ProjectSettings.globalize_path(path), "reason": ""}


const SCREENSHOT_SFX := "screenshot_taken"


## F12 and F8 both capture the screen and were silent either way; a capture that landed clicks a shutter, one that did not plays menu_error.
func _screenshot_cue(landed: bool) -> void:
	if SoundManager:
		SoundManager.play_ui(SCREENSHOT_SFX if landed else "menu_error")


func _take_screenshot() -> void:
	"""Save a screenshot to user://screenshots/ with timestamp"""
	var tex: ViewportTexture = get_viewport().get_texture() if get_viewport() else null
	var img: Image = VirtualGamepadClass.crop_to_picture(tex.get_image()) if tex else null
	if not img:
		print("[SCREENSHOT] Failed to capture viewport")
		if Toast:
			Toast.show_warning(self, "Screenshot failed — there was nothing on screen to capture")
		_screenshot_cue(false)
		return
	## The write was unchecked and the flash below fired regardless, so a screenshot that never
	## landed looked exactly like one that did — and the log line claimed a path that held no file.
	var wrote: Dictionary = write_screenshot(img)
	if String(wrote.get("path", "")) == "":
		var why: String = String(wrote.get("reason", ""))
		push_warning("[SCREENSHOT] FAILED: %s" % why)
		if Toast:
			Toast.show_warning(self, "Screenshot failed — %s" % why)
		_screenshot_cue(false)
		return
	print("[SCREENSHOT] Saved: %s" % wrote["path"])
	_screenshot_cue(true)
	# Flash feedback
	var flash = ColorRect.new()
	flash.color = Color(1, 1, 1, 0.5)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	var tween = create_tween()
	tween.tween_property(flash, "color:a", 0.0, 0.2)
	tween.tween_callback(flash.queue_free)


func _quick_save_with_toast() -> void:
	"""F2 hotkey: quick-save to the dedicated quicksave slot with toast feedback.
	Blocked mid-battle (via can_quick_save) AND during autogrind — the
	autogrind run statistics and rule state would be lost on a mid-grind
	save and the user would be confused why autogrind didn't resume.
	Tick 80: also blocked during area-transition fade (in or out) — the
	scene swap is in flight, _current_map_id was updated but the scene
	itself isn't loaded yet, so the save would capture inconsistent state."""
	if not SaveSystem:
		return
	if not SaveSystem.has_method("quick_save"):
		return
	if current_state == LoopState.AUTOGRIND:
		_refuse_quick("Cannot quick-save during autogrind — stop grinding first")
		return
	if _in_exploration_transition():
		_refuse_quick("Cannot quick-save mid-transition — wait for the scene to settle")
		return
	if not SaveSystem.can_quick_save():
		_refuse_quick("Cannot quick-save right now")
		return
	var ok: bool = SaveSystem.quick_save()
	if ok:
		# save_completed signal drives the standard Toast; we add nothing here
		# to avoid double-toasting. (See _on_any_save_completed connection in _ready.)
		print("[QUICKSAVE] F2 — quick save committed")
	else:
		_refuse_quick("Quick-save failed")


static func _quick_load_receipt(slot: int) -> String:
	return "Loaded %s" % TitleScreenClass._format_continue_slot_label(slot)


func _quick_load_with_toast() -> void:
	"""F3 hotkey: load most recent save with toast feedback.
	Returns to overworld via the same _restore_party_from_save_data path
	used by Continue. Only works if a save exists.
	Blocked during active battle AND during autogrind — mid-grind load
	would corrupt the run statistics and the autogrind state machine.
	Tick 80: also blocked during area-transition fade — loading would
	collide with the in-flight scene swap (MapSystem.load_map racing
	against GameLoop's direct-scene routing for the destination map)."""
	if not SaveSystem:
		return
	if not SaveSystem.has_method("load_game"):
		return
	# Victory and defeat stop the turn clock before the results and Game Over screens release the party.
	if current_state == LoopState.BATTLE or (BattleManager and BattleManager.is_battle_active()):
		_refuse_quick("Cannot quick-load mid-battle")
		return
	if current_state == LoopState.AUTOGRIND:
		_refuse_quick("Cannot quick-load during autogrind — stop grinding first")
		return
	if _in_exploration_transition():
		_refuse_quick("Cannot quick-load mid-transition — wait for the scene to settle")
		return
	var slot: int = SaveSystem.get_most_recent_slot() if SaveSystem.has_method("get_most_recent_slot") else -1
	if slot < 0:
		_refuse_quick("No save to load")
		return
	var ok: bool = SaveSystem.load_game(slot)
	if not ok:
		_refuse_quick("Quick-load failed: %s" % _load_failure_reason(slot))
		return
	# Rehydrate party + transition into the saved map (mirrors Continue path).
	if not _restore_party_from_save_data():
		_refuse_quick("Save data could not restore party")
		return
	Toast.show_success(self, _quick_load_receipt(slot))
	# Restart exploration to teleport the player to the saved position.
	if current_state == LoopState.EXPLORATION:
		_start_exploration()


## F2/F3 said no only in a toast; every refusal is now heard as menu_error, the fleet's "can't do that".
func _refuse_quick(text: String) -> void:
	Toast.show_warning(self, text)
	if SoundManager:
		SoundManager.play_ui("menu_error")


## A scripted boss fights in its own dungeon (cowir-main 2026-11-04): its monsters.json boss_terrain, else the shared "boss".
static func boss_terrain_for(enemy_ids: Array) -> String:
	if enemy_ids.is_empty():
		return "boss"
	var db: Dictionary = EncounterSystem.monster_database if EncounterSystem and not EncounterSystem.monster_database.is_empty() else {}
	if db.is_empty():
		var raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/monsters.json"))
		db = raw if raw is Dictionary else {}
	var entry = db.get(str(enemy_ids[0]), {})
	var t := str(entry.get("boss_terrain", "")) if entry is Dictionary else ""
	return t if t != "" else "boss"


func _get_terrain_for_map(map_id: String) -> String:
	"""Get the terrain type for a given map ID"""
	match map_id:
		"overworld":
			return "plains"
		"whispering_cave":
			return "cave"
		"harmonia_village", "tavern_interior", "harmonia_chapel", "harmonia_library", "harmonia_cartographer":
			return "village"
		"eldertree_hollow", "eldertree_grafting_house":
			return "forest"
		"frosthold_warden_hut", "frosthold_meltwater_clock":
			return "ice"
		"sandrift_glassmaker", "sandrift_rain_ledger":
			return "desert"
		"grimhollow_witch_hut", "grimhollow_lantern_debt":
			return "swamp"
		"ironhaven_watchtower", "ironhaven_strike_registry":
			return "volcanic"
		"maple_heights_arcade", "maple_garage_sale":
			return "suburban"
		"brasston_clockwork_loft", "brasston_redundancy_archive":
			return "steampunk"
		"rivet_row_union_hall", "rivet_row_incident_board":
			return "industrial"
		"node_prime_daemon_lounge", "node_prime_cache":
			return "digital"
		"vertex_threshold":
			return "abstract"
		"frosthold_village":
			return "ice"
		"eldertree_village":
			return "forest"
		"grimhollow_village":
			return "swamp"
		"sandrift_village":
			return "desert"
		"ironhaven_village":
			return "volcanic"
		"ice_dragon_cave":
			return "ice_cave"
		"shadow_dragon_cave":
			return "dark_cave"
		"lightning_dragon_cave":
			return "storm_cave"
		"fire_dragon_cave":
			return "lava_cave"
		"backwards_warren":
			return "cave"
		"assembly_core", "rivet_row_tunnels":
			return "industrial"
		"root_process":
			return "digital"
		"null_chamber":
			return "void"
		"suburban_underground":
			return "cave"
		"steampunk_mechanism":
			return "steampunk"
		"steampunk_overworld":
			return "steampunk"
		"suburban_overworld":
			return "suburban"
		"industrial_overworld":
			return "industrial"
		"futuristic_overworld":
			return "digital"
		"abstract_overworld":
			return "void"
		# Tick 88: W2-W6 villages map to their WORLD's terrain string,
		# not generic "village". Pre-fix, a battle triggered inside Maple
		# Heights (e.g. from a story cutscene) got the medieval village
		# backdrop instead of the suburban art — visual inconsistency
		# breaking the W2-W6 world identity.
		"maple_heights_village":
			return "suburban"
		"brasston_village":
			return "steampunk"
		"rivet_row_village":
			return "industrial"
		"node_prime_village":
			return "digital"
		"vertex_village":
			return "void"
		# Tick 360: castle_harmonia (W1 final boss arena, indoor stone
		# setting) was falling through to the `_:` default and returning
		# "plains" because no substring keyword matched. Players fought
		# Chancellor Mordaine in front of a plains background instead of
		# a medieval indoor scene. Maps to "village" — same terrain the
		# other medieval indoor spaces use (harmonia_chapel,
		# harmonia_library) for visual continuity.
		"castle_harmonia":
			return "village"
		_:
			if "cave" in map_id or "dungeon" in map_id:
				return "cave"
			elif "castle" in map_id:
				# Tick 360: keyword guard for future castle-style arenas
				# (e.g., castle_<world> if added) so they default to the
				# village-style medieval background instead of plains.
				return "village"
			elif "village" in map_id or "town" in map_id:
				return "village"
			elif "forest" in map_id:
				return "forest"
			return "plains"


func _create_village_scene() -> Node:
	"""Create Harmonia Village scene (the starter village, extends BaseVillage)."""
	return _map_resource("HarmoniaVillageRes").instantiate()


func _create_cave_scene() -> Node:
	"""Create Whispering Cave scene and restore floor state"""
	var cave_scene = _map_resource("WhisperingCaveRes").instantiate()
	if _current_cave_floor > 1 and "current_floor" in cave_scene:
		cave_scene.current_floor = _current_cave_floor
		cave_scene.set_meta("restoring_floor", true)  # the cave must not override the floor it is being restored to
		print("[CAVE] Restoring to floor %d" % _current_cave_floor)
	# 2026-07-15 (task #23): floor descent must re-trigger the story
	# cutscene check so the floor-gated ch.3 spotlights (rogue→mage→
	# fighter at floors 1/3/5) fire when the player crosses their
	# threshold, not just on cave (re)entry. Without this, a descent
	# with no interposed battle would skip the check.
	if cave_scene.has_signal("floor_changed"):
		cave_scene.floor_changed.connect(_on_cave_floor_changed)
	return cave_scene


func _on_cave_floor_changed(new_floor: int) -> void:
	_current_cave_floor = new_floor
	_held_cave_duel = ""
	check_pending_cutscene()


## Maps whose story gates read depth. The key, the cap, and the boss flag are what that cave's _ready uses to decide the floor it opens on.
## skip is true only when that _ready consumes meta_dungeon_skip_pending. Whispering Cave does not — a pending skip must not look like floor 6.
## The read stays here rather than in a shared helper: DragonCave._ready and WhisperingCave._ready are source-pinned, and they also write the key and consume the skip. This check must not.
const _DEPTH_GATED_CAVE_FLOORS := {
	"whispering_cave": {"key": "whispering_cave_floor", "max": 6, "boss": "cave_rat_king_defeated", "skip": false},
	"castle_harmonia": {"key": "castle_harmonia_floor", "max": 4, "boss": "world1_mordaine_defeated", "skip": true},
}


func _get_current_cave_floor() -> int:
	# Live scene, then a battle latch above 1, then the floor this cave will open on. A map change leaves the latch at 1 while the per-cave key still holds the crystal warp.
	if _exploration_scene and "current_floor" in _exploration_scene:
		return int(_exploration_scene.current_floor)
	if _current_cave_floor > 1:
		return _current_cave_floor
	var opened := _opening_floor_for_map(_current_map_id)
	if opened > 0:
		return opened
	return _current_cave_floor


func _opening_floor_for_map(map_id: String) -> int:
	if GameState == null or not _DEPTH_GATED_CAVE_FLOORS.has(map_id):
		return 0
	var spec: Dictionary = _DEPTH_GATED_CAVE_FLOORS[map_id]
	if _depth_boss_defeated(str(spec["boss"])):
		return 1
	var max_floor := int(spec["max"])
	if bool(spec.get("skip", false)) and bool(GameState.game_constants.get("meta_dungeon_skip_pending", false)):
		return max_floor
	var key := str(spec["key"])
	if not GameState.game_constants.has(key):
		return 0
	var saved := int(GameState.game_constants[key])
	if saved < 1 or saved > max_floor:
		return 0
	return saved


## Same boss lookup the cave's _load_boss_state uses: game_constants["dungeon_flags"] first, then the pre-tick-154 flag on the party leader. A missing constants key must not look like an empty dict, or a cleared castle with only the legacy flag would still read its deep saved floor.
func _depth_boss_defeated(boss_flag: String) -> bool:
	if GameState == null:
		return false
	var flags: Variant = null
	if GameState.game_constants.has("dungeon_flags"):
		flags = GameState.game_constants["dungeon_flags"]
	elif GameState.player_party.size() > 0 and GameState.player_party[0].has("dungeon_flags"):
		flags = GameState.player_party[0]["dungeon_flags"]
	else:
		return false
	return flags is Dictionary and bool((flags as Dictionary).get(boss_flag, false))


func _create_script_scene(script_path: String) -> Node:
	"""Create a scene from a GDScript that self-constructs in _ready()"""
	var ScriptRes = load(script_path)
	if ScriptRes:
		return ScriptRes.new()
	push_warning("%s not found, falling back to overworld" % script_path)
	return _map_resource("OverworldSceneRes").instantiate()


func _create_dragon_cave(script_path: String) -> Node:
	"""Create a dragon cave scene and restore floor state"""
	var ScriptRes = load(script_path)
	if ScriptRes:
		var cave_scene = ScriptRes.new()
		# Restore the floor we were on before battle
		if _current_cave_floor > 1 and "current_floor" in cave_scene:
			cave_scene.current_floor = _current_cave_floor
			cave_scene.set_meta("restoring_floor", true)  # the cave must not override the floor it is being restored to
			print("[CAVE] Restoring to floor %d" % _current_cave_floor)
		return cave_scene
	push_warning("%s not found, falling back to overworld" % script_path)
	return _map_resource("OverworldSceneRes").instantiate()


func _create_castle_scene() -> Node:
	var castle := _create_dragon_cave_from_script(_map_resource("CastleHarmoniaScript"))
	# A pending story scene suppresses every encounter roll. Run the floor check
	# on the stairs, before the party walks past Mordaine and the king to the Warden.
	castle.floor_changed.connect(_on_castle_floor_changed.bind(castle.total_floors))
	return castle


func _on_castle_floor_changed(new_floor: int, throne_floor: int) -> void:
	# The throne room owns its own arrival scene.
	if new_floor < throne_floor:
		_on_cave_floor_changed(new_floor)


func _create_dragon_cave_from_script(script_res: GDScript) -> Node:
	"""Create a dragon cave scene from its script and restore floor state"""
	var cave_scene = script_res.new()
	if _current_cave_floor > 1 and "current_floor" in cave_scene:
		cave_scene.current_floor = _current_cave_floor
		cave_scene.set_meta("restoring_floor", true)  # the cave must not override the floor it is being restored to
		print("[CAVE] Restoring to floor %d" % _current_cave_floor)
	return cave_scene


func _create_tavern_scene() -> Node:
	"""Create The Dancing Lantern tavern interior scene"""
	return _map_resource("TavernInteriorScript").new()


func _create_shop_interior(shop_type_value: int) -> Node:
	"""Instantiate ShopInterior with the right shop_type and a sensible name.

	`shop_type_value` mirrors VillageShop.ShopType:
	  0 = ITEM, 1 = BLACK_MAGIC, 2 = WHITE_MAGIC, 3 = BLACKSMITH
	The scene self-themes (palette, decoration, NPCs) from this value; its NAME and
	KEEPER come from the VillageShop the player walked up to.
	"""
	var scene = _map_resource("ShopInteriorScript").new()
	scene.shop_type = shop_type_value
	# The village authored a name and a keeper on the shop you walked up to; use them.
	var pending_name := _pending_shop_name
	var pending_keeper := _pending_shop_keeper
	_pending_shop_name = ""
	_pending_shop_keeper = ""
	if pending_name != "":
		scene.shop_name = pending_name
		if pending_keeper != "":
			scene.keeper_name = pending_keeper
		return scene
	# Reached only when nobody walked through a door -- teleport, save load, smoke test.
	match shop_type_value:
		0: scene.shop_name = "Mystic Remedies"
		1: scene.shop_name = "The Arcanum"
		2: scene.shop_name = "Chapel of Light"
		3: scene.shop_name = "Ironclad Arms"
		_: scene.shop_name = "Shop"
	return scene


## Equipment Pool Management

func _init_equipment_pool() -> void:
	"""Initialize equipment pool with extra items"""
	equipment_pool = {
		"weapons": ["bronze_sword", "wooden_staff"],
		"armors": ["cloth_robe", "iron_armor"],
		"accessories": ["hp_amulet", "speed_boots"]
	}


func get_available_equipment(slot: String) -> Array:
	"""Get list of equipment available in pool for a slot type"""
	var pool_key = slot + "s"  # weapon -> weapons, armor -> armors
	if slot == "accessory":
		pool_key = "accessories"
	return equipment_pool.get(pool_key, [])


func equip_from_pool(combatant: Combatant, slot: String, item_id: String) -> bool:
	"""Equip item from pool to combatant, return old item to pool"""
	var pool_key = slot + "s"
	if slot == "accessory":
		pool_key = "accessories"

	# Check if item is in pool
	if item_id not in equipment_pool.get(pool_key, []):
		return false

	# Get current equipped item
	var old_item: String = ""
	match slot:
		"weapon":
			old_item = combatant.equipped_weapon
		"armor":
			old_item = combatant.equipped_armor
		"accessory":
			old_item = combatant.equipped_accessory

	# Equip FIRST — consuming the pool entry before knowing the equip took would delete the item on any id the catalog no longer knows (renamed gear in an old save).
	var equipped: bool = false
	match slot:
		"weapon":
			equipped = EquipmentSystem.equip_weapon(combatant, item_id)
		"armor":
			equipped = EquipmentSystem.equip_armor(combatant, item_id)
		"accessory":
			equipped = EquipmentSystem.equip_accessory(combatant, item_id)
	if not equipped:
		return false

	# Remove new item from pool
	equipment_pool[pool_key].erase(item_id)

	# Add old item to pool if it exists
	if old_item and old_item != "":
		equipment_pool[pool_key].append(old_item)

	return true


func unequip_to_pool(combatant: Combatant, slot: String) -> bool:
	"""Unequip item from combatant and return to pool"""
	var pool_key = slot + "s"
	if slot == "accessory":
		pool_key = "accessories"

	var item_id: String = ""
	match slot:
		"weapon":
			item_id = combatant.equipped_weapon
			combatant.equipped_weapon = ""
		"armor":
			item_id = combatant.equipped_armor
			combatant.equipped_armor = ""
		"accessory":
			item_id = combatant.equipped_accessory
			combatant.equipped_accessory = ""

	if item_id and item_id != "":
		equipment_pool[pool_key].append(item_id)
		combatant.recalculate_stats()
		return true

	return false


## Autogrind System

func _open_autogrind_ui() -> void:
	"""Open the autogrind configuration UI overlay"""
	if _autogrind_ui_open():
		return  # Already open
	if _autogrind_ui and is_instance_valid(_autogrind_ui):
		# Lingering HIDDEN console (struktured 2026-09-06: "when I select it goes back to overworld") — free it and open fresh.
		_autogrind_ui.queue_free()
		_autogrind_ui = null
		if _autogrind_ui_layer and is_instance_valid(_autogrind_ui_layer):
			_autogrind_ui_layer.queue_free()
			_autogrind_ui_layer = null

	# Pause exploration
	if _exploration_scene and _exploration_scene.has_method("pause"):
		_exploration_scene.pause()

	_set_field_hud_hidden(true)
	# Create UI overlay in CanvasLayer
	_autogrind_ui_layer = CanvasLayer.new()
	_autogrind_ui_layer.layer = 50
	add_child(_autogrind_ui_layer)

	var AutogrindUIClass = load("res://src/ui/autogrind/AutogrindUI.gd")
	_autogrind_ui = AutogrindUIClass.new()
	_autogrind_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_autogrind_ui_layer.add_child(_autogrind_ui)

	## The place's own name (locations.json), as the area banner and the save slot show it: "Cogsworth Junction", not "Steampunk Overworld".
	var region_name: String = SaveSystem.location_display_name(_current_map_id)
	_autogrind_ui.setup(party, region_name)

	# Connect signals
	_autogrind_ui.closed.connect(_on_autogrind_ui_closed)
	_autogrind_ui.grind_requested.connect(_start_autogrind)
	_autogrind_ui.grind_resume_requested.connect(_resume_autogrind)
	_autogrind_ui.grind_stop_requested.connect(_on_autogrind_stop_requested)
	_autogrind_ui.tier_cycle_requested.connect(_on_ui_tier_cycle_requested)
	_autogrind_ui.visibility_changed.connect(_field_hud_steps_aside_for_console.bind(_autogrind_ui))
	_autogrind_ui.tree_exited.connect(_field_hud_steps_aside_for_console.bind(_autogrind_ui))

	SoundManager.play_ui("menu_open")
	print("[AUTOGRIND] Config UI opened")


## "Open" means SHOWING — the console hides itself while a grind runs and on resume, and a hidden
## console that outlives its grind must not count as open (the 2026-09-06 Suburbia encounter wedge).
func _autogrind_ui_open() -> bool:
	return _ui_is_showing(_autogrind_ui)


## A screen GameLoop opens over the field that does not consume the overworld-menu toggle. Settings and
## Party Chat leave the north face (and S) unhandled, so it reached the opener and the menu opened ON
## TOP of them (measured 2026-10-02 on main). The autobattle editor is NOT listed: measured, neither its
## pad north face nor S ever reaches this opener while it is up, so a term here could never fire.
func _field_modal_open() -> bool:
	return _ui_is_showing(_field_settings_menu) or _ui_is_showing(_party_chat_menu) or _ui_is_showing(_companion_ask_menu)


## Untyped on purpose: a typed Node parameter rejects a FREED object before the body runs, aborting the caller's whole check.
static func _ui_is_showing(ui) -> bool:
	return ui != null and is_instance_valid(ui) and ui is Node and ui.is_inside_tree() and ("visible" in ui) and bool(ui.visible)


## ONE rule where four symptom-site patches used to live: the encounter guard, the victory
## teardown, the Suburbia hidden-console heal, and a map swap that had no teardown at all.
## save_and_close on each, never a bare free — an involuntary teardown must not eat player edits.
func _free_overlays_for_scene_change() -> void:
	# Left alone mid-grind: auto-advance crosses regions and the grind owns the console then
	if _autogrind_ui and is_instance_valid(_autogrind_ui) and not _is_autogrinding:
		# save_and_close PERSISTS then emits; the explicit free follows so the teardown does not
		# depend on a signal connection made elsewhere
		if _autogrind_ui.has_method("save_and_close"):
			_autogrind_ui.save_and_close()
		_on_autogrind_ui_closed()
	if _autobattle_editor and is_instance_valid(_autobattle_editor):
		if _autobattle_editor.has_method("save_and_close"):
			_autobattle_editor.save_and_close()
		else:
			_on_autobattle_editor_closed()


## Starting a grind brings the field HUD back; the console shows itself again on stop, so the tracker drew over its header (struktured .758).
## Keyed on the console that SIGNALLED, not only the tracked one: his drawn console was one GameLoop no longer tracked.
func _field_hud_steps_aside_for_console(console = null) -> void:
	if console != null:
		_signalled_console = console
	_field_hud_follows_the_screen()


## A full-screen panel owns the field: the same states that refuse the field-menu toggle, plus the menu itself.
func _a_screen_owns_the_field() -> bool:
	return _field_editor_open() or _field_modal_open() or (_overworld_menu != null and is_instance_valid(_overworld_menu)) \
			or _ui_is_showing(_signalled_console)


## The tracker and its siblings drew over the autogrind rules (adhoc, his 16:24 shots); every frame the HUD follows who owns the screen.
func _field_hud_follows_the_screen() -> void:
	if current_state != LoopState.EXPLORATION or _is_autogrinding:
		return
	if _a_screen_owns_the_field():
		_set_field_hud_hidden(true)
	elif not _menu_hidden_hud.is_empty():
		_set_field_hud_hidden(false)


func _process(_delta: float) -> void:
	_field_hud_follows_the_screen()


func _on_autogrind_ui_closed() -> void:
	"""Handle autogrind UI close"""
	if _autogrind_ui and is_instance_valid(_autogrind_ui):
		_autogrind_ui.queue_free()
		_autogrind_ui = null
	if _autogrind_ui_layer and is_instance_valid(_autogrind_ui_layer):
		_autogrind_ui_layer.queue_free()
		_autogrind_ui_layer = null
	_set_field_hud_hidden(false)

	# If not grinding, resume exploration
	if not _is_autogrinding:
		if _exploration_scene and _exploration_scene.has_method("resume"):
			_exploration_scene.resume()


func _start_autogrind(config: Dictionary) -> void:
	"""Start the autogrind session"""
	_set_field_hud_hidden(false)
	current_state = LoopState.AUTOGRIND
	_is_autogrinding = true

	# Create controller
	var AutogrindControllerClass = load("res://src/autogrind/AutogrindController.gd")
	_autogrind_controller = AutogrindControllerClass.new()
	add_child(_autogrind_controller)

	# Connect controller signals
	if not BattleManager.selection_turn_started.is_connected(_on_grind_turn_safety_check):
		BattleManager.selection_turn_started.connect(_on_grind_turn_safety_check)
	_autogrind_controller.grind_battle_requested.connect(_on_grind_battle_requested)
	_autogrind_controller.grind_complete.connect(_on_grind_complete)
	_autogrind_controller.grind_paused.connect(_on_autogrind_paused)
	_autogrind_controller.grind_resumed.connect(_on_autogrind_resumed)
	_autogrind_controller.tier_changed.connect(_on_autogrind_tier_changed)
	_autogrind_controller.region_advanced.connect(_on_autogrind_region_advanced)
	_autogrind_controller.region_cracked_in_place.connect(_on_autogrind_region_cracked_in_place)
	if not AutogrindSystem.region_rotation_suggested.is_connected(_on_autogrind_region_rotation_suggested):
		AutogrindSystem.region_rotation_suggested.connect(_on_autogrind_region_rotation_suggested)
	if not AutogrindSystem.corruption_threshold_crossed.is_connected(_on_autogrind_corruption_band):
		AutogrindSystem.corruption_threshold_crossed.connect(_on_autogrind_corruption_band)
	## fatigue_event carried six authored descriptions and had ZERO listeners — every one was emitted
	## into the void while the console printed a generic line derived from the COUNTER instead.
	if not AutogrindSystem.fatigue_event.is_connected(_on_autogrind_fatigue_event):
		AutogrindSystem.fatigue_event.connect(_on_autogrind_fatigue_event)
	## ⛔ system_collapse and meta_boss_spawned had AutogrindUI as their ONLY listener, and
	## _toggle_grinding sets that node `visible = false` for the whole grind — so its _battle_log is
	## a child of a hidden panel. A collapse fired, a boss appeared, and the player watching the
	## battle console was told nothing. The build-up already reached them: corruption_threshold_crossed
	## toasts "collapse imminent" from this same block. The warning shipped and the payoff did not.
	if not AutogrindSystem.system_collapse.is_connected(_on_autogrind_system_collapse):
		AutogrindSystem.system_collapse.connect(_on_autogrind_system_collapse)
	if not AutogrindSystem.meta_boss_spawned.is_connected(_on_autogrind_meta_boss_spawned):
		AutogrindSystem.meta_boss_spawned.connect(_on_autogrind_meta_boss_spawned)
	if not AutogrindSystem.post_collapse_penalty_applied.is_connected(_on_autogrind_post_collapse_penalty):
		AutogrindSystem.post_collapse_penalty_applied.connect(_on_autogrind_post_collapse_penalty)
	if not AutogrindSystem.post_collapse_penalty_expired.is_connected(_on_autogrind_post_collapse_expired):
		AutogrindSystem.post_collapse_penalty_expired.connect(_on_autogrind_post_collapse_expired)

	# Start grinding
	## start_grind now ANSWERS: it refuses an empty/all-dead party or an already-running session.
	## A refusal is not an end — the guard below tests whether the session ENDED, and a start that
	## never BEGAN leaves all of its conditions true, so GameLoop played the autogrind bed and raised
	## the overlay for a session with no battles while the console sat hidden. _stop_autogrind is the
	## wrong teardown here: it shows a summary for a grind that never ran. Undo what THIS function
	## committed above, in reverse, and hand the console back.
	if not _autogrind_controller.start_grind(party, config, _current_terrain):
		_is_autogrinding = false
		if _autogrind_controller and is_instance_valid(_autogrind_controller):
			_autogrind_controller.queue_free()
			_autogrind_controller = null
		if _autogrind_ui and is_instance_valid(_autogrind_ui):
			_autogrind_ui.set_grinding(false)
		_destroy_autogrind_overlay()
		_destroy_controller_overlay()
		Engine.time_scale = 1.0
		current_state = LoopState.EXPLORATION
		InputLockManager.pop_all()
		if _exploration_scene and is_instance_valid(_exploration_scene) and _exploration_scene.has_method("resume"):
			_exploration_scene.resume()
		print("[AUTOGRIND] start_grind REFUSED — session not started, console restored")
		return

	# struktured 2026-09-07 "cant exit autogrind again": a party already under the HP stop threshold makes start_grind stop SYNCHRONOUSLY — grind_complete freed the controller and restored exploration before this line, so everything below was a null deref that aborted here and left the autogrind bed playing.
	if not _is_autogrinding or _autogrind_controller == null or not is_instance_valid(_autogrind_controller):
		print("[AUTOGRIND] Session ended during start — summary already shown")
		return

	# Clear battle summary ring buffer for new session
	_autogrind_battle_summaries.clear()

	# Switch to dedicated autogrind ambient music
	SoundManager.reset_corruption()
	SoundManager.play_music("autogrind")

	# Show appropriate controller overlay
	if _autogrind_controller.headless_mode:
		_show_controller_overlay(ControllerOverlay.autogrind_ludicrous_context)
		_show_autogrind_dashboard()
		TutorialHints.show(self, "ludicrous_speed")
	else:
		_show_controller_overlay(ControllerOverlay.autogrind_context)

	# Tutorial hint on first autogrind session
	TutorialHints.show(self, "autogrind")

	print("[AUTOGRIND] Session started%s" % (" (LUDICROUS SPEED)" if _autogrind_controller.headless_mode else ""))


func _on_autogrind_stop_requested() -> void:
	"""Handle stop request from UI"""
	_stop_autogrind("Manual stop")


func _stop_autogrind(reason: String) -> void:
	"""Stop the autogrind session"""
	if not _is_autogrinding:
		return

	_is_autogrinding = false
	## RESTORED HERE, NOT AT THE BOTTOM: these two are GLOBAL and the line above is the gate that
	## refuses a retry, so an abort between them stranded both with no way back. Both are plain
	## autoload assignments that depend on nothing, and nothing below reads either.
	BattleManager.turbo_mode = false
	BattleManager.defer_victory_payout = false
	Engine.time_scale = 1.0

	# Capture stats before controller is stopped and freed
	var final_stats = {}
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		final_stats = _autogrind_controller.get_grind_stats()

	# Clear snapshot on clean stop (user chose to stop)
	AutogrindSystem.clear_grind_snapshot()

	# Disconnect stale battle_ended signal if we stopped mid-battle
	if BattleManager.battle_ended.is_connected(_on_autogrind_battle_ended):
		BattleManager.battle_ended.disconnect(_on_autogrind_battle_ended)

	# Stop controller. grind_complete runs re-entrantly and nulls this field; queue_free on the null aborts the rest, including the bed restore.
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		var controller := _autogrind_controller
		controller.stop_grind(reason)
		if _autogrind_controller == null or not is_instance_valid(_autogrind_controller):
			return
		controller.queue_free()
		_autogrind_controller = null

	# Update UI state
	if _autogrind_ui and is_instance_valid(_autogrind_ui):
		_autogrind_ui.set_grinding(false)

	# Clean up dashboard
	if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard):
		_autogrind_dashboard.queue_free()
		_autogrind_dashboard = null

	# Clean up compact overlay
	_destroy_autogrind_overlay()
	_destroy_controller_overlay()

	# Restore clean audio state and resume area music
	SoundManager.reset_corruption()
	## _current_map_id is the MAP vocabulary; play_area_music matches the AREA one — 8 of 13 dungeon ids have no arm and fell through to overworld_medieval.
	var _area_key: String = _derive_current_scene_music_key()
	SoundManager.play_area_music(_area_key if _area_key != "" else _current_map_id)

	# Play interrupt SFX based on stop reason
	_play_grind_stop_sfx(reason)
	_show_grind_stop_notification(reason)

	print("[AUTOGRIND] Session stopped: %s" % reason)

	# If a BattleScene is still the active scene (grind stopped between/after a battle),
	# tear it down and return to exploration. The AutogrindUI lives on its own CanvasLayer
	# and is not indicative of the active scene — during a grind it stays instantiated but hidden.
	# MUST await — _return_to_exploration is async; firing the summary
	# before the scene swap completes causes a black-summary flash on
	# slow scene-load platforms (Android web through Brave especially).
	if not _exploration_scene or not is_instance_valid(_exploration_scene):
		await _return_to_exploration()
	else:
		current_state = LoopState.EXPLORATION
		InputLockManager.pop_all()  # Clear any leaked locks
	# The return can build a NEW field scene whose HUD was never hidden; the console is already up over it.
	_field_hud_steps_aside_for_console()

	await _after_the_stop_banner(reason)
	_show_autogrind_summary(final_stats, reason)


func _on_grind_battle_requested(enemies: Array, terrain: String) -> void:
	"""Handle battle request from autogrind controller"""
	# Save player position before battle
	if _exploration_scene:
		var player = _exploration_scene.get("player")
		if player:
			_player_position = player.position
			_stamp_return_floor(_exploration_scene)

	# Set terrain
	_current_terrain = terrain

	# Headless mode: resolve instantly without BattleScene
	if _autogrind_controller and is_instance_valid(_autogrind_controller) and _autogrind_controller.headless_mode:
		_resolve_headless_battle(enemies)
		return

	# Start battle without transition animation (fast chain)
	await _start_autogrind_battle(enemies)


func _combatant_for_headless(data: Dictionary) -> Combatant:
	var enemy := Combatant.new()
	var stats: Dictionary = data.get("stats", {})
	enemy.initialize({
		"name": data.get("name", "Enemy"),
		"max_hp": stats.get("max_hp", 50),
		"max_mp": stats.get("max_mp", 20),
		"attack": stats.get("attack", 10),
		"defense": stats.get("defense", 8),
		"magic": stats.get("magic", 5),
		# Codex prints magic_defense; dropping the key makes the fight use defense/2.
		"magic_defense": stats.get("magic_defense", int(stats.get("defense", 8) * 0.5)),
		"speed": stats.get("speed", 8)
	})
	# Live spawns (BattleEnemySpawner) always set this; its absence here silently
	# no-opped bestiary defeat-credit AND drop lookup for the whole ludicrous path.
	var mtype: String = str(data.get("id", ""))
	if mtype != "":
		enemy.set_meta("monster_type", mtype)
	## A dungeon floor's re-levelled spawn carries its level and scaled rewards, as BattleEnemySpawner's does.
	if int(data.get("spawn_level", 0)) > 0:
		enemy.set_meta("spawn_level", int(data["spawn_level"]))
		enemy.set_meta("exp_reward", int(data.get("exp_reward", 0)))
		enemy.set_meta("gold_reward", int(data.get("gold_reward", 0)))
	# The spawner row carries these and the live spawner applies them; dropped here, every ground monster only ever
	# basic-attacked and had no elemental weakness or resistance.
	for w in data.get("weaknesses", []):
		enemy.elemental_weaknesses.append(str(w))
	for r in data.get("resistances", []):
		enemy.elemental_resistances.append(str(r))
	## The scaled row's corruption, as BattleEnemySpawner stores it: without it a corrupted grind's monsters bit only live.
	var corruption: Variant = data.get("corruption_effects", [])
	if corruption is Array and not (corruption as Array).is_empty():
		enemy.set_meta("corruption_effects", (corruption as Array).duplicate())
	var kit: Variant = data.get("abilities", [])
	if kit is Array and not (kit as Array).is_empty():
		enemy.job = {"abilities": (kit as Array).duplicate(), "name": str(data.get("name", "Enemy"))}
		for aid in kit:
			enemy.learned_abilities.append(str(aid))
	return enemy


func _resolve_headless_battle(enemy_data: Array) -> void:
	_last_grind_enemies = _grind_enemy_ids(enemy_data)
	var resolver = late(HEADLESS_RESOLVER_PATH).new()
	## _on_grind_battle_requested stored the terrain one frame up; only the live branch was reading it.
	resolver.terrain = _current_terrain
	## Snapshotted here rather than read inside the resolver, so the engine has no moving global.
	if GameState and GameState.has_method("get_weather"):
		resolver.weather = GameState.get_weather()

	var enemies: Array = []
	for data in enemy_data:
		enemies.append(_combatant_for_headless(data))

	resolver.safety_check = func(p: Array) -> String: return AutogrindSystem.safety_retreat_reason(p)
	var result = resolver.resolve_battle(party, enemies)
	if resolver.retreat_reason != "" and _autogrind_controller and is_instance_valid(_autogrind_controller):
		_autogrind_controller.request_safety_retreat(resolver.retreat_reason)
	## cowir-autogrind: the resolver has set termination_reason since cadence #19 and nothing read it.
	if str(result.get("termination_reason", "")) == "stalemate" and AutogrindSystem.has_method("on_battle_stalemate"):
		AutogrindSystem.on_battle_stalemate()
	## cowir-autogrind: result["log"] was the only one of 18 result keys with zero consumers — the
	## resolver narrates every battle and nothing displayed it.
	if _autogrind_ui and is_instance_valid(_autogrind_ui) and _autogrind_ui.has_method("append_resolver_log"):
		_autogrind_ui.append_resolver_log(result.get("log", []))
	var victory = result.get("victory", false)
	var exp_gained = result.get("exp_gained", 0)
	if "last_area_level" in AutogrindSystem:
		AutogrindSystem.last_area_level = int(result.get("area_level", 0))
	# Tick 342: pick up gold_gained too — the resolver (tick 341) pre-applied
	# gold_multiplier, so we just forward as-is.
	var gold_gained_headless: int = int(result.get("gold_gained", 0))
	var rounds = result.get("rounds", 0)
	var headless_item_drops: Dictionary = result.get("item_drops", {})
	var headless_rare_drops: Array = result.get("rare_drops", [])

	for e in enemies:
		e.free()

	# Route resolver-rolled drops the same way BattleManager does live: equipment
	# → shared pool, consumables → party leader. Rare drops flip the same Glow
	# flag + interrupt-condition flag the live path fires.
	## Stolen goods are in the bag the moment they are taken, so a lost fight keeps them, as it keeps stolen gold.
	var stolen: Dictionary = result.get("stolen_items", {})
	if not victory:
		headless_item_drops = {}
	headless_item_drops = headless_item_drops.duplicate()
	for item_id in stolen:
		headless_item_drops[item_id] = int(headless_item_drops.get(item_id, 0)) + int(stolen[item_id])
	if victory or not stolen.is_empty():
		for item_id in headless_item_drops:
			var qty: int = int(headless_item_drops[item_id])
			## Equipment appends ONE id per call, so a stack needs qty calls. Live calls
			## _deliver_item once per successful roll; the grind AGGREGATES to {id: qty} first,
			## and that aggregation — which is what makes consumables correct — silently dropped
			## qty-1 pieces of gear. Enemies are drawn WITH REPLACEMENT, so a repeat is routine.
			if BattleManager.route_drop_to_equipment_pool(item_id):
				for _extra in range(maxi(0, qty - 1)):
					BattleManager.route_drop_to_equipment_pool(item_id)
			else:
				BattleManager.deliver_consumable_drop(party, item_id, qty)
		for rd in headless_rare_drops:
			if PartyChatSystem:
				PartyChatSystem.fire_event_flag("event_flag_rare_drop_found")
			AutogrindSystem.notify_rare_drop(str(rd.get("item", "")), float(rd.get("chance", 0.0)))

	# Heal party using items (same as visual battle path)
	if victory:
		for member in party:
			member.current_ap = 0
			if _autogrind_should_drink(member):
				_autogrind_heal_member(member)
			if member.is_alive and member.current_mp < member.max_mp * 0.5:
				_autogrind_restore_mp(member)

	# Per-character session EXP is recorded where it is paid, so the bar matches each wallet.

	# Forward to controller with headless-computed EXP + gold (tick 342:
	# gold was previously dropped — empty items_gained dict meant the
	# autogrind player got zero gold despite total_gold display).
	## A headless fight never builds a console scene, so the meta-boss speaks into the feed around its row; read before on_battle_ended clears the data.
	var boss_intro: Array = meta_boss_intro_lines(enemy_data)
	var last_words: Array = meta_boss_defeat_lines(enemy_data) if victory else []
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		var items_gained: Dictionary = {"gold": gold_gained_headless}
		for item_id in headless_item_drops:
			items_gained[item_id] = int(headless_item_drops[item_id])
		_autogrind_controller.on_battle_ended(victory, exp_gained, items_gained)
		## A defeat or a stop rule ends the session INSIDE on_battle_ended, and grind_complete nulls the controller.
		if not _is_autogrinding or _autogrind_controller == null or not is_instance_valid(_autogrind_controller):
			return

		var stats = _autogrind_controller.get_grind_stats()

		# Build summary for console ring buffer
		var summary_text: String
		if victory:
			summary_text = "[color=#44ff44]#%d Victory[/color] +%d EXP (%d rounds) [color=#cc88ff]HEADLESS[/color]" % [stats.get("battles_won", 0), exp_gained, rounds]
			var drop_count: int = 0
			for item_id in headless_item_drops:
				drop_count += int(headless_item_drops[item_id])
			if drop_count > 0:
				summary_text += " [color=#ffcc44]+%d item%s[/color]" % [drop_count, "s" if drop_count > 1 else ""]
		else:
			summary_text = "[color=#ff4444]#%d Defeat[/color] (%d rounds) [color=#cc88ff]HEADLESS[/color]" % [stats.get("battles_won", 0), rounds]
		_autogrind_battle_summaries.append_array(boss_intro)
		_autogrind_battle_summaries.append(summary_text)
		_autogrind_battle_summaries.append_array(last_words)
		while _autogrind_battle_summaries.size() > 50:
			_autogrind_battle_summaries.remove_at(0)
		if _autogrind_battle_summaries.size() > 50:
			_autogrind_battle_summaries.remove_at(0)

		# Update UI with latest stats
		if _autogrind_ui and is_instance_valid(_autogrind_ui):
			_autogrind_ui.update_stats(stats)
			_autogrind_ui.update_party_status()

		# Update dashboard if in Tier 2
		if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard):
			var region_id = _current_map_id.replace(" ", "_").to_lower()
			_autogrind_dashboard.refresh(stats, region_id)
			_autogrind_dashboard.add_battle_result(victory, rounds, exp_gained)

		# Corruption audio degradation
		var corruption_raw = AutogrindSystem.meta_corruption_level
		var corruption_threshold = AutogrindSystem.corruption_threshold
		var corruption_norm = clamp(corruption_raw / max(corruption_threshold, 0.001), 0.0, 1.0)
		SoundManager.set_corruption_intensity(corruption_norm)

		# Milestone toasts
		var battles = stats.get("battles_won", 0)
		if battles in [10, 20, 30, 50, 100]:
			_show_autogrind_toast(_get_milestone_text(battles))


func _show_autogrind_transition() -> void:
	var battle_num = 0
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		var stats = _autogrind_controller.get_grind_stats()
		battle_num = stats.get("battles_won", 0) + 1

	var speed_text = ""
	if BattleManager.turbo_mode:
		speed_text = "TURBO"
	else:
		var speed_idx = BattleSpeed.index
		var labels = BattleSpeed.BATTLE_SPEED_LABELS
		if speed_idx < labels.size():
			speed_text = labels[speed_idx]

	var layer = CanvasLayer.new()
	layer.layer = 95
	add_child(layer)

	var overlay = ColorRect.new()
	overlay.color = Color(0.02, 0.01, 0.05, 0.9)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(overlay)

	var battle_label = Label.new()
	battle_label.text = "BATTLE #%d" % battle_num
	battle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	battle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	battle_label.set_anchors_preset(Control.PRESET_CENTER)
	var card_px := TextScale.scaled(32)
	battle_label.add_theme_font_size_override("font_size", card_px)
	battle_label.add_theme_color_override("font_color", Color(1.0, 1.0, 0.4))
	var card_w := maxf(200.0, ThemeDB.fallback_font.get_string_size(battle_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, card_px).x + 16.0)
	var card_h := maxf(40.0, _text_line_h(card_px))
	battle_label.position = Vector2(-card_w * 0.5, -30)
	battle_label.size = Vector2(card_w, card_h)
	layer.add_child(battle_label)

	if speed_text != "":
		var speed_label = Label.new()
		speed_label.text = speed_text
		speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		speed_label.set_anchors_preset(Control.PRESET_CENTER)
		var speed_px := TextScale.scaled(20)
		speed_label.add_theme_font_size_override("font_size", speed_px)
		var color = Color(0.9, 0.3, 0.3) if speed_text == "TURBO" else Color(0.4, 0.9, 0.4)
		speed_label.add_theme_color_override("font_color", color)
		var speed_w := maxf(120.0, ThemeDB.fallback_font.get_string_size(speed_text, HORIZONTAL_ALIGNMENT_LEFT, -1, speed_px).x + 16.0)
		speed_label.position = Vector2(-speed_w * 0.5, -30 + card_h)
		speed_label.size = Vector2(speed_w, maxf(30.0, _text_line_h(speed_px)))
		layer.add_child(speed_label)

	var tween = create_tween()
	tween.tween_property(overlay, "color:a", 0.0, 0.25).set_delay(0.05)
	tween.parallel().tween_property(battle_label, "modulate:a", 0.0, 0.2).set_delay(0.1)
	tween.tween_callback(layer.queue_free)


func _start_autogrind_battle(enemy_data: Array) -> void:
	"""Start a battle scene with pre-configured autogrind enemies"""
	_last_grind_enemies = _grind_enemy_ids(enemy_data)
	_show_autogrind_transition()

	# Remove old scene
	if current_scene and is_instance_valid(current_scene):
		current_scene.queue_free()
		await current_scene.tree_exited

	# Create battle scene using preloaded resource (avoids redundant disk load)
	var battle_scene = battle_scene_res().instantiate()

	# Configure for autogrind
	battle_scene.managed_by_game_loop = true
	battle_scene.set_party(party)
	battle_scene.autogrind_enemy_data = enemy_data
	battle_scene.set_backdrop_source(_current_map_id)
	battle_scene.set_terrain(_current_terrain)

	add_child(battle_scene)
	current_scene = battle_scene
	# Connect before the first resumed frame. A one-action turbo fight can end on that frame, and the settler has to be attached or the deferred payout is never paid.
	if not BattleManager.battle_ended.is_connected(_on_autogrind_battle_ended):
		BattleManager.battle_ended.connect(_on_autogrind_battle_ended, CONNECT_ONE_SHOT)
	# Meta-boss battles keep BattleManager's payout; their settler only adds a bonus on top.
	var meta_boss_battle: bool = _autogrind_controller != null and is_instance_valid(_autogrind_controller) and bool(_autogrind_controller._current_battle_is_meta_boss)
	BattleManager.defer_victory_payout = not meta_boss_battle

	# Set turbo mode based on tier
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		var tier = _autogrind_controller.get_current_tier()
		# Both tiers use turbo for fastest execution
		battle_scene.turbo_mode = true
		BattleManager.turbo_mode = true

	# Wait for scene to be ready
	await get_tree().process_frame

	## A stop during that frame frees this scene, and battle_scene is untyped -- the calls below then dereference freed memory and SEGV instead of erroring.
	if not _is_autogrinding or not is_instance_valid(battle_scene) or current_scene != battle_scene:
		return

	## The controls legend anchors bottom-right, which is where this scene's PARTY panel ends: measured
	## 33,616 px of overlap at 720p, hiding the last two members' HP/MP for the whole grind.
	_keep_controller_overlay_off_the_party_panel(battle_scene)

	# Enable autogrind console mode (replaces battle log with grind stats feed)
	battle_scene.enable_autogrind_console()

	# Replay recent battle summaries into the new console
	for summary_line in _autogrind_battle_summaries:
		battle_scene.autogrind_console_log(summary_line)
	for line in meta_boss_intro_lines(enemy_data):
		battle_scene.autogrind_console_log(line)

	# Show current stats block
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		battle_scene.update_autogrind_console_stats(_autogrind_controller.get_grind_stats())

## A meta-boss speaks its intro into the console feed: an unattended grind never opens a panel that waits for a press.
static func meta_boss_intro_lines(enemy_data: Array) -> Array:
	return _meta_boss_lines(enemy_data, "intro")


## A beaten meta-boss's `defeat` lines, for the console feed after its Victory row.
static func meta_boss_defeat_lines(enemy_data: Array) -> Array:
	return _meta_boss_lines(enemy_data, "defeat")


static func _meta_boss_lines(enemy_data: Array, key: String) -> Array:
	var out: Array = []
	for d in enemy_data:
		if not (d is Dictionary) or not (bool(d.get("is_meta_boss", false)) or bool(d.get("is_collapse_boss", false))):
			continue
		var dlg: Variant = d.get("dialogue", {})
		for l in ((dlg as Dictionary).get(key, []) if dlg is Dictionary else []):
			out.append("[color=#ff88ff]%s:[/color] %s" % [str(d.get("name", "?")), str(l)])
	return out


func _on_autogrind_battle_ended(victory: bool) -> void:
	"""Handle battle end during autogrind"""
	if not _is_autogrinding:
		# Autogrind was stopped during battle
		_on_battle_ended(victory)
		return

	# Heal party between battles
	var exp_gained = 0
	var items_gained = {}

	if victory:
		# Cadence #24 (arc closer per cowir-main msg 2751): read authored rewards from BattleManager.get_battle_results() instead of the stat-derived formula that had drifted from actually-granted values. struktured watches this number LIVE on the autogrind dashboard; a total that reads "free money" vs actual grants (pre-fix ran high — 15*0.5+5*2=17 estimate vs authored exp_reward=10 for a low slime) is a trust-killer for the automation pillar. BM already computes base_exp (sum of monsters_db.exp_reward) + total_gold (post-#22 gold_multiplier applied) + total_multiplier (reward*one_shot*autobattle) in _battle_results — read them directly for parity-by-construction. Fallback stat formula preserved for the mock-BM/results-empty case so bare-instance tests still work.
		var battle_results: Dictionary = BattleManager.get_battle_results()
		var exp_mult: float = 1.0
		if GameState and "game_constants" in GameState:
			exp_mult = clampf(
				float(GameState.game_constants.get("exp_multiplier", 1.0)),
				0.1, 10.0)
		if not battle_results.is_empty():
			# Authored parity: report the largest per-character grant BM actually paid (over-level halving and the stomp gate are per member, so no product rebuilds it).
			if battle_results.has("exp_granted_max"):
				exp_gained = int(battle_results["exp_granted_max"])
			else:
				exp_gained = int(int(battle_results.get("base_exp", 0)) * float(battle_results.get("total_multiplier", 1.0)) * exp_mult)
			# gold: BM.total_gold already has one_shot_gold_bonus * reward_multiplier * gold_multiplier applied (BM:743, post-cadence #22). Read as-is; re-multiplying here would double-apply.
			items_gained["gold"] = int(battle_results.get("total_gold", 0))
		else:
			# Fallback for mock-BM / instance-tests where _battle_results wasn't populated: stat-derived estimate. Kept only as a safety net.
			for enemy in BattleManager.enemy_party:
				if enemy is Combatant:
					exp_gained += int(enemy.max_hp * 0.5 + enemy.attack * 2)
			exp_gained = int(exp_gained * exp_mult)
			var gold_gained_live: int = 0
			for enemy in BattleManager.enemy_party:
				if enemy is Combatant:
					gold_gained_live += int(enemy.max_hp * 0.3 + enemy.defense)
			var gold_mult: float = 1.0
			if GameState and "game_constants" in GameState:
				gold_mult = clampf(
					float(GameState.game_constants.get("gold_multiplier", 1.0)),
					0.1, 10.0)
			items_gained["gold"] = int(gold_gained_live * gold_mult)

		# BattleManager already routed these drops to inventory; without this merge
		# the live path reported 0 items in total_items_gained while headless (drop
		# parity fix) reported correctly — dashboard/summary counts diverged by tier.
		for drop_entry in BattleManager.get_battle_results().get("item_drops", []) + BattleManager.get_battle_results().get("stolen_items", []):
			var drop_id: String = str(drop_entry.get("item", ""))
			if drop_id != "":
				items_gained[drop_id] = int(items_gained.get(drop_id, 0)) + int(drop_entry.get("qty", 1))

		# Feed battle action summary into adaptive AI pattern learning
		var region_id = AutogrindSystem.current_region_id
		if not region_id.is_empty():
			var battle_summary = BattleManager._summarize_battle_actions()
			AutogrindSystem.update_learned_patterns(region_id, battle_summary)

		# Heal party using items (no free healing)
		for member in party:
			member.current_ap = 0
			if _autogrind_should_drink(member):
				_autogrind_heal_member(member)
			if member.is_alive and member.current_mp < member.max_mp * 0.5:
				_autogrind_restore_mp(member)

	# Per-character session EXP is recorded where it is paid, so the bar matches each wallet.

	## on_battle_ended clears the meta-boss data, so its last words are read first.
	var last_words: Array = meta_boss_defeat_lines([_autogrind_controller.get_current_meta_boss_data()]) if victory and _autogrind_controller and is_instance_valid(_autogrind_controller) else []
	# Forward to controller
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		_autogrind_controller.on_battle_ended(victory, exp_gained, items_gained)
		## A defeat or a stop rule ends the session INSIDE on_battle_ended, and grind_complete nulls the controller.
		if not _is_autogrinding or _autogrind_controller == null or not is_instance_valid(_autogrind_controller):
			return

		var stats = _autogrind_controller.get_grind_stats()

		# Build one-line battle summary for the console ring buffer
		var rounds = BattleManager.current_round
		var summary_text: String
		if victory:
			summary_text = "[color=#44ff44]#%d Victory[/color] +%d EXP (%d rounds)" % [stats.get("battles_won", 0), exp_gained, rounds]
			if BattleManager._one_shot_achieved:
				summary_text += " [color=#ffaa00]ONE-SHOT![/color]"
		else:
			summary_text = "[color=#ff4444]#%d Defeat[/color] (%d rounds)" % [stats.get("battles_won", 0), rounds]
		_autogrind_battle_summaries.append(summary_text)
		if _autogrind_battle_summaries.size() > 50:
			_autogrind_battle_summaries.remove_at(0)
		for line in last_words:
			_autogrind_battle_summaries.append(line)
		while _autogrind_battle_summaries.size() > 50:
			_autogrind_battle_summaries.remove_at(0)

		# Check for new injuries and warn
		var prev_injuries = stats.get("injuries_this_session", 0)
		AutogrindSystem.check_new_injuries()
		var cur_injuries = AutogrindSystem.injuries_this_session
		if cur_injuries > prev_injuries:
			_autogrind_battle_summaries.append("[color=#ff4444]PERMANENT INJURY sustained! Check party status.[/color]")
			if _autogrind_battle_summaries.size() > 50:
				_autogrind_battle_summaries.remove_at(0)
			_show_autogrind_toast("PERMANENT INJURY! A party member took lasting damage.")

		# Update UI with latest stats
		if _autogrind_ui and is_instance_valid(_autogrind_ui):
			_autogrind_ui.update_stats(stats)
			_autogrind_ui.update_party_status()

		# Update dashboard if in Tier 2
		if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard):
			var region_id = _current_map_id.replace(" ", "_").to_lower()
			_autogrind_dashboard.refresh(stats, region_id)

		# Update corruption audio degradation based on current meta-corruption level
		var corruption_raw = AutogrindSystem.meta_corruption_level
		var corruption_threshold = AutogrindSystem.corruption_threshold
		var corruption_norm = clamp(corruption_raw / max(corruption_threshold, 0.001), 0.0, 1.0)
		SoundManager.set_corruption_intensity(corruption_norm)

		# Monster adaptation feedback — warn when enemies level up
		var adapt_level = AutogrindSystem.monster_adaptation_level
		var adapt_battles = AutogrindSystem.battles_completed
		# Adaptation thresholds: level 1 at 5 battles, level 2 at 10, level 3 at 20
		if adapt_battles in [5, 10, 20]:
			var adapt_msg = ""
			if adapt_battles == 5:
				adapt_msg = "[color=#ffaa44]Enemies are studying your patterns...[/color]"
			elif adapt_battles == 10:
				adapt_msg = "[color=#ff8844]Enemies have adapted! Stats +%.0f%%[/color]" % (adapt_level * 15)
			elif adapt_battles == 20:
				adapt_msg = "[color=#ff4444]FULLY ADAPTED! Enemies counter your strategies![/color]"
			_autogrind_battle_summaries.append(adapt_msg)
			if _autogrind_battle_summaries.size() > 50:
				_autogrind_battle_summaries.remove_at(0)
			SoundManager.play_ui("adaptation_warning")

		# Milestone toast notifications
		var battles = stats.get("battles_won", 0)
		if battles in [10, 20, 30, 50, 100]:
			_show_autogrind_toast(_get_milestone_text(battles))

		# Achievements land the battle they are earned, not at the Summary
		for a in _autogrind_controller.award_pending_achievements():
			var ach_line: String = "ACHIEVEMENT: %s %s" % [a.get("icon", "*"), a.get("name", a.get("id", "?"))]
			_show_autogrind_toast(ach_line)
			_autogrind_battle_summaries.append("[color=#ffd633]%s[/color]" % ach_line)
			if _autogrind_battle_summaries.size() > 50:
				_autogrind_battle_summaries.remove_at(0)

		# Auto-save snapshot every 5 battles for crash recovery
		if battles > 0 and battles % 5 == 0:
			_autogrind_save_snapshot()

		## Log a fatigue event that ACTUALLY fired this cycle. The condition here used to be
		## `fatigue_events_triggered > 0`, which is true for every remaining battle of the session
		## once the first event lands — so the line repeated after every battle forever, with a
		## frozen number, while the block's own comment said "fired this cycle".
		if _pending_fatigue_line != "":
			if current_scene and is_instance_valid(current_scene) and current_scene.has_method("autogrind_console_log"):
				current_scene.autogrind_console_log("[color=#ff8844]%s[/color]" % _pending_fatigue_line)
				_pending_fatigue_line = ""

		# Update battle log on dashboard
		if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard) and _autogrind_dashboard.has_method("add_battle_result"):
			_autogrind_dashboard.add_battle_result(victory, BattleManager.current_round, exp_gained)


func _on_grind_complete(reason: String) -> void:
	"""Handle autogrind session completion"""
	_is_autogrinding = false
	BattleManager.autogrind_retreat = false
	if BattleManager.selection_turn_started.is_connected(_on_grind_turn_safety_check):
		BattleManager.selection_turn_started.disconnect(_on_grind_turn_safety_check)
	## Same hoist as _stop_autogrind: this entry reaches the identical stranded state by its own
	## route, so fixing only the other one leaves this one live.
	BattleManager.turbo_mode = false
	BattleManager.defer_victory_payout = false
	Engine.time_scale = 1.0
	## Hoisted with the globals: stop_grind emits this synchronously, then _stop_autogrind's own restore sits past a null deref and never runs. Natural ends (HP, wipe, collapse) never entered _stop_autogrind at all, so the autogrind bed and its detune stayed up.
	if SoundManager:
		SoundManager.reset_corruption()
		var area_key: String = _derive_current_scene_music_key()
		SoundManager.play_area_music(area_key if area_key != "" else _current_map_id)
	current_state = LoopState.EXPLORATION
	InputLockManager.pop_all()  # Clear any leaked locks

	# Disconnect stale battle_ended signal if grind ended mid-battle
	if BattleManager.battle_ended.is_connected(_on_autogrind_battle_ended):
		BattleManager.battle_ended.disconnect(_on_autogrind_battle_ended)

	# Capture stats before controller is freed
	var final_stats = {}
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		final_stats = _autogrind_controller.get_grind_stats()

	# Clean up controller
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		_autogrind_controller.queue_free()
		_autogrind_controller = null

	# Clean up dashboard
	if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard):
		_autogrind_dashboard.queue_free()
		_autogrind_dashboard = null

	# Clean up compact overlay
	_destroy_autogrind_overlay()
	_destroy_controller_overlay()


	# Update UI state (hidden in background during a session)
	if _autogrind_ui and is_instance_valid(_autogrind_ui):
		_autogrind_ui.set_grinding(false)

	# If a BattleScene is still the active scene (rule-triggered stop between battles,
	# pre_battle_check interrupt, party wipe, etc.), tear it down and return to exploration.
	# Otherwise the player is stranded in an empty BattleScene with no enemies.
	# MUST await — see _on_battle_ended for the same web/mobile black-screen
	# race when the follow-up code fires before the scene swap completes.
	if not _exploration_scene or not is_instance_valid(_exploration_scene):
		await _return_to_exploration()

	# Play interrupt SFX based on stop reason
	_play_grind_stop_sfx(reason)
	_show_grind_stop_notification(reason)

	print("[AUTOGRIND] Grind complete: %s" % reason)
	## struktured 2026-11-01: a grind that ended in a wipe left him on the field all-KO. A wipe is a wipe: the manual defeat flow takes it, field locked behind it.
	if not _party_can_fight():
		print("[AUTOGRIND] The grind ended in a party wipe — handing it to the defeat flow")
		_free_overlays_for_scene_change()
		## Retry re-fights the battle that wiped, never the last one played by hand, and says which.
		if not _last_grind_enemies.is_empty():
			_last_battle_enemies = _last_grind_enemies.duplicate()
			_last_battle_is_encounter = true
			_game_over_retry_against = _encounter_label(_last_battle_enemies)
		var holding: Array[bool] = [true]
		_hold_field_still_while(holding)
		await _show_game_over_screen()
		holding[0] = false
		if InputLockManager:
			InputLockManager.pop_lock(WIPE_FIELD_LOCK)
		return
	await _after_the_stop_banner(reason)
	_show_autogrind_summary(final_stats, reason)


## Each party turn of a watched grind battle asks the stop rules; one that fires turns the party to retreat (struktured 2026-11-01).
func _on_grind_turn_safety_check(combatant: Combatant) -> void:
	if not _is_autogrinding or BattleManager.autogrind_retreat or not (combatant in party):
		return
	if not (_autogrind_controller and is_instance_valid(_autogrind_controller)):
		return
	var reason: String = AutogrindSystem.safety_retreat_reason(party)
	if reason == "":
		return
	BattleManager.autogrind_retreat = true
	_autogrind_controller.request_safety_retreat(reason)
	BattleManager.battle_log_message.emit("[color=%s]%s — the party falls back.[/color]" % [AccessibilityPalette.penalty_bbcode(), reason])


## Monster ids of a grind battle's enemy rows (the rows carry their id under "id", older ones under "type").
static func _grind_enemy_ids(enemy_data: Array) -> Array:
	var ids: Array = []
	for row in enemy_data:
		if row is Dictionary:
			var id: String = str((row as Dictionary).get("id", (row as Dictionary).get("type", "")))
			if id != "":
				ids.append(id)
		elif row is String:
			ids.append(row)
	return ids


## "Ice Wolf", "Goblin ×3", "Goblin ×2, Bat": the display names, counted, in first-seen order.
func _encounter_label(ids: Array) -> String:
	var order: Array = []
	var counts: Dictionary = {}
	for id in ids:
		var name := str(id).replace("_", " ").capitalize()
		var es: Node = get_node_or_null("/root/EncounterSystem")
		if es != null and es.monster_database.has(str(id)):
			name = str((es.monster_database[str(id)] as Dictionary).get("name", name))
		if not counts.has(name):
			order.append(name)
		counts[name] = int(counts.get(name, 0)) + 1
	var parts: Array = []
	for n in order:
		parts.append(n if counts[n] == 1 else "%s ×%d" % [n, counts[n]])
	return ", ".join(parts)


## struktured: "two yellow texts appeared on top of each other … I couldn't read them": the stop banner sat over the summary's rows.
func _after_the_stop_banner(reason: String) -> void:
	if "manual" in reason.to_lower() or not is_inside_tree():
		return
	## The summary's own lock, taken now so the field cannot walk into an encounter while the banner fades; dismiss pops it.
	if InputLockManager:
		InputLockManager.push_lock("autogrind_summary")
	await get_tree().create_timer(GRIND_STOP_BANNER_SEC + 0.05, true, false, true).timeout
	## The banner frees itself on GameLoop's own tween, a different clock: if that tween is held, the summary must not open under it.
	if is_instance_valid(_grind_stop_banner):
		_grind_stop_banner.queue_free()
	_grind_stop_banner = null


## The field stays still under a game-over screen shown on it: re-pushed each frame (a lock is reaped after 10 s), released once a battle owns the screen.
const WIPE_FIELD_LOCK := "autogrind_wipe"
func _hold_field_still_while(holding: Array[bool]) -> void:
	while holding[0] and current_state == LoopState.EXPLORATION and is_inside_tree():
		if InputLockManager:
			InputLockManager.push_lock(WIPE_FIELD_LOCK)
		await get_tree().process_frame
	if InputLockManager:
		InputLockManager.pop_lock(WIPE_FIELD_LOCK)


func _play_grind_stop_sfx(reason: String) -> void:
	"""Play an appropriate sound effect for the autogrind stop reason."""
	var reason_lower = reason.to_lower()
	if "hp" in reason_lower or "health" in reason_lower:
		SoundManager.play_ui("grind_stop_hp")
	elif "died" in reason_lower or "death" in reason_lower or "dead" in reason_lower or "wipe" in reason_lower:
		SoundManager.play_ui("grind_stop_death")
	elif "corruption" in reason_lower or "collapse" in reason_lower:
		SoundManager.play_ui("grind_stop_corruption")
	elif "manual" in reason_lower:
		SoundManager.play_ui("grind_stop_manual")
	else:
		SoundManager.play_ui("grind_stop_generic")


## Full-screen flash + OS taskbar attention + loud sting so the player notices the grind stop even when tabbed out.
## Manual stops skip the fanfare — the player already knows.
## How long the stop banner stays up (the flash in, then out); the summary waits this out so the two never stack.
const GRIND_STOP_BANNER_SEC := 0.12 + 0.55


func _show_grind_stop_notification(reason: String) -> void:
	if "manual" in reason.to_lower():
		return
	SoundManager.play_alert("autogrind_stop_sting")
	# No-op on headless / unsupported platforms.
	if DisplayServer.has_method("window_request_attention"):
		DisplayServer.window_request_attention()
	## Off the tree (a test's bare GameLoop) there is no viewport to measure and no tree to tween in.
	if not is_inside_tree():
		return

	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_grind_stop_banner = layer

	var flash := ColorRect.new()
	flash.color = Color(1.0, 0.95, 0.35, 0.0)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(flash)

	var banner_bg := ColorRect.new()
	banner_bg.color = Color(0.0, 0.0, 0.0, 0.6)
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.x == 0:
		vp_size = Vector2(1280, 720)
	banner_bg.position = Vector2(0, vp_size.y * 0.42)
	banner_bg.size = Vector2(vp_size.x, 56 + maxf(0.0, _text_line_h(TextScale.scaled(22)) - 24.0))
	banner_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(banner_bg)

	var banner_lbl := Label.new()
	banner_lbl.text = "AUTOGRIND STOPPED — %s" % reason.to_upper()
	banner_lbl.position = Vector2(0, vp_size.y * 0.42 + 16)
	banner_lbl.size = Vector2(vp_size.x, maxf(24.0, _text_line_h(TextScale.scaled(22))))
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_lbl.add_theme_font_size_override("font_size", TextScale.scaled(22))
	banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
	banner_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(banner_lbl)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(flash, "color:a", 0.55, 0.12)
	tween.chain().tween_property(flash, "color:a", 0.0, GRIND_STOP_BANNER_SEC - 0.12)
	tween.chain().tween_callback(func():
		if is_instance_valid(layer):
			layer.queue_free()
	)


func _show_autogrind_summary(stats: Dictionary, reason: String) -> void:
	if _autogrind_summary and is_instance_valid(_autogrind_summary):
		return

	var summary_layer = CanvasLayer.new()
	summary_layer.layer = 60
	add_child(summary_layer)

	var AutogrindSummaryClass = load("res://src/ui/autogrind/AutogrindSummary.gd")
	_autogrind_summary = AutogrindSummaryClass.new()
	_autogrind_summary.set_anchors_preset(Control.PRESET_FULL_RECT)
	summary_layer.add_child(_autogrind_summary)

	_autogrind_summary.setup(stats, reason)
	# 2026-07-14 playtest: _stop_autogrind pops all locks + resumes exploration, so without this the player was walking the overworld with the summary modal on top of them.
	if InputLockManager:
		InputLockManager.push_lock("autogrind_summary")
	_autogrind_summary.dismissed.connect(func():
		if InputLockManager:
			InputLockManager.pop_lock("autogrind_summary")
		summary_layer.queue_free()
		_autogrind_summary = null
	)


func _on_autogrind_tier_changed(new_tier: int) -> void:
	if new_tier == 1:  # DASHBOARD
		SoundManager.play_ui("tier_zoom_out")
		_show_autogrind_dashboard()
		if _autogrind_overlay and is_instance_valid(_autogrind_overlay):
			_autogrind_overlay.visible = false
	else:  # ACCELERATED
		SoundManager.play_ui("tier_zoom_in")
		_hide_autogrind_dashboard()
		if _autogrind_overlay and is_instance_valid(_autogrind_overlay):
			_autogrind_overlay.visible = true

	if _autogrind_ui and is_instance_valid(_autogrind_ui):
		_autogrind_ui.on_tier_changed(new_tier)


func _toggle_autogrind_pause() -> void:
	"""Toggle pause/resume on the autogrind session."""
	if not _autogrind_controller or not is_instance_valid(_autogrind_controller):
		return

	if _autogrind_controller.is_paused():
		_autogrind_controller.resume_grind()
	else:
		_autogrind_controller.pause_grind()


## P, or the pad's battle_toggle_auto, over a field no screen or transition owns, while a grind waits.
func _is_grind_resume_press(event: InputEvent) -> bool:
	if current_state != LoopState.EXPLORATION or _autogrind_controller == null or not is_instance_valid(_autogrind_controller):
		return false
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P) \
			or (event is InputEventJoypadButton and event.is_action_pressed("battle_toggle_auto"))
	return pressed and _autogrind_controller.is_paused() and not _in_exploration_transition() and not _a_screen_owns_the_field()


func _resume_paused_grind() -> void:
	current_state = LoopState.AUTOGRIND
	if _exploration_scene and is_instance_valid(_exploration_scene) and _exploration_scene.has_method("pause"):
		_exploration_scene.pause()  # as at the start: nobody walks into a fight in the second before the grind's own
	_autogrind_controller.resume_grind()


func _on_autogrind_paused() -> void:
	"""Handle autogrind session pause."""
	# Return to exploration while paused so the player can move around.
	# MUST await — see _on_battle_ended; the summary overlay update
	# below otherwise fires against a half-loaded scene on Android web.
	if not _exploration_scene or not is_instance_valid(_exploration_scene):
		await _return_to_exploration()

	# Update overlay to show paused state
	var summary = _autogrind_overlay.get_node_or_null("SummaryLabel") if _autogrind_overlay and is_instance_valid(_autogrind_overlay) else null
	if summary:
		## Was "Press P" for everyone; a pad resumes on battle_toggle_auto and has no P.
		summary.text = "|| PAUSED — Press %s to Resume" % AutogrindInputHelper.pause_hint()
		summary.add_theme_color_override("font_color", Color(1.0, 0.7, 0.3))

	if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard) and _autogrind_dashboard.has_method("set_paused"):
		_autogrind_dashboard.set_paused(true)
	## One derivation shared by both surfaces, so the badge can never name a different button than the
	## toast did -- and so the count this file's pause-hint guard pins does not move.
	_show_autogrind_paused_badge("Autogrind paused. Press %s to resume." % AutogrindInputHelper.pause_hint())
	SoundManager.play_ui("grind_stop_manual")
	print("[AUTOGRIND] Session paused")


func _on_autogrind_resumed() -> void:
	"""Handle autogrind session resume."""
	if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard) and _autogrind_dashboard.has_method("set_paused"):
		_autogrind_dashboard.set_paused(false)
	var summary = _autogrind_overlay.get_node_or_null("SummaryLabel") if _autogrind_overlay and is_instance_valid(_autogrind_overlay) else null
	if summary:
		summary.add_theme_color_override("font_color", Color(1.0, 1.0, 0.4))

	_hide_autogrind_paused_badge()
	SoundManager.play_ui("autobattle_on")
	SoundManager.play_music("autogrind")
	print("[AUTOGRIND] Session resumed")


func _on_autogrind_region_advanced(from_region: String, to_region: String, world_num: int) -> void:
	"""Handle auto-advance to next world region during autogrind."""
	_set_current_map_id(to_region)
	_current_terrain = to_region
	if has_node("/root/GameState"):
		GameState.current_world = world_num

	var world_names = {
		1: "Medieval", 2: "Suburban", 3: "Steampunk",
		4: "Industrial", 5: "Futuristic", 6: "Abstract"
	}
	var world_name = world_names.get(world_num, "World %d" % world_num)

	# Visual warp transition
	_show_region_warp_transition(world_num, world_name)

	# Add to battle log
	_autogrind_battle_summaries.append("[color=#ff88ff]>>> ADVANCED TO WORLD %d: %s <<<[/color]" % [world_num, world_name.to_upper()])
	if _autogrind_battle_summaries.size() > 50:
		_autogrind_battle_summaries.remove_at(0)

	# Update dashboard if active
	if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard):
		var stats = _autogrind_controller.get_grind_stats() if _autogrind_controller and is_instance_valid(_autogrind_controller) else {}
		_autogrind_dashboard.refresh(stats, to_region)

	# Play tier transition sound for the warp feel
	SoundManager.play_ui("tier_zoom_out")

	# Tutorial hint on first world transition
	TutorialHints.show(self, "world_transition")

	print("[AUTOGRIND] Region advanced: %s -> %s (World %d)" % [from_region, to_region, world_num])


## Holds the line until a console exists to print it. Cleared only on a SUCCESSFUL log, so an event
## that fires while no battle scene is up survives to the next battle end rather than being dropped.
## Latest wins: two events before one log is rare, and a stale older line is worse than a missed one.
var _pending_fatigue_line: String = ""


## The six descriptions are authored in AutogrindSystem.check_fatigue_event and say what actually
## happened — "Inventory anomaly", "Reality fold — experience amplified!". Before this they reached
## nobody, and a player whose MP drained read the same words as one who gained 50% EXP.
func _on_autogrind_fatigue_event(_event_type: String, description: String) -> void:
	_pending_fatigue_line = "[FATIGUE #%d] %s" % [AutogrindSystem.fatigue_events_triggered, description]


func _on_autogrind_corruption_band(band: String, level: float) -> void:
	# One toast per band crossed this session — the signal is already deduped per band by AutogrindSystem.
	var msg: String
	match band:
		"warning":
			msg = "Corruption warning — reality is thinning (%.2f / 5.0)" % level
		"danger":
			msg = "Corruption DANGER — meta-boss risk high (%.2f / 5.0)" % level
		"critical":
			msg = "Corruption CRITICAL — collapse imminent (%.2f / 5.0)" % level
		_:
			msg = "Corruption %s — %.2f / 5.0" % [band, level]
	_show_autogrind_toast(msg)
	_autogrind_battle_summaries.append("[color=#ff6688]>>> CORRUPTION %s: %.2f / 5.0 <<<[/color]" % [band.to_upper(), level])
	if _autogrind_battle_summaries.size() > 50:
		_autogrind_battle_summaries.remove_at(0)


## A crack the player is STAYING in. The auto-advance path gets the warp overlay; this one had a
## print, and the reward penalty is live either way — up to -75% at max crack level.
func _on_autogrind_region_cracked_in_place(region_id: String, crack_level: int, reward_penalty: float) -> void:
	var pct: int = int(round(reward_penalty * 100.0))
	_show_autogrind_toast("REGION CRACKED (level %d) — rewards now -%d%% here" % [crack_level, pct])
	_autogrind_battle_summaries.append("[color=#ff6644]>>> REGION CRACKED level %d — REWARDS -%d%% (monsters adapting) <<<[/color]" % [crack_level, pct])
	if _autogrind_battle_summaries.size() > 50:
		_autogrind_battle_summaries.remove_at(0)


## The collapse itself, on the surface the player is actually watching. Mirrors the corruption-band
## handler above: a toast plus a line in the battle summary, because the console the grind runs in is
## BattleScene's, not AutogrindUI's.
## The collapse toast lands and then the multiplier silently stops climbing for ten battles.
## Naming the cap and the countdown is the difference between a consequence and a bug report.
func _on_autogrind_post_collapse_penalty(capped_max: float, battles: int) -> void:
	var msg: String = "AFTERSHOCK — efficiency capped at %.1fx for %d battles" % [capped_max, battles]
	_show_autogrind_toast(msg)
	_autogrind_battle_summaries.append("[color=#ff8844]%s[/color]" % msg)
	if _autogrind_battle_summaries.size() > 50:
		_autogrind_battle_summaries.remove_at(0)


func _on_autogrind_post_collapse_expired(restored_max: float) -> void:
	var msg: String = "Aftershock passed — efficiency cap restored to %.1fx" % restored_max
	_show_autogrind_toast(msg)
	_autogrind_battle_summaries.append("[color=#44ff44]%s[/color]" % msg)
	if _autogrind_battle_summaries.size() > 50:
		_autogrind_battle_summaries.remove_at(0)


func _on_autogrind_system_collapse() -> void:
	var n: int = AutogrindSystem.collapse_count
	_show_autogrind_toast("SYSTEM COLLAPSE #%d — reality is fragmenting" % n)
	_autogrind_battle_summaries.append("[color=#ff4444]>>> SYSTEM COLLAPSE #%d — REALITY IS FRAGMENTING <<<[/color]" % n)
	if _autogrind_battle_summaries.size() > 50:
		_autogrind_battle_summaries.remove_at(0)


## Same reason: the boss ARRIVES on screen and nothing said where it came from.
func _on_autogrind_meta_boss_spawned(boss_name: String) -> void:
	var shown: String = boss_name if boss_name != "" else "an unnamed entity"
	_show_autogrind_toast("META-BOSS: %s has noticed you" % shown)
	_autogrind_battle_summaries.append("[color=#ff66ff]>>> META-BOSS SPAWNED: %s <<<[/color]" % shown)
	if _autogrind_battle_summaries.size() > 50:
		_autogrind_battle_summaries.remove_at(0)


func _on_autogrind_region_rotation_suggested(current_region_id: String, suggested: Dictionary, adaptation_level: float) -> void:
	# Advisory toast — no auto-move; player decides. Fires at most once per region per session (dedup lives in AutogrindSystem).
	var world_names := {
		1: "Medieval", 2: "Suburban", 3: "Steampunk",
		4: "Industrial", 5: "Futuristic", 6: "Abstract"
	}
	var msg: String
	if suggested.is_empty():
		msg = "Adaptation %.1f — monsters here have adapted. No new region available." % adaptation_level
	else:
		var zone_name: String = str(suggested.get("name", suggested.get("region", "next zone")))
		msg = "Consider moving to %s — monsters here have adapted (Adapt %.1f)" % [zone_name, adaptation_level]
	_show_autogrind_toast(msg)
	_autogrind_battle_summaries.append("[color=#ffaa44]>>> ADAPTATION ADVISORY: %s <<<[/color]" % msg)
	if _autogrind_battle_summaries.size() > 50:
		_autogrind_battle_summaries.remove_at(0)
	SoundManager.play_ui("menu_move")
	print("[AUTOGRIND] Region rotation suggested: %s -> %s (adaptation %.2f)" % [current_region_id, suggested.get("region", "n/a"), adaptation_level])


func _show_region_warp_transition(world_num: int, world_name: String) -> void:
	"""Cinematic warp overlay when auto-advancing to a new world region."""
	var layer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)

	var vp_size = get_viewport().get_visible_rect().size
	if vp_size.x == 0:
		vp_size = Vector2(1280, 720)

	# Flash overlay
	var flash = ColorRect.new()
	flash.color = Color(1.0, 1.0, 1.0, 0.0)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(flash)

	# Dark backdrop for text
	var backdrop = ColorRect.new()
	backdrop.color = Color(0.02, 0.01, 0.05, 0.0)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(backdrop)

	# "REGION CRACKED" title
	var title = Label.new()
	title.text = "REGION CRACKED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var warp_top: float = vp_size.y * 0.35
	var title_h := maxf(40.0, _text_line_h(TextScale.scaled(28)))
	title.position = Vector2(0, warp_top)
	title.size = Vector2(vp_size.x, title_h)
	title.add_theme_font_size_override("font_size", TextScale.scaled(28))
	title.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
	title.modulate.a = 0.0
	layer.add_child(title)

	# World name subtitle
	var subtitle = Label.new()
	subtitle.text = "Warping to World %d: %s" % [world_num, world_name]
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sub_h := maxf(30.0, _text_line_h(TextScale.scaled(18)))
	subtitle.position = Vector2(0, warp_top + title_h)
	subtitle.size = Vector2(vp_size.x, sub_h)
	subtitle.add_theme_font_size_override("font_size", TextScale.scaled(18))
	subtitle.add_theme_color_override("font_color", Color(1.0, 1.0, 0.4))
	subtitle.modulate.a = 0.0
	layer.add_child(subtitle)

	# "Enemies reset for new region" hint
	var hint = Label.new()
	hint.text = "Enemy adaptation reset — fresh hunting grounds!"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(0, warp_top + title_h + sub_h + 6.0)
	hint.size = Vector2(vp_size.x, maxf(24.0, _text_line_h(TextScale.scaled(14))))
	hint.add_theme_font_size_override("font_size", TextScale.scaled(14))
	hint.add_theme_color_override("font_color", Color(0.5, 0.9, 0.5))
	hint.modulate.a = 0.0
	layer.add_child(hint)

	# Animation: flash → dark → text → fade out
	var tween = create_tween()
	# White flash (0.15s)
	tween.tween_property(flash, "color:a", 0.7, 0.15)
	tween.tween_property(flash, "color:a", 0.0, 0.2)
	# Dark backdrop fades in
	tween.parallel().tween_property(backdrop, "color:a", 0.85, 0.3)
	# Text fades in
	tween.tween_property(title, "modulate:a", 1.0, 0.3)
	tween.parallel().tween_property(subtitle, "modulate:a", 1.0, 0.3)
	tween.tween_property(hint, "modulate:a", 1.0, 0.2)
	# Hold (1.5s)
	tween.tween_interval(1.5)
	# Fade everything out
	tween.tween_property(title, "modulate:a", 0.0, 0.4)
	tween.parallel().tween_property(subtitle, "modulate:a", 0.0, 0.4)
	tween.parallel().tween_property(hint, "modulate:a", 0.0, 0.4)
	tween.parallel().tween_property(backdrop, "color:a", 0.0, 0.4)
	# Cleanup
	tween.tween_callback(layer.queue_free)


func _create_autogrind_overlay() -> void:
	if _autogrind_overlay and is_instance_valid(_autogrind_overlay):
		return

	_autogrind_overlay_layer = CanvasLayer.new()
	_autogrind_overlay_layer.layer = 40
	add_child(_autogrind_overlay_layer)

	_autogrind_overlay = Control.new()
	_autogrind_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_autogrind_overlay_layer.add_child(_autogrind_overlay)

	var vp_size = get_viewport().get_visible_rect().size
	if vp_size.x == 0 or vp_size.y == 0:
		vp_size = Vector2(1280, 720)

	## The stats strip grows with Text Size; the bar and the hints below it make room by its real height (42 at 1.0x).
	var strip_h: float = AutogrindStatsStrip.height_for_width(vp_size.x - 8)
	var bar_height = 148.0 + maxf(0.0, strip_h - 42.0)
	var bar_bg = ColorRect.new()
	bar_bg.color = Color(0.03, 0.02, 0.06, 0.85)
	bar_bg.position = Vector2(0, vp_size.y - bar_height)
	bar_bg.size = Vector2(vp_size.x, bar_height)
	_autogrind_overlay.add_child(bar_bg)

	var border = ColorRect.new()
	border.color = Color(0.5, 0.4, 0.6, 0.8)
	border.position = Vector2(0, vp_size.y - bar_height)
	border.size = Vector2(vp_size.x, 2)
	_autogrind_overlay.add_child(border)

	# Summary line — big and readable
	var summary = Label.new()
	summary.name = "SummaryLabel"
	summary.text = "Battle #1 | EXP: 0 | Streak: 0 | Efficiency: 1.0x"
	summary.position = Vector2(16, vp_size.y - bar_height + 6)
	summary.size = Vector2(vp_size.x - 32, 24)
	summary.add_theme_font_size_override("font_size", 16)
	summary.add_theme_color_override("font_color", Color(1.0, 1.0, 0.4))
	_autogrind_overlay.add_child(summary)

	# Party HP/MP bars — compact row
	var party_container = Control.new()
	party_container.name = "PartyBars"
	party_container.position = Vector2(12, vp_size.y - bar_height + 30)
	party_container.size = Vector2(vp_size.x - 24, 28)
	_autogrind_overlay.add_child(party_container)

	var slot_w = (vp_size.x - 32) / max(party.size(), 1)
	# Tick 269: strict-5 party — was capped at 4. slot_w is already
	# derived from party.size() so the 5th slot was correctly sized
	# but never filled (silent empty column).
	for i in range(min(party.size(), 5)):
		var member = party[i]
		if not member is Combatant:
			continue

		var x = i * slot_w
		# Name
		var name_lbl = Label.new()
		name_lbl.name = "Name_%d" % i
		name_lbl.text = member.combatant_name.left(8)
		name_lbl.position = Vector2(x, 0)
		name_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
		name_lbl.add_theme_color_override("font_color", Color(0.8, 0.8, 0.9))
		party_container.add_child(name_lbl)

		# HP bar background
		var bar_w = slot_w - 12
		var hp_bg = ColorRect.new()
		hp_bg.color = Color(0.15, 0.05, 0.05)
		hp_bg.position = Vector2(x, 14)
		hp_bg.size = Vector2(bar_w, 6)
		party_container.add_child(hp_bg)

		# HP bar fill
		var hp_fill = ColorRect.new()
		hp_fill.name = "HP_%d" % i
		hp_fill.color = Color(0.2, 0.8, 0.2)
		hp_fill.position = Vector2(x, 14)
		hp_fill.size = Vector2(bar_w, 6)
		party_container.add_child(hp_fill)

		# MP bar background
		var mp_bg = ColorRect.new()
		mp_bg.color = Color(0.05, 0.05, 0.15)
		mp_bg.position = Vector2(x, 22)
		mp_bg.size = Vector2(bar_w, 4)
		party_container.add_child(mp_bg)

		# MP bar fill
		var mp_fill = ColorRect.new()
		mp_fill.name = "MP_%d" % i
		mp_fill.color = Color(0.3, 0.4, 0.9)
		mp_fill.position = Vector2(x, 22)
		mp_fill.size = Vector2(bar_w, 4)
		party_container.add_child(mp_fill)

	# Battle log — last 5 outcomes, right side of party bars row
	var log_rtl = RichTextLabel.new()
	log_rtl.name = "BattleLog"
	log_rtl.bbcode_enabled = true
	log_rtl.scroll_following = true
	log_rtl.position = Vector2(vp_size.x * 0.55, vp_size.y - bar_height + 30)
	log_rtl.size = Vector2(vp_size.x * 0.43, 28)
	log_rtl.add_theme_font_size_override("normal_font_size", TextScale.scaled(14))
	log_rtl.add_theme_color_override("default_color", Color(0.7, 0.7, 0.8))
	log_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_autogrind_overlay.add_child(log_rtl)

	# Stats strip
	var strip = AutogrindStatsStrip.new()
	strip.name = "StatsStrip"
	strip.position = Vector2(4, vp_size.y - bar_height + 62)
	strip.size = Vector2(vp_size.x - 8, strip_h)
	_autogrind_overlay.add_child(strip)

	# Control hints
	var hints = Label.new()
	hints.name = "HintsLabel"
	hints.text = AutogrindInputHelper.grind_hud_strip()
	hints.position = Vector2(16, vp_size.y - bar_height + 112 + maxf(0.0, strip_h - 42.0))
	hints.size = Vector2(vp_size.x - 32, 24)
	hints.add_theme_font_size_override("font_size", TextScale.scaled(14))
	hints.add_theme_color_override("font_color", Color(0.6, 0.6, 0.7))
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_autogrind_overlay.add_child(hints)
	# Built once, and a grind runs for a long time unattended — a pad plugged in or pulled out
	# mid-session has to re-render this, or it names buttons for a device that is gone.
	if InputProfileManager and not InputProfileManager.input_device_changed.is_connected(_refresh_autogrind_hints):
		InputProfileManager.input_device_changed.connect(_refresh_autogrind_hints)


## Mirrors BattleScene._refresh_input_hint_bar: the strip is derived, so a device change re-derives it.
func _refresh_autogrind_hints(_connected: bool = true) -> void:
	if not is_instance_valid(_autogrind_overlay):
		return
	var lbl := _autogrind_overlay.find_child("HintsLabel", true, false)
	if lbl and lbl is Label:
		(lbl as Label).text = AutogrindInputHelper.grind_hud_strip()


func _update_autogrind_overlay(stats: Dictionary) -> void:
	if not _autogrind_overlay or not is_instance_valid(_autogrind_overlay):
		return

	var summary = _autogrind_overlay.get_node_or_null("SummaryLabel")
	if summary:
		var battles = stats.get("battles_won", 0)
		var exp = stats.get("total_exp", 0)
		var wins = stats.get("consecutive_wins", 0)
		var eff = stats.get("efficiency", 1.0)
		var turbo_txt = " TURBO" if BattleManager.turbo_mode else ""
		var tier_txt = ""
		if _autogrind_controller and is_instance_valid(_autogrind_controller):
			var tier = _autogrind_controller.get_current_tier()
			if _autogrind_controller.headless_mode:
				tier_txt = " [LUDICROUS]"
			elif tier == 1:  # DASHBOARD
				tier_txt = " [DASHBOARD]"
			else:
				tier_txt = " [ACCELERATED]"
		summary.text = "Battle #%d | EXP: %d | Streak: %d | Efficiency: %.1fx%s%s" % [battles, exp, wins, eff, turbo_txt, tier_txt]

	# Update party HP/MP bars
	var party_bars = _autogrind_overlay.get_node_or_null("PartyBars")
	if party_bars:
		var vp_size = get_viewport().get_visible_rect().size
		if vp_size.x == 0:
			vp_size = Vector2(1280, 720)
		var slot_w = (vp_size.x - 32) / max(party.size(), 1)
		var bar_w = slot_w - 12
		var char_exp = stats.get("per_character_exp", {})
		# Tick 269: strict-5 party — was capped at 4 (matching the
		# initial build above; both sites needed bumping together).
		for i in range(min(party.size(), 5)):
			var member = party[i]
			if not member is Combatant:
				continue
			# Update name with session EXP total
			var name_lbl = party_bars.get_node_or_null("Name_%d" % i)
			if name_lbl:
				var member_exp = char_exp.get(member.combatant_name, 0)
				if member_exp > 0:
					name_lbl.text = "%s +%d" % [member.combatant_name.left(6), member_exp]
				else:
					name_lbl.text = member.combatant_name.left(8)
			var hp_fill = party_bars.get_node_or_null("HP_%d" % i)
			if hp_fill:
				var hp_pct = member.current_hp / max(float(member.max_hp), 1.0)
				hp_fill.size.x = bar_w * hp_pct
				if hp_pct > 0.5:
					hp_fill.color = Color(0.2, 0.8, 0.2)
				elif hp_pct > 0.25:
					hp_fill.color = Color(0.8, 0.7, 0.1)
				else:
					hp_fill.color = Color(0.9, 0.2, 0.2)
			var mp_fill = party_bars.get_node_or_null("MP_%d" % i)
			if mp_fill:
				var mp_pct = member.current_mp / max(float(member.max_mp), 1.0)
				mp_fill.size.x = bar_w * mp_pct

	# Update battle log with last 5 summaries
	var log_rtl = _autogrind_overlay.get_node_or_null("BattleLog")
	if log_rtl and log_rtl is RichTextLabel:
		log_rtl.clear()
		var show_count = min(_autogrind_battle_summaries.size(), 5)
		var start_idx = _autogrind_battle_summaries.size() - show_count
		for i in range(start_idx, _autogrind_battle_summaries.size()):
			log_rtl.append_text(_autogrind_battle_summaries[i] + "\n")

	var strip = _autogrind_overlay.get_node_or_null("StatsStrip")
	if strip and strip.has_method("refresh"):
		var region_id = _current_map_id.replace(" ", "_").to_lower()
		strip.refresh(stats, region_id)


func _destroy_autogrind_overlay() -> void:
	_hide_autogrind_paused_badge()
	if _autogrind_overlay and is_instance_valid(_autogrind_overlay):
		_autogrind_overlay.queue_free()
		_autogrind_overlay = null
	if _autogrind_overlay_layer and is_instance_valid(_autogrind_overlay_layer):
		_autogrind_overlay_layer.queue_free()
		_autogrind_overlay_layer = null


func _show_controller_overlay(context_source: Callable) -> void:
	if has_node("/root/GameState"):
		if not GameState.show_controller_overlay:
			return

	if not _controller_overlay:
		_controller_overlay_layer = CanvasLayer.new()
		_controller_overlay_layer.layer = 55  # Above battle scenes and menus
		add_child(_controller_overlay_layer)

		_controller_overlay = ControllerOverlay.new()
		# Placement belongs to the overlay now — it re-anchors on size_changed; this baked it once.
		_controller_overlay_layer.add_child(_controller_overlay)

	_controller_overlay.set_context_source(context_source)
	_controller_overlay.visible = true


## The legend outlives any one battle, so the rect it avoids is re-declared per scene and dropped when
## there is no panel to avoid -- otherwise it would keep dodging a panel that is no longer on screen.
func _keep_controller_overlay_off_the_party_panel(scene: Node) -> void:
	if not _controller_overlay or not is_instance_valid(_controller_overlay):
		return
	if not _controller_overlay.has_method("set_keep_clear_rect"):
		return
	var panel: Control = scene.get_node_or_null("UI/PartyStatusPanel") if scene != null and is_instance_valid(scene) else null
	_controller_overlay.set_keep_clear_rect(panel.get_global_rect() if panel != null else Rect2())


func _hide_controller_overlay() -> void:
	if _controller_overlay and is_instance_valid(_controller_overlay):
		_controller_overlay.visible = false


func _destroy_controller_overlay() -> void:
	if _controller_overlay and is_instance_valid(_controller_overlay):
		_controller_overlay.queue_free()
		_controller_overlay = null
	if _controller_overlay_layer and is_instance_valid(_controller_overlay_layer):
		_controller_overlay_layer.queue_free()
		_controller_overlay_layer = null


func _show_autogrind_dashboard() -> void:
	if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard):
		_autogrind_dashboard.visible = true
		return

	var DashboardClass = load("res://src/ui/autogrind/AutogrindDashboard.gd")
	_autogrind_dashboard = DashboardClass.new()
	_autogrind_dashboard.set_anchors_preset(Control.PRESET_FULL_RECT)

	if _autogrind_ui_layer and is_instance_valid(_autogrind_ui_layer):
		_autogrind_ui_layer.add_child(_autogrind_dashboard)
	else:
		add_child(_autogrind_dashboard)

	_autogrind_dashboard.pause_requested.connect(_toggle_autogrind_pause)
	_autogrind_dashboard.exit_requested.connect(func(): _stop_autogrind("Manual stop"))
	_autogrind_dashboard.adjust_rules_requested.connect(_on_dashboard_adjust_rules)
	_autogrind_dashboard.tier_cycle_requested.connect(func():
		if _autogrind_controller and is_instance_valid(_autogrind_controller):
			_autogrind_controller.cycle_tier()
	)

	# Show ludicrous speed indicator if headless mode is active
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		if _autogrind_dashboard.has_method("set_ludicrous_mode"):
			_autogrind_dashboard.set_ludicrous_mode(_autogrind_controller.headless_mode)
		## A dashboard opened mid-pause (tier cycle) must say so too.
		if _autogrind_dashboard.has_method("set_paused"):
			_autogrind_dashboard.set_paused(_autogrind_controller.is_paused())

	print("[AUTOGRIND] Dashboard shown (Tier 2)")


## The dashboard advertised "Adjust Rules", classified the button, and emitted
## adjust_rules_requested -- which NOTHING connected. The whole flow already existed on AutogrindUI
## with one caller, `_monitor.adjust_rules_requested`, and AutogrindMonitor can never be built (its
## only constructor sits inside a callback connected only in that constructor). So the feature was
## authored, complete, and had no route from any live surface.
func _on_dashboard_adjust_rules() -> void:
	if _autogrind_ui == null or not is_instance_valid(_autogrind_ui):
		return
	if not _autogrind_ui.has_method("open_rules_editor"):
		return
	# Hidden FIRST, and that is load-bearing: the dashboard's own _input gates on `visible` and maps
	# ui_cancel to exit_requested, so leaving it up means Cancel-to-close-the-editor stops the grind.
	if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard):
		_autogrind_dashboard.visible = false
	var editor: Control = _autogrind_ui.open_rules_editor()
	if editor == null:
		if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard):
			_autogrind_dashboard.visible = true
		return
	editor.closed.connect(func() -> void:
		if _is_autogrinding and _autogrind_dashboard and is_instance_valid(_autogrind_dashboard):
			_autogrind_dashboard.visible = true
	)


func _hide_autogrind_dashboard() -> void:
	if _autogrind_dashboard and is_instance_valid(_autogrind_dashboard):
		_autogrind_dashboard.queue_free()
		_autogrind_dashboard = null
	print("[AUTOGRIND] Dashboard hidden (back to Tier 1)")


func _on_ui_tier_cycle_requested() -> void:
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		_autogrind_controller.cycle_tier()


## The party's one bag, plus this member when a probe calls in before they are on `party`.
func _autogrind_item_bag(member: Combatant) -> Array:
	var bag: Array = []
	for m in party:
		if m != null and is_instance_valid(m):
			bag.append(m)
	if member != null and is_instance_valid(member) and not (member in bag):
		bag.append(member)
	return bag


## Between battles the drink is the item itself, taken from the shared bag. The leader holds the drops.
## A scratch used to be enough: every damaged member drank after every fight, and seven starting
## items were gone by battle 2-3, which ended sessions on the item_depleted rule rather than on play.
## Half, matching the MP line directly below both call sites, which has always gated at 0.5.
const AUTOGRIND_HEAL_AT: float = 0.5


## Shared by BOTH post-battle heal loops -- they are the sibling pair this rule must not drift across.
func _autogrind_should_drink(member: Combatant) -> bool:
	if member == null or not is_instance_valid(member) or not member.is_alive:
		return false
	if member.max_hp <= 0:
		return false
	return float(member.current_hp) < float(member.max_hp) * AUTOGRIND_HEAL_AT


func _autogrind_heal_member(member: Combatant) -> void:
	var bag: Array = _autogrind_item_bag(member)
	for item_id in AutogrindSystem.heal_items_by_preference(member, bag):
		if ItemSystem == null or ItemSystem.party_item_count(bag, item_id) <= 0:
			continue
		var before := member.current_hp
		var targets: Array[Combatant] = [member]
		if not ItemSystem.use_item(member, item_id, targets):
			continue
		if not ItemSystem.take_party_item(member, bag, item_id):
			push_warning("[AUTOGRIND] %s's %s landed but the bag could not pay" % [member.combatant_name, item_id])
			return
		AutogrindSystem.track_item_consumed(item_id)
		print("[AUTOGRIND] %s used %s (healed %d HP)" % [member.combatant_name, item_id, member.current_hp - before])
		return


func _autogrind_restore_mp(member: Combatant) -> void:
	var bag: Array = _autogrind_item_bag(member)
	for item_id in AutogrindSystem.RESTORE_MP_ITEM_ORDER:
		if ItemSystem == null or ItemSystem.party_item_count(bag, item_id) <= 0:
			continue
		var before := member.current_mp
		var targets: Array[Combatant] = [member]
		if not ItemSystem.use_item(member, item_id, targets):
			continue
		if not ItemSystem.take_party_item(member, bag, item_id):
			push_warning("[AUTOGRIND] %s's %s landed but the bag could not pay" % [member.combatant_name, item_id])
			return
		AutogrindSystem.track_item_consumed(item_id)
		print("[AUTOGRIND] %s used %s (restored %d MP)" % [member.combatant_name, item_id, member.current_mp - before])
		return


func _autogrind_save_snapshot() -> void:
	"""Save a grind snapshot for pause/resume recovery."""
	if not _autogrind_controller or not is_instance_valid(_autogrind_controller):
		return
	var ctrl_snapshot = _autogrind_controller.serialize_snapshot()
	AutogrindSystem.save_grind_snapshot(ctrl_snapshot)


func _resume_autogrind() -> void:
	"""Resume a previously saved autogrind session."""
	var snapshot = AutogrindSystem.load_grind_snapshot()
	if snapshot.is_empty():
		print("[AUTOGRIND] No snapshot to resume")
		return

	var ctrl_data = snapshot.get("controller", {})
	var sys_data = snapshot.get("system", {})
	var config = ctrl_data.get("config", {})

	# Inject headless_mode into config so _start_autogrind sets it correctly
	# (controller reads ludicrous_speed from config during start_grind)
	if ctrl_data.get("headless_mode", false) and not config.has("ludicrous_speed"):
		config["ludicrous_speed"] = true

	# Start autogrind first (this resets system state to zero)
	_start_autogrind(config)
	## A party under a stop rule ends the session inside that call. Restoring onto it and clearing the snapshot deleted the paused session.
	if not _is_autogrinding or _autogrind_controller == null or not is_instance_valid(_autogrind_controller):
		print("[AUTOGRIND] Resume ended during start — snapshot kept")
		return

	# THEN restore system state on top (overrides the zeros from start_autogrind)
	AutogrindSystem.restore_system_from_snapshot(sys_data)

	# Restore controller-specific state (tier, headless, terrain)
	if _autogrind_controller and is_instance_valid(_autogrind_controller):
		_autogrind_controller.restore_from_snapshot(ctrl_data)

	# Clear the snapshot now that we've successfully resumed
	AutogrindSystem.clear_grind_snapshot()

	print("[AUTOGRIND] Session resumed from snapshot (%d battles, %d EXP)" % [
		sys_data.get("battles_completed", 0), sys_data.get("total_exp_gained", 0)])


func _exit_tree() -> void:
	"""Save snapshot on exit if grinding, then disconnect signals"""
	if _is_autogrinding and _autogrind_controller and is_instance_valid(_autogrind_controller):
		_autogrind_save_snapshot()
		print("[AUTOGRIND] Snapshot saved on exit")
	if _exploration_scene and is_instance_valid(_exploration_scene):
		if _exploration_scene.has_signal("battle_triggered") and _exploration_scene.is_connected("battle_triggered", _on_exploration_battle_triggered):
			_exploration_scene.disconnect("battle_triggered", _on_exploration_battle_triggered)
		if _exploration_scene.has_signal("area_transition") and _exploration_scene.is_connected("area_transition", _on_area_transition):
			_exploration_scene.disconnect("area_transition", _on_area_transition)
		_exploration_scene.queue_free()
		_exploration_scene = null

	if _title_screen and is_instance_valid(_title_screen):
		if _title_screen.is_connected("new_game_selected", _on_title_new_game):
			_title_screen.disconnect("new_game_selected", _on_title_new_game)
		if _title_screen.is_connected("continue_selected", _on_title_continue):
			_title_screen.disconnect("continue_selected", _on_title_continue)
		if _title_screen.is_connected("settings_selected", _on_title_settings):
			_title_screen.disconnect("settings_selected", _on_title_settings)


func _get_milestone_text(battles: int) -> String:
	match battles:
		10: return "ADAPTATION Lv.1 — Enemies are learning..."
		20: return "ADAPTATION Lv.2 — Enemies growing stronger!"
		30: return "SYSTEM FATIGUE — Instability events possible!"
		50: return "DEEP GRIND — Maximum adaptation reached!"
		100: return "LEGENDARY SESSION — Reality is bending..."
		_: return "Milestone: %d battles!" % battles


func _load_failure_reason(slot: int) -> String:
	"""SaveSystem's own diagnosis of the last failed load, or a bounded fallback.

	Pulled rather than taken from a `load_failed` listener: SaveScreen's load path already
	writes its own banner, so a broadcast handler would double-toast the case that is already
	covered. Read immediately after load_game(), which clears the field on entry.
	"""
	var why: String = ""
	if SaveSystem and SaveSystem.has_method("last_load_reason"):
		why = str(SaveSystem.last_load_reason())
	return why if why != "" else "the save in slot %d would not load" % slot


func _on_any_save_failed(reason: String) -> void:
	"""Surface every save failure as a warning toast. Pre-fix, save_failed
	had no listeners — silent rejection was indistinguishable from
	'something is broken'. Now the player sees the actual blocker
	('Cannot save inside this room — leave to a village or overworld first')."""
	if not Toast:
		return
	var msg: String = reason if reason != "" else "Save failed"
	Toast.show_warning(self, msg)


func _on_any_save_completed(_slot: int) -> void:
	"""Fire a green 'Game Saved ✓ — <location>' toast whenever SaveSystem
	completes a save. The label is the place name (locations.json), the same
	words as the area banner and the save slot — not the title-cased map key.
	Falls back to the legacy short form when no map is loaded (title-screen
	debug saves) and to a readable key when the map has no authored name."""
	var location := ""
	if MapSystem and "current_map_id" in MapSystem and MapSystem.current_map_id:
		location = _get_location_display_name(str(MapSystem.current_map_id))
	Toast.show_save(self, location)


## Tick 178: surface save-corruption events. The signals were
## firing pre-fix with NO listeners — Scriptweaver / Necromancer
## actions silently corrupted the save and the player got zero
## visible feedback. Now: every corruption level increase shows
## a warning-color toast with the new level, and every NEW
## corruption effect shows a distinct danger-color toast.
func _on_save_corruption_increased(corruption_level: float) -> void:
	## Don't spam the player — only show the toast at meaningful
	## thresholds (10%, 25%, 50%, 75%, 100%) so an Edit Formula
	## that nudges level by 0.01 doesn't yield a noisy toast.
	var pct: int = int(corruption_level * 100.0)
	var prev_threshold: int = -1
	var thresholds: Array[int] = [10, 25, 50, 75, 100]
	for t in thresholds:
		if pct >= t:
			prev_threshold = t
	if prev_threshold < 0:
		return
	# Track which thresholds we've shown so we don't re-show every
	# add_corruption call between thresholds.
	if not has_meta("corruption_thresholds_shown"):
		set_meta("corruption_thresholds_shown", {})
	var shown: Dictionary = get_meta("corruption_thresholds_shown", {})
	if shown.has(prev_threshold):
		return
	shown[prev_threshold] = true
	set_meta("corruption_thresholds_shown", shown)
	Toast.show(self,
		"⚠ Save corruption: %d%%" % prev_threshold,
		Toast.WARNING_COLOR)


func _on_corruption_effect_added(effect: String) -> void:
	## Each new corruption effect is distinct and worth surfacing
	## immediately — these affect gameplay (visual_glitch, stat_drain,
	## etc.) so the player should know which effect just landed.
	var display: String = effect.replace("_", " ").to_upper()
	Toast.show(self,
		"⚠ Reality glitches: %s" % display,
		Toast.DANGER_COLOR)
	# One authored cue per effect; their levels were trimmed in SoundManager and never played.
	SoundManager.play_battle("corruption_gain_" + effect)


## Tick 179: Scriptweaver edits via modify_constant fire
## game_constant_modified. Pre-fix nobody listened — the player
## edited a constant and saw zero confirmation that it landed
## (modify_constant returns true but no UI surface). Toast format
## shows the constant name + the change ("3.0 → 4.5"). Uses
## DEFAULT_COLOR (yellow) since this is a player-initiated edit,
## not a corruption-induced event — different severity from the
## corruption Toasts above.
func _on_game_constant_modified(constant_name: String, old_value, new_value) -> void:
	var display_name: String = constant_name.replace("_", " ").capitalize()
	Toast.show(self,
		"✎ %s: %s → %s" % [display_name, str(old_value), str(new_value)],
		Toast.DEFAULT_COLOR)


## Tick 254: visible feedback when an event chat unlocks. Listener
## wired in _ready against PartyChatSystem.event_chat_unlocked, which
## fires from fire_event_flag the moment a registry entry transitions
## from locked to available.
func _on_event_chat_unlocked(_chat_id: String, title: String) -> void:
	# Defer to a CLEAN exploration moment — it fired over GAME OVER, then over the shop Buy menu (smoke-shot finds 2026-07-11). Unlock announcements aren't time-critical.
	_pending_chat_toasts.append(title)
	_flush_chat_toasts()


var _pending_chat_toasts: Array[String] = []


func _flush_chat_toasts() -> void:
	if _pending_chat_toasts.is_empty() or current_state != LoopState.EXPLORATION:
		return
	if InputLockManager and InputLockManager.is_locked():
		return
	if _overworld_menu and is_instance_valid(_overworld_menu):
		return
	for title in _pending_chat_toasts:
		Toast.show_success(self, "New party chat: %s" % title)
	_pending_chat_toasts.clear()


## Banners and this toast must agree. The rules live on BattleEnemySpawner so a third copy cannot drift back to +"s".
func _pluralize_monster_name(name: String) -> String:
	return BattleEnemySpawner.pluralize_monster_name(name)


func _on_bestiary_kill_milestone(_monster_id: String, monster_name: String, count: int) -> void:
	Toast.show_success(self, "%d %s defeated!" % [count, _pluralize_monster_name(monster_name)])


## A paused grind returns the player to the overworld, and its ONLY paused signal was a toast that
## fades after 2.8s -- so a paused session became indistinguishable from a lost one. Same place, same
## styling as that toast; it simply never fades out.
func _show_autogrind_paused_badge(text: String) -> void:
	_hide_autogrind_paused_badge()
	_autogrind_paused_layer = CanvasLayer.new()
	_autogrind_paused_layer.layer = 80
	add_child(_autogrind_paused_layer)

	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	if vp_size.x == 0:
		vp_size = Vector2(1280, 720)

	## It carries its OWN background instead of hunting for a free band. Measured: the first two
	## placements both landed on the battle hint panel (y 8..110) or the toast lane (y=80), and a
	## permanent badge cannot win a fight for space against transient panels it does not know about.
	var panel := PanelContainer.new()
	panel.name = "PausedBadgePanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.06, 0.05, 0.02, 0.93)
	box.border_color = Color(1.0, 0.7, 0.3, 0.95)
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.content_margin_left = 18.0
	box.content_margin_right = 18.0
	box.content_margin_top = 6.0
	box.content_margin_bottom = 6.0
	panel.add_theme_stylebox_override("panel", box)

	var label := Label.new()
	label.name = "PausedBadgeLabel"
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", TextScale.scaled(20))
	## The colour the orphaned overlay's own paused label used, kept so the intent survives it.
	label.add_theme_color_override("font_color", Color(1.0, 0.7, 0.3))
	panel.add_child(label)

	_autogrind_paused_layer.add_child(panel)
	panel.reset_size()
	panel.position = Vector2(roundf((vp_size.x - panel.size.x) * 0.5), 20.0)
	panel.modulate.a = 0.0

	var fade := create_tween()
	fade.tween_property(panel, "modulate:a", 1.0, 0.3)
	## Bound to the panel so a teardown kills the loop instead of leaving it tweening a freed node.
	var pulse := create_tween().bind_node(panel).set_loops()
	pulse.tween_interval(0.3)
	pulse.tween_property(panel, "modulate:a", 0.6, 0.8)
	pulse.tween_property(panel, "modulate:a", 1.0, 0.8)


func _hide_autogrind_paused_badge() -> void:
	if _autogrind_paused_layer and is_instance_valid(_autogrind_paused_layer):
		_autogrind_paused_layer.queue_free()
	_autogrind_paused_layer = null


## One line's drawn height at a font size: single-line text clamps to exactly this, so offsets stack from it.
static func _text_line_h(px: int) -> float:
	return ThemeDB.fallback_font.get_height(px)


func _show_autogrind_toast(text: String) -> void:
	var layer = CanvasLayer.new()
	layer.layer = 80
	add_child(layer)

	var label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var vp_size = get_viewport().get_visible_rect().size
	if vp_size.x == 0:
		vp_size = Vector2(1280, 720)
	label.position = Vector2(0, 80)
	var toast_h := maxf(40.0, _text_line_h(TextScale.scaled(20)))
	label.size = Vector2(vp_size.x, toast_h)
	label.add_theme_font_size_override("font_size", TextScale.scaled(20))
	label.add_theme_color_override("font_color", Color(1.0, 1.0, 0.4))
	label.modulate.a = 0.0
	layer.add_child(label)

	var shadow = Label.new()
	shadow.text = text
	shadow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shadow.position = Vector2(2, 82)
	shadow.size = Vector2(vp_size.x, toast_h)
	shadow.add_theme_font_size_override("font_size", TextScale.scaled(20))
	shadow.add_theme_color_override("font_color", Color(0, 0, 0, 0.6))
	shadow.modulate.a = 0.0
	layer.add_child(shadow)
	layer.move_child(shadow, 0)

	var tween = create_tween()
	tween.tween_property(label, "modulate:a", 1.0, 0.3)
	tween.parallel().tween_property(shadow, "modulate:a", 1.0, 0.3)
	tween.tween_interval(2.0)
	tween.tween_property(label, "modulate:a", 0.0, 0.5)
	tween.parallel().tween_property(shadow, "modulate:a", 0.0, 0.5)
	tween.tween_callback(layer.queue_free)
