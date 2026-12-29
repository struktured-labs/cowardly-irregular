extends Node
class_name TutorialHints

## TutorialHints — static catalog of all game tutorial hints.
## Call these from GameLoop, BattleScene, OverworldScene etc. at the right moments.
##
## Usage:
##   TutorialHints.show(parent_node, "movement")

## All available hints
const HINTS = {
	"movement": {
		"title": "Movement",
		"body": "Use {move} to move. The overworld is large — follow signposts and check your Quest Log (Menu → Quest Log) for direction.",
	},
	"autobattle_intro": {
		"title": "Autobattle System",
		"remote_body": "In battle, Auto in the menu plays one turn by that character's rules, and Trust keeps it going. In the field, Menu → Auto Rules is where you write them. Design rules — if HP is low, heal. If enemy is weak to fire, cast fire. Let the system fight for you. Not laziness. Enlightenment.",
		"body": "F5 opens the Autobattle Editor. In battle, hold Auto on a character. Press {menu_pad} on a pad to open the editor if Auto is off, or to stop Auto if it’s on. In the field, choose Menu → Auto Rules. Design rules — if HP is low, heal. If enemy is weak to fire, cast fire. Let the system fight for you. Not laziness. Enlightenment.",
	},
	"autobattle_toggle": {
		"title": "Toggle Autobattle",
		"remote_body": "In the field menu, the Auto row turns autobattle ON or OFF for the whole party. When active, your rules execute automatically each turn. Back stops it in a fight.",
		"body": "Press {auto} to toggle autobattle ON/OFF for all party members — or F6 anywhere. When active, your rules execute automatically each turn.",
	},
	"save_crystal": {
		"title": "Save Crystal",
		"body": "Approach a glowing crystal and press {confirm} to save your progress. Save often — the game has real consequences.",
	},
	"advance_defer": {
		"title": "Advance & Defer",
		"remote_body": "Choose Advance in the menu to queue up to 4 actions in one turn (each costs AP), or 5 at a full bank (+4 AP), then Send them. Choose Defer to skip your turn and take HALF damage that round. You gain +1 AP every turn either way; Defer banks it, because you spend none.",
		"touch_body": "Advance queues up to 4 actions in one turn (each costs AP), or 5 at a full bank (+4 AP). OK sends them off. Defer skips your turn and HALVES the damage you take that round. You gain +1 AP every turn either way; Defer banks it, because you spend none.",
		"body": "Press {advance} to Advance — queue up to 4 actions in one turn (costs AP), or 5 at a full bank (+4 AP). Press {confirm} to commit the queue. Press {defer} to Defer — skip your turn and take HALF damage that round. You gain +1 AP every turn either way; Defer banks it, because you spend none.",
	},
	"group_attacks": {
		"title": "Group Attacks",
		"body": "When all party members have AP, you can pool it for devastating group attacks: All-Out Attack, Combo Magic, or Formation Specials. Powerful but leaves everyone exposed next turn.",
	},
	"first_battle": {
		"title": "Battle Controls",
		"remote_body": "Move with the D-pad. {confirm} confirms, {cancel} cancels. Choose Advance to queue several actions in one turn, then Send them. Choose Defer to skip the turn and halve the damage you take.",
		"touch_body": "Tap a row, or tap a fighter to aim at it. OK confirms, Back cancels. Advance queues several actions in one turn. Defer skips the turn and halves the damage you take.",
		"body": "Navigate menus with {move}. Confirm with {confirm}. Cancel with {cancel}. Use {advance} to queue multiple actions (Advance mode). Use {defer} to Defer — skip your turn and halve the damage you take.",
	},
	"first_boss": {
		"title": "Boss Fight",
		"body": "Bosses have multiple phases. Watch for pattern changes and adapt your strategy. Masterites each have a unique fighting style — learn it.",
	},
	"on_the_beat": {
		"title": "On the Beat",
		"body": "That wasn't luck. Confirm an attack right on the music's beat and it is likelier to crit. The first beat of a bar, the Downbeat, pays the most, in songs that make it plain. Only physical attacks you choose by hand count, not spells and not Auto. A script can keep perfect time. It just can't feel it.",
	},
	"late_speakers": {
		"title": "Late Speakers",
		"body": "People are late in different ways. You are late by the same bit every time. That is usually the TV or a wireless speaker playing sound late, not you. Settings → Sound Delay: try {sound_delay}.",
	},
	"quest_log": {
		"title": "Quest Log",
		"body": "Lost? Open the menu ({field_menu}) and check Quest Log for your current objective. The minimap also shows a pulsing gold dot at your destination.",
	},
	"autogrind": {
		"title": "Autogrind",
		"body": "Open the Autogrind panel to let the game fight battles automatically. Set interrupt rules to stop when HP is low. The longer you go without stopping, the more it pays, and the worse it can end. The system rewards patience... and punishes perfection.",
	},
	"world_transition": {
		"title": "New World",
		"body": "Each world transforms your party — new costumes, new abilities, same skills underneath. The Masterites here follow the same four archetypes: Warden, Arbiter, Tempo, Curator.",
	},
	"first_formation": {
		"title": "Party Formations",
		"remote_body": "Change formation on the command menu's Formation row. Front Line: more ATK. Back Row: more DEF. Diamond: a Guardian or Fighter takes 1 in 3 blows meant for others. Spread: party-wide blows 15% less, single blows 10% more. Formation Specials come from who is in the party, not where they stand.",
		"body": "Change formation on the command menu's Formation row, or press F. Front Line: more ATK. Back Row: more DEF. Diamond: a Guardian or Fighter takes 1 in 3 blows meant for others. Spread: party-wide blows 15% less, single blows 10% more. Formation Specials come from who is in the party, not where they stand.",
	},
	"ludicrous_speed": {
		"title": "Ludicrous Speed",
		"body": "Battles now resolve instantly via pure math — no animations, no rendering. Your autobattle scripts and formation specials still execute faithfully. Watch the dashboard for throughput stats.",
	},
	"autogrind_menu": {
		"title": "Autogrind Setup",
		"body": "Rules run top to bottom, first match wins: IF party HP drops below 30% THEN use potions. IF the cleric dies THEN stop grinding. {confirm} edits the highlighted cell. Presets, permadeath and file sharing all live under {options}. The strip along the bottom always shows the live buttons for your controller.",
	},
	"autogrind_presets": {
		"title": "Quick Presets",
		"body": "Casual: safe, stops on death. Standard: balanced with auto-advance. Hardcore: ludicrous speed, minimal stops. Each rewrites your rules and toggles in a single pick — open {options} and choose Presets.",
	},
	"autogrind_export": {
		"title": "Script Sharing",
		"body": "Your autobattle scripts and autogrind rules are saved to script_exports/. Share the JSON with other players or back it up. Import and export both live under {options}, in Files.",
	},
	"autogrind_resume": {
		"title": "Resume Session",
		"body": "Your grind progress was saved automatically. Choose Resume on the console to continue where you left off — all battles, EXP and items are preserved.",
	},
	"spotlight_unlock": {
		"title": "Spotlight Unlocked",
		"body": "This party member just stepped out from autopilot — you now have direct control of their turn. Locked members still follow their autobattle rules until their spotlight scene plays.",
		"min_dismiss": 2.0,  # Load-bearing unlock — playtest 2026-07-15 msg 2555, mid-battle button-mashers were skipping it
	},
	"spotlight_locked_intro": {
		"title": "Why the auto-turns?",
		"body": "Only the Fighter starts with manual control. Cleric, Mage, Rogue, and Bard follow their autobattle rules until you unlock them by winning their Spotlight Duel — a 1v1 miniboss built around the one thing THAT character does better than anyone else. Look for their scene in the villages and the cave.",
	},

	# Spotlight-duel tiered death hints. Convention: tier 1 = the DOOR (what to
	# notice), tier 2 = the RULE (what wins), tier 3 = the RECIPE (exact loop).
	# cowir-battle wires the loss-counter → show hook by tier.

	"spotlight_hint_fighter_1": {
		"title": "The Skeleton Knight — I",
		"body": "Not every strike deserves an answer. Watch how it moves before you commit.",
	},
	"spotlight_hint_fighter_2": {
		"title": "The Skeleton Knight — II",
		"body": "It winds up before the heavy blow, and says so. Defer on your next turn and the blow lands at half. It holds its other blows while you guard, but not forever.",
	},
	"spotlight_hint_fighter_3": {
		"title": "The Skeleton Knight — III",
		"body": "Two plain turns, a wind-up, the heavy blow. Then it begins again. Defer through the blow and keep your AP. After it, if Iron Guard is down, Advance: hardest strike first, for a hit can bring the guard back. Rhythm beats reflex.",
	},

	"spotlight_hint_cleric_1": {
		"title": "The Grinding Wound — I",
		"body": "Swing, and it barely notices: it has more ache in it than you have turns. It isn't asking you to hit it.",
	},
	"spotlight_hint_cleric_2": {
		"title": "The Grinding Wound — II",
		"body": "You aren't fighting it — you're outlasting it. Still be standing when round eight begins. Attacks waste the turn you could have healed.",
	},
	"spotlight_hint_cleric_3": {
		"title": "The Grinding Wound — III",
		"body": "Praesidium early; it holds three turns. Sanatio when you are down to half. Pray for yourself, and some MP comes back. Whole again? Defer: half damage. Faith isn't loud — it's on time.",
	},

	"spotlight_hint_rogue_1": {
		"title": "The Lockward — I",
		"body": "The vault is what he shows you. The key is what he hides.",
	},
	"spotlight_hint_rogue_2": {
		"title": "The Lockward — II",
		"body": "The fight isn't the fight. Fingers first — take what he thinks he's guarding. Then the vault opens on its own.",
	},
	"spotlight_hint_rogue_3": {
		"title": "The Lockward — III",
		"body": "Steal on turn one: the first try never misses. Without the key his plate cracks, and every Backstab widens it. If he answers with a Counter Stance, he hits harder for a while; Defer takes half of that. He kept every rule but the one you wrote.",
	},

	"spotlight_hint_mage_1": {
		"title": "The Prismatic Construct — I",
		"body": "It changes color for a reason. Watch first, cast second.",
	},
	"spotlight_hint_mage_2": {
		"title": "The Prismatic Construct — II",
		"body": "Fire when it burns. Ice when it frosts. Thunder when it sparks. The wrong element still lands, but the right one hits half again as hard.",
	},
	"spotlight_hint_mage_3": {
		"title": "The Prismatic Construct — III",
		"body": "Read the color. Cast to match. Save MP for the cycle you can't skip. The color is a sentence — finish it with the matching element.",
	},

	"spotlight_hint_bard_1": {
		"title": "The Sneering Courtier — I",
		"body": "Not every fight is a fight. Listen for what he's actually saying.",
	},
	"spotlight_hint_bard_2": {
		"title": "The Sneering Courtier — II",
		"body": "HP doesn't win this. Swayed does. Sing at him until the count is full. Battle Hymn is for your own side; it sways nobody.",
	},
	"spotlight_hint_bard_3": {
		"title": "The Sneering Courtier — III",
		"body": "Lullaby stacks Swayed, asleep or not. So does Discord, once you know it. A Riff is only a slap. Ignore the HP; watch the count. Three songs fill it — not one earlier, not one late.",
	},
}


