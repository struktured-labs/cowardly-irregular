class_name InteractGeometry
extends RefCounted
## THE interaction-geometry contract (struktured ultracode 2026-07-18: "object
## detection is still terrible... evaluate it as a whole"). Every radius, box,
## and offset the interaction system uses lives HERE — call sites reference
## these names, tests pin the values, and a feel change is one edit.
## (pin) = locked by an existing test; change value and test together.

const TILE := 32.0

# -- Player anchor --
const PLAYER_FEET_OFFSET := Vector2.ZERO  # body origin (CharacterBody2D); visual feet sit PLAYER_VISUAL_FEET_OFFSET below
const PLAYER_VISUAL_FEET_OFFSET := Vector2(0, 16)  # 32px Sprite2D is centered, feet at the bottom row
const PLAYER_TOUCH_RADIUS := 12.0  # standing-on-top waives the facing cone
const BODY_HALF := TILE * 0.5  # tight body for point-like interactables (chests, NPCs, signs, crystals)

# -- Press reach (one shared rule for every interactable) --
# Adjacent = within half a tile of the target's BODY edge (not the grab zone) AND facing it.
# A 40px/80px facing probe landing inside a 40–128px grab circle let a chest open from
# more than a body length away (struktured 2026-12-01). The probe constants stay as the
# old names for source-pin tests but are no longer the press dispatch.
## A target counts as ahead when its anchor is this far along the facing; less is underfoot.
const PRESS_AHEAD_MIN_PX := 4.0
const INTERACT_EDGE_REACH := TILE * 0.5  # 16px — about half a tile; a body-length gap is too far
const PROBE_REACH_FLAT := 40.0  # historical; press dispatch no longer offsets a point query by this
const PROBE_REACH_MODE7 := 80.0  # historical; see INTERACT_EDGE_REACH
const GROUP_FALLBACK_RADIUS := 40.0  # historical upper bound; press_target filters by in_reach

# -- Player collision (feet-based; visual feet at +16 must not wade) --
const PLAYER_COLLISION_RADIUS := 6.0  # covers the boots, still << a 32px corridor
const PLAYER_COLLISION_OFFSET := Vector2(0, 8)  # bottom at y=14, ~2px shy of the visual feet

# -- Class A: NPC talk --
const NPC_TALK_RADIUS := 44.0  # cardinal-adjacent (32px) in, diagonal (45.25px) out — geometry excludes diagonal talk
const NPC_TALK_RADIUS_MODE7 := 128.0  # (pin) test_overworld_npc_collision_layer_regression
const FACING_COS_MIN := 0.5  # ±60° cone, class A only

# -- Class B: grab zones --
const CHEST_GRAB_RADIUS_FLAT := 40.0  # (pin) ruling 2026-07-11 — do not re-litigate
const CHEST_GRAB_RADIUS_MODE7 := 128.0  # (pin)
const SAVE_RADIUS := 48.0  # ruling 2026-07-11; Y-stretch is Mode-7-conditional
const SIGNPOST_RADIUS_FLAT := 48.0  # was 128 unconditional — a 4-tile label zone in flat villages
const SIGNPOST_RADIUS_MODE7 := 128.0
## A ReadableProp carries no sprite of its own — it is a hotspot on something visible — so it is
## signpost-class: static, pressed from a standing distance, no facing cone. Its zone lived PRIVATELY
## in ReadableProp as an unconditional 28x28 box, the one interactable class that never learned Mode 7.
## A 28px box under an 80px facing probe is a 28px window at exactly arm's length; in a Mode 7 world
## the press lands on nothing. Invisible while the only consumer was a flat village.
const READABLE_BOX_FLAT := Vector2(28.0, 28.0)  # (pin) Phil's notebook sits beside Phil — a wider flat box steals his press
const READABLE_RADIUS_MODE7 := SIGNPOST_RADIUS_MODE7  # same object class, so the two must not drift apart

# -- Class C: press-doors / transitions --
const BUILDING_ENTRY_BOX := Vector2(64, 96)  # shop/inn 2026-07-13 fix; VillageBar adopts
const BUILDING_ENTRY_OFFSET := Vector2(0, 48)
const INTERIOR_EXIT_BOX := Vector2(64, 32)  # (pin) every shipping interior exit; changing it moves all of them
const ENTRANCE_BOX_FLAT := Vector2(64, 64)  # replaces the 32x32 stand-on-the-exact-tile portals
const ENTRANCE_BOX_MODE7 := Vector2(64, 192)  # the proven W1 recipe (2x6 tiles)

