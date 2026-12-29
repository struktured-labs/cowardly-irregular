extends Area2D
class_name SavePoint

## SavePoint — glowing crystal that triggers save when interacted with.
## Place at designated spots in villages and dungeons.

signal save_requested()

const TILE_SIZE: int = 32
## The prop_art kinds this reads: a drawn crystal strip replaces the painted diamond when the manifest names one.
const ART_KINDS := ["save_crystal"]

var _sprite: Sprite2D
var _glow_timer: float = 0.0
## Drawn art animates by frame (its own shimmer); only the painted diamond pulses its tint.
var _drawn_fps: float = 0.0
var _frame_clock: float = 0.0
var _indicator: Label
var _player_in_zone: bool = false
var _is_saving: bool = false
var _last_fasttrav_ms: int = 0  # Debounce battle_advance (RB button + RT axis 5 both fire on one squeeze)


func _ready() -> void:
	add_to_group(Mode7Prompt.ACTION_GROUP)
	_setup_sprite()
	_setup_collision()
	_setup_indicator()
	PadCaptionRefresh.watch(self, _refresh_indicator_for_pad)  # the prompt was derived once per map load
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	add_to_group("interactables")
	add_to_group("save_points")


## True when the player stands in ANY crystal's zone — the save_point_only item gate (F3) reads this.
static func player_at_any(tree: SceneTree) -> bool:
	for sp in tree.get_nodes_in_group("save_points"):
		if sp is SavePoint and sp._player_in_zone:
			return true
	return false


## Mode 7 warps world-space text; the save prompt is read standing on the crystal.
const FLAT_INDICATOR_OFFSET := Vector2(-56, -28)
const FLAT_INDICATOR_FONT: int = Mode7Prompt.INTERACT_FONT
var _prompt_layer: CanvasLayer


func _action_row_label() -> CanvasItem:
	return _indicator


func _drive_save_prompt() -> void:
	if _indicator == null:
		return
	if InteractGeometry.is_mode7():
		if _prompt_layer == null:
			_prompt_layer = Mode7Prompt.lift(self, _indicator)
		if _indicator.visible:
			Mode7Prompt.place(_indicator, get_viewport_rect().size, Mode7Prompt.ROW_ACTION)
		Mode7Prompt.share_action_row(self, _indicator, true)
	elif _prompt_layer != null:
		Mode7Prompt.drop(self, _prompt_layer, _indicator, FLAT_INDICATOR_OFFSET, FLAT_INDICATOR_FONT)
		Mode7Prompt.share_action_row(self, _indicator, false)
		## drop left-anchors the box at the offset and strips the outline; restyle re-centres and re-outlines it.
		Mode7Prompt.style_interact_prompt(_indicator)
		_prompt_layer = null


func _process(delta: float) -> void:
	_drive_save_prompt()
	# Pulsing glow
	if _sprite and _drawn_fps > 0.0:
		_frame_clock += delta
		_sprite.frame = int(_frame_clock * _drawn_fps) % maxi(_sprite.hframes, 1)
		return
	_glow_timer += delta * 2.0
	var pulse = 0.7 + 0.3 * sin(_glow_timer)
	if _sprite:
		_sprite.modulate = Color(pulse, pulse, 1.0, 1.0)


func _setup_sprite() -> void:
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	if _load_drawn_crystal():
		return

	# Procedural crystal sprite (32x32)
	var img = Image.create(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)
	var cx = TILE_SIZE / 2
	# Crystal body (diamond shape)
	for y in range(TILE_SIZE):
		for x in range(TILE_SIZE):
			var dx = abs(x - cx)
			var dy = abs(y - cx)
			# Diamond shape
			if dx + dy < 12:
				var t = float(dx + dy) / 12.0
				var c = Color(0.4 + 0.3 * (1.0 - t), 0.6 + 0.2 * (1.0 - t), 1.0, 0.9 - 0.2 * t)
				img.set_pixel(x, y, c)
			# Inner glow
			elif dx + dy < 14:
				img.set_pixel(x, y, Color(0.3, 0.5, 0.9, 0.3))

	_sprite.texture = ImageTexture.create_from_image(img)
	_sprite.centered = true
	add_child(_sprite)


