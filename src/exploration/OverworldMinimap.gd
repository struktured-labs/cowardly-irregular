extends Node
class_name OverworldMinimap

## OverworldMinimap — small corner minimap showing player position
## and transition points (villages, caves, portals) as colored dots.
## Helps with navigation on Mode 7 view where landmarks are hard to see.

const MAP_SIZE: float = 120.0  # Minimap display size in pixels
const LEGEND_FONT_SIZE := 14
const LABEL_FONT_SIZE := 7
const LABEL_REACH_PX := 27  ## how far above or below its dot a name may stand; tried pixel by pixel, the gaps are that tight
const LEGEND_PITCH := 14  ## the authored row pitch; it grows with the legend's font so rows never overlap
var _legend_rows: Array = []  ## [dot, label] per row, re-laid-out on a Text Size change
var _legend_origin := Vector2.ZERO

## Where the minimap panel sits on the 1280x720 logical screen (top-right corner). The ONE source: the day
## clock is placed off this rect, so the two can never overlap however either is resized.
static func panel_rect() -> Rect2:
	return Rect2(1280.0 - MAP_SIZE - 24.0, 16.0, MAP_SIZE + 8.0, MAP_SIZE + 8.0)
## Screen blocks other HUD must keep off (ObjectiveArrow): the map panel plus its legend.
const HUD_GROUP := &"hud_reserved"
var _legend_rect := Rect2()
## Dark backing behind the legend rows: bare outlined words were unreadable over a bright sky and in the Abstract world (#1256).
var _legend_bg: ColorRect = null
const LEGEND_BG_COLOR := Color(0.0, 0.0, 0.0, 0.65)
## The marker types this map actually draws; the legend names only these (#1256: Castle and Dragon showed on maps with neither).
var _drawn_types: Dictionary = {}
const DOT_SIZE: float = 4.0
const PLAYER_DOT_SIZE: float = 6.0

var _canvas: CanvasLayer
var _bg: ColorRect
var _player_dot: ColorRect
var _dots: Array[ColorRect] = []
var _label_rects: Array[Rect2] = []
## Marker footprints, reserved BEFORE any label is placed so a label never lands on a dot.
var _marker_rects: Array[Rect2] = []
var _labels: Array[Label] = []
## The named places, kept so their names can be laid out again when the objective marker moves onto one.
var _places: Array = []
var _objective_rect := Rect2()
var _player_ref: Node2D
var _transitions: Dictionary = {}
var _tile_size: int = 32
var _last_atlas_tile := Vector2i(-1, -1)  ## the World Map is told only when the party reaches a new tile
var _map_width: float
var _map_height: float

## Objective pulse marker
var _objective_dot: ColorRect
var _objective_pos: Vector2 = Vector2.ZERO
var _pulse_time: float = 0.0
const OBJECTIVE_COLOR = Color(1.0, 0.85, 0.2)  # Gold
const OBJECTIVE_DOT_SIZE: float = 8.0

const DOT_COLORS: Dictionary = {
	"village": Color(0.2, 0.8, 0.2),   # Green
	"cave": Color(0.8, 0.4, 0.1),      # Orange
	"portal": Color(0.6, 0.3, 0.9),    # Purple
	"dragon": Color(1.0, 0.2, 0.2),    # Red
	"castle": Color(1.0, 0.84, 0.3),   # Royal gold — the W1 goal (2026-09-06: it had NO marker and struktured hunted the map for it)
}

const SHORT_NAMES: Dictionary = {
	"village_entrance": "Harmonia",
	"castle_entrance": "Castle",
	"cave_entrance": "Cave",
	"ice_dragon_cave": "Ice",
	"shadow_dragon_cave": "Shadow",
	"lightning_dragon_cave": "Storm",
	"fire_dragon_cave": "Fire",
	"frosthold_entrance": "Frost",
	"eldertree_entrance": "Elder",
	"grimhollow_entrance": "Grim",
	"sandrift_entrance": "Sand",
	"ironhaven_entrance": "Iron",
	"scriptura_entrance": "Capital",
	"steampunk_portal": "Portal",
	"backwards_warren_cave": "Warren",
	# W2-W6 landed with ZERO named markers -- every dot on five of the six minimaps was anonymous,
	# villages included. Keys chosen by which spawn points a transition or objective READS; the
	# write-only ones are arrival points and are not places you travel to.
	"maple_heights_entrance": "Maple",
	"brasston_entrance": "Brasston",
	"station": "Station",
	"rail_yard": "Rail Yard",
	"rivet_row_entrance": "Rivet",
	"node_prime_entrance": "Node",
	"server_farm": "Servers",
	"vertex_entrance": "Vertex",
	"the_question": "Question",
	# W2's objective arrow points here once the Warden falls, so the player is SENT to it -- it is a
	# destination whatever its key says. Named generically because the key (from_industrial) describes
	# where you arrive FROM, and I did not want to invent a place name from a spawn key.
	"from_industrial": "Portal",
	# Each later world's masterite dungeon: these keys are the dungeon's exit spawn, which lands on its door, so they mark the door.
	"from_underground": "Under",
	"from_mechanism": "Mechanism",
	"from_assembly": "Core",
	"from_root": "Root",
	"catalog": "Null",
}