## THE Mode 7 ground displacement — MEASURED, not hand-tuned (PR #171, msg 2830).
## mode7.gdshader warps terrain as a post-process (source_v = ground_y +
## near_scale*ln(uv.y - horizon)) but the player is drawn on the overlay
## SCREEN-LOCKED at row 0.75. At that row the shader samples source row
## 260.5px while the player's body renders at 380.0px — so terrain pixels
## under the player's feet belong to tiles 140.6 world px north of them
## (119.5 source-px / 0.85 Mode 7 zoom) = 4.39 tiles. That predicted
## struktured's "standing 4 tiles inside the water" screenshot to the tile.
##
## A constant is valid against a LOGARITHMIC warp only because the player
## never leaves screen row 0.75 — the displacement *at the player* is the
## same number on every map, verified across all six world presets. If the
## player ever becomes free-moving in screen space this dies;
## test_mode7_terrain_displacement_regression pins that assumption.
##
## EVERY Mode 7 world-vs-visual compensation derives from this one value —
## trigger geometry and terrain collision must agree with EACH OTHER more
## than either must be "true" (cowir-main ruling msg 2947: a player whose
## feet block at one line and whose door-presses register at another feels
## worse than either error alone, because inconsistency is unlearnable
## while a uniform offset is adapted to in minutes). One const, two
## consumers — so the MAGNITUDE cannot drift. It does NOT make them agree:
## the consumers apply OPPOSITE SIGNS and sit 281.2px apart. See below.
const MODE7_GROUND_DISPLACEMENT_PX := 140.6

## Was a hand-tuned -96.0 — right direction, a third short of the measurement.
## THE SIGN IS OPPOSITE to the terrain consumer (Mode7Overlay applies +GROUND to the
## collider clone), so terrain and triggers are 2x140.6 apart. That -96.0 playtest
## predates the collider split by 7 days and was tuned when terrain still collided on
## the authored layer, so it is not evidence about the current pair.
## MEASURED COST of the negative sign, 2026-08-15: any trigger anchored within ~140px
## of a map's TOP edge is pushed off the map entirely. Three were — W3's back portal
## and the W4->W5 and W5->W6 forward portals, all standable-cell-count 0, all fixed by
## anchoring one ENTRANCE_BOX_MODE7.y south first. Bottom-edge anchors are unaffected,
## which is why 13 of 16 sites are fine and nothing at the call site distinguishes them.
## test_transition_reachability_regression measures this; do not re-derive it by hand.
const MODE7_TRIGGER_Y_OFFSET := -MODE7_GROUND_DISPLACEMENT_PX


## 🐛 YOU ARRIVED STANDING IN THE TRIGGER THAT SENDS YOU BACK, on 3 of 4 world transitions.
## Measured 2026-10-14: the triggers carry MODE7_TRIGGER_Y_OFFSET and the PLAYER does not —
## `spawn_player_at` is a bare `player.teleport(spawn_points[name])` — so an arrival authored near
## its own return portal lands inside a 192 px box that was shifted 140.6 px north of its anchor.
##
##     W2 -> W3 Steampunk   arrival (2608, 112)   box y  67.4 ..  259.4   INSIDE
##     W4 -> W5 Futuristic  arrival (2608, 3856)  box y 3811.4 .. 4003.4  INSIDE
##     W5 -> W6 Abstract    arrival (1232, 2064)  box y 2032.0 .. 2224.0  INSIDE
##     W3 -> W4 Industrial  arrival (2896, 3472)  box y 3715.4 .. 3907.4  clear  <- the control
##
## `require_interaction` is true on all three, so it is not an instant bounce — it is worse-shaped
## than that: the "Return to ..." prompt is already up when the world fades in (AreaTransition:231
## shows it from `body_entered`), and the first interact press, which is the button a player uses
## reflexively on signs and dialogue, leaves the world they just reached.
##
## ⛔ W3 -> W4 IS WHY THIS IS NOT A COORDINATE FIX. It is clear only because its portal sits in a
## different COLUMN as well as five rows away; the other three are 0-2 cells apart against a box
## 2 cells tall. Nudging a row buys the next instance, so the arrival is DERIVED from the box it
## must clear: half the box, plus one tile so the player's own body is outside too.
const ARRIVAL_CLEARANCE_PX := TILE  # this file's own tile constant; it has no TILE_SIZE


