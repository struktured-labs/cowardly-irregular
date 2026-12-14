extends RefCounted
class_name WorldAtlas

## The World Map's memory: which parts of each world's overworld the party has walked, which named places it has seen,
## and where it last stood. State lives in GameState.world_atlas so it saves, loads and resets with the run.
## Terrain is never stored: it is read from the same data/maps/overworld_wN.png the overworld is built from.

const CHUNK := 8  ## tiles per fog cell, each side
const REVEAL_RADIUS := 7  ## tiles around the party that count as seen

## world number -> [map image, palette world id]. The six overworld scripts' own MAP_IMAGE / MAP_WORLD.
const WORLDS := {
	1: ["res://data/maps/overworld_w1.png", "medieval"],
	2: ["res://data/maps/overworld_w2.png", "suburban"],
	3: ["res://data/maps/overworld_w3.png", "steampunk"],
	4: ["res://data/maps/overworld_w4.png", "industrial"],
	5: ["res://data/maps/overworld_w5.png", "futuristic"],
	6: ["res://data/maps/overworld_w6.png", "abstract"],
}

static var _rows_cache: Dictionary = {}  ## world -> Array of row strings


static func _entry(world: int) -> Dictionary:
	var key := str(world)
	if not (GameState.world_atlas.get(key) is Dictionary):
		GameState.world_atlas[key] = {"chunks": [], "places": {}, "at": []}
	var e: Dictionary = GameState.world_atlas[key]
	if not (e.get("chunks") is Array):
		e["chunks"] = []
	if not (e.get("places") is Dictionary):
		e["places"] = {}
	return e


## The painted character rows for `world`, or [] if it has no map.
static func rows(world: int) -> Array:
	if _rows_cache.has(world):
		return _rows_cache[world]
	if not WORLDS.has(world):
		return []
	var r: Array = MapImageLoader.load_rows(WORLDS[world][0], WORLDS[world][1])
	_rows_cache[world] = r
	return r


static func map_size(world: int) -> Vector2i:
	var r := rows(world)
	if r.is_empty():
		return Vector2i.ZERO
	return Vector2i(str(r[0]).length(), r.size())


static func chunks_wide(world: int) -> int:
	return int(ceil(map_size(world).x / float(CHUNK)))


static func chunk_of(world: int, tile: Vector2i) -> int:
	return int(tile.y / CHUNK) * chunks_wide(world) + int(tile.x / CHUNK)


## Every progress flag of the world is set: its map is shown whole (old saves predate the fog).
static func is_finished(world: int) -> bool:
	var flags: Array = WorldMapMenu.PROGRESS_FLAGS.get(world, [])
	if flags.is_empty():
		return false
	for f in flags:
		if not GameState.game_constants.get(f, false):
			return false
	return true


static func is_tile_known(world: int, tile: Vector2i) -> bool:
	if is_finished(world):
		return true
	var e = GameState.world_atlas.get(str(world))
	if not (e is Dictionary) or not (e.get("chunks") is Array):
		return false
	return (e["chunks"] as Array).has(chunk_of(world, tile))


## The party stands on `tile`: mark the chunks within REVEAL_RADIUS seen and remember any named place now in sight.
static func reveal(world: int, tile: Vector2i, transitions: Dictionary, tile_size: int) -> void:
	var size := map_size(world)
	if size == Vector2i.ZERO:
		return
	var e := _entry(world)
	e["at"] = [tile.x, tile.y]
	var chunks: Array = e["chunks"]
	var cw := chunks_wide(world)
	var lo := Vector2i(maxi(0, tile.x - REVEAL_RADIUS), maxi(0, tile.y - REVEAL_RADIUS)) / CHUNK
	var hi := Vector2i(mini(size.x - 1, tile.x + REVEAL_RADIUS), mini(size.y - 1, tile.y + REVEAL_RADIUS)) / CHUNK
	for cy in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			var idx := cy * cw + cx
			if not chunks.has(idx):
				chunks.append(idx)
	var places: Dictionary = e["places"]
	for key in transitions:
		if places.has(key) or OverworldMinimap.SHORT_NAMES.get(key, "") == "" or key == "castle_harmonia_entrance":
			continue
		var pos: Vector2 = transitions[key]
		if pos != Vector2.ZERO:
			places[key] = [floori(pos.x / tile_size), floori(pos.y / tile_size)]


## Named places SEEN in `world`: {spawn key: Vector2i tile}. Every site of a visited world is stored; the fog decides
## which are shown, so a world finished on an old save names its places the first time the party passes through it.
static func places(world: int) -> Dictionary:
	var out := {}
	var e = GameState.world_atlas.get(str(world))
	if not (e is Dictionary) or not (e.get("places") is Dictionary):
		return out
	for key in e["places"]:
		var v = e["places"][key]
		if v is Array and v.size() == 2:
			var t := Vector2i(int(v[0]), int(v[1]))
			if is_tile_known(world, t):
				out[str(key)] = t
	return out


## Where the party last stood on `world`'s overworld, or (-1, -1).
static func last_tile(world: int) -> Vector2i:
	var e = GameState.world_atlas.get(str(world))
	if e is Dictionary and e.get("at") is Array and (e["at"] as Array).size() == 2:
		return Vector2i(int(e["at"][0]), int(e["at"][1]))
	return Vector2i(-1, -1)


## True once there is anything to draw for `world`.
static func has_map(world: int) -> bool:
	if not WORLDS.has(world):
		return false
	if is_finished(world):
		return true
	var e = GameState.world_atlas.get(str(world))
	return e is Dictionary and e.get("chunks") is Array and not (e["chunks"] as Array).is_empty()
