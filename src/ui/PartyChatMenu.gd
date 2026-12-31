extends Control

## PartyChatMenu
##
## Full-screen modal listing all currently available party chats
## grouped by world. D-pad to navigate, A to play, B to close.
## Emits `closed(played_id)` so the caller can resume exploration and
## optionally re-focus state after the played cutscene finishes.

signal closed(played_id: String)

const PANEL_W := 520
const PANEL_H := 420
const ROW_H := 36
const WORLD_HEADER_H := 28
const ROW_INDENT := 20

const WORLD_NAMES := {
	1: "World 1 — Medieval",
	2: "World 2 — Suburban",
	3: "World 3 — Steampunk",
	4: "World 4 — Industrial",
	5: "World 5 — Digital",
	6: "World 6 — Abstract",
}

var _chats: Array = []        # [{id, title, world}]
var _selection: int = 0
var _scroll: ScrollContainer = null
var _rows_container: VBoxContainer = null
var _row_nodes: Array = []    # Label nodes, one per chat (not headers)
var _hint_label: Label = null
var _title_label: Label = null
var _playing: bool = false
var _cutscene_director: CutsceneDirector = null
## The panel as built at the live Text Size: geometry grows with the fonts, and the height is clamped to the screen
## (the list scrolls, so a shorter panel loses nothing). 1.0x is the authored 520x420.
var _pw: float = PANEL_W
var _ph: float = PANEL_H


## A length at the current Text Size, by the same rounded ratio as TextScale.scaled: identity at 1.0x.
static func k(v: float) -> float:
	return roundf(v * float(TextScale.scaled(100)) / 100.0)


func _ready() -> void:
	# Full-screen transparent backdrop that darkens the game beneath
	anchor_left = 0.0
	anchor_top = 0.0
	anchor_right = 1.0
	anchor_bottom = 1.0
	offset_left = 0
	offset_top = 0
	offset_right = 0
	offset_bottom = 0
	mouse_filter = Control.MOUSE_FILTER_STOP

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.anchor_right = 1.0
	dim.anchor_bottom = 1.0
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	_build_panel()
	_populate()
	_highlight()


func _build_panel() -> void:
	var vp: Vector2 = get_viewport_rect().size
	_pw = minf(k(PANEL_W), vp.x - 32.0)
	_ph = minf(k(PANEL_H), vp.y - 32.0)
	var panel: Control = RetroPanel.create_panel(
		int(_pw), int(_ph),
		Color(0.06, 0.08, 0.14, 0.96),
		Color(0.7, 0.85, 1.0),
		Color(0.15, 0.2, 0.4),
	)
	# Center panel on screen
	panel.position = Vector2((vp.x - _pw) / 2, (vp.y - _ph) / 2)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	_title_label = Label.new()
	_title_label.text = "Party Chat"
	_title_label.position = Vector2(k(20), k(12))
	_title_label.size = Vector2(_pw - k(40), k(32))
	_title_label.add_theme_font_size_override("font_size", TextScale.scaled(22))
	_title_label.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	_title_label.clip_text = false
	_title_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	panel.add_child(_title_label)

	var divider := ColorRect.new()
	divider.color = Color(0.3, 0.4, 0.6, 0.8)
	divider.position = Vector2(k(20), k(48))
	divider.size = Vector2(_pw - k(40), 2)
	panel.add_child(divider)

	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(k(12), k(58))
	_scroll.size = Vector2(_pw - k(24), _ph - k(98))
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(_scroll)

	_rows_container = VBoxContainer.new()
	_rows_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_container.add_theme_constant_override("separation", 2)
	_scroll.add_child(_rows_container)

	_hint_label = Label.new()
	# A/B were Nintendo face letters; both are inverted on an Xbox pad.
	## Paging is advertised for the same reason the face letters are derived: an unnamed control is one nobody finds.
	## "(Wheel scrolls)" dropped for the dial-9 face: the line ran 712 px in a 600 px panel at 125%, and the wheel is the one route a player finds unprompted.
	_hint_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_hint_label.add_theme_color_override("font_color", Color(0.6, 0.7, 0.85))
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Cowir Pixel draws this hint wider than the 480px band; wrap it instead of letting
	# the unwrapped minimum clamp the size past the panel.
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.clip_text = false
	_hint_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_place_hint()  # width first: an autowrap label entering the tree with none measures a word per line
	panel.add_child(_hint_label)
	PadCaptionRefresh.watch(self, _place_hint)  # the hint names the pad; re-derive and re-fit it when it comes, goes or is rebound


