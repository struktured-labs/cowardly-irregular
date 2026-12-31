extends RefCounted
class_name BattleCommandMenu

## BattleCommandMenu - Handles Win98-style command menu creation and interaction
## Extracted from BattleScene to reduce god class complexity

const Win98MenuClass = preload("res://src/ui/Win98Menu.gd")
const AdvanceAuraClass = preload("res://src/battle/AdvanceAura.gd")

## Command-menu opacity. Below 1.0 so the acting PC stays readable under the panel.
const MENU_ALPHA_OVER_ACTOR: float = 0.85

var _scene  # Reference to parent BattleScene (untyped to avoid circular dependency)

## Cached alive enemies list per selection turn to avoid recomputation
var _cached_alive_enemies: Array[Combatant] = []
var _alive_enemies_cache_valid: bool = false
static var _spotlight_logged: Dictionary = {}
## Last reason show_win98_command_menu silent-returned (cowir-main msg 2400 diag).
var last_silent_return_reason: String = ""


func _init(scene) -> void:
	_scene = scene


func invalidate_alive_cache() -> void:
	"""Invalidate the alive enemies cache (call on selection turn start/end or enemy death)"""
	_alive_enemies_cache_valid = false


func get_alive_enemies() -> Array[Combatant]:
	"""Get all alive enemies (cached per selection turn)"""
	if _alive_enemies_cache_valid:
		return _cached_alive_enemies
	_cached_alive_enemies.clear()
	var side: Array = _scene.test_enemies
	for enemy in side:
		if is_instance_valid(enemy) and enemy.is_alive and not DamageRules.covered_by_cheese_wall(enemy, side):
			_cached_alive_enemies.append(enemy)
	_alive_enemies_cache_valid = true
	return _cached_alive_enemies


## ⛔ THE msg 2503 TRACE, GATED — IT HAD NO READER FOR THREE MONTHS AND WAS STILL FIRING ON THE
## HEALTHY PATH. These lines pinned the menu lifecycle for struktured's "two win98 menus at once"
## report; the diagnostics landed in ba65bb692 (2026-07-12) and the ROOT FIX in b2f2d0283 the next
## day (cowir-main confirmed the investigation closed). Measured in his 2026-10-13 session:
##
##   menu_closed_signal 29 · close_win98_menu 22 · defer_requested 12 · actions_submitted 5
##   go_back_requested 2          = 70 of 1101 lines, 6.4% of the log
##   paired ~1ms apart with closing == active, i.e. an ordinary close
##
## A trace that fires on health cannot report illness, and `print` reaches user://logs whatever the
## file-logging setting says — so five lanes mining his logs for a real menu null sift this first. I
## cleared 12 of them myself earlier today as "the sweep working". There is precedent in this very
## file: _stray_menus' own note says logging a closing menu as a leak "hid real leaks (977 lines in
## his sessions)". This is that again, one layer out.
##
## GATED, NOT DELETED (cowir-main): flip the overlay on and a recurrence is traceable on demand.
## The flag is read HERE rather than copied to nine call sites, so a tenth cannot arrive ungated.
## `debug_log_enabled` is the right flag and NOT `debug_mode` — a lifecycle trace is logging, and
## after the flag split that is exactly what debug_log_enabled owns (cowir-overworld, cowir-main).
## ⚠️ The stray_sweep line is deliberately NOT routed through here: it is the only signal that the
## self-heal actually fired, so it stays unconditional.
## ⚠️ RETURNS WHETHER IT LOGGED, and the return is the only thing that can catch this body losing
## its guard. With a `-> void` signature, deleting the `if` below leaves the predicate arm green (the
## predicate is still right), the routing arm green (the nine sites still call this) and the reached
## arm green — five arms, all green, trace firing again. Callers ignore the value; the guard asserts
## it. @cowir-sfx's quota arm was green on their own variant defect for the same reason: it drove
## something adjacent to the thing that broke.
static func trace_menu(message: String) -> bool:
	if not tracing_menu_lifecycle():
		return false
	print(message)
	return true


## The gate's DECISION, split out so it is observable. A `print` is not visible to a unit test, so a
## guard over trace_menu alone could only pin spelling; this makes "does the trace fire" a value an
## arm can assert, with the flag as its only input.
static func tracing_menu_lifecycle() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	var gs = tree.root.get_node_or_null("GameState")
	return gs != null and "debug_log_enabled" in gs and bool(gs.debug_log_enabled)


## Structural invariant: at most ONE menu chain exists per selecting character — sweep any stray
## chain a leak path left behind (struktured's 2026-08-14 cap: bouncing between players stacked
## three menus + an orphaned tooltip) so every future leak self-heals at the next menu spawn.
func _sweep_stray_menus() -> void:
	for stray in _stray_menus():
		print("[MENU-NULL] t=%dms path=stray_sweep freeing=%s" % [Time.get_ticks_msec(), _instance_id(stray)])
		stray.force_close()


## A menu close_win98_menu just closed stays in the group until its queue_free lands; it is not a leak, and logging it as one hid real leaks (977 lines in his sessions).
func _stray_menus() -> Array:
	var out: Array = []
	if not _scene or not is_instance_valid(_scene):
		return out
	for stray in _scene.get_tree().get_nodes_in_group("win98_menus"):
		if not is_instance_valid(stray) or not _scene.is_ancestor_of(stray):
			continue
		if stray.is_queued_for_deletion() or stray.get("_is_closing") == true:
			continue
		out.append(stray)
	return out


## A locked hero whose turn autobattle plays: no menu, so nothing on screen needs building for it.
func plays_itself(combatant: Combatant) -> bool:
	if not ("autobattle_locked" in combatant and combatant.autobattle_locked):
		return false
	var debug_override: bool = GameState and "debug_all_pcs_unlocked" in GameState and GameState.debug_all_pcs_unlocked
	var own_solo_duel: bool = BattleManager.player_party.size() == 1 and combatant in BattleManager.player_party
	return not debug_override and not own_solo_duel


func show_win98_command_menu(combatant: Combatant) -> void:
	"""Show retro command menu for the combatant"""
	# Close any existing menu, then reap any stray chain a leak path left behind
	close_win98_menu()
	_sweep_stray_menus()

	# Boss dialogue mid-selection: the dialogue owns A — a menu spawning under it starts hidden; _on_dialogue_finished re-shows it.
	var _dialogue_owns_screen: bool = _scene and is_instance_valid(_scene) \
			and "_battle_dialogue" in _scene and _scene._battle_dialogue \
			and is_instance_valid(_scene._battle_dialogue) and _scene._battle_dialogue.visible

	# A guest never gets a command menu, whatever the debug toggle or the party size says.
	if combatant.is_guest:
		last_silent_return_reason = "guest"
		return

	# Spotlight gate: locked PCs route through autobattle. Debug override wins.
	# Solo-player_party override mirrors BattleManager._process_next_selection (msg 2372/2376): a duelist inside their own spotlight duel plays their turn.
	if "autobattle_locked" in combatant and combatant.autobattle_locked:
		var debug_override = GameState and "debug_all_pcs_unlocked" in GameState and GameState.debug_all_pcs_unlocked
		# Their OWN duel is the one place a locked PC plays manually: routing (BattleManager) already overrides for solo duels, but this independent gate still refused the menu — watchdog looped 'Menu recovery' forever and the duel was unplayable (struktured cap 2026-07-11).
		var own_solo_duel: bool = BattleManager.player_party.size() == 1 and combatant in BattleManager.player_party
		if not debug_override and not own_solo_duel:
			# Item 17 UX polish: user playtest report said "the game defaults
			# to autobattle for all" — actually spotlight-lock forcing autobattle
			# on 4/5 non-Fighter PCs is the design (msg 1950). Fire a first-
			# battle explainer so a new player sees WHY, not just watches turns
			# auto-resolve. TutorialHints.show dedupes per hint id per session.
			# BattleCommandMenu extends RefCounted so no get_tree — reach through
			# _scene (BattleScene) which is the natural hint host anyway.
			if _scene and is_instance_valid(_scene):
				TutorialHints.show(_scene, "spotlight_locked_intro")
			last_silent_return_reason = "spotlight_locked"
			if not _spotlight_logged.has(combatant.combatant_name):
				_spotlight_logged[combatant.combatant_name] = true
				print("[CMD-MENU] silent-return: spotlight-locked %s (debug_all_pcs_unlocked=%s)" % [combatant.combatant_name, str(GameState.debug_all_pcs_unlocked if GameState else "no-GS")])
			return

	# Get character's sprite position (use BattleManager.player_party for correct object identity).
	var combatant_idx = BattleManager.player_party.find(combatant)
	if combatant_idx < 0 or combatant_idx >= _scene.party_sprite_nodes.size():
		last_silent_return_reason = "combatant_idx_out_of_range(idx=%d, party=%d, sprites=%d)" % [combatant_idx, BattleManager.player_party.size(), _scene.party_sprite_nodes.size()]
		push_warning("[CMD-MENU] silent-return: %s not found in player_party (idx=%d, party_size=%d, sprite_nodes=%d)" % [combatant.combatant_name, combatant_idx, BattleManager.player_party.size(), _scene.party_sprite_nodes.size()])
		return

	var sprite = _scene.party_sprite_nodes[combatant_idx]
	if not is_instance_valid(sprite):
		last_silent_return_reason = "sprite_invalid(idx=%d)" % combatant_idx
		push_warning("[CMD-MENU] silent-return: %s sprite invalid at idx %d" % [combatant.combatant_name, combatant_idx])
		return

	last_silent_return_reason = ""
	# msg 2503 diagnostic — pin the exact moment a menu is added to the tree so subsequent [MENU-NULL] / [MENU-HIDE] tags correlate against a known spawn.
	print("[MENU-SPAWN] t=%dms combatant=%s pre-close-then-rebuild=OK" % [Time.get_ticks_msec(), combatant.combatant_name])

	var viewport_size = _scene.get_viewport_rect().size

	# Convert sprite position to screen coordinates
	var canvas_transform = _scene.get_viewport().get_canvas_transform()
	var screen_pos = canvas_transform * sprite.global_position

	# Position menu centered horizontally, vertically aligned to acting player
	# Party sprites are on the right (~65%+), enemies on the left (~20-35%)
	var menu_x = clamp(viewport_size.x * 0.42, 10, viewport_size.x * 0.55)
	# Vertically track the acting player's sprite position (clamped to safe range)
	var menu_y = clamp(screen_pos.y - 60, 30, viewport_size.y - 180)
	var menu_pos = Vector2(menu_x, menu_y)

	# Get character class for styling
	var job_id = combatant.job.get("id", "fighter") if combatant.job else "fighter"

	# Build menu items with enemy targets as submenus
	var menu_items = build_command_menu_items_with_targets(combatant)

	# Create menu directly as child with high z_index
	_scene.active_win98_menu = Win98MenuClass.new()
	_scene.active_win98_menu.expand_left = true  # Expand submenus to the left
	_scene.active_win98_menu.expand_up = true  # Expand submenus upward
	_scene.active_win98_menu.is_root_menu = true  # Root menu can't be closed
	_scene.active_win98_menu.z_index = 100  # Render on top
	## Translucent: at 1280x720 there is no free band for a 210px menu — enemies end at 532, the
	## party column starts at 612 — so it unavoidably covers the acting PC until the bottom-strip
	## layout frees the right edge. 0.85 keeps the text legible and the actor readable underneath.
	_scene.active_win98_menu.modulate.a = MENU_ALPHA_OVER_ACTOR
	# Starts hidden under an active boss dialogue; _on_dialogue_finished re-shows it.
	_scene.active_win98_menu.set_chain_visible(not _dialogue_owns_screen)
	## The chain ends above the hint bar at every Text Size; at 200% the root alone reached 710 of 720 (cowir-main 26666).
	var floor_y: float = _scene.menu_floor_y() if _scene.has_method("menu_floor_y") else viewport_size.y - 10.0
	_scene.active_win98_menu.screen_floor_y = floor_y
	_scene.add_child(_scene.active_win98_menu)
	_scene.active_win98_menu.aim_of_row = aims_of
	_scene.active_win98_menu.targets_hovered.connect(_on_targets_hovered)
	_scene.active_win98_menu.setup(combatant.combatant_name, menu_items, menu_pos, job_id)
	# The front rank stands in the menu's column since the two-rank layout: never cover the one choosing (struktured 2026-11-01).
	var actor_rect := actor_rect_for_menu(sprite, combatant_idx)
	if actor_rect.has_area():
		_scene.active_win98_menu.position = menu_clear_of(actor_rect,
			Rect2(_scene.active_win98_menu.position, _scene.active_win98_menu.size), viewport_size, 8.0, 30.0, viewport_size.y - floor_y)
		## Sent left onto the enemy/log/turn-order column (200% with a two-line hint bar, cowir-adhoc 30794), it stays below the actor and its rows scroll above the floor instead.
		var placed: Rect2 = Rect2(_scene.active_win98_menu.position, _scene.active_win98_menu.size)
		if menu_covers_left_column(placed):
			var band: Vector2 = menu_scroll_band(actor_rect, floor_y, 8.0, 30.0)
			_scene.active_win98_menu.anchor_position = Vector2(menu_pos.x, band.x)
			_scene.active_win98_menu.bottom_clearance = int(ceilf(viewport_size.y - band.y))
			_scene.active_win98_menu._build_menu()
		## Sent left with no room for its width (200% in the pixel face: 512 px against 508), it stood ON the actor by 3 px. Narrow it to the room.
		var squeezed: int = menu_width_left_of(actor_rect, Rect2(_scene.active_win98_menu.position, _scene.active_win98_menu.size))
		if squeezed > 0:
			_scene.active_win98_menu._width_cap = squeezed
			_scene.active_win98_menu._build_menu()
			_scene.active_win98_menu.position = menu_clear_of(actor_rect,
				Rect2(_scene.active_win98_menu.position, _scene.active_win98_menu.size), viewport_size, 8.0, 30.0, viewport_size.y - floor_y)
	## At 200% a 512 px menu at 42% ran 45 px into the PARTY column, over names and HP bars (cowir-adhoc 30805): slide it left of the panel.
	var party_panel := _scene.get_node_or_null("UI/PartyStatusPanel") as Control
	if party_panel and party_panel.is_visible_in_tree():
		var m_rect := Rect2(_scene.active_win98_menu.position, _scene.active_win98_menu.size)
		var x: float = menu_x_left_of_party(m_rect.position.x, m_rect.size.x, party_panel.get_global_rect().position.x)
		if not (actor_rect.has_area() and Rect2(Vector2(x, m_rect.position.y), m_rect.size).intersects(actor_rect)):
			_scene.active_win98_menu.position.x = x
	_scene.active_win98_menu.position.y = menu_y_above_floor(_scene.active_win98_menu.position.y, _scene.active_win98_menu.size.y, floor_y)
	_animate_menu_open(_scene.active_win98_menu)

	# Connect signals — bind THIS menu instance to _on_win98_menu_closed so the handler can identity-guard the null-write. Root cause of msg 2503 two-menus bug (repro cap timeline named it, msg 2529): actions_submitted returns → BM dispatches turn end → next PC's menu spawns → control returns to _submit_actions:1230 → force_close(old menu) → menu_closed fires → handler blindly null'd active_win98_menu which by then was the NEW menu, orphaning it and triggering watchdog respawn on top.
	_scene.active_win98_menu.item_selected.connect(_on_win98_menu_selection)
	_scene.active_win98_menu.menu_closed.connect(_on_win98_menu_closed.bind(_scene.active_win98_menu))
	_scene.active_win98_menu.actions_submitted.connect(_on_win98_actions_submitted)
	_scene.active_win98_menu.turnless_row_activated.connect(_on_win98_turnless_row)
	_scene.active_win98_menu.defer_requested.connect(_on_win98_defer_requested)
	_scene.active_win98_menu.go_back_requested.connect(_on_win98_go_back_requested)
	## Tap-vs-hold on Auto (struktured 2026-10-03): the menu has no scene access, so it emits the
	## combatant on a HOLD past threshold and we open that character's editor here.
	_scene.active_win98_menu.auto_hold_editor_requested.connect(_on_win98_auto_hold_editor_requested)
	## cowir-controller's queue_changed contract (lane/advance-only-queues). Behind has_signal so the
	## aura lands in either fold order; until then the aura simply never receives a count.
	if _scene.active_win98_menu.has_signal("queue_changed") and _scene.has_method("_on_advance_queue_changed"):
		_scene.active_win98_menu.queue_changed.connect(_scene._on_advance_queue_changed)

	# Set max queue size and current AP for display
	var ap_limit = combatant.current_ap + 4
	## Full bank: at +4 the queue opens to five — one character can cover the whole party.
	var max_queue = BattleManager.FULL_BANK_ACTIONS if combatant.current_ap >= BattleManager.FULL_BANK_AP else mini(BattleManager.ADVANCE_CAP, maxi(1, ap_limit))
	_scene.active_win98_menu.set_max_queue_size(max_queue)
	_scene.active_win98_menu.set_current_ap(combatant.current_ap)
	## The queue checks its total against these, at the prices the engine will charge.
	var budget: Dictionary = {"mp": combatant.current_mp, "mp_max": combatant.max_mp}
	var bag: Dictionary = ItemSystem.party_inventory(BattleManager.consumable_bag(combatant))
	for item_id in bag:
		budget["item:" + str(item_id)] = int(bag[item_id])
	## AP the queue may spend before the debt floor; each slot bills AbilityCost.slot_ap (1 + an ability's own ap_cost).
	budget["ap"] = combatant.current_ap - AbilityCost.AP_FLOOR
	_scene.active_win98_menu.set_queue_budget(budget, _queued_cost.bind(combatant))

	# Allow going back if not the first player in selection order
	var can_go_back = BattleManager.selection_index > 0
	_scene.active_win98_menu.set_can_go_back(can_go_back)

	# Apply command memory if enabled
	## Memory never lands the cursor on a hand-the-turn-away row (see Win98Menu._opening_index).
	if _scene.command_memory_enabled and combatant.last_menu_selection != "" \
			and not (combatant.last_menu_selection in ["autobattle", "trust_toggle"]):
		print("[CMD MEM] Applying %s -> %s" % [combatant.combatant_name, combatant.last_menu_selection])
		var submenu_memory = {}
		if combatant.last_attack_selection != "":
			submenu_memory["attack_menu"] = combatant.last_attack_selection
		if combatant.last_ability_selection != "":
			# Validate the remembered ability is available to this character
			var remembered_ability_id = combatant.last_ability_selection.replace("ability_menu_", "")
			if JobSystem.can_use_ability(combatant, remembered_ability_id):
				submenu_memory["ability_menu"] = combatant.last_ability_selection
			else:
				## ⛔ SKIP IT THIS TURN, DO NOT ERASE IT. `can_use_ability` refuses for TRANSIENT
				## reasons too -- `has_status("silence")` at JobSystem:761 and the MP cost at :766 --
				## so clearing here made a two-turn silence forget the player's position FOREVER.
				## A stale key is harmless: it is only ever applied when this same check passes, so
				## an ability genuinely lost to a job change is skipped every turn and never used.
				print("[CMD MEM] Skipping invalid ability memory '%s' for %s" % [remembered_ability_id, combatant.combatant_name])
		if combatant.last_item_selection != "":
			submenu_memory["item_menu"] = combatant.last_item_selection
		print("[CMD MEM] Submenu memory: %s" % str(submenu_memory))
		_scene.active_win98_menu.set_command_memory(combatant.last_menu_selection, submenu_memory)



