extends Control
class_name AutogrindDashboard

## AutogrindDashboard - Tier 2 full-screen analytics dashboard with mini battle view
## Shows sparkline charts, session stats, projections, and a SubViewport for battle rendering.

signal pause_requested()
signal adjust_rules_requested()
signal exit_requested()
signal tier_cycle_requested()

## Visual style (matches AutogrindMonitor)
const BG_COLOR = Color(0.08, 0.06, 0.12, 0.95)
const PANEL_BG = Color(0.06, 0.05, 0.10)
const BORDER_LIGHT = Color(0.5, 0.4, 0.6)
const BORDER_SHADOW = Color(0.2, 0.15, 0.25)
const TEXT_COLOR = Color(0.9, 0.9, 0.9)
const HEADER_COLOR = Color(1.0, 1.0, 0.4)
const LABEL_COLOR = Color(0.6, 0.6, 0.7)
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)
const COLOR_GOOD = Color(0.4, 0.9, 0.4)
const COLOR_WARN = Color(0.9, 0.8, 0.2)
## The footer strip is 28 px tall and its labels sit 6 px down, so text has 22 px to fit in.
const FOOTER_LABEL_H := 22.0
const COLOR_BAD = Color(0.9, 0.3, 0.3)
const COLOR_NEUTRAL = Color(0.7, 0.7, 0.8)

## Mini battle viewport
var _battle_viewport: SubViewport = null
var _battle_viewport_container: SubViewportContainer = null

## STOPGAP (cadence #26) — text readout standing in for the unrendered SubViewport. Signal-driven, no state machine, no cache. Deletes with _wire_battle_readout + its _build_mini_battle_panel block.
const _BATTLE_READOUT_IDLE := "— no battle in progress —"
var _battle_readout: Label = null
var _readout_round: int = 0
var _readout_action: String = ""
var _readout_last_hit: String = ""

## Corruption visual tinting
var _corruption_tint: ColorRect = null
const CORRUPTION_TINT_MAX_ALPHA: float = 0.22  # Max overlay opacity at full corruption
const CORRUPTION_THRESHOLD: float = 5.0        # corruption value considered "max" for visuals

## Sparkline charts
var _exp_sparkline: SparklineChart = null
var _gold_sparkline: SparklineChart = null
var _winrate_sparkline: SparklineChart = null
var _battlesmin_sparkline: SparklineChart = null

## Stats labels
var _stat_labels: Dictionary = {}
var _projection_labels: Dictionary = {}
var _elapsed_label: Label = null
var _permadeath_label: Label = null

## Stats strip
var _stats_strip: AutogrindStatsStrip = null

## Ludicrous speed indicator
var _ludicrous_label: Label = null
## Paused froze every number and the clock (it updates per battle), so a paused fast grind read as hung.
var _paused_label: Label = null
var _paused: bool = false

## Tracking for projections
var _session_start_time: float = 0.0
## The session time last handed in, and the tick it was handed at, so the header can count on between battles.
var _clock_base_sec: float = 0.0
var _clock_base_tick: float = 0.0
var _battles_completed: int = 0
var _total_exp: int = 0
var _total_gold: int = 0
var _wins: int = 0
var _party_levels: Array = []

## Rolling average state
var _exp_history: Array[int] = []
var _battle_times: Array[float] = []
const ROLLING_WINDOW = 10
var _last_total_exp: int = 0
var _last_total_gold: int = 0
var _last_battle_count: int = 0
var _last_refresh_time: float = 0.0

## Adaptation-event annotation — sentinel -1 skips the spurious first-refresh mark
var _last_adaptation: float = -1.0

## Prediction accuracy tracking
var _predictions: Array[Dictionary] = []

## Battle log
var _battle_log_entries: Array = []
var _battle_log_container: VBoxContainer = null
var _battle_log_scroll: ScrollContainer = null
## The footer's four labels, kept so a pad plugged in mid-grind re-derives them without a rebuild.
var _footer_labels: Array[Label] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_session_start_time = Time.get_ticks_msec() / 1000.0
	_last_refresh_time = _session_start_time
	_clock_base_tick = _session_start_time
	call_deferred("_build_ui")
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	PadCaptionRefresh.watch(self, func() -> void: _refresh_input_hints())  # a rebind, a profile cycle, the Nintendo toggle: no pad event fires


## A pad arriving or leaving changes every derived button name; a full rebuild would drop the battle log.
func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_refresh_input_hints()


## `device_name` is the test hook the lane's helpers share: it stands in for the pad in the player's hands.
func _refresh_input_hints(device_name: String = "") -> void:
	var rows: Array = footer_rows(device_name)
	for i in range(mini(rows.size(), _footer_labels.size())):
		var lbl: Label = _footer_labels[i]
		if not is_instance_valid(lbl):
			continue
		lbl.text = rows[i]
		var w: float = (lbl.get_parent().size.x - 16) / _footer_labels.size() - 4
		lbl.add_theme_font_size_override("font_size", _fit_px(lbl.text, 10, Vector2(w, FOOTER_LABEL_H)))
	if _paused and _paused_label and is_instance_valid(_paused_label):
		_paused_label.text = paused_text(device_name)


## Derived from AutogrindInputHelper, which owns the bindings these rows describe.
static func footer_rows(device_name: String = "") -> Array:
	return [
		AutogrindInputHelper.footer_row("pause", "Pause", device_name),
		AutogrindInputHelper.footer_row("adjust_rules", "Rules", device_name),
		"%s: %s" % [AutogrindInputHelper.hint_for("tier_cycle", device_name), AutogrindInputHelper.tier_control_label()],
		"%s: Exit" % AutogrindInputHelper.hint_for("exit", device_name),
	]


static func paused_text(device_name: String = "") -> String:
	return "|| PAUSED — %s to resume" % AutogrindInputHelper.hint_for("pause", device_name)


func get_battle_viewport() -> SubViewport:
	return _battle_viewport


## STOPGAP (cadence #26) — connect the readout to BattleManager. Signals are the whole
## mechanism: no polling (would race the execution phase), no cached combatant (current_combatant
## is STALE mid-execution — the acting combatant comes from the signal args, per cowir-battle
## cycle 12). CONNECT_REFERENCE_COUNTED so a dashboard rebuild can't double-connect.
func _wire_battle_readout() -> void:
	var bm: Node = get_node_or_null("/root/BattleManager")
	if bm == null:
		return
	var flags := CONNECT_REFERENCE_COUNTED
	if bm.has_signal("round_started"):
		bm.round_started.connect(_on_readout_round_started, flags)
	if bm.has_signal("action_executing"):
		bm.action_executing.connect(_on_readout_action_executing, flags)
	if bm.has_signal("damage_dealt"):
		bm.damage_dealt.connect(_on_readout_damage_dealt, flags)
	if bm.has_signal("battle_ended"):
		bm.battle_ended.connect(_on_readout_battle_ended, flags)


