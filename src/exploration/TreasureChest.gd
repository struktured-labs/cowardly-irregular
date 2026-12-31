extends Area2D
class_name TreasureChest

## TreasureChest - Openable treasure container
## Contains items, gold, or equipment

signal chest_opened(contents: Dictionary)

@export var chest_id: String = "chest_001"  # Unique ID for save tracking
@export var contents_type: String = "item"  # item, gold, equipment
@export var contents_id: String = "potion"
@export var contents_amount: int = 1
@export var gold_amount: int = 100

## Visual
var sprite: Sprite2D
var name_label: Label
var dialogue_box: Control
var dialogue_label: Label
## Mode 7 throws a world-space offset at the horizon: the loot popup drew 8px wide near the skyline.
var _prompt_layer: CanvasLayer
var _popup_layer: CanvasLayer
const FLAT_NAME_OFFSET := Vector2(-30, -24)
const FLAT_NAME_FONT: int = 10

## State
var _is_opened: bool = false
var _player_nearby: bool = false
## Found-line is still on screen. A second confirm must not swap it for "empty".
var _showing_loot: bool = false
## Bumped when a popup is replaced or the player steps away, so a stale timer cannot hide the new one.
var _popup_gen: int = 0

const TILE_SIZE: int = 32


func _ready() -> void:
	add_to_group(Mode7Prompt.ACTION_GROUP)
	# Save-tracking footgun guard: a chest that never overrode chest_id shares
	# its opened-flag ("chest_" + id) with every other forgetter — open one and
	# all of them vanish. Nothing legitimately uses the "chest_001" default, so
	# hitting it (or an empty id) means a scene forgot to assign a unique one.
	if chest_id == "" or chest_id == "chest_001":
		push_warning("[TreasureChest] '%s' still has the default/empty chest_id ('%s') — set a unique id or its opened state collides with other chests" % [name, chest_id])
	_check_if_opened()
	_generate_sprite()
	_setup_collision()
	_setup_name_label()
	_setup_dialogue_box()

	## Tick 455: register the chest in a "treasure" group so the
	## content_radar passive can find and count nearby unopened
	## chests for its HUD readout. Plain group membership avoids
	## any scene-specific coupling.
	add_to_group("treasure")
	add_to_group(Mode7Overlay.BILLBOARD_GROUP)

	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _check_if_opened() -> void:
	_is_opened = GameState.get_story_flag("chest_" + chest_id)


## Artist art if it exists, procedural chest otherwise. assets/sprites/objects/
## holds chest_open/chest_closed and had NO consumer — art we owned, unreachable.
func _generate_sprite() -> void:
	sprite = Sprite2D.new()
	sprite.name = "Sprite"

	var art := _chest_art("open" if _is_opened else "closed")
	if ResourceLoader.exists(art):
		sprite.texture = load(art)
		sprite.centered = true
		add_child(sprite)
		return

	var image = Image.create(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)
	_draw_chest(image)

	var texture = ImageTexture.create_from_image(image)
	sprite.texture = texture
	sprite.centered = true
	add_child(sprite)


## manifest prop_art "chest_<state>_<world>", then "chest_<state>", then the shared pair in objects/.
func _chest_art(state: String) -> String:
	var drawn := VillageProp.prop_art_path("chest_" + state, _world(), _village())
	return drawn if drawn != "" else "res://assets/sprites/objects/chest_%s.png" % state


## The world of the village this chest stands in, read off its tile generator; "" outside a village.
func _world() -> String:
	var n: Node = get_parent()
	while n != null:
		var tg: Variant = n.get("tile_generator")
		if tg is Object and (tg as Object).has_method("_get_sheet_key"):
			return str(tg._get_sheet_key())
		n = n.get_parent()
	return ""


## The prop_art name of the village this chest stands in; "" in a dungeon or anywhere else.
func _village() -> String:
	var n: Node = get_parent()
	while n != null:
		if n.has_method("_get_area_id") and n.get("tile_generator") != null:
			return VillageProp.village_art_key(str(n._get_area_id()))
		n = n.get_parent()
	return ""


