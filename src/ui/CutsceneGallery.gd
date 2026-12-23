extends Control
class_name CutsceneGallery

## Theater — replay any previously-seen cutscene from the overworld menu.
## (File keeps its legacy class name for save/compat, but the displayed UI
## and menu entry are both "Theater".)
##
## Discovery tracking: a cutscene's `set_flag` step names the flag it sets
## on completion. We look up `cutscene_flag_<flag>` in GameState and show
## the entry only when that flag is true. NOT_IN_THEATER names the few
## scenes left out, each with its reason.
##
## Replay: selecting an entry plays the cutscene inline via CutsceneDirector
## and returns focus to the Theater when it finishes.

signal closed()

const BG_COLOR := Color(0.05, 0.04, 0.08, 0.95)
const PANEL_COLOR := Color(0.1, 0.1, 0.15)
const BORDER_LIGHT := RetroPanel.BORDER_LIGHT
const BORDER_SHADOW := RetroPanel.BORDER_SHADOW
const TEXT_COLOR := Color(1.0, 1.0, 1.0)
const DIM_COLOR := Color(0.55, 0.55, 0.65)
const ACCENT := Color(1.0, 0.92, 0.55)
const LOCKED_COLOR := Color(0.46, 0.46, 0.54)
const FOOTER_GAP := "   "  # between footer entries; pack_footer wraps only here

## The only scenes the Theater leaves out, each with why. Every other scene is listed, locked until seen.
const NOT_IN_THEATER := {
	"world1_guidance_capital": "a Party Chat tip, which Party Chat replays",
	"world1_guidance_cave": "a Party Chat tip, which Party Chat replays",
	"world1_guidance_forest": "a Party Chat tip, which Party Chat replays",
	"world2_guidance_explore": "a Party Chat tip, which Party Chat replays",
	"world3_guidance_mechanism": "a Party Chat tip, which Party Chat replays",
	"world4_guidance_director": "a Party Chat tip, which Party Chat replays",
	"world5_guidance_core": "a Party Chat tip, which Party Chat replays",
	"world6_guidance_question": "a Party Chat tip, which Party Chat replays",
	"world2_oak_street_npcs": "nothing plays it: Oak Street has no map",
	"world1_arbiter_intro": "nothing plays it: world1_arbiter_encounter introduces this Masterite",
	"world1_curator_intro": "nothing plays it: world1_curator_encounter introduces this Masterite",
	"world1_tempo_intro": "nothing plays it: world1_tempo_encounter introduces this Masterite",
	"world1_warden_intro": "nothing plays it: world1_warden_encounter introduces this Masterite",
	"world2_arbiter_intro": "nothing plays it: world2_chapter4 is this Masterite's intro, and playing this would cancel it",
	"world3_warden_intro": "nothing plays it: Assembly Core opens with world4_assembly_boss",
	"world4_arbiter_intro": "nothing plays it: Root Process opens with world5_root_process_boss",
	"world5_curator_intro": "nothing plays it: Null Chamber opens with world6_null_chamber_boss",
	"world2_arbiter_defeat": "nothing plays it: this Masterite's farewell has no gate yet, only the fragment after it names it",
	"world2_curator_defeat": "nothing plays it: this Masterite's farewell has no gate yet, only the fragment after it names it",
	"world2_tempo_defeat": "nothing plays it: this Masterite's farewell has no gate yet, only the fragment after it names it",
	"world3_arbiter_defeat": "nothing plays it: this Masterite's farewell has no gate yet, only the fragment after it names it",
	"world3_curator_defeat": "nothing plays it: this Masterite's farewell has no gate yet, only the fragment after it names it",
	"world4_curator_defeat": "nothing plays it: this Masterite's farewell has no gate yet, only the fragment after it names it",
	"world4_tempo_defeat": "nothing plays it: this Masterite's farewell has no gate yet, only the fragment after it names it",
	"world4_warden_defeat": "nothing plays it: this Masterite's farewell has no gate yet, only the fragment after it names it",
	"world5_arbiter_defeat": "nothing plays it: this Masterite's farewell has no gate yet, only the fragment after it names it",
	"world5_tempo_defeat": "nothing plays it: this Masterite's farewell has no gate yet, only the fragment after it names it",
	"world5_warden_defeat": "nothing plays it: this Masterite's farewell has no gate yet, only the fragment after it names it",
	"world2_epilogue": "an unwired epilogue: the World 2-to-3 transition plays without it while it has no completion flag",
	"world3_epilogue": "an unwired epilogue: the World 3-to-4 transition plays without it while it has no completion flag",
	"world4_epilogue": "an unwired epilogue: the World 4-to-5 transition plays without it while it has no completion flag",
	"world5_epilogue": "an unwired epilogue: the World 5-to-6 transition plays without it while it has no completion flag",
	"world3_tempo_defeat": "named only by the completion map: no gate returns it until the Tempo of the Shift aftermath is dispatched",
}

