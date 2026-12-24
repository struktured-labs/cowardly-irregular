extends Area2D
class_name WanderingNPC

## WanderingNPC — ambient NPC that walks a short patrol path on the overworld.
## Shows one line of dialogue when the player is nearby.
## Makes the world feel lived-in between towns.

const TILE_SIZE: int = 32
const WANDER_SPEED: float = 40.0
const PAUSE_MIN: float = 2.0
const PAUSE_MAX: float = 5.0
const ANIM_FPS: float = 4.0

@export var npc_name: String = "Traveler"
@export var dialogue: String = "The road stretches on..."
@export var sprite_color: Color = Color(0.6, 0.5, 0.4)
## Optional sprite archetype override. If empty, the NPC uses procedural
## 1-frame chibi (tinted by sprite_color). Available archetype sheets:
## old_man, old_woman, young_man, young_woman, child, guard, merchant, scholar.
@export var sprite_archetype: String = ""

## Story-aware dialogue hints — checked in order, last matching flag wins.
## Format: [{"flag": "story_flag", "text": "dialogue"}, ...]
## If empty, falls back to static dialogue.
var dialogue_hints: Array = []

var _sprite: Sprite2D
var _label: Label
var _player_nearby: bool = false
var _npc_dialogue: Node = null  # NPCDialogue instance for proper dialogue boxes
var _dynamic_conv: DynamicConversation = null  # LLM-driven conversation, lazy-init
var _in_conversation: bool = false

## NPC theme/portrait for dialogue boxes (defaults to "mysterious")
@export var dialogue_theme: String = "mysterious"
@export var dialogue_portrait: String = "mysterious"

## LLM dynamic dialogue opt-in (per docs/llm-integration-design.md:157).
## Mirrors OverworldNPC: only NPCs with `dynamic = true` AND a non-empty
## `persona` participate in the LLM-driven DynamicConversation path.
## Default OFF — ambient wanderers stay on the static single-line path.
@export var dynamic: bool = false
@export_multiline var persona: String = ""

# Patrol state
var _patrol_points: Array[Vector2] = []
var _walk: PatrolWalk = _new_walk()
var _current_target: int = 0
var _paused: bool = false
var _pause_timer: float = 0.0
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _facing_right: bool = true

## Cache of (direction, frame) → texture for archetype sprites.
## Direction: 0=down, 1=left, 2=right, 3=up (sheet row order).
## Frame: 0..3 (4-frame walk cycle).
var _archetype_frames: Dictionary = {}
var _current_dir: int = 0  # last computed direction (for sheet row pick)
## direction index -> sheet row, from the sheet's own declaration.
##
## ⛔ `_current_dir` USED TO BE THE ROW INDEX ITSELF. That coupling was invisible — no mapping to
## grep, no constant to update, only a trailing comment — and it appeared at TWO sites: the frame
## key and the heavy-top density lookup, which is keyed by ROW. Fixing one and not the other would
## have nudged the wrong direction's headroom. Identity by default, so an undeclared sheet keeps
## exactly the old behaviour.
var _dir_to_row: PackedInt32Array = PackedInt32Array([0, 1, 2, 3])
## The sheet's own cell size; 32px for the placeholders, taller for an artist walker (never resampled).
var _archetype_frame := Vector2i(32, 32)

## Per-direction top-density (opaque pixels in the top row of each frame),
## sampled at sheet load. When a direction is "heavy top" — head fills the
## top of the cell — the sprite Y is nudged down while that direction is
## active so the head has headroom above the Mode 7 horizon and doesn't
## get viewport-clipped (struktured msg 2826: traveler + monk sheets
## both fail this at row 3 (up-facing)).
var _archetype_row_top_density: Dictionary = {}
## OverworldPlayer.Direction -> Sprite.offset.x, so TURNING does not move the walker (sheet_registration).
var _registration: Dictionary = {}
const _DIR_TO_PLAYER_DIR := [OverworldPlayer.Direction.DOWN, OverworldPlayer.Direction.LEFT, OverworldPlayer.Direction.RIGHT, OverworldPlayer.Direction.UP]
const _NAME_TO_PLAYER_DIR := {"walk_down": OverworldPlayer.Direction.DOWN, "walk_up": OverworldPlayer.Direction.UP, "walk_left": OverworldPlayer.Direction.LEFT, "walk_right": OverworldPlayer.Direction.RIGHT}
const HEAVY_TOP_DENSITY: int = 18  # opaque pixels; typical archetypes are 8-14
const HEAVY_TOP_SPRITE_Y_OFFSET: float = 4.0


