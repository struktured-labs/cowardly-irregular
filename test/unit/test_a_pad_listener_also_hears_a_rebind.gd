extends GutTest

## A screen that re-derives its button captions when a pad comes or goes must also re-derive them on
## a rebind, a profile cycle and the Nintendo toggle. None of those fires joy_connection_changed, and
## the toggle swaps Confirm and Back, so a joy-only listener names them inverted until it is rebuilt.
## Found one screen at a time (How to Play, both rule editors, the grind console, summary, dashboard,
## the party-chat chip); this walks src/ui so the next one stops at pre-ready instead.

const ROOT := "res://src/ui"
const JOY := "Input.joy_connection_changed.connect("
const JOY_STRING_FORM := "connect(\"joy_connection_changed\""  # Input.connect("joy_connection_changed", ...) wires the same signal
## A file that listens for pads but derives nothing from the bindings: path -> why. Empty since the grind legend began placing Exit and Pause by binding.
const EXEMPT := {}


func _walk(dir: String, out: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_walk(dir.path_join(d), out)


func _listeners() -> Array:
	var files: Array = []
	_walk(ROOT, files)
	var out: Array = []
	for p in files:
		if _listens_for_pads(FileAccess.get_file_as_string(p)):
			out.append(p)
	return out


func _listens_for_pads(src: String) -> bool:
	return src.contains(JOY) or src.contains(JOY_STRING_FORM)


func _hears_a_rebind(src: String) -> bool:
	return src.contains("bindings_changed.connect(") or src.contains("connect(\"bindings_changed\"") or src.contains("PadCaptionRefresh.watch(")


func test_every_pad_listener_in_src_ui_also_hears_a_rebind() -> void:
	var listeners := _listeners()
	assert_gt(listeners.size(), 5, "CONTROL: the walk must find the screens that listen for pads, got %d" % listeners.size())
	var deaf: Array = []
	for p in listeners:
		if EXEMPT.has(p):
			continue
		if not _hears_a_rebind(FileAccess.get_file_as_string(p)):
			deaf.append(p)
	assert_eq(deaf.size(), 0, ("%s: these re-derive captions when a pad comes or goes but not on a rebind or the Nintendo toggle, "
		+ "so they keep naming the old (or swapped) buttons: connect InputProfileManager.bindings_changed or use PadCaptionRefresh.watch") % ", ".join(deaf))


## An exemption that no longer listens, or now hears a rebind anyway, is stale: it would excuse the next file to take its name.
func test_every_exemption_is_still_a_deaf_listener() -> void:
	var listeners := _listeners()
	assert_gt(listeners.size(), 5, "CONTROL: the walk must find the screens that listen for pads, got %d" % listeners.size())
	for p in EXEMPT:
		assert_true(p in listeners, "%s is exempt but no longer listens for pads; drop it from EXEMPT" % p)
		assert_false(_hears_a_rebind(FileAccess.get_file_as_string(p)), "%s is exempt but now hears a rebind; drop it from EXEMPT" % p)


## The detector must say YES on a file that is deaf, or a clean result means nothing.
func test_the_detector_flags_a_deaf_listener() -> void:
	assert_true(_listens_for_pads("\tInput.connect(\"joy_connection_changed\", _on_joy)\n"), "CONTROL: the string-form connect must count as a pad listener")
	assert_true(_listens_for_pads("\t" + JOY + "_on_joy)\n"), "CONTROL: the method-form connect must count as a pad listener")
	assert_false(_hears_a_rebind("func _ready():\n\t" + JOY + "_on_joy)\n"), "CONTROL: a joy-only source must read as deaf")
	assert_true(_hears_a_rebind("\tInputProfileManager.bindings_changed.connect(_on_b)\n"), "CONTROL: a bindings_changed connect must read as hearing")
	assert_true(_hears_a_rebind("\tPadCaptionRefresh.watch(self, _r)\n"), "CONTROL: a PadCaptionRefresh watch must read as hearing")