func _draw_chest(image: Image) -> void:
	image.fill(Color.TRANSPARENT)

	var wood = Color(0.52, 0.36, 0.16) if not _is_opened else Color(0.42, 0.28, 0.12)
	var wood_light = Color(0.62, 0.45, 0.22)
	var wood_dark = Color(0.35, 0.22, 0.10)
	var wood_grain = Color(0.45, 0.30, 0.13)
	var metal = Color(0.75, 0.65, 0.22)
	var metal_light = Color(0.88, 0.78, 0.35)
	var metal_dark = Color(0.52, 0.42, 0.15)
	var metal_shine = Color(0.95, 0.90, 0.55)
	var outline = Color(0.15, 0.10, 0.05)

	if _is_opened:
		# Open chest - lid tilted back with shading
		# Lid (back, tilted) with 3D perspective
		for y in range(3, 12):
			for x in range(5, 27):
				var c = wood_dark
				if y == 3:
					c = metal  # Top rim
				elif y < 6:
					c = wood_light  # Inside of lid visible
				elif x == 5 or x == 26:
					c = outline
				elif y == 11:
					c = outline
				# Wood grain on lid
				elif (x + y) % 5 == 0:
					c = wood_grain
				image.set_pixel(x, y, c)
		# Lid hinge detail
		image.set_pixel(8, 12, metal_dark)
		image.set_pixel(24, 12, metal_dark)

		# Chest body (front) with beveled edges and wood grain
		for y in range(13, 28):
			for x in range(4, 28):
				var c = wood
				# Outline
				if x == 4 or x == 27:
					c = outline
				elif y == 13:
					c = metal  # Top rim
				elif y == 27:
					c = outline
				# Beveled edges (lighter at top, darker at bottom)
				elif y < 16:
					c = wood_light
				elif y > 25:
					c = wood_dark
				# Wood plank grain lines
				elif x % 6 == 0:
					c = wood_grain
				# Left-right shading (3D box)
				elif x < 8:
					c = wood_dark
				elif x > 24:
					c = wood_dark
				image.set_pixel(x, y, c)

		# Metal bands across chest
		for x in range(5, 27):
			image.set_pixel(x, 13, metal)
			image.set_pixel(x, 20, metal_dark)
			image.set_pixel(x, 27, metal_dark)

		# Corner metal studs
		for corner in [[6, 15], [6, 25], [25, 15], [25, 25]]:
			image.set_pixel(corner[0], corner[1], metal_light)

		# Open interior (dark cavity with gradient)
		for y in range(14, 20):
			for x in range(6, 26):
				var depth = float(y - 14) / 6.0
				var c = Color(0.12, 0.08, 0.04).lerp(Color(0.22, 0.15, 0.08), depth)
				image.set_pixel(x, y, c)

		# Sparkle treasures inside
		image.set_pixel(10, 17, Color(1.0, 0.95, 0.4))
		image.set_pixel(11, 16, Color(1.0, 1.0, 0.7, 0.7))
		image.set_pixel(20, 18, Color(1.0, 0.95, 0.4))
		image.set_pixel(15, 17, Color(0.6, 0.8, 1.0, 0.8))  # Gem sparkle
		image.set_pixel(18, 16, Color(1.0, 0.9, 0.3, 0.6))

	else:
		# Closed chest with detailed SNES-quality rendering
		# Lid (top) with rounded profile and metal trim
		for y in range(5, 14):
			for x in range(4, 28):
				var c = wood
				if y == 5:
					c = metal  # Top metal rim
				elif y == 6:
					c = metal_light  # Metal highlight
				elif y == 13:
					c = metal  # Bottom metal rim
				elif x == 4 or x == 27:
					c = outline
				# Rounded lid shading (lighter at top, darker at bottom)
				elif y < 9:
					# Top of lid - lighter
					if (x + y) % 5 == 0:
						c = wood_grain
					else:
						c = wood_light
				else:
					# Bottom of lid - darker
					if (x + y) % 5 == 0:
						c = wood_grain
					else:
						c = wood
				# Left-right 3D shading
				if x >= 5 and x <= 26 and y > 5 and y < 13:
					if x < 8:
						c = c.darkened(0.15)
					elif x > 24:
						c = c.darkened(0.1)
				image.set_pixel(x, y, c)

		# Chest body with beveled edges
		for y in range(14, 28):
			for x in range(4, 28):
				var c = wood
				if x == 4 or x == 27:
					c = outline
				elif y == 27:
					c = outline
				elif y == 14:
					c = metal_dark  # Seam between lid and body
				elif x % 6 == 0 and y > 15 and y < 26:
					c = wood_grain
				elif y < 17:
					c = wood_light
				elif y > 25:
					c = wood_dark
				# Left-right shading
				if x >= 5 and x <= 26 and y > 14 and y < 27:
					if x < 8:
						c = c.darkened(0.15)
					elif x > 24:
						c = c.darkened(0.1)
				image.set_pixel(x, y, c)

		# Metal bands (horizontal reinforcement)
		for x in range(5, 27):
			image.set_pixel(x, 14, metal)
			image.set_pixel(x, 21, metal_dark)

		# Corner metal studs (bright 3D rivets)
		for corner_pos in [[6, 16], [6, 25], [25, 16], [25, 25]]:
			var cx = corner_pos[0]
			var cy = corner_pos[1]
			image.set_pixel(cx, cy, metal_light)
			image.set_pixel(cx + 1, cy, metal_shine)
			image.set_pixel(cx, cy + 1, metal_dark)
			image.set_pixel(cx + 1, cy + 1, metal)

		# Lock plate with keyhole (larger, more detailed)
		for y in range(15, 22):
			for x in range(13, 19):
				var c = metal
				if x == 13 or x == 18 or y == 15 or y == 21:
					c = metal_dark  # Frame
				elif x == 14 and y == 16:
					c = metal_shine  # Top-left highlight
				image.set_pixel(x, y, c)
		# Keyhole
		image.set_pixel(15, 17, outline)
		image.set_pixel(16, 17, outline)
		image.set_pixel(15, 18, outline)
		image.set_pixel(16, 18, outline)
		image.set_pixel(15, 19, outline)
		image.set_pixel(16, 19, outline)
		image.set_pixel(15, 20, outline)

		# Gleam effect (sparkle on metal)
		image.set_pixel(7, 7, Color(1.0, 1.0, 0.85, 0.9))
		image.set_pixel(8, 8, Color(1.0, 1.0, 0.80, 0.6))
		image.set_pixel(6, 8, Color(1.0, 1.0, 0.85, 0.3))
		image.set_pixel(8, 6, Color(1.0, 1.0, 0.85, 0.3))


