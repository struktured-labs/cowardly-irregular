extends RefCounted
class_name Mode7Prompt

## World-space text is sampled and warped by the Mode 7 shader exactly like ground. These lift a
## Label off that surface onto a layer the shader never reads, and put it back for flat maps.

## Clears Mode7Overlay's own layers — 1 is the warped ground, 2 the upright player sprite.
const LAYER: int = 3
## Screen-space text is not scaled by perspective any more, so it is sized for reading.
const FONT_SIZE: int = 18
const OUTLINE: int = 5
## Distances above the player's drawn position (0.75 of viewport height). Separate rows so
## surfaces that can be triggered on one cell stack instead of printing over each other.
const ROW_ACTION: float = 132.0
const ROW_INFO: float = 168.0
## A panel Control carries its own upward offset, so its row is measured from the panel, not the text.
const ROW_POPUP: float = 96.0
## Prompts draw over the player, never under: you arrive standing on the thing that prompts you.
const WORLD_Z: int = 100
## Screen-space prompts wrap inside this margin on each side.
const SCREEN_MARGIN: float = 48.0


## Moves any Control onto its own CanvasLayer above the overlay — the chest's loot popup is a
## panel with text inside it, not a bare Label. Returns the layer for the caller to hold.
static func lift_control(owner: Node, ctrl: Control) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "PromptLayer"
	layer.layer = LAYER
	owner.add_child(layer)
	ctrl.reparent(layer)
	return layer


## A Label also gets read-at-a-distance sizing, since perspective no longer shrinks it.
static func lift(owner: Node, label: Label) -> CanvasLayer:
	var layer := lift_control(owner, label)
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	label.add_theme_constant_override("outline_size", OUTLINE)
	return layer


## For a Control whose children hang symmetrically off its origin: put the origin over the player.
static func place_control(ctrl: Control, viewport: Vector2, row: float) -> void:
	ctrl.position = Vector2(viewport.x * 0.5, viewport.y * 0.75 - row)


## Spans the viewport so HORIZONTAL_ALIGNMENT_CENTER puts the text over the player's head. The words follow Text Size (`grows`; people's
## names do not yet) and grow UPWARD from the row's foot, so neither the player nor the row below is covered.
static func place(label: Label, viewport: Vector2, row: float, grows: bool = true) -> void:
	# A long lore line ran past both screen edges as one 18px line; wrap inside a margin instead.
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var px: int = TextScale.scaled(FONT_SIZE) if grows else FONT_SIZE
	if label.get_theme_font_size("font_size") != px:
		label.add_theme_font_size_override("font_size", px)
	label.size.x = viewport.x - SCREEN_MARGIN * 2.0
	var line: float = _line_height(label, FONT_SIZE)
	var foot: float = row - line
	if row == ROW_INFO:
		foot += grown_by(label, FONT_SIZE)  # the action row under it has grown as well
	var tall: float = maxf(label.get_line_count() * label.get_line_height(), line)
	label.position = Vector2(SCREEN_MARGIN, viewport.y * 0.75 - foot - tall)


## Meta on a label that hangs over its own thing rather than over the player: the head row is not its row.
const OVER_ITS_THING := &"mode7_over_its_thing"
## Over the drawn thing's head: "Treasure ↓" over the player read as treasure at whatever stood there (a road gate).
static func place_over(label: Label, viewport: Vector2, top: Vector2) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	var px: int = TextScale.scaled(FONT_SIZE)
	if label.get_theme_font_size("font_size") != px:
		label.add_theme_font_size_override("font_size", px)
	var font: Font = label.get_theme_font("font")
	var w: float = (font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if font != null else label.text.length() * px * 0.6) + OUTLINE * 2.0
	label.size = Vector2(w, _line_height(label, px))
	var x: float = clampf(top.x - w * 0.5, SCREEN_MARGIN, maxf(SCREEN_MARGIN, viewport.x - SCREEN_MARGIN - w))
	label.position = Vector2(x, top.y - label.size.y - 4.0)
	label.set_meta(OVER_ITS_THING, true)


## Where two pressable things' grown words meet on a flat map (door, chest, sword rack), the one nearer the player keeps them.
## At 100% they never meet, so callers ask only when Text Size has grown the words.
static func flat_words_yield(owner: Node2D, label: Control) -> bool:
	if not owner.is_inside_tree() or label == null:
		return false
	var mine := label.get_global_rect()
	var player := owner.get_tree().get_first_node_in_group("player") as Node2D
	for other in owner.get_tree().get_nodes_in_group(ACTION_GROUP):
		if other == owner or not (other is Node2D) or not other.has_method("_action_row_label"):
			continue
		var l = other.call("_action_row_label")
		if not (l is Control) or not (l as Control).is_visible_in_tree():
			continue
		if not mine.intersects((l as Control).get_global_rect()):
			continue
		var d_me: float = owner.global_position.distance_to(player.global_position) if player else 0.0
		var d_it: float = (other as Node2D).global_position.distance_to(player.global_position) if player else 0.0
		if d_it < d_me - 0.5 or (absf(d_it - d_me) <= 0.5 and other.get_instance_id() < owner.get_instance_id()):
			return true
	return false