## Where an arrival must land to be clear of the return trigger it faces. `toward` is DERIVED, not
## passed: a portal in the map's top half pushes the arrival south, one in the bottom half pushes it
## north, so it always moves into the map rather than off an edge — and no world carries a direction
## constant that could disagree with its own geometry.
static func arrival_clear_of(trigger_pos: Vector2, box: Vector2, map_px_height: float) -> Vector2:
	var toward: float = 1.0 if trigger_pos.y < map_px_height * 0.5 else -1.0
	return trigger_pos + Vector2(0.0, toward * (box.y * 0.5 + ARRIVAL_CLEARANCE_PX))

## An arrival clear of a door's BUILT box, stretched or not: south of it in the map's top half, north of it in the bottom half.
static func arrival_clear_of_area(trans: Area2D, map_px_height: float) -> Vector2:
	for c in trans.get_children():
		if c is CollisionShape2D and (c as CollisionShape2D).shape is RectangleShape2D:
			var cs := c as CollisionShape2D
			var half: float = ((cs.shape as RectangleShape2D).size.y) * 0.5
			if trans.position.y < map_px_height * 0.5:
				return Vector2(trans.position.x, trans.position.y + cs.position.y + half + ARRIVAL_CLEARANCE_PX)
			return Vector2(trans.position.x, trans.position.y + cs.position.y - half - ARRIVAL_CLEARANCE_PX)
	return trans.position

# -- Class D: auto-sensors --
const AUTO_SENSOR_SLOP := 8.0
const STAIRS_BOX := Vector2(48, 48)  # unifies UP 32x32 / DOWN 64x64
const MONSTER_TOUCH_RADIUS := 48.0

# -- Mode 7 shared --
const MODE7_Y_STRETCH := 1.67  # (pin)

# -- Physics vocabulary --
const LAYER_INTERACTABLE := 4  # (pin)
const MASK_PLAYER := 2  # (pin)


## The ONLY Mode 7 context signal — dead ancestor-name/property detectors are retired.
##
## 2026-09-09: THIS DETECTOR WAS ALSO DEAD, and it was the replacement for one the
## 2026-07-18 audit killed for the same reason. It read
## `SceneTree.root.get_node_or_null("Mode7Overlay")`, which asks for a DIRECT CHILD OF
## ROOT. The CanvasLayer of that name is created in Mode7Overlay.setup(scene, player) and
## parented to `scene` — the overworld itself — so the real path is
## root/GameLoop/<Overworld>/Mode7Overlay and the lookup returned null in every world,
## every frame. `return false` then reads as "we are not in Mode 7", which is exactly what
## a flat world looks like, so nothing errored and nothing logged.
##
## Consequence while it was dead: every consumer below took its FLAT branch under Mode-7
## scaled sprites — NPC interaction and collision zones (OverworldNPC, WanderingNPC),
## signpost radii, save-point zones. The 2026-07-18 note on the previous corpse describes
## the same symptom it caused then: "Mode 7 NPCs kept a 40px zone under a 96px sprite".
##
## Now reads `Mode7Overlay.is_active`. Every is_mode7() consumer in src/ is here — TreasureChest,
## Signpost, SavePoint, AreaTransition, OverworldNPC, WanderingNPC — and OverworldController reads
## that same static directly for PROBE_REACH. No tree walk, so there is no path for it to be wrong.
## ⚠️ NAMED BY SYMBOL ON PURPOSE. This block used to cite four line numbers; on v3.33.297-alpha
## three of the four were wrong, one pointed at a blank-ish unrelated statement, and one named a file
## with ZERO InteractGeometry references. Nobody touched this code — folds inserted lines above them.
## A line number in a FILE travels forward with the file and is wrong in the next reader's face.
static func is_mode7() -> bool:
	return Mode7Overlay.is_active


