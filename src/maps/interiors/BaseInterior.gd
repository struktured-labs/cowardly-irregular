extends Node2D
class_name BaseInterior

## BaseInterior — shared scaffold for village interior scenes.
##
## Mirrors BaseVillage's role for villages: provides standard tilemap
## setup, player + camera + controller wiring, spawn-point helpers,
## pause/resume — so a concrete interior becomes "the data and the
## payload NPCs" rather than "200 lines of GDScript boilerplate".
##
## Concrete subclasses override the virtual hooks below. The hooks are
## intentionally minimal — overriding _setup_decorations / _setup_npcs /
## _setup_transitions is enough for most interiors. Tavern's dancer +
## piano kept their bespoke logic because they're far enough from the
## generic case that abstraction would obscure them.

signal transition_triggered(target_map: String, target_spawn: String)
signal area_transition(target_map: String, target_spawn: String)
signal battle_triggered(enemies: Array)

const TILE_SIZE: int = 32

var tilemap: TileMapLayer
var player: Node2D
var camera: Camera2D
var npcs: Node2D
var transitions: Node2D
var decorations: Node2D
var controller: Node

var spawn_points: Dictionary = {}
## Where the exit door stands once centred on its gap, in px; NAN until then. You arrive there, not at the authored cell beside it (#1255).
var _arrival_x: float = NAN


func _ready() -> void:
	# Interiors are never Mode 7 — clear the static so the overworld boost cannot leak in.
	Mode7Overlay.is_active = false
	Mode7Overlay.camera_angle = 0.0  # Defense-in-depth: OverworldPlayer reads this UNCONDITIONALLY, so a leaked non-zero angle would rotate interior movement.
	_init_spawn_points()
	_setup_tilemap()
	_setup_decorations()
	_setup_npcs()
	## Before the sweep by design: an examine is placed like an NPC, so the furniture/wall sweep
	## relocates it on the same code path rather than through a second resolver of its own.
	_place_authored_examines()
	_validate_placements()
	_setup_transitions()
	_centre_exits_on_their_gaps()
	_setup_player()
	_setup_camera()
	_setup_controller()
	InteriorWalls.build(self, _get_layout(), _get_solid_glyphs())
	var music_track := _get_music_track()
	if music_track != "" and SoundManager:
		SoundManager.play_area_music(music_track, 0.0, _get_music_home_area())
	var ambient_key := _get_ambient_key()
	if ambient_key != "" and SoundManager and SoundManager.has_method("play_ambient"):
		SoundManager.play_ambient(ambient_key)
	_maybe_apply_night_modulation()
	BrightWords.watch(self, self)  # the chapel, the library and others dim themselves, whatever the hour


func _exit_tree() -> void:
	# Stop the room loop so it doesn't leak into the next scene.
	if _get_ambient_key() != "" and SoundManager and SoundManager.has_method("stop_ambient"):
		SoundManager.stop_ambient()


## Virtual: subclass returns an ambient-loop key (e.g. "ambient_chapel"); "" = no room ambience.
## Resolved MUSIC-manifest-first since 2026-09-16, sfx second — a key in both stores now plays
## the authored bed rather than the sting.
func _get_ambient_key() -> String:
	return ""


## Virtual: subclass returns the map_id for this interior (e.g.
## "harmonia_chapel"). Used by controller.set_area_config and any
## save/load hook that wants to identify the room.
func _get_area_id() -> String:
	return "interior"


## Virtual: subclass returns the human label (e.g. "Chapel"). Surfaced
## in debug overlays + future signage; safe to leave default.
func _get_display_name() -> String:
	return "Interior"


## Virtual: subclass returns the map width (tiles).
func _get_map_width() -> int:
	return 14


## Virtual: subclass returns the map height (tiles).
func _get_map_height() -> int:
	return 10


