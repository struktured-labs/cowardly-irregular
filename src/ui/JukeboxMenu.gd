extends Control
class_name JukeboxMenu

## Jukebox - Debug-mode music player submenu for SettingsMenu.
## Follows RetroPanel border style and SettingsMenu patterns.

signal closed()

const MUSIC_MANIFEST := "res://data/music_manifest.json"

# Tick 199: TRACKS now loads from music_manifest.json. Pre-fix the const had 29 stale entries — many ids ("battle", "boss", "overworld", "cave", "battle_urban", "battle_void") didn't match the live 150-entry manifest, so half the jukebox played nothing or fell to procedural fallback.
var TRACKS: Array = []  # [[id, display_name], ...] populated by _load_manifest_tracks() in _ready

## How many rows to show at once in the scroll window
const VISIBLE_ROWS = 14
const ROW_HEIGHT = 32
## The title's authored size at 100%; the subtitle seat measures the title's growth from this.
const TITLE_BASE_PX := 18
## Reserved under the list for the "Now Playing" line and the footer, at 100%.
const BOTTOM_RESERVE := 56.0

## Style (matches SettingsMenu / ControlsMenu)
const BG_COLOR = Color(0.05, 0.05, 0.1, 0.95)
const PANEL_COLOR = Color(0.1, 0.1, 0.15)
const BORDER_LIGHT = RetroPanel.BORDER_LIGHT
const BORDER_SHADOW = RetroPanel.BORDER_SHADOW
const SELECTED_COLOR = Color(0.2, 0.3, 0.5)
const TEXT_COLOR = Color(1.0, 1.0, 1.0)
const DISABLED_COLOR = Color(0.4, 0.4, 0.4)
const PLAYING_COLOR = Color(0.3, 1.0, 0.4)
# Tick 201: per-category tints — vertical color bands in the sorted list show category boundaries at a glance. PLAYING_COLOR still overrides for the active track.
const CAT_BATTLE_COLOR := Color(0.95, 0.55, 0.55)   # muted red — combat
const CAT_BOSS_COLOR := Color(0.95, 0.80, 0.40)     # gold — boss
const CAT_OVERWORLD_COLOR := Color(0.50, 0.85, 0.95) # cyan — open world
const CAT_VILLAGE_COLOR := Color(0.65, 0.80, 1.00)  # pastel blue — settlement
const CAT_DUNGEON_COLOR := Color(0.80, 0.65, 1.00)  # purple — interior dungeon
const CAT_DANGER_COLOR := Color(0.95, 0.65, 0.30)   # orange — alert

## UI State
## Where the cursor was when the jukebox last closed, so browsing 165 rows does not restart at
## the top every time. Static = session-scoped on purpose: it dies with the process, like the
## resume state it sits beside, and nothing about a music cursor belongs in the save.
static var _last_selected: int = 0
var selected_index: int = 0
var scroll_offset: int = 0  # First visible row index
var _currently_playing: String = ""
var _generating: bool = false
var _last_play_time: float = -999.0
const PLAY_DEBOUNCE_SEC = 0.3
## What was playing when the jukebox opened, so _close_menu can put it back.
## Bug fix (2026-04-30): pre-fix, _close_menu unconditionally called
## stop_music(), leaving the overworld silent until the next area transition.
## That fix snapshotted `_current_music` — which play_area_music CLEARS, so in
## every map it read "" and the close fell through to the fade-to-silence arm
## instead. The bug it named survived it everywhere but the title screen.
## SoundManager.capture_music_state() records the AREA too.
var _resume_state: Dictionary = {}

## Node references
var _panel: Control
var _row_highlights: Array = []
var _row_labels: Array = []
var _now_playing_label: Label


func _ready() -> void:
	# Tick 199: load tracks from manifest before _build_ui so the list reflects live music.
	TRACKS = _load_manifest_tracks()
	## Clamped, not trusted: the manifest can shrink between two opens in one session.
	selected_index = clampi(_last_selected, 0, max(0, TRACKS.size() - 1))
	_clamp_scroll()
	# Snapshot the currently-playing music so _close_menu can restore it
	# instead of leaving silence behind.
	if SoundManager and SoundManager.has_method("capture_music_state"):
		_resume_state = SoundManager.capture_music_state()
	_build_ui()