## A drawn crystal is a horizontal strip of `frames` equal cells; false keeps the painted diamond.
func _load_drawn_crystal() -> bool:
	var e: Dictionary = VillageProp.prop_art_entry("save_crystal", "")
	if e.is_empty():
		return false
	var tex := load(str(e["path"])) as Texture2D
	if tex == null:
		return false
	_sprite.texture = tex
	_sprite.hframes = maxi(int(e.get("frames", 1)), 1)
	_sprite.centered = true
	_drawn_fps = float(e.get("fps", 0.0)) if _sprite.hframes > 1 else 0.0
	add_child(_sprite)
	return true


func _setup_collision() -> void:
	collision_layer = 4
	collision_mask = 2  # Detect player (layer 2)
	monitoring = true

	var col = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	# 128 read as a 4-tile grabber — the [A] Save prompt + save fired from across the plaza (struktured cap 2026-07-11); 48 = stand beside the crystal.
	shape.radius = InteractGeometry.SAVE_RADIUS
	col.shape = shape
	col.position = Vector2(0, 0)
	# Y-stretch is Mode-7-only (ultracode audit defect #6): flat interiors got a 48x80 ellipse — the save prompt fired 2.5 tiles above/below the crystal.
	if InteractGeometry.is_mode7():
		col.scale = Vector2(1.0, InteractGeometry.MODE7_Y_STRETCH)
	add_child(col)


func _setup_indicator() -> void:
	## "%s Save" % InputProfileManager.hint_for_action("ui_accept") prompt floating above the crystal when the player is in
	## interaction range. Includes the button glyph so players know HOW to
	## save without having to guess (pre-fix the label just said "Save"
	## with no action hint — players unfamiliar with JRPG conventions had
	## to mash buttons to discover the interaction). Width grew to fit
	## the [A] glyph cleanly without truncation.
	_indicator = Label.new()
	_indicator.text = _indicator_text()
	_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_indicator.position = FLAT_INDICATOR_OFFSET
	_indicator.size = Vector2(112, 14)
	_indicator.add_theme_font_size_override("font_size", 10)
	_indicator.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	_indicator.visible = false
	Mode7Prompt.style_interact_prompt(_indicator)
	_indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_indicator)


## A pad plugged in after the map loaded left "X Save" (the keyboard key) floating over the crystal until the next save.
func _refresh_indicator_for_pad() -> void:
	if _indicator and is_instance_valid(_indicator):
		_indicator.text = _indicator_text()


func _others_attuned() -> int:
	var others: int = 0
	for map_id in GameState.activated_crystals:
		if map_id != _current_map_id():
			others += 1
	return others


## A TV remote has no R: the field menu offers Warp while this is true.
func can_warp() -> bool:
	return _player_in_zone and _others_attuned() > 0


## "<advance> Warp" appears once another crystal is attuned somewhere else.
func _indicator_text() -> String:
	var others := _others_attuned()
	if others > 0 and KeyLabel.remote_only():
		return "%s Save · %s for the menu: Warp" % [KeyLabel.first_key("ui_accept", "OK"), KeyLabel.first_key("ui_cancel", "Back")]
	return "%s Save · %s Warp" % [InputProfileManager.hint_for_action("ui_accept"), InputProfileManager.hint_for_action("battle_advance")] if others > 0 else "%s Save" % InputProfileManager.hint_for_action("ui_accept")


func _current_map_id() -> String:
	var game_loop = get_tree().root.get_node_or_null("GameLoop")
	if game_loop and "_current_map_id" in game_loop:
		return str(game_loop._current_map_id)
	return ""


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("set_can_move") or body.is_in_group("player"):
		_player_in_zone = true
		_indicator.visible = true
		SoundManager.play_ui("save_crystal_near")
		# First-time hint explaining the save-crystal interaction. Idempotent
		# via TutorialHint._shown_hints — only the first crystal-approach
		# per session surfaces the hint.
		TutorialHints.show(self, "save_crystal")


func _on_body_exited(body: Node2D) -> void:
	if body.has_method("set_can_move") or body.is_in_group("player"):
		_player_in_zone = false
		_indicator.visible = false