const WORLD_NAMES := {
	1: "Medieval", 2: "Suburban", 3: "Steampunk",
	4: "Industrial", 5: "Digital", 6: "Abstract",
}

var _items_by_world: Dictionary = {}     # int world -> Array[{id,title,unlocked}]
var _world_order: Array = []             # ascending list of worlds that have entries
var _selected_world_idx: int = 0
var _selected_item_idx: int = 0

var _world_tabs: Array[Label] = []
var _item_rows: Array[Label] = []
var _title_label: Label
var _count_label: Label
var _footer: Label
var _item_scroll: ScrollContainer
var _item_container: VBoxContainer
var _playing: bool = false
var _cutscene_director: Node = null
## Text Size factor this build was laid out at; geometry scales by it, 1.0 is the authored layout.
var _k := 1.0


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_scan_cutscenes()
	_build_ui()
	_update_display()
	PadCaptionRefresh.watch(self, _refresh_for_pad)  # footer names the pad; rebuild when it comes, goes or is rebound


## A pad rebuild redraws the frame AND refills it: _build_ui alone leaves the list and count empty.
func _refresh_for_pad() -> void:
	_build_ui()
	_update_display()


func _scan_cutscenes() -> void:
	_items_by_world.clear()
	_world_order.clear()

	var parsed: Array = []
	for scene in SCENE_FILES:
		var filename: String = scene + ".json"
		var path := "res://data/cutscenes/" + filename
		# Tick 274: 4-stage loud-fail (matches BestiarySystem._load_json
		# pattern from ticks 28-31). Pre-fix every error path silently
		# skipped, so a malformed cutscene file vanished from the gallery
		# without any diagnostic surface — symptom looked like "the
		# cutscene was never authored" when in fact it just failed to
		# parse.
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			push_warning("[CutsceneGallery] %s exists but FileAccess.open failed — entry skipped" % path)
			continue
		var json := JSON.new()
		var parse_result := json.parse(f.get_as_text())
		if parse_result != OK:
			push_warning("[CutsceneGallery] %s parse error: %s — entry skipped" % [path, json.get_error_message()])
			continue
		if not (json.data is Dictionary):
			push_warning("[CutsceneGallery] %s parsed but root is not a Dictionary — entry skipped" % path)
			continue
		var data: Dictionary = json.data
		var id: String = data.get("id", "")
		var title: String = data.get("title", filename.replace(".json", ""))
		var world: int = data.get("world", 0)

		if id == "" or world <= 0:
			continue
		if NOT_IN_THEATER.has(id):
			continue

		var flags: Array[String] = []
		for step in data.get("steps", []):
			if step is Dictionary and step.get("type") == "set_flag" and str(step.get("flag", "")) != "":
				flags.append(str(step["flag"]))
		parsed.append({"id": id, "title": title, "world": world, "flags": flags})

	# Which set_flag flags belong to exactly one scene: a shared flag (fool_card_marks is set by all five orreries) unlocked scenes the player had never seen.
	var owners: Dictionary = {}
	for entry in parsed:
		for flag in entry["flags"]:
			owners[flag] = owners.get(flag, 0) + 1

	for entry in parsed:
		var world: int = entry["world"]
		if not _items_by_world.has(world):
			_items_by_world[world] = []
		_items_by_world[world].append({
			"id": entry["id"],
			"title": entry["title"],
			"unlocked": is_scene_seen(entry["id"], entry["flags"], owners),
		})

	_world_order = _items_by_world.keys()
	_world_order.sort()