func _ready() -> void:
	add_to_group(Mode7Prompt.INFO_GROUP)
	## Drawn on the painted ground like the roamers, and like them the tilt laid them flat.
	add_to_group(Mode7Overlay.PAINTED_BILLBOARD_GROUP)
	_setup_sprite()
	_setup_collision()
	_setup_label()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


static func _new_walk() -> PatrolWalk:
	var w := PatrolWalk.new()
	w.speed = WANDER_SPEED
	w.pause_min = PAUSE_MIN
	w.pause_max = PAUSE_MAX
	return w


func set_patrol(points: Array[Vector2]) -> void:
	_patrol_points = points
	if _patrol_points.size() > 0:
		global_position = _patrol_points[0]


## Read-back for BaseVillage's placement validation sweep.
func get_patrol() -> Array[Vector2]:
	return _patrol_points.duplicate()


## Mode 7 warps world-space text; a passing remark is read standing next to the speaker.
const FLAT_LABEL_OFFSET := Vector2(-100, -60)
const FLAT_LABEL_FONT: int = 12
var _prompt_layer: CanvasLayer


func _drive_line_prompt() -> void:
	if _label == null:
		return
	if InteractGeometry.is_mode7():
		if _prompt_layer == null:
			_prompt_layer = Mode7Prompt.lift(self, _label)
		if _label.visible:
			Mode7Prompt.place(_label, get_viewport_rect().size, Mode7Prompt.ROW_INFO)
	elif _prompt_layer != null:
		Mode7Prompt.drop(self, _prompt_layer, _label, FLAT_LABEL_OFFSET, FLAT_LABEL_FONT)
		_prompt_layer = null
	Mode7Prompt.share_info_row(self, _label, InteractGeometry.is_mode7())


func _info_row_label() -> CanvasItem:
	return _label


func _process(delta: float) -> void:
	_drive_line_prompt()
	if _patrol_points.size() < 2:
		return
	# Freeze while dialogue/cutscenes hold the input lock — a patroller strolling through the staged party mid-cutscene reads as a bug (struktured playtest 2026-07-11).
	var ilm = get_tree().root.get_node_or_null("InputLockManager") if is_inside_tree() else null
	if ilm and ilm.is_locked():
		return

	# The walk itself is PatrolWalk's (shared with an interior NPC's stroll); these fields stay the patrol's own state.
	_walk.points = _patrol_points
	_walk.target = _current_target
	_walk.paused = _paused
	_walk.pause_left = _pause_timer
	global_position = _walk.step(global_position, delta)
	_current_target = _walk.target
	_paused = _walk.paused
	_pause_timer = _walk.pause_left
	if not _walk.moving:
		return
	var dir: Vector2 = _walk.heading
	_facing_right = dir.x > 0

	# Pick the dominant axis to set sheet row (0=down, 1=left, 2=right, 3=up).
	if abs(dir.x) > abs(dir.y):
		_current_dir = 2 if dir.x > 0 else 1
	else:
		_current_dir = 0 if dir.y > 0 else 3

	# Walk animation
	_anim_timer += delta * ANIM_FPS
	if _anim_timer >= 1.0:
		_anim_timer -= 1.0
		# 4-frame cycle for archetype path, 2-frame "bob" for procedural.
		var cycle = 4 if not _archetype_frames.is_empty() else 2
		_anim_frame = (_anim_frame + 1) % cycle
		if _archetype_frames.is_empty():
			# Procedural path: original behavior — flip_h on facing + alpha bob.
			_sprite.flip_h = not _facing_right
			_sprite.modulate.a = 0.95 if _anim_frame == 0 else 1.0
		else:
			_update_archetype_frame()


