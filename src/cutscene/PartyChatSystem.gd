extends Node

## PartyChatSystem
##
## Opt-in registry of optional "party chat" cutscenes (Bravely Default style).
## Story-critical cutscenes still auto-trigger in GameLoop; everything else
## lives here and surfaces via PartyChatMenu (L trigger in exploration).
##
## Each registry entry declares:
##   - title: short label shown in the menu
##   - world: 1..6, used for grouping
##   - unlock: list of _flags() flags that must all be true
##     before the chat becomes available
##
## A chat is AVAILABLE when:
##   all `unlock` flags are set AND the viewed flag is not.
##
## The canonical viewed key is `cutscene_flag_party_chat_viewed_<id>`.
## Chat JSON set_flag still uses the bare `party_chat_viewed_<id>` — the
## director prefixes it. mark_viewed writes the same canonical key.
## is_viewed also accepts the bare key so old saves stay viewed.
##
## Once played, `mark_viewed(id)` sets the viewed flag. The underlying
## cutscene is still playable via direct id (e.g. the gallery), this just
## hides it from the Party Chat menu.

signal chats_changed()
## Tick 254: fired the moment an event_chat_* transitions from
## unavailable → available (i.e. fire_event_flag set its last missing
## unlock flag). Lets a UI listener show a "New chat unlocked: <title>"
## toast so the player gets visible feedback instead of silently
## seeing the menu item next time they open it.
signal event_chat_unlocked(chat_id: String, title: String)

## Optional override for tests — points at a GameState-like node with
## a `game_constants: Dictionary` property. When null, falls back to the
## GameState autoload (standard runtime path).
var game_state_override: Object = null

## Canonical viewed key. The bare form is only read for old saves.
const VIEWED_FLAG_PREFIX := "cutscene_flag_party_chat_viewed_"
const VIEWED_FLAG_BARE_PREFIX := "party_chat_viewed_"


static func viewed_flag(id: String) -> String:
	return VIEWED_FLAG_PREFIX + id


static func viewed_flag_bare(id: String) -> String:
	return VIEWED_FLAG_BARE_PREFIX + id


