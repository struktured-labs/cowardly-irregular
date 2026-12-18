extends CanvasLayer
class_name BattleDialogue

## Battle Dialogue System - Shows character portraits with themed dialogue boxes
## Used for boss intros, story moments, and character reactions
## Supports custom character portraits via CharacterPortrait widget
## Text Size uses the same TextScale helper as cutscene dialogue. The panel grows with it so the line stays inside the box.

const CharacterPortraitClass = preload("res://src/ui/CharacterPortrait.gd")

signal dialogue_finished()
signal dialogue_advanced()

## Dialogue queue
var _dialogue_queue: Array = []  # Array of {speaker: String, text: String, portrait: String}
## A line taller than the box is silently CUT: scroll_active is false, clip_contents is true, and
## nothing here paged. CutsceneDialogue — which its own header calls "adapted from BattleDialogue"
## — grew paging for exactly this hazard and the original was left behind. Long lines now page.
##
## ⚠️ LATENT TODAY, AND SAID PLAINLY BECAUSE A COMMENT THAT OVERSTATES IT WOULD AGE BADLY:
## measured against the real box, 0 of 382 authored boss lines overflow, at ALL FIVE Text Size
## presets (80/100/125/150/200% — body_h scales with the line height, so capacity stays ~4.1 lines).
## This is parity with the sibling, not a bug a player hits now. What makes it worth having is that
## reaching it needs only a LONGER AUTHORED LINE, and the sibling's own guard measured 1 of 3276 of
## its strings already over its box — the margin does get crossed as content is written. LLM boss
## taunts do NOT arrive here (they go to the bubble over the sprite); this surface is authored text.
var _pages: PackedStringArray = PackedStringArray()
var _page_index: int = 0
var _current_index: int = 0
var _is_typing: bool = false
var _typing_speed: float = 0.03  # Seconds per character; each line re-reads Settings text speed
var _current_text: String = ""
var _displayed_chars: int = 0
var _typing_timer: Timer
## Per-LINE voice blip, opt-in: a line without a "blip" key keeps the menu_move tick every other caller has always had.
var _line_blip_key: String = ""
var _blip_player: AudioStreamPlayer = null
var _blip_stream: AudioStream = null
var _blip_pitch: float = 1.0
var _blip_next_char: int = 0
## Seconds of the current line's recording, 0.0 when it has none; a recorded line plays no blips.
var _line_voice_sec: float = 0.0
## Ticks at which the current line's voice ends, 0 when it has none.
var _line_voice_end_ms: int = 0

## Party reference for custom portrait lookups
var _party: Array = []
## CutsceneDialogue, never added to the tree: the one resolver for a character's face, so battle and cutscene agree.
var _art_source: Node = null

## Speaker name to party member mapping
const SPEAKER_TO_CHAR_ID = {
	"hero": "hero",
	"mira": "mira",
	"zack": "zack",
	"vex": "vex"
}

## UI Elements
var _background: ColorRect
var _dialogue_box: Control
var _portrait_frame: Control
var _portrait_image: TextureRect
var _speaker_label: Label
var _text_label: RichTextLabel
var _advance_hint: Label

## Styling
const TILE_SIZE = 4
const BOX_HEIGHT = 120
const PORTRAIT_SIZE = 80
const MARGIN = 16

## Character color themes (matching Win98Menu)
const CHARACTER_THEMES = {
	"hero": {
		"bg": Color(0.1, 0.1, 0.25),
		"border": Color(0.7, 0.7, 1.0),
		"text": Color(1.0, 1.0, 1.0),
		"name": Color(0.5, 0.7, 1.0),
		"portrait_bg": Color(0.15, 0.15, 0.35)
	},
	"healer": {
		"bg": Color(0.15, 0.1, 0.2),
		"border": Color(1.0, 0.8, 0.9),
		"text": Color(1.0, 0.95, 1.0),
		"name": Color(1.0, 0.7, 0.85),
		"portrait_bg": Color(0.2, 0.1, 0.25)
	},
	"rogue": {
		"bg": Color(0.08, 0.08, 0.12),
		"border": Color(0.6, 0.5, 0.7),
		"text": Color(0.9, 0.85, 1.0),
		"name": Color(0.7, 0.9, 0.5),
		"portrait_bg": Color(0.1, 0.1, 0.15)
	},
	"mage": {
		"bg": Color(0.05, 0.0, 0.12),
		"border": Color(0.6, 0.3, 0.8),
		"text": Color(0.85, 0.75, 1.0),
		"name": Color(0.9, 0.5, 0.9),
		"portrait_bg": Color(0.08, 0.02, 0.15)
	},
	"narrator": {
		"bg": Color(0.02, 0.02, 0.05),
		"border": Color(0.4, 0.4, 0.5),
		"text": Color(0.8, 0.8, 0.85),
		"name": Color(0.6, 0.6, 0.7),
		"portrait_bg": Color(0.05, 0.05, 0.08)
	},
	"enemy": {
		"bg": Color(0.15, 0.05, 0.05),
		"border": Color(0.8, 0.3, 0.3),
		"text": Color(1.0, 0.9, 0.9),
		"name": Color(1.0, 0.5, 0.4),
		"portrait_bg": Color(0.2, 0.08, 0.08)
	},
	"rat_king": {
		"bg": Color(0.12, 0.08, 0.05),
		"border": Color(0.8, 0.7, 0.3),  # Golden crown color
		"text": Color(1.0, 0.95, 0.85),
		"name": Color(1.0, 0.85, 0.3),  # Gold
		"portrait_bg": Color(0.15, 0.1, 0.06)
	}
}



