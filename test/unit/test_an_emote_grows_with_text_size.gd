extends GutTest

## A staged emote ("!", "?", "♪") ignored Text Size; grown in its old fixed 22 px box it would hang down over the face.

const ActorScript = preload("res://src/cutscene/CutsceneActor.gd")

var _saved := 1.0


func before_each() -> void:
	_saved = float(GameState.text_size_scale)


func after_each() -> void:
	GameState.set_text_size_scale(_saved)


func _presets() -> Array:
	var p: Array = (load("res://src/ui/SettingsMenu.gd") as GDScript).get_script_constant_map().get("TEXT_SIZE_PRESETS", [])
	assert_gt(p.size(), 1, "FLOOR: SettingsMenu.TEXT_SIZE_PRESETS must hold more than one step")
	return p


func _actor_at(s: float, kind: String = "double_exclaim") -> Node2D:
	GameState.set_text_size_scale(s)
	var a: Node2D = ActorScript.new()
	add_child_autofree(a)
	a.show_emote(kind, 0.0)
	return a


func _head(a: Node2D) -> float:
	return -float(a._frame_px) * a.scale.y * 0.5


func test_the_glyph_grows_at_every_step() -> void:
	var last := 0
	for s in _presets():
		var lb: Label = _actor_at(s)._emote_label
		var px: int = lb.get_theme_font_size("font_size")
		assert_gt(px, last, "the emote glyph grows at %s" % s)
		last = px


func test_one_x_keeps_the_authored_size() -> void:
	assert_eq(_actor_at(1.0)._emote_label.get_theme_font_size("font_size"), 18, "100% keeps the authored 18 px glyph")


## Measured on the built label: Godot clamps its height up to the grown glyph, so the bottom edge is what can reach the face.
func test_the_glyph_stays_above_the_head_at_every_step() -> void:
	for s in _presets():
		var a := _actor_at(s)
		var lb: Label = a._emote_label
		assert_gte(lb.size.y, lb.get_combined_minimum_size().y - 0.01, "@%s the box holds the whole glyph" % s)
		assert_lte(lb.position.y + lb.size.y, _head(a) + 0.01, "@%s the emote's bottom (%.1f) stays on or above the head (%.1f)" % [s, lb.position.y + lb.size.y, _head(a)])
		assert_almost_eq(lb.position.x + lb.size.x * 0.5, 0.0, 0.01, "@%s the emote stays centred over the actor" % s)


## CONTROL: the old fixed placement (top 22 px above the head) with the grown glyph crosses the head, so the arm above can fail.
func test_the_old_fixed_box_covers_the_head_at_two_x() -> void:
	var a := _actor_at(2.0)
	var lb: Label = a._emote_label
	lb.position = Vector2(-40.0, _head(a) - 22.0)
	lb.size = Vector2(80.0, 22.0)
	assert_gt(lb.position.y + lb.size.y, _head(a) + 1.0, "CONTROL: a 36 px glyph in the old 22 px box hangs below the head line (bottom %.1f)" % (lb.position.y + lb.size.y))
