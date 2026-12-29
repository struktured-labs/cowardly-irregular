extends Control

## RuleComposerOverlay — modal for the Rule Composer flow.
##
## Life cycle: open(domain, character_id, current_rules) -> prompt field ->
## Compose -> thinking indicator -> preview -> Confirm (installed) OR Cancel
## (cancelled) OR Regenerate (loops back to Compose).
##
## Headless-safe: every UI node reference is resolved via get_node_or_null()
## and guarded before use, so RuleComposerOverlay.new() (no .tscn children)
## never crashes -- only the .tscn-instantiated overlay has a live UI.

signal installed(profile_index: int)
signal cancelled

const RC_DOMAIN_AUTOBATTLE := "autobattle"
const RC_DOMAIN_AUTOGRIND  := "autogrind"

## Every text node a player reads here. All themed, so without an override the whole overlay ignored Text Size.
const TEXT_NODE_PATHS: Array = [
	"Panel/VBox/Title",
	"Panel/VBox/PromptField",
	"Panel/VBox/StatusLabel",
	"Panel/VBox/ButtonsHBox/ComposeButton",
	"Panel/VBox/ButtonsHBox/RegenButton",
	"Panel/VBox/ButtonsHBox/ConfirmButton",
	"Panel/VBox/ButtonsHBox/CancelButton",
	"Panel/VBox/ReplaceToggle",
	"Panel/VBox/PreviewPanel/PreviewLabel",
]

## About two lines of preview. The rest of its height is the room the fixed rows leave it.
const PREVIEW_FLOOR_PX := 72
## The shipped frame, kept exactly at 100%. Above it the modal takes more of the screen, because the
## rows it must show grow while the frame does not -- measured, the preview was squeezed 345 -> 235
## while the composition it holds went 7 lines -> 11.
const PANEL_MARGIN_SHIPPED := 0.15
const PANEL_MARGIN_WIDEST := 0.02

var _domain: String = ""
var _character_id: String = ""
## True while a composition waits on Confirm; it decides which button owns the accept key.
var _previewing: bool = false
var _current_rules: Array = []
var _last_composition: Dictionary = {}
var _busy: bool = false
## Shared with LLMService for the compose in flight; Cancel and leaving the tree set it, so a dismissed composer stops holding the one-at-a-time queue.
var _compose_token: Dictionary = {}

var _prompt_field: LineEdit = null
var _status_label: Label = null
var _preview_panel: Panel = null
var _compose_button: Button = null
var _regen_button: Button = null
var _confirm_button: Button = null
var _cancel_button: Button = null
var _replace_toggle: CheckBox = null
## path -> the font size that node drew at before any override, so 100% is provably the shipped look.
var _base_px: Dictionary = {}
## How far the preview is scrolled down, in px; the right stick and PageUp/PageDown move it, the Bestiary's way (main 25805).
var _preview_scroll: float = 0.0
var _stick_y: float = 0.0
var _status_base: String = ""
var _scroll_hint_on: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_prompt_field = get_node_or_null("Panel/VBox/PromptField") as LineEdit
	if _prompt_field != null:
		_prompt_field.focus_entered.connect(_refresh_captions)
		_prompt_field.focus_exited.connect(_refresh_captions)
	_status_label = get_node_or_null("Panel/VBox/StatusLabel") as Label
	if _status_label != null:
		# Unwrapped, the no-LLM notice (every web player) set the panel's minimum width and pushed it off the screen.
		_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_preview_panel = get_node_or_null("Panel/VBox/PreviewPanel") as Panel
	_compose_button = get_node_or_null("Panel/VBox/ButtonsHBox/ComposeButton") as Button
	_regen_button = get_node_or_null("Panel/VBox/ButtonsHBox/RegenButton") as Button
	_confirm_button = get_node_or_null("Panel/VBox/ButtonsHBox/ConfirmButton") as Button
	_cancel_button = get_node_or_null("Panel/VBox/ButtonsHBox/CancelButton") as Button
	_replace_toggle = get_node_or_null("Panel/VBox/ReplaceToggle") as CheckBox
	if _compose_button != null:
		_compose_button.pressed.connect(_on_compose_pressed)
	if _regen_button != null:
		_regen_button.pressed.connect(_on_regen_pressed)
	if _confirm_button != null:
		_confirm_button.pressed.connect(_on_confirm_pressed)
	if _cancel_button != null:
		_cancel_button.pressed.connect(_on_cancel_pressed)
	var ipm = get_node_or_null("/root/InputProfileManager")
	if ipm != null:
		if ipm.has_signal("input_device_changed"):
			ipm.input_device_changed.connect(_on_input_device_changed)
		if ipm.has_signal("bindings_changed"):
			ipm.bindings_changed.connect(_refresh_captions)
	_refresh_captions()
	_apply_text_scale()
	hide()


