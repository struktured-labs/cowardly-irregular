extends Area2D
class_name AreaTransition

## AreaTransition - Trigger zone for transitioning between areas
## Place at doorways, cave entrances, etc.

const OverworldPlayerScript = preload("res://src/exploration/OverworldPlayer.gd")

signal transition_triggered(target_map: String, spawn_point: String)

## Target map to load
@export var target_map: String = "overworld"

## Spawn point name in target map
@export var target_spawn: String = "default"

## Optional: require player to press interact button (otherwise auto-trigger)
@export var require_interaction: bool = false

## Visual indicator settings
@export var show_indicator: bool = true
@export var indicator_text: String = ""  # Empty = auto ("Enter Cave", etc.)
@export var show_gate_visual: bool = true  # Draw a visible gate/archway
## A door on a drawn building has no archway but keeps its signpost (BaseVillage._hide_what_the_art_draws).
var label_without_gate: bool = false
## A cellar hatch in the ground instead of a gate: a way down that belongs to the wall it lies against.
var cellar_hatch: bool = false
## The hatch as the village has it drawn; null paints it here.
var cellar_hatch_art: Texture2D = null
## Mode 7 only: the painted landmark this door's gate leads to, relative to the door. Set, a stacked door is ranked by where the player is DRAWN.
var painted_landmark_offset: Variant = null

## Gate visual colors per exit type
const GATE_COLORS = {
	"overworld": {
		"pillar": Color(0.45, 0.38, 0.3),
		"pillar_light": Color(0.58, 0.50, 0.42),
		"pillar_dark": Color(0.30, 0.25, 0.20),
		"arch": Color(0.52, 0.44, 0.36),
		"banner": Color(0.7, 0.2, 0.15),
		"banner_trim": Color(0.85, 0.75, 0.3),
		"ground": Color(0.5, 0.45, 0.35),
	},
	"cave": {
		"pillar": Color(0.35, 0.33, 0.38),
		"pillar_light": Color(0.48, 0.45, 0.52),
		"pillar_dark": Color(0.22, 0.20, 0.25),
		"arch": Color(0.28, 0.25, 0.30),
		"banner": Color(0.15, 0.4, 0.5),
		"banner_trim": Color(0.3, 0.6, 0.7),
		"ground": Color(0.32, 0.30, 0.35),
	},
	"village": {
		"pillar": Color(0.55, 0.42, 0.28),
		"pillar_light": Color(0.68, 0.55, 0.38),
		"pillar_dark": Color(0.38, 0.28, 0.18),
		"arch": Color(0.62, 0.48, 0.32),
		"banner": Color(0.2, 0.5, 0.25),
		"banner_trim": Color(0.8, 0.78, 0.4),
		"ground": Color(0.55, 0.48, 0.38),
	},
}

var _player_in_zone: bool = false
var _indicator_label: Label
## Mode 7 warps every world-space pixel; the prompt moves to a layer the shader never samples.
var _prompt_layer: CanvasLayer
var _arrow_blink: float = 0.0
var _redraw_timer: float = 0.0
## True after _trigger_transition fires once. Prevents double-emit of
## transition_triggered if the player mashes ui_accept (no echo guard),
## the auto-enter path AND a manual interact() call collide, or any
## other re-entry that races the scene-change pipeline.
var _triggered: bool = false


## A room's way out is a doorway in its south wall, seen from inside; the outdoor gate stood in the middle of every room's floor.
var _leaves_a_room: bool = false
const ROOM_SCRIPTS := "res://src/maps/interiors/"
const LEAVE_TEXT := "Leave"


func _ready() -> void:
	add_to_group(Mode7Prompt.ACTION_GROUP)
	_leaves_a_room = _is_inside_a_room()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

	if show_indicator:
		_setup_indicator()


func _process(delta: float) -> void:
	if _indicator_label:
		if InteractGeometry.is_mode7():
			_drive_screen_prompt()
		elif _prompt_layer != null:
			_return_prompt_to_the_world()
		else:
			_keep_indicator_clear_of_the_player()
			_slide_indicator_in()
			_indicator_label.self_modulate.a = 0.0 if (TextScale.scaled(FLAT_FONT) != FLAT_FONT and _flat_words_yield()) or _crosses_a_read_sign() else 1.0

	if show_gate_visual:
		_arrow_blink += delta * 2.0
		_redraw_timer += delta
		if _redraw_timer > 0.1:
			_redraw_timer = 0.0
			queue_redraw()