## Virtual: subclass returns the layout strings array — one string per
## row, each row exactly _get_map_width() chars long. 'W' = wall, any
## other char = floor. Default is an empty 14x10 room.
func _get_layout() -> Array:
	var w := _get_map_width()
	var h := _get_map_height()
	var rows: Array = []
	for y in range(h):
		var s := ""
		for x in range(w):
			if y == 0 or y == h - 1 or x == 0 or x == w - 1:
				s += "W"
			else:
				s += "."
		rows.append(s)
	return rows


## Virtual: layout glyphs that are furniture the player cannot walk through (its 'W' cells always are). Default: none.
func _get_solid_glyphs() -> String:
	return ""


## Virtual: subclass populates spawn_points (entrance + any internal
## landmarks). Called before everything else so transitions / NPCs can
## reference spawn positions.
func _init_spawn_points() -> void:
	spawn_points["entrance"] = Vector2(_get_map_width() / 2, _get_map_height() - 2)


## Virtual: subclass returns a SoundManager music key (e.g. "village",
## "cave"). Empty string = no music change.
func _get_music_track() -> String:
	return "village"


## Virtual: the AREA id of the village this room is inside, or "" when it has no single one.
##
## ⛔ ONLY A COLD START USES IT. An unauthored `interior_` key INHERITS the bed already playing, which
## is correct every time the player walked through the door — and a save loaded INSIDE the room has
## nothing to inherit, so SoundManager degraded by WORLD and the same room had two beds. This is the
## fact SoundManager cannot derive: it receives `interior_chapel`, never `harmonia_chapel`.
##
## "" is right for Inn and Shop, which are reused across villages and have no single owner.
## The Dancing Lantern is Harmonia-only and names its home from TavernInterior, not this hook.
func _get_music_home_area() -> String:
	return ""


## Virtual: subclass draws its floor tile palette. Default = plain
## stone gray.
func _draw_floor_tile(image: Image) -> void:
	var stone = Color(0.55, 0.55, 0.58)
	var stone_dark = Color(0.42, 0.42, 0.46)
	for y in range(TILE_SIZE):
		for x in range(TILE_SIZE):
			var seam = (x % 8 == 0) or (y % 8 == 0)
			image.set_pixel(x, y, stone_dark if seam else stone)


## Virtual: subclass draws its wall tile palette. Default = plain
## stone brick.
func _draw_wall_tile(image: Image) -> void:
	var stone = Color(0.38, 0.36, 0.42)
	var stone_light = Color(0.50, 0.48, 0.54)
	var mortar = Color(0.62, 0.60, 0.55)
	for y in range(TILE_SIZE):
		for x in range(TILE_SIZE):
			var row = y / 10
			var offset = 10 if row % 2 == 0 else 0
			var in_mortar_h = y % 10 == 0
			var in_mortar_v = (x + offset) % 20 == 0
			if in_mortar_h or in_mortar_v:
				image.set_pixel(x, y, mortar)
			else:
				image.set_pixel(x, y, stone_light if (x + y) % 11 == 0 else stone)


## Virtual: subclass instantiates decorations (altar, pews, shelves).
## Default = nothing.
func _setup_decorations() -> void:
	decorations = Node2D.new()
	decorations.name = "Decorations"
	add_child(decorations)
	InteriorArt.back_wall(decorations, _get_area_id(), _get_map_width())


## Virtual: subclass instantiates NPCs. Default = nothing.
func _setup_npcs() -> void:
	npcs = Node2D.new()
	npcs.name = "NPCs"
	add_child(npcs)


## A door typed half a tile off stood beside its gap: the mat lay on the wall and half the opening did not let you out.
func _centre_exits_on_their_gaps() -> void:
	var layout: Array = _get_layout()
	if layout.is_empty() or transitions == null:
		return
	var y: int = layout.size() - 1
	var entrance: Variant = spawn_points.get("entrance")
	var nearest: Node2D = null
	var was_off: float = INF
	for door in transitions.get_children():
		if not (door is AreaTransition) or floori(door.position.y / TILE_SIZE) != y:
			continue
		if entrance is Vector2 and absf(door.position.x - (entrance as Vector2).x * TILE_SIZE) < was_off:
			was_off = absf(door.position.x - (entrance as Vector2).x * TILE_SIZE)
			nearest = door
		var gap := gap_nearest(str(layout[y]), door.position.x / TILE_SIZE)
		if gap != Vector2i(-1, -1):
			door.position.x = (gap.x + gap.y + 1) * TILE_SIZE / 2.0
	## The examines are placed from the authored entrance, so it stays; only where the player arrives follows the door.
	if nearest != null:
		_arrival_x = nearest.position.x


