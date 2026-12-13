extends GutTest

## struktured 2026-11-30, on the after_cave castle reveal: "I capped the castle it shows when you come
## back to village. its a joke." The castle was nine draw_rect calls. It is now a drawn sprite
## (manifest vista_art.castle_harmonia, STAND-IN T1, tools/gen_castle_vista.py). These pin that the
## live village actually draws THAT sprite, crisp, at the size the visibility test assumes, and that
## the manifest keeps saying it is a stand-in (CLAUDE.md: the artist always knows what is AI/procedural).

const HARMONIA_TSCN := "res://src/maps/villages/HarmoniaVillage.tscn"
const CASTLE_VISTA := "res://src/exploration/CastleVista.gd"

var _village: Node = null


func before_each() -> void:
	_village = (load(HARMONIA_TSCN) as PackedScene).instantiate()
	add_child_autofree(_village)
	await get_tree().process_frame


func _vista() -> Node2D:
	return _village.find_child("CastleVista", true, false)


func test_the_manifest_entry_resolves_and_says_stand_in() -> void:
	var s: GDScript = load(CASTLE_VISTA)
	var e: Dictionary = s.vista_art_entry(s.VISTA_ART_KEY)
	assert_false(e.is_empty(), "manifest vista_art.%s must exist" % s.VISTA_ART_KEY)
	assert_true(ResourceLoader.exists(str(e.get("path", ""))), "castle art must be on disk: %s" % e.get("path"))
	assert_true(ResourceLoader.exists(str(e.get("windows", ""))), "night window mask must be on disk: %s" % e.get("windows"))
	assert_true(str(e.get("source", "")).begins_with("STAND-IN, NOT ARTIST"),
		"the castle is procedural, not the artist's; its provenance must say so up front")


func test_the_live_village_draws_the_sprite_not_the_rect_fallback() -> void:
	var v = _vista()
	assert_not_null(v, "HarmoniaVillage builds a CastleVista")
	assert_true(v.has_drawn_castle(), "the vista fell back to the pre-rework rect castle -- the art did not load")
	assert_eq(v.art_key(), v.VISTA_ART_KEY, "the primary castle art must load, not a fallback")
	assert_eq(v.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "pixel art must be nearest-filtered")


func test_every_fallback_is_loadable_stand_in_art_of_the_same_size() -> void:
	var s: GDScript = load(CASTLE_VISTA)
	assert_gt(s.VISTA_ART_FALLBACKS.size(), 0, "the hand-pixel castle stays as a fallback")
	for key in s.VISTA_ART_FALLBACKS:
		var e: Dictionary = s.vista_art_entry(key)
		assert_true(ResourceLoader.exists(str(e.get("path", ""))), "fallback %s art must be on disk" % key)
		assert_true(str(e.get("source", "")).begins_with("STAND-IN, NOT ARTIST"), "fallback %s must say stand-in" % key)
		assert_eq((load(str(e.get("path"))) as Texture2D).get_height(), int(s.CASTLE_HEIGHT), "fallback %s height" % key)
	var v = _vista()
	assert_true(v.use_vista_art(s.VISTA_ART_FALLBACKS[0]), "the vista can switch to the hand-pixel fallback")
	assert_false(v.use_vista_art("no_such_castle"), "a missing key is refused")
	assert_eq(v.art_key(), s.VISTA_ART_FALLBACKS[0], "a refused key leaves the current art alone")


func test_the_sprite_matches_the_height_the_framing_tests_assume() -> void:
	var s: GDScript = load(CASTLE_VISTA)
	var tex: Texture2D = load(str(s.vista_art_entry(s.VISTA_ART_KEY).get("path")))
	assert_eq(tex.get_height(), int(s.CASTLE_HEIGHT),
		"CASTLE_HEIGHT drives test_castle_vista_visibility_regression's framing span; keep it equal to the art")
	assert_eq(s.CASTLE_SCALE, 1.0, "1 art px = 1 world px, like the village facades")
	var view_w: float = 1280.0 / 2.0
	assert_true(tex.get_width() <= view_w, "the whole castle must fit the pan's view width")


func test_the_treeline_art_loads_and_says_stand_in() -> void:
	var s: GDScript = load(CASTLE_VISTA)
	var e: Dictionary = s.vista_art_entry(s.TREE_ART_KEY)
	assert_false(e.is_empty(), "manifest vista_art.%s must exist" % s.TREE_ART_KEY)
	assert_true(str(e.get("source", "")).begins_with("STAND-IN, NOT ARTIST"),
		"the treeline is a stand-in, not the artist's; its provenance must say so up front")
	var paths: Variant = e.get("paths", [])
	assert_true(paths is Array and (paths as Array).size() >= 2,
		"the treeline needs more than one tree so the row does not comb")
	for path in paths:
		assert_true(ResourceLoader.exists(str(path)), "treeline art must be on disk: %s" % path)
		var tex: Texture2D = load(str(path))
		assert_not_null(tex, "treeline texture must load: %s" % path)
		assert_true(tex.get_height() <= 48, "a distant tree should stay inside the old triangle band: %s is %d px tall" % [path, tex.get_height()])
		assert_true(tex.get_width() <= 28, "a distant tree should stay skinny enough to tile: %s is %d px wide" % [path, tex.get_width()])
	var v = _vista()
	assert_true(v.has_drawn_treeline(), "the live village must draw the treeline sprites, not the triangle fallback")
	assert_eq(v.tree_art_count(), (paths as Array).size(), "every listed tree must load")
	assert_eq(s.TREE_SPACING, 16.0, "sprite trees are wider than the old triangles; they need tighter spacing")