func _on_readout_round_started(round_num: int) -> void:
	_readout_round = round_num
	_readout_action = ""
	_refresh_battle_readout()


func _on_readout_action_executing(combatant: Combatant, action: Dictionary) -> void:
	var who: String = combatant.combatant_name if is_instance_valid(combatant) else "?"
	_readout_action = "%s → %s" % [who, readout_action_label(action)]
	_refresh_battle_readout()


## What a watching player wants is WHAT was cast: an ability or item by the menu's name, anything else by its verb.
static func readout_action_label(action: Dictionary) -> String:
	var ability_id := str(action.get("ability_id", ""))
	if ability_id != "":
		return AbilityIcons.name_of(ability_id)
	var item_id := str(action.get("item_id", ""))
	if item_id != "":
		return ItemNameResolver.resolve(item_id)
	return str(action.get("type", "act")).replace("_", " ")


func _on_readout_damage_dealt(target: Combatant, amount: int, is_crit: bool, _element: String, elemental_mod: float) -> void:
	var who: String = target.combatant_name if is_instance_valid(target) else "?"
	var tag: String = " CRIT" if is_crit else (" WEAK" if elemental_mod > 1.0 else "")
	_readout_last_hit = "%s took %d%s" % [who, amount, tag]
	_refresh_battle_readout()


func _on_readout_battle_ended(_victory: bool) -> void:
	_readout_round = 0
	_readout_action = ""
	_readout_last_hit = ""
	_refresh_battle_readout()


func _refresh_battle_readout() -> void:
	if not is_instance_valid(_battle_readout):
		return
	if _readout_round <= 0 and _readout_action.is_empty():
		_battle_readout.text = _BATTLE_READOUT_IDLE
		_fit_readout()
		return
	var lines: Array[String] = ["Round %d" % _readout_round]
	if not _readout_action.is_empty():
		lines.append(_readout_action)
	if not _readout_last_hit.is_empty():
		lines.append(_readout_last_hit)
	lines.append(_readout_party_line())
	lines.append(_readout_enemy_line())
	_battle_readout.text = "\n".join(lines)
	_fit_readout()


func _readout_party_line() -> String:
	var bm: Node = get_node_or_null("/root/BattleManager")
	if bm == null or not ("player_party" in bm):
		return ""
	var hp := 0
	var max_hp := 0
	var alive := 0
	for c in bm.player_party:
		if c is Combatant:
			hp += c.current_hp
			max_hp += c.max_hp
			if c.is_alive:
				alive += 1
	return "Party %d/%d HP · %d up" % [hp, max_hp, alive]


func _readout_enemy_line() -> String:
	var bm: Node = get_node_or_null("/root/BattleManager")
	if bm == null or not ("enemy_party" in bm):
		return ""
	var alive := 0
	var total := 0
	for c in bm.enemy_party:
		if c is Combatant:
			total += 1
			if c.is_alive:
				alive += 1
	return "Enemies %d/%d" % [alive, total]


## Room the header's labels have below y 14 (the header ends at 44); a panel title's band above its first row (y 2..18).
const HEADER_ROOM_H := 28.0
const TITLE_BAND_H := 16.0
## The widest value a stats/projection row shows; the cap is measured on it, not on the "0"/"--" it is built with.
const VALUE_SAMPLE := "9999999 (+100%)"
const READOUT_BASE_PX := 11


## The readout's px: the Text Size's 11, but never under the face's body step (11 drew the 1x step at 100%, a 7 px line).
## The box already holds the widest round at 2x (the 200% arm), so lifting 100% to 2x needs no new room.
static func readout_px() -> int:
	return maxi(TextScale.scaled(READOUT_BASE_PX), UiFont.body_px())
## The readout's authored box, kept apart from its size: an unwrapped Label grows its own size to its longest line.
var _readout_box: Vector2 = Vector2.ZERO


## Text Size px for a label in a fixed box: the setting, capped where `sample` still fits `box`; never below its authored px.
## The Dashboard is a full-screen layout of fixed bands, so text grows only into the room each band already has.
func _fit_px(sample: String, base: int, box: Vector2) -> int:
	var px: int = TextScale.scaled(base)
	var fnt: Font = get_theme_font("font", "Label")
	if fnt == null:
		return px
	while px > base and (fnt.get_string_size(sample, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > box.x or fnt.get_height(px) > box.y):
		px -= 1
	return px


## The readout's text changes every round. It keeps the Text Size and WRAPS inside its authored box (text grows, wraps or
## scrolls; it never shrinks). Before, it stepped its px back toward 11 whenever one of the round's lines was wider than its
## box, so its size changed mid-grind with the text. test_the_grind_readout_wraps_not_shrinks measures that the box holds it.
func _fit_readout() -> void:
	if not is_instance_valid(_battle_readout):
		return
	_battle_readout.add_theme_font_size_override("font_size", readout_px())
	_battle_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_battle_readout.size = _readout_box
	_battle_readout.update_minimum_size()


func _build_ui() -> void:
	for child in get_children():
		child.queue_free()

	var vp_size = get_viewport().get_visible_rect().size
	if vp_size.x == 0 or vp_size.y == 0:
		vp_size = Vector2(1280, 720)

	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	MenuMouseHelper.add_right_click_cancel(bg, func() -> void: exit_requested.emit())

	# Corruption tint overlay — sits above background, below all panels.
	# Color shifts from sickly purple toward red as corruption grows.
	_corruption_tint = ColorRect.new()
	_corruption_tint.color = Color(0.5, 0.0, 0.1, 0.0)  # starts transparent
	_corruption_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_corruption_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_corruption_tint)

	_build_header(vp_size)

	var content_y = 52.0
	var footer_h = 64.0
	var content_h = vp_size.y - content_y - footer_h

	var top_h = content_h * 0.55
	var mini_w = 296.0
	var chart_w = vp_size.x - mini_w - 32.0

	_build_mini_battle_panel(Vector2(mini_w, top_h), Vector2(8, content_y))
	_build_sparkline_panel(Vector2(chart_w, top_h), Vector2(mini_w + 16, content_y))

	content_y += top_h + 4

	var bottom_h = content_h * 0.45 - 50
	var stats_w = mini_w
	var proj_w = chart_w

	var footer_top: float = vp_size.y - 32.0
	_compact_bottom = compact_bottom_needed(content_y + bottom_h + 4, footer_top, stats_w)
	if _compact_bottom:
		_build_compact_bottom(content_y, footer_top, stats_w, proj_w, mini_w + 16)
		_build_footer(vp_size)
		return

	## The strip wraps to more rows than the 0.45 split left it, so the panels above give up the overflow.
	bottom_h = minf(bottom_h, footer_top - 4.0 - AutogrindStatsStrip.height_for_width(stats_w) - 4.0 - content_y)
	_build_session_stats_panel(Vector2(stats_w, bottom_h), Vector2(8, content_y))
	_build_projections_panel(Vector2(proj_w, bottom_h), Vector2(mini_w + 16, content_y))

	content_y += bottom_h + 4

	_stats_strip = AutogrindStatsStrip.new()
	_stats_strip.position = Vector2(8, content_y)
	## Reserve what the strip will actually USE at this width, not a literal 42: at the column's 296
	## it wraps to two rows and a 42 cut "Region Crack:" off mid-word.
	_stats_strip.size = Vector2(stats_w, AutogrindStatsStrip.height_for_width(stats_w))
	add_child(_stats_strip)

	_build_battle_log_panel(Vector2(proj_w, 42), Vector2(mini_w + 16, content_y))

	_build_footer(vp_size)