## A bound method, not a lambda: the autoload outlives this overlay, and only a method connection drops itself when the overlay is freed.
func _on_input_device_changed(_connected = null) -> void:
	_refresh_captions()


## Each button names the player's own key or pad button. The scene's "(A)"/"(B)" were Nintendo letters: inverted on Xbox, no key at all on a keyboard.
func _refresh_captions(device_name: String = "") -> void:
	var accept := _hint("ui_accept", device_name)
	## One key, one button: Confirm owns accept while a preview is up, Compose otherwise.
	if _compose_button != null:
		_compose_button.text = _caption("Compose", "" if _previewing else accept)
	if _regen_button != null:
		_regen_button.text = _caption("Regenerate", "" if KeyLabel.remote_only() else _hint("battle_advance", device_name))
	if _confirm_button != null:
		_confirm_button.text = _caption("Confirm", accept if _previewing else "")
	if _cancel_button != null:
		## While the field is selected Back's letter types a letter; Escape is what leaves.
		var typing: bool = device_name == "" and RealPads.none() and _prompt_field != null and _prompt_field.has_focus()
		_cancel_button.text = _caption("Cancel", KeyLabel.escape_name() if typing else _hint("ui_cancel", device_name))
	_refresh_scroll_hint(device_name)


func _hint(action: String, device_name: String) -> String:
	var ipm = get_node_or_null("/root/InputProfileManager")
	if ipm == null or not ipm.has_method("hint_for_action"):
		return ""
	return str(ipm.hint_for_action(action, device_name))


static func _caption(word: String, hint: String) -> String:
	return word if hint == "" else "%s (%s)" % [word, hint]


## The Text Size multiplier itself, derived from the one helper every other menu scales through.
func _text_scale() -> float:
	return float(TextScale.scaled(100)) / 100.0


## Each node's base is read from the theme BEFORE its first override, so 100% draws exactly what
## shipped and a repeat call cannot compound. Re-derived per call: PreviewLabel is built on demand.
func _apply_text_scale() -> void:
	for path in TEXT_NODE_PATHS:
		var n := get_node_or_null(path) as Control
		if n == null:
			continue
		if not _base_px.has(path):
			_base_px[path] = n.get_theme_font_size("font_size")
		n.add_theme_font_size_override("font_size", TextScale.scaled(int(_base_px[path])))
	_apply_preview_room()


## The preview was pinned at 200px: at 200% text a composition that wraps to 11 lines needs ~495 and
## drew the overflow across the button row. It takes the room the fixed rows leave instead, the frame
## grows to leave it some, and clip_contents contains anything longer still.
func _apply_preview_room() -> void:
	var panel := get_node_or_null("Panel") as Control
	if panel != null:
		var m: float = lerpf(PANEL_MARGIN_SHIPPED, PANEL_MARGIN_WIDEST, clampf(_text_scale() - 1.0, 0.0, 1.0))
		panel.anchor_left = m
		panel.anchor_top = m
		panel.anchor_right = 1.0 - m
		panel.anchor_bottom = 1.0 - m
	if _preview_panel == null:
		return
	# Clipping is what makes "never over the buttons" structural rather than arithmetic.
	_preview_panel.clip_contents = true
	_preview_panel.custom_minimum_size = Vector2(0, float(TextScale.scaled(PREVIEW_FLOOR_PX)))
	_preview_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Typing "r"/"x" into the prompt must not trigger Regenerate/Cancel.
	if _prompt_field != null and _prompt_field.has_focus():
		# Back's letter key is typing; Escape (a remote's Back) and a pad's button are not, and they did nothing here.
		if event.is_action_pressed("ui_cancel") and not event.is_echo() and not (event is InputEventKey and event.keycode != KEY_ESCAPE):
			cancel()
			get_viewport().set_input_as_handled()
		return
	if _remote_scrolls(event):
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		cancel()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("battle_advance") and not event.is_echo():
		_on_regen_pressed()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion and (event as InputEventJoypadMotion).axis == JOY_AXIS_RIGHT_Y:
		var v: float = (event as InputEventJoypadMotion).axis_value
		_stick_y = 0.0 if absf(v) < 0.5 else v
		get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		# Only MenuPaging's key branch: the shoulders keep their jobs here (R is Regenerate).
		var page: int = MenuPaging.page_delta(event)
		if page != 0 and _scroll_preview_by(float(page) * _preview_page()):
			get_viewport().set_input_as_handled()


