extends GutTest

## The field menu's own footer re-derives when a pad comes or goes (test_unplugging_your_pad_reaches_the_screen_you_are_on),
## but the screens it OPENS built their footers once: unplug the pad inside Equipment and the footer kept naming Ⓑ and LB.
## Headless has no pads, so each arm writes a SENTINEL over the footer and asserts the screen re-derived it.

const SENTINEL := "ZZZ_STALE_SENTINEL"
const SCREENS := [
	"res://src/ui/AbilitiesMenu.gd",
	"res://src/ui/EquipmentMenu.gd",
	"res://src/ui/ItemsMenu.gd",
	"res://src/ui/JobMenu.gd",
	"res://src/ui/QuestLog.gd",
	"res://src/ui/BossSelectorMenu.gd",
	"res://src/ui/PartyStatusScreen.gd",
	"res://src/ui/StatusMenu.gd",
	"res://src/ui/CutsceneGallery.gd",
	"res://src/ui/LensMenu.gd",
	"res://src/ui/WorldMapMenu.gd",
	"res://src/ui/FastTravelMenu.gd",
	"res://src/ui/TeleportMenu.gd",
	"res://src/ui/BestiaryMenu.gd",
	"res://src/ui/JukeboxMenu.gd",
	"res://src/ui/PartyChatMenu.gd",
	"res://src/ui/SaveScreen.gd",
	"res://src/ui/FormationsMenu.gd",
	"res://src/ui/RecordsMenu.gd",
	"res://src/ui/CompanionAskMenu.gd",
	"res://src/ui/CharacterCreationScreen.gd",
	"res://src/ui/VirtualKeyboard.gd",
	"res://src/ui/RebalanceReviewPanel.gd",
	"res://src/ui/RebalanceHistoryPanel.gd",
]
## A word only the footer carries, per screen; most say RClick, five do not.
const MARKERS := {"BossSelectorMenu.gd": "Navigate", "PartyStatusScreen.gd": "Switch member", "LensMenu.gd": "] Assign", "FastTravelMenu.gd": "to page", "JukeboxMenu.gd": "Stop & Back", "FormationsMenu.gd": "Browse", "RecordsMenu.gd": " Close", "CompanionAskMenu.gd": " Ask ", "CharacterCreationScreen.gd": "] Next Char", "VirtualKeyboard.gd": ":Type", "RebalanceReviewPanel.gd": " Dismiss", "RebalanceHistoryPanel.gd": "/Esc] Close"}
## The action each footer derives a button from; most name Back, Crystal Warp names only its paging shoulders.
const DERIVED_FROM := {"FastTravelMenu.gd": "battle_defer"}