## Has the player seen this scene? The Director's seen ledger is the truth; the completion-flag map covers saves from before the ledger; a set_flag flag counts only if no other scene sets it.
static func is_scene_seen(id: String, flags: Array, owners: Dictionary, constants: Dictionary = {}) -> bool:
	var gc: Dictionary = constants
	if gc.is_empty() and GameState and "game_constants" in GameState:
		gc = GameState.game_constants
	if gc.get(CutsceneDirector.SEEN_KEY_PREFIX + id, false):
		return true
	var completion: Dictionary = load("res://src/GameLoop.gd").get_script_constant_map().get("_CUTSCENE_COMPLETION_FLAGS", {})
	if completion.has(id) and gc.get(str(completion[id]), false):  # map values carry the cutscene_flag_ prefix already
		return true
	for flag in flags:
		if owners.get(flag, 0) == 1 and gc.get("cutscene_flag_" + str(flag), false):
			return true
	return false


func _build_ui() -> void:
	for child in get_children():
		if child != _cutscene_director:  # a pad rebuild freed the replay mid-scene and left the gallery hidden and deaf
			child.queue_free()
	_world_tabs.clear()
	_item_rows.clear()

	var viewport := get_viewport_rect().size
	if viewport.x == 0:
		viewport = Vector2(1280, 720)
	_k = TextScale.scaled(100) / 100.0

	var bg := ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(PRESET_FULL_RECT)
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)

	_title_label = Label.new()
	_title_label.text = "Theater"
	_title_label.position = Vector2(24, 16)
	_title_label.size = Vector2(300, 32) * _k
	_title_label.add_theme_font_size_override("font_size", TextScale.scaled(26))
	_title_label.add_theme_color_override("font_color", ACCENT)
	_title_label.clip_text = false
	_title_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	add_child(_title_label)

	_count_label = Label.new()
	_count_label.position = Vector2(viewport.x - 260, 22)
	_count_label.size = Vector2(240, 24)
	_count_label.add_theme_font_size_override("font_size", TextScale.scaled(15))
	_count_label.add_theme_color_override("font_color", DIM_COLOR)
	## Left-aligned and placed by its measured width in _place_count: a right-aligned box grows rightward off screen.
	_count_label.clip_text = false
	_count_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	add_child(_count_label)

	# World tab row — clickable with hover-to-select. Tabs size to their text and flow onto a second row when they run out of width.
	var tab_x := 24.0
	var tab_y := 16.0 + 40.0 * _k
	var tab_px := TextScale.scaled(14)
	for i in _world_order.size():
		var w: int = _world_order[i]
		var tab := Label.new()
		tab.text = "W%d · %s" % [w, WORLD_NAMES.get(w, "?")]
		var tab_w: float = maxf(140.0 * _k, _text_w(tab.text, tab_px) + 10.0 * _k)
		if tab_x > 24.0 and tab_x + tab_w > viewport.x - 24.0:
			tab_x = 24.0
			tab_y += 32.0 * _k
		tab.mouse_filter = Control.MOUSE_FILTER_STOP
		tab.add_theme_font_size_override("font_size", tab_px)
		tab.clip_text = false
		tab.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		add_child(tab)
		# Sized only once in the tree: outside it a Label's minimum is measured at the default 16 px and clamps the box wider.
		tab.position = Vector2(tab_x, tab_y)
		tab.size = Vector2(tab_w, 28.0 * _k)
		_world_tabs.append(tab)
		# Click switches the active world tab
		var btn := Button.new()
		btn.flat = true
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.pressed.connect(_on_tab_click.bind(i))
		btn.mouse_entered.connect(_on_tab_hover.bind(i))
		tab.add_child(btn)
		tab_x += tab_w + 10.0 * _k

	# Scrollable list
	_item_scroll = ScrollContainer.new()
	_item_scroll.position = Vector2(24, tab_y + 36.0 * _k)
	_item_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_item_scroll)

	_item_container = VBoxContainer.new()
	_item_container.size_flags_horizontal = SIZE_EXPAND_FILL
	_item_container.add_theme_constant_override("separation", 4)
	_item_scroll.add_child(_item_container)

	_footer = Label.new()
	## Two frozen Nintendo letters: Replay sits on the EAST face (Xbox Ⓑ, PS ○) and Close on the
	## SOUTH (Xbox Ⓐ, PS ✕), so both were inverted on an Xbox pad. Derived (2026-09-16).
	## A control the footer does not advertise is a control nobody finds, so paging is named here too — derived, since MenuPaging binds battle_defer/battle_advance and L/L1/LB are three families' names for one button.
	var foot_px := TextScale.scaled(14)
	_footer.text = pack_footer(footer_entries(), viewport.x - 48, foot_px)
	var foot_h: float = maxf(20.0, wrapped_h(_footer.text, viewport.x - 48, foot_px))
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer.add_theme_font_size_override("font_size", foot_px)
	_footer.add_theme_color_override("font_color", DIM_COLOR)
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_footer)
	_footer.position = Vector2(24, viewport.y - 12 - foot_h)
	_footer.size = Vector2(viewport.x - 48, foot_h)
	_item_scroll.size = Vector2(viewport.x - 48, _footer.position.y - 8 - _item_scroll.position.y)