func _draw() -> void:
	if not show_gate_visual:
		return
	if _leaves_a_room:
		_draw_doorway()
		return
	if cellar_hatch:
		_draw_cellar_hatch()
		return

	var gate_type = _get_gate_type()
	var colors = GATE_COLORS.get(gate_type, GATE_COLORS["overworld"])

	# Gate size (fits ~3 tiles wide)
	var gate_w = 48.0
	var gate_h = 56.0
	var half_w = gate_w / 2.0

	# Ground path markers (cobblestone dots leading to gate)
	var ground_color = colors["ground"]
	for i in range(5):
		var dot_y = 20.0 + i * 8.0
		var dot_x = sin(i * 1.3) * 4.0
		draw_circle(Vector2(dot_x, dot_y), 2.0, ground_color)
		draw_circle(Vector2(dot_x + 6, dot_y + 3), 1.5, ground_color.darkened(0.15))
		draw_circle(Vector2(dot_x - 5, dot_y + 5), 1.5, ground_color.darkened(0.1))

	# Left pillar
	draw_rect(Rect2(-half_w - 4, -gate_h, 8, gate_h), colors["pillar_dark"])
	draw_rect(Rect2(-half_w - 3, -gate_h + 1, 6, gate_h - 2), colors["pillar"])
	draw_rect(Rect2(-half_w - 2, -gate_h + 2, 2, gate_h - 4), colors["pillar_light"])
	# Pillar cap
	draw_rect(Rect2(-half_w - 6, -gate_h - 4, 12, 6), colors["pillar_light"])
	draw_rect(Rect2(-half_w - 5, -gate_h - 3, 10, 4), colors["pillar"])

	# Right pillar
	draw_rect(Rect2(half_w - 4, -gate_h, 8, gate_h), colors["pillar_dark"])
	draw_rect(Rect2(half_w - 3, -gate_h + 1, 6, gate_h - 2), colors["pillar"])
	draw_rect(Rect2(half_w + 1, -gate_h + 2, 2, gate_h - 4), colors["pillar_light"])
	# Pillar cap
	draw_rect(Rect2(half_w - 6, -gate_h - 4, 12, 6), colors["pillar_light"])
	draw_rect(Rect2(half_w - 5, -gate_h - 3, 10, 4), colors["pillar"])

	# Arch connecting pillars
	draw_rect(Rect2(-half_w - 3, -gate_h - 2, gate_w + 6, 5), colors["arch"])
	draw_rect(Rect2(-half_w - 2, -gate_h - 1, gate_w + 4, 3), colors["pillar_light"])

	# Banner hanging from arch
	var banner_w = 28.0
	draw_rect(Rect2(-banner_w / 2, -gate_h + 6, banner_w, 16), colors["banner"])
	draw_rect(Rect2(-banner_w / 2, -gate_h + 6, banner_w, 2), colors["banner_trim"])
	draw_rect(Rect2(-banner_w / 2, -gate_h + 20, banner_w, 2), colors["banner_trim"])
	# Banner triangle bottom (pennant shape)
	var tri_points = PackedVector2Array([
		Vector2(-banner_w / 2, -gate_h + 22),
		Vector2(0, -gate_h + 30),
		Vector2(banner_w / 2, -gate_h + 22)
	])
	draw_colored_polygon(tri_points, colors["banner"])

	# Pulsing arrow indicator when player is nearby
	var alpha = 0.5 + sin(_arrow_blink) * 0.3
	var arrow_color = Color(1.0, 1.0, 0.6, alpha)
	if _player_in_zone:
		arrow_color = Color(1.0, 0.9, 0.3, 0.7 + sin(_arrow_blink * 2) * 0.3)

	# Down arrow below gate (pointing toward exit)
	var arrow_y = 8.0
	var arrow_points = PackedVector2Array([
		Vector2(-8, arrow_y),
		Vector2(0, arrow_y + 10),
		Vector2(8, arrow_y)
	])
	draw_colored_polygon(arrow_points, arrow_color)


func _is_inside_a_room() -> bool:
	var n: Node = get_parent()
	while n != null:
		var s: Script = n.get_script() as Script
		while s != null:
			if s.resource_path.begins_with(ROOM_SCRIPTS):
				return true
			s = s.get_base_script()
		n = n.get_parent()
	return false


