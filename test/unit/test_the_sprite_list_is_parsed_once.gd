extends GutTest
## Eight readers each parsed all 420 KB of sprite_manifest.json: six times to enter Harmonia, once more per cutscene prop.

const PATH := "res://data/sprite_manifest.json"
const Director := preload("res://src/cutscene/CutsceneDirector.gd")
const Vista := preload("res://src/exploration/CastleVista.gd")
const GdSource := preload("res://test/unit/helpers/gd_source.gd")
## Parses for itself: it warns by name for each way the file can fail, and its tests plant entries in what it holds.
const OWN_PARSE := ["res://src/battle/sprites/HybridSpriteLoader.gd"]

var _kept: Dictionary


func before_each() -> void:
	_kept = {"bv_e": BaseVillage._art_entry_cache, "bv_p": BaseVillage._art_path_cache, "vp": VillageProp._prop_art_cache, "sa": SummonArt._cache,
		"ts": TileSheetManifest._sheets, "ti": TileSheetManifest._images, "tl": TileSheetManifest._loaded}
	BaseVillage._art_entry_cache = {}
	BaseVillage._art_path_cache = {}
	VillageProp._prop_art_cache = null
	SummonArt._cache = {}
	TileSheetManifest.reset_for_test()
	SpriteList._parsed.clear()


func after_each() -> void:
	BaseVillage._art_entry_cache = _kept["bv_e"]
	BaseVillage._art_path_cache = _kept["bv_p"]
	VillageProp._prop_art_cache = _kept["vp"]
	SummonArt._cache = _kept["sa"]
	TileSheetManifest._sheets = _kept["ts"]
	TileSheetManifest._images = _kept["ti"]
	TileSheetManifest._loaded = _kept["tl"]


func test_every_reader_shares_one_parse_and_still_gets_its_section() -> void:
	var before := SpriteList.parses
	var whole: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	assert_eq(VillageProp._prop_art_section(), whole["prop_art"])
	assert_eq(BaseVillage._building_art_entries().size(), (whole["building_art"] as Dictionary).size())
	assert_gt(BaseVillage._building_art_paths().size(), 0, "building paths")
	assert_eq(Vista.vista_art_entry(Vista.VISTA_ART_KEY), whole["vista_art"][Vista.VISTA_ART_KEY])
	assert_eq(Vista.vista_art_entry(Vista.TREE_ART_KEY), whole["vista_art"][Vista.TREE_ART_KEY])
	assert_eq(RecipeReveal.manifest_section(), whole["recipe_cards"])
	assert_true(TileSheetManifest.has_sheet(str((whole["tile_sheets"] as Dictionary).keys()[0])), "tile sheets")
	assert_false(Director.prop_art("tiny_crown").is_empty(), "a cutscene prop")
	assert_false(Director.prop_art("tiny_crown").is_empty(), "the next cutscene prop")
	var summon := ""
	for id in whole["summon_art"]:
		if id != "circle" and whole["summon_art"][id] is Dictionary:
			summon = id
	assert_false(SummonArt.for_ability(summon).is_empty(), "a summon's art")
	assert_eq(SpriteList.parses - before, 1, "one parse for all of them")


func test_a_file_that_is_not_there_is_empty_and_not_remembered() -> void:
	assert_eq(SpriteList.at("res://data/no_such_list.json"), {})
	assert_false(SpriteList._parsed.has("res://data/no_such_list.json"))


func test_no_other_script_parses_the_list_for_itself() -> void:
	var named := RegEx.create_from_string("const (\\w+)[^\\n]*sprite_manifest\\.json")
	var readers := 0
	var own: Array[String] = []
	for f in _gd_files("res://src"):
		var code: String = GdSource.code_of(f)
		if not code.contains("sprite_manifest.json") or f in OWN_PARSE:
			continue
		if code.contains("SpriteList.at("):
			readers += 1
		var names: Array = ["sprite_manifest.json"]
		for m in named.search_all(code):
			names.append("(%s)" % m.get_string(1))
		for line in code.split("\n"):
			if line.contains("get_file_as_string(") and names.any(func(n): return line.contains(n)):
				own.append("%s: %s" % [f, line.strip_edges()])
	assert_gte(readers, 7, "CONTROL: the scan finds the readers")
	assert_eq(own, [] as Array[String], "read it through SpriteList.at(), not a parse of its own")


func _gd_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_gd_files(dir.path_join(d)))
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	return out