## The W2-W6 dungeon doors above; their keys name none of "cave"/"dragon", so _get_dot_type would colour them as villages.
const DUNGEON_DOOR_KEYS: Array[String] = ["from_underground", "from_mechanism", "from_assembly", "from_root", "catalog"]


func setup(parent: Node, player: Node2D, map_w: int, map_h: int, tile_size: int, transitions: Dictionary) -> void:
	_player_ref = player
	_map_width = float(map_w * tile_size)
	_map_height = float(map_h * tile_size)
	_transitions = transitions
	_tile_size = tile_size

	_canvas = CanvasLayer.new()
	_canvas.name = "Minimap"
	_canvas.layer = 85
	parent.add_child(_canvas)
	add_to_group(HUD_GROUP)

	# Background
	_bg = ColorRect.new()
	_bg.color = Color(0.0, 0.0, 0.0, 0.4)
	_bg.size = Vector2(MAP_SIZE + 8, MAP_SIZE + 8)
	_bg.position = panel_rect().position
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_bg)

	# Border
	var border = ColorRect.new()
	border.color = Color(0.5, 0.5, 0.5, 0.6)
	border.size = Vector2(MAP_SIZE + 4, MAP_SIZE + 4)
	border.position = _bg.position + Vector2(2, 2)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(border)

	var inner = ColorRect.new()
	inner.color = Color(0.08, 0.12, 0.08, 0.8)
	inner.size = Vector2(MAP_SIZE, MAP_SIZE)
	inner.position = _bg.position + Vector2(4, 4)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(inner)

	# TWO PASSES ON PURPOSE. Every marker footprint is reserved before the first label is placed,
	# because a label placed in pass one cannot avoid a dot that pass one has not drawn yet — that is
	# how "Rivet" ended up underneath W4's objective marker.
	var pending: Array = []
	for key in transitions:
		var pos: Vector2 = transitions[key]
		if pos == Vector2.ZERO:
			continue
		if key == "castle_harmonia_entrance":
			continue  # alias of castle_entrance at the same position — one gold dot, not two stacked
		if key == "castle_entrance" and not GameState.castle_harmonia_revealed():
			continue
		var label_text = SHORT_NAMES.get(key, "")
		# An unnamed key is an ARRIVAL point (where you land coming back), not a place you travel to.
		# Drawing them put an anonymous dot beside every dragon cave and one under the player himself.
		if label_text == "":
			continue
		var dot_type = _get_dot_type(key)
		_drawn_types[dot_type] = true
		var color = DOT_COLORS.get(dot_type, Color(0.7, 0.7, 0.7))
		pending.append({"map_pos": _add_dot(pos, color), "text": label_text, "color": color})
	for e in pending:
		e["label"] = _poi_label(e["text"], e["color"])
		## Measured, not guessed per letter: a wide name ran over the map's edge.
		e["size"] = Vector2(ceilf((e["label"] as Label).get_combined_minimum_size().x), 9.0)
	_places = pending
	_place_poi_labels(_places)

	# Player dot (on top)
	_player_dot = ColorRect.new()
	_player_dot.color = Color(1.0, 1.0, 1.0)
	_player_dot.size = Vector2(PLAYER_DOT_SIZE, PLAYER_DOT_SIZE)
	_player_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_player_dot)

	# Legend below minimap
	var legend_y = _bg.position.y + _bg.size.y + 4
	var legend_x = _bg.position.x
	var legend_items = [
		["You", Color(1.0, 1.0, 1.0)],
		["Village", DOT_COLORS["village"]],
		["Cave", DOT_COLORS["cave"]],
		["Dragon", DOT_COLORS["dragon"]],
		["Portal", DOT_COLORS["portal"]],
		["Castle", DOT_COLORS["castle"]],
	]
	legend_items = legend_items.filter(func(it): return it[0] == "You" or _drawn_types.has(str(it[0]).to_lower()))
	_legend_origin = Vector2(legend_x, legend_y)
	_legend_rows.clear()
	_legend_bg = ColorRect.new()
	_legend_bg.color = LEGEND_BG_COLOR
	_legend_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_legend_bg)
	for i in range(legend_items.size()):
		var item = legend_items[i]
		var dot = ColorRect.new()
		dot.color = item[1]
		dot.size = Vector2(6, 6)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_canvas.add_child(dot)
		var lbl = Label.new()
		lbl.text = item[0]
		# 7pt unoutlined was illegible in the 1280x720 smoke shot — match the tick-219 sprite-label scheme
		lbl.add_theme_font_size_override("font_size", LEGEND_FONT_SIZE)
		TextScale.apply(lbl)
		lbl.add_theme_color_override("font_color", item[1].lightened(0.35))
		lbl.add_theme_constant_override("outline_size", 1)
		lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_canvas.add_child(lbl)
		_legend_rows.append([dot, lbl])
	_layout_legend()
	if not GameState.text_size_scale_changed.is_connected(_on_text_size_changed):
		GameState.text_size_scale_changed.connect(_on_text_size_changed)