## A worn mat on the threshold with daylight coming in below it; whole pixels, four colours, no posts and no flag.
func _draw_doorway() -> void:
	draw_rect(Rect2(-22, -10, 44, 22), Color8(56, 40, 32))
	draw_rect(Rect2(-20, -8, 40, 18), Color8(136, 88, 56))
	draw_rect(Rect2(-18, -6, 36, 14), Color8(168, 120, 72))
	for x in range(-16, 17, 8):
		draw_rect(Rect2(x, -4, 2, 10), Color8(136, 88, 56))
	draw_rect(Rect2(-20, 12, 40, 4), Color8(232, 208, 144))
	var glow: float = 0.9 if _player_in_zone else 0.6 + sin(_arrow_blink) * 0.2
	draw_colored_polygon(PackedVector2Array([Vector2(-6, 18), Vector2(6, 18), Vector2(0, 24)]), Color(1.0, 0.95, 0.6, glow))


## Stone rim, one plank leaf shut and one thrown open, steps going down into the fire's light; whole pixels, no posts and no flag.
func _draw_cellar_hatch() -> void:
	if cellar_hatch_art != null:
		draw_texture(cellar_hatch_art, Vector2(-28, -22))
	else:
		_paint_cellar_hatch()
	var glow: float = 0.9 if _player_in_zone else 0.6 + sin(_arrow_blink) * 0.2
	draw_colored_polygon(PackedVector2Array([Vector2(5, 22), Vector2(17, 22), Vector2(11, 28)]), Color(1.0, 0.95, 0.6, glow))


func _paint_cellar_hatch() -> void:
	draw_rect(Rect2(-28, -22, 56, 42), Color8(64, 60, 60))
	draw_rect(Rect2(-26, -20, 52, 38), Color8(148, 140, 128))
	for x in [-14, 0, 14]:
		draw_rect(Rect2(x, -20, 2, 4), Color8(104, 98, 92))
		draw_rect(Rect2(x - 4, 14, 2, 4), Color8(104, 98, 92))
	draw_rect(Rect2(-22, -16, 44, 30), Color8(28, 20, 20))
	# The shut leaf.
	draw_rect(Rect2(-22, -16, 21, 30), Color8(72, 46, 28))
	for x in [-21, -14, -7]:
		draw_rect(Rect2(x, -15, 6, 28), Color8(132, 88, 48))
		draw_rect(Rect2(x, -15, 1, 28), Color8(168, 120, 72))
	draw_rect(Rect2(-22, -11, 21, 3), Color8(56, 56, 64))
	draw_rect(Rect2(-22, 6, 21, 3), Color8(56, 56, 64))
	# The way down: each step nearer the forge is brighter.
	var steps := [Color8(72, 40, 28), Color8(120, 60, 28), Color8(184, 92, 32), Color8(240, 160, 56)]
	for i in steps.size():
		draw_rect(Rect2(2, 7 - i * 7, 18, 6), steps[i])
	# The open leaf, lying back on the grass.
	draw_rect(Rect2(28, -18, 12, 34), Color8(72, 46, 28))
	draw_rect(Rect2(29, -17, 10, 32), Color8(132, 88, 48))
	draw_rect(Rect2(29, -11, 10, 3), Color8(56, 56, 64))
	draw_rect(Rect2(29, 6, 10, 3), Color8(56, 56, 64))


func _get_gate_type() -> String:
	"""Determine gate visual style based on target"""
	var t = target_map.to_lower()
	if "village" in t:
		return "village"
	elif "cave" in t or "dungeon" in t:
		return "cave"
	return "overworld"


func _setup_indicator() -> void:
	_indicator_label = Label.new()
	_indicator_label.name = "Indicator"
	_indicator_label.text = indicator_text if indicator_text != "" else _get_default_indicator_text()
	_indicator_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_indicator_label.position = _flat_offset()
	_indicator_label.visible = show_gate_visual or label_without_gate  # Always visible when gate is drawn
	Mode7Prompt.grow_flat(_indicator_label, FLAT_FONT)
	if not GameState.text_size_scale_changed.is_connected(_on_text_size_changed):
		GameState.text_size_scale_changed.connect(_on_text_size_changed)
	_indicator_label.add_theme_color_override("font_color", Color.WHITE)
	_indicator_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	_indicator_label.add_theme_constant_override("shadow_offset_x", 1)
	_indicator_label.add_theme_constant_override("shadow_offset_y", 1)
	# The prompt is an affordance, not scenery: you arrive standing IN the exit zone, so without this
	# the player sprite is drawn over the middle of "Enter Village" in every interior in the game.
	Mode7Prompt.pin_above_sprites(_indicator_label)
	add_child(_indicator_label)
	## Deferred: a one-line minimum width is not resolved until the label has settled in the tree.
	_centre_indicator.call_deferred()


