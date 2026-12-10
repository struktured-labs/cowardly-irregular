extends Control
class_name AutogrindMonitor

## AutogrindMonitor - Real-time grinding analytics dashboard
## Displays during active autogrind: performance metrics, event log,
## rule trigger tracking, CSI/yield visualization, and interrupt controls.
## Style: calm, analytical, tactical. "Battle analytics terminal" in retro Win98 aesthetic.

signal pause_requested()
signal adjust_rules_requested()
signal exit_requested()
signal tier_cycle_requested()

## Visual style (matches AutogrindUI dark theme)
const BG_COLOR = Color(0.08, 0.06, 0.12, 0.95)
const PANEL_BG = Color(0.06, 0.05, 0.10)
const BORDER_LIGHT = Color(0.5, 0.4, 0.6)
const BORDER_SHADOW = Color(0.2, 0.15, 0.25)
const TEXT_COLOR = Color(0.9, 0.9, 0.9)
const HEADER_COLOR = Color(1.0, 1.0, 0.4)
const LABEL_COLOR = Color(0.6, 0.6, 0.7)
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)

## Metric colors
const COLOR_GOOD = Color(0.4, 0.9, 0.4)
const COLOR_WARN = Color(0.9, 0.8, 0.2)
const COLOR_BAD = Color(0.9, 0.3, 0.3)
const COLOR_NEUTRAL = Color(0.7, 0.7, 0.8)

## Severity colors for highlight window
const SEVERITY_COLORS = {
	"info": Color(0.85, 0.85, 0.9),
	"warning": Color(1.0, 0.85, 0.2),
	"danger": Color(1.0, 0.3, 0.3),
	"success": Color(0.4, 1.0, 0.4),
}

## Bar colors for CSI gradient (green -> yellow -> red)
const CSI_COLOR_LOW = Color(0.3, 0.8, 0.3)
const CSI_COLOR_MID = Color(0.8, 0.8, 0.2)
const CSI_COLOR_HIGH = Color(0.8, 0.2, 0.2)

## Layout
const METRIC_CELL_W = 180
const METRIC_CELL_H = 52
const MAX_HIGHLIGHTS = 50
const VISIBLE_HIGHLIGHTS = 8

## State for trend tracking
var _prev_stats: Dictionary = {}
var _trend_history: Dictionary = {}  # metric_name -> Array of last N values
const TREND_WINDOW = 5

## Highlight entries
var _highlights: Array = []  # Array of {text, severity, timestamp}

## Rule trigger data
var _rule_triggers: Dictionary = {}  # rule_desc -> count

## UI node references
var _metrics_panel: Control
var _highlight_panel: Control
var _highlight_container: VBoxContainer
var _highlight_scroll: ScrollContainer
var _rule_panel: Control
var _rule_container: VBoxContainer
var _csi_panel: Control
var _footer_panel: Control

## Metric value labels (for real-time updating without rebuild)
var _metric_labels: Dictionary = {}  # metric_key -> {value: Label, trend: Label, bar: ColorRect}

## CSI bar references
var _csi_bar_fill: ColorRect
var _csi_label: Label
var _yield_label: Label
var _aa_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	call_deferred("_build_ui")


func _build_ui() -> void:
	for child in get_children():
		child.queue_free()

	var vp_size = get_viewport().get_visible_rect().size
	if vp_size.x == 0 or vp_size.y == 0:
		vp_size = Vector2(1280, 720)

	# Background
	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# Right-click to exit
	MenuMouseHelper.add_right_click_cancel(bg, func() -> void: exit_requested.emit())

	## ⛔ EVERY HEIGHT BELOW IS THE FACE'S OWN LINE, not a typed pixel count. The fixed layout (38 px header,
	## 52 px cells with the value at y 16, a 42 px strip, 22 px rule rows, a 28 px footer) was authored for
	## the old face; the pixel face's 14 px line is 24 px tall, so at the DEFAULT 100% the strip printed
	## "Corrup0.35", each metric value sat on its label and the footer ran off the screen (.874).
	## Each box keeps its authored size as a floor and grows to hold the text it carries.
	var lh: float = _line_h(14)
	var header_h: float = maxf(38.0, lh + 12.0)
	_build_header(vp_size, header_h)

	# Layout:
	# Top area: Performance Dashboard (full width, 2 rows of 3 metrics)
	# Middle: Rule Monitor (left ~45%) | Highlight Window (right ~55%)
	# Bottom strip: CSI/Yield bar + Footer controls

	var content_y = 6.0 + header_h + 8.0
	var footer_h: float = maxf(28.0, lh + 8.0)
	var footer_y: float = vp_size.y - footer_h - 4.0
	var csi_h: float = maxf(42.0, 2.0 * lh + 10.0)
	var csi_y: float = footer_y - 6.0 - csi_h

	# Performance Dashboard (top)
	var cell_h: float = maxf(METRIC_CELL_H, lh + _line_h(16) + 14.0)
	var cells_y: float = maxf(16.0, lh + 4.0)
	var dash_h = cells_y + cell_h * 2 + 4.0
	_build_performance_dashboard(vp_size, content_y, dash_h, cells_y, cell_h)
	content_y += dash_h + 4

	var mid_h = csi_y - 4.0 - content_y

	# Rule Monitor (middle-left)
	var rule_w = int(vp_size.x * 0.42)
	_build_rule_monitor(Vector2(rule_w, mid_h), Vector2(8, content_y))

	# Highlight Window (middle-right)
	var hl_w = int(vp_size.x - rule_w - 24)
	_build_highlight_window(Vector2(hl_w, mid_h), Vector2(rule_w + 16, content_y))
	content_y += mid_h + 4

	# CSI / Yield strip
	_build_csi_strip(vp_size, csi_y, csi_h)

	# Footer
	_build_footer(vp_size, footer_y, footer_h)