## Same physical-cap rule as CutsceneDialogue.advance_hint_text — one source for the confirm glyph, and for dropping it with no pad.
static func advance_hint_text(device_name: String = "") -> String:
	return "%s / %sClick to continue..." % [CutsceneDialogue.confirm_key(), CutsceneDialogue.confirm_pad_segment(device_name)]


func _ready() -> void:
	layer = 100  # Above everything else
	process_mode = Node.PROCESS_MODE_ALWAYS  # Independent of battle speed
	_setup_typing_timer()
	_blip_player = AudioStreamPlayer.new()
	_blip_player.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	_blip_player.volume_db = -6.0
	add_child(_blip_player)
	_build_ui()
	visible = false
	PadCaptionRefresh.watch(self, _refresh_hint_for_pad)


func _exit_tree() -> void:
	"""Cleanup timer when node is freed"""
	if _typing_timer and is_instance_valid(_typing_timer):
		_typing_timer.stop()
	# The line player lives on the autoload, so a battle freed mid-line would otherwise keep the boss talking.
	if SoundManager:
		SoundManager.stop_voiced_line(self)


func _setup_typing_timer() -> void:
	_typing_timer = Timer.new()
	_typing_timer.one_shot = false
	_typing_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_typing_timer.timeout.connect(_on_typing_tick)
	add_child(_typing_timer)


func _build_ui() -> void:
	# Semi-transparent overlay
	_background = ColorRect.new()
	_background.color = Color(0, 0, 0, 0.4)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_background)

	# Calculate positions
	var screen_size = get_viewport().get_visible_rect().size
	var box_width = screen_size.x - MARGIN * 2
	var box_y = screen_size.y - BOX_HEIGHT - MARGIN

	# Main dialogue container
	_dialogue_box = Control.new()
	_dialogue_box.position = Vector2(MARGIN, box_y)
	_dialogue_box.size = Vector2(box_width, BOX_HEIGHT)
	_dialogue_box.clip_contents = true
	add_child(_dialogue_box)

	# Create initial empty state (will be themed when dialogue starts)
	_create_dialogue_visuals(CHARACTER_THEMES["narrator"])


## Body/hint are the 2x pixel face at 100%, which does not fit the historical 120px box
## (the hint alone is taller than the old 20px bottom gap). Layout is always from the glyphs;
## the panel floors at BOX_HEIGHT so 80% does not shrink it.
func _dialogue_metrics() -> Dictionary:
	var speaker_px := TextScale.scaled(14)
	var body_px := TextScale.scaled(14)
	var hint_px := TextScale.scaled(14)
	## Speaker and hint are Labels (display face); the body is the RichTextLabel, which draws the read-tier face.
	var font: Font = UiFont.display()
	var body_font: Font = UiFont.body()
	var speaker_h := 20.0 * float(speaker_px) / 14.0
	var hint_h := 14.0 * float(hint_px) / 14.0
	var line_h := 18.0 * float(body_px) / 14.0
	var line_base := 18.0
	if font:
		speaker_h = float(font.get_height(speaker_px))
		hint_h = float(font.get_height(hint_px))
	if body_font:
		line_h = maxf(1.0, float(body_font.get_height(body_px)))
		line_base = maxf(1.0, float(body_font.get_height(UiFont.body_px())))
	var hint_block: float = hint_h + 6.0
	var text_y: float = float(TILE_SIZE * 2) + speaker_h
	var body_h: float = ceil(74.0 * line_h / line_base)
	var box_h: float = maxf(float(BOX_HEIGHT), text_y + body_h + hint_block - 2.0)
	var hint_y: float = box_h - hint_block
	var screen_cap := get_viewport().get_visible_rect().size.y - float(MARGIN * 2)
	if screen_cap >= float(BOX_HEIGHT) and box_h > screen_cap:
		body_h = maxf(line_h, body_h - (box_h - screen_cap))
		box_h = screen_cap
		hint_y = box_h - hint_block
	var screen := get_viewport().get_visible_rect().size
	var box_w := screen.x - float(MARGIN * 2)
	if box_w > 32.0:
		_dialogue_box.position = Vector2(MARGIN, screen.y - box_h - MARGIN)
		_dialogue_box.size = Vector2(box_w, box_h)
	return {
		"speaker_px": speaker_px,
		"body_px": body_px,
		"hint_px": hint_px,
		"text_y": text_y,
		"body_h": body_h,
		"hint_y": hint_y,
	}