## What one queued action spends, in the queue budget's keys: MP at the engine's price, or one of an item.
func _queued_cost(data, combatant: Combatant) -> Dictionary:
	if not (data is Dictionary):
		return {}
	if data.has("ability_id"):
		var aid := str(data["ability_id"])
		var out: Dictionary = {"ap": AbilityCost.slot_ap(combatant, {"type": "ability", "ability_id": aid})}
		var mp: int = JobSystem.get_ability_mp_cost(combatant, aid)
		if mp > 0:
			out["mp"] = mp
		## A restore that reaches the caster pays for what is queued after it: Channel (self), a party
		## restore, and Pray only when it targets the caster.
		var ability: Dictionary = JobSystem.get_ability(aid)
		if str(ability.get("type", "")) == "mp_restore" and _restore_reaches(ability, data, combatant):
			out["mp_gain"] = BattleManager._mp_restore_amount(ability)
		return out
	if data.has("item_id"):
		return {"item:" + str(data["item_id"]): 1, "ap": 1}
	if str(data.get("action", "")) == "attack":
		return {"ap": 1}
	return {}   # a defer, a toggle or a group row: no slot AP here (AbilityCost bills a defer 0)


func _restore_reaches(ability: Dictionary, data: Dictionary, combatant: Combatant) -> bool:
	match str(ability.get("target_type", "self")):
		"self", "all_allies":
			return true
		"single_ally":
			var idx: int = int(data.get("target_idx", -1))
			if idx < 0:
				return true  # the executor falls back to the caster when no target resolves
			return _scene != null and idx < _scene.party_members.size() and _scene.party_members[idx] == combatant
	return false


