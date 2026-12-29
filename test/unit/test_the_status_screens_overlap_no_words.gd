extends GutTest

## #1255: at the default text size the Status screen drew "Accessory:" under "Power Ring" and its passives into each other,
## and the Party screen drew "Weapon" under "Iron Sword". Rows step by the line the font draws, at every Text Size.

const StatusScript := preload("res://src/ui/StatusMenu.gd")
const PartyScript := preload("res://src/ui/PartyStatusScreen.gd")
const SettingsScript := preload("res://src/ui/SettingsMenu.gd")

const PASSIVES := ["weapon_mastery", "hp_boost", "critical_strike"]

var _scale: float = 1.0


func before_each() -> void:
	_scale = GameState.text_size_scale


func after_each() -> void:
	GameState.text_size_scale = _scale


func _hero() -> Combatant:
	var c := Combatant.new()
	c.combatant_name = "Fighter"
	c.equipped_weapon = "iron_sword"
	c.equipped_armor = "leather_armor"
	c.equipped_accessory = "power_ring"
	add_child_autofree(c)
	c.equipped_passives.assign(PASSIVES)
	c.status_effects.assign(["poison", "blind"])
	return c


func _screen(script: GDScript, hero: Combatant) -> Control:
	var s: Control = script.new()
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(s)
	s.setup(hero, [hero]) if script == StatusScript else s.setup([hero])
	await get_tree().process_frame
	await get_tree().process_frame
	return s


## Every visible label's text and the rectangle its glyph rows fill, under `root`.
func _words(root: Node) -> Array:
	var out: Array = []
	for n in root.find_children("*", "Label", true, false):
		var l := n as Label
		if l.is_queued_for_deletion() or not l.is_visible_in_tree() or l.text.strip_edges() == "":
			continue
		var font: Font = l.get_theme_font("font")
		var px: int = l.get_theme_font_size("font_size")
		var wrapped: float = l.size.x if l.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
		out.append([l.text, Rect2(l.global_position, font.get_multiline_string_size(l.text, l.horizontal_alignment, wrapped, px))])
	return out


func _overlaps(words: Array) -> Array:
	var out: Array = []
	for i in words.size():
		for j in range(i + 1, words.size()):
			var both: Rect2 = (words[i][1] as Rect2).intersection(words[j][1])
			if both.size.x > 1.0 and both.size.y > 1.0:
				out.append("%s / %s" % [words[i][0], words[j][0]])
	return out


func test_the_status_panels_overlap_nothing_at_any_text_size() -> void:
	for k in SettingsScript.TEXT_SIZE_PRESETS:
		GameState.text_size_scale = k
		var s := await _screen(StatusScript, _hero())
		var words := _words(s)
		assert_true(words.any(func(w): return w[0] == "Accessory:"), "CONTROL: the equipment rows are drawn at %sx" % k)
		assert_eq(_overlaps(words), [], "words drawn on words at %sx" % k)
		s.queue_free()


func test_the_party_detail_overlaps_nothing_at_any_text_size() -> void:
	for k in SettingsScript.TEXT_SIZE_PRESETS:
		GameState.text_size_scale = k
		var s := await _screen(PartyScript, _hero())
		var words := _words(s._detail_panel)
		assert_true(words.any(func(w): return w[0] == "Weapon"), "CONTROL: the equipment rows are drawn at %sx" % k)
		assert_eq(_overlaps(words), [], "words drawn on words at %sx" % k)
		s.queue_free()