## Keeps the continue hint's left edge at box_width-150 while the string fits there, and pulls it left once Text Size would draw past the border.
func _place_advance_hint() -> void:
	if _advance_hint == null or _dialogue_box == null:
		return
	var box_width := _dialogue_box.size.x
	var font := _advance_hint.get_theme_font("font")
	var fsz := _advance_hint.get_theme_font_size("font_size")
	var hint_w := 104.0
	var hint_h := float(fsz)
	if font:
		hint_w = font.get_string_size(_advance_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		hint_h = float(font.get_height(fsz))
	var right := box_width - float(TILE_SIZE * 2)
	var left := box_width - 150.0
	if left + hint_w > right:
		left = right - hint_w
	left = maxf(left, float(TILE_SIZE * 2))
	_advance_hint.position = Vector2(left, _advance_hint.position.y)
	_advance_hint.size = Vector2(maxf(hint_w, 1.0), maxf(hint_h, 1.0))


func _create_dialogue_visuals(theme: Dictionary) -> void:
	var metrics := _dialogue_metrics()
	# Clear existing children of dialogue box
	for child in _dialogue_box.get_children():
		child.queue_free()

	var box_width = _dialogue_box.size.x
	var box_height = _dialogue_box.size.y

	# Box background
	var box_bg = ColorRect.new()
	box_bg.color = theme["bg"]
	box_bg.size = Vector2(box_width, box_height)
	_dialogue_box.add_child(box_bg)

	# Border (pixel-tile style)
	_draw_retro_border(_dialogue_box, box_width, box_height, theme["border"])

	# Portrait frame (left side)
	_portrait_frame = Control.new()
	_portrait_frame.position = Vector2(TILE_SIZE * 2, TILE_SIZE * 2)
	_portrait_frame.size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	_dialogue_box.add_child(_portrait_frame)

	var portrait_bg = ColorRect.new()
	portrait_bg.color = theme["portrait_bg"]
	portrait_bg.size = Vector2(PORTRAIT_SIZE, PORTRAIT_SIZE)
	_portrait_frame.add_child(portrait_bg)

	# Portrait border
	_draw_retro_border(_portrait_frame, PORTRAIT_SIZE, PORTRAIT_SIZE, theme["border"].darkened(0.2))

	# Portrait image
	_portrait_image = TextureRect.new()
	_portrait_image.position = Vector2(4, 4)
	_portrait_image.size = Vector2(PORTRAIT_SIZE - 8, PORTRAIT_SIZE - 8)
	_portrait_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# Portrait art is 256px; without this the rect grows to the texture instead of scaling it into the frame.
	_portrait_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_frame.add_child(_portrait_image)

	# Text area (right of portrait)
	var text_x = PORTRAIT_SIZE + TILE_SIZE * 4
	var text_width = box_width - text_x - TILE_SIZE * 3

	# Speaker name
	_speaker_label = Label.new()
	_speaker_label.position = Vector2(text_x, TILE_SIZE * 2)
	_speaker_label.add_theme_font_size_override("font_size", metrics["speaker_px"])
	_speaker_label.add_theme_color_override("font_color", theme["name"])
	_dialogue_box.add_child(_speaker_label)

	# Dialogue text
	_text_label = RichTextLabel.new()
	_text_label.position = Vector2(text_x, metrics["text_y"])
	_text_label.size = Vector2(text_width, metrics["body_h"])
	_text_label.bbcode_enabled = true
	_text_label.scroll_active = false
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.clip_contents = true
	_text_label.add_theme_font_size_override("normal_font_size", metrics["body_px"])
	_text_label.add_theme_color_override("default_color", theme["text"])
	_dialogue_box.add_child(_text_label)

	# Advance hint
	_advance_hint = Label.new()
	_advance_hint.text = advance_hint_text()
	_advance_hint.position = Vector2(box_width - 150, metrics["hint_y"])
	_advance_hint.add_theme_font_size_override("font_size", metrics["hint_px"])
	_advance_hint.add_theme_color_override("font_color", theme["text"].darkened(0.4))
	_advance_hint.visible = false
	_dialogue_box.add_child(_advance_hint)
	_place_advance_hint()


func _draw_retro_border(parent: Control, width: float, height: float, color: Color) -> void:
	"""Draw pixel-tile retro border"""
	var shadow_color = color.darkened(0.5)

	# Top border
	var top = ColorRect.new()
	top.color = color
	top.position = Vector2(0, 0)
	top.size = Vector2(width, TILE_SIZE)
	parent.add_child(top)

	# Bottom border (shadow)
	var bottom = ColorRect.new()
	bottom.color = shadow_color
	bottom.position = Vector2(0, height - TILE_SIZE)
	bottom.size = Vector2(width, TILE_SIZE)
	parent.add_child(bottom)

	# Left border
	var left = ColorRect.new()
	left.color = color
	left.position = Vector2(0, 0)
	left.size = Vector2(TILE_SIZE, height)
	parent.add_child(left)

	# Right border (shadow)
	var right = ColorRect.new()
	right.color = shadow_color
	right.position = Vector2(width - TILE_SIZE, 0)
	right.size = Vector2(TILE_SIZE, height)
	parent.add_child(right)

	# Inner highlight line
	var inner_top = ColorRect.new()
	inner_top.color = color.lightened(0.3)
	inner_top.position = Vector2(TILE_SIZE, TILE_SIZE)
	inner_top.size = Vector2(width - TILE_SIZE * 2, 1)
	parent.add_child(inner_top)

	var inner_left = ColorRect.new()
	inner_left.color = color.lightened(0.3)
	inner_left.position = Vector2(TILE_SIZE, TILE_SIZE)
	inner_left.size = Vector2(1, height - TILE_SIZE * 2)
	parent.add_child(inner_left)


## Public API

func set_party(party: Array) -> void:
	"""Set the party reference for custom portrait lookups"""
	_party = party


func show_dialogue(dialogue_lines: Array) -> void:
	"""Start showing dialogue. Each line is {speaker: String, text: String, portrait: String (optional)}"""
	_dialogue_queue = dialogue_lines
	_current_index = 0
	visible = true
	_show_current_line()


func show_boss_last_words(speaker: String, text: String, boss_id: String = "", voice_stream: AudioStream = null) -> void:
	"""The boss's final line as its own beat: its face, its name, a typewriter and a voice. One line, built
	directly rather than through show_boss_intro, whose 'Name: text' parsing would split an LLM line on its first colon."""
	var entry: Dictionary = {"speaker": speaker, "text": text, "portrait": "enemy", "theme": "enemy", "blip": "default"}
	if boss_id != "":
		entry["boss_art"] = boss_id
	if voice_stream != null:
		entry["voice_stream"] = voice_stream
	show_dialogue([entry])


## How long the line on screen is recorded for, so a timed hold can wait for the voice rather than cut it.
func line_voice_seconds() -> float:
	return _line_voice_sec


func line_voice_end_msec() -> int:
	return _line_voice_end_ms


## A live voice that arrives after its line appeared joins it, if nothing voices the line yet; its blips stop here.
func join_live_voice(stream: AudioStream) -> bool:
	if not visible or _line_voice_sec > 0.0 or stream == null or SoundManager == null:
		return false
	var line_text := ""
	if _current_index >= 0 and _current_index < _dialogue_queue.size() and _dialogue_queue[_current_index] is Dictionary:
		line_text = str((_dialogue_queue[_current_index] as Dictionary).get("text", ""))
	var sec: float = SoundManager.play_line_stream(stream, self, line_text)
	if sec <= 0.0:
		return false
	_line_voice_sec = sec
	_line_voice_end_ms = Time.get_ticks_msec() + int(sec * 1000.0)
	return true


## Which line of the queue is showing; a page turn does not change it.
func line_index() -> int:
	return _current_index


## The automation path's way on to the next LINE, past any pages left on this one.
func next_line() -> void:
	if not visible:
		return
	if _is_typing:
		_finish_typing()
	_current_index += 1
	dialogue_advanced.emit()
	_show_current_line()


func dismiss() -> void:
	"""Close whatever is showing, as if the last page were confirmed. The automation path's way out of a beat."""
	if not visible:
		return
	if _is_typing:
		_finish_typing()
	_finish_dialogue()


func show_boss_intro(boss_name: String, intro_lines: Array, boss_id: String = "") -> void:
	"""Show boss intro dialogue with automatic speaker assignment"""
	var dialogue = []

	for line in intro_lines:
		var entry = {}
		if line.begins_with("*") and line.ends_with("*"):
			# Narrator text (italics indicator)
			entry["speaker"] = ""
			entry["text"] = line.trim_prefix("*").trim_suffix("*")
			entry["portrait"] = "narrator"
			entry["theme"] = "narrator"
		elif ":" in line:
			# Character dialogue
			var parts = line.split(":", true, 1)
			entry["speaker"] = parts[0].strip_edges()
			entry["text"] = parts[1].strip_edges() if parts.size() > 1 else ""
			# Determine theme from speaker
			var member: Combatant = _member_named(entry["speaker"])
			if entry["speaker"].to_lower().contains("hero"):
				var lead: Combatant = _lead_member()
				var look: String = str(JOB_LOOK.get(_job_of(lead), "narrator" if lead != null else "hero"))
				if lead != null:
					entry["speaker"] = lead.combatant_name
					entry["art"] = _job_of(lead)
				entry["portrait"] = look
				entry["theme"] = look if CHARACTER_THEMES.has(look) else "narrator"
			elif member != null:
				# A party member named in the line speaks as themselves, not in the boss's colours.
				var m_look: String = str(JOB_LOOK.get(_job_of(member), "narrator"))
				entry["portrait"] = m_look
				entry["theme"] = m_look if CHARACTER_THEMES.has(m_look) else "narrator"
				entry["art"] = _job_of(member)
			# "rat" as a substring matches Curator, so those bosses wore the Rat King's face.
			elif "rat king" in entry["speaker"].to_lower():
				entry["portrait"] = "rat_king"
				entry["theme"] = "rat_king"
			else:
				# monsters.json intro speakers are the boss — the hero-face fallback had the skeleton speaking as the hero
				entry["portrait"] = "enemy"
				entry["theme"] = "enemy"
			# The boss speaking wears the bust cut from its own sheet; a bystander stays faceless.
			if member == null and boss_id != "" and _speaks_as_boss(entry["speaker"], boss_name):
				entry["boss_art"] = boss_id
		else:
			# Plain narration
			entry["speaker"] = ""
			entry["text"] = line
			entry["portrait"] = "narrator"
			entry["theme"] = "narrator"

		dialogue.append(entry)

	show_dialogue(dialogue)


func _show_current_line() -> void:
	"""Display the current dialogue line"""
	if _current_index >= _dialogue_queue.size():
		_finish_dialogue()
		return

	var entry = _dialogue_queue[_current_index]
	var theme_name = entry.get("theme", "narrator")
	var theme = CHARACTER_THEMES.get(theme_name, CHARACTER_THEMES["narrator"])

	# Rebuild visuals with new theme
	_create_dialogue_visuals(theme)

	# Set speaker name
	_speaker_label.text = entry.get("speaker", "")
	_line_blip_key = str(entry.get("blip", ""))
	_blip_stream = CutsceneDialogue._load_voice_blip_stream(_line_blip_key) if _line_blip_key != "" else null
	## A boss reads a fifth lower than the speaker hash would place a party member, so it never sounds like one.
	_blip_pitch = CutsceneDialogue._hash_pitch(str(entry.get("speaker", ""))) * 0.8
	_line_voice_sec = 0.0
	if SoundManager:
		var live: AudioStream = entry.get("voice_stream") as AudioStream
		if live != null:
			SoundManager.stop_voiced_line(self)
			_line_voice_sec = SoundManager.play_line_stream(live, self, str(entry.get("text", "")))
		else:
			_line_voice_sec = SoundManager.play_dialogue_box_line(str(entry.get("speaker", "")), str(entry.get("text", "")), self)
	_line_voice_end_ms = Time.get_ticks_msec() + int(_line_voice_sec * 1000.0) if _line_voice_sec > 0.0 else 0

	# Set portrait - the face cutscenes give this character first, then party custom portraits
	var portrait_type = CutsceneDialogue.resolve_portrait_type(str(entry.get("speaker", "")), str(entry.get("portrait", "")), str(entry.get("theme", "narrator")))
	if portrait_type == "":
		portrait_type = "narrator"
	portrait_type = face_key(portrait_type)
	var art: Texture2D = _boss_art_for(str(entry.get("boss_art", ""))) if entry.has("boss_art") else _art_for(str(entry.get("art", "")))
	if art == null:
		art = _art_for(portrait_type)
	var custom_portrait = null if art else _get_party_member_portrait(portrait_type)
	if custom_portrait:
		# Remove the default portrait_image and add custom portrait widget
		_portrait_image.visible = false
		# Remove any existing custom portrait
		for child in _portrait_frame.get_children():
			if child.has_meta("custom_portrait"):
				child.queue_free()
		custom_portrait.position = Vector2(4, 4)
		custom_portrait.set_meta("custom_portrait", true)
		_portrait_frame.add_child(custom_portrait)
	else:
		# Use procedural portrait
		_portrait_image.visible = true
		_portrait_image.texture = HybridSpriteLoader.fitted_portrait(art, _portrait_image.size) if art else _create_portrait(portrait_type)
		# Remove any existing custom portrait
		for child in _portrait_frame.get_children():
			if child.has_meta("custom_portrait"):
				child.queue_free()

	# narrator/enemy have no drawn face — hide the frame and reclaim its width rather than show the fallback blob
	if art == null and custom_portrait == null and portrait_type in ["narrator", "enemy"]:
		_portrait_frame.visible = false
		var full_x: float = TILE_SIZE * 4
		_speaker_label.position.x = full_x
		_text_label.position.x = full_x
		_text_label.size.x = _dialogue_box.size.x - full_x - TILE_SIZE * 4

	## Paginated here rather than in _begin_page: this is after the narrator/enemy branch above has
	## reclaimed the portrait's width, so _text_label.size is final and the page breaks match what
	## will actually be drawn.
	_pages = _paginate(str(entry.get("text", "")))
	_page_index = 0
	_begin_page(_pages[0] if _pages.size() > 0 else "")


## Splits one line into box-sized pages. Mirrors CutsceneDialogue._paginate, including measuring the
## raw string: no authored line uses bbcode today, and a future tag would only break a page EARLY,
## never hide text.
func _paginate(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	if text.is_empty() or _text_label == null or not is_instance_valid(_text_label):
		out.append(text)
		return out
	var font: Font = _text_label.get_theme_font("normal_font")
	var w: float = _text_label.size.x
	var h: float = _text_label.size.y
	if font == null or w <= 0.0 or h <= 0.0:
		out.append(text)
		return out
	## The size the label was actually given in _build_metrics, not a literal — Text Size changes it.
	var fsz: int = _text_label.get_theme_font_size("normal_font_size")
	if fsz <= 0:
		fsz = 13
	if font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, fsz).y <= h:
		out.append(text)
		return out
	var cur: String = ""
	for word in text.split(" "):
		var probe: String = word if cur.is_empty() else cur + " " + word
		if not cur.is_empty() and font.get_multiline_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, w, fsz).y > h:
			out.append(cur)
			cur = word
		else:
			cur = probe
	if not cur.is_empty():
		out.append(cur)
	return out