static func footer_entries() -> Array:
	var entries: Array = ["←/→: World", "↑/↓ / Wheel: Select",
		"%s/%s: Page" % [InputProfileManager.hint_for_action("battle_defer"), InputProfileManager.hint_for_action("battle_advance")],
		"%s / Enter / Click: Replay" % InputProfileManager.hint_for_action("ui_accept"),
		"%s / Esc / RClick: Close" % InputProfileManager.hint_for_action("ui_cancel")]
	return entries.map(KeyLabel.on_tv).filter(func(e): return e != "")


## A wrapped footer breaks only between entries, so no control is split from its verb across lines.
static func pack_footer(entries: Array, width: float, px: int) -> String:
	var lines: Array = []
	var line := ""
	for e in entries:
		var cand: String = str(e) if line == "" else line + FOOTER_GAP + str(e)
		if line != "" and _text_w(cand, px) > width:
			lines.append(line)
			line = str(e)
		else:
			line = cand
	if line != "":
		lines.append(line)
	return "\n".join(lines)


static func _font() -> Font:
	return ThemeDB.fallback_font


static func _text_w(text: String, px: int) -> float:
	return _font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## Height WORD_SMART wraps `text` to: neither break set matches it alone, so the larger of the two.
static func wrapped_h(text: String, width: float, px: int) -> float:
	var f := _font()
	var a: float = f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, px, -1,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE).y
	var b: float = f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, width, px, -1,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_GRAPHEME_BOUND).y
	return maxf(a, b)


func _place_count() -> void:
	var px: int = _count_label.get_theme_font_size("font_size")
	var w: float = _text_w(_count_label.text, px)
	var vw: float = get_viewport_rect().size.x
	if vw == 0:
		vw = 1280.0
	_count_label.size = Vector2(w, _font().get_height(px))
	_count_label.position.x = vw - 20.0 - w