## Hints deferred behind an on-screen one — first_battle and first_boss fire in the SAME
## frame on a first-ever boss fight and used to render two panels stacked.
static var _pending: Array[Dictionary] = []
## The scene that has the stage: a CutsceneDirector, asked each time (holds_tips), so a freed or finished one holds nothing.
static var _stage_holder: Object = null
static var _on_screen: Dictionary = {}


static func stage_is_held() -> bool:
	return is_instance_valid(_stage_holder) and bool(_stage_holder.holds_tips())


## A scene starts: an open tip steps aside unspent and waits with the others until give_back.
static func hold_for(director: Object) -> void:
	_stage_holder = director
	var hint = _on_screen.get("hint")
	if stage_is_held() and is_instance_valid(hint) and hint._active:
		_pending.push_front({"parent": _on_screen["parent"], "hint_id": _on_screen["hint_id"], "key": _on_screen["key"]})
		hint.step_aside()


static func give_back() -> void:
	_drain()


static func show(parent: Node, hint_id: String, dedupe_key: String = "") -> void:
	"""Show a tutorial hint by ID, if it hasn't been shown before."""
	if not HINTS.has(hint_id):
		push_warning("TutorialHints: Unknown hint '%s'" % hint_id)
		return
	## A parent outside the tree never runs the hint's _ready, so its labels are never built and show_hint aborts on Nil,
	## AFTER marking the hint seen: lost for good. Refuse first, so the next trigger with a live parent still shows it.
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	# dedupe_key: shared catalog entry, once-ness per key (spotlight_unlock fired only for the FIRST duel win ever — later duel victories silently swallowed, struktured cap 2026-07-16)
	var key: String = dedupe_key if dedupe_key != "" else hint_id

	# Guard BEFORE instancing/add_child — prior code leaked a node every call
	# for an already-seen hint (TutorialHint.show_hint short-circuited but the
	# CanvasLayer had already been parented and nothing freed it).
	if TutorialHint._shown_hints.get(key, false) and TutorialHint.save_still_says_shown(key):
		return
	var ml := Engine.get_main_loop()
	if ml and ml is SceneTree:
		var gs := (ml as SceneTree).root.get_node_or_null("GameState")
		if gs and gs.game_constants.get("tutorial_" + key, false):
			return

	## show_hint marks a hint seen BEFORE it draws, so one dropped for arriving second is lost
	## forever — queue it and let the on-screen panel's dismissal replay it.
	if TutorialHint.is_any_active() or stage_is_held():
		for q in _pending:
			if str(q.get("key", "")) == key:
				return
		_pending.append({"parent": parent, "hint_id": hint_id, "key": key})
		return

	_present(parent, hint_id, key)


