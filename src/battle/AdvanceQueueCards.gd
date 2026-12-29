extends Control
class_name AdvanceQueueCards

## The Advance queue, shown (struktured 2026-10-03: "the queued up actions when you advance ABSOLUTELY
## must be shown somewhere ... cascading cards"). One card per queued action, trailing the live command
## menu up and to the right into open battlefield, oldest nearest the menu. Until now the queue surfaced
## only as a count in the hint bar. Reads the menu's queue; never writes it.

const CARD_W := 210.0
const CARD_H := 30.0
## Each newer card steps this far up-right of the last, so the stack reads as a cascade, not a list.
const STEP := Vector2(22.0, -24.0)
const BADGES := ["①", "②", "③", "④", "⑤"]

const TEXT_PX := 14
const PANEL_GAP := 8.0  # between a card and the screen edge or the party panel

## Where the field ends: the party panel's left edge, or the screen's.
var _right: float = INF
var _cards: Array[PanelContainer] = []
var _keys: Array[String] = []
## A fired step's text, kept after _take vacates its slot. `card_text` is how a caller
## observes that a step named who it ACTUALLY hit (including a retarget), and that read
## happens AFTER the step fires -- so vacating the slot made the answer "" and red
## test_a_step_names_who_it_actually_hit_including_a_retarget. The card still leaves
## `_cards`; only its text outlives it.
var _taken_text: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 99  # under the live menu (100), over the battlefield


## A queued entry as the player should read it: what, and at whom.
static func describe(data, scene, label: String = "") -> Dictionary:
	var d: Dictionary = data if data is Dictionary else {}
	## The row's own words, never a "?": a card the player cannot read is worse than a plain one.
	var out := {"name": label if label != "" else "Action", "target": "", "icon": null}
	if d.has("ability_id"):
		var aid := str(d["ability_id"])
		out["name"] = AbilityIcons.name_of(aid)
		out["icon"] = AbilityIcons.tinted(aid)
	elif d.has("item_id"):
		var iid := str(d["item_id"])
		out["name"] = str(ItemSystem.get_item(iid).get("name", iid.capitalize())) if ItemSystem else iid.capitalize()
		out["icon"] = ItemIcons.tinted(iid)
	elif str(d.get("action", "")) == "attack":
		out["name"] = "Attack"
	elif d.has("group_type"):
		out["name"] = str(d.get("formation_id", d["group_type"])).capitalize().replace("_", " ")
	out["target"] = _target_name(d, scene)
	return out


static func _target_name(d: Dictionary, scene) -> String:
	if bool(d.get("target_all", false)):
		return "All enemies" if str(d.get("target_type", "enemy")) == "enemy" else "All allies"
	if not d.has("target_idx") or scene == null:
		return ""
	var idx := int(d["target_idx"])
	var pool: Array = []
	match str(d.get("target_type", "enemy")):
		"ally", "dead_ally":
			pool = scene.party_members if "party_members" in scene else []
		_:
			pool = scene.test_enemies if "test_enemies" in scene else []
	if idx < 0 or idx >= pool.size() or not is_instance_valid(pool[idx]):
		return ""
	return str(pool[idx].combatant_name)


## Rebuild from the queue: keep the cards that still match, pop the ones undone, add the new ones.
func show_queue(entries: Array, anchor: Rect2, scene, animate: bool) -> void:
	_right = _field_right(scene)
	var keys: Array[String] = []
	for e in entries:
		keys.append(str(e.get("id", "")) + "|" + str(e.get("data", {})))
	var keep := 0
	while keep < mini(keys.size(), _keys.size()) and keys[keep] == _keys[keep] and is_instance_valid(_cards[keep]):
		keep += 1
	while _cards.size() > keep:
		_pop(_cards.pop_back(), animate)
		_keys.pop_back()
	for i in range(keep, entries.size()):
		var card := _make_card(i, describe(entries[i].get("data", {}), scene, str(entries[i].get("label", ""))))
		add_child(card)
		_fit(card)
		_cards.append(card)
		_keys.append(keys[i])
		_place(card, i, anchor, animate)
	for i in range(keep):
		if is_instance_valid(_cards[i]):
			_cards[i].position = _slot(i, anchor, _cards[i].custom_minimum_size.x)
	_fold_away(anchor, scene)