func _get_default_indicator_text() -> String:
	if _leaves_a_room:
		return LEAVE_TEXT
	if "village" in target_map.to_lower():
		return "Enter Village"
	elif "cave" in target_map.to_lower() or "dungeon" in target_map.to_lower():
		return "Enter Cave"
	elif "overworld" in target_map.to_lower():
		return "Exit"
	return "Enter"


## Authored world-space presentation, restored whenever a map is not running Mode 7.
const FLAT_OFFSET := Vector2(-40, -72)
const FLAT_FONT: int = 12


## The words hang at FLAT_OFFSET at 100% and grow upward from there.
func _flat_offset() -> Vector2:
	return FLAT_OFFSET - Vector2(0, Mode7Prompt.grown_by(_indicator_label, FLAT_FONT))


func _on_text_size_changed(_scale: float) -> void:
	if _indicator_label != null and _prompt_layer == null:
		Mode7Prompt.grow_flat(_indicator_label, FLAT_FONT)
		_centre_indicator()


## In Mode 7 the label only speaks for the zone the player is standing in — a warped signpost read from across the map was noise.
func _drive_screen_prompt() -> void:
	if _prompt_layer == null:
		_prompt_layer = Mode7Prompt.lift(self, _indicator_label)
	var showing := _player_in_zone and not _a_nearer_transition_has(_get_player_in_zone())
	_indicator_label.visible = showing
	if showing:
		Mode7Prompt.place(_indicator_label, get_viewport_rect().size, Mode7Prompt.ROW_ACTION)
	Mode7Prompt.share_action_row(self, _indicator_label, true)


## Grown with Text Size, two doors side by side ran their words together ("Enter Attic" over "The Forge (rear entrance)" at 200%).
func _flat_words_yield() -> bool:
	return Mode7Prompt.flat_words_yield(self, _indicator_label)


func _action_row_label() -> CanvasItem:
	return _indicator_label


## Pinned over sprites, the label is drawn ACROSS a player standing in the doorway; lift it clear of their head, measured off their own sprite.
const PLAYER_CLEARANCE_PX := 2.0


func _keep_indicator_clear_of_the_player() -> void:
	if _indicator_label == null or not _indicator_label.visible or not is_inside_tree():
		return
	var y := _flat_offset().y
	var head := _player_sprite_rect_local()
	if head.size != Vector2.ZERO:
		var lbl := Rect2(_indicator_label.position.x, y, _indicator_label.size.x, _indicator_label.size.y)
		if lbl.intersects(head):
			y = head.position.y - _indicator_label.size.y - PLAYER_CLEARANCE_PX
	if _indicator_label.position.y != y:
		_indicator_label.position.y = y


## Beside a side wall the camera stops and the door is not in the middle: "Enter Village" ran off the screen's edge at 200% (Rivet Row Tunnels F1).
func _slide_indicator_in() -> void:
	if not _indicator_label.visible or _indicator_label.size.x <= 0.0 or not is_inside_tree():
		return
	var at := get_global_transform_with_canvas()
	var w: float = _indicator_label.size.x
	if at.origin.x <= 0.0 or at.origin.x >= get_viewport_rect().size.x:
		_indicator_label.position.x = -w * 0.5
		return
	_indicator_label.position.x = -w * 0.5 + WorldToast.side_shift(at.origin.x, w, at.get_scale().x, get_viewport_rect().size.x)


## A sign the player stands at speaks for the spot: "Enter Village" drew straight across "▼ Exit to Rivet Row" at 200% and neither read (Rivet Row Tunnels F1).
func _crosses_a_read_sign() -> bool:
	if not _indicator_label.visible or not is_inside_tree():
		return false
	var mine := _indicator_label.get_global_rect()
	for sign in get_tree().get_nodes_in_group(Signpost.SIGN_GROUP):
		var l = sign.get("_label")
		if not (l is Label) or not (l as Label).is_visible_in_tree():
			continue
		var box := (l as Label).get_global_rect()
		var words: float = minf(float(sign.get("_words_w")), box.size.x) if float(sign.get("_words_w")) > 0.0 else box.size.x
		if mine.intersects(Rect2(box.position + Vector2((box.size.x - words) * 0.5, 0), Vector2(words, box.size.y))):
			return true
	return false


