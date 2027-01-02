extends Control
class_name TitleScreen

## TitleScreen — atmospheric JRPG title with art background, logo overlay,
## pulsing "PRESS START", and fade-in menu.

signal new_game_selected()
signal continue_selected()
## The startup save picker — struktured 2026-08-05: "you should be able to pick at startup somehow".
signal load_selected(slot: int)
signal settings_selected()

## State machine: PRESS_START → MENU
enum Phase { PRESS_START, MENU }
var _phase: Phase = Phase.PRESS_START

## Menu
var selected_index: int = 0
var menu_items: Array[Dictionary] = []
var _can_input: bool = false
var _menu_container: VBoxContainer = null

## UI refs
var _bg_texture: TextureRect = null
## The same picture without the painted "PRESS START": it fades in under the menu, whose sixth row (a save adds
## CONTINUE) reached the words; and a TV remote, which has no Start, sees it from the first frame.
var _bg_menu: TextureRect = null
var _logo: TextureRect = null
var _press_start: Label = null
var _press_tween: Tween = null
var _version_label: Label = null
var _stars: Array[ColorRect] = []
var _help_overlay: Control = null

## Colors
const MENU_COLOR := Color(0.95, 0.95, 1.0)
const MENU_BG_PATH := "res://assets/sprites/ui/title_screen_menu.png"
## Where "PRESS START" is painted in the 960x540 title art (measured 2026-12-29); title_screen_menu.png is the art
## with exactly this band taken from title_key_art.png.
const PAINTED_PRESS_START := Rect2(377, 465, 209, 23)
const PRESS_COLOR := Color(0.96, 0.96, 0.72)
## The painted capitals' height in the art: 20 of the band's 23 rows (the other 3 are their shadow). Measured
## 2026-12-30 on the .945 title at 1280x720: 27 px on screen at the art's 1.333 scale.
const PAINTED_LETTERS_H := 20.0
const MENU_SELECTED := Color(1.0, 0.95, 0.5)
const MENU_DISABLED := Color(0.4, 0.4, 0.5)
const CURSOR_COLOR := Color(1.0, 0.9, 0.3)

## Cursor blink
var _cursor_blink: bool = true
var _blink_timer: float = 0.0

# Tick 203: single source of truth for Continue's target slot. Pre-fix _check_for_save (file-existence) and _build_continue_subtitle (metadata-driven get_most_recent_slot) could disagree — a save with missing metadata showed Continue, subtitle was empty, and load attempts went to slot -1.
var _cached_continue_slot: int = -1
var _load_mode: bool = false


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_build_ui()
	# Settings opens OVER this screen, so a Text Size change made there must reach the menu already built.
	if GameState and GameState.has_signal("text_size_scale_changed"):
		GameState.text_size_scale_changed.connect(_on_text_size_changed)
	if SoundManager:
		SoundManager.play_music("title")
	await get_tree().create_timer(0.5).timeout
	_can_input = true


func _process(delta: float) -> void:
	# Logo gentle float
	if _logo:
		_logo.position.y = _logo_base_y() + sin(Time.get_ticks_msec() / 1200.0) * 4.0

	# Star twinkle
	for i in _stars.size():
		var star: ColorRect = _stars[i]
		if is_instance_valid(star):
			star.modulate.a = sin(Time.get_ticks_msec() / 400.0 + i * 0.7) * 0.3 + 0.7

	# Cursor blink (menu phase)
	if _phase == Phase.MENU:
		_blink_timer += delta
		if _blink_timer >= 0.4:
			_blink_timer = 0.0
			_cursor_blink = not _cursor_blink
			_update_cursor()


