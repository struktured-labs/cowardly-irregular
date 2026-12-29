extends Area2D
class_name ReadableProp

## A re-readable in-world document: paged, gamepad-driven, and re-sourced on every open.
##
## The provider is a Callable returning an Array of entries, invoked FRESH each
## time the prop is opened. That is what makes "does this book change as the
## player's corruption rises?" a data question rather than a structural one —
## a fixed provider returns a constant array, a reactive one reads state. The
## mechanism cannot tell the difference and does not need to.
##
## Entry forms accepted (mix freely):
##   "some text"                      -> a page with no heading
##   {"heading": "...", "body": "..."} -> a headed page
##
## Panel is a CanvasLayer child, NOT a Control parented to this Node2D. That
## distinction is load-bearing: the 2026-07-25 "spawns a menu out of sight to
## the right of the inn" bug was a Control under a Node2D reading screen-center
## pixels as WORLD coords, so the camera left it behind (InnInterior:1487).

const PANEL_W: float = 560.0
## ⛔ 240 UNTIL 2026-10-14, AND THE 17 px IT LACKED REWROTE HIS TEXT. Headings did not autowrap
## against a fixed 22 px band, so a 460 px authored heading drew 68 px past the panel onto the map
## behind it. The W2 Taped Notice was TRIMMED instead (`W2Landmarks.taped_notice`) because a second
## heading line needs ~17 px and the panel had 14 px of slack. The panel carries the text now.
## 2026-12-05: BODY_FONT was 12 against CutsceneDialogue's body 16, so landmark/examine pages
## (shared ReadableProp path, including The Crossroads Fire) were a third smaller than normal
## NPC dialogue and unreadable at the default size. Geometry scales with the new body face
## (was 420x257 / heading 13 / band 39 / body band 166 at font 12) so existing pages still fit
## without rewriting any prose. `body_box` still derives from BODY_TOP and FOOTER_RESERVE.
const PANEL_H: float = 372.0
const HEADING_FONT: int = 18
const HEADING_TOP: float = 13.0
## Two lines at HEADING_FONT. One was 22, and one line is what forced the rewrite.
const HEADING_H: float = 56.0
const BODY_TOP: float = HEADING_TOP + HEADING_H + 6.0
## ⛔ THE BODY BOX AND ITS FONT, NAMED ONCE. `test_every_readable_page_fits_its_panel` has to
## render every authored examine at exactly this geometry to know whether its tail is reachable, and
## a guard that copied `PANEL_W - 28` and a literal font size would keep measuring the old box
## after a resize and pass prose that no longer fits. Both are read, not duplicated.
## Body matches CutsceneDialogue's authored 16 px dialogue face; heading matches its speaker 18;
## footer matches its hint 14.
const BODY_FONT: int = 16
const FOOTER_FONT: int = 14
const FOOTER_RESERVE: float = 48.0
const FOOTER_TOP_INSET: float = 40.0
const FOOTER_H: float = 28.0


## The panel scales by the BODY font's own rounded ratio, so a page that fits at 100% still fits: exactly 1.0 at 100%.
static func panel_scale() -> float:
	# Grow with the face's drawn line, never shrink below 100%: the pixel face can jump a snap
	# that TextScale.scaled(BODY_FONT)/BODY_FONT understates, and it does not shrink in proportion at 0.8x.
	var font: Font = UiFont.body()
	var px: int = TextScale.scaled(BODY_FONT)
	if font == null:
		return maxf(1.0, float(px) / float(BODY_FONT))
	var base: float = maxf(1.0, float(font.get_height(BODY_FONT)))
	return maxf(1.0, float(font.get_height(px)) / base)


static func heading_box() -> Vector2:
	return Vector2(PANEL_W - 28.0, HEADING_H) * panel_scale()


static func body_box() -> Vector2:
	return Vector2(PANEL_W - 28.0, PANEL_H - BODY_TOP - FOOTER_RESERVE) * panel_scale()