func _setup_collision() -> void:
	var collision = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	# Mode 7 overworld needs the tall billboard grab zone; flat villages read that as a 4-tile grabber arm (struktured 2026-07-12: "opened a chest 5 tiles away").
	if Mode7Overlay.is_active:
		shape.radius = InteractGeometry.CHEST_GRAB_RADIUS_MODE7
		collision.scale = Vector2(1.0, InteractGeometry.MODE7_Y_STRETCH)  # Mode 7 billboard Y:X ratio (0.3:0.5)
	else:
		shape.radius = InteractGeometry.CHEST_GRAB_RADIUS_FLAT  # ~1.25 tiles for flat villages/interiors
		collision.scale = Vector2.ONE
	collision.shape = shape
	add_child(collision)

	collision_layer = 4
	collision_mask = 2
	monitoring = true
	monitorable = true


func _setup_name_label() -> void:
	name_label = Label.new()
	name_label.text = "Treasure" if not _is_opened else "(Empty)"
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.size = Vector2(60, 20)
	name_label.position = FLAT_NAME_OFFSET - Vector2(0, Mode7Prompt.grow_flat(name_label, FLAT_NAME_FONT))
	if not GameState.text_size_scale_changed.is_connected(_on_name_text_size_changed):
		GameState.text_size_scale_changed.connect(_on_name_text_size_changed)
	name_label.add_theme_color_override("font_color", Color.GOLD if not _is_opened else Color.GRAY)
	name_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	name_label.add_theme_constant_override("shadow_offset_x", 1)
	name_label.add_theme_constant_override("shadow_offset_y", 1)
	name_label.visible = false
	Mode7Prompt.pin_above_sprites(name_label)
	## The authored box was narrower than many lines, and a longer text grew it to the RIGHT, off its owner.
	Mode7Prompt.centre_on_owner(name_label)
	add_child(name_label)


func _setup_dialogue_box() -> void:
	dialogue_box = Control.new()
	dialogue_box.name = "DialogueBox"
	dialogue_box.visible = false
	Mode7Prompt.pin_over_world_labels(dialogue_box)

	# Item 14 (2026-07-01 playtest): panel was 200×50 @ y=-70 — bottom at
	# y=-20 sat 4px above the 32px chest sprite, reading as "on the chest".
	# Enlarged + lifted so it floats clearly above with visible air. Chest
	# center → panel bottom is now 46px, plenty of separation.
	var panel = Panel.new()
	panel.position = Vector2(-120, -110)
	panel.size = Vector2(240, 60)

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.08, 0.05, 0.95)
	style.border_color = Color.GOLD
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)
	dialogue_box.add_child(panel)

	# Item 14: label geometry follows the enlarged panel — 224×44 inside
	# the 240×60 panel, 8px inset all around.
	dialogue_label = Label.new()
	dialogue_label.position = Vector2(-112, -102)
	dialogue_label.size = Vector2(224, 44)
	dialogue_label.add_theme_font_size_override("font_size", 12)
	dialogue_label.add_theme_color_override("font_color", Color.WHITE)
	dialogue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialogue_box.add_child(dialogue_label)

	add_child(dialogue_box)


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("set_can_move"):
		_player_nearby = true
		if not _is_opened:
			name_label.visible = true