## Legend rows at a pitch that scales with their font, never shorter than a row's own text; the reserved rect follows.
func _layout_legend() -> void:
	var pitch := float(TextScale.scaled(LEGEND_PITCH))
	for row in _legend_rows:
		pitch = maxf(pitch, ceilf((row[1] as Label).get_combined_minimum_size().y))
	for i in range(_legend_rows.size()):
		var y_off: float = _legend_origin.y + i * pitch
		_legend_rows[i][0].position = Vector2(_legend_origin.x + 4, y_off + (pitch - 6.0) / 2.0 - 1.0)
		_legend_rows[i][1].position = Vector2(_legend_origin.x + 14, y_off - 2)
	var wide: float = _bg.size.x
	for row in _legend_rows:
		wide = maxf(wide, 14.0 + ceilf((row[1] as Label).get_combined_minimum_size().x) + 4.0)
	_legend_rect = Rect2(_legend_origin.x, _legend_origin.y - 2, wide, _legend_rows.size() * pitch + 4)
	if _legend_bg != null:
		_legend_bg.position = _legend_rect.position
		_legend_bg.size = _legend_rect.size


func _on_text_size_changed(_scale: float) -> void:
	for row in _legend_rows:
		TextScale.apply(row[1])
		(row[1] as Label).update_minimum_size()  # or a shrinking row keeps the pitch of the larger one
	_layout_legend()

func _exit_tree() -> void:
	if GameState.text_size_scale_changed.is_connected(_on_text_size_changed):
		GameState.text_size_scale_changed.disconnect(_on_text_size_changed)


static func _get_dot_type(key: String) -> String:
	# Castle BEFORE the generic "entrance" arm — castle_entrance rendered as an unlabeled
	# green village dot for two weeks and read as "the castle is not on the map".
	if "castle" in key:
		return "castle"
	if "dragon" in key:
		return "dragon"
	if "cave" in key or key in DUNGEON_DOOR_KEYS:
		return "cave"
	## A marker NAMED Portal is drawn as one; from_industrial read "Portal" in village green.
	if SHORT_NAMES.get(key, "") == "Portal":
		return "portal"
	if "village" in key or "entrance" in key:
		return "village"
	if "portal" in key:
		return "portal"
	return "village"


## Draws the marker and RESERVES its footprint; returns the map-space centre for the label pass.
func _add_dot(world_pos: Vector2, color: Color) -> Vector2:
	var dot = ColorRect.new()
	dot.color = color
	dot.size = Vector2(DOT_SIZE, DOT_SIZE)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var map_pos = _world_to_minimap(world_pos)
	dot.position = map_pos - Vector2(DOT_SIZE / 2, DOT_SIZE / 2)
	_canvas.add_child(dot)
	_dots.append(dot)
	_marker_rects.append(Rect2(dot.position, dot.size))
	return map_pos


## Every name beside its own dot. One by one, whoever comes last in a crowd is pushed far off (Harmonia, then the cave), so a few
## orders are tried and the one whose farthest name is nearest wins. It used to wrap Ironhaven's name into the opposite corner.
func _place_poi_labels(pending: Array) -> void:
	var down := pending.duplicate()
	down.sort_custom(func(a, b): return a["map_pos"].y < b["map_pos"].y)
	var up := down.duplicate()
	up.reverse()
	var wide := pending.duplicate()
	wide.sort_custom(func(a, b): return a["size"].x > b["size"].x)
	## The most crowded first: whoever has the most other dots within a name's length has the fewest places to go.
	var tight := pending.duplicate()
	var crowd := func(e): return pending.filter(func(o): return o["map_pos"].distance_to(e["map_pos"]) < 30.0).size()
	tight.sort_custom(func(a, b): return crowd.call(a) > crowd.call(b))
	var best: Array = []
	var best_away := INF
	for order in [down, up, wide, pending, tight]:
		_label_rects.clear()
		var worst := 0.0
		for e in order:
			var at := _nearest_free(e["map_pos"], e["size"])
			## No free spot in reach: it lies on something, which is worse than any distance.
			worst = maxf(worst, MAP_SIZE * 2.0 if _overlaps_placed_label(at) else _away(e["map_pos"], at))
			_label_rects.append(at)
		if worst < best_away:
			best_away = worst
			best = []
			for i in order.size():
				best.append([order[i], _label_rects[i]])
	_label_rects.clear()
	_labels.clear()
	for placed in best:
		(placed[0]["label"] as Label).position = placed[1].position
		_label_rects.append(placed[1])
		_labels.append(placed[0]["label"])


