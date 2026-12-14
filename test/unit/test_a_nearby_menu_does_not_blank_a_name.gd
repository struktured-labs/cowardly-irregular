extends GutTest

## struktured's 3-slime capture on moonshot (2026-12-01, 10:23 PM ET): the middle slime's name
## was a blackish translucent box with no "SLIME B" text. _hide_name_plates_under_menus used to
## test NameLabel and NamePlate independently. The label is a NAME_LABEL_WIDTH centred box,
## wider than the text-sized plate, so a nearby command menu can cover the label's empty margin
## without covering the visible plate — the text hid and the empty plate stayed.

const SCENE := "res://src/battle/BattleScene.tscn"
const BattleState := preload("res://test/unit/helpers/battle_state.gd")
const FRAME := 64

var _guard: RefCounted = null


class Probe extends "res://src/battle/BattleScene.gd":
	var keep_outs: Array = []

	func _start_test_battle() -> void:
		pass

	func _bubble_keep_out_rects() -> Array:
		return keep_outs


func before_each() -> void:
	_guard = BattleState.new()
	_guard.snapshot()


func after_each() -> void:
	if _guard != null:
		_guard.restore()


func _scene() -> Node:
	var s = load(SCENE).instantiate()
	s.set_script(Probe)
	add_child_autofree(s)
	return s


func _sprite() -> AnimatedSprite2D:
	var img := Image.create(FRAME, FRAME, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 1))
	var frames := SpriteFrames.new()
	frames.add_animation(&"idle")
	frames.add_frame(&"idle", ImageTexture.create_from_image(img))
	var spr := AnimatedSprite2D.new()
	spr.sprite_frames = frames
	spr.animation = &"idle"
	return spr


func _labelled(scene: Node, text: String) -> Array:
	var spr := _sprite()
	scene.add_child(spr)
	spr.position = Vector2(200, 200)
	scene.enemy_sprite_nodes.append(spr)
	scene._add_sprite_label(spr, text, 40.0)
	return [spr, spr.get_node_or_null("NameLabel") as Label, spr.get_node_or_null("NamePlate") as Control]


func _rect_of(tag: Control) -> Rect2:
	return tag.get_global_transform() * Rect2(Vector2.ZERO, tag.size)


func test_a_menu_over_the_labels_margin_does_not_blank_the_plate() -> void:
	var scene := _scene()
	var r := _labelled(scene, "SLIME B")
	var label: Label = r[1]
	var plate: Control = r[2]
	assert_not_null(label, "CONTROL: the sprite must carry a name label")
	assert_not_null(plate, "CONTROL: the sprite must carry a name plate")
	if label == null or plate == null:
		return
	assert_gt(label.size.x, plate.size.x,
		"CONTROL: the label's fixed box is wider than the plate — that's the gap this test needs")
	await get_tree().process_frame
	var label_rect: Rect2 = _rect_of(label)
	var plate_rect: Rect2 = _rect_of(plate)
	assert_gt(label_rect.end.x, plate_rect.end.x + 4.0,
		"CONTROL: the label's box extends past the visible plate")
	## A keep-out that covers only the label's empty right margin, not the plate.
	var margin := Rect2(plate_rect.end.x + 1.0, plate_rect.position.y, 8.0, maxf(plate_rect.size.y, 8.0))
	assert_true(margin.intersects(label_rect), "CONTROL: the keep-out overlaps the label's wide box")
	assert_false(margin.intersects(plate_rect), "CONTROL: the keep-out does not overlap the visible plate")
	scene.keep_outs = [label_rect.grow(4.0)]
	scene._hide_name_plates_under_menus()
	assert_eq(label.self_modulate.a, 0.0, "CONTROL: the pass reaches this sprite and hides a covered name")
	scene.keep_outs = [margin]
	scene._hide_name_plates_under_menus()
	assert_eq(label.self_modulate.a, 1.0,
		"the name is still drawn — the menu is only over the label's empty margin")
	assert_eq(plate.self_modulate.a, 1.0,
		"and the plate is not left behind as an empty box")


func test_a_menu_over_the_plate_hides_the_name_and_the_plate() -> void:
	var scene := _scene()
	var r := _labelled(scene, "SLIME B")
	var label: Label = r[1]
	var plate: Control = r[2]
	assert_not_null(label, "CONTROL: the sprite must carry a name label")
	assert_not_null(plate, "CONTROL: the sprite must carry a name plate")
	if label == null or plate == null:
		return
	await get_tree().process_frame
	var plate_rect: Rect2 = _rect_of(plate)
	scene.keep_outs = [plate_rect.grow(4.0)]
	scene._hide_name_plates_under_menus()
	assert_eq(label.self_modulate.a, 0.0, "under the menu the name is not drawn")
	assert_eq(plate.self_modulate.a, 0.0, "and the plate hides with it, so it is not an empty box")


func test_the_name_and_plate_return_when_the_menu_moves_off() -> void:
	var scene := _scene()
	var r := _labelled(scene, "SLIME B")
	var label: Label = r[1]
	var plate: Control = r[2]
	assert_not_null(label, "CONTROL: the sprite must carry a name label")
	assert_not_null(plate, "CONTROL: the sprite must carry a name plate")
	if label == null or plate == null:
		return
	await get_tree().process_frame
	scene.keep_outs = [_rect_of(plate).grow(4.0)]
	scene._hide_name_plates_under_menus()
	assert_eq(label.self_modulate.a, 0.0, "CONTROL: under the menu the name is hidden")
	scene.keep_outs = []
	scene._hide_name_plates_under_menus()
	assert_eq(label.self_modulate.a, 1.0, "the name comes back when the menu moves off it")
	assert_eq(plate.self_modulate.a, 1.0, "and so does the plate")