## Where `spawn_name` puts the player, in px. The entrance is straight above the door you came through.
func arrival_px(spawn_name: String) -> Vector2:
	var at: Vector2 = spawn_points.get(spawn_name, Vector2(_get_map_width() / 2, _get_map_height() - 2)) * TILE_SIZE
	if spawn_name == "entrance" and not is_nan(_arrival_x):
		at.x = _arrival_x
	return at


## First and last cell of the opening in a wall row nearest to `x` (in tiles); (-1, -1) when the row has none.
static func gap_nearest(row: String, x: float) -> Vector2i:
	var best := Vector2i(-1, -1)
	var away := INF
	var start := -1
	for i in row.length() + 1:
		var open: bool = i < row.length() and row[i] != "W"
		if open and start < 0:
			start = i
		elif not open and start >= 0:
			var off: float = absf((start + i) / 2.0 - x)
			if off < away:
				away = off
				best = Vector2i(start, i - 1)
			start = -1
	return best


## Virtual: subclass adds AreaTransition nodes. Default = nothing.
## Most interiors override this to add the exit door.
func _setup_transitions() -> void:
	transitions = Node2D.new()
	transitions.name = "Transitions"
	add_child(transitions)


## Standard tilemap setup — uses the virtual draw + layout hooks.
func _setup_tilemap() -> void:
	tilemap = TileMapLayer.new()
	tilemap.name = "TileMapLayer"
	add_child(tilemap)

	var tileset = TileSet.new()
	tileset.tile_size = Vector2i(TILE_SIZE, TILE_SIZE)

	var floor_source := InteriorArt.source(InteriorArt.tile("floor", _get_area_id(), _draw_floor_tile))
	tileset.add_source(floor_source, 0)

	var wall_source := InteriorArt.source(InteriorArt.tile("wall", _get_area_id(), _draw_wall_tile))
	tileset.add_source(wall_source, 1)

	tilemap.tile_set = tileset

	var layout: Array = _get_layout()
	var w := _get_map_width()
	var h := _get_map_height()
	for y in range(h):
		var row: String = str(layout[y]) if y < layout.size() else ""
		for x in range(w):
			var ch: String = row[x] if x < row.length() else "W"
			if ch == "W":
				tilemap.set_cell(Vector2i(x, y), 1, InteriorArt.cell_in(tilemap, 1, Vector2i(x, y)))
			else:
				tilemap.set_cell(Vector2i(x, y), 0, InteriorArt.cell_in(tilemap, 0, Vector2i(x, y)))


## Standard player setup. Interior = slower movement speed (matches
## TavernInterior + BaseVillage:202).
func _setup_player() -> void:
	var PlayerScript = load("res://src/exploration/OverworldPlayer.gd")
	if not PlayerScript:
		return
	player = PlayerScript.new()
	player.position = arrival_px("entrance")
	player._is_interior = true
	add_child(player)


## Standard camera setup — interior zoom + clamped to room bounds.
func _setup_camera() -> void:
	camera = Camera2D.new()
	camera.name = "Camera2D"
	camera.zoom = Vector2(2.5, 2.5)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 8.0
	## A room smaller than the screen sits centred, walled on every side, instead of pinned left with the void beside it.
	var room := Vector2(_get_map_width() * TILE_SIZE, _get_map_height() * TILE_SIZE)
	var spill: Vector2i = BaseVillage.camera_spill(room, camera.zoom)
	_wall_past_the_room(spill)
	camera.limit_left = -spill.x
	camera.limit_top = -spill.y
	camera.limit_right = int(room.x) + spill.x
	camera.limit_bottom = int(room.y) + spill.y
	if player:
		player.add_child(camera)
	else:
		add_child(camera)
		camera.position = Vector2(_get_map_width() * TILE_SIZE / 2, _get_map_height() * TILE_SIZE / 2)