## Up and Down read a long composition with only a remote; at either end they move between the buttons as before.
func _remote_scrolls(event: InputEvent) -> bool:
	if KeyLabel.remote_pressed(event, KEY_DOWN) and _preview_scroll < _preview_overflow():
		return _scroll_preview_by(_preview_page())
	if KeyLabel.remote_pressed(event, KEY_UP) and _preview_scroll > 0.0:
		return _scroll_preview_by(-_preview_page())
	return false


func _process(delta: float) -> void:
	if visible and absf(_stick_y) >= 0.5:
		_scroll_preview_by(_stick_y * 360.0 * delta)


func _preview_label() -> Label:
	return _preview_panel.get_node_or_null("PreviewLabel") as Label if _preview_panel != null else null


## How far the composition runs past its box; 0 when it fits.
func _preview_overflow() -> float:
	var label := _preview_label()
	if label == null or not _preview_panel.visible or _preview_panel.size.y <= 0.0:
		return 0.0
	return maxf(0.0, label.get_minimum_size().y - _preview_panel.size.y)


## A page keeps one line of context.
func _preview_page() -> float:
	var label := _preview_label()
	if label == null:
		return 0.0
	return maxf(_preview_panel.size.y - float(label.get_line_height()), float(label.get_line_height()))


## Clamped to the composition, like the Bestiary's detail pane; false when there is nothing to scroll.
func _scroll_preview_by(dy: float) -> bool:
	var over: float = _preview_overflow()
	if over <= 0.0:
		return false
	_preview_scroll = clampf(_preview_scroll + dy, 0.0, over)
	_preview_label().position.y = -_preview_scroll
	return true


## The pad's word for the stick is the same on every family; the keys come from the engine, never typed.
func _scroll_hint_text() -> String:
	if not RealPads.none():
		return "R-Stick"
	if KeyLabel.remote_only():
		return "↑/↓"
	return "%s/%s" % [OS.get_keycode_string(KEY_PAGEUP), OS.get_keycode_string(KEY_PAGEDOWN)]


## The scroll hint names the player's own binding and shows while the settled box overflows; a mid-layout size must not latch it.
func _refresh_scroll_hint(_device_name: String = "") -> void:
	if _status_label == null or _status_base == "":
		return
	_scroll_hint_on = _preview_overflow() > 0.0
	_status_label.text = _status_base + (" · %s" % _caption("Scroll", _scroll_hint_text()) if _scroll_hint_on else "")


func open(domain: String, character_id: String, current_rules: Array) -> void:
	_domain = domain
	_character_id = character_id
	_current_rules = current_rules
	_last_composition = {}
	_previewing = false
	if _prompt_field != null:
		_prompt_field.text = ""
	if _status_label != null:
		_status_label.text = ""
		_status_label.remove_theme_color_override("font_color")
	if _preview_panel != null:
		_preview_panel.visible = false
	if _confirm_button != null:
		_confirm_button.disabled = true
	if _regen_button != null:
		_regen_button.disabled = true
	if _compose_button != null:
		_compose_button.disabled = false
	_refresh_captions()
	_apply_text_scale()
	show()
	# Upfront honesty for the no-backend case (every web player): say WHY
	# Compose will fail BEFORE they type an essay — the grid stays fully manual.
	var rc = get_node_or_null("/root/RuleComposer")
	if rc == null or not rc.has_method("has_llm") or not rc.has_llm():
		if _status_label != null:
			## The REASON comes from the composer, which derives it from has_llm()'s own branches —
			## this used to name BYOK unconditionally, which is the wrong place to send a player
			## whose Dynamic Dialogue toggle is simply off. The reassurance stays here.
			## The whole notice comes from the composer, which derives it from has_llm()'s own
			## branches. It used to be a local literal naming BYOK unconditionally — the wrong
			## place to send a player whose Dynamic Dialogue toggle is simply off.
			var notice: String = "No LLM backend reachable — Compose needs one (Settings → Set Up Your AI Server, or local Ollama). The rule grid and presets work fine without it."
			if rc != null and rc.has_method("llm_unavailable_reason"):
				notice = str(rc.llm_unavailable_reason())
			_status_label.text = notice
			_status_label.add_theme_color_override("font_color", Color(0.95, 0.80, 0.40))
	if _prompt_field != null:
		_prompt_field.grab_focus()
	elif _compose_button != null:
		_compose_button.grab_focus()