func _hint_text() -> String:
	return KeyLabel.on_tv("[%s/Enter/Click] Play   [%s/%s] Page   [%s/Esc/RClick] Close" % [
		InputProfileManager.hint_for_action("ui_accept"),
		InputProfileManager.hint_for_action("battle_defer"),
		InputProfileManager.hint_for_action("battle_advance"),
		InputProfileManager.hint_for_action("ui_cancel"),
	], true)


## Sets the hint's text and fits it and the list under it; the build and a pad change both come here, so a longer pad hint re-fits.
func _place_hint() -> void:
	if _hint_label == null or not is_instance_valid(_hint_label):
		return
	_hint_label.text = _hint_text()
	var hint_w: float = _pw - k(40)
	_hint_label.position = Vector2(k(20), _ph - k(32))
	_hint_label.custom_minimum_size = Vector2(hint_w, 0)
	_hint_label.size = Vector2(hint_w, k(24))
	var hf: Font = UiFont.display()
	if hf != null:
		var hh: float = hf.get_multiline_string_size(
			_hint_label.text, HORIZONTAL_ALIGNMENT_CENTER, hint_w, TextScale.scaled(14)).y
		_hint_label.size = Vector2(hint_w, maxf(k(24), hh))
		if _hint_label.size.y > k(24):
			_hint_label.position.y = _ph - _hint_label.size.y - k(8)
	## A hint that wrapped moved up, so the list gives up that height rather than scrolling rows under it.
	_scroll.size.y = minf(_ph - k(98), _hint_label.position.y - _scroll.position.y - k(4))


func _populate() -> void:
	_chats = PartyChatSystem.get_available_chats() if PartyChatSystem else []
	_row_nodes.clear()
	for child in _rows_container.get_children():
		child.queue_free()

	if _chats.is_empty():
		var empty := Label.new()
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.custom_minimum_size = Vector2(_pw - k(40), k(80))
		empty.text = "No party chats available right now.\nProgress the story to unlock more."
		empty.add_theme_font_size_override("font_size", TextScale.scaled(16))
		empty.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))
		empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_rows_container.add_child(empty)
		return

	var last_world: int = -1
	for chat in _chats:
		if chat.world != last_world:
			last_world = chat.world
			var header := Label.new()
			header.text = WORLD_NAMES.get(chat.world, "World %d" % chat.world)
			header.add_theme_font_size_override("font_size", TextScale.scaled(16))
			header.add_theme_color_override("font_color", Color(0.55, 0.75, 1.0))
			header.custom_minimum_size = Vector2(0, k(WORLD_HEADER_H))
			_rows_container.add_child(header)
		var row := Label.new()
		row.text = "  " + chat.title
		row.add_theme_font_size_override("font_size", TextScale.scaled(18))
		row.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
		row.custom_minimum_size = Vector2(0, k(ROW_H))
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.clip_text = false
		row.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		_rows_container.add_child(row)
		_row_nodes.append(row)
		# Mouse: hover to select, click to play
		var idx_now: int = _row_nodes.size() - 1
		var btn := Button.new()
		btn.flat = true
		btn.set_anchors_preset(Control.PRESET_FULL_RECT)
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		btn.mouse_entered.connect(_on_row_hover.bind(idx_now))
		btn.pressed.connect(_on_row_click.bind(idx_now))
		row.add_child(btn)

	_selection = clamp(_selection, 0, max(0, _row_nodes.size() - 1))


func _highlight() -> void:
	for i in _row_nodes.size():
		var row: Label = _row_nodes[i]
		if not is_instance_valid(row):
			continue
		if i == _selection:
			row.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6))
			row.text = "▸ " + _chats[i].title
		else:
			row.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
			row.text = "  " + _chats[i].title
	# Controller-first: D-pad past the visible window must scroll the container. Without this the highlight moves off-screen and the mouse-only scrollbar becomes the only way to catch up (struktured playtest msg 2802).
	_ensure_selection_visible()