func _on_body_exited(body: Node2D) -> void:
	if body.has_method("set_can_move"):
		_player_nearby = false
		name_label.visible = false
		dialogue_box.visible = false
		_showing_loot = false
		_popup_gen += 1


func interact(player: Node2D) -> void:
	if _showing_loot:
		return
	if _is_opened:
		_clamp_dialogue_box_to_viewport() # opened re-interact clips at the wall unless this runs before the notice
		_show_empty_notice()
		return

	_open_chest(player)


func _next_popup() -> int:
	_popup_gen += 1
	return _popup_gen


## The found line slides the label aside for the icon. The empty reread must not keep either.
func _clear_loot_presentation() -> void:
	_set_loot_icon("")
	if dialogue_label == null:
		return
	dialogue_label.position = Vector2(-112, -102)
	dialogue_label.size = Vector2(224, 44)
	dialogue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dialogue_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP


func _show_empty_notice() -> void:
	var gen := _next_popup()
	_clear_loot_presentation()
	_clamp_dialogue_box_to_viewport()
	dialogue_box.visible = true
	dialogue_label.text = "The chest is empty."
	await get_tree().create_timer(1.0).timeout
	if gen != _popup_gen or not is_instance_valid(self) or not is_instance_valid(dialogue_box):
		return
	dialogue_box.visible = false


## Chest popup at (-120, -110) relative to the chest world position clips at dungeon-room edges when the chest sits close to a wall (struktured playtest msg 2802). Same class as the old local-panel cutoff bug that NPCDialogue was created to fix. Clamp the panel's world position inside the visible viewport with a 16px margin by shifting dialogue_box.position.
const _POPUP_MARGIN := 16.0
const _POPUP_LOCAL_OFFSET := Vector2(-120.0, -110.0)
const _POPUP_SIZE := Vector2(240.0, 60.0)

func _on_name_text_size_changed(_scale: float) -> void:
	if name_label != null and _prompt_layer == null:
		name_label.position.y = FLAT_NAME_OFFSET.y - Mode7Prompt.grow_flat(name_label, FLAT_NAME_FONT)
		Mode7Prompt.centre_on_owner(name_label)


func _said() -> String:
	return "Treasure" if not _is_opened else "(Empty)"


## On a Mode 7 map the word hangs over the player's head, where "Treasure" was read as the name of a gate standing there; the arrow says
## which way the chest is.
static func way_to(from: Vector2, to: Vector2) -> String:
	var d := to - from
	if d.length() < 16.0:
		return ""
	if absf(d.x) > absf(d.y):
		return " \u2192" if d.x > 0.0 else " \u2190"
	return " \u2193" if d.y > 0.0 else " \u2191"


func _action_row_label() -> CanvasItem:
	return name_label


## Screen-space prompts follow the player's drawn position, not the chest's world offset.
func _process(_delta: float) -> void:
	if InteractGeometry.is_mode7():
		if _prompt_layer == null and name_label != null:
			_prompt_layer = Mode7Prompt.lift(self, name_label)
		if _popup_layer == null and dialogue_box != null:
			_popup_layer = Mode7Prompt.lift_control(self, dialogue_box)
		var vp := get_viewport_rect().size
		if name_label != null and name_label.visible:
			var top: Variant = Mode7Overlay.drawn_tops.get(get_instance_id())
			if top is Vector2:
				name_label.text = _said()
				Mode7Prompt.place_over(name_label, vp, top)
				name_label.self_modulate.a = 1.0
			else:
				var player := get_tree().get_first_node_in_group("player") as Node2D
				name_label.text = _said() + (way_to(player.global_position, global_position) if player != null else "")
				name_label.remove_meta(Mode7Prompt.OVER_ITS_THING)
				Mode7Prompt.place(name_label, vp, Mode7Prompt.ROW_ACTION)
				Mode7Prompt.share_action_row(self, name_label, true)
		if dialogue_box != null and dialogue_box.visible:
			Mode7Prompt.place_control(dialogue_box, vp, Mode7Prompt.ROW_POPUP)
	elif _prompt_layer == null and _popup_layer == null and name_label != null and name_label.visible:
		name_label.self_modulate.a = 0.0 if TextScale.scaled(FLAT_NAME_FONT) != FLAT_NAME_FONT and Mode7Prompt.flat_words_yield(self, name_label) else 1.0
	elif _prompt_layer != null or _popup_layer != null:
		if _prompt_layer != null:
			name_label.text = _said()
			name_label.remove_meta(Mode7Prompt.OVER_ITS_THING)
			Mode7Prompt.drop(self, _prompt_layer, name_label, FLAT_NAME_OFFSET - Vector2(0, Mode7Prompt.grown_by(name_label, FLAT_NAME_FONT)), TextScale.scaled(FLAT_NAME_FONT))
			Mode7Prompt.share_action_row(self, name_label, false)
			_prompt_layer = null
		if _popup_layer != null:
			Mode7Prompt.drop_control(self, _popup_layer, dialogue_box, Vector2.ZERO)
			_popup_layer = null