## Returns the sprite scale for our current scene context.
## Open overworlds use Mode 7 perspective — characters need to be visible
## at distance, so they render at 3x. Interior scenes (villages, dungeons,
## taverns) don't use Mode 7 and use 1x to match the stationary OverworldNPCs
## they share the scene with.
##
## (User feedback 2026-05-03: 653eae1 dropped scale 3.0 → 1.0 to fix wandering
## NPCs being too big in HarmoniaVillage, but that broke the overworld where
## 1x reads as tiny. Differentiate by parent-name keyword scan.)
func _get_context_scale() -> Vector2:
	# Unified Mode 7 signal first (ultracode audit 2026-07-18); name-walk fallback for detached contexts.
	if InteractGeometry.is_mode7():
		return Vector2(3.0, 3.0)
	var p = get_parent()
	if p:
		var pname = p.name.to_lower()
		# Ancestors covering the 6 overworld scenes (OverworldScene,
		# SuburbanOverworld, IndustrialOverworld, SteampunkOverworld,
		# FuturisticOverworld, AbstractOverworld). Each scene root contains
		# "overworld" in its node name.
		if "overworld" in pname:
			return Vector2(3.0, 3.0)
		# Walk up one more level (NPCs are sometimes parented to a
		# `Wanderers` Node2D which is a child of the overworld scene).
		var gp = p.get_parent()
		if gp and "overworld" in gp.name.to_lower():
			return Vector2(3.0, 3.0)
	return Vector2.ONE


func _setup_sprite() -> void:
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	var ctx_scale := _get_context_scale()
	# Try archetype sheet first.
	if sprite_archetype != "" and _try_load_archetype():
		_sprite.centered = true
		_sprite.scale = ctx_scale
		add_child(_sprite)
		_update_archetype_frame()
		return
	var img = Image.create(TILE_SIZE, TILE_SIZE, false, Image.FORMAT_RGBA8)

	var body = sprite_color
	var dark = sprite_color.darkened(0.3)
	var skin = Color(0.85, 0.7, 0.55)
	var hair = sprite_color.darkened(0.4)

	# Simple chibi figure
	# Head
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if dx * dx + dy * dy <= 5:
				img.set_pixel(16 + dx, 8 + dy, skin)
	# Hair
	for dx in range(-2, 3):
		img.set_pixel(16 + dx, 6, hair)
		img.set_pixel(16 + dx, 7, hair)
	# Body
	for y in range(12, 22):
		for x in range(13, 20):
			img.set_pixel(x, y, body if (x + y) % 3 != 0 else dark)
	# Legs
	for y in range(22, 28):
		img.set_pixel(14, y, dark)
		img.set_pixel(15, y, dark)
		img.set_pixel(17, y, dark)
		img.set_pixel(18, y, dark)
	# Feet
	img.set_pixel(13, 28, dark)
	img.set_pixel(14, 28, dark)
	img.set_pixel(18, 28, dark)
	img.set_pixel(19, 28, dark)

	_sprite.texture = ImageTexture.create_from_image(img)
	_sprite.centered = true
	_sprite.scale = ctx_scale
	add_child(_sprite)


## Slice the archetype sheet into a (direction, frame) cache.
## Returns true on success, false if asset missing/malformed.
func _try_load_archetype() -> bool:
	var path = HybridSpriteLoader.npc_overworld_path(sprite_archetype)
	_resolve_dir_to_row(path)
	_archetype_frame = HybridSpriteLoader.overworld_sheet_frame_size("overworld_npc_sheets", path.get_base_dir().get_file())
	var fw := _archetype_frame.x
	var fh := _archetype_frame.y
	if not ResourceLoader.exists(path):
		return false
	var tex = load(path) as Texture2D
	if not tex:
		# Same treatment as OverworldNPC's _try_load_archetype_sprite: the file EXISTS, so it was
		# meant to load, and silence hands the artist a chibi with no reason. Absence above stays
		# silent — guarded by `sprite_archetype != ""` with 0 of 7 overrides missing, so it can
		# only fire for an archetype whose sheet has not landed yet.
		push_warning("[WanderingNPC] '%s' exists at %s but did not load as a Texture2D — falling back to procedural" % [sprite_archetype, path])
		return false
	var img = tex.get_image()
	if not img or img.get_width() < fw * 4 or img.get_height() < fh * 4:
		push_warning("[WanderingNPC] '%s' sheet is %s, under the floor for a 4x4 grid of %dx%d frames — falling back to procedural" % [sprite_archetype, ("unreadable" if not img else "%dx%d" % [img.get_width(), img.get_height()]), fw, fh])
		return false
	# 4×4 grid, 32x32 frames. Sheet rows: 0=down, 1=left, 2=right, 3=up.
	for row in range(4):
		# Sample top-row opaque density from col-0 idle frame — one cheap
		# per-sheet check, applied per-direction at frame-swap time.
		var top_density := 0
		for x in range(fw):
			if img.get_pixel(x, row * fh).a > 0.5:
				top_density += 1
		_archetype_row_top_density[row] = top_density
		for col in range(4):
			var region = Rect2i(col * fw, row * fh, fw, fh)
			var frame_img = img.get_region(region)
			_archetype_frames["%d_%d" % [row, col]] = ImageTexture.create_from_image(frame_img)
	_registration = sheet_registration(img, _archetype_frame, {"walk_down": _dir_to_row[0], "walk_left": _dir_to_row[1], "walk_right": _dir_to_row[2], "walk_up": _dir_to_row[3]})
	return true