## Substitutes control tokens with BOTH the glyph printed on the attached pad and the keyboard
## key, so one string serves a pad player and a keyboard player at once. Hints used to hardcode
## "press A", which names the wrong button on any pad whose east face is not A — and never
## mentioned a key at all, leaving keyboard players with nothing.
##
## ⛔ 2026-09-16, THIRD pass over this file: {confirm}, {cancel} and {menu} were derived and
## {defer}/{advance}/{options} were still frozen NINTENDO names, plus one body printing the literal
## "Select". Measured per family:
##   battle_defer   LB (xbox) · L (nintendo) · L1 (playstation)      the hint said "L shoulder"
##   battle_advance RB · R · R1                                      the hint said "R shoulder"
##   toggle_auto    Back · Minus · Share                             the hint said "Select" — a name
##                                                                   NO family prints
## The existing guard scans rendered tokens for FACE glyphs, and a shoulder name is not a face
## glyph, which is how two sweeps of this file passed over these three.
static func resolve_tokens(text: String) -> String:
	var ml := Engine.get_main_loop()
	var ipm = null
	if ml and ml is SceneTree:
		ipm = (ml as SceneTree).root.get_node_or_null("/root/InputProfileManager")
	var out := text
	if Win98Menu.remote_only():
		out = out.replace("{advance}", Win98Menu.REMOTE_ADVANCE).replace("{defer}", "Defer in the menu").replace("{move}", "the D-pad")
		out = out.replace("{options}", "OPTIONS (Left from the first column)").replace("{auto}", "Auto in the menu")
	out = out.replace("{confirm}", _control_name(ipm, "ui_accept", "X"))
	out = out.replace("{cancel}", _control_name(ipm, "ui_cancel", "Z"))
	out = out.replace("{move}", "the thumbstick" if RealPads.touch_only() else "D-pad, left stick or the arrow keys")
	out = out.replace("{menu}", _control_name(ipm, "ui_menu", "Enter"))
	## A PAD's menu button even with no pad attached: "{menu}" fell back to Enter, so the tip said "on a pad, Enter".
	var start_name: String = ipm.button_name_for_index(JOY_BUTTON_START) if ipm != null and ipm.has_method("button_name_for_index") else ""
	out = out.replace("{menu_pad}", start_name if start_name != "" else "Start")
	if RealPads.touch_only():
		out = out.replace("the menu ({field_menu})", "the {field_menu}")
	out = out.replace("{field_menu}", _field_menu_name(ipm))
	out = out.replace("{defer}", _control_name(ipm, "battle_defer", "Q"))
	out = out.replace("{advance}", _control_name(ipm, "battle_advance", "W"))
	out = out.replace("{auto}", _control_name(ipm, "battle_toggle_auto", "Tab"))
	out = out.replace("{options}", _options_name(ipm))
	out = out.replace("{sound_delay}", "%d ms" % (MusicRhythm.suggested_delay_ms if MusicRhythm.suggested_delay_ms > 0 else 100))
	return out