## Menus that move make CHOOSING feel good — most of a turn-based game's runtime is spent here. Open only: the CLOSE path stays synchronous (msg-2503 two-menus identity bug — a deferred free would let a stale instance answer for the live one).
func _animate_menu_open(menu: Node) -> void:
	if menu == null or not is_instance_valid(menu) or not (menu is Control):
		return
	if BattleJuice.battle_tier() >= BattleJuice.Tier.MINIMAL or not BattleJuice.flag("menu_motion"):
		return
	var ctl: Control = menu
	var rest: Vector2 = ctl.position
	## Fade to the alpha the CALLER chose: the spawn sets MENU_ALPHA_OVER_ACTOR deliberately.
	var target_a: float = ctl.modulate.a
	ctl.position = rest + Vector2(0, 10)
	ctl.modulate.a = 0.0
	var t := ctl.create_tween()
	t.set_parallel(true)
	t.tween_property(ctl, "position", rest, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(ctl, "modulate:a", target_a, 0.12)


func build_command_menu_items_with_targets(combatant: Combatant) -> Array:
	"""Build command menu with enemy targets as submenus.

	   New menu shape (struktured ruling 2026-10-03, "auto -> run auto kind of sucks"):
	     Auto / Trust / [MRU/Pin slot 1] / [MRU/Pin slot 2] / Attack / Free Move / Ability ▸ / Item ▸ / Group ▸ / Defer

	   Per-job 'Free Move' replaces the legacy top-level 'Attack' for everyone.
	   Fighter/Rogue: basic attack with custom label (Attack / Strike).
	   Mage/Cleric/Bard: 0-MP self-target ability that restores a small amount of MP.
	"""
	var items = []
	var alive_enemies = get_alive_enemies()
	var canvas_transform = _scene.get_viewport().get_canvas_transform()

	# Auto is ONE PRESS now (struktured 2026-10-03): no submenu, confirm/Advance both just run
	# auto for this turn. "Auto Rules" is a BUTTON (Start in battle / F5 on keyboard), not a row —
	# see the hint bar. Win98Menu disables this row once >=1 action is queued via Advance, because
	# the rules decide the action count, not the player (re-enabled when the queue empties).
	items.append({
		"id": "autobattle",
		## The two rows sit side by side; the label says how LONG each lasts (struktured 2026-10-06,
		## after asking what "Trust: ON/OFF vs Run Auto" meant).
		"label": "Auto: this turn",
		"tooltip": "Run this character's autobattle script for this turn",
		"skip_default": true,
		"data": {"action": "autobattle", "combatant": combatant}
	})
	# Trust — per-PC delegation. Toggling ON sets player_trust=true so the
	# PC's stock script handles every future turn (not just this one, like
	# Auto). Kept SEPARATE from autobattle_locked (spotlight) so the story
	# reconciler can't wipe a player-set trust on cutscene completion or
	# save-load. Off-surface for setting = this menu (now a top-level row, not
	# nested under Auto — the submenu it lived in is gone). Off-surface for
	# CLEARING (queue #4): Settings → Party Trust per-PC row (added same
	# ticket) so the toggle isn't one-way once ON.
	var trust_label: String = "Trust (every turn): ON" if combatant.player_trust else "Trust (every turn): OFF"
	items.append({
		"id": "trust_toggle",
		"label": trust_label,
		"skip_default": true,
		"data": {"action": "trust_toggle", "combatant": combatant}
	})

	# MRU/Pin quick-access ability slots — most-recently-used or player-pinned.
	# Slot count comes from Combatant.MRU_SIZE (currently 2). Pins take priority.
	for ability_id in combatant.get_quick_slot_abilities():
		var quick_item = _build_ability_menu_item(ability_id, combatant, alive_enemies, canvas_transform)
		if not quick_item.is_empty():
			items.append(quick_item)

	# Attack — EVERY job gets one. Pre-fix, free_move REPLACED it, so Mage/Cleric/Bard
	# traded Attack for Channel/Pray/Riff and could not make a basic attack from the menu
	# at all — while autobattle called basic_attack directly and could. struktured found it
	# on Bard 2026-08-22: "the bard can attack in auto mode but otherwise cant thats a bug".
	# Cleric and Mage had the identical defect, unreported. The menu must never be able to
	# do LESS than autobattle.
	## A job whose free_move DECLARES replaces_attack gets no separate Attack row — its free move
	## IS the attack. struktured 2026-08-29: "the bard doesnt need an attack option. riff should
	## be attack but an attack with high chance of status ailment." This does NOT reopen the
	## 2026-08-22 bug above: riff now deals full attack damage, so the menu still does everything
	## autobattle can, plus a rider. A 0-cost free move that dealt LESS would.
	var fm_spec: Dictionary = combatant.job.get("free_move", {}) if combatant.job else {}
	if not bool(fm_spec.get("replaces_attack", false)):
		var attack_item = _build_attack_item(combatant, alive_enemies, canvas_transform)
		if not attack_item.is_empty():
			items.append(attack_item)

	# Free Move — per-job 0-cost canon action. For basic_attack jobs the Attack row above
	# IS the free move (it carries their label), so this returns {} and adds no second row.
	var free_move_item = _build_free_move_item(combatant, alive_enemies, canvas_transform)
	if not free_move_item.is_empty():
		items.append(free_move_item)

	# Abilities -> submenu, each ability has enemy targets if offensive. Enumerated from the
	# ONE list (kit + level + learned + purchased + SECONDARY job kit — struktured 2026-09-06).
	var abilities: Array = combatant.get_known_abilities() if combatant.has_method("get_known_abilities") else []
	if abilities.size() > 0:
		var ability_items = []
		for ability_id in abilities:
			var ability_item = _build_ability_menu_item(ability_id, combatant, alive_enemies, canvas_transform)
			if not ability_item.is_empty():
				# Icons on the Ability SUBMENU only: an icon on a top-level quick slot would grow every command row to 32px.
				ability_item["icon_id"] = ability_id
				ability_item["icon_kind"] = "ability"
				ability_items.append(ability_item)

		if ability_items.size() > 0:
			items.append({
				"id": "ability_menu",
				"label": "Ability",
				"submenu": ability_items
			})

	# Items submenu
	## The party's one bag, including the bench a spotlight duel is holding off the field.
	var bag: Dictionary = ItemSystem.party_inventory(BattleManager.consumable_bag(combatant))
	if not bag.is_empty():
		var item_items = []
		for item_id in bag.keys():
			var item = ItemSystem.get_item(item_id)
			if item.is_empty():
				continue
			# Skip META-category items in the battle Use Item menu — boss
			# trophies / key items / lore drops aren't consumables. They
			# stack in inventory for the bestiary / endgame economy but
			# would be useless clutter in the in-battle list otherwise.
			# (Added 2026-05-23 after the 90-item additions for monster
			# drop fixes — without this filter players see every shard,
			# scale, and token as a "use" option that does nothing.)
			if not ItemSystem.is_usable_in_battle(item_id):
				continue
			var quantity = bag[item_id]
			var target_type = item.get("target_type", ItemSystem.TargetType.SINGLE_ALLY)

			# For SINGLE_ALLY items, add party member target submenu.
			# CTB ruling (struktured 2026-10-03): a heal or revive item's target menu lets the
			# player pick ANY ally — selection happens before execution, so the chosen state is
			# a guess. Non-heal/revive single-ally items (buffs) keep the alive-only filter.
			if target_type == ItemSystem.TargetType.SINGLE_ALLY:
				var can_target_any: bool = _item_allows_any_ally_target(item.get("effects", {}))
				var ally_targets = []
				for i in range(_scene.party_members.size()):
					var member = _scene.party_members[i]
					if not is_instance_valid(member):
						continue
					if not member.is_alive and not can_target_any:
						continue
					ally_targets.append(_item_ally_row(item_id, member, i))
				if ally_targets.size() > 0:
					item_items.append(_with_new_badge({
						"id": "item_menu_" + item_id,
						"label": "%s x%d" % [item["name"], quantity],
						"icon_id": item_id,
						"submenu": ally_targets
					}, item_id))
			# For SINGLE_ENEMY items, add enemy target submenu
			elif target_type == ItemSystem.TargetType.SINGLE_ENEMY and alive_enemies.size() > 0:
				var enemy_targets = []
				for enemy in alive_enemies:
					var enemy_idx = _scene.test_enemies.find(enemy)
					var target_pos = Vector2.ZERO
					if enemy_idx >= 0 and enemy_idx < _scene.enemy_sprite_nodes.size():
						var s = _scene.enemy_sprite_nodes[enemy_idx]
						if is_instance_valid(s):
							target_pos = s.get_meta("home_position", s.global_position)  # 2026-07-15: prefer home_position (stamped at spawn) so a mid-animation sprite doesn't misalign the highlight box
					enemy_targets.append(_with_item_reject({
						"id": "item_" + item_id + "_enemy_" + str(enemy_idx),
						"label": "%s (%d HP)" % [enemy.combatant_name, enemy.current_hp],
						"data": {"item_id": item_id, "target_idx": enemy_idx, "target_type": "enemy", "target_pos": target_pos}
					}, item_id, [enemy]))
				item_items.append(_with_new_badge({
					"id": "item_menu_" + item_id,
					"label": "%s x%d" % [item["name"], quantity],
					"icon_id": item_id,
					"submenu": enemy_targets
				}, item_id))
			else:
				# Other target types (ALL_ALLIES, ALL_ENEMIES, SELF) don't need submenu
				item_items.append(_with_new_badge(_item_flat_row(item_id, item, quantity, _targets_for_item_without_picker(item, combatant, alive_enemies)), item_id))
		if item_items.size() > 0:
			items.append({
				"id": "item_menu",
				"label": "Item",
				"submenu": item_items
			})

	# Group attacks — offered when the engine would pool at least two PCs and enemies are alive.
	## ⛔ EVERY AP QUESTION HERE GOES TO BattleManager, which is what actually refuses. This block used to
	## answer them itself, over all alive members and with a phantom +1 AP for the actor — whose natural
	## gain is already in current_ap by the time this menu opens. Measured in a live battle: actor at 3 AP
	## with the party at 4 showed Limit Break ENABLED and player_group_attack REFUSED it.
	var participants: Array[Combatant] = BattleManager.group_participants()
	if participants.size() >= 2 and alive_enemies.size() > 0:
		var can_combo_magic = BattleManager.group_ap_shortfall("combo_magic") == null
		var combo_elements: Array[String] = combo_elements_for(participants)
		## Each row carries WHY instead of a bare bool — see _group_ap_reason. Combo magic has TWO
		## causes and they are not interchangeable: no amount of waiting fixes a party that cannot
		## field two elements, so the element cause is named last and wins.
		var all_out_reason: String = _group_ap_reason("all_out_attack")
		var limit_reason: String = _group_ap_reason("limit_break")
		var combo_reason: String = _group_ap_reason("combo_magic")
		## ONE predicate decides both the tooltip bool and the reason. Two copies of `< 2` could
		## drift, and then the row would be offered while the reason named elements, or refused with
		## nothing to read — two sources for one surface, where only the consumer's choice is wrong.
		if combo_elements.size() < 2:
			can_combo_magic = false
			combo_reason = "Needs 2 magic elements — party has %d" % combo_elements.size()
		var combo_tooltip = "Fuse party elements into combined magic (costs 2 AP each)"
		if can_combo_magic and combo_elements.size() >= 3:
			combo_tooltip += " — Prism Convergence!"
		elif can_combo_magic and combo_elements.size() == 2:
			var has_f = "fire" in combo_elements
			var has_i = "ice" in combo_elements
			var has_l = "lightning" in combo_elements
			if has_f and has_i: combo_tooltip += " — Steam Eruption"
			elif has_f and has_l: combo_tooltip += " — Plasma Storm"
			elif has_i and has_l: combo_tooltip += " — Shatter Nova"
		var group_items = []
		group_items.append({
			"id": "group_all_out",
			"label": "All-Out Attack",
			"tooltip": "All party members strike together (costs 1 AP each)",
			"data": {"group_type": "all_out_attack"},
			"reject_reason": all_out_reason,
			"commits_alone": true,
		})
		group_items.append({
			"id": "group_combo_magic",
			"label": "Combo Magic",
			"tooltip": combo_tooltip,
			"data": {"group_type": "combo_magic"},
			"reject_reason": combo_reason,
			"commits_alone": true,
		})
		group_items.append({
			"id": "group_limit",
			"label": "Limit Break",
			"tooltip": "Ultimate combined assault — requires 4 AP from all members",
			"data": {"group_type": "limit_break"},
			"reject_reason": limit_reason,
			"commits_alone": true,
		})
		# Formation Special — unlocked by specific party job compositions
		var formation = _detect_formation(participants)
		if not formation.is_empty():
			var formation_cost: int = int(formation.get("ap_cost", 2))
			var formation_reason: String = _group_ap_reason("formation", formation_cost)
			## The cooldown is the engine's to answer, like every AP question in this block — a second
			## copy of the rule here is how the row came to say ENABLED while the engine refused.
			var formation_cooldown: int = BattleManager.formation_cooldown_remaining()
			if formation_cooldown > 0:
				formation_reason = "Re-forming — %d round(s)" % formation_cooldown
			group_items.append({
				"id": "group_formation",
				"label": formation["name"],
				"tooltip": formation["tooltip"],
				"data": {"group_type": "formation", "formation_id": formation["id"]},
				"reject_reason": formation_reason,
				"commits_alone": true,
			})
		items.append({
			"id": "group_menu",
			"label": "Group",
			"submenu": group_items
		})

	# Scan is NOT intrinsic (struktured playtest 2026-08-22: "scan should be an ability not
	# intrinsic to a player"). It is a real ability — abilities.json `scan`, 3 MP, effect
	# "scan", handler BattleManager:5564 — and it lives in the Rogue's kit, so weakness
	# intel is something you BRING. The reveal still lands: BattleUIManager:823 ORs
	# _revealed_enemies with the intel_revealed meta the ability sets.

	# Wave E — 'Address' command. Gated on the active boss having an entry
	# in data/boss_dialogue.json. Opens a verb-picker submenu; selecting a
	# verb sends a deterministic directive_text to BossDialogue. Mock-class
	# verbs can BACKFIRE — by design (see jailbreak_vulnerabilities).
	var boss_dlg = combatant.get_tree().root.get_node_or_null("BossDialogue") if combatant.is_inside_tree() else null
	if boss_dlg and alive_enemies.size() > 0:
		var address_targets: Array = []
		for enemy in alive_enemies:
			var persona_id: String = enemy.get_meta("llm_persona_id", "")
			if persona_id == "":
				persona_id = enemy.get_meta("monster_type", "")
			if persona_id == "" or not boss_dlg.has_entry(persona_id):
				continue
			var verbs = boss_dlg.get_verbs(persona_id)
			if not (verbs is Array) or verbs.size() == 0:
				continue
			var enemy_idx = _scene.test_enemies.find(enemy)
			var verb_items: Array = []
			for v in verbs:
				if not (v is Dictionary):
					continue
				var verb_id: String = str(v.get("id", ""))
				var verb_label: String = str(v.get("label", verb_id.capitalize()))
				var directive: String = str(v.get("directive", ""))
				if verb_id == "" or directive == "":
					continue
				verb_items.append({
					"id": "address_" + str(enemy_idx) + "_" + verb_id,
					"label": verb_label,
					"data": {
						"action": "address",
						"target_idx": enemy_idx,
						"persona_id": persona_id,
						"directive": directive,
					}
				})
			if verb_items.size() > 0:
				if alive_enemies.size() == 1:
					# Single eligible boss — surface verbs as the submenu.
					items.append({
						"id": "address_menu",
						"label": "Address",
						"tooltip": "Speak a directive at the boss. Some land — some BACKFIRE.",
						"submenu": verb_items,
					})
					break
				else:
					address_targets.append({
						"id": "address_target_" + str(enemy_idx),
						"label": enemy.combatant_name,
						"submenu": verb_items,
					})
		if address_targets.size() > 0:
			items.append({
				"id": "address_menu",
				"label": "Address",
				"tooltip": "Speak a directive at the boss. Some land — some BACKFIRE.",
				"submenu": address_targets,
			})

	# Defer — skip the turn for -50% incoming damage. struktured 2026-07-28: "you can always defer
	# (so that u can get 50% dmg reduction even if the advance points are full), but right now its
	# greyed out at max ap."
	#
	# The old `current_ap >= 4` gate was wrong twice over. execute_defer() grants NO AP — it only
	# sets is_defending (Combatant.gd:212), and its own docstring says so; AP accrues from the
	# natural per-turn +1, which clampi already caps harmlessly. So the gate withheld the entire
	# DEFENSIVE option on account of a resource benefit Defer does not provide. It was also
	# inconsistent: the L-shoulder shortcut defers at any AP, so the same action was available by
	# button and greyed in the menu.
	## LANDABLE, not disabled: a disabled row is SKIPPED by the cursor (Win98Menu:2087), so the player could not reach the one row that explains why their defence vanished — during the 2-turn window they are also taking 1.5x damage. The L/Q shoulder already says this in the battle log; the menu said nothing, which is the asymmetry reject_reason exists for (Win98Menu:2083).
	var defer_locked: bool = combatant.has_status("cannot_defer")
	items.append({
		"id": "defer",
		"label": "Defer",
		"data": null,
		"reject_reason": "Exposed — can't Defer" if defer_locked else ""
	})
	# On a TV always, pad or not: with only a remote, Right was the one way to queue and nothing on the menu said so.
	if KeyLabel.tv_remote and not RealPads.touch_pad:
		items.append({
			"id": Win98Menu.ADVANCE_ROW,
			"label": Win98Menu.ADVANCE_ROW_OFF,
			"tooltip": "Queue several actions for this turn, then Send them. Each costs 1 AP.",
			"data": null,
			"turnless": true,
		})
		## Four rows show at 200% above a front-rank hero, and Group or Address pushed Defer under the edge: both stand after these two on a TV.
		for id in ["group_menu", "address_menu"]:
			var at: int = items.map(func(r): return str(r.get("id", ""))).find(id)
			if at >= 0:
				items.append(items.pop_at(at))

	# Formation was KEY_F only and nothing else in src/ sets current_formation, so a pad could not
	# change formation at all. Every button in battle is bound, hence a menu row rather than a key.
	items.append({
		"id": "cycle_formation",
		"label": "Formation: %s" % _scene.FORMATION_NAMES[_scene.current_formation],
		"tooltip": "Reposition the party. Confirm or Advance cycles it. Costs no turn and is not queued.",
		"data": null,
		"turnless": true,
	})
	# Speed is a raw pad face or the backtick key; a TV remote has neither.
	if KeyLabel.remote_only():
		items.append({
			"id": "battle_speed",
			"label": _speed_row_label(),
			"tooltip": "One step faster; after the fastest it starts again at the slowest. Costs no turn.",
			"data": null,
			"turnless": true,
		})
		# The full log is L or a pad's stick click; a remote has neither.
		items.append({
			"id": "battle_log",
			"label": "Battle Log",
			"tooltip": "Everything that has happened in this fight. Up and Down scroll it. Costs no turn.",
			"data": null,
			"turnless": true,
		})

	return items


func _speed_row_label() -> String:
	return "Speed: %s" % _scene.BATTLE_SPEED_LABELS[_scene._battle_speed_index]


## Formula Sight — the Scriptweaver's `show_formulas` meta_effect. The row keeps its "~N dmg"; the
## tooltip under it shows the arithmetic BattleManager just did to get that N.
func _sees_formulas(combatant: Combatant) -> bool:
	return PassiveSystem.has_meta_effect(combatant, "show_formulas")


## " [KILL]" when the estimated hit meets or exceeds the target's current HP —
## the highest-value targeting cue (finish this enemy). Empty otherwise. The
## estimate is approximate (note the "~"), but est >= HP is the honest lethal
## signal; immune targets estimate 0 dmg so they never earn the tag.
func _lethal_tag(est_dmg: int, current_hp: int) -> String:
	return " [KILL]" if current_hp > 0 and est_dmg >= current_hp else ""


## Whether an ability actually deals HP damage, so the enemy-target submenu only
## shows a "~N dmg" estimate where it means something. physical/magic damage by
## definition; other types (support debuffs, steal, scan) deal none unless they
## carry an explicit positive damage figure (some summon/meta abilities do).
func _ability_deals_damage(ability: Dictionary) -> bool:
	var t: String = str(ability.get("type", ""))
	if t == "physical" or t == "magic":
		return true
	for key in ["power", "damage", "damage_multiplier"]:
		var v = ability.get(key)
		if v != null and float(v) > 0.0:
			return true
	return false


## The ENGINE gates an ability on JobSystem.can_use_ability, which also refuses on silence
## (JobSystem:770). The menu quoted MP alone, so a silenced caster's rows read as available and the
## turn was spent to learn otherwise — the exact waste struktured named when menu_error was added
## ("a wasted action because of insufficient resources ... should have a noise and/or text").
## Affordability keeps its own path: _reject_selection gives a custom reason PRIORITY over the MP
## line, so setting one here when MP is the cause would replace the number the player needs.
## One place rather than six return sites, and it ASKS the authority, so a later gate added to
## can_use_ability makes the row unavailable instead of silently costing a turn.
func _build_ability_menu_item(ability_id: String, combatant: Combatant, alive_enemies: Array[Combatant], canvas_transform: Transform2D) -> Dictionary:
	var item: Dictionary = _build_ability_row(ability_id, combatant, alive_enemies, canvas_transform)
	if item.is_empty() or combatant == null or not is_instance_valid(combatant):
		return item
	if bool(item.get("cost_affordable", true)) and not JobSystem.can_use_ability(combatant, ability_id):
		item["reject_reason"] = "Silenced — no abilities" if combatant.has_status("silence") \
				else "Can't use that right now"
	return item


func _build_ability_row(ability_id: String, combatant: Combatant, alive_enemies: Array[Combatant], canvas_transform: Transform2D) -> Dictionary:
	"""Build a single ability menu item (with target submenu if needed).
	   Returns {} for invalid abilities so callers can skip empty entries."""
	var ability = JobSystem.get_ability(ability_id)
	if ability.is_empty():
		return {}
	## Tick 374 routed the ENGINE and can_use_ability through this resolver and missed the menu,
	## so a passive's mp_cost_multiplier moved what was charged and not what was quoted or gated.
	var mp_cost: int = JobSystem.get_ability_mp_cost(combatant, ability_id)
	var can_afford: bool = combatant.current_mp >= mp_cost
	## MP is the ONLY thing short: the row is landable and keeps its targets, and Win98Menu lets three presses force it
	## (struktured 2026-11-07: the player may know an earlier slot restores the MP). Silence and the rest stay hard.
	var mp_short: bool = not can_afford and not combatant.has_status("silence") and combatant.knows_ability(ability_id)
	var offerable: bool = can_afford or mp_short
	## An ability's own AP cost beyond its slot's 1 (AbilityCost), named on the row so the Advance budget is legible.
	var extra_ap: int = AbilityCost.ap_for(combatant, ability_id)
	var ap_tag: String = "  +%d AP" % extra_ap if extra_ap > 0 else ""
	var target_type: String = ability.get("target_type", "single_enemy")

	var ability_desc: String = ability.get("description", "")
	var ability_tooltip: String = ability_desc if ability_desc != "" else "MP: %d" % mp_cost
	# Surface the element so it pairs with the enemy panel's "Weak: Fire" intel.
	var element_val = ability.get("element")
	if element_val != null and str(element_val).to_lower() != "none" and str(element_val) != "":
		ability_tooltip = "%s · %s" % [str(element_val).capitalize(), ability_tooltip]

	# Single-enemy targeting: build per-enemy submenu with damage estimates
	if target_type == "single_enemy" and alive_enemies.size() > 0 and offerable:
		var enemy_targets: Array = []
		for enemy in alive_enemies:
			var enemy_idx: int = _scene.test_enemies.find(enemy)
			var target_pos: Vector2 = Vector2.ZERO
			if enemy_idx >= 0 and enemy_idx < _scene.enemy_sprite_nodes.size():
				var s = _scene.enemy_sprite_nodes[enemy_idx]
				if is_instance_valid(s):
					target_pos = s.get_meta("home_position", s.global_position)  # 2026-07-15: prefer home_position (stamped at spawn) so a mid-animation sprite doesn't misalign the highlight box
			# Only damaging abilities get a "~N dmg" (and [KILL]) readout — a
			# debuff/steal/scan deals 0, so the estimate would be a bogus number.
			var enemy_label: String = "%s (%d HP)" % [enemy.combatant_name, enemy.current_hp]
			var row := {
				"id": "ability_" + ability_id + "_enemy_" + str(enemy_idx),
				"label": enemy_label,
				"data": {"ability_id": ability_id, "target_idx": enemy_idx, "target_type": "enemy", "target_pos": target_pos}
			}
			if str(ability.get("effect", "")) == "steal" and enemy.has_meta("_robbed"):
				row["reject_reason"] = "Nothing left to steal"
			if _ability_deals_damage(ability):
				var est: Dictionary = BattleManager.estimate_ability_breakdown(combatant, enemy, ability)
				var est_ability_dmg: int = int(est["damage"])
				row["label"] = enemy_label + " ~%d dmg%s" % [est_ability_dmg, _lethal_tag(est_ability_dmg, enemy.current_hp)]
				if _sees_formulas(combatant):
					row["tooltip"] = str(est["formula"])
			enemy_targets.append(row)
		if GroupCast.can_be_either(ability) and alive_enemies.size() > 1:
			enemy_targets.push_front(_everyone_row(ability, ability_id, combatant, alive_enemies, "enemy"))
		return {
			"id": "ability_menu_" + ability_id,
			"label": str(ability["name"]) + ap_tag,
			"cost": mp_cost,
			"cost_affordable": can_afford,
			"tooltip": ability_tooltip,
			"submenu": enemy_targets,
			"disabled": not offerable,
			"mp_short": mp_short
		}

	# Single-ally targeting (heal/buff) with party submenu. CTB ruling (struktured
	# 2026-10-03): a `healing`-typed ability's target list includes EVERY ally, dead or
	# full-HP — selection happens before execution, so the player is guessing. Non-heal
	# single_ally abilities (protect/shell/esuna/pray/etc) keep the alive-only filter.
	if target_type == "single_ally" and offerable:
		var is_heal_ability: bool = str(ability.get("type", "")) == "healing"
		var ally_targets: Array = []
		for i in range(_scene.party_members.size()):
			var member = _scene.party_members[i]
			if not is_instance_valid(member):
				continue
			if not member.is_alive and not is_heal_ability:
				continue
			var target_pos: Vector2 = _ally_target_pos(i)
			var heal_preview: String = ""
			if is_heal_ability and ability.has("heal_amount") and member.is_alive:
				## Quoted per ALLY: the dial, this member's passives and a curse on them all move it.
				heal_preview = " ~+%d" % BattleManager.estimate_heal_amount(combatant, member, ability)
			var hp_text: String = "KO'd" if not member.is_alive else "%d/%d HP" % [member.current_hp, member.max_hp]
			ally_targets.append({
				"id": "ability_" + ability_id + "_ally_" + str(i),
				"label": "%s (%s)%s%s" % [member.combatant_name, hp_text, heal_preview, _ally_state_tag(member)],
				"data": {"ability_id": ability_id, "target_idx": i, "target_type": "ally", "target_pos": target_pos}
			})
		var living: Array = _scene.party_members.filter(func(m): return is_instance_valid(m) and m.is_alive)
		if GroupCast.can_be_either(ability) and living.size() > 1:
			ally_targets.push_front(_everyone_row(ability, ability_id, combatant, living, "ally"))
		return {
			"id": "ability_menu_" + ability_id,
			"label": str(ability["name"]) + ap_tag,
			"cost": mp_cost,
			"cost_affordable": can_afford,
			"tooltip": ability_tooltip,
			"submenu": ally_targets,
			"disabled": not offerable,
			"mp_short": mp_short
		}

	# Dead-ally targeting (Raise) — CTB ruling (struktured 2026-10-03): shows EVERY
	# ally, living or KO'd, tagged by state. The player can't know who will still be
	# standing when a queued Raise resolves, so the guess is theirs to make.
	if target_type == "dead_ally" and offerable:
		var dead_targets: Array = []
		for i in range(_scene.party_members.size()):
			var member = _scene.party_members[i]
			if not is_instance_valid(member):
				continue
			var target_pos: Vector2 = _ally_target_pos(i)
			var hp_text: String = "KO" if not member.is_alive else "%d/%d HP" % [member.current_hp, member.max_hp]
			dead_targets.append({
				"id": "ability_" + ability_id + "_dead_" + str(i),
				"label": "%s (%s)%s" % [member.combatant_name, hp_text, _ally_state_tag(member)],
				"data": {"ability_id": ability_id, "target_idx": i, "target_type": "dead_ally", "target_pos": target_pos}
			})
		if dead_targets.size() > 0:
			return {
				"id": "ability_menu_" + ability_id,
				"label": str(ability["name"]) + ap_tag,
			"cost": mp_cost,
			"cost_affordable": can_afford,
				"tooltip": ability_tooltip,
				"submenu": dead_targets,
				"disabled": not offerable,
			"mp_short": mp_short
			}
		return {
			"id": "ability_" + ability_id,
			"label": str(ability["name"]) + ap_tag,
			"cost": mp_cost,
			"cost_affordable": can_afford,
			"tooltip": ability_tooltip,
			"data": {"ability_id": ability_id},
			"disabled": true
		}

	# AoE on all enemies — show [AoE] tag with total estimated damage
	if target_type == "all_enemies" and offerable:
		var aoe_label: String = "%s [AoE]" % ability["name"]
		if alive_enemies.size() > 0:
			## Each foe counts at most what it has left: summing full estimates read two 5-HP slimes as
			## ~720 damage. The KO count is the AoE's [KILL] tag.
			var total_est: int = 0
			var kos: int = 0
			for enemy in alive_enemies:
				var est: int = BattleManager.estimate_ability_damage(combatant, enemy, ability)
				total_est += mini(est, enemy.current_hp)
				if est >= enemy.current_hp:
					kos += 1
			aoe_label = "%s [AoE] ~%d total%s" % [ability["name"], total_est, ", %d KO" % kos if kos > 0 else ""]
		return {
			"id": "ability_" + ability_id,
			"label": aoe_label + ap_tag,
			"cost": mp_cost,
			"cost_affordable": can_afford,
			"tooltip": ability_tooltip + " (hits all enemies)",
			"data": {"ability_id": ability_id},
			"disabled": not offerable,
			"mp_short": mp_short
		}

	# Party-wide buff/heal — show [All] tag
	if target_type == "all_allies" and offerable:
		var all_label: String = "%s [All]" % ability["name"]
		if ability.has("heal_amount"):
			## "each" is one number for N receivers, and a curse or a passive on one of them makes it a
			## lie for that row. Quote the span when the party does not agree.
			var ests: Array = []
			for member in _scene.party_members:
				if is_instance_valid(member) and member.is_alive:
					ests.append(BattleManager.estimate_heal_amount(combatant, member, ability))
			all_label = "%s [All]%s" % [ability["name"], _heal_span_suffix(ests)]
		return {
			"id": "ability_" + ability_id,
			"label": all_label + ap_tag,
			"cost": mp_cost,
			"cost_affordable": can_afford,
			"tooltip": ability_tooltip + " (affects all allies)",
			"data": {"ability_id": ability_id},
			"disabled": not offerable,
			"mp_short": mp_short
		}

	# Default: single-target, self, or unaffordable — flat entry
	return {
		"id": "ability_" + ability_id,
		"label": str(ability["name"]) + ap_tag,
			"cost": mp_cost,
			"cost_affordable": can_afford,
		"tooltip": ability_tooltip,
		"data": {"ability_id": ability_id},
		"disabled": not offerable,
			"mp_short": mp_short
	}


func _build_free_move_item(combatant: Combatant, alive_enemies: Array[Combatant], canvas_transform: Transform2D) -> Dictionary:
	"""Build the per-job Free Move menu item.
	   - 'basic_attack' type: enemy submenu mirroring the legacy Attack flow
	   - 'ability' type: delegates to _build_ability_menu_item with the configured ability
	   Falls back to an Attack-style basic attack if the job has no free_move spec."""
	var free_move: Dictionary = combatant.job.get("free_move", {}) if combatant.job else {}
	var move_type: String = free_move.get("type", "basic_attack")
	var label: String = free_move.get("label", "Attack")

	## basic_attack jobs (Fighter/Rogue): _build_attack_item already emitted their row with
	## their label, so emitting here too would duplicate it.
	if move_type != "ability":
		return {}

	if move_type == "ability":
		var ability_id: String = free_move.get("ability_id", "")
		if ability_id == "":
			return {}
		var item = _build_ability_menu_item(ability_id, combatant, alive_enemies, canvas_transform)
		if item.is_empty():
			return {}
		# Tick 192: append compact hint (effect+scope) so flavor names like "Riff" hint at what they do.
		var ability_data: Dictionary = JobSystem.get_ability(ability_id) if JobSystem else {}
		var hint: String = _free_move_hint(ability_data)
		item["label"] = ("%s (%s)" % [label, hint]) if hint != "" else label
		return item

	return {}


## Attack row for EVERY job. Fighter/Rogue carry their own free_move label (Attack/Strike);
## ability-free-move jobs get a plain "Attack" alongside their Channel/Pray/Riff.
func _build_attack_item(combatant: Combatant, alive_enemies: Array[Combatant], canvas_transform: Transform2D) -> Dictionary:
	var free_move: Dictionary = combatant.job.get("free_move", {}) if combatant.job else {}
	var label: String = "Attack"
	if str(free_move.get("type", "basic_attack")) != "ability":
		label = str(free_move.get("label", "Attack"))
	if alive_enemies.size() == 0:
		return {
			"id": "attack",
			"label": label,
			"data": null,
			"disabled": true
		}
	var enemy_targets: Array = []
	for enemy in alive_enemies:
		var enemy_idx: int = _scene.test_enemies.find(enemy)
		var target_pos: Vector2 = Vector2.ZERO
		if enemy_idx >= 0 and enemy_idx < _scene.enemy_sprite_nodes.size():
			var s = _scene.enemy_sprite_nodes[enemy_idx]
			if is_instance_valid(s):
				target_pos = s.get_meta("home_position", s.global_position)  # 2026-07-15: prefer home_position (stamped at spawn) so a mid-animation sprite doesn't misalign the highlight box
		var est: Dictionary = BattleManager.estimate_attack_breakdown(combatant, enemy)
		var est_dmg: int = int(est["damage"])
		var row := {
			"id": "attack_" + str(enemy_idx),
			"label": "%s (%d HP) ~%d dmg%s" % [enemy.combatant_name, enemy.current_hp, est_dmg, _lethal_tag(est_dmg, enemy.current_hp)],
			"data": {"target_idx": enemy_idx, "action": "attack", "target_pos": target_pos}
		}
		if _sees_formulas(combatant):
			row["tooltip"] = str(est["formula"])
		enemy_targets.append(row)
	return {
		"id": "attack_menu",
		"label": label,
		"submenu": enemy_targets
	}


## Distinct magic elements the party can actually cast, for the Combo Magic gate.
##
## Reads each member's KNOWN abilities, not their job's base kit. get_job_abilities returns only
## job["abilities"] — it skips level unlocks, learned, purchased and the secondary job — so a Fighter
## who bought Fire, or anyone lending a secondary caster's kit, contributed nothing and Combo Magic
## stayed greyed out for a party that could genuinely fuse. struktured 2026-09-06: provenance is
## irrelevant, one predicate everywhere.
## A GREYED ROW CANNOT SHOW ITS OWN TOOLTIP. The four Group rows carried `disabled: not can_X`, and
## the cursor SKIPS a disabled row (Win98Menu._opening_index), so "requires 4 AP from all members"
## sat on a row the player could never land on. With every row unpayable the cursor fell back to a
## disabled row 0 and confirm said "Can't use that right now" — no cause, while group_ap_shortfall
## had already identified the member who was short and by how much. This carries that out.
##
## Returns "" when the attack is payable, so a usable row stays fully usable; a non-empty reason
## keeps the row greyed (Win98Menu:1131 dims a reject_reason row exactly as it dims a disabled one)
## but LANDABLE, which is the whole difference.
func _group_ap_reason(group_type: String, ap_cost: int = -1) -> String:
	var blocker: Combatant = BattleManager.group_ap_shortfall(group_type, ap_cost)
	if blocker == null:
		return ""
	var need: int = ap_cost if ap_cost >= 0 else int(BattleManager.GROUP_AP_COST.get(group_type, 1))
	return "%s needs %d AP (has %d)" % [blocker.combatant_name, need, blocker.current_ap]


static func combo_elements_for(members: Array) -> Array[String]:
	var out: Array[String] = []
	for m in members:
		if m == null or not is_instance_valid(m) or not m.has_method("get_known_abilities"):
			continue
		for ability_id in m.get_known_abilities():
			var ability: Dictionary = JobSystem.get_ability(str(ability_id))
			if str(ability.get("type", "")) != "magic" or not ability.has("element"):
				continue
			var elem: String = str(ability["element"])
			if elem != "" and not out.has(elem):
				out.append(elem)
	return out


## The "everyone" row of a one-or-all spell, quoting what each target gets from the same spread row the cast will land.
func _everyone_row(ability: Dictionary, ability_id: String, caster: Combatant, targets: Array, side: String) -> Dictionary:
	var wide: Dictionary = GroupCast.spread(ability)
	var label := "All enemies" if side == "enemy" else "All allies"
	if side == "enemy" and _ability_deals_damage(wide):
		var each: Array = []
		var total: int = 0
		var kos: int = 0
		for t in targets:
			var est: int = BattleManager.estimate_ability_damage(caster, t, wide)
			each.append(est)
			total += mini(est, t.current_hp)
			kos += 1 if est >= t.current_hp else 0
		var lo: int = int(each.min())
		var hi: int = int(each.max())
		label += " ~%s each, ~%d total%s" % [str(lo) if lo == hi else "%d-%d" % [lo, hi], total, ", %d KO" % kos if kos > 0 else ""]
	elif float(wide.get("heal_amount", 0)) > 0.0:
		label += _heal_span_suffix(targets.map(func(t): return BattleManager.estimate_heal_amount(caster, t, wide)))
	return {
		"id": "ability_" + ability_id + "_all",
		"label": label,
		"tooltip": GroupCast.terms(ability),
		"data": {"ability_id": ability_id, "target_all": true, "target_type": side}
	}


## " ~+N each", or " ~+lo-hi each" when members would receive different amounts; "" when nothing heals.
func _heal_span_suffix(amounts: Array) -> String:
	if amounts.is_empty():
		return ""
	var lo: int = int(amounts.min())
	var hi: int = int(amounts.max())
	if hi <= 0:
		return ""
	return " ~+%d each" % lo if lo == hi else " ~+%d-%d each" % [lo, hi]


## The row for an item with no target picker (party-wide, all enemies, self).
## A just-picked-up item wears NEW until the cursor rests on its row (struktured 2026-11-01), same as the field menus.
static func _with_new_badge(row: Dictionary, item_id: String) -> Dictionary:
	if GameState and GameState.is_unseen(item_id):
		row["badge"] = NewItemTag.TEXT
		row["on_highlight"] = func(): GameState.mark_seen(item_id)
	return row


func _item_flat_row(item_id: String, item: Dictionary, quantity: int, targets: Array) -> Dictionary:
	var ests: Array = []
	for t in targets:
		if is_instance_valid(t) and t is Combatant and t.is_alive and _scene.party_members.has(t):
			ests.append(ItemSystem.estimate_item_heal(item_id, t))
	return _with_item_reject({
		"id": "item_" + item_id,
		"label": "%s x%d%s" % [item["name"], quantity, _heal_span_suffix(ests)],
		"icon_id": item_id,
		"data": {"item_id": item_id}
	}, item_id, targets)


## Selection-time confirm gate for an ability target (ally/dead_ally/enemy). CTB ruling
## (struktured 2026-10-03): a Raise can confirm on any ally, and a healing ability's "ally" row
## can confirm on any ally — the player is guessing at state the execution phase resolves later.
## Enemy targeting is unchanged (must be alive).
func _is_valid_ability_target(ability_id: String, target_type: String, target: Variant) -> bool:
	if not is_instance_valid(target):
		return false
	if target_type == "dead_ally":
		return true
	if target_type == "ally":
		return str(JobSystem.get_ability(ability_id).get("type", "")) == "healing" or target.is_alive
	return target.is_alive


## Selection-time confirm gate for an item target. Mirrors _is_valid_ability_target: a heal or
## revive item can confirm on any ally; everything else keeps the alive-only gate.
func _is_valid_item_target(item_id: String, target_type_str: String, target: Variant) -> bool:
	if not is_instance_valid(target):
		return false
	if target_type_str == "ally" and _item_allows_any_ally_target(ItemSystem.get_item(item_id).get("effects", {})):
		return true
	return target.is_alive


## True when this item's effect bundle heals or revives — CTB ruling (struktured 2026-10-03): its single-ally target list includes every ally regardless of alive/dead/full-HP state.
func _item_allows_any_ally_target(effects: Dictionary) -> bool:
	for key in ["revive", "heal_hp", "heal_hp_percent", "heal_mp", "heal_mp_percent", "cure_status", "cure_all_status"]:
		if effects.has(key):
			return true
	return false


## Visible state tag for a CTB guess target — picked at selection, resolved at execution. Derived from state, never hardcoded per ally.
func _ally_state_tag(member: Combatant) -> String:
	if not is_instance_valid(member):
		return ""
	## [KO] and [DEAD] read the same to the engine and NOT to the player: a permakilled ally cannot
	## be raised, and tagging them [KO] is what made the choice blind. Matches BattleScene's badge.
	if not member.is_alive:
		return " [DEAD]" if not member.can_be_revived() else " [KO]"
	if member.current_hp >= member.max_hp:
		return " [Full]"
	return ""


## The acting member's figure where it will stand while choosing: home, plus the step-out when it is the one stepped out.
func actor_rect_for_menu(sprite: Node2D, idx: int) -> Rect2:
	if not (sprite is AnimatedSprite2D):
		return Rect2()
	var at: Vector2 = sprite.get_meta("home_position", sprite.position)
	if _scene.get("_stepped_out_idx") == idx:
		at += _scene.get("_stepped_out_shift")
	var fig: Rect2 = AdvanceAuraClass.figure_rect_in_sprite(sprite, &"idle")
	return Rect2(at + fig.position, fig.size)


## A menu that would cover the actor goes below it, else above it, else to its left; one that does not stays put.
## A menu's y so that it ends at or above `floor_y`, never rising past `top`; a menu taller than the band keeps its top row.
static func menu_y_above_floor(y: float, height: float, floor_y: float, top: float = 30.0) -> float:
	return maxf(top, minf(y, floor_y - height))


static func menu_clear_of(actor: Rect2, menu: Rect2, vp: Vector2, margin: float = 8.0, top: float = 30.0, bottom: float = 40.0) -> Vector2:
	if not menu.intersects(actor.grow(margin - 1.0)):
		return menu.position
	var below := actor.end.y + margin
	if below + menu.size.y <= vp.y - bottom:
		return Vector2(menu.position.x, below)
	var above := actor.position.y - margin - menu.size.y
	if above >= top:
		return Vector2(menu.position.x, above)
	return Vector2(maxf(10.0, actor.position.x - margin - menu.size.x), menu.position.y)


## The menu's x so it ends short of the party column, never moving right and never past the left column.
static func menu_x_left_of_party(x: float, w: float, party_left: float, gap: float = 6.0) -> float:
	return maxf(minf(x, BattleUIManager.LEFT_COLUMN_RIGHT + gap), minf(x, party_left - gap - w))


## True when the menu starts inside the left column (enemy list, log, turn order); it opens at 42% of the screen, so only the push-left fallback gets there.
static func menu_covers_left_column(menu: Rect2) -> bool:
	return menu.position.x < BattleUIManager.LEFT_COLUMN_RIGHT


## The taller of the bands below and above the actor, as (top, bottom): a menu kept there scrolls its rows to fit.
static func menu_scroll_band(actor: Rect2, floor_y: float, margin: float = 8.0, top: float = 30.0) -> Vector2:
	var below := Vector2(actor.end.y + margin, floor_y)
	var above := Vector2(top, actor.position.y - margin)
	return below if below.y - below.x >= above.y - above.x else above


## The width a menu standing left of the actor must narrow to so it ends short of them, or 0 when it already stands clear
## (or no menu could: under MIN_WIDTH of room). SQUEEZE_GAP, not the 8 px margin, so the rows lose as little as they can.
const SQUEEZE_GAP := 2.0
const MENU_LEFT_EDGE := 10.0
const MENU_MIN_WIDTH := 210


static func menu_width_left_of(actor: Rect2, menu: Rect2) -> int:
	if not menu.intersects(actor):
		return 0
	var room := int(floor(actor.position.x - SQUEEZE_GAP - MENU_LEFT_EDGE))
	return room if room >= MENU_MIN_WIDTH and room < int(menu.size.x) else 0


## Where party member i is standing for the target box: home, or stepped out if it is their selection turn. ZERO = no sprite.
## Who a command row would land on, for the frames on the field and the lit panels. Empty for a row that picks nobody.
func aims_of(item: Dictionary) -> Array:
	var data = item.get("data", null)
	if not (data is Dictionary):
		return []
	var kind := str(data.get("target_type", ""))
	if data.has("target_idx"):
		return _aims_on("ally" if kind in ["ally", "dead_ally"] else "enemy", int(data["target_idx"]))
	if bool(data.get("target_all", false)):
		return _aims_on(kind)
	## These rows confirm directly. There is no target submenu to light the panels.
	if data.has("item_id"):
		var consumable: Dictionary = ItemSystem.get_item(str(data["item_id"]))
		match int(consumable.get("target_type", -1)):
			ItemSystem.TargetType.ALL_ALLIES:
				return _aims_on("ally")
			ItemSystem.TargetType.ALL_ENEMIES:
				return _aims_on("enemy")
			ItemSystem.TargetType.SELF:
				return _aim_at_actor()
		return []
	match str(JobSystem.get_ability(str(data["ability_id"])).get("target_type", "")) if data.has("ability_id") else "":
		"self":
			return _aim_at_actor()
		"all_enemies":
			return _aims_on("enemy")
		"all_allies":
			return _aims_on("ally")
	return []


func _aim_at_actor() -> Array:
	var actor := BattleManager.current_combatant
	var idx: int = _scene.party_members.find(actor) if actor else 0
	## A missing index means "everyone" to _aims_on.
	return _aims_on("ally", idx) if idx >= 0 else []


## One fighter of a side, or with no index everyone living on it.
func _aims_on(side: String, only: int = -1) -> Array:
	var out: Array = []
	var fighters: Array = _scene.party_members if side == "ally" else _scene.test_enemies
	for i in fighters.size():
		var who = fighters[i]
		if not is_instance_valid(who) or (only >= 0 and i != only) or (only < 0 and not who.is_alive):
			continue
		var pos := Vector2.ZERO
		if side == "ally":
			pos = _ally_target_pos(i)
		elif i < _scene.enemy_sprite_nodes.size() and is_instance_valid(_scene.enemy_sprite_nodes[i]):
			var s = _scene.enemy_sprite_nodes[i]
			pos = s.get_meta("home_position", s.global_position)
		out.append({"who": who, "side": side, "pos": pos})
	return out


func _on_targets_hovered(aims: Array) -> void:
	if is_instance_valid(_scene) and _scene._ui_manager:
		_scene._ui_manager.mark_targets(aims.map(func(a): return a["who"]))


func _ally_target_pos(i: int) -> Vector2:
	if i < 0 or i >= _scene.party_sprite_nodes.size():
		return Vector2.ZERO
	var s = _scene.party_sprite_nodes[i]
	if not is_instance_valid(s):
		return Vector2.ZERO
	var pos: Vector2 = s.get_meta("home_position", s.global_position)
	if _scene.get("_stepped_out_idx") == i:
		pos += _scene.get("_stepped_out_shift")
	return pos


## One ally row of an item's target list. Landable even when the item would do nothing, so confirm can say why instead of spending it.
func _item_ally_row(item_id: String, member: Combatant, i: int) -> Dictionary:
	var target_pos: Vector2 = _ally_target_pos(i)
	var hp_label: String = "KO'd" if not member.is_alive else "%d/%d HP" % [member.current_hp, member.max_hp]
	## Same "~+N" an ability heal's row carries, from the heal() chain the item will run.
	var quote: int = ItemSystem.estimate_item_heal(item_id, member) if member.is_alive else ItemSystem.estimate_item_revive(item_id, member)
	var heal_quote: String = " ~+%d" % quote if quote > 0 else ""
	return _with_item_reject({
		"id": "item_" + item_id + "_ally_" + str(i),
		"label": "%s (%s)%s%s" % [member.combatant_name, hp_label, heal_quote, _ally_state_tag(member)],
		"data": {"item_id": item_id, "target_idx": i, "target_type": "ally", "target_pos": target_pos}
	}, item_id, [member])


# Tick 192: derive a compact effect+scope hint from ability data so per-job Free Move labels self-document. Returns "" for unknown shapes (label stays bare).
func _free_move_hint(ability: Dictionary) -> String:
	if ability.is_empty():
		return ""
	var symbol: String = ""
	match str(ability.get("type", "")):
		"mp_restore":
			symbol = "MP+"
		"heal":
			symbol = "HP+"
		_:
			return ""
	match str(ability.get("target_type", "")):
		"self":
			return "%s self" % symbol
		"single_ally":
			return "%s ally" % symbol
		"all_allies":
			return "%s party" % symbol
		_:
			return symbol


## Whole-party and self items have no target submenu. The targets here are the ones confirm will pass to player_item.
func _targets_for_item_without_picker(item: Dictionary, combatant, alive_enemies: Array) -> Array:
	var target_type: int = int(item.get("target_type", ItemSystem.TargetType.SINGLE_ALLY))
	var targets: Array = []
	match target_type:
		ItemSystem.TargetType.SINGLE_ENEMY:
			if alive_enemies.size() > 0:
				targets = [alive_enemies[0]]
		ItemSystem.TargetType.ALL_ENEMIES:
			targets = alive_enemies
		ItemSystem.TargetType.ALL_ALLIES:
			# Mega Potion / Mega Ether / Megalixir / Tent — the whole alive party, not the leader alone.
			for m in _scene.party_members:
				if is_instance_valid(m) and m.is_alive:
					targets.append(m)
		ItemSystem.TargetType.SINGLE_ALLY, ItemSystem.TargetType.SELF:
			var it_target = combatant if combatant else (_scene.party_members[0] if _scene.party_members.size() > 0 else null)
			if it_target:
				targets = [it_target]
	return targets


## Advance kept only rows with a target_idx, so Cleave, Channel, and a party potion queued then committed were dropped and a lone one deferred.
func _targets_for_ability_without_picker(ability_id: String, combatant, alive_enemies: Array) -> Array:
	var ability: Dictionary = JobSystem.get_ability(ability_id) if JobSystem else {}
	var target_type: String = str(ability.get("target_type", "single_enemy"))
	var focus = null
	var hit_all := false
	match target_type:
		"all_enemies":
			if alive_enemies.is_empty():
				return []
			focus = alive_enemies[0]
			hit_all = true
		"single_ally", "all_allies", "self":
			focus = combatant if combatant else (_scene.party_members[0] if _scene.party_members.size() > 0 else null)
			if focus == null:
				return []
		_:
			if alive_enemies.is_empty():
				return []
			focus = alive_enemies[0]
	if not _scene.has_method("_targets_for_queued_ability"):
		return []
	return (_scene._targets_for_queued_ability(ability_id, focus, hit_all) as Array).duplicate()


func _with_item_reject(row: Dictionary, item_id: String, targets: Array) -> Dictionary:
	if ItemSystem == null:
		return row
	var why := str(ItemSystem.ineffective_use_reason(item_id, targets, true))
	if why != "":
		row["reject_reason"] = why
	return row


func _on_win98_menu_selection(item_id: String, item_data: Variant) -> void:
	"""Handle Win98 menu item selection"""
	# Force close menu first before processing action
	close_win98_menu()

	var alive_enemies = get_alive_enemies()
	var current = BattleManager.current_combatant

	# Save command memory for next turn
	if current and _scene.command_memory_enabled:
		if item_id.begins_with("attack_"):
			current.last_menu_selection = "attack_menu"
			current.last_attack_selection = item_id
			print("[CMD MEM] %s -> attack_menu / %s (single action)" % [current.combatant_name, item_id])
		elif item_id.begins_with("ability_") or (item_data is Dictionary and item_data.has("ability_id")):
			current.last_menu_selection = "ability_menu"
			if item_data is Dictionary and item_data.has("ability_id"):
				var ability_id = item_data.get("ability_id", "")
				if item_id.begins_with("ability_menu_"):
					current.last_ability_selection = item_id.substr(0, item_id.find("_enemy_") if "_enemy_" in item_id else item_id.length())
				elif "_enemy_" in item_id or "_ally_" in item_id:
					current.last_ability_selection = "ability_menu_" + ability_id
				## ⛔ NORMALISE, because the validator strips exactly "ability_menu_" and a raw
				## "ability_<id>" survives that strip with the prefix attached, so can_use_ability
				## is asked about "ability_battle_hymn" and the memory is discarded. AoE, [All],
				## self-target and unaffordable rows all take this branch -- they carry no
				## _enemy_/_ally_ suffix, so they never reached the elif that already does this.
				else:
					current.last_ability_selection = ("ability_menu_" + ability_id) if ability_id != "" else item_id
			print("[CMD MEM] %s -> ability_menu / %s (single action)" % [current.combatant_name, current.last_ability_selection])
		elif item_id.begins_with("item_"):
			current.last_menu_selection = "item_menu"
			if item_data is Dictionary and item_data.has("item_id"):
				var i_id = item_data.get("item_id", "")
				if "_ally_" in item_id or "_enemy_" in item_id:
					current.last_item_selection = "item_menu_" + i_id
				else:
					current.last_item_selection = item_id
			print("[CMD MEM] %s -> item_menu / %s (single action)" % [current.combatant_name, current.last_item_selection])

	# Autobattle menu pick — JUST FOR THIS TURN, not a permanent toggle.
	# User clarified the model 2026-05-03:
	#   menu "Auto"     = one-shot per-character auto for current turn
	#   Minus button    = sticky global toggle (persists across turns + battles)
	# Save the sticky state, force-enable for this turn, run the autobattle
	# decision, then restore the sticky state. If sticky was already on,
	# this is a no-op restore; if sticky was off, character returns to manual
	# next turn.
	if item_id == "autobattle" and item_data is Dictionary:
		var combatant_for_auto = item_data.get("combatant", null)
		if combatant_for_auto:
			var char_id = combatant_for_auto.combatant_name.to_lower().replace(" ", "_")
			var was_enabled = AutobattleSystem.is_autobattle_enabled(char_id)
			AutobattleSystem.set_autobattle_enabled(char_id, true)
			SoundManager.play_ui("autobattle_on")
			_log_aside("[color=%s]%s: Auto (this turn)[/color]" % [AccessibilityPalette.bonus_bbcode(), combatant_for_auto.combatant_name])
			print("[AUTOBATTLE] %s — one-shot auto turn (sticky was %s)" % [combatant_for_auto.combatant_name, was_enabled])
			BattleManager.execute_autobattle_for_current()
			# Restore the sticky state so the [A] indicator and future-turn
			# behavior follow the user's most recent global choice.
			AutobattleSystem.set_autobattle_enabled(char_id, was_enabled)
			_scene._update_ui()
		return

	# Trust toggle — flip the per-PC player_trust flag (queue #4 split from
	# autobattle_locked so the story reconciler doesn't wipe player intent).
	# Menu can show for a locked PC when Debug: Unlock All Party is on, so
	# this MUST handle BOTH directions or the turn soft-locks (bug 2026-
	# 06-14: untrust closed the menu and left the PC mid-selection with no
	# input surface).
	if item_id == "trust_toggle" and item_data is Dictionary:
		var combatant_for_trust = item_data.get("combatant", null)
		if combatant_for_trust and "player_trust" in combatant_for_trust:
			combatant_for_trust.player_trust = not combatant_for_trust.player_trust
			var new_state = "ON" if combatant_for_trust.player_trust else "OFF"
			SoundManager.play_ui("autobattle_on" if combatant_for_trust.player_trust else "autobattle_off")
			_log_aside("[color=cyan]%s: Trust %s[/color]" % [combatant_for_trust.combatant_name, new_state])
			if combatant_for_trust.player_trust:
				# Trust ON → delegate this turn to the AI (queues an action and
				# advances the selection order).
				close_win98_menu()
				BattleManager.execute_autobattle_for_current()
			else:
				# Trust OFF → player keeps manual control of this turn. Reopen
				# the command menu (deferred to avoid re-entrancy with the
				# in-flight selection callback) with the refreshed Trust label,
				# so the turn isn't left soft-locked with no input surface.
				close_win98_menu()
				call_deferred("show_win98_command_menu", combatant_for_trust)
			_scene._update_ui()
		return

	# Formation costs no turn. A lone selection still calls cycle_formation(), the same function as F.
	if item_id == "cycle_formation":
		if _scene.has_method("cycle_formation"):
			_scene.cycle_formation()
		if current and (_scene.active_win98_menu == null or not is_instance_valid(_scene.active_win98_menu)):
			call_deferred("show_win98_command_menu", current)
		elif _scene.active_win98_menu and is_instance_valid(_scene.active_win98_menu) and _scene.active_win98_menu.has_method("rename_item"):
			_scene.active_win98_menu.rename_item("cycle_formation", "Formation: %s" % _scene.FORMATION_NAMES[_scene.current_formation])
		return

	# Unreachable via the menu since struktured's 2026-10-03 ruling removed the Auto Rules
	# row — the editor opens only via the Start/F5 BUTTON now (GameLoop handles those
	# directly). Left in case some other caller still emits this id.
	if item_id == "autobattle_edit":
		# Runtime lookup — GameLoop is autoloaded at /root/GameLoop
		var game_loop = _scene.get_tree().root.get_node_or_null("GameLoop") if _scene and _scene.get_tree() else null
		if game_loop and game_loop.has_method("_toggle_autobattle_editor"):
			game_loop._toggle_autobattle_editor()
		return

	# Scan enemy — reveal stats, weaknesses, drops
	## Unreachable since the intrinsic Scan row was removed — no scan_ ids are built now.
	## Kept with _show_scan_popup/_add_scan_indicators_to_sprite pending a ruling on whether
	## the scan ABILITY should drive them (it currently reveals + logs, but shows no popup).
	if item_id.begins_with("scan_") and item_data is Dictionary:
		var target_idx = item_data.get("target_idx", -1)
		if target_idx >= 0 and target_idx < _scene.test_enemies.size():
			var target = _scene.test_enemies[target_idx]
			if is_instance_valid(target) and target.is_alive:
				_scene._ui_manager.reveal_enemy_stats(target)
				_show_scan_popup(target)
				_add_scan_indicators_to_sprite(target)
				_scene.log_message("[color=aqua]Scanned %s![/color]" % target.combatant_name)
				# Scan uses the turn (costs 1 AP via defer-like action)
				BattleManager.player_defer()
		return

	# Attack with target from menu tree
	if item_id.begins_with("attack_") and item_data is Dictionary:
		var target_idx = item_data.get("target_idx", -1)
		if target_idx >= 0 and target_idx < _scene.test_enemies.size():
			var target = _scene.test_enemies[target_idx]
			if is_instance_valid(target) and target.is_alive:
				_scene._execute_attack(target)
			else:
				_scene.log_message("Target no longer valid!")
		return

	# Ability with target from menu tree (enemy or ally)
	if item_data is Dictionary and item_data.has("ability_id") and item_data.has("target_idx"):
		var ability_id = item_data.get("ability_id", "")
		var target_idx = item_data.get("target_idx", -1)
		var target_type = item_data.get("target_type", "enemy")

		if ability_id != "" and target_idx >= 0:
			var target: Combatant = null

			if target_type == "ally" or target_type == "dead_ally":
				if target_idx < _scene.party_members.size():
					target = _scene.party_members[target_idx]
			else:
				if target_idx < _scene.test_enemies.size():
					target = _scene.test_enemies[target_idx]

			var is_valid_target = _is_valid_ability_target(ability_id, target_type, target)

			if is_valid_target:
				_scene._execute_ability(ability_id, target, false, bool(item_data.get("forced", false)))
			else:
				_scene.log_message("Target no longer valid!")
		return

	# The "everyone" row of a one-or-all spell
	if item_data is Dictionary and bool(item_data.get("target_all", false)):
		var wide_id: String = str(item_data.get("ability_id", ""))
		var everyone: Array = _scene._targets_for_queued_ability(wide_id, current, true)
		if everyone.is_empty():
			_scene.log_message("No valid targets!")
		else:
			_scene._execute_ability(wide_id, current, true, bool(item_data.get("forced", false)))
		return

	# Ability without pre-selected target (self/ally targeting or all enemies)
	if item_id.begins_with("ability_") and item_data is Dictionary:
		var ability_id = item_data.get("ability_id", "")
		if ability_id != "":
			var ability = JobSystem.get_ability(ability_id)
			var target_type = ability.get("target_type", "single_enemy")

			match target_type:
				"all_enemies":
					if alive_enemies.size() > 0:
						_scene._execute_ability(ability_id, alive_enemies[0], true, bool(item_data.get("forced", false)))
					else:
						_scene.log_message("No valid targets!")
				"single_ally", "all_allies", "self":
					var ab_target = current if current else (_scene.party_members[0] if _scene.party_members.size() > 0 else null)
					if ab_target:
						_scene._execute_ability(ability_id, ab_target, false, bool(item_data.get("forced", false)))
				_:
					if alive_enemies.size() > 0:
						_scene._execute_ability(ability_id, alive_enemies[0], false, bool(item_data.get("forced", false)))
		return

	# Item usage with target from menu tree
	if item_id.begins_with("item_") and item_data is Dictionary:
		var i_id = item_data.get("item_id", "")
		if i_id == "":
			return

		if item_data.has("target_idx"):
			var target_idx = item_data.get("target_idx", -1)
			var target_type_str = item_data.get("target_type", "ally")
			var target: Combatant = null

			if target_type_str == "ally" and target_idx >= 0 and target_idx < _scene.party_members.size():
				target = _scene.party_members[target_idx]
			elif target_type_str == "enemy" and target_idx >= 0 and target_idx < _scene.test_enemies.size():
				target = _scene.test_enemies[target_idx]

			var valid: bool = _is_valid_item_target(i_id, target_type_str, target)
			if valid:
				BattleManager.player_item(i_id, [target])
			else:
				_scene.log_message("Target no longer valid!")
			return

		# Fallback: no pre-selected target. Same target set the menu used when it decided the row was worth confirming.
		var item = ItemSystem.get_item(i_id)
		var targets = _targets_for_item_without_picker(item, current, alive_enemies)

		if targets.size() > 0:
			BattleManager.player_item(i_id, targets)
		else:
			_scene.log_message("No valid targets!")
		return

	# Group attack (All-Out Attack / Combo Magic / Limit Break / Formation Special)
	if item_id.begins_with("group_") and item_data is Dictionary:
		var group_type: String = item_data.get("group_type", "all_out_attack")
		var formation_id: String = item_data.get("formation_id", "")
		_scene.log_message(group_attack_banner(group_type, formation_id))
		BattleManager.player_group_attack(group_type, formation_id)
		_scene._update_ui()
		return

	# Wave E — Address the Boss (jailbreak attempt). Sends the deterministic
	# directive_text to BattleManager.try_player_jailbreak_directive, which
	# defers to BossDialogue.check_jailbreak (substring keyword match). On
	# hit, BattleManager applies the consequence — story-flag safe via
	# CONSEQUENCE_ALLOWLIST. The address action consumes the turn (defer).
	if item_id.begins_with("address_") and item_data is Dictionary and item_data.get("action", "") == "address":
		var directive: String = str(item_data.get("directive", ""))
		var persona_id: String = str(item_data.get("persona_id", ""))
		_log_aside("[color=#88ccff]%s: \"%s\"[/color]" % [current.combatant_name, directive])
		var landed: bool = BattleManager.try_player_jailbreak_directive(directive)
		if landed:
			_scene.log_message("[color=yellow]⚠ DIRECTIVE OVERRIDE ACCEPTED[/color]")
			if _scene.has_method("_show_address_banner"):
				_scene._show_address_banner("⚠ DIRECTIVE OVERRIDE ACCEPTED")
		else:
			_scene.log_message("[color=gray]%s does not react.[/color]" % BattleManager._resolve_boss_display_name(persona_id))
		# Address consumes the turn.
		BattleManager.player_defer()
		_scene._update_ui()
		return

	# Defer - skip turn, gain +1 AP
	if item_id == "defer":
		## Tick 174: defer log emit centralized in BattleManager.
		## player_defer — don't pre-emit here.
		BattleManager.player_defer()
		_scene._update_ui()
		return


## The aura clears on commit, defer, go-back and close. queue_changed(0) also clears it on submit and
## close, but defer and go-back are not queue mutations, so those need the explicit call.
func _clear_aura() -> void:
	if _scene and _scene.has_method("_clear_advance_aura"):
		_scene._clear_advance_aura()


func _on_win98_menu_closed(closing_menu: Node = null) -> void:
	"""Handle Win98 menu being closed. Identity guard (msg 2529): the bound closing_menu is the specific instance that emitted menu_closed. Only null active_win98_menu if it still references THIS closing menu — otherwise the next PC's menu already spawned and we'd orphan it. The bind() at the connect site passes the menu instance in; a plain connect() would fall back to closing_menu=null and skip the guard (safe default preserving pre-fix behavior for any future emit path that doesn't go through the standard connect)."""
	trace_menu("[MENU-NULL] t=%dms path=menu_closed_signal closing=%s active=%s" % [Time.get_ticks_msec(), _instance_id(closing_menu), _instance_id(_scene.active_win98_menu)])
	if closing_menu != null and _scene.active_win98_menu != null and _scene.active_win98_menu != closing_menu:
		# The closing menu is stale — a later menu is already active. Don't null the active ref or the watchdog force-spawns a duplicate.
		return
	_clear_aura()
	_scene.active_win98_menu = null


## Helper for the [MENU-NULL] diagnostic line — a compact identity for a Node so the repro cap timeline can correlate emitter vs active. Returns "null" for null refs, "invalid" for freed instances, "<class#id>" otherwise.
func _instance_id(n: Object) -> String:
	if n == null:
		return "null"
	if not is_instance_valid(n):
		return "invalid"
	return "%s#%d" % [n.get_class(), n.get_instance_id()]


func _on_win98_actions_submitted(actions: Array) -> void:
	"""Handle multiple actions submitted via Advance mode (Brave)"""
	_clear_aura()
	trace_menu("[MENU-NULL] t=%dms path=actions_submitted count=%d" % [Time.get_ticks_msec(), actions.size()])
	## Close the chain as a single confirm does: a bare null left it open under the next PC's menu, and the stray sweep reaped it as a leak.
	close_win98_menu()
	var current = BattleManager.current_combatant
	if not current:
		return

	# Store command memory from first action (for next turn)
	if actions.size() > 0 and _scene.command_memory_enabled:
		var first_action = actions[0]
		var mem_action_id: String = first_action.get("id", "")
		var mem_action_data = first_action.get("data", null)

		if mem_action_id.begins_with("attack_"):
			current.last_menu_selection = "attack_menu"
			current.last_attack_selection = mem_action_id
			print("[CMD MEM] %s -> attack_menu / %s (advance)" % [current.combatant_name, mem_action_id])
		elif mem_action_id.begins_with("ability_"):
			current.last_menu_selection = "ability_menu"
			if mem_action_data is Dictionary:
				var ability_id = mem_action_data.get("ability_id", "")
				if mem_action_id.begins_with("ability_menu_"):
					current.last_ability_selection = mem_action_id.substr(0, mem_action_id.find("_enemy_") if "_enemy_" in mem_action_id else mem_action_id.length())
				elif "_enemy_" in mem_action_id or "_ally_" in mem_action_id:
					current.last_ability_selection = "ability_menu_" + ability_id
				## ⛔ NORMALISE, because the validator strips exactly "ability_menu_" and a raw
				## "ability_<id>" survives that strip with the prefix attached, so can_use_ability
				## is asked about "ability_battle_hymn" and the memory is discarded. AoE, [All],
				## self-target and unaffordable rows all take this branch -- they carry no
				## _enemy_/_ally_ suffix, so they never reached the elif that already does this.
				else:
					current.last_ability_selection = ("ability_menu_" + ability_id) if ability_id != "" else mem_action_id
			print("[CMD MEM] %s -> ability_menu / %s (advance)" % [current.combatant_name, current.last_ability_selection])
		elif mem_action_id.begins_with("item_"):
			current.last_menu_selection = "item_menu"
			if mem_action_data is Dictionary:
				var i_id = mem_action_data.get("item_id", "")
				if "_ally_" in mem_action_id or "_enemy_" in mem_action_id:
					current.last_item_selection = "item_menu_" + i_id
				else:
					current.last_item_selection = mem_action_id
			print("[CMD MEM] %s -> item_menu / %s (advance)" % [current.combatant_name, current.last_item_selection])

	# Convert menu actions to battle actions. Rows with no picker (Cleave, Channel, Mega Potion) resolve here the same way a single confirm does.
	# A formation cycle is not an action: applying it here used to drop it, and a queue of only those rows deferred the turn.
	# A formation special is the party's move. One launch, never a personal Advance slot, and never stacked with attacks.
	var alive_enemies := get_alive_enemies()
	var battle_actions: Array[Dictionary] = []
	var formation_cycles := 0
	var solo_group: Dictionary = {}
	var convertible: Array = []
	for action in actions:
		var raw_id := str(action.get("id", ""))
		if raw_id == "cycle_formation":
			formation_cycles += 1
		elif raw_id.begins_with("group_") and action.get("data", null) is Dictionary:
			if solo_group.is_empty():
				solo_group = action
		else:
			convertible.append(action)
	for _i in formation_cycles:
		_cycle_formation_in_place()
	for action in convertible:
		var action_id: String = action.get("id", "")
		var action_data = action.get("data", null)

		# Handle attack actions
		if action_id.begins_with("attack_") and action_data is Dictionary:
			var target_idx = action_data.get("target_idx", -1)
			if target_idx >= 0 and target_idx < _scene.test_enemies.size():
				var target = _scene.test_enemies[target_idx]
				if is_instance_valid(target) and target.is_alive:
					battle_actions.append({"type": "attack", "target": target})
				else:
					_scene.log_message("[color=gray]Target no longer valid, skipping action[/color]")

		# Handle ability actions (enemy, ally, or dead ally targets)
		elif action_id.begins_with("ability_") and action_data is Dictionary:
			var ability_id = action_data.get("ability_id", "")
			var target_idx = action_data.get("target_idx", -1)
			var target_type = action_data.get("target_type", "enemy")

			if target_idx >= 0:
				var target: Combatant = null
				if (target_type == "ally" or target_type == "dead_ally") and target_idx < _scene.party_members.size():
					target = _scene.party_members[target_idx]
				elif target_idx < _scene.test_enemies.size():
					target = _scene.test_enemies[target_idx]

				if is_instance_valid(target):
					battle_actions.append({"type": "ability", "ability_id": ability_id, "targets": [target], "forced": bool(action_data.get("forced", false))})
			elif str(ability_id) != "":
				var resolved: Array = (_scene._targets_for_queued_ability(str(ability_id), current, true) as Array).duplicate() \
						if bool(action_data.get("target_all", false)) else _targets_for_ability_without_picker(str(ability_id), current, alive_enemies)
				if not resolved.is_empty():
					battle_actions.append({"type": "ability", "ability_id": ability_id, "targets": resolved, "forced": bool(action_data.get("forced", false))})

		# Handle item actions (enemy or ally targets)
		elif action_id.begins_with("item_") and action_data is Dictionary:
			var item_id = action_data.get("item_id", "")
			var target_idx = action_data.get("target_idx", -1)
			var target_type = action_data.get("target_type", "ally")

			if target_idx >= 0:
				var target: Combatant = null
				if target_type == "ally" and target_idx < _scene.party_members.size():
					target = _scene.party_members[target_idx]
				elif target_idx < _scene.test_enemies.size():
					target = _scene.test_enemies[target_idx]

				if is_instance_valid(target):
					battle_actions.append({"type": "item", "item_id": item_id, "targets": [target]})
			elif str(item_id) != "":
				var item: Dictionary = ItemSystem.get_item(str(item_id)) if ItemSystem else {}
				var resolved_item: Array = _targets_for_item_without_picker(item, current, alive_enemies).duplicate()
				if not resolved_item.is_empty():
					battle_actions.append({"type": "item", "item_id": item_id, "targets": resolved_item})

	if battle_actions.size() > 0:
		if not solo_group.is_empty():
			_scene.log_message("[color=gray]The party move stays out of this queue — Confirm it on its own.[/color]")
		_log_aside("[color=yellow]%s advances with %d actions![/color]" % [current.combatant_name, battle_actions.size()])
		_scene.show_brave_quip(current, battle_actions.size())
		BattleManager.player_advance(battle_actions)
		_scene._update_ui()
	elif not solo_group.is_empty():
		var group_data: Dictionary = solo_group.get("data", {})
		var group_type := str(group_data.get("group_type", "all_out_attack"))
		var formation_id := str(group_data.get("formation_id", ""))
		_scene.log_message(group_attack_banner(group_type, formation_id))
		BattleManager.player_group_attack(group_type, formation_id)
		_scene._update_ui()
	elif formation_cycles > 0:
		if current:
			call_deferred("_reopen_command_menu", current)
	else:
		# All queued actions failed conversion — end the turn as a defer or selection softlocks (mirrors the autobattle zero-valid fallback)
		_scene.log_message("[color=gray]No valid actions left — %s defers.[/color]" % current.combatant_name)
		BattleManager.player_defer()
		_scene._update_ui()


## The log line a party move opens with, one spelling for every path that launches one (Confirm, and Advance on an empty queue).
static func group_attack_banner(group_type: String, formation_id: String = "") -> String:
	var label := "All-Out Attack"
	match group_type:
		"limit_break": label = "Limit Break"
		"combo_magic": label = "Combo Magic"
		"formation": label = formation_id.replace("_", " ").capitalize()
	var color := "magenta" if group_type == "combo_magic" else ("cyan" if group_type == "formation" else "orange")
	return "[color=%s]★ %s initiated! ★[/color]" % [color, label]


func _reopen_command_menu(current: Combatant) -> void:
	if _scene and _scene.has_method("show_win98_command_menu"):
		_scene.show_win98_command_menu(current)
	else:
		show_win98_command_menu(current)


func _cycle_formation_in_place() -> void:
	if _scene and _scene.has_method("cycle_formation"):
		_scene.cycle_formation()
	var menu = _scene.active_win98_menu if _scene else null
	if menu and is_instance_valid(menu) and menu.has_method("rename_item") and _scene:
		menu.rename_item("cycle_formation", "Formation: %s" % _scene.FORMATION_NAMES[_scene.current_formation])


func _on_win98_turnless_row(item_id: String, _item_data: Variant) -> void:
	if item_id == "cycle_formation":
		_cycle_formation_in_place()
	elif item_id == "battle_speed":
		_scene._toggle_battle_speed()
		var menu = _scene.active_win98_menu
		if menu and is_instance_valid(menu):
			menu.rename_item("battle_speed", _speed_row_label())
	elif item_id == "battle_log":
		_scene._toggle_log_overlay()


func _on_win98_defer_requested() -> void:
	"""Handle L button defer request (no queue)"""
	_clear_aura()
	trace_menu("[MENU-NULL] t=%dms path=defer_requested" % Time.get_ticks_msec())
	var current = BattleManager.current_combatant
	if not current:
		return

	## Tick 174: defer log emit centralized in BattleManager.player_defer.
	# Null the menu ref only when the defer actually consumed the turn. A blocked defer
	# (cannot_defer, from `exposed`) returns false, queues nothing and leaves the turn open —
	# nulling first destroyed the reference for an action that never happened, so every press
	# lost the menu and achieved nothing. Measured: 5 presses, 0 actions queued, 0 turn advance.
	## player_defer() ends the turn synchronously, so the NEXT character's menu can already be stored
	## by the time it returns. Null only the menu that deferred (the msg 2529 identity guard): nulling
	## the new one left it live but unknown, and the watchdog swept it mid-navigation.
	var deferring_menu = _scene.active_win98_menu
	if BattleManager.player_defer() and _scene.active_win98_menu == deferring_menu:
		_scene.active_win98_menu = null
	_scene._update_ui()


func _on_win98_go_back_requested() -> void:
	"""Handle B button request to go back to previous player"""
	_clear_aura()
	if _scene.active_win98_menu and is_instance_valid(_scene.active_win98_menu):
		trace_menu("[MENU-NULL] t=%dms path=go_back_requested" % Time.get_ticks_msec())
		_scene.active_win98_menu.force_close()
		_scene.active_win98_menu = null
	BattleManager.go_back_to_previous_player()

	# Disable autobattle for the player we went back to
	var new_current = BattleManager.current_combatant
	if new_current and new_current in _scene.party_members:
		var char_id = new_current.combatant_name.to_lower().replace(" ", "_")
		if AutobattleSystem.is_autobattle_enabled(char_id):
			AutobattleSystem.set_autobattle_enabled(char_id, false)
			SoundManager.play_ui("autobattle_off")
			_log_aside("[color=gray]%s: Autobattle disabled (manual control)[/color]" % new_current.combatant_name)
			_scene._update_ui()


## HOLD past threshold on the Auto row: opens the editor for the combatant it was held on and
## does NOT run auto (struktured 2026-10-03: "opens that character's rule editor and does NOT
## run auto"). Reuses _open_autobattle_editor_for, the same inline editor hold-A opened before.
func _on_win98_auto_hold_editor_requested(combatant: Variant) -> void:
	if not is_instance_valid(combatant) or not (combatant is Combatant):
		return
	if _scene and is_instance_valid(_scene) and _scene.has_method("_open_autobattle_editor_for"):
		_scene._open_autobattle_editor_for(combatant)


func _show_scan_popup(enemy: Combatant) -> void:
	"""Show a detailed info popup for a scanned enemy"""
	var popup = PanelContainer.new()
	popup.name = "ScanPopup"
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.15, 0.97)
	style.border_color = Color(0.3, 0.7, 1.0)
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_width_left = 2
	style.border_width_right = 2
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	popup.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.add_child(vbox)

	# Name header
	var name_label = Label.new()
	name_label.text = enemy.combatant_name
	name_label.add_theme_font_size_override("font_size", TextScale.scaled(16))
	name_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(name_label)

	var sep = HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sep)

	# Stats
	var stats_text = "HP: %d/%d  ATK: %d  DEF: %d\nMAG: %d  SPD: %d  AP: %+d" % [
		enemy.current_hp, enemy.max_hp, enemy.attack, enemy.defense,
		enemy.magic, enemy.speed, enemy.current_ap]
	var stats_label = Label.new()
	stats_label.text = stats_text
	stats_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	stats_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.9))
	stats_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(stats_label)

	# Weaknesses — visual icon badges
	if enemy.elemental_weaknesses.size() > 0:
		var weak_header = Label.new()
		weak_header.text = "WEAK"
		weak_header.add_theme_font_size_override("font_size", TextScale.scaled(14))
		weak_header.add_theme_color_override("font_color", Color(1.0, 0.5, 0.3))
		weak_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(weak_header)
		var weak_row = HBoxContainer.new()
		weak_row.add_theme_constant_override("separation", 4)
		weak_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for element in enemy.elemental_weaknesses:
			weak_row.add_child(_create_element_badge(element, true))
		vbox.add_child(weak_row)

	# Resistances — visual icon badges
	if enemy.elemental_resistances.size() > 0:
		var resist_header = Label.new()
		resist_header.text = "RESIST"
		resist_header.add_theme_font_size_override("font_size", TextScale.scaled(14))
		resist_header.add_theme_color_override("font_color", Color(0.3, 0.5, 1.0))
		resist_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(resist_header)
		var resist_row = HBoxContainer.new()
		resist_row.add_theme_constant_override("separation", 4)
		resist_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for element in enemy.elemental_resistances:
			resist_row.add_child(_create_element_badge(element, false))
		vbox.add_child(resist_row)

	# Drop table
	var mt = enemy.get_meta("monster_type", "")
	if mt != "" and EncounterSystem and mt in EncounterSystem.monster_database:
		var drops = EncounterSystem.monster_database[mt].get("drop_table", [])
		if drops.size() > 0:
			var drop_names = []
			for drop in drops:
				var item_id = drop.get("item", "")
				var chance = drop.get("chance", 0.0)
				var item_name = ItemNameResolver.resolve(item_id)
				drop_names.append("%s (%d%%)" % [item_name, int(chance * 100)])
			var drop_label = Label.new()
			drop_label.text = "Drops: %s" % ", ".join(drop_names)
			drop_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
			drop_label.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6))
			drop_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(drop_label)
			var drop_px: int = TextScale.scaled(14)
			var drop_w: float = drop_label.get_theme_font("font").get_string_size(drop_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, drop_px).x
			var drop_cap: float = _scene.get_viewport_rect().size.x - 64.0  # screen less the popup's margins
			if drop_w > drop_cap:
				drop_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				drop_label.custom_minimum_size.x = drop_cap

	popup.z_index = 150
	popup.modulate.a = 0.0
	_scene.add_child(popup)
	popup.reset_size()
	popup.position = Vector2(440, 250).min(_scene.get_viewport_rect().size - popup.size).max(Vector2.ZERO)  # its usual spot, pulled back so a grown popup stays on screen

	# Animate: fade in, hold, fade out
	var tween = _scene.create_tween()
	tween.tween_property(popup, "modulate:a", 1.0, 0.2)
	tween.tween_property(popup, "modulate:a", 1.0, 2.0)  # Hold 2 seconds
	tween.tween_property(popup, "modulate:a", 0.0, 0.3)
	tween.tween_callback(popup.queue_free)