## OverworldPlayer.Direction -> Sprite.offset.x for a walk sheet: OverworldPlayer's own rule (mean bbox centre per row, anchored on walk_down), shared with OverworldNPC.
static func sheet_registration(img: Image, frame: Vector2i, rows: Dictionary) -> Dictionary:
	var row_centre: Dictionary = {}
	for name in rows:
		if not _NAME_TO_PLAYER_DIR.has(name):
			continue
		var row := int(rows[name])
		var sum := 0.0
		var n := 0
		for col in 4:
			var c := OverworldPlayer._bbox_centre_x(img.get_region(Rect2i(col * frame.x, row * frame.y, frame.x, frame.y)))
			if c >= 0.0:
				sum += c
				n += 1
		if n > 0:
			row_centre[_NAME_TO_PLAYER_DIR[name]] = sum / float(n)
	return OverworldPlayer._registration_offsets(row_centre)


## Pick the right (direction, frame) from the archetype cache and apply.
## Direction is derived from current motion (or last facing if paused).
func _update_archetype_frame() -> void:
	if _archetype_frames.is_empty():
		return
	var row: int = _dir_to_row[_current_dir] if _current_dir < _dir_to_row.size() else _current_dir
	var key = "%d_%d" % [row, _anim_frame % 4]
	if _archetype_frames.has(key):
		_sprite.texture = _archetype_frames[key]
		# Disable the procedural-path flip_h since archetype rows already
		# encode left/right separately.
		_sprite.flip_h = false
		# Heavy-top rows (head fills top of cell) — nudge down so the head
		# has headroom above the Mode 7 horizon and doesn't get clipped
		# by the viewport top. Belt-and-suspenders alongside the art fix
		# tracked by test_archetype_sheet_top_density_ratchet.
		var top: int = int(_archetype_row_top_density.get(row, 0))
		# A cell taller than 32px is lifted so the feet stand where a 32px walker's do
		_sprite.offset.y = (HEAVY_TOP_SPRITE_Y_OFFSET if top > HEAVY_TOP_DENSITY else 0.0) - (_archetype_frame.y - 32) / 2.0
		_sprite.offset.x = float(_registration.get(_DIR_TO_PLAYER_DIR[_current_dir], 0.0)) if _current_dir < 4 else 0.0


## Read the sheet's declared walk rows into the direction map. `_current_dir` is this file's own
## encoding (0=down, 1=left, 2=right, 3=up); the ROW each name sits on belongs to the sheet.
func _resolve_dir_to_row(path: String) -> void:
	var id := path.get_base_dir().get_file()
	var rows: Dictionary = HybridSpriteLoader.overworld_walk_rows("overworld_npc_sheets", id)
	_dir_to_row = PackedInt32Array([
		int(rows.get("walk_down", 0)), int(rows.get("walk_left", 1)),
		int(rows.get("walk_right", 2)), int(rows.get("walk_up", 3)),
	])


func _setup_collision() -> void:
	collision_layer = 4
	collision_mask = 2
	monitoring = true

	var col = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	# Collision radius matches context: 128 in open overworld (Mode 7
	# billboard scale), 40 in interiors (matches OverworldNPC interior
	# default). Without this scaling, village wanderers had a 128-radius
	# zone but only 1x sprite, so the player got "interaction available"
	# prompts from way too far away. Audit-fix 2026-05-04.
	var ctx_scale := _get_context_scale()
	if ctx_scale.x >= 2.0:
		shape.radius = InteractGeometry.NPC_TALK_RADIUS_MODE7
		col.scale = Vector2(1.0, InteractGeometry.MODE7_Y_STRETCH)  # Y-stretch: matches Mode 7 billboard Y:X ratio
	else:
		shape.radius = InteractGeometry.NPC_TALK_RADIUS
		col.scale = Vector2.ONE
	col.shape = shape
	col.position = Vector2(0, 0)
	add_child(col)