func _populate_items() -> void:
	for child in _item_container.get_children():
		child.queue_free()
	_item_rows.clear()

	if _world_order.is_empty():
		var empty := Label.new()
		empty.text = "No cutscenes available — play through the story to unlock entries."
		empty.add_theme_font_size_override("font_size", TextScale.scaled(15))
		empty.add_theme_color_override("font_color", DIM_COLOR)
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size = Vector2(0, 80.0 * _k)
		_item_container.add_child(empty)
		return

	var world: int = _world_order[_selected_world_idx]
	var items: Array = _items_by_world.get(world, [])

	for i in items.size():
		var entry: Dictionary = items[i]
		var row := Label.new()
		var row_px := TextScale.scaled(17)
		row.custom_minimum_size = Vector2(0, maxf(28.0, ceilf(_font().get_height(row_px)) + 4.0))
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.add_theme_font_size_override("font_size", row_px)
		row.clip_text = false
		row.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		_item_container.add_child(row)
		_item_rows.append(row)
		# Click to select+play; hover to select. Locked entries still respond
		# to hover (so the user sees the name in dim color) but not to click.
		var btn := Button.new()
		btn.flat = true
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.disabled = not entry.unlocked
		btn.mouse_entered.connect(_on_item_hover.bind(i))
		btn.pressed.connect(_on_item_click.bind(i))
		row.add_child(btn)


func _update_display() -> void:
	# Count unlocked across all worlds
	var total := 0
	var unlocked := 0
	for world_items in _items_by_world.values():
		for item in world_items:
			total += 1
			if item.unlocked:
				unlocked += 1
	_count_label.text = "%d / %d unlocked" % [unlocked, total]
	_place_count()

	# Tab highlighting
	for i in _world_tabs.size():
		var tab: Label = _world_tabs[i]
		if i == _selected_world_idx:
			tab.add_theme_color_override("font_color", ACCENT)
		else:
			tab.add_theme_color_override("font_color", DIM_COLOR)

	# Populate rows fresh each world change
	_populate_items()

	if _world_order.is_empty():
		return

	var world: int = _world_order[_selected_world_idx]
	var items: Array = _items_by_world.get(world, [])
	_selected_item_idx = clamp(_selected_item_idx, 0, max(0, items.size() - 1))

	for i in items.size():
		var entry: Dictionary = items[i]
		var row: Label = _item_rows[i]
		if not entry.unlocked:
			row.text = "  ??? (locked)"
			row.add_theme_color_override("font_color", LOCKED_COLOR)
			continue
		if i == _selected_item_idx:
			row.text = "▸ %s" % entry.title
			row.add_theme_color_override("font_color", ACCENT)
		else:
			row.text = "  %s" % entry.title
			row.add_theme_color_override("font_color", TEXT_COLOR)
	# Controller-first scroll follow — same class as PartyChatMenu fix (msg 2802). As the Theater's unlock list grows past the visible window, D-pad past the bottom must scroll the container.
	_ensure_selected_item_visible()


func _ensure_selected_item_visible() -> void:
	if _item_scroll == null or not is_instance_valid(_item_scroll):
		return
	if _selected_item_idx < 0 or _selected_item_idx >= _item_rows.size():
		return
	var row: Label = _item_rows[_selected_item_idx]
	if not is_instance_valid(row):
		return
	_item_scroll.ensure_control_visible(row)


func _current_entry() -> Dictionary:
	if _world_order.is_empty():
		return {}
	var world: int = _world_order[_selected_world_idx]
	var items: Array = _items_by_world.get(world, [])
	if _selected_item_idx < 0 or _selected_item_idx >= items.size():
		return {}
	return items[_selected_item_idx]


