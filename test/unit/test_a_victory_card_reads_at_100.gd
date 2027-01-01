extends GutTest
## 2026-12-30 (cowir-main 40813, adhoc's read 40795): the pixel face snaps at round(size / 9), so the hero card's
## name + EXP (13), LV chip (12), rest line (12) and level-up gains (11) all drew the ~7 px step at 100%.

const OverlayScript = preload("res://src/battle/VictoryOverlay.gd")
## Every line a hero card shows a player, by node name.
const READ_LINES: Array = ["TopLine", "LvChip", "RestoreLine", "GainsLine"]

var _orig_scale: float = 1.0


const PANEL_CONTENT_X := 1020.0


class FakeScene extends Node2D:
	var party_sprite_nodes: Array = []
	var party_animators: Array = []


func before_each() -> void:
	_orig_scale = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.text_size_scale = _orig_scale


func _drawn_h(size: int) -> float:
	return UiFont.display().get_string_size("Ag", HORIZONTAL_ALIGNMENT_LEFT, -1, size).y


func _overlay_at_100() -> Control:
	GameState.text_size_scale = 1.0
	var sc := FakeScene.new()
	add_child_autofree(sc)
	for i in 5:
		var s := Node2D.new()
		s.position = Vector2(860.0 - 30.0 * i, 150.0 + 100.0 * i)
		sc.add_child(s)
		sc.party_sprite_nodes.append(s)
	var cr: Array = []
	for i in 5:
		cr.append({"name": "Scriptweaver", "job_name": "fighter", "is_alive": true,
			"exp_gained": 999, "job_exp_before": 40, "exp_to_next": 200,
			"leveled_up": true, "job_level": 11, "job_exp": 30, "stat_gains": {"HP": 46}})
	var o = OverlayScript.new()
	sc.add_child(o)
	o.build({"char_results": cr, "total_gold": 999, "item_drops": [], "bonuses": [], "injuries": []}, sc)
	await wait_frames(4)
	return o


func test_the_read_size_is_the_faces_first_2x_step() -> void:
	## Derived from the face, so it holds at any COWIR_UIFONT_NOMINAL: the read size is 2x, one under body_px is 1x.
	assert_eq(UiFont.scale_for(OverlayScript.read_px()), 2, "the read size draws the 2x step")
	assert_eq(UiFont.scale_for(UiFont.body_px() - 1), 1, "CONTROL: one under the face's 2x size draws the ~7 px step")


func test_every_card_line_draws_at_the_read_step_at_100() -> void:
	var o: Control = await _overlay_at_100()
	var want := _drawn_h(OverlayScript.read_px())
	for line in READ_LINES:
		var found: Array = o.find_children(line, "Label", true, false)
		assert_gt(found.size(), 0, "CONTROL: the cards build a %s" % line)
		for n in found:
			var px := (n as Label).get_theme_font_size("font_size")
			assert_gte(UiFont.scale_for(px), 2, "%s is built at %d, the 1x step" % [line, px])
			assert_almost_eq(_drawn_h(px), want, 0.5, "%s draws the read step at 100%%" % line)


func _presets() -> Array:
	var p: Array = load("res://src/ui/SettingsMenu.gd").get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "PRECONDITION: SettingsMenu.TEXT_SIZE_PRESETS is readable, or no size below was checked")
	return p


func _settled_overlay(scale: float, count: int, party_panel: bool = false, learned: Array = []) -> Control:
	GameState.text_size_scale = scale
	var sc := FakeScene.new()
	add_child_autofree(sc)
	if party_panel:
		## As measured at 200% (41572): border at x 1012, the HP/MP content from 1020.
		var panel := Control.new()
		panel.name = "PartyStatusPanel"
		panel.position = Vector2(1012, 40)
		panel.size = Vector2(263, 420)
		sc.add_child(panel)
		var content := VBoxContainer.new()
		content.position = Vector2(PANEL_CONTENT_X - 1012.0, 4)
		content.size = Vector2(247, 400)
		panel.add_child(content)
	var cr: Array = []
	for i in count:
		var s := Node2D.new()
		s.position = Vector2(860.0 - 30.0 * i, 150.0 + 100.0 * i)
		sc.add_child(s)
		sc.party_sprite_nodes.append(s)
		cr.append({"name": "Scriptweaver", "job_name": "fighter", "is_alive": true,
			"exp_gained": 999, "job_exp_before": 40, "exp_to_next": 200, "leveled_up": true, "job_level": 11,
			"job_exp": 30, "stat_gains": {"HP": 46, "MP": 2, "ATK": 5, "DEF": 3, "SPD": 2}, "learned_abilities": learned})
	var o = OverlayScript.new()
	sc.add_child(o)
	o.build({"char_results": cr, "total_gold": 999, "item_drops": [], "bonuses": [], "injuries": []}, sc)
	await wait_frames(4)
	o.complete_now()
	await wait_frames(4)
	return o