static func _line_height(label: Label, px: int) -> float:
	var font: Font = label.get_theme_font("font")
	return font.get_height(px) if font != null else float(px)


## How much taller a line of `base` px stands at the player's Text Size.
static func grown_by(label: Label, base: int) -> float:
	return _line_height(label, TextScale.scaled(base)) - _line_height(label, base)


## The same for a label that hangs in the world over its own thing: the font grows, and the return value is how far to lift it.
static func grow_flat(label: Label, base: int) -> float:
	label.add_theme_font_size_override("font_size", TextScale.scaled(base))
	return grown_by(label, base)


## Returns the label to world space; a scene can leave Mode 7 while a prompt is up.
static func drop(owner: Node, layer: CanvasLayer, label: Label, offset: Vector2, font_size: int) -> void:
	drop_control(owner, layer, label, offset)
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 0)
	## Width 0 at the raw offset left-anchored the text; every flat box is authored centred on its owner, so centre there.
	centre_on_owner(label)


## A world label's box at its text's width, centred on the owner's origin, growing both ways if the text changes.
static func centre_on_owner(label: Label) -> void:
	label.update_minimum_size()
	label.size.x = 0.0
	label.position.x = -label.size.x / 2.0
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH


static func drop_control(owner: Node, layer: CanvasLayer, ctrl: Control, offset: Vector2) -> void:
	ctrl.reparent(owner)
	ctrl.position = offset
	if is_instance_valid(layer):
		layer.queue_free()


## Absolute, not relative: the trigger's own layer is 0 today and need not stay 0 if a map moves its doors.
static func pin_above_sprites(label: Label) -> void:
	label.z_index = WORLD_Z
	label.z_as_relative = false


## A popup box someone asked for (a chest's "empty", an NPC's line) sits one layer over every world label, or a sign's label drew through it.
const POPUP_Z: int = WORLD_Z + 1


static func pin_over_world_labels(box: CanvasItem) -> void:
	box.z_index = POPUP_Z
	box.z_as_relative = false


## The world interactables' "<key> <action>" prompts: 10px tinted text with no edge, drawn under the player standing
## at them. Keep each tint, but give every one the exit labels' legibility: 12px, outlined, over the sprites.
const INTERACT_FONT: int = 12


static func style_interact_prompt(label: Label) -> void:
	label.position.y -= grow_flat(label, INTERACT_FONT)
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	## Text wider than the fixed box grew it to the RIGHT, so 8 of 12 prompts sat 10-31 px off their prop.
	centre_on_owner(label)
	pin_above_sprites(label)


## Every ROW_INFO owner (NPC names, wanderer remarks, signs) lifts its label to ONE screen row, so two in range drew
## on top of each other ("Guard Paulsen" over a second name in W4). Owners join this group and implement
## `_info_row_label()`; only the one nearest the player draws, the rest are muted (self_modulate) until it leaves.
const INFO_GROUP := &"mode7_info_row"


## The same for ROW_ACTION, the things a press reaches (doors, chests, crystals, stones): "Treasure" printed over "Road to Scriptura
## (Capital)". Measured from InteractGeometry.anchor, as the press is, so the word shown is the thing Confirm takes.
const ACTION_GROUP := &"mode7_action_row"


static func owns_info_row(owner: Node2D) -> bool:
	return _owns_row(owner, INFO_GROUP, &"_info_row_label")


static func owns_action_row(owner: Node2D) -> bool:
	return _owns_row(owner, ACTION_GROUP, &"_action_row_label")


static func _owns_row(owner: Node2D, group: StringName, label_of: StringName) -> bool:
	if not owner.is_inside_tree():
		return true
	var player := owner.get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return true
	var pressed: bool = group == ACTION_GROUP
	var mine: float = _row_spot(owner, pressed).distance_to(player.global_position)
	for other in owner.get_tree().get_nodes_in_group(group):
		if other == owner or not is_instance_valid(other) or not other.has_method(label_of):
			continue
		var l = other.call(label_of)
		if not (l is CanvasItem) or not (l as CanvasItem).is_visible_in_tree():
			continue
		if (l as CanvasItem).get_meta(OVER_ITS_THING, false):
			continue
		var theirs: float = _row_spot(other as Node2D, pressed).distance_to(player.global_position)
		if theirs < mine - 0.5 or (absf(theirs - mine) <= 0.5 and other.get_instance_id() < owner.get_instance_id()):
			return false
	return true


static func _row_spot(owner: Node2D, pressed: bool) -> Vector2:
	return InteractGeometry.anchor(owner) if pressed else owner.global_position


## Draws `label` on the shared info row only while `owner` holds it; restores full alpha when not in Mode 7.
## A hidden label draws nothing, so it asks nobody: every sign and villager used to measure every other one each frame.
static func share_info_row(owner: Node2D, label: CanvasItem, in_mode7: bool) -> void:
	if in_mode7 and not label.visible:
		return
	label.self_modulate.a = 1.0 if (not in_mode7 or owns_info_row(owner)) else 0.0


static func share_action_row(owner: Node2D, label: CanvasItem, in_mode7: bool) -> void:
	if in_mode7 and not label.visible:
		return
	label.self_modulate.a = 1.0 if (not in_mode7 or owns_action_row(owner)) else 0.0