## At a large Text Size a full queue reaches down over the hint bar: then only the newest cards show, the first of them saying how many came before ("+2").
func _fold_away(anchor: Rect2, scene) -> void:
	var floor_y: float = scene.menu_floor_y() if is_instance_valid(scene) and scene.has_method("menu_floor_y") else get_viewport_rect().size.y
	var up: bool = _slot(1, anchor).y < _slot(0, anchor).y
	var hidden := 0
	if not up:
		while hidden < _cards.size() - 2 and _slot(_cards.size() - 1 - hidden, anchor).y + CARD_H * _grow() > floor_y:
			hidden += 1
	for i in _cards.size():
		var card: PanelContainer = _cards[i]
		if not is_instance_valid(card):
			continue
		card.visible = i >= hidden
		var badge: Label = card.find_child("Badge", true, false)
		var own: String = BADGES[mini(i, BADGES.size() - 1)]
		var says: String = "+%d  %s" % [hidden, own] if hidden > 0 and i == hidden else own
		if badge.text != says:
			badge.text = says
			_fit(card)
		if i >= hidden and (hidden > 0 or card.has_meta("folded")):
			card.set_meta("folded", hidden > 0)
			if card.has_meta("place_tween") and card.get_meta("place_tween") is Tween:
				(card.get_meta("place_tween") as Tween).kill()  # it aims at the slot of an unfolded queue
			card.position = _slot(i - hidden, anchor, card.custom_minimum_size.x)
			card.modulate.a = 1.0


## How much larger than authored the card text is drawn; the card, its icon and the step between cards grow with it.
static func _grow() -> float:
	return maxf(1.0, float(TextScale.scaled(TEXT_PX)) / TEXT_PX)


func _field_right(scene) -> float:
	var panel: Control = scene.get_node_or_null("UI/PartyStatusPanel") as Control if is_instance_valid(scene) else null
	return panel.get_global_rect().position.x if panel != null and panel.is_visible_in_tree() else get_viewport_rect().size.x


## A card is as wide as its words need: never under the authored width, never wider than the field.
func _fit(card: PanelContainer) -> void:
	var text: Label = card.find_child("Text", true, false)
	card.custom_minimum_size = Vector2(0.0, CARD_H * _grow())
	var words: float = text.get_theme_font("font").get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, text.get_theme_font_size("font_size")).x
	var need: float = ceilf(card.get_combined_minimum_size().x + words) + 2.0
	card.custom_minimum_size.x = clampf(need, CARD_W, maxf(CARD_W, _right - PANEL_GAP * 2.0))
	card.size = card.custom_minimum_size


## The words changed under a placed card: refit it, holding the edge that faces its hero.
func _refit(card: PanelContainer) -> void:
	var edge: float = card.position.x + card.size.x
	_fit(card)
	card.position.x = maxf(PANEL_GAP, edge - card.size.x)


func clear(animate: bool = false) -> void:
	show_queue([], Rect2(), null, animate)


func card_count() -> int:
	return _cards.size()


func card_text(i: int) -> String:
	if i < 0 or i >= _cards.size() or not is_instance_valid(_cards[i]):
		return str(_taken_text.get(i, ""))
	var l: Label = _cards[i].find_child("Text", true, false)
	return l.text if l else ""


## Up-right from the menu's top-right corner when a full queue fits above it; a menu near the top
## of the screen (the lead PC's) mirrors the cascade down-right from its bottom-right corner instead,
## so cards never pile into the round header on the clamp.
const TOP_LIMIT := 64.0


func _slot(i: int, anchor: Rect2, width: float = CARD_W) -> Vector2:
	var vp := get_viewport_rect().size
	var h := CARD_H * _grow()
	var step := STEP * _grow()
	var need := h + 6.0 + absf(step.y) * float(BADGES.size() - 1)
	var up := anchor.position.y - need >= TOP_LIMIT
	var p: Vector2
	if up:
		p = Vector2(anchor.end.x - CARD_W * 0.5, anchor.position.y - h - 6.0) + step * float(i)
	else:
		p = Vector2(anchor.end.x - CARD_W * 0.5, anchor.end.y + 6.0) + Vector2(step.x, -step.y) * float(i)
	p.x = maxf(PANEL_GAP, minf(p.x, minf(_right, vp.x) - width - PANEL_GAP))
	p.y = clampf(p.y, TOP_LIMIT, vp.y - h - PANEL_GAP)
	return p