func _setup_label() -> void:
	_label = Label.new()
	_label.text = "%s: \"%s\"" % [npc_name, dialogue]
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = FLAT_LABEL_OFFSET
	_label.size = Vector2(200, 40)
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.9))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	_label.visible = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	## The authored box was narrower than many lines, and a longer text grew it to the RIGHT, off its owner.
	Mode7Prompt.centre_on_owner(_label)
	add_child(_label)


func _get_current_dialogue() -> String:
	if dialogue_hints.is_empty():
		return dialogue
	var best = dialogue
	for hint in dialogue_hints:
		var flag: String = hint.get("flag", "")
		# Tick 280: dual-namespace check (matches QuestLog._is_quest_flag_set).
		# Pre-fix only get_story_flag fired — every bare-name flag that
		# actually lives in game_constants ("chapter1_complete" →
		# "cutscene_flag_chapter1_complete") silently never matched, so
		# wanderer hints stayed on the default text forever.
		if flag == "" or _flag_set(flag):
			best = hint.get("text", dialogue)
	return best


func _flag_set(flag: String) -> bool:
	# Tick 336: delegate to GameState.is_story_flag_set (the canonical
	# dual-namespace helper added in tick 335). Pre-fix this file
	# duplicated the 3-way check inline; QuestLog and QuestTracker had
	# their own near-identical copies. Three copies meant three drift
	# surfaces — a future namespace addition (e.g. a 4th flag store)
	# would need to land in all three. Delegating to GameState
	# collapses the surface to one source of truth. Kept as a local
	# wrapper to preserve the existing call signature in this file.
	if GameState == null or not GameState.has_method("is_story_flag_set"):
		# Defensive fallback so a partial test harness without the helper
		# doesn't false-negative. Same 3-way check as pre-tick-336.
		return GameState.get_story_flag(flag) \
			or GameState.game_constants.get("cutscene_flag_" + flag, false) \
			or GameState.game_constants.get(flag, false)
	return GameState.is_story_flag_set(flag)


func _on_body_entered(body: Node2D) -> void:
	if body.has_method("set_can_move") or body.is_in_group("player"):
		_player_nearby = true
		PadCaptionRefresh.accept_prompt(_label, npc_name)
		_label.visible = true


func _on_body_exited(body: Node2D) -> void:
	if body.has_method("set_can_move") or body.is_in_group("player"):
		_player_nearby = false
		_label.visible = false


func _input(event: InputEvent) -> void:
	if not _player_nearby or _in_conversation:
		return
	# Zone-listener lock gate: this handler grabs ui_accept directly — mid-cutscene presses opened phantom dialogue over the scene (struktured 2026-07-11, SavePoint-class leak).
	var ilm_gate = get_tree().root.get_node_or_null("InputLockManager") if is_inside_tree() else null
	if ilm_gate and ilm_gate.is_locked():
		return
	# 2026-07-12: also gate on tutorial hints — a hint dismiss press near a wandering NPC would fire dialogue.
	if TutorialHint.is_any_active():
		return
	# Facing cone (ultracode audit defect #3) — same rule as OverworldNPC.
	var _pl = get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	if _pl is Node2D and not InteractGeometry.facing_allows(_pl, self):
		return

	if event.is_action_pressed("ui_accept"):
		# NPCs are a later sibling than doors, so this _input runs first. Consuming confirm while the player is standing in an entry means the door never opens.
		if _pl is Node2D and _door_owns_confirm(_pl as Node2D):
			return
		get_viewport().set_input_as_handled()
		# Defer conversation start to avoid await inside _input
		call_deferred("_start_conversation")


func _door_owns_confirm(player: Node2D) -> bool:
	if not is_inside_tree() or player.get_world_2d() == null:
		return false
	var query := PhysicsPointQueryParameters2D.new()
	query.position = player.global_position
	query.collide_with_areas = true
	query.collide_with_bodies = false
	query.collision_mask = InteractGeometry.LAYER_INTERACTABLE
	for hit in player.get_world_2d().direct_space_state.intersect_point(query):
		if _is_entry(hit.get("collider")):
			return true
	return false


func _is_entry(node: Node) -> bool:
	if node == null or node == self:
		return false
	if node is AreaTransition or node is VillageElevator:
		return true
	return node.has_method("interact") and node.has_signal("transition_triggered")