func _add_scan_indicators_to_sprite(enemy: Combatant) -> void:
	"""Add small colored element dots below an enemy sprite after scanning"""
	var sprite = _scene._get_combatant_sprite(enemy)
	if not sprite or not is_instance_valid(sprite):
		return
	# Don't add twice
	if sprite.has_node("ScanIndicators"):
		return

	var indicators = HBoxContainer.new()
	indicators.name = "ScanIndicators"
	indicators.add_theme_constant_override("separation", 2)
	indicators.position = Vector2(-25, 58)  # Below name label and HP bar
	indicators.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite.add_child(indicators)

	# Weakness dots (red-bordered)
	for element in enemy.elemental_weaknesses:
		var dot = ColorRect.new()
		var color = ELEMENT_COLORS.get(element, Color(0.7, 0.7, 0.7))
		dot.color = color
		dot.custom_minimum_size = Vector2(6, 6)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		indicators.add_child(dot)

	# Small gap between weaknesses and resistances
	if enemy.elemental_weaknesses.size() > 0 and enemy.elemental_resistances.size() > 0:
		var gap = Control.new()
		gap.custom_minimum_size = Vector2(4, 0)
		indicators.add_child(gap)

	# Resistance dots (darker, with X overlay feel)
	for element in enemy.elemental_resistances:
		var dot = ColorRect.new()
		var color = ELEMENT_COLORS.get(element, Color(0.7, 0.7, 0.7))
		dot.color = color.darkened(0.5)
		dot.custom_minimum_size = Vector2(6, 6)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		indicators.add_child(dot)