func _labels(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is Label:
			out.append(c)
		_labels(c, out)


func _footer(menu: Node) -> Label:
	var marker: String = MARKERS.get((menu.get_script() as Script).resource_path.get_file(), "RClick")
	var found: Array = []
	_labels(menu, found)
	for l in found:
		if marker in (l as Label).text:
			return l
	return null


func _any_label_says(menu: Node, text: String) -> bool:
	var found: Array = []
	_labels(menu, found)
	for l in found:
		if (l as Label).text == text:
			return true
	return false


func _second() -> Combatant:
	var c := Combatant.new()
	c.combatant_name = "Beta"
	return c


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
		"AbilitiesMenu.gd", "JobMenu.gd", "StatusMenu.gd": m.setup(pc, [pc])
		"PartyStatusScreen.gd": m.setup([pc, autofree(_second())], 0)
		"EquipmentMenu.gd": m.setup(pc, [], [], [])
		"ItemsMenu.gd": m.setup([pc], {"potion": 3})  # one item, so target-select has a row to build rather than aborting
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
			var action: String = DERIVED_FROM.get(path.get_file(), "ui_cancel")
			assert_true(f.text.contains(InputProfileManager.hint_for_action(action)),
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


func _enum(path: String, enum_name: String, key: String) -> int:
	return int((load(path) as GDScript).get_script_constant_map()[enum_name][key])


## The rebuild is the screen's own redraw, so the player's place must survive it: a pad change mid-pick
## leaves the same sub-mode, the same row and a footer for that sub-mode (cowir-adhoc's #629 question).
func test_a_pad_change_keeps_the_players_place() -> void:
	var specs := [
		["res://src/ui/EquipmentMenu.gd", {"mode": _enum("res://src/ui/EquipmentMenu.gd", "Mode", "ITEM_SELECT"), "selected_slot": 2}],
		["res://src/ui/ItemsMenu.gd", {"mode": 1, "selected_item_index": 0, "selected_target_index": 0}],
		["res://src/ui/JobMenu.gd", {"mode": _enum("res://src/ui/JobMenu.gd", "Mode", "JOB_SELECT"), "selected_slot": 1}],
		["res://src/ui/AbilitiesMenu.gd", {"current_tab": 1, "selected_index": 0}],
		["res://src/ui/PartyStatusScreen.gd", {"focused_index": 1}],
		["res://src/ui/CutsceneGallery.gd", {"_selected_world_idx": 1, "_selected_item_idx": 0}],
		["res://src/ui/LensMenu.gd", {"_selected": 1}],
		["res://src/ui/WorldMapMenu.gd", {"_selected": 3}],
		["res://src/ui/TeleportMenu.gd", {"_selected": 3}],
		["res://src/ui/JukeboxMenu.gd", {"selected_index": 2, "scroll_offset": 0}],
	]
	for spec in specs:
		var m = await _open(spec[0])
		for k in spec[1]:
			m.set(k, spec[1][k])
		m._build_ui()
		for _i in 3:
			await get_tree().process_frame
		var before: Label = _footer(m)
		assert_not_null(before, "CONTROL: %s must have a footer in the chosen sub-mode" % spec[0])
		var before_text: String = before.text if before else ""
		InputProfileManager.input_device_changed.emit(false)
		for _i in 3:
			await get_tree().process_frame
		for k in spec[1]:
			assert_eq(m.get(k), spec[1][k], "%s: a pad change moved the player's %s" % [spec[0], k])
		var after: Label = _footer(m)
		assert_eq(after.text if after else "", before_text,
			"%s: after a pad change the footer must still describe the sub-mode the player is in" % spec[0])


## The Theater fills its list and count outside _build_ui, so a pad rebuild that redraws only the frame shows an empty Theater.
func test_the_theater_keeps_its_list_after_a_pad_change() -> void:
	var m = await _open("res://src/ui/CutsceneGallery.gd")
	var rows_before: int = m._item_rows.size()
	var count_before: String = m._count_label.text
	assert_gt(rows_before, 0, "CONTROL: the Theater must list entries to begin with")
	assert_ne(count_before, "", "CONTROL: the Theater must show its unlock count to begin with")
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_eq(m._item_rows.size(), rows_before, "a pad change emptied the Theater's list")
	assert_eq(m._count_label.text, count_before, "a pad change blanked the Theater's unlock count")


## The Lens screen adds its right-click Back inside _build_ui, so a rebuild must leave ONE live handler, not one per pad change.
## Counted by behaviour: one right-click must close the screen exactly once (a rebuilt blocker is auto-renamed, so a name count reads 0).
func test_a_lens_rebuild_keeps_one_right_click_back() -> void:
	var fresh = await _open("res://src/ui/LensMenu.gd")
	assert_eq(_closes_per_right_click(fresh), 1, "CONTROL: one right-click must close a fresh Lens screen exactly once")
	var m = await _open("res://src/ui/LensMenu.gd")
	for _n in 3:
		InputProfileManager.input_device_changed.emit(false)
		for _i in 3:
			await get_tree().process_frame
	assert_eq(_closes_per_right_click(m), 1, "after three pad changes one right-click must still close the Lens screen exactly once")


func _closes_per_right_click(m: Node) -> int:
	var fired := [0]
	m.closed.connect(func(): fired[0] += 1)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	for c in m.get_children():
		if c is Control and not c.is_queued_for_deletion() and not c.gui_input.get_connections().is_empty():
			c.gui_input.emit(ev)
	return fired[0]


## The World Map highlights its card outside _build_ui, so a pad rebuild that redraws only the cards leaves none lit.
func test_the_world_map_keeps_its_highlight_after_a_pad_change() -> void:
	var m = await _open("res://src/ui/WorldMapMenu.gd")
	m._selected = 3
	m._highlight()
	var lit_before: Color = (m._world_cards[3].get_node("CardBG") as ColorRect).color
	assert_ne(lit_before, m.PANEL_COLOR, "CONTROL: the selected card must be lit before the pad changes")
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_eq(m._selected, 3, "a pad change moved the World Map's selection")
	assert_eq((m._world_cards[3].get_node("CardBG") as ColorRect).color, lit_before,
		"a pad change left the World Map's selected card unlit")


## Crystal Warp's _build_ui appends without clearing, so a pad rebuild must leave ONE copy of each row, with the selection still lit.
func test_crystal_warp_keeps_one_list_after_a_pad_change() -> void:
	var m = await _open("res://src/ui/FastTravelMenu.gd")
	m._rows = [
		{"id": "a", "label": "Alpha", "spawn": "default", "cost": 50, "affordable": true},
		{"id": "b", "label": "Beta", "spawn": "default", "cost": 150, "affordable": true},
		{"id": "c", "label": "Gamma", "spawn": "default", "cost": 250, "affordable": false},
	]
	m._selected = 2
	m._refresh_for_pad()
	for _i in 3:
		await get_tree().process_frame
	assert_eq(_live_labels_saying(m, "Gamma"), 1, "CONTROL: a rebuilt Crystal Warp must list each crystal once")
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_eq(_live_labels_saying(m, "Gamma"), 1, "a pad change stacked a second copy of Crystal Warp's list")
	assert_eq(m._highlight_refs.size(), 3, "a pad change left Crystal Warp holding stale row highlights")
	assert_eq(m._selected, 2, "a pad change moved Crystal Warp's selection")
	assert_eq((m._highlight_refs[2] as ColorRect).color, m.SELECTED_COLOR, "a pad change left the selected crystal unlit")


func _live_labels_saying(m: Node, text: String) -> int:
	var found: Array = []
	_labels(m, found)
	var n := 0
	for l in found:
		if (l as Label).text == text:
			n += 1
	return n


## The Bestiary re-derives its footer IN PLACE rather than rebuilding: the same footer node, the same detail pane, one footer.
func test_the_bestiary_refreshes_its_footer_in_place() -> void:
	var m = await _open("res://src/ui/BestiaryMenu.gd")
	var footer_before = m._footer
	var detail_before = m._detail_scroll
	assert_not_null(footer_before, "CONTROL: the Bestiary must build a footer")
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_same(m._footer, footer_before, "a pad change rebuilt the Bestiary instead of re-deriving its footer")
	assert_same(m._detail_scroll, detail_before, "a pad change rebuilt the Bestiary's detail pane")
	assert_eq(_live_labels_saying(m, m._footer.text), 1, "a pad change left the Bestiary with a second footer")


## Party Chat re-derives its hint IN PLACE: the same hint node, the list still ending above it, and the list rows untouched.
func test_party_chat_refits_its_hint_in_place() -> void:
	var m = await _open("res://src/ui/PartyChatMenu.gd")
	var hint_before = m._hint_label
	var rows_before = m._rows_container
	assert_not_null(hint_before, "CONTROL: Party Chat must build its hint")
	assert_true(m._hint_label.position.y >= 0.0 and m._scroll.size.y > 0.0,
		"CONTROL: as built, Party Chat's hint sits inside its panel and the list has height (hint y %s, list h %s)" % [m._hint_label.position.y, m._scroll.size.y])
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_same(m._hint_label, hint_before, "a pad change rebuilt Party Chat instead of re-deriving its hint")
	assert_same(m._rows_container, rows_before, "a pad change rebuilt Party Chat's list")
	assert_true(m._scroll.position.y + m._scroll.size.y <= m._hint_label.position.y and m._scroll.size.y > 0.0,
		"after a pad change Party Chat's list must still end above its hint and keep its height")


## The Save screen re-derives its captions IN PLACE, so a pad change while "Overwrite?" is open keeps the dialog and re-names its buttons.
func test_a_pad_change_keeps_the_overwrite_dialog_and_renames_it() -> void:
	var m = await _open("res://src/ui/SaveScreen.gd")
	m._show_overwrite_confirmation(0)
	var overlay = m._confirm_overlay
	var hint: Label = m._confirm_hint
	assert_not_null(hint, "CONTROL: the overwrite dialog must carry a hint naming Confirm and Cancel")
	if hint == null:
		return
	hint.text = SENTINEL
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_true(is_instance_valid(overlay) and not overlay.is_queued_for_deletion(), "a pad change closed the overwrite dialog")
	assert_same(m._confirm_overlay, overlay, "a pad change replaced the overwrite dialog")
	assert_ne(hint.text, SENTINEL, "a pad change left the overwrite dialog naming the old buttons")


## Formations re-derives its hint IN PLACE: one hint, one page, and still exactly one right-click close.
func test_formations_refreshes_its_hint_in_place() -> void:
	var m = await _open("res://src/ui/FormationsMenu.gd")
	var hint_before = m._hint
	var list_before = m._list
	assert_not_null(hint_before, "CONTROL: Formations must build its hint")
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_same(m._hint, hint_before, "a pad change rebuilt Formations instead of re-deriving its hint")
	assert_same(m._list, list_before, "a pad change rebuilt Formations' list")
	assert_eq(_closes_per_right_click(m), 1, "after a pad change one right-click must still close Formations exactly once")


## Records re-derives its hint IN PLACE: one hint, one list, no second page stacked on the first.
func test_records_refreshes_its_hint_in_place() -> void:
	var m = await _open("res://src/ui/RecordsMenu.gd")
	var hint_before = m._hint
	var list_before = m._list
	var kids_before: int = m.get_child_count()
	assert_not_null(hint_before, "CONTROL: Records must build its hint")
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_same(m._hint, hint_before, "a pad change rebuilt Records instead of re-deriving its hint")
	assert_same(m._list, list_before, "a pad change rebuilt Records' list")
	assert_eq(m.get_child_count(), kids_before, "a pad change stacked a second Records page on the first")


## Companion Ask re-derives its hint IN PLACE: the same box, the answer still showing, and the hint still inside the box.
func test_companion_ask_keeps_its_answer_after_a_pad_change() -> void:
	var m = await _open("res://src/ui/CompanionAskMenu.gd")
	var box_before = m._box
	var said: String = m.shown_text()
	assert_ne(said, "", "CONTROL: Companion Ask must open with a greeting showing")
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_same(m._box, box_before, "a pad change rebuilt Companion Ask's speech box")
	assert_eq(m.shown_text(), said, "a pad change replaced what the companion was saying")
	assert_true(m._hint.position.y + m._hint.size.y <= m._box.size.y + 0.5,
		"after a pad change the hint must still sit inside the speech box")


## Character creation re-derives its bar and its name grid's hint IN PLACE: a rebuild would drop the grid and the name being typed.
func test_character_creation_keeps_its_name_grid_after_a_pad_change() -> void:
	var m = await _open("res://src/ui/CharacterCreationScreen.gd")
	m._show_name_grid()
	await get_tree().process_frame
	var grid = m._name_grid
	var grid_hint = m._name_grid_hint
	var bar = m._instructions
	assert_not_null(grid_hint, "CONTROL: the name grid must build its hint")
	assert_string_contains(grid_hint.text, " Done", "CONTROL: the name grid's hint names Done")
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_same(m._name_grid, grid, "a pad change closed or rebuilt the open name grid")
	assert_same(m._name_grid_hint, grid_hint, "a pad change rebuilt the name grid's hint")
	assert_same(m._instructions, bar, "a pad change rebuilt the instruction bar")
	assert_true(is_instance_valid(grid) and not grid.is_queued_for_deletion(), "the name grid must still be open")


## The name keyboard rebuilds (its help line sizes the panel) and keeps the title, the name typed so far, the cursor and the case.
func test_the_name_keyboard_keeps_the_name_after_a_pad_change() -> void:
	var m = await _open("res://src/ui/VirtualKeyboard.gd")
	m.setup("Name your hero", "Ada", 12)
	m.char_set = 1
	m._refresh_keys()
	m.cursor_row = 2
	m.cursor_col = 3
	m._update_cursor()
	var kids_before: int = m.get_child_count()
	var cursor_before: Vector2 = m._cursor_rect.position
	assert_eq(m._title_label.text, "Name your hero", "CONTROL: setup titled the keyboard")
	InputProfileManager.input_device_changed.emit(false)
	for _i in 3:
		await get_tree().process_frame
	assert_eq(m.get_child_count(), kids_before, "a pad change stacked a second keyboard on the first")
	assert_eq(m._title_label.text, "Name your hero", "a pad change dropped the keyboard's title")
	assert_string_contains(m._input_display.text, "Ada", "a pad change dropped the name being typed")
	assert_eq([m.cursor_row, m.cursor_col, m.char_set], [2, 3, 1], "a pad change moved the cursor or the case")
	assert_eq(m._cursor_rect.position, cursor_before, "the cursor box must sit on the same key after the rebuild")