const LOCK_NAME: String = "readable_prop"
## ⛔ NOT Signpost's recipe — this copied its two CONSTANTS and not its LAYOUT, and the comment here
## used to claim "verbatim", which is what hid the gap. Signpost's `_layout_flat` sets a width and
## then positions at `-width * 0.5`; this class set neither, so the name drew at content width from
## a fixed `-40`. That x only centres a label 80 px wide. Measured across the shipped examines:
##     "Stone Well"                    52 px  ->  centre 14.0 px LEFT of the prop
##     "The Order Board"               81 px  ->  centre  0.5 px right   (the accidental good case)
##     "The Prayer Request Board"     126 px  ->  centre 23.0 px right
##     "The Shelf Behind the Curtain" 139 px  ->  centre 29.5 px right — nearly a whole tile
## `horizontal_alignment = CENTER` was already set and is a NO-OP at content width, so the intent
## was never in doubt; only the width was missing. `_layout_name_label` below is the one place that
## owns it, because `Mode7Prompt.drop` re-applies the raw offset on every return to flat.
const FLAT_OFFSET := Vector2(-40, -32)
const FLAT_FONT: int = 10


## ⛔ `if InputProfileManager:` guards the AUTOLOAD, not a pad — so the "B" fallback never fired in a
## real game and `glyph_for_action` handed a KEYBOARD player an xbox glyph. Measured with no pad:
## close_glyph() -> Ⓐ, while ui_cancel binds Z/Escape. `hint_for_action` is the pair's safe half —
## pad glyph when a pad is connected, the KEY when not.
static func close_glyph(device_name: String = "") -> String:
	if InputProfileManager:
		return InputProfileManager.hint_for_action("ui_cancel", device_name)
	return KeyLabel.first_key("ui_cancel", "Back")  # autoload absent (isolated tests only)

@export var display_name: String = "Notebook"

var _provider: Callable = Callable()
var _entries: Array = []
var _page: int = 0
var _layer: CanvasLayer = null
var _label: Label = null
var _player_nearby: bool = false
var _holds_lock: bool = false  # only THIS instance's lock may be released on teardown
var _prompt_layer: CanvasLayer = null
var _body_label: Label = null
var _heading_label: Label = null
var _footer_label: Label = null


func setup(prop_name: String, provider: Callable) -> void:
	display_name = prop_name
	_provider = provider
	if _label != null:
		_label.text = display_name
		## The name is what the width is derived FROM, so a later name needs a later centring.
		_layout_name_label.call_deferred()


func _ready() -> void:
	add_to_group(Mode7Prompt.ACTION_GROUP)
	add_to_group("interactables")
	collision_layer = InteractGeometry.LAYER_INTERACTABLE
	collision_mask = InteractGeometry.MASK_PLAYER
	if get_node_or_null("CollisionShape2D") == null:
		add_child(_build_zone())
	_setup_label()
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


## A ReadableProp draws NOTHING of its own, so without this it is an invisible hotspot on scenery —
## survivable in a crowded village, undiscoverable beside one statue in an empty overworld quadrant.
func _setup_label() -> void:
	_label = Label.new()
	_label.text = display_name
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = FLAT_OFFSET - Vector2(0, Mode7Prompt.grow_flat(_label, FLAT_FONT))
	if not GameState.text_size_scale_changed.is_connected(_on_name_text_size_changed):
		GameState.text_size_scale_changed.connect(_on_name_text_size_changed)
	_label.add_theme_color_override("font_color", Color(0.95, 0.9, 0.7))
	_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	_label.visible = false
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Mode7Prompt.pin_above_sprites(_label)
	add_child(_label)
	## Deferred because a one-line minimum width is not resolved until the label has settled in the
	## tree — Signpost's `_layout_flat` carries the same note for the same reason.
	_layout_name_label.call_deferred()


func _action_row_label() -> CanvasItem:
	return _label


## ROW_ACTION, not ROW_INFO: this is a thing you press, so it stacks with signs rather than over them.
func _process(_delta: float) -> void:
	if _holds_lock and is_open() and InputLockManager:
		InputLockManager.push_lock(LOCK_NAME)  # heartbeat: reading has no time limit, and the stale reaper drops a lock at 10s
	if _label == null:
		return
	if InteractGeometry.is_mode7():
		if _prompt_layer == null:
			_prompt_layer = Mode7Prompt.lift(self, _label)
		_label.visible = _player_nearby and not is_open()
		if _label.visible:
			Mode7Prompt.place(_label, get_viewport_rect().size, Mode7Prompt.ROW_ACTION)
		Mode7Prompt.share_action_row(self, _label, true)
	elif _prompt_layer != null:
		Mode7Prompt.drop(self, _prompt_layer, _label, FLAT_OFFSET, TextScale.scaled(FLAT_FONT))
		Mode7Prompt.share_action_row(self, _label, false)
		## `drop` restores the raw offset and zeroes the width, so the centring has to be redone or
		## it only ever holds until the player's first trip through a Mode 7 map.
		_layout_name_label.call_deferred()
		_label.visible = _player_nearby and not is_open()
		_prompt_layer = null
	else:
		_label.visible = _player_nearby and not is_open()
		if _label.visible:
			_label.self_modulate.a = 0.0 if TextScale.scaled(FLAT_FONT) != FLAT_FONT and Mode7Prompt.flat_words_yield(self, _label) else 1.0