# Tick 199: load + sort tracks from music_manifest.json. Loud-fail on missing/malformed file so a broken manifest doesn't silently render an empty jukebox.
static func _load_manifest_tracks() -> Array:
	if not FileAccess.file_exists(MUSIC_MANIFEST):
		push_warning("[JukeboxMenu] music_manifest.json not found — jukebox empty")
		return []
	var f := FileAccess.open(MUSIC_MANIFEST, FileAccess.READ)
	if not f:
		push_warning("[JukeboxMenu] music_manifest.json open failed (error %d)" % FileAccess.get_open_error())
		return []
	var raw := f.get_as_text()
	f.close()
	var json := JSON.new()
	if json.parse(raw) != OK:
		push_warning("[JukeboxMenu] music_manifest.json parse error: %s" % json.get_error_message())
		return []
	if not (json.data is Dictionary) or not json.data.has("tracks"):
		push_warning("[JukeboxMenu] music_manifest.json missing 'tracks' root key")
		return []
	var tracks_map = json.data["tracks"]
	if not (tracks_map is Dictionary):
		push_warning("[JukeboxMenu] music_manifest.json 'tracks' is not a Dictionary")
		return []
	var ids: Array = tracks_map.keys()
	ids.sort()
	var out: Array = []
	for id in ids:
		var entry = tracks_map.get(id, {})
		var title: String = ""
		var duration: float = 0.0
		if entry is Dictionary:
			## ⛔ ONE ROW PER TRACK. Four keys are routing ALIASES of battle_brute under the
			## monster-family ruling, and they carry its file AND its title — so the jukebox listed
			## "Raid!" five times, five rows that play the same bed and read identically. The alias
			## is for play_music, which asks for battle_ogre; a player browsing asks for a track.
			if str(entry.get("alias_of", "")) != "":
				continue
			title = str(entry.get("title", ""))
			duration = float(entry.get("duration", 0.0))
		var display: String = title if title != "" else _titlecase(str(id))
		# Tick 200: duration helps the player skim 150 entries — append "M:SS" when authored (>0 means rendered).
		out.append([str(id), display, duration])
	return out


# Tick 201: prefix-based category lookup so the sorted list reads as vertical color bands. Unknown ids (title, victory, game_over, autogrind, ...) stay TEXT_COLOR.
## The footer named three controls and the screen binds four. 165 rows at 14 visible, so
## paging is the only fast route through the list and it was the undocumented one.
##
## The keyboard hint is written rather than derived, and that is a JUDGEMENT, not a
## correctness requirement — @cowir-controller measured the difference (msg 10697).
## hint_for_action("battle_defer") with no pad returns the Defer KEY, and that key genuinely pages:
## A TV remote has no PgUp or shoulders: its Left/Right page instead.
const REMOTE_FOOTER := "↑↓: Navigate   ←→: Page   OK: Play   Back: Stop & Back"


## page_delta's action check reads is_action_pressed, which a KEY event satisfies, so
## the Defer/Advance keys -> -1/+1 alongside KEY_PAGEUP/KEY_PAGEDOWN. Four routes, all live.
##
## PgUp/PgDn is named because it is the DISCOVERABLE one; L/R exist only because paging
## reuses the battle shoulders, and a player reading "L/R: Page" in a music menu learns
## less. Both are true, so this is not a dead-key fix — I first justified it that way and
## was wrong.
static func build_footer_text(device_name: String = "") -> String:
	if device_name == "" and KeyLabel.remote_only():
		return REMOTE_FOOTER
	var has_pad: bool = device_name != "" or not RealPads.none()
	var page: String = "PgUp/PgDn: Page"
	if has_pad:
		page = "%s/%s: Page" % [
			InputProfileManager.hint_for_action("battle_defer", device_name),
			InputProfileManager.hint_for_action("battle_advance", device_name)]
	return "↑↓/D-pad: Navigate   %s   %s: Play   %s: Stop & Back" % [
		page,
		InputProfileManager.hint_for_action("ui_accept", device_name),
		InputProfileManager.hint_for_action("ui_cancel", device_name)]


