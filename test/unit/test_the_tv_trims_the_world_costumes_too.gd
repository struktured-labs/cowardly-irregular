extends GutTest
## The TV trimmed only World 1's battle strips: from World 2 on the party wore full 256 px costume sheets, 71 MB against 47.

const Loader := preload("res://src/battle/sprites/HybridSpriteLoader.gd")
const Packer := preload("res://tools/android/pack_party.gd")
const ROOT := "user://tv_costume_test/"

var _world: int
var _root: String


func before_each() -> void:
	_world = GameState.current_world
	_root = Loader.packs_root


func after_each() -> void:
	GameState.current_world = _world
	Loader.packs_root = _root
	Loader.pack_misses.clear()
	_wipe(ROOT)


func _wipe(dir: String) -> void:
	for sub in DirAccess.get_directories_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
		_wipe(dir.path_join(sub))
		DirAccess.remove_absolute(dir.path_join(sub))
	for f in DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray():
		DirAccess.remove_absolute(dir.path_join(f))


func _manifest() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/sprite_manifest.json"))


func _strips() -> Dictionary:
	return Packer.strips(_manifest(), ProjectSettings.globalize_path("res://").trim_suffix("/"))


func _pack(path: String, size: Vector2i) -> void:
	DirAccess.make_dir_recursive_absolute(ROOT + path.get_base_dir())
	assert_true(Packer.pack_strip(ProjectSettings.globalize_path("res://" + path), ROOT + path + ".res", size), "packed " + path)


## The full logical frame, transparent borders put back, whichever way it was stored.
func _drawn(tex: AtlasTexture) -> PackedByteArray:
	var full := Image.create(int(tex.get_width()), int(tex.get_height()), false, Image.FORMAT_RGBA8)
	var sheet := tex.atlas.get_image()
	if sheet.is_compressed():
		sheet.decompress()
	sheet.convert(Image.FORMAT_RGBA8)
	full.blit_rect(sheet, Rect2i(tex.region), Vector2i(tex.margin.position))
	return full.get_data()


func test_the_packer_knows_every_costumed_world() -> void:
	assert_eq(Packer.COSTUMES, Loader.WORLD_SUFFIXES.slice(1), "a world the loader dresses for and the packer does not is read whole")


func test_every_costume_the_battle_can_wear_is_trimmed() -> void:
	var strips := _strips()
	var sheets: Dictionary = _manifest()["sheets"]
	var costumes := 0
	var missing: Array[String] = []
	for job in sheets:
		var folder: String = str(sheets[job]["path"]).trim_prefix("res://")
		if folder.ends_with("_sdxl") or folder.ends_with("_artist") or int(sheets[job].get("frame_width", 0)) < 128:
			continue
		for anim in sheets[job]["animations"]:
			for world in Loader.WORLD_SUFFIXES.slice(1):
				var path := "%s/%s_%s.png" % [folder, anim, world]
				if anim in ["idle", "walk"]:
					assert_false(strips.has(path), path + " stays whole for the portrait and field readers")
				elif ResourceLoader.exists("res://" + path):
					costumes += 1
					if not strips.has(path):
						missing.append(path)
	assert_gt(costumes, 100, "CONTROL: the party has costumes on disk")
	assert_eq(missing, [] as Array[String], "a costume the packer skips")


func test_a_trimmed_costume_draws_the_same_frames_at_the_same_pace() -> void:
	var strips := _strips()
	var costume := ""
	for path in strips:
		if path.ends_with("_suburban.png"):
			costume = path
			break
	assert_ne(costume, "", "FLOOR: a World 2 costume to try")
	var base := costume.replace("_suburban.png", ".png")
	var anim := base.get_file().get_basename()
	var sheet: Dictionary
	for job in _manifest()["sheets"]:
		var spec: Dictionary = _manifest()["sheets"][job]
		if str(spec["path"]).trim_prefix("res://") == base.get_base_dir():
			sheet = spec
	GameState.current_world = 2
	Loader.packs_root = ""
	var whole := Loader._load_external_sheet(sheet, "")
	for path in [costume, base]:
		_pack(path, strips[path])
	Loader.packs_root = ROOT
	assert_eq(Loader.pack_misses, {}, "off the TV nothing is a miss")
	var trimmed := Loader._load_external_sheet(sheet, "")
	assert_gt(Loader.pack_misses.size(), 0, "a sheet with no strip is recorded for the TV log")
	assert_false(Loader.pack_misses.has("res://" + costume), "the trimmed costume is not a miss")
	for path in Loader.pack_misses:
		assert_false(path.get_file().begins_with("idle") or path.get_file().begins_with("walk"), path + " is whole on purpose")

	assert_eq(trimmed.get_frame_count(anim), whole.get_frame_count(anim))
	assert_eq(trimmed.get_animation_speed(anim), whole.get_animation_speed(anim), "the pace is still matched to the base sheet")
	var kept := 0
	var full := 0
	for i in whole.get_frame_count(anim):
		var a := whole.get_frame_texture(anim, i) as AtlasTexture
		var b := trimmed.get_frame_texture(anim, i) as AtlasTexture
		assert_true(b.has_meta("figure_rect"), "frame %d came from the trimmed strip" % i)
		assert_eq(b.get_size(), a.get_size(), "frame %d keeps its logical size" % i)
		var seen := _visible(_drawn(a))
		assert_gt(seen.size(), 0, "CONTROL: frame %d has art" % i)
		assert_true(_visible(_drawn(b)) == seen, "frame %d draws the same visible pixels" % i)
		kept += int(b.region.get_area())
		full += int(a.region.get_area())
	assert_lt(kept, full, "and it holds fewer pixels (%d of %d)" % [kept, full])


## Colour under zero alpha is not drawn, so it does not count.
func _visible(rgba: PackedByteArray) -> PackedByteArray:
	var px := rgba.to_int32_array()
	for i in px.size():
		if rgba[i * 4 + 3] == 0:
			px[i] = 0
	return px.to_byte_array() if rgba.size() > 0 else rgba


func test_other_platforms_never_look_for_a_trimmed_strip() -> void:
	assert_eq(Loader.packs_root, "", "this run is not the TV build")
	assert_null(Loader.packed_strip("res://assets/sprites/jobs/mage/victory.png"))