## The free spot nearest a dot: right of it, under or over it, or left of it, pixel by pixel up and down.
func _nearest_free(map_pos: Vector2, size: Vector2) -> Rect2:
	var panel := Rect2(_bg.position + Vector2(4, 4), Vector2(MAP_SIZE, MAP_SIZE))
	var right := map_pos + Vector2(DOT_SIZE, -4)
	var found := Rect2(Vector2(clampf(right.x, panel.position.x, panel.end.x - size.x), clampf(right.y, panel.position.y, panel.end.y - size.y)), size)
	var best := INF
	for dy in range(-LABEL_REACH_PX, LABEL_REACH_PX + 1):
		for x in [right.x, clampf(map_pos.x - size.x / 2.0, panel.position.x, panel.end.x - size.x), map_pos.x - DOT_SIZE - size.x]:
			var at := Rect2(Vector2(x, right.y + dy), size)
			if not panel.encloses(at) or _overlaps_placed_label(at):
				continue
			var away: float = _away(map_pos, at) + (0.0 if x == right.x else 1.0)
			if away < best:
				best = away
				found = at
	return found


func _away(map_pos: Vector2, at: Rect2) -> float:
	return map_pos.distance_to(map_pos.clamp(at.position, at.end))


func _poi_label(label_text: String, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", LABEL_FONT_SIZE)
	lbl.add_theme_color_override("font_color", color.lightened(0.3))
	lbl.add_theme_constant_override("outline_size", 1)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(lbl)
	return lbl


## A label must clear other labels AND every marker footprint — a name sitting on top of a dot is
## as unreadable as two names on top of each other, and the dot is the thing it is naming.
func _overlaps_placed_label(r: Rect2) -> bool:
	for placed in _label_rects:
		if placed.intersects(r):
			return true
	for m in _marker_rects:
		if m.intersects(r):
			return true
	if _objective_rect.has_area() and _objective_rect.intersects(r):
		return true
	return false


func _world_to_minimap(world_pos: Vector2) -> Vector2:
	var nx = world_pos.x / maxf(_map_width, 1.0)
	var ny = world_pos.y / maxf(_map_height, 1.0)
	var origin = _bg.position + Vector2(4, 4)
	return origin + Vector2(nx * MAP_SIZE, ny * MAP_SIZE)


func set_objective(world_pos: Vector2) -> void:
	_objective_pos = world_pos
	if _objective_pos == Vector2.ZERO:
		return
	if not _objective_dot:
		_objective_dot = ColorRect.new()
		_objective_dot.color = OBJECTIVE_COLOR
		_objective_dot.size = Vector2(OBJECTIVE_DOT_SIZE, OBJECTIVE_DOT_SIZE)
		_objective_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_canvas.add_child(_objective_dot)
	var map_pos = _world_to_minimap(_objective_pos)
	_objective_dot.position = map_pos - Vector2(OBJECTIVE_DOT_SIZE / 2, OBJECTIVE_DOT_SIZE / 2)
	## The biggest marker on the panel arrives after the names and moves with the goal: lay them out again around it.
	_objective_rect = Rect2(_objective_dot.position, _objective_dot.size)
	_place_poi_labels(_places)


func update(player_pos: Vector2) -> void:
	if not _player_dot:
		return
	var map_pos = _world_to_minimap(player_pos)
	_player_dot.position = map_pos - Vector2(PLAYER_DOT_SIZE / 2, PLAYER_DOT_SIZE / 2)
	var tile := Vector2i(floori(player_pos.x / _tile_size), floori(player_pos.y / _tile_size))
	if tile != _last_atlas_tile:
		_last_atlas_tile = tile
		WorldAtlas.reveal(int(GameState.current_world), tile, _transitions, _tile_size)

	# Pulse objective marker
	if _objective_dot:
		_pulse_time += 3.0 * get_process_delta_time()
		var alpha = 0.4 + 0.6 * abs(sin(_pulse_time * 3.0))
		_objective_dot.color = Color(OBJECTIVE_COLOR.r, OBJECTIVE_COLOR.g, OBJECTIVE_COLOR.b, alpha)


func reserved_rect() -> Rect2:
	if _bg == null or not is_instance_valid(_bg) or _canvas == null or not _canvas.visible:
		return Rect2()
	return Rect2(_bg.position, _bg.size).merge(_legend_rect)