func _build_header(vp_size: Vector2) -> void:
	var header = ColorRect.new()
	header.color = PANEL_BG
	header.position = Vector2(8, 6)
	header.size = Vector2(vp_size.x - 16, 38)
	add_child(header)
	_add_border(header, header.size)

	var title = Label.new()
	title.text = "AUTOGRIND DASHBOARD"
	title.position = Vector2(16, 14)
	title.add_theme_font_size_override("font_size", _fit_px(title.text, 14, Vector2(240 - 16 - 8, HEADER_ROOM_H)))
	title.add_theme_color_override("font_color", HEADER_COLOR)
	add_child(title)

	var tier_lbl = Label.new()
	tier_lbl.text = "[Tier 2]"
	tier_lbl.position = Vector2(vp_size.x - 200, 14)
	tier_lbl.add_theme_font_size_override("font_size", _fit_px(tier_lbl.text, 13, Vector2(80 - 8, HEADER_ROOM_H)))
	tier_lbl.add_theme_color_override("font_color", COLOR_WARN)
	add_child(tier_lbl)

	_ludicrous_label = Label.new()
	_ludicrous_label.text = ""
	_ludicrous_label.position = Vector2(vp_size.x - 380, 14)
	_ludicrous_label.add_theme_font_size_override("font_size", _fit_px("LUDICROUS SPEED", 13, Vector2(180 - 8, HEADER_ROOM_H)))
	_ludicrous_label.add_theme_color_override("font_color", Color(0.8, 0.4, 1.0))
	_ludicrous_label.visible = false
	add_child(_ludicrous_label)

	_paused_label = Label.new()
	_paused_label.position = Vector2(240, 14)
	_paused_label.add_theme_font_size_override("font_size", _fit_px(paused_text(), 13, Vector2(vp_size.x - 380 - 240 - 8, HEADER_ROOM_H)))
	_paused_label.add_theme_color_override("font_color", Color(1.0, 0.7, 0.3))
	add_child(_paused_label)
	set_paused(_paused)

	_elapsed_label = Label.new()
	_elapsed_label.text = "00:00:00"
	_elapsed_label.position = Vector2(vp_size.x - 120, 14)
	_elapsed_label.add_theme_font_size_override("font_size", _fit_px("88:88:88", 13, Vector2(120 - 16, HEADER_ROOM_H)))
	_elapsed_label.add_theme_color_override("font_color", LABEL_COLOR)
	add_child(_elapsed_label)


func _build_mini_battle_panel(panel_size: Vector2, pos: Vector2) -> void:
	var panel = Control.new()
	panel.position = pos
	panel.size = panel_size
	add_child(panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_BG
	panel_bg.size = panel_size
	panel.add_child(panel_bg)
	_add_border(panel, panel_size)

	var title = Label.new()
	title.text = "BATTLE VIEW"
	title.position = Vector2(8, 2)
	title.add_theme_font_size_override("font_size", _fit_px(title.text, 10, Vector2(panel_size.x - 16, TITLE_BAND_H)))
	title.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(title)

	_battle_viewport_container = SubViewportContainer.new()
	_battle_viewport_container.position = Vector2(8, 18)
	_battle_viewport_container.size = Vector2(panel_size.x - 16, panel_size.y - 22)
	_battle_viewport_container.stretch = true
	panel.add_child(_battle_viewport_container)

	_battle_viewport = SubViewport.new()
	_battle_viewport.size = Vector2i(640, 360)
	_battle_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_battle_viewport.transparent_bg = false
	_battle_viewport_container.add_child(_battle_viewport)

	# STOPGAP (cadence #26): the SubViewport above renders nothing — reparenting a live
	# BattleScene needs every one-per-battle latch instance-scoped, which is an ownership
	# refactor, not a reparent (cowir-battle msg 2904). Until then this text readout does the
	# panel's informational job. Delete this block + _wire_battle_readout to remove.
	_battle_readout = Label.new()
	_battle_readout.position = _battle_viewport_container.position + Vector2(6, 6)
	_battle_readout.size = _battle_viewport_container.size - Vector2(12, 12)
	_readout_box = _battle_readout.size
	_battle_readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit_readout()
	_battle_readout.add_theme_color_override("font_color", TEXT_COLOR)
	_battle_readout.text = _BATTLE_READOUT_IDLE
	panel.add_child(_battle_readout)
	_wire_battle_readout()

	# CRT scanline overlay — single ColorRect + shader replaces ~120 ColorRect nodes.
	var scan_overlay = ColorRect.new()
	scan_overlay.position = _battle_viewport_container.position
	scan_overlay.size = _battle_viewport_container.size
	scan_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scan_overlay.color = Color(1, 1, 1, 1)  # shader overrides via COLOR
	var scan_mat := ShaderMaterial.new()
	scan_mat.shader = preload("res://src/shaders/crt_scanlines.gdshader")
	scan_mat.set_shader_parameter("canvas_height", float(ProjectSettings.get_setting("display/window/size/viewport_height", 720)))
	scan_overlay.material = scan_mat
	panel.add_child(scan_overlay)

	# CRT bezel frame — a colored inner border around the viewport to mimic a monitor bezel
	var bezel_pos = _battle_viewport_container.position - Vector2(2, 2)
	var bezel_size = _battle_viewport_container.size + Vector2(4, 4)
	var bezel_color := Color(0.2, 0.35, 0.5, 0.85)  # dim blue-steel

	var bezel_top = ColorRect.new()
	bezel_top.color = bezel_color
	bezel_top.position = bezel_pos
	bezel_top.size = Vector2(bezel_size.x, 2)
	bezel_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(bezel_top)

	var bezel_bottom = ColorRect.new()
	bezel_bottom.color = bezel_color
	bezel_bottom.position = Vector2(bezel_pos.x, bezel_pos.y + bezel_size.y - 2)
	bezel_bottom.size = Vector2(bezel_size.x, 2)
	bezel_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(bezel_bottom)

	var bezel_left = ColorRect.new()
	bezel_left.color = bezel_color
	bezel_left.position = bezel_pos
	bezel_left.size = Vector2(2, bezel_size.y)
	bezel_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(bezel_left)

	var bezel_right = ColorRect.new()
	bezel_right.color = bezel_color
	bezel_right.position = Vector2(bezel_pos.x + bezel_size.x - 2, bezel_pos.y)
	bezel_right.size = Vector2(2, bezel_size.y)
	bezel_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(bezel_right)

	# Screen-edge vignette: a darker inner-corner overlay using a semi-transparent screen-edge strip
	var vignette = ColorRect.new()
	vignette.color = Color(0.0, 0.0, 0.0, 0.12)
	vignette.position = _battle_viewport_container.position
	vignette.size = _battle_viewport_container.size
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vignette)