func _input(event: InputEvent) -> void:
	# Cutscene/dialogue lock: this handler grabs ui_accept directly, so without the gate the A-press that advances dialogue ALSO hit the crystal ("Cannot save mid-cutscene" spam — struktured 2026-07-11, second report).
	var ilm = get_tree().root.get_node_or_null("InputLockManager") if is_inside_tree() else null
	if ilm and ilm.is_locked():
		return
	# The "save_crystal" tutorial hint fires on _on_body_entered — without this gate the dismiss A-press ALSO fires a save.
	if TutorialHint.is_any_active():
		return
	if _player_in_zone and not _is_saving and event.is_action_pressed("ui_accept") and not InteractGeometry.press_yields_to_nearer(self):
		_is_saving = true
		SoundManager.play_ui("save_crystal_activate")
		# Attune this crystal for fast travel the first time it's used.
		# The 7s stinger marks that unlock ONLY — checked before activate_crystal,
		# which is what makes it once-per-crystal. On every save it would be a
		# music interruption several times an hour; there are five crystals.
		var first_attunement: bool = not GameState.is_crystal_activated(_current_map_id())
		GameState.activate_crystal(_current_map_id())
		if first_attunement:
			SoundManager.play_music("stinger_save_point")
		_indicator.text = _indicator_text()
		save_requested.emit()
		get_viewport().set_input_as_handled()
		_show_save_confirmation()
	# A pad's R warps when it is let go, through GameLoop: pressed with L it is Auto-Heal.
	elif event.is_action_pressed("battle_advance") and not event is InputEventJoypadButton and warp_from_here():
		get_viewport().set_input_as_handled()


## Opens the warp menu if the player stands at this crystal and has somewhere to go.
func warp_from_here() -> bool:
	if not _player_in_zone or _is_saving or not is_inside_tree() or InputLockManager.is_locked() or TutorialHint.is_any_active():
		return false
	# Debounce: a drifting trigger would open FastTravelMenu twice on top of itself.
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_fasttrav_ms < 200:
		return false
	_last_fasttrav_ms = now_ms
	return _open_fast_travel()


## R at an attuned crystal opens the warp menu. battle_advance is battle-only
## elsewhere, so the binding is free in exploration context.
func _open_fast_travel() -> bool:
	if _others_attuned() == 0:
		return false

	var player_node = get_tree().get_first_node_in_group("player")
	if player_node and player_node.has_method("set_can_move"):
		player_node.set_can_move(false)

	var menu = FastTravelMenu.new()
	menu.current_map_id = _current_map_id()
	menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	var layer = CanvasLayer.new()
	layer.layer = 50
	get_tree().root.add_child(layer)
	layer.add_child(menu)
	menu.size = get_viewport().get_visible_rect().size

	menu.teleport_requested.connect(func(map_id: String, spawn: String):
		layer.queue_free()
		var game_loop = get_tree().root.get_node_or_null("GameLoop")
		if game_loop and game_loop.has_method("_on_area_transition"):
			game_loop._on_area_transition(map_id, spawn)
	)
	menu.closed.connect(func():
		if is_instance_valid(layer):
			layer.queue_free()
		if is_instance_valid(player_node) and player_node.has_method("set_can_move"):
			player_node.set_can_move(true)
	)
	return true


func _show_save_confirmation() -> void:
	"""Show 'Game Saved!' confirmation with flash and fade."""
	# Flash the crystal bright white
	if _sprite:
		var flash_tween = create_tween()
		flash_tween.tween_property(_sprite, "modulate", Color(2.0, 2.0, 2.5, 1.0), 0.1)
		flash_tween.tween_property(_sprite, "modulate", Color(0.7, 0.7, 1.0, 1.0), 0.4)

	# Create confirmation label
	var confirm = Label.new()
	confirm.text = "Game Saved!"
	confirm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	confirm.position = Vector2(-40, -48)
	confirm.size = Vector2(80, 20)
	confirm.add_theme_font_size_override("font_size", 14)
	confirm.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5))
	confirm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	## Same order bug as the names: the 80 px box was set before the 14 px font and grew right.
	Mode7Prompt.centre_on_owner(confirm)
	Mode7Prompt.pin_above_sprites(confirm)
	add_child(confirm)
	# The confirmation is the one piece of feedback that a save happened; it cannot be a warped smear.
	if InteractGeometry.is_mode7():
		Mode7Prompt.lift(self, confirm)
		Mode7Prompt.place(confirm, get_viewport_rect().size, Mode7Prompt.ROW_POPUP)

	# Float up and fade out
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(confirm, "position:y", confirm.position.y - 20, 1.5)
	tween.tween_property(confirm, "modulate:a", 0.0, 1.5).set_delay(0.5)
	tween.chain().tween_callback(func():
		if is_instance_valid(confirm):
			confirm.queue_free()
		_is_saving = false
	)
