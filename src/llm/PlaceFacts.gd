extends RefCounted

## Where World 1's places lie, told to a villager's AI so directions are true. Worked out from the painted overworld, never typed.

const MapImage := preload("res://src/exploration/MapImageLoader.gd")
const MAP_IMAGE := "res://data/maps/overworld_w1.png"
const MAP_WORLD := "medieval"
const HOME := "V"

## Map letter -> how a villager names it. The hidden passages, the world portal and the optional Warren are left out: finding them is the player's.
const NAMED := {
	"C": "the Whispering Cave",
	"W": "Frosthold",
	"1": "the ice dragon's cave",
	"E": "Eldertree",
	"G": "Grimhollow",
	"2": "the shadow dragon's cave",
	"D": "Sandrift",
	"3": "the lightning dragon's cave",
	"I": "Ironhaven",
	"4": "the fire dragon's cave",
}

## Screen order: y grows southward, so the turn runs east, south, west, north.
const COMPASS := ["east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast"]
const NEAR_TILES := 20.0
const LONG_WALK_TILES := 80.0

## The castle shows on the overworld by the same rule as OverworldScene._castle_is_earned; a test holds the two lists equal.
const CASTLE_NEEDS := ["rat_king_defeated", "fire_dragon_defeated", "ice_dragon_defeated", "lightning_dragon_defeated", "shadow_dragon_defeated"]

static var _lines: PackedStringArray = PackedStringArray()


static func castle_is_open(gs: Node) -> bool:
	return gs.is_story_flag_set("world1_mordaine_defeated") or CASTLE_NEEDS.all(func(f): return gs.is_story_flag_set(f))


static func compass(step: Vector2) -> String:
	return COMPASS[posmod(roundi(step.angle() / (PI / 4.0)), 8)]


static func how_far(tiles: float) -> String:
	if tiles < NEAR_TILES:
		return "a short walk"
	return "a long walk" if tiles < LONG_WALK_TILES else "very far"


## Letter -> tile, the last one painted, as OverworldScene's own scan keeps it.
static func tiles() -> Dictionary:
	var out: Dictionary = {}
	var rows: Array = MapImage.load_rows(MAP_IMAGE, MAP_WORLD)
	for y in rows.size():
		var row: String = str(rows[y])
		for x in row.length():
			if row[x] == HOME or NAMED.has(row[x]):
				out[row[x]] = Vector2(x, y)
	return out


## "" when the map cannot be read, so a prompt never carries a guess.
static func text(castle_seen: bool = false, road_open: bool = false) -> String:
	if _lines.is_empty():
		var at: Dictionary = tiles()
		for letter in NAMED:
			if at.has(HOME) and at.has(letter):
				var step: Vector2 = at[letter] - at[HOME]
				_lines.append("- %s: %s to the %s" % [NAMED[letter], how_far(step.length()), compass(step)])
	if _lines.is_empty():
		return ""
	var lines: PackedStringArray = _lines.duplicate()
	if castle_seen:
		lines.append("- Castle Harmonia: right beside %s" % NAMED["C"])
	## The rule is OverworldScene._scriptura_road_is_open's: Theron's castle scene, the first return after the Rat King.
	if road_open:
		lines.append("- Scriptura, the capital: its road starts right outside the village gate, and it is a long one")
	return ("\nTHE LAND, FROM HARMONIA VILLAGE (the village's only gate is on its south side; every road starts there):\n"
		+ "\n".join(lines) + "\n"
		+ "Give directions only from this list, and only when asked. Of any other place, say you do not know the way.\n")