func _build_ui() -> void:
	var vp := _vp_size()

	# Background art (full viewport, aspect-fill)
	_bg_texture = TextureRect.new()
	var bg_tex := load("res://assets/sprites/ui/title_screen.png") as Texture2D
	if bg_tex:
		_bg_texture.texture = bg_tex
	_bg_texture.set_anchors_preset(PRESET_FULL_RECT)
	_bg_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_texture.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_bg_texture)
	_bg_menu = TextureRect.new()
	var menu_tex := load(MENU_BG_PATH) as Texture2D
	if menu_tex:
		_bg_menu.texture = menu_tex
	_bg_menu.set_anchors_preset(PRESET_FULL_RECT)
	_bg_menu.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_menu.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_menu.mouse_filter = MOUSE_FILTER_IGNORE
	_bg_menu.modulate.a = 1.0 if KeyLabel.remote_only() else 0.0
	add_child(_bg_menu)

	# Subtle vignette darken edges
	_add_vignette(vp)

	# Twinkling star particles over the sky area
	_spawn_stars(vp)

	# Logo disabled — title_screen.png already has the title baked in
	_logo = null

	# "PRESS START" is painted into title_screen.png, so there is no label for it. A TV remote has no Start: it sees the
	# picture without the words and is told what it does have, pulsing where the painted words stood.
	_press_start = null
	if KeyLabel.remote_only():
		_press_start = Label.new()
		_press_start.text = "PRESS OK"
		_press_start.add_theme_font_override("font", UiFont.display(true))
		_press_start.add_theme_color_override("font_color", PRESS_COLOR)
		_press_start.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_press_start.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_press_start.mouse_filter = MOUSE_FILTER_IGNORE
		var r := painted_press_start_on_screen()
		## As tall as the painted words, read from across a room. The pixel face draws its 7-row capitals at whole steps
		## (UiFont.scale_for), so pick the step whose capitals come nearest the painted ones and ask for exactly that size.
		## A share of the band (0.75, .946's first try) asked for 41 at 720p, which snapped to 5x: 35 px against 27 painted.
		_press_start.add_theme_font_size_override("font_size", press_ok_font_size(r))
		add_child(_press_start)
		## Centred on the band by the label's own height: a font this size is a little taller than the painted words.
		var h: float = _press_start.get_combined_minimum_size().y
		_press_start.size = Vector2(r.size.x, h)
		_press_start.position = Vector2(r.position.x, r.get_center().y - h / 2.0)
		_start_press_pulse()

	# Menu (built hidden, revealed after PRESS START)
	_menu_container = VBoxContainer.new()
	_menu_container.add_theme_constant_override("separation", int(round(8 * text_k())))
	_menu_container.modulate.a = 0.0
	add_child(_menu_container)
	_build_menu()

	# Version
	_version_label = Label.new()
	_version_label.text = Version.display()
	# 80px clipped "v3.33.1xx-alpha (hash)" off the right edge (title smoke shot 2026-07-11) — right-align in a real box.
	_size_version_label()
	_version_label.add_theme_color_override("font_color", Color(0.4, 0.35, 0.5, 0.6))
	add_child(_version_label)


func _logo_base_y() -> float:
	return _vp_size().y * 0.08


func _add_vignette(vp: Vector2) -> void:
	# Top strip
	var top := ColorRect.new()
	top.color = Color(0, 0, 0, 0.25)
	top.position = Vector2.ZERO
	top.size = Vector2(vp.x, vp.y * 0.08)
	top.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(top)
	# Bottom strip (stronger for menu contrast)
	var bottom := ColorRect.new()
	bottom.color = Color(0, 0, 0, 0.45)
	bottom.position = Vector2(0, vp.y * 0.7)
	bottom.size = Vector2(vp.x, vp.y * 0.3)
	bottom.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bottom)


func _spawn_stars(vp: Vector2) -> void:
	"""Tiny twinkling dots in the upper sky portion of the background."""
	_stars.clear()
	var sky_h := vp.y * 0.35
	for i in range(40):
		var star := ColorRect.new()
		var sz := randf_range(1.0, 2.5)
		star.size = Vector2(sz, sz)
		star.position = Vector2(randf() * vp.x, randf() * sky_h)
		star.color = Color(
			randf_range(0.7, 1.0),
			randf_range(0.7, 1.0),
			randf_range(0.85, 1.0),
			randf_range(0.4, 0.9),
		)
		star.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(star)
		_stars.append(star)