## Element colors for scan badges
const ELEMENT_COLORS: Dictionary = {
	"fire": Color(1.0, 0.4, 0.1),
	"ice": Color(0.3, 0.7, 1.0),
	"lightning": Color(1.0, 1.0, 0.3),
	"dark": Color(0.6, 0.2, 0.8),
	"holy": Color(1.0, 0.95, 0.7),
	"physical": Color(0.8, 0.6, 0.4),
	"wind": Color(0.5, 0.9, 0.5),
	"earth": Color(0.7, 0.5, 0.3),
	"water": Color(0.3, 0.5, 0.9),
	"poison": Color(0.5, 0.8, 0.3),
}

const ELEMENT_SYMBOLS: Dictionary = {
	"fire": "🔥", "ice": "❄", "lightning": "⚡", "dark": "🌑",
	"holy": "✦", "physical": "⚔", "wind": "🌀", "earth": "🪨",
	"water": "💧", "poison": "☠",
}


func _create_element_badge(element: String, is_weakness: bool) -> PanelContainer:
	"""Create a colored badge for an element (weakness=red border, resist=blue border)"""
	var panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var color = ELEMENT_COLORS.get(element, Color(0.7, 0.7, 0.7))
	var border = Color(1.0, 0.4, 0.3) if is_weakness else Color(0.3, 0.4, 1.0)

	var badge_style = StyleBoxFlat.new()
	badge_style.bg_color = Color(color.r * 0.3, color.g * 0.3, color.b * 0.3, 0.8)
	badge_style.border_color = border
	badge_style.border_width_top = 1
	badge_style.border_width_bottom = 1
	badge_style.border_width_left = 1
	badge_style.border_width_right = 1
	badge_style.corner_radius_top_left = 3
	badge_style.corner_radius_top_right = 3
	badge_style.corner_radius_bottom_left = 3
	badge_style.corner_radius_bottom_right = 3
	badge_style.content_margin_left = 4
	badge_style.content_margin_right = 4
	badge_style.content_margin_top = 1
	badge_style.content_margin_bottom = 1
	panel.add_theme_stylebox_override("panel", badge_style)

	var symbol = ELEMENT_SYMBOLS.get(element, "?")
	var label = Label.new()
	label.text = "%s %s" % [symbol, element.capitalize()]
	label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)

	return panel