func get_domain() -> String:
	return _domain


func get_character_id() -> String:
	return _character_id


func cancel() -> void:
	_compose_token["cancelled"] = true
	hide()
	cancelled.emit()


func _exit_tree() -> void:
	_compose_token["cancelled"] = true


func compose(prompt_text: String) -> void:
	if _busy:
		return
	var rc = get_node_or_null("/root/RuleComposer")
	if rc == null:
		_show_error(["RuleComposer autoload missing"])
		return
	_busy = true
	_set_thinking(true)
	var token: Dictionary = {"cancelled": false}
	_compose_token = token
	var result: Dictionary = await rc.compose_async(_domain, prompt_text, _character_id, _current_rules, token)
	_busy = false
	_set_thinking(false)
	if bool(token.get("cancelled", false)):
		return
	_last_composition = result
	var errors = result.get("errors", [])
	if not errors is Array:
		errors = []
	if errors.size() > 0:
		_show_error(errors)
		return
	var composed_rules = result.get("rules", [])
	if not composed_rules is Array:
		composed_rules = []
	if composed_rules.size() == 0:
		_show_error(["No rules were composed."])
		return
	_show_preview(result)


func confirm(replace_current: bool) -> void:
	if _busy or _last_composition.is_empty():
		return
	var raw_rules = _last_composition.get("rules", [])
	var comp_rules: Array = raw_rules if raw_rules is Array else []
	if comp_rules.is_empty():
		return
	var idx: int = -1
	if _domain == RC_DOMAIN_AUTOBATTLE:
		var autobattle = get_node_or_null("/root/AutobattleSystem")
		if autobattle == null:
			_show_error(["AutobattleSystem missing"])
			return
		if replace_current:
			autobattle.set_character_script(_character_id, {
				"character_id": _character_id,
				"name": str(_last_composition.get("name", "Composed")),
				"description": str(_last_composition.get("description", "")),
				"rules": comp_rules
			})
		else:
			idx = autobattle.install_composition_as_new_profile(_character_id, _last_composition)
			if idx < 0:
				_show_error(["Profile limit reached (8 max). Delete a profile or check 'Replace current profile'."])
				return
	else:
		var autogrind = get_node_or_null("/root/AutogrindSystem")
		if autogrind == null:
			_show_error(["AutogrindSystem missing"])
			return
		if replace_current:
			# set_autogrind_rules returns false on validation reject — show the error and skip installed.emit so the user isn't lied to about success.
			if not autogrind.set_autogrind_rules(comp_rules):
				_show_error(["Rule Composer produced invalid rules — kept your existing set. Check console for details."])
				return
		else:
			idx = _install_autogrind_new_profile(autogrind, comp_rules)
			if idx < 0:
				_show_error(["Install failed — either the profile limit was reached (8 max) or the composed rules failed validation. Try 'Replace current profile' or delete a profile."])
				return
	hide()
	installed.emit(idx)


# install_as_new_profile(template_id: String, ...) is a static catalog lookup, not autoload-hosted -- replicate its create/switch/write/restore recipe instead.
func _install_autogrind_new_profile(autogrind, comp_rules: Array) -> int:
	if not autogrind.has_method("create_new_autogrind_profile"):
		return -1
	var comp_name: String = str(_last_composition.get("name", ""))
	if comp_name.is_empty():
		comp_name = "Composed"
	var new_idx: int = autogrind.create_new_autogrind_profile(comp_name)
	if new_idx < 0:
		return -1
	var previous_active: int = 0
	if autogrind.has_method("get_active_autogrind_profile_index"):
		previous_active = autogrind.get_active_autogrind_profile_index()
	if autogrind.has_method("set_active_autogrind_profile"):
		autogrind.set_active_autogrind_profile(new_idx)
	# If validation rejects, restore active + delete the phantom empty profile before returning failure.
	var applied: bool = autogrind.set_autogrind_rules(comp_rules)
	if autogrind.has_method("set_active_autogrind_profile"):
		autogrind.set_active_autogrind_profile(previous_active)
	if not applied:
		if autogrind.has_method("delete_autogrind_profile"):
			autogrind.delete_autogrind_profile(new_idx)
		return -1
	return new_idx


func _on_compose_pressed() -> void:
	var prompt_text: String = _prompt_field.text if _prompt_field != null else ""
	compose(prompt_text)