## On a Mode 7 overworld a cell is MAP_SCALE tiles wide (64 or 96 px), so "adjacent" scales with it.
static func cell_scale() -> float:
	return maxf(1.0, Mode7Overlay.cell_px / TILE) if is_mode7() else 1.0


## Unifies the three coexisting player-identity predicates.
static func is_player(body: Node) -> bool:
	if body == null:
		return false
	return body.is_in_group("player") or body.has_method("set_can_move")


static func feet(player: Node2D) -> Vector2:
	return player.global_position + PLAYER_FEET_OFFSET


## Interactable anchor = node origin + its CollisionShape2D offset (offset shapes
## stop losing arbitration ties they visually win).
static func anchor(node: Node2D) -> Vector2:
	for child in node.get_children():
		if child is CollisionShape2D:
			return node.global_position + (child as CollisionShape2D).position
	return node.global_position


## Class-A facing cone: player must roughly face the target; waived on top of it.
static func facing_allows(player: Node2D, target: Node2D) -> bool:
	var to_target: Vector2 = anchor(target) - feet(player)
	if to_target.length() <= PLAYER_TOUCH_RADIUS:
		return true
	var facing: Vector2 = Vector2.DOWN
	if "current_direction" in player:
		# OverworldPlayer.Direction enum {DOWN, UP, LEFT, RIGHT} = 0..3; string form tolerated for stubs/tests.
		match player.current_direction:
			0, "down": facing = Vector2.DOWN
			1, "up": facing = Vector2.UP
			2, "left": facing = Vector2.LEFT
			3, "right": facing = Vector2.RIGHT
	elif "facing_direction" in player and player.facing_direction is Vector2:
		facing = player.facing_direction
	return facing_allows_dir(feet(player), facing, target)


## Class-A facing cone from a stand point (no player node required — press census / tests).
static func facing_allows_dir(stand: Vector2, facing: Vector2, target: Node2D) -> bool:
	var to_target: Vector2 = anchor(target) - stand
	if to_target.length() <= PLAYER_TOUCH_RADIUS:
		return true
	if facing == Vector2.ZERO:
		return false
	return facing.normalized().dot(to_target.normalized()) >= FACING_COS_MIN


## The target's BODY, not its grab zone. Inflated talk/grab circles would make
## "distance to the edge" the distance to a 40–128px halo, which is the bug.
static func body_rect(node: Node2D) -> Rect2:
	if node != null and node.has_method("interact_body_rect"):
		return node.interact_body_rect()
	for child in node.get_children():
		if not (child is CollisionShape2D):
			continue
		var cs := child as CollisionShape2D
		if cs.shape is RectangleShape2D:
			var sz: Vector2 = (cs.shape as RectangleShape2D).size * cs.scale.abs()
			# Authored zones (doors, fountains, transitions, pond reach) ARE the body.
			if sz.x >= TILE * 2.0 or sz.y >= TILE * 2.0:
				var c: Vector2 = node.global_position + cs.position
				return Rect2(c - sz * 0.5, sz)
	var p: Vector2 = node.global_position
	var k: float = cell_scale()
	return Rect2(p - Vector2(BODY_HALF, BODY_HALF) * k, Vector2(TILE, TILE) * k)


static func player_body_rect(player: Node2D) -> Rect2:
	return body_rect_at(feet(player))


static func body_rect_at(stand: Vector2) -> Rect2:
	var k: float = cell_scale()
	return Rect2(stand - Vector2(BODY_HALF, BODY_HALF) * k, Vector2(TILE, TILE) * k)


## Pixel gap between the player's body AABB and the target's body AABB (0 if they touch or overlap).
static func edge_gap(player: Node2D, target: Node2D) -> float:
	return rect_edge_gap(player_body_rect(player), body_rect(target))


static func edge_gap_at(stand: Vector2, target: Node2D) -> float:
	return rect_edge_gap(body_rect_at(stand), body_rect(target))


static func rect_edge_gap(a: Rect2, b: Rect2) -> float:
	var dx := 0.0
	if a.end.x < b.position.x:
		dx = b.position.x - a.end.x
	elif b.end.x < a.position.x:
		dx = a.position.x - b.end.x
	var dy := 0.0
	if a.end.y < b.position.y:
		dy = b.position.y - a.end.y
	elif b.end.y < a.position.y:
		dy = a.position.y - b.end.y
	if dx == 0.0 and dy == 0.0:
		return 0.0
	return Vector2(dx, dy).length()