func _start_conversation() -> void:
	"""Open a proper dialogue box for this NPC."""
	if not is_inside_tree():
		return
	_in_conversation = true
	_label.visible = false

	var player = _get_player()

	# ── LLM-driven path: use DynamicConversation when LLMService is available
	# AND this wanderer is opt-in for dynamic dialogue. Per design doc :157,
	# only the showcase set takes this branch. Ambient wanderers default
	# `dynamic = false` and continue through the single-line NPCDialogue
	# pipeline below. ───────────────────────────────────────────────────────
	if dynamic and persona != "" and _llm_conversation_available():
		await _run_dynamic_conversation(player)
		_in_conversation = false
		if _player_nearby:
			PadCaptionRefresh.accept_prompt(_label, npc_name)
			_label.visible = true
		return

	# ── Static path: single-line NPCDialogue box. ──
	# Freeze player during conversation
	if player and player.has_method("set_can_move"):
		player.set_can_move(false)

	# Create NPCDialogue if needed
	if not _npc_dialogue or not is_instance_valid(_npc_dialogue):
		var NPCDialogueClass = load("res://src/cutscene/NPCDialogue.gd")
		_npc_dialogue = NPCDialogueClass.new()
		add_child(_npc_dialogue)

	var text = _get_current_dialogue()
	await _npc_dialogue.say(npc_name, text, dialogue_theme, dialogue_portrait)

	# Unfreeze player
	if player and player.has_method("set_can_move"):
		player.set_can_move(true)

	_in_conversation = false
	if _player_nearby:
		PadCaptionRefresh.accept_prompt(_label, npc_name)
		_label.visible = true


func _get_player() -> Node:
	"""Find the player node."""
	var players = get_tree().get_nodes_in_group("player")
	if players.size() > 0:
		return players[0]
	# Try MapSystem autoload (Engine.has_singleton is ALWAYS FALSE for autoloads
	# in Godot 4 — look up via the scene tree root).
	var ms: Node = get_node_or_null("/root/MapSystem")
	if ms != null and ms.has_method("get_player"):
		return ms.get_player()
	return null


func _llm_conversation_available() -> bool:
	"""Returns true when LLMService is present and reporting availability."""
	var svc: Node = get_node_or_null("/root/LLMService")
	return svc != null and svc.is_available()


func _run_dynamic_conversation(player: Node) -> void:
	"""Spin up (or reuse) a DynamicConversation and run a full LLM-driven exchange."""
	if not _dynamic_conv or not is_instance_valid(_dynamic_conv):
		_dynamic_conv = DynamicConversation.new()
		_dynamic_conv.name = "DynamicConversation"
		add_child(_dynamic_conv)

	# Resolve EventLog from the GameState autoload via the scene tree root
	# (Engine.has_singleton is ALWAYS FALSE for autoloads in Godot 4).
	var event_log: EventLog = null
	var gs: Node = get_node_or_null("/root/GameState")
	if gs != null and "event_log" in gs:
		event_log = gs.event_log

	# Resolve location name from parent scene.
	var location: String = _resolve_location_name()

	# WanderingNPCs have a single dialogue line — wrap it as the fallback array.
	var fallback_lines: Array = [_get_current_dialogue()]

	# Use the authored @export persona directly. The caller (`_start_conversation`)
	# already gated on `dynamic and persona != ""`, so the fake-persona
	# derivation from dialogue_theme is no longer needed (and was misleading
	# anyway — dialogue_theme is a portrait key, not a character description).
	# Wanderers author no npc_id and no quest bucket; the name slug is the reward identity.
	_dynamic_conv.setup(npc_name, persona, location, event_log, fallback_lines, [], [],
		ConversationRewards.resolve_npc_id("", npc_name), "")
	# The same face and theme as this wanderer's scripted line (_start_conversation's say()).
	_dynamic_conv.portrait_key = dialogue_portrait
	_dynamic_conv.theme_key = dialogue_theme
	await _dynamic_conv.run(player)


func _resolve_location_name() -> String:
	var p = get_parent()
	if p:
		var n: String = p.name
		if n != "" and n != "Node":
			return n
		var gp = p.get_parent()
		if gp:
			var gn: String = gp.name
			if gn != "" and gn != "Node":
				return gn
	return "Unknown Land"