## Lays the room's own wall tile over the spill, so what the camera shows past the room is masonry and not the void.
func _wall_past_the_room(spill: Vector2i) -> void:
	if tilemap == null or spill == Vector2i.ZERO:
		return
	var w := _get_map_width()
	var h := _get_map_height()
	var pad := Vector2i(ceili(float(spill.x) / TILE_SIZE), ceili(float(spill.y) / TILE_SIZE))
	for y in range(-pad.y, h + pad.y):
		for x in range(-pad.x, w + pad.x):
			if x >= 0 and x < w and y >= 0 and y < h:
				continue
			tilemap.set_cell(Vector2i(x, y), 1, InteriorArt.cell_in(tilemap, 1, Vector2i(x, y)))


## Standard controller setup. set_area_config marks the interior as
## safe (no random encounters) since interiors aren't currently a
## battleable area.
func _setup_controller() -> void:
	var ControllerScript = load("res://src/exploration/OverworldController.gd")
	if not (ControllerScript and player):
		return
	controller = ControllerScript.new()
	controller.name = "OverworldController"
	add_child(controller)
	if controller.has_method("set_player"):
		controller.set_player(player)
	if controller.has_method("set_area_config"):
		controller.set_area_config(_get_area_id(), true, 0.0, [])


## Interior scripted fights parent-walk for this relay. The signal alone never started the battle.
func _on_battle_triggered(enemies: Array) -> void:
	battle_triggered.emit(enemies)


## Shared helper for transition_triggered → both signals. Subclasses
## connect their AreaTransition's transition_triggered to this.
func _on_exit_triggered(target_map: String, target_spawn: String) -> void:
	transition_triggered.emit(target_map, target_spawn)
	area_transition.emit(target_map, target_spawn)


func spawn_player_at(spawn_name: String) -> void:
	if spawn_points.has(spawn_name) and player:
		player.position = arrival_px(spawn_name)


## OverworldMenu (GameLoop._open_overworld_menu) calls these to
## suspend / resume player movement + transitions while a submenu is
## open. Without them, opening Equipment from an interior could leak
## the exit-door transition while the equipment UI is up.
func pause() -> void:
	if controller and controller.has_method("pause_exploration"):
		controller.pause_exploration()


func resume() -> void:
	if controller and controller.has_method("resume_exploration"):
		controller.resume_exploration()


## GameLoop applies the party leader through this. A room without it keeps the default fighter after a swap or a door.
func set_player_job(job_name: String) -> void:
	if player:
		player.set_job(job_name)


## Same call villages and caves already answer. Carries the leader's job and colors, including a KO'd or permakilled leader.
func set_player_appearance(leader) -> void:
	if player and player.has_method("set_appearance_from_leader"):
		player.set_appearance_from_leader(leader)


## Suggested night-lighting tint (msg 2643 struktured-ack-pending). Cool
## slight-darkening tint composed on top of any subclass ambient — reads
## as "lamps are on but the room is quieter." Value awaits struktured's
## ruling; the whole path is inert until the ack toggle flips.
const NIGHT_INTERIOR_TINT: Color = Color(0.78, 0.82, 0.95)