static func _category_color(track_id: String) -> Color:
	if track_id.begins_with("boss_") or track_id == "boss":
		return CAT_BOSS_COLOR
	if track_id.begins_with("battle_") or track_id == "battle":
		return CAT_BATTLE_COLOR
	if track_id.begins_with("overworld_") or track_id == "overworld":
		return CAT_OVERWORLD_COLOR
	if track_id.begins_with("village_") or track_id == "village":
		return CAT_VILLAGE_COLOR
	if track_id.begins_with("dungeon_") or track_id == "dungeon":
		return CAT_DUNGEON_COLOR
	if track_id.begins_with("danger_") or track_id == "danger":
		return CAT_DANGER_COLOR
	return TEXT_COLOR


# Tick 200: M:SS for non-zero durations; empty string when unrendered (duration 0.0 in manifest signals pending/no-audio).
static func _format_duration(sec: float) -> String:
	if sec <= 0.0:
		return ""
	var total: int = int(round(sec))
	var minutes: int = total / 60
	var seconds: int = total % 60
	return "%d:%02d" % [minutes, seconds]


# Tick 199: proper multi-word title-case (String.capitalize() only does first letter — see tick 186).
static func _titlecase(s: String) -> String:
	if s == "":
		return ""
	var parts: PackedStringArray = s.split("_")
	for i in parts.size():
		if parts[i].length() == 0:
			continue
		parts[i] = parts[i][0].to_upper() + parts[i].substr(1).to_lower()
	return " ".join(parts)


func _build_ui() -> void:
	PadCaptionRefresh.watch(self, _build_ui)  # footer names the pad (or PgUp/PgDn without one); rebuild when it comes, goes or is rebound
	for child in get_children():
		child.queue_free()
	_row_highlights.clear()
	_row_labels.clear()

	var bg = ColorRect.new()
	bg.color = BG_COLOR
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_panel = Control.new()
	_panel.position = Vector2(size.x * 0.15, size.y * 0.06)
	_panel.size = Vector2(size.x * 0.7, size.y * 0.88)
	add_child(_panel)

	var panel_bg = ColorRect.new()
	panel_bg.color = PANEL_COLOR
	panel_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_panel.add_child(panel_bg)

	RetroPanel.add_border(_panel, _panel.size, BORDER_LIGHT, BORDER_SHADOW)

	## Every y and every band below is a literal sized for the 100% font, while each label's font
	## is TextScale.scaled(...). At 150% the row text is taller than its highlight and at 200% the
	## title is drawn through the subtitle and the footer through the panel's bottom border.
	## Scaling the layout by the same factor as the font keeps them in step; floored at 1.0 so 100%
	## and below are byte-identical to before.
	var us: float = _ui_scale()

	var title = Label.new()
	title.text = "JUKEBOX"
	title.position = Vector2(16, 8)
	title.add_theme_font_size_override("font_size", TextScale.scaled(TITLE_BASE_PX))
	title.add_theme_color_override("font_color", TEXT_COLOR)
	_panel.add_child(title)

	var subtitle = Label.new()
	subtitle.text = "[DEBUG] Music track browser"
	subtitle.position = Vector2(16, _subtitle_y(title, us))
	subtitle.add_theme_font_size_override("font_size", TextScale.scaled(14))
	subtitle.add_theme_color_override("font_color", DISABLED_COLOR)
	_panel.add_child(subtitle)

	# Track list area
	var list_y: float = 52.0 * us
	for i in range(_rows_shown()):
		var highlight = ColorRect.new()
		highlight.position = Vector2(8, list_y + float(i) * _row_h())
		highlight.size = Vector2(_panel.size.x - 16, _row_h() - 2.0)
		highlight.color = Color.TRANSPARENT
		highlight.name = "Row_%d" % i
		_panel.add_child(highlight)
		_row_highlights.append(highlight)

		var lbl = Label.new()
		lbl.position = Vector2(10, 6)
		lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
		lbl.add_theme_color_override("font_color", TEXT_COLOR)
		highlight.add_child(lbl)
		_row_labels.append(lbl)

		MenuMouseHelper.make_clickable(highlight, i, _panel.size.x - 16, _row_h() - 2.0,
			_on_row_click.bind(i), _on_row_hover.bind(i))

	# Scroll hint (arrow indicators)
	var scroll_up_lbl = Label.new()
	scroll_up_lbl.name = "ScrollUp"
	scroll_up_lbl.text = ""
	scroll_up_lbl.position = Vector2(_panel.size.x - 24, list_y)
	scroll_up_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	scroll_up_lbl.add_theme_color_override("font_color", DISABLED_COLOR)
	_panel.add_child(scroll_up_lbl)

	var scroll_dn_lbl = Label.new()
	scroll_dn_lbl.name = "ScrollDown"
	scroll_dn_lbl.text = ""
	scroll_dn_lbl.position = Vector2(_panel.size.x - 24, list_y + float(_rows_shown() - 1) * _row_h())
	scroll_dn_lbl.add_theme_font_size_override("font_size", TextScale.scaled(14))
	scroll_dn_lbl.add_theme_color_override("font_color", DISABLED_COLOR)
	_panel.add_child(scroll_dn_lbl)

	# "Now Playing" status bar
	_now_playing_label = Label.new()
	_now_playing_label.position = Vector2(16, _panel.size.y - 48.0 * us)
	_now_playing_label.size = Vector2(_panel.size.x - 32, 18.0 * us)
	_now_playing_label.add_theme_font_size_override("font_size", TextScale.scaled(14))
	_now_playing_label.add_theme_color_override("font_color", PLAYING_COLOR)
	_now_playing_label.name = "NowPlaying"
	_panel.add_child(_now_playing_label)
	_refresh_now_playing()

	# Footer
	var footer = Label.new()
	footer.text = build_footer_text()
	footer.position = Vector2(16, _panel.size.y - 28.0 * us)
	footer.add_theme_font_size_override("font_size", TextScale.scaled(14))
	footer.add_theme_color_override("font_color", DISABLED_COLOR)
	_panel.add_child(footer)

	MenuMouseHelper.add_right_click_cancel(bg, _close_menu)

	_refresh_list()
	_update_selection()