const REGISTRY := {
	# ===== WORLD 1 — unlock once the chapter-4 sweep auto-completes =====
	"world1_chapter2": {
		"title": "The Road North",
		"world": 1,
		"unlock": ["cutscene_flag_chapter1_complete"],
	},
	"world1_chapter5": {
		"title": "Into the Forest",
		"world": 1,
		"unlock": ["cutscene_flag_chapter4_complete"],
		# Stages the Tempo hunting you and Mordaine ruling; both can already be beaten.
		"lock": ["w1_tempo_defeated", "world1_mordaine_defeated"],
	},
	"world1_chapter5_forest": {
		"title": "Tempo's Chase",
		"world": 1,
		"unlock": ["cutscene_flag_chapter4_complete"],
	},
	"world1_chapter7": {
		"title": "The Capital",
		"world": 1,
		"unlock": ["cutscene_flag_chapter4_complete"],
		# Stages the Tempo alive and Mordaine scripting the king; both can already be beaten.
		"lock": ["w1_tempo_defeated", "world1_mordaine_defeated"],
	},
	"world1_chapter8": {
		"title": "Scholar's Reckoning",
		"world": 1,
		"unlock": ["cutscene_flag_chapter4_complete"],
		# The Scholar's reveal treats Mordaine as the living author of the journey.
		"lock": ["world1_mordaine_defeated"],
	},
	"world1_chapter9": {
		"title": "The Throne",
		"world": 1,
		"unlock": ["cutscene_flag_chapter4_complete"],
	},
	# DRAFT (cowir-story, needs struktured's ruling): the companion's stitches chat.
	"world1_chat_companion_stitches": {
		"title": "The Stitches",
		"world": 1,
		"unlock": ["cutscene_flag_world1_companion_join_complete"],
		"lock": ["world1_mordaine_defeated"],
	},
	# DRAFT (cowir-story): the party plans for Snary's betrayal in front of him. Unlocks off the stitches chat's own set_flag step.
	"world1_chat_companion_loyal": {
		"title": "The Most Loyal",
		"world": 1,
		"unlock": ["cutscene_flag_world1_companion_join_complete", "cutscene_flag_party_chat_viewed_world1_chat_companion_stitches"],
		"lock": ["world1_mordaine_defeated"],
	},
	"world1_guidance_cave": {
		"title": "Where Next? (Cave)",
		"world": 1,
		"unlock": ["cutscene_flag_chapter1_complete"],
	},
	"world1_guidance_forest": {
		"title": "Where Next? (Forest)",
		"world": 1,
		"unlock": ["cutscene_flag_rat_king_defeated"],
	},
	"world1_guidance_capital": {
		"title": "Where Next? (Capital)",
		"world": 1,
		"unlock": ["cutscene_flag_chapter5_complete"],
		# Theron warns of Mordaine's growing influence on the road south.
		"lock": ["world1_mordaine_defeated"],
	},

	# ===== WORLD 2 =====
	"world2_guidance_explore": {
		"title": "Explore the Neighborhood",
		"world": 2,
		"unlock": ["cutscene_flag_world2_chapter1_complete"],
	},

	# ===== WORLD 3 =====
	"world3_guidance_mechanism": {
		"title": "Head to the Mechanism",
		"world": 3,
		"unlock": ["cutscene_flag_world3_chapter1_complete"],
	},
	"world3_chat_teatime_brasston": {
		"title": "The 4:07 Event",
		"world": 3,
		"unlock": ["cutscene_flag_world3_chapter1_complete"],
	},
	"world3_chat_sprocket_drift": {
		"title": "The Discrepancy Book",
		"world": 3,
		"unlock": ["cutscene_flag_world3_chapter2_complete"],
	},
	"world3_chat_clockwork_bard": {
		"title": "A Song for the Schedule",
		"world": 3,
		"unlock": ["cutscene_flag_world3_chapter2_complete"],
	},

	# ===== WORLD 4 =====
	"world4_guidance_director": {
		"title": "Find the Director",
		"world": 4,
		"unlock": ["cutscene_flag_world4_chapter1_complete"],
	},
	"world4_chat_manifest_denial": {
		"title": "Not on the Manifest",
		"world": 4,
		"unlock": ["cutscene_flag_world4_chapter1_complete"],
	},
	"world4_chat_union_pamphlet": {
		"title": "Pamphlet, Unapproved",
		"world": 4,
		"unlock": ["cutscene_flag_world4_chapter2_complete"],
	},
	"world4_chat_signal_tender": {
		"title": "Unsolicited Optimization",
		"world": 4,
		"unlock": ["cutscene_flag_world4_chapter2_complete"],
	},

	# ===== WORLD 5 =====
	"world5_guidance_core": {
		"title": "Navigate to the Core",
		"world": 5,
		"unlock": ["cutscene_flag_world5_chapter1_complete"],
	},
	"world5_chat_root_access": {
		"title": "root@localhost",
		"world": 5,
		"unlock": ["cutscene_flag_world5_chapter1_complete"],
	},
	"world5_chat_memory_leak_npc": {
		"title": "A Small Leak",
		"world": 5,
		"unlock": ["cutscene_flag_world5_chapter2_complete"],
	},
	"world5_chat_packet_pharmacy": {
		"title": "Drops In, Drops Out",
		"world": 5,
		"unlock": ["cutscene_flag_world5_chapter2_complete"],
	},

	# ===== WORLD 6 =====
	"world6_guidance_question": {
		"title": "The Question Awaits",
		"world": 6,
		"unlock": ["cutscene_flag_world6_chapter1_complete"],
	},
	"world6_chat_the_remainder": {
		"title": "A Small Fraction",
		"world": 6,
		"unlock": ["cutscene_flag_world6_chapter1_complete"],
	},
	"world6_chat_the_color": {
		"title": "Defiant Red",
		"world": 6,
		"unlock": ["cutscene_flag_world6_chapter2_complete"],
	},
	"world6_chat_the_player": {
		"title": "Who Is Playing Who",
		"world": 6,
		"unlock": ["cutscene_flag_world6_chapter2_complete"],
	},

	# ===== EVENT-TRIGGERED =====
	# Unlocked by gameplay events, not narrative milestones.
	# The unlock flags in this section are emitted by cowir-overworld /
	# cowir-battle when the corresponding event fires for the first time.
	# world field is the first-natural-unlock-world for menu grouping.
	"event_chat_first_magic_shop": {
		"title": "Magic as Merchandise",
		"world": 1,
		"unlock": ["event_flag_first_magic_shop_visited"],
	},
	"event_chat_first_party_wipe": {
		"title": "After the First Time",
		"world": 1,
		"unlock": ["event_flag_first_party_wipe"],
	},
	"event_chat_level_10": {
		"title": "Double Digits",
		"world": 1,
		"unlock": ["event_flag_level_10_reached"],
	},
	"event_chat_rare_drop": {
		"title": "The Glow",
		"world": 1,
		"unlock": ["event_flag_rare_drop_found"],
	},
	"event_chat_dragon_cave": {
		"title": "At the Cave Mouth",
		"world": 1,
		"unlock": ["event_flag_dragon_cave_entered"],
	},
	"event_chat_first_autobattle": {
		"title": "The Script Runs",
		"world": 1,
		"unlock": ["event_flag_first_autobattle_enabled"],
	},
	"event_chat_first_group_attack": {
		"title": "All at Once",
		"world": 1,
		"unlock": ["event_flag_first_group_attack"],
	},
	"event_chat_one_hp_victory": {
		"title": "Close",
		"world": 1,
		"unlock": ["event_flag_one_hp_victory"],
	},
	"event_chat_tent_rules": {
		"title": "Site Regulations",
		"world": 1,
		"unlock": ["event_flag_tent_blocked"],
	},
	"event_chat_share_code": {
		"title": "Borrowed Reflexes",
		"world": 1,
		"unlock": ["event_flag_share_code_used"],
	},
	"event_chat_fool_marks_three": {
		"title": "The Card Is Counting",
		"world": 1,
		"unlock": ["event_flag_fool_marks_three"],
	},
	# ===== WORLD 2 — suburban register =====
	"world2_pc_zoning": {
		"title": "Zoning",
		"world": 2,
		"unlock": ["cutscene_flag_world2_prologue_complete"],
	},
	"world2_pc_maintenance": {
		"title": "Maintenance",
		"world": 2,
		"unlock": ["cutscene_flag_world2_chapter1_complete"],
	},
	"world2_pc_association": {
		"title": "The Association",
		"world": 2,
		"unlock": ["cutscene_flag_world2_chapter2_complete"],
	},
	# ===== WORLDS 3-6 — arrival chats, one register each =====
	"world3_pc_calibration": {
		"title": "Calibration",
		"world": 3,
		"unlock": ["cutscene_flag_world3_prologue_complete"],
	},
	"world4_pc_shift_change": {
		"title": "Shift Change",
		"world": 4,
		"unlock": ["cutscene_flag_world4_prologue_complete"],
	},
	"world5_pc_login": {
		"title": "Login",
		"world": 5,
		"unlock": ["cutscene_flag_world5_prologue_complete"],
	},
	"world6_pc_negative_space": {
		"title": "Negative Space",
		"world": 6,
		"unlock": ["cutscene_flag_world6_prologue_complete"],
	},
}


