extends GutTest

## Regression 2026-12-12: after_cave staged "Villager at the well" on the road 12 tiles west of the well.
## Its narration's old woman "seated on the stoop by the well" was on no stage (staging hides live NPCs).
## Both now stand at the well; reads the well cell from HarmoniaVillage so a moved well moves the check.

const SCENE := "res://data/cutscenes/world1_harmonia_after_cave.json"
const VILLAGE := "res://src/maps/villages/HarmoniaVillage.gd"
const TILE := 32
const MAX_TILES := 2.0
const WELL_ACTORS := ["well_villager", "stoop_villager"]


func _spawns() -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(SCENE))
	var out := {}
	if typeof(d) != TYPE_DICTIONARY:
		return out
	for s in d.get("steps", []):
		if typeof(s) == TYPE_DICTIONARY and str(s.get("type", "")) == "spawn_actor" and s.get("at") is Array:
			out[str(s.get("id", ""))] = Vector2(float(s["at"][0]), float(s["at"][1]))
	return out


func _well_centre() -> Vector2:
	var cell = load(VILLAGE).get_script_constant_map().get("WELL_CELL", null)
	if not (cell is Vector2i):
		return Vector2.INF
	return Vector2((cell.x + 1) * TILE, (cell.y + 0.5) * TILE)


func test_the_well_cell_is_readable() -> void:
	assert_ne(_well_centre(), Vector2.INF, "HarmoniaVillage.WELL_CELL must exist, or this guard measures against nothing")


func test_both_well_villagers_stand_at_the_well() -> void:
	var well := _well_centre()
	var spawns := _spawns()
	for id in WELL_ACTORS:
		assert_true(spawns.has(id), "%s must be spawned in after_cave" % id)
		if spawns.has(id):
			var tiles: float = (spawns[id] as Vector2).distance_to(well) / TILE
			assert_lte(tiles, MAX_TILES, "%s stands %.1f tiles from the well it is written beside" % [id, tiles])


func test_a_mark_away_from_the_well_is_refused() -> void:
	var well := _well_centre()
	var old_mark := Vector2(432, 512)
	assert_gt(old_mark.distance_to(well) / TILE, MAX_TILES, "CONTROL: the old road mark must read as away from the well")
