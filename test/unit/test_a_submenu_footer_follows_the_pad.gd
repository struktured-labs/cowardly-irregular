extends GutTest

## The field menu's own footer re-derives when a pad comes or goes (test_unplugging_your_pad_reaches_the_screen_you_are_on),
## but the screens it OPENS built their footers once: unplug the pad inside Equipment and the footer kept naming Ⓑ and LB.
## Headless has no pads, so each arm writes a SENTINEL over the footer and asserts the screen re-derived it.

const SENTINEL := "ZZZ_STALE_SENTINEL"
const MARKER := "RClick"
const SCREENS := [
	"res://src/ui/AbilitiesMenu.gd",
	"res://src/ui/EquipmentMenu.gd",
	"res://src/ui/ItemsMenu.gd",
	"res://src/ui/JobMenu.gd",
	"res://src/ui/QuestLog.gd",
]


func _labels(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is Label:
			out.append(c)
		_labels(c, out)


func _footer(menu: Node) -> Label:
	var found: Array = []
	_labels(menu, found)
	for l in found:
		if MARKER in (l as Label).text:
			return l
	return null


func _any_label_says(menu: Node, text: String) -> bool:
	var found: Array = []
	_labels(menu, found)
	for l in found:
		if (l as Label).text == text:
			return true
	return false


func _open(path: String) -> Node:
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	add_child_autofree(sv)
	var pc := Combatant.new()
	pc.combatant_name = "Alpha"
	autofree(pc)
	var m: Control = load(path).new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	sv.add_child(m)
	match path.get_file():
		"AbilitiesMenu.gd", "JobMenu.gd": m.setup(pc, [pc])
		"EquipmentMenu.gd": m.setup(pc, [], [], [])
		"ItemsMenu.gd": m.setup([pc], {})
		"QuestLog.gd": m.setup()
	for _i in 3:
		await get_tree().process_frame
	return m


func _stale_after(path: String, fire: Callable) -> String:
	var m = await _open(path)
	var f: Label = _footer(m)
	if f == null:
		return "no footer"
	f.text = SENTINEL
	fire.call()
	for _i in 3:
		await get_tree().process_frame
	if _any_label_says(m, SENTINEL):
		return "stale"
	return "rebuilt" if _footer(m) != null else "footer lost"


## CONTROL: each footer is derived to begin with, or the arms below rewrite a constant with itself.
func test_each_footer_is_derived_to_begin_with() -> void:
	for path in SCREENS:
		var m = await _open(path)
		var f: Label = _footer(m)
		assert_not_null(f, "CONTROL: %s must build a footer naming Back/Close" % path)
		if f:
			assert_true(f.text.contains(InputProfileManager.hint_for_action("ui_cancel")),
				"CONTROL: %s's footer must be derived, got '%s'" % [path, f.text])


## CONTROL: with nothing fired the sentinel survives, so a green below is the signal's doing.
func test_a_footer_left_alone_keeps_the_sentinel() -> void:
	for path in SCREENS:
		assert_eq(await _stale_after(path, func(): pass), "stale",
			"CONTROL: %s re-derived its footer with no signal; the arms below would prove nothing" % path)


func test_a_pad_leaving_rebuilds_the_footer() -> void:
	for path in SCREENS:
		assert_eq(await _stale_after(path, func(): InputProfileManager.input_device_changed.emit(false)), "rebuilt",
			"%s: the pad went away and the footer kept naming its buttons" % path)


func test_a_pad_arriving_rebuilds_the_footer() -> void:
	for path in SCREENS:
		assert_eq(await _stale_after(path, func(): InputProfileManager.input_device_changed.emit(true)), "rebuilt",
			"%s: a pad arrived and the footer kept naming keyboard keys" % path)


func test_a_rebind_rebuilds_the_footer() -> void:
	for path in SCREENS:
		assert_eq(await _stale_after(path, func(): InputProfileManager.bindings_changed.emit()), "rebuilt",
			"%s: the bindings moved and the footer kept naming the old buttons" % path)


## A closed screen must not answer: the watcher dies with it, so a later pad change reaches nothing freed.
func test_a_freed_screen_stops_listening() -> void:
	var before: int = InputProfileManager.input_device_changed.get_connections().size()
	var m = await _open(SCREENS[1])
	assert_gt(InputProfileManager.input_device_changed.get_connections().size(), before,
		"CONTROL: opening the screen must connect a watcher")
	m.free()
	assert_eq(InputProfileManager.input_device_changed.get_connections().size(), before,
		"freeing the screen must take its watcher's connection with it")