func get_available_chats() -> Array:
	var out: Array = []
	for id in REGISTRY.keys():
		if is_available(id):
			var entry: Dictionary = REGISTRY[id]
			out.append({
				"id": id,
				"title": entry.get("title", id),
				"world": entry.get("world", 0),
			})
	out.sort_custom(func(a, b):
		if a.world != b.world:
			return a.world < b.world
		return a.id < b.id
	)
	return out


func has_available_chats() -> bool:
	for id in REGISTRY.keys():
		if is_available(id):
			return true
	return false


func available_count() -> int:
	var n := 0
	for id in REGISTRY.keys():
		if is_available(id):
			n += 1
	return n


func is_available(id: String) -> bool:
	return _is_unlocked(id) and not _is_viewed(id) and not _is_locked(id)


## A chat whose events a `lock` flag has overtaken (the boss it stages is already beaten) stops being offered.
func _is_locked(id: String) -> bool:
	var entry: Dictionary = REGISTRY.get(id, {})
	for flag in entry.get("lock", []):
		if _story_flag_set(str(flag)):
			return true
	return false


## Through GameState.is_story_flag_set, which reads all four flag namespaces, so a lock cannot miss a defeat.
func _story_flag_set(flag: String) -> bool:
	var gs: Object = game_state_override
	if gs == null:
		var root := Engine.get_main_loop()
		if root is SceneTree and root.root.has_node("GameState"):
			gs = root.root.get_node("GameState")
	if gs == null:
		return false
	if gs.has_method("is_story_flag_set"):
		return bool(gs.is_story_flag_set(flag))
	return bool(gs.game_constants.get(flag, false))