## THE press rule: adjacent (gap <= INTERACT_EDGE_REACH) and facing. One constant, every type.
static func in_reach(player: Node2D, target: Node2D) -> bool:
	if player == null or target == null:
		return false
	return in_reach_at(feet(player), facing_vector(player), target)


## A click names its target, so facing is not asked; the same edge reach still is.
static func click_in_reach(player: Node2D, target: Node2D) -> bool:
	if player == null or target == null or not is_instance_valid(target):
		return false
	return edge_gap_at(feet(player), target) <= INTERACT_EDGE_REACH * cell_scale()


static func in_reach_at(stand: Vector2, facing: Vector2, target: Node2D) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if not facing_allows_dir(stand, facing, target):
		return false
	return edge_gap_at(stand, target) <= INTERACT_EDGE_REACH * cell_scale()


## Collect + filter + nearest-by-anchor. Shared by OverworldController and press_census so the
## two cannot drift. A far facing-probe is not used; in_reach is the gate.
static func press_target(player: Node2D) -> Node2D:
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return null
	var space = player.get_world_2d().direct_space_state if player.get_world_2d() else null
	var tree: SceneTree = player.get_tree()
	return press_target_at(feet(player), facing_vector(player), space, tree)


## `zone`: a listener asking whether it would win; it competes even though it has no interact().
static func press_target_at(stand: Vector2, facing: Vector2, space: PhysicsDirectSpaceState2D, tree: SceneTree = null, zone: Node2D = null) -> Node2D:
	var seen := {}
	var candidates: Array = []
	if zone != null and is_instance_valid(zone):
		seen[zone] = true
		candidates.append(zone)
	if space != null:
		var circle := CircleShape2D.new()
		# Collect nearby areas (including large door/fountain zones the player is standing in).
		# in_reach, not this radius, is the press gate.
		circle.radius = TILE * 2.5 * cell_scale()
		var q := PhysicsShapeQueryParameters2D.new()
		q.shape = circle
		q.transform = Transform2D(0, stand)
		q.collide_with_areas = true
		q.collide_with_bodies = false
		q.collision_mask = LAYER_INTERACTABLE
		for hit in space.intersect_shape(q, 32):
			var c = hit.get("collider")
			if c != null and is_instance_valid(c) and c.has_method("interact") and c is Node2D and not seen.has(c):
				seen[c] = true
				candidates.append(c)
	if tree != null:
		for n in tree.get_nodes_in_group("interactables"):
			if n != null and is_instance_valid(n) and n.has_method("interact") and n is Node2D and not seen.has(n):
				seen[n] = true
				candidates.append(n)
	## Something you face beats something underfoot (the tavern stairs past the piano you stand on); then nearest.
	var best: Node2D = null
	var best_key: Vector2 = Vector2(INF, INF)
	for c in candidates:
		if not in_reach_at(stand, facing, c):
			continue
		var to: Vector2 = anchor(c) - stand
		var key := Vector2(0.0 if to.dot(facing) > PRESS_AHEAD_MIN_PX else 1.0, to.length_squared())
		if key.x < best_key.x or (key.x == best_key.x and key.y < best_key.y):
			best_key = key
			best = c
	return best


## Where the player is looking, as a unit vector (OverworldPlayer.Direction {DOWN, UP, LEFT, RIGHT} = 0..3).
static func facing_vector(player: Node2D) -> Vector2:
	if "current_direction" in player:
		match player.current_direction:
			0, "down": return Vector2.DOWN
			1, "up": return Vector2.UP
			2, "left": return Vector2.LEFT
			3, "right": return Vector2.RIGHT
	elif "facing_direction" in player and player.facing_direction is Vector2:
		return player.facing_direction
	return Vector2.DOWN