## The autogrind console opens its options ring on EITHER shoulder or the O key, and it reads the raw
## JOY_BUTTON_*_SHOULDER indices rather than an action — so these names come from
## button_name_for_index, the same helper the console's own footer uses. Empty of pad names when no
## pad is attached, exactly like _control_name.
## ⛔ TWO RULES COLLIDE HERE and the no-pad wording is where they meet:
##   test_tutorial_hint_control_truth_regression — the ring is the pad's ONLY route to 13 verbs, so
##     the token must NAME the pad route. That guard exists for struktured's own 2026-09-06 report
##     ("I dont know how to enable ludicrous or permadeath with controller").
##   test_a_hint_names_a_button_you_have_regression — a player with NO pad must never be shown a
##     family glyph, because glyph_for_action answers from the xbox table on an empty device.
## Both are satisfied by naming the route GENERICALLY when no pad is attached: "shoulder" is the
## English word for the control, not a name one family prints. With a pad it names that pad's own
## buttons. My first version returned the key alone and broke the first guard — caught by folding
## my branches together and sweeping on a `hint` PATTERN rather than the files I picked by hand.
static func _options_name(ipm) -> String:
	var generic := "either shoulder or the O key"
	if ipm == null or RealPads.none():
		return generic
	if not ipm.has_method("button_name_for_index"):
		return generic
	var l: String = str(ipm.button_name_for_index(JOY_BUTTON_LEFT_SHOULDER))
	var r: String = str(ipm.button_name_for_index(JOY_BUTTON_RIGHT_SHOULDER))
	if l == "" or r == "":
		return generic
	return "%s/%s" % [l, r] if RealPads.touch_only() else "%s/%s or the O key" % [l, r]


