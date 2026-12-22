extends GutTest

## The Theater listed res://data/cutscenes each time it opened. On Android that asks the system about every file, one at a time, so with 200+ scenes the TV could freeze.
## It now names its files, so this keeps the names equal to the folder: a scene missing from the list would silently never appear.

const DIR := "res://data/cutscenes"
const GdSource = preload("res://test/unit/helpers/gd_source.gd")


func _on_disk() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".json") and not f.begins_with("."):
			out.append(f.trim_suffix(".json"))
	out.sort()
	return out


func test_the_list_is_the_folder() -> void:
	var disk := _on_disk()
	assert_gt(disk.size(), 200, "CONTROL: the scene folder is read (%d)" % disk.size())
	var listed: Array = Array(CutsceneGallery.SCENE_FILES)
	var missing := disk.filter(func(n): return not listed.has(n))
	var stale := listed.filter(func(n): return not disk.has(n))
	assert_eq(missing, [], "add to CutsceneGallery.SCENE_FILES, or the Theater never shows it")
	assert_eq(stale, [], "CutsceneGallery.SCENE_FILES names a file that is gone; remove it")
	assert_eq(listed, disk, "keep SCENE_FILES sorted and without repeats; the Theater shows scenes in this order")


func test_opening_the_theater_lists_no_folder() -> void:
	var code := GdSource.code_of("res://src/ui/CutsceneGallery.gd")
	assert_true(code.contains("SCENE_FILES"), "CONTROL: the Theater's source is read")
	for call in ["DirAccess", "list_dir_begin", "ResourceLoader.list_directory"]:
		assert_false(code.contains(call), "%s in the Theater puts the folder listing back on the TV" % call)