## Types one page. The portrait, theme and speaker belong to the LINE and are not rebuilt here.
func _begin_page(text: String) -> void:
	# Same Text Speed presets as cutscenes, including Instant's full-line reveal.
	_current_text = text
	_displayed_chars = 0
	_blip_next_char = randi_range(CutsceneDialogue.VOICE_BLIP_STEP_MIN, CutsceneDialogue.VOICE_BLIP_STEP_MAX)
	_text_label.text = ""
	_advance_hint.visible = false
	_typing_speed = CutsceneDialogue._resolve_typing_speed()
	if _typing_speed <= 0.0:
		_displayed_chars = _current_text.length()
		_text_label.text = _current_text
		_is_typing = true
		_finish_typing()
		return
	_is_typing = true
	_typing_timer.start(_typing_speed)


func _on_typing_tick() -> void:
	"""Add next character to displayed text"""
	# Safety check in case timer fires after node is freed
	if not is_instance_valid(self) or not is_instance_valid(_text_label):
		return

	if _displayed_chars < _current_text.length():
		_displayed_chars += 1
		_text_label.text = _current_text.substr(0, _displayed_chars)

		if _line_voice_sec > 0.0:
			pass
		elif _line_blip_key != "":
			# Same cadence as cutscene dialogue: voiced characters only, every 2-4, so pauses stay silent.
			if CutsceneDialogue._is_voiced_char(_current_text.substr(_displayed_chars - 1, 1)) and _displayed_chars >= _blip_next_char:
				_play_line_blip()
				_blip_next_char = _displayed_chars + randi_range(CutsceneDialogue.VOICE_BLIP_STEP_MIN, CutsceneDialogue.VOICE_BLIP_STEP_MAX)
		elif _displayed_chars % 3 == 0 and SoundManager:
			# Play typing sound occasionally
			SoundManager.play_ui("menu_move")
	else:
		_finish_typing()