## Tick 254: centralized helper for ratcheting one-shot event flags.
## Idempotent: if the flag is already set, returns "" without re-emitting
## signals. If the flag is new AND its setting makes a registry entry
## available, emits event_chat_unlocked(chat_id, title) so a UI handler
## can surface a toast.
##
## Returns the chat_id that just unlocked (or "" if none, e.g. flag set
## but no chat depends on it).
##
## Pre-tick-254 every ratchet site did:
##   if GameState and "game_constants" in GameState \
##           and not GameState.game_constants.get(flag, false):
##       GameState.game_constants[flag] = true
## across 8 sites — copy-paste, easy to drift, no signal hook.
func fire_event_flag(flag: String) -> String:
	if not _flags_reachable():
		# No GameState reachable — common in headless test paths without
		# the autoload. Caller's flag was never persistent; quietly no-op.
		return ""
	var flags := _flags()
	if flags.get(flag, false):
		return ""
	flags[flag] = true
	# Walk the registry — does this flag unlock any previously-locked
	# entry? An entry can have multiple unlock flags; only count as
	# "unlocked NOW" if the entry references THIS flag AND every other
	# required flag was already set.
	for id in REGISTRY.keys():
		var entry: Dictionary = REGISTRY[id]
		var unlock: Array = entry.get("unlock", [])
		if not (flag in unlock):
			continue
		if _is_viewed(id) or _is_locked(id):
			continue
		var all_other_set := true
		for f in unlock:
			if str(f) == flag:
				continue
			if not _unlock_flag_is_set(str(f)):
				all_other_set = false
				break
		if all_other_set:
			var title: String = str(entry.get("title", id))
			event_chat_unlocked.emit(str(id), title)
			chats_changed.emit()
			return str(id)
	return ""


func mark_viewed(id: String) -> void:
	# Tick 246: surface silent-skip when caller passes an unregistered id
	# (typo, dropped registry entry, stale cutscene reference). Silent
	# skip was protective but masked the bug class where a UI menu
	# fires mark_viewed and the chat stays "available" forever because
	# the write was a no-op.
	if not REGISTRY.has(id):
		push_warning("[PartyChatSystem] mark_viewed('%s') — id not in REGISTRY (typo? dropped entry?). Skipped — chat will remain in 'available' state if it was unlocked." % id)
		return
	# Tick 255: same silent-fail class fire_event_flag had at tick 254.
	# When _flags() falls back to a throwaway {} (no GameState wired),
	# the write here is dropped on the floor and the chat would stay
	# "available" forever in headless tests / debug paths. Skip-with-
	# warning is the safer behavior — the caller's UI would otherwise
	# think the viewed-state landed.
	if not _flags_reachable():
		push_warning("[PartyChatSystem] mark_viewed('%s') — no GameState reachable; viewed-state not persisted" % id)
		return
	_flags()[viewed_flag(id)] = true
	chats_changed.emit()


func _is_unlocked(id: String) -> bool:
	var entry: Dictionary = REGISTRY.get(id, {})
	if entry.is_empty():
		return false
	var unlock: Array = entry.get("unlock", [])
	for flag in unlock:
		if not _unlock_flag_is_set(str(flag)):
			return false
	return true


## True if this chat has been viewed. Reads the canonical key, then the bare key from old saves.
func is_viewed(id: String) -> bool:
	return _unlock_flag_is_set(viewed_flag(id))


func _is_viewed(id: String) -> bool:
	return is_viewed(id)


func _unlock_flag_is_set(flag: String) -> bool:
	var flags := _flags()
	if bool(flags.get(flag, false)):
		return true
	if flag.begins_with(VIEWED_FLAG_PREFIX):
		return bool(flags.get(VIEWED_FLAG_BARE_PREFIX + flag.substr(VIEWED_FLAG_PREFIX.length()), false))
	if flag.begins_with(VIEWED_FLAG_BARE_PREFIX):
		return bool(flags.get(VIEWED_FLAG_PREFIX + flag.substr(VIEWED_FLAG_BARE_PREFIX.length()), false))
	return false


func _flags() -> Dictionary:
	if game_state_override:
		return game_state_override.game_constants
	# Autoload path — Engine.get_singleton isn't used because GameState is
	# an autoload node, not an engine singleton.
	var root := Engine.get_main_loop()
	if root is SceneTree and root.root.has_node("GameState"):
		return root.root.get_node("GameState").game_constants
	return {}


# Tick 254: distinguishes "no GameState wired" from "GameState present
# with empty game_constants". fire_event_flag needs to no-op only in
# the former case; the latter is the common pre-tick-1 state where
# the first ratchet should write its first flag.
func _flags_reachable() -> bool:
	if game_state_override:
		return true
	var root := Engine.get_main_loop()
	return root is SceneTree and root.root.has_node("GameState")