func _start_press_pulse() -> void:
	if not _press_start:
		return
	_press_tween = create_tween().set_loops()
	_press_tween.tween_property(_press_start, "modulate:a", 0.3, 1.0).set_trans(Tween.TRANS_SINE)
	_press_tween.tween_property(_press_start, "modulate:a", 1.0, 1.0).set_trans(Tween.TRANS_SINE)


## — Menu building —

## Detach old rows before indexing their replacements. Deferred deletion alone leaves the cursor on an outgoing row.
func _clear_menu_rows() -> void:
	menu_items.clear()
	for child in _menu_container.get_children():
		_menu_container.remove_child(child)
		child.queue_free()


func _build_menu() -> void:
	_clear_menu_rows()

	if _check_for_save():
		menu_items.append({
			"id": "continue",
			"label": "CONTINUE",
			"subtitle": _build_continue_subtitle(),
			"enabled": true,
		})
		menu_items.append({"id": "load_game", "label": "LOAD GAME", "enabled": true})
	menu_items.append({"id": "new_game", "label": "NEW GAME", "enabled": true})
	menu_items.append({"id": "settings", "label": "SETTINGS", "enabled": true})
	menu_items.append({"id": "help", "label": "HELP", "enabled": true})
	menu_items.append({"id": "quit", "label": "QUIT", "enabled": true})

	for i in menu_items.size():
		_menu_container.add_child(_create_menu_row(i, menu_items[i]))
	_place_menu()
	_update_selection()


## Replace-in-place slot list: every resumable save, each row labeled the way
## Continue's subtitle already labels its target, so the two surfaces cannot disagree.
func _build_load_menu(saves: Node = SaveSystem) -> void:
	_load_mode = true
	_clear_menu_rows()
	var slots: Array[int] = []
	for i in range(SaveSystem.MAX_SAVE_SLOTS):
		slots.append(i)
	slots.append(SaveSystem.AUTO_SAVE_SLOT)
	slots.append(SaveSystem.QUICK_SAVE_SLOT)
	for slot in slots:
		if not saves.is_slot_resumable(slot):
			continue
		var info: Dictionary = saves.get_save_info(slot)
		var detail: String = str(info.get("location_name", "")).strip_edges()
		var chapter: String = str(info.get("chapter_title", "")).strip_edges()
		if chapter != "" and detail != "":
			detail = "%s — %s" % [chapter, detail]
		elif detail == "":
			detail = chapter
		var when: String = str(info.get("save_date", "")).split("T")[0]
		if when != "":
			detail = ("%s · %s" % [detail, when]) if detail != "" else when
		menu_items.append({
			"id": "load_slot", "slot": slot,
			"label": _format_continue_slot_label(slot).to_upper(),
			"subtitle": detail, "enabled": true,
		})
	menu_items.append({"id": "load_back", "label": "BACK", "enabled": true})
	for i in menu_items.size():
		_menu_container.add_child(_create_menu_row(i, menu_items[i]))
	_place_menu()
	selected_index = 0
	_update_selection()


func _close_load_menu() -> void:
	_load_mode = false
	selected_index = 0
	_build_menu()