func _play_line_blip() -> void:
	if _blip_stream == null or _blip_player == null:
		if SoundManager:
			SoundManager.play_ui("menu_move")
		return
	_blip_player.stream = _blip_stream
	_blip_player.pitch_scale = _blip_pitch * randf_range(0.9, 1.1)
	_blip_player.play()


func _finish_typing() -> void:
	"""Complete the typing effect"""
	if _typing_timer and is_instance_valid(_typing_timer):
		_typing_timer.stop()
	_is_typing = false
	if _text_label and is_instance_valid(_text_label):
		_text_label.text = _current_text
		# Mouse-wheel fallback for the residue paging cannot split: a single word wider than the box.
		_text_label.scroll_active = true
	if _advance_hint and is_instance_valid(_advance_hint):
		_compose_advance_hint()
		_advance_hint.visible = true


func _compose_advance_hint() -> void:
	_advance_hint.text = advance_hint_text()  # re-resolved per line, same reason as CutsceneDialogue
	# A paged line must say so, or the player cannot tell a full box from a continued one.
	if _pages.size() > 1:
		_advance_hint.text = "%s  (%d/%d)" % [_advance_hint.text, _page_index + 1, _pages.size()]
	_place_advance_hint()


## A boss line waits on a press: a pad plugged in, pulled or rebound meanwhile re-derives the shown hint.
func _refresh_hint_for_pad() -> void:
	if _advance_hint == null or not is_instance_valid(_advance_hint) or not _advance_hint.visible or _is_typing:
		return
	_compose_advance_hint()