func _refresh_list() -> void:
	var total = TRACKS.size()
	for i in range(_rows_shown()):
		var track_idx = scroll_offset + i
		if track_idx < total:
			# Tick 200: append M:SS duration so the player can spot long vs short loops at a glance.
			var display: String = TRACKS[track_idx][1]
			var dur_str: String = _format_duration(TRACKS[track_idx][2] if TRACKS[track_idx].size() > 2 else 0.0)
			_row_labels[i].text = ("%s   ·   %s" % [display, dur_str]) if dur_str != "" else display
			var track_id = TRACKS[track_idx][0]
			# Tick 201: category color band replaces the bare TEXT_COLOR fallback. PLAYING_COLOR still wins for the active track.
			_row_labels[i].add_theme_color_override("font_color",
				PLAYING_COLOR if track_id == _currently_playing else _category_color(track_id))
			_row_highlights[i].modulate.a = 1.0
		else:
			_row_labels[i].text = ""
			_row_highlights[i].modulate.a = 0.0

	# Update scroll indicators
	var up_lbl = _panel.get_node_or_null("ScrollUp")
	var dn_lbl = _panel.get_node_or_null("ScrollDown")
	if up_lbl:
		up_lbl.text = "^" if scroll_offset > 0 else ""
	if dn_lbl:
		dn_lbl.text = "v" if (scroll_offset + _rows_shown()) < total else ""


func _update_selection() -> void:
	var local_row = selected_index - scroll_offset
	for i in range(_rows_shown()):
		_row_highlights[i].color = SELECTED_COLOR if i == local_row else Color.TRANSPARENT


func _refresh_now_playing() -> void:
	if not _now_playing_label:
		return
	if _currently_playing == "":
		_now_playing_label.text = "Now Playing: (none)"
	else:
		var display = _currently_playing
		for t in TRACKS:
			if t[0] == _currently_playing:
				display = t[1]
				break
		_now_playing_label.text = "Now Playing: %s" % display


