extends GutTest

## struktured 2026-11-30 (via cowir-main 29723): "the text showing what signs say is too small though in the overworld";
## the village NPC dialogue box is the size he likes ("don't lower that one"). A signpost's text now draws on screen at
## least as large as that box's body text, at every Text Size preset, on the Mode 7 overworld and on a zoomed flat map.

var _saved_scale := 1.0
var _saved_mode7 := false


func before_each() -> void:
	_saved_scale = float(GameState.text_size_scale)
	_saved_mode7 = Mode7Overlay.is_active


func after_each() -> void:
	GameState.set_text_size_scale(_saved_scale)
	Mode7Overlay.is_active = _saved_mode7


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step")
	return p


## The size the dialogue box actually built its body text at, read off the box rather than a copied number.
func _dialogue_px() -> int:
	var d := CutsceneDialogue.new()
	add_child_autofree(d)
	var t: RichTextLabel = d.get("_text_label")
	return t.get_theme_font_size("normal_font_size") if t != null else 0


func test_the_floor_names_what_this_file_drives() -> void:
	var s := Signpost.new()
	for m in ["reading_px", "flat_font_px", "flat_width", "_layout_flat", "_process"]:
		assert_true(s.has_method(m), "Signpost.%s must exist" % m)
	s.free()
	assert_gt(_dialogue_px(), 0, "CONTROL: the dialogue box builds its body text")


func test_on_the_mode7_overworld_a_sign_is_never_smaller_than_the_dialogue_box() -> void:
	var seen: Array = []
	for p in _presets():
		GameState.set_text_size_scale(p)
		var want := _dialogue_px()
		Mode7Overlay.is_active = true
		var s := Signpost.new()
		s.sign_text = "← Harmonia Village"
		add_child_autofree(s)
		s._player_nearby = true
		s._process(0.0)
		var px: int = s._label.get_theme_font_size("font_size")
		seen.append(px)
		assert_gte(px, want, "@%s the overworld sign draws %d px against the dialogue box's %d" % [p, px, want])
		Mode7Overlay.is_active = false
	for i in range(1, seen.size()):
		assert_gte(seen[i], seen[i - 1], "the sign never shrinks as Text Size grows: %s" % [seen])
	assert_gt(seen.back(), seen.front(), "and at the largest setting it is larger than at the smallest: %s" % [seen])


## A village camera is zoomed 2x, so a world-space sign is judged by what reaches the screen.
func test_in_a_zoomed_village_a_sign_is_never_smaller_than_the_dialogue_box_and_stays_on_screen() -> void:
	for p in _presets():
		GameState.set_text_size_scale(p)
		var want := _dialogue_px()
		var vp := SubViewport.new()
		vp.size = Vector2i(640, 360)  ## a small window, so at 200% the grown width has to be capped to fit
		vp.world_2d = World2D.new()
		add_child_autofree(vp)
		var cam := Camera2D.new()
		cam.zoom = Vector2(2, 2)
		vp.add_child(cam)
		cam.make_current()
		var s := Signpost.new()
		s.sign_text = "Sealed wing. The keys are also in the sealed wing. Efficient, everyone agreed, before agreeing to seal it."
		s.position = Vector2(0, 120)
		vp.add_child(s)
		await get_tree().process_frame
		await get_tree().process_frame
		s._layout_flat()
		var l: Label = s._label
		var k: float = absf(l.get_global_transform_with_canvas().get_scale().y)
		assert_almost_eq(k, 2.0, 0.01, "CONTROL @%s: the sign is drawn through the 2x camera" % p)
		var on_screen := float(l.get_theme_font_size("font_size")) * k
		assert_gte(on_screen, float(want), "@%s the village sign reaches the screen at %.0f px against the dialogue box's %d" % [p, on_screen, want])
		var w_px := l.size.x * k
		assert_lte(w_px, float(vp.size.x), "@%s the grown sign still fits across the screen (%.0f px)" % [p, w_px])