func _on_body_entered(body: Node2D) -> void:
	if InteractGeometry.is_player(body):
		_player_nearby = true


func _on_body_exited(body: Node2D) -> void:
	if InteractGeometry.is_player(body):
		_player_nearby = false


## Mode 7 recipe copied from Signpost, the sibling this class is: circle + the billboard Y-stretch.
func _build_zone() -> CollisionShape2D:
	var shape := CollisionShape2D.new()
	if InteractGeometry.is_mode7():
		var circle := CircleShape2D.new()
		circle.radius = InteractGeometry.READABLE_RADIUS_MODE7
		shape.shape = circle
		shape.scale = Vector2(1.0, InteractGeometry.MODE7_Y_STRETCH)
	else:
		var rect := RectangleShape2D.new()
		rect.size = InteractGeometry.READABLE_BOX_FLAT
		shape.shape = rect
	return shape


func is_open() -> bool:
	return _layer != null and is_instance_valid(_layer)


## Entry point for OverworldController's interact dispatch.
func interact(_player: Node2D) -> void:
	if is_open():
		return
	_entries = _fetch_entries()
	if _entries.is_empty():
		return
	_page = 0
	_open_panel()
	if SoundManager:
		SoundManager.play_ui("menu_select")


## Re-invoked on EVERY open so a reactive provider needs no invalidation hook.
func _fetch_entries() -> Array:
	if not _provider.is_valid():
		return []
	var raw = _provider.call()
	return raw if raw is Array else []


func _entry_at(i: int) -> Dictionary:
	if i < 0 or i >= _entries.size():
		return {"heading": "", "body": ""}
	var e = _entries[i]
	if e is Dictionary:
		return {"heading": str(e.get("heading", "")), "body": str(e.get("body", ""))}
	return {"heading": "", "body": str(e)}


func _open_panel() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "ReadablePropLayer"
	_layer.layer = 60

	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(holder)

	var k := panel_scale()
	var panel := Panel.new()
	panel.size = Vector2(PANEL_W, PANEL_H) * k
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = -panel.size / 2.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.11, 0.09, 0.97)
	style.border_color = Color(0.62, 0.56, 0.42)
	style.set_border_width_all(3)
	style.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel", style)
	holder.add_child(panel)
	# Typography may be taller than 720p at Text Size 2.0; shrink the finished panel
	# uniformly so it stays on screen without changing the face the fit arm measured.
	var cap: Vector2 = Vector2(1280.0, 720.0) - Vector2(40.0, 40.0)
	var fit: float = minf(1.0, minf(cap.x / panel.size.x, cap.y / panel.size.y))
	if fit < 1.0:
		panel.pivot_offset = panel.size / 2.0
		panel.scale = Vector2.ONE * fit

	_heading_label = Label.new()
	_heading_label.position = Vector2(14, HEADING_TOP) * k
	_heading_label.size = heading_box()
	_heading_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_heading_label.add_theme_font_size_override("font_size", TextScale.scaled(HEADING_FONT))
	_heading_label.add_theme_color_override("font_color", Color(0.92, 0.84, 0.58))
	panel.add_child(_heading_label)

	_body_label = Label.new()
	_body_label.position = Vector2(14, BODY_TOP) * k
	_body_label.size = body_box()
	_body_label.add_theme_font_size_override("font_size", TextScale.scaled(BODY_FONT))
	## Prose reads in the BODY tier (main 25808): continuous, so body_box()'s scaled(BODY_FONT)/BODY_FONT is what draws; the heading stays DISPLAY.
	UiFont.as_body(_body_label)
	_body_label.add_theme_color_override("font_color", Color(0.88, 0.86, 0.80))
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	panel.add_child(_body_label)

	_footer_label = Label.new()
	_footer_label.position = Vector2(14, PANEL_H - FOOTER_TOP_INSET) * k
	_footer_label.size = Vector2(PANEL_W - 28, FOOTER_H) * k
	_footer_label.add_theme_font_size_override("font_size", TextScale.scaled(FOOTER_FONT))
	_footer_label.add_theme_color_override("font_color", Color(0.62, 0.58, 0.48))
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(_footer_label)
	PadCaptionRefresh.watch(_footer_label, _render_footer)  # a pad plugged in or a rebind mid-read

	add_child(_layer)
	_render_page()
	if InputLockManager:
		InputLockManager.push_lock(LOCK_NAME)
		_holds_lock = true