## Night lighting hook — same forward-compat + ack-gate pattern as the
## OverworldController night encounter multiplier (PR #151):
##   • Reads gs.game_constants["day_night_interior_lighting"] (default
##     false), so the whole path stays inert until struktured flips it.
##   • has_method-guards gs.is_night() so this stays a no-op until
##     cowir-main's canonical GameState day-phase API lands (msg 2659).
##   • Adds a subtle cool CanvasModulate child at night. Subclasses that
##     want fancier behavior (per-lamp glow bloom, dawn/dusk gradients)
##     can override this method — call super first to get the ack-gate.
func _maybe_apply_night_modulation() -> void:
	var gs := get_node_or_null("/root/GameState")
	if gs == null:
		return
	if not bool(gs.game_constants.get("day_night_interior_lighting", false)):
		return
	if not gs.has_method("is_night") or not gs.is_night():
		return
	var night := CanvasModulate.new()
	night.name = "NightTint"
	night.color = NIGHT_INTERIOR_TINT
	add_child(night)


## Placement-collision sweep — thin wrapper over the shared
## InteriorPlacementSweep utility so BaseInterior descendants AND the
## three legacy Node2D-direct interiors (InnInterior, ShopInterior,
## TavernInterior) all share the same code path (struktured msg 2764).
func _validate_placements() -> void:
	InteriorPlacementSweep.sweep(self, npcs, decorations, _get_layout(), _get_area_id())
	InteriorStroll.assign.call_deferred(self, npcs, decorations, _get_layout())


## ---- Authored examines (data/examine_texts.json) ----

## Villages, Castle Harmonia, AssemblyCore and the W6 overworld each read this pack; interiors did
## not, so a row keyed to a room could be authored and reach nobody. The contract is BaseVillage's:
## `scene` == the interior's own `_get_area_id()`, an offset table, and a `push_warning` plus a
## guard when a row has no offset.
##
## 🔑 OFFSETS FROM `spawn_points["entrance"]` — THE DOOR THE PLAYER ACTUALLY WALKS THROUGH, which in
## an interior is an AUTHORED ABSOLUTE rather than a derived one. `_init_spawn_points` below computes
## `(width / 2, height - 2)`, and I first argued the anchor was safe because of that; @cowir-story
## measured that ALL 27 rooms override it with a hardcoded cell, so the derivation is reached by none
## of them — chapel 18x13 derives (9,11) and authors (8,11), library (10,12) vs (9,12). So the honest
## reason is narrower: an offset is relative to the door, which is the one cell a room's author is
## certainly thinking about, and the entrance moves with any re-author of the door. It is NOT
## immune to a re-authored grid that leaves the spawn behind — `test_an_interior_reads_its_own_
## examines` pins every room's entrance as walkable in its own layout, because that is the failure
## this anchor can actually have.
const _EXAMINE_OFFSETS := {
	## cowir-story 2026-10-13 — two rows each for the first FIVE W1 rooms a player enters.
	## Offsets run UP and SIDEWAYS from the door: y+1 is the entrance row itself, and a blocked
	## cell is relocated by InteriorPlacementSweep with a warning rather than placed silently.
	## harmonia_cartographer (2026-12-23): the drafts and the table; its Living Map already speaks the crystal count.
	"cartographer_rejected_drafts": Vector2i(-3, -1),
	"cartographer_drawing_table": Vector2i(2, -1),
	## blacksmith_interior
	"blacksmith_order_board": Vector2i(-4, -2),
	"blacksmith_quench_barrel": Vector2i(4, -2),
	## brasston_redundancy_archive: the index stands at the drawer wall, right of the door, clear of Shelf 7 and the shelves.
	"brasston_redundancy_index": Vector2i(5, -3),
	## harmonia_chapel
	"harmonia_chapel_ledger": Vector2i(3, -1),
	"harmonia_chapel_requests": Vector2i(-3, -2),
	## harmonia_library
	## (-3,-2) is cell (6,10) and a decoration sits there — the sweep relocated it to (5,10) at
	## runtime, which test_every_npc_stands_where_it_is_authored correctly refuses. Authored where
	## it stands instead of leaning on the relocation.
	"harmonia_library_catalog": Vector2i(-4, -2),
	"harmonia_library_returns": Vector2i(3, -1),
	## scriptura_bookshop
	"scriptura_bookshop_bookmark": Vector2i(-3, -2),
	"scriptura_bookshop_curtain": Vector2i(2, -2),
	## scriptura_guild
	"scriptura_guild_edicts": Vector2i(-3, -2),
	"scriptura_guild_orrery": Vector2i(3, -2),
}