func _play_selected() -> void:
	if selected_index < 0 or selected_index >= TRACKS.size():
		return
	if _generating:
		return
	var now = Time.get_ticks_msec() / 1000.0
	if now - _last_play_time < PLAY_DEBOUNCE_SEC:
		return
	_last_play_time = now

	var track_id = TRACKS[selected_index][0]

	_generating = true
	var previous_playing: String = _currently_playing
	_currently_playing = track_id
	_now_playing_label.text = "Generating..."
	_now_playing_label.add_theme_color_override("font_color", DISABLED_COLOR)

	await get_tree().process_frame
	await get_tree().create_timer(0.05).timeout

	## 33 rows are unplayable on web (the preset drops the files, the manifest
	## still lists them) and play_music fades the old bed out before finding out.
	if SoundManager and SoundManager.has_method("music_is_available") \
			and not SoundManager.music_is_available(track_id):
		_generating = false
		_currently_playing = previous_playing
		_now_playing_label.text = "Not included in this build: %s" % TRACKS[selected_index][1]
		_now_playing_label.add_theme_color_override("font_color", DISABLED_COLOR)
		SoundManager.play_ui("menu_cancel")
		_refresh_list()
		return

	## Cleared BEFORE the calls that can abort. The latch exists to cover the two awaits above;
	## an error inside play_music would strand it true, and :333 then refuses every later play
	## while the input guard swallows up/down/accept, leaving Back as the only working control.
	_generating = false
	if SoundManager:
		## Every row IS a manifest key, so name it exactly. The old prefix guess
		## sent "danger"/"victory" through the generic->world rewrite and
		## overworld_digital to an arm that does not exist (the W5 area key is
		## "overworld_futuristic"), so 3 of 165 rows played a different bed.
		SoundManager.play_music(track_id, true)
		## Close owns the restore. A stinger row must not hand the bed back when the jingle ends.
		SoundManager.disarm_stinger_resume()
		SoundManager.play_ui("menu_select")

	_now_playing_label.add_theme_color_override("font_color", PLAYING_COLOR)
	_refresh_now_playing()
	_refresh_list()