func _build_sparkline_panel(panel_size: Vector2, pos: Vector2) -> void:
	var panel = Control.new()
	panel.position = pos
	panel.size = panel_size
	add_child(panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_BG
	panel_bg.size = panel_size
	panel.add_child(panel_bg)
	_add_border(panel, panel_size)

	var title = Label.new()
	title.text = "PERFORMANCE GRAPHS"
	title.position = Vector2(8, 2)
	title.add_theme_font_size_override("font_size", _fit_px(title.text, 10, Vector2(panel_size.x - 132 - 16, TITLE_BAND_H)))
	title.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(title)

	# Legend for the amber adaptation-event ticks drawn on each chart
	var legend = Label.new()
	legend.text = "| = monsters adapted"
	legend.position = Vector2(panel_size.x - 132, 2)
	legend.add_theme_font_size_override("font_size", _fit_px(legend.text, 9, Vector2(132 - 8, TITLE_BAND_H)))
	legend.add_theme_color_override("font_color", Color(1.0, 0.55, 0.15, 0.85))
	panel.add_child(legend)

	var chart_h = (panel_size.y - 24) / 4.0
	var chart_w = panel_size.x - 80

	var charts_data = [
		{"label": "EXP/min", "color": COLOR_GOOD, "field": "exp"},
		{"label": "Battles/min", "color": Color(0.7, 0.5, 1.0), "field": "battles"},
		{"label": "Gold/min", "color": Color(1.0, 0.85, 0.2), "field": "gold"},
		{"label": "Win Rate", "color": Color(0.4, 0.7, 1.0), "field": "winrate"},
	]

	for i in range(charts_data.size()):
		var data = charts_data[i]
		var y = 18 + i * chart_h

		var lbl = Label.new()
		lbl.text = data["label"]
		lbl.position = Vector2(8, y + chart_h * 0.3)
		lbl.add_theme_font_size_override("font_size", _fit_px(lbl.text, 10, Vector2(72 - 8 - 4, chart_h * 0.7)))
		lbl.add_theme_color_override("font_color", LABEL_COLOR)
		panel.add_child(lbl)

		var spark = SparklineChart.new(60, data["color"])
		spark.position = Vector2(72, y + 2)
		spark.size = Vector2(chart_w, chart_h - 6)
		panel.add_child(spark)

		if i < 3:
			var sep = ColorRect.new()
			sep.color = Color(0.15, 0.12, 0.2)
			sep.position = Vector2(8, y + chart_h - 1)
			sep.size = Vector2(panel_size.x - 16, 1)
			panel.add_child(sep)

		match data["field"]:
			"exp": _exp_sparkline = spark
			"battles": _battlesmin_sparkline = spark
			"gold": _gold_sparkline = spark
			"winrate": _winrate_sparkline = spark


func _build_session_stats_panel(panel_size: Vector2, pos: Vector2) -> void:
	var panel = Control.new()
	panel.position = pos
	panel.size = panel_size
	add_child(panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_BG
	panel_bg.size = panel_size
	panel.add_child(panel_bg)
	_add_border(panel, panel_size)

	var title = Label.new()
	title.text = "SESSION STATS"
	title.position = Vector2(8, 2)
	title.add_theme_font_size_override("font_size", _fit_px(title.text, 10, Vector2(panel_size.x - 16, TITLE_BAND_H)))
	title.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(title)

	var stats = [
		{"key": "battles", "label": "Battles:", "default": "0"},
		{"key": "total_exp", "label": "Total EXP:", "default": "0"},
		{"key": "total_gold", "label": "Total Gold:", "default": "0"},
		{"key": "win_rate", "label": "Win Rate:", "default": "100%"},
		{"key": "csi", "label": "Saturation:", "default": "0%"},
		{"key": "yield", "label": "Yield:", "default": "100%"},
		{"key": "items_used", "label": "Items Used:", "default": "0"},
		{"key": "collapses", "label": "Collapses:", "default": "0"},
		{"key": "time_mult", "label": "Time Bonus:", "default": "1.0x"},
	]

	## The PERMADEATH line is a row of its own: at 4 px past the last stat it started 2 px BELOW the panel and printed into the stats strip.
	var row_h = (panel_size.y - 20) / (stats.size() + 1)
	for i in range(stats.size()):
		var s = stats[i]
		var y = 18 + i * row_h

		var lbl = Label.new()
		lbl.text = s["label"]
		lbl.position = Vector2(12, y)
		lbl.add_theme_font_size_override("font_size", _fit_px(lbl.text, 11, Vector2(panel_size.x * 0.55 - 12 - 4, row_h)))
		lbl.add_theme_color_override("font_color", LABEL_COLOR)
		panel.add_child(lbl)

		var val = Label.new()
		val.text = s["default"]
		val.position = Vector2(panel_size.x * 0.55, y)
		val.add_theme_font_size_override("font_size", _fit_px(VALUE_SAMPLE, 11, Vector2(panel_size.x * 0.45 - 8, row_h)))
		val.add_theme_color_override("font_color", TEXT_COLOR)
		panel.add_child(val)

		_stat_labels[s["key"]] = val

	var last_y = 18 + stats.size() * row_h
	_permadeath_label = Label.new()
	_permadeath_label.text = "PERMADEATH: OFF"
	_permadeath_label.position = Vector2(12, last_y)
	_permadeath_label.add_theme_font_size_override("font_size", _fit_px(permadeath_label_text(true), 12, Vector2(panel_size.x - 24, row_h)))
	_permadeath_label.add_theme_color_override("font_color", Color(0.5, 0.5, 0.6))
	panel.add_child(_permadeath_label)


func _build_projections_panel(panel_size: Vector2, pos: Vector2) -> void:
	var panel = Control.new()
	panel.position = pos
	panel.size = panel_size
	add_child(panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_BG
	panel_bg.size = panel_size
	panel.add_child(panel_bg)
	_add_border(panel, panel_size)

	var title = Label.new()
	title.text = "PROJECTIONS"
	title.position = Vector2(8, 2)
	title.add_theme_font_size_override("font_size", _fit_px(title.text, 10, Vector2(panel_size.x - 16, TITLE_BAND_H)))
	title.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(title)

	var projs = [
		{"key": "avg_exp_battle", "label": "Avg EXP/battle:", "default": "--"},
		{"key": "battles_per_min", "label": "Battles/min:", "default": "--"},
		{"key": "battles_per_sec", "label": "Battles/sec:", "default": "--"},
		{"key": "projected_exp_10m", "label": "EXP in 10min:", "default": "--"},
		{"key": "projected_gold_10m", "label": "Gold in 10min:", "default": "--"},
		{"key": "accuracy", "label": "Accuracy:", "default": "--"},
	]

	var row_h = (panel_size.y - 20) / projs.size()
	for i in range(projs.size()):
		var p = projs[i]
		var y = 18 + i * row_h

		var lbl = Label.new()
		lbl.text = p["label"]
		lbl.position = Vector2(12, y)
		lbl.add_theme_font_size_override("font_size", _fit_px(lbl.text, 11, Vector2(panel_size.x * 0.55 - 12 - 4, row_h)))
		lbl.add_theme_color_override("font_color", LABEL_COLOR)
		panel.add_child(lbl)

		var val = Label.new()
		val.text = p["default"]
		val.position = Vector2(panel_size.x * 0.55, y)
		val.add_theme_font_size_override("font_size", _fit_px(VALUE_SAMPLE, 11, Vector2(panel_size.x * 0.45 - 8, row_h)))
		val.add_theme_color_override("font_color", COLOR_GOOD)
		panel.add_child(val)

		_projection_labels[p["key"]] = val


func _build_footer(vp_size: Vector2) -> void:
	var footer = Control.new()
	footer.position = Vector2(8, vp_size.y - 32)
	footer.size = Vector2(vp_size.x - 16, 28)
	add_child(footer)

	var footer_bg = ColorRect.new()
	footer_bg.color = PANEL_BG
	footer_bg.size = footer.size
	footer.add_child(footer_bg)

	var btn_data: Array = footer_rows()
	_footer_labels.clear()
	var btn_w = (footer.size.x - 16) / btn_data.size()
	for i in range(btn_data.size()):
		var bx = 4 + i * btn_w
		var lbl = Label.new()
		lbl.text = btn_data[i]
		lbl.position = Vector2(bx, 6)
		lbl.size = Vector2(btn_w - 4, 16)
		lbl.add_theme_font_size_override("font_size", _fit_px(lbl.text, 10, Vector2(btn_w - 4, FOOTER_LABEL_H)))
		_footer_labels.append(lbl)
		lbl.add_theme_color_override("font_color", TEXT_COLOR)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		footer.add_child(lbl)


func _build_battle_log_panel(panel_size: Vector2, pos: Vector2) -> void:
	var panel = Control.new()
	panel.position = pos
	panel.size = panel_size
	add_child(panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_BG
	panel_bg.size = panel_size
	panel.add_child(panel_bg)
	_add_border(panel, panel_size)

	var title = Label.new()
	title.text = "BATTLE LOG"
	title.position = Vector2(8, 2)
	title.add_theme_font_size_override("font_size", _fit_px(title.text, 10, Vector2(panel_size.x - 16, TITLE_BAND_H)))
	title.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(title)

	_battle_log_scroll = ScrollContainer.new()
	_battle_log_scroll.position = Vector2(4, 18)
	_battle_log_scroll.size = Vector2(panel_size.x - 8, panel_size.y - 22)
	_battle_log_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(_battle_log_scroll)

	_battle_log_container = VBoxContainer.new()
	_battle_log_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_battle_log_container.add_theme_constant_override("separation", 2)
	_battle_log_scroll.add_child(_battle_log_container)


func add_battle_result(victory: bool, turns: int, exp_gained: int) -> void:
	_battle_log_entries.append({"victory": victory, "turns": turns, "exp": exp_gained})
	if _battle_log_entries.size() > 10:
		_battle_log_entries.remove_at(0)
	_refresh_battle_log()


func _refresh_battle_log() -> void:
	if is_instance_valid(_battle_log_line):
		if _battle_log_entries.is_empty():
			_battle_log_line.text = "--"
		else:
			var last: Dictionary = _battle_log_entries[-1]
			_battle_log_line.text = "%s  %d turns  +%d EXP" % ["WIN" if last["victory"] else "LOSS", last["turns"], last["exp"]]
			_battle_log_line.add_theme_color_override("font_color", Color(0.4, 0.9, 0.4) if last["victory"] else Color(0.9, 0.3, 0.3))
		return
	if not _battle_log_container or not is_instance_valid(_battle_log_container):
		return
	for child in _battle_log_container.get_children():
		child.queue_free()
	## Newest first: the box shows about one line from the top, so oldest-first hid the latest battle at 100%.
	for idx in range(_battle_log_entries.size() - 1, -1, -1):
		var entry: Dictionary = _battle_log_entries[idx]
		var lbl = Label.new()
		lbl.text = "%s  %d turns  +%d EXP" % ["WIN" if entry["victory"] else "LOSS", entry["turns"], entry["exp"]]
		lbl.add_theme_font_size_override("font_size", _fit_px(lbl.text, 11, _battle_log_scroll.size if _battle_log_scroll else Vector2(1e6, 1e6)))
		lbl.add_theme_color_override("font_color", Color(0.4, 0.9, 0.4) if entry["victory"] else Color(0.9, 0.3, 0.3))
		_battle_log_container.add_child(lbl)


## ═══════════════════════════════════════════════════════════════════════
## PUBLIC API
## ═══════════════════════════════════════════════════════════════════════

func refresh(stats: Dictionary, region_id: String) -> void:
	if not is_inside_tree():
		return

	var current_battles = stats.get("battles_won", _battles_completed)
	var current_exp = stats.get("total_exp", _total_exp)
	var current_gold = stats.get("total_gold", _total_gold)
	_wins = stats.get("consecutive_wins", _wins)

	var now = Time.get_ticks_msec() / 1000.0
	## The SESSION's time, not this panel's: a tier toggle opens it mid-grind, so its own clock read 00:00:00 and 148 battles / 1 s = 8880/min.
	var elapsed: float = float(stats.get("elapsed_seconds", now - _session_start_time))

	_clock_base_sec = elapsed
	_clock_base_tick = now
	_show_clock()

	# Track per-battle EXP delta for rolling average
	if current_battles > _last_battle_count and _last_battle_count > 0:
		var new_battles = current_battles - _last_battle_count
		var delta_exp = current_exp - _last_total_exp
		var time_delta = now - _last_refresh_time
		var time_per_battle = time_delta / float(new_battles) if new_battles > 0 else 0.0
		var exp_per_new_battle = delta_exp / new_battles if new_battles > 0 else 0

		for _i in range(new_battles):
			_exp_history.append(exp_per_new_battle)
			_battle_times.append(time_per_battle)
			if _exp_history.size() > ROLLING_WINDOW:
				_exp_history.remove_at(0)
			if _battle_times.size() > ROLLING_WINDOW:
				_battle_times.remove_at(0)

	_last_refresh_time = now
	_last_battle_count = current_battles
	_last_total_exp = current_exp
	_last_total_gold = current_gold
	_battles_completed = current_battles
	_total_exp = current_exp
	_total_gold = current_gold

	# Rolling average EXP per battle
	var avg_exp_per_battle := 0.0
	if _exp_history.size() > 0:
		var exp_sum := 0
		for e in _exp_history:
			exp_sum += e
		avg_exp_per_battle = float(exp_sum) / _exp_history.size()
	elif _battles_completed > 0:
		avg_exp_per_battle = float(_total_exp) / _battles_completed

	# Rolling average seconds per battle → battles per minute
	var avg_secs_per_battle := 0.0
	if _battle_times.size() > 0:
		var time_sum := 0.0
		for t in _battle_times:
			time_sum += t
		avg_secs_per_battle = time_sum / _battle_times.size()
	var battles_per_min := 0.0
	if avg_secs_per_battle > 0.0:
		battles_per_min = 60.0 / avg_secs_per_battle
	else:
		## Shared floor — see AutogrindSystem.MIN_RATE_WINDOW_MINUTES for why it is one constant.
		var elapsed_min = max(elapsed / 60.0, AutogrindSystem.MIN_RATE_WINDOW_MINUTES)
		battles_per_min = _battles_completed / elapsed_min

	# Rolling gold per battle
	var avg_gold_per_battle := 0.0
	if _battles_completed > 0:
		avg_gold_per_battle = float(_total_gold) / _battles_completed

	var exp_per_min = avg_exp_per_battle * battles_per_min
	var gold_per_min = avg_gold_per_battle * battles_per_min
	var win_rate = 100.0 * _battles_completed / max(_battles_completed + stats.get("collapse_count", 0), 1)

	# Mark this sample if monster adaptation rose since last refresh (efficiency-drop cue)
	var adaptation: float = stats.get("adaptation", 0.0)
	var adapt_event: bool = _last_adaptation >= 0.0 and adaptation > _last_adaptation + 0.001
	_last_adaptation = adaptation

	if _exp_sparkline:
		_exp_sparkline.push_value(exp_per_min, adapt_event)
	if _battlesmin_sparkline:
		_battlesmin_sparkline.push_value(battles_per_min, adapt_event)
	if _gold_sparkline:
		_gold_sparkline.push_value(gold_per_min, adapt_event)
	if _winrate_sparkline:
		_winrate_sparkline.push_value(win_rate, adapt_event)

	_update_stat("battles", str(_battles_completed))
	_update_stat("total_exp", str(_total_exp))
	_update_stat("total_gold", str(_total_gold))
	_update_stat("win_rate", "%.0f%%" % win_rate)
	var csi_val = stats.get("csi", 0.0)
	_update_stat("csi", "%.0f%%" % (csi_val * 100.0))
	var yield_val = stats.get("yield_multiplier", 1.0)
	_update_stat("yield", "%.0f%%" % (yield_val * 100.0))
	var consumed = stats.get("items_consumed", {})
	var total_consumed = 0
	for key in consumed:
		total_consumed += consumed[key]
	_update_stat("items_used", str(total_consumed) if total_consumed > 0 else "0")
	_update_stat("collapses", str(stats.get("collapse_count", 0)))
	var time_mult = stats.get("time_multiplier", 1.0)
	_update_stat("time_mult", "%.1fx" % time_mult)

	if _permadeath_label and is_instance_valid(_permadeath_label):
		var staking = AutogrindSystem.permadeath_staking_enabled
		_permadeath_label.text = permadeath_label_text(staking)
		_permadeath_label.add_theme_color_override("font_color", Color(0.9, 0.2, 0.2) if staking else Color(0.5, 0.5, 0.6))

	var avg_label := "~%d" % int(avg_exp_per_battle) if _exp_history.size() > 0 else ("~%d" % int(avg_exp_per_battle) if _battles_completed >= 3 else "--")
	_update_projection("avg_exp_battle", avg_label)
	_update_projection("battles_per_min", "%.1f" % battles_per_min if battles_per_min > 0 else "--")
	var bps = battles_per_min / 60.0
	_update_projection("battles_per_sec", "%.1f" % bps if bps >= 1.0 else ("--" if bps <= 0 else "%.2f" % bps))
	_update_projection("projected_exp_10m", "~%d" % int(avg_exp_per_battle * battles_per_min * 10) if battles_per_min > 0 else "--")
	_update_projection("projected_gold_10m", "~%d" % int(gold_per_min * 10) if battles_per_min > 0 else "--")

	# Record a prediction every 5 battles
	if _battles_completed > 0 and _battles_completed % 5 == 0 and avg_exp_per_battle > 0:
		var already_recorded := false
		for pred in _predictions:
			if pred["at_battle"] == _battles_completed:
				already_recorded = true
				break
		if not already_recorded:
			## Store the DELTA this projection claims plus the baseline it was made from — not a
			## cumulative total. See the accuracy check below for why that distinction is the whole bug.
			_predictions.append({
				"predicted_delta": int(avg_exp_per_battle * 5),
				"baseline_exp": _total_exp,
				"at_battle": _battles_completed,
				"target_battle": _battles_completed + 5,
			})

	# Check old predictions for accuracy
	for pred in _predictions.duplicate():
		if _battles_completed >= pred["target_battle"]:
			## ⛔ DELTAS, not cumulative totals. This compared `_total_exp + 5 battles` against
			## `_total_exp` later and divided by the CUMULATIVE figure, so the denominator grew all
			## session and the same projection error reported better and better. Measured with a
			## constant 20% over-estimate every single time:
			##   shipped  80% -> 89 -> 92 -> 94 ... -> 98%   climbs toward perfect
			##   deltas   80% flat                           reports the error that is actually there
			## A number that flatters itself with session length tells the player nothing about the
			## projection it is grading.
			var actual_delta: int = _total_exp - int(pred["baseline_exp"])
			_update_projection("accuracy", "%.0f%%" % projection_accuracy(int(pred["predicted_delta"]), actual_delta))
			_predictions.erase(pred)

	if _stats_strip and is_instance_valid(_stats_strip):
		_stats_strip.refresh(stats, region_id)

	_update_corruption_tint(stats)


## The header ticks every frame from the last session time handed in: refresh() only runs when a battle ends, so it sat frozen for a whole normal-speed battle.
func _process(_delta: float) -> void:
	_show_clock()


func _show_clock() -> void:
	if _elapsed_label == null or not is_instance_valid(_elapsed_label):
		return
	var t: int = int(_clock_base_sec + Time.get_ticks_msec() / 1000.0 - _clock_base_tick)
	var text := "%02d:%02d:%02d" % [t / 3600, (t % 3600) / 60, t % 60]
	if _elapsed_label.text != text:
		_elapsed_label.text = text


## Names this screen's own pause binding, the one its footer and _input use.
func set_paused(paused: bool) -> void:
	_paused = paused
	if _paused_label and is_instance_valid(_paused_label):
		_paused_label.text = paused_text() if paused else ""
		_paused_label.visible = paused


func set_ludicrous_mode(enabled: bool) -> void:
	if _ludicrous_label and is_instance_valid(_ludicrous_label):
		_ludicrous_label.text = "LUDICROUS SPEED" if enabled else ""
		_ludicrous_label.visible = enabled


# Tick 266: removed dead stub methods. `add_highlight` and
# `update_rule_triggers` were no-op pass stubs from a now-stale
# anticipated parity with AutogrindMonitor. AutogrindUI only calls
# these on `_monitor` (never on `_dashboard`), and GameLoop's
# `_autogrind_dashboard` doesn't call them either. They were dead
# code that read as "intentionally swallow events" — misleading.
# Reintroduce when the Dashboard actually needs the surface.


## The stakes caption, pure and static so a guard can RENDER both states instead of parsing this
## file. It used to be `"PERMADEATH: %s (3x EXP)" % (...)`: the 3x is applied nowhere on the live
## path (permadeath_multiplier reaches only _simulate_battle, whose caller has no callers), and the
## suffix sat OUTSIDE the conditional, so a disabled dashboard also advertised it.
## The number is derived, because three surfaces quote this trade and one of them was wrong.
static func permadeath_label_text(staking: bool) -> String:
	if not staking:
		return "PERMADEATH: OFF"
	return "PERMADEATH: ON (+%d%% growth)" % AutogrindSystem.staking_growth_bonus_percent()


func _update_stat(key: String, value: String) -> void:
	if key in _stat_labels and is_instance_valid(_stat_labels[key]):
		_stat_labels[key].text = value


## Grades one EXP projection: how close the DELTA it claimed came to the delta that happened.
## ⛔ DELTAS, NOT CUMULATIVE TOTALS. This used to compare `_total_exp + 5 battles` against `_total_exp`
## later and divide by the cumulative figure, so the denominator grew all session and an unchanged
## projection error reported better and better. Measured, with a projection over by 20% EVERY time:
##   cumulative  80% -> 89 -> 92 -> 94 -> 95 -> 96 -> 97 -> 97 -> 97 -> 98%
##   deltas      80% flat
## And late in a session a projection TWENTY TIMES too high scored 99% under the old form, 5% under
## this one. A number that flatters itself with session length grades nothing.
##
## Public (no underscore) so the guard can exercise THIS function instead of a copy of the arithmetic
## — a test that reimplements the formula keeps passing when the shipped one changes.
func projection_accuracy(predicted_delta: int, actual_delta: int) -> float:
	var error_pct: float = abs(actual_delta - predicted_delta) / max(float(predicted_delta), 1.0) * 100.0
	return max(0.0, 100.0 - error_pct)


func _update_projection(key: String, value: String) -> void:
	_projection_values[key] = value
	if key in _projection_labels and is_instance_valid(_projection_labels[key]):
		_projection_labels[key].text = value
	_refresh_projection_line()


## ═══════════════════════════════════════════════════════════════════════
## COMPACT BOTTOM (large Text Size): projections, battle log and stats strip become one-liners
## ═══════════════════════════════════════════════════════════════════════

## Short labels for the compact projections readout, in the full panel's order, with the widest value each one shows.
const PROJECTION_SHORT := [
	["avg_exp_battle", "EXP/battle", "~9999999"], ["battles_per_min", "Battles/min", "999.9"], ["battles_per_sec", "Battles/sec", "99.9"],
	["projected_exp_10m", "EXP 10min", "~99999999"], ["projected_gold_10m", "Gold 10min", "~99999999"], ["accuracy", "Accuracy", "100%"],
]
const PROJECTION_SEP := "  ·  "
const ONE_LINE_BASE_PX := 11

var _compact_bottom: bool = false
var _projection_values: Dictionary = {}
var _projection_line: Label = null
## Which fields share a row of the compact projections, fixed at build from the widest values so a refresh never reflows.
var _projection_rows: Array = []
var _battle_log_line: Label = null


## True when Text Size is above 100% and the authored strip would run into the footer; at 100% nothing moves.
func compact_bottom_needed(strip_y: float, footer_top: float, strip_w: float) -> bool:
	if TextScale.scaled(100) <= 100:
		return false
	return strip_y + AutogrindStatsStrip.height_for_width(strip_w) > footer_top - 4.0


func is_compact_bottom() -> bool:
	return _compact_bottom


## What a Label at the one-liner size measures for `text`: its own minimum, which adds line spacing a Font height leaves out.
func _label_size(text: String) -> Vector2:
	var probe := Label.new()
	probe.text = text
	probe.add_theme_font_size_override("font_size", TextScale.scaled(ONE_LINE_BASE_PX))
	add_child(probe)
	var sz: Vector2 = probe.get_minimum_size()
	remove_child(probe)
	probe.free()
	return sz


func _projection_text(rows: Array, sample: bool) -> String:
	var lines: Array = []
	for row in rows:
		var parts: Array = []
		for pair in row:
			parts.append("%s %s" % [pair[1], pair[2] if sample else str(_projection_values.get(pair[0], "--"))])
		lines.append(PROJECTION_SEP.join(parts))
	return "\n".join(lines)


## Greedy rows: each field joins the current row while the widest values still fit `width`.
func _plan_projection_rows(width: float) -> Array:
	var rows: Array = [[]]
	for pair in PROJECTION_SHORT:
		var trial: Array = (rows[-1] as Array).duplicate()
		trial.append(pair)
		if (rows[-1] as Array).is_empty() or _label_size(_projection_text([trial], true)).x <= width:
			rows[-1] = trial
		else:
			rows.append([pair])
	return rows


## Session stats keep the full bottom height on the left; on the right, two one-line panels sit above a full-column strip.
func _build_compact_bottom(y: float, footer_top: float, stats_w: float, col_w: float, col_x: float) -> void:
	_build_session_stats_panel(Vector2(stats_w, footer_top - 4.0 - y), Vector2(8, y))
	_projection_rows = _plan_projection_rows(col_w - 24.0)
	var proj_h: float = _label_size(_projection_text(_projection_rows, true)).y
	_projection_line = _build_one_line_panel("PROJECTIONS", Vector2(col_w, TITLE_BAND_H + 6.0 + proj_h), Vector2(col_x, y), COLOR_GOOD, proj_h)
	_refresh_projection_line()
	y += TITLE_BAND_H + 6.0 + proj_h + 4.0
	var log_h: float = _label_size("LOSS  999 turns  +9999999 EXP").y
	_battle_log_line = _build_one_line_panel("LAST BATTLE", Vector2(col_w, TITLE_BAND_H + 6.0 + log_h), Vector2(col_x, y), TEXT_COLOR, log_h)
	var panel_h: float = TITLE_BAND_H + 6.0 + log_h
	_refresh_battle_log()
	y += panel_h + 4.0
	_stats_strip = AutogrindStatsStrip.new()
	_stats_strip.position = Vector2(col_x, y)
	_stats_strip.size = Vector2(col_w, AutogrindStatsStrip.height_for_width(col_w))
	add_child(_stats_strip)


func _build_one_line_panel(title_text: String, panel_size: Vector2, pos: Vector2, color: Color, line_h: float) -> Label:
	var panel = Control.new()
	panel.position = pos
	panel.size = panel_size
	add_child(panel)
	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_BG
	panel_bg.size = panel_size
	panel.add_child(panel_bg)
	_add_border(panel, panel_size)
	var title = Label.new()
	title.text = title_text
	title.position = Vector2(8, 2)
	title.add_theme_font_size_override("font_size", _fit_px(title.text, 10, Vector2(panel_size.x - 16, TITLE_BAND_H)))
	title.add_theme_color_override("font_color", DISABLED_COLOR)
	panel.add_child(title)
	var line = Label.new()
	line.position = Vector2(12, TITLE_BAND_H + 2.0)
	line.size = Vector2(panel_size.x - 24, line_h)
	line.clip_text = true
	line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_theme_font_size_override("font_size", TextScale.scaled(ONE_LINE_BASE_PX))
	line.add_theme_color_override("font_color", color)
	panel.add_child(line)
	return line


func _refresh_projection_line() -> void:
	if not is_instance_valid(_projection_line):
		return
	_projection_line.text = _projection_text(_projection_rows, false)


## ═══════════════════════════════════════════════════════════════════════
## INPUT HANDLING
## ═══════════════════════════════════════════════════════════════════════

func _input(event: InputEvent) -> void:
	if not visible:
		return
	var action = AutogrindInputHelper.classify_event(event)
	match action:
		"pause":
			pause_requested.emit()
		"adjust_rules":
			adjust_rules_requested.emit()
		"exit":
			exit_requested.emit()
		"tier_cycle":
			tier_cycle_requested.emit()
		_:
			return
	get_viewport().set_input_as_handled()


## ═══════════════════════════════════════════════════════════════════════
## UTILITY
## ═══════════════════════════════════════════════════════════════════════

func _update_corruption_tint(stats: Dictionary) -> void:
	if not _corruption_tint or not is_instance_valid(_corruption_tint):
		return
	var corruption := stats.get("corruption", 0.0) as float
	var t := clampf(corruption / CORRUPTION_THRESHOLD, 0.0, 1.0)
	# Lerp hue: low corruption = purple-red tint, high = saturated red
	var r := lerpf(0.5, 0.85, t)
	var g := lerpf(0.0, 0.0, t)
	var b := lerpf(0.1, 0.0, t)
	var a := t * CORRUPTION_TINT_MAX_ALPHA
	_corruption_tint.color = Color(r, g, b, a)


func _add_border(parent: Control, panel_size: Vector2) -> void:
	var top = ColorRect.new()
	top.color = BORDER_LIGHT
	top.size = Vector2(panel_size.x, 2)
	parent.add_child(top)

	var left_b = ColorRect.new()
	left_b.color = BORDER_LIGHT
	left_b.size = Vector2(2, panel_size.y)
	parent.add_child(left_b)

	var bottom = ColorRect.new()
	bottom.color = BORDER_SHADOW
	bottom.position = Vector2(0, panel_size.y - 2)
	bottom.size = Vector2(panel_size.x, 2)
	parent.add_child(bottom)

	var right_b = ColorRect.new()
	right_b.color = BORDER_SHADOW
	right_b.position = Vector2(panel_size.x - 2, 0)
	right_b.size = Vector2(2, panel_size.y)
	parent.add_child(right_b)