## The OVERWORLD menu (Quest Log, Party, Items) — not {menu}, which is ui_menu and opens SETTINGS
## in the field. The quest-log hint used {menu} and sent a lost player to a menu with no Quest Log.
## The opener reads a raw index, so it is named by index like {options}; `device_name` is the same
## test seam hint_for_action has.
static func _field_menu_name(ipm, device_name: String = "") -> String:
	## From the BINDING since 2026-10-12, so a rebind moves this hint with it. The consts are only
	## the defaults the action ships with.
	if ipm == null or not ipm.has_method("face_glyph_for_index"):
		return OS.get_keycode_string(FieldMenuKey.TOGGLE_KEY)
	var key: String = ipm.first_key_label(FieldMenuKey.FIELD_MENU_ACTION,
		OS.get_keycode_string(FieldMenuKey.TOGGLE_KEY))
	if device_name == "" and RealPads.none():
		return key
	var bound: Array = ipm.get_current_button_indices(FieldMenuKey.FIELD_MENU_ACTION)
	var idx: int = int(bound[0]) if not bound.is_empty() else FieldMenuKey.TOGGLE_PAD_BUTTON
	var pad: String = str(ipm.face_glyph_for_index(idx, device_name))
	if device_name == "" and RealPads.touch_only():
		return str(RealPads.touch_words.get(idx, pad))
	return "%s / %s" % [pad, key] if pad != "" and pad != "?" else key