func _advance_dialogue() -> void:
	"""Move to next dialogue line"""
	if _is_typing:
		# Skip to end of current page
		_finish_typing()
	elif _page_index + 1 < _pages.size():
		# A page turn is not a new line: no dialogue_advanced, no portrait rebuild, no queue re-read.
		_page_index += 1
		_begin_page(_pages[_page_index])
	else:
		# Move to next line
		_current_index += 1
		dialogue_advanced.emit()
		_show_current_line()

	if SoundManager:
		SoundManager.play_ui("menu_select")


func _finish_dialogue() -> void:
	"""Complete dialogue sequence"""
	visible = false
	_line_voice_sec = 0.0
	_line_voice_end_ms = 0
	if SoundManager:
		SoundManager.stop_voiced_line(self)
	_dialogue_queue.clear()
	_current_index = 0
	dialogue_finished.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		_advance_dialogue()
		get_viewport().set_input_as_handled()

	# Left-click to advance dialogue
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance_dialogue()
		get_viewport().set_input_as_handled()


## Portrait Generation

## A job's drawn procedural look and theme — the fallback when no portrait art resolves; a job with none takes the neutral narrator look, never another job's.
const JOB_LOOK := {"fighter": "hero", "cleric": "healer", "rogue": "rogue", "mage": "mage"}


## "Hero" in authored boss lines means whoever leads: the party leader if alive, else the first member still standing.
func _lead_member() -> Combatant:
	var alive: Array = []
	for m in _party:
		if m is Combatant and m.is_alive:
			alive.append(m)
	if alive.is_empty():
		return null
	var lead_name: String = ""
	if GameState and GameState.has_method("get_party_leader"):
		lead_name = str(GameState.get_party_leader().get("name", ""))
	for m in alive:
		if m.combatant_name == lead_name:
			return m
	return alive[0]


## The face to load for a portrait key: an authored mood suffix ("_angry") names a tint, not a face, as in cutscenes.
static func face_key(portrait_type: String) -> String:
	for expr in CutsceneDialogue.EXPRESSION_TINTS.keys():
		if portrait_type.ends_with("_" + str(expr)):
			return portrait_type.substr(0, portrait_type.length() - str(expr).length() - 1)
	return portrait_type


func _art_for(job_id: String) -> Texture2D:
	if job_id == "":
		return null
	if _art_source == null:
		_art_source = load("res://src/cutscene/CutsceneDialogue.gd").new()
	return _art_source.portrait_art(job_id)


func _boss_art_for(monster_id: String) -> Texture2D:
	if monster_id == "":
		return null
	if _art_source == null:
		_art_source = load("res://src/cutscene/CutsceneDialogue.gd").new()
	return _art_source.monster_art(monster_id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _art_source != null and is_instance_valid(_art_source):
		_art_source.free()


## True when `speaker` is the boss itself ("Rat King" in "Cave Rat King", "Glacius" in "Glacius, the Frozen Sovereign").
func _speaks_as_boss(speaker: String, boss_name: String) -> bool:
	var s := speaker.to_lower().strip_edges()
	var b := boss_name.to_lower().strip_edges()
	if s == "" or b == "":
		return false
	return s in b or b in s or s.get_slice(",", 0).strip_edges() in b


func _member_named(speaker: String) -> Combatant:
	var s := speaker.to_lower().strip_edges()
	for m in _party:
		if m is Combatant and m.combatant_name.to_lower() == s:
			return m
	return null


func _job_of(member: Combatant) -> String:
	if member == null or not (member.job is Dictionary):
		return ""
	return str((member.job as Dictionary).get("id", ""))


func _get_party_member_portrait(portrait_type: String) -> Control:
	"""Try to get a CharacterPortrait for a party member"""
	# Check if this is a party member portrait type
	var char_id = SPEAKER_TO_CHAR_ID.get(portrait_type.to_lower(), "")
	if char_id == "":
		return null

	# Find the party member
	for member in _party:
		if not member is Combatant:
			continue
		var member_id = member.combatant_name.to_lower().replace(" ", "_")
		if member_id == char_id:
			# Found the party member - create portrait with their customization
			var custom = member.customization if "customization" in member else null
			var job_id = member.job.get("id", "fighter") if member.job else "fighter"
			if custom:
				# Use CharacterPortrait with customization
				var portrait = CharacterPortraitClass.new(custom, job_id, CharacterPortraitClass.PortraitSize.LARGE)
				portrait.size = Vector2(PORTRAIT_SIZE - 8, PORTRAIT_SIZE - 8)
				return portrait

	return null


func _create_portrait(portrait_type: String) -> ImageTexture:
	"""Create a portrait image based on type"""
	var size = int(PORTRAIT_SIZE - 8)
	var img = Image.create(size, size, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))

	match portrait_type:
		"hero":
			_draw_hero_portrait(img, size)
		"healer":
			_draw_healer_portrait(img, size)
		"rogue":
			_draw_rogue_portrait(img, size)
		"mage":
			_draw_mage_portrait(img, size)
		"rat_king":
			_draw_rat_king_portrait(img, size)
		"narrator", _:
			_draw_narrator_portrait(img, size)

	return ImageTexture.create_from_image(img)