## The face's line height at a base size, at the current Text Size.
func _line_h(base: int) -> float:
	var fnt: Font = get_theme_font("font", "Label")
	return fnt.get_height(TextScale.scaled(base)) if fnt else float(TextScale.scaled(base)) + 4.0


## The width the face draws `text` at a base size, at the current Text Size.
func _text_w(text: String, base: int) -> float:
	var fnt: Font = get_theme_font("font", "Label")
	return fnt.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TextScale.scaled(base)).x if fnt else float(text.length() * TextScale.scaled(base))


func _tf() -> float:
	return maxf(1.0, float(TextScale.scaled(100)) / 100.0)


func _build_header(vp_size: Vector2, header_h: float) -> void:
	var header = ColorRect.new()
	header.color = PANEL_BG
	header.position = Vector2(8, 6)
	header.size = Vector2(vp_size.x - 16, header_h)
	add_child(header)
	_add_border(header, header.size)

	var title = Label.new()
	title.text = "AUTOGRIND MONITOR"
	var text_y: float = 6.0 + (header_h - _line_h(14)) / 2.0
	title.position = Vector2(16, text_y)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", HEADER_COLOR)
	add_child(title)

	# Elapsed time (updated in refresh)
	var elapsed_lbl = Label.new()
	elapsed_lbl.name = "ElapsedLabel"
	elapsed_lbl.text = "00:00:00"
	## Right-aligned by the widest clock and tier text the face draws, so neither runs off the bar or into the other.
	var elapsed_x: float = vp_size.x - 20.0 - _text_w("00:00:00", 14)
	elapsed_lbl.position = Vector2(elapsed_x, text_y)
	elapsed_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	elapsed_lbl.add_theme_color_override("font_color", LABEL_COLOR)
	add_child(elapsed_lbl)

	var tier_lbl = Label.new()
	tier_lbl.name = "TierLabel"
	tier_lbl.text = "[Tier 1]"
	tier_lbl.position = Vector2(elapsed_x - 16.0 - _text_w("[Tier 1]", 14), text_y)
	tier_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	tier_lbl.add_theme_color_override("font_color", COLOR_WARN)
	add_child(tier_lbl)