func _clamp_dialogue_box_to_viewport() -> void:
	if not is_instance_valid(dialogue_box):
		return
	# Screen space is already inside the viewport; the world-coordinate clamp would fight it.
	if _popup_layer != null:
		return
	dialogue_box.position = Vector2.ZERO
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_2d()
	if cam == null:
		return
	var vp_size := vp.get_visible_rect().size
	var half := vp_size * 0.5
	var cam_center := cam.get_screen_center_position()
	var screen_min := cam_center - half + Vector2(_POPUP_MARGIN, _POPUP_MARGIN)
	var screen_max := cam_center + half - Vector2(_POPUP_MARGIN, _POPUP_MARGIN)
	var panel_min := global_position + _POPUP_LOCAL_OFFSET
	var panel_max := panel_min + _POPUP_SIZE
	var delta := Vector2.ZERO
	if panel_min.x < screen_min.x:
		delta.x = screen_min.x - panel_min.x
	elif panel_max.x > screen_max.x:
		delta.x = screen_max.x - panel_max.x
	if panel_min.y < screen_min.y:
		delta.y = screen_min.y - panel_min.y
	elif panel_max.y > screen_max.y:
		delta.y = screen_max.y - panel_max.y
	dialogue_box.position = delta


func _open_chest(player: Node2D) -> void:
	_is_opened = true
	_showing_loot = true
	var gen := _next_popup()
	GameState.set_story_flag("chest_" + chest_id)

	# Play sound
	if SoundManager:
		SoundManager.play_ui("chest_open")

	# Update sprite — the SAME art convention _generate_sprite uses. Without this
	# an artist-rendered chest snaps to the procedural drawing the moment it opens.
	var art := _chest_art("open")
	if ResourceLoader.exists(art):
		sprite.texture = load(art)
	else:
		var image = Image.create(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)
		_draw_chest(image)
		sprite.texture = ImageTexture.create_from_image(image)

	# Update label
	name_label.text = "(Empty)"
	name_label.add_theme_color_override("font_color", Color.GRAY)
	name_label.visible = true

	# Give contents to player
	var contents_text = ""
	match contents_type:
		"gold":
			# Actually add the gold to the party. Pre-fix the comment said
			# "(if implemented)" and the call was never wired — players saw
			# "Found 100 Gold!" but party_gold stayed unchanged. Silent
			# regression: the chest_opened signal fires but no listener
			# touches GameState, and PartyStatusScreen's gold display
			# showed stale values. Routes through GameState.add_gold so
			# the gold_multiplier game_constant still applies.
			var credited: int = gold_amount
			if GameState and GameState.has_method("add_gold"):
				credited = int(GameState.add_gold(gold_amount))
			contents_text = "Found %d Gold!" % credited
		"item":
			var item_name = _resolve_display_name(contents_id)
			contents_text = "Found %s x%d!" % [item_name, contents_amount]
			# Add items to party
			var game_loop = get_tree().root.get_node_or_null("GameLoop")
			if game_loop and game_loop.party.size() > 0:
				game_loop.party[0].add_item(contents_id, contents_amount)
		"equipment":
			var equip_name = _resolve_display_name(contents_id)
			contents_text = "Found %s!" % equip_name
			# Add to equipment pool. Slot is resolved against EquipmentSystem's
			# weapons/armors/accessories dicts so the categorization is correct
			# regardless of naming convention. Pre-fix used keyword heuristics
			# ("armor" or "robe" or "mail" → armors) which misclassified items
			# like "iron_breastplate" or "obsidian_cuirass" into the weapons
			# pool, leaving them stuck and un-equippable as armor. Falls back
			# to "weapons" only when EquipmentSystem can't resolve the ID at
			# all (genuinely unknown item — better than dropping silently).
			var game_loop = get_tree().root.get_node_or_null("GameLoop")
			if game_loop:
				var pool_key = _resolve_equipment_pool(contents_id)
				if not game_loop.equipment_pool.has(pool_key):
					game_loop.equipment_pool[pool_key] = []
				game_loop.equipment_pool[pool_key].append(contents_id)
				if GameState:
					GameState.note_acquired(contents_id)

	# Show dialogue. The icon sits above the pinned 240x60 panel so the label geometry stays put.
	_clamp_dialogue_box_to_viewport()
	dialogue_box.visible = true
	dialogue_label.text = contents_text
	_set_loot_icon(contents_id if contents_type == "item" or contents_type == "equipment" else "")

	chest_opened.emit({"type": contents_type, "id": contents_id, "amount": contents_amount})
	PartyPop.notify("chest_open", {"chest": chest_id, "map": MapSystem.current_map_id if MapSystem else ""})  # in-place party pop rows (data/party_pops.json)
	# Content-aware "loot received" cue. Pre-fix this also played
	# "chest_open" — the same sound the opening at line 331 already fired,
	# so every chest played chest_open TWICE. Gold gets the canonical
	# gold_pickup chime (matches BattleResultsDisplay's gold count-up).
	#
	# Equipment now takes the composed stinger_item_found fanfare. The old note
	# here said a music stinger "caused a loop bug" — that bug was manifest
	# stingers carrying loop=true, so they never emitted `finished` and the
	# previous track never came back. Fixed 2026-05-02: SoundManager force-clears
	# loop for any "stinger_" id regardless of the manifest, and all five entries
	# now also carry loop=false. Consumables stay quiet — a fanfare per potion is
	# what makes a fanfare stop meaning anything.
	if SoundManager:
		match contents_type:
			"gold":
				SoundManager.play_pickup("gold_pickup")
			"equipment":
				SoundManager.play_music("stinger_item_found")

	# Hide after delay. A step-away or a later empty reread bumps _popup_gen, so this must not dismiss that line.
	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(self) or not is_instance_valid(dialogue_box):
		return
	if gen != _popup_gen:
		return
	_showing_loot = false
	dialogue_box.visible = false