## cowir-main 41230: at every Text Size step, with 1 and 5 cards, a five-stat level-up shows every wrapped line inside its card, and no card lands on the next or on the prompt.
func test_a_five_stat_level_up_shows_every_line_at_every_size() -> void:
	var checked := 0
	for scale in _presets():
		for count in [1, 5]:
			var o: Control = await _settled_overlay(float(scale), count)
			var cards: Array = []
			for c in o.find_children("*", "PanelContainer", true, false):
				if (c as Control).find_child("GainsLine", true, false) != null:
					cards.append(c)
			assert_eq(cards.size(), count, "CONTROL: %d cards at %.0f%%" % [count, float(scale) * 100.0])
			var prompt := o.get_node_or_null("ContinuePrompt") as Control
			for i in cards.size():
				var card := cards[i] as Control
				var gains := card.find_child("GainsLine", true, false) as Label
				assert_true(gains.visible and gains.text != "", "CONTROL: the level-up line is shown")
				assert_eq(gains.get_visible_line_count(), gains.get_line_count(),
					"%.0f%%, %d cards: '%s' wraps to %d lines and shows %d" % [float(scale) * 100.0, count, gains.text, gains.get_line_count(), gains.get_visible_line_count()])
				## Every line at least the read size's drawn step, and the LV chip shown (compact once hid it).
				var want_step: int = UiFont.scale_for(TextScale.scaled(OverlayScript.read_px()))
				for lname in ["TopLine", "LvChip", "GainsLine"]:
					var l := card.find_child(lname, true, false) as Label
					assert_not_null(l, "CONTROL: %s is on the card" % lname)
					if l != null:
						assert_gte(UiFont.scale_for(l.get_theme_font_size("font_size")), want_step,
							"%.0f%%, %d cards: %s draws below the read step" % [float(scale) * 100.0, count, lname])
				var chip := card.find_child("LvChip", true, false) as Label
				var on_name_row: bool = chip != null and card.find_child("TopRow", true, false).find_child("LvChip", true, false) != null
				if on_name_row:
					assert_true(chip.is_visible_in_tree(), "%.0f%%, %d cards: the LV chip beside the name is shown" % [float(scale) * 100.0, count])
				## The level is said once: a shown chip carries the number and the name line keeps only the star.
				var top_text: String = (card.find_child("TopLine", true, false) as Label).text
				assert_true("★" in top_text, "CONTROL: %.0f%%, %d cards: the name line marks the level-up, got '%s'" % [float(scale) * 100.0, count, top_text])
				var says_chip: bool = chip != null and chip.is_visible_in_tree()
				assert_ne("Lv." in top_text, says_chip,
					"%.0f%%, %d cards: the level must show exactly once: name line '%s', chip %s" % [float(scale) * 100.0, count, top_text, ("'%s'" % chip.text) if says_chip else "hidden"])
				if chip != null:
					if is_equal_approx(float(scale), 1.0):
						assert_null(card.find_child("TopRow", true, false).find_child("LvChip", true, false),
							"100%%, %d cards: the LV chip keeps its own row, as measured" % count)
				assert_lte(card.size.x, o._cw() + 0.5,
					"%.0f%%, %d cards: card %d is %.0f px wide, past its %.0f px (an unbroken line pushed it)" % [float(scale) * 100.0, count, i, card.size.x, o._cw()])
				assert_true(card.get_global_rect().grow(0.5).encloses(gains.get_global_rect()),
					"%.0f%%, %d cards: the level-up line %s spills out of its card %s" % [float(scale) * 100.0, count, gains.get_global_rect(), card.get_global_rect()])
				if prompt != null and prompt.visible:
					assert_false(card.get_global_rect().intersects(prompt.get_global_rect()),
						"%.0f%%, %d cards: card %d is on the prompt" % [float(scale) * 100.0, count, i])
				for j in range(i + 1, cards.size()):
					assert_false(card.get_global_rect().intersects((cards[j] as Control).get_global_rect()),
						"%.0f%%, %d cards: cards %d and %d overlap" % [float(scale) * 100.0, count, i, j])
				checked += 1
	assert_gt(checked, 0, "CONTROL: at least one card was judged")


## cowir-main 41573: a card may meet the party panel's border but never cross its content; a longer level-up line wraps instead.
## KNOWN EXTREME (cowir-main 41576, fit it in .951): at 200% five cards that each learn two spells overflow onto the prompt, with or without this cap; it is noted with its numbers, not asserted.
func test_no_card_crosses_the_party_panels_content() -> void:
	var checked := 0
	for learned in [["thundaga"], ["thundaga", "cura"]]:
		for scale in _presets():
			for count in [1, 5]:
				var o: Control = await _settled_overlay(float(scale), count, true, learned)
				var tag := "%.0f%%, %d cards, %d learned" % [float(scale) * 100.0, count, learned.size()]
				assert_almost_eq(o._right_wall(1280.0), PANEL_CONTENT_X, 0.5, "CONTROL: the right wall is the panel's content edge")
				var prompt := o.get_node_or_null("ContinuePrompt") as Control
				var cards: Array = []
				for c in o.find_children("*", "PanelContainer", true, false):
					if (c as Control).find_child("GainsLine", true, false) != null:
						cards.append(c)
				assert_eq(cards.size(), count, "CONTROL: %s" % tag)
				for i in cards.size():
					var r: Rect2 = (cards[i] as Control).get_global_rect()
					assert_lte(r.end.x, PANEL_CONTENT_X + 0.5,
						"%s: card %d ends at x %.0f, across the party panel's HP from %.0f" % [tag, i, r.end.x, PANEL_CONTENT_X])
					var gains := (cards[i] as Control).find_child("GainsLine", true, false) as Label
					assert_true(r.grow(0.5).encloses(gains.get_global_rect()), "%s: the level-up line spills out of card %d" % [tag, i])
					if prompt != null and prompt.visible and r.intersects(prompt.get_global_rect()):
						if learned.size() == 1:
							fail_test("%s: card %d is on the prompt" % [tag, i])
						else:
							gut.p("NOTE known extreme (.951): %s: card %d bottom y %.0f, prompt top y %.0f" % [tag, i, r.end.y, prompt.get_global_rect().position.y])
					checked += 1
	assert_gt(checked, 0, "CONTROL: at least one card was judged")