func _draw_hero_portrait(img: Image, size: int) -> void:
	"""Draw hero face (brave warrior)"""
	var cx = size / 2
	var cy = size / 2

	# Face
	var skin = Color(0.95, 0.8, 0.7)
	var hair = Color(0.4, 0.3, 0.2)
	var eyes = Color(0.2, 0.4, 0.7)

	# Hair (top)
	for y in range(size / 5, size / 2):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 3
			var dx = x - cx
			if dx * dx / 200.0 + dy * dy / 100.0 < 1.0:
				img.set_pixel(x, y, hair)

	# Face oval
	for y in range(size / 3, size * 4 / 5):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 2 - 5
			var dx = x - cx
			if dx * dx / 180.0 + dy * dy / 200.0 < 1.0:
				img.set_pixel(x, y, skin)

	# Eyes
	img.set_pixel(cx - 8, cy, eyes)
	img.set_pixel(cx - 7, cy, eyes)
	img.set_pixel(cx + 7, cy, eyes)
	img.set_pixel(cx + 8, cy, eyes)

	# Mouth (determined smile)
	for x in range(-5, 6):
		img.set_pixel(cx + x, cy + 12, Color(0.7, 0.4, 0.4))


func _draw_healer_portrait(img: Image, size: int) -> void:
	"""Draw healer face (kind white mage)"""
	var cx = size / 2
	var cy = size / 2

	var skin = Color(0.95, 0.85, 0.8)
	var hair = Color(0.9, 0.85, 0.7)  # Blonde
	var eyes = Color(0.4, 0.7, 0.5)  # Green
	var hood = Color(1.0, 0.95, 0.95)

	# Hood
	for y in range(size / 6, size * 2 / 3):
		for x in range(size / 5, size * 4 / 5):
			var dy = y - size / 3
			var dx = x - cx
			if dx * dx / 250.0 + dy * dy / 180.0 < 1.0:
				img.set_pixel(x, y, hood)

	# Face
	for y in range(size / 3, size * 3 / 4):
		for x in range(size / 3, size * 2 / 3):
			var dy = y - size / 2
			var dx = x - cx
			if dx * dx / 120.0 + dy * dy / 150.0 < 1.0:
				img.set_pixel(x, y, skin)

	# Gentle eyes
	img.set_pixel(cx - 6, cy - 2, eyes)
	img.set_pixel(cx + 6, cy - 2, eyes)

	# Soft smile
	for x in range(-4, 5):
		img.set_pixel(cx + x, cy + 8, Color(0.8, 0.5, 0.5))


func _draw_rogue_portrait(img: Image, size: int) -> void:
	"""Draw rogue face (sly thief)"""
	var cx = size / 2
	var cy = size / 2

	var skin = Color(0.85, 0.75, 0.65)
	var hair = Color(0.15, 0.1, 0.1)  # Black
	var eyes = Color(0.3, 0.25, 0.2)
	var bandana = Color(0.4, 0.3, 0.5)

	# Bandana
	for y in range(size / 5, size / 3):
		for x in range(size / 5, size * 4 / 5):
			img.set_pixel(x, y, bandana)

	# Hair peeking out
	for y in range(size / 4, size / 2):
		for x in range(size / 5, size / 3):
			img.set_pixel(x, y, hair)

	# Face
	for y in range(size / 3, size * 3 / 4):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 2
			var dx = x - cx
			if dx * dx / 180.0 + dy * dy / 180.0 < 1.0:
				img.set_pixel(x, y, skin)

	# Narrow eyes (cunning)
	for x in range(-3, 0):
		img.set_pixel(cx - 7 + x, cy, eyes)
		img.set_pixel(cx + 7 + x, cy, eyes)

	# Smirk
	for x in range(0, 6):
		img.set_pixel(cx + x, cy + 10 - x / 3, Color(0.6, 0.4, 0.4))


func _draw_mage_portrait(img: Image, size: int) -> void:
	"""Draw mage face (mysterious black mage)"""
	var cx = size / 2
	var cy = size / 2

	var hat = Color(0.1, 0.05, 0.2)
	var eyes = Color(1.0, 0.9, 0.3)  # Glowing yellow

	# Pointed hat
	for y in range(0, size * 2 / 3):
		var hat_width = (size * 2 / 3 - y) / 3 + 5
		for x in range(cx - hat_width, cx + hat_width):
			if x >= 0 and x < size:
				img.set_pixel(x, y, hat)

	# Hat brim
	for x in range(size / 5, size * 4 / 5):
		for y in range(size / 2 - 5, size / 2):
			img.set_pixel(x, y, hat)

	# Dark face (shadowed)
	for y in range(size / 2, size * 4 / 5):
		for x in range(size / 3, size * 2 / 3):
			img.set_pixel(x, y, Color(0.05, 0.02, 0.08))

	# Glowing eyes
	for dx in range(-2, 3):
		img.set_pixel(cx - 8 + dx, cy + 5, eyes)
		img.set_pixel(cx + 8 + dx, cy + 5, eyes)