const _EXAMINE_PACK := "res://data/examine_texts.json"

## ⛔ `BaseInterior._get_area_id()` RETURNS THIS, so a room that forgets to override it would match
## every row keyed to the default and silently serve another room's prose — the two-sources-one-
## surface class. It is also the one interior id outside the 63-id union
## `test_an_examine_names_a_real_map` judges against, so no legitimate row can carry it.
const _EXAMINE_SCENE_DEFAULT := "interior"


## ⚠️ THE TABLE IS REACHED THROUGH THIS, NOT READ DIRECTLY, so a subclass naming its own offsets is
## actually consulted. BaseVillage gates on `_EXAMINE_OFFSETS.has(id)` while its comment invites
## subclasses to override `_examine_offset_for` — a const resolves in the base scope, so that
## override can never be reached for a row the base table lacks. Harmless there today (every
## shipped row is in the base table) and reported, not fixed from here.
func _examine_offsets() -> Dictionary:
	return _EXAMINE_OFFSETS


func _examine_offset_for(examine_id: String) -> Vector2i:
	return _examine_offsets().get(examine_id, Vector2i.ZERO)


## Only this room's rows, so a pack-wide key change cannot pull another scene's text in.
func _load_examine_pack() -> Dictionary:
	if not FileAccess.file_exists(_EXAMINE_PACK):
		push_warning("[%s] %s is missing — the room keeps its other props" % [_get_area_id(), _EXAMINE_PACK])
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(_EXAMINE_PACK))
	if not (parsed is Dictionary):
		push_warning("[%s] %s did not parse" % [_get_area_id(), _EXAMINE_PACK])
		return {}
	return _rows_for_this_scene((parsed as Dictionary).get("examines", {}))


## ⛔ SEPARATE FROM THE FILE READ BECAUSE THE DEFAULT-ID REFUSAL IS OTHERWISE UNTESTABLE, and I only
## found that by mutating it: deleting the refusal left the arm GREEN, because no shipped row carries
## `scene: "interior"` — `test_an_examine_names_a_real_map` forbids it — so `{}` came from the
## ordinary filter and said nothing about the refusal. A guard whose only failing input cannot exist
## in the data is not a guard. Driving THIS with a synthetic row makes it one.
func _rows_for_this_scene(all: Dictionary) -> Dictionary:
	var scene_id := _get_area_id()
	if scene_id == _EXAMINE_SCENE_DEFAULT:
		if not all.is_empty():
			push_warning("[%s] a room left _get_area_id() at the default, so it claims no rows" % scene_id)
		return {}
	var mine: Dictionary = {}
	for k in all.keys():
		var e = all[k]
		if e is Dictionary and str((e as Dictionary).get("scene", "")) == scene_id:
			mine[str(k)] = e
	return mine


## Cell-CENTRED, and that is load-bearing rather than tidy: a 28px readable parked on a cell CORNER
## sits 24px off every axis-aligned probe, so it draws and cannot be pressed (BaseVillage:869).
func _examine_px(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * TILE_SIZE + TILE_SIZE / 2, cell.y * TILE_SIZE + TILE_SIZE / 2)


func _place_authored_examines() -> void:
	_place_examines(_load_examine_pack())


