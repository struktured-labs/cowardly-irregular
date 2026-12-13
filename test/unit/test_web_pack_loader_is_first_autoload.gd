extends GutTest
## WebPackLoader must be the first autoload so music packs are mounted before
## SoundManager (and anyone else) looks up res://assets/audio/music/*.


func test_web_pack_loader_is_the_first_autoload() -> void:
	var txt := FileAccess.get_file_as_string("res://project.godot")
	assert_false(txt.is_empty(), "project.godot must be readable")
	var start := txt.find("[autoload]")
	assert_true(start >= 0, "project.godot has no [autoload] section")
	var rest := txt.substr(start)
	var nxt := rest.find("\n[", 1)
	var block := rest if nxt < 0 else rest.substr(0, nxt)
	var names: Array[String] = []
	for line in block.split("\n"):
		if line.begins_with("[") or line.is_empty() or line.begins_with(";"):
			continue
		var eq := line.find("=")
		if eq > 0:
			names.append(line.substr(0, eq).strip_edges())
	assert_gt(names.size(), 0, "no autoloads parsed")
	assert_eq(names[0], "WebPackLoader",
		"WebPackLoader must be first (got %s). Music packs have to be mounted before SoundManager." % str(names[0]))
	assert_true("SoundManager" in names, "SoundManager missing from autoloads")
	assert_lt(names.find("WebPackLoader"), names.find("SoundManager"),
		"WebPackLoader must precede SoundManager")


func test_web_pack_loader_is_a_noop_off_web() -> void:
	assert_false(OS.has_feature("web"), "this suite is not a web export")
	# If the autoload ran, it returned immediately; no music pack is expected here.
	assert_false(FileAccess.file_exists("index.music.1.pck"),
		"a music pack leaked into the desktop/headless tree")