func _on_regen_pressed() -> void:
	_on_compose_pressed()


func _on_confirm_pressed() -> void:
	var replace: bool = _replace_toggle.button_pressed if _replace_toggle != null else false
	confirm(replace)


func _on_cancel_pressed() -> void:
	cancel()


func _set_thinking(active: bool) -> void:
	if _status_label != null:
		_status_label.remove_theme_color_override("font_color")  # or it keeps the last failure's red
		_status_label.text = "Thinking... this can take up to half a minute. You can cancel." if active else ""
	if _compose_button != null:
		_compose_button.disabled = active
	if _regen_button != null:
		_regen_button.disabled = active
	if _confirm_button != null and active:
		_confirm_button.disabled = true


func _show_preview(result: Dictionary) -> void:
	var preview_rules = result.get("rules", [])
	var rule_count: int = preview_rules.size() if preview_rules is Array else 0
	if _status_label != null:
		_status_label.remove_theme_color_override("font_color")
		_status_label.text = "Composed %d rule(s). Confirm to install, or Regenerate." % rule_count
		_status_base = _status_label.text
	if _preview_panel != null:
		_preview_panel.visible = true
		_populate_preview(result)
	## Regenerate already re-runs the prompt; a second "do it again" one step from Confirm is a misfire.
	_previewing = true
	if _compose_button != null:
		_compose_button.disabled = true
	_refresh_captions()
	if _confirm_button != null:
		_confirm_button.disabled = false
		_confirm_button.grab_focus()
	if _regen_button != null:
		_regen_button.disabled = false


func _populate_preview(result: Dictionary) -> void:
	if _preview_panel == null:
		return
	var label: Label = _preview_panel.get_node_or_null("PreviewLabel") as Label
	if label == null:
		label = Label.new()
		label.name = "PreviewLabel"
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		# Sentences read on the BODY tier, which scales smoothly (main 25814); the scroll below is the fallback.
		UiFont.as_body(label)
		_preview_panel.add_child(label)
		_apply_text_scale()
	var preview_rules = result.get("rules", [])
	var rule_count: int = preview_rules.size() if preview_rules is Array else 0
	var desc: String = str(result.get("description", ""))
	var lines: PackedStringArray = PackedStringArray()
	if not desc.is_empty():
		lines.append(desc)
	## The description is the model's prose; the rules are what gets installed, so the player reads those.
	var autobattle: Node = get_node_or_null("/root/AutobattleSystem")
	var autogrind: Node = get_node_or_null("/root/AutogrindSystem")
	if _domain == RC_DOMAIN_AUTOBATTLE and rule_count > 0 and autobattle != null:
		lines.append(autobattle.describe_rules_for_player(preview_rules))
	elif _domain == RC_DOMAIN_AUTOGRIND and rule_count > 0 and autogrind != null:
		for i in range(preview_rules.size()):
			if preview_rules[i] is Dictionary:
				lines.append("%d. %s" % [i + 1, autogrind.describe_rule(preview_rules[i] as Dictionary)])
	else:
		lines.append("%d rule(s) composed." % rule_count)
	# The composer silently edits rules that would fizzle — adding the MP guard the
	# validator requires. Installing a ruleset that differs from what was asked for
	# without saying so is the silent-change half of this project's silent-failure
	# rule, so the preview names every edit before the player confirms.
	var notes = result.get("notes", [])
	if notes is Array and (notes as Array).size() > 0:
		lines.append("")
		lines.append("Adjusted so your rules actually run:")
		for n in (notes as Array):
			lines.append("  - %s" % str(n))
	label.text = "\n".join(lines)
	_preview_scroll = 0.0
	label.position.y = 0.0
	_scroll_hint_on = false
	if not _preview_panel.resized.is_connected(_refresh_scroll_hint):
		_preview_panel.resized.connect(_refresh_scroll_hint)
	_refresh_scroll_hint.call_deferred()


func _show_error(errors: Array) -> void:
	if _status_label != null:
		var msg_parts: Array = []
		for e in errors:
			msg_parts.append(str(e))
		_status_label.text = "Error: %s" % ", ".join(msg_parts)
		_status_label.add_theme_color_override("font_color", Color.ORANGE_RED)
	if _confirm_button != null:
		_confirm_button.disabled = true
	## A failed compose leaves nothing to confirm, so the stale preview goes and Compose takes accept back.
	_previewing = false
	if _preview_panel != null:
		_preview_panel.visible = false
	if _compose_button != null:
		_compose_button.disabled = false
	_refresh_captions()