func _place(card: Control, i: int, anchor: Rect2, animate: bool) -> void:
	var rest := _slot(i, anchor, card.custom_minimum_size.x)
	if not animate:
		card.position = rest
		return
	## Out of the menu's corner to its slot, so each Advance visibly LEAVES a card behind.
	card.position = Vector2(rest.x, anchor.position.y if rest.y < anchor.position.y else anchor.end.y - card.custom_minimum_size.y)
	card.modulate.a = 0.0
	var t: Tween = card.create_tween()
	card.set_meta("place_tween", t)
	t.set_parallel(true)
	t.tween_property(card, "position", rest, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(card, "modulate:a", 1.0, 0.10)


## Hand a card out and VACATE its slot, so `_cards` never holds one whose free is pending.
## ⛔ THE DEFECT THIS FIXES, from struktured's 2026-10-12 session: 20 freed-instance aborts, 15 in
## `_peel` and 5 in `_pop`. `_peel` schedules `queue_free` through a tween 0.43 s out (0.25 interval
## + 0.18 fade) and LEFT the card in `_cards`; `run_end` then iterated every slot and peeled the
## already-freed ones. 9 of the 20 came from that loop alone.
## The slot becomes null rather than being removed: `_run_index` indexes `_cards`, so erasing would
## shift every later entry out from under it. A freed reference is already null-ish and every other
## consumer here already gates on `is_instance_valid`, so a null slot is the state they all handle.
func _take(i: int) -> PanelContainer:
	if i < 0 or i >= _cards.size():
		return null
	var card: PanelContainer = _cards[i] if is_instance_valid(_cards[i]) else null
	if card != null:
		var l: Label = card.find_child("Text", true, false)
		if l:
			_taken_text[i] = l.text
	_cards[i] = null
	return card


func _pop(card, animate: bool) -> void:  # untyped: a freed card must reach the validity check
	if not is_instance_valid(card):
		return
	if not animate:
		card.queue_free()
		return
	var t: Tween = card.create_tween()
	t.set_parallel(true)
	t.tween_property(card, "position:y", card.position.y - 14.0, 0.12)
	t.tween_property(card, "modulate:a", 0.0, 0.12)
	t.chain().tween_callback(card.queue_free)


func _make_card(i: int, info: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(CARD_W, CARD_H) * _grow()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.15, 0.62)
	style.border_color = Color(0.85, 0.7, 0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 6
	style.content_margin_right = 6
	card.add_theme_stylebox_override("panel", style)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(h)
	var badge := Label.new()
	badge.name = "Badge"
	badge.text = BADGES[mini(i, BADGES.size() - 1)]
	_style_label(badge, Color(1.0, 0.85, 0.3))
	h.add_child(badge)
	if info.get("icon") is Texture2D:
		var icon := TextureRect.new()
		icon.texture = info["icon"]
		icon.custom_minimum_size = Vector2(18, 18) * _grow()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(icon)
	var text := Label.new()
	text.name = "Text"
	var target := str(info.get("target", ""))
	text.text = str(info.get("name", "Action")) + ("  → " + target if target != "" else "")
	text.clip_text = true
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_label(text, Color.WHITE)
	h.add_child(text)
	return card


static func _style_label(l: Label, color: Color) -> void:
	l.add_theme_font_size_override("font_size", TextScale.scaled(TEXT_PX))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE


## -- Execution: the same cards while an Advance RUNS ------------------------------------------------
## Beside the acting PC, facing the battlefield: the current action lit, each done one peeling away with
## the target it ACTUALLY hit (a retarget shows), and any that never fired marked "held". Fed by
## BattleManager's action_executing (type advance) and the per-step action_executed, so a menu Advance
## and an autobattle plan show alike.

var _run_index := -1
var _run_planned: Array[String] = []
## The action dicts the run was built from: BattleManager emits these SAME dicts per step, so a step is
## matched by identity, not by count. A held step (a heal/Raise nobody needs) emits nothing.
var _run_actions: Array = []


## A BattleManager action ({type, ability_id/item_id, target/targets}) as a card reads it.
static func describe_action(action: Dictionary) -> Dictionary:
	var out := {"name": "Action", "target": "", "icon": null}
	var aid := str(action.get("ability_id", ""))
	var iid := str(action.get("item_id", ""))
	if aid != "":
		out["name"] = AbilityIcons.name_of(aid)
		out["icon"] = AbilityIcons.tinted(aid)
	elif iid != "":
		out["name"] = str(ItemSystem.get_item(iid).get("name", iid.capitalize())) if ItemSystem else iid.capitalize()
		out["icon"] = ItemIcons.tinted(iid)
	elif str(action.get("type", "")) == "attack":
		out["name"] = "Attack"
	else:
		out["name"] = str(action.get("type", "Action")).capitalize()
	out["target"] = names_of(_action_targets(action))
	return out


static func _action_targets(action: Dictionary) -> Array:
	var ts: Array = []
	if action.get("target") != null:
		ts.append(action.get("target"))
	for t in action.get("targets", []):
		if not ts.has(t):
			ts.append(t)
	return ts


static func names_of(targets: Array) -> String:
	var names: PackedStringArray = []
	for t in targets:
		if is_instance_valid(t) and "combatant_name" in t:
			names.append(str(t.combatant_name))
	if names.size() > 2:
		return "%d targets" % names.size()
	return ", ".join(names)


func run_begin(actions: Array, beside: Rect2, animate: bool) -> void:
	clear(false)
	_taken_text.clear()
	_run_planned.clear()
	_run_actions = actions.duplicate()
	_right = _field_right(get_parent())
	var vp := get_viewport_rect().size
	var h := CARD_H * _grow()
	var top := maxf(TOP_LIMIT, minf(beside.position.y, vp.y - PANEL_GAP - actions.size() * (h + 4.0)))
	for i in actions.size():
		var info := describe_action(actions[i])
		_run_planned.append(str(info["target"]))
		var card := _make_card(i, info)
		add_child(card)
		_fit(card)
		_cards.append(card)
		_keys.append("run%d" % i)
		var w: float = card.custom_minimum_size.x
		var p := Vector2(beside.position.x - w - 12.0 - 10.0 * i, top + i * (h + 4.0))
		p.x = maxf(PANEL_GAP, minf(p.x, minf(_right, vp.x) - w - PANEL_GAP))
		p.y = clampf(p.y, TOP_LIMIT, vp.y - h - PANEL_GAP)
		card.position = p
		card.modulate.a = 0.55
	_run_index = 0
	_light(0, animate)


## A step resolved against `targets`: name who it actually hit, peel it, light the next. `action` is the
## emitted dict; steps passed over before it never fired (held at execution) and say so.
func run_step(targets: Array, animate: bool, action = null) -> void:
	if _run_index < 0 or _run_index >= _cards.size():
		return
	if action != null:
		var at := -1
		for j in range(_run_index, _run_actions.size()):
			if is_same(_run_actions[j], action):
				at = j
				break
		if at < 0:
			return  # not one of this run's steps
		while _run_index < at:
			_mark_held(_run_index)
			_peel(_take(_run_index), animate)
			_run_index += 1
	var i := _run_index
	var hit := names_of(targets)
	var l: Label = _cards[i].find_child("Text", true, false) if is_instance_valid(_cards[i]) else null
	if l and hit != "" and hit != _run_planned[i]:
		l.text = l.text.split("  → ")[0] + "  → " + hit + " (retarget)"
	elif l and hit != "":
		l.text = l.text.split("  → ")[0] + "  → " + hit
	if l:
		_refit(_cards[i])
	_peel(_take(i), animate)
	_run_index += 1
	if _run_index < _cards.size():
		_light(_run_index, animate)


## The Advance stopped (its actor fell, the battle ended): what never fired says so, then all fade.
func run_end(animate: bool) -> void:
	if _run_index < 0:
		return
	for i in range(maxi(0, _run_index), _cards.size()):
		_mark_held(i)
	_run_index = -1
	for i in _cards.size():
		_peel(_take(i), animate)
	_cards.clear()
	_keys.clear()
	_taken_text.clear()


## A step is still to fire.
func _mark_held(i: int) -> void:
	if i < 0 or i >= _cards.size() or not is_instance_valid(_cards[i]):
		return
	var l: Label = _cards[i].find_child("Text", true, false)
	if l:
		l.text = l.text.split("  → ")[0] + "  — held"
		l.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		_refit(_cards[i])


func is_running() -> bool:
	return _run_index >= 0 and _run_index < _cards.size()


func _light(i: int, animate: bool) -> void:
	if i < 0 or i >= _cards.size() or not is_instance_valid(_cards[i]):
		return
	var c := _cards[i]
	c.modulate.a = 1.0
	var st := c.get_theme_stylebox("panel") as StyleBoxFlat
	if st:
		st.border_color = Color(1.0, 0.95, 0.5)
		st.set_border_width_all(2)
	if animate:
		c.pivot_offset = c.size / 2.0
		c.scale = Vector2(1.08, 1.08)
		c.create_tween().tween_property(c, "scale", Vector2.ONE, 0.12)


func _peel(card, animate: bool) -> void:  # untyped: a freed card must reach the validity check
	if not is_instance_valid(card):
		return
	if not animate:
		card.queue_free()
		return
	var t: Tween = card.create_tween()
	t.tween_interval(0.25)
	t.tween_property(card, "position:x", card.position.x - 40.0, 0.18)
	t.parallel().tween_property(card, "modulate:a", 0.0, 0.18)
	t.tween_callback(card.queue_free)