func close_win98_menu() -> void:
	"""Close the active Win98 menu"""
	if _scene.active_win98_menu and is_instance_valid(_scene.active_win98_menu):
		trace_menu("[MENU-NULL] t=%dms path=close_win98_menu" % Time.get_ticks_msec())
		_scene.active_win98_menu.force_close()
		_scene.active_win98_menu = null


## Formation Special detection — checks party job composition for known combos
const FORMATIONS = FormationSpecials.FORMATIONS


func _detect_formation(alive_party: Array[Combatant]) -> Dictionary:
	"""Check if the alive party's jobs match any known formation. Returns the best match."""
	var party_jobs: Array[String] = []
	for m in alive_party:
		var job_id = m.job.get("id", "") if m.job else ""
		if job_id != "" and job_id not in party_jobs:
			party_jobs.append(job_id)

	# Check formations in order (most specific first — FORMATIONS is ordered by min_members desc)
	for formation in FORMATIONS:
		if alive_party.size() < formation["min_members"]:
			continue
		var all_present = true
		for req_job in formation["required_jobs"]:
			if req_job not in party_jobs:
				all_present = false
				break
		if all_present:
			return formation

	return {}


## No event of the fight, so it stays out of the log strip (BattleScene.log_aside).
func _log_aside(message: String) -> void:
	if _scene.has_method("log_aside"):
		_scene.log_aside(message)
	else:
		_scene.log_message(message)