## Separate from the file read so a guard can drive it with a synthetic pack — the shipped data has
## no interior rows yet, and a guard that waits for content is a guard that is never exercised.
## Returns the number placed. A row with no text or no offset is SKIPPED WITH A WARNING rather than
## placed: a readable with no text advertises a read it cannot give, which is the mute-interactable
## class, and a row with no offset has no cell to be at.
func _place_examines(authored: Dictionary) -> int:
	if authored.is_empty() or npcs == null:
		return 0
	var scene_id := _get_area_id()
	var offsets: Dictionary = _examine_offsets()
	var entrance: Vector2 = spawn_points.get("entrance", Vector2(_get_map_width() / 2, _get_map_height() - 2))
	var taken: Array = _occupied_interact_cells()
	var placed := 0
	for examine_id in authored.keys():
		var entry = authored[examine_id]
		if not (entry is Dictionary):
			push_warning("[%s] examine '%s' is not a row" % [scene_id, examine_id])
			continue
		var text: String = str((entry as Dictionary).get("text", ""))
		if text == "":
			push_warning("[%s] examine '%s' is authored with no text" % [scene_id, examine_id])
			continue
		if not offsets.has(examine_id):
			push_warning("[%s] examine '%s' has no offset, so it has no cell" % [scene_id, examine_id])
			continue
		var want := Vector2i(entrance) + _examine_offset_for(str(examine_id))
		var cell := _resolve_examine_cell(want, taken)
		if cell.x < 0:
			push_warning("[%s] examine '%s' found no free walkable cell near %s" % [
				scene_id, examine_id, str(want)])
			continue
		taken.append(cell)
		var prop := ReadableProp.new()
		prop.name = "Examine_" + str(examine_id)
		prop.position = _examine_px(cell)
		prop.setup(str((entry as Dictionary).get("name", "Examine")), func(): return [ReadableProp.text_now(entry)])
		npcs.add_child(prop)
		placed += 1
	return placed

## ⛔ I SHIPPED THIS LOADER WITHOUT THIS AND IT WAS A REAL HOLE. The readable is added to `npcs`
## AFTER `_setup_npcs`, so an offset landing on an NPC's cell stacked on it — and the placement sweep
## does NOT rescue that: `_is_position_clear` answers about walls and furniture, never about who is
## already standing there, so two nodes on one ALREADY-CLEAR cell both pass and neither moves.
## Interaction is nearest-by-anchor and identical anchors never tie in the loser's favour, so one of
## the two becomes unreachable while the sprites simply overlap on screen.
##
## ✅ AND THE DIRECTION IS THE 2026-10-12 RULING'S, NOT MY OWN PREFERENCE. cowir-main REJECTED
## teaching the sweep to avoid the occupant, because moving an NPC trades a loud authoring error for
## a silent content change (`test_a_relocation_says_when_the_cell_is_taken`'s header). So the sweep
## is untouched: the EXAMINE steps aside, because its cell is DERIVED from an offset, while an NPC's
## is authored. That is exactly what BaseVillage already does with the same two helpers — this is
## the interior half catching up, not a new policy.
func _occupied_interact_cells() -> Array:
	## ⛔ I WROTE THIS AS `npcs.get_children()` THREE HOURS AGO, COPYING BaseVillage, AND IT IS THE
	## SAME BLINDNESS IN BOTH: an interior's DOORS live under `transitions`, not `npcs`, so the scan
	## that exists to stop an examine landing on a contested cell could not see the exits. A village's
	## save crystal is parented to the scene root and was invisible the same way — measured as ten
	## real press contests across three villages.
	return InteractGeometry.occupied_cells(self, float(TILE_SIZE))


## Nearest walkable, unoccupied cell to `want`; `want` itself when it is already good, and
## Vector2i(-1, -1) when nothing within the radius works. Radius 2 rather than BaseVillage's 4: a
## village square absorbs "a few cells off", and in a 20x16 room four cells is a quarter of the map.
const _EXAMINE_SEARCH_RADIUS: int = 2


func _resolve_examine_cell(want: Vector2i, taken: Array) -> Vector2i:
	var layout: Array = _get_layout()
	for r in range(0, _EXAMINE_SEARCH_RADIUS + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if max(abs(dx), abs(dy)) != r:
					continue
				var c := want + Vector2i(dx, dy)
				if c.x < 0 or c.y < 0 or c in taken:
					continue
				if InteriorPlacementSweep._is_cell_walkable(c, layout):
					return c
	return Vector2i(-1, -1)