## Pad button beside the key when a pad is attached, the key ALONE when none is.
## ⛔ The old form asked `has_method("glyph_for_action")` — an AUTOLOAD check, never a PAD check —
## and that helper answers from the xbox table on an empty device name, so a keyboard player with
## no pad was shown "Ⓑ / Z": a glyph for hardware they do not have, in a family they may not own.
static func _control_name(ipm, action: String, fallback_key: String) -> String:
	if ipm == null:
		return fallback_key
	var key := fallback_key
	if ipm.has_method("get_action_key_label"):
		var label: String = ipm.get_action_key_label(action)
		if label != "" and label != "—":
			key = label.split(" / ")[0]
	if RealPads.none():
		return key
	var glyph: String = ipm.hint_for_action(action)
	if glyph != "" and RealPads.touch_only():
		return glyph
	return "%s / %s" % [glyph, key] if glyph != "" and glyph != key else key


## Where a button's name is the verb, "Press Advance to Advance" stutters, so a phone may have its own wording (cowir-story).
static func words_of(raw_body: String, touch_body: String = "", remote_body: String = "") -> String:
	if remote_body != "" and KeyLabel.remote_only():
		return resolve_tokens(remote_body)
	return touch_body if touch_body != "" and RealPads.touch_only() else resolve_tokens(raw_body)


static func _present(parent: Node, hint_id: String, key: String) -> void:
	var hint_data = HINTS[hint_id]
	var hint = TutorialHint.new()
	parent.add_child(hint)
	_on_screen = {"hint": hint, "parent": parent, "hint_id": hint_id, "key": key}
	hint.show_hint(key, hint_data["title"], words_of(str(hint_data["body"]), str(hint_data.get("touch_body", "")), str(hint_data.get("remote_body", ""))), float(hint_data.get("min_dismiss", 0.0)))
	if is_instance_valid(hint) and not hint.is_queued_for_deletion():
		hint.follow_pad(str(hint_data["body"]), str(hint_data.get("touch_body", "")), str(hint_data.get("remote_body", "")))
	# Auto-cleanup after dismissal
	hint.hint_dismissed.connect(func(_id): hint.queue_free())
	## Drain on BOTH paths: _exit_tree releases the active gate without emitting
	## hint_dismissed, so a signal-only drain stalls when a battle ends mid-hint.
	hint.hint_dismissed.connect(func(_id): _drain())
	hint.tree_exited.connect(func(): _drain())


## Replay the oldest queued hint whose parent is still live; silently drop the rest.
static func _drain() -> void:
	if TutorialHint.is_any_active() or stage_is_held():
		return
	while not _pending.is_empty():
		var q: Dictionary = _pending.pop_front()
		var parent = q.get("parent")
		if not is_instance_valid(parent) or not parent.is_inside_tree() or parent.is_queued_for_deletion():
			continue
		var key: String = str(q.get("key", ""))
		if TutorialHint._shown_hints.get(key, false) and TutorialHint.save_still_says_shown(key):
			continue
		var ml := Engine.get_main_loop()
		var gs := (ml as SceneTree).root.get_node_or_null("GameState") if ml is SceneTree else null
		if gs and bool(gs.game_constants.get("tutorial_" + key, false)):
			continue
		_present(parent, str(q.get("hint_id", "")), key)
		return