## The player's drawn sprite as a rect in this transition's space; empty when there is no player on the map.
func _player_sprite_rect_local() -> Rect2:
	var p := get_tree().get_first_node_in_group("player") as Node2D
	var spr := p.get_node_or_null("Sprite") as Sprite2D if p else null
	if spr == null or spr.texture == null:
		return Rect2()
	var r := spr.get_rect()
	var tl: Vector2 = spr.global_position + r.position * spr.global_scale - global_position
	return Rect2(tl, r.size * spr.global_scale)


## A scene can drop out of Mode 7 under a live transition; put the label back where flat maps expect it.
func _return_prompt_to_the_world() -> void:
	Mode7Prompt.share_action_row(self, _indicator_label, false)
	Mode7Prompt.drop(self, _prompt_layer, _indicator_label, _flat_offset(), TextScale.scaled(FLAT_FONT))
	## `drop` restores the raw offset and zeroes the width, so the centring is redone or it holds
	## only until the player's first trip through a Mode 7 map.
	_centre_indicator.call_deferred()
	_indicator_label.visible = show_gate_visual or label_without_gate
	_prompt_layer = null


func _on_body_entered(body: Node2D) -> void:
	if _is_player(body):
		_player_in_zone = true
		print("[TRANSITION] Player entered zone: %s → %s" % [name, target_map])
		if _indicator_label:
			_indicator_label.visible = true

		if not require_interaction:
			_trigger_transition(body)


func _on_body_exited(body: Node2D) -> void:
	if _is_player(body):
		_player_in_zone = false
		# Latch resets on EXIT (2026-07-18): _triggered exists to stop double-fires within ONE overlap — as a permanent one-shot it killed the tavern exit + both cave stairs when a spawn/graze spent it (three same-night instances). Leaving the zone re-arms the trigger.
		_triggered = false
		if _indicator_label and not show_gate_visual:
			_indicator_label.visible = false


func _is_player(body: Node2D) -> bool:
	return body.get_script() == OverworldPlayerScript


func _input(event: InputEvent) -> void:
	# Zone-listener lock gate: this handler grabs ui_accept directly — mid-cutscene presses opened phantom dialogue over the scene (struktured 2026-07-11, SavePoint-class leak).
	var ilm_gate = get_tree().root.get_node_or_null("InputLockManager") if is_inside_tree() else null
	if ilm_gate and ilm_gate.is_locked():
		return
	# 2026-07-12: also gate on tutorial hints — a "world_transition" hint that fires as the player steps into a portal would fire the transition on the dismiss press.
	if TutorialHint.is_any_active():
		return
	if require_interaction and _player_in_zone:
		# `not event.is_echo()` filters key-repeat — holding ui_accept used
		# to fire _trigger_transition once per repeat tick before the scene
		# change pipeline processed the first emit, racing the loader.
		if event.is_action_pressed("ui_accept") and not event.is_echo():
			var player = _get_player_in_zone()
			if player and not _a_nearer_transition_has(player):
				_trigger_transition(player)
				get_viewport().set_input_as_handled()
		# Mouse click to interact
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var player = _get_player_in_zone()
			if player:
				_trigger_transition(player)
				get_viewport().set_input_as_handled()


func _get_player_in_zone() -> Node2D:
	for body in get_overlapping_bodies():
		if _is_player(body):
			return body
	return null


func _trigger_transition(_player: Node2D) -> void:
	# Double-fire guard — see _triggered docstring. Without this, holding
	# ui_accept on auto-enter zones, or any race between the auto-enter
	# path and a manual interact() call, would emit transition_triggered
	# twice in quick succession. GameLoop's loader is not idempotent
	# under that condition (it could chain into two scene loads).
	if _triggered:
		return

	# Tick 233: validate target_map BEFORE emitting. Pre-fix an empty target_map (designer typo, forgotten override on a new transition node) cascaded through GameLoop's loader as an unknown map_id — player walked into a doorway, screen faded, then NOTHING happened (or the loader silently fell back to a default scene). Now refuses to emit and surfaces the wiring bug.
	if target_map == "":
		push_warning("[AreaTransition] '%s' has empty target_map — refusing to emit transition_triggered (likely an @export var unwired in the scene)" % name)
		return
	# target_spawn empty is non-fatal — most maps support a "default" spawn point — but still worth surfacing as a probable wiring miss.
	if target_spawn == "":
		push_warning("[AreaTransition] '%s' has empty target_spawn — emitting anyway, but most maps expect a non-empty spawn point" % name)

	_triggered = true
	print("[TRANSITION] Triggering: %s → %s (target_spawn: %s)" % [name, target_map, target_spawn])

	# Hide indicator
	if _indicator_label:
		_indicator_label.visible = false

	# Emit signal for scene to handle (GameLoop listens to this)
	transition_triggered.emit(target_map, target_spawn)
	# Note: Don't call SceneTransition/MapSystem directly - GameLoop handles it