func _build_performance_dashboard(vp_size: Vector2, y_start: float, dash_h: float, cells_y: float, cell_h: float) -> void:
	_metrics_panel = Control.new()
	_metrics_panel.position = Vector2(8, y_start)
	_metrics_panel.size = Vector2(vp_size.x - 16, dash_h)
	add_child(_metrics_panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_BG
	panel_bg.size = _metrics_panel.size
	_metrics_panel.add_child(panel_bg)
	_add_border(_metrics_panel, _metrics_panel.size)

	var dash_title = Label.new()
	dash_title.text = "PERFORMANCE"
	dash_title.position = Vector2(8, 2)
	dash_title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	dash_title.add_theme_color_override("font_color", DISABLED_COLOR)
	_metrics_panel.add_child(dash_title)

	# 3x2 grid of metrics
	var metrics = [
		{"key": "exp_per_min", "label": "EXP/min", "format": "%.0f", "row": 0, "col": 0},
		{"key": "jp_per_min", "label": "JP/min", "format": "%.0f", "row": 0, "col": 1},
		{"key": "gold_per_min", "label": "Gold/min", "format": "%.0f", "row": 0, "col": 2},
		{"key": "encounters_per_min", "label": "Enc/min", "format": "%.1f", "row": 1, "col": 0},
		{"key": "stability", "label": "Stability", "format": "%.0f%%", "row": 1, "col": 1},
		{"key": "yield_pct", "label": "Yield", "format": "%.0f%%", "row": 1, "col": 2},
	]

	var cell_w = (_metrics_panel.size.x - 24) / 3.0

	for m in metrics:
		var cell_x = 8 + m["col"] * cell_w
		var cell_y = cells_y + m["row"] * cell_h
		_build_metric_cell(m["key"], m["label"], m["format"], Vector2(cell_x, cell_y), Vector2(cell_w - 4, cell_h - 4))


func _build_metric_cell(key: String, label_text: String, _fmt: String,
		pos: Vector2, cell_size: Vector2) -> void:
	var cell = Control.new()
	cell.position = pos
	cell.size = cell_size
	_metrics_panel.add_child(cell)

	# Cell background
	var cell_bg = ColorRect.new()
	cell_bg.color = Color(0.05, 0.04, 0.09)
	cell_bg.size = cell_size
	cell.add_child(cell_bg)

	# Metric label
	var lbl = Label.new()
	lbl.text = label_text
	lbl.position = Vector2(6, 2)
	lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	lbl.add_theme_color_override("font_color", LABEL_COLOR)
	cell.add_child(lbl)

	# Metric value
	var val_lbl = Label.new()
	val_lbl.text = "--"
	val_lbl.position = Vector2(6, 2.0 + _line_h(14))
	val_lbl.add_theme_font_size_override("font_size", TextScale.scaled(16))
	val_lbl.add_theme_color_override("font_color", COLOR_GOOD)
	cell.add_child(val_lbl)

	# Trend indicator
	var trend_lbl = Label.new()
	trend_lbl.text = ""
	var arrow_w: float = maxf(_text_w("^", 14), maxf(_text_w("v", 14), _text_w("-", 14)))
	trend_lbl.position = Vector2(cell_size.x - 8.0 - arrow_w, 2.0 + _line_h(14))
	trend_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	trend_lbl.add_theme_color_override("font_color", COLOR_NEUTRAL)
	cell.add_child(trend_lbl)

	# Thin bottom bar (shows relative performance)
	var bar_bg = ColorRect.new()
	bar_bg.color = Color(0.1, 0.1, 0.15)
	bar_bg.position = Vector2(6, cell_size.y - 6)
	bar_bg.size = Vector2(cell_size.x - 12, 3)
	cell.add_child(bar_bg)

	var bar_fill = ColorRect.new()
	bar_fill.color = COLOR_GOOD
	bar_fill.position = Vector2(6, cell_size.y - 6)
	bar_fill.size = Vector2(0, 3)
	cell.add_child(bar_fill)

	_metric_labels[key] = {
		"value": val_lbl,
		"trend": trend_lbl,
		"bar": bar_fill,
		"bar_max_w": cell_size.x - 12,
		"format": _fmt,
	}


func _build_highlight_window(panel_size: Vector2, pos: Vector2) -> void:
	_highlight_panel = Control.new()
	_highlight_panel.position = pos
	_highlight_panel.size = panel_size
	add_child(_highlight_panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_BG
	panel_bg.size = panel_size
	_highlight_panel.add_child(panel_bg)
	_add_border(_highlight_panel, panel_size)

	var title = Label.new()
	title.text = "EVENT LOG"
	title.position = Vector2(8, 2)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", DISABLED_COLOR)
	_highlight_panel.add_child(title)

	_highlight_scroll = ScrollContainer.new()
	var list_y: float = _line_h(14) + 4.0
	_highlight_scroll.position = Vector2(4, list_y)
	_highlight_scroll.size = Vector2(panel_size.x - 8, panel_size.y - list_y - 4.0)
	_highlight_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_highlight_panel.add_child(_highlight_scroll)

	_highlight_container = VBoxContainer.new()
	_highlight_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_highlight_scroll.add_child(_highlight_container)

	# Add a separator theme to keep entries compact
	_highlight_container.add_theme_constant_override("separation", 1)


func _build_rule_monitor(panel_size: Vector2, pos: Vector2) -> void:
	_rule_panel = Control.new()
	_rule_panel.position = pos
	_rule_panel.size = panel_size
	add_child(_rule_panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_BG
	panel_bg.size = panel_size
	_rule_panel.add_child(panel_bg)
	_add_border(_rule_panel, panel_size)

	var title = Label.new()
	title.text = "RULE TRIGGERS"
	title.position = Vector2(8, 2)
	title.add_theme_font_size_override("font_size", TextScale.scaled(14))
	title.add_theme_color_override("font_color", DISABLED_COLOR)
	_rule_panel.add_child(title)

	var scroll = ScrollContainer.new()
	var list_y: float = _line_h(14) + 4.0
	scroll.position = Vector2(4, list_y)
	scroll.size = Vector2(panel_size.x - 8, panel_size.y - list_y - 4.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rule_panel.add_child(scroll)

	_rule_container = VBoxContainer.new()
	_rule_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rule_container)
	_rule_container.add_theme_constant_override("separation", 2)


func _build_csi_strip(vp_size: Vector2, y_pos: float, strip_h: float) -> void:
	_csi_panel = Control.new()
	_csi_panel.position = Vector2(8, y_pos)
	_csi_panel.size = Vector2(vp_size.x - 16, strip_h)
	add_child(_csi_panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_BG
	panel_bg.size = _csi_panel.size
	_csi_panel.add_child(panel_bg)
	_add_border(_csi_panel, _csi_panel.size)

	## ⛔ FLOWED BY MEASURED WIDTH, not typed x. The values sat at x 76 / 210 / 360, which the old face's
	## "Corruption:" cleared and the pixel face's does not: at 100% the strip printed "Corrup0.35" (.874).
	## Each value reserves the widest text its formatter emits, so a growing number cannot reach the next title.
	var lh: float = _line_h(14)
	var row1_y: float = 4.0
	var row2_y: float = 6.0 + lh
	var x: float = 8.0

	var csi_title := _strip_label("CSI", LABEL_COLOR, x, row1_y)
	x += _text_w(csi_title.text, 14) + 6.0
	var bar_w: float = 140.0 * _tf()
	var bar_h: float = 12.0 * _tf()
	var bar_y: float = row1_y + (lh - bar_h) / 2.0

	# CSI bar background
	var bar_bg = ColorRect.new()
	bar_bg.color = Color(0.1, 0.1, 0.15)
	bar_bg.position = Vector2(x, bar_y)
	bar_bg.size = Vector2(bar_w, bar_h)
	_csi_panel.add_child(bar_bg)

	# CSI bar fill
	_csi_bar_fill = ColorRect.new()
	_csi_bar_fill.color = CSI_COLOR_LOW
	_csi_bar_fill.position = Vector2(x, bar_y)
	_csi_bar_fill.size = Vector2(0, bar_h)
	_csi_panel.add_child(_csi_bar_fill)
	x += bar_w + 6.0

	# CSI numeric
	_csi_label = _strip_label("0.000", TEXT_COLOR, x, row1_y)
	x += _text_w("0.000", 14) + 20.0
	# Yield multiplier
	x = _strip_pair("Yield:", x, row1_y)
	_yield_label = _strip_label("100%", COLOR_GOOD, x, row1_y)
	x += _text_w("999%", 14) + 20.0
	# Automation Affinity
	x = _strip_pair("Affinity:", x, row1_y)
	_aa_label = _strip_label("0.000", COLOR_NEUTRAL, x, row1_y)

	# Second row: corruption + adaptation + region crack
	x = _strip_pair("Corruption:", 8.0, row2_y)
	var corr_val := _strip_label("0.00", COLOR_GOOD, x, row2_y)
	corr_val.name = "CorruptionVal"
	x += _text_w("99.99", 14) + 20.0
	x = _strip_pair("Adaptation:", x, row2_y)
	var adapt_val := _strip_label("0.00", COLOR_NEUTRAL, x, row2_y)
	adapt_val.name = "AdaptationVal"
	x += _text_w("99.99", 14) + 20.0
	x = _strip_pair("Region Crack:", x, row2_y)
	var crack_val := _strip_label("Lv.0", COLOR_NEUTRAL, x, row2_y)
	crack_val.name = "CrackVal"


func _strip_label(text: String, color: Color, x: float, y: float) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.position = Vector2(x, y)
	lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	lbl.add_theme_color_override("font_color", color)
	_csi_panel.add_child(lbl)
	return lbl


## A title in the label colour; returns where its value starts.
func _strip_pair(title: String, x: float, y: float) -> float:
	_strip_label(title, LABEL_COLOR, x, y)
	return x + _text_w(title, 14) + 6.0


func _build_footer(vp_size: Vector2, footer_y: float, footer_h: float) -> void:
	_footer_panel = Control.new()
	_footer_panel.position = Vector2(8, footer_y)
	_footer_panel.size = Vector2(vp_size.x - 16, footer_h)
	add_child(_footer_panel)

	var footer_bg = ColorRect.new()
	footer_bg.color = PANEL_BG
	footer_bg.size = _footer_panel.size
	_footer_panel.add_child(footer_bg)

	# Four action buttons spaced across footer
	# Derived from AutogrindInputHelper, which owns the bindings these rows describe.
	var btn_data = [
		{"text": "%s: Pause" % AutogrindInputHelper.hint_for("pause"), "action": "pause", "x": 0},
		{"text": "%s: Adjust Rules" % AutogrindInputHelper.hint_for("adjust_rules"), "action": "adjust", "x": 1},
		{"text": "%s: %s" % [AutogrindInputHelper.hint_for("tier_cycle"), AutogrindInputHelper.tier_control_label()], "action": "tier", "x": 2},
		{"text": "%s: Exit" % AutogrindInputHelper.hint_for("exit"), "action": "exit", "x": 3},
	]

	var btn_w = (_footer_panel.size.x - 16) / 4.0
	for i in range(btn_data.size()):
		var data = btn_data[i]
		var bx = 4 + i * btn_w
		var btn_ctrl = _create_footer_button(data["text"], data["action"], bx, btn_w - 4, footer_h - 4.0)
		_footer_panel.add_child(btn_ctrl)


func _create_footer_button(text: String, action_name: String,
		x_pos: float, width: float, height: float = 24.0) -> Control:
	var ctrl = Control.new()
	ctrl.position = Vector2(x_pos, 2)
	ctrl.size = Vector2(width, height)

	var bg = ColorRect.new()
	bg.color = Color(0.12, 0.10, 0.18)
	bg.size = ctrl.size
	ctrl.add_child(bg)

	# Simple 1px border
	var top_b = ColorRect.new()
	top_b.color = BORDER_LIGHT
	top_b.size = Vector2(width, 1)
	ctrl.add_child(top_b)

	var bot_b = ColorRect.new()
	bot_b.color = BORDER_SHADOW
	bot_b.position = Vector2(0, height - 1.0)
	bot_b.size = Vector2(width, 1)
	ctrl.add_child(bot_b)

	var lbl = Label.new()
	lbl.text = text
	lbl.position = Vector2(4, 1)
	lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	lbl.add_theme_color_override("font_color", TEXT_COLOR)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ctrl.add_child(lbl)
	## A no-wrap Label resets an earlier-assigned size when it enters the tree; assign it after add_child.
	lbl.size = Vector2(width - 8, height - 2.0)

	# Mouse click support
	var callback = func() -> void:
		match action_name:
			"pause":
				pause_requested.emit()
			"adjust":
				adjust_rules_requested.emit()
			"tier":
				tier_cycle_requested.emit()
			"exit":
				exit_requested.emit()

	MenuMouseHelper.make_clickable(ctrl, 0, width, height, callback, func() -> void: pass)

	return ctrl


## ═══════════════════════════════════════════════════════════════════════
## PUBLIC API - Called by AutogrindUI during active grinding
## ═══════════════════════════════════════════════════════════════════════

func refresh(stats: Dictionary, region_id: String) -> void:
	"""Update all dashboard metrics with latest data.
	stats: from AutogrindController.get_grind_stats() merged with AutogrindSystem data.
	region_id: current grinding region for CSI lookup."""
	if not is_inside_tree():
		return

	# Update elapsed time display
	var elapsed_seconds = stats.get("elapsed_seconds", 0.0)
	if elapsed_seconds == 0.0:
		# Fallback: compute from AutogrindSystem directly
		var sys_stats = AutogrindSystem.get_grind_stats()
		elapsed_seconds = sys_stats.get("elapsed_seconds", 0.0)

	var elapsed_label = get_node_or_null("ElapsedLabel")
	if elapsed_label:
		var hours = int(elapsed_seconds) / 3600
		var minutes = (int(elapsed_seconds) % 3600) / 60
		var seconds = int(elapsed_seconds) % 60
		elapsed_label.text = "%02d:%02d:%02d" % [hours, minutes, seconds]

	# Get system-level stats for per-minute rates
	var sys_stats = AutogrindSystem.get_grind_stats()

	# Merge controller stats with system stats for display
	var exp_per_min = sys_stats.get("exp_per_min", 0.0)
	var jp_per_min = sys_stats.get("jp_per_min", 0.0)
	var gold_per_min = sys_stats.get("gold_per_min", 0.0)
	var enc_per_min = sys_stats.get("encounters_per_min", 0.0)

	# Compute stability from party HP and alive count
	var stability = _compute_stability(stats)

	# Get yield from CSI
	var yield_pct = AutogrindSystem.get_yield_multiplier(region_id) * 100.0

	# Update each metric
	_update_metric("exp_per_min", exp_per_min)
	_update_metric("jp_per_min", jp_per_min)
	_update_metric("gold_per_min", gold_per_min)
	_update_metric("encounters_per_min", enc_per_min)
	_update_metric("stability", stability)
	_update_metric("yield_pct", yield_pct)

	# Update CSI strip
	_update_csi_strip(region_id, stats)

	# Save current stats for next trend comparison
	_prev_stats = stats.duplicate()


func _compute_stability(stats: Dictionary) -> float:
	"""Compute party stability as a percentage.
	Based on corruption, efficiency safety margin, and party alive status."""
	var corruption = stats.get("corruption", AutogrindSystem.meta_corruption_level)
	var efficiency = stats.get("efficiency", AutogrindSystem.efficiency_multiplier)

	# Stability decreases with corruption and extreme efficiency
	var corr_factor = 1.0 - clampf(corruption / AutogrindSystem.corruption_threshold, 0.0, 1.0)
	var eff_factor = 1.0 - clampf((efficiency - 5.0) / 5.0, 0.0, 0.5)

	return clampf(corr_factor * eff_factor * 100.0, 0.0, 100.0)


func _update_metric(key: String, value: float) -> void:
	"""Update a single metric display with value, trend, and color."""
	if not _metric_labels.has(key):
		return

	var refs = _metric_labels[key]
	var val_label: Label = refs["value"]
	var trend_label: Label = refs["trend"]
	var bar: ColorRect = refs["bar"]
	var bar_max_w: float = refs["bar_max_w"]
	var fmt: String = refs["format"]

	# Format value
	val_label.text = fmt % value

	# Track trend
	if not _trend_history.has(key):
		_trend_history[key] = []
	_trend_history[key].append(value)
	if _trend_history[key].size() > TREND_WINDOW:
		_trend_history[key].pop_front()

	# Compute trend
	var trend = _get_trend(key)
	var trend_color = COLOR_NEUTRAL

	match trend:
		1:  # Rising
			trend_label.text = "^"
			trend_color = COLOR_GOOD if key != "stability" or value > 50 else COLOR_WARN
		-1:  # Falling
			trend_label.text = "v"
			trend_color = COLOR_BAD if key in ["exp_per_min", "gold_per_min", "stability", "yield_pct"] else COLOR_WARN
		_:  # Stable
			trend_label.text = "-"
			trend_color = COLOR_NEUTRAL

	trend_label.add_theme_color_override("font_color", trend_color)

	# Determine value color
	var val_color = _get_metric_color(key, value)
	val_label.add_theme_color_override("font_color", val_color)

	# Update bar width (normalized 0-1 based on metric type)
	var bar_pct = _get_bar_percentage(key, value)
	bar.size.x = bar_max_w * bar_pct
	bar.color = val_color


func _get_trend(key: String) -> int:
	"""Return 1 for rising, -1 for falling, 0 for stable."""
	var history = _trend_history.get(key, [])
	if history.size() < 2:
		return 0

	var recent = history[history.size() - 1]
	var older = history[0]
	var delta = recent - older

	# Use a threshold to avoid noise
	var threshold = maxf(absf(older) * 0.05, 0.01)

	if delta > threshold:
		return 1
	elif delta < -threshold:
		return -1
	return 0


func _get_metric_color(key: String, value: float) -> Color:
	"""Get color for a metric value based on its health."""
	match key:
		"exp_per_min", "jp_per_min", "gold_per_min":
			if value <= 0:
				return COLOR_BAD
			return COLOR_GOOD
		"encounters_per_min":
			if value <= 0:
				return COLOR_BAD
			return COLOR_GOOD
		"stability":
			if value >= 70:
				return COLOR_GOOD
			elif value >= 40:
				return COLOR_WARN
			return COLOR_BAD
		"yield_pct":
			if value >= 80:
				return COLOR_GOOD
			elif value >= 55:
				return COLOR_WARN
			return COLOR_BAD
	return COLOR_NEUTRAL


func _get_bar_percentage(key: String, value: float) -> float:
	"""Normalize a metric value to 0.0-1.0 for the bar display."""
	match key:
		"exp_per_min":
			return clampf(value / 500.0, 0.0, 1.0)  # 500 EXP/min = full bar
		"jp_per_min":
			return clampf(value / 200.0, 0.0, 1.0)
		"gold_per_min":
			return clampf(value / 300.0, 0.0, 1.0)
		"encounters_per_min":
			return clampf(value / 10.0, 0.0, 1.0)
		"stability":
			return clampf(value / 100.0, 0.0, 1.0)
		"yield_pct":
			return clampf(value / 100.0, 0.0, 1.0)
	return 0.0


func _update_csi_strip(region_id: String, stats: Dictionary) -> void:
	"""Update CSI bar, yield label, affinity, corruption, adaptation, crack."""
	var csi = AutogrindSystem.get_csi(region_id)
	var yield_mult = AutogrindSystem.get_yield_multiplier(region_id)
	var aa = AutogrindSystem.get_automation_affinity()

	# CSI bar fill
	if _csi_bar_fill:
		_csi_bar_fill.size.x = 140.0 * _tf() * clampf(csi, 0.0, 1.0)
		# Color gradient: green at low CSI, yellow mid, red high
		if csi < 0.33:
			_csi_bar_fill.color = CSI_COLOR_LOW.lerp(CSI_COLOR_MID, csi / 0.33)
		elif csi < 0.66:
			_csi_bar_fill.color = CSI_COLOR_MID.lerp(CSI_COLOR_HIGH, (csi - 0.33) / 0.33)
		else:
			_csi_bar_fill.color = CSI_COLOR_HIGH

	# CSI numeric
	if _csi_label:
		_csi_label.text = "%.3f" % csi

	# Yield
	if _yield_label:
		_yield_label.text = "%.0f%%" % (yield_mult * 100.0)
		if yield_mult >= 0.8:
			_yield_label.add_theme_color_override("font_color", COLOR_GOOD)
		elif yield_mult >= 0.55:
			_yield_label.add_theme_color_override("font_color", COLOR_WARN)
		else:
			_yield_label.add_theme_color_override("font_color", COLOR_BAD)

	# Automation Affinity
	if _aa_label:
		_aa_label.text = "%.3f" % aa
		if aa < 0.3:
			_aa_label.add_theme_color_override("font_color", COLOR_NEUTRAL)
		elif aa < 0.7:
			_aa_label.add_theme_color_override("font_color", COLOR_WARN)
		else:
			_aa_label.add_theme_color_override("font_color", Color(0.7, 0.3, 0.9))  # Purple for high AA

	# Corruption
	var corruption = stats.get("corruption", AutogrindSystem.meta_corruption_level)
	var corr_node = _csi_panel.get_node_or_null("CorruptionVal") if _csi_panel else null
	if corr_node:
		corr_node.text = "%.2f" % corruption
		if corruption < 1.5:
			corr_node.add_theme_color_override("font_color", COLOR_GOOD)
		elif corruption < 3.0:
			corr_node.add_theme_color_override("font_color", COLOR_WARN)
		else:
			corr_node.add_theme_color_override("font_color", COLOR_BAD)

	# Adaptation
	var adaptation = stats.get("adaptation", AutogrindSystem.monster_adaptation_level)
	var adapt_node = _csi_panel.get_node_or_null("AdaptationVal") if _csi_panel else null
	if adapt_node:
		adapt_node.text = "%.2f" % adaptation
		if adaptation < 1.0:
			adapt_node.add_theme_color_override("font_color", COLOR_NEUTRAL)
		elif adaptation < 3.0:
			adapt_node.add_theme_color_override("font_color", COLOR_WARN)
		else:
			adapt_node.add_theme_color_override("font_color", COLOR_BAD)

	# Region crack level
	var crack = stats.get("region_crack", AutogrindSystem.region_crack_levels.get(region_id, 0))
	var crack_node = _csi_panel.get_node_or_null("CrackVal") if _csi_panel else null
	if crack_node:
		crack_node.text = "Lv.%d" % crack
		if crack == 0:
			crack_node.add_theme_color_override("font_color", COLOR_NEUTRAL)
		elif crack <= 2:
			crack_node.add_theme_color_override("font_color", COLOR_WARN)
		else:
			crack_node.add_theme_color_override("font_color", COLOR_BAD)


func add_highlight(text: String, severity: String = "info") -> void:
	"""Add an event to the highlight window.
	severity: 'info', 'warning', 'danger', 'success'"""
	if not is_inside_tree() or not _highlight_container:
		return

	var color = SEVERITY_COLORS.get(severity, SEVERITY_COLORS["info"])
	var timestamp = Time.get_time_string_from_system().substr(0, 8)  # HH:MM:SS

	# Add entry
	var entry = Label.new()
	entry.text = "[%s] %s" % [timestamp, text]
	entry.add_theme_font_size_override("font_size", TextScale.scaled(14))
	entry.add_theme_color_override("font_color", color)
	entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_highlight_container.add_child(entry)

	_highlights.append({"text": text, "severity": severity, "node": entry})

	# Prune old entries
	while _highlights.size() > MAX_HIGHLIGHTS:
		var old = _highlights.pop_front()
		if old["node"] and is_instance_valid(old["node"]):
			old["node"].queue_free()

	# Auto-scroll to bottom
	call_deferred("_scroll_highlights_to_bottom")


func _scroll_highlights_to_bottom() -> void:
	if _highlight_scroll and is_instance_valid(_highlight_scroll):
		_highlight_scroll.scroll_vertical = _highlight_scroll.get_v_scroll_bar().max_value


func update_rule_triggers(triggers: Dictionary) -> void:
	"""Update the rule monitor with trigger frequency data.
	triggers: {rule_description: trigger_count, ...}"""
	_rule_triggers = triggers.duplicate()
	_rebuild_rule_display()


func _rebuild_rule_display() -> void:
	"""Rebuild the rule trigger visualization."""
	if not _rule_container:
		return

	for child in _rule_container.get_children():
		child.queue_free()

	if _rule_triggers.is_empty():
		var empty_lbl = Label.new()
		empty_lbl.text = "No rules triggered yet"
		empty_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
		empty_lbl.add_theme_color_override("font_color", DISABLED_COLOR)
		_rule_container.add_child(empty_lbl)
		return

	# Sort by frequency descending
	var sorted_rules: Array = []
	for rule_desc in _rule_triggers:
		sorted_rules.append({"desc": rule_desc, "count": _rule_triggers[rule_desc]})
	sorted_rules.sort_custom(func(a, b): return a["count"] > b["count"])

	# Find max for bar scaling
	var max_count = 1
	for r in sorted_rules:
		if r["count"] > max_count:
			max_count = r["count"]

	# Determine available width for bars
	var bar_area_w = 0.0
	if _rule_panel:
		bar_area_w = _rule_panel.size.x - 24

	for r in sorted_rules:
		var row = _create_rule_trigger_row(r["desc"], r["count"], max_count, bar_area_w, _text_w("x%d" % max_count, 14))
		_rule_container.add_child(row)
		## ⛔ ONLY NOW. A width given while the row was still off the tree was replaced by the text's full
		## width as the row entered it (measured: 638 px for a 282 px slot), so the ellipsis never fired and
		## a long rule drew through its own count ("...wait for the party" over "x2"), at every Text Size.
		row.get_node("Desc").size = Vector2(bar_area_w * 0.55, _line_h(14))


func _create_rule_trigger_row(desc: String, count: int, max_count: int,
		bar_area_w: float, count_w: float = 0.0) -> Control:
	"""Create a single rule trigger row with label, count, and frequency bar."""
	## The row is the face's line plus the bar under it; it was a typed 22 px, two short of the pixel face's line.
	var lh: float = _line_h(14)
	var row_h: float = maxf(22.0, lh + 8.0)
	var row = Control.new()
	row.custom_minimum_size = Vector2(bar_area_w, row_h)
	row.size = Vector2(bar_area_w, row_h)

	# Rule description
	var lbl = Label.new()
	lbl.text = desc
	lbl.position = Vector2(0, 0)
	lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	lbl.add_theme_color_override("font_color", TEXT_COLOR)
	lbl.name = "Desc"
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.clip_text = true
	row.add_child(lbl)
	## Its width is assigned by _rebuild_rule_display once the ROW is in the tree; see there.

	# Count label
	var count_lbl = Label.new()
	count_lbl.text = "x%d" % count
	count_lbl.position = Vector2(bar_area_w * 0.56, 0)
	count_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	count_lbl.add_theme_color_override("font_color", LABEL_COLOR)
	row.add_child(count_lbl)

	# Frequency bar background: past the WIDEST count (the largest has the most digits), so every row's bar starts in one column
	var bar_x = maxf(bar_area_w * 0.65, count_lbl.position.x + maxf(count_w, _text_w(count_lbl.text, 14)) + 6.0)
	var bar_w = maxf(0.0, bar_area_w * 0.99 - bar_x)

	var bar_bg = ColorRect.new()
	bar_bg.color = Color(0.08, 0.08, 0.12)
	bar_bg.position = Vector2(bar_x, lh + 1.0)
	bar_bg.size = Vector2(bar_w, 6)
	row.add_child(bar_bg)

	# Frequency bar fill
	var fill_pct = float(count) / float(max_count) if max_count > 0 else 0.0
	var bar_fill = ColorRect.new()
	bar_fill.color = Color(0.3, 0.6, 0.9) if fill_pct < 0.7 else Color(0.9, 0.6, 0.2)
	bar_fill.position = Vector2(bar_x, lh + 1.0)
	bar_fill.size = Vector2(bar_w * fill_pct, 6)
	row.add_child(bar_fill)

	return row


## ═══════════════════════════════════════════════════════════════════════
## INPUT HANDLING
## ═══════════════════════════════════════════════════════════════════════

func _input(event: InputEvent) -> void:
	## is_visible_in_tree, NOT `visible`: this screen is a CHILD of AutogrindUI, which sets its own
	## `visible = false` for the whole grind -- so our own flag stays true while nothing is on screen
	## and this handler kept emitting pause/exit/tier_cycle from a screen the player cannot see.
	if not is_visible_in_tree():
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

func _add_border(parent: Control, panel_size: Vector2) -> void:
	"""Add Win98-style pixel border matching RetroPanel aesthetic."""
	# Top (bright)
	var top = ColorRect.new()
	top.color = BORDER_LIGHT
	top.size = Vector2(panel_size.x, 2)
	parent.add_child(top)

	# Left (bright)
	var left = ColorRect.new()
	left.color = BORDER_LIGHT
	left.size = Vector2(2, panel_size.y)
	parent.add_child(left)

	# Bottom (shadow)
	var bottom = ColorRect.new()
	bottom.color = BORDER_SHADOW
	bottom.position = Vector2(0, panel_size.y - 2)
	bottom.size = Vector2(panel_size.x, 2)
	parent.add_child(bottom)

	# Right (shadow)
	var right = ColorRect.new()
	right.color = BORDER_SHADOW
	right.position = Vector2(panel_size.x - 2, 0)
	right.size = Vector2(2, panel_size.y)
	parent.add_child(right)