func _input(event: InputEvent) -> void:
	if _playing:
		return

	# Right-click = back, works regardless of empty list state
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_close()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()
		return

	if _world_order.is_empty():
		return

	# One step per stick push: ui_up/ui_down share the left stick's Y axis and carry no echo flag, so
	# a nudge past the deadzone reads as ~5 presses. Buttons and keys pass through MenuNav untouched.
	var nav: String = MenuNav.step(event)
	# page_delta CONSUMES the trigger axis, so a second read in the branch paged nothing on L2/R2.
	var page := MenuPaging.page_delta(event)

	if nav == "ui_left":
		_selected_world_idx = (_selected_world_idx - 1 + _world_order.size()) % _world_order.size()
		_selected_item_idx = 0
		_update_display()
		_play_nav_sfx()
		get_viewport().set_input_as_handled()
	elif nav == "ui_right":
		_selected_world_idx = (_selected_world_idx + 1) % _world_order.size()
		_selected_item_idx = 0
		_update_display()
		_play_nav_sfx()
		get_viewport().set_input_as_handled()
	elif nav == "ui_up":
		var world_items: Array = _items_by_world.get(_world_order[_selected_world_idx], [])
		if not world_items.is_empty():
			_selected_item_idx = (_selected_item_idx - 1 + world_items.size()) % world_items.size()
			_update_display()
			_play_nav_sfx()
		get_viewport().set_input_as_handled()
	elif nav == "ui_down":
		var world_items: Array = _items_by_world.get(_world_order[_selected_world_idx], [])
		if not world_items.is_empty():
			_selected_item_idx = (_selected_item_idx + 1) % world_items.size()
			_update_display()
			_play_nav_sfx()
		get_viewport().set_input_as_handled()
	elif page != 0:
		# A world can carry 40+ scenes; clamped rather than wrapped, per AbilitiesMenu's rule that a page jump past the end disorients.
		var world_items: Array = _items_by_world.get(_world_order[_selected_world_idx], [])
		if not world_items.is_empty():
			var page_from: int = _selected_item_idx
			_selected_item_idx = clampi(_selected_item_idx + page * MenuPaging.PAGE_ROWS, 0, world_items.size() - 1)
			_update_display()
			if SoundManager:
				MenuPaging.play_step_cue(page_from, _selected_item_idx)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		_try_replay_selected()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		# Wheel scroll = move selection within current world
		var world_items: Array = _items_by_world.get(_world_order[_selected_world_idx], [])
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and not world_items.is_empty():
			_selected_item_idx = (_selected_item_idx - 1 + world_items.size()) % world_items.size()
			_update_display()
			_play_nav_sfx()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and not world_items.is_empty():
			_selected_item_idx = (_selected_item_idx + 1) % world_items.size()
			_update_display()
			_play_nav_sfx()
			get_viewport().set_input_as_handled()


func _on_tab_click(idx: int) -> void:
	if idx == _selected_world_idx:
		return
	_selected_world_idx = idx
	_selected_item_idx = 0
	_update_display()
	_play_nav_sfx()


func _on_tab_hover(idx: int) -> void:
	# Hover doesn't switch tabs (could feel janky for users mousing over)
	# but plays a soft preview cue. If the user wants hover-to-switch the
	# code below can be uncommented:
	#   _on_tab_click(idx)
	pass


func _on_item_click(idx: int) -> void:
	# Click selects + plays in one shot — same as gamepad A on a row
	_selected_item_idx = idx
	_update_display()
	_try_replay_selected()


func _on_item_hover(idx: int) -> void:
	if idx == _selected_item_idx:
		return
	_selected_item_idx = idx
	_update_display()
	_play_nav_sfx()


func _play_nav_sfx() -> void:
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _try_replay_selected() -> void:
	var entry := _current_entry()
	if entry.is_empty() or not entry.get("unlocked", false):
		return
	if _cutscene_director == null:
		var CutsceneDirectorClass = load("res://src/cutscene/CutsceneDirector.gd")
		_cutscene_director = CutsceneDirectorClass.new()
		add_child(_cutscene_director)
	## play_cutscene returns silently when it cannot load or is refused; hiding first left the gallery invisible and deaf (_playing drops input).
	if not _cutscene_director.can_play(entry.id):
		push_warning("[GALLERY] '%s' cannot play; the gallery stays open" % entry.id)
		if SoundManager:
			SoundManager.play_ui("menu_error")
		return
	if SoundManager:
		SoundManager.play_ui("menu_select")
	_playing = true
	visible = false

	var on_finished := func(_id: String):
		_playing = false
		visible = true
	_cutscene_director.cutscene_finished.connect(on_finished, CONNECT_ONE_SHOT)
	_cutscene_director.play_cutscene(entry.id, true)  # replay: the scene plays, the world does not change
	if not _cutscene_director.is_active():
		## Passed can_play and still did not start: undo, or the next replay's finish would run this one's handler.
		if _cutscene_director.cutscene_finished.is_connected(on_finished):
			_cutscene_director.cutscene_finished.disconnect(on_finished)
		on_finished.call(str(entry.id))