## ⛔ A ZONE LISTENER MUST NOT EAT A PRESS THAT THE PRESS PROBE WOULD HAVE LANDED ON SOMETHING NEARER.
## Press-zone classes (TallyWall, QuestExaminePoint, BulletinBoard, SavePoint ...) read ui_accept in `_input`
## and mark it handled, which runs BEFORE OverworldPlayer's `_unhandled_input` ever emits
## `interaction_requested` — so OverworldController's nearest-anchor arbitration never saw the press at all.
## TallyWall's grab circle is 96px (3 tiles) and it was parked "beside the treasure chamber" on Whispering
## Cave floor 5: standing IN or beside the chest and pressing confirm examined the tally wall instead,
## and the chest could not be opened from anywhere inside that circle.
##
## The zone class asks here first. It runs the field press's own picker (press_target_at) with the zone added
## as a candidate, and yields unless the zone is what that press would pick: within the edge reach, faced, and
## nearest. A zone never answers over an interactable the press would pick. Each zone adds only itself, so two
## overlapping zones both in reach and faced could both answer (none today: the closest pair is 72 px apart).
## When nothing is in reach every zone yields and the press does nothing, as a field press does (#758).
static func press_yields_to_nearer(zone: Node2D, player: Node2D = null) -> bool:
	if zone == null or not zone.is_inside_tree():
		return false
	if player == null:
		player = zone.get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not player.is_inside_tree():
		return false
	## One rule for zones and the field press: a zone answers only when the shared picker would pick it.
	var space = player.get_world_2d().direct_space_state if player.get_world_2d() else null
	return press_target_at(feet(player), facing_vector(player), space, player.get_tree(), zone) != zone


## Shared trigger-collision builder (replaces 9 copy-pasted helpers + inline blocks).
static func setup_trigger_collision(area: Area2D, size: Vector2, offset: Vector2 = Vector2.ZERO) -> void:
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	collision.shape = shape
	collision.position = offset
	area.add_child(collision)
	area.collision_layer = LAYER_INTERACTABLE
	area.collision_mask = MASK_PLAYER
	area.monitoring = true
	area.monitorable = true


## ⛔ EVERY CELL A PRESS CAN LAND ON, found by walking the scene — because the two callers that
## needed this both wrote `npcs.get_children()` and were therefore blind to the things most likely
## to be contested. `BaseVillage._setup_save_point` parents the crystal to the VILLAGE ROOT and
## doors live under `transitions`, so a scan over `npcs` cannot see either, while its own comment
## claimed "the cells already holding something a player can interact with". Measured 2026-10-13:
## ten press contests across Frosthold, NodePrime and Vertex where an authored examine lost its
## prose to the save crystal, none of them visible to that scan.
## A painted town is terrain, drawn MODE7_GROUND_DISPLACEMENT_PX south of the player: stretch the door's box south to its tile row below the painting (as W1 does) and rank presses by the painting.
static func reach_painted_landmark(trans: Area2D, landmark: Vector2) -> void:
	var bottom := landmark.y + MODE7_GROUND_DISPLACEMENT_PX + TILE
	for c in trans.get_children():
		if c is CollisionShape2D and (c as CollisionShape2D).shape is RectangleShape2D:
			var cs := c as CollisionShape2D
			var shape := cs.shape as RectangleShape2D
			var grow := bottom - (trans.position.y + cs.position.y + shape.size.y * 0.5)
			if grow > 0.0:
				shape.size.y += grow
				cs.position.y += grow * 0.5
	trans.set("painted_landmark_offset", landmark - trans.position)


static func occupied_cells(root: Node, tile: float, except: Node = null) -> Array:
	var out: Array = []
	if root == null:
		return out
	var root_pos: Vector2 = (root as Node2D).global_position if root is Node2D else Vector2.ZERO
	var stack: Array = [root]
	while not stack.is_empty():
		var n = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n == except or not (n is Node2D):
			continue
		if not (n.has_method("interact") or n.is_in_group("interactables")):
			continue
		## ⚠️ RELATIVE TO THE ROOT, NOT GLOBAL. Callers place content in coordinates local to the
		## scene (`prop.position = cell * TILE + TILE/2` under an `npcs` container at the origin), so
		## a global-derived cell and a local-derived wanted cell agree only while the root sits at
		## (0,0). It does today; subtracting the root's own position means it does not have to.
		var local: Vector2 = (n as Node2D).global_position - root_pos
		out.append(Vector2i(local / tile))
	return out