func _ensure_selection_visible() -> void:
	if _scroll == null or not is_instance_valid(_scroll):
		return
	if _selection < 0 or _selection >= _row_nodes.size():
		return
	var row: Label = _row_nodes[_selection]
	if not is_instance_valid(row):
		return
	_scroll.ensure_control_visible(row)


## One owner for a row step.
## ⛔ THE CUE LIVES HERE. Pad/arrow navigation was SILENT while MOUSE HOVER beeped — the one path
## with feedback was the one this game does not require. Every sibling menu beeps on move.
func _nav_step(step: int) -> void:
	if _row_nodes.is_empty():
		return
	_selection = (_selection + step + _row_nodes.size()) % _row_nodes.size()
	_highlight()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _input(event: InputEvent) -> void:
	if _playing:
		return
	# Right-click cancel works whether the list is empty or not
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_close("")
		get_viewport().set_input_as_handled()
		return
	if _chats.is_empty():
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("party_chat"):
			_close("")
			get_viewport().set_input_as_handled()
		return
	# MenuNav, not a raw read: ui_up/ui_down bind the left stick's Y axis and an axis carries no
	# echo flag, so one push used to step ~5 rows. This menu also lacked the `not event.is_echo()`
	# its neighbours carry — which granted nothing either way, because is_action_pressed defaults
	# allow_echo=false. Measured: the arm for it passes against the old code too.
	var nav := MenuNav.step(event)
	# page_delta CONSUMES the trigger axis, so a second read in the branch paged nothing on L2/R2.
	var page := MenuPaging.page_delta(event) + MenuPaging.remote_page(event)
	if nav == "ui_up" or nav == "ui_down":
		_nav_step(-1 if nav == "ui_up" else 1)
		get_viewport().set_input_as_handled()
	elif page != 0:
		# The registry carries 44 chats and availability grows all game; clamped, not wrapped, like every other paging menu.
		var page_from: int = _selection
		_selection = clampi(_selection + page * MenuPaging.PAGE_ROWS, 0, _row_nodes.size() - 1)
		_highlight()
		if SoundManager:
			MenuPaging.play_step_cue(page_from, _selection)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		_play_selected()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") or event.is_action_pressed("party_chat"):
		_close("")
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed:
		# Mouse wheel = move selection
		# Through the owner, not a copy of its body — so it carries the empty guard and the cue.
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_nav_step(-1)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_nav_step(1)
			get_viewport().set_input_as_handled()


func _on_row_hover(idx: int) -> void:
	if idx < 0 or idx >= _row_nodes.size():
		return
	if idx == _selection:
		return
	_selection = idx
	_highlight()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _on_row_click(idx: int) -> void:
	if idx < 0 or idx >= _row_nodes.size():
		return
	_selection = idx
	_highlight()
	# Click is "play" — same as gamepad A / keyboard Enter
	_play_selected()


func _play_selected() -> void:
	if _selection < 0 or _selection >= _chats.size():
		return
	var chat = _chats[_selection]
	var cutscene_id: String = chat.id

	if not _cutscene_director:
		_cutscene_director = CutsceneDirector.new()
		add_child(_cutscene_director)
	## play_cutscene returns silently when it cannot load or is refused; hiding first left the menu invisible and deaf (_playing drops input).
	if not _cutscene_director.can_play(cutscene_id):
		push_warning("[PARTY CHAT] '%s' cannot play; the menu stays open and the chat stays unviewed" % cutscene_id)
		if SoundManager:
			SoundManager.play_ui("menu_error")
		return
	_playing = true
	# Hide panel while cutscene plays so it doesn't overlay the scene
	visible = false
	var on_finished := func(_id: String):
		PartyChatSystem.mark_viewed(cutscene_id)
		_close(cutscene_id)
	_cutscene_director.cutscene_finished.connect(on_finished, CONNECT_ONE_SHOT)
	_cutscene_director.play_cutscene(cutscene_id)
	if not _cutscene_director.is_active():
		## Passed can_play and still did not start: a dangling handler would mark THIS chat viewed on the next one's finish.
		if _cutscene_director.cutscene_finished.is_connected(on_finished):
			_cutscene_director.cutscene_finished.disconnect(on_finished)
		_playing = false
		visible = true


func _close(played_id: String) -> void:
	closed.emit(played_id)
	queue_free()