func _create_menu_row(index: int, item: Dictionary) -> Control:
	var row := Control.new()
	# Continue rows surface a save-context subtitle below the main label,
	# so they need extra vertical room. Other items stay at the original
	# compact height so the menu reads tightly.
	var subtitle: String = str(item.get("subtitle", ""))
	var k := text_k()
	var row_h: float = (44.0 if subtitle != "" else 28.0) * k
	row.custom_minimum_size = Vector2(360.0 * k, row_h)
	row.name = "MenuItem_%d" % index
	row.mouse_filter = MOUSE_FILTER_STOP
	row.mouse_entered.connect(_on_menu_hover.bind(index))
	row.gui_input.connect(_on_menu_click.bind(index))

	var cursor := Label.new()
	cursor.name = "Cursor"
	cursor.text = "▸"
	cursor.position = Vector2(0, 2) * k
	cursor.add_theme_font_size_override("font_size", TextScale.scaled(18))
	cursor.add_theme_color_override("font_color", CURSOR_COLOR)
	cursor.visible = (index == selected_index)
	cursor.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(cursor)

	var label := Label.new()
	label.name = "Label"
	label.text = item.label
	label.position = Vector2(24, 2) * k
	label.add_theme_font_size_override("font_size", TextScale.scaled(18))
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color",
		(MENU_SELECTED if index == selected_index else MENU_COLOR) if item.enabled else MENU_DISABLED)
	row.add_child(label)

	if subtitle != "":
		var sub := Label.new()
		sub.name = "Subtitle"
		sub.text = subtitle
		sub.position = Vector2(40, 22) * k
		sub.size = Vector2(320, 16) * k
		sub.add_theme_font_size_override("font_size", TextScale.scaled(14))
		sub.add_theme_color_override("font_color", Color(0.7, 0.7, 0.8, 0.85))
		sub.mouse_filter = MOUSE_FILTER_IGNORE
		row.add_child(sub)

	# The authored height is a floor: the pixel face draws in whole steps, so the row is seated from the font's line (off-tree a Label's minimum is stale).
	var f: Font = UiFont.display()
	var need: float = label.position.y + (f.get_height(TextScale.scaled(18)) if f else 24.0 * k)
	var sub_node := row.get_node_or_null("Subtitle") as Label
	if sub_node:
		sub_node.position.y = maxf(sub_node.position.y, need)
		need = sub_node.position.y + (f.get_height(TextScale.scaled(14)) if f else 16.0 * k)
	row.custom_minimum_size.y = maxf(row_h, ceilf(need))
	return row


func _update_selection() -> void:
	for i in _menu_container.get_child_count():
		var row := _menu_container.get_child(i)
		var cursor := row.get_node_or_null("Cursor")
		var label := row.get_node_or_null("Label")
		var is_sel := (i == selected_index)
		if cursor:
			cursor.visible = is_sel and _cursor_blink
		if label and i < menu_items.size():
			if menu_items[i].enabled:
				label.add_theme_color_override("font_color", MENU_SELECTED if is_sel else MENU_COLOR)


func _update_cursor() -> void:
	if selected_index < _menu_container.get_child_count():
		var row := _menu_container.get_child(selected_index)
		var cursor := row.get_node_or_null("Cursor")
		if cursor:
			cursor.visible = _cursor_blink


## — Phase transitions —

func _transition_to_menu() -> void:
	_phase = Phase.MENU
	# Kill press-start pulse, fade it out
	if _press_tween and _press_tween.is_valid():
		_press_tween.kill()
	if _press_start:
		var fade_out := create_tween()
		fade_out.tween_property(_press_start, "modulate:a", 0.0, 0.3)
	# The words leave with the press; the menu comes up over the picture without them
	if _bg_menu:
		create_tween().tween_property(_bg_menu, "modulate:a", 1.0, 0.3)
	# Fade in menu
	var fade_in := create_tween()
	fade_in.tween_property(_menu_container, "modulate:a", 1.0, 0.5).set_delay(0.2)
	if SoundManager:
		SoundManager.play_ui("menu_select")


## — Input —