func _draw_rat_king_portrait(img: Image, size: int) -> void:
	"""Draw rat king face (pompous rat with tiny crown)"""
	var cx = size / 2
	var cy = size / 2

	var fur = Color(0.45, 0.35, 0.3)
	var fur_dark = Color(0.3, 0.22, 0.18)
	var fur_light = Color(0.55, 0.45, 0.38)
	var eyes = Color(0.8, 0.2, 0.2)  # Beady red
	var nose = Color(0.9, 0.6, 0.6)
	var crown = Color(1.0, 0.85, 0.2)  # Gold
	var crown_gem = Color(0.8, 0.2, 0.3)

	# Ears (large, round)
	for y in range(size / 6, size / 2):
		for x in range(size / 6, size / 3):
			var dy = y - size / 3
			var dx = x - size / 4
			if dx * dx / 80.0 + dy * dy / 100.0 < 1.0:
				img.set_pixel(x, y, fur_light if dx * dx + dy * dy < 40 else fur)

	for y in range(size / 6, size / 2):
		for x in range(size * 2 / 3, size * 5 / 6):
			var dy = y - size / 3
			var dx = x - size * 3 / 4
			if dx * dx / 80.0 + dy * dy / 100.0 < 1.0:
				img.set_pixel(x, y, fur_light if dx * dx + dy * dy < 40 else fur)

	# Face (rat snout shape)
	for y in range(size / 3, size - 5):
		for x in range(size / 4, size * 3 / 4):
			var dy = y - size / 2 - 5
			var dx = x - cx
			# Elongated snout
			var face_check = dx * dx / 180.0 + dy * dy / 280.0
			if face_check < 1.0:
				var shade = fur if face_check > 0.6 else fur_light
				img.set_pixel(x, y, shade)

	# Snout highlight
	for y in range(cy + 5, cy + 20):
		for x in range(cx - 8, cx + 9):
			var dy = y - cy - 12
			var dx = x - cx
			if dx * dx / 50.0 + dy * dy / 40.0 < 1.0:
				img.set_pixel(x, y, fur_light)

	# Beady eyes
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if dx * dx + dy * dy <= 4:
				img.set_pixel(cx - 12 + dx, cy - 5 + dy, eyes)
				img.set_pixel(cx + 12 + dx, cy - 5 + dy, eyes)
	# Eye shine
	img.set_pixel(cx - 13, cy - 6, Color.WHITE)
	img.set_pixel(cx + 11, cy - 6, Color.WHITE)

	# Pink nose
	for dy in range(-3, 4):
		for dx in range(-4, 5):
			if dx * dx / 12.0 + dy * dy / 8.0 < 1.0:
				img.set_pixel(cx + dx, cy + 18 + dy, nose)

	# Whiskers
	for i in range(8):
		img.set_pixel(cx - 15 - i, cy + 10 - i / 3, fur_dark)
		img.set_pixel(cx - 15 - i, cy + 14, fur_dark)
		img.set_pixel(cx - 15 - i, cy + 18 + i / 3, fur_dark)
		img.set_pixel(cx + 15 + i, cy + 10 - i / 3, fur_dark)
		img.set_pixel(cx + 15 + i, cy + 14, fur_dark)
		img.set_pixel(cx + 15 + i, cy + 18 + i / 3, fur_dark)

	# TINY CROWN (the important bit!)
	var crown_y = size / 5
	var crown_width = 16
	var crown_height = 12

	# Crown base
	for y in range(crown_y, crown_y + 4):
		for x in range(cx - crown_width / 2, cx + crown_width / 2 + 1):
			img.set_pixel(x, y, crown)

	# Crown points
	for point in range(3):
		var px = cx - 5 + point * 5
		for y in range(crown_y - 8 + abs(point - 1) * 3, crown_y):
			img.set_pixel(px, y, crown)
			img.set_pixel(px + 1, y, crown)

	# Crown gem
	for dy in range(-2, 2):
		for dx in range(-2, 2):
			if abs(dx) + abs(dy) < 3:
				img.set_pixel(cx + dx, crown_y - 3 + dy, crown_gem)


func _draw_narrator_portrait(img: Image, size: int) -> void:
	"""Draw narrator symbol (abstract, mystical)"""
	var cx = size / 2
	var cy = size / 2

	var color = Color(0.5, 0.5, 0.6)
	var glow = Color(0.7, 0.7, 0.8)

	# Draw an eye symbol (all-seeing narrator)
	# Outer eye shape
	for angle in range(360):
		var rad = deg_to_rad(angle)
		var r = 20 + sin(rad * 2) * 8
		var x = int(cx + cos(rad) * r)
		var y = int(cy + sin(rad) * r * 0.6)
		if x >= 0 and x < size and y >= 0 and y < size:
			img.set_pixel(x, y, color)

	# Pupil
	for dy in range(-8, 9):
		for dx in range(-8, 9):
			if dx * dx + dy * dy < 64:
				var c = glow if dx * dx + dy * dy < 16 else color
				img.set_pixel(cx + dx, cy + dy, c)

	# Highlight
	img.set_pixel(cx - 3, cy - 3, Color.WHITE)
	img.set_pixel(cx - 2, cy - 3, Color.WHITE)