func _input(event: InputEvent) -> void:
	if not visible:
		return

	# Cancel/Back always works, even while generating
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		_close_menu()
		get_viewport().set_input_as_handled()
		return

	# All other input is suppressed while music is being generated
	if _generating:
		if event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down") or event.is_action_pressed("ui_accept"):
			get_viewport().set_input_as_handled()
		return

	## ⛔ THROUGH MenuNav, NOT `not event.is_echo()`. ui_up/ui_down bind the left stick's Y axis
	## and an axis carries NO echo flag, so the old guard took every step of a ramp: one nudge moved
	## FIVE of 161 rows, on the screen whose entire purpose is browsing a long list. The echo check
	## was written for a held key and a key is the only input it can see (@cowir-controller, .367).
	## The wheel steps one row, as the arrows do (clamped, silent at an end); the list's 161 rows took clicks but ignored it.
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		_nav_step(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		get_viewport().set_input_as_handled()
		return

	var nav: String = MenuNav.step(event)
	# page_delta CONSUMES the trigger axis, so a second read in the branch paged nothing on L2/R2.
	var page := MenuPaging.page_delta(event)
	if page == 0:
		page = KeyLabel.remote_step(event)
	if nav == "ui_up" or nav == "ui_down":
		_nav_step(-1 if nav == "ui_up" else 1)
		get_viewport().set_input_as_handled()

	elif page != 0:
		# 153 tracks — one row at a time is unusable.
		var page_from: int = selected_index
		selected_index = clampi(selected_index + page * MenuPaging.PAGE_ROWS, 0, TRACKS.size() - 1)
		_clamp_scroll()
		_refresh_list()
		_update_selection()
		if SoundManager:
			MenuPaging.play_step_cue(page_from, selected_index)
		get_viewport().set_input_as_handled()

	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		_play_selected()
		get_viewport().set_input_as_handled()


## The layout multiplier: the same factor the fonts take, never below 1.0 so 100% is unchanged.
func _ui_scale() -> float:
	return maxf(1.0, float(TextScale.scaled(1000)) / 1000.0)


## Seats the subtitle below the title's MEASURED growth: a pixel face steps in whole multiples (18 px is 2x, 23 px is 3x), so 30·us alone lets it crowd.
func _subtitle_y(title: Label, us: float) -> float:
	var f: Font = UiFont.of(title)
	var fs: int = title.get_theme_font_size("font_size")
	if f == null or fs <= 0:
		return 30.0 * us
	var grown: float = (f.get_ascent(fs) + f.get_descent(fs)) - (f.get_ascent(TITLE_BASE_PX) + f.get_descent(TITLE_BASE_PX))
	return maxf(30.0 * us, 30.0 + grown)


## A row's band, scaled with its label's font.
func _row_h() -> float:
	return float(ROW_HEIGHT) * _ui_scale()


## How many rows actually fit between the list's top and the bottom chrome. Capped at VISIBLE_ROWS,
## so at 100% this is exactly VISIBLE_ROWS and nothing about the scroll window changes; at 200% the
## rows are twice as tall and fewer fit, which is what scrolling is for.
func _rows_shown() -> int:
	var us: float = _ui_scale()
	var panel_h: float = _panel.size.y if _panel != null else size.y * 0.88
	var room: float = panel_h - 52.0 * us - BOTTOM_RESERVE * us
	return clampi(int(floor(room / _row_h())), 1, VISIBLE_ROWS)


func _clamp_scroll() -> void:
	if selected_index < scroll_offset:
		scroll_offset = selected_index
	elif selected_index >= scroll_offset + _rows_shown():
		scroll_offset = selected_index - _rows_shown() + 1
	scroll_offset = clampi(scroll_offset, 0, max(0, TRACKS.size() - _rows_shown()))


func _on_row_click(local_row: int) -> void:
	var track_idx = scroll_offset + local_row
	if track_idx >= TRACKS.size():
		return
	selected_index = track_idx
	_update_selection()
	_play_selected()


func _on_row_hover(local_row: int) -> void:
	var track_idx = scroll_offset + local_row
	if track_idx >= TRACKS.size():
		return
	if track_idx != selected_index:
		selected_index = track_idx
		_clamp_scroll()
		_update_selection()
		if SoundManager:
			SoundManager.play_ui("menu_move")


## One owner for a cursor step: the two directions duplicated six lines each and a paging jump
## duplicated them again. Clamped, not wrapped — the same choice the Bestiary and Items lists make.
func _nav_step(delta: int) -> void:
	var was: int = selected_index
	selected_index = clampi(selected_index + delta, 0, max(0, TRACKS.size() - 1))
	if selected_index == was:
		return
	_clamp_scroll()
	_refresh_list()
	_update_selection()
	if SoundManager:
		SoundManager.play_ui("menu_move")


func _close_menu() -> void:
	_last_selected = selected_index
	if SoundManager:
		# Compare against what's ACTUALLY playing right now, not against
		# _currently_playing (which is only set when the user clicks Play
		# inside the jukebox). Pre-fix: if the player opened the jukebox
		# while music was playing and closed without clicking anything,
		# the branch below saw _currently_playing == "" and re-fired the
		# resume, restarting a track already playing seamlessly. The AREA
		# must be compared too: a map's bed leaves `track` empty, so a
		# track-only compare reads every browse as a change.
		var live: Dictionary = {}
		if SoundManager.has_method("capture_music_state"):
			live = SoundManager.capture_music_state()
		var unchanged: bool = str(live.get("track", "")) == str(_resume_state.get("track", "")) \
			and str(live.get("area", "")) == str(_resume_state.get("area", ""))
		# Resume whatever was playing before the jukebox opened, if anything.
		# Falls back to fading out if there was no prior music.
		if bool(_resume_state.get("playing", false)) and not unchanged:
			if SoundManager.has_method("restore_music_state"):
				SoundManager.restore_music_state(_resume_state)
		elif not bool(_resume_state.get("playing", false)) and bool(live.get("playing", false)):
			# Smooth fade rather than hard cut — the jukebox was playing
			# but the player opened it from silent context, so we're
			# returning them to silence. Fade keeps the close from feeling
			# like a buzz-cut. Falls back to stop_music if fade_out_music
			# isn't available (defensive — SoundManager may be mid-refactor).
			if SoundManager.has_method("fade_out_music"):
				SoundManager.fade_out_music(0.4)
			else:
				SoundManager.stop_music()
		SoundManager.play_ui("menu_close")
	closed.emit()
	queue_free()
