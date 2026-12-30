extends GutTest
## 2026-12-30 (cowir-main 40813, adhoc's read 40795): the pixel face snaps at round(size / 9), so the hero card's
## name + EXP (13), LV chip (12), rest line (12) and level-up gains (11) all drew the ~7 px step at 100%.

const OverlayScript = preload("res://src/battle/VictoryOverlay.gd")
## Every line a hero card shows a player, by node name.
const READ_LINES: Array = ["TopLine", "LvChip", "RestoreLine", "GainsLine"]

var _orig_scale: float = 1.0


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


func test_the_face_really_snaps_below_the_read_size() -> void:
	## CONTROL: without the snap a 13 would be a fine size and this guard would mean nothing.
	if _drawn_h(OverlayScript.READ_SIZE - 1) >= _drawn_h(OverlayScript.READ_SIZE) * 0.75:
		pending("this face (COWIR_UIFONT_NOMINAL=%d) draws 13 and 14 on one step; the shipped nominal 9 does not" % UiFont.nominal())
		return
	assert_lt(_drawn_h(OverlayScript.READ_SIZE - 1), _drawn_h(OverlayScript.READ_SIZE) * 0.75, "13 draws a step smaller than 14")


func test_every_card_line_draws_at_the_read_step_at_100() -> void:
	var o: Control = await _overlay_at_100()
	var want := _drawn_h(OverlayScript.READ_SIZE)
	for line in READ_LINES:
		var found: Array = o.find_children(line, "Label", true, false)
		assert_gt(found.size(), 0, "CONTROL: the cards build a %s" % line)
		for n in found:
			var px := (n as Label).get_theme_font_size("font_size")
			assert_gte(px, OverlayScript.READ_SIZE, "%s is built at %d" % [line, px])
			assert_almost_eq(_drawn_h(px), want, 0.5, "%s draws the read step at 100%%" % line)