## ⛔ THE PROBE ONLY REACHES THIS WHEN THE PLAYER IS **OUTSIDE** THE ZONE, so requiring
## `_player_in_zone` made it a no-op in the one case it can be called in: `_input` runs before
## `_unhandled_input` and calls set_input_as_handled(), so an overlapping press never reaches the
## probe, and a non-overlapping one reached it, printed "Found: <door>", and was silently dropped.
## struktured's 2026-10-13 log, pressing at (272, 1636.4) -- 20 px under VillageEntrance's box:
## "Found: VillageEntrance" with no Triggering line. The dead band is the probe's whole reach.
## No sibling veto here: the probe already picked the nearest layer-4 hit, and with no overlap
## `_a_nearer_transition_has` can only ever return false.
func interact(player: Node2D) -> void:
	if require_interaction:
		_trigger_transition(player)

## True when a sibling transition also contains this player and its centre is NEARER.
##
## Every transition grabs ui_accept in its own handler and calls set_input_as_handled(), so
## in a shared cell the FIRST SIBLING TO PROCESS wins regardless of which destination the
## player is standing on. That is arbitrary: on 2026-07-13 Castle Harmonia lost to the
## Whispering Cave, and on 2026-09-09 Sandrift's doorway lost to the Lightning Dragon Cave --
## walk south from the cave toward the village and you got a level-16 boss dungeon.
##
## Shrinking the boxes was tried first and was worse: a zone sits 3 tiles above its landmark
## for Mode 7, so a trimmed box stops covering its own doorway. Deciding by DISTANCE keeps
## every zone at full reach and matches what the player is looking at -- you enter the thing
## you are standing on. Ties keep the existing sibling order, so nothing changes where there
## is no overlap.
func _a_nearer_transition_has(player: Node2D) -> bool:
	var parent := get_parent()
	if parent == null or player == null:
		return false
	var mine: float = _rank_distance(player)
	for other in parent.get_children():
		if other == self or not (other is AreaTransition):
			continue
		if not other.has_method("_get_player_in_zone"):
			continue
		if other._get_player_in_zone() != player:
			continue
		if other._rank_distance(player) < mine:
			return true
	return false


## How far this door is from the player. A door with a painted landmark measures from where the player is DRAWN (his true spot less MODE7_GROUND_DISPLACEMENT_PX) to its gate-to-painting segment.
func _rank_distance(player: Node2D) -> float:
	if painted_landmark_offset == null:
		return global_position.distance_to(player.global_position)
	var drawn: Vector2 = player.global_position - Vector2(0, InteractGeometry.MODE7_GROUND_DISPLACEMENT_PX)
	var on_segment: Vector2 = Geometry2D.get_closest_point_to_segment(drawn, global_position, global_position + (painted_landmark_offset as Vector2))
	return on_segment.distance_to(drawn)

## ⛔ THE PROMPT IS CENTRED ON THE DOOR, AT WHATEVER WIDTH ITS TEXT NEEDS. `FLAT_OFFSET.x = -40`
## centres a label 80 px wide and nothing held it at 80, so the prompt drew at content width and its
## centre sat `(width - 80) / 2` off — and door prompts are the widest-ranging strings in the game:
## "Exit" is ~25 px and "Descend into the Suburban Underground" ~230 px, across 26 authored strings
## and four defaults, so the drift RAN BOTH WAYS, about -27 px to +75 px. On every door.
##
## `horizontal_alignment = CENTER` was already set and is a no-op at content width, so the intent was
## never in doubt; only the width was missing. Same defect, same morning, as `ReadableProp`'s floating
## name (fixed in `.685`) — found by re-running that lens over the lane instead of assuming one
## instance was the only one.
func _centre_indicator() -> void:
	if _indicator_label == null or not is_instance_valid(_indicator_label) or _prompt_layer != null:
		return
	_indicator_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_indicator_label.update_minimum_size()
	var w: float = _indicator_label.get_minimum_size().x
	if w <= 0.0:
		return
	_indicator_label.size = Vector2(w, 0.0)
	_indicator_label.position = Vector2(-w * 0.5, _flat_offset().y)