## Tick 135: thin wrapper around ItemNameResolver. Local helper
## stays so call sites don't change shape.
func _set_loot_icon(item_id: String) -> void:
	if dialogue_box == null:
		return
	var old := dialogue_box.get_node_or_null("LootIcon")
	if old:
		old.queue_free()
	if item_id == "":
		return
	var icon := ItemIcons.make_rect(item_id, 32)
	icon.name = "LootIcon"
	icon.position = Vector2(-112, -102 + (44 - 32) * 0.5)
	dialogue_box.add_child(icon)
	# Slide the pinned label right of the icon. The setup assignment stays so the geometry pin holds.
	dialogue_label.position = Vector2(-76, -102)
	dialogue_label.size = Vector2(184, 44)
	dialogue_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dialogue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


func _resolve_display_name(contents_id: String) -> String:
	return ItemNameResolver.resolve(contents_id)


func _resolve_equipment_pool(item_id: String) -> String:
	## Returns "weapons" / "armors" / "accessories" based on which
	## EquipmentSystem dict actually contains the item ID. Falls back to
	## "weapons" only when EquipmentSystem isn't available or genuinely
	## doesn't know the item — better than silently dropping the chest
	## reward. The fallback matches pre-fix default behavior so existing
	## save data with mis-pooled items doesn't change shape.
	# Engine.has_singleton("EquipmentSystem") is ALWAYS FALSE for autoloads in
	# Godot 4. The autoload lookup below (eq_node) is the only path that ever
	# fires; keep it as the sole source of truth.
	var eq_node = get_node_or_null("/root/EquipmentSystem")
	if eq_node:
		if eq_node.has_method("get_weapon") and not eq_node.get_weapon(item_id).is_empty():
			return "weapons"
		if eq_node.has_method("get_armor") and not eq_node.get_armor(item_id).is_empty():
			return "armors"
		if eq_node.has_method("get_accessory") and not eq_node.get_accessory(item_id).is_empty():
			return "accessories"
	return "weapons"