## The panel closes on a keypress, so the lock is held for as long as the player reads — and the
## prop can be freed under it. A roaming monster touching the player starts a battle, GameLoop frees
## the overworld, `_close_panel` never runs, and the lock survives into the next scene:
## `OverworldPlayer._can_move()` then refuses to move until the 10s stale reaper fires.
func _exit_tree() -> void:
	if _holds_lock and InputLockManager:
		InputLockManager.pop_lock(LOCK_NAME)
	_holds_lock = false


func _render_page() -> void:
	var e := _entry_at(_page)
	if _heading_label:
		_heading_label.text = e["heading"] if e["heading"] != "" else display_name
	if _body_label:
		_body_label.text = e["body"]
	_render_footer()


func _render_footer() -> void:
	if _footer_label and is_instance_valid(_footer_label):
		var close := "[%s] Close" % close_glyph()
		var nav := "[<-/->] Page   " + close if _entries.size() > 1 else close
		_footer_label.text = "%d / %d      %s" % [_page + 1, _entries.size(), nav]


func _close_panel() -> void:
	if InputLockManager and _holds_lock:
		InputLockManager.pop_lock(LOCK_NAME)
	_holds_lock = false
	if _layer and is_instance_valid(_layer):
		_layer.queue_free()
	_layer = null
	_body_label = null
	_heading_label = null
	_footer_label = null


func _unhandled_input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("ui_cancel"):
		_close_panel()
		get_viewport().set_input_as_handled()
		if SoundManager:
			SoundManager.play_ui("menu_cancel")  # menu_back exists in neither manifest nor SOUNDS (orphan audit)
		return
	# MenuNav, not a raw read: ui_left/ui_right bind the stick's X axis and an axis carries no echo
	# flag, so one push turned five pages. Measured: dpad 1, odd-ramp 5, even-ramp 4.
	var nav: String = MenuNav.step(event)
	if _entries.size() > 1 and nav == "ui_right":
		_page = mini(_page + 1, _entries.size() - 1)
		_render_page()
		get_viewport().set_input_as_handled()
		return
	if _entries.size() > 1 and nav == "ui_left":
		_page = maxi(_page - 1, 0)
		_render_page()
		get_viewport().set_input_as_handled()

## Centre the floating name on the prop it names, at whatever width the name needs. Measured, not
## assumed: the label's parent is this Area2D rather than a layout container, so an assigned `size`
## is not overwritten (@cowir-controller, 2026-10-13 — a container parent sizes its own children and
## `custom_minimum_size` would be the only lever there).
func _layout_name_label() -> void:
	if _label == null or not is_instance_valid(_label) or _prompt_layer != null:
		return
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.update_minimum_size()
	var w: float = _label.get_minimum_size().x
	if w <= 0.0:
		return
	_label.size = Vector2(w, 0.0)
	_label.position = Vector2(-w * 0.5, FLAT_OFFSET.y - Mode7Prompt.grown_by(_label, FLAT_FONT))


func _on_name_text_size_changed(_scale: float) -> void:
	if _label != null and _prompt_layer == null:
		Mode7Prompt.grow_flat(_label, FLAT_FONT)
		_layout_name_label()


## What it says now: the last "after" whose story flag is set, else the text it opened the game with. Read when pressed.
static func text_now(entry: Dictionary) -> String:
	var said := str(entry.get("text", ""))
	for later in entry.get("after", []):
		if _has_happened(str(later.get("flag", ""))):
			said = str(later.get("text", said))
	return said


## A story flag, or "castle_harmonia_revealed": the game's one answer to that, which a dragon or a later world also settles.
static func _has_happened(flag: String) -> bool:
	if GameState == null:
		return false
	return GameState.castle_harmonia_revealed() if flag == "castle_harmonia_revealed" else GameState.is_story_flag_set(flag)