func _close() -> void:
	if SoundManager:
		SoundManager.play_ui("menu_select")
	closed.emit()
	queue_free()


## Every file in data/cutscenes, by name: listing a res:// folder on Android asks the system about each file in turn, and there are over 200.
## test_the_theater_names_every_scene_file prints the line to add when a scene is authored.
const SCENE_FILES: Array[String] = [
	"demo_end",
	"event_chat_cave_stair_trope",
	"event_chat_dragon_cave",
	"event_chat_first_autobattle",
	"event_chat_first_dungeon_loot",
	"event_chat_first_group_attack",
	"event_chat_first_magic_shop",
	"event_chat_first_party_wipe",
	"event_chat_fool_marks_three",
	"event_chat_level_10",
	"event_chat_one_hp_victory",
	"event_chat_rare_drop",
	"event_chat_share_code",
	"event_chat_tent_rules",
	"npc_showcase_personas",
	"world1_arbiter_defeat",
	"world1_arbiter_encounter",
	"world1_arbiter_intro",
	"world1_bram_shield",
	"world1_briefing_skipped",
	"world1_cartographer_wraith_intro",
	"world1_chapter1",
	"world1_chapter2",
	"world1_chapter3",
	"world1_chapter4",
	"world1_chapter5",
	"world1_chapter5_forest",
	"world1_chapter7",
	"world1_chapter8",
	"world1_chapter9",
	"world1_chat_companion_loyal",
	"world1_chat_companion_stitches",
	"world1_companion_join",
	"world1_curator_defeat",
	"world1_curator_encounter",
	"world1_curator_intro",
	"world1_eldertree_npcs",
	"world1_epilogue",
	"world1_fragment_arbiter",
	"world1_fragment_curator",
	"world1_fragment_tempo",
	"world1_fragment_warden",
	"world1_frosthold_npcs",
	"world1_glacius_intro",
	"world1_grimhollow_npcs",
	"world1_guidance_capital",
	"world1_guidance_cave",
	"world1_guidance_forest",
	"world1_harmonia_after_cave",
	"world1_harmonia_npcs",
	"world1_ironhaven_npcs",
	"world1_mordaine_defeat",
	"world1_mordaine_intro",
	"world1_mordaine_procedure",
	"world1_mordaine_secondary_unlock",
	"world1_mordaine_speaks",
	"world1_mordaine_watch_castle",
	"world1_mordaine_watch_road",
	"world1_orrery",
	"world1_prologue",
	"world1_pyrroth_intro",
	"world1_rat_king_defeat",
	"world1_rat_king_intro",
	"world1_sandrift_npcs",
	"world1_scriptura_rogue_door",
	"world1_spotlight_bard_ch7",
	"world1_spotlight_cleric_ch1",
	"world1_spotlight_fighter_ch2",
	"world1_spotlight_mage_ch3",
	"world1_spotlight_rogue_ch3",
	"world1_tempo_defeat",
	"world1_tempo_encounter",
	"world1_tempo_intro",
	"world1_theron_sparring_done",
	"world1_theron_sparring_offer",
	"world1_throne_room_approach",
	"world1_transition",
	"world1_umbraxis_intro",
	"world1_voltharion_intro",
	"world1_warden_defeat",
	"world1_warden_encounter",
	"world1_warden_intro",
	"world2_arbiter_defeat",
	"world2_arbiter_intro",
	"world2_chapter1",
	"world2_chapter11",
	"world2_chapter2",
	"world2_chapter3",
	"world2_chapter4",
	"world2_chapter4_garage",
	"world2_chapter5",
	"world2_chapter7_infrastructure",
	"world2_chapter8_memos",
	"world2_curator_defeat",
	"world2_curator_intro",
	"world2_epilogue",
	"world2_fragment_arbiter",
	"world2_fragment_curator",
	"world2_fragment_tempo",
	"world2_fragment_warden",
	"world2_guidance_explore",
	"world2_maple_heights_npcs",
	"world2_oak_street_npcs",
	"world2_orrery",
	"world2_pc_association",
	"world2_pc_maintenance",
	"world2_pc_zoning",
	"world2_prologue",
	"world2_tempo_defeat",
	"world2_tempo_intro",
	"world2_transition",
	"world2_warden_defeat",
	"world2_warden_routine",
	"world3_arbiter_defeat",
	"world3_arbiter_intro",
	"world3_brasston_npcs",
	"world3_chapter1",
	"world3_chapter2",
	"world3_chapter3",
	"world3_chapter4",
	"world3_chapter5",
	"world3_chat_clockwork_bard",
	"world3_chat_sprocket_drift",
	"world3_chat_teatime_brasston",
	"world3_curator_defeat",
	"world3_curator_intro",
	"world3_epilogue",
	"world3_fragment_arbiter",
	"world3_fragment_curator",
	"world3_fragment_grand_schedule",
	"world3_fragment_requisition",
	"world3_fragment_standing_order",
	"world3_fragment_tempo",
	"world3_fragment_tolerance_limit",
	"world3_fragment_warden",
	"world3_grand_schedule_defeat",
	"world3_grand_schedule_intro",
	"world3_guidance_mechanism",
	"world3_orrery",
	"world3_pc_calibration",
	"world3_prologue",
	"world3_requisition_defeat",
	"world3_requisition_intro",
	"world3_standing_order_defeat",
	"world3_standing_order_intro",
	"world3_tempo_defeat",
	"world3_tempo_intro",
	"world3_tolerance_limit_defeat",
	"world3_tolerance_limit_intro",
	"world3_transition",
	"world3_warden_defeat",
	"world3_warden_intro",
	"world4_arbiter_defeat",
	"world4_arbiter_intro",
	"world4_assembly_boss",
	"world4_chapter1",
	"world4_chapter2",
	"world4_chapter3",
	"world4_chapter4",
	"world4_chapter5",
	"world4_chat_manifest_denial",
	"world4_chat_signal_tender",
	"world4_chat_union_pamphlet",
	"world4_curator_defeat",
	"world4_curator_intro",
	"world4_epilogue",
	"world4_guidance_director",
	"world4_orrery",
	"world4_pc_shift_change",
	"world4_prologue",
	"world4_rivet_row_npcs",
	"world4_tempo_defeat",
	"world4_tempo_intro",
	"world4_transition",
	"world4_warden_defeat",
	"world4_warden_intro",
	"world5_arbiter_defeat",
	"world5_arbiter_intro",
	"world5_chapter1",
	"world5_chapter2",
	"world5_chapter3",
	"world5_chapter4",
	"world5_chapter5",
	"world5_chat_memory_leak_npc",
	"world5_chat_packet_pharmacy",
	"world5_chat_root_access",
	"world5_curator_defeat",
	"world5_curator_intro",
	"world5_epilogue",
	"world5_fragment_arbiter",
	"world5_fragment_curator",
	"world5_fragment_tempo",
	"world5_fragment_warden",
	"world5_guidance_core",
	"world5_node_prime_npcs",
	"world5_orrery",
	"world5_pc_login",
	"world5_prologue",
	"world5_root_process_boss",
	"world5_tempo_defeat",
	"world5_tempo_intro",
	"world5_transition",
	"world5_warden_defeat",
	"world5_warden_intro",
	"world6_calibrant_defeat",
	"world6_calibrant_intro",
	"world6_chapter1",
	"world6_chapter2",
	"world6_chapter3",
	"world6_chat_the_color",
	"world6_chat_the_player",
	"world6_chat_the_remainder",
	"world6_ending",
	"world6_fragment_arbiter",
	"world6_fragment_curator",
	"world6_fragment_tempo",
	"world6_fragment_warden",
	"world6_guidance_question",
	"world6_null_chamber_boss",
	"world6_orrery",
	"world6_pc_negative_space",
	"world6_prologue",
	"world6_vertex_npcs",
]