func _input(event: InputEvent) -> void:
	if not _can_input:
		return

	# Load-picker intercept — cancel returns to the main menu, same as BACK.
	if _load_mode and not _help_overlay and event.is_action_pressed("ui_cancel"):
		_close_load_menu()
		get_viewport().set_input_as_handled()
		return

	# HowToPlayOverlay owns cancel and scrolling while it is up — one owner, so the
	# two handlers cannot race to close it. We only need to stay out of its way.
	if _help_overlay:
		return

	if _phase == Phase.PRESS_START:
		# Accept gamepad/keyboard confirm/start, OR a mouse click anywhere
		# (modern players reach for the mouse before figuring out the
		# keyboard binding). Fix 2026-05-03 per accessibility audit.
		var clicked = (event is InputEventMouseButton
			and event.pressed
			and event.button_index == MOUSE_BUTTON_LEFT)
		if (event.is_action_pressed("ui_accept")
				or event.is_action_pressed("ui_menu")
				or clicked):
			_transition_to_menu()
			get_viewport().set_input_as_handled()
		return

	# MENU phase
	# MenuNav, not a raw read: ui_up/ui_down bind the left stick's Y axis (and left/right its X),
	# and an axis carries no echo flag — so one push used to step the cursor five times.
	var nav := MenuNav.step(event)
	if nav == "ui_up" or nav == "ui_down":
		_move_selection(-1 if nav == "ui_up" else 1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_select_item()
		get_viewport().set_input_as_handled()


func _move_selection(delta: int) -> void:
	var old := selected_index
	selected_index = clampi(selected_index + delta, 0, menu_items.size() - 1)
	while selected_index >= 0 and selected_index < menu_items.size():
		if menu_items[selected_index].enabled:
			break
		selected_index += delta
	selected_index = clampi(selected_index, 0, menu_items.size() - 1)
	if selected_index != old:
		if SoundManager:
			SoundManager.play_ui("menu_move")
		_update_selection()
	elif SoundManager:
		SoundManager.play_ui("menu_error")


func _select_item() -> void:
	if selected_index >= menu_items.size():
		return
	var item := menu_items[selected_index]
	if not item.enabled:
		return
	if SoundManager:
		SoundManager.play_ui("menu_select")
	match item.id:
		"load_game":
			_build_load_menu()
		"load_slot":
			load_selected.emit(int(item.get("slot", -1)))
		"load_back":
			_close_load_menu()
		"new_game":
			new_game_selected.emit()
		"continue":
			continue_selected.emit()
		"settings":
			settings_selected.emit()
		"help":
			_show_help_overlay()
		"quit":
			# Title-screen quit. Skip the in-game "Quit to Title" confirmation
			# flow — there's no game in progress to lose.
			get_tree().quit()


func _on_menu_hover(index: int) -> void:
	if not _can_input or _phase != Phase.MENU or index >= menu_items.size():
		return
	if menu_items[index].enabled and index != selected_index:
		selected_index = index
		_update_selection()
		if SoundManager:
			SoundManager.play_ui("menu_move")


func _on_menu_click(event: InputEvent, index: int) -> void:
	if not _can_input or _phase != Phase.MENU or index >= menu_items.size():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if menu_items[index].enabled:
			selected_index = index
			_update_selection()
			_select_item()
			get_viewport().set_input_as_handled()


## — Helpers —

func _check_for_save() -> bool:
	# Tick 203: use get_most_recent_slot as the single source of truth — its
	# semantics (a save WITH METADATA exists) match what Continue actually
	# needs. has_save() (file-existence only) could disagree, showing
	# Continue for a save the load path couldn't actually parse.
	_cached_continue_slot = -1
	if SaveSystem and SaveSystem.has_method("get_most_recent_slot"):
		_cached_continue_slot = SaveSystem.get_most_recent_slot()
		return _cached_continue_slot >= 0
	# Fallback when SaveSystem isn't ready yet (very early boot path). These
	# file-existence checks remain as a safety net — better to show Continue
	# than to hide it on a transient autoload race.
	if FileAccess.file_exists("user://save_data.json"):
		return true
	if FileAccess.file_exists("user://saves/save_00.json"):
		return true
	return false


func _build_continue_subtitle() -> String:
	## Peek at the most-recent save's metadata to surface "where will I
	## resume?" on the title screen. Returns an empty string if the save
	## is missing, lacks metadata, or SaveSystem isn't available — in
	## which case the row falls back to the bare "CONTINUE" label.
	if not SaveSystem:
		return ""
	# Tick 203: prefer the cached slot from _check_for_save (called immediately before this by _build_menu) so subtitle and load target stay consistent. Fall back to a fresh lookup if cache is empty (e.g., very early boot path).
	var slot: int = _cached_continue_slot
	if slot < 0 and SaveSystem.has_method("get_most_recent_slot"):
		slot = SaveSystem.get_most_recent_slot()
	if slot < 0:
		return ""
	# Tick 202: slot label is always shown when we have one — players need to know whether Continue resumes Slot 2, a Quick Save, or an Auto-Save. Pre-fix the choice was silent.
	var slot_label: String = _format_continue_slot_label(slot)
	if not SaveSystem.has_method("get_save_info"):
		return slot_label
	var info: Dictionary = SaveSystem.get_save_info(slot)
	if info.is_empty():
		return slot_label
	# Prefer chapter + location together when both exist; degrade gracefully
	# to whichever piece IS available so the subtitle is never half-formed.
	var location: String = str(info.get("location_name", "")).strip_edges()
	var chapter: String = str(info.get("chapter_title", "")).strip_edges()
	var detail: String = ""
	if chapter != "" and location != "":
		detail = "%s — %s" % [chapter, location]
	elif location != "":
		detail = location
	elif chapter != "":
		detail = chapter
	if slot_label == "":
		return detail
	if detail == "":
		return slot_label
	return "%s · %s" % [slot_label, detail]


# Tick 202: map slot int → human label. SaveSystem.AUTO_SAVE_SLOT=98, QUICK_SAVE_SLOT=99, 0..2 are manual.
static func _format_continue_slot_label(slot: int) -> String:
	if slot < 0:
		return ""
	if SaveSystem:
		if "QUICK_SAVE_SLOT" in SaveSystem and slot == SaveSystem.QUICK_SAVE_SLOT:
			return "Quick Save"
		if "AUTO_SAVE_SLOT" in SaveSystem and slot == SaveSystem.AUTO_SAVE_SLOT:
			return "Auto-Save"
	return "Slot %d" % (slot + 1)


## The Text Size factor the menu's geometry grows by (fonts go through TextScale). Exactly 1.0 at 100%.
static func text_k() -> float:
	return float(TextScale.scaled(100)) / 100.0


## The menu's height from its rows (the container sizes itself a frame late, so it is summed, not read).
func menu_height() -> float:
	var h := 0.0
	var rows := 0
	for row in _menu_container.get_children():
		if row.is_queued_for_deletion():
			continue
		h += (row as Control).custom_minimum_size.y
		rows += 1
	return h + maxf(0.0, rows - 1) * float(_menu_container.get_theme_constant("separation"))


## The menu's authored spot (58% down, its left edge 100 px left of centre), lifted only as far as it must to stay on
## screen once Text Size grows its rows. At 100% it never moves.
func _place_menu() -> void:
	var vp := _vp_size()
	var k := text_k()
	var y: float = minf(vp.y * 0.58, vp.y - menu_height() - 12.0 * k)
	_menu_container.position = Vector2(vp.x / 2 - 100.0 * k, maxf(0.0, y))


## The version tag, right-aligned in a box anchored to the bottom-right corner, at the live Text Size.
func _size_version_label() -> void:
	var vp := _vp_size()
	var k := text_k()
	_version_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_version_label.size = Vector2(280, 20) * k
	_version_label.position = Vector2(vp.x - 12.0 - 280.0 * k, vp.y - 8.0 - 20.0 * k)
	_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _on_text_size_changed(_scale: float) -> void:
	if _menu_container == null:
		return
	_menu_container.add_theme_constant_override("separation", int(round(8 * text_k())))
	var keep := selected_index
	if _load_mode:
		_build_load_menu()
	else:
		_build_menu()
	selected_index = clampi(keep, 0, maxi(0, menu_items.size() - 1))
	_update_selection()
	_size_version_label()


## The painted "PRESS START" on screen: the art is drawn KEEP_ASPECT_COVERED, so scaled by the larger factor and centred.
## The size whose drawn capitals come nearest the painted words' height on this screen.
func press_ok_font_size(band: Rect2) -> int:
	var letters: float = PAINTED_LETTERS_H * band.size.y / PAINTED_PRESS_START.size.y
	return maxi(1, roundi(letters / float(UiFont.ROWS))) * UiFont.nominal()


func painted_press_start_on_screen() -> Rect2:
	var vp := _vp_size()
	var tex := Vector2(960, 540)
	if _bg_texture and _bg_texture.texture:
		tex = _bg_texture.texture.get_size()
	var s := maxf(vp.x / tex.x, vp.y / tex.y)
	var off := (vp - tex * s) / 2.0
	return Rect2(off + PAINTED_PRESS_START.position * s, PAINTED_PRESS_START.size * s)


func _vp_size() -> Vector2:
	var vp := get_viewport_rect().size
	if vp.x <= 0 or vp.y <= 0:
		vp = Vector2(1280, 720)
	return vp


## — Help overlay (unchanged) —

## Header + the two rows whose gamepad column depends on the ATTACHED pad. Static text read
## "A Button — Confirm", which is a lie on any pad whose east face is printed B; the one screen
## a lost player opens must name the button actually printed on the controller in their hands.
## Static and pure so a test can pin the VALUE without building a title screen.
## Takes the rendered CELL, not a glyph — a caller with no pad attached must be able to put a
## family-neutral name here instead of one family's glyph.
## The KEYBOARD cell for an action, every key it binds. Frozen "Z / Enter" / "X / Escape" here taught
## the INVERSE of the truth for ten days after the 2026-09-29 emulator layout swapped Confirm to X.
static func keys_cell(action: String, fallback: String) -> String:
	if not InputProfileManager:
		return fallback
	var label: String = InputProfileManager.get_action_key_label(action)
	return fallback if label == "" or label == "—" else label


static func build_confirm_cancel_rows(cell_accept: String, cell_cancel: String, sep: String = "") -> String:
	if sep != "":  # cells for HowToPlayOverlay's table
		return "\n".join(PackedStringArray(["[b][color=yellow]CONTROLS[/color][/b]",
			"[color=gray]%s[/color]" % sep.join(PackedStringArray(["Gamepad", "Keyboard", "Mouse", "Action"])),
			sep.join(PackedStringArray(["D-Pad", "Arrow Keys", "—", "Navigate"])),
			sep.join(PackedStringArray([cell_accept, keys_cell("ui_accept", "X / Enter"), "L-Click", "Confirm / Select"])),
			sep.join(PackedStringArray([cell_cancel, keys_cell("ui_cancel", "Z / Escape"), "R-Click", "Cancel / Back"]))]))
	return """[b][color=yellow]CONTROLS[/color][/b]
[color=gray]Gamepad          Keyboard          Mouse[/color]
D-Pad             Arrow Keys        —                Navigate
%-17s %-17s L-Click          Confirm / Select
%-17s %-17s R-Click          Cancel / Back""" % [
		cell_accept, keys_cell("ui_accept", "X / Enter"),
		cell_cancel, keys_cell("ui_cancel", "Z / Escape")]


func _show_help_overlay() -> void:
	if _help_overlay:
		return
	_can_input = false
	# The body used to be built inline here, which stranded it on the title screen —
	# a player who pressed NEW GAME could never reach it again. HowToPlayOverlay owns
	# the text now so the Controls menu and the pause menu can show the same thing.
	var overlay := HowToPlayOverlay.new()
	overlay.closed.connect(_close_help_overlay)
	add_child(overlay)
	_help_overlay = overlay
	await get_tree().create_timer(0.3).timeout
	_can_input = true



func _close_help_overlay() -> void:
	# The overlay queue_free()s itself before emitting `closed`, so this can run against
	# an already-freeing node. Clear the ref first and only free what is still valid.
	var overlay: Node = _help_overlay
	_help_overlay = null
	_can_input = true
	if overlay and is_instance_valid(overlay) and not overlay.is_queued_for_deletion():
		overlay.queue_free()


## Scroll the open help overlay's content by `dy` pixels (positive = down).
func _exit_tree() -> void:
	# Kill any looping press-start pulse tween so it doesn't outlive the node.
	if _press_tween and _press_tween.is_valid():
		_press_tween.kill()
	_press_tween = null
